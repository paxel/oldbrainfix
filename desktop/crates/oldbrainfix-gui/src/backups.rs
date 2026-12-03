//! The weekly Backup on the desktop (ADR 0016): for as long as the app
//! runs, the window open or closed into the tray, a Backup due is
//! written into the folder chosen in the Settings. One at a time,
//! whoever starts it: the thread or "Back up now". Each Backup is sealed
//! once more into the Legacy copy for the Legacy Contacts (ADR 0066),
//! once the app said where it goes ([`keep_legacy_copies_in`]).

use std::path::{Path, PathBuf};
use std::sync::OnceLock;
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::{Duration, Instant};

use oldbrainfix_core::Store;
use oldbrainfix_core::backup::{back_up_if_due, back_up_now, system_random};
use oldbrainfix_core::legacy;
use parking_lot::Mutex;

/// How often the thread looks whether a Backup is due.
pub const EVERY: Duration = Duration::from_secs(600);

/// One Backup at a time, from the thread and the window alike.
static ONE: Mutex<()> = Mutex::new(());

/// Where the Legacy copy of each Backup goes; none in tests.
static LEGACY: OnceLock<PathBuf> = OnceLock::new();

/// Has the Legacy copy of every Backup from now on made in `dir`, the
/// app's `legacy/` (ADR 0066); once per run.
pub fn keep_legacy_copies_in(dir: PathBuf) {
    drop(LEGACY.set(dir));
}

/// Writes a Backup into the chosen folder now; its name, none without a
/// folder. A failure is kept for the Settings and returned.
pub fn now(store: &Store) -> oldbrainfix_core::Result<Option<String>> {
    let _one = ONE.lock();
    let Some(folder) = store.backup_folder()? else {
        return Ok(None);
    };
    let name = back_up_now(store, Path::new(&folder), &mut system_random)?;
    legacy_copy(store, Path::new(&folder), &name);
    Ok(Some(name))
}

/// Writes the weekly Backup when it is due; its name, or none.
pub fn if_due(store: &Store) -> oldbrainfix_core::Result<Option<String>> {
    let _one = ONE.lock();
    let name = back_up_if_due(store, &mut system_random)?;
    if let Some(name) = &name
        && let Some(folder) = store.backup_folder()?
    {
        legacy_copy(store, Path::new(&folder), name);
    }
    Ok(name)
}

/// Seals the Backup `name` just written into `folder` once more into the
/// Legacy copy, as the Dart core's `backUpNow` does: the Backup stands
/// whatever happens to the copy, and the next one makes it again.
fn legacy_copy(store: &Store, folder: &Path, name: &str) {
    let Some(dir) = LEGACY.get() else {
        return;
    };
    if let Err(e) = legacy::make_copy(store, &folder.join(name), dir, &mut system_random) {
        eprintln!("oldbrainfix: legacy copy: {e}");
    }
}

/// Looks every [`EVERY`] until `stop` whether a Backup is due, and
/// writes it; `wrote` hears of each.
pub fn run(store: &Store, stop: &AtomicBool, mut wrote: impl FnMut()) {
    let mut last: Option<Instant> = None;
    // Told once, not every ten minutes while it lasts.
    let mut told: Option<String> = None;
    while !stop.load(Ordering::Relaxed) {
        if last.is_none_or(|at| at.elapsed() >= EVERY) {
            last = Some(Instant::now());
            match if_due(store) {
                Ok(Some(_)) => {
                    told = None;
                    wrote();
                }
                Ok(None) => {}
                Err(e) => {
                    let e = e.to_string();
                    if told.as_ref() != Some(&e) {
                        eprintln!("oldbrainfix: backup: {e}");
                        told = Some(e);
                    }
                    wrote();
                }
            }
        }
        std::thread::sleep(Duration::from_millis(250));
    }
}
