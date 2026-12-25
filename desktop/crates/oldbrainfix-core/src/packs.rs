//! Packs (#164, ADR 0043), as the Dart core's `packs.dart` makes and
//! opens them: a file of copies of Notes picked from an Area, a Topic or
//! a Note, handed over through any messenger. The receiver keeps the
//! copies as their own, in new Areas and Topics; nothing links them
//! back, nothing updates or cancels them. A Pack is no Sent Item (one
//! Note, encrypted, owned by the sender) and no Share to an app.
//!
//! What a Note brings is what it is: its text and Sections, its kind
//! (the Lines of a Checklist unticked, a Shopping List's open with their
//! reappear times, a Tally's fields, a Session's pool, counts and rule,
//! an Account's IBAN, BIC, holder and currency), its Routines and
//! Reminders with their schedules, an open Frog, and those of its photos,
//! recordings, attached files (ADR 0047), Photo Texts, Transcripts and
//! Attachment Texts that are ticked; and the Relations "holds" between
//! two of the Pack's Notes (obf-1363). Never a Tally's entries, ticks,
//! check-offs, an Account's Transactions, card or Mine, its Capture
//! Context, its other Relations or its history.
//!
//! The file is one JSON object, keys sorted and no spaces, the same
//! bytes from both cores:
//! `{"pack":<payload>,"sig":<signature>,"type":"oldbrainfix-pack"}`.
//! `pack` is the payload as a string, `sig` is there only when the
//! payload carries the sender's Profile card ("Add my Profile"): the
//! signature of the Device that made the card over [`pack_bytes`] of the
//! payload. A later format writes `format`; only an absent one or the
//! whole number 1 is this version's (ADR 0034).

use std::cmp::Ordering;
use std::collections::{BTreeMap, BTreeSet, HashMap, HashSet};

use base64::Engine;
use base64::engine::general_purpose::STANDARD as BASE64;
use chrono::{DateTime, Datelike, NaiveDateTime, Timelike, Utc};
use serde_json::{Map, Value, json};

use crate::account_notes::{AccountFields, AccountNotes, AccountWhole, transaction_keys};
use crate::account_statements::AccountStatements;
use crate::cards::check_profile_card;
use crate::checklists::{
    Checklists, NewLine, keys as checklist_keys, order as line_order, write_line,
};
use crate::entry::{Entry, dart_iso};
use crate::file_text;
use crate::frogs::{Frogs, keys as frog_keys};
use crate::grooming::relinked_by;
use crate::logins::{LoginFields, Logins};
use crate::note_kinds::NoteKind;
use crate::notes::{Attachment, Note, Notes, keys as note_keys};
use crate::person_notes::{Birthday, PersonWhole, birthday_schedule};
use crate::person_settings::PersonSettings;
use crate::places::{Area, Places, keys as place_keys};
use crate::profile::Profile;
use crate::relations::{Relations, keys as relation_keys, kinds as relation_kinds};
use crate::routines::{OWN_SOUND_KIND, RingCopy, Routines, keys as routine_keys, write_ring_copy};
use crate::saturating::SaturatingAdd;
use crate::schedule::{Day, Frequency, Recurrence, Schedule, WallClock};
use crate::sent::{baked, object, times};
use crate::sessions::{SessionRule, Sessions, keys as session_keys};
use crate::shopping_lists::{Reappear, ShoppingLists, keys as shopping_keys};
use crate::signing::{SigningKey, verify_signature};
use crate::store::{Fields, Store};
use crate::tallies::{Tallies, Tally, TallyPeriod, keys as tally_keys};
use crate::tally_units::{TallyRule, decode_number, encode_number};
use crate::text_format::{self, StoredText};
use crate::transcript_prompts::dart_trim;
use crate::{Error, Result};

/// The file ending of a Pack.
pub const EXTENSION: &str = "obfpack";

/// The type a Pack is shared as.
pub const MIME_TYPE: &str = "application/vnd.oldbrainfix.pack";

/// What a Pack file says it is.
const PACK_TYPE: &str = "oldbrainfix-pack";

/// The format of a Pack this version writes; never written out.
const FORMAT: i64 = 1;

/// Field keys a Pack leaves in the log.
pub mod keys {
    /// On a Note a Pack brought, kept with "Claim as mine" unticked:
    /// `{"id":<Profile id>,"name":<name>}`, the sender the "From `<name>`"
    /// badge names. Null once the receiver removed the badge.
    pub const FROM: &str = "packFrom";
}

/// The bytes a Pack's signature covers: the payload as sent.
pub fn pack_bytes(payload: &str) -> Vec<u8> {
    format!("oldbrainfix:pack:{payload}").into_bytes()
}

/// The name the Pack `picked` goes by when written at `now`, local time
/// (obf-1370), as the Dart core's `packFileName`: what it was made from,
/// then the day and the minute, as `Groceries 2026-12-21 14-05.obfpack`.
/// One Note gives its title; Notes all in one Topic that Topic, all in
/// one Area that Area; else the first Note's title and "+N" for the
/// others. Characters a file name cannot hold are dropped; with nothing
/// left it is `oldbrainfix-pack`.
pub fn file_name(picked: &Pack, now: NaiveDateTime) -> String {
    let name = file_safe(&pack_title(picked));
    format!(
        "{} {}-{:02}-{:02} {:02}-{:02}.{EXTENSION}",
        if name.is_empty() {
            "oldbrainfix-pack"
        } else {
            &name
        },
        now.year(),
        now.month(),
        now.day(),
        now.hour(),
        now.minute()
    )
}

/// What `pack` was made from, as [`file_name`] names it.
fn pack_title(pack: &Pack) -> String {
    let notes: Vec<&PackNote> = pack.notes.iter().filter(|n| !n.outside).collect();
    let [first, rest @ ..] = notes.as_slice() else {
        return String::new();
    };
    if rest.is_empty() {
        return note_title(&first.text);
    }
    if notes.iter().all(|n| n.area == first.area)
        && let Some(area) = first.area.and_then(|a| pack.areas.get(a))
    {
        if notes.iter().all(|n| n.topic == first.topic)
            && let Some(topic) = first.topic.and_then(|t| area.topics.get(t))
        {
            return topic.clone();
        }
        return area.name.clone();
    }
    format!("{} +{}", note_title(&first.text), rest.len())
}

/// The first line of `text` with words, without a heading's `#`.
fn note_title(text: &str) -> String {
    text.split('\n')
        .map(|line| line.trim_start().trim_start_matches('#').trim())
        .find(|words| !words.is_empty())
        .unwrap_or_default()
        .to_string()
}

/// `title` without what a file name cannot hold, its spaces single, at
/// most 60 characters, and no dot or space at its end.
fn file_safe(title: &str) -> String {
    let mut kept = String::new();
    let mut space = false;
    for c in title.chars() {
        if c < ' ' || c == '\u{7f}' || "\\/:*?\"<>|".contains(c) {
            continue;
        }
        if c == ' ' {
            space = !kept.is_empty();
            continue;
        }
        if space {
            kept.push(' ');
        }
        space = false;
        kept.push(c);
    }
    let mut chars: Vec<char> = kept.chars().take(60).collect();
    while chars.last().is_some_and(|&c| c == ' ' || c == '.') {
        chars.pop();
    }
    chars.into_iter().collect()
}

/// Why a file was not opened as a Pack, the Dart core's exceptions.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PackError {
    /// No Pack this app can read: no JSON, damaged, or carrying a Profile
    /// whose signature does not hold over what it holds, as when it was
    /// changed after it was signed.
    NotAPack,
    /// A Pack of a format a later version of the app writes (ADR 0034):
    /// this app needs an update to open it.
    NeedsUpdate,
    /// A Pack carrying the Profile of a person the user blocked: it is
    /// not opened (Q471).
    FromBlocked,
}

impl PackError {
    /// The name the Dart core gives it.
    pub fn name(self) -> &'static str {
        match self {
            PackError::NotAPack => "NotAPack",
            PackError::NeedsUpdate => "PackNeedsUpdate",
            PackError::FromBlocked => "PackFromBlocked",
        }
    }
}

/// An Area of a Pack: its name and the names of its Topics the Pack's
/// Notes are filed into. Nothing else of the Area goes along (Q469).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PackArea {
    pub name: String,
    pub topics: Vec<String>,
}

/// A Section of a Pack's Note: its text, the format it is in and the
/// version of its structure; not when it was captured.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PackSection {
    pub text: String,
    pub format: String,
    pub version: i64,
}

/// A Line of a Pack's Checklist or Shopping List: its text, whether it is
/// under the Line above (a Checklist's), and its reappear time (a
/// Shopping List's). It arrives unticked, open.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PackLine {
    pub text: String,
    pub indent: bool,
    pub reappear: Option<Reappear>,
}

/// A field of a Pack's Tally: as set up, without a value.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PackField {
    pub name: String,
    pub unit: String,
    pub rule: TallyRule,
    /// The target as the log keeps it ([`encode_number`]), or none.
    pub target: Option<String>,
    pub hidden: bool,
    /// Whether it is a Check field (#264).
    pub check: bool,
    /// The index of the field among the Tally's fields this one
    /// multiplied (#200), or none.
    pub multiplies: Option<usize>,
}

/// A Session of a Pack's Note: its pool as the indices of the Pack's
/// Notes that are its Tallies, its counts and its rule.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PackSession {
    pub pool: Vec<usize>,
    pub count: i64,
    /// The count of a weekday (1 for Monday to 7 for Sunday) with its own.
    pub counts: BTreeMap<u32, i64>,
    pub rule: SessionRule,
}

/// A photo, a voice recording or an attached file of a Pack's Note: its
/// hash, whether its file goes along, its size then, and its Photo
/// Text, Transcript or Attachment Text; an attached file with its name,
/// media type and pages.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PackFile {
    pub hash: String,
    /// The file's bytes as the Pack carries them; none when the file
    /// stays out. On export they are read when the Pack is written.
    pub bytes: Option<Vec<u8>>,
    /// Whether the file goes along.
    pub has_file: bool,
    /// How many bytes the file has; 0 without it.
    pub size: usize,
    /// The Photo Text, Transcript or Attachment Text, or none when none
    /// goes along.
    pub text: Option<String>,
    /// An attached file's name and media type, as kept
    /// ([`crate::notes::clean_name`], [`crate::notes::clean_type`]);
    /// empty for a photo or a recording.
    pub name: String,
    pub media_type: String,
    /// How many pages an attached file has, when they were counted.
    pub pages: Option<u64>,
}

/// A Routine or Reminder of a Pack's Note: its schedule and its Ring
/// (obf-1259), a sound of one's own with its bytes.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PackRoutine {
    pub schedule: Schedule,
    /// Its Ring; `None` for none, as in a Pack of a version before.
    pub ring: Option<RingCopy>,
    /// The birthday a Person's birthday Routine follows
    /// ([`routine_keys::BIRTHDAY`], ADR 0076), as it is stored, on a
    /// Backup's Notes taken back and a Legacy space's Area taken over
    /// alone (obf-1390): no Pack's file writes or reads it. `None` for
    /// any other Routine and any other Pack.
    pub birthday: Option<String>,
}

impl PackRoutine {
    /// Whether it is a Reminder: its schedule happens once.
    pub fn once(&self) -> bool {
        self.schedule.once()
    }
}

/// A Note of a Pack.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PackNote {
    /// The index of its Area among the Pack's, none for none; and of its
    /// Topic among that Area's.
    pub area: Option<usize>,
    pub topic: Option<usize>,
    /// Whether a Session of the Pack brought it from outside what the
    /// Pack was made from: it shows under that Session.
    pub outside: bool,
    pub text: String,
    pub format: String,
    pub version: i64,
    pub sections: Vec<PackSection>,
    /// The Lines of its Checklist or Shopping List; none for neither.
    pub lines: Option<Vec<PackLine>>,
    pub shopping: bool,
    /// The fields of its Tally; empty for none.
    pub fields: Vec<PackField>,
    /// Its Tally's bar length (#264), none for a day as never set; and
    /// whether it counts in sets.
    pub bar: Option<TallyPeriod>,
    pub sets: bool,
    /// How many sets an entry of its Tally starts with (obf-1159), 2 to
    /// [`tally_keys::MAX_SETS`] while it counts in sets; `None` for none
    /// given, as an older app's Pack gives none.
    pub set_count: Option<usize>,
    pub session: Option<PackSession>,
    /// Its Routines and Reminders, as their schedules with their Rings.
    pub routines: Vec<PackRoutine>,
    /// Whether it carries an open Frog.
    pub frog: bool,
    pub photos: Vec<PackFile>,
    pub recordings: Vec<PackFile>,
    /// Its attached files (ADR 0047).
    pub attachments: Vec<PackFile>,
    /// The fields of its Login (obf-1200): the username and addresses,
    /// the password and one-time code only when the person said they go
    /// along; none for no Login.
    pub login: Option<LoginFields>,
    /// The bank details of its Account (obf-1363, ADR 0092): the IBAN,
    /// BIC, holder and currency, never Mine, its card or its
    /// Transactions; none for no Account.
    pub account: Option<AccountFields>,
    /// What of its Account a Backup's Notes taken back and a Legacy
    /// space's Area taken over bring beside `account` (obf-1383): Mine,
    /// its card and its Transactions. Only a Pack read here holds it: no
    /// Pack's file writes or reads it. `None` for any other Pack.
    pub whole: Option<AccountWhole>,
    /// What of its Person a Backup's Notes taken back and a Legacy
    /// space's Area taken over bring (obf-1382): that it is a Person, and
    /// its fields, or those a Note that was a Person once holds unseen
    /// (obf-1390). Only a Pack read here holds it: no Pack's file writes
    /// or reads it, so a Pack's file carries a Person as a Plain Note.
    /// `None` for any other Pack.
    pub person: Option<PersonWhole>,
    /// The id its Note has where a Backup's Notes are taken back or a
    /// Legacy space's Area is taken over (obf-1391): by it "Add" points an
    /// app link to it, in the text of another Note that comes along, and
    /// the order of the parts of another Note at its copy. No Pack's file
    /// writes or reads it. `None` for any other Pack.
    pub whole_id: Option<String>,
    /// The ids of the Notes its parts' order names
    /// ([`relation_keys::PARTS_ORDER`]), in their order, as it lies there,
    /// on the same two ways alone (obf-1391); empty for none and for any
    /// other Pack.
    pub parts_order: Vec<String>,
}

