//! Find and Replace, the count of words and characters and the Outline
//! of the Note editor on the desktop (obf-1180), driven headless by
//! egui_kittest: Ctrl+H opens the find bar with its replace row, also
//! from the Note's text, whose Backspace it is not; Replace replaces the
//! current place and goes on to the next, Enter in the replace field
//! too; Replace all replaces in the Note's text and its Section at once,
//! one step that Undo takes back whole; the bar of the Note dialog and of
//! a Note's own window counts the words and characters as they are
//! typed; the Outline lists a formatted text's headings and goes to the
//! one picked, the cursor at its words and the heading in view.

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
use egui::{Id, Key, Modifiers};
use egui_kittest::Harness;
use egui_kittest::kittest::{NodeT, Queryable};
use oldbrainfix_core::text_format::MARKDOWN;
use oldbrainfix_core::{Notes, OwnProfile, SigningKey, Store};
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// The keys of the replace row: Ctrl+H, on macOS Cmd+Option+F.
#[cfg(target_os = "macos")]
const REPLACE: (Modifiers, Key) = (Modifiers::COMMAND.plus(Modifiers::ALT), Key::F);
#[cfg(not(target_os = "macos"))]
const REPLACE: (Modifiers, Key) = (Modifiers::COMMAND, Key::H);

const SIZE: egui::Vec2 = egui::vec2(1280.0, 1000.0);

/// A store on a clock that moves a microsecond per read.
fn store() -> Result<Arc<Store>, Box<dyn std::error::Error>> {
    let start = DateTime::parse_from_rfc3339("2026-03-02T11:00:00Z")?.with_timezone(&Utc);
    let ticks = Arc::new(AtomicI64::new(0));
    let clock =
        Box::new(move || start + Duration::microseconds(ticks.fetch_add(1, Ordering::SeqCst)));
    let store = Store::in_memory(clock, || Ok(SigningKey::from_seed([3; 32])))?;
    OwnProfile::new(&store).apply_defaults("Desk", None)?;
    Ok(Arc::new(store))
}

/// The main window over `store` listing All Notes, the Note `note` open
/// in its dialog.
fn window(store: &Arc<Store>, note: &str) -> Harness<'static, App> {
    window_on(store, note, Selection::All)
}

/// The main window over `store` showing `selection`, the Note `note`
/// open in its dialog.
fn window_on(store: &Arc<Store>, note: &str, selection: Selection) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), "en");
    app.select(selection);
    app.select_note(note);
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(SIZE)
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

/// The Note `note` of `store` in a window of its own.
fn alone(store: &Arc<Store>, note: &str) -> Harness<'static, App> {
    let app = App::for_note_window(store.clone(), "en", note, true);
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(800.0, 900.0))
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

fn press(harness: &mut Harness<'_, App>, (modifiers, key): (Modifiers, Key)) {
    harness.key_press_modifiers(modifiers, key);
    harness.run();
}

fn typed(harness: &mut Harness<'_, App>, text: &str) {
    harness.get_by(|n| n.is_focused()).type_text(text);
    harness.run();
}

/// Clicks the button `label` by its place on the screen.
fn click(harness: &mut Harness<'_, App>, label: &str) {
    harness.get_by_role_and_label(Role::Button, label).click();
    harness.run();
}

/// What the widget with the keyboard is called, or its hint.
fn focused_label(harness: &Harness<'_, App>) -> Option<String> {
    let node = harness.query_by(|n| n.is_focused())?.accesskit_node();
    node.label()
        .or_else(|| node.placeholder().map(str::to_string))
}

fn text_of(store: &Store, id: &str) -> Result<String, Box<dyn std::error::Error>> {
    Ok(Notes::new(store).by_id(id)?.ok_or("the Note")?.text)
}

/// Whether a label shows `said`.
fn shows(harness: &Harness<'_, App>, said: &str) -> bool {
    harness.query_all_by_value(said).next().is_some()
}

