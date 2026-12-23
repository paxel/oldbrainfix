//! Pausing a Routine (obf-1378, ADR 0091), driven headless by
//! egui_kittest: "Pause…" in the editor of a saved repeating Routine, not
//! of a Reminder, opens Pause this Routine; OK with a day picked from
//! tomorrow on pauses it until then, "Back on 30 Oct", OK without one
//! until Unpause, "Paused"; Unpause ends it at once. All Routines and
//! Reminders and the Note's card show the line too.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing,
    clippy::arithmetic_side_effects,
    clippy::string_slice
)]

use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, NaiveDateTime, Utc};
use egui::accesskit::{Role, Toggled};
use egui_kittest::Harness;
use egui_kittest::kittest::{NodeT, Queryable};
use oldbrainfix_core::{ClockTime, Day, Notes, OwnProfile, Routines, Schedule, SigningKey, Store};
use oldbrainfix_gui::app::open_note_groups;
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// The wall clock shows UTC.
fn utc(at: DateTime<Utc>) -> NaiveDateTime {
    at.naive_utc()
}

/// A store with this Device's Profile, whose clock runs a second on with
/// each read from Monday 26 October 2026, 09:00.
fn device() -> Result<Store, Box<dyn std::error::Error>> {
    let start = DateTime::parse_from_rfc3339("2026-10-26T09:00:00Z")?.with_timezone(&Utc);
    let ticks = Arc::new(AtomicI64::new(0));
    let clock = Box::new(move || start + Duration::seconds(ticks.fetch_add(1, Ordering::SeqCst)));
    let store = Store::in_memory(clock, move || Ok(SigningKey::from_seed([1; 32])))?;
    open_note_groups(&store)?;
    OwnProfile::new(&store).apply_defaults("Ann", None)?;
    Ok(store)
}

fn window(store: &Arc<Store>) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), "en");
    app.set_wall_clock(Arc::new(utc));
    app.select(Selection::All);
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        // Past the second the window rests after typing (obf-1179).
        .with_max_steps(8)
        .with_size(egui::vec2(1280.0, 2000.0))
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

fn click<S>(harness: &mut Harness<'_, S>, label: &str) -> TestResult {
    harness
        .get_all_by_role_and_label(Role::Button, label)
        .last()
        .ok_or(format!("no {label}"))?
        // A pointer click lands beside a Modal just opened (obf-1095).
        .click_accesskit();
    harness.run();
    Ok(())
}

fn shows<S>(harness: &Harness<'_, S>, label: &str) -> bool {
    harness.query_all_by_label_contains(label).next().is_some()
}

/// The switch "Come back by itself on a day?".
const SWITCH: &str = "Come back by itself on a day?";

/// Whether the switch is on.
fn switched_on<S>(harness: &Harness<'_, S>) -> bool {
    harness
        .get_by_role_and_label(Role::CheckBox, SWITCH)
        .accesskit_node()
        .toggled()
        == Some(Toggled::True)
}

fn has_button<S>(harness: &Harness<'_, S>, label: &str) -> bool {
    harness
        .query_all_by_role_and_label(Role::Button, label)
        .next()
        .is_some()
}

/// A Routine or Reminder of a new Note `text` on `schedule`: its id.
fn routine(
    store: &Store,
    text: &str,
    schedule: &Schedule,
) -> Result<String, Box<dyn std::error::Error>> {
    let note = Notes::new(store).capture(text, None, None)?;
    Ok(Routines::new(store).spawn(&note.id, schedule)?.id)
}

/// Every day from 26 October 2026 at 10:00, or only that day when not
/// `daily`.
fn ten_am(daily: bool) -> Result<Schedule, Box<dyn std::error::Error>> {
    let rule = if daily {
        Some(oldbrainfix_core::Recurrence::parse("FREQ=DAILY")?)
    } else {
        None
    };
    let ten = ClockTime::new(10, 0).ok_or("10:00")?;
    Ok(Schedule::new(Day::new(2026, 10, 26), &[ten], rule).ok_or("a schedule")?)
}

/// The pause the Routine `id` is in now, its back-on day; `None` while
/// it runs.
fn paused(store: &Store, id: &str) -> Result<Option<Option<Day>>, Box<dyn std::error::Error>> {
    let pause = Routines::new(store).pause_of(id, &utc)?;
    Ok(pause.map(|p| p.back_on))
}

