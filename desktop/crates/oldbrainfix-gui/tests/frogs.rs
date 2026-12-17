//! Frogs in the window (#101, ADR 0027): the Agenda's "Eat a frog"
//! section under today's Occurrences offers two, "Another one" swaps one
//! and checking one off hides the other for the day; its heading opens
//! the Frog view with the folded "Done" section, closed until opened; a
//! right-click deletes a Frog after one question and the trash restores
//! it; the Note editor makes one and shows it as its Frog badge (#259),
//! which eats or removes it; the row "Frogs" on the left opens the
//! Frog view too. Which two Frogs show depends on the
//! rotation, so the tests count them rather than name them.

// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

mod rail;
use oldbrainfix_gui::app::open_note_groups;
use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, NaiveDateTime, Utc};
use egui::accesskit::{Role, Toggled};
use egui::{Key, Modifiers};
use egui_kittest::Harness;
use egui_kittest::kittest::{NodeT, Queryable};
use oldbrainfix_core::lan::{Joining, answer_sync_inviting, apply_answer_as, sync_request_as};
use oldbrainfix_core::{
    AreaRole, DeviceSettings, Frogs, Invite, Notes, OwnProfile, PairedDevice, PersonSettings,
    Places, SigningKey, Store,
};
use oldbrainfix_gui::l10n::L10n;
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// The jobs the Frogs are spawned from, oldest first.
const JOBS: [&str; 3] = ["Wash the windows", "Sort the DVDs", "Clean the cupboard"];

fn berlin(utc: DateTime<Utc>) -> NaiveDateTime {
    utc.with_timezone(&chrono_tz::Europe::Berlin).naive_local()
}

/// A store whose clock ticks a second a read from Monday noon, the same
/// day on every wall clock near Europe, with a Frog spawned from each of
/// [`JOBS`].
fn device() -> Result<Arc<Store>, Box<dyn std::error::Error>> {
    let start = DateTime::parse_from_rfc3339("2026-03-02T12:00:00Z")?.with_timezone(&Utc);
    let ticks = Arc::new(AtomicI64::new(0));
    let clock = Box::new(move || start + Duration::seconds(ticks.fetch_add(1, Ordering::SeqCst)));
    let store = Store::in_memory(clock, || Ok(SigningKey::from_seed([5; 32])))?;
    open_note_groups(&store)?;
    OwnProfile::new(&store).apply_defaults("Device", None)?;
    for job in JOBS {
        let note = Notes::new(&store).capture(job, None, None)?;
        Frogs::new(&store).spawn(&note.id)?;
    }
    Ok(Arc::new(store))
}

/// The window over `store` in `locale`, on the Agenda.
fn window(store: &Arc<Store>, locale: &str) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), locale);
    app.set_wall_clock(Arc::new(berlin));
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
    harness.run();
    harness
}

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label(label).next().is_some()
}

/// How many entries say Move to trash: the Note dialog's Tidy has one,
/// the Frog badge's menu another (obf-1014, C10).
fn trash_entries(harness: &Harness<'_, App>, t: &L10n) -> usize {
    harness.query_all_by_label(t.move_to_trash()).count()
}

/// The jobs whose Frog row shows.
fn shown(harness: &Harness<'_, App>) -> Vec<&'static str> {
    JOBS.into_iter()
        .filter(|job| {
            harness
                .query_all_by_role_and_label(Role::Button, job)
                .next()
                .is_some()
        })
        .collect()
}

/// The box that checks the Frog of `job` off.
fn checked(harness: &Harness<'_, App>, job: &str) -> bool {
    harness
        .get_by_label(&format!("Done: {job}"))
        .accesskit_node()
        .toggled()
        == Some(Toggled::True)
}

/// Clicks the last widget labelled `label`: a dialog's, over the
/// window.
fn click(harness: &mut Harness<'_, App>, label: &str) -> TestResult {
    let all: Vec<_> = harness.query_all_by_label(label).collect();
    // Since egui 0.37 a menu lies in the tree under what opened it,
    // ahead of the window's buttons: an entry of a menu open goes first.
    let in_menu = |node: &egui_kittest::Node<'_>| {
        let mut up = node.accesskit_node().parent();
        while let Some(node) = up {
            if node.role() == Role::Menu {
                return true;
            }
            up = node.parent();
        }
        false
    };
    all.iter()
        .rev()
        .find(|n| in_menu(n))
        .or(all.last())
        .ok_or(format!("{label:?}"))?
        .click();
    harness.run();
    Ok(())
}

