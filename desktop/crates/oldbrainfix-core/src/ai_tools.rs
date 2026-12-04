//! The tools the Ask panel's model calls (#267, ADR 0051, 0058): finding
//! Notes and what is new, reading one Note in full with its Sections,
//! Transcripts, Photo Texts, Attachment Texts, Capture Context, Boxes and
//! what kind it is with its parts, the Areas and Topics, the tags, and
//! the Routines and Reminders with their check-offs. Of a Login they read
//! its username and addresses, never its password, one-time code or
//! passkeys (ADR 0064). They only read: no tool writes anything, and
//! every one runs as the AI sees the store ([`Store::for_ai`]), so what
//! is Hidden from AI does not exist.

use std::collections::{BTreeMap, BTreeSet, HashSet};

use chrono::{DateTime, Utc};
use serde_json::{Value, json};

use crate::checklists::{Checklists, keys as checklist_keys, parse_list_kind};
use crate::entry::{dart_iso, parse_time};
use crate::frogs::Frogs;
use crate::imports::Imports;
use crate::logins::{Logins, keys as login_keys};
use crate::note_kinds;
use crate::notes::{Attachment, Note, Notes};
use crate::person_settings::PersonSettings;
use crate::places::Places;
use crate::routines::{Routine, Routines};
use crate::schedule::{Day, Occurrence, Recurrence, WallClock};
use crate::search::Search;
use crate::sessions::{SessionSetup, Sessions};
use crate::shopping_lists::{Reappear, ReappearUnit, ShoppingLists, keys as shopping_keys};
use crate::store::Store;
use crate::tag_tree::{TagNode, TagTree};
use crate::tallies::{Tallies, Tally};
use crate::tally_units::{self, UnitSystem};
use crate::text_boxes::ShownBox;
use crate::text_format;
use crate::{Error, Result};

/// The most characters of an Attachment Text `read_note` hands out;
/// `read_attachment_text` reads the rest (ADR 0047).
pub const ATTACHMENT_TEXT_CHARS: usize = 4000;

/// The characters `read_attachment_text` hands out unless asked for
/// fewer, and the most it hands out at once.
pub const ATTACHMENT_READ_CHARS: usize = 20_000;
pub const ATTACHMENT_READ_MAX: usize = 50_000;

/// The Capture Context fields of a Note, as the phone writes them.
const CONTEXT_FIELDS: [&str; 5] = [
    "location",
    "sourcePackage",
    "sourceLabel",
    "calendar",
    "bluetooth",
];

/// What a tool hands back: text.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ToolContent {
    Text(String),
}

/// The answer to one tool call; `is_error` when the tool did nothing, its
/// text saying why.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ToolOutput {
    pub content: Vec<ToolContent>,
    pub is_error: bool,
}

impl ToolOutput {
    /// `value` as JSON, the keys of every object in it sorted, no spaces:
    /// the same bytes whether or not `serde_json` keeps the order keys
    /// were inserted in, which another crate of the build may switch on,
    /// and the Dart core's `AskToolOutput.json` for the same value (ADR
    /// 0063).
    fn json(value: &Value) -> ToolOutput {
        let mut sorted = value.clone();
        sorted.sort_all_objects();
        ToolOutput {
            content: vec![ToolContent::Text(sorted.to_string())],
            is_error: false,
        }
    }

    fn failed(why: &str) -> ToolOutput {
        ToolOutput {
            content: vec![ToolContent::Text(why.to_string())],
            is_error: true,
        }
    }
}

/// A tool as the provider is told of it.
fn tool(name: &str, description: &str, properties: Value, required: &[&str]) -> Value {
    json!({
        "description": description,
        "inputSchema": {
            "properties": properties,
            "required": required,
            "type": "object",
        },
        "name": name,
    })
}

fn string(description: &str) -> Value {
    json!({"description": description, "type": "string"})
}

/// The day range of a tool that reads the user's own data.
fn range_properties(extra: Value) -> Value {
    let mut properties = json!({
        "from": string("Only from this day on, YYYY-MM-DD, on this computer's clock"),
        "until": string("Only up to this day, YYYY-MM-DD, that day included"),
    });
    if let (Some(all), Value::Object(more)) = (properties.as_object_mut(), extra) {
        all.extend(more);
    }
    properties
}

/// The tools the Ask panel offers its model (#267, ADR 0051, 0058):
/// finding and reading Notes, what is new, the Areas, Topics, tags and
/// Routines with their check-offs. Every one only reads. No tool hands
/// out every Note's text at once, nor a photo: only what the model finds
/// and reads is sent.
pub const ASK_TOOLS: [&str; 8] = [
    "read_note",
    "read_attachment_text",
    "list_places",
    "list_tags",
    "find_notes",
    "list_new",
    "list_routines",
    "read_check_offs",
];

