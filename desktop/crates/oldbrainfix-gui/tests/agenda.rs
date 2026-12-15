//! The Agenda, the Routine editor, deleting a Note with Routines and the
//! Settings, driven headless by egui_kittest over the Dart core's
//! `routines` fixture log, on a European wall clock.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing
)]

mod rail;

use oldbrainfix_gui::app::open_note_groups;
use std::path::PathBuf;
use std::sync::Arc;

use chrono::{DateTime, NaiveDateTime, Utc};
use egui::accesskit::{Role, Toggled};
use egui_kittest::Harness;
use egui_kittest::kittest::{NodeT, Queryable};
use oldbrainfix_core::schedule::WeekdayRule;
use oldbrainfix_core::{
    ClockTime, Day, DeviceSettings, Notes, Occurrence, PersonSettings, Routines, Schedule,
    SigningKey, SimpleRepeat, Store, WireEntry, parse_time,
};
use oldbrainfix_gui::autostart::Autostart;
use oldbrainfix_gui::{App, Page, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

fn berlin(utc: DateTime<Utc>) -> NaiveDateTime {
    utc.with_timezone(&chrono_tz::Europe::Berlin).naive_local()
}

/// The `routines` fixture log, its clock held at `now`.
fn store(now: &str) -> Result<Store, Box<dyn std::error::Error>> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../fixtures/routines");
    let now = parse_time(now)?;
    let store = Store::in_memory(Box::new(move || now), || Ok(SigningKey::from_seed([9; 32])))?;
    open_note_groups(&store)?;
    for line in std::fs::read_to_string(dir.join("log.jsonl"))?.lines() {
        let entry: WireEntry = serde_json::from_str(line)?;
        store.insert(&entry)?;
    }
    Ok(store)
}

/// The window at `now`, in `locale`, on the Agenda.
fn harness(now: &str, locale: &str) -> Result<Harness<'static, App>, Box<dyn std::error::Error>> {
    Ok(window(store(now)?, locale))
}

/// The window over `store`, in `locale`, on the Agenda.
fn window(store: Store, locale: &str) -> Harness<'static, App> {
    let mut app = App::new(store, locale);
    app.set_wall_clock(Arc::new(berlin));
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

/// How many labels say "All day": the Routine editor's, and the time of
/// an all-day Occurrence's box on a card behind it (#215).
fn all_day(harness: &Harness<'_, App>) -> usize {
    harness.query_all_by_label("All day").count()
}

/// The text field whose hint is `hint`.
fn field<'a>(harness: &'a Harness<'_, App>, hint: &'a str) -> egui_kittest::Node<'a> {
    harness.get_by(move |n| n.placeholder() == Some(hint))
}

/// The text field that has the keyboard.
fn typing<'a>(harness: &'a Harness<'_, App>) -> egui_kittest::Node<'a> {
    harness.get_by(|n| n.is_focused())
}

/// The one-line text field holding `value`.
fn holding<'a>(harness: &'a Harness<'_, App>, value: &'a str) -> egui_kittest::Node<'a> {
    harness.get_by(move |n| n.role() == Role::TextInput && n.value().as_deref() == Some(value))
}

/// Clicks the empty field whose hint is `hint` and types `text` into it.
fn type_into(harness: &mut Harness<'_, App>, hint: &str, text: &str) {
    field(harness, hint).click();
    harness.run();
    typing(harness).type_text(text);
    harness.run();
}

/// Clicks the one-line field holding `value` and types `text` over it.
fn type_over(harness: &mut Harness<'_, App>, value: &str, text: &str) {
    holding(harness, value).click();
    harness.run();
    harness.key_press_modifiers(egui::Modifiers::COMMAND, egui::Key::A);
    harness.run();
    typing(harness).type_text(text);
    harness.run();
}

fn banner(harness: &Harness<'_, App>) -> f32 {
    harness
        .get_by_role_and_label(Role::Button, "2 Unsorted")
        .rect()
        .top()
}

/// The left pane's row `label`, left of everything else of that name.
fn left<'a>(harness: &'a Harness<'_, App>, label: &'a str) -> egui_kittest::Node<'a> {
    harness.get_by_role_and_label(Role::Button, label)
}

/// Edit on the card of the Note `text`, which opens its editor on the
/// right; a single click only unfolds a compact Note (#114).
fn edit<'a>(harness: &'a Harness<'_, App>, text: &str) -> egui_kittest::Node<'a> {
    let card = harness.get_by_role_and_label(Role::Button, text).rect();
    harness
        .query_all_by(|n| n.role() == Role::Button && n.label().as_deref() == Some("Edit"))
        .find(|n| card.contains_rect(n.rect()))
        .unwrap_or_else(|| panic!("no Edit on the card of {text:?}"))
}

/// The radio button `label`.
fn radio<'a>(harness: &'a Harness<'_, App>, label: &'a str) -> egui_kittest::Node<'a> {
    harness.get_by_role_and_label(Role::RadioButton, label)
}

/// Unfolds the Agenda's day whose folded heading reads `heading`
/// (obf-1305).
fn unfold(harness: &mut Harness<'_, App>, heading: &str) {
    harness.get_by_label(heading).click();
    harness.run();
}

fn top(harness: &Harness<'_, App>, label: &str) -> f32 {
    harness.get_by_label(label).rect().top()
}

/// Opens the Routine editor of the first row of `title` on the Agenda
/// from "Edit schedule" in its ⋮ (#270).
fn edit_schedule(harness: &mut Harness<'_, App>, title: &str) -> TestResult {
    harness
        .query_all_by_label(&format!("More for {title}"))
        .next()
        .ok_or(format!("a {title} row"))?
        .click();
    harness.run();
    harness
        .query_all_by_role_and_label(Role::Button, "Edit schedule")
        .last()
        .ok_or("Edit schedule")?
        .click();
    harness.run();
    Ok(())
}

