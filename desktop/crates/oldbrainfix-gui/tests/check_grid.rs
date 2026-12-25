//! A Check field's grid (obf-1375): in place of its chart, whatever the
//! Tally's bar length, its detailed card shows the last three weeks, a
//! row per week from the First day of the week, this week the last; a
//! day ticked shows one X however often, read as "Fri, Feb 27: ticked";
//! today is outlined and read as "Today, …"; the days still to come are
//! empty and read as their date alone. The compact card shows the same
//! grid under the field's counts line, under a line of its name alone,
//! with no total of a bar; the Note dialog's setup shows the bar length
//! only while a number field reads it.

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
use oldbrainfix_core::{
    FirstDay, Notes, OwnProfile, PersonSettings, Places, SigningKey, Store, Tallies, TallyPeriod,
};
use oldbrainfix_gui::app::open_note_groups;
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

fn berlin(utc: DateTime<Utc>) -> NaiveDateTime {
    utc.with_timezone(&chrono_tz::Europe::Berlin).naive_local()
}

/// A store on a clock that moves a second per read from Monday
/// 2026-03-02 noon, with the Tally "Met with Anna" of the one Check
/// field "Met": the store, the Tally's Note and the field.
fn device() -> Result<(Arc<Store>, String, String), Box<dyn std::error::Error>> {
    let start = DateTime::parse_from_rfc3339("2026-03-02T11:00:00Z")?.with_timezone(&Utc);
    let ticks = Arc::new(AtomicI64::new(0));
    let clock = Box::new(move || start + Duration::seconds(ticks.fetch_add(1, Ordering::SeqCst)));
    let store = Store::in_memory(clock, || Ok(SigningKey::from_seed([6; 32])))?;
    OwnProfile::new(&store).apply_defaults("Desk", None)?;
    let friends = Places::new(&store).add_area("Friends")?.id;
    let note = Notes::new(&store).capture("Met with Anna", Some(&friends), None)?;
    let field = Tallies::new(&store).add_check(&note.id, "Met", None)?;
    Ok((Arc::new(store), note.id, field))
}

/// Ticks `field` of the Tally of `note` in an entry `days` days before
/// now, after it for a negative `days`.
fn tick(store: &Store, (note, field): (&str, &str), days: i64) -> TestResult {
    let ticked = BTreeMap::from([(field.to_string(), 1.0)]);
    let at = store.now() - Duration::days(days);
    Tallies::new(store).add(note, &ticked, "", Some(at))?;
    Ok(())
}

/// The window over `store` in English on Berlin's clock, in Germany,
/// whose weeks start on Monday, with every Note's detailed card.
fn window(store: &Arc<Store>) -> Harness<'static, App> {
    window_on(store, None)
}

/// [`window`] with the Note `note` open in its dialog, its group This
/// Note open.
fn window_on(store: &Arc<Store>, note: Option<&str>) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), "en");
    app.set_wall_clock(Arc::new(berlin));
    app.set_region(Some("DE"));
    app.select(Selection::All);
    if let Some(note) = note {
        open_note_groups(store).unwrap();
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

/// How many widgets are labelled `label`.
fn count(harness: &Harness<'_, App>, label: &str) -> usize {
    harness.query_all_by_label(label).count()
}

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    count(harness, label) > 0
}

/// How many days of the grid show an X.
fn ticked_days(harness: &Harness<'_, App>) -> usize {
    harness.query_all_by_label_contains(": ticked").count()
}

/// The top left corner of the day labelled `label`.
fn at(harness: &Harness<'_, App>, label: &str) -> egui::Pos2 {
    harness.get_by_label(label).rect().min
}

