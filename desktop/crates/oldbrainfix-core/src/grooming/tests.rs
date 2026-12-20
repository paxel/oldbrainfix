// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use super::*;
use crate::checklists::tests::{TestResult, exchange, invite};
use crate::schedule::Schedule;
use crate::signing::{ImportReport, SigningKey};
use crate::store::tests::ticking;
use crate::{Entry, ImportFile, Imports, OwnProfile};
use chrono::{Duration, NaiveDateTime, TimeZone};
use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering as AtomicOrdering};

type Made<T> = std::result::Result<T, Box<dyn std::error::Error>>;

/// A store whose clock starts at 2026-11-03 08:00 UTC and moves one
/// second per reading, on by what the test adds to the second value.
fn clocked() -> Made<(Store, Arc<AtomicI64>)> {
    let start = Utc
        .with_ymd_and_hms(2026, 11, 3, 8, 0, 0)
        .single()
        .ok_or("a start")?;
    let ticks = Arc::new(AtomicI64::new(0));
    let read = Arc::clone(&ticks);
    let clock: crate::Clock =
        Box::new(move || start + Duration::seconds(read.fetch_add(1, AtomicOrdering::SeqCst) + 1));
    let store = Store::in_memory(clock, || Ok(SigningKey::from_seed([1; 32])))?;
    Ok((store, ticks))
}

/// One clock for every Device of a test, a second further at each
/// reading, so what was written later wins everywhere.
static TICKS: AtomicI64 = AtomicI64::new(0);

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

fn wall(utc: DateTime<Utc>) -> NaiveDateTime {
    utc.naive_utc()
}

fn search_in(store: &Store, closed: &[&str], locked: &[&str]) -> Made<Vec<GroomingGroup>> {
    let closed: HashSet<String> = closed.iter().map(|c| c.to_string()).collect();
    let locked: HashSet<String> = locked.iter().map(|c| c.to_string()).collect();
    Ok(Grooming::new(store)
        .search(&wall, &closed, &locked, &|| false)?
        .ok_or("stopped")?)
}

/// The groups as plain data: the ids of their Notes, the one kept or
/// the kind of junk first.
fn shown(store: &Store, closed: &[&str], locked: &[&str]) -> Made<Vec<Vec<String>>> {
    Ok(search_in(store, closed, locked)?
        .into_iter()
        .map(|group| match group {
            GroomingGroup::Duplicates(d) => {
                let mut out = vec!["duplicates".to_string(), d.keep];
                out.extend(d.notes.into_iter().map(|n| n.id));
                out
            }
            GroomingGroup::Junk(j) => {
                let mut out = vec![j.kind.name().to_string()];
                out.extend(j.notes.into_iter().map(|n| n.id));
                out
            }
            GroomingGroup::ImportArea(a) => {
                vec!["importArea".to_string(), a.area_id, a.count.to_string()]
            }
            GroomingGroup::OlderVersions(v) => {
                let mut out = vec![
                    "olderVersions".to_string(),
                    v.why.name().to_string(),
                    v.keep,
                ];
                out.extend(v.notes.into_iter().map(|n| n.id));
                out
            }
            GroomingGroup::OneSubject(o) => {
                let mut out = vec!["oneSubject".to_string(), o.why.name().to_string(), o.keep];
                out.extend(o.notes.into_iter().map(|n| n.id));
                out
            }
            GroomingGroup::SamePerson(p) => {
                let mut out = vec!["samePerson".to_string(), p.keep];
                out.extend(p.notes.into_iter().map(|n| n.id));
                out
            }
            GroomingGroup::SameName(same) => vec![
                "sameName".to_string(),
                same.keep,
                same.other,
                same.mergeable.to_string(),
            ],
            GroomingGroup::EmptyPlaces { places } => {
                let mut out = vec!["emptyPlaces".to_string()];
                out.extend(places);
                out
            }
        })
        .collect())
}

fn row(items: &[&str]) -> Vec<String> {
    items.iter().map(|s| s.to_string()).collect()
}

fn capture(store: &Store, text: &str, place: Option<&str>) -> Made<String> {
    Ok(Notes::new(store).capture(text, place, None)?.id)
}

fn markdown(store: &Store, text: &str) -> Made<String> {
    Ok(Notes::new(store)
        .capture_as(text, text_format::MARKDOWN, None, None)?
        .id)
}

fn link(id: &str) -> String {
    AppLink::Note(id.to_string()).url()
}

#[test]
fn the_same_text_in_different_places_is_one_group_kept_locked_first_then_oldest() -> TestResult {
    let (store, _) = clocked()?;
    let places = Places::new(&store);
    let keep = places.add_area("Keep")?.id;
    let secrets = places.add_area("Secrets")?.id;
    let old = capture(&store, "License ABC-123", Some(&keep))?;
    let locked = capture(&store, "License ABC-123\r\n", Some(&secrets))?;
    let loose = capture(&store, "  License ABC-123", None)?;
    capture(&store, "License ABC-124", None)?;
    assert_eq!(
        shown(&store, &[], &[])?,
        [row(&["duplicates", &old, &old, &locked, &loose])]
    );
    assert_eq!(
        shown(&store, &[], &[&secrets])?,
        [row(&["duplicates", &locked, &locked, &old, &loose])]
    );
    Ok(())
}

