//! The "Fitness" page: fitness and heart rate over a chosen period, across all activity
//! types (the detail window shows the same for the 90 days up to one activity).

use std::path::Path;

use rusqlite::Connection;
use serde::Serialize;
use ts_rs::TS;

use chrono::{Local, Utc};

use super::{
    cardio::{self, CardioRating, Vo2maxSource},
    fitness::FitnessDay,
    fitness_until, in_period, segment_time, zones,
    zones::ZoneTime,
};
use crate::{
    activity_type::ViewMode,
    db::{goals::today_in, users, value::opt_f64},
    error::AppResult,
};

/// Activities in the rolling heart-rate mean, as in the detail window's trend.
const TREND_WINDOW: usize = 30;

#[derive(Debug, Clone, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct HealthHeartPoint {
    #[ts(type = "number")]
    pub activity_id: i64,
    /// Unix timestamp of the activity.
    #[ts(type = "number")]
    pub date: i64,
    pub view_mode: ViewMode,
    pub avg_heart_rate: f64,
    /// Rolling mean over the last 30 activities of any type.
    pub trend: f64,
}

#[derive(Debug, Clone, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct HealthReport {
    pub fitness: Vec<FitnessDay>,
    /// The highest fitness ever reached up to the end of the period, so the period's values
    /// can be read as a share of the personal best (the load numbers mean nothing on their own).
    pub fitness_peak: Option<FitnessDay>,
    pub heart_rate: Vec<HealthHeartPoint>,
    /// Zone 1, 3 and 5 bounds drawn as reference lines (min, ideal, max).
    #[ts(type = "[number, number, number] | null")]
    pub references: Option<[i64; 3]>,
    /// Time in heart-rate zones from the per-km segments; `None` while the user's zone method has no zones.
    pub zones: Option<Vec<ZoneTime>>,
    /// Activities in the period (with or without heart rate).
    #[ts(type = "number")]
    pub activities: i64,
    pub cardio: CardioFitness,
}

#[derive(Debug, Clone, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct CardioFitness {
    /// ml/kg/min at the end of the period, see [`cardio::current`]; the period can be shorter than the
    /// days that count for it.
    pub vo2max: Option<f64>,
    pub source: Option<Vo2maxSource>,
    /// Age at the end of the period.
    #[ts(type = "number | null")]
    pub age: Option<i64>,
    /// Comparison with the same age group and sex; needs a VO2max, age and sex.
    pub rating: Option<CardioRating>,
}

fn heart_rate_points(conn: &Connection, from: i64, to: i64) -> AppResult<Vec<HealthHeartPoint>> {
    let union = [ViewMode::Running, ViewMode::Walking, ViewMode::Cycling]
        .iter()
        .filter_map(|view| {
            let table = view.table()?;
            Some(format!(
                "SELECT activities.id AS id, activities.date AS date, '{view:?}' AS view,
                    {table}.avg_heart_rate AS hr
                 FROM {table} JOIN activities ON activities.id = {table}.activity_id
                 WHERE activities.date BETWEEN ?1 AND ?2 AND {table}.avg_heart_rate > 0"
            ))
        })
        .collect::<Vec<_>>()
        .join(" UNION ALL ");
    let mut stmt = conn.prepare(&format!("{union} ORDER BY date"))?;
    let raw: Vec<(i64, i64, ViewMode, f64)> = stmt
        .query_map([from, to], |row| {
            let view: String = row.get("view")?;
            Ok((
                row.get("id")?,
                row.get("date")?,
                match view.as_str() {
                    "Running" => ViewMode::Running,
                    "Walking" => ViewMode::Walking,
                    _ => ViewMode::Cycling,
                },
                opt_f64(row, "hr")?.unwrap_or(0.0),
            ))
        })?
        .collect::<Result<_, _>>()?;
    Ok(raw
        .iter()
        .enumerate()
        .map(|(i, (activity_id, date, view_mode, hr))| {
            let slice = &raw[(i + 1).saturating_sub(TREND_WINDOW)..=i];
            HealthHeartPoint {
                activity_id: *activity_id,
                date: *date,
                view_mode: *view_mode,
                avg_heart_rate: *hr,
                trend: slice.iter().map(|(.., h)| h).sum::<f64>() / slice.len() as f64,
            }
        })
        .collect())
}

/// `(average heart rate, seconds)` of every segment in the period.
fn segment_heart_rates(conn: &Connection, from: i64, to: i64) -> AppResult<Vec<(f64, f64)>> {
    let mut stmt = conn.prepare(
        "SELECT seg_avg_heart_rate, seg_time_start, seg_time_end
         FROM activity_details JOIN activities ON activity_details.activity_id = activities.id
         WHERE activities.date BETWEEN ?1 AND ?2 AND seg_avg_heart_rate > 0",
    )?;
    let rows = stmt.query_map([from, to], |row| {
        let hr = opt_f64(row, "seg_avg_heart_rate")?;
        let start: Option<String> = row.get("seg_time_start")?;
        let end: Option<String> = row.get("seg_time_end")?;
        Ok(
            match (
                hr,
                start.as_deref().and_then(segment_time),
                end.as_deref().and_then(segment_time),
            ) {
                (Some(hr), Some(s), Some(e)) => Some((hr, (e - s) as f64)),
                _ => None,
            },
        )
    })?;
    Ok(rows
        .filter_map(|r| r.transpose())
        .collect::<Result<_, _>>()?)
}

