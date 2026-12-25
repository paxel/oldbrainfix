//! Tallies in the window (#103, ADR 0028): "Make it a Tally" in a Note's
//! editor opens the field page, whose name is required and whose unit
//! is typed, the known units it may mean suggested under it in this
//! Device's system (#159); the Note dialog holds only the setup, each
//! field's settings as badges (#190); the detailed card has "Add entry",
//! which opens the entry page prefilled with the targets, a field
//! without one with the latest own value, selected (#276), charts each
//! field, lists the entries newest first, the older folded, and edits,
//! deletes and restores entries; a hidden field comes back with its
//! values; the unit setting follows the region until chosen; in a Shared
//! Area the own entries show until everyone's are picked, on the compact
//! card too.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing,
    clippy::arithmetic_side_effects,
    clippy::string_slice
)]

use oldbrainfix_gui::app::open_note_groups;
use std::collections::BTreeMap;
use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, NaiveDateTime, Utc};
use egui::accesskit::{Role, Toggled};
use egui_kittest::Harness;
use egui_kittest::kittest::{NodeT, Queryable};
use oldbrainfix_core::lan::{Joining, answer_sync, answer_sync_inviting, apply_answer_as};
use oldbrainfix_core::lan::{sync_request, sync_request_as};
use oldbrainfix_core::tally_units::KNOWN;
use oldbrainfix_core::{
    AreaRole, Day, DeviceSettings, Invite, Notes, OwnProfile, PairedDevice, Places, SigningKey,
    Store, Tallies, TallyPeriod, TallyRule, UnitSystem,
};
use oldbrainfix_gui::app::region_of;
use oldbrainfix_gui::settings_search::SettingsGroup;
use oldbrainfix_gui::tally_view::moved_to;
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

fn berlin(utc: DateTime<Utc>) -> NaiveDateTime {
    utc.with_timezone(&chrono_tz::Europe::Berlin).naive_local()
}

/// A store on a clock that moves a second per read from Monday noon,
/// with its own Profile named `name`.
fn device(seed: u8, name: &str) -> Result<Store, Box<dyn std::error::Error>> {
    let start = DateTime::parse_from_rfc3339("2026-03-02T11:00:00Z")?.with_timezone(&Utc);
    let ticks = Arc::new(AtomicI64::new(0));
    let clock = Box::new(move || start + Duration::seconds(ticks.fetch_add(1, Ordering::SeqCst)));
    let store = Store::in_memory(clock, move || Ok(SigningKey::from_seed([seed; 32])))?;
    open_note_groups(&store)?;
    OwnProfile::new(&store).apply_defaults(name, None)?;
    Ok(store)
}

/// A store with the Note "Morning" in the Area "Sport": the store and
/// the Note's id.
fn with_note() -> Result<(Arc<Store>, String), Box<dyn std::error::Error>> {
    let store = device(3, "Desk")?;
    let sport = Places::new(&store).add_area("Sport")?;
    let note = Notes::new(&store).capture("Morning", Some(&sport.id), None)?;
    Ok((Arc::new(store), note.id))
}

/// The window over `store` in English on Berlin's clock in a metric
/// region, the Note `note` open in its editor.
fn window(store: &Arc<Store>, note: Option<&str>) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), "en");
    app.set_wall_clock(Arc::new(berlin));
    app.set_region(Some("DE"));
    app.select(Selection::All);
    if let Some(note) = note {
        app.select_note(note);
    }
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 2400.0))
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

fn shows_part(harness: &Harness<'_, App>, part: &str) -> bool {
    harness.query_all_by_label_contains(part).next().is_some()
}

/// Clicks the last widget labelled `label`: a dialog's, over the window.
fn click(harness: &mut Harness<'_, App>, label: &str) -> TestResult {
    harness
        .query_all_by_label(label)
        .last()
        .ok_or(format!("{label:?}"))?
        .click_accesskit();
    harness.run();
    Ok(())
}

fn click_button(harness: &mut Harness<'_, App>, label: &str) {
    harness
        .get_by_role_and_label(Role::Button, label)
        .click_accesskit();
    harness.run();
}

fn click_radio(harness: &mut Harness<'_, App>, label: &str) {
    harness
        .get_by_role_and_label(Role::RadioButton, label)
        .click_accesskit();
    harness.run();
}

fn radio_on(harness: &Harness<'_, App>, label: &str) -> bool {
    harness
        .get_by_role_and_label(Role::RadioButton, label)
        .accesskit_node()
        .toggled()
        == Some(Toggled::True)
}

/// Whether a suggestion of the known unit shown as `unit` shows.
fn suggested(harness: &Harness<'_, App>, unit: &str) -> bool {
    harness
        .query_all_by_role_and_label(Role::Button, unit)
        .next()
        .is_some()
}

/// The entry whose row holds `part`.
fn entry_row<'a>(harness: &'a Harness<'_, App>, part: &'a str) -> egui_kittest::Node<'a> {
    harness.get_by(move |n| n.role() == Role::Button && n.label().is_some_and(|l| l.contains(part)))
}

/// The field labelled `label`, the last of that name: a page's over the
/// Note dialog, whose name is one too (#188).
fn field<'a>(harness: &'a Harness<'_, App>, label: &'a str) -> egui_kittest::Node<'a> {
    match harness
        .query_all_by_role_and_label(Role::TextInput, label)
        .next_back()
    {
        Some(node) => node,
        None => panic!("no field {label}"),
    }
}

/// Types `text` over what the field labelled `label` holds.
fn type_into(harness: &mut Harness<'_, App>, label: &str, text: &str) {
    field(harness, label).click();
    harness.run();
    harness.key_press_modifiers(egui::Modifiers::COMMAND, egui::Key::A);
    harness.run();
    field(harness, label).type_text(text);
    harness.run();
}