#[test]
fn the_agenda_offers_two_frogs_and_checking_one_hides_the_other() -> TestResult {
    let store = device()?;
    let t = L10n::new("en");
    let mut harness = window(&store, "en");
    assert!(shows(&harness, t.eat_a_frog()));
    let two = shown(&harness);
    assert_eq!(two.len(), 2, "{two:?}");
    assert_eq!(harness.query_all_by_label(t.another_frog()).count(), 2);
    // Under today's Occurrences, before tomorrow.
    let heading = harness
        .get_by_role_and_label(Role::Button, t.eat_a_frog())
        .rect()
        .top();
    assert!(harness.get_by_label(t.agenda_today()).rect().top() < heading);
    assert!(heading < harness.get_by_label(t.agenda_tomorrow()).rect().top());

    harness.get_by_label(&format!("Done: {}", two[0])).click();
    harness.run();
    assert_eq!(shown(&harness), vec![two[0]]);
    assert!(checked(&harness, two[0]));
    assert!(!shows(&harness, t.another_frog()));
    assert!(shows(&harness, t.eat_a_frog()), "the heading stays");

    // Unchecked, the other shows again.
    harness.get_by_label(&format!("Done: {}", two[0])).click();
    harness.run();
    assert_eq!(shown(&harness), two);
    assert!(Frogs::new(&store).done()?.is_empty());

    // Ctrl+Z unchecks the one checked off last (#268).
    harness.get_by_label(&format!("Done: {}", two[1])).click();
    harness.run();
    assert_eq!(Frogs::new(&store).done()?.len(), 1);
    harness.key_press_modifiers(Modifiers::COMMAND, Key::Z);
    harness.run();
    assert!(Frogs::new(&store).done()?.is_empty());
    assert_eq!(shown(&harness), two);
    Ok(())
}

#[test]
fn another_one_swaps_a_frog_for_the_next() -> TestResult {
    let store = device()?;
    let t = L10n::new("en");
    let mut harness = window(&store, "en");
    let before = shown(&harness);
    harness
        .query_all_by_label(t.another_frog())
        .next()
        .ok_or("Another one")?
        .click();
    harness.run();
    let after = shown(&harness);
    assert_eq!(after.len(), 2, "{after:?}");
    assert_ne!(after, before);
    let third = JOBS.into_iter().find(|j| !before.contains(j));
    assert!(after.iter().any(|j| Some(*j) == third), "{after:?}");
    Ok(())
}

#[test]
fn with_checked_items_hidden_the_section_leaves_once_todays_frog_is_eaten() -> TestResult {
    let store = device()?;
    DeviceSettings::new(&store).set_agenda_hides_checked(true)?;
    let t = L10n::new("en");
    let mut harness = window(&store, "en");
    let two = shown(&harness);
    assert_eq!(two.len(), 2, "{two:?}");
    // Eaten, the Frog is checked, and the section goes with it (#217).
    harness.get_by_label(&format!("Done: {}", two[0])).click();
    harness.run();
    assert_eq!(Frogs::new(&store).done()?.len(), 1);
    assert!(!shows(&harness, t.eat_a_frog()));
    assert!(shown(&harness).is_empty());
    Ok(())
}

#[test]
fn the_section_goes_without_open_frogs() -> TestResult {
    let store = device()?;
    let frogs = Frogs::new(&store);
    for frog in frogs.open()? {
        frogs.trash(&frog.id)?;
    }
    let harness = window(&store, "en");
    assert!(!shows(&harness, L10n::new("en").eat_a_frog()));
    Ok(())
}

