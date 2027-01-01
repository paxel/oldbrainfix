//! The Sync view driven headless: it hosts while it shows, asks before a
//! Device it does not know syncs, remembers the Devices it synced with
//! and forgets them on request. A phone joins over the loopback as the
//! Dart core's `lanSync` does, and the desktop joins a phone by the code
//! typed in.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing
)]

use std::collections::HashMap;
use std::net::{IpAddr, Ipv4Addr};
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};
use std::thread::JoinHandle;
use std::time::Duration;

use egui::accesskit::{Role, Toggled};
use egui_kittest::Harness;
use egui_kittest::kittest::{NodeT, Queryable};
use oldbrainfix_core::join::{JoinResult, SyncFailure, lan_sync};
use oldbrainfix_core::lan::{
    DEVICE_HEADER, FORMAT_HEADER, Host, OWN_FORMATS, PIN_HEADER, PairInfo, apply_answer,
    decode_pair_code, encode_pair_code, sync_request,
};
use oldbrainfix_core::{Error, Notes, SigningKey, Store};
use oldbrainfix_gui::auto_sync::Syncing;
use oldbrainfix_gui::sync_view::{reachable, synced_ago};
use oldbrainfix_gui::{App, Page, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

fn store(seed: u8) -> Result<Store, Box<dyn std::error::Error>> {
    Ok(Store::in_memory(Box::new(chrono::Utc::now), move || {
        Ok(SigningKey::from_seed([seed; 32]))
    })?)
}

/// A phone named Pixel with the key `seed` joining on `port` with
/// `pin`, as the Device `claim` when given: what came in, or the refusal
/// as its status and text.
fn join(
    port: u16,
    pin: String,
    seed: u8,
    claim: Option<String>,
) -> JoinHandle<Result<Vec<String>, String>> {
    std::thread::spawn(move || {
        let fail = |e: &dyn std::fmt::Display| e.to_string();
        let phone = store(seed).map_err(|e| fail(&e))?;
        Notes::new(&phone)
            .capture("From the phone", None, None)
            .map_err(|e| fail(&e))?;
        let config = ureq::Agent::config_builder()
            .tls_config(
                ureq::tls::TlsConfig::builder()
                    .disable_verification(true)
                    .build(),
            )
            .http_status_as_error(false)
            .build();
        let agent = ureq::Agent::new_with_config(config);
        let base = format!("https://127.0.0.1:{port}");
        let mut res = agent
            .get(format!("{base}/vector"))
            .header(PIN_HEADER, &pin)
            .header(FORMAT_HEADER, OWN_FORMATS.encode())
            .call()
            .map_err(|e| fail(&e))?;
        let host_device = res
            .headers()
            .get(DEVICE_HEADER)
            .and_then(|v| v.to_str().ok())
            .unwrap_or_default()
            .to_string();
        let vector: HashMap<String, i64> =
            serde_json::from_str(&res.body_mut().read_to_string().map_err(|e| fail(&e))?)
                .map_err(|e| fail(&e))?;
        let mut body =
            sync_request(&phone, &vector, "Pixel", &host_device, &pin).map_err(|e| fail(&e))?;
        if let Some(claim) = claim {
            body["deviceId"] = claim.into();
        }
        let mut res = agent
            .post(format!("{base}/sync"))
            .header(PIN_HEADER, &pin)
            .content_type("application/json")
            .send(body.to_string().as_bytes())
            .map_err(|e| fail(&e))?;
        let text = res.body_mut().read_to_string().unwrap_or_default();
        if res.status().as_u16() != 200 {
            return Err(format!("{} {text}", res.status().as_u16()));
        }
        let answer = serde_json::from_str(&text).map_err(|e| fail(&e))?;
        apply_answer(&phone, &answer).map_err(|e| fail(&e))?;
        let notes = Notes::new(&phone).all().map_err(|e| fail(&e))?;
        Ok(notes.into_iter().map(|n| n.text).collect())
    })
}

/// Steps the window until `done` holds, at most a few seconds.
fn step_until(harness: &mut Harness<'_, App>, done: impl Fn(&App) -> bool) -> TestResult {
    for _ in 0..400 {
        if done(harness.state()) {
            return Ok(());
        }
        harness.step();
        std::thread::sleep(std::time::Duration::from_millis(10));
    }
    Err("the window never got there".into())
}

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label_contains(label).next().is_some()
}

/// The sizes and colours `words` are drawn in, wherever they are drawn.
fn drawn_as(harness: &Harness<'_, App>, words: &str) -> Vec<(f32, egui::Color32)> {
    fn flat(shape: &egui::Shape, words: &str, into: &mut Vec<(f32, egui::Color32)>) {
        match shape {
            egui::Shape::Vec(shapes) => shapes.iter().for_each(|s| flat(s, words, into)),
            egui::Shape::Text(text) if text.galley.text() == words => into.extend(
                text.galley
                    .job
                    .sections
                    .iter()
                    .map(|s| (s.format.font_id.size, s.format.color)),
            ),
            _ => {}
        }
    }
    let mut drawn = Vec::new();
    for clipped in &harness.output().shapes {
        flat(&clipped.shape, words, &mut drawn);
    }
    drawn
}

#[test]
fn the_pair_dialogs_heading_is_a_dialog_title_18_strong() -> TestResult {
    let harness = pair_view(store(1)?)?;
    let strong = harness.ctx.global_style().visuals.strong_text_color();
    let drawn = drawn_as(&harness, "Pair a Device");
    assert!(!drawn.is_empty(), "no heading");
    assert!(
        drawn
            .iter()
            .all(|(size, colour)| (size - 18.0).abs() < 0.01 && *colour == strong),
        "drawn as {drawn:?}"
    );
    Ok(())
}

#[test]
fn the_sync_dialog_hosts_asks_pairs_and_forgets() -> TestResult {
    let desk = store(1)?;
    Notes::new(&desk).capture("From the desk", None, None)?;
    let mut app = App::new(desk, "en");
    app.set_sync_host(Some(IpAddr::V4(Ipv4Addr::LOCALHOST)), "Desk");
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
    harness.step();
    assert!(!harness.state().sync_host().hosting());
    // Sync ▸ Sync now opens the dialog, which hosts while it shows.
    harness.get_by_label("Sync").click();
    harness.step();
    // The menu shows its entries from its second frame (egui 0.37).
    harness.step();
    harness.get_by_label("Sync now").click();
    step_until(&mut harness, |app| app.sync_host().hosting())?;
    assert_eq!(harness.state().page(), Some(Page::Sync));
    harness.step();
    // The dialog shows from its second frame (egui 0.37).
    harness.step();
    let host = harness.state().sync_host().host().ok_or("hosting")?;
    let (port, pin) = (host.port(), host.pin().to_string());
    assert!(shows(&harness, &format!("PIN {pin}")));
    assert!(shows(&harness, "No paired Devices yet."));

    // A Device it does not know is asked about first; refused, it hears so.
    let refused = join(port, pin.clone(), 2, None);
    step_until(&mut harness, |app| app.sync_host().asking().is_some())?;
    harness.step();
    assert!(shows(&harness, "Pixel wants to sync with this computer"));
    harness.get_by_label("Refuse").click_accesskit();
    harness.step();
    let refusal = refused.join().map_err(|_| "joiner")?;
    assert_eq!(refusal, Err("403 declined".to_string()));
    assert!(harness.state().store().paired_devices()?.is_empty());

    // Trusted, it syncs, and is paired from then on.
    let trusted = join(port, pin.clone(), 2, None);
    step_until(&mut harness, |app| app.sync_host().asking().is_some())?;
    harness.step();
    harness.get_by_label("Trust").click_accesskit();
    harness.step();
    let mut texts = trusted.join().map_err(|_| "joiner")??;
    texts.sort();
    assert_eq!(texts, ["From the desk", "From the phone"]);
    harness.step();
    assert!(shows(&harness, "Synced with Pixel: "));
    let paired = harness.state().store().paired_devices()?;
    assert_eq!(paired.len(), 1);
    assert_eq!(paired[0].name, "Pixel");
    assert_eq!(harness.state().store().moments()?.len(), 1);

    // Another Device claiming the paired one's id is asked about.
    let phone_id = paired[0].id.clone();
    let impostor = join(port, pin.clone(), 3, Some(phone_id));
    step_until(&mut harness, |app| app.sync_host().asking().is_some())?;
    harness.step();
    harness.get_by_label("Refuse").click_accesskit();
    harness.step();
    let refusal = impostor.join().map_err(|_| "joiner")?;
    assert_eq!(refusal, Err("403 declined".to_string()));

    // Paired, proven by its key, it is not asked again.
    let again = join(port, pin, 2, None);
    let mut came = None;
    for _ in 0..400 {
        harness.step();
        if again.is_finished() {
            came = Some(again.join().map_err(|_| "joiner")?);
            break;
        }
        std::thread::sleep(std::time::Duration::from_millis(10));
    }
    assert!(came.ok_or("the second join never ended")?.is_ok());

    harness.get_by_label("Forget").click_accesskit();
    harness.step();
    assert!(harness.state().store().paired_devices()?.is_empty());

    // Closing the dialog stops the session.
    harness.key_press(egui::Key::Escape);
    harness.step();
    assert_eq!(harness.state().page(), None);
    assert!(!harness.state().sync_host().hosting());
    Ok(())
}