/// What the field labelled `label` holds.
fn holds(harness: &Harness<'_, App>, label: &str) -> Option<String> {
    field(harness, label).accesskit_node().value()
}

#[test]
fn make_it_a_tally_asks_for_a_name_and_saves_the_first_field() -> TestResult {
    let (store, note) = with_note()?;
    let mut harness = window(&store, Some(&note));
    click_button(&mut harness, "Make it a Tally");
    assert!(shows(&harness, "New field"));
    // One field for the unit, every known unit suggested under it.
    assert_eq!(holds(&harness, "Unit").as_deref(), Some(""));
    for known in &KNOWN {
        assert!(suggested(&harness, known.code), "{}", known.code);
    }
    assert!(!shows(&harness, "Another unit"));
    click_button(&mut harness, "Save");
    assert!(shows(&harness, "Give the field a name."));
    assert!(!Tallies::new(&store).is_tally(&note)?);

    type_into(&mut harness, "Name", "Push-ups");
    type_into(&mut harness, "Unit", "times");
    assert!(!suggested(&harness, "kg"), "no known unit for it");
    type_into(&mut harness, "Target (optional)", "20");
    click_button(&mut harness, "Save");
    let tally = Tallies::new(&store).by_note(&note)?.ok_or("a Tally")?;
    let field = &tally.fields[0];
    assert_eq!(
        (field.name.as_str(), field.unit.as_str(), field.target),
        ("Push-ups", "times", Some(20.0))
    );
    assert_eq!(field.rule, TallyRule::Sum);
    // The editor shows its setup instead of "Make it a Tally" (#190).
    assert!(!shows(&harness, "New field"));
    assert!(shows(&harness, "Fields"));
    assert!(shows(
        &harness,
        "Several sets or entries in a bar count: Sum"
    ));
    assert!(shows(&harness, "Unit: times"));
    assert!(shows(&harness, "Target: 20 times"));
    assert!(shows(&harness, "Add field"));
    // A text button with its plus (obf-1112).
    assert!(in_accent(&harness, "Add field"));
    assert!(!shows(&harness, "Make it a Tally"));
    // Its chart, its entries and "Add entry" are the card's, once each.
    assert_eq!(harness.query_all_by_label("Add entry").count(), 1);
    assert_eq!(harness.query_all_by_label("No entries yet.").count(), 1);
    // The bar length is the setup's (#264), not the card's.
    assert!(shows(&harness, "One bar per: Day"));
    assert!(!shows(&harness, "One bar per"));
    Ok(())
}

#[test]
fn a_known_unit_shows_in_imperial_and_its_kind_picks_the_rule() -> TestResult {
    let (store, note) = with_note()?;
    let mut harness = window(&store, Some(&note));
    harness.state_mut().set_region(Some("US"));
    harness.run();
    click_button(&mut harness, "Make it a Tally");
    for unit in ["lb", "oz", "mi", "ft", "in", "mph", "°F"] {
        assert!(suggested(&harness, unit), "{unit}");
    }
    assert!(!suggested(&harness, "kg"));
    type_into(&mut harness, "Name", "Lift");
    // "p" for pound, and nothing else in imperial.
    type_into(&mut harness, "Unit", "p");
    assert!(suggested(&harness, "lb"));
    assert!(!suggested(&harness, "oz") && !suggested(&harness, "mph"));
    assert!(radio_on(&harness, "Their sum"));
    click_button(&mut harness, "lb");
    assert_eq!(holds(&harness, "Unit").as_deref(), Some("lb"));
    assert!(radio_on(&harness, "The largest"), "mass counts the largest");
    type_into(&mut harness, "Target (optional)", "100");
    click_button(&mut harness, "Save");
    let tally = Tallies::new(&store).by_note(&note)?.ok_or("a Tally")?;
    let field = &tally.fields[0];
    assert_eq!(field.unit, "kg", "stored in metric");
    assert_eq!(field.rule, TallyRule::Max);
    assert!((field.target.ok_or("a target")? - 45.359237).abs() < 1e-9);
    assert!(shows(&harness, "Unit: lb"));
    assert!(shows(&harness, "Target: 100 lb"));
    Ok(())
}

#[test]
fn typing_filters_the_known_units_in_english_or_german_and_a_suggestion_picks_one() -> TestResult {
    let (store, note) = with_note()?;
    let mut harness = window(&store, Some(&note));
    click_button(&mut harness, "Make it a Tally");
    type_into(&mut harness, "Name", "Watched");
    type_into(&mut harness, "Unit", "k");
    for unit in ["kg", "km", "km/h"] {
        assert!(suggested(&harness, unit), "{unit}");
    }
    assert!(!suggested(&harness, "min"));
    type_into(&mut harness, "Unit", "Minu");
    assert!(suggested(&harness, "min"));
    assert!(!suggested(&harness, "kg"));
    // German names count as well.
    type_into(&mut harness, "Unit", "Stun");
    assert!(suggested(&harness, "h") && suggested(&harness, "km/h"));
    assert!(!suggested(&harness, "min"));
    type_into(&mut harness, "Unit", "Minu");
    click_button(&mut harness, "min");
    assert_eq!(holds(&harness, "Unit").as_deref(), Some("min"));
    click_button(&mut harness, "Save");
    let tally = Tallies::new(&store).by_note(&note)?.ok_or("a Tally")?;
    assert_eq!(tally.fields[0].unit, "min");
    Ok(())
}

#[test]
fn in_imperial_a_symbol_typed_out_without_its_suggestion_is_that_known_unit() -> TestResult {
    let (store, note) = with_note()?;
    let mut harness = window(&store, Some(&note));
    harness.state_mut().set_region(Some("US"));
    harness.run();
    click_button(&mut harness, "Make it a Tally");
    type_into(&mut harness, "Name", "Distance");
    type_into(&mut harness, "Unit", "mi");
    assert!(suggested(&harness, "mi"));
    click_button(&mut harness, "Save");
    let tally = Tallies::new(&store).by_note(&note)?.ok_or("a Tally")?;
    assert_eq!(tally.fields[0].unit, "km");
    Ok(())
}

