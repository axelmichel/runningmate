//! The endpoints. Pairing needs the code, everything else the token the iPhone got by it.

use std::{sync::Arc, time::Instant};

use axum::{
    Extension, Json, Router,
    extract::{DefaultBodyLimit, Path, Query, Request, State},
    http::{StatusCode, header},
    middleware::{self, Next},
    response::{IntoResponse, Response},
    routing::{get, post, put},
};
use base64::{Engine, engine::general_purpose::STANDARD as BASE64};
use serde::{Deserialize, Serialize};

use super::{
    Shared,
    failure::{Cause, SYNC_PATH, failure_in},
    pairing::{Confirmed, VALID_FOR},
    progress::{IphoneSyncOutcome, Report},
    random_id,
    spake2::Message,
};
use crate::{
    commands::activities::remove_activity_files,
    db::{
        activities::{self, ActivityStamp},
        captions::{self, Caption, Changes as CaptionChanges},
        daily_values::{self, Received as ReceivedDays},
        details::{self, Changes as DetailChanges, Details},
        gear::{self, Choice, Chosen},
        goals::{self, Basis},
        route_segments::{self, HandedOver},
        sources::{self, Deletion, Origin},
        synced::{self, Entries, Received as ReceivedEntry},
    },
    error::{AppError, AppResult},
    importer::{self, ImportOutcome, Received, pending},
};

/// A pairing request is a name and a few keys.
const PAIRING_BODY: usize = 16 * 1024;
/// How far a sync is, or how it ended.
const SYNC_BODY: usize = 16 * 1024;
/// The details are a few numbers.
const DETAILS_BODY: usize = 16 * 1024;
/// A training plan with where it started from, or a goal with a long name.
const ENTRY_BODY: usize = 64 * 1024;
/// The steps per hour, sleep and values of ten years.
const DAILY_VALUES_BODY: usize = 8 * 1024 * 1024;
/// A day-long ride recorded every second stays well below.
const TCX_BODY: usize = 64 * 1024 * 1024;

type App = Arc<Shared>;

pub(super) fn router(shared: App) -> Router {
    let details = Router::new()
        .route("/v1/details", get(list_details).put(change_details))
        .layer(DefaultBodyLimit::max(DETAILS_BODY));
    let sync = Router::new()
        .route(SYNC_PATH, get(tell_wish).put(receive_report))
        .layer(DefaultBodyLimit::max(SYNC_BODY));
    let entries = Router::new()
        .route("/v1/entries/{kind}", get(list_entries))
        .route(
            "/v1/entries/{kind}/{id}",
            put(receive_entry).delete(delete_entry),
        )
        .layer(DefaultBodyLimit::max(ENTRY_BODY));
    let gear = Router::new()
        .route("/v1/gear", get(list_gear))
        .route("/v1/gear/{source}/{id}", put(receive_gear))
        .layer(DefaultBodyLimit::max(ENTRY_BODY));
    let daily_values = Router::new()
        .route(
            "/v1/daily-values",
            put(receive_daily_values).delete(delete_daily_values),
        )
        .layer(DefaultBodyLimit::max(DAILY_VALUES_BODY));
    let paired = Router::new()
        .route("/v1/activities", get(list))
        .route("/v1/goals", get(list_goals))
        .route("/v1/segments", get(list_segments))
        .route(
            "/v1/activities/{source}/{id}",
            get(fetch).put(accept).delete(delete),
        )
        .route("/v1/captions", get(list_captions))
        // A comment can be as long as the user likes.
        .route("/v1/captions/{source}/{id}", put(receive_caption))
        .layer(DefaultBodyLimit::max(TCX_BODY))
        .merge(details)
        .merge(entries)
        .merge(gear)
        .merge(daily_values)
        .merge(sync)
        .route_layer(middleware::from_fn_with_state(shared.clone(), authorize));
    let pairing = Router::new()
        .route("/v1/pairing", post(begin))
        .route("/v1/pairing/{id}", get(answer))
        .route("/v1/pairing/{id}/confirmation", post(confirm))
        .layer(DefaultBodyLimit::max(PAIRING_BODY));
    pairing.merge(paired).with_state(shared)
}

/// An error as `{"error": "…"}`.
struct ApiError {
    status: StatusCode,
    message: String,
    /// What only this Mac is to know of it.
    cause: Option<String>,
}

impl ApiError {
    fn new(status: StatusCode, message: impl Into<String>) -> Self {
        Self {
            status,
            message: message.into(),
            cause: None,
        }
    }
}

