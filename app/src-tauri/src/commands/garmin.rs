//! Garmin Connect sign-in, sync (import) and upload (export). Both directions report through
//! the same `import://progress` events as file imports.

use serde::Serialize;
use tauri::{AppHandle, Emitter, Manager, State};
use tokio::sync::Mutex;
use ts_rs::TS;

use rusqlite::{Connection, OptionalExtension};

use super::import::{
    DateRange, ImportCancel, ImportProgress, ImportSummary, PROGRESS_EVENT, import_one,
};
use crate::{
    db::{
        Db,
        connectors::{self, ConnectorLink, Direction, ExportCandidate},
        garmin_vo2max,
        sources::{self, Origin},
    },
    error::{AppError, AppResult},
    garmin::{
        self,
        client::{ActivitySummary, PendingSignIn, SignIn, Upload},
    },
    importer::{self, ImportOutcome},
    paths, sync,
};

/// A sign-in waiting for its two-step verification code.
#[derive(Default)]
pub struct PendingGarminSignIn(Mutex<Option<PendingSignIn>>);

#[derive(Debug, Clone, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct GarminStatus {
    pub signed_in: bool,
    /// "YYYY-MM-DD" where the next sync starts (the newest synced day, or the oldest one
    /// whose download failed).
    pub last_sync: Option<String>,
    /// Unix timestamp of the last sync that ran to the end.
    #[ts(type = "number | null")]
    pub last_run: Option<i64>,
}

#[derive(Debug, Clone, Serialize, TS)]
#[serde(rename_all = "camelCase", tag = "status")]
#[ts(export)]
pub enum GarminSignInResult {
    SignedIn,
    NeedsCode,
}

#[tauri::command(async)]
pub fn garmin_status() -> AppResult<GarminStatus> {
    Ok(GarminStatus {
        signed_in: garmin::is_signed_in()?,
        last_sync: sync::value(garmin::LAST_SYNC_KEY)?,
        last_run: sync::value(garmin::LAST_RUN_KEY)?
            .and_then(|t| chrono::DateTime::parse_from_rfc3339(&t).ok())
            .map(|t| t.timestamp()),
    })
}

#[tauri::command]
pub async fn garmin_sign_in(
    pending: State<'_, PendingGarminSignIn>,
    username: String,
    password: String,
) -> AppResult<GarminSignInResult> {
    match garmin::sign_in(username.trim(), &password).await? {
        SignIn::Done(_) => Ok(GarminSignInResult::SignedIn),
        SignIn::NeedsCode(next) => {
            *pending.0.lock().await = Some(next);
            Ok(GarminSignInResult::NeedsCode)
        }
    }
}

#[tauri::command]
pub async fn garmin_submit_code(
    pending: State<'_, PendingGarminSignIn>,
    code: String,
) -> AppResult<()> {
    let next = pending
        .0
        .lock()
        .await
        .take()
        .ok_or_else(|| AppError::Invalid("no sign-in is waiting for a code".into()))?;
    let token = next.submit_code(&code).await?;
    garmin::store_token(&token)
}

#[tauri::command(async)]
pub fn garmin_sign_out() -> AppResult<()> {
    garmin::credentials::forget()
}

