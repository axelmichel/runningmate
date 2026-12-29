//! The load of the fitness curve: the peak EPOC of each activity (`training_effect.rs`), whatever its
//! sport. It is stored in `activity_epoc` with what it was calculated from, so that showing the
//! curve doesn't read the tracks again: only a changed archive, or another maximum or resting heart
//! rate, makes it calculate that of an activity anew.

use std::{
    collections::{BTreeMap, HashMap},
    path::{Path, PathBuf},
    thread,
    time::UNIX_EPOCH,
};

use chrono::{NaiveDate, TimeZone};
use rusqlite::{Connection, params};

use super::{
    segment_time,
    training_effect::{self, HeartRateBasis},
};
use crate::{
    db::{
        goals::today_in,
        users,
        value::{opt_f64, opt_i64},
    },
    error::AppResult,
    importer::{archive, tcx},
};

/// What a stored peak was calculated from.
#[derive(Debug, Clone, Copy, PartialEq)]
struct Origin {
    /// When the archive was last written, in nanoseconds since 1970.
    archived: i64,
    rest: i64,
    max: i64,
}

struct Activity {
    id: i64,
    day: NaiveDate,
    /// Its archive, if there is one.
    path: Option<PathBuf>,
    basis: HeartRateBasis,
    origin: Option<Origin>,
    stored: Option<(Origin, Option<f64>)>,
}

/// `(average heart rate, seconds)` of the splits of each activity.
type Splits = HashMap<i64, Vec<(f64, f64)>>;

/// The sum of the peak EPOCs (ml/kg) of the activities up to `to` (Unix seconds) on each day in `tz`.
/// Those without heart rate add none.
pub fn daily_loads<Tz: TimeZone>(
    conn: &Connection,
    tz: &Tz,
    imports_dir: &Path,
    to: i64,
) -> AppResult<BTreeMap<NaiveDate, f64>> {
    let activities = activities(conn, tz, imports_dir, to)?;
    let (known, missing): (Vec<_>, Vec<_>) = activities
        .into_iter()
        .partition(|a| a.origin.is_some() && a.stored.map(|(origin, _)| origin) == a.origin);
    let mut loads = BTreeMap::new();
    let mut add = |day: NaiveDate, peak: Option<f64>| {
        if let Some(peak) = peak {
            *loads.entry(day).or_default() += peak;
        }
    };
    for activity in &known {
        add(activity.day, activity.stored.and_then(|(_, peak)| peak));
    }
    if !missing.is_empty() {
        let peaks = calculate(&missing, &splits(conn)?);
        store(conn, &missing, &peaks)?;
        for (activity, peak) in missing.iter().zip(&peaks) {
            add(activity.day, peak.value);
        }
    }
    Ok(loads)
}

fn activities<Tz: TimeZone>(
    conn: &Connection,
    tz: &Tz,
    imports_dir: &Path,
    to: i64,
) -> AppResult<Vec<Activity>> {
    let user = users::get(conn)?;
    let mut bases: HashMap<NaiveDate, HeartRateBasis> = HashMap::new();
    let mut stmt = conn.prepare(
        "SELECT id, date, file_id, archived, resting, maximum, peak
         FROM activities LEFT JOIN activity_epoc ON activity_id = id
         WHERE date <= ?1 ORDER BY date, id",
    )?;
    let mut rows = stmt.query([to])?;
    let mut activities = Vec::new();
    while let Some(row) = rows.next()? {
        // Earlier versions left some with a fraction of a second, see `db::value`.
        let Some(date) = opt_i64(row, "date")? else {
            continue;
        };
        let day = today_in(tz, date);
        let basis = match bases.get(&day) {
            Some(basis) => *basis,
            None => *bases
                .entry(day)
                .or_insert(HeartRateBasis::on(conn, user.as_ref(), day)?),
        };
        let path = row
            .get::<_, Option<String>>("file_id")?
            .map(|file_id| archive::archive_path(imports_dir, &file_id));
        let archived = path.as_deref().and_then(written_at);
        let stored = match row.get::<_, Option<i64>>("archived")? {
            Some(archived) => {
                let origin = Origin {
                    archived,
                    rest: row.get("resting")?,
                    max: row.get("maximum")?,
                };
                Some((origin, row.get("peak")?))
            }
            None => None,
        };
        activities.push(Activity {
            id: row.get("id")?,
            day,
            path: path.filter(|_| archived.is_some()),
            basis,
            origin: archived.map(|archived| Origin {
                archived,
                rest: basis.rest,
                max: basis.max,
            }),
            stored,
        });
    }
    Ok(activities)
}

