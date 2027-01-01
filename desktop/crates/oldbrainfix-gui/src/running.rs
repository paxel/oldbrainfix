//! The page Running (obf-1078): every job that runs beside the window,
//! read from where each runs: a sync with a Device, an Import, the
//! Transcripts, Photo Texts and Attachment Texts being read, the speech
//! model being fetched, an Area being deleted, the trash being emptied,
//! a Pack being opened, Mail being fetched (obf-1323) and the Agenda's
//! first read. Each says what it is doing, how far it is
//! when that is known, since when, and offers Abort, which stops it at
//! its next safe point; the Agenda's first read, which the window waits
//! for, offers none. What Abort stopped stays listed under them while the
//! app runs, with how far it came. Pause holds a job that can go on
//! where it stopped, and Resume goes on with it (obf-1325).
//! View ▸ Running and a click on the activity icon in the menu bar open
//! it (obf-1326).

use std::time::Instant;

use egui::{Frame, Margin, RichText, Ui};

use oldbrainfix_core::Store;
use oldbrainfix_core::offers::Transport;
use oldbrainfix_core::places::Places;

use crate::auto_sync::FOLDER;
use crate::enrich::Kind;
use crate::icons;
use crate::l10n::L10n;
use crate::names::area_name;
use crate::profile_view::display_name;
use crate::theme::{self, Tones};

/// The most jobs stopped the page keeps listing, the newest first.
pub const MAX_ENDED: usize = 10;

/// Which job a row is, for its Abort and Go on.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum JobId {
    /// The syncs of this Device with one counterpart (obf-1324): the
    /// shared folder's rounds ([`FOLDER`]), or the joins of and answers to
    /// the paired Device of this id.
    Sync(String),
    Import,
    /// The Transcripts, Photo Texts or Attachment Texts being read.
    Reading(Kind),
    SpeechModel,
    /// Deleting the Area of this id.
    AreaDeletion(String),
    PackOpening,
    /// An AXT file being read (obf-1146).
    AxtOpening,
    AgendaRead,
    /// The trash being emptied (obf-1095).
    TrashEmptying,
    /// Mail being fetched from the Mailbox (obf-1323).
    Mail,
}

/// What Abort does for a row.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Abort {
    /// It can be pressed.
    Offered,
    /// It was pressed; the job stops at its next safe point.
    Stopping,
    /// Pause was pressed; the job is held at its next safe point
    /// (obf-1325).
    Pausing,
    /// The job cannot be stopped: the window waits for it.
    No,
}

/// One job running, as its row shows it.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Job {
    pub id: JobId,
    /// What it is doing, in words.
    pub what: String,
    /// How far it is, in words, when that is known.
    pub far: Option<String>,
    /// Since when it runs, when that is known.
    pub since: Option<Instant>,
    pub abort: Abort,
    /// What Abort does, where it does more or less than stop at once.
    pub abort_does: Option<String>,
    /// Whether it can go on where it stopped, so Pause is offered
    /// (obf-1325).
    pub pausable: bool,
    /// Whether Pause holds it; Resume is offered then.
    pub paused: bool,
}

/// One job Abort stopped or paused, as the page lists it.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Ended {
    pub id: JobId,
    /// What it was doing, in words.
    pub what: String,
    /// How it ended: "Stopped: 120 of 340 imported".
    pub said: String,
}

/// What a click on the page asks for.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Act {
    Abort(JobId),
    Pause(JobId),
    Resume(JobId),
}

/// The jobs Abort ended for good, the newest first, while the app runs.
#[derive(Default)]
pub struct Stopped {
    ended: Vec<Ended>,
}

impl Stopped {
    /// Lists `ended` first; the oldest beyond [`MAX_ENDED`] go.
    pub fn push(&mut self, ended: Ended) {
        self.ended.insert(0, ended);
        self.ended.truncate(MAX_ENDED);
    }

    pub fn list(&self) -> &[Ended] {
        &self.ended
    }
}

