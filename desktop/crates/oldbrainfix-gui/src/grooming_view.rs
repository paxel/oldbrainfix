//! The place Grooming on the desktop (obf-1209, ADR 0067), as the
//! phone's: it searches only while it shows, never in the background.
//! With the Import's opener ([`crate::folder_import::ImportStore`]) the
//! search runs on a thread of its own with a connection of its own to
//! the window's database, so the window stays usable and shows
//! "Searching…"; without one it runs at once. Leaving the place stops it
//! and forgets what it found. Each group shows its Notes with their
//! places, what Do it does, Do it and Later; Later hides it until the
//! place is shown again. Older versions and Notes of one subject
//! (obf-1210) show as duplicates do, Do it merging them into one. Two
//! Areas, or two Topics of one Area, of one name (obf-1221) show what
//! each holds instead of Notes; Do it merges the second into the first,
//! Turn round swaps the two, and Rename names one anew. The empty Areas
//! and Topics (obf-1250) show a row each with a box, all ticked at first;
//! a click on a row's name shows the place, and Do it deletes the ticked
//! ones once asked, greyed while none is. A kind of group the core adds gets its
//! words in the window ([`GroupShown`]); this page draws every kind
//! alike.

use std::collections::{HashMap, HashSet};
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{Receiver, TryRecvError};

use egui::{Color32, Id, RichText, Role, Sense, Ui, WidgetInfo};
use oldbrainfix_core::places::name_key;
use oldbrainfix_core::{
    Day, DeviceSettings, Grooming, GroomingGroup, GroomingSection, Notes, Places, SameName, Store,
    WallClock,
};

use crate::app::{Wall, agenda_card, list_scroll};
use crate::design;
use crate::folder_import::ImportStore;
use crate::icons;
use crate::l10n::L10n;
use crate::schedule_text::month_short;
use crate::spotlight;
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

/// What a place of one name holds (obf-1221), and whether this Device
/// may rename it.
#[derive(Debug, Clone, Copy, Default)]
pub struct Holds {
    pub notes: usize,
    pub topics: usize,
    pub renamable: bool,
}

/// The place Grooming's search and what it found, while it shows.
#[derive(Default)]
pub struct GroomingPlace {
    state: State,
    /// Whether a group was put off with Later since it was shown: with
    /// none left, it is not "Nothing to tidy up.".
    put_off: bool,
    /// What each place of one name holds, by its id, read from the
    /// window's store once the groups are there and after each change
    /// ([`GroomingPlace::settle`]), never per frame.
    holds: HashMap<String, Holds>,
    /// The keys of the groups of places of one name turned round: the
    /// one kept is merged into the other.
    turned: HashSet<String>,
    /// The empty places (obf-1250) whose box was unticked: Do it keeps
    /// them.
    unticked: HashSet<String>,
    /// The sections ticked on this Device as the last search read them
    /// (obf-1271), shown as chips at the top.
    pub sections: HashSet<GroomingSection>,
    /// The key of the group the page goes to the top of once, after Do
    /// it or Later took the one before it (obf-1273).
    go_to: std::cell::RefCell<Option<String>>,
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

    /// Searches on the window's own `store`, at once, and reads what the
    /// places of one name hold there.
    pub fn search_now(&mut self, store: &Store, wall: &WallClock) -> oldbrainfix_core::Result<()> {
        self.state = State::Idle;
        let found = search(store, wall, &|| false);
        self.found(found);
        let settled = self.settle(store);
        if settled.is_err() {
            self.state = State::Failed;
        }
        settled
    }

    /// Takes the search's answer in once it is there; whether it came.
    /// What the places of one name hold is then read from `store`, the
    /// window's.
    pub fn arrived(&mut self, store: &Store) -> oldbrainfix_core::Result<bool> {
        if !self.answered() {
            return Ok(false);
        }
        if let Err(e) = self.settle(store) {
            // Nothing is offered on a half read; it is not "nothing found".
            self.state = State::Failed;
            return Err(e);
        }
        Ok(true)
    }

