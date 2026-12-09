//! A Note's formatted text selected and copied on the desktop
//! (obf-1175), driven headless by egui_kittest: in the Note dialog as it
//! reads and in the reading view of the Note's own window a drag selects
//! over its lines and formats, a click on the dialog's text still edits
//! it, and Ctrl+C and the right-click menu's Copy put the words as they
//! show on the clipboard with the formatted text as HTML beside them.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing,
    clippy::arithmetic_side_effects,
    clippy::string_slice
)]

use std::cell::RefCell;
use std::rc::Rc;
use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, Utc};
use egui::accesskit::Role;
use egui::{Event, Key, Modifiers, PointerButton, Pos2, Rect};
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::text_format::MARKDOWN;
use oldbrainfix_core::{Notes, OwnProfile, Places, SigningKey, Store};
use oldbrainfix_gui::media::Clipboard;
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// Bold, a link and a list: what Word, Teams or a mail are to keep.
const TEXT: &str = "Buy **fresh milk** at [the shop](https://shop.example.org)\n- eggs\n- bread";

/// The first line as it reads.
const FIRST: &str = "Buy fresh milk at the shop";

/// A store on a clock that moves a microsecond per read.
fn store() -> Result<Arc<Store>, Box<dyn std::error::Error>> {
    let start = DateTime::parse_from_rfc3339("2026-03-02T11:00:00Z")?.with_timezone(&Utc);
    let ticks = Arc::new(AtomicI64::new(0));
    let clock =
        Box::new(move || start + Duration::microseconds(ticks.fetch_add(1, Ordering::SeqCst)));
    let store = Store::in_memory(clock, || Ok(SigningKey::from_seed([7; 32])))?;
    OwnProfile::new(&store).apply_defaults("Desk", None)?;
    Ok(Arc::new(store))
}

/// The formatted Note [`TEXT`] filed in "Work", and its id.
fn note(store: &Store) -> Result<String, Box<dyn std::error::Error>> {
    let work = Places::new(store).add_area("Work")?;
    Ok(Notes::new(store)
        .capture_as(TEXT, MARKDOWN, Some(&work.id), None)?
        .id)
}

/// What went to the fake clipboard: each text with its HTML.
type Copied = Rc<RefCell<Vec<(String, Option<String>)>>>;

struct FakeClipboard(Copied);

impl Clipboard for FakeClipboard {
    fn photo(&mut self) -> Option<Vec<u8>> {
        None
    }

    fn put_text(&mut self, text: &str, html: Option<&str>) -> bool {
        self.0
            .borrow_mut()
            .push((text.to_string(), html.map(str::to_string)));
        true
    }
}

/// The window on Unsorted, which shows no card of the Note, the Note
/// open in its dialog, its clipboard a fake one.
fn dialog(store: &Arc<Store>, note: &str) -> (Harness<'static, App>, Copied) {
    let mut app = App::new(store.clone(), "en");
    app.select(Selection::Unsorted);
    app.select_note(note);
    let copied = Copied::default();
    app.set_clipboard(Box::new(FakeClipboard(copied.clone())));
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 1400.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    harness.run();
    assert!(harness.state().note_open());
    (harness, copied)
}

/// The Note in a window of its own, in its reading view, its clipboard a
/// fake one.
fn reading(store: &Arc<Store>, note: &str) -> (Harness<'static, App>, Copied) {
    let mut app = App::for_note_window(store.clone(), "en", note, true);
    let copied = Copied::default();
    app.set_clipboard(Box::new(FakeClipboard(copied.clone())));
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
    harness.key_press(Key::F9);
    harness.run();
    assert_eq!(harness.state().reading(), Some(true));
    (harness, copied)
}

/// Where the last label showing `text` lies.
fn rect(harness: &Harness<'_, App>, text: &str) -> Rect {
    harness
        .query_all_by(|n| {
            n.role() == Role::Label
                && (n.label().is_some_and(|l| l.contains(text))
                    || n.value().is_some_and(|v| v.contains(text)))
        })
        .last()
        .unwrap_or_else(|| panic!("no {text:?}"))
        .rect()
}

fn press(harness: &mut Harness<'_, App>, pos: Pos2, button: PointerButton, pressed: bool) {
    harness.event(Event::PointerButton {
        pos,
        button,
        pressed,
        modifiers: Modifiers::NONE,
    });
    harness.step();
}

