//! Legacy Contacts on the Backups page driven headless (obf-1201, ADR
//! 0066): one named from the Devices of people the user shares an Area
//! with, its Legacy Sheet saved at once, listed with where it stands with
//! the copy, removed after one question; none to name says why, and
//! without Backups the card says they come first.

// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, Utc};
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::backup::{self, Kdf, system_random, write_backup};
use oldbrainfix_core::lan::{Joining, answer_sync_inviting, apply_answer_as, sync_request_as};
use oldbrainfix_core::legacy;
use oldbrainfix_core::{AreaRole, Invite, OwnProfile, PairedDevice, Places, SigningKey, Store};
use oldbrainfix_gui::{App, Page};

type TestResult = Result<(), Box<dyn std::error::Error>>;

const CHEAP: Kdf = Kdf {
    memory: 64,
    iterations: 1,
    parallelism: 1,
};

/// A Device of the person `name`, its clock a second further at each
/// reading, so what is written later wins.
fn device(seed: u8, name: &str) -> Result<Store, Box<dyn std::error::Error>> {
    let start = DateTime::parse_from_rfc3339("2026-12-01T09:00:00Z")?.with_timezone(&Utc);
    let ticks = Arc::new(AtomicI64::new(0));
    let clock = Box::new(move || start + Duration::seconds(ticks.fetch_add(1, Ordering::SeqCst)));
    let store = Store::in_memory(clock, move || Ok(SigningKey::from_seed([seed; 32])))?;
    OwnProfile::new(&store).apply_defaults(name, None)?;
    Ok(store)
}

/// Ann, her Household shared with Ben as a Member, who joined it from
/// his phone: each keeps the other's Profile and key. Ann's store and
/// Ben's.
fn ann_and_ben() -> Result<(Store, Store), Box<dyn std::error::Error>> {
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
    ann.remember_device(&PairedDevice {
        id: ben.device_id()?,
        name: "Ben's phone".into(),
        fingerprint: String::new(),
        host: None,
        port: None,
        last_sync: ann.now(),
        shared: true,
    })?;
    Ok((ann, ben))
}

fn window(app: App) -> Harness<'static, App> {
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 1600.0))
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

/// Lets a click land: the dialog shows from its second frame.
fn settle(harness: &mut Harness<'_, App>) {
    harness.step();
    harness.step();
    harness.step();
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

/// Ann's window on the Backups page, Backups set up, the Legacy Sheet
/// saved to `sheet` when asked.
fn backups_of(
    ann: Store,
    sheet: std::path::PathBuf,
) -> Result<Harness<'static, App>, Box<dyn std::error::Error>> {
    backup::set_up(&ann, "correct horse", CHEAP, &mut system_random)?;
    let mut app = App::new(ann, "en");
    app.set_backup_dialogs(
        Box::new(move |title, name| {
            assert_eq!(title, "Save the Legacy Sheet");
            assert!(name.starts_with("oldbrainfix-legacy-sheet-"), "{name}");
            assert!(name.ends_with(".pdf"), "{name}");
            Some(sheet.clone())
        }),
        Box::new(|_| None),
    );
    app.open(Page::Backups);
    let mut harness = window(app);
    settle(&mut harness);
    Ok(harness)
}

