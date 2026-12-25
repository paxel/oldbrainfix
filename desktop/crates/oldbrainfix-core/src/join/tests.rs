use super::*;
use crate::Notes;
use crate::lan::{Host, decode_pair_code};
use crate::signing::SigningKey;
use crate::store::tests::ticking;
use std::net::Ipv4Addr;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};
use std::thread::JoinHandle;

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;

#[test]
fn an_answer_may_weigh_as_much_as_its_limit_and_no_more() -> TestResult {
    // Just past a sync body's limit: too much for one, not for a blob.
    let length = MAX_ENTRIES_BYTES + 1;
    let answer = || {
        let head = format!("HTTP/1.1 200 OK\r\nContent-Length: {length}\r\n\r\n");
        BufReader::new(
            std::io::Cursor::new(head.into_bytes()).chain(std::io::repeat(7).take(length as u64)),
        )
    };
    assert!(read_answer(&mut answer(), MAX_ENTRIES_BYTES).is_err());
    let (status, got) = read_answer(&mut answer(), MAX_BLOB_BYTES)?;
    assert_eq!((status, got.body.len()), (200, length));
    Ok(())
}

fn open(path: &Path, seed: u8) -> Result<Store> {
    Store::open(path, ticking(), move || {
        Ok(SigningKey::from_seed([seed; 32]))
    })
}

/// A phone's host as the Dart core runs it: the store answers every
/// request and remembers every joiner.
fn serve_until(
    path: PathBuf,
    host: Host,
    stop: Arc<AtomicBool>,
) -> JoinHandle<Result<Vec<Session>>> {
    std::thread::spawn(move || {
        let store = open(&path, 1)?;
        let mut sessions = Vec::new();
        while !stop.load(Ordering::Relaxed) {
            let Some(request) = host.wait_request(Duration::from_millis(20)) else {
                continue;
            };
            let (response, session) = store.serve(&request, "Phone")?;
            request.reply(response);
            if let Some(session) = session {
                store.remember_joiner(&session)?;
                sessions.push(session);
            }
        }
        Ok(sessions)
    })
}

fn failure(result: Result<JoinResult>) -> Option<SyncFailure> {
    match result {
        Err(Error::Sync(failure)) => Some(failure),
        _ => None,
    }
}

#[test]
fn the_desktop_joins_a_phone_by_the_code_it_types() -> TestResult {
    let dir = tempfile::tempdir()?;
    let phone_path = dir.path().join("phone.db");
    let identity = {
        let phone = open(&phone_path, 1)?;
        Notes::new(&phone).capture_with("From the phone", None, None, &[b"phone".to_vec()], &[])?;
        phone.tls_identity()?
    };
    let host = Host::start(&identity, "246810", Some(IpAddr::V4(Ipv4Addr::LOCALHOST)))?;
    let code = host.pair_code(true);
    let stop = Arc::new(AtomicBool::new(false));
    let served = serve_until(phone_path.clone(), host, stop.clone());

    let desk = Store::in_memory(ticking(), || Ok(SigningKey::from_seed([2; 32])))?;
    Notes::new(&desk).capture_with("From the desk", None, None, &[], &[b"desk".to_vec()])?;
    let info = decode_pair_code(&code).ok_or("a code")?;
    let joined = lan_sync(&desk, &info, "Desk");
    stop.store(true, Ordering::Relaxed);
    let sessions = served.join().map_err(|_| "host thread")??;
    let joined = joined?;
    assert_eq!(joined.session.name, "Phone");
    assert_eq!((joined.blobs_received, joined.blobs_sent), (1, 1));
    assert!(joined.entries_sent > 0);

    let phone = open(&phone_path, 1)?;
    for store in [&desk, &phone] {
        let mut texts: Vec<String> = Notes::new(store)
            .all()?
            .into_iter()
            .map(|n| n.text)
            .collect();
        texts.sort();
        assert_eq!(texts, ["From the desk", "From the phone"]);
        assert!(store.missing_blobs()?.is_empty());
    }
    // The desk keeps the phone's whole certificate from a typed code,
    // and the phone the desk's, so either joins the other later.
    let on_desk = desk.paired_device(&phone.device_id()?)?.ok_or("paired")?;
    assert_eq!(on_desk.fingerprint, hex::encode(&identity.fingerprint));
    assert_eq!(on_desk.port, Some(info.port));
    let desk_print = hex::encode(desk.tls_identity()?.fingerprint);
    assert_eq!(
        sessions.first().and_then(|s| s.fingerprint.clone()),
        Some(desk_print.clone())
    );
    let on_phone = phone.paired_device(&desk.device_id()?)?.ok_or("paired")?;
    assert_eq!(on_phone.fingerprint, desk_print);
    assert_eq!(desk.held_by(&phone.device_id()?)?, desk.version_vector()?);
    Ok(())
}

