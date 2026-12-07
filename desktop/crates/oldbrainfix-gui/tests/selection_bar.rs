//! The bar for the cards selected on the desktop (obf-1205): with two or
//! more selected the list's band ends in a row that says how many, with
//! Select all, which takes the cards shown after the search, Stop
//! selecting, and what a selected card's right-click does to all of
//! them; in the trash Restore alone. A selected card's menu names how
//! many its entries act on; one card selected shows no bar.

// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use std::collections::HashMap;
use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, Utc};
use egui::Modifiers;
use egui::accesskit::Role;
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::{Importance, Notes, OwnProfile, Routines, SigningKey, Store};
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

const MILK: &str = "Buy milk";
const PLUMBER: &str = "Call the plumber";
const ROSES: &str = "Water the roses";
const CAT: &str = "Feed the cat";

/// Four Unsorted Notes on a clock that moves a second per read; three
/// of them have "the" in them.
fn store() -> Result<Store, Box<dyn std::error::Error>> {
    let start = DateTime::parse_from_rfc3339("2026-03-01T09:00:00Z")?.with_timezone(&Utc);
    let ticks = Arc::new(AtomicI64::new(0));
    let clock = Box::new(move || start + Duration::seconds(ticks.fetch_add(1, Ordering::SeqCst)));
    let store = Store::in_memory(clock, || Ok(SigningKey::from_seed([5; 32])))?;
    OwnProfile::new(&store).apply_defaults("Ann", None)?;
    let notes = Notes::new(&store);
    for text in [MILK, PLUMBER, ROSES, CAT] {
        notes.capture(text, None, None)?;
    }
    Ok(store)
}

fn harness(store: Store, selection: Selection) -> Harness<'static, App> {
    let mut app = App::new(store, "en");
    app.select(selection);
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 900.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    harness.run();
    harness
}

/// Lets egui's time for a double-click run out, so the next click is a
/// click of its own.
fn pause(harness: &mut Harness<'_, App>) {
    harness.run_steps(50);
}

/// The card of the Note `text`.
fn card<'a>(harness: &'a Harness<'_, App>, text: &'a str) -> egui_kittest::Node<'a> {
    harness.get_by_role_and_label(Role::Button, text)
}

/// Selects the cards of `texts`: the first clicked, the others
/// Ctrl-clicked, each after a pause.
fn select(harness: &mut Harness<'_, App>, texts: &[&str]) {
    for (i, text) in texts.iter().enumerate() {
        let modifiers = if i == 0 {
            Modifiers::NONE
        } else {
            Modifiers::COMMAND
        };
        pause(harness);
        card(harness, text).click_modifiers(modifiers);
        harness.run();
    }
}

/// Clicks the bar's button `label`.
fn press(harness: &mut Harness<'_, App>, label: &str) {
    harness.get_by_role_and_label(Role::Button, label).click();
    harness.run_steps(8);
}

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label(label).next().is_some()
}

/// The ids of the Notes by their texts, in the lists or the trash.
fn known(
    harness: &Harness<'_, App>,
) -> Result<HashMap<String, String>, Box<dyn std::error::Error>> {
    let notes = Notes::new(harness.state().store());
    Ok(notes
        .all()?
        .into_iter()
        .chain(notes.trashed()?)
        .map(|n| (n.text, n.id))
        .collect())
}

/// The Note with `text`, as the store has it now.
fn note(
    harness: &Harness<'_, App>,
    ids: &HashMap<String, String>,
    text: &str,
) -> Result<oldbrainfix_core::Note, Box<dyn std::error::Error>> {
    let id = ids.get(text).ok_or_else(|| format!("no Note {text:?}"))?;
    Ok(Notes::new(harness.state().store())
        .by_id(id)?
        .ok_or_else(|| format!("no Note {text:?}"))?)
}

fn trashed(
    harness: &Harness<'_, App>,
    ids: &HashMap<String, String>,
    text: &str,
) -> Result<bool, Box<dyn std::error::Error>> {
    Ok(note(harness, ids, text)?.is_trashed())
}

/// The texts of the cards selected, in the list's order.
fn selected(harness: &Harness<'_, App>, ids: &HashMap<String, String>) -> Vec<String> {
    harness
        .state()
        .selected_cards()
        .iter()
        .filter_map(|id| ids.iter().find(|(_, i)| *i == id))
        .map(|(text, _)| text.clone())
        .collect()
}

#[test]
fn two_cards_selected_show_the_bar_and_one_shows_none() -> TestResult {
    let mut harness = harness(store()?, Selection::All);
    select(&mut harness, &[MILK]);
    assert!(!shows(&harness, "1 selected"));
    assert!(!shows(&harness, "Stop selecting"));

    select(&mut harness, &[MILK, ROSES]);
    assert!(shows(&harness, "2 selected"));
    for label in [
        "Select all",
        "Stop selecting",
        "File into…",
        "Importance",
        "Merge into…",
        "Export as AXT file…",
        "Move to trash",
    ] {
        assert!(shows(&harness, label), "{label}");
    }
    Ok(())
}

