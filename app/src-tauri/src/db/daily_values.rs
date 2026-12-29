//! The daily values the iPhone sends (`iphone::server`, ADR-0016): steps, sleep, resting heart rate,
//! HRV, weight and VO2max of each day, as it shows them. Apple Health on the iPhone stays the source;
//! here they are only stored, read and deleted. They are health data: they stay in this database and
//! are never given to a service or to the AI.

use std::collections::BTreeMap;

use chrono::{Local, NaiveDate, TimeZone};
use rusqlite::{Connection, OptionalExtension, params};
use serde::{Deserialize, Serialize};
use ts_rs::TS;

use crate::{
    activity_type::ViewMode,
    analysis::daily::{
        self, Activity, DailyHistory, DailyKind, DailyValues, DayView, HoursOfDays, MonthView,
        TrendSpan, TrendView, WeekView,
    },
    error::{AppError, AppResult},
};

/// Days cross the network, and are stored, as "YYYY-MM-DD".
const DAY_FORMAT: &str = "%Y-%m-%d";

#[derive(Debug, Clone, PartialEq, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Sleep {
    /// Time asleep. Less than the periods, which go on while one is awake for a short time.
    milliseconds: i64,
    /// From when to when, Unix seconds: the night before the day, which can begin on the evening
    /// before, and naps.
    periods: Vec<(i64, i64)>,
}

/// A day of the iPhone. What Apple Health has nothing of, or doesn't let the app read, is missing.
#[derive(Debug, Clone, PartialEq, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Day {
    day: String,
    steps: Option<i64>,
    /// When each hour began, Unix seconds, and its steps: 23 or 25 of them when the clocks change.
    #[serde(default)]
    hours: Vec<(i64, i64)>,
    /// Like `hours`, those of them during activities. Missing if the iPhone can't tell, or its app
    /// is from before they were sent.
    training: Option<Vec<(i64, i64)>>,
    sleep: Option<Sleep>,
    /// bpm.
    resting_heart_rate: Option<f64>,
    /// ms (SDNN).
    hrv: Option<f64>,
    /// kg.
    weight: Option<f64>,
    vo2max: Option<f64>,
}

/// Some days, all as of `read_at`. A day without any value is among them, too: so it is known that
/// there is none.
#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Received {
    /// When the iPhone read them, Unix seconds.
    read_at: i64,
    days: Vec<Day>,
}

fn parse(day: &str) -> AppResult<NaiveDate> {
    NaiveDate::parse_from_str(day, DAY_FORMAT)
        .ok()
        // Not "2025-1-1", which would be another day in the table.
        .filter(|parsed| parsed.format(DAY_FORMAT).to_string() == day)
        .ok_or_else(|| AppError::Invalid(format!("day must be YYYY-MM-DD: {day}")))
}

fn check(day: &Day) -> AppResult<()> {
    parse(&day.day)?;
    let sleep = day.sleep.as_ref();
    let counts = [day.steps, sleep.map(|sleep| sleep.milliseconds)];
    let values = [day.resting_heart_rate, day.hrv, day.weight, day.vo2max];
    let is_possible = counts.into_iter().flatten().all(|count| count >= 0)
        && values.into_iter().flatten().all(|value| value >= 0.0)
        && day
            .hours
            .iter()
            .chain(day.training.iter().flatten())
            .all(|(_, steps)| *steps >= 0)
        && sleep.is_none_or(|sleep| sleep.periods.iter().all(|(from, to)| from <= to));
    if !is_possible {
        return Err(AppError::Invalid(format!("impossible values: {}", day.day)));
    }
    Ok(())
}

