//! The whole service as an iPhone sees it: real TLS on the loopback interface, with a fake
//! keychain and announcement and a temporary data folder.

use std::sync::atomic::{AtomicBool, Ordering};

use base64::{Engine, engine::general_purpose::STANDARD as BASE64};
use reqwest::{Method, RequestBuilder, Response, StatusCode, tls::TlsInfo};
use serde_json::{Value, json};
use tempfile::TempDir;

use super::{
    failure::IphoneSyncStep,
    pairing::{MAX_TRIES, fingerprint, iphone::Phone},
    progress::{IphoneDailyValues, IphoneSyncCounts, IphoneSyncOutcome, SILENCE},
    *,
};
use crate::{
    analysis,
    db::{
        activities::{self, ActivityUpdate, tests::insert_activity},
        connectors::{self, Direction},
        daily_values::{self, KnownSteps},
        goals::{self, GoalInput},
        route_segments,
        sources::{self, Origin},
        training,
        users::{self, EquipmentKind},
    },
    importer::{self, archive, segment_match},
};

const CODE: &str = "482913";
const RUN: &str = include_str!("../../tests/fixtures/synthetic_run.tcx");

#[derive(Clone)]
struct TestHost(Arc<HostData>);

struct HostData {
    db: Db,
    dir: TempDir,
    seen: Mutex<Vec<(&'static str, i64)>>,
    /// How far the sync was with each report, `None` at its end.
    progress: Mutex<Vec<Option<(IphoneSyncStep, u32)>>>,
}

impl Host for TestHost {
    fn db(&self) -> &Db {
        &self.0.db
    }
    fn data_dir(&self) -> &Path {
        self.0.dir.path()
    }
    fn language(&self) -> String {
        "en".into()
    }
    fn imported(&self, activity_id: i64, weather: Option<WeatherPoint>) {
        assert!(weather.is_some());
        self.0.seen.lock().unwrap().push(("imported", activity_id));
    }
    fn replaced(&self, activity_id: i64, weather: Option<WeatherPoint>) {
        assert!(weather.is_some());
        self.0.seen.lock().unwrap().push(("replaced", activity_id));
    }
    fn syncing(&self, progress: Option<&IphoneSyncProgress>) {
        let told = progress.map(|p| (p.phase, p.done));
        self.0.progress.lock().unwrap().push(told);
    }
}

#[derive(Clone, Default)]
struct MemoryStore {
    on: Arc<AtomicBool>,
    secrets: Arc<Mutex<Option<Secrets>>>,
    last_sync: Arc<Mutex<Option<i64>>>,
    port: Arc<Mutex<Option<u16>>>,
    broken: Arc<AtomicBool>,
}

impl Store for MemoryStore {
    fn switched_on(&self) -> AppResult<bool> {
        Ok(self.on.load(Ordering::SeqCst))
    }
    fn switch(&self, on: bool) -> AppResult<()> {
        self.on.store(on, Ordering::SeqCst);
        Ok(())
    }
    fn secrets(&self) -> AppResult<Option<Secrets>> {
        Ok(self.secrets.lock().unwrap().clone())
    }
    fn save(&self, secrets: &Secrets) -> AppResult<()> {
        if self.broken.load(Ordering::SeqCst) {
            return Err(AppError::Invalid("keychain: locked".into()));
        }
        *self.secrets.lock().unwrap() = Some(secrets.clone());
        Ok(())
    }
    fn last_sync(&self) -> AppResult<Option<i64>> {
        Ok(*self.last_sync.lock().unwrap())
    }
    fn set_last_sync(&self, time: i64) -> AppResult<()> {
        if self.broken.load(Ordering::SeqCst) {
            return Err(AppError::Invalid("sync.json: read-only".into()));
        }
        *self.last_sync.lock().unwrap() = Some(time);
        Ok(())
    }
    fn port(&self) -> AppResult<Option<u16>> {
        Ok(*self.port.lock().unwrap())
    }
    fn set_port(&self, port: u16) -> AppResult<()> {
        *self.port.lock().unwrap() = Some(port);
        Ok(())
    }
}

/// The announced port and ID, while announced.
#[derive(Clone, Default)]
struct FakeAnnouncer {
    current: Arc<Mutex<Option<(u16, String)>>>,
    broken: Arc<AtomicBool>,
}

struct Withdraw(FakeAnnouncer);

impl Drop for Withdraw {
    fn drop(&mut self) {
        *self.0.current.lock().unwrap() = None;
    }
}

impl Announce for FakeAnnouncer {
    fn announce(&self, port: u16, id: &str) -> AppResult<Box<dyn Send>> {
        *self.current.lock().unwrap() = Some((port, id.into()));
        if self.broken.load(Ordering::SeqCst) {
            return Err(AppError::Invalid("Bonjour: no network".into()));
        }
        Ok(Box::new(Withdraw(self.clone())))
    }
}

struct Mac {
    service: Service,
    host: TestHost,
    store: MemoryStore,
    announcer: FakeAnnouncer,
}

impl Mac {
    fn new() -> Self {
        let host = TestHost(Arc::new(HostData {
            db: Db::open_in_memory().unwrap(),
            dir: tempfile::tempdir().unwrap(),
            seen: Mutex::default(),
            progress: Mutex::default(),
        }));
        Self::started_with(host, MemoryStore::default())
    }

    fn started_with(host: TestHost, store: MemoryStore) -> Self {
        let announcer = FakeAnnouncer::default();
        let service = Service::with(
            host.clone(),
            store.clone(),
            announcer.clone(),
            (Ipv4Addr::LOCALHOST, 0).into(),
        );
        Self {
            service,
            host,
            store,
            announcer,
        }
    }

    fn switched_on() -> Self {
        let mac = Self::new();
        mac.service.switch(true).unwrap();
        mac
    }

    fn port(&self) -> u16 {
        self.announcer.current.lock().unwrap().as_ref().unwrap().0
    }

    fn seen(&self) -> Vec<(&'static str, i64)> {
        std::mem::take(&mut self.host.0.seen.lock().unwrap())
    }

    fn archive(&self, file_id: &str) -> std::path::PathBuf {
        archive::archive_path(&self.host.data_dir().join("imports"), file_id)
    }

    fn request(&self) -> IphoneRequest {
        self.service.status().unwrap().request.unwrap()
    }
}

struct Iphone {
    http: reqwest::Client,
    port: u16,
    token: Option<String>,
}

impl Iphone {
    fn near(mac: &Mac) -> Self {
        let http = reqwest::Client::builder()
            .no_proxy()
            .danger_accept_invalid_certs(true)
            .tls_info(true)
            .build()
            .unwrap();
        Self {
            http,
            port: mac.port(),
            token: None,
        }
    }

    /// An iPhone paired with the right code.
    async fn paired(mac: &Mac) -> Self {
        let mut iphone = Self::near(mac);
        let (mut phone, id) = iphone.show(CODE).await;
        mac.service.enter_code(&id, CODE).unwrap();
        assert_eq!(
            iphone.confirm(&mut phone, &id).await.status(),
            StatusCode::NO_CONTENT
        );
        iphone
    }

    fn send(&self, method: Method, path: &str) -> RequestBuilder {
        let request = self
            .http
            .request(method, format!("https://127.0.0.1:{}{path}", self.port));
        match &self.token {
            Some(token) => request.bearer_auth(token),
            None => request,
        }
    }

    async fn get(&self, path: &str) -> Response {
        self.send(Method::GET, path).send().await.unwrap()
    }

    async fn certificate(&self) -> [u8; 32] {
        let response = self.get("/v1/pairing/none").await;
        let tls = response.extensions().get::<TlsInfo>().unwrap();
        fingerprint(tls.peer_certificate().unwrap())
    }

    async fn ask(&self, phone: &Phone) -> Response {
        let messages: Vec<_> = phone.messages.iter().map(|m| BASE64.encode(m)).collect();
        self.send(Method::POST, "/v1/pairing")
            .json(&json!({ "device": "Test phone", "messages": messages }))
            .send()
            .await
            .unwrap()
    }

    /// Shows `code` and asks to be paired; returns the request's ID too.
    async fn show(&self, code: &str) -> (Phone, String) {
        let phone = Phone::showing(code, &self.certificate().await);
        let response = self.ask(&phone).await;
        assert_eq!(response.status(), StatusCode::CREATED);
        let body: Value = response.json().await.unwrap();
        assert_eq!(body["expiresIn"], 300);
        (phone, body["id"].as_str().unwrap().into())
    }

    /// Answers the code entered on the Mac, keeping the token.
    async fn confirm(&mut self, phone: &mut Phone, id: &str) -> Response {
        let body: Value = self
            .get(&format!("/v1/pairing/{id}"))
            .await
            .json()
            .await
            .unwrap();
        assert_eq!(body["state"], "answered");
        let message = BASE64.decode(body["message"].as_str().unwrap()).unwrap();
        let keys = phone.keys(&message.try_into().unwrap());
        self.token = Some(BASE64.encode(keys.token));
        self.send(Method::POST, &format!("/v1/pairing/{id}/confirmation"))
            .json(&json!({ "confirmation": BASE64.encode(keys.iphone_confirmation) }))
            .send()
            .await
            .unwrap()
    }

    async fn changes(&self, since: i64) -> Value {
        let response = self.get(&format!("/v1/activities?since={since}")).await;
        assert_eq!(response.status(), StatusCode::OK);
        response.json().await.unwrap()
    }

    async fn put(&self, name: &str, changed: i64, xml: &str) -> Response {
        self.send(
            Method::PUT,
            &format!("/v1/activities/{name}?changed={changed}"),
        )
        .body(xml.to_string())
        .send()
        .await
        .unwrap()
    }

    async fn put_status(&self, name: &str, changed: i64, xml: &str) -> Value {
        let response = self.put(name, changed, xml).await;
        assert_eq!(response.status(), StatusCode::OK);
        response.json().await.unwrap()
    }

