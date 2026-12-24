//! Grooming (obf-1209, ADR 0067), as the Dart core's `grooming.dart`:
//! finds exact duplicates, junk and the Notes left in an import Area,
//! since obf-1210 older versions and Notes of one subject, since
//! obf-1221 Areas and Topics of one name, since obf-1250 empty Areas
//! and Topics and since obf-1282 Persons that are one, only when asked, and does what a group proposes. It reads
//! the user's own Notes: those filed nowhere and those of an Area neither
//! shared nor closed; a Shared Area is everyone's in it and is left alone.

use std::collections::{BTreeMap, BTreeSet, HashMap, HashSet};

use chrono::{DateTime, Utc};
use serde_json::{Value, json};

use crate::Result;
use crate::app_link::{self, AppLink, SCHEME};
use crate::backlinks::Backlinks;
use crate::checklists::{Checklists, keys as checklist_keys};
use crate::entry::dart_iso;
use crate::findings::fold;
use crate::frogs::Frogs;
use crate::imports::keys as import_keys;
use crate::logins::{Login, Logins, keys as login_keys};
use crate::note_kinds;
use crate::notes::{Note, Notes, keys as note_keys};
use crate::person_notes::{PersonNote, PersonNotes, keys as person_keys};
use crate::places::{Places, Stopping, Topic, is_help_area, keys as place_keys, name_key};
use crate::routines::{Routines, keys as routine_keys};
use crate::schedule::{Day, WallClock};
use crate::sessions::Sessions;
use crate::shopping_lists::{ShoppingList, ShoppingLists, keys as shopping_keys};
use crate::store::{Store, utf16_cmp};
use crate::tag_tree::tags_in;
use crate::tallies::Tallies;
use crate::text_format::{self, StoredText};
use crate::vcards::{self, PersonCards};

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

/// A section of Grooming (obf-1271): the kinds of groups ticked at its
/// top are the only ones searched and shown. As the Dart core's
/// `GroomingSection`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, PartialOrd, Ord)]
pub enum GroomingSection {
    /// Exact duplicates ([`Duplicates`]).
    Duplicates,
    /// Junk ([`Junk`]).
    Junk,
    /// The Areas an Import made.
    ImportAreas,
    /// Older versions ([`OlderVersions`]).
    Versions,
    /// Notes of one subject ([`OneSubject`]).
    Subjects,
    /// Persons that are one ([`SamePerson`], obf-1282).
    SamePerson,
    /// Areas and Topics of one name ([`SameName`]).
    SameNames,
    /// Empty Areas and Topics.
    EmptyPlaces,
}

impl GroomingSection {
    /// Every section, in the order the groups come.
    pub const ALL: [GroomingSection; 8] = [
        GroomingSection::Duplicates,
        GroomingSection::Junk,
        GroomingSection::ImportAreas,
        GroomingSection::Versions,
        GroomingSection::Subjects,
        GroomingSection::SamePerson,
        GroomingSection::SameNames,
        GroomingSection::EmptyPlaces,
    ];

    /// Its name, as the Dart core's enum names it.
    pub fn name(self) -> &'static str {
        match self {
            GroomingSection::Duplicates => "duplicates",
            GroomingSection::Junk => "junk",
            GroomingSection::ImportAreas => "importAreas",
            GroomingSection::Versions => "versions",
            GroomingSection::Subjects => "subjects",
            GroomingSection::SamePerson => "samePerson",
            GroomingSection::SameNames => "sameNames",
            GroomingSection::EmptyPlaces => "emptyPlaces",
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

/// Why Notes are offered as versions of one Note (obf-1210), the first
/// that joined two of them in this order.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum VersionWhy {
    /// One is named as a copy of the other: "(conflicted copy …)",
    /// "sync-conflict", "(1)", "Copy", "Kopie".
    CopyName,
    /// One holds at least 80 % of the lines of the other.
    Lines,
}

impl VersionWhy {
    /// Every reason, in the order they are told apart.
    pub const ALL: [VersionWhy; 2] = [VersionWhy::CopyName, VersionWhy::Lines];

    /// Its name, as the Dart core's enum names it.
    pub fn name(self) -> &'static str {
        match self {
            VersionWhy::CopyName => "copyName",
            VersionWhy::Lines => "lines",
        }
    }
}

/// Why Notes are offered as one subject (obf-1210), the first that
/// joined two of them in this order.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum SubjectWhy {
    /// The same title.
    Title,
    /// The same tags.
    Tags,
    /// Many rare words in common: no longer found (obf-1272), as such
    /// links chained hundreds of Notes into one group.
    Words,
}

impl SubjectWhy {
    /// Every reason, in the order they are told apart.
    pub const ALL: [SubjectWhy; 3] = [SubjectWhy::Title, SubjectWhy::Tags, SubjectWhy::Words];

    /// Its name, as the Dart core's enum names it.
    pub fn name(self) -> &'static str {
        match self {
            SubjectWhy::Title => "title",
            SubjectWhy::Tags => "tags",
            SubjectWhy::Words => "words",
        }
    }
}

/// Older versions of one Note and its conflict copies: Do it merges
/// them into the one kept ([`Grooming::merge_group`]).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct OlderVersions {
    /// The Note the others are merged into: one in a locked Area first,
    /// then the newest.
    pub keep: String,
    /// The Notes, the one kept first, the others oldest capture first.
    pub notes: Vec<Note>,
    pub why: VersionWhy,
}

/// Notes of one subject: Do it merges them into the one kept
/// ([`Grooming::merge_group`]).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct OneSubject {
    /// The Note the others are merged into: one in a locked Area first,
    /// then the newest.
    pub keep: String,
    /// The Notes, the one kept first, the others oldest capture first.
    pub notes: Vec<Note>,
    pub why: SubjectWhy,
}

/// Persons that are one by the rule an import matches a card with a
/// Person by ([`vcards::same_person`], obf-1282): Do it opens Join for
/// `keep` and the next of `notes`, two at a time. As the Dart core's
/// `SamePerson`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SamePerson {
    /// The Person kept, Join's left: one in a locked Area first, then the
    /// oldest.
    pub keep: String,
    /// The Persons' Notes, the one kept first, the others oldest capture
    /// first.
    pub notes: Vec<Note>,
}

