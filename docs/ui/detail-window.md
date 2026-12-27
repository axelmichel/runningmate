# Activity

Everything about one activity, on eight pages. Click an activity to open it in the main window, over the page you were
on: a card, photo or record on the [start page](dashboard.md), the title in the [list](main-window.md), or an activity
in the gallery, on the goals or training pages, in a comparison or in a segment's ranking. Double-click it to open it in
a window of its own instead, so you can keep several side by side; there is one window for each activity, and it closes
with the main window.

It opens on **Overview**. An activity you haven't reviewed yet (no edit, comment, photo or video) opens on **Edit**
instead, so you can give it a title and a comment right away. The page you pick stays selected when you move to another
activity.

The header shows the title, date and type, and the place the activity started (see
[place names](settings.md#general)), and these buttons:

- **Back** returns to the page you came from, as you left it. Choosing a page in the sidebar closes the activity, too. A
  window of its own has no such button.
- **⋯** has the same entries as the menu [in the list](main-window.md): **Re-import from TCX**, **Upload to Garmin
  Connect** and **Delete…**.
- **Previous activity** and **Next activity** move through the activities in the order of the page you opened it from
  (only where that page has an order, and not in a window of its own).

If a page has changes you haven't saved (the **Edit** page, split corrections or fixes on **Fix**) and you leave
it, move to another activity or close the window, the app asks **Save your changes?**: **Save** saves them and goes on,
**Discard** drops them, **Cancel** stays.

![Activity: Overview](../images/screens/detail_01.png)
## Overview
The cards stand in the order of the iPhone app. In a narrow window there are two columns instead of three.

- **Distance** and **Duration**, and below them pace (speed for rides), average heart rate and elevation gain.
- The [goals](goals.md) the activity reached, and the [training](training.md) session it did, with what was planned
  beside what you ran.
- The **Shoes** or the **Bike**; click it to choose another on the **Edit** page.
- The route on a map, with the [segments](segments.md) it passes numbered as in the list below it. **Open map** leads to
  the **Map** page. Hover the map to get a button that saves the route as an image.
- **Segments**: each pass with its distance, grade and time, and its place among all tries, e.g. "2 of 7".
- **Photos and note**: the photos and videos (see [below](#photos-and-videos)) and your comment.
- **Summary**, a short text comparing the activity with similar and recent ones, written by a local AI model. It only
  shows when AI summaries are turned on in the settings under **AI summary**. Click **Write summary** (or **Rewrite**)
  to have it written; this takes a moment. The note below it names the model.
- **Heart rate** in small, with its highest value.
- **Further values**, where known: the [grade-adjusted pace](../metrics/pace.md) (GAP, not for rides), calories,
  average power, steps and cadence (not for rides), pauses, average speed (average pace for rides), and the fastest and
  slowest pace.
- **Weather** and **Best segments**, as in the [details panel](main-window.md#details-panel).
- **Synced with**: where the activity came from (**Source**), such as the iPhone, Garmin Connect or a file, and when it
  was received or imported; and whether it is in Garmin Connect, with the time you uploaded it and a button that opens
  it there. The time is left out where it isn't known: for activities added or uploaded before RunningMate noted it,
  and for those Garmin Connect already had.

Which cards show can be set per sport in the settings under [Activity panel](settings.md#activity-panel).

### Photos and videos
Click **Add** on the overview, or use the buttons on the **Edit** page:

- **From this activity…** (macOS) opens **Photos from this activity**: the photos and videos in your Photos library taken
  during the activity (from 10 minutes before the start to 10 minutes after the end). Tick the ones you want, or use
  **Select all**, and click **Add**. Items already added are marked. The first time, the app asks for access to your
  Photos library (**Allow access…**); nothing in it is changed or uploaded. If access was denied, **Open System
  Settings** takes you to the place to allow it.
- **From Photos…** (macOS) opens the system photo picker, to pick any photo or video.
- **From files…** picks files from disk (PNG, JPG, HEIC, MP4, MOV, AVI). You can also drop files from Finder onto the
  card.

Photos from the Photos library are always copied. For files from disk the app asks whether to **Copy into RunningMate**
(the file is safe in the app's media folder) or **Link to originals** (saves space, but breaks if the original is moved
or deleted). Tick **Remember my choice** to stop being asked; you can change it in the settings under **General**
(**Adding photos and videos from files**). Linked files show a small link symbol; a file that can no longer be found
shows **File missing**. Copied photos are scaled down to the [photo size](settings.md#photo-size) set under
**Storage** in the settings; linked files are never changed.

Click a photo or video to see it in full. Move with the arrows on screen or the arrow keys, or click a thumbnail in the
strip below. **Slideshow** shows each photo for a few seconds and plays videos to their end; the space bar starts and
stops it. To remove a file, hover over it and click **×**: a copied file is deleted from the media folder, for a linked
one only the link is removed.

![Activity: Analysis](../images/screens/detail_06.png)
## Analysis
**Curves** shows **Elevation**, **Heart rate**, **Pace and GAP** (**Speed** for rides), **Cadence** (for runs) and
**Power** below each other, all over the same distance; without a distance, such as on a treadmill, over the time. Drag
the line, click anywhere on the curves or use the arrow keys: at the top it tells the kilometre and the time, and beside
each curve the value there. Beside its name each curve has its lowest and highest value. Only what was recorded shows.

- The heart rate is coloured by your [heart-rate zones](../metrics/heart-rate-zones.md).
- For runs and walks the [grade-adjusted pace](../metrics/pace.md#grade-adjusted-pace-gap) (GAP) lies over the pace, so
  you see where climbs and descents made you slower or faster; faster is at the top. For rides the pace stands beside the
  speed.

See [Pace](../metrics/pace.md) and [Activity data](../metrics/activity-data.md) for how the values are worked out.

**Heart rate zones** shows, for each zone with its heart-rate range, the time you spent in it and its share. You set the
zones in the [user settings](user-settings.md); without them this card asks you to.

**Training effect** shows the **aerobic** and the **anaerobic** training effect of the activity, each from 0.0 to 5.0
on a scale of five steps with its meaning (from "No effect" to "Overreaching"), the **recovery time** and the **peak
EPOC** in ml/kg. Below, it lists the maximum and resting heart rate and the VO2max it was rated with and where they come
from, e.g. "estimated as 220 − age" when your profile has no maximum heart rate. Activities without heart rate have no
training effect. See [Trainings Effect](../metrics/trainings-effect.md) for how it is calculated. The **effect score**
under it rates the activity from 1 to 12 on twelve rising bars, compared with your training of the same sport in the
last 90 days, with its meaning (from "Recovery" to "Anaerobic") and the suggested rest. See
[the effect score](../metrics/trainings-effect.md#the-effect-score-112).

**Fitness trend** shows fitness and fatigue over the 90 days up to the activity, the form as bars below them, and what
the form on that day means. Hover over it to read a day. See [Fitness](../metrics/fitness.md).

**Heart-rate trend** plots the average heart rate of each activity of the same type over the 90 days up to this one, with
a trend line, and dashed lines at the upper bounds of zones 1, 3 and 5 (**Min**, **Ideal**, **Max**).

![Activity: Map](../images/screens/detail_02.png)
## Map
The map shows the track of the activity, with a light or dark map following the app's appearance. A dot marks the
start and another the finish.

The buttons above the map:

- **Track**, **Pace** and **Heart rate** colour the track: in one colour, or from slow to fast or low to high heart
  rate, with a scale beside the buttons. Pace and heart rate are only available when they were recorded.
- **Km markers** (**5 km markers** for rides) shows or hides numbered markers at each kilometre.
- **Splits** shows or hides a list of the splits beside the map, with time and speed; click one to put a position dot
  where it ends (the map moves there if needed, and the charts mark it).
- **Charts** shows elevation, heart rate, speed and, for runs with cadence data, steps per minute over the distance below
  the map (hidden at first). For runs and walks the speed chart has the grade-adjusted speed as a second, dashed
  line. Moving the mouse over them moves the position dot along the track.

The app remembers which of these you turned on.

![Activity: Kilometers](../images/screens/detail_05.png)
## Kilometers
This page lists the splits of the activity: one per kilometre, or per 5 kilometres for rides. For each split you'll see
the distance, time, pace, **GAP** (the [grade-adjusted pace](../metrics/pace.md#gap-of-a-split), not for rides),
speed, heart rate, power, cadence (not for rides) and elevation gain, where recorded.

Click **Correct heart rate and steps** (only **Correct heart rate** for rides) to type in the average heart rate or steps
per minute a split should have. On **Save and recompute**, the recorded values of that split are shifted so its average
matches, and the activity is recomputed: the charts, zones, training effect and the other splits follow. The change is
written into the stored activity file, so it also holds when the activity is processed again. **Reset to original** on
the **Fix** page undoes it.

## Segments
![Activity: Segments](../images/screens/detail_07.png)

Lists the [segments](segments.md) this activity passes, each with its distance, grade and climb, the time, pace (speed
for rides) and its place among all tries, e.g. "2 of 7". A gold, silver or bronze trophy marks the three fastest places.
Click a segment to highlight it on the map, or click **Open segment** to see its full ranking, where this activity's
passes are marked.

Arrows along the track show the direction you went, and the numbered markers the kilometres (5 km for rides), so you can
tell whether a stretch went up or down. Click **New segment** to mark one: click on the track where it starts, then where
it ends. Where the track passes the same spot more than once, the start is the first pass and the end the next pass after
the start. Use the slider to fine-tune both ends, check distance, average grade, elevation gain and the elevation
profile, give it a title and click **Save segment**. A segment must be at least 100 m long. **Stop marking** or
**Cancel** leaves without saving. The app then looks for passes over the new segment in all your activities of the same
sport, in the background.

## Share
Builds an image of the activity for social media. Pick a size: presets for an Instagram post (1:1) or portrait (4:5),
a story (9:16), an X post (16:9) and a Facebook post, or any size of your own. Then pick a background: a gradient, a
single colour, one of the activity's photos (or any image file), a light or dark map, or transparent. Photos and the
map can be darkened so the text stays readable. Choose which facts to show (title, date, distance, duration, pace or
speed, elevation, heart rate, calories) and the colours and sizes of the route and the text.

Each fact is its own element: the route, the title, the date and every figure can be placed anywhere. Click an
element to select it, Shift-click to add more; drag to move the selection, or nudge it with the arrow keys (Shift for
bigger steps). On a map, the map moves with the route, so it stays on its streets. The bar above the preview lines up
the selection: one element (or group) on the image's left edge, centre or right edge, top, middle or bottom; several
on each other. **Equal space** spreads three or more evenly between the outer two, or one or two evenly across the
image. **Group** keeps elements together: clicking one selects the whole group, and it moves, lines up and spreads as
one. Turn on **Grid** to see a grid over the preview (not in the image): dragged elements put their nearest edge or
centre on its lines; hold Option (⌥) while dragging to place them freely. **Reset positions** puts everything back.

**Save image…** writes a PNG; **Share…** opens the macOS share menu (Messages, Mail, AirDrop, Photos and any
app that offers itself there). To post on Instagram, save the image and upload it from your phone or the website.
The editor remembers your last settings for the next activity.

## Edit
![Activity: Edit](../images/screens/detail_08.png)

Change the **Title**, the **Comment**, the **Type** (e.g. **Trail**, **Interval** or **Long Run** for runs, **Hiking** for walks, **Gravel Biking** for
rides), the **Start** time, the **Duration (h:mm:ss)**, the **Distance (km)** and the **Elevation (m)**, and click
**Save**. The app then goes back to **Overview**. Changing distance, duration or elevation here doesn't change the
recorded track, so the splits, charts and segment times stay as they were; to correct the track itself, use
**Fix**.

Fields you haven't touched follow the activity: if you choose **Re-import from TCX** or save it in another window
meanwhile, they show the new values, and saving keeps those. What you typed stays until you save or discard it.

Beside the form, pick the **Shoes** (or **Bike** for rides) you used, or **None**. This applies right away and moves
the distance from one item to the other. Retired items are only listed while they are assigned to this activity.

Below the form you can add and remove photos and videos, as on the [overview](#photos-and-videos); these changes
apply right away.

To process an activity again from its file or to delete it, use **Re-import from TCX** or **Delete…** in the **⋯** menu
at the top.

## Fix
Corrects recording errors in the activity's track. Choose what to fix at the top: **Route**, **Heart rate** or
**Steps** (not for rides). Fixes collect in the **Fixes** list, where you can remove them again; **Recorded** and
**After the fixes** compare the distance (or the average heart rate or steps) before and after. **Save and recompute**
writes the fixes into the stored activity file and recomputes the activity: distance, splits, charts, zones, training
effect, segments and goals follow. The original file is kept, so **Reset to original** drops all fixes of route,
heart rate and steps (and split corrections) and recomputes the activity from the file as it was imported.

### Route
![Activity: fixing the route](../images/screens/detail_09.png)

The map shows the track; **Problems found** lists **GPS spike** (positions far off the route, faster than the sport
allows) and **GPS dropout** (stretches without a position, or a long jump in time and place), marked red on the map.

- Drag the track to move it: the stretch around the point you grab (about 250 m either side) follows.
- Click a problem, or **Pick a stretch on the map** and click where the stretch starts and where it ends. Then click the
  map to draw the route of that stretch; drag the points to move them, **Undo point** takes the last one back. The
  stretch's time span and the new length are shown. **Use route** adds it to the fixes, **Cancel** drops it.

With **Follow paths** turned on, the drawn route follows OpenStreetMap paths between your points instead of straight
lines. This sends the points you place to routing.openstreetmap.de; turn it off to keep everything on your computer. If
no path can be found, straight lines are used.

An activity recorded without GPS (**No GPS**) starts with drawing the whole route.

### Heart rate and steps
![Activity: heart rate after estimating a missing start from the pace](../images/screens/detail_10.png)

A chart shows the recorded values (heart rate in bpm, or steps per minute) over the distance, with your changes on top.
**Problems found** lists stretches that look wrong:

- **No values recorded**: nothing at the start or the end, for example a chest strap that only connected after the
  first kilometre.
- **Dropout**: values missing for 10 s or more in between (for steps only while you were moving, since steps stop when
  you stand still).
- **Implausible values**: values far off the level both before and after them, by more than 20 bpm or 25 steps per
  minute compared with the median of the 30 s on either side. A change of level, such as a climb, a walk break or
  slowing down, isn't one; fewer steps while you also got slower aren't either. In the first minute only values that are
  too high count, since starting low and warming up is normal, but a foot pod or strap reading far too high at the start
  is caught.
- **Implausible start**: a heart-rate strap reading high from the first seconds, then dropping suddenly and staying
  lower.

Click a problem or drag over the chart to select a stretch, also where nothing was recorded; you can fine-tune it in the
**From (km)** and **To (km)** fields, and its average is shown. Then:

- **Estimate from the pace** works out the values from how fast you went, which suits a longer stretch, such as a strap
  that only connected after the first kilometre. How your heart rate (or step rate) follows your speed is learned from
  the rest of the activity: a straight line through the recorded values against your speed over the minute before each
  point, while moving. Over the stretch the heart rate climbs towards that level with a delay of about 45 s, as it does
  when you start running; at the very start of the activity it begins at a low value, between 55 % and 75 % of the
  level the recording settles at. Finally the estimate is bent so it meets the recorded values on both sides. It needs at
  least two minutes of recorded values elsewhere in the activity.
- **Interpolate** replaces the values with a straight line from the level before the stretch to the level after it,
  each the median of the 30 s beside the stretch, so a single stray value next to it doesn't set the level. A stretch
  at the start or end gets the level of its one side.
- **Set** sets them all to the value you type in,
- **Shift** moves them up or down by the value you type in.

To correct the average of whole splits instead, use **Correct heart rate and steps** on the [Kilometers](#kilometers) page.
