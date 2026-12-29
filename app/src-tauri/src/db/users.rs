//! User profile, heart-rate zones, shoes and bikes.
//! The app has a single user: the first row of `users`.

use std::ops::RangeInclusive;

use chrono::{Datelike, Local, NaiveDate};
use rusqlite::{Connection, OptionalExtension, params};
use serde::{Deserialize, Serialize};
use ts_rs::TS;

use super::{
    daily_values,
    value::{bool_or, opt_f64, opt_i64, opt_string},
};
use crate::{
    analysis::daily::DailyKind,
    error::{AppError, AppResult},
};

/// Format the birthday is stored in and crosses the network as: ISO "YYYY-MM-DD".
const BIRTHDAY_FORMAT: &str = "%Y-%m-%d";

/// Sex for the VO2max comparison tables and the default maximum heart rate, which only exist for men
/// and women.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, TS)]
#[serde(rename_all = "lowercase")]
#[ts(export)]
pub enum Gender {
    Male,
    Female,
}

impl Gender {
    pub(super) fn as_str(self) -> &'static str {
        match self {
            Self::Male => "male",
            Self::Female => "female",
        }
    }

    fn parse(value: &str) -> Option<Self> {
        match value {
            "male" => Some(Self::Male),
            "female" => Some(Self::Female),
            _ => None,
        }
    }
}

/// How the heart-rate zones are set.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub enum ZoneMethod {
    /// The user's own upper bounds (`zone1`–`zone5`).
    #[default]
    Custom,
    /// Shares of the maximum heart rate.
    PercentMax,
    /// Shares of the heart-rate reserve (max − rest) on top of the resting heart rate.
    Karvonen,
}

impl ZoneMethod {
    pub(super) fn as_str(self) -> &'static str {
        match self {
            Self::Custom => "custom",
            Self::PercentMax => "percentMax",
            Self::Karvonen => "karvonen",
        }
    }

    fn parse(value: &str) -> Self {
        match value {
            "percentMax" => Self::PercentMax,
            "karvonen" => Self::Karvonen,
            _ => Self::Custom,
        }
    }
}

/// Effective heart-rate zones: where zone 1 starts and the upper bound of each zone (bpm).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct ZoneBounds {
    #[ts(type = "number")]
    pub floor: i64,
    /// Upper bound of zones 1–5, ascending.
    #[ts(type = "[number, number, number, number, number]")]
    pub upper: [i64; 5],
}

/// Upper bounds of zones 1–5 in percent for the derived methods.
const ZONE_PERCENTS: [i64; 5] = [60, 70, 80, 90, 100];
/// The minimum heart rate without an entered one in percent of the maximum, and where zone 1 starts
/// in the reserve with Karvonen.
const HALF_PERCENT: i64 = 50;

/// What can be entered (bpm), as in `validation.ts` and the iPhone app (`profile/profile.dart`).
const MIN_HEART_RATES: RangeInclusive<i64> = 40..=150;
const MAX_HEART_RATES: RangeInclusive<i64> = 120..=230;
/// A stored maximum below this is a typo rather than a maximum.
const LEAST_MAX_HEART_RATE: i64 = 100;
/// The maximum heart rate as long as neither it nor age and sex are known.
const FALLBACK_MAX_HEART_RATE: i64 = 180;
/// The resting heart rate without a usable one from Apple Health.
const DEFAULT_RESTING_HEART_RATE: i64 = 60;
/// The reserve between resting and maximum heart rate must be at least this wide (bpm).
const MIN_RESERVE: i64 = 20;

/// Where the maximum heart rate comes from.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub enum HeartRangeSource {
    Entered,
    AgeAndSex,
    /// [`FALLBACK_MAX_HEART_RATE`].
    Fallback,
}

/// The heart rates (bpm) the zones and the training effect are based on.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct HeartRange {
    /// Where zone 1 starts; not the resting heart rate.
    #[ts(type = "number")]
    pub min: i64,
    #[ts(type = "number")]
    pub max: i64,
    /// That of `max`: `min` is entered or half of it.
    pub source: HeartRangeSource,
}

/// The range in effect (ADR-0019); the iPhone app has the same rule in `health/heart_range.dart`,
/// and `tests/fixtures/heart_range.expected.json` checks both.
/// - Maximum: the entered one, else by age and sex after Tanaka (men, 208 − 0.7 · age) or Gulati
///   (women, 206 − 0.88 · age), else 180.
/// - Minimum: the entered one if it is below the maximum, else half of the maximum.
pub fn heart_range(
    hr_min: Option<i64>,
    hr_max: Option<i64>,
    age: Option<i64>,
    gender: Option<Gender>,
) -> HeartRange {
    let (max, source) = if let Some(max) = hr_max.filter(|max| *max >= LEAST_MAX_HEART_RATE) {
        (max, HeartRangeSource::Entered)
    } else if let (Some(age), Some(gender)) = (age, gender) {
        // Whole numbers round the same way in both apps.
        let max = match gender {
            Gender::Male => (2080 - 7 * age + 5) / 10,
            Gender::Female => (20600 - 88 * age + 50) / 100,
        };
        (
            max.clamp(*MAX_HEART_RATES.start(), *MAX_HEART_RATES.end()),
            HeartRangeSource::AgeAndSex,
        )
    } else {
        (FALLBACK_MAX_HEART_RATE, HeartRangeSource::Fallback)
    };
    let min = hr_min
        .filter(|min| (1..max).contains(min))
        .unwrap_or(max * HALF_PERCENT / 100);
    HeartRange { min, max, source }
}