#[test]
fn the_trust_question_comes_over_whatever_dialog_is_open_and_is_answered_there() -> TestResult {
    let mut harness = pair_view(store(1)?)?;
    // The Agenda behind the Pair a Device dialog, the quick note over it.
    harness.state_mut().select(Selection::Agenda);
    harness.state_mut().new_note();
    harness.step();
    harness.step();
    assert!(harness.state().quick_note_open());
    let host = harness.state().sync_host().host().ok_or("hosting")?;
    let (port, pin) = (host.port(), host.pin().to_string());
    let trusted = join(port, pin, 2, None);
    step_until(&mut harness, |app| app.sync_host().asking().is_some())?;
    harness.step();
    harness.step();
    assert!(shows(&harness, "Pixel wants to sync with this computer"));
    // A click of the pointer reaches it: it lies over the quick note
    // (obf-1171).
    harness.get_by_label("Trust").click();
    step_until(&mut harness, |app| app.sync_host().asking().is_none())?;
    harness.step();
    assert!(trusted.join().map_err(|_| "joiner")?.is_ok());
    assert_eq!(harness.state().store().paired_devices()?.len(), 1);
    Ok(())
}

/// Whether the window asked for attention in its last frame, and whether
/// it took the focus.
fn attention(harness: &Harness<'_, App>) -> (bool, bool) {
    let commands = harness
        .output()
        .viewport_output
        .get(&egui::ViewportId::ROOT)
        .map(|v| v.commands.clone())
        .unwrap_or_default();
    (
        commands.contains(&egui::ViewportCommand::RequestUserAttention(
            egui::UserAttentionType::Informational,
        )),
        commands.contains(&egui::ViewportCommand::Focus),
    )
}

#[test]
fn a_question_while_the_window_is_behind_asks_for_attention_and_leaves_the_focus() -> TestResult {
    let mut harness = pair_view(store(1)?)?;
    let host = harness.state().sync_host().host().ok_or("hosting")?;
    let (port, pin) = (host.port(), host.pin().to_string());

    // In front, the question just shows.
    let refused = join(port, pin.clone(), 2, None);
    step_until(&mut harness, |app| app.sync_host().asking().is_some())?;
    assert_eq!(attention(&harness), (false, false));
    harness.step();
    harness.get_by_label("Refuse").click_accesskit();
    harness.step();
    assert!(refused.join().map_err(|_| "joiner")?.is_err());

    // Behind another window, the taskbar entry flashes; the focus stays
    // where it is (obf-1171).
    harness.input_mut().focused = false;
    harness.step();
    let refused = join(port, pin, 2, None);
    step_until(&mut harness, |app| app.sync_host().asking().is_some())?;
    assert_eq!(attention(&harness), (true, false));
    // Once, not every frame it waits.
    harness.step();
    assert_eq!(attention(&harness), (false, false));
    harness.get_by_label("Refuse").click_accesskit();
    harness.step();
    assert!(refused.join().map_err(|_| "joiner")?.is_err());
    Ok(())
}

#[test]
fn esc_beside_the_trust_question_refuses_and_leaves_the_dialogs_under_it_open() -> TestResult {
    let mut harness = pair_view(store(1)?)?;
    // The quick note over the Pair a Device dialog: Esc is the question's.
    harness.state_mut().new_note();
    harness.step();
    harness.step();
    let host = harness.state().sync_host().host().ok_or("hosting")?;
    let (port, pin) = (host.port(), host.pin().to_string());
    let refused = join(port, pin, 2, None);
    step_until(&mut harness, |app| app.sync_host().asking().is_some())?;
    harness.step();
    // A dialog's heading (obf-1125).
    let strong = harness.ctx.global_style().visuals.strong_text_color();
    let drawn = drawn_as(
        &harness,
        "Pixel wants to sync with this computer. Trust it?",
    );
    assert!(
        !drawn.is_empty()
            && drawn
                .iter()
                .all(|(size, colour)| (size - 18.0).abs() < 0.01 && *colour == strong),
        "drawn as {drawn:?}"
    );
    harness.key_press(egui::Key::Escape);
    harness.step();
    assert_eq!(
        refused.join().map_err(|_| "joiner")?,
        Err("403 declined".to_string())
    );
    assert_eq!(harness.state().page(), Some(Page::Pair));
    assert!(harness.state().quick_note_open());
    assert!(harness.state().sync_host().hosting());
    Ok(())
}

/// Everything `from` holds that `to` lacks, taken in as a session would.
fn send(from: &Store, to: &Store) -> TestResult {
    to.apply_entries(
        &oldbrainfix_core::sync::wire(&from.entries_since(&to.version_vector()?)?),
        &from.key_records()?,
        None,
        &mut oldbrainfix_core::ImportReport::default(),
    )?;
    Ok(())
}

#[test]
fn the_sync_view_lists_the_conflicts_and_keeps_the_version_clicked() -> TestResult {
    let desk = store(1)?;
    let phone = store(2)?;
    let note = Notes::new(&desk).capture("nees mor sauce", None, None)?;
    send(&desk, &phone)?;
    Notes::new(&phone).edit(&note.id, "From the phone")?;
    Notes::new(&desk).edit(&note.id, "Edited at the desk")?;
    send(&phone, &desk)?;
    assert_eq!(desk.conflicts()?.len(), 1);

    let mut app = App::new(desk, "en");
    app.set_sync_host(Some(IpAddr::V4(Ipv4Addr::LOCALHOST)), "Desk");
    app.open(Page::Sync);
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
    step_until(&mut harness, |app| app.sync_host().hosting())?;
    harness.step();
    assert!(shows(&harness, "Note text"));
    assert!(shows(&harness, "On this Device, "));
    assert!(shows(&harness, "On a Device without a name, "));
    // Both beside each other and back (obf-1421).
    harness.get_by_label("Side by side").click_accesskit();
    harness.step();
    harness.step();
    assert!(shows(&harness, "− ") && shows(&harness, "+ "));
    harness
        .get_by_label("One below the other")
        .click_accesskit();
    harness.step();
    harness.step();
    assert!(!shows(&harness, "− "));
    harness
        .query_all_by_label_contains("From the phone")
        .next()
        .ok_or("the phone's version")?
        .click_accesskit();
    harness.step();
    harness.step();
    assert!(shows(&harness, "No conflicts. Every Device agrees."));
    let desk = harness.state().store();
    assert!(desk.conflicts()?.is_empty());
    assert_eq!(
        Notes::new(desk).by_id(&note.id)?.map(|n| n.text).as_deref(),
        Some("From the phone")
    );
    // The pick reaches the phone: nothing is open there either.
    send(desk, &phone)?;
    assert!(phone.conflicts()?.is_empty());
    Ok(())
}

