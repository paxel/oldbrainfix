//! Legacy Contacts, as the Dart core's `legacy.dart` keeps and seals
//! them (ADR 0066): people the user names to open their Backups once
//! they are gone, each with a Legacy Sheet of their own.
//!
//! A Legacy Contact is one Device of another person, kept in the log as
//! the entity `legacy:<id>` outside every Area, so it goes to the user's
//! own Devices only and only what they wrote counts. Each holds a random
//! Legacy key, which the Legacy Sheet shows as the Recovery Sheet shows
//! the backup key, and the X25519 key of the contact's Device.
//!
//! After each Backup, a Device seals that Backup once more into a Legacy
//! copy: the whole file in chunks under a data key of its own, with the
//! Backup's content key beside it, and the data key sealed once per
//! contact with a key both the Legacy key and the X25519 secret of the
//! contact's Device are needed for. Neither the Sheet nor the Device
//! alone opens it, and a contact removed has no stanza in the next copy.
//! The contact's Device keeps the newest copy of each person. The bytes
//! are the Dart core's, byte for byte.

use std::collections::HashMap;
use std::fs::File;
use std::io::{Read, Seek, SeekFrom, Write};
use std::path::{Path, PathBuf};

use base64::Engine;
use base64::engine::general_purpose::STANDARD as BASE64;
use chrono::{DateTime, Utc};
use serde_json::{Value, json};
use sha2::{Digest, Sha256};

use crate::backup::{self, CHUNK_BYTES, Header, KEY_BYTES, Problem, Random};
use crate::box_keys::{BOX_KEY_BYTES, box_public_of, box_secret_of, hkdf32, x25519};
use crate::entry::{dart_iso, parse_time};
use crate::keys::{SEAL_NONCE_BYTES, SEAL_TAG_BYTES, seal, unseal};
use crate::recovery;
use crate::signing::verify_signature;
use crate::store::Store;
use crate::{Error, Result};

/// The file extension of a Legacy copy.
pub const EXTENSION: &str = "obflegacy";

/// What the header line says a Legacy copy is.
pub const TYPE: &str = "oldbrainfix-legacy";

/// The bytes of a Legacy key and of a copy's data key.
pub const KEY_LEN: usize = 32;

/// The name of the one Legacy copy a Device keeps of its own newest
/// Backup.
pub const COPY_NAME: &str = "legacy.obflegacy";

/// The longest header line read: room for many contacts.
const MAX_HEADER_BYTES: u64 = 65536;

/// Where Legacy Contacts lie in the log, as the Dart core's `LegacyKeys`.
pub mod fields {
    /// The entity id's prefix, before an id of its own.
    pub const PREFIX: &str = "legacy:";
    /// The device id of the contact's Device.
    pub const DEVICE: &str = "legacyDevice";
    /// The X25519 key of the contact's Device (base64).
    pub const BOX: &str = "legacyBox";
    /// The Profile id of the contact's person, when one was kept then.
    pub const PROFILE: &str = "legacyProfile";
    /// The Legacy key (base64) the Legacy Sheet shows; none once removed.
    pub const KEY: &str = "legacyKey";
    /// When the contact was removed, in UTC; absent while named.
    pub const REMOVED: &str = "legacyRemoved";
}

/// What the parts of a Legacy copy and its notices are bound to, as the
/// Dart core's `LegacyAs`.
pub mod sealed_as {
    /// The data key sealed for one contact, and the info of the key it
    /// is sealed with.
    pub const KEY: &str = "oldbrainfix:legacy-key";
    /// The Backup's content key, sealed with the data key.
    pub const CONTENT: &str = "oldbrainfix:legacy-content";
    /// What a notice's signature covers, before its fields.
    pub const NOTICE: &str = "oldbrainfix:legacy-notice:";

    /// Chunk `index` of the copy whose header line hashes to `header`.
    pub fn chunk(header: &str, index: u64, last: bool) -> String {
        if last {
            format!("oldbrainfix:legacy:{header}:{index}:last")
        } else {
            format!("oldbrainfix:legacy:{header}:{index}")
        }
    }
}

fn problem(p: Problem) -> Error {
    Error::Backup(p)
}

fn nonce(random: Random) -> Result<[u8; SEAL_NONCE_BYTES]> {
    random(SEAL_NONCE_BYTES)?
        .try_into()
        .map_err(|_| Error::Invalid("not a nonce".into()))
}

fn key_of(bytes: Vec<u8>) -> Result<[u8; KEY_LEN]> {
    bytes
        .try_into()
        .map_err(|_| Error::Invalid("not a 32-byte key".into()))
}

/// One Legacy Contact as the user's own Devices named them, and not
/// removed.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LegacyContact {
    /// The entity id, `legacy:<id>`.
    pub id: String,
    /// The contact's Device.
    pub device: String,
    /// The contact's person, when their Profile was kept here when named.
    pub profile: Option<String>,
    /// The X25519 key of the contact's Device.
    pub box_key: [u8; BOX_KEY_BYTES],
    /// The Legacy key the Legacy Sheet shows.
    pub key: [u8; KEY_LEN],
}

impl LegacyContact {
    /// The Legacy key as the Legacy Sheet shows it, in the Recovery
    /// Sheet's way, and as a QR of the same text ([`recovery::qr`],
    /// [`recovery::sheet_pdf`]).
    pub fn sheet_code(&self) -> String {
        recovery::encode_code(&self.key)
    }
}

