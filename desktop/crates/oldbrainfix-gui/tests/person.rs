//! Another person's Profile in the window (ADR 0017, #52): it opens from
//! their picture on a card, in an Area's people and on a Sent Item;
//! it shows their own name, picture, code and verified state, compares
//! codes, and keeps a name and picture for the user alone, which every
//! view shows; the Profile page lists People. A person is blocked from
//! their Profile or a Sent Item's preview and listed in a folded
//! "Blocked" section of People (#90).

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
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, Utc};
use egui::accesskit::Role;
use egui_kittest::Harness;
use egui_kittest::kittest::{NodeT, Queryable};
use oldbrainfix_core::lan::{
    Joining, answer_sync, answer_sync_inviting, apply_answer_as, sync_request, sync_request_as,
};
use oldbrainfix_core::{
    AreaAccess, AreaRole, Invite, Notes, OwnProfile, PairedDevice, PersonFilter, Places,
    SigningKey, Store, profile,
};
use oldbrainfix_gui::{App, Page, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// One clock for both Devices, a second further per read.
fn device(
    seed: u8,
    name: &str,
    ticks: &Arc<AtomicI64>,
) -> Result<Store, Box<dyn std::error::Error>> {
    let start = DateTime::parse_from_rfc3339("2026-03-01T09:00:00Z")?.with_timezone(&Utc);
    let ticks = ticks.clone();
    let clock = Box::new(move || start + Duration::seconds(ticks.fetch_add(1, Ordering::SeqCst)));
    let store = Store::in_memory(clock, move || Ok(SigningKey::from_seed([seed; 32])))?;
    let own = OwnProfile::new(&store);
    own.apply_defaults("Device", None)?;
    own.rename(name)?;
    Ok(store)
}

/// Ann's Household shared with Ben as a Member, and Ben's Note in it
/// synced to Ann.
struct Shared {
    ann: Store,
    ben: Store,
    area: String,
    /// Ben's Profile id.
    ben_id: String,
}

fn shared() -> Result<Shared, Box<dyn std::error::Error>> {
    let ticks = Arc::new(AtomicI64::new(0));
    let ann = device(1, "Ann", &ticks)?;
    let ben = device(2, "Ben", &ticks)?;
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
        area: area.clone(),
        role: AreaRole::Member,
    };
    let (answer, _) =
        answer_sync_inviting(&ann, &request, "Desk", Some(&invite))?.ok_or("an answer")?;
    apply_answer_as(&ben, &answer, true, None)?;
    for (store, peer) in [(&ann, &ben), (&ben, &ann)] {
        store.remember_device(&PairedDevice {
            id: peer.device_id()?,
            name: String::new(),
            fingerprint: String::new(),
            host: None,
            port: None,
            last_sync: store.now(),
            shared: true,
        })?;
    }
    Notes::new(&ben).capture("Ben buys bread", Some(&area), None)?;
    let request = sync_request(&ben, &ann.version_vector()?, "Phone", &ann.device_id()?, "")?;
    let (answer, _) = answer_sync(&ann, &request, "Desk")?.ok_or("an answer")?;
    apply_answer_as(&ben, &answer, true, None)?;
    let ben_id = OwnProfile::new(&ben).get()?.ok_or("a Profile")?.id;
    Ok(Shared {
        ann,
        ben,
        area,
        ben_id,
    })
}

fn window(app: App) -> Harness<'static, App> {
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
    harness
}

fn app(store: Store, selection: Selection) -> App {
    let mut app = App::new(store, "en");
    app.set_sync_host(Some(IpAddr::V4(Ipv4Addr::LOCALHOST)), "Desk");
    app.select(selection);
    app
}

/// The window over `store` with People open over it (#145).
fn people(store: Store) -> App {
    let mut app = app(store, Selection::Agenda);
    app.open(Page::People);
    app
}

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label_contains(label).next().is_some()
}

/// Clicks the last widget labelled `label`: a dialog's, over the
/// window's.
fn click(harness: &mut Harness<'_, App>, label: &str) {
    harness
        .get_all_by_label(label)
        .last()
        .expect(label)
        .click_accesskit();
    harness.run();
}

