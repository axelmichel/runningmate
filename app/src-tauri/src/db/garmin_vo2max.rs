//! The VO2max Garmin had after an activity (`activities.garmin_vo2max`, ADR-0020), from the list of
//! activities a sync reads. It belongs to the activity: it goes with it, and has its day.

use chrono::{DateTime, NaiveDate, TimeDelta, TimeZone};
use rusqlite::{Connection, params};

use super::{connectors::GARMIN, goals::today_in, value::opt_i64};
use crate::error::AppResult;

/// Notes what Garmin says of an activity. One it once had isn't forgotten if Garmin names none.
pub fn note(conn: &Connection, activity_id: i64, vo2max: Option<f64>) -> AppResult<()> {
    conn.execute(
        "UPDATE activities SET garmin_vo2max = COALESCE(?2, garmin_vo2max, 0)
         WHERE id = ?1 AND garmin_vo2max IS NOT COALESCE(?2, garmin_vo2max, 0)",
        params![activity_id, vo2max.filter(|value| *value > 0.0)],
    )?;
    Ok(())
}

/// The latest one from `first` to `last`, both included, as days in `tz`.
pub fn latest<Tz: TimeZone>(
    conn: &Connection,
    tz: &Tz,
    first: NaiveDate,
    last: NaiveDate,
) -> AppResult<Option<f64>> {
    let mut stmt = conn.prepare(
        "SELECT date, garmin_vo2max FROM activities
         WHERE garmin_vo2max > 0 AND date IS NOT NULL ORDER BY date DESC, id DESC",
    )?;
    let mut rows = stmt.query([])?;
    while let Some(row) = rows.next()? {
        // Earlier versions left dates of other types in some rows, see `db::value`.
        let Some(date) = opt_i64(row, "date")? else {
            continue;
        };
        let day = today_in(tz, date);
        if day < first {
            break;
        }
        if day <= last {
            return Ok(Some(row.get(1)?));
        }
    }
    Ok(None)
}

/// The activities Garmin has for which it wasn't asked yet.
#[derive(Debug, PartialEq)]
pub struct Unread {
    pub ids: Vec<i64>,
    /// The day Garmin has to be asked from on. It goes by the clock at the place of an activity, so
    /// this is the day before the earliest.
    pub from: NaiveDate,
}

/// `None` if there are none.
pub fn unread(conn: &Connection) -> AppResult<Option<Unread>> {
    let rows: Vec<(i64, i64)> = conn
        .prepare(
            "SELECT id, COALESCE(file_start, CAST(date AS INTEGER), 0) AS start FROM activities
             WHERE garmin_vo2max IS NULL AND (
                source = ?1 OR file_id LIKE 'garmin\\_activity\\_%' ESCAPE '\\'
                OR id IN (SELECT activity_id FROM connector_links WHERE connector = ?1)
                OR id IN (SELECT activity_id FROM skipped_sources WHERE source = ?1))
             ORDER BY start",
        )?
        .query_map([GARMIN], |row| Ok((row.get(0)?, row.get(1)?)))?
        .collect::<rusqlite::Result<_>>()?;
    let Some((_, start)) = rows.first() else {
        return Ok(None);
    };
    let day = DateTime::from_timestamp(*start, 0)
        .unwrap_or_default()
        .date_naive();
    Ok(Some(Unread {
        ids: rows.iter().map(|(id, _)| *id).collect(),
        from: day - TimeDelta::days(1),
    }))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::db::{
        Db,
        activities::{self, tests::insert_activity},
    };

    const NOON: i64 = 1_746_532_800; // 2025-05-06 12:00 UTC

    fn day(day: u32) -> NaiveDate {
        NaiveDate::from_ymd_opt(2025, 5, day).unwrap()
    }

    #[test]
    fn a_value_stays_when_garmin_names_none() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        insert_activity(&conn, 1, "Running", NOON, 5.0, "x");
        let stored = || -> Option<f64> {
            conn.query_row("SELECT garmin_vo2max FROM activities", [], |row| row.get(0))
                .unwrap()
        };
        assert_eq!(stored(), None);
        for (said, expected) in [
            (None, 0.0),
            (Some(0.0), 0.0),
            (Some(48.0), 48.0),
            (None, 48.0),
            (Some(0.0), 48.0),
            (Some(49.0), 49.0),
        ] {
            note(&conn, 1, said).unwrap();
            assert_eq!(stored(), Some(expected), "{said:?}");
        }
    }

    #[test]
    fn the_value_goes_and_moves_with_its_activity() {
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        for (id, start, vo2max) in [(1, NOON - 2 * 86_400, 47.0), (2, NOON, 50.0)] {
            insert_activity(&conn, id, "Running", start, 5.0, "x");
            note(&conn, id, Some(vo2max)).unwrap();
        }
        // The latest without a value doesn't hide the one before it.
        insert_activity(&conn, 3, "Running", NOON + 60, 5.0, "x");
        note(&conn, 3, None).unwrap();
        assert_eq!(
            latest(&conn, &chrono::Utc, day(4), day(6)).unwrap(),
            Some(50.0)
        );
        assert_eq!(
            latest(&conn, &chrono::Utc, day(4), day(5)).unwrap(),
            Some(47.0)
        );
        assert_eq!(latest(&conn, &chrono::Utc, day(5), day(5)).unwrap(), None);

        conn.execute(
            "UPDATE activities SET date = date - 10 * 86400 WHERE id = 2",
            [],
        )
        .unwrap();
        assert_eq!(
            latest(&conn, &chrono::Utc, day(4), day(6)).unwrap(),
            Some(47.0)
        );
        activities::delete(&mut conn, 1).unwrap();
        assert_eq!(latest(&conn, &chrono::Utc, day(4), day(6)).unwrap(), None);
    }

    #[test]
    fn dates_of_other_types_hide_no_value() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        for (id, vo2max) in [(1, 47.0), (2, 50.0)] {
            insert_activity(&conn, id, "Running", NOON, 5.0, "x");
            note(&conn, id, Some(vo2max)).unwrap();
        }
        conn.execute_batch(
            "UPDATE activities SET date = date + 0.25 WHERE id = 1;
             UPDATE activities SET date = 'yesterday' WHERE id = 2;",
        )
        .unwrap();
        assert_eq!(
            latest(&conn, &chrono::Utc, day(4), day(6)).unwrap(),
            Some(47.0)
        );
    }

    #[test]
    fn a_value_is_no_change_for_the_iphone() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        insert_activity(&conn, 1, "Running", NOON, 5.0, "x");
        conn.execute("UPDATE activities SET changed_at = 7", [])
            .unwrap();
        note(&conn, 1, Some(48.0)).unwrap();
        let changed: i64 = conn
            .query_row("SELECT changed_at FROM activities", [], |row| row.get(0))
            .unwrap();
        assert_eq!(changed, 7);
    }
}
