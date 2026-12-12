//! The People page on the desktop (obf-1280): the Dashboard's People
//! leads there; its band's search finds Persons only, All lists them all
//! again; its actions make a New Person and import a vCard file; every
//! Person shows as a compact card, by name, and two selected export as
//! one vCard file.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing,
    clippy::arithmetic_side_effects
)]

use std::path::PathBuf;
use std::sync::Arc;

use egui::Modifiers;
use egui::accesskit::Role;
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::person_notes::PersonNotes;
use oldbrainfix_core::vcards::PersonCards;
use oldbrainfix_core::{Notes, OwnProfile, Places, SigningKey, Store, parse_time};
use oldbrainfix_gui::app::open_note_groups;
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

fn store() -> Result<Store, Box<dyn std::error::Error>> {
    let now = parse_time("2026-12-11T09:00:00.000Z")?;
    let store = Store::in_memory(Box::new(move || now), || Ok(SigningKey::from_seed([5; 32])))?;
    OwnProfile::new(&store).apply_defaults("Ann", None)?;
    open_note_groups(&store)?;
    Ok(store)
}

fn harness(app: App) -> Harness<'static, App> {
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
    harness
}

fn window(store: impl Into<Arc<Store>>) -> Harness<'static, App> {
    let mut app = App::new(store.into(), "en");
    app.select(Selection::People);
    harness(app)
}

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label(label).next().is_some()
}

/// The texts of the Notes the list shows, in its order.
fn shown(harness: &Harness<'_, App>, store: &Store) -> Vec<String> {
    let notes = Notes::new(store);
    harness
        .state()
        .shown_notes()
        .iter()
        .map(|id| notes.by_id(id).unwrap().unwrap().text)
        .collect()
}

#[test]
fn the_dashboards_people_leads_to_it() -> TestResult {
    let mut app = App::new(store()?, "en");
    app.select(Selection::Dashboard);
    let mut harness = harness(app);
    harness.query_all_by_label("People").last().unwrap().click();
    harness.run();
    assert_eq!(harness.state().selection(), &Selection::People);
    Ok(())
}

#[test]
fn it_lists_every_person_by_name_and_nothing_else() -> TestResult {
    let store = Arc::new(store()?);
    let work = Places::new(&store).add_area("Work")?;
    PersonNotes::new(&store).add("Zoe", None)?;
    PersonNotes::new(&store).add("Anna", Some(&work.id))?;
    Notes::new(&store).capture("Anna is no Person", None, None)?;
    let harness = window(store.clone());
    assert_eq!(shown(&harness, &store), ["Anna", "Zoe"]);
    assert!(shows(&harness, "All"));
    assert!(shows(&harness, "New Person"));
    assert!(shows(&harness, "Import a vCard file"));
    // No person filter: a Person is no one's Note.
    assert!(!shows(&harness, "Show Notes by…"));
    Ok(())
}

#[test]
fn its_search_finds_persons_only_and_all_lists_them_again() -> TestResult {
    let store = Arc::new(store()?);
    PersonNotes::new(&store).add("Anna", None)?;
    PersonNotes::new(&store).add("Ben", None)?;
    Notes::new(&store).capture("Ben bought milk", None, None)?;
    let mut harness = window(store.clone());
    harness.state_mut().set_query("Ben");
    harness.run();
    assert_eq!(shown(&harness, &store), ["Ben"]);

    harness.state_mut().set_query("Nobody");
    harness.run();
    assert!(shows(&harness, "No Person matches."));
    harness.get_by_role_and_label(Role::Button, "All").click();
    harness.run();
    assert_eq!(harness.state().query(), "");
    assert_eq!(shown(&harness, &store), ["Anna", "Ben"]);
    Ok(())
}

#[test]
fn with_none_it_says_how_to_get_some() -> TestResult {
    let harness = window(store()?);
    assert!(shows(
        &harness,
        "No People yet. Import them or make a New Person."
    ));
    Ok(())
}

#[test]
fn new_person_makes_a_person_in_the_area_for_people() -> TestResult {
    let store = Arc::new(store()?);
    let area = PersonNotes::new(&store).make_people_area("People", None)?;
    let mut harness = window(store.clone());
    harness
        .get_by_role_and_label(Role::Button, "New Person")
        .click();
    harness.run();
    // The name field has the keyboard.
    harness.get_by(|n| n.is_focused()).type_text("Carla");
    harness.run();
    harness
        .get_by_role_and_label(Role::Button, "Create")
        .click();
    harness.run();
    let notes = Notes::new(&store);
    let made: Vec<String> = PersonCards::new(&store)
        .persons()?
        .into_iter()
        .filter(|id| notes.by_id(id).unwrap().unwrap().text == "Carla")
        .collect();
    assert_eq!(made.len(), 1);
    let note = notes.by_id(&made[0])?.unwrap();
    assert_eq!(note.place.as_deref(), Some(area.id.as_str()));
    assert!(shown(&harness, &store).contains(&"Carla".to_string()));
    Ok(())
}

#[test]
fn two_selected_export_as_one_vcard_file() -> TestResult {
    let store = Arc::new(store()?);
    PersonNotes::new(&store).add("Anna", None)?;
    PersonNotes::new(&store).add("Ben", None)?;
    PersonNotes::new(&store).add("Carla", None)?;
    let dir = tempfile::tempdir()?;
    let save = dir.path().join("people.vcf");
    let saved = save.clone();
    let mut app = App::new(store.clone(), "en");
    app.set_vcard_files(
        Box::new(|_| None::<PathBuf>),
        Box::new(move |_, _| Some(saved.clone())),
    );
    app.select(Selection::People);
    let mut harness = harness(app);
    for (i, name) in ["Anna", "Carla"].iter().enumerate() {
        let modifiers = if i == 0 {
            Modifiers::NONE
        } else {
            Modifiers::COMMAND
        };
        harness.run_steps(50);
        harness
            .get_by_role_and_label(Role::Button, name)
            .click_modifiers(modifiers);
        harness.run();
    }
    harness
        .get_by_role_and_label(Role::Button, "Export people as vCard")
        .click();
    harness.run();
    let written = std::fs::read_to_string(&save)?;
    assert!(written.contains("FN:Anna"));
    assert!(written.contains("FN:Carla"));
    assert!(!written.contains("FN:Ben"));
    Ok(())
}
