//! A Check field's last tick and counts (obf-1203): a Tally with a Check
//! field shows on its detailed card, its compact card and in its setup
//! the day it was last ticked, "Last: 3 days ago", and how often it was
//! ticked this calendar week, month and year, an entry set to an earlier
//! day counting on that day; never ticked, "Not yet". "Met with
//! someone…" on the New Tally page asks only who was met and makes "Met
//! with" and the name, a Tally of the one Check field "Met" linked to a
//! Person picked, or to a new one of the name typed (obf-1244); "New
//! Tally" turns the page back, the name kept.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing,
    clippy::arithmetic_side_effects,
    clippy::string_slice
)]

use std::collections::BTreeMap;
use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, NaiveDateTime, Utc};
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::person_notes::PersonNotes;
use oldbrainfix_core::relations::{Relations, kinds};
use oldbrainfix_core::{Notes, OwnProfile, Places, SigningKey, Store, Tallies};
use oldbrainfix_gui::l10n::L10n;
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

fn berlin(utc: DateTime<Utc>) -> NaiveDateTime {
    utc.with_timezone(&chrono_tz::Europe::Berlin).naive_local()
}

/// A store on a clock that moves a second per read from Monday
/// 2026-03-02 noon, with the Area "Friends": the store and the Area.
fn device() -> Result<(Arc<Store>, String), Box<dyn std::error::Error>> {
    let start = DateTime::parse_from_rfc3339("2026-03-02T11:00:00Z")?.with_timezone(&Utc);
    let ticks = Arc::new(AtomicI64::new(0));
    let clock = Box::new(move || start + Duration::seconds(ticks.fetch_add(1, Ordering::SeqCst)));
    let store = Store::in_memory(clock, || Ok(SigningKey::from_seed([5; 32])))?;
    OwnProfile::new(&store).apply_defaults("Desk", None)?;
    let friends = Places::new(&store).add_area("Friends")?.id;
    Ok((Arc::new(store), friends))
}

/// The Tally "Met with Anna" in `area`, of the one Check field "Met":
/// its Note's id and the field's.
fn met_tally(store: &Store, area: &str) -> Result<(String, String), Box<dyn std::error::Error>> {
    let note = Notes::new(store).capture("Met with Anna", Some(area), None)?;
    let field = Tallies::new(store).add_check(&note.id, "Met", None)?;
    Ok((note.id, field))
}

/// The window over `store` in English on Berlin's clock, showing
/// `selection`.
fn window(store: &Arc<Store>, selection: Selection) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), "en");
    app.set_wall_clock(Arc::new(berlin));
    app.set_region(Some("DE"));
    app.select(selection);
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

#[test]
fn a_check_field_shows_its_last_tick_and_its_counts_by_the_day_each_entry_counts_for() -> TestResult
{
    let (store, friends) = device()?;
    let (note, met) = met_tally(&store, &friends)?;
    let tallies = Tallies::new(&store);
    let ticked = BTreeMap::from([(met.clone(), 1.0)]);
    let now = store.now();
    // Friday the 27th of February, the 28th of January and last year;
    // the week began on Monday the 2nd of March, as in Germany.
    for days in [3, 33, 400] {
        tallies.add(&note, &ticked, "", Some(now - Duration::days(days)))?;
    }
    let counts = "This week 0 · this month 0 · this year 2";
    // On its detailed card.
    let harness = window(&store, Selection::All);
    assert!(shows(&harness, "Last: 3 days ago"));
    assert!(shows(&harness, counts));
    assert!(!shows(&harness, "Not yet"));
    // On its compact card, under its field's total.
    store.set_local_setting("compactNotes:allNotes", "true")?;
    let compact = window(&store, Selection::All);
    assert!(shows(&compact, "Last: 3 days ago"));
    assert!(shows(&compact, counts));
    // Ticked today, it was last ticked today and counts this week.
    tallies.add(&note, &ticked, "", None)?;
    let today = window(&store, Selection::All);
    assert!(shows(&today, "Last: today"));
    assert!(shows(&today, "This week 1 · this month 1 · this year 3"));
    Ok(())
}

