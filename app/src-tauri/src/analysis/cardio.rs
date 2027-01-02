//! Cardio fitness: the VO2max (ADR-0020), rated against people of the same age and sex, as Garmin and
//! Apple do it.
//!
//! What Apple Health and Garmin measured comes first, then an estimate from the heart rate of the
//! runs, then the value of the profile ([`current`]). The iPhone app has the same rules in
//! `health/fitness.dart`; `tests/fixtures/cardio/vo2max.expected.json` checks both.
//!
//! The training plans go by another number, the VDOT of Jack Daniels and Jimmy Gilbert: the oxygen
//! cost of the pace, divided by the share of VO2max that can be held for that long. Their paces are
//! made for it. Training runs aren't all-out efforts, so the 90th percentile of the period's runs is
//! taken: it reflects the harder runs without trusting a single outlier, e.g. one with a wrongly
//! recorded pause.

use std::{collections::BTreeMap, ops::RangeInclusive};

use chrono::{NaiveDate, TimeDelta, TimeZone};
use rusqlite::{Connection, params};
use serde::Serialize;
use ts_rs::TS;

use super::{DAY_SECONDS, HISTORY_DAYS, daily::DailyKind, training_effect::HeartRateBasis};
use crate::{
    db::{
        daily_values, garmin_vo2max,
        goals::today_in,
        users::{Gender, User},
        value::opt_f64,
    },
    error::AppResult,
};

/// Runs shorter than this say little about endurance.
pub const MIN_RUN_KM: f64 = 3.0;
/// Fewer runs than this give no VDOT.
pub const MIN_RUNS: usize = 3;
/// Results outside this range are recording errors rather than fitness.
const PLAUSIBLE: RangeInclusive<f64> = 15.0..=85.0;

/// Shares of the heart-rate reserve at which the heart rate says how much oxygen is used: below it
/// follows other things as well, close to the maximum the oxygen no longer keeps up.
const STEADY_INTENSITY: RangeInclusive<f64> = 0.5..=0.95;

/// Where a VO2max comes from.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub enum Vo2maxSource {
    /// Only Apple Health has a recent one.
    AppleHealth,
    /// Only Garmin has a recent one.
    Garmin,
    /// The mean of Apple Health and Garmin.
    Measured,
    /// Estimated from the heart rate of the runs.
    HeartRate,
    /// Entered in the user settings.
    Profile,
}

/// ml/kg/min.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Vo2max {
    pub value: f64,
    pub source: Vo2maxSource,
}

/// The latest values of Apple Health and Garmin up to `day` in `tz`, none older than
/// [`HISTORY_DAYS`]: their mean, or the one there is.
pub fn measured<Tz: TimeZone>(
    conn: &Connection,
    tz: &Tz,
    day: NaiveDate,
) -> AppResult<Option<Vo2max>> {
    let first = day - TimeDelta::days(HISTORY_DAYS);
    let apple = daily_values::latest_since(conn, DailyKind::Vo2max, first, day)?
        .filter(|value| *value > 0.0);
    let garmin = garmin_vo2max::latest(conn, tz, first, day)?;
    let (value, source) = match (apple, garmin) {
        (Some(apple), Some(garmin)) => ((apple + garmin) / 2.0, Vo2maxSource::Measured),
        (Some(apple), None) => (apple, Vo2maxSource::AppleHealth),
        (None, Some(garmin)) => (garmin, Vo2maxSource::Garmin),
        (None, None) => return Ok(None),
    };
    Ok(Some(Vo2max { value, source }))
}

/// A split of a run.
#[derive(Debug, Clone, Copy)]
struct Split {
    kilometres: f64,
    /// m/s.
    speed: f64,
    heart_rate: f64,
}

/// The mean of the two in the middle for an even number of values.
fn median(mut values: Vec<f64>) -> Option<f64> {
    values.sort_by(f64::total_cmp);
    let middle = values.len() / 2;
    let upper = *values.get(middle)?;
    Some(if values.len() % 2 == 1 {
        upper
    } else {
        (values[middle - 1] + upper) / 2.0
    })
}

/// The VO2max one run tells, from its whole kilometres after the first, the warm-up: the oxygen the
/// speed takes on the flat (ACSM, 3.5 + 0.2 · m/min), over the share of the heart-rate reserve.
/// `None` if no kilometre was run at a [`STEADY_INTENSITY`].
fn of_run(splits: &[Split], basis: &HeartRateBasis) -> Option<f64> {
    median(
        splits
            .iter()
            .skip(1)
            .filter(|split| split.kilometres >= 1.0 && split.speed > 0.0 && split.heart_rate > 0.0)
            .filter_map(|split| {
                let intensity = basis.intensity(split.heart_rate);
                STEADY_INTENSITY
                    .contains(&intensity)
                    .then_some((3.5 + 0.2 * split.speed * 60.0) / intensity)
            })
            .collect(),
    )
}