/// Types `text` into the field labelled `label` and leaves it.
fn type_into(harness: &mut Harness<'_, App>, label: &str, text: &str) {
    harness
        .get_by_role_and_label(Role::TextInput, label)
        .click();
    harness.run();
    harness
        .get_by_role_and_label(Role::TextInput, label)
        .type_text(text);
    harness.run();
    harness.key_press(egui::Key::Tab);
    harness.run();
}

#[test]
fn a_picture_on_a_card_opens_the_persons_profile_not_the_note() -> TestResult {
    let Shared {
        ann, area, ben_id, ..
    } = shared()?;
    let code = ann.person_code(&ben_id)?.ok_or("a code")?;
    let mut harness = window(app(ann, Selection::Place(area)));
    assert!(shows(&harness, "Written by Ben"));
    harness
        .get_by_role_and_label(Role::Button, "Open the Profile of Ben")
        .click();
    harness.run();
    assert_eq!(harness.state().selected_note(), None);
    assert!(shows(&harness, "Name and picture for me"));
    assert!(shows(&harness, &code));
    assert!(shows(&harness, "Not verified"));
    // Its field, the name for me, takes the keyboard as it opens (#277).
    let typing = harness.get_by(|n| n.is_focused());
    assert_eq!(
        typing.accesskit_node().label().as_deref(),
        Some("Name for me")
    );

    // A name for Ann alone: the card shows it once the Profile closes.
    type_into(&mut harness, "Name for me", "Mum");
    assert_eq!(harness.state().store().person_shown(&ben_id)?.name, "Mum");
    click(&mut harness, "Close");
    assert!(!shows(&harness, "Name and picture for me"));
    assert!(shows(&harness, "Written by Mum"));
    // Their own name stays theirs.
    assert_eq!(harness.state().store().person_theirs(&ben_id)?.name, "Ben");
    Ok(())
}

#[test]
fn codes_compared_there_mark_the_profile_verified() -> TestResult {
    let Shared {
        ann, area, ben_id, ..
    } = shared()?;
    let mut harness = window(app(ann, Selection::Place(area)));
    harness
        .get_by_role_and_label(Role::Button, "Open the Profile of Ben")
        .click();
    harness.run();
    click(&mut harness, "Compare codes");
    click(&mut harness, "Codes differ");
    assert!(shows(&harness, "The codes differ"));
    assert!(!harness.state().store().person_verified(&ben_id)?);
    click(&mut harness, "Compare codes");
    click(&mut harness, "Codes match");
    assert!(harness.state().store().person_verified(&ben_id)?);
    assert!(shows(&harness, "Verified: code compared in person."));
    assert!(!shows(&harness, "Compare codes"));
    Ok(())
}

#[test]
fn the_picture_for_me_is_a_square_the_user_picks() -> TestResult {
    let Shared {
        ann, area, ben_id, ..
    } = shared()?;
    let dir = tempfile::tempdir()?;
    let file = dir.path().join("mum.png");
    let image = image::RgbImage::from_fn(300, 200, |x, _| image::Rgb([x as u8, 0, 255]));
    image::DynamicImage::ImageRgb8(image).save(&file)?;
    let mut app = app(ann, Selection::Place(area));
    app.set_picture_picker(Box::new(move |_| Some(file.clone())));
    let mut harness = window(app);
    harness
        .get_by_role_and_label(Role::Button, "Open the Profile of Ben")
        .click();
    harness.run();
    click(&mut harness, "Choose a picture");
    assert!(shows(&harness, "Choose the square"));
    click(&mut harness, "Use this part");
    let store = harness.state().store();
    let picture = store
        .person_override(&ben_id)?
        .and_then(|o| o.picture)
        .ok_or("a picture")?;
    assert_eq!(profile::picture_size(&picture), Some((256, 256)));
    assert_eq!(store.person_theirs(&ben_id)?.picture, None);
    assert!(shows(&harness, "Name and picture for me"));
    click(&mut harness, "Use their own picture");
    assert_eq!(harness.state().store().person_override(&ben_id)?, None);
    Ok(())
}

