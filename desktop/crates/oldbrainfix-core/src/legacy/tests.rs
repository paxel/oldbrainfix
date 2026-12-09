// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use super::*;
use crate::backup::{Kdf, set_up, system_random, write_backup};
use crate::lan::{
    Joining, answer_sync, answer_sync_inviting, apply_answer, apply_answer_as, sync_request,
    sync_request_as,
};
use crate::shared::{AreaRole, Invite};
use crate::signing::{ImportReport, SigningKey};
use crate::store::tests::ticking;
use crate::{OwnProfile, PairedDevice, Places};

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;
type Made<T> = std::result::Result<T, Box<dyn std::error::Error>>;

const CHEAP: Kdf = Kdf {
    memory: 64,
    iterations: 1,
    parallelism: 1,
};

/// One clock for every Device of a test, a second further at each
/// reading, so what was written later wins everywhere.
static TICKS: std::sync::atomic::AtomicI64 = std::sync::atomic::AtomicI64::new(0);

fn device(seed: u8, name: &str) -> Made<Store> {
    let start = ticking()();
    let clock: crate::Clock = Box::new(move || {
        let n = TICKS.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
        start + chrono::Duration::seconds(n)
    });
    let store = Store::in_memory(clock, move || Ok(SigningKey::from_seed([seed; 32])))?;
    let own = OwnProfile::new(&store);
    own.apply_defaults("Device", None)?;
    own.rename(name)?;
    Ok(store)
}

fn own_id(store: &Store) -> Made<String> {
    Ok(OwnProfile::new(store).get()?.ok_or("a Profile")?.id)
}

/// One LAN session, `joiner` asking `host`.
fn exchange(joiner: &Store, host: &Store, shared: bool) -> TestResult {
    let request = sync_request(
        joiner,
        &host.version_vector()?,
        "Phone",
        &host.device_id()?,
        "",
    )?;
    let (answer, _) = answer_sync(host, &request, "Desk")?.ok_or("an answer")?;
    if shared {
        apply_answer_as(joiner, &answer, true, None)?;
    } else {
        apply_answer(joiner, &answer)?;
    }
    Ok(())
}

fn remember(store: &Store, peer: &Store, shared: bool) -> TestResult {
    store.remember_device(&PairedDevice {
        id: peer.device_id()?,
        name: String::new(),
        fingerprint: String::new(),
        host: None,
        port: None,
        last_sync: store.now(),
        shared,
    })?;
    Ok(())
}

/// Ann with Backups set up and her desk one of her own Devices; Ben
/// a Member of her Household, so each keeps the other's Profile and key.
struct Family {
    ann: Store,
    desk: Store,
    ben: Store,
    dir: tempfile::TempDir,
}

fn family() -> Made<Family> {
    let ann = device(1, "Ann")?;
    let desk = device(3, "Ann at the desk")?;
    let ben = device(2, "Ben")?;
    exchange(&desk, &ann, false)?;
    remember(&ann, &desk, false)?;
    remember(&desk, &ann, false)?;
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
    remember(&ann, &ben, true)?;
    remember(&ben, &ann, true)?;
    exchange(&desk, &ann, false)?;
    set_up(&ann, "correct horse battery", CHEAP, &mut system_random)?;
    let dir = tempfile::tempdir()?;
    for sub in ["ann", "ben", "out"] {
        std::fs::create_dir_all(dir.path().join(sub))?;
    }
    Ok(Family {
        ann,
        desk,
        ben,
        dir,
    })
}

impl Family {
    fn path(&self, name: &str) -> PathBuf {
        self.dir.path().join(name)
    }

    /// Ann writes a Backup and its Legacy copy; the Backup's path.
    fn back_up(&self, name: &str) -> Made<PathBuf> {
        let backup = self.path(name);
        write_backup(&self.ann, &backup, &mut system_random)?;
        make_copy(&self.ann, &backup, &self.path("ann"), &mut system_random)?;
        Ok(backup)
    }