#[test]
fn a_check_field_never_ticked_shows_not_yet_and_no_counts() -> TestResult {
    let (store, friends) = device()?;
    met_tally(&store, &friends)?;
    let harness = window(&store, Selection::All);
    assert!(shows(&harness, "Not yet"));
    assert!(!shows_part(&harness, "Last:"));
    assert!(!shows_part(&harness, "This week"));
    store.set_local_setting("compactNotes:allNotes", "true")?;
    let compact = window(&store, Selection::All);
    assert!(shows(&compact, "Not yet"));
    Ok(())
}

#[test]
fn met_with_someone_makes_a_tally_named_after_the_person_with_one_check_field() -> TestResult {
    let (store, friends) = device()?;
    let t = L10n::new("en");
    let mut harness = window(&store, Selection::Place(friends.clone()));
    harness.get_by_label("Add here").click();
    harness.run();
    click(&mut harness, "Tally")?;
    assert!(shows(&harness, t.new_tally()));
    // A name typed first stays, as the person's.
    harness.get_by(|n| n.is_focused()).type_text("Anna");
    harness.run();
    click(&mut harness, t.tally_met_with())?;
    assert!(shows(&harness, t.tally_met_with_title()));
    assert!(!shows(&harness, t.tally_add_field()));
    // "New Tally" turns it back, and "Met with someone…" again.
    click(&mut harness, t.new_tally())?;
    assert!(shows(&harness, t.tally_add_field()));
    assert!(!shows(&harness, t.tally_met_with_title()));
    click(&mut harness, t.tally_met_with())?;
    click(&mut harness, t.save())?;
    assert!(!shows(&harness, t.tally_met_with_title()));
    // The new Person is the first: the Area for people is offered.
    assert!(shows(&harness, t.desk_people_area_question()));
    click(&mut harness, t.not_now())?;
    let notes = Notes::new(&store).all()?;
    let made = notes
        .iter()
        .find(|n| n.text == "Met with Anna")
        .ok_or("the Tally's Note")?;
    assert_eq!(made.place.as_deref(), Some(friends.as_str()));
    let anna = notes
        .iter()
        .find(|n| n.text == "Anna")
        .ok_or("the Person's Note")?;
    assert!(PersonNotes::new(&store).is_person(&anna.id)?);
    assert_eq!(anna.place.as_deref(), Some(friends.as_str()));
    let held = Relations::new(&store).held_by(&made.id)?;
    assert_eq!(held.len(), 1);
    assert_eq!(
        (held[0].kind.as_str(), held[0].target.as_str()),
        (kinds::MET, anna.id.as_str())
    );
    let tally = Tallies::new(&store).by_note(&made.id)?.ok_or("the Tally")?;
    assert_eq!(tally.fields.len(), 1);
    assert_eq!(tally.fields[0].name, "Met");
    assert!(tally.fields[0].check);
    let card = window(&store, Selection::Place(friends));
    assert!(shows(&card, "Not yet"));
    Ok(())
}

#[test]
fn met_with_someone_picks_a_person_listed_by_what_is_typed() -> TestResult {
    let (store, friends) = device()?;
    let t = L10n::new("en");
    let persons = PersonNotes::new(&store);
    let anna = persons.add("Anna Weber", None)?;
    persons.add("Ben", None)?;
    let mut harness = window(&store, Selection::Place(friends));
    harness.get_by_label("Add here").click();
    harness.run();
    click(&mut harness, "Tally")?;
    click(&mut harness, t.tally_met_with())?;
    assert!(shows(&harness, "Anna Weber"));
    assert!(shows(&harness, "Ben"));
    harness.get_by(|n| n.is_focused()).type_text("web");
    harness.run();
    assert!(!shows(&harness, "Ben"));
    click(&mut harness, "Anna Weber")?;
    click(&mut harness, t.save())?;
    assert!(!shows(&harness, t.tally_met_with_title()));
    // No new Person, so no Area for people offered.
    assert!(!shows(&harness, t.desk_people_area_question()));
    let notes = Notes::new(&store).all()?;
    assert_eq!(notes.len(), 3);
    let made = notes
        .iter()
        .find(|n| n.text == "Met with Anna Weber")
        .ok_or("the Tally's Note")?;
    let held = Relations::new(&store).held_by(&made.id)?;
    assert_eq!(held.len(), 1);
    assert_eq!(held[0].target, anna);
    Ok(())
}
