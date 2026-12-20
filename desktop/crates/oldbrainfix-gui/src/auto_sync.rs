//! Automatic sync on the desktop (ADR 0003): for as long as the app
//! runs, the window open or closed into the tray, and only while some
//! paired Device syncs with this one on its own, the paired host serves
//! on every address of this computer, its port kept from run to run,
//! and its mDNS record says where it is. Paired phones sync with it
//! without the PIN, proven by their keys ([`Store::serve_paired`]); the
//! PIN stays for the first Pairing in the Sync dialogs. With the Legacy
//! directories, Legacy copies go over too (ADR 0066,
//! [`Store::serve_paired_with`]).
//!
//! The other way round, the desktop joins the user's own paired Devices
//! on its own as a phone joins it (obf-1297, [`PairedJoining`]): where
//! mDNS finds them, at their address by hand or where they were last,
//! once in [`JOIN_EVERY`], so two desktops keep each other up to date.
//! The same thread tells the Sync dialog which paired Devices mDNS finds
//! now, and joins one at once when its Sync now asks ([`Syncing::ask`],
//! obf-1298), so a sync by hand never runs beside the automatic one.

use std::collections::{HashMap, HashSet};
use std::net::{IpAddr, Ipv4Addr};
use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};
use std::sync::mpsc::channel;
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use oldbrainfix_core::discovery::{Advertiser, Browser};
use oldbrainfix_core::join::{SyncFailure, sync_found_device, sync_paired_device};
use oldbrainfix_core::lan::{Host, Session};
use oldbrainfix_core::legacy_transfer::LegacyDirs;
use oldbrainfix_core::pairing::PairedDevice;
use oldbrainfix_core::{Error, Store};

/// How often it looks whether a paired Device syncs on its own.
pub const CHECK_EVERY: Duration = Duration::from_secs(5);

/// How often the desktop joins a paired Device on its own (obf-1297),
/// as the phone's `AutoSyncSchedule.every`, counted from the last sync
/// with it either way round ([`join_wait`]).
pub const JOIN_EVERY: Duration = Duration::from_secs(60);

/// Whether a sync of this Device runs now, on any of its threads (#225):
/// what the activity icon in the menu bar shows (obf-1326). Each start
/// and end wakes the window, so the icon comes and goes at once.
#[derive(Clone, Default)]
pub struct Syncing {
    running: Arc<AtomicUsize>,
    /// Since when syncs run without a pause, while any does.
    since: Arc<Mutex<Option<Instant>>>,
    /// The counterparts Pause and Abort on the page Running hold
    /// (obf-1325): what runs with them ends, and no sync with them starts
    /// on its own until Resume (only after Pause), a sync by hand or the
    /// next start.
    off: Arc<Mutex<Off>>,
    /// What the paired Devices' rows show and ask of [`PairedJoining`]
    /// (obf-1298).
    nearby: Arc<Mutex<Nearby>>,
    /// Who the syncs running now are with (obf-1324), in the order they
    /// started: the counterpart's id, how many syncs with it run, since
    /// when.
    with: Arc<Mutex<Vec<(String, usize, Instant)>>>,
    wake: Option<Arc<dyn Fn() + Send + Sync>>,
}

/// The shared folder's place among the counterparts of
/// [`Syncing::with`], as the phone's `AutoSync.folderId`.
pub const FOLDER: &str = "\u{0}folder";

/// A sync with a paired Device that has not said who it is: its row
/// names no Device.
pub const SOMEONE: &str = "";

/// The counterparts Pause holds and those Abort stopped (obf-1325).
#[derive(Default)]
struct Off {
    held: Vec<String>,
    stopped: Vec<String>,
}

/// The paired Devices as the joining thread sees them for the Sync
/// dialog (obf-1298): which mDNS finds on the network now, and which
/// Sync now asked to join, in turn, each until its join ended.
#[derive(Default)]
struct Nearby {
    found: HashSet<String>,
    asked: Vec<String>,
}

