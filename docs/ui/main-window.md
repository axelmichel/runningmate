# Main Window

The main window has the sidebar on the left and the current page beside it, with its name at the top. The list of
activities shows the details of one activity on the right.

![Main Screen](../images/screens/main_01.png)

## Sidebar
The entries are named and ordered as in the iPhone app. Hover one to see its shortcut; the same pages are in the
**View** menu.

| Entry | Shortcut | Page |
|---|---|---|
| **Activities** | ⇧⌘D | The start page, by day, week, month or year, see [Start page](dashboard.md), or as a [list](#activities) |
| **Daily values** | ⇧⌘V | See [Daily values](#daily-values) |
| **Connections** | ⌘O | Imports activities from files, a folder, Garmin Connect or the iPhone, see [Connections](sync.md) |
| **Goals** | ⇧⌘O | See [Goals](goals.md) |
| **Training** | ⇧⌘T | See [Training](training.md) |
| **Routes** | ⇧⌘G | The segments, see [Routes](segments.md) |
| **Fitness** | ⇧⌘H | Fitness, form and heart rate, see [Fitness](health.md) |
| **Heatmap** | ⇧⌘M | See [Heatmap](heat-map.md) |
| **Gallery** | ⇧⌘P | See [Gallery](gallery.md) |
| **Compare** | ⇧⌘C | See [Compare](compare.md) |

At the bottom:

- **Search** (⌘F) opens the list of activities with the cursor in the search field, see
  [Search and filters](#search-and-filters).
- **View → Current Period** (⌘T) is only in the menu: it leads the [start page](dashboard.md#moving-through-time) or the
  [daily values](#daily-values) back to the current day, week or month. It does nothing while that is shown, or while an
  activity is open.
- **Settings** (⌘,) opens the app settings, see [Settings](settings.md). Your profile, shoes, bikes and heart-rate zones
  open from there, see [User settings](user-settings.md).
- The last line tells how far a running sync with the iPhone is, else when it last synced and what came of it, or that it hasn't
  yet or that none is paired. Click it to open the connection with the iPhone. If something failed in
  the last sync, it says [at which part and why](sync.md#iphone). In the collapsed sidebar it is an icon, which turns while a sync
  runs, with a green dot if the last one was less than a day ago and complete; hover it to read the line.

The button at the top (also ⌘B) collapses the sidebar to its icons and opens it again.

## Window sizes
The pages adapt to the width of the window:

- With at least 1200 px beside the sidebar, pages have three columns, otherwise two. The third column then moves below
  the first, or below the second in the month of the daily values. The year always has two. The map of the heatmap and the photos of the gallery always take the whole width.
- In a window of at least 1200 px, the sidebar stands beside the page, collapsed or open as you left it. Until you choose,
  it is open where three columns fit beside it, which takes 1432 px.
- In a narrower window it is collapsed. Opened, it lies over the page and closes again when you pick an entry, click beside
  it or press Escape. That doesn't change your choice for wide windows.

The app opens on the start page.

The list, the start page and the details update by themselves when activities are added, changed or deleted, also in the
background. Open windows stay open. The editor for fixing a route or its values is left as it is, so nothing you haven't
saved is lost.

## Daily values
Your steps, sleep, resting heart rate, HRV, weight and VO2max as the iPhone sent them, see
[Daily values](sync.md#daily-values). They can only be looked at here. The numbers are the same as in RunningMate on the
iPhone, calculated by the same rules.

![Daily values of a day, with made-up numbers](../images/screens/daily_values_01.png)

The line below the title says how old they are. Without a sync the last ones stay, also once no iPhone is paired any more.
The page opens on the last day the iPhone sent, and later days can't be chosen. As long as there are no values, it says how
to get them; **Pair iPhone** opens the connection with the iPhone. The button at the top right opens the **Connections**.

While another day, week or month is shown than that of the last day the iPhone sent, a button at the top right leads back
to it, as does ⌘T. It reads **Today**, **This week** or **This month**, or **Last synced day**, **week** or **month** if
the iPhone hasn't sent anything since that one began.

**Your usual range** is the middle 80 percent of the last 60 days before the day shown, or before the week shown. It needs
at least 14 values; with fewer there is no range, and nothing is called usual. A day that isn't over counts in totals, but
not in averages, the lowest value or a change.

### Day
- **Steps** of the day beside the usual ones; as long as the day isn't over, those usual until then. The chart shows when
  you slept, the steps of each hour against the usual ones, and your activities. Steps while running or walking are part
  of the total, but not of the **Everyday** bars.
- **Measurements**: each value with its place in your usual range. One that wasn't measured on that day is the last one
  before, with its date.
- **Trend** of the value you click, or choose above it.

### Week
- The steps of each day, split into **Everyday** and **Training**, with a line for the usual day, and their average and
  total. A day the iPhone hasn't told the split of yet has one grey bar.
- **Measurements**: the average of each value, its days in the usual range, and the change to the week before.
- **Trend**, as for the day.

### Month
![Daily values of a month, with made-up numbers](../images/screens/daily_values_02.png)

Choose a value at the top. Each day is filled the higher, the higher its value; click a day to read it below the calendar.
Below are the highest and lowest value and the change of the average to the month before. The change is left out if the
iPhone hasn't sent that month completely. Beside it are the trend and what the value means.

### Trend
The line is the average over the 7 days up to each day (14 for weight and VO2max, which are measured less often), the dots
are the single days. **1 month**, **3 months**, **6 months** and **1 year** end with the last day sent. Move the line
with the mouse or the arrow keys to read another day. **Change** compares the end of the line with its beginning. The
bars below are the kilometres you ran and walked in each week, if there are any. The usual range here is that of the time
shown.

### What a value means
**Values explained** opens it beside the day or week, for the value of the trend or any other. In the month it is on the
page, and the button scrolls to it. The texts are those of the iPhone app.

### Goals below the values
A goal for each day, week or month is shown with the period on the page, as it stands or as it ended; **Show all** leads
to the [goals](goals.md). A steps goal of a past period says **As of** with the date instead of missed until the iPhone
has sent all of its days.

## Activities
**List** on the [start page](dashboard.md) shows all activities, or those of the sport chosen at the top right. Switching
sport keeps a search or filter, but goes back to the first page and to sorting by date. **Activities** in the sidebar leads
back to the view shown before.

### Info cards
Four cards add up the activities shown, following the sport and any search or filter: **Activities**, **Distance**, **Time**
and **Elevation**. The time is without pauses, see [How activities are
counted](dashboard.md#how-activities-are-counted). The calendar of the last 52 weeks is in the
[year](dashboard.md#year).

### The table
The columns depend on the sport:

- **All**: **Type** (as a symbol; hover it for the name), **Date**, **Title**, **Duration**, **Distance**.
- **Running**: **Date**, **Title**, **Duration**, **Distance**, **Elevation (m)**, **Speed (km/h)**, **Pace (/km)**,
  **HR (bpm)**, **Steps**, **Pause**.
- **Cycling**: as running, with **Power (W)** instead of **Steps**.
- **Walking**: as running, without **Pause**.

After the title are a star if the activity reached a [goal](goals.md), the sign of its training session, and a trophy if it is
in the top 3 of a [segment](segments.md); hover them for the details. The duration is with pauses.

The button at the right end of the header row (**Columns**) adds optional columns: **Location**, the place the activity
started in (see [Settings](settings.md)), shown after the title. The choice is kept.

Click a column header to sort by it, and again to reverse the order; an arrow marks the sorted column. The columns up
to the title stay in place when you scroll the table sideways. The table shows 25 activities a page; the arrows below it
move between pages.

- **Click** a row to show the activity in the details panel.
- Click its title to [open it](detail-window.md) in this window. Previous and next there follow the order of the table,
  across pages.
- **Double-click** a row or a title to open the activity in a window of its own.
- The **⋯** button at the end of a row opens a menu:
    - **View details** opens the activity in this window.
    - **Re-import from TCX** processes the stored activity file again, for example after an update of RunningMate
      changed how something is calculated.
    - **Upload to Garmin Connect** uploads the activity (sign in under [Connections](sync.md) first).
    - **Delete…** deletes the activity, see [Deleting](#deleting).

## Search and filters
![Search and Filters](../images/screens/main_04.png)

The search field is above the list. Click **Search** in the sidebar, choose **View → Search** or press ⌘F to open the list
with the cursor in it, from any page. Type to search: the list updates after a short pause. The search ignores upper and
lower case and looks in the title, the comment and the place the activity started in. With several words, every word has to
appear, each in any of them and in any order: `Freiburg morning` finds the morning runs from Freiburg. Escape or the cross
clears the field.

Distances can be typed into the search field too (in km, with `.` or `,` for decimals); the other words are still searched
for:

| Type | Finds activities of |
|---|---|
| `10km` or `10 km` | about 10 km (±5 %) |
| `>21` or `>=21` | at least 21 km |
| `<5km` or `<=5` | at most 5 km |
| `10-15km` | 10 to 15 km |

A number without `km` or `<`/`>` (like `2024`) is searched for as text. Together with a distance range from **Filter**,
both apply: `<15km` with a filter from 5 to 20 km shows 5 to 15 km.

**Filter** opens a dialog. Click **This week**, **This month**, **This year** or **Last year** for the dates of that time, or
enter ranges for **Date**, **Distance** (km), **Duration** (minutes, with pauses) and **Elevation** (m). Empty fields don't
filter. Both limits are included; an upper limit below the lower one is raised to it. The button tells how many activities
match, together with the search and the sport, and shows them. **Reset** in the dialog clears its fields.

Each part of the filter shows beside the search field; click it to take it out. With more than one, or a search, **Reset**
clears everything. The search and the filter stay when you change the view or the page, and apply to every view of the
[start page](dashboard.md).

## Details panel
The details panel shows the activity you clicked, or else the latest activity of the sport shown. The button
beside **Filter** (**Toggle details panel**) shows or hides it. Where the page has three columns, the panel is the
third and the choice is kept; with two it is hidden at first and lies over the list when you show it. From top to bottom:

- **Overview**: the sport, title, date and time, the type, where the activity came from (**Source**: a file import, Garmin
  Connect or Apple Health) and the place it started in (once looked up), a map of the route, **Distance**, **Duration**,
  **Pace** (**Speed** for rides), for runs and walks **GAP** (the
  [grade-adjusted pace](../metrics/pace.md#grade-adjusted-pace-gap)), **Elevation** and **Heart rate**. Hover the map to get a
  button that saves the route as an image (PNG or SVG, white lines on a transparent background). If the activity came from or
  went to Garmin Connect, a line says so, with a button that opens it there.
- **Open activity** opens [the activity](detail-window.md): one click in this window, a double-click in its own.
- **Goals, sessions and trophies**: each [goal](goals.md) the activity reached, the [training](training.md) session it did,
  and the number of [segments](segments.md) where it is in the top 3. For the session, the distance, the pace and, for easy,
  recovery and long runs, the heart rate stand beside what was planned, each with a sign, and a sentence says why the run
  wasn't as planned. **Open session** opens the session to change it.
- **Photos, comment and summary**: the number of photos and the start of the comment and the AI summary. Click it to
  open the activity, where they are in full.
- **Weather**: the conditions with the average temperature, the strongest wind and the precipitation.
- **Best segments**: the fastest pace over set distances within the activity (1, 5, 10, 21 and 42 km for runs; 5 to
  200 km for rides; 1 to 50 km for walks).

Which boxes are shown can be chosen separately for runs, rides and walks in [Settings](settings.md) on the
**Activity panel** page: **Route map**, **Garmin Connect link**, **Goals, sessions and trophies**,
**Photos, comment and summary**, **Weather** and **Best segments**. The same choice applies to the overview of an
activity (except photos, comment and summary, which only show in the details panel). Other activity types show every box.

## Deleting
Choose **Delete…** in a row's **⋯** menu and confirm. The activity is removed with everything that belongs to it: its
archived file (and the original kept by a fix), splits, weather, best performances, segment passes, heat-map track, AI
summary and Garmin link, and the photos and videos copied into RunningMate. Linked photos and videos stay where they
are; only the link to them is removed. Goals and the distance of its shoe or bike are updated, and a training session it
was linked to stays in the plan, unlinked. Segments drawn on the activity are kept. Deleting can't be undone.

RunningMate remembers where a deleted activity came from and doesn't import that again, neither from a folder sync or
Garmin sync nor when you pick the file yourself. It only knows the sources it has seen for this activity: the file or
Garmin activity it was imported from, the Garmin activity it was linked to, and copies skipped as the same activity that
started within ten minutes of it (copies skipped by version 1.0.0 or earlier weren't recorded). A file counts as the same
if it has the same name and starts within ten minutes. A file named like a Garmin download
(`garmin_activity_{date}_{id}`) counts by its Garmin ID instead. The ID alone is enough, whatever the start, except when
it is only known from a Garmin link made by version 1.0.0 or earlier: then the start must be within ten minutes too. If you uploaded the activity and Garmin reported no ID for it, a Garmin activity or download
that starts within a minute of it counts as that upload.

The same recording from a source RunningMate never saw is imported again, for example the Garmin copy of a run you
imported from a file and never synced with Garmin. Delete it once more and that source is remembered too.
