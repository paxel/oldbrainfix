//! A rich paste in the Note dialog (obf-1174): HTML on the clipboard
//! goes into a formatted text as its Markdown; into a plain one it asks
//! "Make this a formatted text?", Yes pasting the Markdown into the text
//! made formatted, No the words; Ctrl+Shift+V pastes the words alone; a
//! paste that looks like code keeps "Keep as code", and a Code text
//! takes the words exactly.

// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, Utc};
use egui::accesskit::Role;
use egui::{Key, Modifiers};
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::text_format::{CODE, MARKDOWN, PLAIN};
use oldbrainfix_core::{Notes, OwnProfile, Places, SigningKey, Store};
use oldbrainfix_gui::{App, Selection, text_menu};

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// The words the clipboard holds, and the HTML beside them.
const WORDS: &str = "Plan\nbold words";

fn words() -> Option<String> {
    Some(WORDS.into())
}

fn html() -> Option<String> {
    Some("<h1>Plan</h1><p><b>bold</b> words</p>".into())
}

fn device() -> Result<Store, Box<dyn std::error::Error>> {
    let start = DateTime::parse_from_rfc3339("2026-03-02T11:00:00Z")?.with_timezone(&Utc);
    let ticks = Arc::new(AtomicI64::new(0));
    let clock = Box::new(move || start + Duration::seconds(ticks.fetch_add(1, Ordering::SeqCst)));
    let store = Store::in_memory(clock, move || Ok(SigningKey::from_seed([3; 32])))?;
    store.set_local_setting("author", "Desk")?;
    OwnProfile::new(&store).apply_defaults("Desk", None)?;
    Ok(store)
}

fn with_note(text: &str, format: &str) -> Result<(Arc<Store>, String), Box<dyn std::error::Error>> {
    let store = device()?;
    let work = Places::new(&store).add_area("Work")?;
    let note = Notes::new(&store).capture_as(text, format, Some(&work.id), None)?;
    Ok((Arc::new(store), note.id))
}

/// The window with the Note `note` open in its dialog, the clipboard's
/// text and HTML read from [`words`] and [`html`].
fn editor(store: &Arc<Store>, note: &str) -> Harness<'static, App> {
    editor_with(store, note, html)
}

fn no_html() -> Option<String> {
    None
}