impl Syncing {
    /// Tells `wake` whenever a sync starts or ends.
    pub fn new(wake: impl Fn() + Send + Sync + 'static) -> Syncing {
        Syncing {
            running: Arc::default(),
            since: Arc::default(),
            off: Arc::default(),
            nearby: Arc::default(),
            with: Arc::default(),
            wake: Some(Arc::new(wake)),
        }
    }

    /// Whether a sync runs now.
    pub fn running(&self) -> bool {
        self.running.load(Ordering::SeqCst) > 0
    }

    /// Whether the activity icon shows for the sync: while a sync runs,
    /// but not past `limit`. A sync that hangs, such as on a shared folder
    /// whose disk stopped answering, cannot be stopped from here; the icon
    /// goes so that it does not turn, and ask for frames, for good (#292).
    pub fn shows_icon(&self, limit: Duration) -> bool {
        self.running()
            && self
                .since
                .lock()
                .ok()
                .and_then(|since| *since)
                .is_some_and(|since| since.elapsed() < limit)
    }

    /// Since when syncs run without a pause, while any does.
    pub fn since(&self) -> Option<Instant> {
        self.since.lock().ok().and_then(|since| *since)
    }

    /// Pause on the page Running (obf-1325): a round or answer with `id`
    /// under way cannot be cut in the middle and ends; after it, none
    /// starts on its own, and the paired Device `id` asking to sync is
    /// told to come back later, until [`Syncing::resume`], a sync by hand
    /// or the next start. `id` is a paired Device's or [`FOLDER`].
    pub fn pause(&self, id: &str) {
        if let Ok(mut off) = self.off.lock()
            && !off.held.iter().any(|held| held == id)
            && !off.stopped.iter().any(|stopped| stopped == id)
        {
            off.held.push(id.to_string());
        }
        self.wake();
    }

    /// Abort on the page Running (obf-1325): as [`Syncing::pause`], but
    /// no Resume; only a sync by hand or the next start syncs with `id`
    /// again.
    pub fn abort(&self, id: &str) {
        if let Ok(mut off) = self.off.lock() {
            off.held.retain(|held| held != id);
            if !off.stopped.iter().any(|stopped| stopped == id) {
                off.stopped.push(id.to_string());
            }
        }
        self.wake();
    }

    /// Ends the pause [`Syncing::pause`] began for `id`.
    pub fn resume(&self, id: &str) {
        if let Ok(mut off) = self.off.lock() {
            off.held.retain(|held| held != id);
        }
        self.wake();
    }

    /// A sync by hand with `id` ends its pause and its stop.
    pub fn let_go(&self, id: &str) {
        if let Ok(mut off) = self.off.lock() {
            off.held.retain(|held| held != id);
            off.stopped.retain(|stopped| stopped != id);
        }
        self.wake();
    }

    /// A sync by hand ends every pause and stop on the page Running.
    pub fn go_on(&self) {
        if let Ok(mut off) = self.off.lock() {
            off.held.clear();
            off.stopped.clear();
        }
        self.wake();
    }

    /// The counterparts Pause holds, in the order paused.
    pub fn held(&self) -> Vec<String> {
        self.off
            .lock()
            .map(|off| off.held.clone())
            .unwrap_or_default()
    }

    /// The counterparts Abort stopped, in the order stopped.
    pub fn stopped(&self) -> Vec<String> {
        self.off
            .lock()
            .map(|off| off.stopped.clone())
            .unwrap_or_default()
    }

    /// Whether no sync with `id` may start on its own now.
    pub fn off(&self, id: &str) -> bool {
        self.off
            .lock()
            .is_ok_and(|off| off.held.iter().chain(&off.stopped).any(|o| o == id))
    }

    /// Whether any pause or stop of the page Running holds a sync.
    pub fn any_off(&self) -> bool {
        self.off
            .lock()
            .is_ok_and(|off| !off.held.is_empty() || !off.stopped.is_empty())
    }

