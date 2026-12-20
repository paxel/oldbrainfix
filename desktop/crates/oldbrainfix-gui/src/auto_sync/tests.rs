use super::*;
use oldbrainfix_core::join::lan_sync;
use oldbrainfix_core::lan::decode_pair_code;
use oldbrainfix_core::{Notes, SigningKey};
use std::sync::mpsc::channel;

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;

fn new_store(seed: u8) -> std::result::Result<Store, Box<dyn std::error::Error>> {
    Ok(Store::in_memory(Box::new(chrono::Utc::now), move || {
        Ok(SigningKey::from_seed([seed; 32]))
    })?)
}

fn texts(store: &Store) -> std::result::Result<Vec<String>, Box<dyn std::error::Error>> {
    let mut texts: Vec<String> = Notes::new(store)
        .all()?
        .into_iter()
        .map(|n| n.text)
        .collect();
    texts.sort();
    Ok(texts)
}

/// `joiner` pairs with `host` by the code `host` shows, as in the Sync
/// dialogs.
fn pair(host: &Store, joiner: &Store) -> TestResult {
    let pin_host = Host::start(
        &host.tls_identity()?,
        "246810",
        Some(IpAddr::V4(Ipv4Addr::LOCALHOST)),
    )?;
    let info = decode_pair_code(&pin_host.pair_code(true)).ok_or("a code")?;
    let stop = AtomicBool::new(false);
    std::thread::scope(|s| {
        let stop = &stop;
        let served = s.spawn(move || -> oldbrainfix_core::Result<()> {
            while !stop.load(Ordering::Relaxed) {
                let Some(request) = pin_host.wait_request(Duration::from_millis(20)) else {
                    continue;
                };
                let (response, session) = host.serve(&request, "Desk A")?;
                request.reply(response);
                if let Some(session) = session {
                    host.remember_joiner(&session)?;
                }
            }
            Ok(())
        });
        let joined = lan_sync(joiner, &info, "Desk B");
        stop.store(true, Ordering::Relaxed);
        let served = served.join().map_err(|_| "host thread")?;
        joined?;
        served?;
        Ok(())
    })
}

#[test]
fn two_paired_desktops_keep_each_other_up_to_date_on_their_own() -> TestResult {
    let a = new_store(1)?;
    let b = new_store(2)?;
    pair(&a, &b)?;
    Notes::new(&a).capture("Written on desk A", None, None)?;
    Notes::new(&b).capture("Written on desk B", None, None)?;
    let loopback = IpAddr::V4(Ipv4Addr::LOCALHOST);
    let mut hosts = [
        PairedHosting::new(loopback, false),
        PairedHosting::new(loopback, false),
    ];
    for (hosting, store) in hosts.iter_mut().zip([&a, &b]) {
        hosting.check(store);
    }
    let [host_a, host_b] = hosts;
    // Each finds the other on the network, as mDNS would.
    let port = |h: &PairedHosting| h.port().ok_or("hosting");
    let at = |h: &PairedHosting| -> std::result::Result<_, &str> {
        Ok(vec![("127.0.0.1".to_string(), port(h)?)])
    };
    let (a_at, b_at) = (at(&host_a)?, at(&host_b)?);
    let (a_id, b_id) = (a.device_id()?, b.device_id()?);

    let stop = AtomicBool::new(false);
    let syncing = Syncing::default();
    let both = vec![
        "Written on desk A".to_string(),
        "Written on desk B".to_string(),
    ];
    let every = Duration::from_millis(200);
    let arrived = std::thread::scope(|s| {
        for (store, hosting, name, other, other_at) in [
            (&a, host_a, "Desk A", &b_id, b_at),
            (&b, host_b, "Desk B", &a_id, a_at),
        ] {
            let (stop, syncing) = (&stop, &syncing);
            s.spawn(move || {
                let joining = PairedJoining::new(every, false).finding(other, other_at);
                run_with(store, name, stop, syncing, hosting, joining, |_| {});
            });
        }
        let deadline = Instant::now() + Duration::from_secs(30);
        let mut arrived = false;
        while Instant::now() < deadline {
            if texts(&a).ok() == Some(both.clone()) && texts(&b).ok() == Some(both.clone()) {
                arrived = true;
                break;
            }
            std::thread::sleep(Duration::from_millis(50));
        }
        // A Note written later arrives too, with nobody typing a code.
        Notes::new(&b).capture("Later on desk B", None, None).ok();
        while arrived && Instant::now() < deadline {
            if texts(&a).ok().is_some_and(|t| t.len() == 3) {
                break;
            }
            std::thread::sleep(Duration::from_millis(50));
        }
        stop.store(true, Ordering::Relaxed);
        arrived
    });
    assert!(arrived, "both Notes on both desks");
    assert_eq!(texts(&a)?, texts(&b)?);
    assert_eq!(texts(&a)?.len(), 3);
    Ok(())
}

#[test]
fn the_lower_id_joins_and_the_higher_only_when_the_other_does_not_come() {
    let every = Duration::from_secs(60);
    assert_eq!(join_wait("a", "b", every), every);
    assert_eq!(join_wait("b", "a", every), Duration::from_secs(90));
    let joining = PairedJoining::new(every, false);
    let now = Instant::now();
    // Never met in this run: the lower id at once, the higher waits.
    assert!(joining.due("a", "b", now));
    assert!(!joining.due("b", "a", now));
    assert!(joining.due("b", "a", now + Duration::from_secs(90)));
    // Synced either way round just now: neither until its wait is over.
    joining.met().note("b");
    joining.met().note("a");
    assert!(!joining.due("a", "b", Instant::now()));
    assert!(!joining.due("b", "a", Instant::now() + every));
    assert!(joining.due("a", "b", Instant::now() + every));
}

