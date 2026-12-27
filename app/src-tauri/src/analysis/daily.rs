//! What the pages of the daily values show: what is usual, everyday and training steps, averages,
//! changes and trends. Free of the database, which `db::daily_values` reads.
//!
//! The iPhone app calculates the same in `mobile/lib/health/daily.dart`: a change here belongs there,
//! too. The examples in `tests/fixtures/daily_values` are checked by both.

use std::collections::BTreeMap;

use chrono::{DateTime, Datelike, Days, Months, NaiveDate, TimeZone, Timelike};
use serde::{Deserialize, Serialize};
use ts_rs::TS;

use crate::{activity_type::ViewMode, db::goals::midnight};

/// What is usual on a day is taken from this many days before it.
const USUAL_DAYS: u64 = 60;

/// From this many values on it can be said what is usual.
const LEAST_FOR_USUAL: usize = 14;

const HOUR: i64 = 3600;

/// Named as in the explanations (`mobile/assets/value_explanations.json`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub enum DailyKind {
    Steps,
    /// Minutes.
    Sleep,
    /// bpm.
    RestingHeartRate,
    /// ms (SDNN).
    Hrv,
    /// kg.
    Weight,
    Vo2max,
}

/// The kinds shown as measured values, in the order of the day and the week.
const MEASURED_KINDS: [DailyKind; 5] = [
    DailyKind::Sleep,
    DailyKind::RestingHeartRate,
    DailyKind::Hrv,
    DailyKind::Vo2max,
    DailyKind::Weight,
];

/// How far back a trend goes. A year is 52 whole weeks.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub enum TrendSpan {
    Month,
    Quarter,
    HalfYear,
    Year,
}

impl TrendSpan {
    const fn days(self) -> usize {
        match self {
            Self::Month => 30,
            Self::Quarter => 90,
            Self::HalfYear => 180,
            Self::Year => 364,
        }
    }
}

/// A day as the iPhone sent it.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct DailyValues {
    pub steps: Option<i64>,
    pub sleep_ms: Option<i64>,
    /// From when to when, Unix seconds; can begin on the evening before.
    pub asleep: Vec<(i64, i64)>,
    pub resting_heart_rate: Option<f64>,
    pub hrv: Option<f64>,
    pub weight: Option<f64>,
    pub vo2max: Option<f64>,
    /// The steps during activities by the start of their hour; `None` if the iPhone didn't tell.
    pub training: Option<Vec<(i64, i64)>>,
}

impl DailyValues {
    fn value(&self, kind: DailyKind) -> Option<f64> {
        match kind {
            DailyKind::Steps => self.steps.map(|steps| steps as f64),
            DailyKind::Sleep => self.sleep_ms.map(|ms| ms as f64 / 60_000.0),
            DailyKind::RestingHeartRate => self.resting_heart_rate,
            DailyKind::Hrv => self.hrv,
            DailyKind::Weight => self.weight,
            DailyKind::Vo2max => self.vo2max,
        }
    }

    fn is_empty(&self) -> bool {
        self.value(DailyKind::Steps).is_none()
            && MEASURED_KINDS
                .iter()
                .all(|kind| self.value(*kind).is_none())
    }

    /// Those during an activity. The parts can be counted a little differently than the day.
    fn training_steps(&self) -> Option<i64> {
        let sum: i64 = self.training.as_ref()?.iter().map(|(_, steps)| steps).sum();
        Some(sum.min(self.steps?))
    }
}

/// An activity on the Mac.
#[derive(Debug, Clone, PartialEq)]
pub struct Activity {
    pub view: ViewMode,
    /// Unix seconds, with the pauses.
    pub start: i64,
    pub end: i64,
    pub kilometers: f64,
}

#[derive(Debug, Clone, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct Measured {
    /// YYYY-MM-DD.
    pub day: String,
    pub value: f64,
}

#[derive(Debug, Clone, Copy, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct ValueRange {
    pub low: f64,
    pub high: f64,
}

