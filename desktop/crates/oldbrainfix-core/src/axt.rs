//! AXT files (obf-1144, ADR 0056), as the Dart core's `axt.dart`:
//! Notes, with their Reminders and Routines, as records of the open
//! standard AXT for small apps to exchange typed records, written and
//! read through the library `axt-protocol`. A Note goes as an AXT
//! `Note`, a Note with a Reminder or Routine as a `Task`; a `Note`, a
//! `Task` and an `Appointment` that come in become Notes, a `Person` a
//! Person, and every other type a Plain Note of its fields by their
//! names and icons (obf-1033, obf-1290, ADR 0085), each with the
//! Relations of its record: a record linked to another record of its
//! sender becomes a part of that record's Note (obf-1289, ADR 0073), and
//! a numeric `Measurement` so linked an entry of a Tally that is
//! (obf-1290). Both cores write the same records; the file's bytes differ, as the
//! library draws its sync marker and the low bits of each version at
//! random. A Profile goes as a record of Old Brain Fix's own type, in a
//! file or between two phones nearby ([`profile`]).

use std::collections::{BTreeMap, HashMap, HashSet};
use std::convert::Infallible;
use std::time::{Duration as StdDuration, SystemTime, UNIX_EPOCH};

use axt_protocol::examples as ax;
use axt_protocol::{
    AxtNode, EncryptionSeed, NodeConfig, Outcome, OutgoingRecord, RecordChange, RecordResult,
    SigningSeed, Store as AxtStore, TypeDescription, Value,
};
use chrono::{DateTime, Datelike, Timelike, Utc};
use serde_json::{Value as Json, json};
use sha2::{Digest, Sha256};

use crate::box_keys::box_secret_of;
use crate::entry::{dart_iso, parse_time};
use crate::logins::Logins;
use crate::note_kinds;
use crate::notes::{Note, Notes, keys as note_keys};
use crate::person_notes::{
    Birthday, PersonAddress, PersonEmail, PersonNotes, PersonPhone, keys as person_keys, street_of,
};
use crate::places::Places;
use crate::relations::{Relation, Relations, keys as relation_keys, kinds as relation_kinds};
use crate::routines::{Routine, Routines, heads_up_keys, keys as routine_keys};
use crate::schedule::{ClockTime, Day, Occurrence, Recurrence, Schedule, Until, WallClock};
use crate::signing::device_id_from_key;
use crate::store::Store;
use crate::tallies::{Tallies, keys as tally_keys};
use crate::tally_units::{self, UnitSystem};
use crate::text_format;
use crate::text_tags;
use crate::{Error, Result};

/// The full names of the AXT types Old Brain Fix writes or maps.
pub mod types {
    pub const NOTE: &str = "axt.example.v1.Note";
    pub const TASK: &str = "axt.example.v1.Task";
    pub const APPOINTMENT: &str = "axt.example.v1.Appointment";
    pub const PERSON: &str = "axt.example.v1.Person";
    pub const PET: &str = "axt.example.v1.Pet";
    pub const MEASUREMENT: &str = "axt.example.v1.Measurement";

    /// Old Brain Fix's own type of a Profile card (obf-1332, ADR 0088): a
    /// record of it is never a Note; its card goes to the card reader.
    pub const PROFILE_CARD: &str = "oldbrainfix.v1.ProfileCard";

    /// The types a record of becomes a Note of their own kind; a record
    /// of any other type becomes a Plain Note of its fields (ADR 0085).
    pub const TAKEN: [&str; 4] = [NOTE, TASK, APPOINTMENT, PERSON];

    /// The types whose Note an update gives the record's Reminder or
    /// Routine, or none.
    pub(super) const SCHEDULED: [&str; 3] = [NOTE, TASK, APPOINTMENT];
}

mod key;
pub mod nearby;
pub mod profile;
mod state;

pub use key::{SEED_BYTES as AXT_SEED_BYTES, SETTING as AXT_KEY_SETTING};
pub use state::AxtState;

pub mod keys {
    /// On a Note taken from an AXT file: `{"id":…,"sender":…,"type":…,
    /// "version":…}` ([`super::AxtFrom`]). Only what the user's own
    /// Devices wrote counts.
    pub const FROM: &str = "axtFrom";
}

/// A file that is no AXT file this app can read: no Avro container, a
/// signature that does not hold, a header of another format.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct NotAnAxtFile;

/// Where a Note taken from an AXT file came from: the record `id` as its
/// `sender` wrote it, the sender's key as hexadecimal text, the record's
/// `type_name` and the `version` taken.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AxtFrom {
    pub sender: String,
    pub id: String,
    pub type_name: String,
    pub version: i64,
}

impl AxtFrom {
    /// Keys sorted, no spaces, the same bytes from both cores.
    pub fn encode(&self) -> String {
        json!({
            "id": self.id,
            "sender": self.sender,
            "type": self.type_name,
            "version": self.version,
        })
        .to_string()
    }

    /// What `raw` holds, or `None` when it is none.
    pub fn parse(raw: Option<&str>) -> Option<AxtFrom> {
        let json: serde_json::Value = serde_json::from_str(raw?).ok()?;
        let sender = json.get("sender")?.as_str()?;
        let key = sender.len() == 64
            && sender
                .bytes()
                .all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b));
        if !key {
            return None;
        }
        Some(AxtFrom {
            sender: sender.to_string(),
            id: json.get("id")?.as_str()?.to_string(),
            type_name: json.get("type")?.as_str()?.to_string(),
            version: json.get("version")?.as_i64()?,
        })
    }
}

/// A Note as a record of an AXT file makes it, before it is taken, as
/// the Dart core's `AxtNoteDraft`: its `text` in `format`, and for a
/// `Task` with a due date or an `Appointment` its Reminder or Routine,
/// the first Occurrence Done or not, and the Heads-ups of an
/// `Appointment`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AxtNoteDraft {
    pub text: String,
    pub format: String,
    pub schedule: Option<Schedule>,
    /// Whether the first Occurrence of `schedule` is Done.
    pub done: bool,
    /// When it was checked off, or `None` when not known: it is then
    /// taken as checked off when it is taken.
    pub done_at: Option<DateTime<Utc>>,
    /// Minutes before each Occurrence, ascending.
    pub heads_ups: Vec<i64>,
    /// The fields of a `Person`; `None` for every other type.
    pub person: Option<AxtPersonDraft>,
    /// The record's relations to other records, in its order.
    pub relations: Vec<AxtRelationDraft>,
    /// The entry of a numeric `Measurement`, which it becomes in place
    /// of the Note where it links to a Note (obf-1290); `None` for every
    /// other record.
    pub measure: Option<AxtMeasureDraft>,
}

/// A numeric `Measurement` as it becomes an entry of a Tally (obf-1290,
/// ADR 0085), as the Dart core's `AxtMeasureDraft`: the `quantity` that
/// names the Tally and its field, the field's `unit` (a known unit's
/// code, or the UCUM code as typed, empty for a count), the `value` in
/// that unit's base unit as the log keeps it
/// ([`tally_units::encode_number`]), when it was measured, `at`, and its
/// notes on one line, `line`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AxtMeasureDraft {
    pub quantity: String,
    pub unit: String,
    pub value: String,
    pub at: DateTime<Utc>,
    pub line: String,
}

/// The fields a record of `Person` gives its Person (ADR 0075, 0085), as
/// the Dart core's `AxtPersonDraft`: the name parts on one line each,
/// trimmed, `None` for none; the birthday of a day there is, with or
/// without its year; and the phone numbers, email addresses and postal
/// addresses in the record's order, an item without its number, address
/// or any part left out.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct AxtPersonDraft {
    pub prefix: Option<String>,
    pub given_name: Option<String>,
    pub middle_name: Option<String>,
    pub family_name: Option<String>,
    pub suffix: Option<String>,
    pub birthday: Option<Birthday>,
    pub phones: Vec<PersonPhone>,
    pub emails: Vec<PersonEmail>,
    pub addresses: Vec<PersonAddress>,
}

/// A relation a record holds to another record (AXT `spec/fields.md`,
/// section 11), as it may become a Relation of its Note (ADR 0072, 0085),
/// as the Dart core's `AxtRelationDraft`: its `id`, the relation's UUID
/// as 32 lower-case hexadecimal digits, its `kind`, the `target` record's
/// id as written, the `sender` that record names, as hexadecimal text,
/// `None` for the file's own, and its `note`. A relation to a thing
/// outside AXT, one whose kind is no name and one whose note is longer
/// than [`relation_keys::MAX_NOTE_BYTES`] are none.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AxtRelationDraft {
    pub id: String,
    pub kind: String,
    pub target: String,
    pub sender: Option<String>,
    pub note: String,
}

/// What a record of a file is to the Notes taken from that sender before
/// (obf-1147), as the Dart core's `AxtRecordKind`, by the record id and
/// the sender's key their [`AxtFrom`] names, as the user's own Devices
/// wrote it.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum AxtRecordKind {
    /// A record no Note was taken from, of any type, that came in
    /// whole, to become a new Note.
    New,
    /// A later version of a record a Note was taken from: it rewrites the
    /// Note's text and its Reminder or Routine.
    Update,
    /// A later deletion of such a record: it moves the Note
    /// to the trash.
    Deletion,
    /// A record that may not change the Note taken under its id: one of
    /// another sender, one of another type than the Note was taken as, or
    /// one the library refused.
    Refused,
    /// A version of the record no later than the one taken: nothing to do.
    Stale,
    /// Nothing to take: a record the library refused, or a deletion of a
    /// record no Note was taken from.
    None,
}

impl AxtRecordKind {
    /// How the fixtures and the Dart core name it.
    pub fn code(self) -> &'static str {
        match self {
            AxtRecordKind::New => "new",
            AxtRecordKind::Update => "update",
            AxtRecordKind::Deletion => "deletion",
            AxtRecordKind::Refused => "refused",
            AxtRecordKind::Stale => "stale",
            AxtRecordKind::None => "none",
        }
    }
}

/// One record of an AXT file, as its last message the library applied
/// leaves it: its `id` as its sender wrote it, its `version`, its
/// `type_name` when it came in whole, and `result`, what the library made
/// of that message (`APPLIED`, or why not). A record that came in whole
/// has its `draft`; a deletion has none. `kind` says what it is to
/// the Notes taken before, `note_id` which Note it updates, deletes or
/// may not change, and `kept` whether the user changed that Note since it
/// was taken or last updated, so that nothing changes.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AxtRecord {
    pub id: String,
    pub version: i64,
    pub type_name: Option<String>,
    pub result: String,
    pub draft: Option<AxtNoteDraft>,
    pub kind: AxtRecordKind,
    pub note_id: Option<String>,
    pub kept: bool,
}

impl AxtRecord {
    /// Whether it becomes a new Note when taken: a record that came in
    /// whole, under an id no Note was taken from.
    pub fn taken(&self) -> bool {
        self.kind == AxtRecordKind::New
    }

    /// Whether taking it updates or deletes the Note it was taken as,
    /// unless the user changed that Note since (`kept`).
    pub fn changes(&self) -> bool {
        matches!(self.kind, AxtRecordKind::Update | AxtRecordKind::Deletion)
    }

    fn classified(&self, kind: AxtRecordKind, note_id: Option<&str>, kept: bool) -> AxtRecord {
        AxtRecord {
            kind,
            note_id: note_id.map(str::to_string),
            kept,
            ..self.clone()
        }
    }
}

/// A Note taken from a record: its id, where it came from, and the entry
/// of the user's own Devices that says so last.
struct Taken {
    note_id: String,
    from: AxtFrom,
    entry: crate::entry::Entry,
}

/// The Note `taken` from a record that `sender` changes, as the Dart
/// core's `_ofSender`: of those it took the one of the highest version,
/// the first by id where they tie; `None` when all came from other
/// senders.
fn of_sender<'a>(taken: &'a [Taken], sender: &str) -> Option<&'a Taken> {
    let mut target: Option<&Taken> = None;
    for t in taken {
        if t.from.sender != sender {
            continue;
        }
        if target.is_none_or(|h| t.from.version > h.from.version) {
            target = Some(t);
        }
    }
    target
}

/// What taking writes ([`Store::axt_take_with`]): the records chosen,
/// each as it is to the Notes taken before now, and the Note taken from
/// each record of the file's sender, by the record id in lower case.
struct Plan {
    records: Vec<AxtRecord>,
    targets: HashMap<String, String>,
}