fn routine_of(
    app: &App,
    text: &str,
) -> Result<oldbrainfix_core::Routine, Box<dyn std::error::Error>> {
    let routines = Routines::new(app.store());
    for routine in routines.all()? {
        if routines.note(&routine)?.is_some_and(|n| n.text == text) && !routine.is_reminder() {
            return Ok(routine);
        }
    }
    Err(format!("no Routine of {text:?}").into())
}

fn at(day: Day, hour: u32) -> Occurrence {
    Occurrence::new(day, ClockTime::new(hour, 0))
}

/// An empty store at `now` with one Reminder, `Dentist` on 2 November at
/// 09:00.
fn dentist_store(now: &str) -> Result<Store, Box<dyn std::error::Error>> {
    let now = parse_time(now)?;
    let store = Store::in_memory(Box::new(move || now), || Ok(SigningKey::from_seed([9; 32])))?;
    open_note_groups(&store)?;
    let nine = ClockTime::new(9, 0).into_iter().collect::<Vec<_>>();
    let once = Schedule::new(Day::new(2026, 11, 2), &nine, None).ok_or("a schedule")?;
    Routines::new(&store).create("Dentist", &once)?;
    Ok(store)
}

/// 0.3.1's rows from one box's top to the next's (#208).
const PITCH_0_3_1: f32 = 84.0;

#[test]
fn the_rows_are_tighter_than_in_0_3_1() -> TestResult {
    let now = parse_time("2026-11-02T07:00:00.000Z")?;
    let store = Store::in_memory(Box::new(move || now), || Ok(SigningKey::from_seed([9; 32])))?;
    open_note_groups(&store)?;
    let routines = Routines::new(&store);
    for (text, hour) in [("Alpha", 9), ("Beta", 10)] {
        let at = ClockTime::new(hour, 0).into_iter().collect::<Vec<_>>();
        let once = Schedule::new(Day::new(2026, 11, 2), &at, None).ok_or("a schedule")?;
        routines.create(text, &once)?;
    }
    let harness = window(store, "en");
    let first = harness.get_by_label("Done: 09:00 Alpha").rect();
    let second = harness.get_by_label("Done: 10:00 Beta").rect();
    let pitch = second.top() - first.top();
    assert!(pitch < PITCH_0_3_1 * 0.75, "{pitch}");
    // The box keeps its size.
    assert!(first.height() >= 28.0, "{}", first.height());
    Ok(())
}

#[test]
fn the_agenda_shows_the_week_each_later_day_under_its_weekday_and_date() -> TestResult {
    // Wednesday noon in Europe; the week crosses the month end.
    let mut harness = window(dentist_store("2026-10-28T11:00:00.000Z")?, "en");
    // The days after tomorrow start folded, each with its count
    // (obf-1305).
    let days = [
        "Today",
        "Tomorrow",
        "Friday, 30 Oct · 0",
        "Saturday, 31 Oct · 0",
        "Sunday, 1 Nov · 0",
        "Monday, 2 Nov · 1",
        "Tuesday, 3 Nov · 0",
    ];
    for pair in days.windows(2) {
        assert!(top(&harness, pair[0]) < top(&harness, pair[1]), "{pair:?}");
    }
    assert!(!shows(&harness, "Wednesday, 4 Nov · 0"));
    assert!(!shows(&harness, "Done: 09:00 Dentist"));
    assert_eq!(harness.query_all_by_label("Nothing planned").count(), 1);
    // A click on each unfolds it.
    for day in &days[2..] {
        harness.get_by_label(day).click();
        harness.run();
    }
    // Every day shows; an empty one after today says so, tomorrow too.
    assert_eq!(harness.query_all_by_label("Nothing planned").count(), 5);
    let dentist = top(&harness, "Done: 09:00 Dentist");
    assert!(top(&harness, "Monday, 2 Nov") < dentist);
    assert!(dentist < top(&harness, "Tuesday, 3 Nov"));

    // A later day's Occurrence is checked off today.
    harness.get_by_label("Done: 09:00 Dentist").click();
    harness.run();
    let routines = Routines::new(harness.state().store());
    let reminder = routines.all()?.into_iter().next().ok_or("the Reminder")?;
    assert!(reminder.done_at(&at(Day::new(2026, 11, 2), 9)).is_some());
    // Ctrl+Z unchecks it again (#268).
    harness.key_press_modifiers(egui::Modifiers::COMMAND, egui::Key::Z);
    harness.run();
    let routines = Routines::new(harness.state().store());
    let reminder = routines.all()?.into_iter().next().ok_or("the Reminder")?;
    assert!(reminder.done_at(&at(Day::new(2026, 11, 2), 9)).is_none());
    Ok(())
}

#[test]
fn a_click_on_a_days_heading_folds_or_unfolds_it_until_the_app_is_closed() -> TestResult {
    // Sunday, 1 November: the Dentist is tomorrow.
    let mut harness = window(dentist_store("2026-11-01T11:00:00.000Z")?, "en");
    // Today and tomorrow unfolded, a button saying so; the day after
    // folded.
    assert!(shows(&harness, "Done: 09:00 Dentist"));
    let tomorrow = harness.get_by_role_and_label(Role::Button, "Tomorrow");
    assert_eq!(tomorrow.accesskit_node().data().is_expanded(), Some(true));
    let after = harness.get_by_role_and_label(Role::Button, "Tuesday, 3 Nov · 0");
    assert_eq!(after.accesskit_node().data().is_expanded(), Some(false));

    harness.get_by_label("Tomorrow").click();
    harness.run();
    assert!(shows(&harness, "Tomorrow · 1"));
    assert!(!shows(&harness, "Done: 09:00 Dentist"));
    harness.get_by_label("Tuesday, 3 Nov · 0").click();
    harness.run();
    assert!(shows(&harness, "Tuesday, 3 Nov"));

    // Back on the Agenda from elsewhere, the folds are kept.
    harness.state_mut().select(Selection::Unsorted);
    harness.run();
    harness.state_mut().select(Selection::Agenda);
    harness.run();
    assert!(shows(&harness, "Tomorrow · 1"));
    assert!(shows(&harness, "Tuesday, 3 Nov"));

    // A new start folds as at first: nothing of the folds is kept.
    let harness = window(dentist_store("2026-11-01T11:00:00.000Z")?, "en");
    assert!(shows(&harness, "Tomorrow"));
    assert!(shows(&harness, "Tuesday, 3 Nov · 0"));
    Ok(())
}