/// Where the resting heart rate comes from.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub enum RestingHeartRateSource {
    AppleHealth,
    /// [`DEFAULT_RESTING_HEART_RATE`].
    Default,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct RestingHeartRate {
    #[ts(type = "number")]
    pub bpm: i64,
    pub source: RestingHeartRateSource,
}

/// The resting heart rate in effect: the `measured` one of Apple Health unless it is too close to the
/// maximum, else 60.
pub fn resting_heart_rate(measured: Option<f64>, max: i64) -> RestingHeartRate {
    measured
        .map(|bpm| bpm.round() as i64)
        .filter(|bpm| (1..=max - MIN_RESERVE).contains(bpm))
        .map_or(
            RestingHeartRate {
                bpm: DEFAULT_RESTING_HEART_RATE,
                source: RestingHeartRateSource::Default,
            },
            |bpm| RestingHeartRate {
                bpm,
                source: RestingHeartRateSource::AppleHealth,
            },
        )
}

#[derive(Debug, Clone, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct User {
    #[ts(type = "number")]
    pub id: i64,
    pub name: Option<String>,
    /// kg.
    pub weight: Option<f64>,
    /// cm.
    #[ts(type = "number | null")]
    pub height: Option<i64>,
    /// "YYYY-MM-DD"; `None` for what isn't a day in this format.
    pub birthday: Option<String>,
    /// As entered; see [`heart_range`] for the ones in effect.
    #[ts(type = "number | null")]
    pub hr_min: Option<i64>,
    #[ts(type = "number | null")]
    pub hr_max: Option<i64>,
    pub vo2max: Option<f64>,
    pub gender: Option<Gender>,
    pub zone_method: ZoneMethod,
    /// The user's own upper bounds (bpm) of zones 1–5; `None` until they have been saved.
    /// Kept when another method is chosen, so switching back restores them.
    #[ts(type = "[number, number, number, number, number] | null")]
    pub custom_zones: Option<[i64; 5]>,
    /// The zones in effect for `zone_method` (see [`resolve_zones`]); `None` for `custom` without
    /// saved bounds.
    pub zones: Option<ZoneBounds>,
}

/// The profile as entered; what is missing is stored as empty.
#[derive(Debug, Clone, Default, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct UserInput {
    #[serde(default)]
    #[ts(optional)]
    pub name: Option<String>,
    #[serde(default)]
    #[ts(optional)]
    pub weight: Option<f64>,
    #[serde(default)]
    #[ts(optional, type = "number")]
    pub height: Option<i64>,
    /// "YYYY-MM-DD".
    #[serde(default)]
    #[ts(optional)]
    pub birthday: Option<String>,
    #[serde(default)]
    #[ts(optional)]
    pub gender: Option<Gender>,
}

#[derive(Debug, Clone, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct ZonesInput {
    pub vo2max: f64,
    /// Empty for the default.
    #[ts(type = "number | null")]
    pub hr_min: Option<i64>,
    #[ts(type = "number | null")]
    pub hr_max: Option<i64>,
    pub method: ZoneMethod,
    /// Upper bound (bpm) of zones 1–5, ascending; required for `custom`, kept as they are when
    /// missing for the other methods.
    #[serde(default)]
    #[ts(optional, type = "[number, number, number, number, number] | null")]
    pub zones: Option<[i64; 5]>,
}

/// The heart rates and VO2max as entered; what is missing is stored as empty.
#[derive(Debug, Clone, Default, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct HeartRatesInput {
    pub vo2max: Option<f64>,
    #[ts(type = "number | null")]
    pub hr_min: Option<i64>,
    #[ts(type = "number | null")]
    pub hr_max: Option<i64>,
}

impl User {
    /// Age in whole years on `day`, only ever from the birthday.
    pub fn age_on(&self, day: NaiveDate) -> Option<i64> {
        self.birthday.as_deref().and_then(|b| age_on(b, day))
    }
}

fn parse_birthday(birthday: &str) -> Option<NaiveDate> {
    NaiveDate::parse_from_str(birthday.trim(), BIRTHDAY_FORMAT).ok()
}

fn birthday_text(born: NaiveDate) -> String {
    born.format(BIRTHDAY_FORMAT).to_string()
}

/// Age in whole years on `today` for a "YYYY-MM-DD" birthday.
pub fn age_on(birthday: &str, today: NaiveDate) -> Option<i64> {
    let born = parse_birthday(birthday)?;
    let mut age = today.year() - born.year();
    if (today.month(), today.day()) < (born.month(), born.day()) {
        age -= 1;
    }
    (age >= 0).then_some(i64::from(age))
}

/// Zones that end at `ZONE_PERCENTS` of the range from `base` up to `max`, rounded down.
fn upper_bounds(base: i64, max: i64) -> [i64; 5] {
    ZONE_PERCENTS.map(|percent| base + (max - base) * percent / 100)
}