/// Downloads activities that aren't imported yet and imports them, newest first. Without a
/// range it covers everything since the last sync; activities on the same day with about the
/// same distance as an existing one are skipped before downloading and linked to it instead.
///
/// The start of the next sync only advances after an open-ended sync, and no further than the
/// oldest failed download, so a limited range or a failure never leaves a gap behind.
///
/// Garmin's VO2max comes along with each activity. For those here from before it was read, their
/// part of the list is read once more at the end.
#[tauri::command]
pub async fn garmin_sync(app: AppHandle, range: Option<DateRange>) -> AppResult<ImportSummary> {
    let range = range.unwrap_or_default();
    app.state::<ImportCancel>().reset();
    let api = garmin::connect().await?;
    let last_sync = sync::value(garmin::LAST_SYNC_KEY)?;
    let start = range
        .first_day()
        .unwrap_or_else(|| garmin::start_date(last_sync.as_deref()));
    let end = range.last_day().unwrap_or_else(garmin::today);
    let mut activities = api.activities(&start, &end).await?;
    activities.reverse();
    let download_dir = std::env::temp_dir().join("runningmate-garmin");

    let mut summary = ImportSummary::default();
    let mut newest_day: Option<String> = None;
    let mut oldest_failed: Option<String> = None;
    for (index, activity) in activities.iter().enumerate() {
        if app.state::<ImportCancel>().requested() {
            summary.cancelled = true;
            break;
        }
        let file_id = garmin::file_id(activity);
        let label = activity.activity_name.clone().map_or_else(
            || file_id.clone(),
            |name| format!("{name} ({})", activity.date()),
        );

        let known = known_activity(&*app.state::<Db>().conn()?, activity)?;
        let outcome = match known {
            Some(outcome) => outcome,
            None => match api.download_tcx(activity.activity_id).await {
                Ok(xml) => {
                    let path = garmin::write_download(&download_dir, &file_id, &xml)?;
                    let app = app.clone();
                    let import_path = path.clone();
                    let outcome = tauri::async_runtime::spawn_blocking(move || {
                        import_one(&app, &import_path)
                    })
                    .await
                    .map_err(|e| AppError::Invalid(format!("import stopped: {e}")))??;
                    let _ = std::fs::remove_file(path);
                    outcome
                }
                Err(e) => {
                    if oldest_failed
                        .as_deref()
                        .is_none_or(|day| activity.date() < day)
                    {
                        oldest_failed = Some(activity.date().to_string());
                    }
                    ImportOutcome::Failed {
                        error: e.to_string(),
                    }
                }
            },
        };
        if let ImportOutcome::Imported { activity_id }
        | ImportOutcome::Duplicate { activity_id }
        | ImportOutcome::Similar { activity_id } = outcome
        {
            let db = app.state::<Db>();
            link_synced(&*db.conn()?, activity_id, activity, &outcome)?;
        }
        if newest_day
            .as_deref()
            .is_none_or(|day| activity.date() > day)
        {
            newest_day = Some(activity.date().to_string());
        }
        summary.count(&outcome);
        let _ = app.emit(
            PROGRESS_EVENT,
            ImportProgress {
                done: index + 1,
                total: activities.len(),
                file: label,
                outcome,
            },
        );
    }
    // Newest first, so a cancelled sync may have left older activities out.
    if summary.cancelled {
        return Ok(summary);
    }
    // A sync that brought the activities hasn't failed without it; the next one tries again.
    let _ = read_missing_vo2max(&app.state::<Db>(), async |from| {
        api.activities(&from, &garmin::today()).await
    })
    .await;
    let open_ended = range.from.is_none() && range.to.is_none();
    if open_ended
        && let Some(day) = garmin::resume_day(
            last_sync.as_deref(),
            newest_day.as_deref(),
            oldest_failed.as_deref(),
        )
    {
        sync::set_value(garmin::LAST_SYNC_KEY, &day)?;
    }
    sync::set_value(garmin::LAST_RUN_KEY, &chrono::Local::now().to_rfc3339())?;
    Ok(summary)
}

/// Reads Garmin's VO2max for the activities it has that were here before that was stored. `list` gives
/// Garmin's activities from a day ("YYYY-MM-DD") on; it isn't called if there is nothing to read.
async fn read_missing_vo2max(
    db: &Db,
    list: impl AsyncFnOnce(String) -> AppResult<Vec<ActivitySummary>>,
) -> AppResult<()> {
    let Some(unread) = garmin_vo2max::unread(&*db.conn()?)? else {
        return Ok(());
    };
    let listed = list(unread.from.to_string()).await?;
    let mut conn = db.conn()?;
    let tx = conn.transaction()?;
    for activity in &listed {
        let origin = Origin::of_file(&garmin::file_id(activity));
        if let Some(id) = sources::known_as(&tx, &origin, activity.start().unwrap_or(0))? {
            garmin_vo2max::note(&tx, id, activity.vo2max)?;
        }
    }
    // Garmin doesn't have the others any more; without a note it would be asked with every sync.
    for id in unread.ids {
        garmin_vo2max::note(&tx, id, None)?;
    }
    tx.commit()?;
    Ok(())
}

