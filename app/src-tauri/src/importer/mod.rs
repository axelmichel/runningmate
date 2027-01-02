//! TCX import: parse, compute metrics and segments, store them and archive the file.
//! Charts and maps are drawn from the archive when they are shown.

pub mod archive;
pub mod fit;
pub mod gpx;
pub mod grade;
pub mod metrics;
pub mod outline;
pub mod pending;
pub mod repair;
pub mod route_image;
pub mod segment_match;
pub mod segments;
pub mod tcx;
pub mod track;

use std::path::Path;

use rusqlite::{Connection, OptionalExtension, Transaction, params};
use serde::Serialize;
use ts_rs::TS;

use self::{metrics::ActivityMetrics, segments::Segment, track::Track};
use crate::{
    activity_type::ViewMode,
    db::{
        Db, activities, ai_summaries, performances, route_segments,
        sources::{self, Origin},
        tracks, users,
    },
    error::{AppError, AppResult},
};

/// Where the weather for an activity should be looked up: the middle segment.
#[derive(Debug, Clone, PartialEq)]
pub struct WeatherPoint {
    pub activity_id: i64,
    pub latitude: f64,
    pub longitude: f64,
    /// UTC date of the segment start, "YYYY-MM-DD".
    pub date: String,
}

#[derive(Debug, Clone, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase", tag = "status")]
#[ts(export)]
pub enum ImportOutcome {
    Imported {
        #[ts(type = "number")]
        activity_id: i64,
    },
    /// A file with the same name was imported before.
    Duplicate {
        #[ts(type = "number")]
        activity_id: i64,
    },
    /// An activity on the same day with about the same distance exists, e.g. the same run
    /// recorded by another app or device.
    Similar {
        #[ts(type = "number")]
        activity_id: i64,
    },
    /// No GPS in the file: kept in `imports/pending` until its route is drawn
    /// (see [`pending`]).
    NeedsRoute {
        file_id: String,
    },
    /// The activity was deleted before and isn't imported again.
    Deleted,
    Failed {
        error: String,
    },
}

/// A parsed and computed activity, ready to store.
pub struct Processed {
    pub file_id: String,
    /// Stored with a new activity.
    pub origin: Origin,
    /// First time in the file (Unix seconds), with or without a position. Stored with a new
    /// activity, to recognise the file when it is sent again.
    pub file_start: i64,
    pub sport: String,
    pub view: ViewMode,
    pub metrics: ActivityMetrics,
    pub segments: Vec<Segment>,
    pub track: Track,
}

/// Body weight (kg) from the profile, for the calorie and power estimates.
pub fn body_weight(conn: &Connection) -> AppResult<f64> {
    Ok(users::get(conn)?
        .and_then(|u| u.weight)
        .filter(|w| *w > 0.0)
        .unwrap_or(track::DEFAULT_BODY_WEIGHT))
}

/// The view for the sport of a file; one the app has no view for is an error.
fn view_of(file_id: &str, sport: &str) -> AppResult<ViewMode> {
    match ViewMode::from_activity_type(sport) {
        ViewMode::All => Err(AppError::Invalid(format!(
            "{file_id}: unsupported sport \"{sport}\""
        ))),
        view => Ok(view),
    }
}

/// Parses and computes everything for one TCX document; `weight` is the body weight in kg.
pub fn process(file_id: &str, xml: &str, weight: f64) -> AppResult<Processed> {
    let activity = tcx::parse(xml)?;
    if activity.points.len() < 2 {
        return Err(AppError::Invalid(format!(
            "{file_id}: no GPS track in this file"
        )));
    }
    let view = view_of(file_id, &activity.sport)?;
    let file_start = activity.samples[0].time.timestamp();
    let sport = activity.sport.clone();
    let track = Track::of_file(file_id, activity, view, weight);
    Ok(Processed {
        file_id: file_id.to_string(),
        origin: Origin::of_file(file_id),
        file_start,
        sport,
        view,
        metrics: metrics::compute(&track),
        segments: segments::split(&track),
        track,
    })
}

/// File extensions the importer reads.
pub const EXTENSIONS: [&str; 3] = ["tcx", "gpx", "fit"];

/// Whether `path` is a file the importer reads (by extension).
pub fn is_activity_file(path: &Path) -> bool {
    path.extension()
        .and_then(|e| e.to_str())
        .is_some_and(|e| EXTENSIONS.iter().any(|x| e.eq_ignore_ascii_case(x)))
}

fn has_extension(path: &Path, extension: &str) -> bool {
    path.extension()
        .is_some_and(|e| e.eq_ignore_ascii_case(extension))
}

/// `file_id` for the path of an activity file: the file name without its extension.
/// A run exported in several formats counts as a duplicate.
pub fn file_id_for(path: &Path) -> AppResult<String> {
    let name = path
        .file_name()
        .and_then(|n| n.to_str())
        .ok_or_else(|| AppError::Invalid(format!("invalid file name: {}", path.display())))?;
    if !is_activity_file(path) {
        return Err(AppError::Invalid(format!(
            "not a .tcx, .gpx or .fit file: {name}"
        )));
    }
    Ok(name[..name.len() - 4].to_string())
}

