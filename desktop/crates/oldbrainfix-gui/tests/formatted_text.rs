//! Formatted text in the window (#127, ADR 0033): a formatted Note's
//! text and its Sections read without their marks on its card and in the
//! editor, a link opens only to a web or e-mail address, a click on the
//! text edits its Markdown, and the format bar, Ctrl+B, a shortcut typed
//! and a paste with a format make a plain text a formatted one, kept at
//! once; Ctrl+K is the bar's Link there, and Ctrl+J opens Ask (obf-1188). "Add to Note" has the format bar too, without ☐, and the text
//! fields have names a screen reader says once they hold text. A code
//! block (#212) reads as written, without its fences, and the format
//! bar's "Code block" puts one in and takes it off. It reads calm
//! (#327): its lines 1.5 times its font's size apart, room between them
//! by their kinds, and code on a light tint, in the field too, where a
//! click still finds its character.

// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

mod rail;
use oldbrainfix_gui::app::open_note_groups;
use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, Utc};
use egui::accesskit::Role;
use egui::text::LayoutJob;
use egui::{Color32, FontId, Key, Modifiers, OutputCommand, TextEdit, TextFormat};
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::text_format::MARKDOWN;
use oldbrainfix_core::{Notes, OwnProfile, Places, SigningKey, Store};
use oldbrainfix_gui::l10n::L10n;
use oldbrainfix_gui::text_marks_view::{
    self, BLANK_GAP, BoxLook, LINE_HEIGHT, SourceLine, line_gap, source_spread, spread,
};
use oldbrainfix_gui::{App, Selection, theme};

type TestResult = Result<(), Box<dyn std::error::Error>>;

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

/// The window over `store` in English showing `selection`, the Note
/// `note` open in its editor.
fn window(store: &Arc<Store>, selection: Selection, note: Option<&str>) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), "en");
    app.select(selection);
    if let Some(note) = note {
        app.select_note(note);
    }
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

/// The editor alone: the Note is filed, the Unsorted list shows no card
/// of it.
fn editor(store: &Arc<Store>, note: &str) -> Harness<'static, App> {
    window(store, Selection::Unsorted, Some(note))
}

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label(label).next().is_some()
}

fn links(harness: &Harness<'_, App>, label: &str) -> usize {
    harness
        .query_all_by_role_and_label(Role::Link, label)
        .count()
}

fn click(harness: &mut Harness<'_, App>, label: &str) -> TestResult {
    rail::reveal(harness, label);
    harness
        .query_all_by_label(label)
        .last()
        .ok_or(format!("{label:?}"))?
        .click_accesskit();
    harness.run();
    Ok(())
}

/// Clicks the format bar's button `label` of the Note's text, the first
/// bar, as the Amend field's has the same buttons.
fn format(harness: &mut Harness<'_, App>, label: &str) -> TestResult {
    harness
        .query_all_by_role_and_label(Role::Button, label)
        .next()
        .ok_or(format!("{label:?}"))?
        .click_accesskit();
    harness.run();
    Ok(())
}

/// Clicks the Amend field's format button `label`, the second bar's.
fn amend_format(harness: &mut Harness<'_, App>, label: &str) -> TestResult {
    harness
        .query_all_by_role_and_label(Role::Button, label)
        .nth(1)
        .ok_or(format!("{label:?} of Add to Note"))?
        .click_accesskit();
    harness.run();
    Ok(())
}

/// What the Amend field holds: the field without a name, as its hint
/// goes once it holds text, and the capture field and the Note's are
/// named.
fn amend_field(harness: &Harness<'_, App>) -> Option<String> {
    harness
        .query_by(|n| n.role() == Role::MultilineTextInput && n.label().is_none())
        .and_then(|n| n.value())
}

/// Whether a text field holds `text`: the editor's, as the Amend field
/// beside it holds nothing.
fn field(harness: &Harness<'_, App>, text: &str) -> bool {
    harness
        .query_all_by(move |n| {
            n.role() == Role::MultilineTextInput && n.value().as_deref() == Some(text)
        })
        .next()
        .is_some()
}

/// Gives the editor's field, holding `text`, the keyboard.
fn focus_field(harness: &mut Harness<'_, App>, text: &str) -> TestResult {
    let text = text.to_string();
    harness
        .query_all_by(move |n| {
            n.role() == Role::MultilineTextInput && n.value().as_deref() == Some(text.as_str())
        })
        .next()
        .ok_or("the field")?
        .focus();
    harness.run();
    Ok(())
}

/// The text of `note` as it is stored, and its format.
fn stored(store: &Store, note: &str) -> Result<(String, String), Box<dyn std::error::Error>> {
    let note = Notes::new(store).by_id(note)?.ok_or("the Note")?;
    Ok((note.text, note.text_format))
}

