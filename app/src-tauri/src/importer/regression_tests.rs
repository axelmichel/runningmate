//! Tests of the importer. The regression fixture `synthetic_run.expected.json` has reference values
//! for `synthetic_run.tcx`, computed once by a separate, earlier implementation. Where the importer
//! differs from them on purpose, the test says so.

use std::path::Path;

use serde_json::Value;

use super::*;

fn close(actual: f64, expected: &Value, tolerance: f64, what: &str) {
    let expected = expected
        .as_f64()
        .unwrap_or_else(|| panic!("{what}: expected a number, got {expected}"));
    assert!(
        (actual - expected).abs() <= tolerance,
        "{what}: {actual} vs expected {expected}"
    );
}

/// Compares everything except what the reference values have wrong: heart rate when some
/// trackpoints have none (misaligned), pauses (too short in 1 s recordings), total steps (counted
/// through pauses), calories and power (about five times too low for running and walking without
/// measured watts).
fn assert_matches_reference(
    p: &Processed,
    expected: &Value,
    check_heart_rate: bool,
    cuts_match: bool,
) {
    let m = &p.metrics;
    assert_eq!(p.sport, expected["activity_type"].as_str().unwrap());
    close(m.start.timestamp() as f64, &expected["date"], 0.0, "date");
    close(m.distance, &expected["distance"], 0.011, "distance");
    close(m.duration as f64, &expected["duration"], 0.0, "duration");
    close(
        m.elevation_gain as f64,
        &expected["elevation_gain"],
        0.0,
        "elevation_gain",
    );
    close(m.avg_speed, &expected["avg_speed"], 0.011, "avg_speed");
    close(m.avg_pace, &expected["avg_pace"], 1e-6, "avg_pace");
    close(
        m.fastest_pace,
        &expected["fastest_pace"],
        1e-6,
        "fastest_pace",
    );
    close(
        m.slowest_pace,
        &expected["slowest_pace"],
        1e-6,
        "slowest_pace",
    );
    assert_eq!(
        metrics::format_min_sec(m.avg_pace),
        expected["avg_pace_text"].as_str().unwrap()
    );
    if check_heart_rate {
        close(
            m.avg_heart_rate as f64,
            &expected["avg_heart_rate"],
            0.0,
            "avg_heart_rate",
        );
    }
    // Total steps aren't compared: the reference counts the cadence through pauses.
    if expected.get("total_steps").is_some() {
        let avg = expected["avg_steps"]
            .as_f64()
            .map_or(0, |a| a.round_ties_even() as i64);
        assert_eq!(m.avg_steps, avg, "avg_steps");
    }

    // Segments start where the previous one ended (in the reference at the point after the cut,
    // without that step's time), and are cut on the raw distance, which only matches the
    // reference in tracks without standing still.
    if !cuts_match {
        return;
    }
    let segments = expected["segments"].as_array().unwrap();
    assert_eq!(p.segments.len(), segments.len(), "segment count");
    for (i, (s, e)) in p.segments.iter().zip(segments).enumerate() {
        let what = |field: &str| format!("segment {i} {field}");
        close(s.distance, &e["seg_distance"], 1e-9, &what("distance"));
        close(
            s.elevation_gain,
            &e["seg_elevation_gain"],
            1e-9,
            &what("elevation_gain"),
        );
        assert_eq!(
            segments::format_time(s.time_end),
            e["seg_time_end"].as_str().unwrap(),
            "{}",
            what("end")
        );
        if i == 0 {
            close(s.avg_pace, &e["seg_avg_pace"], 1e-9, &what("pace"));
            close(s.latitude, &e["seg_latitude"], 0.0, &what("latitude"));
            assert_eq!(
                segments::format_time(s.time_start),
                e["seg_time_start"].as_str().unwrap(),
                "{}",
                what("start")
            );
        } else {
            assert_eq!(
                s.time_start,
                p.segments[i - 1].time_end,
                "{}",
                what("start")
            );
            let minutes = (s.time_end - s.time_start).as_seconds_f64() / 60.0;
            assert!(
                (s.avg_pace - minutes / s.distance).abs() < 1e-9,
                "{}",
                what("pace")
            );
        }
        match (s.avg_speed, e["seg_avg_speed"].as_f64()) {
            (Some(a), Some(b)) => assert!((a - b).abs() < 1e-9, "{}", what("speed")),
            (a, b) => assert_eq!(a, b, "{}", what("speed")),
        }
        if check_heart_rate {
            close(
                s.avg_heart_rate as f64,
                &e["seg_avg_heart_rate"],
                0.0,
                &what("heart rate"),
            );
        }
    }

    // Best paces are time over distance rather than the reference's mean of segment paces, which
    // stays within a few seconds per km for full-length segments.
    let best = segments::best_segments(&p.segments, performances::segment_distances(p.view));
    let expected_best = expected["best"].as_object().unwrap();
    assert_eq!(best.len(), expected_best.len(), "best segment count");
    for b in best {
        close(
            b.pace,
            &expected_best[&(b.distance as i64).to_string()],
            0.05,
            "best pace",
        );
    }
}

/// Whether no two consecutive trackpoints share a position, so the segment cuts are those of the
/// reference.
fn cuts_match(xml: &str) -> bool {
    tcx::parse(xml)
        .unwrap()
        .points
        .windows(2)
        .all(|w| (w[0].latitude, w[0].longitude) != (w[1].latitude, w[1].longitude))
}

#[test]
fn synthetic_run_matches_the_reference() {
    let fixtures = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures");
    let xml = std::fs::read_to_string(fixtures.join("synthetic_run.tcx")).unwrap();
    let expected: Value = serde_json::from_str(
        &std::fs::read_to_string(fixtures.join("synthetic_run.expected.json")).unwrap(),
    )
    .unwrap();
    let processed = process("synthetic_run", &xml, track::DEFAULT_BODY_WEIGHT).unwrap();
    assert!(cuts_match(&xml), "the fixture has no standing still");
    assert_matches_reference(&processed, &expected, true, true);

    // The fixture has one 45 s gap. The reference has no pause because it smooths 1 s
    // recordings before detecting pauses.
    assert_eq!(expected["pause_minutes"].as_f64(), Some(0.0));
    assert!((processed.metrics.pause_minutes - 0.75).abs() < 1e-9);
    // It also counts 45 s of steps through it, at 156 steps per minute.
    assert_eq!(
        expected["total_steps"].as_f64().map(f64::round),
        Some(3045.0)
    );
    assert_eq!(processed.metrics.total_steps, 3045 - 117);
}

/// Opt-in check against real recordings:
/// `RUNNINGMATE_GOLDEN_DIR=/dir cargo test real_files -- --ignored`, where the directory holds
/// `.tcx` files and an `expected.json` keyed by file name.
#[test]
#[ignore = "needs RUNNINGMATE_GOLDEN_DIR with TCX files and reference values"]
fn real_files_match_the_reference() {
    let dir = std::env::var("RUNNINGMATE_GOLDEN_DIR").expect("RUNNINGMATE_GOLDEN_DIR");
    let dir = Path::new(&dir);
    let expected: Value =
        serde_json::from_str(&std::fs::read_to_string(dir.join("expected.json")).unwrap()).unwrap();
    for (name, values) in expected.as_object().unwrap() {
        let xml = std::fs::read_to_string(dir.join(name)).unwrap();
        let processed = process(
            name.trim_end_matches(".tcx"),
            &xml,
            track::DEFAULT_BODY_WEIGHT,
        )
        .unwrap();
        // Heart rate only matches the reference when every trackpoint with a position has one.
        let points = tcx::parse(&xml).unwrap().points.len();
        let aligned = xml.matches("<HeartRateBpm").count() == points;
        assert_matches_reference(&processed, values, aligned, cuts_match(&xml));
        println!(
            "{name}: ok ({} segments, heart rate {})",
            processed.segments.len(),
            if aligned {
                "compared"
            } else {
                "skipped: misaligned in the reference"
            }
        );
    }
}

