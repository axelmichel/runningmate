//! Native menu. App-specific items are sent to the frontend as `menu`
//! events carrying the item id; the standard items are handled by the OS. The menu is rebuilt
//! in the app language whenever the language setting changes.

use tauri::{
    App, AppHandle, Emitter, Manager, Runtime,
    menu::{Menu, MenuBuilder, MenuEvent, MenuItemBuilder, SubmenuBuilder},
};
use tauri_plugin_opener::OpenerExt;

use crate::{commands::windows, settings};

pub const MENU_EVENT: &str = "menu";
const HELP_URL: &str = "https://axelmichel.github.io/runningmate/";

/// The items sent to the frontend, with their shortcuts. `app/src/components/navigation.ts` shows the
/// shortcuts of the pages in the sidebar.
const APP_ITEMS: [(&str, Option<&str>); 15] = [
    ("about", None),
    ("settings", Some("CmdOrCtrl+,")),
    ("user", None),
    ("sync", Some("CmdOrCtrl+O")),
    ("search", Some("CmdOrCtrl+F")),
    ("current-period", Some("CmdOrCtrl+T")),
    ("calendar", Some("CmdOrCtrl+Shift+D")),
    ("daily-values", Some("CmdOrCtrl+Shift+V")),
    ("goals", Some("CmdOrCtrl+Shift+O")),
    ("training", Some("CmdOrCtrl+Shift+T")),
    ("segments", Some("CmdOrCtrl+Shift+G")),
    ("health", Some("CmdOrCtrl+Shift+H")),
    ("heatmap", Some("CmdOrCtrl+Shift+M")),
    ("gallery", Some("CmdOrCtrl+Shift+P")),
    ("compare", Some("CmdOrCtrl+Shift+C")),
];

/// The ID and shortcut of an app item, by its ID.
fn app_item(id: &str) -> Option<(&'static str, Option<&'static str>)> {
    APP_ITEMS.into_iter().find(|(item, _)| *item == id)
}

/// Menu texts in one language.
struct Labels {
    about: &'static str,
    settings: &'static str,
    user: &'static str,
    services: &'static str,
    hide: &'static str,
    hide_others: &'static str,
    show_all: &'static str,
    quit: &'static str,
    file: &'static str,
    connections: &'static str,
    close_window: &'static str,
    edit: &'static str,
    undo: &'static str,
    redo: &'static str,
    cut: &'static str,
    copy: &'static str,
    paste: &'static str,
    select_all: &'static str,
    view: &'static str,
    search: &'static str,
    current_period: &'static str,
    activities: &'static str,
    daily_values: &'static str,
    goals: &'static str,
    training: &'static str,
    routes: &'static str,
    fitness: &'static str,
    heatmap: &'static str,
    gallery: &'static str,
    compare: &'static str,
    fullscreen: &'static str,
    window: &'static str,
    minimize: &'static str,
    zoom: &'static str,
    help: &'static str,
    help_item: &'static str,
}

const EN: Labels = Labels {
    about: "About RunningMate",
    settings: "Settings…",
    user: "User Profile…",
    services: "Services",
    hide: "Hide RunningMate",
    hide_others: "Hide Others",
    show_all: "Show All",
    quit: "Quit RunningMate",
    file: "File",
    connections: "Connections…",
    close_window: "Close Window",
    edit: "Edit",
    undo: "Undo",
    redo: "Redo",
    cut: "Cut",
    copy: "Copy",
    paste: "Paste",
    select_all: "Select All",
    view: "View",
    search: "Search",
    current_period: "Current Period",
    activities: "Activities",
    daily_values: "Daily Values",
    goals: "Goals",
    training: "Training",
    routes: "Routes",
    fitness: "Fitness",
    heatmap: "Heatmap",
    gallery: "Gallery",
    compare: "Compare",
    fullscreen: "Enter Full Screen",
    window: "Window",
    minimize: "Minimize",
    zoom: "Zoom",
    help: "Help",
    help_item: "RunningMate Help",
};