#[test]
fn an_areas_people_open_their_profile() -> TestResult {
    let Shared { ann, ben_id, .. } = shared()?;
    ann.set_override_name(&ben_id, "Mum")?;
    let mut harness = window(app(ann, Selection::All));
    harness
        .get_by_role_and_label(Role::Button, "Household")
        .click_secondary();
    harness.run();
    // The people are on Share with people… (obf-1014).
    harness.get_by_label("Share with people…").click();
    harness.run();
    assert!(shows(&harness, "Ann (you)"));
    assert!(shows(&harness, "Mum"));
    assert!(harness.query_by_label("Open the Profile of Ann").is_none());
    click(&mut harness, "Open the Profile of Mum");
    assert!(shows(&harness, "Name and picture for me"));
    // Closing it shows the people again.
    click(&mut harness, "Close");
    assert!(shows(&harness, "Ann (you)"));
    Ok(())
}

#[test]
fn people_lists_every_stored_profile() -> TestResult {
    let Shared { ann, ben_id, .. } = shared()?;
    ann.set_override_name(&ben_id, "Mum")?;
    let mut harness = window(people(ann));
    assert!(shows(&harness, "People"));
    click(&mut harness, "Open the Profile of Mum");
    assert!(shows(&harness, "Name and picture for me"));
    // Their own name heads it.
    assert!(shows(&harness, "Ben"));

    let ticks = Arc::new(AtomicI64::new(0));
    let alone = window(people(device(5, "Cid", &ticks)?));
    assert!(shows(&alone, "Nobody yet."));
    Ok(())
}

#[test]
fn a_sent_items_sender_opens_their_profile_once_kept() -> TestResult {
    let Shared {
        ann, ben, ben_id, ..
    } = shared()?;
    let note = Notes::new(&ben).capture("Dentist", None, None)?;
    let bytes = ben.send_note(&note.id, None, false)?;
    let dir = tempfile::tempdir()?;
    let path = dir.path().join("from-ben.oldbrain");
    std::fs::write(&path, &bytes)?;
    let mut harness = window(app(ann, Selection::All));
    harness.input_mut().dropped_files =
        vec![std::sync::Arc::new(Dropped(path)) as egui::DroppedFileHandle];
    harness.run();
    assert!(shows(&harness, "From Ben"));
    click(&mut harness, "Open the Profile of Ben");
    type_into(&mut harness, "Name for me", "Mum");
    click(&mut harness, "Close");
    // Back on the preview, the sender as Ann sees him now.
    assert!(shows(&harness, "From Mum"));
    assert_eq!(harness.state().store().person_shown(&ben_id)?.name, "Mum");

    // Never met: nothing to open before accepting.
    let ticks = Arc::new(AtomicI64::new(0));
    let mut alone = window(app(device(5, "Cid", &ticks)?, Selection::All));
    let again = dir.path().join("again.oldbrain");
    std::fs::write(&again, &bytes)?;
    alone.input_mut().dropped_files =
        vec![std::sync::Arc::new(Dropped(again)) as egui::DroppedFileHandle];
    alone.run();
    assert!(shows(&alone, "From Ben"));
    assert!(alone.query_by_label("Open the Profile of Ben").is_none());
    Ok(())
}

/// Clicks the widget with the role `role` labelled `label`.
fn press(harness: &mut Harness<'_, App>, role: Role, label: &str) {
    harness.get_by_role_and_label(role, label).click();
    harness.run();
}

/// Ben's Note as Ann's window shows it, and one of Ann's own beside it.
fn two_notes(shared: &Shared) -> Result<(String, String), Box<dyn std::error::Error>> {
    let mine = Notes::new(&shared.ann).capture("Ann buys milk", Some(&shared.area), None)?;
    let theirs = Notes::new(&shared.ann)
        .all()?
        .into_iter()
        .find(|n| n.text == "Ben buys bread")
        .ok_or("Ben's Note")?;
    Ok((mine.id, theirs.id))
}

#[test]
fn their_notes_on_a_profile_shows_all_notes_with_only_theirs() -> TestResult {
    let shared = shared()?;
    let (mine, theirs) = two_notes(&shared)?;
    let Shared {
        ann, area, ben_id, ..
    } = shared;
    let mut harness = window(app(ann, Selection::Place(area)));
    press(&mut harness, Role::Button, "Open the Profile of Ben");
    press(&mut harness, Role::Button, "Their Notes");
    assert!(!shows(&harness, "Name and picture for me"));
    assert_eq!(harness.state().selection(), &Selection::All);
    assert_eq!(
        harness.state().people_filter(),
        &PersonFilter::person(&ben_id)
    );
    assert_eq!(harness.state().shown_notes(), vec![theirs.clone()]);
    // Ben as a chip with ✕ beside "Show Notes by…" (obf-1064).
    let chip = |harness: &Harness<'_, App>| {
        harness
            .query_all_by_role_and_label(Role::Button, "Ben")
            .next()
            .is_some()
    };
    assert!(chip(&harness));
    // Taking Ben out shows everybody's again.
    press(&mut harness, Role::Button, "Ben");
    assert!(harness.state().people_filter().is_everyone());
    assert!(!chip(&harness));
    let mut shown = harness.state().shown_notes();
    shown.sort();
    let mut both = vec![mine, theirs];
    both.sort();
    assert_eq!(shown, both);
    Ok(())
}