/// What an AXT file holds, checked as a whole and read, nothing taken
/// yet, as the Dart core's `AxtFile`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AxtFile {
    /// The key that signed it, as hexadecimal text.
    pub sender: String,
    /// Its short fingerprint, for the user to compare.
    pub short_fingerprint: String,
    /// The app name its manifest gives.
    pub app_name: Option<String>,
    /// Whether the key is the user's own: their Profile's AXT key, or one
    /// of their own Devices' keys (ADR 0084).
    pub from_own_device: bool,
    /// Each record once, where its last message lies in the file.
    pub records: Vec<AxtRecord>,
    /// Whether the person is asked before it is taken (ADR 0085): its
    /// sender is none the library's state here remembers, or it is a
    /// file of the user's own, which would make every Note again. A file
    /// of a remembered sender is taken whole without asking.
    pub asks: bool,
    /// The file as it was read, which [`Store::axt_take_with`] applies
    /// through the library; `None` for none, which is then taken without
    /// the library.
    pub bytes: Option<Vec<u8>>,
    /// The Profile cards its `ProfileCard` records hold (obf-1332, ADR
    /// 0088), in the file's order, for [`Store::axt_open_profiles`]: such
    /// a record is in none of `records`. A file holding one always asks
    /// and is taken without the library, so its sender is never
    /// remembered for it.
    pub profile_cards: Vec<String>,
}

impl AxtFile {
    /// The records that become new Notes when taken, in the file's order.
    pub fn taken(&self) -> Vec<&AxtRecord> {
        self.records.iter().filter(|r| r.taken()).collect()
    }

    /// The records that update or delete a Note taken before, in the
    /// file's order, those the user changed since among them (`kept`).
    pub fn changes(&self) -> Vec<&AxtRecord> {
        self.records.iter().filter(|r| r.changes()).collect()
    }

    /// The others, in the file's order: of another type, a deletion of a
    /// record never taken, one the library refused, one that may not
    /// change the Note taken under its id, or one no later than it.
    pub fn not_taken(&self) -> Vec<&AxtRecord> {
        self.records
            .iter()
            .filter(|r| !r.taken() && !r.changes())
            .collect()
    }
}

fn axt_error(e: axt_protocol::Error) -> Error {
    Error::Invalid(format!("axt: {e}"))
}

/// The four types as the library reads them: Note, Task, Appointment,
/// Person.
pub fn type_descriptions() -> Result<Vec<TypeDescription>> {
    Ok(vec![
        ax::Note::description().map_err(axt_error)?,
        ax::Task::description().map_err(axt_error)?,
        ax::Appointment::description().map_err(axt_error)?,
        ax::Person::description().map_err(axt_error)?,
    ])
}

fn s(text: &str) -> Value {
    Value::String(text.to_string())
}

fn record(fields: Vec<(&str, Value)>) -> Value {
    Value::Record(
        fields
            .into_iter()
            .map(|(k, v)| (k.to_string(), v))
            .collect(),
    )
}

fn take(type_name: &str, purpose: &str, de: &str) -> Value {
    record(vec![
        ("type", s(type_name)),
        ("min_version", Value::Int(1)),
        ("max_version", Value::Null),
        ("purpose", s(purpose)),
        (
            "purpose_translations",
            Value::Map(BTreeMap::from([("de".to_string(), s(de))])),
        ),
    ])
}

/// The manifest Old Brain Fix writes into every AXT file and reads every
/// file with, without its revision, as the Dart core's `axtManifest`
/// (ADR 0085): it takes Appointments, Tasks, Notes and Persons, each with
/// its sentence, and any other type; it sends Notes and Tasks.
fn manifest() -> Value {
    record(vec![
        ("app_name", s("Old Brain Fix")),
        ("app_url", Value::Null),
        ("formats", Value::Array(vec![Value::Int(1)])),
        (
            "takes",
            Value::Array(vec![
                take(
                    types::APPOINTMENT,
                    "An Appointment becomes a Note with a Reminder at its start.",
                    "Ein Termin wird zu einer Notiz mit einer Erinnerung zu seinem Beginn.",
                ),
                take(
                    types::TASK,
                    "A Task becomes a Note with a Reminder or Routine.",
                    "Eine Aufgabe wird zu einer Notiz mit einer Erinnerung oder Routine.",
                ),
                take(
                    types::NOTE,
                    "A Note becomes a Note.",
                    "Eine Notiz wird zu einer Notiz.",
                ),
                take(
                    types::PERSON,
                    "A Person becomes a Person with its names, birthday, phone numbers, \
                     email and postal addresses.",
                    "Eine Person wird zu einer Person mit ihren Namen, Geburtstag, \
                     Telefonnummern, E-Mail-Adressen und Anschriften.",
                ),
            ]),
        ),
        (
            "any_type",
            record(vec![
                (
                    "purpose",
                    s(
                        "Any other type becomes a Note that shows its fields by their names, \
                       filed into Unsorted.",
                    ),
                ),
                (
                    "purpose_translations",
                    Value::Map(BTreeMap::from([(
                        "de".to_string(),
                        s(
                            "Jeder andere Typ wird zu einer Notiz, die seine Felder mit ihren \
                           Namen zeigt, abgelegt in Unsortiert.",
                        ),
                    )])),
                ),
            ]),
        ),
        (
            "sends",
            Value::Array(
                [types::NOTE, types::TASK]
                    .into_iter()
                    .map(|t| {
                        record(vec![
                            ("type", s(t)),
                            ("min_version", Value::Int(1)),
                            ("max_version", Value::Int(1)),
                            ("proposals", Value::Boolean(false)),
                        ])
                    })
                    .collect(),
            ),
        ),
        ("encryption_key", Value::Null),
        ("relay", Value::Null),
    ])
}

/// The manifest Old Brain Fix writes into every AXT file and reads every
/// file with.
pub fn axt_manifest() -> Value {
    manifest()
}

/// The AXT id of the Note `note_id` as a record of `type_name`, as the
/// Dart core's `axtRecordId`: as a `Note`, its 32 hexadecimal digits as a
/// UUID of version 4, the bits of the version and the variant set; an id
/// of another form, and the Note as a record of another type, through
/// SHA-256 first. A record keeps its type for its whole life, so a Note
/// that gains a Reminder goes as a `Task` of an id of its own.
pub fn record_id(note_id: &str, type_name: &str) -> String {
    let digits = note_id.strip_prefix("note:").unwrap_or("");
    let note = type_name == types::NOTE;
    let hex32 = note
        && digits.len() == 32
        && digits
            .bytes()
            .all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b));
    let seed = if note {
        format!("oldbrainfix:axt:{note_id}")
    } else {
        format!("oldbrainfix:axt:{type_name}:{note_id}")
    };
    let mut bytes: Vec<u8> = match hex::decode(digits) {
        Ok(bytes) if hex32 => bytes,
        _ => Sha256::digest(seed.as_bytes())
            .iter()
            .take(16)
            .copied()
            .collect(),
    };
    if let Some(b) = bytes.get_mut(6) {
        *b = 0x40 | (*b & 0x0f);
    }
    if let Some(b) = bytes.get_mut(8) {
        *b = 0x80 | (*b & 0x3f);
    }
    let part = |from: usize, to: usize| bytes.get(from..to).map(hex::encode).unwrap_or_default();
    format!(
        "{}-{}-{}-{}-{}",
        part(0, 4),
        part(4, 6),
        part(6, 8),
        part(8, 10),
        part(10, 16)
    )
}

/// The key-value store the library keeps its state in while it reads a
/// file: in memory only, as nothing of it outlives the file (ADR 0056).
#[derive(Default, Clone)]
struct MemoryStore {
    values: BTreeMap<String, Vec<u8>>,
}

impl AxtStore for MemoryStore {
    type Error = Infallible;

    fn read(&self, key: &str) -> std::result::Result<Option<Vec<u8>>, Infallible> {
        Ok(self.values.get(key).cloned())
    }

    fn write(&mut self, key: &str, value: &[u8]) -> std::result::Result<(), Infallible> {
        self.values.insert(key.to_string(), value.to_vec());
        Ok(())
    }

    fn delete(&mut self, key: &str) -> std::result::Result<(), Infallible> {
        self.values.remove(key);
        Ok(())
    }

    fn list(&self, prefix: &str) -> std::result::Result<Vec<String>, Infallible> {
        Ok(self
            .values
            .keys()
            .filter(|k| k.starts_with(prefix))
            .cloned()
            .collect())
    }

    fn transaction<T>(
        &mut self,
        body: impl FnOnce(&mut Self) -> std::result::Result<T, axt_protocol::Error>,
    ) -> std::result::Result<T, axt_protocol::Error> {
        let before = self.values.clone();
        let out = body(self);
        if out.is_err() {
            self.values = before;
        }
        out
    }
}

impl MemoryStore {
    /// The descriptions the library kept of the types of the file it
    /// applied, under `description/…` (ADR 0085), in their JSON form by
    /// their full names, as the Dart core's `descriptions`; of two of one
    /// name, the one whose fingerprint sorts first.
    fn descriptions(&self) -> BTreeMap<String, Json> {
        let mut found: Vec<(String, String, Json)> = Vec::new();
        for (key, value) in &self.values {
            if !key.starts_with("description/") {
                continue;
            }
            let Ok(json) = serde_json::from_slice::<Json>(value) else {
                continue;
            };
            if let Ok(description) = TypeDescription::from_json(&json)
                && json.is_object()
            {
                let print = hex::encode(description.fingerprint().0);
                found.push((print, description.name().to_string(), json));
            }
        }
        found.sort_by(|a, b| a.0.cmp(&b.0));
        let mut by_name = BTreeMap::new();
        for (_, name, json) in found {
            by_name.entry(name).or_insert(json);
        }
        by_name
    }
}

fn system_time(at: DateTime<Utc>) -> SystemTime {
    match u64::try_from(at.timestamp_millis()) {
        Ok(ms) => UNIX_EPOCH
            .checked_add(StdDuration::from_millis(ms))
            .unwrap_or(UNIX_EPOCH),
        Err(_) => UNIX_EPOCH,
    }
}

impl Store {
    /// The AXT file of the Notes `note_ids`, in their order, signed with
    /// the Profile's AXT key, made here when none counts (ADR 0084), or,
    /// without an own Profile, with this Device's key, as the Dart core's
    /// `AxtFiles.write`: each as an AXT `Note`, or as a `Task` when it
    /// has a Reminder or Routine. An id that is no Note, or one in the
    /// trash or merged into another, is left out. Its record id is
    /// [`record_id`], its version the one it had while it is the same,
    /// otherwise a stamp of the store's now above every version this
    /// Device gave before, kept in the library's state ([`AxtState`]). A
    /// Login goes with its username and addresses as lines of its text,
    /// as [`Store::axt_write_with`] without its secrets.
    pub fn axt_write(&self, note_ids: &[String]) -> Result<Vec<u8>> {
        self.axt_write_with(note_ids, false)
    }

    /// [`Store::axt_write`], a Login's password and one-time code in its
    /// text when `secrets` (obf-1200), the person's answer to the question
    /// the export asks.
    pub fn axt_write_with(&self, note_ids: &[String], secrets: bool) -> Result<Vec<u8>> {
        let descriptions = type_descriptions()?;
        let values = self.axt_outgoing(note_ids, secrets)?;
        let mut records = Vec::new();
        for (id, type_name, value) in values {
            let description = descriptions
                .iter()
                .find(|d| d.name() == type_name)
                .ok_or_else(|| Error::Invalid(format!("axt: no type {type_name}")))?;
            records.push(OutgoingRecord::new(id, description, value));
        }
        let seed = self.axt_sending_seed()?;
        let at = self.now();
        let mut config = NodeConfig::new(manifest());
        config.readers = descriptions.clone();
        config.clock = Box::new(move || system_time(at));
        // The state read, the file written and what changed written back
        // in one transaction: nothing else of the store between.
        self.batch(|| {
            let mut node = AxtNode::open(
                AxtState::load(self)?,
                SigningSeed::new(seed),
                EncryptionSeed::new(box_secret_of(&seed)),
                config,
            );
            let file = node.write_file(&records, None, false).map_err(axt_error)?;
            node.store_mut().commit(self)?;
            Ok(file)
        })
    }

    /// The key this Device sends with ([`Store::axt_write`]): the
    /// Profile's AXT key, made where none counts yet, or this Device's key
    /// without an own Profile.
    fn axt_sending_seed(&self) -> Result<[u8; 32]> {
        Ok(
            match self.make_axt_key(&mut crate::backup::system_random)? {
                Some(seed) => seed,
                None => *self.signing_key()?.seed(),
            },
        )
    }

    /// The record id, type and value of each of `note_ids` in the lists,
    /// as [`Store::axt_write_with`] sends them, in their order.
    fn axt_outgoing(
        &self,
        note_ids: &[String],
        secrets: bool,
    ) -> Result<Vec<(String, &'static str, Value)>> {
        let notes = Notes::new(self);
        let by_note = self.axt_routines_by_note()?;
        let mut values = Vec::new();
        for id in note_ids {
            let Some(note) = notes.by_id(id)? else {
                continue;
            };
            if note.is_trashed() || note.is_merged() {
                continue;
            }
            let routines = by_note.get(id).map(Vec::as_slice).unwrap_or(&[]);
            let changed = self.axt_latest_change(&note, routines)?;
            let login = Logins::new(self).export_text(id, secrets)?;
            let (type_name, value) = record_of(&note, routines, changed, login.as_deref());
            values.push((record_id(id, type_name), type_name, value));
        }
        Ok(values)
    }

