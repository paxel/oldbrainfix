//! Apps nearby (obf-1033, ADR 0085), as the Dart core's
//! `axt_nearby_test.dart`: two stores in one process, the one listening
//! on this machine's network address.

// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use std::net::{IpAddr, Ipv4Addr};
use std::sync::{Arc, Mutex};
use std::time::{Duration as Wait, Instant};

use axt_protocol::{Callbacks, ConnectionEvent, QrPayload};

use super::nearby::{NearbyEvent, NearbyRefused, NearbySend, NearbySent, NearbyTake};
use super::*;
use crate::store::tests::ticking;
use crate::{OwnProfile, SigningKey};

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;
type Made<T> = std::result::Result<T, Box<dyn std::error::Error>>;

/// This machine's address on its local network: a code never names the
/// loopback, so these tests need a network.
fn lan() -> Made<Option<IpAddr>> {
    let address = crate::lan::lan_address().ok_or("these tests need a network address")?;
    Ok(Some(IpAddr::V4(address)))
}

fn utc(at: DateTime<Utc>) -> chrono::NaiveDateTime {
    at.naive_utc()
}

/// A Device of its own person named `name`.
fn device(seed: u8, name: &str) -> Made<Store> {
    let store = Store::in_memory(ticking(), move || Ok(SigningKey::from_seed([seed; 32])))?;
    OwnProfile::new(&store).apply_defaults(name, None)?;
    Ok(store)
}

/// Every row of the library's state of `store`.
fn rows(store: &Store) -> Made<Vec<(String, Vec<u8>)>> {
    Ok(store.with_connection(|db| {
        let mut stmt = db.prepare("SELECT key, value FROM axt_state ORDER BY key")?;
        let rows = stmt.query_map([], |r| Ok((r.get(0)?, r.get(1)?)))?;
        Ok(rows.collect::<rusqlite::Result<Vec<(String, Vec<u8>)>>>()?)
    })?)
}

/// Whether a row of the library's state of `store` names `key`.
fn knows(store: &Store, key: &[u8; 32]) -> Made<bool> {
    let text = hex::encode(key);
    Ok(rows(store)?.iter().any(|(k, v)| {
        k.contains(&text)
            || String::from_utf8_lossy(v).contains(&text)
            || v.windows(32).any(|w| w == key)
    }))
}

/// Polls both sides until the sending ends and the taking side saw its
/// connection end, accepting or declining each app the taking side does
/// not know; how the sending ended and every event of the taking side.
fn run(
    ben: &Store,
    take: &mut NearbyTake,
    ann: &Store,
    send: &mut NearbySend,
    accept: bool,
) -> Made<(NearbySent, Vec<NearbyEvent>)> {
    let deadline = Instant::now() + Wait::from_secs(30);
    let mut events = Vec::new();
    let mut end = None;
    loop {
        for event in take.poll(ben, &utc)? {
            if let NearbyEvent::KeyUnknown { connection, .. } = &event {
                if accept {
                    take.accept(*connection)?;
                } else {
                    take.decline(*connection)?;
                }
            }
            events.push(event);
        }
        if end.is_none() {
            end = send.poll(ann)?;
        }
        let closed = events
            .iter()
            .any(|e| matches!(e, NearbyEvent::Closed { .. }));
        if let (Some(end), true) = (&end, closed) {
            return Ok((end.clone(), events));
        }
        if Instant::now() > deadline {
            return Err(format!("no end: {end:?} {events:?}").into());
        }
        std::thread::sleep(Wait::from_millis(5));
    }
}

fn sending(ann: &Store, code: &str, ids: &[String]) -> Made<NearbySend> {
    Ok(ann
        .axt_nearby_send(code, ids, false)?
        .map_err(|e| format!("{e:?}"))?)
}