/// Who a Legacy copy is sealed for: a Legacy key and the X25519 key of
/// the contact's Device.
#[derive(Debug, Clone, Copy)]
pub struct Recipient {
    pub key: [u8; KEY_LEN],
    pub box_key: [u8; BOX_KEY_BYTES],
}

/// The key one contact's stanza is sealed with: HKDF over the X25519
/// secret and the Legacy key, bound to both public keys.
pub fn wrap_key(
    shared: &[u8; 32],
    legacy_key: &[u8; KEY_LEN],
    ephemeral: &[u8; 32],
    to: &[u8; 32],
) -> [u8; 32] {
    let mut ikm = shared.to_vec();
    ikm.extend_from_slice(legacy_key);
    let mut salt = ephemeral.to_vec();
    salt.extend_from_slice(to);
    hkdf32(&ikm, &salt, sealed_as::KEY.as_bytes())
}

/// One contact's stanza: the ephemeral public key and the data key
/// sealed for them.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Stanza {
    pub eph: Vec<u8>,
    pub key: Vec<u8>,
}

/// The plain first line of a Legacy copy.
#[derive(Debug, Clone)]
pub struct LegacyHeader {
    pub created: DateTime<Utc>,
    pub chunk: usize,
    pub sealed_key: Vec<u8>,
    pub to: Vec<Stanza>,
    /// The line's bytes, without its line break.
    pub line: Vec<u8>,
}

/// Whether `json` says a format this version does not read (ADR 0034):
/// only an absent `format` and the whole number 1 are known.
fn later(json: &Value) -> bool {
    json.get("format").is_some_and(|f| f.as_i64() != Some(1))
}

impl LegacyHeader {
    /// The SHA-256 of the line, hex.
    pub fn hash(&self) -> String {
        hex::encode(Sha256::digest(&self.line))
    }

    /// The header line, keys sorted, no spaces.
    pub fn encode(
        created: DateTime<Utc>,
        sealed_key: &[u8],
        to: &[Stanza],
        chunk: usize,
    ) -> Vec<u8> {
        let stanzas: Vec<Value> = to
            .iter()
            .map(|s| json!({"eph": BASE64.encode(&s.eph), "key": BASE64.encode(&s.key)}))
            .collect();
        let mut value = json!({
            "chunk": chunk,
            "created": dart_iso(created),
            "key": BASE64.encode(sealed_key),
            "to": stanzas,
            "type": TYPE,
        });
        value.sort_all_objects();
        value.to_string().into_bytes()
    }

    /// The header in `line`, or none when it is none this format reads.
    pub fn parse(line: &[u8]) -> Option<LegacyHeader> {
        let json: Value = serde_json::from_slice(line).ok()?;
        if json.get("type")?.as_str()? != TYPE || later(&json) {
            return None;
        }
        let chunk = usize::try_from(json.get("chunk")?.as_u64()?).ok()?;
        if !(1024..=(1 << 20)).contains(&chunk) {
            return None;
        }
        let mut to = Vec::new();
        for stanza in json.get("to")?.as_array()? {
            to.push(Stanza {
                eph: BASE64.decode(stanza.get("eph")?.as_str()?).ok()?,
                key: BASE64.decode(stanza.get("key")?.as_str()?).ok()?,
            });
        }
        Some(LegacyHeader {
            created: parse_time(json.get("created")?.as_str()?).ok()?,
            chunk,
            sealed_key: BASE64.decode(json.get("key")?.as_str()?).ok()?,
            to,
            line: line.to_vec(),
        })
    }
}

/// The header of the Legacy copy at `path`, or none when it is none;
/// [`Problem::NeedsUpdate`] for a copy of a later format.
pub fn read_header(path: &Path) -> Result<Option<LegacyHeader>> {
    let mut head = Vec::new();
    File::open(path)?
        .take(MAX_HEADER_BYTES)
        .read_to_end(&mut head)?;
    let Some(line) = head
        .iter()
        .position(|b| *b == b'\n')
        .and_then(|end| head.get(..end))
    else {
        return Ok(None);
    };
    let header = LegacyHeader::parse(line);
    if header.is_none()
        && serde_json::from_slice::<Value>(line).is_ok_and(|json| {
            json.get("type").and_then(Value::as_str) == Some(TYPE) && later(&json)
        })
    {
        return Err(problem(Problem::NeedsUpdate));
    }
    Ok(header)
}

/// The SHA-256 of the file at `path`, hex, read a piece at a time.
fn file_hash(path: &Path) -> Result<String> {
    let mut input = File::open(path)?;
    let mut hasher = Sha256::new();
    let mut piece = vec![0u8; CHUNK_BYTES];
    loop {
        let n = input.read(&mut piece)?;
        if n == 0 {
            break;
        }
        hasher.update(piece.get(..n).unwrap_or_default());
    }
    Ok(hex::encode(hasher.finalize()))
}

/// The next `length` bytes of `input`, fewer only at its end.
fn read_up_to(input: &mut File, length: usize) -> Result<Vec<u8>> {
    let mut out = Vec::with_capacity(length);
    input.take(length as u64).read_to_end(&mut out)?;
    Ok(out)
}

