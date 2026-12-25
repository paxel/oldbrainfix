//! Persons on the desktop (obf-1241), driven headless by egui_kittest:
//! the kind badge makes a plain Note a Person, its text kept, and offers
//! the Area People after the first one; what is typed into a Person's
//! fields is written once the field is left, never a key at a time; a
//! birthday that is no day is not written and says so; its card shows
//! its company and job title and its first phone number; it has no
//! Merge into…; it goes back to a plain Note, its fields kept unseen.

// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

mod rail;
use oldbrainfix_gui::app::open_note_groups;
use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, Utc};
use egui::accesskit::Role;
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::person_notes::{PersonNotes, PersonPhone, keys};
use oldbrainfix_core::{Notes, OwnProfile, Places, SigningKey, Store};
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// A store on a clock that moves a microsecond per read, with the Area
/// Elsewhere, which none of the Notes is in: the store and the Area.
fn store() -> Result<(Arc<Store>, String), Box<dyn std::error::Error>> {
    let start = DateTime::parse_from_rfc3339("2026-03-02T11:00:00Z")?.with_timezone(&Utc);
    let ticks = Arc::new(AtomicI64::new(0));
    let clock =
        Box::new(move || start + Duration::microseconds(ticks.fetch_add(1, Ordering::SeqCst)));
    let store = Store::in_memory(clock, || Ok(SigningKey::from_seed([7; 32])))?;
    open_note_groups(&store)?;
    OwnProfile::new(&store).apply_defaults("Desk", None)?;
    let elsewhere = Places::new(&store).add_area("Elsewhere")?.id;
    Ok((Arc::new(store), elsewhere))
}

/// The window over `store` in English showing `selection`.
fn window(store: &Arc<Store>, selection: Selection) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), "en");
    app.set_wall_clock(Arc::new(|utc: DateTime<Utc>| utc.naive_utc()));
    app.select(selection);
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
    harness
}

/// The Note dialog open on `note` over a list that does not show it.
fn dialog(store: &Arc<Store>, elsewhere: &str, note: &str) -> Harness<'static, App> {
    let mut harness = window(store, Selection::Place(elsewhere.to_string()));
    harness.state_mut().select_note(note);
    harness.run();
    harness
}

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label(label).next().is_some()
}

fn click(harness: &mut Harness<'_, App>, label: &str) -> TestResult {
    harness
        .query_all_by_label(label)
        .last()
        .ok_or(format!("{label:?}"))?
        .click_accesskit();
    harness.run();
    Ok(())
}

/// Picks the radio button `label` of the open small editor.
fn pick(harness: &mut Harness<'_, App>, label: &str) {
    harness
        .get_by_role_and_label(Role::RadioButton, label)
        .click_accesskit();
    harness.run();
}

/// Opens the entries `path` of a menu one after another.
fn sub(harness: &mut Harness<'_, App>, path: &[&str]) -> TestResult {
    for part in path {
        harness
            .query_all_by_label(part)
            .last()
            .ok_or(format!("{part:?}"))?
            .click();
        harness.run();
    }
    Ok(())
}

/// Clicks the field named `name` and types `text` into it.
fn type_into(harness: &mut Harness<'_, App>, name: &str, text: &str) -> TestResult {
    harness
        .query_all_by_role_and_label(Role::TextInput, name)
        .last()
        .ok_or(format!("{name:?}"))?
        .click();
    harness.run();
    harness.get_by(|n| n.is_focused()).type_text(text);
    harness.run();
    Ok(())
}

/// Leaves the field that has the keyboard, by Tab.
fn leave(harness: &mut Harness<'_, App>) {
    harness.key_press(egui::Key::Tab);
    harness.run();
}

fn text_of(store: &Store, id: &str) -> Result<String, Box<dyn std::error::Error>> {
    Ok(Notes::new(store).by_id(id)?.ok_or("the Note")?.text)
}

/// The Note `text` made a Person without the window: no offer shows.
fn person(store: &Store, text: &str) -> Result<String, Box<dyn std::error::Error>> {
    let id = Notes::new(store).capture(text, None, None)?.id;
    PersonNotes::new(store).make(&id)?;
    Ok(id)
}

