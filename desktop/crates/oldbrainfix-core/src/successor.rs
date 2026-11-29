//! The successor of a restored Device (ADR 0016, obf-1169), as the Dart
//! core's `successor.dart`: a Device a Backup was restored on keeps an
//! identity of its own and takes over the old one's pairings. At the
//! restore it signs, as the old Device whose seed the Backup carries,
//! that it succeeds it: its key record and the fingerprint of the
//! certificate it hosts with. A paired Device that pinned the old
//! Device's key as verified takes that statement and pairs the
//! successor in the old one's place, without a new code.

use base64::Engine;
use base64::engine::general_purpose::STANDARD as BASE64;
use serde_json::{Value, json};

use crate::Result;
use crate::pairing::PairedDevice;
use crate::signing::{
    ImportReport, KeyRecord, KeyTrust, SigningKey, device_id_from_key, verify_signature,
};
use crate::store::Store;

/// The header a restored Device sends its statement in, on every
/// request of an automatic sync: base64 of its JSON.
pub const SUCCESSOR_HEADER: &str = "x-oldbrainfix-successor";

/// The paired host's path that answers with its statement: asked with a
/// nonce from `/challenge` and nothing else.
pub const SUCCESSOR_PATH: &str = "/successor";

/// The local setting the statement is kept in; never carried by a
/// Backup, never synced.
const SUCCESSOR_KEY: &str = "successor";

/// The bytes the old Device signs, as the Dart core's `successorBytes`:
/// that `device`, with `public_key` and hosting with the certificate of
/// `fingerprint`, succeeds `old`.
pub fn successor_bytes(old: &str, device: &str, public_key: &[u8], fingerprint: &str) -> Vec<u8> {
    json!([
        "successor",
        old,
        device,
        BASE64.encode(public_key),
        fingerprint
    ])
    .to_string()
    .into_bytes()
}

fn whole_fingerprint(text: &str) -> bool {
    text.len() == 64
        && text
            .bytes()
            .all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b))
}

/// That the Device of `key` succeeds `old`, signed by `old`'s key.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SuccessorStatement {
    /// The old Device's id.
    pub old: String,
    /// The successor's key record.
    pub key: KeyRecord,
    /// The fingerprint of the certificate the successor hosts with, hex.
    pub fingerprint: String,
    /// The old Device's signature over [`successor_bytes`].
    pub signature: String,
}

impl SuccessorStatement {
    /// The statement that the Device of `record`, hosting with the
    /// certificate of `fingerprint`, succeeds the Device of `old_key`.
    pub fn make(old_key: &SigningKey, record: KeyRecord, fingerprint: &str) -> SuccessorStatement {
        let old = device_id_from_key(&old_key.public_key());
        let signature = old_key.sign(&successor_bytes(
            &old,
            &record.device,
            &record.public_key,
            fingerprint,
        ));
        SuccessorStatement {
            old,
            key: record,
            fingerprint: fingerprint.to_string(),
            signature,
        }
    }

    /// The successor's id.
    pub fn device(&self) -> &str {
        &self.key.device
    }

    /// Keys sorted, as the Dart core writes it.
    pub fn to_json(&self) -> Value {
        json!({
            "fingerprint": self.fingerprint,
            "key": self.key.to_json(),
            "old": self.old,
            "sig": self.signature,
        })
    }

    /// As it goes in [`SUCCESSOR_HEADER`].
    pub fn header(&self) -> String {
        BASE64.encode(self.to_json().to_string())
    }

    /// The statement in `json`, or `None` when it is none: a whole
    /// fingerprint, a valid key record of a Device other than `old`.
    pub fn from_json(json: &Value) -> Option<SuccessorStatement> {
        let fingerprint = json.get("fingerprint")?.as_str()?;
        let old = json.get("old")?.as_str()?;
        let signature = json.get("sig")?.as_str()?;
        let key = KeyRecord::from_json(json.get("key")?)?;
        if !whole_fingerprint(fingerprint) || !key.valid() || key.device == old {
            return None;
        }
        Some(SuccessorStatement {
            old: old.to_string(),
            key,
            fingerprint: fingerprint.to_string(),
            signature: signature.to_string(),
        })
    }

    /// The statement in a [`SUCCESSOR_HEADER`] value, or `None`.
    pub fn from_header(value: Option<&str>) -> Option<SuccessorStatement> {
        let bytes = BASE64.decode(value?).ok()?;
        let json: Value = serde_json::from_slice(&bytes).ok()?;
        SuccessorStatement::from_json(&json)
    }

    /// Whether `old_key` signed it.
    pub fn signed_by(&self, old_key: &[u8]) -> bool {
        device_id_from_key(old_key) == self.old
            && verify_signature(
                old_key,
                &successor_bytes(
                    &self.old,
                    &self.key.device,
                    &self.key.public_key,
                    &self.fingerprint,
                ),
                Some(&self.signature),
            )
    }
}

impl Store {
    /// The statement this Device keeps that it succeeds the Device a
    /// Backup restored here was made on; `None` on any other Device.
    pub fn successor_statement(&self) -> Result<Option<SuccessorStatement>> {
        Ok(self
            .local_setting(SUCCESSOR_KEY)?
            .and_then(|raw| serde_json::from_str::<Value>(&raw).ok())
            .and_then(|json| SuccessorStatement::from_json(&json)))
    }

    /// Keeps `statement` as this Device's own.
    pub fn keep_successor_statement(&self, statement: &SuccessorStatement) -> Result<()> {
        self.set_local_setting(SUCCESSOR_KEY, &statement.to_json().to_string())
    }

    /// Takes `statement` from another Device, as the Dart core's
    /// `takeSuccessor`: when its old Device is paired here, its key
    /// pinned as verified signed it, and neither Device is this one, the
    /// successor is paired in its place, with its name, address, address
    /// by hand, its switch for automatic sync and whether it is another
    /// person's Device; its key is pinned as verified, the old Device's
    /// stays. What the old Device was last said to hold is not carried.
    /// Returns the successor's id, or `None` when nothing was taken.
    pub fn take_successor(&self, statement: Option<&SuccessorStatement>) -> Result<Option<String>> {
        let Some(statement) = statement else {
            return Ok(None);
        };
        let own = self.device_id()?;
        let old = statement.old.as_str();
        let device = statement.device().to_string();
        if old == own || device == own || device == old {
            return Ok(None);
        }
        let (Some(paired), Some(pinned)) = (self.paired_device(old)?, self.pinned_key(old)?) else {
            return Ok(None);
        };
        if pinned.trust != KeyTrust::Verified || !statement.signed_by(&pinned.record.public_key) {
            return Ok(None);
        }
        let mut report = ImportReport::default();
        self.learn_keys(
            std::slice::from_ref(&statement.key),
            Some(&device),
            &mut report,
        )?;
        self.remember_device(&PairedDevice {
            id: device.clone(),
            name: paired.name,
            fingerprint: statement.fingerprint.clone(),
            host: paired.host,
            port: paired.port,
            last_sync: paired.last_sync,
            shared: paired.shared,
        })?;
        if !self.auto_sync_on(old)? {
            self.set_auto_sync(&device, false)?;
        }
        if let Some(hand) = self.hand_address(old)? {
            self.set_hand_address(&device, &hand.text())?;
        }
        self.forget_device(old)?;
        Ok(Some(device))
    }
}

#[cfg(test)]
mod tests;
