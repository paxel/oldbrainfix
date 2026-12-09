//! The watchdog (obf-1218): the window once stood "Not Responding" with
//! its thread waiting on a lock, and nothing said where. The window's
//! thread leaves breadcrumbs as it goes, the step it is in and each lock
//! or answer it waits on; a thread of its own looks every [`TICK`], and
//! once the window's thread has been in one frame for more than
//! [`LIMIT`] it writes the breadcrumbs, the time and the names of all the
//! app's threads into [`FILE`] beside the database, once per hang. The
//! file keeps the last [`KEPT`] hangs; Send feedback offers the latest.
//!
//! The release binary is stripped, so a backtrace would name nothing:
//! the breadcrumbs are the steps' own names, never a Note's text. A
//! frame not running is no hang, the window waits for input then; a
//! native file dialog open is the user's to answer and counts neither.
//! The window's thread holds the breadcrumbs' lock only to note a step,
//! the watchdog only to copy them, so neither waits on the other.

use std::borrow::Cow;
use std::collections::{BTreeMap, VecDeque};
use std::fmt;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Mutex, MutexGuard, PoisonError};
use std::time::{Duration, Instant};

use chrono::{DateTime, Utc};
use oldbrainfix_core::saturating::SaturatingSub;

/// How long one frame may run before it counts as a hang.
pub const LIMIT: Duration = Duration::from_secs(10);

/// How often the watchdog looks.
pub const TICK: Duration = Duration::from_secs(1);

/// A look this much later than the one before: the computer slept, or
/// the watchdog itself was held; the frame is counted from then.
pub const STALL: Duration = Duration::from_secs(5);

/// How many hangs the file keeps, the latest.
pub const KEPT: usize = 5;

/// How many breadcrumbs are held, the latest: with [`GROUPS`] and
/// [`NAME`] a hang fits a mail link (`feedback_view::MAIL_BODY_LIMIT`).
pub const STEPS: usize = 12;

/// How many kinds of threads a hang names, the main thread first.
pub const GROUPS: usize = 12;

/// How many characters of an action's kind or a thread's state are kept.
pub const NAME: usize = 32;

/// The file beside the database the hangs are written into.
pub const FILE: &str = "hangs.log";

/// Each hang's first line starts so.
const HEAD: &str = "Hang ";

/// What a thread list says where the system has none to read.
pub const NO_THREADS: &str = "not available on this platform";

/// One breadcrumb: a step's name and when it was taken.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Step {
    pub at: Instant,
    pub name: Cow<'static, str>,
}

/// The frame the window's thread is in: counted by `seq`, since when,
/// and which.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Busy {
    pub seq: u64,
    pub since: Instant,
    pub what: &'static str,
}

#[derive(Debug)]
struct Held {
    steps: VecDeque<Step>,
    busy: Option<Busy>,
    seq: u64,
    /// File dialogs open, waiting for the user.
    asking: u32,
}

/// The breadcrumbs and the frame running, shared by the window's thread
/// and the watchdog.
#[derive(Debug)]
pub struct Trail {
    watched: AtomicBool,
    held: Mutex<Held>,
}

impl Default for Trail {
    fn default() -> Trail {
        Trail::new()
    }
}

/// What the watchdog copies of the trail at a look.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Seen {
    pub busy: Option<Busy>,
    pub asking: bool,
    pub steps: Vec<Step>,
}

impl Trail {
    pub const fn new() -> Trail {
        Trail {
            watched: AtomicBool::new(false),
            held: Mutex::new(Held {
                steps: VecDeque::new(),
                busy: None,
                seq: 0,
                asking: 0,
            }),
        }
    }

    /// The held part; a panic while it was held loses nothing of it.
    fn held(&self) -> MutexGuard<'_, Held> {
        self.held.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// Whether a watchdog looks: without one nothing is noted.
    pub fn watched(&self) -> bool {
        self.watched.load(Ordering::Relaxed)
    }

    pub fn set_watched(&self, on: bool) {
        self.watched.store(on, Ordering::Relaxed);
    }

