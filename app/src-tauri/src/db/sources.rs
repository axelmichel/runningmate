//! Where an activity comes from (`activities.source` and `source_id`), the other copies of it
//! skipped on import (`skipped_sources`), and the sources of deleted activities
//! (`deleted_sources`), so they aren't imported again.

use rusqlite::{Connection, OptionalExtension, params};
use serde::Serialize;

use super::connectors::{Direction, GARMIN};
use crate::error::{AppError, AppResult};

/// A file picked by the user or found in the sync folder; its ID is the file name without
/// extension.
pub const FILE: &str = "file";

/// Starts the `file_id` of an activity the iPhone sent, followed by `{source}.{id}`.
const IPHONE_PREFIX: &str = "iphone-sync.";

/// Whether the iPhone sent the activity with this `file_id`. Garmin's own downloads keep their name,
/// so one the iPhone passed on isn't told apart.
pub fn is_from_iphone(file_id: &str) -> bool {
    file_id.starts_with(IPHONE_PREFIX)
}

/// Recordings starting this far apart (seconds) or closer count as the same one. File names say
/// less than a service's IDs (another activity may come as `activity.tcx` again), and the same
/// distance on the same day may be the way to work and back.
const SAME_START_SECONDS: i64 = 600;

/// Garmin's copy of an upload is the uploaded file, so it starts when that does.
const SAME_FILE_SECONDS: i64 = 60;

/// The source of an activity and the source's own ID for it.
#[derive(Debug, Clone, PartialEq)]
pub struct Origin {
    pub source: String,
    pub id: Option<String>,
}

impl Origin {
    /// The origin a `file_id` tells: Garmin downloads are named
    /// `garmin_activity_{date}_{id}`, activities from the iPhone as in
    /// [`Self::file_id`], anything else is a file.
    pub fn of_file(file_id: &str) -> Self {
        if let Some((source, id)) = file_id
            .strip_prefix(IPHONE_PREFIX)
            .and_then(|rest| rest.split_once('.'))
            .filter(|(source, id)| !source.is_empty() && !id.is_empty())
        {
            return Self {
                source: source.into(),
                id: Some(id.into()),
            };
        }
        let garmin_id = file_id
            .strip_prefix("garmin_activity_")
            .and_then(|rest| rest.split_once('_'))
            .map(|(_, id)| id)
            .filter(|id| !id.is_empty() && id.bytes().all(|b| b.is_ascii_digit()));
        match garmin_id {
            Some(id) => Self {
                source: GARMIN.into(),
                id: Some(id.into()),
            },
            None => Self {
                source: FILE.into(),
                id: Some(file_id.into()),
            },
        }
    }

    /// The origin of an activity the iPhone names by `source` and `id`. A Garmin download picked
    /// as a file is still Garmin's activity.
    pub fn from_iphone(source: &str, id: &str) -> Self {
        if source == FILE {
            return Self::of_file(id);
        }
        Self {
            source: source.into(),
            id: Some(id.into()),
        }
    }

    /// The `file_id` to archive a new activity of this origin under; [`Self::of_file`] tells the
    /// origin from it again. `day` is its local start day, "YYYY-MM-DD". Source and ID come from
    /// outside and become a file name, so one that could leave the imports folder is refused.
    pub fn file_id(&self, day: &str) -> AppResult<String> {
        let id = self.id.as_deref().unwrap_or_default();
        let source_is_name = self
            .source
            .bytes()
            .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'-' || b == b'_');
        if !(1..=32).contains(&self.source.len())
            || !source_is_name
            || !(1..=150).contains(&id.len())
            || id.starts_with('.')
            || id.contains(['/', '\\'])
            || id.chars().any(char::is_control)
        {
            return Err(AppError::Invalid("invalid source or id".into()));
        }
        let garmin = format!("garmin_activity_{day}_{id}");
        Ok(if self.source == FILE {
            id.into()
        } else if Self::of_file(&garmin) == *self {
            garmin
        } else {
            format!("{IPHONE_PREFIX}{}.{id}", self.source)
        })
    }
}

