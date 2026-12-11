//! The Routine editor's Heads-ups (obf-1046), driven headless by
//! egui_kittest: under the schedule each one set, the earliest warning
//! first, with its ✕, and "Add heads-up" offering 5, 10, 15 and 30 min,
//! 1 h, 2 h, 1 day, 2 days and 1 week before, an all-day schedule whole
//! days only, which it also keeps alone. Save writes them, of a new
//! Reminder too; a Member who may not change the Routine gets the editor
//! with the rest not editable, and Save writes only the Heads-ups.
//! "Custom…" at the end of the list asks for a number and a unit
//! (obf-1087), days and weeks only on an all-day schedule. Under them the
//! Ring (obf-1256): the sound as a choice of this Device's and the six
//! shipped ones, in Simple and Advanced, Listen playing the one chosen,
//! a Ring a newer version saved said so and kept, a Member's shown as it
//! is; its Re-nag and Escalation in Advanced only (obf-1257). A sound of
//! one's own (obf-1258): the Routine's shown, kept on Save and played by
//! Listen; a file picked or a recording made chosen and saved, one too
//! long or without sound refused with the reason; the Shared Area's line;
//! a Member without "Pick a file…" and "Record".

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

use chrono::{DateTime, Duration, NaiveDateTime, Utc};
use egui::accesskit::{Role, Toggled};
use egui_kittest::Harness;
use egui_kittest::kittest::{NodeT, Queryable};
use oldbrainfix_core::lan::{Joining, answer_sync_inviting, apply_answer_as, sync_request_as};
use oldbrainfix_core::{
    AreaRole, ClockTime, Day, Invite, Notes, OwnProfile, PairedDevice, Places, Routines, Schedule,
    SigningKey, Store,
};
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// The wall clock shows UTC.
fn utc(at: DateTime<Utc>) -> NaiveDateTime {
    at.naive_utc()
}

/// The alarm clock of a Note.
const CLOCK: &str = "Routine, Reminder, Frog or Session";

/// Every choice "Add heads-up" offers on a schedule with times.
const TIMED: [&str; 9] = [
    "5 min before",
    "10 min before",
    "15 min before",
    "30 min before",
    "1 h before",
    "2 h before",
    "1 day before",
    "2 days before",
    "1 week before",
];

/// A store with this Device's Profile, `seed` its key, whose clock runs
/// a second on with each read from 26 October 2026, 09:00.
fn device(seed: u8, name: &str) -> Result<Store, Box<dyn std::error::Error>> {
    let start = DateTime::parse_from_rfc3339("2026-10-26T09:00:00Z")?.with_timezone(&Utc);
    let ticks = Arc::new(AtomicI64::new(0));
    let clock = Box::new(move || start + Duration::seconds(ticks.fetch_add(1, Ordering::SeqCst)));
    let store = Store::in_memory(clock, move || Ok(SigningKey::from_seed([seed; 32])))?;
    open_note_groups(&store)?;
    OwnProfile::new(&store).apply_defaults(name, None)?;
    Ok(store)
}

fn window(store: &Arc<Store>) -> Harness<'static, App> {
    window_in(store, "en")
}

fn window_in(store: &Arc<Store>, locale: &str) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), locale);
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
        .click();
    harness.run();
    Ok(())
}

/// The buttons whose label is among `labels`, in the order shown.
fn offered<S>(harness: &Harness<'_, S>, labels: &[&str]) -> Vec<String> {
    harness
        .query_all_by_role(Role::Button)
        .filter_map(|n| n.accesskit_node().label())
        .filter(|l| labels.contains(&l.as_str()))
        .collect()
}

/// The Heads-ups the editor lists, top to bottom.
fn listed<S>(harness: &Harness<'_, S>) -> Vec<String> {
    let mut rows: Vec<(f32, String)> = harness
        .query_all_by_role(Role::Label)
        .filter_map(|n| {
            // egui gives a Label its text as the value, not the label.
            let label = n.accesskit_node().value()?;
            label.ends_with(" before").then(|| (n.rect().top(), label))
        })
        .collect();
    rows.sort_by(|a, b| a.0.total_cmp(&b.0));
    rows.into_iter().map(|(_, l)| l).collect()
}

/// Adds the Heads-up `label` through "Add heads-up".
fn add(harness: &mut Harness<'_, App>, label: &str) -> TestResult {
    click(harness, "Add heads-up")?;
    click(harness, label)
}

/// Every button label of the open "Add heads-up" menu, in order.
fn menu<S>(harness: &Harness<'_, S>) -> Vec<String> {
    let mut labels: Vec<&str> = TIMED.to_vec();
    labels.extend(["3 days before", "Custom…"]);
    offered(harness, &labels)
}

/// Opens "Custom…" and types `count` into its number.
fn custom(harness: &mut Harness<'_, App>, count: &str) -> TestResult {
    add(harness, "Custom…")?;
    assert!(harness.query_by_label("Custom heads-up").is_some());
    if !count.is_empty() {
        harness.get_by(|n| n.is_focused()).type_text(count);
        harness.run();
    }
    Ok(())
}

/// Whether the custom Heads-up's Add can be clicked.
fn add_on<S>(harness: &Harness<'_, S>) -> bool {
    !harness
        .get_by_role_and_label(Role::Button, "Add")
        .accesskit_node()
        .is_disabled()
}

/// The custom Heads-up's units, as its chips say them for more than one.
const UNITS: [&str; 4] = ["minutes", "hours", "days", "weeks"];