/// Seals the Backup at `backup_path`, whose content key is
/// `content_key`, into a Legacy copy at `out_path` for `to`, each in its
/// own stanza, in this order; returns the copy's SHA-256, hex. The bytes
/// come from `random` in this order, as the Dart core's `sealLegacyCopy`
/// draws them: the data key, the nonce of the content key sealed with it,
/// per recipient its ephemeral X25519 secret and the nonce of its stanza,
/// then the nonce of each chunk.
pub fn seal_copy(
    backup_path: &Path,
    content_key: &[u8; KEY_BYTES],
    to: &[Recipient],
    created: DateTime<Utc>,
    out_path: &Path,
    chunk: usize,
    random: Random,
) -> Result<String> {
    if to.is_empty() {
        return Err(Error::Invalid("nobody to seal a Legacy copy for".into()));
    }
    let data_key = key_of(random(KEY_LEN)?)?;
    let sealed_key = seal(&data_key, content_key, sealed_as::CONTENT, &nonce(random)?)?;
    let mut stanzas = Vec::new();
    for recipient in to {
        let ephemeral = key_of(random(BOX_KEY_BYTES)?)?;
        let public = box_public_of(&ephemeral);
        let shared = x25519(&ephemeral, &recipient.box_key)
            .ok_or_else(|| Error::Invalid("not a Legacy Contact to seal for".into()))?;
        let wrap = wrap_key(&shared, &recipient.key, &public, &recipient.box_key);
        stanzas.push(Stanza {
            eph: public.to_vec(),
            key: seal(&wrap, &data_key, sealed_as::KEY, &nonce(random)?)?,
        });
    }
    let line = LegacyHeader::encode(created, &sealed_key, &stanzas, chunk);
    let header = hex::encode(Sha256::digest(&line));
    let mut hasher = Sha256::new();
    let mut input = File::open(backup_path)?;
    let mut out = std::io::BufWriter::new(File::create(out_path)?);
    out.write_all(&line)?;
    out.write_all(b"\n")?;
    hasher.update(&line);
    hasher.update(b"\n");
    // A whole chunk at a time; the first one shorter, maybe empty, is
    // the last.
    let mut index = 0u64;
    loop {
        let plain = read_up_to(&mut input, chunk)?;
        let last = plain.len() < chunk;
        let aad = sealed_as::chunk(&header, index, last);
        let sealed = seal(&data_key, &plain, &aad, &nonce(random)?)?;
        out.write_all(&sealed)?;
        hasher.update(&sealed);
        index = index.saturating_add(1);
        if last {
            break;
        }
    }
    out.flush()?;
    Ok(hex::encode(hasher.finalize()))
}

/// The data key of `header` that `legacy_key` and the Device of
/// `box_secret` open together; none when no stanza opens.
fn data_key(
    header: &LegacyHeader,
    legacy_key: &[u8; KEY_LEN],
    box_secret: &[u8; BOX_KEY_BYTES],
) -> Option<[u8; KEY_LEN]> {
    let mine = box_public_of(box_secret);
    header.to.iter().find_map(|stanza| {
        let eph: [u8; 32] = stanza.eph.as_slice().try_into().ok()?;
        let shared = x25519(box_secret, &eph)?;
        let wrap = wrap_key(&shared, legacy_key, &eph, &mine);
        unseal(&wrap, &stanza.key, sealed_as::KEY)?.try_into().ok()
    })
}

/// Opens the Legacy copy at `path` with the `legacy_key` of a Legacy
/// Sheet and the X25519 secret `box_secret` of the contact's Device,
/// writes the Backup in it to `out_path` and returns the Backup's content
/// key. [`Problem::NotABackup`] for a file that is no Legacy copy,
/// [`Problem::NeedsUpdate`] for one of a later format,
/// [`Problem::WrongSecret`] when the two open no stanza, and
/// [`Problem::Damaged`] for one changed, moved or cut off anywhere;
/// nothing is left at `out_path` then.
pub fn open_copy(
    path: &Path,
    legacy_key: &[u8; KEY_LEN],
    box_secret: &[u8; BOX_KEY_BYTES],
    out_path: &Path,
) -> Result<[u8; KEY_BYTES]> {
    let header = read_header(path)?.ok_or(problem(Problem::NotABackup))?;
    let data = data_key(&header, legacy_key, box_secret).ok_or(problem(Problem::WrongSecret))?;
    let content_key: [u8; KEY_BYTES] = unseal(&data, &header.sealed_key, sealed_as::CONTENT)
        .and_then(|k| k.try_into().ok())
        .ok_or(problem(Problem::Damaged))?;
    let result = unseal_chunks(path, &header, &data, out_path);
    if result.is_err() {
        let _ = std::fs::remove_file(out_path);
    }
    result.map(|()| content_key)
}

fn unseal_chunks(
    path: &Path,
    header: &LegacyHeader,
    data: &[u8; KEY_LEN],
    out_path: &Path,
) -> Result<()> {
    let hash = header.hash();
    let whole = header
        .chunk
        .saturating_add(SEAL_NONCE_BYTES)
        .saturating_add(SEAL_TAG_BYTES);
    let mut input = File::open(path)?;
    input.seek(SeekFrom::Start(
        (header.line.len() as u64).saturating_add(1),
    ))?;
    let mut out = std::io::BufWriter::new(File::create(out_path)?);
    let mut index = 0u64;
    loop {
        let sealed = read_up_to(&mut input, whole)?;
        let last = sealed.len() < whole;
        let aad = sealed_as::chunk(&hash, index, last);
        let plain = unseal(data, &sealed, &aad).ok_or(problem(Problem::Damaged))?;
        out.write_all(&plain)?;
        index = index.saturating_add(1);
        if last {
            break;
        }
    }
    out.flush()?;
    Ok(())
}