/// The stored origin of an activity; for rows without one (written by an earlier version
/// after the upgrade) what the file name tells.
pub fn origin(conn: &Connection, activity_id: i64) -> AppResult<Option<Origin>> {
    let row: Option<(Option<String>, Option<String>, Option<String>)> = conn
        .query_row(
            "SELECT source, source_id, file_id FROM activities WHERE id = ?1",
            [activity_id],
            |row| Ok((row.get(0)?, row.get(1)?, row.get(2)?)),
        )
        .optional()?;
    Ok(row.and_then(|(source, id, file_id)| match source {
        Some(source) => Some(Origin { source, id }),
        None => file_id.map(|file_id| Origin::of_file(&file_id)),
    }))
}

/// When the activity's recording starts (Unix seconds): the first time in its file, which
/// stays when the date is edited or a route is drawn. Rows without one use the date.
fn start_of(conn: &Connection, activity_id: i64) -> AppResult<i64> {
    Ok(conn.query_row(
        "SELECT COALESCE(file_start, CAST(date AS INTEGER), 0) FROM activities WHERE id = ?1",
        [activity_id],
        |row| row.get(0),
    )?)
}

/// Whether two starts (Unix seconds) can be the same recording's.
pub fn starts_match(a: i64, b: i64) -> bool {
    (a - b).abs() <= SAME_START_SECONDS
}

/// Whether a copy starting at `start` can be the recording stored as `activity_id`.
pub fn same_start(conn: &Connection, activity_id: i64, start: i64) -> AppResult<bool> {
    Ok(starts_match(start_of(conn, activity_id)?, start))
}

/// The activity stored under exactly this origin, not one that only has a copy or link of it.
pub fn by_origin(conn: &Connection, origin: &Origin) -> AppResult<Option<i64>> {
    let stored: Option<i64> = conn
        .query_row(
            "SELECT id FROM activities WHERE source = ?1 AND source_id = ?2",
            params![origin.source, origin.id],
            |row| row.get(0),
        )
        .optional()?;
    if stored.is_some() {
        return Ok(stored);
    }
    // Rows without a source, see `origin`.
    let mut unnamed =
        conn.prepare("SELECT id, file_id FROM activities WHERE source IS NULL AND file_id <> ''")?;
    for row in unnamed.query_map([], |row| Ok((row.get(0)?, row.get::<_, String>(1)?)))? {
        let (id, file_id) = row?;
        if Origin::of_file(&file_id) == *origin {
            return Ok(Some(id));
        }
    }
    Ok(None)
}

/// The activity a device knows as `origin` and starting at `start` (Unix seconds): under its own
/// origin, a skipped copy's or a linked service's. A service's own ID tells it alone; a file
/// name or a link doesn't (see [`remember_deleted`]), so those need about the same start, the
/// recorded or the edited one.
pub fn known_as(conn: &Connection, origin: &Origin, start: i64) -> AppResult<Option<i64>> {
    if let Some(id) = by_origin(conn, origin)? {
        let edited: i64 = conn.query_row(
            "SELECT COALESCE(CAST(date AS INTEGER), 0) FROM activities WHERE id = ?1",
            [id],
            |row| row.get(0),
        )?;
        if origin.source != FILE || same_start(conn, id, start)? || starts_match(edited, start) {
            return Ok(Some(id));
        }
    }
    let copies: Vec<i64> = conn
        .prepare(
            "SELECT activity_id FROM skipped_sources WHERE source = ?1 AND source_id = ?2
             UNION
             SELECT activity_id FROM connector_links WHERE connector = ?1 AND remote_id = ?2",
        )?
        .query_map(params![origin.source, origin.id], |row| row.get(0))?
        .collect::<Result<_, _>>()?;
    for id in copies {
        if same_start(conn, id, start)? {
            return Ok(Some(id));
        }
    }
    Ok(None)
}