/// A drag of the mouse from the start of the first line to the end of
/// the last.
fn drag_over_all(harness: &mut Harness<'_, App>) {
    let first = rect(harness, FIRST);
    let last = rect(harness, "bread");
    let from = egui::pos2(first.left() + 1.0, first.center().y);
    let to = egui::pos2(last.right() - 1.0, last.center().y);
    harness.event(Event::PointerMoved(from));
    press(harness, from, PointerButton::Primary, true);
    harness.event(Event::PointerMoved(to));
    harness.step();
    press(harness, to, PointerButton::Primary, false);
    harness.run();
}

/// What the clipboard holds once a few frames went by: the last words
/// put there, and their HTML.
fn on_clipboard(harness: &mut Harness<'_, App>, copied: &Copied) -> (String, Option<String>) {
    for _ in 0..4 {
        harness.step();
    }
    copied
        .borrow()
        .last()
        .cloned()
        .unwrap_or_else(|| panic!("nothing copied"))
}

/// Asserts `text` is the Note's words as they show and `html` the
/// formatted text with its bold, its link and its list.
fn as_shown_and_formatted(text: &str, html: Option<&str>) {
    for words in [FIRST, "eggs", "bread"] {
        assert!(text.contains(words), "{text:?}");
    }
    assert!(!text.contains("**") && !text.contains("]("), "{text:?}");
    let html = html.unwrap_or_else(|| panic!("no HTML beside {text:?}"));
    for part in [
        "<strong>fresh milk</strong>",
        "<a href=\"https://shop.example.org\">the shop</a>",
        "<ul><li>eggs</li><li>bread</li></ul>",
    ] {
        assert!(html.contains(part), "{part:?} not in {html:?}");
    }
}

#[test]
fn a_drag_selects_the_dialogs_text_and_ctrl_c_copies_it_with_its_html() -> TestResult {
    let store = store()?;
    let note = note(&store)?;
    let (mut harness, copied) = dialog(&store, &note);
    drag_over_all(&mut harness);
    // Selected, not edited: no field holds its Markdown.
    assert!(
        harness
            .query_all_by(|n| n.value().is_some_and(|v| v.contains("**fresh milk**")))
            .next()
            .is_none()
    );
    harness.event(Event::Copy);
    let (text, html) = on_clipboard(&mut harness, &copied);
    as_shown_and_formatted(&text, html.as_deref());
    Ok(())
}

#[test]
fn a_click_on_the_dialogs_text_still_edits_it() -> TestResult {
    let store = store()?;
    let note = note(&store)?;
    let (mut harness, _) = dialog(&store, &note);
    let words = rect(&harness, FIRST);
    let at = egui::pos2(words.left() + 20.0, words.center().y);
    harness.event(Event::PointerMoved(at));
    press(&mut harness, at, PointerButton::Primary, true);
    press(&mut harness, at, PointerButton::Primary, false);
    harness.run();
    assert!(
        harness
            .query_all_by(|n| {
                n.role() == Role::MultilineTextInput && n.value().as_deref() == Some(TEXT)
            })
            .next()
            .is_some(),
        "the click edits the Markdown"
    );
    Ok(())
}

#[test]
fn copy_in_the_right_click_menu_puts_the_html_beside_the_words() -> TestResult {
    let store = store()?;
    let note = note(&store)?;
    let (mut harness, copied) = dialog(&store, &note);
    drag_over_all(&mut harness);
    let at = rect(&harness, "eggs").center();
    harness.event(Event::PointerMoved(at));
    press(&mut harness, at, PointerButton::Secondary, true);
    press(&mut harness, at, PointerButton::Secondary, false);
    harness.run();
    harness
        .query_all_by_role_and_label(Role::Button, "Copy")
        .last()
        .unwrap_or_else(|| panic!("no Copy"))
        .click();
    let (text, html) = on_clipboard(&mut harness, &copied);
    as_shown_and_formatted(&text, html.as_deref());
    Ok(())
}

#[test]
fn a_drag_selects_the_reading_view_and_ctrl_c_copies_it_with_its_html() -> TestResult {
    let store = store()?;
    let note = note(&store)?;
    let (mut harness, copied) = reading(&store, &note);
    drag_over_all(&mut harness);
    harness.event(Event::Copy);
    let (text, html) = on_clipboard(&mut harness, &copied);
    as_shown_and_formatted(&text, html.as_deref());
    Ok(())
}
