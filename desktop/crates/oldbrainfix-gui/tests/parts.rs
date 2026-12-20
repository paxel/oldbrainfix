//! A Note's parts below it as one document on the desktop (obf-1238,
//! ADR 0073), driven headless by egui_kittest: in the Note dialog each
//! part shows in the order kept with the Note, under its first line,
//! which opens it, with its own Kind (a Checklist's Lines to tick); every
//! other Relation lists under "Related"; a Tally's "Add entry" adds to
//! the part and a Shopping List's Lines tick there too. Its ⋮ Move up and its handle
//! write the order at once; a Note this Device may not change shows no
//! handle, no ⋮ and no remove button; "Take out of this document" takes
//! the part out and Ctrl+Z puts it back in its place. A Note's own window
//! shows them too, its reading view without their buttons.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing,
    clippy::arithmetic_side_effects,
    clippy::string_slice
)]

use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, Utc};
use egui::accesskit::Role;
use egui::{Key, Modifiers};
use egui_kittest::Harness;
use egui_kittest::kittest::{NodeT, Queryable};
use oldbrainfix_core::lan::{Joining, answer_sync_inviting, apply_answer_as, sync_request_as};
use oldbrainfix_core::relations::{Relations, kinds};
use oldbrainfix_core::{
    AreaRole, Checklists, Invite, Notes, OwnProfile, PairedDevice, Places, ShoppingLists,
    SigningKey, Store, Tallies,
};
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

const TRIP: &str = "Paris trip";
const DAY: &str = "Day one in Paris";
const PACKING: &str = "Packing";
const MUSEUM: &str = "Museum list";

/// A store on a clock that moves a microsecond per read, seeded `seed`,
/// with its own Profile named `name`.
fn store_of(seed: u8, name: &str) -> Result<Store, Box<dyn std::error::Error>> {
    let start = DateTime::parse_from_rfc3339("2026-12-06T09:00:00Z")?.with_timezone(&Utc);
    let ticks = Arc::new(AtomicI64::new(0));
    let clock =
        Box::new(move || start + Duration::microseconds(ticks.fetch_add(1, Ordering::SeqCst)));
    let store = Store::in_memory(clock, move || Ok(SigningKey::from_seed([seed; 32])))?;
    OwnProfile::new(&store).apply_defaults(name, None)?;
    Ok(store)
}

/// The ids of the Notes of [`document`].
struct Ids {
    trip: String,
    day: String,
    packing: String,
}

/// A store with the Notes filed in Home: "Paris trip", its parts "Day
/// one in Paris" with a line under it and the Checklist "Packing", in
/// that order of capture, and "Museum list", only related to it.
fn document() -> Result<(Store, Ids), Box<dyn std::error::Error>> {
    let store = store_of(9, "Desk")?;
    let home = Places::new(&store).add_area("Home")?.id;
    let notes = Notes::new(&store);
    let trip = notes.capture(TRIP, Some(&home), None)?.id;
    let day = notes
        .capture(&format!("{DAY}\nLouvre in the morning"), Some(&home), None)?
        .id;
    let packing = notes
        .capture(&format!("{PACKING}\nPassport\nTicket"), Some(&home), None)?
        .id;
    Checklists::new(&store).make(&packing)?;
    let museum = notes.capture(MUSEUM, Some(&home), None)?.id;
    let relations = Relations::new(&store);
    relations.relate(&day, &trip, kinds::PART_OF, "")?;
    relations.relate(&packing, &trip, kinds::PART_OF, "")?;
    relations.relate(&museum, &trip, kinds::RELATED, "")?;
    Ok((store, Ids { trip, day, packing }))
}

/// The window over `store` in English on All Notes, the Note `note` open
/// in the Note dialog.
fn window(store: &Arc<Store>, note: &str) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), "en");
    app.select(Selection::All);
    app.select_note(note);
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 1200.0))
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

/// A screen reader's click on the last widget of `role` labelled
/// `label`: a dialog's, drawn over the window's of the same name.
fn click(harness: &mut Harness<'_, App>, role: Role, label: &str) -> TestResult {
    harness
        .query_all_by_role_and_label(role, label)
        .last()
        .ok_or(format!("no {role:?} {label:?}"))?
        .click_accesskit();
    harness.run();
    Ok(())
}