#[test]
fn import_stores_activity_and_reimport_keeps_edits() {
    use crate::db::{Db, activities, performances};

    let fixtures = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures");
    let dir = tempfile::tempdir().unwrap();
    let source = dir.path().join("synthetic_run.tcx");
    std::fs::copy(fixtures.join("synthetic_run.tcx"), &source).unwrap();
    let imports = dir.path().join("imports");
    let db = Db::open_in_memory().unwrap();
    let mut conn = db.conn().unwrap();

    let (outcome, weather) = import_file(&mut conn, &source, &imports, "en").unwrap();
    let ImportOutcome::Imported { activity_id } = outcome else {
        panic!("expected an import, got {outcome:?}");
    };
    assert!(weather.is_some());
    assert!(source.exists(), "the source file is left in place");
    assert!(archive::archive_path(&imports, "synthetic_run").exists());

    let detail = activities::get(&conn, activity_id).unwrap();
    assert_eq!(detail.view_mode, ViewMode::Running);
    assert_eq!(detail.distance, Some(3.21));
    assert_eq!(detail.avg_pace.as_deref(), Some("05:44"));
    assert_eq!(detail.pause.as_deref(), Some("00:45"));
    assert_eq!(detail.total_steps, Some(2928));
    assert!(detail.is_new);
    assert!(!detail.from_iphone);
    let ago = chrono::Utc::now().timestamp() - detail.added_at.unwrap();
    assert!((0..600).contains(&ago));
    let segments: i64 = conn
        .query_row(
            "SELECT COUNT(*) FROM activity_details WHERE activity_id = ?1",
            [activity_id],
            |r| r.get(0),
        )
        .unwrap();
    assert_eq!(segments, 4);
    assert_eq!(
        performances::for_activity(&conn, activity_id)
            .unwrap()
            .len(),
        1
    );

    // Same file again: reported as duplicate, nothing added.
    let (again, _) = import_file(&mut conn, &source, &imports, "en").unwrap();
    assert_eq!(again, ImportOutcome::Duplicate { activity_id });

    // Re-import keeps the user's title and doesn't duplicate best performances. It restores the
    // distance changed to 5 km, and the shoe follows.
    conn.execute(
        "UPDATE activities SET title = 'My run', distance = 5 WHERE id = ?1",
        [activity_id],
    )
    .unwrap();
    conn.execute(
        "INSERT INTO shoes (id, name, distance, status) VALUES (7, 'Racer', 100, 1)",
        [],
    )
    .unwrap();
    activities::set_equipment(&mut conn, activity_id, Some(7)).unwrap();
    reimport(&mut conn, activity_id, &imports, "en").unwrap();
    let shoe: f64 = conn
        .query_row("SELECT distance FROM shoes WHERE id = 7", [], |r| r.get(0))
        .unwrap();
    assert!((shoe - (100.0 + 3.21)).abs() < 1e-9, "{shoe}");
    assert_eq!(
        activities::get(&conn, activity_id)
            .unwrap()
            .title
            .as_deref(),
        Some("My run")
    );
    assert_eq!(
        performances::for_activity(&conn, activity_id)
            .unwrap()
            .len(),
        1
    );
    let rows: i64 = conn
        .query_row(
            "SELECT COUNT(*) FROM best_performances WHERE activity_id = ?1",
            [activity_id],
            |r| r.get(0),
        )
        .unwrap();
    assert_eq!(rows, 1);

    let outline = route_outline(&conn, activity_id, &imports)
        .unwrap()
        .unwrap();
    assert!(outline.points.len() > 10 && outline.points.len() < 1100);
}

#[test]
fn same_day_and_distance_counts_as_similar() {
    use crate::db::{Db, activities::tests::insert_activity};

    let fixtures = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures");
    let dir = tempfile::tempdir().unwrap();
    let source = dir.path().join("synthetic_run.tcx");
    std::fs::copy(fixtures.join("synthetic_run.tcx"), &source).unwrap();
    let db = Db::open_in_memory().unwrap();
    let mut conn = db.conn().unwrap();

    // The same run, recorded by another app: same day, 3.23 km instead of 3.21 km.
    let start = file_start(&source).unwrap();
    insert_activity(
        &conn,
        77,
        "Running",
        start.timestamp() + 600,
        3.23,
        "Other app",
    );
    let (outcome, weather) = import_file(&mut conn, &source, dir.path(), "en").unwrap();
    assert_eq!(outcome, ImportOutcome::Similar { activity_id: 77 });
    assert!(weather.is_none());

    // A clearly different distance on the same day is imported.
    conn.execute("UPDATE activities SET distance = 5.0 WHERE id = 77", [])
        .unwrap();
    let (outcome, _) = import_file(&mut conn, &source, dir.path(), "en").unwrap();
    assert!(matches!(outcome, ImportOutcome::Imported { .. }));
}

#[test]
fn tolerance_is_one_percent_or_fifty_metres() {
    assert!(same_distance(10.0, 10.09));
    assert!(!same_distance(10.0, 10.2));
    assert!(same_distance(2.0, 2.05));
    assert!(!same_distance(2.0, 2.06));
}

#[test]
fn the_placeholder_heart_rates_are_cleared_once() {
    let dir = tempfile::tempdir().unwrap();
    let cleared = |before: (Option<i64>, Option<i64>)| {
        let db = Db::open_in_memory().unwrap();
        let insert = "INSERT INTO users (hr_min, hr_max) VALUES (?1, ?2)";
        let conn = db.conn().unwrap();
        conn.execute(insert, [before.0, before.1]).unwrap();
        conn.execute(
            "UPDATE users SET hr_min_changed = 1, hr_max_changed = 1",
            [],
        )
        .unwrap();
        drop(conn);
        apply_data_fixes(&db, dir.path(), "en").unwrap();
        db
    };
    let stored = |db: &Db| {
        let columns = "SELECT hr_min, hr_max, hr_min_changed, hr_max_changed FROM users";
        db.conn()
            .unwrap()
            .query_row(columns, [], |row| {
                let rates: (Option<i64>, Option<i64>) = (row.get(0)?, row.get(1)?);
                Ok((rates, (row.get::<_, i64>(2)?, row.get::<_, i64>(3)?)))
            })
            .unwrap()
    };
    let placeholders = (Some(110), Some(220));
    let db = cleared(placeholders);
    let (rates, changed) = stored(&db);
    assert_eq!(rates, (None, None));
    // The iPhone sees that they were removed now.
    assert!(changed.0 > 1 && changed.1 > 1);
    // Once: entered on purpose later, they stay.
    db.conn()
        .unwrap()
        .execute("UPDATE users SET hr_min = 110, hr_max = 220", [])
        .unwrap();
    apply_data_fixes(&db, dir.path(), "en").unwrap();
    assert_eq!(stored(&db).0, placeholders);

    for other in [
        (Some(110), Some(219)),
        (Some(109), Some(220)),
        (Some(110), None),
        (None, Some(220)),
        (None, None),
    ] {
        assert_eq!(stored(&cleared(other)), (other, (1, 1)));
    }
}