#[test]
fn a_conflict_with_a_text_in_an_unknown_format_cannot_be_picked_here() -> TestResult {
    const FUTURE: &str = r##"{"format":"x-future","text":"# Oat milk"}"##;
    let desk = store(1)?;
    let phone = store(2)?;
    let note = Notes::new(&desk).capture("Milk", None, None)?;
    send(&desk, &phone)?;
    phone.append(&note.id, "text", Some(FUTURE), None)?;
    Notes::new(&desk).edit(&note.id, "Oat milk")?;
    send(&phone, &desk)?;
    assert_eq!(desk.conflicts()?.len(), 1);

    let mut app = App::new(desk, "en");
    app.set_sync_host(Some(IpAddr::V4(Ipv4Addr::LOCALHOST)), "Desk");
    app.open(Page::Sync);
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
    step_until(&mut harness, |app| app.sync_host().hosting())?;
    harness.step();
    assert!(shows(
        &harness,
        "A version was written with a newer version of Old Brain Fix. Update the app to pick one."
    ));
    let mine = harness
        .query_all_by_label_contains("Oat milk\nOn this Device")
        .next()
        .ok_or("this Device's version")?;
    assert!(mine.accesskit_node().is_disabled());
    mine.click_accesskit();
    harness.step();
    harness.step();
    assert!(
        harness
            .query_all_by_label_contains("# Oat milk")
            .next()
            .is_some(),
        "the source text shows"
    );
    let desk = harness.state().store();
    assert_eq!(desk.conflicts()?.len(), 1);
    Ok(())
}

fn pair(desk: &Store, id: &str) -> TestResult {
    desk.remember_device(&oldbrainfix_core::PairedDevice {
        id: id.into(),
        name: "Pixel".into(),
        fingerprint: String::new(),
        host: None,
        port: None,
        last_sync: desk.now(),
        shared: false,
    })?;
    Ok(())
}

#[test]
fn the_paired_host_runs_only_while_a_paired_device_syncs_on_its_own() -> TestResult {
    use oldbrainfix_gui::auto_sync::PairedHosting;
    let desk = store(1)?;
    let mut hosting = PairedHosting::new(IpAddr::V4(Ipv4Addr::LOCALHOST), false);
    hosting.check(&desk);
    assert!(!hosting.hosting(), "nobody to sync with");

    pair(&desk, "phone")?;
    hosting.check(&desk);
    let port = hosting.port().ok_or("hosting")?;
    // It hands out nonces, and lets nobody in on a PIN.
    let asked = std::thread::spawn(move || -> Result<(u16, u16), String> {
        let config = ureq::Agent::config_builder()
            .tls_config(
                ureq::tls::TlsConfig::builder()
                    .disable_verification(true)
                    .build(),
            )
            .http_status_as_error(false)
            .build();
        let agent = ureq::Agent::new_with_config(config);
        let base = format!("https://127.0.0.1:{port}");
        let challenge = agent
            .get(format!("{base}/challenge"))
            .call()
            .map_err(|e| e.to_string())?;
        let vector = agent
            .get(format!("{base}/vector"))
            .header(PIN_HEADER, "123456")
            .call()
            .map_err(|e| e.to_string())?;
        Ok((challenge.status().as_u16(), vector.status().as_u16()))
    });
    let sessions = hosting.step(
        &desk,
        "Desk",
        std::time::Duration::from_millis(50),
        &oldbrainfix_gui::auto_sync::Syncing::default(),
    );
    assert!(sessions.is_empty());
    assert_eq!(asked.join().map_err(|_| "asker")??, (200, 403));

    desk.set_auto_sync("phone", false)?;
    hosting.check(&desk);
    assert!(!hosting.hosting(), "switched off");
    desk.set_auto_sync("phone", true)?;
    hosting.check(&desk);
    assert_eq!(hosting.port(), Some(port), "the port it had");
    Ok(())
}

#[test]
fn an_older_phones_question_is_not_found_on_the_paired_host() -> TestResult {
    use oldbrainfix_core::lan::{NONCE_HEADER, PROOF_HEADER, paired_proof_bytes};
    use oldbrainfix_gui::auto_sync::{PairedHosting, Syncing};
    let desk = store(1)?;
    let phone = store(2)?;
    // Paired once by code: the phone's key verified, the phone remembered.
    let first = sync_request(&phone, &HashMap::new(), "Pixel", "", "")?;
    desk.serve_sync(first.to_string().as_bytes(), "Desk")?;
    pair(&desk, &phone.device_id()?)?;
    let mut hosting = PairedHosting::new(IpAddr::V4(Ipv4Addr::LOCALHOST), false);
    hosting.check(&desk);
    let port = hosting.port().ok_or("hosting")?;
    let desk_id = desk.device_id()?;
    // A phone before obf-1192 (ADR 0063) asked the desktop, with its
    // proof over a fresh nonce for each request: the desktop answers no
    // questions any more, as for any path it does not know.
    let asked = std::thread::spawn(move || -> Result<Vec<u16>, String> {
        let fail = |e: &dyn std::fmt::Display| e.to_string();
        let config = ureq::Agent::config_builder()
            .tls_config(
                ureq::tls::TlsConfig::builder()
                    .disable_verification(true)
                    .build(),
            )
            .http_status_as_error(false)
            .build();
        let agent = ureq::Agent::new_with_config(config);
        let base = format!("https://127.0.0.1:{port}");
        let mut statuses = Vec::new();
        for (method, path) in [
            ("GET", "/ask/provider"),
            ("POST", "/ask"),
            ("POST", "/ask/status"),
            ("POST", "/ask/stop"),
        ] {
            let mut challenge = agent
                .get(format!("{base}/challenge"))
                .call()
                .map_err(|e| fail(&e))?;
            let nonce: serde_json::Value = serde_json::from_str(
                &challenge
                    .body_mut()
                    .read_to_string()
                    .map_err(|e| fail(&e))?,
            )
            .map_err(|e| fail(&e))?;
            let nonce = nonce["nonce"].as_str().unwrap_or_default().to_string();
            let proof = phone
                .signing_key()
                .map_err(|e| fail(&e))?
                .sign(&paired_proof_bytes(&desk_id, &nonce));
            let device = phone.device_id().map_err(|e| fail(&e))?;
            let url = format!("{base}{path}");
            let res = if method == "GET" {
                agent
                    .get(url)
                    .header(DEVICE_HEADER, device)
                    .header(NONCE_HEADER, nonce)
                    .header(PROOF_HEADER, proof)
                    .call()
            } else {
                let body = serde_json::json!({
                    "earlier": [],
                    "id": "ask:1",
                    "question": "Where is my passport?",
                });
                agent
                    .post(url)
                    .header(DEVICE_HEADER, device)
                    .header(NONCE_HEADER, nonce)
                    .header(PROOF_HEADER, proof)
                    .content_type("application/json")
                    .send(body.to_string().as_bytes())
            };
            statuses.push(res.map_err(|e| fail(&e))?.status().as_u16());
        }
        Ok(statuses)
    });
    let syncing = Syncing::default();
    for _ in 0..400 {
        if asked.is_finished() {
            break;
        }
        let sessions = hosting.step(&desk, "Desk", Duration::from_millis(25), &syncing);
        assert!(sessions.is_empty());
    }
    let statuses = asked.join().map_err(|_| "asker")??;
    assert_eq!(statuses, [404, 404, 404, 404]);
    Ok(())
}