#[test]
fn a_formatted_note_reads_without_its_marks_on_its_card_and_in_the_editor() -> TestResult {
    let (store, note) = with_note("# Shop\n- **milk**\n1. eggs", MARKDOWN)?;
    Notes::new(&store).amend_as(&note, "Also ~~bread~~", MARKDOWN)?;
    let harness = window(&store, Selection::All, Some(&note));
    for words in ["Shop", "milk", "eggs", "Also bread"] {
        assert!(shows(&harness, words), "{words}");
    }
    for source in ["# Shop", "- **milk**", "**milk**", "Also ~~bread~~"] {
        assert!(!shows(&harness, source), "{source}");
    }
    // Not being edited, the editor shows it as it reads, not its field.
    assert!(!field(&harness, "# Shop\n- **milk**\n1. eggs"));
    Ok(())
}

#[test]
fn a_compact_card_shows_its_first_lines_as_they_read() -> TestResult {
    let (store, _) = with_note("## **Big** plan\n**second**\nthird\nfourth", MARKDOWN)?;
    let mut harness = window(&store, Selection::All, None);
    click(&mut harness, L10n::new("en").show_notes_compact())?;
    assert!(shows(&harness, "Big plan"));
    // The two lines after it, as they read (#189).
    assert!(shows(&harness, "second"));
    assert!(shows(&harness, "third"));
    assert!(!shows(&harness, "**second**"));
    assert!(!shows(&harness, "fourth"));
    Ok(())
}

#[test]
fn a_link_opens_only_to_a_web_or_mail_address() -> TestResult {
    let (store, note) = with_note(
        "[site](https://example.org) [mail](mailto:ann@example.org) [app](intent:x)",
        MARKDOWN,
    )?;
    let mut harness = editor(&store, &note);
    assert_eq!(links(&harness, "site"), 1);
    assert_eq!(links(&harness, "mail"), 1);
    assert_eq!(links(&harness, "app"), 0);
    harness
        .query_all_by_role_and_label(Role::Link, "site")
        .next()
        .ok_or("the link")?
        .click_accesskit();
    harness.step();
    let opened: Vec<_> = harness
        .output()
        .platform_output
        .commands
        .iter()
        .filter_map(|c| match c {
            OutputCommand::OpenUrl(open) => Some(open.url.clone()),
            _ => None,
        })
        .collect();
    assert_eq!(opened, ["https://example.org"]);
    Ok(())
}

/// The addresses the last frame of `harness` opened.
fn opened(harness: &Harness<'_, App>) -> Vec<String> {
    harness
        .output()
        .platform_output
        .commands
        .iter()
        .filter_map(|c| match c {
            OutputCommand::OpenUrl(open) => Some(open.url.clone()),
            _ => None,
        })
        .collect()
}

#[test]
fn a_bare_web_address_opens_in_a_formatted_text_but_in_code_or_a_link() -> TestResult {
    let (store, note) = with_note(
        "`https://a.org` [l](https://b.org) **https://c.org**, x\n```\nhttps://d.org\n```\n\
         | https://e.org | f |\n|---|---|",
        MARKDOWN,
    )?;
    let mut harness = editor(&store, &note);
    assert_eq!(links(&harness, "https://c.org"), 1);
    assert_eq!(links(&harness, "https://e.org"), 1);
    assert_eq!(links(&harness, "l"), 1);
    for none in ["https://a.org", "https://b.org", "https://d.org"] {
        assert_eq!(links(&harness, none), 0, "{none}");
    }
    harness
        .query_all_by_role_and_label(Role::Link, "https://c.org")
        .next()
        .ok_or("the address")?
        .click_accesskit();
    harness.step();
    assert_eq!(opened(&harness), ["https://c.org"]);
    Ok(())
}

#[test]
fn a_bare_web_address_opens_from_a_plain_card() -> TestResult {
    let store = Arc::new(device()?);
    Notes::new(&store).capture_as("see https://x.org/a?#b. #tag ☐", "plain", None, None)?;
    Notes::new(&store).capture_as("only https://y.org", "plain", None, None)?;
    let mut harness = window(&store, Selection::Unsorted, None);
    assert_eq!(links(&harness, "https://y.org"), 1);
    // A tag inside it is none.
    assert_eq!(links(&harness, "Search for #b"), 0);
    assert_eq!(links(&harness, "Search for #tag"), 1);
    harness
        .query_all_by_role_and_label(Role::Link, "https://x.org/a?#b")
        .next()
        .ok_or("the address on the card")?
        .click_accesskit();
    harness.step();
    assert_eq!(opened(&harness), ["https://x.org/a?#b"]);
    Ok(())
}

#[test]
fn a_click_on_a_formatted_text_edits_its_markdown() -> TestResult {
    let (store, note) = with_note("Buy **milk**", MARKDOWN)?;
    let mut harness = editor(&store, &note);
    assert!(shows(&harness, "Buy milk"));
    harness
        .query_all_by_role_and_label(Role::Button, "Edit")
        .last()
        .ok_or("the text")?
        .click_accesskit();
    harness.run();
    assert!(field(&harness, "Buy **milk**"));
    Ok(())
}

