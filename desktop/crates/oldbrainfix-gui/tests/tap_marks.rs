//! The green "!" of a click that does something (obf-1143, obf-1204),
//! driven headless by egui_kittest: a pointer click on a button of any
//! kind, a card, a menu's entry, a switch, a box or a choice shows it
//! above the pointer, over the Note dialog too, growing and fading out
//! over 0.9 s; a greyed button and a screen reader's click show none; an
//! action that ends more than half a second after its click shows a
//! second one there, green when it went, red when it failed; "Show
//! button taps" in Settings ▸ This computer switches it off, kept as the
//! phone keeps it.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing
)]

mod rail;
use oldbrainfix_gui::app::open_note_groups;
use std::sync::Arc;

use egui::Modifiers;
use egui::accesskit::Role;
use egui::epaint::{ClippedShape, Shape};
use egui_kittest::Harness;
use egui_kittest::kittest::{NodeT, Queryable};
use oldbrainfix_core::{Notes, OwnProfile, SigningKey, Store, parse_time};
use oldbrainfix_gui::design::{self, TAP_MARK_GREEN, TAP_MARKS_OFF};
use oldbrainfix_gui::settings_search::SettingsGroup;
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

fn store() -> Result<Arc<Store>, Box<dyn std::error::Error>> {
    let now = parse_time("2026-11-25T09:00:00.000Z")?;
    let store = Store::in_memory(Box::new(move || now), || Ok(SigningKey::from_seed([7; 32])))?;
    open_note_groups(&store)?;
    OwnProfile::new(&store).apply_defaults("Desk", None)?;
    Ok(Arc::new(store))
}

fn window(store: &Arc<Store>, selection: Selection) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), "en");
    app.set_region(Some("DE"));
    app.select(selection);
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 900.0))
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

/// Each "!" drawn this frame: where its middle is, how high it is and
/// its colour, and its place among all shapes drawn.
fn marks<S>(harness: &Harness<'_, S>) -> Vec<(egui::Pos2, f32, egui::Color32, usize)> {
    let shapes: &[ClippedShape] = &harness.output().shapes;
    shapes
        .iter()
        .enumerate()
        .filter_map(|(at, clipped)| match &clipped.shape {
            Shape::Text(text) if text.galley.text() == "\u{e4ec}" => {
                let colour = text.galley.job.sections.first()?.format.color;
                let rect = text.visual_bounding_rect();
                // Larger than any "!" in a text.
                (text.galley.size().y > 30.0).then_some((
                    rect.center(),
                    text.galley.size().y,
                    colour,
                    at,
                ))
            }
            _ => None,
        })
        .collect()
}

/// The button `label`, clicked with the pointer, and the frame after.
fn pointer_click(harness: &mut Harness<'_, App>, label: &str) -> egui::Pos2 {
    rail::reveal(harness, label);
    let button = harness.get_by_role_and_label(Role::Button, label);
    let at = button.rect().center();
    button.click();
    harness.step();
    at
}

#[test]
fn a_button_clicked_shows_a_green_mark_above_the_pointer_that_grows_and_goes() -> TestResult {
    let store = store()?;
    let mut harness = window(&store, Selection::All);
    assert!(marks(&harness).is_empty());
    let at = pointer_click(&mut harness, "Show Notes by…");
    let first = marks(&harness);
    assert_eq!(first.len(), 1, "{first:?}");
    let (centre, high, colour, _) = first[0];
    assert!(centre.y < at.y - 30.0, "{centre:?} above {at:?}");
    assert!((centre.x - at.x).abs() < 1.0, "{centre:?} over {at:?}");
    assert_eq!(colour, TAP_MARK_GREEN);
    // Growing and fading as it goes.
    harness.step();
    harness.step();
    let later = marks(&harness);
    assert_eq!(later.len(), 1);
    assert!(later[0].1 > high, "{} grows past {high}", later[0].1);
    assert!(later[0].2.a() < colour.a());
    // Gone once 0.9 s passed, and nothing asks to draw again for it.
    harness.step();
    harness.step();
    assert!(marks(&harness).is_empty());
    harness.run();
    assert!(marks(&harness).is_empty());
    Ok(())
}

#[test]
fn the_mark_shows_over_the_note_dialog() -> TestResult {
    let store = store()?;
    let note = Notes::new(&store).capture("Fix the tap", None, None)?;
    let mut harness = window(&store, Selection::All);
    harness.state_mut().select_note(&note.id);
    harness.run();
    assert!(harness.state().note_open());
    pointer_click(&mut harness, "Add a part");
    let shown = marks(&harness);
    assert_eq!(shown.len(), 1, "{shown:?}");
    // Drawn after everything else, the dialog included.
    let last = harness.output().shapes.len();
    let dialog_text = harness
        .output()
        .shapes
        .iter()
        .rposition(
            |c| matches!(&c.shape, Shape::Text(t) if t.galley.text().contains("Fix the tap")),
        )
        .ok_or("the dialog's text")?;
    assert!(shown[0].3 > dialog_text && shown[0].3 < last);
    Ok(())
}

