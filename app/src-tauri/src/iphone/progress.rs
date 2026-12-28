//! How far the sync the iPhone runs is, and how the last one ended, as the iPhone tells it
//! (`docs/adr/0017-sync-progress-and-result.md`). Kept until the app is quit.

use std::time::{Duration, Instant};

use serde::{Deserialize, Serialize};
use ts_rs::TS;

use super::failure::IphoneSyncStep;

/// An iPhone not heard from for this long is gone. Longer than it waits for one answer.
pub(super) const SILENCE: Duration = Duration::from_secs(90);

/// How far a running sync is.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct IphoneSyncProgress {
    /// Tells this sync from others.
    pub id: String,
    pub phase: IphoneSyncStep,
    pub done: u32,
    /// 0 if the phase has nothing to count.
    pub total: u32,
    /// Unix timestamp, by the clock of the iPhone.
    #[ts(type = "number")]
    pub started_at: i64,
}

#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub enum IphoneSyncOutcome {
    Complete,
    /// It went to its end, but something is left for the next one.
    Incomplete,
    /// It ended before its end; the counts say nothing then.
    Interrupted,
}

/// How many activities were exchanged.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct IphoneSyncCounts {
    /// From the iPhone to the Mac.
    pub sent: u32,
    /// From the Mac to the iPhone.
    pub received: u32,
    pub deleted: u32,
    pub failed: u32,
}

/// What became of the daily values.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub enum IphoneDailyValues {
    Sent,
    /// The Mac didn't know the request.
    TooOld,
    /// The user doesn't want them to be sent.
    Off,
    Failed,
}

/// How a sync ended.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct IphoneSyncResult {
    pub id: String,
    /// Unix timestamp, by the clock of the iPhone.
    #[ts(type = "number")]
    pub finished_at: i64,
    pub outcome: IphoneSyncOutcome,
    pub counts: IphoneSyncCounts,
    pub daily_values: IphoneDailyValues,
    /// Of how many days the iPhone has sent the daily values, in this sync and before.
    pub days: u32,
}

/// The body of `PUT /v1/sync`.
#[derive(Debug, Clone, PartialEq, Deserialize)]
#[serde(untagged)]
pub enum Report {
    Finished(IphoneSyncResult),
    Running(IphoneSyncProgress),
}

#[derive(Default)]
pub struct SyncState {
    /// With when the iPhone was last heard from.
    running: Option<(IphoneSyncProgress, Instant)>,
    result: Option<IphoneSyncResult>,
}

impl SyncState {
    pub fn take(&mut self, report: Report, now: Instant) {
        match report {
            Report::Finished(result) => {
                self.running = None;
                self.result = Some(result);
            }
            // One that was overtaken by the end of its sync.
            Report::Running(progress)
                if self.result.as_ref().is_some_and(|r| r.id == progress.id) => {}
            Report::Running(progress) => self.running = Some((progress, now)),
        }
    }

    /// The iPhone asks for something, so it is still there.
    pub fn heard(&mut self, now: Instant) {
        if let Some((_, last)) = &mut self.running {
            *last = now;
        }
    }

    /// The iPhone can't be reached any more.
    pub fn stop(&mut self) {
        self.running = None;
    }

    pub fn running(&self, now: Instant) -> Option<&IphoneSyncProgress> {
        self.running
            .as_ref()
            .filter(|(_, last)| now.duration_since(*last) < SILENCE)
            .map(|(progress, _)| progress)
    }

    pub fn result(&self) -> Option<&IphoneSyncResult> {
        self.result.as_ref()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn an_iphone_that_falls_silent_is_gone() {
        let start = Instant::now();
        let progress = IphoneSyncProgress {
            id: "a".into(),
            phase: IphoneSyncStep::Activities,
            done: 1,
            total: 2,
            started_at: 0,
        };
        let mut state = SyncState::default();
        state.take(Report::Running(progress.clone()), start);
        let almost = start + SILENCE - Duration::from_secs(1);
        assert_eq!(state.running(almost), Some(&progress));
        assert_eq!(state.running(start + SILENCE), None);
        // Another request shows that it is still there.
        state.heard(almost);
        assert_eq!(state.running(start + SILENCE), Some(&progress));
    }
}
