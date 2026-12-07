//! Crash copies (obf-1178): what is typed into a Note's text and its
//! Sections' texts in the Note dialog or a Note's own window, kept on
//! this computer while it is not saved yet, so that a crash or a kill
//! loses none of it. A copy lies outside the log: nothing of it is
//! synced, in the History or a step of Undo. It is written once typing
//! rests for [`PAUSE`] and only when it changed, on a thread of its own,
//! so typing never waits for the disk; it goes once the text is saved,
//! or once the Note is left, which saves it. A copy found as the app
//! starts is offered to restore.
//!
//! One file per Note in [`DIR`] beside the database, named by the Note's
//! id in hex, written beside and renamed so a kill leaves the old one.
//! Each field is a record, its head `note <id in hex> <bytes>` or
//! `section <id in hex> <bytes>` on a line, then its text and a line
//! end.

use std::collections::{BTreeMap, BTreeSet, VecDeque};
use std::path::{Path, PathBuf};
use std::sync::{Arc, mpsc};

/// The folder beside the database the copies lie in.
pub const DIR: &str = "crash-copies";

/// How long typing rests before what was typed is copied, in seconds.
pub const PAUSE: f64 = 2.0;

/// What a Note open holds typed: its text, of a Note of a kind its name
/// and description joined, and each Section's text that differs from
/// what is stored, by the Section's id.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct CrashCopy {
    pub note: String,
    pub text: String,
    pub sections: BTreeMap<String, String>,
}

/// A copy found as the app started, offered to restore, with the name
/// of its Note as its first line reads.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Offer {
    pub copy: CrashCopy,
    pub name: String,
}

/// `id`'s bytes in hex: a file name for any id.
fn hex(id: &str) -> String {
    use std::fmt::Write;
    id.bytes().fold(String::new(), |mut out, b| {
        let _ = write!(out, "{b:02x}");
        out
    })
}

/// The id [`hex`] made `hex` of; `None` for anything else.
fn unhex(hex: &str) -> Option<String> {
    if !hex.len().is_multiple_of(2) {
        return None;
    }
    let bytes = (0..hex.len())
        .step_by(2)
        .map(|at| u8::from_str_radix(hex.get(at..at.saturating_add(2))?, 16).ok())
        .collect::<Option<Vec<u8>>>()?;
    String::from_utf8(bytes).ok()
}

/// The file of the copy of the Note `note` in `dir`.
fn file_of(dir: &Path, note: &str) -> PathBuf {
    dir.join(format!("{}.txt", hex(note)))
}

/// The text of `copy`'s file.
pub fn encode(copy: &CrashCopy) -> String {
    use std::fmt::Write;
    let mut out = String::new();
    let mut push = |kind: &str, id: &str, text: &str| {
        let _ = write!(out, "{kind} {} {}\n{text}\n", hex(id), text.len());
    };
    push("note", &copy.note, &copy.text);
    for (id, text) in &copy.sections {
        push("section", id, text);
    }
    out
}

/// The copy in the text of a file; `None` where it is not one, as a file
/// cut short.
pub fn decode(text: &str) -> Option<CrashCopy> {
    let mut copy: Option<CrashCopy> = None;
    let mut sections = BTreeMap::new();
    let mut rest = text;
    while !rest.is_empty() {
        let (head, after) = rest.split_once('\n')?;
        let mut parts = head.split(' ');
        let kind = parts.next()?;
        let id = unhex(parts.next()?)?;
        let len = parts.next()?.parse::<usize>().ok()?;
        if parts.next().is_some() {
            return None;
        }
        let field = after.get(..len)?.to_string();
        rest = after.get(len..)?.strip_prefix('\n')?;
        match kind {
            "note" if copy.is_none() => {
                copy = Some(CrashCopy {
                    note: id,
                    text: field,
                    sections: BTreeMap::new(),
                })
            }
            "section" => {
                sections.insert(id, field);
            }
            _ => return None,
        }
    }
    let mut copy = copy?;
    copy.sections = sections;
    Some(copy)
}

/// Writes `copy` into `dir`, beside, then renamed, so a kill midway
/// leaves the old one.
pub fn write(dir: &Path, copy: &CrashCopy) -> std::io::Result<()> {
    use std::io::Write;
    std::fs::create_dir_all(dir)?;
    let file = file_of(dir, &copy.note);
    let mut beside = file.clone().into_os_string();
    beside.push(".tmp");
    let beside = PathBuf::from(beside);
    {
        let mut out = std::fs::File::create(&beside)?;
        out.write_all(encode(copy).as_bytes())?;
        out.sync_all()?;
    }
    std::fs::rename(&beside, &file)
}

