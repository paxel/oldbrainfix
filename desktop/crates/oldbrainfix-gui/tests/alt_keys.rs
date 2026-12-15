//! Every desktop button from the keyboard (obf-1303, UI laws "Desktop ▸
//! Menu bar and keys"): Tab reaches a dialog's buttons and Enter presses
//! the one with the focus; Enter with nothing focused runs the main
//! action, never a destructive one; Esc is Cancel; Alt and a letter
//! press a button, the letters fixed per language for the words the
//! table names; AltGr (Ctrl+Alt) and a text field with the keyboard
//! leave them resting; no two buttons of one screen share a letter.
//! Driven headless by egui_kittest.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing,
    clippy::arithmetic_side_effects,
    clippy::string_slice
)]

use std::collections::HashMap;
use std::sync::Arc;

use chrono::Utc;
use egui::accesskit::Role;
use egui::{Key, Modifiers};
use egui_kittest::Harness;
use egui_kittest::kittest::{NodeT, Queryable};
use oldbrainfix_core::{Notes, Places, SigningKey, Store};
use oldbrainfix_gui::alt_keys;
use oldbrainfix_gui::{App, Page, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

const MILK: &str = "Buy milk";
const PLUMBER: &str = "Call the plumber";

/// A store with the Area Household, two Notes and one Note in the trash.
fn store() -> Result<Arc<Store>, Box<dyn std::error::Error>> {
    let store = Store::in_memory(Box::new(Utc::now), || Ok(SigningKey::from_seed([3; 32])))?;
    Places::new(&store).add_area("Household")?;
    let notes = Notes::new(&store);
    let gone = notes.capture("Old chore", None, None)?.id;
    notes.trash(&gone)?;
    for text in [MILK, PLUMBER] {
        notes.capture(text, None, None)?;
    }
    Ok(Arc::new(store))
}

fn window(store: &Arc<Store>, language: &str, selection: Selection) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), language);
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

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label(label).next().is_some()
}

/// Opens the question of "Empty the trash now".
fn ask_empty(harness: &mut Harness<'_, App>, label: &str) {
    harness.get_by_label(label).click();
    harness.run();
}

fn in_trash(store: &Store) -> usize {
    Notes::new(store)
        .trashed()
        .map(|t| t.len())
        .unwrap_or_default()
}

/// Clicks the sidebar's "+" for a new Area; its name field has the
/// keyboard.
fn new_area(harness: &mut Harness<'_, App>) {
    let label = harness.state().t().new_area();
    harness
        .get_by_role_and_label(Role::Button, label)
        .click_accesskit();
    harness.run();
}

/// The letters the screen on top shows, by the buttons' words.
fn letters(harness: &Harness<'_, App>) -> HashMap<String, char> {
    alt_keys::shown(&harness.ctx).into_iter().collect()
}

/// Presses Alt and `key`, as a keyboard does: Alt down, the key, Alt up.
fn alt(harness: &mut Harness<'_, App>, key: Key) {
    harness.key_press_modifiers(Modifiers::ALT, key);
    harness.run();
}

/// Fails where two buttons of the screen on top share a letter, where
/// the table fixes one letter for two different words shown together,
/// and, in a dialog (`all_fixed`), where a button's words have no
/// letter in the table.
fn unique(harness: &Harness<'_, App>, screen: &str, all_fixed: bool) {
    let t = harness.state().t();
    let shown = alt_keys::shown(&harness.ctx);
    assert!(!shown.is_empty(), "{screen}: no letters");
    let mut seen: HashMap<char, &str> = HashMap::new();
    let mut fixed: HashMap<char, &str> = HashMap::new();
    for (words, letter) in &shown {
        if let Some(other) = seen.insert(*letter, words) {
            panic!("{screen}: {other:?} and {words:?} share Alt+{letter}");
        }
        match alt_keys::fixed(t, words) {
            Some(own) => {
                if let Some(other) = fixed.insert(own, words)
                    && other != words
                {
                    panic!("{screen}: the table gives {other:?} and {words:?} Alt+{own}");
                }
            }
            None => assert!(!all_fixed, "{screen}: {words:?} is not in the table"),
        }
    }
}

#[test]
fn tab_reaches_a_dialogs_buttons_and_enter_presses_the_focused_one() -> TestResult {
    let store = store()?;
    let mut harness = window(&store, "en", Selection::Trash);
    ask_empty(&mut harness, "Empty the trash now");
    assert!(shows(&harness, "Delete for good"));
    harness.key_press(Key::Tab);
    harness.run();
    let focused = harness.get_by(|n| n.is_focused()).accesskit_node();
    assert_eq!(focused.label().as_deref(), Some("Cancel"));
    assert_eq!(focused.role(), Role::Button);
    harness.key_press(Key::Enter);
    harness.run();
    assert!(!shows(&harness, "Delete for good"), "Cancel pressed");
    assert_eq!(in_trash(&store), 1);
    Ok(())
}

#[test]
fn tab_reaches_a_button_of_the_window_and_enter_presses_it() -> TestResult {
    let store = store()?;
    let mut harness = window(&store, "en", Selection::Trash);
    let mut reached = false;
    for _ in 0..40 {
        harness.key_press(Key::Tab);
        harness.run();
        let focused = harness
            .query_by(|n| n.is_focused())
            .map(|n| n.accesskit_node().label());
        if focused.flatten().as_deref() == Some("Empty the trash now") {
            reached = true;
            break;
        }
    }
    assert!(reached, "Tab reaches Empty the trash now");
    harness.key_press(Key::Enter);
    harness.run();
    assert!(
        shows(&harness, "Delete for good"),
        "Enter opened the question"
    );
    Ok(())
}

