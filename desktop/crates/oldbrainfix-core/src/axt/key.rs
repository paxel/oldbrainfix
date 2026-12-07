//! The AXT key (ADR 0084), as the Dart core's `axt_key.dart`: one random
//! Ed25519 seed of the own Profile, with which every AXT file of the
//! user's Devices is signed, so another app meets them as one sender. It
//! travels where the backup key goes (ADR 0016, 0017) and never to
//! another person's Device.

use base64::Engine;
use base64::engine::general_purpose::STANDARD as BASE64;
use serde_json::{Value, json};

use crate::backup::Random;
use crate::profile::OwnProfile;
use crate::signing::SigningKey;
use crate::store::Store;
use crate::{Error, Result};

/// The local setting that keeps it: `{"key":…,"profile":…}`, keys
/// sorted, the seed in base64 and the id of the Profile it was made for.
pub const SETTING: &str = "axt:key";

/// The seed's bytes.
pub const SEED_BYTES: usize = 32;

/// The seed `key` holds in base64, written as base64 writes it; none for
/// anything else, as the Dart core reads it.
fn seed_of(key: &str) -> Option<[u8; SEED_BYTES]> {
    let seed: [u8; SEED_BYTES] = BASE64.decode(key).ok()?.try_into().ok()?;
    (BASE64.encode(seed) == key).then_some(seed)
}

impl Store {
    /// The AXT key that counts here: one made for the own Profile. A
    /// Device that took another Profile over holds one that no longer
    /// counts.
    pub fn axt_key(&self) -> Result<Option<[u8; SEED_BYTES]>> {
        let Some((seed, profile)) = self.axt_key_held()? else {
            return Ok(None);
        };
        let own = OwnProfile::new(self).get()?;
        Ok(own.is_some_and(|own| own.id == profile).then_some(seed))
    }

    /// The AXT key held, with the Profile it was made for; none for none
    /// or one that is not whole.
    fn axt_key_held(&self) -> Result<Option<([u8; SEED_BYTES], String)>> {
        let Some(raw) = self.local_setting(SETTING)? else {
            return Ok(None);
        };
        let Ok(json) = serde_json::from_str::<Value>(&raw) else {
            return Ok(None);
        };
        let (Some(key), Some(profile)) = (
            json.get("key").and_then(Value::as_str),
            json.get("profile").and_then(Value::as_str),
        ) else {
            return Ok(None);
        };
        Ok(seed_of(key).map(|seed| (seed, profile.to_string())))
    }

    /// The public key of the AXT key that counts here.
    pub fn axt_public_key(&self) -> Result<Option<[u8; 32]>> {
        Ok(self
            .axt_key()?
            .map(|seed| SigningKey::from_seed(seed).public_key()))
    }

    /// The AXT key as it travels to the user's other Devices, as the
    /// Dart core's `axtKeyToSend`: the seed and the own Profile it
    /// belongs to; none while none counts.
    pub fn axt_key_to_send(&self) -> Result<Option<Value>> {
        let (Some(key), Some(profile)) = (self.axt_key()?, OwnProfile::new(self).get()?) else {
            return Ok(None);
        };
        Ok(Some(
            json!({"key": BASE64.encode(key), "profile": profile.id}),
        ))
    }

    /// Takes the AXT key `sent` by another of the user's own Devices,
    /// after its Profile was taken in, as the Dart core's `takeAxtKey`:
    /// only one made for the own Profile, and only where none counts
    /// here or the sent one's base64 sorts after the one held, so Devices
    /// that made one apart end with the same. Whether it was kept.
    pub fn take_axt_key(&self, sent: Option<&Value>) -> Result<bool> {
        let Some(sent) = sent else {
            return Ok(false);
        };
        let (Some(key), Some(profile)) = (
            sent.get("key").and_then(Value::as_str),
            sent.get("profile").and_then(Value::as_str),
        ) else {
            return Ok(false);
        };
        if seed_of(key).is_none()
            || OwnProfile::new(self)
                .get()?
                .is_none_or(|own| own.id != profile)
        {
            return Ok(false);
        }
        if let Some(held) = self.axt_key()?
            && key <= BASE64.encode(held).as_str()
        {
            return Ok(false);
        }
        self.keep_axt_key(key, profile)?;
        Ok(true)
    }

    /// The AXT key that counts here, made with `random` for the own
    /// Profile when there is none, as the Dart core's `makeAxtKey`; none
    /// without an own Profile.
    pub fn make_axt_key(&self, random: Random) -> Result<Option<[u8; SEED_BYTES]>> {
        if let Some(held) = self.axt_key()? {
            return Ok(Some(held));
        }
        // A Legacy space writes nothing in the person's name (ADR 0084).
        if self.is_legacy_space()? {
            return Ok(None);
        }
        let Some(profile) = OwnProfile::new(self).get()? else {
            return Ok(None);
        };
        let seed: [u8; SEED_BYTES] = random(SEED_BYTES)?
            .try_into()
            .map_err(|_| Error::Invalid("not a 32-byte seed".into()))?;
        self.keep_axt_key(&BASE64.encode(seed), &profile.id)?;
        Ok(Some(seed))
    }

    fn keep_axt_key(&self, key: &str, profile: &str) -> Result<()> {
        self.set_local_setting(
            SETTING,
            &json!({"key": key, "profile": profile}).to_string(),
        )
    }
}
