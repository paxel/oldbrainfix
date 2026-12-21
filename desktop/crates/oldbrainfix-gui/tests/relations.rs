//! Relations between Notes on the desktop (obf-1237, ADR 0072), driven
//! headless by egui_kittest: Relate to… under Add picks another Note as
//! Merge into… does, then "How is it related?" its kind, worded from the
//! Note open, and an optional note; both Notes show it under "Related",
//! each from its own side, a click on the row opening the other Note, but
//! a part, which shows below the Note it is part of (obf-1238). A kind held to that Note already is greyed. The remove
//! button takes it away at once and Ctrl+Z makes it again; a Note this
//! Device may not change shows neither Relate to… nor a remove button. A
//! kind another app wrote shows by its name, and the AI review words a
//! Relation it drafts. Change Relation sets its kind and note, the pencil
//! opens the other Note on top, closing it coming back, and a Tally's row
//! adds an entry (obf-1352).

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing,
    clippy::arithmetic_side_effects,
    clippy::string_slice
)]

mod rail;
use oldbrainfix_gui::app::open_note_groups;
use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, Utc};
use egui::accesskit::Role;
use egui::{Key, Modifiers};
use egui_kittest::Harness;
use egui_kittest::kittest::{NodeT, Queryable};
use oldbrainfix_core::lan::{Joining, answer_sync_inviting, apply_answer_as, sync_request_as};
use oldbrainfix_core::relations::{Relation, Relations, keys, kinds};
use oldbrainfix_core::{
    AreaRole, Invite, Notes, OwnProfile, PairedDevice, Places, SigningKey, Store,
};
use oldbrainfix_gui::ai_view::read_review;
use oldbrainfix_gui::l10n::L10n;
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

const TRIP: &str = "Paris trip";
const DAY: &str = "Day one in Paris";

/// A store on a clock that moves a microsecond per read, seeded `seed`,
/// with its own Profile named `name`.
fn store_of(seed: u8, name: &str) -> Result<Store, Box<dyn std::error::Error>> {
    let start = DateTime::parse_from_rfc3339("2026-12-06T09:00:00Z")?.with_timezone(&Utc);
    let ticks = Arc::new(AtomicI64::new(0));
    let clock =
        Box::new(move || start + Duration::microseconds(ticks.fetch_add(1, Ordering::SeqCst)));
    let store = Store::in_memory(clock, move || Ok(SigningKey::from_seed([seed; 32])))?;
    open_note_groups(&store)?;
    OwnProfile::new(&store).apply_defaults(name, None)?;
    Ok(store)
}

/// A store with the Notes "Paris trip" and "Day one in Paris" filed in
/// Home: the store, the trip's id and the day's.
fn trip_and_day() -> Result<(Arc<Store>, String, String), Box<dyn std::error::Error>> {
    let store = store_of(9, "Desk")?;
    let home = Places::new(&store).add_area("Home")?.id;
    let notes = Notes::new(&store);
    let trip = notes.capture(TRIP, Some(&home), None)?.id;
    let day = notes.capture(DAY, Some(&home), None)?.id;
    Ok((Arc::new(store), trip, day))
}

/// The window over `store` in English on All Notes, the Note `note` open
/// in the Note dialog.
fn window(store: &Arc<Store>, note: &str) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), "en");
    app.select(Selection::All);
    app.select_note(note);
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 1200.0))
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

/// A screen reader's click on the last widget of `role` labelled
/// `label`: a dialog's, drawn over the window's of the same name.
fn click(harness: &mut Harness<'_, App>, role: Role, label: &str) -> TestResult {
    rail::reveal(harness, label);
    harness
        .query_all_by_role_and_label(role, label)
        .last()
        .ok_or(format!("no {role:?} {label:?}"))?
        .click_accesskit();
    harness.run();
    Ok(())
}

fn has(harness: &Harness<'_, App>, role: Role, label: &str) -> bool {
    harness
        .query_all_by_role_and_label(role, label)
        .next()
        .is_some()
}

/// Whether a Label reads `text`: a label's text is its value.
fn says(harness: &Harness<'_, App>, text: &str) -> bool {
    harness.query_all_by_value(text).next().is_some()
}