/// The VDOT of each of the period's runs of at least [`cardio::MIN_RUN_KM`].
pub(crate) fn run_vo2max(conn: &Connection, from: i64, to: i64) -> AppResult<Vec<f64>> {
    let mut stmt = conn.prepare(
        "SELECT activities.distance AS km, activities.duration AS seconds, runs.pause AS pause
         FROM runs JOIN activities ON activities.id = runs.activity_id
         WHERE activities.date BETWEEN ?1 AND ?2 AND activities.distance >= ?3",
    )?;
    let rows = stmt.query_map(rusqlite::params![from, to, cardio::MIN_RUN_KM], |row| {
        let km = opt_f64(row, "km")?.unwrap_or(0.0);
        let seconds = opt_f64(row, "seconds")?.unwrap_or(0.0);
        let pause: Option<String> = row.get("pause")?;
        let moving = seconds - cardio::pause_seconds(pause.as_deref().unwrap_or_default());
        Ok(cardio::vdot(km * 1000.0, moving))
    })?;
    Ok(rows
        .filter_map(|r| r.transpose())
        .collect::<Result<_, _>>()?)
}

fn cardio_fitness(
    conn: &Connection,
    user: Option<&users::User>,
    to: i64,
) -> AppResult<CardioFitness> {
    let vo2max = cardio::current(conn, &Local, user, to)?;
    let age = user.and_then(|user| user.age_on(today_in(&Local, to)));
    let rating = match (vo2max, age, user.and_then(|u| u.gender)) {
        (Some(vo2max), Some(age), Some(gender)) => Some(cardio::rating(vo2max.value, age, gender)),
        _ => None,
    };
    Ok(CardioFitness {
        vo2max: vo2max.map(|v| v.value),
        source: vo2max.map(|v| v.source),
        age,
        rating,
    })
}