// ----------------------------------------------------------------- contacts

/// The copy a Device made last, as it keeps it.
const COPY_SETTING: &str = "legacy:copy";
/// The hash of the copy last handed to a contact's Device, by device.
const SENT_PREFIX: &str = "legacy:sent:";
/// A removal told to the removed contact's Device, by contact.
const TOLD_PREFIX: &str = "legacy:told:";
/// A copy this Device holds as a Legacy Contact, by the owner's Profile.
const HELD_PREFIX: &str = "legacyHeld:";

/// The Legacy copy a Device made last.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LegacyCopy {
    /// When the Backup in it was made.
    pub created: DateTime<Utc>,
    /// The Legacy Contacts it is sealed for, by id, sorted.
    pub contacts: Vec<String>,
    /// The SHA-256 of the file, hex.
    pub hash: String,
}

impl LegacyCopy {
    /// As the Device keeps it: keys sorted.
    pub fn to_json(&self) -> Value {
        let mut value = json!({
            "created": dart_iso(self.created),
            "for": self.contacts,
            "hash": self.hash,
        });
        value.sort_all_objects();
        value
    }

    pub fn from_json(json: &Value) -> Option<LegacyCopy> {
        Some(LegacyCopy {
            created: parse_time(json.get("created")?.as_str()?).ok()?,
            contacts: json
                .get("for")?
                .as_array()?
                .iter()
                .filter_map(|c| c.as_str().map(str::to_string))
                .collect(),
            hash: json.get("hash")?.as_str()?.to_string(),
        })
    }
}

/// A contact the user's own Devices removed.
struct Removed {
    id: String,
    device: String,
    removed: DateTime<Utc>,
}

/// `raw` as base64 of `N` bytes; none when it is none.
fn bytes_of<const N: usize>(raw: Option<String>) -> Option<[u8; N]> {
    BASE64.decode(raw?).ok()?.try_into().ok()
}

impl Store {
    /// The Legacy Contacts named and not removed, as the user's own
    /// Devices wrote them; by id. What another person's Device wrote
    /// counts for nothing: it would have the user's Backups sealed for
    /// itself.
    pub fn legacy_contacts(&self) -> Result<Vec<LegacyContact>> {
        let mut own = HashMap::new();
        let mut ids = self.entities_with_prefix(fields::PREFIX)?;
        ids.sort();
        let mut out = Vec::new();
        for id in ids {
            if let Some(contact) = self.legacy_contact_in(&id, &mut own)? {
                out.push(contact);
            }
        }
        Ok(out)
    }

    /// The Legacy Contact `id`, unless removed or not one.
    pub fn legacy_contact(&self, id: &str) -> Result<Option<LegacyContact>> {
        if !id.starts_with(fields::PREFIX) {
            return Ok(None);
        }
        self.legacy_contact_in(id, &mut HashMap::new())
    }

    fn legacy_contact_in(
        &self,
        id: &str,
        own: &mut HashMap<String, bool>,
    ) -> Result<Option<LegacyContact>> {
        let logged = self.logged_history(id)?;
        let device = self.latest_by_own(&logged, fields::DEVICE, own)?;
        let box_key = bytes_of::<BOX_KEY_BYTES>(self.latest_by_own(&logged, fields::BOX, own)?);
        let key = bytes_of::<KEY_LEN>(self.latest_by_own(&logged, fields::KEY, own)?);
        let (Some(device), Some(box_key), Some(key)) = (device, box_key, key) else {
            return Ok(None);
        };
        if self.latest_by_own(&logged, fields::REMOVED, own)?.is_some() {
            return Ok(None);
        }
        Ok(Some(LegacyContact {
            id: id.to_string(),
            device,
            profile: self.latest_by_own(&logged, fields::PROFILE, own)?,
            box_key,
            key,
        }))
    }

    /// The contacts the user's own Devices removed, by id, with their
    /// Devices and when they were removed, as logged.
    fn removed_legacy_contacts(&self) -> Result<Vec<Removed>> {
        let mut own = HashMap::new();
        let mut ids = self.entities_with_prefix(fields::PREFIX)?;
        ids.sort();
        let mut out = Vec::new();
        for id in ids {
            let logged = self.logged_history(&id)?;
            let device = self.latest_by_own(&logged, fields::DEVICE, &mut own)?;
            let removed = self
                .latest_by_own(&logged, fields::REMOVED, &mut own)?
                .and_then(|at| parse_time(&at).ok());
            if let (Some(device), Some(removed)) = (device, removed) {
                out.push(Removed {
                    id,
                    device,
                    removed,
                });
            }
        }
        Ok(out)
    }

