//! The place Grooming on the desktop (obf-1209, ADR 0067), as the
//! phone's: it searches only while it shows, never in the background.
//! With the Import's opener ([`crate::folder_import::ImportStore`]) the
//! search runs on a thread of its own with a connection of its own to
//! the window's database, so the window stays usable and shows
//! "Searching…"; without one it runs at once. Leaving the place stops it
//! and forgets what it found. Each group shows its Notes with their
//! places, what Do it does, Do it and Later; Later hides it until the
//! place is shown again. Older versions and Notes of one subject
//! (obf-1210) show as duplicates do, Do it merging them into one. A kind of group the core adds gets its words in
//! the window ([`GroupShown`]); this page draws every kind alike.

use std::collections::HashSet;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{Receiver, TryRecvError};

use egui::{Color32, Id, RichText, Role, Sense, Ui, WidgetInfo};
use oldbrainfix_core::{Day, Grooming, GroomingGroup, Store, WallClock};

use crate::app::{Wall, agenda_card, list_scroll};
use crate::design;
use crate::folder_import::ImportStore;
use crate::icons;
use crate::l10n::L10n;
use crate::schedule_text::month_short;
use crate::theme::{self, Tones};

/// What a search ended with: its groups, `None` once it was stopped, or
/// what went wrong.
type Found = Result<Option<Vec<GroomingGroup>>, String>;

/// A search running beside the window, until it answers. Dropped, it
/// tells its thread to stop.
struct Running {
    answer: Receiver<Found>,
    stop: Arc<AtomicBool>,
}

impl Drop for Running {
    fn drop(&mut self) {
        self.stop.store(true, Ordering::SeqCst);
    }
}

/// Where the place Grooming is.
#[derive(Default)]
enum State {
    /// Not searched since it was shown.
    #[default]
    Idle,
    Searching(Running),
    /// The groups found, without those done or put off with Later.
    Found(Vec<GroomingGroup>),
    /// The search broke off; nothing is offered.
    Failed,
}

/// The place Grooming's search and what it found, while it shows.
#[derive(Default)]
pub struct GroomingPlace {
    state: State,
    /// Whether a group was put off with Later since it was shown: with
    /// none left, it is not "Nothing to tidy up.".
    put_off: bool,
}

impl GroomingPlace {
    /// Whether it wants a search: shown and not searched yet.
    pub fn idle(&self) -> bool {
        matches!(self.state, State::Idle)
    }

    /// Searches on a thread of its own, on the store `open` hands it
    /// there, the days being those of `wall`.
    pub fn start(&mut self, open: ImportStore, wall: Wall) {
        let stop = Arc::new(AtomicBool::new(false));
        let asked = Arc::clone(&stop);
        let (sent, answer) = std::sync::mpsc::channel();
        let spawned = std::thread::Builder::new()
            .name("grooming".to_string())
            .spawn(move || {
                let store = open();
                let stopped = || asked.load(Ordering::SeqCst);
                let found = search(&store, &*wall, &stopped);
                // A place left meanwhile is nobody's problem.
                drop(sent.send(found));
            });
        self.state = match spawned {
            Ok(_) => State::Searching(Running { answer, stop }),
            Err(_) => State::Failed,
        };
    }

    /// Searches on the window's own `store`, at once.
    pub fn search_now(&mut self, store: &Store, wall: &WallClock) {
        self.state = State::Idle;
        let found = search(store, wall, &|| false);
        self.found(found);
    }

    /// Takes the search's answer in once it is there; whether it came.
    pub fn arrived(&mut self) -> bool {
        let State::Searching(running) = &self.state else {
            return false;
        };
        let found = match running.answer.try_recv() {
            Ok(found) => found,
            Err(TryRecvError::Empty) => return false,
            Err(TryRecvError::Disconnected) => Err("the search broke off".to_string()),
        };
        self.found(found);
        true
    }

    fn found(&mut self, found: Found) {
        self.state = match found {
            Ok(Some(groups)) => State::Found(groups),
            // Stopped: only leaving stops it, which forgot it already.
            Ok(None) => State::Idle,
            Err(_) => State::Failed,
        };
    }

