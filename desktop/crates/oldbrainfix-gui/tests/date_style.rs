//! The person's date format (obf-1328): Settings ▸ Look chooses it for
//! all of their Devices, and the window writes its dates so at once.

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
use oldbrainfix_gui::settings_search::SettingsGroup;
use oldbrainfix_gui::{App, dates};

type TestResult = Result<(), Box<dyn std::error::Error>>;

#[test]
fn settings_look_chooses_the_date_format_for_the_person() -> TestResult {
    let store = Arc::new(Store::in_memory(Box::new(chrono::Utc::now), || {
        Ok(SigningKey::from_seed([7; 32]))
    })?);
    let mut app = App::new(store.clone(), "en");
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
    assert!(harness.query_by_label("As the language").is_some());
    harness.get_by_label("2026-12-15").click();
    harness.run();
    assert_eq!(
        PersonSettings::new(&store).date_style()?,
        DateStyle::YearMonthDay
    );
    assert_eq!(dates::style(), DateStyle::YearMonthDay);
    Ok(())
}
