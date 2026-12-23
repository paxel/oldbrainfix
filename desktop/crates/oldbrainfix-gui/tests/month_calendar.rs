//! The month calendar, a page of the sidebar: its days marked where a
//! Reminder or a Routine due once a week or rarer lies, never for a
//! daily one; a click on a day lists it as the Agenda does, and "+" opens
//! the Routine editor on a new Reminder that day. Driven headless by
//! egui_kittest on a European wall clock.

use std::sync::Arc;

use chrono::{DateTime, NaiveDateTime, Utc};
use egui::accesskit::Role;
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::schedule::RepeatKind;
use oldbrainfix_core::{
    ClockTime, Day, Notes, Occurrence, Recurrence, Routines, Schedule, SessionRule, Sessions,
    SigningKey, Store, Tallies, parse_time,
};
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

fn berlin(utc: DateTime<Utc>) -> NaiveDateTime {
    utc.with_timezone(&chrono_tz::Europe::Berlin).naive_local()
}

/// Wednesday, 28 October 2026, noon in Europe.
const NOW: &str = "2026-10-28T11:00:00.000Z";

fn schedule(start: Day, time: Option<(u32, u32)>, rule: Option<&str>) -> Result<Schedule, String> {
    let times: Vec<ClockTime> = time
        .and_then(|(h, m)| ClockTime::new(h, m))
        .into_iter()
        .collect();
    let rule = match rule {
        Some(rule) => Some(Recurrence::parse(rule).map_err(|e| format!("{e:?}"))?),
        None => None,
    };
    Schedule::new(start, &times, rule).ok_or_else(|| "a schedule".to_string())
}

/// A daily Routine, a weekly one on Wednesdays and a Reminder tomorrow.
fn store() -> Result<Store, Box<dyn std::error::Error>> {
    let now = parse_time(NOW)?;
    let store = Store::in_memory(Box::new(move || now), || Ok(SigningKey::from_seed([9; 32])))?;
    let routines = Routines::new(&store);
    let daily = schedule(Day::new(2026, 10, 1), Some((8, 0)), Some("FREQ=DAILY"))?;
    routines.create("Water the plants", &daily)?;
    let course = schedule(Day::new(2026, 10, 7), Some((18, 0)), Some("FREQ=WEEKLY"))?;
    routines.create("Course", &course)?;
    let dentist = schedule(Day::new(2026, 10, 29), Some((9, 0)), None)?;
    routines.create("Dentist", &dentist)?;
    Ok(store)
}

fn window(mut app: App) -> Harness<'static, App> {
    app.set_wall_clock(Arc::new(berlin));
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 1600.0))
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
    harness.query_all_by_label_contains(label).next().is_some()
}

/// The button labelled exactly `label`.
fn button<'a>(harness: &'a Harness<'_, App>, label: &str) -> Option<egui_kittest::Node<'a>> {
    let label = label.to_string();
    harness
        .query_all_by(move |n| n.role() == Role::Button && n.label().as_deref() == Some(&*label))
        .next()
}

fn on_month() -> Result<Harness<'static, App>, Box<dyn std::error::Error>> {
    let mut app = App::new(store()?, "en");
    app.select(Selection::Month);
    Ok(window(app))
}

#[test]
fn the_sidebar_opens_the_month_calendar() -> TestResult {
    let mut harness = window(App::new(store()?, "en"));
    button(&harness, "Month calendar")
        .ok_or("the sidebar's Month calendar")?
        .click();
    harness.run();
    assert_eq!(*harness.state().selection(), Selection::Month);
    assert!(shows(&harness, "October 2026"));
    Ok(())
}

#[test]
fn a_day_is_marked_for_a_weekly_routine_or_a_reminder_never_for_a_daily_one() -> TestResult {
    let harness = on_month()?;
    for marked in ["Wednesday, 7 Oct", "Wednesday, 28 Oct", "Thursday, 29 Oct"] {
        let label = format!("{marked}, something planned");
        assert!(button(&harness, &label).is_some(), "{label}");
    }
    // Water the plants every day marks nothing.
    for plain in ["Thursday, 1 Oct", "Tuesday, 27 Oct", "Friday, 30 Oct"] {
        assert!(button(&harness, plain).is_some(), "{plain}");
    }
    // Today shows under the grid, without the daily one.
    assert!(shows(&harness, "Course"));
    assert!(!shows(&harness, "Water the plants"));
    Ok(())
}

