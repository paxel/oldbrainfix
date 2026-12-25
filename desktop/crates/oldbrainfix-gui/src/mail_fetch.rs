//! Mail fetched from the person's Mailbox on the desktop (obf-1323, ADR
//! 0089): while the app runs, in the tray too, the Mailbox is looked at
//! once at the start and every [`EVERY`] after, as the phone fetches with
//! its sync rhythm, and at once by "Fetch now" on the Mailbox page. Each
//! fetch runs on a thread of its own with a connection of its own to the
//! window's database, never two at once, whoever starts it; nothing
//! runs, shows or turns while no Mailbox with a password is set up. The
//! page Running lists a fetch with how far it is and Abort, which stops
//! it before its next Mail, what was taken kept.

use std::sync::Arc;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::time::{Duration, Instant};

use oldbrainfix_core::{
    Mail, MailFetch, MailFetchSummary, MailProblem, MailServer, Store, TlsMailServer, fetch_mail,
};
use parking_lot::Mutex;

use crate::folder_import::ImportStore;

/// How often the Mailbox is looked at while the app runs (obf-1323). The
/// desktop's syncs have no rhythm this long; this one is the ticket's.
pub const EVERY: Duration = Duration::from_secs(900);

/// How often the rhythm's thread looks whether a fetch is due, and
/// whether the app is quitting.
const TICK: Duration = Duration::from_millis(250);

/// The name of a fetch's thread.
pub const THREAD: &str = "mail fetch";

/// Makes the server a fetch talks to, on the fetch's own thread: IMAP in
/// the app ([`imap`]), a fake in tests. What could not be made is said
/// in words.
pub type MailServerMaker =
    Arc<dyn Fn() -> Result<Box<dyn MailServer>, String> + Send + Sync + 'static>;

/// What a fetch came to: what it did, or why the store failed it.
pub type Fetched = Result<MailFetchSummary, String>;

/// The last fetch: when it ended, what it came to, how far it was told
/// to be last, and whether Abort stopped it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LastFetch {
    pub at: Instant,
    pub fetched: Fetched,
    pub far: Option<(usize, usize)>,
    pub aborted: bool,
}

/// The mail server of the app, IMAP or POP3 as the Mailbox says
/// (obf-1372), which trusts the public roots.
pub fn imap() -> MailServerMaker {
    Arc::new(|| {
        TlsMailServer::new()
            .map(|server| Box::new(server) as Box<dyn MailServer>)
            .map_err(|e| e.to_string())
    })
}

/// Whether the rhythm fetches at `now`, having last looked at `last`:
/// at once the first time, then every `every`.
pub fn due(last: Option<Instant>, now: Instant, every: Duration) -> bool {
    last.is_none_or(|at| now.saturating_duration_since(at) >= every)
}

/// Whether a fetch has anything to fetch from on `store`: a Mailbox with
/// a password is set up. A setup that does not read counts as none.
pub fn set_up(store: &Store) -> bool {
    Mail::new(store)
        .setup()
        .ok()
        .flatten()
        .is_some_and(|setup| setup.has_password())
}

/// The fetch of the window and of the rhythm's thread, shared by both:
/// whether one runs, how far it is, since when, Abort, and what the last
/// one came to.
#[derive(Clone)]
pub struct MailFetching {
    /// Taken by the fetch that runs: never two at once.
    busy: Arc<AtomicBool>,
    /// Abort on the page Running: the fetch stops before its next Mail.
    stop: Arc<AtomicBool>,
    /// How many of how many Mails are done, once the fetch knows.
    far: Arc<Mutex<Option<(usize, usize)>>>,
    /// Since when the fetch runs, while one does.
    since: Arc<Mutex<Option<Instant>>>,
    /// What the last fetch came to, for the Mailbox page.
    last: Arc<Mutex<Option<LastFetch>>>,
    /// How many fetches ended, for the window to read the log again.
    ended: Arc<AtomicU64>,
    server: MailServerMaker,
    wake: Option<Arc<dyn Fn() + Send + Sync>>,
}

impl Default for MailFetching {
    fn default() -> Self {
        MailFetching::with_server(imap())
    }
}

impl MailFetching {
    /// Fetches over IMAP and tells `wake` whenever a fetch starts or
    /// ends, so the activity icon and the page Running follow at once.
    pub fn new(wake: impl Fn() + Send + Sync + 'static) -> MailFetching {
        let mut fetching = MailFetching::with_server(imap());
        fetching.wake = Some(Arc::new(wake));
        fetching
    }

    /// Fetches from the servers `server` makes; tests hand in a fake.
    pub fn with_server(server: MailServerMaker) -> MailFetching {
        MailFetching {
            busy: Arc::default(),
            stop: Arc::default(),
            far: Arc::default(),
            since: Arc::default(),
            last: Arc::default(),
            ended: Arc::default(),
            server,
            wake: None,
        }
    }

    /// Whether a fetch runs now.
    pub fn running(&self) -> bool {
        self.busy.load(Ordering::SeqCst)
    }