#[test]
fn the_format_bar_makes_a_plain_text_formatted_at_once() -> TestResult {
    let (store, note) = with_note("buy milk", "plain")?;
    let mut harness = editor(&store, &note);
    // A field never typed into has its cursor at the start: the first
    // word.
    format(&mut harness, "Bold")?;
    assert_eq!(
        stored(&store, &note)?,
        ("**buy** milk".into(), MARKDOWN.into())
    );
    assert!(field(&harness, "**buy** milk"));
    // The line's kind too, on the formatted text (obf-1189).
    format(&mut harness, "Line kind")?;
    harness
        .query_all_by_role_and_label(Role::RadioButton, "Bulleted list")
        .next()
        .ok_or("Bulleted list")?
        .click_accesskit();
    harness.run();
    assert!(field(&harness, "- **buy** milk"));
    Ok(())
}

#[test]
fn a_code_block_reads_as_written_without_its_fences() -> TestResult {
    let (store, note) = with_note("#a\n```bash\n**x** #tag\n# no\n```\nafter", MARKDOWN)?;
    let harness = editor(&store, &note);
    // Its lines in one label, as written; its fences nowhere.
    assert!(shows(&harness, "**x** #tag\n# no"));
    assert!(shows(&harness, "after"));
    for source in ["```bash", "```", "bash"] {
        assert!(!shows(&harness, source), "{source}");
    }
    // A compact card shows its lines one by one.
    let mut harness = window(&store, Selection::All, None);
    click(&mut harness, L10n::new("en").show_notes_compact())?;
    assert!(shows(&harness, "**x** #tag"));
    assert!(!shows(&harness, "```bash"));
    Ok(())
}

#[test]
fn a_compact_card_of_a_text_opening_with_a_code_block_starts_at_its_first_line() -> TestResult {
    let (store, _) = with_note("```sh\n\n  echo hi\n```\nmore", MARKDOWN)?;
    let mut harness = window(&store, Selection::All, None);
    click(&mut harness, L10n::new("en").show_notes_compact())?;
    // As written, its spaces at the start kept.
    assert!(shows(&harness, "  echo hi"));
    assert!(shows(&harness, "more"));
    Ok(())
}

#[test]
fn the_format_bar_puts_lines_into_a_code_block_and_takes_it_off() -> TestResult {
    let (store, note) = with_note("echo hi", "plain")?;
    let mut harness = editor(&store, &note);
    format(&mut harness, "Code block")?;
    assert_eq!(
        stored(&store, &note)?,
        ("```\necho hi\n```".into(), MARKDOWN.into())
    );
    assert!(field(&harness, "```\necho hi\n```"));
    // In the block it takes the fences off again.
    format(&mut harness, "Code block")?;
    assert!(field(&harness, "echo hi"));
    Ok(())
}

#[test]
fn ctrl_b_makes_the_word_bold() -> TestResult {
    let (store, note) = with_note("milk", "plain")?;
    let mut harness = editor(&store, &note);
    focus_field(&mut harness, "milk")?;
    harness.key_press_modifiers(Modifiers::COMMAND, Key::B);
    harness.run();
    assert_eq!(stored(&store, &note)?, ("**milk**".into(), MARKDOWN.into()));
    Ok(())
}

#[test]
fn ctrl_k_asks_for_the_words_link_and_opens_no_ask() -> TestResult {
    let (store, note) = with_note("docs here", "plain")?;
    // With the AI on, as Ctrl+K opened Ask before (obf-1188).
    store.set_ai_on(true)?;
    let mut harness = editor(&store, &note);
    focus_field(&mut harness, "docs here")?;
    // The cursor at the line's start, on "docs", where the field's own
    // Ctrl+K would delete the whole line; a real Ctrl, as the field asks
    // for one.
    harness.key_press(Key::Home);
    harness.run();
    harness.key_press_modifiers(Modifiers::CTRL | Modifiers::COMMAND, Key::K);
    harness.run();
    assert_ne!(harness.state().selection(), &Selection::Ask);
    // The Link dialog's field has the keyboard.
    harness.event(egui::Event::Text("example.org".into()));
    harness.run();
    click(&mut harness, "Set link")?;
    assert_eq!(
        stored(&store, &note)?,
        ("[docs](https://example.org) here".into(), MARKDOWN.into())
    );
    Ok(())
}

#[test]
fn ctrl_j_opens_ask_also_from_the_text_and_leaves_it_as_it_is() -> TestResult {
    let (store, note) = with_note("see docs", "plain")?;
    store.set_ai_on(true)?;
    let mut harness = editor(&store, &note);
    focus_field(&mut harness, "see docs")?;
    harness.key_press(Key::Home);
    harness.run();
    harness.key_press_modifiers(Modifiers::CTRL | Modifiers::COMMAND, Key::J);
    harness.run();
    assert_eq!(harness.state().selection(), &Selection::Ask);
    assert_eq!(stored(&store, &note)?, ("see docs".into(), "plain".into()));
    Ok(())
}

#[test]
fn a_shortcut_typed_makes_a_plain_text_formatted() -> TestResult {
    let (store, note) = with_note("Shop", "plain")?;
    let mut harness = editor(&store, &note);
    focus_field(&mut harness, "Shop")?;
    // The cursor at the end of the text.
    harness.event(egui::Event::Text("\n- ".into()));
    harness.run();
    let (_, format) = stored(&store, &note)?;
    assert_eq!(format, MARKDOWN);
    assert!(field(&harness, "Shop\n- "));
    Ok(())
}