#[test]
fn the_weeks_days_read_in_german() -> TestResult {
    let harness = window(dentist_store("2026-10-28T11:00:00.000Z")?, "de");
    // Folded at first, with their counts (obf-1305).
    for label in [
        "Freitag, 30. Okt. · 0",
        "Sonntag, 1. Nov. · 0",
        "Montag, 2. Nov. · 1",
    ] {
        assert!(shows(&harness, label), "{label}");
    }
    // Tomorrow; the days after it are folded.
    assert_eq!(harness.query_all_by_label("Nichts geplant").count(), 1);
    Ok(())
}

#[test]
fn the_agenda_shows_missed_unsorted_today_and_tomorrow_in_that_order() -> TestResult {
    // Sunday noon in Europe, the day the clock went back.
    let mut harness = harness("2026-10-25T11:00:00.000Z", "en")?;
    assert_eq!(harness.state().selection(), &Selection::Agenda);
    for label in [
        "Agenda",
        "Missed",
        "Seen",
        "2 Unsorted",
        "Today",
        "Tomorrow",
    ] {
        assert!(shows(&harness, label), "{label}");
    }
    assert!(top(&harness, "Missed") < banner(&harness));
    assert!(banner(&harness) < top(&harness, "Today"));
    assert!(top(&harness, "Today") < top(&harness, "Tomorrow"));
    // Today: the weekend's all-day row first, then the pills by time;
    // the weekend comes again on Saturday and Sunday.
    let weekend = harness
        .query_all_by_role_and_label(Role::Button, "Water the plants")
        .next()
        .ok_or("today's plants")?
        .rect();
    let pills: Vec<_> = harness
        .query_all_by_label("Done: 08:00 Take the pills")
        .map(|n| n.rect().top())
        .collect();
    // Today's and tomorrow's: the days after are folded (obf-1305).
    assert_eq!(pills.len(), 2, "today and tomorrow");
    assert!(weekend.top() < pills[0]);
    assert!(pills[0] < top(&harness, "Tomorrow"));
    assert!(top(&harness, "Tomorrow") < pills[1]);

    // Tomorrow's can be checked off today.
    harness
        .query_all_by_label("Done: 08:00 Take the pills")
        .nth(1)
        .ok_or("tomorrow's pills")?
        .click();
    harness.run();
    let pills = routine_of(harness.state(), "Take the pills")?;
    let tomorrow = Day::new(2026, 10, 26);
    assert!(pills.done_at(&at(tomorrow, 8)).is_some());
    // And unchecked again.
    harness
        .query_all_by_label("Done: 08:00 Take the pills")
        .nth(1)
        .ok_or("tomorrow's pills")?
        .click();
    harness.run();
    assert!(
        routine_of(harness.state(), "Take the pills")?
            .done_at(&at(tomorrow, 8))
            .is_none()
    );

    // A Missed one is checked off late from the card, which stays.
    let missed = harness
        .query_all_by_label_contains("Done: Sat, 10/24/2026")
        .next()
        .ok_or("a Missed Occurrence")?;
    missed.click();
    harness.run();
    assert!(shows(&harness, "Missed"));

    // "Seen" clears it.
    harness.get_by_label("Seen").click();
    harness.run();
    assert!(!shows(&harness, "Missed"));
    assert!(
        DeviceSettings::new(harness.state().store())
            .missed_seen()?
            .is_some()
    );

    // The banner opens the Unsorted Notes.
    harness
        .get_by_role_and_label(Role::Button, "2 Unsorted")
        .click();
    harness.run();
    assert_eq!(harness.state().selection(), &Selection::Unsorted);
    assert!(shows(&harness, "Unsorted thought"));
    Ok(())
}

#[test]
fn the_agenda_speaks_german() -> TestResult {
    let harness = harness("2026-10-25T11:00:00.000Z", "de")?;
    for label in ["Heute", "Morgen", "Verpasst", "Gesehen", "2 unsortiert"] {
        assert!(shows(&harness, label), "{label}");
    }
    Ok(())
}