#[test]
fn another_format_a_recording_or_an_amend_is_no_duplicate() -> TestResult {
    let (store, _) = clocked()?;
    let notes = Notes::new(&store);
    capture(&store, "Shed", None)?;
    notes.capture_as("Shed", text_format::MARKDOWN, None, None)?;
    notes.capture_with("Gate", None, None, &[], &[vec![1, 2, 3]])?;
    capture(&store, "Gate", None)?;
    let amended = capture(&store, "Bike", None)?;
    capture(&store, "Bike", None)?;
    notes.amend(&amended, "Fixed")?;
    assert!(shown(&store, &[], &[])?.is_empty());
    Ok(())
}

#[test]
fn the_same_text_in_one_place_on_different_days_is_a_diary() -> TestResult {
    let (store, ticks) = clocked()?;
    let places = Places::new(&store);
    let diary = places.add_area("Diary")?.id;
    capture(&store, "Headache", Some(&diary))?;
    ticks.fetch_add(Duration::days(1).num_seconds(), AtomicOrdering::SeqCst);
    capture(&store, "Headache", Some(&diary))?;
    let health = places.add_area("Health")?.id;
    capture(&store, "Headache", Some(&health))?;
    assert!(shown(&store, &[], &[])?.is_empty());
    let twice = capture(&store, "Slept well", Some(&diary))?;
    let again = capture(&store, "Slept well", Some(&diary))?;
    assert_eq!(
        shown(&store, &[], &[])?,
        [row(&["duplicates", &twice, &twice, &again])]
    );
    Ok(())
}

#[test]
fn lists_are_duplicates_only_when_their_lines_match_too() -> TestResult {
    let (store, _) = clocked()?;
    let checklists = Checklists::new(&store);
    let list = |lines: &[&str], checked: &[usize]| -> Made<String> {
        let id = capture(&store, "Packing", None)?;
        checklists.make(&id)?;
        for (i, line) in lines.iter().enumerate() {
            let made = checklists.add(&id, line, None, false)?;
            if checked.contains(&i) {
                checklists.check(&made)?;
            }
        }
        Ok(id)
    };
    let a = list(&["Socks", "Shirt"], &[])?;
    let b = list(&["Socks", "Shirt"], &[])?;
    list(&["Socks", "Towel"], &[])?;
    list(&["Socks", "Shirt"], &[0])?;
    let shopping = ShoppingLists::new(&store);
    let shop = |lines: &[&str]| -> Made<String> {
        let id = capture(&store, "Groceries", None)?;
        shopping.make(&id)?;
        for line in lines {
            shopping.add(&id, line, &wall)?;
        }
        Ok(id)
    };
    let c = shop(&["Milk"])?;
    let d = shop(&["Milk"])?;
    shop(&["Eggs"])?;
    assert_eq!(
        shown(&store, &[], &[])?,
        [
            row(&["duplicates", &a, &a, &b]),
            row(&["duplicates", &c, &c, &d])
        ]
    );
    Ok(())
}

#[test]
fn logins_are_duplicates_only_with_every_field_the_same_the_password_too() -> TestResult {
    let (store, _) = clocked()?;
    let logins = Logins::new(&store);
    let login = |name: &str, user: &str, pass: &str, address: &str| -> Made<String> {
        let id = capture(&store, name, None)?;
        logins.make(&id)?;
        logins.set_username(&id, Some(user))?;
        logins.set_password(&id, Some(pass))?;
        logins.set_addresses(&id, &[address])?;
        Ok(id)
    };
    let mail = login("Mail", "ada", "secret", "mail.example")?;
    let again = login("Mail", "ada", "secret", "mail.example")?;
    login("Mail", "ada", "other", "mail.example")?;
    login("Mail", "ada", "secret", "shop.example")?;
    assert_eq!(
        shown(&store, &[], &[])?,
        [row(&["duplicates", &mail, &mail, &again])]
    );
    Ok(())
}

#[test]
fn a_shared_area_and_a_closed_area_take_no_part() -> TestResult {
    let (store, _) = clocked()?;
    let places = Places::new(&store);
    let household = store.share(&places.add_area("Household")?.id)?;
    capture(&store, "Milk", Some(&household))?;
    capture(&store, "Milk", Some(&household))?;
    let locked = places.add_area("Locked")?.id;
    capture(&store, "Code 1234", Some(&locked))?;
    let open = capture(&store, "Code 1234", None)?;
    assert!(shown(&store, &[&locked], &[])?.is_empty());
    let all = shown(&store, &[], &[])?;
    assert_eq!(all.len(), 1);
    assert_eq!(all.first().and_then(|g| g.last()), Some(&open));
    Ok(())
}

#[test]
fn junk_is_empty_notes_and_lists_and_checklists_all_checked() -> TestResult {
    let (store, _) = clocked()?;
    let notes = Notes::new(&store);
    let checklists = Checklists::new(&store);
    let shopping = ShoppingLists::new(&store);
    let empty = capture(&store, "", None)?;
    let blank = capture(&store, " \n ", None)?;
    let list = capture(&store, "", None)?;
    checklists.make(&list)?;
    let done = capture(&store, "Trip", None)?;
    checklists.make(&done)?;
    checklists.check(&checklists.add(&done, "Socks", None, false)?)?;
    let open = capture(&store, "Trip 2", None)?;
    checklists.make(&open)?;
    checklists.add(&open, "Socks", None, false)?;
    let struck = capture(&store, "Groceries", None)?;
    shopping.make(&struck)?;
    let milk = shopping.add(&struck, "Milk", &wall)?;
    // A time set, as a new Line is Once (obf-1356): Milk stays struck.
    shopping.set_reappear(&milk, crate::shopping_lists::Reappear::FALLBACK)?;
    shopping.check(&milk, &wall)?;
    let reminded = capture(&store, "", None)?;
    let once = Schedule {
        start: Day::new(2026, 11, 20),
        times: Vec::new(),
        rule: None,
    };
    Routines::new(&store).spawn(&reminded, &once)?;
    let amended = capture(&store, "", None)?;
    notes.amend(&amended, "Later words")?;
    assert_eq!(
        shown(&store, &[], &[])?,
        [
            row(&["empty", &empty, &blank, &list]),
            row(&["allChecked", &done])
        ]
    );
    Ok(())
}

