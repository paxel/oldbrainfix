//! Grooming (obf-1209, ADR 0067), as the Dart core's `grooming.dart`:
//! finds exact duplicates, junk and the Notes left in an import Area,
//! only when asked, and does what a group proposes. It reads the user's
//! own Notes: those filed nowhere and those of an Area neither shared nor
//! closed; a Shared Area is everyone's in it and is left alone.

use std::collections::{BTreeMap, HashMap, HashSet};

use chrono::{DateTime, Utc};
use serde_json::{Value, json};

use crate::Result;
use crate::app_link::{self, AppLink, SCHEME};
use crate::backlinks::Backlinks;
use crate::checklists::{Checklists, keys as checklist_keys};
use crate::entry::dart_iso;
use crate::frogs::Frogs;
use crate::imports::keys as import_keys;
use crate::logins::{Login, Logins, keys as login_keys};
use crate::notes::{Note, Notes, keys as note_keys};
use crate::places::{Places, Stopping, keys as place_keys};
use crate::routines::{Routines, keys as routine_keys};
use crate::schedule::{Day, WallClock};
use crate::sessions::Sessions;
use crate::shopping_lists::{ShoppingList, ShoppingLists, keys as shopping_keys};
use crate::store::{Store, utf16_cmp};
use crate::tallies::Tallies;
use crate::text_format::{self, StoredText};

/// Why a Note is offered to the Trash as junk.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum JunkKind {
    /// It holds nothing: no text, recording, photo, file, Reminder or
    /// Line.
    Empty,
    /// A Checklist whose every Line is checked.
    AllChecked,
}

impl JunkKind {
    /// Every kind, in the order the groups come.
    pub const ALL: [JunkKind; 2] = [JunkKind::Empty, JunkKind::AllChecked];

    /// Its name, as the Dart core's enum names it.
    pub fn name(self) -> &'static str {
        match self {
            JunkKind::Empty => "empty",
            JunkKind::AllChecked => "allChecked",
        }
    }
}

/// Notes of the same content in different places: Do it keeps `keep`
/// and moves the others to the Trash ([`Grooming::keep_duplicate`]).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Duplicates {
    /// The Note Do it keeps: one in a locked Area first, then the oldest.
    pub keep: String,
    /// The Notes, the one kept first, the others oldest capture first.
    pub notes: Vec<Note>,
}

/// Notes of one `kind` of junk, oldest capture first: Do it moves them
/// all to the Trash ([`Grooming::trash_junk`]).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Junk {
    pub kind: JunkKind,
    pub notes: Vec<Note>,
}

/// An Area an Import made that still holds Notes: Do it opens it, and
/// nothing is moved by itself.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ImportArea {
    pub area_id: String,
    /// Its name as stored.
    pub name: String,
    /// How many Notes are filed directly in it.
    pub count: usize,
    /// When the Area was made.
    pub since: DateTime<Utc>,
}

/// What Grooming found: a group the place Grooming shows with the Notes
/// it is about, a proposal, Do it and Later. Each kind of finding is a
/// variant; obf-1210 adds its own beside these.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum GroomingGroup {
    Duplicates(Duplicates),
    Junk(Junk),
    ImportArea(ImportArea),
}

pub struct Grooming<'a> {
    store: &'a Store,
}