/// Where a value lies, without judging whether that is good.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub enum Position {
    Below,
    Within,
    Above,
}

/// Where a usual range and a value lie on a bar, from 0 to 1.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct BarPlaces {
    pub low: f64,
    pub high: f64,
    pub value: f64,
}

/// What is usual, and how a value compares with it.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct Usual {
    pub range: ValueRange,
    pub position: Position,
    pub places: BarPlaces,
}

type Dated = (NaiveDate, f64);

fn average(values: &[Dated]) -> Option<f64> {
    let sum: f64 = values.iter().map(|(_, value)| value).sum();
    (!values.is_empty()).then_some(sum / values.len() as f64)
}

/// The first of the lowest.
fn lowest(values: &[Dated]) -> Option<Dated> {
    let lower = |a: Dated, b: Dated| if b.1 < a.1 { b } else { a };
    values.iter().copied().reduce(lower)
}

/// The first of the highest.
fn highest(values: &[Dated]) -> Option<Dated> {
    let higher = |a: Dated, b: Dated| if b.1 > a.1 { b } else { a };
    values.iter().copied().reduce(higher)
}

fn measured((day, value): Dated) -> Measured {
    Measured {
        day: day.to_string(),
        value,
    }
}

/// From the 10th to the 90th percentile; `None` with fewer than [`LEAST_FOR_USUAL`] values.
fn usual_range(values: &[Dated]) -> Option<ValueRange> {
    if values.len() < LEAST_FOR_USUAL {
        return None;
    }
    let mut sorted: Vec<f64> = values.iter().map(|(_, value)| *value).collect();
    sorted.sort_by(f64::total_cmp);
    let at = |share: f64| sorted[((sorted.len() - 1) as f64 * share).round() as usize];
    Some(ValueRange {
        low: at(0.1),
        high: at(0.9),
    })
}

/// The bar reaches a little further than the range, and as far as the value.
fn compared(range: ValueRange, value: f64) -> Usual {
    let ValueRange { low, high } = range;
    let width = high - low;
    let beside = if width > 0.0 { width * 0.75 } else { 1.0 };
    let from = (low - beside).min(value);
    let to = (high + beside).max(value);
    let place = |value: f64| (value - from) / (to - from);
    Usual {
        range,
        position: if value < low {
            Position::Below
        } else if value > high {
            Position::Above
        } else {
            Position::Within
        },
        places: BarPlaces {
            low: place(low),
            high: place(high),
            value: place(value).clamp(0.03, 0.97),
        },
    }
}

/// How far the day with `value` is filled, from 0 to 1. Steps begin at zero; the others a little
/// below the lowest of the month, or no difference would be seen.
fn fill(kind: DailyKind, value: f64, lowest: f64, highest: f64) -> f64 {
    let zero = if kind == DailyKind::Steps {
        0.0
    } else {
        lowest - (highest - lowest) * 0.35
    };
    if highest > zero {
        (value - zero) / (highest - zero)
    } else {
        1.0
    }
}

fn after(day: NaiveDate, days: usize) -> NaiveDate {
    day + Days::new(days as u64)
}

/// The days from `first` up to but without `end`.
fn days(first: NaiveDate, end: NaiveDate) -> impl Iterator<Item = NaiveDate> {
    first.iter_days().take_while(move |day| *day < end)
}

/// When the hours of `day` begin: 24 of them, or 23 or 25 when the clocks change.
fn hour_starts<Tz: TimeZone>(tz: &Tz, day: NaiveDate) -> Vec<i64> {
    (midnight(tz, day)..midnight(tz, after(day, 1)))
        .step_by(HOUR as usize)
        .collect()
}

fn clock<Tz: TimeZone>(tz: &Tz, time: i64) -> DateTime<Tz> {
    DateTime::from_timestamp(time, 0)
        .unwrap_or_default()
        .with_timezone(tz)
}

