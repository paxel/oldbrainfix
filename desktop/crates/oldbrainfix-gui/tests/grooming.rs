//! Grooming on the desktop (obf-1209, ADR 0067): the sidebar's place
//! above the Trash searches only once it shows, beside the window on a
//! connection of its own, saying "Searching…" meanwhile, and stops once
//! it is left; then each group shows what Do it does, its Notes, Later
//! and Do it. Do it keeps one of the duplicates and moves the others to
//! the Trash, moves the junk to the Trash and shows an import Area;
//! Later hides a group until the place shows again; with nothing found
//! it says "Nothing to tidy up.". Older versions and conflict copies
//! (obf-1210) show as duplicates do, and Do it merges them into the
//! newest, Ctrl+Z undoing the Merge; Logins are never offered to merge
//! (obf-1216). Two Areas of one name (obf-1221) show what each holds;
//! Do it merges the second into the first, Turn round the other way,
//! never away from a help Area, and two that may not be merged offer
//! only Rename. The empty Areas and Topics (obf-1250) show a row each
//! with its box, all ticked; Do it deletes the ticked ones, keeps an
//! unticked one and is greyed with none ticked. Persons that are one
//! (obf-1282) show as a group whose Do it joins the second into the
//! first, two at a time, Cancel in Join keeping the group. Driven
//! headless by egui_kittest.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing,
    clippy::arithmetic_side_effects,
    clippy::string_slice
)]

use std::sync::atomic::{AtomicI64, AtomicUsize, Ordering};
use std::sync::mpsc::{Sender, channel};
use std::sync::{Arc, Mutex};
use std::time::Duration;

use chrono::{DateTime, Utc};
use egui::accesskit::Role;
use egui::{Key, Modifiers};
use egui_kittest::kittest::{NodeT, Queryable};
use egui_kittest::{Harness, Node};
use oldbrainfix_core::logins::Logins;
use oldbrainfix_core::places::keys;
use oldbrainfix_core::{
    DeviceSettings, GroomingSection, ImportFile, Imports, Notes, Places, SigningKey, Store,
    parse_time,
};
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

const LICENSE: &str = "License ABC-123";
const KEEP_HOUSEHOLD: &str = "Keep the one in Household and move 1 to the Trash";
const NOTHING: &str = "Nothing to tidy up.";
const SEARCHING: &str = "Searching…";
const PUT_OFF: &str =
    "Nothing else for now. What you put off with Later shows again when you next open Grooming.";
const GARDEN: &str = "Garden plan";
const SHORTER: &str = "Garden plan\nTomatoes by the wall\nBeans along the fence\nHerbs";
const LONGER: &str =
    "Garden plan\nTomatoes by the wall\nBeans along the fence\nHerbs\nWater at seven";
const MERGE_OLDER: &str = "Merge 1 older version into the newest one \
     (one holds at least 80 % of the lines of another)";

/// A store whose clock starts on 3 November 2026 and moves a second
/// further at each reading, so the Note captured first is the oldest.
fn store() -> Result<Store, Box<dyn std::error::Error>> {
    let start = parse_time("2026-11-03T08:00:00.000Z")?;
    let ticks = AtomicI64::new(0);
    let clock = move || start + chrono::Duration::seconds(ticks.fetch_add(1, Ordering::SeqCst));
    let store = Store::in_memory(Box::new(clock), || Ok(SigningKey::from_seed([9; 32])))?;
    // Every section ticked, but in the test of the ticks (obf-1271).
    DeviceSettings::new(&store)
        .set_grooming_sections(&GroomingSection::ALL.into_iter().collect())?;
    Ok(store)
}

/// The license's text in the Household and, captured later, in Work:
/// the ids of the older and the newer.
fn duplicates(store: &Store) -> Result<(String, String), Box<dyn std::error::Error>> {
    let places = Places::new(store);
    let household = places.add_area("Household")?;
    let work = places.add_area("Work")?;
    let notes = Notes::new(store);
    let old = notes.capture(LICENSE, Some(&household.id), None)?;
    let new = notes.capture(LICENSE, Some(&work.id), None)?;
    Ok((old.id, new.id))
}

/// The days of the window are those of UTC.
fn utc(at: DateTime<Utc>) -> chrono::NaiveDateTime {
    at.naive_utc()
}

/// The app on `store`, showing Grooming from the start.
fn app(store: Store) -> App {
    let mut app = App::new(store, "en");
    app.set_wall_clock(Arc::new(utc));
    app.select(Selection::Grooming);
    app
}

fn window(app: App) -> Harness<'static, App> {
    Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 900.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        )
}

/// The window on `store`, its search run at once, without an opener.
fn shown(store: Store) -> Harness<'static, App> {
    let mut harness = window(app(store));
    harness.run();
    harness
}

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label(label).next().is_some()
}