    /// The X25519 key a Legacy Contact on `device` is named with: of
    /// another person's Device whose key is pinned here with one; none
    /// for this Device and the user's own, which hold everything anyway.
    pub fn legacy_box_of(&self, device: &str) -> Result<Option<[u8; BOX_KEY_BYTES]>> {
        if device == self.device_id()? || self.written_by_own(device)? {
            return Ok(None);
        }
        Ok(self
            .pinned_key(device)?
            .and_then(|k| k.record.verified_box_key()))
    }

    /// The Devices a Legacy Contact can be named on, not named yet;
    /// sorted.
    pub fn legacy_candidates(&self) -> Result<Vec<String>> {
        let named: Vec<String> = self
            .legacy_contacts()?
            .into_iter()
            .map(|c| c.device)
            .collect();
        let mut out = Vec::new();
        for k in self.pinned_keys()? {
            let device = k.record.device;
            if !named.contains(&device) && self.legacy_box_of(&device)?.is_some() {
                out.push(device);
            }
        }
        out.sort();
        Ok(out)
    }

    /// The person whose Profile kept here binds the key of `device`; none
    /// when none does.
    pub fn legacy_person_of(&self, device: &str) -> Result<Option<String>> {
        let mut ids: Vec<String> = self.kept_people()?.into_iter().map(|p| p.id).collect();
        ids.sort();
        for id in ids {
            if self.pinned_devices_of(&id)?.iter().any(|d| d == device) {
                return Ok(Some(self.resolve_person(&id)?));
            }
        }
        Ok(None)
    }

    /// Names the Device `device` a Legacy Contact for all of the user's
    /// own Devices, with a new Legacy key from `random`; the contact
    /// already named on it, when there is one. An error for a Device
    /// that is not another person's with a key to seal for.
    pub fn name_legacy_contact(&self, device: &str, random: Random) -> Result<LegacyContact> {
        if let Some(named) = self
            .legacy_contacts()?
            .into_iter()
            .find(|c| c.device == device)
        {
            return Ok(named);
        }
        let box_key = self
            .legacy_box_of(device)?
            .ok_or_else(|| Error::Invalid("no Legacy Contact here".into()))?;
        let id = format!("{}{}", fields::PREFIX, self.new_id()?);
        let key = key_of(random(KEY_LEN)?)?;
        let profile = self.legacy_person_of(device)?;
        self.batch(|| {
            self.append(&id, fields::DEVICE, Some(device), None)?;
            self.append(&id, fields::BOX, Some(&BASE64.encode(box_key)), None)?;
            if let Some(profile) = &profile {
                self.append(&id, fields::PROFILE, Some(profile.as_str()), None)?;
            }
            self.append(&id, fields::KEY, Some(&BASE64.encode(key)), None)?;
            Ok(())
        })?;
        Ok(LegacyContact {
            id,
            device: device.to_string(),
            profile,
            box_key,
            key,
        })
    }

    /// Removes the Legacy Contact `id` on all of the user's own Devices:
    /// no copy after this is sealed for them, and their Device is told to
    /// delete the one it holds. Whether it was named.
    pub fn remove_legacy_contact(&self, id: &str) -> Result<bool> {
        if self.legacy_contact(id)?.is_none() {
            return Ok(false);
        }
        let at = dart_iso(self.now());
        self.batch(|| {
            self.append(id, fields::REMOVED, Some(&at), None)?;
            self.append(id, fields::KEY, None, None)?;
            Ok(())
        })?;
        Ok(true)
    }

    /// The Legacy copy this Device made last; none before any.
    pub fn legacy_copy(&self) -> Result<Option<LegacyCopy>> {
        Ok(self
            .local_setting(COPY_SETTING)?
            .and_then(|raw| serde_json::from_str::<Value>(&raw).ok())
            .and_then(|json| LegacyCopy::from_json(&json)))
    }

    /// Whether the copy made last is sealed for other contacts than those
    /// named now: a Backup now makes one for those.
    pub fn legacy_copy_stale(&self) -> Result<bool> {
        let named: Vec<String> = self.legacy_contacts()?.into_iter().map(|c| c.id).collect();
        let made = self.legacy_copy()?.map(|c| c.contacts).unwrap_or_default();
        Ok(named != made)
    }
}

/// Makes the Legacy copy of the Backup at `backup_path`, which this
/// Device just wrote, in `legacy_dir` for the Legacy Contacts named now,
/// in place of the one made before; with none named, deletes that one.
/// The bytes come from `random` as [`seal_copy`] draws them.
pub fn make_copy(
    store: &Store,
    backup_path: &Path,
    legacy_dir: &Path,
    random: Random,
) -> Result<Option<LegacyCopy>> {
    let file = legacy_dir.join(COPY_NAME);
    let contacts = store.legacy_contacts()?;
    if contacts.is_empty() {
        if file.exists() {
            std::fs::remove_file(&file)?;
        }
        store.remove_local_setting(COPY_SETTING)?;
        return Ok(None);
    }
    let header: Header = backup::read_header(backup_path)?
        .ok_or_else(|| Error::Invalid("not a Backup this Device opens".into()))?;
    let backup_key = store
        .backup_key()?
        .ok_or_else(|| Error::Invalid("not a Backup this Device opens".into()))?;
    let content_key: [u8; KEY_BYTES] =
        unseal(&backup_key, &header.sealed_key, backup::sealed_as::KEY)
            .and_then(|k| k.try_into().ok())
            .ok_or_else(|| Error::Invalid("not a Backup this Device opens".into()))?;
    let recipients: Vec<Recipient> = contacts
        .iter()
        .map(|c| Recipient {
            key: c.key,
            box_key: c.box_key,
        })
        .collect();
    // Beside, then renamed: a contact's Device must never be handed half
    // a copy.
    let tmp = legacy_dir.join(format!("{COPY_NAME}.tmp"));
    let hash = match seal_copy(
        backup_path,
        &content_key,
        &recipients,
        header.created,
        &tmp,
        CHUNK_BYTES,
        random,
    ) {
        Ok(hash) => hash,
        Err(e) => {
            let _ = std::fs::remove_file(&tmp);
            return Err(e);
        }
    };
    std::fs::rename(&tmp, &file)?;
    let copy = LegacyCopy {
        created: header.created,
        contacts: contacts.into_iter().map(|c| c.id).collect(),
        hash,
    };
    store.set_local_setting(COPY_SETTING, &copy.to_json().to_string())?;
    Ok(Some(copy))
}

