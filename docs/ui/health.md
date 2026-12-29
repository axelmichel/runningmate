# Fitness
![Fitness](../images/screens/health_01.png)


The Fitness page shows how your fitness, form and heart rate develop over a period, across all your activities.
Open it from the sidebar or with ⇧⌘H, or click **Fitness** or **Form** on the [start page](dashboard.md). How the values
are calculated is explained in [Fitness and form](../metrics/fitness.md).

## Period
At the top, pick **1 month**, **3 months**, **6 months** or **1 year** (up to today), or **Custom period** to set your own
**From** and **To** dates. The page opens with the last 3 months. While a date is missing or **From** is after **To**, the
page asks for them and keeps showing the last valid period, dimmed.

## Key numbers
Four cards for the period:

- **Activities**: the number of activities, and how many of them have heart-rate data.
- **Average heart rate**: the mean of the activities' average heart rates.
- **Fitness**: your fitness at the end of the period as a share of the highest fitness you ever reached up to then
  (**of your best**, with its date), and how much it changed during the period.
- **Form**: your form at the end of the period as a share of your fitness, with its zone and date.

Fitness and form are shown as percentages because hardly anyone knows what the load behind them means: compare them
over time, not with other apps.

## Cardio fitness (VO2max)
Your VO2max in ml/kg/min at the end of the period, with where it comes from:

- **Apple Health & Garmin**: the mean of the latest value of each, or only one of them. Each counts for 90 days, also if the period
  is shorter. Apple Health needs the [daily values](sync.md#daily-values) of your iPhone, Garmin a [sync](sync.md#garmin-connect).
- **Estimated from heart rate**, if nothing was measured in that time: from your runs of 3 km or more with heart rate.
- **From your user settings**, if there is neither: the value you entered [there](user-settings.md).

See [how it is estimated](../metrics/fitness.md#estimated-from-heart-rate).

With your birthday and sex in the user settings, the value is rated **Poor**, **Fair**, **Good**, **Excellent** or
**Superior** against people of your age group and sex (Cooper Institute norms, as used by Garmin), and a coloured scale
shows where you are.

## Form
Your form as a share of your fitness, on a scale of five zones:

| Zone | Form | Meaning |
|---|---|---|
| **High risk** | below −30 % | Fatigue is far above your fitness; too much of this risks overtraining. |
| **Optimal** | −30 to −10 % | A productive training load: your fitness is building. |
| **Grey zone** | −10 to 5 % | Maintaining: not much building, not much recovering. |
| **Fresh** | 5 to 20 % | Rested and fit: a good time for a race or a test. |
| **Transition** | above 20 % | Very rested: without training your fitness starts to drop. |

## Fitness trend
The three values at the end of the period, and for every day of it fitness and fatigue as lines and form as bars below. Fitness is your training load averaged over about six
weeks, fatigue over about one week, and form is the difference. The load comes from the heart rate of your activities, whatever the
sport, and on days of rest fitness and fatigue fall. Hover the chart to read the values of a day.

## Average heart rate per activity
One dot per activity with heart-rate data, coloured by sport (runs, rides, walks), and a grey **Trend** line: the average
over the last 30 activities. With heart-rate zones set, dashed lines mark where zone 2 and zone 4 begin.

## Time in zones
How much of the period's training time you spent in each [heart-rate zone](../metrics/heart-rate-zones.md), as a bar
with the share and the time, and the zone's heart-rate range. Set your zones in the [user settings](user-settings.md) to
see this.
