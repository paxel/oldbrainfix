// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use super::*;
use crate::checklists::tests::{TestResult, exchange, invite, own_exchange, send};
use crate::places::{NotesGo, keys as place_keys, starter_id};
use crate::signing::{ImportReport, SigningKey};
use crate::store::tests::ticking;
use crate::{Entry, OwnProfile};
use chrono::Duration;
use std::sync::atomic::Ordering as AtomicOrdering;

type Made<T> = std::result::Result<T, Box<dyn std::error::Error>>;

/// One clock for every Device of a test, a second further at each
/// reading, so what was written later wins everywhere.
static TICKS: std::sync::atomic::AtomicI64 = std::sync::atomic::AtomicI64::new(0);

fn device(seed: u8, name: &str) -> Made<Store> {
    let start = ticking()();
    let clock: crate::Clock = Box::new(move || {
        let n = TICKS.fetch_add(1, AtomicOrdering::SeqCst);
        start + Duration::seconds(n)
    });
    let store = Store::in_memory(clock, move || Ok(SigningKey::from_seed([seed; 32])))?;
    OwnProfile::new(&store).apply_defaults(name, None)?;
    Ok(store)
}

/// What the place Favourites of `store` shows, as ids.
type Shown = (Vec<String>, Vec<String>, Vec<String>);

fn shown(store: &Store, closed: &[&str]) -> Made<Shown> {
    let closed = closed.iter().map(|c| c.to_string()).collect();
    let favourites = store.favourites(&closed)?;
    Ok((
        favourites.areas.into_iter().map(|a| a.id).collect(),
        favourites.topics.into_iter().map(|t| t.id).collect(),
        favourites.notes.into_iter().map(|n| n.id).collect(),
    ))
}

fn ids(list: &[&String]) -> Vec<String> {
    list.iter().map(|s| s.to_string()).collect()
}

fn capture(store: &Store, text: &str, place: Option<&str>) -> Made<String> {
    Ok(Notes::new(store).capture(text, place, None)?.id)
}

fn stars(store: &Store) -> Made<Vec<Entry>> {
    Ok(store
        .all_entries()?
        .into_iter()
        .filter(|e| e.entity.starts_with(keys::PREFIX))
        .collect())
}

#[test]
fn the_star_is_set_and_taken_off_and_the_same_again_writes_nothing() -> TestResult {
    let ann = device(1, "Ann")?;
    let note = capture(&ann, "Passport number", None)?;
    assert!(!ann.is_starred(&note)?);
    ann.set_starred(&note, true)?;
    assert!(ann.is_starred(&note)?);
    assert_eq!(ann.starred_ids()?, BTreeSet::from([note.clone()]));
    let written = ann.all_entries()?.len();
    ann.set_starred(&note, true)?;
    assert_eq!(ann.all_entries()?.len(), written);
    ann.set_starred(&note, false)?;
    assert!(!ann.is_starred(&note)?);
    assert_eq!(ann.current(&keys::of(&note), keys::STARRED)?, None);
    ann.set_starred(&note, false)?;
    assert_eq!(ann.all_entries()?.len(), written + 1);
    Ok(())
}

#[test]
fn a_value_no_app_writes_is_no_star() -> TestResult {
    let ann = device(1, "Ann")?;
    let note = capture(&ann, "Passport number", None)?;
    ann.append(&keys::of(&note), keys::STARRED, Some("yes"), None)?;
    assert!(!ann.is_starred(&note)?);
    assert!(ann.starred_ids()?.is_empty());
    Ok(())
}

