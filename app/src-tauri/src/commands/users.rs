use tauri::State;

use crate::{
    db::{
        Db,
        users::{
            self, Equipment, EquipmentKind, HeartRatesInput, User, UserInput, ZoneMethod,
            ZonesInput, ZonesPreview,
        },
    },
    error::AppResult,
};

#[tauri::command(async)]
pub fn get_user(db: State<'_, Db>) -> AppResult<Option<User>> {
    users::get(&*db.conn()?)
}

#[tauri::command(async)]
pub fn save_user(db: State<'_, Db>, input: UserInput) -> AppResult<User> {
    users::save(&*db.conn()?, &input)
}

#[tauri::command(async)]
pub fn save_heart_rate_zones(db: State<'_, Db>, input: ZonesInput) -> AppResult<User> {
    users::save_zones(&*db.conn()?, &input)
}

/// Saves the heart rates and VO2max without touching the zones.
#[tauri::command(async)]
pub fn save_heart_rates(db: State<'_, Db>, input: HeartRatesInput) -> AppResult<User> {
    users::save_heart_rates(&*db.conn()?, &input)
}

/// What `method` would give with these heart rates and custom bounds, for the zones form to show
/// before it is saved.
#[tauri::command(async)]
pub fn preview_heart_rate_zones(
    db: State<'_, Db>,
    method: ZoneMethod,
    hr_min: Option<i64>,
    hr_max: Option<i64>,
    zones: Option<[i64; 5]>,
) -> AppResult<ZonesPreview> {
    users::preview_zones(&*db.conn()?, method, hr_min, hr_max, zones)
}

#[tauri::command(async)]
pub fn list_equipment(db: State<'_, Db>, kind: EquipmentKind) -> AppResult<Vec<Equipment>> {
    users::list_equipment(&*db.conn()?, kind)
}

#[tauri::command(async)]
pub fn add_equipment(
    db: State<'_, Db>,
    kind: EquipmentKind,
    name: String,
    weight: Option<f64>,
    in_use: bool,
) -> AppResult<Vec<Equipment>> {
    let conn = db.conn()?;
    users::add_equipment(&conn, kind, &name, weight, in_use)?;
    users::list_equipment(&conn, kind)
}

#[tauri::command(async)]
pub fn update_equipment(
    db: State<'_, Db>,
    kind: EquipmentKind,
    id: i64,
    name: String,
    weight: Option<f64>,
    in_use: bool,
) -> AppResult<Vec<Equipment>> {
    let conn = db.conn()?;
    users::update_equipment(&conn, kind, id, &name, weight, in_use)?;
    users::list_equipment(&conn, kind)
}

#[tauri::command(async)]
pub fn delete_equipment(
    db: State<'_, Db>,
    kind: EquipmentKind,
    id: i64,
) -> AppResult<Vec<Equipment>> {
    let mut conn = db.conn()?;
    users::delete_equipment(&mut conn, kind, id)?;
    users::list_equipment(&conn, kind)
}

#[cfg(test)]
mod tests {
    // Without the mock app on Windows, see Cargo.toml.
    #[cfg(not(windows))]
    #[test]
    fn previews_the_heart_rates_and_bounds_of_the_form() {
        use tauri::Manager;

        use super::*;
        use crate::db::users::ZoneBounds;

        let app = tauri::test::mock_app();
        app.manage(Db::open_in_memory().unwrap());
        app.state::<Db>()
            .conn()
            .unwrap()
            .execute("INSERT INTO users (hr_min, hr_max) VALUES (50, 185)", [])
            .unwrap();
        let upper = [110, 130, 150, 165, 185];
        let preview = preview_heart_rate_zones(
            app.state::<Db>(),
            ZoneMethod::Custom,
            Some(70),
            Some(190),
            Some(upper),
        )
        .unwrap();
        assert_eq!((preview.range.min, preview.range.max), (70, 190));
        assert_eq!(preview.zones, Some(ZoneBounds { floor: 70, upper }));
    }
}