#[test]
fn a_routine_spawned_from_a_note_takes_several_times_its_renag_and_escalation() -> TestResult {
    let mut harness = harness("2026-10-25T11:00:00.000Z", "en")?;
    harness.get_by_label("All Notes").click();
    harness.run();
    edit(&harness, "Another thought").click();
    harness.run();
    rail::choose(&mut harness, "Add");
    let behind = all_day(&harness);
    // The "+" badge of the Note dialog (#160).
    harness
        .get_by_label("Routine, Reminder, Frog or Session")
        .click();
    harness.run();
    harness
        .get_all_by_label("Remind me…")
        .last()
        .ok_or("Remind me…")?
        .click();
    harness.run();
    // A Reminder at first; Every … makes it a Routine and keeps its time
    // (#344).
    assert!(shows(&harness, "New Reminder"));
    harness
        .get_by_role_and_label(Role::RadioButton, "Every …")
        .click();
    harness.run();
    assert!(shows(&harness, "New Routine"));
    assert!(shows(&harness, "Remove 13:00"));
    // Once and back to Every … keep it too.
    harness
        .get_by_role_and_label(Role::RadioButton, "Once")
        .click();
    harness.run();
    assert!(shows(&harness, "New Reminder"));
    assert!(shows(&harness, "Remove 13:00"));
    harness
        .get_by_role_and_label(Role::RadioButton, "Every …")
        .click();
    harness.run();
    assert!(shows(&harness, "New Routine"));
    assert!(shows(&harness, "From the Note"));
    assert!(shows(&harness, "Remove 13:00"));
    harness.get_by_label("Remove 13:00").click();
    harness.run();
    // All day without it; the time field holds the current time,
    // 12:00 in Berlin, which is typed over with 20:00 and added.
    assert!(all_day(&harness) > behind);
    type_over(&mut harness, "12:00", "20:00");
    harness.get_by_label("Add a time").click();
    harness.run();
    assert!(shows(&harness, "Remove 20:00"));
    assert_eq!(all_day(&harness), behind);
    // The field holds the current time again, which "Add" takes as is.
    holding(&harness, "12:00");
    harness.get_by_label("Add a time").click();
    harness.run();
    assert!(shows(&harness, "Remove 12:00"));
    // Its own Re-nag, and Escalation, each a column of radio buttons.
    assert!(
        radio(&harness, "Default (10 min)")
            .accesskit_node()
            .toggled()
            == Some(Toggled::True)
    );
    radio(&harness, "5 min").click();
    harness.run();
    harness
        .get_by_label("Escalate to an urgent alarm with sound")
        .click();
    harness.run();
    assert!(radio(&harness, "3").accesskit_node().toggled() == Some(Toggled::True));
    radio(&harness, "5").click();
    harness.run();
    harness.get_by_label("Save").click();
    harness.run();
    assert!(harness.state().routine_editor().is_none());
    let routine = routine_of(harness.state(), "Another thought")?;
    let times: Vec<String> = routine
        .schedule
        .times
        .iter()
        .map(ToString::to_string)
        .collect();
    assert_eq!(times, ["12:00", "20:00"]);
    assert_eq!(
        routine.schedule.rule.map(|r| r.format()).as_deref(),
        Some("FREQ=DAILY")
    );
    assert_eq!(routine.renag, Some(chrono::Duration::minutes(5)));
    assert_eq!(routine.escalation, Some(5));
    // The Note left Unsorted and lists its Routine.
    let notes = Notes::new(harness.state().store());
    assert!(
        notes
            .unsorted()?
            .iter()
            .all(|n| n.text != "Another thought")
    );
    // Its badge in the Note dialog (#160).
    rail::reveal(&mut harness, "Routine: Every day · 12:00, 20:00");
    assert!(shows(&harness, "Routine: Every day · 12:00, 20:00"));
    Ok(())
}

#[test]
fn a_new_reminder_starts_at_the_next_full_hour_and_its_field_holds_the_current_time() -> TestResult
{
    let mut harness = harness("2026-10-25T11:00:00.000Z", "en")?;
    harness.get_by_label("All Notes").click();
    harness.run();
    edit(&harness, "Another thought").click();
    harness.run();
    rail::choose(&mut harness, "Add");
    let behind = all_day(&harness);
    harness
        .get_by_label("Routine, Reminder, Frog or Session")
        .click();
    harness.run();
    harness
        .get_all_by_label("Remind me…")
        .last()
        .ok_or("Remind me…")?
        .click();
    harness.run();
    assert!(shows(&harness, "New Reminder"));
    // 13:00, the next full hour after 12:00 in Berlin; with its one time
    // there is no time field.
    assert!(shows(&harness, "Remove 13:00"));
    assert_eq!(all_day(&harness), behind);
    assert!(
        harness
            .query_all_by(|n| n.role() == Role::TextInput && n.value().as_deref() == Some("12:00"))
            .next()
            .is_none()
    );
    // Without it, the field shows, holding the current time.
    harness.get_by_label("Remove 13:00").click();
    harness.run();
    assert!(all_day(&harness) > behind);
    holding(&harness, "12:00");
    Ok(())
}

#[test]
fn the_unit_of_every_n_is_a_row_of_choice_chips_below_the_stepper() -> TestResult {
    let mut harness = harness("2026-10-25T11:00:00.000Z", "en")?;
    harness.get_by_label("New Routine").click();
    harness.run();
    type_into(&mut harness, "What is to be done?", "Clean the bike chain");
    harness.get_by_label("More").click();
    harness.run();
    let more = harness.get_by_label("More").rect();
    let units: Vec<_> = ["days", "weeks", "months", "years"]
        .iter()
        .map(|u| radio(&harness, u).rect())
        .collect();
    assert!(more.bottom() <= units[0].top());
    // A wrapping row of chips (#226): side by side, left to right.
    assert!(units.windows(2).all(|w| w[0].top() == w[1].top()));
    assert!(units.windows(2).all(|w| w[0].right() <= w[1].left()));
    // A radio group a screen reader hears, the chosen one selected.
    let group = radio(&harness, "days")
        .parent()
        .map(|g| g.accesskit_node().role());
    assert_eq!(group, Some(Role::RadioGroup));
    assert!(picked(&harness, "days"));
    assert!(!picked(&harness, "weeks"));
    // By keyboard: the arrow moves to the next chip, Space picks it.
    radio(&harness, "days").focus();
    harness.run();
    harness.key_press(egui::Key::ArrowRight);
    harness.run();
    assert!(radio(&harness, "weeks").is_focused());
    harness.key_press(egui::Key::Space);
    harness.run();
    assert!(picked(&harness, "weeks"));
    assert!(!picked(&harness, "days"));
    harness.get_by_label("Save").click();
    harness.run();
    let routine = routine_of(harness.state(), "Clean the bike chain")?;
    assert_eq!(
        routine.schedule.rule.map(|r| r.format()).as_deref(),
        Some("FREQ=WEEKLY;INTERVAL=2")
    );
    Ok(())
}