#[test]
fn a_contact_is_named_its_sheet_saved_and_removed_after_one_question() -> TestResult {
    let (ann, ben) = ann_and_ben()?;
    let dir = tempfile::tempdir()?;
    let sheet = dir.path().join("sheet.pdf");
    let mut harness = backups_of(ann, sheet.clone())?;
    assert!(shows(&harness, "Legacy Contacts"));
    assert!(harness.state().store().legacy_contacts()?.is_empty());

    click(&mut harness, "Name a Legacy Contact…")?;
    // Ben's phone, by his name and the name it was paired with.
    assert!(shows(&harness, "Ben · Ben's phone"));
    click(&mut harness, "Name")?;

    let store = harness.state().store();
    let named = store.legacy_contacts()?;
    assert_eq!(named.len(), 1);
    let contact = named.first().ok_or("a contact")?;
    assert_eq!(contact.device, ben.device_id()?);
    // The Sheet is offered, and saved, at once: the Legacy key on it.
    let pdf = std::fs::read_to_string(&sheet)?;
    assert!(pdf.starts_with("%PDF-1.4"));
    let code = contact.sheet_code();
    let first: Vec<&str> = code.split('-').take(7).collect();
    assert!(pdf.contains(&format!("({}) Tj", first.join("-"))));
    assert!(pdf.contains("Legacy Sheet"));
    assert!(shows(&harness, "The Legacy Sheet is saved."));
    // Listed, with no copy yet, and without a folder no Backup offered.
    assert!(shows(&harness, "Ben · Ben's phone"));
    assert!(shows(&harness, "No copy yet"));
    assert!(shows(&harness, "Choose a folder for Backups above"));

    // A Backup, its copy sealed for Ben, and the copy handed to his
    // Device as the sync hands it.
    let copies = dir.path().join("legacy");
    std::fs::create_dir_all(&copies)?;
    let written = dir.path().join("backup.obfbackup");
    write_backup(store, &written, &mut system_random)?;
    legacy::make_copy(store, &written, &copies, &mut system_random)?;
    settle(&mut harness);
    assert!(shows(&harness, "Waiting to meet their Device"));
    let store = harness.state().store();
    let offer = legacy::offer_for(store, &ben.device_id()?, &copies)?.ok_or("an offer")?;
    let hash = offer
        .notice
        .get("hash")
        .and_then(|h| h.as_str())
        .ok_or("a hash")?;
    legacy::offer_sent(store, &ben.device_id()?, hash)?;
    settle(&mut harness);
    assert!(shows(&harness, "handed over"));

    // Saved again from the list.
    std::fs::remove_file(&sheet)?;
    click(&mut harness, "Save the Legacy Sheet")?;
    assert!(sheet.is_file());

    // Remove asks once; Cancel keeps the contact.
    click(&mut harness, "Remove")?;
    assert!(shows(
        &harness,
        "Remove Ben · Ben's phone as a Legacy Contact?"
    ));
    click(&mut harness, "Cancel")?;
    assert_eq!(harness.state().store().legacy_contacts()?.len(), 1);
    click(&mut harness, "Remove")?;
    click(&mut harness, "Remove")?;
    assert!(harness.state().store().legacy_contacts()?.is_empty());
    assert!(!shows(&harness, "Ben · Ben's phone"));
    // A Backup now makes the copy without him.
    assert!(harness.state().store().legacy_copy_stale()?);
    Ok(())
}

#[test]
fn a_backup_is_offered_while_the_copy_is_for_others() -> TestResult {
    let (ann, ben) = ann_and_ben()?;
    let dir = tempfile::tempdir()?;
    let folder = dir.path().join("backups");
    std::fs::create_dir_all(&folder)?;
    ann.set_backup_folder(Some(&folder.to_string_lossy()))?;
    let mut harness = backups_of(ann, dir.path().join("sheet.pdf"))?;
    assert!(!shows(
        &harness,
        "The next Backup brings the Legacy copy up to date."
    ));
    harness
        .state()
        .store()
        .name_legacy_contact(&ben.device_id()?, &mut system_random)?;
    settle(&mut harness);
    assert!(shows(
        &harness,
        "The next Backup brings the Legacy copy up to date."
    ));
    // Back up now on the Backups card and again under it.
    assert_eq!(harness.query_all_by_label("Back up now").count(), 2);
    Ok(())
}

#[test]
fn with_no_device_to_name_the_dialog_says_why() -> TestResult {
    let dir = tempfile::tempdir()?;
    let mut harness = backups_of(device(1, "Ann")?, dir.path().join("sheet.pdf"))?;
    click(&mut harness, "Name a Legacy Contact…")?;
    assert!(shows(
        &harness,
        "Only the Devices of people you share an Area with can be named."
    ));
    click(&mut harness, "Close")?;
    assert!(!shows(&harness, "Only the Devices of people"));
    assert!(harness.state().store().legacy_contacts()?.is_empty());
    Ok(())
}

#[test]
fn without_backups_the_card_says_they_come_first() -> TestResult {
    let (ann, _ben) = ann_and_ben()?;
    let mut app = App::new(ann, "en");
    app.open(Page::Backups);
    let mut harness = window(app);
    settle(&mut harness);
    assert!(shows(&harness, "Legacy Contacts"));
    assert!(shows(&harness, "Set up Backups above first."));
    assert!(!shows(&harness, "Name a Legacy Contact…"));
    Ok(())
}