fn has(harness: &Harness<'_, App>, role: Role, label: &str) -> bool {
    harness
        .query_all_by_role_and_label(role, label)
        .next()
        .is_some()
}

/// Whether a Label reads `text`: a label's text is its value.
fn says(harness: &Harness<'_, App>, text: &str) -> bool {
    harness.query_all_by_value(text).next().is_some()
}

/// The top of the first line of the part `title`.
fn top(harness: &Harness<'_, App>, title: &str) -> Result<f32, Box<dyn std::error::Error>> {
    let node = harness
        .query_all_by_role_and_label(Role::Link, title)
        .last()
        .ok_or(format!("no part {title:?}"))?;
    Ok(node.rect().top())
}

/// Whether the parts `titles` show in this order, top to bottom.
fn in_order(
    harness: &Harness<'_, App>,
    titles: &[&str],
) -> Result<bool, Box<dyn std::error::Error>> {
    let mut tops = Vec::new();
    for title in titles {
        tops.push(top(harness, title)?);
    }
    Ok(tops.windows(2).all(|w| w[0] < w[1]))
}

/// Drags from `from` to `to` and lets go there, as a Line's handle is
/// dragged in the checklist tests.
fn drag(harness: &mut Harness<'_, App>, from: egui::Pos2, to: egui::Pos2) {
    harness.run_steps(50);
    harness.drag_at(from);
    harness.run();
    harness.hover_at(from + egui::vec2(0.0, 8.0));
    harness.run();
    harness.hover_at(to);
    harness.run();
    harness.event(egui::Event::PointerButton {
        pos: to,
        button: egui::PointerButton::Primary,
        pressed: false,
        modifiers: egui::Modifiers::NONE,
    });
    harness.run();
}

#[test]
fn the_parts_show_below_the_note_in_order_with_their_kind() -> TestResult {
    let (store, ids) = document()?;
    let store = Arc::new(store);
    let mut harness = window(&store, &ids.trip);
    // Each part by its first line, the rest of its text under it.
    assert!(in_order(&harness, &[DAY, PACKING])?);
    assert!(says(&harness, "Louvre in the morning"));
    // The other Relations alone under Related, no part among them.
    assert!(says(&harness, "Related"));
    assert!(has(&harness, Role::Link, "Related to: Museum list"));
    assert!(!has(&harness, Role::Link, "Has part: Day one in Paris"));
    assert!(!has(&harness, Role::Link, "Has part: Packing"));
    // A Checklist's Lines tick in place.
    click(&mut harness, Role::CheckBox, "Passport")?;
    harness.run();
    let list = Checklists::new(&store)
        .by_note(&ids.packing)?
        .ok_or("the Checklist")?;
    let passport = list
        .lines
        .iter()
        .find(|l| l.text == "Passport")
        .ok_or("Passport")?;
    assert!(passport.checked);
    // Its first line opens it.
    click(&mut harness, Role::Link, DAY)?;
    assert_eq!(harness.state().selected_note(), Some(ids.day.as_str()));
    Ok(())
}

#[test]
fn the_order_kept_with_the_note_shows() -> TestResult {
    let (store, ids) = document()?;
    let order = [ids.packing.clone(), ids.day.clone()];
    Relations::new(&store).order_parts(&ids.trip, &order)?;
    let harness = window(&Arc::new(store), &ids.trip);
    assert!(in_order(&harness, &[PACKING, DAY])?);
    Ok(())
}

#[test]
fn move_up_in_a_parts_menu_writes_the_order_at_once() -> TestResult {
    let (store, ids) = document()?;
    let store = Arc::new(store);
    let mut harness = window(&store, &ids.trip);
    click(&mut harness, Role::Button, &format!("Move “{PACKING}”"))?;
    click(&mut harness, Role::Button, "Move up")?;
    let relations = Relations::new(&store);
    assert_eq!(
        relations.parts_order_of(&ids.trip)?,
        [ids.packing.clone(), ids.day.clone()]
    );
    assert!(in_order(&harness, &[PACKING, DAY])?);
    // The first goes no higher.
    click(&mut harness, Role::Button, &format!("Move “{PACKING}”"))?;
    let up = harness
        .query_all_by_role_and_label(Role::Button, "Move up")
        .last()
        .ok_or("Move up")?;
    assert!(up.accesskit_node().is_disabled());
    Ok(())
}