/// The tools of [`ASK_TOOLS`], in that order, with their input schemas.
pub fn ask_tools() -> Vec<Value> {
    let id = |what: &str| string(&format!("The id of the {what}"));
    vec![
        tool(
            "read_note",
            "Reads one Note in full: its text and its format (textFormat: plain, markdown for formatted text, or code for a text shown as written in a fixed-width font) with a Code text's language (codeLanguage: the scope of the grammar it is coloured by, such as source.rust, or null), Sections, Transcripts of its recordings, Photo Texts, photos, attached files (attachments: each file's hash, name, media type, size, pages when counted, and its Attachment Text, the text read out of it, cut after 4000 characters with its whole length in textLength; textState says read, empty when none was found, waiting while it is still to be read, fromComputer while the user's computer is still to read it, removed when the user removed it, or none for a kind of file without text; fileRemoved marks a file the user removed while its text stays), Capture Context, Boxes, Routines and Reminders with each Session's pool, count and picking rule, and its kind with its parts: for every kind but a plain Note its name (the text's first line, shown as its title) and description (the rest of the text, shown small under the name), a Tally's fields, a Session's setup (its pool, count, weekday counts and picking rule) with the Routines that run it, the Lines of a Checklist or Shopping List (on a Shopping List also those checked Once today, marked gone, as they stay struck through on the Agenda for the day), how a Shopping List or a Checklist without a Routine shows on the user's own Agenda (agenda: off, count or lines), a Login's username and addresses (web addresses and domains, apps as androidapp:// and their package) with whether it holds a password, a one-time code and a passkey, which are never read here, and its Frogs. A Note copied from a Pack another person sent, kept with its \"From\" badge, names that person under from. A Note an Import made names under importedFrom the path of its file inside the folder or export imported (path) and the Area that Import made (importArea), where a second Import of the same source adds only what is missing; it cannot be changed here. A Note taken from an AXT file another app or one of the user's Devices wrote names under axtFrom the key of the app that signed it (sender, hexadecimal), the record's id, its type and the version taken; it cannot be changed here.",
            json!({"id": id("Note")}),
            &["id"],
        ),
        tool(
            "read_attachment_text",
            "Reads the Attachment Text of one file attached to a Note, the text read out of it, from a character on: for a text read_note cuts. The file's bytes are never handed out.",
            json!({
                "file": string("The file's hash, as read_note lists it"),
                "from": {"description": "The character to start at, counted from 0; 0 when left out", "type": "integer"},
                "note": id("Note"),
                "size": {"description": "How many characters, 20000 when left out, at most 50000", "type": "integer"},
            }),
            &["note", "file"],
        ),
        tool(
            "list_places",
            "Lists the Areas in the person's own order, a setting of the person kept on all of their own Devices that cannot be changed here (Areas missing from it, such as new ones, come last by name), with their Topics, and whether each Area is shared and what this Device may do there.",
            json!({}),
            &[],
        ),
        tool(
            "list_tags",
            "Lists the tags written in the Notes, words with # in front such as #garten, nested by a / as in #life/health/back, by their levels: each with its name and whole tag as written most often, how many Notes hold it or a tag under it, and the tags under it. Only Notes neither in the trash nor merged count, with their Sections; a tag in code, in a link's address or in a Code text is none. find_notes with a tag as a word finds the Notes holding it or a tag under it.",
            json!({}),
            &[],
        ),
        tool(
            "find_notes",
            "Finds Notes by words, for asking about them (#267): each word is searched in the text, Sections, Transcripts, Photo Texts, attached files' names and Attachment Texts, Tally entries' lines, list Lines and a Login's username and addresses, never its password, ignoring case, and the Notes holding most of the words come first, then the newest. Each Note found names its id, title (its first line), capture time, Area or Topic, the words it holds and a short excerpt of its text; read_note reads it in full. Search again with other words, synonyms and spellings when little is found. Neither the trash nor merged Notes count.",
            json!({
                "limit": {"description": "How many Notes at most, 20 when left out, at most 50", "type": "integer"},
                "place": string("Only the Notes in this Area or Topic (an Area's Topics included)"),
                "words": {
                    "description": "The words or phrases to look for; a phrase is found as written",
                    "items": {"type": "string"},
                    "type": "array",
                },
            }),
            &["words"],
        ),
        tool(
            "list_new",
            "Lists what is new since a time (#267): the Notes captured since then and those given an Amend or a merged Note since then, newest first, each with its id, title (its first line), capture time, when it was last amended, its Area or Topic or that it is Unsorted, and a short excerpt of its text; read_note reads it in full. Neither the trash nor merged Notes count.",
            json!({
                "limit": {"description": "How many Notes at most, 50 when left out, at most 200", "type": "integer"},
                "since": string("From when: a day, YYYY-MM-DD, on this computer's clock, or a time, ISO 8601 such as 2026-11-07T09:30:00Z"),
            }),
            &["since"],
        ),
        tool(
            "list_routines",
            "Lists the Routines and Reminders, of one Note or all, each Session with its pool, count and picking rule; those in the trash on request.",
            json!({
                "note": string("Only those spawned from this Note"),
                "trash": {"description": "Those in the trash instead", "type": "boolean"},
            }),
            &[],
        ),
        tool(
            "read_check_offs",
            "Reads the check-offs of Routines and Reminders, of one, of those of a Note, or all: each Occurrence checked off, with its day and when it was checked off. The range goes by the Occurrence's day.",
            range_properties(
                json!({"note": string("Only those spawned from this Note"), "routine": string("Only this Routine")}),
            ),
            &[],
        ),
    ]
}