#[test]
fn a_check_field_shows_an_x_on_the_days_it_was_ticked_only() -> TestResult {
    let (store, note, field) = device()?;
    // Friday the 27th of February and Tuesday the 17th.
    tick(&store, (&note, &field), 3)?;
    tick(&store, (&note, &field), 13)?;
    let harness = window(&store);
    assert!(shows(&harness, "Fri, Feb 27: ticked"));
    assert!(shows(&harness, "Tue, Feb 17: ticked"));
    assert_eq!(ticked_days(&harness), 2);
    assert!(shows(&harness, "Sat, Feb 28: not ticked"));
    assert!(shows(&harness, "Today, Mon, Mar 2: not ticked"));
    // Its chart is gone, the counts line stays above the grid.
    assert!(
        harness
            .query_all_by_label_contains("Chart of Met")
            .next()
            .is_none()
    );
    assert!(shows(&harness, "Last: 3 days ago"));
    let counts = harness.get_by_label("This week 0 · this month 0 · this year 2");
    assert!(counts.rect().max.y <= at(&harness, "Tue, Feb 17: ticked").y);
    Ok(())
}

#[test]
fn a_day_ticked_twice_shows_one_x() -> TestResult {
    let (store, note, field) = device()?;
    tick(&store, (&note, &field), 3)?;
    tick(&store, (&note, &field), 3)?;
    let harness = window(&store);
    assert_eq!(count(&harness, "Fri, Feb 27: ticked"), 1);
    assert_eq!(ticked_days(&harness), 1);
    // The counts line counts both, in February.
    assert!(shows(&harness, "This week 0 · this month 0 · this year 2"));
    Ok(())
}

#[test]
fn the_grid_shows_three_weeks_from_the_first_day_of_the_week() -> TestResult {
    let (store, note, field) = device()?;
    // Sunday the 1st of March.
    tick(&store, (&note, &field), 1)?;
    // In Germany weeks start on Monday: from Monday the 16th of February
    // to Sunday the 8th of March, the Sunday the 1st ending the middle
    // row, above today.
    let monday = window(&store);
    assert!(shows(&monday, "Mon, Feb 16: not ticked"));
    assert!(shows(&monday, "Sun, Mar 8"));
    assert!(!shows(&monday, "Sun, Feb 15: not ticked"));
    let (sunday, today) = (
        at(&monday, "Sun, Mar 1: ticked"),
        at(&monday, "Today, Mon, Mar 2: not ticked"),
    );
    assert!(sunday.y < today.y && sunday.x > today.x);
    // From Sunday: Sunday the 15th to Saturday the 7th, the Sunday the
    // 1st opening the last row, before today.
    PersonSettings::new(&store).set_first_day(FirstDay::Sunday)?;
    let sunday_first = window(&store);
    assert!(shows(&sunday_first, "Sun, Feb 15: not ticked"));
    assert!(shows(&sunday_first, "Sat, Mar 7"));
    assert!(!shows(&sunday_first, "Sun, Mar 8"));
    let (sunday, today) = (
        at(&sunday_first, "Sun, Mar 1: ticked"),
        at(&sunday_first, "Today, Mon, Mar 2: not ticked"),
    );
    assert!((sunday.y - today.y).abs() < 1.0 && sunday.x < today.x);
    Ok(())
}

#[test]
fn the_days_still_to_come_stay_empty_and_today_is_marked() -> TestResult {
    let (store, note, field) = device()?;
    // Today and, set ahead, Wednesday the 4th.
    tick(&store, (&note, &field), 0)?;
    tick(&store, (&note, &field), -2)?;
    let harness = window(&store);
    assert!(shows(&harness, "Today, Mon, Mar 2: ticked"));
    assert!(!shows(&harness, "Mon, Mar 2: ticked"));
    // Read as their dates alone, without an X.
    for day in ["Tue, Mar 3", "Wed, Mar 4", "Sun, Mar 8"] {
        assert!(shows(&harness, day), "{day}");
    }
    assert!(
        harness
            .query_all_by_label_contains("Mar 4:")
            .next()
            .is_none()
    );
    assert_eq!(ticked_days(&harness), 1);
    Ok(())
}