    /// The AXT type and value the Note `note_id` goes as
    /// ([`Store::axt_write`]); `None` when it is no Note in the lists.
    pub fn axt_record_of(&self, note_id: &str) -> Result<Option<(&'static str, Value)>> {
        self.axt_record_with(note_id, false)
    }

    /// [`Store::axt_record_of`], a Login's password and one-time code in
    /// its text when `secrets` (obf-1200).
    pub fn axt_record_with(
        &self,
        note_id: &str,
        secrets: bool,
    ) -> Result<Option<(&'static str, Value)>> {
        let Some(note) = Notes::new(self).by_id(note_id)? else {
            return Ok(None);
        };
        if note.is_trashed() || note.is_merged() {
            return Ok(None);
        }
        let by_note = self.axt_routines_by_note()?;
        let routines = by_note.get(note_id).map(Vec::as_slice).unwrap_or(&[]);
        let changed = self.axt_latest_change(&note, routines)?;
        let login = Logins::new(self).export_text(note_id, secrets)?;
        Ok(Some(record_of(&note, routines, changed, login.as_deref())))
    }

    /// The Routines and Reminders of each Note, those of the Notes merged
    /// into it included, read once.
    fn axt_routines_by_note(&self) -> Result<HashMap<String, Vec<Routine>>> {
        let mut by_note: HashMap<String, Vec<Routine>> = HashMap::new();
        for (routine, note) in Routines::new(self).all_with_notes()? {
            if let Some(note) = note {
                by_note.entry(note.id).or_default().push(routine);
            }
        }
        Ok(by_note)
    }

    /// The date of the latest entry of `note` and of its `routines`.
    fn axt_latest_change(&self, note: &Note, routines: &[Routine]) -> Result<DateTime<Utc>> {
        let mut latest = note.captured;
        let ids = std::iter::once(note.id.as_str()).chain(routines.iter().map(|r| r.id.as_str()));
        for id in ids {
            for e in self.logged_history(id)? {
                let date = parse_time(&e.date)?;
                if date > latest {
                    latest = date;
                }
            }
        }
        Ok(latest)
    }

    /// Reads the AXT file `bytes`, as the Dart core's `AxtFiles.read`:
    /// checks it as a whole, signatures and all, and reads each of its
    /// records, applying nothing. A record of a type none of
    /// [`types::TAKEN`] reads by the description its sender wrote into the
    /// file (ADR 0085). Times in a zone are put on this Device's wall
    /// clock by `wall_clock`. Whether it [`AxtFile::asks`] is read from
    /// the library's state here, which stays as it is. [`NotAnAxtFile`]
    /// for a file the library rejects as a whole.
    pub fn axt_read(
        &self,
        bytes: &[u8],
        wall_clock: &WallClock,
    ) -> Result<std::result::Result<AxtFile, NotAnAxtFile>> {
        let mut config = NodeConfig::new(manifest());
        config.readers = type_descriptions()?;
        let now = self.now();
        config.clock = Box::new(move || system_time(now));
        // A key of its own: nothing is signed with it, and no file can
        // pass for one of this reader's own.
        let seed = crate::keys::random_bytes::<32>()?;
        let mut node = AxtNode::open(
            MemoryStore::default(),
            SigningSeed::new(seed),
            EncryptionSeed::new(box_secret_of(&seed)),
            config,
        );
        let Ok(preview) = node.inspect(bytes) else {
            return Ok(Err(NotAnAxtFile));
        };
        let mut changes: Vec<RecordChange> = Vec::new();
        let result = node
            .apply(
                &preview,
                true,
                |_, change| {
                    changes.push(change);
                    Ok(())
                },
                |_, _, _| Ok(None),
            )
            .map_err(axt_error)?;
        let descriptions = node.store().descriptions();
        // Each record once, as the file leaves it: a later message of the
        // same id that the library applied replaces what came before, and
        // moves to where it lies.
        let mut records: Vec<AxtRecord> = Vec::new();
        let mut subjects: HashMap<String, String> = HashMap::new();
        let mut names: HashMap<String, String> = HashMap::new();
        let mut cards: Vec<String> = Vec::new();
        let mut card_ids: HashSet<String> = HashSet::new();
        let mut handed = changes.iter();
        for r in result.records {
            let result = r.result.as_str().to_string();
            let changed = matches!(
                r.result,
                RecordResult::Outcome(Outcome::Applied | Outcome::Merged | Outcome::Withdrawn)
            );
            let change = if changed { handed.next() } else { None };
            // A Profile card is never a Note (obf-1332): its card goes to
            // the card reader, and every later message of its id is
            // passed over.
            if card_ids.contains(&r.id) {
                continue;
            }
            if let Some(change) = change
                && change.id == r.id
                && change.type_name.as_deref() == Some(types::PROFILE_CARD)
            {
                card_ids.insert(r.id.clone());
                records.retain(|h| h.id != r.id);
                subjects.remove(&r.id);
                names.remove(&r.id);
                if let Some(card) = profile::card_of(change.value.as_ref()) {
                    cards.push(card);
                }
                continue;
            }
            let held = records.iter().position(|h| h.id == r.id);
            if !changed && held.is_some() {
                continue;
            }
            if let Some(at) = held {
                records.remove(at);
            }
            subjects.remove(&r.id);
            names.remove(&r.id);
            let (type_name, draft) = match change {
                Some(RecordChange {
                    id,
                    type_name: Some(t),
                    value: Some(value),
                    ..
                }) if *id == r.id => {
                    if t == types::MEASUREMENT
                        && let Some(Value::String(s)) = value.field("subject").map(bare)
                        && let Some(subject) = line(s)
                    {
                        subjects.insert(r.id.clone(), subject);
                    }
                    if t == types::PET
                        && let Some(Value::String(n)) = value.field("name").map(bare)
                        && let Some(name) = line(n)
                    {
                        names.insert(r.id.clone(), name);
                    }
                    (
                        Some(t.clone()),
                        draft_of(t, value, wall_clock, descriptions.get(t)),
                    )
                }
                _ => (None, None),
            };
            records.push(AxtRecord {
                id: r.id,
                version: r.version,
                type_name,
                result,
                draft,
                kind: AxtRecordKind::None,
                note_id: None,
                kept: false,
            });
        }
        let key = hex::decode(&preview.sender).unwrap_or_default();
        let own = self.axt_own_sender(&key)?;
        Ok(Ok(AxtFile {
            from_own_device: own,
            records: self.axt_classified(
                &preview.sender,
                &subjects_linked(records, &subjects, &names),
            )?,
            asks: own || !cards.is_empty() || self.axt_first_contact(bytes)?,
            bytes: Some(bytes.to_vec()),
            profile_cards: cards,
            sender: preview.sender,
            short_fingerprint: preview.short_fingerprint,
            app_name: preview.app_name,
        }))
    }

    /// The library on `store` with the key this Device receives with, as
    /// the Dart core's `_receiving`: the AXT key that counts here, or this
    /// Device's key while there is none. Nothing is made for it, so
    /// reading a file writes nothing.
    fn axt_receiving<S: AxtStore>(&self, store: S) -> Result<AxtNode<S>> {
        let seed = match self.axt_key()? {
            Some(seed) => seed,
            None => *self.signing_key()?.seed(),
        };
        let mut config = NodeConfig::new(manifest());
        config.readers = type_descriptions()?;
        let now = self.now();
        config.clock = Box::new(move || system_time(now));
        Ok(AxtNode::open(
            store,
            SigningSeed::new(seed),
            EncryptionSeed::new(box_secret_of(&seed)),
            config,
        ))
    }

    /// Whether the library's state here knows no sender of the file
    /// `bytes` (ADR 0085): read only, nothing of it is written.
    fn axt_first_contact(&self, bytes: &[u8]) -> Result<bool> {
        let node = self.axt_receiving(AxtState::load(self)?)?;
        Ok(node.inspect(bytes).map_or(true, |p| p.first_contact))
    }

    /// Whether `key` signs the user's own files, as the Dart core's
    /// `_ownSender`: the AXT key that counts here, or, for a file written
    /// before it (ADR 0084), one of the own Devices' keys.
    fn axt_own_sender(&self, key: &[u8]) -> Result<bool> {
        if self
            .axt_public_key()?
            .is_some_and(|axt| axt.as_slice() == key)
        {
            return Ok(true);
        }
        self.written_by_own(&device_id_from_key(key))
    }

    /// `records` of a file of `sender`, each with what it is to the Notes
    /// taken before, as the Dart core's `_classified`: the Note taken
    /// under its id from the same sender, by the [`AxtFrom`] the user's
    /// own Devices wrote last, the one of the highest version where two
    /// were, the first by id where they tie. A record from another
    /// sender under an id taken may change nothing.
    fn axt_classified(&self, sender: &str, records: &[AxtRecord]) -> Result<Vec<AxtRecord>> {
        let mut own = HashMap::new();
        let taken = self.axt_taken_by_record(&mut own)?;
        let mut out = Vec::with_capacity(records.len());
        for r in records {
            let held = taken.get(&r.id).map(Vec::as_slice).unwrap_or(&[]);
            out.push(self.axt_classify(r, sender, held, &mut own, false)?);
        }
        Ok(out)
    }

    /// Every Note taken from an AXT file, by the record id it came from,
    /// in the order of the Notes' ids.
    fn axt_taken_by_record(
        &self,
        own: &mut HashMap<String, bool>,
    ) -> Result<HashMap<String, Vec<Taken>>> {
        let mut ids = Vec::new();
        for (entity, _, device) in self.writers_of(&[keys::FROM])? {
            if self.written_by_own_in(&device, own)? {
                ids.push(entity);
            }
        }
        ids.sort();
        ids.dedup();
        let histories = self.logged_histories_of(ids.iter().map(String::as_str))?;
        let mut by_record: HashMap<String, Vec<Taken>> = HashMap::new();
        for id in &ids {
            let mut held: Option<&crate::entry::Entry> = None;
            for e in histories.get(id).map(Vec::as_slice).unwrap_or(&[]) {
                if e.field != keys::FROM || !self.written_by_own_in(&e.device, own)? {
                    continue;
                }
                if held.is_none_or(|h| Store::latest_wins(e, h) == std::cmp::Ordering::Greater) {
                    held = Some(e);
                }
            }
            let Some(entry) = held else {
                continue;
            };
            if let Some(from) = AxtFrom::parse(entry.value.as_deref()) {
                by_record.entry(from.id.clone()).or_default().push(Taken {
                    note_id: id.clone(),
                    from,
                    entry: entry.clone(),
                });
            }
        }
        Ok(by_record)
    }

    fn axt_classify(
        &self,
        r: &AxtRecord,
        sender: &str,
        taken: &[Taken],
        own: &mut HashMap<String, bool>,
        live: bool,
    ) -> Result<AxtRecord> {
        let Some(first) = taken.first() else {
            // A Measurement taken as an entry of a Tally before is that
            // entry (obf-1290): it stays as it was taken, in the Tally it
            // is in.
            if r.draft.as_ref().is_some_and(|d| d.measure.is_some())
                && let Some(entry) = entry_of(&r.id)
                && self.current(&entry, tally_keys::TYPE)?.is_some()
            {
                let tally = self.current(&entry, tally_keys::NOTE)?;
                return Ok(r.classified(AxtRecordKind::Stale, tally.as_deref(), false));
            }
            let kind = if r.draft.is_some() {
                AxtRecordKind::New
            } else {
                AxtRecordKind::None
            };
            return Ok(r.classified(kind, None, false));
        };
        let Some(target) = of_sender(taken, sender) else {
            return Ok(r.classified(AxtRecordKind::Refused, Some(&first.note_id), false));
        };
        let note_id = Some(target.note_id.as_str());
        let deletion =
            r.type_name.is_none() && matches!(r.result.as_str(), "APPLIED" | "WITHDRAWN");
        let data =
            r.draft.is_some() && r.type_name.as_deref() == Some(target.from.type_name.as_str());
        if !deletion && !data {
            return Ok(r.classified(AxtRecordKind::Refused, note_id, false));
        }
        // A record of a live connection has no version: the library
        // judged it already, and the Note keeps the version it was taken
        // or last updated with, so an older file stays older.
        let live_record;
        let r = if live {
            live_record = AxtRecord {
                version: target.from.version,
                ..r.clone()
            };
            &live_record
        } else if r.version <= target.from.version {
            return Ok(r.classified(AxtRecordKind::Stale, note_id, false));
        } else {
            r
        };
        let kind = if deletion {
            AxtRecordKind::Deletion
        } else {
            AxtRecordKind::Update
        };
        let kept = self.axt_changed_since(target, own)?;
        Ok(r.classified(kind, note_id, kept))
    }

