//! The thirteen tools that only read, as the phone's Ask offers them
//! (ADR 0063): the twin of `ask_tools.dart`, word for word and byte for
//! byte, which the cross-core fixtures check. The desktop's Ask panel
//! offers them in [`super::ASK_TOOLS`] with the AI port's drafting.

use std::collections::BTreeMap;

use chrono::{DateTime, Utc};
use serde_json::{Value, json};

use super::{ToolOutput, found_json, limit_arg, optional_text, range_properties, string};
use crate::entry::dart_iso;
use crate::notes::Notes;
use crate::places::Places;
use crate::schedule::WallClock;
use crate::store::Store;
use crate::{Error, Result};

/// The tools the phone's Ask offers its model (#267, ADR 0063):
/// finding and reading Notes, what is new, the Areas, Topics, tags and
/// Routines with their check-offs, the Notes by title (obf-1224), a
/// Tally's entries (obf-1225), an Account's Transactions (obf-1245), the
/// user guide (obf-1223) and its compendium (obf-1336). Every one
/// only reads. No tool hands out every Note's text at once, nor
/// a photo: only what the model finds and reads is sent. Its `list_notes`
/// is not the AI port's, which hands out the text: it gives titles,
/// kinds, places and times only. Its `read_tally_entries` is the AI
/// port's, the latest 200 entries at most with their count, and its
/// `read_transactions` the AI port's.
pub const READ_TOOLS: [&str; 13] = [
    "read_note",
    "read_attachment_text",
    "list_places",
    "list_tags",
    "find_notes",
    "list_new",
    "list_notes",
    "list_routines",
    "read_check_offs",
    "read_tally_entries",
    "read_transactions",
    "read_guide",
    "read_compendium",
];

