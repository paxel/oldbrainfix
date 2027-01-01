//! What this computer holds as someone's Legacy Contact (obf-1202, ADR
//! 0066): the card "Legacies you hold" of the Backups page, each copy
//! held with Open…, each Legacy space opened here with Open and Close…;
//! the copy opened with its Legacy Sheet beside the window; and the band
//! a space's window shows under its menu bar.
//!
//! A space shows in a window of its own, an App over its store
//! ([`crate::App::for_legacy_space`]): nothing of it syncs, pairs, rings
//! or goes out in the owner's name, and the alarms of this computer plan
//! from its own store alone.

use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::sync::mpsc::{Receiver, TryRecvError};

use chrono::{DateTime, Utc};
use egui::{RichText, Ui};
use oldbrainfix_core::backup::Problem;
use oldbrainfix_core::legacy::{self, HeldLegacy};
use oldbrainfix_core::legacy_space::{self, LegacySpace};
use oldbrainfix_core::legacy_transfer::LegacyDirs;
use oldbrainfix_core::{Error, SigningKey, Store};

use crate::app::Wall;
use crate::backup_view::BackupAction;
use crate::icons;
use crate::l10n::L10n;
use crate::legacy_view;
use oldbrainfix_core::ai_port::Wake;

/// Where this computer keeps the copies it holds for others and the
/// spaces opened from them, beside the database.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Dirs {
    pub held: PathBuf,
    pub spaces: PathBuf,
}

impl Dirs {
    /// The directories in the app's directory `app_dir`, made when
    /// missing.
    pub fn in_dir(app_dir: &Path) -> std::io::Result<Dirs> {
        let held = LegacyDirs::in_dir(app_dir)?.held;
        let spaces = legacy_space::spaces_in(app_dir)?;
        Ok(Dirs { held, spaces })
    }
}

/// The name of the person whose Profile id is `owner`, as People shows
/// it; "Unknown person" when it is not kept here.
pub fn person(t: &L10n, store: &Store, owner: &str) -> String {
    legacy_view::person_name(store, Some(owner))
        .unwrap_or_else(|| t.desk_legacy_someone().to_string())
}

/// What `space` shows as: "Legacy of Ann", the name the owner's own
/// Profile had in the Backup, else the one kept here.
pub fn space_name(t: &L10n, store: &Store, space: &LegacySpace) -> String {
    let name = if space.name.trim().is_empty() {
        person(t, store, &space.owner)
    } else {
        space.name.clone()
    };
    t.desk_legacy_of(&name)
}

/// What the card lists: the copies held that are not open, each with
/// whose it is, and the spaces opened here, each with its name.
#[derive(Debug, Clone, Default)]
pub struct Held {
    pub copies: Vec<(HeldLegacy, String)>,
    pub spaces: Vec<(LegacySpace, String)>,
}

impl Held {
    /// What `store` holds in `dirs` now; nothing where it cannot be read.
    pub fn read(t: &L10n, store: &Store, dirs: &Dirs) -> Held {
        let spaces = legacy_space::spaces(store, &dirs.spaces).unwrap_or_default();
        // A copy whose space is open shows as that space.
        let copies = legacy::held_all(store, &dirs.held)
            .unwrap_or_default()
            .into_iter()
            .filter(|h| {
                !spaces
                    .iter()
                    .any(|s| s.owner == h.owner && s.created == h.created)
            })
            .map(|h| {
                let who = person(t, store, &h.owner);
                (h, who)
            })
            .collect();
        let spaces = spaces
            .into_iter()
            .map(|s| {
                let name = space_name(t, store, &s);
                (s, name)
            })
            .collect();
        Held { copies, spaces }
    }

    pub fn is_empty(&self) -> bool {
        self.copies.is_empty() && self.spaces.is_empty()
    }
}