/// Two Areas, or two Topics of one Area, of one name
/// ([`crate::places::name_key`], obf-1221), as sync, a Shared Area, a
/// Pack or an Import can bring them: Do it merges `other` into `keep`
/// ([`Places::merge_place`]) where `mergeable` says so, and the offer can
/// be turned round; else the clash is named and a Rename offered.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SameName {
    /// The place kept: a help Area first, then the first written
    /// ([`Places::by_age`]).
    pub keep: String,
    /// The place merged into `keep`.
    pub other: String,
    /// The Area of the two Topics; `None` for two Areas.
    pub area_id: Option<String>,
    /// The name of `keep` as stored.
    pub name: String,
    /// Whether Do it may merge them, either way round:
    /// [`Places::may_merge`] allows it, and for two Areas neither has an
    /// Area Lock.
    pub mergeable: bool,
}

/// What Grooming found: a group the place Grooming shows with the Notes
/// it is about, a proposal, Do it and Later. Each kind of finding is a
/// variant; Do it merges the Notes of older versions and one subject
/// (obf-1210).
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum GroomingGroup {
    Duplicates(Duplicates),
    Junk(Junk),
    ImportArea(ImportArea),
    OlderVersions(OlderVersions),
    OneSubject(OneSubject),
    SamePerson(SamePerson),
    SameName(SameName),
    /// The Areas and Topics that hold no Note (obf-1250, ADR 0083): Do
    /// it deletes those the person leaves ticked
    /// ([`Grooming::delete_empty`]). `places` are their ids, Areas by
    /// name: an empty Area, its Topics going with it, or the empty Topics
    /// of an Area that holds Notes, by name.
    EmptyPlaces {
        places: Vec<String>,
    },
}

/// Two Notes found alike by their indexes in a list and why, as a
/// [`VersionWhy`] or [`SubjectWhy`] cast to its index.
type Edge = (usize, usize, usize);

/// The older versions and the subjects a search found.
type Merging = (Vec<OlderVersions>, Vec<OneSubject>);

/// The groups of two or more Notes joined, by their indexes, with the
/// index of the reason most of each group's Notes share.
type Components = Vec<(Vec<usize>, usize)>;

/// The fewest different lines a Note has for another holding most of
/// them to be a newer version of it.
const FEWEST_LINES: usize = 3;

/// A line more Notes hold than this finds no Notes holding it.
const COMMON_LINE: usize = 20;

/// The most Notes of one title or tags that are one subject; more are a
/// kind of Note, as "Meeting" or "#work".
const FEW_NOTES: usize = 5;

/// The fewest characters of a title that names a subject.
const SHORTEST_TITLE: usize = 4;

/// The most Notes in one group of older versions or of one subject
/// (obf-1272).
const MOST_NOTES: usize = 10;

