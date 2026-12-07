//! The AXT key and the library's state (ADR 0084), as the Dart core's
//! `axt_key_test.dart`.

use std::sync::Arc;

use base64::Engine;
use base64::engine::general_purpose::STANDARD as BASE64;
use chrono::TimeZone;

use super::*;
use crate::backup::{self, Kdf, system_random};
use crate::keys::unseal;
use crate::places::Places;
use crate::shared::AreaRole;
use crate::store::tests::ticking;
use crate::{OwnProfile, SigningKey};

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;
type Made<T> = std::result::Result<T, Box<dyn std::error::Error>>;

const CHEAP: Kdf = Kdf {
    memory: 64,
    iterations: 1,
    parallelism: 1,
};

fn utc(at: DateTime<Utc>) -> chrono::NaiveDateTime {
    at.naive_utc()
}

/// A Device with its own Profile, named by the user when `named`.
fn own(seed: u8, device: &str, named: Option<&str>) -> Made<Store> {
    let store = Store::in_memory(ticking(), move || Ok(SigningKey::from_seed([seed; 32])))?;
    let profile = OwnProfile::new(&store);
    profile.apply_defaults(device, None)?;
    if let Some(named) = named {
        profile.rename(named)?;
    }
    Ok(store)
}

fn read(reader: &Store, bytes: &[u8]) -> Made<AxtFile> {
    Ok(reader.axt_read(bytes, &utc)?.map_err(|_| "no AXT file")?)
}

fn write(store: &Store, text: &str) -> Made<Vec<u8>> {
    let note = Notes::new(store).capture(text, None, None)?;
    Ok(store.axt_write(&[note.id])?)
}

fn key_of(from: u8, profile: &str) -> serde_json::Value {
    let key: Vec<u8> = (0..32u8).map(|i| from.wrapping_add(i)).collect();
    json!({"key": BASE64.encode(key), "profile": profile})
}

fn profile_id(store: &Store) -> Made<String> {
    Ok(OwnProfile::new(store).get()?.ok_or("a Profile")?.id)
}

/// One LAN session, `joiner` asking `host`, both of the user's own.
fn exchange(joiner: &Store, host: &Store) -> Made<(serde_json::Value, serde_json::Value)> {
    use crate::lan::{answer_sync, apply_answer, sync_request};
    let request = sync_request(joiner, &host.version_vector()?, "Phone", "", "")?;
    let (answer, _) = answer_sync(host, &request, "Desk")?.ok_or("an answer")?;
    apply_answer(joiner, &answer)?;
    Ok((request, answer))
}