/// The median of what the runs of the [`HISTORY_DAYS`] up to `at` (Unix seconds) tell.
fn from_heart_rate(conn: &Connection, at: i64, basis: &HeartRateBasis) -> AppResult<Option<f64>> {
    let mut stmt = conn.prepare(
        "SELECT activities.id AS id, seg_distance, seg_avg_speed, seg_avg_heart_rate
         FROM runs JOIN activities ON activities.id = runs.activity_id
         JOIN activity_details ON activity_details.activity_id = activities.id
         WHERE activities.date BETWEEN ?1 AND ?2 AND CAST(activities.distance AS REAL) >= ?3
         ORDER BY activities.id, segment_id",
    )?;
    let from = at - HISTORY_DAYS * DAY_SECONDS;
    let mut rows = stmt.query(params![from, at, MIN_RUN_KM])?;
    let mut runs: BTreeMap<i64, Vec<Split>> = BTreeMap::new();
    while let Some(row) = rows.next()? {
        runs.entry(row.get("id")?).or_default().push(Split {
            kilometres: opt_f64(row, "seg_distance")?.unwrap_or(0.0),
            speed: opt_f64(row, "seg_avg_speed")?.unwrap_or(0.0),
            heart_rate: opt_f64(row, "seg_avg_heart_rate")?.unwrap_or(0.0),
        });
    }
    Ok(median(
        runs.values()
            .filter_map(|splits| of_run(splits, basis))
            .collect(),
    ))
}

/// The VO2max in effect at `at` (Unix seconds), on its day in `tz`: measured, else
/// estimated from the heart rate of the runs, else that of the profile.
pub fn current<Tz: TimeZone>(
    conn: &Connection,
    tz: &Tz,
    user: Option<&User>,
    at: i64,
) -> AppResult<Option<Vo2max>> {
    let day = today_in(tz, at);
    if let Some(measured) = measured(conn, tz, day)? {
        return Ok(Some(measured));
    }
    let basis = HeartRateBasis::on(conn, user, day)?;
    if let Some(value) = from_heart_rate(conn, at, &basis)? {
        return Ok(Some(Vo2max {
            value,
            source: Vo2maxSource::HeartRate,
        }));
    }
    Ok(user
        .and_then(|user| user.vo2max)
        .filter(|value| *value > 0.0)
        .map(|value| Vo2max {
            value,
            source: Vo2maxSource::Profile,
        }))
}

/// VDOT (ml/kg/min) for covering `metres` in `seconds` at full effort.
pub fn vdot(metres: f64, seconds: f64) -> Option<f64> {
    if metres <= 0.0 || seconds <= 0.0 {
        return None;
    }
    let minutes = seconds / 60.0;
    let speed = metres / minutes;
    let cost = -4.60 + 0.182_258 * speed + 0.000_104 * speed * speed;
    let share = 0.8
        + 0.189_439_3 * (-0.012_778 * minutes).exp()
        + 0.298_955_8 * (-0.193_260_5 * minutes).exp();
    Some(cost / share).filter(|v| PLAUSIBLE.contains(v))
}

/// The 90th percentile of the VDOT of each run; `None` with fewer than [`MIN_RUNS`].
pub fn estimate(mut values: Vec<f64>) -> Option<f64> {
    if values.len() < MIN_RUNS {
        return None;
    }
    values.sort_by(f64::total_cmp);
    let index = ((values.len() - 1) as f64 * 0.9).round() as usize;
    Some(values[index])
}

/// Garmin's five levels, from the Cooper Institute percentiles (0–40, 40, 60, 80, 95).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub enum CardioLevel {
    Poor,
    Fair,
    Good,
    Excellent,
    Superior,
}

