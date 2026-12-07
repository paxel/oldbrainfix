// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use super::*;
use crate::lan::{answer_sync, apply_answer, sync_request};
use crate::signing::SigningKey;
use crate::{Checklists, Notes, NotesGo, PairedDevice};
use chrono::Duration;

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;
type Made<T> = std::result::Result<T, Box<dyn std::error::Error>>;

/// One clock for every Device of a test, a second further at each
/// reading, so what was written later wins everywhere.
static TICKS: std::sync::atomic::AtomicI64 = std::sync::atomic::AtomicI64::new(0);

fn bare(seed: u8) -> Made<Store> {
    let start = crate::store::tests::ticking()();
    let clock: crate::Clock = Box::new(move || {
        let n = TICKS.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
        start + Duration::seconds(n)
    });
    Ok(Store::in_memory(clock, move || {
        Ok(SigningKey::from_seed([seed; 32]))
    })?)
}

fn device(seed: u8, name: &str) -> Made<Store> {
    let store = bare(seed)?;
    OwnProfile::new(&store).apply_defaults(name, None)?;
    Ok(store)
}

/// A Device of the person on `of` that joined it: paired as its own
/// both ways round and synced, so it holds her Profile.
fn own_device(seed: u8, of: &Store) -> Made<Store> {
    let desk = bare(seed)?;
    for (store, peer) in [(&desk, of), (of, &desk)] {
        store.remember_device(&PairedDevice {
            id: peer.device_id()?,
            name: String::new(),
            fingerprint: String::new(),
            host: None,
            port: None,
            last_sync: store.now(),
            shared: false,
        })?;
    }
    exchange(&desk, of)?;
    Ok(desk)
}

/// One LAN session, `joiner` asking `host`.
fn exchange(joiner: &Store, host: &Store) -> TestResult {
    let request = sync_request(
        joiner,
        &host.version_vector()?,
        "Phone",
        &host.device_id()?,
        "",
    )?;
    let (answer, _) = answer_sync(host, &request, "Desk")?.ok_or("an answer")?;
    apply_answer(joiner, &answer)?;
    Ok(())
}

fn english() -> HelpTexts<'static> {
    HelpTexts {
        area_name: "Old Brain Fix".into(),
        whats_new_title: Box::new(|v| format!("What's new in {v}")),
        whats_new_guide: "In the guide".into(),
    }
}

fn bundle() -> WhatsNew {
    let mut all = WhatsNew::new();
    for (v, en) in [
        ("0.5.0", "Added\n• More."),
        ("0.4.0", "Added\n• Help Notes."),
        ("0.4.1", "Fixed\n• A thing."),
    ] {
        all.insert(v.into(), [("en".to_string(), en.to_string())].into());
    }
    all
}

fn make(store: &Store, version: &str, fresh: bool) -> Result<Vec<String>> {
    HelpNotes::new(store).make_due(version, fresh, "en", &english(), &bundle())
}

fn person(store: &Store) -> Made<String> {
    Ok(OwnProfile::new(store).get()?.ok_or("a Profile")?.id)
}

#[test]
fn a_fresh_install_makes_nothing_and_records_the_version() -> TestResult {
    let ann = device(1, "Ann")?;
    let p = person(&ann)?;
    let written = ann.all_entries()?.len();
    assert!(make(&ann, "0.4.0", true)?.is_empty());
    assert_eq!(ann.all_entries()?.len(), written);
    assert_eq!(
        ann.local_setting(VERSION_SETTING)?.as_deref(),
        Some("0.4.0")
    );
    // No Area without a Note to go into it.
    assert!(Places::new(&ann).area_by_id(&area_id(&p))?.is_none());
    assert!(make(&ann, "0.4.0", true)?.is_empty());
    assert_eq!(ann.all_entries()?.len(), written);
    Ok(())
}

/// Spotlights explain the screens instead (obf-1043, ADR 0055): neither
/// a fresh start, an update nor a Device that recorded no version makes
/// a Quick start or What the icons mean.
#[test]
fn no_start_makes_a_quick_start_or_what_the_icons_mean() -> TestResult {
    let ann = device(1, "Ann")?;
    let p = person(&ann)?;
    let mut made = make(&ann, "0.4.0", true)?;
    made.extend(make(&ann, "0.4.1", false)?);
    ann.remove_local_setting(VERSION_SETTING)?;
    made.extend(make(&ann, "0.5.0", false)?);
    assert_eq!(
        made,
        [
            whats_new_id(&p, "0.4.1"),
            whats_new_id(&p, "0.4.0"),
            whats_new_id(&p, "0.5.0"),
        ]
    );
    for id in [quick_start_id(&p), icons_id(&p)] {
        assert!(ann.logged_history(&id)?.is_empty(), "{id}");
    }
    assert!(Checklists::new(&ann).agenda_rows()?.is_empty());
    Ok(())
}

