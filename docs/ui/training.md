# Training

A training plan gets you to a target over a number of weeks: a race (5 km, 10 km, half marathon, marathon or any other
distance, with an optional target time), getting in shape, or more fitness. The plan is built from fixed rules modelled
on common running plans (Daniels, Pfitzinger, Higdon), starting from your runs of the last 6 months. Plans are for
running only: rides and walks don't count.

## Making a plan
Open the **Training** page from the sidebar or with ⇧⌘T and click **New training plan**. A dialog takes you through three
steps, the same as on the iPhone; **Back** keeps what you entered.

1. **Training for**: **Race**, **Get in shape** (mostly easy runs and one faster run a week) or **More fitness**
   (intervals and tempo runs). For a race, pick the **Distance**: 5 km, 10 km, **Half marathon**, **Marathon** or
   **Other distance** (1 to 100 km). The **Target time** is optional; without it the race pace comes from your runs.
2. **Start** (the next Monday unless you change it), **Weeks** (1 to 52), **Training days**, and **Long run on**, one of
   your training days. A race is on that day of the last week.
3. The preview: what may make the plan less good, **Your last 6 months** as what it starts from (km a week, runs a
   week, longest run, VO2max), and the plan week by week with its phase, a bar per session and its km. **Also create as
   a goal** makes a matching goal on the [Goals](goals.md) page: for a race, the race distance in one run by the race day
   (within the target time, if you gave one); otherwise the plan's average weekly km every week until the plan ends.

Click **Create plan** to save it. It is named after its target, for example "10 km in 0:45:00"; **Rename** gives it
another name.

### Warnings
![A new plan with warnings](../images/screens/training_02.png)

Warnings stand above the preview, with a button that leads to where you can change it. None of them keeps you from
creating the plan. The same inputs give the same warnings as on the iPhone.

| Warning | When |
|---|---|
| **Short plan** | It has fewer weeks than usual for the distance: 4 for up to 6 km, 6 for up to 12 km, 8 for up to 25 km, 12 beyond. |
| **Little running** | You run less than half of what the distance usually builds on (10, 15, 20 or 30 km a week). The plan starts gently, or builds on what you ran before the last weeks if that was more. |
| **No paces yet** | There are too few runs to work out paces, so the sessions only have distances. A target time gives them paces. |
| **Ambitious target time** | It needs a VO2max more than 5 above your current one. The training starts from where you are. |

## How plans are built
The plan is worked out from your runs by fixed rules, so the preview is the plan you get. No AI is
involved.

### Where it starts
- **Volume**: the km you ran per week over the last 8 weeks, or 80 % of your weekly km over the last 26 weeks when that
  is more, and at least 10 km.