/// Whether a label holds `part`.
fn shows_part(harness: &Harness<'_, App>, part: &str) -> bool {
    harness.query_all_by_label_contains(part).next().is_some()
}

/// The first button labelled `label`.
fn button<'a>(harness: &'a Harness<'_, App>, label: &'a str) -> Node<'a> {
    match harness
        .query_all_by_role_and_label(Role::Button, label)
        .next()
    {
        Some(node) => node,
        None => panic!("no button {label}"),
    }
}

fn merged(harness: &Harness<'_, App>, id: &str) -> bool {
    Notes::new(harness.state().store())
        .by_id(id)
        .unwrap()
        .expect("the Note")
        .is_merged()
}

/// The garden plan and, captured later, the same with one line more:
/// the ids of the shorter and the longer.
fn garden(store: &Store) -> Result<(String, String), Box<dyn std::error::Error>> {
    let notes = Notes::new(store);
    let shorter = notes.capture(SHORTER, None, None)?;
    let longer = notes.capture(LONGER, None, None)?;
    Ok((shorter.id, longer.id))
}

fn trashed(harness: &Harness<'_, App>, id: &str) -> bool {
    Notes::new(harness.state().store())
        .by_id(id)
        .unwrap()
        .expect("the Note")
        .is_trashed()
}

/// Steps the window, a little apart, until `done`.
fn step_until(harness: &mut Harness<'_, App>, done: impl Fn(&Harness<'_, App>) -> bool) {
    for _ in 0..400 {
        if done(harness) {
            return;
        }
        harness.step();
        std::thread::sleep(Duration::from_millis(10));
    }
    panic!("the window never got there");
}

/// The app with an opener for the search's thread that hands it the
/// window's own store only once the test lets it: what lets it, and how
/// many searches asked for a store.
fn held(store: Store) -> (App, Sender<()>, Arc<AtomicUsize>) {
    let mut app = app(store);
    let shared = app.shared_store();
    let (go, wait) = channel::<()>();
    let wait = Mutex::new(wait);
    let asked = Arc::new(AtomicUsize::new(0));
    let counted = Arc::clone(&asked);
    app.set_import_store(move || {
        counted.fetch_add(1, Ordering::SeqCst);
        // Let go, or the test is over.
        let _ = wait.lock().unwrap().recv();
        Arc::clone(&shared)
    });
    (app, go, asked)
}

#[test]
fn opening_it_says_searching_then_shows_the_groups() -> TestResult {
    let store = store()?;
    duplicates(&store)?;
    let (app, go, asked) = held(store);
    let mut harness = window(app);
    // The 30 ms look again counts as steady repainting: stepped, not run.
    harness.step();
    step_until(&mut harness, |_| asked.load(Ordering::SeqCst) == 1);
    harness.step();
    assert!(shows(&harness, SEARCHING));
    assert!(!shows(&harness, KEEP_HOUSEHOLD));
    go.send(())?;
    step_until(&mut harness, |h| shows(h, KEEP_HOUSEHOLD));
    assert!(!shows(&harness, SEARCHING));
    assert!(shows(&harness, "Do it"));
    assert!(shows(&harness, "Later"));
    Ok(())
}

#[test]
fn leaving_it_stops_the_search_and_coming_back_searches_anew() -> TestResult {
    let store = store()?;
    duplicates(&store)?;
    let (app, go, asked) = held(store);
    let mut harness = window(app);
    harness.step();
    step_until(&mut harness, |_| asked.load(Ordering::SeqCst) == 1);
    harness.step();
    assert!(shows(&harness, SEARCHING));
    button(&harness, "All Notes").click();
    harness.step();
    harness.step();
    assert_eq!(harness.state().selection(), &Selection::All);
    assert!(!shows(&harness, SEARCHING));
    // The search let go after the place was left ends with nothing,
    // and nothing of it shows.
    go.send(())?;
    for _ in 0..10 {
        harness.step();
        std::thread::sleep(Duration::from_millis(10));
    }
    assert!(!shows(&harness, KEEP_HOUSEHOLD));
    // Back, it searches again.
    go.send(())?;
    // Its button on the Dashboard (obf-1278).
    button(&harness, "Dashboard").click();
    harness.run();
    button(&harness, "Grooming").click();
    step_until(&mut harness, |h| shows(h, KEEP_HOUSEHOLD));
    assert_eq!(asked.load(Ordering::SeqCst), 2);
    Ok(())
}