#[test]
fn relate_to_picks_a_note_then_its_kind_and_both_notes_show_it() -> TestResult {
    let (store, trip, day) = trip_and_day()?;
    let mut harness = window(&store, &day);
    assert!(!says(&harness, "Related"));
    click(&mut harness, Role::Button, "Relate to…")?;
    // The picker offers the trip, as Merge into… would.
    click(&mut harness, Role::Button, TRIP)?;
    assert!(says(&harness, "How is it related?"));
    click(&mut harness, Role::RadioButton, "Part of")?;
    harness.get_by(|n| n.is_focused()).type_text("Day 1 of 5");
    harness.run();
    click(&mut harness, Role::Button, "Relate")?;

    let held = Relations::new(&store).held_by(&day)?;
    assert_eq!(held.len(), 1);
    assert_eq!(held[0].target, trip);
    assert_eq!(held[0].kind, kinds::PART_OF);
    assert_eq!(held[0].note, "Day 1 of 5");
    // The day shows it its way, the note under it.
    assert!(says(&harness, "Related"));
    assert!(has(&harness, Role::Link, "Part of: Paris trip"));
    assert!(says(&harness, "Day 1 of 5"));
    // A click opens the trip, which shows the day below it as its part
    // (obf-1238), not under Related.
    click(&mut harness, Role::Link, "Part of: Paris trip")?;
    assert_eq!(harness.state().selected_note(), Some(trip.as_str()));
    assert!(has(&harness, Role::Link, DAY));
    assert!(!has(&harness, Role::Link, "Has part: Day one in Paris"));
    assert!(!says(&harness, "Related"));
    Ok(())
}

#[test]
fn a_kind_held_to_that_note_already_is_greyed() -> TestResult {
    let (store, trip, day) = trip_and_day()?;
    Relations::new(&store).relate(&day, &trip, kinds::RELATED, "")?;
    let mut harness = window(&store, &day);
    click(&mut harness, Role::Button, "Relate to…")?;
    click(&mut harness, Role::Button, TRIP)?;
    let radio = |label: &str| {
        harness
            .query_all_by_role_and_label(Role::RadioButton, label)
            .last()
            .map(|n| {
                (
                    n.accesskit_node().is_disabled(),
                    n.accesskit_node().toggled(),
                )
            })
    };
    let (greyed, _) = radio("Related to").ok_or("Related to")?;
    assert!(greyed);
    // The first kind it does not hold is picked.
    let (greyed, picked) = radio("Part of").ok_or("Part of")?;
    assert!(!greyed);
    assert_eq!(picked, Some(egui::accesskit::Toggled::True));
    Ok(())
}

#[test]
fn remove_takes_it_away_and_ctrl_z_makes_it_again() -> TestResult {
    let (store, trip, day) = trip_and_day()?;
    Relations::new(&store).relate(&day, &trip, kinds::FOLLOWS, "After the flight")?;
    let mut harness = window(&store, &trip);
    // Shown on the trip too, which may remove it: this Device may change
    // the day, which holds it.
    assert!(has(&harness, Role::Link, "Followed by: Day one in Paris"));
    click(&mut harness, Role::Button, "Remove Relation")?;
    assert!(Relations::new(&store).held_by(&day)?.is_empty());
    assert!(!has(&harness, Role::Link, "Followed by: Day one in Paris"));
    assert!(!says(&harness, "Related"));

    harness.key_press_modifiers(Modifiers::COMMAND, Key::Z);
    harness.run();
    let held = Relations::new(&store).held_by(&day)?;
    assert_eq!(held.len(), 1);
    assert_eq!(held[0].target, trip);
    assert_eq!(held[0].kind, kinds::FOLLOWS);
    assert_eq!(held[0].note, "After the flight");
    assert!(has(&harness, Role::Link, "Followed by: Day one in Paris"));
    Ok(())
}

#[test]
fn a_kind_another_app_wrote_shows_by_its_name() -> TestResult {
    let (store, trip, day) = trip_and_day()?;
    let value = Relation::value("someapp.inspired_by", &trip, "");
    store.append(
        &day,
        &keys::of("0123456789abcdef0123456789abcdef"),
        Some(&value),
        None,
    )?;
    let harness = window(&store, &day);
    assert!(has(&harness, Role::Link, "someapp.inspired_by: Paris trip"));
    Ok(())
}

#[test]
fn change_relation_changes_its_kind_and_its_note_worded_from_the_note_open() -> TestResult {
    // obf-1352: from the trip, which the day's Relation points at.
    let (store, trip, day) = trip_and_day()?;
    let id = Relations::new(&store).relate(&day, &trip, kinds::FOLLOWS, "After the flight")?;
    let mut harness = window(&store, &trip);
    click(&mut harness, Role::Button, "Change Relation")?;
    assert!(says(&harness, "Change Relation"));
    // Its own kind chosen, the kinds worded from the trip.
    let picked = harness
        .query_all_by_role_and_label(Role::RadioButton, "Followed by")
        .last()
        .and_then(|n| n.accesskit_node().toggled());
    assert_eq!(picked, Some(egui::accesskit::Toggled::True));
    click(&mut harness, Role::RadioButton, "Written about in")?;
    // Its note in the field, replaced.
    harness.key_press_modifiers(Modifiers::COMMAND, Key::A);
    harness.get_by(|n| n.is_focused()).type_text("By train");
    harness.run();
    click(&mut harness, Role::Button, "Save")?;

    let held = Relations::new(&store).held_by(&day)?;
    assert_eq!(held.len(), 1);
    assert_eq!(held[0].id, id);
    assert_eq!(held[0].target, trip);
    assert_eq!(held[0].kind, kinds::ABOUT);
    assert_eq!(held[0].note, "By train");
    assert!(has(
        &harness,
        Role::Link,
        "Written about in: Day one in Paris"
    ));
    Ok(())
}