#[test]
fn a_quick_start_made_before_stays_as_it_is() -> TestResult {
    let ann = device(1, "Ann")?;
    let p = person(&ann)?;
    // As 0.6.1 made it, in short.
    let id = quick_start_id(&p);
    ann.append(&id, note_keys::TYPE, Some(note_keys::TYPE_NOTE), None)?;
    ann.append(&id, note_keys::TEXT, Some("Quick start"), None)?;
    ann.append(&id, note_keys::PLACE, Some(&area_id(&p)), None)?;
    let before = ann.logged_history(&id)?.len();
    assert_eq!(make(&ann, "0.4.0", false)?, [whats_new_id(&p, "0.4.0")]);
    assert_eq!(ann.logged_history(&id)?.len(), before);
    Ok(())
}

#[test]
fn nothing_is_made_before_the_own_profile_exists() -> TestResult {
    let store = bare(1)?;
    assert!(make(&store, "0.4.0", false)?.is_empty());
    assert!(store.all_entries()?.is_empty());
    assert_eq!(store.local_setting(VERSION_SETTING)?, None);
    Ok(())
}

#[test]
fn an_update_makes_each_whats_new_passed_oldest_first() -> TestResult {
    let ann = device(1, "Ann")?;
    let p = person(&ann)?;
    assert_eq!(
        make(&ann, "0.4.1", false)?,
        [whats_new_id(&p, "0.4.0"), whats_new_id(&p, "0.4.1")]
    );
    let note = Notes::new(&ann)
        .by_id(&whats_new_id(&p, "0.4.0"))?
        .ok_or("a Note")?;
    assert_eq!(note.text, "What's new in 0.4.0\n\nAdded\n• Help Notes.");
    assert_eq!(note.text_format, text_format::PLAIN);
    assert_eq!(note.nudge, None);
    let area = Places::new(&ann)
        .area_by_id(&area_id(&p))?
        .ok_or("the Area")?;
    assert_eq!(area.name, "Old Brain Fix");
    assert_eq!(area.colour.as_deref(), Some(AREA_COLOUR));
    assert_eq!(area.icon.as_deref(), Some(AREA_ICON));
    assert!(Notes::new(&ann).unsorted()?.is_empty());
    assert_eq!(make(&ann, "0.5.0", false)?, [whats_new_id(&p, "0.5.0")]);
    Ok(())
}

#[test]
fn a_second_device_makes_nothing_and_a_deleted_note_never_returns() -> TestResult {
    let ann = device(1, "Ann")?;
    let p = person(&ann)?;
    make(&ann, "0.4.1", false)?;
    Notes::new(&ann).trash(&whats_new_id(&p, "0.4.0"))?;
    // Purged, as 30 days in the trash do.
    ann.append(&whats_new_id(&p, "0.4.1"), note_keys::TYPE, None, None)?;
    let desk = own_device(2, &ann)?;
    assert_eq!(person(&desk)?, p);
    assert!(make(&desk, "0.4.1", true)?.is_empty());
    assert_eq!(make(&desk, "0.5.0", false)?, [whats_new_id(&p, "0.5.0")]);
    desk.remove_local_setting(VERSION_SETTING)?;
    assert!(make(&desk, "0.5.0", false)?.is_empty());
    Ok(())
}

#[test]
fn a_note_another_person_wrote_under_the_id_counts_for_nothing() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(3, "Ben")?;
    let p = person(&ann)?;
    ben.append(
        &whats_new_id(&p, "0.4.0"),
        note_keys::TYPE,
        Some(note_keys::TYPE_NOTE),
        None,
    )?;
    let wire: Vec<_> = ben
        .entries_since(&HashMap::new())?
        .iter()
        .map(|e| e.wire())
        .collect();
    let mut report = crate::ImportReport::default();
    ann.apply_entries(&wire, &[ben.own_key_record()?], None, &mut report)?;
    assert!(make(&ann, "0.4.0", false)?.contains(&whats_new_id(&p, "0.4.0")));
    Ok(())
}