/// Whether the radio button `label` is on.
fn picked(harness: &Harness<'_, App>, label: &str) -> bool {
    radio(harness, label).accesskit_node().toggled() == Some(Toggled::True)
}

/// The `n`th plus button of the steppers shown, from the top.
fn plus<'a>(harness: &'a Harness<'_, App>, n: usize) -> egui_kittest::Node<'a> {
    harness
        .query_all_by(|node| node.role() == Role::Button && node.label().as_deref() == Some("More"))
        .nth(n)
        .unwrap_or_else(|| panic!("no plus button {n}"))
}

#[test]
fn the_simple_editor_repeats_on_the_last_weekday_of_a_month_a_number_of_times() -> TestResult {
    // Sunday, 25 October 2026: the fourth Sunday of its month.
    let mut harness = harness("2026-10-25T11:00:00.000Z", "en")?;
    harness.get_by_label("New Routine").click();
    harness.run();
    type_into(&mut harness, "What is to be done?", "Descale the kettle");
    // The kinds are a row of choice chips, the first beside the next.
    let kinds: Vec<_> = [
        "Once",
        "Every …",
        "Weekdays",
        "Monthly on a day",
        "Monthly on a weekday",
    ]
    .iter()
    .map(|k| radio(&harness, k).rect())
    .collect();
    assert_eq!(kinds[0].top(), kinds[1].top());
    assert!(kinds[0].right() <= kinds[1].left());
    radio(&harness, "Monthly on a weekday").click();
    harness.run();
    // The start's place in its month until another is chosen.
    assert!(picked(&harness, "Fourth"));
    assert!(picked(&harness, "Sunday"));
    assert!(picked(&harness, "Never"));
    radio(&harness, "Last").click();
    harness.run();
    radio(&harness, "Friday").click();
    harness.run();
    radio(&harness, "After a number of times").click();
    harness.run();
    assert!(shows(&harness, "How many times"));
    assert!(shows(&harness, "Each time of day counts separately."));
    // Every N months first, the number of times below.
    plus(&harness, 1).click();
    harness.run();
    assert!(shows(&harness, "11"));
    harness.get_by_label("Save").click();
    harness.run();
    let routine = routine_of(harness.state(), "Descale the kettle")?;
    let last_friday = WeekdayRule {
        weekday: 5,
        ordinal: Some(-1),
    };
    assert_eq!(
        SimpleRepeat::of(routine.schedule.rule.as_ref()),
        Some(SimpleRepeat::month_weekday(last_friday, 1).ending(Some(11), None))
    );
    Ok(())
}

#[test]
fn the_simple_editor_repeats_on_a_day_of_the_month_until_a_day() -> TestResult {
    let mut harness = harness("2026-10-25T11:00:00.000Z", "en")?;
    harness.get_by_label("New Routine").click();
    harness.run();
    type_into(&mut harness, "What is to be done?", "Clean the gutters");
    radio(&harness, "Monthly on a day").click();
    harness.run();
    assert!(shows(&harness, "Day of the month"));
    assert!(!shows(&harness, "Months without this day are skipped."));
    // From the start's 25th to the 29th, which some months lack.
    for _ in 0..4 {
        plus(&harness, 1).click();
        harness.run();
    }
    assert!(shows(&harness, "29"));
    assert!(shows(&harness, "Months without this day are skipped."));
    radio(&harness, "On a day").click();
    harness.run();
    // A month after the start until another day is set.
    assert!(shows(&harness, "Last day"));
    type_over(&mut harness, "2026-11-25", "2027-03-31");
    harness.get_by_label("Save").click();
    harness.run();
    let routine = routine_of(harness.state(), "Clean the gutters")?;
    assert_eq!(
        SimpleRepeat::of(routine.schedule.rule.as_ref()),
        Some(SimpleRepeat::month_day(29, 1).ending(None, Some(Day::new(2027, 3, 31))))
    );
    Ok(())
}

#[test]
fn the_advanced_editor_refuses_what_it_cannot_read() -> TestResult {
    let mut harness = harness("2026-10-25T11:00:00.000Z", "en")?;
    harness.get_by_label("New Routine").click();
    harness.run();
    type_into(&mut harness, "What is to be done?", "Change the filter");
    harness.get_by_label("Advanced").click();
    harness.run();
    // The simple editor's daily rule carries over.
    type_over(&mut harness, "FREQ=DAILY", "FREQ=WEEKLY;BYDAY=1MO");
    assert!(shows(&harness, "Not a rule this app understands: 1MO"));
    assert!(harness.get_by_label("Save").accesskit_node().is_disabled());
    // Monthly, the first Monday reads.
    type_over(
        &mut harness,
        "FREQ=WEEKLY;BYDAY=1MO",
        "FREQ=MONTHLY;BYDAY=1MO",
    );
    assert!(!harness.get_by_label("Save").accesskit_node().is_disabled());
    harness.get_by_label("Save").click();
    harness.run();
    let routine = routine_of(harness.state(), "Change the filter")?;
    assert_eq!(
        routine.schedule.rule.map(|r| r.format()).as_deref(),
        Some("FREQ=MONTHLY;BYDAY=1MO")
    );
    Ok(())
}