fn editor_with(
    store: &Arc<Store>,
    note: &str,
    html: fn() -> Option<String>,
) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), "en");
    app.select(Selection::Unsorted);
    app.select_note(note);
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 1600.0))
        .build_ui_state(
            move |ui, app: &mut App| {
                App::install(ui.ctx());
                text_menu::read_clipboard_by(ui.ctx(), words);
                text_menu::read_clipboard_html_by(ui.ctx(), html);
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

fn click(harness: &mut Harness<'_, App>, label: &str) -> TestResult {
    harness
        .query_all_by_role_and_label(Role::Button, label)
        .last()
        .ok_or(format!("{label:?}"))?
        .click_accesskit();
    harness.run();
    Ok(())
}

/// Puts the keyboard into the field holding `text`, its cursor at the
/// end.
fn focus_end(harness: &mut Harness<'_, App>, text: &str) -> TestResult {
    let text = text.to_string();
    harness
        .query_all_by(move |n| {
            n.role() == Role::MultilineTextInput && n.value().as_deref() == Some(text.as_str())
        })
        .next()
        .ok_or("the field")?
        .focus();
    harness.run();
    harness.key_press_modifiers(Modifiers::COMMAND, Key::End);
    harness.run();
    Ok(())
}

/// What the Note's text field holds.
fn field(harness: &Harness<'_, App>) -> Option<String> {
    harness
        .query_all_by(|n| n.role() == Role::MultilineTextInput)
        .find_map(|n| n.value().filter(|v| v.starts_with("Shop")))
}

fn stored(store: &Store, note: &str) -> Result<(String, String), Box<dyn std::error::Error>> {
    let note = Notes::new(store).by_id(note)?.ok_or("the Note")?;
    Ok((note.text, note.text_format))
}

#[test]
fn a_rich_paste_into_a_formatted_text_keeps_its_formats() -> TestResult {
    let (store, note) = with_note("Shop\n", MARKDOWN)?;
    let mut harness = editor(&store, &note);
    click(&mut harness, "Edit")?;
    focus_end(&mut harness, "Shop\n")?;
    harness.event(egui::Event::Paste(WORDS.into()));
    harness.run();
    assert!(!shows(&harness, "Make this a formatted text?"));
    assert_eq!(
        field(&harness).as_deref(),
        Some("Shop\n# Plan\n**bold** words")
    );
    Ok(())
}

#[test]
fn a_rich_paste_into_a_plain_text_asks_and_yes_formats_it() -> TestResult {
    let (store, note) = with_note("Shop\n", PLAIN)?;
    let mut harness = editor(&store, &note);
    focus_end(&mut harness, "Shop\n")?;
    harness.event(egui::Event::Paste(WORDS.into()));
    harness.run();
    assert!(shows(&harness, "Make this a formatted text?"));
    // Nothing pasted while it asks.
    assert_eq!(field(&harness).as_deref(), Some("Shop\n"));
    click(&mut harness, "Yes")?;
    harness.run();
    assert!(!shows(&harness, "Make this a formatted text?"));
    assert_eq!(
        field(&harness).as_deref(),
        Some("Shop\n# Plan\n**bold** words")
    );
    assert_eq!(stored(&store, &note)?.1, MARKDOWN);
    Ok(())
}

#[test]
fn no_pastes_the_words_and_keeps_the_text_plain() -> TestResult {
    let (store, note) = with_note("Shop\n", PLAIN)?;
    let mut harness = editor(&store, &note);
    focus_end(&mut harness, "Shop\n")?;
    harness.event(egui::Event::Paste(WORDS.into()));
    harness.run();
    click(&mut harness, "No")?;
    harness.run();
    assert!(!shows(&harness, "Make this a formatted text?"));
    assert_eq!(field(&harness).as_deref(), Some("Shop\nPlan\nbold words"));
    assert_eq!(stored(&store, &note)?.1, PLAIN);
    Ok(())
}

#[test]
fn ctrl_shift_v_pastes_the_words_alone() -> TestResult {
    let (store, note) = with_note("Shop\n", MARKDOWN)?;
    let mut harness = editor(&store, &note);
    click(&mut harness, "Edit")?;
    focus_end(&mut harness, "Shop\n")?;
    harness.key_press_modifiers(Modifiers::COMMAND | Modifiers::SHIFT, Key::V);
    harness.run();
    assert!(!shows(&harness, "Make this a formatted text?"));
    assert_eq!(field(&harness).as_deref(), Some("Shop\nPlan\nbold words"));
    Ok(())
}

#[test]
fn a_paste_that_looks_like_code_still_offers_keep_as_code() -> TestResult {
    let (store, note) = with_note("Shop\n", PLAIN)?;
    let mut harness = editor(&store, &note);
    focus_end(&mut harness, "Shop\n")?;
    harness.event(egui::Event::Paste("int a;\nint b;\nint c;".into()));
    harness.run();
    assert!(!shows(&harness, "Make this a formatted text?"));
    assert!(shows(&harness, "Keep as code"));
    assert_eq!(
        field(&harness).as_deref(),
        Some("Shop\nint a;\nint b;\nint c;")
    );
    Ok(())
}

#[test]
fn a_code_text_takes_the_words_exactly() -> TestResult {
    let (store, note) = with_note("Shop\n", CODE)?;
    let mut harness = editor(&store, &note);
    focus_end(&mut harness, "Shop\n")?;
    harness.event(egui::Event::Paste(WORDS.into()));
    harness.run();
    assert!(!shows(&harness, "Make this a formatted text?"));
    assert_eq!(field(&harness).as_deref(), Some("Shop\nPlan\nbold words"));
    Ok(())
}

#[test]
fn closing_the_question_pastes_nothing() -> TestResult {
    let (store, note) = with_note("Shop\n", PLAIN)?;
    let mut harness = editor(&store, &note);
    focus_end(&mut harness, "Shop\n")?;
    harness.event(egui::Event::Paste(WORDS.into()));
    harness.run();
    harness.key_press(Key::Escape);
    harness.run();
    assert!(!shows(&harness, "Make this a formatted text?"));
    assert_eq!(field(&harness).as_deref(), Some("Shop\n"));
    assert_eq!(stored(&store, &note)?.1, PLAIN);
    Ok(())
}

#[test]
fn a_paste_without_html_goes_in_as_before() -> TestResult {
    let (store, note) = with_note("Shop\n", PLAIN)?;
    let mut harness = editor_with(&store, &note, no_html);
    focus_end(&mut harness, "Shop\n")?;
    harness.event(egui::Event::Paste("**now**".into()));
    harness.run();
    assert!(!shows(&harness, "Make this a formatted text?"));
    assert_eq!(field(&harness).as_deref(), Some("Shop\n**now**"));
    assert_eq!(stored(&store, &note)?.1, MARKDOWN);
    Ok(())
}