impl PackNote {
    /// The kind it is.
    pub fn kind(&self) -> NoteKind {
        if !self.fields.is_empty() {
            NoteKind::Tally
        } else if self.session.is_some() {
            NoteKind::Session
        } else if self.login.is_some() {
            NoteKind::Login
        } else if self.account.is_some() {
            NoteKind::Account
        } else if self.person.as_ref().is_some_and(|p| p.is_person) {
            NoteKind::Person
        } else if self.lines.is_none() {
            NoteKind::Plain
        } else if self.shopping {
            NoteKind::ShoppingList
        } else {
            NoteKind::Checklist
        }
    }
}

/// A Relation [`relation_kinds::HOLDS`] between two Notes of a Pack
/// (obf-1363, ADR 0092): the Person `from` holds the bank account `to`,
/// each the index of its Note among the Pack's. No other kind goes along
/// (ADR 0072). Ordered by `from`, then `to`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct PackRelation {
    pub from: usize,
    pub to: usize,
}

/// A Relation of any kind but [`relation_kinds::HOLDS`] between two Notes
/// of a Pack read from a Backup to take Notes back or from a Legacy space
/// to take an Area over (obf-1390), or one of [`relation_kinds::HOLDS`]
/// that has a note, for its note (obf-1391), as the Dart core's
/// `WholeRelation`: the Note `from` holds it to the Note `to`, each the
/// index of its Note among the Pack's, of `kind` with `note`, as the log
/// held it. No Pack's file writes or reads it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct WholeRelation {
    pub from: usize,
    pub to: usize,
    pub kind: String,
    pub note: String,
}

/// What a Pack holds: Areas, Notes, the Relations "holds" between them,
/// and the sender's Profile card when it says who it is from.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Pack {
    pub areas: Vec<PackArea>,
    pub notes: Vec<PackNote>,
    /// The Relations [`relation_kinds::HOLDS`] between its Notes, by
    /// `from` then `to`, each once (obf-1363).
    pub relations: Vec<PackRelation>,
    /// The Relations of every other kind between its Notes, and those of
    /// [`relation_kinds::HOLDS`] that have a note (obf-1391), by the Note
    /// holding them in the Pack's order, then their id (obf-1390). Only a
    /// Pack read here from a Backup or a Legacy space holds them: no
    /// Pack's file writes or reads them. Empty for any other Pack.
    pub whole_relations: Vec<WholeRelation>,
    /// The sender's Profile card, `<payload>.<signature>`, or none.
    pub card: Option<String>,
}

/// The keys of a Pack's items that are ticked.
pub type PackTicks = BTreeSet<String>;

/// What an item of a Pack's tree is.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PackItemKind {
    Area,
    Topic,
    Note,
    Photo,
    PhotoText,
    Recording,
    Transcript,
    /// An attached file (ADR 0047), and its Attachment Text.
    File,
    FileText,
    Routine,
    Reminder,
    Frog,
}

impl PackItemKind {
    /// The name the Dart core gives it.
    pub fn name(self) -> &'static str {
        match self {
            PackItemKind::Area => "area",
            PackItemKind::Topic => "topic",
            PackItemKind::Note => "note",
            PackItemKind::Photo => "photo",
            PackItemKind::PhotoText => "photoText",
            PackItemKind::Recording => "recording",
            PackItemKind::Transcript => "transcript",
            PackItemKind::File => "file",
            PackItemKind::FileText => "fileText",
            PackItemKind::Routine => "routine",
            PackItemKind::Reminder => "reminder",
            PackItemKind::Frog => "frog",
        }
    }
}

/// One item of a Pack's tree, ticked or not (Q468). An Area or a Topic
/// only groups the items under it; a Note's photos, recordings, their
/// texts, Routines, Reminders and Frog lie under it, and the Tallies a
/// Session brought from outside lie under the Session.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PackItem {
    /// The key it is ticked by ([`item_keys`]); `a<i>` and `a<i>.t<j>`
    /// for an Area and a Topic, which are never ticked.
    pub key: String,
    pub kind: PackItemKind,
    /// The Pack's Note it is or belongs to; none for an Area or a Topic.
    pub note: Option<usize>,
    /// The index of the photo, recording, Routine or Reminder.
    pub index: Option<usize>,
    /// How many bytes it adds to the Pack.
    pub size: usize,
    pub children: Vec<PackItem>,
}

impl PackItem {
    fn group(key: String, kind: PackItemKind, children: Vec<PackItem>) -> PackItem {
        PackItem {
            key,
            kind,
            note: None,
            index: None,
            size: 0,
            children,
        }
    }

    fn of(key: String, kind: PackItemKind, note: usize, index: Option<usize>, size: usize) -> Self {
        PackItem {
            key,
            kind,
            note: Some(note),
            index,
            size,
            children: Vec::new(),
        }
    }
}

/// The keys of Pack items: `n<i>` for the Pack's Note i, `n<i>.p<j>` and
/// `n<i>.pt<j>` for its photo j and that photo's text, `n<i>.a<j>` and
/// `n<i>.at<j>` for a recording and its Transcript, `n<i>.d<j>` and
/// `n<i>.dt<j>` for an attached file and its Attachment Text,
/// `n<i>.r<j>` for its Routine or Reminder j, `n<i>.f` for its Frog.
pub mod item_keys {
    pub fn note(i: usize) -> String {
        format!("n{i}")
    }

    pub fn photo(i: usize, j: usize) -> String {
        format!("n{i}.p{j}")
    }

    pub fn photo_text(i: usize, j: usize) -> String {
        format!("n{i}.pt{j}")
    }

    pub fn recording(i: usize, j: usize) -> String {
        format!("n{i}.a{j}")
    }

    pub fn transcript(i: usize, j: usize) -> String {
        format!("n{i}.at{j}")
    }

    pub fn file(i: usize, j: usize) -> String {
        format!("n{i}.d{j}")
    }

    pub fn file_text(i: usize, j: usize) -> String {
        format!("n{i}.dt{j}")
    }

    pub fn routine(i: usize, j: usize) -> String {
        format!("n{i}.r{j}")
    }

    pub fn frog(i: usize) -> String {
        format!("n{i}.f")
    }
}

/// How many characters `bytes` take as base64.
fn base64_length(bytes: usize) -> usize {
    bytes.div_ceil(3).saturating_mul(4)
}

impl Pack {
    /// How many of its Notes are Logins (obf-1200): exporting it asks
    /// whether their passwords and one-time codes go along while it is
    /// more than 0.
    pub fn logins(&self) -> usize {
        self.notes.iter().filter(|n| n.login.is_some()).count()
    }

    /// The tree of the Pack (Q468, Q459): its Areas, each with the Notes
    /// filed into it alone and then its Topics with theirs, then the
    /// Notes of no Area; under each Note its photos, each with its Photo
    /// Text, its recordings, each with its Transcript, its Routines and
    /// Reminders and its Frog; under a Session the Tallies it brought
    /// from outside, and under a Tally its own items. A Note shows where
    /// its Area and Topic say; one brought from outside only under the
    /// Sessions that pick it.
    pub fn tree(&self) -> Vec<PackItem> {
        let shown: Vec<(usize, &PackNote)> = self
            .notes
            .iter()
            .enumerate()
            .filter(|(_, n)| !n.outside)
            .collect();
        let mut out = Vec::new();
        for (a, area) in self.areas.iter().enumerate() {
            if !shown.iter().any(|(_, n)| n.area == Some(a)) {
                continue;
            }
            let mut children: Vec<PackItem> = shown
                .iter()
                .filter(|(_, n)| n.area == Some(a) && n.topic.is_none())
                .map(|&(i, n)| self.note_item(i, n, &HashSet::new()))
                .collect();
            for t in 0..area.topics.len() {
                let of_topic: Vec<PackItem> = shown
                    .iter()
                    .filter(|(_, n)| n.area == Some(a) && n.topic == Some(t))
                    .map(|&(i, n)| self.note_item(i, n, &HashSet::new()))
                    .collect();
                if !of_topic.is_empty() {
                    children.push(PackItem::group(
                        format!("a{a}.t{t}"),
                        PackItemKind::Topic,
                        of_topic,
                    ));
                }
            }
            out.push(PackItem::group(
                format!("a{a}"),
                PackItemKind::Area,
                children,
            ));
        }
        for (i, n) in shown {
            if n.area.is_none() {
                out.push(self.note_item(i, n, &HashSet::new()));
            }
        }
        out
    }

    /// The item of the Note `i`, `note`, with the items under it; a Tally
    /// its Session brought from outside under it unless `seen` holds it.
    fn note_item(&self, i: usize, note: &PackNote, seen: &HashSet<usize>) -> PackItem {
        let mut children = Vec::new();
        for (j, p) in note.photos.iter().enumerate() {
            if p.has_file {
                let key = item_keys::photo(i, j);
                let size = base64_length(p.size);
                children.push(PackItem::of(key, PackItemKind::Photo, i, Some(j), size));
            }
            if let Some(text) = &p.text {
                let key = item_keys::photo_text(i, j);
                children.push(PackItem::of(
                    key,
                    PackItemKind::PhotoText,
                    i,
                    Some(j),
                    text.len(),
                ));
            }
        }
        for (j, a) in note.recordings.iter().enumerate() {
            if a.has_file {
                let key = item_keys::recording(i, j);
                let size = base64_length(a.size);
                children.push(PackItem::of(key, PackItemKind::Recording, i, Some(j), size));
            }
            if let Some(text) = &a.text {
                let key = item_keys::transcript(i, j);
                children.push(PackItem::of(
                    key,
                    PackItemKind::Transcript,
                    i,
                    Some(j),
                    text.len(),
                ));
            }
        }
        for (j, d) in note.attachments.iter().enumerate() {
            if d.has_file {
                let key = item_keys::file(i, j);
                let size = base64_length(d.size);
                children.push(PackItem::of(key, PackItemKind::File, i, Some(j), size));
            }
            if let Some(text) = &d.text {
                let key = item_keys::file_text(i, j);
                children.push(PackItem::of(
                    key,
                    PackItemKind::FileText,
                    i,
                    Some(j),
                    text.len(),
                ));
            }
        }
        for (j, r) in note.routines.iter().enumerate() {
            let kind = if r.once() {
                PackItemKind::Reminder
            } else {
                PackItemKind::Routine
            };
            let own = r.ring.as_ref().filter(|ring| ring.own.is_some());
            // Without bytes to read, its JSON is always written.
            let size = routine_json(r, None)
                .map_or(0, |json| json.to_string().len())
                .saturating_add(own.map_or(0, |ring| base64_length(ring.size)));
            children.push(PackItem::of(
                item_keys::routine(i, j),
                kind,
                i,
                Some(j),
                size,
            ));
        }
        if note.frog {
            children.push(PackItem::of(
                item_keys::frog(i),
                PackItemKind::Frog,
                i,
                None,
                FROG_JSON.len(),
            ));
        }
        if let Some(session) = &note.session {
            for t in &session.pool {
                if let Some(tally) = self.notes.get(*t)
                    && tally.outside
                    && !seen.contains(t)
                {
                    let mut further = seen.clone();
                    further.insert(i);
                    children.push(self.note_item(*t, tally, &further));
                }
            }
        }
        PackItem {
            key: item_keys::note(i),
            kind: PackItemKind::Note,
            note: Some(i),
            index: None,
            size: note_json(note, None).map_or(0, |n| n.to_string().len()),
            children,
        }
    }

    /// The keys of every item that can be ticked: "Tick all".
    pub fn all_keys(&self) -> PackTicks {
        let mut out = PackTicks::new();
        for (i, note) in self.notes.iter().enumerate() {
            out.insert(item_keys::note(i));
            for (j, p) in note.photos.iter().enumerate() {
                if p.has_file {
                    out.insert(item_keys::photo(i, j));
                }
                if p.text.is_some() {
                    out.insert(item_keys::photo_text(i, j));
                }
            }
            for (j, a) in note.recordings.iter().enumerate() {
                if a.has_file {
                    out.insert(item_keys::recording(i, j));
                }
                if a.text.is_some() {
                    out.insert(item_keys::transcript(i, j));
                }
            }
            for (j, d) in note.attachments.iter().enumerate() {
                if d.has_file {
                    out.insert(item_keys::file(i, j));
                }
                if d.text.is_some() {
                    out.insert(item_keys::file_text(i, j));
                }
            }
            for j in 0..note.routines.len() {
                out.insert(item_keys::routine(i, j));
            }
            if note.frog {
                out.insert(item_keys::frog(i));
            }
        }
        out
    }

    /// What is ticked when an export starts (Q468): everything but the
    /// Reminders, the photos, the recordings and the attached files.
    pub fn export_ticks(&self) -> PackTicks {
        let mut out = PackTicks::new();
        for (i, note) in self.notes.iter().enumerate() {
            out.insert(item_keys::note(i));
            for (j, p) in note.photos.iter().enumerate() {
                if p.text.is_some() {
                    out.insert(item_keys::photo_text(i, j));
                }
            }
            for (j, a) in note.recordings.iter().enumerate() {
                if a.text.is_some() {
                    out.insert(item_keys::transcript(i, j));
                }
            }
            for (j, d) in note.attachments.iter().enumerate() {
                if d.text.is_some() {
                    out.insert(item_keys::file_text(i, j));
                }
            }
            for (j, r) in note.routines.iter().enumerate() {
                if !r.once() {
                    out.insert(item_keys::routine(i, j));
                }
            }
            if note.frog {
                out.insert(item_keys::frog(i));
            }
        }
        out
    }

    /// What is ticked when a Backup is opened to take Notes back from it
    /// (#285), as the Dart core's `backupTicks`: no Note, and everything
    /// under each, so a Note ticked comes back whole, its photos and
    /// recordings with it.
    pub fn backup_ticks(&self) -> PackTicks {
        let mut out = self.all_keys();
        for i in 0..self.notes.len() {
            out.remove(&item_keys::note(i));
        }
        out
    }