#[test]
fn the_heading_opens_the_frog_view_with_the_done_fold_closed() -> TestResult {
    let store = device()?;
    let t = L10n::new("en");
    let frogs = Frogs::new(&store);
    let eaten = frogs.open()?.remove(0);
    frogs.mark_done(&eaten.id, None)?;
    let mut harness = window(&store, "en");
    harness
        .get_by_role_and_label(Role::Button, t.eat_a_frog())
        .click();
    harness.run();
    assert_eq!(harness.state().selection(), &Selection::Frogs);
    assert!(shows(&harness, t.frogs_title()));
    // The open ones, oldest first; the Done one folded away.
    let open: Vec<f32> = JOBS[1..]
        .iter()
        .map(|job| {
            harness
                .get_by_role_and_label(Role::Button, job)
                .rect()
                .top()
        })
        .collect();
    assert!(open[0] < open[1]);
    assert!(!shown(&harness).contains(&JOBS[0]));
    assert!(shows(&harness, t.frogs_done()));

    click(&mut harness, t.frogs_done())?;
    assert!(shown(&harness).contains(&JOBS[0]));
    assert!(checked(&harness, JOBS[0]));
    assert!(
        harness
            .query_all_by_label_contains("Done on")
            .next()
            .is_some()
    );
    assert_eq!(
        store.local_setting("frogsDoneOpen")?.as_deref(),
        Some("true")
    );
    // Its box unchecks it.
    harness.get_by_label(&format!("Done: {}", JOBS[0])).click();
    harness.run();
    assert!(frogs.done()?.is_empty());

    // A click on a row opens its Note in the Note dialog; back closes
    // it, then goes to the Agenda.
    harness.get_by_role_and_label(Role::Button, JOBS[1]).click();
    harness.run();
    let note = frogs.open()?.remove(1).note_id;
    assert_eq!(harness.state().selected_note(), Some(note.as_str()));
    harness.key_press_modifiers(Modifiers::ALT, Key::ArrowLeft);
    harness.run();
    assert!(!harness.state().note_open());
    assert_eq!(harness.state().selection(), &Selection::Frogs);
    harness.key_press_modifiers(Modifiers::ALT, Key::ArrowLeft);
    harness.run();
    assert_eq!(harness.state().selection(), &Selection::Agenda);
    Ok(())
}

#[test]
fn the_frogs_row_on_the_left_opens_the_frog_view_from_anywhere() -> TestResult {
    let store = device()?;
    let t = L10n::new("en");
    let mut harness = window(&store, "en");
    harness.state_mut().select(Selection::All);
    harness.run();
    // Beside Agenda, All Notes and Unsorted.
    let row = |h: &Harness<'_, App>, label: &str| {
        h.get_by_role_and_label(Role::Button, label).rect().top()
    };
    assert!(row(&harness, t.unsorted()) < row(&harness, t.frogs_title()));
    harness
        .get_by_role_and_label(Role::Button, t.frogs_title())
        .click();
    harness.run();
    assert_eq!(harness.state().selection(), &Selection::Frogs);
    assert_eq!(shown(&harness).len(), 3);
    Ok(())
}

#[test]
fn a_right_click_deletes_a_frog_without_asking_and_the_trash_restores_it() -> TestResult {
    let store = device()?;
    let t = L10n::new("en");
    let mut harness = window(&store, "en");
    let harness = &mut harness;
    harness.state_mut().select(Selection::Frogs);
    harness.run();
    harness
        .get_by_role_and_label(Role::Button, JOBS[0])
        .click_secondary();
    harness.run();
    // Picked as a screen reader or the keyboard does, which no pointer
    // click closes: the menu closes all the same. Named Move to trash, as
    // a Note's (obf-1014, C10).
    harness.get_by_label(t.move_to_trash()).click_accesskit();
    harness.run();
    assert!(!shows(harness, t.delete_frog_question()));
    assert_eq!(harness.query_all_by_label(t.move_to_trash()).count(), 0);
    let frogs = Frogs::new(&store);
    assert_eq!(frogs.open()?.len(), 2);
    assert!(!shown(harness).contains(&JOBS[0]));

    harness.state_mut().select(Selection::Trash);
    harness.run();
    assert!(shows(harness, JOBS[0]));
    click(harness, t.restore())?;
    assert_eq!(frogs.open()?.len(), 3);
    Ok(())
}

#[test]
fn the_note_editor_makes_a_frog() -> TestResult {
    let store = device()?;
    let t = L10n::new("en");
    let note = Notes::new(&store).capture("Defrost the freezer", None, None)?;
    let mut harness = window(&store, "en");
    harness.state_mut().select_note(&note.id);
    harness.run();
    // Under This Note, no longer under "+" (obf-1327).
    assert!(!plus_offers_frog(&mut harness, &t));
    let off = frog_badge(&t, t.setting_off());
    rail::reveal(&mut harness, &off);
    harness.get_by_label(&off).click();
    harness.run();
    let frogs = Frogs::new(&store).of_note(&note.id)?;
    assert_eq!(frogs.len(), 1);
    assert!(
        !Notes::new(&store)
            .unsorted()?
            .iter()
            .any(|n| n.id == note.id)
    );
    // One open Frog at a time: the badge shows it, Off goes.
    assert!(shows(&harness, &frog_badge(&t, t.frog_open())));
    assert!(!shows(&harness, &off));
    Ok(())
}