/// Stores the days in the place of what was there of them: all, or none if something can't be right.
pub fn receive(conn: &mut Connection, received: &Received) -> AppResult<()> {
    let tx = conn.transaction()?;
    for day in &received.days {
        check(day)?;
        let sleep = day.sleep.as_ref();
        let periods = sleep
            .map(|sleep| serde_json::to_string(&sleep.periods))
            .transpose()?;
        let training = day
            .training
            .as_ref()
            .map(serde_json::to_string)
            .transpose()?;
        tx.execute(
            "INSERT OR REPLACE INTO daily_values (day, read_at, steps, sleep_ms, sleep_periods,
                resting_heart_rate, hrv_ms, weight_kg, vo2max, training_steps)
             VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10)",
            params![
                day.day,
                received.read_at,
                day.steps,
                sleep.map(|sleep| sleep.milliseconds),
                periods,
                day.resting_heart_rate,
                day.hrv,
                day.weight,
                day.vo2max,
                training
            ],
        )?;
        tx.execute("DELETE FROM daily_steps WHERE day = ?1", [&day.day])?;
        for (start, steps) in &day.hours {
            tx.execute(
                "INSERT OR REPLACE INTO daily_steps (day, start, steps) VALUES (?1, ?2, ?3)",
                params![day.day, start, steps],
            )?;
        }
    }
    tx.commit()?;
    Ok(())
}

/// Deletes all of them.
pub fn delete(conn: &mut Connection) -> AppResult<()> {
    let tx = conn.transaction()?;
    tx.execute("DELETE FROM daily_steps", [])?;
    // SQLite doesn't report the rows of a DELETE without condition, and `db::changes` listens.
    tx.execute("DELETE FROM daily_values WHERE day IS NOT NULL", [])?;
    tx.commit()?;
    Ok(())
}

/// How much is stored.
#[derive(Debug, Clone, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct DailyValuesInfo {
    #[ts(type = "number")]
    pub days: i64,
    /// When the iPhone last read some of them, Unix seconds; `None` without any.
    #[ts(type = "number | null")]
    pub as_of: Option<i64>,
    /// The last day, "YYYY-MM-DD"; `None` without any. It was still running then.
    pub last: Option<String>,
    /// Whether any day has a value: one without is stored, too.
    pub has_values: bool,
}

pub fn info(conn: &Connection) -> AppResult<DailyValuesInfo> {
    let history = history(conn)?;
    Ok(DailyValuesInfo {
        days: history.as_ref().map_or(0, |known| known.count() as i64),
        as_of: history.as_ref().map(DailyHistory::read_at),
        last: history.as_ref().map(|known| known.last().to_string()),
        has_values: history.is_some_and(|known| known.has_values()),
    })
}

/// `None` as long as the iPhone sent nothing.
fn history(conn: &Connection) -> AppResult<Option<DailyHistory>> {
    let pairs = |json: Option<String>| -> AppResult<Option<Vec<(i64, i64)>>> {
        Ok(json.map(|json| serde_json::from_str(&json)).transpose()?)
    };
    let mut stmt = conn.prepare(
        "SELECT day, read_at, steps, sleep_ms, resting_heart_rate, hrv_ms, weight_kg, vo2max,
            sleep_periods, training_steps FROM daily_values",
    )?;
    let mut rows = stmt.query([])?;
    let mut days = BTreeMap::new();
    let mut read_at = i64::MIN;
    while let Some(row) = rows.next()? {
        read_at = read_at.max(row.get(1)?);
        let values = DailyValues {
            steps: row.get(2)?,
            sleep_ms: row.get(3)?,
            resting_heart_rate: row.get(4)?,
            hrv: row.get(5)?,
            weight: row.get(6)?,
            vo2max: row.get(7)?,
            asleep: pairs(row.get(8)?)?.unwrap_or_default(),
            training: pairs(row.get(9)?)?,
        };
        days.insert(parse(&row.get::<_, String>(0)?)?, values);
    }
    Ok(DailyHistory::new(days, read_at))
}

/// The value of `day`, or the last one before it, in the unit of [`DailyKind`].
pub fn latest(conn: &Connection, kind: DailyKind, day: NaiveDate) -> AppResult<Option<f64>> {
    latest_since(conn, kind, NaiveDate::MIN, day)
}

/// [`latest`], but none from before `first`.
pub fn latest_since(
    conn: &Connection,
    kind: DailyKind,
    first: NaiveDate,
    day: NaiveDate,
) -> AppResult<Option<f64>> {
    let value = match kind {
        DailyKind::Steps => "CAST(steps AS REAL)",
        DailyKind::Sleep => "sleep_ms / 60000.0",
        DailyKind::RestingHeartRate => "resting_heart_rate",
        DailyKind::Hrv => "hrv_ms",
        DailyKind::Weight => "weight_kg",
        DailyKind::Vo2max => "vo2max",
    };
    let sql = format!(
        "SELECT {value} FROM daily_values WHERE day BETWEEN ?1 AND ?2 AND {value} IS NOT NULL
         ORDER BY day DESC LIMIT 1"
    );
    Ok(conn
        .query_row(&sql, [first.to_string(), day.to_string()], |row| row.get(0))
        .optional()?)
}