/// The file a TCX was converted from: its extension and content.
type Original = (&'static str, Vec<u8>);

/// The TCX document for an activity file: the file itself, or a GPX or FIT file converted to TCX.
/// The second value is that original, archived next to the TCX.
fn read_as_tcx(path: &Path) -> AppResult<(String, Option<Original>)> {
    if has_extension(path, "fit") {
        let bytes = std::fs::read(path)?;
        return Ok((tcx::write(&fit::parse(&bytes)?), Some(("fit", bytes))));
    }
    let text = std::fs::read_to_string(path)?;
    if has_extension(path, "gpx") {
        let tcx = tcx::write(&gpx::parse(&text)?);
        Ok((tcx, Some(("gpx", text.into_bytes()))))
    } else {
        Ok((text, None))
    }
}

fn activity_by_file_id(conn: &Connection, file_id: &str) -> AppResult<Option<i64>> {
    Ok(conn
        .query_row(
            "SELECT id FROM activities WHERE file_id = ?1",
            [file_id],
            |row| row.get(0),
        )
        .optional()?)
}

/// Imports one TCX, GPX or FIT file: stores the activity and archives the file in `imports_dir`.
/// The source file is left in place. A file with times but no GPS at all is kept in
/// `imports/pending` instead, until its route is drawn.
pub fn import_file(
    conn: &mut Connection,
    path: &Path,
    imports_dir: &Path,
    language: &str,
) -> AppResult<(ImportOutcome, Option<WeatherPoint>)> {
    let file_id = file_id_for(path)?;
    if let Some(activity_id) = activity_by_file_id(conn, &file_id)? {
        return Ok((ImportOutcome::Duplicate { activity_id }, None));
    }
    let (xml, original) = read_as_tcx(path)?;
    let original = original.map(|(extension, bytes)| (format!("{file_id}.{extension}"), bytes));
    import_document(
        conn,
        &file_id,
        &xml,
        original.as_slice(),
        imports_dir,
        language,
    )
}

/// Imports a TCX document not known by its name; without any GPS it is kept for a drawn route.
fn import_document(
    conn: &mut Connection,
    file_id: &str,
    xml: &str,
    extra: &[(String, Vec<u8>)],
    imports_dir: &Path,
    language: &str,
) -> AppResult<(ImportOutcome, Option<WeatherPoint>)> {
    let activity = tcx::parse(xml)?;
    // Before it waits: a drawn route would not help.
    view_of(file_id, &activity.sport)?;
    if pending::needs_route(&activity) {
        let start = activity.samples[0].time.timestamp();
        if sources::was_deleted(conn, &Origin::of_file(file_id), start)? {
            return Ok((ImportOutcome::Deleted, None));
        }
        pending::keep(imports_dir, file_id, xml, extra)?;
        let file_id = file_id.to_string();
        return Ok((ImportOutcome::NeedsRoute { file_id }, None));
    }
    import_tcx(conn, file_id, xml, extra, imports_dir, language)
}

/// What became of an activity the iPhone sent.
#[derive(Debug, Clone, PartialEq)]
pub enum Received {
    /// Not here before: what the import made of it.
    New(ImportOutcome),
    /// Changed on the iPhone after the last change here, so its version replaced ours.
    Replaced { activity_id: i64 },
    /// Here already, and not older.
    Unchanged,
}

/// Takes an activity from the iPhone, last changed there at `changed` (Unix seconds). A new one
/// goes through the import with its duplicate check. For one stored under the same origin the
/// last change wins; title, comment and equipment stay, unless another sport can't use that
/// equipment ([`activities::move_to_view`]). A version without GPS never replaces one that has a
/// route.
pub fn receive(
    conn: &mut Connection,
    origin: &Origin,
    xml: &str,
    changed: i64,
    imports_dir: &Path,
    language: &str,
) -> AppResult<(Received, Option<WeatherPoint>)> {
    // The iPhone's clock may be ahead; nothing changed in the future.
    let changed = changed.min(chrono::Utc::now().timestamp());
    let activity = tcx::parse(xml)?;
    let start = activity
        .samples
        .first()
        .ok_or_else(|| AppError::Invalid("no times in this file".into()))?
        .time;
    if let Some(activity_id) = sources::by_origin(conn, origin)? {
        let newer = changed > activities::changed_at(conn, activity_id)?
            // Another recording under the same file name.
            && sources::same_start(conn, activity_id, start.timestamp())?
            && !pending::needs_route(&activity);
        if !newer {
            return Ok((Received::Unchanged, None));
        }
        let weather = replace_archive(conn, activity_id, xml, imports_dir, language)?;
        activities::set_changed_at(conn, activity_id, changed)?;
        return Ok((Received::Replaced { activity_id }, weather));
    }
    // Left out before as a copy.
    if let Some(activity_id) = sources::by_origin_or_copy(conn, origin)?
        && sources::same_start(conn, activity_id, start.timestamp())?
    {
        return Ok((Received::New(ImportOutcome::Similar { activity_id }), None));
    }
    let day = start.with_timezone(&chrono::Local).format("%Y-%m-%d");
    let file_id = origin.file_id(&day.to_string())?;
    let (outcome, weather) = import_document(conn, &file_id, xml, &[], imports_dir, language)?;
    if let ImportOutcome::Imported { activity_id } = outcome {
        activities::set_changed_at(conn, activity_id, changed)?;
    }
    Ok((Received::New(outcome), weather))
}

/// The archived TCX document of an activity.
pub fn archived_tcx(conn: &Connection, activity_id: i64, imports_dir: &Path) -> AppResult<String> {
    let file_id = archived_file_id(conn, activity_id)?;
    let path = archive::archive_path(imports_dir, &file_id);
    if !path.exists() {
        return Err(AppError::NotFound(format!("archived TCX file {file_id}")));
    }
    archive::read(&path)
}

/// Stores a new activity from a TCX document and archives it with `extra` files, unless it was
/// deleted before or an activity on the same day with about the same distance exists. A skipped
/// copy from the same time is remembered with that one, so deleting it covers both.
fn import_tcx(
    conn: &mut Connection,
    file_id: &str,
    xml: &str,
    extra: &[(String, Vec<u8>)],
    imports_dir: &Path,
    language: &str,
) -> AppResult<(ImportOutcome, Option<WeatherPoint>)> {
    let processed = process(file_id, xml, body_weight(conn)?)?;
    let origin = &processed.origin;
    let start = processed.file_start;
    if sources::was_deleted(conn, origin, start)? {
        return Ok((ImportOutcome::Deleted, None));
    }
    let day = processed
        .metrics
        .start
        .with_timezone(&chrono::Local)
        .format("%Y-%m-%d")
        .to_string();
    let mut same = similar_activity(conn, &day, processed.metrics.distance, start)?;
    if same.is_none() && sources::is_from_iphone(file_id) {
        let m = &processed.metrics;
        same = sources::copied_from_elsewhere(conn, None, start, m.distance, m.duration)?;
    }
    if let Some(activity_id) = same {
        sources::remember_skipped(conn, activity_id, origin, start)?;
        return Ok((ImportOutcome::Similar { activity_id }, None));
    }
    let activity_id = store(conn, &processed, None, language)?;
    archive::write_with(imports_dir, file_id, xml, extra)?;
    Ok((
        ImportOutcome::Imported { activity_id },
        weather_point(activity_id, &processed.segments),
    ))
}

/// Distance tolerance for [`similar_activity`]: sources measure the same route slightly
/// differently, so ±1 % (at least 50 m) counts as the same distance.
fn same_distance(a: f64, b: f64) -> bool {
    (a - b).abs() <= (0.01 * a.max(b)).max(0.05)
}

/// An existing activity on the same local day ("YYYY-MM-DD") with about the same distance (km);
/// of several, one recorded at `start` (Unix seconds) comes first.
pub fn similar_activity(
    conn: &Connection,
    day: &str,
    distance: f64,
    start: i64,
) -> AppResult<Option<i64>> {
    let mut stmt = conn.prepare(
        "SELECT id, distance FROM activities
         WHERE date(date, 'unixepoch', 'localtime') = ?1 AND distance IS NOT NULL",
    )?;
    let candidates: Vec<(i64, f64)> = stmt
        .query_map([day], |row| Ok((row.get(0)?, row.get(1)?)))?
        .collect::<Result<_, _>>()?;
    let mut first = None;
    for (id, d) in candidates {
        if !same_distance(d, distance) {
            continue;
        }
        if sources::same_start(conn, id, start)? {
            return Ok(Some(id));
        }
        first.get_or_insert(id);
    }
    Ok(first)
}

/// Start of an activity file. That of a TCX or GPX file is read from its first trackpoint time
/// without parsing the whole document (a GPX `<metadata>` time may differ, so the search starts at
/// the first `<trkpt`).
pub fn file_start(path: &Path) -> Option<chrono::DateTime<chrono::Utc>> {
    if has_extension(path, "fit") {
        let activity = fit::parse(&std::fs::read(path).ok()?).ok()?;
        return Some(activity.samples.first()?.time);
    }
    let xml = std::fs::read_to_string(path).ok()?;
    let (from, open, close) = if has_extension(path, "gpx") {
        (xml.find("<trkpt")?, "<time>", "</time>")
    } else {
        (0, "<Time>", "</Time>")
    };
    let start = from + xml[from..].find(open)? + open.len();
    let end = start + xml[start..].find(close)?;
    chrono::DateTime::parse_from_rfc3339(xml[start..end].trim())
        .ok()
        .map(|t| t.to_utc())
}

/// Recomputes an activity from its archived TCX. Title, comment, type detail and the assigned
/// shoe or bike are kept.
pub fn reimport(
    conn: &mut Connection,
    activity_id: i64,
    imports_dir: &Path,
    language: &str,
) -> AppResult<Option<WeatherPoint>> {
    let file_id: Option<String> = conn
        .query_row(
            "SELECT file_id FROM activities WHERE id = ?1",
            [activity_id],
            |row| row.get(0),
        )
        .optional()?
        .ok_or_else(|| AppError::NotFound(format!("activity {activity_id}")))?;
    let file_id = file_id.ok_or_else(|| {
        AppError::NotFound(format!("archived TCX file for activity {activity_id}"))
    })?;
    let xml = archive::read(&archive::archive_path(imports_dir, &file_id))?;
    let processed = process(&file_id, &xml, body_weight(conn)?)?;
    store(conn, &processed, Some(activity_id), language)?;
    Ok(weather_point(activity_id, &processed.segments))
}

fn archived_file_id(conn: &Connection, activity_id: i64) -> AppResult<String> {
    conn.query_row(
        "SELECT file_id FROM activities WHERE id = ?1",
        [activity_id],
        |row| row.get::<_, Option<String>>(0),
    )
    .optional()?
    .ok_or_else(|| AppError::NotFound(format!("activity {activity_id}")))?
    .ok_or_else(|| AppError::NotFound(format!("archived TCX file for activity {activity_id}")))
}

/// Samples and detected problems of an activity, for the route fix editor.
pub fn fix_source(
    conn: &Connection,
    activity_id: i64,
    imports_dir: &Path,
) -> AppResult<repair::FixSource> {
    let file_id = archived_file_id(conn, activity_id)?;
    let activity = tcx::parse(&archive::read(&archive::archive_path(
        imports_dir,
        &file_id,
    ))?)?;
    Ok(repair::source(
        &activity,
        revertible(imports_dir, &file_id).is_ok(),
    ))
}

/// The original TCX of a fixed activity, if it exists and can be computed (a file imported
/// without GPS can't be: its only route is the drawn one).
fn revertible(imports_dir: &Path, file_id: &str) -> AppResult<String> {
    let original = archive::original_path(imports_dir, file_id);
    if !original.exists() {
        return Err(AppError::NotFound(format!("original file of {file_id}")));
    }
    let xml = archive::read(&original)?;
    if pending::needs_route(&tcx::parse(&xml)?) {
        return Err(AppError::Invalid(
            "the original file has no GPS; redraw the route instead".into(),
        ));
    }
    Ok(xml)
}

/// Archives the track `fix` makes of an activity's track and recomputes the activity from it.
fn rewrite_activity(
    conn: &mut Connection,
    activity_id: i64,
    imports_dir: &Path,
    language: &str,
    fix: impl FnOnce(&tcx::TcxActivity) -> AppResult<tcx::TcxActivity>,
) -> AppResult<Option<WeatherPoint>> {
    let file_id = archived_file_id(conn, activity_id)?;
    let path = archive::archive_path(imports_dir, &file_id);
    let fixed = fix(&tcx::parse(&archive::read(&path)?)?)?;
    replace_archive(
        conn,
        activity_id,
        &tcx::write(&fixed),
        imports_dir,
        language,
    )
}

/// Puts another TCX document in place of an activity's archive (keeping the original archive the
/// first time) and recomputes the activity from it, like [`reimport`].
fn replace_archive(
    conn: &mut Connection,
    activity_id: i64,
    xml: &str,
    imports_dir: &Path,
    language: &str,
) -> AppResult<Option<WeatherPoint>> {
    let file_id = archived_file_id(conn, activity_id)?;
    let path = archive::archive_path(imports_dir, &file_id);
    // Fails before anything is written when the new track can't be stored.
    process(&file_id, xml, body_weight(conn)?)?;
    let original = archive::original_path(imports_dir, &file_id);
    if !original.exists() && path.exists() {
        std::fs::copy(&path, &original)?;
    }
    archive::write(imports_dir, &file_id, xml)?;
    recompute_changed(conn, activity_id, imports_dir, language)
}

/// [`reimport`] after the archive changed. The stored values may stay the same (a corrected
/// heart rate), so the change is recorded here.
fn recompute_changed(
    conn: &mut Connection,
    activity_id: i64,
    imports_dir: &Path,
    language: &str,
) -> AppResult<Option<WeatherPoint>> {
    let weather = reimport(conn, activity_id, imports_dir, language)?;
    activities::set_changed_at(conn, activity_id, chrono::Utc::now().timestamp())?;
    Ok(weather)
}

/// Applies drawn routes to an activity and recomputes it.
pub fn fix_activity(
    conn: &mut Connection,
    activity_id: i64,
    edits: &[repair::FixEdit],
    imports_dir: &Path,
    language: &str,
) -> AppResult<Option<WeatherPoint>> {
    rewrite_activity(conn, activity_id, imports_dir, language, |activity| {
        repair::apply(activity, edits)
    })
}

/// Corrects the heart rate or steps of stretches of an activity and recomputes it.
pub fn fix_samples(
    conn: &mut Connection,
    activity_id: i64,
    edits: &[repair::SampleEdit],
    imports_dir: &Path,
    language: &str,
) -> AppResult<Option<WeatherPoint>> {
    rewrite_activity(conn, activity_id, imports_dir, language, |activity| {
        repair::apply_samples(activity, edits)
    })
}

/// Puts the archive from before the first fix back and recomputes the activity from it.
pub fn revert_fix(
    conn: &mut Connection,
    activity_id: i64,
    imports_dir: &Path,
    language: &str,
) -> AppResult<Option<WeatherPoint>> {
    let file_id = archived_file_id(conn, activity_id)?;
    revertible(imports_dir, &file_id)?;
    let original = archive::original_path(imports_dir, &file_id);
    std::fs::rename(&original, archive::archive_path(imports_dir, &file_id))?;
    recompute_changed(conn, activity_id, imports_dir, language)
}

/// Route outline of an activity from its archived TCX.
pub fn route_outline(
    conn: &Connection,
    activity_id: i64,
    imports_dir: &Path,
) -> AppResult<Option<outline::RouteOutline>> {
    let file_id: Option<String> = conn
        .query_row(
            "SELECT file_id FROM activities WHERE id = ?1",
            [activity_id],
            |row| row.get(0),
        )
        .optional()?
        .flatten();
    let Some(file_id) = file_id else {
        return Ok(None);
    };
    let path = archive::archive_path(imports_dir, &file_id);
    if !path.exists() {
        return Ok(None);
    }
    Ok(outline::outline(
        &tcx::parse(&archive::read(&path)?)?.points,
    ))
}

fn weather_point(activity_id: i64, segments: &[Segment]) -> Option<WeatherPoint> {
    let middle = segments.get(segments.len() / 2)?;
    Some(WeatherPoint {
        activity_id,
        latitude: middle.latitude,
        longitude: middle.longitude,
        date: middle.time_start.format("%Y-%m-%d").to_string(),
    })
}

/// Runs `update` in its own transaction for every activity with an archived TCX, with the
/// activity recomputed from it. Activities whose file is missing or no longer parses are
/// skipped. Returns how many were updated.
///
/// The database is only locked per activity, so the app stays usable while this runs.
fn update_archived(
    db: &Db,
    imports_dir: &Path,
    update: impl Fn(&Transaction, i64, &Processed) -> AppResult<()>,
) -> AppResult<usize> {
    let (weight, activities) = {
        let conn = db.conn()?;
        let mut stmt =
            conn.prepare("SELECT id, file_id FROM activities WHERE file_id IS NOT NULL")?;
        let activities: Vec<(i64, String)> = stmt
            .query_map([], |row| Ok((row.get(0)?, row.get(1)?)))?
            .collect::<Result<_, _>>()?;
        (body_weight(&conn)?, activities)
    };
    let mut updated = 0;
    for (activity_id, file_id) in activities {
        let path = archive::archive_path(imports_dir, &file_id);
        let Ok(processed) = archive::read(&path).and_then(|xml| process(&file_id, &xml, weight))
        else {
            continue;
        };
        let mut conn = db.conn()?;
        let tx = conn.transaction()?;
        update(&tx, activity_id, &processed)?;
        tx.commit()?;
        updated += 1;
    }
    Ok(updated)
}

/// Finds the passes over a new route segment in every archived activity that comes near it.
/// Like [`update_archived`], the database is only locked per activity. Returns how many
/// activities pass over it.
pub fn match_segment(db: &Db, imports_dir: &Path, segment_id: i64) -> AppResult<usize> {
    let (view, shape, weight, candidates) = {
        let conn = db.conn()?;
        let (view, shape) = route_segments::shape(&conn, segment_id)?;
        let candidates = route_segments::candidate_activities(&conn, segment_id)?;
        (view, shape, body_weight(&conn)?, candidates)
    };
    let mut matched = 0;
    for (activity_id, file_id) in candidates {
        let path = archive::archive_path(imports_dir, &file_id);
        let Ok(activity) = archive::read(&path).and_then(|xml| tcx::parse(&xml)) else {
            continue;
        };
        if activity.points.len() < 2 {
            continue;
        }
        let track = Track::of_file(&file_id, activity, view, weight);
        let efforts = segment_match::find_efforts(&shape, &track);
        let mut conn = db.conn()?;
        let tx = conn.transaction()?;
        route_segments::store_segment_efforts(&tx, segment_id, activity_id, &efforts)?;
        tx.commit()?;
        matched += usize::from(!efforts.is_empty());
    }
    Ok(matched)
}

/// Recomputes calories and power (activity, per-type row and segments) of every activity with
/// an archived TCX, leaving everything else as it is, so edits survive.
pub fn recompute_energy(db: &Db, imports_dir: &Path) -> AppResult<usize> {
    update_archived(db, imports_dir, |tx, activity_id, processed| {
        let table = processed
            .view
            .table()
            .expect("process() rejects activities without a view");
        tx.execute(
            "UPDATE activities SET calories = ?1 WHERE id = ?2",
            params![processed.metrics.calories, activity_id],
        )?;
        tx.execute(
            &format!("UPDATE {table} SET avg_power = ?1 WHERE activity_id = ?2"),
            params![processed.metrics.avg_power, activity_id],
        )?;
        // `activity_details.activity_id` is a TEXT column.
        for (index, segment) in processed.segments.iter().enumerate() {
            tx.execute(
                "UPDATE activity_details SET seg_avg_power = ?1
                 WHERE activity_id = ?2 AND segment_id = ?3",
                params![segment.avg_power, activity_id.to_string(), index as i64],
            )?;
        }
        Ok(())
    })
}

/// Fills in the grade-adjusted pace (activity and splits) of every run and walk with an
/// archived TCX, imported before it was computed. Nothing else is touched, so edits survive.
pub fn recompute_grade_adjusted_pace(db: &Db, imports_dir: &Path) -> AppResult<usize> {
    update_archived(db, imports_dir, |tx, activity_id, processed| {
        if processed.view == ViewMode::Cycling {
            return Ok(());
        }
        let table = processed
            .view
            .table()
            .expect("process() rejects activities without a view");
        tx.execute(
            &format!("UPDATE {table} SET avg_gap = ?1 WHERE activity_id = ?2"),
            params![
                processed.metrics.avg_gap.map(metrics::format_min_sec),
                activity_id
            ],
        )?;
        // `activity_details.activity_id` is a TEXT column.
        for (index, segment) in processed.segments.iter().enumerate() {
            tx.execute(
                "UPDATE activity_details SET seg_avg_gap = ?1
                 WHERE activity_id = ?2 AND segment_id = ?3",
                params![segment.avg_gap, activity_id.to_string(), index as i64],
            )?;
        }
        Ok(())
    })
}

/// Recomputes what pauses, standing still and the segment cuts got wrong before: calories,
/// total steps, the segments and the best segments. Title, distance, duration and the other
/// fields the edit page saves are left as they are.
pub fn recompute_pauses_and_segments(db: &Db, imports_dir: &Path) -> AppResult<usize> {
    update_archived(db, imports_dir, |tx, activity_id, processed| {
        tx.execute(
            "UPDATE activities SET calories = ?1 WHERE id = ?2",
            params![processed.metrics.calories, activity_id],
        )?;
        if processed.view != ViewMode::Cycling {
            let table = processed
                .view
                .table()
                .expect("process() rejects activities without a view");
            tx.execute(
                &format!("UPDATE {table} SET total_steps = ?1 WHERE activity_id = ?2"),
                params![processed.metrics.total_steps, activity_id],
            )?;
        }
        store_segments(tx, activity_id, &processed.segments)?;
        store_best_segments(tx, processed, activity_id)
    })
}

/// Re-imports every activity whose archived TCX has a clock jump (see `tcx::parse`), which put
/// it on the wrong day. Activities edited since are left alone, their date may be corrected by
/// hand. A title still generated from the wrong start is generated again. Returns where to
/// look the weather up again.
pub fn fix_clock_jumps(
    db: &Db,
    imports_dir: &Path,
    language: &str,
) -> AppResult<Vec<WeatherPoint>> {
    let activities: Vec<(i64, String, i64, String, String)> = {
        let conn = db.conn()?;
        let mut stmt = conn.prepare(
            "SELECT id, file_id, date, title, activity_type FROM activities
             WHERE file_id IS NOT NULL AND edited = 0",
        )?;
        stmt.query_map([], |row| {
            Ok((
                row.get(0)?,
                row.get(1)?,
                row.get(2)?,
                row.get(3)?,
                row.get(4)?,
            ))
        })?
        .collect::<Result<_, _>>()?
    };
    let mut weather = Vec::new();
    for (activity_id, file_id, date, title, activity_type) in activities {
        let path = archive::archive_path(imports_dir, &file_id);
        let Ok(activity) = archive::read(&path).and_then(|xml| tcx::parse(&xml)) else {
            continue;
        };
        if activity.clock_jumps == 0 {
            continue;
        }
        let view = ViewMode::from_activity_type(&activity_type);
        let old_title = chrono::DateTime::from_timestamp(date, 0)
            .map(|start| metrics::activity_title(view, start, language));
        let mut conn = db.conn()?;
        weather.extend(reimport(&mut conn, activity_id, imports_dir, language)?);
        if old_title.as_deref() == Some(title.as_str()) {
            let start: i64 = conn.query_row(
                "SELECT date FROM activities WHERE id = ?1",
                [activity_id],
                |row| row.get(0),
            )?;
            if let Some(start) = chrono::DateTime::from_timestamp(start, 0) {
                conn.execute(
                    "UPDATE activities SET title = ?1 WHERE id = ?2",
                    params![metrics::activity_title(view, start, language), activity_id],
                )?;
            }
        }
        // The old summary was written for the wrong day.
        ai_summaries::delete(&conn, activity_id)?;
    }
    Ok(weather)
}

/// Counts every activity whose recording was corrected (its original file is kept) as changed
/// now. Migration 68 can't see the files and dated it to its start, so any version from the
/// iPhone would have replaced the correction.
fn date_corrected_files(db: &Db, imports_dir: &Path) -> AppResult<()> {
    let mut conn = db.conn()?;
    let tx = conn.transaction()?;
    let activities: Vec<(i64, String)> = tx
        .prepare("SELECT id, file_id FROM activities WHERE file_id <> ''")?
        .query_map([], |row| Ok((row.get(0)?, row.get(1)?)))?
        .collect::<Result<_, _>>()?;
    let now = chrono::Utc::now().timestamp();
    for (activity_id, file_id) in activities {
        if archive::original_path(imports_dir, &file_id).exists() {
            activities::set_changed_at(&tx, activity_id, now)?;
        }
    }
    tx.commit()?;
    Ok(())
}

/// Gives the activities the iPhone sent the distance that was measured where their route is far off
/// (see [`Track::of_file`]), with speed, paces, splits, best segments and passes. One whose distance
/// the user changed stays as it is.
///
/// The recordings didn't change, so the iPhone isn't told.
fn correct_measured_distances(db: &Db, imports_dir: &Path) -> AppResult<()> {
    let (weight, activities) = {
        let conn = db.conn()?;
        let activities: Vec<(i64, String)> = conn
            .prepare("SELECT id, file_id FROM activities WHERE file_id IS NOT NULL ORDER BY id")?
            .query_map([], |row| Ok((row.get(0)?, row.get(1)?)))?
            .collect::<Result<_, _>>()?;
        (body_weight(&conn)?, activities)
    };
    for (activity_id, file_id) in activities {
        if !sources::is_from_iphone(&file_id) {
            continue;
        }
        let path = archive::archive_path(imports_dir, &file_id);
        let Ok(p) = archive::read(&path).and_then(|xml| process(&file_id, &xml, weight)) else {
            continue;
        };
        let before = Track::new(p.track.points.clone(), p.view, weight).total_km;
        if (before - p.track.total_km).abs() < 0.01 {
            continue;
        }
        let mut conn = db.conn()?;
        let stored = activities::distance_of(&conn, activity_id)?;
        if (stored - before).abs() > 0.02 {
            continue;
        }
        let recorded = activities::changed_at(&conn, activity_id)?;
        let tx = conn.transaction()?;
        tx.execute(
            "UPDATE activities SET distance = ?1, calories = ?2 WHERE id = ?3",
            params![p.metrics.distance, p.metrics.calories, activity_id],
        )?;
        activities::add_to_equipment(&tx, activity_id, p.metrics.distance - stored)?;
        store_type_row(&tx, &p, activity_id)?;
        store_segments(&tx, activity_id, &p.segments)?;
        store_best_segments(&tx, &p, activity_id)?;
        route_segments::store_efforts(&tx, activity_id, &p.track)?;
        // Over what the trigger just noted.
        activities::set_changed_at(&tx, activity_id, recorded)?;
        tx.commit()?;
    }
    Ok(())
}

/// Removes activities of the iPhone that are a second copy of one from elsewhere
/// ([`sources::copied_from_elsewhere`]), unless the user did something with them.
fn remove_iphone_copies(db: &Db, imports_dir: &Path) -> AppResult<()> {
    let activities: Vec<(i64, String, i64, f64, f64)> = db
        .conn()?
        .prepare(
            "SELECT id, file_id, COALESCE(file_start, CAST(date AS INTEGER)), distance, duration
             FROM activities WHERE file_id IS NOT NULL AND distance > 0 AND duration > 0 ORDER BY id",
        )?
        .query_map([], |row| {
            Ok((
                row.get(0)?,
                row.get(1)?,
                row.get(2)?,
                row.get(3)?,
                row.get(4)?,
            ))
        })?
        .collect::<Result<_, _>>()?;
    for (id, file_id, start, distance, duration) in activities {
        if !sources::is_from_iphone(&file_id) {
            continue;
        }
        let mut conn = db.conn()?;
        let duration = duration as i64;
        if let Some(kept) =
            sources::copied_from_elsewhere(&conn, Some(id), start, distance, duration)?
            && !activities::is_used(&conn, id)?
        {
            activities::delete_copy(&mut conn, id, kept)?;
            let path = archive::archive_path(imports_dir, &file_id);
            if path.exists() {
                std::fs::remove_file(path)?;
            }
        }
    }
    Ok(())
}

fn data_fix_applied(db: &Db, name: &str) -> AppResult<bool> {
    Ok(db.conn()?.query_row(
        "SELECT EXISTS (SELECT 1 FROM data_fixes WHERE name = ?1)",
        [name],
        |row| row.get(0),
    )?)
}

fn mark_data_fix(db: &Db, name: &str) -> AppResult<()> {
    db.conn()?.execute(
        "INSERT OR IGNORE INTO data_fixes (name, applied) VALUES (?1, ?2)",
        params![name, chrono::Utc::now().timestamp()],
    )?;
    Ok(())
}

/// Paces and pauses ("MM:SS") that were rounded to 60 seconds, such as "08:60", become the next
/// minute.
fn normalise_paces(db: &Db) -> AppResult<()> {
    let mut conn = db.conn()?;
    let tx = conn.transaction()?;
    for table in ["runs", "walking", "cycling"] {
        for column in ["avg_pace", "fastest_pace", "slowest_pace", "pause"] {
            let seconds = format!(
                "(CAST({column} AS INTEGER) * 60
                    + CAST(substr({column}, instr({column}, ':') + 1) AS INTEGER))"
            );
            tx.execute(
                &format!(
                    "UPDATE {table}
                     SET {column} = printf('%02d:%02d', {seconds} / 60, {seconds} % 60)
                     WHERE {column} GLOB '[0-9]*:60'"
                ),
                [],
            )?;
        }
    }
    tx.commit()?;
    Ok(())
}

