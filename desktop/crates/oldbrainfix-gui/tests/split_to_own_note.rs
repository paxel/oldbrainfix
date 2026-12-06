//! A Plain Note's parts on their own (obf-1236): Split to own Note in
//! the right-click menu of marked text makes it a Note of its own, and
//! "Moved to its own Note" at the top offers Open and Undo, which puts
//! the text back and the new Note in the trash; each editable Section
//! has its own Text format button beside its meta line, which changes
//! that Section alone, one step of the Note's Undo.

use oldbrainfix_gui::app::open_note_groups;
use std::sync::Arc;

use egui::accesskit::Role;
use egui::text::{CCursor, CCursorRange};
use egui::widgets::text_edit::TextEditState;
use egui::{Key, Modifiers};
use egui_kittest::Harness;
use egui_kittest::kittest::{NodeT, Queryable};
use oldbrainfix_core::{Notes, Places, SigningKey, Store, text_format};
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

const TEXT: &str = "First line\nSecond line\nThird line";

/// A store with the Plain Note `text` filed in "Work", and its id.
fn with_note(text: &str) -> Result<(Arc<Store>, String), Box<dyn std::error::Error>> {
    let store = Store::in_memory(Box::new(chrono::Utc::now), || {
        Ok(SigningKey::from_seed([5; 32]))
    })?;
    open_note_groups(&store)?;
    let work = Places::new(&store).add_area("Work")?;
    let note = Notes::new(&store).capture_as(text, text_format::PLAIN, Some(&work.id), None)?;
    Ok((Arc::new(store), note.id))
}

/// The window over `store` in English on All Notes, `note` open.
fn window(store: &Arc<Store>, note: &str) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), "en");
    app.select(Selection::All);
    app.select_note(note);
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 1000.0))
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

/// The text field holding `text`.
fn field<'a>(harness: &'a Harness<'_, App>, text: &str) -> Option<egui_kittest::Node<'a>> {
    let text = text.to_string();
    harness
        .query_all_by(move |n| {
            matches!(n.role(), Role::MultilineTextInput | Role::TextInput)
                && n.value().as_deref() == Some(text.as_str())
        })
        .next()
}

/// The menu's entry `label`, the last so named.
fn entry<'a>(harness: &'a Harness<'_, App>, label: &'a str) -> Option<egui_kittest::Node<'a>> {
    harness
        .query_all_by_role_and_label(Role::Button, label)
        .last()
}

/// Marks the characters `from..to` of the field `id` holding `value`
/// and right-clicks the marked text.
fn mark_and_right_click(
    harness: &mut Harness<'_, App>,
    (id, value): (egui::Id, &str),
    (from, to): (usize, usize),
) -> TestResult {
    let mut state = TextEditState::load(&harness.ctx, id).unwrap_or_default();
    state.cursor.set_char_range(Some(CCursorRange::two(
        CCursor::new(from),
        CCursor::new(to),
    )));
    state.store(&harness.ctx, id);
    harness.ctx.memory_mut(|m| m.request_focus(id));
    harness.run();
    field(harness, value).ok_or("the field")?.click_secondary();
    harness.run();
    Ok(())
}

/// The field of the text of the Note `note`.
fn note_field(note: &str) -> egui::Id {
    egui::Id::unique(("note text", &note.to_string()))
}

/// Marks the first two lines of the Note `note`'s field holding
/// [`TEXT`], its line break after them too, and right-clicks them.
fn mark_two_lines_and_right_click(harness: &mut Harness<'_, App>, note: &str) -> TestResult {
    mark_and_right_click(harness, (note_field(note), TEXT), (0, 23))
}

/// Picks Split to own Note in the menu open.
fn split(harness: &mut Harness<'_, App>) -> TestResult {
    entry(harness, "Split to own Note")
        .ok_or("Split to own Note in the menu")?
        .click();
    harness.run();
    Ok(())
}