#[test]
fn ctrl_h_opens_the_replace_row_and_replace_goes_on_to_the_next_place() -> TestResult {
    let store = store()?;
    let note = Notes::new(&store)
        .capture("milk, eggs and more milk\nmilk again", None, None)?
        .id;
    let mut harness = window(&store, &note);
    // From the Note's text: Ctrl+H deletes nothing there, it opens the
    // bar with the cursor in its field.
    harness.get_by_label("Note text").click();
    harness.run();
    harness.key_press(Key::End);
    harness.run();
    press(&mut harness, REPLACE);
    assert_eq!(harness.state().find_bar(), Some(("", 0, 0)));
    assert_eq!(
        focused_label(&harness).as_deref(),
        Some("Find in this Note")
    );
    typed(&mut harness, "milk");
    assert_eq!(harness.state().find_bar(), Some(("milk", 0, 3)));
    harness.get_by_label("Replace with").click();
    harness.run();
    typed(&mut harness, "tea");
    // The current place, then the bar on the next.
    click(&mut harness, "Replace");
    assert_eq!(
        text_of(&store, &note)?,
        "tea, eggs and more milk\nmilk again"
    );
    assert_eq!(harness.state().find_bar(), Some(("milk", 0, 2)));
    // Enter in the replace field replaces too, the field keeping the
    // keyboard.
    harness.get_by_label("Replace with").click();
    harness.run();
    press(&mut harness, (Modifiers::NONE, Key::Enter));
    assert_eq!(
        text_of(&store, &note)?,
        "tea, eggs and more tea\nmilk again"
    );
    assert_eq!(harness.state().find_bar(), Some(("milk", 0, 1)));
    assert_eq!(focused_label(&harness).as_deref(), Some("Replace with"));
    // Its button closes the row again.
    click(&mut harness, "Find and replace");
    assert!(harness.query_by_label("Replace with").is_none());
    Ok(())
}

#[test]
fn replace_all_replaces_in_the_text_and_its_sections_and_one_undo_brings_all_back() -> TestResult {
    let store = store()?;
    let notes = Notes::new(&store);
    let note = notes.capture("milk, eggs and more milk", None, None)?.id;
    let section = notes.amend(&note, "milk again")?.id;
    let mut harness = window(&store, &note);
    press(&mut harness, REPLACE);
    typed(&mut harness, "MILK");
    assert_eq!(harness.state().find_bar(), Some(("MILK", 0, 3)));
    harness.get_by_label("Replace with").click();
    harness.run();
    typed(&mut harness, "tea");
    click(&mut harness, "Replace all");
    let section_text = |store: &Store| -> Result<String, Box<dyn std::error::Error>> {
        Ok(Notes::new(store)
            .section_by_id(&section)?
            .ok_or("the Section")?
            .text)
    };
    assert_eq!(text_of(&store, &note)?, "tea, eggs and more tea");
    assert_eq!(section_text(&store)?, "tea again");
    assert_eq!(harness.state().find_bar(), Some(("MILK", 0, 0)));
    // One step: Undo brings every place back at once.
    assert_eq!(harness.state().note_steps(), (true, false, true));
    harness
        .query_all_by_label("Undo")
        .last()
        .ok_or("Undo")?
        .click_accesskit();
    harness.run();
    assert_eq!(text_of(&store, &note)?, "milk, eggs and more milk");
    assert_eq!(section_text(&store)?, "milk again");
    assert_eq!(harness.state().note_steps(), (false, true, false));
    assert_eq!(harness.state().find_bar(), Some(("MILK", 0, 3)));
    Ok(())
}

#[test]
fn a_text_only_read_has_no_replace_row() -> TestResult {
    let store = store()?;
    let note = Notes::new(&store).capture("milk", None, None)?.id;
    Notes::new(&store).trash(&note)?;
    let mut harness = window_on(&store, &note, Selection::Trash);
    press(&mut harness, REPLACE);
    assert_eq!(harness.state().find_bar(), Some(("", 0, 0)));
    assert!(harness.query_by_label("Find and replace").is_none());
    assert!(harness.query_by_label("Replace with").is_none());
    Ok(())
}

#[test]
fn the_bar_counts_the_words_and_characters_as_they_are_typed() -> TestResult {
    let store = store()?;
    let note = Notes::new(&store).capture("Milk and bread", None, None)?.id;
    let mut harness = window(&store, &note);
    assert!(shows(&harness, "3 words · 14 characters"));
    harness.get_by_label("Note text").click();
    harness.run();
    harness.key_press(Key::End);
    harness.run();
    typed(&mut harness, " now");
    harness.step();
    harness.run();
    assert!(shows(&harness, "4 words · 18 characters"));
    assert!(!shows(&harness, "3 words · 14 characters"));
    // The same in a Note's own window, one word in the singular.
    let one = Notes::new(&store).capture("Milk", None, None)?.id;
    let harness = alone(&store, &one);
    assert!(shows(&harness, "1 word · 4 characters"));
    Ok(())
}