#[test]
fn the_grid_stays_for_every_bar_length() -> TestResult {
    let (store, note, field) = device()?;
    tick(&store, (&note, &field), 3)?;
    for bar in [
        TallyPeriod::Day,
        TallyPeriod::Week,
        TallyPeriod::Month,
        TallyPeriod::Year,
    ] {
        Tallies::new(&store).set_bar(&note, bar)?;
        let harness = window(&store);
        assert!(shows(&harness, "Fri, Feb 27: ticked"), "{bar:?}");
        assert!(shows(&harness, "Today, Mon, Mar 2: not ticked"), "{bar:?}");
        assert!(
            harness
                .query_all_by_label_contains("Chart of")
                .next()
                .is_none(),
            "{bar:?}"
        );
    }
    Ok(())
}

#[test]
fn the_compact_card_shows_the_grid_under_the_counts_line() -> TestResult {
    let (store, note, field) = device()?;
    tick(&store, (&note, &field), 3)?;
    tick(&store, (&note, &field), 3)?;
    tick(&store, (&note, &field), 0)?;
    store.set_local_setting("compactNotes:allNotes", "true")?;
    let harness = window(&store);
    // Not the detailed card: its entries are not listed.
    assert!(!shows(&harness, "Add entry"));
    assert_eq!(count(&harness, "Fri, Feb 27: ticked"), 1);
    assert_eq!(count(&harness, "Today, Mon, Mar 2: ticked"), 1);
    assert_eq!(ticked_days(&harness), 2);
    assert!(shows(&harness, "Sun, Mar 8"));
    let counts = harness.get_by_label("This week 1 · this month 1 · this year 3");
    assert!(counts.rect().max.y <= at(&harness, "Mon, Feb 16: not ticked").y);
    Ok(())
}

#[test]
fn a_tally_of_a_check_field_alone_shows_its_name_and_no_bar_length() -> TestResult {
    let (store, note, field) = device()?;
    tick(&store, (&note, &field), 0)?;
    tick(&store, (&note, &field), 3)?;
    store.set_local_setting("compactNotes:allNotes", "true")?;
    let harness = window(&store);
    // Its name alone above its counts and grid, no total of today's bar.
    assert!(shows(&harness, "Met"));
    assert!(!shows(&harness, "Met 1"));
    assert!(!shows(&harness, "Met 0"));
    let name = harness.get_by_label("Met");
    let counts = harness.get_by_label("This week 1 · this month 1 · this year 2");
    assert!(name.rect().max.y <= counts.rect().min.y);
    assert!(shows(&harness, "Last: today"));
    assert_eq!(count(&harness, "Today, Mon, Mar 2: ticked"), 1);
    // Its setup has no bar length, its number of sets stays; the
    // stored length is kept.
    Tallies::new(&store).set_bar(&note, TallyPeriod::Week)?;
    let dialog = window_on(&store, Some(&note));
    assert!(shows(&dialog, "Sets: 1"));
    assert!(
        dialog
            .query_all_by_label_contains("One bar per")
            .next()
            .is_none()
    );
    let tally = Tallies::new(&store).by_note(&note)?.ok_or("a Tally")?;
    assert_eq!(tally.bar, TallyPeriod::Week);
    Ok(())
}

#[test]
fn a_number_field_beside_a_check_field_keeps_its_total_and_the_bar_length() -> TestResult {
    let (store, note, field) = device()?;
    let tallies = Tallies::new(&store);
    let reps = tallies.add_field(&note, "Reps", "", None, None)?;
    let values = BTreeMap::from([(field.clone(), 1.0), (reps, 10.0)]);
    tallies.add(&note, &values, "", None)?;
    store.set_local_setting("compactNotes:allNotes", "true")?;
    let harness = window(&store);
    assert!(shows(&harness, "Reps 10"));
    assert!(shows(&harness, "Met"));
    assert!(!shows(&harness, "Met 1"));
    assert_eq!(count(&harness, "Today, Mon, Mar 2: ticked"), 1);
    let dialog = window_on(&store, Some(&note));
    assert!(shows(&dialog, "One bar per: Day"));
    assert!(shows(&dialog, "Sets: 1"));
    Ok(())
}