#[test]
fn do_it_keeps_the_oldest_duplicate_and_moves_the_other_to_the_trash() -> TestResult {
    let store = store()?;
    let (old, new) = duplicates(&store)?;
    let mut harness = shown(store);
    assert!(shows(&harness, KEEP_HOUSEHOLD));
    // Both Notes with their places; the one kept says so.
    assert_eq!(
        harness
            .query_all_by_role_and_label(Role::Button, LICENSE)
            .count(),
        2
    );
    assert!(shows(&harness, "Household · Tue, 11/3/2026 · Kept"));
    assert!(shows(&harness, "Work · Tue, 11/3/2026"));
    button(&harness, "Do it").click();
    harness.run();
    assert!(!trashed(&harness, &old));
    assert!(trashed(&harness, &new));
    assert_eq!(harness.state().notice(), Some("1 Note moved to the Trash."));
    assert!(!shows(&harness, KEEP_HOUSEHOLD));
    assert!(shows(&harness, NOTHING));
    // Ctrl+Z brings it back, and the top no longer says it went.
    harness.key_press_modifiers(Modifiers::COMMAND, Key::Z);
    harness.run();
    assert!(!trashed(&harness, &new));
    assert_eq!(harness.state().notice(), None);
    Ok(())
}

#[test]
fn later_hides_the_group_until_grooming_shows_again() -> TestResult {
    let store = store()?;
    let (old, new) = duplicates(&store)?;
    let mut harness = shown(store);
    button(&harness, "Later").click();
    harness.run();
    assert!(!shows(&harness, KEEP_HOUSEHOLD));
    assert!(!trashed(&harness, &old));
    assert!(!trashed(&harness, &new));
    // Put off, it is not "nothing to tidy up".
    assert!(!shows(&harness, NOTHING));
    assert!(shows(&harness, PUT_OFF));
    button(&harness, "Dashboard").click();
    harness.run();
    button(&harness, "Grooming").click();
    harness.run();
    assert!(shows(&harness, KEEP_HOUSEHOLD));
    Ok(())
}

/// After Do it or Later the page goes to the top of the next group, at
/// once (obf-1273).
#[test]
fn do_it_or_later_goes_to_the_top_of_the_next_group() -> TestResult {
    let store = store()?;
    let notes = Notes::new(&store);
    for i in 0..16 {
        for _ in 0..2 {
            notes.capture(&format!("Passport number {i}\nIn the drawer"), None, None)?;
        }
    }
    let mut harness = shown(store);
    let top_of = |harness: &Harness<'_, App>, i: usize| {
        harness
            .query_all_by_label_contains(&format!("Passport number {i}"))
            .map(|node| node.rect().top())
            .fold(f32::MAX, f32::min)
    };
    let chips = harness.get_by_label("Empty places").rect().bottom();
    // The first button labelled `label` on screen, under the chips.
    let first_shown = |harness: &Harness<'_, App>, label: &str| {
        harness
            .query_all_by_role_and_label(Role::Button, label)
            .map(|node| node.rect().top())
            .filter(|&top| top > chips)
            .fold(f32::MAX, f32::min)
    };
    // Later on the second group: the third comes to the top, not only
    // up to where the second was.
    let second = first_shown(&harness, "Later") + 1.0;
    harness
        .query_all_by_role_and_label(Role::Button, "Later")
        .find(|node| node.rect().top() > second)
        .expect("a second Later")
        .click();
    harness.run();
    let next = top_of(&harness, 2);
    assert!(next > chips && next < chips + 120.0, "{next} under {chips}");

    // Do it on the group on top: the next one takes its place.
    let first = first_shown(&harness, "Do it");
    harness
        .query_all_by_role_and_label(Role::Button, "Do it")
        .find(|node| node.rect().top() == first)
        .expect("a Do it on top")
        .click();
    harness.run();
    let next = top_of(&harness, 3);
    assert!(next > chips && next < chips + 120.0, "{next} under {chips}");
    Ok(())
}

/// Only Same content is ticked at first; a chip at the top ticks or
/// unticks a section, kept on this Device, and the place searches again
/// (obf-1271).
#[test]
fn a_section_chip_searches_again_and_is_kept_on_this_device() -> TestResult {
    let store = store()?;
    DeviceSettings::new(&store)
        .set_grooming_sections(&[GroomingSection::Duplicates].into_iter().collect())?;
    duplicates(&store)?;
    Notes::new(&store).capture("", None, None)?;
    let mut harness = shown(store);
    assert!(shows(&harness, KEEP_HOUSEHOLD));
    assert!(!shows_part(&harness, "empty Note"));

    harness.get_by_label("Junk").click();
    harness.run();
    assert!(shows(&harness, KEEP_HOUSEHOLD));
    assert!(shows_part(&harness, "empty Note"));

    harness.get_by_label("Same content").click();
    harness.run();
    assert!(!shows(&harness, KEEP_HOUSEHOLD));
    assert!(shows_part(&harness, "empty Note"));
    let kept = DeviceSettings::new(harness.state().store()).grooming_sections()?;
    assert_eq!(kept, [GroomingSection::Junk].into_iter().collect());
    Ok(())
}