/// Those that [`daily::day_view`] needs.
fn hours(conn: &Connection, day: NaiveDate) -> AppResult<HoursOfDays> {
    let (first, last) = daily::hours_for(day);
    let mut stmt =
        conn.prepare("SELECT day, start, steps FROM daily_steps WHERE day BETWEEN ?1 AND ?2")?;
    let mut rows = stmt.query([first.to_string(), last.to_string()])?;
    let mut hours = HoursOfDays::new();
    while let Some(row) = rows.next()? {
        let day = parse(&row.get::<_, String>(0)?)?;
        let hour = (row.get(1)?, row.get(2)?);
        hours.entry(day).or_default().push(hour);
    }
    Ok(hours)
}

/// All with a time.
fn activities(conn: &Connection) -> AppResult<Vec<Activity>> {
    let activities = conn
        .prepare(
            "SELECT activity_type, date, duration, distance FROM activities
             WHERE date IS NOT NULL ORDER BY date, id",
        )?
        .query_map([], |row| {
            let start: i64 = row.get(1)?;
            Ok(Activity {
                view: ViewMode::from_activity_type(
                    &row.get::<_, Option<String>>(0)?.unwrap_or_default(),
                ),
                start,
                end: start + row.get::<_, Option<i64>>(2)?.unwrap_or(0),
                kilometers: row.get::<_, Option<f64>>(3)?.unwrap_or(0.0),
            })
        })?
        .collect::<rusqlite::Result<_>>()?;
    Ok(activities)
}

// What the pages show, by the clock of this computer; `None` as long as nothing is stored.

pub fn day(conn: &Connection, day: &str) -> AppResult<Option<DayView>> {
    day_in(conn, &Local, day)
}

fn day_in<Tz: TimeZone>(conn: &Connection, tz: &Tz, day: &str) -> AppResult<Option<DayView>> {
    let day = parse(day)?;
    let Some(history) = history(conn)? else {
        return Ok(None);
    };
    let (hours, activities) = (hours(conn, day)?, activities(conn)?);
    Ok(Some(daily::day_view(
        tz,
        &history,
        &hours,
        &activities,
        day,
    )))
}

pub fn week(conn: &Connection, day: &str) -> AppResult<Option<WeekView>> {
    let day = parse(day)?;
    Ok(history(conn)?.map(|history| daily::week_view(&history, day)))
}

pub fn month(conn: &Connection, kind: DailyKind, day: &str) -> AppResult<Option<MonthView>> {
    let day = parse(day)?;
    Ok(history(conn)?.map(|history| daily::month_view(&history, kind, day)))
}

pub fn trend(conn: &Connection, kind: DailyKind, span: TrendSpan) -> AppResult<Option<TrendView>> {
    trend_in(conn, &Local, kind, span)
}

fn trend_in<Tz: TimeZone>(
    conn: &Connection,
    tz: &Tz,
    kind: DailyKind,
    span: TrendSpan,
) -> AppResult<Option<TrendView>> {
    let Some(history) = history(conn)? else {
        return Ok(None);
    };
    let activities = activities(conn)?;
    Ok(Some(daily::trend_view(
        tz,
        &history,
        &activities,
        kind,
        span,
    )))
}

/// The steps of the days that are known without a gap up to the newest one. Earlier ones can be left
/// from before a deletion or another pairing, or wait for the days between; they don't count.
#[derive(Debug, Clone, PartialEq)]
pub struct KnownSteps {
    /// From this day on all are known, also that there were none.
    pub first: NaiveDate,
    /// Up to then, Unix seconds.
    pub as_of: i64,
    /// The days that have any, oldest first.
    pub days: Vec<(NaiveDate, i64)>,
}

