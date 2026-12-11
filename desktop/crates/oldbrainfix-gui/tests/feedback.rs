//! Send feedback in the window (#214): Settings ▸ "Send feedback" opens
//! the page with the version, the system and the install method ticked
//! and Notes as a Pack not; the preview shows exactly the text Mail's
//! link carries and "Save as file…" writes; Mail waits for words and for
//! a text that fits a mail link; Notes ticked open the Pack's tree,
//! nothing ticked, its Areas in the person's own order, and "Save the
//! Pack…" saves the Notes ticked to be attached. Nothing leaves without
//! a click.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing
)]

use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};

use egui::accesskit::{Role, Toggled};
use egui_kittest::kittest::{NodeT, Queryable};
use egui_kittest::{Harness, Node};
use oldbrainfix_core::{Notes, PersonSettings, Places, SigningKey, Store};
use oldbrainfix_gui::feedback_view::{self, FeedbackFacts, MAIL_BODY_LIMIT};
use oldbrainfix_gui::hang_watch;
use oldbrainfix_gui::settings_search::SettingsGroup;
use oldbrainfix_gui::{App, Page, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// What was asked of a saver or the browser.
type Seen = Arc<Mutex<Vec<String>>>;

fn facts() -> FeedbackFacts {
    FeedbackFacts {
        version: "0.4.0".into(),
        system: "Debian GNU/Linux 13 (trixie), x86_64".into(),
        install: ".deb".into(),
    }
}

struct Opened {
    harness: Harness<'static, App>,
    urls: Seen,
    saved: Seen,
}

/// The window with the Settings open, saving into `dir`, and the page
/// opened from them.
fn open(store: Store, dir: &Path) -> Opened {
    open_with(Arc::new(store), dir, |_| {})
}

/// [`open`] with `setup` done to the window first.
fn open_with(store: Arc<Store>, dir: &Path, setup: impl FnOnce(&mut App)) -> Opened {
    let mut app = App::new(store, "en");
    setup(&mut app);
    app.set_feedback_facts(facts());
    let (urls, saved) = (Seen::default(), Seen::default());
    let seen = urls.clone();
    app.set_url_opener(Box::new(move |url| {
        if let Ok(mut urls) = seen.lock() {
            urls.push(url.to_string());
        }
    }));
    for pack in [false, true] {
        let (seen, dir) = (saved.clone(), dir.to_path_buf());
        let saver: oldbrainfix_gui::app::FileSaver = Box::new(move |_, name| {
            if let Ok(mut saved) = seen.lock() {
                saved.push(name.to_string());
            }
            Some(dir.join(name))
        });
        if pack {
            app.set_pack_saver(saver);
        } else {
            app.set_feedback_saver(saver);
        }
    }
    app.open_settings(SettingsGroup::Help);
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
    click(&mut harness, "Send feedback");
    Opened {
        harness,
        urls,
        saved,
    }
}

fn store() -> Result<Store, Box<dyn std::error::Error>> {
    Ok(Store::in_memory(Box::new(chrono::Utc::now), || {
        Ok(SigningKey::from_seed([5; 32]))
    })?)
}

fn last<'a>(harness: &'a Harness<'_, App>, label: &'a str) -> Node<'a> {
    match harness.get_all_by_label(label).last() {
        Some(node) => node,
        None => panic!("no {label}"),
    }
}

fn click(harness: &mut Harness<'_, App>, label: &str) {
    last(harness, label).click_accesskit();
    harness.run();
}

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label_contains(label).next().is_some()
}

fn ticked(harness: &Harness<'_, App>, label: &str) -> bool {
    harness
        .get_by_role_and_label(Role::CheckBox, label)
        .accesskit_node()
        .toggled()
        == Some(Toggled::True)
}

fn disabled(harness: &Harness<'_, App>, label: &str) -> bool {
    last(harness, label).accesskit_node().is_disabled()
}