/// Lower bounds of Fair, Good, Excellent and Superior for ages 20–29 … 70–79.
/// Reprinted in Garmin's manuals with permission from The Cooper Institute.
const MALE: [[f64; 4]; 6] = [
    [41.7, 45.4, 51.1, 55.4],
    [40.5, 44.0, 48.3, 54.0],
    [38.5, 42.4, 46.4, 52.5],
    [35.6, 39.2, 43.4, 48.9],
    [32.3, 35.5, 39.5, 45.7],
    [29.4, 32.3, 36.7, 42.1],
];
const FEMALE: [[f64; 4]; 6] = [
    [36.1, 39.5, 43.9, 49.6],
    [34.4, 37.8, 42.4, 47.4],
    [33.0, 36.3, 39.7, 45.3],
    [30.1, 33.0, 36.7, 41.1],
    [27.5, 30.0, 33.0, 37.8],
    [25.9, 28.1, 30.9, 36.7],
];

#[derive(Debug, Clone, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct CardioRating {
    pub level: CardioLevel,
    /// The compared age group, e.g. 50 for 50–59. Ages outside 20–79 use the nearest group.
    #[ts(type = "number")]
    pub age_group: i64,
    pub gender: Gender,
    /// Lower bounds of Fair, Good, Excellent and Superior for this group.
    pub bounds: [f64; 4],
}

pub fn rating(vo2max: f64, age: i64, gender: Gender) -> CardioRating {
    let group = ((age.clamp(20, 79) - 20) / 10) as usize;
    let bounds = match gender {
        Gender::Male => MALE[group],
        Gender::Female => FEMALE[group],
    };
    let level = match bounds.iter().filter(|bound| vo2max >= **bound).count() {
        0 => CardioLevel::Poor,
        1 => CardioLevel::Fair,
        2 => CardioLevel::Good,
        3 => CardioLevel::Excellent,
        _ => CardioLevel::Superior,
    };
    CardioRating {
        level,
        age_group: 20 + group as i64 * 10,
        gender,
        bounds,
    }
}

/// Seconds of a pause stored as "HH:MM:SS" or "MM:SS"; 0 when empty or unreadable.
pub fn pause_seconds(text: &str) -> f64 {
    text.trim()
        .split(':')
        .try_fold(0.0, |total, part| {
            part.parse::<f64>().map(|n| total * 60.0 + n)
        })
        .unwrap_or(0.0)
}

#[cfg(test)]
mod tests {
    use chrono::DateTime;
    use serde_json::{Value, json};

    use super::*;
    use crate::db::{Db, activities::tests::insert_activity, users};

    const DAY: i64 = 86_400;

