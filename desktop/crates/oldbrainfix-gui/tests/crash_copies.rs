//! Crash copies on the desktop (obf-1178), driven headless by
//! egui_kittest: what is typed into a Note's text and not saved is
//! copied beside the database once typing rests; an App ended without
//! saving leaves it, and the next one on the same folder offers it,
//! Restore putting it into the Note's field unsaved; a text saved leaves
//! no copy.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing,
    clippy::arithmetic_side_effects,
    clippy::string_slice
)]

use std::path::Path;
use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, Utc};
use egui::{Key, Modifiers};
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::{Notes, OwnProfile, SigningKey, Store};
use oldbrainfix_gui::crash_copies::{self, DIR};
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// What is typed, at the end of the Note's text.
const TYPED: &str = " and the batteries";

/// The microseconds the clock moved, one per read, over every start.
static TICKS: AtomicI64 = AtomicI64::new(0);

/// The store in `dir`, as the app opens it at each start, on a clock
/// that only moves on.
fn open(dir: &Path) -> Result<Arc<Store>, Box<dyn std::error::Error>> {
    let start = DateTime::parse_from_rfc3339("2026-03-02T11:00:00Z")?.with_timezone(&Utc);
    let clock =
        Box::new(move || start + Duration::microseconds(TICKS.fetch_add(1, Ordering::SeqCst)));
    let store = Store::open(&dir.join("oldbrainfix.db"), clock, || {
        Ok(SigningKey::from_seed([6; 32]))
    })?;
    Ok(Arc::new(store))
}

/// A store in `dir` with the Note "Buy milk": its id.
fn made(dir: &Path) -> Result<String, Box<dyn std::error::Error>> {
    let store = open(dir)?;
    OwnProfile::new(&store).apply_defaults("Desk", None)?;
    Ok(Notes::new(&store).capture("Buy milk", None, None)?.id)
}

/// The main window over the store in `dir`, copying into it, with
/// `note` open in the Note dialog where there is one.
fn window(
    dir: &Path,
    note: Option<&str>,
) -> Result<Harness<'static, App>, Box<dyn std::error::Error>> {
    let mut app = App::new(open(dir)?, "en");
    app.set_crash_copies(dir);
    app.select(Selection::All);
    if let Some(note) = note {
        app.select_note(note);
    }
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
    Ok(harness)
}

/// Types [`TYPED`] at the end of the Note's text, then lets typing rest
/// past the pause: a step is 0.25 s.
fn typed(harness: &mut Harness<'_, App>) {
    harness.get_by_label("Note text").focus();
    harness.run();
    harness.key_press_modifiers(Modifiers::COMMAND, Key::End);
    harness.run();
    harness.get_by(|n| n.is_focused()).type_text(TYPED);
    harness.run_steps(16);
}

fn text_of(dir: &Path, note: &str) -> Result<String, Box<dyn std::error::Error>> {
    Ok(Notes::new(&*open(dir)?)
        .by_id(note)?
        .ok_or("the Note")?
        .text)
}

/// Whether a label or a button holds `words`: a label's text is its
/// value.
fn shows(harness: &Harness<'_, App>, words: &str) -> bool {
    let holds = |text: Option<String>| text.is_some_and(|t| t.contains(words));
    harness
        .query_all_by(|n| holds(n.label()) || holds(n.value()))
        .next()
        .is_some()
}

