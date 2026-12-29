# Start Page
![Start page](../images/screens/dashboard_01.png)


The app opens on the start page, **Activities** in the sidebar (⇧⌘D). It shows your activities of a day, a week, a
month or a year, with the goals and the training of that time, or all of them as a list, and counts them as the iPhone app
does. In a narrow window the right column of the day, the week and the month moves below the left one, see
[Window sizes](main-window.md#window-sizes).

Below the title you see when the iPhone last synced, once it has, or [what failed](sync.md#iphone) then. The button at the top right opens the
[Connections](sync.md).

- **Day**, **Week**, **Month**, **Year** and **List** switch between the views. The page stays on the day you picked, or on
  the time shown so far. The [list](main-window.md#activities) has every activity, whatever time was shown before.
- **All**, **Running**, **Cycling** and **Walking** at the top right choose the sport for everything on the page: the
  activities and their sums, the photos, the goals set for that sport and the statistics. Training sessions are runs, so
  they show with **All** and **Running**. The choice stays when you change the view.
- A search or filter set in the [list](main-window.md#search-and-filters) applies to every view: the activities, their
  sums, the calendars, the chart and the photos. It is named above the page; click a part to take it out, or **Reset** for
  all of them. The goals, the training, fitness and form, and the statistics don't follow it.

Wherever an activity shows (a photo, a card, a record), click it to [open it](detail-window.md), or double-click it
for a window of its own. Previous and next in the open activity walk through the activities listed on the page.

## Moving through time
The arrows turn to the month, week or year before or after. In the day view they turn the week above the day. You can't move
past the current one. Click the name of the month, week, day or year to choose a **Date**, or **Today** to come back.

While the day, week or month shown isn't the current one, **Today**, **This week** or **This month** at the top right
leads back to it with one click, as do **View → Current Period** and ⌘T. The year and the list have no such button.

Everything on the page follows, except the statistics on the right: they always count up to today.

## How activities are counted
- An activity belongs to the day it started on, also if it goes on past midnight. Weeks start on Monday.
- A day is active with any activity, also one without a distance.
- Distances have one decimal in sums and none from 1,000 km on. Minutes that aren't full don't count there, and from 100
  hours on only full hours show.
- Times, in the sums and on the cards, leave out [pauses](../metrics/activity-data.md#duration-and-pauses), as on the
  iPhone. The sums are the same in every view, also in the list and the statistics. The **Duration** of one activity in
  the table and the open activity, and the [goals](goals.md) count the time with pauses, so theirs can be longer. The
  pauses of other sports, such as yoga, aren't known here.

## Month
The calendar has a circle for each active day. It grows with the distance of that day and has its full size from 32 km on.
Today has a ring. Below the calendar you see the distance, the time and the number of active days.

Click a day with activities or a planned session to see only that day; click it again, or the cross beside its name, to
see the whole month again.

The marks at the days:

- **Training planned**: a dashed ring, or a small dashed circle on a day that already has an activity.
- **Training rated**: a coloured sign tells how the session went: a check as planned, a minus partly done, an arrow up
  harder and an arrow down easier than planned, a cross missed, a double arrow skipped. A session counts for the day it
  was run on, see [Training](training.md#matching-runs-to-sessions).
- A red dot: an activity of that day is [new](#new-activities).

In the middle are the 24 latest photos, up to the end of the month shown; scroll the row sideways. Below them are the
activities, newest first, ten at a time; **Show more** adds the next ten. The wider the window, the more cards stand
beside each other. Each card shows:

- the title, below it the date, the time and the sport, the distance and the time without pauses,
- **New**, a star if the activity reached a [goal](goals.md), the sign of its training session, and a trophy if it is in
  the top 3 of a [segment](segments.md); hover them for the details,
- the comment, and beside each other the map of the route and the photos, three in all; with more, the last one shows how
  many are left,
- **Pace** (**Speed** for rides), **Elevation** and **Heart rate**.

## Week
A bar for each day grows with its distance, against the longest day of the week, with the kilometres above it. The days
have the same marks and can be clicked as in the month. In the middle are the training sessions of the week and its
activities as short cards.

## Day
The week at the top shows which days have activities or sessions; click one to go to it. Later days open only if a
session is planned. On the left you see the day's distance and time, and when on the day the activities were, from 6 to
22 h or wider if one lies outside. Below that are goals for a single day that were reached and the day's training. The
activities on the right have a larger map.

## Year
![Year](../images/screens/dashboard_02.png)

At the top are the number of activities, the distance, the time and the active days of the year, out of the days gone by so
far. Below them:

- **The last 52 weeks**: a square for each day and a column for each week, Monday at the top. The longer you trained that
  day, the stronger the colour, measured against the longest day shown. Hover a square for the date and the time. For a
  year that is over it shows that year, day by day.
- **Volume**: a bar for each of the last 12 months or weeks, in the colours of the sports and with the total above it.
  Choose **Distance**, **Time** or **Elevation**, and **Months** or **Weeks**; the choice is kept. Hover a bar for the sports
  in it. For a year that is over the bars end with it. The first weeks of a year still show some of the year before, as the
  dates below the chart tell.
- Fitness, form and the statistics, as beside the month.

## Goals
In the month and the week, a card with a star names each goal reached in just that period: the monthly goals in the
month, the weekly ones in the week. **Open goals** lists those that are running and not reached yet, with what is done and
the days left; it only shows for the current month and week. For a goal in one activity it shows the best so far. If only the iPhone knows how a goal
for steps stands, it says so. **Show all**, or **Set a goal** while you have none, opens the [Goals](goals.md) page.

## Training
**Training this week** in the current month shows the sessions of this week: the kind of session, its day and pace, its
distance, and what you ran or how it stands. The week and the day show their own sessions. **Show plan** opens the
[Training](training.md) page.

## New activities
Activities added since you last opened the app are marked **New**, also older ones you just imported. The marks stay
until the next opening: starting the app, or coming back to its window after 30 minutes or more. What arrived meanwhile,
such as from the iPhone, is new then. Nothing is marked the very first time.

## Fitness and form
At the right of the month, the week and the year:

- **Fitness**: your fitness as a share of your best so far (**of your best**) and how much it changed in four weeks.
- **Form**: your form as a share of your fitness, with its zone (for example **Optimal** or **Fresh**).

Both are as of the end of the time shown, or today. Click one to open the [Fitness](health.md) page, which explains both.

## Statistics
Below them are the statistics of one sport. They follow the sport chosen for the page (running for **All**); the icons at
the top show another one.

- **Last 4 weeks, average per week**: activities, distance, time and elevation.
- **Personal records**: for each distance, your fastest time for a stretch of that distance within any activity. Hover
  one for its pace (speed for rides) and the date; click it to open the activity.
- **This year** and **All time**: the number of activities, distance, time and elevation.