#[test]
fn enter_never_runs_a_destructive_button_and_esc_cancels() -> TestResult {
    let store = store()?;
    let mut harness = window(&store, "en", Selection::Trash);
    ask_empty(&mut harness, "Empty the trash now");
    harness.key_press(Key::Enter);
    harness.run();
    assert!(shows(&harness, "Delete for good"), "still asking");
    assert_eq!(in_trash(&store), 1);
    harness.key_press(Key::Escape);
    harness.run();
    assert!(!shows(&harness, "Delete for good"));
    assert_eq!(in_trash(&store), 1);
    Ok(())
}

#[test]
fn enter_with_nothing_focused_runs_the_main_action() -> TestResult {
    let store = store()?;
    let mut harness = window(&store, "en", Selection::All);
    new_area(&mut harness);
    harness.get_by(|n| n.is_focused()).type_text("Garden");
    harness.run();
    // The field gives up the keyboard, as after a click beside it.
    harness.ctx.memory_mut(|m| {
        if let Some(id) = m.focused() {
            m.surrender_focus(id);
        }
    });
    harness.run();
    harness.key_press(Key::Enter);
    harness.run();
    let areas = Places::new(&store).areas()?;
    assert!(areas.iter().any(|a| a.name == "Garden"));
    Ok(())
}

#[test]
fn alt_and_a_letter_press_a_button_the_table_fixing_it() -> TestResult {
    let store = store()?;
    let mut harness = window(&store, "en", Selection::Trash);
    ask_empty(&mut harness, "Empty the trash now");
    let shown = letters(&harness);
    assert_eq!(shown.get("Cancel"), Some(&'C'));
    assert_eq!(shown.get("Delete for good"), Some(&'D'));
    alt(&mut harness, Key::C);
    assert!(!shows(&harness, "Delete for good"), "Alt+C cancels");
    assert_eq!(in_trash(&store), 1);
    ask_empty(&mut harness, "Empty the trash now");
    alt(&mut harness, Key::D);
    harness.run_steps(20);
    assert_eq!(in_trash(&store), 0, "Alt+D deletes for good");
    Ok(())
}

#[test]
fn german_letters_come_from_the_german_table() -> TestResult {
    let store = store()?;
    let mut harness = window(&store, "de", Selection::Trash);
    ask_empty(&mut harness, "Papierkorb jetzt leeren");
    let shown = letters(&harness);
    assert_eq!(shown.get("Abbrechen"), Some(&'A'));
    alt(&mut harness, Key::A);
    assert!(!shows(&harness, "Endgültig löschen"));
    Ok(())
}

#[test]
fn altgr_and_a_text_field_leave_the_letters_resting() -> TestResult {
    let store = store()?;
    let mut harness = window(&store, "en", Selection::Trash);
    ask_empty(&mut harness, "Empty the trash now");
    // AltGr arrives as Ctrl+Alt.
    harness.key_press_modifiers(Modifiers::ALT | Modifiers::CTRL, Key::C);
    harness.run();
    assert!(
        shows(&harness, "Delete for good"),
        "AltGr+C types, not presses"
    );
    // A name dialog's field has the keyboard: Alt+C does nothing.
    let mut harness = window(&store, "en", Selection::All);
    new_area(&mut harness);
    alt(&mut harness, Key::C);
    assert!(shows(&harness, "New Area"), "Alt+C rests in a field");
    Ok(())
}

#[test]
fn no_two_buttons_of_a_screen_share_a_letter() -> TestResult {
    let store = store()?;
    for (language, empty) in [
        ("en", "Empty the trash now"),
        ("de", "Papierkorb jetzt leeren"),
    ] {
        let mut harness = window(&store, language, Selection::Trash);
        unique(&harness, &format!("{language} Trash"), false);
        ask_empty(&mut harness, empty);
        unique(&harness, &format!("{language} Empty the trash"), true);
        let selections = [
            Selection::Dashboard,
            Selection::All,
            Selection::Unsorted,
            Selection::Agenda,
        ];
        for selection in selections {
            let harness = window(&store, language, selection.clone());
            unique(&harness, &format!("{language} {selection:?}"), false);
        }
        let mut harness = window(&store, language, Selection::All);
        harness.state_mut().open(Page::Settings);
        harness.run();
        unique(&harness, &format!("{language} Settings"), false);
        let mut harness = window(&store, language, Selection::All);
        new_area(&mut harness);
        unique(&harness, &format!("{language} New Area"), true);
        // The selection bar, two cards selected.
        let mut harness = window(&store, language, Selection::All);
        for (text, modifiers) in [(MILK, Modifiers::NONE), (PLUMBER, Modifiers::COMMAND)] {
            // egui's time for a double-click runs out first.
            harness.run_steps(50);
            harness
                .get_by_role_and_label(Role::Button, text)
                .click_modifiers(modifiers);
            harness.run();
        }
        assert_eq!(harness.state().selected_cards().len(), 2);
        unique(&harness, &format!("{language} selection bar"), false);
    }
    Ok(())
}