#[test]
fn ok_with_a_day_picked_pauses_it_until_then() -> TestResult {
    let store = Arc::new(device()?);
    let id = routine(&store, "Water the plants", &ten_am(true)?)?;
    let mut harness = window(&store);
    harness.state_mut().open_routine(&id);
    harness.run();
    click(&mut harness, "Pause…")?;
    assert!(shows(&harness, "Pause this Routine"));
    // No day picked at first, the switch off.
    assert!(!switched_on(&harness));
    // Today takes no click; tomorrow on do.
    let today = harness.get_by_role_and_label(Role::Button, "Monday, 26 Oct");
    assert!(today.accesskit_node().is_disabled());
    let tomorrow = harness.get_by_role_and_label(Role::Button, "Tuesday, 27 Oct");
    assert!(!tomorrow.accesskit_node().is_disabled());
    click(&mut harness, "Friday, 30 Oct")?;
    // A day picked turns the switch on.
    assert!(switched_on(&harness));
    click(&mut harness, "OK")?;
    assert!(!shows(&harness, "Pause this Routine"));
    assert_eq!(paused(&store, &id)?, Some(Some(Day::new(2026, 10, 30))));
    // The editor stays, with the line, Unpause and Pause… again.
    assert!(harness.state().routine_editor().is_some());
    assert!(shows(&harness, "Back on 30 Oct"));
    assert!(has_button(&harness, "Unpause"));
    assert!(has_button(&harness, "Pause…"));
    Ok(())
}

#[test]
fn ok_without_a_day_pauses_it_until_unpause() -> TestResult {
    let store = Arc::new(device()?);
    let id = routine(&store, "Water the plants", &ten_am(true)?)?;
    let mut harness = window(&store);
    harness.state_mut().open_routine(&id);
    harness.run();
    assert!(!shows(&harness, "Paused"));
    click(&mut harness, "Pause…")?;
    click(&mut harness, "OK")?;
    assert_eq!(paused(&store, &id)?, Some(None));
    assert!(shows(&harness, "Paused"));
    assert!(!shows(&harness, "Back on"));
    Ok(())
}

#[test]
fn a_day_picked_twice_is_taken_back_and_ok_pauses_until_unpause() -> TestResult {
    let store = Arc::new(device()?);
    let id = routine(&store, "Water the plants", &ten_am(true)?)?;
    let mut harness = window(&store);
    harness.state_mut().open_routine(&id);
    harness.run();
    click(&mut harness, "Pause…")?;
    click(&mut harness, "Friday, 30 Oct")?;
    click(&mut harness, "Friday, 30 Oct")?;
    assert!(!switched_on(&harness));
    click(&mut harness, "OK")?;
    assert_eq!(paused(&store, &id)?, Some(None));
    Ok(())
}

#[test]
fn the_switch_turned_off_picks_no_day() -> TestResult {
    let store = Arc::new(device()?);
    let id = routine(&store, "Water the plants", &ten_am(true)?)?;
    let mut harness = window(&store);
    harness.state_mut().open_routine(&id);
    harness.run();
    click(&mut harness, "Pause…")?;
    click(&mut harness, "Friday, 30 Oct")?;
    harness
        .get_by_role_and_label(Role::CheckBox, SWITCH)
        .click_accesskit();
    harness.run();
    assert!(!switched_on(&harness));
    click(&mut harness, "OK")?;
    assert_eq!(paused(&store, &id)?, Some(None));
    Ok(())
}

#[test]
fn the_switch_turned_on_picks_tomorrow() -> TestResult {
    let store = Arc::new(device()?);
    let id = routine(&store, "Water the plants", &ten_am(true)?)?;
    let mut harness = window(&store);
    harness.state_mut().open_routine(&id);
    harness.run();
    click(&mut harness, "Pause…")?;
    harness
        .get_by_role_and_label(Role::CheckBox, SWITCH)
        .click_accesskit();
    harness.run();
    assert!(switched_on(&harness));
    click(&mut harness, "OK")?;
    assert_eq!(paused(&store, &id)?, Some(Some(Day::new(2026, 10, 27))));
    assert!(shows(&harness, "Back on 27 Oct"));
    Ok(())
}