#[test]
fn trashing_junk_leaves_a_note_that_holds_something_now() -> TestResult {
    let (store, _) = clocked()?;
    let notes = Notes::new(&store);
    let empty = capture(&store, "", None)?;
    let typed = capture(&store, "", None)?;
    let groups = search_in(&store, &[], &[])?;
    let [GroomingGroup::Junk(group)] = groups.as_slice() else {
        return Err(format!("not one Junk group: {groups:?}").into());
    };
    notes.edit(&typed, "Words after all")?;
    assert_eq!(
        Grooming::new(&store).trash_junk(group, &wall)?,
        std::slice::from_ref(&empty)
    );
    assert!(notes.by_id(&empty)?.is_some_and(|n| n.is_trashed()));
    assert!(notes.by_id(&typed)?.is_some_and(|n| !n.is_trashed()));
    Ok(())
}

#[test]
fn keeping_a_duplicate_moves_the_reminders_and_points_the_links_at_it() -> TestResult {
    let (store, _) = clocked()?;
    let notes = Notes::new(&store);
    let places = Places::new(&store);
    let keep = places.add_area("Keep")?.id;
    let secrets = places.add_area("Secrets")?.id;
    let old = capture(&store, "License ABC-123", Some(&keep))?;
    let kept = capture(&store, "License ABC-123", Some(&secrets))?;
    let once = Schedule {
        start: Day::new(2026, 12, 1),
        times: Vec::new(),
        rule: None,
    };
    let routine = Routines::new(&store).spawn(&old, &once)?.id;
    let upper = link(&old).replacen("oldbrainfix", "OldBrainFix", 1);
    let pointing = markdown(&store, &format!("See [it]({}) and <{upper}>", link(&old)))?;
    let amended = markdown(&store, "Notes")?;
    notes.amend_as(
        &amended,
        &format!("[Old]({})", link(&old)),
        text_format::MARKDOWN,
    )?;
    let groups = search_in(&store, &[], &[&secrets])?;
    let [GroomingGroup::Duplicates(group)] = groups.as_slice() else {
        return Err(format!("not one group of duplicates: {groups:?}").into());
    };
    assert_eq!(group.keep, kept);
    assert!(notes.by_id(&kept)?.is_some_and(|n| !n.spawned));
    assert_eq!(
        Grooming::new(&store).keep_duplicate(group, &wall)?,
        std::slice::from_ref(&old)
    );
    assert!(notes.by_id(&old)?.is_some_and(|n| n.is_trashed()));
    assert_eq!(
        Routines::new(&store).by_id(&routine)?.map(|r| r.note_id),
        Some(kept.clone())
    );
    assert!(notes.by_id(&kept)?.is_some_and(|n| n.spawned));
    assert_eq!(
        notes.by_id(&pointing)?.map(|n| n.text),
        Some(format!("See [it]({}) and <{}>", link(&kept), link(&kept)))
    );
    assert_eq!(
        notes
            .sections(&amended)?
            .into_iter()
            .map(|s| s.text)
            .collect::<Vec<_>>(),
        [format!("[Old]({})", link(&kept))]
    );
    let none = HashSet::new();
    let linking: Vec<String> = Backlinks::new(&store)
        .to(&kept, &none)?
        .into_iter()
        .map(|n| n.id)
        .collect();
    assert!(linking.contains(&pointing) && linking.contains(&amended));
    assert!(Backlinks::new(&store).to(&old, &none)?.is_empty());
    Ok(())
}

#[test]
fn a_group_grown_stale_does_less_never_more() -> TestResult {
    let (store, _) = clocked()?;
    let notes = Notes::new(&store);
    let first = capture(&store, "Gate code 4711", None)?;
    let second = capture(&store, "Gate code 4711", None)?;
    let third = capture(&store, "Gate code 4711", None)?;
    let groups = search_in(&store, &[], &[])?;
    let [GroomingGroup::Duplicates(group)] = groups.as_slice() else {
        return Err(format!("not one group of duplicates: {groups:?}").into());
    };
    assert_eq!(group.keep, first);
    notes.edit(&third, "Gate code 4712")?;
    assert_eq!(
        Grooming::new(&store).keep_duplicate(group, &wall)?,
        std::slice::from_ref(&second)
    );
    assert!(notes.by_id(&third)?.is_some_and(|n| !n.is_trashed()));
    notes.trash(&first)?;
    assert!(
        Grooming::new(&store)
            .keep_duplicate(group, &wall)?
            .is_empty()
    );
    Ok(())
}

#[test]
fn relinked_points_only_links_to_the_notes_named_as_written() {
    let from = HashSet::from(["note:1".to_string()]);
    assert_eq!(
        relinked(
            "[a](oldbrainfix://note/note:1) [b](oldbrainfix://note/note:12) \
             [c](OLDBRAINFIX://note/note%3A1) [d](oldbrainfix://area/note:1) \
             oldbrainfix://note/note:1.",
            &from,
            "note:9",
        ),
        "[a](oldbrainfix://note/note:9) [b](oldbrainfix://note/note:12) \
         [c](oldbrainfix://note/note:9) [d](oldbrainfix://area/note:1) \
         oldbrainfix://note/note:1."
    );
}