#[test]
fn stored_paces_of_60_seconds_become_the_next_minute_once() {
    let dir = tempfile::tempdir().unwrap();
    let db = Db::open_in_memory().unwrap();
    let columns = ["avg_pace", "fastest_pace", "slowest_pace", "pause"];
    let values = [
        (Some("08:60"), Some("09:00")),
        (Some("00:60"), Some("01:00")),
        (Some("99:60"), Some("100:00")),
        (Some("08:59"), Some("08:59")),
        (Some("10:00"), Some("10:00")),
        (Some(""), Some("")),
        (None, None),
    ];
    let tables = ["runs", "walking", "cycling"];
    let insert = |table: &str, id: usize, value: Option<&str>| {
        let sql = format!(
            "INSERT INTO {table} (activity_id, elevation_gain, avg_speed, avg_heart_rate,
                avg_pace, fastest_pace, slowest_pace, pause)
             VALUES (?1, 0, 10, 140, ?2, ?2, ?2, ?2)"
        );
        db.conn()
            .unwrap()
            .execute(&sql, params![id as i64, value])
            .unwrap();
    };
    for table in tables {
        for (id, (before, _)) in values.iter().enumerate() {
            insert(table, id, *before);
        }
    }
    apply_data_fixes(&db, dir.path(), "en").unwrap();
    // Once: what comes later is not touched again.
    insert("runs", values.len(), Some("08:60"));
    apply_data_fixes(&db, dir.path(), "en").unwrap();

    let conn = db.conn().unwrap();
    for table in tables {
        for column in columns {
            let stored: Vec<Option<String>> = conn
                .prepare(&format!(
                    "SELECT {column} FROM {table} WHERE activity_id < ?1 ORDER BY activity_id"
                ))
                .unwrap()
                .query_map([values.len() as i64], |r| r.get(0))
                .unwrap()
                .collect::<Result<_, _>>()
                .unwrap();
            let expected: Vec<Option<String>> = values
                .iter()
                .map(|(_, after)| after.map(String::from))
                .collect();
            assert_eq!(stored, expected, "{table}.{column}");
        }
    }
    let later: String = conn
        .query_row(
            "SELECT avg_pace FROM runs WHERE activity_id = ?1",
            [values.len() as i64],
            |r| r.get(0),
        )
        .unwrap();
    assert_eq!(later, "08:60");
}

#[test]
fn energy_is_recomputed_once_and_keeps_edits() {
    use crate::db::Db;

    let fixtures = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures");
    let dir = tempfile::tempdir().unwrap();
    let source = dir.path().join("synthetic_run.tcx");
    std::fs::copy(fixtures.join("synthetic_run.tcx"), &source).unwrap();
    let imports = dir.path().join("imports");
    let db = Db::open_in_memory().unwrap();
    let (outcome, _) = import_file(&mut db.conn().unwrap(), &source, &imports, "en").unwrap();
    let ImportOutcome::Imported { activity_id } = outcome else {
        panic!("expected an import, got {outcome:?}");
    };
    let energy = || -> (i64, i64, f64, String) {
        db.conn()
            .unwrap()
            .query_row(
                "SELECT a.calories, r.avg_power, d.seg_avg_power, a.title
                 FROM activities a JOIN runs r ON r.activity_id = a.id
                 JOIN activity_details d ON d.activity_id = a.id AND d.segment_id = 0
                 WHERE a.id = ?1",
                [activity_id],
                |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?, r.get(3)?)),
            )
            .unwrap()
    };
    let imported = energy();
    let spoil = || {
        db.conn()
            .unwrap()
            .execute_batch(
                "UPDATE activities SET calories = 1, title = 'My run';
                 UPDATE runs SET avg_power = 1;
                 UPDATE activity_details SET seg_avg_power = 1;",
            )
            .unwrap();
    };

    spoil();
    apply_data_fixes(&db, &imports, "en").unwrap();
    let (calories, power, segment_power, title) = energy();
    assert_eq!(
        (calories, power, segment_power),
        (imported.0, imported.1, imported.2)
    );
    assert_eq!(title, "My run");

    spoil();
    apply_data_fixes(&db, &imports, "en").unwrap();
    assert_eq!(energy().0, 1, "runs only once");
}

#[test]
fn grade_adjusted_pace_is_stored_and_filled_in_once() {
    use crate::db::{Db, activities};

    let fixtures = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures");
    let dir = tempfile::tempdir().unwrap();
    let source = dir.path().join("synthetic_run.tcx");
    std::fs::copy(fixtures.join("synthetic_run.tcx"), &source).unwrap();
    let imports = dir.path().join("imports");
    let db = Db::open_in_memory().unwrap();
    let (outcome, _) = import_file(&mut db.conn().unwrap(), &source, &imports, "en").unwrap();
    let ImportOutcome::Imported { activity_id } = outcome else {
        panic!("expected an import, got {outcome:?}");
    };
    let stored = || {
        let conn = db.conn().unwrap();
        let detail = activities::get(&conn, activity_id).unwrap();
        let splits = crate::analysis::segments(&conn, activity_id).unwrap();
        (
            detail.avg_gap,
            splits.iter().map(|s| s.gap).collect::<Vec<_>>(),
        )
    };
    let imported = stored();
    assert!(
        imported.0.as_deref().is_some_and(|g| g.len() == 5),
        "{imported:?}"
    );
    assert_eq!(imported.1.len(), 4);
    assert!(imported.1.iter().all(|g| g.is_some_and(|g| g > 0.0)));

    // As stored before the grade-adjusted pace was computed.
    let forget = || {
        db.conn()
            .unwrap()
            .execute_batch(
                "UPDATE runs SET avg_gap = NULL;
                 UPDATE activity_details SET seg_avg_gap = NULL;",
            )
            .unwrap();
    };
    forget();
    apply_data_fixes(&db, &imports, "en").unwrap();
    assert_eq!(stored(), imported);

    forget();
    apply_data_fixes(&db, &imports, "en").unwrap();
    assert_eq!(stored().0, None, "runs only once");
}