#[test]
fn a_star_goes_on_an_area_a_topic_or_a_note_in_the_lists_and_always_off() -> TestResult {
    let ann = device(1, "Ann")?;
    let places = Places::new(&ann);
    let notes = Notes::new(&ann);
    let home = places.add_area("Home")?.id;
    let kitchen = places.add_topic(&home, "Kitchen")?.id;
    let old = capture(&ann, "Old", None)?;
    for id in [&home, &kitchen, &old] {
        assert!(ann.may_star(id)?, "{id}");
        ann.set_starred(id, true)?;
    }
    notes.trash(&old)?;
    assert!(!ann.may_star(&old)?);
    assert!(ann.is_starred(&old)?);
    ann.set_starred(&old, false)?;
    assert!(!ann.is_starred(&old)?);
    assert!(ann.set_starred(&old, true).is_err());
    let kept = capture(&ann, "Kept", None)?;
    let merged = capture(&ann, "Merged", None)?;
    notes.merge(&merged, &kept)?;
    assert!(ann.set_starred(&merged, true).is_err());
    for id in ["note:gone", "area:gone", "section:x", "x"] {
        assert!(!ann.may_star(id)?, "{id}");
        assert!(ann.set_starred(id, true).is_err(), "{id}");
    }
    Ok(())
}

#[test]
fn the_star_travels_between_ones_own_devices() -> TestResult {
    let ann = device(1, "Ann")?;
    let desk = device(3, "Ann at the desk")?;
    own_exchange(&desk, &ann)?;
    let note = capture(&ann, "Passport number", None)?;
    ann.set_starred(&note, true)?;
    send(&ann, &desk)?;
    assert!(desk.is_starred(&note)?);
    desk.set_starred(&note, false)?;
    send(&desk, &ann)?;
    assert!(!ann.is_starred(&note)?);
    assert!(shown(&ann, &[])?.2.is_empty());
    Ok(())
}

#[test]
fn the_star_is_hidden_from_the_ai_with_what_it_stars() -> TestResult {
    let ann = device(1, "Ann")?;
    let places = Places::new(&ann);
    let health = places.add_area("Health")?.id;
    let back = places.add_topic(&health, "Back")?.id;
    let diary = capture(&ann, "Diary", None)?;
    for id in [&health, &back, &diary] {
        ann.set_starred(id, true)?;
    }
    ann.set_hidden_from_ai(&health, true)?;
    ann.set_hidden_from_ai(&diary, true)?;
    assert_eq!(
        ann.hidden_from_ai_by(&keys::of(&health))?,
        std::slice::from_ref(&health)
    );
    assert_eq!(
        ann.hidden_from_ai_by(&keys::of(&back))?,
        std::slice::from_ref(&health)
    );
    assert_eq!(
        ann.hidden_from_ai_by(&keys::of(&diary))?,
        std::slice::from_ref(&diary)
    );
    assert!(
        ann.for_ai(|| ann.entities_with_prefix(keys::PREFIX))?
            .is_empty()
    );
    Ok(())
}

#[test]
fn favourites_show_only_what_is_starred_each_group_in_its_order() -> TestResult {
    let ann = device(1, "Ann")?;
    let places = Places::new(&ann);
    let work = places.add_area("Work")?.id;
    let home = places.add_area("Home")?.id;
    let car = places.add_area("Car")?.id;
    let kitchen = places.add_topic(&home, "Kitchen")?.id;
    let attic = places.add_topic(&home, "Attic")?.id;
    let desk = places.add_topic(&work, "Desk")?.id;
    places.add_topic(&work, "Archive")?;
    let first = capture(&ann, "First", Some(&kitchen))?;
    capture(&ann, "Not starred", None)?;
    let second = capture(&ann, "Second", None)?;
    let third = capture(&ann, "Third", Some(&work))?;
    for id in [
        &car, &home, &kitchen, &attic, &desk, &first, &second, &third,
    ] {
        ann.set_starred(id, true)?;
    }
    assert_eq!(shown(&ann, &[])?.0, ids(&[&car, &home]));
    // By the name the app shows while the person set no order.
    let by_shown = ann.favourites_by(&HashSet::new(), |a| {
        if a.id == car {
            "Zebra".to_string()
        } else {
            a.name.clone()
        }
    })?;
    let by_shown: Vec<String> = by_shown.areas.into_iter().map(|a| a.id).collect();
    assert_eq!(by_shown, ids(&[&home, &car]));
    PersonSettings::new(&ann).move_area(&home, 0)?;
    assert_eq!(
        shown(&ann, &[])?,
        (
            // The person's own order: Home first, then Car and Work.
            ids(&[&home, &car]),
            // By their Areas' order, then by name.
            ids(&[&attic, &kitchen, &desk]),
            // Newest capture first.
            ids(&[&third, &second, &first]),
        )
    );
    Ok(())
}

