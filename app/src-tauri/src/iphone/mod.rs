//! The service the iPhone app pairs with, exchanges activities, goals, gear and the user's details
//! through, sends its daily values to, and gets the segments from, in the local network only. It listens
//! and is announced only while pairing is switched on. Protocol and reasons are in
//! `docs/adr/0009-local-network-connection.md`, `docs/adr/0015-sync-in-both-directions.md`,
//! `docs/adr/0016-daily-values-from-the-iphone.md`, `docs/adr/0017-sync-progress-and-result.md` and
//! `docs/adr/0023-the-mac-asks-for-a-sync.md`.

mod bonjour;
mod failure;
mod pairing;
mod progress;
mod server;
mod spake2;
mod store;

use std::{
    net::{Ipv4Addr, SocketAddr, TcpListener},
    path::Path,
    sync::{Arc, Mutex, MutexGuard},
    time::Instant,
};

use aws_lc_rs::rand;
use axum_server::{Handle, tls_rustls::RustlsConfig};
use rustls::{ServerConfig, pki_types::PrivatePkcs8KeyDer, version::TLS13};
use serde::Serialize;
use ts_rs::TS;

pub use self::progress::IphoneSyncProgress;
use self::{
    bonjour::{Announce, Bonjour},
    failure::{IphoneError, LastFailure},
    pairing::{Confirmed, Failure, Pairing},
    progress::{IphoneSyncResult, Report, SyncState},
    store::{Device, Identity, Secrets, Store, System},
};
use crate::{
    db::{Db, daily_values},
    error::{AppError, AppResult},
    importer::WeatherPoint,
};

/// What the service needs from the app.
pub trait Host: Send + Sync + 'static {
    fn db(&self) -> &Db;
    fn data_dir(&self) -> &Path;
    fn language(&self) -> String;
    /// An activity from the iPhone was added.
    fn imported(&self, activity_id: i64, weather: Option<WeatherPoint>);
    /// The iPhone's version of an activity took the place of the one here.
    fn replaced(&self, activity_id: i64, weather: Option<WeatherPoint>);
    /// The iPhone told how far its sync is, or with `None` that it has ended.
    fn syncing(&self, progress: Option<&IphoneSyncProgress>);
}

#[derive(Default)]
struct State {
    /// Read from the keychain once, when first needed.
    secrets: Option<Secrets>,
    pairing: Pairing,
    failure: LastFailure,
    sync: SyncState,
}

impl State {
    fn is_paired(&self) -> bool {
        self.secrets.as_ref().is_some_and(|s| s.device.is_some())
    }

    /// Whether the report still counts: the iPhone can have been disconnected meanwhile.
    fn take_report(&mut self, report: Report, now: Instant) -> bool {
        if self.is_paired() {
            self.sync.take(report, now);
        }
        self.is_paired()
    }
}

/// Shared by the commands and the requests of the iPhone.
struct Shared {
    host: Box<dyn Host>,
    store: Box<dyn Store>,
    state: Mutex<State>,
}

impl Shared {
    fn state(&self) -> AppResult<MutexGuard<'_, State>> {
        let mut state = self
            .state
            .lock()
            .map_err(|_| AppError::Invalid("pairing stopped after an error".into()))?;
        if state.secrets.is_none() {
            state.secrets = self.store.secrets()?;
        }
        Ok(state)
    }

    fn is_paired(&self) -> AppResult<bool> {
        Ok(self.state()?.is_paired())
    }

    /// Whether `token` is the paired iPhone's.
    fn knows(&self, token: &[u8]) -> AppResult<bool> {
        Ok(self
            .state()?
            .secrets
            .as_ref()
            .and_then(|s| s.device.as_ref())
            .is_some_and(|d| d.has_token(token)))
    }

    /// Stores another paired device, or none.
    fn set_device(&self, state: &mut State, device: Option<Device>) -> AppResult<()> {
        if let Some(secrets) = &state.secrets {
            let secrets = Secrets {
                identity: secrets.identity.clone(),
                device,
            };
            self.store.save(&secrets)?;
            state.secrets = Some(secrets);
            // Those of another iPhone.
            state.failure = LastFailure::default();
            state.sync = SyncState::default();
        }
        Ok(())
    }

    fn confirm(&self, id: &str, confirmation: &[u8]) -> AppResult<Confirmed> {
        let mut state = self.state()?;
        let confirmed = state.pairing.confirm(id, confirmation, Instant::now())?;
        if let Confirmed::Paired(name, token) = &confirmed {
            self.set_device(&mut state, Some(Device::new(name.clone(), token)))?;
        }
        Ok(confirmed)
    }
}