#[test]
fn a_text_typed_before_a_crash_is_offered_and_restored_unsaved() -> TestResult {
    let dir = tempfile::tempdir()?;
    let note = made(dir.path())?;
    let mut harness = window(dir.path(), Some(&note))?;
    typed(&mut harness);
    // Ended without saving, as by a crash: the copy is there, the log
    // holds the text as it was.
    drop(harness);
    let copies = crash_copies::read_all(&dir.path().join(DIR));
    assert_eq!(copies.len(), 1, "{copies:?}");
    assert_eq!(copies[0].note, note);
    assert!(copies[0].text.ends_with(TYPED), "{copies:?}");
    assert_eq!(text_of(dir.path(), &note)?, "Buy milk");

    // The next start offers it, named by its Note.
    let mut harness = window(dir.path(), None)?;
    assert!(shows(&harness, "Restore unsaved text?"));
    assert!(shows(&harness, "“Buy milk”"));
    harness
        .get_all_by_label("Restore")
        .last()
        .ok_or("Restore")?
        .click_accesskit();
    harness.run_steps(4);
    // Its Note open with the text typed, not saved yet.
    let field = harness
        .query_all_by(|n| n.value().is_some_and(|v| v == format!("Buy milk{TYPED}")))
        .next();
    assert!(field.is_some(), "the field holds the copy");
    assert_eq!(text_of(dir.path(), &note)?, "Buy milk");
    assert!(!shows(&harness, "Restore unsaved text?"));

    // Saved, the copy goes.
    harness.key_press_modifiers(Modifiers::COMMAND, Key::Enter);
    harness.run_steps(4);
    harness.state().settle_crash_copies();
    assert_eq!(text_of(dir.path(), &note)?, format!("Buy milk{TYPED}"));
    assert!(crash_copies::read_all(&dir.path().join(DIR)).is_empty());
    drop(harness);

    // Nothing left: the start after offers nothing.
    let harness = window(dir.path(), None)?;
    assert!(!shows(&harness, "Restore unsaved text?"));
    Ok(())
}

#[test]
fn a_text_saved_or_left_leaves_no_copy() -> TestResult {
    let dir = tempfile::tempdir()?;
    let note = made(dir.path())?;
    let mut harness = window(dir.path(), Some(&note))?;
    typed(&mut harness);
    harness.state().settle_crash_copies();
    assert_eq!(crash_copies::read_all(&dir.path().join(DIR)).len(), 1);
    // Ctrl+Enter keeps the text in the log, and the copy goes.
    harness.key_press_modifiers(Modifiers::COMMAND, Key::Enter);
    harness.run_steps(4);
    harness.state().settle_crash_copies();
    assert_eq!(text_of(dir.path(), &note)?, format!("Buy milk{TYPED}"));
    assert!(crash_copies::read_all(&dir.path().join(DIR)).is_empty());

    // Typed again and left by Esc, which saves it: no copy either.
    harness.state_mut().select_note(&note);
    harness.run();
    typed(&mut harness);
    harness.state().settle_crash_copies();
    assert_eq!(crash_copies::read_all(&dir.path().join(DIR)).len(), 1);
    harness.key_press(Key::Escape);
    harness.run_steps(4);
    harness.state().settle_crash_copies();
    assert_eq!(
        text_of(dir.path(), &note)?,
        format!("Buy milk{TYPED}{TYPED}")
    );
    assert!(crash_copies::read_all(&dir.path().join(DIR)).is_empty());
    Ok(())
}

#[test]
fn a_copy_discarded_or_of_a_note_gone_is_deleted() -> TestResult {
    let dir = tempfile::tempdir()?;
    let note = made(dir.path())?;
    let copies = dir.path().join(DIR);
    let left = crash_copies::CrashCopy {
        note: note.clone(),
        text: "Buy milk and bread".into(),
        sections: Default::default(),
    };
    crash_copies::write(&copies, &left)?;
    let gone = crash_copies::CrashCopy {
        note: "no-such-note".into(),
        text: "Lost".into(),
        sections: Default::default(),
    };
    crash_copies::write(&copies, &gone)?;
    let mut harness = window(dir.path(), None)?;
    // Only the one of the Note there is offered; the other is deleted.
    assert!(shows(&harness, "Restore unsaved text?"));
    harness
        .get_all_by_label("Discard")
        .last()
        .ok_or("Discard")?
        .click_accesskit();
    harness.run_steps(4);
    harness.state().settle_crash_copies();
    assert!(!shows(&harness, "Restore unsaved text?"));
    assert!(crash_copies::read_all(&copies).is_empty());
    assert_eq!(text_of(dir.path(), &note)?, "Buy milk");
    Ok(())
}
