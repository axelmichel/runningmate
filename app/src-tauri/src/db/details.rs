//! The user's details as the iPhone matches them (`iphone::server`): birthday, sex, weight, minimum
//! and maximum heart rate and how the zones are set, each with the time of its last change. Which side counts is
//! decided on the iPhone (`mobile/lib/profile/matching.dart`); here it is only read and stored.
//! Name, height and own VO2max stay on the Mac.

use rusqlite::{Connection, OptionalExtension, params};
use serde::{Deserialize, Deserializer, Serialize};

use super::users::{self, Gender, User, ZoneMethod};
use crate::error::{AppError, AppResult};

/// A detail; empty without a value. With a time it was removed then, else nothing is known of it.
#[derive(Debug, Clone, PartialEq, Serialize)]
pub struct Detail<T> {
    pub value: Option<T>,
    /// Unix seconds; `None` if it hasn't changed since that is noted.
    pub changed: Option<i64>,
}

/// How the zones are set, never the resulting ones.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ZoneChoice {
    pub method: ZoneMethod,
    /// The own upper bounds, also while another method is chosen.
    pub bounds: Option<[i64; 5]>,
}

#[derive(Debug, Clone, PartialEq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Details {
    pub birthday: Detail<String>,
    pub sex: Detail<Gender>,
    pub weight: Detail<f64>,
    pub maximum_heart_rate: Detail<i64>,
    pub minimum_heart_rate: Detail<i64>,
    /// The minimum under the name it had before, for iPhone apps from then (ADR-0019).
    pub resting_heart_rate: Detail<i64>,
    pub zones: Detail<ZoneChoice>,
}

/// A detail to store, empty to remove it. Both fields have to be sent: a forgotten value must not
/// remove anything.
#[derive(Debug, Clone, Deserialize)]
pub struct Change<T> {
    #[serde(
        deserialize_with = "required",
        bound(deserialize = "T: Deserialize<'de>")
    )]
    value: Option<T>,
    /// [`Detail::changed`] when the iPhone decided. If it changed since, it stays as it is.
    #[serde(deserialize_with = "required")]
    seen: Option<i64>,
}

fn required<'de, D: Deserializer<'de>, T: Deserialize<'de>>(d: D) -> Result<Option<T>, D::Error> {
    Option::deserialize(d)
}

impl<T> Change<T> {
    fn applies<U>(&self, current: &Detail<U>) -> bool {
        self.seen == current.changed
    }
}

/// What the iPhone changes; the others stay.
#[derive(Debug, Clone, Default, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct Changes {
    birthday: Option<Change<String>>,
    sex: Option<Change<Gender>>,
    weight: Option<Change<f64>>,
    maximum_heart_rate: Option<Change<i64>>,
    minimum_heart_rate: Option<Change<i64>>,
    /// The minimum from an iPhone app that knows only the old name. A newer one sends both.
    resting_heart_rate: Option<Change<i64>>,
    zones: Option<Change<ZoneChoice>>,
}

fn zone_choice(user: &User) -> Option<ZoneChoice> {
    // A new user has "custom" without bounds: nothing was set yet.
    let is_set = user.zone_method != ZoneMethod::Custom || user.custom_zones.is_some();
    is_set.then_some(ZoneChoice {
        method: user.zone_method,
        bounds: user.custom_zones,
    })
}

pub fn read(conn: &Connection) -> AppResult<Details> {
    let user = users::get(conn)?;
    let user = user.as_ref();
    let changed: Option<[Option<i64>; 6]> = conn
        .query_row(
            "SELECT birthday_changed, gender_changed, weight_changed, hr_max_changed,
                hr_min_changed, zones_changed FROM users ORDER BY id LIMIT 1",
            [],
            |row| {
                Ok([
                    row.get(0)?,
                    row.get(1)?,
                    row.get(2)?,
                    row.get(3)?,
                    row.get(4)?,
                    row.get(5)?,
                ])
            },
        )
        .optional()?;
    let [birthday, sex, weight, maximum, minimum, zones] = changed.unwrap_or_default();
    let minimum = Detail {
        value: user.and_then(|u| u.hr_min).filter(|hr| *hr > 0),
        changed: minimum,
    };
    Ok(Details {
        birthday: Detail {
            value: user.and_then(|u| u.birthday.clone()),
            changed: birthday,
        },
        sex: Detail {
            value: user.and_then(|u| u.gender),
            changed: sex,
        },
        // Earlier versions stored 0 for missing numbers.
        weight: Detail {
            value: user.and_then(|u| u.weight).filter(|w| *w > 0.0),
            changed: weight,
        },
        maximum_heart_rate: Detail {
            value: user.and_then(|u| u.hr_max).filter(|hr| *hr > 0),
            changed: maximum,
        },
        minimum_heart_rate: minimum.clone(),
        resting_heart_rate: minimum,
        zones: Detail {
            value: user.and_then(zone_choice),
            changed: zones,
        },
    })
}