/// The bytes a notice's signature covers: its kind, the Device that
/// signs, the Device it is for and its fields, as a JSON list.
pub fn notice_bytes(fields: &[&str]) -> Vec<u8> {
    let list = serde_json::to_string(fields).unwrap_or_default();
    format!("{}{list}", sealed_as::NOTICE).into_bytes()
}

/// What goes to a Legacy Contact's Device: the copy's file, and the
/// notice this Device signs that says whose it is, when it was made and
/// its hash.
#[derive(Debug, Clone, PartialEq)]
pub struct LegacyOffer {
    pub path: PathBuf,
    /// `{"created":…,"device":…,"hash":…,"legacy":"copy","sig":…,"to":…}`.
    pub notice: Value,
}

/// The copy in `legacy_dir` to hand to the Device `peer` when it meets
/// this one: only to the Device of a Legacy Contact named now that the
/// copy is sealed for, and only once; none otherwise.
pub fn offer_for(store: &Store, peer: &str, legacy_dir: &Path) -> Result<Option<LegacyOffer>> {
    let Some(copy) = store.legacy_copy()? else {
        return Ok(None);
    };
    if store
        .local_setting(&format!("{SENT_PREFIX}{peer}"))?
        .as_deref()
        == Some(copy.hash.as_str())
    {
        return Ok(None);
    }
    let named = store
        .legacy_contacts()?
        .iter()
        .any(|c| c.device == peer && copy.contacts.contains(&c.id));
    let file = legacy_dir.join(COPY_NAME);
    if !named || !file.is_file() {
        return Ok(None);
    }
    let device = store.device_id()?;
    let created = dart_iso(copy.created);
    let sig = store.signing_key()?.sign(&notice_bytes(&[
        "copy",
        device.as_str(),
        peer,
        created.as_str(),
        copy.hash.as_str(),
    ]));
    let mut notice = json!({
        "created": created,
        "device": device,
        "hash": copy.hash,
        "legacy": "copy",
        "sig": sig,
        "to": peer,
    });
    notice.sort_all_objects();
    Ok(Some(LegacyOffer { path: file, notice }))
}

/// Notes that the copy of `hash` reached the Device `peer`.
pub fn offer_sent(store: &Store, peer: &str, hash: &str) -> Result<()> {
    store.set_local_setting(&format!("{SENT_PREFIX}{peer}"), hash)
}

/// The notice this Device signs that tells the Device `peer` to delete
/// the copy it holds of the user: once a Legacy Contact on it was
/// removed and none is named on it now, until [`removal_sent`];
/// `{"at":…,"device":…,"legacy":"removed","sig":…,"to":…}`, `at` the
/// latest removal as logged, never the time the notice is made: a Device
/// that has not learnt of a naming since must not delete the copy it
/// brought.
pub fn removal_for(store: &Store, peer: &str) -> Result<Option<Value>> {
    if store.legacy_contacts()?.iter().any(|c| c.device == peer) {
        return Ok(None);
    }
    let mut latest: Option<DateTime<Utc>> = None;
    for r in store.removed_legacy_contacts()? {
        if r.device != peer
            || store
                .local_setting(&format!("{TOLD_PREFIX}{}", r.id))?
                .is_some()
        {
            continue;
        }
        if latest.is_none_or(|at| r.removed > at) {
            latest = Some(r.removed);
        }
    }
    let Some(latest) = latest else {
        return Ok(None);
    };
    let device = store.device_id()?;
    let at = dart_iso(latest);
    let sig = store.signing_key()?.sign(&notice_bytes(&[
        "removed",
        device.as_str(),
        peer,
        at.as_str(),
    ]));
    let mut notice = json!({
        "at": at,
        "device": device,
        "legacy": "removed",
        "sig": sig,
        "to": peer,
    });
    notice.sort_all_objects();
    Ok(Some(notice))
}

/// Notes that the Device `peer` was told of its removals.
pub fn removal_sent(store: &Store, peer: &str) -> Result<()> {
    for r in store.removed_legacy_contacts()? {
        if r.device == peer {
            store.set_local_setting(&format!("{TOLD_PREFIX}{}", r.id), "1")?;
        }
    }
    store.remove_local_setting(&format!("{SENT_PREFIX}{peer}"))
}

// ----------------------------------------------------------- the contact's side

