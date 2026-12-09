// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use std::collections::HashMap;
use std::net::{IpAddr, Ipv4Addr};
use std::time::Duration;

use super::*;
use crate::backup::{Kdf, set_up, system_random, write_backup};
use crate::lan::{
    DEVICE_HEADER, GO_ON, Joining, NONCE_HEADER, PROOF_HEADER, answer_sync_inviting,
    apply_answer_as, paired_proof_bytes, sync_request, sync_request_as,
};
use crate::legacy::{COPY_NAME, held_all, offer_for as legacy_offer_for, removal_for};
use crate::shared::{AreaRole, Invite};
use crate::signing::SigningKey;
use crate::store::tests::ticking;
use crate::{OwnProfile, PairedDevice, Places};
use serde_json::json;

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;
type Made<T> = std::result::Result<T, Box<dyn std::error::Error>>;

const CHEAP: Kdf = Kdf {
    memory: 64,
    iterations: 1,
    parallelism: 1,
};

/// One clock for every Device of a test, a second further at each
/// reading, so what was written later wins everywhere.
static TICKS: std::sync::atomic::AtomicI64 = std::sync::atomic::AtomicI64::new(0);

fn device(seed: u8, name: &str) -> Made<Store> {
    let start = ticking()();
    let clock: crate::Clock = Box::new(move || {
        let n = TICKS.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
        start + chrono::Duration::seconds(n)
    });
    let store = Store::in_memory(clock, move || Ok(SigningKey::from_seed([seed; 32])))?;
    let own = OwnProfile::new(&store);
    own.apply_defaults("Device", None)?;
    own.rename(name)?;
    Ok(store)
}

fn remember(store: &Store, peer: &Store) -> TestResult {
    store.remember_device(&PairedDevice {
        id: peer.device_id()?,
        name: String::new(),
        fingerprint: String::new(),
        host: None,
        port: None,
        last_sync: store.now(),
        shared: true,
    })?;
    Ok(())
}

/// Ann with Backups set up and Ben a Member of her Household, so each
/// keeps the other's Profile and key, paired by that invite; Ben is
/// Ann's Legacy Contact, and Ann's copy of her Backup is made.
struct Pair {
    ann: Store,
    ben: Store,
    ann_dirs: LegacyDirs,
    ben_dirs: LegacyDirs,
    _dir: tempfile::TempDir,
}

fn pair() -> Made<Pair> {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let house = Places::new(&ann).add_area("Household")?;
    let invite = Invite {
        area: ann.share(&house.id)?,
        role: AreaRole::Member,
    };
    let request = sync_request_as(
        &ben,
        &ann.version_vector()?,
        "Phone",
        &ann.device_id()?,
        "",
        Joining::Invited,
    )?;
    let (answer, _) =
        answer_sync_inviting(&ann, &request, "Desk", Some(&invite))?.ok_or("an answer")?;
    apply_answer_as(&ben, &answer, true, None)?;
    remember(&ann, &ben)?;
    remember(&ben, &ann)?;
    set_up(&ann, "correct horse battery", CHEAP, &mut system_random)?;
    let dir = tempfile::tempdir()?;
    let ann_dirs = LegacyDirs::in_dir(&dir.path().join("ann"))?;
    let ben_dirs = LegacyDirs::in_dir(&dir.path().join("ben"))?;
    ann.name_legacy_contact(&ben.device_id()?, &mut system_random)?;
    let backup = dir.path().join("backup.obfbackup");
    write_backup(&ann, &backup, &mut system_random)?;
    legacy::make_copy(&ann, &backup, &ann_dirs.own, &mut system_random)?;
    Ok(Pair {
        ann,
        ben,
        ann_dirs,
        ben_dirs,
        _dir: dir,
    })
}

/// A request from `from` to `to`'s paired host, handed over with the
/// proof over a nonce, and `notice` in [`LEGACY_HEADER`] when given.
fn request(
    from: &Store,
    to: &Store,
    method: &str,
    path: &str,
    notice: Option<&Value>,
    body: Vec<u8>,
) -> Made<Request> {
    let proof = from
        .signing_key()?
        .sign(&paired_proof_bytes(&to.device_id()?, "n0nce"));
    let mut headers = vec![
        (DEVICE_HEADER.to_string(), from.device_id()?),
        (NONCE_HEADER.to_string(), "n0nce".to_string()),
        (PROOF_HEADER.to_string(), proof),
    ];
    if let Some(notice) = notice {
        headers.push((LEGACY_HEADER.to_string(), encode_notice(notice)));
    }
    Ok(Request::handed_over(method, path, headers, body, true).0)
}

fn notice_of(response: &Response) -> Option<Value> {
    let header = response
        .headers
        .iter()
        .find(|(k, _)| k == LEGACY_HEADER)
        .map(|(_, v)| v.as_str());
    decode_notice(header)
}

fn offered(p: &Pair) -> Made<Value> {
    let offer = legacy_offer_for(&p.ann, &p.ben.device_id()?, &p.ann_dirs.own)?;
    Ok(offer.ok_or("an offer")?.notice)
}

