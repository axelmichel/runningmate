//! The "iPhone" entry of the Sync dialog, see [`crate::iphone`], and the daily values it sent.

use std::path::{Path, PathBuf};

use tauri::{AppHandle, Manager, State};

use super::{import, repair};
use crate::{
    db::{
        Db,
        daily_values::{self, DailyValuesInfo},
    },
    error::AppResult,
    importer::WeatherPoint,
    iphone::{Host, IphoneStatus, Service},
    settings,
};

/// The running app, as the service needs it.
pub struct AppHost {
    pub app: AppHandle,
    pub data_dir: PathBuf,
}

impl Host for AppHost {
    fn db(&self) -> &Db {
        self.app.state::<Db>().inner()
    }

    fn data_dir(&self) -> &Path {
        &self.data_dir
    }

    fn language(&self) -> String {
        settings::load().map(|s| s.language).unwrap_or_default()
    }

    fn imported(&self, activity_id: i64, weather: Option<WeatherPoint>) {
        import::imported(&self.app, activity_id, weather);
    }

    fn replaced(&self, activity_id: i64, weather: Option<WeatherPoint>) {
        if let Err(e) = repair::recomputed(&self.app, self.db(), activity_id, weather) {
            eprintln!("updating an activity from the iPhone failed: {e}");
        }
    }
}

#[tauri::command(async)]
pub fn iphone_status(service: State<'_, Service>) -> AppResult<IphoneStatus> {
    service.status()
}

#[tauri::command(async)]
pub fn iphone_switch(service: State<'_, Service>, on: bool) -> AppResult<()> {
    service.switch(on)
}

/// Enters the code the iPhone shows for the pairing request `request`.
#[tauri::command(async)]
pub fn iphone_enter_code(
    service: State<'_, Service>,
    request: String,
    code: String,
) -> AppResult<()> {
    service.enter_code(&request, &code)
}

#[tauri::command(async)]
pub fn iphone_disconnect(service: State<'_, Service>, delete_daily_values: bool) -> AppResult<()> {
    service.disconnect(delete_daily_values)
}

#[tauri::command(async)]
pub fn daily_values_info(db: State<'_, Db>) -> AppResult<DailyValuesInfo> {
    daily_values::info(&*db.conn()?)
}

#[tauri::command(async)]
pub fn delete_daily_values(db: State<'_, Db>) -> AppResult<()> {
    daily_values::delete(&mut *db.conn()?)
}