#[test]
fn each_area_an_import_made_is_a_group_while_notes_are_left_in_it() -> TestResult {
    let (store, _) = clocked()?;
    let notes = Notes::new(&store);
    let file = |name: &str, day: u32, text: &str| -> Made<ImportFile> {
        Ok(ImportFile {
            name: name.to_string(),
            modified: Some(
                Utc.with_ymd_and_hms(2025, 1, day, 0, 0, 0)
                    .single()
                    .ok_or("a day")?,
            ),
            bytes: text.as_bytes().to_vec(),
        })
    };
    let summary = Imports::new(&store).folder(
        "From Notes",
        &[file("a.txt", 1, "Alpha")?, file("b.txt", 2, "Beta")?],
    )?;
    let area = summary.area_id.ok_or("no Area")?;
    let made = store.now();
    let home = Places::new(&store).add_area("Home")?.id;
    assert_eq!(
        shown(&store, &[], &[])?,
        [
            row(&["importArea", &area, "2"]),
            row(&["emptyPlaces", &home])
        ]
    );
    let groups = search_in(&store, &[], &[])?;
    let [GroomingGroup::ImportArea(group), _] = groups.as_slice() else {
        return Err(format!("not one import Area: {groups:?}").into());
    };
    assert_eq!(group.name, "From Notes");
    assert!(group.since <= made);
    assert_eq!(
        shown(&store, &[&area], &[])?,
        [row(&["emptyPlaces", &home])]
    );
    for note in notes.inside(&area)? {
        notes.unfile(&note.id)?;
    }
    assert_eq!(
        shown(&store, &[], &[])?,
        [row(&["emptyPlaces", &area, &home])]
    );
    Ok(())
}

#[test]
fn the_mark_of_an_import_another_persons_device_wrote_counts_for_nothing() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let places = Places::new(&ann);
    let household = ann.share(&places.add_area("Household")?.id)?;
    invite(&ann, &ben, &household)?;
    exchange(&ben, &ann)?;
    let inbox = places.add_area("Inbox")?.id;
    capture(&ann, "Left here", Some(&inbox))?;
    let forged = [ben.append("note:forged", import_keys::IMPORT_AREA, Some(&inbox), None)?];
    let wire: Vec<_> = forged.iter().map(Entry::wire).collect();
    ann.apply_entries(
        &wire,
        &[],
        Some(&ben.device_id()?),
        &mut ImportReport::default(),
    )?;
    let held: Vec<String> = ann.all_entries()?.iter().map(Entry::id).collect();
    assert!(forged.iter().all(|e| held.contains(&e.id())));
    let found = || -> Made<usize> {
        Ok(search_in(&ann, &[], &[])?
            .iter()
            .filter(|g| !matches!(g, GroomingGroup::EmptyPlaces { .. }))
            .count())
    };
    assert_eq!(found()?, 0);
    ann.append("note:own", import_keys::IMPORT_AREA, Some(&inbox), None)?;
    assert_eq!(found()?, 1);
    Ok(())
}

// Empty places (obf-1250), as the group 'empty places' of
// `grooming_test.dart` checks the Dart core.

/// The places of the group of empty places, none when there is none.
fn empty(store: &Store, closed: &[&str], locked: &[&str]) -> Made<Vec<String>> {
    Ok(search_in(store, closed, locked)?
        .into_iter()
        .flat_map(|group| match group {
            GroomingGroup::EmptyPlaces { places } => places,
            _ => Vec::new(),
        })
        .collect())
}

fn delete_empty(
    store: &Store,
    places: &[String],
    ids: &[String],
    closed: &[&str],
    locked: &[&str],
) -> Made<Vec<String>> {
    let closed: HashSet<String> = closed.iter().map(|c| c.to_string()).collect();
    let locked: HashSet<String> = locked.iter().map(|c| c.to_string()).collect();
    let group = GroomingGroup::EmptyPlaces {
        places: places.to_vec(),
    };
    Ok(Grooming::new(store).delete_empty(&group, ids, &closed, &locked)?)
}

#[test]
fn an_empty_area_is_one_row_with_its_topics_else_each_empty_topic_is() -> TestResult {
    let (store, _) = clocked()?;
    let places = Places::new(&store);
    let notes = Notes::new(&store);
    let hobbies = places.add_area("Hobbies")?.id;
    places.add_topic(&hobbies, "Knitting")?;
    let diary = places.add_area("Diary")?.id;
    let dreams = places.add_topic(&diary, "Dreams")?.id;
    let walks = places.add_topic(&diary, "Walks")?.id;
    capture(&store, "Rain all day", Some(&walks))?;
    let old = places.add_area("Old")?.id;
    notes.trash(&capture(&store, "Receipt", Some(&old))?)?;
    let merged = places.add_area("Merged")?.id;
    let tyre = capture(&store, "Tyre pressure", Some(&merged))?;
    notes.merge(&tyre, &capture(&store, "Bicycle", None)?)?;
    assert_eq!(
        shown(&store, &[], &[])?,
        [row(&["emptyPlaces", &dreams, &hobbies, &old])]
    );
    Ok(())
}