    async fn delete(&self, name: &str, start: i64) -> StatusCode {
        self.send(
            Method::DELETE,
            &format!("/v1/activities/{name}?start={start}"),
        )
        .send()
        .await
        .unwrap()
        .status()
    }
}

/// Start of the fixture, Unix seconds.
fn run_start() -> i64 {
    let time = RUN.split("<Time>").nth(1).unwrap();
    chrono::DateTime::parse_from_rfc3339(time.split("</Time>").next().unwrap())
        .unwrap()
        .timestamp()
}

fn now() -> i64 {
    chrono::Utc::now().timestamp()
}

fn count(conn: &rusqlite::Connection, table: &str) -> i64 {
    conn.query_row(&format!("SELECT COUNT(*) FROM {table}"), [], |r| r.get(0))
        .unwrap()
}

#[tokio::test]
async fn runs_and_is_announced_only_while_switched_on() {
    let mac = Mac::new();
    mac.service.resume().unwrap();
    assert!(!mac.service.status().unwrap().on);
    assert_eq!(*mac.announcer.current.lock().unwrap(), None);

    mac.service.switch(true).unwrap();
    assert!(mac.service.status().unwrap().on);
    let port = mac.port();
    mac.service.switch(true).unwrap();
    assert_eq!(mac.port(), port);
    let iphone = Iphone::near(&mac);
    iphone.show(CODE).await;
    assert_eq!(mac.request().name, "Test phone");

    mac.service.switch(false).unwrap();
    assert_eq!(
        mac.service.status().unwrap(),
        IphoneStatus {
            on: false,
            paired: None,
            connected: false,
            sync_wanted: false,
            request: None,
            failure: None,
            last_error: None,
            syncing: None,
            last_result: None
        }
    );
    assert_eq!(*mac.announcer.current.lock().unwrap(), None);
    // The listener is closed by the server's task.
    let mut closed = false;
    for _ in 0..100 {
        closed = tokio::net::TcpStream::connect((Ipv4Addr::LOCALHOST, port))
            .await
            .is_err();
        if closed {
            break;
        }
        tokio::time::sleep(std::time::Duration::from_millis(20)).await;
    }
    assert!(closed);
}

#[tokio::test]
async fn stays_off_when_it_cannot_be_announced() {
    let mac = Mac::new();
    mac.announcer.broken.store(true, Ordering::SeqCst);
    assert!(mac.service.switch(true).is_err());
    assert!(!mac.service.status().unwrap().on);
    assert!(!mac.store.switched_on().unwrap());
}

#[tokio::test]
async fn a_paired_iphone_stays_paired_after_a_restart() {
    let mac = Mac::switched_on();
    let mut iphone = Iphone::paired(&mac).await;
    let certificate = iphone.certificate().await;
    let id = mac.announcer.current.lock().unwrap().clone().unwrap().1;
    assert!(certificate.starts_with(&[u8::from_str_radix(&id[..2], 16).unwrap()]));
    let paired = mac.service.status().unwrap().paired.unwrap();
    assert_eq!(paired.name, "Test phone");
    assert!((paired.paired_at - now()).abs() < 60);
    // Only a hash of the token is kept.
    let stored = serde_json::to_string(&mac.store.secrets().unwrap().unwrap()).unwrap();
    assert!(!stored.contains(iphone.token.as_deref().unwrap()));

    let again = Mac::started_with(mac.host.clone(), mac.store.clone());
    again.service.resume().unwrap();
    iphone.port = again.port();
    assert_eq!(iphone.certificate().await, certificate);
    assert_eq!(again.service.status().unwrap().paired, Some(paired));
    iphone.changes(0).await;
}

#[tokio::test]
async fn speaks_only_the_current_tls() {
    let mac = Mac::switched_on();
    let url = |scheme| format!("{scheme}://127.0.0.1:{}/v1/activities", mac.port());
    let client = || {
        reqwest::Client::builder()
            .no_proxy()
            .danger_accept_invalid_certs(true)
    };
    let current = client().build().unwrap();
    let old = client()
        .tls_version_max(reqwest::tls::Version::TLS_1_2)
        .build()
        .unwrap();
    assert!(current.get(url("https")).send().await.is_ok());
    assert!(old.get(url("https")).send().await.is_err());
    assert!(current.get(url("http")).send().await.is_err());
}

#[tokio::test]
async fn devices_without_the_code_are_rejected() {
    let mac = Mac::switched_on();
    let mut stranger = Iphone::near(&mac);
    let start = run_start();
    for token in [None, Some("x".into()), Some(BASE64.encode([0; 32]))] {
        stranger.token = token;
        for (method, path) in [
            (Method::GET, "/v1/activities".to_string()),
            (Method::GET, "/v1/activities/healthkit/A1".into()),
            (Method::PUT, "/v1/activities/healthkit/A1?changed=1".into()),
            (
                Method::DELETE,
                format!("/v1/activities/healthkit/A1?start={start}"),
            ),
            (Method::GET, "/v1/details".into()),
            (Method::PUT, "/v1/details".into()),
            (Method::GET, "/v1/goals".into()),
            (Method::PUT, "/v1/daily-values".into()),
            (Method::DELETE, "/v1/daily-values".into()),
            (Method::GET, "/v1/entries/goals".into()),
            (Method::PUT, "/v1/entries/goals/a1".into()),
            (Method::DELETE, "/v1/entries/goals/a1".into()),
            (Method::GET, "/v1/gear".into()),
            (Method::GET, "/v1/captions".into()),
            (Method::PUT, "/v1/captions/healthkit/A1".into()),
            (Method::GET, "/v1/segments".into()),
            (Method::PUT, "/v1/gear/healthkit/A1".into()),
        ] {
            let response = stranger.send(method, &path).body(RUN).send().await.unwrap();
            assert_eq!(response.status(), StatusCode::UNAUTHORIZED, "{path}");
        }
    }
    assert_eq!(count(&mac.host.db().conn().unwrap(), "activities"), 0);
    assert_eq!(count(&mac.host.db().conn().unwrap(), "deleted_sources"), 0);
    assert_eq!(count(&mac.host.db().conn().unwrap(), "deleted_entries"), 0);

    // Asks without knowing what the user will enter.
    let (mut phone, id) = stranger.show("111111").await;
    mac.service.enter_code(&id, CODE).unwrap();
    let response = stranger.confirm(&mut phone, &id).await;
    assert_eq!(response.status(), StatusCode::FORBIDDEN);
    assert_eq!(
        stranger.get("/v1/activities").await.status(),
        StatusCode::UNAUTHORIZED
    );
    assert_eq!(mac.service.status().unwrap().paired, None);
}

#[tokio::test]
async fn a_wrong_code_can_be_entered_again_until_the_tries_are_used_up() {
    let mac = Mac::switched_on();
    let mut iphone = Iphone::near(&mac);
    let (mut phone, id) = iphone.show(CODE).await;
    assert!(!mac.request().wrong_code);
    for left in (0..MAX_TRIES).rev() {
        assert_eq!(mac.request().tries_left, left + 1);
        mac.service.enter_code(&id, "000000").unwrap();
        assert!(mac.request().checking);
        let response = iphone.confirm(&mut phone, &id).await;
        assert_eq!(response.status(), StatusCode::FORBIDDEN);
        let body: Value = response.json().await.unwrap();
        assert_eq!(body["triesLeft"], left);
        if left > 0 {
            assert!(mac.request().wrong_code);
        }
    }
    let status = mac.service.status().unwrap();
    assert_eq!(status.request, None);
    assert_eq!(status.failure, Some(IphoneFailure::TooManyTries));
    // The right code comes too late.
    assert!(mac.service.enter_code(&id, CODE).is_err());
    assert_eq!(
        iphone.get(&format!("/v1/pairing/{id}")).await.status(),
        StatusCode::GONE
    );
}

#[tokio::test]
async fn a_used_code_is_rejected() {
    let mac = Mac::switched_on();
    let mut iphone = Iphone::near(&mac);
    let (mut phone, id) = iphone.show(CODE).await;
    let waiting: Value = iphone
        .get(&format!("/v1/pairing/{id}"))
        .await
        .json()
        .await
        .unwrap();
    assert_eq!(waiting, json!({ "state": "waiting" }));
    mac.service.enter_code(&id, CODE).unwrap();
    iphone.confirm(&mut phone, &id).await;

    let response = iphone
        .send(Method::POST, &format!("/v1/pairing/{id}/confirmation"))
        .json(&json!({ "confirmation": "" }))
        .send()
        .await
        .unwrap();
    assert_eq!(response.status(), StatusCode::GONE);
    // A second device can't pair at all until the first is disconnected.
    let other = Iphone::near(&mac);
    let phone = Phone::showing(CODE, &other.certificate().await);
    assert_eq!(other.ask(&phone).await.status(), StatusCode::CONFLICT);
    assert_eq!(mac.service.status().unwrap().request, None);
}

#[tokio::test]
async fn an_expired_code_is_rejected() {
    let mac = Mac::switched_on();
    let mut iphone = Iphone::near(&mac);
    // Asked five minutes ago.
    let past = Instant::now() - pairing::VALID_FOR;
    let mut phone = Phone::showing(CODE, &iphone.certificate().await);
    let begin = |at| {
        let messages = phone.messages.clone();
        let mut state = mac.service.shared.state().unwrap();
        state
            .pairing
            .begin("old".into(), "Test phone", messages, at)
            .unwrap();
    };
    begin(past);
    assert!(mac.service.enter_code("old", CODE).is_err());
    assert_eq!(
        iphone.get("/v1/pairing/old").await.status(),
        StatusCode::GONE
    );
    let status = mac.service.status().unwrap();
    assert_eq!(status.failure, Some(IphoneFailure::Expired));

    begin(Instant::now());
    mac.service.enter_code("old", CODE).unwrap();
    assert_eq!(
        iphone.confirm(&mut phone, "old").await.status(),
        StatusCode::NO_CONTENT
    );
}

#[tokio::test]
async fn is_not_paired_when_that_cannot_be_stored() {
    let mac = Mac::switched_on();
    let mut iphone = Iphone::near(&mac);
    let (mut phone, id) = iphone.show(CODE).await;
    mac.service.enter_code(&id, CODE).unwrap();
    mac.store.broken.store(true, Ordering::SeqCst);
    let response = iphone.confirm(&mut phone, &id).await;
    assert_eq!(response.status(), StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(mac.service.status().unwrap().paired, None);
    assert_eq!(
        iphone.get("/v1/activities").await.status(),
        StatusCode::UNAUTHORIZED
    );
}

#[tokio::test]
async fn disconnecting_locks_the_iphone_out() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    iphone.changes(0).await;
    mac.service.disconnect(false).unwrap();
    assert_eq!(mac.service.status().unwrap().paired, None);
    assert!(mac.store.secrets().unwrap().unwrap().device.is_none());
    assert_eq!(
        iphone.get("/v1/activities").await.status(),
        StatusCode::UNAUTHORIZED
    );
    // Another one can be paired now.
    Iphone::paired(&mac).await;
}

fn running(id: &str, phase: &str, done: u32, total: u32) -> Value {
    json!({ "id": id, "phase": phase, "done": done, "total": total, "startedAt": 1_790_000_000 })
}

fn finished(id: &str, outcome: &str) -> Value {
    json!({
        "id": id,
        "finishedAt": 1_790_000_060,
        "outcome": outcome,
        "counts": { "sent": 12, "received": 3, "deleted": 1, "failed": 0 },
        "dailyValues": "sent",
        "days": 366,
    })
}

impl Iphone {
    /// Tells how far its sync is, or how it ended.
    async fn tell(&self, body: &Value) -> StatusCode {
        let request = self.send(Method::PUT, "/v1/sync").json(body);
        request.send().await.unwrap().status()
    }

    async fn report(&self, body: &Value) {
        assert_eq!(self.tell(body).await, StatusCode::NO_CONTENT);
    }
}

#[tokio::test]
async fn follows_the_sync_of_the_iphone_to_its_result() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    let status = || mac.service.status().unwrap();
    assert_eq!((status().syncing, status().last_result), (None, None));

    iphone.report(&running("a", "activities", 12, 40)).await;
    let progress = status().syncing.unwrap();
    assert_eq!(
        (progress.phase, progress.done, progress.total),
        (IphoneSyncStep::Activities, 12, 40)
    );
    iphone.report(&running("a", "dailyValues", 62, 366)).await;
    assert_eq!(status().syncing.unwrap().phase, IphoneSyncStep::DailyValues);

    iphone.report(&finished("a", "complete")).await;
    // One that was overtaken by the end.
    iphone.report(&running("a", "dailyValues", 93, 366)).await;
    assert_eq!(status().syncing, None);
    let result = status().last_result.unwrap();
    assert_eq!(result.outcome, IphoneSyncOutcome::Complete);
    assert_eq!(
        result.counts,
        IphoneSyncCounts {
            sent: 12,
            received: 3,
            deleted: 1,
            failed: 0
        }
    );
    assert_eq!(
        (result.daily_values, result.days),
        (IphoneDailyValues::Sent, 366)
    );
    // The windows hear of each.
    assert_eq!(
        *mac.host.0.progress.lock().unwrap(),
        [
            Some((IphoneSyncStep::Activities, 12)),
            Some((IphoneSyncStep::DailyValues, 62)),
            None,
            None
        ]
    );

    // The next one keeps the result until it ends, too.
    iphone.report(&running("b", "details", 0, 0)).await;
    assert!(status().syncing.is_some() && status().last_result.is_some());
    // Switched off, nothing can follow.
    mac.service.switch(false).unwrap();
    assert_eq!(status().syncing, None);
    assert!(status().last_result.is_some());
    mac.service.disconnect(false).unwrap();
    assert_eq!(status().last_result, None);
}

#[tokio::test]
async fn takes_reports_only_from_the_paired_iphone_and_as_agreed() {
    let mac = Mac::switched_on();
    let stranger = Iphone::near(&mac);
    let report = running("a", "activities", 1, 2);
    assert_eq!(stranger.tell(&report).await, StatusCode::UNAUTHORIZED);
    assert_eq!(mac.service.status().unwrap().syncing, None);

    let iphone = Iphone::paired(&mac).await;
    iphone.report(&report).await;
    // A phase only a later iPhone app knows is no failure of the sync.
    assert_eq!(
        iphone.tell(&running("a", "later", 1, 2)).await,
        StatusCode::UNPROCESSABLE_ENTITY
    );
    assert_eq!(mac.last_error(), None);
    mac.service.disconnect(false).unwrap();
    assert_eq!(mac.service.status().unwrap().syncing, None);
}

#[tokio::test]
async fn a_report_that_arrives_after_disconnecting_is_not_kept() {
    let mac = Mac::switched_on();
    Iphone::paired(&mac).await;
    let report = || serde_json::from_value(finished("a", "complete")).unwrap();
    mac.service.disconnect(false).unwrap();
    let mut state = mac.service.shared.state().unwrap();
    assert!(!state.take_report(report(), Instant::now()));
    assert_eq!(state.sync.result(), None);
}

#[tokio::test]
async fn any_request_shows_that_the_sync_goes_on() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    let told = Instant::now();
    let report = serde_json::from_value(running("a", "activities", 1, 2)).unwrap();
    let state = || mac.service.shared.state().unwrap();
    assert!(state().take_report(report, told));
    assert!(state().sync.running(told + SILENCE).is_none());
    iphone.changes(0).await;
    assert!(state().sync.running(told + SILENCE).is_some());
}

#[tokio::test]
async fn knows_when_the_iphone_last_synced() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    let paired = || mac.service.status().unwrap().paired.unwrap();
    assert_eq!(paired().last_sync, None);

    // Until the iPhone says that it has finished, it may still be interrupted.
    iphone.changes(0).await;
    iphone.segments().await;
    iphone.report(&running("a", "dailyValues", 31, 366)).await;
    iphone.report(&finished("a", "interrupted")).await;
    assert_eq!(paired().last_sync, None);
    iphone.report(&finished("b", "incomplete")).await;
    assert!(paired().last_sync.unwrap() >= paired().paired_at);
    mac.store.set_last_sync(0).unwrap();
    iphone.report(&finished("c", "complete")).await;
    assert!(paired().last_sync.unwrap() >= paired().paired_at);

    // Nobody else's sync.
    mac.service.disconnect(false).unwrap();
    assert_eq!(
        iphone.tell(&finished("d", "complete")).await,
        StatusCode::UNAUTHORIZED
    );
    let another = Iphone::paired(&mac).await;
    let before = paired().paired_at - 1;
    mac.store.set_last_sync(before).unwrap();
    assert_eq!(paired().last_sync, None);

    // The result is known even if the time can't be stored.
    mac.store.broken.store(true, Ordering::SeqCst);
    another.report(&finished("e", "complete")).await;
    assert!(mac.service.status().unwrap().last_result.is_some());
    assert_eq!(mac.store.last_sync().unwrap(), Some(before));
}

