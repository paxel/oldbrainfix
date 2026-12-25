// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use std::collections::HashMap;

use chrono::NaiveDateTime;

use super::*;
use crate::alarms::Alarms;
use crate::backup::{Kdf, Problem, set_up, system_random, write_backup};
use crate::bundle::write_bundle;
use crate::folder::{MemoryFolder, folder_sync, random_nonce};
use crate::join::SyncFailure;
use crate::lan::{
    Joining, answer_sync, answer_sync_inviting, apply_answer, apply_answer_as, sync_request,
    sync_request_as,
};
use crate::legacy::{LegacyContact, held_all, make_copy, offer_for, offer_sent, take_copy};
use crate::logins::Logins;
use crate::notes::Notes;
use crate::recovery;
use crate::routines::Routines;
use crate::schedule::{ClockTime, Day, Recurrence, Schedule};
use crate::shared::{AreaRole, Invite};
use crate::store::tests::ticking;
use crate::{PairedDevice, Places};

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;
type Made<T> = std::result::Result<T, Box<dyn std::error::Error>>;

const CHEAP: Kdf = Kdf {
    memory: 64,
    iterations: 1,
    parallelism: 1,
};

const PASSWORD: &str = "Zebra-Kiwi-77";
const CODE: &str = "otpauth://totp/Mail?secret=QUOKKA";

/// One clock for every store of a test, a second further at each
/// reading, so what was written later wins everywhere.
static TICKS: std::sync::atomic::AtomicI64 = std::sync::atomic::AtomicI64::new(0);

fn clock() -> Clock {
    let start = ticking()();
    Box::new(move || {
        let n = TICKS.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
        start + chrono::Duration::seconds(n)
    })
}

fn utc(t: DateTime<Utc>) -> NaiveDateTime {
    t.naive_utc()
}

fn device(seed: u8, name: &str) -> Made<Store> {
    let store = Store::in_memory(clock(), move || Ok(SigningKey::from_seed([seed; 32])))?;
    let own = OwnProfile::new(&store);
    own.apply_defaults("Device", None)?;
    own.rename(name)?;
    Ok(store)
}

fn own_id(store: &Store) -> Made<String> {
    Ok(OwnProfile::new(store).get()?.ok_or("a Profile")?.id)
}

fn remember(store: &Store, peer: &Store) -> TestResult {
    store.remember_device(&PairedDevice {
        id: peer.device_id()?,
        name: String::new(),
        fingerprint: String::new(),
        host: None,
        port: None,
        last_sync: store.now(),
        shared: true,
    })?;
    Ok(())
}

/// Ann with Backups set up, Ben a Member of her Household and her
/// Legacy Contact; her Accounts hold a Login, a Note with a photo and a
/// daily Routine.
struct Family {
    ann: Store,
    ben: Store,
    contact: LegacyContact,
    accounts: String,
    login: String,
    photo: String,
    dir: tempfile::TempDir,
}

fn family() -> Made<Family> {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let house = Places::new(&ann).add_area("Household")?;
    let area = ann.share(&house.id)?;
    let invite = Invite {
        area,
        role: AreaRole::Member,
    };
    let request = sync_request_as(
        &ben,
        &ann.version_vector()?,
        "Phone",
        &ann.device_id()?,
        "",
        Joining::Invited,
    )?;
    let (answer, _) =
        answer_sync_inviting(&ann, &request, "Desk", Some(&invite))?.ok_or("an answer")?;
    apply_answer_as(&ben, &answer, true, None)?;
    remember(&ann, &ben)?;
    remember(&ben, &ann)?;
    set_up(&ann, "correct horse battery", CHEAP, &mut system_random)?;
    let accounts = Places::new(&ann).add_area("Accounts")?.id;
    let notes = Notes::new(&ann);
    let login = notes
        .capture(
            &format!("Mail\nuser: emil\npass: {PASSWORD}\nhttps://mail.example"),
            Some(&accounts),
            None,
        )?
        .id;
    let logins = Logins::new(&ann);
    logins.make(&login)?;
    logins.set_one_time_code(&login, Some(CODE))?;
    let photo = notes
        .capture_with("Route", Some(&accounts), None, &[bytes(1, 300)], &[])?
        .id;
    let pills = notes.capture("Pills", Some(&accounts), None)?;
    let rule = Recurrence::parse("FREQ=DAILY").map_err(|e| e.to_string())?;
    let noon = ClockTime::new(12, 0).ok_or("a time")?;
    let schedule = Schedule::new(Day::new(2026, 1, 1), &[noon], Some(rule)).ok_or("a schedule")?;
    Routines::new(&ann).spawn(&pills.id, &schedule)?;
    let contact = ann.name_legacy_contact(&ben.device_id()?, &mut system_random)?;
    let dir = tempfile::tempdir()?;
    for sub in ["ann", "ben", "app"] {
        std::fs::create_dir_all(dir.path().join(sub))?;
    }
    Ok(Family {
        ann,
        ben,
        contact,
        accounts,
        login,
        photo,
        dir,
    })
}

