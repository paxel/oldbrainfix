use super::*;
use crate::lan::{
    DEVICE_HEADER, FORMAT_HEADER, NONCE_HEADER, OWN_FORMATS, PROOF_HEADER, Request,
    paired_proof_bytes, sync_request,
};
use crate::store::tests::ticking;
use std::collections::HashMap;

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;

fn fixture() -> std::result::Result<Value, serde_json::Error> {
    serde_json::from_str(include_str!("../../../../fixtures/successor/expected.json"))
}

fn seed(hex_seed: &str) -> std::result::Result<[u8; 32], Box<dyn std::error::Error>> {
    let bytes = hex::decode(hex_seed)?;
    bytes.try_into().map_err(|_| "no seed".into())
}

fn store(seed: u8) -> Result<Store> {
    Store::in_memory(ticking(), move || Ok(SigningKey::from_seed([seed; 32])))
}

#[test]
fn the_statement_is_the_dart_cores_and_verifies_with_the_old_key_only() -> TestResult {
    let fixture = fixture()?;
    let text = |key: &str| fixture.get(key).and_then(Value::as_str).unwrap_or_default();
    let old = SigningKey::from_seed(seed(text("oldSeed"))?);
    let next = SigningKey::from_seed(seed(text("newSeed"))?);
    let made = SuccessorStatement::make(&old, KeyRecord::make(&next), text("fingerprint"));
    let written = fixture.get("statement").ok_or("no statement")?;
    assert_eq!(&made.to_json(), written);
    assert_eq!(made.header(), text("header"));
    assert_eq!(
        String::from_utf8(successor_bytes(
            &made.old,
            made.device(),
            &made.key.public_key,
            &made.fingerprint
        ))?,
        text("bytes")
    );
    let read = SuccessorStatement::from_header(Some(text("header"))).ok_or("unread")?;
    assert_eq!(read, made);
    assert!(read.signed_by(&old.public_key()));
    assert!(!read.signed_by(&next.public_key()));
    let moved = SuccessorStatement {
        fingerprint: "cd".repeat(32),
        ..read.clone()
    };
    assert!(!moved.signed_by(&old.public_key()));
    assert_eq!(SuccessorStatement::from_header(Some("nonsense")), None);
    Ok(())
}

/// The desktop, with `phone` paired by code and pinned as verified.
fn paired_desk(phone: &Store) -> Result<Store> {
    let desk = store(1)?;
    let first = sync_request(phone, &HashMap::new(), "Phone", "", "")?;
    desk.serve_sync(first.to_string().as_bytes(), "Desk")?;
    desk.remember_device(&PairedDevice {
        id: phone.device_id()?,
        name: "Phone".into(),
        fingerprint: "ab".repeat(32),
        host: Some("192.168.1.20".into()),
        port: Some(4711),
        last_sync: desk.now(),
        shared: false,
    })?;
    Ok(desk)
}

/// A paired request of `signer` to `desk` for `path`, with `successor`
/// in its header when given.
fn request(
    desk: &Store,
    signer: &Store,
    path: &str,
    successor: Option<&SuccessorStatement>,
) -> Result<Request> {
    let proof = signer
        .signing_key()?
        .sign(&paired_proof_bytes(&desk.device_id()?, "n1"));
    let mut headers = vec![
        (DEVICE_HEADER.into(), signer.device_id()?),
        (NONCE_HEADER.into(), "n1".into()),
        (PROOF_HEADER.into(), proof),
        (FORMAT_HEADER.into(), OWN_FORMATS.encode()),
    ];
    if let Some(statement) = successor {
        headers.push((SUCCESSOR_HEADER.into(), statement.header()));
    }
    Ok(Request::handed_over("GET", path, headers, Vec::new(), true).0)
}

#[test]
fn a_paired_host_takes_the_successors_join_in_the_old_ones_place() -> TestResult {
    let old = store(2)?;
    let next = store(3)?;
    let desk = paired_desk(&old)?;
    desk.set_hand_address(&old.device_id()?, "phone.tail")?;
    let statement = SuccessorStatement::make(
        &old.signing_key()?,
        next.own_key_record()?,
        &"cd".repeat(32),
    );
    // Without its statement the successor is nobody here.
    let status = |r: &Request| -> Result<u16> { Ok(desk.serve_paired(r, "Desk")?.0.status) };
    assert_eq!(status(&request(&desk, &next, "/vector", None)?)?, 403);
    assert_eq!(
        status(&request(&desk, &next, "/vector", Some(&statement))?)?,
        200
    );
    let paired = desk
        .paired_device(&next.device_id()?)?
        .ok_or("not paired")?;
    assert_eq!(paired.name, "Phone");
    assert_eq!(paired.fingerprint, "cd".repeat(32));
    assert_eq!(paired.host.as_deref(), Some("192.168.1.20"));
    assert_eq!(
        desk.hand_address(&next.device_id()?)?.map(|h| h.text()),
        Some("phone.tail".to_string())
    );
    assert_eq!(
        desk.pinned_key(&next.device_id()?)?.map(|k| k.trust),
        Some(KeyTrust::Verified)
    );
    assert_eq!(desk.paired_device(&old.device_id()?)?, None);
    // The old Device's key stays; the old Device itself is declined.
    assert!(desk.pinned_key(&old.device_id()?)?.is_some());
    assert_eq!(status(&request(&desk, &old, "/vector", None)?)?, 403);
    Ok(())
}

