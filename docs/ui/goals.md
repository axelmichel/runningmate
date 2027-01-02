# Goals

A goal is a target you set yourself: a distance, a time, a climb, a number of activities or steps. You can reach it in one
activity ("a 10 km run in under 50 minutes") or as the total over a period ("100 km a month", "3 runs a week",
"500 km in 60 days"), once or again and again.

## Setting a goal
Open the **Goals** page from the sidebar or with ⇧⌘O. The panel **New goal** stands beside the goals, or below them in a
narrow window. It starts empty, as on the iPhone: the box at the top asks for what is missing next and then says what the
goal asks for. Only then you can click **Create goal**.

- **Goal for**: **Distance** (km), **Time** (hours, the elapsed time of the activities), **Elevation** (m climbed),
  the number of **Activities**, or **Steps**. Another kind clears the target. Steps are those of a day, a week or a
  month, and always a total. They come from Apple Health: once the iPhone
  [sends your daily values](sync.md#daily-values), the goal shows its progress as of the last sync, with the date. Without
  them, or if it began after that, it says **State on the iPhone**. If days are missing here, for example after you
  deleted them on the Mac, only the periods after the last missing day count.
- **Sport**: all activities, or only runs, rides or walks. Steps have no sport.
- **Target**: the amount to reach, above zero. Type it or use the buttons beside it.
- **Counted**: **All together** adds the activities up over the period; **In one activity** needs a single activity
  to reach the target (the longest one, for a time). A number of activities is always a total.
- **Time limit**: only for a distance or climb in one activity, the most it may take, as minutes, M:SS or H:MM:SS, and
  optional. "10 km" with 50:00 is reached by any activity of at least 10 km that took 50 minutes or less.
- **Period**: a **Day**, a **Week** (Monday to Sunday), a calendar **Month** or **Year**, a **Number of days** (1 to
  3650), or **No period**: one stretch from the start date to the end date, or for good.
- **Repeat**: the goal starts over in the next period, or after each window of days. Without it, the goal has a single
  period and is reached or missed once. A goal with no period can't repeat.
- **Start**: the first day counted. Weeks, months and years follow the calendar, so the week, month or year holding the
  start date counts in full. A number of days runs from the start date. A start date in the past counts the activities
  you already did.
- **End**: tick **No end date** to let the goal run for good, or pick the last day. With no period, the end date is the
  last day counted. With a period, the period holding the end date is the last one, and it counts in full.
- **Name**: optional. Left empty, the goal is named after what it asks for, for example "100 km every month" or
  "10 km in under 0:50:00 in one activity".

## Status
Each goal has one of these states:

- **Upcoming**: the start date is still ahead.
- **Active**: the goal is running.
- **Reached**: a goal without repeat was reached.
- **Missed**: a goal without repeat whose period is over without reaching it.
- **Ended**: a repeating goal past its end date.

## Progress on the start page
The [start page](dashboard.md#goals) shows goals in two cards:

- With a star, the goals reached in the month, week or day shown, each in the view of its own period.
- **Open goals**, in the current month and week: the goals that are running and not reached yet, with a bar, what is done
  of the target and the days left. A goal in one activity shows the best so far, or **Not reached yet** before the first
  activity that counts.

With a sport chosen at the top right, only the goals set for that sport show. **Show all** opens the Goals page. Without
any goal, there is a **Set a goal** button.

A month or week further back shows the goals as they stood at its end: later activities don't count yet.

## The Goals page
![Goals page](../images/screens/goals_01.png)

Each goal has a card with its progress in the current period, what is still to go and the days left, what it asks for and
its dates, and the earlier periods as bars, oldest on the left, up to twelve of them. A bar is as high as the target was
reached, in the sport's colour, and fainter where it wasn't; hover it for the period and its value. Below the bars:

- **Activities with a star**, and the latest of them; click it to open the activity.
- **Best time**, for a distance in one activity once it was reached: the fastest of these activities, worked out for the
  distance of the goal. A 12 km run in 57:36 counts as 48:00 for a 10 km goal.
- **Reached**, for a repeating goal: reached periods out of those that are over or reached.
- **In a row**, for a repeating goal: the streak of periods reached in a row up to now. A running period that isn't
  reached yet doesn't break it.
- **Status** and **Period**, for a goal without repeat.

Filter by sport at the top. **Edit** opens the goal in the panel, where you also archive or delete it; **Cancel** leaves it
as it was. Archived goals are hidden from the start page and the list unless you tick **Show archived**, and keep their
stars. **Restore** brings an archived goal back. Deleting a goal asks first and removes its stars; the activities stay as
they are.

## On the iPhone
RunningMate on the [iPhone](sync.md#iphone) sets, changes and deletes goals by the same rules, with a Mac or without.

**More > Goals**, and **Show all** in the daily values, lead to all goals with their progress, earlier periods and streak.
**+** makes a new one. It starts empty: the app suggests neither a kind nor a value or period. The box at the top asks for
what is missing next and then says what the goal asks for; only then **Create goal** can be tapped. Tap the value to type
it, a time in hours. A time limit is typed as minutes, as M:SS or as H:MM:SS. A **Day** is a number of days, namely one.
**Edit** on a card changes a goal, and **Delete goal** asks before it does. Choosing another kind clears the target.

Where a goal is shown depends on its period:

| Period | Activities | Daily values |
|---|---|---|
| Day | below the days, once reached | below the course of the day |
| Week | below the chart, once reached | below the week |
| Month | below the calendar, once reached | below the month |
| Year, several days, no period | – | only with all goals |

An activity that hit a goal has a star in the lists, and its page says which goal it was. Steps never give a star, as they
belong to a day and not to an activity.

With a paired Mac both show the same: the iPhone takes the numbers of the activities from the Mac, so a new activity counts
once it was synced. Without one, or as long as the Mac hasn't counted yet, the iPhone counts its own activities. Steps always
come from the iPhone; the Mac shows the state of the last sync if it gets your [daily values](sync.md#daily-values).

The page [Daily values](main-window.md#goals-below-the-values) of the Mac shows the goals for a day, week or month below
that period, too, also on the way.

Goals are synced in both directions with every exchange, and a change on the iPhone right away if the Mac is within reach:
the last change wins, and a goal deleted on one device is deleted on the other, even if it was changed there afterwards. A
goal without a name of its own is named after what it asks for, in the language of the app that shows it. One you named keeps
its name; the iPhone has no field for it. Goals are archived here; the iPhone lists them with **Show archived** and can
restore them. A goal of a kind only a newer version on the iPhone knows is kept, but not shown here until RunningMate is
updated.

## Stars
An activity that hit a goal shows a star, on its card on the start page and in the list, with the number of goals
when it hit several. Hover it to see which goals it hit. The details panel names each of them.

- For a goal in one activity, every activity that reaches it gets a star.
- For a total, the activity that took the total past the target in its period gets the star.

Progress and stars are worked out from the activities each time, so importing, editing or deleting an activity updates
them right away.