#[test]
fn a_unit_of_the_users_own_stays_and_the_field_opens_with_it_as_typed() -> TestResult {
    let (store, note) = with_note()?;
    let tallies = Tallies::new(&store);
    // Typed on another Device: it reads like a known symbol here.
    let weight = tallies.add_field(&note, "Weight", "lb", None, None)?;
    tallies.add(&note, &BTreeMap::from([(weight.clone(), 3.0)]), "", None)?;
    let mut harness = window(&store, Some(&note));
    harness.state_mut().set_region(Some("US"));
    harness.run();
    click_button(&mut harness, "Weight");
    assert_eq!(holds(&harness, "Unit").as_deref(), Some("lb"));
    // A unit of its own takes no known one.
    for known in &KNOWN {
        assert!(!suggested(&harness, known.imperial), "{}", known.imperial);
    }
    type_into(&mut harness, "Name", "Load");
    click_button(&mut harness, "Save");
    let tally = tallies.by_note(&note)?.ok_or("a Tally")?;
    assert_eq!(
        (tally.fields[0].name.as_str(), tally.fields[0].unit.as_str()),
        ("Load", "lb")
    );
    Ok(())
}

#[test]
fn a_suggestion_makes_a_unit_of_the_users_own_that_reads_like_a_symbol_that_known_unit()
-> TestResult {
    let (store, note) = with_note()?;
    let tallies = Tallies::new(&store);
    tallies.add_field(&note, "Lift", "lb", None, None)?;
    let mut harness = window(&store, Some(&note));
    harness.state_mut().set_region(Some("US"));
    harness.run();
    click_button(&mut harness, "Lift");
    assert_eq!(holds(&harness, "Unit").as_deref(), Some("lb"));
    // No entries yet: every known unit is a click away.
    click_button(&mut harness, "lb");
    click_button(&mut harness, "Save");
    assert_eq!(
        tallies.by_note(&note)?.ok_or("a Tally")?.fields[0].unit,
        "kg"
    );
    Ok(())
}

#[test]
fn a_target_that_is_no_number_says_so_under_its_field() -> TestResult {
    let (store, note) = with_note()?;
    let mut harness = window(&store, Some(&note));
    click_button(&mut harness, "Make it a Tally");
    type_into(&mut harness, "Name", "Pages");
    type_into(&mut harness, "Target (optional)", "a few");
    click_button(&mut harness, "Save");
    assert!(shows(
        &harness,
        "Not a number. Type it like 12, 2.5 or 1:30."
    ));
    assert!(!Tallies::new(&store).is_tally(&note)?);
    // Cancel changes nothing.
    click_button(&mut harness, "Cancel");
    assert!(shows(&harness, "Make it a Tally"));
    assert!(!Tallies::new(&store).is_tally(&note)?);
    Ok(())
}

#[test]
fn add_entry_prefills_the_targets_and_one_click_saves_them() -> TestResult {
    let (store, note) = with_note()?;
    let tallies = Tallies::new(&store);
    tallies.add_field(&note, "Push-ups", "times", Some(20.0), None)?;
    tallies.add_field(&note, "Run", "km", None, None)?;
    // On the detailed card, clicked with the pointer: the card leaves the
    // click to it (#190).
    let mut harness = window(&store, None);
    // A text button with its plus (obf-1112).
    assert!(in_accent(&harness, "Add entry"));
    harness
        .get_by_role_and_label(Role::Button, "Add entry")
        .click();
    harness.run();
    assert!(shows(&harness, "New entry"));
    assert_eq!(holds(&harness, "Push-ups").as_deref(), Some("20"));
    assert_eq!(holds(&harness, "Run").as_deref(), Some(""));
    // English in Germany writes dates as Germany does (obf-1377).
    assert!(shows(&harness, "Mon, 02.03.2026"));
    click_button(&mut harness, "Save");
    let entries = tallies.entries(&note, &Default::default())?;
    assert_eq!(entries.len(), 1);
    assert_eq!(
        entries[0].values,
        BTreeMap::from([(
            tallies.by_note(&note)?.ok_or("a Tally")?.fields[0]
                .id
                .clone(),
            20.0
        )])
    );
    assert!(shows_part(&harness, "Push-ups 20 times"));
    assert!(shows(&harness, "Chart of Push-ups, 1 bars"));
    assert!(shows(&harness, "Highest bar: 20 times"));
    assert!(shows(&harness, "02.03.2026 to 02.03.2026"));
    // Run holds no value yet.
    assert!(shows(&harness, "No values yet."));
    Ok(())
}