#[test]
fn pause_while_paused_until_a_day_opens_on_that_day_and_changes_it() -> TestResult {
    let store = Arc::new(device()?);
    let id = routine(&store, "Water the plants", &ten_am(true)?)?;
    Routines::new(&store).pause(&id, Some(Day::new(2026, 11, 2)), &utc)?;
    let mut harness = window(&store);
    harness.state_mut().open_routine(&id);
    harness.run();
    click(&mut harness, "Pause…")?;
    assert!(switched_on(&harness));
    assert!(shows(&harness, "November 2026"));
    click(&mut harness, "Thursday, 5 Nov")?;
    click(&mut harness, "OK")?;
    assert_eq!(paused(&store, &id)?, Some(Some(Day::new(2026, 11, 5))));
    assert!(shows(&harness, "Back on 5 Nov"));
    Ok(())
}

#[test]
fn unpause_ends_the_pause_at_once() -> TestResult {
    let store = Arc::new(device()?);
    let id = routine(&store, "Water the plants", &ten_am(true)?)?;
    Routines::new(&store).pause(&id, Some(Day::new(2026, 11, 2)), &utc)?;
    let mut harness = window(&store);
    harness.state_mut().open_routine(&id);
    harness.run();
    assert!(shows(&harness, "Back on 2 Nov"));
    click(&mut harness, "Unpause")?;
    assert_eq!(paused(&store, &id)?, None);
    assert!(!shows(&harness, "Back on"));
    assert!(!has_button(&harness, "Unpause"));
    assert!(has_button(&harness, "Pause…"));
    Ok(())
}

#[test]
fn cancel_leaves_it_running() -> TestResult {
    let store = Arc::new(device()?);
    let id = routine(&store, "Water the plants", &ten_am(true)?)?;
    let mut harness = window(&store);
    harness.state_mut().open_routine(&id);
    harness.run();
    click(&mut harness, "Pause…")?;
    click(&mut harness, "Friday, 30 Oct")?;
    click(&mut harness, "Cancel")?;
    assert!(!shows(&harness, "Pause this Routine"));
    assert_eq!(paused(&store, &id)?, None);
    assert!(harness.state().routine_editor().is_some());
    Ok(())
}

#[test]
fn a_reminder_offers_no_pause() -> TestResult {
    let store = Arc::new(device()?);
    let id = routine(&store, "Dentist", &ten_am(false)?)?;
    let mut harness = window(&store);
    harness.state_mut().open_routine(&id);
    harness.run();
    assert!(harness.state().routine_editor().is_some());
    assert!(!has_button(&harness, "Pause…"));
    Ok(())
}

#[test]
fn the_preview_leaves_out_the_pause_and_follows_pause_and_unpause() -> TestResult {
    // obf-1378: the next Occurrences under the schedule.
    let store = Arc::new(device()?);
    let id = routine(&store, "Water the plants", &ten_am(true)?)?;
    let mut harness = window(&store);
    harness.state_mut().open_routine(&id);
    harness.run();
    let today = "Mon, 10/26/2026  10:00";
    let back = "Fri, 10/30/2026  10:00";
    assert!(shows(&harness, today));
    assert!(!shows(&harness, back));
    click(&mut harness, "Pause…")?;
    click(&mut harness, "Friday, 30 Oct")?;
    click(&mut harness, "OK")?;
    assert!(!shows(&harness, today));
    assert!(shows(&harness, back));
    click(&mut harness, "Unpause")?;
    assert!(shows(&harness, today));
    // Until Unpause: none, and it still comes up.
    click(&mut harness, "Pause…")?;
    click(&mut harness, "OK")?;
    assert_eq!(paused(&store, &id)?, Some(None));
    assert!(!shows(&harness, "  10:00"));
    assert!(!shows(&harness, "This never comes up."));
    Ok(())
}

#[test]
fn all_routines_and_the_notes_card_show_the_line() -> TestResult {
    let store = Arc::new(device()?);
    let water = routine(&store, "Water the plants", &ten_am(true)?)?;
    let walk = routine(&store, "Walk", &ten_am(true)?)?;
    let routines = Routines::new(&store);
    routines.pause(&water, Some(Day::new(2026, 11, 2)), &utc)?;
    routines.pause(&walk, None, &utc)?;
    let mut harness = window(&store);
    harness.state_mut().select(Selection::AllRoutines);
    harness.run();
    assert!(shows(&harness, "Back on 2 Nov"));
    assert!(shows(&harness, "Paused"));
    // On the Notes' cards in All Notes, where no box is to tick.
    harness.state_mut().select(Selection::All);
    harness.run();
    assert!(shows(&harness, "Back on 2 Nov"));
    assert!(shows(&harness, "Paused"));
    Ok(())
}