#[test]
fn deleting_a_note_takes_its_routines_along_and_a_routine_goes_to_the_trash() -> TestResult {
    let mut harness = harness("2026-10-25T11:00:00.000Z", "en")?;
    harness.get_by_label("All Notes").click();
    harness.run();
    edit(&harness, "Walk the dog").click();
    harness.run();
    rail::choose(&mut harness, "Tidy");
    harness.get_by_label("Move to trash").click();
    harness.run();
    let walk = find_note(harness.state(), "Walk the dog")?;
    assert!(
        Notes::new(harness.state().store())
            .by_id(&walk)?
            .ok_or("note")?
            .is_trashed()
    );
    let routines = Routines::new(harness.state().store());
    assert!(routines.all()?.iter().all(|r| r.note_id != walk));
    // Restored, the Note brings its Routine back.
    harness.state_mut().close_note();
    harness.run();
    left(&harness, "Trash").click();
    harness.run();
    edit(&harness, "Walk the dog").click();
    harness.run();
    harness.get_by_label("Restore").click();
    harness.run();
    assert!(routine_of(harness.state(), "Walk the dog").is_ok());
    harness.state_mut().close_note();
    harness.run();

    // A Routine on its own: deleted from its editor without asking
    // (#268), brought back by Ctrl+Z, and restored from the trash.
    harness.get_by_label("Agenda").click();
    harness.run();
    // Every other day of the week has its row; Edit schedule in the ⋮
    // of any opens the Routine (#270).
    edit_schedule(&mut harness, "Night meds")?;
    assert!(shows(&harness, "Routine"));
    harness.get_by_label("Delete").click();
    harness.run();
    assert!(!shows(
        &harness,
        "Delete this Routine? It stays in the trash for 30 days. Its Note stays."
    ));
    assert!(routine_of(harness.state(), "Night meds").is_err());
    harness.key_press_modifiers(egui::Modifiers::COMMAND, egui::Key::Z);
    harness.run();
    assert!(routine_of(harness.state(), "Night meds").is_ok());
    edit_schedule(&mut harness, "Night meds")?;
    harness.get_by_label("Delete").click();
    harness.run();
    assert!(routine_of(harness.state(), "Night meds").is_err());
    left(&harness, "Trash").click();
    harness.run();
    assert!(shows(&harness, "Routines and Reminders"));
    harness
        .query_all_by_label("Restore")
        .next()
        .ok_or("a Restore")?
        .click();
    harness.run();
    assert!(routine_of(harness.state(), "Night meds").is_ok());
    Ok(())
}

#[test]
fn deleting_a_note_with_routines_asks_nothing_and_its_undo_brings_them_back() -> TestResult {
    let mut harness = harness("2026-10-25T11:00:00.000Z", "en")?;
    harness.get_by_label("All Notes").click();
    harness.run();
    edit(&harness, "Walk the dog").click();
    harness.run();
    let walk = find_note(harness.state(), "Walk the dog")?;
    let trashed = |h: &Harness<'_, App>| -> Result<bool, Box<dyn std::error::Error>> {
        Ok(Notes::new(h.state().store())
            .by_id(&walk)?
            .ok_or("note")?
            .is_trashed())
    };

    // Delete takes its Routine along into the trash at once (#262,
    // #268), with no way to delete the Note alone.
    rail::choose(&mut harness, "Tidy");
    harness.get_by_label("Move to trash").click();
    harness.run();
    assert!(!shows(
        &harness,
        "Move this Note and its 1 Routine to the trash?"
    ));
    assert!(!shows(&harness, "Delete only the Note"));
    assert!(trashed(&harness)?);
    assert!(routine_of(harness.state(), "Walk the dog").is_err());

    // Edit ▸ Undo brings both back.
    harness
        .get_all_by_label("Edit")
        .next()
        .ok_or("Edit")?
        .click();
    harness.run();
    harness.get_by_label("Undo Ctrl+Z").click();
    harness.run();
    assert!(!trashed(&harness)?);
    assert!(routine_of(harness.state(), "Walk the dog").is_ok());
    Ok(())
}

fn find_note(app: &App, text: &str) -> Result<String, Box<dyn std::error::Error>> {
    let notes = Notes::new(app.store());
    for id in app.store().entities_of_type("note")? {
        if let Some(note) = notes.by_id(&id)?
            && note.text == text
        {
            return Ok(id);
        }
    }
    Err(format!("no Note {text:?}").into())
}

