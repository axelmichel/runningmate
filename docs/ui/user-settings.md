# User Settings

The user settings hold your profile, your heart-rate zones and your shoes and bikes. Open them with
**User settings…** in the [settings](settings.md) or with **RunningMate → User Profile…**. Pick a page on the left. **Heart rate zones**, **Shoes**
and **Bikes** become available once you have saved a profile or your iPhone has sent your details.


## Profile
Fill in what you like and click **Save**. Every field is optional; emptying one removes what was there.

- **Name**
- **Birthday**, picked in the date field and written out below it. Your age is calculated from it, for estimating
  your maximum heart rate and for rating your cardio fitness.
- **Weight (kg)**, between 20 and 300. Used for the calories and the power estimate of each activity.
- **Height (cm)**, between 100 and 250.
- **Sex**. Used with your age to estimate your maximum heart rate and to compare your cardio fitness (VO2max) with
  people of your age and sex. **Not specified** removes it.

Your minimum and maximum heart rate are on the page [Heart rate zones](#heart-rate-zones).

A changed weight applies to activities imported or recomputed afterwards.

With a paired [iPhone](sync.md#iphone), birthday, weight, minimum and maximum heart rate, sex and the heart-rate zones
can be matched with the details there. What arrives from the iPhone shows up here at once, except in a field you are just changing.

## Heart rate zones
![User settings: heart-rate zones](../images/screens/user_01.png)

At the top are the two heart rates the zones are based on. Both are optional:

- **Minimum heart rate (bpm)**, between 40 and 150 and below the maximum. Zone 1 starts there. Without an entry it is half
  of the maximum.
- **Maximum heart rate (bpm)**, between 120 and 230. Without an entry it is estimated from your age and sex, or 180 bpm if
  your birthday or sex is missing in the profile.

An empty field shows the value that counts instead, and the line below it says where that comes from. The zones on the page
change while you type; **Save** stores everything on the page at once.

Then pick how the five zones are set under **Method**:

- **Custom**: you enter the upper bound of each zone in bpm. The lower bound of each zone is shown next to it: zone 1
  starts at your minimum heart rate, every other zone one beat above the previous one. Each bound must be a
  whole number between 40 and 240 and above the previous one. As long as you haven't saved bounds, the page suggests
  some: 60, 70, 80, 90 and 100 % of the maximum heart rate above. Adjust them and click **Save**.
- **Percent of maximum heart rate**: the zones end at 60, 70, 80, 90 and 100 % of the maximum heart rate; zone 1
  starts at the minimum.
- **Karvonen (heart-rate reserve)**: the same shares, but of the range between your resting and maximum heart rate,
  added to the resting heart rate; zone 1 starts at 50 %, and the minimum isn't used. The resting heart rate is the latest
  one from Apple Health that your [iPhone](sync.md#iphone) sent with the daily values, else 60 bpm.

For the last two the page shows the resulting zones in bpm; you can't edit them. Below them it says
which resting heart rate Karvonen used. If your minimum is above the end of zone 1, a line says that zone 1 only starts
there. Your custom bounds are kept when you switch to another method, so switching back brings them back.

You see the time in each zone on the **Analysis** page of an
[activity](detail-window.md) and on the [Fitness](health.md) page. In the **Heart-rate trend** of the activity, the tops of zones 1, 3 and 5 are drawn as **Min**, **Ideal** and **Max** lines.
See [Heart rate zones](../metrics/heart-rate-zones.md) for the methods and how the time in zones is worked out.

**VO2max** is your own value, if you know it (for example from a lab test or your watch). It is used where
neither Apple Health nor Garmin has a recent one and RunningMate can't [estimate one](../metrics/fitness.md#cardio-fitness-vo2max)
from the heart rate of your runs, and for a training plan if you have too few runs.

## Shoes and Bikes
Shoes are for runs and walks, bikes for rides. Each page lists your items with their **Distance (km)** and an
**In use** switch.

- Add an item with a name (and, for a bike, an optional **Weight (kg)**) and click **Add**. It starts at 0 km.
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