#[test]
fn notes_sent_to_an_app_nearby_come_in_once_its_key_is_accepted() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let notes = Notes::new(&ann);
    let milk = notes.capture("Milk", None, None)?.id;
    let bread = notes.capture("Bread", None, None)?.id;
    let dentist = notes.capture("Dentist", None, None)?.id;
    let ten = ClockTime::new(10, 0).ok_or("ten")?;
    Routines::new(&ann).spawn(
        &dentist,
        &Schedule::new(Day::new(2026, 12, 3), &[ten], None).ok_or("once")?,
    )?;
    let ids = vec![milk.clone(), bread, dentist];

    let mut take = ben.axt_nearby_take(lan()?)?;
    let mut send = sending(&ann, take.code(), &ids)?;
    let (end, events) = run(&ben, &mut take, &ann, &mut send, true)?;
    assert_eq!(
        end,
        NearbySent::Sent {
            sent: 3,
            acknowledged: 3
        }
    );
    assert!(events.iter().any(|e| matches!(
        e,
        NearbyEvent::KeyUnknown { app_name, .. } if app_name.as_deref() == Some("Old Brain Fix")
    )));
    assert_eq!(take.taken(), 3);
    take.close(&ben, &utc)?;
    let sender = hex::encode(ann.axt_public_key()?.ok_or("Ann's AXT key")?);
    let mut taken = Notes::new(&ben).unsorted()?;
    taken.sort_by(|a, b| a.text.cmp(&b.text));
    let texts: Vec<&str> = taken.iter().map(|n| n.text.as_str()).collect();
    assert_eq!(texts, ["Bread", "Dentist", "Milk"]);
    for note in &taken {
        let from = ben.axt_from(&note.id)?.ok_or("where it came from")?;
        assert_eq!(from.version, 0);
        assert_eq!(from.sender, sender);
    }
    assert_eq!(Routines::new(&ben).of_note(&taken[1].id)?.len(), 1);

    // Remembered now: nothing asks, and what did not change comes no more.
    let mut take = ben.axt_nearby_take(lan()?)?;
    let mut send = sending(&ann, take.code(), &ids)?;
    let (end, events) = run(&ben, &mut take, &ann, &mut send, false)?;
    assert_eq!(
        end,
        NearbySent::Sent {
            sent: 3,
            acknowledged: 3
        }
    );
    assert!(
        !events
            .iter()
            .any(|e| matches!(e, NearbyEvent::KeyUnknown { .. }))
    );
    assert_eq!(take.taken(), 0);
    take.close(&ben, &utc)?;
    assert_eq!(Notes::new(&ben).unsorted()?.len(), 3);

    // A change comes as one, keeping the version the Note was taken with.
    notes.edit(&milk, "Milk and eggs")?;
    let mut take = ben.axt_nearby_take(lan()?)?;
    let mut send = sending(&ann, take.code(), &ids)?;
    run(&ben, &mut take, &ann, &mut send, false)?;
    assert_eq!(take.taken(), 1);
    take.close(&ben, &utc)?;
    let milk_taken = &taken[2].id;
    let note = Notes::new(&ben).by_id(milk_taken)?.ok_or("Milk")?;
    assert_eq!(note.text, "Milk and eggs");
    assert_eq!(ben.axt_from(milk_taken)?.map(|f| f.version), Some(0));
    Ok(())
}

#[test]
fn an_app_declined_brings_nothing_and_is_not_remembered() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let milk = Notes::new(&ann).capture("Milk", None, None)?.id;
    let mut take = ben.axt_nearby_take(lan()?)?;
    let mut send = sending(&ann, take.code(), &[milk])?;
    let (end, _) = run(&ben, &mut take, &ann, &mut send, false)?;
    assert_eq!(end, NearbySent::Declined);
    assert_eq!(take.taken(), 0);
    take.close(&ben, &utc)?;
    assert!(Notes::new(&ben).all()?.is_empty());
    assert!(!knows(
        &ben,
        &ann.axt_public_key()?.ok_or("Ann's AXT key")?
    )?);
    Ok(())
}

