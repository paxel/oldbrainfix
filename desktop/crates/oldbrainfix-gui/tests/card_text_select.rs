//! A drag over a card's text selects it on the desktop (obf-1217), in
//! the detailed and the compact view, and Ctrl+C copies it; it moves no
//! card. A drag that starts outside the text, on the card's margin or
//! the room beside its words, still moves the card onto an Area (#148),
//! and a click on the text still selects the card, a double-click opens
//! it.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing,
    clippy::arithmetic_side_effects,
    clippy::string_slice
)]

use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, Utc};
use egui::accesskit::Role;
use egui::{Event, Modifiers, OutputCommand, PointerButton, Pos2, Rect};
use egui_kittest::Harness;
use egui_kittest::kittest::{NodeT, Queryable};
use oldbrainfix_core::{Notes, OwnProfile, Places, SigningKey, Store};
use oldbrainfix_gui::app::DraggedNotes;
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

const MILK: &str = "Buy fresh milk and bread for the weekend";
const PLUMBER: &str = "Call the plumber";
const ROSES: &str = "Water the roses";

/// Garden, and three Unsorted Notes.
fn store() -> Result<Arc<Store>, Box<dyn std::error::Error>> {
    let start = DateTime::parse_from_rfc3339("2026-03-02T11:00:00Z")?.with_timezone(&Utc);
    let ticks = Arc::new(AtomicI64::new(0));
    let clock = Box::new(move || start + Duration::seconds(ticks.fetch_add(1, Ordering::SeqCst)));
    let store = Store::in_memory(clock, || Ok(SigningKey::from_seed([7; 32])))?;
    OwnProfile::new(&store).apply_defaults("Ann", None)?;
    Places::new(&store).add_area("Garden")?;
    let notes = Notes::new(&store);
    for text in [MILK, PLUMBER, ROSES] {
        notes.capture(text, None, None)?;
    }
    Ok(Arc::new(store))
}

fn window(store: Arc<Store>) -> Harness<'static, App> {
    let mut app = App::new(store, "en");
    app.select(Selection::Unsorted);
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 900.0))
        // A frame per event: two clicks this quick make a double-click.
        .with_step_dt(0.02)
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

/// Lets more than a double-click's time pass, so the next click is one
/// of its own.
fn pause(harness: &mut Harness<'_, App>) {
    harness.run_steps(50);
}

/// The card of the Note `text`.
fn card(harness: &Harness<'_, App>, text: &str) -> Rect {
    harness.get_by_role_and_label(Role::Button, text).rect()
}

/// Where the words `text` lie on their card.
fn words(harness: &Harness<'_, App>, text: &str) -> Rect {
    harness
        .query_all_by_label_contains(text)
        .rfind(|n| n.accesskit_node().role() == Role::Label)
        .unwrap_or_else(|| panic!("no words {text:?}"))
        .rect()
}

fn id(harness: &Harness<'_, App>, text: &str) -> Result<String, Box<dyn std::error::Error>> {
    Notes::new(harness.state().store())
        .all()?
        .into_iter()
        .find(|n| n.text == text)
        .map(|n| n.id)
        .ok_or_else(|| format!("no Note {text:?}").into())
}

fn place_of(
    harness: &Harness<'_, App>,
    text: &str,
) -> Result<Option<String>, Box<dyn std::error::Error>> {
    let id = id(harness, text)?;
    Ok(Notes::new(harness.state().store())
        .by_id(&id)?
        .and_then(|n| n.place))
}

fn garden(harness: &Harness<'_, App>) -> Result<String, Box<dyn std::error::Error>> {
    Places::new(harness.state().store())
        .areas()?
        .into_iter()
        .find(|a| a.name == "Garden")
        .map(|a| a.id)
        .ok_or_else(|| "no Garden".into())
}

/// Whether cards are being dragged.
fn dragging(harness: &Harness<'_, App>) -> bool {
    egui::DragAndDrop::has_payload_of_type::<DraggedNotes>(&harness.ctx)
}

fn press(harness: &mut Harness<'_, App>, pos: Pos2, pressed: bool) {
    harness.event(Event::PointerButton {
        pos,
        button: PointerButton::Primary,
        pressed,
        modifiers: Modifiers::NONE,
    });
    harness.step();
}

/// A drag of the mouse from `from` to `to`, as a hand does: pressed,
/// moved on in a few steps, let go. Whether cards were dragged on the
/// way.
fn drag(harness: &mut Harness<'_, App>, from: Pos2, to: Pos2) -> bool {
    pause(harness);
    harness.event(Event::PointerMoved(from));
    harness.step();
    press(harness, from, true);
    let mut moved = false;
    for step in 1..=6 {
        harness.event(Event::PointerMoved(from.lerp(to, step as f32 / 6.0)));
        harness.step();
        moved |= dragging(harness);
    }
    press(harness, to, false);
    harness.run();
    moved
}

