//! A Section's ⋮ in the Note dialog (obf-1349): Delete moves an Amend's
//! Section to the trash, a merged Note there as a Note of its own, Undo
//! Merge makes it a Note of its own again; the window's undo takes each
//! back, and the trash lists an Amend's Section with its Restore.

use std::sync::Arc;

use egui::accesskit::Role;
use egui::{Key, Modifiers};
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::{Notes, Places, SigningKey, Store, text_format};
use oldbrainfix_gui::app::open_note_groups;
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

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

/// The window over `store` in English on `selection`, `note` open when
/// given.
fn window(store: &Arc<Store>, selection: Selection, note: Option<&str>) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), "en");
    app.select(selection);
    if let Some(note) = note {
        app.select_note(note);
    }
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

/// Opens the one Section's ⋮ and clicks its entry `label`.
fn pick(harness: &mut Harness<'_, App>, label: &str) -> TestResult {
    harness
        .query_all_by_label("More for this Section")
        .next()
        .ok_or("the Section's ⋮")?
        .click_accesskit();
    harness.run();
    harness
        .query_all_by_role_and_label(Role::Button, label)
        .last()
        .ok_or("the ⋮'s entry")?
        .click_accesskit();
    harness.run();
    Ok(())
}

/// The window's undo, the keyboard off the text first.
fn undo(harness: &mut Harness<'_, App>) {
    harness.key_press(Key::Escape);
    harness.run();
    harness.key_press_modifiers(Modifiers::COMMAND, Key::Z);
    harness.run();
}

#[test]
fn delete_moves_an_amends_section_to_the_trash_and_undo_brings_it_back() -> TestResult {
    let (store, note) = with_note("Plumber on Monday")?;
    let notes = Notes::new(&store);
    let key = notes.amend(&note, "Bring the key")?;
    let mut harness = window(&store, Selection::All, Some(&note));
    pick(&mut harness, "Delete")?;
    assert!(notes.sections(&note)?.is_empty());
    assert!(harness.query_by_label("More for this Section").is_none());
    let listed: Vec<String> = notes
        .trashed_sections()?
        .into_iter()
        .map(|t| t.section.id)
        .collect();
    assert_eq!(listed, vec![key.id.clone()]);
    undo(&mut harness);
    let back: Vec<String> = notes.sections(&note)?.into_iter().map(|s| s.id).collect();
    assert_eq!(back, vec![key.id]);
    Ok(())
}

/// A store with "Plumber on Monday" and "Plumber number 4711" merged
/// into it, and both ids.
fn with_merged() -> Result<(Arc<Store>, String, String), Box<dyn std::error::Error>> {
    let (store, into) = with_note("Plumber on Monday")?;
    let notes = Notes::new(&store);
    let merged = notes.capture("Plumber number 4711", None, None)?;
    notes.merge(&merged.id, &into)?;
    Ok((store, into, merged.id))
}

#[test]
fn undo_merge_in_a_merged_notes_menu_makes_it_its_own_and_undo_merges_it_again() -> TestResult {
    let (store, into, merged) = with_merged()?;
    let notes = Notes::new(&store);
    let mut harness = window(&store, Selection::All, Some(&into));
    pick(&mut harness, "Undo Merge")?;
    let alone = notes.by_id(&merged)?.ok_or("the Note")?;
    assert_eq!(alone.merged_into, None);
    assert!(!alone.is_trashed());
    undo(&mut harness);
    let again = notes.by_id(&merged)?.ok_or("the Note")?;
    assert_eq!(again.merged_into.as_deref(), Some(into.as_str()));
    Ok(())
}

#[test]
fn delete_in_a_merged_notes_menu_trashes_it_unmerged_and_undo_merges_it_again() -> TestResult {
    let (store, into, merged) = with_merged()?;
    let notes = Notes::new(&store);
    let mut harness = window(&store, Selection::All, Some(&into));
    pick(&mut harness, "Delete")?;
    let gone = notes.by_id(&merged)?.ok_or("the Note")?;
    assert_eq!(gone.merged_into, None);
    assert!(gone.is_trashed());
    undo(&mut harness);
    let back = notes.by_id(&merged)?.ok_or("the Note")?;
    assert!(!back.is_trashed());
    assert_eq!(back.merged_into.as_deref(), Some(into.as_str()));
    Ok(())
}

#[test]
fn a_note_in_the_trash_offers_no_menu_on_its_sections() -> TestResult {
    let (store, note) = with_note("Plumber on Monday")?;
    let notes = Notes::new(&store);
    notes.amend(&note, "Bring the key")?;
    notes.trash(&note)?;
    let harness = window(&store, Selection::Trash, Some(&note));
    assert!(harness.query_by_label("More for this Section").is_none());
    Ok(())
}

#[test]
fn the_trash_lists_a_deleted_section_with_its_note_and_restores_it() -> TestResult {
    let (store, note) = with_note("Plumber on Monday")?;
    let notes = Notes::new(&store);
    let key = notes.amend(&note, "Bring the key")?;
    notes.delete_section(&key.id)?;
    let mut harness = window(&store, Selection::Trash, None);
    assert!(harness.query_by_label("Bring the key").is_some());
    assert!(
        harness
            .query_by_label("Section of Plumber on Monday")
            .is_some()
    );
    harness
        .query_all_by_role_and_label(Role::Button, "Restore")
        .next()
        .ok_or("Restore")?
        .click_accesskit();
    harness.run();
    let back: Vec<String> = notes.sections(&note)?.into_iter().map(|s| s.id).collect();
    assert_eq!(back, vec![key.id]);
    assert!(harness.query_by_label("Bring the key").is_none());
    Ok(())
}