#[tokio::test]
async fn an_activity_from_the_iphone_arrives_once() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    let changed = run_start() + 3600;
    let sent = iphone.put_status("healthkit/A1", changed, RUN).await;
    assert_eq!(sent, json!({ "status": "imported" }));
    let seen = mac.seen();
    assert_eq!(seen.len(), 1);
    assert_eq!(seen[0].0, "imported");

    let detail = activities::get(&mac.host.db().conn().unwrap(), 1).unwrap();
    assert!(detail.from_iphone && detail.added_at.is_some());

    let changes = iphone.changes(0).await;
    let activity = &changes["activities"][0];
    assert_eq!(activity["source"], "healthkit");
    assert_eq!(activity["id"], "A1");
    assert_eq!(activity["sport"], "Running");
    assert_eq!(activity["changed"], changed);
    assert!((activity["start"].as_i64().unwrap() - run_start()).abs() <= 600);
    assert!(activity["distance"].as_f64().unwrap() > 0.0);
    assert!(activity["duration"].as_i64().unwrap() > 0);
    let tcx = iphone.get("/v1/activities/healthkit/A1").await;
    assert_eq!(tcx.text().await.unwrap(), RUN);

    // Syncing again changes nothing.
    let again = iphone.put_status("healthkit/A1", changed, RUN).await;
    assert_eq!(again, json!({ "status": "unchanged" }));
    let mut after = iphone.changes(0).await;
    after["until"] = changes["until"].clone();
    assert_eq!(after, changes);
    assert!(mac.seen().is_empty());

    // The same run from another source.
    let copy = iphone.put_status("strava/7", changed, RUN).await;
    assert_eq!(
        copy,
        json!({ "status": "similar", "source": "healthkit", "id": "A1" })
    );
    assert_eq!(count(&mac.host.db().conn().unwrap(), "activities"), 1);
}

#[tokio::test]
async fn lists_only_what_changed_since() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    {
        let conn = mac.host.db().conn().unwrap();
        for id in [1, 2, 3, 4] {
            insert_activity(&conn, id, "Running", 1_700_000_000, 5.0, "x");
        }
        conn.execute("UPDATE activities SET file_id = 'run ' || id", [])
            .unwrap();
        // Entered by hand, without a file: nothing to name or fetch it by.
        conn.execute("UPDATE activities SET file_id = NULL WHERE id = 4", [])
            .unwrap();
        for (id, changed) in [(1, 99), (2, 100), (3, 101)] {
            activities::set_changed_at(&conn, id, changed).unwrap();
        }
    }
    let ids = |changes: &Value| -> Vec<String> {
        let list = changes["activities"].as_array().unwrap();
        list.iter()
            .map(|a| a["id"].as_str().unwrap().into())
            .collect()
    };
    assert_eq!(ids(&iphone.changes(0).await), ["run 1", "run 2", "run 3"]);
    let changes = iphone.changes(100).await;
    assert_eq!(ids(&changes), ["run 2", "run 3"]);
    let until = changes["until"].as_i64().unwrap();
    assert!((until - now()).abs() < 60);
    assert!(ids(&iphone.changes(until).await).is_empty());

    // Its file is gone.
    let missing = iphone.get("/v1/activities/file/run%201").await;
    assert_eq!(missing.status(), StatusCode::NOT_FOUND);
    let unknown = iphone.get("/v1/activities/garmin/1").await;
    assert_eq!(unknown.status(), StatusCode::NOT_FOUND);
}

#[tokio::test]
async fn tells_the_time_without_pauses() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    {
        let conn = mac.host.db().conn().unwrap();
        insert_activity(&conn, 1, "Running", 1_700_000_000, 5.0, "x");
        conn.execute("UPDATE activities SET file_id = 'run'", [])
            .unwrap();
        conn.execute("UPDATE runs SET pause = '05:00'", []).unwrap();
    }
    let changes = iphone.changes(0).await;
    assert_eq!(changes["activities"][0]["duration"], 3300);
}

#[tokio::test]
async fn the_last_change_wins() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    let changed = run_start();
    iphone.put_status("healthkit/A1", changed, RUN).await;
    let (_, activity) = mac.seen()[0];
    let slower = RUN.replace("<Value>1", "<Value>2");
    assert_ne!(slower, RUN);

    // Changed here in the meantime: the iPhone's older change is not taken.
    let edited = now() - 100;
    {
        let conn = mac.host.db().conn().unwrap();
        conn.execute("UPDATE activities SET title = 'Mine'", [])
            .unwrap();
        assert!(activities::changed_at(&conn, activity).unwrap() >= edited);
        activities::set_changed_at(&conn, activity, edited).unwrap();
    }
    for older in [edited - 1, edited] {
        let sent = iphone.put_status("healthkit/A1", older, &slower).await;
        assert_eq!(sent, json!({ "status": "unchanged" }));
    }
    let fetch = async || {
        let response = iphone.get("/v1/activities/healthkit/A1").await;
        response.text().await.unwrap()
    };
    assert_eq!(fetch().await, RUN);

    let newer = edited + 1;
    let sent = iphone.put_status("healthkit/A1", newer, &slower).await;
    assert_eq!(sent, json!({ "status": "replaced" }));
    assert_eq!(mac.seen(), [("replaced", activity)]);
    assert_eq!(fetch().await, slower);
    let changes = iphone.changes(0).await;
    assert_eq!(changes["activities"].as_array().unwrap().len(), 1);
    assert_eq!(changes["activities"][0]["changed"], newer);
    let title: String = mac
        .host
        .db()
        .conn()
        .unwrap()
        .query_row("SELECT title FROM activities", [], |r| r.get(0))
        .unwrap();
    assert_eq!(title, "Mine");

    // An iPhone whose clock is ahead doesn't win for ever.
    iphone.put_status("healthkit/A1", now() + 86_400, RUN).await;
    let changes = iphone.changes(0).await;
    assert!(changes["activities"][0]["changed"].as_i64().unwrap() <= now());
}

#[tokio::test]
async fn a_correction_from_before_the_update_is_not_overwritten() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    let slower = RUN.replace("<Value>1", "<Value>2");
    let start = run_start();
    // As the update leaves them: dated to their start, one with its original file kept.
    let next_day = |xml: &str| xml.replace("2025-03-01", "2025-03-02");
    iphone.put_status("garmin/77", start, RUN).await;
    iphone
        .put_status("garmin/78", start + 86_400, &next_day(RUN))
        .await;
    assert_eq!(mac.seen().len(), 2);
    let file_id: String = mac
        .host
        .db()
        .conn()
        .unwrap()
        .query_row(
            "SELECT file_id FROM activities WHERE source_id = '77'",
            [],
            |r| r.get(0),
        )
        .unwrap();
    let archive = mac.archive(&file_id);
    let original = archive::original_path(archive.parent().unwrap(), &file_id);
    std::fs::copy(&archive, original).unwrap();
    let imports = archive.parent().unwrap();
    importer::apply_data_fixes(mac.host.db(), imports, "en").unwrap();

    let imported_there = start + 2 * 86_400;
    let sent = iphone
        .put_status("garmin/77", imported_there, &slower)
        .await;
    assert_eq!(sent, json!({ "status": "unchanged" }));
    let kept = iphone.get("/v1/activities/garmin/77").await;
    assert_eq!(kept.text().await.unwrap(), RUN);
    // The one never corrected takes the newer version.
    let sent = iphone
        .put_status("garmin/78", imported_there, &next_day(&slower))
        .await;
    assert_eq!(sent, json!({ "status": "replaced" }));
}

#[tokio::test]
async fn another_sport_moves_the_activity() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    let sport = |name: &str| RUN.replace("Sport=\"Running\"", &format!("Sport=\"{name}\""));
    let start = run_start();
    iphone
        .put_status("healthkit/A1", start, &sport("Walking"))
        .await;
    let (_, activity) = mac.seen()[0];
    let conn = || mac.host.db().conn().unwrap();
    conn()
        .execute_batch(
            "INSERT INTO shoes (id, name, distance, status) VALUES (7, 'Racer', 100, 1);
             INSERT INTO bikes (id, name, distance, status) VALUES (8, 'Road', 100, 1);",
        )
        .unwrap();
    activities::set_equipment(&mut conn(), activity, Some(7)).unwrap();
    let detail = |value: &str| {
        let conn = conn();
        conn.execute("UPDATE activities SET type_detail = ?1", [value])
            .unwrap();
        activities::set_changed_at(&conn, activity, start).unwrap();
    };
    let rows = || ["walking", "runs", "cycling"].map(|table| count(&conn(), table));
    let km = |table: &str| -> f64 {
        let sql = format!("SELECT distance FROM {table}");
        conn().query_row(&sql, [], |r| r.get(0)).unwrap()
    };
    let get = || activities::get(&conn(), activity).unwrap();
    let equipment = || get().equipment.map(|e| e.id);

    // A walk becomes a run: the shoe goes along and keeps its distance.
    detail("Hiking");
    let sent = iphone
        .put_status("healthkit/A1", start + 1, &sport("Running"))
        .await;
    assert_eq!(sent, json!({ "status": "replaced" }));
    assert_eq!(rows(), [0, 1, 0]);
    assert_eq!(equipment(), Some(7));
    assert!((km("shoes") - 100.0 - get().distance.unwrap()).abs() < 1e-6);
    assert_eq!(get().type_detail, None, "no detail of a run");

    // The run becomes a ride: no shoe there, so it gets its distance back.
    detail("Endurance");
    iphone
        .put_status("healthkit/A1", start + 2, &sport("Biking"))
        .await;
    assert_eq!(rows(), [0, 0, 1]);
    assert_eq!(equipment(), None);
    assert!((km("shoes") - 100.0).abs() < 1e-6);
    assert_eq!(get().type_detail.as_deref(), Some("Endurance"));

    // And a ride with a bike a walk.
    activities::set_equipment(&mut conn(), activity, Some(8)).unwrap();
    assert!(km("bikes") > 100.0);
    iphone
        .put_status("healthkit/A1", start + 3, &sport("Walking"))
        .await;
    assert_eq!(rows(), [1, 0, 0]);
    assert_eq!(equipment(), None);
    assert!((km("bikes") - 100.0).abs() < 1e-6);
}

#[tokio::test]
async fn deleting_on_the_mac_beats_a_change_on_the_iphone() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    iphone.put_status("healthkit/A1", 1, RUN).await;
    let (_, activity) = mac.seen()[0];
    activities::delete(&mut mac.host.db().conn().unwrap(), activity).unwrap();

    let changes = iphone.changes(0).await;
    assert_eq!(changes["activities"], json!([]));
    let deleted = &changes["deleted"][0];
    assert_eq!(deleted["source"], "healthkit");
    assert_eq!(deleted["id"], "A1");
    assert_eq!(deleted["start"], run_start());
    let at = deleted["deleted"].as_i64().unwrap();
    assert_eq!(iphone.changes(at + 1).await["deleted"], json!([]));

    let sent = iphone.put_status("healthkit/A1", now(), RUN).await;
    assert_eq!(sent, json!({ "status": "deleted" }));
    assert_eq!(count(&mac.host.db().conn().unwrap(), "activities"), 0);
}

#[tokio::test]
async fn deleting_on_the_iphone_beats_a_change_on_the_mac() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    iphone.put_status("healthkit/A1", 1, RUN).await;
    let file = mac.archive("iphone-sync.healthkit.A1");
    assert!(file.exists());
    mac.host
        .db()
        .conn()
        .unwrap()
        .execute("UPDATE activities SET title = 'Just now'", [])
        .unwrap();

    let gone = iphone.delete("healthkit/A1", run_start()).await;
    assert_eq!(gone, StatusCode::NO_CONTENT);
    assert_eq!(count(&mac.host.db().conn().unwrap(), "activities"), 0);
    assert!(!file.exists());
    let sent = iphone.put_status("healthkit/A1", now(), RUN).await;
    assert_eq!(sent, json!({ "status": "deleted" }));

    // Deleting again is no news.
    mac.host
        .db()
        .conn()
        .unwrap()
        .execute("UPDATE deleted_sources SET deleted_at = 5", [])
        .unwrap();
    let again = iphone.delete("healthkit/A1", run_start()).await;
    assert_eq!(again, StatusCode::NO_CONTENT);
    assert_eq!(iphone.changes(6).await["deleted"], json!([]));
}