fn bytes(seed: usize, length: usize) -> Vec<u8> {
    (0..length).map(|i| ((seed + i) % 251) as u8).collect()
}

impl Family {
    fn path(&self, name: &str) -> PathBuf {
        self.dir.path().join(name)
    }

    fn spaces(&self) -> Made<PathBuf> {
        Ok(spaces_in(&self.path("app"))?)
    }

    /// Ann's Backup and its Legacy copy, handed to Ben's Device: the copy
    /// he holds.
    fn hand_over(&self) -> Made<HeldLegacy> {
        let backup = self.path("ann/one.obfbackup");
        write_backup(&self.ann, &backup, &mut system_random)?;
        make_copy(&self.ann, &backup, &self.path("ann"), &mut system_random)?;
        let ben = self.ben.device_id()?;
        let offer = offer_for(&self.ann, &ben, &self.path("ann"))?.ok_or("a copy for Ben")?;
        let held = take_copy(&self.ben, &offer.notice, &offer.path, &self.path("ben"))?
            .ok_or("Ben takes the copy")?;
        let hash = offer.notice["hash"].as_str().ok_or("a hash")?;
        offer_sent(&self.ann, &ben, hash)?;
        Ok(held)
    }

    /// The space of `held` opened with Ben's Sheet.
    fn open(&self, held: &HeldLegacy) -> Made<LegacySpace> {
        Ok(open(
            &self.ben,
            held,
            &self.contact.sheet_code(),
            &self.spaces()?,
            clock(),
            || Ok(SigningKey::from_seed([9; 32])),
        )?)
    }

    /// The space of Ann's copy, opened with Ben's Sheet, and its store.
    fn opened(&self) -> Made<(LegacySpace, Store)> {
        let space = self.open(&self.hand_over()?)?;
        let store = open_store(&space, clock())?;
        Ok((space, store))
    }
}

#[test]
fn the_sheet_opens_the_copy_into_a_space_of_its_own_apart_from_ones_own_areas() -> TestResult {
    let f = family()?;
    let held = f.hand_over()?;
    let space = f.open(&held)?;
    assert_eq!(space.owner, own_id(&f.ann)?);
    assert_eq!(space.name, "Ann");
    let ids: Vec<String> = spaces(&f.ben, &f.spaces()?)?
        .into_iter()
        .map(|s| s.id)
        .collect();
    assert_eq!(ids, vec![space.id.clone()]);
    let store = open_store(&space, clock())?;
    assert!(store.is_legacy_space()?);
    assert!(!f.ben.is_legacy_space()?);
    assert!(!f.ann.is_legacy_space()?);

    // The owner's Profile and Areas, on a key of its own.
    assert_eq!(own_id(&store)?, own_id(&f.ann)?);
    let device = store.device_id()?;
    assert_ne!(device, f.ann.device_id()?);
    assert_ne!(device, f.ben.device_id()?);
    let mut names: Vec<String> = Places::new(&store)
        .areas()?
        .into_iter()
        .map(|a| a.name)
        .collect();
    names.sort();
    assert_eq!(names, vec!["Accounts", "Household"]);
    let login = Notes::new(&store).by_id(&f.login)?.ok_or("the Login")?;
    assert_eq!(login.place.as_deref(), Some(f.accounts.as_str()));
    let own: Vec<String> = Places::new(&f.ben)
        .areas()?
        .into_iter()
        .map(|a| a.name)
        .collect();
    assert!(!own.contains(&"Accounts".to_string()));

    // Full rights, and none of the paired Devices or the backup key.
    assert!(store.may_change(&f.login)?);
    assert!(!f.ann.paired_devices()?.is_empty());
    assert!(store.paired_devices()?.is_empty());
    assert!(!store.backups_set_up()?);

    // Written in the space, it stays there, and the same copy opened
    // again is the same space.
    let kept = Notes::new(&store)
        .capture("Ring the bank", Some(&f.accounts), None)?
        .id;
    drop(store);
    let again = f.open(&held)?;
    assert_eq!(again.id, space.id);
    assert_eq!(spaces(&f.ben, &f.spaces()?)?.len(), 1);
    let reopened = open_store(&again, clock())?;
    let note = Notes::new(&reopened).by_id(&kept)?.ok_or("the Note")?;
    assert_eq!(note.text, "Ring the bank");
    assert!(Notes::new(&f.ben).by_id(&kept)?.is_none());
    Ok(())
}

