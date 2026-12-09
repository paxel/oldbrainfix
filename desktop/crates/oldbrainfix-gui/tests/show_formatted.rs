//! "Show as formatted text" under the Note's text (obf-1235): while a
//! Plain Note's text is plain and a block read out into it uses a
//! format, one click shows the whole text as formatted text, as the Text
//! format badge does, its words as written (ADR 0033).

// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use oldbrainfix_gui::app::open_note_groups;
use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, Utc};
use egui::accesskit::Role;
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::text_format::{MARKDOWN, PLAIN};
use oldbrainfix_core::{Notes, OwnProfile, Places, SigningKey, Store};
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

const OFFER: &str = "Show as formatted text";

/// A Note's text with a block read out of a document as Markdown.
const READ_OUT: &str = "Lease\n\n-----8<--------\n# Extracted text\n# Rent\n**900**";

/// A store on a clock that moves a second per read, with its own
/// Profile.
fn device() -> Result<Store, Box<dyn std::error::Error>> {
    let start = DateTime::parse_from_rfc3339("2026-03-02T11:00:00Z")?.with_timezone(&Utc);
    let ticks = Arc::new(AtomicI64::new(0));
    let clock = Box::new(move || start + Duration::seconds(ticks.fetch_add(1, Ordering::SeqCst)));
    let store = Store::in_memory(clock, move || Ok(SigningKey::from_seed([3; 32])))?;
    open_note_groups(&store)?;
    store.set_local_setting("author", "Desk")?;
    OwnProfile::new(&store).apply_defaults("Desk", None)?;
    Ok(store)
}

/// A store with the Note `text` in `format` filed in "Work", and its id.
fn with_note(text: &str, format: &str) -> Result<(Arc<Store>, String), Box<dyn std::error::Error>> {
    let store = device()?;
    let work = Places::new(&store).add_area("Work")?;
    let note = Notes::new(&store).capture_as(text, format, Some(&work.id), None)?;
    Ok((Arc::new(store), note.id))
}

/// The window over `store` in English, the Note `note` open in its
/// dialog.
fn window(store: &Arc<Store>, note: &str) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), "en");
    app.select(Selection::Unsorted);
    app.select_note(note);
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 1600.0))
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

fn offers(harness: &Harness<'_, App>) -> bool {
    harness
        .query_all_by_role_and_label(Role::Button, OFFER)
        .next()
        .is_some()
}

fn stored(store: &Store, note: &str) -> Result<(String, String), Box<dyn std::error::Error>> {
    let note = Notes::new(store).by_id(note)?.ok_or("the Note")?;
    Ok((note.text, note.text_format))
}

#[test]
fn a_plain_text_with_a_formatted_block_read_out_offers_it_and_one_click_formats_it() -> TestResult {
    let (store, note) = with_note(READ_OUT, PLAIN)?;
    let mut harness = window(&store, &note);
    assert!(offers(&harness));
    harness
        .query_all_by_role_and_label(Role::Button, OFFER)
        .next()
        .ok_or("the offer")?
        .click_accesskit();
    harness.run();
    assert_eq!(stored(&store, &note)?, (READ_OUT.into(), MARKDOWN.into()));
    assert!(
        harness
            .query_by_label("Text format: Formatted text")
            .is_some()
    );
    assert!(!offers(&harness), "gone once formatted");
    Ok(())
}

#[test]
fn neither_a_formatted_text_nor_a_plain_one_without_such_a_block_offers_it() -> TestResult {
    let (store, note) = with_note(READ_OUT, MARKDOWN)?;
    assert!(!offers(&window(&store, &note)), "formatted");
    let (store, note) = with_note("Lease\n# Rent\n**900**", PLAIN)?;
    assert!(!offers(&window(&store, &note)), "no block");
    let block = "Lease\n\n-----8<--------\n# Extracted text\nRent 900";
    let (store, note) = with_note(block, PLAIN)?;
    assert!(!offers(&window(&store, &note)), "a block without a format");
    Ok(())
}

#[test]
fn the_offer_follows_the_text_as_it_is_typed() -> TestResult {
    let (store, note) = with_note("Lease", PLAIN)?;
    let mut harness = window(&store, &note);
    assert!(!offers(&harness));
    harness
        .query_all_by(|n| {
            n.role() == Role::MultilineTextInput && n.value().as_deref() == Some("Lease")
        })
        .next()
        .ok_or("the field")?
        .focus();
    harness.run();
    // No mark at the cursor, which would format the text at once (ADR
    // 0033).
    harness.event(egui::Event::Text(
        "\n\n-----8<--------\n# Extracted text\n# Rent\n900 a month".into(),
    ));
    harness.run();
    assert!(offers(&harness));
    assert_eq!(stored(&store, &note)?.1, PLAIN);
    Ok(())
}