#[test]
fn do_it_moves_the_empty_notes_to_the_trash() -> TestResult {
    let store = store()?;
    let notes = Notes::new(&store);
    let first = notes.capture("", None, None)?.id;
    let second = notes.capture(" \n ", None, None)?.id;
    notes.capture("Call the bank", None, None)?;
    let mut harness = shown(store);
    assert!(shows(&harness, "Move 2 empty Notes to the Trash"));
    assert_eq!(
        harness
            .query_all_by_role_and_label(Role::Button, "Empty Note")
            .count(),
        2
    );
    button(&harness, "Do it").click();
    harness.run();
    assert!(trashed(&harness, &first));
    assert!(trashed(&harness, &second));
    assert_eq!(
        harness.state().notice(),
        Some("2 Notes moved to the Trash.")
    );
    assert!(shows(&harness, NOTHING));
    Ok(())
}

#[test]
fn do_it_on_an_import_area_shows_the_area_and_moves_nothing() -> TestResult {
    let store = store()?;
    let file = |name: &str, text: &str| ImportFile {
        name: name.to_string(),
        modified: None,
        bytes: text.as_bytes().to_vec(),
    };
    let summary = Imports::new(&store).folder(
        "From Notes",
        &[file("a.txt", "Alpha"), file("b.txt", "Beta")],
    )?;
    let area = summary.area_id.ok_or("no Area")?;
    let mut harness = shown(store);
    let said = "From Notes: 2 Notes since 3 Nov. Do it opens the Area to file them.";
    assert!(shows(&harness, said));
    button(&harness, "Do it").click();
    harness.run();
    assert_eq!(harness.state().selection(), &Selection::Place(area.clone()));
    let inside = Notes::new(harness.state().store()).inside(&area)?;
    assert_eq!(inside.len(), 2);
    assert_eq!(harness.state().notice(), None);
    Ok(())
}

#[test]
fn a_click_on_a_note_of_a_group_opens_it() -> TestResult {
    let store = store()?;
    let (old, _) = duplicates(&store)?;
    let mut harness = shown(store);
    button(&harness, LICENSE).click();
    harness.run();
    assert_eq!(harness.state().selected_note(), Some(old.as_str()));
    assert_eq!(harness.state().selection(), &Selection::Grooming);
    Ok(())
}

#[test]
fn with_nothing_found_it_says_nothing_to_tidy_up() -> TestResult {
    let store = store()?;
    Notes::new(&store).capture("Call the bank", None, None)?;
    let harness = shown(store);
    assert!(shows(&harness, NOTHING));
    assert!(!shows(&harness, "Do it"));
    Ok(())
}

#[test]
fn do_it_merges_a_shorter_copy_into_the_newer_note() -> TestResult {
    let store = store()?;
    let (shorter, longer) = garden(&store)?;
    let mut harness = shown(store);
    assert!(shows(&harness, MERGE_OLDER));
    // Both Notes, a row reading its whole text; the newer one, which
    // takes the other in, says so.
    assert!(shows_part(&harness, GARDEN));
    assert!(shows_part(&harness, "Water at seven"));
    assert!(shows(&harness, "Unsorted · Tue, 11/3/2026 · Kept"));
    button(&harness, "Do it").click();
    harness.run();
    // The shorter one is a Section of the newer and leaves the lists.
    assert!(merged(&harness, &shorter));
    assert!(!merged(&harness, &longer));
    let sections = Notes::new(harness.state().store()).sections(&longer)?;
    assert!(sections.iter().any(|s| s.id == shorter));
    assert_eq!(
        harness.state().notice(),
        Some("1 Note merged into \u{201c}Garden plan\u{201d}.")
    );
    assert!(!shows(&harness, MERGE_OLDER));
    assert!(shows(&harness, NOTHING));
    // Ctrl+Z undoes the Merge, and the top no longer says it was done.
    harness.key_press_modifiers(Modifiers::COMMAND, Key::Z);
    harness.run();
    assert!(!merged(&harness, &shorter));
    assert_eq!(harness.state().notice(), None);
    Ok(())
}

#[test]
fn a_conflicted_copy_is_offered_to_merge_into_the_newest() -> TestResult {
    let store = store()?;
    let notes = Notes::new(&store);
    let plan = notes.capture("Plan\nCall the roofer", None, None)?.id;
    let copy = notes
        .capture(
            "Plan (conflicted copy)\nCall the roofer on Monday",
            None,
            None,
        )?
        .id;
    let mut harness = shown(store);
    assert!(shows(
        &harness,
        "Merge 1 older version into the newest one (one is named as a copy of another)"
    ));
    assert!(shows_part(&harness, "Call the roofer"));
    assert!(shows_part(&harness, "Plan (conflicted copy)"));
    button(&harness, "Do it").click();
    harness.run();
    assert!(merged(&harness, &plan));
    assert!(!merged(&harness, &copy));
    assert_eq!(
        harness.state().notice(),
        Some("1 Note merged into \u{201c}Plan (conflicted copy)\u{201d}.")
    );
    Ok(())
}