#[test]
fn a_paired_device_can_be_kept_from_syncing_on_its_own() -> TestResult {
    let desk = store(1)?;
    pair(&desk, "phone")?;
    let mut app = App::new(desk, "en");
    app.set_sync_host(Some(IpAddr::V4(Ipv4Addr::LOCALHOST)), "Desk");
    app.open(Page::Sync);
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
    harness.step();
    assert!(shows(&harness, "sync on their own"));
    assert!(harness.state().store().auto_sync_on("phone")?);
    harness.get_by_label("Sync automatically").click_accesskit();
    harness.step();
    assert!(!harness.state().store().auto_sync_on("phone")?);
    harness.get_by_label("Sync automatically").click_accesskit();
    harness.step();
    assert!(harness.state().store().auto_sync_on("phone")?);
    Ok(())
}

#[test]
fn each_paired_devices_row_says_whether_it_is_found_when_it_synced_and_syncs_now() -> TestResult {
    let desk = store(1)?;
    let synced = desk.now() - chrono::Duration::days(3);
    for (id, name, fingerprint) in [
        ("desk-2", "Desk 2", "ab".repeat(32)),
        ("phone", "Pixel", String::new()),
    ] {
        desk.remember_device(&oldbrainfix_core::PairedDevice {
            id: id.into(),
            name: name.into(),
            fingerprint,
            host: None,
            port: None,
            last_sync: synced,
            shared: false,
        })?;
    }
    let syncing = Syncing::default();
    let mut app = App::new(desk, "en");
    app.set_syncing(syncing.clone());
    app.open(Page::Sync);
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
    harness.step();
    assert_eq!(
        harness
            .query_all_by_label("Not found · synced 3 days ago")
            .count(),
        2
    );
    // Greyed while not found.
    let sync_now = |harness: &Harness<'_, App>| -> Vec<bool> {
        harness
            .query_all_by_label("Sync now")
            .map(|node| node.accesskit_node().is_disabled())
            .collect()
    };
    assert_eq!(sync_now(&harness), [true, true]);
    // mDNS finds the desk: its row says so and its Sync now asks the
    // joining thread; the phone, which never hosted, cannot be joined.
    syncing.set_found(["desk-2".to_string()].into());
    harness.step();
    assert!(shows(&harness, "Reachable · synced 3 days ago"));
    assert_eq!(sync_now(&harness), [false, true]);
    harness
        .query_all_by_label("Sync now")
        .next()
        .ok_or("Sync now")?
        .click_accesskit();
    harness.step();
    harness.step();
    assert!(syncing.asked("desk-2"));
    assert!(!syncing.asked("phone"));
    assert!(shows(&harness, "Syncing…"));
    Ok(())
}

#[test]
fn a_paired_device_counts_as_reachable_two_minutes_after_it_synced() {
    let now = chrono::Utc::now();
    let ago = |minutes| now - chrono::Duration::minutes(minutes);
    assert!(reachable(false, ago(1), now));
    assert!(!reachable(false, ago(2), now));
    assert!(reachable(true, ago(600), now));
}

#[test]
fn the_last_sync_reads_in_minutes_hours_then_days_of_the_calendar() -> TestResult {
    use chrono::TimeZone;
    let t = oldbrainfix_gui::l10n::L10n::new("en");
    let wall: oldbrainfix_gui::Wall =
        Arc::new(|utc: chrono::DateTime<chrono::Utc>| utc.naive_utc());
    let at = |d, h, m| {
        chrono::Utc
            .with_ymd_and_hms(2026, 12, d, h, m, 0)
            .single()
            .ok_or("a time")
    };
    let now = at(13, 9, 30)?;
    let said = |last| synced_ago(&t, last, now, &wall);
    assert_eq!(said(at(13, 9, 30)?), "synced just now");
    assert_eq!(said(at(13, 9, 29)?), "synced 1 min ago");
    assert_eq!(said(at(13, 9, 25)?), "synced 5 min ago");
    assert_eq!(said(at(13, 8, 30)?), "synced 1 hour ago");
    assert_eq!(said(at(13, 0, 10)?), "synced 9 hours ago");
    // Before midnight is yesterday, however few hours ago.
    assert_eq!(said(at(12, 23, 0)?), "synced yesterday");
    assert_eq!(said(at(10, 12, 0)?), "synced 3 days ago");
    let de = oldbrainfix_gui::l10n::L10n::new("de");
    assert_eq!(
        synced_ago(&de, at(12, 23, 0)?, now, &wall),
        "gestern synchronisiert"
    );
    assert_eq!(
        synced_ago(&de, at(13, 9, 25)?, now, &wall),
        "vor 5 Min. synchronisiert"
    );
    Ok(())
}

#[test]
fn conflicts_an_automatic_sync_brought_are_announced_until_sync_shows() -> TestResult {
    let desk = store(1)?;
    let phone = store(2)?;
    let note = Notes::new(&desk).capture("nees mor sauce", None, None)?;
    send(&desk, &phone)?;
    Notes::new(&phone).edit(&note.id, "From the phone")?;
    Notes::new(&desk).edit(&note.id, "Edited at the desk")?;
    send(&phone, &desk)?;
    desk.set_conflicts_arrived(true)?;

    let mut app = App::new(desk, "en");
    app.set_sync_host(Some(IpAddr::V4(Ipv4Addr::LOCALHOST)), "Desk");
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
    harness.step();
    assert_eq!(harness.state().arrived_conflicts(), 1);
    assert!(
        harness
            .query_all_by_label_contains("A sync found something changed on both Devices")
            .next()
            .is_some(),
        "the announcement"
    );
    // Review beside it, a button (obf-1113), leads to Sync as the
    // words do.
    harness
        .query_all_by_role_and_label(Role::Button, "Review")
        .next()
        .ok_or("Review")?
        .click_accesskit();
    step_until(&mut harness, |app| app.sync_host().hosting())?;
    harness.step();
    // The dialog shows from its second frame (egui 0.37).
    harness.step();
    assert_eq!(harness.state().page(), Some(Page::Sync));
    assert!(shows(&harness, "Note text"));
    assert!(!harness.state().store().conflicts_arrived()?);
    assert_eq!(harness.state().arrived_conflicts(), 0);
    Ok(())
}

/// The phone writes `text` into a shared folder at `dir`, after a
/// Pairing with `desk` when `paired`.
fn phone_folder(desk: &Store, dir: &std::path::Path, text: &str, paired: bool) -> TestResult {
    use oldbrainfix_core::folder::{LocalFolder, folder_sync, random_nonce};
    use oldbrainfix_core::lan::answer_sync;
    let phone = store(2)?;
    if paired {
        let request = sync_request(&phone, &desk.version_vector()?, "Pixel", "", "")?;
        let (answer, _) = answer_sync(desk, &request, "Desk")?.ok_or("an answer")?;
        apply_answer(&phone, &answer)?;
    }
    Notes::new(&phone).capture(text, None, None)?;
    folder_sync(&phone, &mut LocalFolder::new(dir), &mut random_nonce)?;
    Ok(())
}

fn sync_view(
    desk: Store,
    dir: &std::path::Path,
) -> Result<Harness<'static, App>, Box<dyn std::error::Error>> {
    dialog(desk, dir, Page::Sync)
}

/// The Pair a Device dialog, where another Device's code is typed.
fn pair_view(desk: Store) -> Result<Harness<'static, App>, Box<dyn std::error::Error>> {
    dialog(desk, std::path::Path::new("/nonexistent"), Page::Pair)
}

fn dialog(
    desk: Store,
    dir: &std::path::Path,
    page: Page,
) -> Result<Harness<'static, App>, Box<dyn std::error::Error>> {
    let mut app = App::new(desk, "en");
    app.set_sync_host(Some(IpAddr::V4(Ipv4Addr::LOCALHOST)), "Desk");
    let path = dir.to_path_buf();
    app.set_folder_picker(Box::new(move |title| {
        assert_eq!(title, "Choose the shared folder");
        Some(path.clone())
    }));
    app.open(page);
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
    step_until(&mut harness, |app| app.sync_host().hosting())?;
    harness.step();
    Ok(harness)
}

