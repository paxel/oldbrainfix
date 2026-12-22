//! Every dialog sized by its content and the window (obf-1302, UI laws
//! "Desktop ▸ Dialogs"): the bank statement's Import columns in a short
//! window keeps Cancel and Import on the screen; a dialog never takes
//! more than 90 % of the window either way, its content scrolling inside
//! and its buttons under it; a short question stays small. Driven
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

use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, Utc};
use egui::accesskit::Role;
use egui::{Id, Rect, Vec2};
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::account_notes::AccountNotes;
use oldbrainfix_core::{Notes, OwnProfile, Places, SigningKey, Store};
use oldbrainfix_gui::app::open_note_groups;
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// A store on a clock that moves a microsecond per read, with the Area
/// Elsewhere and the Account "Current account" in EUR outside it: the
/// store, the Area and the Account.
fn store() -> Result<(Arc<Store>, String, String), Box<dyn std::error::Error>> {
    let start = DateTime::parse_from_rfc3339("2026-03-02T11:00:00Z")?.with_timezone(&Utc);
    let ticks = Arc::new(AtomicI64::new(0));
    let clock =
        Box::new(move || start + Duration::microseconds(ticks.fetch_add(1, Ordering::SeqCst)));
    let store = Store::in_memory(clock, || Ok(SigningKey::from_seed([7; 32])))?;
    open_note_groups(&store)?;
    OwnProfile::new(&store).apply_defaults("Desk", None)?;
    let elsewhere = Places::new(&store).add_area("Elsewhere")?.id;
    let account = Notes::new(&store)
        .capture("Current account", None, None)?
        .id;
    AccountNotes::new(&store).make(&account, "EUR")?;
    Ok((Arc::new(store), elsewhere, account))
}

/// The window of `size` over `store`, its Note dialog on `note`.
fn note_in(store: &Arc<Store>, size: Vec2, (place, note): (&str, &str)) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), "en");
    app.set_wall_clock(Arc::new(|utc: DateTime<Utc>| utc.naive_utc()));
    app.set_region(Some("DE"));
    app.select(Selection::Place(place.to_string()));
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
    harness.state_mut().select_note(note);
    harness.run();
    harness
}

/// A bank's CSV file of `columns` columns, the first a date and the
/// second an amount, and two rows.
fn statement(columns: usize) -> String {
    let mut head = vec!["Booking date".to_string(), "Amount".to_string()];
    let mut first = vec!["2026-12-02".to_string(), "-62.00".to_string()];
    let mut second = vec!["2026-12-01".to_string(), "-820.00".to_string()];
    for n in 2..columns {
        head.push(format!("Reference column number {n}"));
        first.push(format!("a{n}"));
        second.push(format!("b{n}"));
    }
    [head, first, second]
        .iter()
        .map(|row| row.join(","))
        .collect::<Vec<_>>()
        .join("\n")
}

/// Has Import statement read `text` and waits for its Import columns.
fn import(harness: &mut Harness<'_, App>, dir: &tempfile::TempDir, text: &str) -> TestResult {
    let path = dir.path().join("statement.csv");
    std::fs::write(&path, text)?;
    harness
        .state_mut()
        .set_statement_picker(Box::new(move |_| Some(path.clone())));
    harness
        .query_all_by_label("Import statement")
        .last()
        .ok_or("Import statement")?
        .click_accesskit();
    harness.run_steps(8);
    assert!(shows(harness, "Import columns"));
    Ok(())
}

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label(label).next().is_some()
}

/// Where the button `label` lies on the screen.
fn button(harness: &Harness<'_, App>, label: &str) -> Result<Rect, Box<dyn std::error::Error>> {
    let node = harness
        .query_all_by_role_and_label(Role::Button, label)
        .last()
        .ok_or(format!("{label:?}"))?;
    Ok(node.rect())
}