/// The unit chips, by their words, only those `picked` if so asked.
fn units<S>(harness: &Harness<'_, S>, picked: bool) -> Vec<String> {
    harness
        .query_all_by_role(Role::RadioButton)
        .filter(|n| !picked || n.accesskit_node().toggled() == Some(Toggled::True))
        .filter_map(|n| n.accesskit_node().label())
        .filter(|l| UNITS.contains(&l.as_str()))
        .collect()
}

/// Picks the unit chip `label`.
fn unit(harness: &mut Harness<'_, App>, label: &str) {
    harness
        .get_by_role_and_label(Role::RadioButton, label)
        .click();
    harness.run();
}

/// A Routine of a new Note `text` on `schedule`: its id.
fn routine(
    store: &Store,
    text: &str,
    schedule: &Schedule,
) -> Result<String, Box<dyn std::error::Error>> {
    let note = Notes::new(store).capture(text, None, None)?;
    Ok(Routines::new(store).spawn(&note.id, schedule)?.id)
}

/// Every day from 26 October 2026, at `times`.
fn daily(times: &[ClockTime]) -> Result<Schedule, Box<dyn std::error::Error>> {
    let rule = oldbrainfix_core::Recurrence::parse("FREQ=DAILY")?;
    Ok(Schedule::new(Day::new(2026, 10, 26), times, Some(rule)).ok_or("a schedule")?)
}

fn ten() -> Result<ClockTime, Box<dyn std::error::Error>> {
    Ok(ClockTime::new(10, 0).ok_or("10:00")?)
}

#[test]
fn a_timed_routine_offers_every_heads_up_and_saves_those_set() -> TestResult {
    let store = Arc::new(device(1, "Ann")?);
    let id = routine(&store, "Dentist", &daily(&[ten()?])?)?;
    let mut harness = window(&store);
    harness.state_mut().open_routine(&id);
    harness.run();
    assert!(harness.query_by_label("Heads-ups").is_some());
    click(&mut harness, "Add heads-up")?;
    assert_eq!(offered(&harness, &TIMED), TIMED);
    click(&mut harness, "30 min before")?;
    add(&mut harness, "1 day before")?;
    // The earliest warning first; nothing saved before Save.
    assert_eq!(listed(&harness), ["1 day before", "30 min before"]);
    assert!(Routines::new(&store).heads_ups(&id)?.is_empty());
    // One set is not offered again.
    click(&mut harness, "Add heads-up")?;
    let left = offered(&harness, &TIMED);
    assert!(
        !left
            .iter()
            .any(|l| l == "30 min before" || l == "1 day before")
    );
    assert_eq!(left.len(), 7);
    // Closed again by its button: Esc would leave the editor.
    click(&mut harness, "Add heads-up")?;
    // The ✕ of the first row, 1 day before.
    harness
        .get_all_by_role_and_label(Role::Button, "Remove heads-up")
        .next()
        .ok_or("a ✕")?
        .click();
    harness.run();
    assert_eq!(listed(&harness), ["30 min before"]);
    assert!(
        harness
            .state()
            .routine_editor()
            .is_some_and(|e| e.changed())
    );
    click(&mut harness, "Save")?;
    assert!(harness.state().routine_editor().is_none());
    assert_eq!(Routines::new(&store).heads_ups(&id)?, [30]);
    // Opened again, it lists what was saved.
    harness.state_mut().open_routine(&id);
    harness.run();
    assert_eq!(listed(&harness), ["30 min before"]);
    Ok(())
}

#[test]
fn an_all_day_routine_offers_and_keeps_whole_days_only() -> TestResult {
    let store = Arc::new(device(1, "Ann")?);
    let id = routine(&store, "Bins out", &daily(&[])?)?;
    // Set elsewhere: 30 min does not count on an all-day schedule.
    Routines::new(&store).set_heads_ups(&id, &[30, 1440])?;
    let mut harness = window(&store);
    harness.state_mut().open_routine(&id);
    harness.run();
    assert_eq!(listed(&harness), ["1 day before"]);
    click(&mut harness, "Add heads-up")?;
    let days = [
        "1 day before",
        "2 days before",
        "3 days before",
        "1 week before",
    ];
    assert_eq!(offered(&harness, &TIMED).len(), 2);
    assert_eq!(
        offered(&harness, &days),
        ["2 days before", "3 days before", "1 week before"]
    );
    assert!(offered(&harness, &["5 min before", "1 h before"]).is_empty());
    click(&mut harness, "3 days before")?;
    assert_eq!(listed(&harness), ["3 days before", "1 day before"]);
    click(&mut harness, "Save")?;
    assert_eq!(Routines::new(&store).heads_ups(&id)?, [1440, 4320]);
    Ok(())
}

#[test]
fn a_new_reminder_saves_its_heads_ups_once_made() -> TestResult {
    let store = Arc::new(device(1, "Ann")?);
    let note = Notes::new(&store).capture("Call the dentist", None, None)?;
    let mut harness = window(&store);
    harness.state_mut().select_note(&note.id);
    harness.run();
    rail::reveal(&mut harness, CLOCK);
    harness.get_by_label(CLOCK).click();
    harness.run();
    click(&mut harness, "Remind me…")?;
    add(&mut harness, "15 min before")?;
    assert_eq!(listed(&harness), ["15 min before"]);
    click(&mut harness, "Save")?;
    let made = Routines::new(&store).of_note(&note.id)?;
    assert_eq!(made.len(), 1);
    assert_eq!(Routines::new(&store).heads_ups(&made[0].id)?, [15]);
    Ok(())
}

/// Ann's Household with her Routine "Water the plants" every day at
/// 10:00, shared with Ben as a Member: Ben's store and the Routine's id.
fn shared() -> Result<(Store, String), Box<dyn std::error::Error>> {
    let (_, ben, id) = shared_with(None)?;
    Ok((ben, id))
}