/// Remembers a copy left out as similar to `activity_id`, so deleting that one covers it too.
/// `start` (Unix seconds) is the copy's own; one recorded at another time is another activity
/// and is not remembered.
pub fn remember_skipped(
    conn: &Connection,
    activity_id: i64,
    origin: &Origin,
    start: i64,
) -> AppResult<()> {
    if let Some(id) = &origin.id
        && same_start(conn, activity_id, start)?
    {
        conn.execute(
            "INSERT OR IGNORE INTO skipped_sources (activity_id, source, source_id, start)
             VALUES (?1, ?2, ?3, ?4)",
            params![activity_id, origin.source, id, start],
        )?;
    }
    Ok(())
}

/// Lets the sources of a second copy count as skipped copies of `kept`, before the copy is deleted.
pub fn move_to(conn: &Connection, copy: i64, kept: i64) -> AppResult<()> {
    if let Some(origin) = origin(conn, copy)? {
        remember_skipped(conn, kept, &origin, start_of(conn, copy)?)?;
    }
    conn.execute(
        "UPDATE OR REPLACE skipped_sources SET activity_id = ?1 WHERE activity_id = ?2",
        [kept, copy],
    )?;
    Ok(())
}

/// How much two devices can differ over the same way, as a share of the longer one.
const COPY_DISTANCE: f64 = 0.15;
const COPY_DURATION: f64 = 0.1;

/// The activity from elsewhere that a recording of the iPhone is a second copy of: started at about the
/// same time (`start`, Unix seconds) and about as long. Two devices measure the same way less alike than
/// two files of one recording are, but nobody does two at once. `itself` is left out.
pub fn copied_from_elsewhere(
    conn: &Connection,
    itself: Option<i64>,
    start: i64,
    distance: f64,
    duration: i64,
) -> AppResult<Option<i64>> {
    let others: Vec<(i64, f64, f64, String)> = conn
        .prepare(
            "SELECT id, distance, duration, COALESCE(file_id, '') FROM activities
             WHERE id IS NOT ?1 AND distance > 0 AND duration > 0
                AND ABS(COALESCE(file_start, CAST(date AS INTEGER), 0) - ?2) <= ?3
             ORDER BY ABS(COALESCE(file_start, CAST(date AS INTEGER), 0) - ?2), id",
        )?
        .query_map(params![itself, start, SAME_START_SECONDS], |row| {
            Ok((row.get(0)?, row.get(1)?, row.get(2)?, row.get(3)?))
        })?
        .collect::<Result<_, _>>()?;
    let alike = |a: f64, b: f64, share: f64| (a - b).abs() <= share * a.max(b);
    Ok(others
        .into_iter()
        .find(|(_, km, seconds, file_id)| {
            !is_from_iphone(file_id)
                && alike(*km, distance, COPY_DISTANCE)
                && alike(*seconds, duration as f64, COPY_DURATION)
        })
        .map(|(id, ..)| id))
}

/// Like [`by_origin`], also for a copy that was left out as the same recording.
pub fn by_origin_or_copy(conn: &Connection, origin: &Origin) -> AppResult<Option<i64>> {
    if let Some(id) = by_origin(conn, origin)? {
        return Ok(Some(id));
    }
    Ok(conn
        .query_row(
            "SELECT activity_id FROM skipped_sources WHERE source = ?1 AND source_id = ?2",
            params![origin.source, origin.id],
            |row| row.get(0),
        )
        .optional()?)
}

