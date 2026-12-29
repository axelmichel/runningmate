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

If a page has changes you haven't saved (the **Edit** page, corrected kilometres or fixes on **Fix**) and you leave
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
zones in the [user settings](user-settings.md#heart-rate-zones); without a profile this card asks you to.

**Training effect** shows the **aerobic** and the **anaerobic** training effect of the activity, each from 0.0 to 5.0
on a scale of five steps with its meaning (from "No effect" to "Overreaching"), the **recovery time** and the **peak
EPOC** in ml/kg. Below, it lists the maximum and resting heart rate and the VO2max it was rated with and where they come
from, e.g. "from age and sex" when you haven't entered a maximum heart rate. Activities without heart rate have no
training effect. See [Trainings Effect](../metrics/trainings-effect.md) for how it is calculated. The **effect score**
under it rates the activity from 1 to 12 on twelve rising bars, compared with your training of the same sport in the
last 90 days, with its meaning (from "Recovery" to "Anaerobic") and the suggested rest. See
[the effect score](../metrics/trainings-effect.md#the-effect-score-112). A score you corrected on the [Edit](#edit) page is
marked as **Edited**.

**Fitness trend** shows fitness and fatigue over the 90 days up to the activity, the form as bars below them, and what
the form on that day means. Hover over it to read a day. See [Fitness](../metrics/fitness.md).

**Heart-rate trend** plots the average heart rate of each activity of the same type over the 90 days up to this one, with
a trend line, and dashed lines at the upper bounds of zones 1, 3 and 5 (**Min**, **Ideal**, **Max**).

![Activity: Map](../images/screens/detail_02.png)
## Map
The map shows the track of the activity, with a light or dark map following the app's appearance. A ring marks the
start and a filled dot the finish.

The buttons above the map:

- **Track**, **Pace** (**Speed** for rides), **Heart rate** and **Elevation** colour the track: in one colour, or from
  slow to fast, from low to high heart rate or from low to high ground, with a scale beside the buttons. The ends of the
  scale leave out the highest and lowest 5 % of the values, so single outliers don't count. Where a value is missing the
  track is grey. What wasn't recorded can't be chosen.
- **Marks** shows or hides numbered marks at each kilometre (every 5 km for rides).
- **Kilometers** shows or hides the list of kilometres beside the map, with time and pace (km/h for rides). Click one to
  see where it ends: the dot on the map and the line in the charts go there. Click it again to let go of it.
- **Charts** shows or hides the curves of the [Analysis](#analysis) page below the map. Move the mouse over them, or use
  the arrow keys, and the dot moves along the track.

The app remembers which of these you turned on and the colour you chose, also while an activity doesn't have the values
for it.

![Activity: Kilometers](../images/screens/detail_05.png)
## Kilometers
This page lists the kilometres of the activity, or every 5 km for rides. Each row has the time, the pace with a bar (the
longer the faster, and the fastest one in a colour of its own), **GAP** (the
[grade-adjusted pace](../metrics/pace.md#gap-of-a-split)), heart rate, power, steps per minute and elevation gain. For
rides there is the speed in km/h instead of the pace, and no GAP or steps. A dash stands for what wasn't recorded. A row
that isn't a full kilometre, such as the last one, tells how long it is; it never counts as the fastest. The last line
has the values of the whole activity.

Click **Correct heart rate and steps** (only **Correct heart rate** for rides) to type in the average heart rate or steps
per minute a kilometre should have. On **Save and recompute**, the recorded values of that kilometre are shifted so its
average matches, and the activity is recomputed: the charts, zones, training effect and the other kilometres follow. The
change is written into the stored activity file, so it also holds when the activity is processed again. **Reset to
original** on the **Fix** page undoes it.

## Segments
![Activity: Segments](../images/screens/detail_07.png)

Lists the [segments](segments.md) this activity passes, each with its distance, grade and climb, the time, pace (speed
for rides) and its place among all tries, e.g. "2 of 7". A gold, silver or bronze trophy marks the three fastest places.
The numbers are the same as on the map. Click a segment in the list or on the map to select it; the first one is
selected at the start. Then:

- **Open** shows its full ranking, where this activity's passes are marked.
- **Compare** puts this activity beside the fastest passes on the [Compare](compare.md) page. It needs a second pass, and
  a window of its own doesn't have it.

Arrows along the track show the direction you went, and the smaller numbers the kilometres (5 km for rides), so you can
tell whether a stretch went up or down.

Click **Mark new segment** to mark one: click on the track where it starts, then where it ends. A third click starts
over. Where the track passes the same spot more than once, the start is the first pass and the end the next pass at least
100 m after the start. Use the slider to fine-tune both ends, check length, average grade, elevation gain and the
elevation profile, give it a name and click **Save**. A segment must be at least 100 m long; below that **Save** is off
and the page says why. **Cancel** leaves without saving. The app then looks for passes over the new segment in all your
activities of the same sport, in the background.

## Share
![Activity: Share](../images/screens/detail_11.png)

Builds an image of the activity for social media. The preview in the middle is the image itself; it looks the same
whether the app is light or dark. The settings of the image stand on the left, those of what is selected on it on the
right; in a narrow window both are on the right.

- **Size**: a post (1:1), a portrait (4:5), a story (9:16), an X post (16:9), a Facebook post or a **Custom size**.
- **Background**: a gradient, a single colour, one of the activity's photos (or any image file), a light or dark map, or
  transparent. Photos and maps can be darkened (**Darken**) so the text stays readable.
- **Details**: the route, and which facts to show (title, date, distance, duration, pace or average speed, elevation,
  heart rate, calories).

Each fact is its own element: the route, the title, the date and every figure can be placed anywhere. Click an
element to select it, Shift-click to add more; drag to move the selection, or nudge it with the arrow keys (Shift for
bigger steps). On a map, the map moves with the route, so it stays on its streets. For the route you set its colour, size
and line width, for the texts the colour and size of all of them. With nothing selected you see both.

The buttons under **Align** line up the selection: one element (or group) on the image's left edge, centre or right edge,
top, middle or bottom; several on each other. The two wider ones below spread three or more evenly between the outer two,
or one or two evenly across the image. **Group** keeps elements together: clicking one selects the whole group, and it
moves, lines up and spreads as one; **Ungroup** takes it apart. **Show the grid and snap to it** lays a grid over the
preview (not in the image): dragged elements put their nearest edge or centre on its lines; hold Option (⌥) while
dragging to place them freely. **Reset positions** puts everything back.

**Save image…** writes a PNG; **Share…** opens the macOS share menu (Messages, Mail, AirDrop, Photos and any
app that offers itself there). To post on Instagram, save the image and upload it from your phone or the website.
The editor remembers your last settings for the next activity.

## Edit
![Activity: Edit](../images/screens/detail_08.png)

Change the **Title**, the **Comment**, the **Type** (e.g. **Trail**, **Interval** or **Long Run** for runs, **Hiking**
for walks, **Gravel Biking** for rides), the **Start** time, the **Duration**, the **Distance**, the **Elevation**
and the **Effect score**, and click **Save**. The app then goes back to **Overview**; **Cancel** goes there without
saving. Changing distance, duration or elevation here doesn't change the recorded track, so the kilometres, charts and
segment times stay as they were; to correct the track itself, use **Fix**. An **Effect score** you choose takes the place of the calculated one;
**Calculated** brings that back.

Fields you haven't touched follow the activity: if you choose **Re-import from TCX** or save it in another window
meanwhile, they show the new values, and saving keeps those. What you typed stays until you save or discard it.

Beside the form, pick the **Shoes** (or **Bike** for rides) you used, or **None**. This applies right away and moves
the distance from one item to the other. Retired items are only listed while they are assigned to this activity.

Below the form you can add and remove photos and videos, as on the [overview](#photos-and-videos); these changes
apply right away.

The same actions as in the **⋯** menu at the top stand beside the form, too: **Re-import from TCX** processes the
activity again from its file, **Upload to Garmin Connect** sends it there, and **Delete…** deletes it after asking.

## Fix
Corrects recording errors in the activity's track. Choose what to fix at the top: **Route**, **Heart rate** or
**Steps** (not for rides). Fixes collect in the **Fixes** list, where you can remove them again; **Recorded** and
**After the fixes** compare the distance (or the average heart rate or steps) before and after. **Save and recompute**
writes the fixes into the stored activity file and recomputes the activity: distance, kilometres, charts, zones, training
effect, segments and goals follow. The original file is kept, so **Reset to original** drops all fixes of route,
heart rate and steps (and corrected kilometres) and recomputes the activity from the file as it was imported.

### Route
![Activity: fixing the route](../images/screens/detail_09.png)

The map shows the track; **Problems found** beside it lists **GPS spike** (positions far off the route, faster than the
sport allows) and **GPS dropout** (stretches without a position, or a long jump in time and place), marked red on the
map.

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

A chart shows the recorded values (heart rate in bpm, or steps per minute) over the distance in red. Where you fixed
something it shows the new values in blue and what was recorded as a dotted line.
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
**From** and **To** fields, and its average is shown. Then choose how to fix it and click **Apply**:

- **Estimate from the pace** works out the values from how fast you went, which suits a longer stretch, such as a strap
  that only connected after the first kilometre. How your heart rate (or step rate) follows your speed is learned from
  the rest of the activity: a straight line through the recorded values against your speed over the minute before each
  point, while moving. Over the stretch the heart rate climbs towards that level with a delay of about 45 s, as it does
  when you start running; at the very start of the activity it begins at a low value, between 55 % and 75 % of the
  level the recording settles at. Finally the estimate is bent so it meets the recorded values on both sides. It needs at
  least two minutes of recorded values elsewhere in the activity; without them **Apply** is off and the page says why.
- **Interpolate** replaces the values with a straight line from the level before the stretch to the level after it,
  each the median of the 30 s beside the stretch, so a single stray value next to it doesn't set the level. A stretch
  at the start or end gets the level of its one side.
- **Set a fixed value** sets them all to the value you type in.
- **Shift** moves them up or down by the value you type in.

To correct the average of whole kilometres instead, use **Correct heart rate and steps** on the
[Kilometers](#kilometers) page.