    /// Whether Abort was pressed on the fetch running.
    pub fn aborting(&self) -> bool {
        self.running() && self.stop.load(Ordering::SeqCst)
    }

    /// Since when the fetch runs, while one does.
    pub fn since(&self) -> Option<Instant> {
        *self.since.lock()
    }

    /// How many of how many Mails the fetch running is done with, once
    /// it knows.
    pub fn progress(&self) -> Option<(usize, usize)> {
        *self.far.lock()
    }

    /// What the last fetch came to; none before the first ended.
    pub fn last(&self) -> Option<LastFetch> {
        self.last.lock().clone()
    }

    /// Forgets the last fetch's result, as removing the Mailbox does.
    pub fn forget(&self) {
        *self.last.lock() = None;
    }

    /// Fetch now without a Mailbox with a password set up: the last
    /// fetch says so, and nothing runs.
    pub fn not_set_up(&self) {
        let summary = MailFetchSummary {
            problem: Some(MailProblem::NotSetUp),
            ..MailFetchSummary::default()
        };
        *self.last.lock() = Some(LastFetch {
            at: Instant::now(),
            fetched: Ok(summary),
            far: None,
            aborted: false,
        });
    }

    /// How many fetches ended since the app started.
    pub fn ended(&self) -> u64 {
        self.ended.load(Ordering::SeqCst)
    }

    /// Abort on the page Running: the fetch running stops before its
    /// next Mail.
    pub fn abort(&self) {
        if self.running() {
            self.stop.store(true, Ordering::SeqCst);
            self.wake();
        }
    }

    /// Fetches on a thread of its own, on the store `open` hands it
    /// there, as "Fetch now" asks; `false` when one runs already or no
    /// thread was to be had. Where no Mailbox with a password is set up,
    /// the thread does nothing.
    pub fn start(&self, open: ImportStore) -> bool {
        if self.running() {
            return false;
        }
        let fetching = self.clone();
        std::thread::Builder::new()
            .name(THREAD.to_string())
            .spawn(move || {
                let store = open();
                fetching.fetch(&store, None);
            })
            .is_ok()
    }

    /// Fetches on this thread from the Mailbox set up on `store`, unless
    /// one runs already or none with a password is set up; it also stops
    /// before its next Mail once `quit` is set. What it came to, none
    /// where it did not run.
    pub fn fetch(&self, store: &Store, quit: Option<&AtomicBool>) -> Option<Fetched> {
        // The window wrote the setup on a connection of its own.
        store.changed_elsewhere();
        if !set_up(store) {
            return None;
        }
        if self
            .busy
            .compare_exchange(false, true, Ordering::SeqCst, Ordering::SeqCst)
            .is_err()
        {
            return None;
        }
        self.stop.store(false, Ordering::SeqCst);
        *self.far.lock() = None;
        *self.since.lock() = Some(Instant::now());
        self.wake();
        let fetched = match (self.server)() {
            Ok(mut server) => {
                let stop = || {
                    self.stop.load(Ordering::SeqCst)
                        || quit.is_some_and(|q| q.load(Ordering::SeqCst))
                };
                let far = self.far.clone();
                let wake = self.wake.clone();
                let progress = move |done: usize, of: usize| {
                    *far.lock() = Some((done, of));
                    if let Some(wake) = &wake {
                        wake();
                    }
                };
                let run = MailFetch {
                    stop: Some(&stop),
                    progress: Some(&progress),
                    ..MailFetch::default()
                };
                fetch_mail(store, &mut *server, &run).map_err(|e| e.to_string())
            }
            Err(e) => Err(e),
        };
        *self.last.lock() = Some(LastFetch {
            at: Instant::now(),
            fetched: fetched.clone(),
            far: self.far.lock().take(),
            aborted: self.stop.load(Ordering::SeqCst),
        });
        *self.since.lock() = None;
        self.ended.fetch_add(1, Ordering::SeqCst);
        self.busy.store(false, Ordering::SeqCst);
        self.wake();
        Some(fetched)
    }

    fn wake(&self) {
        if let Some(wake) = &self.wake {
            wake();
        }
    }
}

/// The rhythm (obf-1323): fetches on `store` at once and every `every`
/// until `stop`, each as [`MailFetching::fetch`] does, quietly skipping
/// while no Mailbox is set up; `fetched` hears of every fetch that ran.
pub fn run(
    store: &Store,
    stop: &AtomicBool,
    fetching: &MailFetching,
    every: Duration,
    mut fetched: impl FnMut(&Fetched),
) {
    let mut last: Option<Instant> = None;
    while !stop.load(Ordering::SeqCst) {
        let now = Instant::now();
        if due(last, now, every) {
            last = Some(now);
            if let Some(done) = fetching.fetch(store, Some(stop)) {
                if let Err(e) = &done {
                    eprintln!("oldbrainfix: mail: {e}");
                }
                fetched(&done);
            }
        }
        std::thread::sleep(TICK);
    }
}