#[test]
fn the_kind_badge_makes_a_person_and_offers_the_people_area() -> TestResult {
    let (store, elsewhere) = store()?;
    let text = "Ann Smith\nMet at the fair";
    let id = Notes::new(&store).capture(text, None, None)?.id;
    let mut harness = dialog(&store, &elsewhere, &id);
    click(&mut harness, "Kind: Plain Note")?;
    pick(&mut harness, "Person");
    assert!(PersonNotes::new(&store).is_person(&id)?);
    // Its text stays: the name and the notes.
    assert_eq!(text_of(&store, &id)?, text);
    // The first Person: the Area People is offered.
    assert!(shows(&harness, "An Area for your people?"));
    assert!(shows(
        &harness,
        "An Area named People keeps your Persons together. This Person moves into it."
    ));
    click(&mut harness, "Make People Area")?;
    assert!(!shows(&harness, "Make People Area"));
    let area = Places::new(&store)
        .areas()?
        .into_iter()
        .find(|a| a.name == "People")
        .ok_or("the Area People")?;
    assert_eq!(area.icon.as_deref(), Some("meetings"));
    // Neither locked nor Hidden from AI, unlike the Area for passwords.
    assert!(!store.is_hidden_from_ai(&area.id)?);
    let note = Notes::new(&store).by_id(&id)?.ok_or("the Note")?;
    assert_eq!(note.place.as_deref(), Some(area.id.as_str()));
    assert!(shows(&harness, "Kind: Person"));
    // Its fields under its name.
    let name = harness.get_by_role_and_label(Role::TextInput, "Name");
    assert_eq!(name.value().as_deref(), Some("Ann Smith"));
    assert!(shows(&harness, "Given name"));
    assert!(shows(&harness, "Add phone number"));
    Ok(())
}

#[test]
fn not_now_leaves_the_person_where_it_is_and_a_second_offers_nothing() -> TestResult {
    let (store, _) = store()?;
    let id = Notes::new(&store).capture("Ann", None, None)?.id;
    let mut harness = window(&store, Selection::All);
    click(&mut harness, "More: Ann")?;
    sub(&mut harness, &["This Note", "Kind"])?;
    click(&mut harness, "Make it a Person")?;
    assert!(PersonNotes::new(&store).is_person(&id)?);
    click(&mut harness, "Not now")?;
    assert!(!shows(&harness, "Make People Area"));
    let note = Notes::new(&store).by_id(&id)?.ok_or("the Note")?;
    assert_eq!(note.place, None);
    let other = Notes::new(&store).capture("Bo", None, None)?.id;
    harness.state_mut().select(Selection::All);
    harness.run();
    click(&mut harness, "More: Bo")?;
    sub(&mut harness, &["This Note", "Kind"])?;
    click(&mut harness, "Make it a Person")?;
    assert!(PersonNotes::new(&store).is_person(&other)?);
    assert!(!shows(&harness, "Make People Area"));
    Ok(())
}

#[test]
fn a_given_name_and_a_phone_number_are_written_once_their_field_is_left() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = person(&store, "Ann Smith")?;
    let persons = PersonNotes::new(&store);
    let mut harness = dialog(&store, &elsewhere, &id);
    type_into(&mut harness, "Given name", "Ann")?;
    // Not a key at a time.
    let stored = persons.by_note(&id)?.ok_or("a Person")?;
    assert_eq!(stored.given_name, None);
    leave(&mut harness);
    let stored = persons.by_note(&id)?.ok_or("a Person")?;
    assert_eq!(stored.given_name.as_deref(), Some("Ann"));

    click(&mut harness, "Add phone number")?;
    type_into(&mut harness, "Phone number", "0170 1234")?;
    let stored = persons.by_note(&id)?.ok_or("a Person")?;
    assert!(stored.phones.is_empty());
    leave(&mut harness);
    let stored = persons.by_note(&id)?.ok_or("a Person")?;
    let phone = PersonPhone {
        label: String::new(),
        number: "0170 1234".to_string(),
    };
    assert_eq!(stored.phones, [phone]);
    // Its text stays as it was.
    assert_eq!(text_of(&store, &id)?, "Ann Smith");
    Ok(())
}

#[test]
fn a_birthday_that_is_no_day_is_not_written_and_says_so() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = person(&store, "Ann")?;
    let mut harness = dialog(&store, &elsewhere, &id);
    type_into(&mut harness, "Day", "31")?;
    type_into(&mut harness, "Month", "2")?;
    leave(&mut harness);
    let said = "There is no such day: the birthday stays as it was.";
    assert!(shows(&harness, said));
    let stored = PersonNotes::new(&store).by_note(&id)?.ok_or("a Person")?;
    assert_eq!(stored.birthday, None);
    // Made a day, it is written, without its year.
    harness
        .query_all_by_role_and_label(Role::TextInput, "Day")
        .last()
        .ok_or("the Day field")?
        .click();
    harness.run();
    harness.key_press_modifiers(egui::Modifiers::COMMAND, egui::Key::A);
    harness.get_by(|n| n.is_focused()).type_text("3");
    harness.run();
    leave(&mut harness);
    let stored = PersonNotes::new(&store).by_note(&id)?.ok_or("a Person")?;
    assert_eq!(
        stored.birthday.map(|b| b.value()).as_deref(),
        Some("--02-03")
    );
    assert!(!shows(&harness, said));
    Ok(())
}