/// The kind of a Plain Note, as `Read::kind_of` names it.
const PLAIN: &str = "plain";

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
    /// were made; the older versions, then the Notes of one subject, each
    /// by the capture of the Note kept, oldest first; the Persons that are
    /// one ([`SamePerson`]), by the capture of the Person kept; the places
    /// of one name ([`SameName`]); last the empty places
    /// ([`GroomingGroup::EmptyPlaces`]), one group or none. The Notes of
    /// an Area of `closed`, the locked Areas not open now, are left out,
    /// and so are its Topics; a Note in an Area of `locked`, the Areas
    /// with a lock, is the one a group keeps first, and such an Area is
    /// merged with none and never offered as empty. Days are
    /// the days of `wall`. `stop` is asked between the Notes; once it
    /// says so, the search ends with `None`. Nothing is written. As the
    /// Dart core's `search`.
    pub fn search(
        &self,
        wall: &WallClock,
        closed: &HashSet<String>,
        locked: &HashSet<String>,
        stop: Stopping,
    ) -> Result<Option<Vec<GroomingGroup>>> {
        let all: HashSet<GroomingSection> = GroomingSection::ALL.into_iter().collect();
        self.search_in(wall, closed, locked, &all, stop)
    }

    /// [`Grooming::search`] for the groups of `shown` only (obf-1271); a
    /// Note found as a duplicate or as junk is still no older version or
    /// subject when those are not shown. As the Dart core's `search` with
    /// `shown`.
    pub fn search_in(
        &self,
        wall: &WallClock,
        closed: &HashSet<String>,
        locked: &HashSet<String>,
        shown: &HashSet<GroomingSection>,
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
        let none: Vec<Vec<&Note>> = Vec::new();
        let duplicate_buckets = if shown.contains(&GroomingSection::Duplicates) {
            &alike
        } else {
            &none
        };
        for bucket in duplicate_buckets {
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
        let junk_kinds: &[JunkKind] = if shown.contains(&GroomingSection::Junk) {
            &JunkKind::ALL
        } else {
            &[]
        };
        for &kind in junk_kinds {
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

        // Exact duplicates, a diary's same entries and junk are never
        // found again as versions or subjects.
        let mut left: HashSet<&str> = junk.iter().map(|n| n.id.as_str()).collect();
        left.extend(alike.iter().flatten().map(|n| n.id.as_str()));
        let merging = if shown.contains(&GroomingSection::Versions)
            || shown.contains(&GroomingSection::Subjects)
        {
            self.merging(&notes, &contents, &left, &mut read, locked, wall, stop)?
        } else {
            Some((Vec::new(), Vec::new()))
        };
        let Some((versions, subjects)) = merging else {
            return Ok(None);
        };
        if stop() {
            return Ok(None);
        }
        if shown.contains(&GroomingSection::ImportAreas) {
            for area in self.import_areas(&notes)? {
                groups.push(GroomingGroup::ImportArea(area));
            }
        }
        if shown.contains(&GroomingSection::Versions) {
            groups.extend(versions.into_iter().map(GroomingGroup::OlderVersions));
        }
        if shown.contains(&GroomingSection::Subjects) {
            groups.extend(subjects.into_iter().map(GroomingGroup::OneSubject));
        }
        if shown.contains(&GroomingSection::SamePerson) {
            let Some(same) = self.same_persons(&notes, &left, &mut read, locked, stop)? else {
                return Ok(None);
            };
            groups.extend(same.into_iter().map(GroomingGroup::SamePerson));
        }
        if shown.contains(&GroomingSection::SameNames) {
            groups.extend(
                self.same_names(closed, locked)?
                    .into_iter()
                    .map(GroomingGroup::SameName),
            );
        }
        if shown.contains(&GroomingSection::EmptyPlaces) {
            groups.extend(self.empty_places(closed, locked)?);
        }
        Ok(Some(groups))
    }

    /// The Persons among `notes` that are one (obf-1282), those of `left`
    /// aside, as exact copies are offered as duplicates; `None` once `stop`
    /// says so. Persons of one Name are joined two by two where
    /// [`vcards::same_person`] says they are one, each group a set of
    /// Persons joined so, of at most [`MOST_NOTES`]; the one kept is one in
    /// an Area of `locked` first, then the oldest. As the Dart core's
    /// `_samePersons`.
    fn same_persons(
        &self,
        notes: &[Note],
        left: &HashSet<&str>,
        read: &mut Read<'_, '_>,
        locked: &HashSet<String>,
        stop: Stopping,
    ) -> Result<Option<Vec<SamePerson>>> {
        let persons = PersonNotes::new(self.store);
        let mut by_name: HashMap<String, Vec<(&Note, &str, PersonNote)>> = HashMap::new();
        for note in notes {
            if stop() {
                return Ok(None);
            }
            if left.contains(note.id.as_str()) || read.kind_of(note)? != Some(person_keys::PERSON) {
                continue;
            }
            let Some(person) = persons.by_note(&note.id)? else {
                continue;
            };
            let name = note_kinds::name(&note.text);
            let key = vcards::matched_name(name);
            if key.is_empty() {
                continue;
            }
            by_name.entry(key).or_default().push((note, name, person));
        }
        let mut found = Vec::new();
        for bucket in by_name.values_mut() {
            if bucket.len() < 2 {
                continue;
            }
            if stop() {
                return Ok(None);
            }
            bucket.sort_by(|a, b| by_capture(a.0, b.0));
            let mut edges: Vec<Edge> = Vec::new();
            for (i, (_, a_name, a)) in bucket.iter().enumerate() {
                for (j, (_, b_name, b)) in bucket.iter().enumerate().skip(i.saturating_add(1)) {
                    if vcards::same_person(a_name, a, b_name, b) {
                        edges.push((i, j, 0));
                    }
                }
            }
            for (members, _) in components(bucket.len(), &edges) {
                let listed: Vec<&Note> = members
                    .iter()
                    .filter_map(|&i| bucket.get(i).map(|(note, _, _)| *note))
                    .collect();
                let group = group_of(&listed, read, locked)?;
                found.push(SamePerson {
                    keep: group.keep,
                    notes: group.notes,
                });
            }
        }
        found.sort_by(|a, b| match (a.notes.first(), b.notes.first()) {
            (Some(a), Some(b)) => by_capture(a, b),
            _ => std::cmp::Ordering::Equal,
        });
        Ok(Some(found))
    }

    /// The empty places (obf-1250, ADR 0083), none when there are none:
    /// of the Areas Grooming may empty ([`Grooming::may_empty`]), by
    /// name, each Area that is empty with its Topics as one, else its
    /// empty Topics by name. A place is empty when no Note outside the
    /// trash names it as its place ([`Notes::places_held`]), a Note
    /// merged too, and for an Area none of its Topics either. As the Dart
    /// core's `_emptyPlaces`.
    fn empty_places(
        &self,
        closed: &HashSet<String>,
        locked: &HashSet<String>,
    ) -> Result<Option<GroomingGroup>> {
        let s = self.store;
        if s.is_legacy_space()? {
            return Ok(None);
        }
        let places = Places::new(s);
        let held = Notes::new(s).places_held()?;
        let people = PersonCards::new(s).people_area()?.map(|a| a.id);
        let mut found = Vec::new();
        for area in places.areas()? {
            if !self.may_empty(&area.id, closed, locked, people.as_deref())? {
                continue;
            }
            let topics = places.topics(&area.id)?;
            if is_empty(&area.id, &topics, &held) {
                found.push(area.id);
                continue;
            }
            found.extend(
                topics
                    .into_iter()
                    .filter(|t| !held.contains(&t.id))
                    .map(|t| t.id),
            );
        }
        Ok((!found.is_empty()).then_some(GroomingGroup::EmptyPlaces { places: found }))
    }

    /// Whether Grooming may offer the Area `area_id` or its Topics as
    /// empty (obf-1250): it is neither in `closed`, whose Notes are not
    /// read, nor in `locked`, nor a help Area, whose Notes go to it by its
    /// id, nor the Area for people (`people`); and this Device manages
    /// it, so a Shared Area of someone else's is left alone. As the Dart
    /// core's `_mayEmpty`.
    fn may_empty(
        &self,
        area_id: &str,
        closed: &HashSet<String>,
        locked: &HashSet<String>,
        people: Option<&str>,
    ) -> Result<bool> {
        Ok(!closed.contains(area_id)
            && !locked.contains(area_id)
            && !is_help_area(area_id)
            && people != Some(area_id)
            && self.store.may_manage(Some(area_id))?)
    }

    /// Does what the group `group` proposes (obf-1250): deletes the
    /// places of `ids` among its places, in its order, in one batch; an
    /// id it does not list is none of them, and a group of another kind
    /// deletes nothing. Each is read again first, with `closed` and
    /// `locked` as for [`Grooming::search`]: one no longer there, holding
    /// a Note now, in an Area Grooming may not empty or in a Legacy space
    /// stays as it is. An Area is deleted with its Topics as Delete does,
    /// its Topics first; a Topic whose Area goes too goes with it, not on
    /// its own. A Note in the trash stays filed where it was. The ids of
    /// the places deleted, in the group's order. As the Dart core's
    /// `deleteEmpty`.
    pub fn delete_empty(
        &self,
        group: &GroomingGroup,
        ids: &[String],
        closed: &HashSet<String>,
        locked: &HashSet<String>,
    ) -> Result<Vec<String>> {
        let s = self.store;
        let GroomingGroup::EmptyPlaces { places: listed } = group else {
            return Ok(Vec::new());
        };
        if s.is_legacy_space()? {
            return Ok(Vec::new());
        }
        let asked: HashSet<&str> = ids.iter().map(String::as_str).collect();
        let places = Places::new(s);
        let held = Notes::new(s).places_held()?;
        let people = PersonCards::new(s).people_area()?.map(|a| a.id);
        let mut going = Vec::new();
        let mut writes = Vec::new();
        let mut areas = HashSet::new();
        for id in listed {
            if !asked.contains(id.as_str()) {
                continue;
            }
            if places.area_by_id(id)?.is_some() {
                let topics = places.topics(id)?;
                if !self.may_empty(id, closed, locked, people.as_deref())?
                    || !is_empty(id, &topics, &held)
                {
                    continue;
                }
                areas.insert(id.clone());
                going.push(id.clone());
                writes.extend(topics.into_iter().map(|t| t.id));
                writes.push(id.clone());
            } else if let Some(topic) = places.topic_by_id(id)? {
                if areas.contains(&topic.area_id)
                    || !self.may_empty(&topic.area_id, closed, locked, people.as_deref())?
                    || held.contains(id)
                {
                    continue;
                }
                going.push(id.clone());
                writes.push(id.clone());
            }
        }
        if going.is_empty() {
            return Ok(going);
        }
        s.batch(|| {
            for id in &writes {
                s.append(id, place_keys::TYPE, None, None)?;
            }
            Ok(())
        })?;
        Ok(going)
    }

    /// The places of one name (obf-1221): of the Areas, and of the Topics
    /// of each Area not in `closed`, those whose names are one by
    /// [`crate::places::name_key`], each with the one kept first
    /// ([`Places::by_age`]) in a group of its own. The Areas come first,
    /// then the Topics Area by Area, each in the order
    /// [`Places::by_age`] gives the places they are of, kept and merged.
    /// Two Areas are mergeable only when neither is in `locked`. As the
    /// Dart core's `_sameNames`.
    fn same_names(
        &self,
        closed: &HashSet<String>,
        locked: &HashSet<String>,
    ) -> Result<Vec<SameName>> {
        let places = Places::new(self.store);
        let mut found = Vec::new();
        let clash = |names: Vec<(String, String)>,
                     area_id: Option<&str>,
                     found: &mut Vec<SameName>|
         -> Result<()> {
            // By name, in the order each name first comes.
            let mut by_name: Vec<(String, Vec<&str>)> = Vec::new();
            for (id, name) in &names {
                let key = name_key(name);
                match by_name.iter_mut().find(|(k, _)| *k == key) {
                    Some((_, ids)) => ids.push(id),
                    None => by_name.push((key, vec![id])),
                }
            }
            for (_, ids) in by_name {
                if ids.len() < 2 {
                    continue;
                }
                let ordered = places.by_age(ids)?;
                let Some((keep, others)) = ordered.split_first() else {
                    continue;
                };
                let name = names
                    .iter()
                    .find(|(id, _)| id == keep)
                    .map(|(_, name)| name.clone())
                    .unwrap_or_default();
                for other in others {
                    let unlocked =
                        area_id.is_some() || (!locked.contains(keep) && !locked.contains(other));
                    found.push(SameName {
                        keep: keep.clone(),
                        other: other.clone(),
                        area_id: area_id.map(str::to_string),
                        name: name.clone(),
                        mergeable: unlocked && places.may_merge(other, keep)?,
                    });
                }
            }
            Ok(())
        };
        let areas = places.areas()?;
        clash(
            areas
                .iter()
                .map(|a| (a.id.clone(), a.name.clone()))
                .collect(),
            None,
            &mut found,
        )?;
        for area in &areas {
            if closed.contains(&area.id) {
                continue;
            }
            let topics = places
                .topics(&area.id)?
                .into_iter()
                .map(|t| (t.id, t.name))
                .collect();
            clash(topics, Some(&area.id), &mut found)?;
        }
        if found.is_empty() {
            return Ok(found);
        }
        let mut asked: Vec<&str> = Vec::new();
        for same in &found {
            for id in same.area_id.iter().chain([&same.keep, &same.other]) {
                if !asked.contains(&id.as_str()) {
                    asked.push(id);
                }
            }
        }
        let rank: HashMap<String, i64> = places
            .by_age(asked)?
            .into_iter()
            .enumerate()
            .map(|(i, id)| (id, i as i64))
            .collect();
        let at = |id: Option<&String>| id.and_then(|id| rank.get(id).copied()).unwrap_or(-1);
        found.sort_by(|a, b| {
            at(a.area_id.as_ref())
                .cmp(&at(b.area_id.as_ref()))
                .then_with(|| at(Some(&a.keep)).cmp(&at(Some(&b.keep))))
                .then_with(|| at(Some(&a.other)).cmp(&at(Some(&b.other))))
        });
        Ok(found)
    }

    /// The older versions and the Notes of one subject among `notes`
    /// (obf-1210, ADR 0067), those of `left` aside; `None` once `stop`
    /// says so. Plain Notes are versions of one Note when one is named as
    /// a copy of another ([`uncopied`]) or holds at least 80 % of the
    /// lines of another of at least three; of the rest, those of the same
    /// title or the same tags, both with a few Notes only and the diary
    /// rule kept, are one subject; a Login is none (obf-1216). Each group
    /// is a set of Notes joined so, one Note in one group only, of at most
    /// [`MOST_NOTES`] (obf-1272). As
    /// the Dart core's `_merging`.
    #[expect(
        clippy::too_many_arguments,
        reason = "its inputs are separate values its callers hold; a struct for them would be built only to be taken apart"
    )]
    fn merging(
        &self,
        notes: &[Note],
        contents: &HashMap<String, Content>,
        left: &HashSet<&str>,
        read: &mut Read<'_, '_>,
        locked: &HashSet<String>,
        wall: &WallClock,
        stop: Stopping,
    ) -> Result<Option<Merging>> {
        let mut plain: Vec<&Note> = Vec::new();
        // A Login is never merged (obf-1216): merged, it fills nothing and
        // offers its passkeys no more (ADR 0068).
        for note in notes {
            let Some(content) = contents.get(&note.id) else {
                continue;
            };
            if left.contains(note.id.as_str()) {
                continue;
            }
            if content.kind == PLAIN && note.text_editable {
                plain.push(note);
            }
        }
        if stop() {
            return Ok(None);
        }
        let texts: Vec<Text> = plain.iter().map(|note| Text::of(note)).collect();

        // Versions: named as a copy, or most lines in another.
        let mut edges: Vec<Edge> = Vec::new();
        let mut by_title: HashMap<&str, Vec<usize>> = HashMap::new();
        let mut by_line: HashMap<&str, Vec<usize>> = HashMap::new();
        for (i, text) in texts.iter().enumerate() {
            if !text.title.is_empty() {
                by_title.entry(text.title.as_str()).or_default().push(i);
            }
            for line in &text.lines {
                by_line.entry(line.as_str()).or_default().push(i);
            }
        }
        for (i, text) in texts.iter().enumerate() {
            if stop() {
                return Ok(None);
            }
            for key in &text.copy_of {
                // A title many Notes have names a kind of Note, no original.
                let named = by_title.get(key.as_str()).map_or(&[][..], Vec::as_slice);
                if named.len() > FEW_NOTES {
                    continue;
                }
                for &j in named {
                    if j != i {
                        edges.push((i, j, VersionWhy::CopyName as usize));
                    }
                }
            }
            let size = text.lines.len();
            if size < FEWEST_LINES {
                continue;
            }
            // A line many Notes hold finds no candidates, but counts.
            let mut common: usize = 0;
            let mut counts: HashMap<usize, usize> = HashMap::new();
            for line in &text.lines {
                let holders = by_line.get(line.as_str()).map_or(&[][..], Vec::as_slice);
                if holders.len() > COMMON_LINE {
                    common = common.saturating_add(1);
                    continue;
                }
                for &j in holders {
                    if j != i {
                        {
                            let slot = counts.entry(j).or_default();
                            *slot = slot.saturating_add(1);
                        }
                    }
                }
            }
            let least = size.saturating_mul(4).div_ceil(5);
            if least <= common {
                continue;
            }
            let need = least.saturating_sub(common);
            for (&j, &shared) in &counts {
                let Some(other) = texts.get(j) else {
                    continue;
                };
                if shared < need || other.lines.len() < size {
                    continue;
                }
                let held = text
                    .lines
                    .iter()
                    .filter(|line| other.line_set.contains(line.as_str()))
                    .count();
                if held.saturating_mul(5) >= size.saturating_mul(4) {
                    edges.push((i, j, VersionWhy::Lines as usize));
                }
            }
        }
        let mut versions = Vec::new();
        let mut versioned: HashSet<usize> = HashSet::new();
        for (members, why) in components(texts.len(), &edges) {
            versioned.extend(members.iter().copied());
            let listed: Vec<&Note> = members
                .iter()
                .filter_map(|&i| plain.get(i).copied())
                .collect();
            let (keep, notes) = newest_kept(&listed, read, locked)?;
            versions.push(OlderVersions {
                keep,
                notes,
                why: VersionWhy::ALL
                    .get(why)
                    .copied()
                    .unwrap_or(VersionWhy::CopyName),
            });
        }

        // One subject: the same title or the same tags; rare words in
        // common no longer join Notes, they chained hundreds into one
        // (obf-1272).
        edges.clear();
        let subject: Vec<usize> = (0..texts.len())
            .filter(|i| !versioned.contains(i))
            .collect();
        let mut titles: HashMap<&str, Vec<usize>> = HashMap::new();
        let mut tags: HashMap<&str, Vec<usize>> = HashMap::new();
        for &i in &subject {
            let Some(text) = texts.get(i) else {
                continue;
            };
            if text.lines.len() > 1 && text.title.chars().count() >= SHORTEST_TITLE {
                titles.entry(text.title.as_str()).or_default().push(i);
            }
            if let Some(key) = &text.tags {
                tags.entry(key.as_str()).or_default().push(i);
            }
        }
        let buckets = titles
            .values()
            .map(|bucket| (bucket, SubjectWhy::Title))
            .chain(tags.values().map(|bucket| (bucket, SubjectWhy::Tags)));
        for (bucket, why) in buckets {
            if stop() {
                return Ok(None);
            }
            if bucket.len() > FEW_NOTES {
                continue;
            }
            for (a, &x) in bucket.iter().enumerate() {
                for &y in bucket.iter().skip(a.saturating_add(1)) {
                    let (Some(one), Some(other)) = (plain.get(x), plain.get(y)) else {
                        continue;
                    };
                    if diary_pair(one, other, wall) {
                        continue;
                    }
                    edges.push((x, y, why as usize));
                }
            }
        }
        let mut subjects = Vec::new();
        for (members, why) in components(texts.len(), &edges) {
            let listed: Vec<&Note> = members
                .iter()
                .filter_map(|&i| plain.get(i).copied())
                .collect();
            let (keep, notes) = newest_kept(&listed, read, locked)?;
            subjects.push(OneSubject {
                keep,
                notes,
                why: SubjectWhy::ALL
                    .get(why)
                    .copied()
                    .unwrap_or(SubjectWhy::Title),
            });
        }

        versions.sort_by(|a, b| by_kept(&a.notes, &b.notes));
        subjects.sort_by(|a, b| by_kept(&a.notes, &b.notes));
        Ok(Some((versions, subjects)))
    }

    /// Does what the group `group` proposes (obf-1210): merges its other
    /// Notes into its Note to keep, in one batch, as Merge does, so each
    /// becomes a Section of it and its Routines, Reminders and Frogs show
    /// there. First every app link to one of them, in the texts of the
    /// Notes and Sections this Device may change, is pointed at the one
    /// kept, as [`Grooming::keep_duplicate`] does. Each Note is read
    /// again first: one whose text changed since, of another kind now,
    /// moved into a Shared Area, in the trash, merged, or not this
    /// Device's to change stays as it is, and nothing is done when the one
    /// to keep is no longer there. The ids of the Notes merged, in the
    /// group's order; none for a group of another kind. As the Dart core's
    /// `mergeGroup`.
    pub fn merge_group(&self, group: &GroomingGroup) -> Result<Vec<String>> {
        let (keep, listed, kind) = match group {
            GroomingGroup::OlderVersions(g) => (&g.keep, &g.notes, PLAIN),
            GroomingGroup::OneSubject(g) => (&g.keep, &g.notes, PLAIN),
            _ => return Ok(Vec::new()),
        };
        let s = self.store;
        let notes = Notes::new(s);
        let none = HashSet::new();
        let mut read = Read::new(s, &none);
        let mut now = notes.by_ids(listed.iter().map(|n| n.id.as_str()))?;
        let Some(kept) = now.remove(keep) else {
            return Ok(Vec::new());
        };
        if !read.fits(&kept, kind)? {
            return Ok(Vec::new());
        }
        let mut going: Vec<String> = Vec::new();
        for note in listed {
            if note.id == kept.id {
                continue;
            }
            let Some(other) = now.remove(&note.id) else {
                continue;
            };
            if read.fits(&other, kind)?
                && other.text_format == note.text_format
                && other.shown_text() == note.shown_text()
                && s.may_change(&other.id)?
            {
                going.push(other.id);
            }
        }
        if going.is_empty() {
            return Ok(going);
        }
        let gone: HashSet<String> = going.iter().cloned().collect();
        let backlinks = Backlinks::new(s);
        let mut linking: Vec<String> = Vec::new();
        for id in &going {
            for note in backlinks.to(id, &none)? {
                if !linking.contains(&note.id) {
                    linking.push(note.id);
                }
            }
        }
        linking.sort_by(|a, b| utf16_cmp(a, b));
        let linking_sections = notes.sections_of(&linking)?;
        s.batch(|| {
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
            notes.merge_all(&going, &kept.id)?;
            Ok(())
        })?;
        Ok(going)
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
    /// is found. A Join of two Persons points them so too (obf-1281).
    pub(crate) fn relink(&self, id: &str, from: &HashSet<String>, to: &str) -> Result<()> {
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
                {
                    let slot = counts.entry(place.as_str()).or_default();
                    *slot = slot.saturating_add(1);
                }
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

/// Whether the Area `area_id` with its `topics` is empty: neither it nor
/// any of them is in `held`. As the Dart core's `_isEmpty`.
fn is_empty(area_id: &str, topics: &[Topic], held: &HashSet<String>) -> bool {
    !held.contains(area_id) && !topics.iter().any(|t| held.contains(&t.id))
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
    relinked_by(text, |id| from.contains(id).then(|| to.to_string()))
}

/// `text` with every app link to a Note that `to` gives another Note for
/// pointing at that Note instead, the others as they are, the links found
/// as [`relinked`] finds them: a Pack taken back from a Backup or taken
/// over from a Legacy space points its links at the copies so (obf-1391),
/// as the Dart core's `Grooming.relinkedBy`.
pub fn relinked_by(text: &str, to: impl Fn(&str) -> Option<String>) -> String {
    let lower = text.to_ascii_lowercase();
    let mut out = String::with_capacity(text.len());
    let mut at = 0;
    while let Some(found) = lower.get(at..).and_then(|rest| rest.find(SCHEME)) {
        let start = at.saturating_add(found);
        let end = text
            .get(start..)
            .and_then(|rest| rest.find(ends_link))
            .map_or(text.len(), |n| start.saturating_add(n));
        out.push_str(text.get(at..start).unwrap_or_default());
        let run = text.get(start..end).unwrap_or_default();
        let target = match app_link::parse(run) {
            Some(AppLink::Note(id)) => to(&id),
            _ => None,
        };
        match target {
            Some(target) => out.push_str(&AppLink::Note(target).url()),
            None => out.push_str(run),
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

/// Groups by the capture of the Note each keeps, its first, oldest
/// first.
fn by_kept(a: &[Note], b: &[Note]) -> std::cmp::Ordering {
    match (a.first(), b.first()) {
        (Some(a), Some(b)) => by_capture(a, b),
        _ => std::cmp::Ordering::Equal,
    }
}

/// Whether `a` and `b` are entries of a diary rather than one subject:
/// they lie in one place, an Area, a Topic or nowhere, and were captured
/// on different days.
fn diary_pair(a: &Note, b: &Note, wall: &WallClock) -> bool {
    a.place.as_deref().unwrap_or("") == b.place.as_deref().unwrap_or("")
        && Day::of(wall(a.captured)) != Day::of(wall(b.captured))
}

/// The groups `edges` join among `count` Notes by their indexes: each set
/// of two or more joined, its indexes in order, with the reason most of
/// its Notes share. The edges join in the order of their reason, the
/// strongest first, then of their indexes, and an edge that would make a
/// group of more than [`MOST_NOTES`] joins nothing (obf-1272). The reason
/// shown is the one whose edges inside the group touch the most of its
/// Notes, the stronger among as many.
fn components(count: usize, edges: &[Edge]) -> Components {
    let mut up: Vec<usize> = (0..count).collect();
    let mut size: Vec<usize> = vec![1; count];
    let mut ordered: Vec<Edge> = edges.to_vec();
    ordered.sort_by_key(|&(a, b, why)| (why, a.min(b), a.max(b)));
    for &(a, b, _) in &ordered {
        let (x, y) = (root(&mut up, a), root(&mut up, b));
        let joined = size
            .get(x)
            .copied()
            .unwrap_or(0)
            .saturating_add(size.get(y).copied().unwrap_or(0));
        if x == y || joined > MOST_NOTES {
            continue;
        }
        let (low, high) = if x < y { (x, y) } else { (y, x) };
        if let Some(slot) = up.get_mut(high) {
            *slot = low;
        }
        if let Some(slot) = size.get_mut(low) {
            *slot = joined;
        }
    }
    let mut members: BTreeMap<usize, Vec<usize>> = BTreeMap::new();
    for i in 0..count {
        members.entry(root(&mut up, i)).or_default().push(i);
    }
    let mut touched: HashMap<usize, BTreeMap<usize, BTreeSet<usize>>> = HashMap::new();
    for &(a, b, reason) in edges {
        let at = root(&mut up, a);
        if root(&mut up, b) != at {
            continue;
        }
        let set = touched.entry(at).or_default().entry(reason).or_default();
        set.insert(a);
        set.insert(b);
    }
    let why = |at: usize| -> usize {
        let mut best = 0;
        let mut most = 0;
        for (&reason, set) in touched.get(&at).into_iter().flatten() {
            if set.len() > most {
                (best, most) = (reason, set.len());
            }
        }
        best
    };
    members
        .into_iter()
        .filter(|(_, list)| list.len() > 1)
        .map(|(at, list)| (list, why(at)))
        .collect()
}

/// The index joined Notes of [`components`] share with `i`.
fn root(up: &mut [usize], i: usize) -> usize {
    let mut at = i;
    loop {
        let Some(&parent) = up.get(at) else {
            return at;
        };
        if parent == at {
            return at;
        }
        let grand = up.get(parent).copied().unwrap_or(parent);
        if let Some(slot) = up.get_mut(at) {
            *slot = grand;
        }
        at = grand;
    }
}

/// The Note of `members` a merge keeps, one in an Area of `locked` first,
/// then the newest capture, by id among equals, and `members` with it
/// first, the others oldest capture first.
fn newest_kept(
    members: &[&Note],
    read: &mut Read<'_, '_>,
    locked: &HashSet<String>,
) -> Result<(String, Vec<Note>)> {
    let mut ranked: Vec<(bool, &Note)> = Vec::new();
    for &note in members {
        let in_locked = read
            .area_of(note.place.as_deref())?
            .is_some_and(|area| locked.contains(&area));
        ranked.push((in_locked, note));
    }
    ranked.sort_by(|(a_locked, a), (b_locked, b)| {
        b_locked
            .cmp(a_locked)
            .then_with(|| b.captured.cmp(&a.captured))
            .then_with(|| utf16_cmp(&a.id, &b.id))
    });
    let Some(&(_, kept)) = ranked.first() else {
        return Ok((String::new(), Vec::new()));
    };
    let mut rest: Vec<Note> = members
        .iter()
        .filter(|n| n.id != kept.id)
        .map(|&n| n.clone())
        .collect();
    rest.sort_by(by_capture);
    let mut notes = vec![kept.clone()];
    notes.extend(rest);
    Ok((kept.id.clone(), notes))
}

/// `text` without the blanks and control characters of ASCII at its
/// ends.
fn trimmed(text: &str) -> &str {
    text.trim_matches(|c: char| c <= ' ')
}

/// The name `name`, already folded ([`fold`]), trimmed and without the
/// marks of a copy at its end or start: "sync-conflict" and all after
/// it; "(…)" at its end around a text with "conflict" or "konflikt",
/// around a number of one or two digits, or around "copy" or "kopie"
/// with or without such a number; "copy" or "kopie" at its end after a
/// blank, "-", "_" or a dash, with or without such a number; "copy of "
/// or "kopie von " at its start. Each mark is taken off again while one is found, up to
/// four times. `None` when it has none, or nothing is left. As the Dart
/// core's `Grooming.uncopied`.
pub fn uncopied(name: &str) -> Option<String> {
    let mut s = trimmed(name).to_string();
    let mut found = false;
    for _ in 0..4 {
        match uncopied_once(&s) {
            Some(t) if !t.is_empty() => {
                s = t;
                found = true;
            }
            _ => break,
        }
    }
    found.then_some(s)
}

/// `s` with one mark of a copy taken off as [`uncopied`] says, `None`
/// for none.
fn uncopied_once(s: &str) -> Option<String> {
    if let Some(sync) = s.rfind("sync-conflict")
        && sync > 0
    {
        return Some(cut_end(s.get(..sync).unwrap_or("")).to_string());
    }
    if s.ends_with(')')
        && let Some(open) = s.rfind('(')
        && open > 0
    {
        let inner = trimmed(
            s.get(open.saturating_add(1)..s.len().saturating_sub(1))
                .unwrap_or(""),
        );
        if copy_mark(inner) {
            return Some(cut_end(s.get(..open).unwrap_or("")).to_string());
        }
    }
    let mut u = s;
    if let Some(space) = s.rfind(' ')
        && space > 0
        && number(s.get(space.saturating_add(1)..).unwrap_or(""))
    {
        u = trimmed(s.get(..space).unwrap_or(""));
    }
    for word in ["copy", "kopie"] {
        if !u.ends_with(word) || u.len() == word.len() {
            continue;
        }
        let before = u.get(..u.len().saturating_sub(word.len())).unwrap_or("");
        if before.chars().next_back().is_some_and(separator) {
            return Some(cut_end(before).to_string());
        }
    }
    for start in ["copy of ", "kopie von "] {
        if let Some(rest) = s.strip_prefix(start) {
            return Some(trimmed(rest).to_string());
        }
    }
    None
}

/// Whether `inner`, in brackets at a name's end, marks a copy.
fn copy_mark(inner: &str) -> bool {
    if inner.contains("conflict") || inner.contains("konflikt") || number(inner) {
        return true;
    }
    ["copy", "kopie"].iter().any(|word| {
        inner == *word
            || inner
                .strip_prefix(word)
                .and_then(|rest| rest.strip_prefix(' '))
                .is_some_and(number)
    })
}

/// Whether `text` is a number of one or two ASCII digits, not zero.
fn number(text: &str) -> bool {
    (text.len() == 1 || text.len() == 2)
        && text.bytes().all(|c| c.is_ascii_digit())
        && text.bytes().any(|c| c != b'0')
}

/// Whether `c` parts a copy's mark from the name before it: a blank or
/// control character of ASCII, `-`, `_`, an en or em dash.
fn separator(c: char) -> bool {
    c <= ' ' || matches!(c, '-' | '_' | '\u{2013}' | '\u{2014}')
}

/// `text` without the separators ([`separator`]) and dots at its end.
fn cut_end(text: &str) -> &str {
    text.trim_end_matches(|c: char| separator(c) || c == '.')
}

/// `text` without a date or time at its end, the ASCII digits and the
/// blanks, `.`, `-`, `_`, `/` and `:` there, once a digit is among them
/// and something is left before them; else `text`.
fn undated(text: &str) -> String {
    let kept = text.trim_end_matches(|c: char| {
        c.is_ascii_digit() || matches!(c, ' ' | '.' | '-' | '_' | '/' | ':')
    });
    let digit = text
        .get(kept.len()..)
        .is_some_and(|end| end.bytes().any(|c| c.is_ascii_digit()));
    let rest = trimmed(kept);
    if digit && !rest.is_empty() {
        rest.to_string()
    } else {
        text.to_string()
    }
}

/// The words of `folded`, a text folded ([`fold`]): each run of
/// characters that are no ASCII other than its digits and small letters,
/// none of Latin-1 below "À" nor "×" and "÷", and none of the
/// punctuation, symbols, arrows and emoji (U+2000 to U+2BFF, U+3000 to
/// U+303F, U+FE10 to U+FE6F, U+FF00 to U+FF0F, U+1F000 to U+1FAFF and
/// U+FFFD). The same in both cores, so no table of Unicode decides it. As
/// the Dart core's `Grooming.words`.
pub fn words(folded: &str) -> Vec<String> {
    let mut out = Vec::new();
    let mut word = String::new();
    for c in folded.chars() {
        if word_char(c) {
            word.push(c);
        } else if !word.is_empty() {
            out.push(std::mem::take(&mut word));
        }
    }
    if !word.is_empty() {
        out.push(word);
    }
    out
}

/// Whether `c` is part of a word for [`words`].
fn word_char(c: char) -> bool {
    let c = u32::from(c);
    if c < 0x80 {
        return (0x30..=0x39).contains(&c) || (0x61..=0x7A).contains(&c);
    }
    c >= 0xC0
        && c != 0xD7
        && c != 0xF7
        && !(0x2000..=0x2BFF).contains(&c)
        && !(0x3000..=0x303F).contains(&c)
        && !(0xFE10..=0xFE6F).contains(&c)
        && !(0xFF00..=0xFF0F).contains(&c)
        && !(0x1F000..=0x1FAFF).contains(&c)
        && c != 0xFFFD
}

/// What the older versions and the subjects read of a Plain Note's text
/// (obf-1210): its text as it reads ([`Note::visible_text`]).
struct Text {
    /// Its lines, each without the blanks and control characters of
    /// ASCII at its ends, those left empty and those said before left
    /// out.
    lines: Vec<String>,
    /// `lines` as a set.
    line_set: HashSet<String>,
    /// Its first line folded ([`fold`]), its words ([`words`]) apart by
    /// one blank: what a title is compared by.
    title: String,
    /// The titles of the Notes its first line names it a copy of
    /// ([`uncopied`]): as it is and, for a conflict's copy, without the
    /// date at its end, those left empty out; none when it is named as no
    /// copy.
    copy_of: Vec<String>,
    /// Its tags in lower case, sorted and apart by a blank, when it has
    /// two or more; else `None`.
    tags: Option<String>,
}

impl Text {
    fn of(note: &Note) -> Text {
        let visible = note.visible_text();
        let mut lines = Vec::new();
        let mut line_set = HashSet::new();
        for line in visible
            .replace("\r\n", "\n")
            .replace('\r', "\n")
            .split('\n')
        {
            let line = trimmed(line);
            if !line.is_empty() && line_set.insert(line.to_string()) {
                lines.push(line.to_string());
            }
        }
        let name = lines.first().map(|line| fold(line)).unwrap_or_default();
        let title = words(&name).join(" ");
        let mut copy_of: Vec<String> = Vec::new();
        if let Some(base) = uncopied(&name) {
            // Only a conflict's copy has the date of the conflict at its end.
            let conflict = name.contains("conflict") || name.contains("konflikt");
            let mut stems = vec![base.clone()];
            if conflict {
                stems.push(undated(&base));
            }
            for stem in stems {
                let key = words(&stem).join(" ");
                if !key.is_empty() && !copy_of.contains(&key) {
                    copy_of.push(key);
                }
            }
        }
        let mut found: Vec<String> = tags_in(&note.text_format, &note.shown_text())
            .into_iter()
            .map(|tag| tag.tag)
            .collect();
        found.sort_by(|a, b| utf16_cmp(a, b));
        found.dedup();
        Text {
            lines,
            line_set,
            title,
            copy_of,
            tags: (found.len() >= 2).then(|| found.join(" ")),
        }
    }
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

    /// The kind Grooming reads `note` as: `plain`, a Checklist, a
    /// Shopping List, a Login or a Person (obf-1274); `None` for a Tally,
    /// a Session and a kind this version does not know, which Grooming
    /// leaves alone.
    fn kind_of(&self, note: &Note) -> Result<Option<&'static str>> {
        if Tallies::new(self.store).is_tally(&note.id)?
            || Sessions::new(self.store).is_session_note(&note.id)?
        {
            return Ok(None);
        }
        Ok(match note.list_kind.as_deref() {
            None => Some(PLAIN),
            Some(checklist_keys::CHECKLIST) => Some(checklist_keys::CHECKLIST),
            Some(shopping_keys::SHOPPING) => Some(shopping_keys::SHOPPING),
            Some(login_keys::LOGIN) => Some(login_keys::LOGIN),
            Some(person_keys::PERSON) => Some(person_keys::PERSON),
            Some(_) => None,
        })
    }

    /// Whether `note` may be merged or merged into for a group of `kind`
    /// (obf-1210): it takes part, is of that kind and, a Plain Note, of a
    /// text known here.
    fn fits(&mut self, note: &Note, kind: &str) -> Result<bool> {
        Ok(self.takes_part(note)?
            && self.kind_of(note)? == Some(kind)
            && (kind != PLAIN || note.text_editable))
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
        let mut kinds: HashMap<&str, &'static str> = HashMap::new();
        for note in notes {
            if let Some(kind) = self.kind_of(note)? {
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
        let persons = PersonNotes::new(s);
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
            let person = if kind == person_keys::PERSON {
                persons.by_note(&note.id)?
            } else {
                None
            };
            out.insert(
                note.id.clone(),
                Content::of(note, kind, &lines, login.as_ref(), person.as_ref()),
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
    /// whose text stays too, the Lines in their order, a Login's fields,
    /// its secrets among them, and a Person's fields (obf-1274), so that
    /// keeping one loses nothing.
    key: String,
    /// It holds nothing: no text as it reads, no photo, recording or
    /// file, no Line and no field of a Login; a Person never does.
    empty: bool,
    /// A Checklist with Lines, each of them checked.
    all_checked: bool,
    /// It has a photo, a recording or a file, or one removed whose text
    /// stays.
    blobs: bool,
    /// Its kind, as `Read::kind_of` names it.
    kind: &'static str,
}

impl Content {
    fn of(
        note: &Note,
        kind: &'static str,
        lines: &[Line],
        login: Option<&Login>,
        person: Option<&PersonNote>,
    ) -> Content {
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
        let person_fields = person.map(|p| {
            json!([
                p.prefix,
                p.given_name,
                p.middle_name,
                p.family_name,
                p.suffix,
                p.birthday.map(|b| b.value()),
                p.phones.iter().map(|x| x.to_json()).collect::<Vec<_>>(),
                p.emails.iter().map(|x| x.to_json()).collect::<Vec<_>>(),
                p.addresses.iter().map(|x| x.to_json()).collect::<Vec<_>>(),
                p.company,
                p.role,
                p.website,
                p.photo
            ])
        });
        let has_blobs = blobs.iter().any(|hashes| !hashes.is_empty());
        let mut key = vec![
            json!(kind),
            json!(note.text_format),
            json!(normal(&note.shown_text())),
            json!(blobs),
            json!(
                lines
                    .iter()
                    .map(|l| json!([l.text, l.checked, l.more]))
                    .collect::<Vec<_>>()
            ),
            json!(login_fields),
        ];
        key.extend(person_fields);
        let key = Value::Array(key).to_string();
        Content {
            key,
            empty: normal(&note.visible_text()).is_empty()
                && !has_blobs
                && lines.is_empty()
                && no_login
                && person.is_none(),
            all_checked: kind == checklist_keys::CHECKLIST
                && !lines.is_empty()
                && lines.iter().all(|l| l.checked),
            blobs: has_blobs,
            kind,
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