/// The card "Legacies you hold": what they are, each copy held with the
/// person and when its Backup was made and Open…, then each space opened
/// with when, Open and Close….
pub fn card(ui: &mut Ui, t: &L10n, wall: &Wall, held: &Held, actions: &mut Vec<BackupAction>) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let when = |at: DateTime<Utc>| crate::dates::stamp(wall(at));
    ui.label(RichText::new(t.desk_legacy_held_title()).strong());
    ui.label(
        RichText::new(t.desk_legacy_held_intro())
            .small()
            .color(weak),
    );
    for (copy, who) in &held.copies {
        ui.add_space(4.0);
        ui.label(RichText::new(who).color(text));
        let made = t.desk_legacy_held_copy(&when(copy.created));
        ui.label(RichText::new(made).small().color(weak));
        if crate::alt_keys::button(ui, icons::OPEN_IN_NEW, t.desk_legacy_open_held(), text)
            .clicked()
        {
            actions.push(BackupAction::OpenLegacy(copy.owner.clone()));
        }
    }
    for (space, name) in &held.spaces {
        ui.add_space(4.0);
        ui.label(RichText::new(name).color(text));
        let opened = t.desk_legacy_space_opened(&when(space.opened));
        ui.label(RichText::new(opened).small().color(weak));
        crate::pictograms::wrapped(ui, |ui| {
            if crate::alt_keys::button(ui, icons::SHOW_SECRET, t.desk_legacy_show_space(), text)
                .clicked()
            {
                actions.push(BackupAction::ShowSpace(space.id.clone()));
            }
            if crate::alt_keys::button(ui, icons::CLOSE, t.desk_legacy_close_space(), text)
                .clicked()
            {
                actions.push(BackupAction::CloseSpace(space.id.clone()));
            }
        });
    }
}

/// How opening a copy held ended.
#[derive(Debug)]
pub enum Opened {
    Space(LegacySpace),
    /// The key typed opens nothing of it.
    WrongKey,
    /// It did not open: why, when a Backup's refusal says it, and the
    /// details.
    Failed(Option<Problem>, String),
}

/// A copy held being opened into a space beside the window: restoring a
/// whole Backup takes a while.
pub struct Opening {
    /// The Profile id of the person whose copy it is.
    pub owner: String,
    arrives: Receiver<Opened>,
}

impl Opening {
    /// Opens `held` with the Legacy key `code` into a space in `spaces`,
    /// on the store `store` hands the thread; `wake` once it ended.
    pub fn start(
        store: Box<dyn FnOnce() -> Arc<Store> + Send>,
        held: HeldLegacy,
        code: String,
        spaces: PathBuf,
        wake: Option<Wake>,
    ) -> Opening {
        let owner = held.owner.clone();
        let (to_window, arrives) = std::sync::mpsc::channel();
        std::thread::spawn(move || {
            let store = store();
            let opened = legacy_space::open(
                &store,
                &held,
                &code,
                &spaces,
                Box::new(Utc::now),
                SigningKey::generate,
            );
            let said = match opened {
                Ok(space) => Opened::Space(space),
                Err(Error::Backup(Problem::WrongSecret)) => Opened::WrongKey,
                Err(Error::Backup(problem)) => Opened::Failed(Some(problem), problem_text(problem)),
                Err(e) => Opened::Failed(None, format!("legacy: {e}")),
            };
            drop(to_window.send(said));
            if let Some(wake) = wake {
                wake();
            }
        });
        Opening { owner, arrives }
    }

    /// How it ended, once it did.
    pub fn arrived(&self) -> Option<Opened> {
        match self.arrives.try_recv() {
            Ok(opened) => Some(opened),
            Err(TryRecvError::Empty) => None,
            Err(TryRecvError::Disconnected) => {
                Some(Opened::Failed(None, "legacy: the opening stopped".into()))
            }
        }
    }
}

/// The details of a Backup's refusal.
fn problem_text(problem: Problem) -> String {
    format!("legacy: {problem:?}")
}

/// The band under the menu bar of a space's window: what it is and that
/// nothing of it syncs or rings, then "Take … over into my Notes" for
/// the Area shown, `area` as its id and name, or how to pick one; the id
/// of the Area to take over when asked.
pub fn band(ui: &mut Ui, t: &L10n, name: &str, area: Option<(&str, &str)>) -> Option<String> {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let mut asked = None;
    crate::pictograms::wrapped(ui, |ui| {
        ui.label(RichText::new(t.desk_legacy_banner(name)).strong());
        match area {
            Some((id, called)) => {
                if crate::alt_keys::button(
                    ui,
                    icons::ASSIGNMENT_RETURNED,
                    t.desk_legacy_take_over(called),
                    text,
                )
                .clicked()
                {
                    asked = Some(id.to_string());
                }
            }
            None => {
                ui.label(RichText::new(t.desk_legacy_pick_area()).small().color(weak));
            }
        }
    });
    asked
}