#[test]
fn a_deleted_area_is_made_again_with_its_look() -> TestResult {
    let ann = device(1, "Ann")?;
    let p = person(&ann)?;
    make(&ann, "0.4.0", false)?;
    let places = Places::new(&ann);
    places.set_colour(&area_id(&p), Some("FF0000"))?;
    places.delete_area(&area_id(&p), NotesGo::Trash)?;
    assert_eq!(make(&ann, "0.4.1", false)?, [whats_new_id(&p, "0.4.1")]);
    let area = places.area_by_id(&area_id(&p))?.ok_or("the Area")?;
    assert_eq!(area.colour.as_deref(), Some("FF0000"));
    assert!(Notes::new(&ann).unsorted()?.is_empty());
    Ok(())
}

/// The help Area takes a free name beside an Area of the user called so,
/// whatever its case (obf-1220).
#[test]
fn the_area_takes_a_free_name_beside_one_of_the_user_so_called() -> TestResult {
    let ann = device(1, "Ann")?;
    let p = person(&ann)?;
    Places::new(&ann).add_area("old brain fix")?;
    make(&ann, "0.4.0", false)?;
    let area = Places::new(&ann)
        .area_by_id(&area_id(&p))?
        .ok_or("the Area")?;
    assert_eq!(area.name, "Old Brain Fix (2)");
    Ok(())
}

/// A build without its own What's new records the newest bundled version
/// before it, so a later build of the same version still makes it, and a
/// fresh install makes none of the older ones on its next start
/// (obf-1213).
#[test]
fn a_build_without_its_whats_new_makes_it_once_a_build_brings_it() -> TestResult {
    let mut early = bundle();
    early.remove("0.5.0");
    let ann = device(1, "Ann")?;
    let p = person(&ann)?;
    make(&ann, "0.4.0", true)?;
    let notes = HelpNotes::new(&ann);
    assert_eq!(
        notes.make_due("0.5.0", false, "en", &english(), &early)?,
        [whats_new_id(&p, "0.4.1")]
    );
    assert_eq!(
        ann.local_setting(VERSION_SETTING)?.as_deref(),
        Some("0.4.1")
    );
    assert_eq!(make(&ann, "0.5.0", false)?, [whats_new_id(&p, "0.5.0")]);
    assert_eq!(
        ann.local_setting(VERSION_SETTING)?.as_deref(),
        Some("0.5.0")
    );

    let bob = device(2, "Bob")?;
    let notes = HelpNotes::new(&bob);
    assert!(
        notes
            .make_due("0.5.0", true, "en", &english(), &early)?
            .is_empty()
    );
    assert!(
        notes
            .make_due("0.5.0", false, "en", &english(), &early)?
            .is_empty()
    );
    assert_eq!(
        make(&bob, "0.5.0", false)?,
        [whats_new_id(&person(&bob)?, "0.5.0")]
    );
    Ok(())
}

/// Ann's phone and computer, each with a Profile of its own and the
/// help Notes of `phone` and `desk` made apart before, each under its own
/// id, paired as her own: both with the defaults, the lower id stays and
/// the other becomes its alias (ADR 0017, obf-1222).
struct Paired {
    phone: Store,
    desk: Store,
    kept: String,
    alias: String,
    desk_id: String,
}

fn paired(phone: Option<&str>, desk: Option<&str>) -> Made<Paired> {
    let ann = device(1, "Ann")?;
    let computer = device(2, "Desk")?;
    let desk_id = person(&computer)?;
    if let Some(v) = phone {
        make(&ann, v, false)?;
    }
    if let Some(v) = desk {
        make(&computer, v, false)?;
    }
    pair(&ann, &computer)?;
    let kept = person(&ann)?;
    let aliases = OwnProfile::new(&ann).aliases()?;
    let [alias] = aliases.as_slice() else {
        return Err("one alias".into());
    };
    Ok(Paired {
        alias: alias.clone(),
        phone: ann,
        desk: computer,
        kept,
        desk_id,
    })
}

/// `ann` and `computer` paired as one person's own and synced twice.
fn pair(ann: &Store, computer: &Store) -> TestResult {
    for (store, peer) in [(computer, ann), (ann, computer)] {
        store.remember_device(&PairedDevice {
            id: peer.device_id()?,
            name: String::new(),
            fingerprint: String::new(),
            host: None,
            port: None,
            last_sync: store.now(),
            shared: false,
        })?;
    }
    exchange(ann, computer)?;
    exchange(ann, computer)
}