/// `None` as long as the iPhone sent nothing.
pub fn steps(conn: &Connection) -> AppResult<Option<KnownSteps>> {
    let rows: Vec<(String, i64, Option<i64>)> = conn
        .prepare("SELECT day, read_at, steps FROM daily_values ORDER BY day")?
        .query_map([], |row| Ok((row.get(0)?, row.get(1)?, row.get(2)?)))?
        .collect::<rusqlite::Result<_>>()?;
    let Some(as_of) = rows.iter().map(|row| row.1).max() else {
        return Ok(None);
    };
    let days = rows
        .iter()
        .map(|(day, _, steps)| Ok((parse(day)?, *steps)))
        .collect::<AppResult<Vec<_>>>()?;
    let gap = days
        .windows(2)
        .rposition(|pair| pair[0].0.succ_opt() != Some(pair[1].0));
    let known = &days[gap.map_or(0, |before| before + 1)..];
    Ok(Some(KnownSteps {
        first: known[0].0,
        as_of,
        days: known
            .iter()
            .filter_map(|(day, steps)| steps.map(|steps| (*day, steps)))
            .collect(),
    }))
}

#[cfg(test)]
pub(crate) mod tests {
    use chrono::{Datelike, FixedOffset, MappedLocalTime, NaiveDateTime, TimeDelta};
    use serde_json::{Map, Value, json};

    use super::*;
    use crate::db::{Db, activities::tests::insert_activity};

    /// Stores days as the iPhone sends them.
    pub(crate) fn store(conn: &mut Connection, read_at: i64, days: Value) -> AppResult<()> {
        let received = serde_json::from_value(json!({ "readAt": read_at, "days": days })).unwrap();
        receive(conn, &received)
    }

    #[test]
    fn days_are_known_from_the_last_gap_on() {
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        assert_eq!(steps(&conn).unwrap(), None);
        assert_eq!(
            info(&conn).unwrap(),
            DailyValuesInfo {
                days: 0,
                as_of: None,
                last: None,
                has_values: false
            }
        );
        let days = json!([{ "day": "2025-11-05", "steps": 300 }, { "day": "2025-11-03" }]);
        store(&mut conn, 50, days).unwrap();
        store(
            &mut conn,
            40,
            json!([{ "day": "2025-11-04", "weight": 70.5 }]),
        )
        .unwrap();
        let day = |day| NaiveDate::from_ymd_opt(2025, 11, day).unwrap();
        assert_eq!(
            steps(&conn).unwrap(),
            Some(KnownSteps {
                first: day(3),
                as_of: 50,
                days: vec![(day(5), 300)]
            })
        );
        assert_eq!(
            info(&conn).unwrap(),
            DailyValuesInfo {
                days: 3,
                as_of: Some(50),
                last: Some("2025-11-05".into()),
                has_values: true
            }
        );

        // A late value of an earlier day, after the others were deleted here.
        let first = |conn: &Connection| steps(conn).unwrap().unwrap().first;
        store(&mut conn, 60, json!([{ "day": "2025-10-31", "steps": 9 }])).unwrap();
        assert_eq!(
            (first(&conn), steps(&conn).unwrap().unwrap().days),
            (day(3), vec![(day(5), 300)])
        );
        // The last gap counts.
        store(&mut conn, 70, json!([{ "day": "2025-11-07" }])).unwrap();
        assert_eq!(first(&conn), day(7));
        // The days between arrive, also across the end of a month.
        store(
            &mut conn,
            80,
            json!([{ "day": "2025-11-06" }, { "day": "2025-11-02" }, { "day": "2025-11-01" }]),
        )
        .unwrap();
        assert_eq!(first(&conn), NaiveDate::from_ymd_opt(2025, 10, 31).unwrap());
    }

    /// Central European time in 2030: two hours ahead of UTC between the clock changes, else one.
    #[derive(Clone, Copy)]
    pub(crate) struct Berlin;

    impl TimeZone for Berlin {
        type Offset = FixedOffset;