    /// Whether the user changed the Note `taken` since it was taken or
    /// last updated, as the Dart core's `_changedSince`: an entry of one
    /// of their own Devices after the [`AxtFrom`] that says so, on the
    /// Note, on a Routine, Reminder or Section that ever was the Note's,
    /// on their Heads-ups, or on a Note ever merged into it. What another
    /// person's Device wrote is no change of the user's.
    fn axt_changed_since(&self, taken: &Taken, own: &mut HashMap<String, bool>) -> Result<bool> {
        let note_id = taken.note_id.as_str();
        let mut linked = self.ever_with(routine_keys::NOTE, note_id)?;
        linked.extend(self.ever_with(note_keys::MERGED, note_id)?);
        let mut entities: Vec<String> = vec![note_id.to_string()];
        for id in &linked {
            entities.push(id.clone());
            entities.push(heads_up_keys::of(id));
        }
        let histories = self.logged_histories_of(entities.iter().map(String::as_str))?;
        for (entity, entries) in &histories {
            for e in entries {
                if entity == note_id && e.field == keys::FROM {
                    continue;
                }
                if !self.written_by_own_in(&e.device, own)? {
                    continue;
                }
                if Store::latest_wins(e, &taken.entry) == std::cmp::Ordering::Greater {
                    return Ok(true);
                }
            }
        }
        Ok(false)
    }

    /// Takes the records of `file` whose ids are among `ids`, as
    /// [`Store::axt_take_with`] takes them without the library, as the
    /// Dart core's `AxtFiles.take`: whatever the sender, the library's
    /// state here stays as it is, and the next file of the sender asks
    /// again.
    pub fn axt_take(
        &self,
        file: &AxtFile,
        ids: &[String],
        place: Option<&str>,
    ) -> Result<Vec<String>> {
        let plan = self.axt_plan(&file.sender, &file.records, ids, place, false)?;
        self.batch(|| self.axt_write_plan(&file.sender, &plan, place))
    }

    /// Takes the records of `file` whose ids are among `ids`, as the Dart
    /// core's `AxtFiles.takeWith`: in the file's order, all in one batch,
    /// each as it is to the Notes taken before now, whatever `file` said
    /// when it was read. A new one becomes a new Note of this Device's,
    /// captured now: a `Note`, `Task` or `Appointment` filed into the Area
    /// or Topic `place` or left in Unsorted with `None`, with its Reminder
    /// or Routine written, not spawned, its first Occurrence Done when the
    /// record says so, and its Heads-ups; a `Person` filed so, made a
    /// Person with its fields, its birthday with its Routine as the Person
    /// page sets it (ADR 0076); a record of any other type a Plain Note of
    /// its fields in Unsorted, whatever `place` is (ADR 0085). An update
    /// rewrites the text of the Note taken from it, and its Reminder or
    /// Routine to the record's, or a Person's fields to the record's,
    /// bringing it back from the trash a deletion put it in; a deletion
    /// moves that Note to the trash with its Reminders and Routines; one
    /// whose Note the user changed since (`kept`), one refused and one
    /// stale change nothing.
    ///
    /// The record's relations to records of the same sender that Notes
    /// were taken from become Relations of its Note, new or updated (ADR
    /// 0072), written after every Note; where each came from
    /// ([`AxtFrom`]), with the record's version, is written last.
    ///
    /// The file is applied through the library on its state here
    /// ([`AxtState`]), in the same transaction as the Notes, with
    /// `remember` or when the library remembers its sender already: the
    /// sender is then remembered, and of the records chosen only those the
    /// library hands on as applied, merged or withdrawn are taken, so a
    /// record no later than the one it holds is taken neither. Without
    /// `remember`, a file of a sender not remembered is taken as
    /// [`Store::axt_take`] takes it. A file of the user's own, and one
    /// holding a Profile card (`profile_cards`), never goes through the
    /// library.
    ///
    /// Returns the new Notes' ids, then the ids of the Tally entries
    /// written (obf-1290), one for each record taken. Refused before
    /// anything is written, the library's state included, for a place
    /// that is no Area or Topic, where this Device may not write, or may
    /// not make Reminders and Routines, or may not change a Note to
    /// update or delete, and for bytes the library no longer takes as a
    /// whole.
    pub fn axt_take_with(
        &self,
        file: &AxtFile,
        ids: &[String],
        place: Option<&str>,
        remember: bool,
    ) -> Result<Vec<String>> {
        let bytes = match &file.bytes {
            Some(bytes) if !file.from_own_device && file.profile_cards.is_empty() => bytes,
            _ => return self.axt_take(file, ids, place),
        };
        self.batch(|| {
            let mut node = self.axt_receiving(AxtState::load(self)?)?;
            let preview = node
                .inspect(bytes)
                .map_err(|_| Error::Invalid("axt: no AXT file".into()))?;
            if preview.first_contact && !remember {
                return self.axt_take(file, ids, place);
            }
            let mut handed = HashSet::new();
            node.apply(
                &preview,
                true,
                |_, change| {
                    handed.insert(change.id);
                    Ok(())
                },
                |_, _, _| Ok(None),
            )
            .map_err(axt_error)?;
            let chosen: Vec<String> = ids
                .iter()
                .filter(|id| handed.contains(*id))
                .cloned()
                .collect();
            let plan = self.axt_plan(&file.sender, &file.records, &chosen, place, false)?;
            node.store_mut()
                .commit_with(self, || self.axt_write_plan(&file.sender, &plan, place))
        })
    }

    /// The records of `records` of `sender` whose ids are among `chosen`,
    /// each as it is to the Notes taken before now, and the Note taken
    /// from each record of `sender`, by its id in lower case, as the Dart
    /// core's `_plan`: checked before anything is written. `live` for the
    /// records of a live connection ([`nearby`]), which have no version
    /// of their own.
    fn axt_plan(
        &self,
        sender: &str,
        records: &[AxtRecord],
        chosen: &[String],
        place: Option<&str>,
        live: bool,
    ) -> Result<Plan> {
        let mut own = HashMap::new();
        let taken = self.axt_taken_by_record(&mut own)?;
        let mut classified = Vec::new();
        for r in records.iter().filter(|r| chosen.contains(&r.id)) {
            let held = taken.get(&r.id).map(Vec::as_slice).unwrap_or(&[]);
            classified.push(self.axt_classify(r, sender, held, &mut own, live)?);
        }
        if let Some(place) = place {
            if !Places::new(self).is_place(place)? {
                return Err(Error::Invalid(format!("{place} is no Area or Topic")));
            }
            if !self.may_write_in(place)? {
                return Err(Error::Invalid(format!(
                    "no role in the Shared Area of {place}"
                )));
            }
        }
        let area = match place {
            Some(place) => self.area_of(place)?,
            None => None,
        };
        let scheduled = classified
            .iter()
            .any(|r| r.taken() && r.draft.as_ref().is_some_and(|d| d.schedule.is_some()));
        if scheduled && !self.may_manage(area.as_deref())? {
            return Err(Error::Invalid(format!(
                "not a Manager of the Area of {}",
                place.unwrap_or_default()
            )));
        }
        for r in &classified {
            let (true, false, Some(note_id)) = (r.changes(), r.kept, r.note_id.as_deref()) else {
                continue;
            };
            if !self.may_change(note_id)? {
                return Err(Error::Invalid(format!("{note_id} may not be changed here")));
            }
            let schedules = (r.kind == AxtRecordKind::Update
                && r.draft.as_ref().is_some_and(|d| d.schedule.is_some()))
                || !self.axt_routines_of(note_id)?.is_empty();
            if schedules && !self.may_manage(self.area_of(note_id)?.as_deref())? {
                return Err(Error::Invalid(format!(
                    "not a Manager of the Area of {note_id}"
                )));
            }
        }
        let mut held: Vec<(&String, &Vec<Taken>)> = taken.iter().collect();
        held.sort_by(|a, b| a.0.cmp(b.0));
        let mut targets = HashMap::new();
        for (id, notes) in held {
            if let Some(t) = of_sender(notes, sender) {
                targets.insert(id.to_lowercase(), t.note_id.clone());
            }
        }
        Ok(Plan {
            records: classified,
            targets,
        })
    }

    /// Writes `plan` of a file of `sender`, new Notes in `place`, as the
    /// Dart core's `_write`: the Notes first, then their Relations, then
    /// the entries of the Measurements that link to a Note (obf-1290),
    /// then where each Note came from, so all a record brought lies
    /// before what says so and is no change of the user's. Returns the
    /// new Notes' ids, the Tallies made among them.
    fn axt_write_plan(
        &self,
        sender: &str,
        plan: &Plan,
        place: Option<&str>,
    ) -> Result<Vec<String>> {
        self.batch(|| {
            let mut made = Vec::new();
            let mut targets = plan.targets.clone();
            let mut holders: Vec<(String, &AxtNoteDraft)> = Vec::new();
            let mut froms: Vec<(String, AxtFrom)> = Vec::new();
            // The records that become Notes, which a Measurement may link
            // to.
            let mut notes: HashSet<String> = targets.keys().cloned().collect();
            for r in &plan.records {
                if r.kind == AxtRecordKind::New
                    && r.type_name.is_some()
                    && r.draft.as_ref().is_some_and(|d| d.measure.is_none())
                {
                    notes.insert(r.id.to_lowercase());
                }
            }
            let mut measured: Vec<(&str, &AxtMeasureDraft, String)> = Vec::new();
            for record in &plan.records {
                let note_id = record.note_id.as_deref();
                match (record.kind, &record.draft, &record.type_name, note_id) {
                    (AxtRecordKind::New, Some(draft), Some(type_name), _) => {
                        // A Note taken before that this Device may not
                        // write in takes no entry (obf-1290): the record
                        // stays a Note.
                        if let Some(measure) = &draft.measure
                            && let Some(subject) = subject_of(&record.id, draft, sender, &notes)
                            && match plan.targets.get(&subject) {
                                Some(held) => self.may_write_in(held)?,
                                None => true,
                            }
                        {
                            measured.push((&record.id, measure, subject));
                            continue;
                        }
                        let id = self.axt_make(type_name, draft, place)?;
                        made.push(id.clone());
                        targets.insert(record.id.to_lowercase(), id.clone());
                        holders.push((id.clone(), draft));
                        let from = AxtFrom {
                            sender: sender.to_string(),
                            id: record.id.clone(),
                            type_name: type_name.clone(),
                            version: record.version,
                        };
                        froms.push((id, from));
                    }
                    (AxtRecordKind::Update, Some(draft), _, Some(note_id)) if !record.kept => {
                        if let Some(from) = self.axt_update(note_id, draft)? {
                            holders.push((note_id.to_string(), draft));
                            let version = record.version;
                            froms.push((note_id.to_string(), AxtFrom { version, ..from }));
                        }
                    }
                    (AxtRecordKind::Deletion, _, _, Some(note_id)) if !record.kept => {
                        if let Some(from) = self.axt_delete(note_id)? {
                            let version = record.version;
                            froms.push((note_id.to_string(), AxtFrom { version, ..from }));
                        }
                    }
                    _ => {}
                }
            }
            for (holder, draft) in &holders {
                self.axt_relate(holder, &draft.relations, sender, &targets)?;
            }
            let mut tallies: HashMap<(String, String), String> = HashMap::new();
            for (id, measure, subject) in &measured {
                if let Some(note) = targets.get(subject) {
                    self.axt_enter(id, measure, note, &mut tallies, &mut made)?;
                }
            }
            for (note_id, from) in &froms {
                self.append(note_id, keys::FROM, Some(&from.encode()), None)?;
            }
            Ok(made)
        })
    }

