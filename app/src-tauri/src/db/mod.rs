//! SQLite access: opens the database, brings its schema up to date and reads and writes its tables.

pub mod activities;
pub mod ai_summaries;
pub mod captions;
pub mod changes;
pub mod connectors;
pub mod daily_values;
pub mod details;
pub mod garmin_vo2max;
pub mod gear;
pub mod goals;
pub mod locations;
pub mod media;
pub mod migrations;
pub mod new_activities;
pub mod performances;
pub mod route_segments;
pub mod sources;
pub mod synced;
pub mod tracks;
pub mod training;
pub mod training_sync;
pub mod users;
pub mod value;
pub mod weather;

use std::{
    path::Path,
    sync::{Mutex, MutexGuard},
};

use rusqlite::{Connection, Transaction};

use crate::error::{AppError, AppResult};

/// File name of the database inside the data folder.
pub const DB_FILE_NAME: &str = "running_data.db";

/// The app's single database connection, shared by all commands.
pub struct Db {
    conn: Mutex<Connection>,
}

impl Db {
    /// Opens (or creates) the database at `path` and brings the schema up to date.
    pub fn open(path: &Path) -> AppResult<Self> {
        Self::from_connection(Connection::open(path)?)
    }

    #[cfg(test)]
    pub fn open_in_memory() -> AppResult<Self> {
        Self::from_connection(Connection::open_in_memory()?)
    }

    fn from_connection(mut conn: Connection) -> AppResult<Self> {
        // rusqlite's bundled SQLite enables foreign keys by default, but existing databases have
        // rows that would violate them, so they are off.
        conn.pragma_update(None, "foreign_keys", false)?;
        migrate(&mut conn)?;
        Ok(Self {
            conn: Mutex::new(conn),
        })
    }

    pub fn conn(&self) -> AppResult<MutexGuard<'_, Connection>> {
        self.conn.lock().map_err(|_| AppError::DbPoisoned)
    }
}

/// Highest migration version recorded in `schema_version`, or 0 for a new database.
pub fn current_version(conn: &Connection) -> AppResult<i64> {
    conn.execute(
        "CREATE TABLE IF NOT EXISTS schema_version (version INTEGER PRIMARY KEY)",
        [],
    )?;
    let version: Option<i64> =
        conn.query_row("SELECT MAX(version) FROM schema_version", [], |row| {
            row.get(0)
        })?;
    Ok(version.unwrap_or(0))
}

/// Applies every migration above the current version, each in its own transaction.
///
/// A failure rolls that migration back and is returned as an error, so the schema is never left
/// half migrated.
pub fn migrate(conn: &mut Connection) -> AppResult<()> {
    let current = current_version(conn)?;
    catch_up_on_sources(conn, current)?;
    for (version, statements) in migrations::MIGRATIONS {
        if *version <= current {
            continue;
        }
        let tx = conn.transaction()?;
        apply(&tx, *version, statements)?;
        tx.execute(
            "INSERT INTO schema_version (version) VALUES (?1)",
            [version],
        )?;
        tx.commit()?;
    }
    Ok(())
}

/// Runs a migration without recording it.
fn apply(tx: &Transaction, version: i64, statements: &[&str]) -> AppResult<()> {
    for statement in statements {
        tx.execute_batch(statement)
            .map_err(|source| AppError::Migration { version, source })?;
    }
    Ok(())
}