fn join(store: &Store) -> Result<bool> {
    HelpNotes::new(store).join_aliases(&HashSet::new())
}

/// The ids of the What's new in `store`'s help Area that are not in the
/// trash.
fn whats_new(store: &Store) -> Made<Vec<String>> {
    let mut ids: Vec<String> = Notes::new(store)
        .inside(&area_id(&person(store)?))?
        .into_iter()
        .map(|n| n.id)
        .filter(|id| id.contains("-whats-new-"))
        .collect();
    ids.sort();
    Ok(ids)
}

fn area_ids(store: &Store) -> Made<Vec<String>> {
    Ok(Places::new(store)
        .areas()?
        .into_iter()
        .map(|a| a.id)
        .collect())
}

#[test]
fn without_an_alias_nothing_is_written() -> TestResult {
    let ann = device(1, "Ann")?;
    make(&ann, "0.4.1", false)?;
    let written = ann.all_entries()?.len();
    assert!(!join(&ann)?);
    assert_eq!(ann.all_entries()?.len(), written);
    Ok(())
}

/// The alias's help Area goes into the kept Profile's, whatever it is
/// called, with its Topics, and a What's new twice keeps the kept
/// Profile's; the next start writes nothing.
#[test]
fn the_aliass_help_area_goes_into_the_kept_profiles() -> TestResult {
    let Paired {
        phone: ann,
        desk,
        kept,
        alias,
        desk_id,
        ..
    } = paired(Some("0.4.1"), Some("0.5.0"))?;
    let (from, into) = (area_id(&alias), area_id(&kept));
    let places = Places::new(&ann);
    assert_eq!(places.areas()?.len(), 2);
    places.rename(&from, "Help")?;
    let tips = places.add_topic(&from, "Tips")?;
    let mine = Notes::new(&ann).capture("Ask about backups", Some(&tips.id), None)?;

    assert!(join(&ann)?);
    assert_eq!(area_ids(&ann)?, std::slice::from_ref(&into));
    let area = places.area_by_id(&into)?.ok_or("the Area")?;
    assert_eq!(area.name, "Old Brain Fix");
    let topic = places.topic_by_id(&tips.id)?.ok_or("the Topic")?;
    assert_eq!(topic.area_id, into);
    let note = Notes::new(&ann).by_id(&mine.id)?.ok_or("the Note")?;
    assert_eq!(note.place.as_deref(), Some(tips.id.as_str()));
    let mut expected = vec![
        whats_new_id(&kept, "0.4.0"),
        whats_new_id(&kept, "0.4.1"),
        whats_new_id(&desk_id, "0.5.0"),
    ];
    expected.sort();
    assert_eq!(whats_new(&ann)?, expected);
    for v in ["0.4.0", "0.4.1"] {
        let twin = Notes::new(&ann)
            .by_id(&whats_new_id(&alias, v))?
            .ok_or("the copy")?;
        assert!(twin.trashed.is_some(), "{v}");
        assert_eq!(twin.place.as_deref(), Some(into.as_str()), "{v}");
    }

    let written = ann.all_entries()?.len();
    assert!(!join(&ann)?);
    assert_eq!(ann.all_entries()?.len(), written);
    assert_eq!(OwnProfile::new(&desk).aliases()?, [alias]);
    Ok(())
}

#[test]
fn two_devices_that_join_them_apart_end_the_same() -> TestResult {
    let p = paired(Some("0.4.1"), Some("0.5.0"))?;
    assert!(join(&p.phone)?);
    assert!(join(&p.desk)?);
    exchange(&p.phone, &p.desk)?;
    let shown = whats_new(&p.phone)?;
    assert_eq!(shown.len(), 3);
    for store in [&p.phone, &p.desk] {
        assert_eq!(area_ids(store)?, [area_id(&p.kept)]);
        assert_eq!(whats_new(store)?, shown);
        let written = store.all_entries()?.len();
        assert!(!join(store)?);
        assert_eq!(store.all_entries()?.len(), written);
    }
    Ok(())
}