    /// `ticks` with the item `key` ticked `on`, as the Session rule says
    /// (Q458): ticking a Session ticks the Tallies of its pool; unticking
    /// a Tally takes it out of the pool of each Session, and a Session
    /// left with none of its pool ticked is unticked too.
    pub fn tick(&self, ticks: &PackTicks, key: &str, on: bool) -> PackTicks {
        let mut out = ticks.clone();
        let i = self.note_of(key);
        if on {
            out.insert(key.to_string());
            if let Some(session) = i
                .and_then(|i| self.notes.get(i))
                .and_then(|n| n.session.as_ref())
            {
                for t in &session.pool {
                    out.insert(item_keys::note(*t));
                }
            }
            return out;
        }
        out.remove(key);
        let Some(i) = i else {
            return out;
        };
        for (s, note) in self.notes.iter().enumerate() {
            let Some(session) = &note.session else {
                continue;
            };
            if !session.pool.contains(&i) {
                continue;
            }
            if !session
                .pool
                .iter()
                .any(|t| out.contains(&item_keys::note(*t)))
            {
                out.remove(&item_keys::note(s));
            }
        }
        out
    }

    /// The Note whose own item `key` is, `n<i>`; none for anything else.
    fn note_of(&self, key: &str) -> Option<usize> {
        let digits = key.strip_prefix('n')?;
        if digits.is_empty() || !digits.bytes().all(|b| b.is_ascii_digit()) {
            return None;
        }
        let i: usize = digits.parse().ok()?;
        (i < self.notes.len()).then_some(i)
    }

    /// How many bytes the Pack has with `ticks` (Q470): each ticked Note
    /// with its ticked items, as [`Pack::tree`] sizes them.
    pub fn size(&self, ticks: &PackTicks) -> usize {
        fn walk(
            item: &PackItem,
            counts: bool,
            ticks: &PackTicks,
            counted: &mut HashSet<String>,
            total: &mut usize,
        ) {
            // A Note under two Sessions counts once.
            if item.kind == PackItemKind::Note && !counted.insert(item.key.clone()) {
                return;
            }
            let ticked = match item.kind {
                PackItemKind::Area | PackItemKind::Topic => true,
                PackItemKind::Note => ticks.contains(&item.key),
                _ => counts && ticks.contains(&item.key),
            };
            if ticked {
                *total = (*total).saturating_add(item.size);
            }
            let under = if item.kind == PackItemKind::Note {
                ticked
            } else {
                counts
            };
            for child in &item.children {
                walk(child, under, ticks, counted, total);
            }
        }
        let mut total = 0;
        let mut counted = HashSet::new();
        for item in self.tree() {
            walk(&item, true, ticks, &mut counted, &mut total);
        }
        total
    }

    /// The Pack as `ticks` picks from it: the ticked Notes, each with its
    /// ticked items, a file without its text or a text without its file
    /// as ticked; a Session's pool only its ticked Tallies, and a Session
    /// with none left out (the core needs at least one); the Areas and
    /// Topics the Notes kept are filed into, in their order; a Relation
    /// "holds" only when both of its Notes are kept (obf-1363), and so a
    /// Relation of another kind (obf-1390).
    pub fn picked(&self, ticks: &PackTicks) -> Pack {
        let ticked = |i: usize| ticks.contains(&item_keys::note(i));
        // A Session with none of its pool ticked goes neither.
        let kept: Vec<(usize, &PackNote)> = self
            .notes
            .iter()
            .enumerate()
            .filter(|(i, _)| ticked(*i))
            .filter(|(_, n)| {
                n.session
                    .as_ref()
                    .is_none_or(|s| s.pool.iter().any(|t| ticked(*t)))
            })
            .collect();
        let new_index: HashMap<usize, usize> =
            kept.iter().enumerate().map(|(n, (i, _))| (*i, n)).collect();
        let mut area_index: HashMap<usize, usize> = HashMap::new();
        let mut topic_index: HashMap<(usize, usize), usize> = HashMap::new();
        let mut areas: Vec<PackArea> = Vec::new();
        for (_, note) in &kept {
            // Opening a Pack refuses a Note filed into an Area or Topic it
            // does not hold; were one here, it would go filed nowhere.
            let Some((a, area)) = note.area.and_then(|a| Some((a, self.areas.get(a)?))) else {
                continue;
            };
            let at = *area_index.entry(a).or_insert_with(|| {
                areas.push(PackArea {
                    name: area.name.clone(),
                    topics: Vec::new(),
                });
                areas.len().saturating_sub(1)
            });
            if let Some(t) = note.topic
                && let Some(topic) = area.topics.get(t)
                && let Some(kept_area) = areas.get_mut(at)
            {
                topic_index.entry((a, t)).or_insert_with(|| {
                    kept_area.topics.push(topic.clone());
                    kept_area.topics.len().saturating_sub(1)
                });
            }
        }
        let pooled: HashSet<usize> = kept
            .iter()
            .filter_map(|(_, n)| n.session.as_ref())
            .flat_map(|s| s.pool.iter().copied())
            .filter(|t| new_index.contains_key(t))
            .collect();
        let file = |f: &PackFile, with_file: bool, with_text: bool| -> Option<PackFile> {
            let has_file = with_file && f.has_file;
            let out = PackFile {
                hash: f.hash.clone(),
                bytes: if with_file { f.bytes.clone() } else { None },
                has_file,
                size: if has_file { f.size } else { 0 },
                text: if with_text { f.text.clone() } else { None },
                name: f.name.clone(),
                media_type: f.media_type.clone(),
                pages: f.pages,
            };
            (out.has_file || out.text.is_some()).then_some(out)
        };
        let notes = kept
            .iter()
            .map(|&(i, n)| PackNote {
                area: n.area.and_then(|a| area_index.get(&a).copied()),
                topic: match (n.area, n.topic) {
                    (Some(a), Some(t)) => topic_index.get(&(a, t)).copied(),
                    _ => None,
                },
                outside: n.outside && pooled.contains(&i),
                text: n.text.clone(),
                format: n.format.clone(),
                version: n.version,
                sections: n.sections.clone(),
                lines: n.lines.clone(),
                shopping: n.shopping,
                fields: n.fields.clone(),
                bar: n.bar,
                sets: n.sets,
                set_count: n.set_count,
                session: n.session.as_ref().map(|s| PackSession {
                    pool: s
                        .pool
                        .iter()
                        .filter_map(|t| new_index.get(t).copied())
                        .collect(),
                    count: s.count,
                    counts: s.counts.clone(),
                    rule: s.rule,
                }),
                routines: n
                    .routines
                    .iter()
                    .enumerate()
                    .filter(|(j, _)| ticks.contains(&item_keys::routine(i, *j)))
                    .map(|(_, r)| r.clone())
                    .collect(),
                frog: n.frog && ticks.contains(&item_keys::frog(i)),
                photos: n
                    .photos
                    .iter()
                    .enumerate()
                    .filter_map(|(j, p)| {
                        file(
                            p,
                            ticks.contains(&item_keys::photo(i, j)),
                            ticks.contains(&item_keys::photo_text(i, j)),
                        )
                    })
                    .collect(),
                recordings: n
                    .recordings
                    .iter()
                    .enumerate()
                    .filter_map(|(j, a)| {
                        file(
                            a,
                            ticks.contains(&item_keys::recording(i, j)),
                            ticks.contains(&item_keys::transcript(i, j)),
                        )
                    })
                    .collect(),
                attachments: n
                    .attachments
                    .iter()
                    .enumerate()
                    .filter_map(|(j, d)| {
                        file(
                            d,
                            ticks.contains(&item_keys::file(i, j)),
                            ticks.contains(&item_keys::file_text(i, j)),
                        )
                    })
                    .collect(),
                login: n.login.clone(),
                account: n.account.clone(),
                whole: n.whole.clone(),
                person: n.person.clone(),
                whole_id: n.whole_id.clone(),
                parts_order: n.parts_order.clone(),
            })
            .collect();
        let relations = self
            .relations
            .iter()
            .filter_map(|r| {
                Some(PackRelation {
                    from: *new_index.get(&r.from)?,
                    to: *new_index.get(&r.to)?,
                })
            })
            .collect();
        // So does a Relation of another kind (obf-1390).
        let whole_relations = self
            .whole_relations
            .iter()
            .filter_map(|r| {
                Some(WholeRelation {
                    from: *new_index.get(&r.from)?,
                    to: *new_index.get(&r.to)?,
                    kind: r.kind.clone(),
                    note: r.note.clone(),
                })
            })
            .collect();
        Pack {
            areas,
            notes,
            relations,
            whole_relations,
            card: self.card.clone(),
        }
    }
}

// ------------------------------------------------------------ the bytes

const FROG_JSON: &str = "true";

/// Reads the bytes of a `kind` (`photo`, `audio` or `file`) file by its
/// hash.
pub type BytesOf<'a> = dyn Fn(&str, &str) -> Option<Vec<u8>> + 'a;

/// The size of the bytes of the `kind` (`photo`, `audio` or `file`) file
/// `hash` held, none for none.
pub type SizeOf<'a> = dyn Fn(&str, &str) -> Option<usize> + 'a;

/// [`Store::pack_of_everything`]'s Pack, as the Dart core's record.
#[derive(Debug, Clone)]
pub struct EverythingPack {
    pub pack: Pack,
    /// The indices of the Notes that lay in the trash.
    pub trashed: BTreeSet<usize>,
    /// The Areas of `closed` whose Notes stayed out.
    pub left_out: BTreeSet<String>,
}

/// A Routine or Reminder as the payload holds it, keys sorted: its Ring,
/// with the bytes of a sound of one's own read by `bytes_of` when the Pack
/// holds none yet, or without them for no `bytes_of`, to count its size
/// (obf-1259); then its schedule.
fn routine_json(r: &PackRoutine, bytes_of: Option<&BytesOf>) -> Result<Value> {
    let s = &r.schedule;
    let mut pairs = Vec::new();
    if let Some(ring) = r.ring.as_ref().filter(|ring| !ring.later) {
        let ring = match bytes_of {
            Some(bytes_of) => ring.to_json(true, &|hash| bytes_of(OWN_SOUND_KIND, hash))?,
            None => ring.to_json(false, &|_| None)?,
        };
        pairs.push(("ring", ring));
    }
    if let Some(rule) = &s.rule {
        pairs.push(("rule", json!(rule.format())));
    }
    pairs.push(("start", json!(s.start.to_string())));
    pairs.push(("times", json!(times(s))));
    Ok(object(pairs))
}

/// A Note as the payload holds it, keys sorted; with `files` its photos
/// and recordings, its Routines, Frog and whether it is from outside,
/// the bytes of its files read by `files` when the Pack holds none yet.
fn note_json(n: &PackNote, files: Option<&BytesOf>) -> Result<Value> {
    let files_json = |list: &[PackFile], kind: &str, bytes_of: &BytesOf| -> Result<Value> {
        let mut out = Vec::new();
        for f in list {
            let mut pairs = Vec::new();
            if f.has_file {
                let bytes = match &f.bytes {
                    Some(bytes) => bytes.clone(),
                    None => bytes_of(kind, &f.hash)
                        .ok_or_else(|| Error::Invalid(format!("no bytes of {kind} {}", f.hash)))?,
                };
                pairs.push(("bytes", json!(BASE64.encode(bytes))));
            }
            pairs.push(("hash", json!(f.hash)));
            if kind == "file" {
                pairs.push(("name", json!(f.name)));
                if let Some(pages) = f.pages {
                    pairs.push(("pages", json!(pages)));
                }
            }
            if let Some(text) = &f.text {
                pairs.push(("text", json!(text)));
            }
            if kind == "file" {
                pairs.push(("type", json!(f.media_type)));
            }
            out.push(object(pairs));
        }
        Ok(Value::Array(out))
    };
    let mut pairs = Vec::new();
    if let Some(account) = &n.account {
        pairs.push(("account", account.to_json()));
    }
    if let Some(area) = n.area {
        pairs.push(("area", json!(area)));
    }
    if let Some(bytes_of) = files
        && !n.attachments.is_empty()
    {
        pairs.push(("attachments", files_json(&n.attachments, "file", bytes_of)?));
    }
    if !n.fields.is_empty()
        && let Some(bar) = n.bar
    {
        pairs.push(("bar", json!(bar.name())));
    }
    if !n.fields.is_empty() {
        let fields = n
            .fields
            .iter()
            .map(|f| {
                let mut field = Vec::new();
                if f.check {
                    field.push(("check", json!(true)));
                }
                if f.hidden {
                    field.push(("hidden", json!(true)));
                }
                if let Some(m) = f.multiplies {
                    field.push(("multiplies", json!(m)));
                }
                field.push(("name", json!(f.name)));
                field.push(("rule", json!(f.rule.name())));
                if let Some(target) = &f.target {
                    field.push(("target", json!(target)));
                }
                field.push(("unit", json!(f.unit)));
                object(field)
            })
            .collect();
        pairs.push(("fields", Value::Array(fields)));
    }
    pairs.push(("format", json!(n.format)));
    if files.is_some() && n.frog {
        pairs.push(("frog", json!(true)));
    }
    if let Some(lines) = &n.lines {
        let lines = lines
            .iter()
            .map(|l| {
                let mut line = Vec::new();
                if l.indent {
                    line.push(("indent", json!(true)));
                }
                if let Some(r) = l.reappear {
                    line.push(("reappear", json!(r.code())));
                }
                line.push(("text", json!(l.text)));
                object(line)
            })
            .collect();
        pairs.push(("lines", Value::Array(lines)));
        let list = if n.shopping {
            shopping_keys::SHOPPING
        } else {
            checklist_keys::CHECKLIST
        };
        pairs.push(("list", json!(list)));
    }
    if let Some(login) = &n.login {
        pairs.push(("login", login.to_json()));
    }
    if let Some(bytes_of) = files {
        if n.outside {
            pairs.push(("outside", json!(true)));
        }
        if !n.photos.is_empty() {
            pairs.push(("photos", files_json(&n.photos, "photo", bytes_of)?));
        }
        if !n.recordings.is_empty() {
            pairs.push(("recordings", files_json(&n.recordings, "audio", bytes_of)?));
        }
        if !n.routines.is_empty() {
            let routines = n
                .routines
                .iter()
                .map(|r| routine_json(r, Some(bytes_of)))
                .collect::<Result<_>>()?;
            pairs.push(("routines", Value::Array(routines)));
        }
    }
    if !n.sections.is_empty() {
        let sections = n
            .sections
            .iter()
            .map(|s| {
                let mut section = vec![("format", json!(s.format)), ("text", json!(s.text))];
                if s.version != text_format::VERSION {
                    section.push(("v", json!(s.version)));
                }
                object(section)
            })
            .collect();
        pairs.push(("sections", Value::Array(sections)));
    }
    if let Some(s) = &n.session {
        let mut session = vec![("count", json!(s.count))];
        if !s.counts.is_empty() {
            let mut counts = Map::new();
            for (d, c) in &s.counts {
                counts.insert(d.to_string(), json!(c));
            }
            session.push(("counts", Value::Object(counts)));
        }
        session.push(("pool", json!(s.pool)));
        session.push(("rule", json!(s.rule.name())));
        pairs.push(("session", object(session)));
    }
    if !n.fields.is_empty() && n.sets {
        if let Some(count) = n.set_count {
            pairs.push(("setCount", json!(count)));
        }
        pairs.push(("sets", json!(true)));
    }
    pairs.push(("text", json!(n.text)));
    if let Some(topic) = n.topic {
        pairs.push(("topic", json!(topic)));
    }
    if n.version != text_format::VERSION {
        pairs.push(("v", json!(n.version)));
    }
    Ok(object(pairs))
}