#[test]
fn a_statement_of_a_device_not_paired_or_not_verified_or_signed_by_another_is_refused() -> TestResult
{
    let old = store(2)?;
    let next = store(3)?;
    let stranger = store(4)?;
    let desk = paired_desk(&old)?;
    let status = |r: &Request| -> Result<u16> { Ok(desk.serve_paired(r, "Desk")?.0.status) };
    // Of a Device not paired here.
    let unknown = SuccessorStatement::make(
        &stranger.signing_key()?,
        next.own_key_record()?,
        &"cd".repeat(32),
    );
    assert_eq!(
        status(&request(&desk, &next, "/vector", Some(&unknown))?)?,
        403
    );
    // Naming the paired Device, signed by another key.
    let forged = SuccessorStatement {
        old: old.device_id()?,
        ..unknown
    };
    assert_eq!(
        status(&request(&desk, &next, "/vector", Some(&forged))?)?,
        403
    );
    // For another Device than the one asking.
    let other = SuccessorStatement::make(
        &old.signing_key()?,
        stranger.own_key_record()?,
        &"cd".repeat(32),
    );
    assert_eq!(
        status(&request(&desk, &next, "/vector", Some(&other))?)?,
        403
    );
    assert_eq!(desk.paired_device(&next.device_id()?)?, None);
    assert_eq!(desk.paired_device(&stranger.device_id()?)?, None);
    assert!(desk.paired_device(&old.device_id()?)?.is_some());
    // Of a paired Device whose key is pinned on trust only.
    let tofu = store(5)?;
    let mut report = ImportReport::default();
    desk.learn_keys(&[tofu.own_key_record()?], None, &mut report)?;
    desk.remember_device(&PairedDevice {
        id: tofu.device_id()?,
        name: "Tofu".into(),
        fingerprint: String::new(),
        host: None,
        port: None,
        last_sync: desk.now(),
        shared: false,
    })?;
    let trusted = SuccessorStatement::make(
        &tofu.signing_key()?,
        next.own_key_record()?,
        &"cd".repeat(32),
    );
    assert_eq!(desk.take_successor(Some(&trusted))?, None);
    Ok(())
}

#[test]
fn a_successor_keeps_another_persons_device_one() -> TestResult {
    let old = store(2)?;
    let next = store(3)?;
    let desk = paired_desk(&old)?;
    desk.remember_device(&PairedDevice {
        id: old.device_id()?,
        name: "Ben".into(),
        fingerprint: String::new(),
        host: None,
        port: None,
        last_sync: desk.now(),
        shared: true,
    })?;
    desk.set_auto_sync(&old.device_id()?, false)?;
    let statement = SuccessorStatement::make(
        &old.signing_key()?,
        next.own_key_record()?,
        &"cd".repeat(32),
    );
    assert_eq!(
        desk.take_successor(Some(&statement))?,
        Some(next.device_id()?)
    );
    let paired = desk
        .paired_device(&next.device_id()?)?
        .ok_or("not paired")?;
    assert!(paired.shared);
    assert!(!desk.auto_sync_on(&next.device_id()?)?);
    Ok(())
}

#[test]
fn the_paired_host_answers_its_statement_past_the_nonce() -> TestResult {
    let old = store(2)?;
    let next = store(3)?;
    let statement = SuccessorStatement::make(
        &old.signing_key()?,
        next.own_key_record()?,
        &"cd".repeat(32),
    );
    let ask = || Request::handed_over("GET", SUCCESSOR_PATH, Vec::new(), Vec::new(), true).0;
    assert_eq!(next.serve_paired(&ask(), "New")?.0.status, 404);
    next.keep_successor_statement(&statement)?;
    let (answer, _) = next.serve_paired(&ask(), "New")?;
    assert_eq!(answer.status, 200);
    let read: Value = serde_json::from_slice(&answer.body)?;
    assert_eq!(SuccessorStatement::from_json(&read), Some(statement));
    Ok(())
}
