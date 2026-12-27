//! Training plans and their sessions as Mac and iPhone exchange them
//! (`docs/adr/0015-sync-in-both-directions.md`). Which run did a session is never exchanged: both work
//! it out by the rules of `training::matching`, and only a link by hand goes along.

use rusqlite::{Connection, OptionalExtension, Row, params};
use serde::{Deserialize, Serialize};
use serde_json::{Map, Value};

use super::{
    sources::{self, Origin},
    synced::Synced,
    training::{self, enum_name, parse_enum, parse_json},
};
use crate::{
    error::{AppError, AppResult},
    training::{
        generator::{
            MAX_WEEKS, Phase, SessionKind, Structure, TrainingTarget, format_date, parse_date,
        },
        paces::PaceRange,
    },
};

/// Longest distance of a race or a session, km.
const MAX_KM: f64 = 1000.0;

pub struct Plans;

/// What is exchanged of a plan. As with shoes there is no place to keep what a later version adds, so
/// that is refused rather than lost.
#[derive(Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
struct ExchangedPlan {
    name: String,
    target: TrainingTarget,
    /// km.
    distance: Option<f64>,
    /// s.
    target_time: Option<u32>,
    /// "YYYY-MM-DD".
    start: String,
    weeks: u32,
    days: Vec<u8>,
    long_day: u8,
    /// Where the plan started from, as `training::baseline` stores it.
    baseline: Map<String, Value>,
    /// The `uid` of the matching goal, while it exists.
    goal: Option<String>,
    archived: bool,
    /// Unix seconds.
    created: i64,
}

pub struct Sessions;

#[derive(Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
struct ExchangedSession {
    /// The `uid` of its plan.
    plan: String,
    /// "YYYY-MM-DD".
    date: String,
    week: u32,
    phase: Phase,
    kind: SessionKind,
    /// km.
    distance: f64,
    pace: Option<ExchangedPace>,
    structure: Option<ExchangedStructure>,
    note: String,
    edited: bool,
    skipped: bool,
    /// The run linked by hand.
    activity: Option<ExchangedActivity>,
    unlinked: bool,
}

/// s/km.
#[derive(Debug, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
struct ExchangedPace {
    fast: f64,
    slow: f64,
}

#[derive(Debug, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
struct ExchangedStructure {
    reps: u32,
    #[serde(skip_serializing_if = "Option::is_none")]
    metres: Option<u32>,
    #[serde(skip_serializing_if = "Option::is_none")]
    seconds: Option<u32>,
    rest: u32,
}

/// Source and the source's own ID, as everywhere between the two.
#[derive(Debug, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
struct ExchangedActivity {
    source: String,
    id: String,
}

fn uid_of(conn: &Connection, table: &str, id: i64) -> AppResult<Option<String>> {
    Ok(conn
        .query_row(
            &format!("SELECT uid FROM {table} WHERE id = ?1"),
            [id],
            |row| row.get(0),
        )
        .optional()?)
}

fn id_of(conn: &Connection, table: &str, uid: &str) -> AppResult<Option<i64>> {
    Ok(conn
        .query_row(
            &format!("SELECT id FROM {table} WHERE uid = ?1"),
            [uid],
            |row| row.get(0),
        )
        .optional()?)
}

fn invalid(what: &str) -> AppError {
    AppError::Invalid(format!("not a training plan or session: {what}"))
}

/// The day as this version writes it: others are compared as text.
fn checked_day(date: &str) -> AppResult<()> {
    if format_date(parse_date(date)?) != date {
        return Err(invalid("not a day"));
    }
    Ok(())
}

fn in_range(km: f64) -> bool {
    km > 0.0 && km <= MAX_KM
}

impl Synced for Plans {
    fn table(&self) -> &'static str {
        "training_plans"
    }

    fn value(&self, conn: &Connection, row: &Row) -> AppResult<Option<Value>> {
        let goal: Option<i64> = row.get("goal_id")?;
        Ok(Some(serde_json::to_value(ExchangedPlan {
            name: row.get("name")?,
            target: parse_enum(&row.get::<_, String>("target")?)?,
            distance: row.get("distance")?,
            target_time: row.get("target_time")?,
            start: row.get("start_date")?,
            weeks: row.get("weeks")?,
            days: parse_json(&row.get::<_, String>("days")?)?,
            long_day: row.get("long_day")?,
            baseline: parse_json(&row.get::<_, String>("baseline")?).unwrap_or_default(),
            goal: match goal {
                Some(id) => uid_of(conn, "goals", id)?,
                None => None,
            },
            archived: row.get("archived")?,
            created: row.get("created")?,
        })?))
    }

    fn store(&self, conn: &Connection, id: Option<i64>, value: Value) -> AppResult<i64> {
        let plan: ExchangedPlan =
            serde_json::from_value(value).map_err(|e| invalid(&e.to_string()))?;
        checked_day(&plan.start)?;
        if plan.name.trim().is_empty()
            || !(1..=MAX_WEEKS).contains(&plan.weeks)
            || plan.long_day > 6
            || plan.days.iter().any(|day| *day > 6)
            || plan.distance.is_some_and(|km| !in_range(km))
        {
            return Err(invalid("a value that can't be"));
        }
        let goal = match &plan.goal {
            Some(uid) => id_of(conn, "goals", uid)?,
            None => None,
        };
        let id = match id {
            Some(id) => id,
            None => {
                conn.execute(
                    "INSERT INTO training_plans (name, target, start_date, weeks, days, long_day,
                        baseline, archived, created)
                     VALUES ('', 'race', ?1, 1, '[]', 0, '{}', 0, ?2)",
                    params![plan.start, plan.created],
                )?;
                conn.last_insert_rowid()
            }
        };
        conn.execute(
            "UPDATE training_plans SET name = ?2, target = ?3, distance = ?4, target_time = ?5,
                start_date = ?6, weeks = ?7, days = ?8, long_day = ?9, baseline = ?10,
                goal_id = ?11, archived = ?12
             WHERE id = ?1",
            params![
                id,
                plan.name.trim(),
                enum_name(&plan.target)?,
                plan.distance,
                plan.target_time,
                plan.start,
                plan.weeks,
                serde_json::to_string(&plan.days)?,
                plan.long_day,
                serde_json::to_string(&plan.baseline)?,
                goal,
                plan.archived,
            ],
        )?;
        Ok(id)
    }

    fn delete(&self, conn: &Connection, id: i64) -> AppResult<()> {
        training::delete_rows(conn, id)
    }
}

