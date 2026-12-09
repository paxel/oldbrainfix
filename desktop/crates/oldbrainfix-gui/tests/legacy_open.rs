//! A Legacy copy held opened on the desktop (obf-1202, ADR 0066): the
//! Backups page lists it under "Legacies you hold"; a wrong key says so
//! and keeps what was typed, the right one opens it into a space of its
//! own in a window of its own, which shows its Areas apart from the
//! user's own; an Area of it is taken over into the user's own Notes,
//! its Routine left behind; nothing of the space rings; and Close, asked
//! once, deletes the space, the copy opening again.

// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::sync::atomic::{AtomicI64, AtomicU64, Ordering};

use chrono::{DateTime, Duration, NaiveDateTime, Utc};
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::backup::{self, Kdf, system_random, write_backup};
use oldbrainfix_core::lan::{Joining, answer_sync_inviting, apply_answer_as, sync_request_as};
use oldbrainfix_core::legacy;
use oldbrainfix_core::legacy_space;
use oldbrainfix_core::{
    Alarms, AreaRole, ClockTime, Day, Invite, Notes, OwnProfile, PairedDevice, Places, Recurrence,
    Routines, Schedule, SigningKey, Store,
};
use oldbrainfix_gui::alerts::Alerts;
use oldbrainfix_gui::l10n::L10n;
use oldbrainfix_gui::notify::{Recorded, RecordingNotifier};
use oldbrainfix_gui::{App, Page, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;
type Made<T> = Result<T, Box<dyn std::error::Error>>;

const CHEAP: Kdf = Kdf {
    memory: 64,
    iterations: 1,
    parallelism: 1,
};

fn utc(t: DateTime<Utc>) -> NaiveDateTime {
    t.naive_utc()
}

/// A Device of the person `name`, its clock a second further at each
/// reading, so what is written later wins.
fn device(seed: u8, name: &str) -> Made<Store> {
    let start = DateTime::parse_from_rfc3339("2026-12-01T09:00:00Z")?.with_timezone(&Utc);
    let ticks = Arc::new(AtomicI64::new(0));
    let clock = Box::new(move || start + Duration::seconds(ticks.fetch_add(1, Ordering::SeqCst)));
    let store = Store::in_memory(clock, move || Ok(SigningKey::from_seed([seed; 32])))?;
    OwnProfile::new(&store).apply_defaults(name, None)?;
    Ok(store)
}

fn remember(store: &Store, peer: &Store, name: &str) -> TestResult {
    store.remember_device(&PairedDevice {
        id: peer.device_id()?,
        name: name.into(),
        fingerprint: String::new(),
        host: None,
        port: None,
        last_sync: store.now(),
        shared: true,
    })?;
    Ok(())
}

/// Ann, who shares her Household with Ben, has Backups set up and named
/// him her Legacy Contact; her Area "Accounts" holds a Note and "Pills",
/// rung daily at noon. A Backup of hers, its Legacy copy handed to Ben's
/// Device as a sync hands it, into `held`. Ann's store, Ben's, the
/// Legacy key of his Sheet.
fn family(dir: &Path, held: &Path) -> Made<(Store, Store, String)> {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let house = Places::new(&ann).add_area("Household")?;
    let area = ann.share(&house.id)?;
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
    remember(&ann, &ben, "Ben's phone")?;
    remember(&ben, &ann, "Ann's desk")?;
    backup::set_up(&ann, "correct horse battery", CHEAP, &mut system_random)?;
    let accounts = Places::new(&ann).add_area("Accounts")?.id;
    let notes = Notes::new(&ann);
    notes.capture("Bank: account 1234", Some(&accounts), None)?;
    let pills = notes.capture("Pills", Some(&accounts), None)?;
    let rule = Recurrence::parse("FREQ=DAILY").map_err(|e| e.to_string())?;
    let noon = ClockTime::new(12, 0).ok_or("a time")?;
    let schedule = Schedule::new(Day::new(2026, 1, 1), &[noon], Some(rule)).ok_or("a schedule")?;
    Routines::new(&ann).spawn(&pills.id, &schedule)?;
    let contact = ann.name_legacy_contact(&ben.device_id()?, &mut system_random)?;

    let written = dir.join("one.obfbackup");
    write_backup(&ann, &written, &mut system_random)?;
    legacy::make_copy(&ann, &written, dir, &mut system_random)?;
    let to = ben.device_id()?;
    let offer = legacy::offer_for(&ann, &to, dir)?.ok_or("a copy for Ben")?;
    legacy::take_copy(&ben, &offer.notice, &offer.path, held)?.ok_or("Ben takes the copy")?;
    let hash = offer
        .notice
        .get("hash")
        .and_then(|h| h.as_str())
        .ok_or("a hash")?;
    legacy::offer_sent(&ann, &to, hash)?;
    Ok((ann, ben, contact.sheet_code()))
}

fn window(app: App) -> Harness<'static, App> {
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1400.0, 1600.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    harness.step();
    harness
}

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label_contains(label).next().is_some()
}

