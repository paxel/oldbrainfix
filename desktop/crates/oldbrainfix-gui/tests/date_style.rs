//! The person's date format (obf-1328): Settings ▸ Look chooses it for
//! all of their Devices, and the window writes its dates so at once; left
//! to the region, as the region the system reports writes them
//! (obf-1377).

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing
)]

use std::sync::Arc;

use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::{DateStyle, PersonSettings, SigningKey, Store};
use oldbrainfix_gui::l10n::L10n;
use oldbrainfix_gui::settings_search::SettingsGroup;
use oldbrainfix_gui::{App, dates};

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// The window over `store` in English on Settings ▸ Look, its system's
/// region `region`.
fn look(store: &Arc<Store>, region: Option<&str>) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), "en");
    app.set_region(region);
    app.open_settings(SettingsGroup::Look);
    let mut harness = Harness::builder()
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

fn store() -> Result<Arc<Store>, Box<dyn std::error::Error>> {
    Ok(Arc::new(Store::in_memory(
        Box::new(chrono::Utc::now),
        || Ok(SigningKey::from_seed([7; 32])),
    )?))
}

#[test]
fn settings_look_chooses_the_date_format_for_the_person() -> TestResult {
    let store = store()?;
    let mut harness = look(&store, Some("US"));
    assert!(
        harness
            .query_by_label("As this computer's region: 12/15/2026")
            .is_some()
    );
    harness.get_by_label("2026-12-15").click();
    harness.run();
    assert_eq!(
        PersonSettings::new(&store).date_style()?,
        DateStyle::YearMonthDay
    );
    assert_eq!(dates::style(), DateStyle::YearMonthDay);
    // The day first with slashes is a choice of its own (obf-1377).
    harness.get_by_label("15/12/2026").click();
    harness.run();
    assert_eq!(
        PersonSettings::new(&store).date_style()?,
        DateStyle::DayMonthYearSlashed
    );
    assert_eq!(dates::style(), DateStyle::DayMonthYearSlashed);
    assert_eq!(dates::numeric(&L10n::new("en"), 2026, 3, 2), "02/03/2026");
    Ok(())
}

#[test]
fn english_in_germany_writes_dates_as_germany_does_until_another_format_is_chosen() -> TestResult {
    let store = store()?;
    let harness = look(&store, Some("DE"));
    // The first choice names the date as the region writes it.
    assert!(
        harness
            .query_by_label("As this computer's region: 15.12.2026")
            .is_some()
    );
    assert_eq!(PersonSettings::new(&store).date_style()?, DateStyle::Region);
    assert_eq!(dates::numeric(&L10n::new("en"), 2026, 12, 21), "21.12.2026");
    drop(harness);
    // English in Britain writes the day first with slashes (obf-1377).
    let harness = look(&store, Some("GB"));
    assert!(
        harness
            .query_by_label("As this computer's region: 15/12/2026")
            .is_some()
    );
    assert_eq!(dates::numeric(&L10n::new("en"), 2026, 3, 2), "02/03/2026");
    drop(harness);
    // Without a region of a form of the app's, the language decides.
    let harness = look(&store, Some("NL"));
    assert!(
        harness
            .query_by_label("As this computer's region: 12/15/2026")
            .is_some()
    );
    assert_eq!(dates::numeric(&L10n::new("en"), 2026, 3, 2), "3/2/2026");
    Ok(())
}