#[test]
fn a_paste_with_a_format_makes_a_plain_text_formatted() -> TestResult {
    let (store, note) = with_note("Shop", "plain")?;
    let mut harness = editor(&store, &note);
    focus_field(&mut harness, "Shop")?;
    harness.event(egui::Event::Paste(" **now**".into()));
    harness.run();
    assert_eq!(
        stored(&store, &note)?,
        ("Shop **now**".into(), MARKDOWN.into())
    );
    Ok(())
}

/// The text of `note` as it shows, its boxes without their ids.
fn shown(store: &Store, note: &str) -> Result<String, Box<dyn std::error::Error>> {
    Ok(Notes::new(store)
        .by_id(note)?
        .ok_or("the Note")?
        .shown_text())
}

#[test]
fn a_task_list_item_typed_becomes_a_box_at_its_space() -> TestResult {
    let (store, note) = with_note("Shop", "plain")?;
    let mut harness = editor(&store, &note);
    focus_field(&mut harness, "Shop")?;
    // "- " makes it formatted, then the mark is typed.
    harness.event(egui::Event::Text("\n- ".into()));
    harness.run();
    harness.event(egui::Event::Text("[ ]".into()));
    harness.run();
    assert!(field(&harness, "Shop\n- [ ]"));
    harness.event(egui::Event::Text(" ".into()));
    harness.run();
    assert!(field(&harness, "Shop\n- ☐ "));
    // The cursor stays after the box.
    harness.event(egui::Event::Text("milk\n1. [x] eggs".into()));
    harness.run();
    assert!(field(&harness, "Shop\n- ☐ milk\n1. ✅ eggs"));
    harness.state_mut().select(Selection::All);
    harness.run();
    assert_eq!(shown(&store, &note)?, "Shop\n- ☐ milk\n1. ✅ eggs");
    let boxes = Notes::new(&store).by_id(&note)?.ok_or("the Note")?.boxes;
    assert_eq!(boxes.len(), 2);
    Ok(())
}

/// Return pressed in the field with the keyboard.
fn press_return(harness: &mut Harness<'_, App>) {
    harness.event(egui::Event::Key {
        key: Key::Enter,
        physical_key: None,
        pressed: true,
        repeat: false,
        modifiers: Modifiers::NONE,
    });
    harness.run();
}

#[test]
fn return_carries_a_box_on_and_ends_the_boxes_on_a_line_with_its_box_alone() -> TestResult {
    let (store, note) = with_note("Shop", "plain")?;
    let mut harness = editor(&store, &note);
    focus_field(&mut harness, "Shop")?;
    harness.event(egui::Event::Text("\n  ✅ milk".into()));
    harness.run();
    press_return(&mut harness);
    assert!(field(&harness, "Shop\n  ✅ milk\n  ☐ "));
    // The cursor after the new box.
    harness.event(egui::Event::Text("eggs".into()));
    harness.run();
    assert!(field(&harness, "Shop\n  ✅ milk\n  ☐ eggs"));
    press_return(&mut harness);
    press_return(&mut harness);
    assert!(field(&harness, "Shop\n  ✅ milk\n  ☐ eggs\n"));
    harness.event(egui::Event::Text("bread".into()));
    harness.run();
    assert!(field(&harness, "Shop\n  ✅ milk\n  ☐ eggs\nbread"));
    Ok(())
}

/// Shift+Enter pressed in the field with the keyboard.
fn press_shift_return(harness: &mut Harness<'_, App>) {
    harness.event(egui::Event::Key {
        key: Key::Enter,
        physical_key: None,
        pressed: true,
        repeat: false,
        modifiers: Modifiers::SHIFT,
    });
    harness.run();
}

/// The editor of the formatted Note `note`, its text `text` edited as
/// Markdown, the cursor at its end.
fn edit_at_end(harness: &mut Harness<'_, App>, text: &str) -> TestResult {
    harness
        .query_all_by_role_and_label(Role::Button, "Edit")
        .last()
        .ok_or("the text")?
        .click_accesskit();
    harness.run();
    focus_field(harness, text)?;
    harness.event(egui::Event::Key {
        key: Key::End,
        physical_key: None,
        pressed: true,
        repeat: false,
        modifiers: Modifiers::COMMAND,
    });
    harness.run();
    Ok(())
}

#[test]
fn enter_in_a_list_item_starts_the_next_item_and_ends_the_list_in_an_empty_one() -> TestResult {
    let (store, note) = with_note("- milk", MARKDOWN)?;
    let mut harness = editor(&store, &note);
    edit_at_end(&mut harness, "- milk")?;
    press_return(&mut harness);
    assert!(field(&harness, "- milk\n- "));
    // The cursor after the new mark.
    harness.event(egui::Event::Text("eggs".into()));
    harness.run();
    assert!(field(&harness, "- milk\n- eggs"));
    // Enter in the empty item ends the list.
    press_return(&mut harness);
    press_return(&mut harness);
    assert!(field(&harness, "- milk\n- eggs\n"));
    // A numbered item counts on.
    harness.event(egui::Event::Text("1. bread".into()));
    harness.run();
    press_return(&mut harness);
    assert!(field(&harness, "- milk\n- eggs\n1. bread\n2. "));
    press_return(&mut harness);
    assert!(field(&harness, "- milk\n- eggs\n1. bread\n"));
    // Shift+Enter breaks the line alone, also after a box.
    harness.event(egui::Event::Text("- ☐ tea".into()));
    harness.run();
    press_shift_return(&mut harness);
    assert!(field(&harness, "- milk\n- eggs\n1. bread\n- ☐ tea\n"));
    Ok(())
}