#[derive(Debug, Clone, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct PairedIphone {
    pub name: String,
    /// Unix timestamp.
    #[ts(type = "number")]
    pub paired_at: i64,
    /// When it last synced, Unix timestamp; `None` until it did.
    #[ts(type = "number | null")]
    pub last_sync: Option<i64>,
}

/// An iPhone showing its code.
#[derive(Debug, Clone, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct IphoneRequest {
    pub id: String,
    pub name: String,
    /// The entered code is being checked.
    pub checking: bool,
    pub tries_left: usize,
    /// A code entered before was wrong.
    pub wrong_code: bool,
}

#[derive(Debug, Clone, Copy, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub enum IphoneFailure {
    TooManyTries,
    Expired,
}

#[derive(Debug, Clone, PartialEq, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct IphoneStatus {
    /// The service runs, so an iPhone can find it.
    pub on: bool,
    pub paired: Option<PairedIphone>,
    /// The app is open on the paired iPhone and reaches this Mac. Being paired doesn't say that.
    pub connected: bool,
    /// A sync was asked for here and hasn't begun yet.
    pub sync_wanted: bool,
    pub request: Option<IphoneRequest>,
    /// Why the last code can't be used any more.
    pub failure: Option<IphoneFailure>,
    /// What failed in the last sync since the app was started, until the next one begins.
    pub last_error: Option<IphoneError>,
    /// How far the running sync is; `None` without one, or if the iPhone doesn't say.
    pub syncing: Option<IphoneSyncProgress>,
    /// How the last sync since the app was started ended.
    pub last_result: Option<IphoneSyncResult>,
}

/// The listening service; dropping it stops it.
struct Running {
    handle: Handle<SocketAddr>,
    _announced: Box<dyn Send>,
}

impl Drop for Running {
    fn drop(&mut self) {
        self.handle.shutdown();
    }
}

pub struct Service {
    shared: Arc<Shared>,
    announcer: Box<dyn Announce>,
    address: SocketAddr,
    running: Mutex<Option<Running>>,
}

impl Service {
    pub fn new(host: impl Host) -> Self {
        // Any free port the first time; Bonjour tells which. Not IPv6, whose addresses may be
        // reachable from the internet.
        let address = (Ipv4Addr::UNSPECIFIED, 0).into();
        Self::with(host, System, Bonjour, address)
    }

    fn with(
        host: impl Host,
        store: impl Store + 'static,
        announcer: impl Announce + 'static,
        address: SocketAddr,
    ) -> Self {
        Self {
            shared: Arc::new(Shared {
                host: Box::new(host),
                store: Box::new(store),
                state: Mutex::default(),
            }),
            announcer: Box::new(announcer),
            address,
            running: Mutex::default(),
        }
    }