/// The usual steps up to `time` on the clock, or of the whole day.
fn usual_until<Tz: TimeZone>(tz: &Tz, hours: &[f64; 24], time: Option<i64>) -> f64 {
    let Some(time) = time.map(|time| clock(tz, time)) else {
        return hours.iter().sum();
    };
    let now = f64::from(time.hour()) + f64::from(time.minute()) / 60.0;
    hours
        .iter()
        .enumerate()
        .map(|(hour, steps)| steps * (now - hour as f64).clamp(0.0, 1.0))
        .sum()
}

/// The steps of each day by the start of their hour.
pub type HoursOfDays = BTreeMap<NaiveDate, Vec<(i64, i64)>>;

/// All stored days with at least one of them, also those without any value.
pub struct DailyHistory {
    days: BTreeMap<NaiveDate, DailyValues>,
    last: NaiveDate,
    read_at: i64,
}

impl DailyHistory {
    /// `None` without any day. `read_at` is when the iPhone last read them, on the last of them.
    pub fn new(days: BTreeMap<NaiveDate, DailyValues>, read_at: i64) -> Option<Self> {
        let last = *days.last_key_value()?.0;
        Some(Self {
            days,
            last,
            read_at,
        })
    }

    /// The day the iPhone last read them on. It stands for today: nothing is known of later ones.
    pub fn last(&self) -> NaiveDate {
        self.last
    }

    /// Unix seconds.
    pub fn read_at(&self) -> i64 {
        self.read_at
    }

    /// How many days there are, at least one.
    pub fn count(&self) -> usize {
        self.days.len()
    }

    pub fn has_values(&self) -> bool {
        self.days.values().any(|day| !day.is_empty())
    }

    /// Whether `day` was over when the iPhone read it, by the clock of the iPhone.
    fn is_over(&self, day: NaiveDate) -> bool {
        day < self.last
    }

    fn on(&self, kind: DailyKind, day: NaiveDate) -> Option<f64> {
        self.days.get(&day)?.value(kind)
    }

    /// All values from `first` up to but without `end`, also the steps of a day that isn't over.
    fn all_in(&self, kind: DailyKind, first: NaiveDate, end: NaiveDate) -> Vec<Dated> {
        self.days
            .range(first..end)
            .filter_map(|(day, values)| Some((*day, values.value(kind)?)))
            .collect()
    }

    /// The same without the steps of a day that isn't over: next to whole days they would always be few.
    fn measured(&self, kind: DailyKind, first: NaiveDate, end: NaiveDate) -> Vec<Dated> {
        let mut values = self.all_in(kind, first, end);
        values.retain(|(day, _)| kind != DailyKind::Steps || self.is_over(*day));
        values
    }

    fn average(&self, kind: DailyKind, first: NaiveDate, end: NaiveDate) -> Option<f64> {
        average(&self.measured(kind, first, end))
    }

    /// The value of `day`, or the last one before it.
    fn latest(&self, kind: DailyKind, day: NaiveDate) -> Option<Dated> {
        self.days
            .range(..=day)
            .rev()
            .find_map(|(day, values)| Some((*day, values.value(kind)?)))
    }

    /// The values that say what is usual on `day`.
    fn before(&self, kind: DailyKind, day: NaiveDate) -> Vec<Dated> {
        self.measured(kind, day - Days::new(USUAL_DAYS), day)
    }

    /// Whether all these days are stored. The average of a part of them would be another one.
    fn is_known(&self, first: NaiveDate, end: NaiveDate) -> bool {
        days(first, end).all(|day| self.days.contains_key(&day))
    }
}

/// The hours that [`day_view`] needs.
pub fn hours_for(day: NaiveDate) -> (NaiveDate, NaiveDate) {
    (day - Days::new(USUAL_DAYS), day)
}