/// Where the small dialogs' frame lies.
fn dialog(harness: &Harness<'_, App>) -> Result<Rect, Box<dyn std::error::Error>> {
    Ok(harness
        .ctx
        .memory(|m| m.area_rect(Id::unique("dialog")))
        .ok_or("no dialog")?)
}

/// Whether `inner` lies within `outer`, give or take half a point.
fn within(inner: Rect, outer: Rect) -> bool {
    outer.expand(0.5).contains_rect(inner)
}

#[test]
fn import_columns_in_a_short_window_keeps_import_on_the_screen() -> TestResult {
    let (store, elsewhere, account) = store()?;
    let dir = tempfile::tempdir()?;
    let size = egui::vec2(900.0, 500.0);
    let mut harness = note_in(&store, size, (&elsewhere, &account));
    import(&mut harness, &dir, &statement(6))?;
    let screen = Rect::from_min_size(egui::Pos2::ZERO, size);
    for label in ["Import", "Cancel"] {
        let at = button(&harness, label)?;
        assert!(within(at, screen), "{label} at {at:?}");
    }
    // Wider than the 400 points it had, as the window is wide.
    assert!(dialog(&harness)?.width() > 440.0, "{:?}", dialog(&harness)?);
    // Import imports from there.
    harness
        .get_by_role_and_label(Role::Button, "Import")
        .click();
    harness.run();
    assert!(!shows(&harness, "Import columns"));
    assert_eq!(AccountNotes::new(&store).transactions(&account)?.len(), 2);
    Ok(())
}

#[test]
fn a_dialog_takes_at_most_nine_tenths_of_the_window_and_its_buttons_stay() -> TestResult {
    let (store, elsewhere, account) = store()?;
    let dir = tempfile::tempdir()?;
    let size = egui::vec2(900.0, 500.0);
    let mut harness = note_in(&store, size, (&elsewhere, &account));
    import(&mut harness, &dir, &statement(40))?;
    let shown = dialog(&harness)?;
    let most = Rect::from_center_size(egui::pos2(450.0, 250.0), size * 0.9);
    assert!(within(shown, most), "{shown:?} past {most:?}");
    // Its content wider than tall, as the window is: it fills the room
    // in the window's proportions before it scrolls.
    assert!(shown.width() > 0.8 * size.x, "{shown:?}");
    for label in ["Import", "Cancel"] {
        let at = button(&harness, label)?;
        assert!(within(at, shown), "{label} at {at:?} out of {shown:?}");
    }
    // The last column's chip is further down, out of sight until
    // scrolled to.
    let last = harness
        .query_all_by_role_and_label(
            Role::RadioButton,
            "Bank reference: Reference column number 39",
        )
        .last()
        .ok_or("the last chip")?
        .rect();
    assert!(last.top() > shown.bottom(), "{last:?}");
    Ok(())
}

#[test]
fn a_short_question_stays_small() -> TestResult {
    let store = Arc::new(Store::in_memory(Box::new(Utc::now), || {
        Ok(SigningKey::from_seed([3; 32]))
    })?);
    let notes = Notes::new(&store);
    let gone = notes.capture("Old chore", None, None)?.id;
    notes.trash(&gone)?;
    let mut app = App::new(store.clone(), "en");
    app.select(Selection::Trash);
    let size = egui::vec2(1280.0, 900.0);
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
    harness.get_by_label("Empty the trash now").click();
    harness.run();
    assert!(shows(&harness, "Delete for good"));
    let shown = dialog(&harness)?;
    // Small: far from the window's size, and not stretched to it.
    assert!(shown.width() < 0.4 * size.x, "{shown:?}");
    assert!(shown.height() < 0.3 * size.y, "{shown:?}");
    // About the window's proportions, not a tall narrow strip.
    assert!(shown.width() > shown.height(), "{shown:?}");
    let delete = button(&harness, "Delete for good")?;
    assert!(within(delete, shown), "{delete:?}");
    Ok(())
}
