# Fitness and form

The Health page and the Effect tab of the detail view show how your training adds up over weeks: **fitness**,
**fatigue** and **form** from a training-load model, and your **cardio fitness** (VO2max).

## Fitness, fatigue and form
RunningMate uses a training-load model in the style of Banister's fitness-fatigue model, as TrainingPeaks and
intervals.icu show it (CTL, ATL and TSB):

- **Fitness** is a slow average of your training load, over about 42 days.
- **Fatigue** is a fast average, over about 7 days.
- **Form** is fitness minus fatigue. After hard weeks fatigue is above fitness and form is negative; after easy days
  it turns positive.

The Mac and the iPhone app calculate them in the same way.

### Load of an activity
The load of an activity is its **peak EPOC** in ml/kg, the one the [training effect](trainings-effect.md#epoc) shows, with the
same maximum and resting heart rate. It counts in full for every sport: how hard an activity was is in its heart rate, so a hard swim
has a much higher load than an easy hour of yoga.

The loads of all activities on the same day are added up to the day's load. A day goes from midnight to midnight in the time zone
of your Mac or iPhone. An activity recorded without heart rate has no load.

RunningMate remembers the load of each activity. It calculates it anew when the activity's track or the maximum or resting heart rate
for its day changes. After the first start with a new maximum heart rate the page can therefore take a moment.

### The curve
Fitness and fatigue start at 0 and the curve begins on the first day with a load. From then on, both move on **every** day,
with that day's load \(L\):

\( \text{fitness} = \text{fitness} + \frac{L - \text{fitness}}{42} \)

\( \text{fatigue} = \text{fatigue} + \frac{L - \text{fatigue}}{7} \)

\( \text{form} = \text{fitness} - \text{fatigue} \)

A day of rest has a load of 0, so fitness and fatigue both fall, fatigue faster. Form includes the day's own training.

The curve is always computed from your first activity on, also when the chart only shows a part of it, so a day has
the same values in every period you look at. It ends today at the latest.

Because both start at 0, fatigue is ahead of fitness at first. With steady training, form is very low for about the first two
months after your very first activity; after that it says what it should.

**Example:** fitness and fatigue both stand at 40. Today's activities have a load of 80:

- fitness: \( 40 + \frac{80 - 40}{42} \approx 41.0 \)
- fatigue: \( 40 + \frac{80 - 40}{7} \approx 45.7 \)
- form: \( 41.0 - 45.7 \approx -4.8 \) (with the values before rounding)

Tomorrow you rest, a load of 0:

- fitness: \( 41.0 - \frac{41.0}{42} \approx 40.0 \)
- fatigue: \( 45.7 - \frac{45.7}{7} \approx 39.2 \)
- form: \( 40.0 - 39.2 = 0.8 \)

### Mac and iPhone
With the same activities and heart rates both apps show the same curve. The iPhone also counts activities without a route, such as
yoga or a run on the treadmill. Those that aren't on your Mac are missing from its curve.

### On the Effect tab
The detail view shows fitness, fatigue and form for the 90 days up to the activity, as raw values, with a value for every day.

### On the Health page
Hardly anyone knows what a load in ml/kg means, so the Health page shows them as shares:

- **Fitness** is your fitness on the last day of the period as a share of the highest fitness you ever
  reached up to the end of the period, your personal best. Below it is the change over the period, from the first to
  the last day in it: \( \frac{\text{last} - \text{first}}{\text{first}} \times 100 \) %.
- **Form** is form as a share of fitness, \( \frac{\text{form}}{\text{fitness}} \times 100 \) %, rated in Joe Friel's
  zones as intervals.icu shows them:

| Form | Zone | Meaning |
|------|------|---------|
| below −30 % | High risk | Fatigue is far above your fitness; too much of this risks overtraining. |
| −30 to −10 % | Optimal | A productive training load: your fitness is building. |
| −10 to +5 % | Grey zone | Maintaining: not much building, not much recovering. |
| +5 to +20 % | Fresh | Rested and fit: a good time for a race or a test. |
| above +20 % | Transition | Very rested: without training your fitness starts to drop. |

A value on a boundary belongs to the zone above it (−10 % is the grey zone). In the example above, form is
\( \frac{-4.8}{41.0} \approx -11.6 \) % of fitness after the training: **Optimal**.

## Cardio fitness (VO2max)
VO2max is the most oxygen your body can use, in ml per kg of body weight per minute. RunningMate takes the first of these that
there is, as of the end of the period you look at; the [training effect](trainings-effect.md) does the same as of the day of the
activity:

1. **Measured**: the latest value of **Apple Health**, which comes from the iPhone with the
   [daily values](../ui/sync.md#daily-values), and the latest one of **Garmin**, which comes with the activities of
   [Garmin Connect](../ui/sync.md#garmin-connect). Each counts for 90 days. With both, their mean is taken; with one, that one.
2. **Estimated from heart rate**, see below.
3. The VO2max from your [user settings](../ui/user-settings.md), if you entered one.

The Fitness page and the training effect say which one it is. The iPhone app has the same rules, but knows neither the value of
Garmin nor the one in your user settings.

**Example:** Apple Health had 46 two days ago and Garmin 49 a month ago: **47.5**, "Apple Health & Garmin".

### Estimated from heart rate
How fast you run at which heart rate says how fit you are, also on easy runs. All runs of at least **3 km** in the last
**90 days** count, with their 1 km [splits](activity-data.md#splits):

- The first kilometre is left out, as the heart rate is still rising. So are splits without heart rate and a shorter last
  one.
- The oxygen a split takes follows from its average speed \(v\) in metres per minute, after the ACSM equation for running on
  the flat:

    \( VO_2 = 3.5 + 0.2\,v \)

- The intensity is the share of your heart-rate reserve, with the same maximum and resting heart rate as for the
  [training effect](trainings-effect.md#data-used):

    \( I = \frac{HR - HR_{rest}}{HR_{max} - HR_{rest}} \)

    Only splits with an intensity from **0.5 to 0.95** count.

- Each split gives \( VO_2max = VO_2 / I \). The median of its splits is the value of a run, and the **median of the runs** is
  the estimate. One run is enough, more make it steadier.

**Example:** Your maximum heart rate is 185, your resting one 52. A kilometre at 2.55 m/s (6:32 per km) and 138 bpm: \( v = 153 \)
m/min takes \( 3.5 + 30.6 = 34.1 \) ml/kg/min at an intensity of \( 86 / 133 \approx 0.65 \), so it gives about **52.7**.

A maximum heart rate set too high makes the estimate too high, one set too low too low. Hills, heat and wind aren't taken into
account.

### VDOT, for training plans only
The paces of a [training plan](../ui/training.md) go by another number, the **VDOT** of Jack Daniels and Jimmy Gilbert, as their
tables are made for it: the oxygen cost of the pace you ran, divided by the share of VO2max you can hold for that long. It takes
every run as an all-out effort, so it is too low for easy ones, and a plan can name another VO2max than the Fitness page.

For a run of \(d\) metres in \(t\) minutes of moving time (duration minus pauses), with the velocity
\( v = d / t \) in metres per minute:

\( \text{cost} = -4.60 + 0.182258\,v + 0.000104\,v^2 \)

\( \text{share} = 0.8 + 0.1894393\,e^{-0.012778\,t} + 0.2989558\,e^{-0.1932605\,t} \)

\( VDOT = \frac{\text{cost}}{\text{share}} \)

- Only runs of at least **3 km** count, and at least **3 runs** are needed. Results below 15 or above 85 are treated as recording
  errors and dropped.
- The result is the **90th percentile** of the runs' values: it reflects your harder runs without trusting a single outlier (for
  example a run with a wrongly recorded pause). If your fastest stretches say more, the plan takes that, see
  [Training](../ui/training.md).

**Example:** 5 km in 25:00 gives \( v = 200 \) m/min, a cost of about 36.0 and a share of about 0.94, so a VDOT of about **38.3**.

### Rating
With your birthday and sex in the user settings, your VO2max is compared with people of the same sex and age group
(20–29, 30–39 … 70–79; younger or older ages use the nearest group), using the Cooper Institute norms that Garmin
uses. The age is your age at the end of the period. The levels start at these values (ml/kg/min):

| Age | Men: Fair | Good | Excellent | Superior | Women: Fair | Good | Excellent | Superior |
|-----|-----------|------|-----------|----------|-------------|------|-----------|----------|
| 20–29 | 41.7 | 45.4 | 51.1 | 55.4 | 36.1 | 39.5 | 43.9 | 49.6 |
| 30–39 | 40.5 | 44.0 | 48.3 | 54.0 | 34.4 | 37.8 | 42.4 | 47.4 |
| 40–49 | 38.5 | 42.4 | 46.4 | 52.5 | 33.0 | 36.3 | 39.7 | 45.3 |
| 50–59 | 35.6 | 39.2 | 43.4 | 48.9 | 30.1 | 33.0 | 36.7 | 41.1 |
| 60–69 | 32.3 | 35.5 | 39.5 | 45.7 | 27.5 | 30.0 | 33.0 | 37.8 |
| 70–79 | 29.4 | 32.3 | 36.7 | 42.1 | 25.9 | 28.1 | 30.9 | 36.7 |

Below the Fair value the level is **Poor**. For example, 38.3 is **Good** for a woman of 45 and **Fair** for a man of
55.