    fn answered(&mut self) -> bool {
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
        let taken = groups.remove(at);
        // The page goes to the next group, or the last when it was last
        // (obf-1273).
        *self.go_to.borrow_mut() = groups.get(at).or(groups.last()).map(group_key);
        Some(taken)
    }

    /// The Person `gone` was joined into the Person `keep` (obf-1282): it
    /// leaves the groups of Persons that are one, which show the Person
    /// kept as `store` holds it now, and a group left with one Person
    /// goes, the page going to the next. As the phone's `_join`.
    pub fn joined(
        &mut self,
        store: &Store,
        keep: &str,
        gone: &str,
    ) -> oldbrainfix_core::Result<()> {
        let kept = Notes::new(store).by_id(keep)?;
        let State::Found(groups) = &mut self.state else {
            return Ok(());
        };
        for group in groups.iter_mut() {
            if let GroomingGroup::SamePerson(p) = group {
                p.notes.retain(|n| n.id != gone);
                if let (Some(kept), Some(slot)) = (&kept, p.notes.iter_mut().find(|n| n.id == keep))
                {
                    *slot = kept.clone();
                }
            }
        }
        let done = groups
            .iter()
            .find(|g| matches!(g, GroomingGroup::SamePerson(p) if p.notes.len() < 2))
            .map(group_key);
        if let Some(key) = done {
            self.take(&key);
        }
        Ok(())
    }

    /// The key of the group the page goes to the top of, once: taken by
    /// the frame that shows it (obf-1273).
    pub fn take_go_to(&self) -> Option<String> {
        self.go_to.borrow_mut().take()
    }

    /// The group `key` names among those shown; `None` where none is.
    pub fn group(&self, key: &str) -> Option<&GroomingGroup> {
        self.groups().iter().find(|g| group_key(g) == key)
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
        self.holds.clear();
        self.turned.clear();
        self.unticked.clear();
    }

    /// The groups of places of one name in `store` that no longer clash,
    /// as one was merged, renamed or deleted, go; what the others hold
    /// is read anew. An empty place gone meanwhile (obf-1250), as one
    /// merged, leaves its row, and the group goes with its last. As the
    /// phone's `_settle`. Read wrong, what shows stays as it was.
    pub fn settle(&mut self, store: &Store) -> oldbrainfix_core::Result<()> {
        let State::Found(groups) = &self.state else {
            return Ok(());
        };
        let places = Places::new(store);
        let mut gone = Vec::new();
        for (at, group) in groups.iter().enumerate() {
            if let GroomingGroup::SameName(s) = group
                && !clashes(&places, s)?
            {
                gone.push(at);
            }
        }
        let mut vanished = HashSet::new();
        for group in groups {
            let GroomingGroup::EmptyPlaces { places: ids } = group else {
                continue;
            };
            for id in ids {
                if places.area_by_id(id)?.is_none() && places.topic_by_id(id)?.is_none() {
                    vanished.insert(id.clone());
                }
            }
        }
        let notes = Notes::new(store);
        let mut holds = HashMap::new();
        for (at, group) in groups.iter().enumerate() {
            if gone.contains(&at) {
                continue;
            }
            let GroomingGroup::SameName(s) = group else {
                continue;
            };
            for id in [&s.keep, &s.other] {
                let area = match places.topic_by_id(id)? {
                    Some(topic) => topic.area_id,
                    None => id.clone(),
                };
                let topics = if s.area_id.is_none() {
                    places.topics(id)?.len()
                } else {
                    0
                };
                let held = Holds {
                    notes: notes.count_inside(id)?,
                    topics,
                    renamable: !store.is_legacy_space()? && store.may_manage(Some(&area))?,
                };
                holds.insert(id.clone(), held);
            }
        }
        if let State::Found(groups) = &mut self.state {
            let mut at: usize = 0;
            groups.retain(|_| {
                at = at.saturating_add(1);
                !gone.contains(&at.saturating_sub(1))
            });
            for group in groups.iter_mut() {
                if let GroomingGroup::EmptyPlaces { places: ids } = group {
                    ids.retain(|id| !vanished.contains(id));
                }
            }
            groups.retain(
                |g| !matches!(g, GroomingGroup::EmptyPlaces { places } if places.is_empty()),
            );
        }
        self.holds = holds;
        Ok(())
    }

