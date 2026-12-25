//! A Profile as an AXT record (obf-1332, ADR 0088), as the Dart core's
//! `axt_profile_test.dart`: the file, and the exchange nearby with both
//! stores in one process, the one showing its code on this machine's network address.

// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use std::net::{IpAddr, Ipv4Addr};
use std::sync::atomic::{AtomicI64, Ordering as AtomicOrdering};
use std::sync::{Arc, Mutex};
use std::time::{Duration as Wait, Instant};

use axt_protocol::{Callbacks, ConnectionEvent, QrLocal, QrPayload};
use chrono::TimeZone;

use super::nearby::NearbyEvent;
use super::profile::{ProfileExchangeEnd, ProfileExchanged, description, record_bytes, value_of};
use super::*;
use crate::cards::{CardOpened, CardTaken, axt_file_name};
use crate::lan::{answer_sync, apply_answer, sync_request};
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

/// A Device of its own person named `name`, with a picture.
fn device(seed: u8, name: &str) -> Made<Store> {
    device_on(ticking(), seed, name)
}

/// [`device`] on `clock`.
fn device_on(clock: crate::Clock, seed: u8, name: &str) -> Made<Store> {
    let store = Store::in_memory(clock, move || Ok(SigningKey::from_seed([seed; 32])))?;
    OwnProfile::new(&store).apply_defaults(name, None)?;
    // A Profile picture the Dart core made.
    let picture = include_bytes!("../../../../fixtures/shared/override.jpg");
    OwnProfile::new(&store).set_picture(Some(picture.to_vec()))?;
    Ok(store)
}

/// A Device of its own person named `name`, on the defaults, on `clock`.
fn plain_device(clock: crate::Clock, seed: u8, name: &str) -> Made<Store> {
    let store = Store::in_memory(clock, move || Ok(SigningKey::from_seed([seed; 32])))?;
    OwnProfile::new(&store).apply_defaults(name, None)?;
    Ok(store)
}

/// A clock shared by the Devices of one person, so the entries they
/// exchange are dated in the order they were written.
fn clock_of(ticks: &Arc<AtomicI64>) -> crate::Clock {
    let ticks = Arc::clone(ticks);
    Box::new(move || {
        let n = ticks.fetch_add(1, AtomicOrdering::SeqCst) + 1;
        let start = Utc.with_ymd_and_hms(2026, 3, 1, 9, 0, 0).single();
        start.unwrap_or_default() + chrono::Duration::seconds(n)
    })
}

fn id_of(store: &Store) -> Made<String> {
    Ok(OwnProfile::new(store).get()?.ok_or("a Profile")?.id)
}

fn read(store: &Store, bytes: &[u8]) -> Made<AxtFile> {
    Ok(store.axt_read(bytes, &utc)?.map_err(|_| "no AXT file")?)
}

/// Every row of the library's state of `store`.
fn rows(store: &Store) -> Made<Vec<(String, Vec<u8>)>> {
    Ok(store.with_connection(|db| {
        let mut stmt = db.prepare("SELECT key, value FROM axt_state ORDER BY key")?;
        let rows = stmt.query_map([], |r| Ok((r.get(0)?, r.get(1)?)))?;
        Ok(rows.collect::<rusqlite::Result<Vec<(String, Vec<u8>)>>>()?)
    })?)
}

/// One LAN session without the network: `joiner` joins `host`.
fn exchange(joiner: &Store, host: &Store) -> TestResult {
    let request = sync_request(joiner, &host.version_vector()?, "Phone", "", "")?;
    let (answer, _) = answer_sync(host, &request, "Desk")?.ok_or("an answer")?;
    apply_answer(joiner, &answer)?;
    Ok(())
}