    /// Notes the step `name` taken `at`; the oldest goes beyond [`STEPS`].
    pub fn step_at(&self, name: Cow<'static, str>, at: Instant) {
        let mut held = self.held();
        held.steps.push_back(Step { at, name });
        while held.steps.len() > STEPS {
            held.steps.pop_front();
        }
    }

    /// Notes that the frame `what` starts `at`, as a step too; the frame
    /// it was in comes back as the guard drops.
    pub fn frame_at(&self, what: &'static str, at: Instant) -> Frame<'_> {
        self.step_at(Cow::Borrowed(what), at);
        let mut held = self.held();
        held.seq = held.seq.saturating_add(1);
        let busy = Busy {
            seq: held.seq,
            since: at,
            what,
        };
        let before = held.busy.replace(busy);
        Frame {
            trail: Some(self),
            before,
        }
    }

    /// Notes that a file dialog waits for the user, as the step `what`:
    /// until the guard drops nothing counts, and the frame is counted
    /// anew from then.
    pub fn asking_at(&self, what: &'static str, at: Instant) -> Asking<'_> {
        self.step_at(Cow::Borrowed(what), at);
        {
            let mut held = self.held();
            held.asking = held.asking.saturating_add(1);
        }
        Asking { trail: Some(self) }
    }

    /// A copy for the watchdog.
    pub fn seen(&self) -> Seen {
        let held = self.held();
        Seen {
            busy: held.busy,
            asking: held.asking > 0,
            steps: held.steps.iter().cloned().collect(),
        }
    }
}

/// A frame running, until it drops.
#[must_use]
pub struct Frame<'a> {
    trail: Option<&'a Trail>,
    before: Option<Busy>,
}

impl Drop for Frame<'_> {
    fn drop(&mut self) {
        if let Some(trail) = self.trail {
            trail.held().busy = self.before;
        }
    }
}

/// A file dialog open, until it drops.
#[must_use]
pub struct Asking<'a> {
    trail: Option<&'a Trail>,
}

impl Drop for Asking<'_> {
    fn drop(&mut self) {
        if let Some(trail) = self.trail {
            let mut held = trail.held();
            held.asking = held.asking.saturating_sub(1);
            if held.asking == 0
                && let Some(busy) = &mut held.busy
            {
                busy.since = Instant::now();
            }
        }
    }
}

/// The app's own trail, which the window's thread notes into.
static TRAIL: Trail = Trail::new();

/// Notes the step `name` of the window's thread, while watched.
pub fn step(name: &'static str) {
    if TRAIL.watched() {
        TRAIL.step_at(Cow::Borrowed(name), Instant::now());
    }
}

/// Notes the action applied, by its kind's name alone (`Back`, `Select`),
/// never what it carries, while watched.
pub fn action(action: &impl fmt::Debug) {
    if TRAIL.watched() {
        let name = format!("apply: {}", kind_name(action));
        TRAIL.step_at(Cow::Owned(name), Instant::now());
    }
}