    /// What the place of one name `id` holds, as last read.
    pub fn holds(&self, id: &str) -> Holds {
        self.holds.get(id).copied().unwrap_or_default()
    }

    /// Turn round: the group `key` names merges the other way, or back.
    pub fn turn(&mut self, key: &str) {
        if !self.turned.remove(key) {
            self.turned.insert(key.to_string());
        }
    }

    /// Ticks the box of the empty place `id`, or unticks it.
    pub fn tick(&mut self, id: &str) {
        if !self.unticked.remove(id) {
            self.unticked.insert(id.to_string());
        }
    }

    /// Whether the box of the empty place `id` is ticked: each is at
    /// first.
    pub fn ticked(&self, id: &str) -> bool {
        !self.unticked.contains(id)
    }

    /// The two places of one name of `same` as shown: the one merged
    /// into first, the one merged second.
    pub fn pair<'s>(&self, same: &'s SameName) -> (&'s str, &'s str) {
        if self.turned.contains(&same_key(same)) {
            (&same.other, &same.keep)
        } else {
            (&same.keep, &same.other)
        }
    }
}

/// Whether the two places of `same` still have one name: both there, two
/// Areas or two Topics of its Area.
fn clashes(places: &Places<'_>, same: &SameName) -> oldbrainfix_core::Result<bool> {
    let key = |id: &str| -> oldbrainfix_core::Result<Option<String>> {
        if same.area_id.is_none() {
            return Ok(places.area_by_id(id)?.map(|a| name_key(&a.name)));
        }
        Ok(places
            .topic_by_id(id)?
            .filter(|t| Some(&t.area_id) == same.area_id.as_ref())
            .map(|t| name_key(&t.name)))
    };
    let kept = key(&same.keep)?;
    Ok(kept.is_some() && kept == key(&same.other)?)
}

/// Whether Turn round is offered on `same`: never where a help Area is
/// kept, as merging it away would delete the app's own Area, which What's
/// new brings back.
pub fn may_turn(same: &SameName) -> bool {
    // The help Areas' ids all start as the one of nobody does.
    let help = oldbrainfix_core::help_notes::area_id("");
    same.mergeable && !same.keep.starts_with(&help)
}

/// Searches `store` for the groups of the sections ticked on this
/// Device (obf-1271); the desktop has no Area Locks, so no Area is
/// closed or locked.
fn search(store: &Store, wall: &WallClock, stop: &dyn Fn() -> bool) -> Found {
    let none = HashSet::new();
    let shown = DeviceSettings::new(store)
        .grooming_sections()
        .map_err(|e| e.to_string())?;
    Grooming::new(store)
        .search_in(wall, &none, &none, &shown, stop)
        .map_err(|e| e.to_string())
}

/// What names the group `group` among those shown: the Note a group of
/// duplicates, of older versions or of one subject keeps, the kind of
/// junk, the import Area; the empty places, one group at most, by their
/// kind alone.
pub fn group_key(group: &GroomingGroup) -> String {
    match group {
        GroomingGroup::Duplicates(d) => format!("duplicates:{}", d.keep),
        GroomingGroup::Junk(j) => format!("junk:{}", j.kind.name()),
        GroomingGroup::ImportArea(a) => format!("importArea:{}", a.area_id),
        GroomingGroup::OlderVersions(v) => format!("olderVersions:{}", v.keep),
        GroomingGroup::OneSubject(o) => format!("oneSubject:{}", o.keep),
        GroomingGroup::SamePerson(p) => format!("samePerson:{}", p.keep),
        GroomingGroup::SameName(s) => same_key(s),
        GroomingGroup::EmptyPlaces { .. } => "emptyPlaces".to_string(),
    }
}

/// What names a group of places of one name: the two as found, turned
/// round or not.
fn same_key(same: &SameName) -> String {
    format!("sameName:{}:{}", same.keep, same.other)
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
    pub icon: Option<(icons::Symbol, Color32)>,
}