#[test]
fn the_person_filter_ticks_me_and_people_and_combines_with_the_search() -> TestResult {
    let shared = shared()?;
    let (mine, theirs) = two_notes(&shared)?;
    let unsorted = Notes::new(&shared.ann)
        .capture("Call the bank", None, None)?
        .id;
    let mut harness = window(app(shared.ann, Selection::Place(shared.area.clone())));
    press(&mut harness, Role::Button, "Show Notes by…");
    press(&mut harness, Role::CheckBox, "Me");
    assert_eq!(harness.state().shown_notes(), vec![mine.clone()]);
    // The menu stays open while people are ticked.
    press(&mut harness, Role::CheckBox, "Ben");
    assert_eq!(harness.state().shown_notes().len(), 2);
    press(&mut harness, Role::CheckBox, "Me");
    assert_eq!(harness.state().shown_notes(), vec![theirs.clone()]);
    harness.state_mut().set_query("milk");
    harness.run();
    assert!(harness.state().shown_notes().is_empty());
    harness.state_mut().set_query("bread");
    harness.run();
    assert_eq!(harness.state().shown_notes(), vec![theirs]);
    // Still open; "Everyone" closes it.
    press(&mut harness, Role::Button, "Everyone");
    assert!(harness.query_by_label("Everyone").is_none());
    assert!(harness.state().people_filter().is_everyone());
    // Each view has a filter of its own: Unsorted starts with everyone's.
    press(&mut harness, Role::Button, "Show Notes by…");
    press(&mut harness, Role::CheckBox, "Ben");
    assert!(!harness.state().people_filter().is_everyone());
    // Leaving closes the menu, as the click on the sidebar would.
    harness.key_press(egui::Key::Escape);
    harness.run();
    harness.state_mut().select(Selection::Unsorted);
    harness.run();
    assert!(harness.state().people_filter().is_everyone());
    assert_eq!(harness.state().shown_notes(), vec![unsorted.clone()]);
    press(&mut harness, Role::Button, "Show Notes by…");
    press(&mut harness, Role::CheckBox, "Ben");
    assert!(harness.state().shown_notes().is_empty());
    press(&mut harness, Role::CheckBox, "Ben");
    press(&mut harness, Role::CheckBox, "Me");
    assert_eq!(harness.state().shown_notes(), vec![unsorted]);
    Ok(())
}

/// Ben's Note sent to Ann, dropped onto Ann's window: its preview shows.
fn preview_from_ben(
    shared: Shared,
) -> Result<(Harness<'static, App>, tempfile::TempDir), Box<dyn std::error::Error>> {
    let note = Notes::new(&shared.ben).capture("Dentist", None, None)?;
    let bytes = shared.ben.send_note(&note.id, None, false)?;
    let dir = tempfile::tempdir()?;
    let mut harness = window(app(shared.ann, Selection::All));
    drop_bytes(&mut harness, &dir, "from-ben.oldbrain", &bytes)?;
    assert!(shows(&harness, "From Ben"));
    Ok((harness, dir))
}

/// Drops `bytes` as the file `name` onto the window.
fn drop_bytes(
    harness: &mut Harness<'_, App>,
    dir: &tempfile::TempDir,
    name: &str,
    bytes: &[u8],
) -> TestResult {
    let path = dir.path().join(name);
    std::fs::write(&path, bytes)?;
    harness.input_mut().dropped_files =
        vec![std::sync::Arc::new(Dropped(path)) as egui::DroppedFileHandle];
    harness.run();
    Ok(())
}