#[test]
fn a_field_without_a_target_starts_with_the_latest_own_value_selected() -> TestResult {
    let (store, note) = with_note()?;
    let tallies = Tallies::new(&store);
    let weight = tallies.add_field(&note, "Weight", "kg", None, None)?;
    let push = tallies.add_field(&note, "Push-ups", "times", Some(20.0), None)?;
    tallies.add_field(&note, "Pages", "pages", None, None)?;
    tallies.add(&note, &BTreeMap::from([(weight.clone(), 80.0)]), "", None)?;
    // A newer entry without a weight: the latest that holds one counts.
    tallies.add(&note, &BTreeMap::from([(push.clone(), 15.0)]), "", None)?;
    let mut harness = window(&store, Some(&note));
    click_button(&mut harness, "Add entry");
    assert_eq!(holds(&harness, "Weight").as_deref(), Some("80"));
    assert_eq!(holds(&harness, "Push-ups").as_deref(), Some("20"));
    assert_eq!(holds(&harness, "Pages").as_deref(), Some(""));
    // The first field has the keyboard, its value selected: typing
    // replaces it.
    assert!(field(&harness, "Weight").is_focused());
    field(&harness, "Weight").type_text("79");
    harness.run();
    assert_eq!(holds(&harness, "Weight").as_deref(), Some("79"));
    click_button(&mut harness, "Save");
    let entries = tallies.entries(&note, &Default::default())?;
    assert_eq!(entries.len(), 3);
    assert_eq!(
        entries[0].values,
        BTreeMap::from([(weight.clone(), 79.0), (push.clone(), 20.0)])
    );
    // Left as it opened, it writes nothing.
    click_button(&mut harness, "Add entry");
    assert_eq!(holds(&harness, "Weight").as_deref(), Some("79"));
    harness.key_press(egui::Key::Escape);
    harness.run();
    assert!(!shows(&harness, "New entry"));
    assert_eq!(tallies.entries(&note, &Default::default())?.len(), 3);
    // Clicked into, the value is selected as well.
    click_button(&mut harness, "Add entry");
    field(&harness, "Push-ups").click();
    harness.run();
    field(&harness, "Weight").click();
    harness.run();
    field(&harness, "Weight").type_text("81");
    harness.run();
    assert_eq!(holds(&harness, "Weight").as_deref(), Some("81"));
    // Once changed, it is a value as any other.
    field(&harness, "Push-ups").click();
    harness.run();
    field(&harness, "Weight").click();
    harness.run();
    harness.key_press(egui::Key::End);
    harness.run();
    field(&harness, "Weight").type_text("5");
    harness.run();
    assert_eq!(holds(&harness, "Weight").as_deref(), Some("815"));
    Ok(())
}

#[test]
fn an_entry_with_nothing_in_it_asks_for_a_value_or_a_line() -> TestResult {
    let (store, note) = with_note()?;
    let tallies = Tallies::new(&store);
    tallies.add_field(&note, "Pages", "pages", None, None)?;
    let mut harness = window(&store, Some(&note));
    click_button(&mut harness, "Add entry");
    click_button(&mut harness, "Save");
    assert!(shows(&harness, "Enter a value or a line of text."));
    type_into(&mut harness, "Pages", "1,5");
    type_into(&mut harness, "Line of text", "Chapter one");
    click_button(&mut harness, "Save");
    let entries = tallies.entries(&note, &Default::default())?;
    assert_eq!(entries.len(), 1);
    assert_eq!(entries[0].line, "Chapter one");
    assert_eq!(
        entries[0].values.values().copied().collect::<Vec<_>>(),
        [1.5]
    );
    assert!(shows_part(&harness, "Chapter one"));
    Ok(())
}

#[test]
fn editing_an_entry_writes_only_what_was_retyped_and_keeps_its_time_of_day() -> TestResult {
    let (store, note) = with_note()?;
    let tallies = Tallies::new(&store);
    let lift = tallies.add_field(&note, "Lift", "kg", None, None)?;
    let reps = tallies.add_field(&note, "Reps", "times", None, None)?;
    let values = BTreeMap::from([(lift.clone(), 82.5), (reps.clone(), 8.0)]);
    let entry = tallies.add(&note, &values, "", None)?;
    let mut harness = window(&store, Some(&note));
    entry_row(&harness, "Lift 82.5 kg").click_accesskit();
    harness.run();
    assert!(shows(&harness, "Entry"));
    assert_eq!(holds(&harness, "Lift").as_deref(), Some("82.5"));
    type_into(&mut harness, "Reps", "10");
    click_button(&mut harness, "Day before");
    assert!(shows(&harness, "Sun, 01.03.2026"));
    click_button(&mut harness, "Save");
    let edited = tallies.entry_by_id(&entry.id)?.ok_or("the entry")?;
    assert_eq!(edited.values.get(&reps), Some(&10.0));
    assert_eq!(edited.at, entry.at - Duration::days(1));
    let lift_key = format!("v:{lift}");
    let written = store
        .history(&entry.id)?
        .into_iter()
        .filter(|e| e.field == lift_key)
        .count();
    assert_eq!(written, 1, "the value not retyped stays as it was");
    Ok(())
}

#[test]
fn a_day_moved_across_a_change_of_the_clocks_keeps_its_time_of_day() -> TestResult {
    // Noon in Berlin on summer time, moved back onto winter time.
    let at = DateTime::parse_from_rfc3339("2026-03-30T10:00:00Z")?.with_timezone(&Utc);
    let moved = moved_to(at, Day::new(2026, 3, 28), &berlin);
    assert_eq!(moved.to_rfc3339(), "2026-03-28T11:00:00+00:00");
    let back = moved_to(moved, Day::new(2026, 3, 30), &berlin);
    assert_eq!(back, at);
    Ok(())
}

#[test]
fn deleting_an_entry_asks_nothing_and_removed_entries_bring_it_back() -> TestResult {
    let (store, note) = with_note()?;
    let tallies = Tallies::new(&store);
    let pages = tallies.add_field(&note, "Pages", "pages", None, None)?;
    let entry = tallies.add(&note, &BTreeMap::from([(pages, 12.0)]), "Book", None)?;
    // On its detailed card.
    let mut harness = window(&store, None);
    assert!(!shows(&harness, "Removed entries"));
    let edits = |h: &Harness<'_, App>| h.query_all_by_label("Edit").count();
    let before = edits(&harness);
    entry_row(&harness, "Book").click_secondary();
    harness.run();
    assert_eq!(edits(&harness), before + 1);
    // Picked as a screen reader does, the menu closes all the same.
    click(&mut harness, "Delete")?;
    assert_eq!(edits(&harness), before);
    assert!(!shows_part(&harness, "Delete this entry?"));
    assert!(
        tallies
            .entry_by_id(&entry.id)?
            .ok_or("the entry")?
            .is_trashed()
    );
    assert!(shows(&harness, "No entries yet."));
    // Folded, closed until opened, and remembered on this Device.
    assert!(shows(&harness, "Removed entries"));
    assert!(!shows(&harness, "Restore"));
    click(&mut harness, "Removed entries")?;
    assert_eq!(
        store.local_setting("tallyRemovedOpen")?.as_deref(),
        Some("true")
    );
    click_button(&mut harness, "Restore");
    assert!(
        !tallies
            .entry_by_id(&entry.id)?
            .ok_or("the entry")?
            .is_trashed()
    );
    assert!(!shows(&harness, "Removed entries"));
    Ok(())
}