/// The average steps from 0 to 23 h on the clock; `None` for fewer than [`LEAST_FOR_USUAL`] days.
fn usual_hours<Tz: TimeZone>(tz: &Tz, hours: &HoursOfDays, day: NaiveDate) -> Option<[f64; 24]> {
    let (first, end) = hours_for(day);
    let known: Vec<_> = hours
        .range(first..end)
        .filter(|(_, hours)| !hours.is_empty())
        .collect();
    if known.len() < LEAST_FOR_USUAL {
        return None;
    }
    let mut usual = [0.0; 24];
    for (_, hours) in &known {
        for (start, steps) in *hours {
            usual[clock(tz, *start).hour() as usize] += *steps as f64;
        }
    }
    Some(usual.map(|sum| sum / known.len() as f64))
}

#[derive(Debug, Clone, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct HourSteps {
    /// Outside of activities; `None` if they aren't known.
    #[ts(type = "number | null")]
    pub everyday: Option<i64>,
    pub usual: Option<f64>,
}

/// An activity, as far as it was on the day.
#[derive(Debug, Clone, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct DayActivity {
    /// `All` for other sports.
    pub view: ViewMode,
    /// Unix seconds.
    #[ts(type = "number")]
    pub from: i64,
    #[ts(type = "number")]
    pub to: i64,
}

#[derive(Debug, Clone, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct DayMeasure {
    pub kind: DailyKind,
    /// Of the day, or the last one before.
    pub latest: Measured,
    /// `None` with too few values before the day.
    pub usual: Option<Usual>,
}

/// The daily values of a day.
#[derive(Debug, Clone, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct DayView {
    /// YYYY-MM-DD.
    pub day: String,
    /// When it begins and ends, Unix seconds. It is an hour shorter or longer when the clocks change.
    #[ts(type = "number")]
    pub start: i64,
    #[ts(type = "number")]
    pub end: i64,
    /// When the iPhone read its steps, Unix seconds; `None` if the day was over.
    #[ts(type = "number | null")]
    pub until: Option<i64>,
    #[ts(type = "number | null")]
    pub steps: Option<i64>,
    /// Those of them during an activity; `None` if they aren't known.
    #[ts(type = "number | null")]
    pub training: Option<i64>,
    /// The usual steps up to `until`, or of a whole day.
    pub usual_steps: Option<f64>,
    /// One after the other.
    pub hours: Vec<HourSteps>,
    /// Minutes.
    pub sleep: Option<f64>,
    /// From when to when, Unix seconds.
    #[ts(type = "[number, number][]")]
    pub asleep: Vec<(i64, i64)>,
    /// Oldest first.
    pub activities: Vec<DayActivity>,
    /// Without the kinds that have no value up to then.
    pub measures: Vec<DayMeasure>,
}

/// `hours` are those of [`hours_for`] the day, and the day's own.
pub fn day_view<Tz: TimeZone>(
    tz: &Tz,
    history: &DailyHistory,
    hours: &HoursOfDays,
    activities: &[Activity],
    day: NaiveDate,
) -> DayView {
    let none = DailyValues::default();
    let values = history.days.get(&day).unwrap_or(&none);
    let (start, end) = (midnight(tz, day), midnight(tz, after(day, 1)));
    let until = (!history.is_over(day)).then_some(history.read_at);
    let usual = usual_hours(tz, hours, day);
    let own = hours.get(&day).filter(|hours| !hours.is_empty());
    let of_hour = |hours: &[(i64, i64)], start: i64| -> i64 {
        let in_it = |(at, _): &&(i64, i64)| (start..start + HOUR).contains(at);
        hours.iter().filter(in_it).map(|(_, steps)| steps).sum()
    };
    let mut activities: Vec<_> = activities
        .iter()
        .map(|activity| DayActivity {
            view: activity.view,
            from: activity.start.max(start),
            to: activity.end.min(end),
        })
        .filter(|part| part.from < part.to)
        .collect();
    activities.sort_by_key(|part| part.from);
    DayView {
        day: day.to_string(),
        start,
        end,
        until,
        steps: values.steps,
        training: values.training_steps(),
        usual_steps: usual.map(|usual| usual_until(tz, &usual, until)),
        hours: hour_starts(tz, day)
            .into_iter()
            .map(|start| HourSteps {
                everyday: own
                    .zip(values.training.as_ref())
                    .map(|(own, training)| (of_hour(own, start) - of_hour(training, start)).max(0)),
                usual: usual.map(|usual| usual[clock(tz, start).hour() as usize]),
            })
            .collect(),
        sleep: values.value(DailyKind::Sleep),
        asleep: values.asleep.clone(),
        activities,
        measures: MEASURED_KINDS
            .into_iter()
            .filter_map(|kind| {
                let latest = history.latest(kind, day)?;
                let usual = usual_range(&history.before(kind, day));
                Some(DayMeasure {
                    kind,
                    latest: measured(latest),
                    usual: usual.map(|range| compared(range, latest.1)),
                })
            })
            .collect(),
    }
}