impl<'a> Grooming<'a> {
    pub fn new(store: &'a Store) -> Grooming<'a> {
        Grooming { store }
    }

    /// The groups found, in this order: the duplicates by the capture of
    /// the Note kept, oldest first; the junk, empty Notes before
    /// Checklists with every Line checked; the import Areas by when they
    /// were made. The Notes of an Area of `closed`, the locked Areas not
    /// open now, are left out; a Note in an Area of `locked`, the Areas
    /// with a lock, is the one a group of duplicates keeps first. Days
    /// are the days of `wall`. `stop` is asked between the Notes; once it
    /// says so, the search ends with `None`. Nothing is written. As the
    /// Dart core's `search`.
    pub fn search(
        &self,
        wall: &WallClock,
        closed: &HashSet<String>,
        locked: &HashSet<String>,
        stop: Stopping,
    ) -> Result<Option<Vec<GroomingGroup>>> {
        let mut read = Read::new(self.store, closed);
        let mut notes = Vec::new();
        for note in Notes::new(self.store).all()? {
            if read.takes_part(&note)? {
                notes.push(note);
            }
        }
        if stop() {
            return Ok(None);
        }
        let contents = read.contents(&notes, wall)?;
        let busy = read.busy()?;
        let mut junk: Vec<&Note> = Vec::new();
        let mut buckets: HashMap<&str, Vec<&Note>> = HashMap::new();
        for note in &notes {
            if stop() {
                return Ok(None);
            }
            let Some(content) = contents.get(&note.id) else {
                continue;
            };
            if content.junk(busy.contains(&note.id)).is_some() {
                junk.push(note);
            } else if !content.empty {
                buckets.entry(content.key.as_str()).or_default().push(note);
            }
        }
        let alike: Vec<Vec<&Note>> = buckets.into_values().filter(|b| b.len() > 1).collect();
        let mut asked: Vec<String> = junk.iter().map(|n| n.id.clone()).collect();
        asked.extend(alike.iter().flatten().map(|n| n.id.clone()));
        let sections = Notes::new(self.store).sections_of(&asked)?;
        let plain = |note: &Note| sections.get(&note.id).is_none_or(Vec::is_empty);

        let mut duplicates = Vec::new();
        for bucket in &alike {
            if stop() {
                return Ok(None);
            }
            let kept: Vec<&Note> = bucket.iter().copied().filter(|&n| plain(n)).collect();
            if kept.len() < 2 || diary(&kept, wall) {
                continue;
            }
            duplicates.push(group_of(&kept, &mut read, locked)?);
        }
        duplicates.sort_by(|a, b| match (a.notes.first(), b.notes.first()) {
            (Some(a), Some(b)) => by_capture(a, b),
            _ => std::cmp::Ordering::Equal,
        });

        let mut groups: Vec<GroomingGroup> = duplicates
            .into_iter()
            .map(GroomingGroup::Duplicates)
            .collect();
        for kind in JunkKind::ALL {
            let mut listed: Vec<Note> = Vec::new();
            for &note in &junk {
                let of = contents
                    .get(&note.id)
                    .and_then(|c| c.junk(busy.contains(&note.id)));
                if plain(note) && of == Some(kind) {
                    listed.push(note.clone());
                }
            }
            listed.sort_by(by_capture);
            if !listed.is_empty() {
                groups.push(GroomingGroup::Junk(Junk {
                    kind,
                    notes: listed,
                }));
            }
        }

        if stop() {
            return Ok(None);
        }
        for area in self.import_areas(&notes)? {
            groups.push(GroomingGroup::ImportArea(area));
        }
        Ok(Some(groups))
    }

    /// Does what the group `group` proposes: keeps its Note to keep and
    /// moves the others to the Trash, in one batch. First the Routines
    /// and Reminders of each Note moved away go to the one kept, which
    /// then leaves Unsorted as a Note that spawned one does, and every app
    /// link to a Note moved away, in the texts of the Notes and Sections
    /// this Device may change, is pointed at the one kept. Each Note is
    /// read again first: one no longer of the same content, given an
    /// Amend, moved into a Shared Area, in the trash or merged stays as it
    /// is, and nothing is done when the one to keep is no longer there.
    /// The ids of the Notes moved to the Trash, in the group's order. As
    /// the Dart core's `keepDuplicate`.
    pub fn keep_duplicate(&self, group: &Duplicates, wall: &WallClock) -> Result<Vec<String>> {
        let s = self.store;
        let notes = Notes::new(s);
        let none = HashSet::new();
        let mut read = Read::new(s, &none);
        let mut now = notes.by_ids(group.notes.iter().map(|n| n.id.as_str()))?;
        let Some(kept) = now.remove(&group.keep) else {
            return Ok(Vec::new());
        };
        if !read.takes_part(&kept)? {
            return Ok(Vec::new());
        }
        let mut others = Vec::new();
        for note in &group.notes {
            if note.id == kept.id {
                continue;
            }
            if let Some(other) = now.remove(&note.id)
                && read.takes_part(&other)?
            {
                others.push(other);
            }
        }
        let mut both = vec![kept.clone()];
        both.extend(others.iter().cloned());
        let contents = read.contents(&both, wall)?;
        let ids: Vec<String> = both.iter().map(|n| n.id.clone()).collect();
        let sections = notes.sections_of(&ids)?;
        let key = contents
            .get(&kept.id)
            .filter(|c| !c.empty)
            .map(|c| c.key.clone());
        let going: Vec<Note> = others
            .into_iter()
            .filter(|other| {
                key.is_some()
                    && contents.get(&other.id).map(|c| &c.key) == key.as_ref()
                    && sections.get(&other.id).is_none_or(Vec::is_empty)
            })
            .collect();
        if going.is_empty() {
            return Ok(Vec::new());
        }
        let gone: HashSet<String> = going.iter().map(|n| n.id.clone()).collect();
        let backlinks = Backlinks::new(s);
        let mut linking: Vec<String> = Vec::new();
        for id in &gone {
            for note in backlinks.to(id, &none)? {
                if !gone.contains(&note.id) && !linking.contains(&note.id) {
                    linking.push(note.id);
                }
            }
        }
        linking.sort_by(|a, b| utf16_cmp(a, b));
        let linking_sections = notes.sections_of(&linking)?;
        let routines = Routines::new(s);
        s.batch(|| {
            let mut moved = false;
            for note in &going {
                for routine in routines.of_note(&note.id)? {
                    s.append(&routine.id, routine_keys::NOTE, Some(&kept.id), None)?;
                    moved = true;
                }
            }
            if moved && !kept.spawned {
                let at = dart_iso(s.now());
                s.append(&kept.id, note_keys::SPAWNED, Some(&at), None)?;
            }
            for id in &linking {
                if s.may_change(id)? {
                    self.relink(id, &gone, &kept.id)?;
                }
                for section in linking_sections.get(id).map_or(&[][..], Vec::as_slice) {
                    if notes.may_edit_section(&section.id)? {
                        self.relink(&section.id, &gone, &kept.id)?;
                    }
                }
            }
            for note in &going {
                notes.trash(&note.id)?;
            }
            Ok(())
        })?;
        Ok(going.into_iter().map(|n| n.id).collect())
    }

    /// Does what the group `group` proposes: moves its Notes to the
    /// Trash, in one batch. Each is read again first: one that holds
    /// something now, got a Routine, Reminder, Frog or Amend, was moved
    /// into a Shared Area, is in the trash or merged stays as it is. The
    /// ids of the Notes moved to the Trash, in the group's order. As the
    /// Dart core's `trashJunk`.
    pub fn trash_junk(&self, group: &Junk, wall: &WallClock) -> Result<Vec<String>> {
        let s = self.store;
        let notes = Notes::new(s);
        let none = HashSet::new();
        let mut read = Read::new(s, &none);
        let mut now = notes.by_ids(group.notes.iter().map(|n| n.id.as_str()))?;
        let mut listed = Vec::new();
        for note in &group.notes {
            if let Some(held) = now.remove(&note.id)
                && read.takes_part(&held)?
            {
                listed.push(held);
            }
        }
        if listed.is_empty() {
            return Ok(Vec::new());
        }
        let contents = read.contents(&listed, wall)?;
        let ids: Vec<String> = listed.iter().map(|n| n.id.clone()).collect();
        let sections = notes.sections_of(&ids)?;
        let busy = read.busy()?;
        let going: Vec<String> = listed
            .into_iter()
            .filter(|n| {
                sections.get(&n.id).is_none_or(Vec::is_empty)
                    && contents
                        .get(&n.id)
                        .and_then(|c| c.junk(busy.contains(&n.id)))
                        == Some(group.kind)
            })
            .map(|n| n.id)
            .collect();
        if going.is_empty() {
            return Ok(going);
        }
        s.batch(|| {
            for id in &going {
                notes.trash(id)?;
            }
            Ok(())
        })?;
        Ok(going)
    }

    /// Points every app link to a Note of `from` in the text of the Note
    /// or Section `id` at `to`: only in a formatted text this version may
    /// change, as only there a link is one; nothing is written when none
    /// is found.
    fn relink(&self, id: &str, from: &HashSet<String>, to: &str) -> Result<()> {
        let s = self.store;
        let stored = StoredText::read(s.current(id, note_keys::TEXT)?.as_deref());
        if !stored.editable || stored.format != text_format::MARKDOWN {
            return Ok(());
        }
        let text = relinked(&stored.text, from, to);
        if text == stored.text {
            return Ok(());
        }
        let value = StoredText::of(&stored.format, &text, stored.version).encode();
        s.append(id, note_keys::TEXT, Some(&value), None).map(drop)
    }

    /// The import Areas among the places of `notes`: an Area a Note of an
    /// Import names as the Area that Import made, as one of the user's
    /// own Devices wrote it, that holds Notes filed directly in it, by
    /// when it was made, by id among equals.
    fn import_areas(&self, notes: &[Note]) -> Result<Vec<ImportArea>> {
        let s = self.store;
        let mut counts: HashMap<&str, usize> = HashMap::new();
        for note in notes {
            if let Some(place) = &note.place {
                *counts.entry(place.as_str()).or_default() += 1;
            }
        }
        let mut own = HashMap::new();
        let mut found = Vec::new();
        for area in Places::new(s).areas()? {
            let Some(&count) = counts.get(area.id.as_str()) else {
                continue;
            };
            let ever = s.ever_with(import_keys::IMPORT_AREA, &area.id)?;
            let logged =
                s.logged_fields_of(ever.iter().map(String::as_str), &[import_keys::IMPORT_AREA])?;
            let mut made = false;
            for entries in logged.values() {
                if s.latest_by_own(entries, import_keys::IMPORT_AREA, &mut own)?
                    .as_deref()
                    == Some(area.id.as_str())
                {
                    made = true;
                    break;
                }
            }
            if !made {
                continue;
            }
            let since = s
                .logged_history(&area.id)?
                .into_iter()
                .filter(|e| {
                    e.field == place_keys::TYPE && e.value.as_deref() == Some(place_keys::TYPE_AREA)
                })
                .map(|e| e.date_at)
                .min();
            let Some(since) = since else {
                continue;
            };
            found.push(ImportArea {
                area_id: area.id,
                name: area.name,
                count,
                since,
            });
        }
        found.sort_by(|a, b| {
            a.since
                .cmp(&b.since)
                .then_with(|| utf16_cmp(&a.area_id, &b.area_id))
        });
        Ok(found)
    }
}

/// `text` as Grooming compares it: `\r\n` and `\r` made `\n`, and the
/// blanks and control characters of ASCII at its ends gone. As the Dart
/// core's `Grooming.normal`.
pub fn normal(text: &str) -> String {
    text.replace("\r\n", "\n")
        .replace('\r', "\n")
        .trim_matches(|c: char| c <= ' ')
        .to_string()
}

/// `text` with every app link to a Note of `from` pointing at the Note
/// `to` instead, written as [`AppLink::url`] writes it: each run of
/// characters from the app's scheme, in any case of ASCII letters, up to
/// a blank, a control character or one of `"'()<>[]\|` and the backtick,
/// read by [`app_link::parse`]. Any other text stays as it is. As the
/// Dart core's `Grooming.relinked`.
pub fn relinked(text: &str, from: &HashSet<String>, to: &str) -> String {
    let lower = text.to_ascii_lowercase();
    let mut out = String::with_capacity(text.len());
    let mut at = 0;
    while let Some(found) = lower.get(at..).and_then(|rest| rest.find(SCHEME)) {
        let start = at + found;
        let end = text
            .get(start..)
            .and_then(|rest| rest.find(ends_link))
            .map_or(text.len(), |n| start + n);
        out.push_str(text.get(at..start).unwrap_or_default());
        let run = text.get(start..end).unwrap_or_default();
        match app_link::parse(run) {
            Some(AppLink::Note(id)) if from.contains(&id) => {
                out.push_str(&AppLink::Note(to.to_string()).url());
            }
            _ => out.push_str(run),
        }
        at = end;
    }
    out.push_str(text.get(at..).unwrap_or_default());
    out
}

/// Whether `c` ends a link's run for [`relinked`].
fn ends_link(c: char) -> bool {
    c <= ' '
        || matches!(
            c,
            '\u{7f}' | '"' | '\'' | '(' | ')' | '<' | '>' | '[' | '\\' | ']' | '`' | '|'
        )
}

/// Whether the Notes `bucket`, of the same content, are entries of a
/// diary rather than duplicates: two of them lie in one place, an Area, a
/// Topic or nowhere, and were captured on different days.
fn diary(bucket: &[&Note], wall: &WallClock) -> bool {
    let mut days: HashMap<&str, Day> = HashMap::new();
    for note in bucket {
        let day = Day::of(wall(note.captured));
        let place = note.place.as_deref().unwrap_or("");
        if *days.entry(place).or_insert(day) != day {
            return true;
        }
    }
    false
}

/// The group of the Notes `bucket`: the one to keep is one in an Area of
/// `locked` first, then the oldest, by id among equals.
fn group_of(
    bucket: &[&Note],
    read: &mut Read<'_, '_>,
    locked: &HashSet<String>,
) -> Result<Duplicates> {
    let mut ranked: Vec<(bool, &Note)> = Vec::new();
    for &note in bucket {
        let in_locked = read
            .area_of(note.place.as_deref())?
            .is_some_and(|area| locked.contains(&area));
        ranked.push((in_locked, note));
    }
    ranked.sort_by(|(a_locked, a), (b_locked, b)| {
        b_locked.cmp(a_locked).then_with(|| by_capture(a, b))
    });
    let keep = ranked
        .first()
        .map(|(_, note)| note.id.clone())
        .unwrap_or_default();
    let mut notes: Vec<Note> = Vec::new();
    let mut rest: Vec<Note> = Vec::new();
    for &note in bucket {
        if note.id == keep {
            notes.push(note.clone());
        } else {
            rest.push(note.clone());
        }
    }
    rest.sort_by(by_capture);
    notes.extend(rest);
    Ok(Duplicates { keep, notes })
}

/// Oldest capture first, by id among equals.
fn by_capture(a: &Note, b: &Note) -> std::cmp::Ordering {
    a.captured
        .cmp(&b.captured)
        .then_with(|| utf16_cmp(&a.id, &b.id))
}

/// What a search or a Do it reads of the store, each part once.
struct Read<'a, 'c> {
    store: &'a Store,
    /// The locked Areas not open now.
    closed: &'c HashSet<String>,
    places: Places<'a>,
    /// The Area of each place asked about: the place itself for an Area,
    /// its Area for a Topic.
    areas: HashMap<String, String>,
}

impl<'a, 'c> Read<'a, 'c> {
    fn new(store: &'a Store, closed: &'c HashSet<String>) -> Read<'a, 'c> {
        Read {
            store,
            closed,
            places: Places::new(store),
            areas: HashMap::new(),
        }
    }