#[tokio::test]
async fn deletes_the_same_activity_from_another_source_but_not_a_namesake() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    let start = 1_700_000_000;
    {
        let conn = mac.host.db().conn().unwrap();
        for id in [1, 2, 3] {
            insert_activity(&conn, id, "Running", start, 5.0, "x");
        }
        conn.execute(
            "UPDATE activities SET file_id = 'activity', source = 'file', source_id = 'activity'
             WHERE id = 1",
            [],
        )
        .unwrap();
        let copy = Origin::from_iphone("healthkit", "A2");
        sources::remember_skipped(&conn, 2, &copy, start).unwrap();
        connectors::link(&conn, 3, "garmin", Some("77"), Direction::Export).unwrap();
    }
    let left = || count(&mac.host.db().conn().unwrap(), "activities");

    // Another recording that also came as "activity.tcx".
    iphone.delete("file/activity", start + 86_400).await;
    assert_eq!(left(), 3);
    iphone.delete("file/activity", start + 60).await;
    assert_eq!(left(), 2);
    iphone.delete("healthkit/A2", start).await;
    assert_eq!(left(), 1);
    iphone.delete("garmin/77", start + 86_400).await;
    assert_eq!(left(), 1);
    iphone.delete("garmin/77", start).await;
    assert_eq!(left(), 0);
}

#[tokio::test]
async fn remembers_the_deletion_of_an_unknown_activity() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    iphone.delete("garmin/99", run_start()).await;
    let conn = mac.host.db().conn().unwrap();
    let download = Origin::of_file("garmin_activity_2025-05-07_99");
    assert!(sources::was_deleted(&conn, &download, 0).unwrap());
}

#[tokio::test]
async fn a_run_without_gps_waits_for_its_route() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    let indoor = regex::Regex::new(r"(?s)<Position>.*?</Position>")
        .unwrap()
        .replace_all(RUN, "")
        .into_owned();
    let imports = mac.host.data_dir().join("imports");
    let waiting = || crate::importer::pending::list(&imports).unwrap();
    let sent = iphone.put_status("healthkit/A1", 1, &indoor).await;
    assert_eq!(sent, json!({ "status": "needsRoute" }));
    assert_eq!(waiting().len(), 1);
    // Another recording's deletion leaves it alone.
    iphone.delete("healthkit/A3", run_start()).await;
    assert_eq!(waiting().len(), 1);
    iphone.delete("healthkit/A1", run_start()).await;
    assert_eq!(waiting().len(), 0);

    // A version without GPS doesn't replace one with a route.
    iphone.put_status("healthkit/A2", 1, RUN).await;
    let sent = iphone.put_status("healthkit/A2", now(), &indoor).await;
    assert_eq!(sent, json!({ "status": "unchanged" }));
}

#[tokio::test]
async fn another_recording_under_the_same_file_name_replaces_nothing() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    iphone.put_status("file/activity", 1, RUN).await;
    let day = &RUN.split("<Time>").nth(1).unwrap()[..10];
    let another = RUN.replace(day, "2024-01-02");
    let sent = iphone.put_status("file/activity", now(), &another).await;
    assert_eq!(sent, json!({ "status": "unchanged" }));
    let kept = iphone.get("/v1/activities/file/activity").await;
    assert_eq!(kept.text().await.unwrap(), RUN);
}

#[tokio::test]
async fn refuses_what_it_cannot_store() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    for (name, xml) in [
        ("healthkit/A1", "no xml"),
        ("healthkit/..%2F..%2Fescape", RUN),
        ("healthkit/.hidden", RUN),
        ("Health.Kit/A1", RUN),
        ("file/..%5Cescape", RUN),
    ] {
        let response = iphone.put(name, 1, xml).await;
        assert_eq!(
            response.status(),
            StatusCode::UNPROCESSABLE_ENTITY,
            "{name}"
        );
    }
    assert!(!mac.host.data_dir().join("imports").exists());
    // Without the times both rules depend on.
    for request in [
        iphone.send(Method::PUT, "/v1/activities/healthkit/A1"),
        iphone.send(Method::DELETE, "/v1/activities/healthkit/A1"),
    ] {
        let status = request.body(RUN).send().await.unwrap().status();
        assert_eq!(status, StatusCode::BAD_REQUEST);
    }
}

#[tokio::test]
async fn takes_long_activities_only_from_the_paired_iphone() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    // Larger than what axum accepts by default (2 MB).
    let long = RUN.replacen('>', &format!("><!--{}-->", "x".repeat(5_000_000)), 1);
    let sent = iphone.put_status("healthkit/A1", 1, &long).await;
    assert_eq!(sent, json!({ "status": "imported" }));
    let response = iphone
        .send(Method::POST, "/v1/pairing")
        .header("content-type", "application/json")
        .body(format!("{{\"device\":\"{}\"}}", "x".repeat(20_000)))
        .send()
        .await
        .unwrap();
    assert_eq!(response.status(), StatusCode::PAYLOAD_TOO_LARGE);
}

#[tokio::test]
async fn details_are_matched() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    let details = async || -> Value {
        let response = iphone.get("/v1/details").await;
        assert_eq!(response.status(), StatusCode::OK);
        response.json().await.unwrap()
    };
    let put = async |body: Value| {
        let request = iphone.send(Method::PUT, "/v1/details").json(&body);
        request.send().await.unwrap().status()
    };
    let nothing = json!({ "value": null, "changed": null });
    assert_eq!(details().await["weight"], nothing);

    let change = |value: Value, seen: &Value| json!({ "weight": { "value": value, "seen": seen } });
    assert_eq!(
        put(change(json!(72.1), &Value::Null)).await,
        StatusCode::NO_CONTENT
    );
    let weight = details().await["weight"].clone();
    assert_eq!(weight["value"], 72.1);
    assert!((weight["changed"].as_i64().unwrap() - now()).abs() < 60);
    assert_eq!(details().await["birthday"], nothing);

    // A removal on the Mac arrives as one, with its time.
    let empty = users::UserInput::default();
    users::save(&mac.host.db().conn().unwrap(), &empty).unwrap();
    let removed = details().await["weight"].clone();
    assert_eq!(removed["value"], Value::Null);
    assert!(removed["changed"].is_i64());

    assert_eq!(
        put(change(json!(-1), &removed["changed"])).await,
        StatusCode::UNPROCESSABLE_ENTITY
    );
    assert_eq!(
        put(json!({ "weight": {} })).await,
        StatusCode::UNPROCESSABLE_ENTITY
    );
    assert_eq!(details().await["weight"], removed);
}

#[tokio::test]
async fn goals_come_with_the_activities_they_count() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    let listed = async || -> Value {
        let response = iphone.get("/v1/goals").await;
        assert_eq!(response.status(), StatusCode::OK);
        response.json().await.unwrap()
    };
    let conn = || mac.host.db().conn().unwrap();
    insert_activity(&conn(), 1, "Trailrun", 1_700_000_000, 5.25, "Morning");
    // Without a goal nothing has to be calculated.
    assert_eq!(listed().await, json!({ "goals": [], "activities": [] }));

    let spec = json!({
        "metric": "distance", "target": 10.0, "perActivity": true, "maxDuration": 3000,
        "period": "days", "days": 10, "repeat": true
    });
    let input = json!({
        "name": "Fast ten", "view": "Running", "spec": spec, "start": "2023-11-01",
        "end": "2023-12-01"
    });
    let input: GoalInput = serde_json::from_value(input).unwrap();
    let goal = goals::create(&conn(), &input, 42).unwrap();
    assert_eq!(
        listed().await,
        json!({
            "goals": [{
                "id": goal.id, "name": "Fast ten", "view": "Running", "spec": spec,
                "start": "2023-11-01", "end": "2023-12-01", "archived": false, "created": 42
            }],
            "activities": [{
                "view": "Running", "date": 1_700_000_000, "distance": 5.25, "duration": 3600,
                "elevation": 50.0
            }]
        })
    );

    goals::set_archived(&conn(), goal.id, true).unwrap();
    assert_eq!(listed().await, json!({ "goals": [], "activities": [] }));
}

#[tokio::test]
async fn goals_come_although_an_activity_has_values_of_other_types() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    {
        let conn = mac.host.db().conn().unwrap();
        let goal: GoalInput = serde_json::from_value(weekly("Three runs")).unwrap();
        goals::create(&conn, &goal, 42).unwrap();
        insert_activity(&conn, 1, "Running", 1_700_000_000, 5.25, "Morning");
        conn.execute_batch(
            "UPDATE activities SET date = 1700000000.25, duration = 3600.25, elevation_gain = ''",
        )
        .unwrap();
    }
    let response = iphone.get("/v1/goals").await;
    assert_eq!(response.status(), StatusCode::OK);
    let listed: Value = response.json().await.unwrap();
    assert_eq!(
        listed["activities"],
        json!([{
            "view": "Running", "date": 1_700_000_000, "distance": 5.25, "duration": 3600,
            "elevation": 0.0
        }])
    );
}

/// Three runs a week, as the iPhone sends it.
fn weekly(name: &str) -> Value {
    json!({
        "name": name, "view": "Running",
        "spec": {
            "metric": "count", "target": 3.0, "perActivity": false, "period": "week",
            "repeat": true
        },
        "start": "2023-11-01", "end": null, "archived": false, "created": 42
    })
}

impl Iphone {
    async fn entries(&self) -> Value {
        let response = self.get("/v1/entries/goals").await;
        assert_eq!(response.status(), StatusCode::OK);
        response.json().await.unwrap()
    }

    async fn put_goal(&self, id: &str, changed: i64, value: &Value) -> StatusCode {
        self.send(Method::PUT, &format!("/v1/entries/goals/{id}"))
            .json(&json!({ "changed": changed, "value": value }))
            .send()
            .await
            .unwrap()
            .status()
    }

    async fn delete_goal(&self, id: &str) -> StatusCode {
        let path = format!("/v1/entries/goals/{id}");
        let response = self.send(Method::DELETE, &path).send().await.unwrap();
        response.status()
    }
}

#[tokio::test]
async fn goals_of_the_mac_are_listed_with_id_and_last_change() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    let conn = || mac.host.db().conn().unwrap();
    assert_eq!(
        iphone.entries().await,
        json!({ "entries": [], "deleted": [] })
    );

    let input: GoalInput = serde_json::from_value(weekly("Weekly")).unwrap();
    let goal = goals::create(&conn(), &input, 42).unwrap();
    let listed = iphone.entries().await["entries"][0].clone();
    assert_eq!(listed["value"], weekly("Weekly"));
    assert!((listed["changed"].as_i64().unwrap() - now()).abs() < 60);

    // Archived ones are among them.
    goals::set_archived(&conn(), goal.id, true).unwrap();
    let archived = iphone.entries().await["entries"][0].clone();
    assert_eq!(archived["id"], listed["id"]);
    assert_eq!(archived["value"]["archived"], true);
    assert!(archived["changed"].as_i64() > listed["changed"].as_i64());

    goals::delete(&conn(), goal.id).unwrap();
    assert_eq!(
        iphone.entries().await,
        json!({ "entries": [], "deleted": [listed["id"]] })
    );

    // A goal of an earlier version says nothing the iPhone could use.
    conn()
        .execute(
            "INSERT INTO goals (name, goal_type, parameters) VALUES ('Old', 'distance', '{}')",
            [],
        )
        .unwrap();
    assert_eq!(iphone.entries().await["entries"], json!([]));
}

#[tokio::test]
async fn a_goal_of_the_iphone_follows_the_last_change_until_it_is_deleted() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    let conn = || mac.host.db().conn().unwrap();
    let names = || -> Vec<String> {
        let goals = goals::list(&conn()).unwrap();
        goals.into_iter().map(|goal| goal.name).collect()
    };
    let ok = StatusCode::NO_CONTENT;

    assert_eq!(iphone.put_goal("a1", 100, &weekly("Made")).await, ok);
    let made = goals::list(&conn()).unwrap().remove(0);
    let input: GoalInput = serde_json::from_value(weekly("Made")).unwrap();
    assert_eq!((&made.spec, made.created), (&input.spec, 42));
    assert_eq!(
        iphone.entries().await["entries"],
        json!([{ "id": "a1", "changed": 100, "value": weekly("Made") }])
    );

    // Only a later change counts.
    for (changed, name, kept) in [
        (99, "Earlier", "Made"),
        (100, "As late", "Made"),
        (101, "Later", "Later"),
    ] {
        assert_eq!(iphone.put_goal("a1", changed, &weekly(name)).await, ok);
        assert_eq!(names(), [kept]);
    }
    assert_eq!(goals::list(&conn()).unwrap()[0].id, made.id);
    assert_eq!(iphone.entries().await["entries"][0]["changed"], 101);
    let mut archived = weekly("Later");
    archived["archived"] = json!(true);
    assert_eq!(iphone.put_goal("a1", 102, &archived).await, ok);
    assert!(goals::list(&conn()).unwrap()[0].archived);

    // Changed on the Mac just now, and deleted on the iPhone.
    goals::update(&conn(), made.id, &input).unwrap();
    assert_eq!(iphone.delete_goal("a1").await, ok);
    assert!(names().is_empty());
    // Nor does it come back with a later change.
    assert_eq!(iphone.put_goal("a1", now() + 60, &weekly("Back")).await, ok);
    assert!(names().is_empty());

    // Again, and one the Mac never had.
    assert_eq!(iphone.delete_goal("a1").await, ok);
    assert_eq!(iphone.delete_goal("b2").await, ok);
    assert_eq!(
        iphone.entries().await,
        json!({ "entries": [], "deleted": ["a1", "b2"] })
    );
}

