//! Analyses of activities: training effect, effect score, fitness, heart-rate zones and trend,
//! and the data of the charts and maps, read from the archived TCX file.

pub mod cardio;
pub mod comparison;
pub mod daily;
pub mod effect_score;
pub mod epoc;
pub mod fitness;
pub mod health;
pub mod series;
pub mod training_effect;
pub mod zones;

use std::path::Path;

use rusqlite::{Connection, OptionalExtension};

use crate::{
    activity_type::ViewMode,
    error::{AppError, AppResult},
    importer::{self, archive, tcx, track::Track},
};

use chrono::{Local, NaiveDateTime, TimeZone};
use serde::Serialize;
use ts_rs::TS;

use self::{
    effect_score::{EffectScore, SegmentAverages},
    fitness::FitnessDay,
    training_effect::{HeartRateBasis, TrainingEffect},
    zones::ZoneTime,
};
use crate::db::{goals::today_in, users, value::opt_f64};

/// Days of history used by the fitness chart, the heart-rate trend and the VO2max.
pub const HISTORY_DAYS: i64 = 90;

/// View and start time of an activity.
pub fn activity_basics(conn: &Connection, id: i64) -> AppResult<(ViewMode, i64)> {
    conn.query_row(
        "SELECT activity_type, date FROM activities WHERE id = ?1",
        [id],
        |row| {
            let activity_type: Option<String> = row.get(0)?;
            let date: Option<i64> = row.get(1)?;
            Ok((
                ViewMode::from_activity_type(&activity_type.unwrap_or_default()),
                date.unwrap_or(0),
            ))
        },
    )
    .optional()?
    .ok_or_else(|| AppError::NotFound(format!("activity {id}")))
}

/// The activity's trackpoints with derived values, read from its archived TCX file.
pub fn load_track(conn: &Connection, id: i64, imports_dir: &Path) -> AppResult<Option<Track>> {
    let (view, _) = activity_basics(conn, id)?;
    let file_id: Option<String> = conn.query_row(
        "SELECT file_id FROM activities WHERE id = ?1",
        [id],
        |row| row.get(0),
    )?;
    let Some(file_id) = file_id else {
        return Ok(None);
    };
    let path = archive::archive_path(imports_dir, &file_id);
    if !path.exists() {
        return Ok(None);
    }
    let activity = tcx::parse(&archive::read(&path)?)?;
    let weight = importer::body_weight(conn)?;
    Ok((activity.points.len() >= 2).then(|| Track::of_file(&file_id, activity, view, weight)))
}

const DAY_SECONDS: i64 = 24 * 3600;

/// Parses `seg_time_start`/`seg_time_end` ("2025-05-06 11:18:34+00:00").
fn segment_time(text: &str) -> Option<i64> {
    segment_millis(text).map(|ms| ms.div_euclid(1000))
}

fn segment_millis(text: &str) -> Option<i64> {
    let trimmed = text.split('+').next()?.trim();
    NaiveDateTime::parse_from_str(trimmed, "%Y-%m-%d %H:%M:%S%.f")
        .ok()
        .map(|t| t.and_utc().timestamp_millis())
}

/// One row of the segments table.
#[derive(Debug, Clone, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct SegmentRow {
    #[ts(type = "number")]
    pub index: i64,
    /// km.
    pub distance: Option<f64>,
    /// Seconds.
    #[ts(type = "number | null")]
    pub duration: Option<i64>,
    /// min/km.
    pub pace: Option<f64>,
    /// Grade-adjusted pace, min/km; `None` for rides and splits stored before it was computed.
    pub gap: Option<f64>,
    /// m/s.
    pub speed: Option<f64>,
    pub heart_rate: Option<f64>,
    pub power: Option<f64>,
    /// Steps per minute of one foot, as stored.
    pub steps: Option<f64>,
    /// Metres.
    pub elevation_gain: Option<f64>,
    /// Unix milliseconds of the first and last sample, for correcting the split's samples.
    #[ts(type = "number | null")]
    pub start: Option<i64>,
    #[ts(type = "number | null")]
    pub end: Option<i64>,
}