/// The head of Ann's `POST /legacy` with `notice` and a body of
/// `length`, as Ben's paired host answers it.
fn head(p: &Pair, notice: &Value, length: u64) -> Made<Response> {
    let head = request(
        &p.ann,
        &p.ben,
        "POST",
        LEGACY_PATH,
        Some(notice),
        Vec::new(),
    )?
    .awaiting(length);
    Ok(p.ben.serve_paired_with(&head, "Ben", Some(&p.ben_dirs))?.0)
}

#[test]
fn the_contacts_host_takes_the_body_of_a_copy_signed_for_it() -> TestResult {
    let p = pair()?;
    let notice = offered(&p)?;
    let copy = p.ann_dirs.own.join(COPY_NAME);
    let length = std::fs::metadata(&copy)?.len();
    let answer = head(&p, &notice, length)?;
    assert_eq!(answer.status, GO_ON);
    let spool = answer.file.ok_or("where the body goes")?;
    assert!(spool.starts_with(&p.ben_dirs.held));
    // The body arrived there: the copy is taken.
    std::fs::copy(&copy, &spool)?;
    let mut body = request(
        &p.ann,
        &p.ben,
        "POST",
        LEGACY_PATH,
        Some(&notice),
        Vec::new(),
    )?;
    body.body_file = Some(spool.clone());
    let answer = p.ben.serve_paired_with(&body, "Ben", Some(&p.ben_dirs))?.0;
    assert_eq!(answer.status, 200);
    let held = held_all(&p.ben, &p.ben_dirs.held)?;
    assert_eq!(held.len(), 1);
    assert_eq!(std::fs::read(&held[0].path)?, std::fs::read(&copy)?);
    // Held as new, the same copy is not taken again.
    assert_eq!(head(&p, &notice, length)?.status, 409);
    Ok(())
}

#[test]
fn the_contacts_host_refuses_a_changed_notice_before_its_body() -> TestResult {
    let p = pair()?;
    let notice = offered(&p)?;
    let mut changed = notice.clone();
    changed["hash"] = json!("0".repeat(64));
    assert_eq!(head(&p, &changed, 10)?.status, 409);
    let mut elsewhere = notice.clone();
    elsewhere["to"] = json!(p.ann.device_id()?);
    assert_eq!(head(&p, &elsewhere, 10)?.status, 409);
    // Without a body to come, nothing is taken either.
    assert_eq!(head(&p, &notice, 0)?.status, 409);
    Ok(())
}

#[test]
fn the_contacts_host_refuses_a_copy_from_a_person_it_blocked() -> TestResult {
    let p = pair()?;
    let notice = offered(&p)?;
    assert_eq!(head(&p, &notice, 10)?.status, GO_ON);
    let ann = OwnProfile::new(&p.ann).get()?.ok_or("a Profile")?.id;
    p.ben.block_person(&ann, true)?;
    assert_eq!(head(&p, &notice, 10)?.status, 409);
    Ok(())
}

#[test]
fn the_owners_sync_answer_names_its_copy_and_hands_it_out() -> TestResult {
    let p = pair()?;
    let ann_id = p.ann.device_id()?;
    let body = sync_request(&p.ben, &HashMap::new(), "Ben", &ann_id, "")?;
    let sync = request(
        &p.ben,
        &p.ann,
        "POST",
        "/sync",
        None,
        body.to_string().into_bytes(),
    )?;
    let (answer, session) = p.ann.serve_paired_with(&sync, "Ann", Some(&p.ann_dirs))?;
    assert!(session.is_some());
    let named = notice_of(&answer).ok_or("the notice named")?;
    assert_eq!(named, offered(&p)?);
    // Without the directories, nothing is named.
    let again = request(
        &p.ben,
        &p.ann,
        "POST",
        "/sync",
        None,
        body.to_string().into_bytes(),
    )?;
    assert!(notice_of(&p.ann.serve_paired(&again, "Ann")?.0).is_none());

    let get = request(&p.ben, &p.ann, "GET", LEGACY_PATH, None, Vec::new())?;
    let copy = p.ann.serve_paired_with(&get, "Ann", Some(&p.ann_dirs))?.0;
    assert_eq!(copy.status, 200);
    let file = copy.file.clone().ok_or("the copy's file")?;
    let notice = notice_of(&copy).ok_or("the notice")?;
    assert!(legacy::copy_wanted(&p.ben, &notice, &p.ben_dirs.held)?);
    assert!(legacy::take_copy(&p.ben, &notice, &file, &p.ben_dirs.held)?.is_some());
    // Fetched by Ben's Device alone.
    let stranger = device(3, "Carl")?;
    let get = request(&stranger, &p.ann, "GET", LEGACY_PATH, None, Vec::new())?;
    let refused = p.ann.serve_paired_with(&get, "Ann", Some(&p.ann_dirs))?.0;
    assert_eq!(refused.status, 403);
    assert!(refused.file.is_none());
    Ok(())
}