- **Longest run**: the longest run of the last 8 weeks (of the last 26 when there was none), and at least 5 km.
- **VO2max**: the [VDOT](../metrics/fitness.md#vdot-for-training-plans-only) of your runs, which can differ from the VO2max on the
  Fitness page: the higher of the estimate from your whole runs and the one from your fastest stretch of 3 km or more
  (a best effort) in the last 26 weeks. Without either, the VO2max from your [details](user-settings.md#details) is used.
  With a target time, training paces come from the lower of your current VO2max and the one the target time needs.

### Phases
- A race plan ends with a *Taper*: one week for races up to 12 km, two for longer ones. The weeks before it are split
  into *Base* (about 40 %), *Build* (about 40 %) and *Peak* (about 20 %).
- Get in shape and More fitness plans have three building weeks and an *Easier week*, again and again.

### Weekly volume
- The km grow by at most 10 % a week, up to a peak: 1.5 times the starting volume (1.3 times for Get in shape), and
  never more than 35 km a week for races up to 6 km, 45 km up to 12 km, 55 km up to 25 km and 70 km beyond.
- Every fourth week is easier, at 75 % of the week before. Building goes on from where it left off afterwards.
- The taper cuts the km: one taper week to 60 %; two taper weeks to 75 % and then 55 %.

### Sessions
- **Long run**, at easy pace on the long-run day: about 30 % of the week's km (35 % for a half marathon, 42 % for a
  marathon, 5 points more with three training days or fewer). It grows by at most 2 km a week over your longest run so
  far and stops at 14 km for races up to 6 km, 17 km up to 12 km, 21 km up to 25 km, 32 km beyond, 16 km for Get in
  shape and 18 km for More fitness. It is always the longest session of the week.
- **Hard sessions** (**Tempo run** or **Intervals**): none with one training day, one with two or three days, two with
  four or more. Base and taper weeks and all Get in shape weeks have at most one, easier weeks none. They go on the
  days farthest from the long run, never the day before or after it or another hard session. Each has a warm-up and
  cool-down of a quarter of the week's km (2 to 3.5 km), and its work stays within 20 % of the week's km and shorter
  than the long run; repetitions are cut to fit.
- **Easy runs** share the rest of the week's km, at least 3 km each; when there isn't enough for all training days,
  some days stay free. The run on the day after the long run is a **Recovery run**, 80 % as long and a little slower.
- **Race week**: up to three short recovery runs (3 to 6 km) before the race, not on the day before, then the
  **Race** on the long-run day. Nothing after it.

Hard sessions get longer through each phase:

| Plan and week          | First hard session                     | Second hard session                          |
|------------------------|----------------------------------------|----------------------------------------------|
| Get in shape           | 3 to 5 × 4 min at threshold pace       | –                                            |
| More fitness           | 5 to 8 × 800 m at interval pace        | 2 to 3 × 10 min at threshold pace            |
| Race, base             | 2 to 3 × 8 to 10 min at threshold pace | –                                            |
| Race, build            | 3 to 4 × 10 min at threshold pace      | 5 to 6 × 1 km at interval pace¹              |
| Race, peak             | 4 to 5 × 1600 m at race pace¹          | 20 min at threshold pace                     |
| Race, taper            | 4 × 1 km at race pace¹                 | –                                            |

¹ For races over 12 km: build 2 to 3 × 3 km at marathon pace, peak 2 to 3 × 4 km at race pace, taper 3 × 2 km at race
pace. The rest between repetitions is 2 minutes, 3 for 1 km, 1600 m and 2 km repetitions.

### Paces
Paces come from your VO2max after Jack Daniels' tables, each a range in min/km:

- **Easy**: 62 to 70 % of VO2max, for easy and long runs. Recovery runs go from 10 s/km faster to 20 s/km slower than
  the slow end of easy pace.
- **Marathon pace**: your predicted marathon pace, ±5 s/km.
- **Threshold**: 86 to 89 % of VO2max, for tempo runs.
- **Interval**: 96 to 99 % of VO2max.
- **Race pace**: the target time divided by the distance, or else the time predicted from your VO2max, ±3 s/km.

Without a VO2max and without a target time, sessions only have distances.

## Following the plan
![Training plan](../images/screens/training_01.png)

Your plans stand in a row at the top, each with where it is: **Active** with its week, **Planned** with its start or
**Ended** with its last day. The active one comes first and is shown at once; click another to see it. **Show archived**
includes archived plans.

Below them the plan has its dates, the badge of its matching goal, its phases as a coloured strip with a mark at the
current week, how many sessions went **as planned**, **differently** or were **missed**, the distance done of the one
planned, and your paces. A plan that hasn't started shows its sessions, weeks and km instead.

Beside it, or below in a narrow window, are the plan's weeks as rows of seven days, with the phase and the km done and
planned per week. Each session says what it is and how far, and once done or past a sign tells how it went, the same sign as
on the iPhone. The button that shows when you hover a session opens its run. Hover a day and click **+** to add a session.

### A session
![A session with its run](../images/screens/training_03.png)

Click a session to open it. Once a run did it, what was planned stands beside what was run, with why it differed. Below you
pick the **Run** (see [Matching runs to sessions](#matching-runs-to-sessions)) and change its **Kind**, **Date**,
**Distance** and pace (**Pace from**, **Pace to**), for tempo runs and intervals also the **Structure**: the
**Repetitions**, **By time** or **By distance**, and the **Rest**. You can add a **Note**, too. **Save** stores it all.
**Skip** marks it as skipped (**Not skipped** undoes it), and **Delete session** removes it from the plan.

### Changing the plan
**Adapt plan** rebuilds the sessions from today on from your recent runs. It goes on with 1.1 times your weekly km of
the last 3 weeks (at least 10 km), never with more than the plan had for this week, and from your current longest run
and VO2max. Sessions before today stay, and so do sessions you changed, skipped, linked to a run or set to have no
run. It isn't available once a plan is over.

Below the plan's card you can also **Rename**, **Archive** (**Restore**) or delete a plan. Deleting removes the plan
and its sessions; your runs and a matching goal stay.

The [start page](dashboard.md#training) shows the sessions of this week, or those of the week or day you look at; **Show
plan** opens the Training page. In its calendar, days with a session ahead have a dashed ring, and a sign tells how a session
went once it is done or past.

## Matching runs to sessions
Every run is matched to a session automatically: a run on the session's day first, otherwise one on the day before or
after that no other session took; between two runs, the one closer to the planned distance. In the session,
under **Run**, you can link another run from the three days either side by hand, choose **No run for this session**,
or go back with **Match automatically**. A run that already did another session says so. If you change the date or distance,
the runs to choose from follow. An activity that did a session shows how it went, as a sign on the
start page and in the list. The details panel sets what was planned beside what was run and says why they differ.

Each session gets a verdict:

- **Done as planned**: at least 80 % of the planned distance, and not harder or easier than planned. A race counts as
  done from 97 % of its distance, as GPS measures a little short.
- **Harder than planned**: an easy, recovery or long run more than 10 s/km faster than easy pace, an easy or recovery
  run more than 30 % longer than planned, or an average heart rate above zone 2 of your
  [heart-rate zones](../metrics/heart-rate-zones.md).
- **Easier than planned**: the fastest kilometres of a tempo or interval run (as many as its work) more than 15 s/km
  slower than the slow end of its pace.
- **Partly done**: less than 80 % of the planned distance.
- **Missed**: a past session without a run that wasn't skipped.
- **Skipped**: a session you skipped.

The pace of a run is its moving pace, without pauses. Matching is worked out from your runs each time, so importing,
editing or deleting a run updates it right away.

## On the iPhone
RunningMate on the [iPhone](sync.md#iphone) shows your plans under **More > Training** and matches and rates your runs by
the same rules, with a Mac or without. Of a plan that hasn't started you see the first week, of one that ended only the
result.

A new plan takes the same three steps, and the same runs and inputs give the same plan as on the Mac. What may make it
less good stands above the preview, with a button to where you can change it; you can create the plan anyway. The VO2max
measured by Apple Health takes the place of the one in the profile of the Mac. The plan is named after its target.

Tap a session, in the plan, on its day or with its run, to change it: its kind, date, distance, pace, repetitions and a
note. There you also skip or delete it. Around its day you can pick another run for it, or none. **Add session** below a
week plans one more. A changed session stays as it is when the plan is adapted, and so does one you skipped or picked a
run for.

Below the weeks you adapt, rename, archive or delete the plan. **Adapt plan** plans the sessions from today on again from
your recent runs, by the same rules as on the Mac. The runs and goals stay when a plan is deleted.

In the calendars of the activities a dashed ring marks a day with a session ahead; you can tap it, also in the future.
Afterwards each verdict has its own sign: on the day of the run, or on the planned day for a missed or skipped session.
The page of a run compares it with its session, and says why it differed.

Plans and sessions are synced in both directions; if you changed the same one on both, the later change counts. A run
counts on each device once it is there, so both show the same after a sync.

## AI coach
With AI turned on in the settings (a local Ollama model), the Training page has a card **This week explained**: **Explain**
has the model explain the current week of the plan, or its first or last one if it hasn't started or is over. In a session
that a run did, **Comment** has it comment on how the run went. **Rewrite** writes a note again. Notes are kept and marked with the model that wrote
them. The plan doesn't need it: without a model these notes are just not shown.