#[test]
fn the_count_of_a_long_text_follows_each_letter_typed() -> TestResult {
    // 10,000 lines of 3 words and 12 characters: far over what once
    // waited for the typing to rest (obf-1385).
    let store = store()?;
    let long = "milk and tea\n".repeat(10_000);
    let note = Notes::new(&store).capture(long.trim_end(), None, None)?.id;
    let mut harness = window(&store, &note);
    assert!(shows(&harness, "30000 words · 120000 characters"));
    // Focused, not clicked: the middle of so long a field lies off the
    // screen. A word of its own wherever the cursor stands, at the
    // text's start or its end.
    harness.get_by_label("Note text").focus();
    harness.run();
    typed(&mut harness, " now ");
    // The frame the letters arrive in, no rest after it.
    harness.step();
    assert!(shows(&harness, "30001 words · 120005 characters"));
    Ok(())
}

/// Whether the place of the character `at` of the field's text, the one
/// drawn as `starts`, is drawn inside what it is clipped to and `screen`.
fn drawn_in_view(harness: &Harness<'_, App>, starts: &str, at: usize, screen: egui::Vec2) -> bool {
    fn each(shape: &egui::Shape, clip: egui::Rect, find: (&str, usize, egui::Rect)) -> bool {
        let (starts, at, screen) = find;
        match shape {
            egui::Shape::Text(text) if text.galley.job.text.starts_with(starts) => {
                let place = text
                    .galley
                    .pos_from_cursor(egui::text::CCursor::new(at))
                    .translate(text.pos.to_vec2());
                clip.contains(place.center()) && screen.contains(place.center())
            }
            egui::Shape::Vec(shapes) => shapes.iter().any(|s| each(s, clip, find)),
            _ => false,
        }
    }
    let screen = egui::Rect::from_min_size(egui::Pos2::ZERO, screen);
    harness
        .output()
        .shapes
        .iter()
        .any(|c| each(&c.shape, c.clip_rect, (starts, at, screen)))
}

#[test]
fn the_outline_lists_the_headings_and_goes_to_the_one_picked() -> TestResult {
    let store = store()?;
    let lines = |from: usize| {
        (from..from + 120)
            .map(|n| format!("Line {n} of the recipe"))
            .collect::<Vec<_>>()
            .join("\n")
    };
    let text = format!(
        "# Pancakes\n{}\n## Batter\n{}\n## Baking\n{}",
        lines(1),
        lines(200),
        lines(400)
    );
    let note = Notes::new(&store)
        .capture_as(&text, MARKDOWN, None, None)?
        .id;
    let mut harness = window(&store, &note);
    click(&mut harness, "Outline");
    for heading in ["Pancakes", "Batter", "Baking"] {
        assert!(
            harness
                .query_by_role_and_label(Role::Button, heading)
                .is_some(),
            "{heading}"
        );
    }
    let baking = text.find("## Baking").ok_or("the heading")? + "## ".len();
    harness
        .get_by_role_and_label(Role::Button, "Baking")
        .click_accesskit();
    harness.run();
    harness.run();
    // The menu closed, the text edited with the cursor at the heading's
    // words, and the heading in view.
    assert!(
        harness
            .query_by_role_and_label(Role::Button, "Batter")
            .is_none()
    );
    let field = Id::unique(("note text", note.as_str()));
    let cursor = egui::widgets::text_edit::TextEditState::load(&harness.ctx, field)
        .and_then(|s| s.cursor.char_range())
        .ok_or("a cursor")?;
    assert_eq!(cursor.primary.index.0, baking);
    assert!(drawn_in_view(&harness, "# Pancakes", baking, SIZE));
    // Back to the top: the first heading in view again, the last out of it.
    click(&mut harness, "Outline");
    harness
        .get_by_role_and_label(Role::Button, "Pancakes")
        .click_accesskit();
    harness.run();
    harness.run();
    assert!(drawn_in_view(&harness, "# Pancakes", "# ".len(), SIZE));
    assert!(!drawn_in_view(&harness, "# Pancakes", baking, SIZE));
    Ok(())
}

#[test]
fn a_text_without_headings_says_so_in_its_outline() -> TestResult {
    let store = store()?;
    let note = Notes::new(&store)
        .capture_as("Just **words**", MARKDOWN, None, None)?
        .id;
    let mut harness = window(&store, &note);
    click(&mut harness, "Outline");
    assert!(shows(&harness, "No headings yet"));
    // A plain text has no Outline, only its count.
    let plain = Notes::new(&store).capture("Plain words", None, None)?.id;
    harness.state_mut().select_note(&plain);
    harness.run();
    assert!(harness.query_by_label("Outline").is_none());
    assert!(shows(&harness, "2 words · 11 characters"));
    Ok(())
}