pub fn report(
    conn: &Connection,
    imports_dir: &Path,
    from: i64,
    to: i64,
) -> AppResult<HealthReport> {
    let user = users::get(conn)?;
    // A period can end after today, but nobody knows yet whether those days are rest days.
    let curve = fitness_until(conn, imports_dir, to.min(Utc::now().timestamp()))?;
    // `users::get` resolves the zones for the user's method, as `users::zones` does.
    let bounds = user.as_ref().and_then(|u| u.zones);
    let zones = match bounds {
        Some(bounds) => Some(zones::from_segments(
            &segment_heart_rates(conn, from, to)?,
            &bounds,
        )),
        None => None,
    };
    let activities = conn.query_row(
        "SELECT COUNT(*) FROM activities WHERE date BETWEEN ?1 AND ?2",
        [from, to],
        |row| row.get(0),
    )?;
    Ok(HealthReport {
        fitness_peak: curve
            .iter()
            .max_by(|a, b| a.fitness.total_cmp(&b.fitness))
            .cloned(),
        fitness: in_period(curve, from),
        heart_rate: heart_rate_points(conn, from, to)?,
        references: bounds.map(|z| [z.upper[0], z.upper[2], z.upper[4]]),
        zones,
        activities,
        cardio: cardio_fitness(conn, user.as_ref(), to)?,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::db::{Db, activities::tests::insert_activity};

    #[test]
    fn collects_heart_rate_across_types_in_the_period() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        insert_activity(&conn, 1, "Running", 1_000, 5.0, "Run");
        insert_activity(&conn, 2, "Cycling", 2_000, 20.0, "Ride");
        insert_activity(&conn, 3, "Running", 9_000, 5.0, "Later run");
        conn.execute_batch(
            "UPDATE runs SET avg_heart_rate = 150 WHERE activity_id = 1;
             UPDATE activities SET duration = 1500 WHERE id = 1;
             UPDATE cycling SET avg_heart_rate = 130 WHERE activity_id = 2;",
        )
        .unwrap();

        let report = report(&conn, Path::new("/nonexistent"), 0, 5_000).unwrap();
        assert_eq!(report.activities, 2);
        let points: Vec<_> = report
            .heart_rate
            .iter()
            .map(|p| (p.activity_id, p.view_mode, p.avg_heart_rate, p.trend))
            .collect();
        assert_eq!(
            points,
            [
                (1, ViewMode::Running, 150.0, 150.0),
                (2, ViewMode::Cycling, 130.0, 140.0),
            ]
        );
        assert_eq!(report.zones, None);
        // No segments, so no training load.
        assert_eq!(report.fitness_peak, None);
        // The run has no splits, and there is no profile.
        assert_eq!(report.cardio.vo2max, None);
    }

    #[test]
    fn the_curve_ends_today_and_has_the_best_day_ever() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        let now = Utc::now().timestamp();
        for (id, days_ago) in [(1, 60), (2, 59)] {
            let start = now - days_ago * 86_400;
            insert_activity(&conn, id, "Swimming", start, 2.0, "");
            conn.execute(
                "INSERT INTO activity_details (activity_id, segment_id, seg_time_start,
                    seg_time_end, seg_avg_heart_rate)
                 VALUES (?1, 0, datetime(?2, 'unixepoch'), datetime(?2 + 1800, 'unixepoch'), 150)",
                [id, start],
            )
            .unwrap();
        }
        let (month, nowhere) = (30 * 86_400, Path::new("/nonexistent"));
        let report = report(&conn, nowhere, now - month, now + month).unwrap();
        let day = |time| today_in(&Local, time).to_string();
        assert_eq!(report.fitness[0].day, day(now - month));
        assert_eq!(report.fitness.last().unwrap().day, day(now));
        let peak = report.fitness_peak.unwrap();
        assert_eq!(peak.day, day(now - 59 * 86_400));
        assert!(report.fitness.iter().all(|d| d.fitness < peak.fitness));
    }

    #[test]
    fn rates_with_the_age_from_the_birthday_only() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        conn.execute(
            "INSERT INTO users (age, gender, vo2max) VALUES (60, 'male', 45)",
            [],
        )
        .unwrap();
        // May 2025.
        let cardio = || {
            report(&conn, Path::new("/nonexistent"), 0, 1_746_530_314)
                .unwrap()
                .cardio
        };
        assert_eq!((cardio().age, cardio().rating.is_some()), (None, false));
        conn.execute("UPDATE users SET birthday = '1985-05-06'", [])
            .unwrap();
        assert_eq!((cardio().age, cardio().rating.is_some()), (Some(40), true));
    }

    #[test]
    fn easy_runs_are_rated_by_their_heart_rate_and_measured_values_come_first() {
        use crate::{
            analysis::cardio::CardioLevel,
            db::{daily_values, garmin_vo2max},
        };
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        // May 2025.
        let to = 1_746_530_314;
        conn.execute(
            "INSERT INTO users (birthday, gender, hr_max, vo2max)
             VALUES ('1985-05-06', 'male', 185, 30)",
            [],
        )
        .unwrap();
        // Three runs of 5 km at 6:30 per km and 140 bpm, before the period that is shown.
        for id in 1..=3 {
            insert_activity(&conn, id, "Running", to - (30 + id) * 86_400, 5.0, "Run");
            for split in 0..5 {
                conn.execute(
                    "INSERT INTO activity_details (activity_id, segment_id, seg_distance,
                        seg_avg_pace, seg_avg_speed, seg_avg_heart_rate, seg_time_start,
                        seg_time_end)
                     VALUES (?1, ?2, 1.0, 6.5, 1000 / 390.0, 140, '2025-04-05 08:00:00+00:00',
                        '2025-04-05 08:06:30+00:00')",
                    [id.to_string(), split.to_string()],
                )
                .unwrap();
            }
        }
        conn.execute("UPDATE activities SET duration = 1950", [])
            .unwrap();
        let nowhere = Path::new("/nonexistent");
        let cardio = |conn: &Connection| {
            let report = report(conn, nowhere, to - 7 * 86_400, to);
            report.unwrap().cardio
        };
        let estimated = cardio(&conn);
        assert_eq!(estimated.source, Some(Vo2maxSource::HeartRate));
        assert!(
            (estimated.vo2max.unwrap() - 53.45).abs() < 0.1,
            "{estimated:?}"
        );
        assert_eq!(estimated.rating.unwrap().level, CardioLevel::Superior);
        // The pace alone would call it poor.
        let by_pace = cardio::estimate(run_vo2max(&conn, 0, to).unwrap()).unwrap();
        assert_eq!(
            cardio::rating(by_pace, 40, users::Gender::Male).level,
            CardioLevel::Poor
        );
        let of_effect = |conn: &Connection| {
            let effect = crate::analysis::training_effect(conn, 1, nowhere);
            effect.unwrap().unwrap().vo2max_source
        };
        assert_eq!(of_effect(&conn), Some(Vo2maxSource::HeartRate));

        let days = serde_json::json!([{ "day": "2025-03-01", "vo2max": 44 }]);
        daily_values::tests::store(&mut conn, to, days).unwrap();
        garmin_vo2max::note(&conn, 3, Some(48.0)).unwrap();
        let measured = cardio(&conn);
        assert_eq!(measured.vo2max, Some(46.0));
        assert_eq!(measured.source, Some(Vo2maxSource::Measured));
        assert_eq!(measured.rating.unwrap().level, CardioLevel::Good);
        assert_eq!(of_effect(&conn), Some(Vo2maxSource::Measured));
    }
}
