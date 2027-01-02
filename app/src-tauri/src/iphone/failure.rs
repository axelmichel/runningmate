//! The last request of the paired iPhone that failed, so that the Mac can say why a sync isn't
//! complete. It is kept until the iPhone tries again.

use axum::{
    body::{Body, to_bytes},
    http::{Method, StatusCode},
    response::Response,
};
use serde::{Deserialize, Serialize};
use ts_rs::TS;

/// More than any answer with an error has.
const LONGEST_ANSWER: usize = 64 * 1024;

/// Where the iPhone tells how far its sync is.
pub const SYNC_PATH: &str = "/v1/sync";

/// A part of a sync, in the order of one.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub enum IphoneSyncStep {
    Details,
    /// With their titles, descriptions and corrected effect scores.
    Activities,
    /// Shoes, bikes, and which activity used them.
    Gear,
    Goals,
    /// Plans and their sessions.
    Training,
    Segments,
    DailyValues,
}

impl IphoneSyncStep {
    /// The one a request belongs to; `None` for a path only a later iPhone app knows.
    fn of(path: &str) -> Option<Self> {
        let mut parts = path.strip_prefix("/v1/")?.split('/');
        Some(match (parts.next()?, parts.next()) {
            ("details", _) => Self::Details,
            ("activities" | "captions", _) => Self::Activities,
            ("gear", _) | ("entries", Some("shoes" | "bikes")) => Self::Gear,
            ("goals", _) | ("entries", Some("goals")) => Self::Goals,
            ("entries", Some("plans" | "sessions")) => Self::Training,
            ("segments", _) => Self::Segments,
            ("daily-values", _) => Self::DailyValues,
            _ => return None,
        })
    }
}

/// A request of the iPhone that failed.
#[derive(Debug, Clone, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct IphoneError {
    pub step: Option<IphoneSyncStep>,
    /// With the method, e.g. "GET /v1/goals".
    pub path: String,
    /// The HTTP status of the answer.
    pub status: u16,
    pub message: String,
    /// Unix timestamp.
    #[ts(type = "number")]
    pub time: i64,
}

/// Why a request failed, for this Mac only; its answer says less.
#[derive(Clone)]
pub struct Cause(pub String);

#[derive(Default)]
pub struct LastFailure {
    error: Option<IphoneError>,
    /// The activities were asked for since. The details are matched before them, so a failure there
    /// is still one of the running sync the first time.
    is_past_details: bool,
}

impl LastFailure {
    pub fn error(&self) -> Option<&IphoneError> {
        self.error.as_ref()
    }

    pub fn note(&mut self, error: IphoneError) {
        *self = Self {
            error: Some(error),
            is_past_details: false,
        };
    }

    /// A request arrives. The list of the activities begins a sync, after the details: what failed
    /// before is tried again.
    pub fn follow(&mut self, method: &Method, path: &str) {
        let Some(error) = &self.error else { return };
        let is_of_details = error.step == Some(IphoneSyncStep::Details);
        match (method, path) {
            (&Method::GET, "/v1/details") if is_of_details => *self = Self::default(),
            (&Method::GET, "/v1/activities") => {
                if is_of_details && !self.is_past_details {
                    self.is_past_details = true;
                } else {
                    *self = Self::default();
                }
            }
            _ => {}
        }
    }
}

/// Whether an answer says that something went wrong. A `404` is none, except for an activity:
/// something waits for what it refers to, or a later iPhone app asks for more (ADR-0015).
fn is_failure(status: StatusCode, path: &str) -> bool {
    match status {
        StatusCode::NOT_FOUND => path.starts_with("/v1/activities/"),
        _ => status.is_client_error() || status.is_server_error(),
    }
}

/// The failure in the answer to a request, if it is one, and the answer to pass on.
pub async fn failure_in(
    method: &Method,
    path: &str,
    response: Response,
) -> (Option<IphoneError>, Response) {
    let status = response.status();
    let step = IphoneSyncStep::of(path);
    // What the iPhone tells about its sync is none of it.
    if path == SYNC_PATH || !is_failure(status, path) {
        return (None, response);
    }
    let (parts, body) = response.into_parts();
    let cause = parts.extensions.get::<Cause>().map(|c| c.0.clone());
    let body = to_bytes(body, LONGEST_ANSWER).await.unwrap_or_default();
    let error = IphoneError {
        step,
        path: format!("{method} {path}"),
        status: status.as_u16(),
        // A request that can't be read is answered before it gets to one of ours, with a plain text.
        message: cause.unwrap_or_else(|| String::from_utf8_lossy(&body).into_owned()),
        time: chrono::Utc::now().timestamp(),
    };
    (Some(error), Response::from_parts(parts, Body::from(body)))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_request_belongs_to_a_step() {
        use IphoneSyncStep::*;
        for (path, step) in [
            ("/v1/details", Some(Details)),
            ("/v1/activities", Some(Activities)),
            ("/v1/activities/healthkit/goals", Some(Activities)),
            ("/v1/captions", Some(Activities)),
            ("/v1/captions/file/a", Some(Activities)),
            ("/v1/entries/shoes", Some(Gear)),
            ("/v1/entries/bikes/1", Some(Gear)),
            ("/v1/gear", Some(Gear)),
            ("/v1/gear/file/a", Some(Gear)),
            ("/v1/goals", Some(Goals)),
            ("/v1/entries/goals/1", Some(Goals)),
            ("/v1/entries/plans", Some(Training)),
            ("/v1/entries/sessions/1", Some(Training)),
            ("/v1/segments", Some(Segments)),
            ("/v1/daily-values", Some(DailyValues)),
            ("/v1/entries/later", None),
        ] {
            assert_eq!(IphoneSyncStep::of(path), step, "{path}");
        }
    }
}