#[test]
fn a_screen_readers_click_shows_no_mark() -> TestResult {
    let store = store()?;
    let mut harness = window(&store, Selection::All);
    harness
        .get_by_role_and_label(Role::Button, "Show Notes by…")
        .click_accesskit();
    harness.step();
    assert!(marks(&harness).is_empty());
    Ok(())
}

#[test]
fn show_button_clicks_switches_the_mark_off_and_on_again() -> TestResult {
    let store = store()?;
    let mut app = App::new(store.clone(), "en");
    app.open_settings(SettingsGroup::Look);
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 1400.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    harness.run();
    let switch = harness.get_by_role_and_label(Role::CheckBox, "Show taps");
    assert_eq!(
        switch.accesskit_node().toggled(),
        Some(egui::accesskit::Toggled::True)
    );
    assert!(
        harness
            .query_by_label_contains("when a tap does something")
            .is_some()
    );
    switch.click_accesskit();
    harness.run();
    assert_eq!(store.local_setting(TAP_MARKS_OFF)?.as_deref(), Some("true"));
    assert!(!design::tap_marks_on(&store));
    // Off, a click shows nothing, and a new window starts off.
    harness.state_mut().close_page();
    harness.run();
    let mut harness = window(&store, Selection::All);
    pointer_click(&mut harness, "Show Notes by…");
    assert!(marks(&harness).is_empty());
    // On again, nothing is kept.
    design::set_tap_marks_setting(&store, true)?;
    assert_eq!(store.local_setting(TAP_MARKS_OFF)?, None);
    let mut harness = window(&store, Selection::All);
    pointer_click(&mut harness, "Show Notes by…");
    assert_eq!(marks(&harness).len(), 1);
    Ok(())
}

/// Steps until the marks showing are gone, 0.9 s.
fn gone<S>(harness: &mut Harness<'_, S>) {
    for _ in 0..4 {
        harness.step();
    }
    assert!(marks(harness).is_empty());
}

/// The card of the Note `text`.
fn card<'a>(harness: &'a Harness<'_, App>, text: &'a str) -> egui_kittest::Node<'a> {
    harness
        .query_all_by(move |n| {
            n.role() == Role::Button && n.label().is_some_and(|l| l.starts_with(text))
        })
        .next()
        .expect("the card")
}

#[test]
fn a_cards_click_and_a_ctrl_click_selecting_show_a_mark() -> TestResult {
    let store = store()?;
    Notes::new(&store).capture("Fix the tap", None, None)?;
    Notes::new(&store).capture("Fix the paw", None, None)?;
    let mut harness = window(&store, Selection::All);
    // A plain click selects the card alone.
    let tap = card(&harness, "Fix the tap");
    let at = tap.rect().center();
    tap.click();
    harness.step();
    let shown = marks(&harness);
    assert_eq!(shown.len(), 1, "{shown:?}");
    assert!((shown[0].0.x - at.x).abs() < 1.0);
    // Past a double-click's time, Ctrl-click takes the other one in.
    harness.run_steps(50);
    assert!(marks(&harness).is_empty());
    card(&harness, "Fix the paw").click_modifiers(Modifiers::COMMAND);
    harness.step();
    assert_eq!(marks(&harness).len(), 1);
    Ok(())
}

#[test]
fn a_greyed_button_shows_no_mark() -> TestResult {
    let store = store()?;
    // Nothing in the trash: "Empty the trash now" is greyed.
    let mut harness = window(&store, Selection::Trash);
    harness.step();
    harness.step();
    let empty = harness.get_by_label("Empty the trash now");
    assert!(empty.accesskit_node().is_disabled());
    empty.click();
    harness.step();
    assert!(marks(&harness).is_empty());
    Ok(())
}

#[test]
fn a_switch_a_choice_and_a_box_show_a_mark() -> TestResult {
    let store = store()?;
    design::set_tap_marks_setting(&store, false)?;
    let mut app = App::new(store.clone(), "en");
    app.open_settings(SettingsGroup::Look);
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 1400.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    harness.run();
    // Switched on with the pointer, its own click shows it.
    harness
        .get_by_role_and_label(Role::CheckBox, "Show taps")
        .click();
    harness.step();
    assert!(design::tap_marks_on(&store));
    assert_eq!(marks(&harness).len(), 1);
    gone(&mut harness);
    harness
        .get_by_role_and_label(Role::RadioButton, "Larger")
        .click();
    harness.step();
    assert_eq!(marks(&harness).len(), 1);
    gone(&mut harness);
    harness
        .get_by_role_and_label(Role::CheckBox, "Bigger text and icons")
        .click();
    harness.step();
    assert_eq!(marks(&harness).len(), 1);
    Ok(())
}

