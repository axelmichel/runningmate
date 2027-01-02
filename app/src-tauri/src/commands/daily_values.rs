//! The daily values of the iPhone as their pages show them. All are read only.

use tauri::State;

use crate::{
    analysis::daily::{DailyKind, DayView, MonthView, TrendSpan, TrendView, WeekView},
    db::{
        Db,
        daily_values::{self, DailyValuesInfo},
    },
    error::AppResult,
};

#[tauri::command(async)]
pub fn daily_values_info(db: State<'_, Db>) -> AppResult<DailyValuesInfo> {
    daily_values::info(&*db.conn()?)
}

#[tauri::command(async)]
pub fn daily_values_day(db: State<'_, Db>, day: String) -> AppResult<Option<DayView>> {
    daily_values::day(&*db.conn()?, &day)
}

/// The week `day` is in.
#[tauri::command(async)]
pub fn daily_values_week(db: State<'_, Db>, day: String) -> AppResult<Option<WeekView>> {
    daily_values::week(&*db.conn()?, &day)
}

/// The month `day` is in.
#[tauri::command(async)]
pub fn daily_values_month(
    db: State<'_, Db>,
    kind: DailyKind,
    day: String,
) -> AppResult<Option<MonthView>> {
    daily_values::month(&*db.conn()?, kind, &day)
}

#[tauri::command(async)]
pub fn daily_values_trend(
    db: State<'_, Db>,
    kind: DailyKind,
    span: TrendSpan,
) -> AppResult<Option<TrendView>> {
    daily_values::trend(&*db.conn()?, kind, span)
}

#[tauri::command(async)]
pub fn delete_daily_values(db: State<'_, Db>) -> AppResult<()> {
    daily_values::delete(&mut *db.conn()?)
}