/// The zones in effect, the one place every consumer gets them from (via [`get`] or [`zones`]):
/// - `Custom`: the saved bounds, `None` without any.
/// - `PercentMax`: 60/70/80/90/100 % of the maximum heart rate.
/// - `Karvonen`: rest + p × (max − rest) for the same shares p, zone 1 from 50 %.
///
/// With the first two zone 1 starts at the minimum heart rate, at the latest where it ends.
pub fn resolve_zones(
    method: ZoneMethod,
    custom: Option<[i64; 5]>,
    range: HeartRange,
    rest: RestingHeartRate,
) -> Option<ZoneBounds> {
    let from_min = |upper: [i64; 5]| ZoneBounds {
        floor: range.min.min(upper[0]),
        upper,
    };
    match method {
        ZoneMethod::Custom => custom.map(from_min),
        ZoneMethod::PercentMax => Some(from_min(upper_bounds(0, range.max))),
        ZoneMethod::Karvonen => Some(ZoneBounds {
            floor: rest.bpm + (range.max - rest.bpm) * HALF_PERCENT / 100,
            upper: upper_bounds(rest.bpm, range.max),
        }),
    }
}

/// The user's zones in effect; `None` without a user or for `custom` without bounds.
pub fn zones(conn: &Connection) -> AppResult<Option<ZoneBounds>> {
    Ok(get(conn)?.and_then(|u| u.zones))
}

/// Suggested custom bounds: those of `PercentMax`.
pub fn suggested_zones(range: HeartRange) -> [i64; 5] {
    upper_bounds(0, range.max)
}

/// What the zones form shows before it is saved.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct ZonesPreview {
    /// With what was entered.
    pub range: HeartRange,
    /// What takes the place of an empty minimum, next to the entered maximum.
    #[ts(type = "number")]
    pub default_min: i64,
    /// What takes the place of an empty maximum, and where it comes from.
    #[ts(type = "number")]
    pub default_max: i64,
    pub default_source: HeartRangeSource,
    pub resting: RestingHeartRate,
    /// For `custom` without bounds those of `suggested`.
    pub zones: Option<ZoneBounds>,
    /// Custom bounds to begin with.
    #[ts(type = "[number, number, number, number, number]")]
    pub suggested: [i64; 5],
}

/// The zones of `method` for these heart rates and `custom` bounds; without a user as for one of whom
/// nothing is known.
pub fn preview_zones(
    conn: &Connection,
    method: ZoneMethod,
    hr_min: Option<i64>,
    hr_max: Option<i64>,
    custom: Option<[i64; 5]>,
) -> AppResult<ZonesPreview> {
    let user = get(conn)?;
    let today = Local::now().date_naive();
    let age = user.as_ref().and_then(|user| user.age_on(today));
    let gender = user.and_then(|user| user.gender);
    let with = |hr_min, hr_max| heart_range(hr_min, hr_max, age, gender);
    let (range, default) = (with(hr_min, hr_max), with(None, None));
    let resting = measured_resting(conn, today, range.max)?;
    let suggested = suggested_zones(range);
    Ok(ZonesPreview {
        range,
        default_min: with(None, hr_max).min,
        default_max: default.max,
        default_source: default.source,
        resting,
        zones: resolve_zones(method, custom.or(Some(suggested)), range, resting),
        suggested,
    })
}

/// The resting heart rate in effect on `day`.
fn measured_resting(conn: &Connection, day: NaiveDate, max: i64) -> AppResult<RestingHeartRate> {
    let measured = daily_values::latest(conn, DailyKind::RestingHeartRate, day)?;
    Ok(resting_heart_rate(measured, max))
}

pub fn get(conn: &Connection) -> AppResult<Option<User>> {
    let user = conn
        .query_row("SELECT * FROM users ORDER BY id LIMIT 1", [], |row| {
            let zones = [
                opt_i64(row, "zone1")?,
                opt_i64(row, "zone2")?,
                opt_i64(row, "zone3")?,
                opt_i64(row, "zone4")?,
                opt_i64(row, "zone5")?,
            ];
            let custom_zones = zones
                .iter()
                .all(Option::is_some)
                .then(|| zones.map(Option::unwrap_or_default));
            let zone_method =
                ZoneMethod::parse(&opt_string(row, "zone_method")?.unwrap_or_default());
            Ok(User {
                id: row.get("id")?,
                name: opt_string(row, "name")?,
                weight: opt_f64(row, "weight")?,
                height: opt_i64(row, "height")?,
                birthday: opt_string(row, "birthday")?
                    .as_deref()
                    .and_then(parse_birthday)
                    .map(birthday_text),
                hr_min: opt_i64(row, "hr_min")?,
                hr_max: opt_i64(row, "hr_max")?,
                vo2max: opt_f64(row, "vo2max")?,
                gender: opt_string(row, "gender")?
                    .as_deref()
                    .and_then(Gender::parse),
                zone_method,
                custom_zones,
                zones: None,
            })
        })
        .optional()?;
    let Some(mut user) = user else {
        return Ok(None);
    };
    let today = Local::now().date_naive();
    let range = heart_range(user.hr_min, user.hr_max, user.age_on(today), user.gender);
    let rest = measured_resting(conn, today, range.max)?;
    user.zones = resolve_zones(user.zone_method, user.custom_zones, range, rest);
    Ok(Some(user))
}

/// The birthday as it is stored, if it is a "YYYY-MM-DD" day that isn't in the future.
pub(super) fn checked_birthday(birthday: &str) -> AppResult<String> {
    parse_birthday(birthday)
        .filter(|born| *born <= Local::now().date_naive())
        .map(birthday_text)
        .ok_or_else(|| AppError::Invalid(format!("birthday must be YYYY-MM-DD: {birthday}")))
}