/// Remembers every ID an activity is known under: its own, those of linked services and of
/// skipped copies. Call before the activity and its links are deleted.
///
/// A service's ID of this very activity (its own, a skipped copy's, an upload's) tells it alone.
/// A file name doesn't, nor does the ID of an import link: versions up to 1.0.0 also linked
/// activities recorded at another time, so such an ID counts only with a matching start.
pub fn remember_deleted(conn: &Connection, activity_id: i64) -> AppResult<()> {
    let start = start_of(conn, activity_id)?;
    // (source, ID, start, whether the ID alone tells)
    let mut known: Vec<(String, String, i64, bool)> = conn
        .prepare(
            "SELECT connector, COALESCE(remote_id, ''), ?2, direction = ?3 FROM connector_links
             WHERE activity_id = ?1
             UNION ALL
             SELECT source, source_id, start, 1 FROM skipped_sources WHERE activity_id = ?1",
        )?
        .query_map(
            params![activity_id, start, Direction::Export.as_str()],
            |row| Ok((row.get(0)?, row.get(1)?, row.get(2)?, row.get(3)?)),
        )?
        .collect::<Result<_, _>>()?;
    if let Some(Origin {
        source,
        id: Some(id),
    }) = origin(conn, activity_id)?
    {
        known.push((source, id, start, true));
    }
    for (source, source_id, start, id_tells) in known {
        remember(conn, &source, &source_id, start, id_tells)?;
    }
    conn.execute(
        "DELETE FROM skipped_sources WHERE activity_id = ?1",
        [activity_id],
    )?;
    Ok(())
}

/// Adds to the deleted sources. A file name or an empty ID never tells an activity alone.
fn remember(
    conn: &Connection,
    source: &str,
    source_id: &str,
    start: i64,
    id_tells: bool,
) -> AppResult<()> {
    conn.execute(
        "INSERT INTO deleted_sources (source, source_id, start, id_tells, deleted_at)
         VALUES (?1, ?2, ?3, ?4, ?5)
         ON CONFLICT (source, source_id, start) DO UPDATE SET
            id_tells = MAX(id_tells, excluded.id_tells), deleted_at = excluded.deleted_at",
        params![
            source,
            source_id,
            start,
            id_tells && source != FILE && !source_id.is_empty(),
            chrono::Utc::now().timestamp()
        ],
    )?;
    Ok(())
}

/// Remembers an activity deleted on the iPhone that isn't here, so it isn't imported later.
pub fn remember_deleted_elsewhere(conn: &Connection, origin: &Origin, start: i64) -> AppResult<()> {
    let id = origin.id.as_deref().unwrap_or_default();
    remember(conn, &origin.source, id, start, true)
}

/// A deleted activity as the iPhone is told.
#[derive(Debug, Clone, PartialEq, Serialize)]
pub struct Deletion {
    pub source: String,
    pub id: String,
    /// Start of the recording (Unix seconds). A file name may be another activity's, so the ID
    /// counts only together with about this start.
    pub start: i64,
    /// Unix seconds.
    pub deleted: i64,
}

/// Everything deleted at or after `since` (Unix seconds), without uploads whose ID is unknown.
pub fn deleted_since(conn: &Connection, since: i64) -> AppResult<Vec<Deletion>> {
    let mut stmt = conn.prepare(
        "SELECT source, source_id, start, deleted_at FROM deleted_sources
         WHERE deleted_at >= ?1 AND source_id <> '' ORDER BY deleted_at, source, source_id, start",
    )?;
    let rows = stmt.query_map([since], |row| {
        Ok(Deletion {
            source: row.get(0)?,
            id: row.get(1)?,
            start: row.get(2)?,
            deleted: row.get(3)?,
        })
    })?;
    Ok(rows.collect::<Result<_, _>>()?)
}