#[test]
fn a_part_dragged_by_its_handle_moves_and_the_order_is_written() -> TestResult {
    let (store, ids) = document()?;
    let store = Arc::new(store);
    let mut harness = window(&store, &ids.trip);
    let label = format!("Drag to move: {PACKING}");
    let handle = harness
        .query_all_by_label(&label)
        .last()
        .ok_or(label.clone())?
        .rect()
        .center();
    // Into the gap above the day's first line.
    let day = harness
        .query_all_by_role_and_label(Role::Link, DAY)
        .last()
        .ok_or(DAY)?
        .rect();
    drag(
        &mut harness,
        handle,
        egui::pos2(day.center().x, day.top() + 2.0),
    );
    assert_eq!(
        Relations::new(&store).parts_order_of(&ids.trip)?,
        [ids.packing.clone(), ids.day.clone()]
    );
    assert!(in_order(&harness, &[PACKING, DAY])?);
    Ok(())
}

#[test]
fn take_out_of_this_document_takes_the_part_out_and_ctrl_z_puts_it_back() -> TestResult {
    let (store, ids) = document()?;
    let order = [ids.packing.clone(), ids.day.clone()];
    Relations::new(&store).order_parts(&ids.trip, &order)?;
    let store = Arc::new(store);
    let mut harness = window(&store, &ids.trip);
    // The first part's, Packing's.
    harness
        .query_all_by_role_and_label(Role::Button, "Take out of this document")
        .next()
        .ok_or("Take out of this document")?
        .click_accesskit();
    harness.run();
    let relations = Relations::new(&store);
    assert!(relations.held_by(&ids.packing)?.is_empty());
    assert!(!has(&harness, Role::Link, PACKING));
    // One part left: nowhere to move it to.
    assert!(!has(&harness, Role::Button, &format!("Move “{DAY}”")));

    harness.key_press_modifiers(Modifiers::COMMAND, Key::Z);
    harness.run();
    let held = relations.held_by(&ids.packing)?;
    assert_eq!(held.len(), 1);
    assert_eq!(held[0].target, ids.trip);
    assert_eq!(held[0].kind, kinds::PART_OF);
    // Back where it was: the order still names it first.
    assert!(in_order(&harness, &[PACKING, DAY])?);
    Ok(())
}

#[test]
fn a_notes_own_window_shows_them_and_its_reading_view_without_buttons() -> TestResult {
    let (store, ids) = document()?;
    let store = Arc::new(store);
    let app = App::for_note_window(store.clone(), "en", &ids.trip, true);
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(900.0, 1200.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show_note_window(ui);
            },
            app,
        );
    harness.run();
    assert!(in_order(&harness, &[DAY, PACKING])?);
    assert!(has(&harness, Role::Button, &format!("Move “{PACKING}”")));
    assert!(has(&harness, Role::Button, "Take out of this document"));
    // The part's Lines tick here too, the only ones the window shows.
    click(&mut harness, Role::CheckBox, "Ticket")?;
    harness.run();
    let list = Checklists::new(&store)
        .by_note(&ids.packing)?
        .ok_or("the Checklist")?;
    assert!(list.lines.iter().any(|l| l.text == "Ticket" && l.checked));
    click(&mut harness, Role::Button, "Reading view")?;
    assert_eq!(harness.state().reading(), Some(true));
    assert!(in_order(&harness, &[DAY, PACKING])?);
    assert!(says(&harness, "Related"));
    assert!(!has(&harness, Role::Button, &format!("Move “{PACKING}”")));
    assert!(!has(&harness, Role::Button, "Take out of this document"));
    Ok(())
}

/// The days of the tests, on UTC.
fn utc(utc: DateTime<Utc>) -> chrono::NaiveDateTime {
    utc.naive_utc()
}

/// A store and the ids of three of its Notes.
type Plan = (Arc<Store>, String, String, String);