    /// Ann's Device meets Ben's: the copy goes over, as the sync will
    /// hand it.
    fn meet(&self) -> Made<Option<HeldLegacy>> {
        let ben = self.ben.device_id()?;
        let Some(offer) = offer_for(&self.ann, &ben, &self.path("ann"))? else {
            return Ok(None);
        };
        let held = take_copy(&self.ben, &offer.notice, &offer.path, &self.path("ben"))?;
        if held.is_some() {
            let hash = offer.notice["hash"].as_str().ok_or("a hash")?;
            offer_sent(&self.ann, &ben, hash)?;
        }
        Ok(held)
    }
}

fn problem_of<T>(result: Result<T>) -> Option<Problem> {
    match result {
        Err(Error::Backup(p)) => Some(p),
        _ => None,
    }
}

#[test]
fn a_contact_goes_to_ones_own_devices_and_never_to_another_person() -> TestResult {
    let f = family()?;
    let ben = f.ben.device_id()?;
    let contact = f.ann.name_legacy_contact(&ben, &mut system_random)?;
    assert_eq!(contact.device, ben);
    assert_eq!(contact.profile, Some(own_id(&f.ben)?));
    assert_eq!(f.ann.legacy_contacts()?, vec![contact.clone()]);
    // Naming the same Device again is the same contact.
    assert_eq!(
        f.ann.name_legacy_contact(&ben, &mut system_random)?,
        contact
    );
    assert_eq!(f.ann.legacy_candidates()?, Vec::<String>::new());
    exchange(&f.desk, &f.ann, false)?;
    assert_eq!(f.desk.legacy_contacts()?, vec![contact.clone()]);
    assert_eq!(
        f.desk.legacy_contacts()?[0].sheet_code(),
        contact.sheet_code()
    );
    exchange(&f.ben, &f.ann, true)?;
    exchange(&f.ann, &f.ben, true)?;
    let carried = f
        .ben
        .all_entries()?
        .iter()
        .filter(|e| e.entity.starts_with(fields::PREFIX))
        .count();
    assert_eq!(carried, 0);
    Ok(())
}

#[test]
fn a_contact_another_persons_device_wrote_counts_for_nothing() -> TestResult {
    let f = family()?;
    let ben = f.ben.device_id()?;
    // As a modified app would: Ben names himself in Ann's log.
    let id = format!("{}{}", fields::PREFIX, "forged");
    let mut forged = Vec::new();
    let box_key = box_public_of(&box_secret_of(f.ben.signing_key()?.seed()));
    for (field, value) in [
        (fields::DEVICE, ben.clone()),
        (fields::BOX, BASE64.encode(box_key)),
        (fields::KEY, BASE64.encode([7u8; KEY_LEN])),
    ] {
        forged.push(f.ben.append(&id, field, Some(&value), None)?.wire());
    }
    let mut report = ImportReport::default();
    f.ann.apply_entries(&forged, &[], Some(&ben), &mut report)?;
    assert_eq!(
        f.ann
            .all_entries()?
            .iter()
            .filter(|e| e.entity == id)
            .count(),
        3
    );
    assert_eq!(f.ann.legacy_contacts()?, Vec::new());
    assert_eq!(f.ann.legacy_contact(&id)?, None);
    // So no copy is sealed for him.
    let backup = f.path("forged.obfbackup");
    write_backup(&f.ann, &backup, &mut system_random)?;
    assert_eq!(
        make_copy(&f.ann, &backup, &f.path("ann"), &mut system_random)?,
        None
    );
    Ok(())
}

#[test]
fn ones_own_devices_are_never_named() -> TestResult {
    let f = family()?;
    for device in [f.ann.device_id()?, f.desk.device_id()?, "unknown".into()] {
        assert!(
            f.ann
                .name_legacy_contact(&device, &mut system_random)
                .is_err()
        );
        assert_eq!(f.ann.legacy_box_of(&device)?, None);
    }
    assert_eq!(f.ann.legacy_candidates()?, vec![f.ben.device_id()?]);
    assert_eq!(f.ann.legacy_contacts()?, Vec::new());
    Ok(())
}