/// Clears the pair of heart rates that earlier versions stored as real values although it was only
/// the example in the form. The triggers on `users` date that, so it reaches the iPhone, too.
fn clear_placeholder_heart_rates(db: &Db) -> AppResult<()> {
    db.conn()?.execute(
        "UPDATE users SET hr_min = NULL, hr_max = NULL WHERE hr_min = 110 AND hr_max = 220",
        [],
    )?;
    Ok(())
}

/// Corrects what earlier versions stored, each fix once per database: paces of 60 seconds
/// ([`normalise_paces`]), the heart rates of the form's example
/// ([`clear_placeholder_heart_rates`]), when corrected recordings
/// changed ([`date_corrected_files`]), activities dated by a clock jump
/// ([`fix_clock_jumps`]), calories and power from the ACSM estimates
/// ([`recompute_energy`]), pauses and segment cuts ([`recompute_pauses_and_segments`]), then
/// best segments across a clock running backwards, then the grade-adjusted pace
/// ([`recompute_grade_adjusted_pace`]), then the start of each activity's file, then the
/// distances of activities from the iPhone ([`correct_measured_distances`]), then
/// their copies ([`remove_iphone_copies`]). Returns where to look the weather up again.
pub fn apply_data_fixes(
    db: &Db,
    imports_dir: &Path,
    language: &str,
) -> AppResult<Vec<WeatherPoint>> {
    let mut weather = Vec::new();
    // Quick, and the app shows stored paces as they are.
    if !data_fix_applied(db, "paces-60")? {
        normalise_paces(db)?;
        mark_data_fix(db, "paces-60")?;
    }
    if !data_fix_applied(db, "heart-rate-placeholders")? {
        clear_placeholder_heart_rates(db)?;
        mark_data_fix(db, "heart-rate-placeholders")?;
    }
    // First and quick: an iPhone may already be sending its versions.
    if !data_fix_applied(db, "corrected-files")? {
        date_corrected_files(db, imports_dir)?;
        mark_data_fix(db, "corrected-files")?;
    }
    if !data_fix_applied(db, "clock-jumps")? {
        weather = fix_clock_jumps(db, imports_dir, language)?;
        mark_data_fix(db, "clock-jumps")?;
    }
    if !data_fix_applied(db, "energy-acsm")? {
        recompute_energy(db, imports_dir)?;
        mark_data_fix(db, "energy-acsm")?;
    }
    if !data_fix_applied(db, "pauses-and-segments")? {
        recompute_pauses_and_segments(db, imports_dir)?;
        mark_data_fix(db, "pauses-and-segments")?;
    }
    // Best segments no longer span a segment whose clock ran backwards.
    if !data_fix_applied(db, "best-segments-clock")? {
        update_archived(db, imports_dir, |tx, activity_id, processed| {
            store_best_segments(tx, processed, activity_id)
        })?;
        mark_data_fix(db, "best-segments-clock")?;
    }
    if !data_fix_applied(db, "grade-adjusted-pace")? {
        recompute_grade_adjusted_pace(db, imports_dir)?;
        mark_data_fix(db, "grade-adjusted-pace")?;
    }
    // Activities from before the upgrade learn when their file starts, see `db::sources`.
    if !data_fix_applied(db, "file-start")? {
        update_archived(db, imports_dir, |tx, activity_id, processed| {
            tx.execute(
                "UPDATE activities SET file_start = ?1 WHERE id = ?2",
                params![processed.file_start, activity_id],
            )?;
            Ok(())
        })?;
        mark_data_fix(db, "file-start")?;
    }
    // After the start of the files, which tells copies.
    if !data_fix_applied(db, "measured-distances")? {
        correct_measured_distances(db, imports_dir)?;
        mark_data_fix(db, "measured-distances")?;
    }
    // After the distances, which can hide a copy.
    if !data_fix_applied(db, "iphone-copies")? {
        remove_iphone_copies(db, imports_dir)?;
        mark_data_fix(db, "iphone-copies")?;
    }
    Ok(weather)
}