#[test]
fn the_pencil_opens_the_other_note_on_top_and_closing_it_comes_back() -> TestResult {
    // obf-1352.
    let (store, trip, day) = trip_and_day()?;
    Relations::new(&store).relate(&day, &trip, kinds::RELATED, "")?;
    let mut harness = window(&store, &day);
    click(&mut harness, Role::Button, "Open the other Note")?;
    assert_eq!(harness.state().selected_note(), Some(trip.as_str()));
    harness.state_mut().close_note();
    harness.run();
    assert_eq!(harness.state().selected_note(), Some(day.as_str()));
    // Closed again, nothing comes back.
    harness.state_mut().close_note();
    harness.run();
    assert_eq!(harness.state().selected_note(), None);
    Ok(())
}

#[test]
fn a_notes_own_window_changes_a_relation_too() -> TestResult {
    // obf-1352: in a Note's own window as in the Note dialog.
    let (store, trip, day) = trip_and_day()?;
    Relations::new(&store).relate(&day, &trip, kinds::RELATED, "")?;
    let app = App::for_note_window(store.clone(), "en", &day, true);
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(900.0, 1200.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show_note_window(ui);
            },
            app,
        );
    harness.run();
    assert!(has(&harness, Role::Button, "Open the other Note"));
    click(&mut harness, Role::Button, "Change Relation")?;
    click(&mut harness, Role::RadioButton, "Follows")?;
    click(&mut harness, Role::Button, "Save")?;
    let held = Relations::new(&store).held_by(&day)?;
    assert_eq!(held.len(), 1);
    assert_eq!(held[0].kind, kinds::FOLLOWS);
    assert!(has(&harness, Role::Link, "Follows: Paris trip"));
    Ok(())
}

#[test]
fn a_tallys_row_adds_an_entry_to_it() -> TestResult {
    // obf-1352.
    use oldbrainfix_core::Tallies;
    use oldbrainfix_core::person_notes::PersonNotes;
    let store = Arc::new(store_of(9, "Desk")?);
    let anna = PersonNotes::new(&store).add("Anna", None)?;
    Tallies::new(&store).make_met_with_person(&anna, "Met with", "Met", None)?;
    let mut harness = window(&store, &anna);
    click(&mut harness, Role::Button, "Add entry")?;
    assert!(has(&harness, Role::Button, "Save"));
    // Still on the Person.
    assert_eq!(harness.state().selected_note(), Some(anna.as_str()));
    Ok(())
}

/// Ann's Home with her trip and day, the day part of the trip, shared
/// with Ben as a Member: Ben's store, the trip's id and the day's.
fn shared() -> Result<(Arc<Store>, String, String), Box<dyn std::error::Error>> {
    let (ann, trip, day) = trip_and_day()?;
    Relations::new(&ann).relate(&day, &trip, kinds::PART_OF, "")?;
    let home = Places::new(&ann)
        .areas()?
        .into_iter()
        .find(|a| a.name == "Home")
        .ok_or("Home")?
        .id;
    let ben = store_of(5, "Ben")?;
    let area = ann.share(&home)?;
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
    ben.remember_device(&PairedDevice {
        id: ann.device_id()?,
        name: String::new(),
        fingerprint: String::new(),
        host: None,
        port: None,
        last_sync: ben.now(),
        shared: true,
    })?;
    Ok((Arc::new(ben), trip, day))
}

#[test]
fn a_note_this_device_may_not_change_shows_no_remove_and_no_relate_to() -> TestResult {
    let (ben, trip, day) = shared()?;
    let mut harness = window(&ben, &day);
    assert!(has(&harness, Role::Link, "Part of: Paris trip"));
    assert!(!has(&harness, Role::Button, "Remove Relation"));
    // Nor Change Relation, but the pencil to the trip (obf-1352).
    assert!(!has(&harness, Role::Button, "Change Relation"));
    assert!(has(&harness, Role::Button, "Open the other Note"));
    assert!(!rail::shows_anywhere(&mut harness, "Relate to…"));
    // Nor on the trip, which shows the day as its part (obf-1238): Ann's
    // day holds it.
    harness.state_mut().select_note(&trip);
    harness.run();
    assert!(has(&harness, Role::Link, DAY));
    assert!(!has(&harness, Role::Button, "Remove Relation"));
    assert!(!has(&harness, Role::Button, "Take out of this document"));
    Ok(())
}

