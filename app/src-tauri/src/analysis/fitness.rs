//! Fitness (CTL), fatigue (ATL) and form (TSB) from the load of each day (ADR-0021). The iPhone app
//! has the same in `health/fitness.dart`; `tests/fixtures/fitness/curve.expected.json` checks both.

use std::collections::BTreeMap;

use chrono::NaiveDate;
use serde::Serialize;
use ts_rs::TS;

/// Days the averages go over.
const FITNESS_DAYS: f64 = 42.0;
const FATIGUE_DAYS: f64 = 7.0;

#[derive(Debug, Clone, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct FitnessDay {
    /// "YYYY-MM-DD", by the clock of this computer.
    pub day: String,
    pub fitness: f64,
    pub fatigue: f64,
    pub form: f64,
}

/// Exponential averages of the daily load over 42 (fitness) and 7 (fatigue) days. They start at 0
/// before the first day with a load and move on every day up to `end`; a day without one has load 0.
pub fn fitness_curve(loads: &BTreeMap<NaiveDate, f64>, end: NaiveDate) -> Vec<FitnessDay> {
    let Some((first, _)) = loads.iter().find(|(_, load)| **load > 0.0) else {
        return Vec::new();
    };
    let (mut fitness, mut fatigue) = (0.0, 0.0);
    first
        .iter_days()
        .take_while(|day| *day <= end)
        .map(|day| {
            let load = loads.get(&day).copied().unwrap_or(0.0);
            fitness += (load - fitness) / FITNESS_DAYS;
            fatigue += (load - fatigue) / FATIGUE_DAYS;
            FitnessDay {
                day: day.to_string(),
                fitness,
                fatigue,
                form: fitness - fatigue,
            }
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn day(day: u32) -> NaiveDate {
        NaiveDate::from_ymd_opt(2025, 5, day).unwrap()
    }

    #[test]
    fn curve_starts_at_first_load() {
        let loads = BTreeMap::from([(day(1), 0.0), (day(3), 42.0)]);
        let curve = fitness_curve(&loads, day(4));
        let days: Vec<&str> = curve.iter().map(|d| d.day.as_str()).collect();
        assert_eq!(days, ["2025-05-03", "2025-05-04"]);
        assert!((curve[0].fitness - 1.0).abs() < 1e-12);
        assert!((curve[0].fatigue - 6.0).abs() < 1e-12);
        assert!((curve[0].form + 5.0).abs() < 1e-12);

        assert!(fitness_curve(&BTreeMap::new(), day(4)).is_empty());
        assert!(fitness_curve(&BTreeMap::from([(day(1), 0.0)]), day(4)).is_empty());
    }

    #[test]
    fn rest_days_lower_fitness_and_fatigue() {
        let curve = fitness_curve(&BTreeMap::from([(day(1), 42.0)]), day(11));
        assert_eq!(curve.len(), 11);
        for pair in curve.windows(2) {
            assert!(pair[1].fitness < pair[0].fitness);
            assert!(pair[1].fatigue < pair[0].fatigue);
        }
        assert!((curve[10].fitness - (41.0_f64 / 42.0).powi(10)).abs() < 1e-12);
        assert!((curve[10].fatigue - 6.0 * (6.0_f64 / 7.0).powi(10)).abs() < 1e-12);
        assert!(curve[10].form > curve[0].form);
    }
}