    /// Writes the `Measurement` `id` as `measure` an entry of the Tally of
    /// its unit that is a part of the Note `subject` (obf-1290), as the
    /// Dart core's `_enter`: the one `tallies` holds by the Note and the
    /// unit, made in this take, else the first part of `subject` that is
    /// a Tally with a field of that unit this Device may write in, else a
    /// new Tally named by the quantity, a part of `subject`, filed where
    /// `subject` is, in Unsorted with it. The entry counts for the field
    /// of the quantity and the unit, one added where the Tally has none,
    /// a Tally in Unsorted staying there; its id is added to `made`. Its
    /// id is the record's ([`entry_of`]), so one written already is left
    /// as it is.
    fn axt_enter(
        &self,
        id: &str,
        measure: &AxtMeasureDraft,
        subject: &str,
        tallies: &mut HashMap<(String, String), String>,
        made: &mut Vec<String>,
    ) -> Result<()> {
        let Some(entry) = entry_of(id) else {
            return Ok(());
        };
        if self.current(&entry, tally_keys::TYPE)?.is_some() {
            return Ok(());
        }
        let all = Tallies::new(self);
        let key = (subject.to_string(), measure.unit.clone());
        let held = match tallies.get(&key) {
            Some(tally) => Some(tally.clone()),
            None => self.axt_tally_of(subject, &measure.unit)?,
        };
        let tally = match held {
            Some(tally) => tally,
            None => {
                let whole = Notes::new(self).by_id(subject)?.and_then(|n| n.place);
                let note = Notes::new(self)
                    .capture(&measure.quantity, whole.as_deref(), None)?
                    .id;
                self.append(
                    &note,
                    &relation_keys::of(&self.new_id()?),
                    Some(&Relation::value(relation_kinds::PART_OF, subject, "")),
                    None,
                )?;
                note
            }
        };
        tallies.insert(key, tally.clone());
        let found = all.by_note(&tally)?.and_then(|t| {
            t.fields
                .into_iter()
                .find(|f| {
                    f.note_id == tally
                        && !f.check
                        && f.unit == measure.unit
                        && f.name == measure.quantity
                })
                .map(|f| f.id)
        });
        let field = match found {
            Some(field) => field,
            None => {
                let unsorted = Notes::new(self)
                    .by_id(&tally)?
                    .is_some_and(|n| n.is_unsorted());
                let field = all.add_field(&tally, &measure.quantity, &measure.unit, None, None)?;
                // A field takes a Tally out of Unsorted; this one stays
                // with the Note it is a part of.
                if unsorted {
                    self.append(&tally, note_keys::SPAWNED, None, None)?;
                }
                field
            }
        };
        let at = dart_iso(measure.at);
        self.append(&entry, tally_keys::TYPE, Some(tally_keys::TYPE_ENTRY), None)?;
        self.append(&entry, tally_keys::NOTE, Some(&tally), None)?;
        self.append(&entry, tally_keys::AT, Some(&at), None)?;
        self.append(
            &entry,
            &tally_keys::value(&field),
            Some(&measure.value),
            None,
        )?;
        if !measure.line.is_empty() {
            self.append(&entry, tally_keys::LINE, Some(&measure.line), None)?;
        }
        made.push(entry);
        Ok(())
    }

    /// The first part of the Note `subject` (ADR 0073) that is a Tally
    /// with a number field of `unit` on its own Note and this Device may
    /// write in, as the Dart core's `_tallyOf`; `None` for none.
    fn axt_tally_of(&self, subject: &str, unit: &str) -> Result<Option<String>> {
        let all = Tallies::new(self);
        for part in Relations::new(self).parts_of(subject, &HashSet::new())? {
            let id = part.other.id;
            let fits = all.by_note(&id)?.is_some_and(|t| {
                t.fields
                    .iter()
                    .any(|f| f.note_id == id && !f.check && f.unit == unit)
            });
            if fits && self.may_write_in(&id)? {
                return Ok(Some(id));
            }
        }
        Ok(None)
    }

    /// A new Note of a record of `type_name` as `draft` makes it, in
    /// `place`; one of a type none of [`types::TAKEN`] in Unsorted.
    fn axt_make(
        &self,
        type_name: &str,
        draft: &AxtNoteDraft,
        place: Option<&str>,
    ) -> Result<String> {
        let place = if types::TAKEN.contains(&type_name) {
            place
        } else {
            None
        };
        let note = Notes::new(self).capture_as(&draft.text, &draft.format, place, None)?;
        if let Some(schedule) = &draft.schedule {
            self.axt_write_routine(&note.id, schedule, draft)?;
        }
        if let Some(person) = &draft.person {
            PersonNotes::new(self).make(&note.id)?;
            self.axt_set_person(&note.id, person)?;
        }
        Ok(note.id)
    }

    /// Sets the fields of the Person `note_id` to `person`, as the Person
    /// page sets them: a field `person` leaves empty taken off.
    fn axt_set_person(&self, note_id: &str, person: &AxtPersonDraft) -> Result<()> {
        let persons = PersonNotes::new(self);
        for (field, value) in [
            (person_keys::PREFIX, &person.prefix),
            (person_keys::GIVEN_NAME, &person.given_name),
            (person_keys::MIDDLE_NAME, &person.middle_name),
            (person_keys::FAMILY_NAME, &person.family_name),
            (person_keys::SUFFIX, &person.suffix),
        ] {
            persons.set_text(note_id, field, value.as_deref())?;
        }
        persons.set_phones(note_id, &person.phones)?;
        persons.set_emails(note_id, &person.emails)?;
        persons.set_addresses(note_id, &person.addresses)?;
        persons.set_birthday(note_id, person.birthday)
    }

    /// Gives the Note `holder` the `relations` of its record of `sender`
    /// it does not hold yet (ADR 0085), as the Dart core's `_relate`: each
    /// to the Note taken from a record of the same sender (`targets`, by
    /// the record id in lower case), under the relation's own id. One to
    /// a record of another sender, to a record no Note was taken from or
    /// to its own Note is left out, as is one under an id it holds, one of
    /// a kind and target it holds already, and one past the
    /// [`relation_keys::MAX_PER_NOTE`]th. Each is
    /// [`relation_kinds::PART_OF`] whatever its kind, so the Note shows
    /// below the one it links to (obf-1289, ADR 0073); of its own kind
    /// where that Note is a part of `holder` already, so two never hold
    /// each other.
    fn axt_relate(
        &self,
        holder: &str,
        relations: &[AxtRelationDraft],
        sender: &str,
        targets: &HashMap<String, String>,
    ) -> Result<()> {
        if relations.is_empty() {
            return Ok(());
        }
        let held = Relations::new(self).held_by(holder)?;
        let mut ids: HashSet<String> = held.iter().map(|r| r.id.clone()).collect();
        let mut pairs: HashSet<(String, String)> = held
            .iter()
            .map(|r| (r.kind.clone(), r.target.clone()))
            .collect();
        let mut count = held.len();
        for r in relations {
            if r.sender.as_deref().is_some_and(|s| s != sender) {
                continue;
            }
            let Some(target) = targets.get(&r.target.to_lowercase()) else {
                continue;
            };
            if target == holder {
                continue;
            }
            let kind = if self.axt_is_part_of(target, holder)? {
                r.kind.clone()
            } else {
                relation_kinds::PART_OF.to_string()
            };
            let pair = (kind, target.clone());
            if ids.contains(&r.id) || pairs.contains(&pair) {
                continue;
            }
            if count >= relation_keys::MAX_PER_NOTE {
                return Ok(());
            }
            self.append(
                holder,
                &relation_keys::of(&r.id),
                Some(&Relation::value(&pair.0, target, &r.note)),
                None,
            )?;
            ids.insert(r.id.clone());
            pairs.insert(pair);
            count = count.saturating_add(1);
        }
        Ok(())
    }

    /// Whether the Note `part` holds [`relation_kinds::PART_OF`] to the
    /// Note `whole`, as the Dart core's `_isPartOf`.
    fn axt_is_part_of(&self, part: &str, whole: &str) -> Result<bool> {
        Ok(Relations::new(self)
            .held_by(part)?
            .iter()
            .any(|r| r.kind == relation_kinds::PART_OF && r.target == whole))
    }

    /// The Reminders and Routines of the Note `note_id` not in the trash,
    /// by id, as the Dart core's `_routinesOf`: found by what ever named
    /// the Note rather than by reading every Routine.
    fn axt_routines_of(&self, note_id: &str) -> Result<Vec<Routine>> {
        let routines = Routines::new(self);
        let mut ids: Vec<String> = self
            .ever_with(routine_keys::NOTE, note_id)?
            .into_iter()
            .collect();
        ids.sort();
        let mut live = Vec::new();
        for id in ids {
            if let Some(r) = routines.by_id(&id)?
                && r.note_id == note_id
                && !r.is_trashed()
            {
                live.push(r);
            }
        }
        Ok(live)
    }

    /// Rewrites the Note `note_id` to `draft`, bringing it back from the
    /// trash, as the Dart core's `_update`: its text when it differs; of a
    /// `Note`, `Task` or `Appointment` its first Reminder or Routine to
    /// the record's schedule, Heads-ups and first Occurrence Done or not,
    /// one written where it had none, every other one in the trash; of a
    /// `Person` its fields. Where it came from; `None`, and nothing
    /// written, for a Note that is none or came from no file.
    fn axt_update(&self, note_id: &str, draft: &AxtNoteDraft) -> Result<Option<AxtFrom>> {
        let notes = Notes::new(self);
        let routines = Routines::new(self);
        let (Some(note), Some(from)) = (notes.by_id(note_id)?, self.axt_from(note_id)?) else {
            return Ok(None);
        };
        if note.is_trashed() {
            routines.restore_note(note_id)?;
        }
        let text = draft.text.trim();
        let format = match note.text_format.as_str() {
            text_format::MARKDOWN | text_format::CODE => note.text_format.as_str(),
            _ => draft.format.as_str(),
        };
        if !text.is_empty() && (note.shown_text().trim() != text || note.text_format != format) {
            notes.edit_as(note_id, text, &draft.format)?;
        }
        if let Some(person) = &draft.person {
            if PersonNotes::new(self).may_change(note_id)? {
                self.axt_set_person(note_id, person)?;
            }
            return Ok(Some(from));
        }
        if !types::SCHEDULED.contains(&from.type_name.as_str()) {
            return Ok(Some(from));
        }
        let live = self.axt_routines_of(note_id)?;
        match (&draft.schedule, live.split_first()) {
            (None, _) => {
                for r in &live {
                    routines.trash(&r.id)?;
                }
            }
            (Some(schedule), None) => self.axt_write_routine(note_id, schedule, draft)?,
            (Some(schedule), Some((routine, others))) => {
                routines.reschedule(&routine.id, schedule)?;
                routines.set_heads_ups(&routine.id, &draft.heads_ups)?;
                if let Some(first) = schedule.next(schedule.start, 1).first() {
                    let done_at = routine.done_at(first);
                    if draft.done && done_at.is_none() {
                        let at = draft.done_at.unwrap_or_else(|| self.now());
                        self.append(
                            &routine.id,
                            &routine_keys::done(first),
                            Some(&dart_iso(at)),
                            None,
                        )?;
                    } else if !draft.done && done_at.is_some() {
                        self.append(&routine.id, &routine_keys::done(first), None, None)?;
                    }
                }
                for other in others {
                    routines.trash(&other.id)?;
                }
            }
        }
        Ok(Some(from))
    }

    /// Moves the Note `note_id` to the trash with its Reminders and
    /// Routines, as [`Routines::trash_note`] does, for the record's
    /// deletion, as the Dart core's `_delete`; one in the trash already
    /// stays there. Where it came from; `None`, and nothing written, for
    /// a Note that is none or came from no file.
    fn axt_delete(&self, note_id: &str) -> Result<Option<AxtFrom>> {
        let notes = Notes::new(self);
        let (Some(note), Some(from)) = (notes.by_id(note_id)?, self.axt_from(note_id)?) else {
            return Ok(None);
        };
        if !note.is_trashed() {
            let live = self.axt_routines_of(note_id)?;
            notes.trash(note_id)?;
            // The same moment as the Note's, so both are purged together.
            let at = match self.current(note_id, note_keys::TRASHED)? {
                Some(at) => at,
                None => dart_iso(self.now()),
            };
            for r in &live {
                self.append(&r.id, routine_keys::TRASHED, Some(&at), None)?;
                self.append(&r.id, routine_keys::TRASHED_WITH, Some(note_id), None)?;
            }
        }
        Ok(Some(from))
    }

    /// A Reminder or Routine of the Note `note_id` on `schedule`, written,
    /// not spawned, as a Sent Item's is.
    fn axt_write_routine(
        &self,
        note_id: &str,
        schedule: &Schedule,
        draft: &AxtNoteDraft,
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
        self.append(
            &id,
            routine_keys::TIMES,
            Some(&crate::sent::times(schedule)),
            None,
        )?;
        if let Some(rule) = &schedule.rule {
            self.append(&id, routine_keys::RULE, Some(&rule.format()), None)?;
        }
        if let Some(heads_ups) = heads_up_keys::write(&draft.heads_ups) {
            self.append(
                &heads_up_keys::of(&id),
                heads_up_keys::HEADS_UPS,
                Some(&heads_ups),
                None,
            )?;
        }
        let first = schedule.next(schedule.start, 1).first().copied();
        if let (true, Some(first)) = (draft.done, first) {
            let at = draft.done_at.unwrap_or_else(|| self.now());
            self.append(&id, &routine_keys::done(&first), Some(&dart_iso(at)), None)?;
        }
        Ok(())
    }