#[test]
fn the_shared_folder_is_chosen_synced_and_forgotten() -> TestResult {
    let desk = store(1)?;
    let dir = tempfile::tempdir()?;
    phone_folder(&desk, dir.path(), "From the phone's folder", true)?;
    let mut harness = sync_view(desk, dir.path())?;
    assert!(shows(&harness, "Shared folder"));
    harness.get_by_label("Choose folder").click_accesskit();
    harness.step();
    harness.step();
    let desk = harness.state().store();
    assert_eq!(
        desk.sync_folder()?.as_deref(),
        Some(dir.path().to_string_lossy().as_ref())
    );
    let texts: Vec<String> = Notes::new(desk)
        .all()?
        .into_iter()
        .map(|n| n.text)
        .collect();
    assert_eq!(texts, vec!["From the phone's folder"]);
    assert!(shows(&harness, "Last synced"));
    assert!(shows(&harness, "came in"));
    // The desk's own files are there too, for the phone.
    let manifest = dir
        .path()
        .join("oldbrainfix-sync")
        .join(format!("{}.manifest", desk.device_id()?));
    assert!(manifest.is_file());

    harness.get_by_label("Sync now").click_accesskit();
    harness.step();
    harness.step();
    assert!(shows(&harness, "nothing new"));

    harness.get_by_label("Forget").click_accesskit();
    harness.step();
    harness.step();
    assert_eq!(harness.state().store().sync_folder()?, None);
    assert!(shows(&harness, "Choose folder"));
    assert!(manifest.is_file(), "the folder itself stays");
    Ok(())
}

#[test]
fn a_shared_folder_of_devices_never_paired_reads_as_nothing() -> TestResult {
    let desk = store(1)?;
    let dir = tempfile::tempdir()?;
    phone_folder(&desk, dir.path(), "Private", false)?;
    let mut harness = sync_view(desk, dir.path())?;
    harness.get_by_label("Choose folder").click_accesskit();
    harness.step();
    harness.step();
    assert!(Notes::new(harness.state().store()).all()?.is_empty());
    assert!(shows(&harness, "not paired with"));
    Ok(())
}

#[test]
fn the_folder_thread_syncs_at_once_and_on_its_own() -> TestResult {
    use std::sync::Arc;
    use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};
    let desk = Arc::new(store(1)?);
    let dir = tempfile::tempdir()?;
    phone_folder(&desk, dir.path(), "Through the folder", true)?;
    desk.choose_sync_folder(&dir.path().to_string_lossy())?;
    let (stop, wanted) = (
        Arc::new(AtomicBool::new(false)),
        Arc::new(AtomicBool::new(false)),
    );
    let rounds = Arc::new(AtomicUsize::new(0));
    let thread = {
        let (desk, stop, wanted, rounds) =
            (desk.clone(), stop.clone(), wanted.clone(), rounds.clone());
        std::thread::spawn(move || {
            let syncing = oldbrainfix_gui::auto_sync::Syncing::default();
            oldbrainfix_gui::folder_sync::run(&desk, &stop, &wanted, &syncing, |_| {
                rounds.fetch_add(1, Ordering::SeqCst);
            });
        })
    };
    let wait = |n: usize| {
        for _ in 0..400 {
            if rounds.load(Ordering::SeqCst) >= n {
                return true;
            }
            std::thread::sleep(std::time::Duration::from_millis(10));
        }
        false
    };
    assert!(wait(1), "the first round comes at once");
    let texts: Vec<String> = Notes::new(&desk)
        .all()?
        .into_iter()
        .map(|n| n.text)
        .collect();
    assert_eq!(texts, vec!["Through the folder"]);
    wanted.store(true, Ordering::SeqCst);
    assert!(wait(2), "asked for, another comes before the half minute");
    stop.store(true, Ordering::SeqCst);
    thread.join().map_err(|_| "the thread")?;
    Ok(())
}

#[test]
fn a_folder_round_on_its_own_connection_shows_the_icon_then_what_came() -> TestResult {
    use oldbrainfix_gui::auto_sync::Syncing;
    use std::sync::atomic::{AtomicBool, AtomicU64, AtomicUsize, Ordering};
    let db = tempfile::tempdir()?;
    let dir = tempfile::tempdir()?;
    let path = db.path().join("oldbrainfix.db");
    let open = || {
        Store::open(&path, Box::new(chrono::Utc::now), || {
            Ok(SigningKey::from_seed([1; 32]))
        })
    };
    // The window's connection, and the folder thread's own (#225).
    let shown = Arc::new(open()?);
    let own = Arc::new(open()?);
    phone_folder(&own, dir.path(), "Through the folder", true)?;
    own.choose_sync_folder(&dir.path().to_string_lossy())?;
    let syncing = Syncing::default();
    let changes = Arc::new(AtomicU64::new(0));
    let mut app = App::new(shown.clone(), "en");
    app.watch_changes(changes.clone());
    app.set_syncing(syncing.clone());
    app.select(Selection::All);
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
    harness.step();
    assert!(harness.query_by_label("Syncing…").is_none());
    assert!(!shows(&harness, "Through the folder"));
    // While a sync runs, the activity icon stands in the menu bar, and
    // the window keeps drawing.
    syncing.during(oldbrainfix_gui::auto_sync::FOLDER, || -> TestResult {
        harness.step();
        let icon = harness.get_by_label("Syncing…").rect();
        let file = harness.get_by_label("File").rect();
        assert!(icon.top() < file.bottom() && icon.bottom() > file.top());
        harness.step();
        assert!(harness.query_by_label("Syncing…").is_some());
        Ok(())
    })?;
    harness.step();
    assert!(harness.query_by_label("Syncing…").is_none(), "gone with it");
    // A real round on the thread's own connection; the window's hears of
    // it and reads the log again.
    let (stop, wanted, rounds) = (
        Arc::new(AtomicBool::new(false)),
        Arc::new(AtomicBool::new(false)),
        Arc::new(AtomicUsize::new(0)),
    );
    let thread = {
        let (own, shown, changes) = (own.clone(), shown.clone(), changes.clone());
        let (stop, wanted, rounds, syncing) = (
            stop.clone(),
            wanted.clone(),
            rounds.clone(),
            syncing.clone(),
        );
        std::thread::spawn(move || {
            oldbrainfix_gui::folder_sync::run(&own, &stop, &wanted, &syncing, |result| {
                if !result.applied.is_empty() {
                    shown.changed_elsewhere();
                    changes.fetch_add(1, Ordering::SeqCst);
                }
                rounds.fetch_add(1, Ordering::SeqCst);
            });
        })
    };
    for _ in 0..400 {
        if rounds.load(Ordering::SeqCst) >= 1 {
            break;
        }
        harness.step();
        std::thread::sleep(std::time::Duration::from_millis(10));
    }
    stop.store(true, Ordering::SeqCst);
    thread.join().map_err(|_| "the thread")?;
    assert_eq!(rounds.load(Ordering::SeqCst), 1);
    harness.step();
    assert!(shows(&harness, "Through the folder"));
    assert!(harness.query_by_label("Syncing…").is_none());
    Ok(())
}