#[test]
fn the_contacts_device_opens_the_newest_backup_only_with_the_sheet() -> TestResult {
    let f = family()?;
    let contact = f
        .ann
        .name_legacy_contact(&f.ben.device_id()?, &mut system_random)?;
    let backup = f.back_up("one.obfbackup")?;
    let held = f.meet()?.ok_or("Ben holds the copy")?;
    assert_eq!(held.owner, own_id(&f.ann)?);
    assert_eq!(held_all(&f.ben, &f.path("ben"))?, vec![held.clone()]);
    // Handed once: the next meeting hands nothing.
    assert_eq!(f.meet()?, None);

    let out = f.path("out/opened.obfbackup");
    let opened = open(&f.ben, &held, &contact.sheet_code(), &out)?;
    assert_eq!(std::fs::read(&out)?, std::fs::read(&backup)?);
    let header = backup::read_header(&backup)?.ok_or("a header")?;
    let backup_key = f.ann.backup_key()?.ok_or("a backup key")?;
    let content =
        unseal(&backup_key, &header.sealed_key, backup::sealed_as::KEY).ok_or("the content key")?;
    assert_eq!(opened.content_key.to_vec(), content);
    assert_eq!(opened.created, header.created);
    Ok(())
}

#[test]
fn the_sheet_alone_opens_nothing() -> TestResult {
    let f = family()?;
    let contact = f
        .ann
        .name_legacy_contact(&f.ben.device_id()?, &mut system_random)?;
    f.back_up("one.obfbackup")?;
    let held = f.meet()?.ok_or("Ben holds the copy")?;
    let out = f.path("out/stolen.obfbackup");
    // The paper and the file on any other Device: Ann's own, or a stranger's.
    for seed in [[1u8; 32], [9u8; 32]] {
        let result = open_copy(&held.path, &contact.key, &box_secret_of(&seed), &out);
        assert_eq!(problem_of(result), Some(Problem::WrongSecret));
        assert!(!out.exists());
    }
    Ok(())
}

#[test]
fn the_device_alone_opens_nothing() -> TestResult {
    let f = family()?;
    f.ann
        .name_legacy_contact(&f.ben.device_id()?, &mut system_random)?;
    f.back_up("one.obfbackup")?;
    let held = f.meet()?.ok_or("Ben holds the copy")?;
    let out = f.path("out/guessed.obfbackup");
    let wrong = recovery::encode_code(&[5u8; 32]);
    let recovery_code = f.ann.recovery_code()?.ok_or("a recovery key")?;
    for code in [wrong.as_str(), recovery_code.as_str(), "not a sheet"] {
        assert_eq!(
            problem_of(open(&f.ben, &held, code, &out)),
            Some(Problem::WrongSecret)
        );
        assert!(!out.exists());
    }
    Ok(())
}

#[test]
fn a_changed_copy_does_not_open() -> TestResult {
    let f = family()?;
    let contact = f
        .ann
        .name_legacy_contact(&f.ben.device_id()?, &mut system_random)?;
    f.back_up("one.obfbackup")?;
    let held = f.meet()?.ok_or("Ben holds the copy")?;
    let bytes = std::fs::read(&held.path)?;
    let line = bytes.iter().position(|b| *b == b'\n').ok_or("a header")?;
    let out = f.path("out/changed.obfbackup");
    // A byte of a chunk, a digit of the time in the header, and the
    // last chunk cut off.
    let mut chunk = bytes.clone();
    let at = line + 100;
    chunk[at] ^= 1;
    let mut header = bytes.clone();
    let created = String::from_utf8_lossy(&bytes[..line])
        .find("\"created\":\"2")
        .ok_or("the time")?
        + 11;
    header[created] = if header[created] == b'1' { b'2' } else { b'1' };
    let cut = bytes[..bytes.len() - 20].to_vec();
    for changed in [chunk, header, cut] {
        let path = f.path("ben/changed.obflegacy");
        std::fs::write(&path, &changed)?;
        let result = open_copy(
            &path,
            &contact.key,
            &box_secret_of(f.ben.signing_key()?.seed()),
            &out,
        );
        assert_eq!(problem_of(result), Some(Problem::Damaged));
        assert!(!out.exists());
    }
    Ok(())
}

