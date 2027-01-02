# Segments

A segment is a stretch of road or trail you want to compare yourself on, for example a hill you run up every week.
You mark segments on the map of an activity and the app finds every time you passed over them: in all activities
already imported and in every activity imported later, for the same sport.

## Creating a segment
Open an activity, go to its [**Segments** page](detail-window.md#segments) and click
**Mark new segment**. Click on the track where the segment starts, then where it ends; arrows along the track show the
direction you went. Where the track passes the same spot more than once, the start is the first pass and the end the
next pass after the start. Use the slider to fine-tune both ends, check length, average grade, elevation gain and the
elevation profile, give the segment a name and click **Save**. A segment must be at least 100 m long.

The app then looks for passes over the new segment in all your activities of the same sport, in the background.

## How a pass is found
An activity counts as a try when its track

- comes within about 35 m of the segment's start and, later, of its end,
- covers between 80 % and 125 % of the segment's length in between, and
- stays within about 50 m of the segment all the way.

Passing in the opposite direction, taking a parallel road or a shortcut doesn't count. If you pass a segment several times
in one activity (laps), every pass is a try of its own. Passes across a clock running backwards and impossible paces
(faster than the per-point limit of the sport) are left out, as for the best segments.

The time of a pass is measured between the points closest to the segment's start and end. Recording pauses on the
segment count towards the time.

Passes are looked for again whenever an activity is imported, re-imported or its route is fixed on the
[Fix](detail-window.md#fix) page.

## The Routes page
![Routes page](../images/screens/segments_01.png)

Open **Routes** from the sidebar or with ⇧⌘G. The segments are a list by sport, each with its shape (a ring marks the
start), length, average grade and number of tries, your best time and the latest one, with a trophy if that is among the three
fastest. Click one to see it beside the list. Search by title with **Search segments** at the top, and show only one sport
with the buttons above the list.

## A segment
Beside the list the segment has its map, its **Length**, **Grade** and **Climb**, and since when you have tried it how often
(with the number of activities, if you passed more than once in one). Hover that line to see when the segment was created.

- **Ranking**: every pass, fastest first, with date, activity, heart rate, time and pace (speed for rides), 20 per page,
  and your best time this year.
- **Elevation profile** with the grade, the lowest and highest point and the steepest grade, measured over 100 m so GPS
  noise doesn't make spikes.
- **Progress**: every pass by date with its time, the three fastest in gold, silver and bronze, the latest outlined, and
  the best time as a dashed line. Hover over a point to see its place.

Click a row of the ranking or a point of the chart to open that activity.

When you open a segment from an activity's **Segments** page, it opens as a window with the pages **Overview** and
**Progress**. That activity's passes are marked in the ranking there, which opens on the page of its first pass.

**Compare** opens the [Compare page](compare.md) with the activities of the fastest passes (one per activity, ten at
most), limited to the segment's stretch of each.

**Rename** gives the segment another title. The bin (**Delete segment**) removes the segment and its ranking once you confirm
it; the activities stay as they are.

## Trophies
An activity that is among the three fastest passes on a segment shows a trophy with the number of such segments, on its
card on the start page, in the list and in the details panel (e.g. "2 × Top 3"). On the activity's **Segments** page and in the rankings,
a gold, silver or bronze trophy marks the place. Ranks are always current: when a faster pass is imported, or an
activity is deleted, the places move.

## On the iPhone
RunningMate on the [iPhone](sync.md#iphone) shows your segments with the same times and places, under **More > Routes** and on the
screen of an activity. They only go from the Mac to the iPhone: you mark, rename and delete them here, and the iPhone has
that after the next sync. A new run shows its segments once the Mac has received and searched it, usually with the same sync.