#[test]
fn the_help_area_the_people_area_a_locked_or_closed_area_and_a_legacy_space_are_never_offered()
-> TestResult {
    let (store, _) = clocked()?;
    let places = Places::new(&store);
    for id in [
        crate::help_notes::area_id("ann"),
        crate::help_notes::area_id("ben"),
    ] {
        store.append(&id, place_keys::TYPE, Some(place_keys::TYPE_AREA), None)?;
        store.append(&id, place_keys::NAME, Some("Old Brain Fix"), None)?;
    }
    crate::person_notes::PersonNotes::new(&store).make_people_area("People", None)?;
    let vault = places.add_area("Vault")?.id;
    places.add_topic(&vault, "Codes")?;
    let diary = places.add_area("Diary")?.id;
    assert_eq!(empty(&store, &[], &[])?, [diary.clone(), vault.clone()]);
    assert!(empty(&store, &[&diary], &[&vault])?.is_empty());
    store.set_local_setting(crate::store::LEGACY_SPACE_KEY, "ann")?;
    assert!(empty(&store, &[], &[])?.is_empty());
    let all = [diary.clone(), vault];
    assert!(delete_empty(&store, &all, &all, &[], &[])?.is_empty());
    assert!(places.area_by_id(&diary)?.is_some());
    Ok(())
}

#[test]
fn a_shared_area_is_offered_only_where_it_is_managed() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let household = ann.share(&Places::new(&ann).add_area("Household")?.id)?;
    invite(&ann, &ben, &household)?;
    exchange(&ben, &ann)?;
    assert!(Places::new(&ben).area_by_id(&household)?.is_some());
    assert_eq!(empty(&ann, &[], &[])?, std::slice::from_ref(&household));
    assert!(empty(&ben, &[], &[])?.is_empty());
    let all = [household.clone()];
    assert!(delete_empty(&ben, &all, &all, &[], &[])?.is_empty());
    assert!(Places::new(&ben).area_by_id(&household)?.is_some());
    Ok(())
}

#[test]
fn do_it_deletes_what_is_still_empty_an_area_with_its_topics() -> TestResult {
    let (store, _) = clocked()?;
    let places = Places::new(&store);
    let hobbies = places.add_area("Hobbies")?.id;
    let knitting = places.add_topic(&hobbies, "Knitting")?.id;
    let diary = places.add_area("Diary")?.id;
    let dreams = places.add_topic(&diary, "Dreams")?.id;
    capture(&store, "Rain all day", Some(&diary))?;
    let old = places.add_area("Old")?.id;
    let receipt = capture(&store, "Receipt", Some(&old))?;
    Notes::new(&store).trash(&receipt)?;
    let park = places.add_area("Park")?.id;
    let listed = empty(&store, &[], &[])?;
    assert_eq!(
        listed,
        [dreams.clone(), hobbies.clone(), old.clone(), park.clone()]
    );
    capture(&store, "Scarf", Some(&knitting))?;
    let asked = [
        old.clone(),
        dreams.clone(),
        hobbies.clone(),
        "area:elsewhere".to_string(),
    ];
    assert_eq!(
        delete_empty(&store, &listed, &asked, &[], &[])?,
        [dreams.clone(), old.clone()]
    );
    assert!(places.topic_by_id(&dreams)?.is_none());
    assert!(places.area_by_id(&old)?.is_none());
    assert!(places.area_by_id(&hobbies)?.is_some());
    assert!(places.area_by_id(&park)?.is_some());
    assert_eq!(
        store.current(&receipt, note_keys::PLACE)?.as_deref(),
        Some(old.as_str())
    );
    let park_only = [park.clone()];
    assert!(delete_empty(&store, &listed, &park_only, &[], &[&park])?.is_empty());
    assert!(delete_empty(&store, &listed, &park_only, &[&park], &[])?.is_empty());
    assert!(places.area_by_id(&park)?.is_some());
    assert_eq!(delete_empty(&store, &listed, &park_only, &[], &[])?, [park]);
    Ok(())
}

#[test]
fn a_topic_whose_area_goes_in_the_same_do_it_goes_with_it() -> TestResult {
    let (store, _) = clocked()?;
    let places = Places::new(&store);
    let hobbies = places.add_area("Hobbies")?.id;
    let knitting = places.add_topic(&hobbies, "Knitting")?.id;
    let all = [hobbies.clone(), knitting.clone()];
    assert_eq!(delete_empty(&store, &all, &all, &[], &[])?, [hobbies]);
    let types: Vec<Option<String>> = store
        .history(&knitting)?
        .into_iter()
        .filter(|e| e.field == place_keys::TYPE)
        .map(|e| e.value)
        .collect();
    assert_eq!(types, [Some(place_keys::TYPE_TOPIC.to_string()), None]);
    Ok(())
}

#[test]
fn a_stop_ends_the_search_with_nothing() -> TestResult {
    let (store, _) = clocked()?;
    capture(&store, "Twice", None)?;
    capture(&store, "Twice", None)?;
    let none = HashSet::new();
    assert!(
        Grooming::new(&store)
            .search(&wall, &none, &none, &|| true)?
            .is_none()
    );
    Ok(())
}

// Older versions and Notes of one subject (obf-1210), as
// `grooming_merge_test.dart` checks the Dart core.

/// The groups that merge as `shown` lists them; any other group by its
/// kind alone.
fn merging(store: &Store, locked: &[&str]) -> Made<Vec<Vec<String>>> {
    Ok(shown(store, &[], locked)?
        .into_iter()
        .map(|row| match row.first().map(String::as_str) {
            Some("olderVersions" | "oneSubject") => row,
            Some("duplicates") => vec!["duplicates".to_string()],
            Some("importArea") => vec!["importArea".to_string()],
            Some("emptyPlaces") => vec!["emptyPlaces".to_string()],
            _ => vec!["junk".to_string()],
        })
        .collect())
}

