use super::*;
use crate::backup::{self, Kdf, restore, set_up, system_random, write_backup};
use crate::signing::{ImportReport, KeyTrust, SigningKey};
use crate::store::tests::ticking;

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;

fn fixture() -> std::result::Result<Value, serde_json::Error> {
    serde_json::from_str(include_str!("../../../../fixtures/successor/expected.json"))
}

fn pairs(value: Option<&Value>) -> Vec<(String, String)> {
    value
        .and_then(Value::as_array)
        .map(|list| {
            list.iter()
                .filter_map(|pair| {
                    Some((
                        pair.get(0)?.as_str()?.to_string(),
                        pair.get(1)?.as_str()?.to_string(),
                    ))
                })
                .collect()
        })
        .unwrap_or_default()
}

#[test]
fn the_record_is_written_and_taken_as_the_dart_core_does() -> TestResult {
    let fixture = fixture()?;
    let store = Store::in_memory(ticking(), || Ok(SigningKey::from_seed([3; 32])))?;
    for (key, value) in pairs(fixture.get("settings")) {
        store.set_local_setting(&key, &value)?;
    }
    let written = fixture.get("written").ok_or("no record")?;
    for (app, name) in [
        (SettingsApp::Phone, "phone"),
        (SettingsApp::Desktop, "desktop"),
    ] {
        assert_eq!(
            local_record(&store, app)?.as_ref(),
            written.get(name),
            "{name}"
        );
    }
    let taken = fixture.get("taken").ok_or("no taken")?;
    for (app, name, other) in [
        (SettingsApp::Phone, "phone", "desktop"),
        (SettingsApp::Desktop, "desktop", "phone"),
    ] {
        let expected = taken.get(name).ok_or("no app")?;
        let record = |key: &str| written.get(key).cloned().unwrap_or_default();
        assert_eq!(
            taken_local(&record(name), app),
            pairs(expected.get("written")),
            "{name}"
        );
        assert_eq!(
            taken_local(&record(other), app),
            pairs(expected.get("fromOther")),
            "{name} from {other}"
        );
        let crafted = fixture.get("crafted").ok_or("no crafted")?;
        assert_eq!(
            taken_local(crafted, app),
            pairs(expected.get("crafted")),
            "{name} crafted"
        );
    }
    assert!(taken_local(&Value::Null, SettingsApp::Desktop).is_empty());
    Ok(())
}

const CHEAP: Kdf = Kdf {
    memory: 64,
    iterations: 1,
    parallelism: 1,
};

#[test]
fn a_backup_restores_the_paired_devices_which_the_new_device_succeeds_the_old_one_with()
-> TestResult {
    let dir = tempfile::tempdir()?;
    let old = Store::in_memory(ticking(), || Ok(SigningKey::from_seed([1; 32])))?;
    let phone = Store::in_memory(ticking(), || Ok(SigningKey::from_seed([2; 32])))?;
    let record = phone.own_key_record()?;
    old.learn_keys(
        std::slice::from_ref(&record),
        Some(&record.device),
        &mut ImportReport::default(),
    )?;
    let paired = PairedDevice {
        id: phone.device_id()?,
        name: "Phone".into(),
        fingerprint: "cd".repeat(32),
        host: Some("192.168.1.20".into()),
        port: Some(47111),
        last_sync: old.now(),
        shared: false,
    };
    old.remember_device(&paired)?;
    old.set_hand_address(&paired.id, "phone.tail:47112")?;
    old.set_local_setting("lan:port", "47110")?;
    // The phone's locks, set on no desktop, would stay behind.
    old.set_local_setting("lockPin", "pbkdf2-sha256$1$aa$bb")?;
    old.tls_identity()?;
    let code = set_up(&old, "correct horse battery", CHEAP, &mut system_random)?;
    let path = dir.path().join(format!("b.{}", backup::EXTENSION));
    write_backup(&old, &path, &mut system_random)?;
    let key = crate::recovery::decode_code(&code).ok_or("no key")?;

    let next = Store::in_memory(ticking(), || Ok(SigningKey::from_seed([3; 32])))?;
    let got = restore(&next, &path, &key)?;
    assert!(got.complete);
    assert_eq!(got.paired, 1);
    assert_eq!(next.paired_device(&paired.id)?, Some(paired.clone()));
    assert_eq!(
        next.hand_address(&paired.id)?.map(|h| h.text()),
        Some("phone.tail:47112".to_string())
    );
    assert_eq!(
        next.pinned_key(&paired.id)?.map(|k| k.trust),
        Some(KeyTrust::Verified)
    );
    assert_eq!(next.local_setting("lan:port")?.as_deref(), Some("47110"));
    assert_eq!(next.local_setting("lockPin")?, None);
    // A certificate of its own, which the statement names, signed by the
    // old Device's key.
    let identity = next.tls_identity()?;
    assert_ne!(
        identity.fingerprint,
        old.held_tls_identity()?.ok_or("no identity")?.fingerprint
    );
    let statement = next.successor_statement()?.ok_or("no statement")?;
    assert_eq!(statement.old, old.device_id()?);
    assert_eq!(statement.device(), next.device_id()?);
    assert_eq!(statement.fingerprint, hex::encode(&identity.fingerprint));
    assert!(statement.signed_by(&old.signing_key()?.public_key()));
    // The phone takes it in the old Device's place.
    let peer_of_old = Store::in_memory(ticking(), || Ok(SigningKey::from_seed([2; 32])))?;
    let record = old.own_key_record()?;
    peer_of_old.learn_keys(
        std::slice::from_ref(&record),
        Some(&record.device),
        &mut ImportReport::default(),
    )?;
    peer_of_old.remember_device(&PairedDevice {
        id: old.device_id()?,
        name: "Desk".into(),
        ..paired
    })?;
    assert_eq!(
        peer_of_old.take_successor(Some(&statement))?,
        Some(next.device_id()?)
    );
    Ok(())
}