/// Writes the activity, its per-type row, segments, best segments and passes over route
/// segments in one transaction.
pub(crate) fn store(
    conn: &mut Connection,
    p: &Processed,
    existing: Option<i64>,
    language: &str,
) -> AppResult<i64> {
    let m = &p.metrics;
    let tx = conn.transaction()?;
    let activity_id = match existing {
        None => {
            tx.execute(
                "INSERT INTO activities (distance, activity_type, comment, title, duration, date,
                    calories, file_id, elevation_gain, edited, new, source, source_id, file_start,
                    added_at)
                 VALUES (?1, ?2, '', ?3, ?4, ?5, ?6, ?7, ?8, 0, 1, ?9, ?10, ?11, ?12)",
                params![
                    m.distance,
                    p.sport,
                    metrics::activity_title(p.view, m.start, language),
                    m.duration,
                    m.start.timestamp(),
                    m.calories,
                    p.file_id,
                    m.elevation_gain,
                    p.origin.source,
                    p.origin.id,
                    p.file_start,
                    chrono::Utc::now().timestamp()
                ],
            )?;
            tx.last_insert_rowid()
        }
        Some(id) => {
            activities::move_to_view(&tx, id, p.view)?;
            let previous = activities::distance_of(&tx, id)?;
            tx.execute(
                "UPDATE activities SET distance = ?1, activity_type = ?2, duration = ?3, date = ?4,
                    calories = ?5, elevation_gain = ?6
                 WHERE id = ?7",
                params![
                    m.distance,
                    p.sport,
                    m.duration,
                    m.start.timestamp(),
                    m.calories,
                    m.elevation_gain,
                    id
                ],
            )?;
            activities::add_to_equipment(&tx, id, m.distance - previous)?;
            id
        }
    };
    store_type_row(&tx, p, activity_id)?;
    store_segments(&tx, activity_id, &p.segments)?;
    store_best_segments(&tx, p, activity_id)?;
    route_segments::store_efforts(&tx, activity_id, &p.track)?;
    tracks::store(&tx, activity_id, &tracks::encode_track(&p.track.points))?;
    tx.commit()?;
    Ok(activity_id)
}