#[test]
fn the_settings_keep_this_devices_alerts_and_login_start() -> TestResult {
    let mut harness = harness("2026-10-25T11:00:00.000Z", "en")?;
    let dir = tempfile::tempdir()?;
    let start = Autostart {
        exe: PathBuf::from("/usr/bin/oldbrainfix"),
        file: dir
            .path()
            .join("autostart/io.github.paxel.oldbrainfix.desktop"),
    };
    start.set(true)?;
    harness.state_mut().set_autostart(Some(start.clone()));
    // A Re-nag set elsewhere stays among the choices.
    DeviceSettings::new(harness.state().store())
        .set_renag_interval(chrono::Duration::minutes(20))?;
    DeviceSettings::new(harness.state().store()).set_nudge_repeat(chrono::Duration::minutes(45))?;
    // The settings open from the menu bar, as a dialog over the Agenda.
    harness.get_by_label("Edit").click();
    harness.run();
    harness.get_by_label("Settings… Ctrl+,").click();
    harness.run();
    assert_eq!(harness.state().page(), Some(Page::Settings));
    assert_eq!(harness.state().selection(), &Selection::Agenda);
    assert!(shows(
        &harness,
        "Simple or Advanced and the Trash setting sync to your own Devices; the other settings belong to this computer."
    ));
    // On the Settings' page Look (obf-1284).
    match harness.get_all_by_label("Look").last() {
        Some(row) => row.click(),
        None => panic!("no Look"),
    }
    harness.run();
    harness
        .get_by_label("Notifications on this computer")
        .click();
    harness.run();
    harness.get_by_label("Start at login").click();
    harness.run();
    let settings = DeviceSettings::new(harness.state().store());
    assert!(!settings.alerts_on()?);
    assert!(!settings.autostart_on()?);
    assert!(!start.is_set());
    harness.get_by_label("Start at login").click();
    harness.run();
    assert!(start.is_set());
    harness.get_by_label("Back to Settings").click();
    harness.run();
    // On the Settings' page Agenda and alarms (obf-1284).
    match harness.get_all_by_label("Agenda and alarms").last() {
        Some(row) => row.click(),
        None => panic!("no Agenda and alarms"),
    }
    harness.run();
    // Quiet Hours from 21:30.
    type_over(&mut harness, "22:00", "21:30");
    let quiet = DeviceSettings::new(harness.state().store()).quiet_hours()?;
    assert_eq!(quiet.to_string(), "21:30-08:00");
    // All-day items remind from 15:00 until another time is typed (#201).
    assert!(shows(&harness, "All-day items remind from"));
    type_over(&mut harness, "15:00", "11:30");
    let from = DeviceSettings::new(harness.state().store()).all_day_from()?;
    assert_eq!(from.to_string(), "11:30");
    // The Re-nag default, a radio button per choice.
    assert!(radio(&harness, "20 min").accesskit_node().toggled() == Some(Toggled::True));
    radio(&harness, "15 min").click();
    harness.run();
    let renag = DeviceSettings::new(harness.state().store()).renag_interval()?;
    assert_eq!(renag, chrono::Duration::minutes(15));
    // The Nudge repeat set elsewhere is picked among its choices.
    assert!(radio(&harness, "45 min").accesskit_node().toggled() == Some(Toggled::True));
    // The Nudge repeat, below the Re-nag: its "60 min" is the last one.
    harness
        .query_all_by_role_and_label(Role::RadioButton, "60 min")
        .last()
        .ok_or("the Nudge repeat's 60 min")?
        .click();
    harness.run();
    let repeat = DeviceSettings::new(harness.state().store()).nudge_repeat()?;
    assert_eq!(repeat, chrono::Duration::minutes(60));
    let renag = DeviceSettings::new(harness.state().store()).renag_interval()?;
    assert_eq!(renag, chrono::Duration::minutes(15));
    // Back to the first page, and back again closes it, the Agenda
    // under it.
    harness.key_press_modifiers(egui::Modifiers::ALT, egui::Key::ArrowLeft);
    harness.run();
    assert_eq!(harness.state().page(), Some(Page::Settings));
    harness.key_press_modifiers(egui::Modifiers::ALT, egui::Key::ArrowLeft);
    harness.run();
    assert_eq!(harness.state().page(), None);
    assert_eq!(harness.state().selection(), &Selection::Agenda);
    Ok(())
}

#[test]
fn with_done_reminders_trashed_done_moves_the_note_to_the_trash() -> TestResult {
    let mut harness = window(dentist_store("2026-11-02T11:00:00.000Z")?, "en");
    // Switched on in the settings, for the person (#211).
    harness.get_by_label("Edit").click();
    harness.run();
    harness.get_by_label("Settings… Ctrl+,").click();
    harness.run();
    // On the Settings' page Agenda and alarms (obf-1284).
    match harness.get_all_by_label("Agenda and alarms").last() {
        Some(row) => row.click(),
        None => panic!("no Agenda and alarms"),
    }
    harness.run();
    // Below the other cards, out of the dialog's view.
    harness
        .get_by_label("Move a Note to the Trash when its one-time Reminder is done")
        .click_accesskit();
    harness.run();
    let store = harness.state().store();
    assert!(PersonSettings::new(store).trashes_done_reminder()?);
    assert!(!DeviceSettings::new(store).agenda_hides_checked()?);
    harness.key_press_modifiers(egui::Modifiers::ALT, egui::Key::ArrowLeft);
    harness.run();
    harness.key_press_modifiers(egui::Modifiers::ALT, egui::Key::ArrowLeft);
    harness.run();
    harness.get_by_label("Done: 09:00 Dentist").click();
    harness.run();
    assert!(!shows(&harness, "Done: 09:00 Dentist"));
    let notes = Notes::new(harness.state().store()).all()?;
    assert!(notes.is_empty(), "the Dentist went to the trash");
    Ok(())
}

#[test]
fn new_session_under_the_agendas_bar_opens_the_new_session_page_in_advanced() -> TestResult {
    let mut harness = harness("2026-10-25T11:00:00.000Z", "en")?;
    // After New Routine, inside the window (#246, obf-1279).
    let routine = harness.get_by_label("New Routine").rect();
    let session = harness.get_by_label("New Session").rect();
    assert!(routine.right() <= session.left(), "{routine:?} {session:?}");
    assert!((routine.center().y - session.center().y).abs() < 1.0);
    assert!(session.right() <= 1280.0 - 8.0, "{session:?}");
    harness.get_by_label("New Session").click();
    harness.run();
    let editor = harness.state().routine_editor().ok_or("the editor")?;
    assert!(editor.session().is_some());
    Ok(())
}

#[test]
fn the_agendas_buttons_have_no_new_session_in_simple() -> TestResult {
    let store = store("2026-10-25T11:00:00.000Z")?;
    PersonSettings::new(&store).set_advanced(false)?;
    let harness = window(store, "en");
    assert!(shows(&harness, "New Routine"));
    assert!(!shows(&harness, "New Session"));
    Ok(())
}