/// The two heart rates can each be missing, but not contradict each other.
pub(super) fn check_heart_rates(hr_min: Option<i64>, hr_max: Option<i64>) -> AppResult<()> {
    if hr_min.zip(hr_max).is_some_and(|(min, max)| min >= max) {
        return Err(AppError::Invalid(
            "minimum heart rate must be below maximum heart rate".into(),
        ));
    }
    Ok(())
}

/// Zone bounds have to ascend.
pub(super) fn check_bounds(bounds: &[i64; 5]) -> AppResult<()> {
    if !bounds.windows(2).all(|pair| pair[0] < pair[1]) {
        return Err(AppError::Invalid("zone bounds must be ascending".into()));
    }
    Ok(())
}

/// Creates the user or updates the existing one. Every detail can be empty. The heart rates belong to
/// [`save_zones`].
pub fn save(conn: &Connection, input: &UserInput) -> AppResult<User> {
    let filled = |text: &Option<String>| {
        let text = text.as_deref().map(str::trim).filter(|t| !t.is_empty());
        text.map(String::from)
    };
    let name = filled(&input.name);
    let birthday = filled(&input.birthday)
        .map(|day| checked_birthday(&day))
        .transpose()?;
    if input.weight.is_some_and(|w| w <= 0.0) || input.height.is_some_and(|h| h <= 0) {
        return Err(AppError::Invalid(
            "weight and height must be positive".into(),
        ));
    }
    let gender = input.gender.map(Gender::as_str);
    match get(conn)? {
        Some(user) => conn.execute(
            "UPDATE users SET name = ?1, weight = ?2, height = ?3, birthday = ?4, gender = ?5
             WHERE id = ?6",
            params![name, input.weight, input.height, birthday, gender, user.id],
        )?,
        None => conn.execute(
            "INSERT INTO users (name, weight, height, birthday, gender)
             VALUES (?1, ?2, ?3, ?4, ?5)",
            params![name, input.weight, input.height, birthday, gender],
        )?,
    };
    get(conn)?.ok_or_else(|| AppError::NotFound("user".into()))
}

/// The user, made without any details if there is none yet: every detail is optional.
fn get_or_add(conn: &Connection) -> AppResult<User> {
    match get(conn)? {
        Some(user) => Ok(user),
        None => save(conn, &UserInput::default()),
    }
}

/// Whether the two heart rates can be entered for `user`, each on its own and together.
fn check_entered(user: &User, hr_min: Option<i64>, hr_max: Option<i64>) -> AppResult<()> {
    for (bpm, possible) in [(hr_min, MIN_HEART_RATES), (hr_max, MAX_HEART_RATES)] {
        if bpm.is_some_and(|bpm| !possible.contains(&bpm)) {
            return Err(AppError::Invalid(format!(
                "heart rate must be between {} and {}",
                possible.start(),
                possible.end()
            )));
        }
    }
    // Also below a maximum that wasn't entered.
    let age = user.age_on(Local::now().date_naive());
    let range = heart_range(None, hr_max, age, user.gender);
    check_heart_rates(hr_min, Some(range.max))
}

/// Saves the two heart rates and VO2max, and leaves the zone method and the custom bounds alone, also
/// while none are set.
pub fn save_heart_rates(conn: &Connection, input: &HeartRatesInput) -> AppResult<User> {
    let user = get_or_add(conn)?;
    check_entered(&user, input.hr_min, input.hr_max)?;
    if input.vo2max.is_some_and(|v| !(v > 0.0 && v <= 100.0)) {
        return Err(AppError::Invalid("VO2max must be between 0 and 100".into()));
    }
    conn.execute(
        "UPDATE users SET vo2max = ?1, hr_min = ?2, hr_max = ?3 WHERE id = ?4",
        params![input.vo2max, input.hr_min, input.hr_max, user.id],
    )?;
    get(conn)?.ok_or_else(|| AppError::NotFound("user".into()))
}

/// Saves VO2max, the two heart rates and the zone method; custom bounds are stored when given (and
/// required for `custom`).
pub fn save_zones(conn: &Connection, input: &ZonesInput) -> AppResult<User> {
    let user = get_or_add(conn)?;
    if let Some(bounds) = &input.zones {
        check_bounds(bounds)?;
    } else if input.method == ZoneMethod::Custom && user.custom_zones.is_none() {
        return Err(AppError::Invalid("custom zones need five bounds".into()));
    }
    check_entered(&user, input.hr_min, input.hr_max)?;
    let [z1, z2, z3, z4, z5] = input.zones.map_or([None; 5], |zones| zones.map(Some));
    conn.execute(
        "UPDATE users SET vo2max = ?1, hr_min = ?2, hr_max = ?3, zone_method = ?4,
            zone1 = COALESCE(?5, zone1), zone2 = COALESCE(?6, zone2),
            zone3 = COALESCE(?7, zone3), zone4 = COALESCE(?8, zone4),
            zone5 = COALESCE(?9, zone5)
         WHERE id = ?10",
        params![
            input.vo2max,
            input.hr_min,
            input.hr_max,
            input.method.as_str(),
            z1,
            z2,
            z3,
            z4,
            z5,
            user.id
        ],
    )?;
    get(conn)?.ok_or_else(|| AppError::NotFound("user".into()))
}

