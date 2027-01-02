//! SQLite schema migrations.
//!
//! Versions 1–55 are the history existing databases went through, so they stay word for word as
//! they are. Applied versions are recorded in `schema_version`. New migrations go at the end with
//! a higher version number and must only add to the schema, so that an older version of the app
//! can still open the database.
//!
//! Number 67 was given twice, here and on the branch `fix/ai-coach`, which cleans up after the first
//! version with it. The one here keeps the number, as released databases have it, and
//! `db::migrate` adds it to a database that has the other one. That one has to go to the end when the
//! branches come together, and must not fail where it already ran.

/// Gives a table what its entries need to be synced with the iPhone (`db::synced`): `uid`, the same
/// on both devices, and `changed_at`, Unix seconds. `$made` is when an entry from before was made.
/// Triggers keep both, so every writer is covered. A change is always later than the one
/// before it, even if the clock was set back. `$column`s are what counts as one.
macro_rules! synced {
    ($table:literal, $made:literal, $($column:literal),+) => {
        concat!(
            "ALTER TABLE ", $table, " ADD COLUMN uid TEXT;
ALTER TABLE ", $table, " ADD COLUMN changed_at INTEGER;
UPDATE ", $table, " SET uid = lower(hex(randomblob(16))), changed_at = COALESCE(", $made, ", 0);
CREATE UNIQUE INDEX ", $table, "_uid ON ", $table, " (uid);
CREATE TRIGGER ", $table, "_added AFTER INSERT ON ", $table, "
BEGIN
    UPDATE ", $table, " SET uid = lower(hex(randomblob(16))),
        changed_at = CAST(strftime('%s', 'now') AS INTEGER) WHERE id = NEW.id;
END;
CREATE TRIGGER ", $table, "_changed AFTER UPDATE ON ", $table, "
WHEN 0", $(" OR OLD.", $column, " IS NOT NEW.", $column),+, "
BEGIN
    UPDATE ", $table, " SET changed_at =
        MAX(CAST(strftime('%s', 'now') AS INTEGER), OLD.changed_at + 1) WHERE id = NEW.id;
END;
CREATE TRIGGER ", $table, "_deleted AFTER DELETE ON ", $table, "
BEGIN
    INSERT OR IGNORE INTO deleted_entries (kind, uid) VALUES ('", $table, "', OLD.uid);
END;"
        )
    };
}