#[test]
fn a_note_arriving_in_the_gone_alias_area_is_filed_into_the_kept_one() -> TestResult {
    let p = paired(Some("0.4.1"), Some("0.5.0"))?;
    assert!(join(&p.phone)?);
    // The computer files a Note into the Area it still holds.
    let late = Notes::new(&p.desk).capture("Read the guide", Some(&area_id(&p.alias)), None)?;
    exchange(&p.phone, &p.desk)?;
    assert!(
        Places::new(&p.phone)
            .area_by_id(&area_id(&p.alias))?
            .is_none()
    );
    assert!(join(&p.phone)?);
    let note = Notes::new(&p.phone).by_id(&late.id)?.ok_or("the Note")?;
    assert_eq!(note.place, Some(area_id(&p.kept)));
    Ok(())
}

#[test]
fn the_kept_area_gone_is_made_again_never_made_with_the_aliass_look() -> TestResult {
    let p = paired(Some("0.4.1"), Some("0.5.0"))?;
    Places::new(&p.phone).delete_area(&area_id(&p.kept), NotesGo::Trash)?;
    assert!(join(&p.phone)?);
    assert_eq!(area_ids(&p.phone)?, [area_id(&p.kept)]);

    // Never made: only the Device that gives its id up made one.
    let ann = device(1, "Ann")?;
    let computer = device(2, "Desk")?;
    let mut ids = [person(&ann)?, person(&computer)?];
    ids.sort();
    let later = if person(&ann)? == ids[1] {
        &ann
    } else {
        &computer
    };
    make(later, "0.4.1", false)?;
    Places::new(later).set_colour(&area_id(&ids[1]), Some("FF0000"))?;
    pair(&ann, &computer)?;
    assert_eq!(person(&ann)?, ids[0]);
    assert_eq!(OwnProfile::new(&ann).aliases()?, [ids[1].clone()]);
    assert!(join(&ann)?);
    let places = Places::new(&ann);
    let area = places.area_by_id(&area_id(&ids[0]))?.ok_or("the Area")?;
    assert_eq!(
        (
            area.name.as_str(),
            area.colour.as_deref(),
            area.icon.as_deref()
        ),
        ("Old Brain Fix", Some("FF0000"), Some(AREA_ICON))
    );
    assert_eq!(places.areas()?.len(), 1);
    let note = Notes::new(&ann)
        .by_id(&whats_new_id(&ids[1], "0.4.0"))?
        .ok_or("the Note")?;
    assert_eq!(note.place, Some(area_id(&ids[0])));
    Ok(())
}

#[test]
fn an_area_of_the_area_locks_is_left_as_it_is_with_its_whats_new() -> TestResult {
    let p = paired(Some("0.4.1"), Some("0.5.0"))?;
    for id in [&p.alias, &p.kept] {
        let locked = HashSet::from([area_id(id)]);
        let written = p.phone.all_entries()?.len();
        assert!(!HelpNotes::new(&p.phone).join_aliases(&locked)?);
        assert_eq!(p.phone.all_entries()?.len(), written);
        assert_eq!(Places::new(&p.phone).areas()?.len(), 2);
    }
    Ok(())
}

/// Ben, another person, writes `entities` into `ann` as a sync of a
/// Shared Area may bring them: each entity's fields.
fn ben_writes(ann: &Store, entities: &[(String, Vec<(&str, String)>)]) -> TestResult {
    let ben = device(3, "Ben")?;
    for (id, fields) in entities {
        for (field, value) in fields {
            ben.append(id, field, Some(value), None)?;
        }
    }
    let wire: Vec<_> = ben
        .entries_since(&HashMap::new())?
        .iter()
        .map(|e| e.wire())
        .collect();
    let mut report = crate::ImportReport::default();
    ann.apply_entries(&wire, &[ben.own_key_record()?], None, &mut report)?;
    Ok(())
}

fn foreign_area() -> Vec<(&'static str, String)> {
    vec![
        (place_keys::TYPE, place_keys::TYPE_AREA.to_string()),
        (place_keys::NAME, "Old Brain Fix".to_string()),
    ]
}

fn foreign_note(place: &str) -> Vec<(&'static str, String)> {
    vec![
        (note_keys::TYPE, note_keys::TYPE_NOTE.to_string()),
        (note_keys::CAPTURED, "2026-03-01T09:00:00.000Z".to_string()),
        (note_keys::PLACE, place.to_string()),
    ]
}

