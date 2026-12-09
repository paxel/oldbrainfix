//! Long Notes read in pages on the desktop (obf-1240), driven headless
//! by egui_kittest: a Plain Note's own text shows a page at a time where
//! it reads, in a Note window's reading view and in the Note dialog, with
//! Back, the page number and Next under it; Whole Note shows it whole,
//! kept on this Device until Read in pages; edited, the text is whole.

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
use egui::{Key, Modifiers};
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::{Notes, OwnProfile, SigningKey, Store, text_format};
use oldbrainfix_gui::App;
use oldbrainfix_gui::read_pages::WHOLE;

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// A store on a clock that moves a microsecond per read.
fn store() -> Result<Arc<Store>, Box<dyn std::error::Error>> {
    let start = DateTime::parse_from_rfc3339("2026-12-06T08:00:00Z")?.with_timezone(&Utc);
    let ticks = Arc::new(AtomicI64::new(0));
    let clock =
        Box::new(move || start + Duration::microseconds(ticks.fetch_add(1, Ordering::SeqCst)));
    let store = Store::in_memory(clock, || Ok(SigningKey::from_seed([6; 32])))?;
    OwnProfile::new(&store).apply_defaults("Desk", None)?;
    Ok(Arc::new(store))
}

/// `count` numbered lines.
fn rows(count: usize) -> String {
    (1..=count)
        .map(|i| format!("Row number {i}"))
        .collect::<Vec<_>>()
        .join("\n")
}

/// A Note `text` in `format` in `store`: its id.
fn note(store: &Store, text: &str, format: &str) -> Result<String, Box<dyn std::error::Error>> {
    let notes = Notes::new(store);
    let id = notes.capture("draft", None, None)?.id;
    notes.edit_as(&id, text, format)?;
    Ok(id)
}

/// The Note `note` of `store` in a window of its own.
fn alone(store: &Arc<Store>, note: &str) -> Harness<'static, App> {
    let app = App::for_note_window(store.clone(), "en", note, true);
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(800.0, 2400.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show_note_window(ui);
            },
            app,
        );
    harness.run();
    harness
}

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label(label).next().is_some()
}

/// Whether a text shown holds `part` as a line of its own.
fn shows_line(harness: &Harness<'_, App>, part: &str) -> bool {
    let holds = |s: String| s.lines().any(|l| l.trim() == part);
    harness
        .query_all_by(|n| n.label().is_some_and(holds) || n.value().is_some_and(holds))
        .next()
        .is_some()
}

fn click(harness: &mut Harness<'_, App>, label: &str) {
    harness.get_by_role_and_label(Role::Button, label).click();
    harness.run();
}

#[test]
fn the_reading_view_turns_a_long_note_page_by_page() -> TestResult {
    let store = store()?;
    let id = note(&store, &rows(60), text_format::PLAIN)?;
    let mut harness = alone(&store, &id);
    click(&mut harness, "Reading view");

    assert!(shows(&harness, "Page 1 of 3"));
    assert!(shows_line(&harness, "Row number 25"));
    assert!(!shows_line(&harness, "Row number 26"));
    click(&mut harness, "Next");
    assert!(shows(&harness, "Page 2 of 3"));
    assert!(shows_line(&harness, "Row number 26"));
    assert!(!shows_line(&harness, "Row number 25"));
    click(&mut harness, "Back");
    assert!(shows(&harness, "Page 1 of 3"));
    Ok(())
}

#[test]
fn whole_note_is_kept_on_this_device_until_read_in_pages() -> TestResult {
    let store = store()?;
    let id = note(&store, &rows(60), text_format::PLAIN)?;
    let mut harness = alone(&store, &id);
    click(&mut harness, "Reading view");

    click(&mut harness, "Whole Note");
    assert_eq!(store.local_setting(WHOLE)?.as_deref(), Some("true"));
    assert!(!shows(&harness, "Page 1 of 3"));
    assert!(shows_line(&harness, "Row number 60"));
    click(&mut harness, "Read in pages");
    assert_eq!(store.local_setting(WHOLE)?, None);
    assert!(shows(&harness, "Page 1 of 3"));
    Ok(())
}

#[test]
fn a_short_note_shows_no_pages() -> TestResult {
    let store = store()?;
    let id = note(&store, &rows(30), text_format::PLAIN)?;
    let mut harness = alone(&store, &id);
    click(&mut harness, "Reading view");
    assert!(shows_line(&harness, "Row number 30"));
    assert!(!shows(&harness, "Whole Note"));
    Ok(())
}

#[test]
fn the_note_dialog_reads_a_formatted_text_in_pages_and_edits_it_whole() -> TestResult {
    let store = store()?;
    let id = note(&store, &rows(60), text_format::MARKDOWN)?;
    let mut harness = alone(&store, &id);

    assert!(shows(&harness, "Page 1 of 3"));
    click(&mut harness, "Next");
    assert!(shows(&harness, "Page 2 of 3"));
    assert!(shows_line(&harness, "Row number 26"));
    assert!(!shows_line(&harness, "Row number 25"));
    // A click on it edits the whole text, no page shown, the cursor at
    // the page read.
    click(&mut harness, "Edit");
    harness.run();
    assert!(!shows(&harness, "Page 2 of 3"));
    assert!(shows_line(&harness, "Row number 1"));
    assert!(shows_line(&harness, "Row number 60"));
    let field = egui::Id::unique(("note text", &id));
    let state = egui::widgets::text_edit::TextEditState::load(&harness.ctx, field).unwrap();
    let cursor = state.cursor.char_range().unwrap().primary.index.0;
    let text = rows(60);
    let page = text.find("Row number 26").unwrap();
    assert_eq!(cursor, text[..page].chars().count());
    Ok(())
}

#[test]
fn the_find_bar_turns_to_the_page_of_its_place() -> TestResult {
    let store = store()?;
    let text = format!("{}\nthe zebra crossing", rows(60));
    let id = note(&store, &text, text_format::PLAIN)?;
    let mut harness = alone(&store, &id);
    click(&mut harness, "Reading view");
    assert!(shows(&harness, "Page 1 of 3"));

    harness.key_press_modifiers(Modifiers::COMMAND, Key::F);
    harness.run();
    harness.get_by(|n| n.is_focused()).type_text("zebra");
    harness.run_steps(4);
    assert!(shows(&harness, "Page 3 of 3"));
    // Once shown, Back turns as before, the bar still open.
    click(&mut harness, "Back");
    harness.run_steps(4);
    assert!(shows(&harness, "Page 2 of 3"));
    Ok(())
}
