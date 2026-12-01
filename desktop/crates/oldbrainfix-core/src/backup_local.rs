//! What makes a folder Backup restore the Device completely (ADR 0016,
//! obf-1169), as the Dart core's `backup_local.dart`: one record after
//! the settings, `{"local":{"app":…,"settings":{…}}}`, keys sorted, each
//! value as the Device keeps it. The App Lock with its PIN's hash,
//! biometrics and relock time, the Area Locks, the shared folder, the
//! Backup folder with its weekly switch, the paired host's port, and the
//! paired Devices with their switch for automatic sync and their address
//! by hand. Only these keys go into it and come out of it, each only
//! with a value a Device could have kept, so a crafted file plants no
//! signing seed, no backup key and no certificate.

use std::collections::BTreeMap;

use serde_json::{Value, json};

use crate::Result;
use crate::backup_settings::SettingsApp;
use crate::pairing::{HandAddress, PairedDevice};
use crate::store::Store;

/// Which of the record's settings a restoring Device takes.
#[derive(Clone, Copy, PartialEq, Eq)]
enum Kind {
    /// The phone only: the App Lock and the Area Locks.
    Lock,
    /// Only the app that wrote the record: a folder is a tree URI on the
    /// phone and a path on the desktop, the port the one that app hosts
    /// on.
    SameApp,
}

/// The app as a Backup's `local` record names it.
fn app_name(app: SettingsApp) -> &'static str {
    match app {
        SettingsApp::Phone => "phone",
        SettingsApp::Desktop => "desktop",
    }
}

fn switch(value: &str) -> bool {
    matches!(value, "true" | "false")
}

/// Digits without a leading zero, `0` itself when `zero`, at most `max`.
fn number(value: &str, max: u32, zero: bool) -> bool {
    if value.is_empty() || value.len() > 7 || !value.bytes().all(|b| b.is_ascii_digit()) {
        return false;
    }
    if value == "0" {
        return zero;
    }
    !value.starts_with('0') && value.parse::<u32>().is_ok_and(|n| n <= max)
}

fn port(value: &str) -> bool {
    number(value, 65535, false)
}

fn minutes(value: &str) -> bool {
    number(value, 1440, true)
}

fn lower_hex(text: &str) -> bool {
    text.bytes()
        .all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b))
}

/// A PIN's hash as the phone's `PinHash` keeps it, with a sane number of
/// rounds.
fn pin_hash(value: &str) -> bool {
    let parts: Vec<&str> = value.split('$').collect();
    let [scheme, rounds, salt, hash] = parts.as_slice() else {
        return false;
    };
    let hex = |part: &str| (2..=128).contains(&part.len()) && lower_hex(part);
    *scheme == "pbkdf2-sha256" && number(rounds, 1_000_000, false) && hex(salt) && hex(hash)
}

/// Area ids, joined by commas, as the Area Locks keep them.
fn area_ids(value: &str) -> bool {
    value.len() <= 65536
        && value
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || matches!(b, b':' | b'_' | b',' | b'-'))
}

/// A folder as the platform keeps it: a path or a URI, one line; its
/// length counted as the Dart core counts it.
fn folder(value: &str) -> bool {
    !value.is_empty()
        && value.encode_utf16().count() <= 4096
        && !value.chars().any(|c| c < '\u{20}' || c == '\u{7f}')
}

fn weekly(value: &str) -> bool {
    value == "off"
}

struct Local {
    key: &'static str,
    offered: fn(&str) -> bool,
    kind: Kind,
}

/// Every setting of the record but the paired Devices, by key.
const LOCAL: [Local; 10] = [
    Local {
        key: "appLock",
        offered: switch,
        kind: Kind::Lock,
    },
    Local {
        key: "backup:folder",
        offered: folder,
        kind: Kind::SameApp,
    },
    Local {
        key: "backup:weekly",
        offered: weekly,
        kind: Kind::SameApp,
    },
    Local {
        key: "folder",
        offered: folder,
        kind: Kind::SameApp,
    },
    Local {
        key: "lan:port",
        offered: port,
        kind: Kind::SameApp,
    },
    Local {
        key: "lockBiometrics",
        offered: switch,
        kind: Kind::Lock,
    },
    Local {
        key: "lockPin",
        offered: pin_hash,
        kind: Kind::Lock,
    },
    Local {
        key: "lockedAreas",
        offered: area_ids,
        kind: Kind::Lock,
    },
    Local {
        key: "lockedAreasFull",
        offered: area_ids,
        kind: Kind::Lock,
    },
    Local {
        key: "relockMinutes",
        offered: minutes,
        kind: Kind::Lock,
    },
];