#[test]
fn enter_in_a_list_item_and_the_next_item_are_one_step() -> TestResult {
    // A line after the item, so no save trims what Enter put in.
    let (store, note) = with_note("- milk\nend", MARKDOWN)?;
    let mut harness = editor(&store, &note);
    edit_at_end(&mut harness, "- milk\nend")?;
    // Up from the end of the text, to the end of the item.
    harness.key_press(Key::ArrowUp);
    harness.run();
    harness.key_press(Key::End);
    harness.run();
    press_return(&mut harness);
    assert!(field(&harness, "- milk\n- \nend"));
    click(&mut harness, "Save")?;
    assert_eq!(stored(&store, &note)?.0, "- milk\n- \nend");
    click(&mut harness, "Undo")?;
    assert_eq!(stored(&store, &note)?.0, "- milk\nend");
    assert_eq!(harness.state().note_steps(), (false, true, false));
    Ok(())
}

/// Whether the field holding `text` has the keyboard.
fn field_focused(harness: &Harness<'_, App>, text: &str) -> bool {
    let text = text.to_string();
    harness
        .query_all_by(move |n| {
            n.role() == Role::MultilineTextInput
                && n.value().as_deref() == Some(text.as_str())
                && n.is_focused()
        })
        .next()
        .is_some()
}

#[test]
fn tab_and_shift_tab_move_an_item_in_and_out_and_elsewhere_tab_moves_on() -> TestResult {
    let (store, note) = with_note("- a\n- b", MARKDOWN)?;
    let mut harness = editor(&store, &note);
    edit_at_end(&mut harness, "- a\n- b")?;
    harness.key_press(Key::Tab);
    harness.run();
    assert!(field(&harness, "- a\n  - b"));
    // The keyboard stays in the field, the cursor where it was.
    harness.event(egui::Event::Text("c".into()));
    harness.run();
    assert!(field(&harness, "- a\n  - bc"));
    // Not past the third level.
    press_return(&mut harness);
    harness.key_press(Key::Tab);
    harness.run();
    harness.key_press(Key::Tab);
    harness.run();
    assert!(field(&harness, "- a\n  - bc\n    - "));
    assert!(field_focused(&harness, "- a\n  - bc\n    - "));
    harness.key_press_modifiers(Modifiers::SHIFT, Key::Tab);
    harness.run();
    harness.key_press_modifiers(Modifiers::SHIFT, Key::Tab);
    harness.run();
    assert!(field(&harness, "- a\n  - bc\n- "));
    assert!(field_focused(&harness, "- a\n  - bc\n- "));
    // On a line that is no item Tab moves the keyboard on, as before.
    press_return(&mut harness);
    harness.event(egui::Event::Text("x".into()));
    harness.run();
    assert!(field_focused(&harness, "- a\n  - bc\nx"));
    harness.key_press(Key::Tab);
    harness.run();
    // Left, the field keeps the text as it was, no tab put in.
    assert!(!field_focused(&harness, "- a\n  - bc\nx"));
    assert_eq!(stored(&store, &note)?.0, "- a\n  - bc\nx");
    Ok(())
}

#[test]
fn enter_in_an_item_further_in_keeps_its_level_and_in_an_empty_one_goes_out() -> TestResult {
    let (store, note) = with_note("- a\n  - b", MARKDOWN)?;
    let mut harness = editor(&store, &note);
    edit_at_end(&mut harness, "- a\n  - b")?;
    press_return(&mut harness);
    assert!(field(&harness, "- a\n  - b\n  - "));
    press_return(&mut harness);
    assert!(field(&harness, "- a\n  - b\n- "));
    press_return(&mut harness);
    assert!(field(&harness, "- a\n  - b\n"));
    Ok(())
}

#[test]
fn backspace_where_an_items_words_start_takes_its_mark_off() -> TestResult {
    let (store, note) = with_note("- a\n- milk", MARKDOWN)?;
    let mut harness = editor(&store, &note);
    edit_at_end(&mut harness, "- a\n- milk")?;
    // Elsewhere it deletes as it does.
    harness.key_press(Key::Backspace);
    harness.run();
    assert!(field(&harness, "- a\n- mil"));
    for key in [Key::Home, Key::ArrowRight, Key::ArrowRight] {
        harness.key_press(key);
        harness.run();
    }
    harness.key_press(Key::Backspace);
    harness.run();
    assert!(field(&harness, "- a\nmil"));
    // The cursor where the mark began.
    harness.event(egui::Event::Text("x".into()));
    harness.run();
    assert!(field(&harness, "- a\nxmil"));
    Ok(())
}