    /// Whether mDNS finds the paired Device `id` on the network now
    /// (obf-1298), as the joining thread last looked.
    pub fn found(&self, id: &str) -> bool {
        self.nearby
            .lock()
            .is_ok_and(|nearby| nearby.found.contains(id))
    }

    /// The paired Devices mDNS finds now, as the joining thread looked;
    /// the window wakes when they changed.
    pub fn set_found(&self, found: HashSet<String>) {
        let changed = self.nearby.lock().is_ok_and(|mut nearby| {
            let changed = nearby.found != found;
            nearby.found = found;
            changed
        });
        if changed {
            self.wake();
        }
    }

    /// Sync now on the paired Device `id`'s row (obf-1298): the joining
    /// thread joins it at its next look, before any automatic join.
    pub fn ask(&self, id: &str) {
        if let Ok(mut nearby) = self.nearby.lock()
            && !nearby.asked.iter().any(|asked| asked == id)
        {
            nearby.asked.push(id.to_string());
        }
        self.wake();
    }

    /// Whether Sync now asked for the Device `id` and its join has not
    /// ended yet.
    pub fn asked(&self, id: &str) -> bool {
        self.nearby
            .lock()
            .is_ok_and(|nearby| nearby.asked.iter().any(|asked| asked == id))
    }

    /// The Devices Sync now asked for, in turn.
    fn asked_now(&self) -> Vec<String> {
        self.nearby
            .lock()
            .map(|nearby| nearby.asked.clone())
            .unwrap_or_default()
    }

    /// The join Sync now asked for the Device `id` ended.
    fn answered(&self, id: &str) {
        if let Ok(mut nearby) = self.nearby.lock() {
            nearby.asked.retain(|asked| asked != id);
        }
        self.wake();
    }

    /// Runs `work` as a sync with `with`, a paired Device's id or
    /// [`FOLDER`]: [`Syncing::running`] and [`Syncing::with`] meanwhile.
    pub fn during<T>(&self, with: &str, work: impl FnOnce() -> T) -> T {
        let _running = Running::start(self, with);
        work()
    }

    /// Who the syncs running now are with (obf-1324), each with since
    /// when, in the order they started.
    pub fn with(&self) -> Vec<(String, Instant)> {
        self.with
            .lock()
            .map(|with| {
                with.iter()
                    .map(|(id, _, since)| (id.clone(), *since))
                    .collect()
            })
            .unwrap_or_default()
    }

    fn wake(&self) {
        if let Some(wake) = &self.wake {
            wake();
        }
    }
}

/// One sync running, with the counterpart of this id, until dropped,
/// also when it panics.
struct Running<'a>(&'a Syncing, String);

impl<'a> Running<'a> {
    fn start(syncing: &'a Syncing, with: &str) -> Running<'a> {
        if let Ok(mut running) = syncing.with.lock() {
            match running.iter_mut().find(|(id, _, _)| id == with) {
                Some((_, count, _)) => *count = count.saturating_add(1),
                None => running.push((with.to_string(), 1, Instant::now())),
            }
        }
        if syncing.running.fetch_add(1, Ordering::SeqCst) == 0
            && let Ok(mut since) = syncing.since.lock()
        {
            *since = Some(Instant::now());
        }
        syncing.wake();
        Running(syncing, with.to_string())
    }
}

impl Drop for Running<'_> {
    fn drop(&mut self) {
        if let Ok(mut running) = self.0.with.lock() {
            if let Some((_, count, _)) = running.iter_mut().find(|(id, _, _)| *id == self.1) {
                *count = count.saturating_sub(1);
            }
            running.retain(|(_, count, _)| *count > 0);
        }
        if self.0.running.fetch_sub(1, Ordering::SeqCst) == 1
            && let Ok(mut since) = self.0.since.lock()
        {
            *since = None;
        }
        self.0.wake();
    }
}