pub fn segments(conn: &Connection, id: i64) -> AppResult<Vec<SegmentRow>> {
    let mut stmt = conn.prepare(
        "SELECT segment_id, seg_distance, seg_time_start, seg_time_end, seg_avg_pace,
            seg_avg_speed, seg_avg_heart_rate, seg_avg_power, seg_avg_steps, seg_elevation_gain,
            seg_avg_gap
         FROM activity_details WHERE activity_id = ?1 ORDER BY segment_id",
    )?;
    let rows = stmt.query_map([id.to_string()], |row| {
        let start: Option<String> = row.get("seg_time_start")?;
        let end: Option<String> = row.get("seg_time_end")?;
        let duration = match (
            start.as_deref().and_then(segment_time),
            end.as_deref().and_then(segment_time),
        ) {
            (Some(s), Some(e)) => Some(e - s),
            _ => None,
        };
        Ok(SegmentRow {
            index: row.get("segment_id")?,
            distance: opt_f64(row, "seg_distance")?,
            duration,
            pace: opt_f64(row, "seg_avg_pace")?,
            gap: opt_f64(row, "seg_avg_gap")?,
            speed: opt_f64(row, "seg_avg_speed")?,
            heart_rate: opt_f64(row, "seg_avg_heart_rate")?,
            power: opt_f64(row, "seg_avg_power")?,
            steps: opt_f64(row, "seg_avg_steps")?,
            elevation_gain: opt_f64(row, "seg_elevation_gain")?,
            start: start.as_deref().and_then(segment_millis),
            end: end.as_deref().and_then(segment_millis),
        })
    })?;
    Ok(rows.collect::<Result<_, _>>()?)
}

/// Heart-rate zone times; `None` while the user's zone method has no zones.
pub fn heart_rate_zones(
    conn: &Connection,
    id: i64,
    imports_dir: &Path,
) -> AppResult<Option<Vec<ZoneTime>>> {
    let Some(bounds) = users::zones(conn)? else {
        return Ok(None);
    };
    if let Some(track) = load_track(conn, id, imports_dir)? {
        return Ok(Some(zones::from_track(&track, &bounds)));
    }
    let segments: Vec<(f64, f64)> = segments(conn, id)?
        .into_iter()
        .filter_map(|s| Some((s.heart_rate?, s.duration? as f64)))
        .collect();
    Ok(Some(zones::from_segments(&segments, &bounds)))
}

/// Training effect from the heart rate of the archived track or, without one, of the splits;
/// `None` without any heart rate. Computed on demand like the zones: only the detail window and
/// the AI summary ask for it, one activity at a time.
pub fn training_effect(
    conn: &Connection,
    id: i64,
    imports_dir: &Path,
) -> AppResult<Option<TrainingEffect>> {
    training_effect_in(conn, &Local, id, imports_dir)
}

fn training_effect_in<Tz: TimeZone>(
    conn: &Connection,
    tz: &Tz,
    id: i64,
    imports_dir: &Path,
) -> AppResult<Option<TrainingEffect>> {
    let (_, date) = activity_basics(conn, id)?;
    let user = users::get(conn)?;
    let basis = HeartRateBasis::on(conn, user.as_ref(), today_in(tz, date))?;
    let vo2max = cardio::current(conn, tz, user.as_ref(), date)?;
    let track = load_track(conn, id, imports_dir)?;
    let splits: Vec<(f64, f64)> = segments(conn, id)?
        .into_iter()
        .filter_map(|s| Some((s.heart_rate?, s.duration? as f64)))
        .collect();
    let points = track.as_ref().map(|track| track.points.as_slice());
    let (samples, from_splits) = training_effect::samples(points, &splits);
    Ok(training_effect::evaluate(
        &samples,
        &basis,
        vo2max,
        from_splits,
    ))
}

fn averages_from_row(row: &rusqlite::Row) -> rusqlite::Result<Option<SegmentAverages>> {
    Ok(
        match (
            opt_f64(row, "hr")?,
            opt_f64(row, "power")?,
            opt_f64(row, "speed")?,
            opt_f64(row, "pace")?,
        ) {
            (Some(heart_rate), Some(power), Some(speed), Some(pace)) => Some(SegmentAverages {
                heart_rate,
                power,
                speed,
                pace,
            }),
            _ => None,
        },
    )
}

/// The 1–12 effect score, as the user corrected it or else calculated.
pub fn effect_score(conn: &Connection, id: i64) -> AppResult<EffectScore> {
    let calculated = calculated_score(conn, id)?;
    let corrected = conn.query_row(
        "SELECT effect_score FROM activities WHERE id = ?1",
        [id],
        |row| row.get(0),
    )?;
    Ok(EffectScore::of(calculated, corrected))
}