/// Ben writes under the alias's id, once with an empty Area, as a Note
/// of his filed in it keeps it apart on its own, or under the kept id;
/// the user's own help Notes lie under the other id.
#[test]
fn an_area_or_whats_new_another_person_wrote_under_an_id_counts_for_nothing() -> TestResult {
    for (under_alias, filed) in [(true, false), (true, true), (false, true)] {
        let ann = device(1, "Ann")?;
        let computer = device(2, "Desk")?;
        let mut ids = [person(&ann)?, person(&computer)?];
        ids.sort();
        let (mine, his) = if under_alias {
            (ids[0].clone(), ids[1].clone())
        } else {
            (ids[1].clone(), ids[0].clone())
        };
        let maker = if person(&ann)? == mine {
            &ann
        } else {
            &computer
        };
        make(maker, "0.4.0", false)?;
        pair(&ann, &computer)?;
        assert_eq!(person(&ann)?, ids[0]);
        let twin = whats_new_id(&his, "0.4.0");
        let mut written = vec![(area_id(&his), foreign_area())];
        if filed {
            written.push((twin.clone(), foreign_note(&area_id(&his))));
        }
        ben_writes(&ann, &written)?;
        assert_eq!(Places::new(&ann).areas()?.len(), 2, "{under_alias}");

        assert!(!join(&ann)?, "{under_alias} {filed}");
        assert_eq!(Places::new(&ann).areas()?.len(), 2, "{under_alias}");
        let mut ids = vec![whats_new_id(&mine, "0.4.0")];
        if filed {
            ids.push(twin);
        }
        for id in ids {
            let note = Notes::new(&ann).by_id(&id)?.ok_or("the Note")?;
            assert!(note.trashed.is_none(), "{id}");
        }
    }
    Ok(())
}

/// An alias's Area holding a Note another person wrote stays as it is,
/// and the Note counts for nothing.
#[test]
fn an_alias_area_holding_a_note_another_person_wrote_stays_as_it_is() -> TestResult {
    let p = paired(Some("0.4.1"), Some("0.4.1"))?;
    // A What's new nobody made, under the kept id.
    let his = whats_new_id(&p.kept, "0.5.0");
    ben_writes(&p.phone, &[(his.clone(), foreign_note(&area_id(&p.alias)))])?;
    join(&p.phone)?;
    assert_eq!(Places::new(&p.phone).areas()?.len(), 2);
    let note = Notes::new(&p.phone).by_id(&his)?.ok_or("the Note")?;
    assert_eq!(note.place, Some(area_id(&p.alias)));
    assert_eq!(make(&p.phone, "0.5.0", false)?, [his]);
    Ok(())
}

/// An alias's Area shared otherwise than the kept one stays as it is,
/// also when the kept one is gone.
#[test]
fn an_alias_area_shared_otherwise_stays_as_it_is() -> TestResult {
    let p = paired(Some("0.4.1"), Some("0.5.0"))?;
    let from = area_id(&p.alias);
    assert_eq!(p.phone.share(&from)?, from);
    let inside: Vec<String> = Notes::new(&p.phone)
        .inside(&from)?
        .into_iter()
        .map(|n| n.id)
        .collect();
    join(&p.phone)?;
    Places::new(&p.phone).delete_area(&area_id(&p.kept), NotesGo::Trash)?;
    join(&p.phone)?;
    assert_eq!(area_ids(&p.phone)?, std::slice::from_ref(&from));
    for id in inside {
        let note = Notes::new(&p.phone).by_id(&id)?.ok_or("the Note")?;
        assert_eq!(note.place.as_deref(), Some(from.as_str()), "{id}");
    }
    Ok(())
}

