//! Favourites on the desktop (obf-1208): the Dashboard lists what the
//! user starred under its Quick section (obf-1278), the Areas, the
//! Topics and the Notes each under its heading, the Notes as compact
//! cards; the sidebar has no row of Favourites or Grooming any more; a card's menu, an Area's or a Topic's right-click
//! and the ⋮ of its band, and the Note dialog's badge add to Favourites
//! or take out of them; a Note in the trash is not listed, and with
//! nothing starred the page says how to star. Driven headless by
//! egui_kittest.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing
)]

use egui::accesskit::Role;
use egui_kittest::kittest::Queryable;
use egui_kittest::{Harness, Node};
use oldbrainfix_core::{Notes, Places, SigningKey, Store, parse_time};
use oldbrainfix_gui::app::open_note_groups;
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

const TAP: &str = "Fix the tap";
const EMPTY: &str = "Star Areas, Topics and Notes to find them here.";

/// The ids of the Area Household, its Topic Repairs and the Note "Fix
/// the tap" filed there.
struct Ids {
    household: String,
    repairs: String,
    tap: String,
}

/// Household with its Topic Repairs holding "Fix the tap", and the
/// Unsorted Note "Call the bank".
fn store() -> Result<(Store, Ids), Box<dyn std::error::Error>> {
    let now = parse_time("2026-12-03T09:00:00.000Z")?;
    let store = Store::in_memory(Box::new(move || now), || Ok(SigningKey::from_seed([5; 32])))?;
    open_note_groups(&store)?;
    let places = Places::new(&store);
    let household = places.add_area("Household")?;
    let repairs = places.add_topic(&household.id, "Repairs")?;
    let notes = Notes::new(&store);
    let tap = notes.capture(TAP, None, None)?;
    notes.file(&tap.id, &repairs.id)?;
    notes.capture("Call the bank", None, None)?;
    let ids = Ids {
        household: household.id,
        repairs: repairs.id,
        tap: tap.id,
    };
    Ok((store, ids))
}

fn window(store: Store, selection: Selection) -> Harness<'static, App> {
    let mut app = App::new(store, "en");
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

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label(label).next().is_some()
}

/// The last widget labelled `label`: a menu's entry, drawn over the
/// window's widgets of the same name, or Favourites' row of a place,
/// drawn after the sidebar's.
fn last<'a>(harness: &'a Harness<'_, App>, label: &'a str) -> Node<'a> {
    match harness.get_all_by_label(label).last() {
        Some(node) => node,
        None => panic!("no {label}"),
    }
}

/// The last button labelled `label`.
fn button<'a>(harness: &'a Harness<'_, App>, label: &'a str) -> Node<'a> {
    match harness
        .query_all_by_role_and_label(Role::Button, label)
        .last()
    {
        Some(node) => node,
        None => panic!("no button {label}"),
    }
}

/// Right-clicks the button `label`, the last of that name, and picks
/// `entry` of its menu; egui's time for a double-click runs out first.
fn right_pick(harness: &mut Harness<'_, App>, label: &str, entry: &str) {
    harness.run_steps(50);
    button(harness, label).click_secondary();
    harness.run();
    last(harness, entry).click_accesskit();
    harness.run();
}

/// Shows the Dashboard, and its Favourites, by the sidebar's first row.
fn favourites(harness: &mut Harness<'_, App>) {
    harness
        .query_all_by_role_and_label(Role::Button, "Dashboard")
        .next()
        .expect("the sidebar's Dashboard")
        .click();
    harness.run();
    assert_eq!(harness.state().selection(), &Selection::Dashboard);
}

#[test]
fn with_nothing_starred_the_dashboard_says_how_to_star() -> TestResult {
    let (store, _) = store()?;
    let mut harness = window(store, Selection::All);
    assert!(!shows(&harness, EMPTY));
    favourites(&mut harness);
    assert!(shows(&harness, "Favourites"));
    assert!(shows(&harness, EMPTY));
    assert!(harness.state().shown_notes().is_empty());
    Ok(())
}

#[test]
fn the_sidebar_has_no_row_of_favourites_or_grooming() -> TestResult {
    let (store, _) = store()?;
    let harness = window(store, Selection::All);
    for label in ["Favourites", "Grooming"] {
        assert!(
            harness
                .query_all_by_role_and_label(Role::Button, label)
                .next()
                .is_none(),
            "{label}"
        );
    }
    Ok(())
}

