//! Apps nearby in the window (obf-1033, ADR 0085): "Take from an app
//! nearby" in File ▸ Import… shows a code another app sends to, asks
//! about an app it does not know with Accept and Decline, and counts the
//! records that come into Unsorted; "Send to an app nearby…" beside every
//! "Export as AXT file…" takes the other app's code pasted, says over its
//! dialog why a code is none, and sends the Notes. Both ends run in this
//! process, the listening one on this machine's network address.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing,
    clippy::arithmetic_side_effects,
    clippy::string_slice
)]

use std::net::{IpAddr, Ipv4Addr};
use std::sync::Arc;
use std::time::{Duration, Instant};

use chrono::{DateTime, NaiveDateTime, Utc};
use egui::Modifiers;
use egui::accesskit::Role;
use egui_kittest::kittest::{NodeT, Queryable};
use egui_kittest::{Harness, Node};
use oldbrainfix_core::axt::nearby::{NearbyEvent, NearbySend, NearbySent, NearbyTake};
use oldbrainfix_core::{Notes, OwnProfile, Places, SigningKey, Store};
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;
type Made<T> = Result<T, Box<dyn std::error::Error>>;

/// This machine's address on its local network: a code never names the
/// loopback, so these tests need a network. Without one the code names
/// no address, and nothing connects.
fn lan() -> IpAddr {
    oldbrainfix_core::lan::lan_address().map_or(IpAddr::V4(Ipv4Addr::UNSPECIFIED), IpAddr::V4)
}

fn store(seed: u8, name: &str) -> Made<Store> {
    let store = Store::in_memory(Box::new(Utc::now), move || {
        Ok(SigningKey::from_seed([seed; 32]))
    })?;
    OwnProfile::new(&store).apply_defaults(name, None)?;
    Ok(store)
}

fn utc(at: DateTime<Utc>) -> NaiveDateTime {
    at.naive_utc()
}

fn window(app: App) -> Harness<'static, App> {
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 1100.0))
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

fn shows(harness: &Harness<'_, App>, text: &str) -> bool {
    harness.query_all_by_label_contains(text).next().is_some()
        || harness
            .query_all_by(|n| n.value().is_some_and(|v| v.contains(text)))
            .next()
            .is_some()
}

fn last<'a>(harness: &'a Harness<'_, App>, label: &'a str) -> Node<'a> {
    match harness.get_all_by_label(label).last() {
        Some(node) => node,
        None => panic!("no {label}"),
    }
}

/// A screen reader's click on `label`, then a few frames.
fn press(harness: &mut Harness<'_, App>, label: &str) {
    last(harness, label).click_accesskit();
    harness.run_steps(3);
}

/// File ▸ Import… ▸ Take from an app nearby.
fn open_take(harness: &mut Harness<'_, App>) {
    harness.get_by_label("File").click();
    harness.step();
    // The menu shows its entries from its second frame (egui 0.37).
    harness.step();
    harness.get_by_label("Import…").click();
    harness.run_steps(3);
    assert!(shows(harness, "Apps nearby"));
    press(harness, "Take from an app nearby");
}

/// The code the take dialog shows as text.
fn code(harness: &Harness<'_, App>) -> Made<String> {
    Ok(harness
        .query_all_by(|n| n.value().is_some_and(|v| v.starts_with("AXT:")))
        .next()
        .and_then(|n| n.value())
        .ok_or("no code")?)
}