#[test]
fn pauses_and_segments_are_recomputed_once_and_keep_edits() {
    use crate::db::{Db, activities};

    let fixtures = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures");
    let dir = tempfile::tempdir().unwrap();
    let source = dir.path().join("synthetic_run.tcx");
    std::fs::copy(fixtures.join("synthetic_run.tcx"), &source).unwrap();
    let imports = dir.path().join("imports");
    let db = Db::open_in_memory().unwrap();
    let (outcome, _) = import_file(&mut db.conn().unwrap(), &source, &imports, "en").unwrap();
    let ImportOutcome::Imported { activity_id } = outcome else {
        panic!("expected an import, got {outcome:?}");
    };
    let stored = || -> (Option<i64>, i64, i64, String) {
        let conn = db.conn().unwrap();
        let detail = activities::get(&conn, activity_id).unwrap();
        let (segments, bests) = conn
            .query_row(
                "SELECT (SELECT COUNT(*) FROM activity_details WHERE activity_id = ?1),
                        (SELECT COUNT(*) FROM best_performances WHERE activity_id = ?1)",
                [activity_id],
                |r| Ok((r.get(0)?, r.get(1)?)),
            )
            .unwrap();
        (detail.total_steps, segments, bests, detail.title.unwrap())
    };
    let imported = stored();
    // As an earlier version left it, plus the user's edits.
    let spoil = || {
        db.conn()
            .unwrap()
            .execute_batch(
                "UPDATE activities SET title = 'My run', distance = 3.3;
                 UPDATE runs SET total_steps = 1;
                 DELETE FROM activity_details WHERE segment_id > 0;
                 DELETE FROM best_performances;",
            )
            .unwrap();
    };

    spoil();
    apply_data_fixes(&db, &imports, "en").unwrap();
    let (steps, segments, bests, title) = stored();
    assert_eq!(
        (steps, segments, bests),
        (imported.0, imported.1, imported.2)
    );
    assert_eq!(title, "My run");
    let distance = activities::get(&db.conn().unwrap(), activity_id)
        .unwrap()
        .distance;
    assert_eq!(distance, Some(3.3));

    spoil();
    apply_data_fixes(&db, &imports, "en").unwrap();
    assert_eq!(stored().0, Some(1), "runs only once");
}

#[test]
fn clock_jumps_are_fixed_in_stored_activities_not_edited() {
    use crate::db::Db;

    let fixtures = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures");
    let dir = tempfile::tempdir().unwrap();
    let source = dir.path().join("synthetic_run.tcx");
    std::fs::copy(fixtures.join("synthetic_run.tcx"), &source).unwrap();
    let imports = dir.path().join("imports");
    let db = Db::open_in_memory().unwrap();
    let (outcome, _) = import_file(&mut db.conn().unwrap(), &source, &imports, "en").unwrap();
    let ImportOutcome::Imported { activity_id } = outcome else {
        panic!("expected an import, got {outcome:?}");
    };
    // As Garmin exported it: a first point without GPS two weeks before all the others.
    let xml = std::fs::read_to_string(&source).unwrap().replacen(
        "<Trackpoint>",
        "<Trackpoint><Time>2025-02-15T07:30:00Z</Time></Trackpoint><Trackpoint>",
        1,
    );
    archive::write(&imports, "synthetic_run", &xml).unwrap();
    let date = || -> i64 {
        db.conn()
            .unwrap()
            .query_row(
                "SELECT date FROM activities WHERE id = ?1",
                [activity_id],
                |r| r.get(0),
            )
            .unwrap()
    };
    let stored = date();

    let set_edited = |edited: bool| {
        db.conn()
            .unwrap()
            .execute(
                "UPDATE activities SET edited = ?1 WHERE id = ?2",
                rusqlite::params![edited, activity_id],
            )
            .unwrap();
    };
    set_edited(true);
    assert!(fix_clock_jumps(&db, &imports, "en").unwrap().is_empty());
    assert_eq!(date(), stored, "edited activities are left alone");

    set_edited(false);
    let weather = fix_clock_jumps(&db, &imports, "en").unwrap();
    assert_eq!(weather.len(), 1);
    assert_eq!(date(), stored - 14 * 24 * 3600);
}

#[test]
fn new_route_segment_is_matched_in_archived_activities() {
    use crate::db::{Db, route_segments};

    let fixtures = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures");
    let dir = tempfile::tempdir().unwrap();
    let source = dir.path().join("synthetic_run.tcx");
    std::fs::copy(fixtures.join("synthetic_run.tcx"), &source).unwrap();
    let imports = dir.path().join("imports");
    let db = Db::open_in_memory().unwrap();
    let (outcome, _) = import_file(&mut db.conn().unwrap(), &source, &imports, "en").unwrap();
    let ImportOutcome::Imported { activity_id } = outcome else {
        panic!("expected an import, got {outcome:?}");
    };
    let track = crate::analysis::load_track(&db.conn().unwrap(), activity_id, &imports)
        .unwrap()
        .unwrap();
    let total = track.distance_km[track.len() - 1];
    let shape = segment_match::cut(&track, total * 0.3, total * 0.7).unwrap();
    let segment = route_segments::create(
        &db.conn().unwrap(),
        "Middle",
        track.view,
        activity_id,
        &shape,
        0,
    )
    .unwrap();

    assert_eq!(match_segment(&db, &imports, segment).unwrap(), 1);
    // Matching again replaces the passes instead of adding to them.
    assert_eq!(match_segment(&db, &imports, segment).unwrap(), 1);
    let detail = route_segments::get(&db.conn().unwrap(), segment).unwrap();
    assert_eq!(detail.leaderboard.len(), 1);
    assert_eq!(detail.leaderboard[0].activity_id, activity_id);
    assert_eq!(detail.leaderboard[0].rank, 1);
}

#[test]
fn gpx_import_matches_the_same_run_as_tcx() {
    use crate::db::{Db, activities};

    let fixtures = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures");
    let dir = tempfile::tempdir().unwrap();
    let source = dir.path().join("synthetic_run.gpx");
    std::fs::copy(fixtures.join("synthetic_run.gpx"), &source).unwrap();
    let imports = dir.path().join("imports");
    let db = Db::open_in_memory().unwrap();
    let mut conn = db.conn().unwrap();

    assert_eq!(
        file_start(&source).unwrap().to_rfc3339(),
        "2025-03-01T07:30:01+00:00",
        "the first trackpoint, not the metadata time"
    );
    let (outcome, _) = import_file(&mut conn, &source, &imports, "en").unwrap();
    let ImportOutcome::Imported { activity_id } = outcome else {
        panic!("expected an import, got {outcome:?}");
    };
    let detail = activities::get(&conn, activity_id).unwrap();
    assert_eq!(detail.view_mode, ViewMode::Running);
    assert_eq!(detail.distance, Some(3.21));
    assert_eq!(detail.avg_pace.as_deref(), Some("05:44"));
    assert_eq!(detail.total_steps, Some(2928));

    // Archived as TCX, so re-import and analysis read it like any other activity.
    let xml = archive::read(&archive::archive_path(&imports, "synthetic_run")).unwrap();
    assert_eq!(tcx::parse(&xml).unwrap().points.len(), 1100);
    reimport(&mut conn, activity_id, &imports, "en").unwrap();
    assert_eq!(
        activities::get(&conn, activity_id).unwrap().distance,
        Some(3.21)
    );
}

/// The file `name` inside an archive.
fn archived_file(archive: &Path, name: &str) -> Vec<u8> {
    use std::io::Read;

    let file = std::fs::File::open(archive).unwrap();
    let mut tar = tar::Archive::new(flate2::read::GzDecoder::new(file));
    let mut entry = tar
        .entries()
        .unwrap()
        .map(Result::unwrap)
        .find(|entry| entry.path().unwrap().to_str() == Some(name))
        .unwrap_or_else(|| panic!("no {name}"));
    let mut bytes = Vec::new();
    entry.read_to_end(&mut bytes).unwrap();
    bytes
}