#[test]
fn a_wrong_sheet_opens_nothing_and_leaves_nothing_behind() -> TestResult {
    let f = family()?;
    let held = f.hand_over()?;
    let spaces_dir = f.spaces()?;
    for code in [recovery::encode_code(&[7; 32]), "not a Sheet".to_string()] {
        let opened = open(&f.ben, &held, &code, &spaces_dir, clock(), || {
            Ok(SigningKey::from_seed([9; 32]))
        });
        assert!(
            matches!(opened, Err(Error::Backup(Problem::WrongSecret))),
            "{opened:?}"
        );
    }
    assert_eq!(std::fs::read_dir(&spaces_dir)?.count(), 0);
    assert!(spaces(&f.ben, &spaces_dir)?.is_empty());
    Ok(())
}

#[test]
fn an_area_taken_over_comes_as_a_new_area_with_logins_and_photos_routines_left_behind() -> TestResult
{
    let f = family()?;
    let (_, store) = f.opened()?;
    let before = Places::new(&f.ben).areas()?.len();
    let added = take_over_area(&f.ben, &store, &f.accounts, &utc, "taken over", "No Area")?;
    let [area] = added.areas.as_slice() else {
        return Err("one Area".into());
    };
    let places = Places::new(&f.ben);
    assert_eq!(places.areas()?.len(), before + 1);
    assert_eq!(
        places.area_by_id(area)?.map(|a| a.name).as_deref(),
        Some("Accounts")
    );
    assert_eq!(added.notes, 3);
    let taken: HashMap<String, String> = Notes::new(&f.ben)
        .all()?
        .into_iter()
        .filter(|n| n.place.as_deref() == Some(area.as_str()))
        .map(|n| (n.text, n.id))
        .collect();
    assert!(taken.contains_key("Route") && taken.contains_key("Pills"));

    let logins = Logins::new(&f.ben);
    let mut mail = Vec::new();
    for id in taken.values() {
        if let Some(login) = logins.by_note(id)? {
            mail.push(login);
        }
    }
    let [mail] = mail.as_slice() else {
        return Err("one Login".into());
    };
    assert_eq!(mail.password.as_deref(), Some(PASSWORD));
    assert_eq!(mail.one_time_code.as_deref(), Some(CODE));

    let route = Notes::new(&f.ben)
        .by_id(taken.get("Route").ok_or("the Route")?)?
        .ok_or("the Note")?;
    let hash = route.photos.first().ok_or("a photo")?;
    let original = Notes::new(&f.ann).by_id(&f.photo)?.ok_or("Ann's Note")?;
    let theirs = original.photos.first().ok_or("Ann's photo")?;
    assert!(f.ben.blob("photo", hash).is_some());
    assert_eq!(f.ben.blob("photo", hash), f.ann.blob("photo", theirs));

    // The owner's days do not ring on the contact's Device.
    assert!(Routines::new(&f.ben).all()?.is_empty());
    assert_eq!(Routines::new(&store).all()?.len(), 1);
    // The space stays as it was, and nothing is taken into one.
    let login = Notes::new(&store).by_id(&f.login)?.ok_or("the Login")?;
    assert_eq!(login.place.as_deref(), Some(f.accounts.as_str()));
    assert!(take_over_area(&store, &f.ben, &f.accounts, &utc, "", "").is_err());
    Ok(())
}