#[test]
fn a_number_typed_at_a_lines_start_makes_a_plain_text_formatted() -> TestResult {
    let (store, note) = with_note("Shop", "plain")?;
    let mut harness = editor(&store, &note);
    focus_field(&mut harness, "Shop")?;
    harness.event(egui::Event::Text("\n1. ".into()));
    harness.run();
    assert_eq!(stored(&store, &note)?.1, MARKDOWN);
    assert!(field(&harness, "Shop\n1. "));
    Ok(())
}

#[test]
fn pasted_task_list_items_become_boxes_but_in_code() -> TestResult {
    let (store, note) = with_note("Shop", MARKDOWN)?;
    let mut harness = editor(&store, &note);
    harness
        .query_all_by_role_and_label(Role::Button, "Edit")
        .last()
        .ok_or("the text")?
        .click_accesskit();
    harness.run();
    focus_field(&mut harness, "Shop")?;
    harness.event(egui::Event::Key {
        key: Key::End,
        physical_key: None,
        pressed: true,
        repeat: false,
        modifiers: Modifiers::COMMAND,
    });
    harness.run();
    harness.event(egui::Event::Paste(
        "\n- [ ] milk\n- [X] bread\n```\n- [ ] code\n```\n`- [ ] x`".into(),
    ));
    harness.run();
    let both = "Shop\n- ☐ milk\n- ✅ bread\n```\n- [ ] code\n```\n`- [ ] x`";
    assert!(field(&harness, both));
    harness.state_mut().select(Selection::All);
    harness.run();
    let note = Notes::new(&store).by_id(&note)?.ok_or("the Note")?;
    assert_eq!(note.shown_text(), both);
    assert_eq!(note.boxes.len(), 2);
    Ok(())
}

#[test]
fn a_plain_paste_keeps_a_plain_text_plain() -> TestResult {
    let (store, note) = with_note("Shop", "plain")?;
    let mut harness = editor(&store, &note);
    focus_field(&mut harness, "Shop")?;
    harness.event(egui::Event::Paste(" now".into()));
    harness.run();
    harness.state_mut().select(Selection::All);
    harness.run();
    assert_eq!(stored(&store, &note)?, ("Shop now".into(), "plain".into()));
    Ok(())
}

#[test]
fn a_link_gets_the_address_typed() -> TestResult {
    let (store, note) = with_note("docs here", "plain")?;
    let mut harness = editor(&store, &note);
    format(&mut harness, "Link")?;
    // The dialog's field has the keyboard.
    harness.event(egui::Event::Text("example.org".into()));
    harness.run();
    click(&mut harness, "Set link")?;
    assert_eq!(
        stored(&store, &note)?,
        ("[docs](https://example.org) here".into(), MARKDOWN.into())
    );
    Ok(())
}

#[test]
fn add_to_note_has_the_format_bar_without_the_mark() -> TestResult {
    let (store, note) = with_note("Shop", "plain")?;
    let mut harness = editor(&store, &note);
    // Its box shows once asked (obf-1072).
    click(&mut harness, "Add a part")?;
    // ☐ only over the Note's text, the rest over both fields.
    assert_eq!(
        harness
            .query_all_by_role_and_label(Role::Button, "Put in ☐")
            .count(),
        1
    );
    assert_eq!(
        harness
            .query_all_by_role_and_label(Role::Button, "Line kind")
            .count(),
        2
    );
    harness
        .get_by(|n| n.placeholder() == Some("What's new?"))
        .click();
    harness.run();
    harness.get_by(|n| n.is_focused()).type_text("milk");
    harness.run();
    amend_format(&mut harness, "Bold")?;
    assert_eq!(amend_field(&harness).as_deref(), Some("**milk**"));
    // The Note's text is left as it is.
    assert_eq!(stored(&store, &note)?, ("Shop".into(), "plain".into()));
    // A link goes on the field's text too.
    amend_format(&mut harness, "Link")?;
    harness.event(egui::Event::Text("example.org".into()));
    harness.run();
    click(&mut harness, "Set link")?;
    let added = amend_field(&harness).ok_or("the Amend field")?;
    assert!(added.contains("milk](https://example.org)"), "{added}");
    click(&mut harness, "Add")?;
    let sections = Notes::new(&store).sections(&note)?;
    assert_eq!(sections.len(), 1);
    assert_eq!(sections[0].text, added);
    assert_eq!(sections[0].text_format, MARKDOWN);
    // Added, its box goes (obf-1072).
    assert_eq!(amend_field(&harness), None);
    assert!(
        harness
            .query_all_by_role_and_label(Role::Button, "Add a part")
            .next()
            .is_some()
    );
    Ok(())
}

#[test]
fn the_text_fields_have_a_name_once_they_hold_text() -> TestResult {
    let (store, note) = with_note("buy milk", "plain")?;
    let mut harness = editor(&store, &note);
    let named = |harness: &Harness<'_, App>, name: &'static str| {
        harness
            .query_all_by_role_and_label(Role::MultilineTextInput, name)
            .filter_map(|n| n.value())
            .collect::<Vec<_>>()
    };
    assert_eq!(named(&harness, "Note text"), ["buy milk"]);
    // The quick note's, in its own dialog (#146).
    harness.state_mut().new_note();
    harness.run();
    assert_eq!(named(&harness, "Capture"), [""]);
    Ok(())
}