/// `None` without a file.
fn written_at(path: &Path) -> Option<i64> {
    let written = path.metadata().ok()?.modified().ok()?;
    let since = written.duration_since(UNIX_EPOCH).ok()?;
    i64::try_from(since.as_nanos()).ok()
}

/// In one go: `activity_details` has no index for a single activity.
fn splits(conn: &Connection) -> AppResult<Splits> {
    let mut stmt = conn.prepare(
        "SELECT CAST(activity_id AS INTEGER) AS id, seg_avg_heart_rate, seg_time_start, seg_time_end
         FROM activity_details ORDER BY id, segment_id",
    )?;
    let mut rows = stmt.query([])?;
    let mut splits = Splits::new();
    while let Some(row) = rows.next()? {
        let time = |column: &str| -> rusqlite::Result<Option<i64>> {
            let text: Option<String> = row.get(column)?;
            Ok(text.as_deref().and_then(segment_time))
        };
        if let (Some(heart_rate), Some(start), Some(end)) = (
            opt_f64(row, "seg_avg_heart_rate")?,
            time("seg_time_start")?,
            time("seg_time_end")?,
        ) {
            let split = (heart_rate, (end - start) as f64);
            splits.entry(row.get("id")?).or_default().push(split);
        }
    }
    Ok(splits)
}

struct Peak {
    /// `None` without any heart rate.
    value: Option<f64>,
    /// Not if the archive couldn't be read: that is tried again.
    is_final: bool,
}

/// In the order of `activities`; their archives are read in parallel.
fn calculate(activities: &[Activity], splits: &Splits) -> Vec<Peak> {
    let threads = thread::available_parallelism().map_or(4, |n| n.get());
    let chunk = activities.len().div_ceil(threads).max(1);
    thread::scope(|scope| {
        let workers: Vec<_> = activities
            .chunks(chunk)
            .map(|part| scope.spawn(|| part.iter().map(|a| peak(a, splits)).collect::<Vec<_>>()))
            .collect();
        workers
            .into_iter()
            .flat_map(|worker| worker.join().expect("calculating the EPOC doesn't panic"))
            .collect()
    })
}

fn peak(activity: &Activity, splits: &Splits) -> Peak {
    let read = activity
        .path
        .as_deref()
        .map(|path| archive::read(path).and_then(|xml| tcx::parse(&xml)))
        .transpose();
    let (track, is_final) = match read {
        Ok(track) => (track, true),
        Err(e) => {
            eprintln!(
                "reading activity {} for the fitness failed: {e}",
                activity.id
            );
            (None, false)
        }
    };
    let points = track.as_ref().map(|track| track.points.as_slice());
    let splits = splits.get(&activity.id).map_or(&[][..], Vec::as_slice);
    let (samples, _) = training_effect::samples(points, splits);
    Peak {
        value: training_effect::accumulate(&samples, &activity.basis).map(|a| a.peak_epoc),
        is_final,
    }
}

/// Stores those with an archive. The others have only their splits, which are quickly added up.
fn store(conn: &Connection, activities: &[Activity], peaks: &[Peak]) -> AppResult<()> {
    let write = || -> AppResult<()> {
        let mut insert = conn.prepare(
            "INSERT OR REPLACE INTO activity_epoc (activity_id, archived, resting, maximum, peak)
             VALUES (?1, ?2, ?3, ?4, ?5)",
        )?;
        for (activity, peak) in activities.iter().zip(peaks) {
            if let Some(origin) = activity.origin.filter(|_| peak.is_final) {
                insert.execute(params![
                    activity.id,
                    origin.archived,
                    origin.rest,
                    origin.max,
                    peak.value
                ])?;
            }
        }
        Ok(())
    };
    // One transaction for all is much faster, but the caller can already have one.
    if !conn.is_autocommit() {
        return write();
    }
    let tx = conn.unchecked_transaction()?;
    write()?;
    Ok(tx.commit()?)
}