fn text_arg<'a>(args: &'a Value, key: &str) -> Result<&'a str> {
    args.get(key)
        .and_then(Value::as_str)
        .ok_or_else(|| Error::Invalid(format!("{key} is missing")))
}

fn optional_text<'a>(args: &'a Value, key: &str) -> Option<&'a str> {
    args.get(key).and_then(Value::as_str)
}

/// The setup of a Session as a tool hands it out, with the Routines
/// that run it when `routines` holds them.
fn setup_json(setup: &SessionSetup, routines: Option<Vec<String>>) -> Value {
    let weekdays: BTreeMap<String, i64> = setup
        .counts
        .iter()
        .map(|(day, count)| (day.to_string(), *count))
        .collect();
    let mut out = json!({
        "count": setup.count,
        "picking": setup.rule.name(),
        "pool": setup.pool,
        "weekdayCounts": weekdays,
    });
    if let (Some(routines), Some(all)) = (routines, out.as_object_mut()) {
        all.insert("routines".into(), json!(routines));
    }
    out
}

fn note_summary(note: &Note, kind: &NoteKind) -> Value {
    json!({
        "captured": dart_iso(note.captured),
        "frog": kind.frog,
        "id": note.id,
        "importance": note.importance.name(),
        "kind": kind.kind,
        "mergedInto": note.merged_into,
        "place": note.place,
        "sessions": kind.sessions,
        "text": note.text,
        "textFormat": note.text_format,
        "codeLanguage": note.code_language,
        "trashed": note.is_trashed(),
        "unsorted": note.is_unsorted(),
    })
}

/// How many Notes `find_notes` and `list_new` give when not told, and at
/// most (#267).
const FIND_LIMIT: usize = 20;
const FIND_MAX: usize = 50;
const NEW_LIMIT: usize = 50;
const NEW_MAX: usize = 200;
/// The characters of a title and an excerpt the asking tools give.
const TITLE_CHARS: usize = 100;
const EXCERPT_CHARS: usize = 240;

/// The `limit` asked for, `default` when left out, from 1 to `most`.
fn limit_arg(args: &Value, default: usize, most: usize) -> usize {
    args.get("limit")
        .and_then(Value::as_u64)
        .map_or(default, |n| usize::try_from(n).unwrap_or(most))
        .clamp(1, most)
}

/// The text of `note` as it reads: a formatted text without its marks.
fn reads_as(note: &Note) -> String {
    if note.text_format == text_format::MARKDOWN {
        crate::markdown::plain(&note.text)
    } else {
        note.text.clone()
    }
}

/// The first `most` characters of `text`, "…" after them when cut.
fn cut_to(text: &str, most: usize) -> String {
    let mut out: String = text.chars().take(most).collect();
    if text.chars().nth(most).is_some() {
        out.push('…');
    }
    out
}

/// A Note as the asking tools list it (#267): its id, title, capture
/// time and where it is filed, without its text.
fn found_json(note: &Note) -> Value {
    let text = reads_as(note);
    let title = text.lines().map(str::trim).find(|l| !l.is_empty());
    json!({
        "captured": dart_iso(note.captured),
        "id": note.id,
        "place": note.place,
        "title": cut_to(title.unwrap_or_default(), TITLE_CHARS),
        "unsorted": note.is_unsorted(),
    })
}

/// A short part of the text of `note`: around the first place it holds
/// `word`, ignoring case, else its start; on one line.
fn excerpt(note: &Note, word: Option<&str>) -> String {
    let text: String = reads_as(note)
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ");
    let chars: Vec<char> = text.chars().collect();
    let lower: Vec<char> = chars
        .iter()
        .map(|c| c.to_lowercase().next().unwrap_or(*c))
        .collect();
    let at = word
        .map(|w| w.to_lowercase().chars().collect::<Vec<char>>())
        .filter(|w| !w.is_empty())
        .and_then(|w| lower.windows(w.len()).position(|part| part == w.as_slice()))
        .unwrap_or(0);
    let start = at.saturating_sub(EXCERPT_CHARS / 4);
    let part: String = chars.iter().skip(start).take(EXCERPT_CHARS).collect();
    let mut out = if start > 0 {
        format!("…{part}")
    } else {
        part
    };
    if start + EXCERPT_CHARS < chars.len() {
        out.push('…');
    }
    out
}

/// What a Note is besides its text: `plain`, `checklist`,
/// `shoppingList`, `tally`, `session` or `login` (a Note is one of
/// them), its open Frog, and the Routines that run its Session.
struct NoteKind {
    kind: &'static str,
    frog: Option<String>,
    sessions: Vec<String>,
}

/// The Tallies, open Frogs and Sessions, read once for many Notes.
struct Kinds {
    tallies: BTreeSet<String>,
    frogs: BTreeMap<String, String>,
    sessions: BTreeMap<String, Vec<String>>,
}