#[test]
fn the_ai_review_words_a_relation_it_drafts() -> TestResult {
    let (store, trip, day) = trip_and_day()?;
    let t = L10n::new("en");
    let task = store.open_ai_task()?;
    store.drafting(&task, || {
        Relations::new(&store).relate(&day, &trip, kinds::ABOUT, "Notes from the museum")
    })?;
    let review = read_review(&store, &t, &task)?;
    let change = review
        .groups
        .iter()
        .flat_map(|(_, items)| items)
        .flat_map(|item| &item.changes)
        .find(|c| c.label == "Relation")
        .ok_or("the Relation's change")?;
    assert_eq!(change.before.as_deref(), Some(t.conflict_empty()));
    assert_eq!(
        change.after.as_deref(),
        Some("About: Paris trip\nNotes from the museum")
    );
    Ok(())
}

#[test]
fn a_person_shows_the_last_tick_and_counts_of_the_tally_that_met_it() -> TestResult {
    use oldbrainfix_core::Tallies;
    use oldbrainfix_core::person_notes::PersonNotes;
    let store = Arc::new(store_of(9, "Desk")?);
    let anna = PersonNotes::new(&store).add("Anna", None)?;
    let tallies = Tallies::new(&store);
    let met = tallies.make_met_with_person(&anna, "Met with", "Met", None)?;
    let field = tallies.by_note(&met)?.ok_or("a Tally")?.fields[0]
        .id
        .clone();
    let ticked = std::collections::BTreeMap::from([(field, 1.0)]);
    let at = DateTime::parse_from_rfc3339("2026-12-03T12:00:00Z")?.with_timezone(&Utc);
    tallies.add(&met, &ticked, "", Some(at))?;
    // Weeks from Sunday whatever this computer's region (obf-1376): the
    // 3rd lies in the week before.
    oldbrainfix_core::PersonSettings::new(&store)
        .set_first_day(oldbrainfix_core::FirstDay::Sunday)?;
    let harness = window(&store, &anna);
    assert!(says(&harness, "Related"));
    assert!(says(&harness, "Last: 3 days ago"));
    assert!(says(&harness, "This week 0 · this month 1 · this year 1"));
    // Ticked today, it was last met today.
    tallies.add(&met, &ticked, "", None)?;
    let harness = window(&store, &anna);
    assert!(says(&harness, "Last: today"));
    assert!(says(&harness, "This week 1 · this month 2 · this year 2"));
    // The Tally names the Person, without counts of its own there.
    let harness = window(&store, &met);
    assert!(says(&harness, "Met: Anna"));
    Ok(())
}

#[test]
fn a_persons_detailed_card_shows_the_tally_it_met_with_its_entries() -> TestResult {
    // obf-1353: the Tally's own detailed view under the Person's card.
    use oldbrainfix_core::Tallies;
    use oldbrainfix_core::person_notes::PersonNotes;
    let store = Arc::new(store_of(9, "Desk")?);
    let friends = Places::new(&store).add_area("Friends")?.id;
    let anna = PersonNotes::new(&store).add("Anna", Some(&friends))?;
    let tallies = Tallies::new(&store);
    let met = tallies.make_met_with_person(&anna, "Met with", "Met", None)?;
    let field = tallies.by_note(&met)?.ok_or("a Tally")?.fields[0]
        .id
        .clone();
    let ticked = std::collections::BTreeMap::from([(field, 1.0)]);
    tallies.add(&met, &ticked, "", None)?;
    let mut app = App::new(store.clone(), "en");
    app.select(Selection::Place(friends));
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 1200.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    harness.run();
    // Only Anna is listed: the Tally shows under her card.
    assert!(says(&harness, "Met with Anna"));
    // Its Check field's last tick, above its grid of the last three
    // weeks with today ticked, as on its own card (obf-1375).
    assert!(says(&harness, "Last: today"));
    assert_eq!(
        harness
            .query_all_by_label_contains("Today, ")
            .filter(|n| n
                .accesskit_node()
                .label()
                .is_some_and(|l| l.ends_with(": ticked")))
            .count(),
        1
    );
    // Its "Add entry" opens the Tally's entry form, no Note opened.
    click(&mut harness, Role::Button, "Add entry")?;
    assert!(has(&harness, Role::Button, "Save"));
    assert_eq!(harness.state().selected_note(), None);
    Ok(())
}
