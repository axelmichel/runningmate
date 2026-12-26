//! Makes the service findable in the local network.

use std::time::Duration;

use mdns_sd::{IfKind, ServiceDaemon, ServiceInfo};

use crate::error::{AppError, AppResult};

/// The iPhone app asks iOS for this type (`NSBonjourServices`).
const SERVICE_TYPE: &str = "_runningmate._tcp.local.";
/// How long to wait for the goodbye to go out.
const GOODBYE: Duration = Duration::from_millis(500);

/// Announces the service until the returned value is dropped.
pub trait Announce: Send + Sync {
    /// `id` tells this Mac from others; it says nothing about its owner.
    fn announce(&self, port: u16, id: &str) -> AppResult<Box<dyn Send>>;
}

pub struct Bonjour;

struct Announced {
    daemon: ServiceDaemon,
    name: String,
}

impl Drop for Announced {
    fn drop(&mut self) {
        if let Ok(done) = self.daemon.unregister(&self.name) {
            let _ = done.recv_timeout(GOODBYE);
        }
        let _ = self.daemon.shutdown();
    }
}

fn failed(e: mdns_sd::Error) -> AppError {
    AppError::Invalid(format!("Bonjour: {e}"))
}

impl Announce for Bonjour {
    fn announce(&self, port: u16, id: &str) -> AppResult<Box<dyn Send>> {
        let daemon = ServiceDaemon::new().map_err(failed)?;
        // The service only listens on IPv4.
        daemon.disable_interface(IfKind::IPv6).map_err(failed)?;
        let service = ServiceInfo::new(
            SERVICE_TYPE,
            &format!("RunningMate {}", &id[..4]),
            &format!("runningmate-{id}.local."),
            "",
            port,
            &[("id", id), ("v", "1")][..],
        )
        .map_err(failed)?
        .enable_addr_auto();
        let name = service.get_fullname().to_string();
        daemon.register(service).map_err(failed)?;
        Ok(Box::new(Announced { daemon, name }))
    }
}