/// The list or the Login the Note `note` is by its kind: `checklist`,
/// `shoppingList`, `login`, or `None` for none.
fn list_of(store: &Store, note: &str) -> Result<Option<&'static str>> {
    let kind = store.current(note, checklist_keys::KIND)?;
    Ok(
        match parse_list_kind(kind.as_deref()).map(|(list, _)| list) {
            Some(checklist_keys::CHECKLIST) => Some(CHECKLIST),
            Some(shopping_keys::SHOPPING) => Some(SHOPPING_LIST),
            Some(login_keys::LOGIN) => Some(LOGIN),
            _ => None,
        },
    )
}

const CHECKLIST: &str = "checklist";
const SHOPPING_LIST: &str = "shoppingList";
const SESSION: &str = "session";
const LOGIN: &str = "login";

/// The days an answer is narrowed to, both included.
struct Range {
    from: Option<Day>,
    until: Option<Day>,
}

impl Range {
    fn of(args: &Value) -> Result<Range> {
        let day = |key: &str| -> Result<Option<Day>> {
            match optional_text(args, key) {
                None => Ok(None),
                Some(text) => Day::parse(text)
                    .map(Some)
                    .ok_or_else(|| Error::Invalid(format!("{key} is no day YYYY-MM-DD"))),
            }
        };
        Ok(Range {
            from: day("from")?,
            until: day("until")?,
        })
    }

    fn holds(&self, day: Day) -> bool {
        self.from.is_none_or(|from| day >= from) && self.until.is_none_or(|until| day <= until)
    }
}

/// The strings under `key`, which must be given.
fn strings_arg(args: &Value, key: &str) -> Result<Vec<String>> {
    args.get(key)
        .and_then(Value::as_array)
        .ok_or_else(|| Error::Invalid(format!("{key} is missing")))?
        .iter()
        .map(|v| {
            v.as_str()
                .map(str::to_string)
                .ok_or_else(|| Error::Invalid(format!("{key} holds no text: {v}")))
        })
        .collect()
}

/// The names of the units of a reappear time in the tools, in the order
/// of [`ReappearUnit::ALL`].
const REAPPEAR_UNITS: [&str; 4] = ["day", "week", "month", "year"];

fn unit_name(unit: ReappearUnit) -> &'static str {
    match unit {
        ReappearUnit::Day => REAPPEAR_UNITS[0],
        ReappearUnit::Week => REAPPEAR_UNITS[1],
        ReappearUnit::Month => REAPPEAR_UNITS[2],
        ReappearUnit::Year => REAPPEAR_UNITS[3],
    }
}

/// A reappear time as the tools read it (#195): its kind, `none`,
/// `once` or `after`, and for `after` its count and unit.
fn reappear_json(reappear: Reappear) -> Value {
    match reappear {
        Reappear::Unset => json!({"kind": "none"}),
        Reappear::Once => json!({"kind": "once"}),
        Reappear::After(count, unit) => {
            json!({"count": count, "kind": "after", "unit": unit_name(unit)})
        }
    }
}

/// A Tally's fields, each target in the field's unit.
fn tally_json(tally: &Tally) -> Value {
    let fields: Vec<Value> = tally
        .fields
        .iter()
        .map(|f| {
            json!({
                "check": f.check,
                "countsSets": f.multiplies.is_some(),
                "hasEntries": f.has_entries,
                "id": f.id,
                "name": f.name,
                "removed": f.hidden,
                "rule": f.rule.name(),
                "target": f.target.map(|t| tally_units::from_base(t, &f.unit, UnitSystem::Metric)),
                "unit": f.unit,
            })
        })
        .collect();
    json!({"bar": tally.bar.name(), "fields": fields, "sets": tally.sets})
}

/// The Boxes of a text, each with its state and its latest tick.
fn boxes_json(boxes: &[ShownBox]) -> Vec<Value> {
    boxes
        .iter()
        .map(|b| {
            json!({
                "id": b.id,
                "state": b.state.name(),
                "ticked": b.last.as_ref().map(|t| dart_iso(t.at)),
            })
        })
        .collect()
}

/// `found` newest first, as the values to hand out.
fn newest_first(mut found: Vec<(DateTime<Utc>, Value)>) -> Value {
    found.sort_by_key(|a| std::cmp::Reverse(a.0));
    Value::Array(found.into_iter().map(|(_, v)| v).collect())
}

/// The attached `files` and those `removed` while their texts stay, with
/// their Attachment Texts cut after [`ATTACHMENT_TEXT_CHARS`], as
/// `read_note` hands them out: never their bytes.
fn attachments_json(
    files: &[Attachment],
    removed: &[Attachment],
    texts: &BTreeMap<String, String>,
    removed_texts: &[String],
) -> Vec<Value> {
    files
        .iter()
        .map(|a| (a, false))
        .chain(removed.iter().map(|a| (a, true)))
        .map(|(a, gone)| {
            let text = texts.get(&a.hash);
            let state = match text {
                _ if removed_texts.contains(&a.hash) => "removed",
                Some(t) if t.is_empty() => "empty",
                Some(_) => "read",
                None if !a.kind().has_text() => "none",
                None if a.computer => "fromComputer",
                None => "waiting",
            };
            json!({
                "file": a.hash,
                "fileRemoved": gone,
                "name": a.name,
                "pages": a.pages,
                "size": a.size,
                "text": text.map(|t| t.chars().take(ATTACHMENT_TEXT_CHARS).collect::<String>()),
                "textLength": text.map(|t| t.chars().count()),
                "textState": state,
                "type": a.media_type,
            })
        })
        .collect()
}

