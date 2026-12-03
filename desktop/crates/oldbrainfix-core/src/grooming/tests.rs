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
    shopping.check(&shopping.add(&struck, "Milk", &wall)?, &wall)?;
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
    Places::new(&store).add_area("Home")?;
    assert_eq!(shown(&store, &[], &[])?, [row(&["importArea", &area, "2"])]);
    let groups = search_in(&store, &[], &[])?;
    let [GroomingGroup::ImportArea(group)] = groups.as_slice() else {
        return Err(format!("not one import Area: {groups:?}").into());
    };
    assert_eq!(group.name, "From Notes");
    assert!(group.since <= made);
    assert!(shown(&store, &[&area], &[])?.is_empty());
    for note in notes.inside(&area)? {
        notes.unfile(&note.id)?;
    }
    assert!(shown(&store, &[], &[])?.is_empty());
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
    assert!(search_in(&ann, &[], &[])?.is_empty());
    ann.append("note:own", import_keys::IMPORT_AREA, Some(&inbox), None)?;
    assert_eq!(search_in(&ann, &[], &[])?.len(), 1);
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