fn type_text(harness: &mut Harness<'_, App>, text: &str) {
    harness
        .get_by_label("What happened / what could be better")
        .click();
    harness.run();
    harness.get_by(|n| n.is_focused()).type_text(text);
    harness.run();
}

fn seen(list: &Seen) -> Vec<String> {
    list.lock().map(|l| l.clone()).unwrap_or_default()
}

#[test]
fn the_ticks_build_the_preview_and_mail_and_save_send_exactly_it() -> TestResult {
    let dir = tempfile::tempdir()?;
    let Opened {
        mut harness,
        urls,
        saved,
    } = open(store()?, dir.path());
    assert_eq!(harness.state().page(), Some(Page::Feedback));
    for tick in ["Version", "OS and device", "Install method"] {
        assert!(ticked(&harness, tick), "{tick}");
    }
    assert!(!ticked(&harness, "Notes as a Pack"));
    // The desktop keeps no crash report, so it offers none.
    assert!(!shows(&harness, "crash report"));
    assert!(shows(&harness, "Write what happened first."));
    assert!(disabled(&harness, "Mail"));
    assert!(disabled(&harness, "Save as file…"));

    type_text(&mut harness, "It counts wrong.");
    harness
        .get_by_role_and_label(Role::CheckBox, "OS and device")
        .click();
    harness.run();
    let body = "It counts wrong.\n\nVersion: 0.4.0\nInstalled from: .deb";
    assert!(shows(&harness, body));
    assert!(seen(&urls).is_empty(), "nothing leaves without a click");

    click(&mut harness, "Mail");
    assert_eq!(seen(&urls), [feedback_view::mail_url(body)]);
    click(&mut harness, "Save as file…");
    let names = seen(&saved);
    assert_eq!(names.len(), 1);
    assert!(names[0].starts_with("oldbrainfix-feedback-"), "{names:?}");
    assert_eq!(std::fs::read_to_string(dir.path().join(&names[0]))?, body);
    Ok(())
}

#[test]
fn a_text_too_long_for_a_mail_link_is_only_saved() -> TestResult {
    let dir = tempfile::tempdir()?;
    let Opened { mut harness, .. } = open(store()?, dir.path());
    type_text(&mut harness, &"x".repeat(MAIL_BODY_LIMIT + 1));
    assert!(disabled(&harness, "Mail"));
    assert!(!disabled(&harness, "Save as file…"));
    assert!(shows(&harness, "Too long for a mail link."));
    Ok(())
}

#[test]
fn notes_picked_in_the_packs_tree_are_saved_as_a_pack_to_attach() -> TestResult {
    let desk = store()?;
    let health = Places::new(&desk).add_area("Health")?;
    Notes::new(&desk).capture("Drink water", Some(&health.id), None)?;
    Notes::new(&desk).capture("Loose thought", None, None)?;
    let dir = tempfile::tempdir()?;
    let Opened {
        mut harness, saved, ..
    } = open(desk, dir.path());
    type_text(&mut harness, "Look at these.");
    harness
        .get_by_role_and_label(Role::CheckBox, "Notes as a Pack")
        .click();
    harness.run();
    assert!(shows(&harness, "Health"));
    assert!(!ticked(&harness, "Drink water"), "nothing ticked at first");
    assert!(!shows(&harness, "Save the Pack…"));
    harness
        .get_by_role_and_label(Role::CheckBox, "Drink water")
        .click();
    harness.run();
    assert!(shows(&harness, "A mail link cannot carry the Pack"));
    assert!(shows(&harness, "With it, as a file: a Pack of 1 Note"));

    click(&mut harness, "Save the Pack…");
    let names = seen(&saved);
    let pack = names.last().ok_or("a Pack saved")?;
    let bytes = std::fs::read(PathBuf::from(dir.path()).join(pack))?;
    let opened = store()?.open_pack(&bytes)?.map_err(|e| e.name())?;
    let texts: Vec<_> = opened.pack.notes.iter().map(|n| n.text.as_str()).collect();
    assert_eq!(texts, ["Drink water"]);
    // Unticked, the Notes go no more.
    harness
        .get_by_role_and_label(Role::CheckBox, "Notes as a Pack")
        .click();
    harness.run();
    assert!(!shows(&harness, "Save the Pack…"));
    Ok(())
}