#[test]
fn a_sync_shows_the_icon_at_the_bars_right_end_whose_click_opens_running() -> TestResult {
    let syncing = Syncing::default();
    let mut app = App::new(Arc::new(store(1)?), "en");
    app.set_syncing(syncing.clone());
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
    harness.step();
    harness.step();
    assert!(harness.query_by_label("Syncing…").is_none(), "idle: none");
    let idle = harness.get_by_label("File").rect();
    syncing.during(oldbrainfix_gui::auto_sync::FOLDER, || -> TestResult {
        harness.step();
        let icon = harness.get_by_label("Syncing…").rect();
        let file = harness.get_by_label("File").rect();
        // The bar keeps its height: nothing under it moves.
        assert_eq!(file, idle);
        // In the bar's row, at its right end: inside the window's margin
        // of 8 and the bar's own of 8.
        assert!(icon.top() < file.bottom() && icon.bottom() > file.top());
        assert!(icon.left() > file.right());
        assert!(icon.right() > 1280.0 - 16.0 - 1.0, "{icon:?}");
        assert!(icon.right() <= 1280.0 - 8.0 + 0.01, "{icon:?}");
        assert!(icon.width() <= oldbrainfix_gui::activity_icon::SIDE + 0.01);
        // A click on it opens the page Running (obf-1078).
        harness.get_by_label("Syncing…").click();
        harness.step();
        harness.step();
        assert_eq!(harness.state().page(), Some(Page::Running));
        Ok(())
    })?;
    Ok(())
}

/// A phone that met `desk` once, as at a Pairing.
fn paired_phone(desk: &Store) -> Result<Store, Box<dyn std::error::Error>> {
    use oldbrainfix_core::lan::answer_sync;
    let phone = store(2)?;
    let request = sync_request(&phone, &desk.version_vector()?, "Pixel", "", "")?;
    let (answer, _) = answer_sync(desk, &request, "Desk")?.ok_or("an answer")?;
    apply_answer(&phone, &answer)?;
    Ok(phone)
}

fn texts_of(store: &Store) -> Result<Vec<String>, Box<dyn std::error::Error>> {
    let mut texts: Vec<String> = Notes::new(store)
        .all()?
        .into_iter()
        .map(|n| n.text)
        .collect();
    texts.sort();
    Ok(texts)
}

#[test]
fn a_bundle_is_imported_and_one_saved_in_the_sync_dialog() -> TestResult {
    use oldbrainfix_core::bundle::{import_bundle, write_bundle_now};
    let desk = store(1)?;
    let phone = paired_phone(&desk)?;
    Notes::new(&phone).capture("From the phone's bundle", None, None)?;
    let dir = tempfile::tempdir()?;
    let from_phone = dir.path().join("phone.obfsync");
    write_bundle_now(&phone, &from_phone, None)?;
    Notes::new(&desk).capture("From the desk", None, None)?;

    let mut harness = sync_view(desk, dir.path())?;
    let saved = dir.path().join("for-the-phone");
    {
        let app = harness.state_mut();
        let (open, save) = (from_phone.clone(), saved.clone());
        app.set_bundle_dialogs(
            Box::new(move |title, name| {
                assert_eq!(title, "Save the sync bundle");
                assert!(name.starts_with("oldbrainfix-") && name.ends_with(".obfsync"));
                Some(save.clone())
            }),
            Box::new(move |title| {
                assert_eq!(title, "Open a bundle or a sent Note");
                Some(open.clone())
            }),
        );
    }
    assert!(shows(&harness, "Sync bundle"));
    harness.get_by_label("Import bundle…").click_accesskit();
    harness.step();
    harness.step();
    // Only that it came in; the click shows how much.
    assert_eq!(harness.state().notice(), Some("Bundle imported."));
    assert!(!shows(&harness, "came in with the bundle"));
    harness.get_by_label("Bundle imported.").click_accesskit();
    harness.step();
    harness.step();
    // The dialog shows from its second frame (egui 0.37).
    harness.step();
    assert!(shows(&harness, "came in with the bundle"));
    harness
        .get_all_by_label("Close")
        .last()
        .ok_or("Close")?
        .click_accesskit();
    harness.step();
    harness.step();
    assert!(!shows(&harness, "came in with the bundle"));
    let desk = harness.state().store();
    assert_eq!(
        texts_of(desk)?,
        vec!["From the desk", "From the phone's bundle"]
    );

    harness.get_by_label("Save bundle…").click_accesskit();
    harness.step();
    harness.step();
    assert_eq!(
        harness.state().notice(),
        Some("Bundle saved. Send it to the other Device and import it there.")
    );
    let file = saved.with_extension("obfsync");
    assert!(file.is_file(), "the extension is added");
    import_bundle(&phone, &file)?;
    assert_eq!(texts_of(&phone)?, texts_of(harness.state().store())?);
    Ok(())
}

/// Whether the radio button `label` is the one picked.
fn picked(harness: &Harness<'_, App>, label: &str) -> bool {
    harness
        .get_by_role_and_label(Role::RadioButton, label)
        .accesskit_node()
        .toggled()
        == Some(Toggled::True)
}

#[test]
fn a_bundle_is_for_the_device_picked_with_its_radio_button() -> TestResult {
    let desk = store(1)?;
    Notes::new(&desk).capture("From the desk", None, None)?;
    // The phone holds all the desk has; a bundle for it has nothing new.
    let phone = paired_phone(&desk)?;
    pair(&desk, &phone.device_id()?)?;
    let dir = tempfile::tempdir()?;
    let mut harness = sync_view(desk, dir.path())?;
    let saved = Arc::new(AtomicBool::new(false));
    {
        let saved = saved.clone();
        let file = dir.path().join("bundle");
        harness.state_mut().set_bundle_dialogs(
            Box::new(move |_, _| {
                saved.store(true, Ordering::SeqCst);
                Some(file.clone())
            }),
            Box::new(|_| None),
        );
    }
    assert!(picked(&harness, "Everything"));
    assert!(!picked(&harness, "Pixel"));
    harness
        .get_by_role_and_label(Role::RadioButton, "Pixel")
        .click_accesskit();
    harness.step();
    harness.step();
    assert!(picked(&harness, "Pixel"));
    assert!(!picked(&harness, "Everything"));
    harness.get_by_label("Save bundle…").click_accesskit();
    harness.step();
    harness.step();
    assert_eq!(
        harness.state().notice(),
        Some("There is nothing new to send.")
    );
    assert!(!saved.load(Ordering::SeqCst), "not even asked where to");

    harness
        .get_by_role_and_label(Role::RadioButton, "Everything")
        .click_accesskit();
    harness.step();
    harness.step();
    assert!(picked(&harness, "Everything"));
    harness.get_by_label("Save bundle…").click_accesskit();
    harness.step();
    harness.step();
    assert!(saved.load(Ordering::SeqCst));
    assert_eq!(
        harness.state().notice(),
        Some("Bundle saved. Send it to the other Device and import it there.")
    );
    Ok(())
}

#[test]
fn a_bundle_dropped_onto_the_window_is_imported_and_strangers_told_to_pair() -> TestResult {
    use oldbrainfix_core::bundle::write_bundle_now;
    let desk = store(1)?;
    let phone = paired_phone(&desk)?;
    Notes::new(&phone).capture("Dropped in", None, None)?;
    let stranger = store(3)?;
    Notes::new(&stranger).capture("Private", None, None)?;
    let dir = tempfile::tempdir()?;
    let paired = dir.path().join("paired.obfsync");
    let foreign = dir.path().join("foreign.obfsync");
    let junk = dir.path().join("junk.obfsync");
    write_bundle_now(&phone, &paired, None)?;
    write_bundle_now(&stranger, &foreign, None)?;
    std::fs::write(&junk, b"no zip")?;

    let mut app = App::new(desk, "en");
    app.select(Selection::Agenda);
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
    let drop = |harness: &mut Harness<'_, App>, path: &std::path::Path| {
        harness.input_mut().dropped_files =
            vec![std::sync::Arc::new(Dropped(path.to_path_buf())) as egui::DroppedFileHandle];
        harness.run();
    };
    // The click on a failure opens why and what to do, then Close.
    let why = |harness: &mut Harness<'_, App>, cause: &str| -> TestResult {
        assert_eq!(
            harness.state().notice(),
            Some("The bundle was not imported.")
        );
        assert!(!shows(harness, cause));
        harness
            .get_by_label("The bundle was not imported.")
            .click_accesskit();
        harness.run();
        assert_eq!(harness.state().notice(), None);
        assert!(shows(harness, "Bundle not imported"));
        assert!(shows(harness, cause));
        harness
            .get_all_by_label("Close")
            .last()
            .ok_or("Close")?
            .click_accesskit();
        harness.run();
        assert!(!shows(harness, "Bundle not imported"));
        Ok(())
    };
    drop(&mut harness, &paired);
    assert_eq!(harness.state().notice(), Some("Bundle imported."));
    assert_eq!(texts_of(harness.state().store())?, vec!["Dropped in"]);
    drop(&mut harness, &foreign);
    why(&mut harness, "Pair the two Devices first")?;
    assert_eq!(texts_of(harness.state().store())?, vec!["Dropped in"]);
    drop(&mut harness, &junk);
    why(&mut harness, "no sync bundle this app can read")?;
    Ok(())
}