#[test]
fn blocking_from_a_profile_deletes_their_notes_and_folds_them_into_blocked() -> TestResult {
    let Shared { ann, ben_id, .. } = shared()?;
    let mut harness = window(people(ann));
    click(&mut harness, "Open the Profile of Ben");
    click(&mut harness, "Block");
    assert!(shows(&harness, "Block Ben?"));
    assert!(shows(&harness, "A shared folder can still hold"));
    // Cancel goes back to the Profile, nothing blocked.
    click(&mut harness, "Cancel");
    assert!(shows(&harness, "Name and picture for me"));
    assert!(!harness.state().store().is_blocked(&ben_id)?);

    click(&mut harness, "Block");
    click(&mut harness, "Block");
    let store = harness.state().store();
    assert!(store.is_blocked(&ben_id)?);
    assert!(
        Notes::new(store)
            .all()?
            .iter()
            .all(|n| n.text != "Ben buys bread")
    );
    // The Profile stays open and says so.
    assert!(shows(&harness, "Blocked: nothing they write is kept"));
    assert!(harness.query_by_label("Unblock").is_some());
    click(&mut harness, "Close");

    // People leaves him out; the "Blocked" fold lists him, closed first.
    assert!(harness.query_by_label("Blocked").is_some());
    assert!(harness.query_by_label("Open the Profile of Ben").is_none());
    assert!(!shows(&harness, "Nobody yet."));
    click(&mut harness, "Blocked");
    assert_eq!(
        harness.state().store().local_setting("peopleBlockedOpen")?,
        Some("true".to_string())
    );
    click(&mut harness, "Open the Profile of Ben");
    click(&mut harness, "Unblock");
    assert!(shows(&harness, "Unblock Ben?"));
    click(&mut harness, "Unblock");
    assert!(!harness.state().store().is_blocked(&ben_id)?);
    assert!(harness.query_by_label("Block").is_some());
    click(&mut harness, "Close");
    assert!(harness.query_by_label("Blocked").is_none());
    assert!(harness.query_by_label("Open the Profile of Ben").is_some());
    Ok(())
}

#[test]
fn the_blocked_fold_stays_as_left() -> TestResult {
    let Shared { ann, ben_id, .. } = shared()?;
    ann.block_person(&ben_id, false)?;
    ann.set_local_setting("peopleBlockedOpen", "true")?;
    let mut harness = window(people(ann));
    assert!(harness.query_by_label("Open the Profile of Ben").is_some());
    click(&mut harness, "Blocked");
    assert!(harness.query_by_label("Open the Profile of Ben").is_none());
    assert_eq!(
        harness.state().store().local_setting("peopleBlockedOpen")?,
        Some("false".to_string())
    );
    Ok(())
}

#[test]
fn blocking_a_manager_leaves_the_areas_they_manage() -> TestResult {
    let Shared { ann, ben, area, .. } = shared()?;
    let ann_id = OwnProfile::new(&ann).get()?.ok_or("a Profile")?.id;
    let mut harness = window(people(ben));
    click(&mut harness, "Open the Profile of Ann");
    click(&mut harness, "Block");
    assert!(shows(
        &harness,
        "and you leave Household, which they manage"
    ));
    click(&mut harness, "Block and leave");
    let store = harness.state().store();
    assert!(store.is_blocked(&ann_id)?);
    assert!(store.areas_to_leave_for_blocking(&ann_id)?.is_empty());
    assert_eq!(store.access_in(&area, None)?, AreaAccess::None);
    Ok(())
}

#[test]
fn decline_and_block_in_a_preview_blocks_the_sender_and_refuses_their_items() -> TestResult {
    let shared = shared()?;
    let ben_id = shared.ben_id.clone();
    let note = Notes::new(&shared.ben).capture("Plumber", None, None)?;
    let again = shared.ben.send_note(&note.id, None, false)?;
    let (mut harness, dir) = preview_from_ben(shared)?;
    click(&mut harness, "Decline and block");
    assert!(shows(&harness, "Block Ben?"));
    // Cancel shows the preview again.
    click(&mut harness, "Cancel");
    assert!(shows(&harness, "From Ben"));
    click(&mut harness, "Decline and block");
    click(&mut harness, "Block");
    assert!(!harness.state().previewing());
    assert_eq!(
        harness.state().notice(),
        Some("Declined and blocked: nothing was kept.")
    );
    let store = harness.state().store();
    assert!(store.is_blocked(&ben_id)?);
    assert!(Notes::new(store).all()?.iter().all(|n| n.text != "Dentist"));

    // Another item of his shows nothing.
    drop_bytes(&mut harness, &dir, "again.oldbrain", &again)?;
    assert!(!harness.state().previewing());
    assert_eq!(harness.state().notice(), Some("The file was not taken."));
    // The click says why and what to do.
    click(&mut harness, "The file was not taken.");
    assert!(shows(&harness, "File not taken"));
    assert!(shows(
        &harness,
        "This file comes from a person you blocked."
    ));
    assert!(shows(&harness, "unblock them on their Profile"));
    assert_eq!(harness.state().notice(), None);
    Ok(())
}

