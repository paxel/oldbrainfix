//! A long text in the Note dialog and in a Note's own window on the
//! desktop (obf-1177), driven headless by egui_kittest: its format bar
//! stays in view while the text scrolls under it, at its start and at its
//! end, Save on the row of tabs at the bottom (obf-1300) too, and the bar
//! kept at the top takes a click over the text under it.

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
use oldbrainfix_core::{Notes, OwnProfile, SigningKey, Store};
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// A store on a clock that moves a microsecond per read, with a plain
/// Note of 200 lines, far taller than any window: the store and its id.
fn store() -> Result<(Arc<Store>, String), Box<dyn std::error::Error>> {
    let start = DateTime::parse_from_rfc3339("2026-03-02T11:00:00Z")?.with_timezone(&Utc);
    let ticks = Arc::new(AtomicI64::new(0));
    let clock =
        Box::new(move || start + Duration::microseconds(ticks.fetch_add(1, Ordering::SeqCst)));
    let store = Store::in_memory(clock, || Ok(SigningKey::from_seed([7; 32])))?;
    OwnProfile::new(&store).apply_defaults("Desk", None)?;
    let text = (1..=200)
        .map(|n| format!("Line {n} of a long text"))
        .collect::<Vec<_>>()
        .join("\n");
    let note = Notes::new(&store).capture(&text, None, None)?.id;
    Ok((Arc::new(store), note))
}

/// The main window, `size` large, with `note` open in the Note dialog.
fn dialog(store: &Arc<Store>, note: &str, size: egui::Vec2) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), "en");
    app.select(Selection::All);
    app.select_note(note);
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(size)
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

/// `note` in a window of its own, `size` large, at the window's root.
fn alone(store: &Arc<Store>, note: &str, size: egui::Vec2) -> Harness<'static, App> {
    let app = App::for_note_window(store.clone(), "en", note, true);
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(size)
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

/// Where the first button `label` lies, in points: the bar's of the
/// Note's text, the only text of the Note.
fn button(harness: &Harness<'_, App>, label: &str) -> egui::Rect {
    match harness
        .query_all_by_role_and_label(Role::Button, label)
        .next()
    {
        Some(node) => node.rect(),
        None => panic!("no {label}"),
    }
}

/// The format bar's Bold and Save both inside the window, `size` large,
/// Save under the bar.
fn in_view(harness: &Harness<'_, App>, size: egui::Vec2, at: &str) {
    let window = egui::Rect::from_min_size(egui::Pos2::ZERO, size);
    let bar = button(harness, "Bold");
    let save = button(harness, "Save");
    assert!(window.contains_rect(bar), "the bar at {bar:?}, {at}");
    assert!(window.contains_rect(save), "Save at {save:?}, {at}");
    assert!(save.top() >= bar.bottom(), "{bar:?} {save:?}, {at}");
}

/// Types at the start of the text and at its end, the bar and Save in
/// view each time, and keeps both with Save on the row of tabs.
fn typed_at_both_ends(
    harness: &mut Harness<'_, App>,
    store: &Store,
    note: &str,
    size: egui::Vec2,
) -> TestResult {
    harness.get_by_label("Note text").focus();
    harness.run();
    harness.key_press_modifiers(Modifiers::COMMAND, Key::Home);
    harness.run();
    harness.get_by(|n| n.is_focused()).type_text("Start ");
    harness.run();
    in_view(harness, size, "at the start");
    harness.key_press_modifiers(Modifiers::COMMAND, Key::End);
    harness.run();
    harness.get_by(|n| n.is_focused()).type_text(" end");
    harness.run();
    in_view(harness, size, "at the end");
    // Save under the text takes the pointer, not the text.
    harness
        .query_all_by_role_and_label(Role::Button, "Save")
        .next()
        .ok_or("Save")?
        .click();
    harness.run();
    let text = Notes::new(store).by_id(note)?.ok_or("the Note")?.text;
    assert!(text.contains("Start Line "), "{text}");
    assert!(text.ends_with(" end"), "{text}");
    Ok(())
}

#[test]
fn the_bar_and_save_stay_in_view_on_a_long_text_in_the_note_dialog() -> TestResult {
    let (store, note) = store()?;
    let size = egui::vec2(1280.0, 800.0);
    let mut harness = dialog(&store, &note, size);
    assert!(harness.state().note_open());
    typed_at_both_ends(&mut harness, &store, &note, size)
}

#[test]
fn the_bar_and_save_stay_in_view_on_a_long_text_in_a_notes_own_window() -> TestResult {
    let (store, note) = store()?;
    let size = egui::vec2(800.0, 700.0);
    let mut harness = alone(&store, &note, size);
    typed_at_both_ends(&mut harness, &store, &note, size)
}