    /// `mobile/test/shared_examples_test.dart` checks the same for the iPhone app.
    #[test]
    fn the_shared_examples_give_the_same_vo2max_as_on_the_iphone() {
        let examples = include_str!("../../tests/fixtures/cardio/vo2max.expected.json");
        let examples: Value = serde_json::from_str(examples).unwrap();
        let at = examples["at"].as_i64().unwrap();
        for example in examples["cases"].as_array().unwrap() {
            let given = &example["given"];
            let db = Db::open_in_memory().unwrap();
            let mut conn = db.conn().unwrap();
            let days_ago = |value: &Value| at - value["daysAgo"].as_i64().unwrap() * DAY;
            let day = |time| DateTime::from_timestamp(time, 0).unwrap().date_naive();
            let mut days: BTreeMap<String, Value> = BTreeMap::new();
            for value in given["appleHealth"].as_array().unwrap() {
                let day = day(days_ago(value)).to_string();
                days.insert(day.clone(), json!({ "day": day, "vo2max": value["value"] }));
            }
            if !given["resting"].is_null() {
                let first = day(at - 200 * DAY).to_string();
                let value = json!({ "day": first, "restingHeartRate": given["resting"] });
                days.insert(first, value);
            }
            let days: Vec<Value> = days.into_values().collect();
            daily_values::tests::store(&mut conn, at, json!(days)).unwrap();
            conn.execute(
                "INSERT INTO users (hr_max) VALUES (?1)",
                [given["maximum"].as_i64()],
            )
            .unwrap();
            for (id, run) in (1..).zip(given["runs"].as_array().unwrap()) {
                let km = run["km"].as_f64().unwrap();
                insert_activity(&conn, id, "Running", days_ago(run), km, "");
                for (index, split) in run["splits"].as_array().unwrap().iter().enumerate() {
                    conn.execute(
                        "INSERT INTO activity_details (activity_id, segment_id, seg_distance,
                            seg_avg_speed, seg_avg_heart_rate) VALUES (?1, ?2, ?3, ?4, ?5)",
                        params![
                            id.to_string(),
                            index as i64,
                            split[0].as_f64(),
                            split[1].as_f64(),
                            split[2].as_i64()
                        ],
                    )
                    .unwrap();
                }
            }
            let user = users::get(&conn).unwrap();
            let found = current(&conn, &chrono::Utc, user.as_ref(), at).unwrap();
            let (name, expected) = (&example["name"], &example["expected"]);
            match found {
                None => assert!(expected.is_null(), "{name}: none"),
                Some(Vo2max { value, source }) => {
                    assert_eq!(json!(source), expected["source"], "{name}");
                    let wanted = expected["value"].as_f64().unwrap();
                    assert!((value - wanted).abs() < 1e-9, "{name}: {value}");
                }
            }
        }
    }

    #[test]
    fn measured_values_count_for_90_days_and_come_before_the_profile() {
        let at = 1_901_188_800;
        let run = |conn: &Connection, id, days_ago, vo2max| {
            insert_activity(conn, id, "Running", at - days_ago * DAY, 5.0, "");
            garmin_vo2max::note(conn, id, Some(vo2max)).unwrap();
        };
        let apple = |conn: &mut Connection, days_ago: i64, vo2max: f64| {
            let day = DateTime::from_timestamp(at - days_ago * DAY, 0).unwrap();
            let day = json!([{ "day": day.date_naive().to_string(), "vo2max": vo2max }]);
            daily_values::tests::store(conn, at, day).unwrap();
        };
        // Days ago of Apple Health's 46 and of Garmin's 49.
        for (apple_ago, garmin_ago, expected) in [
            (Some(2), Some(30), (47.5, Vo2maxSource::Measured)),
            (Some(90), Some(90), (47.5, Vo2maxSource::Measured)),
            (Some(2), Some(91), (46.0, Vo2maxSource::AppleHealth)),
            (Some(91), Some(30), (49.0, Vo2maxSource::Garmin)),
            (Some(2), None, (46.0, Vo2maxSource::AppleHealth)),
            (None, Some(2), (49.0, Vo2maxSource::Garmin)),
            (Some(91), Some(91), (40.0, Vo2maxSource::Profile)),
            (None, None, (40.0, Vo2maxSource::Profile)),
        ] {
            let db = Db::open_in_memory().unwrap();
            let mut conn = db.conn().unwrap();
            conn.execute("INSERT INTO users (vo2max) VALUES (40)", [])
                .unwrap();
            if let Some(days_ago) = apple_ago {
                apple(&mut conn, days_ago, 46.0);
            }
            if let Some(days_ago) = garmin_ago {
                run(&conn, 1, days_ago, 49.0);
                // Neither an earlier one nor one after that day.
                run(&conn, 2, days_ago + 1, 30.0);
                run(&conn, 3, -1, 60.0);
            }
            let user = users::get(&conn).unwrap();
            let found = current(&conn, &chrono::Utc, user.as_ref(), at)
                .unwrap()
                .unwrap();
            assert_eq!(
                (found.value, found.source),
                expected,
                "{apple_ago:?} {garmin_ago:?}"
            );
        }
    }

    #[test]
    fn vdot_matches_daniels_tables() {
        // Daniels' tables: VDOT 50 runs 5 km in 19:57, VDOT 40 runs 10 km in 50:03.
        assert!((vdot(5_000.0, 19.0 * 60.0 + 57.0).unwrap() - 50.0).abs() < 0.2);
        assert!((vdot(10_000.0, 50.0 * 60.0 + 3.0).unwrap() - 40.0).abs() < 0.2);
        assert_eq!(
            vdot(5_000.0, 600.0),
            None,
            "5 km in 10 minutes is a recording error"
        );
    }

    #[test]
    fn estimate_takes_the_90th_percentile() {
        assert_eq!(estimate(vec![30.0, 31.0]), None);
        let values = (0..11).map(|i| 30.0 + i as f64).collect();
        assert_eq!(estimate(values), Some(39.0));
    }

    #[test]
    fn rates_by_age_group_and_sex() {
        let man = rating(40.0, 58, Gender::Male);
        assert_eq!((man.level, man.age_group), (CardioLevel::Good, 50));
        assert_eq!(
            rating(40.0, 58, Gender::Female).level,
            CardioLevel::Excellent
        );
        assert_eq!(rating(60.0, 25, Gender::Male).level, CardioLevel::Superior);
        assert_eq!(rating(20.0, 85, Gender::Female).age_group, 70);
        assert_eq!(rating(20.0, 85, Gender::Female).level, CardioLevel::Poor);
    }

    #[test]
    fn reads_pauses() {
        assert_eq!(pause_seconds("00:21:22"), 1282.0);
        assert_eq!(pause_seconds("03:09"), 189.0);
        assert_eq!(pause_seconds(""), 0.0);
    }
}