#[test]
fn the_entry_page_deletes_without_asking_and_ctrl_z_brings_it_back() -> TestResult {
    let (store, note) = with_note()?;
    let tallies = Tallies::new(&store);
    tallies.add_field(&note, "Pages", "pages", None, None)?;
    let entry = tallies.add(&note, &BTreeMap::new(), "Skimmed", None)?;
    let mut harness = window(&store, Some(&note));
    entry_row(&harness, "Skimmed").click_accesskit();
    harness.run();
    click_button(&mut harness, "Delete");
    assert!(
        tallies
            .entry_by_id(&entry.id)?
            .ok_or("the entry")?
            .is_trashed()
    );
    assert!(!shows(&harness, "Entry"), "the page closes");
    harness.key_press_modifiers(egui::Modifiers::COMMAND, egui::Key::Z);
    harness.run();
    assert!(
        !tallies
            .entry_by_id(&entry.id)?
            .ok_or("the entry")?
            .is_trashed()
    );
    Ok(())
}

#[test]
fn a_hidden_field_returns_with_its_values() -> TestResult {
    let (store, note) = with_note()?;
    let tallies = Tallies::new(&store);
    let pages = tallies.add_field(&note, "Pages", "pages", None, None)?;
    tallies.add(&note, &BTreeMap::from([(pages.clone(), 30.0)]), "", None)?;
    let mut harness = window(&store, Some(&note));
    assert!(shows(&harness, "Chart of Pages, 1 bars"));
    click_button(&mut harness, "Pages");
    assert!(shows(&harness, "Field"));
    assert!(shows(&harness, "Hide field"));
    click_button(&mut harness, "Hide field");
    assert!(tallies.by_note(&note)?.ok_or("a Tally")?.fields[0].hidden);
    assert!(shows(&harness, "Hide field: Hidden"));
    assert!(!shows(&harness, "Chart of Pages, 1 bars"));
    click_button(&mut harness, "Pages");
    click_button(&mut harness, "Show field again");
    assert!(!tallies.by_note(&note)?.ok_or("a Tally")?.fields[0].hidden);
    assert!(shows(&harness, "Chart of Pages, 1 bars"));
    assert!(shows_part(&harness, "Pages 30 pages"));
    Ok(())
}

#[test]
fn once_entries_hold_values_only_units_of_the_same_kind_are_offered() -> TestResult {
    let (store, note) = with_note()?;
    let tallies = Tallies::new(&store);
    let lift = tallies.add_field(&note, "Lift", "kg", None, None)?;
    tallies.add(&note, &BTreeMap::from([(lift, 80.0)]), "", None)?;
    let mut harness = window(&store, Some(&note));
    click_button(&mut harness, "Lift");
    assert!(shows(
        &harness,
        "Entries hold values for this field, so its kind of unit stays."
    ));
    // Every unit of its kind, a click away.
    assert!(suggested(&harness, "kg") && suggested(&harness, "g"));
    for other in ["km", "s", "Another unit"] {
        assert!(!suggested(&harness, other), "{other}");
    }
    type_into(&mut harness, "Unit", "kilo");
    assert!(suggested(&harness, "kg"));
    assert!(!suggested(&harness, "km") && !suggested(&harness, "km/h"));
    // Another kind is not saved, and the field says why.
    type_into(&mut harness, "Unit", "pages");
    click_button(&mut harness, "Save");
    assert_eq!(
        harness
            .query_all_by_label("Entries hold values for this field, so its kind of unit stays.")
            .count(),
        2
    );
    assert_eq!(
        tallies.by_note(&note)?.ok_or("a Tally")?.fields[0].unit,
        "kg"
    );
    // Within the kind it changes; the values stay in kilograms.
    type_into(&mut harness, "Unit", "Gram");
    click_button(&mut harness, "g");
    click_button(&mut harness, "Save");
    assert_eq!(
        tallies.by_note(&note)?.ok_or("a Tally")?.fields[0].unit,
        "g"
    );
    assert!(shows_part(&harness, "Lift 80000 g"));
    Ok(())
}

#[test]
fn the_bars_follow_the_tallys_length_and_older_entries_fold() -> TestResult {
    let (store, note) = with_note()?;
    let tallies = Tallies::new(&store);
    let pages = tallies.add_field(&note, "Pages", "pages", None, None)?;
    let now = store.now();
    // On ten days, each entry at an instant of its own.
    for day in 0..31 {
        let at = now - Duration::days(day % 10) - Duration::seconds(day);
        let values = BTreeMap::from([(pages.clone(), 1.0)]);
        tallies.add(&note, &values, &format!("Read #{day}#"), Some(at))?;
    }
    // On its detailed card.
    let mut harness = window(&store, None);
    assert!(shows(&harness, "Chart of Pages, 10 bars"));
    assert!(shows(&harness, "Highest bar: 4 pages"));
    // Newest first, the latest five, the older folded under how many:
    // today's four, then yesterday's latest.
    for shown in ["#0#", "#10#", "#20#", "#30#", "#1#"] {
        assert!(shows_part(&harness, shown), "{shown}");
    }
    assert!(!shows_part(&harness, "#11#"));
    let first = entry_row(&harness, "#0#").rect().top();
    assert!(first < entry_row(&harness, "#1#").rect().top());
    click_button(&mut harness, "26 older entries");
    assert!(shows_part(&harness, "#29#"));
    assert_eq!(
        store
            .local_setting(&format!("tallyEntriesShown:{note}"))?
            .as_deref(),
        Some("true")
    );
    click_button(&mut harness, "26 older entries");
    assert!(!shows_part(&harness, "#11#"));
    assert_eq!(
        store.local_setting(&format!("tallyEntriesShown:{note}"))?,
        None
    );
    // The bar length lies on the Note (#264); the Device's former
    // setting is read no more.
    store.set_local_setting(&format!("tallyPeriod:{note}"), "year")?;
    tallies.set_bar(&note, TallyPeriod::Month)?;
    let again = window(&store, None);
    // From the 21st of February to the 2nd of March.
    assert!(shows(&again, "Chart of Pages, 2 bars"));
    assert!(shows(&again, "Feb 2026 to Mar 2026"));
    assert!(shows(&again, "Highest bar: 24 pages"));
    assert!(!shows(&again, "Month"));
    Ok(())
}