/// An empty place (obf-1250) as its row shows it: an Area by its mark
/// and name, with `under` saying when its Topics go with it; a Topic
/// named with its Area, as Favourites names it; and whether its box is
/// ticked.
pub struct PlaceShown {
    pub id: String,
    pub name: String,
    pub under: Option<String>,
    pub icon: Option<(icons::Symbol, Color32)>,
    pub ticked: bool,
}

/// A group as it shows: what names it, what Do it does, and its Notes.
pub struct GroupShown {
    pub key: String,
    pub proposal: String,
    /// The tip its first line carries, by its anchor's name.
    pub spot: Option<&'static str>,
    /// Under the proposal: for places of one name (obf-1221), what Do it
    /// does or that they cannot be merged, then what each holds.
    pub lines: Vec<String>,
    pub notes: Vec<NoteShown>,
    /// The empty places' rows (obf-1250), each with its box.
    pub places: Vec<PlaceShown>,
    /// Whether it has Do it: not for places of one name that may not be
    /// merged.
    pub do_it: bool,
    /// Whether Do it may be clicked now: greyed while no box is ticked.
    pub may_do: bool,
    /// Whether it has Turn round.
    pub turn: bool,
    /// Rename's words and the place it renames, where it has Rename.
    pub rename: Option<(String, String)>,
}

impl GroupShown {
    /// The rest of a group of Notes: no lines, Do it and Later only.
    pub fn doable() -> Self {
        GroupShown {
            key: String::new(),
            proposal: String::new(),
            spot: None,
            lines: Vec::new(),
            notes: Vec::new(),
            places: Vec::new(),
            do_it: true,
            may_do: true,
            turn: false,
            rename: None,
        }
    }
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
    /// Swaps the two places of one name of the group with this key.
    Turn(String),
    /// Renames the Area or Topic with this id.
    Rename(String),
    /// Ticks or unticks the box of the empty place with this id.
    Tick(String),
    /// Shows the Area or Topic with this id.
    OpenPlace(String),
    /// Deletes the ticked empty places of the group with this key, once
    /// the question asked by its Do it is answered Delete (obf-1250).
    Delete(String),
    /// Ticks (`true`) or unticks a section at the top (obf-1271): kept
    /// on this Device, and the place searches again.
    Section(GroomingSection, bool),
}

/// The place Grooming: its heading, the sections as chips, those of
/// `sections` ticked (obf-1271), then "Searching…", the groups, or
/// "Nothing to tidy up.", which it does not say while groups were put
/// off with Later.
pub fn page(
    ui: &mut Ui,
    t: &L10n,
    tones: Tones,
    shown: &GroomingShown,
    sections: &HashSet<GroomingSection>,
    go_to: Option<&str>,
    asked: &mut Vec<GroomingAsked>,
) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    ui.horizontal(|ui| {
        icons::show(ui, icons::GROOMING, 22.0, text);
        ui.heading(RichText::new(t.desk_grooming_title()).color(text));
    });
    ui.add_space(8.0);
    crate::pictograms::wrapped(ui, |ui| {
        ui.spacing_mut().item_spacing = egui::vec2(8.0, 8.0);
        for section in GroomingSection::ALL {
            let on = sections.contains(&section);
            if design::chip(ui, on, &t.grooming_section(section.name())).clicked() {
                asked.push(GroomingAsked::Section(section, !on));
            }
        }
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
            let top = ui.cursor().min;
            agenda_card(ui, tones, None, |ui| group_card(ui, t, group, asked));
            // After Do it or Later, the next group's top at the page's
            // top, at once (obf-1273).
            if go_to == Some(group.key.as_str()) {
                let width = ui.available_width();
                ui.scroll_to_rect_animation(
                    egui::Rect::from_min_size(top, egui::vec2(width, 1.0)),
                    Some(egui::Align::TOP),
                    egui::style::ScrollAnimation::none(),
                );
            }
        }
    });
}