    /// The Area `place` lies in, `None` for none.
    fn area_of(&mut self, place: Option<&str>) -> Result<Option<String>> {
        let Some(place) = place else {
            return Ok(None);
        };
        if let Some(area) = self.areas.get(place) {
            return Ok(Some(area.clone()));
        }
        let area = match self.places.topic_by_id(place)? {
            Some(topic) => topic.area_id,
            None => place.to_string(),
        };
        self.areas.insert(place.to_string(), area.clone());
        Ok(Some(area))
    }

    /// Whether `note` takes part: in the lists, and filed nowhere or in
    /// an Area that is neither shared nor in `closed`.
    fn takes_part(&mut self, note: &Note) -> Result<bool> {
        if note.is_trashed() || note.is_merged() {
            return Ok(false);
        }
        match self.area_of(note.place.as_deref())? {
            None => Ok(true),
            Some(area) => Ok(!self.closed.contains(&area) && !self.store.is_shared(&area)?),
        }
    }

    /// The ids of the Notes with a Routine or Reminder or an open Frog.
    fn busy(&self) -> Result<HashSet<String>> {
        let mut busy = HashSet::new();
        for (_, note) in Routines::new(self.store).all_with_notes()? {
            busy.extend(note.map(|n| n.id));
        }
        let frogs = Frogs::new(self.store);
        for frog in frogs.open()? {
            if let Some(note) = frogs.note(&frog)? {
                busy.insert(note.id);
            }
        }
        Ok(busy)
    }