/// Stores what the iPhone changes, all of it or, if something can't be right, nothing.
pub fn apply(conn: &mut Connection, changes: &Changes) -> AppResult<()> {
    let tx = conn.transaction()?;
    let current = read(&tx)?;
    let id = match users::get(&tx)? {
        Some(user) => user.id,
        None => {
            tx.execute("INSERT INTO users DEFAULT VALUES", [])?;
            tx.last_insert_rowid()
        }
    };
    if let Some(change) = &changes.birthday
        && change.applies(&current.birthday)
    {
        let birthday = change
            .value
            .as_deref()
            .map(users::checked_birthday)
            .transpose()?;
        tx.execute(
            "UPDATE users SET birthday = ?1 WHERE id = ?2",
            params![birthday, id],
        )?;
    }
    if let Some(change) = &changes.sex
        && change.applies(&current.sex)
    {
        tx.execute(
            "UPDATE users SET gender = ?1 WHERE id = ?2",
            params![change.value.map(Gender::as_str), id],
        )?;
    }
    if let Some(change) = &changes.weight
        && change.applies(&current.weight)
    {
        if change.value.is_some_and(|w| w <= 0.0) {
            return Err(AppError::Invalid("weight must be positive".into()));
        }
        tx.execute(
            "UPDATE users SET weight = ?1 WHERE id = ?2",
            params![change.value, id],
        )?;
    }
    let minimum = changes
        .minimum_heart_rate
        .as_ref()
        .or(changes.resting_heart_rate.as_ref());
    let heart_rates = [
        (
            changes.maximum_heart_rate.as_ref(),
            &current.maximum_heart_rate,
            "hr_max",
        ),
        (minimum, &current.minimum_heart_rate, "hr_min"),
    ];
    for (change, current, column) in heart_rates {
        if let Some(change) = change
            && change.applies(current)
        {
            if change.value.is_some_and(|hr| hr <= 0) {
                return Err(AppError::Invalid("heart rate must be positive".into()));
            }
            tx.execute(
                &format!("UPDATE users SET {column} = ?1 WHERE id = ?2"),
                params![change.value, id],
            )?;
        }
    }
    if changes.maximum_heart_rate.is_some() || minimum.is_some() {
        let stored = read(&tx)?;
        users::check_heart_rates(
            stored.minimum_heart_rate.value,
            stored.maximum_heart_rate.value,
        )?;
    }
    if let Some(change) = &changes.zones
        && change.applies(&current.zones)
    {
        store_zones(&tx, id, change.value.as_ref(), current.zones.value.as_ref())?;
    }
    tx.commit()?;
    Ok(())
}