/// The paired host and its record, while wanted.
pub struct PairedHosting {
    host: Option<Host>,
    advertiser: Option<Advertiser>,
    /// The record under the id of the Device this one succeeds, after a
    /// restore (obf-1169): a paired phone looks for that id, finds this
    /// host there and takes it in the old one's place by its statement.
    predecessor: Option<Advertiser>,
    /// Where the host binds; tests use the loopback.
    bind: IpAddr,
    /// Whether the record goes out; not in tests.
    advertise: bool,
    /// Where Legacy copies lie; without them none go over.
    legacy: Option<LegacyDirs>,
    checked: Option<Instant>,
    /// What went wrong last, for the log.
    pub error: Option<String>,
}

impl Default for PairedHosting {
    fn default() -> Self {
        PairedHosting::new(IpAddr::V4(Ipv4Addr::UNSPECIFIED), true)
    }
}

impl PairedHosting {
    pub fn new(bind: IpAddr, advertise: bool) -> PairedHosting {
        PairedHosting {
            host: None,
            advertiser: None,
            predecessor: None,
            bind,
            advertise,
            legacy: None,
            checked: None,
            error: None,
        }
    }

    /// This host handing Legacy copies over both ways, kept in `legacy`.
    pub fn with_legacy(mut self, legacy: Option<LegacyDirs>) -> PairedHosting {
        self.legacy = legacy;
        self
    }

    pub fn hosting(&self) -> bool {
        self.host.is_some()
    }

    pub fn port(&self) -> Option<u16> {
        self.host.as_ref().map(Host::port)
    }

    /// Starts or stops the host as the paired Devices want it.
    pub fn check(&mut self, store: &Store) {
        self.checked = Some(Instant::now());
        let wanted = match store.auto_sync_wanted() {
            Ok(wanted) => wanted,
            Err(e) => {
                self.error = Some(e.to_string());
                return;
            }
        };
        if !wanted {
            self.advertiser = None;
            self.predecessor = None;
            self.host = None;
            return;
        }
        if self.host.is_none() {
            match store.start_paired_host(self.bind) {
                Ok(host) => self.host = Some(host),
                Err(e) => {
                    self.error = Some(e.to_string());
                    return;
                }
            }
        }
        if self.advertise
            && self.advertiser.is_none()
            && let Some(port) = self.port()
        {
            match store
                .device_id()
                .and_then(|id| Advertiser::start(&id, port))
            {
                Ok(advertiser) => self.advertiser = Some(advertiser),
                Err(e) => self.error = Some(e.to_string()),
            }
        }
        if self.advertise
            && self.predecessor.is_none()
            && let Some(port) = self.port()
        {
            match store.successor_statement() {
                Ok(Some(statement)) => match Advertiser::start(&statement.old, port) {
                    Ok(advertiser) => self.predecessor = Some(advertiser),
                    Err(e) => self.error = Some(e.to_string()),
                },
                Ok(None) => {}
                Err(e) => self.error = Some(e.to_string()),
            }
        }
    }