    /// Where the Note `note_id` came from over AXT, as the user's own
    /// Devices last wrote it (`own_current`): another person's Device in a
    /// Shared Area can neither set nor change it. `None` when it came from
    /// no AXT file.
    pub fn axt_from(&self, note_id: &str) -> Result<Option<AxtFrom>> {
        let raw = self.own_current(note_id, keys::FROM, &mut HashMap::new())?;
        Ok(AxtFrom::parse(raw.as_deref()))
    }
}

/// The record `note` with its `routines`, changed last at `changed`, goes
/// as; a Login with `login`, its export text (obf-1200), as its text, its
/// title and Tags still those of its own text.
fn record_of(
    note: &Note,
    routines: &[Routine],
    changed: DateTime<Utc>,
    login: Option<&str>,
) -> (&'static str, Value) {
    let own = note.shown_text();
    let shown = login.map_or_else(|| own.clone(), str::to_string);
    let visible = text_format::visible(&note.text_format, &shown);
    let title = first_line(&note.visible_text());
    let Some(routine) = chosen(routines) else {
        let value = ax::Note {
            title,
            text: shown.clone(),
            format: if note.text_format == text_format::MARKDOWN {
                ax::NoteFormat::Markdown
            } else {
                ax::NoteFormat::Plain
            },
            created: Some(instant(note.captured)),
            updated: Some(instant(changed)),
            tags: tags_of(&own),
            relations: Vec::new(),
            extensions: Vec::new(),
        };
        return (types::NOTE, value.into());
    };
    let schedule = &routine.schedule;
    let first = schedule.next(schedule.start, 1).first().copied();
    let done_at = first.and_then(|f| routine.done_at(&f));
    let value = ax::Task {
        // A Login without a name keeps its first line.
        notes: if first_line(&visible) == title {
            rest(&visible)
        } else {
            visible.trim().to_string()
        },
        title,
        due: first.map(floating),
        due_all_day: first.is_some_and(|f| f.time.is_none()),
        repeat: first.and_then(|f| repeat(schedule, f)),
        done: done_at.is_some(),
        done_at: done_at.map(instant),
        priority: ax::TaskPriority::None,
        relations: Vec::new(),
        extensions: Vec::new(),
    };
    (types::TASK, value.into())
}

/// The Routine or Reminder of a Note that goes as its `Task`: the one
/// whose first Occurrence comes first, by id when two start alike; one
/// without any Occurrence last.
fn chosen(routines: &[Routine]) -> Option<&Routine> {
    let first = |r: &Routine| r.schedule.next(r.schedule.start, 1).first().copied();
    routines.iter().min_by(|a, b| {
        let (fa, fb) = (first(a), first(b));
        let by_first = match (fa, fb) {
            (None, None) => std::cmp::Ordering::Equal,
            (None, Some(_)) => std::cmp::Ordering::Greater,
            (Some(_), None) => std::cmp::Ordering::Less,
            (Some(x), Some(y)) => x.cmp(&y),
        };
        by_first.then_with(|| a.id.cmp(&b.id))
    })
}

/// The RRULE of a `Task` due at `first` on `schedule`, as the Dart
/// core's `_repeat`.
fn repeat(schedule: &Schedule, first: Occurrence) -> Option<String> {
    let rule = schedule.rule.as_ref()?;
    let mut count = rule.count;
    let mut until = rule.until;
    let mut by_hour = rule.by_hour.clone();
    let mut by_minute = rule.by_minute.clone();
    let times = schedule.day_times();
    if rule.times().is_none() && times.len() > 1 {
        let mut hours: Vec<i64> = times.iter().map(|t| i64::from(t.hour)).collect();
        hours.sort_unstable();
        hours.dedup();
        let mut minutes: Vec<i64> = times.iter().map(|t| i64::from(t.minute)).collect();
        minutes.sort_unstable();
        minutes.dedup();
        if hours.len().saturating_mul(minutes.len()) == times.len() {
            by_hour = hours;
            by_minute = minutes;
        } else if let Some(n) = count {
            let n = usize::try_from(n).unwrap_or(0);
            if let Some(last) = schedule.next(first.day, n).last() {
                count = None;
                until = Some(Until {
                    day: last.day,
                    time: last.time,
                });
            }
        }
    }
    let until = until.map(|u| Until {
        day: u.day,
        time: first.time.map(|_| {
            u.time.unwrap_or(ClockTime {
                hour: 23,
                minute: 59,
            })
        }),
    });
    Some(
        Recurrence {
            frequency: rule.frequency,
            interval: rule.interval,
            by_day: rule.by_day.clone(),
            by_month_day: rule.by_month_day.clone(),
            by_month: rule.by_month.clone(),
            by_hour,
            by_minute,
            count,
            until,
            week_start: rule.week_start,
        }
        .format(),
    )
}

/// The first line of `text`, trimmed: a record's title.
fn first_line(text: &str) -> String {
    text.trim()
        .split('\n')
        .next()
        .unwrap_or("")
        .trim()
        .to_string()
}

/// The lines of `text` after its first, trimmed: a `Task`'s notes.
fn rest(text: &str) -> String {
    text.trim()
        .split('\n')
        .skip(1)
        .collect::<Vec<_>>()
        .join("\n")
        .trim()
        .to_string()
}

/// The Tags of `text` without their `#`, each once whatever its case, in
/// their order, as written.
fn tags_of(text: &str) -> Vec<String> {
    let mut seen = std::collections::HashSet::new();
    let mut tags = Vec::new();
    for t in text_tags::find(text) {
        if seen.insert(t.tag.clone())
            && let Some(name) = text.get(t.start.saturating_add(1)..t.end)
        {
            tags.push(name.to_string());
        }
    }
    tags
}

fn instant(at: DateTime<Utc>) -> ax::AxtDateTime {
    let int = |n: u32| i32::try_from(n).unwrap_or(0);
    ax::AxtDateTime {
        year: at.year(),
        month: int(at.month()),
        day: int(at.day()),
        hour: int(at.hour()),
        minute: int(at.minute()),
        second: int(at.second()),
        millisecond: int(at.timestamp_subsec_millis()),
        zone: Some("Etc/UTC".to_string()),
        offset_seconds: Some(0),
        instant_ms: Some(at.timestamp_millis()),
    }
}

fn floating(o: Occurrence) -> ax::AxtDateTime {
    let int = |n: u32| i32::try_from(n).unwrap_or(0);
    ax::AxtDateTime {
        year: i32::try_from(o.day.year).unwrap_or(0),
        month: int(o.day.month),
        day: int(o.day.day),
        hour: int(o.time.map_or(0, |t| t.hour)),
        minute: int(o.time.map_or(0, |t| t.minute)),
        second: 0,
        millisecond: 0,
        zone: None,
        offset_seconds: None,
        instant_ms: None,
    }
}

/// The text of the field `name` of `value`, its line breaks as `\n`;
/// empty when it is none.
fn text_of(value: &Value, name: &str) -> String {
    match value.field(name) {
        Some(Value::String(s)) => s.replace("\r\n", "\n").replace('\r', "\n"),
        _ => String::new(),
    }
}

fn joined(parts: &[String]) -> String {
    parts
        .iter()
        .map(|p| p.trim())
        .filter(|p| !p.is_empty())
        .collect::<Vec<_>>()
        .join("\n")
}

/// The Note a record of `type_name` with `value` makes, as the Dart
/// core's `_draft`; one of a type none of [`types::TAKEN`] by its
/// `description`, the JSON form its sender wrote into the file, `None`
/// when none came with it (ADR 0085).
fn draft_of(
    type_name: &str,
    value: &Value,
    wall_clock: &WallClock,
    description: Option<&Json>,
) -> Option<AxtNoteDraft> {
    // A Profile card is never a Note (obf-1332).
    if type_name == types::PROFILE_CARD {
        return None;
    }
    let relations = relations_of(value.field("relations"));
    let plain = |text: String| AxtNoteDraft {
        text,
        format: text_format::PLAIN.to_string(),
        schedule: None,
        done: false,
        done_at: None,
        heads_ups: Vec::new(),
        person: None,
        relations: relations.clone(),
        measure: None,
    };
    match type_name {
        types::NOTE => {
            let markdown = matches!(value.field("format"), Some(Value::Enum { symbol, .. }) if symbol == "MARKDOWN");
            let format = if markdown {
                text_format::MARKDOWN
            } else {
                text_format::PLAIN
            };
            let title = text_of(value, "title").trim().to_string();
            let mut body = text_of(value, "text");
            if !title.is_empty() && first_line(&text_format::visible(format, &body)) != title {
                body = if body.trim().is_empty() {
                    title
                } else {
                    format!("{title}\n{body}")
                };
            }
            let tags = missing_tags(value.field("tags"), &body);
            if !tags.is_empty() {
                body = if body.is_empty() {
                    tags
                } else {
                    format!("{body}\n{tags}")
                };
            }
            Some(AxtNoteDraft {
                format: format.to_string(),
                ..plain(body)
            })
        }
        types::TASK => {
            let body = joined(&[text_of(value, "title"), text_of(value, "notes")]);
            let Some(due @ Value::Record(_)) = value.field("due") else {
                return Some(plain(body));
            };
            let all_day = matches!(value.field("due_all_day"), Some(Value::Boolean(true)));
            let start = wall(due, wall_clock, all_day);
            let rule = match value.field("repeat") {
                Some(Value::String(r)) => Recurrence::parse(r).ok(),
                _ => None,
            };
            let times: Vec<ClockTime> = start.time.into_iter().collect();
            let schedule = Schedule::new(start.day, &times, rule)?;
            let done = matches!(value.field("done"), Some(Value::Boolean(true)));
            Some(AxtNoteDraft {
                schedule: Some(schedule),
                done,
                done_at: if done {
                    value.field("done_at").and_then(instant_of)
                } else {
                    None
                },
                ..plain(body)
            })
        }
        types::APPOINTMENT => {
            let body = joined(&[
                text_of(value, "title"),
                text_of(value, "location"),
                text_of(value, "notes"),
            ]);
            let Some(start @ Value::Record(_)) = value.field("start") else {
                return Some(plain(body));
            };
            let all_day = matches!(value.field("all_day"), Some(Value::Boolean(true)));
            let at = wall(start, wall_clock, all_day);
            let times: Vec<ClockTime> = at.time.into_iter().collect();
            Some(AxtNoteDraft {
                schedule: Schedule::new(at.day, &times, None),
                heads_ups: heads_ups(value.field("reminders"), all_day),
                ..plain(body)
            })
        }
        types::PERSON => {
            let person = person_of(value);
            let parts: Vec<&str> = [
                &person.prefix,
                &person.given_name,
                &person.middle_name,
                &person.family_name,
                &person.suffix,
            ]
            .into_iter()
            .filter_map(|p| p.as_deref())
            .collect();
            let name = match line(&text_of(value, "display_name")) {
                Some(shown) => shown,
                None if !parts.is_empty() => parts.join(" "),
                None => "Person".to_string(),
            };
            let text = note_kinds::join(&name, text_of(value, "notes").trim());
            Some(AxtNoteDraft {
                person: Some(person),
                ..plain(text)
            })
        }
        _ => {
            let object = description.and_then(|d| members(d.get("kind"), "axt.ObjectField"));
            let fields = fields_of(object);
            let relations = fields
                .iter()
                .filter(|f| brick_of(f) == Some("axt.RelationField"))
                .filter_map(|f| f.get("name").and_then(Json::as_str))
                .flat_map(|name| relations_of(value.field(name)))
                .collect();
            let measure = (type_name == types::MEASUREMENT)
                .then(|| measure_of(value, wall_clock, label_of(description)))
                .flatten();
            Some(AxtNoteDraft {
                relations,
                measure,
                ..plain(any_text(type_name, description, object, &fields, value))
            })
        }
    }
}

/// The entry a `Measurement` `value` makes (obf-1290), as the Dart
/// core's `_measureOf`: its `quantity` on one line, else `label`, the
/// type's, else "Measurement"; its `unit` as a Tally field's
/// ([`tally_unit`]); its `value` in that unit's base unit; its
/// `measured_at`, a zoned one at its instant, a floating one at that time
/// on this Device's wall clock ([`from_wall`]); and its `notes` on one
/// line. `None` where its value is no number a field holds, or it names
/// no time of a day there is.
fn measure_of(value: &Value, wall_clock: &WallClock, label: &str) -> Option<AxtMeasureDraft> {
    let Some(Value::Double(amount)) = value.field("value").map(bare) else {
        return None;
    };
    let measured = value.field("measured_at").map(bare)?;
    if !matches!(measured, Value::Record(_)) {
        return None;
    }
    let unit = tally_unit(&line(raw_text(value, "unit")).unwrap_or_default());
    let base = tally_units::to_base(*amount, &unit, UnitSystem::Metric);
    let encoded = tally_units::encode_number(base)?;
    let at = match measured.field("instant_ms").map(bare) {
        Some(Value::Long(ms)) => DateTime::from_timestamp_millis(*ms)?,
        Some(Value::Int(ms)) => DateTime::from_timestamp_millis(i64::from(*ms))?,
        _ => from_wall(wall_time(measured)?, wall_clock),
    };
    // Beyond the year 9999 is no time, as the Dart core's.
    if !(1..=9999).contains(&at.year()) {
        return None;
    }
    let quantity = line(raw_text(value, "quantity"))
        .or_else(|| line(label))
        .unwrap_or_else(|| "Measurement".to_string());
    Some(AxtMeasureDraft {
        quantity,
        unit,
        value: encoded,
        at,
        line: line(raw_text(value, "notes")).unwrap_or_default(),
    })
}