/// Without bounds the ones here stay, as when another method is saved here. Without `choice` the
/// zones are as for a new user.
fn store_zones(
    conn: &Connection,
    id: i64,
    choice: Option<&ZoneChoice>,
    current: Option<&ZoneChoice>,
) -> AppResult<()> {
    let method = choice.map_or_else(ZoneMethod::default, |c| c.method);
    let bounds = choice.and_then(|c| c.bounds.or(current.and_then(|c| c.bounds)));
    if let Some(bounds) = &bounds {
        users::check_bounds(bounds)?;
    } else if choice.is_some() && method == ZoneMethod::Custom {
        return Err(AppError::Invalid("custom zones need five bounds".into()));
    }
    let [z1, z2, z3, z4, z5] = bounds.map_or([None; 5], |b| b.map(Some));
    conn.execute(
        "UPDATE users SET zone_method = ?1, zone1 = ?2, zone2 = ?3, zone3 = ?4, zone4 = ?5,
            zone5 = ?6 WHERE id = ?7",
        params![method.as_str(), z1, z2, z3, z4, z5, id],
    )?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use serde_json::{Value, json};

    use super::*;
    use crate::db::{
        Db,
        users::{UserInput, ZonesInput},
    };

    const BOUNDS: [i64; 5] = [110, 130, 150, 165, 185];

    fn input() -> UserInput {
        UserInput {
            name: Some("Me".into()),
            weight: Some(70.0),
            height: Some(175),
            birthday: Some("1980-02-29".into()),
            gender: Some(Gender::Female),
        }
    }

    fn zones(method: ZoneMethod, zones: Option<[i64; 5]>) -> ZonesInput {
        ZonesInput {
            vo2max: 40.0,
            hr_min: Some(50),
            hr_max: Some(185),
            method,
            zones,
        }
    }

    /// All details but the zones, which are still as for a new user.
    fn save_details(conn: &Connection) {
        users::save(conn, &input()).unwrap();
        conn.execute("UPDATE users SET hr_min = 50, hr_max = 185", [])
            .unwrap();
    }

    fn send(conn: &mut Connection, changes: Value) -> AppResult<()> {
        apply(conn, &serde_json::from_value(changes).unwrap())
    }

    /// Makes all times ones that a change now is told from.
    fn age_stamps(conn: &Connection) {
        conn.execute_batch(
            "UPDATE users SET birthday_changed = 1, gender_changed = 2, weight_changed = 3,
                hr_max_changed = 4, hr_min_changed = 5, zones_changed = 6",
        )
        .unwrap();
    }

    fn stamps(conn: &Connection) -> [Option<i64>; 6] {
        let d = read(conn).unwrap();
        [
            d.birthday.changed,
            d.sex.changed,
            d.weight.changed,
            d.maximum_heart_rate.changed,
            d.minimum_heart_rate.changed,
            d.zones.changed,
        ]
    }

    /// Which of the details [`age_stamps`] was called for changed since.
    fn changed(conn: &Connection) -> Vec<usize> {
        let now = chrono::Utc::now().timestamp();
        let stamps = stamps(conn).into_iter().map(Option::unwrap).enumerate();
        stamps
            .filter(|(i, at)| *at != *i as i64 + 1)
            .map(|(i, at)| {
                assert!((at - now).abs() < 60, "{i}: {at}");
                i
            })
            .collect()
    }

    #[test]
    fn nothing_is_known_without_a_user() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        let nothing = json!({ "value": null, "changed": null });
        assert_eq!(
            serde_json::to_value(read(&conn).unwrap()).unwrap(),
            json!({
                "birthday": nothing, "sex": nothing, "weight": nothing,
                "maximumHeartRate": nothing, "minimumHeartRate": nothing,
                "restingHeartRate": nothing, "zones": nothing,
            })
        );
        // An empty profile says nothing either; it did not remove anything.
        users::save(&conn, &UserInput::default()).unwrap();
        assert_eq!(stamps(&conn), [None; 6]);
    }

    #[test]
    fn a_stored_zero_is_no_value() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        // As earlier versions stored missing numbers.
        conn.execute(
            "INSERT INTO users (weight, hr_max, hr_min) VALUES (0, 0, 0)",
            [],
        )
        .unwrap();
        let details = read(&conn).unwrap();
        assert_eq!(details.weight.value, None);
        assert_eq!(details.maximum_heart_rate.value, None);
        assert_eq!(details.minimum_heart_rate.value, None);
    }

    #[test]
    fn notes_when_each_detail_changes_or_is_removed() {
        let db = Db::open_in_memory().unwrap();
        let conn = db.conn().unwrap();
        save_details(&conn);
        let first = stamps(&conn);
        assert!(first[..5].iter().all(Option::is_some));
        assert_eq!(first[5], None);
        age_stamps(&conn);
        // Saving the same again is no change, nor is what stays on the Mac.
        let same = UserInput {
            name: None,
            height: None,
            ..input()
        };
        users::save(&conn, &same).unwrap();
        assert_eq!(changed(&conn), [0; 0]);

        type Edit = fn(&mut UserInput);
        let edits: [(usize, Edit, Edit); 3] = [
            (
                0,
                |i| i.birthday = Some("1980-03-01".into()),
                |i| i.birthday = None,
            ),
            (1, |i| i.gender = Some(Gender::Male), |i| i.gender = None),
            (2, |i| i.weight = Some(71.0), |i| i.weight = None),
        ];
        for (index, change, remove) in edits {
            for edit in [change, remove] {
                users::save(&conn, &input()).unwrap();
                age_stamps(&conn);
                let mut edited = input();
                edit(&mut edited);
                users::save(&conn, &edited).unwrap();
                assert_eq!(changed(&conn), [index]);
            }
        }

        users::save(&conn, &input()).unwrap();
        for (method, bounds) in [
            (ZoneMethod::Custom, Some(BOUNDS)),
            (ZoneMethod::Karvonen, None),
        ] {
            age_stamps(&conn);
            users::save_zones(&conn, &zones(method, bounds)).unwrap();
            assert_eq!(changed(&conn), [5]);
        }
        // Each of the own limits by itself.
        for index in 0..BOUNDS.len() {
            let mut moved = BOUNDS;
            moved[index] += 1;
            for bounds in [moved, BOUNDS] {
                age_stamps(&conn);
                users::save_zones(&conn, &zones(ZoneMethod::Karvonen, Some(bounds))).unwrap();
                assert_eq!(changed(&conn), [5], "limit {index}");
            }
        }
        // The heart rates are saved with the zones, each a change of its own.
        for (index, hr_min, hr_max) in [
            (3, Some(50), Some(186)),
            (3, Some(50), None),
            (4, Some(51), None),
            (4, None, None),
        ] {
            age_stamps(&conn);
            let edited = ZonesInput {
                hr_min,
                hr_max,
                ..zones(ZoneMethod::Karvonen, None)
            };
            users::save_zones(&conn, &edited).unwrap();
            assert_eq!(changed(&conn), [index]);
        }
    }

    #[test]
    fn stores_what_the_iphone_changes_and_nothing_else() {
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        users::save(&conn, &input()).unwrap();
        users::save_zones(&conn, &zones(ZoneMethod::Custom, Some(BOUNDS))).unwrap();
        age_stamps(&conn);
        send(
            &mut conn,
            json!({
                "birthday": { "value": "2000-12-01", "seen": 1 },
                "weight": { "value": 72.1, "seen": 3 },
                "zones": { "value": { "method": "percentMax", "bounds": null }, "seen": 6 },
            }),
        )
        .unwrap();
        let user = users::get(&conn).unwrap().unwrap();
        assert_eq!(user.birthday.as_deref(), Some("2000-12-01"));
        assert_eq!(user.weight, Some(72.1));
        assert_eq!(user.zone_method, ZoneMethod::PercentMax);
        // Own bounds stay when another method is chosen.
        assert_eq!(user.custom_zones, Some(BOUNDS));
        assert_eq!(changed(&conn), [0, 2, 5]);
        // The rest is none of its business.
        assert_eq!(user.name.as_deref(), Some("Me"));
        assert_eq!((user.height, user.vo2max), (Some(175), Some(40.0)));
        assert_eq!((user.hr_min, user.hr_max), (Some(50), Some(185)));
        assert_eq!(user.gender, Some(Gender::Female));
    }

    #[test]
    fn removes_what_the_iphone_removed() {
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        users::save(&conn, &input()).unwrap();
        users::save_zones(&conn, &zones(ZoneMethod::Karvonen, Some(BOUNDS))).unwrap();
        age_stamps(&conn);
        let gone = |seen: i64| json!({ "value": null, "seen": seen });
        send(
            &mut conn,
            json!({
                "birthday": gone(1), "sex": gone(2), "weight": gone(3),
                "maximumHeartRate": gone(4), "minimumHeartRate": gone(5), "zones": gone(6),
            }),
        )
        .unwrap();
        let user = users::get(&conn).unwrap().unwrap();
        assert_eq!(user.birthday, None);
        assert_eq!((user.gender, user.weight), (None, None));
        assert_eq!((user.hr_min, user.hr_max), (None, None));
        assert_eq!((user.custom_zones, user.zones), (None, None));
        let left = read(&conn).unwrap();
        assert_eq!(left.zones.value, None);
        assert_eq!(changed(&conn), [0, 1, 2, 3, 4, 5]);
        assert_eq!(user.name.as_deref(), Some("Me"));
    }

    #[test]
    fn keeps_what_changed_here_meanwhile() {
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        save_details(&conn);
        age_stamps(&conn);
        send(
            &mut conn,
            json!({
                "birthday": { "value": null, "seen": null },
                "sex": { "value": "male", "seen": 9 },
                "weight": { "value": null, "seen": 9 },
                "maximumHeartRate": { "value": 190, "seen": 9 },
                "minimumHeartRate": { "value": 48, "seen": 5 },
                "zones": { "value": { "method": "percentMax", "bounds": null }, "seen": null },
            }),
        )
        .unwrap();
        assert_eq!(changed(&conn), [4]);
    }

    #[test]
    fn an_older_iphone_calls_the_minimum_the_resting_heart_rate() {
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        save_details(&conn);
        age_stamps(&conn);
        let details = serde_json::to_value(read(&conn).unwrap()).unwrap();
        let minimum = json!({ "value": 50, "changed": 5 });
        assert_eq!(details["minimumHeartRate"], minimum);
        assert_eq!(details["restingHeartRate"], minimum);

        let hr_min = |conn: &Connection| users::get(conn).unwrap().unwrap().hr_min;
        let old =
            |value: i64, seen: i64| json!({ "restingHeartRate": { "value": value, "seen": seen } });
        // Refused as under the new name.
        assert!(send(&mut conn, old(185, 5)).is_err());
        send(&mut conn, old(48, 9)).unwrap();
        assert_eq!(hr_min(&conn), Some(50));
        send(&mut conn, old(48, 5)).unwrap();
        assert_eq!(hr_min(&conn), Some(48));

        // A newer one sends both names, for an older Mac.
        age_stamps(&conn);
        let change = json!({ "value": 52, "seen": 5 });
        send(
            &mut conn,
            json!({ "minimumHeartRate": change, "restingHeartRate": change }),
        )
        .unwrap();
        assert_eq!(hr_min(&conn), Some(52));
    }

    #[test]
    fn creates_the_user_for_the_first_detail() {
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        send(
            &mut conn,
            json!({ "sex": { "value": "male", "seen": null } }),
        )
        .unwrap();
        let user = users::get(&conn).unwrap().unwrap();
        assert_eq!((user.gender, user.weight), (Some(Gender::Male), None));
    }

    #[test]
    fn stores_nothing_of_what_cannot_be_right() {
        let db = Db::open_in_memory().unwrap();
        let mut conn = db.conn().unwrap();
        save_details(&conn);
        age_stamps(&conn);
        for (name, seen, value) in [
            ("birthday", 1, json!("01.12.2000")),
            ("birthday", 1, json!("2999-01-01")),
            ("weight", 3, json!(0)),
            ("maximumHeartRate", 4, json!(0)),
            // Not above the minimum here.
            ("maximumHeartRate", 4, json!(50)),
            ("minimumHeartRate", 5, json!(185)),
            ("zones", 6, json!({ "method": "custom", "bounds": null })),
            (
                "zones",
                6,
                json!({ "method": "custom", "bounds": [110, 110, 150, 165, 185] }),
            ),
        ] {
            let changes = json!({
                "sex": { "value": "male", "seen": 2 },
                name: { "value": value, "seen": seen },
            });
            assert!(
                matches!(send(&mut conn, changes), Err(AppError::Invalid(_))),
                "{name}: {value}"
            );
        }
        assert_eq!(changed(&conn), [0; 0]);
        // A forgotten field is no removal.
        for incomplete in [json!({ "seen": 3 }), json!({ "value": null })] {
            let changes = json!({ "weight": incomplete });
            assert!(serde_json::from_value::<Changes>(changes).is_err());
        }
    }
}