/// Another app with the key `seed` and the manifest `manifest` that
/// connects to the code `code`, offers one `ProfileCard` holding `card`
/// under `id` once the other end is ready, sends it once accepted and
/// closes once it is answered or declined, while `poll` drives the other
/// end; whether the other end accepted the type.
fn offer_from(
    seed: [u8; 32],
    code: &str,
    manifest: Value,
    card: &str,
    id: &str,
    mut poll: impl FnMut() -> TestResult,
) -> Made<bool> {
    let node = Arc::new(Mutex::new(AxtNode::open(
        MemoryStore::default(),
        SigningSeed::new(seed),
        EncryptionSeed::new([3; 32]),
        NodeConfig::new(manifest),
    )));
    let connection = AxtNode::connect(
        &node,
        &QrPayload::parse(code)?,
        Callbacks {
            on_record: Box::new(|_, _| Ok(())),
            current_value: Box::new(|_, _, _| Ok(None)),
        },
        None,
    )?;
    let card_type = description()?;
    let deadline = Instant::now() + Wait::from_secs(30);
    let mut accepted = false;
    loop {
        poll()?;
        while let Some(event) = connection.next_event_within(Wait::ZERO) {
            match event {
                ConnectionEvent::Ready => {
                    if connection.offer(&[(&card_type, 1)]).is_err() {
                        connection.close();
                    }
                }
                ConnectionEvent::Answered {
                    accepted: yes,
                    type_name,
                } if type_name == types::PROFILE_CARD => {
                    accepted = yes;
                    let record = OutgoingRecord::new(id, &card_type, value_of(card));
                    if !yes || connection.send(&[record]).is_err() {
                        connection.close();
                    }
                }
                ConnectionEvent::Acknowledged { .. } => connection.close(),
                ConnectionEvent::Closed => return Ok(accepted),
                _ => {}
            }
        }
        assert!(Instant::now() < deadline, "the other app never closed");
        std::thread::sleep(Wait::from_millis(5));
    }
}

#[test]
fn a_profile_goes_as_one_profile_card_record_whose_card_adds_the_person_not_verified() -> TestResult
{
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let bytes = ann.axt_write_profile(false)?.ok_or("a file")?;
    assert_eq!(axt_file_name("Ann"), "Ann.axt");
    assert_eq!(axt_file_name("con"), "_con.axt");
    let file = read(&ben, &bytes)?;
    assert_eq!(
        file.sender,
        hex::encode(ann.axt_public_key()?.ok_or("Ann's AXT key")?)
    );
    assert!(file.records.is_empty());
    assert!(file.asks);
    assert_eq!(
        file.profile_cards,
        vec![ann.profile_card_text()?.ok_or("a card")?]
    );
    assert_eq!(
        ben.axt_open_profiles(&file)?,
        vec![CardOpened {
            taken: CardTaken::Added,
            id: Some(id_of(&ann)?),
            offer_back: true,
        }]
    );
    assert!(!ben.person_verified(&id_of(&ann)?)?);
    assert!(ben.person_shown(&id_of(&ann)?)?.picture.is_some());
    assert!(Notes::new(&ben).all()?.is_empty());

    // His answer offers none; her own file keeps nothing.
    let back = ben.axt_write_profile(true)?.ok_or("a file")?;
    let answer = ann.axt_open_profiles(&read(&ann, &back)?)?;
    assert_eq!(
        answer
            .iter()
            .map(|o| (o.taken, o.offer_back))
            .collect::<Vec<_>>(),
        [(CardTaken::Added, false)]
    );
    let own = ann.axt_open_profiles(&read(&ann, &bytes)?)?;
    assert_eq!(
        own.iter().map(|o| o.taken).collect::<Vec<_>>(),
        [CardTaken::Own]
    );
    Ok(())
}

#[test]
fn the_record_holds_the_cards_bytes_and_nothing_else() -> TestResult {
    let ann = device(1, "Ann")?;
    let card = ann.profile_card_text()?.ok_or("a card")?;
    let bytes = record_bytes(&card)?;
    let value = description()?.decode(&bytes)?;
    assert_eq!(profile::card_of(Some(&value)), Some(card));
    assert_eq!(super::profile::fingerprint()?.len(), 16);
    assert!(
        !type_descriptions()?
            .iter()
            .any(|d| d.name() == types::PROFILE_CARD)
    );
    Ok(())
}

#[test]
fn a_profile_card_record_never_becomes_a_note_and_the_librarys_state_stays_as_it_was() -> TestResult
{
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    // Ben knows the library's state already from a file he wrote.
    let milk = Notes::new(&ben).capture("Milk", None, None)?.id;
    ben.axt_write(std::slice::from_ref(&milk))?;
    let before = rows(&ben)?;
    assert!(!before.is_empty());
    let bytes = ann.axt_write_profile(false)?.ok_or("a file")?;
    assert!(rows(&ann)?.is_empty());
    let file = read(&ben, &bytes)?;
    let card_id = record_id(&id_of(&ann)?, types::PROFILE_CARD);
    assert!(
        ben.axt_take(&file, std::slice::from_ref(&card_id), None)?
            .is_empty()
    );
    assert!(
        ben.axt_take_with(&file, std::slice::from_ref(&card_id), None, true)?
            .is_empty()
    );
    let notes: Vec<String> = Notes::new(&ben).all()?.into_iter().map(|n| n.id).collect();
    assert_eq!(notes, [milk]);
    assert_eq!(rows(&ben)?, before);
    // Not remembered: the next file asks again.
    assert!(read(&ben, &bytes)?.asks);
    // Nor from a live connection.
    let card = ann.profile_card_text()?.ok_or("a card")?;
    let change = RecordChange {
        sender: file.sender.clone(),
        id: card_id,
        type_name: Some(types::PROFILE_CARD.into()),
        value: Some(value_of(&card)),
        outcome: Outcome::Applied,
        kind: axt_protocol::RecordChangeKind::Changed,
    };
    assert!(!ben.axt_take_live(&change, None, &utc)?);
    assert_eq!(Notes::new(&ben).all()?.len(), 1);
    Ok(())
}