#[test]
fn the_bundled_whats_new_reads_by_version_and_language() {
    let read = parse_whats_new(r#"{"0.4.0": {"de": "Neu", "en": "Added", "x": 1}, "y": 2}"#);
    assert_eq!(read.len(), 1);
    assert_eq!(read["0.4.0"].len(), 2);
    assert_eq!(read["0.4.0"]["de"], "Neu");
    assert!(parse_whats_new("[]").is_empty());
    assert!(parse_whats_new("no JSON").is_empty());
}

#[test]
fn versions_compare_by_their_numbers() {
    assert_eq!(compare_versions("0.4.0", "0.3.1"), Ordering::Greater);
    assert_eq!(compare_versions("0.10.0", "0.9.9"), Ordering::Greater);
    assert_eq!(compare_versions("0.4", "0.4.0"), Ordering::Equal);
    assert_eq!(compare_versions("1.0.0", "1.0.1"), Ordering::Less);
}

/// A What's new whose 0.4.0 links to the guide (obf-1248), as the Dart
/// core's test has it.
fn linked() -> WhatsNew {
    let mut all = WhatsNew::new();
    all.insert(
        "0.4.0".into(),
        [
            ("en", "Added\n• Help Notes.\n1. Not a list."),
            ("de", "Neu\n• Hilfe-Notizen."),
            (
                "guide:en",
                "calendar-apps#see-your-calendar See your [calendar]\n\
                 routines-and-agenda#use-it Use it",
            ),
            ("guide:de", "calendar-apps#kalender-sehen Kalender sehen"),
        ]
        .map(|(k, v)| (k.to_string(), v.to_string()))
        .into(),
    );
    all.insert(
        "0.4.1".into(),
        [
            ("en", "Fixed\n• A thing."),
            (
                "guide:en",
                "calendar-apps#see-your-calendar See your calendar",
            ),
        ]
        .map(|(k, v)| (k.to_string(), v.to_string()))
        .into(),
    );
    all
}

fn german() -> HelpTexts<'static> {
    HelpTexts {
        area_name: "Old Brain Fix".into(),
        whats_new_title: Box::new(|v| format!("Neu in {v}")),
        whats_new_guide: "In der Anleitung".into(),
    }
}

#[test]
fn a_version_with_links_makes_a_formatted_whats_new_with_its_links_under_the_heading() -> TestResult
{
    let ann = device(1, "Ann")?;
    let p = person(&ann)?;
    HelpNotes::new(&ann).make_due("0.4.0", false, "en", &english(), &linked())?;
    let note = Notes::new(&ann)
        .by_id(&whats_new_id(&p, "0.4.0"))?
        .ok_or("a Note")?;
    assert_eq!(note.text_format, text_format::MARKDOWN);
    assert_eq!(
        note.text,
        "What's new in 0.4.0\n\nAdded\n• Help Notes.\n1\\. Not a list.\n\n\
         In the guide\n\
         • [See your \\[calendar\\]](oldbrainfix://guide/calendar-apps#see-your-calendar)\n\
         • [Use it](oldbrainfix://guide/routines-and-agenda#use-it)"
    );
    // Each link opens its box of the guide.
    let links: Vec<Option<crate::app_link::AppLink>> = markdown::parse(&note.text)
        .iter()
        .flat_map(|block| block.spans.iter())
        .filter(|span| span.kind == markdown::SpanKind::Link)
        .map(|span| crate::app_link::parse(&span.url))
        .collect();
    assert_eq!(
        links,
        [
            Some(AppLink::Guide(
                Some("calendar-apps".into()),
                Some("see-your-calendar".into())
            )),
            Some(AppLink::Guide(
                Some("routines-and-agenda".into()),
                Some("use-it".into())
            )),
        ]
    );
    Ok(())
}

#[test]
fn the_links_are_those_of_the_language_the_notes_are_taken_in() -> TestResult {
    let ann = device(1, "Ann")?;
    let p = person(&ann)?;
    HelpNotes::new(&ann).make_due("0.4.1", false, "de", &german(), &linked())?;
    let text = |v: &str| -> Made<String> {
        Ok(Notes::new(&ann)
            .by_id(&whats_new_id(&p, v))?
            .ok_or("a Note")?
            .text)
    };
    assert_eq!(
        text("0.4.0")?,
        "Neu in 0.4.0\n\nNeu\n• Hilfe-Notizen.\n\nIn der Anleitung\n\
         • [Kalender sehen](oldbrainfix://guide/calendar-apps#kalender-sehen)"
    );
    // 0.4.1 has no German notes: English ones, with English links.
    assert_eq!(
        text("0.4.1")?,
        "Neu in 0.4.1\n\nFixed\n• A thing.\n\nIn der Anleitung\n\
         • [See your calendar](oldbrainfix://guide/calendar-apps#see-your-calendar)"
    );
    Ok(())
}

#[test]
fn a_line_that_is_no_link_is_left_out_and_none_leaves_it_plain() {
    assert_eq!(
        whats_new_text("T", "Added", Some("no-link\n#x y\npage# y"), "H"),
        ("T\n\nAdded".to_string(), text_format::PLAIN)
    );
}