/// How the iPhone knows an activity. One entered by hand in the Python app has no ID to name it by.
fn activity_of(conn: &Connection, id: i64) -> AppResult<Option<ExchangedActivity>> {
    Ok(
        sources::origin(conn, id)?.and_then(|Origin { source, id }| {
            let id = id?;
            Some(ExchangedActivity { source, id })
        }),
    )
}

impl Synced for Sessions {
    fn table(&self) -> &'static str {
        "training_sessions"
    }

    fn value(&self, conn: &Connection, row: &Row) -> AppResult<Option<Value>> {
        let session = training::session_from_row(row)?;
        // Without its plan it is shown nowhere.
        let Some(plan) = uid_of(conn, "training_plans", session.plan_id)? else {
            return Ok(None);
        };
        Ok(Some(serde_json::to_value(ExchangedSession {
            plan,
            date: session.date,
            week: session.week,
            phase: session.phase,
            kind: session.kind,
            distance: session.distance,
            pace: session
                .pace
                .map(|PaceRange { fast, slow }| ExchangedPace { fast, slow }),
            structure: session.structure.map(|s| ExchangedStructure {
                reps: s.reps,
                metres: s.metres,
                seconds: s.seconds,
                rest: s.rest,
            }),
            note: session.note,
            edited: session.edited,
            skipped: session.skipped,
            activity: match session.activity_id {
                Some(id) => activity_of(conn, id)?,
                None => None,
            },
            unlinked: session.unlinked,
        })?))
    }

    /// `NotFound` while the Mac doesn't have the plan or the linked run: the iPhone tells it again.
    fn store(&self, conn: &Connection, id: Option<i64>, value: Value) -> AppResult<i64> {
        let session: ExchangedSession =
            serde_json::from_value(value).map_err(|e| invalid(&e.to_string()))?;
        checked_day(&session.date)?;
        if !in_range(session.distance)
            || session.week >= MAX_WEEKS
            || session
                .pace
                .as_ref()
                .is_some_and(|pace| !(pace.fast > 0.0 && pace.slow >= pace.fast))
        {
            return Err(invalid("a value that can't be"));
        }
        let plan = id_of(conn, "training_plans", &session.plan)?
            .ok_or_else(|| AppError::NotFound("training plan".into()))?;
        let activity = match &session.activity {
            Some(activity) => Some(
                sources::by_origin(conn, &Origin::from_iphone(&activity.source, &activity.id))?
                    .ok_or_else(|| AppError::NotFound("activity".into()))?,
            ),
            None => None,
        };
        let id = match id {
            Some(id) => id,
            None => {
                conn.execute(
                    "INSERT INTO training_sessions (plan_id, date, week, phase, kind, distance)
                     VALUES (?1, ?2, 0, 'base', 'easy', 1)",
                    params![plan, session.date],
                )?;
                conn.last_insert_rowid()
            }
        };
        let structure = session.structure.map(|s| Structure {
            reps: s.reps,
            metres: s.metres,
            seconds: s.seconds,
            rest: s.rest,
        });
        conn.execute(
            "UPDATE training_sessions SET plan_id = ?2, date = ?3, week = ?4, phase = ?5, kind = ?6,
                distance = ?7, pace_fast = ?8, pace_slow = ?9, structure = ?10, note = ?11,
                edited = ?12, skipped = ?13, activity_id = ?14, unlinked = ?15
             WHERE id = ?1",
            params![
                id,
                plan,
                session.date,
                session.week,
                enum_name(&session.phase)?,
                enum_name(&session.kind)?,
                session.distance,
                session.pace.as_ref().map(|pace| pace.fast),
                session.pace.as_ref().map(|pace| pace.slow),
                structure
                    .map(|structure| serde_json::to_string(&structure))
                    .transpose()?,
                session.note,
                session.edited,
                session.skipped,
                activity,
                session.unlinked,
            ],
        )?;
        Ok(id)
    }

    fn delete(&self, conn: &Connection, id: i64) -> AppResult<()> {
        training::delete_session(conn, id)
    }
}
