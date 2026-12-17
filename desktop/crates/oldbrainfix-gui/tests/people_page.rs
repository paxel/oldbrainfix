//! The People page on the desktop (obf-1280): the Dashboard's People
//! leads there; its band's search finds Persons only, All lists them all
//! again; its actions make a New Person and import a vCard file; every
//! Person shows as a compact card, by name, and two selected export as
//! one vCard file or join into one (obf-1281).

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

/// Selects the cards of `names` on the People page, the first alone.
fn select(harness: &mut Harness<'_, App>, names: &[&str]) {
    for (i, name) in names.iter().enumerate() {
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
}

#[test]
fn join_two_persons_says_to_select_two_while_not_two_are() -> TestResult {
    let store = Arc::new(store()?);
    PersonNotes::new(&store).add("Anna", None)?;
    PersonNotes::new(&store).add("Ben", None)?;
    let mut harness = window(store.clone());
    harness
        .get_by_role_and_label(Role::Button, "Join two Persons")
        .click();
    harness.run();
    assert_eq!(
        harness.state().notice(),
        Some("Select the two Persons to join with Ctrl+click, then click Join two Persons.")
    );
    Ok(())
}

#[test]
fn two_persons_that_differ_in_nothing_join_at_once_and_ctrl_z_undoes_it() -> TestResult {
    let store = Arc::new(store()?);
    let anna = PersonNotes::new(&store).add("Anna", None)?;
    let copy = PersonNotes::new(&store).add("Anna", None)?;
    let mut harness = window(store.clone());
    let notes = Notes::new(&store);
    // Both cards are named Anna: the first, then the second.
    for (i, modifiers) in [Modifiers::NONE, Modifiers::COMMAND]
        .into_iter()
        .enumerate()
    {
        harness.run_steps(50);
        harness
            .query_all_by_role_and_label(Role::Button, "Anna")
            .nth(i)
            .unwrap()
            .click_modifiers(modifiers);
        harness.run();
    }
    harness
        .get_by_role_and_label(Role::Button, "Join two Persons")
        .click();
    harness.run();
    let trashed = |id: &str| notes.by_id(id).unwrap().unwrap().is_trashed();
    assert!(trashed(&anna) != trashed(&copy), "one went to the trash");
    assert_eq!(harness.state().notice(), Some("Persons joined"));
    harness.key_press_modifiers(Modifiers::COMMAND, egui::Key::Z);
    harness.run();
    assert!(!trashed(&anna) && !trashed(&copy), "both back");
    assert_eq!(harness.state().notice(), None);
    Ok(())
}

#[test]
fn two_persons_that_differ_join_with_what_the_dialog_picks() -> TestResult {
    use oldbrainfix_core::person_notes::keys;
    let store = Arc::new(store()?);
    let persons = PersonNotes::new(&store);
    let anna = persons.add("Anna", None)?;
    let ben = persons.add("Ben", None)?;
    persons.set_text(&anna, keys::COMPANY, Some("Rosengarten"))?;
    persons.set_text(&ben, keys::COMPANY, Some("Gartenbau"))?;
    let mut harness = window(store.clone());
    select(&mut harness, &["Anna", "Ben"]);
    harness
        .get_by_role_and_label(Role::Button, "Join two Persons")
        .click();
    harness.run();
    assert!(shows(&harness, "Gartenbau"));
    assert!(shows(&harness, "Company"));
    // Both for the Name, Right for the company: the second of each.
    harness
        .query_all_by_role_and_label(Role::RadioButton, "Both")
        .next()
        .unwrap()
        .click();
    harness.run();
    harness
        .query_all_by_role_and_label(Role::RadioButton, "Right")
        .nth(1)
        .unwrap()
        .click();
    harness.run();
    harness.get_by_role_and_label(Role::Button, "Join").click();
    harness.run();
    let notes = Notes::new(&store);
    assert_eq!(notes.by_id(&anna)?.unwrap().text, "Anna\nBen");
    assert_eq!(
        persons.by_note(&anna)?.unwrap().company.as_deref(),
        Some("Gartenbau")
    );
    assert!(notes.by_id(&ben)?.unwrap().is_trashed());
    Ok(())
}

/// A red 1×1 PNG, the picture of one of two Persons.
const RED: [u8; 69] = [
    0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d, 0x49, 0x48, 0x44, 0x52,
    0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x02, 0x00, 0x00, 0x00, 0x90, 0x77, 0x53,
    0xde, 0x00, 0x00, 0x00, 0x0c, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9c, 0x63, 0x38, 0xc1, 0xc0, 0x00,
    0x00, 0x02, 0x5c, 0x00, 0xc9, 0x43, 0xc8, 0x12, 0x46, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4e,
    0x44, 0xae, 0x42, 0x60, 0x82,
];

#[test]
fn two_persons_of_two_pictures_show_both_and_the_one_picked_is_the_picture() -> TestResult {
    // obf-1319: the copies of a contact had different pictures. The
    // second picture is no PNG: the dialog shows the photo icon for it.
    let store = Arc::new(store()?);
    let (notes, persons) = (Notes::new(&store), PersonNotes::new(&store));
    let anna = persons.add("Anna", None)?;
    let copy = persons.add("Anna B", None)?;
    let mine = notes.add_photo(&anna, &RED)?;
    let theirs = notes.add_photo(&copy, &[0x89, 0x50, 0x4e, 0x47, 2])?;
    let mut harness = window(store.clone());
    select(&mut harness, &["Anna", "Anna B"]);
    harness
        .get_by_role_and_label(Role::Button, "Join two Persons")
        .click();
    harness.run();
    assert!(shows(&harness, "Picture"));
    // Name first, then Picture, which offers no Both.
    assert_eq!(
        harness
            .query_all_by_role_and_label(Role::RadioButton, "Both")
            .count(),
        1
    );
    harness
        .query_all_by_role_and_label(Role::RadioButton, "Right")
        .nth(1)
        .unwrap()
        .click();
    harness.run();
    harness.get_by_role_and_label(Role::Button, "Join").click();
    harness.run();
    let kept = if notes.by_id(&anna)?.unwrap().is_trashed() {
        &copy
    } else {
        &anna
    };
    let mut photos = notes.by_id(kept)?.unwrap().photos;
    photos.sort();
    let mut both = vec![mine.clone(), theirs.clone()];
    both.sort();
    assert_eq!(photos, both);
    let picked = if kept == &anna { theirs } else { mine };
    assert_eq!(persons.by_note(kept)?.unwrap().photo, Some(picked));
    Ok(())
}

#[test]
fn two_persons_that_may_not_be_joined_stay_and_the_notice_says_why() -> TestResult {
    let store = Arc::new(store()?);
    let house = Places::new(&store).add_area("Household")?;
    let area = store.share(&house.id)?;
    let anna = PersonNotes::new(&store).add("Anna", Some(&area))?;
    let ben = PersonNotes::new(&store).add("Ben", None)?;
    let mut harness = window(store.clone());
    select(&mut harness, &["Anna", "Ben"]);
    harness
        .get_by_role_and_label(Role::Button, "Join two Persons")
        .click();
    harness.run();
    assert_eq!(
        harness.state().notice(),
        Some(
            "These two cannot be joined: they are in different Areas, one of them a Shared Area. \
             File them in the same Area first."
        )
    );
    let notes = Notes::new(&store);
    assert!(!notes.by_id(&anna)?.unwrap().is_trashed());
    assert!(!notes.by_id(&ben)?.unwrap().is_trashed());
    Ok(())
}