/// As [`shared`], the Routine ringing with the sound of one's own `own`
/// when given (obf-1258): Ann's store, Ben's and the Routine's id.
fn shared_with(own: Option<&[u8]>) -> Result<(Store, Store, String), Box<dyn std::error::Error>> {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let house = Places::new(&ann).add_area("Household")?;
    let note = Notes::new(&ann).capture("Water the plants", Some(&house.id), None)?;
    let id = Routines::new(&ann).spawn(&note.id, &daily(&[ten()?])?)?.id;
    Routines::new(&ann).set_renag(&id, Some(Duration::minutes(15)))?;
    Routines::new(&ann).set_sound(&id, Some("bell"))?;
    if let Some(own) = own {
        Routines::new(&ann).set_own_sound(&id, own, Some("Pills.m4a"), 500)?;
    }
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
    ben.remember_device(&PairedDevice {
        id: ann.device_id()?,
        name: String::new(),
        fingerprint: String::new(),
        host: None,
        port: None,
        last_sync: ben.now(),
        shared: true,
    })?;
    Ok((ann, ben, id))
}

#[test]
fn a_member_sets_only_their_own_heads_ups() -> TestResult {
    let (ben, id) = shared()?;
    assert!(!ben.may_change_routine(&id)?);
    let before = Routines::new(&ben).by_id(&id)?.ok_or("the Routine")?;
    let ben = Arc::new(ben);
    let mut harness = window(&ben);
    harness.state_mut().open_routine(&id);
    harness.run();
    // The editor, not the Note: the rest shown, not editable.
    let editor = harness.state().routine_editor().ok_or("the editor")?;
    assert!(editor.locked());
    assert!(harness.query_by_label("Delete").is_none());
    let add_time = harness.get_by_role_and_label(Role::Button, "Add a time");
    assert!(add_time.accesskit_node().is_disabled());
    add(&mut harness, "2 h before")?;
    assert_eq!(listed(&harness), ["2 h before"]);
    click(&mut harness, "Save")?;
    assert!(harness.state().routine_editor().is_none());
    let routines = Routines::new(&ben);
    assert_eq!(routines.heads_ups(&id)?, [120]);
    // Schedule, Re-nag and Escalation as they were.
    let after = routines.by_id(&id)?.ok_or("the Routine")?;
    assert_eq!(after.schedule, before.schedule);
    assert_eq!(after.renag, before.renag);
    assert_eq!(after.escalation, before.escalation);
    Ok(())
}

#[test]
fn custom_takes_a_number_and_a_unit_on_a_timed_routine() -> TestResult {
    let store = Arc::new(device(1, "Ann")?);
    let id = routine(&store, "Dentist", &daily(&[ten()?])?)?;
    let mut harness = window(&store);
    harness.state_mut().open_routine(&id);
    harness.run();
    click(&mut harness, "Add heads-up")?;
    let mut all: Vec<String> = TIMED.iter().map(ToString::to_string).collect();
    all.push("Custom…".into());
    assert_eq!(menu(&harness), all);
    click(&mut harness, "Custom…")?;
    // Minutes to start with, Add off while nothing is typed.
    assert_eq!(
        units(&harness, false),
        ["minutes", "hours", "days", "weeks"]
    );
    assert_eq!(units(&harness, true), ["minutes"]);
    assert!(harness.query_by_label("From 1 to 43200.").is_some());
    assert!(!add_on(&harness));
    // 721 hours lie past 30 days.
    harness.get_by(|n| n.is_focused()).type_text("721");
    harness.run();
    unit(&mut harness, "hours");
    assert!(harness.query_by_label("From 1 to 720.").is_some());
    assert!(!add_on(&harness));
    harness.get_by_label("How long before").click();
    harness.run();
    harness.key_press(egui::Key::Backspace);
    harness.key_press(egui::Key::Backspace);
    harness.key_press(egui::Key::Backspace);
    harness.run();
    harness.get_by(|n| n.is_focused()).type_text("45");
    harness.run();
    unit(&mut harness, "minutes");
    assert!(add_on(&harness));
    click(&mut harness, "Add")?;
    assert!(harness.query_by_label("Custom heads-up").is_none());
    assert_eq!(listed(&harness), ["45 min before"]);
    // Not saved before Save, which writes it.
    assert!(Routines::new(&store).heads_ups(&id)?.is_empty());
    click(&mut harness, "Save")?;
    assert_eq!(Routines::new(&store).heads_ups(&id)?, [45]);
    Ok(())
}

#[test]
fn custom_on_an_all_day_routine_takes_days_and_weeks() -> TestResult {
    let store = Arc::new(device(1, "Ann")?);
    let id = routine(&store, "Bins out", &daily(&[])?)?;
    let mut harness = window(&store);
    harness.state_mut().open_routine(&id);
    harness.run();
    custom(&mut harness, "2")?;
    assert_eq!(units(&harness, false), ["days", "weeks"]);
    assert_eq!(units(&harness, true), ["days"]);
    assert!(harness.query_by_label("From 1 to 30.").is_some());
    unit(&mut harness, "weeks");
    assert!(harness.query_by_label("From 1 to 4.").is_some());
    click(&mut harness, "Add")?;
    assert_eq!(listed(&harness), ["2 weeks before"]);
    click(&mut harness, "Save")?;
    assert_eq!(Routines::new(&store).heads_ups(&id)?, [20160]);
    Ok(())
}