/// What a sync does with an activity it needn't download: already imported from Garmin, deleted
/// before, or the same activity from another source.
fn known_activity(
    conn: &Connection,
    activity: &ActivitySummary,
) -> AppResult<Option<ImportOutcome>> {
    let file_id = garmin::file_id(activity);
    let origin = Origin::of_file(&file_id);
    let by_file: Option<i64> = conn
        .query_row(
            "SELECT id FROM activities WHERE file_id = ?1",
            [&file_id],
            |row| row.get(0),
        )
        .optional()?;
    // The iPhone may have sent it, named after the day at its place of recording.
    let known = match by_file {
        None => sources::by_origin(conn, &origin)?,
        known => known,
    };
    if let Some(activity_id) = known {
        return Ok(Some(ImportOutcome::Duplicate { activity_id }));
    }
    let start = activity.start().unwrap_or(0);
    if sources::was_deleted(conn, &origin, start)? {
        return Ok(Some(ImportOutcome::Deleted));
    }
    let Some(km) = activity.distance_km() else {
        return Ok(None);
    };
    let Some(activity_id) = importer::similar_activity(conn, activity.date(), km, start)? else {
        return Ok(None);
    };
    // `connector_links` keeps only the last Garmin ID per activity.
    sources::remember_skipped(conn, activity_id, &origin, start)?;
    Ok(Some(ImportOutcome::Similar { activity_id }))
}

/// Links a synced Garmin activity to the one it became or matched, and notes its VO2max. A similar activity recorded
/// at another time is not linked, or deleting it would take this one with it; an upload that
/// comes back stays an upload, and keeps its time.
fn link_synced(
    conn: &Connection,
    activity_id: i64,
    activity: &ActivitySummary,
    outcome: &ImportOutcome,
) -> AppResult<()> {
    if matches!(outcome, ImportOutcome::Similar { .. })
        && !sources::same_start(conn, activity_id, activity.start().unwrap_or(0))?
    {
        return Ok(());
    }
    garmin_vo2max::note(conn, activity_id, activity.vo2max)?;
    let uploaded = connectors::links(conn, activity_id)?
        .iter()
        .any(|l| l.connector == connectors::GARMIN && l.direction == Direction::Export);
    let link = if matches!(outcome, ImportOutcome::Imported { .. }) {
        connectors::link
    } else {
        connectors::link_known
    };
    link(
        conn,
        activity_id,
        connectors::GARMIN,
        Some(&activity.activity_id.to_string()),
        if uploaded {
            Direction::Export
        } else {
            Direction::Import
        },
    )
}

/// Links an activity to its upload. When one got there that Garmin already had isn't known here,
/// unless it was uploaded before.
fn link_uploaded(conn: &Connection, activity_id: i64, upload: &Upload) -> AppResult<()> {
    let (link, remote): (fn(_, _, _, _, _) -> _, _) = match upload {
        Upload::Created(remote) => (connectors::link, remote),
        Upload::Duplicate(remote) => (connectors::link_known, remote),
    };
    let remote = remote.map(|r| r.to_string());
    link(
        conn,
        activity_id,
        connectors::GARMIN,
        remote.as_deref(),
        Direction::Export,
    )
}

/// Activities since `since` (Unix timestamp) that could be uploaded to Garmin Connect.
#[tauri::command(async)]
pub fn garmin_export_candidates(db: State<'_, Db>, since: i64) -> AppResult<Vec<ExportCandidate>> {
    connectors::export_candidates(&*db.conn()?, connectors::GARMIN, since)
}

