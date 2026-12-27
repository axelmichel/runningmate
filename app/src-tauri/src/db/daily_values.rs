//! The daily values the iPhone sends (`iphone::server`, ADR-0016): steps, sleep, resting heart rate,
//! HRV, weight and VO2max of each day, as it shows them. Apple Health on the iPhone stays the source;
//! here they are only stored, read and deleted. They are health data: they stay in this database and
//! are never given to a service or to the AI.

use chrono::NaiveDate;
use rusqlite::{Connection, params};
use serde::{Deserialize, Serialize};
use ts_rs::TS;

use crate::error::{AppError, AppResult};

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
        && day.hours.iter().all(|(_, steps)| *steps >= 0)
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
        tx.execute(
            "INSERT OR REPLACE INTO daily_values (day, read_at, steps, sleep_ms, sleep_periods,
                resting_heart_rate, hrv_ms, weight_kg, vo2max)
             VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9)",
            params![
                day.day,
                received.read_at,
                day.steps,
                sleep.map(|sleep| sleep.milliseconds),
                periods,
                day.resting_heart_rate,
                day.hrv,
                day.weight,
                day.vo2max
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
}

pub fn info(conn: &Connection) -> AppResult<DailyValuesInfo> {
    Ok(conn.query_row(
        "SELECT COUNT(*), MAX(read_at) FROM daily_values",
        [],
        |row| {
            Ok(DailyValuesInfo {
                days: row.get(0)?,
                as_of: row.get(1)?,
            })
        },
    )?)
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
    use serde_json::{Value, json};

    use super::*;
    use crate::db::Db;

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
                as_of: None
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
        let info = info(&conn).unwrap();
        assert_eq!((info.days, info.as_of), (3, Some(50)));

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
}