#[test]
fn select_all_after_a_search_selects_only_the_cards_shown() -> TestResult {
    let mut harness = harness(store()?, Selection::All);
    let ids = known(&harness)?;
    // Selected before the search, whose found rows a click on a card
    // could open; both stay selected, as they are found.
    select(&mut harness, &[PLUMBER, CAT]);
    harness.state_mut().set_query("the");
    harness.run();
    assert_eq!(harness.state().shown_notes().len(), 3);
    assert!(shows(&harness, "2 selected"));
    press(&mut harness, "Select all");
    let mut all = selected(&harness, &ids);
    all.sort();
    let mut shown = [CAT, PLUMBER, ROSES];
    shown.sort();
    assert_eq!(all, shown);
    assert!(shows(&harness, "3 selected"));
    Ok(())
}

#[test]
fn move_to_trash_moves_the_cards_selected_asking_nothing() -> TestResult {
    let mut harness = harness(store()?, Selection::All);
    let ids = known(&harness)?;
    select(&mut harness, &[MILK, ROSES]);
    press(&mut harness, "Move to trash");
    assert!(trashed(&harness, &ids, MILK)?);
    assert!(trashed(&harness, &ids, ROSES)?);
    assert!(!trashed(&harness, &ids, PLUMBER)?);
    assert!(!trashed(&harness, &ids, CAT)?);
    // Asked nothing, and the selection ended with the bar.
    assert!(harness.query_by_label_contains("Delete this").is_none());
    assert!(harness.state().selected_cards().is_empty());
    assert!(!shows(&harness, "Stop selecting"));

    // One Ctrl+Z brings both back, as from the card's menu.
    pause(&mut harness);
    harness.key_press_modifiers(Modifiers::COMMAND, egui::Key::Z);
    harness.run();
    assert!(!trashed(&harness, &ids, MILK)?);
    assert!(!trashed(&harness, &ids, ROSES)?);
    Ok(())
}

#[test]
fn importance_sets_it_on_the_cards_selected() -> TestResult {
    let mut harness = harness(store()?, Selection::All);
    let ids = known(&harness)?;
    select(&mut harness, &[MILK, CAT]);
    press(&mut harness, "Importance");
    harness.get_by_label("Important").click();
    harness.run_steps(8);
    for text in [MILK, CAT] {
        assert_eq!(
            note(&harness, &ids, text)?.importance,
            Importance::Important
        );
    }
    assert_eq!(note(&harness, &ids, ROSES)?.importance, Importance::Normal);
    assert!(harness.state().selected_cards().is_empty());
    Ok(())
}

#[test]
fn stop_selecting_drops_the_selection() -> TestResult {
    let mut harness = harness(store()?, Selection::All);
    select(&mut harness, &[MILK, ROSES, CAT]);
    assert!(shows(&harness, "3 selected"));
    press(&mut harness, "Stop selecting");
    assert!(harness.state().selected_cards().is_empty());
    assert!(!shows(&harness, "3 selected"));
    Ok(())
}

#[test]
fn a_selected_cards_menu_names_how_many_it_acts_on() -> TestResult {
    let mut harness = harness(store()?, Selection::All);
    select(&mut harness, &[MILK, PLUMBER]);
    pause(&mut harness);
    card(&harness, PLUMBER).click_secondary();
    harness.run();
    harness
        .query_all_by_label("Tidy")
        .next_back()
        .ok_or("Tidy in the card's menu")?
        .click();
    harness.run();
    assert!(shows(&harness, "Move 2 Notes to trash"));
    assert!(shows(&harness, "Merge 2 Notes into…"));
    harness.key_press(egui::Key::Escape);
    harness.run();

    // A card outside the selection acts on itself alone.
    pause(&mut harness);
    card(&harness, ROSES).click_secondary();
    harness.run();
    harness
        .query_all_by_label("Tidy")
        .next_back()
        .ok_or("Tidy in the card's menu")?
        .click();
    harness.run();
    assert!(!shows(&harness, "Move 2 Notes to trash"));
    Ok(())
}

#[test]
fn the_trash_bar_offers_restore_alone() -> TestResult {
    let store = store()?;
    let routines = Routines::new(&store);
    for note in Notes::new(&store).all()? {
        routines.trash_note(&note.id)?;
    }
    let mut harness = harness(store, Selection::Trash);
    let ids = known(&harness)?;
    select(&mut harness, &[MILK, PLUMBER]);
    assert!(shows(&harness, "2 selected"));
    assert!(shows(&harness, "Select all"));
    assert!(shows(&harness, "Stop selecting"));
    for label in [
        "File into…",
        "Importance",
        "Merge into…",
        "Export as AXT file…",
        "Move to trash",
    ] {
        assert!(!shows(&harness, label), "{label}");
    }
    press(&mut harness, "Restore");
    assert!(!trashed(&harness, &ids, MILK)?);
    assert!(!trashed(&harness, &ids, PLUMBER)?);
    assert!(trashed(&harness, &ids, ROSES)?);
    assert!(trashed(&harness, &ids, CAT)?);
    Ok(())
}