/// Notes when the `$column` of an activity in `$table` is chosen. It is no choice if it goes because
/// its row in `$gear` is gone.
macro_rules! gear_chosen {
    ($table:literal, $column:literal, $gear:literal) => {
        concat!(
            "CREATE TRIGGER ",
            $table,
            "_gear_chosen AFTER UPDATE OF ",
            $column,
            " ON ",
            $table,
            "
WHEN OLD.",
            $column,
            " IS NOT NEW.",
            $column,
            " AND (NEW.",
            $column,
            " IS NOT NULL
    OR EXISTS (SELECT 1 FROM ",
            $gear,
            " WHERE id = OLD.",
            $column,
            "))
BEGIN
    UPDATE activities SET gear_changed =
        MAX(CAST(strftime('%s', 'now') AS INTEGER), COALESCE(gear_changed, 0) + 1)
    WHERE id = NEW.activity_id;
END"
        )
    };
}

/// The migration that adds where the activities come from.
pub const SOURCES: i64 = 67;

/// `(version, statements)`, applied in order for every version above the current one.
pub const MIGRATIONS: &[(i64, &[&str])] = &[
    (
        1,
        &[r#"CREATE TABLE IF NOT EXISTS runs (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    date TEXT NOT NULL,
    month TEXT,
    year TEXT,
    start_time TEXT NOT NULL,
    distance REAL NOT NULL,
    total_time TEXT NOT NULL,
    elevation_gain INTEGER NOT NULL,
    avg_speed REAL NOT NULL,
    avg_steps INTEGER,
    total_steps INTEGER,
    avg_power INTEGER,
    avg_heart_rate INTEGER,
    avg_pace TEXT,
    fastest_pace TEXT,
    slowest_pace TEXT,
    pause TEXT,
    activity TEXT NOT NULL,
    track_img TEXT,
    elevation_img TEXT,
    map_html TEXT,
    comment TEXT,
    photo TEXT
);"#],
    ),
    (
        2,
        &[r#"CREATE TABLE IF NOT EXISTS activities (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    date_time TEXT NOT NULL,
    distance REAL NOT NULL,
    activity_type TEXT NOT NULL,
    comment TEXT
);"#],
    ),
    (
        3,
        &[r#"CREATE TABLE IF NOT EXISTS run_details (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    activity_id INTEGER NOT NULL,
    segment_number INTEGER NOT NULL,
    heart_rate INTEGER,
    speed REAL,
    pace REAL,
    pause_time REAL,
    FOREIGN KEY (activity_id) REFERENCES activities(id)
);"#],
    ),
    (
        4,
        &[r#"CREATE TABLE IF NOT EXISTS best_performances (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    activity_id INTEGER NOT NULL,
    distance REAL NOT NULL,
    best_time REAL NOT NULL,
    date_time TEXT NOT NULL,
    FOREIGN KEY (activity_id) REFERENCES activities(id)
);"#],
    ),
    (
        5,
        &[
            r#"ALTER TABLE runs ADD COLUMN activity_id INTEGER REFERENCES activities(id)"#,
            r#"CREATE TABLE IF NOT EXISTS media (id INTEGER PRIMARY KEY AUTOINCREMENT, activity_id INTEGER NOT NULL, media_type TEXT NOT NULL, file_path TEXT NOT NULL, FOREIGN KEY (activity_id) REFERENCES activities(id))"#,
        ],
    ),
    (
        7,
        &[r#"CREATE TABLE IF NOT EXISTS cycling (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    activity_id INTEGER NOT NULL,
    date TEXT NOT NULL,
    month TEXT,
    year TEXT,
    start_time TEXT NOT NULL,
    distance REAL NOT NULL,
    total_time TEXT NOT NULL,
    elevation_gain INTEGER NOT NULL,
    avg_speed REAL NOT NULL,
    avg_power INTEGER,
    avg_heart_rate INTEGER,
    avg_pace TEXT,
    fastest_pace TEXT,
    slowest_pace TEXT,
    pause TEXT,
    activity TEXT NOT NULL,
    track_img TEXT,
    elevation_img TEXT,
    map_html TEXT,
    FOREIGN KEY (activity_id) REFERENCES activities(id)
)"#],
    ),
    (
        8,
        &[r#"CREATE TABLE IF NOT EXISTS cycling_details (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    activity_id INTEGER NOT NULL,
    segment_number INTEGER NOT NULL,
    heart_rate INTEGER,
    avg_power INTEGER,
    speed REAL,
    pace REAL,
    pause_time REAL,
    FOREIGN KEY (activity_id) REFERENCES activities(id)
);"#],
    ),
    (
        10,
        &[
            r#"INSERT INTO activities (date_time, distance, activity_type, comment) SELECT date, distance, activity, comment FROM runs"#,
            r#"UPDATE runs SET activity_id = (SELECT id FROM activities WHERE activities.date_time = runs.date AND activities.distance = runs.distance AND activities.activity_type = runs.activity)"#,
            r#"INSERT INTO media (activity_id, media_type, file_path) SELECT runs.activity_id, 'image', runs.photo FROM runs WHERE runs.photo IS NOT NULL AND runs.photo != ''"#,
            r#"ALTER TABLE runs DROP COLUMN comment"#,
            r#"ALTER TABLE runs DROP COLUMN photo"#,
        ],
    ),
    (
        11,
        &[
            r#"INSERT INTO cycling (activity_id, date, month, year, start_time, distance, total_time, elevation_gain, avg_speed, avg_power, avg_heart_rate, avg_pace, fastest_pace, slowest_pace, pause, activity, track_img, elevation_img, map_html)
   SELECT activity_id, date, strftime('%m', date), strftime('%Y', date), start_time, distance, total_time,
   elevation_gain, avg_speed, avg_power, avg_heart_rate, avg_pace, fastest_pace, slowest_pace, pause,
   activity, track_img, elevation_img, map_html FROM runs WHERE activity = 'Biking'"#,
        ],
    ),
    (12, &[r#"ALTER TABLE activities ADD COLUMN title TEXT"#]),
    (
        13,
        &[
            r#"UPDATE activities SET title = activity_type || ' - ' || date_time"#,
            r#"ALTER TABLE activities ADD COLUMN time TEXT"#,
            r#"UPDATE activities SET time = (SELECT start_time FROM runs WHERE runs.activity_id = activities.id)"#,
        ],
    ),
    (
        14,
        &[r#"CREATE TABLE IF NOT EXISTS settings (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL,
    age INTEGER CHECK (age >= 0),
    weight REAL CHECK (weight > 0),
    height REAL CHECK (height > 0),
    image TEXT
);"#],
    ),
    (
        15,
        &[r#"CREATE TABLE IF NOT EXISTS shoes (
     id INTEGER PRIMARY KEY AUTOINCREMENT,
     name TEXT NOT NULL,
     distance REAL CHECK (distance >= 0),
     status TEXT,
     image TEXT
);"#],
    ),
    (
        16,
        &[r#"CREATE TABLE IF NOT EXISTS bikes (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL,
    weight REAL CHECK (weight > 0),
    distance REAL CHECK (distance >= 0),
    status TEXT,
    image TEXT
);"#],
    ),
    (
        17,
        &[
            r#"ALTER TABLE runs ADD COLUMN shoe_id INTEGER REFERENCES shoes(id) ON DELETE SET NULL"#,
            r#"ALTER TABLE cycling ADD COLUMN bike_id INTEGER REFERENCES bikes(id) ON DELETE SET NULL"#,
            r#"ALTER TABLE activities DROP COLUMN date_time"#,
        ],
    ),
    (
        18,
        &[r#"ALTER TABLE best_performances ADD COLUMN activity_type TEXT"#],
    ),
    (
        19,
        &[
            r#"ALTER TABLE activities ADD COLUMN duration"#,
            r#"UPDATE activities SET duration = (SELECT total_time FROM runs WHERE runs.activity_id = activities.id)"#,
        ],
    ),
    (
        20,
        &[
            r#"ALTER TABLE activities ADD COLUMN duration_new INTEGER"#,
            r#"UPDATE activities SET duration_new = ((substr(total_time, 1, 2) * 3600) + (substr(total_time, 4, 2) * 60) + (substr(total_time, 7, 2))) FROM runs WHERE activities.id = runs.activity_id"#,
            r#"ALTER TABLE activities DROP COLUMN duration"#,
            r#"ALTER TABLE activities RENAME COLUMN duration_new TO duration"#,
        ],
    ),
    (
        22,
        &[
            r#"ALTER TABLE activities ADD COLUMN date_time_new INTEGER"#,
            r#"UPDATE activities SET date_time_new = (SELECT strftime('%s', substr(runs.date, 1, 4) || '-' || substr(runs.date, 6, 2) || '-' || substr(runs.date, 9, 2) || ' ' ||  runs.start_time || ':00') FROM runs WHERE runs.activity_id = activities.id)"#,
            r#"ALTER TABLE activities RENAME COLUMN date_time_new TO date"#,
        ],
    ),
    (
        23,
        &[
            r#"ALTER TABLE runs DROP COLUMN date"#,
            r#"ALTER TABLE runs DROP COLUMN month"#,
            r#"ALTER TABLE runs DROP COLUMN year"#,
            r#"ALTER TABLE runs DROP COLUMN start_time"#,
            r#"ALTER TABLE runs DROP COLUMN total_time"#,
            r#"ALTER TABLE runs DROP COLUMN distance"#,
            r#"ALTER TABLE runs DROP COLUMN activity"#,
        ],
    ),
    (
        24,
        &[
            r#"ALTER TABLE cycling DROP COLUMN date"#,
            r#"ALTER TABLE cycling DROP COLUMN month"#,
            r#"ALTER TABLE cycling DROP COLUMN year"#,
            r#"ALTER TABLE cycling DROP COLUMN start_time"#,
            r#"ALTER TABLE cycling DROP COLUMN total_time"#,
            r#"ALTER TABLE cycling DROP COLUMN distance"#,
            r#"ALTER TABLE cycling DROP COLUMN activity"#,
        ],
    ),
    (
        25,
        &[r#"CREATE TABLE IF NOT EXISTS walking (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    activity_id INTEGER NOT NULL,
    elevation_gain INTEGER NOT NULL,
    avg_speed REAL NOT NULL,
    avg_power INTEGER,
    avg_heart_rate INTEGER,
    avg_pace TEXT,
    fastest_pace TEXT,
    slowest_pace TEXT,
    pause TEXT,
    track_img TEXT,
    elevation_img TEXT,
    map_html TEXT,
    FOREIGN KEY (activity_id) REFERENCES activities(id)
)"#],
    ),
    (
        26,
        &[
            r#"ALTER TABLE walking ADD COLUMN avg_steps INTEGER"#,
            r#"ALTER TABLE cycling ADD COLUMN total_steps INTEGER"#,
        ],
    ),
    (
        27,
        &[
            r#"ALTER TABLE cycling DROP COLUMN total_steps"#,
            r#"ALTER TABLE walking ADD COLUMN total_steps INTEGER"#,
        ],
    ),
    (
        28,
        &[
            r#"ALTER TABLE activities ADD COLUMN calories INTEGER"#,
            r#"ALTER TABLE settings ADD COLUMN max_heart_rate INTEGER"#,
        ],
    ),
    (
        29,
        &[r#"CREATE TABLE IF NOT EXISTS heart_rate_zones (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    zone INTEGER NOT NULL CHECK (zone BETWEEN 1 AND 5),
    name TEXT NOT NULL,
    lower_bound INTEGER NOT NULL,
    upper_bound INTEGER NOT NULL
)"#],
    ),
    (30, &[r#"ALTER TABLE activities ADD COLUMN file_id TEXT"#]),
    (
        32,
        &[r#"UPDATE activities
 SET file_id = CASE
     WHEN runs.track_img IS NULL OR runs.track_img = '' THEN NULL
     ELSE substr(
         runs.track_img,
         instr(runs.track_img, 'images/') + 7,
         instr(runs.track_img, '_track.png') - (instr(runs.track_img, 'images/') + 7)
     )
 END
 FROM runs  -- Join with runs table
 WHERE runs.activity_id = activities.id
 AND runs.track_img LIKE '%/images/%_track.png%'"#],
    ),
    (
        33,
        &[r#"UPDATE activities
 SET file_id = CASE
     WHEN cycling.track_img IS NULL OR cycling.track_img = '' THEN NULL
     ELSE substr(
         cycling.track_img,
         instr(cycling.track_img, 'images/') + 7,
         instr(cycling.track_img, '_track.png') - (instr(cycling.track_img, 'images/') + 7)
     )
 END
 FROM cycling  -- Join with runs table
 WHERE cycling.activity_id = activities.id
 AND cycling.track_img LIKE '%/images/%_track.png%'"#],
    ),
    (
        34,
        &[r#"UPDATE activities
 SET file_id = CASE
     WHEN walking.track_img IS NULL OR walking.track_img = '' THEN NULL
     ELSE substr(
         walking.track_img,
         instr(walking.track_img, 'images/') + 7,
         instr(walking.track_img, '_track.png') - (instr(walking.track_img, 'images/') + 7)
     )
 END
 FROM walking  -- Join with runs table
 WHERE walking.activity_id = activities.id
 AND walking.track_img LIKE '%/images/%_track.png%'"#],
    ),
    (
        35,
        &[
            r#"DROP TABLE IF EXISTS run_details"#,
            r#"DROP TABLE IF EXISTS cycling_details"#,
        ],
    ),
    (
        36,
        &[r#"CREATE TABLE IF NOT EXISTS activity_details (
    activity_id TEXT,
    segment_id INTEGER,
    seg_latitude REAL,
    seg_longitude REAL,
    seg_avg_heart_rate REAL,
    seg_avg_power REAL,
    seg_avg_speed REAL,
    seg_avg_pace REAL,
    seg_avg_steps REAL,
    seg_distance REAL,
    seg_time_start TEXT,
    seg_time_end TEXT,
    PRIMARY KEY (activity_id, segment_id)
)"#],
    ),
    (
        37,
        &[r#"CREATE TABLE IF NOT EXISTS weather (
    activity_id TEXT PRIMARY KEY,
    max_temp REAL,
    min_temp REAL,
    precipitation REAL,
    max_wind_speed REAL
)"#],
    ),
    (
        38,
        &[r#"ALTER TABLE activity_details ADD COLUMN seg_elevation_gain REAL"#],
    ),
    (
        39,
        &[r#"ALTER TABLE activities ADD COLUMN elevation_gain TEXT"#],
    ),
    (
        40,
        &[r#"UPDATE activities
SET elevation_gain = (
    SELECT runs.elevation_gain
    FROM runs
    WHERE runs.activity_id = activities.id
)"#],
    ),
    (
        41,
        &[r#"UPDATE activities
SET elevation_gain = (
    SELECT cycling.elevation_gain
    FROM cycling
    WHERE cycling.activity_id = activities.id
)"#],
    ),
    (
        42,
        &[r#"UPDATE activities
SET elevation_gain = (
    SELECT walking.elevation_gain
    FROM walking
    WHERE walking.activity_id = activities.id
)"#],
    ),
    (
        44,
        &[r#"CREATE TABLE activities_new (
    id INTEGER PRIMARY KEY,
    distance REAL,
    activity_type TEXT,
    comment TEXT,
    title TEXT,
    duration INTEGER,
    date INTEGER,
    calories INTEGER,
    file_id TEXT,
    elevation_gain REAL
)"#],
    ),
    (
        45,
        &[
            r#"INSERT INTO activities_new (id, distance, activity_type, comment, title, duration, date, calories, file_id, elevation_gain) SELECT id, distance, activity_type, comment, title, duration, date, calories, file_id, elevation_gain FROM activities"#,
            r#"DROP TABLE activities"#,
            r#"ALTER TABLE activities_new RENAME TO activities"#,
        ],
    ),
    (
        46,
        &[r#"ALTER TABLE weather ADD COLUMN weather_code INTEGER DEFAULT 0"#],
    ),
    (
        47,
        &[r#"CREATE TABLE IF NOT EXISTS users (
    id INTEGER PRIMARY KEY,
    name TEXT,
    weight REAL,
    age INTEGER,
    height INTEGER,
    hr_min INTEGER,
    hr_max INTEGER,
    vo2max REAL,
    zone1 INTEGER,
    zone2 INTEGER,
    zone3 INTEGER,
    zone4 INTEGER,
    zone5 INTEGER
)"#],
    ),
    (
        48,
        &[
            r#"ALTER TABLE bikes DROP COLUMN status"#,
            r#"ALTER TABLE shoes DROP COLUMN status"#,
            r#"ALTER TABLE bikes ADD COLUMN status BOOLEAN DEFAULT 1"#,
            r#"ALTER TABLE shoes ADD COLUMN status BOOLEAN DEFAULT 1"#,
        ],
    ),
    (49, &[r#"ALTER TABLE users ADD COLUMN birthday TEXT"#]),
    (
        50,
        &[
            r#"ALTER TABLE activities ADD COLUMN edited BOOLEAN DEFAULT 0"#,
            r#"ALTER TABLE activities ADD COLUMN new BOOLEAN DEFAULT 0"#,
        ],
    ),
    (
        51,
        &[r#"CREATE TABLE IF NOT EXISTS activity_charts (
 id INTEGER PRIMARY KEY AUTOINCREMENT,
 activity_id INTEGER NOT NULL, chart_type TEXT NOT NULL,
 file_path TEXT NOT NULL,
 FOREIGN KEY (activity_id) REFERENCES activities(id))"#],
    ),
    (
        52,
        &[
            r#"ALTER TABLE walking ADD COLUMN shoe_id INTEGER REFERENCES shoes(id) ON DELETE SET NULL"#,
        ],
    ),
    (
        53,
        &[r#"ALTER TABLE activities ADD COLUMN type_detail TEXT"#],
    ),
    (
        54,
        &[r#"CREATE TABLE IF NOT EXISTS goals (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    goal_type TEXT NOT NULL,
    activity_types TEXT, -- comma-separated: 'run,walk'
    parameters TEXT NOT NULL -- JSON blob (flexible per goal_type)
)"#],
    ),
    (
        55,
        &[r#"CREATE TABLE IF NOT EXISTS achievements (
    id INTEGER PRIMARY KEY,
    goal_id INTEGER REFERENCES goals(id),
    start_date TEXT NOT NULL,
    end_date TEXT NOT NULL,
    result TEXT NOT NULL
)"#],
    ),
    // From here on migrations only add to the schema, see above.
    (
        56,
        &[r#"CREATE TABLE IF NOT EXISTS connector_links (
    activity_id INTEGER NOT NULL,
    connector TEXT NOT NULL,
    remote_id TEXT,
    direction TEXT NOT NULL,
    linked_at INTEGER NOT NULL,
    PRIMARY KEY (activity_id, connector)
)"#],
    ),
    // "male" or "female", for comparing VO2max with people of the same age and sex.
    (57, &[r#"ALTER TABLE users ADD COLUMN gender TEXT"#]),
    // Summaries written by a local AI model, cached per activity.
    (
        58,
        &[r#"CREATE TABLE IF NOT EXISTS ai_summaries (
    activity_id INTEGER PRIMARY KEY,
    model TEXT NOT NULL,
    text TEXT NOT NULL,
    created INTEGER NOT NULL
)"#],
    ),
    // One-time corrections of stored values, by name, so each runs once.
    (
        59,
        &[r#"CREATE TABLE IF NOT EXISTS data_fixes (
    name TEXT PRIMARY KEY,
    applied INTEGER NOT NULL
)"#],
    ),
    // Route segments marked on a map, and every pass over them found in the activities.
    (
        60,
        &[
            r#"CREATE TABLE IF NOT EXISTS route_segments (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    title TEXT NOT NULL,
    view TEXT NOT NULL,
    source_activity_id INTEGER,
    created INTEGER NOT NULL,
    distance REAL NOT NULL,
    elevation_gain REAL NOT NULL,
    elevation_loss REAL NOT NULL,
    avg_grade REAL NOT NULL,
    max_grade REAL NOT NULL,
    min_elevation REAL NOT NULL,
    max_elevation REAL NOT NULL,
    points TEXT NOT NULL
)"#,
            r#"CREATE TABLE IF NOT EXISTS segment_efforts (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    segment_id INTEGER NOT NULL,
    activity_id INTEGER NOT NULL,
    start_km REAL NOT NULL,
    end_km REAL NOT NULL,
    elapsed REAL NOT NULL,
    avg_heart_rate REAL,
    date INTEGER NOT NULL
)"#,
            "CREATE INDEX IF NOT EXISTS segment_efforts_segment ON segment_efforts (segment_id, elapsed)",
            "CREATE INDEX IF NOT EXISTS segment_efforts_activity ON segment_efforts (activity_id)",
        ],
    ),
    // Goals set by the user: when they were made and whether they are put away.
    (
        61,
        &[
            "ALTER TABLE goals ADD COLUMN archived BOOLEAN NOT NULL DEFAULT 0",
            "ALTER TABLE goals ADD COLUMN created INTEGER",
        ],
    ),
    // Training plans with their sessions, and AI notes on them.
    (
        62,
        &[
            r#"CREATE TABLE IF NOT EXISTS training_plans (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL,
    target TEXT NOT NULL,
    distance REAL,
    target_time INTEGER,
    start_date TEXT NOT NULL,
    weeks INTEGER NOT NULL,
    days TEXT NOT NULL,
    long_day INTEGER NOT NULL,
    baseline TEXT NOT NULL,
    goal_id INTEGER,
    archived BOOLEAN NOT NULL DEFAULT 0,
    created INTEGER NOT NULL
)"#,
            r#"CREATE TABLE IF NOT EXISTS training_sessions (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    plan_id INTEGER NOT NULL REFERENCES training_plans (id) ON DELETE CASCADE,
    date TEXT NOT NULL,
    week INTEGER NOT NULL,
    phase TEXT NOT NULL,
    kind TEXT NOT NULL,
    distance REAL NOT NULL,
    pace_fast REAL,
    pace_slow REAL,
    structure TEXT,
    note TEXT NOT NULL DEFAULT '',
    edited BOOLEAN NOT NULL DEFAULT 0,
    skipped BOOLEAN NOT NULL DEFAULT 0,
    activity_id INTEGER,
    unlinked BOOLEAN NOT NULL DEFAULT 0
)"#,
            "CREATE INDEX IF NOT EXISTS training_sessions_plan ON training_sessions (plan_id, date)",
            r#"CREATE TABLE IF NOT EXISTS training_notes (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    plan_id INTEGER NOT NULL,
    week INTEGER,
    session_id INTEGER,
    model TEXT NOT NULL,
    text TEXT NOT NULL,
    created INTEGER NOT NULL
)"#,
            "CREATE INDEX IF NOT EXISTS training_notes_plan ON training_notes (plan_id)",
        ],
    ),
    // Simplified GPS tracks for the route heat map, built once per activity.
    (
        63,
        &[r#"CREATE TABLE IF NOT EXISTS activity_tracks (
    activity_id INTEGER PRIMARY KEY,
    version INTEGER NOT NULL,
    polyline TEXT NOT NULL
)"#],
    ),
    // How the heart-rate zones are set: "custom" (zone1–zone5), "percentMax" or "karvonen".
    (
        64,
        &[r#"ALTER TABLE users ADD COLUMN zone_method TEXT NOT NULL DEFAULT 'custom'"#],
    ),
    // Grade-adjusted pace of runs and walks ("MM:SS", like avg_pace) and of each split
    // (min/km, like seg_avg_pace).
    (
        65,
        &[
            r#"ALTER TABLE runs ADD COLUMN avg_gap TEXT"#,
            r#"ALTER TABLE walking ADD COLUMN avg_gap TEXT"#,
            r#"ALTER TABLE activity_details ADD COLUMN seg_avg_gap REAL"#,
        ],
    ),
    // Place name of the start from Nominatim, and the point that was looked up (set even
    // when no name was found, so each activity is looked up once).
    (
        66,
        &[
            r#"ALTER TABLE activities ADD COLUMN location TEXT"#,
            r#"ALTER TABLE activities ADD COLUMN location_latitude REAL"#,
            r#"ALTER TABLE activities ADD COLUMN location_longitude REAL"#,
        ],
    ),
    // Where each activity comes from, and the sources of deleted ones so they stay deleted.
    // Garmin downloads carry their ID in the file name (`garmin_activity_{date}_{id}`);
    // everything else came from a file. See `db::sources`.
    (
        SOURCES,
        &[
            r#"ALTER TABLE activities ADD COLUMN source TEXT"#,
            r#"ALTER TABLE activities ADD COLUMN source_id TEXT"#,
            // First time in the file; existing activities get it from their archive
            // (data fix "file-start").
            r#"ALTER TABLE activities ADD COLUMN file_start INTEGER"#,
            r#"UPDATE activities SET source = 'garmin', source_id = substr(file_id, 28)
WHERE file_id GLOB 'garmin_activity_????-??-??_?*' AND substr(file_id, 28) NOT GLOB '*[^0-9]*'"#,
            r#"UPDATE activities SET source = 'file', source_id = NULLIF(file_id, '')
WHERE source IS NULL"#,
            r#"CREATE TABLE IF NOT EXISTS deleted_sources (
    source TEXT NOT NULL,
    source_id TEXT NOT NULL,
    start INTEGER NOT NULL,
    -- 0: the ID counts only for a copy starting at about `start`.
    id_tells INTEGER NOT NULL,
    deleted_at INTEGER NOT NULL,
    PRIMARY KEY (source, source_id, start)
)"#,
            // Other copies of an activity, skipped on import as similar. `connector_links`
            // holds one ID per service only.
            r#"CREATE TABLE IF NOT EXISTS skipped_sources (
    activity_id INTEGER NOT NULL,
    source TEXT NOT NULL,
    source_id TEXT NOT NULL,
    start INTEGER NOT NULL,
    PRIMARY KEY (activity_id, source, source_id, start)
)"#,
        ],
    ),
    // When each activity last changed (Unix seconds), so the iPhone is told what is new and the
    // last change wins (`iphone`). Triggers keep it, so every writer is covered. Activities
    // from before count as changed when they took place, those edited by hand as changed now: when
    // that was isn't known, and an older version must not undo it. Corrected recordings only show
    // in their files (data fix "corrected-files").
    (
        68,
        &[
            r#"ALTER TABLE activities ADD COLUMN changed_at INTEGER"#,
            r#"UPDATE activities SET changed_at = CASE WHEN edited <> 0
    THEN CAST(strftime('%s', 'now') AS INTEGER) ELSE COALESCE(CAST(date AS INTEGER), 0) END"#,
            r#"CREATE TRIGGER activities_added AFTER INSERT ON activities
BEGIN
    UPDATE activities SET changed_at = CAST(strftime('%s', 'now') AS INTEGER) WHERE id = NEW.id;
END"#,
            r#"CREATE TRIGGER activities_changed
AFTER UPDATE OF title, comment, type_detail, activity_type, date, duration, distance,
    elevation_gain ON activities
WHEN OLD.title IS NOT NEW.title OR OLD.comment IS NOT NEW.comment
    OR OLD.type_detail IS NOT NEW.type_detail OR OLD.activity_type IS NOT NEW.activity_type
    OR OLD.date IS NOT NEW.date OR OLD.duration IS NOT NEW.duration
    OR OLD.distance IS NOT NEW.distance OR OLD.elevation_gain IS NOT NEW.elevation_gain
BEGIN
    UPDATE activities SET changed_at = CAST(strftime('%s', 'now') AS INTEGER) WHERE id = NEW.id;
END"#,
        ],
    ),
    // When each of the user's details last changed (Unix seconds), also when it was removed, so
    // the iPhone can match them (`db::details`). NULL: not since this migration. Triggers keep it,
    // so every writer is covered. The zones are one: method and own bounds.
    (
        69,
        &[
            "ALTER TABLE users ADD COLUMN birthday_changed INTEGER",
            "ALTER TABLE users ADD COLUMN gender_changed INTEGER",
            "ALTER TABLE users ADD COLUMN weight_changed INTEGER",
            "ALTER TABLE users ADD COLUMN hr_max_changed INTEGER",
            "ALTER TABLE users ADD COLUMN hr_min_changed INTEGER",
            "ALTER TABLE users ADD COLUMN zones_changed INTEGER",
            r#"CREATE TRIGGER users_added AFTER INSERT ON users
BEGIN
    UPDATE users SET
        birthday_changed = CASE WHEN NEW.birthday IS NOT NULL THEN CAST(strftime('%s', 'now') AS INTEGER) END,
        gender_changed = CASE WHEN NEW.gender IS NOT NULL THEN CAST(strftime('%s', 'now') AS INTEGER) END,
        weight_changed = CASE WHEN NEW.weight IS NOT NULL THEN CAST(strftime('%s', 'now') AS INTEGER) END,
        hr_max_changed = CASE WHEN NEW.hr_max IS NOT NULL THEN CAST(strftime('%s', 'now') AS INTEGER) END,
        hr_min_changed = CASE WHEN NEW.hr_min IS NOT NULL THEN CAST(strftime('%s', 'now') AS INTEGER) END,
        zones_changed = CASE WHEN NEW.zone_method <> 'custom' OR NEW.zone1 IS NOT NULL
            THEN CAST(strftime('%s', 'now') AS INTEGER) END
    WHERE id = NEW.id;
END"#,
            r#"CREATE TRIGGER users_changed
AFTER UPDATE OF birthday, gender, weight, hr_max, hr_min, zone_method, zone1, zone2, zone3, zone4,
    zone5 ON users
BEGIN
    UPDATE users SET
        birthday_changed = CASE WHEN OLD.birthday IS NOT NEW.birthday
            THEN CAST(strftime('%s', 'now') AS INTEGER) ELSE birthday_changed END,
        gender_changed = CASE WHEN OLD.gender IS NOT NEW.gender
            THEN CAST(strftime('%s', 'now') AS INTEGER) ELSE gender_changed END,
        weight_changed = CASE WHEN OLD.weight IS NOT NEW.weight
            THEN CAST(strftime('%s', 'now') AS INTEGER) ELSE weight_changed END,
        hr_max_changed = CASE WHEN OLD.hr_max IS NOT NEW.hr_max
            THEN CAST(strftime('%s', 'now') AS INTEGER) ELSE hr_max_changed END,
        hr_min_changed = CASE WHEN OLD.hr_min IS NOT NEW.hr_min
            THEN CAST(strftime('%s', 'now') AS INTEGER) ELSE hr_min_changed END,
        zones_changed = CASE WHEN OLD.zone_method IS NOT NEW.zone_method
            OR OLD.zone1 IS NOT NEW.zone1 OR OLD.zone2 IS NOT NEW.zone2
            OR OLD.zone3 IS NOT NEW.zone3 OR OLD.zone4 IS NOT NEW.zone4
            OR OLD.zone5 IS NOT NEW.zone5
            THEN CAST(strftime('%s', 'now') AS INTEGER) ELSE zones_changed END
    WHERE id = NEW.id;
END"#,
        ],
    ),
    // An ID that is the same on Mac and iPhone, the last change and the deletions of everything
    // that is kept on both (ADR-0015). The km of shoes and bikes come from the activities.
    (
        70,
        &[
            r#"CREATE TABLE deleted_entries (
    kind TEXT NOT NULL, -- the table it was in
    uid TEXT NOT NULL,
    PRIMARY KEY (kind, uid)
)"#,
            synced!(
                "goals",
                "created",
                "name",
                "activity_types",
                "parameters",
                "archived"
            ),
            synced!(
                "training_plans",
                "created",
                "name",
                "target",
                "distance",
                "target_time",
                "start_date",
                "weeks",
                "days",
                "long_day",
                "baseline",
                "goal_id",
                "archived"
            ),
            synced!(
                "training_sessions",
                "(SELECT created FROM training_plans WHERE id = plan_id)",
                "plan_id",
                "date",
                "week",
                "phase",
                "kind",
                "distance",
                "pace_fast",
                "pace_slow",
                "structure",
                "note",
                "edited",
                "skipped",
                "activity_id",
                "unlinked"
            ),
            synced!("shoes", "0", "name", "status"),
            synced!("bikes", "0", "name", "weight", "status"),
        ],
    ),
    // When the shoe or bike of each activity was last chosen or taken off (Unix seconds), so that
    // the last choice wins between Mac and iPhone (`db::gear`). NULL: never; those from before
    // count as chosen at 0. A deleted shoe or bike, and one another sport can't use, is no choice.
    (
        71,
        &[
            "ALTER TABLE activities ADD COLUMN gear_changed INTEGER",
            "UPDATE activities SET gear_changed = 0 WHERE id IN (
    SELECT activity_id FROM runs WHERE shoe_id IS NOT NULL
    UNION SELECT activity_id FROM walking WHERE shoe_id IS NOT NULL
    UNION SELECT activity_id FROM cycling WHERE bike_id IS NOT NULL)",
            gear_chosen!("runs", "shoe_id", "shoes"),
            gear_chosen!("walking", "shoe_id", "shoes"),
            gear_chosen!("cycling", "bike_id", "bikes"),
        ],
    ),
    // The daily values of the iPhone (`db::daily_values`), a row for each day it told about, also
    // without any value. Only the iPhone writes them, and the user can delete them.
    (
        72,
        &[
            r#"CREATE TABLE daily_values (
    day TEXT PRIMARY KEY, -- YYYY-MM-DD, by the clock of the iPhone
    read_at INTEGER NOT NULL, -- when the iPhone read it, Unix seconds
    steps INTEGER,
    sleep_ms INTEGER,
    sleep_periods TEXT, -- JSON: [[from, to]], Unix seconds
    resting_heart_rate REAL,
    hrv_ms REAL,
    weight_kg REAL,
    vo2max REAL
)"#,
            r#"CREATE TABLE daily_steps (
    day TEXT NOT NULL,
    start INTEGER NOT NULL, -- of the hour, Unix seconds
    steps INTEGER NOT NULL,
    PRIMARY KEY (day, start)
)"#,
        ],
    ),
    // The activities added since the app was last opened (`db::new_activities`), whoever
    // wrote them. An id can be given again after its activity was deleted.
    (
        73,
        &[
            r#"CREATE TABLE new_activities (
    activity_id INTEGER PRIMARY KEY,
    seen INTEGER NOT NULL DEFAULT 0 -- 1: it was there when the app was left
)"#,
            r#"CREATE TABLE app_openings (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    marks INTEGER NOT NULL, -- whether added activities are noted as new
    left_at INTEGER -- Unix seconds; NULL: in use
)"#,
            "INSERT INTO app_openings (id, marks) VALUES (1, 0)",
            r#"CREATE TRIGGER activity_is_new AFTER INSERT ON activities
WHEN (SELECT marks FROM app_openings)
BEGIN
    INSERT OR REPLACE INTO new_activities (activity_id) VALUES (NEW.id);
END"#,
            r#"CREATE TRIGGER new_activity_deleted AFTER DELETE ON activities
BEGIN
    DELETE FROM new_activities WHERE activity_id = OLD.id;
END"#,
        ],
    ),
    // The steps of a day during activities, which only the iPhone can tell.
    (
        74,
        &[
            // JSON: [[start of the hour, steps]], Unix seconds; NULL: not known
            "ALTER TABLE daily_values ADD COLUMN training_steps TEXT",
        ],
    ),
    // When an activity was added; NULL: before this was noted. When it was uploaded isn't known any
    // more either: each sync wrote its own time over that of the upload.
    (
        75,
        &[
            "ALTER TABLE activities ADD COLUMN added_at INTEGER",
            "UPDATE connector_links SET linked_at = 0 WHERE direction = 'export'",
        ],
    ),
    // Pictures and a map that were stored as paths or HTML; nothing reads them any more.
    (
        76,
        &[
            "ALTER TABLE runs DROP COLUMN track_img",
            "ALTER TABLE runs DROP COLUMN elevation_img",
            "ALTER TABLE runs DROP COLUMN map_html",
            "ALTER TABLE walking DROP COLUMN track_img",
            "ALTER TABLE walking DROP COLUMN elevation_img",
            "ALTER TABLE walking DROP COLUMN map_html",
            "ALTER TABLE cycling DROP COLUMN track_img",
            "ALTER TABLE cycling DROP COLUMN elevation_img",
            "ALTER TABLE cycling DROP COLUMN map_html",
        ],
    ),
    // The birthday from "DD.MM.YYYY" (day and month also with one digit) to "YYYY-MM-DD". What
    // is no day stays. It is the same birthday, so the time it last changed stays too; else it
    // would win over a change on the iPhone (`db::details`).
    (
        77,
        &[
            "CREATE TEMP TABLE birthday_stamps AS SELECT id, birthday_changed FROM users",
            r#"WITH parts AS (
    SELECT id, substr(day, 1, instr(day, '.') - 1) AS d,
        substr(day, instr(day, '.') + 1) AS rest
    FROM (SELECT id, trim(birthday) AS day FROM users)
    WHERE day GLOB '[0-9].[0-9].[0-9][0-9][0-9][0-9]'
        OR day GLOB '[0-9].[0-9][0-9].[0-9][0-9][0-9][0-9]'
        OR day GLOB '[0-9][0-9].[0-9].[0-9][0-9][0-9][0-9]'
        OR day GLOB '[0-9][0-9].[0-9][0-9].[0-9][0-9][0-9][0-9]'
), iso AS (
    SELECT id, printf('%s-%02d-%02d', substr(rest, instr(rest, '.') + 1),
        CAST(substr(rest, 1, instr(rest, '.') - 1) AS INTEGER), CAST(d AS INTEGER)) AS day
    FROM parts
)
UPDATE users SET birthday = iso.day FROM iso
WHERE users.id = iso.id AND date(iso.day, '+0 days') = iso.day"#,
            "UPDATE users SET birthday_changed =
    (SELECT birthday_changed FROM birthday_stamps s WHERE s.id = users.id)",
            "DROP TABLE birthday_stamps",
        ],
    ),
    // When the user last changed title and comment of each activity (Unix seconds), so that the last
    // change wins between Mac and iPhone (`db::captions`). NULL: never; what was entered before
    // counts as changed at 0. A title made up on import is none of the user, nor is the one that
    // took the place of a cleared one. `edited` doesn't tell them apart: earlier versions never set it.
    (
        78,
        &[
            "ALTER TABLE activities ADD COLUMN title_changed INTEGER",
            "ALTER TABLE activities ADD COLUMN title_cleared BOOLEAN NOT NULL DEFAULT 0",
            "ALTER TABLE activities ADD COLUMN comment_changed INTEGER",
            "UPDATE activities SET comment_changed = 0 WHERE trim(comment) <> ''",
            r#"WITH labels (language, label) AS (VALUES
    ('en', 'Run'), ('en', 'Ride'), ('en', 'Walk'), ('en', 'Activity'),
    ('de', 'Lauf'), ('de', 'Radfahrt'), ('de', 'Spaziergang'), ('de', 'Activity'),
    ('fr', 'Course'), ('fr', 'Sortie à vélo'), ('fr', 'Marche'), ('fr', 'Activité')
), times (language, time) AS (VALUES
    ('en', 'in the Morning'), ('en', 'in the Afternoon'), ('en', 'in the Evening'), ('en', 'at Night'),
    ('de', 'am Morgen'), ('de', 'am Nachmittag'), ('de', 'am Abend'), ('de', 'in der Nacht'),
    ('fr', 'du matin'), ('fr', 'de l’après-midi'), ('fr', 'du soir'), ('fr', 'de nuit')
)
UPDATE activities SET title_changed = 0
WHERE trim(title) <> ''
    AND title NOT IN (SELECT label || ' ' || time FROM labels JOIN times USING (language))
    -- As migration 13 made them up, from days like 2025.02.01.
    AND title NOT GLOB activity_type || ' - [0-9][0-9][0-9][0-9].[0-9][0-9].[0-9][0-9]'"#,
        ],
    ),
    // The VO2max Garmin had after each activity (`db::garmin_vo2max`, ADR-0020). NULL: not read yet;
    // 0: Garmin has none.
    (
        79,
        &["ALTER TABLE activities ADD COLUMN garmin_vo2max REAL"],
    ),
    // The peak EPOC of each activity for the fitness curve and what it was calculated from
    // (`analysis::epoc`, ADR-0021). To be emptied when the EPOC model changes.
    (
        80,
        &[r#"CREATE TABLE activity_epoc (
    activity_id INTEGER PRIMARY KEY,
    archived INTEGER NOT NULL, -- when its archive was written, nanoseconds since 1970
    resting INTEGER NOT NULL, -- bpm
    maximum INTEGER NOT NULL, -- bpm
    peak REAL -- ml/kg; NULL: no heart rate
)"#],
    ),
    // The effect score the user gave an activity in place of the calculated one, and when they last
    // changed or cleared it (`db::captions`, ADR-0022). NULL: none, and never.
    (
        81,
        &[
            "ALTER TABLE activities ADD COLUMN effect_score INTEGER",
            "ALTER TABLE activities ADD COLUMN effect_score_changed INTEGER",
        ],
    ),
];