#[test]
fn favourites_leave_out_what_is_in_the_trash_merged_or_gone() -> TestResult {
    let ann = device(1, "Ann")?;
    let places = Places::new(&ann);
    let notes = Notes::new(&ann);
    let home = places.add_area("Home")?.id;
    let kitchen = places.add_topic(&home, "Kitchen")?.id;
    let garden = places.add_area("Garden")?.id;
    let shed = places.add_topic(&garden, "Shed")?.id;
    let trashed = capture(&ann, "Trashed", None)?;
    let merged = capture(&ann, "Merged", None)?;
    let kept = capture(&ann, "Kept", Some(&kitchen))?;
    let in_shed = capture(&ann, "In the shed", Some(&shed))?;
    for id in [
        &home, &kitchen, &garden, &shed, &trashed, &merged, &kept, &in_shed,
    ] {
        ann.set_starred(id, true)?;
    }
    notes.trash(&trashed)?;
    notes.merge(&merged, &kept)?;
    places.delete_area(&garden, NotesGo::Unsorted)?;
    places.delete_topic(&kitchen, NotesGo::Area)?;
    assert_eq!(
        shown(&ann, &[])?,
        (ids(&[&home]), Vec::new(), ids(&[&in_shed, &kept]))
    );
    // Back from the trash, it shows again.
    notes.restore(&trashed)?;
    assert_eq!(shown(&ann, &[])?.2, ids(&[&in_shed, &kept, &trashed]));
    Ok(())
}

#[test]
fn a_closed_area_keeps_its_star_and_its_topics_and_notes_do_not_show() -> TestResult {
    let ann = device(1, "Ann")?;
    let places = Places::new(&ann);
    let health = places.add_area("Health")?.id;
    let back = places.add_topic(&health, "Back")?.id;
    let home = places.add_area("Home")?.id;
    let physio = capture(&ann, "Physio", Some(&back))?;
    let doctor = capture(&ann, "Doctor", Some(&health))?;
    let recipe = capture(&ann, "Recipe", Some(&home))?;
    let loose = capture(&ann, "Loose", None)?;
    for id in [&health, &back, &home, &physio, &doctor, &recipe, &loose] {
        ann.set_starred(id, true)?;
    }
    assert_eq!(
        shown(&ann, &[health.as_str()])?,
        (ids(&[&health, &home]), Vec::new(), ids(&[&loose, &recipe]))
    );
    assert_eq!(
        shown(&ann, &[])?.2,
        ids(&[&loose, &recipe, &doctor, &physio])
    );
    Ok(())
}

#[test]
fn favourites_read_only_the_stars_however_many_notes_there_are() -> TestResult {
    let ann = device(1, "Ann")?;
    let home = Places::new(&ann).add_area("Home")?.id;
    let one = capture(&ann, "One", Some(&home))?;
    let two = capture(&ann, "Two", None)?;
    for id in [&home, &one, &two] {
        ann.set_starred(id, true)?;
    }
    let reads = || -> Made<usize> {
        let count = || {
            ann.history_reads.load(AtomicOrdering::SeqCst)
                + ann.logged_reads.load(AtomicOrdering::SeqCst)
        };
        let before = count();
        ann.favourites(&HashSet::new())?;
        Ok(count() - before)
    };
    let few = reads()?;
    for i in 0..40 {
        capture(
            &ann,
            &format!("More {i}"),
            (i % 2 == 0).then_some(home.as_str()),
        )?;
    }
    assert_eq!(reads()?, few);
    Ok(())
}

#[test]
fn reading_favourites_writes_nothing() -> TestResult {
    let ann = device(1, "Ann")?;
    let note = capture(&ann, "One", None)?;
    ann.set_starred(&note, true)?;
    let count = ann.all_entries()?.len();
    ann.favourites(&HashSet::new())?;
    assert_eq!(ann.all_entries()?.len(), count);
    Ok(())
}

