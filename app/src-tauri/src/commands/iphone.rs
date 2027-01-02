//! The "iPhone" entry of the Sync dialog, see [`crate::iphone`].

use std::path::{Path, PathBuf};

use tauri::{AppHandle, Emitter, Manager, State};

use super::{import, repair};
use crate::{
    db::Db,
    error::AppResult,
    importer::WeatherPoint,
    iphone::{Host, IphoneStatus, IphoneSyncProgress, Service},
    settings,
};

/// How far the sync of the iPhone is, or `null` once it has ended.
const SYNC_EVENT: &str = "iphone://sync";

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

    fn syncing(&self, progress: Option<&IphoneSyncProgress>) {
        let _ = self.app.emit(SYNC_EVENT, progress);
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

/// Asks the paired iPhone for a sync, which begins when the app is open there.
#[tauri::command(async)]
pub fn iphone_request_sync(service: State<'_, Service>) -> AppResult<()> {
    service.request_sync()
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