#[test]
fn the_note_dialog_holds_only_the_setup_and_a_badge_opens_the_field() -> TestResult {
    let (store, note) = with_note()?;
    let tallies = Tallies::new(&store);
    let pages = tallies.add_field(&note, "Pages", "pages", Some(50.0), None)?;
    tallies.add(&note, &BTreeMap::from([(pages, 30.0)]), "", None)?;
    // The card in its compact view, so all a Tally shows is the dialog's.
    store.set_local_setting("compactNotes:allNotes", "true")?;
    let mut harness = window(&store, Some(&note));
    assert!(shows(&harness, "Pages 30 / 50 pages"));
    assert!(shows(&harness, "Fields"));
    assert!(shows(&harness, "Unit: pages"));
    assert!(shows(&harness, "Target: 50 pages"));
    for gone in [
        "Add entry",
        "One bar per",
        "Entries",
        "Chart of Pages, 1 bars",
    ] {
        assert!(!shows(&harness, gone), "{gone}");
    }
    click_button(&mut harness, "Target: 50 pages");
    assert!(shows(&harness, "Field"));
    type_into(&mut harness, "Target (optional)", "60");
    click_button(&mut harness, "Save");
    assert_eq!(
        tallies.by_note(&note)?.ok_or("a Tally")?.fields[0].target,
        Some(60.0)
    );
    assert!(shows(&harness, "Target: 60 pages"));
    click_button(&mut harness, "Add field");
    assert!(shows(&harness, "New field"));
    Ok(())
}

#[test]
fn the_setups_badges_set_the_bar_length_and_the_number_of_sets() -> TestResult {
    let (store, note) = with_note()?;
    let tallies = Tallies::new(&store);
    tallies.add_field(&note, "Reps", "", None, None)?;
    store.set_local_setting("compactNotes:allNotes", "true")?;
    let mut harness = window(&store, Some(&note));
    click_button(&mut harness, "One bar per: Day");
    click_radio(&mut harness, "Week");
    let tally = tallies.by_note(&note)?.ok_or("a Tally")?;
    assert_eq!(tally.bar, TallyPeriod::Week);
    assert!(shows(&harness, "One bar per: Week"));
    // A number of sets, 1 at first, each step written at once (obf-1159).
    assert!(!shows(&harness, "Fewer"));
    click_button(&mut harness, "Sets: 1");
    click(&mut harness, "More")?;
    click(&mut harness, "More")?;
    assert_eq!(tallies.by_note(&note)?.ok_or("a Tally")?.sets, 3);
    assert_eq!(
        store.current(&note, oldbrainfix_core::tallies::keys::SETS)?,
        Some("true".into())
    );
    click(&mut harness, "Fewer")?;
    assert_eq!(tallies.by_note(&note)?.ok_or("a Tally")?.sets, 2);
    harness.key_press(egui::Key::Escape);
    harness.run();
    assert!(shows(&harness, "Sets: 2"));
    Ok(())
}

#[test]
fn a_tally_of_sets_starts_each_entry_with_them_and_shows_them_by_its_targets() -> TestResult {
    let (store, note) = with_note()?;
    let tallies = Tallies::new(&store);
    let reps = tallies.add_field(&note, "Reps", "", Some(10.0), None)?;
    tallies.set_sets(&note, 3)?;
    store.set_local_setting("compactNotes:allNotes", "true")?;
    // Its compact card and its setup name the sets after the target.
    let dialog = window(&store, Some(&note));
    assert!(shows(&dialog, "Reps 0 / 10 ×3"));
    assert!(shows(&dialog, "Target: 10 ×3"));
    store.remove_local_setting("compactNotes:allNotes")?;
    let mut harness = window(&store, None);
    click_button(&mut harness, "Add entry");
    // As many sets as its number, each from the targets, and Add set.
    for set in 1..=3 {
        assert!(shows(&harness, &format!("Set {set}")), "{set}");
    }
    assert!(!shows(&harness, "Set 4"));
    assert_eq!(
        harness
            .query_all_by_role_and_label(Role::TextInput, "Reps")
            .filter_map(|n| n.accesskit_node().value())
            .collect::<Vec<_>>(),
        ["10", "10", "10"]
    );
    click_button(&mut harness, "Add set");
    assert!(shows(&harness, "Set 4"));
    click_button(&mut harness, "Remove set 4");
    click_button(&mut harness, "Remove set 3");
    click_button(&mut harness, "Save");
    let entry = tallies
        .entries(&note, &Default::default())?
        .pop()
        .ok_or("an entry")?;
    assert_eq!(entry.more, vec![BTreeMap::from([(reps, 10.0)])]);
    // Fewer sets than its number say so.
    assert!(shows_part(&harness, "2/3 sets"));
    Ok(())
}