#[test]
fn a_removed_contacts_sheet_opens_nothing_newer() -> TestResult {
    let f = family()?;
    let ben = f.ben.device_id()?;
    let first = f.ann.name_legacy_contact(&ben, &mut system_random)?;
    f.back_up("one.obfbackup")?;
    let old_copy = f.meet()?.ok_or("Ben holds the copy")?;
    let kept = f.path("out/kept.obflegacy");
    std::fs::copy(&old_copy.path, &kept)?;

    assert!(f.ann.remove_legacy_contact(&first.id)?);
    assert!(!f.ann.remove_legacy_contact(&first.id)?);
    assert_eq!(f.ann.legacy_contacts()?, Vec::new());
    assert!(f.ann.legacy_copy_stale()?);
    // No one is left: the next Backup makes no copy, and the last goes.
    f.back_up("two.obfbackup")?;
    assert_eq!(f.ann.legacy_copy()?, None);
    assert!(!f.path("ann").join(COPY_NAME).exists());

    // Named again, on the same Device: a new key, a new Sheet.
    let second = f.ann.name_legacy_contact(&ben, &mut system_random)?;
    assert_ne!(second.id, first.id);
    assert_ne!(second.key, first.key);
    f.back_up("three.obfbackup")?;
    let held = f.meet()?.ok_or("Ben holds the newer copy")?;
    assert!(held.created > old_copy.created);
    let out = f.path("out/opened.obfbackup");
    assert_eq!(
        problem_of(open(&f.ben, &held, &first.sheet_code(), &out)),
        Some(Problem::WrongSecret)
    );
    open(&f.ben, &held, &second.sheet_code(), &out)?;
    // What the old Sheet opened before, it still opens: it was handed over.
    let held_before = HeldLegacy {
        path: kept,
        ..old_copy
    };
    open(
        &f.ben,
        &held_before,
        &first.sheet_code(),
        &f.path("out/old.obfbackup"),
    )?;
    Ok(())
}

#[test]
fn a_removal_deletes_the_copy_on_the_contacts_device() -> TestResult {
    let f = family()?;
    let ben = f.ben.device_id()?;
    let contact = f.ann.name_legacy_contact(&ben, &mut system_random)?;
    f.back_up("one.obfbackup")?;
    f.meet()?.ok_or("Ben holds the copy")?;
    assert_eq!(removal_for(&f.ann, &ben)?, None);
    f.ann.remove_legacy_contact(&contact.id)?;
    let notice = removal_for(&f.ann, &ben)?.ok_or("a removal")?;
    // Meant for another Device, or changed, it deletes nothing.
    let mut elsewhere = notice.clone();
    elsewhere["to"] = json!(f.desk.device_id()?);
    assert!(!take_removal(&f.ben, &elsewhere, &f.path("ben"))?);
    let mut changed = notice.clone();
    changed["at"] = json!("2030-01-01T00:00:00.000Z");
    assert!(!take_removal(&f.ben, &changed, &f.path("ben"))?);
    assert_eq!(held_all(&f.ben, &f.path("ben"))?.len(), 1);

    assert!(take_removal(&f.ben, &notice, &f.path("ben"))?);
    assert_eq!(held_all(&f.ben, &f.path("ben"))?, Vec::new());
    removal_sent(&f.ann, &ben)?;
    assert_eq!(removal_for(&f.ann, &ben)?, None);
    // Each Device notes only its own telling: the desk, which learnt of
    // the removal, tells Ben again when it meets him.
    exchange(&f.desk, &f.ann, false)?;
    assert!(removal_for(&f.desk, &ben)?.is_some());
    Ok(())
}