/// The payload of `pack`, keys sorted and no spaces; its Relations
/// "holds" as `{"from":<i>,"kind":"oldbrainfix.holds","to":<j>}`, none
/// written while it has none (obf-1363).
fn payload(pack: &Pack, bytes_of: &BytesOf) -> Result<String> {
    let areas = pack
        .areas
        .iter()
        .map(|a| object(vec![("name", json!(a.name)), ("topics", json!(a.topics))]))
        .collect();
    let notes = pack
        .notes
        .iter()
        .map(|n| note_json(n, Some(bytes_of)))
        .collect::<Result<Vec<_>>>()?;
    let mut pairs = vec![
        ("areas", Value::Array(areas)),
        ("notes", Value::Array(notes)),
    ];
    if let Some(card) = &pack.card {
        pairs.push(("profile", json!(card)));
    }
    if !pack.relations.is_empty() {
        let relations = pack
            .relations
            .iter()
            .map(|r| {
                object(vec![
                    ("from", json!(r.from)),
                    ("kind", json!(relation_kinds::HOLDS)),
                    ("to", json!(r.to)),
                ])
            })
            .collect();
        pairs.push(("relations", Value::Array(relations)));
    }
    Ok(object(pairs).to_string())
}

/// The file of `pack`, as it is: signed by `key` when it carries a
/// Profile card, the card `key`'s Device made. The bytes of its files
/// are read with `bytes_of` where the Pack holds none.
pub fn encode_pack(pack: &Pack, key: Option<&SigningKey>, bytes_of: &BytesOf) -> Result<Vec<u8>> {
    let payload = payload(pack, bytes_of)?;
    let mut pairs = vec![("pack", json!(payload))];
    if pack.card.is_some() {
        let key = key.ok_or_else(|| Error::Invalid("a Pack with a Profile is signed".into()))?;
        pairs.push(("sig", json!(key.sign(&pack_bytes(&payload)))));
    }
    pairs.push(("type", json!(PACK_TYPE)));
    Ok(object(pairs).to_string().into_bytes())
}

/// The JSON object of the file `bytes` when it says it is a Pack, of any
/// format; none for anything else.
fn pack_json(bytes: &[u8]) -> Option<Map<String, Value>> {
    if !starts_like_json(bytes) {
        return None;
    }
    match serde_json::from_slice(bytes).ok()? {
        Value::Object(map) if map.get("type").and_then(Value::as_str) == Some(PACK_TYPE) => {
            Some(map)
        }
        _ => None,
    }
}

/// Whether the first byte of `bytes` that is no blank opens a JSON
/// object, as a Pack's file does: its first bytes are enough to tell.
pub fn starts_like_json(bytes: &[u8]) -> bool {
    bytes
        .iter()
        .find(|b| !matches!(b, b' ' | b'\t' | b'\n' | b'\r'))
        .is_some_and(|b| *b == b'{')
}

/// Whether `bytes` are a Pack rather than a Sent Item, a Profile card
/// file or a bundle, in a format this version reads or a later one.
pub fn looks_like_pack(bytes: &[u8]) -> bool {
    pack_json(bytes).is_some()
}

// What follows reads a payload as the Dart core's `_parse` does: `None`
// is "no Pack". A value that is JSON `null` counts as absent, one of
// another type than asked is no Pack.

/// The value of `key` in `json`; none when absent or null.
fn present<'a>(json: &'a Map<String, Value>, key: &str) -> Option<&'a Value> {
    json.get(key).filter(|v| !v.is_null())
}

/// The text of `key`: `Some(None)` when absent, `None` when no text.
fn optional_str<'a>(json: &'a Map<String, Value>, key: &str) -> Option<Option<&'a str>> {
    match present(json, key) {
        None => Some(None),
        Some(v) => v.as_str().map(Some),
    }
}

fn optional_bool(json: &Map<String, Value>, key: &str) -> Option<Option<bool>> {
    match present(json, key) {
        None => Some(None),
        Some(v) => v.as_bool().map(Some),
    }
}

/// The whole number of `key`, as Dart's `is int` takes it.
fn optional_int(json: &Map<String, Value>, key: &str) -> Option<Option<i64>> {
    match present(json, key) {
        None => Some(None),
        Some(v) => v.as_i64().map(Some),
    }
}

fn optional_list<'a>(json: &'a Map<String, Value>, key: &str) -> Option<&'a [Value]> {
    match present(json, key) {
        None => Some(&[]),
        Some(v) => v.as_array().map(Vec::as_slice),
    }
}

/// An index of `key`: none when absent, no Pack when negative.
fn index(json: &Map<String, Value>, key: &str) -> Option<Option<usize>> {
    match optional_int(json, key)? {
        None => Some(None),
        Some(v) => usize::try_from(v).ok().map(Some),
    }
}

fn format_of(json: &Map<String, Value>) -> Option<String> {
    Some(
        optional_str(json, "format")?
            .unwrap_or(text_format::PLAIN)
            .to_string(),
    )
}

fn version_of(json: &Map<String, Value>) -> Option<i64> {
    let v = optional_int(json, "v")?.unwrap_or(text_format::VERSION);
    (v >= 1).then_some(v)
}

/// A number as Dart's `int.tryParse` reads it: blanks around it, an
/// optional sign, then decimal digits, or hexadecimal ones after `0x`.
fn dart_int(text: &str) -> Option<i64> {
    let text = dart_trim(text);
    let (negative, rest) = match text.as_bytes().first() {
        Some(b'-') => (true, text.get(1..).unwrap_or_default()),
        Some(b'+') => (false, text.get(1..).unwrap_or_default()),
        _ => (false, text),
    };
    let (radix, digits) = match rest.strip_prefix("0x").or_else(|| rest.strip_prefix("0X")) {
        Some(hex) => (16, hex),
        None => (10, rest),
    };
    if digits.is_empty() || !digits.chars().all(|c| c.is_digit(radix)) {
        return None;
    }
    let value = i64::from_str_radix(digits, radix).ok()?;
    Some(if negative {
        value.saturating_neg()
    } else {
        value
    })
}

/// The bytes of `text` as Dart's `base64.decode` reads it: the standard
/// or the URL-safe alphabet, padded with `=` or `%3D` to a multiple of
/// four; none for anything else.
fn dart_base64(text: &str) -> Option<Vec<u8>> {
    if !text.is_ascii() {
        return None;
    }
    let normal = text
        .replace("%3D", "=")
        .replace("%3d", "=")
        .replace('-', "+")
        .replace('_', "/");
    BASE64.decode(normal).ok()
}

/// The Pack the payload `text` holds; none when it is none.
#[cfg(test)]
fn parse(text: &str) -> Option<Pack> {
    let json = payload_json(text)?;
    pack_of(&json, optional_str(&json, "profile")?)
}

/// The JSON object of the payload `text`; none when it is none.
fn payload_json(text: &str) -> Option<Map<String, Value>> {
    match serde_json::from_str(text).ok()? {
        Value::Object(map) => Some(map),
        _ => None,
    }
}

/// The Pack the payload `json` holds, its card `card` read already;
/// none when it is none.
fn pack_of(json: &Map<String, Value>, card: Option<&str>) -> Option<Pack> {
    let areas = json.get("areas")?.as_array()?;
    let notes = json.get("notes")?.as_array()?;
    let out = Pack {
        areas: areas.iter().map(area).collect::<Option<_>>()?,
        notes: notes.iter().map(note).collect::<Option<_>>()?,
        relations: relations(json, notes.len())?,
        // Never from a file: a Pack is anybody's (obf-1390).
        whole_relations: Vec::new(),
        card: card.map(str::to_string),
    };
    check(&out).then_some(out)
}

/// The Relations "holds" of the payload `json` between its `count` Notes
/// (obf-1363), by `from` then `to`, each once; an entry of another kind
/// is left for a later version. None when `relations` is no list, an
/// entry no object, or one of the kind "holds" names no Note of the Pack
/// by `from` or `to`, or the same by both.
fn relations(json: &Map<String, Value>, count: usize) -> Option<Vec<PackRelation>> {
    let mut out = BTreeSet::new();
    for r in optional_list(json, "relations")? {
        let r = r.as_object()?;
        if r.get("kind").and_then(Value::as_str) != Some(relation_kinds::HOLDS) {
            continue;
        }
        let at = |key: &str| {
            r.get(key)
                .and_then(Value::as_i64)
                .and_then(|i| usize::try_from(i).ok())
                .filter(|i| *i < count)
        };
        let (from, to) = (at("from")?, at("to")?);
        if from == to {
            return None;
        }
        out.insert(PackRelation { from, to });
    }
    Some(out.into_iter().collect())
}

/// Whether every index of `pack` points at something.
fn check(pack: &Pack) -> bool {
    pack.notes.iter().all(|n| {
        let area = match n.area {
            Some(a) => pack.areas.get(a),
            None => None,
        };
        let area_ok = n.area.is_none() || area.is_some();
        let topic_ok = match n.topic {
            None => true,
            Some(t) => area.is_some_and(|a| t < a.topics.len()),
        };
        let pool_ok = n.session.as_ref().is_none_or(|s| {
            s.pool
                .iter()
                .all(|i| pack.notes.get(*i).is_some_and(|t| !t.fields.is_empty()))
        });
        let fields_ok = n
            .fields
            .iter()
            .all(|f| f.multiplies.is_none_or(|m| m < n.fields.len()));
        // A Login is no list, Tally or Session, and an Account none of
        // them nor a Login (obf-1363).
        let other = n.lines.is_some() || !n.fields.is_empty() || n.session.is_some();
        let login_ok = n.login.is_none() || !other;
        let account_ok = n.account.is_none() || (!other && n.login.is_none());
        area_ok && topic_ok && pool_ok && fields_ok && login_ok && account_ok
    })
}

fn area(json: &Value) -> Option<PackArea> {
    let name = json.get("name")?.as_str()?;
    let topics = json.get("topics")?.as_array()?;
    if dart_trim(name).is_empty() {
        return None;
    }
    let topics = topics
        .iter()
        .map(|t| {
            t.as_str()
                .filter(|t| !dart_trim(t).is_empty())
                .map(str::to_string)
        })
        .collect::<Option<_>>()?;
    Some(PackArea {
        name: name.to_string(),
        topics,
    })
}

fn note(json: &Value) -> Option<PackNote> {
    let json = json.as_object()?;
    let text = json.get("text")?.as_str()?;
    let list = optional_str(json, "list")?;
    let lines_json = match present(json, "lines") {
        None => None,
        Some(v) => Some(v.as_array()?),
    };
    if list.is_none() != lines_json.is_none() {
        return None;
    }
    if list.is_some_and(|l| l != shopping_keys::SHOPPING && l != checklist_keys::CHECKLIST) {
        return None;
    }
    let shopping = list == Some(shopping_keys::SHOPPING);
    let area = index(json, "area")?;
    let topic = index(json, "topic")?;
    let outside = optional_bool(json, "outside")?.unwrap_or(false);
    let format = format_of(json)?;
    let version = version_of(json)?;
    let sections = optional_list(json, "sections")?
        .iter()
        .map(|s| {
            let s = s.as_object()?;
            Some(PackSection {
                text: s.get("text")?.as_str()?.to_string(),
                format: format_of(s)?,
                version: version_of(s)?,
            })
        })
        .collect::<Option<_>>()?;
    let lines = match lines_json {
        None => None,
        Some(lines) => Some(
            lines
                .iter()
                .map(|l| {
                    let l = l.as_object()?;
                    let text = l.get("text")?.as_str()?.to_string();
                    // Only a Checklist's Line is under another, only a
                    // Shopping List's has a reappear time.
                    let indent = !shopping && optional_bool(l, "indent")?.unwrap_or(false);
                    let reappear = if shopping {
                        Some(Reappear::read(optional_str(l, "reappear")?))
                    } else {
                        None
                    };
                    Some(PackLine {
                        text,
                        indent,
                        reappear,
                    })
                })
                .collect::<Option<_>>()?,
        ),
    };
    let fields = optional_list(json, "fields")?
        .iter()
        .map(field)
        .collect::<Option<_>>()?;
    let bar = match optional_str(json, "bar")? {
        None => None,
        Some(bar) => Some(TallyPeriod::parse(bar)?),
    };
    let sets = optional_bool(json, "sets")?.unwrap_or(false);
    let set_count = optional_int(json, "setCount")?
        .and_then(|n| usize::try_from(n).ok())
        .filter(|n| (2..=tally_keys::MAX_SETS).contains(n));
    let session = match present(json, "session") {
        None => None,
        Some(s) => Some(session(s)?),
    };
    let routines = optional_list(json, "routines")?
        .iter()
        .map(routine)
        .collect::<Option<_>>()?;
    let frog = optional_bool(json, "frog")?.unwrap_or(false);
    let photos = optional_list(json, "photos")?
        .iter()
        .map(file)
        .collect::<Option<_>>()?;
    let recordings = optional_list(json, "recordings")?
        .iter()
        .map(file)
        .collect::<Option<_>>()?;
    let attachments = optional_list(json, "attachments")?
        .iter()
        .map(attached)
        .collect::<Option<_>>()?;
    let login = match present(json, "login") {
        None => None,
        Some(login) => Some(LoginFields::from_json(login)?),
    };
    let account = match present(json, "account") {
        None => None,
        Some(account) => Some(AccountFields::from_json(account)?),
    };
    Some(PackNote {
        area,
        topic,
        outside,
        text: text.to_string(),
        format,
        version,
        sections,
        lines,
        shopping,
        fields,
        bar,
        sets,
        set_count,
        session,
        routines,
        frog,
        photos,
        recordings,
        attachments,
        login,
        account,
        // Never from a file: a Pack is anybody's (obf-1383, obf-1382,
        // obf-1391).
        whole: None,
        person: None,
        whole_id: None,
        parts_order: Vec::new(),
    })
}