/// The activity's split averages against the splits of the same sport in
/// the 90 days before it.
fn calculated_score(conn: &Connection, id: i64) -> AppResult<u8> {
    let (view, date) = activity_basics(conn, id)?;
    let current = conn.query_row(
        "SELECT AVG(seg_avg_heart_rate) AS hr, AVG(seg_avg_power) AS power,
            AVG(seg_avg_speed) AS speed, AVG(seg_avg_pace) AS pace
         FROM activity_details WHERE activity_id = ?1",
        [id.to_string()],
        averages_from_row,
    )?;
    // Only activities where every average is non-zero get a score.
    let Some(current) = current.filter(|c| {
        [c.heart_rate, c.power, c.speed, c.pace]
            .iter()
            .all(|v| *v != 0.0)
    }) else {
        return Ok(1);
    };

    let types = view.allowed_types();
    let placeholders = vec!["?"; types.len()].join(", ");
    // Like the activity itself, earlier segments only count with the values the load uses: a
    // segment recorded without heart rate has load 0 and would pull the baseline down.
    let power = if view == ViewMode::Cycling {
        " AND seg_avg_power > 0"
    } else {
        ""
    };
    let sql = format!(
        "SELECT seg_avg_heart_rate AS hr, seg_avg_power AS power, seg_avg_speed AS speed,
            seg_avg_pace AS pace
         FROM activity_details JOIN activities ON activity_details.activity_id = activities.id
         WHERE activities.id != ? AND activities.activity_type IN ({placeholders})
           AND activities.date BETWEEN ? AND ?
           AND seg_avg_heart_rate > 0 AND seg_avg_pace > 0 AND seg_avg_speed > 0{power}"
    );
    let mut values: Vec<rusqlite::types::Value> = vec![id.into()];
    values.extend(types.iter().map(|t| (*t).to_string().into()));
    values.push((date - HISTORY_DAYS * DAY_SECONDS).into());
    values.push(date.into());
    let history: Vec<SegmentAverages> = conn
        .prepare(&sql)?
        .query_map(rusqlite::params_from_iter(values), averages_from_row)?
        .filter_map(|r| r.transpose())
        .collect::<Result<_, _>>()?;
    let baseline = effect_score::baseline(view, &history);
    Ok(effect_score::score(view, &current, baseline))
}

/// Fitness, fatigue and form for the 90 days up to the activity.
pub fn fitness_trend(conn: &Connection, imports_dir: &Path, id: i64) -> AppResult<Vec<FitnessDay>> {
    let (_, date) = activity_basics(conn, id)?;
    let curve = fitness_until(conn, imports_dir, date)?;
    Ok(in_period(curve, date - HISTORY_DAYS * DAY_SECONDS))
}

/// Fitness, fatigue and form for every day up to that of `to` (Unix time), by the clock of this
/// computer. The curve always starts at the first activity with heart rate: started shortly before a
/// window it would not have settled, and the same day would show different values for different
/// windows.
pub fn fitness_until(conn: &Connection, imports_dir: &Path, to: i64) -> AppResult<Vec<FitnessDay>> {
    fitness_in(conn, &Local, imports_dir, to)
}

fn fitness_in<Tz: TimeZone>(
    conn: &Connection,
    tz: &Tz,
    imports_dir: &Path,
    to: i64,
) -> AppResult<Vec<FitnessDay>> {
    let loads = epoc::daily_loads(conn, tz, imports_dir, to)?;
    Ok(fitness::fitness_curve(&loads, today_in(tz, to)))
}

/// The days of a fitness curve from that of `from` (Unix time) on.
pub fn in_period(curve: Vec<FitnessDay>, from: i64) -> Vec<FitnessDay> {
    let first = today_in(&Local, from).to_string();
    curve.into_iter().filter(|d| d.day >= first).collect()
}

#[derive(Debug, Clone, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct HeartRatePoint {
    /// Unix timestamp of the activity.
    #[ts(type = "number")]
    pub date: i64,
    pub avg_heart_rate: f64,
    /// Rolling mean over the last 30 activities.
    pub trend: f64,
}

