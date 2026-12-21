//! The First day of the week (obf-1376): Settings ▸ Look chooses it for
//! all of the person's Devices, under the date format; left to the
//! region, the region the system reports decides. The Month calendar's
//! weeks start on it. Driven headless by egui_kittest on a European wall
//! clock.

#![allow(clippy::arithmetic_side_effects)]
use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, NaiveDateTime, Utc};
use egui::accesskit::Role;
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::person_settings::keys;
use oldbrainfix_core::{FirstDay, PersonSettings, SigningKey, Store, parse_time};
use oldbrainfix_gui::settings_search::SettingsGroup;
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

fn berlin(utc: DateTime<Utc>) -> NaiveDateTime {
    utc.with_timezone(&chrono_tz::Europe::Berlin).naive_local()
}

/// Wednesday, 28 October 2026, noon in Europe.
const NOW: &str = "2026-10-28T11:00:00.000Z";

/// A store on a clock that moves a second per read from [`NOW`], so
/// what was written later wins.
fn store() -> Result<Arc<Store>, Box<dyn std::error::Error>> {
    let start = parse_time(NOW)?;
    let ticks = AtomicI64::new(0);
    let clock = move || start + Duration::seconds(ticks.fetch_add(1, Ordering::SeqCst));
    let store = Store::in_memory(Box::new(clock), || Ok(SigningKey::from_seed([9; 32])))?;
    Ok(Arc::new(store))
}

/// The window over `store` in `locale`, its system's region `region`,
/// showing `selection`.
fn window(
    store: &Arc<Store>,
    (locale, region): (&str, Option<&str>),
    selection: Selection,
) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), locale);
    app.set_wall_clock(Arc::new(berlin));
    app.set_region(region);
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

/// The left edge of the button labelled exactly `label`.
fn left(harness: &Harness<'_, App>, label: &str) -> Result<f32, String> {
    let wanted = label.to_string();
    harness
        .query_all_by(move |n| n.role() == Role::Button && n.label().as_deref() == Some(&*wanted))
        .next()
        .map(|n| n.rect().left())
        .ok_or_else(|| format!("{label:?}"))
}

#[test]
fn settings_look_chooses_the_first_day_of_the_week_for_the_person() -> TestResult {
    let store = store()?;
    let mut app = App::new(store.clone(), "en");
    app.set_region(Some("DE"));
    app.open_settings(SettingsGroup::Look);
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
    assert!(harness.query_by_label("First day of the week").is_some());
    // The region's day is named: Monday in Germany.
    assert!(
        harness
            .query_by_label("As this computer's region: Monday")
            .is_some()
    );
    harness.get_by_label("Saturday").click();
    harness.run();
    assert_eq!(PersonSettings::new(&store).first_day()?, FirstDay::Saturday);
    assert_eq!(
        store.current(keys::ENTITY, keys::FIRST_DAY)?.as_deref(),
        Some("saturday")
    );
    // Back to the region, the person's choice is cleared.
    harness
        .get_by_label("As this computer's region: Monday")
        .click();
    harness.run();
    assert_eq!(PersonSettings::new(&store).first_day()?, FirstDay::Region);
    assert_eq!(store.current(keys::ENTITY, keys::FIRST_DAY)?, None);
    Ok(())
}

#[test]
fn the_month_calendar_starts_its_weeks_on_the_first_day_of_the_week() -> TestResult {
    let store = store()?;
    // Germany's weeks start on Monday: Sunday the 4th ends the first
    // week, Monday the 5th starts the second, at the left.
    let harness = window(&store, ("en", Some("DE")), Selection::Month);
    assert!(left(&harness, "Monday, 5 Oct")? < left(&harness, "Sunday, 4 Oct")?);
    // Chosen Sunday, Sunday the 4th starts the second week instead, in
    // Germany too.
    PersonSettings::new(&store).set_first_day(FirstDay::Sunday)?;
    let harness = window(&store, ("en", Some("DE")), Selection::Month);
    assert!(left(&harness, "Sunday, 4 Oct")? < left(&harness, "Monday, 5 Oct")?);
    // Without a region the language decides: Sunday in English.
    let harness = window(&store, ("en", None), Selection::Month);
    assert!(left(&harness, "Sunday, 4 Oct")? < left(&harness, "Monday, 5 Oct")?);
    // Back to the region, and without one in German: Monday again.
    PersonSettings::new(&store).set_first_day(FirstDay::Region)?;
    let harness = window(&store, ("de", None), Selection::Month);
    assert!(left(&harness, "Montag, 5. Okt.")? < left(&harness, "Sonntag, 4. Okt.")?);
    Ok(())
}