#[derive(Debug, Clone, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct WeekDay {
    /// YYYY-MM-DD.
    pub day: String,
    #[ts(type = "number | null")]
    pub steps: Option<i64>,
    /// Those of them during an activity; `None` if they aren't known.
    #[ts(type = "number | null")]
    pub training: Option<i64>,
}

#[derive(Debug, Clone, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct WeekMeasure {
    pub kind: DailyKind,
    pub average: f64,
    /// Against the week before; `None` if that has no value.
    pub change: Option<f64>,
    /// Of each day.
    pub values: Vec<Option<f64>>,
    pub usual: Option<ValueRange>,
}

/// The daily values of a week from Monday to Sunday.
#[derive(Debug, Clone, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct WeekView {
    pub days: Vec<WeekDay>,
    /// Of a day before the week; `None` with too few of them.
    pub usual_steps: Option<f64>,
    /// Without a day that isn't over; `None` without any other.
    pub average_steps: Option<f64>,
    /// `None` without any.
    #[ts(type = "number | null")]
    pub total_steps: Option<i64>,
    /// Without the kinds that have no value in the week.
    pub measures: Vec<WeekMeasure>,
}

/// The week `day` is in.
pub fn week_view(history: &DailyHistory, day: NaiveDate) -> WeekView {
    let first = day - Days::new(u64::from(day.weekday().num_days_from_monday()));
    let end = after(first, 7);
    let own: Vec<_> = days(first, end)
        .map(|day| {
            let values = history.days.get(&day);
            WeekDay {
                day: day.to_string(),
                steps: values.and_then(|values| values.steps),
                training: values.and_then(DailyValues::training_steps),
            }
        })
        .collect();
    let before = history.before(DailyKind::Steps, first);
    WeekView {
        usual_steps: average(&before).filter(|_| before.len() >= LEAST_FOR_USUAL),
        average_steps: history.average(DailyKind::Steps, first, end),
        total_steps: own.iter().filter_map(|day| day.steps).reduce(|a, b| a + b),
        days: own,
        measures: MEASURED_KINDS
            .into_iter()
            .filter_map(|kind| {
                let average = history.average(kind, first, end)?;
                let then = history.average(kind, first - Days::new(7), first);
                Some(WeekMeasure {
                    kind,
                    average,
                    change: then.map(|then| average - then),
                    values: days(first, end).map(|day| history.on(kind, day)).collect(),
                    usual: usual_range(&history.before(kind, first)),
                })
            })
            .collect(),
    }
}

#[derive(Debug, Clone, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct MonthDay {
    /// YYYY-MM-DD.
    pub day: String,
    pub value: f64,
    /// How far it is filled, from 0 to 1.
    pub fill: f64,
}

/// One kind of daily value in a month.
#[derive(Debug, Clone, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct MonthView {
    /// Those with a value.
    pub days: Vec<MonthDay>,
    pub highest: Option<Measured>,
    /// This and the average are without the steps of a day that isn't over.
    pub lowest: Option<Measured>,
    pub average: Option<f64>,
    /// Against the month before; `None` if that isn't stored as a whole or has no value.
    pub change: Option<f64>,
}