/// The tools of [`READ_TOOLS`], in that order, with their input schemas.
pub fn read_tools() -> Vec<Value> {
    let id = |what: &str| string(&format!("The id of the {what}"));
    vec![
        read_def(
            "read_note",
            "Reads one Note in full: its text and its format (textFormat: plain, markdown for formatted text, or code for a text shown as written in a fixed-width font) with a Code text's language (codeLanguage: the scope of the grammar it is coloured by, such as source.rust, or null), Sections, Transcripts of its recordings, Photo Texts, photos, attached files (attachments: each file's hash, name, media type, size, pages when counted, and its Attachment Text, the text read out of it, cut after 4000 characters with its whole length in textLength; textState says read, empty when none was found, waiting while it is still to be read, fromComputer while the user's computer is still to read it, removed when the user removed it, or none for a kind of file without text; fileRemoved marks a file the user removed while its text stays), Capture Context, Boxes, Routines and Reminders with each Session's pool, count and picking rule, and its kind with its parts: for every kind but a plain Note its name (the text's first line, shown as its title) and description (the rest of the text, shown small under the name), a Tally's fields, a Session's setup (its pool, count, weekday counts and picking rule) with the Routines that run it, the Lines of a Checklist or Shopping List (on a Shopping List also those checked Once today, marked gone, as they stay struck through on the Agenda for the day), how a Shopping List or a Checklist without a Routine shows on the user's own Agenda (agenda: off, count or lines), a Login's username and addresses (web addresses and domains, apps as androidapp:// and their package) with whether it holds a password, a one-time code and a passkey, which are never read here, a Person's name parts (prefix, givenName, middleName, familyName, suffix; its display name is the name), birthday (YYYY-MM-DD, or --MM-DD without a year), phones, emails and postal addresses, each with its label, company, role, website and whether it has a picture (hasPhoto), an Account's currency, balance and how many transactions it holds (read_transactions reads them), its IBAN without spaces (iban; ibanValid false when its check fails, null without an IBAN), BIC, holder, and whether it is the user's own (mine: false for someone else's bank account, kept on their Person and left out of Finances), and its payment card (card, null without one: the last four digits of its number (last4) and whether the number passes its check (luhnValid), its expiry month (expiry, YYYY-MM) and whether it has passed (expired), the name on it (nameOnCard) and whether it holds a security code (hasCode); the whole number and the code are never read here), and its Frogs. Its Relations to other Notes (relations): each with its id, its kind (axt.related, oldbrainfix.part_of, oldbrainfix.about, oldbrainfix.met, oldbrainfix.follows, oldbrainfix.holds, or another app's kind, kept by its name), its note, the other Note's id (other) and title, and holds: true when this Note is the one holding the Relation, whatever its kind, so it reads from this Note to the other (this Note is part of, about, met or follows the other, or, for oldbrainfix.holds, is a Person holding the other, a bank account), false when the other Note holds it and it reads from the other to this one. Its parts (parts): the ids of the Notes that are part of it, each holding an oldbrainfix.part_of Relation to it, in the order it shows them below itself as one document. A Note copied from a Pack another person sent, kept with its \"From\" badge, names that person under from. A Note an Import made names under importedFrom the path of its file inside the folder or export imported (path) and the Area that Import made (importArea), where a second Import of the same source adds only what is missing; it cannot be changed here. A Note taken from an AXT file another app or one of the user's Devices wrote names under axtFrom the key of the app that signed it (sender, hexadecimal), the record's id, its type and the version taken; it cannot be changed here.",
            json!({"id": id("Note")}),
            &["id"],
        ),
        read_def(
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
        read_def(
            "list_places",
            "Lists the Areas in the person's own order, a setting of the person kept on all of their own Devices that cannot be changed here (Areas missing from it, such as new ones, come last by name), with their Topics, and whether each Area is shared and what this Device may do there.",
            json!({}),
            &[],
        ),
        read_def(
            "list_tags",
            "Lists the tags written in the Notes, words with # in front such as #garten, nested by a / as in #life/health/back, by their levels: each with its name and whole tag as written most often, how many Notes hold it or a tag under it, and the tags under it. Only Notes neither in the trash nor merged count, with their Sections; a tag in code, in a link's address or in a Code text is none. find_notes with a tag as a word finds the Notes holding it or a tag under it.",
            json!({}),
            &[],
        ),
        read_def(
            "find_notes",
            "Finds Notes by words, for asking about them (#267): each word is searched in the text, Sections, Transcripts, Photo Texts, attached files' names and Attachment Texts, Tally entries' lines, list Lines, a Login's username and addresses, never its password, and a Person's names, company, emails and phone numbers, and an Account's IBAN, with or without its spaces, and the last four digits of its card's number, never the whole number nor the card's code, and its transactions' payees and texts, ignoring case, and the Notes holding most of the words come first, then the newest. Each Note found names its id, title (its name as the app shows it), capture time, Area or Topic, the words it holds and a short excerpt of its text; read_note reads it in full. Search again with other words, synonyms and spellings when little is found. Neither the trash nor merged Notes count.",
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
        read_def(
            "list_new",
            "Lists what is new since a time (#267): the Notes captured since then and those given an Amend or a merged Note since then, newest first, each with its id, title (its name as the app shows it), capture time, when it was last amended, its Area or Topic or that it is Unsorted, and a short excerpt of its text; read_note reads it in full. Neither the trash nor merged Notes count.",
            json!({
                "limit": {"description": "How many Notes at most, 50 when left out, at most 200", "type": "integer"},
                "since": string("From when: a day, YYYY-MM-DD, on this computer's clock, or a time, ISO 8601 such as 2026-11-07T09:30:00Z"),
            }),
            &["since"],
        ),
        list_notes_def(),
        read_def(
            "list_routines",
            "Lists the Routines and Reminders, of one Note or all, each Session with its pool, count and picking rule; those in the trash on request.",
            json!({
                "note": string("Only those spawned from this Note"),
                "trash": {"description": "Those in the trash instead", "type": "boolean"},
            }),
            &[],
        ),
        read_def(
            "read_check_offs",
            "Reads the check-offs of Routines and Reminders, of one, of those of a Note, or all: each Occurrence checked off, with its day and when it was checked off. The range goes by the Occurrence's day.",
            range_properties(
                json!({"note": string("Only those spawned from this Note"), "routine": string("Only this Routine")}),
            ),
            &[],
        ),
        read_def(
            "read_tally_entries",
            "Reads the entries of a Tally, newest first, everyone's, the latest 200 at most (found counts them all), only those of a range of days when one is given: when each counts for and its day, what it counts for each field in the field's unit (a number field its rule over the entry's sets, a Check field 1 when ticked), its sets, each a row across the number fields, and its line of text. The range goes by the entry's day.",
            range_properties(json!({"note": id("Note of the Tally")})),
            &["note"],
        ),
        read_def(
            "read_transactions",
            super::READ_TRANSACTIONS,
            range_properties(json!({
                "note": id("Note of the Account"),
                "search": string(super::TRANSACTIONS_SEARCH),
            })),
            &["note"],
        ),
        read_def(
            "read_guide",
            "Reads the user guide, for a question about the app itself. Without a page it lists the pages by name and title; with a page it gives its boxes, each with its heading, link and purpose; with a page and a box that box's steps. In the language of the app.",
            json!({
                "box": string("A box's name, after # in its link"),
                "page": string("A page's name, such as getting-started"),
            }),
            &[],
        ),
        read_def(
            "read_compendium",
            "Reads the details of a box of the guide, with examples, for when the box read_guide gave does not answer the question in enough detail. In the language of the app.",
            json!({
                "box": string("The box, as read_guide took it"),
                "page": string("The page, as read_guide took it"),
            }),
            &["page", "box"],
        ),
    ]
}

/// How many Notes Ask's `list_notes` gives when not told, and at most
/// (obf-1224).
const LIST_LIMIT: usize = 50;
const LIST_MAX: usize = 200;

/// Ask's `list_notes` (obf-1224): the Notes by title, never their text.
/// The desktop's Ask panel offers it in the AI port's one's place.
fn list_notes_def() -> Value {
    read_def(
        "list_notes",
        "Lists Notes by title, without their text: all of them, those in one Area or Topic, or the Unsorted ones, newest capture first. Each names its id, title (its name as the app shows it), kind (plain, checklist, shoppingList, tally, session, login, person or account), capture time, when it last changed after its capture (changed: its text edited, or an Amend or a merged Note added; null while never), its Area and Topic, each with its id and name, or that it is Unsorted. found counts them all; from and limit page through them. read_note reads one in full. Neither the trash nor merged Notes count.",
        json!({
            "from": {"description": "The Note to start at, counted from 0 in the order listed; 0 when left out", "type": "integer"},
            "limit": {"description": "How many Notes at most, 50 when left out, at most 200", "type": "integer"},
            "place": string("Only the Notes in this Area or Topic (an Area's Topics included), by its id as list_places gives it"),
            "unsorted": {"description": "Only the Unsorted Notes, those nobody has processed yet; place is then left out", "type": "boolean"},
        }),
        &[],
    )
}

/// How many entries Ask's `read_tally_entries` gives at most, the
/// latest (obf-1225).
const TALLY_ENTRIES_MAX: usize = 200;

/// A read tool as the provider is told of it, without annotations.
fn read_def(name: &str, description: &str, properties: Value, required: &[&str]) -> Value {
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

impl Store {
    /// Answers the call of the read tool `name` ([`READ_TOOLS`]) with
    /// `args`, as the AI sees the store ([`Store::for_ai`]): what is
    /// Hidden from AI does not exist. `wall` is the clock for the days of
    /// what is new and of the check-offs. A tool there is none of, or one
    /// that fails, says why in an output marked as an error. `read_guide`
    /// and `read_compendium` read the English guide
    /// ([`Store::read_tool_in`]).
    pub fn read_tool(&self, name: &str, args: &Value, wall: &WallClock) -> ToolOutput {
        self.read_tool_in(name, args, wall, "en")
    }

    /// [`Store::read_tool`], `read_guide` and `read_compendium` reading
    /// the guide in `language`, the app's, English where the guide has
    /// none (obf-1223, obf-1336).
    pub fn read_tool_in(
        &self,
        name: &str,
        args: &Value,
        wall: &WallClock,
        language: &str,
    ) -> ToolOutput {
        if !READ_TOOLS.contains(&name) {
            return ToolOutput::failed(&format!("no tool {name}"));
        }
        self.for_ai(|| self.ask_read(name, args, wall, language))
            .unwrap_or_else(|e| ToolOutput::failed(&e.to_string()))
    }

    /// Answers the call of the tool `name` that only reads, as Ask has
    /// it: its own `list_notes`, `read_tally_entries`, `read_guide` and
    /// `read_compendium`, the guide in `language`, every other as the AI
    /// port answers it.
    /// Only inside [`Store::for_ai`].
    pub(super) fn ask_read(
        &self,
        name: &str,
        args: &Value,
        wall: &WallClock,
        language: &str,
    ) -> Result<ToolOutput> {
        match name {
            "list_notes" => return self.ask_list_notes(args),
            "read_tally_entries" => return self.ask_tally_entries(args, wall),
            "read_guide" => return Ok(super::guide::read_guide(args, language)),
            "read_compendium" => return Ok(super::guide::read_compendium(args, language)),
            _ => {}
        }
        self.ai_read(name, args, wall)
    }

    /// Ask's `read_tally_entries` (obf-1225): the AI port's, newest
    /// first, the latest [`TALLY_ENTRIES_MAX`] of them, with how many
    /// there are in the range.
    fn ask_tally_entries(&self, args: &Value, wall: &WallClock) -> Result<ToolOutput> {
        let Value::Array(entries) = self.ai_read_data("read_tally_entries", args, wall)? else {
            return Err(Error::Invalid("no entries".into()));
        };
        let total = entries.len();
        let latest: Vec<Value> = entries.into_iter().take(TALLY_ENTRIES_MAX).collect();
        Ok(ToolOutput::json(
            &json!({"entries": latest, "found": total}),
        ))
    }

    /// Ask's `list_notes` (obf-1224): the Notes chosen by `args`, newest
    /// capture first, each with its title, kind, places and times, never
    /// its text; the kinds and times only of the page handed out.
    fn ask_list_notes(&self, args: &Value) -> Result<ToolOutput> {
        let notes = Notes::new(self);
        let places = Places::new(self);
        let unsorted = args.get("unsorted").and_then(Value::as_bool) == Some(true);
        // An empty place reads as left out, as a small model sends one.
        let place = optional_text(args, "place").filter(|p| !p.is_empty());
        let mut found = match (unsorted, place) {
            (true, _) => notes.unsorted()?,
            (false, Some(place)) => {
                // Hidden from AI reads as none at all.
                if places.area_by_id(place)?.is_none() && places.topic_by_id(place)?.is_none() {
                    return Err(Error::Invalid(format!("not an Area or Topic: {place}")));
                }
                notes.inside(place)?
            }
            (false, None) => notes.all()?,
        };
        found.sort_by(|a, b| b.captured.cmp(&a.captured).then_with(|| a.id.cmp(&b.id)));
        let total = found.len();
        let from = args
            .get("from")
            .and_then(Value::as_u64)
            .map_or(0, |n| usize::try_from(n).unwrap_or(usize::MAX));
        let limit = limit_arg(args, LIST_LIMIT, LIST_MAX);
        let page: Vec<_> = found.into_iter().skip(from).take(limit).collect();
        let ids: Vec<String> = page.iter().map(|n| n.id.clone()).collect();
        let sections = notes.sections_of(&ids)?;
        let kinds = self.kinds()?;
        // Each place once: its Area and its Topic, each by id and name.
        let mut named: BTreeMap<String, (Value, Value)> = BTreeMap::new();
        let mut out = Vec::new();
        for note in &page {
            let (area, topic) = match &note.place {
                None => (Value::Null, Value::Null),
                Some(place) => match named.get(place) {
                    Some(held) => held.clone(),
                    None => {
                        let pair = |id: &str, name: &str| json!({"id": id, "name": name});
                        let held = match places.topic_by_id(place)? {
                            Some(topic) => (
                                places
                                    .area_by_id(&topic.area_id)?
                                    .map_or(Value::Null, |a| pair(&a.id, &a.name)),
                                pair(&topic.id, &topic.name),
                            ),
                            None => (
                                places
                                    .area_by_id(place)?
                                    .map_or(Value::Null, |a| pair(&a.id, &a.name)),
                                Value::Null,
                            ),
                        };
                        named.insert(place.clone(), held.clone());
                        held
                    }
                },
            };
            let amended = sections
                .get(&note.id)
                .into_iter()
                .flatten()
                .map(|s| s.captured)
                .max();
            let changed: Option<DateTime<Utc>> = notes
                .text_edited(&note.id)?
                .max(amended)
                .filter(|at| *at > note.captured);
            let mut row = found_json(note);
            if let Some(all) = row.as_object_mut() {
                all.insert("area".into(), area);
                all.insert("changed".into(), json!(changed.map(dart_iso)));
                all.insert("kind".into(), json!(self.kind_of(&kinds, note)?.kind));
                all.insert("topic".into(), topic);
            }
            out.push(row);
        }
        Ok(ToolOutput::json(
            &json!({"found": total, "from": from, "notes": out}),
        ))
    }
}