/// Number 67 was given twice: a version of the app from the branch `fix/ai-coach` recorded it for
/// something else. Its databases would never get the sources of the activities, so these are added
/// here, whatever came after.
fn catch_up_on_sources(conn: &mut Connection, current: i64) -> AppResult<()> {
    let has_sources: bool = conn.query_row(
        "SELECT EXISTS (SELECT 1 FROM pragma_table_info('activities') WHERE name = 'source')",
        [],
        |row| row.get(0),
    )?;
    if current < migrations::SOURCES || has_sources {
        return Ok(());
    }
    let tx = conn.transaction()?;
    for (version, statements) in migrations::MIGRATIONS {
        if *version == migrations::SOURCES {
            apply(&tx, *version, statements)?;
        }
    }
    tx.commit()?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn columns(conn: &Connection, table: &str) -> Vec<String> {
        let mut stmt = conn
            .prepare(&format!("SELECT name FROM pragma_table_info('{table}')"))
            .unwrap();
        stmt.query_map([], |row| row.get(0))
            .unwrap()
            .collect::<Result<_, _>>()
            .unwrap()
    }

    #[test]
    fn fresh_database_has_the_expected_schema() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();

        assert_eq!(current_version(&conn).unwrap(), 81);
        assert_eq!(
            columns(&conn, "activities"),
            [
                "id",
                "distance",
                "activity_type",
                "comment",
                "title",
                "duration",
                "date",
                "calories",
                "file_id",
                "elevation_gain",
                "edited",
                "new",
                "type_detail",
                "location",
                "location_latitude",
                "location_longitude",
                "source",
                "source_id",
                "file_start",
                "changed_at",
                "gear_changed",
                "added_at",
                "title_changed",
                "title_cleared",
                "comment_changed",
                "garmin_vo2max",
                "effect_score",
                "effect_score_changed"
            ]
        );
        assert_eq!(
            columns(&conn, "runs"),
            [
                "id",
                "elevation_gain",
                "avg_speed",
                "avg_steps",
                "total_steps",
                "avg_power",
                "avg_heart_rate",
                "avg_pace",
                "fastest_pace",
                "slowest_pace",
                "pause",
                "activity_id",
                "shoe_id",
                "avg_gap"
            ]
        );
        for table in ["runs", "walking", "cycling"] {
            for gone in ["track_img", "elevation_img", "map_html"] {
                assert!(
                    !columns(&conn, table).contains(&gone.to_string()),
                    "{table} {gone}"
                );
            }
        }
        assert!(columns(&conn, "walking").contains(&"shoe_id".to_string()));
        assert!(columns(&conn, "cycling").contains(&"bike_id".to_string()));
        assert_eq!(
            columns(&conn, "goals"),
            [
                "id",
                "name",
                "goal_type",
                "activity_types",
                "parameters",
                "archived",
                "created",
                "uid",
                "changed_at"
            ]
        );
        assert_eq!(
            columns(&conn, "training_sessions"),
            [
                "id",
                "plan_id",
                "date",
                "week",
                "phase",
                "kind",
                "distance",
                "pace_fast",
                "pace_slow",
                "structure",
                "note",
                "edited",
                "skipped",
                "activity_id",
                "unlinked",
                "uid",
                "changed_at"
            ]
        );
        assert!(columns(&conn, "training_plans").contains(&"baseline".to_string()));
        assert!(columns(&conn, "training_notes").contains(&"session_id".to_string()));
    }

    #[test]
    fn upgrades_a_v1_0_0_database() {
        let conn = Connection::open_in_memory().unwrap();
        // v1.0.0 ran the migrations up to 66.
        current_version(&conn).unwrap();
        for (version, statements) in migrations::MIGRATIONS.iter().filter(|(v, _)| *v <= 66) {
            for statement in *statements {
                conn.execute_batch(statement).unwrap();
            }
            conn.execute("INSERT INTO schema_version VALUES (?1)", [version])
                .unwrap();
        }
        conn.execute_batch(
            "INSERT INTO activities (id, title, date, file_id) VALUES
                (1, 'file', 1700000000, '2025-05-06_run'),
                (2, 'garmin', 1700100000, 'garmin_activity_2025-05-07_18412345678'),
                (3, 'no file', 1700200000, NULL),
                (4, 'odd name', 1700300000, 'garmin_activity_2025-05-07_9 (1)'),
                (5, 'empty', 1700400000, '');
             UPDATE activities SET edited = 1 WHERE id = 3;
             UPDATE activities SET edited = NULL WHERE id = 4;
             INSERT INTO connector_links VALUES (1, 'garmin', '555', 'export', 1700000000);
             INSERT INTO users (name, weight) VALUES ('Me', 70);
             INSERT INTO goals (name, goal_type, activity_types, parameters, archived, created)
             VALUES
                ('Weekly', 'total', 'Running', '{\"metric\":\"count\",\"target\":3.0,
                    \"perActivity\":false,\"period\":\"week\",\"repeat\":true,
                    \"start\":\"2025-01-06\",\"end\":null}', 1, 1700000000),
                ('Odd', 'distance', 'run', '{}', 0, NULL);
             INSERT INTO training_plans (id, name, target, start_date, weeks, days, long_day,
                baseline, created) VALUES (4, 'Plan', 'race', '2025-01-06', 8, '[]', 6, '{}', 1700000001);
             INSERT INTO training_sessions (plan_id, date, week, phase, kind, distance)
             VALUES (4, '2025-01-06', 0, 'base', 'easy', 5);
             INSERT INTO shoes (id, name) VALUES (7, 'Racer');
             INSERT INTO bikes (id, name) VALUES (8, 'Road');
             INSERT INTO runs (activity_id, shoe_id, elevation_gain, avg_speed, avg_pace, avg_heart_rate, pause)
             VALUES (1, 7, 0, 10, '06:00', 140, '00:00');
             UPDATE runs SET track_img = 'a.png', elevation_img = 'b.png', map_html = '<p>';
             INSERT INTO cycling (activity_id, bike_id, elevation_gain, avg_speed, avg_pace, avg_heart_rate, pause)
             VALUES (2, 8, 0, 10, '06:00', 140, '00:00');
             INSERT INTO walking (activity_id, shoe_id, elevation_gain, avg_speed, avg_pace, avg_heart_rate, pause)
             VALUES (3, 7, 0, 10, '06:00', 140, '00:00'), (4, NULL, 0, 10, '06:00', 140, '00:00');",
        )
        .unwrap();

        let db = Db::from_connection(conn).unwrap();
        let conn = db.conn().unwrap();
        type Row = (String, Option<String>, Option<String>);
        let rows: Vec<Row> = conn
            .prepare("SELECT title, source, source_id FROM activities ORDER BY id")
            .unwrap()
            .query_map([], |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?)))
            .unwrap()
            .collect::<Result<_, _>>()
            .unwrap();
        let row = |title: &str, source: &str, id: Option<&str>| {
            (title.into(), Some(source.into()), id.map(String::from))
        };
        assert_eq!(
            rows,
            [
                row("file", "file", Some("2025-05-06_run")),
                row("garmin", "garmin", Some("18412345678")),
                row("no file", "file", None),
                row("odd name", "file", Some("garmin_activity_2025-05-07_9 (1)")),
                row("empty", "file", None),
            ]
        );
        let links = connectors::links(&conn, 1).unwrap();
        assert_eq!(links.len(), 1);
        // It may be the time of a later sync.
        assert_eq!(links[0].linked_at, None);
        // Edited by hand at an unknown time: as if just now.
        let changed = |id| activities::changed_at(&conn, id).unwrap();
        assert_eq!(changed(2), 1_700_100_000);
        assert!((changed(3) - chrono::Utc::now().timestamp()).abs() < 60);
        assert_eq!(changed(4), 1_700_300_000);
        for table in ["runs", "walking", "cycling"] {
            let kept: Vec<(i64, String)> = conn
                .prepare(&format!(
                    "SELECT activity_id, avg_pace FROM {table} ORDER BY 1"
                ))
                .unwrap()
                .query_map([], |r| Ok((r.get(0)?, r.get(1)?)))
                .unwrap()
                .collect::<Result<_, _>>()
                .unwrap();
            let pace = |id| (id, "06:00".to_string());
            let expected = match table {
                "runs" => vec![pace(1)],
                "cycling" => vec![pace(2)],
                _ => vec![pace(3), pace(4)],
            };
            assert_eq!(kept, expected, "{table}");
        }
        // When the details were entered isn't known.
        let weight = details::read(&conn).unwrap().weight;
        assert_eq!((weight.value, weight.changed), (Some(70.0), None));

        // What an activity was done with was chosen before anything on the iPhone.
        let chosen: Vec<Option<i64>> = conn
            .prepare("SELECT gear_changed FROM activities ORDER BY id")
            .unwrap()
            .query_map([], |r| r.get(0))
            .unwrap()
            .collect::<Result<_, _>>()
            .unwrap();
        assert_eq!(chosen, [Some(0), Some(0), Some(0), None, None]);

        // Goals, training and gear are as before, each with an ID of its own.
        let goal = &goals::list(&conn).unwrap()[0];
        assert_eq!((goal.name.as_str(), goal.archived), ("Weekly", true));
        let mut ids = std::collections::HashSet::new();
        for (table, changed) in [
            ("goals", vec![1_700_000_000, 0]),
            ("training_plans", vec![1_700_000_001]),
            ("training_sessions", vec![1_700_000_001]),
            ("shoes", vec![0]),
            ("bikes", vec![0]),
        ] {
            let rows: Vec<(String, i64)> = conn
                .prepare(&format!("SELECT uid, changed_at FROM {table} ORDER BY id"))
                .unwrap()
                .query_map([], |r| Ok((r.get(0)?, r.get(1)?)))
                .unwrap()
                .collect::<Result<_, _>>()
                .unwrap();
            assert_eq!(rows.iter().map(|r| r.1).collect::<Vec<_>>(), changed);
            for (uid, _) in rows {
                assert_eq!(uid.len(), 32);
                assert!(ids.insert(uid), "{table}");
            }
        }
    }

    #[test]
    fn titles_and_comments_from_before_count_as_changed_long_ago() {
        let mut conn = Connection::open_in_memory().unwrap();
        current_version(&conn).unwrap();
        for (version, statements) in migrations::MIGRATIONS.iter().filter(|(v, _)| *v <= 77) {
            for statement in *statements {
                conn.execute_batch(statement).unwrap();
            }
            conn.execute("INSERT INTO schema_version VALUES (?1)", [version])
                .unwrap();
        }
        let cases = [
            ("Hill", 1, "wet", (Some(0), Some(0))),
            ("Hill", 1, " ", (Some(0), None)),
            // Earlier versions never set `edited`.
            ("Hill", 0, "", (Some(0), None)),
            ("Hill", 0, "wet", (Some(0), Some(0))),
            // Made up by an import in any language.
            ("Run in the Morning", 0, "", (None, None)),
            ("Run in the Morning", 1, "", (None, None)),
            ("Radfahrt am Abend", 1, "", (None, None)),
            ("Sortie à vélo de l’après-midi", 1, "", (None, None)),
            ("Running - 2023.05.01", 0, "", (None, None)),
            ("Running - 2023.05.01", 1, "", (None, None)),
            ("Running - 2023.05.01 with friends", 0, "", (Some(0), None)),
            ("Running - hard", 1, "", (Some(0), None)),
            ("", 1, "", (None, None)),
        ];
        for (title, edited, comment, _) in cases {
            conn.execute(
                "INSERT INTO activities (title, edited, comment, activity_type)
                 VALUES (?1, ?2, ?3, 'Running')",
                rusqlite::params![title, edited, comment],
            )
            .unwrap();
        }
        migrate(&mut conn).unwrap();
        let mut stmt = conn
            .prepare("SELECT title_changed, comment_changed FROM activities ORDER BY id")
            .unwrap();
        let changed: Vec<(Option<i64>, Option<i64>)> = stmt
            .query_map([], |row| Ok((row.get(0)?, row.get(1)?)))
            .unwrap()
            .collect::<Result<_, _>>()
            .unwrap();
        assert_eq!(changed, cases.map(|case| case.3));
    }

    #[test]
    fn a_database_with_the_other_migration_67_gets_the_sources_too() {
        // As far as it came with that branch, or already went on with this app.
        for last in [67, 71] {
            let conn = Connection::open_in_memory().unwrap();
            current_version(&conn).unwrap();
            for (version, statements) in migrations::MIGRATIONS.iter().filter(|(v, _)| *v <= last) {
                for statement in statements.iter().filter(|_| *version != 67) {
                    conn.execute_batch(statement).unwrap();
                }
                conn.execute("INSERT INTO schema_version VALUES (?1)", [version])
                    .unwrap();
            }
            conn.execute_batch(
                "INSERT INTO activities (id, title, date, file_id)
                 VALUES (1, 'garmin', 1700100000, 'garmin_activity_2025-05-07_18412345678')",
            )
            .unwrap();

            let db = Db::from_connection(conn).unwrap();
            let mut conn = db.conn().unwrap();
            assert_eq!(current_version(&conn).unwrap(), 81);
            let source: (String, String) = conn
                .query_row("SELECT source, source_id FROM activities", [], |row| {
                    Ok((row.get(0)?, row.get(1)?))
                })
                .unwrap();
            assert_eq!(source, ("garmin".into(), "18412345678".into()));
            assert!(columns(&conn, "deleted_sources").contains(&"id_tells".to_string()));
            // Once is enough.
            migrate(&mut conn).unwrap();
        }
    }

    #[test]
    fn rewrites_old_birthdays_as_iso_days_without_changing_when_they_were() {
        for (old, new) in [
            (Some("31.10.1968"), Some("1968-10-31")),
            (Some("1.3.1980"), Some("1980-03-01")),
            (Some("01.3.1980"), Some("1980-03-01")),
            (Some("1.03.1980"), Some("1980-03-01")),
            (Some(" 29.02.1980 "), Some("1980-02-29")),
            (Some("1980-02-29"), Some("1980-02-29")),
            (Some("31.02.1990"), Some("31.02.1990")),
            (Some("1968"), Some("1968")),
            (Some(""), Some("")),
            (None, None),
        ] {
            // Also without a time of the last change.
            for stamp in [Some(5_i64), None] {
                let mut conn = Connection::open_in_memory().unwrap();
                current_version(&conn).unwrap();
                for (version, statements) in migrations::MIGRATIONS.iter().filter(|(v, _)| *v <= 75)
                {
                    for statement in *statements {
                        conn.execute_batch(statement).unwrap();
                    }
                    conn.execute("INSERT INTO schema_version VALUES (?1)", [version])
                        .unwrap();
                }
                conn.execute(
                    "INSERT INTO users (name, weight, birthday) VALUES ('Me', 70, ?1)",
                    [old],
                )
                .unwrap();
                conn.execute("UPDATE users SET birthday_changed = ?1", [stamp])
                    .unwrap();

                migrate(&mut conn).unwrap();
                type Row = (String, f64, Option<String>, Option<i64>);
                let row: Row = conn
                    .query_row(
                        "SELECT name, weight, birthday, birthday_changed FROM users",
                        [],
                        |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?, r.get(3)?)),
                    )
                    .unwrap();
                assert_eq!(
                    row,
                    ("Me".into(), 70.0, new.map(String::from), stamp),
                    "{old:?}"
                );
            }
        }
    }

    #[test]
    fn migrating_twice_is_a_no_op() {
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        migrate(&mut conn).unwrap();
        let rows: i64 = conn
            .query_row("SELECT COUNT(*) FROM schema_version", [], |row| row.get(0))
            .unwrap();
        assert_eq!(rows as usize, migrations::MIGRATIONS.len());
    }
}