const PAIRED: &str = "paired:";
const AUTO: &str = "autosync:";
const ADDRESS: &str = "address:";

fn device_id(text: &str) -> bool {
    text.len() == 32 && lower_hex(text)
}

/// `device` as the record keeps it, its keys sorted as the Dart core
/// writes them, whatever order serde_json keeps in this build.
fn paired_text(device: &PairedDevice) -> String {
    let json = device.to_json();
    let Some(object) = json.as_object() else {
        return json.to_string();
    };
    let sorted: BTreeMap<&String, &Value> = object.iter().collect();
    serde_json::to_string(&sorted).unwrap_or_else(|_| json.to_string())
}

/// The paired Device kept as `value` under the id `id`, when it is one.
fn paired_in(id: &str, value: &str) -> Option<PairedDevice> {
    if !device_id(id) {
        return None;
    }
    let json: Value = serde_json::from_str(value).ok()?;
    let device = PairedDevice::from_json(&json)?;
    let fingerprint = &device.fingerprint;
    (device.id == id
        && (fingerprint.is_empty() || (fingerprint.len() == 64 && lower_hex(fingerprint))))
    .then_some(device)
}

/// The `local` record of a Backup of `store`, written by `app`, as the
/// Dart core's `localRecord`; `None` when it holds none of these
/// settings.
pub fn local_record(store: &Store, app: SettingsApp) -> Result<Option<Value>> {
    let mut settings = BTreeMap::new();
    for setting in &LOCAL {
        if let Some(value) = store.local_setting(setting.key)?
            && (setting.offered)(&value)
        {
            settings.insert(setting.key.to_string(), value);
        }
    }
    for device in store.paired_devices()? {
        let id = device.id.clone();
        let value = paired_text(&device);
        if paired_in(&id, &value).is_none() {
            continue;
        }
        settings.insert(format!("{PAIRED}{id}"), value);
        if !store.auto_sync_on(&id)? {
            settings.insert(format!("{AUTO}{id}"), "off".to_string());
        }
        if let Some(hand) = store.hand_address(&id)? {
            settings.insert(format!("{ADDRESS}{id}"), hand.text());
        }
    }
    if settings.is_empty() {
        return Ok(None);
    }
    Ok(Some(json!({"app": app_name(app), "settings": settings})))
}

/// What `app` takes of a Backup's `local` `record`, as the Dart core's
/// `takenLocal`: the local settings to keep, sorted by key, the paired
/// Devices with their switch and their address by hand; the locks on the
/// phone, the PIN's hash only as one and the App Lock only with it; and
/// the folders and the port only from a Backup of the same app. Anything
/// else is passed over.
pub fn taken_local(record: &Value, app: SettingsApp) -> Vec<(String, String)> {
    let Some(settings) = record.get("settings").and_then(Value::as_object) else {
        return Vec::new();
    };
    let same = record.get("app").and_then(Value::as_str) == Some(app_name(app));
    let text = |key: &str| settings.get(key).and_then(Value::as_str);
    let mut taken: Vec<(String, String)> = LOCAL
        .iter()
        .filter(|setting| match setting.kind {
            Kind::Lock => app == SettingsApp::Phone,
            Kind::SameApp => same,
        })
        .filter_map(|setting| {
            let value = text(setting.key)?;
            (setting.offered)(value).then(|| (setting.key.to_string(), value.to_string()))
        })
        .collect();
    if !taken.iter().any(|(key, _)| key == "lockPin") {
        taken.retain(|(key, _)| key != "appLock");
    }
    for (key, value) in settings {
        let Some(id) = key.strip_prefix(PAIRED) else {
            continue;
        };
        let Some(device) = value.as_str().and_then(|v| paired_in(id, v)) else {
            continue;
        };
        taken.push((key.clone(), paired_text(&device)));
        if text(&format!("{AUTO}{id}")) == Some("off") {
            taken.push((format!("{AUTO}{id}"), "off".to_string()));
        }
        if let Some(hand) = text(&format!("{ADDRESS}{id}")).and_then(HandAddress::parse) {
            taken.push((format!("{ADDRESS}{id}"), hand.text()));
        }
    }
    taken.sort();
    taken
}

#[cfg(test)]
mod tests;