/// A Legacy copy this Device holds as someone's Legacy Contact.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct HeldLegacy {
    /// The Profile id of the person whose Backup it is.
    pub owner: String,
    /// When the Backup in it was made.
    pub created: DateTime<Utc>,
    /// The Device of theirs it came from.
    pub device: String,
    /// Where the file lies.
    pub path: PathBuf,
}

/// The person whose Device `device` is, when it is another person's
/// whose Profile kept here binds its key; none otherwise.
fn owner_of(store: &Store, device: &str) -> Result<Option<String>> {
    if device == store.device_id()? || store.written_by_own(device)? {
        return Ok(None);
    }
    store.legacy_person_of(device)
}

/// Whether `sig` is `device`'s, pinned here, over `fields`.
fn signed_by(store: &Store, device: &str, fields: &[&str], sig: &str) -> Result<bool> {
    Ok(store.pinned_key(device)?.is_some_and(|k| {
        k.record.valid() && verify_signature(&k.record.public_key, &notice_bytes(fields), Some(sig))
    }))
}

/// The file name a copy of `owner`'s is held under.
fn held_name(owner: &str) -> String {
    let hash = hex::encode(Sha256::digest(owner.as_bytes()));
    format!("legacy-{}.{EXTENSION}", hash.get(..16).unwrap_or_default())
}

/// The copy of `owner`'s held here, when its file is in `dir`.
pub fn held(store: &Store, owner: &str, dir: &Path) -> Result<Option<HeldLegacy>> {
    let Some(raw) = store.local_setting(&format!("{HELD_PREFIX}{owner}"))? else {
        return Ok(None);
    };
    let Ok(json) = serde_json::from_str::<Value>(&raw) else {
        return Ok(None);
    };
    let (Some(created), Some(device), Some(name)) = (
        json.get("created").and_then(Value::as_str),
        json.get("device").and_then(Value::as_str),
        json.get("file").and_then(Value::as_str),
    ) else {
        return Ok(None);
    };
    let path = dir.join(name);
    if name != held_name(owner) || !path.is_file() {
        return Ok(None);
    }
    let Ok(created) = parse_time(created) else {
        return Ok(None);
    };
    Ok(Some(HeldLegacy {
        owner: owner.to_string(),
        created,
        device: device.to_string(),
        path,
    }))
}

/// Every copy this Device holds as a Legacy Contact, by owner.
pub fn held_all(store: &Store, dir: &Path) -> Result<Vec<HeldLegacy>> {
    let mut out = Vec::new();
    for (key, _) in store.local_settings_with_prefix(HELD_PREFIX)? {
        if let Some(owner) = key.strip_prefix(HELD_PREFIX)
            && let Some(held) = held(store, owner, dir)?
        {
            out.push(held);
        }
    }
    Ok(out)
}

/// What a copy notice says, when this Device takes such a copy.
struct Wanted {
    owner: String,
    device: String,
    hash: String,
    at: DateTime<Utc>,
}

/// What the copy `notice` says, when this Device takes such a copy into
/// `dir`, as the Dart core's `_wanted`: for this Device, signed by
/// another person's Device whose Profile kept here binds it, of a person
/// not blocked here (ADR 0021), and newer than the copy held of them.
fn wanted(store: &Store, notice: &Value, dir: &Path) -> Result<Option<Wanted>> {
    let text = |key: &str| notice.get(key).and_then(Value::as_str);
    let (Some(created), Some(device), Some(hash), Some("copy"), Some(sig), Some(to)) = (
        text("created"),
        text("device"),
        text("hash"),
        text("legacy"),
        text("sig"),
        text("to"),
    ) else {
        return Ok(None);
    };
    if to != store.device_id()? {
        return Ok(None);
    }
    let Some(owner) = owner_of(store, device)? else {
        return Ok(None);
    };
    if !signed_by(store, device, &["copy", device, to, created, hash], sig)? {
        return Ok(None);
    }
    // Nothing a blocked person wrote reaches this Device's storage.
    if store.is_blocked(&owner)? || store.blocked_devices()?.contains(device) {
        return Ok(None);
    }
    let Ok(at) = parse_time(created) else {
        return Ok(None);
    };
    if held(store, &owner, dir)?.is_some_and(|h| h.created >= at) {
        return Ok(None);
    }
    Ok(Some(Wanted {
        owner,
        device: device.to_string(),
        hash: hash.to_string(),
        at,
    }))
}

/// Whether this Device takes the copy `notice` announces into `dir`
/// ([`take_copy`]), asked before its file travels: the notice alone says
/// all but the file's hash and header.
pub fn copy_wanted(store: &Store, notice: &Value, dir: &Path) -> Result<bool> {
    Ok(wanted(store, notice, dir)?.is_some())
}

