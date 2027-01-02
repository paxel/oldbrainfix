//! Pictograms driven headless (obf-1422): the switch in Settings ▸ Look
//! shows every button and menu entry as a large symbol with its words
//! under it, at once and after a restart, and no button in the sources
//! goes without a symbol.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing
)]

use std::sync::Arc;

use egui::accesskit::Role;
use egui_kittest::Harness;
use egui_kittest::kittest::{NodeT, Queryable};
use oldbrainfix_core::{DeviceSettings, Notes, Places, SigningKey, Store};
use oldbrainfix_gui::window_sizes::MIN_WINDOW;
use oldbrainfix_gui::{App, Selection, pictograms};

type TestResult = Result<(), Box<dyn std::error::Error>>;

fn store() -> Result<Arc<Store>, Box<dyn std::error::Error>> {
    let store = Store::in_memory(Box::new(chrono::Utc::now), || {
        Ok(SigningKey::from_seed([7; 32]))
    })?;
    Ok(Arc::new(store))
}

fn window(store: &Arc<Store>, language: &str, size: egui::Vec2) -> Harness<'static, App> {
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(size)
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            App::new(store.clone(), language),
        );
    harness.run();
    harness
}

/// The button `label`, by where it stands.
fn button(harness: &Harness<'_, App>, label: &str) -> egui::Rect {
    harness
        .query_all_by_label(label)
        .filter(|n| n.accesskit_node().role() == Role::Button)
        .map(|n| n.rect())
        .next()
        .unwrap_or_else(|| panic!("no button {label}"))
}

#[test]
fn the_switch_in_the_look_settings_shows_pictograms_at_once_and_keeps_them() -> TestResult {
    let store = store()?;
    let mut harness = window(&store, "en", egui::vec2(1280.0, 1400.0));
    assert!(button(&harness, "Edit").height() < 40.0, "words alone");
    harness.get_by_label("Edit").click();
    harness.run();
    harness.get_by_label("Settings… Ctrl+,").click();
    harness.run();
    harness.get_all_by_label("Look").last().unwrap().click();
    harness.run();
    harness.get_by_label("Pictograms").click();
    harness.run();
    assert!(DeviceSettings::new(&store).pictograms()?);
    let edit = button(&harness, "Edit");
    assert!(edit.height() > 44.0, "a symbol over its words: {edit:?}");

    let harness = window(&store, "en", egui::vec2(1280.0, 900.0));
    assert!(pictograms::on(&harness.ctx));
    assert!(button(&harness, "Edit").height() > 44.0);
    Ok(())
}

#[test]
fn a_menu_opens_from_its_pictogram_and_its_entries_work() -> TestResult {
    let store = store()?;
    DeviceSettings::new(&store).set_pictograms(true)?;
    let mut harness = window(&store, "en", egui::vec2(1280.0, 1000.0));
    harness.get_by_label("Help").click();
    harness.run();
    let about = harness.state().t().about_title().to_string();
    let entry = button(&harness, &about);
    assert!(entry.height() > 44.0, "{entry:?}");
    harness.get_by_role_and_label(Role::Button, &about).click();
    harness.run();
    let licences = harness.state().t().open_source_licenses().to_string();
    assert!(harness.query_all_by_label(&licences).next().is_some());
    Ok(())
}

#[test]
fn the_smallest_window_holds_its_pictograms_in_german() -> TestResult {
    let store = store()?;
    DeviceSettings::new(&store).set_pictograms(true)?;
    let area = Places::new(&store).add_area("Haushalt")?;
    Notes::new(&store).capture("Der Wasserhahn tropft", Some(&area.id), None)?;
    let mut harness = window(&store, "de", MIN_WINDOW);
    for selection in [
        Selection::Dashboard,
        Selection::Agenda,
        Selection::Place(area.id.clone()),
        Selection::All,
    ] {
        harness.state_mut().select(selection.clone());
        // A row wider than its pane would push the pane wider each frame.
        harness.run_steps(30);
        let inside = harness.ctx.content_rect().expand(1.0);
        for node in harness.query_all_by_role(Role::Button) {
            let rect = node.rect();
            assert!(
                rect.right() <= inside.right(),
                "{selection:?}: {:?} at {rect:?}",
                node.accesskit_node().label()
            );
        }
    }
    Ok(())
}

#[test]
fn the_search_is_emptied_by_a_pictogram_with_its_words() -> TestResult {
    let store = store()?;
    DeviceSettings::new(&store).set_pictograms(true)?;
    Notes::new(&store).capture("The tap drips", None, None)?;
    let mut harness = window(&store, "en", egui::vec2(1280.0, 900.0));
    harness.state_mut().select(Selection::All);
    harness.run();
    let clear = harness.state().t().clear_search().to_string();
    assert!(harness.query_by_label(&clear).is_none(), "nothing typed");
    let field = harness.get_by_role(Role::TextInput).rect();
    harness.get_by_role(Role::TextInput).click();
    harness.run();
    harness.get_by_role(Role::TextInput).type_text("tap");
    harness.run();
    let typed = harness.get_by_role(Role::TextInput).rect();
    assert_eq!(field, typed, "nothing moves as it fills");
    let cross = button(&harness, &clear);
    assert!(cross.height() > 40.0, "{cross:?}");
    harness.get_by_role_and_label(Role::Button, &clear).click();
    harness.run();
    assert!(harness.query_by_label(&clear).is_none());
    Ok(())
}

/// What draws a button of its own on purpose: no action, or one that asks
/// for its pictogram itself.
const OWN: [(&str, &str); 7] = [
    ("app.rs", "asked).frame(false)"),
    ("capture_choices.rs", "atoms"),
    ("fold.rs", "\"\").frame(false)"),
    ("login_view.rs", "digits).frame(false)"),
    ("login_view.rs", "background_color(ground)"),
    ("media_view.rs", ".size(18.0)"),
    ("text_images.rs", "words)"),
];

#[test]
fn no_button_in_the_sources_goes_without_a_symbol() -> TestResult {
    let mut bare = Vec::new();
    for file in std::fs::read_dir(concat!(env!("CARGO_MANIFEST_DIR"), "/src"))? {
        let path = file?.path();
        let Some(name) = path.file_name().and_then(|n| n.to_str()) else {
            continue;
        };
        if !name.ends_with(".rs") || ["pictograms.rs", "alt_keys.rs"].contains(&name) {
            continue;
        }
        let source = std::fs::read_to_string(&path)?;
        let lines: Vec<&str> = source.lines().collect();
        for (at, line) in lines.iter().enumerate() {
            let code = line.trim_start();
            let draws = [
                "egui::Button::new(",
                " Button::new(",
                ".menu_button(",
                "ui.button(",
            ]
            .iter()
            .any(|call| code.contains(call));
            if code.starts_with("//") || !draws {
                continue;
            }
            let from = at.saturating_sub(7);
            let near = lines[from..lines.len().min(at + 10)].join("\n");
            let through = ["alt_keys::add", "alt_keys::button", "pictograms::"]
                .iter()
                .any(|call| near.contains(call));
            let own = OWN
                .iter()
                .any(|(file, of)| *file == name && near.contains(of));
            if !through && !own {
                bare.push(format!("{name}:{}: {code}", at + 1));
            }
        }
    }
    assert!(bare.is_empty(), "use alt_keys::add: {bare:#?}");
    Ok(())
}