#[test]
fn the_packs_tree_lists_the_areas_in_the_persons_own_order() -> TestResult {
    let desk = store()?;
    let places = Places::new(&desk);
    let health = places.add_area("Health")?;
    let work = places.add_area("Work")?;
    Notes::new(&desk).capture("Drink water", Some(&health.id), None)?;
    Notes::new(&desk).capture("Send the report", Some(&work.id), None)?;
    // Moved first, before Health by name (#280).
    PersonSettings::new(&desk).set_area_order(&[work.id])?;
    let dir = tempfile::tempdir()?;
    let Opened { mut harness, .. } = open(desk, dir.path());
    harness
        .get_by_role_and_label(Role::CheckBox, "Notes as a Pack")
        .click();
    harness.run();
    // The tree's rows, drawn after the sidebar's.
    assert!(last(&harness, "Work").rect().top() < last(&harness, "Health").rect().top());
    Ok(())
}

#[test]
fn the_pack_is_saved_on_a_thread_of_its_own_greyed_meanwhile() -> TestResult {
    let desk = store()?;
    Notes::new(&desk).capture("Drink water", None, None)?;
    let desk = Arc::new(desk);
    let dir = tempfile::tempdir()?;
    // The window's threads get their connection once `held` is let go.
    let held = Arc::new(Mutex::new(()));
    let (gate, shared) = (held.clone(), desk.clone());
    let Opened {
        mut harness, saved, ..
    } = open_with(desk, dir.path(), move |app| {
        app.select(Selection::All);
        app.set_agenda_store(move || {
            drop(gate.lock());
            shared.clone()
        });
    });
    type_text(&mut harness, "Look at this.");
    harness
        .get_by_role_and_label(Role::CheckBox, "Notes as a Pack")
        .click();
    harness.run();
    harness
        .get_by_role_and_label(Role::CheckBox, "Drink water")
        .click();
    harness.run();
    let guard = held.lock().map_err(|e| e.to_string())?;
    // Stepped, not run: the window looks again while the thread runs.
    last(&harness, "Save the Pack…").click_accesskit();
    for _ in 0..3 {
        harness.step();
    }
    assert!(disabled(&harness, "Save the Pack…"));
    let names = seen(&saved);
    let pack = names.last().ok_or("a Pack asked for")?.clone();
    let path = PathBuf::from(dir.path()).join(&pack);
    assert!(!path.exists());
    drop(guard);
    for _ in 0..6000 {
        if !disabled(&harness, "Save the Pack…") {
            break;
        }
        harness.step();
        std::thread::sleep(std::time::Duration::from_millis(5));
    }
    assert!(!disabled(&harness, "Save the Pack…"));
    let opened = store()?
        .open_pack(&std::fs::read(&path)?)?
        .map_err(|e| e.name())?;
    let texts: Vec<_> = opened.pack.notes.iter().map(|n| n.text.as_str()).collect();
    assert_eq!(texts, ["Drink water"]);
    Ok(())
}

#[test]
fn what_the_ticks_pick_and_the_size_are_worked_out_when_they_change() -> TestResult {
    let desk = store()?;
    Notes::new(&desk).capture("Drink water", None, None)?;
    let dir = tempfile::tempdir()?;
    let Opened { mut harness, .. } = open(desk, dir.path());
    harness
        .get_by_role_and_label(Role::CheckBox, "Notes as a Pack")
        .click();
    harness.run();
    let shown = oldbrainfix_gui::pack_view::worked_out();
    // Frames and a change that ticks nothing work out nothing again.
    type_text(&mut harness, "More words");
    for _ in 0..5 {
        harness.step();
    }
    assert_eq!(oldbrainfix_gui::pack_view::worked_out(), shown);
    harness
        .get_by_role_and_label(Role::CheckBox, "Drink water")
        .click();
    harness.run();
    assert_eq!(oldbrainfix_gui::pack_view::worked_out(), shown + 1);
    assert!(shows(&harness, "With it, as a file: a Pack of 1 Note"));
    Ok(())
}