/// Uploads activities' archived TCX files to Garmin Connect, reporting each through
/// `import://progress` (imported = uploaded, duplicate = Garmin already had it).
#[tauri::command]
pub async fn garmin_upload(app: AppHandle, ids: Vec<i64>) -> AppResult<ImportSummary> {
    app.state::<ImportCancel>().reset();
    let api = garmin::connect().await?;
    let imports_dir = paths::imports_dir()?;
    let mut summary = ImportSummary::default();
    for (index, id) in ids.iter().enumerate() {
        if app.state::<ImportCancel>().requested() {
            summary.cancelled = true;
            break;
        }
        let (title, file_id) = {
            let db = app.state::<Db>();
            let conn = db.conn()?;
            conn.query_row(
                "SELECT title, file_id FROM activities WHERE id = ?1",
                [id],
                |row| {
                    Ok((
                        row.get::<_, Option<String>>(0)?,
                        row.get::<_, Option<String>>(1)?,
                    ))
                },
            )?
        };
        let label = title.unwrap_or_else(|| format!("#{id}"));
        let result = async {
            let file_id =
                file_id.ok_or_else(|| AppError::NotFound(format!("TCX file of activity {id}")))?;
            let xml =
                importer::archive::read(&importer::archive::archive_path(&imports_dir, &file_id))?;
            api.upload_tcx(&format!("{file_id}.tcx"), xml).await
        }
        .await;
        let outcome = match result {
            Ok(upload) => {
                let db = app.state::<Db>();
                link_uploaded(&*db.conn()?, *id, &upload)?;
                match upload {
                    Upload::Created(_) => ImportOutcome::Imported { activity_id: *id },
                    Upload::Duplicate(_) => ImportOutcome::Duplicate { activity_id: *id },
                }
            }
            Err(AppError::GarminSignInRequired) => return Err(AppError::GarminSignInRequired),
            Err(e) => ImportOutcome::Failed {
                error: e.to_string(),
            },
        };
        summary.count(&outcome);
        let _ = app.emit(
            PROGRESS_EVENT,
            ImportProgress {
                done: index + 1,
                total: ids.len(),
                file: label,
                outcome,
            },
        );
    }
    Ok(summary)
}