        fn from_offset(_: &FixedOffset) -> Self {
            Self
        }
        fn offset_from_local_date(&self, day: &NaiveDate) -> MappedLocalTime<FixedOffset> {
            self.offset_from_local_datetime(&day.and_hms_opt(0, 0, 0).unwrap())
        }
        fn offset_from_local_datetime(&self, time: &NaiveDateTime) -> MappedLocalTime<FixedOffset> {
            // Only midnights are asked for.
            MappedLocalTime::Single(self.offset_from_utc_datetime(&(*time - TimeDelta::hours(1))))
        }
        fn offset_from_utc_date(&self, day: &NaiveDate) -> FixedOffset {
            self.offset_from_utc_datetime(&day.and_hms_opt(0, 0, 0).unwrap())
        }
        fn offset_from_utc_datetime(&self, time: &NaiveDateTime) -> FixedOffset {
            let change = |month, day| {
                let day = NaiveDate::from_ymd_opt(2030, month, day).unwrap();
                day.and_hms_opt(1, 0, 0).unwrap()
            };
            let is_summer = (change(3, 31)..change(10, 27)).contains(time);
            FixedOffset::east_opt(if is_summer { 7200 } else { 3600 }).unwrap()
        }
    }

    /// Equal except for the last digits of a number.
    fn assert_same(actual: &Value, expected: &Value, at: &str) {
        match (actual, expected) {
            (Value::Number(actual), Value::Number(expected)) => {
                let (actual, expected) = (actual.as_f64().unwrap(), expected.as_f64().unwrap());
                assert!(
                    (actual - expected).abs() < 1e-9,
                    "{at}: {actual} != {expected}"
                );
            }
            (Value::Array(actual), Value::Array(expected)) => {
                assert_eq!(actual.len(), expected.len(), "{at}");
                for (i, pair) in actual.iter().zip(expected).enumerate() {
                    assert_same(pair.0, pair.1, &format!("{at} > {i}"));
                }
            }
            (Value::Object(actual), Value::Object(expected)) => {
                assert!(actual.keys().eq(expected.keys()), "{at}");
                for (key, value) in expected {
                    assert_same(&actual[key], value, &format!("{at} > {key}"));
                }
            }
            _ => assert_eq!(actual, expected, "{at}"),
        }
    }

    /// The days of an example as the iPhone sends them, with its activities.
    fn stored(example: &Value) -> Db {
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        store(
            &mut conn,
            example["readAt"].as_i64().unwrap(),
            example["days"].clone(),
        )
        .unwrap();
        for (id, activity) in (1..).zip(example["activities"].as_array().unwrap()) {
            let kind = match activity["view"].as_str().unwrap() {
                "All" => "Yoga",
                "Walking" => "Hike",
                kind => kind,
            };
            let start = activity["start"].as_i64().unwrap();
            let kilometers = activity["metres"].as_f64().unwrap() / 1000.0;
            insert_activity(&conn, id, kind, start, kilometers, "");
            conn.execute(
                "UPDATE activities SET duration = ?1 WHERE id = ?2",
                [activity["end"].as_i64().unwrap() - start, id],
            )
            .unwrap();
        }
        drop(conn);
        db
    }

    /// `mobile/test/shared_examples_test.dart` checks the same for the iPhone app.
    #[test]
    fn the_shared_examples_give_the_same_as_on_the_iphone() {
        fn parsed<T: serde::de::DeserializeOwned>(value: &Value) -> T {
            serde_json::from_value(value.clone()).unwrap()
        }
        for (example, expected) in [
            (
                include_str!("../../tests/fixtures/daily_values/autumn.json"),
                include_str!("../../tests/fixtures/daily_values/autumn.expected.json"),
            ),
            (
                include_str!("../../tests/fixtures/daily_values/spring.json"),
                include_str!("../../tests/fixtures/daily_values/spring.expected.json"),
            ),
        ] {
            let example: Value = serde_json::from_str(example).unwrap();
            let db = stored(&example);
            let conn = db.conn().unwrap();
            let mut views = Map::new();
            let mut add = |name: String, view: Value| views.insert(name, view);
            let asked = |name: &str| example["views"][name].as_array().unwrap().clone();
            for day in asked("days") {
                let day = day.as_str().unwrap();
                add(
                    format!("day {day}"),
                    json!(day_in(&conn, &Berlin, day).unwrap()),
                );
            }
            for day in asked("weeks") {
                let day = day.as_str().unwrap();
                add(format!("week {day}"), json!(week(&conn, day).unwrap()));
            }
            for view in asked("months") {
                let (kind, day) = (view[0].as_str().unwrap(), view[1].as_str().unwrap());
                let shown = month(&conn, parsed(&view[0]), day).unwrap();
                add(format!("month {kind} {day}"), json!(shown));
            }
            for view in asked("trends") {
                let (kind, span) = (view[0].as_str().unwrap(), view[1].as_str().unwrap());
                let shown = trend_in(&conn, &Berlin, parsed(&view[0]), parsed(&view[1])).unwrap();
                add(format!("trend {kind} {span}"), json!(shown));
            }
            let expected: Value = serde_json::from_str(expected).unwrap();
            assert_same(&Value::Object(views), &expected, "");
        }
    }