/// Opt-in check against a copy of a real database:
/// `RUNNINGMATE_TEST_DB=/path/to/copy.db cargo test real_database -- --ignored`
#[cfg(test)]
mod real_database {
    use super::*;
    use crate::{
        activity_type::ViewMode,
        db::activities::{ActivityFilter, ActivityQuery, SortDirection, SortField},
    };

    #[test]
    #[ignore = "needs RUNNINGMATE_TEST_DB pointing at a copy of running_data.db"]
    fn reads_everything_from_a_real_database() {
        let path = std::env::var("RUNNINGMATE_TEST_DB").expect("RUNNINGMATE_TEST_DB");
        let db = Db::open(Path::new(&path)).unwrap();
        let conn = db.conn().unwrap();
        println!("schema version {}", current_version(&conn).unwrap());

        for view in [
            ViewMode::All,
            ViewMode::Running,
            ViewMode::Cycling,
            ViewMode::Walking,
        ] {
            let page = activities::list(
                &conn,
                &ActivityQuery {
                    view_mode: view,
                    offset: 0,
                    limit: 25,
                    sort_field: SortField::AvgPace,
                    sort_direction: SortDirection::Asc,
                    filter: ActivityFilter::default(),
                },
            )
            .unwrap();
            let summary = activities::summary(&conn, view, &ActivityFilter::default()).unwrap();
            assert_eq!(summary.count, page.total);
            println!(
                "{view:?}: {} activities, {:.1} km, {} h, {:.0} m",
                summary.count,
                summary.distance,
                summary.moving_time / 3600,
                summary.elevation_gain
            );
            let _ = performances::top(&conn, view).unwrap();
        }

        let ids: Vec<i64> = conn
            .prepare("SELECT id FROM activities")
            .unwrap()
            .query_map([], |row| row.get(0))
            .unwrap()
            .collect::<Result<_, _>>()
            .unwrap();
        for id in &ids {
            activities::get(&conn, *id).unwrap_or_else(|e| panic!("activity {id}: {e}"));
            media::list(&conn, *id, Path::new("/nonexistent-media")).unwrap();
            weather::get(&conn, *id).unwrap();
            performances::for_activity(&conn, *id).unwrap();
        }
        println!("decoded {} activities", ids.len());

        let started = std::time::Instant::now();
        // Aerobic training effect 0–5 in whole steps; without archives from the splits.
        let mut effects = [0usize; 6];
        for id in &ids {
            crate::analysis::segments(&conn, *id).unwrap();
            let effect =
                crate::analysis::training_effect(&conn, *id, Path::new("/nonexistent-imports"))
                    .unwrap_or_else(|e| panic!("training effect {id}: {e}"));
            if let Some(effect) = effect {
                effects[effect.aerobic as usize] += 1;
            }
            crate::analysis::fitness_trend(&conn, Path::new("/nonexistent-imports"), *id).unwrap();
            crate::analysis::heart_rate_trend(&conn, *id).unwrap();
        }
        println!(
            "analysed {} activities in {:?}; aerobic training effects 0-5: {:?}",
            ids.len(),
            started.elapsed(),
            effects
        );

        // Optionally also outline the newest routes from the archives (read-only).
        if let Ok(imports) = std::env::var("RUNNINGMATE_TEST_IMPORTS") {
            let started = std::time::Instant::now();
            let mut outlined = 0;
            for id in ids.iter().rev().take(50) {
                let route =
                    crate::importer::route_outline(&conn, *id, Path::new(&imports)).unwrap();
                outlined += usize::from(route.is_some());
                let zones =
                    crate::analysis::heart_rate_zones(&conn, *id, Path::new(&imports)).unwrap();
                assert!(zones.is_some_and(|z| z.len() == 5));
            }
            println!(
                "outlined {outlined}/50 routes in {:?} ({:?} each)",
                started.elapsed(),
                started.elapsed() / 50
            );
        }

        println!("user: {:?}", users::get(&conn).unwrap().map(|u| u.zones));
        let now = chrono::Utc::now().timestamp();
        for days in [90, 365] {
            let report = crate::analysis::health::report(
                &conn,
                Path::new("/nonexistent-imports"),
                now - days * 86_400,
                now,
            )
            .unwrap();
            println!(
                "health {days} days: {} activities, {} with heart rate, peak {:?}, last {:?}, {:?}",
                report.activities,
                report.heart_rate.len(),
                report.fitness_peak,
                report.fitness.last(),
                report.cardio
            );
        }
        for kind in [users::EquipmentKind::Shoe, users::EquipmentKind::Bike] {
            println!(
                "{kind:?}: {}",
                users::list_equipment(&conn, kind).unwrap().len()
            );
        }
    }
}