/// Logins are never offered to merge, though they share a username and
/// a site (obf-1216).
#[test]
fn two_logins_of_one_username_for_one_site_are_never_offered() -> TestResult {
    let store = store()?;
    let notes = Notes::new(&store);
    let logins = Logins::new(&store);
    let login = |name: &str, address: &str| -> Result<String, Box<dyn std::error::Error>> {
        let id = notes.capture(name, None, None)?.id;
        logins.make(&id)?;
        logins.set_username(&id, Some("ada"))?;
        logins.set_password(&id, Some(&format!("pass {name}")))?;
        logins.set_addresses(&id, &[address])?;
        Ok(id)
    };
    login("Bank", "https://www.bank.example/login")?;
    login("Bank 2", "bank.example")?;
    let harness = shown(store);
    assert!(!shows_part(&harness, "about the same subject"));
    assert!(shows(&harness, "Nothing to tidy up."));
    Ok(())
}

#[test]
fn later_hides_a_group_of_older_versions_and_merges_nothing() -> TestResult {
    let store = store()?;
    let (shorter, longer) = garden(&store)?;
    let mut harness = shown(store);
    button(&harness, "Later").click();
    harness.run();
    assert!(!shows(&harness, MERGE_OLDER));
    assert!(shows(&harness, PUT_OFF));
    assert!(!merged(&harness, &shorter));
    assert!(!merged(&harness, &longer));
    assert_eq!(harness.state().notice(), None);
    Ok(())
}

/// Writes the Area `name` past the check that refuses a name taken, as
/// it may arrive by sync. Its id.
fn arrived_area(store: &Store, name: &str) -> Result<String, Box<dyn std::error::Error>> {
    Ok(store.batch(|| {
        let id = format!("area:{}", store.new_id()?);
        store.append(&id, keys::TYPE, Some(keys::TYPE_AREA), None)?;
        store.append(&id, keys::NAME, Some(name), None)?;
        Ok(id)
    })?)
}

/// "Garden" with one Note and, written later, "garden" with two, one of
/// them in its Topic, so that neither is empty: the ids of the two.
fn two_gardens(store: &Store) -> Result<(String, String), Box<dyn std::error::Error>> {
    let places = Places::new(store);
    let notes = Notes::new(store);
    let garden = places.add_area("Garden")?.id;
    notes.capture("Sow the beans", Some(&garden), None)?;
    let arrived = arrived_area(store, "garden")?;
    let beds = places.add_topic(&arrived, "Beds")?;
    notes.capture("Cut the hedge", Some(&arrived), None)?;
    notes.capture("Mend the fence", Some(&beds.id), None)?;
    Ok((garden, arrived))
}

fn area_is(harness: &Harness<'_, App>, id: &str) -> bool {
    Places::new(harness.state().store())
        .area_by_id(id)
        .unwrap()
        .is_some()
}

#[test]
fn two_areas_of_one_name_show_what_each_holds_and_do_it_merges_the_second() -> TestResult {
    let store = store()?;
    let (garden, arrived) = two_gardens(&store)?;
    let mut harness = shown(store);
    assert!(shows(&harness, "Two Areas named Garden"));
    assert!(shows_part(
        &harness,
        "Do it merges the second Area into the first"
    ));
    assert!(shows(&harness, "The first Area: 1 Note, no Topic"));
    assert!(shows(&harness, "The second Area: 2 Notes, 1 Topic"));
    assert!(shows(&harness, "Rename the second"));
    assert!(shows(&harness, "Turn round"));
    button(&harness, "Do it").click();
    harness.run();
    assert!(area_is(&harness, &garden));
    assert!(!area_is(&harness, &arrived));
    let places = Places::new(harness.state().store());
    assert_eq!(places.topics(&garden)?.len(), 1);
    assert_eq!(
        Notes::new(harness.state().store()).count_inside(&garden)?,
        3
    );
    // The group gone says it; nothing at the top, and no Undo.
    assert_eq!(harness.state().notice(), None);
    assert!(shows(&harness, NOTHING));
    Ok(())
}