/// A store `seed` of `name` whose clock ticks a second a read from Monday
/// noon, plus the days in the second value.
fn clocked(seed: u8, name: &str) -> Result<(Store, Arc<AtomicI64>), Box<dyn std::error::Error>> {
    let start = DateTime::parse_from_rfc3339("2026-03-02T12:00:00Z")?.with_timezone(&Utc);
    let ticks = Arc::new(AtomicI64::new(0));
    let days = Arc::new(AtomicI64::new(0));
    let later = days.clone();
    let clock = Box::new(move || {
        start
            + Duration::days(later.load(Ordering::SeqCst))
            + Duration::seconds(ticks.fetch_add(1, Ordering::SeqCst))
    });
    let store = Store::in_memory(clock, move || Ok(SigningKey::from_seed([seed; 32])))?;
    open_note_groups(&store)?;
    store.set_local_setting("author", name)?;
    OwnProfile::new(&store).apply_defaults(name, None)?;
    Ok((store, days))
}

/// The Frog badge's label as the screen reader reads it, with `value`.
fn frog_badge(t: &L10n, value: &str) -> String {
    t.setting_badge_label(t.frog(), value)
}

/// Whether the "+" badge's menu offers a Frog; the menu closes again.
fn plus_offers_frog(harness: &mut Harness<'_, App>, t: &L10n) -> bool {
    rail::reveal(harness, t.routine_or_reminder());
    harness.get_by_label(t.routine_or_reminder()).click();
    harness.run();
    assert!(shows(harness, t.remind_me()));
    let offers = harness
        .query_all_by_role_and_label(Role::Button, t.frog())
        .next()
        .is_some();
    harness.key_press(Key::Escape);
    harness.run();
    offers
}

#[test]
fn the_frog_badge_shows_open_eats_it_and_shows_it_eaten_for_two_days() -> TestResult {
    let (store, days) = clocked(5, "Ann")?;
    let store = Arc::new(store);
    let t = L10n::new("en");
    let note = Notes::new(&store).capture("Defrost the freezer", None, None)?;
    let mut harness = window(&store, "en");
    let harness = &mut harness;
    harness.state_mut().select_note(&note.id);
    harness.run();
    assert!(!shows(harness, &frog_badge(&t, t.frog_open())));
    rail::reveal(harness, &frog_badge(&t, t.setting_off()));
    assert!(shows(harness, &frog_badge(&t, t.setting_off())));
    let frog = Frogs::new(&store).spawn(&note.id)?;
    harness.state_mut().select_note(&note.id);
    harness.run();
    rail::reveal(harness, &frog_badge(&t, t.frog_open()));
    assert!(shows(harness, &frog_badge(&t, t.frog_open())));
    assert!(!shows(harness, &frog_badge(&t, t.setting_off())));

    rail::reveal(harness, &frog_badge(&t, t.frog_open()));
    harness.get_by_label(&frog_badge(&t, t.frog_open())).click();
    harness.run();
    // The Frog's own, Tidy's under its tab not chosen (obf-1286).
    assert_eq!(trash_entries(harness, &t), 1);
    assert!(!shows(harness, t.new_frog()), "one open Frog at a time");
    click(harness, t.frog_eat_now())?;
    assert!(
        Frogs::new(&store)
            .by_id(&frog.id)?
            .is_some_and(|f| f.is_done())
    );
    let today = frog_badge(&t, t.frog_eaten_today());
    assert!(shows(harness, &today));
    rail::reveal(harness, &today);
    harness.get_by_label(&today).click();
    harness.run();
    assert!(!shows(harness, t.frog_eat_now()), "eaten already");
    assert!(shows(harness, t.new_frog()), "a new one (obf-1327)");
    assert_eq!(trash_entries(harness, &t), 1);
    harness.key_press(Key::Escape);
    harness.run();

    days.store(1, Ordering::SeqCst);
    harness.state_mut().select_note(&note.id);
    harness.run();
    assert!(shows(harness, &frog_badge(&t, t.frog_eaten_yesterday())));
    days.store(2, Ordering::SeqCst);
    harness.state_mut().select_note(&note.id);
    harness.run();
    assert!(!shows(harness, &frog_badge(&t, t.frog_eaten_yesterday())));
    assert!(!shows(harness, &today));
    assert!(shows(harness, &frog_badge(&t, t.setting_off())));
    Ok(())
}