    fn running(&self) -> AppResult<MutexGuard<'_, Option<Running>>> {
        self.running
            .lock()
            .map_err(|_| AppError::Invalid("pairing stopped after an error".into()))
    }

    /// Starts the service again if pairing was left switched on. Call within the async runtime.
    pub fn resume(&self) -> AppResult<()> {
        if self.shared.store.switched_on()? {
            self.start()?;
        }
        Ok(())
    }

    /// Switches pairing on or off, for the next start of the app too. Call within the async
    /// runtime.
    pub fn switch(&self, on: bool) -> AppResult<()> {
        if on {
            self.start()?;
        } else {
            *self.running()? = None;
            let mut state = self.shared.state()?;
            state.pairing = Pairing::default();
            state.sync.stop();
        }
        self.shared.store.switch(on)
    }

    fn start(&self) -> AppResult<()> {
        let mut running = self.running()?;
        if running.is_some() {
            return Ok(());
        }
        let identity = self.identity()?;
        let listener = self.listen()?;
        listener.set_nonblocking(true)?;
        let port = listener.local_addr()?.port();
        let handle = Handle::new();
        let server = axum_server::from_tcp_rustls(listener, tls(&identity)?)?
            .handle(handle.clone())
            .serve(server::router(self.shared.clone()).into_make_service());
        tokio::spawn(server);
        let id = hex(&identity.fingerprint()?[..8]);
        // Stops the server again when it can't be announced.
        let mut started = Running {
            handle,
            _announced: Box::new(()),
        };
        started._announced = self.announcer.announce(port, &id)?;
        *running = Some(started);
        Ok(())
    }

    /// Listens on the port of the last time: the network can tell the iPhone that one for a while
    /// after a restart. If it is taken, on any free one.
    fn listen(&self) -> AppResult<TcpListener> {
        let store = &self.shared.store;
        if let Some(port) = store.port()?
            && let Ok(listener) = TcpListener::bind((self.address.ip(), port))
        {
            return Ok(listener);
        }
        let listener = TcpListener::bind(self.address)?;
        if let Err(e) = store.set_port(listener.local_addr()?.port()) {
            // Only the next start uses another one then.
            eprintln!("noting the port for the iPhone failed: {e}");
        }
        Ok(listener)
    }

    /// The Mac's certificate, made the first time.
    fn identity(&self) -> AppResult<Identity> {
        let mut state = self.shared.state()?;
        if let Some(secrets) = &state.secrets {
            return Ok(secrets.identity.clone());
        }
        let secrets = Secrets {
            identity: Identity::create()?,
            device: None,
        };
        self.shared.store.save(&secrets)?;
        let identity = secrets.identity.clone();
        state.secrets = Some(secrets);
        Ok(identity)
    }

    pub fn status(&self) -> AppResult<IphoneStatus> {
        let on = self.running()?.is_some();
        let now = Instant::now();
        let mut state = self.shared.state()?;
        let request = state.pairing.waiting(now);
        let last_sync = self.shared.store.last_sync()?;
        Ok(IphoneStatus {
            on,
            paired: state
                .secrets
                .as_ref()
                .and_then(|s| s.device.as_ref())
                .map(|d| PairedIphone {
                    name: d.name.clone(),
                    paired_at: d.paired_at,
                    // An earlier one was that of another iPhone.
                    last_sync: last_sync.filter(|time| *time >= d.paired_at),
                }),
            connected: on && state.sync.is_connected(now),
            sync_wanted: state.sync.is_wanted(),
            request: request.map(|r| IphoneRequest {
                id: r.id,
                name: r.device,
                checking: r.checking,
                tries_left: r.tries_left,
                wrong_code: r.wrong_code,
            }),
            failure: state.pairing.failure().map(|f| match f {
                Failure::TooManyTries => IphoneFailure::TooManyTries,
                Failure::Expired => IphoneFailure::Expired,
            }),
            last_error: state.failure.error().cloned(),
            syncing: state.sync.running(now).cloned(),
            last_result: state.sync.result().cloned(),
        })
    }

    /// Asks the paired iPhone for a sync. It begins when the app is open there.
    pub fn request_sync(&self) -> AppResult<()> {
        let on = self.running()?.is_some();
        let mut state = self.shared.state()?;
        if !on || !state.is_paired() {
            return Err(AppError::Invalid("no iPhone can connect".into()));
        }
        state.sync.wish();
        Ok(())
    }

    /// The code shown by the iPhone that made `request`.
    pub fn enter_code(&self, request: &str, code: &str) -> AppResult<()> {
        let mut state = self.shared.state()?;
        let Some(secrets) = &state.secrets else {
            return Err(AppError::NotFound("pairing request".into()));
        };
        let fingerprint = secrets.identity.fingerprint()?;
        state
            .pairing
            .enter_code(request, code, &fingerprint, Instant::now())
    }

    /// Forgets the paired iPhone; its token no longer works from now on. Then deletes the daily values
    /// it sent, if the user wants that.
    pub fn disconnect(&self, deletes_daily_values: bool) -> AppResult<()> {
        self.shared.set_device(&mut *self.shared.state()?, None)?;
        if deletes_daily_values {
            daily_values::delete(&mut *self.shared.host.db().conn()?)?;
        }
        Ok(())
    }
}

/// TLS 1.3 with the Mac's own certificate.
fn tls(identity: &Identity) -> AppResult<RustlsConfig> {
    let invalid = |e: rustls::Error| AppError::Invalid(format!("certificate: {e}"));
    let provider = Arc::new(rustls::crypto::aws_lc_rs::default_provider());
    let config = ServerConfig::builder_with_provider(provider)
        .with_protocol_versions(&[&TLS13])
        .map_err(invalid)?
        .with_no_client_auth()
        .with_single_cert(
            vec![identity.certificate()?.into()],
            PrivatePkcs8KeyDer::from(identity.key()?).into(),
        )
        .map_err(invalid)?;
    Ok(RustlsConfig::from_config(Arc::new(config)))
}

fn hex(bytes: &[u8]) -> String {
    bytes.iter().map(|b| format!("{b:02x}")).collect()
}

/// An ID nobody can guess, for a pairing request.
fn random_id() -> AppResult<String> {
    let mut id = [0; 16];
    rand::fill(&mut id).map_err(|_| AppError::Invalid("no random numbers".into()))?;
    Ok(hex(&id))
}

#[cfg(test)]
mod tests;