#[test]
fn a_menus_entry_shows_a_mark() -> TestResult {
    let store = store()?;
    let mut harness = window(&store, Selection::Unsorted);
    pointer_click(&mut harness, "New Note");
    assert_eq!(marks(&harness).len(), 1);
    for _ in 0..4 {
        harness.step();
    }
    assert!(marks(&harness).is_empty());
    // "Quick note" in the menu "+" opened.
    pointer_click(&mut harness, "Quick note");
    assert!(harness.state().quick_note_open());
    assert_eq!(marks(&harness).len(), 1);
    Ok(())
}

/// A window with a button that starts a slow action (obf-1204), ended
/// when the test says, as the window's jobs end.
#[derive(Default)]
struct Started {
    slow: design::SlowActions<&'static str>,
    ends: Option<bool>,
    off: bool,
}

fn started(off: bool) -> Harness<'static, Started> {
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(600.0, 400.0))
        .build_ui_state(
            |ui, state: &mut Started| {
                App::install(ui.ctx());
                let now = ui.input(|i| i.time);
                ui.add_space(200.0);
                if ui.button("Start").clicked() {
                    state.slow.started("job", design::click_now(ui.ctx()), now);
                }
                if let Some(went) = state.ends.take() {
                    state.slow.ended(&"job", went, now);
                }
                state.slow.show(ui.ctx());
                design::set_tap_marks_on(ui.ctx(), !state.off);
                design::tap_marks(ui);
            },
            Started {
                off,
                ..Started::default()
            },
        );
    harness.run();
    harness
}

/// Clicks "Start", steps `steps` times, 0.25 s each, and ends the
/// action as `went` says in the next.
fn ends_after(harness: &mut Harness<'_, Started>, steps: usize, went: bool) -> egui::Pos2 {
    let start = harness.get_by_role_and_label(Role::Button, "Start");
    let at = start.rect().center();
    start.click();
    harness.step();
    for _ in 0..steps {
        harness.step();
    }
    harness.state_mut().ends = Some(went);
    harness.step();
    at
}

#[test]
fn a_slow_action_shows_a_second_green_mark_where_it_was_clicked() -> TestResult {
    let mut harness = started(false);
    // Ended 0.75 s after its click, the first still showing.
    let at = ends_after(&mut harness, 2, true);
    let shown = marks(&harness);
    assert_eq!(shown.len(), 2, "{shown:?}");
    for (centre, _, colour, _) in &shown {
        // The "!" is laid out as text: its centre a few points beside the click.
        assert!((centre.x - at.x).abs() < 8.0, "{centre:?} over {at:?}");
        assert!(centre.y < at.y - 30.0);
        // Green, the older one faded.
        assert!(colour.g() > colour.r(), "{colour:?}");
    }
    // The first goes, the second stays its 0.9 s.
    harness.step();
    let second = marks(&harness);
    assert_eq!(second.len(), 1);
    gone(&mut harness);
    Ok(())
}

#[test]
fn a_slow_action_that_failed_shows_a_red_mark() -> TestResult {
    let mut harness = started(false);
    ends_after(&mut harness, 2, false);
    let red = harness.ctx.global_style().visuals.error_fg_color;
    let shown = marks(&harness);
    assert_eq!(shown.len(), 2, "{shown:?}");
    assert!(shown.iter().any(|m| m.2 == red), "{shown:?}");
    assert!(shown.iter().any(|m| m.2.g() > m.2.r()), "the click's own");
    Ok(())
}

#[test]
fn an_action_ended_within_half_a_second_shows_no_second_mark() -> TestResult {
    let mut harness = started(false);
    // Ended 0.25 s after its click.
    ends_after(&mut harness, 0, false);
    assert_eq!(marks(&harness).len(), 1, "the click's own");
    gone(&mut harness);
    harness.step();
    assert!(marks(&harness).is_empty());
    Ok(())
}

#[test]
fn switched_off_a_slow_action_shows_no_mark() -> TestResult {
    let mut harness = started(true);
    ends_after(&mut harness, 2, true);
    assert!(marks(&harness).is_empty());
    harness.step();
    assert!(marks(&harness).is_empty());
    Ok(())
}