#[tokio::test]
async fn goals_this_version_cannot_use_are_kept_and_skipped() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    let mut unusable = Vec::new();
    for (field, value) in [
        ("metric", json!("floors")),
        ("period", json!("quarter")),
        ("target", json!(0)),
    ] {
        let mut goal = weekly("Newer");
        goal["spec"][field] = value;
        goal["spec"]["added"] = json!({ "later": 1 });
        unusable.push(goal);
    }
    let mut swimming = weekly("Swimming");
    swimming["view"] = json!("Swimming");
    unusable.push(swimming);
    let mut entries = Vec::new();
    for (index, value) in unusable.iter().enumerate() {
        let id = format!("a{index}");
        assert_eq!(iphone.put_goal(&id, 5, value).await, StatusCode::NO_CONTENT);
        entries.push(json!({ "id": id, "changed": 5, "value": value }));
    }
    assert_eq!(iphone.entries().await["entries"], json!(entries));

    // Left out on the Mac, and for an older iPhone app, which would stop at them.
    let conn = || mac.host.db().conn().unwrap();
    assert!(goals::list(&conn()).unwrap().is_empty());
    assert!(goals::progress(&conn(), now(), true).unwrap().is_empty());
    let basis: Value = iphone.get("/v1/goals").await.json().await.unwrap();
    assert_eq!(basis, json!({ "goals": [], "activities": [] }));
}

#[tokio::test]
async fn entries_that_are_not_as_agreed_are_refused() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    let refused = StatusCode::UNPROCESSABLE_ENTITY;
    let goal = weekly("Weekly");
    assert_eq!(iphone.put_goal("a1", 1, &json!({})).await, refused);
    assert_eq!(iphone.put_goal("a1", -1, &goal).await, refused);
    assert_eq!(iphone.put_goal("a1", i64::MAX, &goal).await, refused);
    assert_eq!(iphone.put_goal("a%201", 1, &goal).await, refused);
    assert_eq!(iphone.put_goal(&"a".repeat(65), 1, &goal).await, refused);
    assert_eq!(iphone.delete_goal("a%201").await, refused);
    assert_eq!(
        iphone.entries().await,
        json!({ "entries": [], "deleted": [] })
    );
    assert_eq!(
        iphone.put_goal("a1", 1, &weekly(&"x".repeat(70_000))).await,
        StatusCode::PAYLOAD_TOO_LARGE
    );
    // A kind this version doesn't sync.
    let response = iphone.get("/v1/entries/segments").await;
    assert_eq!(response.status(), StatusCode::NOT_FOUND);
}

fn shoes(name: &str) -> Value {
    json!({ "name": name, "weight": null, "inUse": true })
}

impl Iphone {
    async fn gear(&self, kind: &str) -> Value {
        let response = self.get(&format!("/v1/entries/{kind}")).await;
        assert_eq!(response.status(), StatusCode::OK);
        response.json().await.unwrap()
    }

    async fn put_gear(&self, path: &str, changed: i64, value: &Value) -> StatusCode {
        self.send(Method::PUT, &format!("/v1/entries/{path}"))
            .json(&json!({ "changed": changed, "value": value }))
            .send()
            .await
            .unwrap()
            .status()
    }

    async fn choices(&self) -> Value {
        let response = self.get("/v1/gear").await;
        assert_eq!(response.status(), StatusCode::OK);
        response.json::<Value>().await.unwrap()["choices"].take()
    }

    async fn choose(&self, activity: &str, gear: Option<&str>, changed: i64) -> StatusCode {
        self.send(Method::PUT, &format!("/v1/gear/{activity}"))
            .json(&json!({ "gear": gear, "changed": changed }))
            .send()
            .await
            .unwrap()
            .status()
    }
}

/// The activity A1 of the iPhone, the shoes `s1` and the bike `b1`, all known to the Mac.
async fn with_gear(mac: &Mac) -> (Iphone, i64) {
    let iphone = Iphone::paired(mac).await;
    iphone.put_status("healthkit/A1", run_start(), RUN).await;
    for (path, name) in [("shoes/s1", "Racer"), ("bikes/b1", "Road")] {
        let sent = iphone.put_gear(path, 5, &shoes(name)).await;
        assert_eq!(sent, StatusCode::NO_CONTENT);
    }
    (iphone, mac.seen()[0].1)
}

#[tokio::test]
async fn shoes_and_bikes_are_exchanged_without_their_distance() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    let conn = || mac.host.db().conn().unwrap();
    users::add_equipment(&conn(), EquipmentKind::Shoe, "Racer", None, true).unwrap();
    let id = users::add_equipment(&conn(), EquipmentKind::Bike, "Road", Some(8.4), true).unwrap();
    users::update_equipment(&conn(), EquipmentKind::Bike, id, "Road", Some(8.4), false).unwrap();
    // One without a name says nothing the iPhone could use.
    conn()
        .execute("INSERT INTO shoes (name) VALUES (' ')", [])
        .unwrap();
    let listed = iphone.gear("shoes").await;
    assert_eq!(listed["entries"].as_array().unwrap().len(), 1);
    assert_eq!(listed["entries"][0]["value"], shoes("Racer"));
    let bike = iphone.gear("bikes").await["entries"][0].clone();
    assert_eq!(
        bike["value"],
        json!({ "name": "Road", "weight": 8.4, "inUse": false })
    );

    // Changed on the iPhone: the distance stays.
    conn()
        .execute("UPDATE bikes SET distance = 100", [])
        .unwrap();
    let path = format!("bikes/{}", bike["id"].as_str().unwrap());
    let later = bike["changed"].as_i64().unwrap() + 1;
    let value = json!({ "name": "Gravel", "weight": null, "inUse": true });
    let ok = StatusCode::NO_CONTENT;
    assert_eq!(iphone.put_gear(&path, later, &value).await, ok);
    let bikes = users::list_equipment(&conn(), EquipmentKind::Bike).unwrap();
    let bike = &bikes[0];
    assert_eq!((bikes.len(), bike.id, bike.in_use), (1, id, true));
    assert_eq!((bike.weight, bike.distance), (None, 100.0));
    assert_eq!(iphone.gear("bikes").await["entries"][0]["value"], value);

    // A weight of 0 is none.
    let weightless = json!({ "name": "Gravel", "weight": 0.0, "inUse": true });
    assert_eq!(iphone.put_gear(&path, later + 1, &weightless).await, ok);
    assert_eq!(iphone.gear("bikes").await["entries"][0]["value"], value);
    let later = now() + 60;

    // Nothing of a later version gets lost.
    let refused = StatusCode::UNPROCESSABLE_ENTITY;
    for value in [
        json!({ "name": "Gravel", "weight": null, "inUse": true, "color": "red" }),
        json!({ "name": " ", "weight": null, "inUse": true }),
        json!({ "name": "Gravel" }),
    ] {
        assert_eq!(iphone.put_gear(&path, later + 1, &value).await, refused);
        assert_eq!(iphone.put_gear("bikes/new", 1, &value).await, refused);
    }
    assert_eq!(count(&conn(), "bikes"), 1);
}

#[tokio::test]
async fn the_last_choice_of_shoes_wins_and_moves_the_distance() {
    let mac = Mac::switched_on();
    let (iphone, activity) = with_gear(&mac).await;
    let conn = || mac.host.db().conn().unwrap();
    let ok = StatusCode::NO_CONTENT;
    iphone.put_gear("shoes/s2", 5, &shoes("Trail")).await;
    // None was ever chosen.
    assert_eq!(iphone.choices().await, json!([]));
    let long = activities::get(&conn(), activity)
        .unwrap()
        .distance
        .unwrap();
    let km = || -> Vec<f64> {
        let gear = users::list_equipment(&conn(), EquipmentKind::Shoe).unwrap();
        let of = |name: &str| gear.iter().find(|g| g.name == name).unwrap();
        vec![of("Racer").distance, of("Trail").distance]
    };
    let chosen = |gear: Option<&str>, changed: i64| json!([{ "source": "healthkit", "id": "A1", "gear": gear, "changed": changed }]);

    assert_eq!(iphone.choose("healthkit/A1", Some("s1"), 100).await, ok);
    assert_eq!(iphone.choices().await, chosen(Some("s1"), 100));
    assert_eq!(km(), [long, 0.0]);
    for (gear, changed, kept) in [
        (Some("s2"), 99, (Some("s1"), 100)),
        (Some("s2"), 100, (Some("s1"), 100)),
        (Some("s2"), 101, (Some("s2"), 101)),
        // Neither for this sport nor known: the Mac keeps its own.
        (Some("b1"), 102, (Some("s2"), 101)),
        (Some("s3"), 102, (Some("s2"), 101)),
        (None, 102, (None, 102)),
        (Some("s2"), 103, (Some("s2"), 103)),
    ] {
        assert_eq!(iphone.choose("healthkit/A1", gear, changed).await, ok);
        assert_eq!(iphone.choices().await, chosen(kept.0, kept.1));
    }
    assert_eq!(km(), [0.0, long]);

    // Chosen on the Mac: later, whatever its clock says.
    let shoe = |name: &str| -> i64 {
        let sql = "SELECT id FROM shoes WHERE name = ?1";
        conn().query_row(sql, [name], |r| r.get(0)).unwrap()
    };
    let racer = shoe("Racer");
    activities::set_equipment(&mut conn(), activity, Some(racer)).unwrap();
    let mine = iphone.choices().await[0].clone();
    assert_eq!(mine["gear"], "s1");
    assert!((mine["changed"].as_i64().unwrap() - now()).abs() < 60);
    let ahead = now() + 1000;
    iphone.choose("healthkit/A1", Some("s2"), ahead).await;
    activities::set_equipment(&mut conn(), activity, None).unwrap();
    assert_eq!(iphone.choices().await, chosen(None, ahead + 1));

    let invalid = StatusCode::UNPROCESSABLE_ENTITY;
    assert_eq!(iphone.choose("healthkit/A1", None, -1).await, invalid);
    assert_eq!(
        iphone.choose("healthkit/A2", Some("s1"), 1).await,
        StatusCode::NOT_FOUND
    );
}

#[tokio::test]
async fn what_is_chosen_on_the_mac_is_known_for_every_sport() {
    let mac = Mac::switched_on();
    let (iphone, activity) = with_gear(&mac).await;
    let conn = || mac.host.db().conn().unwrap();
    for (second, sport, kind, uid) in [
        (1, "Running", EquipmentKind::Shoe, "s1"),
        (2, "Walking", EquipmentKind::Shoe, "s1"),
        (3, "Biking", EquipmentKind::Bike, "b1"),
    ] {
        let tcx = RUN.replace("Sport=\"Running\"", &format!("Sport=\"{sport}\""));
        iphone
            .put_status("healthkit/A1", run_start() + second, &tcx)
            .await;
        let gear = users::list_equipment(&conn(), kind).unwrap()[0].id;
        let mut before = iphone.choices().await[0]["changed"].as_i64();
        for (chosen, uid) in [(Some(gear), Some(uid)), (None, None)] {
            activities::set_equipment(&mut conn(), activity, chosen).unwrap();
            let choice = iphone.choices().await[0].clone();
            assert_eq!(choice["gear"], json!(uid), "{sport}");
            let changed = choice["changed"].as_i64();
            assert!(changed > before, "{sport}: {changed:?} after {before:?}");
            before = changed;
        }
    }
}