/// Whether the activity known as `origin`, starting at `start` (Unix seconds), was deleted.
/// A deleted upload Garmin reported no ID for (stored with an empty one) is told by its start.
pub fn was_deleted(conn: &Connection, origin: &Origin, start: i64) -> AppResult<bool> {
    let Some(id) = &origin.id else {
        return Ok(false);
    };
    Ok(conn.query_row(
        "SELECT EXISTS (SELECT 1 FROM deleted_sources
         WHERE source = ?1 AND (
             source_id = ?2 AND (id_tells OR abs(start - ?3) <= ?4)
             OR source_id = '' AND abs(start - ?3) <= ?5))",
        params![
            origin.source,
            id,
            start,
            SAME_START_SECONDS,
            SAME_FILE_SECONDS
        ],
        |row| row.get(0),
    )?)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::db::{Db, activities, activities::tests::insert_activity, connectors};

    #[test]
    fn deleting_remembers_uploads_and_forgets_the_skipped_list() {
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        insert_activity(&conn, 1, "Running", 1000, 5.0, "a_run");
        connectors::link(&conn, 1, GARMIN, Some("555"), Direction::Export).unwrap();
        let copy = Origin::of_file("copy_of_a_run");
        remember_skipped(&conn, 1, &copy, 1000).unwrap();

        activities::delete(&mut conn, 1).unwrap();
        let uploaded = Origin::of_file("garmin_activity_2025-05-07_555");
        assert!(was_deleted(&conn, &uploaded, 0).unwrap());
        assert!(was_deleted(&conn, &copy, 1000).unwrap());
        // A later activity with the same ID must not inherit the copies.
        let left: i64 = conn
            .query_row("SELECT COUNT(*) FROM skipped_sources", [], |r| r.get(0))
            .unwrap();
        assert_eq!(left, 0);
    }

    #[test]
    fn an_upload_without_an_id_is_told_by_its_start() {
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        insert_activity(&conn, 1, "Running", 10_000, 5.0, "a_run");
        connectors::link(&conn, 1, GARMIN, None, Direction::Export).unwrap();
        activities::delete(&mut conn, 1).unwrap();

        let copy = Origin::of_file("garmin_activity_2025-05-07_555");
        assert!(was_deleted(&conn, &copy, 10_060).unwrap());
        assert!(!was_deleted(&conn, &copy, 20_000).unwrap());
        // Another activity started a few minutes later, not the uploaded file.
        assert!(!was_deleted(&conn, &copy, 10_480).unwrap());
        let tells: bool = conn
            .query_row(
                "SELECT id_tells FROM deleted_sources WHERE source_id = ''",
                [],
                |r| r.get(0),
            )
            .unwrap();
        assert!(!tells, "an empty ID tells nothing by itself");
        assert!(!was_deleted(&conn, &Origin::of_file("another"), 10_000).unwrap());
    }

    #[test]
    fn an_import_link_counts_only_for_a_copy_from_the_same_time() {
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        insert_activity(&conn, 1, "Running", 10_000, 5.0, "a_run");
        // As version 1.0.0 linked the way back to the way there.
        connectors::link(&conn, 1, GARMIN, Some("555"), Direction::Import).unwrap();
        activities::delete(&mut conn, 1).unwrap();

        let linked = Origin::of_file("garmin_activity_2025-05-07_555");
        assert!(was_deleted(&conn, &linked, 10_300).unwrap());
        assert!(!was_deleted(&conn, &linked, 46_000).unwrap());
    }

    #[test]
    fn an_upload_without_an_id_drops_the_import_links() {
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        insert_activity(&conn, 1, "Running", 10_000, 5.0, "a_run");
        // The way back, linked by version 1.0.0, then the way there uploaded.
        connectors::link(&conn, 1, GARMIN, Some("555"), Direction::Import).unwrap();
        connectors::link(&conn, 1, GARMIN, None, Direction::Export).unwrap();
        activities::delete(&mut conn, 1).unwrap();

        let way_back = Origin::of_file("garmin_activity_2025-05-07_555");
        assert!(!was_deleted(&conn, &way_back, 46_000).unwrap());
        let uploaded = Origin::of_file("garmin_activity_2025-05-07_556");
        assert!(was_deleted(&conn, &uploaded, 10_000).unwrap());
    }

    #[test]
    fn a_service_id_of_the_deleted_activity_tells_it_alone() {
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        let own = "garmin_activity_2025-05-07_555";
        insert_activity(&conn, 1, "Running", 10_000, 5.0, "a_run");
        conn.execute("UPDATE activities SET file_id = ?1", [own])
            .unwrap();
        // The sync links what it imported; that doesn't weaken the activity's own ID.
        connectors::link(&conn, 1, GARMIN, Some("555"), Direction::Import).unwrap();
        activities::delete(&mut conn, 1).unwrap();

        assert!(was_deleted(&conn, &Origin::of_file(own), 46_000).unwrap());
    }

    #[test]
    fn reads_the_origin_from_the_file_name() {
        let origin = |source: &str, id: &str| Origin {
            source: source.into(),
            id: Some(id.into()),
        };
        assert_eq!(
            Origin::of_file("garmin_activity_2025-05-07_99"),
            origin("garmin", "99")
        );
        for name in [
            "2025-05-06_run",
            "garmin_activity_2025-05-07",
            "garmin_activity_2025-05-07_",
            "garmin_activity_2025-05-07_9 (1)",
        ] {
            assert_eq!(Origin::of_file(name), origin("file", name));
        }
    }

    #[test]
    fn an_activity_from_the_iphone_is_told_by_its_file_name_again() {
        for (source, id, file_id) in [
            ("garmin", "99", "garmin_activity_2025-05-07_99"),
            ("garmin", "x9", "iphone-sync.garmin.x9"),
            ("healthkit", "A-1.b", "iphone-sync.healthkit.A-1.b"),
            ("file", "my run", "my run"),
        ] {
            let sent = Origin::from_iphone(source, id);
            assert_eq!(sent.file_id("2025-05-07").unwrap(), file_id);
            assert_eq!(Origin::of_file(file_id), sent);
            assert_eq!(
                (sent.source.as_str(), sent.id.as_deref()),
                (source, Some(id))
            );
        }
        let picked = Origin::from_iphone("file", "garmin_activity_2025-05-07_99");
        assert_eq!(picked, Origin::from_iphone("garmin", "99"));
        for name in [
            "iphone-sync.",
            "iphone-sync.x",
            "iphone-sync..1",
            "iphone-sync.x.",
        ] {
            assert_eq!(Origin::of_file(name).source, FILE);
        }
        let long = "x".repeat(151);
        for (source, id) in [("", "1"), ("a.b", "1"), ("healthkit", ""), ("file", &long)] {
            assert!(
                Origin::from_iphone(source, id)
                    .file_id("2025-05-07")
                    .is_err()
            );
        }
    }

    #[test]
    fn finds_activities_without_a_source_by_their_file_name() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        insert_activity(&conn, 1, "Running", 10_000, 5.0, "x");
        conn.execute(
            "UPDATE activities SET file_id = 'garmin_activity_2025-05-07_99'",
            [],
        )
        .unwrap();
        let garmin = Origin::from_iphone("garmin", "99");
        assert_eq!(by_origin(&conn, &garmin).unwrap(), Some(1));
        let listed = activities::changed_since(&conn, 0).unwrap().remove(0);
        assert_eq!(
            (listed.source.as_str(), listed.id.as_str()),
            ("garmin", "99")
        );
        assert_eq!(
            by_origin(&conn, &Origin::from_iphone("garmin", "9")).unwrap(),
            None
        );
    }

    #[test]
    fn a_picked_file_is_deleted_by_its_edited_start_too() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        insert_activity(&conn, 1, "Running", 90_000, 5.0, "moved to the next day");
        conn.execute(
            "UPDATE activities SET file_id = 'run', source = 'file', source_id = 'run',
                file_start = 10_000",
            [],
        )
        .unwrap();
        let run = Origin::from_iphone("file", "run");
        for (start, found) in [(10_600, Some(1)), (90_600, Some(1)), (50_000, None)] {
            assert_eq!(known_as(&conn, &run, start).unwrap(), found);
        }
    }

    #[test]
    fn uploads_without_an_id_are_not_told_to_the_iphone() {
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        insert_activity(&conn, 1, "Running", 10_000, 5.0, "x");
        connectors::link(&conn, 1, GARMIN, None, Direction::Export).unwrap();
        activities::delete(&mut conn, 1).unwrap();
        assert_eq!(deleted_since(&conn, 0).unwrap(), []);
    }
}