    /// Answers what came in for up to `wait`, as this Device named
    /// `name`, looking again every [`CHECK_EVERY`] whether it is still
    /// wanted, each answer as a sync of `syncing`. Returns the completed
    /// sessions.
    pub fn step(
        &mut self,
        store: &Store,
        name: &str,
        wait: Duration,
        syncing: &Syncing,
    ) -> Vec<Session> {
        if self.checked.is_none_or(|at| at.elapsed() >= CHECK_EVERY) {
            self.check(store);
        }
        let Some(host) = &self.host else {
            std::thread::sleep(wait);
            return Vec::new();
        };
        let mut sessions = Vec::new();
        let mut next = host.wait_request(wait);
        while let Some(request) = next {
            // Who asks, as it says, only for its row (obf-1324); the serve
            // proves it.
            let who = request
                .header(oldbrainfix_core::lan::DEVICE_HEADER)
                .unwrap_or(SOMEONE)
                .to_string();
            // Paused on the page Running (obf-1325): the Device tries
            // again on its own later.
            if syncing.off(&who) {
                request.reply(oldbrainfix_core::lan::Response::status(503));
                next = host.next_request();
                continue;
            }
            let legacy = self.legacy.as_ref();
            let serve = || store.serve_paired_with(&request, name, legacy);
            // On the page Running only while entries or files come and go
            // (obf-1368), not for the challenge or the vector.
            let moves = request.method == "POST" || request.path.starts_with("/blob/");
            let served = if moves {
                syncing.during(&who, serve)
            } else {
                serve()
            };
            match served {
                Ok((response, session)) => {
                    request.reply(response);
                    sessions.extend(session);
                }
                Err(e) => {
                    request.reply(oldbrainfix_core::lan::Response::status(500));
                    self.error = Some(e.to_string());
                }
            }
            next = host.next_request();
        }
        sessions
    }
}

/// When each paired Device last synced with this one in this run,
/// either way round, or was last tried: shared by the paired host and
/// [`PairedJoining`].
#[derive(Clone, Default)]
pub struct Met(Arc<Mutex<HashMap<String, Instant>>>);

impl Met {
    /// The Device `id` synced with this one, or was tried, now.
    pub fn note(&self, id: &str) {
        if let Ok(mut met) = self.0.lock() {
            met.insert(id.to_string(), Instant::now());
        }
    }

    pub fn last(&self, id: &str) -> Option<Instant> {
        self.0.lock().ok().and_then(|met| met.get(id).copied())
    }
}

/// How long after the last sync with the Device `other`, either way
/// round, this Device `own` joins it: the lower id after `every`, the
/// higher only after half as long again, when the other did not come.
/// So two desktops sync once in an interval, not in turn both ways, and
/// a phone that joins every minute is not joined back.
pub fn join_wait(own: &str, other: &str, every: Duration) -> Duration {
    if own < other {
        every
    } else {
        every.saturating_add(every.checked_div(2).unwrap_or_default())
    }
}

/// The joining side of automatic sync on the desktop (obf-1297): joins
/// the user's own paired Devices that host, their switch for automatic
/// sync on, each once in an interval, as a phone joins the desktop; only
/// where mDNS finds them, never on the off chance at an address where
/// they were or that was typed for them (obf-1365).
pub struct PairedJoining {
    every: Duration,
    /// Whether it looks for the paired hosts with mDNS; not in tests.
    browse: bool,
    browser: Option<Browser>,
    /// Where tests say each paired host is found, without mDNS.
    finding: HashMap<String, Vec<(String, u16)>>,
    started: Instant,
    met: Met,
    /// What went wrong last, for the log.
    pub error: Option<String>,
}

impl Default for PairedJoining {
    fn default() -> Self {
        PairedJoining::new(JOIN_EVERY, true)
    }
}

impl PairedJoining {
    pub fn new(every: Duration, browse: bool) -> PairedJoining {
        PairedJoining {
            every,
            browse,
            browser: None,
            finding: HashMap::new(),
            started: Instant::now(),
            met: Met::default(),
            error: None,
        }
    }

    /// Finds the paired host `device` at `addresses`, as mDNS would; for
    /// tests, which do not browse.
    pub fn finding(mut self, device: &str, addresses: Vec<(String, u16)>) -> PairedJoining {
        self.finding.insert(device.to_string(), addresses);
        self
    }

    /// When each paired Device last synced with this one.
    pub fn met(&self) -> Met {
        self.met.clone()
    }

    /// How long its loop sleeps between looks.
    pub fn tick(&self) -> Duration {
        self.every
            .checked_div(4)
            .unwrap_or_default()
            .min(Duration::from_millis(500))
    }

