# Your details

What RunningMate knows about you, your heart-rate zones and your shoes and bikes are on the [Settings](settings.md) page. Open it with
**Settings** at the bottom of the sidebar; **RunningMate → User Profile…** leads there, too.

## Details
Every detail is optional. Click one to enter, change or remove it; **Done** saves it. What can't be right isn't saved, and you are told why.

- **Birthday**, picked in the date field and written out below it. Your age is calculated from it, for estimating
  your maximum heart rate and for rating your cardio fitness.
- **Sex**. Used with your age to estimate your maximum heart rate and to compare your cardio fitness (VO2max) with
  people of your age and sex. **Not specified** removes it.
- **Weight**, between 20 and 300 kg. Used for the calories and the power estimate of each activity.
- **Maximum heart rate** and **Minimum heart rate**, see [Heart rate zones](#heart-rate-zones).

The iPhone app doesn't have these; they stay **only on the Mac**:

- **Name**
- **Height**, between 100 and 250 cm.
- **Own VO2max**, if you know it (for example from a lab test or your watch). It is used where
  neither Apple Health nor Garmin has a recent one and RunningMate can't [estimate one](../metrics/fitness.md#cardio-fitness-vo2max)
  from the heart rate of your runs, and for a training plan if you have too few runs.

A changed weight applies to activities imported or recomputed afterwards.

With a paired [iPhone](sync.md#iphone), birthday, weight, minimum and maximum heart rate, sex and the heart-rate zones
can be matched with the details there. What arrives from the iPhone shows up here at once.

## Heart rate zones
The zones are based on two heart rates. Both are optional; without an entry the row shows the value that counts instead, and where it
comes from:

- **Maximum heart rate**, between 120 and 230 bpm. Without an entry it is estimated from your age and sex, or 180 bpm if
  your birthday or sex is missing.
- **Minimum heart rate**, between 40 and 150 bpm and below the maximum. Zone 1 starts there. Without an entry it is half
  of the maximum. It isn't your resting heart rate.

Until you choose a **Method**, there are no zones. Then the page shows the five zones in bpm, and they follow when you change your details:

- **Percent of maximum heart rate**: the zones end at 60, 70, 80, 90 and 100 % of the maximum heart rate; zone 1
  starts at the minimum.
- **Karvonen**: the same shares, but of the range between your resting and maximum heart rate,
  added to the resting heart rate; zone 1 starts at 50 %, and the minimum isn't used. The resting heart rate is the latest
  one from Apple Health that your [iPhone](sync.md#iphone) sent with the daily values, else 60 bpm.
- **Own limits**: you enter the upper limit of each zone. Below its name stands where it begins: zone 1
  at your minimum heart rate, every other zone one beat above the previous one. Each limit must be a
  whole number between 40 and 240 and above the previous one. The first time RunningMate suggests
  some: 60, 70, 80, 90 and 100 % of the maximum heart rate. Adjust them and click **Save**. **Change limits…** opens them again.

![Own zone limits](../images/screens/user_01.png)

Below the methods the page says what the zones are calculated from, with Karvonen also
which resting heart rate. If your minimum is above the end of zone 1, a line says that zone 1 only starts
there. Your own limits are kept when you switch to another method, so switching back brings them back.

You see the time in each zone on the **Analysis** page of an
[activity](detail-window.md) and on the [Fitness](health.md) page. In the **Heart-rate trend** of the activity, the tops of zones 1, 3 and 5 are drawn as **Min**, **Ideal** and **Max** lines.
See [Heart rate zones](../metrics/heart-rate-zones.md) for the methods and how the time in zones is worked out.

## Shoes and Bikes
Shoes are for runs and walks, bikes for rides. Both are listed with their distance and whether they are in use.
Click one to rename it, to retire it or to delete it.

- Click **Add**, enter a name (and, for a bike, its weight if you like) and click **Done**. It starts at 0 km.
- Assign it to an activity on the **Edit** page of the [activity](detail-window.md), under **Shoes** or **Bike**.
  New activities get none; you pick it per activity. The change applies right away and moves the activity's distance
  from the previous item to the new one.
- The distance follows the activities: editing an activity's distance, re-importing it or deleting it adds or takes
  off the difference.
- Switch **In use** off for shoes or bikes you've retired. They keep their distance but aren't offered for new
  activities.
- Deleting an item removes it from every activity it was assigned to. To keep the history, switch **In use** off
  instead.

### On the iPhone
RunningMate on the [iPhone](sync.md#iphone) keeps shoes and bikes by the same rules, with a Mac or without. Both are
synced in both directions, and so is what you picked for an activity: of two changes the later one counts, and what
you delete on one device is gone on the other. Shoes or a bike of the same name on both become one item.

The kilometres aren't synced; each device counts them from its activities. The iPhone also counts activities that only it
has, such as one that waits here for its route, so the two numbers can differ.
