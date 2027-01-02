# Plan: sync progress, daily-values state, heart rates, VO2max, Python cleanup

## Context

Axel found these problems on 2026-12-28:

- **Sync.** The iPhone→Mac sync shows no progress, no "still running" state and no counts. The Mac's iPhone icon only knows "synced x ago".
- **Daily values.** They never arrived, even with the dev build of this branch (migration 75) on `~/RunningData-dev`.
  - The sync broke after the activities, before segments (see Step 1a), so the daily-values step was never reached.
  - Neither device registered the failure.
  - Separately: the installed Mac app (Dec 2, migration 66) can't take daily values at all. The iPhone gets a 404 and skips them without an error (`daily_sync.dart:51-55`), even reports `hasDailyValues = true` (`mac_controller.dart:449`), and keeps the "too old" flag only in memory.
- **Min/max heart rate.**
  - The port relabelled the Python app's **HRmin** (the base of zone 1) as "Resting heart rate" (`profile-form.tsx:28`).
  - It took over the Python placeholders **110/220** as real values.
  - The zones page offers % of max and Karvonen, but has no fields for min/max.
- **VO2max.** Both apps use a pace-only race formula (VDOT, which reads easy runs as low fitness), and there is no heart-rate model. Apple Health's VO2max reaches the Mac only via daily values (above), and Garmin's VO2max isn't read at all.
- **Python legacy.** No `.py` files are left, but these remain:
  - behaviour copied 1:1 (fitness curve without decay on rest days, UTC days, stale `users.age` fallback)
  - compatibility code and Python-only columns and images
  - about 160 comments pointing at Python files that no longer exist
  - user-facing text ("shared with the previous Python version")

Decided by Axel (2026-12-28):

- **Sync progress:** shown on both devices.
- **VO2max:** measured values from Apple Health **and** Garmin, combined as the base; our own heart-rate model as the fallback, the same on both apps.
- **Python cleanup:** also fix the copied numbers.
- **Effect score:** the 1–12 effect score **and** the 0–5 training effect **both stay**, and the score can be **corrected per activity**.
- **Heart rates:**
  - Min heart rate is **not** the resting pulse. It is its own value, the base of zone 1, as it was.
  - The resting pulse (for Karvonen and the training effect) comes from Apple Health, with 60 as the default.
  - Min and max get defaults from age and sex, with a conservative fallback, and can be set on the Mac and the iPhone.
  - The placeholders 110/220 are cleared once.

## Ground rules for the work

- One step at a time. Checks run after each step, then Axel sees `git status` and the diff, and commits only on his go.
- The dev app runs against `~/RunningData-dev`, never `~/RunningData`.
- Rust edits restart `tauri dev`; say so beforehand.
- UI claims are checked on screen (screenshot), not just in code.
- The rules "formulas exist in Rust and Dart" (DECISIONS.md O3) still apply. New formulas get **shared fixture files** in `app/src-tauri/tests/fixtures/` that both test suites read (pattern: `daily_values/*.expected.json` + `mobile/test/shared_examples_test.dart`), instead of hand-copied examples.
- Every protocol or meaning change needs a proposed ADR first, via the `/adr` skill. Only Axel accepts. Code that depends on an ADR waits for that.

## Step 0: preparation

1. Fix the existing failing test `iphone::tests::segments_are_handed_over_with_every_pass_as_the_mac_ranks_them` (`iphone/tests.rs:1658`): compare the floats with a tolerance. Then `gates.py full` passes again.
2. Propose the ADRs (each extends the named ones):
   - **ADR-A: sync progress and result** (0009/0015/0016). The new request `PUT /v1/sync` carries `{id, phase, done, total, startedAt}` while running and `{id, finishedAt, outcome, counts, dailyValues: sent|tooOld|off|failed, days}` at the end. Older Mac (404) and older iPhone (never sends it): ignored on both sides.
   - **ADR-B: heart-rate basis.**
     - Min HR is the base of zone 1, and max HR is the maximum.
     - Defaults come from age and sex: max by Tanaka (men, 208 − 0.7·age) or Gulati (women, 206 − 0.88·age); min at 50 % of max. The conservative fallback is max 180 / min 90.
     - Resting HR comes from Apple Health (Mac: the latest `daily_values.resting_heart_rate`), else 60.
     - The details sync field `restingHeartRate` becomes `minimumHeartRate`. Old iPhones keep working by mapping the old name.
   - **ADR-C: VO2max sources and model.**
     - Measured values: Apple Health (`daily_values.vo2max`) and Garmin (activity summary `vO2MaxValue`). Each source's latest value in the last 90 days counts; with both, their mean is the base.
     - Fallback: our own heart-rate model (Step 3).
     - The pace-only VDOT stays only for training-plan paces.
   - **ADR-D: effect-score override.** The score can be corrected per activity. The stored correction wins over the calculated one and is synced like the other activity details.
   - **ADR-E: fitness curve.** Fitness and fatigue decay on rest days; days are local calendar days.

