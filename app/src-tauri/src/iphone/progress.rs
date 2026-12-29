//! How far the sync the iPhone runs is, and how the last one ended, as the iPhone tells it
//! (`docs/adr/0017-sync-progress-and-result.md`). Kept until the app is quit.

use std::time::{Duration, Instant};

use serde::{Deserialize, Serialize};
use ts_rs::TS;

use super::failure::IphoneSyncStep;

/// An iPhone not heard from for this long is gone. Longer than it waits for one answer.
pub(super) const SILENCE: Duration = Duration::from_secs(90);

/// An open iPhone app asks every few seconds whether a sync is wanted. Without a sign of it for this
/// long it isn't connected.
const CONNECTED: Duration = Duration::from_secs(10);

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

/// A sync asked for on the Mac (`docs/adr/0023-the-mac-asks-for-a-sync.md`).
#[derive(Debug, Clone, Copy, Default, PartialEq)]
enum Wish {
    #[default]
    None,
    /// The iPhone doesn't know yet.
    Made,
    /// The iPhone knows, but hasn't told yet that it began.
    Told,
}

#[derive(Default)]
pub struct SyncState {
    wish: Wish,
    last_heard: Option<Instant>,
    /// With when the iPhone was last heard from.
    running: Option<(IphoneSyncProgress, Instant)>,
    result: Option<IphoneSyncResult>,
}

impl SyncState {
    pub fn take(&mut self, report: Report, now: Instant) {
        self.wish = Wish::None;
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
        self.last_heard = Some(now);
        if let Some((_, last)) = &mut self.running {
            *last = now;
        }
    }

    /// The iPhone can't be reached any more.
    pub fn stop(&mut self) {
        self.running = None;
        self.wish = Wish::None;
        self.last_heard = None;
    }

    /// The user wants a sync; the iPhone hears of it when it asks the next time.
    pub fn wish(&mut self) {
        self.wish = Wish::Made;
    }

    /// The iPhone asks whether a sync is wanted. It doesn't while one runs, so one that seems to run
    /// has ended without a word, and so has one it was told to begin.
    pub fn tell_wish(&mut self) -> bool {
        self.running = None;
        let is_wanted = self.wish == Wish::Made;
        self.wish = if is_wanted { Wish::Told } else { Wish::None };
        is_wanted
    }

    /// Whether a sync was asked for that hasn't begun.
    pub fn is_wanted(&self) -> bool {
        self.wish != Wish::None
    }

    /// Whether the app is open on the iPhone and reaches this Mac.
    pub fn is_connected(&self, now: Instant) -> bool {
        // While it reads or sends something long it is silent for a while.
        let patience = if self.running.is_some() || self.wish == Wish::Told {
            SILENCE
        } else {
            CONNECTED
        };
        self.last_heard
            .is_some_and(|last| now.duration_since(last) < patience)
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

    #[test]
    fn is_connected_only_while_it_is_heard_from() {
        let start = Instant::now();
        let mut state = SyncState::default();
        assert!(!state.is_connected(start));
        state.heard(start);
        assert!(state.is_connected(start + CONNECTED - Duration::from_secs(1)));
        assert!(!state.is_connected(start + CONNECTED));
        // Told to begin, it reads Apple Health first.
        state.wish();
        assert!(!state.is_connected(start + CONNECTED));
        assert!(state.tell_wish());
        assert!(state.is_connected(start + CONNECTED));
        assert!(!state.is_connected(start + SILENCE));
        state.stop();
        assert!(!state.is_connected(start));
    }

    #[test]
    fn a_wish_is_told_once_and_ends_with_the_sync() {
        let mut state = SyncState::default();
        assert!(!state.tell_wish());
        state.wish();
        assert!(state.is_wanted());
        assert!(state.tell_wish());
        assert!(state.is_wanted());
        // It asks again without having begun, such as with a locked iPhone.
        assert!(!state.tell_wish());
        assert!(!state.is_wanted());
    }
}