fn texts_of(map: &BTreeMap<String, String>, key: &str) -> Vec<Value> {
    map.iter()
        .map(|(hash, text)| json!({key: hash, "text": text}))
        .collect()
}

fn routine_json(routine: &Routine) -> Value {
    let schedule = &routine.schedule;
    json!({
        "escalation": routine.escalation,
        "id": routine.id,
        "note": routine.note_id,
        "reminder": routine.is_reminder(),
        "renagMinutes": routine.renag.map(|r| r.num_minutes()),
        "rule": schedule.rule.as_ref().map(Recurrence::format),
        "start": schedule.start.to_string(),
        "times": schedule.times.iter().map(ToString::to_string).collect::<Vec<_>>(),
        "trashed": routine.is_trashed(),
    })
}

impl Store {
    /// Answers the call of the Ask panel's tool `name` ([`ASK_TOOLS`])
    /// with `args` (#267, ADR 0051, 0058), as the AI sees the store
    /// ([`Store::for_ai`]): what is Hidden from AI does not exist. `wall`
    /// is this computer's clock, for the days of what is new and of the
    /// check-offs, and for a Shopping List's struck Lines. A tool there is
    /// none of, or one that fails, says why in an output marked as an
    /// error.
    pub fn ask_tool(&self, name: &str, args: &Value, wall: &WallClock) -> ToolOutput {
        if !ASK_TOOLS.contains(&name) {
            return ToolOutput::failed(&format!("no tool {name}"));
        }
        // What is Hidden from AI does not exist for it (#267, ADR 0049).
        self.for_ai(|| self.ai_read(name, args, wall))
            .unwrap_or_else(|e| ToolOutput::failed(&e.to_string()))
    }

    /// The Tallies, open Frogs and Sessions, by their Notes.
    fn kinds(&self) -> Result<Kinds> {
        let tallies = Tallies::new(self)
            .all()?
            .into_iter()
            .map(|t| t.note_id)
            .collect();
        let frogs_of = Frogs::new(self);
        let mut frogs = BTreeMap::new();
        for frog in frogs_of.open()? {
            if let Some(note) = frogs_of.note(&frog)? {
                frogs.insert(note.id, frog.id);
            }
        }
        let mut sessions: BTreeMap<String, Vec<String>> = BTreeMap::new();
        for session in Sessions::new(self).all()? {
            sessions
                .entry(session.routine.note_id.clone())
                .or_default()
                .push(session.routine.id);
        }
        Ok(Kinds {
            tallies,
            frogs,
            sessions,
        })
    }

    /// What the Note `note` is, by `kinds`.
    fn kind_of(&self, kinds: &Kinds, note: &Note) -> Result<NoteKind> {
        let tally = kinds.tallies.contains(&note.id)
            || (note.is_trashed() && Tallies::new(self).is_tally(&note.id)?);
        let kind = if tally {
            "tally"
        } else if Sessions::new(self).is_session_note(&note.id)? {
            SESSION
        } else {
            list_of(self, &note.id)?.unwrap_or("plain")
        };
        Ok(NoteKind {
            kind,
            frog: kinds.frogs.get(&note.id).cloned(),
            sessions: kinds.sessions.get(&note.id).cloned().unwrap_or_default(),
        })
    }

    /// A Routine or Reminder as a tool hands it out, a Session with its
    /// pool, count and picking rule.
    fn routine_value(&self, routine: &Routine) -> Result<Value> {
        let mut out = routine_json(routine);
        // The user's own Heads-ups (obf-1046), as they ring here.
        let heads_ups = Routines::new(self).heads_ups(&routine.id)?;
        if let Some(all) = out.as_object_mut() {
            all.insert("headsUpMinutes".into(), json!(heads_ups));
        }
        if let (Some(session), Some(all)) =
            (Sessions::new(self).by_id(&routine.id)?, out.as_object_mut())
        {
            let setup = self.seen_setup(&session.setup)?;
            all.insert("session".into(), setup_json(&setup, None));
        }
        Ok(out)
    }

    /// `setup` as the AI sees it: its pool without the Tallies Hidden
    /// from AI (#267).
    fn seen_setup(&self, setup: &SessionSetup) -> Result<SessionSetup> {
        let mut seen = setup.clone();
        seen.pool.clear();
        for id in &setup.pool {
            if !self.ai_hides(id)? {
                seen.pool.push(id.clone());
            }
        }
        Ok(seen)
    }

    fn routines_value(&self, routines: &[Routine]) -> Result<Value> {
        Ok(Value::Array(
            routines
                .iter()
                .map(|r| self.routine_value(r))
                .collect::<Result<_>>()?,
        ))
    }