## Step 1a: find and fix why the sync breaks (first)

**Evidence** (2026-12-28, `~/RunningData-dev`, the dev build on branch `agent/stand`, migration 75):
- Axel's sync delivered the activities: the copy has the `healthkit` activities from the iPhone, which the real folder doesn't.
- `last_iphone_sync` was never written, and it is only set by `GET /v1/segments` (`server.rs:477`).
- `daily_values` is empty.
- So the exchange failed somewhere between the activities and the segments: gear, goals or training (`mac_controller.dart:340-353`). Daily values (:354) were never reached.
- The Mac logs request errors only via `eprintln`, and no sync state records them.

**Work:**
1. Reproduce:
   - Start the dev build on a **fresh** copy of `~/RunningData`, with `RUST_LOG`/stdout captured to a file.
   - Axel syncs once; read the failing request and status from the log.
   - Also check the iPhone's outcome (`SyncDone.exchanged.failed`, `details`, `hasGear/hasGoals/hasTraining`).
2. Write a failing test for that exact request: `iphone/tests.rs` on the Mac side, `mac_controller_test.dart` with `FakeMac` on the iPhone side. Then fix it.
3. **A failure is recorded on the Mac.** The `authorize`/error layer in `server.rs` stores the last failed request (path, status, message, time) in `State`. `IphoneStatus.lastError` shows it in the iPhone panel and the sidebar ("Sync failed at goals: …").
4. **A failed step doesn't stop the rest.** Each step in `_exchange` (gear, goals, training, segments, daily values) runs on its own and reports its own failure, so daily values aren't lost because an earlier step failed. The outcome names the failed steps.

## Step 1: sync progress and daily-values state (highest priority)

### iPhone (`mobile/lib/mac/`)

**Progress model.**
- `MacController` (`mac_controller.dart:115`) gets `SyncProgress {phase, done, total}`. Phases: details, activities, gear, goals, training, segments, dailyValues.
- `notifyListeners()` after every item, throttled to about 10 per second.
- Totals come from lists that already exist before the loops:
  - `MacSync.run` (`mac_sync.dart:58`): `changes.deleted`, `deletionsToTell()`, `toSend()`, and the remaining `onMac`. Hold these in variables and pass an `onProgress` callback.
  - `exchangeDailyValues` (`daily_sync.dart:29`): `days.length`, with progress after each batch of 31.
  - Entries and gear: `toTell` in `entry_sync.dart:24` and `gear_sync.dart:25`.

**Daily values honest.**
- The 404 no longer counts as done: `SyncDone.hasDailyValues = false`, so `isComplete` is false.
- `DailyStore` (`daily_store.dart`) persists `tooOld`, `lastSentAt` and `daysSent`, so the state survives an app restart.

**UI** (`screens/connections_cards.dart`):
- `_MacCard` shows the phase text plus `LinearProgressIndicator` (styling from `first_read_card.dart`), e.g. "Activities 12 of 40", then "Daily values 62 of 365 days".
- `_DailyValuesCard` gets a status line:
  - "Sent: 365 days, last at 10:42"
  - "Not sent: RunningMate on the Mac is too old. Update it." This is a prominent warning, not the hint text.
  - "Off"
- The SnackBar text (`texts.syncOutcome`) uses the same states.

**Texts** in `mobile/lib/texts.dart`, in en/de/fr.

### Mac

**Server.**
- New route `PUT /v1/sync` in `iphone/server.rs` (paired-only, behind `authorize`). It keeps the progress in `State` (`iphone/mod.rs`) and emits a Tauri event `iphone://sync`.
- `last_sync` is set when the iPhone says it finished, no longer in `list_segments` (:477). Update `knows_when_the_iphone_last_synced`.

**Status.**
- `IphoneStatus` gets `syncing: Option<SyncProgress>` and `lastResult: Option<SyncResult>` (with the daily-values outcome).
- Run `cargo test` so the bindings are regenerated.

**UI.**
- `sync-state.ts`: listens to `iphone://sync`, with the same pattern as the `import://progress` event in `features/import/import-progress.tsx`. The 30 s poll stays as the fallback.
- `StateOfSync` (`components/app-sidebar.tsx:51`):
  - while syncing: a spinning icon, "Syncing activities 12/40" and `components/ui/progress.tsx`
  - afterwards: the result ("12 sent, 3 received · daily values: 365 days" or "daily values not sent: …")
  - clicking it opens the iPhone panel
