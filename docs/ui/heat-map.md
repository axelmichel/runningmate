# Heatmap

The heatmap draws the GPS track of every activity on one map. Each track is a thin, see-through line in the colour of
its sport (runs red, rides purple, walks orange, other sports in the app's accent colour), so roads and trails you use
often add up to a stronger line, and places you went to only once stay faint.

## The Heatmap page
![Heatmap](../images/screens/heatmap_01.png)

Open it from the sidebar or with ⇧⌘M. At first it shows all activities of all sports. Filter by sport at the top left.
At the top right, choose the period: **Since the start**, **This year** (the current calendar year) or **Custom period**,
which shows **From** and **To** below; either may stay empty, and **Any time** clears both. The dates are kept while you
switch to another period. The map zooms to the tracks of the selection and the number of activities shown is beside the
period. Activities without a GPS track, such as treadmill runs, are left out.

## How the tracks are kept
For the heatmap, each track is simplified once (points that lie within about 5 m of the line are dropped) and stored
with the activity. New activities get their track when they are imported. Activities imported before the heatmap
existed get it the first time they are shown, which can take a moment with many activities. After that, opening the
page or changing the filters only reads the stored tracks. Re-importing an activity or fixing its route
stores its track again. Deleting an activity removes its track as well.