#[test]
fn a_preview_whose_sender_is_blocked_meanwhile_is_not_accepted() -> TestResult {
    let shared = shared()?;
    let ben_id = shared.ben_id.clone();
    let (mut harness, _dir) = preview_from_ben(shared)?;
    harness.state().store().block_person(&ben_id, false)?;
    click(&mut harness, "Accept");
    assert!(!harness.state().previewing());
    assert_eq!(harness.state().notice(), Some("The file was not taken."));
    let store = harness.state().store();
    assert!(Notes::new(store).all()?.iter().all(|n| n.text != "Dentist"));
    Ok(())
}

#[test]
fn blocking_from_the_senders_profile_closes_the_preview() -> TestResult {
    let shared = shared()?;
    let ben_id = shared.ben_id.clone();
    let (mut harness, _dir) = preview_from_ben(shared)?;
    click(&mut harness, "Open the Profile of Ben");
    click(&mut harness, "Block");
    click(&mut harness, "Block");
    assert!(harness.state().store().is_blocked(&ben_id)?);
    click(&mut harness, "Close");
    assert!(!harness.state().previewing());
    assert_eq!(harness.state().notice(), Some("The file was not taken."));
    Ok(())
}

#[test]
fn ones_own_sent_item_offers_no_block() -> TestResult {
    let Shared { ann, .. } = shared()?;
    let note = Notes::new(&ann).capture("Mine", None, None)?;
    let bytes = ann.send_note(&note.id, None, false)?;
    let dir = tempfile::tempdir()?;
    let mut harness = window(app(ann, Selection::All));
    drop_bytes(&mut harness, &dir, "mine.oldbrain", &bytes)?;
    assert!(harness.state().previewing());
    assert!(harness.query_by_label("Decline and block").is_none());
    Ok(())
}

/// Ann's window on the Household showing only Ben's Notes.
fn only_ben(area: &str, ann: Store) -> Harness<'static, App> {
    let mut harness = window(app(ann, Selection::Place(area.to_string())));
    press(&mut harness, Role::Button, "Show Notes by…");
    press(&mut harness, Role::CheckBox, "Ben");
    harness.key_press(egui::Key::Escape);
    harness.run();
    harness
}

/// Whether the top says a Note just made is hidden by the filter.
fn says_hidden(harness: &Harness<'_, App>) -> bool {
    harness
        .query_all_by(|n| n.value().as_deref() == Some("Made, hidden by the filter"))
        .next()
        .is_some()
}

/// "+" ▸ `kind`, then `text` typed where the keyboard is.
fn plus(harness: &mut Harness<'_, App>, kind: &str, text: &str) {
    press(harness, Role::Button, "Add here");
    click(harness, kind);
    // The Note dialog's text takes the keyboard a frame after it opened.
    harness.run();
    harness.get_by(|n| n.is_focused()).type_text(text);
    harness.run();
}

/// "+" ▸ Note, which opens the Note dialog in an Area (obf-1140), `text`
/// typed into it and the dialog closed again, as Esc closes it.
fn plus_note(harness: &mut Harness<'_, App>, text: &str) {
    plus(harness, "Note", text);
    assert!(harness.state().note_open());
    harness.key_press(egui::Key::Escape);
    harness.run();
    assert!(!harness.state().note_open());
}

fn note_named(store: &Store, text: &str) -> Result<String, Box<dyn std::error::Error>> {
    Ok(Notes::new(store)
        .all()?
        .into_iter()
        .find(|n| n.text == text)
        .ok_or("the Note")?
        .id)
}