impl From<AppError> for ApiError {
    fn from(error: AppError) -> Self {
        match error {
            AppError::NotFound(_) => Self::new(StatusCode::NOT_FOUND, error.to_string()),
            AppError::Invalid(_) => Self::new(StatusCode::UNPROCESSABLE_ENTITY, error.to_string()),
            // The rest is the Mac's business, e.g. paths on its disk.
            other => {
                eprintln!("request of the iPhone failed: {other}");
                Self {
                    cause: Some(other.to_string()),
                    ..Self::new(StatusCode::INTERNAL_SERVER_ERROR, "internal error")
                }
            }
        }
    }
}

impl IntoResponse for ApiError {
    fn into_response(self) -> Response {
        let body = Json(serde_json::json!({ "error": self.message }));
        let cause = Cause(self.cause.unwrap_or(self.message));
        (self.status, Extension(cause), body).into_response()
    }
}

type ApiResult<T> = Result<T, ApiError>;

/// Runs `work` (database, files, keychain) off the async threads.
async fn blocking<T: Send + 'static>(
    shared: App,
    work: impl FnOnce(&Shared) -> ApiResult<T> + Send + 'static,
) -> ApiResult<T> {
    tokio::task::spawn_blocking(move || work(&shared))
        .await
        .unwrap_or_else(|_| {
            Err(ApiError::new(
                StatusCode::INTERNAL_SERVER_ERROR,
                "internal error",
            ))
        })
}

/// Lets only the paired iPhone through, before its request is read, and notes if that fails.
async fn authorize(State(shared): State<App>, request: Request, next: Next) -> Response {
    let token = request
        .headers()
        .get(header::AUTHORIZATION)
        .and_then(|value| value.to_str().ok())
        .and_then(|value| value.strip_prefix("Bearer "))
        .and_then(|token| BASE64.decode(token).ok());
    let known = blocking(shared.clone(), move |shared| {
        Ok(match token {
            Some(token) => shared.knows(&token)?,
            None => false,
        })
    })
    .await;
    match known {
        Ok(true) => noting_failure(&shared, request, next).await,
        Ok(false) => ApiError::new(StatusCode::UNAUTHORIZED, "not paired").into_response(),
        Err(e) => e.into_response(),
    }
}

/// Answers a request of the paired iPhone and keeps for the status whether that failed.
async fn noting_failure(shared: &Shared, request: Request, next: Next) -> Response {
    let method = request.method().clone();
    let path = request.uri().path().to_owned();
    // The secrets were read just now, so this doesn't wait for the keychain.
    if let Ok(mut state) = shared.state() {
        state.failure.follow(&method, &path);
        state.sync.heard(Instant::now());
    }
    let (error, response) = failure_in(&method, &path, next.run(request).await).await;
    if let Some(error) = error
        && let Ok(mut state) = shared.state()
        // It can have been disconnected meanwhile.
        && state.is_paired()
    {
        state.failure.note(error);
    }
    response
}