/// Shoes and bikes share one shape; `weight` is only set for bikes.
#[derive(Debug, Clone, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct Equipment {
    #[ts(type = "number")]
    pub id: i64,
    pub name: String,
    /// Total km of all activities using it.
    pub distance: f64,
    /// kg, bikes only.
    pub weight: Option<f64>,
    pub in_use: bool,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub enum EquipmentKind {
    Shoe,
    Bike,
}

impl EquipmentKind {
    pub(crate) fn table(self) -> &'static str {
        match self {
            Self::Shoe => "shoes",
            Self::Bike => "bikes",
        }
    }

    /// Per-type tables (and column) that reference this kind.
    fn references(self) -> &'static [(&'static str, &'static str)] {
        match self {
            Self::Shoe => &[("runs", "shoe_id"), ("walking", "shoe_id")],
            Self::Bike => &[("cycling", "bike_id")],
        }
    }
}

pub fn list_equipment(conn: &Connection, kind: EquipmentKind) -> AppResult<Vec<Equipment>> {
    let weight = match kind {
        EquipmentKind::Shoe => "NULL",
        EquipmentKind::Bike => "weight",
    };
    let mut stmt = conn.prepare(&format!(
        "SELECT id, name, distance, {weight} AS weight, status FROM {} ORDER BY id",
        kind.table()
    ))?;
    let rows = stmt.query_map([], |row| {
        Ok(Equipment {
            id: row.get("id")?,
            name: opt_string(row, "name")?.unwrap_or_default(),
            distance: opt_f64(row, "distance")?.unwrap_or(0.0),
            weight: opt_f64(row, "weight")?,
            in_use: bool_or(row, "status", true)?,
        })
    })?;
    Ok(rows.collect::<Result<_, _>>()?)
}

fn checked_name(name: &str) -> AppResult<&str> {
    let name = name.trim();
    if name.is_empty() {
        return Err(AppError::Invalid("name must not be empty".into()));
    }
    Ok(name)
}

/// Adds a shoe or bike with zero distance.
pub fn add_equipment(
    conn: &Connection,
    kind: EquipmentKind,
    name: &str,
    weight: Option<f64>,
    in_use: bool,
) -> AppResult<i64> {
    let name = checked_name(name)?;
    match kind {
        EquipmentKind::Shoe => conn.execute(
            "INSERT INTO shoes (name, distance, status) VALUES (?1, 0, ?2)",
            params![name, in_use],
        )?,
        EquipmentKind::Bike => conn.execute(
            "INSERT INTO bikes (name, weight, distance, status) VALUES (?1, ?2, 0, ?3)",
            params![name, weight.filter(|w| *w > 0.0), in_use],
        )?,
    };
    Ok(conn.last_insert_rowid())
}

/// Changes everything about a shoe or bike but its distance, which follows the activities.
pub fn update_equipment(
    conn: &Connection,
    kind: EquipmentKind,
    id: i64,
    name: &str,
    weight: Option<f64>,
    in_use: bool,
) -> AppResult<()> {
    let name = checked_name(name)?;
    let changed = match kind {
        EquipmentKind::Shoe => conn.execute(
            "UPDATE shoes SET name = ?1, status = ?2 WHERE id = ?3",
            params![name, in_use, id],
        )?,
        EquipmentKind::Bike => conn.execute(
            "UPDATE bikes SET name = ?1, weight = ?2, status = ?3 WHERE id = ?4",
            params![name, weight.filter(|w| *w > 0.0), in_use, id],
        )?,
    };
    if changed == 0 {
        return Err(AppError::NotFound(format!("{} {id}", kind.table())));
    }
    Ok(())
}

/// Deletes a shoe or bike and unassigns it from activities. Foreign keys are off (see
/// `Db`), so `ON DELETE SET NULL` doesn't do it.
pub fn delete_equipment(conn: &mut Connection, kind: EquipmentKind, id: i64) -> AppResult<()> {
    let tx = conn.transaction()?;
    delete_and_unassign(&tx, kind, id)?;
    tx.commit()?;
    Ok(())
}