#[test]
fn a_held_post_sync_waits_past_the_answer_limit_and_nothing_else_does() -> TestResult {
    let dir = tempfile::tempdir()?;
    let identity = open(&dir.path().join("phone.db"), 1)?.tls_identity()?;
    let host = Host::start(&identity, "246810", Some(IpAddr::V4(Ipv4Addr::LOCALHOST)))?;
    let info = decode_pair_code(&host.pair_code(true)).ok_or("a code")?;
    let stop = Arc::new(AtomicBool::new(false));
    // Every request held three times the joiner's answer limit, as the
    // host's question holds `POST /sync` (obf-1171).
    let held = {
        let stop = stop.clone();
        std::thread::spawn(move || {
            while !stop.load(Ordering::Relaxed) {
                let Some(request) = host.wait_request(Duration::from_millis(20)) else {
                    continue;
                };
                std::thread::sleep(Duration::from_millis(600));
                request.reply(crate::lan::Response::status(200));
            }
        })
    };
    let address = SocketAddr::new(info.host.parse()?, info.port);
    let mut client = Client::new(
        address,
        &info.fingerprint,
        Some(info.pin.clone()),
        CONNECT_TIMEOUT,
    )?;
    client.answer_timeout = Duration::from_millis(200);
    let vector = client.call("GET", "/vector", None).map(|_| ());
    let sync = client
        .call("POST", "/sync", Some(b"{}".to_vec()))
        .map(|_| ());
    stop.store(true, Ordering::Relaxed);
    held.join().map_err(|_| "host thread")?;
    assert!(
        matches!(vector, Err(Error::Sync(SyncFailure::Failed))),
        "{vector:?}"
    );
    assert!(sync.is_ok(), "{sync:?}");
    Ok(())
}

#[test]
fn another_certificate_a_wrong_pin_and_other_networks_are_refused() -> TestResult {
    let dir = tempfile::tempdir()?;
    let phone_path = dir.path().join("phone.db");
    let identity = open(&phone_path, 1)?.tls_identity()?;
    let host = Host::start(&identity, "246810", Some(IpAddr::V4(Ipv4Addr::LOCALHOST)))?;
    let info = decode_pair_code(&host.pair_code(true)).ok_or("a code")?;
    let port = host.port();
    let stop = Arc::new(AtomicBool::new(false));
    let served = serve_until(phone_path.clone(), host, stop.clone());
    let desk = Store::in_memory(ticking(), || Ok(SigningKey::from_seed([2; 32])))?;

    let other = PairInfo {
        fingerprint: vec![0; TYPED_FINGERPRINT_BYTES],
        ..info.clone()
    };
    let wrong_host = failure(lan_sync(&desk, &other, "Desk"));
    let wrong_pin = failure(lan_sync(
        &desk,
        &PairInfo {
            pin: "000000".into(),
            ..info.clone()
        },
        "Desk",
    ));
    stop.store(true, Ordering::Relaxed);
    served.join().map_err(|_| "host thread")??;
    assert_eq!(wrong_host, Some(SyncFailure::WrongHost));
    assert_eq!(wrong_pin, Some(SyncFailure::WrongPin));
    assert!(desk.paired_devices()?.is_empty());

    let public = PairInfo {
        host: "8.8.8.8".into(),
        ..info.clone()
    };
    assert_eq!(
        failure(lan_sync(&desk, &public, "Desk")),
        Some(SyncFailure::NotPrivate)
    );
    // Nobody hosts there any more.
    let gone = PairInfo { port, ..info };
    assert_eq!(
        failure(lan_sync(&desk, &gone, "Desk")),
        Some(SyncFailure::Unreachable)
    );
    Ok(())
}

/// Runs `work` while `store` answers on `host`: as the paired host
/// when `paired`, else as the host of a code.
fn while_hosting<T>(store: &Store, host: Host, paired: bool, work: impl FnOnce() -> T) -> T {
    let stop = AtomicBool::new(false);
    std::thread::scope(|s| {
        let stop = &stop;
        s.spawn(move || {
            while !stop.load(Ordering::Relaxed) {
                let Some(request) = host.wait_request(Duration::from_millis(20)) else {
                    continue;
                };
                let answered = if paired {
                    store.serve_paired(&request, "Host")
                } else {
                    store.serve(&request, "Host")
                };
                let Ok((response, session)) = answered else {
                    request.reply(crate::lan::Response::status(500));
                    continue;
                };
                request.reply(response);
                if let Some(session) = session
                    && !paired
                {
                    store.remember_joiner(&session).ok();
                }
            }
        });
        let done = work();
        stop.store(true, Ordering::Relaxed);
        done
    })
}