/// Lets a click land: a dialog shows from its second frame.
fn settle(harness: &mut Harness<'_, App>) {
    for _ in 0..4 {
        harness.step();
    }
}

/// Clicks the last widget labelled `label`: the dialog's, over the page.
fn click(harness: &mut Harness<'_, App>, label: &str) -> TestResult {
    harness
        .query_all_by_label(label)
        .last()
        .ok_or_else(|| format!("no {label}"))?
        .click_accesskit();
    settle(harness);
    Ok(())
}

/// Types `text` over what the Legacy key's field holds.
fn type_key(harness: &mut Harness<'_, App>, text: &str) {
    // The dialog's one field: its placeholder only while it is empty.
    if let Some(field) = harness
        .query_all_by_role(egui::accesskit::Role::TextInput)
        .last()
    {
        field.click();
    }
    settle(harness);
    harness.key_press_modifiers(egui::Modifiers::COMMAND, egui::Key::A);
    settle(harness);
    harness.get_by(|n| n.is_focused()).type_text(text);
    settle(harness);
}

/// Steps until `done` holds, the copy being opened on its thread.
fn until(harness: &mut Harness<'_, App>, done: impl Fn(&Harness<'_, App>) -> bool) -> TestResult {
    for _ in 0..500 {
        harness.step();
        if done(harness) {
            settle(harness);
            return Ok(());
        }
        std::thread::sleep(std::time::Duration::from_millis(20));
    }
    Err("it never came".into())
}

/// Ben's window on the Backups page, his app's directory under `dir`
/// holding Ann's copy; Ann's store, the Legacy key and that directory.
fn bens_backups(dir: &Path) -> Made<(Harness<'static, App>, Store, String, PathBuf)> {
    let (ann_dir, app_dir) = (dir.join("ann"), dir.join("app"));
    let held = app_dir.join("legacy-held");
    std::fs::create_dir_all(&ann_dir)?;
    std::fs::create_dir_all(&held)?;
    let (ann, ben, key) = family(&ann_dir, &held)?;
    let mut app = App::new(ben, "en");
    app.set_legacy_dir(&app_dir);
    app.open(Page::Backups);
    let mut harness = window(app);
    settle(&mut harness);
    Ok((harness, ann, key, app_dir))
}

/// Opens Ann's copy with `key` from the Backups page.
fn open_with(harness: &mut Harness<'_, App>, key: &str) -> TestResult {
    click(harness, "Open…")?;
    type_key(harness, key);
    click(harness, "Open")?;
    until(harness, |h| h.state().space_windows().len() == 1)
}

#[test]
fn a_copy_held_opens_with_its_key_into_a_space_of_its_own() -> TestResult {
    let dir = tempfile::tempdir()?;
    let (mut harness, _ann, key, app_dir) = bens_backups(dir.path())?;
    // Listed with whose it is and when its Backup was made.
    assert!(shows(&harness, "Legacies you hold"));
    assert!(shows(&harness, "Backup of "));
    assert!(harness.query_all_by_label("Ann").next().is_some());

    // A wrong key says so under the field, what was typed kept, and
    // leaves nothing behind.
    click(&mut harness, "Open…")?;
    assert!(shows(&harness, "Open the Legacy of Ann"));
    type_key(&mut harness, "not a Sheet");
    click(&mut harness, "Open")?;
    until(&mut harness, |h| {
        shows(h, "This key does not open the copy on this computer.")
    })?;
    assert!(harness.query_all_by_value("not a Sheet").next().is_some());
    assert!(harness.state().space_windows().is_empty());
    let spaces = app_dir.join("legacy-open");
    assert_eq!(std::fs::read_dir(&spaces)?.count(), 0);

    // The right one opens it: a window of its own, its band saying what
    // it is, its Areas apart from Ben's own.
    type_key(&mut harness, &key);
    assert!(!shows(
        &harness,
        "This key does not open the copy on this computer."
    ));
    click(&mut harness, "Open")?;
    until(&mut harness, |h| h.state().space_windows().len() == 1)?;
    assert!(!shows(&harness, "Open the Legacy of Ann"));
    let state = harness.state();
    let space = state.space_windows().into_iter().next().ok_or("a window")?;
    assert_eq!(space.legacy_space_name(), Some("Legacy of Ann"));
    assert!(space.store().is_legacy_space()?);
    let names: Vec<String> = Places::new(space.store())
        .areas()?
        .into_iter()
        .map(|a| a.name)
        .collect();
    assert!(names.contains(&"Accounts".to_string()), "{names:?}");
    let own: Vec<String> = Places::new(state.store())
        .areas()?
        .into_iter()
        .map(|a| a.name)
        .collect();
    assert!(!own.contains(&"Accounts".to_string()), "{own:?}");
    assert!(shows(
        &harness,
        "Legacy of Ann: nothing here syncs or rings."
    ));
    assert!(shows(&harness, "Accounts"));
    // The card lists it as a space now, with Open and Close….
    assert!(!shows(&harness, "Open…"));
    assert!(shows(&harness, "Opened "));
    assert!(shows(&harness, "Close…"));
    let listed = legacy_space::spaces(harness.state().store(), &spaces)?;
    assert_eq!(listed.len(), 1);
    Ok(())
}