#[test]
fn fit_import_matches_the_same_run_as_tcx() {
    use crate::db::{Db, activities};

    let fixtures = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures");
    let dir = tempfile::tempdir().unwrap();
    let source = dir.path().join("synthetic_run.FIT");
    std::fs::copy(fixtures.join("synthetic_run.fit"), &source).unwrap();
    let imports = dir.path().join("imports");
    let db = Db::open_in_memory().unwrap();
    let mut conn = db.conn().unwrap();

    assert_eq!(
        file_start(&source).unwrap().to_rfc3339(),
        "2025-03-01T07:30:01+00:00"
    );
    let (outcome, _) = import_file(&mut conn, &source, &imports, "en").unwrap();
    let ImportOutcome::Imported { activity_id } = outcome else {
        panic!("expected an import, got {outcome:?}");
    };
    let detail = activities::get(&conn, activity_id).unwrap();
    assert_eq!(detail.view_mode, ViewMode::Running);
    assert_eq!(detail.distance, Some(3.21));
    assert_eq!(detail.avg_pace.as_deref(), Some("05:44"));
    assert_eq!(detail.total_steps, Some(2928));

    // Archived as TCX, with the original beside it.
    let archive = archive::archive_path(&imports, "synthetic_run");
    let xml = archive::read(&archive).unwrap();
    assert_eq!(tcx::parse(&xml).unwrap().points.len(), 1100);
    assert_eq!(
        archived_file(&archive, "synthetic_run.fit"),
        std::fs::read(&source).unwrap()
    );
    reimport(&mut conn, activity_id, &imports, "en").unwrap();

    // The same run in another format is the same file.
    let tcx = dir.path().join("synthetic_run.tcx");
    std::fs::copy(fixtures.join("synthetic_run.tcx"), &tcx).unwrap();
    assert_eq!(
        import_file(&mut conn, &tcx, &imports, "en").unwrap().0,
        ImportOutcome::Duplicate { activity_id }
    );
}

#[test]
fn a_fit_file_without_gps_waits_with_its_original() {
    use crate::db::Db;
    use repair::FixEdit;

    let dir = tempfile::tempdir().unwrap();
    let source = dir.path().join("treadmill.fit");
    let bytes = fit::tests::indoor(1, &[(0, 120), (300, 130), (600, 140)]);
    std::fs::write(&source, &bytes).unwrap();
    let imports = dir.path().join("imports");
    let db = Db::open_in_memory().unwrap();
    let mut conn = db.conn().unwrap();

    let (outcome, _) = import_file(&mut conn, &source, &imports, "en").unwrap();
    let file_id = "treadmill".to_string();
    assert_eq!(outcome, ImportOutcome::NeedsRoute { file_id });
    assert_eq!(pending::list(&imports).unwrap()[0].distance, Some(1.8));

    let found = pending::source(&conn, &imports, "treadmill").unwrap();
    let edit = FixEdit {
        from: found.samples[0].time,
        to: found.samples[2].time,
        path: vec![(48.0, 2.0), (48.0 + 1800.0 / 111_200.0, 2.0)],
    };
    let (outcome, _) = pending::import(&mut conn, "treadmill", &[edit], &imports, "en").unwrap();
    assert!(matches!(outcome, ImportOutcome::Imported { .. }));
    assert_eq!(
        archived_file(
            &archive::original_path(&imports, "treadmill"),
            "treadmill.fit"
        ),
        bytes
    );
}

#[test]
fn a_fit_file_that_cannot_be_read_stores_nothing() {
    use crate::db::Db;

    let dir = tempfile::tempdir().unwrap();
    let imports = dir.path().join("imports");
    let db = Db::open_in_memory().unwrap();
    let mut conn = db.conn().unwrap();
    let run = fit::tests::indoor(1, &[(0, 120), (300, 130)]);
    // Sports without a view don't wait for a route either, which would not help them.
    let swim = fit::tests::indoor(5, &[(0, 120), (300, 130)]);
    let strength = fit::tests::indoor(10, &[(0, 120), (300, 130), (600, 140)]);
    let short = fit::tests::indoor(10, &[(0, 120)]);
    for (name, bytes, reason) in [
        ("cut.fit", &run[..40], "damaged"),
        ("swim.fit", &swim, "unsupported sport \"FIT sport 5\""),
        (
            "strength.fit",
            &strength,
            "unsupported sport \"FIT sport 10\"",
        ),
        ("short.fit", &short, "unsupported sport \"FIT sport 10\""),
    ] {
        let source = dir.path().join(name);
        std::fs::write(&source, bytes).unwrap();
        let error = import_file(&mut conn, &source, &imports, "en").unwrap_err();
        assert!(error.to_string().contains(reason), "{name}: {error}");
        assert!(!imports.exists(), "{name}");
    }
}

#[test]
fn fixing_a_route_recomputes_the_activity_and_reverts() {
    use crate::db::{Db, activities};
    use repair::FixEdit;

    let fixtures = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures");
    let dir = tempfile::tempdir().unwrap();
    let source = dir.path().join("synthetic_run.tcx");
    std::fs::copy(fixtures.join("synthetic_run.tcx"), &source).unwrap();
    let imports = dir.path().join("imports");
    let db = Db::open_in_memory().unwrap();
    let mut conn = db.conn().unwrap();
    let (ImportOutcome::Imported { activity_id }, _) =
        import_file(&mut conn, &source, &imports, "en").unwrap()
    else {
        panic!("expected an import");
    };
    conn.execute(
        "UPDATE activities SET title = 'My run' WHERE id = ?1",
        [activity_id],
    )
    .unwrap();

    let found = fix_source(&conn, activity_id, &imports).unwrap();
    assert!(!found.has_original);
    let samples = &found.samples;
    // Everything from sample 100 on, drawn as a detour of a detour about 1 km east.
    let (a, b) = (&samples[100], &samples[samples.len() - 1]);
    let start = (a.lat.unwrap(), a.lon.unwrap());
    let path = vec![
        start,
        (start.0, start.1 + 0.0135),
        (b.lat.unwrap(), b.lon.unwrap()),
    ];
    let metres = |a: (f64, f64), b: (f64, f64)| -> f64 {
        geographiclib_rs::InverseGeodesic::inverse(
            &geographiclib_rs::Geodesic::wgs84(),
            a.0,
            a.1,
            b.0,
            b.1,
        )
    };
    let before: f64 = samples[..=100]
        .windows(2)
        .map(|w| {
            metres(
                (w[0].lat.unwrap(), w[0].lon.unwrap()),
                (w[1].lat.unwrap(), w[1].lon.unwrap()),
            )
        })
        .sum();
    let drawn: f64 = path.windows(2).map(|w| metres(w[0], w[1])).sum();
    let edit = FixEdit {
        from: a.time,
        to: b.time,
        path,
    };
    fix_activity(&mut conn, activity_id, &[edit], &imports, "en").unwrap();
    let fixed = activities::get(&conn, activity_id).unwrap();
    let expected = (before + drawn) / 1000.0;
    let distance = fixed.distance.unwrap();
    assert!(
        (distance - expected).abs() < 0.02,
        "{distance} vs {expected}"
    );
    assert_eq!(fixed.title.as_deref(), Some("My run"));
    assert!(
        fix_source(&conn, activity_id, &imports)
            .unwrap()
            .has_original
    );

    revert_fix(&mut conn, activity_id, &imports, "en").unwrap();
    assert_eq!(
        activities::get(&conn, activity_id).unwrap().distance,
        Some(3.21)
    );
    assert!(
        !fix_source(&conn, activity_id, &imports)
            .unwrap()
            .has_original
    );
}