/// Deletes the copy of the Note `note` in `dir`, if there is one.
pub fn remove(dir: &Path, note: &str) -> std::io::Result<()> {
    match std::fs::remove_file(file_of(dir, note)) {
        Err(e) if e.kind() != std::io::ErrorKind::NotFound => Err(e),
        _ => Ok(()),
    }
}

/// Every copy in `dir`, by its Note's id; a file that does not read as
/// one, or was cut short beside, is passed over.
pub fn read_all(dir: &Path) -> Vec<CrashCopy> {
    let Ok(entries) = std::fs::read_dir(dir) else {
        return Vec::new();
    };
    let mut copies: Vec<CrashCopy> = entries
        .flatten()
        .filter_map(|entry| {
            let path = entry.path();
            let name = path.file_name()?.to_str()?;
            let note = unhex(name.strip_suffix(".txt")?)?;
            let copy = decode(&std::fs::read_to_string(&path).ok()?)?;
            (copy.note == note).then_some(copy)
        })
        .collect();
    copies.sort_by(|a, b| a.note.cmp(&b.note));
    copies
}

/// What the thread writing the copies is asked, in order.
enum Job {
    Write(CrashCopy),
    Remove(String),
    /// Answered once everything asked before is done.
    Settle(mpsc::Sender<()>),
}

/// The thread writing the copies of every window of the app, one after
/// the other, and the Notes whose copy waits for the next start.
struct Shared {
    jobs: Option<mpsc::Sender<Job>>,
    thread: Option<std::thread::JoinHandle<()>>,
    /// Copies offered and not answered yet, or put off (Esc, a click
    /// beside the question): left on disk as they are, never written
    /// over nor deleted until answered, at the latest at the next
    /// start.
    later: parking_lot::Mutex<BTreeSet<String>>,
}

impl Shared {
    fn start(dir: PathBuf) -> Shared {
        let (jobs, asked) = mpsc::channel::<Job>();
        let spawned = std::thread::Builder::new()
            .name("crash copies".into())
            .spawn(move || {
                for job in asked {
                    let done = match job {
                        Job::Write(copy) => write(&dir, &copy),
                        Job::Remove(note) => remove(&dir, &note),
                        Job::Settle(answer) => {
                            let _ = answer.send(());
                            Ok(())
                        }
                    };
                    if let Err(e) = done {
                        eprintln!("crash copy: {e}");
                    }
                }
            });
        let (jobs, thread) = match spawned {
            Ok(thread) => (Some(jobs), Some(thread)),
            Err(e) => {
                eprintln!("crash copies: {e}");
                (None, None)
            }
        };
        Shared {
            jobs,
            thread,
            later: parking_lot::Mutex::new(BTreeSet::new()),
        }
    }

    fn send(&self, job: Job) {
        if let Some(jobs) = &self.jobs {
            let _ = jobs.send(job);
        }
    }
}

impl Drop for Shared {
    /// What was asked is done before the app ends.
    fn drop(&mut self) {
        self.jobs = None;
        if let Some(thread) = self.thread.take() {
            crate::hang_watch::step("wait: crash copies thread ends");
            let _ = thread.join();
        }
    }
}

/// What a window of the app keeps of the crash copies: the thread
/// writing them, what its Note open held when last seen, and the copies
/// it wrote; in the main window also those offered at this start.
#[derive(Default)]
pub struct CrashCopies {
    /// The folder and the thread; none where nothing is copied, as in
    /// most tests.
    dir: Option<PathBuf>,
    shared: Option<Arc<Shared>>,
    seen: Option<Seen>,
    /// The Notes whose copy this window wrote or restored: deleted once
    /// nothing typed into them waits.
    held: BTreeSet<String>,
    /// The copies found as the app started, the next one first.
    offers: VecDeque<Offer>,
    /// A copy restored, put into its Note's fields once the Note shows.
    wanted: Option<CrashCopy>,
}

/// What the Note open held when last seen, since when, and whether that
/// is copied.
struct Seen {
    copy: CrashCopy,
    since: f64,
    written: bool,
}

impl CrashCopies {
    /// The copies kept in [`DIR`] in `store_dir`, the database's folder.
    pub fn in_folder(store_dir: &Path) -> CrashCopies {
        let dir = store_dir.join(DIR);
        CrashCopies {
            shared: Some(Arc::new(Shared::start(dir.clone()))),
            dir: Some(dir),
            ..CrashCopies::default()
        }
    }

    /// Whether anything is copied.
    pub fn on(&self) -> bool {
        self.shared.is_some()
    }