const DE: Labels = Labels {
    about: "Über RunningMate",
    settings: "Einstellungen…",
    user: "Benutzerprofil…",
    services: "Dienste",
    hide: "RunningMate ausblenden",
    hide_others: "Andere ausblenden",
    show_all: "Alle einblenden",
    quit: "RunningMate beenden",
    file: "Ablage",
    connections: "Verbindungen…",
    close_window: "Fenster schließen",
    edit: "Bearbeiten",
    undo: "Widerrufen",
    redo: "Wiederholen",
    cut: "Ausschneiden",
    copy: "Kopieren",
    paste: "Einsetzen",
    select_all: "Alles auswählen",
    view: "Darstellung",
    search: "Suchen",
    current_period: "Aktueller Zeitraum",
    activities: "Aktivitäten",
    daily_values: "Tageswerte",
    goals: "Ziele",
    training: "Training",
    routes: "Strecken",
    fitness: "Fitness",
    heatmap: "Heatmap",
    gallery: "Galerie",
    compare: "Vergleichen",
    fullscreen: "Vollbildmodus",
    window: "Fenster",
    minimize: "Im Dock ablegen",
    zoom: "Zoomen",
    help: "Hilfe",
    help_item: "RunningMate-Hilfe",
};

const FR: Labels = Labels {
    about: "À propos de RunningMate",
    settings: "Réglages…",
    user: "Profil utilisateur…",
    services: "Services",
    hide: "Masquer RunningMate",
    hide_others: "Masquer les autres",
    show_all: "Tout afficher",
    quit: "Quitter RunningMate",
    file: "Fichier",
    connections: "Connexions…",
    close_window: "Fermer la fenêtre",
    edit: "Édition",
    undo: "Annuler",
    redo: "Rétablir",
    cut: "Couper",
    copy: "Copier",
    paste: "Coller",
    select_all: "Tout sélectionner",
    view: "Présentation",
    search: "Rechercher",
    current_period: "Période actuelle",
    activities: "Activités",
    daily_values: "Valeurs du jour",
    goals: "Objectifs",
    training: "Entraînement",
    routes: "Parcours",
    fitness: "Condition",
    heatmap: "Carte de chaleur",
    gallery: "Galerie",
    compare: "Comparer",
    fullscreen: "Activer le mode plein écran",
    window: "Fenêtre",
    minimize: "Placer dans le Dock",
    zoom: "Réduire/agrandir",
    help: "Aide",
    help_item: "Aide RunningMate",
};

fn labels(language: &str) -> &'static Labels {
    match language {
        "de" => &DE,
        "fr" => &FR,
        _ => &EN,
    }
}