/// Steps the window, and polls `send` of `ann`, until `done` holds.
fn until(
    harness: &mut Harness<'_, App>,
    ann: &Store,
    send: &mut NearbySend,
    done: impl Fn(&Harness<'_, App>) -> bool,
) -> Made<Option<NearbySent>> {
    let deadline = Instant::now() + Duration::from_secs(30);
    let mut end = None;
    loop {
        if end.is_none() {
            end = send.poll(ann)?;
        }
        harness.step();
        if done(harness) {
            return Ok(end);
        }
        if Instant::now() > deadline {
            return Err(format!("never came: {end:?}").into());
        }
        std::thread::sleep(Duration::from_millis(5));
    }
}

/// Polls `send` of `ann` until it ends, stepping the window.
fn ended(harness: &mut Harness<'_, App>, ann: &Store, send: &mut NearbySend) -> Made<NearbySent> {
    let deadline = Instant::now() + Duration::from_secs(30);
    loop {
        if let Some(end) = send.poll(ann)? {
            return Ok(end);
        }
        harness.step();
        if Instant::now() > deadline {
            return Err("sending never ended".into());
        }
        std::thread::sleep(Duration::from_millis(5));
    }
}

fn unsorted(store: &Store) -> Made<Vec<String>> {
    let mut texts: Vec<String> = Notes::new(store)
        .unsorted()?
        .into_iter()
        .map(|n| n.text)
        .collect();
    texts.sort();
    Ok(texts)
}

#[test]
fn an_app_nearby_is_asked_about_and_accepted_its_records_come_in() -> TestResult {
    let desk = Arc::new(store(4, "Desk")?);
    let ann = store(1, "Ann")?;
    let milk = Notes::new(&ann).capture("Buy milk", None, None)?.id;
    let mut app = App::new(desk.clone(), "en");
    app.set_nearby_address(lan());
    let mut harness = window(app);
    open_take(&mut harness);
    // The code as a picture and as text to copy, and nothing taken yet.
    assert!(shows(&harness, "Scan this code in the other app"));
    assert!(shows(&harness, "Copy the code"));
    assert!(shows(&harness, "No records taken yet"));
    let code = code(&harness)?;

    let mut send = ann
        .axt_nearby_send(&code, &[milk], false)?
        .map_err(|e| format!("{e:?}"))?;
    until(&mut harness, &ann, &mut send, |h| {
        shows(h, "Take records from Old Brain Fix?")
    })?;
    assert!(shows(&harness, "Its key is "));
    press(&mut harness, "Accept");
    until(&mut harness, &ann, &mut send, |h| {
        shows(h, "1 record taken")
    })?;
    assert!(!shows(&harness, "Take records from"));
    assert_eq!(
        ended(&mut harness, &ann, &mut send)?,
        NearbySent::Sent {
            sent: 1,
            acknowledged: 1
        }
    );
    assert_eq!(unsorted(&desk)?, ["Buy milk"]);

    // Close ends listening, back to File ▸ Import….
    press(&mut harness, "Close");
    assert!(!shows(&harness, "Copy the code"));
    assert!(shows(&harness, "Apps nearby"));
    Ok(())
}

#[test]
fn declined_an_app_nearby_brings_nothing() -> TestResult {
    let desk = Arc::new(store(4, "Desk")?);
    let ann = store(1, "Ann")?;
    let milk = Notes::new(&ann).capture("Buy milk", None, None)?.id;
    let mut app = App::new(desk.clone(), "en");
    app.set_nearby_address(lan());
    let mut harness = window(app);
    open_take(&mut harness);
    let code = code(&harness)?;
    let mut send = ann
        .axt_nearby_send(&code, &[milk], false)?
        .map_err(|e| format!("{e:?}"))?;
    until(&mut harness, &ann, &mut send, |h| {
        shows(h, "Take records from Old Brain Fix?")
    })?;
    press(&mut harness, "Decline");
    assert!(!shows(&harness, "Take records from"));
    let end = ended(&mut harness, &ann, &mut send)?;
    assert!(!matches!(end, NearbySent::Sent { .. }), "{end:?}");
    harness.run_steps(3);
    assert!(shows(&harness, "No records taken yet"));
    assert!(unsorted(&desk)?.is_empty());
    Ok(())
}

/// Desk with Health, its Topic Running, "Buy milk" and "Call the plumber"
/// in Unsorted.
fn desk() -> Made<Arc<Store>> {
    let desk = store(4, "Desk")?;
    let places = Places::new(&desk);
    let health = places.add_area("Health")?;
    places.add_topic(&health.id, "Running")?;
    let notes = Notes::new(&desk);
    notes.capture("Buy milk", None, None)?;
    notes.capture("Call the plumber", None, None)?;
    Ok(Arc::new(desk))
}

/// Opens the submenus of `path`, such as "Share ▸ Send to an app
/// nearby…", in the menu open, and picks its last entry.
fn pick(harness: &mut Harness<'_, App>, path: &str) {
    let mut parts: Vec<&str> = path.split(" ▸ ").collect();
    let entry = parts.pop().unwrap_or_default();
    for part in parts {
        last(harness, part).click();
        harness.run();
    }
    last(harness, entry).click_accesskit();
    harness.run();
}

/// Right-clicks the sidebar's Area or Topic, or the card, `name` and
/// picks `path` in its menu.
fn right_pick(harness: &mut Harness<'_, App>, name: &str, path: &str) {
    harness.run_steps(50);
    harness
        .get_by_role_and_label(Role::Button, name)
        .click_secondary();
    harness.run();
    pick(harness, path);
}

/// Types `text` into the field for the other app's code.
fn paste(harness: &mut Harness<'_, App>, text: &str) {
    harness
        .get_by_role_and_label(Role::TextInput, "The other app's code")
        .click();
    harness.run();
    harness.get_by(|n| n.is_focused()).type_text(text);
    harness.run();
}

#[test]
fn send_to_an_app_nearby_stands_beside_every_export_as_axt_file() -> TestResult {
    let desk = desk()?;
    let mut app = App::new(desk.clone(), "en");
    app.select(Selection::Unsorted);
    let mut harness = window(app);
    // A card's Share ▸, for it alone.
    right_pick(&mut harness, "Buy milk", "Share ▸ Send to an app nearby…");
    assert!(shows(&harness, "Send to an app nearby"));
    assert!(shows(
        &harness,
        "Open “Take from an app nearby” in the other app"
    ));
    assert!(last(&harness, "Send").accesskit_node().is_disabled());
    press(&mut harness, "Cancel");
    assert!(!shows(&harness, "The other app's code"));
    // An Area's More… ▸ and a Topic's menu.
    right_pick(&mut harness, "Health", "More… ▸ Send to an app nearby…");
    // Health holds no Note: the top says so, nothing asked.
    assert_eq!(
        harness.state().notice(),
        Some("There are no Notes here to put in an AXT file.")
    );
    right_pick(&mut harness, "Running", "Send to an app nearby…");
    assert!(!shows(&harness, "The other app's code"));
    // The selection bar, and the selected card's Share ▸ with how many.
    harness
        .get_by_role_and_label(Role::Button, "Buy milk")
        .click();
    harness.run();
    harness.run_steps(50);
    harness
        .get_by_role_and_label(Role::Button, "Call the plumber")
        .click_modifiers(Modifiers::COMMAND);
    harness.run();
    assert!(shows(&harness, "Send to an app nearby…"));
    right_pick(
        &mut harness,
        "Buy milk",
        "Share ▸ Send 2 Notes to an app nearby…",
    );
    assert!(shows(&harness, "The other app's code"));
    Ok(())
}

#[test]
fn a_code_that_is_none_is_said_under_the_field_and_kept() -> TestResult {
    let desk = desk()?;
    let mut app = App::new(desk.clone(), "en");
    app.select(Selection::Unsorted);
    let mut harness = window(app);
    right_pick(&mut harness, "Buy milk", "Share ▸ Send to an app nearby…");
    paste(&mut harness, "not a code");
    press(&mut harness, "Send");
    assert!(!shows(&harness, "Notes not sent"));
    assert!(shows(
        &harness,
        "The text pasted is no code of an app nearby."
    ));
    assert!(shows(&harness, "Copy the code the other app shows"));
    assert!(shows(&harness, "not a code"));
    // The user's own code is none to send to.
    let own = desk.axt_nearby_take(Some(lan()))?;
    let field = harness.get_by_role_and_label(Role::TextInput, "The other app's code");
    field.click();
    harness.run();
    harness.key_press_modifiers(Modifiers::COMMAND, egui::Key::A);
    harness.run();
    harness.get_by(|n| n.is_focused()).type_text(own.code());
    harness.run();
    press(&mut harness, "Send");
    assert!(shows(&harness, "one of your own Devices"));
    Ok(())
}

#[test]
fn notes_sent_to_an_app_nearby_come_in_there() -> TestResult {
    let desk = desk()?;
    let ben = store(5, "Ben")?;
    let mut take: NearbyTake = ben.axt_nearby_take(Some(lan()))?;
    let mut app = App::new(desk.clone(), "en");
    app.select(Selection::Unsorted);
    let mut harness = window(app);
    right_pick(&mut harness, "Buy milk", "Share ▸ Send to an app nearby…");
    paste(&mut harness, take.code());
    press(&mut harness, "Send");
    let deadline = Instant::now() + Duration::from_secs(30);
    while harness.state().notice().is_none() {
        for event in take.poll(&ben, &utc)? {
            if let NearbyEvent::KeyUnknown { connection, .. } = event {
                take.accept(connection)?;
            }
        }
        harness.step();
        assert!(Instant::now() < deadline, "never sent");
        std::thread::sleep(Duration::from_millis(5));
    }
    assert_eq!(harness.state().notice(), Some("1 record sent, 1 answered"));
    assert!(
        !shows(&harness, "The other app's code"),
        "the dialog closed"
    );
    take.close(&ben, &utc)?;
    assert_eq!(unsorted(&ben)?, ["Buy milk"]);
    Ok(())
}