#[test]
fn a_note_starred_from_its_cards_menu_shows_under_notes_with_its_star() -> TestResult {
    let (store, ids) = store()?;
    let mut harness = window(store, Selection::All);
    assert!(
        harness
            .query_by_role_and_label(Role::Label, "Favourite")
            .is_none()
    );
    right_pick(&mut harness, TAP, "Add to Favourites");
    assert!(harness.state().store().is_starred(&ids.tap)?);
    // Its card shows the star, which names it.
    assert!(
        harness
            .query_by_role_and_label(Role::Label, "Favourite")
            .is_some()
    );
    favourites(&mut harness);
    assert_eq!(
        harness.state().shown_notes(),
        std::slice::from_ref(&ids.tap)
    );
    // Compact, with no switch of the view.
    assert!(harness.state().compact());
    assert!(shows(&harness, "Notes"));
    assert!(!shows(&harness, "Topics"));
    assert!(!shows(&harness, EMPTY));
    // The card's menu takes it out again, and the page says how to star.
    right_pick(&mut harness, TAP, "Remove from Favourites");
    assert!(!harness.state().store().is_starred(&ids.tap)?);
    assert!(harness.state().shown_notes().is_empty());
    assert!(shows(&harness, EMPTY));
    Ok(())
}

#[test]
fn an_area_and_a_topic_starred_from_the_sidebar_are_listed_and_open() -> TestResult {
    let (store, ids) = store()?;
    let mut harness = window(store, Selection::All);
    right_pick(&mut harness, "Household", "Add to Favourites");
    right_pick(&mut harness, "Repairs", "Add to Favourites");
    let store = harness.state().store();
    assert!(store.is_starred(&ids.household)? && store.is_starred(&ids.repairs)?);
    favourites(&mut harness);
    assert!(shows(&harness, "Topics"));
    // The Topic with its Area, as a card names its place.
    assert!(
        harness
            .query_by_role_and_label(Role::Button, "Household / Repairs")
            .is_some()
    );
    // No Note is starred: no heading of Notes, no cards.
    assert!(harness.state().shown_notes().is_empty());
    assert!(!shows(&harness, "Notes"));
    assert!(!shows(&harness, EMPTY));
    // A click shows the place.
    button(&harness, "Household / Repairs").click();
    harness.run();
    assert_eq!(
        harness.state().selection(),
        &Selection::Place(ids.repairs.clone())
    );
    harness.state_mut().select(Selection::Dashboard);
    harness.run();
    // Favourites' row of the Area, after the sidebar's.
    button(&harness, "Household").click();
    harness.run();
    assert_eq!(
        harness.state().selection(),
        &Selection::Place(ids.household.clone())
    );
    Ok(())
}

#[test]
fn the_right_click_and_the_bands_menu_take_a_place_out() -> TestResult {
    let (store, ids) = store()?;
    store.set_starred(&ids.household, true)?;
    store.set_starred(&ids.repairs, true)?;
    let mut harness = window(store, Selection::Dashboard);
    // Its right-click on the Dashboard.
    right_pick(
        &mut harness,
        "Household / Repairs",
        "Remove from Favourites",
    );
    assert!(!harness.state().store().is_starred(&ids.repairs)?);
    assert!(!shows(&harness, "Topics"));
    // The ⋮ of the Area's band.
    harness
        .state_mut()
        .select(Selection::Place(ids.household.clone()));
    harness.run();
    last(&harness, "More for this Area").click();
    harness.run();
    last(&harness, "Remove from Favourites").click_accesskit();
    harness.run();
    assert!(!harness.state().store().is_starred(&ids.household)?);
    last(&harness, "More for this Area").click();
    harness.run();
    assert!(shows(&harness, "Add to Favourites"));
    Ok(())
}

#[test]
fn the_note_dialogs_badge_stars_the_note() -> TestResult {
    let (store, ids) = store()?;
    let mut harness = window(store, Selection::All);
    harness.state_mut().select_note(&ids.tap);
    harness.run();
    last(&harness, "Favourite: Off").click_accesskit();
    harness.run();
    assert!(harness.state().store().is_starred(&ids.tap)?);
    assert!(shows(&harness, "Favourite: On"));
    last(&harness, "Favourite: On").click_accesskit();
    harness.run();
    assert!(!harness.state().store().is_starred(&ids.tap)?);
    Ok(())
}

#[test]
fn a_starred_note_in_the_trash_is_not_listed() -> TestResult {
    let (store, ids) = store()?;
    store.set_starred(&ids.tap, true)?;
    let mut harness = window(store, Selection::Dashboard);
    assert_eq!(
        harness.state().shown_notes(),
        std::slice::from_ref(&ids.tap)
    );
    Notes::new(harness.state().store()).trash(&ids.tap)?;
    harness.state_mut().select(Selection::Dashboard);
    harness.run();
    assert!(harness.state().shown_notes().is_empty());
    assert!(shows(&harness, EMPTY));
    // Its star stays, to show again once it is restored.
    assert!(harness.state().store().is_starred(&ids.tap)?);
    Ok(())
}