#[test]
fn a_file_without_gps_waits_for_its_drawn_route() {
    use crate::db::{Db, activities};
    use repair::FixEdit;

    // Ten minutes on a treadmill: times, heart rate and the foot pod's distance, no GPS.
    let points: String = (0..=600)
        .map(|s| {
            format!(
                "<Trackpoint><Time>{}</Time><DistanceMeters>{}</DistanceMeters><HeartRateBpm><Value>140</Value></HeartRateBpm></Trackpoint>",
                (chrono::DateTime::from_timestamp(1_746_522_000 + s, 0).unwrap()).to_rfc3339(),
                s * 3
            )
        })
        .collect();
    let xml = format!(
        r#"<TrainingCenterDatabase xmlns="http://www.garmin.com/xmlschemas/TrainingCenterDatabase/v2"><Activities><Activity Sport="Running"><Lap><Track>{points}</Track></Lap></Activity></Activities></TrainingCenterDatabase>"#
    );
    let dir = tempfile::tempdir().unwrap();
    let source = dir.path().join("treadmill.tcx");
    std::fs::write(&source, xml).unwrap();
    let imports = dir.path().join("imports");
    let db = Db::open_in_memory().unwrap();
    let mut conn = db.conn().unwrap();

    let (outcome, _) = import_file(&mut conn, &source, &imports, "en").unwrap();
    assert_eq!(
        outcome,
        ImportOutcome::NeedsRoute {
            file_id: "treadmill".into()
        }
    );
    let waiting = pending::list(&imports).unwrap();
    assert_eq!(waiting.len(), 1);
    assert_eq!(waiting[0].distance, Some(1.8));
    assert_eq!(waiting[0].duration, 600.0);
    assert_eq!(waiting[0].view_mode, ViewMode::Running);
    assert!(pending::source(&conn, &imports, "../treadmill").is_err());

    let found = pending::source(&conn, &imports, "treadmill").unwrap();
    assert_eq!(found.issues[0].kind, repair::FixIssueKind::NoGps);
    // 1.8 km north.
    let edit = FixEdit {
        from: found.samples[0].time,
        to: found.samples[600].time,
        path: vec![(48.0, 2.0), (48.0 + 1800.0 / 111_200.0, 2.0)],
    };
    let (outcome, _) = pending::import(&mut conn, "treadmill", &[edit], &imports, "en").unwrap();
    let ImportOutcome::Imported { activity_id } = outcome else {
        panic!("expected an import, got {outcome:?}");
    };
    let detail = activities::get(&conn, activity_id).unwrap();
    assert!(
        (detail.distance.unwrap() - 1.8).abs() < 0.02,
        "{:?}",
        detail.distance
    );
    assert!(pending::list(&imports).unwrap().is_empty());
    assert!(archive::original_path(&imports, "treadmill").exists());

    // The original has no route to go back to.
    assert!(
        !fix_source(&conn, activity_id, &imports)
            .unwrap()
            .has_original
    );
    assert!(revert_fix(&mut conn, activity_id, &imports, "en").is_err());
    assert!(archive::archive_path(&imports, "treadmill").exists());

    // Deleted, the file is not kept for another route.
    activities::delete(&mut conn, activity_id).unwrap();
    let (outcome, _) = import_file(&mut conn, &source, &imports, "en").unwrap();
    assert_eq!(outcome, ImportOutcome::Deleted);
    assert!(pending::list(&imports).unwrap().is_empty());

    // One that was still waiting when its activity was deleted is refused as well.
    pending::keep(
        &imports,
        "treadmill",
        &std::fs::read_to_string(&source).unwrap(),
        &[],
    )
    .unwrap();
    let edit = FixEdit {
        from: found.samples[0].time,
        to: found.samples[600].time,
        path: vec![(48.0, 2.0), (48.0 + 1800.0 / 111_200.0, 2.0)],
    };
    let (outcome, _) = pending::import(&mut conn, "treadmill", &[edit], &imports, "en").unwrap();
    assert_eq!(outcome, ImportOutcome::Deleted);
    assert!(pending::list(&imports).unwrap().is_empty());
}

#[test]
fn deleted_activities_are_not_imported_again() {
    use crate::db::{Db, activities, connectors};

    let fixtures = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures");
    let dir = tempfile::tempdir().unwrap();
    let copy = |name: &str| {
        let path = dir.path().join(name);
        std::fs::copy(fixtures.join("synthetic_run.tcx"), &path).unwrap();
        path
    };
    let imports = dir.path().join("imports");
    let db = Db::open_in_memory().unwrap();
    let mut conn = db.conn().unwrap();
    let import = |conn: &mut rusqlite::Connection, path: &Path| {
        import_file(conn, path, &imports, "en").unwrap().0
    };

    let source = copy("synthetic_run.tcx");
    let ImportOutcome::Imported { activity_id } = import(&mut conn, &source) else {
        panic!("expected an import");
    };
    let detail = activities::get(&conn, activity_id).unwrap();
    assert_eq!(detail.source.as_deref(), Some("file"));
    assert_eq!(detail.source_id.as_deref(), Some("synthetic_run"));

    // The same run from Garmin and under another name is skipped, and remembered with it.
    let garmin = copy("garmin_activity_2025-05-06_99.tcx");
    assert_eq!(
        import(&mut conn, &garmin),
        ImportOutcome::Similar { activity_id }
    );
    let other = copy("same_run.tcx");
    assert_eq!(
        import(&mut conn, &other),
        ImportOutcome::Similar { activity_id }
    );
    // A second device started ten minutes earlier: every skipped copy counts, not just the last.
    let third = dir.path().join("second_device.tcx");
    let shifted = std::fs::read_to_string(fixtures.join("synthetic_run.tcx"))
        .unwrap()
        .replace("<Time>2025-03-01T07:3", "<Time>2025-03-01T07:2")
        .replace("<Time>2025-03-01T07:4", "<Time>2025-03-01T07:3");
    std::fs::write(&third, shifted).unwrap();
    assert_eq!(
        import(&mut conn, &third),
        ImportOutcome::Similar { activity_id }
    );
    // Skipping doesn't claim a link to a service.
    assert!(connectors::links(&conn, activity_id).unwrap().is_empty());

    activities::delete(&mut conn, activity_id).unwrap();
    for path in [&source, &garmin, &other, &third] {
        assert_eq!(import(&mut conn, path), ImportOutcome::Deleted, "{path:?}");
    }
    assert_eq!(
        activities::count(&conn, ViewMode::All, &Default::default()).unwrap(),
        0
    );

    // Another activity that happens to have a deleted file's name is imported.
    let later = std::fs::read_to_string(fixtures.join("synthetic_run.tcx"))
        .unwrap()
        .replace("<Time>2025-03-01", "<Time>2025-03-02");
    std::fs::write(&source, later).unwrap();
    assert!(matches!(
        import(&mut conn, &source),
        ImportOutcome::Imported { .. }
    ));
}