#[test]
fn a_note_with_most_lines_of_another_of_three_or_more_is_an_older_version() -> TestResult {
    let (store, _) = clocked()?;
    let five = capture(&store, "Shed list\nRake\nHoe\nSpade\nGloves", None)?;
    let more = capture(&store, "Shed list\nRake\nHoe\nSpade\nTwine\nBucket", None)?;
    capture(&store, "Shed list\nRake\nHoe\nNails\nScrews\nWire", None)?;
    capture(&store, "Car\nOil", None)?;
    capture(&store, "Car\nOil\nTyres", None)?;
    assert_eq!(
        merging(&store, &[])?,
        [row(&["olderVersions", "lines", &more, &more, &five])]
    );
    Ok(())
}

#[test]
fn names_that_look_like_a_copy() {
    for (name, base) in [
        ("recipes (conflicted copy 2026-08-18)", "recipes"),
        ("recipes (ada's conflicted copy 2026-08-18)", "recipes"),
        ("notes.sync-conflict-20260818-123456-abcdefg", "notes"),
        ("notes (1)", "notes"),
        ("notes(12)", "notes"),
        ("notes - copy", "notes"),
        ("notes \u{2013} kopie", "notes"),
        ("notes copy 2", "notes"),
        ("notes (copy)", "notes"),
        ("copy of notes", "notes"),
        ("kopie von notes", "notes"),
        ("notes (1) (conflicted copy)", "notes"),
        (
            "packing list 18-08-2026 (conflict 2)",
            "packing list 18-08-2026",
        ),
    ] {
        assert_eq!(uncopied(name).as_deref(), Some(base), "{name}");
    }
    for name in [
        "conflict with landlord",
        "photocopy",
        "copyright 2026",
        "notes (0)",
        "notes (100)",
        "chapter 2",
        "copy",
        "(1)",
        "",
    ] {
        assert_eq!(uncopied(name), None, "{name}");
    }
}

#[test]
fn a_conflict_copy_and_a_dated_one_are_versions_kept_locked_first() -> TestResult {
    let (store, _) = clocked()?;
    let secrets = Places::new(&store).add_area("Secrets")?.id;
    let recipes = capture(&store, "Recipes\nPancakes: flour, milk, eggs", None)?;
    let copy = capture(
        &store,
        "Recipes (conflicted copy 2026-08-18)\nPancakes: flour, milk",
        None,
    )?;
    let list = capture(&store, "Packing list\nSocks\nShirt", Some(&secrets))?;
    let dated = capture(&store, "Packing list 18-08-2026 (conflict 2)\nSocks", None)?;
    capture(&store, "Conflict with landlord\nRent", None)?;
    assert_eq!(
        merging(&store, &[])?,
        [
            row(&["olderVersions", "copyName", &copy, &copy, &recipes]),
            row(&["olderVersions", "copyName", &dated, &dated, &list]),
        ]
    );
    assert_eq!(
        merging(&store, &[&secrets])?,
        [
            row(&["olderVersions", "copyName", &copy, &copy, &recipes]),
            row(&["olderVersions", "copyName", &list, &list, &dated]),
        ]
    );
    Ok(())
}

#[test]
fn a_copy_joins_no_common_title_and_keeps_its_date_unless_a_conflict() -> TestResult {
    let (store, _) = clocked()?;
    for day in 1..=6 {
        capture(&store, &format!("Journal\nDay {day}"), None)?;
    }
    capture(&store, "Journal (1)\nDay 7", None)?;
    capture(&store, "Tax\nForms", None)?;
    capture(&store, "Tax 2025 (1)\nReceipts", None)?;
    assert!(merging(&store, &[])?.is_empty());
    Ok(())
}

#[test]
fn exact_duplicates_are_found_once_as_duplicates() -> TestResult {
    let (store, _) = clocked()?;
    capture(&store, "Plan\nA\nB\nC", None)?;
    capture(&store, "Plan\nA\nB\nC", None)?;
    capture(&store, "Plan\nA\nB\nC\nD", None)?;
    assert_eq!(merging(&store, &[])?, [row(&["duplicates"])]);
    Ok(())
}

#[test]
fn one_subject_by_title_or_tags_not_rare_words_with_the_diary_rule() -> TestResult {
    let (store, ticks) = clocked()?;
    let places = Places::new(&store);
    let diary = places.add_area("Diary")?.id;
    let family = store.share(&places.add_area("Family")?.id)?;
    let boiler = capture(&store, "Boiler service\nCalled Mr Grant", None)?;
    let again = capture(&store, "Boiler Service!\nPart ordered", Some(&diary))?;
    capture(&store, "Boiler service\nOld quote", Some(&family))?;
    capture(&store, "Journal\nRainy", Some(&diary))?;
    ticks.fetch_add(Duration::days(1).num_seconds(), AtomicOrdering::SeqCst);
    capture(&store, "Journal\nSunny", Some(&diary))?;
    let bank = capture(&store, "Call the bank #money #house", None)?;
    let insurance = capture(&store, "Insurance due #house #money\nMarch", None)?;
    // Rare words in common no longer join Notes (obf-1272).
    capture(
        &store,
        "Lighthouse budget\nBrandt carpentry quote, scaffolding rental, Kessler permit, Juniper lane",
        None,
    )?;
    capture(
        &store,
        "Call Brandt about the scaffolding\nKessler permit due, Juniper lane access, lighthouse paint",
        None,
    )?;
    assert_eq!(
        merging(&store, &[])?,
        [
            row(&["oneSubject", "title", &again, &again, &boiler]),
            row(&["oneSubject", "tags", &insurance, &insurance, &bank]),
        ]
    );
    Ok(())
}