/// The size of the words in the windows of their own below.
const SIZE: f32 = 16.0;

/// Draws the formatted `text` as it reads, `width` wide, in a window of
/// its own.
fn reading(text: &'static str, width: f32) -> Harness<'static> {
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(width, 600.0))
        .build_ui(move |ui| {
            text_marks_view::formatted_label(
                ui,
                (text, MARKDOWN, &BoxLook::default()),
                (0, text.len()),
                (Some(SIZE), Color32::BLACK),
                false,
            );
        });
    harness.run();
    harness
}

/// Where the line that reads `label` lies.
fn line(harness: &Harness<'_>, label: &str) -> egui::Rect {
    harness.get_by_label(label).rect()
}

/// How much farther apart two rows lie than the font's own rows, for
/// [`LINE_HEIGHT`], measured on a line of one row.
fn extra(harness: &Harness<'_>, one_row: &str) -> f32 {
    LINE_HEIGHT * SIZE - line(harness, one_row).height()
}

#[test]
fn a_formatted_text_reads_with_room_by_the_kinds_of_its_lines() {
    let harness = reading(
        "# Head\nfirst\nsecond\n- one\n- two\n\nafter `F28` it",
        400.0,
    );
    let extra = extra(&harness, "first");
    assert!(extra > 0.0, "the font's own rows are lower than 1.5");
    let gap =
        |above: &str, below: &str| line(&harness, below).top() - line(&harness, above).bottom();
    let near = |got: f32, want: f32| (got - want).abs() <= 1.0;
    for (above, below, room) in [
        ("Head", "first", 0.3),
        ("first", "second", 0.5),
        ("second", "one", 0.5),
        ("one", "two", 0.2),
        // A blank line reads as room, not as a line.
        ("two", "after F28 it", BLANK_GAP),
    ] {
        let got = gap(above, below);
        assert!(near(got, extra + room * SIZE), "{above} to {below}: {got}");
    }
}

#[test]
fn a_wrapped_line_has_its_rows_one_and_a_half_sizes_apart() {
    let words = "calm words that go on over several rows of a narrow window";
    let harness = reading(words, 140.0);
    let laid = line(&harness, words);
    let row = harness
        .ctx
        .fonts_mut(|f| f.row_height(&FontId::proportional(SIZE)));
    // Its first row as high as the font's, each one after it 1.5 sizes.
    let rows = ((laid.height() - row) / (LINE_HEIGHT * SIZE)).round() + 1.0;
    assert!(rows >= 3.0, "{rows} rows");
    let want = row + (rows - 1.0) * LINE_HEIGHT * SIZE;
    assert!(
        (laid.height() - want).abs() <= 1.5,
        "{} for {want}",
        laid.height()
    );
}

#[test]
fn a_list_reads_three_levels_in_and_a_fourth_on_the_third() {
    let harness = reading(
        "- apple\n  - berry\n    - cherry\n      - damson\n- elder",
        400.0,
    );
    let left = |label: &str| line(&harness, label).left();
    assert!(left("berry") > left("apple"));
    assert!(left("cherry") > left("berry"));
    assert!((left("damson") - left("cherry")).abs() < 0.5);
    assert!((left("elder") - left("apple")).abs() < 0.5);
}

#[test]
fn the_gaps_go_by_the_kinds_of_two_lines() {
    use oldbrainfix_core::markdown::BlockKind::*;
    assert_eq!(line_gap(Paragraph, Paragraph), 0.5);
    assert_eq!(line_gap(Paragraph, Heading1), 0.8);
    assert_eq!(line_gap(Bullet, Heading2), 0.8);
    assert_eq!(line_gap(Heading1, Paragraph), 0.3);
    assert_eq!(line_gap(Bullet, Numbered), 0.2);
    assert_eq!(line_gap(Quote, Quote), 0.2);
    assert_eq!(line_gap(Bullet, Paragraph), 0.5);
    assert_eq!(line_gap(Code, Table), 0.5);
}

#[test]
fn code_lies_on_a_light_tint_of_the_texts_colour_in_light_and_dark() {
    for dark in [false, true] {
        let visuals = theme::visuals(dark);
        let tint = visuals.code_bg_color;
        assert_eq!(
            tint,
            theme::code_tint(visuals.widgets.noninteractive.fg_stroke.color)
        );
        let alpha = f32::from(tint.a()) / 255.0;
        assert!((alpha - theme::CODE_TINT).abs() < 0.01, "{alpha}");
    }
}

/// Lays out `text` as an edit field shows it in a window, its rows
/// spread as a formatted text reads.
fn spread_source(
    ctx: &egui::Context,
    text: &str,
    width: f32,
) -> (Arc<egui::Galley>, Vec<SourceLine>) {
    let font = FontId::proportional(SIZE);
    let colours = (
        Color32::BLACK,
        Color32::BLUE,
        Color32::GRAY,
        Color32::LIGHT_GRAY,
    );
    let (mut job, lines) = text_marks_view::source_job(text, font.clone(), colours, false);
    job.wrap.max_width = width;
    let galley = ctx.fonts_mut(|f| f.layout_job(job));
    let row = ctx.fonts_mut(|f| f.row_height(&font));
    let extra = (LINE_HEIGHT * SIZE - row).max(0.0);
    (source_spread(galley, &lines, SIZE, extra), lines)
}