    #[test]
    fn nothing_is_shown_as_long_as_nothing_is_stored() {
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        let day = "2030-05-20";
        assert_eq!(super::day(&conn, day).unwrap(), None);
        assert_eq!(week(&conn, day).unwrap(), None);
        assert_eq!(month(&conn, DailyKind::Steps, day).unwrap(), None);
        assert_eq!(
            trend(&conn, DailyKind::Steps, TrendSpan::Year).unwrap(),
            None
        );
        // Days without any value are known, but there is nothing to show.
        store(
            &mut conn,
            1,
            json!([{ "day": day }, { "day": "2030-05-19" }]),
        )
        .unwrap();
        let info = info(&conn).unwrap();
        assert_eq!((info.days, info.has_values), (2, false));
    }

    #[test]
    fn the_latest_value_is_that_of_the_day_or_the_last_before() {
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        let on = |day| NaiveDate::from_ymd_opt(2030, 5, day).unwrap();
        let resting =
            |conn: &Connection, day| latest(conn, DailyKind::RestingHeartRate, on(day)).unwrap();
        assert_eq!(resting(&conn, 20), None);
        let days = json!([
            { "day": "2030-05-10", "steps": 900, "restingHeartRate": 52.5, "hrv": 60.5,
              "sleep": { "milliseconds": 90_000, "periods": [] }, "weight": 70.1, "vo2max": 50.2 },
            { "day": "2030-05-12", "restingHeartRate": 49 },
            { "day": "2030-05-14", "steps": 5 },
        ]);
        store(&mut conn, 1, days).unwrap();
        for (day, expected) in [
            (9, None),
            (10, Some(52.5)),
            (11, Some(52.5)),
            (12, Some(49.0)),
            (20, Some(49.0)),
        ] {
            assert_eq!(resting(&conn, day), expected, "{day}");
        }
        for (kind, expected) in [
            (DailyKind::Steps, 5.0),
            (DailyKind::Sleep, 1.5),
            (DailyKind::Hrv, 60.5),
            (DailyKind::Weight, 70.1),
            (DailyKind::Vo2max, 50.2),
        ] {
            assert_eq!(latest(&conn, kind, on(20)).unwrap(), Some(expected));
        }
    }

    #[test]
    fn a_month_is_only_compared_with_a_whole_one() {
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        let days: Vec<_> = NaiveDate::from_ymd_opt(2030, 4, 1)
            .unwrap()
            .iter_days()
            .take(31)
            .map(|day| {
                let weight = if day.month() == 4 { 70 } else { 72 };
                json!({ "day": day.to_string(), "weight": weight })
            })
            .collect();
        store(&mut conn, 1, json!(days)).unwrap();
        let change = |conn: &Connection| {
            let shown = month(conn, DailyKind::Weight, "2030-05-01").unwrap();
            shown.unwrap().change
        };
        assert_eq!(change(&conn), Some(2.0));
        // As after a deletion here, from which only the last days come again.
        conn.execute("DELETE FROM daily_values WHERE day = '2030-04-12'", [])
            .unwrap();
        assert_eq!(change(&conn), None);
    }

    #[test]
    fn training_is_never_more_than_all_steps() {
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        // Apple Health can count an hour a little differently than its parts.
        let day = json!({
            "day": "2030-05-20", "steps": 5000, "hours": [[0, 5000]], "training": [[0, 5003]]
        });
        store(&mut conn, 1, json!([day])).unwrap();
        let shown = week(&conn, "2030-05-20").unwrap().unwrap();
        assert_eq!(shown.days[0].training, Some(5000));
    }
}