/// A Tally field's unit for the UCUM code `ucum` (obf-1290), as the
/// Dart core's `_tallyUnit`: `°C` for `Cel`, `°` for `deg`, none for a
/// count (`1` or none), else the code as it is.
fn tally_unit(ucum: &str) -> String {
    match ucum {
        "" | "1" => String::new(),
        "Cel" => "°C".to_string(),
        "deg" => "°".to_string(),
        other => other.to_string(),
    }
}

/// The time a floating AXT date and time `value` reads, as the Dart
/// core's `_wallTime`; `None` where it names no time of a day from the
/// year 1 to 9999 there is.
fn wall_time(value: &Value) -> Option<chrono::NaiveDateTime> {
    let part = |name: &str| match value.field(name).map(bare) {
        Some(Value::Int(n)) => Some(i64::from(*n)),
        Some(Value::Long(n)) => Some(*n),
        _ => None,
    };
    let (y, mo, d) = (part("year")?, part("month")?, part("day")?);
    let [h, mi, s, ms] = ["hour", "minute", "second", "millisecond"].map(|n| part(n).unwrap_or(0));
    if !(1..=9999).contains(&y) || h > 23 || mi > 59 || s > 59 || ms > 999 {
        return None;
    }
    let small = |n: i64| u32::try_from(n).ok();
    chrono::NaiveDate::from_ymd_opt(i32::try_from(y).ok()?, small(mo)?, small(d)?)?
        .and_hms_milli_opt(small(h)?, small(mi)?, small(s)?, small(ms)?)
}

/// The instant whose time on `wall_clock` is `wall`, as the Dart core's
/// `_fromWall`: `wall` less the wall clock's offset there, taken twice
/// so a change of the offset in between counts.
fn from_wall(wall: chrono::NaiveDateTime, wall_clock: &WallClock) -> DateTime<Utc> {
    let mut at = wall.and_utc();
    for _ in 0..2 {
        let shown = wall_clock(at);
        let offset = shown.signed_duration_since(at.naive_utc());
        // Within the years 1 to 9999 and any offset a clock has, it
        // stays in range.
        at = wall.and_utc().checked_sub_signed(offset).unwrap_or(at);
    }
    at
}

/// `text` on one line, its line breaks as spaces, trimmed; `None` when
/// nothing is left, as the Dart core's `_line`.
fn line(text: &str) -> Option<String> {
    let flat = text.replace("\r\n", " ").replace(['\r', '\n'], " ");
    let kept = flat.trim();
    (!kept.is_empty()).then(|| kept.to_string())
}

/// `value` without the union around it, as the Dart library hands it.
fn bare(value: &Value) -> &Value {
    match value {
        Value::Union { value, .. } => bare(value),
        other => other,
    }
}

/// The text of the field `name` of the record `value`, as it is; empty
/// when it is none.
fn raw_text<'a>(value: &'a Value, name: &str) -> &'a str {
    match value.field(name).map(bare) {
        Some(Value::String(s)) => s,
        _ => "",
    }
}

/// The fields of a `Person` `value` (ADR 0075, 0085), as the Dart core's
/// `_personOf`.
fn person_of(value: &Value) -> AxtPersonDraft {
    let items = |field: &str| -> Vec<&Value> {
        match value.field(field).map(bare) {
            Some(Value::Array(items)) => items.iter().map(bare).collect(),
            _ => Vec::new(),
        }
    };
    let part = |v: &Value, name: &str| line(raw_text(v, name)).unwrap_or_default();
    AxtPersonDraft {
        prefix: line(raw_text(value, "prefix")),
        given_name: line(raw_text(value, "given_name")),
        middle_name: line(raw_text(value, "middle_name")),
        family_name: line(raw_text(value, "family_name")),
        suffix: line(raw_text(value, "suffix")),
        birthday: value.field("birthday").map(bare).and_then(birthday_of),
        phones: items("phones")
            .into_iter()
            .filter_map(|p| {
                line(raw_text(p, "number")).map(|number| PersonPhone {
                    label: part(p, "label"),
                    number,
                })
            })
            .collect(),
        emails: items("emails")
            .into_iter()
            .filter_map(|e| {
                line(raw_text(e, "address")).map(|address| PersonEmail {
                    label: part(e, "label"),
                    address,
                })
            })
            .collect(),
        addresses: items("addresses")
            .into_iter()
            .map(|a| PersonAddress {
                label: part(a, "label"),
                street: street_of(&lines(raw_text(a, "street"))),
                postal_code: part(a, "postal_code"),
                locality: part(a, "locality"),
                region: part(a, "region"),
                country: part(a, "country"),
            })
            .filter(|a| !a.is_empty())
            .collect(),
    }
}

/// The birthday an AXT `Date` `date` holds, as the Dart core's
/// `_birthdayOf`: a day there is, with or without its year; `None` for a
/// month or a year alone.
fn birthday_of(date: &Value) -> Option<Birthday> {
    let month = u32::try_from(int_of(date, "month")?).ok()?;
    let day = u32::try_from(int_of(date, "day")?).ok()?;
    let year = match int_of(date, "year") {
        Some(y) => Some(i32::try_from(y).ok()?),
        None => None,
    };
    let birthday = Birthday { year, month, day };
    birthday.is_valid().then_some(birthday)
}

/// The integer of the field `name` of `value`; `None` for none.
fn int_of(value: &Value, name: &str) -> Option<i64> {
    match value.field(name).map(bare) {
        Some(Value::Int(n)) => Some(i64::from(*n)),
        Some(Value::Long(n)) => Some(*n),
        _ => None,
    }
}

/// `text` with its line breaks as LF.
fn lines(text: &str) -> String {
    text.replace("\r\n", "\n").replace('\r', "\n")
}

/// The relations of a record `value` of a field of relations, as the
/// Dart core's `_relationsOf` (AXT `spec/fields.md`, section 11), in
/// their order; one to a thing outside AXT, one of an id that is no UUID,
/// of a kind that is no name and of a note longer than
/// [`relation_keys::MAX_NOTE_BYTES`] left out.
fn relations_of(value: Option<&Value>) -> Vec<AxtRelationDraft> {
    let Some(Value::Array(items)) = value.map(bare) else {
        return Vec::new();
    };
    let mut out = Vec::new();
    for item in items.iter().map(bare) {
        let (Some(Value::String(id)), Some(Value::String(kind)), Some(to)) = (
            item.field("id").map(bare),
            item.field("kind").map(bare),
            item.field("target").map(bare),
        ) else {
            continue;
        };
        let Some(Value::String(target)) = to.field("id").map(bare) else {
            continue;
        };
        if to.field("uri").is_some() {
            continue;
        }
        let note = raw_text(item, "note").to_string();
        let digits = id.replace('-', "").to_lowercase();
        let hex32 = digits.len() == 32
            && digits
                .bytes()
                .all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b));
        if !hex32 || !relation_kinds::is_name(kind) || note.len() > relation_keys::MAX_NOTE_BYTES {
            continue;
        }
        out.push(AxtRelationDraft {
            id: digits,
            kind: kind.clone(),
            target: target.clone(),
            sender: match to.field("sender").map(bare) {
                Some(Value::Fixed(key) | Value::Bytes(key)) => Some(hex::encode(key)),
                _ => None,
            },
            note,
        });
    }
    out
}

/// `records` of a file, as the Dart core's `_subjectsLinked`: each
/// `Measurement` whose `subject` (`subjects`, on one line by its record
/// id) is the name of exactly one `Pet` (`names`, its `name` on one line
/// by its record id) or the first line of the Note of exactly one
/// `Person` among them given a relation to that record after its own
/// (obf-1289):
/// `axt.related`, under the Measurement's own id, so it is one however
/// often it is taken, and one with the Measurement's own relation to
/// that record.
fn subjects_linked(
    mut records: Vec<AxtRecord>,
    subjects: &HashMap<String, String>,
    names: &HashMap<String, String>,
) -> Vec<AxtRecord> {
    if subjects.is_empty() {
        return records;
    }
    let mut named: HashMap<String, Vec<String>> = HashMap::new();
    for r in &records {
        let name = match (r.type_name.as_deref(), &r.draft) {
            (Some(types::PET), Some(_)) => names.get(&r.id).cloned(),
            (Some(types::PERSON), Some(draft)) => line(draft.text.split('\n').next().unwrap_or("")),
            _ => None,
        };
        if let Some(name) = name {
            named.entry(name).or_default().push(r.id.clone());
        }
    }
    for r in &mut records {
        let id = r.id.replace('-', "").to_lowercase();
        let hex32 = id.len() == 32
            && id
                .bytes()
                .all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b));
        if let (true, Some(subject), Some(draft)) = (hex32, subjects.get(&r.id), &mut r.draft)
            && let Some([target]) = named.get(subject).map(Vec::as_slice)
        {
            draft.relations.push(AxtRelationDraft {
                id,
                kind: relation_kinds::RELATED.to_string(),
                target: target.clone(),
                sender: None,
                note: String::new(),
            });
        }
    }
    records
}

/// The members of the brick `kind` holds when it is `brick`, as a
/// description's JSON form holds them: `{"axt.ObjectField": {…}}`.
fn members<'a>(kind: Option<&'a Json>, brick: &str) -> Option<&'a Json> {
    kind?.get(brick).filter(|m| m.is_object())
}

/// The full name of the brick of the description of a `field`.
fn brick_of(field: &Json) -> Option<&str> {
    let kind = field.get("kind")?.as_object()?;
    if kind.len() != 1 {
        return None;
    }
    kind.keys().next().map(String::as_str)
}

/// The fields of an `object`'s members, in their order.
fn fields_of(object: Option<&Json>) -> Vec<&Json> {
    object
        .and_then(|o| o.get("fields"))
        .and_then(Json::as_array)
        .map(|fields| fields.iter().filter(|f| f.is_object()).collect())
        .unwrap_or_default()
}

/// The label of the texts of `of`: a field, a symbol or a type; empty for
/// none.
fn label_of(of: Option<&Json>) -> &str {
    text_of_texts(of, "label")
}

/// The text `name` of the texts of `of`; empty for none.
fn text_of_texts<'a>(of: Option<&'a Json>, name: &str) -> &'a str {
    of.and_then(|o| o.get("texts"))
        .and_then(|t| t.get(name))
        .and_then(Json::as_str)
        .unwrap_or("")
}

/// The emoji of the texts of `of` on one line and a space after it;
/// empty for none (obf-1290), as the Dart core's `_emojiOf`.
fn emoji_of(of: Option<&Json>) -> String {
    line(text_of_texts(of, "emoji"))
        .map(|e| format!("{e} "))
        .unwrap_or_default()
}

/// The help text of the texts of `of` on one line; `None` for none
/// (obf-1290), as the Dart core's `_helpOf`.
fn help_of(of: Option<&Json>) -> Option<String> {
    line(text_of_texts(of, "help"))
}

/// The record id, in lower case, of the Note the `Measurement` `id` is
/// an entry for (obf-1290), as the Dart core's `_subjectOf`: the target
/// of its first relation to a record of `sender` among `notes`, the
/// records that are or become Notes, other than itself; `None` where it
/// links to none, or where its id makes no entry id, so that it becomes
/// a Note.
fn subject_of(
    id: &str,
    draft: &AxtNoteDraft,
    sender: &str,
    notes: &HashSet<String>,
) -> Option<String> {
    entry_of(id)?;
    let own = id.to_lowercase();
    draft
        .relations
        .iter()
        .filter(|r| r.sender.as_deref().is_none_or(|s| s == sender))
        .map(|r| r.target.to_lowercase())
        .find(|target| *target != own && notes.contains(target))
}

/// The id of the Tally entry the `Measurement` `record_id` becomes
/// (obf-1290), as the Dart core's `_entryOf`: its UUID as 32 lower-case
/// hexadecimal digits, so it is one however often it is taken; `None`
/// for an id that is none.
fn entry_of(record_id: &str) -> Option<String> {
    let hex = record_id.replace('-', "").to_lowercase();
    let hex32 = hex.len() == 32
        && hex
            .bytes()
            .all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b));
    hex32.then(|| format!("{}{hex}", tally_keys::ENTRY_PREFIX))
}