#[test]
fn custom_stays_with_every_choice_set_and_sets_none_twice() -> TestResult {
    let store = Arc::new(device(1, "Ann")?);
    let id = routine(&store, "Dentist", &daily(&[ten()?])?)?;
    Routines::new(&store).set_heads_ups(&id, &[5, 10, 15, 30, 60, 120, 1440, 2880, 10080])?;
    let mut harness = window(&store);
    harness.state_mut().open_routine(&id);
    harness.run();
    click(&mut harness, "Add heads-up")?;
    assert_eq!(menu(&harness), ["Custom…"]);
    click(&mut harness, "Custom…")?;
    harness.get_by(|n| n.is_focused()).type_text("1");
    harness.run();
    // The words agree with the number.
    unit(&mut harness, "hour");
    click(&mut harness, "Add")?;
    // 1 hour was set: one row of it.
    assert_eq!(
        listed(&harness)
            .iter()
            .filter(|l| *l == "1 h before")
            .count(),
        1
    );
    assert_eq!(listed(&harness).len(), 9);
    Ok(())
}

#[test]
fn cancel_and_esc_leave_the_editor_as_it_was() -> TestResult {
    let store = Arc::new(device(1, "Ann")?);
    let id = routine(&store, "Dentist", &daily(&[ten()?])?)?;
    let mut harness = window(&store);
    harness.state_mut().open_routine(&id);
    harness.run();
    custom(&mut harness, "45")?;
    click(&mut harness, "Cancel")?;
    assert!(harness.query_by_label("Custom heads-up").is_none());
    let editor = harness.state().routine_editor().ok_or("the editor")?;
    assert!(!editor.changed());
    assert!(listed(&harness).is_empty());
    custom(&mut harness, "45")?;
    harness.key_press(egui::Key::Escape);
    harness.run();
    assert!(harness.query_by_label("Custom heads-up").is_none());
    let editor = harness.state().routine_editor().ok_or("the editor")?;
    assert!(!editor.changed());
    assert!(Routines::new(&store).heads_ups(&id)?.is_empty());
    Ok(())
}

#[test]
fn a_member_adds_a_custom_heads_up() -> TestResult {
    let (ben, id) = shared()?;
    let ben = Arc::new(ben);
    let mut harness = window(&ben);
    harness.state_mut().open_routine(&id);
    harness.run();
    custom(&mut harness, "3")?;
    unit(&mut harness, "hours");
    click(&mut harness, "Add")?;
    assert_eq!(listed(&harness), ["3 h before"]);
    click(&mut harness, "Save")?;
    assert_eq!(Routines::new(&ben).heads_ups(&id)?, [180]);
    Ok(())
}

/// The Ring's choices, by their words, only those `picked` if so asked,
/// each with whether it can be clicked.
fn sounds<S>(harness: &Harness<'_, S>, picked: bool) -> Vec<(String, bool)> {
    const SOUNDS: [&str; 7] = [
        "This Device's sound",
        "Chime",
        "Bell",
        "Marimba",
        "Pulse",
        "Rising beeps",
        "Urgent",
    ];
    harness
        .query_all_by_role(Role::RadioButton)
        .filter(|n| !picked || n.accesskit_node().toggled() == Some(Toggled::True))
        .filter_map(|n| {
            let label = n.accesskit_node().label()?;
            let on = !n.accesskit_node().is_disabled();
            SOUNDS.contains(&label.as_str()).then_some((label, on))
        })
        .collect()
}

/// Picks the Ring's sound `label`.
fn pick_sound(harness: &mut Harness<'_, App>, label: &str) {
    harness
        .get_by_role_and_label(Role::RadioButton, label)
        .click();
    harness.run();
}

#[test]
fn the_ring_shows_in_simple_and_advanced_and_saves_the_sound_picked() -> TestResult {
    let store = Arc::new(device(1, "Ann")?);
    let id = routine(&store, "Pills", &daily(&[ten()?])?)?;
    let mut harness = window(&store);
    harness.state_mut().open_routine(&id);
    harness.run();
    // Open, not folded: the Device's own sound first, then the six.
    assert!(harness.query_by_label("Ring").is_some());
    assert!(harness.query_by_label("Sound").is_some());
    let all: Vec<String> = sounds(&harness, false).into_iter().map(|s| s.0).collect();
    assert_eq!(
        all,
        [
            "This Device's sound",
            "Chime",
            "Bell",
            "Marimba",
            "Pulse",
            "Rising beeps",
            "Urgent"
        ]
    );
    assert_eq!(
        sounds(&harness, true),
        [("This Device's sound".to_string(), true)]
    );
    // The section sits between the Heads-ups and Re-nag.
    let top = |label: &str| harness.get_by_label(label).rect().top();
    assert!(top("Heads-ups") < top("Ring"));
    assert!(top("Ring") < top("Re-nag"));
    // In Advanced too.
    harness
        .get_by_role_and_label(Role::RadioButton, "Advanced")
        .click();
    harness.run();
    assert!(harness.query_by_label("Ring").is_some());
    pick_sound(&mut harness, "Bell");
    assert_eq!(sounds(&harness, true), [("Bell".to_string(), true)]);
    // Nothing written before Save.
    assert_eq!(
        Routines::new(&store)
            .by_id(&id)?
            .ok_or("the Routine")?
            .sound,
        None
    );
    assert!(
        harness
            .state()
            .routine_editor()
            .is_some_and(|e| e.changed())
    );
    click(&mut harness, "Save")?;
    assert!(harness.state().routine_editor().is_none());
    let saved = Routines::new(&store).by_id(&id)?.ok_or("the Routine")?;
    assert_eq!(saved.sound.as_deref(), Some("bell"));
    // Opened again, Bell is picked; this Device's sound stores none.
    harness.state_mut().open_routine(&id);
    harness.run();
    assert_eq!(sounds(&harness, true), [("Bell".to_string(), true)]);
    pick_sound(&mut harness, "This Device's sound");
    click(&mut harness, "Save")?;
    let saved = Routines::new(&store).by_id(&id)?.ok_or("the Routine")?;
    assert_eq!(saved.sound, None);
    Ok(())
}