/// A group holds at most 10 Notes, joined by title before tags, and names
/// the reason most of them share (obf-1272): four titles of four Notes,
/// the i-th of each with the tags of row i, chain all 16 by tags.
#[test]
fn a_group_holds_at_most_ten_notes_titles_first() -> TestResult {
    let (store, _) = clocked()?;
    for title in ["Alpha", "Bravo", "Charlie", "Delta"] {
        for i in 0..4 {
            capture(&store, &format!("{title} plan\nstep #row{i} #shed"), None)?;
        }
    }
    let found = merging(&store, &[])?;
    let shape: Vec<(String, usize)> = found
        .iter()
        .map(|r| {
            (
                r.get(1).cloned().unwrap_or_default(),
                r.len().saturating_sub(3),
            )
        })
        .collect();
    assert_eq!(shape, [("title".to_string(), 8), ("title".to_string(), 8)]);
    Ok(())
}

/// Logins are never one subject, whatever they share (obf-1216); a
/// Checklist is never one with a Plain Note.
#[test]
fn logins_are_never_one_subject_a_checklist_never() -> TestResult {
    let (store, _) = clocked()?;
    let logins = Logins::new(&store);
    let login = |name: &str, user: &str, address: &str| -> TestResult {
        let id = capture(&store, name, None)?;
        logins.make(&id)?;
        logins.set_username(&id, Some(user))?;
        logins.set_password(&id, Some(&format!("pass {name}")))?;
        logins.set_addresses(&id, &[address])?;
        Ok(())
    };
    login("Bank", "ada", "https://www.bank.example/login")?;
    login("Bank 2", "Ada", "bank.example")?;
    login("Bank", "bob", "bank.example")?;
    login("App", "ada", "androidapp://com.bank.app")?;
    login("App 2", "ada", "androidapp://COM.BANK.APP")?;
    login("Bank 3", "", "bank.example")?;
    login("Bank 4", "", "bank.example")?;
    let checklist = capture(&store, "Holiday\nPack", None)?;
    Checklists::new(&store).make(&checklist)?;
    capture(&store, "Holiday\nFlights booked", None)?;
    assert!(merging(&store, &[])?.is_empty());
    Ok(())
}

#[test]
fn a_login_holding_a_passkey_is_never_offered_to_merge() -> TestResult {
    let (store, _) = clocked()?;
    let logins = Logins::new(&store);
    let login = |name: &str| -> Made<String> {
        let id = capture(&store, name, None)?;
        logins.make(&id)?;
        logins.set_username(&id, Some("ada"))?;
        logins.set_addresses(&id, &["bank.example"])?;
        Ok(id)
    };
    let keyed = login("Bank")?;
    login("Bank 2")?;
    store.append(&keyed, &login_keys::passkey("cred-1"), Some("{}"), None)?;
    assert!(merging(&store, &[])?.is_empty());
    Ok(())
}

#[test]
fn merging_a_group_lets_reminders_follow_and_points_links_at_the_one_kept() -> TestResult {
    let (store, _) = clocked()?;
    let notes = Notes::new(&store);
    let shorter = capture(
        &store,
        "Garden plan\nTomatoes by the wall\nBeans along the fence\nHerbs",
        None,
    )?;
    let longer = capture(
        &store,
        "Garden plan\nTomatoes by the wall\nBeans along the fence\nHerbs\nWater at seven",
        None,
    )?;
    let once = Schedule {
        start: Day::new(2026, 12, 1),
        times: Vec::new(),
        rule: None,
    };
    let routines = Routines::new(&store);
    let routine = routines.spawn(&shorter, &once)?;
    let pointing = markdown(&store, &format!("See [the plan]({})", link(&shorter)))?;
    let groups = search_in(&store, &[], &[])?;
    let [group @ GroomingGroup::OlderVersions(versions)] = groups.as_slice() else {
        return Err(format!("not one group of versions: {groups:?}").into());
    };
    assert_eq!(versions.keep, longer);
    let grooming = Grooming::new(&store);
    assert_eq!(grooming.merge_group(group)?, std::slice::from_ref(&shorter));
    assert_eq!(
        notes.by_id(&shorter)?.and_then(|n| n.merged_into),
        Some(longer.clone())
    );
    assert_eq!(routines.note(&routine)?.map(|n| n.id), Some(longer.clone()));
    assert_eq!(
        notes.by_id(&pointing)?.map(|n| n.text),
        Some(format!("See [the plan]({})", link(&longer)))
    );
    assert_eq!(
        notes
            .sections(&longer)?
            .into_iter()
            .map(|s| s.id)
            .collect::<Vec<_>>(),
        [shorter]
    );
    assert!(search_in(&store, &[], &[])?.is_empty());
    Ok(())
}