/// The text of a record `value` of `type_name` none of
/// [`types::TAKEN`], by its `description` (ADR 0085, obf-1290), as the
/// Dart core's `_anyText`: first the type's emoji and the shown value of
/// the field its object names as its title, the type's label or the last
/// part of its name; then the type's help text; then each other field
/// whose shown value is not empty, as `<emoji> <label>: <value>`, a line
/// each.
fn any_text(
    type_name: &str,
    description: Option<&Json>,
    object: Option<&Json>,
    fields: &[&Json],
    value: &Value,
) -> String {
    let title = object
        .and_then(|o| o.get("title"))
        .and_then(Json::as_str)
        .unwrap_or("");
    let mut head = String::new();
    let mut out = Vec::new();
    for field in fields {
        let name = field.get("name").and_then(Json::as_str).unwrap_or("");
        let shown = shown(field, value.field(name));
        if !title.is_empty() && name == title {
            head = shown;
        } else if !shown.is_empty() {
            let label = label_of(Some(field));
            out.push(format!(
                "{}{}: {shown}",
                emoji_of(Some(field)),
                if label.is_empty() { name } else { label }
            ));
        }
    }
    if head.is_empty() {
        head = label_of(description).to_string();
    }
    if head.is_empty() {
        head = type_name
            .rsplit('.')
            .next()
            .unwrap_or(type_name)
            .to_string();
    }
    std::iter::once(format!("{}{head}", emoji_of(description)))
        .chain(help_of(description))
        .chain(out)
        .collect::<Vec<_>>()
        .join("\n")
}

/// The shown value of `value` of the field `field` describes (ADR
/// 0085), as the Dart core's `_shown`; empty for none, for a value not of
/// its kind, and for a relation, an extension and bytes.
fn shown(field: &Json, value: Option<&Value>) -> String {
    let (Some(brick), Some(value)) = (brick_of(field), value.map(bare)) else {
        return String::new();
    };
    if matches!(value, Value::Null) {
        return String::new();
    }
    let members = members(field.get("kind"), brick);
    let member = |name: &str| members.and_then(|m| m.get(name));
    let joined = |parts: Vec<String>| {
        parts
            .into_iter()
            .filter(|p| !p.is_empty())
            .collect::<Vec<_>>()
            .join(", ")
    };
    match (brick, value) {
        ("axt.BooleanField", Value::Boolean(b)) => if *b { "yes" } else { "no" }.to_string(),
        ("axt.IntField" | "axt.LongField", Value::Int(n)) => n.to_string(),
        ("axt.IntField" | "axt.LongField", Value::Long(n)) => n.to_string(),
        ("axt.DoubleField", Value::Double(x)) => double_text(*x),
        ("axt.EnumField", Value::Enum { symbol, .. }) => {
            let found = member("symbols")
                .and_then(Json::as_array)
                .into_iter()
                .flatten()
                .find(|s| s.get("symbol").and_then(Json::as_str) == Some(symbol.as_str()));
            match found {
                Some(s) => {
                    let label = label_of(Some(s));
                    let shown = if label.is_empty() { symbol } else { label };
                    format!("{}{shown}", emoji_of(Some(s)))
                }
                None => symbol.clone(),
            }
        }
        ("axt.DateField", Value::Record(_)) => date_text(value),
        ("axt.DateTimeField", Value::Record(_)) => {
            let (day, time) = (date_text(value), time_text(value));
            if day.is_empty() || time.is_empty() {
                return String::new();
            }
            match value.field("zone").map(bare) {
                Some(Value::String(zone)) if !zone.is_empty() => format!("{day} {time} {zone}"),
                _ => format!("{day} {time}"),
            }
        }
        ("axt.TimeField", Value::Record(_)) => time_text(value),
        ("axt.DurationField", Value::Record(_)) => duration_text(value),
        ("axt.ListField", Value::Array(items)) => match member("items") {
            Some(item) => joined(items.iter().map(|v| shown(item, Some(v))).collect()),
            None => String::new(),
        },
        ("axt.MapField", Value::Map(entries)) => match member("values") {
            Some(item) => joined(
                entries
                    .iter()
                    .map(|(k, v)| match shown(item, Some(v)) {
                        s if s.is_empty() => s,
                        s => format!("{k}: {s}"),
                    })
                    .collect(),
            ),
            None => String::new(),
        },
        ("axt.ObjectField", Value::Record(_)) => joined(
            fields_of(members)
                .into_iter()
                .map(|f| {
                    let name = f.get("name").and_then(Json::as_str).unwrap_or("");
                    shown(f, value.field(name))
                })
                .collect(),
        ),
        ("axt.RelationField" | "axt.ExtensionField" | "axt.BytesField", _) => String::new(),
        (_, Value::String(s)) if !is_known_brick(brick) => lines(s).trim().to_string(),
        _ => String::new(),
    }
}

/// Whether `brick` is one [`shown`] reads by its own rule, not as text.
fn is_known_brick(brick: &str) -> bool {
    matches!(
        brick,
        "axt.BooleanField"
            | "axt.IntField"
            | "axt.LongField"
            | "axt.DoubleField"
            | "axt.EnumField"
            | "axt.DateField"
            | "axt.DateTimeField"
            | "axt.TimeField"
            | "axt.DurationField"
            | "axt.ListField"
            | "axt.MapField"
            | "axt.ObjectField"
    )
}

/// `n` with at least `width` digits.
fn digits(n: i64, width: usize) -> String {
    format!("{n:0width$}")
}

/// An AXT `Date` or the date of a `DateTime` `value`, as the Dart core's
/// `_date`: `YYYY-MM-DD`, `--MM-DD` without a year, `YYYY-MM` without a
/// day, `YYYY` alone, `--MM` for a month alone; empty for none.
fn date_text(value: &Value) -> String {
    let y = int_of(value, "year").map(|n| digits(n, 4));
    let m = int_of(value, "month").map(|n| digits(n, 2));
    let d = int_of(value, "day").map(|n| digits(n, 2));
    match (y, m, d) {
        (Some(y), Some(m), Some(d)) => format!("{y}-{m}-{d}"),
        (None, Some(m), Some(d)) => format!("--{m}-{d}"),
        (Some(y), Some(m), None) => format!("{y}-{m}"),
        (Some(y), None, _) => y,
        (None, Some(m), None) => format!("--{m}"),
        _ => String::new(),
    }
}

/// The time of day of an AXT `Time` or `DateTime` `value`, `HH:MM`, as
/// the Dart core's `_time`; empty for none.
fn time_text(value: &Value) -> String {
    match (int_of(value, "hour"), int_of(value, "minute")) {
        (Some(h), Some(m)) => format!("{}:{}", digits(h, 2), digits(m, 2)),
        _ => String::new(),
    }
}

/// An AXT `Duration` `value` as ISO 8601 writes it (AXT `spec/time.md`,
/// section 7), as the Dart core's `axtDuration`: its parts never carried
/// into each other, `P1M2DT3H`, `-PT15M` for one that reaches back,
/// `PT0S` for none, seconds with their milliseconds where there are some
/// (`PT1.5S`).
pub fn duration_text(value: &Value) -> String {
    let part = |name: &str| int_of(value, name).unwrap_or(0);
    let parts = [part("months"), part("days"), part("millis")];
    let back = parts.iter().any(|p| *p < 0);
    let [months, days, millis] = parts.map(i64::unsigned_abs);
    if months == 0 && days == 0 && millis == 0 {
        return "PT0S".to_string();
    }
    let mut out = String::from(if back { "-P" } else { "P" });
    if months > 0 {
        out.push_str(&format!("{months}M"));
    }
    if days > 0 {
        out.push_str(&format!("{days}D"));
    }
    if millis > 0 {
        out.push('T');
        let hours = millis / 3_600_000;
        let minutes = millis / 60_000 % 60;
        let seconds = millis / 1000 % 60;
        let ms = millis % 1000;
        if hours > 0 {
            out.push_str(&format!("{hours}H"));
        }
        if minutes > 0 {
            out.push_str(&format!("{minutes}M"));
        }
        if seconds > 0 || ms > 0 {
            let fraction = if ms == 0 {
                String::new()
            } else {
                format!(".{ms:03}").trim_end_matches('0').to_string()
            };
            out.push_str(&format!("{seconds}{fraction}S"));
        }
    }
    out
}

/// A double `x` as both cores show it (ADR 0085), as the Dart core's
/// `axtDouble`: its shortest digits that read back to it, in plain
/// decimal without an exponent, without a fraction where it has none;
/// `NaN`, `Infinity` and `-Infinity` as they are.
pub fn double_text(x: f64) -> String {
    if x.is_nan() {
        "NaN".to_string()
    } else if x.is_infinite() {
        if x > 0.0 { "Infinity" } else { "-Infinity" }.to_string()
    } else {
        format!("{x}")
    }
}

/// The tags of `tags` ([`tag_of`]) not in `body` yet, each once whatever
/// its case, in their order, apart by spaces.
fn missing_tags(tags: Option<&Value>, body: &str) -> String {
    let Some(Value::Array(tags)) = tags else {
        return String::new();
    };
    let mut seen: std::collections::HashSet<String> =
        text_tags::find(body).into_iter().map(|t| t.tag).collect();
    let mut out = Vec::new();
    for name in tags {
        if let Value::String(name) = name
            && let Some(tag) = tag_of(name)
            && seen.insert(tag.to_lowercase())
        {
            out.push(tag);
        }
    }
    out.join(" ")
}

/// The tag a record's tag `name` is in a text: each part between `/` as
/// [`text_tags::from_label`] makes it, nested again by `/`; `None` when
/// nothing is left.
fn tag_of(name: &str) -> Option<String> {
    let parts: Vec<String> = name
        .split('/')
        .filter_map(text_tags::from_label)
        .map(|t| t.trim_start_matches('#').to_string())
        .collect();
    if parts.is_empty() {
        None
    } else {
        Some(format!("#{}", parts.join("/")))
    }
}

fn int_field(value: &Value, name: &str) -> i64 {
    match value.field(name) {
        Some(Value::Int(n)) => i64::from(*n),
        Some(Value::Long(n)) => *n,
        _ => 0,
    }
}

/// The Occurrence an AXT date and time `value` is on this Device's wall
/// clock, as the Dart core's `_wall`.
fn wall(value: &Value, wall_clock: &WallClock, all_day: bool) -> Occurrence {
    let day = Day::new(
        int_field(value, "year"),
        int_field(value, "month"),
        int_field(value, "day"),
    );
    if all_day {
        return Occurrence::new(day, None);
    }
    if let (Some(Value::String(_)), Some(Value::Long(ms))) =
        (value.field("zone"), value.field("instant_ms"))
        && let Some(at) = DateTime::<Utc>::from_timestamp_millis(*ms)
    {
        let w = wall_clock(at);
        return Occurrence::new(
            Day::new(
                i64::from(w.year()),
                i64::from(w.month()),
                i64::from(w.day()),
            ),
            ClockTime::new(w.hour(), w.minute()),
        );
    }
    let clock = |n: i64| u32::try_from(n).unwrap_or(0);
    Occurrence::new(
        day,
        ClockTime::new(
            clock(int_field(value, "hour")),
            clock(int_field(value, "minute")),
        ),
    )
}

/// The instant of a zoned AXT date and time `value`; `None` for a
/// floating one, which names none.
fn instant_of(value: &Value) -> Option<DateTime<Utc>> {
    match (value.field("zone"), value.field("instant_ms")) {
        (Some(Value::String(_)), Some(Value::Long(ms))) => DateTime::from_timestamp_millis(*ms),
        _ => None,
    }
}

/// The Heads-ups of an `Appointment`'s `reminders`, as the Dart core's
/// `_headsUps`.
fn heads_ups(reminders: Option<&Value>, all_day: bool) -> Vec<i64> {
    let Some(Value::Array(reminders)) = reminders else {
        return Vec::new();
    };
    let mut minutes = Vec::new();
    for r in reminders {
        if int_field(r, "months") != 0 {
            continue;
        }
        let total = int_field(r, "days")
            .saturating_mul(86_400_000)
            .saturating_add(int_field(r, "millis"));
        if total >= 0 || total % 60_000 != 0 {
            continue;
        }
        let before = total.saturating_neg() / 60_000;
        if all_day && before % 1440 != 0 {
            continue;
        }
        minutes.push(before);
    }
    heads_up_keys::read(heads_up_keys::write(&minutes).as_deref())
}

#[cfg(test)]
mod tests;

#[cfg(test)]
mod update_tests;

#[cfg(test)]
mod key_tests;

#[cfg(test)]
mod types_tests;

#[cfg(test)]
mod senders_tests;

#[cfg(test)]
mod nearby_tests;

#[cfg(test)]
mod profile_tests;
