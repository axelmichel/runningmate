mod activity_type;
mod ai;
mod analysis;
mod commands;
mod db;
mod error;
mod garmin;
mod importer;
mod iphone;
mod media_files;
mod menu;
mod nominatim;
mod open_meteo;
mod osm_routing;
mod paths;
mod photo_shrink;
mod photos_library;
mod photos_picker;
mod settings;
mod share;
mod storage;
mod sync;
mod training;

use std::{
    fs,
    path::Path,
    sync::{
        Mutex,
        mpsc::{self, Sender},
    },
    thread,
    time::Duration,
};

use tauri::{AppHandle, Emitter, Manager, RunEvent, Runtime, Window, WindowEvent};

use crate::{
    db::{Db, new_activities},
    error::AppResult,
};

/// Tells the frontend that activities or goals were added, changed or deleted, or the user's
/// details changed.
const DATA_CHANGED_EVENT: &str = "data://changed";
/// Changes closer together than this are reported as one; longer than the pause between two
/// place name lookups, so catching those up doesn't reload every second.
const CHANGES_QUIET: Duration = Duration::from_secs(2);
/// Changes that keep coming (a long import) are reported this often.
const CHANGES_LONGEST: Duration = Duration::from_secs(5);

/// Opens (and migrates) the database at `path`, hands it to the app and reports its changes
/// from then on.
fn open_database<R: Runtime>(app: &impl Manager<R>, path: &Path) -> AppResult<()> {
    let db = Db::open(path)?;
    new_activities::come_back(&mut *db.conn()?, now(), true)?;
    let handle = app.app_handle().clone();
    let report = db::changes::coalesce(CHANGES_QUIET, CHANGES_LONGEST, move || {
        let _ = handle.emit(DATA_CHANGED_EVENT, ());
    });
    db::changes::watch(&mut *db.conn()?, report)?;
    app.manage(db);
    Ok(())
}

fn now() -> i64 {
    chrono::Utc::now().timestamp()
}

/// Notes when the app is used and when not, which decides what is new. One at a time and off the
/// main thread, as an import can keep the database busy.
struct Presence(Mutex<Sender<(bool, i64)>>);

impl Presence {
    fn new<R: Runtime>(app: AppHandle<R>) -> Self {
        let (sender, receiver) = mpsc::channel();
        thread::spawn(move || {
            while let Ok((is_used, now)) = receiver.recv() {
                if let Err(e) = note_presence(&app, is_used, now) {
                    eprintln!("noting whether the app is used failed: {e}");
                }
            }
        });
        Self(Mutex::new(sender))
    }
}

fn note_presence<R: Runtime>(app: &AppHandle<R>, is_used: bool, now: i64) -> AppResult<()> {
    let db = app.state::<Db>();
    if !is_used {
        return new_activities::leave(&mut *db.conn()?, now);
    }
    if new_activities::come_back(&mut *db.conn()?, now, false)? {
        // What was new no longer is, and it may be another day.
        let _ = app.emit(DATA_CHANGED_EVENT, ());
    }
    Ok(())
}

fn on_window_event<R: Runtime>(window: &Window<R>, event: &WindowEvent) {
    if let WindowEvent::Destroyed = event
        && window.label() == commands::windows::MAIN_WINDOW
    {
        commands::windows::close_others(window.app_handle());
    }
    if let WindowEvent::Focused(is_used) = event
        && let Ok(sender) = window.state::<Presence>().0.lock()
    {
        let _ = sender.send((*is_used, now()));
    }
}