#[test]
fn add_set_starts_with_the_set_before_and_each_field_totals_its_sets_by_its_rule() -> TestResult {
    let (store, note) = with_note()?;
    let tallies = Tallies::new(&store);
    let weight = tallies.add_field(&note, "Weight", "kg", None, Some(TallyRule::Max))?;
    let reps = tallies.add_field(&note, "Reps", "", None, None)?;
    tallies.set_sets(&note, 2)?;
    let mut harness = window(&store, None);
    click_button(&mut harness, "Add entry");
    assert!(shows(&harness, "Set 1"));
    // It starts with as many sets as the Tally's number (obf-1159).
    click_button(&mut harness, "Remove set 2");
    assert!(!shows(&harness, "Set 2"));
    type_into(&mut harness, "Weight", "60");
    type_into(&mut harness, "Reps", "10");
    assert!(in_accent(&harness, "Add set"));
    click_button(&mut harness, "Add set");
    assert!(shows(&harness, "Set 2"));
    // The new set starts with the values of the one before.
    assert_eq!(holds(&harness, "Reps").as_deref(), Some("10"));
    type_into(&mut harness, "Reps", "8");
    click_button(&mut harness, "Add set");
    click_button(&mut harness, "Remove set 3");
    assert!(!shows(&harness, "Set 3"));
    click_button(&mut harness, "Save");
    let entry = tallies
        .entries(&note, &Default::default())?
        .pop()
        .ok_or("an entry")?;
    assert_eq!(
        entry.values,
        BTreeMap::from([(weight.clone(), 60.0), (reps.clone(), 10.0)])
    );
    assert_eq!(
        entry.more,
        vec![BTreeMap::from([(weight, 60.0), (reps, 8.0)])]
    );
    assert!(shows_part(&harness, "1. Weight 60 kg · Reps 10"));
    assert!(shows_part(&harness, "2. Weight 60 kg · Reps 8"));
    assert!(shows(&harness, "Highest bar: 18"));
    assert!(shows(&harness, "Highest bar: 60 kg"));
    Ok(())
}

#[test]
fn a_check_field_is_a_box_per_entry_and_shows_its_ticks_in_a_grid() -> TestResult {
    let (store, note) = with_note()?;
    let mut harness = window(&store, Some(&note));
    click_button(&mut harness, "Make it a Tally");
    type_into(&mut harness, "Name", "Wiped");
    harness
        .get_by_role_and_label(Role::RadioButton, "Check field")
        .click_accesskit();
    harness.run();
    assert!(
        harness
            .query_all_by_role_and_label(Role::TextInput, "Unit")
            .next()
            .is_none()
    );
    assert!(!shows(&harness, "Their sum"));
    click_button(&mut harness, "Save");
    let tallies = Tallies::new(&store);
    let field = tallies.by_note(&note)?.ok_or("a Tally")?.fields[0].clone();
    assert!(field.check);
    assert!(shows(&harness, "Kind of field: Check field"));
    let ticked = BTreeMap::from([(field.id.clone(), 1.0)]);
    tallies.add(&note, &ticked, "", None)?;
    let mut card = window(&store, None);
    click_button(&mut card, "Add entry");
    card.get_by_role_and_label(Role::CheckBox, "Wiped")
        .click_accesskit();
    card.run();
    click_button(&mut card, "Save");
    assert_eq!(tallies.entries(&note, &Default::default())?.len(), 2);
    assert!(shows_part(&card, "✓ Wiped"));
    // Two ticks today, one X in its grid in place of a chart (obf-1375).
    assert!(shows(&card, "Today, Mon, Mar 2: ticked"));
    assert!(!shows_part(&card, "Chart of Wiped"));
    Ok(())
}

#[test]
fn a_check_fields_page_offers_no_target_and_keeps_one_stored_before() -> TestResult {
    let (store, note) = with_note()?;
    let mut harness = window(&store, Some(&note));
    click_button(&mut harness, "Make it a Tally");
    type_into(&mut harness, "Name", "Wiped");
    // A target typed before Check is picked leaves with its field.
    type_into(&mut harness, "Target (optional)", "3");
    click_radio(&mut harness, "Check field");
    assert!(
        harness
            .query_all_by_role_and_label(Role::TextInput, "Target (optional)")
            .next()
            .is_none()
    );
    click_button(&mut harness, "Save");
    let tallies = Tallies::new(&store);
    let field = tallies.by_note(&note)?.ok_or("a Tally")?.fields[0].clone();
    assert!(field.check);
    assert_eq!(field.target, None);
    // One an older version stored: no badge, no field, kept on Save.
    tallies.set_target(&note, &field.id, Some(5.0))?;
    let mut dialog = window(&store, Some(&note));
    assert!(shows(&dialog, "Kind of field: Check field"));
    assert!(!shows_part(&dialog, "Target:"));
    click_button(&mut dialog, "Kind of field: Check field");
    assert!(shows(&dialog, "Field"));
    assert!(
        dialog
            .query_all_by_role_and_label(Role::TextInput, "Target (optional)")
            .next()
            .is_none()
    );
    type_into(&mut dialog, "Name", "Tidied");
    click_button(&mut dialog, "Save");
    let kept = tallies.by_note(&note)?.ok_or("a Tally")?.fields[0].clone();
    assert_eq!(kept.name, "Tidied");
    assert_eq!(kept.target, Some(5.0));
    Ok(())
}

#[test]
fn a_tally_a_multiplier_made_shows_its_entries_as_sets() -> TestResult {
    let (store, note) = with_note()?;
    let tallies = Tallies::new(&store);
    let reps = tallies.add_field(&note, "Reps", "reps", Some(50.0), None)?;
    let rounds = tallies.add_field(&note, "Rounds", "", None, None)?;
    // As #200 wrote it.
    let key = oldbrainfix_core::tallies::keys::field(&rounds, "multiplies");
    store.append(&note, &key, Some(&reps), None)?;
    let both = BTreeMap::from([(reps.clone(), 20.0), (rounds, 3.0)]);
    tallies.add(&note, &both, "", None)?;
    let harness = window(&store, None);
    assert!(shows_part(&harness, "1. Reps 20 reps"));
    assert!(shows_part(&harness, "3. Reps 20 reps"));
    assert!(shows(&harness, "Highest bar: 60 reps"));
    assert!(!shows_part(&harness, "Chart of Rounds"));
    store.set_local_setting("compactNotes:allNotes", "true")?;
    let compact = window(&store, None);
    // It counts in sets, as many as its newest entry holds (obf-1159).
    assert!(shows(&compact, "Reps 60 / 50 reps ×3"));
    Ok(())
}