    /// The Devices this one joins on its own: the user's own, not
    /// another person's paired by invite; hosting, with the whole
    /// fingerprint of their certificate pinned; their switch on.
    pub fn candidates(store: &Store) -> oldbrainfix_core::Result<Vec<PairedDevice>> {
        let mut devices = Vec::new();
        for device in store.paired_devices()? {
            if !device.shared && device.fingerprint.len() == 64 && store.auto_sync_on(&device.id)? {
                devices.push(device);
            }
        }
        Ok(devices)
    }

    /// Whether `device` is due for this Device `own` at `now`: never
    /// synced in this run, the lower id at once and the higher after its
    /// wait from the start.
    fn due(&self, own: &str, device: &str, now: Instant) -> bool {
        let wait = join_wait(own, device, self.every);
        match self.met.last(device) {
            Some(at) => now.saturating_duration_since(at) >= wait,
            None => own < device || now.saturating_duration_since(self.started) >= wait,
        }
    }

    /// Joins the Devices Sync now asked for (obf-1298), then every
    /// Device that is due, as this Device named `name`, each join as a
    /// sync of `syncing`; the automatic ones not while paused (obf-1078),
    /// and none after `stop`. Tells `syncing` which paired Devices that
    /// host mDNS finds now. Returns the completed sessions.
    pub fn step(
        &mut self,
        store: &Store,
        name: &str,
        syncing: &Syncing,
        stop: &AtomicBool,
    ) -> Vec<Session> {
        let mut sessions = Vec::new();
        if let Some(browser) = &mut self.browser {
            browser.poll();
        }
        let hosts: Vec<PairedDevice> = match store.paired_devices() {
            Ok(paired) => paired
                .into_iter()
                .filter(|device| device.fingerprint.len() == 64)
                .collect(),
            Err(e) => {
                self.error = Some(e.to_string());
                return sessions;
            }
        };
        // Looked for while any paired Device hosts, its switch on or
        // off: its row says whether it is on the network.
        if hosts.is_empty() {
            self.browser = None;
        } else if self.browse && self.browser.is_none() {
            match Browser::start() {
                Ok(browser) => self.browser = Some(browser),
                Err(e) => self.error = Some(e.to_string()),
            }
        }
        let found = hosts
            .iter()
            .filter(|device| !self.found(&device.id).is_empty())
            .map(|device| device.id.clone())
            .collect::<HashSet<String>>();
        syncing.set_found(found);
        // Sync now: its switch, its turn and a pause do not count.
        for id in syncing.asked_now() {
            if stop.load(Ordering::Relaxed) {
                return sessions;
            }
            if let Some(device) = hosts.iter().find(|device| device.id == id) {
                sessions.extend(self.join(store, device, name, syncing, true));
            }
            syncing.answered(&id);
        }
        let devices = match PairedJoining::candidates(store) {
            Ok(devices) => devices,
            Err(e) => {
                self.error = Some(e.to_string());
                return sessions;
            }
        };
        if devices.is_empty() {
            return sessions;
        }
        let own = match store.device_id() {
            Ok(own) => own,
            Err(e) => {
                self.error = Some(e.to_string());
                return sessions;
            }
        };
        for device in devices {
            // Ending meanwhile: the Device after the one under way waits.
            if stop.load(Ordering::Relaxed) {
                break;
            }
            // Held or stopped on the page Running (obf-1325).
            if syncing.off(&device.id) {
                continue;
            }
            if !self.due(&own, &device.id, Instant::now()) {
                continue;
            }
            // Not found on the network: looked at again on the next
            // tick, as mDNS may find it any moment.
            if self.found(&device.id).is_empty() {
                continue;
            }
            sessions.extend(self.join(store, &device, name, syncing, false));
        }
        sessions
    }

    /// Where mDNS finds the host of `device` now.
    fn found(&mut self, device: &str) -> Vec<(String, u16)> {
        match self.browser.as_mut() {
            Some(browser) => browser.found(device),
            None => self.finding.get(device).cloned().unwrap_or_default(),
        }
    }