#[test]
fn a_removal_told_late_deletes_no_copy_made_since() -> TestResult {
    let f = family()?;
    let ben = f.ben.device_id()?;
    let desk = f.desk.device_id()?;
    // Ben's Device knows Ann's desk, which her Profile binds.
    f.ben.learn_keys(
        &[f.desk.own_key_record()?],
        None,
        &mut ImportReport::default(),
    )?;
    assert_eq!(f.ben.legacy_person_of(&desk)?, Some(own_id(&f.ann)?));
    let first = f.ann.name_legacy_contact(&ben, &mut system_random)?;
    f.back_up("one.obfbackup")?;
    f.meet()?.ok_or("Ben holds the copy")?;
    f.ann.remove_legacy_contact(&first.id)?;
    // The desk learns of the removal, not of the naming after it.
    exchange(&f.desk, &f.ann, false)?;
    let second = f.ann.name_legacy_contact(&ben, &mut system_random)?;
    f.back_up("two.obfbackup")?;
    let held = f.meet()?.ok_or("Ben holds the newer copy")?;
    let stale = removal_for(&f.desk, &ben)?.ok_or("a removal")?;
    assert!(!take_removal(&f.ben, &stale, &f.path("ben"))?);
    assert_eq!(held_all(&f.ben, &f.path("ben"))?, vec![held.clone()]);
    open(
        &f.ben,
        &held,
        &second.sheet_code(),
        &f.path("out/opened.obfbackup"),
    )?;
    // Removed again, the desk's word for it is taken.
    f.ann.remove_legacy_contact(&second.id)?;
    exchange(&f.desk, &f.ann, false)?;
    let notice = removal_for(&f.desk, &ben)?.ok_or("a removal")?;
    assert!(take_removal(&f.ben, &notice, &f.path("ben"))?);
    assert_eq!(held_all(&f.ben, &f.path("ben"))?, Vec::new());
    Ok(())
}

#[test]
fn a_copy_is_taken_only_as_its_notice_says() -> TestResult {
    let f = family()?;
    let ben = f.ben.device_id()?;
    f.ann.name_legacy_contact(&ben, &mut system_random)?;
    f.back_up("one.obfbackup")?;
    let offer = offer_for(&f.ann, &ben, &f.path("ann"))?.ok_or("an offer")?;
    let dir = f.path("ben");
    // Another file under the notice.
    let other = f.path("out/other.obflegacy");
    std::fs::write(&other, b"not the copy")?;
    assert_eq!(take_copy(&f.ben, &offer.notice, &other, &dir)?, None);
    // A notice changed, or for another Device.
    let mut changed = offer.notice.clone();
    changed["created"] = json!("2030-01-01T00:00:00.000Z");
    assert_eq!(take_copy(&f.ben, &changed, &offer.path, &dir)?, None);
    assert_eq!(take_copy(&f.desk, &offer.notice, &offer.path, &dir)?, None);
    // Signed by a Device that is not Ann's: Ben's own Device to itself.
    let mut forged = offer.notice.clone();
    forged["device"] = json!(ben);
    assert_eq!(take_copy(&f.ben, &forged, &offer.path, &dir)?, None);
    assert_eq!(held_all(&f.ben, &dir)?, Vec::new());

    let held = take_copy(&f.ben, &offer.notice, &offer.path, &dir)?.ok_or("taken")?;
    // The same again, or an older one, is not taken over it.
    assert_eq!(take_copy(&f.ben, &offer.notice, &offer.path, &dir)?, None);
    assert_eq!(held_all(&f.ben, &dir)?, vec![held]);
    Ok(())
}

#[test]
fn a_copy_of_a_later_format_needs_an_update() -> TestResult {
    let f = family()?;
    let path = f.path("out/later.obflegacy");
    std::fs::write(
        &path,
        b"{\"chunk\":65536,\"format\":2,\"type\":\"oldbrainfix-legacy\"}\n",
    )?;
    assert_eq!(problem_of(read_header(&path)), Some(Problem::NeedsUpdate));
    std::fs::write(&path, b"{\"type\":\"something else\"}\n")?;
    assert_eq!(read_header(&path)?.map(|h| h.chunk), None);
    Ok(())
}