/// Services an activity is linked to (imported from or uploaded to).
#[tauri::command(async)]
pub fn activity_links(db: State<'_, Db>, id: i64) -> AppResult<Vec<ConnectorLink>> {
    connectors::links(&*db.conn()?, id)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::db::activities::{self, tests::insert_activity};

    #[test]
    fn sync_skips_known_and_deleted_activities_before_downloading() {
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        let remote = ActivitySummary {
            activity_id: 99,
            start_time_local: "2025-05-06 13:18:33".into(),
            activity_name: None,
            distance: Some(5000.0),
            start_time_gmt: None,
            vo2max: None,
        };
        let noon = remote.start().unwrap();
        assert_eq!(known_activity(&conn, &remote).unwrap(), None);

        insert_activity(&conn, 1, "Running", noon, 5.0, "from a file");
        assert_eq!(
            known_activity(&conn, &remote).unwrap(),
            Some(ImportOutcome::Similar { activity_id: 1 })
        );
        conn.execute(
            "UPDATE activities SET file_id = 'garmin_activity_2025-05-06_99' WHERE id = 1",
            [],
        )
        .unwrap();
        assert_eq!(
            known_activity(&conn, &remote).unwrap(),
            Some(ImportOutcome::Duplicate { activity_id: 1 })
        );

        // A second recording of the same run, skipped as similar.
        conn.execute(
            "UPDATE activities SET file_id = 'from a file' WHERE id = 1",
            [],
        )
        .unwrap();
        let again = ActivitySummary {
            activity_id: 100,
            ..remote.clone()
        };
        for skipped in [&remote, &again] {
            assert_eq!(
                known_activity(&conn, skipped).unwrap(),
                Some(ImportOutcome::Similar { activity_id: 1 })
            );
        }

        activities::delete(&mut conn, 1).unwrap();
        assert_eq!(
            known_activity(&conn, &again).unwrap(),
            Some(ImportOutcome::Deleted)
        );
        // Also with a similar activity left, which must not take its place.
        insert_activity(&conn, 2, "Running", noon, 5.0, "another");
        assert_eq!(
            known_activity(&conn, &remote).unwrap(),
            Some(ImportOutcome::Deleted)
        );
    }

    fn synced(id: u64, start: &str) -> ActivitySummary {
        ActivitySummary {
            activity_id: id,
            start_time_local: start.into(),
            activity_name: None,
            distance: Some(5000.0),
            start_time_gmt: None,
            vo2max: None,
        }
    }

    #[test]
    fn sync_knows_what_the_iphone_sent_from_the_same_account() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        // Named after another day, as the iPhone was in another time zone.
        insert_activity(&conn, 1, "Running", 1_746_576_000, 9.0, "x");
        conn.execute(
            "UPDATE activities SET file_id = 'garmin_activity_2025-05-07_99', source = 'garmin',
                source_id = '99'",
            [],
        )
        .unwrap();
        assert_eq!(
            known_activity(&conn, &synced(99, "2025-05-06 23:30:00")).unwrap(),
            Some(ImportOutcome::Duplicate { activity_id: 1 })
        );
    }

    #[test]
    fn the_way_back_is_not_tied_to_the_way_there() {
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        let morning = synced(99, "2025-05-06 08:00:00");
        let evening = synced(100, "2025-05-06 18:00:00");
        let start = morning.start().unwrap();
        insert_activity(&conn, 1, "Running", start, 5.0, "from a file");

        let outcome = known_activity(&conn, &evening).unwrap().unwrap();
        assert_eq!(outcome, ImportOutcome::Similar { activity_id: 1 });
        link_synced(&conn, 1, &evening, &outcome).unwrap();
        assert!(connectors::links(&conn, 1).unwrap().is_empty());

        activities::delete(&mut conn, 1).unwrap();
        assert_eq!(known_activity(&conn, &evening).unwrap(), None);
    }

    #[test]
    fn a_copy_goes_to_the_similar_activity_recorded_at_its_time() {
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        let morning = synced(99, "2025-05-06 08:00:00");
        let evening = synced(100, "2025-05-06 18:00:00");
        for (id, run) in [(1, &morning), (2, &evening)] {
            let start = run.start().unwrap();
            insert_activity(&conn, id, "Running", start, 5.0, &format!("file {id}"));
        }

        assert_eq!(
            known_activity(&conn, &evening).unwrap(),
            Some(ImportOutcome::Similar { activity_id: 2 })
        );
        activities::delete(&mut conn, 1).unwrap();
        activities::delete(&mut conn, 2).unwrap();
        assert_eq!(
            known_activity(&conn, &evening).unwrap(),
            Some(ImportOutcome::Deleted)
        );
    }

    #[test]
    fn only_a_transfer_sets_the_time_of_a_link() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        let run = synced(99, "2025-05-06 08:00:00");
        for id in 1..=3 {
            insert_activity(&conn, id, "Running", run.start().unwrap(), 5.0, "x");
        }
        let link = |id| connectors::links(&conn, id).unwrap().remove(0);
        let monday = 1_746_600_000;

        link_uploaded(&conn, 1, &Upload::Created(Some(99))).unwrap();
        assert!(link(1).linked_at > Some(monday));
        conn.execute("UPDATE connector_links SET linked_at = ?1", [monday])
            .unwrap();
        // The next syncs find it again, and Garmin turns down a second upload.
        for outcome in [
            ImportOutcome::Similar { activity_id: 1 },
            ImportOutcome::Duplicate { activity_id: 1 },
        ] {
            link_synced(&conn, 1, &run, &outcome).unwrap();
        }
        link_uploaded(&conn, 1, &Upload::Duplicate(None)).unwrap();
        assert_eq!(link(1).linked_at, Some(monday));
        assert_eq!(link(1).direction, Direction::Export);
        assert_eq!(link(1).remote_id.as_deref(), Some("99"));

        // Garmin had it before the first upload from here.
        link_uploaded(&conn, 2, &Upload::Duplicate(Some(99))).unwrap();
        assert_eq!(link(2).linked_at, None);
        assert_eq!(link(2).remote_id.as_deref(), Some("99"));

        link_synced(&conn, 3, &run, &ImportOutcome::Imported { activity_id: 3 }).unwrap();
        assert!(link(3).linked_at > Some(monday));
    }

    #[test]
    fn an_upload_stays_an_upload_and_stays_deleted() {
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        let copy = synced(99, "2025-05-06 08:00:00");
        let start = copy.start().unwrap();
        insert_activity(&conn, 1, "Running", start, 5.0, "from a file");
        insert_activity(&conn, 2, "Running", start, 9.0, "uploaded without an id");
        connectors::link(&conn, 1, connectors::GARMIN, None, Direction::Export).unwrap();
        connectors::link(&conn, 2, connectors::GARMIN, None, Direction::Export).unwrap();

        let outcome = ImportOutcome::Similar { activity_id: 1 };
        link_synced(&conn, 1, &copy, &outcome).unwrap();
        let link = connectors::links(&conn, 1).unwrap().remove(0);
        assert_eq!(link.remote_id.as_deref(), Some("99"));
        assert_eq!(link.direction, Direction::Export);

        // Garmin's copy of the upload without an ID is only told by its start.
        activities::delete(&mut conn, 2).unwrap();
        assert_eq!(
            known_activity(&conn, &synced(500, "2025-05-06 08:00:00")).unwrap(),
            Some(ImportOutcome::Deleted)
        );
    }

    fn vo2max_of(db: &Db, id: i64) -> Option<f64> {
        db.conn()
            .unwrap()
            .query_row(
                "SELECT garmin_vo2max FROM activities WHERE id = ?1",
                [id],
                |row| row.get(0),
            )
            .unwrap()
    }

    #[test]
    fn a_sync_notes_the_vo2max_of_the_activity_it_belongs_to() {
        let db = Db::open_in_memory().unwrap();
        let morning = ActivitySummary {
            vo2max: Some(48.0),
            ..synced(99, "2025-05-06 08:00:00")
        };
        let evening = ActivitySummary {
            vo2max: Some(49.0),
            ..synced(100, "2025-05-06 18:00:00")
        };
        {
            let conn = db.conn().unwrap();
            insert_activity(&conn, 1, "Running", morning.start().unwrap(), 5.0, "x");
            let similar = ImportOutcome::Similar { activity_id: 1 };
            link_synced(&conn, 1, &morning, &similar).unwrap();
            // Recorded at another time: not this activity.
            link_synced(&conn, 1, &evening, &similar).unwrap();
        }
        assert_eq!(vo2max_of(&db, 1), Some(48.0));
    }

    #[tokio::test]
    async fn the_vo2max_of_activities_from_before_is_read_once() {
        let db = Db::open_in_memory().unwrap();
        let listed: Vec<ActivitySummary> = [
            (91, 1, Some(41.0)),
            (92, 2, Some(42.0)),
            (93, 3, Some(43.0)),
            (94, 4, None),
            (99, 9, Some(59.0)),
        ]
        .map(|(id, day, vo2max)| ActivitySummary {
            vo2max,
            ..synced(id, &format!("2025-05-0{day} 08:00:00"))
        })
        .into();
        {
            let conn = db.conn().unwrap();
            for (id, run) in (1..).zip(&listed[..4]) {
                insert_activity(&conn, id, "Running", run.start().unwrap(), 5.0, "x");
            }
            // Deleted at Garmin, and one it never had.
            let start = listed[0].start().unwrap();
            insert_activity(&conn, 5, "Running", start + 86_400 * 30, 5.0, "x");
            insert_activity(&conn, 6, "Running", start - 86_400 * 30, 5.0, "x");
            // Downloaded, uploaded (2), a skipped copy (3), and two the iPhone sent.
            conn.execute_batch(
                "UPDATE activities SET file_id = 'garmin_activity_2025-05-01_91' WHERE id = 1;
                 UPDATE activities SET source = 'garmin', source_id = '94' WHERE id = 4;
                 UPDATE activities SET source = 'garmin', source_id = '95' WHERE id = 5;",
            )
            .unwrap();
            let direction = Direction::Export;
            connectors::link(&conn, 2, connectors::GARMIN, Some("92"), direction).unwrap();
            let copy = Origin::from_iphone("garmin", "93");
            sources::remember_skipped(&conn, 3, &copy, listed[2].start().unwrap()).unwrap();
        }
        let failed = read_missing_vo2max(&db, async |_| Err(AppError::GarminSignInRequired)).await;
        assert!(failed.is_err());
        assert_eq!(vo2max_of(&db, 1), None);

        read_missing_vo2max(&db, async |from| {
            assert_eq!(from, "2025-04-30");
            Ok(listed)
        })
        .await
        .unwrap();
        let read = [1, 2, 3, 4, 5, 6].map(|id| vo2max_of(&db, id));
        assert_eq!(
            read,
            [
                Some(41.0),
                Some(42.0),
                Some(43.0),
                Some(0.0),
                Some(0.0),
                None
            ]
        );
        read_missing_vo2max(&db, async |_| panic!("everything is read"))
            .await
            .unwrap();
    }
}