    /// Whether its search runs.
    pub fn searching(&self) -> bool {
        matches!(self.state, State::Searching(_))
    }

    /// Whether its search broke off.
    pub fn failed(&self) -> bool {
        matches!(self.state, State::Failed)
    }

    /// The groups it shows, in the order the search gave them.
    pub fn groups(&self) -> &[GroomingGroup] {
        match &self.state {
            State::Found(groups) => groups,
            _ => &[],
        }
    }

    /// Takes the group `key` names out of those shown, for Do it or
    /// Later; `None` where none is.
    pub fn take(&mut self, key: &str) -> Option<GroomingGroup> {
        let State::Found(groups) = &mut self.state else {
            return None;
        };
        let at = groups.iter().position(|g| group_key(g) == key)?;
        Some(groups.remove(at))
    }

    /// Later: hides the group `key` names until the place shows again.
    pub fn put_off(&mut self, key: &str) {
        if self.take(key).is_some() {
            self.put_off = true;
        }
    }

    /// Whether a group was put off with Later since it was shown.
    pub fn any_put_off(&self) -> bool {
        self.put_off
    }

    /// The place is left: a search running stops, and what it found is
    /// forgotten; shown again, it searches anew.
    pub fn leave(&mut self) {
        self.state = State::Idle;
        self.put_off = false;
    }
}

/// Searches `store` for the groups; the desktop has no Area Locks, so
/// no Area is closed or locked.
fn search(store: &Store, wall: &WallClock, stop: &dyn Fn() -> bool) -> Found {
    let none = HashSet::new();
    // Places of one name (obf-1221) wait for the view that offers them.
    let shown = |groups: Vec<GroomingGroup>| -> Vec<GroomingGroup> {
        groups
            .into_iter()
            .filter(|g| !matches!(g, GroomingGroup::SameName(_)))
            .collect()
    };
    Grooming::new(store)
        .search(wall, &none, &none, stop)
        .map(|found| found.map(shown))
        .map_err(|e| e.to_string())
}

/// What names the group `group` among those shown: the Note a group of
/// duplicates, of older versions or of one subject keeps, the kind of
/// junk, the import Area.
pub fn group_key(group: &GroomingGroup) -> String {
    match group {
        GroomingGroup::Duplicates(d) => format!("duplicates:{}", d.keep),
        GroomingGroup::Junk(j) => format!("junk:{}", j.kind.name()),
        GroomingGroup::ImportArea(a) => format!("importArea:{}", a.area_id),
        GroomingGroup::OlderVersions(v) => format!("olderVersions:{}", v.keep),
        GroomingGroup::OneSubject(o) => format!("oneSubject:{}", o.keep),
        GroomingGroup::SameName(s) => format!("sameName:{}:{}", s.keep, s.other),
    }
}

/// The day an import Area was made, as a group names it: "3 Nov" or
/// "3. Nov.", with its year where that is not `today`'s.
pub fn since_text(t: &L10n, since: Day, today: Day) -> String {
    let month = month_short(t, since.month);
    let day = match t.locale() {
        "de" => format!("{}. {month}", since.day),
        _ => format!("{} {month}", since.day),
    };
    if since.year == today.year {
        day
    } else {
        format!("{day} {}", since.year)
    }
}

/// A Note of a group as it shows: its first line, where it is filed and
/// when it was captured, the Area's icon in its colour.
pub struct NoteShown {
    pub id: String,
    pub title: String,
    pub under: String,
    pub icon: Option<(char, Color32)>,
}

/// A group as it shows: what names it, what Do it does, and its Notes.
pub struct GroupShown {
    pub key: String,
    pub proposal: String,
    pub notes: Vec<NoteShown>,
}

/// What the page shows under its heading.
pub enum GroomingShown {
    Searching,
    Failed,
    /// The groups, and whether one was put off with Later.
    Groups(Vec<GroupShown>, bool),
}