fn on_run_event<R: Runtime>(app: &AppHandle<R>, event: RunEvent) {
    if let RunEvent::Exit = event
        && let Err(e) = note_presence(app, false, now())
    {
        eprintln!("noting the end of the app failed: {e}");
    }
}

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .plugin(tauri_plugin_opener::init())
        .plugin(tauri_plugin_dialog::init())
        .setup(|app| {
            let data_dir = paths::data_dir()?;
            fs::create_dir_all(&data_dir)?;
            open_database(app, &data_dir.join(db::DB_FILE_NAME))?;
            app.manage(Presence::new(app.handle().clone()));
            let handle = app.handle().clone();
            tauri::async_runtime::spawn_blocking(move || {
                commands::import::apply_data_fixes(&handle);
                // Place names still missing, e.g. of activities from before the lookup.
                commands::locations::locate_later(&handle);
            });
            app.manage(commands::garmin::PendingGarminSignIn::default());
            app.manage(commands::import::ImportCancel::default());
            app.manage(ai::AiQueue::default());
            app.manage(iphone::Service::new(commands::iphone::AppHost {
                app: app.handle().clone(),
                data_dir,
            }));
            let handle = app.handle().clone();
            tauri::async_runtime::spawn(async move {
                if let Err(e) = handle.state::<iphone::Service>().resume() {
                    eprintln!("starting the service for the iPhone failed: {e}");
                }
            });
            menu::install(app)?;
            // Lets the webview load track images and media from the data folder.
            app.asset_protocol_scope()
                .allow_directory(paths::data_dir()?, true)?;
            Ok(())
        })
        .on_window_event(on_window_event)
        .invoke_handler(tauri::generate_handler![
            commands::app::app_info,
            commands::windows::open_activity_window,
            commands::activities::list_activities,
            commands::activities::activity_summary,
            commands::activities::route_heatmap,
            commands::share::map_tile,
            commands::share::read_image,
            commands::share::save_share_image,
            commands::share::share_image,
            commands::activities::get_activity,
            commands::activities::similar_activities,
            commands::activities::update_activity,
            commands::activities::set_activity_equipment,
            commands::activities::delete_activity,
            commands::activities::activity_type_details,
            commands::activities::list_media,
            commands::activities::new_activities,
            commands::activities::recent_photos,
            commands::activities::gallery_media,
            commands::activities::add_media,
            commands::activities::add_media_from_photos,
            commands::activities::photos_access,
            commands::activities::request_photos_access,
            commands::activities::activity_photos,
            commands::activities::library_photo_thumbnail,
            commands::activities::add_library_photos,
            commands::activities::delete_media,
            commands::activities::photos_to_shrink,
            commands::activities::shrink_photos,
            commands::activities::get_weather,
            commands::activities::activity_best_performances,
            commands::activities::top_best_performances,
            commands::users::get_user,
            commands::users::save_user,
            commands::users::save_heart_rate_zones,
            commands::users::suggested_heart_rate_zones,
            commands::users::preview_heart_rate_zones,
            commands::users::list_equipment,
            commands::users::add_equipment,
            commands::users::set_equipment_in_use,
            commands::users::delete_equipment,
            commands::analysis::activity_series,
            commands::analysis::activity_segments,
            commands::analysis::activity_heart_rate_zones,
            commands::analysis::activity_effect_score,
            commands::analysis::activity_training_effect,
            commands::analysis::fitness_trend,
            commands::analysis::heart_rate_trend,
            commands::analysis::health_report,
            commands::garmin::garmin_status,
            commands::garmin::garmin_sign_in,
            commands::garmin::garmin_submit_code,
            commands::garmin::garmin_sign_out,
            commands::garmin::garmin_sync,
            commands::garmin::garmin_export_candidates,
            commands::garmin::garmin_upload,
            commands::garmin::activity_links,
            commands::iphone::iphone_status,
            commands::iphone::iphone_switch,
            commands::iphone::iphone_enter_code,
            commands::iphone::iphone_disconnect,
            commands::daily_values::daily_values_info,
            commands::daily_values::daily_values_day,
            commands::daily_values::daily_values_week,
            commands::daily_values::daily_values_month,
            commands::daily_values::daily_values_trend,
            commands::daily_values::delete_daily_values,
            commands::import::import_files,
            commands::import::cancel_import,
            commands::import::reimport_activity,
            commands::import::export_route_image,
            commands::import::folder_sync_status,
            commands::import::set_sync_folder,
            commands::import::sync_folder,
            commands::repair::activity_fix_source,
            commands::repair::apply_activity_fix,
            commands::repair::apply_sample_fix,
            commands::repair::revert_activity_fix,
            commands::repair::pending_routes,
            commands::repair::pending_fix_source,
            commands::repair::apply_pending_fix,
            commands::repair::discard_pending_route,
            commands::repair::route_along_paths,
            commands::segments::create_segment,
            commands::segments::list_segments,
            commands::segments::get_segment,
            commands::segments::rename_segment,
            commands::segments::delete_segment,
            commands::segments::activity_segment_efforts,
            commands::goals::goal_progress,
            commands::goals::create_goal,
            commands::goals::update_goal,
            commands::goals::archive_goal,
            commands::goals::delete_goal,
            commands::goals::activity_goal_hits,
            commands::training::training_baseline,
            commands::training::preview_training_plan,
            commands::training::create_training_plan,
            commands::training::training_plans,
            commands::training::training_plan,
            commands::training::rename_training_plan,
            commands::training::adapt_training_plan,
            commands::training::archive_training_plan,
            commands::training::delete_training_plan,
            commands::training::update_training_session,
            commands::training::add_training_session,
            commands::training::delete_training_session,
            commands::training::skip_training_session,
            commands::training::link_training_session,
            commands::training::training_link_candidates,
            commands::training::training_sessions_between,
            commands::training::activity_training_session,
            commands::ai::ai_models,
            commands::ai::get_ai_summary,
            commands::ai::generate_ai_summary,
            commands::ai::get_training_note,
            commands::ai::generate_training_note,
            commands::settings::get_settings,
            commands::settings::save_settings,
            commands::settings::storage_info,
        ])
        .build(tauri::generate_context!())
        .expect("error while running tauri application")
        .run(on_run_event);
}

#[cfg(test)]
mod tests {
    use super::*;