#[test]
fn turn_round_merges_the_first_into_the_second() -> TestResult {
    let store = store()?;
    let (garden, arrived) = two_gardens(&store)?;
    let mut harness = shown(store);
    button(&harness, "Turn round").click();
    harness.run();
    assert!(shows(&harness, "Two Areas named garden"));
    assert!(shows(&harness, "The first Area: 2 Notes, 1 Topic"));
    assert!(shows(&harness, "The second Area: 1 Note, no Topic"));
    button(&harness, "Do it").click();
    harness.run();
    assert!(!area_is(&harness, &garden));
    assert!(area_is(&harness, &arrived));
    assert_eq!(
        Notes::new(harness.state().store()).count_inside(&arrived)?,
        3
    );
    assert!(shows(&harness, NOTHING));
    Ok(())
}

#[test]
fn two_areas_that_may_not_be_merged_offer_only_rename() -> TestResult {
    let store = store()?;
    let club = Places::new(&store).add_area("Club")?.id;
    let arrived = arrived_area(&store, "CLUB")?;
    // Neither empty, so only the two show.
    let notes = Notes::new(&store);
    notes.capture("Pay the fee", Some(&club), None)?;
    notes.capture("Bring the shirts", Some(&arrived), None)?;
    // Shared and not shared: not alike.
    store.share(&club)?;
    let mut harness = shown(store);
    assert!(shows(&harness, "Two Areas named Club"));
    assert!(shows_part(&harness, "These two cannot be merged here"));
    assert!(!shows(&harness, "Do it"));
    assert!(!shows(&harness, "Turn round"));
    button(&harness, "Rename the second").click();
    harness.run();
    harness.key_press_modifiers(Modifiers::COMMAND, Key::A);
    harness.key_press(Key::Backspace);
    harness.run();
    harness
        .get_by(|n| n.is_focused())
        .type_text("Club at school");
    harness.run();
    match harness
        .query_all_by_role_and_label(Role::Button, "Save")
        .next_back()
    {
        Some(save) => save.click_accesskit(),
        None => panic!("no Save"),
    }
    harness.run();
    let renamed = Places::new(harness.state().store()).area_by_id(&arrived)?;
    assert_eq!(renamed.map(|a| a.name).as_deref(), Some("Club at school"));
    // Renamed apart, the group goes.
    assert!(!shows(&harness, "Two Areas named Club"));
    assert!(shows(&harness, NOTHING));
    Ok(())
}

#[test]
fn a_help_area_kept_is_never_turned_round() -> TestResult {
    let store = store()?;
    let own = Places::new(&store).add_area("Old Brain Fix")?.id;
    // Not empty, so the Do it is the two's.
    Notes::new(&store).capture("Read the guide", Some(&own), None)?;
    let help = "area:help-someone";
    store.append(help, keys::TYPE, Some(keys::TYPE_AREA), None)?;
    store.append(help, keys::NAME, Some("Old Brain Fix"), None)?;
    let harness = shown(store);
    assert!(shows(&harness, "Two Areas named Old Brain Fix"));
    assert!(shows(&harness, "Do it"));
    assert!(!shows(&harness, "Turn round"));
    Ok(())
}

const EMPTY_THREE: &str = "3 empty Areas and Topics";
const EMPTY_PROPOSAL: &str = "Do it deletes the ticked ones. A Note in the trash stays there.";

/// Health, empty, with its empty Doctor; the Household with a Note and
/// its empty Garden: the ids of Health, Doctor and Garden.
fn empty_places(store: &Store) -> Result<[String; 3], Box<dyn std::error::Error>> {
    let places = Places::new(store);
    let health = places.add_area("Health")?.id;
    let doctor = places.add_topic(&health, "Doctor")?.id;
    let household = places.add_area("Household")?.id;
    let garden = places.add_topic(&household, "Garden")?.id;
    Notes::new(store).capture("Fix the tap", Some(&household), None)?;
    Ok([health, doctor, garden])
}

/// The box of the empty place `name`.
fn tick_box<'a>(harness: &'a Harness<'_, App>, name: &'a str) -> Node<'a> {
    match harness
        .query_all_by_role_and_label(Role::CheckBox, name)
        .next()
    {
        Some(node) => node,
        None => panic!("no box {name}"),
    }
}

const DELETE_TWO: &str = "Delete 2 empty Areas and Topics?";
const CANNOT_UNDO: &str = "This cannot be undone.";

/// Answers the question Do it asks with `answer`, a screen reader's
/// click, as the question lies over the window.
fn answer(harness: &mut Harness<'_, App>, answer: &str) {
    match harness
        .query_all_by_role_and_label(Role::Button, answer)
        .next_back()
    {
        Some(node) => node.click_accesskit(),
        None => panic!("no {answer}"),
    }
    harness.run();
}

fn place_is(harness: &Harness<'_, App>, id: &str) -> bool {
    let places = Places::new(harness.state().store());
    places.area_by_id(id).unwrap().is_some() || places.topic_by_id(id).unwrap().is_some()
}

