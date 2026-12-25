//! The popup under a list's search field that completes a search filter
//! (obf-1361), as the phone's: `+` or `-` offers the filter words, after
//! the colon and each comma the values that fit; a click, Tab or Enter
//! takes a row, a name with a blank in quotes; Escape leaves what is
//! typed as text. Driven headless by egui_kittest.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing
)]

use egui::accesskit::Role;
use egui::{Key, Modifiers};
use egui_kittest::Harness;
use egui_kittest::kittest::{NodeT, Queryable};
use oldbrainfix_core::{Places, SigningKey, Store, parse_time};
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// The Areas Car, Old car and Work, Work with its Topic People and Old
/// car with Service.
fn store() -> Result<Store, Box<dyn std::error::Error>> {
    let now = parse_time("2026-12-01T08:00:00.000Z")?;
    let store = Store::in_memory(Box::new(move || now), || Ok(SigningKey::from_seed([5; 32])))?;
    let places = Places::new(&store);
    places.add_area("Car")?;
    let old = places.add_area("Old car")?;
    let work = places.add_area("Work")?;
    places.add_topic(&work.id, "People")?;
    places.add_topic(&old.id, "Service")?;
    Ok(store)
}

/// All Notes over `store`, the cursor in its search.
fn searching(store: Store) -> Harness<'static, App> {
    let mut app = App::new(store, "en");
    app.select(Selection::All);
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
    harness.key_press_modifiers(Modifiers::COMMAND, Key::F);
    harness.run();
    harness
}

/// Types `text` where the cursor is, then lets the popup follow.
fn type_text(harness: &mut Harness<'static, App>, text: &str) {
    harness.get_by(|n| n.is_focused()).type_text(text);
    harness.run();
    harness.run();
}

fn press(harness: &mut Harness<'static, App>, key: Key) {
    harness.key_press(key);
    harness.run();
    harness.run();
}

/// Whether `label` is a popup row's that shows `shown`: what it shows,
/// a blank and what it says beside it, which the buttons of the list
/// and the sidebar do not end their names in.
fn row_of(label: &str, shown: &str) -> bool {
    label.starts_with(&format!("{shown} "))
}

/// The labels of the popup's rows showing `shown`.
fn rows(harness: &Harness<'static, App>, shown: &str) -> Vec<String> {
    harness
        .query_all_by_role(Role::Button)
        .filter_map(|n| n.accesskit_node().label())
        .filter(|label| row_of(label, shown))
        .collect()
}

#[test]
fn a_sign_offers_the_filter_words_and_tab_takes_the_one_picked() -> TestResult {
    let mut harness = searching(store()?);
    type_text(&mut harness, "milk -t");
    assert_eq!(rows(&harness, "-topic:").len(), 1);
    assert_eq!(rows(&harness, "-tag:").len(), 1);
    assert!(rows(&harness, "-topic:")[0].contains("Leave out: Topic"));
    press(&mut harness, Key::ArrowDown);
    press(&mut harness, Key::Tab);
    assert_eq!(harness.state().query(), "milk -tag:");
    // The keyboard stays in the field.
    type_text(&mut harness, "x");
    assert_eq!(harness.state().query(), "milk -tag:x");
    Ok(())
}

#[test]
fn enter_takes_a_name_in_quotes_and_a_comma_offers_the_next() -> TestResult {
    let mut harness = searching(store()?);
    type_text(&mut harness, "+area:");
    assert_eq!(rows(&harness, "Car").len(), 1);
    assert_eq!(rows(&harness, "Old car").len(), 1);
    assert_eq!(rows(&harness, "Work").len(), 1);
    type_text(&mut harness, "\"ol");
    assert_eq!(rows(&harness, "Car").len(), 0);
    press(&mut harness, Key::Enter);
    assert_eq!(harness.state().query(), "+area:\"Old car\"");
    // Taken, it offers nothing more until a comma asks for the next.
    assert_eq!(rows(&harness, "Work").len(), 0);
    type_text(&mut harness, ",");
    assert_eq!(rows(&harness, "Car").len(), 1);
    assert_eq!(rows(&harness, "Work").len(), 1);
    assert_eq!(rows(&harness, "Old car").len(), 0);
    Ok(())
}

#[test]
fn a_click_takes_a_row_and_a_topic_shows_its_area() -> TestResult {
    let mut harness = searching(store()?);
    type_text(&mut harness, "+topic:");
    assert!(rows(&harness, "People")[0].contains("Work"));
    assert!(rows(&harness, "Service")[0].contains("Old car"));
    harness
        .get_by(|n| n.role() == Role::Button && n.label().is_some_and(|l| row_of(&l, "Service")))
        .click();
    harness.run();
    harness.run();
    assert_eq!(harness.state().query(), "+topic:Service");
    Ok(())
}

#[test]
fn escape_leaves_the_filter_typed_as_text_typing_on_too() -> TestResult {
    let mut harness = searching(store()?);
    type_text(&mut harness, "+a");
    assert_eq!(rows(&harness, "+area:").len(), 1);
    press(&mut harness, Key::Escape);
    assert_eq!(rows(&harness, "+area:").len(), 0);
    assert_eq!(harness.state().query(), "+a");
    type_text(&mut harness, "r");
    assert_eq!(harness.state().query(), "+ar");
    assert_eq!(rows(&harness, "+area:").len(), 0);
    // A new filter offers again.
    type_text(&mut harness, " -");
    assert_eq!(rows(&harness, "-area:").len(), 1);
    Ok(())
}