fn listed(store: &Store) -> Result<Vec<(String, String)>, Box<dyn std::error::Error>> {
    Ok(Notes::new(store)
        .all()?
        .into_iter()
        .filter(|n| !n.is_trashed())
        .map(|n| (n.id, n.text))
        .collect())
}

#[test]
fn split_to_own_note_makes_the_marked_lines_a_note_and_undo_puts_them_back() -> TestResult {
    let (store, note) = with_note(TEXT)?;
    let mut harness = window(&store, &note);
    // Nothing marked: no Split to own Note.
    field(&harness, TEXT)
        .ok_or("the Note's field")?
        .click_secondary();
    harness.run();
    assert!(entry(&harness, "Select all").is_some());
    assert!(entry(&harness, "Split to own Note").is_none());
    harness.key_press(Key::Escape);
    harness.run();
    // All of it marked: none either, nothing would stay.
    harness.key_press_modifiers(Modifiers::COMMAND, Key::A);
    harness.run();
    field(&harness, TEXT)
        .ok_or("the Note's field")?
        .click_secondary();
    harness.run();
    assert!(entry(&harness, "Split to own Note").is_none());
    harness.key_press(Key::Escape);
    harness.run();

    mark_two_lines_and_right_click(&mut harness, &note)?;
    entry(&harness, "Split to own Note")
        .ok_or("Split to own Note in the menu")?
        .click();
    harness.run();
    let notes = Notes::new(&store);
    assert_eq!(notes.by_id(&note)?.ok_or("the Note")?.text, "Third line");
    let made = listed(&store)?
        .into_iter()
        .find(|(id, _)| *id != note)
        .ok_or("the Note split off")?;
    assert_eq!(made.1, "First line\nSecond line");
    let made_note = notes.by_id(&made.0)?.ok_or("the new Note")?;
    let work = notes.by_id(&note)?.ok_or("the Note")?.place;
    assert_eq!(made_note.place, work);
    // The field holds what is left, and the top offers Open and Undo.
    assert!(field(&harness, "Third line").is_some());
    assert!(harness.query_by_label("Moved to its own Note").is_some());
    assert!(entry(&harness, "Open").is_some());
    // The offer's Undo, not the greyed one of the Note's steps.
    harness
        .query_all_by_role_and_label(Role::Button, "Undo")
        .find(|n| !n.accesskit_node().is_disabled())
        .ok_or("Undo at the top")?
        .click();
    harness.run();
    assert_eq!(notes.by_id(&note)?.ok_or("the Note")?.text, TEXT);
    assert!(notes.by_id(&made.0)?.ok_or("the new Note")?.is_trashed());
    assert!(field(&harness, TEXT).is_some());
    assert!(harness.query_by_label("Moved to its own Note").is_none());
    Ok(())
}

#[test]
fn open_shows_the_note_split_off_and_ctrl_z_undoes_the_split() -> TestResult {
    let (store, note) = with_note(TEXT)?;
    let mut harness = window(&store, &note);
    mark_two_lines_and_right_click(&mut harness, &note)?;
    entry(&harness, "Split to own Note")
        .ok_or("Split to own Note in the menu")?
        .click();
    harness.run();
    entry(&harness, "Open").ok_or("Open at the top")?.click();
    harness.run();
    assert!(field(&harness, "First line\nSecond line").is_some());
    assert!(harness.query_by_label("Moved to its own Note").is_none());
    // Ctrl+Z still takes the split back.
    harness.key_press(Key::Escape);
    harness.run();
    harness.key_press_modifiers(Modifiers::COMMAND, Key::Z);
    harness.run();
    let notes = Notes::new(&store);
    assert_eq!(notes.by_id(&note)?.ok_or("the Note")?.text, TEXT);
    assert_eq!(listed(&store)?.len(), 1);
    Ok(())
}

