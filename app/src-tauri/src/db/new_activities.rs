//! Which activities are new: added since the app was last opened, as on the iPhone
//! (`mobile/lib/health/health_store.dart`). Triggers on `activities` note what is added, so every
//! way of adding one counts. Not to be confused with `activities.new`, which means not reviewed.
//!
//! Opened is the app at its start and when it is used again after a while. What was new when it was
//! left no longer is then; what arrived meanwhile, such as from the iPhone, is.

use rusqlite::{Connection, OptionalExtension};

use crate::error::AppResult;

/// Seconds. Coming back sooner is no opening.
const SHORT_ABSENCE: i64 = 30 * 60;

/// The app started, or is used again. Whether that is an opening, which takes back what was new.
pub fn come_back(conn: &mut Connection, now: i64, started: bool) -> AppResult<bool> {
    let tx = conn.transaction()?;
    let left_at: Option<i64> =
        tx.query_row("SELECT left_at FROM app_openings", [], |row| row.get(0))?;
    // It was in use all the time, unless it ended without a word.
    if left_at.is_none() && !started {
        return Ok(false);
    }
    let is_opening = left_at.is_none_or(|left_at| now - left_at >= SHORT_ABSENCE);
    if is_opening {
        tx.execute(
            "DELETE FROM new_activities WHERE seen = 1 OR ?1",
            [left_at.is_none()],
        )?;
        // With none so far, the first ones are not marked: all of them would be.
        tx.execute(
            "UPDATE app_openings SET marks = marks OR EXISTS (SELECT 1 FROM activities)",
            [],
        )?;
    }
    tx.execute("UPDATE app_openings SET left_at = NULL", [])?;
    tx.commit()?;
    Ok(is_opening)
}

/// The app is no longer used, or ends. Does nothing if it was left before.
pub fn leave(conn: &mut Connection, now: i64) -> AppResult<()> {
    let tx = conn.transaction()?;
    let left = tx
        .query_row(
            "UPDATE app_openings SET left_at = ?1 WHERE left_at IS NULL RETURNING id",
            [now],
            |row| row.get::<_, i64>(0),
        )
        .optional()?;
    if left.is_some() {
        tx.execute("UPDATE new_activities SET seen = 1", [])?;
    }
    tx.commit()?;
    Ok(())
}

/// The ids of the new activities.
pub fn list(conn: &Connection) -> AppResult<Vec<i64>> {
    let mut stmt = conn.prepare("SELECT activity_id FROM new_activities ORDER BY activity_id")?;
    let ids = stmt.query_map([], |row| row.get(0))?;
    Ok(ids.collect::<Result<_, _>>()?)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::db::{
        Db,
        activities::{delete, tests::insert_activity},
    };

    const MINUTE: i64 = 60;

    fn add(db: &Db, id: i64) {
        insert_activity(&db.conn().unwrap(), id, "Running", 1_000, 5.0, "Run");
    }
    fn start(db: &Db, now: i64) -> bool {
        come_back(&mut db.conn().unwrap(), now, true).unwrap()
    }
    fn back(db: &Db, now: i64) -> bool {
        come_back(&mut db.conn().unwrap(), now, false).unwrap()
    }
    fn left(db: &Db, now: i64) {
        leave(&mut db.conn().unwrap(), now).unwrap();
    }
    fn new(db: &Db) -> Vec<i64> {
        list(&db.conn().unwrap()).unwrap()
    }
    /// Opened once with an activity, and in use.
    fn opened_once() -> Db {
        let db = Db::open_in_memory().unwrap();
        add(&db, 1);
        start(&db, 0);
        db
    }

    #[test]
    fn nothing_is_new_at_the_very_first_start_nor_later_in_it() {
        let db = Db::open_in_memory().unwrap();
        start(&db, 0);
        add(&db, 1);
        assert!(new(&db).is_empty());
        left(&db, MINUTE);
        back(&db, 2 * MINUTE);
        add(&db, 2);
        assert!(new(&db).is_empty());

        left(&db, 3 * MINUTE);
        start(&db, 60 * MINUTE);
        add(&db, 3);
        assert_eq!(new(&db), [3]);
    }

    #[test]
    fn what_was_there_before_the_marks_is_not_new() {
        let db = opened_once();
        assert!(new(&db).is_empty());
    }

    #[test]
    fn what_was_added_is_new_until_the_next_opening() {
        let db = opened_once();
        add(&db, 2);
        assert_eq!(new(&db), [2]);
        left(&db, 0);
        assert!(start(&db, 60 * MINUTE));
        assert!(new(&db).is_empty());
    }

    #[test]
    fn a_short_absence_keeps_it() {
        let db = opened_once();
        add(&db, 2);
        left(&db, 0);
        assert!(!back(&db, 30 * MINUTE - 1));
        assert_eq!(new(&db), [2]);
        // Counted from when it was left the last time, also over a restart.
        left(&db, 40 * MINUTE);
        assert!(!start(&db, 69 * MINUTE));
        assert_eq!(new(&db), [2]);
        left(&db, 80 * MINUTE);
        assert!(back(&db, 110 * MINUTE));
        assert!(new(&db).is_empty());
    }

    #[test]
    fn what_arrives_while_the_app_is_not_used_is_new_at_the_opening() {
        let db = opened_once();
        add(&db, 2);
        left(&db, 0);
        add(&db, 3);
        back(&db, 60 * MINUTE);
        assert_eq!(new(&db), [3]);
        left(&db, 61 * MINUTE);
        back(&db, 120 * MINUTE);
        assert!(new(&db).is_empty());
    }

    #[test]
    fn leaving_twice_counts_from_the_first_time() {
        let db = opened_once();
        left(&db, 0);
        add(&db, 2);
        // Quit without having been used again.
        left(&db, 60 * MINUTE);
        assert!(start(&db, 61 * MINUTE));
        assert_eq!(new(&db), [2]);
    }

    #[test]
    fn a_start_after_an_end_without_a_word_is_an_opening() {
        let db = opened_once();
        add(&db, 2);
        assert!(start(&db, MINUTE));
        assert!(new(&db).is_empty());
    }

    #[test]
    fn being_in_use_already_is_no_opening() {
        let db = opened_once();
        add(&db, 2);
        assert!(!back(&db, 600 * MINUTE));
        assert_eq!(new(&db), [2]);
    }

    #[test]
    fn a_deleted_activity_leaves_no_mark_for_the_next_with_its_id() {
        let db = opened_once();
        add(&db, 2);
        delete(&mut db.conn().unwrap(), 2).unwrap();
        assert!(new(&db).is_empty());
    }
}