fn store_type_row(tx: &Transaction, p: &Processed, activity_id: i64) -> AppResult<()> {
    let m = &p.metrics;
    let table = p
        .view
        .table()
        .expect("process() rejects activities without a view");
    let has_steps = p.view != ViewMode::Cycling;
    let exists: bool = tx.query_row(
        &format!("SELECT EXISTS (SELECT 1 FROM {table} WHERE activity_id = ?1)"),
        [activity_id],
        |row| row.get(0),
    )?;
    let paces = [
        metrics::format_min_sec(m.avg_pace),
        metrics::format_min_sec(m.fastest_pace),
        metrics::format_min_sec(m.slowest_pace),
        metrics::format_min_sec(m.pause_minutes),
    ];
    let steps = if has_steps {
        ", avg_steps = ?10, total_steps = ?11, avg_gap = ?12"
    } else {
        ""
    };
    if !exists {
        tx.execute(
            &format!(
                "INSERT INTO {table} (activity_id, elevation_gain, avg_speed) VALUES (?1, 0, 0)"
            ),
            [activity_id],
        )?;
    }
    let sql = format!(
        "UPDATE {table} SET elevation_gain = ?2, avg_speed = ?3, avg_power = ?4,
            avg_heart_rate = ?5, avg_pace = ?6, fastest_pace = ?7, slowest_pace = ?8,
            pause = ?9{steps}
         WHERE activity_id = ?1"
    );
    let mut values: Vec<rusqlite::types::Value> = vec![
        activity_id.into(),
        m.elevation_gain.into(),
        m.avg_speed.into(),
        m.avg_power.into(),
        m.avg_heart_rate.into(),
    ];
    values.extend(paces.into_iter().map(Into::into));
    if has_steps {
        values.push(m.avg_steps.into());
        values.push(m.total_steps.into());
        values.push(m.avg_gap.map(metrics::format_min_sec).into());
    }
    tx.execute(&sql, rusqlite::params_from_iter(values))?;
    Ok(())
}