#[test]
fn a_device_that_needs_an_update_is_announced_which_one_behind_the_click() -> TestResult {
    use oldbrainfix_core::sync::UpdateNeeded;
    let desk = store(1)?;
    desk.remember_device(&oldbrainfix_core::PairedDevice {
        id: "phone".into(),
        name: "Pixel".into(),
        fingerprint: String::new(),
        host: None,
        port: None,
        last_sync: chrono::Utc::now(),
        shared: false,
    })?;
    // A phone of an older version was refused while nobody looked.
    desk.note_update_needed("phone", UpdateNeeded::There)?;
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 900.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            App::new(desk, "en"),
        );
    harness.step();
    let text = "Old Brain Fix on Pixel needs an update to sync with this Device.";
    // Only that an update is needed: the Device's name behind the click.
    assert!(shows(&harness, "An update is needed to sync."));
    assert!(!shows(&harness, text));
    assert!(
        harness.state().store().take_update_notices()?.is_empty(),
        "taken once"
    );
    harness
        .get_by_label("An update is needed to sync.")
        .click_accesskit();
    harness.step();
    harness.step();
    // The dialog shows from its second frame (egui 0.37).
    harness.step();
    assert!(!shows(&harness, "An update is needed to sync."));
    assert!(shows(&harness, "Update needed"));
    assert!(shows(&harness, text));
    assert!(shows(
        &harness,
        "Install the latest Old Brain Fix on the Device named, then sync again."
    ));
    harness
        .get_all_by_label("Close")
        .last()
        .ok_or("Close")?
        .click_accesskit();
    harness.step();
    harness.step();
    assert!(!shows(&harness, text));
    Ok(())
}

fn hex(bytes: &[u8]) -> String {
    bytes.iter().map(|b| format!("{b:02x}")).collect()
}

/// Types `code` into the pair code field and clicks "Sync with this code".
fn type_code(harness: &mut Harness<'_, App>, code: &str) {
    harness
        .get_by_role(egui::accesskit::Role::TextInput)
        .click();
    harness.step();
    harness.get_by(|n| n.is_focused()).type_text(code);
    harness.step();
    harness
        .get_by_label("Sync with this code")
        .click_accesskit();
    harness.step();
}

#[test]
fn the_desktop_joins_a_phone_by_its_code_and_waits_while_the_phone_asks() -> TestResult {
    let phone = Arc::new(store(2)?);
    Notes::new(&phone).capture("From the phone", None, None)?;
    let identity = phone.tls_identity()?;
    let host = Host::start(&identity, "246810", Some(IpAddr::V4(Ipv4Addr::LOCALHOST)))?;
    let code = host.pair_code(true);
    // The phone's host holds `POST /sync` until its user says yes.
    let (yes, asked) = std::sync::mpsc::channel::<()>();
    let stop = Arc::new(AtomicBool::new(false));
    let served = {
        let (phone, stop) = (phone.clone(), stop.clone());
        std::thread::spawn(move || -> Result<(), String> {
            while !stop.load(Ordering::Relaxed) {
                let Some(request) = host.wait_request(Duration::from_millis(20)) else {
                    continue;
                };
                if request.path == "/sync" {
                    asked.recv().map_err(|e| e.to_string())?;
                }
                let (response, session) =
                    phone.serve(&request, "Phone").map_err(|e| e.to_string())?;
                request.reply(response);
                if let Some(session) = session {
                    phone.remember_joiner(&session).map_err(|e| e.to_string())?;
                }
            }
            Ok(())
        })
    };

    let desk = store(1)?;
    Notes::new(&desk).capture("From the desk", None, None)?;
    let mut harness = pair_view(desk)?;
    assert!(shows(&harness, "Sync with a Device that shows its code"));
    type_code(&mut harness, &code);
    assert!(harness.state().sync_host().joining());
    harness.step();
    // The phone may ask its user first: confirmed there (obf-1171).
    assert!(shows(&harness, "Confirm on the other Device…"));
    assert!(harness.query_by_label("Sync with this code").is_none());

    yes.send(())?;
    step_until(&mut harness, |app| !app.sync_host().joining())?;
    harness.step();
    stop.store(true, Ordering::Relaxed);
    served.join().map_err(|_| "host thread")??;
    assert!(shows(&harness, "Synced with Phone: "));
    assert!(harness.query_by_label("Sync with this code").is_some());

    let desk = harness.state().store();
    for store in [desk, &*phone] {
        let mut texts = texts_of(store)?;
        texts.sort();
        assert_eq!(texts, ["From the desk", "From the phone"]);
    }
    // Each keeps the other's whole certificate, to join it again later.
    let on_desk = desk.paired_device(&phone.device_id()?)?.ok_or("paired")?;
    assert_eq!(on_desk.name, "Phone");
    assert_eq!(on_desk.fingerprint, hex(&identity.fingerprint));
    let on_phone = phone.paired_device(&desk.device_id()?)?.ok_or("paired")?;
    assert_eq!(on_phone.name, "Desk");
    assert_eq!(on_phone.fingerprint, hex(&desk.tls_identity()?.fingerprint));
    Ok(())
}

#[test]
fn a_typed_text_that_is_no_code_says_so_under_the_field() -> TestResult {
    let mut harness = pair_view(store(1)?)?;
    harness
        .get_by_role(egui::accesskit::Role::TextInput)
        .click();
    harness.step();
    harness.get_by(|n| n.is_focused()).type_text("hello");
    harness.step();
    harness.key_press(egui::Key::Enter);
    harness.step();
    harness.step();
    assert!(!harness.state().sync_host().joining());
    assert!(shows(&harness, "That is not a pair code."));
    Ok(())
}

#[test]
fn a_code_of_a_later_version_says_an_update_is_needed() -> TestResult {
    let mut harness = pair_view(store(1)?)?;
    let code = encode_pair_code(
        Ipv4Addr::new(192, 168, 1, 20),
        4000,
        "123456",
        &[7; 8],
        true,
    );
    harness
        .get_by_role(egui::accesskit::Role::TextInput)
        .click();
    harness.step();
    harness
        .get_by(|n| n.is_focused())
        .type_text(&format!("2{}", code.replace('_', "")));
    harness.step();
    harness.key_press(egui::Key::Enter);
    harness.step();
    harness.step();
    assert!(!harness.state().sync_host().joining());
    assert!(shows(
        &harness,
        "This code comes from a newer Old Brain Fix."
    ));
    Ok(())
}

