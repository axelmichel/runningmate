//! What has to survive a restart: the Mac's certificate with its key and the paired iPhone, in
//! the system keychain, and whether pairing is switched on, on which port and when the iPhone last synced, in
//! `sync.json`.

use std::path::Path;

use base64::{Engine, engine::general_purpose::STANDARD as BASE64};
use keyring::Entry;
use serde::{Deserialize, Serialize};

use super::pairing;
use crate::{
    error::{AppError, AppResult},
    paths, sync,
};

const SERVICE: &str = "runningmate";
/// That of another data folder than the usual one is followed by its path, see [`entry_name`].
const ENTRY: &str = "iphone_pairing";
/// Key in `sync.json`: "on" or "off".
const SWITCH_KEY: &str = "iphone_pairing";
/// Key in `sync.json`: Unix seconds.
const LAST_SYNC_KEY: &str = "last_iphone_sync";
/// Key in `sync.json`.
const PORT_KEY: &str = "iphone_port";

/// The Mac's certificate and private key, made once. The iPhone recognises the Mac by it.
#[derive(Clone, Serialize, Deserialize)]
pub struct Identity {
    /// DER, Base64.
    certificate: String,
    /// PKCS #8 DER, Base64.
    key: String,
}

impl Identity {
    pub fn create() -> AppResult<Self> {
        let made = rcgen::generate_simple_self_signed(["runningmate.local".to_string()])
            .map_err(|e| AppError::Invalid(format!("certificate: {e}")))?;
        Ok(Self {
            certificate: BASE64.encode(made.cert.der()),
            key: BASE64.encode(made.signing_key.serialized_der()),
        })
    }

    pub fn certificate(&self) -> AppResult<Vec<u8>> {
        decode(&self.certificate)
    }

    pub fn key(&self) -> AppResult<Vec<u8>> {
        decode(&self.key)
    }

    pub fn fingerprint(&self) -> AppResult<[u8; 32]> {
        Ok(pairing::fingerprint(&self.certificate()?))
    }
}

fn decode(text: &str) -> AppResult<Vec<u8>> {
    BASE64
        .decode(text)
        .map_err(|e| AppError::Invalid(format!("stored certificate: {e}")))
}

#[derive(Clone, Serialize, Deserialize)]
pub struct Device {
    pub name: String,
    /// Unix seconds.
    pub paired_at: i64,
    /// SHA-256 of its token, Base64; the token itself only the iPhone has.
    pub token_hash: String,
}

impl Device {
    pub fn new(name: String, token: &[u8]) -> Self {
        Self {
            name,
            paired_at: chrono::Utc::now().timestamp(),
            token_hash: BASE64.encode(pairing::fingerprint(token)),
        }
    }

    pub fn has_token(&self, token: &[u8]) -> bool {
        aws_lc_rs::constant_time::verify_slices_are_equal(
            BASE64.encode(pairing::fingerprint(token)).as_bytes(),
            self.token_hash.as_bytes(),
        )
        .is_ok()
    }
}

#[derive(Clone, Serialize, Deserialize)]
pub struct Secrets {
    pub identity: Identity,
    pub device: Option<Device>,
}

pub trait Store: Send + Sync {
    fn switched_on(&self) -> AppResult<bool>;
    fn switch(&self, on: bool) -> AppResult<()>;
    fn secrets(&self) -> AppResult<Option<Secrets>>;
    fn save(&self, secrets: &Secrets) -> AppResult<()>;
    /// When an iPhone last synced, Unix seconds.
    fn last_sync(&self) -> AppResult<Option<i64>>;
    fn set_last_sync(&self, time: i64) -> AppResult<()>;
    /// The port the service listened on the last time.
    fn port(&self) -> AppResult<Option<u16>>;
    fn set_port(&self, port: u16) -> AppResult<()>;
}

/// The real one.
pub struct System;

fn keychain(error: keyring::Error) -> AppError {
    AppError::Invalid(format!("keychain: {error}"))
}

/// Each data folder has a certificate and a paired iPhone of its own. With one for all, an iPhone would
/// take a copy to develop against for the same Mac: it would skip what the other one has, and take
/// over its zones as if they had been changed.
fn entry_name(other_data_dir: Option<&Path>) -> String {
    match other_data_dir {
        None => ENTRY.into(),
        Some(dir) => format!("{ENTRY}:{}", dir.display()),
    }
}

fn entry() -> AppResult<Entry> {
    Entry::new(SERVICE, &entry_name(paths::other_data_dir()?.as_deref())).map_err(keychain)
}

impl Store for System {
    fn switched_on(&self) -> AppResult<bool> {
        Ok(sync::value(SWITCH_KEY)?.as_deref() == Some("on"))
    }

    fn switch(&self, on: bool) -> AppResult<()> {
        sync::set_value(SWITCH_KEY, if on { "on" } else { "off" })
    }

    fn secrets(&self) -> AppResult<Option<Secrets>> {
        match entry()?.get_password() {
            Ok(json) => Ok(serde_json::from_str(&json).ok()),
            Err(keyring::Error::NoEntry) => Ok(None),
            Err(e) => Err(keychain(e)),
        }
    }

    fn save(&self, secrets: &Secrets) -> AppResult<()> {
        entry()?
            .set_password(&serde_json::to_string(secrets)?)
            .map_err(keychain)
    }

    fn last_sync(&self) -> AppResult<Option<i64>> {
        Ok(sync::value(LAST_SYNC_KEY)?.and_then(|time| time.parse().ok()))
    }

    fn set_last_sync(&self, time: i64) -> AppResult<()> {
        sync::set_value(LAST_SYNC_KEY, &time.to_string())
    }

    fn port(&self) -> AppResult<Option<u16>> {
        Ok(sync::value(PORT_KEY)?.and_then(|port| port.parse().ok()))
    }

    fn set_port(&self, port: u16) -> AppResult<()> {
        sync::set_value(PORT_KEY, &port.to_string())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn each_data_folder_has_a_pairing_of_its_own() {
        // The usual one keeps the name it always had, so its iPhone stays paired.
        assert_eq!(entry_name(None), "iphone_pairing");
        let (dev, other) = (Path::new("/a/RunningData-dev"), Path::new("/b/RunningData"));
        assert_ne!(entry_name(Some(dev)), entry_name(None));
        assert_ne!(entry_name(Some(dev)), entry_name(Some(other)));
    }
}