fn field(json: &Value) -> Option<PackField> {
    let json = json.as_object()?;
    let name = json.get("name")?.as_str()?;
    let rule = json.get("rule")?.as_str()?;
    if dart_trim(name).is_empty() {
        return None;
    }
    let target = optional_str(json, "target")?;
    if target.is_some_and(|t| decode_number(Some(t)).is_none()) {
        return None;
    }
    Some(PackField {
        name: name.to_string(),
        unit: optional_str(json, "unit")?.unwrap_or("").to_string(),
        rule: TallyRule::parse(rule)?,
        target: target.map(str::to_string),
        hidden: optional_bool(json, "hidden")?.unwrap_or(false),
        check: optional_bool(json, "check")?.unwrap_or(false),
        multiplies: index(json, "multiplies")?,
    })
}

fn session(json: &Value) -> Option<PackSession> {
    let json = json.as_object()?;
    let count = json.get("count")?.as_i64()?;
    let pool = json.get("pool")?.as_array()?;
    let rule = json.get("rule")?.as_str()?;
    if pool.is_empty() {
        return None;
    }
    let mut counts = BTreeMap::new();
    let counts_json = match present(json, "counts") {
        None => None,
        Some(v) => Some(v.as_object()?),
    };
    for (key, value) in counts_json.into_iter().flatten() {
        let day = dart_int(key).filter(|d| (1..=7).contains(d))?;
        let c = value.as_i64()?;
        counts.insert(u32::try_from(day).ok()?, c);
    }
    if std::iter::once(&count)
        .chain(counts.values())
        .any(|c| *c < 1 || *c > session_keys::MAX_COUNT)
    {
        return None;
    }
    Some(PackSession {
        pool: pool
            .iter()
            .map(|i| i.as_i64().and_then(|i| usize::try_from(i).ok()))
            .collect::<Option<_>>()?,
        count,
        counts,
        rule: SessionRule::parse(rule)?,
    })
}

fn routine(json: &Value) -> Option<PackRoutine> {
    let map = json.as_object()?;
    let start = map.get("start")?.as_str()?;
    let times = map.get("times")?.as_str()?;
    let rule = optional_str(map, "rule")?;
    let schedule = Routines::schedule_of(&Fields::new(vec![
        (routine_keys::START.to_string(), Some(start.to_string())),
        (routine_keys::TIMES.to_string(), Some(times.to_string())),
        (routine_keys::RULE.to_string(), rule.map(str::to_string)),
    ]))?;
    let ring = match map.get("ring") {
        None | Some(Value::Null) => None,
        Some(ring) => Some(RingCopy::from_json(ring)?),
    };
    Some(PackRoutine {
        schedule,
        ring,
        // Never from a file: a Pack is anybody's (obf-1390).
        birthday: None,
    })
}

fn file(json: &Value) -> Option<PackFile> {
    let json = json.as_object()?;
    let hash = json.get("hash")?.as_str()?;
    if hash.len() != 64 || !hash.bytes().all(|b| matches!(b, b'0'..=b'9' | b'a'..=b'f')) {
        return None;
    }
    let bytes = match optional_str(json, "bytes")? {
        None => None,
        Some(b) => Some(dart_base64(b)?),
    };
    let text = optional_str(json, "text")?.map(str::to_string);
    if bytes.is_none() && text.is_none() {
        return None;
    }
    Some(PackFile {
        hash: hash.to_string(),
        has_file: bytes.is_some(),
        size: bytes.as_ref().map_or(0, Vec::len),
        bytes,
        text,
        name: String::new(),
        media_type: String::new(),
        pages: None,
    })
}

/// An attached file of a Pack's Note: as [`file`], with its name, media
/// type and pages, each read as an attached file's field reads them
/// ([`Attachment::read`]); a name or type that is there but no string,
/// or pages that are no whole number, make the Pack none.
fn attached(json: &Value) -> Option<PackFile> {
    let map = json.as_object()?;
    let name = optional_str(map, "name")?.unwrap_or("");
    let media_type = optional_str(map, "type")?.unwrap_or("");
    let pages = match present(map, "pages") {
        None => None,
        Some(p) => Some(p.as_i64().and_then(|p| u64::try_from(p).ok())?),
    };
    Some(PackFile {
        name: crate::notes::clean_name(name),
        media_type: crate::notes::clean_type(media_type),
        pages: pages.filter(|p| *p <= 1 << 53),
        ..file(json)?
    })
}

// --------------------------------------------------------------- export

/// The wall clock a Shopping List is read on for a Pack: UTC, the same
/// on every Device and in both cores; it decides only the order of its
/// Lines, which all arrive open.
fn utc(at: DateTime<Utc>) -> chrono::NaiveDateTime {
    at.naive_utc()
}

/// What a Pack does with a Note Hidden from AI (#267), as the Dart
/// core's: one picked for export is refused, the feedback of everything
/// leaves it out, a Backup opened here keeps it, as it is the user's own.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Hidden {
    Refused,
    LeftOut,
    Kept,
}

/// How much of an Account a Pack holds (obf-1383), as the Dart core's:
/// its bank details alone in a Pack that goes out (`Details`); in one read
/// here alone, its card and Transactions too, Mine as it was from the
/// person's own Backup (`Own`), never Mine from another person's Legacy
/// space (`Others`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Whole {
    Details,
    Own,
    Others,
}

impl Store {
    /// The Pack of everything the tree may offer when exporting from the
    /// Area, Topic or Note `from` (Q468), as the Dart core's `packOf`:
    /// from a Note, that Note; from a Topic, its Notes; from an Area, its
    /// Notes and its Topics' Notes, newest capture first; Notes of other
    /// people in a Shared Area too (Q466). Each with what it is (Q455),
    /// its photos and recordings with their texts (Q456, Q457), its
    /// Routines and Reminders (Q465) and an open Frog (Q473); the Tallies
    /// its Session picks from that lie elsewhere after them, marked as
    /// brought from outside, with their own Area and Topic, but for those
    /// filed into an Area of `closed`: the locked Areas not open now,
    /// whose Tallies the app does not show. Only the names of the Areas
    /// and Topics go along (Q469). Nothing in the trash or merged into
    /// another Note. Refused when a Note it would hold is Hidden from AI
    /// ([`Error::HiddenFromAi`], #267). A Login goes with its username and
    /// addresses alone, as [`Store::pack_of_with`] without its secrets.
    pub fn pack_of(&self, from: &str, closed: &HashSet<String>) -> Result<Pack> {
        self.pack_of_with(from, closed, false)
    }

    /// [`Store::pack_of`], a Login's password and one-time code with it
    /// when `secrets` (obf-1200), the person's answer to the question the
    /// export asks; its username and addresses always.
    pub fn pack_of_with(
        &self,
        from: &str,
        closed: &HashSet<String>,
        secrets: bool,
    ) -> Result<Pack> {
        let places = Places::new(self);
        let is_area = places.area_by_id(from)?.is_some();
        let picked: Vec<Note> = if is_area || places.topic_by_id(from)?.is_some() {
            self.placed_in(from)?
        } else {
            let note = Notes::new(self)
                .by_id(from)?
                .filter(|n| !n.is_trashed() && !n.is_merged())
                .ok_or_else(|| Error::Invalid(format!("not an Area, Topic or Note: {from}")))?;
            vec![note]
        };
        self.pack_of_notes(&picked, closed, Hidden::Refused, secrets, Whole::Details)
    }

    /// The Pack of the Area `area_id` as it is taken over from a Legacy
    /// space (obf-1202, ADR 0066), as the Dart core's `packOfArea`: its
    /// Notes and its Topics' Notes and the Tallies their Sessions pick
    /// from elsewhere, as [`Store::pack_of`] lists them, but with every
    /// lock open, those Hidden from AI among them, and each Login whole,
    /// its password and one-time code with it. Each Account comes with its
    /// card and Transactions, and not Mine: it was another person's
    /// (obf-1383). The Pack is read here alone, never written.
    pub fn pack_of_area(&self, area_id: &str) -> Result<Pack> {
        if Places::new(self).area_by_id(area_id)?.is_none() {
            return Err(Error::Invalid(format!("not an Area: {area_id}")));
        }
        let picked = self.placed_in(area_id)?;
        self.pack_of_notes(&picked, &HashSet::new(), Hidden::Kept, true, Whole::Others)
    }

    /// The Notes filed into the Area or Topic `from`: the Area's own
    /// Notes first, then each Topic's, by name.
    fn placed_in(&self, from: &str) -> Result<Vec<Note>> {
        let places = Places::new(self);
        let mut ids = vec![from.to_string()];
        if places.area_by_id(from)?.is_some() {
            ids.extend(places.topics(from)?.into_iter().map(|t| t.id));
        }
        let all = Notes::new(self).all()?;
        Ok(ids
            .iter()
            .flat_map(|id| {
                all.iter()
                    .filter(move |n| n.place.as_deref() == Some(id.as_str()))
            })
            .cloned()
            .collect())
    }

    /// The Pack of everything the tree may offer for feedback, as
    /// [`Store::pack_of_all_by`] with the Areas missing from the person's
    /// own order by stored name.
    pub fn pack_of_all(&self, closed: &HashSet<String>) -> Result<Pack> {
        self.pack_of_all_by(closed, |a| a.name.clone())
    }

    /// The Pack of everything the tree may offer for feedback (#214), as
    /// the Dart core's `packOfAll`: each Area in the person's own order,
    /// as [`PersonSettings::areas_in_order_by`] by `shown` lists them
    /// (#280), but those of `closed`, with its own Notes and then its
    /// Topics' Notes as [`Store::pack_of`] lists them, then the Notes
    /// filed into no Area, newest capture first; nothing in the trash or
    /// merged, and nothing Hidden from AI (#267), which the user did not
    /// pick. A Login goes without its password and one-time code
    /// (obf-1200).
    pub fn pack_of_all_by(
        &self,
        closed: &HashSet<String>,
        shown: impl Fn(&Area) -> String,
    ) -> Result<Pack> {
        let places = Places::new(self);
        let all = Notes::new(self).all()?;
        let mut ids = Vec::new();
        for area in PersonSettings::new(self).areas_in_order_by(shown)? {
            if closed.contains(&area.id) {
                continue;
            }
            let topics = places.topics(&area.id)?;
            ids.push(area.id);
            ids.extend(topics.into_iter().map(|t| t.id));
        }
        let mut picked: Vec<Note> = ids
            .iter()
            .flat_map(|id| {
                all.iter()
                    .filter(move |n| n.place.as_deref() == Some(id.as_str()))
            })
            .cloned()
            .collect();
        picked.extend(all.iter().filter(|n| n.place.is_none()).cloned());
        self.pack_of_notes(&picked, closed, Hidden::LeftOut, false, Whole::Details)
    }

    /// The Pack of a Backup opened to take Notes back from it (#285), as
    /// the Dart core's `packOfEverything`: every Note this Store holds but
    /// those merged into another, those in the trash among them, each
    /// Area in the person's own order by `shown` with its own Notes and
    /// then its Topics' Notes, but those of `closed`, then the Notes filed
    /// into no Area, newest capture first, as [`Store::pack_of_all_by`]
    /// lists them; the Tallies a Session picks from that are not among
    /// them after them, but for those filed into an Area of `closed`. The
    /// files' sizes come from `size_of`, `photo` or `audio` and a hash to
    /// the size of the bytes held, none for none. A Login comes back
    /// whole, its password and one-time code with it: a Backup holds
    /// everything (obf-1200). So does an Account, Mine as it was, with its
    /// card and its Transactions (obf-1383).
    pub fn pack_of_everything(
        &self,
        closed: &HashSet<String>,
        shown: impl Fn(&Area) -> String,
        size_of: &SizeOf,
    ) -> Result<EverythingPack> {
        let places = Places::new(self);
        let notes = Notes::new(self);
        let mut kept = Vec::new();
        for id in self.entities_of_type(note_keys::TYPE_NOTE)? {
            if let Some(note) = notes.by_id(&id)?
                && !note.is_merged()
            {
                kept.push(note);
            }
        }
        kept.sort_by(|a, b| b.captured.cmp(&a.captured).then_with(|| a.id.cmp(&b.id)));
        let mut ids = Vec::new();
        let mut left_out = BTreeSet::new();
        for area in PersonSettings::new(self).areas_in_order_by(shown)? {
            let topics = places.topics(&area.id)?;
            let mut here = vec![area.id.clone()];
            here.extend(topics.into_iter().map(|t| t.id));
            if !closed.contains(&area.id) {
                ids.extend(here);
            } else if kept
                .iter()
                .any(|n| n.place.as_ref().is_some_and(|p| here.contains(p)))
            {
                left_out.insert(area.id);
            }
        }
        let mut picked: Vec<Note> = ids
            .iter()
            .flat_map(|id| {
                kept.iter()
                    .filter(move |n| n.place.as_deref() == Some(id.as_str()))
            })
            .cloned()
            .collect();
        picked.extend(kept.iter().filter(|n| n.place.is_none()).cloned());
        let (pack, order) =
            self.pack_of_notes_by(&picked, closed, size_of, Hidden::Kept, true, Whole::Own)?;
        let mut trashed = BTreeSet::new();
        for (i, id) in order.iter().enumerate() {
            if notes.by_id(id)?.is_some_and(|n| n.is_trashed()) {
                trashed.insert(i);
            }
        }
        Ok(EverythingPack {
            pack,
            trashed,
            left_out,
        })
    }