#[test]
fn a_paused_routine_marks_no_day_of_its_pause() -> TestResult {
    // obf-1378, as on the Agenda: Course paused this noon, before
    // tonight's.
    let store = store()?;
    let routines = Routines::new(&store);
    let mut course = None;
    for r in routines.all()? {
        if routines.note(&r)?.is_some_and(|n| n.text == "Course") {
            course = Some(r.id);
        }
    }
    routines.pause(&course.ok_or("Course")?, None, &berlin)?;
    let mut app = App::new(store, "en");
    app.select(Selection::Month);
    let harness = window(app);
    assert!(button(&harness, "Wednesday, 7 Oct, something planned").is_some());
    assert!(button(&harness, "Wednesday, 28 Oct").is_some());
    assert!(!shows(&harness, "Course"));
    Ok(())
}

#[test]
fn a_click_on_a_day_lists_it_as_the_agenda_does() -> TestResult {
    let mut harness = on_month()?;
    button(&harness, "Thursday, 29 Oct, something planned")
        .ok_or("the 29th")?
        .click();
    harness.run();
    assert!(shows(&harness, "Dentist"));
    assert!(!shows(&harness, "Course"));
    assert!(!shows(&harness, "Water the plants"));
    button(&harness, "Friday, 30 Oct")
        .ok_or("the 30th")?
        .click();
    harness.run();
    assert!(shows(&harness, "Nothing planned"));
    Ok(())
}

#[test]
fn plus_opens_the_editor_on_a_new_reminder_that_day() -> TestResult {
    let mut harness = on_month()?;
    button(&harness, "Friday, 30 Oct")
        .ok_or("the 30th")?
        .click();
    harness.run();
    assert!(harness.state().routine_editor().is_none());
    button(&harness, "New Routine or Reminder")
        .ok_or("the day's +")?
        .click();
    harness.run();
    let editor = harness.state().routine_editor().ok_or("the editor")?;
    assert_eq!(editor.start, Day::new(2026, 10, 30));
    assert_eq!(editor.kind, RepeatKind::Once);
    assert!(!editor.offers_quick());
    Ok(())
}

#[test]
fn the_arrows_go_to_the_next_and_the_previous_month() -> TestResult {
    let mut harness = on_month()?;
    button(&harness, "Next month").ok_or("next")?.click();
    harness.run();
    assert!(shows(&harness, "November 2026"));
    assert!(button(&harness, "Wednesday, 4 Nov, something planned").is_some());
    button(&harness, "Previous month")
        .ok_or("previous")?
        .click();
    harness.run();
    button(&harness, "Previous month")
        .ok_or("previous")?
        .click();
    harness.run();
    assert!(shows(&harness, "September 2026"));
    Ok(())
}

#[test]
fn a_weekly_sessions_box_only_shows_done() -> TestResult {
    let store = store()?;
    let push = Notes::new(&store).capture("Push-ups", None, None)?.id;
    Tallies::new(&store).add_field(&push, "Times", "times", Some(20.0), None)?;
    let weekly = schedule(Day::new(2026, 10, 1), None, Some("FREQ=WEEKLY"))?;
    let sport = Sessions::new(&store).create("Sport", &weekly, &[push], 1, SessionRule::Rolling)?;
    let mut app = App::new(store, "en");
    app.select(Selection::Month);
    let mut harness = window(app);
    // Thursdays from the 1st.
    button(&harness, "Thursday, 29 Oct, something planned")
        .ok_or("the 29th")?
        .click();
    harness.run();
    assert!(shows(&harness, "Sport"));
    let label = harness
        .query_all_by(|n| {
            n.label()
                .is_some_and(|l| l.starts_with("Done: ") && l.contains("Sport"))
        })
        .next()
        .ok_or("its box")?;
    label.click();
    harness.run();
    let routine = Routines::new(harness.state().store())
        .all()?
        .into_iter()
        .find(|r| r.id == sport.id())
        .ok_or("the Session's Routine")?;
    let thursday = Occurrence::new(Day::new(2026, 10, 29), None);
    assert!(routine.done_at(&thursday).is_none());
    Ok(())
}