#[derive(Debug, Clone, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct HeartRateTrend {
    pub points: Vec<HeartRatePoint>,
    /// Zone 1, 3 and 5 bounds drawn as reference lines (min, ideal, max).
    #[ts(type = "[number, number, number] | null")]
    pub references: Option<[i64; 3]>,
}

/// Average heart rate of the same activity type over the 90 days up to the activity.
pub fn heart_rate_trend(conn: &Connection, id: i64) -> AppResult<HeartRateTrend> {
    let (view, date) = activity_basics(conn, id)?;
    let Some(table) = view.table() else {
        return Ok(HeartRateTrend {
            points: Vec::new(),
            references: None,
        });
    };
    let mut stmt = conn.prepare(&format!(
        "SELECT {table}.avg_heart_rate AS hr, activities.date AS date FROM {table}
         JOIN activities ON activities.id = {table}.activity_id
         WHERE activities.date BETWEEN ?1 AND ?2 AND {table}.avg_heart_rate > 0
         ORDER BY activities.date"
    ))?;
    let raw: Vec<(i64, f64)> = stmt
        .query_map([date - HISTORY_DAYS * DAY_SECONDS, date], |row| {
            Ok((row.get("date")?, opt_f64(row, "hr")?.unwrap_or(0.0)))
        })?
        .collect::<Result<_, _>>()?;
    let window = (HISTORY_DAYS / 3) as usize;
    let points = raw
        .iter()
        .enumerate()
        .map(|(i, (date, hr))| {
            let from = (i + 1).saturating_sub(window);
            let slice = &raw[from..=i];
            HeartRatePoint {
                date: *date,
                avg_heart_rate: *hr,
                trend: slice.iter().map(|(_, h)| h).sum::<f64>() / slice.len() as f64,
            }
        })
        .collect();
    let references = users::zones(conn)?.map(|z| [z.upper[0], z.upper[2], z.upper[4]]);
    Ok(HeartRateTrend { points, references })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::db::{Db, activities::tests::insert_activity};

    #[test]
    fn reads_segments_with_durations() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        insert_activity(&conn, 1, "Running", 1_746_530_314, 2.0, "Run");
        conn.execute(
            "INSERT INTO activity_details (activity_id, segment_id, seg_distance, seg_time_start,
                seg_time_end, seg_avg_pace, seg_avg_heart_rate, seg_avg_power, seg_avg_speed)
             VALUES ('1', 0, 1.0, '2025-05-06 11:18:34+00:00', '2025-05-06 11:25:06+00:00',
                6.5, 150, 160, 2.5)",
            [],
        )
        .unwrap();
        let rows = segments(&conn, 1).unwrap();
        assert_eq!(rows[0].duration, Some(392));
        // Only segments of this activity; no zones until the user saved some.
        assert!(
            heart_rate_zones(&conn, 1, Path::new("/nonexistent"))
                .unwrap()
                .is_none()
        );
        // Without a profile and a track: the default heart rates and the split averages.
        let effect = training_effect(&conn, 1, Path::new("/nonexistent"))
            .unwrap()
            .unwrap();
        assert!(effect.from_splits);
        assert_eq!(
            effect.max_heart_rate_source,
            users::HeartRangeSource::Fallback
        );
        assert!(effect.aerobic > 0.0 && effect.aerobic < 2.0, "{effect:?}");
        assert_eq!(effect.anaerobic, 0.0);
        assert_eq!(effect.vo2max, None);

        // The entered maximum and the last resting heart rate up to that day count, not the minimum:
        // closer to the maximum is harder.
        conn.execute(
            "INSERT INTO users (name, hr_min, hr_max, vo2max) VALUES ('Me', 70, 160, 40)",
            [],
        )
        .unwrap();
        conn.execute(
            "INSERT INTO daily_values (day, read_at, resting_heart_rate)
             VALUES ('2025-05-01', 1, 50), ('2025-05-07', 1, 44)",
            [],
        )
        .unwrap();
        let profile = training_effect(&conn, 1, Path::new("/nonexistent"))
            .unwrap()
            .unwrap();
        assert_eq!(
            (profile.resting_heart_rate, profile.max_heart_rate),
            (50, 160)
        );
        assert_eq!(
            profile.resting_heart_rate_source,
            users::RestingHeartRateSource::AppleHealth
        );
        assert_eq!(profile.vo2max_source, Some(cardio::Vo2maxSource::Profile));
        assert!(profile.peak_epoc > effect.peak_epoc);
        assert_eq!(heart_rate_trend(&conn, 1).unwrap().points.len(), 1);
        assert_eq!(
            fitness_trend(&conn, Path::new("/nonexistent"), 1)
                .unwrap()
                .len(),
            1
        );
    }

    #[test]
    fn the_training_effect_takes_the_age_from_the_birthday_only() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        // May 2025.
        insert_activity(&conn, 1, "Running", 1_746_530_314, 2.0, "Run");
        conn.execute(
            "INSERT INTO activity_details (activity_id, segment_id, seg_distance, seg_time_start,
                seg_time_end, seg_avg_pace, seg_avg_heart_rate)
             VALUES ('1', 0, 1.0, '2025-05-06 11:18:34+00:00', '2025-05-06 11:25:06+00:00',
                6.5, 150)",
            [],
        )
        .unwrap();
        conn.execute("INSERT INTO users (age, gender) VALUES (60, 'male')", [])
            .unwrap();
        let effect = || {
            let effect = training_effect(&conn, 1, Path::new("/nonexistent"));
            let effect = effect.unwrap().unwrap();
            (effect.max_heart_rate, effect.max_heart_rate_source)
        };
        assert_eq!(effect().1, users::HeartRangeSource::Fallback);
        conn.execute(
            "UPDATE users SET birthday = '1985-05-06', gender = 'male'",
            [],
        )
        .unwrap();
        assert_eq!(effect(), (180, users::HeartRangeSource::AgeAndSex));
    }

    /// An activity of 30 minutes at `heart_rate`, without a track.
    fn half_an_hour(conn: &Connection, id: i64, start: i64, heart_rate: i64) {
        insert_activity(conn, id, "Running", start, 5.0, "");
        let time = |at: i64| {
            let time = chrono::DateTime::from_timestamp(at, 0).unwrap();
            time.format("%Y-%m-%d %H:%M:%S+00:00").to_string()
        };
        conn.execute(
            "INSERT INTO activity_details (activity_id, segment_id, seg_time_start, seg_time_end,
                seg_avg_heart_rate) VALUES (?1, 0, ?2, ?3, ?4)",
            rusqlite::params![id.to_string(), time(start), time(start + 1800), heart_rate],
        )
        .unwrap();
    }

    #[test]
    fn an_activity_without_heart_rate_is_a_rest_day() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        let trend = |id| fitness_trend(&conn, Path::new("/nonexistent"), id).unwrap();
        // Noon in UTC, the same day nearly everywhere.
        let day = 1_746_532_800;
        half_an_hour(&conn, 1, day - 2 * DAY_SECONDS, 150);
        half_an_hour(&conn, 3, day, 0);
        let fitness = trend(3);
        assert_eq!(fitness.len(), 3);
        assert!(fitness[0].fitness > 0.0);
        assert!(fitness[2].fitness < fitness[0].fitness);
        assert!(fitness[2].fatigue < fitness[0].fatigue);

        half_an_hour(&conn, 2, day - DAY_SECONDS, 0);
        assert_eq!(trend(3), fitness);
        // The curve up to an earlier activity doesn't know the later ones.
        half_an_hour(&conn, 4, day + DAY_SECONDS, 170);
        assert_eq!(trend(3), fitness);
        assert!(trend(4).last().unwrap().fitness > fitness[2].fitness);
    }

    #[test]
    fn the_training_effect_takes_what_was_measured_up_to_the_local_day() {
        use crate::db::{daily_values::tests::store, garmin_vo2max};
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        // 22:30 on 6 May 2025 in UTC.
        half_an_hour(&conn, 1, 1_746_570_600, 150);
        garmin_vo2max::note(&conn, 1, Some(50.0)).unwrap();
        let days = serde_json::json!([
            { "day": "2025-05-05", "restingHeartRate": 53, "vo2max": 40 },
            { "day": "2025-05-06", "restingHeartRate": 50, "vo2max": 44 },
            { "day": "2025-05-07", "restingHeartRate": 44, "vo2max": 46 }
        ]);
        store(&mut conn, 0, days).unwrap();
        // The VO2max is the mean with that of Garmin, which is of the day of the activity.
        for (hours, resting, vo2max) in [(-23, 53, 45.0), (0, 50, 47.0), (2, 44, 48.0)] {
            let tz = chrono::FixedOffset::east_opt(hours * 3600).unwrap();
            let nowhere = Path::new("/nonexistent");
            let effect = training_effect_in(&conn, &tz, 1, nowhere).unwrap().unwrap();
            assert_eq!(effect.resting_heart_rate, resting);
            assert_eq!(effect.vo2max, Some(vo2max));
            // The curve goes by the same heart rates.
            let loads = epoc::daily_loads(&conn, &tz, nowhere, i64::MAX / 2).unwrap();
            let load = loads.values().sum::<f64>();
            assert!((load - effect.peak_epoc).abs() <= 0.05, "{load}");
        }
    }

    /// Near midnight it is another day in UTC, unless this computer has that time zone.
    #[test]
    fn the_days_are_those_of_this_computer() {
        use crate::db::daily_values::tests::store;
        let nowhere = Path::new("/nonexistent");
        for hour in 0..24 {
            let db = Db::open_in_memory().unwrap();
            let mut conn = db.conn().unwrap();
            // From half past midnight on 6 May 2025 in UTC on.
            let at = 1_746_491_400 + hour * 3_600;
            half_an_hour(&conn, 1, at, 150);
            half_an_hour(&conn, 2, at - 100 * DAY_SECONDS, 150);
            let measured = |(day, resting): (&str, i64)| serde_json::json!({ "day": day, "restingHeartRate": resting, "vo2max": resting });
            let days = [("2025-05-05", 45), ("2025-05-06", 46), ("2025-05-07", 47)];
            store(&mut conn, 0, serde_json::json!(days.map(measured))).unwrap();

            let today = today_in(&Local, at);
            let (day, resting) = *days
                .iter()
                .find(|(day, _)| *day == today.to_string())
                .unwrap();
            // It is the 40th birthday.
            let birthday = day.replace("2025", "1985");
            conn.execute("INSERT INTO users (birthday) VALUES (?1)", [birthday])
                .unwrap();
            let trend = fitness_trend(&conn, nowhere, 1).unwrap();
            assert_eq!(trend.last().unwrap().day, day);
            let first = today_in(&Local, at - HISTORY_DAYS * DAY_SECONDS);
            assert_eq!(trend[0].day, first.to_string());
            let effect = training_effect(&conn, 1, nowhere).unwrap().unwrap();
            assert_eq!(effect.resting_heart_rate, resting);
            let cardio = health::report(&conn, nowhere, at, at).unwrap().cardio;
            assert_eq!(cardio.vo2max, Some(resting as f64));
            assert_eq!(cardio.age, Some(40));
        }
    }

    #[test]
    fn the_trend_is_a_part_of_the_whole_curve() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        let day = 1_746_532_800;
        half_an_hour(&conn, 1, day - 200 * DAY_SECONDS, 150);
        half_an_hour(&conn, 2, day, 150);
        let nowhere = Path::new("/nonexistent");
        let whole = fitness_until(&conn, nowhere, day).unwrap();
        assert_eq!(whole.len(), 201);
        assert_eq!(fitness_trend(&conn, nowhere, 2).unwrap(), whole[110..]);
    }

    /// `mobile/test/shared_examples_test.dart` checks the same for the iPhone app.
    #[test]
    fn the_shared_examples_give_the_same_curve_as_on_the_iphone() {
        use crate::db::daily_values::tests::{Berlin, store};
        use serde_json::{Value, json};

        let examples = include_str!("../../tests/fixtures/fitness/curve.expected.json");
        let examples: Value = serde_json::from_str(examples).unwrap();
        assert_eq!(examples["timeZone"], "Europe/Berlin");
        let near = |found: f64, expected: &Value, what: &str| {
            let expected = expected.as_f64().unwrap();
            assert!((found - expected).abs() < 1e-6, "{what}: {found}");
        };
        for example in examples["cases"].as_array().unwrap() {
            let name = example["name"].as_str().unwrap();
            let db = Db::open_in_memory().unwrap();
            let mut conn = db.conn().unwrap();
            let maximum = example["maximum"].as_i64();
            conn.execute("INSERT INTO users (hr_max) VALUES (?1)", [maximum])
                .unwrap();
            let resting = example["resting"].as_object().unwrap().iter();
            let days: Vec<_> = resting
                .map(|(day, bpm)| json!({ "day": day, "restingHeartRate": bpm }))
                .collect();
            store(&mut conn, 0, json!(days)).unwrap();
            let time = |text: &Value| {
                let time = chrono::DateTime::parse_from_rfc3339(text.as_str().unwrap());
                time.unwrap().timestamp()
            };
            for (id, activity) in (1..).zip(example["activities"].as_array().unwrap()) {
                let kind = match activity["sport"].as_str().unwrap() {
                    "running" => "Running",
                    "biking" => "Cycling",
                    "walking" => "Walking",
                    other => other,
                };
                let mut at = time(&activity["start"]);
                insert_activity(&conn, id, kind, at, 5.0, "");
                for (index, split) in activity["splits"].as_array().unwrap().iter().enumerate() {
                    let end = at + split[1].as_i64().unwrap();
                    conn.execute(
                        "INSERT INTO activity_details (activity_id, segment_id, seg_time_start,
                            seg_time_end, seg_avg_heart_rate)
                         VALUES (?1, ?2, datetime(?3, 'unixepoch'), datetime(?4, 'unixepoch'), ?5)",
                        rusqlite::params![id.to_string(), index as i64, at, end, split[0].as_i64()],
                    )
                    .unwrap();
                    at = end;
                }
            }
            let (nowhere, until) = (Path::new("/nonexistent"), time(&example["until"]));
            let loads = epoc::daily_loads(&conn, &Berlin, nowhere, until).unwrap();
            let expected = example["loads"].as_object().unwrap();
            let days: Vec<_> = loads.keys().map(ToString::to_string).collect();
            assert_eq!(days, expected.keys().cloned().collect::<Vec<_>>(), "{name}");
            for (load, expected) in loads.values().zip(expected.values()) {
                near(*load, expected, name);
            }
            let curve = fitness_in(&conn, &Berlin, nowhere, until).unwrap();
            let expected = example["curve"].as_array().unwrap();
            assert_eq!(curve.len(), expected.len(), "{name}");
            for (day, expected) in curve.iter().zip(expected) {
                assert_eq!(json!(day.day), expected[0], "{name}");
                near(day.fitness, &expected[1], name);
                near(day.fatigue, &expected[2], name);
            }
        }
    }

    #[test]
    fn effect_score_leaves_out_history_without_heart_rate() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        let day = 1_746_530_314;
        let segment = |id: i64, hr: i64| {
            conn.execute(
                "INSERT INTO activity_details (activity_id, segment_id, seg_distance,
                    seg_avg_pace, seg_avg_heart_rate, seg_avg_power, seg_avg_speed)
                 VALUES (?1, 0, 1.0, 6.0, ?2, 160, 2.8)",
                rusqlite::params![id.to_string(), hr],
            )
            .unwrap();
        };
        insert_activity(&conn, 1, "Running", day - 2 * DAY_SECONDS, 1.0, "With HR");
        segment(1, 125);
        insert_activity(&conn, 3, "Running", day, 1.0, "Today");
        segment(3, 125);
        let with_history = effect_score(&conn, 3).unwrap();
        assert_eq!(with_history.score, 7);

        // An earlier run recorded without heart rate doesn't change it.
        insert_activity(&conn, 2, "Running", day - DAY_SECONDS, 1.0, "Without HR");
        segment(2, 0);
        assert_eq!(effect_score(&conn, 3).unwrap(), with_history);
    }

    #[test]
    fn a_corrected_effect_score_wins_until_it_is_cleared() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        // Without splits it is calculated as 1.
        insert_activity(&conn, 1, "Running", 1_746_530_314, 1.0, "Run");
        let correct = |score: Option<u8>| {
            conn.execute("UPDATE activities SET effect_score = ?1", [score])
                .unwrap();
            effect_score(&conn, 1).unwrap()
        };
        let calculated = effect_score(&conn, 1).unwrap();
        assert_eq!((calculated.score, calculated.edited), (1, false));
        for score in [9, 1] {
            let corrected = correct(Some(score));
            assert_eq!(
                (corrected.score, corrected.edited, corrected.calculated),
                (score, true, 1)
            );
            let rest = effect_score::recovery_hours(score);
            assert_eq!(corrected.recovery_hours, rest);
        }
        assert_eq!(correct(None), calculated);
    }
}