#[test]
fn empty_areas_and_topics_show_ticked_and_do_it_deletes_them() -> TestResult {
    let store = store()?;
    let [health, doctor, garden] = empty_places(&store)?;
    let mut harness = shown(store);
    // Health with Doctor as one row, Doctor going with it; Garden named
    // with its Area.
    assert!(shows(&harness, "2 empty Areas and Topics"));
    assert!(shows(&harness, EMPTY_PROPOSAL));
    assert!(shows(&harness, "Its Topics are deleted with it."));
    for name in ["Health", "Household / Garden"] {
        let node = tick_box(&harness, name);
        assert_eq!(
            node.accesskit_node().toggled(),
            Some(egui::accesskit::Toggled::True)
        );
    }
    assert!(
        harness
            .query_all_by_role_and_label(Role::CheckBox, "Health / Doctor")
            .next()
            .is_none()
    );
    button(&harness, "Do it").click();
    harness.run();
    // Asked once first, as it cannot be undone.
    assert!(shows(&harness, DELETE_TWO));
    assert!(shows(&harness, CANNOT_UNDO));
    assert!(place_is(&harness, &health));
    answer(&mut harness, "Delete");
    assert!(!shows(&harness, DELETE_TWO));
    assert!(!place_is(&harness, &health));
    assert!(!place_is(&harness, &doctor));
    assert!(!place_is(&harness, &garden));
    // The group goes; nothing at the top, and no Undo.
    assert!(!shows(&harness, "2 empty Areas and Topics"));
    assert_eq!(harness.state().notice(), None);
    assert!(shows(&harness, NOTHING));
    Ok(())
}

#[test]
fn an_unticked_empty_place_survives_do_it() -> TestResult {
    let store = store()?;
    let [health, doctor, garden] = empty_places(&store)?;
    let mut harness = shown(store);
    tick_box(&harness, "Health").click();
    harness.run();
    assert_eq!(
        tick_box(&harness, "Health").accesskit_node().toggled(),
        Some(egui::accesskit::Toggled::False)
    );
    // The box only ticks: Grooming still shows.
    assert_eq!(harness.state().selection(), &Selection::Grooming);
    button(&harness, "Do it").click();
    harness.run();
    assert!(shows(&harness, "Delete 1 empty Area or Topic?"));
    answer(&mut harness, "Delete");
    assert!(place_is(&harness, &health));
    assert!(place_is(&harness, &doctor));
    assert!(!place_is(&harness, &garden));
    assert!(shows(&harness, NOTHING));
    Ok(())
}

#[test]
fn do_it_is_greyed_with_nothing_ticked() -> TestResult {
    let store = store()?;
    let [health, _, garden] = empty_places(&store)?;
    let mut harness = shown(store);
    for name in ["Health", "Household / Garden"] {
        tick_box(&harness, name).click();
        harness.run();
    }
    assert!(button(&harness, "Do it").accesskit_node().is_disabled());
    button(&harness, "Do it").click();
    harness.run();
    assert!(!shows_part(&harness, "empty Area or Topic?"));
    assert!(place_is(&harness, &health));
    assert!(place_is(&harness, &garden));
    assert!(shows(&harness, "2 empty Areas and Topics"));
    // Ticked again, it may be done.
    tick_box(&harness, "Health").click();
    harness.run();
    assert!(!button(&harness, "Do it").accesskit_node().is_disabled());
    Ok(())
}

#[test]
fn later_hides_the_empty_places_and_deletes_nothing() -> TestResult {
    let store = store()?;
    let [health, doctor, garden] = empty_places(&store)?;
    let mut harness = shown(store);
    button(&harness, "Later").click();
    harness.run();
    assert!(!shows(&harness, "2 empty Areas and Topics"));
    assert!(shows(&harness, PUT_OFF));
    for id in [&health, &doctor, &garden] {
        assert!(place_is(&harness, id));
    }
    Ok(())
}

#[test]
fn a_click_on_an_empty_places_name_shows_it() -> TestResult {
    let store = store()?;
    let [_, _, garden] = empty_places(&store)?;
    let mut harness = shown(store);
    button(&harness, "Household / Garden").click();
    harness.run();
    assert_eq!(harness.state().selection(), &Selection::Place(garden));
    Ok(())
}

#[test]
fn an_empty_area_merged_away_leaves_the_empty_places() -> TestResult {
    let store = store()?;
    let [health, ..] = empty_places(&store)?;
    let arrived = arrived_area(&store, "health")?;
    let mut harness = shown(store);
    assert!(shows(&harness, EMPTY_THREE));
    // The two Healths merged, the second's row goes with it.
    button(&harness, "Do it").click();
    harness.run();
    assert!(place_is(&harness, &health));
    assert!(!place_is(&harness, &arrived));
    assert!(shows(&harness, "2 empty Areas and Topics"));
    Ok(())
}