- `iphone-panel.tsx`: the same state, plus a daily-values block from `dailyValuesInfo` (days stored, last day, as of).

### Daily values arriving at all

The installed app has to be replaced by a current build. `pnpm tauri build` is denied to agents, so Axel builds or installs it. Until then, verify with the dev build and the data copy.

### Tests

- Mobile:
  - `mac_controller_test.dart`: progress events, using the `FakeMac.onRequest` gate.
  - `daily_sync_test.dart:412`: too old → `hasDailyValues` false and persisted.
  - `connections_screen_test.dart`: progress text and bar.
  - Golden `06-connections` (new images).
- Rust `iphone/tests.rs`: `PUT /v1/sync` stores progress, a 401 for unpaired devices, and `last_sync` at the end.
- Vitest: `sync-state.test.ts` and `iphone-panel.test.tsx`.

## Step 2: min/max heart rate

1. **Data fix.** Clear `hr_min = 110 AND hr_max = 220` once. Use the existing data-fix mechanism (`importer/mod.rs:846-880`); it touches only that exact pair. The `*_changed` triggers update, so the Mac's cleared value wins the details sync and the defaults apply on both sides.
2. **One shared rule.** Put the heart range in `db/users.rs`: `heart_range(hr_min, hr_max, age, gender) -> {min, max, source}` with entered → age/sex → fallback 180/90. It is used by:
   - `resolve_zones` / `save_zones` (:344)
   - `suggested_zones` (:220)
   - `HeartRateBasis::resolve` (`analysis/training_effect.rs:94`) for the max
   - The resting value there comes from Apple Health instead of `hr_min`: new `db::daily_values::latest(conn, kind, day)`, built from the private `DailyHistory::latest` (`analysis/daily.rs:353`), else 60.
3. **Zones.**
   - % of max: zone 1 starts at min.
   - Karvonen: based on the resting HR from Apple Health.
   - Update `docs/metrics/heart-rate-zones.md` and `trainings-effect.md`.
4. **Zones page** (`features/settings/zones-form.tsx`):
   - "Minimum heart rate (start of zone 1)" and "Maximum heart rate" fields at the top, with the defaults shown as placeholders and where they came from ("from age and sex").
   - The preview follows the typed values, so `preview_heart_rate_zones` takes them as arguments.
   - One save stores them: `ZonesInput` gets `hr_min`/`hr_max`.
   - Remove the fields from `profile-form.tsx` and `UserInput`, so a profile save can no longer clear them (`users::save` :293).
   - Validation in `validation.ts`: min 40–150, max 120–230, min < max.
5. **iPhone.**
   - `settings_screen.dart:140` "Heart rate": max plus min (zone 1 start), with the same defaults (`profile/profile.dart` mirrors `heart_range`).
   - Resting HR is used from Apple Health (`profile_controller.dart:45`) for Karvonen and the effect, and no longer stands in for min.
   - Details sync: `details.rs` and `details_match.dart` use `minimumHeartRate` (ADR-B).
6. **Shared fixture** `tests/fixtures/heart_range.expected.json` (ages, sexes, entered values → range and zones), read by the Rust and Dart tests.

## Step 3: VO2max and the heart-rate model

1. **Garmin VO2max.**
   - Read `vO2MaxValue` from the activity summaries `garmin/client.rs:353` already fetches.
   - Store it in a new column, added as a new migration at the end of `MIGRATIONS`.
   - Backfill it for already-linked Garmin activities on the next sync.
2. **Measured base.** New `analysis::cardio::measured(conn, day)` returns the latest Apple Health (`daily_values.vo2max`) and Garmin values within 90 days. With both, their mean is the base; with one, that value.
3. **Own model (fallback).**
   - For each run of at least 3 km with heart rate, use the 1 km splits (`activity_details`, via `analysis::segments`, `mod.rs:124`) with HR > 0, skipping the first km (warm-up).
   - VO2 of the split speed = 3.5 + 0.2·v (ACSM, v in m/min). Intensity = (HR − rest)/(max − rest), with rest and max from Step 2.
   - VO2max = VO2 / intensity, using splits with intensity 0.5–0.95; then the median of the run and the median over the runs in the last 90 days.
   - Mirror it in `mobile/lib/health/fitness.dart`, with a shared fixture `tests/fixtures/cardio/*.expected.json`.