    /// What each of `notes` holds, by id; none for a Tally, a Session and
    /// a kind this version does not know, which Grooming leaves alone.
    fn contents(&self, notes: &[Note], wall: &WallClock) -> Result<HashMap<String, Content>> {
        let s = self.store;
        let tallies = Tallies::new(s);
        let sessions = Sessions::new(s);
        let mut kinds: HashMap<&str, &str> = HashMap::new();
        for note in notes {
            if tallies.is_tally(&note.id)? || sessions.is_session_note(&note.id)? {
                continue;
            }
            let kind = match note.list_kind.as_deref() {
                None => Some("plain"),
                Some(checklist_keys::CHECKLIST) => Some(checklist_keys::CHECKLIST),
                Some(shopping_keys::SHOPPING) => Some(shopping_keys::SHOPPING),
                Some(login_keys::LOGIN) => Some(login_keys::LOGIN),
                Some(_) => None,
            };
            if let Some(kind) = kind {
                kinds.insert(note.id.as_str(), kind);
            }
        }
        let of_kind = |kind: &str| -> Vec<String> {
            notes
                .iter()
                .filter(|n| kinds.get(n.id.as_str()) == Some(&kind))
                .map(|n| n.id.clone())
                .collect()
        };
        let checklists = Checklists::new(s).of_notes(&of_kind(checklist_keys::CHECKLIST))?;
        let shopping = of_kind(shopping_keys::SHOPPING);
        let shopping_lists: BTreeMap<String, ShoppingList> = if shopping.is_empty() {
            BTreeMap::new()
        } else {
            ShoppingLists::new(s).of_notes(&shopping, wall)?
        };
        let logins = Logins::new(s);
        let mut out = HashMap::new();
        for note in notes {
            let Some(&kind) = kinds.get(note.id.as_str()) else {
                continue;
            };
            let lines: Vec<Line> = match kind {
                checklist_keys::CHECKLIST => checklists
                    .get(&note.id)
                    .map(|list| {
                        list.lines
                            .iter()
                            .map(|l| Line {
                                text: l.text.clone(),
                                checked: l.checked,
                                more: json!(l.in_group()),
                            })
                            .collect()
                    })
                    .unwrap_or_default(),
                shopping_keys::SHOPPING => shopping_lists
                    .get(&note.id)
                    .map(|list| {
                        list.lines
                            .iter()
                            .map(|l| Line {
                                text: l.text.clone(),
                                checked: l.struck,
                                more: json!(l.reappear.code()),
                            })
                            .collect()
                    })
                    .unwrap_or_default(),
                _ => Vec::new(),
            };
            let login = if kind == login_keys::LOGIN {
                logins.by_note(&note.id)?
            } else {
                None
            };
            out.insert(
                note.id.clone(),
                Content::of(note, kind, &lines, login.as_ref()),
            );
        }
        Ok(out)
    }
}

/// A Line as Grooming compares it: its text, whether it is checked or
/// struck, and on a Checklist whether it is in a group, on a Shopping
/// List its reappear time.
struct Line {
    text: String,
    checked: bool,
    more: Value,
}

/// What a Note holds, as Grooming compares it.
struct Content {
    /// Equal for Notes of the same content: the kind, the format, the
    /// text as it shows with its line breaks made `\n` and the blanks at
    /// its ends gone, the photos, recordings and files, those removed
    /// whose text stays too, the Lines in their order and a Login's
    /// fields, its secrets among them, so that keeping one loses nothing.
    key: String,
    /// It holds nothing: no text as it reads, no photo, recording or
    /// file, no Line and no field of a Login.
    empty: bool,
    /// A Checklist with Lines, each of them checked.
    all_checked: bool,
    /// It has a photo, a recording or a file, or one removed whose text
    /// stays.
    blobs: bool,
}

impl Content {
    fn of(note: &Note, kind: &str, lines: &[Line], login: Option<&Login>) -> Content {
        let sorted = |mut hashes: Vec<String>| {
            hashes.sort_by(|a, b| utf16_cmp(a, b));
            hashes
        };
        let blobs = [
            sorted(note.photos.clone()),
            sorted(note.recordings.clone()),
            sorted(note.attachments.iter().map(|a| a.hash.clone()).collect()),
            sorted(note.removed_photos.clone()),
            sorted(note.removed_recordings.clone()),
            sorted(
                note.removed_attachments
                    .iter()
                    .map(|a| a.hash.clone())
                    .collect(),
            ),
        ];
        let login_fields = login.map(|l| {
            json!([
                l.username,
                l.password,
                l.addresses,
                l.one_time_code,
                l.passkeys
            ])
        });
        let no_login = login.is_none_or(|l| {
            l.username.as_deref().unwrap_or("").is_empty()
                && l.password.is_none()
                && l.addresses.is_empty()
                && l.one_time_code.is_none()
                && l.passkeys.is_empty()
        });
        let has_blobs = blobs.iter().any(|hashes| !hashes.is_empty());
        let key = json!([
            kind,
            note.text_format,
            normal(&note.shown_text()),
            blobs,
            lines
                .iter()
                .map(|l| json!([l.text, l.checked, l.more]))
                .collect::<Vec<_>>(),
            login_fields,
        ])
        .to_string();
        Content {
            key,
            empty: normal(&note.visible_text()).is_empty()
                && !has_blobs
                && lines.is_empty()
                && no_login,
            all_checked: kind == checklist_keys::CHECKLIST
                && !lines.is_empty()
                && lines.iter().all(|l| l.checked),
            blobs: has_blobs,
        }
    }

    /// The kind of junk it is, given whether its Note is `busy` with a
    /// Routine, a Reminder or an open Frog; `None` when it is none. The
    /// Sections are asked apart.
    fn junk(&self, busy: bool) -> Option<JunkKind> {
        if busy || self.blobs {
            None
        } else if self.empty {
            Some(JunkKind::Empty)
        } else if self.all_checked {
            Some(JunkKind::AllChecked)
        } else {
            None
        }
    }
}

#[cfg(test)]
mod tests;