#[test]
fn listen_plays_the_sound_chosen_or_this_devices_own() -> TestResult {
    let store = Arc::new(device(1, "Ann")?);
    let id = routine(&store, "Pills", &daily(&[ten()?])?)?;
    // This Device rings a file of its own.
    let dir = tempfile::tempdir()?;
    let own = dir.path().join("own.wav");
    let tone = oldbrainfix_gui::media::wav(&[0.5, -0.5, 0.25, -0.25].repeat(400));
    std::fs::write(&own, &tone)?;
    oldbrainfix_core::settings::DeviceSettings::new(&store).set_alarm_sound(own.to_str())?;
    let mut harness = window(&store);
    let ringer = oldbrainfix_gui::ring::RecordingRinger::default();
    harness.state_mut().set_ringer(Box::new(ringer.clone()));
    harness.state_mut().open_routine(&id);
    harness.run();
    click(&mut harness, "Listen")?;
    assert_eq!(ringer.take(), [tone]);
    pick_sound(&mut harness, "Marimba");
    click(&mut harness, "Listen")?;
    let marimba = oldbrainfix_gui::ring::shipped_sound("marimba").ok_or("marimba")?;
    assert_eq!(ringer.take(), [marimba.to_vec()]);
    // Chime is the app's own, whatever this Device rings.
    pick_sound(&mut harness, "Chime");
    click(&mut harness, "Listen")?;
    assert_eq!(ringer.take(), [oldbrainfix_gui::ring::OWN_SOUND.to_vec()]);
    // Listening writes nothing and leaves the editor open.
    assert!(harness.state().routine_editor().is_some());
    assert_eq!(
        Routines::new(&store)
            .by_id(&id)?
            .ok_or("the Routine")?
            .sound,
        None
    );
    Ok(())
}

#[test]
fn a_ring_a_newer_version_saved_is_shown_so_and_kept() -> TestResult {
    let store = Arc::new(device(1, "Ann")?);
    let id = routine(&store, "Pills", &daily(&[ten()?])?)?;
    store.append(
        &id,
        oldbrainfix_core::routines::keys::RING_VERSION,
        Some("2"),
        None,
    )?;
    store.append(
        &id,
        oldbrainfix_core::routines::keys::SOUND,
        Some("harp"),
        None,
    )?;
    let mut harness = window(&store);
    let ringer = oldbrainfix_gui::ring::RecordingRinger::default();
    harness.state_mut().set_ringer(Box::new(ringer.clone()));
    harness.state_mut().open_routine(&id);
    harness.run();
    assert!(harness.query_by_label("Ring").is_some());
    assert!(
        harness
            .query_by_label(
                "Saved by a newer version of Old Brain Fix. Update the app to change it."
            )
            .is_some()
    );
    assert!(sounds(&harness, false).is_empty());
    // It rings this Device's own here, the app's chime.
    click(&mut harness, "Listen")?;
    assert_eq!(ringer.take(), [oldbrainfix_gui::ring::OWN_SOUND.to_vec()]);
    // Its Re-nag and Escalation show without their choices (obf-1257).
    assert!(harness.query_by_label("Re-nag").is_some());
    assert!(
        harness
            .query_by_role_and_label(Role::RadioButton, "10 min")
            .is_none()
    );
    assert!(
        harness
            .query_by_label("Escalate to an urgent alarm with sound")
            .is_none()
    );
    // Save keeps the Ring as it came.
    click(&mut harness, "Save")?;
    assert!(harness.state().routine_editor().is_none());
    let saved = Routines::new(&store).by_id(&id)?.ok_or("the Routine")?;
    assert_eq!(saved.renag, None);
    assert!(saved.ring_newer);
    let sound = store.current(&id, oldbrainfix_core::routines::keys::SOUND)?;
    assert_eq!(sound.as_deref(), Some("harp"));
    let version = store.current(&id, oldbrainfix_core::routines::keys::RING_VERSION)?;
    assert_eq!(version.as_deref(), Some("2"));
    Ok(())
}

#[test]
fn a_member_sees_the_ring_without_changing_it() -> TestResult {
    let (ben, id) = shared()?;
    let ben = Arc::new(ben);
    let mut harness = window(&ben);
    let ringer = oldbrainfix_gui::ring::RecordingRinger::default();
    harness.state_mut().set_ringer(Box::new(ringer.clone()));
    harness.state_mut().open_routine(&id);
    harness.run();
    // Ann's Bell, shown, not to be picked otherwise.
    assert_eq!(sounds(&harness, true), [("Bell".to_string(), false)]);
    assert!(sounds(&harness, false).iter().all(|(_, on)| !on));
    harness
        .get_by_role_and_label(Role::RadioButton, "Urgent")
        .click();
    harness.run();
    assert_eq!(sounds(&harness, true), [("Bell".to_string(), false)]);
    // Listen still plays it.
    click(&mut harness, "Listen")?;
    let bell = oldbrainfix_gui::ring::shipped_sound("bell").ok_or("bell")?;
    assert_eq!(ringer.take(), [bell.to_vec()]);
    // Nor its Re-nag (obf-1257).
    harness
        .get_by_role_and_label(Role::RadioButton, "5 min")
        .click();
    harness.run();
    click(&mut harness, "Save")?;
    let saved = Routines::new(&ben).by_id(&id)?.ok_or("the Routine")?;
    assert_eq!(saved.sound.as_deref(), Some("bell"));
    assert_eq!(saved.renag, Some(Duration::minutes(15)));
    Ok(())
}

