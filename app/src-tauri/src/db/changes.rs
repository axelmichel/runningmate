//! Notices committed changes to activities, goals, shoes, bikes and the user's details through SQLite's
//! hooks, so every writer (imports, syncs, background lookups, edits) is covered without reporting
//! on its own.

use std::{
    sync::{
        Arc,
        atomic::{AtomicBool, Ordering},
        mpsc,
    },
    thread,
    time::{Duration, Instant},
};

use rusqlite::Connection;

use crate::error::AppResult;

/// Tables holding activities and what belongs to them, and the user's details, goals, shoes and bikes,
/// which the iPhone can change (`iphone`), and its daily values. Derived caches (e.g.
/// `activity_tracks`, written while reading) must stay out, or the reload would trigger the next
/// one.
const TABLES: &[&str] = &[
    "activities",
    "runs",
    "walking",
    "cycling",
    "activity_details",
    "best_performances",
    "media",
    "users",
    "goals",
    "shoes",
    "bikes",
    "daily_values",
];

/// Calls `changed` whenever a transaction touching [`TABLES`] is committed. It runs while the
/// connection is busy, so it must not use the database.
pub fn watch(conn: &mut Connection, changed: impl Fn() + Send + 'static) -> AppResult<()> {
    let dirty = Arc::new(AtomicBool::new(false));
    let touched = dirty.clone();
    conn.update_hook(Some(move |_, _: &str, table: &str, _| {
        if TABLES.contains(&table) {
            touched.store(true, Ordering::SeqCst);
        }
    }))?;
    let rolled_back = dirty.clone();
    conn.rollback_hook(Some(move || rolled_back.store(false, Ordering::SeqCst)))?;
    conn.commit_hook(Some(move || {
        if dirty.swap(false, Ordering::SeqCst) {
            changed();
        }
        false
    }))?;
    Ok(())
}

/// Bundles calls of the returned function into one call of `report`: once they have stopped
/// for `quiet`, or `longest` after the first of them while they keep coming.
pub fn coalesce(
    quiet: Duration,
    longest: Duration,
    report: impl Fn() + Send + 'static,
) -> impl Fn() + Send + 'static {
    let (sender, receiver) = mpsc::channel::<()>();
    thread::spawn(move || {
        while receiver.recv().is_ok() {
            let first = Instant::now();
            while let Some(left) = longest.checked_sub(first.elapsed()) {
                if receiver.recv_timeout(quiet.min(left)).is_err() {
                    break;
                }
            }
            report();
        }
    });
    move || {
        let _ = sender.send(());
    }
}

#[cfg(test)]
mod tests {
    use std::sync::atomic::AtomicUsize;

    use super::*;
    use crate::db::{Db, activities::tests::insert_activity, daily_values};

    fn counting() -> (Arc<AtomicUsize>, impl Fn() + Send + 'static) {
        let count = Arc::new(AtomicUsize::new(0));
        let counter = count.clone();
        (count, move || {
            counter.fetch_add(1, Ordering::SeqCst);
        })
    }

    #[test]
    fn reports_committed_changes_to_what_the_iphone_can_change_only() {
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        let (count, changed) = counting();
        watch(&mut conn, changed).unwrap();
        let seen = || count.load(Ordering::SeqCst);

        insert_activity(&conn, 1, "Running", 1_746_500_000, 5.0, "x");
        let added = seen();
        assert!(added > 0);
        conn.execute("UPDATE activities SET title = 'y' WHERE id = 1", [])
            .unwrap();
        assert_eq!(seen(), added + 1);
        conn.execute("DELETE FROM activities WHERE id = 1", [])
            .unwrap();
        assert_eq!(seen(), added + 2);

        // Several rows in one transaction are one change.
        let tx = conn.transaction().unwrap();
        for id in [2, 3] {
            tx.execute(
                "INSERT INTO media (activity_id, media_type, file_path) VALUES (?1, 'image', 'a')",
                [id],
            )
            .unwrap();
        }
        tx.commit().unwrap();
        assert_eq!(seen(), added + 3);
        conn.execute("INSERT INTO users (weight) VALUES (70)", [])
            .unwrap();
        let added = added + 1;
        assert_eq!(seen(), added + 3);
        conn.execute(
            "INSERT INTO goals (name, goal_type, parameters) VALUES ('x', 'total', '{}')",
            [],
        )
        .unwrap();
        let added = added + 1;
        assert_eq!(seen(), added + 3);

        for table in ["shoes", "bikes"] {
            let before = seen();
            conn.execute(&format!("INSERT INTO {table} (name) VALUES ('x')"), [])
                .unwrap();
            assert_eq!(seen(), before + 1, "{table}");
        }
        let added = added + 2;

        // Also when all daily values are deleted at once.
        let before = seen();
        conn.execute(
            "INSERT INTO daily_values (day, read_at) VALUES ('2025-01-01', 1)",
            [],
        )
        .unwrap();
        assert_eq!(seen(), before + 1);
        daily_values::delete(&mut conn).unwrap();
        assert_eq!(seen(), before + 2);
        let added = added + 2;

        // Nor does a change to other tables report, right after one or after a rollback.
        let other = |conn: &Connection| {
            conn.execute(
                "INSERT OR REPLACE INTO activity_tracks (activity_id, version, polyline)
                 VALUES (1, 1, '')",
                [],
            )
            .unwrap();
        };
        other(&conn);
        assert_eq!(seen(), added + 3);
        let tx = conn.transaction().unwrap();
        tx.execute("DELETE FROM media WHERE activity_id = 2", [])
            .unwrap();
        drop(tx);
        other(&conn);
        assert_eq!(seen(), added + 3);
    }

    #[test]
    fn bundles_calls_in_quick_succession() {
        let (count, report) = counting();
        let call = coalesce(Duration::from_millis(100), Duration::from_secs(10), report);
        for _ in 0..5 {
            call();
        }
        assert_eq!(count.load(Ordering::SeqCst), 0);
        thread::sleep(Duration::from_millis(500));
        assert_eq!(count.load(Ordering::SeqCst), 1);
        call();
        thread::sleep(Duration::from_millis(500));
        assert_eq!(count.load(Ordering::SeqCst), 2);
    }

    #[test]
    fn never_waits_longer_than_the_limit() {
        let (count, report) = counting();
        let call = coalesce(Duration::from_secs(10), Duration::from_millis(100), report);
        call();
        thread::sleep(Duration::from_millis(600));
        assert_eq!(count.load(Ordering::SeqCst), 1);
    }

    #[test]
    fn reports_while_calls_keep_coming() {
        let (count, report) = counting();
        let call = coalesce(
            Duration::from_millis(400),
            Duration::from_millis(600),
            report,
        );
        let started = Instant::now();
        while started.elapsed() < Duration::from_millis(1500) {
            call();
            thread::sleep(Duration::from_millis(20));
        }
        let reported = count.load(Ordering::SeqCst);
        assert!((1..=3).contains(&reported), "{reported}");
    }
}
