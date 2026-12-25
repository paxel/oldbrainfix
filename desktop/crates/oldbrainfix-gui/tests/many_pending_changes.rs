//! An AI Task of well over a thousand Pending Changes reviewed and
//! accepted in the window (obf-1251): the window once stood "Not
//! Responding" after such a day, an Area deleted on the phone coming in
//! by sync meanwhile. Captures, edits, Notes filed and merged, new Areas
//! and Topics are drafted while the port is open, a few of them by real
//! tool calls the window answers; "Done, review" and Accept all keep
//! them. Beside it a connection of its own, as sync's, deletes an Area
//! and writes on, telling the window each time. The whole runs on a
//! thread of its own, so a deadlock fails the test instead of holding
//! it. Driven headless by egui_kittest over a store on disk.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing,
    clippy::arithmetic_side_effects,
    clippy::string_slice
)]

use std::path::Path;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::{Duration, Instant};

use chrono::Utc;
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::{Notes, NotesGo, Places, SigningKey, Store};
use oldbrainfix_gui::l10n::L10n;
use oldbrainfix_gui::{App, Page};
use serde_json::{Value, json};

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// How long the whole may take before it counts as a deadlock: in a
/// release build a minute or two, in a debug one about ten.
const LIMIT: Duration = Duration::from_secs(1200);

/// New Areas drafted, a new Topic in each: with the rest over a
/// thousand changes. Each drafted write keeps the whole set again, so the
/// cheapest sorts make the most of them.
const PLACES: usize = 460;

/// Captures, edits, Notes filed and Notes merged drafted, of each.
const EACH: usize = 40;

/// Rounds the drafting goes in, the window drawing between them.
const ROUNDS: usize = 5;

/// Tool calls sent to the open port, the window answering them.
const CALLS: usize = 20;

fn open(path: &Path) -> Result<Store, Box<dyn std::error::Error>> {
    Ok(Store::open(path, Box::new(Utc::now), || {
        Ok(SigningKey::from_seed([3; 32]))
    })?)
}

fn window(app: App) -> Harness<'static, App> {
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 1000.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    // An open port repaints every 100 ms, so steps, not run().
    harness.run_steps(4);
    harness
}

/// Clicks the last widget labelled `label`: a dialog's, over the
/// window's.
fn click(harness: &mut Harness<'_, App>, label: &str) {
    match harness.get_all_by_label(label).last() {
        Some(node) => node.click_accesskit(),
        None => panic!("no {label}"),
    }
    harness.run_steps(4);
}

/// `count` tool calls to the port at `url`, one after the other: a new
/// Area each.
fn calls(url: String, token: String, count: usize) -> Result<(), String> {
    let config = ureq::Agent::config_builder()
        .http_status_as_error(false)
        .build();
    let agent = ureq::Agent::new_with_config(config);
    for n in 0..count {
        let call = json!({
            "id": n,
            "jsonrpc": "2.0",
            "method": "tools/call",
            "params": {"name": "add_area", "arguments": {"name": format!("Called {n}")}},
        });
        let mut res = agent
            .post(&url)
            .header("Content-Type", "application/json")
            .header("Authorization", format!("Bearer {token}"))
            .send(call.to_string())
            .map_err(|e| e.to_string())?;
        let answer: Value =
            serde_json::from_str(&res.body_mut().read_to_string().map_err(|e| e.to_string())?)
                .map_err(|e| e.to_string())?;
        if answer["result"]["isError"] != json!(false) {
            return Err(format!("call {n}: {answer}"));
        }
    }
    Ok(())
}

/// The phone, as sync brings it: on a connection of its own the Area
/// `area` is deleted, its Notes going to Unsorted, and Notes are written
/// until `stop`, the window's store told each time as sync tells it.
fn phone(
    path: &Path,
    shown: &Store,
    area: &str,
    stop: &AtomicBool,
) -> Result<usize, Box<dyn std::error::Error>> {
    let store = open(path)?;
    Places::new(&store).delete_area(area, NotesGo::Unsorted)?;
    shown.changed_elsewhere();
    let notes = Notes::new(&store);
    let mut written = 0;
    while !stop.load(Ordering::SeqCst) {
        // While Accept all writes, the database is the window's: sync
        // tries again at its next round, so does the phone here.
        match notes.capture(&format!("From the phone {written}"), None, None) {
            Ok(_) => {
                shown.changed_elsewhere();
                written += 1;
            }
            Err(e) if e.to_string().contains("database is locked") => {}
            Err(e) => return Err(e.into()),
        }
        std::thread::sleep(Duration::from_millis(250));
    }
    Ok(written)
}