#[test]
fn the_rings_renag_and_escalation_show_in_advanced_only_and_simple_keeps_them() -> TestResult {
    use oldbrainfix_core::PersonSettings;
    let store = Arc::new(device(1, "Ann")?);
    let id = routine(&store, "Pills", &daily(&[ten()?])?)?;
    // Never chosen counts as Advanced: Re-nag and Escalation under the
    // Ring's sound (obf-1257).
    let mut harness = window(&store);
    harness.state_mut().open_routine(&id);
    harness.run();
    let top = |harness: &Harness<'_, App>, label: &str| harness.get_by_label(label).rect().top();
    assert!(top(&harness, "Listen") < top(&harness, "Re-nag"));
    assert!(top(&harness, "Re-nag") < top(&harness, "Escalation"));
    harness
        .get_by_role_and_label(Role::RadioButton, "15 min")
        .click();
    harness.run();
    harness
        .get_by_label("Escalate to an urgent alarm with sound")
        .click();
    harness.run();
    click(&mut harness, "Save")?;
    let saved = Routines::new(&store).by_id(&id)?.ok_or("the Routine")?;
    assert_eq!(saved.renag, Some(Duration::minutes(15)));
    assert_eq!(saved.escalation, Some(3));
    // In Simple the sound alone; Save keeps the rest, which still rings.
    PersonSettings::new(&store).set_advanced(false)?;
    harness.state_mut().open_routine(&id);
    harness.run();
    assert!(harness.query_by_label("Ring").is_some());
    assert!(harness.query_by_label("Re-nag").is_none());
    assert!(harness.query_by_label("Escalation").is_none());
    pick_sound(&mut harness, "Bell");
    click(&mut harness, "Save")?;
    let saved = Routines::new(&store).by_id(&id)?.ok_or("the Routine")?;
    assert_eq!(saved.sound.as_deref(), Some("bell"));
    assert_eq!(saved.renag, Some(Duration::minutes(15)));
    assert_eq!(saved.escalation, Some(3));
    Ok(())
}

#[test]
fn the_ring_speaks_german() -> TestResult {
    let store = Arc::new(device(1, "Ann")?);
    let id = routine(&store, "Tabletten", &daily(&[ten()?])?)?;
    let mut harness = window_in(&store, "de");
    harness.state_mut().open_routine(&id);
    harness.run();
    for label in [
        "Klingeln",
        "Ton",
        "Ton dieses Geräts",
        "Gong",
        "Glocke",
        "Marimba",
        "Puls",
        "Steigende Töne",
        "Dringend",
        "Anhören",
        "Eigener Ton",
        "Datei wählen …",
        "Aufnehmen",
    ] {
        assert!(harness.query_by_label(label).is_some(), "{label}");
    }
    harness
        .get_by_role_and_label(Role::RadioButton, "Glocke")
        .click();
    harness.run();
    click(&mut harness, "Speichern")?;
    let saved = Routines::new(&store).by_id(&id)?.ok_or("the Routine")?;
    assert_eq!(saved.sound.as_deref(), Some("bell"));
    Ok(())
}

/// Half a second of 440 Hz, as the m4a a sound of one's own is kept as.
fn own_m4a() -> Vec<u8> {
    let tone: Vec<f32> = (0..22_050)
        .map(|i| 0.5 * (i as f32 * 440.0 * std::f32::consts::TAU / 44_100.0).sin())
        .collect();
    oldbrainfix_gui::aac::encode(&tone)
}

/// `seconds` of 440 Hz as a WAV file at the microphone's rate.
fn tone_wav(seconds: f64) -> Vec<u8> {
    let rate = f64::from(oldbrainfix_gui::media::SAMPLE_RATE);
    let samples: Vec<f32> = (0..(seconds * rate) as usize)
        .map(|i| 0.5 * (std::f64::consts::TAU * 440.0 * i as f64 / rate).sin() as f32)
        .collect();
    oldbrainfix_gui::media::wav(&samples)
}

/// The system's dialog for a sound file answering `path`.
fn picks(harness: &mut Harness<'_, App>, path: &std::path::Path) {
    let path = path.to_path_buf();
    harness
        .state_mut()
        .set_sound_picker(Box::new(move |_| Some(path.clone())));
}

/// Steps the window until the editor took in what it converted.
fn converted(harness: &mut Harness<'_, App>) -> TestResult {
    let started = std::time::Instant::now();
    while harness
        .state()
        .routine_editor()
        .is_some_and(|e| e.own_busy())
    {
        if started.elapsed() > std::time::Duration::from_secs(60) {
            return Err("still converting".into());
        }
        std::thread::sleep(std::time::Duration::from_millis(20));
        harness.step();
    }
    harness.run();
    Ok(())
}

/// The radio chip `label`, whether picked and whether it can be clicked.
fn chip<S>(harness: &Harness<'_, S>, label: &str) -> Option<(bool, bool)> {
    harness
        .query_all_by_role(Role::RadioButton)
        .find(|n| n.accesskit_node().label().as_deref() == Some(label))
        .map(|n| {
            let node = n.accesskit_node();
            (node.toggled() == Some(Toggled::True), !node.is_disabled())
        })
}