fn store_segments(tx: &Transaction, activity_id: i64, segments: &[Segment]) -> AppResult<()> {
    // `activity_details.activity_id` is a TEXT column.
    let id = activity_id.to_string();
    tx.execute("DELETE FROM activity_details WHERE activity_id = ?1", [&id])?;
    let mut insert = tx.prepare(
        "INSERT INTO activity_details (activity_id, segment_id, seg_latitude, seg_longitude,
            seg_avg_heart_rate, seg_avg_power, seg_avg_speed, seg_avg_pace, seg_avg_steps,
            seg_distance, seg_time_start, seg_time_end, seg_elevation_gain, seg_avg_gap)
         VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, ?13, ?14)",
    )?;
    for (index, s) in segments.iter().enumerate() {
        insert.execute(params![
            id,
            index as i64,
            s.latitude,
            s.longitude,
            s.avg_heart_rate,
            s.avg_power,
            s.avg_speed,
            s.avg_pace,
            s.avg_steps,
            s.distance,
            segments::format_time(s.time_start),
            segments::format_time(s.time_end),
            s.elevation_gain,
            s.avg_gap
        ])?;
    }
    Ok(())
}

/// Replaces the activity's rows in `best_performances` so that a re-import leaves no
/// duplicates.
fn store_best_segments(tx: &Transaction, p: &Processed, activity_id: i64) -> AppResult<()> {
    tx.execute(
        "DELETE FROM best_performances WHERE activity_id = ?1",
        [activity_id],
    )?;
    let view_name = serde_json::to_value(p.view)?
        .as_str()
        .unwrap_or_default()
        .to_string();
    for best in segments::best_segments(&p.segments, performances::segment_distances(p.view)) {
        tx.execute(
            "INSERT INTO best_performances (activity_id, distance, best_time, date_time,
                activity_type)
             VALUES (?1, ?2, ?3, ?4, ?5)",
            params![
                activity_id,
                best.distance,
                best.pace,
                segments::format_time(best.time_start),
                view_name
            ],
        )?;
    }
    Ok(())
}

#[cfg(test)]
mod regression_tests;