    // Without the mock app on Windows, see Cargo.toml.
    #[cfg(not(windows))]
    #[test]
    fn changes_to_the_opened_database_reach_the_frontend_once() {
        use std::sync::mpsc;

        use tauri::{Listener, Manager};

        let dir = tempfile::tempdir().unwrap();
        let app = tauri::test::mock_app();
        let (sender, events) = mpsc::channel();
        app.listen(DATA_CHANGED_EVENT, move |_| sender.send(()).unwrap());
        open_database(&app, &dir.path().join(db::DB_FILE_NAME)).unwrap();

        let db = app.state::<Db>();
        for id in [1, 2, 3] {
            db::activities::tests::insert_activity(
                &db.conn().unwrap(),
                id,
                "Running",
                1_746_500_000,
                5.0,
                "x",
            );
        }
        events.recv_timeout(CHANGES_LONGEST * 2).unwrap();
        assert!(events.recv_timeout(CHANGES_QUIET * 2).is_err());
    }

    // Without the mock app on Windows, see Cargo.toml.
    #[cfg(not(windows))]
    #[test]
    fn what_is_new_follows_the_use_of_the_window() {
        use tauri::Listener;

        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join(db::DB_FILE_NAME);
        let add = |db: &Db, id| {
            let conn = db.conn().unwrap();
            db::activities::tests::insert_activity(&conn, id, "Running", 1_000, 5.0, "x");
        };
        // An hour passes by moving back when the app was left.
        let an_hour_passes = |db: &Db| {
            let sql = "UPDATE app_openings SET left_at = left_at - 3600";
            assert_eq!(db.conn().unwrap().execute(sql, []).unwrap(), 1);
        };
        let left_at = |db: &Db| -> Option<i64> {
            let sql = "SELECT left_at FROM app_openings";
            db.conn().unwrap().query_row(sql, [], |r| r.get(0)).unwrap()
        };
        let new = |db: &Db| new_activities::list(&db.conn().unwrap()).unwrap();
        let wait_until = |done: &dyn Fn() -> bool| {
            for _ in 0..500 {
                if done() {
                    return;
                }
                thread::sleep(Duration::from_millis(10));
            }
            panic!("the presence was not noted");
        };
        add(&Db::open(&path).unwrap(), 1);

        let app = tauri::test::mock_app();
        open_database(&app, &path).unwrap();
        app.manage(Presence::new(app.handle().clone()));
        let window = tauri::WebviewWindowBuilder::new(&app, "main", Default::default())
            .build()
            .unwrap();
        let focus = |is_used| {
            on_window_event(&window.as_ref().window(), &WindowEvent::Focused(is_used));
        };
        let db = app.state::<Db>();
        add(&db, 2);
        assert_eq!(new(&db), [2]);

        let (sender, events) = mpsc::channel();
        app.listen(DATA_CHANGED_EVENT, move |_| sender.send(()).unwrap());
        focus(false);
        wait_until(&|| left_at(&db).is_some());
        add(&db, 3);
        // That of the added activities, before that of the opening.
        events.recv_timeout(CHANGES_LONGEST * 2).unwrap();
        an_hour_passes(&db);
        focus(true);
        wait_until(&|| left_at(&db).is_none());
        assert_eq!(new(&db), [3]);
        events.recv_timeout(CHANGES_LONGEST * 2).unwrap();

        // Ended while in use, and started again.
        on_run_event(app.handle(), RunEvent::Exit);
        assert!(left_at(&db).is_some());
        an_hour_passes(&db);
        let again = tauri::test::mock_app();
        open_database(&again, &path).unwrap();
        assert_eq!(new(&again.state::<Db>()), Vec::<i64>::new());
    }

    // Without the mock app on Windows, see Cargo.toml.
    #[cfg(not(windows))]
    #[test]
    fn the_windows_of_activities_close_with_the_main_one() {
        let app = tauri::test::mock_app();
        for label in ["main", "activity-1", "activity-2"] {
            tauri::WebviewWindowBuilder::new(&app, label, Default::default())
                .build()
                .unwrap();
        }
        let (sender, asked) = mpsc::channel();
        app.run(move |app, event| match event {
            RunEvent::Ready => {
                let window = |label| app.get_webview_window(label).unwrap().as_ref().window();
                // That of an activity takes no other along.
                on_window_event(&window("activity-1"), &WindowEvent::Destroyed);
                sender.send("main".to_string()).unwrap();
                on_window_event(&window("main"), &WindowEvent::Destroyed);
                window("main").destroy().unwrap();
            }
            RunEvent::WindowEvent {
                label,
                event: WindowEvent::CloseRequested { .. },
                ..
            } => sender.send(label).unwrap(),
            _ => {}
        });
        let mut asked: Vec<_> = asked.iter().collect();
        assert_eq!(asked.remove(0), "main");
        asked.sort_unstable();
        assert_eq!(asked, ["activity-1", "activity-2"]);
    }

    #[test]
    fn data_dir_defaults_to_home() {
        if std::env::var_os(paths::DATA_DIR_ENV).is_some() {
            return;
        }
        let dir = paths::data_dir().unwrap();
        assert!(dir.ends_with("RunningData"));
        assert_eq!(dir.parent(), dirs::home_dir().as_deref());
    }
}