#[test]
fn a_routines_own_sound_shows_plays_and_is_kept_on_save() -> TestResult {
    let store = Arc::new(device(1, "Ann")?);
    let id = routine(&store, "Pills", &daily(&[ten()?])?)?;
    let m4a = own_m4a();
    Routines::new(&store).set_own_sound(&id, &m4a, Some("Pills.m4a"), 500)?;
    let before = Routines::new(&store).by_id(&id)?.ok_or("the Routine")?;
    let mut harness = window(&store);
    let ringer = oldbrainfix_gui::ring::RecordingRinger::default();
    harness.state_mut().set_ringer(Box::new(ringer.clone()));
    harness.state_mut().open_routine(&id);
    harness.run();
    // Its chip after the shipped ones, picked; no shipped one is.
    assert_eq!(chip(&harness, "Pills.m4a · 0:01"), Some((true, true)));
    assert!(sounds(&harness, true).is_empty());
    assert!(harness.query_by_label("Own sound").is_some());
    assert!(
        harness
            .query_by_role_and_label(Role::Button, "Pick a file…")
            .is_some()
    );
    // Not in a Shared Area: no line about one.
    assert!(
        harness
            .query_by_label(
                "Everyone in this Shared Area hears this sound, and it syncs to their Devices."
            )
            .is_none()
    );
    click(&mut harness, "Listen")?;
    assert_eq!(ringer.take(), [m4a]);
    click(&mut harness, "Save")?;
    assert!(harness.state().routine_editor().is_none());
    let saved = Routines::new(&store).by_id(&id)?.ok_or("the Routine")?;
    assert_eq!(saved.sound, before.sound);
    assert_eq!(saved.own_sound, before.own_sound);
    // Bell picked lets it go; its chip leaves with it.
    harness.state_mut().open_routine(&id);
    harness.run();
    pick_sound(&mut harness, "Bell");
    assert_eq!(chip(&harness, "Pills.m4a · 0:01"), Some((false, true)));
    click(&mut harness, "Save")?;
    let saved = Routines::new(&store).by_id(&id)?.ok_or("the Routine")?;
    assert_eq!(saved.sound.as_deref(), Some("bell"));
    assert_eq!(saved.own_sound, None);
    harness.state_mut().open_routine(&id);
    harness.run();
    assert_eq!(chip(&harness, "Pills.m4a · 0:01"), None);
    Ok(())
}

#[test]
fn a_file_picked_is_chosen_played_and_saved() -> TestResult {
    let store = Arc::new(device(1, "Ann")?);
    let id = routine(&store, "Pills", &daily(&[ten()?])?)?;
    let dir = tempfile::tempdir()?;
    let file = dir.path().join("Ding.wav");
    std::fs::write(&file, tone_wav(2.0))?;
    let mut harness = window(&store);
    let ringer = oldbrainfix_gui::ring::RecordingRinger::default();
    harness.state_mut().set_ringer(Box::new(ringer.clone()));
    picks(&mut harness, &file);
    harness.state_mut().open_routine(&id);
    harness.run();
    click(&mut harness, "Pick a file…")?;
    converted(&mut harness)?;
    assert_eq!(chip(&harness, "Ding.wav · 0:02"), Some((true, true)));
    // Nothing written before Save; Listen plays what was made.
    assert_eq!(
        Routines::new(&store)
            .by_id(&id)?
            .ok_or("the Routine")?
            .sound,
        None
    );
    click(&mut harness, "Listen")?;
    let rang = ringer.take();
    assert_eq!(rang.len(), 1);
    assert!(oldbrainfix_core::routines::is_iso_media(&rang[0]));
    click(&mut harness, "Save")?;
    let saved = Routines::new(&store).by_id(&id)?.ok_or("the Routine")?;
    let own = saved.own_sound.ok_or("an own sound")?;
    assert_eq!(saved.sound, Some(format!("own:{}", own.hash)));
    assert_eq!(own.name.as_deref(), Some("Ding.wav"));
    assert_eq!(store.sound(&own.hash), Some(rang[0].clone()));
    Ok(())
}

#[test]
fn a_sound_too_long_without_sound_or_microphone_is_refused_with_why() -> TestResult {
    let store = Arc::new(device(1, "Ann")?);
    let id = routine(&store, "Pills", &daily(&[ten()?])?)?;
    let dir = tempfile::tempdir()?;
    let long = dir.path().join("Song.wav");
    std::fs::write(&long, tone_wav(31.0))?;
    let mut harness = window(&store);
    picks(&mut harness, &long);
    harness.state_mut().open_routine(&id);
    harness.run();
    click(&mut harness, "Pick a file…")?;
    converted(&mut harness)?;
    assert!(
        harness
            .query_by_label("This sound lasts 0:31. A sound of your own must be under 30 seconds.")
            .is_some()
    );
    // Nothing chosen in its place.
    assert_eq!(
        sounds(&harness, true),
        [("This Device's sound".to_string(), true)]
    );
    let garbage = dir.path().join("Notes.mp3");
    std::fs::write(&garbage, b"not a sound at all")?;
    picks(&mut harness, &garbage);
    click(&mut harness, "Pick a file…")?;
    converted(&mut harness)?;
    assert!(
        harness
            .query_by_label("This file holds no sound Old Brain Fix can play.")
            .is_some()
    );
    // This window has no microphone.
    click(&mut harness, "Record")?;
    assert!(
        harness
            .query_by_label("No microphone to record with.")
            .is_some()
    );
    click(&mut harness, "Save")?;
    let saved = Routines::new(&store).by_id(&id)?.ok_or("the Routine")?;
    assert_eq!(saved.sound, None);
    Ok(())
}

/// A microphone that hears a second of 440 Hz, as long as the test says
/// it ran.
#[derive(Clone, Default)]
struct Mic {
    on: std::rc::Rc<std::cell::Cell<bool>>,
    ms: std::rc::Rc<std::cell::Cell<u64>>,
}

impl oldbrainfix_gui::media::Recorder for Mic {
    fn start(&mut self) -> bool {
        self.on.set(true);
        self.ms.set(0);
        true
    }