/// What the user asked of the place Grooming.
#[derive(Debug, Clone, PartialEq)]
pub enum GroomingAsked {
    /// Opens the Note with this id in the Note dialog.
    Open(String),
    /// Does what the group with this key proposes.
    DoIt(String),
    /// Hides the group with this key until the place shows again.
    Later(String),
}

/// The place Grooming: its heading, then "Searching…", the groups, or
/// "Nothing to tidy up.", which it does not say while groups were put
/// off with Later.
pub fn page(
    ui: &mut Ui,
    t: &L10n,
    tones: Tones,
    shown: &GroomingShown,
    asked: &mut Vec<GroomingAsked>,
) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    ui.horizontal(|ui| {
        icons::show(ui, icons::GROOMING, 22.0, text);
        ui.heading(RichText::new(t.desk_grooming_title()).color(text));
    });
    ui.add_space(8.0);
    let groups = match shown {
        GroomingShown::Searching => {
            ui.horizontal(|ui| {
                ui.add(egui::Spinner::new().size(16.0));
                ui.label(RichText::new(t.desk_grooming_searching()).color(weak));
            });
            return;
        }
        GroomingShown::Failed => {
            ui.label(RichText::new(t.desk_grooming_failed()).color(weak));
            return;
        }
        GroomingShown::Groups(groups, put_off) if groups.is_empty() => {
            let said = if *put_off {
                t.desk_grooming_put_off()
            } else {
                t.desk_grooming_nothing()
            };
            ui.label(RichText::new(said).color(weak));
            return;
        }
        GroomingShown::Groups(groups, _) => groups,
    };
    list_scroll(ui, "grooming", |ui| {
        // Room for the emboss around every card.
        ui.spacing_mut().item_spacing.y = 12.0;
        ui.add_space(4.0);
        for group in groups {
            agenda_card(ui, tones, None, |ui| group_card(ui, t, group, asked));
        }
    });
}

/// One group on its card: what Do it does, its Notes, Do it and Later.
fn group_card(ui: &mut Ui, t: &L10n, group: &GroupShown, asked: &mut Vec<GroomingAsked>) {
    let text = ui.visuals().text_color();
    ui.add_space(4.0);
    ui.label(
        RichText::new(&group.proposal)
            .size(theme::content(ui, 16.0))
            .color(text),
    );
    for note in &group.notes {
        ui.add_space(4.0);
        note_row(ui, note, asked);
    }
    ui.add_space(6.0);
    // As the phone's: Later a text button, Do it outlined after it.
    ui.horizontal(|ui| {
        if design::text_button(ui, icons::LATER, t.desk_grooming_later()).clicked() {
            asked.push(GroomingAsked::Later(group.key.clone()));
        }
        ui.add_space(8.0);
        let doit = RichText::new(t.desk_grooming_do_it()).color(text);
        if ui.button(doit).clicked() {
            asked.push(GroomingAsked::DoIt(group.key.clone()));
        }
    });
    ui.add_space(4.0);
}

/// A Note of a group: its Area's icon, its first line, and under it
/// where it is filed and when it was captured; a click opens it.
fn note_row(ui: &mut Ui, note: &NoteShown, asked: &mut Vec<GroomingAsked>) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let line = ui.horizontal(|ui| {
        match note.icon {
            Some((icon, colour)) => icons::show(ui, icon, 18.0, colour),
            None => {
                ui.add_space(18.0);
            }
        }
        ui.vertical(|ui| {
            let title = RichText::new(&note.title)
                .size(theme::content(ui, 15.0))
                .color(text);
            ui.add(egui::Label::new(title).truncate());
            ui.label(RichText::new(&note.under).small().color(weak));
        });
    });
    let open = ui
        .interact(
            line.response.rect,
            Id::unique(("grooming note", &note.id)),
            Sense::click(),
        )
        .on_hover_cursor(egui::CursorIcon::PointingHand);
    open.widget_info(|| WidgetInfo::labeled(Role::Button, true, &note.title));
    if open.clicked() {
        asked.push(GroomingAsked::Open(note.id.clone()));
    }
}