#[test]
fn an_account_taken_over_from_a_space_comes_with_its_owners_import_columns_and_removed_transactions()
-> TestResult {
    use crate::account_notes::AccountNotes;
    use crate::account_statements::{AccountStatements, ImportColumns};
    let f = family()?;
    let visa = Notes::new(&f.ann)
        .capture("Visa", Some(&f.accounts), None)?
        .id;
    let money = AccountNotes::new(&f.ann);
    money.make(&visa, "EUR")?;
    let gone = money.add(&visa, Day::new(2026, 1, 3), -100, None, None, None)?;
    money.trash_transaction(&gone.id)?;
    let columns = ImportColumns::of("Buchungstag", "Betrag", None, None, &[], None, None);
    let columns = columns.ok_or("columns")?;
    AccountStatements::new(&f.ann).set_import_columns(&visa, Some(&columns))?;
    let (_, store) = f.opened()?;
    // In the space the owner's columns are read as the own Devices' ones.
    assert_eq!(
        AccountStatements::new(&store).import_columns(&visa)?,
        Some(columns.clone())
    );
    let added = take_over_area(&f.ben, &store, &f.accounts, &utc, "taken over", "No Area")?;
    let [area] = added.areas.as_slice() else {
        return Err("one Area".into());
    };
    let copy = Notes::new(&f.ben)
        .all()?
        .into_iter()
        .find(|n| n.place.as_deref() == Some(area.as_str()) && n.text == "Visa")
        .ok_or("the Visa taken over")?
        .id;
    assert_eq!(
        AccountStatements::new(&f.ben).import_columns(&copy)?,
        Some(columns)
    );
    let taken = AccountNotes::new(&f.ben);
    assert!(taken.transactions(&copy)?.is_empty());
    let removed: Vec<i64> = taken
        .removed_transactions(&copy)?
        .iter()
        .map(|t| t.amount)
        .collect();
    assert_eq!(removed, [-100]);
    Ok(())
}

#[test]
fn nothing_of_a_space_rings() -> TestResult {
    let f = family()?;
    let (_, store) = f.opened()?;
    // Ann's phone rings her Routine; the space holds it and rings none.
    assert!(!Alarms::new(&f.ann).plan(&utc)?.is_empty());
    assert_eq!(Routines::new(&store).all()?.len(), 1);
    let alarms = Alarms::new(&store);
    assert!(alarms.plan(&utc)?.is_empty());
    assert!(alarms.heads_ups(&utc)?.is_empty());
    assert!(alarms.nudge(&utc)?.is_none());
    assert!(alarms.changes_nudge(&utc)?.is_none());
    Ok(())
}

/// Whether `r` is a sync refused as `failed`.
fn failed<T>(r: &Result<T>) -> bool {
    matches!(r, Err(Error::Sync(SyncFailure::Failed)))
}

#[test]
fn a_space_syncs_pairs_and_sends_with_nobody() -> TestResult {
    let f = family()?;
    let (_, store) = f.opened()?;
    // Ben's own store asks and answers; the space does neither.
    assert!(sync_request(&f.ben, &HashMap::new(), "Ben", "", "").is_ok());
    let refused: Result<Value> = sync_request(&store, &HashMap::new(), "Space", "", "");
    assert!(failed(&refused), "{refused:?}");
    let asking = sync_request(
        &f.ben,
        &store.version_vector()?,
        "Ben",
        &store.device_id()?,
        "",
    )?;
    let (answer, _) = answer_sync(&f.ann, &asking, "Ann")?.ok_or("Ann answers")?;
    assert!(answer_sync(&store, &asking, "Space")?.is_none());
    let applied = apply_answer(&store, &answer).map(|_| ());
    assert!(failed(&applied), "{applied:?}");
    let synced = folder_sync(&store, &mut MemoryFolder::default(), &mut random_nonce).map(|_| ());
    assert!(failed(&synced), "{synced:?}");
    assert!(remember(&store, &f.ben).is_err());

    // Nothing goes out in the owner's name.
    assert!(f.ann.profile_card(false)?.is_some());
    assert!(store.profile_card(false)?.is_none());
    assert!(store.profile_card_text()?.is_none());
    assert!(f.ann.send_note(&f.login, None, false).is_ok());
    assert!(store.send_note(&f.login, None, false).is_err());
    let bundle = f.path("space.obfsync");
    assert!(write_bundle(&store, &bundle, None, &mut random_nonce).is_err());
    assert!(!bundle.exists());
    assert!(set_up(&store, "correct horse battery", CHEAP, &mut system_random).is_err());
    Ok(())
}

#[test]
fn closing_a_space_deletes_it_and_the_copy_opens_again() -> TestResult {
    let f = family()?;
    let (space, store) = f.opened()?;
    drop(store);
    close(&f.ben, &space)?;
    let spaces_dir = f.spaces()?;
    assert!(!spaces_dir.join(&space.id).exists());
    assert!(spaces(&f.ben, &spaces_dir)?.is_empty());
    let held = held_all(&f.ben, &f.path("ben"))?
        .into_iter()
        .next()
        .ok_or("the copy held")?;
    let again = f.open(&held)?;
    let ids: Vec<String> = spaces(&f.ben, &spaces_dir)?
        .into_iter()
        .map(|s| s.id)
        .collect();
    assert_eq!(ids, vec![again.id]);
    Ok(())
}