#[test]
fn the_notification_clicks_go_along_ticked_once_there_are_any() -> TestResult {
    // obf-1039: none yet, no tick.
    let dir = tempfile::tempdir()?;
    let Opened { harness, .. } = open(store()?, dir.path());
    assert!(!shows(&harness, "Notification clicks"));

    let at = chrono::DateTime::from_timestamp(1_795_510_800, 0).unwrap_or_default();
    let tap = oldbrainfix_gui::alerts::Tap {
        key: "routine:a@2026-11-24T09:00".into(),
        action: oldbrainfix_gui::alerts::OPEN.into(),
        at,
    };
    let Opened { mut harness, .. } = open_with(Arc::new(store()?), dir.path(), |app| {
        app.click_trace().arrived(&tap);
        app.click_trace().went(&tap.key, "Agenda today");
    });
    assert!(ticked(&harness, "Notification clicks"));
    assert!(shows(&harness, "The last one: when, which notification"));
    type_text(&mut harness, "It rang.");
    let line = "2026-11-24 09:00:00Z routine:a@2026-11-24T09:00 click, window: Agenda today";
    let body = format!(
        "It rang.\n\nVersion: 0.4.0\nSystem: Debian GNU/Linux 13 (trixie), x86_64\nInstalled from: .deb\n\nNotification clicks:\n{line}"
    );
    assert!(shows(&harness, &body));
    harness
        .get_by_role_and_label(Role::CheckBox, "Notification clicks")
        .click();
    harness.run();
    assert!(!shows(&harness, "Notification clicks:\n"));
    Ok(())
}

#[test]
fn the_latest_hang_goes_along_while_the_watchdog_wrote_one() -> TestResult {
    // obf-1218: none written, no tick.
    let dir = tempfile::tempdir()?;
    let log = dir.path().join(hang_watch::FILE);
    let Opened { harness, .. } = open_with(Arc::new(store()?), dir.path(), |app| {
        app.set_hang_log(log.clone());
    });
    assert!(!shows(&harness, "Where the app hung"));

    let hang = |at: &str| {
        format!(
            "Hang 2026-12-05 {at}Z, no frame for 12 s\nIn: frame (ui)\nSteps:\n  {at}.000 frame (ui)\n  {at}.004 show: lock: handed files\nThreads: oldbrainfix (main, S futex_wait_queue)\n"
        )
    };
    hang_watch::write(&log, &hang("09:00:00"))?;
    hang_watch::write(&log, &hang("10:00:00"))?;
    let Opened { mut harness, .. } = open_with(Arc::new(store()?), dir.path(), |app| {
        app.set_hang_log(log.clone());
    });
    assert!(ticked(&harness, "Where the app hung"));
    assert!(shows(
        &harness,
        "The latest of 2 times the window stood still"
    ));
    type_text(&mut harness, "It froze.");
    let body = format!(
        "It froze.\n\nVersion: 0.4.0\nSystem: Debian GNU/Linux 13 (trixie), x86_64\nInstalled from: .deb\n\n{}",
        hang("10:00:00").trim_end()
    );
    assert!(shows(&harness, &body));
    assert!(!shows(&harness, "09:00:00"));
    harness
        .get_by_role_and_label(Role::CheckBox, "Where the app hung")
        .click();
    harness.run();
    assert!(!shows(&harness, "Hang 2026-12-05"));
    Ok(())
}
