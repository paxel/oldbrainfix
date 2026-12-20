//! Merge into… by Kind on the desktop (obf-1236): its picker offers
//! only the Notes the Note may merge into, a Plain Note into a Plain
//! Note or a list (obf-1350), a Checklist into a Checklist; a Tally, whose Kind never merges,
//! has no Merge into…, and a selection holding one greys it. The cards'
//! ⋮ opens the menu their right-click opens.

// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, Utc};
use egui::Modifiers;
use egui::accesskit::Role;
use egui_kittest::Harness;
use egui_kittest::kittest::{NodeT, Queryable};
use oldbrainfix_core::{Checklists, Notes, OwnProfile, Places, SigningKey, Store, Tallies};
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

const ROSES: &str = "Water the roses";
const MILK: &str = "Buy milk";
const PACKING: &str = "Packing";
const PUSH_UPS: &str = "Push-ups";

/// A store on a clock that moves a second per read, with two Plain
/// Notes, a Checklist and a Tally filed in the Area Home.
fn store() -> Result<Store, Box<dyn std::error::Error>> {
    let start = DateTime::parse_from_rfc3339("2026-03-01T09:00:00Z")?.with_timezone(&Utc);
    let ticks = Arc::new(AtomicI64::new(0));
    let clock = Box::new(move || start + Duration::seconds(ticks.fetch_add(1, Ordering::SeqCst)));
    let store = Store::in_memory(clock, move || Ok(SigningKey::from_seed([1; 32])))?;
    OwnProfile::new(&store).apply_defaults("Ann", None)?;
    let home = Places::new(&store).add_area("Home")?.id;
    let notes = Notes::new(&store);
    for text in [ROSES, MILK, PACKING, PUSH_UPS] {
        let note = notes.capture(text, None, None)?;
        notes.file(&note.id, &home)?;
        match text {
            PACKING => Checklists::new(&store).make(&note.id)?,
            PUSH_UPS => {
                Tallies::new(&store).add_field(&note.id, "Push-ups", "times", None, None)?;
            }
            _ => {}
        }
    }
    Ok(store)
}

fn harness(store: Store) -> Harness<'static, App> {
    let mut app = App::new(store, "en");
    app.select(Selection::All);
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

/// How many buttons read `label`: a card, and a row of the picker.
fn buttons(harness: &Harness<'_, App>, label: &str) -> usize {
    harness
        .query_all_by_role_and_label(Role::Button, label)
        .count()
}

/// Opens the ⋮ of the card of `text` after a pause, then its Tidy.
fn tidy_of(harness: &mut Harness<'_, App>, text: &str) {
    harness.run_steps(50);
    harness.get_by_label(&format!("More: {text}")).click();
    harness.run();
    if let Some(tidy) = harness.query_all_by_label("Tidy").next_back() {
        tidy.click();
    }
    harness.run();
}

#[test]
fn merge_into_offers_only_the_notes_of_a_kind_that_takes_it() -> TestResult {
    let mut harness = harness(store()?);
    let before = [ROSES, MILK, PACKING, PUSH_UPS].map(|text| buttons(&harness, text));
    tidy_of(&mut harness, ROSES);
    harness
        .query_all_by_label("Merge into…")
        .next_back()
        .ok_or("Merge into… in the card's menu")?
        .click();
    harness.run_steps(8);
    // A row more for the other Plain Note and for the list, which takes
    // its text as Lines (obf-1350), none for the Tally, and the Note
    // itself is not offered.
    assert_eq!(buttons(&harness, MILK), before[1] + 1);
    assert_eq!(buttons(&harness, PACKING), before[2] + 1);
    assert_eq!(buttons(&harness, PUSH_UPS), before[3]);
    assert_eq!(buttons(&harness, ROSES), before[0]);
    Ok(())
}

#[test]
fn a_tally_has_no_merge_into_and_a_selection_holding_one_greys_it() -> TestResult {
    let mut harness = harness(store()?);
    tidy_of(&mut harness, PUSH_UPS);
    assert!(harness.query_by_label("Move to trash").is_some());
    assert!(harness.query_by_label("Merge into…").is_none());
    harness.key_press(egui::Key::Escape);
    harness.run();
    // All cards selected, the Tally among them, the menu names them all
    // and greys Merge, and so does the selection's bar.
    harness.run_steps(50);
    harness.get_by_role_and_label(Role::Button, ROSES).click();
    harness.run();
    harness.key_press_modifiers(Modifiers::COMMAND, egui::Key::A);
    harness.run();
    let bar = harness
        .query_all_by_role_and_label(Role::Button, "Merge into…")
        .next()
        .ok_or("Merge into… in the selection's bar")?;
    assert!(bar.accesskit_node().is_disabled());
    tidy_of(&mut harness, ROSES);
    let merge = harness
        .query_all_by_label("Merge 4 Notes into…")
        .next_back()
        .ok_or("Merge 4 Notes into… in the card's menu")?;
    assert!(merge.accesskit_node().is_disabled());
    Ok(())
}
