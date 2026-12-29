use tauri::State;

use crate::{
    db::{
        Db,
        training::{
            self, PlanDetail, PlanSession, PlanSummary, RunChoices, SessionChange, SessionInput,
            TrainingPlan, TrainingSession,
        },
    },
    error::AppResult,
    paths,
    training::{
        baseline::Baseline,
        generator::{PlanInput, Preview},
    },
};

fn now() -> i64 {
    chrono::Utc::now().timestamp()
}

#[tauri::command(async)]
pub fn training_baseline(db: State<'_, Db>) -> AppResult<Baseline> {
    training::current_baseline(&*db.conn()?, &paths::imports_dir()?, now())
}

#[tauri::command(async)]
pub fn preview_training_plan(db: State<'_, Db>, input: PlanInput) -> AppResult<Preview> {
    training::preview(&*db.conn()?, &paths::imports_dir()?, &input, now())
}

#[tauri::command(async)]
pub fn create_training_plan(
    db: State<'_, Db>,
    input: PlanInput,
    create_goal: bool,
) -> AppResult<TrainingPlan> {
    training::create(
        &*db.conn()?,
        &paths::imports_dir()?,
        &input,
        create_goal,
        now(),
    )
}

#[tauri::command(async)]
pub fn training_plans(db: State<'_, Db>, include_archived: bool) -> AppResult<Vec<PlanSummary>> {
    training::list(&*db.conn()?, now(), include_archived)
}

#[tauri::command(async)]
pub fn training_plan(db: State<'_, Db>, id: i64) -> AppResult<PlanDetail> {
    training::detail(&*db.conn()?, id, now())
}

#[tauri::command(async)]
pub fn rename_training_plan(db: State<'_, Db>, id: i64, name: String) -> AppResult<TrainingPlan> {
    training::rename(&*db.conn()?, id, &name)
}

#[tauri::command(async)]
pub fn adapt_training_plan(db: State<'_, Db>, id: i64) -> AppResult<PlanDetail> {
    training::adapt(&*db.conn()?, &paths::imports_dir()?, id, now())
}

#[tauri::command(async)]
pub fn archive_training_plan(
    db: State<'_, Db>,
    id: i64,
    archived: bool,
) -> AppResult<TrainingPlan> {
    training::set_archived(&*db.conn()?, id, archived)
}

#[tauri::command(async)]
pub fn delete_training_plan(db: State<'_, Db>, id: i64) -> AppResult<()> {
    training::delete(&*db.conn()?, id)
}

/// Changes the task of a session, its run and whether it is skipped.
#[tauri::command(async)]
pub fn change_training_session(
    db: State<'_, Db>,
    id: i64,
    change: SessionChange,
) -> AppResult<TrainingSession> {
    training::change_session(&*db.conn()?, id, &change)
}

#[tauri::command(async)]
pub fn add_training_session(
    db: State<'_, Db>,
    plan_id: i64,
    input: SessionInput,
) -> AppResult<TrainingSession> {
    training::add_session(&*db.conn()?, plan_id, &input)
}

#[tauri::command(async)]
pub fn delete_training_session(db: State<'_, Db>, id: i64) -> AppResult<()> {
    training::delete_session(&*db.conn()?, id)
}

/// The runs to choose from for a session, as it is entered.
#[tauri::command(async)]
pub fn training_run_choices(
    db: State<'_, Db>,
    id: i64,
    date: String,
    distance: f64,
    chosen: Option<i64>,
) -> AppResult<RunChoices> {
    training::run_choices(&*db.conn()?, id, &date, distance, chosen)
}

/// Sessions from `from` to `to` ("YYYY-MM-DD", both included), for the start page.
#[tauri::command(async)]
pub fn training_sessions_between(
    db: State<'_, Db>,
    from: String,
    to: String,
) -> AppResult<Vec<PlanSession>> {
    training::sessions_between(&*db.conn()?, &from, &to, now())
}

#[tauri::command(async)]
pub fn activity_training_session(
    db: State<'_, Db>,
    activity_id: i64,
) -> AppResult<Option<PlanSession>> {
    training::activity_session(&*db.conn()?, activity_id, now())
}