/// Takes the copy at `path` that came with `notice` ([`offer_for`]) into
/// `dir`, in place of the one held of the same person: only from another
/// person's Device that signed the notice for this one, whose Profile
/// kept here binds it and who is not blocked here, of the hash and time
/// the notice names, and newer than the one held. What is held now; none
/// when it was not taken. The file at `path` stays for the caller to
/// delete.
pub fn take_copy(
    store: &Store,
    notice: &Value,
    path: &Path,
    dir: &Path,
) -> Result<Option<HeldLegacy>> {
    let Some(Wanted {
        owner,
        device,
        hash,
        at,
    }) = wanted(store, notice, dir)?
    else {
        return Ok(None);
    };
    if !path.is_file() || file_hash(path)? != hash {
        return Ok(None);
    }
    let header = match read_header(path) {
        Ok(Some(header)) => header,
        Ok(None) | Err(Error::Backup(_)) => return Ok(None),
        Err(e) => return Err(e),
    };
    if header.created != at {
        return Ok(None);
    }
    let name = held_name(&owner);
    let target = dir.join(&name);
    let tmp = dir.join(format!("{name}.tmp"));
    std::fs::copy(path, &tmp)?;
    std::fs::rename(&tmp, &target)?;
    let mut kept = json!({
        "created": dart_iso(at),
        "device": device,
        "file": name,
    });
    kept.sort_all_objects();
    store.set_local_setting(&format!("{HELD_PREFIX}{owner}"), &kept.to_string())?;
    Ok(Some(HeldLegacy {
        owner,
        created: at,
        device,
        path: target,
    }))
}

/// Takes the removal `notice` ([`removal_for`]): deletes the copy held
/// of the person whose Device signed it for this one, when it was made
/// before the removal. Whether one was deleted.
pub fn take_removal(store: &Store, notice: &Value, dir: &Path) -> Result<bool> {
    let text = |key: &str| notice.get(key).and_then(Value::as_str);
    let (Some(at), Some(device), Some("removed"), Some(sig), Some(to)) = (
        text("at"),
        text("device"),
        text("legacy"),
        text("sig"),
        text("to"),
    ) else {
        return Ok(false);
    };
    if to != store.device_id()? {
        return Ok(false);
    }
    let Some(owner) = owner_of(store, device)? else {
        return Ok(false);
    };
    let Ok(when) = parse_time(at) else {
        return Ok(false);
    };
    if !signed_by(store, device, &["removed", device, to, at], sig)? {
        return Ok(false);
    }
    let Some(held) = held(store, &owner, dir)? else {
        return Ok(false);
    };
    if held.created >= when {
        return Ok(false);
    }
    std::fs::remove_file(&held.path)?;
    store.remove_local_setting(&format!("{HELD_PREFIX}{owner}"))?;
    Ok(true)
}

/// A Legacy copy opened with its Legacy Sheet: the Backup in it, written
/// out, and the content key that reads it.
#[derive(Clone, PartialEq, Eq)]
pub struct OpenedLegacy {
    /// The Profile id of the person whose Backup it is.
    pub owner: String,
    /// When the Backup was made.
    pub created: DateTime<Utc>,
    /// Where the Backup lies, still sealed with `content_key`.
    pub backup_path: PathBuf,
    pub content_key: [u8; KEY_BYTES],
}

impl std::fmt::Debug for OpenedLegacy {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("OpenedLegacy")
            .field("owner", &self.owner)
            .field("created", &self.created)
            .field("backup_path", &self.backup_path)
            .finish_non_exhaustive()
    }
}

/// Opens the copy `held` with the Legacy Sheet's `sheet_code`, as typed
/// or scanned, and this Device's own X25519 secret: both are needed.
/// Writes the Backup in it to `out_path` and checks every chunk of it
/// with its content key. The refusals of [`open_copy`], and
/// [`Problem::WrongSecret`] for a code that is no Legacy key; nothing is
/// left at `out_path` then.
pub fn open(
    store: &Store,
    held: &HeldLegacy,
    sheet_code: &str,
    out_path: &Path,
) -> Result<OpenedLegacy> {
    let legacy_key = recovery::decode_code(sheet_code).ok_or(problem(Problem::WrongSecret))?;
    let box_secret = box_secret_of(store.signing_key()?.seed());
    let content_key = open_copy(&held.path, &legacy_key, &box_secret, out_path)?;
    if let Err(e) = check_chunks(out_path, &content_key) {
        let _ = std::fs::remove_file(out_path);
        return Err(match e {
            Error::Backup(Problem::NeedsUpdate) => e,
            _ => problem(Problem::Damaged),
        });
    }
    Ok(OpenedLegacy {
        owner: held.owner.clone(),
        created: held.created,
        backup_path: out_path.to_path_buf(),
        content_key,
    })
}

/// Opens every chunk of the Backup at `path` with `content_key`, to its
/// last one; [`Problem::Damaged`] for one that does not open.
fn check_chunks(path: &Path, content_key: &[u8; KEY_BYTES]) -> Result<()> {
    let header = backup::read_header(path)?.ok_or(problem(Problem::Damaged))?;
    let hash = header.hash();
    let whole = header
        .chunk
        .saturating_add(SEAL_NONCE_BYTES)
        .saturating_add(SEAL_TAG_BYTES);
    let mut input = File::open(path)?;
    input.seek(SeekFrom::Start(
        (header.line.len() as u64).saturating_add(1),
    ))?;
    let mut index = 0u64;
    loop {
        let sealed = read_up_to(&mut input, whole)?;
        let last = sealed.len() < whole;
        let aad = backup::sealed_as::chunk(&hash, index, last);
        unseal(content_key, &sealed, &aad).ok_or(problem(Problem::Damaged))?;
        index = index.saturating_add(1);
        if last {
            return Ok(());
        }
    }
}

#[cfg(test)]
mod tests;
