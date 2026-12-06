//! A taken Area or Topic name in the window's dialogs (obf-1220): New
//! Area, New Topic and the rename of an Area say under the field, as it
//! is typed, that another place on the same level is called so, whatever
//! its case and the spaces at its ends, as stored or as shown, and grey
//! out their button, Enter making nothing; the renamed place's own names
//! stay free; and a name a sync brought in meanwhile keeps the dialog
//! open with the text and the reason.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing
)]

use egui::accesskit::Role;
use egui::{Key, Modifiers};
use egui_kittest::kittest::{NodeT, Queryable};
use egui_kittest::{Harness, Node};
use oldbrainfix_core::{Area, Places, SigningKey, Store};
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

const AREA_TAKEN: &str = "Another Area is called so already.";
const TOPIC_TAKEN: &str = "Another Topic of this Area is called so already.";

/// Household with its Topic Repairs, and Garden with its Topic Tools.
fn store() -> Result<Store, Box<dyn std::error::Error>> {
    let store = Store::in_memory(Box::new(chrono::Utc::now), || {
        Ok(SigningKey::from_seed([7; 32]))
    })?;
    let places = Places::new(&store);
    let household = places.add_area("Household")?;
    places.add_topic(&household.id, "Repairs")?;
    let garden = places.add_area("Garden")?;
    places.add_topic(&garden.id, "Tools")?;
    Ok(store)
}

fn window(store: Store, language: &str, selection: Selection) -> Harness<'static, App> {
    let mut app = App::new(store, language);
    app.select(selection);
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

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label(label).next().is_some()
}

/// The last button named `label`: the dialog's, over the window's.
fn button<'a>(harness: &'a Harness<'_, App>, label: &'a str) -> Node<'a> {
    match harness
        .query_all_by_role_and_label(Role::Button, label)
        .next_back()
    {
        Some(node) => node,
        None => panic!("no {label}"),
    }
}

fn greyed(harness: &Harness<'_, App>, label: &str) -> bool {
    button(harness, label).accesskit_node().is_disabled()
}

/// The text field holding `value`.
fn field_with(harness: &Harness<'_, App>, value: &str) -> bool {
    harness
        .query_all_by(|n| n.role() == Role::TextInput && n.value().as_deref() == Some(value))
        .next()
        .is_some()
}

/// Replaces what the field with the keyboard holds by `text`.
fn retype(harness: &mut Harness<'_, App>, text: &str) {
    harness.key_press_modifiers(Modifiers::COMMAND, Key::A);
    harness.key_press(Key::Backspace);
    harness.run();
    harness.get_by(|n| n.is_focused()).type_text(text);
    harness.run();
}

/// Picks `entry` of the ⋮ of the band of the Area shown.
fn pick(harness: &mut Harness<'_, App>, entry: &str) {
    harness.get_by_label("More for this Area").click();
    harness.run();
    match harness.get_all_by_label(entry).last() {
        Some(node) => node.click_accesskit(),
        None => panic!("no {entry}"),
    }
    harness.run();
}

fn areas(harness: &Harness<'_, App>) -> Result<Vec<Area>, Box<dyn std::error::Error>> {
    Ok(Places::new(harness.state().store()).areas()?)
}

fn id_of(harness: &Harness<'_, App>, name: &str) -> Result<String, Box<dyn std::error::Error>> {
    let area = areas(harness)?.into_iter().find(|a| a.name == name);
    Ok(area.ok_or_else(|| format!("no {name}"))?.id)
}

#[test]
fn a_taken_area_name_greys_create_and_says_why_as_it_is_typed() -> TestResult {
    let mut harness = window(store()?, "en", Selection::Agenda);
    button(&harness, "New Area").click_accesskit();
    harness.run();
    assert!(!shows(&harness, AREA_TAKEN));
    retype(&mut harness, "HOUSEHOLD ");
    assert!(shows(&harness, AREA_TAKEN));
    assert!(greyed(&harness, "Create"));
    // Neither Enter nor Ctrl+Enter makes it; the text stays.
    harness.key_press(Key::Enter);
    harness.run();
    harness.key_press_modifiers(Modifiers::COMMAND, Key::Enter);
    harness.run();
    assert!(field_with(&harness, "HOUSEHOLD "));
    assert!(shows(&harness, AREA_TAKEN));
    assert_eq!(areas(&harness)?.len(), 2);
    // A Topic's name is no Area's.
    retype(&mut harness, "repairs");
    assert!(!shows(&harness, AREA_TAKEN));
    assert!(!greyed(&harness, "Create"));
    button(&harness, "Create").click_accesskit();
    harness.run();
    assert!(!field_with(&harness, "repairs"));
    assert_eq!(areas(&harness)?.len(), 3);
    Ok(())
}

#[test]
fn a_topic_name_is_taken_in_its_own_area_only() -> TestResult {
    let store = store()?;
    let household = Places::new(&store)
        .areas()?
        .into_iter()
        .find(|a| a.name == "Household")
        .ok_or("Household")?
        .id;
    let mut harness = window(store, "en", Selection::Place(household.clone()));
    pick(&mut harness, "New Topic");
    retype(&mut harness, " repairs");
    assert!(shows(&harness, TOPIC_TAKEN));
    assert!(greyed(&harness, "Create"));
    harness.key_press(Key::Enter);
    harness.run();
    assert!(field_with(&harness, " repairs"));
    // Garden's Topic is no Topic of Household.
    retype(&mut harness, "Tools");
    assert!(!shows(&harness, TOPIC_TAKEN));
    harness.key_press(Key::Enter);
    harness.run();
    assert!(!field_with(&harness, "Tools"));
    let topics = Places::new(harness.state().store()).topics(&household)?;
    let names: Vec<&str> = topics.iter().map(|t| t.name.as_str()).collect();
    assert_eq!(names.len(), 2);
    assert!(names.contains(&"Repairs") && names.contains(&"Tools"));
    Ok(())
}