#[test]
fn plus_stays_under_the_filter_and_show_clears_it_for_the_note_made() -> TestResult {
    let shared = shared()?;
    let (_, theirs) = two_notes(&shared)?;
    let mut harness = only_ben(&shared.area, shared.ann);
    assert_eq!(harness.state().shown_notes(), vec![theirs]);
    plus_note(&mut harness, "Ann waters the plants");
    assert!(!harness.state().quick_note_open());
    let made = note_named(harness.state().store(), "Ann waters the plants")?;
    assert!(!harness.state().shown_notes().contains(&made));
    assert!(says_hidden(&harness));
    press(&mut harness, Role::Button, "Show");
    assert!(harness.state().people_filter().is_everyone());
    assert!(harness.state().shown_notes().contains(&made));
    assert!(!says_hidden(&harness));
    Ok(())
}

#[test]
fn a_note_made_that_the_filter_keeps_says_nothing() -> TestResult {
    let shared = shared()?;
    two_notes(&shared)?;
    let mut harness = window(app(shared.ann, Selection::Place(shared.area)));
    press(&mut harness, Role::Button, "Show Notes by…");
    press(&mut harness, Role::CheckBox, "Me");
    harness.key_press(egui::Key::Escape);
    harness.run();
    plus_note(&mut harness, "Ann waters the plants");
    let made = note_named(harness.state().store(), "Ann waters the plants")?;
    assert!(harness.state().shown_notes().contains(&made));
    assert!(!says_hidden(&harness));
    Ok(())
}

#[test]
fn a_hidden_checklist_opens_as_usual_and_the_top_says_so_after_for_ten_seconds() -> TestResult {
    let shared = shared()?;
    two_notes(&shared)?;
    let mut harness = only_ben(&shared.area, shared.ann);
    plus(&mut harness, "Checklist", "Packing");
    click(&mut harness, "Create");
    let made = note_named(harness.state().store(), "Packing")?;
    assert!(harness.state().note_open());
    assert_eq!(harness.state().selected_note(), Some(made.as_str()));
    // Not over the Note dialog: back in the list.
    assert!(!says_hidden(&harness));
    harness.key_press(egui::Key::Escape);
    harness.run();
    assert!(!harness.state().note_open());
    assert!(says_hidden(&harness));
    // Left alone it goes by itself, after 10 s (a step is 0.25 s).
    for _ in 0..36 {
        harness.step();
    }
    assert!(says_hidden(&harness));
    for _ in 0..8 {
        harness.step();
    }
    harness.run();
    assert!(!says_hidden(&harness));
    assert!(!harness.state().people_filter().is_everyone());
    Ok(())
}

#[test]
fn another_list_shown_drops_the_word_of_the_note_hidden() -> TestResult {
    let shared = shared()?;
    two_notes(&shared)?;
    let area = shared.area.clone();
    let mut harness = only_ben(&area, shared.ann);
    plus_note(&mut harness, "Ann waters the plants");
    assert!(says_hidden(&harness));
    harness.state_mut().select(Selection::Unsorted);
    harness.run();
    assert!(!says_hidden(&harness));
    harness.state_mut().select(Selection::Place(area));
    harness.run();
    assert!(!says_hidden(&harness));
    Ok(())
}

#[test]
fn a_hidden_note_made_in_the_note_dialog_opens_and_says_so_once_closed() -> TestResult {
    let shared = shared()?;
    two_notes(&shared)?;
    let mut harness = only_ben(&shared.area, shared.ann);
    // "+" ▸ Note opens the Note dialog in an Area (obf-1140).
    plus(&mut harness, "Note", "Ann waters the plants");
    assert!(harness.state().note_open());
    let made = harness
        .state()
        .selected_note()
        .ok_or("the Note dialog")?
        .to_string();
    assert!(!says_hidden(&harness));
    harness.key_press(egui::Key::Escape);
    harness.run();
    assert!(!harness.state().note_open());
    assert_eq!(
        note_named(harness.state().store(), "Ann waters the plants")?,
        made
    );
    assert!(says_hidden(&harness));
    Ok(())
}

/// A file dropped in by its path, as eframe hands one over (egui 0.37).
#[derive(Debug)]
struct Dropped(std::path::PathBuf);

impl egui::DroppedFile for Dropped {
    fn path(&self) -> &std::path::Path {
        &self.0
    }

    fn bytes(&self) -> Result<Vec<u8>, String> {
        std::fs::read(&self.0).map_err(|e| e.to_string())
    }
}