#[test]
fn two_paired_desktops_join_each_other_on_their_own_either_way_round() -> TestResult {
    let a = Store::in_memory(ticking(), || Ok(SigningKey::from_seed([1; 32])))?;
    let b = Store::in_memory(ticking(), || Ok(SigningKey::from_seed([2; 32])))?;
    let loopback = IpAddr::V4(Ipv4Addr::LOCALHOST);
    // Paired once: b typed the code a showed.
    let host = Host::start(&a.tls_identity()?, "246810", Some(loopback))?;
    let info = decode_pair_code(&host.pair_code(true)).ok_or("a code")?;
    while_hosting(&a, host, false, || lan_sync(&b, &info, "Desk B"))?;

    // From then on each joins the other's paired host without a PIN,
    // whichever typed the code.
    for (joiner, hoster, text) in [(&b, &a, "Written on A"), (&a, &b, "Written on B")] {
        Notes::new(hoster).capture(text, None, None)?;
        let paired = hoster.start_paired_host(loopback)?;
        let port = paired.port();
        let device = joiner
            .paired_device(&hoster.device_id()?)?
            .ok_or("paired")?;
        let joined = while_hosting(hoster, paired, true, || {
            paired_sync(joiner, &device, "127.0.0.1", port, "Joiner")
        })?;
        assert_eq!(joined.session.peer, hoster.device_id()?);
        assert!(Notes::new(joiner).all()?.iter().any(|n| n.text == text));
        // Found there: kept as where it was.
        let kept = joiner
            .paired_device(&hoster.device_id()?)?
            .ok_or("paired")?;
        assert_eq!(
            (kept.host.as_deref(), kept.port),
            (Some("127.0.0.1"), Some(port))
        );
    }

    // A host whose certificate is not the one pinned gets nothing; a
    // host that does not know the joiner declines it.
    let stranger = Store::in_memory(ticking(), || Ok(SigningKey::from_seed([3; 32])))?;
    let paired = stranger.start_paired_host(loopback)?;
    let port = paired.port();
    let device = b.paired_device(&a.device_id()?)?.ok_or("paired")?;
    let wrong = while_hosting(&stranger, paired, true, || {
        paired_sync(&b, &device, "127.0.0.1", port, "Desk B")
    });
    assert_eq!(failure(wrong), Some(SyncFailure::WrongHost));
    let paired = stranger.start_paired_host(loopback)?;
    let port = paired.port();
    let posing = PairedDevice {
        fingerprint: hex::encode(stranger.tls_identity()?.fingerprint),
        ..device.clone()
    };
    let declined = while_hosting(&stranger, paired, true, || {
        paired_sync(&b, &posing, "127.0.0.1", port, "Desk B")
    });
    assert_eq!(failure(declined), Some(SyncFailure::Declined));
    // Outside the local network only at an address by hand.
    assert_eq!(
        failure(paired_sync(&b, &device, "8.8.8.8", port, "Desk B")),
        Some(SyncFailure::NotPrivate)
    );
    Ok(())
}

#[test]
fn a_paired_sync_says_when_entries_move_and_not_when_nothing_is_to_exchange() -> TestResult {
    let a = Store::in_memory(ticking(), || Ok(SigningKey::from_seed([1; 32])))?;
    let b = Store::in_memory(ticking(), || Ok(SigningKey::from_seed([2; 32])))?;
    let loopback = IpAddr::V4(Ipv4Addr::LOCALHOST);
    let host = Host::start(&a.tls_identity()?, "246810", Some(loopback))?;
    let info = decode_pair_code(&host.pair_code(true)).ok_or("a code")?;
    while_hosting(&a, host, false, || lan_sync(&b, &info, "Desk B"))?;
    let device = b.paired_device(&a.device_id()?)?.ok_or("paired")?;
    let moved = std::cell::Cell::new(0);
    let join = || -> TestResult {
        let paired = a.start_paired_host(loopback)?;
        let at = [("127.0.0.1".to_string(), paired.port())];
        while_hosting(&a, paired, true, || {
            sync_found_device(&b, &device, &at, "Desk B", &|| moved.set(moved.get() + 1))
        })?;
        Ok(())
    };
    Notes::new(&a).capture("Written on A", None, None)?;
    join()?;
    assert_eq!(moved.get(), 1, "A had news");
    join()?;
    assert_eq!(moved.get(), 1, "nothing to exchange");
    Notes::new(&b).capture("Written on B", None, None)?;
    join()?;
    assert_eq!(moved.get(), 2, "B had news");
    Ok(())
}