#[test]
fn new_frog_on_an_eaten_one_makes_another() -> TestResult {
    let store = device()?;
    let t = L10n::new("en");
    let frog = Frogs::new(&store).open()?.remove(0);
    Frogs::new(&store).mark_done(&frog.id, None)?;
    let mut harness = window(&store, "en");
    let harness = &mut harness;
    harness.state_mut().select_note(&frog.note_id);
    harness.run();
    let today = frog_badge(&t, t.frog_eaten_today());
    rail::reveal(harness, &today);
    harness.get_by_label(&today).click();
    harness.run();
    click(harness, t.new_frog())?;
    let open = Frogs::new(&store).of_note(&frog.note_id)?;
    assert_eq!(open.iter().filter(|f| !f.is_done()).count(), 1);
    Ok(())
}

#[test]
fn remove_the_frog_asks_nothing_and_ctrl_z_brings_it_back() -> TestResult {
    let store = device()?;
    let t = L10n::new("en");
    let frog = Frogs::new(&store).open()?.remove(0);
    let mut harness = window(&store, "en");
    let harness = &mut harness;
    harness.state_mut().select_note(&frog.note_id);
    harness.run();
    let open = frog_badge(&t, t.frog_open());
    harness.get_by_label(&open).click();
    harness.run();
    click(harness, t.move_to_trash())?;
    assert!(!shows(harness, t.delete_frog_question()));
    assert!(
        Frogs::new(&store)
            .by_id(&frog.id)?
            .is_some_and(|f| f.is_trashed())
    );
    harness.key_press_modifiers(Modifiers::COMMAND, Key::Z);
    harness.run();
    assert!(
        Frogs::new(&store)
            .by_id(&frog.id)?
            .is_some_and(|f| !f.is_trashed())
    );
    harness.get_by_label(&open).click();
    harness.run();
    click(harness, t.move_to_trash())?;
    assert!(
        Frogs::new(&store)
            .by_id(&frog.id)?
            .is_some_and(|f| f.is_trashed())
    );
    let note = Notes::new(&store).by_id(&frog.note_id)?.ok_or("note")?;
    assert!(!note.is_trashed(), "its Note stays");
    assert!(!shows(harness, &open));
    assert!(shows(harness, &frog_badge(&t, t.setting_off())));
    // The Note dialog stays open.
    rail::reveal(harness, t.routine_or_reminder());
    assert!(shows(harness, t.routine_or_reminder()));
    Ok(())
}

#[test]
fn in_simple_the_frog_badge_shows_and_plus_offers_no_frog() -> TestResult {
    let store = device()?;
    let t = L10n::new("en");
    let frog = Frogs::new(&store).open()?.remove(0);
    Frogs::new(&store).mark_done(&frog.id, None)?;
    PersonSettings::new(&store).set_advanced(false)?;
    let mut harness = window(&store, "en");
    let harness = &mut harness;
    harness.state_mut().select_note(&frog.note_id);
    harness.run();
    let today = frog_badge(&t, t.frog_eaten_today());
    assert!(shows(harness, &today));
    rail::reveal(harness, &today);
    harness.get_by_label(&today).click();
    harness.run();
    assert!(!shows(harness, t.new_frog()), "none made in Simple");
    harness.key_press(Key::Escape);
    harness.run();
    assert!(!plus_offers_frog(harness, &t));
    Ok(())
}

#[test]
fn a_member_eats_a_frog_but_may_not_remove_it() -> TestResult {
    let (ann, _) = clocked(1, "Ann")?;
    let (ben, _) = clocked(2, "Ben")?;
    let t = L10n::new("en");
    let house = Places::new(&ann).add_area("Household")?;
    let note = Notes::new(&ann).capture("Defrost the freezer", Some(&house.id), None)?;
    let frog = Frogs::new(&ann).spawn(&note.id)?;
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
    let ben = Arc::new(ben);
    let mut harness = window(&ben, "en");
    let harness = &mut harness;
    harness.state_mut().select_note(&note.id);
    harness.run();
    harness.get_by_label(&frog_badge(&t, t.frog_open())).click();
    harness.run();
    assert_eq!(trash_entries(harness, &t), 0);
    click(harness, t.frog_eat_now())?;
    assert!(
        Frogs::new(&ben)
            .by_id(&frog.id)?
            .is_some_and(|f| f.is_done())
    );
    // Nothing left a Member may do to it: it only shows.
    let eaten = frog_badge(&t, t.frog_eaten_today());
    let badge = harness.get_by_label(&eaten);
    assert_eq!(badge.accesskit_node().role(), Role::Label);
    Ok(())
}

#[test]
fn the_section_speaks_german() -> TestResult {
    let store = device()?;
    let harness = window(&store, "de");
    assert!(shows(&harness, "Iss einen Frosch"));
    assert_eq!(harness.query_all_by_label("Einen anderen").count(), 2);
    Ok(())
}