#[test]
fn a_sections_format_button_makes_only_that_section_code() -> TestResult {
    let (store, note) = with_note("Notes")?;
    let notes = Notes::new(&store);
    let section = notes.amend(&note, "echo hi")?;
    let mut harness = window(&store, &note);
    harness
        .query_all_by_label("Text format of this Section")
        .next()
        .ok_or("the Section's format button")?
        .click_accesskit();
    harness.run();
    harness
        .query_all_by_role_and_label(Role::RadioButton, "Code")
        .next()
        .ok_or("Code in the dialog")?
        .click_accesskit();
    harness.run();
    let now = notes.section_by_id(&section.id)?.ok_or("the Section")?;
    assert_eq!(now.text_format, text_format::CODE);
    assert_eq!(now.text, "echo hi");
    let own = notes.by_id(&note)?.ok_or("the Note")?;
    assert_eq!(own.text_format, text_format::PLAIN);
    // The Note's badge still names its own text's format.
    assert!(harness.query_by_label("Text format: Plain text").is_some());
    // One step of the Note's Undo takes it back.
    harness.key_press_modifiers(Modifiers::COMMAND, Key::Z);
    harness.run();
    let back = notes.section_by_id(&section.id)?.ok_or("the Section")?;
    assert_eq!(back.text_format, text_format::PLAIN);
    Ok(())
}

#[test]
fn what_is_typed_and_not_yet_saved_is_split_where_it_was_marked() -> TestResult {
    let (store, note) = with_note(TEXT)?;
    let mut harness = window(&store, &note);
    // A blank line and a line typed at the start, not saved.
    let id = note_field(&note);
    let mut state = TextEditState::load(&harness.ctx, id).unwrap_or_default();
    state
        .cursor
        .set_char_range(Some(CCursorRange::one(CCursor::new(0))));
    state.store(&harness.ctx, id);
    harness.ctx.memory_mut(|m| m.request_focus(id));
    harness.run();
    harness.get_by(|n| n.is_focused()).type_text("\nIntro\n");
    harness.run();
    let typed = format!("\nIntro\n{TEXT}");
    assert!(field(&harness, &typed).is_some());
    mark_and_right_click(&mut harness, (id, &typed), (7, 30))?;
    split(&mut harness)?;
    let notes = Notes::new(&store);
    assert_eq!(
        notes.by_id(&note)?.ok_or("the Note")?.text,
        "Intro\nThird line"
    );
    let made = listed(&store)?
        .into_iter()
        .find(|(id, _)| *id != note)
        .ok_or("the Note split off")?;
    assert_eq!(made.1, "First line\nSecond line");
    Ok(())
}

#[test]
fn a_sections_marked_text_is_split_off_and_undo_puts_it_back() -> TestResult {
    let (store, note) = with_note("Notes")?;
    let notes = Notes::new(&store);
    let section = notes.amend(&note, "One\nTwo\nThree")?;
    let mut harness = window(&store, &note);
    let id = egui::Id::unique(("section text", &section.id));
    mark_and_right_click(&mut harness, (id, "One\nTwo\nThree"), (0, 8))?;
    split(&mut harness)?;
    let now = notes.section_by_id(&section.id)?.ok_or("the Section")?;
    assert_eq!(now.text, "Three");
    assert_eq!(notes.by_id(&note)?.ok_or("the Note")?.text, "Notes");
    let made = listed(&store)?
        .into_iter()
        .find(|(id, _)| *id != note)
        .ok_or("the Note split off")?;
    assert_eq!(made.1, "One\nTwo");
    assert!(field(&harness, "Three").is_some());
    harness.key_press(Key::Escape);
    harness.run();
    harness.key_press_modifiers(Modifiers::COMMAND, Key::Z);
    harness.run();
    let back = notes.section_by_id(&section.id)?.ok_or("the Section")?;
    assert_eq!(back.text, "One\nTwo\nThree");
    assert!(notes.by_id(&made.0)?.ok_or("the new Note")?.is_trashed());
    Ok(())
}