#[test]
fn a_key_of_the_users_own_is_neither_sent_to_nor_taken_from() -> TestResult {
    let ben = device(2, "Ben")?;
    let mut take = ben.axt_nearby_take(lan()?)?;
    assert!(matches!(
        ben.axt_nearby_send(take.code(), &[], false)?,
        Err(NearbyRefused::OwnDevice)
    ));
    assert!(matches!(
        ben.axt_nearby_send("AXT:NOCODE", &[], false)?,
        Err(NearbyRefused::NoCode)
    ));
    // An app that signs with this Device's own key, as an older file of
    // it did (ADR 0084).
    let seed = *ben.signing_key()?.seed();
    let node = Arc::new(Mutex::new(AxtNode::open(
        MemoryStore::default(),
        SigningSeed::new(seed),
        EncryptionSeed::new([3; 32]),
        NodeConfig::new(manifest()),
    )));
    let code = QrPayload::parse(take.code())?;
    let connection = AxtNode::connect(
        &node,
        &code,
        Callbacks {
            on_record: Box::new(|_, _| Ok(())),
            current_value: Box::new(|_, _, _| Ok(None)),
        },
        None,
    )?;
    let deadline = Instant::now() + Wait::from_secs(30);
    let mut events = Vec::new();
    while !events
        .iter()
        .any(|e| matches!(e, NearbyEvent::Closed { .. }))
    {
        events.extend(take.poll(&ben, &utc)?);
        while let Some(event) = connection.next_event_within(Wait::ZERO) {
            if matches!(event, ConnectionEvent::Closed) {
                break;
            }
        }
        assert!(Instant::now() < deadline, "{events:?}");
        std::thread::sleep(Wait::from_millis(5));
    }
    assert!(
        events
            .iter()
            .any(|e| matches!(e, NearbyEvent::OwnDevice { .. }))
    );
    assert!(
        !events
            .iter()
            .any(|e| matches!(e, NearbyEvent::KeyUnknown { .. }))
    );
    take.close(&ben, &utc)?;
    assert!(Notes::new(&ben).all()?.is_empty());
    Ok(())
}

#[test]
fn a_live_change_keeps_the_version_taken_and_another_senders_changes_nothing() -> TestResult {
    use super::types_tests::App;
    let ben = device(2, "Ben")?;
    let note_type = type_descriptions()?
        .into_iter()
        .find(|d| d.name() == types::NOTE)
        .ok_or("a type")?;
    let note = |text: &str| -> Value {
        ax::Note {
            title: text.into(),
            text: text.into(),
            format: ax::NoteFormat::Plain,
            created: None,
            updated: None,
            tags: Vec::new(),
            relations: Vec::new(),
            extensions: Vec::new(),
        }
        .into()
    };
    let id = "3c4d5e6f-7a8b-4c9d-8e0f-1a2b3c4d5e6f";
    let mut app = App::new(150);
    let bytes = app.write(0, &[OutgoingRecord::new(id, &note_type, note("Milk"))])?;
    let file = ben.axt_read(&bytes, &utc)?.map_err(|_| "no AXT file")?;
    let made = ben.axt_take(&file, &[id.to_string()], None)?;
    let taken = made.first().ok_or("a Note")?;
    let version = file.records[0].version;
    let change = |sender: String, text: &str| RecordChange {
        sender,
        id: id.into(),
        type_name: Some(types::NOTE.into()),
        value: Some(note(text)),
        outcome: Outcome::Applied,
        kind: axt_protocol::RecordChangeKind::Changed,
    };
    // Another sender's record under the same id is no change of it.
    let other = hex::encode(App::new(90).key());
    assert!(!ben.axt_take_live(&change(other, "Not from the app"), None, &utc)?);
    let text = || -> Made<String> { Ok(Notes::new(&ben).by_id(taken)?.ok_or("Milk")?.text) };
    assert_eq!(text()?, "Milk");
    // The sender's change comes, and the Note keeps the file's version, so
    // the file stays older than it.
    assert!(ben.axt_take_live(&change(file.sender.clone(), "Milk and eggs"), None, &utc)?);
    assert_eq!(text()?, "Milk and eggs");
    assert_eq!(ben.axt_from(taken)?.map(|f| f.version), Some(version));
    let again = ben.axt_read(&bytes, &utc)?.map_err(|_| "no AXT file")?;
    assert_eq!(again.records[0].kind, AxtRecordKind::Stale);
    Ok(())
}

// Without a network the take listens on every address, and its code
// names none: a code never holds the loopback.
#[test]
fn a_take_on_no_single_address_shows_a_code_that_names_none() -> TestResult {
    let ben = device(2, "Ben")?;
    let take = ben.axt_nearby_take(Some(IpAddr::V4(Ipv4Addr::UNSPECIFIED)))?;
    let code = QrPayload::parse(take.code())?;
    assert!(code.local.is_none());
    assert!(!code.is_same_phone());
    take.close(&ben, &utc)?;
    Ok(())
}