#[derive(Deserialize)]
struct Begin {
    /// Name of the iPhone, shown on the Mac.
    device: String,
    /// SPAKE2 messages, Base64, one per try.
    messages: Vec<String>,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct Begun {
    id: String,
    /// Seconds.
    expires_in: u64,
}

fn message(text: &str) -> ApiResult<Message> {
    BASE64
        .decode(text)
        .ok()
        .and_then(|bytes| bytes.try_into().ok())
        .ok_or_else(|| ApiError::new(StatusCode::UNPROCESSABLE_ENTITY, "invalid message"))
}

async fn begin(
    State(shared): State<App>,
    Json(body): Json<Begin>,
) -> ApiResult<(StatusCode, Json<Begun>)> {
    blocking(shared, move |shared| {
        if shared.is_paired()? {
            return Err(ApiError::new(
                StatusCode::CONFLICT,
                "another iPhone is paired",
            ));
        }
        let messages = body
            .messages
            .iter()
            .map(|m| message(m))
            .collect::<ApiResult<_>>()?;
        let id = random_id()?;
        shared
            .state()?
            .pairing
            .begin(id.clone(), &body.device, messages, Instant::now())?;
        Ok((
            StatusCode::CREATED,
            Json(Begun {
                id,
                expires_in: VALID_FOR.as_secs(),
            }),
        ))
    })
    .await
}

/// A request that expired, was used or given up is gone for good.
fn or_gone(error: AppError) -> ApiError {
    match error {
        AppError::NotFound(_) => ApiError::new(StatusCode::GONE, "code no longer valid"),
        other => other.into(),
    }
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase", tag = "state")]
enum AnswerBody {
    /// No code was entered yet.
    Waiting,
    Answered {
        message: String,
        confirmation: String,
    },
}

async fn answer(State(shared): State<App>, Path(id): Path<String>) -> ApiResult<Json<AnswerBody>> {
    blocking(shared, move |shared| {
        let answer = shared
            .state()?
            .pairing
            .answer(&id, Instant::now())
            .map_err(or_gone)?;
        Ok(Json(match answer {
            None => AnswerBody::Waiting,
            Some(answer) => AnswerBody::Answered {
                message: BASE64.encode(answer.message),
                confirmation: BASE64.encode(answer.confirmation),
            },
        }))
    })
    .await
}

#[derive(Deserialize)]
struct Confirmation {
    confirmation: String,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct WrongCode {
    error: &'static str,
    tries_left: usize,
}

async fn confirm(
    State(shared): State<App>,
    Path(id): Path<String>,
    Json(body): Json<Confirmation>,
) -> ApiResult<Response> {
    blocking(shared, move |shared| {
        // Anything that isn't Base64 is as wrong as another key.
        let confirmation = BASE64.decode(body.confirmation).unwrap_or_default();
        Ok(match shared.confirm(&id, &confirmation).map_err(or_gone)? {
            Confirmed::Paired(..) => StatusCode::NO_CONTENT.into_response(),
            Confirmed::WrongCode(tries_left) => (
                StatusCode::FORBIDDEN,
                Json(WrongCode {
                    error: "wrong code",
                    tries_left,
                }),
            )
                .into_response(),
        })
    })
    .await
}

#[derive(Deserialize)]
struct Since {
    /// Unix seconds, inclusive; everything without one.
    #[serde(default)]
    since: i64,
}

#[derive(Serialize)]
struct Changes {
    /// `since` for the next request (Unix seconds, the Mac's clock).
    until: i64,
    activities: Vec<ActivityStamp>,
    deleted: Vec<Deletion>,
}

async fn list(
    State(shared): State<App>,
    Query(Since { since }): Query<Since>,
) -> ApiResult<Json<Changes>> {
    blocking(shared, move |shared| {
        let conn = shared.host.db().conn()?;
        Ok(Json(Changes {
            until: chrono::Utc::now().timestamp(),
            activities: activities::changed_since(&conn, since)?,
            deleted: sources::deleted_since(&conn, since)?,
        }))
    })
    .await
}

async fn fetch(
    State(shared): State<App>,
    Path((source, id)): Path<(String, String)>,
) -> ApiResult<Response> {
    blocking(shared, move |shared| {
        let conn = shared.host.db().conn()?;
        let activity = sources::by_origin(&conn, &Origin::from_iphone(&source, &id))?
            .ok_or_else(|| AppError::NotFound("activity".into()))?;
        let imports = shared.host.data_dir().join("imports");
        let xml = importer::archived_tcx(&conn, activity, &imports)?;
        let tcx = [(header::CONTENT_TYPE, "application/vnd.garmin.tcx+xml")];
        Ok((tcx, xml).into_response())
    })
    .await
}

#[derive(Deserialize)]
struct Changed {
    /// When the activity last changed on the iPhone, Unix seconds.
    changed: i64,
}

/// What became of an activity the iPhone sent.
#[derive(Serialize)]
#[serde(rename_all = "camelCase", tag = "status")]
enum Accepted {
    Imported,
    /// The iPhone's version was newer and took the place of the Mac's.
    Replaced,
    /// The Mac has it already, and not an older version.
    Unchanged,
    /// The Mac has the same activity from another source and keeps that one.
    Similar {
        source: String,
        id: String,
    },
    /// Without GPS; waits on the Mac for its route to be drawn.
    NeedsRoute,
    /// Deleted on the Mac before, not taken again.
    Deleted,
}

async fn accept(
    State(shared): State<App>,
    Path((source, id)): Path<(String, String)>,
    Query(Changed { changed }): Query<Changed>,
    xml: String,
) -> ApiResult<Json<Accepted>> {
    blocking(shared, move |shared| {
        let origin = Origin::from_iphone(&source, &id);
        let host = &shared.host;
        let imports = host.data_dir().join("imports");
        let language = host.language();
        let (received, weather) = {
            let mut conn = host.db().conn()?;
            importer::receive(&mut conn, &origin, &xml, changed, &imports, &language)?
        };
        Ok(Json(match received {
            Received::Unchanged => Accepted::Unchanged,
            Received::Replaced { activity_id } => {
                host.replaced(activity_id, weather);
                Accepted::Replaced
            }
            Received::New(outcome) => match outcome {
                ImportOutcome::Imported { activity_id } => {
                    host.imported(activity_id, weather);
                    Accepted::Imported
                }
                ImportOutcome::Similar { activity_id }
                | ImportOutcome::Duplicate { activity_id } => similar(shared, activity_id)?,
                ImportOutcome::NeedsRoute { .. } => Accepted::NeedsRoute,
                ImportOutcome::Deleted => Accepted::Deleted,
                ImportOutcome::Failed { error } => return Err(AppError::Invalid(error).into()),
            },
        }))
    })
    .await
}

fn similar(shared: &Shared, activity_id: i64) -> AppResult<Accepted> {
    let origin = sources::origin(&*shared.host.db().conn()?, activity_id)?;
    let (source, id) = origin.map_or_else(Default::default, |o| (o.source, o.id));
    Ok(Accepted::Similar {
        source,
        id: id.unwrap_or_default(),
    })
}

#[derive(Deserialize)]
struct Start {
    /// Start of the recording, Unix seconds.
    start: i64,
}

/// Deletes an activity deleted on the iPhone, whatever changed here since. One the Mac doesn't
/// have is remembered, so no other way brings it back.
async fn delete(
    State(shared): State<App>,
    Path((source, id)): Path<(String, String)>,
    Query(Start { start }): Query<Start>,
) -> ApiResult<StatusCode> {
    blocking(shared, move |shared| {
        let origin = Origin::from_iphone(&source, &id);
        let data_dir = shared.host.data_dir();
        let mut conn = shared.host.db().conn()?;
        if let Some(activity) = sources::known_as(&conn, &origin, start)? {
            let files = activities::delete(&mut conn, activity)?;
            drop(conn);
            remove_activity_files(&files, data_dir)?;
        } else if !sources::was_deleted(&conn, &origin, start)? {
            sources::remember_deleted_elsewhere(&conn, &origin, start)?;
            // It may be waiting for its route.
            pending::discard_origin(&data_dir.join("imports"), &origin, start)?;
        }
        Ok(StatusCode::NO_CONTENT)
    })
    .await
}

/// The user's details with the time of their last change.
async fn list_details(State(shared): State<App>) -> ApiResult<Json<Details>> {
    blocking(shared, move |shared| {
        Ok(Json(details::read(&*shared.host.db().conn()?)?))
    })
    .await
}

/// Stores the details in which the iPhone's side counts.
async fn change_details(
    State(shared): State<App>,
    Json(changes): Json<DetailChanges>,
) -> ApiResult<StatusCode> {
    blocking(shared, move |shared| {
        details::apply(&mut *shared.host.db().conn()?, &changes)?;
        Ok(StatusCode::NO_CONTENT)
    })
    .await
}

/// The goals with the activities their progress is calculated from.
async fn list_goals(State(shared): State<App>) -> ApiResult<Json<Basis>> {
    blocking(shared, move |shared| {
        Ok(Json(goals::basis(&*shared.host.db().conn()?)?))
    })
    .await
}

#[derive(Serialize)]
struct Segments {
    segments: Vec<HandedOver>,
}

/// The segments with every pass; they are kept on the Mac only (ADR-0015).
async fn list_segments(State(shared): State<App>) -> ApiResult<Json<Segments>> {
    blocking(shared, move |shared| {
        let segments = route_segments::hand_over(&*shared.host.db().conn()?)?;
        Ok(Json(Segments { segments }))
    })
    .await
}

#[derive(Serialize)]
struct SyncWish {
    wanted: bool,
}

/// Tells the iPhone whether the user asked for a sync on the Mac (ADR-0023).
async fn tell_wish(State(shared): State<App>) -> ApiResult<Json<SyncWish>> {
    blocking(shared, move |shared| {
        let wanted = shared.state()?.sync.tell_wish();
        Ok(Json(SyncWish { wanted }))
    })
    .await
}

/// Takes how far the sync of the iPhone is, or how it ended (ADR-0017).
async fn receive_report(
    State(shared): State<App>,
    Json(report): Json<Report>,
) -> ApiResult<StatusCode> {
    blocking(shared, move |shared| {
        let has_synced = matches!(
            &report,
            Report::Finished(result) if result.outcome != IphoneSyncOutcome::Interrupted
        );
        let running = {
            let mut state = shared.state()?;
            let now = Instant::now();
            if !state.take_report(report, now) {
                return Err(ApiError::new(StatusCode::UNAUTHORIZED, "not paired"));
            }
            state.sync.running(now).cloned()
        };
        if has_synced && let Err(e) = shared.store.set_last_sync(chrono::Utc::now().timestamp()) {
            // Only the time shown on the Mac is older then.
            eprintln!("noting the sync of the iPhone failed: {e}");
        }
        shared.host.syncing(running.as_ref());
        Ok(StatusCode::NO_CONTENT)
    })
    .await
}

/// Everything of a kind that is kept on both, and what was deleted (ADR-0015).
async fn list_entries(
    State(shared): State<App>,
    Path(kind): Path<String>,
) -> ApiResult<Json<Entries>> {
    blocking(shared, move |shared| {
        let kind = synced::kind(&kind)?;
        Ok(Json(synced::list(&*shared.host.db().conn()?, kind)?))
    })
    .await
}

/// Takes an entry that was made or changed on the iPhone.
async fn receive_entry(
    State(shared): State<App>,
    Path((kind, id)): Path<(String, String)>,
    Json(entry): Json<ReceivedEntry>,
) -> ApiResult<StatusCode> {
    blocking(shared, move |shared| {
        let kind = synced::kind(&kind)?;
        synced::receive(&*shared.host.db().conn()?, kind, &id, entry)?;
        Ok(StatusCode::NO_CONTENT)
    })
    .await
}

/// Deletes an entry that was deleted on the iPhone.
async fn delete_entry(
    State(shared): State<App>,
    Path((kind, id)): Path<(String, String)>,
) -> ApiResult<StatusCode> {
    blocking(shared, move |shared| {
        let kind = synced::kind(&kind)?;
        synced::delete(&*shared.host.db().conn()?, kind, &id)?;
        Ok(StatusCode::NO_CONTENT)
    })
    .await
}

#[derive(Serialize)]
struct Choices {
    choices: Vec<Choice>,
}

/// Which shoe or bike was chosen for which activity (ADR-0015).
async fn list_gear(State(shared): State<App>) -> ApiResult<Json<Choices>> {
    blocking(shared, move |shared| {
        let choices = gear::choices(&*shared.host.db().conn()?)?;
        Ok(Json(Choices { choices }))
    })
    .await
}

/// Takes the choice made on the iPhone for an activity.
async fn receive_gear(
    State(shared): State<App>,
    Path((source, id)): Path<(String, String)>,
    Json(chosen): Json<Chosen>,
) -> ApiResult<StatusCode> {
    blocking(shared, move |shared| {
        let origin = Origin::from_iphone(&source, &id);
        gear::receive(&*shared.host.db().conn()?, &origin, &chosen)?;
        Ok(StatusCode::NO_CONTENT)
    })
    .await
}

#[derive(Serialize)]
struct Captions {
    captions: Vec<Caption>,
}

/// The titles, comments and effect scores the user gave the activities (ADR-0018, ADR-0022).
async fn list_captions(State(shared): State<App>) -> ApiResult<Json<Captions>> {
    blocking(shared, move |shared| {
        let captions = captions::list(&*shared.host.db().conn()?)?;
        Ok(Json(Captions { captions }))
    })
    .await
}

/// Takes the title, comment and effect score changed on the iPhone.
async fn receive_caption(
    State(shared): State<App>,
    Path((source, id)): Path<(String, String)>,
    Json(changes): Json<CaptionChanges>,
) -> ApiResult<StatusCode> {
    blocking(shared, move |shared| {
        let origin = Origin::from_iphone(&source, &id);
        let language = shared.host.language();
        captions::receive(&*shared.host.db().conn()?, &origin, changes, &language)?;
        Ok(StatusCode::NO_CONTENT)
    })
    .await
}

/// Takes the values of some days, which the user agreed to on the iPhone (ADR-0016). Each takes the
/// place of what was there of that day.
async fn receive_daily_values(
    State(shared): State<App>,
    Json(days): Json<ReceivedDays>,
) -> ApiResult<StatusCode> {
    blocking(shared, move |shared| {
        daily_values::receive(&mut *shared.host.db().conn()?, &days)?;
        Ok(StatusCode::NO_CONTENT)
    })
    .await
}

/// Deletes all daily values, as the user no longer wants them here.
async fn delete_daily_values(State(shared): State<App>) -> ApiResult<StatusCode> {
    blocking(shared, move |shared| {
        daily_values::delete(&mut *shared.host.db().conn()?)?;
        Ok(StatusCode::NO_CONTENT)
    })
    .await
}