/// The month `day` is in.
pub fn month_view(history: &DailyHistory, kind: DailyKind, day: NaiveDate) -> MonthView {
    let first = day.with_day(1).unwrap_or(day);
    let (before, end) = (first - Months::new(1), first + Months::new(1));
    let all = history.all_in(kind, first, end);
    let top = highest(&all);
    let bottom = lowest(&all);
    let filled = |value| {
        let ends = top.zip(bottom);
        ends.map_or(1.0, |(top, bottom)| fill(kind, value, bottom.1, top.1))
    };
    let average = history.average(kind, first, end);
    let then = history
        .is_known(before, first)
        .then(|| history.average(kind, before, first))
        .flatten();
    MonthView {
        days: all
            .iter()
            .map(|(day, value)| MonthDay {
                day: day.to_string(),
                value: *value,
                fill: filled(*value),
            })
            .collect(),
        highest: top.map(measured),
        lowest: lowest(&history.measured(kind, first, end)).map(measured),
        average,
        change: average.zip(then).map(|(now, then)| now - then),
    }
}

/// The kilometres run and walked in the days `from..to` of a trend.
#[derive(Debug, Clone, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct TrendWeek {
    pub from: usize,
    pub to: usize,
    pub kilometers: f64,
}

/// One kind over the days up to the last one known.
#[derive(Debug, Clone, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct TrendView {
    /// The first day, YYYY-MM-DD; the others follow without a gap.
    pub first: String,
    /// How many days up to a day make its place on the line.
    pub averaged_days: usize,
    /// The average of the days up to each day; `None` where none of them has a value.
    pub line: Vec<Option<f64>>,
    /// Of each single day.
    pub values: Vec<Option<f64>>,
    /// What is usual within the days shown.
    pub usual: Option<ValueRange>,
    /// From the beginning of the line to its end; `None` if it is a single point.
    pub change: Option<f64>,
    pub average: Option<f64>,
    pub lowest: Option<f64>,
    pub highest: Option<f64>,
    /// Back from the last day, so the first week can be shorter.
    pub weeks: Vec<TrendWeek>,
}

pub fn trend_view<Tz: TimeZone>(
    tz: &Tz,
    history: &DailyHistory,
    activities: &[Activity],
    kind: DailyKind,
    span: TrendSpan,
) -> TrendView {
    let count = span.days();
    let end = after(history.last, 1);
    let first = end - Days::new(count as u64);
    // More for what is measured seldom.
    let averaged_days = match kind {
        DailyKind::Weight | DailyKind::Vo2max => 14,
        _ => 7,
    };
    let values = history.measured(kind, first, end);
    let line: Vec<_> = days(first, end)
        .map(|day| {
            let next = after(day, 1);
            history.average(kind, next - Days::new(averaged_days as u64), next)
        })
        .collect();
    let mut known = line.iter().flatten();
    let change = known
        .next()
        .and_then(|begin| known.next_back().map(|end| end - begin));
    let single: BTreeMap<_, _> = values.iter().copied().collect();
    let mut weeks: Vec<_> = (1..=count)
        .rev()
        .step_by(7)
        .map(|to| {
            let from = to.saturating_sub(7);
            let time = midnight(tz, after(first, from))..midnight(tz, after(first, to));
            let on_foot = |activity: &&Activity| {
                matches!(activity.view, ViewMode::Running | ViewMode::Walking)
                    && time.contains(&activity.start)
            };
            TrendWeek {
                from,
                to,
                kilometers: activities
                    .iter()
                    .filter(on_foot)
                    .map(|activity| activity.kilometers)
                    .sum(),
            }
        })
        .collect();
    weeks.reverse();
    TrendView {
        first: first.to_string(),
        averaged_days,
        values: days(first, end)
            .map(|day| single.get(&day).copied())
            .collect(),
        usual: usual_range(&values),
        change,
        average: average(&values),
        lowest: lowest(&values).map(|(_, value)| value),
        highest: highest(&values).map(|(_, value)| value),
        line,
        weeks,
    }
}