/// The frame `what` of the window's thread, until the guard drops.
pub fn frame(what: &'static str) -> Frame<'static> {
    if TRAIL.watched() {
        TRAIL.frame_at(what, Instant::now())
    } else {
        Frame {
            trail: None,
            before: None,
        }
    }
}

/// A file dialog of the window's thread open, until the guard drops.
pub fn asking(what: &'static str) -> Asking<'static> {
    if TRAIL.watched() {
        TRAIL.asking_at(what, Instant::now())
    } else {
        Asking { trail: None }
    }
}

/// Takes the name a derived `Debug` writes first and stops there, so
/// nothing more of the value is written.
struct KindName(String);

impl fmt::Write for KindName {
    fn write_str(&mut self, s: &str) -> fmt::Result {
        for c in s.chars() {
            if !(c.is_alphanumeric() || c == '_') || self.0.len() >= NAME {
                return Err(fmt::Error);
            }
            self.0.push(c);
        }
        Ok(())
    }
}

/// The name of `value`'s variant as its derived `Debug` starts.
pub fn kind_name(value: &impl fmt::Debug) -> String {
    use std::fmt::Write as _;
    let mut name = KindName(String::new());
    // Stopped by the sink at the first character past the name.
    let _ = write!(name, "{value:?}");
    name.0
}

/// One hang found: the frame, since when, and the breadcrumbs then.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Hang {
    pub busy: Busy,
    pub steps: Vec<Step>,
}

impl Hang {
    /// The hang as the file holds it, found at `now`, the wall clock's
    /// `wall`, with the threads' line `threads`:
    ///
    /// ```text
    /// Hang 2026-12-05 10:00:03Z, no frame for 12 s
    /// In: frame (ui)
    /// Steps:
    ///   10:00:01.234 frame (ui)
    ///   10:00:01.240 show: refresh
    /// Threads: oldbrainfix (main, S futex_wait_queue), …
    /// ```
    pub fn text(&self, now: Instant, wall: DateTime<Utc>, threads: &str) -> String {
        let at = |instant: Instant| {
            let ago = now.saturating_duration_since(instant);
            wall.saturating_sub(chrono::Duration::from_std(ago).unwrap_or_default())
        };
        let lasted = now.saturating_duration_since(self.busy.since).as_secs();
        let mut text = format!(
            "{HEAD}{}, no frame for {lasted} s\nIn: {}\nSteps:\n",
            at(self.busy.since).format("%Y-%m-%d %H:%M:%SZ"),
            self.busy.what,
        );
        for step in &self.steps {
            text.push_str(&format!(
                "  {} {}\n",
                at(step.at).format("%H:%M:%S%.3f"),
                step.name
            ));
        }
        text.push_str(&format!("Threads: {threads}\n"));
        text
    }
}

/// What the watchdog worked out from its looks so far.
#[derive(Debug, Default)]
pub struct Watch {
    /// When it looked last.
    last: Option<Instant>,
    /// When it looked after a stall last.
    woke: Option<Instant>,
    /// The frame whose hang was written.
    written: Option<u64>,
}

impl Watch {
    /// Looks at `seen` at `now`: the hang to write, once per frame.
    pub fn look(&mut self, now: Instant, seen: &Seen) -> Option<Hang> {
        if self
            .last
            .is_some_and(|last| now.saturating_duration_since(last) > STALL)
        {
            self.woke = Some(now);
        }
        self.last = Some(now);
        let busy = seen.busy.filter(|_| !seen.asking)?;
        let since = match self.woke {
            Some(woke) if woke > busy.since => woke,
            _ => busy.since,
        };
        if self.written == Some(busy.seq) || now.saturating_duration_since(since) <= LIMIT {
            return None;
        }
        self.written = Some(busy.seq);
        Some(Hang {
            busy,
            steps: seen.steps.clone(),
        })
    }
}

/// The hangs of the file's text `log`, each as written, oldest first.
pub fn hangs(log: &str) -> Vec<String> {
    let mut hangs: Vec<String> = Vec::new();
    for line in log.lines() {
        match hangs.last_mut() {
            Some(hang) if !line.starts_with(HEAD) => {
                hang.push_str(line);
                hang.push('\n');
            }
            _ if line.starts_with(HEAD) => hangs.push(format!("{line}\n")),
            _ => {}
        }
    }
    hangs
}

/// The file's text `log` with `hang` added, the oldest gone beyond
/// [`KEPT`].
pub fn kept(log: &str, hang: &str) -> String {
    let mut all = hangs(log);
    all.push(hang.to_string());
    let from = all.len().saturating_sub(KEPT);
    all.split_off(from).concat()
}

/// Adds `hang` to the file `path`, written beside and renamed, so a
/// kill leaves the one before.
pub fn write(path: &Path, hang: &str) -> std::io::Result<()> {
    let log = std::fs::read_to_string(path).unwrap_or_default();
    let beside = path.with_extension("log.new");
    std::fs::write(&beside, kept(&log, hang))?;
    std::fs::rename(&beside, path)
}

/// The latest hang in the file `path` and how many it holds; none
/// without one.
pub fn latest(path: &Path) -> Option<(String, usize)> {
    let log = std::fs::read_to_string(path).ok()?;
    let mut all = hangs(&log);
    let count = all.len();
    all.pop().map(|hang| (hang, count))
}

/// A thread as the system tells it: its name, whether it is the main
/// thread, and its state with what it waits in ("S futex_wait_queue").
#[derive(Debug, Clone, PartialEq, Eq, PartialOrd, Ord)]
pub struct Thread {
    pub main: bool,
    pub name: String,
    pub state: String,
}

/// The threads in one line, the main one first, alike ones counted,
/// beyond [`GROUPS`] kinds only counted: "oldbrainfix (main, S
/// futex_wait_queue), oldbrainfix ×3 (S futex_wait_queue), hang-watch
/// (R)"; [`NO_THREADS`] without any.
pub fn threads_line(threads: &[Thread]) -> String {
    let mut counted: BTreeMap<(bool, &str, &str), usize> = BTreeMap::new();
    for thread in threads {
        let count = counted
            .entry((!thread.main, &thread.name, &thread.state))
            .or_default();
        *count = count.saturating_add(1);
    }
    if counted.is_empty() {
        return NO_THREADS.to_string();
    }
    let kinds = counted.len();
    let mut line = counted
        .into_iter()
        .take(GROUPS)
        .map(|((other, name, state), count)| {
            let state: String = state.chars().take(NAME).collect();
            let times = if count > 1 {
                format!(" ×{count}")
            } else {
                String::new()
            };
            let what = [
                (!other).then_some("main"),
                Some(state.as_str()).filter(|s| !s.is_empty()),
            ]
            .into_iter()
            .flatten()
            .collect::<Vec<_>>()
            .join(", ");
            if what.is_empty() {
                format!("{name}{times}")
            } else {
                format!("{name}{times} ({what})")
            }
        })
        .collect::<Vec<_>>()
        .join(", ");
    if kinds > GROUPS {
        line.push_str(&format!(", {} more kinds", kinds.saturating_sub(GROUPS)));
    }
    line
}

/// The state letter of a `/proc/…/stat` line, after the name in
/// brackets.
pub fn stat_state(stat: &str) -> Option<&str> {
    let (_, after) = stat.rsplit_once(')')?;
    after.split_whitespace().next()
}

/// The app's threads as `/proc/self/task` tells them on Linux; none
/// elsewhere.
pub fn threads() -> Vec<Thread> {
    let Ok(tasks) = std::fs::read_dir("/proc/self/task") else {
        return Vec::new();
    };
    let main = std::process::id().to_string();
    let read = |dir: &Path, file: &str| {
        std::fs::read_to_string(dir.join(file))
            .map(|text| text.trim().to_string())
            .unwrap_or_default()
    };
    tasks
        .flatten()
        .filter_map(|task| {
            let dir = task.path();
            // A thread that ended since the list was read has no name
            // left to read: it is not running any more.
            let name = read(&dir, "comm");
            if name.is_empty() {
                return None;
            }
            let stat = read(&dir, "stat");
            let wchan = read(&dir, "wchan");
            let state = [stat_state(&stat).unwrap_or(""), wchan.as_str()]
                .into_iter()
                .filter(|s| !s.is_empty() && *s != "0")
                .collect::<Vec<_>>()
                .join(" ");
            Some(Thread {
                main: task.file_name().to_string_lossy() == main,
                name,
                state,
            })
        })
        .collect()
}

/// Starts the watchdog writing into `path`, for as long as the app runs.
pub fn start(path: PathBuf) {
    TRAIL.set_watched(true);
    let spawned = std::thread::Builder::new()
        .name("hang-watch".into())
        .spawn(move || watch(&TRAIL, &path));
    if let Err(e) = spawned {
        TRAIL.set_watched(false);
        eprintln!("oldbrainfix: watchdog: {e}");
    }
}

/// Looks at `trail` every [`TICK`] and writes each hang into `path`.
fn watch(trail: &Trail, path: &Path) {
    let mut watch = Watch::default();
    loop {
        std::thread::sleep(TICK);
        let now = Instant::now();
        let Some(hang) = watch.look(now, &trail.seen()) else {
            continue;
        };
        let text = hang.text(now, Utc::now(), &threads_line(&threads()));
        match write(path, &text) {
            Ok(()) => eprintln!(
                "oldbrainfix: the window hangs in {}; written to {}",
                hang.busy.what,
                path.display()
            ),
            Err(e) => eprintln!("oldbrainfix: watchdog: {}: {e}", path.display()),
        }
    }
}

#[cfg(test)]
mod tests;