    /// The Pack of `picked`, in their order, and the Tallies their
    /// Sessions pick from that are not among them after them, but for
    /// those filed into an Area of `closed`; what is Hidden from AI goes
    /// as `hidden` says, a Login's password and one-time code only with
    /// `secrets`, an Account's Mine, card and Transactions as `whole`
    /// says.
    fn pack_of_notes(
        &self,
        picked: &[Note],
        closed: &HashSet<String>,
        hidden: Hidden,
        secrets: bool,
        whole: Whole,
    ) -> Result<Pack> {
        let held = |kind: &str, hash: &str| self.blob(kind, hash).map(|b| b.len());
        Ok(self
            .pack_of_notes_by(picked, closed, &held, hidden, secrets, whole)?
            .0)
    }

    /// [`Store::pack_of_notes`] with the files' sizes from `size_of`, and
    /// the ids of the Notes in the order the Pack holds them. An Account
    /// goes with its bank details, and a Relation "holds" one Note of it
    /// holds to another of it goes along, each once (obf-1363); a Note
    /// left out takes both with it. Its Mine, card and Transactions go as
    /// `whole` says (obf-1383), and so do a Person's fields, a birthday
    /// Routine's mark and the Relations of every other kind between two
    /// of its Notes (obf-1382, obf-1390), the note of a Relation "holds",
    /// each Note's id and its parts' order (obf-1391).
    fn pack_of_notes_by(
        &self,
        picked: &[Note],
        closed: &HashSet<String>,
        size_of: &SizeOf,
        hidden: Hidden,
        secrets: bool,
        whole: Whole,
    ) -> Result<(Pack, Vec<String>)> {
        let notes = Notes::new(self);
        let places = Places::new(self);
        let marks = match hidden {
            Hidden::Kept => BTreeSet::new(),
            _ => self.hidden_from_ai_marks()?,
        };
        let marks_of = |id: &str| self.hidden_by(id, &marks);
        let left_out = |id: &str| -> Result<bool> {
            Ok(hidden == Hidden::LeftOut && !marks_of(id)?.is_empty())
        };
        let mut order: Vec<String> = Vec::new();
        for n in picked {
            if !left_out(&n.id)? {
                order.push(n.id.clone());
            }
        }
        let sessions = Sessions::new(self);
        // The Tallies the Sessions pick from that are not among them.
        let mut k = 0;
        while let Some(id) = order.get(k).cloned() {
            if let Some(setup) = sessions.setup_of(&id)? {
                for t in sessions.pool(&setup)? {
                    if order.contains(&t) || left_out(&t)? {
                        continue;
                    }
                    let place = notes.by_id(&t)?.and_then(|n| n.place);
                    let area = match place {
                        Some(place) => Some(match places.topic_by_id(&place)? {
                            Some(topic) => topic.area_id,
                            None => place,
                        }),
                        None => None,
                    };
                    if area.is_some_and(|a| closed.contains(&a)) {
                        continue;
                    }
                    order.push(t);
                }
            }
            k = k.saturating_add(1);
        }
        if hidden == Hidden::Refused {
            let mut found: BTreeSet<String> = BTreeSet::new();
            for id in &order {
                found.extend(marks_of(id)?);
            }
            let mut found: Vec<String> = found.into_iter().collect();
            found.sort_by(|a, b| crate::store::utf16_cmp(a, b));
            Store::refuse_hidden_from_ai(found)?;
        }
        let index: HashMap<String, usize> = order
            .iter()
            .enumerate()
            .map(|(i, id)| (id.clone(), i))
            .collect();
        let mut areas: HashMap<String, usize> = HashMap::new();
        let mut topics: HashMap<String, usize> = HashMap::new();
        let mut area_names: Vec<PackArea> = Vec::new();
        let mut out = Vec::new();
        for (i, id) in order.iter().enumerate() {
            let note = notes
                .by_id(id)?
                .ok_or_else(|| Error::Invalid(format!("not a Note: {id}")))?;
            let (mut area, mut topic) = (None, None);
            if let Some(place) = &note.place {
                let in_topic = places.topic_by_id(place)?;
                let area_id = in_topic
                    .as_ref()
                    .map_or(place.clone(), |t| t.area_id.clone());
                if let Some(found) = places.area_by_id(&area_id)? {
                    let a = *areas.entry(area_id).or_insert_with(|| {
                        area_names.push(PackArea {
                            name: found.name.clone(),
                            topics: Vec::new(),
                        });
                        area_names.len().saturating_sub(1)
                    });
                    area = Some(a);
                    if let Some(t) = in_topic
                        && let Some(named) = area_names.get_mut(a)
                    {
                        topic = Some(*topics.entry(t.id).or_insert_with(|| {
                            named.topics.push(t.name.clone());
                            named.topics.len().saturating_sub(1)
                        }));
                    }
                }
            }
            let outside = i >= picked.len();
            let mut made = self.pack_note(
                &note,
                (area, topic),
                outside,
                &index,
                size_of,
                (secrets, whole),
            )?;
            // Feedback goes to the makers: an Account's bank details stay
            // home, as a Login's secrets do (obf-1363).
            if hidden == Hidden::LeftOut {
                made.account = None;
                made.whole = None;
            }
            out.push(made);
        }
        let relations = Relations::new(self);
        let mut held = BTreeSet::new();
        for (from, id) in order.iter().enumerate() {
            for r in relations.held_by(id)? {
                if r.kind != relation_kinds::HOLDS {
                    continue;
                }
                if let Some(&to) = index.get(&r.target)
                    && to != from
                {
                    held.insert(PackRelation { from, to });
                }
            }
        }
        // A Note taken back or taken over brings its Relations of every
        // other kind to the Notes that come with it (obf-1390), and the
        // note of a Relation "holds" (obf-1391).
        let mut whole_relations = Vec::new();
        if whole != Whole::Details {
            for (from, id) in order.iter().enumerate() {
                for r in relations.held_by(id)? {
                    if r.kind == relation_kinds::HOLDS && r.note.is_empty() {
                        continue;
                    }
                    if let Some(&to) = index.get(&r.target)
                        && to != from
                    {
                        whole_relations.push(WholeRelation {
                            from,
                            to,
                            kind: r.kind,
                            note: r.note,
                        });
                    }
                }
            }
        }
        let pack = Pack {
            areas: area_names,
            notes: out,
            relations: held.into_iter().collect(),
            whole_relations,
            card: None,
        };
        Ok((pack, order))
    }

    /// The Note `note` as a Pack carries it, filed into the Pack's Area
    /// and Topic `place`, its Session's pool by `index`, the sizes of its
    /// files from `size_of`, a Login's password and one-time code only
    /// with `secrets`, an Account's Mine, card, Transactions and import
    /// columns, the Note's id and its parts' order as `whole` says.
    fn pack_note(
        &self,
        note: &Note,
        (area, topic): (Option<usize>, Option<usize>),
        outside: bool,
        index: &HashMap<String, usize>,
        size_of: &SizeOf,
        (secrets, whole): (bool, Whole),
    ) -> Result<PackNote> {
        let id = &note.id;
        let kind = NoteKind::of(self, id)?;
        let sessions = Sessions::new(self);
        let setup = match kind {
            NoteKind::Session => sessions.setup_of(id)?,
            _ => None,
        };
        let tally = match kind {
            NoteKind::Tally => Tallies::new(self).by_note(id)?,
            _ => None,
        };
        let bar = tally
            .as_ref()
            .map(|t| t.bar)
            .filter(|b| *b != TallyPeriod::Day);
        let sets = tally.as_ref().is_some_and(Tally::counts_in_sets);
        let set_count = tally.as_ref().map(|t| t.sets).filter(|n| *n > 1);
        let fields = tally.map(|t| t.fields).unwrap_or_default();
        let field_index: HashMap<&str, usize> = fields
            .iter()
            .enumerate()
            .map(|(i, f)| (f.id.as_str(), i))
            .collect();
        let file = |kind: &str, hash: &str, text: Option<&String>| {
            let size = size_of(kind, hash);
            PackFile {
                hash: hash.to_string(),
                bytes: None,
                has_file: size.is_some(),
                size: size.unwrap_or(0),
                text: text.cloned(),
                name: String::new(),
                media_type: String::new(),
                pages: None,
            }
        };
        let mut routines = Routines::new(self).of_note(id)?;
        routines.sort_by(|a, b| a.id.cmp(&b.id));
        let mut pack_routines = Vec::new();
        for r in routines {
            let size = r
                .own_sound
                .as_ref()
                .and_then(|own| size_of(OWN_SOUND_KIND, &own.hash));
            // The mark that ties a birthday Routine to its birthday, on the
            // two ways that bring a Note back whole (obf-1390).
            let birthday = match whole {
                Whole::Own | Whole::Others => self.current(&r.id, routine_keys::BIRTHDAY)?,
                Whole::Details => None,
            };
            pack_routines.push(PackRoutine {
                ring: RingCopy::of(&r, None, size),
                schedule: r.schedule,
                birthday,
            });
        }
        let lines = match kind {
            NoteKind::Checklist => Some(
                Checklists::new(self)
                    .by_note(id)?
                    .map(|c| c.lines)
                    .unwrap_or_default()
                    .iter()
                    .map(|l| PackLine {
                        text: l.text.clone(),
                        indent: l.in_group(),
                        reappear: None,
                    })
                    .collect(),
            ),
            NoteKind::ShoppingList => Some(
                ShoppingLists::new(self)
                    .by_note(id, &utc)?
                    .map(|s| s.lines)
                    .unwrap_or_default()
                    .iter()
                    .map(|l| PackLine {
                        text: l.text.clone(),
                        indent: false,
                        reappear: Some(l.reappear),
                    })
                    .collect(),
            ),
            _ => None,
        };
        let session = match &setup {
            Some(setup) => Some(PackSession {
                pool: sessions
                    .pool(setup)?
                    .iter()
                    .filter_map(|t| index.get(t).copied())
                    .collect(),
                count: setup.count,
                counts: setup.counts.clone(),
                rule: setup.rule,
            }),
            None => None,
        };
        let login = match kind {
            NoteKind::Login => Logins::new(self)
                .by_note(id)?
                .map(|login| LoginFields::of(&login, secrets)),
            _ => None,
        };
        let accounts = AccountNotes::new(self);
        let held = match kind {
            NoteKind::Account => accounts.by_note(id)?,
            _ => None,
        };
        let account = held.as_ref().map(AccountFields::of);
        // A Person's fields, and those a Note that was a Person once holds
        // unseen (obf-1390).
        let person = match whole {
            Whole::Own | Whole::Others => PersonWhole::of(self, id, kind == NoteKind::Person)?,
            Whole::Details => None,
        };
        // Its id and its parts' order, by which "Add" points app links and
        // the order at the copies (obf-1391).
        let whole_id = (whole != Whole::Details).then(|| id.clone());
        let parts_order = match whole {
            Whole::Own | Whole::Others => Relations::new(self).parts_order_of(id)?,
            Whole::Details => Vec::new(),
        };
        let whole = match (held, whole) {
            (Some(held), Whole::Own | Whole::Others) => {
                // The removed ones as removed, and the columns its
                // statements are imported by (obf-1391).
                let mut removed = Vec::new();
                for t in accounts.removed_transactions(id)? {
                    let trashed = self.current(&t.id, transaction_keys::TRASHED)?;
                    removed.push((t, trashed.unwrap_or_default()));
                }
                Some(AccountWhole {
                    mine: whole == Whole::Own && held.is_mine,
                    card: held.card,
                    transactions: accounts.transactions(id)?,
                    removed,
                    columns: AccountStatements::new(self).import_columns(id)?,
                })
            }
            _ => None,
        };
        Ok(PackNote {
            area,
            topic,
            outside,
            text: baked(&note.text, note.text_editable, &note.boxes),
            format: note.text_format.clone(),
            version: note.text_version,
            sections: Notes::new(self)
                .sections(id)?
                .iter()
                .filter(|s| !dart_trim(&s.text).is_empty())
                .map(|s| PackSection {
                    text: baked(&s.text, s.text_editable, &s.boxes),
                    format: s.text_format.clone(),
                    version: s.text_version,
                })
                .collect(),
            lines,
            shopping: kind == NoteKind::ShoppingList,
            fields: fields
                .iter()
                .map(|f| PackField {
                    name: f.name.clone(),
                    unit: f.unit.clone(),
                    rule: f.rule,
                    target: f.target.and_then(encode_number),
                    hidden: f.hidden,
                    check: f.check,
                    multiplies: f
                        .multiplies
                        .as_deref()
                        .and_then(|m| field_index.get(m).copied()),
                })
                .collect(),
            bar,
            sets,
            set_count,
            session,
            routines: pack_routines,
            frog: Frogs::new(self).of_note(id)?.iter().any(|f| !f.is_done()),
            photos: note
                .photos
                .iter()
                .chain(&note.removed_photos)
                .map(|hash| file("photo", hash, note.photo_texts.get(hash)))
                .collect(),
            recordings: note
                .recordings
                .iter()
                .chain(&note.removed_recordings)
                .map(|hash| file("audio", hash, note.transcripts.get(hash)))
                .collect(),
            attachments: note
                .attachments
                .iter()
                .chain(&note.removed_attachments)
                .map(|a| PackFile {
                    name: a.name.clone(),
                    media_type: a.media_type.clone(),
                    pages: a.pages,
                    ..file("file", &a.hash, note.attachment_texts.get(&a.hash))
                })
                .collect(),
            login,
            account,
            whole,
            person,
            whole_id,
            parts_order,
        })
    }

    /// The file of `pack` as `ticks` picks from it ([`Pack::picked`]):
    /// with `add_profile` it carries the own Profile card and is signed
    /// by this Device (Q462). An error when `add_profile` is asked before
    /// the own Profile can make a card.
    pub fn write_pack(&self, pack: &Pack, ticks: &PackTicks, add_profile: bool) -> Result<Vec<u8>> {
        let picked = pack.picked(ticks);
        let card = if add_profile {
            Some(
                self.profile_card_text()?
                    .ok_or_else(|| Error::Invalid("no own Profile card".into()))?,
            )
        } else {
            None
        };
        let key = match card {
            Some(_) => Some(self.signing_key()?),
            None => None,
        };
        let out = Pack {
            areas: picked.areas,
            notes: picked.notes,
            relations: picked.relations,
            // Never in a file: a Pack is anybody's (obf-1390).
            whole_relations: Vec::new(),
            card,
        };
        encode_pack(&out, key.as_ref(), &|kind, hash| self.blob(kind, hash))
    }
}

// --------------------------------------------------------------- import