    /// The same copies for a Note's own window, on the same thread.
    pub fn for_window(&self) -> CrashCopies {
        CrashCopies {
            dir: self.dir.clone(),
            shared: self.shared.clone(),
            ..CrashCopies::default()
        }
    }

    /// Every copy on disk now.
    pub fn on_disk(&self) -> Vec<CrashCopy> {
        self.dir.as_deref().map(read_all).unwrap_or_default()
    }

    /// Offers `offers` one after the other. Until answered, their copies
    /// are neither written over nor deleted.
    pub fn offer(&mut self, offers: Vec<Offer>) {
        if let Some(shared) = &self.shared {
            let mut later = shared.later.lock();
            later.extend(offers.iter().map(|o| o.copy.note.clone()));
        }
        self.offers.extend(offers);
    }

    /// The next copy to offer, taken out.
    pub fn next_offer(&mut self) -> Option<Offer> {
        self.offers.pop_front()
    }

    /// Looks at the Note open, `open` with whether anything typed into it
    /// is not saved, at the time `now` in seconds: what rested for
    /// [`PAUSE`] since it changed is copied, a copy of what is saved now
    /// or of a Note left is deleted. The seconds until it looks again,
    /// while a copy waits.
    pub fn frame(&mut self, now: f64, open: Option<(CrashCopy, bool)>) -> Option<f64> {
        let shared = self.shared.clone()?;
        let note = open.as_ref().map(|(copy, _)| copy.note.as_str());
        let left = self
            .seen
            .as_ref()
            .map(|seen| seen.copy.note.clone())
            .filter(|seen| Some(seen.as_str()) != note);
        if let Some(left) = left {
            // Left, which saves it.
            self.seen = None;
            self.forget(&left);
        }
        let (copy, unsaved) = open?;
        if shared.later.lock().contains(&copy.note) {
            return None;
        }
        if !unsaved {
            self.forget(&copy.note);
            self.seen = Some(Seen {
                copy,
                since: now,
                written: true,
            });
            return None;
        }
        if self.seen.as_ref().is_none_or(|seen| seen.copy != copy) {
            self.seen = Some(Seen {
                copy,
                since: now,
                written: false,
            });
        }
        let seen = self.seen.as_mut()?;
        if seen.written {
            return None;
        }
        let left = PAUSE - (now - seen.since);
        if left > 0.0 {
            return Some(left);
        }
        seen.written = true;
        self.held.insert(seen.copy.note.clone());
        shared.send(Job::Write(seen.copy.clone()));
        None
    }

    /// Deletes the copy of the Note `note` where this window wrote it:
    /// what was typed is saved.
    pub fn forget(&mut self, note: &str) {
        if self.held.remove(note)
            && let Some(shared) = &self.shared
        {
            shared.send(Job::Remove(note.to_string()));
        }
    }

    /// Restores `copy`: its Note opens with it typed, not saved; its file
    /// stays until the text is saved.
    pub fn restore(&mut self, copy: CrashCopy) {
        if let Some(shared) = &self.shared {
            shared.later.lock().remove(&copy.note);
        }
        self.held.insert(copy.note.clone());
        self.wanted = Some(copy);
    }

    /// The copy restored, once its Note `open` shows; dropped once
    /// another Note is `selected`.
    pub fn take_wanted(&mut self, open: Option<&str>, selected: Option<&str>) -> Option<CrashCopy> {
        let wanted = self.wanted.as_ref()?;
        if open == Some(wanted.note.as_str()) {
            return self.wanted.take();
        }
        if selected != Some(wanted.note.as_str()) {
            self.wanted = None;
        }
        None
    }

    /// Deletes the copy of the Note `note`: discarded.
    pub fn discard(&mut self, note: &str) {
        self.held.remove(note);
        if let Some(shared) = &self.shared {
            shared.later.lock().remove(note);
            shared.send(Job::Remove(note.to_string()));
        }
    }

    /// Leaves the copy of the Note `note` on disk for the next start,
    /// asked again then: neither written over nor deleted until then.
    pub fn later(&mut self, note: &str) {
        if let Some(shared) = &self.shared {
            shared.later.lock().insert(note.to_string());
        }
    }

    /// Waits until everything asked of the thread is done: as the app
    /// ends, and in tests.
    pub fn settle(&self) {
        let Some(shared) = &self.shared else {
            return;
        };
        let (answer, done) = mpsc::channel();
        shared.send(Job::Settle(answer));
        crate::hang_watch::step("wait: crash copies written");
        let _ = done.recv();
    }
}

#[cfg(test)]
mod tests;
