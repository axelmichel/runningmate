# Connections

The Connections page is where activities come in, and where they go out to Garmin Connect. Open it with **Connections** in
the sidebar, with **File → Connections…** or with ⌘O. The [state of the iPhone](#iphone) at the bottom of the sidebar leads there, too.

![Connections](../images/screens/connections_01.png)

- On the left the **iPhone**: exchanges activities, goals, training plans, shoes and bikes, and your details with RunningMate on your
  iPhone, in both directions, shows your segments there, and gets your daily values if you allow that. **What is synced** lists
  what goes in which direction.
- In the middle the **Sources**: Garmin Connect, a folder, and files you drop or choose.
- On the right **Garmin Connect** with what can be imported and uploaded, and the files [waiting for a route](#files-without-gps).

In a narrow window the right part is below the left one. Strava and other services aren't supported yet; RunningMate on the
iPhone can upload to Strava.

## Keep all in sync
The switch below **Folder**, off at first. While it is on, each time you open RunningMate on the Mac, whichever page is shown,
it does one after the other:

1. imports from Garmin Connect, as **Import now** does,
2. uploads to Garmin Connect, as **Upload** does,
3. syncs the folder, as **Sync** does.

Switching it on does the same right away. The rows show progress and result as if you had clicked the buttons. Garmin Connect
is left out while you aren't signed in, and a step with nothing to do is left out, too: an upload without activities to send, a
folder without new files or no folder at all. If a step fails or you **Cancel** it, the next one follows. While another import
runs, the sync waits for it. Switching it off stops nothing that already runs, but the following steps don't start.

When RunningMate is opened, no period is set: the import starts where the last one ended, the upload takes activities of
the last 30 days, and the folder all new files. Switching it on uses the periods you have set on the page. Nothing is synced
again while RunningMate stays open. The [iPhone](#iphone) isn't part of it: it syncs when RunningMate is opened there.

## Files
Drop one or more `.tcx`, `.gpx` or `.fit` files on **Drop TCX, GPX or FIT files here**, or click **Choose files**. Other files are
left out. The files are copied into RunningMate's archive; the originals stay where they are. While another import runs,
none are taken.

## Folder
Use this for a folder that another app exports to, for example an iCloud folder of RunGap or HealthFit. Click
**Choose…** to pick the folder. Its row then says how many new files are in it: TCX, GPX
and FIT files changed since the last sync (on the first sync, all of them). Only the folder itself is read, not its subfolders.
Click **Sync** to import them. The button beside it shows the whole path and when the last sync was, and lets you pick another folder.

Files in iCloud Drive may have to be downloaded first. While that happens the progress line shows
**Reading files… 3 of 40** with the current file name.

## Garmin Connect
Click **Sign in** and enter your Garmin **E-mail address** and **Password**. If your account uses two-step verification, Garmin sends
you a code; enter it under **Verification code** and click **Confirm**. Your password only goes to Garmin. RunningMate
keeps a sign-in token in the system keychain, not the password. If Garmin stops accepting the token, the page
asks you to sign in again. **Set up** holds the periods to import and upload, and **Sign out**, which forgets the token.

Once you are signed in, the page shows when the last sync was and on which day the next import starts. **Import now** downloads
the activities from that day on and imports them. The first sync fetches your whole history. Activities that are
already in RunningMate from another source (same day, about the same distance) are skipped before they are downloaded.

Each sync also reads the VO2max Garmin has for the activities, for the [Fitness](health.md#cardio-fitness-vo2max) page. The first
one after the update that brought this reads it for your earlier activities, too.

**Upload** sends activities that didn't come from Garmin, for example runs recorded with another
app. Set **Activities since** (30 days ago at first) under **Set up**. The button shows how many
activities will go up: those since that date that weren't imported from Garmin and weren't uploaded before. Garmin skips activities it
already has.

## iPhone
RunningMate on the iPhone and on the Mac exchange activities, deletions, goals, training plans, shoes and bikes, and your
details directly in the local Wi-Fi, without a server in between. Click **Pair** or switch on **Allow the connection with an iPhone**; until then RunningMate can't be found in the
network. The setting stays on when you open RunningMate the next time.

To pair, tap **Connections > Pair** in RunningMate on the iPhone. It shows a six-digit code, and the Connections page asks for
it. Enter the code and click **Connect**. The code is valid for five minutes and can be used once. After three wrong
entries it no longer counts and the iPhone has to create a new one. Both devices must be in the same Wi-Fi, and macOS
and iOS may ask whether RunningMate may find devices in the local network.

An exchange begins when the app is opened on the iPhone, with **Sync now** or **Mac** in the menu of the button beside the
title there, and with **Sync now** on the Mac. For the
last one RunningMate has to be open on the iPhone: iOS lets no other device wake an app. If it isn't, the Mac says so and waits;
the sync begins as soon as you open it. The bottom of the [sidebar](main-window.md#sidebar) shows when the last one was.

Being paired and being connected are two things, and the page names both: **Paired since** says that this iPhone may
connect, **connected right now** that its app is open and reaches this Mac. Only then the line between the two devices is drawn in full.

The sync with the iPhone has nothing to do with Garmin Connect, neither here nor on the iPhone: each is started,
runs and fails on its own. On the iPhone, **Keep all in sync** (in that menu and under **Connections**, off at first)
decides about Garmin Connect and Strava there: off, opening the app and coming back to it only read Apple Health and sync
the Mac, and those two sync when you start them; on, they sync then, too. It is a setting of the iPhone alone, and changes
nothing on the Mac.

While it runs, both devices show which part it is at and how far, such as **Syncing activities 12/40**, with a bar. Afterwards the
sidebar and the Connections page say what came of it: how many activities went from and to the iPhone, and whether your daily
values came along. That stays until you quit RunningMate. The page also shows how many days of [daily values](#daily-values)
are stored, as of when and up to which day. If the iPhone isn't heard from for a minute and a half, the sync no longer counts as running.
Progress and result need a current RunningMate on both; with an older one on the iPhone the Mac doesn't notice when it last synced.

Each part of an exchange stands on its own: if the goals fail, for example, the training plans, segments and daily values are
exchanged all the same, and the iPhone says what wasn't updated. If this Mac couldn't answer a request, the Connections
page and the sidebar say at which part and why, such as **Sync failed at goals: …**, with the time. The page also shows the
request. That stays until the next sync begins, you disconnect the iPhone or quit RunningMate. What failed is tried
again with every sync.

The page names the paired iPhone and the date it was paired. **Disconnect** locks it out at once; activities,
goals, training plans, shoes, bikes and details exchanged before stay on both, and the iPhone keeps the segments as of the last sync.
[Daily values](#daily-values) can be deleted with it. Only one iPhone can be paired at a time. The connection is encrypted, and the
keys are kept in the system keychain. **Disconnect** on the iPhone only ends it there: disconnect it on the Mac, too,
before you pair again.

- An activity from the iPhone is imported like a file: the same duplicate check applies, and one without GPS waits
  under [Waiting for a route](#files-without-gps).
- If an activity was changed on both, the later change wins. The shoes or bike on the Mac stay;
  only when the sport changes between a ride and a run or walk, the shoe or bike is removed. Activities edited or
  corrected before the update that brought this connection count as changed at the update.
- Title and comment are synced in both directions, each on its own: of two changes the later one wins, and clearing is a
  change, too. The iPhone calls the comment **Description**. Titles RunningMate made up on import, such as **Run in the
  Morning**, stay on the Mac. If you clear a title on the iPhone, the Mac makes up one again. This needs a current
  RunningMate on both.
- An [effect score](../metrics/trainings-effect.md#the-effect-score-112) you corrected is synced in both directions by the same
  rule. An older RunningMate on one side ignores it until its update.
- An activity deleted on one device is deleted on the other, even if it was changed there afterwards. If Apple Health
  has the same run twice, it stays until both are deleted. What was deleted in Apple Health before pairing isn't deleted
  on the Mac.
- Your birthday, sex, weight, minimum and maximum heart rate, and how your heart-rate zones are set are matched, too,
  unless you turn off **Match with your Mac** in the settings on the iPhone. If you paired before that was possible, it
  is off until you turn it on. The first time each side gets what only the other one has; where both differ, you choose
  on the iPhone, and until then nothing changes. After that a change or removal on one side applies to both with the
  next exchange, and of two changes the later one. Name, height and VO2max stay on the Mac.
- Your [goals](goals.md#on-the-iphone) are synced in both directions, by the same rule as activities. A
  change on the iPhone is sent right away if the Mac is within reach.
- Your [training plans](training.md#on-the-iphone) with their sessions are synced in both directions, by the same rule.
- Your [shoes and bikes](user-settings.md#on-the-iphone) are synced in both directions, too, and which of them you
  used for an activity.
- Your [segments](segments.md#on-the-iphone) go from the Mac to the iPhone.
- Your daily values go from the iPhone to the Mac, but only with your consent.

### Daily values
RunningMate on the iPhone asks right after pairing whether it may send your daily values: steps per day and hour, and which
of them belong to training, sleep, resting heart rate, HRV, weight and VO2max. **Send daily values to the Mac** under **Connections** on the iPhone turns that on
and off at any time; it is off until you say yes. The first time the last year is sent, or everything since the
start of your oldest goal for steps if that is longer ago, and with every further sync the last seven days and whatever is
missing or changed before them. The Mac shows them on the page [Daily values](main-window.md#daily-values) and uses them for your [goals for
steps](goals.md). After an update that adds something to them, such as the steps of your training, all days are sent once more.

They stay in the `RunningData` folder on this computer. They aren't sent to any service, nor given to the AI model.

When you turn the switch off, the iPhone asks whether the values on the Mac are to be deleted; if the Mac isn't within reach,
that is done with the next sync. On the Mac you delete them under [Settings > Storage and photo size](settings.md#daily-values-from-the-iphone).
**Disconnect** on the Connections page asks, too, if there are any.

Under **Connections** the iPhone says how many days it has sent and when. If RunningMate on the Mac is too old to take them, it warns
there until the Mac is updated; everything else is synced all the same.

## Limiting the period
The folder, Garmin Connect and files have optional **From** and **To** dates: for the folder and Garmin Connect behind the button
that sets them up, for files behind **Limit the period**. The page shows a period you set until you leave it. With dates set, only activities in that period are imported;
**Any time** clears them. Without dates:

- The folder sync imports every new file, except those of [deleted](main-window.md#deleting) activities.
- Garmin Connect imports everything since the last sync.

After a folder sync or Garmin sync with dates, the next sync still starts where the last complete one ended, so
nothing in between is skipped. The same holds when a sync is cancelled or a file fails: the folder sync time only
advances after a complete sync without dates or failures, and the next Garmin sync starts no later than the oldest
failed download.

In all cases the newest activities are imported first, so you see this week's runs right away while older ones follow.

## Progress
A bar and a list show each file as it is done:

- imported
- **Already imported**: a file with the same name was imported before. A run exported in several formats, such as TCX and
  GPX, counts as the same file.
- **Already there (same day and distance)**: an activity on the same day with about the same distance (within 1 %,
  at least 50 m) exists, for example the same run recorded by your watch and your phone. The file is not imported.
- **Deleted before, not imported again**: the file or Garmin activity belongs to an activity you
  [deleted](main-window.md#deleting).
- **No GPS: draw its route under Waiting for a route** (see below)
- failed, with the reason

At the end you get a summary such as "12 imported · 3 already imported · 0 failed". **Cancel** stops after the current
file; what was imported so far stays. Only one import, sync or upload
runs at a time. It goes on when you open another page; back on **Connections** you see how far it is or what came of it.

## Files without GPS
A file with times but no GPS positions, such as a treadmill run or a watch with GPS off, isn't imported straight away.
It is listed under **Waiting for a route** on the Connections page, with its date, sport, duration and the
distance the device measured. Click **Draw**, then click the route you ran on the map, from start to finish, and
save. Only then does it become an activity, with the same duplicate check as above; a file of an activity you deleted
is refused and removed from the list. The bin icon removes a file from the
list. Drawing on the map works as in the route fix editor of an [activity](detail-window.md).

## After the import
Each new activity is computed from its file: distance, pace, heart rate, splits, best efforts, segments and so on. See
[Activity data](../metrics/activity-data.md) for how. Then, without holding up the import:

- The weather of the day is fetched from [Open-Meteo](https://open-meteo.com) for the place halfway along the route. This needs
  an internet connection.
- The name of the place the activity started in (town and part of town) is looked up at
  [Nominatim](https://nominatim.openstreetmap.org), unless turned off in the [settings](settings.md#app). Lookups run
  one after another, at most one a second, so after a large import the names fill in over a while; activities imported
  earlier are caught up on the same way. Re-importing or fixing an activity looks the name up again if its start moved.
- If AI summaries are turned on in the [settings](settings.md#summaries-ai), a summary is written for activities from the
  last 14 days. Older ones, for example when you import your whole history, get one only when you ask for it.

Goals, segments and training sessions pick up the new activities right away.

## Where things are kept
Everything lives in the `RunningData` folder in your home directory:

| Path | What it holds |
|---|---|
| `running_data.db` | The database with all activities and computed values, and the daily values from the iPhone. |
| `imports/` | One archive per activity, `{name}.tcx.tar.gz`, holding the TCX file. A GPX or FIT file is converted to TCX for this; the original is kept in the same archive. |
| `imports/{name}.orig.tcx.tar.gz` | The original file of an activity you fixed on its **Fix** page, kept so you can reset to it. |
| `imports/pending/` | Files waiting for a route. |
| `media/` | Photos and videos copied into RunningMate, photos scaled down to the [photo size](settings.md#photo-size). |
| `appdata/settings.json` | The [settings](settings.md), and whether **Keep all in sync** is on. |
| `appdata/sync.json` | The sync folder, the last sync with the folder, Garmin and the iPhone, and whether an iPhone may connect. |

The archives are what RunningMate goes back to when an activity is recomputed, so don't delete the `imports` folder.