#[test]
fn a_merge_group_grown_stale_merges_less_never_more() -> TestResult {
    let (store, _) = clocked()?;
    let notes = Notes::new(&store);
    let family = store.share(&Places::new(&store).add_area("Family")?.id)?;
    let one = capture(&store, "Plan\nA\nB\nC", None)?;
    let two = capture(&store, "Plan\nA\nB\nC\nD", None)?;
    let three = capture(&store, "Plan\nA\nB\nC\nD\nE", None)?;
    let four = capture(&store, "Plan\nA\nB\nC\nD\nE\nF", None)?;
    let groups = search_in(&store, &[], &[])?;
    let [group @ GroomingGroup::OlderVersions(versions), ..] = groups.as_slice() else {
        return Err(format!("not a group of versions first: {groups:?}").into());
    };
    assert_eq!(versions.keep, four);
    assert_eq!(
        versions
            .notes
            .iter()
            .map(|n| n.id.clone())
            .collect::<Vec<_>>(),
        [four.clone(), one.clone(), two.clone(), three.clone()]
    );
    notes.edit(&one, "Plan\nchanged")?;
    notes.file(&two, &family)?;
    let grooming = Grooming::new(&store);
    assert_eq!(grooming.merge_group(group)?, [three]);
    assert!(notes.by_id(&one)?.is_some_and(|n| !n.is_merged()));
    assert!(notes.by_id(&two)?.is_some_and(|n| !n.is_merged()));
    notes.trash(&four)?;
    assert!(grooming.merge_group(group)?.is_empty());
    Ok(())
}

#[test]
fn words_are_runs_of_letters_and_digits_the_same_in_both_cores() {
    assert_eq!(
        words("a-b c\u{d7}d \u{e9}f 1.5 x\u{1f642}y"),
        ["a", "b", "c", "d", "\u{e9}f", "1", "5", "x", "y"]
    );
}

/// A Person named `name` with `phones`, `emails` and `company`, filed in
/// `place`, as the Dart core's test makes one (obf-1282).
fn person(
    store: &Store,
    name: &str,
    phones: &[&str],
    emails: &[&str],
    company: Option<&str>,
    place: Option<&str>,
) -> Made<String> {
    use crate::person_notes::{PersonEmail, PersonPhone, keys as person_keys};
    let id = capture(store, name, place)?;
    let persons = PersonNotes::new(store);
    persons.make(&id)?;
    let phones: Vec<PersonPhone> = phones
        .iter()
        .map(|p| PersonPhone {
            label: String::new(),
            number: p.to_string(),
        })
        .collect();
    persons.set_phones(&id, &phones)?;
    let emails: Vec<PersonEmail> = emails
        .iter()
        .map(|e| PersonEmail {
            label: String::new(),
            address: e.to_string(),
        })
        .collect();
    persons.set_emails(&id, &emails)?;
    persons.set_text(&id, person_keys::COMPANY, company)?;
    Ok(id)
}

#[test]
fn same_person_by_a_phone_or_email_in_common_joined_through_each_other() -> TestResult {
    let (store, _) = clocked()?;
    let ben = person(&store, "Ben Weber", &["+49 171 5550199"], &[], None, None)?;
    let second = person(
        &store,
        "ben  weber",
        &["0171 5550199"],
        &["ben@example.org"],
        None,
        None,
    )?;
    let third = person(&store, "Ben Weber", &[], &["BEN@example.org"], None, None)?;
    person(&store, "Ben Weber", &["0172 5550111"], &[], None, None)?;
    person(&store, "Anna Weber", &["0171 5550199"], &[], None, None)?;
    assert_eq!(
        shown(&store, &[], &[])?,
        [row(&["samePerson", &ben, &ben, &second, &third])]
    );
    Ok(())
}

#[test]
fn same_person_with_neither_phone_nor_email_not_when_only_one_has_any() -> TestResult {
    let (store, _) = clocked()?;
    let carla = person(&store, "Carla", &[], &[], None, None)?;
    let again = person(&store, "Carla", &[], &[], Some("Acme"), None)?;
    person(&store, "Dora", &[], &[], None, None)?;
    person(&store, "Dora", &[], &["dora@example.org"], None, None)?;
    assert_eq!(
        shown(&store, &[], &[])?,
        [row(&["samePerson", &carla, &carla, &again])]
    );
    Ok(())
}

#[test]
fn same_person_keeps_one_in_a_locked_area_exact_copies_are_duplicates() -> TestResult {
    let (store, _) = clocked()?;
    let vault = Places::new(&store).add_area("Vault")?.id;
    let loose = person(&store, "Ben", &["0171 5550199"], &[], None, None)?;
    let locked = person(
        &store,
        "Ben",
        &["0171 5550199"],
        &["ben@example.org"],
        None,
        Some(&vault),
    )?;
    assert_eq!(
        shown(&store, &[], &[&vault])?,
        [row(&["samePerson", &locked, &locked, &loose])]
    );
    let copy = person(
        &store,
        "Ben",
        &["0171 5550199"],
        &["ben@example.org"],
        None,
        None,
    )?;
    assert_eq!(
        shown(&store, &[], &[&vault])?,
        [row(&["duplicates", &locked, &locked, &copy])]
    );
    Ok(())
}

#[test]
fn same_person_only_while_its_section_is_ticked_which_it_is_not_at_first() -> TestResult {
    let (store, _) = clocked()?;
    person(&store, "Carla", &[], &[], None, None)?;
    person(&store, "Carla", &[], &[], Some("Acme"), None)?;
    let ticked = crate::DeviceSettings::new(&store).grooming_sections()?;
    assert!(!ticked.contains(&GroomingSection::SamePerson));
    let none = HashSet::new();
    for section in GroomingSection::ALL {
        let shown = HashSet::from([section]);
        let found = Grooming::new(&store)
            .search_in(&wall, &none, &none, &shown, &|| false)?
            .ok_or("stopped")?;
        let expected = usize::from(section == GroomingSection::SamePerson);
        assert_eq!(found.len(), expected, "{}", section.name());
    }
    Ok(())
}