/// A store with "Reading plan" and its parts, the Tally "Pages read"
/// with the field Pages and its target, and the Shopping List
/// "Groceries": the store, the plan's id, the Tally's and the list's.
fn plan() -> Result<Plan, Box<dyn std::error::Error>> {
    let store = store_of(9, "Desk")?;
    let notes = Notes::new(&store);
    let plan = notes.capture("Reading plan", None, None)?.id;
    let pages = notes.capture("Pages read", None, None)?.id;
    Tallies::new(&store).add_field(&pages, "Pages", "pages", Some(20.0), None)?;
    let groceries = notes.capture("Groceries\nMilk\nBread", None, None)?.id;
    ShoppingLists::new(&store).make(&groceries)?;
    let relations = Relations::new(&store);
    relations.relate(&pages, &plan, kinds::PART_OF, "")?;
    relations.relate(&groceries, &plan, kinds::PART_OF, "")?;
    Ok((Arc::new(store), plan, pages, groceries))
}

#[test]
fn a_tally_part_takes_its_entries_and_a_shopping_lists_lines_tick() -> TestResult {
    let (store, plan, pages, groceries) = plan()?;
    // A week on Milk, as a new Line checked is gone (obf-1356).
    let lists = ShoppingLists::new(&store);
    let milk = lists
        .by_note(&groceries, &utc)?
        .ok_or("a Shopping List")?
        .lines
        .into_iter()
        .find(|l| l.text == "Milk")
        .ok_or("Milk")?
        .id;
    lists.set_reappear(
        &milk,
        oldbrainfix_core::Reappear::After(1, oldbrainfix_core::ReappearUnit::Week),
    )?;
    // Over All Notes, whose detailed cards show the same Tally.
    let mut harness = window(&store, &plan);
    assert!(in_order(&harness, &["Pages read", "Groceries"])?);
    click(&mut harness, Role::Button, "Add entry")?;
    assert!(has(&harness, Role::Button, "Save"));
    click(&mut harness, Role::Button, "Save")?;
    let entries = Tallies::new(&store).entries(&pages, &Default::default())?;
    assert_eq!(entries.len(), 1);
    // Still on the Note the part is of.
    assert_eq!(harness.state().selected_note(), Some(plan.as_str()));
    click(&mut harness, Role::CheckBox, "Milk")?;
    harness.run();
    let list = ShoppingLists::new(&store)
        .by_note(&groceries, &utc)?
        .ok_or("a Shopping List")?;
    assert!(list.lines.iter().any(|l| l.text == "Milk" && l.struck));
    Ok(())
}

#[test]
fn a_tally_part_takes_its_entries_in_a_windows_reading_view() -> TestResult {
    let (store, plan, pages, _) = plan()?;
    let app = App::for_note_window(store.clone(), "en", &plan, true);
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(900.0, 1200.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show_note_window(ui);
            },
            app,
        );
    harness.run();
    click(&mut harness, Role::Button, "Reading view")?;
    click(&mut harness, Role::Button, "Add entry")?;
    click(&mut harness, Role::Button, "Save")?;
    let entries = Tallies::new(&store).entries(&pages, &Default::default())?;
    assert_eq!(entries.len(), 1);
    Ok(())
}

/// Ann's Home with [`document`], shared with Ben as a Member: Ben's
/// store and the Notes' ids.
fn shared() -> Result<(Arc<Store>, Ids), Box<dyn std::error::Error>> {
    let (ann, ids) = document()?;
    let home = Places::new(&ann)
        .areas()?
        .into_iter()
        .find(|a| a.name == "Home")
        .ok_or("Home")?
        .id;
    let ben = store_of(5, "Ben")?;
    let area = ann.share(&home)?;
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
    Ok((Arc::new(ben), ids))
}

#[test]
fn a_note_this_device_may_not_change_shows_its_parts_without_handles() -> TestResult {
    let (ben, ids) = shared()?;
    let harness = window(&ben, &ids.trip);
    assert!(in_order(&harness, &[DAY, PACKING])?);
    assert!(!has(&harness, Role::Button, &format!("Move “{PACKING}”")));
    assert!(
        harness
            .query_all_by_label(&format!("Drag to move: {PACKING}"))
            .next()
            .is_none()
    );
    assert!(!has(&harness, Role::Button, "Take out of this document"));
    Ok(())
}