4. **Who uses it.**
   - `health::cardio_fitness` (`health.rs:180`)
   - `analysis::training_effect` (`mod.rs:181`)
   - iPhone `Training.vo2max` (`profile/training.dart:59`)

   All use measured → model → profile value. `Vo2maxSource` becomes `AppleHealth | Garmin | Measured | HeartRate | Profile`, shown in the UI (`health-page.tsx:109`, `training-effect.ts:75`). `run_vo2max` VDOT stays only for training-plan paces (`training/baseline.rs:85`).
5. Update `docs/metrics/fitness.md` (VO2max section).

## Step 4: Python cleanup

1. **Fitness curve** (ADR-E):
   - Decay on every day, rest days included.
   - Local calendar days instead of UTC (`analysis/mod.rs:320`, `fitness.rs`).
   - The same in `mobile/lib/health/fitness.dart`.
   - Update `docs/metrics/fitness.md`.
   - Rewrite `curve_starts_at_first_load` and the parity test `mobile/test/desktop_parity_test.dart`.
   - Also make other sports count the same on both apps (iPhone 0.5, desktop none today).
2. **Effect score** (ADR-D):
   - Both scales stay.
   - Add a per-activity correction: a new column via migration, a field in the Edit tab (`edit-tab.tsx`) and an "edited" mark on the card (`effect-card.tsx`).
   - Synced and editable on the iPhone too (`effect_card.dart`).
3. **Stale age.** Drop the `.or(u.age)` fallback (`analysis/mod.rs:193`, `health.rs:197`); age comes only from the birthday. Stop writing `users.age`.
4. **Python-only data.**
   - Drop `track_img`, `elevation_img` and `map_html` with a new `DROP COLUMN` migration. Update `fresh_database_matches_python_schema` and rename it.
   - Remove the `images/{fileId}_track.png` fallback (`activity-panel.tsx:72-112`) and its deletion code (`commands/activities.rs:99`). First count on the copy how many activities would lose a picture, and tell Axel.
   - Remove the legacy Garmin keychain login (`credentials.rs:48`) and the NULL-`source` paths (`db/sources.rs:112-170`), after the check query `SELECT COUNT(*) FROM activities WHERE source IS NULL` on the copy.
5. **Formats.**
   - Normalise stored "08:60" paces with a data fix, then remove the repair code in `lib/format.ts:60-75`.
   - Store the birthday as ISO `YYYY-MM-DD`: a migration rewrites it; `users.rs`, `details.rs` and `validation.ts` read and write only ISO, and the UI shows it localised.
   - `settings.json` and `sync.json` are now the app's own files: keep them, and remove only the Python wording.
6. **Texts, docs and comments.**
   - Remove "shared with the previous Python version" (`system-settings-dialog.tsx:401`, `i18n/de.json:55`, `fr.json:57`, `docs/ui/settings.md:87`) and fix `app/README.md:5`.
   - Rewrite the roughly 160 comments to say what the code does, with no Python file names. Rust doc comments regenerate the bindings.
   - Rename the Python tests (`matches_python_formula`, `reads_python_sync_file…`, `names_files_like_python`, `parity_tests.rs` → importer regression fixture).
   - ADR 0009/0015 mention "the Python app": as proposed ADRs they get a wording fix through `/adr`.
7. **Kept on purpose:** migrations 1–55 (the live history; wording only), the triggers, the `garmin_activity_…` naming, foreign keys off (an integrity cleanup would come first, which is a separate task).

## Verification

- After each step, `python3 ../agent-skills/kit/bin/gates.py full`, plus `flutter test` in `mobile/` for steps touching Dart.
- Run `RUNNINGMATE_DATA_DIR=~/RunningData-dev pnpm tauri dev`, pair the iPhone with the dev build, and run a sync:
  - The progress bar and counts move on the iPhone and in the Mac sidebar.
  - After the sync, `sqlite3 ~/RunningData-dev/running_data.db "select count(*), max(day) from daily_values"` is greater than 0, and both devices show the daily-values state.
  - With an old Mac (stop the dev app, or answer 404 in `FakeMac`), the iPhone shows the warning prominently, also after a restart.
- Zones page (screenshot): min/max fields with defaults from age and sex. Typing changes the preview, and saving stores the values. The profile no longer has them. The iPhone shows the same values after a sync.
- Fitness page: the VO2max source shows "Apple Health & Garmin" and is close to the Watch/Garmin value. Without measured values it shows "estimated from heart rate", in a plausible range (no "Poor" from easy runs).
- After Step 4: `grep -rniI python app/src app/src-tauri/src mobile/lib` finds nothing except the deliberately kept migration history.