#[test]
fn an_empty_area_deleted_takes_its_group_of_one_name_with_it() -> TestResult {
    let store = store()?;
    let [health, ..] = empty_places(&store)?;
    let arrived = arrived_area(&store, "health")?;
    let mut harness = shown(store);
    assert!(shows(&harness, "Two Areas named Health"));
    // The empty places' Do it, the last.
    match harness
        .query_all_by_role_and_label(Role::Button, "Do it")
        .next_back()
    {
        Some(doit) => doit.click(),
        None => panic!("no Do it"),
    }
    harness.run();
    answer(&mut harness, "Delete");
    assert!(!place_is(&harness, &health));
    assert!(!place_is(&harness, &arrived));
    assert!(!shows(&harness, "Two Areas named Health"));
    assert!(shows(&harness, NOTHING));
    Ok(())
}

#[test]
fn cancel_keeps_the_empty_places_and_their_ticks() -> TestResult {
    let store = store()?;
    let [health, doctor, garden] = empty_places(&store)?;
    let mut harness = shown(store);
    tick_box(&harness, "Household / Garden").click();
    harness.run();
    button(&harness, "Do it").click();
    harness.run();
    assert!(shows(&harness, "Delete 1 empty Area or Topic?"));
    answer(&mut harness, "Cancel");
    assert!(!shows(&harness, "Delete 1 empty Area or Topic?"));
    for id in [&health, &doctor, &garden] {
        assert!(place_is(&harness, id));
    }
    // The group stays as it was, Garden still unticked.
    assert!(shows(&harness, "2 empty Areas and Topics"));
    assert_eq!(
        tick_box(&harness, "Household / Garden")
            .accesskit_node()
            .toggled(),
        Some(egui::accesskit::Toggled::False)
    );
    assert_eq!(
        tick_box(&harness, "Health").accesskit_node().toggled(),
        Some(egui::accesskit::Toggled::True)
    );
    Ok(())
}

/// Three Persons "Ben Weber" of one phone number (obf-1282): of Acme, of
/// Beta, and of Acme with an email address; their ids.
fn three_bens(store: &Store) -> Result<[String; 3], Box<dyn std::error::Error>> {
    use oldbrainfix_core::person_notes::{PersonEmail, PersonNotes, PersonPhone, keys as person};
    let persons = PersonNotes::new(store);
    let mut ids = Vec::new();
    for (company, email) in [
        ("Acme", None),
        ("Beta", None),
        ("Acme", Some("ben@example.org")),
    ] {
        let id = persons.add("Ben Weber", None)?;
        persons.set_phones(
            &id,
            &[PersonPhone {
                label: String::new(),
                number: "0171 5550199".to_string(),
            }],
        )?;
        let emails: Vec<PersonEmail> = email
            .map(|address| PersonEmail {
                label: String::new(),
                address: address.to_string(),
            })
            .into_iter()
            .collect();
        persons.set_emails(&id, &emails)?;
        persons.set_text(&id, person::COMPANY, Some(company))?;
        ids.push(id);
    }
    Ok([ids[0].clone(), ids[1].clone(), ids[2].clone()])
}

#[test]
fn persons_that_are_one_are_joined_two_at_a_time_by_do_it() -> TestResult {
    const THREE: &str = "Join the second Person into the first, then the others one at a \
         time: same name, and a phone number or email address in common or none at all";
    const TWO: &str = "Join the second Person into the first: same name, and a phone \
         number or email address in common or none at all";
    let store = store()?;
    let [kept, second, third] = three_bens(&store)?;
    let mut harness = shown(store);
    assert!(shows(&harness, THREE));
    assert_eq!(
        harness
            .query_all_by_role_and_label(Role::Button, "Ben Weber")
            .count(),
        3
    );
    // Cancel in the Join dialog joins nothing and keeps the group.
    button(&harness, "Do it").click();
    harness.run();
    button(&harness, "Cancel").click();
    harness.run();
    assert!(!trashed(&harness, &second));
    assert!(shows(&harness, THREE));
    // Join: the second goes, the group keeps the other two.
    button(&harness, "Do it").click();
    harness.run();
    button(&harness, "Join").click();
    harness.run();
    assert!(trashed(&harness, &second));
    assert_eq!(harness.state().notice(), Some("Persons joined"));
    assert!(shows(&harness, TWO));
    // The last two differ in no field now: joined at once, and the
    // group goes.
    button(&harness, "Do it").click();
    harness.run();
    assert!(trashed(&harness, &third));
    assert!(!trashed(&harness, &kept));
    assert!(shows(&harness, NOTHING));
    Ok(())
}