/// One group on its card: what Do it does, its lines, its Notes or
/// places, then Later, Rename, Turn round and Do it, those it has.
fn group_card(ui: &mut Ui, t: &L10n, group: &GroupShown, asked: &mut Vec<GroomingAsked>) {
    let text = ui.visuals().text_color();
    ui.add_space(4.0);
    let first = ui.label(
        RichText::new(&group.proposal)
            .size(theme::content(ui, 16.0))
            .color(text),
    );
    if let Some(spot) = group.spot {
        spotlight::anchor(ui, spot, first.rect);
    }
    for line in &group.lines {
        ui.add_space(2.0);
        ui.label(
            RichText::new(line)
                .size(theme::content(ui, 14.0))
                .color(text),
        );
    }
    for note in &group.notes {
        ui.add_space(4.0);
        note_row(ui, note, asked);
    }
    for place in &group.places {
        ui.add_space(4.0);
        place_row(ui, place, asked);
    }
    ui.add_space(6.0);
    // As the phone's: Later, Rename and Turn round text buttons, Do it
    // outlined after them; without Do it, Rename is the outlined one.
    ui.horizontal(|ui| {
        if design::text_button(ui, icons::LATER, t.desk_grooming_later()).clicked() {
            asked.push(GroomingAsked::Later(group.key.clone()));
        }
        if let Some((words, id)) = &group.rename {
            ui.add_space(8.0);
            let renamed = if group.do_it {
                design::text_button(ui, icons::EDIT, words)
            } else {
                crate::alt_keys::button(ui, icons::EDIT, words, text)
            };
            if renamed.clicked() {
                asked.push(GroomingAsked::Rename(id.clone()));
            }
        }
        if group.turn {
            ui.add_space(8.0);
            if design::text_button(ui, icons::TURN_ROUND, t.grooming_same_turn()).clicked() {
                asked.push(GroomingAsked::Turn(group.key.clone()));
            }
        }
        if group.do_it {
            ui.add_space(8.0);
            let words = t.desk_grooming_do_it();
            let doit = egui::Button::new(RichText::new(words).color(text));
            if crate::alt_keys::add_enabled(ui, group.may_do, doit, icons::CHECK, words, text)
                .clicked()
            {
                asked.push(GroomingAsked::DoIt(group.key.clone()));
            }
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
        match &note.icon {
            Some((icon, colour)) => icons::show_symbol(ui, icon, 18.0, *colour),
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

/// An empty place of a group (obf-1250): its box, which alone ticks it,
/// then its mark and name with what goes with it under it; a click on
/// the name shows the place.
fn place_row(ui: &mut Ui, place: &PlaceShown, asked: &mut Vec<GroomingAsked>) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    ui.horizontal(|ui| {
        let mut ticked = place.ticked;
        let tick = ui.add(egui::Checkbox::without_text(&mut ticked));
        // Named for a screen reader, as the box has no words of its own.
        tick.widget_info(|| WidgetInfo::selected(Role::CheckBox, true, ticked, &place.name));
        if tick.clicked() {
            asked.push(GroomingAsked::Tick(place.id.clone()));
        }
        // Only the name opens it, never the box beside it.
        let line = ui.horizontal(|ui| {
            match &place.icon {
                Some((icon, colour)) => icons::show_symbol(ui, icon, 18.0, *colour),
                None => {
                    ui.add_space(18.0);
                }
            }
            ui.vertical(|ui| {
                let name = RichText::new(&place.name)
                    .size(theme::content(ui, 15.0))
                    .color(text);
                ui.add(egui::Label::new(name).truncate());
                if let Some(under) = &place.under {
                    ui.label(RichText::new(under).small().color(weak));
                }
            });
        });
        let open = ui
            .interact(
                line.response.rect,
                Id::unique(("grooming place", &place.id)),
                Sense::click(),
            )
            .on_hover_cursor(egui::CursorIcon::PointingHand);
        open.widget_info(|| WidgetInfo::labeled(Role::Button, true, &place.name));
        if open.clicked() {
            asked.push(GroomingAsked::OpenPlace(place.id.clone()));
        }
    });
}