    /// Joins `device` now, as this Device named `name`, as a sync of
    /// `syncing`: the completed session, if it went through. Sync now
    /// (`by_hand`) tries every address it has, an automatic join only
    /// where mDNS found it.
    fn join(
        &mut self,
        store: &Store,
        device: &PairedDevice,
        name: &str,
        syncing: &Syncing,
        by_hand: bool,
    ) -> Option<Session> {
        let found = self.found(&device.id);
        // Tried now, whatever comes of it: the next try waits.
        self.met.note(&device.id);
        // On the page Running only while entries move (obf-1368).
        let row: std::cell::RefCell<Option<Running>> = std::cell::RefCell::new(None);
        let moving = || {
            let mut row = row.borrow_mut();
            if row.is_none() {
                *row = Some(Running::start(syncing, &device.id));
            }
        };
        let joined = if by_hand {
            sync_paired_device(store, device, &found, name, &moving)
        } else {
            sync_found_device(store, device, &found, name, &moving)
        };
        row.borrow_mut().take();
        match joined {
            Ok(joined) => {
                self.met.note(&device.id);
                Some(joined.session)
            }
            // Not on the network now: nothing to tell.
            Err(Error::Sync(SyncFailure::Unreachable)) => None,
            Err(e) => {
                self.error = Some(format!("{}: {e}", device.name));
                None
            }
        }
    }
}

/// Runs the paired host until `stop`, as this Device named `name`, each
/// answer as a sync of `syncing`, Legacy copies kept in `legacy`; and
/// joins the paired Devices on their hosts in turn ([`PairedJoining`]).
/// `synced` hears of every completed session. Conflicts that came in are
/// kept to be announced the next time the window looks.
pub fn run(
    store: &Store,
    name: &str,
    stop: &AtomicBool,
    syncing: &Syncing,
    legacy: Option<LegacyDirs>,
    synced: impl FnMut(&Session),
) {
    let hosting = PairedHosting::default().with_legacy(legacy);
    run_with(
        store,
        name,
        stop,
        syncing,
        hosting,
        PairedJoining::default(),
        synced,
    );
}

/// [`run`] with `hosting` and `joining` as given: the joins on a thread
/// of their own, so two desktops joining each other at once each still
/// answer the other.
pub fn run_with(
    store: &Store,
    name: &str,
    stop: &AtomicBool,
    syncing: &Syncing,
    mut hosting: PairedHosting,
    mut joining: PairedJoining,
    mut synced: impl FnMut(&Session),
) {
    let met = joining.met();
    let (joined, sessions_in) = channel::<Session>();
    std::thread::scope(|scope| {
        scope.spawn(move || {
            let mut told: Option<String> = None;
            while !stop.load(Ordering::Relaxed) {
                for session in joining.step(store, name, syncing, stop) {
                    if joined.send(session).is_err() {
                        return;
                    }
                }
                tell(&mut joining.error, &mut told);
                std::thread::sleep(joining.tick());
            }
        });
        // Told once, not every few seconds while it lasts.
        let mut told: Option<String> = None;
        while !stop.load(Ordering::Relaxed) {
            let mut sessions = hosting.step(store, name, Duration::from_millis(500), syncing);
            for session in &sessions {
                met.note(&session.peer);
            }
            sessions.extend(sessions_in.try_iter());
            for session in sessions {
                if !session.conflicts.is_empty()
                    && let Err(e) = store.set_conflicts_arrived(true)
                {
                    eprintln!("oldbrainfix: {e}");
                }
                synced(&session);
            }
            tell(&mut hosting.error, &mut told);
        }
    });
}

/// Writes `error` to the log, unless it is the one `told` last.
fn tell(error: &mut Option<String>, told: &mut Option<String>) {
    if let Some(e) = error.take()
        && told.as_ref() != Some(&e)
    {
        eprintln!("oldbrainfix: {e}");
        *told = Some(e);
    }
}

#[cfg(test)]
mod tests;