#[test]
fn old_card_files_and_links_are_still_read() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let file = ann.profile_card_file(false)?.ok_or("a card file")?;
    assert_eq!(ben.open_profile_card_file(&file)?.taken, CardTaken::Added);
    assert!(ben.person_shown(&id_of(&ann)?)?.picture.is_some());
    let link = ann.profile_card(false)?.ok_or("a link")?;
    assert_eq!(
        ben.open_profile_card(&link, false)?.taken,
        CardTaken::Unchanged
    );
    Ok(())
}

#[test]
fn profiles_go_both_ways_in_one_connection_the_scanner_takes_the_shower_verified() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let mut shower = ann.profile_exchange(lan()?)?.ok_or("Ann's card")?;
    let mut scan = ben.profile_scan(shower.code(), true)?;
    let deadline = Instant::now() + Wait::from_secs(30);
    let mut shown: Vec<ProfileExchanged> = Vec::new();
    let mut scanned = None;
    while scanned.is_none() || shown.is_empty() {
        shown.extend(shower.poll(&ann)?);
        if scanned.is_none() {
            scanned = scan.poll(&ben)?;
        }
        assert!(Instant::now() < deadline, "{scanned:?} {shown:?}");
        std::thread::sleep(Wait::from_millis(5));
    }
    shown.extend(shower.close(&ann)?);
    let scanned = scanned.ok_or("the scan's end")?;

    assert_eq!(
        scanned,
        ProfileExchanged {
            end: ProfileExchangeEnd::Exchanged,
            taken: Some(CardOpened {
                taken: CardTaken::Added,
                id: Some(id_of(&ann)?),
                offer_back: false,
            }),
            sent: true,
        }
    );
    assert!(ben.person_verified(&id_of(&ann)?)?);
    assert!(ben.person_shown(&id_of(&ann)?)?.picture.is_some());

    assert_eq!(
        shown,
        [ProfileExchanged {
            end: ProfileExchangeEnd::Exchanged,
            taken: Some(CardOpened {
                taken: CardTaken::Added,
                id: Some(id_of(&ben)?),
                offer_back: false,
            }),
            sent: true,
        }]
    );
    assert!(!ann.person_verified(&id_of(&ben)?)?);
    assert!(ann.person_shown(&id_of(&ben)?)?.picture.is_some());

    // Nothing kept but the Profiles: no sender, no Note.
    assert!(rows(&ann)?.is_empty());
    assert!(rows(&ben)?.is_empty());
    assert!(Notes::new(&ann).all()?.is_empty());
    assert!(Notes::new(&ben).all()?.is_empty());
    Ok(())
}

#[test]
fn a_key_of_the_users_own_is_neither_scanned_nor_taken_from() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let mut shower = ann.profile_exchange(lan()?)?.ok_or("Ann's card")?;
    let mut own = ann.profile_scan(shower.code(), true)?;
    assert_eq!(
        own.poll(&ann)?.map(|e| e.end),
        Some(ProfileExchangeEnd::OwnDevice)
    );
    let mut none = ben.profile_scan("AXT:NOCODE", true)?;
    assert_eq!(
        none.poll(&ben)?.map(|e| e.end),
        Some(ProfileExchangeEnd::NoCode)
    );
    // An app signing with Ann's Device key, as an older file of hers did
    // (ADR 0084), offers Ben's card.
    let code = shower.code().to_string();
    let bens = ben.profile_card_text()?.ok_or("Ben's card")?;
    let mut outcomes = Vec::new();
    offer_from(
        *ann.signing_key()?.seed(),
        &code,
        profile::manifest(),
        &bens,
        &record_id(&id_of(&ben)?, types::PROFILE_CARD),
        || {
            outcomes.extend(shower.poll(&ann)?);
            Ok(())
        },
    )?;
    outcomes.extend(shower.close(&ann)?);
    assert_eq!(
        outcomes,
        [ProfileExchanged {
            end: ProfileExchangeEnd::OwnDevice,
            taken: None,
            sent: false,
        }]
    );
    assert_eq!(ann.person_code(&id_of(&ben)?)?, None);
    Ok(())
}