#[test]
fn only_own_hosting_devices_switched_on_are_joined_and_none_while_paused() -> TestResult {
    let store = new_store(1)?;
    let device = |id: &str, fingerprint: &str, shared: bool| PairedDevice {
        id: id.to_string(),
        name: id.to_string(),
        fingerprint: fingerprint.to_string(),
        host: None,
        port: None,
        last_sync: store.now(),
        shared,
    };
    let print = "ab".repeat(32);
    // An id above this Device's own hex id: due at once.
    store.remember_device(&device("zz-desk", &print, false))?;
    store.remember_device(&device("off", &print, false))?;
    store.set_auto_sync("off", false)?;
    store.remember_device(&device("friend", &print, true))?;
    store.remember_device(&device("joiner", "", false))?;
    let ids: Vec<String> = PairedJoining::candidates(&store)?
        .into_iter()
        .map(|d| d.id)
        .collect();
    assert_eq!(ids, ["zz-desk"]);

    let wakes = Arc::new(AtomicUsize::new(0));
    let syncing = {
        let wakes = wakes.clone();
        Syncing::new(move || {
            wakes.fetch_add(1, Ordering::SeqCst);
        })
    };
    let stop = AtomicBool::new(false);
    let mut joining = PairedJoining::new(Duration::from_secs(60), false);
    // Nowhere to look for it: not tried, so it is the moment mDNS finds it.
    joining.step(&store, "Desk", &syncing, &stop);
    assert_eq!(joining.met().last("zz-desk"), None);
    // An address by hand is no reason to try it on its own (obf-1365).
    store.set_hand_address("zz-desk", "127.0.0.1:1")?;
    joining.step(&store, "Desk", &syncing, &stop);
    assert_eq!(joining.met().last("zz-desk"), None, "not found: not tried");
    // Found, and nobody answers there: tried all the same, once, and the
    // activity icon does not turn for it.
    let mut joining = PairedJoining::new(Duration::from_secs(60), false)
        .finding("zz-desk", vec![("127.0.0.1".to_string(), 1)]);
    syncing.pause("zz-desk");
    assert!(joining.step(&store, "Desk", &syncing, &stop).is_empty());
    assert_eq!(
        joining.met().last("zz-desk"),
        None,
        "not tried while paused"
    );
    syncing.resume("zz-desk");
    let woken = wakes.load(Ordering::SeqCst);
    assert!(joining.step(&store, "Desk", &syncing, &stop).is_empty());
    let tried = joining.met().last("zz-desk").ok_or("tried")?;
    assert_eq!(wakes.load(Ordering::SeqCst), woken, "no activity icon");
    joining.step(&store, "Desk", &syncing, &stop);
    assert_eq!(
        joining.met().last("zz-desk"),
        Some(tried),
        "not again at once"
    );
    Ok(())
}

#[test]
fn the_icon_shows_while_a_sync_runs_and_goes_past_its_limit() {
    let syncing = Syncing::default();
    assert!(!syncing.shows_icon(Duration::from_secs(3600)));
    let (started, start) = channel();
    let (done, finish) = channel::<()>();
    std::thread::scope(|s| {
        s.spawn(|| {
            syncing.during(FOLDER, move || {
                started.send(()).ok();
                finish.recv().ok();
            })
        });
        start.recv().ok();
        assert!(syncing.running());
        assert!(syncing.shows_icon(Duration::from_secs(3600)));
        // Past its limit the sync still runs, the icon is gone.
        std::thread::sleep(Duration::from_millis(5));
        assert!(!syncing.shows_icon(Duration::from_millis(1)));
        assert!(syncing.running());
        done.send(()).ok();
    });
    assert!(!syncing.running());
    assert!(!syncing.shows_icon(Duration::from_secs(3600)));
}

#[test]
fn sync_now_joins_a_paired_device_at_once_with_its_switch_off_and_while_paused() -> TestResult {
    let a = new_store(1)?;
    let b = new_store(2)?;
    pair(&a, &b)?;
    Notes::new(&a).capture("Written on desk A", None, None)?;
    let id = a.device_id()?;
    b.set_auto_sync(&id, false)?;
    let mut hosting = PairedHosting::new(IpAddr::V4(Ipv4Addr::LOCALHOST), false);
    hosting.check(&a);
    let port = hosting.port().ok_or("hosting")?;
    b.set_hand_address(&id, &format!("127.0.0.1:{port}"))?;
    let syncing = Syncing::default();
    syncing.pause(&id);
    let stop = AtomicBool::new(false);
    let mut joining = PairedJoining::new(Duration::from_secs(60), false);
    let (alone, asked) = std::thread::scope(|s| {
        let (a, stop) = (&a, &stop);
        s.spawn(move || {
            let served = Syncing::default();
            while !stop.load(Ordering::Relaxed) {
                hosting.step(a, "Desk A", Duration::from_millis(20), &served);
            }
        });
        // Its switch off: not joined on its own.
        let alone = joining.step(&b, "Desk B", &syncing, stop).len();
        syncing.ask(&id);
        let waiting = syncing.asked(&id);
        let asked = joining.step(&b, "Desk B", &syncing, stop).len();
        stop.store(true, Ordering::Relaxed);
        (alone, waiting.then_some(asked))
    });
    assert_eq!(alone, 0);
    assert_eq!(asked, Some(1), "asked, then joined");
    assert!(!syncing.asked(&id), "its join ended");
    assert_eq!(texts(&b)?, ["Written on desk A"]);
    Ok(())
}