#[test]
fn garmin_downloads_store_their_id() {
    use crate::db::{Db, activities};

    let dir = tempfile::tempdir().unwrap();
    let source = dir.path().join("garmin_activity_2025-05-06_99.tcx");
    let fixture = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures/synthetic_run.tcx");
    std::fs::copy(fixture, &source).unwrap();
    let db = Db::open_in_memory().unwrap();
    let mut conn = db.conn().unwrap();
    let (outcome, _) = import_file(&mut conn, &source, dir.path(), "en").unwrap();
    let ImportOutcome::Imported { activity_id } = outcome else {
        panic!("expected an import");
    };
    let detail = activities::get(&conn, activity_id).unwrap();
    assert_eq!(detail.source.as_deref(), Some("garmin"));
    assert_eq!(detail.source_id.as_deref(), Some("99"));

    let stored: (String, String) = conn
        .query_row("SELECT source, source_id FROM activities", [], |r| {
            Ok((r.get(0)?, r.get(1)?))
        })
        .unwrap();
    assert_eq!(stored, ("garmin".into(), "99".into()));

    // Rows without a source (written by an earlier version) are read from the file name.
    conn.execute("UPDATE activities SET source = NULL, source_id = NULL", [])
        .unwrap();
    let detail = activities::get(&conn, activity_id).unwrap();
    assert_eq!(detail.source_id.as_deref(), Some("99"));
}

/// Imports `tests/fixtures/synthetic_run.tcx`, changed by `change`, as `name` in `dir`.
fn import_changed(
    conn: &mut rusqlite::Connection,
    dir: &Path,
    name: &str,
    change: impl Fn(String) -> String,
) -> ImportOutcome {
    let fixture = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures/synthetic_run.tcx");
    let path = dir.join(name);
    std::fs::write(&path, change(std::fs::read_to_string(fixture).unwrap())).unwrap();
    import_file(conn, &path, &dir.join("imports"), "en")
        .unwrap()
        .0
}

#[test]
fn deleting_does_not_block_the_same_distance_at_another_time() {
    use crate::db::{Db, activities};

    let dir = tempfile::tempdir().unwrap();
    let db = Db::open_in_memory().unwrap();
    let mut conn = db.conn().unwrap();
    let evening = |xml: String| xml.replace("<Time>2025-03-01T07", "<Time>2025-03-01T18");
    let ImportOutcome::Imported { activity_id } =
        import_changed(&mut conn, dir.path(), "there.tcx", |xml| xml)
    else {
        panic!("expected an import");
    };
    assert_eq!(
        import_changed(&mut conn, dir.path(), "back.tcx", evening),
        ImportOutcome::Similar { activity_id }
    );
    activities::delete(&mut conn, activity_id).unwrap();
    assert!(matches!(
        import_changed(&mut conn, dir.path(), "back.tcx", evening),
        ImportOutcome::Imported { .. }
    ));
}

#[test]
fn a_deleted_file_is_known_by_its_own_start_not_the_date() {
    use crate::db::{Db, activities};

    let dir = tempfile::tempdir().unwrap();
    let imports = dir.path().join("imports");
    let db = Db::open_in_memory().unwrap();
    // No GPS for the first quarter of an hour.
    let late_gps = |xml: String| {
        let mut parts: Vec<String> = xml.split("<Trackpoint>").map(String::from).collect();
        for part in parts.iter_mut().skip(1).take(900) {
            let from = part.find("<Position>").unwrap();
            let to = part.find("</Position>").unwrap() + "</Position>".len();
            part.replace_range(from..to, "");
        }
        parts.join("<Trackpoint>")
    };
    let first_time = chrono::DateTime::parse_from_rfc3339("2025-03-01T07:30:01Z")
        .unwrap()
        .timestamp();
    for upgraded in [false, true] {
        let mut conn = db.conn().unwrap();
        let ImportOutcome::Imported { activity_id } =
            import_changed(&mut conn, dir.path(), "late.tcx", late_gps)
        else {
            panic!("expected an import");
        };
        // The date as corrected by hand or moved by a drawn route.
        conn.execute("UPDATE activities SET date = date + 3600", [])
            .unwrap();
        if upgraded {
            // Stored before the start of the file was.
            conn.execute_batch("UPDATE activities SET file_start = NULL; DELETE FROM data_fixes;")
                .unwrap();
            drop(conn);
            apply_data_fixes(&db, &imports, "en").unwrap();
            conn = db.conn().unwrap();
        }
        let start: i64 = conn
            .query_row("SELECT file_start FROM activities", [], |r| r.get(0))
            .unwrap();
        assert_eq!(start, first_time);

        activities::delete(&mut conn, activity_id).unwrap();
        assert_eq!(
            import_changed(&mut conn, dir.path(), "late.tcx", late_gps),
            ImportOutcome::Deleted
        );
        conn.execute("DELETE FROM deleted_sources", []).unwrap();
    }
}

#[test]
fn correcting_only_the_heart_rate_counts_as_a_change() {
    use crate::db::{Db, activities};
    use repair::{SampleChannel, SampleEdit, SampleOp};

    let fixtures = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures");
    let dir = tempfile::tempdir().unwrap();
    let db = Db::open_in_memory().unwrap();
    let mut conn = db.conn().unwrap();
    let source = fixtures.join("synthetic_run.tcx");
    let (outcome, _) = import_file(&mut conn, &source, dir.path(), "en").unwrap();
    let ImportOutcome::Imported { activity_id } = outcome else {
        panic!("expected an import, got {outcome:?}");
    };
    let samples = fix_source(&conn, activity_id, dir.path()).unwrap().samples;
    let edit = SampleEdit {
        channel: SampleChannel::HeartRate,
        from: samples[0].time,
        to: samples[9].time,
        op: SampleOp::Set { value: 120.0 },
    };
    activities::set_changed_at(&conn, activity_id, 7).unwrap();
    fix_samples(&mut conn, activity_id, &[edit], dir.path(), "en").unwrap();
    assert!(activities::changed_at(&conn, activity_id).unwrap() > 7);
    activities::set_changed_at(&conn, activity_id, 7).unwrap();
    revert_fix(&mut conn, activity_id, dir.path(), "en").unwrap();
    assert!(activities::changed_at(&conn, activity_id).unwrap() > 7);
}

/// A run the iPhone sent: a point a second heading north at 3 m/s, measured as `measured` metres. With
/// `other`, a second recording a kilometre to the east is mixed into the route.
fn sent_by_iphone(seconds: i64, measured: f64, other: bool) -> String {
    let point = |ms: i64, east: f64| {
        let time = chrono::DateTime::from_timestamp_millis(1_794_662_412_000 + ms).unwrap();
        let north = 48.6 + ms as f64 / 1000.0 * 0.000027;
        format!(
            "<Trackpoint><Time>{}</Time><Position><LatitudeDegrees>{north}</LatitudeDegrees>\
             <LongitudeDegrees>{}</LongitudeDegrees></Position>\
             <AltitudeMeters>10</AltitudeMeters></Trackpoint>",
            time.to_rfc3339(),
            -3.8 + east,
        )
    };
    let points: String = (0..=seconds)
        .map(|s| {
            let second = if other {
                point(s * 1000 + 500, 0.0136)
            } else {
                String::new()
            };
            point(s * 1000, 0.0) + &second
        })
        .collect();
    format!(
        "<TrainingCenterDatabase><Activities><Activity Sport=\"Running\"><Lap>\
         <DistanceMeters>{measured}</DistanceMeters><Track>{points}</Track></Lap></Activity>\
         </Activities></TrainingCenterDatabase>"
    )
}