#[test]
fn a_profile_card_offered_to_take_from_an_app_nearby_is_declined() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let mut take = ben.axt_nearby_take(lan()?)?;
    let code = take.code().to_string();
    let card = ann.profile_card_text()?.ok_or("Ann's card")?;
    let seed = ann
        .make_axt_key(&mut crate::backup::system_random)?
        .ok_or("Ann's AXT key")?;
    let accepted = offer_from(
        seed,
        &code,
        profile::manifest(),
        &card,
        &record_id(&id_of(&ann)?, types::PROFILE_CARD),
        || {
            for event in take.poll(&ben, &utc)? {
                if let NearbyEvent::KeyUnknown { connection, .. } = event {
                    take.accept(connection)?;
                }
            }
            Ok(())
        },
    )?;
    assert!(!accepted);
    assert_eq!(take.taken(), 0);
    take.close(&ben, &utc)?;
    assert!(Notes::new(&ben).all()?.is_empty());
    assert_eq!(ben.person_code(&id_of(&ann)?)?, None);
    Ok(())
}

// obf-1330: the code of an exchange holds the AXT key and where it
// listens, nothing of the Profile, so a long name and more Devices leave
// its length as it was.
#[test]
fn obf_1330_the_code_of_an_exchange_does_not_grow_with_the_profiles_name_or_its_devices()
-> TestResult {
    let ticks = Arc::new(AtomicI64::new(0));
    let ann = device_on(clock_of(&ticks), 1, "Ann")?;
    let code = |store: &Store| -> Made<(String, QrPayload)> {
        let shower = store.profile_exchange(lan()?)?.ok_or("a card")?;
        let text = shower.code().to_string();
        shower.close(store)?;
        let payload = QrPayload::parse(&text)?;
        assert_eq!(Some(payload.signing_key), store.axt_public_key()?);
        Ok((text, payload))
    };
    // Each code with the same port, as the system picks another each time.
    let length = |p: &QrPayload| -> Made<usize> {
        let local = p.local.as_ref().ok_or("an address")?;
        Ok(QrPayload {
            signing_key: p.signing_key,
            encryption_key: None,
            local: Some(QrLocal {
                addresses: local.addresses.clone(),
                port: 40000,
            }),
            relay: None,
            join: false,
        }
        .to_text()?
        .len())
    };

    let (short, short_payload) = code(&ann)?;
    let short_card = ann.profile_card(false)?.ok_or("a card")?;
    let desk = plain_device(clock_of(&ticks), 3, "Ann at the desk")?;
    let laptop = plain_device(clock_of(&ticks), 4, "Ann on the go")?;
    exchange(&desk, &ann)?;
    exchange(&laptop, &ann)?;
    exchange(&desk, &ann)?;
    // As long as a name may be (`NAME_MAX`).
    let long_name = "\u{1F600}".repeat(40);
    OwnProfile::new(&ann).rename(&long_name)?;
    exchange(&desk, &ann)?;
    let (long, long_payload) = code(&ann)?;
    // What grew: the name kept, and the card as the QR of old held it.
    assert_eq!(
        OwnProfile::new(&ann).get()?.map(|p| p.name),
        Some(long_name)
    );
    let long_card = ann.profile_card(false)?.ok_or("a card")?;
    assert!(long_card.len() > short_card.len() + 150);
    for p in [&short_payload, &long_payload] {
        assert!(p.encryption_key.is_none());
        assert!(p.relay.is_none());
        assert!(!p.join);
        assert_eq!(
            p.local.as_ref().map(|l| l.addresses.clone()),
            lan()?.map(|address| vec![address])
        );
    }
    assert_eq!(length(&long_payload)?, length(&short_payload)?);
    assert_eq!(long.len(), short.len());
    assert!(long.len() <= 696);
    Ok(())
}

// Without a network the exchange listens on every address, and its code
// names none: a code never holds the loopback.
#[test]
fn an_exchange_on_no_single_address_shows_a_code_that_names_none() -> TestResult {
    let ticks = Arc::new(AtomicI64::new(0));
    let ann = device_on(clock_of(&ticks), 1, "Ann")?;
    let every = Some(IpAddr::V4(Ipv4Addr::UNSPECIFIED));
    let shower = ann.profile_exchange(every)?.ok_or("a card")?;
    let code = QrPayload::parse(shower.code())?;
    assert!(code.local.is_none());
    assert!(!code.is_same_phone());
    shower.close(&ann)?;
    Ok(())
}