#[test]
fn it_is_made_for_the_own_profile_with_the_first_file_and_signs_every_file() -> TestResult {
    let ann = own(1, "Ann", None)?;
    let ben = own(2, "Ben", None)?;
    assert_eq!(ann.axt_key()?, None);
    assert_eq!(ann.axt_key_to_send()?, None);
    let note = Notes::new(&ann).capture("Milk", None, None)?.id;
    let first = read(&ben, &ann.axt_write(std::slice::from_ref(&note))?)?;
    let key = BASE64.encode(ann.axt_key()?.ok_or("a key")?);
    let profile = profile_id(&ann)?;
    assert_eq!(
        ann.local_setting(AXT_KEY_SETTING)?,
        Some(format!(r#"{{"key":"{key}","profile":"{profile}"}}"#))
    );
    assert_eq!(
        ann.axt_key_to_send()?,
        Some(json!({"key": key, "profile": profile}))
    );
    let axt = ann.axt_public_key()?.ok_or("a public key")?;
    assert_eq!(first.sender, hex::encode(axt));
    assert_ne!(first.sender, hex::encode(ann.signing_key()?.public_key()));
    let second = read(&ben, &ann.axt_write(std::slice::from_ref(&note))?)?;
    assert_eq!(second.sender, first.sender);
    assert!(!first.from_own_device);
    assert!(read(&ann, &ann.axt_write(&[note])?)?.from_own_device);
    Ok(())
}

#[test]
fn without_an_own_profile_a_file_is_signed_with_the_device_key_and_stays_own() -> TestResult {
    let store = Store::in_memory(ticking(), || Ok(SigningKey::from_seed([3; 32])))?;
    let note = Notes::new(&store).capture("Milk", None, None)?.id;
    let before = store.axt_write(std::slice::from_ref(&note))?;
    assert_eq!(store.local_setting(AXT_KEY_SETTING)?, None);
    OwnProfile::new(&store).apply_defaults("Ann", None)?;
    let after = store.axt_write(&[note])?;
    let old = read(&store, &before)?;
    let current = read(&store, &after)?;
    assert_eq!(old.sender, hex::encode(store.signing_key()?.public_key()));
    let axt = store.axt_public_key()?.ok_or("a public key")?;
    assert_eq!(current.sender, hex::encode(axt));
    assert!(old.from_own_device);
    assert!(current.from_own_device);
    Ok(())
}

#[test]
fn it_is_taken_only_for_the_own_profile_only_whole_and_only_when_it_sorts_after() -> TestResult {
    let store = own(1, "Ada", None)?;
    let id = profile_id(&store)?;
    let sent = |v: serde_json::Value| store.take_axt_key(Some(&v));
    assert!(!store.take_axt_key(None)?);
    assert!(!sent(json!("key"))?);
    assert!(!sent(key_of(50, "another"))?);
    assert!(!sent(json!({"key": "no base64!", "profile": id}))?);
    assert!(!sent(json!({"key": "AQID", "profile": id}))?);
    assert!(!sent(json!({"key": 5, "profile": id}))?);
    assert!(!sent(json!({"profile": id}))?);
    assert_eq!(store.axt_key()?, None);
    // None held: taken.
    assert!(sent(key_of(50, &id))?);
    assert_eq!(store.axt_key_to_send()?, Some(key_of(50, &id)));
    // The same, or one that sorts before it: kept as it is.
    assert!(!sent(key_of(50, &id))?);
    assert!(!sent(key_of(10, &id))?);
    assert_eq!(store.axt_key_to_send()?, Some(key_of(50, &id)));
    // One that sorts after it: taken.
    assert!(sent(key_of(80, &id))?);
    assert_eq!(store.axt_key_to_send()?, Some(key_of(80, &id)));
    // One held for a Profile given up counts for nothing.
    store.set_local_setting(AXT_KEY_SETTING, &key_of(90, "gone").to_string())?;
    assert_eq!(store.axt_key()?, None);
    assert_eq!(store.axt_key_to_send()?, None);
    assert!(sent(key_of(10, &id))?);
    assert_eq!(store.axt_key_to_send()?, Some(key_of(10, &id)));
    Ok(())
}

#[test]
fn two_devices_of_one_profile_write_files_of_one_sender_each_its_own_to_the_other() -> TestResult {
    let desk = own(1, "Desk", Some("Ada"))?;
    let phone = own(2, "Pixel", None)?;
    let ben = own(3, "Ben", None)?;
    // The phone wrote a file before, with a key of the Profile it gives up
    // when it takes the desk's over.
    write(&phone, "Eggs")?;
    let given = phone.axt_key()?;
    let from_desk = write(&desk, "Milk")?;
    let (_, answer) = exchange(&phone, &desk)?;
    assert_eq!(profile_id(&phone)?, profile_id(&desk)?);
    assert_eq!(answer.get("axtKey"), desk.axt_key_to_send()?.as_ref());
    assert_eq!(phone.axt_key()?, desk.axt_key()?);
    assert_ne!(phone.axt_key()?, given);
    let from_phone = write(&phone, "Bread")?;
    let a = read(&ben, &from_desk)?;
    let b = read(&ben, &from_phone)?;
    assert_eq!(a.sender, b.sender);
    assert!(read(&desk, &from_phone)?.from_own_device);
    assert!(read(&phone, &from_desk)?.from_own_device);
    assert!(!a.from_own_device);
    Ok(())
}

#[test]
fn two_devices_that_made_one_apart_end_with_the_same() -> TestResult {
    let desk = own(1, "Desk", Some("Ada"))?;
    let phone = own(2, "Pixel", None)?;
    exchange(&phone, &desk)?;
    write(&desk, "Milk")?;
    write(&phone, "Eggs")?;
    let mut keys = Vec::new();
    for store in [&desk, &phone] {
        keys.push(BASE64.encode(store.axt_key()?.ok_or("a key")?));
    }
    keys.sort();
    exchange(&phone, &desk)?;
    exchange(&phone, &desk)?;
    for store in [&desk, &phone] {
        assert_eq!(
            Some(BASE64.encode(store.axt_key()?.ok_or("a key")?)),
            keys.last().cloned()
        );
    }
    Ok(())
}

#[test]
fn another_persons_device_neither_gets_nor_gives_it() -> TestResult {
    use crate::lan::{Joining, apply_answer_as, sync_request_as};
    let ann = own(1, "Ann", None)?;
    let ben = own(2, "Ben", None)?;
    write(&ann, "Milk")?;
    write(&ben, "Eggs")?;
    let ann_key = ann.axt_key_to_send()?;
    let ben_key = ben.axt_key_to_send()?;
    let house = Places::new(&ann).add_area("Household")?;
    let invite = crate::shared::Invite {
        area: ann.share(&house.id)?,
        role: AreaRole::Member,
    };
    let body = sync_request_as(
        &ben,
        &ann.version_vector()?,
        "Pixel",
        &ann.device_id()?,
        "",
        Joining::Invited,
    )?;
    assert!(body.get("axtKey").is_none());
    let (response, _) =
        ann.serve_sync_inviting(body.to_string().as_bytes(), "Desk", Some(&invite))?;
    let answer: serde_json::Value = serde_json::from_slice(&response.body)?;
    assert!(answer.get("axtKey").is_none());
    apply_answer_as(&ben, &answer, true, None)?;
    assert_eq!(ann.axt_key_to_send()?, ann_key);
    assert_eq!(ben.axt_key_to_send()?, ben_key);
    Ok(())
}

#[test]
fn a_backup_carries_it_a_restored_device_takes_it_a_legacy_space_never() -> TestResult {
    let dir = tempfile::tempdir()?;
    let ada = own(1, "Desk", Some("Ada"))?;
    write(&ada, "Milk")?;
    backup::set_up(&ada, "correct horse battery", CHEAP, &mut system_random)?;
    let path = dir.path().join(format!("ada.{}", backup::EXTENSION));
    backup::write_backup(&ada, &path, &mut system_random)?;
    let backup_key = ada.backup_key()?.ok_or("a backup key")?;
    let restored = Store::in_memory(ticking(), || Ok(SigningKey::from_seed([5; 32])))?;
    backup::restore(&restored, &path, &backup_key)?;
    assert_eq!(profile_id(&restored)?, profile_id(&ada)?);
    assert_eq!(restored.axt_key_to_send()?, ada.axt_key_to_send()?);
    let header = backup::read_header(&path)?.ok_or("a header")?;
    let content: [u8; 32] = unseal(&backup_key, &header.sealed_key, backup::sealed_as::KEY)
        .ok_or("the content key")?
        .try_into()
        .map_err(|_| "a key")?;
    let legacy = Store::in_memory(ticking(), || Ok(SigningKey::from_seed([6; 32])))?;
    backup::restore_content(&legacy, &path, &content)?;
    assert_eq!(profile_id(&legacy)?, profile_id(&ada)?);
    assert_eq!(legacy.local_setting(AXT_KEY_SETTING)?, None);
    legacy.set_local_setting(crate::store::LEGACY_SPACE_KEY, "ada")?;
    assert_eq!(legacy.make_axt_key(&mut system_random)?, None);
    assert_eq!(legacy.local_setting(AXT_KEY_SETTING)?, None);
    Ok(())
}

#[test]
fn the_libraries_state_keeps_versions_rising_when_the_clock_is_set_back() -> TestResult {
    let at = |d, h, m| Utc.with_ymd_and_hms(2026, 11, d, h, m, 0).single();
    let now = Arc::new(parking_lot::Mutex::new(at(20, 10, 0).ok_or("a time")?));
    let held = now.clone();
    let ann = Store::in_memory(Box::new(move || *held.lock()), || {
        Ok(SigningKey::from_seed([1; 32]))
    })?;
    OwnProfile::new(&ann).apply_defaults("Ann", None)?;
    let ben = own(2, "Ben", None)?;
    let note = Notes::new(&ann).capture("Milk", None, None)?.id;
    let version = |bytes: &[u8]| -> Made<i64> {
        Ok(read(&ben, bytes)?
            .records
            .first()
            .ok_or("a record")?
            .version)
    };
    let first = version(&ann.axt_write(std::slice::from_ref(&note))?)?;
    // Changed a minute later, then the clock goes back a day.
    *now.lock() = at(20, 10, 1).ok_or("a time")?;
    Notes::new(&ann).edit(&note, "Milk and eggs")?;
    *now.lock() = at(19, 10, 0).ok_or("a time")?;
    let second = version(&ann.axt_write(std::slice::from_ref(&note))?)?;
    assert!(second > first, "{second} after {first}");
    // The same record again keeps its version.
    assert_eq!(version(&ann.axt_write(&[note])?)?, second);
    Ok(())
}

#[test]
fn the_libraries_state_lies_beside_the_log_and_reading_keeps_nothing_there() -> TestResult {
    let ann = own(1, "Ann", None)?;
    let ben = own(2, "Ben", None)?;
    let rows = |store: &Store| -> Made<i64> {
        Ok(store.with_connection(|db| {
            Ok(db.query_row("SELECT count(*) FROM axt_state", [], |r| r.get(0))?)
        })?)
    };
    let bytes = write(&ann, "Milk")?;
    assert!(rows(&ann)? > 0);
    read(&ben, &bytes)?;
    assert_eq!(rows(&ben)?, 0);
    Ok(())
}