#[test]
fn a_route_mixed_from_two_recordings_counts_as_measured() {
    let xml = sent_by_iphone(1200, 3600.0, true);
    let mixed = process("iphone-sync.healthkit.A1", &xml, 70.0).unwrap();
    assert_eq!(mixed.metrics.distance, 3.6);
    // The splits, and with them the best times, too.
    let splits: f64 = mixed.segments.iter().map(|s| s.distance).sum();
    assert!((splits - 3.6).abs() < 0.05, "{splits}");
    // Files from elsewhere are calculated as before.
    let file = process("a-file", &xml, 70.0).unwrap();
    assert!(file.metrics.distance > 1000.0);
}

#[test]
fn a_single_jump_makes_no_best_time() {
    // Half way the recording goes on eight kilometres to the east.
    let (at, run) = (600, sent_by_iphone(1200, 3600.0, false));
    let mut parts = run.split("<Trackpoint>");
    let head = parts.next().unwrap().to_string();
    let run = parts.enumerate().fold(head, |xml, (second, point)| {
        let point = if second > at {
            point.replace("-3.8<", "-3.69<")
        } else {
            point.to_string()
        };
        xml + "<Trackpoint>" + &point
    });
    let processed = process("iphone-sync.healthkit.A1", &run, 70.0).unwrap();
    assert_eq!(processed.metrics.distance, 3.6);
    // At 3 m/s a kilometre takes five and a half minutes everywhere.
    for split in &processed.segments {
        assert!((5.0..6.2).contains(&split.avg_pace), "{}", split.avg_pace);
    }
}

#[test]
fn a_route_with_gaps_has_the_measured_distance_but_no_longer_steps() {
    let whole = process(
        "iphone-sync.healthkit.A1",
        &sent_by_iphone(1200, 3600.0, false),
        70.0,
    )
    .unwrap();
    let gaps = process(
        "iphone-sync.healthkit.A1",
        &sent_by_iphone(1200, 9000.0, false),
        70.0,
    )
    .unwrap();
    assert_eq!(gaps.metrics.distance, 9.0);
    assert_eq!(gaps.track.distance_km, whole.track.distance_km);
    // Measured a little differently, the route counts as always.
    let near = process(
        "iphone-sync.healthkit.A1",
        &sent_by_iphone(1200, 3500.0, false),
        70.0,
    )
    .unwrap();
    assert_eq!(near.metrics.distance, whole.metrics.distance);
}

#[test]
fn stored_distances_are_corrected_once_and_a_copy_they_hid_goes() {
    let dir = tempfile::tempdir().unwrap();
    let imports = dir.path().join("imports");
    let db = Db::open_in_memory().unwrap();
    // As the version before stored them: along the route.
    let add = |file_id: &str, xml: &str, day: i64| {
        let xml = &xml.replace("2026-11-14", &format!("2026-11-{}", 14 + day));
        let mut p = process(file_id, xml, 70.0).unwrap();
        p.track = Track::new(p.track.points, p.view, 70.0);
        p.metrics = metrics::compute(&p.track);
        p.segments = segments::split(&p.track);
        let mut conn = db.conn().unwrap();
        let id = store(&mut conn, &p, None, "en").unwrap();
        archive::write(&imports, file_id, xml).unwrap();
        activities::set_changed_at(&conn, id, 5).unwrap();
        id
    };
    let mixed = sent_by_iphone(1200, 3600.0, true);
    let garmin = add(
        "garmin_activity_2026-11-14_1",
        &sent_by_iphone(1200, 0.0, false),
        0,
    );
    let copy = add("iphone-sync.healthkit.COPY", &mixed, 0);
    let alone = add("iphone-sync.healthkit.ALONE", &mixed, 1);
    let edited = add("iphone-sync.healthkit.EDITED", &mixed, 2);
    let good = add(
        "iphone-sync.healthkit.GOOD",
        &sent_by_iphone(1200, 3600.0, false),
        3,
    );
    let conn = || db.conn().unwrap();
    conn()
        .execute("UPDATE activities SET distance = 4 WHERE id = ?1", [edited])
        .unwrap();
    let distance = |id: i64| activities::distance_of(&conn(), id).unwrap();
    let before = distance(good);
    assert!(distance(alone) > 1000.0);

    apply_data_fixes(&db, &imports, "en").unwrap();
    assert_eq!(distance(alone), 3.6);
    assert_eq!(distance(edited), 4.0);
    assert_eq!(distance(good), before);
    // Told by nobody: the recording is the same.
    assert_eq!(activities::changed_at(&conn(), alone).unwrap(), 5);
    let exists = |id: i64| {
        conn()
            .query_row("SELECT COUNT(*) FROM activities WHERE id = ?1", [id], |r| {
                r.get::<_, i64>(0)
            })
            .unwrap()
            == 1
    };
    assert!(exists(garmin) && !exists(copy));
    // Known as the one that stays, and not as deleted, which the iPhone would do, too.
    let count = |table: &str| {
        conn()
            .query_row(&format!("SELECT COUNT(*) FROM {table}"), [], |r| {
                r.get::<_, i64>(0)
            })
            .unwrap()
    };
    assert_eq!((count("skipped_sources"), count("deleted_sources")), (1, 0));
    let origin = Origin::from_iphone("healthkit", "COPY");
    let start = 1_794_662_412;
    assert_eq!(
        sources::known_as(&conn(), &origin, start).unwrap(),
        Some(garmin)
    );

    // Once: a distance entered later stays.
    conn()
        .execute("UPDATE activities SET distance = 5 WHERE id = ?1", [alone])
        .unwrap();
    apply_data_fixes(&db, &imports, "en").unwrap();
    assert_eq!(distance(alone), 5.0);
}

#[test]
fn a_second_recording_by_the_iphone_is_left_out_and_stays_out() {
    let dir = tempfile::tempdir().unwrap();
    let db = Db::open_in_memory().unwrap();
    let mut conn = db.conn().unwrap();
    let own = sent_by_iphone(1200, 0.0, false);
    process("garmin_activity_2026-11-14_1", &own, 70.0)
        .map(|p| store(&mut conn, &p, None, "en").unwrap())
        .unwrap();
    let mut send = |id: &str, xml: &str, changed: i64| {
        let origin = Origin::from_iphone("healthkit", id);
        receive(&mut conn, &origin, xml, changed, dir.path(), "en")
            .unwrap()
            .0
    };
    let similar = Received::New(ImportOutcome::Similar { activity_id: 1 });
    // 7 % longer.
    let seven = sent_by_iphone(1290, 3870.0, false);
    assert_eq!(send("A", &seven, 1), similar);
    // Changed there later, it is still the same.
    assert_eq!(send("A", &seven, 2_000_000_000), similar);
    // A short part of it, or half an hour later, is an activity of its own.
    let part = sent_by_iphone(300, 900.0, false);
    let imported = |received| matches!(received, Received::New(ImportOutcome::Imported { .. }));
    assert!(imported(send("B", &part, 1)));
    let later = seven.replace("T13:", "T15:").replace("T12:", "T14:");
    assert_ne!(later, seven);
    assert!(imported(send("C", &later, 1)));
}