#[test]
fn a_removal_posted_deletes_the_copy() -> TestResult {
    let p = pair()?;
    let notice = offered(&p)?;
    let copy = p.ann_dirs.own.join(COPY_NAME);
    let mut body = request(
        &p.ann,
        &p.ben,
        "POST",
        LEGACY_PATH,
        Some(&notice),
        Vec::new(),
    )?;
    body.body_file = Some(copy.clone());
    p.ben.serve_paired_with(&body, "Ben", Some(&p.ben_dirs))?;
    assert_eq!(held_all(&p.ben, &p.ben_dirs.held)?.len(), 1);
    let id = p.ann.legacy_contacts()?[0].id.clone();
    p.ann.remove_legacy_contact(&id)?;
    let removal = removal_for(&p.ann, &p.ben.device_id()?)?.ok_or("a removal")?;
    let post = request(
        &p.ann,
        &p.ben,
        "POST",
        LEGACY_PATH,
        Some(&removal),
        Vec::new(),
    )?;
    let answer = p.ben.serve_paired_with(&post, "Ben", Some(&p.ben_dirs))?.0;
    assert_eq!(answer.status, 200);
    assert!(held_all(&p.ben, &p.ben_dirs.held)?.is_empty());
    Ok(())
}

fn agent() -> ureq::Agent {
    // The phone pins the certificate by its fingerprint; here the
    // loopback is trusted outright.
    let config = ureq::Agent::config_builder()
        .tls_config(
            ureq::tls::TlsConfig::builder()
                .disable_verification(true)
                .build(),
        )
        .http_status_as_error(false)
        .build();
    ureq::Agent::new_with_config(config)
}

/// Posts `body` to `/legacy` on the paired host at `port` as the Device
/// of seed `seed`, with `notice`, as the Dart core's joiner does; the
/// status that came back.
fn post_over_loopback(
    port: u16,
    seed: u8,
    from: String,
    host_device: String,
    notice: String,
    body: Vec<u8>,
) -> std::result::Result<u16, String> {
    let fail = |e: &dyn std::fmt::Display| e.to_string();
    let agent = agent();
    let base = format!("https://127.0.0.1:{port}");
    let mut res = agent
        .get(format!("{base}/challenge"))
        .call()
        .map_err(|e| fail(&e))?;
    let text = res.body_mut().read_to_string().map_err(|e| fail(&e))?;
    let json: Value = serde_json::from_str(&text).map_err(|e| fail(&e))?;
    let nonce = json["nonce"].as_str().unwrap_or_default().to_string();
    let proof = SigningKey::from_seed([seed; 32]).sign(&paired_proof_bytes(&host_device, &nonce));
    let res = agent
        .post(format!("{base}{LEGACY_PATH}"))
        .header(DEVICE_HEADER, &from)
        .header(NONCE_HEADER, &nonce)
        .header(PROOF_HEADER, &proof)
        .header(LEGACY_HEADER, &notice)
        .send(body.as_slice())
        .map_err(|e| fail(&e))?;
    Ok(res.status().as_u16())
}

/// Ben's paired host over the loopback while `client` runs; what it
/// returned.
fn served(
    p: &Pair,
    client: impl FnOnce(u16) -> std::result::Result<u16, String> + Send + 'static,
) -> Made<u16> {
    let host = p.ben.start_paired_host(IpAddr::V4(Ipv4Addr::LOCALHOST))?;
    let port = host.port();
    let joined = std::thread::spawn(move || client(port));
    while !joined.is_finished() {
        if let Some(request) = host.wait_request(Duration::from_millis(5)) {
            let (response, _) = p
                .ben
                .serve_paired_with(&request, "Ben", Some(&p.ben_dirs))?;
            request.reply(response);
        }
    }
    Ok(joined.join().map_err(|_| "the client")??)
}

#[test]
fn a_copy_goes_over_the_loopback_and_a_refused_body_leaves_nothing() -> TestResult {
    let p = pair()?;
    let notice = offered(&p)?;
    let body = std::fs::read(p.ann_dirs.own.join(COPY_NAME))?;
    let (ann_id, ben_id) = (p.ann.device_id()?, p.ben.device_id()?);

    let mut changed = notice.clone();
    changed["hash"] = json!("0".repeat(64));
    let (from, to, forged, bytes) = (
        ann_id.clone(),
        ben_id.clone(),
        encode_notice(&changed),
        body.clone(),
    );
    let status = served(&p, move |port| {
        post_over_loopback(port, 1, from, to, forged, bytes)
    })?;
    assert_eq!(status, 409);
    assert_eq!(std::fs::read_dir(&p.ben_dirs.held)?.count(), 0);

    let signed = encode_notice(&notice);
    let status = served(&p, move |port| {
        post_over_loopback(port, 1, ann_id, ben_id, signed, body)
    })?;
    assert_eq!(status, 200);
    let held = held_all(&p.ben, &p.ben_dirs.held)?;
    assert_eq!(held.len(), 1);
    // Only the copy is left: the body taken in was deleted.
    assert_eq!(std::fs::read_dir(&p.ben_dirs.held)?.count(), 1);
    Ok(())
}
