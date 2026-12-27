//! Shoes and bikes as Mac and iPhone exchange them, and which of them each activity was done with
//! (`docs/adr/0015-sync-in-both-directions.md`). A trigger notes when that was chosen, see migration
//! 71. The km are never exchanged: both count them from the activities.

use rusqlite::{Connection, OptionalExtension, Row, params};
use serde::{Deserialize, Serialize};
use serde_json::Value;

use super::{
    activities,
    sources::{self, Origin},
    synced::{self, Synced},
    users::{self, EquipmentKind},
    value::{bool_or, opt_f64, opt_string},
};
use crate::{
    activity_type::ViewMode,
    error::{AppError, AppResult},
};

/// What is exchanged of a shoe or bike. There is no place to keep what a later version adds, so that
/// is refused rather than lost.
#[derive(Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
struct Exchanged {
    name: String,
    /// kg, bikes only.
    weight: Option<f64>,
    in_use: bool,
}

impl Synced for EquipmentKind {
    fn table(&self) -> &'static str {
        EquipmentKind::table(*self)
    }

    fn value(&self, _: &Connection, row: &Row) -> AppResult<Option<Value>> {
        let name = opt_string(row, "name")?.unwrap_or_default();
        if name.trim().is_empty() {
            return Ok(None);
        }
        let weight = match self {
            Self::Shoe => None,
            Self::Bike => opt_f64(row, "weight")?,
        };
        Ok(Some(serde_json::to_value(Exchanged {
            name,
            weight,
            in_use: bool_or(row, "status", true)?,
        })?))
    }

    fn store(&self, conn: &Connection, id: Option<i64>, value: Value) -> AppResult<i64> {
        let gear: Exchanged = serde_json::from_value(value)
            .map_err(|e| AppError::Invalid(format!("not a shoe or bike: {e}")))?;
        let Some(id) = id else {
            return users::add_equipment(conn, *self, &gear.name, gear.weight, gear.in_use);
        };
        let name = gear.name.trim();
        if name.is_empty() {
            return Err(AppError::Invalid("name must not be empty".into()));
        }
        conn.execute(
            &format!("UPDATE {} SET name = ?2 WHERE id = ?1", self.table()),
            params![id, name],
        )?;
        if *self == Self::Bike {
            conn.execute(
                "UPDATE bikes SET weight = ?2 WHERE id = ?1",
                params![id, gear.weight.filter(|weight| *weight > 0.0)],
            )?;
        }
        users::set_equipment_in_use(conn, *self, id, gear.in_use)?;
        Ok(id)
    }

    fn delete(&self, conn: &Connection, id: i64) -> AppResult<()> {
        users::delete_and_unassign(conn, *self, id)
    }
}

/// What was chosen for an activity.
#[derive(Debug, Serialize)]
pub struct Choice {
    source: String,
    /// The source's own ID.
    id: String,
    /// The `uid` of the shoe or bike; `None` if there is none any more.
    gear: Option<String>,
    /// Unix seconds.
    changed: i64,
}

/// Every activity the iPhone can know for which something was ever chosen.
pub fn choices(conn: &Connection) -> AppResult<Vec<Choice>> {
    let mut stmt = conn.prepare(
        "SELECT id, source, source_id, file_id, activity_type, gear_changed FROM activities
         WHERE gear_changed IS NOT NULL AND file_id <> '' ORDER BY id",
    )?;
    let mut rows = stmt.query([])?;
    let mut choices = Vec::new();
    while let Some(row) = rows.next()? {
        let (source, id) = activities::origin_of(row)?;
        let sport = opt_string(row, "activity_type")?.unwrap_or_default();
        choices.push(Choice {
            source,
            id,
            gear: chosen_for(conn, row.get("id")?, ViewMode::from_activity_type(&sport))?,
            changed: row.get("gear_changed")?,
        });
    }
    Ok(choices)
}

fn chosen_for(conn: &Connection, activity: i64, view: ViewMode) -> AppResult<Option<String>> {
    let (Some(table), Some((column, gear))) = (view.table(), activities::equipment_table(view))
    else {
        return Ok(None);
    };
    Ok(conn
        .prepare_cached(&format!(
            "SELECT uid FROM {gear} WHERE id = (SELECT {column} FROM {table} WHERE activity_id = ?1)"
        ))?
        .query_row([activity], |row| row.get(0))
        .optional()?)
}

/// What the iPhone chose for an activity.
#[derive(Debug, Deserialize)]
pub struct Chosen {
    /// The `uid` of the shoe or bike.
    gear: Option<String>,
    /// Unix seconds.
    changed: i64,
}

/// Takes over the choice of the iPhone and moves the km. The Mac keeps its own if that was made as
/// late or later, or if it can't use the other: it doesn't have it, or it isn't for this sport.
pub fn receive(conn: &Connection, origin: &Origin, chosen: &Chosen) -> AppResult<()> {
    synced::checked_time(chosen.changed)?;
    let activity =
        sources::by_origin(conn, origin)?.ok_or_else(|| AppError::NotFound("activity".into()))?;
    let current: Option<i64> = conn.query_row(
        "SELECT gear_changed FROM activities WHERE id = ?1",
        [activity],
        |row| row.get(0),
    )?;
    if current.is_some_and(|current| current >= chosen.changed) {
        return Ok(());
    }
    let view = ViewMode::from_activity_type(&activities::activity_type_of(conn, activity)?);
    let Some((_, table)) = activities::equipment_table(view) else {
        return Ok(());
    };
    let gear: Option<i64> = match &chosen.gear {
        None => None,
        Some(uid) => {
            let found = conn
                .query_row(
                    &format!("SELECT id FROM {table} WHERE uid = ?1"),
                    [uid],
                    |row| row.get(0),
                )
                .optional()?;
            if found.is_none() {
                return Ok(());
            }
            found
        }
    };
    let tx = conn.unchecked_transaction()?;
    activities::assign_equipment(&tx, activity, gear)?;
    // Over what the trigger just noted.
    tx.execute(
        "UPDATE activities SET gear_changed = ?2 WHERE id = ?1",
        params![activity, chosen.changed],
    )?;
    tx.commit()?;
    Ok(())
}
