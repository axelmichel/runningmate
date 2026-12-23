//! Where an activity comes from (`activities.source` and `source_id`), the other copies of it
//! skipped on import (`skipped_sources`), and the sources of deleted activities
//! (`deleted_sources`), so they aren't imported again.

use rusqlite::{Connection, OptionalExtension, params};

use super::connectors::{Direction, GARMIN};
use crate::error::AppResult;

/// A file picked by the user or found in the sync folder; its ID is the file name without
/// extension.
pub const FILE: &str = "file";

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
    /// `garmin_activity_{date}_{id}` (by this app and the Python one), anything else is a file.
    pub fn of_file(file_id: &str) -> Self {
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
}

/// The stored origin of an activity; for rows without one (written by the Python app since the
/// upgrade) what the file name tells.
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
/// stays when the date is edited or a route is drawn. Rows without one (Python app) use the date.
fn start_of(conn: &Connection, activity_id: i64) -> AppResult<i64> {
    Ok(conn.query_row(
        "SELECT COALESCE(file_start, CAST(date AS INTEGER), 0) FROM activities WHERE id = ?1",
        [activity_id],
        |row| row.get(0),
    )?)
}

/// Whether a copy starting at `start` can be the recording stored as `activity_id`.
pub fn same_start(conn: &Connection, activity_id: i64, start: i64) -> AppResult<bool> {
    Ok((start_of(conn, activity_id)? - start).abs() <= SAME_START_SECONDS)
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
        let id_tells = id_tells && source != FILE && !source_id.is_empty();
        conn.execute(
            "INSERT INTO deleted_sources (source, source_id, start, id_tells, deleted_at)
             VALUES (?1, ?2, ?3, ?4, ?5)
             ON CONFLICT (source, source_id, start) DO UPDATE SET
                id_tells = MAX(id_tells, excluded.id_tells), deleted_at = excluded.deleted_at",
            params![
                source,
                source_id,
                start,
                id_tells,
                chrono::Utc::now().timestamp()
            ],
        )?;
    }
    conn.execute(
        "DELETE FROM skipped_sources WHERE activity_id = ?1",
        [activity_id],
    )?;
    Ok(())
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
}