#[test]
fn spread_rows_keep_every_characters_place() {
    let harness = Harness::builder()
        .with_accessibility_check(false)
        .build_ui(|_| {});
    let ctx = harness.ctx.clone();
    let font = FontId::proportional(SIZE);
    let mut job = LayoutJob::single_section(
        "ab\ncd ef gh ij kl mn op".into(),
        TextFormat::simple(font, Color32::BLACK),
    );
    job.wrap.max_width = 60.0;
    let laid = ctx.fonts_mut(|f| f.layout_job(job));
    let rows = laid.rows.len();
    assert!(rows >= 3, "{rows} rows");
    let apart = spread(
        laid.clone(),
        |line, first| if first { 10.0 * line as f32 } else { 3.0 },
    );
    // The second line's first row 10 lower, each row after it 3 more.
    let moved: Vec<f32> = laid
        .rows
        .iter()
        .zip(&apart.rows)
        .map(|(a, b)| b.pos.y - a.pos.y)
        .collect();
    let mut want = vec![0.0, 10.0];
    for i in 2..rows {
        want.push(10.0 + 3.0 * (i - 1) as f32);
    }
    assert_eq!(moved, want);
    let down = want.last().copied().unwrap_or_default();
    assert_eq!(apart.rect.height(), laid.rect.height() + down);
    assert_eq!(apart.mesh_bounds.max.y, laid.mesh_bounds.max.y + down);
    // A point on each row finds the character it found before.
    for (a, b) in laid.rows.iter().zip(&apart.rows) {
        let x = a.pos.x + 2.0;
        let was = laid.cursor_from_pos(egui::vec2(x, a.rect().center().y));
        let now = apart.cursor_from_pos(egui::vec2(x, b.rect().center().y));
        assert_eq!(was.index, now.index);
    }
}

#[test]
fn a_fields_code_block_rows_lie_together_and_a_tables_rows_keep_their_place() {
    let harness = Harness::builder()
        .with_accessibility_check(false)
        .build_ui(|_| {});
    let text = "intro\n```\nlet a = 1;\nlet b = 2;\n```\n| a | b |\n|---|---|\n| 1 | 2 |\n\nend";
    let (laid, lines) = spread_source(&harness.ctx, text, 400.0);
    assert_eq!(lines.get(2), Some(&SourceLine::Code));
    assert_eq!(lines.get(5), Some(&SourceLine::Table { first: true }));
    let top = |i: usize| laid.rows.get(i).map_or(f32::NAN, |r| r.rect().top());
    let bottom = |i: usize| laid.rows.get(i).map_or(f32::NAN, |r| r.rect().bottom());
    // Fence to code to code to fence: no room between.
    for i in 1..4 {
        assert_eq!(top(i + 1), bottom(i), "code row {i}");
    }
    // A table's rows after its first: none either.
    for i in 5..7 {
        assert_eq!(top(i + 1), bottom(i), "table row {i}");
    }
    // Before the code block and after the table: room.
    assert_eq!(lines.get(8), Some(&SourceLine::Blank));
    assert!(top(1) > bottom(0));
    assert!(top(8) > bottom(7));
}

#[test]
fn a_click_in_the_field_finds_the_line_it_lands_on() {
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(400.0, 300.0))
        .build_ui_state(
            |ui, text: &mut String| {
                let mut layouter = |ui: &egui::Ui, typed: &dyn egui::TextBuffer, width: f32| {
                    spread_source(ui.ctx(), typed.as_str(), width).0
                };
                TextEdit::multiline(text)
                    .frame(egui::Frame::NONE)
                    .margin(egui::Margin::ZERO)
                    .desired_width(f32::INFINITY)
                    .layouter(&mut layouter)
                    .show(ui);
            },
            "first\nsecond\nthird".to_string(),
        );
    harness.run();
    let (laid, _) = spread_source(&harness.ctx, "first\nsecond\nthird", 400.0);
    let field = harness.get_by_role(Role::MultilineTextInput).rect();
    let middle = laid
        .rows
        .get(1)
        .map(|r| r.rect().center())
        .expect("its second row");
    let at = field.min + egui::vec2(3.0, middle.y);
    for pressed in [true, false] {
        harness.input_mut().events.push(egui::Event::PointerButton {
            pos: at,
            button: egui::PointerButton::Primary,
            pressed,
            modifiers: Modifiers::NONE,
        });
        harness.run();
    }
    harness
        .input_mut()
        .events
        .push(egui::Event::Text("X".into()));
    harness.run();
    let typed = harness.state();
    assert_eq!(
        typed.lines().filter(|l| l.contains('X')).count(),
        1,
        "{typed}"
    );
    assert!(
        typed.lines().nth(1).is_some_and(|l| l.contains('X')),
        "{typed}"
    );
}