#[test]
fn an_area_taken_over_comes_into_ones_own_notes_and_nothing_of_the_space_rings() -> TestResult {
    let dir = tempfile::tempdir()?;
    let (mut harness, ann, key, _) = bens_backups(dir.path())?;
    open_with(&mut harness, &key)?;
    harness.state_mut().close_page();
    settle(&mut harness);

    // No Area shown: how to take one over.
    assert!(shows(&harness, "Pick one of its Areas on the left"));
    let accounts = {
        let space = harness.state().space_windows();
        let space = space.first().ok_or("a window")?;
        Places::new(space.store())
            .areas()?
            .into_iter()
            .find(|a| a.name == "Accounts")
            .ok_or("Accounts")?
            .id
    };
    harness
        .state_mut()
        .space_window_mut(0)
        .ok_or("a window")?
        .select(Selection::Place(accounts));
    settle(&mut harness);
    click(&mut harness, "Take “Accounts” over into my Notes")?;

    // A new Area of Ben's, its Notes with it, the Routine left behind.
    let own = harness.state().store();
    let area = Places::new(own)
        .areas()?
        .into_iter()
        .find(|a| a.name == "Accounts")
        .ok_or("Accounts taken over")?;
    let mut texts: Vec<String> = Notes::new(own)
        .all()?
        .into_iter()
        .filter(|n| n.place.as_deref() == Some(area.id.as_str()))
        .map(|n| n.text)
        .collect();
    texts.sort();
    assert_eq!(texts, vec!["Bank: account 1234", "Pills"]);
    assert!(Routines::new(own).all()?.is_empty());
    let space = harness.state().space_windows();
    let space = space.first().ok_or("a window")?;
    assert_eq!(
        space.notice(),
        Some("The Area “Accounts” is now in your Notes.")
    );
    // The space stays as it was, its Routine in it.
    assert_eq!(Routines::new(space.store()).all()?.len(), 1);

    // Ann's Routine rings on her Device; the space plans no alarm, and
    // the alarm layer run over it shows nothing.
    assert!(!Alarms::new(&ann).plan(&utc)?.is_empty());
    assert!(Alarms::new(space.store()).plan(&utc)?.is_empty());
    assert!(Alarms::new(space.store()).heads_ups(&utc)?.is_empty());
    let record = RecordingNotifier::default();
    let mut alerts = Alerts::new(
        Box::new(record.clone()),
        L10n::new("en"),
        Arc::new(AtomicU64::new(0)),
    );
    alerts.tick(space.store(), &utc)?;
    alerts.tick(space.store(), &utc)?;
    let shown = record
        .take()
        .into_iter()
        .filter(|r| matches!(r, Recorded::Shown(_)))
        .count();
    assert_eq!(shown, 0);
    Ok(())
}

#[test]
fn close_asks_once_and_deletes_the_space_the_copy_opening_again() -> TestResult {
    let dir = tempfile::tempdir()?;
    let (mut harness, _ann, key, app_dir) = bens_backups(dir.path())?;
    open_with(&mut harness, &key)?;
    let spaces = app_dir.join("legacy-open");

    // Cancel keeps it.
    click(&mut harness, "Close…")?;
    assert!(shows(&harness, "Close Legacy of Ann?"));
    click(&mut harness, "Cancel")?;
    assert_eq!(harness.state().space_windows().len(), 1);
    assert_eq!(
        legacy_space::spaces(harness.state().store(), &spaces)?.len(),
        1
    );

    // Close takes its window and its files with it.
    click(&mut harness, "Close…")?;
    click(&mut harness, "Close")?;
    assert!(harness.state().space_windows().is_empty());
    assert!(legacy_space::spaces(harness.state().store(), &spaces)?.is_empty());
    assert_eq!(std::fs::read_dir(&spaces)?.count(), 0);
    // The copy is held still, and opens again.
    assert!(shows(&harness, "Open…"));
    open_with(&mut harness, &key)?;
    assert_eq!(harness.state().space_windows().len(), 1);
    Ok(())
}