#[cfg(test)]
mod tests {
    use std::{
        cell::Cell,
        sync::{Arc, atomic::AtomicUsize, atomic::Ordering},
    };

    use chrono::Utc;
    use serde_json::json;

    use super::*;
    use crate::{
        analysis::training_effect as effect_of,
        db::{Db, activities, changes, daily_values},
        importer::{self, ImportOutcome},
    };

    /// The made-up run of the fixtures, imported.
    struct Imported {
        db: Db,
        dir: tempfile::TempDir,
        id: i64,
    }

    impl Imported {
        fn new() -> Self {
            let source =
                Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures/synthetic_run.tcx");
            let dir = tempfile::tempdir().unwrap();
            let db = Db::open_in_memory().unwrap();
            let imported =
                importer::import_file(&mut db.conn().unwrap(), &source, dir.path(), "en").unwrap();
            let ImportOutcome::Imported { activity_id: id } = imported.0 else {
                panic!("expected an import, got {:?}", imported.0);
            };
            Self { db, dir, id }
        }

        fn load(&self) -> f64 {
            let conn = self.db.conn().unwrap();
            let loads = daily_loads(&conn, &Utc, self.dir.path(), i64::MAX / 2).unwrap();
            loads.values().sum()
        }

        /// The peak EPOC the training effect shows, with one decimal.
        fn shown(&self) -> f64 {
            let conn = self.db.conn().unwrap();
            let effect = effect_of(&conn, self.id, self.dir.path()).unwrap();
            effect.unwrap().peak_epoc
        }

        fn execute(&self, sql: &str) {
            assert_eq!(
                self.db.conn().unwrap().execute(sql, []).unwrap(),
                1,
                "{sql}"
            );
        }

        fn stored(&self) -> i64 {
            let count = "SELECT COUNT(*) FROM activity_epoc";
            let conn = self.db.conn().unwrap();
            conn.query_row(count, [], |row| row.get(0)).unwrap()
        }

        fn archive(&self) -> PathBuf {
            archive::archive_path(self.dir.path(), "synthetic_run")
        }
    }

    #[test]
    fn a_stored_peak_is_taken_until_something_it_comes_from_changes() {
        let run = Imported::new();
        let last = Cell::new(0.0);
        // The stored one is made recognisable each time.
        let is_stored = || {
            run.execute("UPDATE activity_epoc SET peak = 1000");
            assert_eq!(run.load(), 1000.0);
        };
        let is_new = |what: &str| {
            let load = run.load();
            assert!((load - run.shown()).abs() <= 0.05, "{what}: {load}");
            assert_ne!(load, last.replace(load), "{what}");
        };
        is_new("imported");
        is_stored();
        run.execute("INSERT INTO users (hr_max) VALUES (195)");
        is_new("another maximum");
        is_stored();
        let days = json!([{ "day": "2000-01-01", "restingHeartRate": 45 }]);
        daily_values::tests::store(&mut run.db.conn().unwrap(), 0, days).unwrap();
        is_new("another resting heart rate");
        is_stored();
        run.execute("UPDATE users SET name = 'x'");
        assert_eq!(run.load(), 1000.0);

        let xml = archive::read(&run.archive()).unwrap();
        let mut track = tcx::parse(&xml).unwrap();
        for point in &mut track.samples {
            point.heart_rate = point.heart_rate.map(|bpm| bpm - 10.0);
        }
        archive::write(run.dir.path(), "synthetic_run", &tcx::write(&track)).unwrap();
        is_new("a corrected track");
        is_stored();
    }