#[test]
fn a_starter_area_shared_under_a_new_id_keeps_its_stars() -> TestResult {
    let ann = device(1, "Ann")?;
    let places = Places::new(&ann);
    places.plant_starter_set(&["household", "kitchen", "garden"])?;
    let household = starter_id(place_keys::TYPE_AREA, "household");
    let kitchen = starter_id(place_keys::TYPE_TOPIC, "kitchen");
    ann.set_starred(&household, true)?;
    ann.set_starred(&kitchen, true)?;
    let shared = ann.share(&household)?;
    assert_ne!(shared, household);
    let topics = places.topics(&shared)?;
    let of = |slug: &str| {
        topics
            .iter()
            .find(|t| t.starter.as_deref() == Some(slug))
            .map(|t| t.id.clone())
            .ok_or("a starter Topic")
    };
    let moved = of("kitchen")?;
    let unstarred = of("garden")?;
    assert_eq!(
        shown(&ann, &[])?,
        (ids(&[&shared]), ids(&[&moved]), Vec::new())
    );
    assert!(!ann.is_starred(&unstarred)?);
    Ok(())
}

#[test]
fn in_a_shared_area_each_person_stars_for_themselves() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let desk = device(3, "Ann at the desk")?;
    own_exchange(&desk, &ann)?;
    let area = ann.share(&Places::new(&ann).add_area("Household")?.id)?;
    invite(&ann, &ben, &area)?;
    let milk = capture(&ann, "Milk", Some(&area))?;
    let eggs = capture(&ann, "Eggs", Some(&area))?;
    exchange(&ben, &ann)?;
    // Ben, a Member, may star what he did not write.
    ben.set_starred(&milk, true)?;
    ben.set_starred(&area, true)?;
    ann.set_starred(&eggs, true)?;
    send(&ann, &desk)?;
    exchange(&ben, &ann)?;
    exchange(&ann, &ben)?;
    assert_eq!(shown(&ann, &[])?, (Vec::new(), Vec::new(), ids(&[&eggs])));
    assert_eq!(
        shown(&ben, &[])?,
        (ids(&[&area]), Vec::new(), ids(&[&milk]))
    );
    let ann_device = ann.device_id()?;
    let ben_device = ben.device_id()?;
    assert!(stars(&ann)?.iter().all(|e| e.device == ann_device));
    assert!(stars(&ben)?.iter().all(|e| e.device == ben_device));
    assert_eq!(shown(&desk, &[])?.2, ids(&[&eggs]));
    Ok(())
}

#[test]
fn a_star_another_persons_device_wrote_counts_for_nothing() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let desk = device(3, "Ann at the desk")?;
    own_exchange(&desk, &ann)?;
    let area = ann.share(&Places::new(&ann).add_area("Household")?.id)?;
    invite(&ann, &ben, &area)?;
    let milk = capture(&ann, "Milk", Some(&area))?;
    let eggs = capture(&ann, "Eggs", Some(&area))?;
    let bread = capture(&ann, "Bread", Some(&area))?;
    ann.set_starred(&eggs, true)?;
    // Her own other Device's star counts.
    send(&ann, &desk)?;
    desk.set_starred(&bread, true)?;
    send(&desk, &ann)?;
    exchange(&ben, &ann)?;
    // As a modified app would: Ben stars one of Ann's Notes and takes
    // her star off another, both later than anything she wrote.
    let forged = [
        ben.append(&keys::of(&milk), keys::STARRED, Some(keys::ON), None)?,
        ben.append(&keys::of(&eggs), keys::STARRED, None, None)?,
    ];
    let wire: Vec<_> = forged.iter().map(Entry::wire).collect();
    ann.apply_entries(
        &wire,
        &[],
        Some(&ben.device_id()?),
        &mut ImportReport::default(),
    )?;
    let held: Vec<String> = ann.all_entries()?.iter().map(Entry::id).collect();
    assert!(forged.iter().all(|e| held.contains(&e.id())));
    assert_eq!(ann.logged(&keys::of(&eggs), keys::STARRED)?, None);
    assert!(!ann.is_starred(&milk)?);
    assert!(ann.is_starred(&eggs)?);
    assert_eq!(
        ann.starred_ids()?,
        BTreeSet::from([bread.clone(), eggs.clone()])
    );
    assert_eq!(shown(&ann, &[])?.2, ids(&[&bread, &eggs]));
    Ok(())
}