/// Ctrl+C, as the window brings it: what the frames after it copy.
fn ctrl_c(harness: &mut Harness<'_, App>) -> String {
    harness.event(Event::Copy);
    let mut copied = String::new();
    for _ in 0..4 {
        harness.step();
        for command in &harness.output().platform_output.commands {
            if let OutputCommand::CopyText(text) = command {
                copied.clone_from(text);
            }
        }
    }
    copied
}

/// A click at `at`; whether cards were dragged while it was held.
fn click(harness: &mut Harness<'_, App>, at: Pos2) -> bool {
    harness.event(Event::PointerMoved(at));
    press(harness, at, true);
    let held = dragging(harness);
    press(harness, at, false);
    held
}

#[test]
fn a_drag_over_a_cards_text_selects_it_and_moves_no_card() -> TestResult {
    let mut harness = window(store()?);
    for view in ["detailed", "compact"] {
        let line = words(&harness, "fresh milk");
        let from = egui::pos2(line.left() + 1.0, line.center().y);
        let to = egui::pos2(line.right() - 1.0, line.center().y);
        assert!(!drag(&mut harness, from, to), "{view}: a card was dragged");
        let copied = ctrl_c(&mut harness);
        assert!(copied.contains("fresh milk"), "{view}: {copied:?}");
        // Nothing moved, nothing opened, no card selected.
        assert_eq!(place_of(&harness, MILK)?, None, "{view}");
        assert_eq!(harness.state().selected_note(), None, "{view}");
        assert!(harness.state().selected_cards().is_empty(), "{view}");
        if view == "detailed" {
            harness
                .get_by_role_and_label(Role::Button, "Show compact views")
                .click();
            harness.run();
        }
    }
    Ok(())
}

#[test]
fn a_drag_from_outside_a_cards_text_still_moves_the_card() -> TestResult {
    let mut harness = window(store()?);
    let garden_row = harness
        .get_by_role_and_label(Role::Button, "Garden")
        .rect()
        .center();
    // From its margin, left of its words.
    let milk = card(&harness, MILK);
    let from = egui::pos2(milk.left() + 6.0, words(&harness, "fresh milk").center().y);
    assert!(drag(&mut harness, from, garden_row), "from the margin");
    assert_eq!(place_of(&harness, MILK)?, Some(garden(&harness)?));
    // From the room right of its words.
    let line = words(&harness, PLUMBER);
    let from = egui::pos2(line.right() + 40.0, line.center().y);
    assert!(card(&harness, PLUMBER).contains(from));
    assert!(drag(&mut harness, from, garden_row), "from the room");
    assert_eq!(place_of(&harness, PLUMBER)?, Some(garden(&harness)?));
    // From its header, the place it is filed in.
    let roses = card(&harness, ROSES);
    let header = harness
        .query_all_by_role_and_label(Role::Label, "Unsorted")
        .map(|n| n.rect())
        .find(|r| roses.contains_rect(*r))
        .expect("no header on the card");
    assert!(
        drag(&mut harness, header.center(), garden_row),
        "from the header"
    );
    assert_eq!(place_of(&harness, ROSES)?, Some(garden(&harness)?));
    Ok(())
}

#[test]
fn a_click_on_a_cards_text_selects_the_card_and_a_double_click_opens_it() -> TestResult {
    let mut harness = window(store()?);
    pause(&mut harness);
    let at = words(&harness, "fresh milk").center();
    assert!(!click(&mut harness, at), "held on the words");
    harness.run();
    assert_eq!(harness.state().selected_cards(), [id(&harness, MILK)?]);
    assert_eq!(harness.state().selected_note(), None);
    // Held on its margin, a click drags nothing either.
    pause(&mut harness);
    let margin = egui::pos2(
        card(&harness, PLUMBER).left() + 6.0,
        words(&harness, PLUMBER).center().y,
    );
    assert!(!click(&mut harness, margin), "held on the margin");
    harness.run();
    assert_eq!(harness.state().selected_cards(), [id(&harness, PLUMBER)?]);
    pause(&mut harness);
    click(&mut harness, at);
    click(&mut harness, at);
    harness.run();
    assert_eq!(
        harness.state().selected_note(),
        Some(id(&harness, MILK)?.as_str())
    );
    Ok(())
}