/// A Pack opened here: what it holds and who it is from.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct OpenedPack {
    pub pack: Pack,
    /// The sender's Profile as the Pack's card carries it, sanitised,
    /// with the picture made again and the user's Override; none for a
    /// Pack without a Profile, or one the user made.
    pub from: Option<Profile>,
    /// Whether the sender's Profile is kept here, bound to the key that
    /// signed the Pack.
    pub from_kept: bool,
}

/// What adding a Pack made.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PackAdded {
    /// The new Areas, in the order they were made.
    pub areas: Vec<String>,
    /// How many Notes were made.
    pub notes: usize,
}

/// The "From `<name>`" badge of a Note a Pack brought (Q463).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PackFrom {
    /// The sender's Profile id.
    pub id: String,
    /// The name it shows with.
    pub name: String,
}

/// The hashes a Note's photos and recordings are kept under here.
struct Kept {
    photos: Vec<String>,
    recordings: Vec<String>,
    attachments: Vec<String>,
}

impl Store {
    /// Opens the Pack `bytes` (a file opened with the app), as the Dart
    /// core's `openPack`: checks it and says who it is from.
    /// [`PackError::NeedsUpdate`] for one of a later format,
    /// [`PackError::NotAPack`] for a file that is none, damaged, or whose
    /// signature does not hold over what it holds or carries a Profile not
    /// bound to the key that signed it, and [`PackError::FromBlocked`] for
    /// one carrying the Profile of a blocked person, or made by a Device
    /// of theirs (Q471). Nothing is kept.
    pub fn open_pack(&self, bytes: &[u8]) -> Result<std::result::Result<OpenedPack, PackError>> {
        let Some(json) = pack_json(bytes) else {
            return Ok(Err(PackError::NotAPack));
        };
        // Only the whole number 1 is version 1, never `1.0` or `"1"`.
        if json
            .get("format")
            .is_some_and(|format| format.as_i64() != Some(FORMAT))
        {
            return Ok(Err(PackError::NeedsUpdate));
        }
        let Some(payload) = json.get("pack").and_then(Value::as_str) else {
            return Ok(Err(PackError::NotAPack));
        };
        let sig = match present(&json, "sig") {
            None => None,
            Some(Value::String(sig)) => Some(sig.as_str()),
            Some(_) => return Ok(Err(PackError::NotAPack)),
        };
        // The card and the signature are checked, and a blocked sender
        // refused, before any Area or Note is read (ADR 0043).
        let Some(body) = payload_json(payload) else {
            return Ok(Err(PackError::NotAPack));
        };
        let Some(card) = optional_str(&body, "profile") else {
            return Ok(Err(PackError::NotAPack));
        };
        let (card, sig) = match (card, sig) {
            (None, None) => {
                return Ok(match pack_of(&body, None) {
                    Some(pack) => Ok(OpenedPack {
                        pack,
                        from: None,
                        from_kept: false,
                    }),
                    None => Err(PackError::NotAPack),
                });
            }
            (Some(card), Some(sig)) => (card, sig),
            _ => return Ok(Err(PackError::NotAPack)),
        };
        let Some(checked) = check_profile_card(card) else {
            return Ok(Err(PackError::NotAPack));
        };
        if !verify_signature(&checked.key.public_key, &pack_bytes(payload), Some(sig)) {
            return Ok(Err(PackError::NotAPack));
        }
        if self.is_blocked(&checked.id)? || self.blocked_devices()?.contains(&checked.key.device) {
            return Ok(Err(PackError::FromBlocked));
        }
        let Some(pack) = pack_of(&body, Some(card)) else {
            return Ok(Err(PackError::NotAPack));
        };
        if self.is_own_person(&checked.id)? {
            return Ok(Ok(OpenedPack {
                pack,
                from: None,
                from_kept: false,
            }));
        }
        let Some(sender) =
            self.sent_item_profile(&checked.profile.to_json(), &checked.key.public_key)?
        else {
            return Ok(Err(PackError::NotAPack));
        };
        Ok(Ok(OpenedPack {
            pack,
            from: Some(sender.profile),
            from_kept: sender.kept,
        }))
    }

    /// "Add" on the Pack `opened` with `ticks` (Q459), as the Dart core's
    /// `addPack`: the ticked Notes, as [`Pack::picked`] picks them, as new
    /// Notes of this Device's, captured now, in new private Areas and
    /// Topics, never in an Area there already (Q460, Q461): each of the
    /// Pack's Areas becomes a new Area of its name, or of its name with
    /// ` (<suffix>)` when an Area has it, ` (<suffix> 2)` and so on when
    /// that is taken too; a Note of no Area lands in a new Area named
    /// `no_area` by the same rule. Routines start today by `wall_clock`,
    /// their times and rules as they are (Q464), but one whose rule takes
    /// its day from its start on its next day from today on (obf-1396); a
    /// Reminder keeps its day and time, and one already past is left out
    /// (Q465). An open Frog is a new Frog. An Account arrives with its
    /// bank details and not Mine, and each Relation "holds" between two
    /// of the Notes made (obf-1363). A Pack read from a Backup or a
    /// Legacy space brings more (obf-1390, obf-1391): a birthday Routine
    /// with its mark, on its birthday from this year, the Relations of
    /// every other kind between two of the Notes made, a Relation "holds"
    /// with its note, and the app links in the Notes' texts and the order
    /// of their parts pointing at the copies. Without `claim`, each Note keeps a "From
    /// `<name>`" badge ([`keys::FROM`], Q463), when the Pack says who it
    /// is from. All of it is written in one batch.
    pub fn add_pack(
        &self,
        opened: &OpenedPack,
        ticks: &PackTicks,
        claim: bool,
        wall_clock: &WallClock,
        suffix: &str,
        no_area: &str,
    ) -> Result<PackAdded> {
        let pack = opened.pack.picked(ticks);
        if pack.notes.is_empty() {
            return Ok(PackAdded {
                areas: Vec::new(),
                notes: 0,
            });
        }
        let now = self.now();
        let today = Day::today(now, wall_clock);
        let wall = wall_clock(now);
        let wall_minute = wall.hour().saturating_mul(60).saturating_add(wall.minute());
        let badge = match (&opened.from, claim) {
            (Some(from), false) => {
                Some(object(vec![("id", json!(from.id)), ("name", json!(from.name))]).to_string())
            }
            _ => None,
        };
        // The bytes are kept before the log names them.
        let mut kept = Vec::new();
        for n in &pack.notes {
            let mut photos = Vec::new();
            for p in &n.photos {
                photos.push(match &p.bytes {
                    Some(bytes) => self.put_photo(bytes)?,
                    None => p.hash.clone(),
                });
            }
            let mut recordings = Vec::new();
            for a in &n.recordings {
                recordings.push(match &a.bytes {
                    Some(bytes) => self.put_audio(bytes)?,
                    None => a.hash.clone(),
                });
            }
            let mut attachments = Vec::new();
            for d in &n.attachments {
                attachments.push(match &d.bytes {
                    Some(bytes) => self.put_file(bytes)?,
                    None => d.hash.clone(),
                });
            }
            kept.push(Kept {
                photos,
                recordings,
                attachments,
            });
        }
        self.batch(|| {
            let mut taken: HashSet<String> = Places::new(self)
                .areas()?
                .into_iter()
                .map(|a| a.name)
                .collect();
            let mut new_area = |name: &str| -> Result<String> {
                let named = landing(dart_trim(name), suffix, &taken);
                taken.insert(named.clone());
                let id = format!("area:{}", self.new_id()?);
                self.append(&id, place_keys::TYPE, Some(place_keys::TYPE_AREA), None)?;
                self.append(&id, place_keys::NAME, Some(&named), None)?;
                Ok(id)
            };
            let mut made = Vec::new();
            let mut area_ids = Vec::new();
            for a in &pack.areas {
                let id = new_area(&a.name)?;
                made.push(id.clone());
                area_ids.push(id);
            }
            let mut topic_ids: Vec<Vec<String>> = Vec::new();
            for (pa, area_id) in pack.areas.iter().zip(&area_ids) {
                let mut ids = Vec::new();
                for t in &pa.topics {
                    let id = format!("topic:{}", self.new_id()?);
                    self.append(&id, place_keys::TYPE, Some(place_keys::TYPE_TOPIC), None)?;
                    self.append(&id, place_keys::AREA, Some(area_id), None)?;
                    self.append(&id, place_keys::NAME, Some(dart_trim(t)), None)?;
                    ids.push(id);
                }
                topic_ids.push(ids);
            }
            let mut none = None;
            if pack.notes.iter().any(|n| n.area.is_none()) {
                let id = new_area(no_area)?;
                made.push(id.clone());
                none = Some(id);
            }
            let unplaced = || Error::Invalid("a Pack's Note filed nowhere".into());
            // From a Backup or a Legacy space the new Notes' ids are made
            // first, so that an app link to a Note that comes along points
            // at its copy (obf-1391); a Note that stays behind is linked as
            // it was.
            let early = pack.notes.iter().any(|n| n.whole_id.is_some());
            let mut note_ids = Vec::new();
            let mut copies: HashMap<String, String> = HashMap::new();
            if early {
                for n in &pack.notes {
                    let id = format!("note:{}", self.new_id()?);
                    if let Some(old) = &n.whole_id {
                        copies.insert(old.clone(), id.clone());
                    }
                    note_ids.push(id);
                }
            }
            for (i, (n, held)) in pack.notes.iter().zip(&kept).enumerate() {
                let id = if early {
                    note_ids.get(i).cloned().ok_or_else(unplaced)?
                } else {
                    let id = format!("note:{}", self.new_id()?);
                    note_ids.push(id.clone());
                    id
                };
                let place = match (n.area, n.topic) {
                    (Some(a), Some(t)) => topic_ids.get(a).and_then(|ts| ts.get(t)),
                    (Some(a), None) => area_ids.get(a),
                    _ => none.as_ref(),
                }
                .ok_or_else(unplaced)?;
                let relinked;
                let n = if copies.is_empty() {
                    n
                } else {
                    relinked = relinked_note(n, &copies);
                    &relinked
                };
                self.write_pack_note(&id, n, place, now, badge.as_deref(), held)?;
                for r in &n.routines {
                    let s = &r.schedule;
                    if s.once() && past(s, today, wall_minute) {
                        continue;
                    }
                    let birthday = r.birthday.as_deref();
                    let schedule = if s.once() {
                        s.clone()
                    } else if let Some(b) = Birthday::parse(birthday) {
                        // A birthday Routine rings on its birthday, from
                        // this year as a birthday written now makes it
                        // (obf-1390, ADR 0076), not from today.
                        birthday_schedule(b, now.year(), &s.times)?
                    } else {
                        from_day(s, today)
                    };
                    self.write_pack_routine(&id, &schedule, r.ring.as_ref(), birthday)?;
                }
                if n.frog {
                    let frog = format!("{}{}", frog_keys::PREFIX, self.new_id()?);
                    self.append(&frog, frog_keys::TYPE, Some(frog_keys::TYPE_FROG), None)?;
                    self.append(&frog, frog_keys::NOTE, Some(&id), None)?;
                }
            }
            // The pools name the Notes made, so they come last.
            for (n, id) in pack.notes.iter().zip(&note_ids) {
                let Some(s) = &n.session else {
                    continue;
                };
                let pool = s
                    .pool
                    .iter()
                    .map(|t| note_ids.get(*t).cloned().ok_or_else(unplaced))
                    .collect::<Result<Vec<_>>>()?
                    .join(",");
                self.append(id, session_keys::POOL, Some(&pool), None)?;
                self.append(id, session_keys::COUNT, Some(&s.count.to_string()), None)?;
                for (d, c) in &s.counts {
                    self.append(id, &session_keys::count_on(*d), Some(&c.to_string()), None)?;
                }
                self.append(id, session_keys::RULE, Some(s.rule.name()), None)?;
            }
            // So do the Relations "holds" (obf-1363), each between the two
            // Notes made; one past a Note's most is left out. From a Backup
            // or a Legacy space each comes with its note (obf-1391), the
            // first one there when its Note held two, but for one too long
            // for a note.
            let mut holds_notes: HashMap<(usize, usize), &str> = HashMap::new();
            for r in &pack.whole_relations {
                if r.kind == relation_kinds::HOLDS && r.note.len() <= relation_keys::MAX_NOTE_BYTES
                {
                    holds_notes.entry((r.from, r.to)).or_insert(&r.note);
                }
            }
            let relations = Relations::new(self);
            for r in &pack.relations {
                let (Some(from), Some(to)) = (note_ids.get(r.from), note_ids.get(r.to)) else {
                    return Err(unplaced());
                };
                if !relations.may_relate(from, to)? {
                    continue;
                }
                let note = holds_notes
                    .get(&(r.from, r.to))
                    .copied()
                    .unwrap_or_default();
                relations.relate(from, to, relation_kinds::HOLDS, note)?;
            }
            // Then, from a Backup or a Legacy space alone, the Relations of
            // every other kind (obf-1390), each as it was; one this Device
            // would not make, past a Note's most or twice, is left out.
            for r in &pack.whole_relations {
                let (Some(from), Some(to)) = (note_ids.get(r.from), note_ids.get(r.to)) else {
                    return Err(unplaced());
                };
                if r.kind == relation_kinds::HOLDS
                    || !relation_kinds::is_name(&r.kind)
                    || r.note.len() > relation_keys::MAX_NOTE_BYTES
                    || !relations.may_relate(from, to)?
                    || relations
                        .held_by(from)?
                        .iter()
                        .any(|h| h.target == *to && h.kind == r.kind)
                {
                    continue;
                }
                relations.relate(from, to, &r.kind, &r.note)?;
            }
            // Last, on the same two ways, the order of each Note's parts,
            // the Notes it names that came along by their copies; those
            // that stayed behind are left out (obf-1391).
            for (n, id) in pack.notes.iter().zip(&note_ids) {
                let order: Vec<&str> = n
                    .parts_order
                    .iter()
                    .filter_map(|old| copies.get(old).map(String::as_str))
                    .collect();
                if order.is_empty() {
                    continue;
                }
                let value = order.join(",");
                self.append(id, relation_keys::PARTS_ORDER, Some(&value), None)?;
            }
            Ok(PackAdded {
                areas: made,
                notes: pack.notes.len(),
            })
        })
    }