#[tokio::test]
async fn deleted_shoes_and_another_sport_are_no_choice() {
    let mac = Mac::switched_on();
    let (iphone, activity) = with_gear(&mac).await;
    let conn = || mac.host.db().conn().unwrap();
    let sport = |name: &str| RUN.replace("Sport=\"Running\"", &format!("Sport=\"{name}\""));
    let choice = async || {
        let choice = iphone.choices().await[0].clone();
        (choice["gear"].clone(), choice["changed"].as_i64().unwrap())
    };
    let put = async |second: i64, name: &str| {
        let sent = iphone
            .put_status("healthkit/A1", run_start() + second, &sport(name))
            .await;
        assert_eq!(sent, json!({ "status": "replaced" }));
    };

    // The shoes go along from a run to a walk, but not to a ride.
    iphone.choose("healthkit/A1", Some("s1"), 100).await;
    put(1, "Walking").await;
    assert_eq!(choice().await, (json!("s1"), 100));
    put(2, "Biking").await;
    assert_eq!(choice().await, (Value::Null, 100));
    iphone.choose("healthkit/A1", Some("b1"), 101).await;
    assert_eq!(choice().await, (json!("b1"), 101));
    put(3, "Running").await;
    assert_eq!(choice().await, (Value::Null, 101));

    // Deleted on the iPhone, then on the Mac.
    for (gear, changed) in [("s1", 102), ("s2", 103)] {
        iphone
            .put_gear(&format!("shoes/{gear}"), 5, &shoes("Racer"))
            .await;
        iphone.choose("healthkit/A1", Some(gear), changed).await;
        assert_eq!(choice().await, (json!(gear), changed));
        if gear == "s1" {
            let path = "/v1/entries/shoes/s1";
            let gone = iphone.send(Method::DELETE, path).send().await.unwrap();
            assert_eq!(gone.status(), StatusCode::NO_CONTENT);
        } else {
            let id = users::list_equipment(&conn(), EquipmentKind::Shoe).unwrap()[0].id;
            users::delete_equipment(&mut conn(), EquipmentKind::Shoe, id).unwrap();
        }
        assert_eq!(choice().await, (Value::Null, changed));
        assert!(
            activities::get(&conn(), activity)
                .unwrap()
                .equipment
                .is_none()
        );
    }

    // With the activity its choice goes. One without a file is nothing the iPhone could know.
    activities::delete(&mut conn(), activity).unwrap();
    insert_activity(&conn(), 99, "Running", run_start(), 5.0, "By hand");
    let shoe = users::add_equipment(&conn(), EquipmentKind::Shoe, "Racer", None, true).unwrap();
    activities::set_equipment(&mut conn(), 99, Some(shoe)).unwrap();
    assert_eq!(iphone.choices().await, json!([]));
}

impl Iphone {
    async fn segments(&self) -> Vec<Value> {
        let response = self.get("/v1/segments").await;
        assert_eq!(response.status(), StatusCode::OK);
        let mut body: Value = response.json().await.unwrap();
        serde_json::from_value(body["segments"].take()).unwrap()
    }
}

/// Floats may lose their last digit on the way through JSON, so numbers are
/// compared with a tolerance; everything else has to be equal.
fn assert_close(handed: &Value, own: &Value, name: &str) {
    match (handed, own) {
        (Value::Array(handed), Value::Array(own)) => {
            assert_eq!(handed.len(), own.len(), "{name}");
            for (handed, own) in handed.iter().zip(own) {
                assert_close(handed, own, name);
            }
        }
        _ => match (handed.as_f64(), own.as_f64()) {
            (Some(handed), Some(own)) => {
                assert!((handed - own).abs() < 1e-9, "{name}: {handed} != {own}")
            }
            _ => assert_eq!(handed, own, "{name}"),
        },
    }
}

#[tokio::test]
async fn segments_are_handed_over_with_every_pass_as_the_mac_ranks_them() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    assert!(iphone.segments().await.is_empty());

    let track = importer::process("run", RUN, 70.0).unwrap().track;
    let total = track.distance_km[track.len() - 1];
    let shape = segment_match::cut(&track, total * 0.2, total * 0.6).unwrap();
    let conn = || mac.host.db().conn().unwrap();
    let create =
        |title: &str| route_segments::create(&conn(), title, track.view, 1, &shape, 100).unwrap();
    let (valley, hill) = (create("valley"), create("Hill"));
    let titles = |segments: &[Value]| {
        let title = |s: &Value| s["title"].as_str().unwrap().to_string();
        segments.iter().map(title).collect::<Vec<_>>()
    };
    let segments = iphone.segments().await;
    assert_eq!(titles(&segments), ["Hill", "valley"]);
    assert_eq!(segments[0]["efforts"], json!([]));

    // An activity is searched when it arrives, so its pass is there in the same exchange.
    iphone.put_status("healthkit/A1", run_start(), RUN).await;
    let activity = mac.seen()[0].1;
    // Another pass of the same activity, and one of an activity without a file.
    insert_activity(&conn(), 77, "Running", 1_746_500_000, 5.0, "x");
    conn()
        .execute("UPDATE activities SET file_id = NULL WHERE id = 77", [])
        .unwrap();
    for (activity, elapsed) in [(activity, 1.5), (77, 1.5)] {
        conn()
            .execute(
                "INSERT INTO segment_efforts (segment_id, activity_id, start_km, end_km, elapsed,
                    avg_heart_rate, date) VALUES (?1, ?2, 3, 4, ?3, NULL, ?2)",
                rusqlite::params![hill, activity, elapsed],
            )
            .unwrap();
    }
    let segments = iphone.segments().await;
    let detail = route_segments::get(&conn(), hill).unwrap();
    let handed = &segments[0];
    assert_eq!(handed["id"], hill);
    assert_eq!(handed["view"], "Running");
    for (name, value) in [
        ("distance", shape.distance),
        ("elevationGain", shape.elevation_gain),
        ("avgGrade", shape.avg_grade),
        ("maxGrade", shape.max_grade),
        ("minElevation", shape.min_elevation),
        ("maxElevation", shape.max_elevation),
    ] {
        assert_close(&handed[name], &json!(value), name);
    }
    assert_close(
        &handed["points"][0],
        &json!([
            shape.points[0].latitude(),
            shape.points[0].longitude(),
            shape.points[0].elevation(),
            shape.points[0].distance(),
        ]),
        "points[0]",
    );
    assert_eq!(
        handed["points"].as_array().unwrap().len(),
        shape.points.len()
    );
    let efforts = handed["efforts"].as_array().unwrap();
    assert_eq!(efforts.len(), 3);
    for (effort, own) in efforts.iter().zip(&detail.leaderboard) {
        assert_close(&effort["elapsed"], &json!(own.elapsed), "elapsed");
        assert_eq!(effort["rank"], own.rank);
        assert_eq!(effort["date"], own.date);
        assert_close(&effort["startKm"], &json!(own.start_km), "startKm");
        assert_close(&effort["endKm"], &json!(own.end_km), "endKm");
        assert_close(
            &effort["avgHeartRate"],
            &json!(own.avg_heart_rate),
            "avgHeartRate",
        );
        let known = own.activity_id == activity;
        assert_eq!(effort["source"], json!(known.then_some("healthkit")));
        assert_eq!(effort["id"], json!(known.then_some("A1")));
    }
    let ranks: Vec<_> = efforts.iter().map(|e| e["rank"].as_i64()).collect();
    assert_eq!(ranks, [Some(1), Some(1), Some(3)]);
    assert_eq!(segments[1]["efforts"].as_array().unwrap().len(), 1);

    route_segments::rename(&conn(), hill, "Zigzag").unwrap();
    assert_eq!(titles(&iphone.segments().await), ["valley", "Zigzag"]);
    route_segments::delete(&mut conn(), valley).unwrap();
    assert_eq!(titles(&iphone.segments().await), ["Zigzag"]);
    // Without the activity its passes are gone and the others move up.
    iphone.delete("healthkit/A1", run_start()).await;
    let segments = iphone.segments().await;
    assert_eq!(segments[0]["efforts"].as_array().unwrap().len(), 1);
    assert_eq!(segments[0]["efforts"][0]["rank"], 1);
}

impl Iphone {
    async fn put_days(&self, body: &Value) -> StatusCode {
        self.send(Method::PUT, "/v1/daily-values")
            .json(body)
            .send()
            .await
            .unwrap()
            .status()
    }
}

/// Every stored day and its hours.
impl Iphone {
    async fn captions(&self) -> Value {
        let response = self.get("/v1/captions").await;
        assert_eq!(response.status(), StatusCode::OK);
        response.json::<Value>().await.unwrap()["captions"].take()
    }

    async fn caption(&self, activity: &str, changes: &Value) -> StatusCode {
        self.send(Method::PUT, &format!("/v1/captions/{activity}"))
            .json(changes)
            .send()
            .await
            .unwrap()
            .status()
    }
}

/// Saves the edit page of the Mac with this title and comment.
fn edit(mac: &Mac, id: i64, title: &str, comment: &str) {
    let score = activities::get(&mac.host.db().conn().unwrap(), id)
        .unwrap()
        .effect_score;
    save(mac, id, title, comment, score).unwrap();
}

/// Saves the edit page of the Mac with these fields.
fn save(mac: &Mac, id: i64, title: &str, comment: &str, score: Option<u8>) -> AppResult<()> {
    let mut conn = mac.host.db().conn().unwrap();
    let saved = activities::get(&conn, id).unwrap();
    let update = ActivityUpdate {
        id,
        title: title.into(),
        comment: comment.into(),
        type_detail: saved.type_detail,
        date: saved.date.unwrap(),
        duration: saved.duration.unwrap(),
        distance: saved.distance.unwrap(),
        elevation_gain: saved.elevation_gain.unwrap_or(0.0),
        effect_score: score,
    };
    activities::update(&mut conn, &update)
}

fn said(value: Option<&str>, changed: i64) -> Value {
    json!({ "value": value, "changed": changed })
}

#[tokio::test]
async fn the_last_change_of_title_and_comment_wins_each_on_its_own() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    iphone.put_status("healthkit/A1", run_start(), RUN).await;
    let id = mac.seen()[0].1;
    let conn = || mac.host.db().conn().unwrap();
    let stored = || {
        let saved = activities::get(&conn(), id).unwrap();
        (saved.title.unwrap(), saved.comment.unwrap())
    };
    let listed = |title: Value, comment: Value| json!([{ "source": "healthkit", "id": "A1", "title": title, "comment": comment, "effectScore": null }]);
    let ok = StatusCode::NO_CONTENT;
    // The Mac made up the title.
    assert_eq!(iphone.captions().await, json!([]));
    let (made_up, _) = stored();

    let recorded = activities::changed_at(&conn(), id).unwrap();
    for (title, comment, kept) in [
        (said(Some("Hill"), 100), Value::Null, ("Hill", 100, None)),
        // Not later: the Mac keeps its own.
        (
            said(Some("Late"), 100),
            said(Some("Wet"), 5),
            ("Hill", 100, Some(("Wet", 5))),
        ),
        (
            said(Some("Late"), 99),
            said(Some("Mud"), 6),
            ("Hill", 100, Some(("Mud", 6))),
        ),
        (
            said(Some("Lake"), 101),
            said(Some("Old"), 4),
            ("Lake", 101, Some(("Mud", 6))),
        ),
    ] {
        let sent = json!({ "title": title, "comment": comment });
        assert_eq!(iphone.caption("healthkit/A1", &sent).await, ok);
        let comment = kept
            .2
            .map_or(Value::Null, |(text, at)| said(Some(text), at));
        assert_eq!(
            iphone.captions().await,
            listed(said(Some(kept.0), kept.1), comment)
        );
        assert_eq!(stored(), (kept.0.into(), kept.2.map_or("", |c| c.0).into()));
    }

    // Cleared: here it has the title of an import again, which stays unknown to the iPhone.
    let cleared = json!({ "title": said(Some("  "), 102), "comment": said(None, 103) });
    assert_eq!(iphone.caption("healthkit/A1", &cleared).await, ok);
    assert_eq!(stored(), (made_up.clone(), String::new()));
    let none = listed(said(None, 102), said(None, 103));
    assert_eq!(iphone.captions().await, none);
    // The recording is the same as before.
    assert_eq!(activities::changed_at(&conn(), id).unwrap(), recorded);

    // Saved on the Mac without another title or comment.
    edit(&mac, id, &made_up, "");
    assert_eq!(iphone.captions().await, none);
    // Changed on the Mac: only what was, and later, whatever its clock says.
    edit(&mac, id, "Mine", "");
    let caption = iphone.captions().await[0].clone();
    assert_eq!(caption["title"]["value"], "Mine");
    assert!((caption["title"]["changed"].as_i64().unwrap() - now()).abs() < 60);
    assert_eq!(caption["comment"], said(None, 103));
    let ahead = now() + 1000;
    let sent =
        json!({ "title": said(Some("Ahead"), ahead), "comment": said(Some("Ahead"), ahead) });
    iphone.caption("healthkit/A1", &sent).await;
    edit(&mac, id, "Mine", " ");
    assert_eq!(
        iphone.captions().await,
        listed(said(Some("Mine"), ahead + 1), said(None, ahead + 1))
    );

    let invalid = json!({ "title": said(Some("x"), -1) });
    assert_eq!(
        iphone.caption("healthkit/A1", &invalid).await,
        StatusCode::UNPROCESSABLE_ENTITY
    );
}