#[test]
fn every_failure_of_a_join_is_said_under_the_field() -> TestResult {
    let mut harness = pair_view(store(1)?)?;
    // A break-off is tried again, here without waiting.
    harness.state_mut().set_join_waits(vec![Duration::ZERO; 2]);
    let code = encode_pair_code(
        Ipv4Addr::new(192, 168, 1, 20),
        4000,
        "123456",
        &[7; 8],
        true,
    );
    let said = [
        (
            SyncFailure::NotPrivate,
            "This code points outside your home network.",
        ),
        (SyncFailure::Unreachable, "The other Device did not answer."),
        (
            SyncFailure::WrongHost,
            "This is not the Device the code belongs to.",
        ),
        (
            SyncFailure::WrongPin,
            "The PIN does not match. Type the code again.",
        ),
        (
            SyncFailure::Locked,
            "There were too many wrong tries. Show a new code",
        ),
        (
            SyncFailure::Declined,
            "The other Device said no to this one.",
        ),
        (
            SyncFailure::UpdateHere,
            "Old Brain Fix on this Device needs an update",
        ),
        (
            SyncFailure::UpdateThere,
            "Old Brain Fix on the other Device needs an update",
        ),
        (
            SyncFailure::Failed,
            "The sync stopped before it finished. Both Devices on the same Wi-Fi? Try again.",
        ),
    ];
    // Whatever else broke is said as stopped.
    harness
        .state_mut()
        .set_joiner(Arc::new(|_: &Store, _: &PairInfo, _: &str| {
            Err(Error::Invalid("tls".into()))
        }));
    type_code(&mut harness, &code);
    step_until(&mut harness, |app| !app.sync_host().joining())?;
    harness.step();
    assert!(shows(
        &harness,
        "The sync stopped before it finished. Both Devices on the same Wi-Fi? Try again."
    ));
    for (failure, text) in said {
        harness
            .state_mut()
            .set_joiner(Arc::new(move |_: &Store, _: &PairInfo, _: &str| {
                Err(Error::Sync(failure))
            }));
        // The code stays in the field after a failure, to be fixed.
        harness
            .get_by_label("Sync with this code")
            .click_accesskit();
        harness.step();
        step_until(&mut harness, |app| !app.sync_host().joining())?;
        harness.step();
        assert!(shows(&harness, text), "{failure:?}");
    }
    Ok(())
}

/// Joins as a Device holding a Note would answer, after breaking off
/// `breaks` times, then failing with `then` if any; counts its tries.
fn breaking_joiner(
    breaks: usize,
    then: Option<SyncFailure>,
    tries: &Arc<AtomicUsize>,
) -> oldbrainfix_gui::sync_view::Joiner {
    let tries = tries.clone();
    Arc::new(move |desk: &Store, _: &PairInfo, _: &str| {
        let tried = tries.fetch_add(1, Ordering::SeqCst);
        if tried < breaks {
            return Err(Error::Sync(SyncFailure::Failed));
        }
        if let Some(failure) = then {
            return Err(Error::Sync(failure));
        }
        use oldbrainfix_core::lan::answer_sync;
        let other = store(3).map_err(|e| Error::Invalid(e.to_string()))?;
        Notes::new(&other).capture("From the other", None, None)?;
        let request = sync_request(desk, &other.version_vector()?, "Desk", "", "")?;
        let (answer, _) = answer_sync(&other, &request, "Other")?
            .ok_or_else(|| Error::Invalid("no answer".into()))?;
        Ok(JoinResult {
            session: apply_answer(desk, &answer)?,
            entries_sent: 0,
            blobs_sent: 0,
            blobs_received: 0,
        })
    })
}

/// A code for a Device at a private address.
fn private_code() -> String {
    encode_pair_code(
        Ipv4Addr::new(192, 168, 1, 20),
        4000,
        "123456",
        &[7; 8],
        true,
    )
}

#[test]
fn a_join_that_broke_off_twice_goes_through_on_the_third_try() -> TestResult {
    let mut harness = pair_view(store(1)?)?;
    let tries = Arc::new(AtomicUsize::new(0));
    harness.state_mut().set_join_waits(vec![Duration::ZERO; 2]);
    harness
        .state_mut()
        .set_joiner(breaking_joiner(2, None, &tries));
    type_code(&mut harness, &private_code());
    step_until(&mut harness, |app| !app.sync_host().joining())?;
    harness.step();
    assert_eq!(tries.load(Ordering::SeqCst), 3);
    assert!(harness.state().sync_host().synced());
    assert!(!shows(&harness, "The sync stopped before it finished."));
    Ok(())
}

#[test]
fn a_join_that_keeps_breaking_off_tries_three_times_then_says_what_to_do() -> TestResult {
    let mut harness = pair_view(store(1)?)?;
    let tries = Arc::new(AtomicUsize::new(0));
    harness.state_mut().set_join_waits(vec![Duration::ZERO; 2]);
    harness
        .state_mut()
        .set_joiner(breaking_joiner(usize::MAX, None, &tries));
    type_code(&mut harness, &private_code());
    step_until(&mut harness, |app| !app.sync_host().joining())?;
    harness.step();
    assert_eq!(tries.load(Ordering::SeqCst), 3);
    assert!(!harness.state().sync_host().synced());
    assert!(shows(
        &harness,
        "The sync stopped before it finished. Both Devices on the same Wi-Fi? Try again."
    ));
    assert!(!shows(&harness, "sync: Failed"));
    Ok(())
}

#[test]
fn a_refused_join_is_not_tried_again_nor_a_break_off_after_it() -> TestResult {
    let mut harness = pair_view(store(1)?)?;
    harness.state_mut().set_join_waits(vec![Duration::ZERO; 2]);
    // Refused at once: one try.
    let tries = Arc::new(AtomicUsize::new(0));
    harness
        .state_mut()
        .set_joiner(breaking_joiner(0, Some(SyncFailure::WrongPin), &tries));
    type_code(&mut harness, &private_code());
    step_until(&mut harness, |app| !app.sync_host().joining())?;
    harness.step();
    assert_eq!(tries.load(Ordering::SeqCst), 1);
    assert!(shows(&harness, "The PIN does not match."));
    // Broken off once, then refused: the refusal is said, no third try.
    let tries = Arc::new(AtomicUsize::new(0));
    harness
        .state_mut()
        .set_joiner(breaking_joiner(1, Some(SyncFailure::Locked), &tries));
    harness
        .get_by_label("Sync with this code")
        .click_accesskit();
    harness.step();
    step_until(&mut harness, |app| !app.sync_host().joining())?;
    harness.step();
    assert_eq!(tries.load(Ordering::SeqCst), 2);
    assert!(shows(&harness, "There were too many wrong tries."));
    Ok(())
}

#[test]
fn a_join_waits_2_s_then_4_s_between_its_tries() {
    assert_eq!(
        oldbrainfix_gui::sync_view::JOIN_RETRY_WAITS,
        [Duration::from_secs(2), Duration::from_secs(4)]
    );
}

#[test]
fn a_phone_that_joined_the_desktop_is_remembered_with_its_certificate() -> TestResult {
    let mut harness = pair_view(store(1)?)?;
    let code = harness
        .state()
        .sync_host()
        .host()
        .ok_or("hosting")?
        .pair_code(true);
    // The phone joins as the cores do, naming the certificate it hosts with.
    let joined = std::thread::spawn(move || -> Result<(String, String), String> {
        let fail = |e: &dyn std::fmt::Display| e.to_string();
        let phone = store(2).map_err(|e| fail(&e))?;
        let print = hex(&phone.tls_identity().map_err(|e| fail(&e))?.fingerprint);
        let info = decode_pair_code(&code).ok_or("a code")?;
        lan_sync(&phone, &info, "Pixel").map_err(|e| fail(&e))?;
        Ok((phone.device_id().map_err(|e| fail(&e))?, print))
    });
    step_until(&mut harness, |app| app.sync_host().asking().is_some())?;
    harness.step();
    harness.get_by_label("Trust").click_accesskit();
    harness.step();
    let (phone_id, print) = joined.join().map_err(|_| "joiner")??;
    let paired = harness
        .state()
        .store()
        .paired_device(&phone_id)?
        .ok_or("paired")?;
    assert_eq!(paired.name, "Pixel");
    assert_eq!(paired.fingerprint, print);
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