#[test]
fn settings_switch_simple_or_advanced_for_the_person() -> TestResult {
    let mut harness = window(dentist_store("2026-11-02T11:00:00.000Z")?, "en");
    harness.get_by_label("Edit").click();
    harness.run();
    harness.get_by_label("Settings… Ctrl+,").click();
    harness.run();
    // On the Settings' page Help (obf-1284).
    match harness.get_all_by_label("Help").last() {
        Some(row) => row.click(),
        None => panic!("no Help"),
    }
    harness.run();
    // Never chosen: Advanced, so nothing is hidden (#197).
    assert!(radio(&harness, "Advanced").accesskit_node().toggled() == Some(Toggled::True));
    // The quick note is the same in both (#352): no switch of its own.
    assert!(!shows(&harness, "Format bar"));
    radio(&harness, "Simple").click_accesskit();
    harness.run();
    assert!(!PersonSettings::new(harness.state().store()).advanced()?);
    assert!(radio(&harness, "Simple").accesskit_node().toggled() == Some(Toggled::True));
    assert!(!shows(&harness, "Format bar"));
    radio(&harness, "Advanced").click_accesskit();
    harness.run();
    assert!(PersonSettings::new(harness.state().store()).advanced()?);
    Ok(())
}

#[test]
fn with_checked_items_hidden_a_done_occurrence_leaves_the_agenda() -> TestResult {
    let mut harness = window(dentist_store("2026-10-28T11:00:00.000Z")?, "en");
    // Its day folded at first (obf-1305).
    unfold(&mut harness, "Monday, 2 Nov · 1");
    // Off, as by default: checked off, it strikes through and stays.
    harness.get_by_label("Done: 09:00 Dentist").click();
    harness.run();
    assert!(shows(&harness, "Done: 09:00 Dentist"));
    // Switched on in the settings, for this computer only (#217).
    harness.get_by_label("Edit").click();
    harness.run();
    harness.get_by_label("Settings… Ctrl+,").click();
    harness.run();
    // On the Settings' page Agenda and alarms (obf-1284).
    match harness.get_all_by_label("Agenda and alarms").last() {
        Some(row) => row.click(),
        None => panic!("no Agenda and alarms"),
    }
    harness.run();
    assert!(shows(&harness, "Agenda"));
    // Below the other cards, out of the dialog's view.
    harness
        .get_by_label("Hide what's checked on the Agenda")
        .click_accesskit();
    harness.run();
    assert!(DeviceSettings::new(harness.state().store()).agenda_hides_checked()?);
    harness.key_press_modifiers(egui::Modifiers::ALT, egui::Key::ArrowLeft);
    harness.run();
    harness.key_press_modifiers(egui::Modifiers::ALT, egui::Key::ArrowLeft);
    harness.run();
    assert_eq!(harness.state().page(), None);
    assert!(!shows(&harness, "Done: 09:00 Dentist"));
    // Its day says nothing is planned, as tomorrow; the others are folded.
    assert_eq!(harness.query_all_by_label("Nothing planned").count(), 2);
    Ok(())
}

/// Whether the box labelled `label` shows ticked.
fn ticked(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.get_by_label(label).accesskit_node().toggled() == Some(Toggled::True)
}

#[test]
fn a_box_ticks_in_the_frame_of_its_click_and_is_saved_in_the_next() -> TestResult {
    // A tick shows at once (#338): drawn ticked in the frame clicked, the
    // save at the start of the next one.
    let mut harness = window(dentist_store("2026-10-28T11:00:00.000Z")?, "en");
    // Its day folded at first (obf-1305).
    unfold(&mut harness, "Monday, 2 Nov · 1");
    let dentist = "Done: 09:00 Dentist";
    let done = |harness: &Harness<'_, App>| -> Result<bool, Box<dyn std::error::Error>> {
        let routines = Routines::new(harness.state().store());
        let reminder = routines.all()?.into_iter().next().ok_or("the Reminder")?;
        Ok(reminder.done_at(&at(Day::new(2026, 11, 2), 9)).is_some())
    };
    assert!(!ticked(&harness, dentist));
    harness.get_by_label(dentist).click();
    harness.step();
    assert!(ticked(&harness, dentist));
    assert!(!done(&harness)?, "saved only in the next frame");
    harness.run();
    assert!(done(&harness)?);
    assert!(ticked(&harness, dentist));
    Ok(())
}

#[test]
fn a_tick_whose_save_fails_shows_as_stored_again_and_says_so() -> TestResult {
    let mut harness = window(dentist_store("2026-10-28T11:00:00.000Z")?, "en");
    // Its day folded at first (obf-1305).
    unfold(&mut harness, "Monday, 2 Nov · 1");
    let dentist = "Done: 09:00 Dentist";
    harness.get_by_label(dentist).click();
    harness.step();
    assert!(ticked(&harness, dentist));
    // The Reminder goes meanwhile, as a sync can take it.
    let id = {
        let routines = Routines::new(harness.state().store());
        let reminder = routines.all()?.into_iter().next().ok_or("the Reminder")?;
        routines.trash(&reminder.id)?;
        reminder.id
    };
    harness.run();
    let key = oldbrainfix_gui::tick_saves::occurrence_key(&id, &at(Day::new(2026, 11, 2), 9));
    assert!(oldbrainfix_gui::tick_saves::waiting(&harness.ctx, &key).is_none());
    assert!(shows(&harness, "That did not work."));
    Ok(())
}

#[test]
fn two_quick_clicks_on_a_box_end_as_the_second_left_it() -> TestResult {
    let mut harness = window(dentist_store("2026-10-28T11:00:00.000Z")?, "en");
    // Its day folded at first (obf-1305).
    unfold(&mut harness, "Monday, 2 Nov · 1");
    let dentist = "Done: 09:00 Dentist";
    harness.get_by_label(dentist).click();
    harness.step();
    assert!(ticked(&harness, dentist));
    harness.get_by_label(dentist).click();
    harness.step();
    assert!(!ticked(&harness, dentist));
    harness.run();
    assert!(!ticked(&harness, dentist));
    let routines = Routines::new(harness.state().store());
    let reminder = routines.all()?.into_iter().next().ok_or("the Reminder")?;
    assert!(reminder.done_at(&at(Day::new(2026, 11, 2), 9)).is_none());
    Ok(())
}