    /// The Lines of the Note `note`, when it is a Checklist or Shopping
    /// List.
    fn lines_value(&self, note: &str, wall: &WallClock) -> Result<Value> {
        Ok(match list_of(self, note)? {
            Some(CHECKLIST) => match Checklists::new(self).by_note(note)? {
                Some(list) => Value::Array(
                    list.lines
                        .iter()
                        .map(|l| {
                            json!({
                                "checked": l.checked,
                                "checkedAt": l.checked_at.map(dart_iso),
                                "group": l.parent,
                                "id": l.id,
                                "text": l.text,
                            })
                        })
                        .collect(),
                ),
                None => Value::Null,
            },
            Some(_) => match ShoppingLists::new(self).by_note(note, wall)? {
                Some(list) => {
                    // A Line checked Once today stays struck on the Agenda
                    // for the day (#276), so it shows here too.
                    let today = Day::today(self.now(), wall);
                    let gone = list.gone().iter().filter(|l| l.checked_on(today, wall));
                    let shown = list.lines.iter().map(|l| (l, false));
                    Value::Array(
                        shown
                            .chain(gone.map(|l| (l, true)))
                            .map(|(l, gone)| {
                                json!({
                                    "backOn": l.back_on.map(|d| d.to_string()),
                                    "checkedAt": l.checked_at.map(dart_iso),
                                    "gone": gone,
                                    "id": l.id,
                                    "reappear": reappear_json(l.reappear),
                                    "struck": l.struck || gone,
                                    "text": l.text,
                                })
                            })
                            .collect(),
                    )
                }
                None => Value::Null,
            },
            None => Value::Null,
        })
    }

