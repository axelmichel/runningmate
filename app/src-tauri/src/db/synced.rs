//! What is kept on the Mac and on the iPhone and synced in both directions, by the same rules for
//! every kind (`docs/adr/0015-sync-in-both-directions.md`): each entry has an ID that is the same on
//! both (`uid`) and the time of its last change (`changed_at`), and deleted ones are remembered
//! (`deleted_entries`). Triggers keep all three, see migration 70. The iPhone compares and decides
//! (`mobile/lib/mac/entry_store.dart`); a kind only says how its entries are read and stored.

use rusqlite::{Connection, OptionalExtension, Row, params};
use serde::{Deserialize, Serialize};
use serde_json::Value;

use crate::{
    db::{
        goals::Goals,
        training_sync::{Plans, Sessions},
        users::EquipmentKind,
    },
    error::{AppError, AppResult},
};

/// End of the year 9999; later times are none.
const LAST_TIME: i64 = 253_402_300_799;

/// A kind of entry.
pub trait Synced: Sync {
    /// Its table, one of those of migration 70.
    fn table(&self) -> &'static str;

    /// What is exchanged of an entry; `None` for one that can't be, which stays on the Mac.
    fn value(&self, conn: &Connection, row: &Row) -> AppResult<Option<Value>>;

    /// Stores `value` as the entry `id`, or as a new one, and returns its ID. What this version
    /// doesn't know has to be kept as it is, or refused.
    fn store(&self, conn: &Connection, id: Option<i64>, value: Value) -> AppResult<i64>;

    /// Deletes an entry as the user would.
    fn delete(&self, conn: &Connection, id: i64) -> AppResult<()>;
}

/// The kind the iPhone calls `name`.
pub fn kind(name: &str) -> AppResult<&'static dyn Synced> {
    match name {
        "goals" => Ok(&Goals),
        "plans" => Ok(&Plans),
        "sessions" => Ok(&Sessions),
        "shoes" => Ok(&EquipmentKind::Shoe),
        "bikes" => Ok(&EquipmentKind::Bike),
        _ => Err(AppError::NotFound(format!("kind {name}"))),
    }
}

#[derive(Debug, Serialize)]
struct Entry {
    id: String,
    /// Unix seconds.
    changed: i64,
    value: Value,
}

#[derive(Debug, Serialize)]
pub struct Entries {
    /// Oldest first.
    entries: Vec<Entry>,
    deleted: Vec<String>,
}

/// Everything there is of `kind`, and what was deleted.
pub fn list(conn: &Connection, kind: &dyn Synced) -> AppResult<Entries> {
    let table = kind.table();
    let mut stmt = conn.prepare(&format!("SELECT * FROM {table} ORDER BY id"))?;
    let mut rows = stmt.query([])?;
    let mut entries = Vec::new();
    while let Some(row) = rows.next()? {
        if let Some(value) = kind.value(conn, row)? {
            entries.push(Entry {
                id: row.get("uid")?,
                changed: row.get("changed_at")?,
                value,
            });
        }
    }
    let deleted = conn
        .prepare("SELECT uid FROM deleted_entries WHERE kind = ?1 ORDER BY rowid")?
        .query_map([table], |row| row.get(0))?
        .collect::<rusqlite::Result<_>>()?;
    Ok(Entries { entries, deleted })
}

/// An entry the iPhone sent.
#[derive(Debug, Deserialize)]
pub struct Received {
    /// When it last changed there, Unix seconds.
    pub changed: i64,
    pub value: Value,
}

/// A time the iPhone sent.
pub fn checked_time(changed: i64) -> AppResult<()> {
    if !(0..=LAST_TIME).contains(&changed) {
        return Err(AppError::Invalid("not a time".into()));
    }
    Ok(())
}

fn checked(uid: &str) -> AppResult<()> {
    let known = |c: char| c.is_ascii_alphanumeric() || c == '-';
    if uid.is_empty() || uid.len() > 64 || !uid.chars().all(known) {
        return Err(AppError::Invalid("not an ID".into()));
    }
    Ok(())
}

/// The row of an entry and its last change.
fn find(conn: &Connection, table: &str, uid: &str) -> AppResult<Option<(i64, i64)>> {
    Ok(conn
        .query_row(
            &format!("SELECT id, changed_at FROM {table} WHERE uid = ?1"),
            [uid],
            |row| Ok((row.get(0)?, row.get(1)?)),
        )
        .optional()?)
}