fn build<R: Runtime, M: Manager<R>>(manager: &M, language: &str) -> tauri::Result<Menu<R>> {
    let l = labels(language);
    let with_shortcut = |id: &str, text: &str, accelerator: Option<&str>| {
        let builder = MenuItemBuilder::with_id(id, text);
        match accelerator {
            Some(a) => builder.accelerator(a).build(manager),
            None => builder.build(manager),
        }
    };
    let item = |id: &str, text: &str| {
        with_shortcut(
            id,
            text,
            app_item(id).and_then(|(_, accelerator)| accelerator),
        )
    };
    let about = item("about", l.about)?;
    let settings = item("settings", l.settings)?;
    let user = item("user", l.user)?;
    // One entry for every way of getting activities in or out (see the Connections dialog).
    let connections = item("sync", l.connections)?;
    let search = item("search", l.search)?;
    let current_period = item("current-period", l.current_period)?;
    let activities = item("calendar", l.activities)?;
    let daily_values = item("daily-values", l.daily_values)?;
    let goals = item("goals", l.goals)?;
    let training = item("training", l.training)?;
    let routes = item("segments", l.routes)?;
    let fitness = item("health", l.fitness)?;
    let heatmap = item("heatmap", l.heatmap)?;
    let gallery = item("gallery", l.gallery)?;
    let compare = item("compare", l.compare)?;
    let help = with_shortcut("help", l.help_item, Some("F1"))?;

    let app_menu = SubmenuBuilder::new(manager, "RunningMate")
        // Opens the app's own About dialog with the RunningMate logo.
        .item(&about)
        .separator()
        .item(&settings)
        .item(&user)
        .separator()
        .services_with_text(l.services)
        .separator()
        .hide_with_text(l.hide)
        .hide_others_with_text(l.hide_others)
        .show_all_with_text(l.show_all)
        .separator()
        .quit_with_text(l.quit)
        .build()?;
    let file = SubmenuBuilder::new(manager, l.file)
        .item(&connections)
        .separator()
        .close_window_with_text(l.close_window)
        .build()?;
    // Without an Edit menu, copy and paste stop working in text fields on macOS.
    let edit = SubmenuBuilder::new(manager, l.edit)
        .undo_with_text(l.undo)
        .redo_with_text(l.redo)
        .separator()
        .cut_with_text(l.cut)
        .copy_with_text(l.copy)
        .paste_with_text(l.paste)
        .select_all_with_text(l.select_all)
        .build()?;
    let view = SubmenuBuilder::new(manager, l.view)
        .item(&search)
        .item(&current_period)
        .separator()
        .item(&activities)
        .item(&daily_values)
        .separator()
        .item(&goals)
        .item(&training)
        .item(&routes)
        .separator()
        .item(&fitness)
        .item(&heatmap)
        .item(&gallery)
        .item(&compare)
        .separator()
        .fullscreen_with_text(l.fullscreen)
        .build()?;
    let window = SubmenuBuilder::new(manager, l.window)
        .minimize_with_text(l.minimize)
        .maximize_with_text(l.zoom)
        .build()?;
    let help_menu = SubmenuBuilder::new(manager, l.help).item(&help).build()?;

    MenuBuilder::new(manager)
        .items(&[&app_menu, &file, &edit, &view, &window, &help_menu])
        .build()
}

pub fn install<R: Runtime>(app: &App<R>) -> tauri::Result<()> {
    let language = settings::load().map(|s| s.language).unwrap_or_default();
    app.set_menu(build(app, &language)?)?;
    app.on_menu_event(handle);
    Ok(())
}

/// Rebuilds the menu after the language setting changed.
pub fn set_language<R: Runtime>(app: &AppHandle<R>, language: &str) -> tauri::Result<()> {
    app.set_menu(build(app, language)?)?;
    Ok(())
}

fn handle<R: Runtime>(app: &AppHandle<R>, event: MenuEvent) {
    let id = event.id().as_ref();
    if id == "help" {
        let _ = app.opener().open_url(HELP_URL, None::<&str>);
    } else if let Some((id, _)) = app_item(id) {
        windows::show_main(app);
        let _ = app.emit(MENU_EVENT, id);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_menu_follows_the_language() {
        for (language, settings, edit) in [
            ("en", "Settings…", "Edit"),
            ("de", "Einstellungen…", "Bearbeiten"),
            ("fr", "Réglages…", "Édition"),
            ("it", "Settings…", "Edit"),
        ] {
            assert_eq!(labels(language).settings, settings);
            assert_eq!(labels(language).edit, edit);
        }
    }

    #[test]
    fn no_shortcut_is_taken_twice() {
        let mut shortcuts: Vec<_> = APP_ITEMS.iter().filter_map(|(_, s)| *s).collect();
        shortcuts.push("F1");
        let all = shortcuts.len();
        shortcuts.sort_unstable();
        shortcuts.dedup();
        assert_eq!(shortcuts.len(), all);
    }

    #[test]
    fn an_app_item_has_its_shortcut() {
        assert_eq!(
            app_item("daily-values"),
            Some(("daily-values", Some("CmdOrCtrl+Shift+V")))
        );
        assert_eq!(app_item("user"), Some(("user", None)));
        // Handled by the OS or opened here.
        assert_eq!(app_item("help"), None);
    }
}