#[tokio::test]
async fn the_last_correction_of_the_effect_score_wins() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    iphone.put_status("healthkit/A1", run_start(), RUN).await;
    let id = mac.seen()[0].1;
    let conn = || mac.host.db().conn().unwrap();
    let shown = || {
        let score = analysis::effect_score(&conn(), id).unwrap();
        (score.score, score.edited)
    };
    let said = |value: Option<u8>, changed: i64| json!({ "value": value, "changed": changed });
    let listed = |score: Value| json!([{ "source": "healthkit", "id": "A1", "title": null, "comment": null, "effectScore": score }]);
    let calculated = shown();
    assert!(!calculated.1);
    let recorded = activities::changed_at(&conn(), id).unwrap();

    for (sent, kept) in [
        ((Some(9), 100), (Some(9), 100)),
        // Not later: the Mac keeps its own.
        ((Some(3), 100), (Some(9), 100)),
        ((Some(3), 99), (Some(9), 100)),
        ((Some(12), 101), (Some(12), 101)),
        ((None, 102), (None, 102)),
        ((Some(1), 103), (Some(1), 103)),
    ] {
        let changes = json!({ "effectScore": said(sent.0, sent.1) });
        let status = iphone.caption("healthkit/A1", &changes).await;
        assert_eq!(status, StatusCode::NO_CONTENT);
        assert_eq!(iphone.captions().await, listed(said(kept.0, kept.1)));
        let expected = kept.0.map_or(calculated, |score| (score, true));
        assert_eq!(shown(), expected);
    }
    // The recording is the same as before, and a title alone leaves the score.
    assert_eq!(activities::changed_at(&conn(), id).unwrap(), recorded);
    let title = json!({ "title": { "value": "Hill", "changed": 200 } });
    iphone.caption("healthkit/A1", &title).await;
    assert_eq!(shown(), (1, true));

    for invalid in [
        json!({ "value": 0, "changed": 300 }),
        json!({ "value": 13, "changed": 300 }),
        json!({ "value": 7, "changed": -1 }),
    ] {
        let status = iphone
            .caption("healthkit/A1", &json!({ "effectScore": invalid }))
            .await;
        assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);
    }

    let score = async || iphone.captions().await[0]["effectScore"].clone();
    // Saved on the Mac without another score.
    save(&mac, id, "Hill", "", Some(1)).unwrap();
    assert_eq!(score().await, said(Some(1), 103));
    // Changed and cleared there: later, whatever its clock says.
    save(&mac, id, "Hill", "", Some(8)).unwrap();
    assert!((score().await["changed"].as_i64().unwrap() - now()).abs() < 60);
    let ahead = now() + 1000;
    let sent = json!({ "effectScore": said(Some(5), ahead) });
    iphone.caption("healthkit/A1", &sent).await;
    for (value, changed) in [(Some(6), ahead + 1), (None, ahead + 2)] {
        save(&mac, id, "Hill", "", value).unwrap();
        assert_eq!(score().await, said(value, changed));
    }
    assert_eq!(shown(), calculated);
    for invalid in [0, 13] {
        assert!(save(&mac, id, "Hill", "", Some(invalid)).is_err());
    }
    assert_eq!(score().await, said(None, ahead + 2));

    // Imported again it keeps the correction.
    save(&mac, id, "Hill", "", Some(4)).unwrap();
    let later = now() + 2000;
    let answer = iphone.put_status("healthkit/A1", later, RUN).await;
    assert_eq!(answer["status"], "replaced");
    assert_eq!(shown(), (4, true));
}

#[tokio::test]
async fn takes_a_comment_of_any_length() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    iphone.put_status("healthkit/A1", run_start(), RUN).await;
    // More than the server takes if nothing else is said.
    let long = "a".repeat(3 * 1024 * 1024);
    let sent = json!({ "comment": said(Some(&long), 1) });
    let status = iphone.caption("healthkit/A1", &sent).await;
    assert_eq!(status, StatusCode::NO_CONTENT);
    assert_eq!(iphone.captions().await[0]["comment"]["value"], long);
}

fn stored_days(conn: &rusqlite::Connection) -> Vec<Value> {
    let hours = |day: &str| -> Vec<(i64, i64)> {
        conn.prepare("SELECT start, steps FROM daily_steps WHERE day = ?1 ORDER BY start")
            .unwrap()
            .query_map([day], |row| Ok((row.get(0)?, row.get(1)?)))
            .unwrap()
            .collect::<Result<_, _>>()
            .unwrap()
    };
    conn.prepare("SELECT * FROM daily_values ORDER BY day")
        .unwrap()
        .query_map([], |row| {
            let day: String = row.get("day")?;
            let pairs = |json: Option<String>| {
                json.map(|json| serde_json::from_str::<Value>(&json).unwrap())
            };
            Ok(json!({
                "readAt": row.get::<_, i64>("read_at")?,
                "steps": row.get::<_, Option<i64>>("steps")?,
                "hours": hours(&day),
                "training": pairs(row.get("training_steps")?),
                "sleep": row.get::<_, Option<i64>>("sleep_ms")?,
                "periods": pairs(row.get("sleep_periods")?),
                "restingHeartRate": row.get::<_, Option<f64>>("resting_heart_rate")?,
                "hrv": row.get::<_, Option<f64>>("hrv_ms")?,
                "weight": row.get::<_, Option<f64>>("weight_kg")?,
                "vo2max": row.get::<_, Option<f64>>("vo2max")?,
                "day": day,
            }))
        })
        .unwrap()
        .collect::<Result<_, _>>()
        .unwrap()
}

#[tokio::test]
async fn daily_values_are_stored_once_a_day() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    let conn = || mac.host.db().conn().unwrap();
    let ok = StatusCode::NO_CONTENT;
    // 23 hours, as the clocks changed.
    let hours: Vec<_> = (0..23)
        .map(|hour| (1_774_738_800 + hour * 3600, hour))
        .collect();
    let day = json!({
        "day": "2026-03-29", "steps": 253, "hours": hours, "training": [[1_774_774_800, 7]],
        "sleep": { "milliseconds": 25_260_500, "periods": [[1_774_733_000, 1_774_760_000]] },
        "restingHeartRate": 48.0, "hrv": 61.25, "weight": 70.4, "vo2max": 51.3
    });
    let empty = json!({ "day": "2026-03-28" });
    let sent = |days: Value| json!({ "readAt": 1_774_800_000, "days": days });
    assert_eq!(iphone.put_days(&sent(json!([day, empty]))).await, ok);
    let stored = |day: &str, hours: &Value, steps: Option<i64>| {
        json!({
            "day": day, "readAt": 1_774_800_000, "steps": steps, "hours": hours, "training": null,
            "sleep": null, "periods": null, "restingHeartRate": null, "hrv": null, "weight": null, "vo2max": null
        })
    };
    let nothing = stored("2026-03-28", &json!([]), None);
    let whole = json!({
        "day": "2026-03-29", "readAt": 1_774_800_000, "steps": 253, "hours": hours,
        "training": [[1_774_774_800, 7]], "sleep": 25_260_500, "periods": [[1_774_733_000, 1_774_760_000]],
        "restingHeartRate": 48.0, "hrv": 61.25, "weight": 70.4, "vo2max": 51.3
    });
    assert_eq!(stored_days(&conn()), [nothing.clone(), whole.clone()]);

    // Again, and then with fewer hours and values: nothing of before is left.
    assert_eq!(iphone.put_days(&sent(json!([day]))).await, ok);
    assert_eq!(stored_days(&conn()), [nothing.clone(), whole]);
    let less = json!({ "day": "2026-03-29", "steps": 5, "hours": [[1_774_738_800, 5]] });
    assert_eq!(iphone.put_days(&sent(json!([less]))).await, ok);
    let replaced = stored("2026-03-29", &json!([[1_774_738_800, 5]]), Some(5));
    let after = [nothing, replaced];
    assert_eq!(stored_days(&conn()), after);

    // With one that can't be right none is taken.
    for wrong in [
        json!({ "day": "2026-3-30" }),
        json!({ "day": "30.03.2026" }),
        json!({ "day": "2026-03-30", "steps": -1 }),
        json!({ "day": "2026-03-30", "weight": -0.5 }),
        json!({ "day": "2026-03-30", "hours": [[1, -1]] }),
        json!({ "day": "2026-03-30", "training": [[1, -1]] }),
        json!({ "day": "2026-03-30", "sleep": { "milliseconds": 1, "periods": [[2, 1]] } }),
    ] {
        let status = iphone.put_days(&sent(json!([day, wrong]))).await;
        assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY, "{wrong}");
        assert_eq!(stored_days(&conn()), after);
    }

    // Steps are known from the first day on.
    let known = daily_values::steps(&conn()).unwrap();
    let date = |day| chrono::NaiveDate::from_ymd_opt(2026, 3, day).unwrap();
    assert_eq!(
        known,
        Some(KnownSteps {
            first: date(28),
            as_of: 1_774_800_000,
            days: vec![(date(29), 5)]
        })
    );
}

#[tokio::test]
async fn takes_the_daily_values_of_years_at_once() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    let first = chrono::NaiveDate::from_ymd_opt(2020, 1, 1).unwrap();
    let hours: Vec<_> = (0..24)
        .map(|hour| (1_774_738_800 + hour * 3600, 1000 + hour))
        .collect();
    let days: Vec<_> = first
        .iter_days()
        .take(3650)
        .map(|day| {
            json!({
                "day": day.to_string(), "steps": 24_276, "hours": hours,
                "sleep": { "milliseconds": 25_260_500, "periods": [[1_774_733_000, 1_774_760_000]] },
                "restingHeartRate": 48.0, "hrv": 61.25, "weight": 70.4, "vo2max": 51.3
            })
        })
        .collect();
    let status = iphone.put_days(&json!({ "readAt": 1, "days": days })).await;
    assert_eq!(status, StatusCode::NO_CONTENT);
    assert_eq!(count(&mac.host.db().conn().unwrap(), "daily_values"), 3650);
}

#[tokio::test]
async fn daily_values_are_deleted_when_asked_for() {
    let mac = Mac::switched_on();
    let body = json!({
        "readAt": 1, "days": [{ "day": "2026-03-29", "steps": 5, "hours": [[1, 5]] }]
    });
    let counts = || {
        let conn = mac.host.db().conn().unwrap();
        (count(&conn, "daily_values"), count(&conn, "daily_steps"))
    };

    // By the iPhone.
    let iphone = Iphone::paired(&mac).await;
    iphone.put_days(&body).await;
    assert_eq!(counts(), (1, 1));
    let response = iphone.send(Method::DELETE, "/v1/daily-values");
    assert_eq!(
        response.send().await.unwrap().status(),
        StatusCode::NO_CONTENT
    );
    assert_eq!(counts(), (0, 0));

    // Disconnecting keeps them, unless the user wants something else.
    iphone.put_days(&body).await;
    mac.service.disconnect(false).unwrap();
    assert_eq!(counts(), (1, 1));
    assert_eq!(iphone.put_days(&body).await, StatusCode::UNAUTHORIZED);
    Iphone::paired(&mac).await;
    mac.service.disconnect(true).unwrap();
    assert_eq!(counts(), (0, 0));
    assert_eq!(mac.service.status().unwrap().paired, None);
}

/// Eight weeks up to a race over 10 km, as the iPhone sends it.
fn plan(name: &str) -> Value {
    json!({
        "name": name, "target": "race", "distance": 10.0, "targetTime": 2700,
        "start": "2023-11-13", "weeks": 8, "days": [1, 3, 6], "longDay": 6,
        "baseline": { "weeklyKm": 20.5, "vdot": 45.0, "later": 1 }, "goal": null,
        "archived": false, "created": 42
    })
}

fn session(plan: &str, date: &str) -> Value {
    json!({
        "plan": plan, "date": date, "week": 0, "phase": "base", "kind": "intervals",
        "distance": 5.0, "pace": { "fast": 230.0, "slow": 240.0 },
        "structure": { "reps": 4, "metres": 1000, "rest": 90 }, "note": "", "edited": false,
        "skipped": false, "activity": null, "unlinked": false
    })
}

#[tokio::test]
async fn plans_and_sessions_are_exchanged_with_goal_and_linked_run() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    let conn = || mac.host.db().conn().unwrap();
    let ok = StatusCode::NO_CONTENT;
    iphone.put_status("healthkit/A1", run_start(), RUN).await;
    let run = mac.seen()[0].1;
    iphone.put_goal("g1", 5, &weekly("Weekly")).await;

    let mut sent = plan("Autumn");
    sent["goal"] = json!("g1");
    assert_eq!(iphone.put_gear("plans/p1", 5, &sent).await, ok);
    let mut linked = session("p1", "2023-11-14");
    linked["activity"] = json!({ "source": "healthkit", "id": "A1" });
    assert_eq!(iphone.put_gear("sessions/s1", 6, &linked).await, ok);
    assert_eq!(
        iphone.gear("plans").await,
        json!({ "entries": [{ "id": "p1", "changed": 5, "value": sent }], "deleted": [] })
    );
    assert_eq!(
        iphone.gear("sessions").await,
        json!({ "entries": [{ "id": "s1", "changed": 6, "value": linked }], "deleted": [] })
    );
    let detail = || {
        let id = training::list(&conn(), now(), true).unwrap()[0].plan.id;
        training::detail(&conn(), id, now()).unwrap()
    };
    assert_eq!(detail().goal.unwrap().name, "Weekly");
    assert_eq!(detail().sessions[0].run.as_ref().unwrap().id, run);

    // Only a later change counts, for each session on its own.
    let mut skipped = session("p1", "2023-11-15");
    skipped["skipped"] = json!(true);
    for (changed, kept) in [(6, &linked), (7, &skipped)] {
        assert_eq!(iphone.put_gear("sessions/s1", changed, &skipped).await, ok);
        assert_eq!(&iphone.gear("sessions").await["entries"][0]["value"], kept);
    }
    assert_eq!(iphone.put_gear("plans/p1", 8, &plan("Renamed")).await, ok);
    assert_eq!(detail().summary.plan.name, "Renamed");
    assert!(detail().goal.is_none());

    // With the run its link goes, as a change the iPhone gets.
    assert_eq!(iphone.put_gear("sessions/s1", 9, &linked).await, ok);
    activities::delete(&mut conn(), run).unwrap();
    let unlinked = iphone.gear("sessions").await["entries"][0].clone();
    assert_eq!(unlinked["value"]["activity"], Value::Null);
    assert!(unlinked["changed"].as_i64() > Some(9));
}