#[test]
fn the_unit_setting_follows_the_region_until_a_system_is_chosen() -> TestResult {
    let store = Arc::new(device(4, "Desk")?);
    let mut harness = window(&store, None);
    harness.state_mut().set_region(Some("US"));
    harness.state_mut().open_settings(SettingsGroup::Look);
    harness.run();
    assert!(shows(&harness, "Units"));
    assert!(radio_on(&harness, "As this computer's region: imperial"));
    click_radio(&mut harness, "Metric (kg, km, °C)");
    let settings = DeviceSettings::new(&store);
    assert_eq!(settings.chosen_unit_system()?, Some(UnitSystem::Metric));
    assert!(radio_on(&harness, "Metric (kg, km, °C)"));
    click_radio(&mut harness, "As this computer's region: imperial");
    assert_eq!(settings.chosen_unit_system()?, None);
    Ok(())
}

#[test]
fn the_region_is_read_from_the_systems_locale() {
    assert_eq!(region_of(Some("en-US")).as_deref(), Some("US"));
    assert_eq!(region_of(Some("de_DE.UTF-8")).as_deref(), Some("DE"));
    assert_eq!(region_of(Some("zh-Hans-CN")).as_deref(), Some("CN"));
    assert_eq!(region_of(Some("en")), None);
    assert_eq!(region_of(None), None);
}

/// Ann's Household with her Note "Push-ups" in it, a Tally, shared with
/// Ben as a Member: both stores and the Note's id.
fn shared() -> Result<(Arc<Store>, Store, String), Box<dyn std::error::Error>> {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let house = Places::new(&ann).add_area("Household")?;
    let note = Notes::new(&ann).capture("Push-ups", Some(&house.id), None)?;
    Tallies::new(&ann).add_field(&note.id, "Count", "times", None, None)?;
    let area = ann.share(&house.id)?;
    let request = sync_request_as(
        &ben,
        &ann.version_vector()?,
        "Phone",
        &ann.device_id()?,
        "",
        Joining::Invited,
    )?;
    let invite = Invite {
        area,
        role: AreaRole::Member,
    };
    let (answer, _) =
        answer_sync_inviting(&ann, &request, "Desk", Some(&invite))?.ok_or("an answer")?;
    apply_answer_as(&ben, &answer, true, None)?;
    for (store, peer) in [(&ann, &ben), (&ben, &ann)] {
        store.remember_device(&PairedDevice {
            id: peer.device_id()?,
            name: String::new(),
            fingerprint: String::new(),
            host: None,
            port: None,
            last_sync: store.now(),
            shared: true,
        })?;
    }
    Ok((Arc::new(ann), ben, note.id))
}

#[test]
fn in_a_shared_area_the_own_entries_show_until_everyones_are_picked() -> TestResult {
    let (ann, ben, note) = shared()?;
    let count = Tallies::new(&ann).by_note(&note)?.ok_or("a Tally")?.fields[0]
        .id
        .clone();
    Tallies::new(&ann).add(
        &note,
        &BTreeMap::from([(count.clone(), 10.0)]),
        "Ann's",
        None,
    )?;
    Tallies::new(&ben).add(&note, &BTreeMap::from([(count, 15.0)]), "Ben's", None)?;
    let request = sync_request(&ben, &ann.version_vector()?, "Phone", &ann.device_id()?, "")?;
    let (answer, _) = answer_sync(&ann, &request, "Desk")?.ok_or("an answer")?;
    apply_answer_as(&ben, &answer, true, None)?;
    // The compact card counts Ann's own, as the detailed one does at
    // first (#190).
    ann.set_local_setting("compactNotes:allNotes", "true")?;
    let harness = window(&ann, None);
    assert!(shows(&harness, "Count 10 times"));
    ann.set_local_setting("compactNotes:allNotes", "false")?;
    let mut harness = window(&ann, None);
    assert!(shows(&harness, "Show entries"));
    assert!(radio_on(&harness, "Mine"));
    assert!(shows_part(&harness, "Ann's"));
    assert!(!shows_part(&harness, "Ben's"));
    assert!(shows(&harness, "Highest bar: 10 times"));
    click_radio(&mut harness, "Everyone's");
    assert!(shows_part(&harness, "Ann's"));
    assert!(shows_part(&harness, "Ben · Count 15 times · Ben's"));
    // Both on one day: their sum.
    assert!(shows(&harness, "Highest bar: 25 times"));
    click_radio(&mut harness, "Ben");
    assert!(!shows_part(&harness, "Ann's"));
    assert!(shows_part(&harness, "Ben's"));
    Ok(())
}

/// Whether the words `label` are drawn in the accent's text colour, as a
/// text button's (obf-1112).
fn in_accent(harness: &Harness<'_, App>, label: &str) -> bool {
    fn flat(shape: &egui::Shape, label: &str, accent: egui::Color32) -> bool {
        match shape {
            egui::Shape::Vec(shapes) => shapes.iter().any(|s| flat(s, label, accent)),
            egui::Shape::Text(text) => text.galley.text() == label && text.fallback_color == accent,
            _ => false,
        }
    }
    let accent = harness.ctx.global_style().visuals.hyperlink_color;
    harness
        .output()
        .shapes
        .iter()
        .any(|clipped| flat(&clipped.shape, label, accent))
}