    fn ai_read(&self, name: &str, args: &Value, wall: &WallClock) -> Result<ToolOutput> {
        let notes = Notes::new(self);
        Ok(match name {
            "read_note" => {
                let id = text_arg(args, "id")?;
                let note = notes
                    .by_id(id)?
                    .ok_or_else(|| Error::Invalid(format!("not a Note: {id}")))?;
                let fields = self.current_fields(id)?;
                let mut context = serde_json::Map::new();
                for key in CONTEXT_FIELDS {
                    if let Some(value) = fields.get(key) {
                        context.insert(key.to_string(), json!(value));
                    }
                }
                let sections: Vec<Value> = notes
                    .sections(id)?
                    .iter()
                    .map(|s| {
                        Ok(json!({
                            "captured": dart_iso(s.captured),
                            "editedBy": s.edited_by.as_ref().map(|p| p.name.clone()),
                            "id": s.id,
                            "boxes": boxes_json(&s.boxes),
                            "mayEdit": notes.may_edit_section(&s.id)?,
                            "modified": s.modified.map(dart_iso),
                            "attachments": attachments_json(
                                &s.attachments,
                                &s.removed_attachments,
                                &s.attachment_texts,
                                &s.removed_attachment_texts,
                            ),
                            "photoTexts": texts_of(&s.photo_texts, "photo"),
                            "photos": s.photos,
                            "text": s.text,
                            "transcripts": texts_of(&s.transcripts, "recording"),
                        }))
                    })
                    .collect::<Result<_>>()?;
                let routines = self.routines_value(&Routines::new(self).of_note(id)?)?;
                let frogs: Vec<Value> = Frogs::new(self)
                    .of_note(id)?
                    .iter()
                    .map(|f| {
                        json!({
                            "eaten": f.done.map(dart_iso),
                            "id": f.id,
                            "spawned": dart_iso(f.spawned),
                        })
                    })
                    .collect();
                let tally = Tallies::new(self).by_note(id)?.map(|t| tally_json(&t));
                let sessions = Sessions::new(self);
                let session = match sessions.setup_of(id)? {
                    Some(setup) => {
                        let runs = sessions.of_note(id)?;
                        let runs = runs.iter().map(|s| s.id().to_string()).collect();
                        setup_json(&self.seen_setup(&setup)?, Some(runs))
                    }
                    None => Value::Null,
                };
                let lines = self.lines_value(id, wall)?;
                let shopping = ShoppingLists::new(self);
                let checklists = Checklists::new(self);
                let agenda = if shopping.is_shopping_list(id)? {
                    Some(shopping.on_agenda(id)?.code())
                } else if checklists.may_show_on_agenda(id)? {
                    Some(checklists.on_agenda(id)?.code())
                } else {
                    None
                };
                let kind = self.kind_of(&self.kinds()?, &note)?;
                // The text of a Note of a kind is its name and its
                // description (#188); a plain Note's is its content.
                let (name, description) = match kind.kind {
                    "plain" => (None, None),
                    _ => (
                        Some(note_kinds::name(&note.text)),
                        Some(note_kinds::description(&note.text)),
                    ),
                };
                let mut out = note_summary(&note, &kind);
                if let Some(all) = out.as_object_mut() {
                    all.insert("agenda".into(), json!(agenda));
                    all.insert(
                        "attachments".into(),
                        json!(attachments_json(
                            &note.attachments,
                            &note.removed_attachments,
                            &note.attachment_texts,
                            &note.removed_attachment_texts,
                        )),
                    );
                    all.insert("name".into(), json!(name));
                    all.insert("description".into(), json!(description));
                    all.insert("boxes".into(), json!(boxes_json(&note.boxes)));
                    all.insert("captureContext".into(), Value::Object(context));
                    all.insert("frogs".into(), json!(frogs));
                    // The "From <name>" badge of a Note a Pack brought,
                    // only while it has one (#164).
                    if let Some(from) = self.pack_from(id)? {
                        all.insert("from".into(), json!(from.name));
                    }
                    // Where a Note an Import made came from (obf-1078);
                    // an Area hidden from the AI goes unnamed.
                    if let Some(from) = Imports::new(self).source_of(id)? {
                        let area = (!self.ai_hides(&from.area_id)?).then_some(from.area_id);
                        all.insert(
                            "importedFrom".into(),
                            json!({ "importArea": area, "path": from.path }),
                        );
                    }
                    // Where a Note an AXT file brought came from
                    // (obf-1144), as the user's own Devices wrote it; read
                    // only.
                    if let Some(from) = self.axt_from(id)? {
                        all.insert(
                            "axtFrom".into(),
                            json!({
                                "id": from.id,
                                "sender": from.sender,
                                "type": from.type_name,
                                "version": from.version,
                            }),
                        );
                    }
                    all.insert("lines".into(), lines);
                    // A Login's username and addresses, and only whether
                    // it holds its secrets: never the password, the
                    // one-time code or a passkey (obf-1195, ADR 0064).
                    let login = match kind.kind {
                        LOGIN => Logins::new(self).by_note(id)?,
                        _ => None,
                    };
                    all.insert(
                        "login".into(),
                        match login {
                            Some(login) => json!({
                                "addresses": login.addresses,
                                "hasOneTimeCode": login.one_time_code.is_some(),
                                "hasPasskey": !login.passkeys.is_empty(),
                                "hasPassword": login.password.is_some(),
                                "username": login.username,
                            }),
                            None => Value::Null,
                        },
                    );
                    all.insert("mayChange".into(), json!(self.may_change(id)?));
                    all.insert(
                        "photoTexts".into(),
                        json!(texts_of(&note.photo_texts, "photo")),
                    );
                    all.insert("photos".into(), json!(note.photos));
                    all.insert("routines".into(), json!(routines));
                    all.insert("sections".into(), json!(sections));
                    all.insert("tally".into(), json!(tally));
                    all.insert("session".into(), session);
                    all.insert(
                        "transcripts".into(),
                        json!(texts_of(&note.transcripts, "recording")),
                    );
                }
                ToolOutput::json(&out)
            }
            "read_attachment_text" => {
                let id = text_arg(args, "note")?;
                let hash = text_arg(args, "file")?;
                let mut text = notes
                    .by_id(id)?
                    .and_then(|n| n.attachment_texts.get(hash).cloned());
                if text.is_none() {
                    text = notes
                        .sections(id)?
                        .into_iter()
                        .find_map(|s| s.attachment_texts.get(hash).cloned());
                }
                let text = text
                    .ok_or_else(|| Error::Invalid(format!("no Attachment Text {hash} on {id}")))?;
                let count = |key: &str, default: usize, most: usize| {
                    args.get(key)
                        .and_then(Value::as_u64)
                        .map_or(default, |n| usize::try_from(n).unwrap_or(most))
                        .min(most)
                };
                let total = text.chars().count();
                let from = count("from", 0, total);
                let size = count("size", ATTACHMENT_READ_CHARS, ATTACHMENT_READ_MAX);
                let part: String = text.chars().skip(from).take(size).collect();
                ToolOutput::json(&json!({
                    "file": hash,
                    "from": from,
                    "text": part,
                    "total": total,
                }))
            }
            "list_places" => {
                let places = Places::new(self);
                let mut out = Vec::new();
                for area in PersonSettings::new(self).areas_in_order()? {
                    let topics: Vec<Value> = places
                        .topics(&area.id)?
                        .iter()
                        .map(|t| json!({"icon": t.icon, "id": t.id, "name": t.name}))
                        .collect();
                    out.push(json!({
                        "access": self.access_in(&area.id, None)?.name(),
                        "colour": area.colour,
                        "icon": area.icon,
                        "id": area.id,
                        "name": area.name,
                        "shared": self.is_shared(&area.id)?,
                        "topics": topics,
                    }));
                }
                ToolOutput::json(&Value::Array(out))
            }
            "list_tags" => {
                fn node(n: &TagNode) -> Value {
                    json!({
                        "children": n.children.iter().map(node).collect::<Vec<_>>(),
                        "name": n.name,
                        "notes": n.notes,
                        "tag": n.tag,
                    })
                }
                // Area Locks are the phone's: nothing is closed here.
                let tree = TagTree::new(self).tree(&HashSet::new())?;
                ToolOutput::json(&Value::Array(tree.iter().map(node).collect()))
            }
            "find_notes" => {
                let words: Vec<String> = strings_arg(args, "words")?
                    .into_iter()
                    .map(|w| w.trim().to_string())
                    .filter(|w| !w.is_empty())
                    .collect();
                if words.is_empty() {
                    return Err(Error::Invalid("words holds no word".into()));
                }
                let place = optional_text(args, "place");
                let limit = limit_arg(args, FIND_LIMIT, FIND_MAX);
                let search = Search::new(self);
                // By id: the Note and the words it holds, in the order
                // asked.
                let mut found: BTreeMap<String, (Note, Vec<&str>)> = BTreeMap::new();
                for word in &words {
                    for note in search.notes(word, place)? {
                        found
                            .entry(note.id.clone())
                            .or_insert_with(|| (note, Vec::new()))
                            .1
                            .push(word);
                    }
                }
                let total = found.len();
                let mut hits: Vec<(Note, Vec<&str>)> = found.into_values().collect();
                hits.sort_by(|(a, wa), (b, wb)| {
                    wb.len()
                        .cmp(&wa.len())
                        .then_with(|| b.captured.cmp(&a.captured))
                        .then_with(|| a.id.cmp(&b.id))
                });
                let notes: Vec<Value> = hits
                    .iter()
                    .take(limit)
                    .map(|(note, held)| {
                        let mut out = found_json(note);
                        if let Some(all) = out.as_object_mut() {
                            all.insert(
                                "excerpt".into(),
                                json!(excerpt(note, held.first().copied())),
                            );
                            all.insert("words".into(), json!(held));
                        }
                        out
                    })
                    .collect();
                ToolOutput::json(&json!({"found": total, "notes": notes}))
            }
            "list_new" => {
                let since = text_arg(args, "since")?;
                let limit = limit_arg(args, NEW_LIMIT, NEW_MAX);
                // A day counts on this computer's clock, from its start.
                let after = |at: DateTime<Utc>| -> Result<bool> {
                    match Day::parse(since) {
                        Some(day) => Ok(Day::of(wall(at)) >= day),
                        None => Ok(at
                            >= parse_time(since).map_err(|_| {
                                Error::Invalid(
                                    "since is no day YYYY-MM-DD nor ISO 8601 time".into(),
                                )
                            })?),
                    }
                };
                let all = notes.all()?;
                let ids: Vec<String> = all.iter().map(|n| n.id.clone()).collect();
                let sections = notes.sections_of(&ids)?;
                let mut hits = Vec::new();
                for note in all {
                    let amended = sections
                        .get(&note.id)
                        .into_iter()
                        .flatten()
                        .map(|s| s.captured)
                        .max();
                    let amended = match amended {
                        Some(at) if after(at)? => Some(at),
                        _ => None,
                    };
                    if after(note.captured)? || amended.is_some() {
                        let newest = amended.map_or(note.captured, |at| at.max(note.captured));
                        hits.push((newest, note, amended));
                    }
                }
                hits.sort_by(|(a, na, _), (b, nb, _)| b.cmp(a).then_with(|| na.id.cmp(&nb.id)));
                let total = hits.len();
                let notes: Vec<Value> = hits
                    .iter()
                    .take(limit)
                    .map(|(_, note, amended)| {
                        let mut out = found_json(note);
                        if let Some(all) = out.as_object_mut() {
                            all.insert("amended".into(), json!(amended.map(dart_iso)));
                            all.insert("excerpt".into(), json!(excerpt(note, None)));
                        }
                        out
                    })
                    .collect();
                ToolOutput::json(&json!({"found": total, "notes": notes}))
            }
            "list_routines" => {
                let routines = Routines::new(self);
                let trash = args.get("trash").and_then(Value::as_bool) == Some(true);
                let found = match (optional_text(args, "note"), trash) {
                    (_, true) => routines.trashed()?,
                    (Some(note), false) => routines.of_note(note)?,
                    (None, false) => routines.all()?,
                };
                ToolOutput::json(&self.routines_value(&found)?)
            }
            "read_check_offs" => ToolOutput::json(&self.check_offs(args)?),
            _ => return Err(Error::Invalid(format!("no tool {name}"))),
        })
    }

    /// The check-offs of the Routines and Reminders asked for, each with
    /// its date, narrowed to the days of `from` and `until`, newest first.
    fn check_offs(&self, args: &Value) -> Result<Value> {
        let range = Range::of(args)?;
        let mut found: Vec<(DateTime<Utc>, Value)> = Vec::new();
        let routines = Routines::new(self);
        let all = match (optional_text(args, "routine"), optional_text(args, "note")) {
            (Some(id), _) => routines.by_id(id)?.into_iter().collect(),
            (None, Some(note)) => routines.of_note(note)?,
            (None, None) => routines.all()?,
        };
        for routine in all {
            for (key, at) in &routine.done {
                let Some(occurrence) = Occurrence::parse(key) else {
                    continue;
                };
                if !range.holds(occurrence.day) {
                    continue;
                }
                let value = json!({
                    "at": dart_iso(*at),
                    "day": occurrence.day.to_string(),
                    "note": routine.note_id,
                    "occurrence": key,
                    "routine": routine.id,
                });
                found.push((*at, value));
            }
        }
        Ok(newest_first(found))
    }
}

#[cfg(test)]
mod tests;