/// Stores what the iPhone has, unless the entry was deleted here or changed as late or later.
pub fn receive(
    conn: &Connection,
    kind: &dyn Synced,
    uid: &str,
    received: Received,
) -> AppResult<()> {
    checked(uid)?;
    checked_time(received.changed)?;
    let table = kind.table();
    let deleted: bool = conn.query_row(
        "SELECT EXISTS (SELECT 1 FROM deleted_entries WHERE kind = ?1 AND uid = ?2)",
        [table, uid],
        |row| row.get(0),
    )?;
    let current = find(conn, table, uid)?;
    if deleted || current.is_some_and(|(_, changed)| changed >= received.changed) {
        return Ok(());
    }
    let tx = conn.unchecked_transaction()?;
    let id = kind.store(&tx, current.map(|(id, _)| id), received.value)?;
    // Over what the triggers just noted.
    tx.execute(
        &format!("UPDATE {table} SET uid = ?2, changed_at = ?3 WHERE id = ?1"),
        params![id, uid, received.changed],
    )?;
    tx.commit()?;
    Ok(())
}

/// Deletes what was deleted on the iPhone, whatever changed here since. One the Mac doesn't have is
/// remembered, too.
pub fn delete(conn: &Connection, kind: &dyn Synced, uid: &str) -> AppResult<()> {
    checked(uid)?;
    let table = kind.table();
    let tx = conn.unchecked_transaction()?;
    if let Some((id, _)) = find(&tx, table, uid)? {
        kind.delete(&tx, id)?;
    }
    tx.execute(
        "INSERT OR IGNORE INTO deleted_entries (kind, uid) VALUES (?1, ?2)",
        [table, uid],
    )?;
    tx.commit()?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::db::Db;

    /// Every table of migration 70 with a row, and the columns that are no change of an entry.
    const TABLES: [(&str, &str, &[&str]); 5] = [
        (
            "goals",
            "(name, goal_type, parameters) VALUES ('a', 'total', '{}')",
            &["goal_type", "created"],
        ),
        (
            "training_plans",
            "(name, target, start_date, weeks, days, long_day, baseline, created)
             VALUES ('a', 'race', '2025-01-06', 8, '[]', 6, '{}', 5)",
            &["created"],
        ),
        (
            "training_sessions",
            "(plan_id, date, week, phase, kind, distance)
             VALUES (1, '2025-01-06', 0, 'base', 'easy', 5)",
            &[],
        ),
        ("shoes", "(name) VALUES ('a')", &["distance", "image"]),
        ("bikes", "(name) VALUES ('a')", &["distance", "image"]),
    ];

    fn now() -> i64 {
        chrono::Utc::now().timestamp()
    }

    fn state(conn: &Connection, table: &str) -> (String, i64) {
        conn.query_row(
            &format!("SELECT uid, changed_at FROM {table} ORDER BY id DESC LIMIT 1"),
            [],
            |row| Ok((row.get(0)?, row.get(1)?)),
        )
        .unwrap()
    }

    #[test]
    fn every_change_is_noted_and_later_than_the_one_before() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        for (table, row, others) in TABLES {
            for _ in 0..2 {
                conn.execute(&format!("INSERT INTO {table} {row}"), [])
                    .unwrap();
            }
            let (uid, added) = state(&conn, table);
            assert_eq!(uid.len(), 32);
            assert!((added - now()).abs() < 60, "{table}");

            let columns: Vec<String> = conn
                .prepare(&format!("SELECT name FROM pragma_table_info('{table}')"))
                .unwrap()
                .query_map([], |row| row.get(0))
                .unwrap()
                .collect::<Result<_, _>>()
                .unwrap();
            // As if it had been changed by a clock that is ahead.
            let mut last = now() + 1_000_000;
            conn.execute(&format!("UPDATE {table} SET changed_at = ?1"), [last])
                .unwrap();
            for column in columns {
                if ["id", "uid", "changed_at"].contains(&column.as_str()) {
                    continue;
                }
                let update = format!("UPDATE {table} SET {column} = 77 WHERE uid = ?1");
                conn.execute(&update, [&uid]).unwrap();
                last += i64::from(!others.contains(&column.as_str()));
                assert_eq!(state(&conn, table), (uid.clone(), last), "{table}.{column}");
                // Nothing is different now.
                conn.execute(&update, [&uid]).unwrap();
                assert_eq!(state(&conn, table).1, last, "{table}.{column}");
            }

            conn.execute(&format!("DELETE FROM {table} WHERE uid = ?1"), [&uid])
                .unwrap();
            let gone: Vec<String> = conn
                .prepare("SELECT uid FROM deleted_entries WHERE kind = ?1")
                .unwrap()
                .query_map([table], |row| row.get(0))
                .unwrap()
                .collect::<Result<_, _>>()
                .unwrap();
            assert_eq!(gone, [uid], "{table}");
        }
    }
}
