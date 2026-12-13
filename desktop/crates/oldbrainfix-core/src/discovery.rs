//! How paired Devices find the desktop's paired host on the network
//! (ADR 0003): an mDNS/DNS-SD service of type [`SERVICE_TYPE`] whose
//! instance and host names and only TXT entry are this Device's id. No
//! names: the computer's host name is often its owner's, and anyone on
//! the network hears the record. The phone resolves it, then checks the
//! certificate against the one it pinned before it sends anything. The
//! desktop looks for the other paired hosts the same way ([`Browser`],
//! obf-1297) and joins them on its own.

use std::collections::HashMap;
use std::net::Ipv4Addr;

use mdns_sd::{ServiceDaemon, ServiceEvent, ServiceInfo};

use crate::{Error, Result};

/// The service type, as the phone's `NsdManager` looks for
/// `_oldbrainfix._tcp`.
pub const SERVICE_TYPE: &str = "_oldbrainfix._tcp.local.";

/// The TXT key carrying the device id.
pub const ID_KEY: &str = "id";

/// The record for the host of `device_id` on `port`, on every address
/// of this machine as they come and go.
pub fn service_info(device_id: &str, port: u16) -> Result<ServiceInfo> {
    let host_name = format!("{device_id}.local.");
    ServiceInfo::new(
        SERVICE_TYPE,
        device_id,
        &host_name,
        "",
        port,
        &[(ID_KEY, device_id)][..],
    )
    .map(ServiceInfo::enable_addr_auto)
    .map_err(|e| Error::Invalid(format!("mdns: {e}")))
}

/// The record on the network for as long as this lives.
pub struct Advertiser {
    daemon: ServiceDaemon,
    fullname: String,
}

impl Advertiser {
    /// Starts answering for the host of `device_id` on `port`.
    pub fn start(device_id: &str, port: u16) -> Result<Advertiser> {
        let info = service_info(device_id, port)?;
        let fullname = info.get_fullname().to_string();
        let daemon = ServiceDaemon::new().map_err(|e| Error::Invalid(format!("mdns: {e}")))?;
        daemon
            .register(info)
            .map_err(|e| Error::Invalid(format!("mdns: {e}")))?;
        Ok(Advertiser { daemon, fullname })
    }
}

impl Drop for Advertiser {
    /// Says goodbye on the network, so the phones forget the record.
    fn drop(&mut self) {
        if let Ok(done) = self.daemon.unregister(&self.fullname) {
            drop(done.recv_timeout(std::time::Duration::from_secs(1)));
        }
        drop(self.daemon.shutdown());
    }
}

/// Looks for the paired hosts on the network (obf-1297), as the phone's
/// `NsdManager` does: every record of [`SERVICE_TYPE`] by the device id
/// in its TXT entry, at its IPv4 addresses and port, for as long as
/// this lives.
pub struct Browser {
    daemon: ServiceDaemon,
    events: mdns_sd::Receiver<ServiceEvent>,
    found: Found,
}

impl Browser {
    pub fn start() -> Result<Browser> {
        let daemon = ServiceDaemon::new().map_err(|e| Error::Invalid(format!("mdns: {e}")))?;
        let events = daemon
            .browse(SERVICE_TYPE)
            .map_err(|e| Error::Invalid(format!("mdns: {e}")))?;
        Ok(Browser {
            daemon,
            events,
            found: Found::default(),
        })
    }

    /// Takes in what the network said since the last look.
    pub fn poll(&mut self) {
        while let Ok(event) = self.events.try_recv() {
            self.found.take(event);
        }
    }

    /// Where the host of `device_id` is, while its record stays on the
    /// network ([`Found::at`]).
    pub fn found(&mut self, device_id: &str) -> Vec<(String, u16)> {
        self.poll();
        self.found.at(device_id)
    }
}

/// The records found, by their full names.
#[derive(Debug, Default)]
pub struct Found(HashMap<String, (String, Vec<Ipv4Addr>, u16)>);

impl Found {
    /// Takes in one `event` of a browse.
    pub fn take(&mut self, event: ServiceEvent) {
        match event {
            ServiceEvent::ServiceResolved(service) => {
                let id = service.get_property_val_str(ID_KEY).map(str::to_string);
                let addresses: Vec<Ipv4Addr> = service.get_addresses_v4().into_iter().collect();
                if let Some(id) = id
                    && !addresses.is_empty()
                {
                    self.0.insert(
                        service.get_fullname().to_string(),
                        (id, addresses, service.get_port()),
                    );
                }
            }
            ServiceEvent::ServiceRemoved(_, fullname) => {
                self.0.remove(&fullname);
            }
            _ => {}
        }
    }

    /// Every address the host of `device_id` was found at, those of a
    /// home network (192.168.x.x) first, as another adapter's, such as a
    /// container's bridge, is often unreachable from elsewhere.
    pub fn at(&self, device_id: &str) -> Vec<(String, u16)> {
        let mut found: Vec<(Ipv4Addr, u16)> = self
            .0
            .values()
            .filter(|(id, _, _)| id == device_id)
            .flat_map(|(_, addresses, port)| addresses.iter().map(|a| (*a, *port)))
            .collect();
        found.sort_by_key(|(address, _)| (!address.octets().starts_with(&[192, 168]), *address));
        found
            .into_iter()
            .map(|(address, port)| (address.to_string(), port))
            .collect()
    }
}

impl Drop for Browser {
    fn drop(&mut self) {
        drop(self.daemon.stop_browse(SERVICE_TYPE));
        drop(self.daemon.shutdown());
    }
}

#[cfg(test)]
mod tests;