    /// Writes the Note `id` as `n` is, filed into `place`, captured `now`,
    /// with its Sections, files, Lines and fields; with `badge` as its
    /// "From `<name>`".
    fn write_pack_note(
        &self,
        id: &str,
        n: &PackNote,
        place: &str,
        now: DateTime<Utc>,
        badge: Option<&str>,
        kept: &Kept,
    ) -> Result<()> {
        self.append(id, note_keys::TYPE, Some(note_keys::TYPE_NOTE), None)?;
        self.append(id, note_keys::CAPTURED, Some(&dart_iso(now)), None)?;
        let text = StoredText::of(&n.format, &n.text, n.version).encode();
        self.append(id, note_keys::TEXT, Some(&text), None)?;
        self.append(id, note_keys::PLACE, Some(place), None)?;
        if let Some(badge) = badge {
            self.append(id, keys::FROM, Some(badge), None)?;
        }
        for (j, s) in n.sections.iter().enumerate() {
            // Captured with the Note, in their order.
            let section = format!("section:{}", self.new_id()?);
            let captured =
                now.saturating_add(chrono::Duration::microseconds((j as i64).saturating_add(1)));
            self.append(
                &section,
                note_keys::TYPE,
                Some(note_keys::TYPE_SECTION),
                None,
            )?;
            self.append(&section, note_keys::NOTE, Some(id), None)?;
            self.append(
                &section,
                note_keys::CAPTURED,
                Some(&dart_iso(captured)),
                None,
            )?;
            let text = StoredText::of(&s.format, &s.text, s.version).encode();
            self.append(&section, note_keys::TEXT, Some(&text), None)?;
        }
        for (p, hash) in n.photos.iter().zip(&kept.photos) {
            let added = p.has_file.then_some(note_keys::ADDED);
            self.append(id, &note_keys::photo(hash), added, None)?;
            if let Some(text) = &p.text {
                self.append(id, &note_keys::ocr(hash), Some(text), None)?;
            }
        }
        for (a, hash) in n.recordings.iter().zip(&kept.recordings) {
            let added = a.has_file.then_some(note_keys::ADDED);
            self.append(id, &note_keys::audio(hash), added, None)?;
            if let Some(text) = &a.text {
                self.append(id, &note_keys::transcript(hash), Some(text), None)?;
            }
        }
        for (d, hash) in n.attachments.iter().zip(&kept.attachments) {
            let value = d.has_file.then(|| {
                let kind = file_text::kind_of(&d.name, &d.media_type);
                let size = d.size as u64;
                Attachment {
                    hash: hash.clone(),
                    name: d.name.clone(),
                    media_type: d.media_type.clone(),
                    size,
                    pages: d.pages,
                    computer: file_text::computer_reads(kind, size, d.pages),
                }
                .value()
            });
            self.append(id, &note_keys::file(hash), value.as_deref(), None)?;
            if let Some(text) = &d.text {
                self.append(id, &note_keys::file_text(hash), Some(text), None)?;
            }
        }
        if let Some(login) = &n.login {
            login.write_to(self, id)?;
        }
        if let Some(account) = &n.account {
            account.write_to(self, id, n.whole.as_ref())?;
        }
        if let Some(person) = &n.person {
            person.write_to(self, id)?;
        }
        if let Some(lines) = &n.lines {
            let making = self.new_id()?;
            let kind = if n.shopping {
                shopping_keys::kind_of(&making)
            } else {
                checklist_keys::kind_of(&making)
            };
            self.append(id, checklist_keys::KIND, Some(&kind), None)?;
            let mut key = String::new();
            for (j, l) in lines.iter().enumerate() {
                key = line_order::after(&key);
                let line = write_line(
                    self,
                    id,
                    &making,
                    &NewLine {
                        text: &l.text,
                        order: &key,
                        indent: !n.shopping && l.indent && j > 0,
                        checked: false,
                        received: None,
                        at: None,
                    },
                )?;
                if n.shopping {
                    let reappear = l.reappear.unwrap_or(Reappear::FALLBACK);
                    self.append(&line, shopping_keys::REAPPEAR, Some(&reappear.code()), None)?;
                }
            }
        }
        let field_ids = n
            .fields
            .iter()
            .map(|_| self.new_id())
            .collect::<Result<Vec<_>>>()?;
        for (f, field) in n.fields.iter().zip(&field_ids) {
            let key = |k: &str| tally_keys::field(field, k);
            self.append(id, &key(tally_keys::NAME), Some(dart_trim(&f.name)), None)?;
            self.append(id, &key(tally_keys::UNIT), Some(dart_trim(&f.unit)), None)?;
            self.append(id, &key(tally_keys::RULE), Some(f.rule.name()), None)?;
            if let Some(target) = &f.target {
                self.append(id, &key(tally_keys::TARGET), Some(target), None)?;
            }
            if f.hidden {
                self.append(id, &key(tally_keys::HIDDEN), Some("true"), None)?;
            }
            if f.check {
                self.append(
                    id,
                    &key(tally_keys::KIND),
                    Some(tally_keys::KIND_CHECK),
                    None,
                )?;
            }
        }
        for (j, (f, own)) in n.fields.iter().zip(&field_ids).enumerate() {
            let Some(m) = f.multiplies.filter(|m| *m != j) else {
                continue;
            };
            let Some(other) = field_ids.get(m) else {
                continue;
            };
            let key = tally_keys::field(own, tally_keys::MULTIPLIES);
            self.append(id, &key, Some(other), None)?;
        }
        if !n.fields.is_empty() {
            if let Some(bar) = n.bar {
                self.append(id, tally_keys::BAR, Some(bar.name()), None)?;
            }
            if n.sets {
                self.append(id, tally_keys::SETS, Some("true"), None)?;
            }
            if let Some(count) = n.set_count.filter(|_| n.sets) {
                let count = count.to_string();
                self.append(id, tally_keys::SET_COUNT, Some(&count), None)?;
            }
        }
        Ok(())
    }

    /// Writes a Routine or Reminder of the Note `note_id` on `schedule`,
    /// with `ring` when it has one (obf-1259), and last the `birthday` it
    /// follows when it is a birthday Routine (obf-1390).
    fn write_pack_routine(
        &self,
        note_id: &str,
        schedule: &Schedule,
        ring: Option<&RingCopy>,
        birthday: Option<&str>,
    ) -> Result<()> {
        let id = format!("routine:{}", self.new_id()?);
        self.append(
            &id,
            routine_keys::TYPE,
            Some(routine_keys::TYPE_ROUTINE),
            None,
        )?;
        self.append(&id, routine_keys::NOTE, Some(note_id), None)?;
        self.append(
            &id,
            routine_keys::START,
            Some(&schedule.start.to_string()),
            None,
        )?;
        self.append(&id, routine_keys::TIMES, Some(&times(schedule)), None)?;
        if let Some(rule) = &schedule.rule {
            self.append(&id, routine_keys::RULE, Some(&rule.format()), None)?;
        }
        if let Some(ring) = ring {
            write_ring_copy(self, &id, ring, None)?;
        }
        if let Some(birthday) = birthday {
            self.append(&id, routine_keys::BIRTHDAY, Some(birthday), None)?;
        }
        Ok(())
    }

    /// The "From `<name>`" badge of the Note `note_id` (Q463), as the Dart
    /// core's `packFrom`: the sender's Profile id and the name it shows
    /// with, the user's Override or the name kept here when their Profile
    /// is kept, else the name the Pack carried; none when it has none, or
    /// it was removed. Only what the user's own Devices wrote counts
    /// (`own_current`, Q554 (a)): another person's Device in a Shared
    /// Area can neither set nor change it.
    pub fn pack_from(&self, note_id: &str) -> Result<Option<PackFrom>> {
        let Some(raw) = self.own_current(note_id, keys::FROM, &mut HashMap::new())? else {
            return Ok(None);
        };
        self.pack_from_of(&raw)
    }

    /// [`Store::pack_from`] of each of the Notes `note_ids` that has the
    /// badge, read in one query however many there are (obf-1069), as
    /// the Dart core's `packFromsOf`: from what the user's own Devices
    /// wrote alone, as there.
    pub fn pack_froms_of(&self, note_ids: &[String]) -> Result<HashMap<String, PackFrom>> {
        let logged = self.logged_fields_of(note_ids.iter().map(String::as_str), &[keys::FROM])?;
        let mut own = HashMap::new();
        let mut out = HashMap::new();
        for id in note_ids {
            let Some(kept) = logged.get(id) else {
                continue;
            };
            if let Some(raw) = self.latest_by_own(kept, keys::FROM, &mut own)?
                && let Some(from) = self.pack_from_of(&raw)?
            {
                out.insert(id.clone(), from);
            }
        }
        Ok(out)
    }

    /// The badge the stored value `raw` of a Note's `from` makes, as
    /// [`Store::pack_from`] shows it.
    fn pack_from_of(&self, raw: &str) -> Result<Option<PackFrom>> {
        let Ok(Value::Object(json)) = serde_json::from_str::<Value>(raw) else {
            return Ok(None);
        };
        let (Some(id), Some(name)) = (
            json.get("id").and_then(Value::as_str),
            json.get("name").and_then(Value::as_str),
        ) else {
            return Ok(None);
        };
        let mut kept = false;
        for p in self.kept_people()? {
            if self.resolve_person(&p.id)? == id {
                kept = true;
                break;
            }
        }
        let name = if kept {
            self.person_shown(id)?.name
        } else {
            name.to_string()
        };
        Ok(Some(PackFrom {
            id: id.to_string(),
            name,
        }))
    }

    /// Removes the "From `<name>`" badge of the Note `note_id`.
    pub fn remove_pack_from(&self, note_id: &str) -> Result<()> {
        if self
            .own_current(note_id, keys::FROM, &mut HashMap::new())?
            .is_none()
        {
            return Ok(());
        }
        if !self.may_change(note_id)? {
            return Err(Error::Invalid(format!("may not change {note_id}")));
        }
        self.append(note_id, keys::FROM, None, None).map(drop)
    }

    /// Brings back the "From `<name>`" badge of the Note `note_id` that
    /// [`Store::remove_pack_from`] took away, as the user's own Devices
    /// last wrote it (#268). Nothing while it shows, or when it never had
    /// one.
    pub fn restore_pack_from(&self, note_id: &str) -> Result<()> {
        let mut own = HashMap::new();
        if self.own_current(note_id, keys::FROM, &mut own)?.is_some() {
            return Ok(());
        }
        let mut last: Option<Entry> = None;
        for e in self.logged_history(note_id)? {
            if e.field != keys::FROM
                || e.value.is_none()
                || !self.written_by_own_in(&e.device, &mut own)?
            {
                continue;
            }
            if last
                .as_ref()
                .is_none_or(|l| Store::latest_wins(&e, l) == Ordering::Greater)
            {
                last = Some(e);
            }
        }
        let Some(last) = last else {
            return Ok(());
        };
        if !self.may_change(note_id)? {
            return Err(Error::Invalid(format!("may not change {note_id}")));
        }
        self.append(note_id, keys::FROM, last.value.as_deref(), None)
            .map(drop)
    }
}

/// The Note `n` with every app link in its text and its Sections' to a
/// Note of `copies` pointing at that Note's copy (obf-1391), as the Dart
/// core's `_writeNote` writes them.
fn relinked_note(n: &PackNote, copies: &HashMap<String, String>) -> PackNote {
    let mut out = n.clone();
    out.text = relinked_text(&n.text, &n.format, n.version, copies);
    for s in &mut out.sections {
        s.text = relinked_text(&s.text, &s.format, s.version, copies);
    }
    out
}

/// `text` in `format` of `version` with every app link to a Note of
/// `copies` pointing at that Note's copy (obf-1391), as Grooming points
/// them ([`crate::grooming::relinked`]): only in a formatted text this
/// version may change, as only there a link is one. As the Dart core's
/// `_relinked`.
fn relinked_text(
    text: &str,
    format: &str,
    version: i64,
    copies: &HashMap<String, String>,
) -> String {
    if format != text_format::MARKDOWN || !StoredText::of(format, text, version).editable {
        return text.to_string();
    }
    relinked_by(text, |id| copies.get(id).cloned())
}

/// `name`, or with ` (<suffix>)` after it when `taken` holds it, or the
/// first of ` (<suffix> 2)`, ` (<suffix> 3)` and on that is free.
fn landing(name: &str, suffix: &str, taken: &HashSet<String>) -> String {
    if !taken.contains(name) {
        return name.to_string();
    }
    let first = format!("{name} ({suffix})");
    if !taken.contains(&first) {
        return first;
    }
    (2..)
        .map(|n| format!("{name} ({suffix} {n})"))
        .find(|candidate| !taken.contains(candidate))
        .unwrap_or_default()
}

/// Whether the Reminder `s` is past on `today` at the wall clock's
/// minute of the day `minute`: on a day before, or today at a time
/// before this minute.
fn past(s: &Schedule, today: Day, minute: u32) -> bool {
    if s.start < today {
        return true;
    }
    if today < s.start {
        return false;
    }
    s.times
        .first()
        .is_some_and(|time| time.hour.saturating_mul(60).saturating_add(time.minute) < minute)
}

/// The Routine `s` starting on `today` (Q464), its times and rule kept.
/// A rule that takes its day from its start, weekly naming no weekday or
/// monthly or yearly naming no day, starts on the first day from `today`
/// on that it fell on, so it keeps its weekday or its day of the month or
/// the year (obf-1396): the rule read every period, without its COUNT and
/// UNTIL, as the Schedule reads it, so a 29 February starts on the next
/// one and a 31st on the next month that has it. One that falls on no day
/// within [`Schedule::LOOK_AHEAD_YEARS`] starts on `today`.
fn from_day(s: &Schedule, today: Day) -> Schedule {
    let start = match &s.rule {
        Some(rule)
            if rule.frequency != Frequency::Daily
                && rule.by_day.is_empty()
                && rule.by_month_day.is_empty() =>
        {
            let open = Schedule {
                start: s.start,
                times: Vec::new(),
                rule: Some(Recurrence {
                    by_month: rule.by_month.clone(),
                    ..Recurrence::every(rule.frequency, 1)
                }),
            };
            open.next(today, 1).first().map_or(today, |o| o.day)
        }
        _ => today,
    };
    Schedule {
        start,
        times: s.times.clone(),
        rule: s.rule.clone(),
    }
}

#[cfg(test)]
mod tests;