/// The window's part: the port opened, the changes drafted and called,
/// the review accepted.
fn review_and_accept(path: &Path) -> TestResult {
    let t = L10n::new("en");
    let store = Arc::new(open(path)?);
    let places = Places::new(&store);
    let notes = Notes::new(&store);
    // What the day started with: Notes to edit, file and merge, and the
    // Area the phone deletes with its Notes.
    let old_garden = places.add_area("Old garden")?;
    store.batch(|| {
        for n in 0..10 {
            notes.capture(&format!("Seedlings {n}"), Some(&old_garden.id), None)?;
        }
        Ok(())
    })?;
    let mut kept = Vec::new();
    store.batch(|| {
        for n in 0..3 * EACH {
            kept.push(notes.capture(&format!("Errand {n}"), None, None)?.id);
        }
        Ok(())
    })?;

    let mut app = App::new(store.clone(), "en");
    app.open(Page::AiSettings);
    let mut harness = window(app);
    click(&mut harness, t.ai_port_open());
    let (url, token, task) = {
        let port = harness.state().ai_port().ok_or("the port is open")?;
        (
            port.url(),
            port.token().to_string(),
            port.task().to_string(),
        )
    };
    harness.state_mut().close_page();
    harness.run_steps(4);

    let stop = Arc::new(AtomicBool::new(false));
    let beside = {
        let (path, shown, area, stop) = (
            path.to_path_buf(),
            store.clone(),
            old_garden.id.clone(),
            stop.clone(),
        );
        std::thread::spawn(move || phone(&path, &shown, &area, &stop).map_err(|e| e.to_string()))
    };
    let client = std::thread::spawn(move || calls(url, token, CALLS));

    // Drafted in rounds, the window drawing between them, as the port's
    // calls are answered between its frames.
    let (edits, files, merges) = (&kept[..EACH], &kept[EACH..2 * EACH], &kept[2 * EACH..]);
    for round in 0..ROUNDS {
        store.drafting(&task, || {
            let mut topics = Vec::new();
            for n in round * PLACES / ROUNDS..(round + 1) * PLACES / ROUNDS {
                let area = places.add_area(&format!("Area {n}"))?;
                topics.push(places.add_topic(&area.id, &format!("Topic {n}"))?.id);
            }
            for n in round * EACH / ROUNDS..(round + 1) * EACH / ROUNDS {
                let topic = &topics[n % topics.len()];
                let captured = notes.capture(&format!("Captured {n}"), Some(topic), None)?;
                notes.edit(&edits[n], &format!("Errand {n}, done twice"))?;
                notes.file(&files[n], topic)?;
                notes.merge(&captured.id, &merges[n])?;
            }
            Ok(())
        })?;
        harness.step();
    }
    let deadline = Instant::now() + LIMIT;
    while !client.is_finished() {
        assert!(Instant::now() < deadline, "the calls were not answered");
        harness.step();
        std::thread::sleep(Duration::from_millis(10));
    }
    client.join().map_err(|_| "the client")??;
    let drafted: usize = store
        .ai_review(&task)?
        .groups
        .iter()
        .map(|(_, items)| items.len())
        .sum();
    assert!(drafted > 1000, "only {drafted} changes drafted");

    // "Done, review" on the port's card, in the AI settings.
    harness.state_mut().open(Page::AiSettings);
    harness.run_steps(4);
    click(&mut harness, t.ai_port_done());
    assert!(harness.state().ai_port().is_some());
    click(&mut harness, t.ai_accept_all());
    assert!(harness.state().ai_port().is_none());
    assert!(store.ai_task()?.is_none());
    assert_eq!(harness.state().notice(), Some(t.ai_accepted()));
    harness.run_steps(4);

    stop.store(true, Ordering::SeqCst);
    let written = beside.join().map_err(|_| "the phone")??;
    harness.run_steps(4);
    // Everything kept in the log: the Areas drafted and called, the
    // phone's deletion and its Notes.
    let shown = open(path)?;
    let names: Vec<String> = Places::new(&shown)
        .areas()?
        .into_iter()
        .map(|a| a.name)
        .collect();
    assert!(!names.iter().any(|n| n == "Old garden"));
    for n in [0, PLACES - 1] {
        assert!(names.iter().any(|a| *a == format!("Area {n}")));
    }
    assert!(names.iter().any(|a| *a == format!("Called {}", CALLS - 1)));
    let texts: Vec<String> = Notes::new(&shown)
        .all()?
        .into_iter()
        .map(|n| n.text)
        .collect();
    assert!(texts.iter().any(|t| t == "Errand 0, done twice"));
    if written > 0 {
        assert!(texts.iter().any(|t| t == "From the phone 0"));
    }
    Ok(())
}

#[test]
#[ignore = "minutes in a debug build: run in release by CI's own step"]
fn over_a_thousand_pending_changes_are_reviewed_and_accepted_without_a_deadlock() -> TestResult {
    let root = tempfile::tempdir()?;
    let path = root.path().join("oldbrainfix.db");
    let (done, finished) = std::sync::mpsc::channel();
    let run = {
        let path = path.clone();
        std::thread::spawn(move || {
            let result = review_and_accept(&path).map_err(|e| e.to_string());
            let _ = done.send(result);
        })
    };
    match finished.recv_timeout(LIMIT) {
        Ok(result) => result?,
        // Panicked: join tells why.
        Err(std::sync::mpsc::RecvTimeoutError::Disconnected) => {
            if let Err(e) = run.join() {
                std::panic::resume_unwind(e);
            }
        }
        Err(std::sync::mpsc::RecvTimeoutError::Timeout) => {
            panic!("no end after {LIMIT:?}: a deadlock")
        }
    }
    Ok(())
}