    fn stop(&mut self) -> Option<Vec<u8>> {
        self.on.replace(false).then(|| tone_wav(1.0))
    }

    fn recording(&self) -> bool {
        self.on.get()
    }

    fn elapsed(&self) -> std::time::Duration {
        std::time::Duration::from_millis(self.ms.get())
    }
}

#[test]
fn a_recording_runs_to_its_stop_or_the_limit_and_is_saved() -> TestResult {
    let store = Arc::new(device(1, "Ann")?);
    let id = routine(&store, "Pills", &daily(&[ten()?])?)?;
    let mut harness = window(&store);
    let mic = Mic::default();
    harness.state_mut().set_recorder(Box::new(mic.clone()));
    harness.state_mut().open_routine(&id);
    harness.run();
    // While it records the time runs up to 0:30, and Save waits.
    harness
        .get_by_role_and_label(Role::Button, "Record")
        .click();
    harness.run_steps(3);
    assert!(mic.on.get());
    assert!(harness.query_by_label("0:00 / 0:30").is_some());
    // No voice Note records.
    assert!(!harness.state().recording());
    mic.ms.set(12_400);
    harness.run_steps(3);
    assert!(harness.query_by_label("0:12 / 0:30").is_some());
    assert!(
        harness
            .get_by_role_and_label(Role::Button, "Save")
            .accesskit_node()
            .is_disabled()
    );
    harness.get_by_role_and_label(Role::Button, "Stop").click();
    harness.run_steps(2);
    assert!(!mic.on.get());
    converted(&mut harness)?;
    assert_eq!(chip(&harness, "Recording · 0:01"), Some((true, true)));
    // Again, it stops by itself at 29.5 seconds.
    harness
        .get_by_role_and_label(Role::Button, "Record")
        .click();
    harness.run_steps(2);
    mic.ms.set(29_500);
    harness.run_steps(2);
    assert!(!mic.on.get());
    converted(&mut harness)?;
    assert_eq!(chip(&harness, "Recording · 0:01"), Some((true, true)));
    click(&mut harness, "Save")?;
    let saved = Routines::new(&store).by_id(&id)?.ok_or("the Routine")?;
    let own = saved.own_sound.ok_or("an own sound")?;
    assert_eq!(own.name, None);
    assert!(own.ms.is_some_and(|ms| (1000..1100).contains(&ms)));
    // The editor closed while it records: the microphone stops, and the
    // sound saved stays.
    harness.state_mut().open_routine(&id);
    harness.run();
    harness
        .get_by_role_and_label(Role::Button, "Record")
        .click();
    harness.run_steps(2);
    assert!(mic.on.get());
    harness
        .get_all_by_role_and_label(Role::Button, "Cancel")
        .last()
        .ok_or("Cancel")?
        .click();
    harness.run_steps(3);
    assert!(!mic.on.get());
    assert!(harness.state().routine_editor().is_none());
    let after = Routines::new(&store).by_id(&id)?.ok_or("the Routine")?;
    assert_eq!(after.own_sound.map(|o| o.hash), Some(own.hash));
    Ok(())
}

#[test]
fn in_a_shared_area_its_own_sound_says_everyone_hears_it_and_a_member_cannot_change_it()
-> TestResult {
    const SHARED: &str =
        "Everyone in this Shared Area hears this sound, and it syncs to their Devices.";
    let m4a = own_m4a();
    let (ann, ben, id) = shared_with(Some(&m4a))?;
    // Ann, its Owner, may pick and record; the line is under her sound.
    let ann = Arc::new(ann);
    let mut harness = window(&ann);
    harness.state_mut().open_routine(&id);
    harness.run();
    assert_eq!(chip(&harness, "Pills.m4a · 0:01"), Some((true, true)));
    assert!(harness.query_by_label(SHARED).is_some());
    assert!(
        harness
            .query_by_role_and_label(Role::Button, "Pick a file…")
            .is_some()
    );
    // Bell picked, the line goes.
    pick_sound(&mut harness, "Bell");
    assert!(harness.query_by_label(SHARED).is_none());
    // Ben, a Member, sees it and the line, without changing it.
    let ben = Arc::new(ben);
    let mut harness = window(&ben);
    let ringer = oldbrainfix_gui::ring::RecordingRinger::default();
    harness.state_mut().set_ringer(Box::new(ringer.clone()));
    harness.state_mut().open_routine(&id);
    harness.run();
    assert!(harness.state().routine_editor().is_some_and(|e| e.locked()));
    assert_eq!(chip(&harness, "Pills.m4a · 0:01"), Some((true, false)));
    assert!(harness.query_by_label(SHARED).is_some());
    assert!(
        harness
            .query_by_role_and_label(Role::Button, "Pick a file…")
            .is_none()
    );
    assert!(
        harness
            .query_by_role_and_label(Role::Button, "Record")
            .is_none()
    );
    // Listen plays the own chime while its bytes have not come, then
    // the sound.
    let hash = Routines::new(&ben)
        .by_id(&id)?
        .and_then(|r| r.own_sound)
        .ok_or("an own sound")?
        .hash;
    assert!(!ben.has_blob("sound", &hash));
    click(&mut harness, "Listen")?;
    assert_eq!(ringer.take(), [oldbrainfix_gui::ring::OWN_SOUND.to_vec()]);
    ben.put_sound(&m4a)?;
    click(&mut harness, "Listen")?;
    assert_eq!(ringer.take(), [m4a]);
    click(&mut harness, "Save")?;
    let saved = Routines::new(&ben).by_id(&id)?.ok_or("the Routine")?;
    assert_eq!(saved.sound, Some(format!("own:{hash}")));
    Ok(())
}