#[test]
fn the_card_shows_the_company_and_the_first_phone_number() -> TestResult {
    let (store, _) = store()?;
    let id = person(&store, "Ann Smith")?;
    let persons = PersonNotes::new(&store);
    persons.set_text(&id, keys::COMPANY, Some("Acme"))?;
    persons.set_text(&id, keys::ROLE, Some("Clerk"))?;
    let phone = |label: &str, number: &str| PersonPhone {
        label: label.to_string(),
        number: number.to_string(),
    };
    persons.set_phones(&id, &[phone("mobile", "0170 1"), phone("work", "030 2")])?;
    let harness = window(&store, Selection::All);
    assert!(shows(&harness, "Acme · Clerk"));
    assert!(shows(&harness, "mobile: 0170 1"));
    Ok(())
}

#[test]
fn a_person_has_no_merge_into() -> TestResult {
    let (store, elsewhere) = store()?;
    // A plain Note has it.
    let plain = Notes::new(&store).capture("Bo", None, None)?.id;
    let mut harness = dialog(&store, &elsewhere, &plain);
    rail::reveal(&mut harness, "Merge into…");
    assert!(shows(&harness, "Merge into…"));
    let id = person(&store, "Ann")?;
    let mut harness = dialog(&store, &elsewhere, &id);
    rail::reveal(&mut harness, "Kind: Person");
    assert!(shows(&harness, "Kind: Person"));
    rail::choose(&mut harness, "Tidy");
    assert!(!shows(&harness, "Merge into…"));
    // Nor in its card's Tidy.
    let mut harness = window(&store, Selection::All);
    harness.run_steps(50);
    click(&mut harness, "More: Ann")?;
    if let Some(tidy) = harness.query_all_by_label("Tidy").next_back() {
        tidy.click();
    }
    harness.run();
    assert!(shows(&harness, "Move to trash"));
    assert!(!shows(&harness, "Merge into…"));
    Ok(())
}

#[test]
fn a_person_goes_back_to_a_plain_note_its_fields_kept_unseen() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = person(&store, "Ann Smith")?;
    let persons = PersonNotes::new(&store);
    persons.set_text(&id, keys::GIVEN_NAME, Some("Ann"))?;
    let mut harness = dialog(&store, &elsewhere, &id);
    click(&mut harness, "Kind: Person")?;
    pick(&mut harness, "Plain Note");
    assert!(!persons.is_person(&id)?);
    assert!(shows(&harness, "Kind: Plain Note"));
    assert!(!shows(&harness, "Given name"));
    assert_eq!(text_of(&store, &id)?, "Ann Smith");
    // Left, it stays as it went back; made a Person again, its fields
    // come back.
    harness.state_mut().close_note();
    harness.run();
    assert_eq!(text_of(&store, &id)?, "Ann Smith");
    persons.make(&id)?;
    let stored = persons.by_note(&id)?.ok_or("a Person")?;
    assert_eq!(stored.given_name.as_deref(), Some("Ann"));
    Ok(())
}

#[test]
fn the_picture_does_not_overlap_the_prefix_field() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = person(&store, "Ann Smith")?;
    let image = image::RgbaImage::from_pixel(60, 90, image::Rgba([20, 120, 200, 255]));
    let mut png = std::io::Cursor::new(Vec::new());
    image::DynamicImage::ImageRgba8(image).write_to(&mut png, image::ImageFormat::Png)?;
    let hash = Notes::new(&store).add_photo(&id, &png.into_inner())?;
    PersonNotes::new(&store).set_photo(&id, Some(&hash))?;
    let mut harness = dialog(&store, &elsewhere, &id);
    harness.run();
    if let Ok(dir) = std::env::var("OBF_SHOTS") {
        harness
            .render()?
            .save(format!("{dir}/person-picture.png"))?;
    }
    let prefix = harness
        .query_all_by_role_and_label(Role::TextInput, "Prefix")
        .last()
        .ok_or("the Prefix field")?
        .rect();
    let pictures: Vec<egui::Rect> = harness
        .query_all_by_label("Use as picture")
        .map(|n| n.rect())
        .collect();
    assert!(!pictures.is_empty(), "no picture shown");
    for picture in pictures {
        assert!(
            !picture.intersects(prefix),
            "picture {picture:?} overlaps Prefix {prefix:?}"
        );
    }
    Ok(())
}