/// [`delete_equipment`] within a transaction.
pub(crate) fn delete_and_unassign(
    conn: &Connection,
    kind: EquipmentKind,
    id: i64,
) -> AppResult<()> {
    // First, so that the activities don't count as given another choice (migration 71).
    conn.execute(&format!("DELETE FROM {} WHERE id = ?1", kind.table()), [id])?;
    for (table, column) in kind.references() {
        conn.execute(
            &format!("UPDATE {table} SET {column} = NULL WHERE {column} = ?1"),
            [id],
        )?;
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::db::{Db, activities::tests::insert_activity};

    fn input() -> UserInput {
        UserInput {
            name: Some("Me".into()),
            weight: Some(68.0),
            height: Some(168),
            birthday: Some("1968-10-31".into()),
            gender: Some(Gender::Male),
        }
    }

    /// Own bounds with these heart rates.
    fn own(hr_min: Option<i64>, hr_max: Option<i64>) -> ZonesInput {
        ZonesInput {
            vo2max: 48.0,
            hr_min,
            hr_max,
            method: ZoneMethod::Custom,
            zones: Some([110, 130, 150, 165, 185]),
        }
    }

    #[test]
    fn age_counts_completed_years() {
        let day = |y, m, d| NaiveDate::from_ymd_opt(y, m, d).unwrap();
        assert_eq!(age_on("1968-10-31", day(2026, 10, 30)), Some(57));
        assert_eq!(age_on("1968-10-31", day(2026, 10, 31)), Some(58));
        assert_eq!(age_on("31.10.1968", day(2026, 1, 1)), None);
    }

    #[test]
    fn reads_and_writes_only_iso_birthdays() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        for bad in ["31.10.1968", "1968-02-31", "2999-01-01", "1968"] {
            let input = UserInput {
                birthday: Some(bad.into()),
                ..input()
            };
            assert!(save(&conn, &input).is_err(), "{bad}");
        }
        let stored = save(&conn, &input()).unwrap();
        assert_eq!(stored.birthday.as_deref(), Some("1968-10-31"));
        // What isn't such a day says nothing, and no age is left over from before.
        for other in ["31.10.1968", "1968-02-31", "1968"] {
            conn.execute("UPDATE users SET birthday = ?1, age = 58", [other])
                .unwrap();
            let user = get(&conn).unwrap().unwrap();
            assert_eq!(user.birthday, None, "{other}");
            assert_eq!(user.age_on(Local::now().date_naive()), None);
        }
    }

    #[test]
    fn the_stored_age_is_left_alone() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        let age = || -> Option<i64> {
            conn.query_row("SELECT age FROM users", [], |row| row.get(0))
                .unwrap()
        };
        save(&conn, &input()).unwrap();
        assert_eq!(age(), None);
        conn.execute("UPDATE users SET age = 99", []).unwrap();
        save(&conn, &input()).unwrap();
        assert_eq!(age(), Some(99));
    }

    /// `mobile/test/shared_examples_test.dart` checks the same for the iPhone app.
    #[test]
    fn the_shared_examples_give_the_same_range_and_zones_as_on_the_iphone() {
        use serde_json::{Value, json};

        let examples = include_str!("../../tests/fixtures/heart_range.expected.json");
        let examples: Vec<Value> = serde_json::from_str(examples).unwrap();
        assert!(!examples.is_empty());
        for example in examples {
            let given = &example["given"];
            let gender = given["sex"].as_str().map(|sex| Gender::parse(sex).unwrap());
            let own: Option<[i64; 5]> = serde_json::from_value(given["own"].clone()).unwrap();
            let range = heart_range(
                given["min"].as_i64(),
                given["max"].as_i64(),
                given["age"].as_i64(),
                gender,
            );
            let resting = resting_heart_rate(given["measuredResting"].as_f64(), range.max);
            let zones = |method| {
                resolve_zones(method, own, range, resting)
                    .map(|zones| [&[zones.floor], &zones.upper[..]].concat())
            };
            let actual = json!({
                "name": example["name"],
                "given": given,
                "range": range,
                "resting": resting,
                "zones": {
                    "custom": zones(ZoneMethod::Custom),
                    "percentMax": zones(ZoneMethod::PercentMax),
                    "karvonen": zones(ZoneMethod::Karvonen),
                },
                "suggested": suggested_zones(range),
            });
            assert_eq!(actual, example);
        }
    }

    #[test]
    fn the_preview_follows_what_is_entered_and_names_the_defaults() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        // The age of before doesn't count, only the birthday; the first of January has always passed.
        conn.execute("INSERT INTO users (age, gender) VALUES (60, 'male')", [])
            .unwrap();
        let preview = |method, hr_min, hr_max, custom| {
            preview_zones(&conn, method, hr_min, hr_max, custom).unwrap()
        };
        let empty = preview(ZoneMethod::Custom, None, None, None);
        assert_eq!(empty.default_source, HeartRangeSource::Fallback);
        assert_eq!((empty.default_min, empty.default_max), (90, 180));
        assert_eq!(empty.suggested, [108, 126, 144, 162, 180]);
        // Zone 1 of the suggested bounds follows the minimum, too.
        let typed = preview(ZoneMethod::Custom, Some(70), None, None);
        assert_eq!(
            typed.zones,
            Some(ZoneBounds {
                floor: 70,
                upper: empty.suggested
            })
        );

        let born = Local::now().year() - 30;
        conn.execute(
            &format!("UPDATE users SET birthday = '{born}-01-01', hr_min = 45, hr_max = 200"),
            [],
        )
        .unwrap();
        // Emptied in the form: the stored ones don't count.
        let empty = preview(ZoneMethod::PercentMax, None, None, None);
        assert_eq!(empty.default_source, HeartRangeSource::AgeAndSex);
        assert_eq!((empty.default_min, empty.default_max), (93, 187));
        assert_eq!((empty.range.min, empty.range.max), (93, 187));

        let typed = preview(ZoneMethod::PercentMax, Some(70), Some(190), None);
        assert_eq!((typed.range.min, typed.range.max), (70, 190));
        assert_eq!((typed.default_min, typed.default_max), (95, 187));
        assert_eq!(
            typed.zones,
            Some(ZoneBounds {
                floor: 70,
                upper: [114, 133, 152, 171, 190]
            })
        );
        assert_eq!(typed.suggested, [114, 133, 152, 171, 190]);
        let own = [110, 130, 150, 165, 185];
        assert_eq!(
            preview(ZoneMethod::Custom, Some(70), None, Some(own)).zones,
            Some(ZoneBounds {
                floor: 70,
                upper: own
            })
        );
        assert_eq!(typed.resting.source, RestingHeartRateSource::Default);
    }

    #[test]
    fn saves_user_then_zones() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        assert!(get(&conn).unwrap().is_none());

        let user = save(&conn, &input()).unwrap();
        assert!(user.zones.is_none());
        assert_eq!(user.gender, Some(Gender::Male));
        let user = save_zones(&conn, &own(Some(50), Some(185))).unwrap();
        assert_eq!((user.hr_min, user.hr_max), (Some(50), Some(185)));
        assert_eq!(user.vo2max, Some(48.0));
        assert_eq!(user.custom_zones, Some([110, 130, 150, 165, 185]));
        assert_eq!(
            user.zones,
            Some(ZoneBounds {
                floor: 50,
                upper: [110, 130, 150, 165, 185]
            })
        );

        // The profile leaves the heart rates and zones alone.
        let again = UserInput {
            weight: Some(70.0),
            ..input()
        };
        let again = save(&conn, &again).unwrap();
        assert_eq!((again.id, again.weight), (user.id, Some(70.0)));
        assert_eq!((again.hr_min, again.hr_max), (Some(50), Some(185)));
        assert_eq!(again.zones, user.zones);

        // A derived method keeps the custom bounds for switching back.
        let karvonen = ZonesInput {
            method: ZoneMethod::Karvonen,
            zones: None,
            ..own(Some(50), Some(185))
        };
        let user = save_zones(&conn, &karvonen).unwrap();
        assert_eq!(user.zone_method, ZoneMethod::Karvonen);
        assert_eq!(user.custom_zones, Some([110, 130, 150, 165, 185]));
        // From the resting heart rate of Apple Health, not from the minimum: 60 without one.
        assert_eq!(user.zones.unwrap().upper, [135, 147, 160, 172, 185]);
        let measured = |day: &str, bpm: i64| {
            conn.execute(
                "INSERT INTO daily_values (day, read_at, resting_heart_rate) VALUES (?1, 1, ?2)",
                params![day, bpm],
            )
            .unwrap();
        };
        measured("2020-01-01", 50);
        measured("2999-01-01", 40);
        let expected = ZoneBounds {
            floor: 117,
            upper: [131, 144, 158, 171, 185],
        };
        assert_eq!(zones(&conn).unwrap(), Some(expected));
        let preview = preview_zones(&conn, ZoneMethod::Karvonen, None, Some(185), None).unwrap();
        assert_eq!(preview.zones, Some(expected));
        assert_eq!(preview.resting.source, RestingHeartRateSource::AppleHealth);
        // Too close to the maximum that is typed.
        measured("2020-01-02", 110);
        let close = preview_zones(&conn, ZoneMethod::Karvonen, None, Some(120), None).unwrap();
        assert_eq!(close.resting.source, RestingHeartRateSource::Default);
    }

    #[test]
    fn the_zones_in_effect_follow_age_and_sex() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        let born = Local::now().year() - 30;
        let person = UserInput {
            birthday: Some(format!("{born}-01-01")),
            ..input()
        };
        save(&conn, &person).unwrap();
        let percent = ZonesInput {
            method: ZoneMethod::PercentMax,
            zones: None,
            ..own(None, None)
        };
        let user = save_zones(&conn, &percent).unwrap();
        assert_eq!((user.hr_min, user.hr_max), (None, None));
        assert_eq!(user.zones.map(|z| (z.floor, z.upper[4])), Some((93, 187)));
        // Without the sex it is the fallback.
        let nobody = UserInput {
            gender: None,
            ..person
        };
        let user = save(&conn, &nobody).unwrap();
        assert_eq!(user.zones.map(|z| (z.floor, z.upper[4])), Some((90, 180)));
    }

    #[test]
    fn existing_users_keep_custom_zones() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        conn.execute(
            "INSERT INTO users (name, hr_min, hr_max, zone1, zone2, zone3, zone4, zone5)
             VALUES ('Axel', 50, 185, 98, 114, 131, 147, 164)",
            [],
        )
        .unwrap();
        let user = get(&conn).unwrap().unwrap();
        assert_eq!(user.zone_method, ZoneMethod::Custom);
        assert_eq!(user.zones.unwrap().upper, [98, 114, 131, 147, 164]);
    }

    #[test]
    fn rejects_invalid_input() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        let bad = UserInput {
            birthday: Some("1968".into()),
            ..input()
        };
        assert!(matches!(save(&conn, &bad), Err(AppError::Invalid(_))));
        save(&conn, &input()).unwrap();
        let refused = |zones: &ZonesInput| {
            assert!(
                matches!(save_zones(&conn, zones), Err(AppError::Invalid(_))),
                "{zones:?}"
            );
        };
        refused(&ZonesInput {
            zones: Some([150, 140, 160, 170, 180]),
            ..own(None, None)
        });
        // Custom without bounds: none are saved yet.
        refused(&ZonesInput {
            zones: None,
            ..own(None, None)
        });
        for (hr_min, hr_max) in [
            (Some(39), None),
            (Some(151), None),
            (None, Some(119)),
            (None, Some(231)),
            (Some(130), Some(130)),
            (Some(150), Some(140)),
        ] {
            refused(&own(hr_min, hr_max));
        }
        for (hr_min, hr_max) in [
            (Some(40), Some(120)),
            (Some(150), Some(230)),
            (Some(129), Some(130)),
            (None, Some(150)),
            (Some(90), None),
        ] {
            let user = save_zones(&conn, &own(hr_min, hr_max)).unwrap();
            assert_eq!((user.hr_min, user.hr_max), (hr_min, hr_max));
        }
        // Not below the maximum that takes the place of an empty one.
        let old = UserInput {
            birthday: Some("1905-01-01".into()),
            gender: Some(Gender::Female),
            ..input()
        };
        save(&conn, &old).unwrap();
        refused(&own(Some(140), None));
    }

    #[test]
    fn every_detail_can_be_empty() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        // Nothing at all is a profile, too, and what was entered can be removed again.
        for before in [UserInput::default(), input()] {
            save(&conn, &before).unwrap();
            let blank = UserInput {
                name: Some(" ".into()),
                birthday: Some(String::new()),
                ..UserInput::default()
            };
            let user = save(&conn, &blank).unwrap();
            assert_eq!((user.name, user.birthday), (None, None));
            assert_eq!((user.weight, user.height), (None, None));
            assert_eq!(user.gender, None);
        }
        for bad in [
            UserInput {
                weight: Some(0.0),
                ..UserInput::default()
            },
            UserInput {
                height: Some(0),
                ..UserInput::default()
            },
        ] {
            assert!(matches!(save(&conn, &bad), Err(AppError::Invalid(_))));
        }
    }

    #[test]
    fn heart_rates_are_saved_before_any_zones_are_set() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        // Nothing is known yet, not even a user.
        let preview = preview_zones(&conn, ZoneMethod::PercentMax, None, None, None).unwrap();
        assert_eq!((preview.default_min, preview.default_max), (90, 180));
        let rates = |hr_min, hr_max, vo2max| HeartRatesInput {
            vo2max,
            hr_min,
            hr_max,
        };
        let user = save_heart_rates(&conn, &rates(Some(50), Some(185), Some(48.0))).unwrap();
        assert_eq!((user.hr_min, user.hr_max), (Some(50), Some(185)));
        assert_eq!(user.vo2max, Some(48.0));
        assert_eq!((user.zone_method, user.zones), (ZoneMethod::Custom, None));

        let user = save_zones(&conn, &own(Some(50), Some(185))).unwrap();
        let after = save_heart_rates(&conn, &rates(None, None, None)).unwrap();
        assert_eq!(
            (after.hr_min, after.hr_max, after.vo2max),
            (None, None, None)
        );
        assert_eq!(after.custom_zones, user.custom_zones);

        for refused in [
            rates(Some(39), None, None),
            rates(None, Some(231), None),
            rates(Some(150), Some(140), None),
            rates(None, None, Some(0.0)),
            rates(None, None, Some(101.0)),
        ] {
            let result = save_heart_rates(&conn, &refused);
            assert!(matches!(result, Err(AppError::Invalid(_))), "{refused:?}");
        }
    }

    #[test]
    fn choosing_zones_needs_no_profile_before() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        let percent = ZonesInput {
            method: ZoneMethod::PercentMax,
            zones: None,
            ..own(None, None)
        };
        let user = save_zones(&conn, &percent).unwrap();
        assert_eq!(user.zones.map(|z| (z.floor, z.upper[4])), Some((90, 180)));
    }

    #[test]
    fn equipment_lifecycle() {
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        let bike = add_equipment(&conn, EquipmentKind::Bike, "Gravel", Some(10.5), true).unwrap();
        let bikes = list_equipment(&conn, EquipmentKind::Bike).unwrap();
        assert_eq!(bikes[0].weight, Some(10.5));
        assert!(bikes[0].in_use);

        conn.execute("UPDATE bikes SET distance = 42.0", [])
            .unwrap();
        let change = |id, name, weight| {
            update_equipment(&conn, EquipmentKind::Bike, id, name, weight, false)
        };
        change(bike, " Road ", None).unwrap();
        let changed = list_equipment(&conn, EquipmentKind::Bike)
            .unwrap()
            .remove(0);
        assert_eq!((changed.name.as_str(), changed.weight), ("Road", None));
        assert_eq!((changed.in_use, changed.distance), (false, 42.0));
        assert!(matches!(change(bike, " ", None), Err(AppError::Invalid(_))));
        assert!(matches!(
            change(bike + 1, "Road", None),
            Err(AppError::NotFound(_))
        ));
        let shoe = add_equipment(&conn, EquipmentKind::Shoe, "Racer", None, true).unwrap();
        update_equipment(&conn, EquipmentKind::Shoe, shoe, "Trail", None, false).unwrap();
        let shoes = list_equipment(&conn, EquipmentKind::Shoe).unwrap();
        assert_eq!((shoes[0].name.as_str(), shoes[0].in_use), ("Trail", false));

        insert_activity(&conn, 1, "Biking", 0, 20.0, "Ride");
        conn.execute("UPDATE cycling SET bike_id = ?1", [bike])
            .unwrap();
        delete_equipment(&mut conn, EquipmentKind::Bike, bike).unwrap();
        assert!(
            list_equipment(&conn, EquipmentKind::Bike)
                .unwrap()
                .is_empty()
        );
        let assigned: Option<i64> = conn
            .query_row(
                "SELECT bike_id FROM cycling WHERE activity_id = 1",
                [],
                |r| r.get(0),
            )
            .unwrap();
        assert_eq!(assigned, None);
    }
}