    #[test]
    fn a_track_without_heart_rate_is_not_read_again_either() {
        let run = Imported::new();
        let mut track = tcx::parse(&archive::read(&run.archive()).unwrap()).unwrap();
        for point in &mut track.samples {
            point.heart_rate = None;
        }
        archive::write(run.dir.path(), "synthetic_run", &tcx::write(&track)).unwrap();
        let conn = run.db.conn().unwrap();
        conn.execute("UPDATE activity_details SET seg_avg_heart_rate = 0", [])
            .unwrap();
        drop(conn);
        assert_eq!(run.load(), 0.0);
        assert_eq!(run.stored(), 1);
    }

    #[test]
    fn dates_of_other_types_keep_no_activity_from_being_counted() {
        let run = Imported::new();
        let load = run.load();
        run.execute("UPDATE activities SET date = date + 0.25");
        assert_eq!(run.load(), load);
        run.execute("UPDATE activities SET date = 'yesterday'");
        assert_eq!(run.load(), 0.0);
    }

    #[test]
    fn an_unreadable_archive_counts_by_its_splits_until_it_can_be_read() {
        let run = Imported::new();
        let from_track = run.load();
        let whole = std::fs::read(run.archive()).unwrap();
        run.execute("DELETE FROM activity_epoc WHERE 1");
        std::fs::write(run.archive(), "broken").unwrap();
        let from_splits = run.load();
        assert!(from_splits > 0.0 && from_splits != from_track);
        assert_eq!(run.stored(), 0);
        std::fs::write(run.archive(), whole).unwrap();
        assert_eq!(run.load(), from_track);

        std::fs::remove_file(run.archive()).unwrap();
        assert_eq!(run.load(), from_splits);
    }

    #[test]
    fn reading_the_loads_reports_no_change() {
        let run = Imported::new();
        let reports = Arc::new(AtomicUsize::new(0));
        let counted = reports.clone();
        let count = move || {
            counted.fetch_add(1, Ordering::SeqCst);
        };
        changes::watch(&mut run.db.conn().unwrap(), count).unwrap();
        run.load();
        assert_eq!(run.stored(), 1);
        assert_eq!(reports.load(Ordering::SeqCst), 0);
    }

    #[test]
    fn works_within_a_transaction_and_goes_with_the_activity() {
        let run = Imported::new();
        let mut conn = run.db.conn().unwrap();
        let tx = conn.transaction().unwrap();
        let loads = daily_loads(&tx, &Utc, run.dir.path(), i64::MAX / 2).unwrap();
        assert_eq!(loads.len(), 1);
        tx.commit().unwrap();
        drop(conn);
        assert_eq!(run.stored(), 1);
        activities::delete(&mut run.db.conn().unwrap(), run.id).unwrap();
        assert_eq!(run.stored(), 0);
    }

    /// Whatever shows the fitness takes it from the tracks, not only from the splits.
    #[test]
    fn every_reader_of_the_curve_reads_the_archives() {
        use crate::{
            analysis::{comparison, fitness_trend, health},
            db::training,
        };
        let run = Imported::new();
        let conn = run.db.conn().unwrap();
        let (dir, id, now) = (run.dir.path(), run.id, 1_793_534_400);
        let plan = json!({
            "name": "10k", "target": "race", "distance": 10.0, "targetTime": null,
            "start": "2026-11-02", "weeks": 8, "days": [1, 3, 6], "longDay": 6
        });
        let plan = serde_json::from_value(plan).unwrap();
        let read = |what: &str| {
            let forgotten = conn.execute("DELETE FROM activity_epoc", []).unwrap();
            assert_eq!(forgotten, 1, "{what}");
        };
        fitness_trend(&conn, dir, id).unwrap();
        read("the trend");
        health::report(&conn, dir, 0, now).unwrap();
        read("the Fitness page");
        comparison::comparison(&conn, id, dir, 4).unwrap();
        read("the summary");
        training::current_baseline(&conn, dir, now).unwrap();
        read("the training");
        training::preview(&conn, dir, &plan, now).unwrap();
        read("the preview of a plan");
        let plan = training::create(&conn, dir, &plan, false, now).unwrap();
        read("a new plan");
        training::adapt(&conn, dir, plan.id, now).unwrap();
        read("an adapted plan");
    }
}