#[test]
fn a_rename_keeps_the_places_own_name_free() -> TestResult {
    let store = store()?;
    let household = Places::new(&store)
        .areas()?
        .into_iter()
        .find(|a| a.name == "Household")
        .ok_or("Household")?
        .id;
    let mut harness = window(store, "en", Selection::Place(household.clone()));
    harness.key_press(Key::F2);
    harness.run();
    assert!(field_with(&harness, "Household"));
    retype(&mut harness, "garden");
    assert!(shows(&harness, AREA_TAKEN));
    assert!(greyed(&harness, "Save"));
    retype(&mut harness, "HOUSEHOLD");
    assert!(!shows(&harness, AREA_TAKEN));
    button(&harness, "Save").click_accesskit();
    harness.run();
    assert!(!field_with(&harness, "HOUSEHOLD"));
    let area = Places::new(harness.state().store())
        .area_by_id(&household)?
        .ok_or("the Area")?;
    assert_eq!(area.name, "HOUSEHOLD");
    Ok(())
}

#[test]
fn a_starters_translated_name_is_taken_and_its_own_when_renamed() -> TestResult {
    let store = Store::in_memory(Box::new(chrono::Utc::now), || {
        Ok(SigningKey::from_seed([7; 32]))
    })?;
    Places::new(&store).plant_starter_set(&["household"])?;
    let mut harness = window(store, "de", Selection::Agenda);
    button(&harness, "Neuer Bereich").click_accesskit();
    harness.run();
    let taken = "Ein anderer Bereich heißt schon so.";
    // As shown and as stored.
    for name in ["haushalt", "Household"] {
        retype(&mut harness, name);
        assert!(shows(&harness, taken), "{name}");
        assert!(greyed(&harness, "Anlegen"), "{name}");
    }
    harness.key_press(Key::Escape);
    harness.run();

    let household = id_of(&harness, "Household")?;
    harness.state_mut().select(Selection::Place(household));
    harness.run();
    harness.key_press(Key::F2);
    harness.run();
    assert!(field_with(&harness, "Haushalt"));
    for name in ["HAUSHALT", "household"] {
        retype(&mut harness, name);
        assert!(!shows(&harness, taken), "{name}");
        assert!(!greyed(&harness, "Speichern"), "{name}");
    }
    Ok(())
}

#[test]
fn a_name_a_sync_brought_in_keeps_the_dialog_with_the_reason() -> TestResult {
    let mut harness = window(store()?, "en", Selection::Agenda);
    button(&harness, "New Area").click_accesskit();
    harness.run();
    retype(&mut harness, "Errands");
    assert!(!greyed(&harness, "Create"));
    // Arrived from another Device after the dialog opened.
    Places::new(harness.state().store()).add_area("errands")?;
    button(&harness, "Create").click_accesskit();
    harness.run();
    assert!(field_with(&harness, "Errands"));
    assert!(shows(&harness, AREA_TAKEN));
    assert!(greyed(&harness, "Create"));
    let errands = areas(&harness)?
        .iter()
        .filter(|a| a.name.eq_ignore_ascii_case("errands"))
        .count();
    assert_eq!(errands, 1);
    Ok(())
}

#[test]
fn a_topics_rename_is_checked_in_its_area_and_against_a_sync() -> TestResult {
    const TAKEN: &str = "Another Topic of this Area is called so already.";
    let store = store()?;
    let places = Places::new(&store);
    let household = places
        .areas()?
        .into_iter()
        .find(|a| a.name == "Household")
        .ok_or("Household")?
        .id;
    places.add_topic(&household, "Kitchen")?;
    let repairs = places
        .topics(&household)?
        .into_iter()
        .find(|t| t.name == "Repairs")
        .ok_or("Repairs")?
        .id;
    let mut harness = window(store, "en", Selection::Place(repairs.clone()));
    harness.key_press(Key::F2);
    harness.run();
    assert!(field_with(&harness, "Repairs"));
    retype(&mut harness, "KITCHEN");
    assert!(shows(&harness, TAKEN));
    assert!(greyed(&harness, "Save"));
    // Garden's Topic, and its own name in another case, are free.
    for name in ["Tools", "REPAIRS"] {
        retype(&mut harness, name);
        assert!(!shows(&harness, TAKEN), "{name}");
        assert!(!greyed(&harness, "Save"), "{name}");
    }
    // Arrived from another Device after the dialog opened.
    retype(&mut harness, "Tools");
    Places::new(harness.state().store()).add_topic(&household, "tools")?;
    button(&harness, "Save").click_accesskit();
    harness.run();
    assert!(field_with(&harness, "Tools"));
    assert!(shows(&harness, TAKEN));
    let topic = Places::new(harness.state().store())
        .topic_by_id(&repairs)?
        .ok_or("Repairs")?;
    assert_eq!(topic.name, "Repairs");
    Ok(())
}