/// The page: its title, a row for each job of `jobs`, else a sentence
/// that nothing runs, and under them the jobs `ended`; `since` writes
/// when a job started. What was clicked.
pub fn page(
    ui: &mut Ui,
    t: &L10n,
    tones: Tones,
    (jobs, ended): (&[Job], &[Ended]),
    since: &dyn Fn(Instant) -> String,
) -> Option<Act> {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let mut asked = None;
    egui::ScrollArea::vertical()
        .id_salt("running")
        .auto_shrink([false, true])
        .show(ui, |ui| {
            ui.spacing_mut().item_spacing.y = 8.0;
            // A page's title (obf-1121).
            ui.heading(RichText::new(t.running_title()).color(text));
            if jobs.is_empty() {
                ui.label(RichText::new(t.running_none()).color(weak));
            }
            // The first row offering Pause or Resume carries its tip
            // (obf-1325).
            let pause_first = jobs
                .iter()
                .position(|job| job.pausable && job.abort == Abort::Offered);
            for (index, job) in jobs.iter().enumerate() {
                card(ui, tones, |ui| {
                    ui.label(RichText::new(&job.what).strong());
                    if let Some(far) = &job.far {
                        ui.label(RichText::new(far).color(text));
                    }
                    if let Some(at) = job.since {
                        ui.label(RichText::new(since(at)).color(weak));
                    }
                    if job.paused && job.abort == Abort::Offered {
                        ui.label(RichText::new(t.jobs_paused()).color(weak));
                    }
                    if let Some(does) = &job.abort_does
                        && job.abort == Abort::Offered
                    {
                        ui.label(RichText::new(does).color(weak));
                    }
                    match job.abort {
                        Abort::Offered => {
                            ui.horizontal(|ui| {
                                if job.pausable {
                                    let ((icon, label), act) = if job.paused {
                                        (
                                            (icons::PLAY_CIRCLE_OUTLINE, t.jobs_resume()),
                                            Act::Resume(job.id.clone()),
                                        )
                                    } else {
                                        ((icons::PAUSE, t.jobs_pause()), Act::Pause(job.id.clone()))
                                    };
                                    let button = crate::alt_keys::button(ui, icon, label, text);
                                    if pause_first == Some(index) {
                                        crate::spotlight::anchor(ui, "running-pause", button.rect);
                                    }
                                    if button.clicked() {
                                        asked = Some(act);
                                    }
                                }
                                if crate::alt_keys::button(ui, icons::STOP, t.running_abort(), text)
                                    .clicked()
                                {
                                    asked = Some(Act::Abort(job.id.clone()));
                                }
                            });
                        }
                        Abort::Stopping => {
                            ui.label(RichText::new(t.running_stopping()).color(weak));
                        }
                        Abort::Pausing => {
                            ui.label(RichText::new(t.jobs_pausing()).color(weak));
                        }
                        Abort::No => {}
                    }
                });
            }
            if ended.is_empty() {
                return;
            }
            ui.add_space(8.0);
            ui.label(RichText::new(t.running_stopped()).strong());
            for job in ended {
                card(ui, tones, |ui| {
                    ui.label(RichText::new(&job.what).strong());
                    ui.label(RichText::new(&job.said).color(text));
                });
            }
        });
    asked
}

/// Who the sync with `id` is with, for its row on the page Running
/// (obf-1324): a paired Device by its name; the shared folder by each
/// Shared Area whose people changes travel with by the folder, and those
/// people, "Family: Anna, Ben", or by its own name without any.
pub fn sync_counterpart(t: &L10n, store: &Store, id: &str) -> oldbrainfix_core::Result<String> {
    if id != FOLDER {
        return Ok(store
            .paired_device(id)?
            .map_or_else(|| t.running_sync().to_string(), |device| device.name));
    }
    let me = store.device_id()?;
    let mut rows = Vec::new();
    for area in Places::new(store).areas()? {
        let Some(grants) = store.grants_of(&area.id)? else {
            continue;
        };
        let own = grants.person_of(&me).map(str::to_string);
        let mut people = Vec::new();
        for person in store.people(&area.id)? {
            if own.as_deref() == Some(person.id.as_str())
                || store.transport_with(&person.id)? != Some(Transport::Folder)
            {
                continue;
            }
            let shown = store.person_shown(&person.id)?;
            people.push(display_name(t, &shown.name).to_string());
        }
        if !people.is_empty() {
            rows.push(format!("{}: {}", area_name(t, &area), people.join(", ")));
        }
    }
    Ok(if rows.is_empty() {
        t.folder_title().to_string()
    } else {
        rows.join(" · ")
    })
}

/// One row of the page, as a card.
fn card(ui: &mut Ui, tones: Tones, add: impl FnOnce(&mut Ui)) {
    Frame::NONE
        .fill(tones.card)
        .corner_radius(theme::CARD_RADIUS)
        .inner_margin(Margin::same(12))
        .show(ui, |ui| {
            ui.set_width(ui.available_width());
            ui.spacing_mut().item_spacing.y = 4.0;
            add(ui);
        });
}

#[cfg(test)]
mod tests;