#[tokio::test]
async fn a_linked_run_without_a_name_keeps_no_session_from_the_iphone() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    iphone.put_status("healthkit/A1", run_start(), RUN).await;
    iphone.put_gear("plans/p1", 5, &plan("Autumn")).await;
    let other = session("p1", "2023-11-16");
    iphone.put_gear("sessions/s2", 5, &other).await;
    let mut linked = session("p1", "2023-11-14");
    linked["activity"] = json!({ "source": "healthkit", "id": "A1" });
    iphone.put_gear("sessions/s1", 6, &linked).await;
    // As one entered by hand, without a file. The connection is given back at once.
    let changed = mac.host.db().conn().unwrap().execute(
        "UPDATE activities SET source = 'file', source_id = NULL, file_id = NULL",
        [],
    );
    assert_eq!(changed.unwrap(), 1);
    let entries = iphone.gear("sessions").await["entries"].clone();
    let value = |id: &str| {
        let all = entries.as_array().unwrap();
        all.iter().find(|entry| entry["id"] == id).unwrap()["value"].clone()
    };
    linked["activity"] = Value::Null;
    assert_eq!((value("s1"), value("s2")), (linked, other));
}

#[tokio::test]
async fn a_deleted_plan_takes_its_sessions_along() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    let conn = || mac.host.db().conn().unwrap();
    for deleted_on_the_mac in [true, false] {
        let name = if deleted_on_the_mac { "m" } else { "i" };
        iphone
            .put_gear(&format!("plans/{name}"), 5, &plan("Autumn"))
            .await;
        for day in ["2023-11-14", "2023-11-16"] {
            let path = format!("sessions/{name}{day}");
            let sent = iphone.put_gear(&path, 5, &session(name, day)).await;
            assert_eq!(sent, StatusCode::NO_CONTENT);
        }
        if deleted_on_the_mac {
            let id = training::list(&conn(), now(), true).unwrap()[0].plan.id;
            training::delete(&conn(), id).unwrap();
        } else {
            let path = format!("/v1/entries/plans/{name}");
            let gone = iphone.send(Method::DELETE, &path).send().await.unwrap();
            assert_eq!(gone.status(), StatusCode::NO_CONTENT);
        }
        assert_eq!(count(&conn(), "training_sessions"), 0);
    }
    assert_eq!(iphone.gear("plans").await["deleted"], json!(["m", "i"]));
    assert_eq!(
        iphone.gear("sessions").await,
        json!({
            "entries": [],
            "deleted": ["m2023-11-14", "m2023-11-16", "i2023-11-14", "i2023-11-16"]
        })
    );
}

#[tokio::test]
async fn sessions_wait_for_their_plan_and_run_and_unknown_training_is_refused() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    let waits = StatusCode::NOT_FOUND;
    let refused = StatusCode::UNPROCESSABLE_ENTITY;
    let mut linked = session("p1", "2023-11-14");
    linked["activity"] = json!({ "source": "healthkit", "id": "unknown" });
    assert_eq!(iphone.put_gear("sessions/s1", 5, &linked).await, waits);
    iphone.put_gear("plans/p1", 5, &plan("Autumn")).await;
    assert_eq!(iphone.put_gear("sessions/s1", 5, &linked).await, waits);

    for (field, value) in [
        ("added", json!(1)),
        ("target", json!("triathlon")),
        ("name", json!(" ")),
        ("start", json!("2023-11-1")),
        ("weeks", json!(0)),
        ("weeks", json!(53)),
        ("days", json!([7])),
        ("distance", json!(0)),
    ] {
        let mut sent = plan("Autumn");
        sent[field] = value;
        assert_eq!(
            iphone.put_gear("plans/p2", 5, &sent).await,
            refused,
            "{field}"
        );
    }
    for (field, value) in [
        ("added", json!(1)),
        ("kind", json!("hills")),
        ("phase", json!("rest")),
        ("date", json!("today")),
        ("week", json!(52)),
        ("distance", json!(0)),
        ("pace", json!({ "fast": 300, "slow": 200 })),
        ("structure", json!({ "reps": 1, "rest": 0, "added": 1 })),
    ] {
        let mut sent = session("p1", "2023-11-14");
        sent[field] = value;
        assert_eq!(
            iphone.put_gear("sessions/s2", 5, &sent).await,
            refused,
            "{field}"
        );
    }
    let conn = mac.host.db().conn().unwrap();
    assert_eq!(count(&conn, "training_plans"), 1);
    assert_eq!(count(&conn, "training_sessions"), 0);
}

impl Mac {
    fn last_error(&self) -> Option<IphoneError> {
        self.service.status().unwrap().last_error
    }

    /// As with a database that something else has damaged.
    fn lose(&self, table: &str) {
        let conn = self.host.db().conn().unwrap();
        conn.execute_batch(&format!("DROP TABLE {table}")).unwrap();
    }
}

#[tokio::test]
async fn a_failed_request_is_kept_until_the_next_sync() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    iphone.changes(0).await;
    assert_eq!(mac.last_error(), None);

    mac.lose("goals");
    let response = iphone.get("/v1/goals").await;
    assert_eq!(response.status(), StatusCode::INTERNAL_SERVER_ERROR);
    // What is wrong with the database is the Mac's business.
    let answer: Value = response.json().await.unwrap();
    assert_eq!(answer, json!({ "error": "internal error" }));
    let error = mac.last_error().unwrap();
    assert_eq!(
        (error.step, error.path.as_str(), error.status),
        (Some(IphoneSyncStep::Goals), "GET /v1/goals", 500)
    );
    assert!(error.message.contains("no such table"), "{}", error.message);
    assert!((error.time - now()).abs() < 60);

    // The later steps work, which mends nothing.
    iphone.segments().await;
    assert_eq!(mac.last_error(), Some(error));
    iphone.changes(0).await;
    assert_eq!(mac.last_error(), None);
}

#[tokio::test]
async fn a_failure_of_the_details_lasts_as_long_as_its_sync() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    let refused = async || {
        let request = iphone.send(Method::PUT, "/v1/details");
        let response = request.json(&json!({ "weight": {} })).send().await;
        assert_eq!(response.unwrap().status(), StatusCode::UNPROCESSABLE_ENTITY);
    };
    let step = || mac.last_error().map(|error| error.step);
    let details = Some(Some(IphoneSyncStep::Details));
    refused().await;
    // The activities follow in the same sync.
    iphone.changes(0).await;
    assert_eq!(step(), details);
    iphone.changes(0).await;
    assert_eq!(step(), None);

    refused().await;
    iphone.changes(0).await;
    iphone.get("/v1/details").await;
    assert_eq!(step(), None);
}

#[tokio::test]
async fn keeps_only_what_is_a_failure() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;

    // Waits for its plan; a kind and a path only a later app knows.
    let waiting = iphone
        .send(Method::PUT, "/v1/entries/sessions/a")
        .json(&json!({ "changed": 1, "value": session("none", "2026-01-05") }))
        .send()
        .await
        .unwrap();
    assert_eq!(waiting.status(), StatusCode::NOT_FOUND);
    // The title waits for its activity.
    let caption = json!({ "title": { "value": "Hill", "changed": 1 } });
    let sent = iphone.caption("healthkit/none", &caption).await;
    assert_eq!(sent, StatusCode::NOT_FOUND);
    for path in ["/v1/entries/later", "/v1/later"] {
        assert_eq!(iphone.get(path).await.status(), StatusCode::NOT_FOUND);
    }
    // Not the paired iPhone.
    let stranger = Iphone::near(&mac).get("/v1/goals").await;
    assert_eq!(stranger.status(), StatusCode::UNAUTHORIZED);
    assert_eq!(mac.last_error(), None);

    let missing = iphone.get("/v1/activities/file/none").await;
    assert_eq!(missing.status(), StatusCode::NOT_FOUND);
    let error = mac.last_error().unwrap();
    assert_eq!(
        (error.step, error.path.as_str(), error.status),
        (
            Some(IphoneSyncStep::Activities),
            "GET /v1/activities/file/none",
            404
        )
    );

    // One that isn't as agreed is answered before it is read.
    let status = iphone.put_days(&json!({ "days": 1 })).await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);
    let error = mac.last_error().unwrap();
    assert_eq!(error.step, Some(IphoneSyncStep::DailyValues));
    assert!(error.message.contains("days"), "{}", error.message);
}

#[tokio::test]
async fn a_failure_goes_with_its_iphone() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    mac.lose("goals");
    iphone.get("/v1/goals").await;
    assert!(mac.last_error().is_some());
    mac.service.switch(false).unwrap();
    assert!(mac.last_error().is_some());
    mac.service.disconnect(false).unwrap();
    assert_eq!(mac.last_error(), None);
    mac.service.switch(true).unwrap();
    Iphone::paired(&mac).await;
    assert_eq!(mac.last_error(), None);
}

#[tokio::test]
async fn a_request_that_fails_after_disconnecting_is_not_kept() {
    let mac = Mac::switched_on();
    let iphone = Iphone::paired(&mac).await;
    mac.lose("activities");
    iphone.get("/v1/activities?since=0").await;
    assert!(mac.last_error().is_some());

    // It waits for the database until the iPhone is disconnected.
    let (is_held, held) = std::sync::mpsc::channel();
    let (release, released) = std::sync::mpsc::channel::<()>();
    let host = mac.host.clone();
    let holder = std::thread::spawn(move || {
        let _conn = host.db().conn().unwrap();
        is_held.send(()).unwrap();
        released.recv().unwrap();
    });
    held.recv().unwrap();
    let request = iphone.send(Method::GET, "/v1/activities?since=0").send();
    let request = tokio::spawn(request);
    // It has arrived once it has cleared what failed before.
    for _ in 0..500 {
        if mac.last_error().is_none() {
            break;
        }
        tokio::time::sleep(std::time::Duration::from_millis(10)).await;
    }
    assert_eq!(mac.last_error(), None);
    mac.service.disconnect(false).unwrap();
    release.send(()).unwrap();
    holder.join().unwrap();
    assert_eq!(
        request.await.unwrap().unwrap().status(),
        StatusCode::INTERNAL_SERVER_ERROR
    );
    assert_eq!(mac.last_error(), None);
}

#[tokio::test]
async fn a_sync_asked_for_on_the_mac_is_told_the_iphone_once() {
    let mac = Mac::switched_on();
    assert!(mac.service.request_sync().is_err());
    assert_eq!(
        Iphone::near(&mac).get("/v1/sync").await.status(),
        StatusCode::UNAUTHORIZED
    );
    let iphone = Iphone::paired(&mac).await;
    let status = || mac.service.status().unwrap();
    let state = || (status().connected, status().sync_wanted);
    // Paired, but nothing was heard from it since.
    assert_eq!(state(), (false, false));
    let is_wanted = async || {
        let answer = iphone.get("/v1/sync").await;
        assert_eq!(answer.status(), StatusCode::OK);
        answer.json::<Value>().await.unwrap()["wanted"]
            .as_bool()
            .unwrap()
    };
    assert!(!is_wanted().await);
    assert_eq!(state(), (true, false));

    mac.service.request_sync().unwrap();
    assert_eq!(state(), (true, true));
    assert!(is_wanted().await);
    // Until the iPhone says that it began.
    assert_eq!(state(), (true, true));
    let progress = json!({
        "id": "a", "phase": "activities", "done": 0, "total": 0, "startedAt": now()
    });
    assert_eq!(iphone.tell(&progress).await, StatusCode::NO_CONTENT);
    assert!(status().syncing.is_some());
    assert_eq!(state(), (true, false));
    // It asks again only when that is over, even if it didn't say so.
    assert!(!is_wanted().await);
    assert_eq!(status().syncing, None);

    mac.service.request_sync().unwrap();
    mac.service.switch(false).unwrap();
    assert_eq!(state(), (false, false));
    assert!(mac.service.request_sync().is_err());
}

#[tokio::test]
async fn listens_on_the_same_port_again_unless_it_is_taken() {
    let mac = Mac::switched_on();
    let port = mac.port();
    // As long as the first one runs, it is taken.
    let other = Mac::started_with(mac.host.clone(), mac.store.clone());
    other.service.switch(true).unwrap();
    assert_ne!(other.port(), port);

    let free = std::net::TcpListener::bind((Ipv4Addr::LOCALHOST, 0)).unwrap();
    let known = free.local_addr().unwrap().port();
    drop(free);
    let store = MemoryStore::default();
    store.set_port(known).unwrap();
    let again = Mac::started_with(mac.host.clone(), store);
    again.service.switch(true).unwrap();
    assert_eq!(again.port(), known);
}
