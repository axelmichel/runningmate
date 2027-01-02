# RunningMate companion

The iPhone app beside [RunningMate](../README.md). It reads Apple Health, where the Apple Watch and
many other apps write, and [Garmin Connect](#providers), uploads to [Strava](#strava), exchanges activities, goals, training plans
and your details with RunningMate on the Mac, and shows in English, French or German:

- the activities by day, week or month, each with its totals:
  - **Month**: a calendar with a circle per active day, larger the longer the distance.
  - **Week**: a bar per day, by distance relative to the longest day of the week; days without
    distance keep a low one.
  - **Day**: a calendar strip and a timeline from 6 to 22 h, wider when an activity lies before or
    after, and the activities with their route on the [map](#map).

  Activities added since the app was last opened carry a **New** label, and their days a dot in the
  month calendar. The label stays until the next opening; coming back within 30 minutes is not one.
  Nothing is new before the first opening after the app has once read all activities.

  While another day, week or month than the current one is shown, **Today**, **This week** or **This month**
  beside the switch leads back to it.

  Tapping a day of the month or week filters the list,
- an activity with its values, its route on the [map](#map), its heart rate curve and its source;
  route and heart rate are read when it is shown for the first time, and stored. A calendar strip
  leads to every other day. The elevation gain is the sum of all climbs, as in the
  [desktop app](../docs/metrics/activity-data.md#elevation-gain). Pace and speed are the distance
  over the duration in Apple Health, which leaves pauses out; the desktop app
  [calculates them differently](../docs/metrics/pace.md#values-of-an-activity). **Synced with**
  says where it comes from, when it was exchanged with the Mac, or why not, and the same for each
  [provider](#providers) that is connected or has the activity. The [segments](#routes-and-segments) it passed are
  numbered on the map and listed below it. A run that did a [training](#training) session is compared with it,
- the [**Map**](#map) of an activity, with **Open map**,
- the **Analysis** of an activity: elevation, heart rate and pace above each other on one axis, the
  time in the heart rate zones, the training effect and the fitness trend. A finger moves one line
  through all curves and shows the values there. The row that leads there is missing if there is no
  curve to draw.
  - The axis is the distance along the recorded route, which can differ a little from the distance
    in Apple Health. Heart rate measured before or after the route is left out; the screen of the
    activity shows all of it. Without a route, with one shorter than 100 m, or with nothing to draw
    along it, the axis is the time, with the whole heart rate as the only curve.
  - Runs, walks and hikes have the pace and, with altitude, the
    [grade-adjusted pace](../docs/metrics/pace.md#grade-adjusted-pace-gap) (GAP); every other sport
    has a speed. Pace and GAP at each point are calculated from the recorded times and positions
    as in the desktop app, with the same
    [limits](../docs/metrics/activity-data.md#speed-and-pace-per-point) for what is plausible; where
    nothing is, the line breaks. After more than 10 seconds without a point there is no GAP, so a
    route recorded that sparsely has none. A hike counts as a walk everywhere, as in the
    desktop app; sports other than these and cycling keep whatever is plausible for one of them.
  - A curve has at most 300 points, each the mean of its neighbours. The ranges of elevation and
    heart rate are those of all values recorded along the axis. A chart spans at least 20 m, 20 bpm,
    1 min/km or 5 km/h, so that small changes look small. The heart rate has the colours of your
    zones.
  - [Zones](../docs/metrics/heart-rate-zones.md), [training effect, effect score and recovery
    time](../docs/metrics/trainings-effect.md) and the [fitness trend](../docs/metrics/fitness.md) are
    calculated as in the desktop app and are the same there for the same activities and details. The
    recovery time is the one from EPOC. Without heart rate there are only the curves, the
    trend and an effect score of your own.
  - The pencil below the effect score corrects it from 1 to 12; the card then marks it as **Edited**.
    **Calculated** brings back the calculated score. With a paired Mac the correction is
    [synced](#titles-and-descriptions-on-both). It works without heart rate, too; an activity
    without any curve has the effect score on its own screen instead.
  - What was assumed for the training effect is named below it, and where the VO2max comes from: the
    last one of Apple Health up to that day, if it is at most 90 days old, else [estimated from the
    heart rate](../docs/metrics/fitness.md#estimated-from-heart-rate) of the runs. The desktop app also
    takes that of Garmin and, without any, the one in its settings, so the effect can differ.
  - The trend shows the 90 days up to the activity. The curve begins with the first activity with
    heart rate the iPhone knows; if it knows fewer than the Mac, the values differ until both are
    synced. Like the desktop app it only counts activities whose route has altitudes, so none on a
    treadmill; these also have no calculated effect score.
  - The effect score compares with the splits of the last 90 days. Power for rides is always estimated
    from speed and your weight (70 kg without one); the desktop app uses the measured power if
    there is one, and the weight you had there when the activity came in. For rides the score can
    therefore differ,
- the **Daily values**: steps, sleep, resting heart rate, HRV, VO2max and weight, with a day, week or
  month of their own:
  - **Day**: the steps of each hour beside the usual ones, with sleep and activities on the same axis,
    and each value as a point in its usual range. Without a value that day it is the last one before,
    with its date. **Everyday** steps are those outside of activities, **Training** those during them;
    together they are exactly the number of Apple Health.
  - **Week**: a bar per day, split into everyday and training, grey until the steps in training are
    known; and the average of each value against the week before.
  - **Month**: each day filled by its value, the highest and lowest and the change to the month before.

  As with the activities, **Today**, **This week** or **This month** leads back from another one.

  What is usual comes from the 60 days before: the average of the steps, which include those in
  training, and for the values the range without the lowest and highest tenth. With fewer than 14
  values nothing is called usual. The steps of a day that is not over count in totals, but not in
  averages, the lowest value or changes,
- the [**Goals**](#goals) below the day, the week and the month,
- the **Trends**, from any value and with **Show trend** in the month: the average of the last 7 days
  for each day, of the last 14 for weight and VO2max, over 1 to 12 months, above the kilometres run and
  walked per week,
- the **Connections**: [Keep all in sync](#syncing), the [paired Mac](#with-the-mac) with the last sync and the switch for the
  [daily values](#daily-values-on-the-mac), then
  **Apple Health**, which is connected from the start, and the [providers](#providers) you signed in to, each with its
  own **Sync now**, and
  under **Add** the others. Tapping a provider shows what is transferred with it. **Choose** for
  TCX and GPX files is there as designed but does nothing yet. Apple Health has a tick once something from it was read. Its row
  says that access is or may be missing, and opens the settings of iOS instead, when Apple Health
  reports it, when everything was read and there was nothing, or when what was read before is not
  found any more (no activity of the last 30 days, or a whole kind of daily value),
- **More**: your [goals](#goals), with how many are reached right now, your [training plans](#training), the [**Routes**](#routes-and-segments), and the
  [**Settings**](#settings): what you can say about yourself, your heart rate zones, whether the map may
  be loaded, and [about the app](#about-the-app).

The bar at the bottom leads to **Activities**, **Daily values**, **Connections** and **More**. Each keeps
its position when you switch, and back leads to where you came from.

It stores what it has read in a database on the iPhone and shows that at once when it starts. Turning
to another day, week or month shows what is stored; only one that began after the last read is read
then. Until a new day is read, the last values are there with their date, but not yet its steps. The app
reads when it opens or comes back from the background, when you pull down and from the [button beside the title](#syncing):

- **The first time** it reads all activities, without route and heart rate, month by month from the
  newest to the oldest, and the daily values: first the last 14 days, then quarter by quarter back to
  September 2014, when Apple Health appeared. A bar shows how far it is; each month is there as soon
  as it is stored. If this is interrupted, it goes on from there. If it finds no activity at all, the
  access can have been missing: as soon as one from 30 days before that read or later is there, the
  earlier ones are read once more.
- **After that** it reads the activities from 30 days before the last read on, as the watch and other
  apps can write them late, and each kind of daily value from 7 days before its last one, or for the
  last 14 days if there is none. An activity that is no longer in Apple Health is removed if it lies in
  that time. What is added or deleted with an earlier date is not noticed.
- **The course of a day** (steps per hour, when you slept) and the steps in training are read when the
  day or its week is shown, together with the hours of the 60 days before it that are missing. They are
  stored until the daily values of that day are read again.
- **Route and heart rate** of an activity are read once, when the activity or its day is shown, or
  when the analysis of a later one needs them: the first analysis reads those of all activities before
  it, with a bar. Only if there were none they are looked for again; for the trend only in the first 30
  days after the activity. When the app finds the very first route or the very first heart rate of all,
  the access can have been missing: the earlier activities without one are then read once more for the
  trend.

Apple Health answers with nothing both when there is nothing and when it may not be read. An empty
answer therefore removes nothing: if the only activities of the last 30 days are deleted, they stay
until there is another one. If the iPhone is locked while the app reads, it goes on when the app is
shown again. After any other failed read a message says why; pull down to try again.

It asks for birthday and sex only when you let it [fill in the settings](#settings) from Apple Health.
It only asks for read access. It sends activities and details to the Mac you pair, your daily values only if you [allow that](#daily-values-on-the-mac),
and activities to a
[provider](#providers) only if you turn on **Export** there. If you allow the
[map](#map), its provider sees which area you look at. If nothing
shows up or a kind is missing, allow the access in the Health app: profile picture > Privacy > Apps >
RunningMate. (iOS does not tell apps what was denied.) The row under **Connections** names the way in
the Settings app: Health > Data Access & Devices > RunningMate.

## Syncing
The button beside the title of **Activities** and **Daily values** opens a small menu with one row for each sync: **Mac**, if
one is paired, which reads Apple Health and exchanges with the Mac, else **Apple Health**, which reads it again; and one for each
[provider](#providers) you signed in to. A row says that it is syncing, with its progress where there is one, when it last did,
or what went wrong. Tapping it starts that sync alone, and a message then says how it went. A running one cannot be
started twice, and one with nothing to transfer cannot be started.

**Keep all in sync**, in that menu and at the top of **Connections**, is off until you turn it on. It is kept on this iPhone
only.

- **Off:** opening the app and coming back to it read Apple Health and sync the Mac, nothing else. The providers sync only
  when you start them.
- **On:** they sync then, too. Turning it on starts every sync that is not running.

Under **Connections** each provider you signed in to also has a **Sync now** of its own, and so does the Mac.

## Title and description
The pencil on the screen of an activity opens a sheet for its title and a short description; both are optional, of any
length, and cleared by emptying the field. A title takes the place of the sport wherever the app names the activity: in the
lists, on its screen, in the choice between those of a day, in the analysis and on the map. The last three shorten a long
one. The description is only on the screen of the activity. With a paired Mac both are
[synced](#titles-and-descriptions-on-both).

## Map
**Open map** shows the route on a map with four layers only: ground, green areas, water and roads, also
small streams, tracks and paths. It has no names, houses or symbols. One finger moves it, two zoom.

- The route is coloured by **Pace** (speed for rides and other sports), **Heart rate** or **Elevation**; only
  what was recorded along it can be picked. The values are those of the analysis. The scale goes from the 5th to
  the 95th percentile, so that single wrong positions do not take it up; what lies beyond has the colour of its
  end. Where there is no plausible value, the route is grey. A route shorter than 100 m has one colour.
- The marks are full kilometres along the recorded route: every one, second, fifth, tenth and so on, at most five.
- Below it are the curve, distance, duration and the average, or the climb.
- [Segments](#routes-and-segments) lie as a shadow under the route, each with its number.

The map is data from [OpenStreetMap](https://www.openstreetmap.org/copyright) as vector tiles of
[OpenMapTiles](https://openmaptiles.org) from [OpenFreeMap](https://openfreemap.org). The **i** button at the
bottom left of the map names them, each with a link to its page; so does **Map data** under
[About](#about-the-app).
OpenFreeMap needs no account and promises no availability. Whoever loads a map tells the provider the area, often
the one around the own home, so:

- Nothing is loaded before you agree. The first **Open map** asks; without an answer it asks again the next time.
  **Load the map from the internet** in the [settings](#settings) turns it on and off at any time.
- Only the numbers of the tiles around the route are sent, never the route.
- What was loaded is stored on the iPhone, up to 100 MB; what was not used for longest goes first. Offline or
  turned off, the app shows what is stored, if need be a coarser map of the area, and else only the route. It
  never shows an error in place of the map, and looks again while the map is open.

The previews of a day and an activity are pictures: drawn once for light and for dark, stored, and shown from then
on. One that lacks a part of the map is not stored but drawn again the next time. A picture goes when the route
changes or the activity is deleted. No text is on them; the one of an activity has the **i** button once it shows
the map.

## Settings
Birthday, sex, weight, maximum and minimum heart rate are all optional: the app never asks for them, and
works without. Each can be entered, changed and removed; without a value its row says what it would be
good for. Without a maximum or minimum heart rate its row says which one counts instead: the maximum comes
from age and sex, else it is 180 bpm, and the minimum is half of it, by the
[rule of the desktop app](../docs/metrics/heart-rate-zones.md#your-heart-rates)
([ADR-0019](../docs/adr/0019-heart-rate-basis.md)). The weight is used for the power in the effect score.
The limits are those of the [desktop app](../docs/ui/user-settings.md#details). Without a paired Mac the
details stay on the iPhone; with one, **Match with your Mac** [matches them](#details-on-both).

**Fill in from Apple Health** is off at first. Turned on, it asks for access to birthday and sex, and
then fills what you did not enter yourself:

- The weight follows the last measurement. Birthday and sex are read again whenever the app opens. If
  Apple Health no longer gives one, the last one stays, as that can also mean missing access.
- Maximum and minimum heart rate are not in Apple Health.
- What you remove stays empty until you take the value of Apple Health again, or turn this off and on.

The **heart rate zones** have the three [methods](../docs/metrics/heart-rate-zones.md#methods) of the
desktop app and are the same there for the same details. Until you pick another one it is the percentage
of the maximum heart rate. Zone 1 starts at the minimum heart rate. Karvonen uses the latest resting heart
rate of Apple Health instead, else 60 bpm; it cannot be entered and needs no turning on. A line below says
what the zones are calculated from. Your own limits begin with the suggestion of the desktop app and stay
when you change the method.

**Delete all details** asks first. It also deletes your own limits and turns off filling in. If the
details were matched with the Mac, they disappear there, too, with the next sync; the question says so.

### Shoes and bikes
Shoes are for runs and walks, bikes for rides, by the rules of the [desktop app](../docs/ui/user-settings.md#shoes-and-bikes).
You choose them on the screen of an activity; none is suggested. Their kilometres are those of all activities they were
chosen for. What is no longer **In use** keeps them, but is only offered where it was chosen. A swim or another sport is
not asked for shoes, unless the Mac has some for it. The weight of a bike is only a note: the power is calculated with
[8 kg](../docs/metrics/activity-data.md), as on the Mac.

### Language
The app is in the language of the iPhone, or in English if that is not French or German. **Language** opens the
settings of iOS at those of the app, where another one can be chosen for it alone; iOS offers that once the iPhone
has more than one language.

The words are those of the [list of terms](../docs/i18n/terms.md). Every text in `lib/texts.dart` has all three
languages as required arguments, so without a translation the app cannot be built. Numbers, dates and plurals go
through `intl`.

### About the app
The last part of the settings: version and build number, **Map data** with the same credits as on the map,
**Font** with the licence of Geist, and **Open-source licences** of the packages the app is built with.

## Providers
Under **Connections**, tap **Garmin Connect** and then **Sign in at Garmin Connect**. That opens Garmin's own
page, styled like the app, under **Sign in to Garmin Connect**: the app does not see your password, and keeps what it
gets for the login only in the keychain of this iPhone
([ADR-0012](../docs/adr/0012-garmin-login-on-garmins-page.md)). From then on activities are exchanged when you start
its [sync](#syncing): in the menu beside the title, with **Sync now** under **Connections** or on the screen of the provider,
and right after signing in. With [Keep all in sync](#syncing) also when the app opens or comes back from the background.
The sync [with the Mac](#with-the-mac) is another one: neither waits for the other or says anything of it.

- **Import** is on, **Export** is off until you turn it on. Both only apply to the sports you pick (running, cycling, walking
  with hiking) and to activities since the date you pick, 30 days before you signed in unless you change it.
  Other sports are not transferred.
- The same recording from several places is there once, by the same rule as [with the Mac](#with-the-mac); **Synced with** names
  them all. The version with route and heart rate stays, then one with a route, then one with heart rate, else the
  one that was there first. A version the Mac has is not replaced. What Garmin's own app writes to Apple Health is
  left out if Garmin has the activity here, also with another distance if it starts within a minute.
- If you turn on the import or a sport later, everything since the date follows, also better versions of what is
  here from Apple Health.
- An activity is never uploaded to where it came from or already is, nor if Garmin's own app wrote it to Apple
  Health. Of two versions in Apple Health one is uploaded. One without a route waits a day, as the watch can write
  it later.
- What you delete in Apple Health or on the Mac does not come back from a provider. If you delete an activity in
  Apple Health, it goes here, too, even if the version shown is the one from Garmin. It stays at Garmin.
- Garmin does not offer this officially. If something works differently there, the row says **Unavailable at the
  moment** and its screen the step that failed. Everything else goes on. What failed is tried again with the next sync,
  except an upload Garmin could not use.
- **Sign out** keeps the activities on both sides, and resets what you picked.

### Strava
Activities are only uploaded to Strava, none come from there: **Import** is off and cannot be turned on yet. The same
rules apply as above; **Export** is off until you turn it on.

Strava asks for an app of your own ([ADR-0014](../docs/adr/0014-strava-with-own-app.md)), and wants a
subscription for that. Create it at [strava.com/settings/api](https://www.strava.com/settings/api) with
`localhost` as **Authorization Callback Domain**. **Sign in at Strava** then asks once for its client ID and
client secret, which are kept in the keychain of this iPhone, and opens Strava's page in a browser. Leave both
boxes ticked there: one is for uploading, the other for seeing what is there already.

- To change the client ID and secret, tap **Client ID** while you are signed out. They stay after signing out,
  until you tap **Remove** there.
- If Strava refuses them, or a box was not ticked, the screen of Strava says so. Everything else goes on.
- An upload Strava has not read after about 20 seconds is looked for, or tried again, with the next sync.

## With the Mac
**Pair** under **Connections** shows a code to enter on the Mac;
[Sync](../docs/ui/sync.md#iphone) describes both sides. From then on both exchange activities
directly in the local Wi-Fi ([ADR-0009](../docs/adr/0009-local-network-connection.md)): when the
app opens or comes back from the background, with **Mac** in the menu [beside the title](#syncing), with **Sync now**
or by pulling down under **Connections**, and with **Sync now** on the Mac while the app is shown
([ADR-0023](../docs/adr/0023-the-mac-asks-for-a-sync.md)). After a sync from that menu a message says what happened, such as
"3 sent to the Mac, 2 received", that **the Mac was not reached** if it isn't in the Wi-Fi, or that it **does not answer** if it
was found but the exchange broke off. Without the Mac everything else works as before.

- Activities from Apple Health and the [providers](#providers) go to the Mac as TCX files with route and heart rate, all of them the
  first time. Without a route, a run, ride, walk or hike waits on the Mac for one to be drawn; other
  sports are not sent.
- Activities the iPhone does not have come from the Mac and are shown like the others. They are not
  written to Apple Health.
- The last change wins, and deleting beats changing. What was changed or deleted on the Mac stays so,
  even though Apple Health still has the old version. For a version from the iPhone the end of the
  activity counts as its change, until it is changed in Apple Health; then the time the app notices
  it. A new title on the Mac is no change to the recording.
- A route or heart rate that Apple Health gets later is sent, too, but replaces nothing that was
  corrected on the Mac. Heart rate the Mac never had is added to the corrected version.
- An activity that disappears from Apple Health is deleted on the Mac, with its title, notes and
  photos, unless Apple Health has another copy of the same recording. This counts only for what
  Apple Health had since the pairing: a new iPhone gets its activities from iCloud little by little.
  What was deleted in Apple Health before can come back from the Mac.
- The same recording from two sources (starts at most 10 minutes apart, distance within 1 %, at least
  50 m) is shown once, as Apple Health has it. If the Mac finds an activity of that day with about
  the same distance but another time, it does not take the one from the iPhone.
- What fails for a moment is caught up on the next time. What the Mac could not use is only sent
  again after it changed.
- An error with one activity keeps none of the others from being exchanged. After the activities come shoes and bikes, goals,
  training, segments and daily values; each is exchanged even if one before failed, and the button and **Connections** say
  what was not updated. While it runs, **Connections** shows the part and how far it is, and tells the Mac, too
  ([ADR-0017](../docs/adr/0017-sync-progress-and-result.md)). Coordinates, altitudes and heart rates in a file of the Mac that are no numbers, such as `NaN`, are left
  out.

### Details on both
Birthday, sex, weight, both heart rates, the method of the zones and your own limits are matched with
the Mac at every sync, before the activities. Pairing turns that on, **Match with your Mac** in the
settings turns it off and on. If the Mac was paired before the app could do this, it is off until you
turn it on.

- The first time, each side gets what only the other one has. Where they differ, the app asks what should
  apply; until you choose, nothing changes on either side. An empty iPhone deletes nothing on the Mac.
- After that, a change or removal on one side applies to both. If both changed the same, the later
  change wins.
- What Apple Health fills in counts as the value of the iPhone, from the day it was measured. It goes
  on following Apple Health until the Mac has another value that applies; that then counts as entered.
  What disappears only because you turned off filling in comes back from the Mac.
- A maximum heart rate that is not above the minimum one is never made of two sides: then both heart
  rates come from the same one.
- A RunningMate on the Mac from before the minimum heart rate calls it the resting one; it is matched all the
  same.
- Turned off or disconnected, both keep what they have. After that it begins as the first time.
- Name, height and your own VO2max stay on the Mac. If RunningMate there is too old to
  match details, the activities are exchanged all the same.

### Titles and descriptions on both
[Title and description](#title-and-description) are exchanged in both directions
([ADR-0018](../docs/adr/0018-title-and-description.md)); the desktop app calls the description comment. Each has its own
time: the later change wins, that of the Mac if both are equally late, and clearing is a change, too. The iPhone does not
get titles the Mac made up on import. A change is told at once if the Mac is within reach. What belongs to an activity the
Mac does not have waits. An app on the Mac that is too old for it is no error.

A corrected effect score goes the same way, with its own time
([ADR-0022](../docs/adr/0022-effect-score-correction.md)).

### Shoes and bikes on both
[Shoes and bikes](#shoes-and-bikes) are exchanged in both directions, and what you chose for each activity
([ADR-0015](../docs/adr/0015-sync-in-both-directions.md)). The later change wins. Those of the same name are one, a
choice for an activity the Mac does not have waits here, and deleted ones are gone on both. A change is sent at once if
the Mac is within reach.

### Goals
Your [goals](../docs/ui/goals.md#on-the-iphone) are set, changed and deleted here by the rules of the desktop app, with or
without a Mac. Where one is shown follows from its period (`Goal.shownIn`): a day, week or month with the activities
once it is reached, and below the daily values also on the way; any other only under **More > Goals**. A star marks
the activities that reached one.

- With a paired Mac progress, streak and stars are calculated from the activities as the Mac has them. So both show the
  same: a new run counts once it was synced, and one without a route once the route was drawn on the Mac. The star goes to
  the activity here that starts closest.
- Without a Mac, or while it has not counted yet, the activities of the iPhone count. A climb is read from the route, only
  if there is a goal for one. Nothing waits for that: **More > Goals** says how far it is, and below the daily values such a
  goal is left out until its climbs are read.
- Steps always come from Apple Health. They are a goal for a day, a week or a month and never give a star.
- They are synced in both directions, after the activities and right after a change
  ([ADR-0015](../docs/adr/0015-sync-in-both-directions.md)). The last change wins, and deleting beats changing. The same
  goal on both without having been synced is there once.
- A goal of a kind the app does not know, as the Mac has a newer version, is left out, but kept until the app
  knows it. The Mac does the same.
- Without a name of your own a goal is stored with what it asks for in the language of the app, such as "3 activities every
  week". Both apps recognise that and say it in their own language. One that you named yourself keeps its name.
- Without the Mac within reach the goals go on as of the last sync, also into the next week or month.
- If there are goals, but none for the day, week or month shown, the section says so and still leads to the others.
  Without any there is no section, and **More > Goals** offers to make the first.
- If RunningMate on the Mac is too old to sync goals, those there are shown, but cannot be changed here. Disconnecting
  keeps the goals on both. Another Mac gets them, too.

### Training
**More > Training** shows your [training plans](../docs/ui/training.md#on-the-iphone), and matches and rates your runs by the
rules of the desktop app, with or without a Mac. Calendars, days and the screen of an activity show the sessions, too; the
daily values show none.

- Plans and sessions are synced in both directions ([ADR-0015](../docs/adr/0015-sync-in-both-directions.md)). Which run did a
  session is never sent, only a run linked by hand. It is sent by the name the Mac has it under, and the link goes when the run
  is deleted, without taking the place of what was changed on the Mac since. While the Mac lacks the run, such as one without a
  route, the session waits.
- A run counts with the numbers the desktop app has of it: along its route, or those of Apple Health without one.
- The plan shown first is the active one, else the next one planned, else the newest. A row to pick one is there with two or more.
- Until the runs of the days around it were read, a session that is over has no rating instead of looking missed: during the
  first read, and for days since the last one.
- A new plan is made in three steps from the runs of the last 26 weeks, by the rules of the desktop app. If they cannot all be
  read, it says so and starts from those that are known. What may make a plan less good is said above its preview, and keeps
  no plan from being made.
- A plan is stored with its sessions, and the goal if one is wanted, all at once. It is named as the desktop app would name it;
  both recognise such a name, and this app says it in its own language.
- A session can be changed, skipped, deleted and added. Only a change of what it asks for marks it as changed by hand, not
  another run or skipping it. Only what was changed is stored, over what the Mac changed meanwhile.
- Its date lies between the start of the plan and the race, or the end of the last week. Runs can be picked up to 3 days before
  and after it. As long as a value is missing, it cannot be stored.
- Adapting plans the sessions from today on again, with the km of the last 3 weeks but no more than the plan had for this week,
  by the rules of the desktop app. Changed, skipped and linked ones stay, with nothing else on their day. It is there until the
  plan is over.
- A plan can be renamed, archived, taken back and deleted. Its runs and goals stay.

### Routes and segments
**More > Routes** shows the [segments](../docs/ui/segments.md) of the Mac by sport, each with its best and last time. One
opens with its map, elevation profile, the course of the times and the ranking, whose rows lead to the activities. The
screen of an activity lists what it passed, with a trophy for the first three places.

- They only come from the Mac, at the end of each sync ([ADR-0015](../docs/adr/0015-sync-in-both-directions.md)): the iPhone
  neither searches activities nor calculates places. So a new run has its segments once the Mac has searched it.
- A segment has one number in an activity, also if it is passed several times; each pass has its own row.
- A try whose activity is not on this iPhone counts and is shown, but leads nowhere.
- **More** counts the tries among the first three in activities that are still **New**.
- After disconnecting they stay as of the last sync, with its date. If RunningMate on the Mac is too old to hand them over,
  nothing changes here.

### Daily values on the Mac
**Send daily values to the Mac** under **Connections** is off until you turn it on, and the app asks once after pairing
([ADR-0016](../docs/adr/0016-daily-values-from-the-iphone.md)). Then steps in total and per hour, those in training per hour, sleep, resting heart rate,
HRV, weight and VO2max go to the paired Mac at the end of each sync, with the numbers shown here.

- The first time it is the last year, or all days since the start of the oldest goal for steps if that is earlier, so that
  the Mac counts the same. The newest days go first. After that it is the last seven days, those that are missing
  and those whose values changed, such as one that arrived late.
- After the update that added the steps in training, all days go once more. Steps of an activity that arrives late
  follow, too.
- Turned off, nothing more is sent. A question offers to delete what the Mac has. If it is not within reach, that is done
  with the next sync, and the switch says so until then.
- Below the switch is how many days the Mac was sent and when. If RunningMate there is too old, a warning says so, also after a
  restart, and the sync does not count as complete. They are sent once it is updated.
- Nothing comes back from the Mac: what is shown here is always from Apple Health.
- Disconnecting turns it off. What the Mac has stays there, and can be deleted in its settings.

**Disconnect** keeps the activities, details, goals and training plans on both. The iPhone cannot tell the Mac, so before
pairing again it has to be disconnected there, too. If it is disconnected on the Mac, the app says so
at the next sync.

If the Mac is not found, check that RunningMate is open on it and allows the connection, that both are
in the same Wi-Fi, and that the iPhone may use the local network: Settings > Apps > RunningMate >
Local Network.

## Layout
- `lib/health/model.dart`: workouts and daily values, free of plugin types.
- `lib/health/period.dart`: the activities of a day, a week (from Monday) or a month and their
  totals.
- `lib/goals/goals.dart`: the goals and their progress, calculated as `db/goals.rs` of the desktop
  app does; a change there belongs here, too.
- `lib/training/matching.dart` and `paces.dart`: which run did which session, how it did, and the paces of a plan, calculated as
  the files of the same name in `app/src-tauri/src/training` of the desktop app do; a change there belongs here, too.
  `baseline.dart` and `generator.dart`: where a plan starts from and how it is built, likewise. `plan_draft.dart` and
  `new_plan.dart`: one while it is entered, and what is stored of it. `session_form.dart`: a session while it is changed.
  `adapted_plan.dart`: planning the rest of a plan again, as `adapt_in` in `db/training.rs` does.
  `plan.dart`: plans and sessions as they are exchanged, `training.dart`: how a plan stands, `training_controller.dart`: all
  of them with the runs that count.
- `lib/goals/goals_controller.dart`: all goals and whose numbers count for them. `goal_draft.dart`: one while it is
  entered. `mac_names.dart`: the names the desktop app makes up, by its words.
- `lib/mac/captions.dart`: titles, descriptions and corrected effect scores of the activities and their exchange with the Mac, by the rules of
  `db/captions.rs` in the desktop app.
- `lib/health/health_store.dart`: the database, with [sqflite](https://pub.dev/packages/sqflite):
  activities and what of them counts for the trend, daily values, the course of days, the details of the settings, the goals, the map, how far Apple Health was read,
  which activities are new and which were deleted.
- `lib/health/health_reader.dart`: what is read from Apple Health, and when it is read again.
- `lib/health/daily.dart`: what is calculated from the daily values: what is usual, averages, everyday
  and training steps, trends. `day_reader.dart` reads the course of a day. The desktop app calculates the same in
  `app/src-tauri/src/analysis/daily.rs`; a change to a rule belongs there, too. `test/shared_examples_test.dart` checks both
  against the made-up days in `app/src-tauri/tests/fixtures/daily_values`, and writes what is expected of them with
  `flutter test --dart-define=write_examples=true test/shared_examples_test.dart`.
- `lib/health/health_controller.dart`: what the screens show, and when the app reads.
- `lib/health/values.dart`: pace, speed, elevation gain, heart rate range and the gaps of a route.
- `lib/health/course.dart`: which curves an activity has and their points. `track.dart` and
  `grade.dart` calculate pace and GAP as `importer/track.rs` and `importer/grade.rs` of the desktop
  app do; a change there belongs here, too.
- `lib/health/training_effect.dart`, `effect_score.dart` and `fitness.dart` calculate as the files of
  the same name (and `cardio.rs`) in `app/src-tauri/src/analysis` of the desktop app do, `splits.dart`
  as `importer/segments.rs`; a change there belongs here, too. `test/desktop_parity_test.dart` has
  the numbers of the desktop app for made-up activities. `trackpoints.dart`: the points the Mac gets of an
  activity, which all of this starts from; `recording.dart`: what is made of them.
  `summary_reader.dart` finds what the earlier activities add.
- `lib/providers.dart`: the providers of activities. The connections, the screen of each and the exchange are
  made from this list, so another one needs only an entry there and a class for its requests
  ([ADR-0010](../docs/adr/0010-provider-interface.md)).
- `lib/providers/provider_service.dart`: what such a class has to do, and how it can fail. `garmin/` is the one
  for Garmin Connect; it makes the requests of `garmin/client.rs` and `oauth1.rs` of the desktop app, so a change there belongs
  here, too. `strava/` is the one for Strava, `test/fake_strava.dart` its answers in tests.
  `test/fake_provider.dart` is the test provider, in memory.
- `lib/providers/fit.dart`: reads what a provider hands over, TCX or FIT, the latter as `importer/fit.rs` of the
  desktop app.
- `lib/providers/provider_sync.dart`: one exchange with a provider. `provider_store.dart`: what it keeps in the
  database, and what is a duplicate or deleted; `provider_controller.dart`: which ones are connected, the order,
  and how the last exchange went. `sign_in_page.dart` shows the page of a provider with
  `ios/Runner/SignInPage.swift`; `web_requests.dart` has the requests, `provider_on_device.dart` the keychain.
- `lib/health/health_source.dart`: the interface to Apple Health. `health_kit_source.dart`
  implements it with the [health](https://pub.dev/packages/health) plugin, `test/fake_health.dart`
  in memory. Tests keep the database in memory too, with the SQLite of the system.
- `lib/health/same_recording.dart`: when two activities are the same recording. `health_reader.dart` says which
  version is the more complete one.
- `lib/profile/profile.dart`: the details and all their rules: limits and what Apple Health fills.
  `lib/health/heart_range.dart` has the heart rates that count, `zones.dart` calculates the
  zones, as `heart_range` and `resolve_zones` in `db/users.rs` of the desktop app do; a change there belongs here, too, and so do limits changed in `validation.ts`.
  `profile_store.dart` keeps the details in the database, `profile_controller.dart` changes them.
  `matching.dart` has the rule for what applies to iPhone and Mac.
  `training.dart` brings an activity, those before it and the details together for the analysis.
- `lib/map/tile_source.dart`: where the map comes from: the address of the provider is one constant,
  `mapTilesAddress`. Another one has to offer a TileJSON with the layers of OpenMapTiles. `test/fake_tiles.dart`
  makes up a map.
- `lib/map/map_tile.dart`: reads a vector tile and decides what belongs to which layer. `map_camera.dart`: which part
  of the world is seen, and its tiles; `map_painting.dart`: draws them, for the map and the previews;
  `route_colors.dart`: the colours and marks of a route. No map package is used: four layers without names need none.
- `lib/open_link.dart`: opens the pages of the map credits in the browser, with `ios/Runner/AppDelegate.swift`.
- `lib/map/map_controller.dart`: whether tiles may be loaded, and where one comes from. `map_store.dart`: tiles, previews and
  the choice in the database.
- `lib/mac/mac_link.dart`: the interfaces to the Mac: finding it, the keychain, the requests.
  `mac_on_device.dart` implements them with [bonsoir](https://pub.dev/packages/bonsoir) and
  [flutter_secure_storage](https://pub.dev/packages/flutter_secure_storage), `https_mac_link.dart`
  the requests; `test/fake_mac.dart` is a Mac in memory.
- `lib/mac/mac_pairing.dart`: pairing with a code. `pairing_keys.dart` and `spake2.dart` calculate
  the keys as `iphone/pairing.rs` of the desktop app does; a change there belongs here, too.
- `lib/mac/mac_sync.dart`: one exchange with the Mac. `mac_store.dart`: what it keeps in the database;
  `tcx.dart`: writes and reads TCX files. `details_match.dart`: one match of the details.
  `entry_store.dart`: what is kept on both, such as goals, by one rule for every kind, and `entry_sync.dart` one
  exchange of it. `daily_sync.dart`: which daily values are sent, and `daily_store.dart` which were, and whether they may be.
  `sync_report.dart`: how far an exchange is, for the screen and the Mac. `mac_controller.dart`: the paired Mac, and how the last exchange and match went.
- `lib/segments/segment_store.dart`: the segments of the Mac in the database, as of the last sync. `segment.dart`: what a
  segment and a pass are, `segments_controller.dart`: which passes belong to an activity. `lib/map/route_passes.dart` puts
  them on the map.
- `lib/theme`: colours, type, radii and spacing of the design, in light and dark as the system is
  set. The font is Geist (`assets/fonts`, with its OFL licence). `geist-LICENSE.txt` there, which the app shows,
  is a copy of the one in `mobile-screens/html`.
- `lib/widgets`: the building blocks of the design: card, segmented switch, value tile, sport icon,
  tab bar and the lines between iPhone and Mac. The icons are line icons drawn with `flutter_svg`.
- `lib/screens`: the screens; `lib/texts.dart` and `lib/sport_names.dart`: all texts. The reasons iOS
  shows when asking for access to Apple Health and the local network are in
  `ios/Runner/*.lproj/InfoPlist.strings`. The one for writing is never shown; App Store Connect can
  ask for it because the plugin contains code that writes.

## Development
```sh
flutter pub get
flutter analyze && flutter test   # also on Linux
flutter test --update-goldens test/activity_golden_test.dart test/analysis_golden_test.dart test/connections_golden_test.dart test/daily_values_golden_test.dart test/golden_test.dart test/languages_test.dart test/map_golden_test.dart test/settings_golden_test.dart   # Linux only
```

`test/goldens` shows screens at 390 x 844, the settings as tall as they are, in light and dark, with made-up values, to compare with
the drafts of the design; `test/goldens/languages` has the main ones in all three languages. They are only compared on Linux, because macOS draws text differently.

Building needs macOS; the **iPhone app - TestFlight** workflow does it on every change on `main`.
