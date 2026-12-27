//! Windows of their own for activities, beside the main window.

use rusqlite::OptionalExtension;
use tauri::{
    AppHandle, Manager, Runtime, State, WebviewUrl, WebviewWindow, WebviewWindowBuilder,
    utils::config::WindowConfig,
};

use crate::{
    db::Db,
    error::{AppError, AppResult},
};

pub const MAIN_WINDOW: &str = "main";

/// Opens an activity in a window of its own, or brings the one it has to the front. `async`, as
/// making a window within a plain command locks up on Windows.
#[tauri::command]
pub async fn open_activity_window(
    app: AppHandle,
    db: State<'_, Db>,
    id: i64,
) -> Result<(), AppError> {
    open(&app, &db, id)?;
    Ok(())
}

fn open<R: Runtime>(app: &AppHandle<R>, db: &Db, id: i64) -> AppResult<WebviewWindow<R>> {
    let title: Option<Option<String>> = db
        .conn()?
        .query_row("SELECT title FROM activities WHERE id = ?1", [id], |row| {
            row.get(0)
        })
        .optional()?;
    let title = title.ok_or_else(|| AppError::NotFound(format!("activity {id}")))?;
    let label = format!("activity-{id}");
    if let Some(window) = app.get_webview_window(&label) {
        bring_to_front(&window);
        return Ok(window);
    }
    let main = app.config().app.windows.first().cloned();
    let config = config_of(main.unwrap_or_default(), label, id, title);
    WebviewWindowBuilder::from_config(app, &config)
        .and_then(WebviewWindowBuilder::build)
        .map_err(|e| AppError::Invalid(e.to_string()))
}

/// Everything but its name and its page as the main window: size, title bar and colour.
fn config_of(main: WindowConfig, label: String, id: i64, title: Option<String>) -> WindowConfig {
    WindowConfig {
        label,
        url: WebviewUrl::App(format!("index.html?activity={id}").into()),
        title: title
            .filter(|title| !title.trim().is_empty())
            .unwrap_or_else(|| main.title.clone()),
        ..main
    }
}

fn bring_to_front<R: Runtime>(window: &WebviewWindow<R>) {
    let _ = window.unminimize();
    let _ = window.set_focus();
}

/// What the menu opens is shown in the main window, which another one may lie over.
pub fn show_main<R: Runtime>(app: &AppHandle<R>) {
    if let Some(window) = app.get_webview_window(MAIN_WINDOW) {
        bring_to_front(&window);
    }
}

/// The app ends with its main window: the others are asked to close, which one with unsaved
/// changes may still refuse.
pub fn close_others<R: Runtime>(app: &AppHandle<R>) {
    for (label, window) in app.webview_windows() {
        if label != MAIN_WINDOW {
            let _ = window.close();
        }
    }
}

// Without the mock app on Windows, see Cargo.toml.
#[cfg(all(test, not(windows)))]
mod tests {
    use super::*;
    use crate::db::activities::tests::insert_activity;

    #[test]
    fn an_activity_has_one_window() {
        let db = Db::open_in_memory().unwrap();
        for id in [1, 2] {
            insert_activity(&db.conn().unwrap(), id, "Running", 1_000, 5.0, "x");
        }
        let app = tauri::test::mock_app();
        let window = open(app.handle(), &db, 1).unwrap();
        assert_eq!(window.label(), "activity-1");
        assert_eq!(window.url().unwrap().query(), Some("activity=1"));

        open(app.handle(), &db, 1).unwrap();
        assert_eq!(app.webview_windows().len(), 1);
        open(app.handle(), &db, 2).unwrap();
        assert_eq!(app.webview_windows().len(), 2);
        // Deleted meanwhile.
        assert!(open(app.handle(), &db, 3).is_err());
        assert_eq!(app.webview_windows().len(), 2);
    }

    #[test]
    fn it_is_a_window_like_the_main_one_with_the_title_of_the_activity() {
        let config = |title: Option<&str>| {
            let main = WindowConfig {
                title: "RunningMate".into(),
                width: 1280.0,
                ..Default::default()
            };
            config_of(main, "activity-1".into(), 1, title.map(Into::into))
        };
        assert_eq!(config(Some("Morning run")).title, "Morning run");
        assert_eq!(config(Some("Morning run")).width, 1280.0);
        assert_eq!(config(Some(" ")).title, "RunningMate");
        assert_eq!(config(None).title, "RunningMate");
    }
}
