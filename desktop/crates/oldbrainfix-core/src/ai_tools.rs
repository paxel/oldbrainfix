//! The tools an AI client calls through the AI port (#112, ADR 0026):
//! reading Notes with their Sections, Transcripts, Photo Texts, Capture
//! Context and Boxes, what kind each Note is with its parts, a photo
//! scaled down, the Areas and Topics, the Routines and Reminders, and
//! this Device's settings; and doing what the user can do with Notes,
//! Areas, Topics, Merges, the trash, Importance, the details of a Capture
//! Context, Routines and Reminders, and setting up Tallies, Sessions,
//! Checklists, Shopping Lists and Frogs (#168). Every change goes through
//! the screens' own calls inside [`Store::drafting`], so it is a Pending
//! Change of the AI Task until the user accepts it. The user's own data,
//! a Tally's entries, the ticks of Lines and Boxes, the check-offs, a
//! Session's picks and the eaten Frogs, is only read, each with its date.
//! Nothing reaches other people: no sending, sharing, Profile cards nor
//! blocking, and settings are only read but the person's categories, an
//! Account's import columns and the mailbox's server, port and username
//! (obf-1323, ADR 0089), whose password they never read nor write. Of a
//! Login they read its
//! username and addresses, its password and one-time code only when
//! `read_note` is asked for them, never its passkeys; they make a Note a
//! Login and set its values (obf-1260). They star and unstar Areas,
//! Topics and Notes, the user's Favourites.

use std::io::Cursor;

use base64::Engine;
use base64::engine::general_purpose::STANDARD as BASE64;
use std::collections::{BTreeMap, BTreeSet, HashSet};

use chrono::{DateTime, Duration, Utc};
use serde_json::{Value, json};

use crate::account_categories::{self, AccountCategories, ShownWords};
use crate::account_notes::{self, AccountNotes, keys as account_keys};
use crate::account_statements::{AccountStatements, ImportColumns};
use crate::boxes::Boxes;
use crate::checklists::{
    Checklists, LineChecks, keys as checklist_keys, list_of_text, parse_list_kind,
};
use crate::entry::{dart_iso, parse_time};
use crate::favourites::keys as favourite_keys;
use crate::frogs::Frogs;
use crate::imports::Imports;
use crate::logins::{Logins, keys as login_keys};
use crate::note_history::NoteHistory;
use crate::note_kinds;
use crate::notes::{Attachment, CapturedDetail, Importance, Note, Notes, Wordless};
use crate::one_time_codes::OneTimeCode;
use crate::people::PersonFilter;
use crate::person_join::{self, JoinPick, PersonJoin};
use crate::person_notes::{self, PersonNote, PersonNotes, keys as person_keys};
use crate::person_settings::PersonSettings;
use crate::places::{NotesGo, Places};
use crate::relations::{Relations, kinds as relation_kinds};
use crate::routines::{Routine, Routines};
use crate::schedule::{ClockTime, Day, Occurrence, Recurrence, Schedule, WallClock};
use crate::search::Search;
use crate::sessions::{SessionMarks, SessionRule, SessionSetup, Sessions};
use crate::settings::{DeviceSettings, QuickNoteControl};
use crate::shopping_lists::{
    ListOnAgenda, Reappear, ReappearUnit, ShoppingLists, ShoppingOnAgenda, keys as shopping_keys,
};
use crate::store::Store;
use crate::tag_tree::{TagNode, TagTree};
use crate::tallies::{Tallies, Tally, TallyPeriod};
use crate::tally_units::{self, TallyRule, UnitSystem};
use crate::text_boxes::ShownBox;
use crate::text_format;
use crate::{Error, Result};

/// The longest side of a photo handed out, unless asked for less.
pub const PHOTO_EDGE: u32 = 1024;
/// The longest side a photo may be asked for at most.
pub const PHOTO_EDGE_MAX: u32 = 2048;

/// The most characters of an Attachment Text `read_note` hands out;
/// `read_attachment_text` reads the rest (ADR 0047).
pub const ATTACHMENT_TEXT_CHARS: usize = 4000;

/// The characters `read_attachment_text` hands out unless asked for
/// fewer, and the most it hands out at once.
pub const ATTACHMENT_READ_CHARS: usize = 20_000;
pub const ATTACHMENT_READ_MAX: usize = 50_000;
/// The largest photo read, by side.
const PHOTO_READ_MAX: u32 = 20_000;

/// The Capture Context fields of a Note, as the phone writes them.
const CONTEXT_FIELDS: [&str; 5] = [
    "location",
    "sourcePackage",
    "sourceLabel",
    "calendar",
    "bluetooth",
];

/// What a tool hands back: text, or a photo as JPEG.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ToolContent {
    Text(String),
    Jpeg(Vec<u8>),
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

    /// The MCP `CallToolResult`.
    pub fn to_json(&self) -> Value {
        let content: Vec<Value> = self
            .content
            .iter()
            .map(|c| match c {
                ToolContent::Text(text) => json!({"text": text, "type": "text"}),
                ToolContent::Jpeg(bytes) => json!({
                    "data": BASE64.encode(bytes),
                    "mimeType": "image/jpeg",
                    "type": "image",
                }),
            })
            .collect();
        json!({"content": content, "isError": self.is_error})
    }
}

/// A tool as `tools/list` names it.
fn tool(
    name: &str,
    description: &str,
    read_only: bool,
    properties: Value,
    required: &[&str],
) -> Value {
    json!({
        "annotations": {"readOnlyHint": read_only},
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

fn schedule_properties(extra: Value) -> Value {
    let mut properties = json!({
        "rule": string("How it repeats, as an RFC 5545 RRULE such as FREQ=DAILY or FREQ=WEEKLY;BYDAY=MO,TH; left out for a Reminder, which happens once"),
        "start": string("The first day, YYYY-MM-DD"),
        "times": {
            "description": "The times of day, HH:MM in 24 hours; empty for all day",
            "items": {"type": "string"},
            "type": "array",
        },
    });
    if let (Some(all), Value::Object(more)) = (properties.as_object_mut(), extra) {
        all.extend(more);
    }
    properties
}

/// Every tool, with its input schema.
pub fn tools() -> Vec<Value> {
    let id = |what: &str| string(&format!("The id of the {what}"));
    let mut all = vec![
        tool(
            "list_notes",
            "Lists Notes: the Unsorted ones, all, those in the trash or in one Area or Topic, or those whose text, Transcripts, Photo Texts, attached files' names or Attachment Texts hold a search. Each names its kind (plain, checklist, shoppingList, tally or session), the format of its text (textFormat: plain, markdown for formatted text, or code for a text shown as written in a fixed-width font), its open Frog and the Routines that run its Session.",
            true,
            json!({
                "place": string("Only the Notes in this Area or Topic (an Area's Topics included)"),
                "search": string("Only the Notes holding this text, ignoring case"),
                "which": {"enum": ["unsorted", "all", "trash"], "type": "string", "description": "Which Notes; all when left out"},
            }),
            &[],
        ),
        tool(
            "read_note",
            "Reads one Note in full: its text and its format (textFormat: plain, markdown for formatted text, or code for a text shown as written in a fixed-width font) with a Code text's language (codeLanguage: the scope of the grammar it is coloured by, such as source.rust, or null), Sections, Transcripts of its recordings, Photo Texts, photos, attached files (attachments: each file's hash, name, media type, size, pages when counted, and its Attachment Text, the text read out of it, cut after 4000 characters with its whole length in textLength; textState says read, empty when none was found, waiting while it is still to be read, fromComputer while the user's computer is still to read it, removed when the user removed it, or none for a kind of file without text; fileRemoved marks a file the user removed while its text stays), Capture Context, Boxes, Routines and Reminders with each Session's pool, count and picking rule, and its kind with its parts: for every kind but a plain Note its name (the text's first line, shown as its title) and description (the rest of the text, shown small under the name), a Tally's fields, a Session's setup (its pool, count, weekday counts and picking rule) with the Routines that run it, the Lines of a Checklist or Shopping List (on a Shopping List also those checked Once today, marked gone, as they stay struck through on the Agenda for the day), how a Shopping List or a Checklist without a Routine shows on the user's own Agenda (agenda: off, count or lines), a Login's username and addresses (web addresses and domains, apps as androidapp:// and their package) with whether it holds a password, a one-time code and a passkey, its password and one-time code link (oneTimeCode) only with secrets, never a passkey, an Account's currency, balance, IBAN without spaces (iban; ibanValid false when its check fails, null without an IBAN), BIC, holder and whether it is the user's own (mine: false for someone else's bank account, kept on their Person and left out of Finances), and its payment card (card, null without one: the last four digits of its number (last4) and whether the number passes its check (luhnValid), its expiry month (expiry, YYYY-MM) and whether it has passed (expired), the name on it (nameOnCard) and whether it holds a security code (hasCode); the whole number and the code are never read here, not even with secrets), and its Frogs. Its Relations to other Notes (relations): each with its id, its kind (axt.related, oldbrainfix.part_of, oldbrainfix.about, oldbrainfix.met, oldbrainfix.follows, oldbrainfix.holds, or another app's kind, kept by its name), its note, the other Note's id (other) and title, and holds: true when this Note is the one holding the Relation, whatever its kind, so it reads from this Note to the other (this Note is part of, about, met or follows the other, or, for oldbrainfix.holds, is a Person holding the other, a bank account), false when the other Note holds it and it reads from the other to this one. Its parts (parts): the ids of the Notes that are part of it, each holding an oldbrainfix.part_of Relation to it, in the order it shows them below itself as one document. A Note copied from a Pack another person sent, kept with its \"From\" badge, names that person under from. A Note an Import made names under importedFrom the path of its file inside the folder or export imported (path) and the Area that Import made (importArea), where a second Import of the same source adds only what is missing; it cannot be changed here. A Note taken from an AXT file another app or one of the user's Devices wrote names under axtFrom the key of the app that signed it (sender, hexadecimal), the record's id, its type and the version taken; it cannot be changed here.",
            true,
            json!({
                "id": id("Note"),
                "secrets": {"description": "A Login's password and one-time code too", "type": "boolean"},
            }),
            &["id"],
        ),
        tool(
            "read_photo",
            "Reads one photo of a Note, scaled down, as a JPEG image.",
            true,
            json!({
                "note": id("Note"),
                "photo": string("The photo's hash, as read_note lists it"),
                "size": {"description": "The longest side in pixels, 1024 when left out, at most 2048", "type": "integer"},
            }),
            &["note", "photo"],
        ),
        tool(
            "read_attachment_text",
            "Reads the Attachment Text of one file attached to a Note, the text read out of it, from a character on: for a text read_note cuts. The file's bytes are never handed out.",
            true,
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
            true,
            json!({}),
            &[],
        ),
        tool(
            "list_favourites",
            "Lists the Areas, Topics and Notes the user starred, their own on all their Devices. A star set_favourite drafted shows only once accepted.",
            true,
            json!({}),
            &[],
        ),
        tool(
            "list_tags",
            "Lists the tags written in the Notes, words with # in front such as #garten, nested by a / as in #life/health/back, by their levels: each with its name and whole tag as written most often, how many Notes hold it or a tag under it, and the tags under it. Only Notes neither in the trash nor merged count, with their Sections; a tag in code, in a link's address or in a Code text is none. list_notes with a tag as its search finds the Notes holding it or a tag under it.",
            true,
            json!({}),
            &[],
        ),
        tool(
            "list_code_languages",
            "Lists the languages a Code text and a fenced code block of a formatted text can be coloured by (obf-1036): the built-in grammars and those the person added (obf-1037), one of the same scope in the built-in one's place; each grammar's name, its scope (what set_code_language and read_note's codeLanguage use) and the names a fence may give it.",
            true,
            json!({}),
            &[],
        ),
        tool(
            "find_notes",
            "Finds Notes by words, for asking about them (#267): each word is searched in the text, Sections, Transcripts, Photo Texts, attached files' names and Attachment Texts, Tally entries' lines, list Lines, a Login's username and addresses, never its password, and a Person's names, company, emails and phone numbers, and an Account's IBAN, with or without its spaces, and the last four digits of its card's number, never the whole number nor the card's code, and its transactions' payees and texts, ignoring case, and the Notes holding most of the words come first, then the newest. Each Note found names its id, title (its name as the app shows it), capture time, Area or Topic, the words it holds and a short excerpt of its text; read_note reads it in full. Search again with other words, synonyms and spellings when little is found. Neither the trash nor merged Notes count.",
            true,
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
            "Lists what is new since a time (#267): the Notes captured since then and those given an Amend or a merged Note since then, newest first, each with its id, title (its name as the app shows it), capture time, when it was last amended, its Area or Topic or that it is Unsorted, and a short excerpt of its text; read_note reads it in full. Neither the trash nor merged Notes count.",
            true,
            json!({
                "limit": {"description": "How many Notes at most, 50 when left out, at most 200", "type": "integer"},
                "since": string("From when: a day, YYYY-MM-DD, on this computer's clock, or a time, ISO 8601 such as 2026-11-07T09:30:00Z"),
            }),
            &["since"],
        ),
        tool(
            "list_routines",
            "Lists the Routines and Reminders, of one Note or all, each Session with its pool, count and picking rule; those in the trash on request.",
            true,
            json!({
                "note": string("Only those spawned from this Note"),
                "trash": {"description": "Those in the trash instead", "type": "boolean"},
            }),
            &[],
        ),
        tool(
            "read_settings",
            "Reads this Device's settings: the Re-nag interval, the Nudge's repeat, Quiet Hours, from when all-day Routines and Reminders remind (allDayFrom, HH:MM; before it they only show on the Agenda), whether alerts are on, whether the Agenda hides what is checked instead of striking it through (agendaHidesChecked), whether text, icons and tap targets show 1.3 times their size (fatFingers), whether every action shows as a large symbol with its words small under it (pictograms), how large the text of Notes, Lines, Sections, the Agenda's rows and Ask's answers shows, on top of that (textSize: normal, larger at 1.15 or largest at 1.3 times), whether the screens show their tips, each explaining one button once (tipsOn: Show tips; off, no screen shows one), after how many seconds of a pause a voice recording on this Device ends on its own once something was said, kept as Stop keeps it (recordingPauseSeconds: 2, 3, 5 or 10; null while it is Off, as by default, and pauses are ignored), whether Done on a one-time Reminder that is a plain Note's only Routine or Reminder moves the Note to the trash, a setting of the person kept on all of their own Devices (trashesDoneReminder), when today's quiet day ends, a setting of the person too, on which nothing notifies while the Agenda still shows everything (quietDayUntil: midnight, or when End was tapped, as an instant; null while today is not quiet), whether the person chose Simple or Advanced, a setting of the person too (features: simple or advanced; Simple only hides making Tallies, Sessions, Frogs and Topics, the format bar and Shared Area roles in the apps, while every set-up tool here stays available either way), how the apps write dates in numbers, a setting of the person too (dateStyle: region as the region of the Device writes them, else as the app's language, dmy for 15.12.2026, d/m/y for 15/12/2026, ymd for 2026-12-15, mdy for 12/15/2026), the grammars the person added to colour code in more languages, a setting of the person too (grammars: each one's name and scope; one of a built-in language's scope replaces the built-in one; they are added and removed in the apps only), what the quick note shows besides its text (quickNote: each control switched on, and whether the three Nudge buttons show instead of a single Save), the theme (system, light or dark), who may connect to this port (aiReach: local for this computer only, docker for Docker containers on this computer), whether this port stays open for the next task after the user accepts or rejects one (aiKeepsOpen), whether the user switched on AI (experimental) on this computer (aiOn: the Ask panel and the phone's questions; this port works either way), whether the Ask panel lets an OpenAI-compatible provider's model think before it answers (askThinks: off asks it not to), the model the Ask panel asks now, which stays until the user picks another (askModel; null while none is named), and the models the user removed from the list the provider offers (askModelsRemoved); never the provider's address or key. They cannot be changed here.",
            true,
            json!({}),
            &[],
        ),
        tool(
            "capture_note",
            "Captures a new Note, filed into an Area or Topic when one is given. Its text is formatted text (textFormat markdown) unless plain is asked for: links, such as [title](oldbrainfix://note/<id>) to another Note, and formatting work only in formatted text, and show as written in a plain one.",
            false,
            json!({
                "place": id("Area or Topic"),
                "text": string("The text"),
                "textFormat": {
                    "description": "markdown (formatted text) when left out, or plain",
                    "enum": [text_format::PLAIN, text_format::MARKDOWN],
                    "type": "string",
                },
            }),
            &["text"],
        ),
        tool(
            "edit_note",
            "Replaces the text of a Note, which keeps its format (textFormat): links and formatting work only in formatted text (markdown), and set_text_format makes a plain text formatted.",
            false,
            json!({"id": id("Note"), "text": string("The new text")}),
            &["id", "text"],
        ),
        tool(
            "amend_note",
            "Adds a dated Section to a Note.",
            false,
            json!({"id": id("Note"), "text": string("The Section's text")}),
            &["id", "text"],
        ),
        tool(
            "edit_section",
            "Replaces the text of one Section of a Note, an Amend or a merged Note, by the id read_note lists for it. The Section keeps its place and its capture time; read_note shows when its text was last modified and by whom.",
            false,
            json!({"id": id("Section"), "text": string("The new text")}),
            &["id", "text"],
        ),
        tool(
            "file_note",
            "Files a Note into an Area or Topic, out of Unsorted or wherever it was.",
            false,
            json!({"id": id("Note"), "place": id("Area or Topic")}),
            &["id", "place"],
        ),
        tool(
            "merge_notes",
            "Merges one Note into another of its kind: it becomes a Section of the other and leaves every list. A plain Note merges into a plain Note, of any text format, and into a checklist or a shoppingList, each line of its text becoming a Line; a checklist or a shoppingList into a checklist or a shoppingList, which takes its Lines, flat in a shoppingList; into a shoppingList a name it has already never twice. A tally and a session never merge, nor other Notes of different kinds, and a login never merges here, neither way.",
            false,
            json!({"id": id("Note to merge"), "into": id("Note it goes into")}),
            &["id", "into"],
        ),
        tool(
            "set_importance",
            "Sets how much a Note matters.",
            false,
            json!({
                "id": id("Note"),
                "importance": {"enum": ["unimportant", "normal", "important"], "type": "string"},
            }),
            &["id", "importance"],
        ),
        tool(
            "set_text_format",
            "Sets the format of a plain Note's text: plain, markdown (formatted text) or code (the whole text shown as written in a fixed-width font, unwrapped, nothing in it read as a format, a box or a tag). The text stays as written; a formatted text is never made plain, and a Note whose text is code becomes no other kind.",
            false,
            json!({
                "id": id("Note"),
                "format": {"enum": ["plain", "markdown", "code"], "type": "string"},
            }),
            &["id", "format"],
        ),
        tool(
            "set_code_language",
            "Sets the language a Note's Code text is coloured by (obf-1036), as the text format badge picks it: one of the grammars list_code_languages names, by its scope such as source.rust, or an empty text for none. The text stays as written; only a Note whose text is code takes one.",
            false,
            json!({
                "id": id("Note"),
                "language": string("The grammar's scope, such as source.rust; empty for none"),
            }),
            &["id", "language"],
        ),
        tool(
            "remove_captured",
            "Removes one captured detail from the Capture Context of a Note or Section: where it was captured (place), the calendar events running (event), the Bluetooth devices connected (device) or the app it was shared in from (app). The capture time and the other details stay.",
            false,
            json!({
                "detail": {"enum": ["place", "event", "device", "app"], "type": "string"},
                "id": id("Note or Section"),
            }),
            &["id", "detail"],
        ),
        tool(
            "trash_note",
            "Moves a Note to the trash with the Routines and Reminders spawned from it; restoring it within 30 days brings them back.",
            false,
            json!({"id": id("Note")}),
            &["id"],
        ),
        tool(
            "restore_note",
            "Brings a Note back from the trash, with the Routines and Reminders that went with it.",
            false,
            json!({"id": id("Note")}),
            &["id"],
        ),
        tool(
            "add_area",
            "Adds an Area.",
            false,
            json!({"name": string("The name")}),
            &["name"],
        ),
        tool(
            "add_topic",
            "Adds a Topic inside an Area.",
            false,
            json!({"area": id("Area"), "name": string("The name")}),
            &["area", "name"],
        ),
        tool(
            "rename_place",
            "Renames an Area or Topic.",
            false,
            json!({"id": id("Area or Topic"), "name": string("The new name")}),
            &["id", "name"],
        ),
        tool(
            "set_area_colour",
            "Sets or clears the colour of an Area.",
            false,
            json!({"colour": {"description": "The colour as the app stores it, or null for none", "type": ["string", "null"]}, "id": id("Area")}),
            &["id", "colour"],
        ),
        tool(
            "set_area_icon",
            "Sets or clears the icon of an Area.",
            false,
            json!({"icon": {"description": "One of the app's Area icons, or one emoji, or null for none", "type": ["string", "null"]}, "id": id("Area")}),
            &["id", "icon"],
        ),
        tool(
            "set_topic_icon",
            "Sets or clears the icon of a Topic, one of the Area icons, shown in its Area's colour, or one emoji.",
            false,
            json!({"icon": {"description": "One of the app's Area icons, or one emoji, or null for none", "type": ["string", "null"]}, "id": id("Topic")}),
            &["id", "icon"],
        ),
        tool(
            "delete_place",
            "Deletes an Area with its Topics, or a Topic; its Notes go back to Unsorted, into the trash, or (for a Topic) into its Area.",
            false,
            json!({
                "id": id("Area or Topic"),
                "notesGo": {"enum": ["unsorted", "trash", "area"], "type": "string"},
            }),
            &["id", "notesGo"],
        ),
        tool(
            "merge_places",
            "Merges an Area into another Area of the same name, or a Topic into another Topic of the same name in the same Area (obf-1221): its Notes and Topics go into the one kept, a Topic of a name the kept Area has merging into that Topic, and it is gone. Only for two Areas shared with the same people, or with nobody.",
            false,
            json!({"id": id("Area or Topic that goes"), "into": id("Area or Topic kept")}),
            &["id", "into"],
        ),
        tool(
            "add_routine",
            "Adds a Routine, or a Reminder when it has no rule: spawned from a Note, or from a new Note with the text given.",
            false,
            schedule_properties(json!({
                "note": id("Note it is spawned from"),
                "text": string("The text of a new Note to spawn it from, when no note is given"),
            })),
            &["start", "times"],
        ),
        tool(
            "reschedule_routine",
            "Gives a Routine or Reminder a new schedule. What was Done stays Done.",
            false,
            schedule_properties(json!({"id": id("Routine")})),
            &["id", "start", "times"],
        ),
        tool(
            "set_renag",
            "Sets how often an ignored Occurrence of a Routine fires again, or back to the Device's default with null.",
            false,
            json!({"id": id("Routine"), "minutes": {"type": ["integer", "null"]}}),
            &["id", "minutes"],
        ),
        tool(
            "set_escalation",
            "Turns Escalation on after so many ignored Re-nags, or off with null.",
            false,
            json!({"after": {"type": ["integer", "null"]}, "id": id("Routine")}),
            &["id", "after"],
        ),
        tool(
            "set_sound",
            "Sets the sound a Routine or Reminder rings with on every Device, one of the sounds that ship with the app, gentle to urgent: chime, bell, marimba, pulse, rising, urgent; null rings each Device's own sound. Escalation keeps the system's alarm sound. It cannot set or replace a sound of the user's own (sound: own).",
            false,
            json!({
                "id": id("Routine"),
                "sound": {"enum": ["chime", "bell", "marimba", "pulse", "rising", "urgent", null], "type": ["string", "null"]},
            }),
            &["id", "sound"],
        ),
        tool(
            "set_heads_ups",
            "Sets the user's own Heads-ups of a Routine or Reminder, on their own Devices only: one notification each, so many minutes before an Occurrence starts, from 1 to 43200; an empty list clears them. An all-day Occurrence takes whole days only (multiples of 1440). Done, Skip or a snooze before a Heads-up cancels it.",
            false,
            json!({"id": id("Routine"), "minutes": {"items": {"type": "integer"}, "type": "array"}}),
            &["id", "minutes"],
        ),
        tool(
            "trash_routine",
            "Moves a Routine or Reminder to the trash; its Note stays.",
            false,
            json!({"id": id("Routine")}),
            &["id"],
        ),
        tool(
            "restore_routine",
            "Brings a Routine or Reminder back from the trash.",
            false,
            json!({"id": id("Routine")}),
            &["id"],
        ),
    ];
    all.extend(set_up_tools());
    all.extend(login_tools());
    all.extend(person_tools());
    all.extend(account_tools());
    all.extend(category_tools());
    all.extend(mailbox_tools());
    all.extend(data_tools());
    all
}

/// The tools that read the mailbox Mails are fetched from and set it up
/// (obf-1323, ADR 0089): its server, port and username. Its password is
/// never handed out nor written here; a password kept stays while the
/// server and username stay. None fetches.
fn mailbox_tools() -> Vec<Value> {
    vec![
        tool(
            "read_mailbox",
            "Reads the mailbox the user forwards Mails to, which the app fetches into Notes in the Area Mail: its server (host), port and username, whether a password is kept (hasPassword; the password itself is never read), and the id of the Area Mail (area, null when Hidden from AI); null when none is set up. A change drafted here shows only once accepted.",
            true,
            json!({}),
            &[],
        ),
        tool(
            "set_up_mailbox",
            "Sets up the mailbox the user forwards Mails to: its IMAP server over TLS (host), port and username. The password is never set here: the user types it in the app. A password kept stays while the server and username stay; with another server or username the user types it again. The Mails go into the Area Mail the mailbox has, made with the first Mail.",
            false,
            json!({
                "host": string("The IMAP server, such as imap.example.org"),
                "port": {"description": "The port of IMAP over TLS, 993 when left out", "type": "integer"},
                "username": string("The username, often the mail address"),
            }),
            &["host", "username"],
        ),
    ]
}

/// A Tally's field as a tool takes it.
fn field_properties() -> Value {
    json!({
        "check": {"description": "A Check field: a box per entry, a tick counting as 1, summed; it has no unit and no rule, and stays a Check field. A number field when left out", "type": "boolean"},
        "name": string("The field's name, such as Push-ups"),
        "rule": {"description": "How the sets of an entry and a bar with several entries count: their sum or the largest; by the kind of unit when left out", "enum": ["sum", "max"], "type": "string"},
        "target": {"description": "The target per bar of the Tally's charts (a day, week, month or year, as the Tally's bar says), in the field's unit; none when left out", "type": "number"},
        "unit": string("The unit: one the app knows (kg, g, km, m, cm, km/h, °C, °, h, min, s) or any word; none when left out"),
    })
}

/// A Tally's own settings (#264), as a tool takes them.
fn tally_properties() -> Value {
    json!({
        "bar": {"description": "How long a bar of its charts is; its targets count per bar. A day when never set", "enum": ["day", "week", "month", "year"], "type": "string"},
        "sets": {"description": "How many sets an entry starts with, 1 to 99: above 1 an entry holds that many sets, each a row across its number fields, such as 60 kg × 10 three times; 1 for none. 1 when never set", "type": "integer"},
    })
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

/// The tools that set up Tallies, Sessions, Checklists, Shopping Lists
/// and Frogs (#168). None writes an entry, a tick, a check-off, a pick or
/// an eaten Frog.
fn set_up_tools() -> Vec<Value> {
    let id = |what: &str| string(&format!("The id of the {what}"));
    let pool = json!({"description": "The Notes of the Tallies it picks from, in the order Rolling goes through them", "items": {"type": "string"}, "type": "array"});
    let picking = json!({"description": "How it picks: random, rolling (through the pool in its order) or least (the fewest entries first); rolling when left out", "enum": ["random", "rolling", "least"], "type": "string"});
    let count =
        json!({"description": "How many Tallies an Occurrence picks, 1 to 99", "type": "integer"});
    vec![
        tool(
            "make_tally",
            "Makes a Note a Tally with the fields given, which takes it out of Unsorted, with its bar length and its number of sets when given. A Checklist or Shopping List is never a Tally.",
            false,
            {
                let mut properties = tally_properties();
                if let Some(all) = properties.as_object_mut() {
                    all.insert("fields".into(), json!({"description": "At least one field", "items": {"properties": field_properties(), "required": ["name"], "type": "object"}, "type": "array"}));
                    all.insert("id".into(), id("Note"));
                }
                properties
            },
            &["id", "fields"],
        ),
        tool(
            "set_tally",
            "Sets a Tally's bar length or its number of sets; what is left out stays.",
            false,
            {
                let mut properties = tally_properties();
                if let Some(all) = properties.as_object_mut() {
                    all.insert("id".into(), id("Note"));
                }
                properties
            },
            &["id"],
        ),
        tool(
            "add_tally_field",
            "Adds a field to a Tally, a number or a Check field, or makes a Note a Tally with its first field.",
            false,
            {
                let mut properties = field_properties();
                if let Some(all) = properties.as_object_mut() {
                    all.insert("id".into(), id("Note"));
                }
                properties
            },
            &["id", "name"],
        ),
        tool(
            "rename_tally_field",
            "Renames a field of a Tally.",
            false,
            json!({"field": id("field"), "id": id("Note"), "name": string("The new name")}),
            &["id", "field", "name"],
        ),
        tool(
            "set_tally_field",
            "Sets the unit, the target or the rule of a field of a Tally; what is left out stays. A unit of another kind is refused while entries hold values for the field, and a Check field takes only a target.",
            false,
            json!({
                "field": id("field"),
                "id": id("Note"),
                "rule": {"enum": ["sum", "max"], "type": "string"},
                "target": {"description": "The target per bar of the Tally's charts in the field's unit, or null for none", "type": ["number", "null"]},
                "unit": string("The new unit"),
            }),
            &["id", "field"],
        ),
        tool(
            "remove_tally_field",
            "Removes a field from a Tally. The values its entries hold stay, and it can be brought back on the screen.",
            false,
            json!({"field": id("field"), "id": id("Note")}),
            &["id", "field"],
        ),
        tool(
            "make_session",
            "Sets up a Note as a Session, which picks Tallies from its pool for each Occurrence of every Routine and Reminder of the Note: a plain Note by its id, or a new Note with the text given. With a schedule (start and times) it also spawns a Routine that runs it; without one the Session runs on no Agenda until add_routine gives the Note one.",
            false,
            schedule_properties(json!({
                "count": count,
                "note": id("plain Note to set up"),
                "picking": picking,
                "pool": pool,
                "text": string("The text of a new Note to set up, when no note is given"),
            })),
            &["pool"],
        ),
        tool(
            "set_session",
            "Changes the setup of a Session's Note, for every Routine that runs it: its pool, count, picking rule or the count of single weekdays; what is left out stays. The schedules are its Routines', changed with reschedule_routine.",
            false,
            json!({
                "count": count,
                "id": id("Session's Note"),
                "picking": picking,
                "pool": pool,
                "weekdayCounts": {"additionalProperties": {"type": ["integer", "null"]}, "description": "The count of single weekdays, 1 for Monday to 7 for Sunday, such as {\"6\": 2}; null takes a weekday's own count away", "type": "object"},
            }),
            &["id"],
        ),
        tool(
            "make_list",
            "Makes a Note a Checklist or a Shopping List: every line not blank becomes a Line, on a Checklist under the line above when it starts with a space, but a first line that looks like a heading, a Markdown heading (\"# Weekly\", any level) or a line ending in \":\", stays as the list's name, a heading without its \"#\"; without one the list has no name. A text with a line marked \"✓ \" is refused, as that Line would be checked.",
            false,
            json!({"id": id("Note"), "list": {"enum": ["checklist", "shoppingList"], "type": "string"}}),
            &["id", "list"],
        ),
        tool(
            "list_to_plain",
            "Turns a Checklist or Shopping List back into a plain Note: every Line becomes a line of its text.",
            false,
            json!({"id": id("Note")}),
            &["id"],
        ),
        tool(
            "switch_list",
            "Makes a Checklist a Shopping List, or a Shopping List a Checklist: its Lines that show carry over in their order, at the top, each with the reappear time of a new Line; the text stays. A list with a checked or struck Line is refused, as that Line would be checked again.",
            false,
            json!({"id": id("Note")}),
            &["id"],
        ),
        tool(
            "add_line",
            "Adds a Line to a Checklist, at the end or at a place, or to the end of a Shopping List. On a Shopping List a name it holds already adds nothing; one that is checked is refused, as adding it would bring it back.",
            false,
            json!({
                "at": {"description": "Checklist only: its place among the Lines, from 0; at the end when left out", "type": "integer"},
                "id": id("Note"),
                "text": string("The Line's text"),
                "under": {"description": "Checklist only: in the group of the Line above", "type": "boolean"},
            }),
            &["id", "text"],
        ),
        tool(
            "rename_line",
            "Renames a Line of a Checklist or Shopping List.",
            false,
            json!({"id": id("Line"), "text": string("The new text")}),
            &["id", "text"],
        ),
        tool(
            "move_line",
            "Moves a Line of a Checklist, with its group, to just before another Line, or to the end. A single Line put before a Line of a group joins that group. On a Shopping List an open Line moves to just before another open Line, or after the open ones; a struck Line does not move.",
            false,
            json!({"before": string("The id of the Line it goes before; the end when left out"), "id": id("Line")}),
            &["id"],
        ),
        tool(
            "group_line",
            "Puts a Line of a Checklist into the group of the Line above it, or back to the top.",
            false,
            json!({"id": id("Line"), "under": {"description": "true for the group of the Line above, false for the top", "type": "boolean"}}),
            &["id", "under"],
        ),
        tool(
            "set_reappear",
            "Sets how long a Line of a Shopping List stays struck through once checked: none (it stays struck until a time is set), once (gone once checked; what a new Line has), or after a count of days, weeks, months or years (months and years by the calendar, to the last day of a shorter month).",
            false,
            json!({
                "id": id("Line"),
                "reappear": {"enum": ["none", "once", "after"], "type": "string"},
                "count": {"description": "for after: how many of the unit, 1 to 99", "maximum": Reappear::MAX_COUNT, "minimum": 1, "type": "integer"},
                "unit": {"description": "for after", "enum": REAPPEAR_UNITS, "type": "string"}
            }),
            &["id", "reappear"],
        ),
        tool(
            "remove_line",
            "Deletes a Line of a Checklist or Shopping List; on a Checklist its group comes up to the top. It can be restored on the screen.",
            false,
            json!({"id": id("Line")}),
            &["id"],
        ),
        tool(
            "set_shopping_agenda",
            "Sets how a Shopping List shows on the user's own Agenda, on their own Devices only: off (never), count (one row with the number of its open Lines) or lines (each open Line on a row of its own, and each Line checked today struck through on its row until the day ends, unless agendaHidesChecked). Otherwise a list with no open Line never shows.",
            false,
            json!({"agenda": {"enum": ["off", "count", "lines"], "type": "string"}, "id": id("Note")}),
            &["id", "agenda"],
        ),
        tool(
            "set_checklist_agenda",
            "Sets how a Checklist without a Routine shows on the user's own Agenda, on their own Devices only: off (never), count (one row with the number of its open Lines) or lines (its name with each open Line under it, the default, and each Line checked today struck through in its place until the day ends, unless agendaHidesChecked). Otherwise a list with no open Line never shows; a Checklist with a Routine shows as its Occurrence instead.",
            false,
            json!({"agenda": {"enum": ["off", "count", "lines"], "type": "string"}, "id": id("Note")}),
            &["id", "agenda"],
        ),
        tool(
            "make_frog",
            "Makes a Frog of a Note: a job with no time, done once, offered on the Agenda to eat one a day. A Note has one open Frog at a time.",
            false,
            json!({"id": id("Note")}),
            &["id"],
        ),
        tool(
            "frog_to_plain",
            "Turns a Note's open Frog back into a plain Note: the Frog goes to the trash, the Note stays.",
            false,
            json!({"id": id("Note")}),
            &["id"],
        ),
    ]
}

/// The values of a Person `set_person` sets, and its fields of one line
/// by them.
const PERSON_LINES: [(&str, &str); 8] = [
    ("prefix", person_keys::PREFIX),
    ("givenName", person_keys::GIVEN_NAME),
    ("middleName", person_keys::MIDDLE_NAME),
    ("familyName", person_keys::FAMILY_NAME),
    ("suffix", person_keys::SUFFIX),
    ("company", person_keys::COMPANY),
    ("role", person_keys::ROLE),
    ("website", person_keys::WEBSITE),
];
const PERSON_LISTS: [&str; 4] = ["birthday", "phones", "emails", "addresses"];
/// The fields `join_persons` takes picks for, by their names there
/// (obf-1281).
const JOIN_PICKS: [(&str, &str); 11] = [
    ("name", person_join::fields::NAME),
    ("description", person_join::fields::DESCRIPTION),
    ("prefix", person_keys::PREFIX),
    ("givenName", person_keys::GIVEN_NAME),
    ("middleName", person_keys::MIDDLE_NAME),
    ("familyName", person_keys::FAMILY_NAME),
    ("suffix", person_keys::SUFFIX),
    ("birthday", person_keys::BIRTHDAY),
    ("company", person_keys::COMPANY),
    ("role", person_keys::ROLE),
    ("website", person_keys::WEBSITE),
];

/// The picks `join_persons` was given, by the field of each; none for
/// none (obf-1281).
fn join_picks(picks: Option<&Value>) -> Result<BTreeMap<String, JoinPick>> {
    let mut out = BTreeMap::new();
    let Some(picks) = picks.filter(|p| !p.is_null()) else {
        return Ok(out);
    };
    let picks = picks
        .as_object()
        .ok_or_else(|| Error::Invalid("picks needs an object".into()))?;
    for (name, pick) in picks {
        let Some((_, field)) = JOIN_PICKS.iter().find(|(n, _)| n == name) else {
            return Err(Error::Invalid(format!("no field to pick: {name}")));
        };
        let pick = match pick.as_str() {
            Some("left") => JoinPick::Left,
            Some("right") => JoinPick::Right,
            Some("both") if person_join::offers_both(field) => JoinPick::Both,
            _ => {
                return Err(Error::Invalid(format!(
                    "{name}: left or right{}",
                    if person_join::offers_both(field) {
                        ", or both"
                    } else {
                        ""
                    }
                )));
            }
        };
        out.insert((*field).to_string(), pick);
    }
    Ok(out)
}

/// A Person's values as `make_person` and `set_person` take them.
fn person_properties() -> Value {
    let text = |what: &str| json!({"description": what, "type": ["string", "null"]});
    let list = |what: &str, item: Value| json!({"description": what, "items": item, "type": ["array", "null"]});
    let labelled = |value: &str, what: &str| {
        json!({
            "properties": {
                "label": string("What it is for, such as home, work or mobile; may be empty"),
                value: string(what),
            },
            "required": [value],
            "type": "object",
        })
    };
    json!({
        "addresses": list(
            "Its postal addresses in their order; null or empty for none",
            json!({
                "properties": {
                    "country": string("The country, such as DE"),
                    "label": string("What it is for, such as home or work; may be empty"),
                    "locality": string("The city, town or village"),
                    "postalCode": string("The postal code"),
                    "region": string("The state, province or county"),
                    "street": string("The street and house number, further lines after a line break"),
                },
                "type": "object",
            }),
        ),
        "birthday": text("Its birthday: YYYY-MM-DD, or --MM-DD when the year is not known; null or empty for none"),
        "company": text("The company the person works for; null or empty for none"),
        "emails": list("Its email addresses in their order; null or empty for none", labelled("address", "The email address")),
        "familyName": text("The family name; null or empty for none"),
        "givenName": text("The given name; null or empty for none"),
        "id": string("The id of the Note"),
        "middleName": text("Further given names; null or empty for none"),
        "phones": list("Its phone numbers in their order; null or empty for none", labelled("number", "The phone number as written")),
        "prefix": text("Titles before the name, such as Dr.; null or empty for none"),
        "role": text("The person's role or job; null or empty for none"),
        "suffix": text("Additions after the name, such as Jr.; null or empty for none"),
        "website": text("The person's web address; null or empty for none"),
    })
}

/// The tools that make a Note a Person and set its values (obf-1241).
fn person_tools() -> Vec<Value> {
    vec![
        tool(
            "make_person",
            "Makes a Note a Person (a contact): its first line stays the name shown and the rest its notes, then the values given are set.",
            false,
            person_properties(),
            &["id"],
        ),
        tool(
            "set_person",
            "Sets a Person's name parts, birthday, phone numbers, email and postal addresses, company, role or website; what is left out stays, a list given replaces the whole list.",
            false,
            person_properties(),
            &["id"],
        ),
        tool(
            "join_persons",
            "Joins two Persons that are one person into one (obf-1281): the Person kept (id) takes the other's values where it has none, and the phone numbers, email and postal addresses of both, each once. Where both hold a field differently, picks says which to take: left, the kept Person's and the default, right, the other's, or both, for name and description only (the other's name becomes the first line of the description; both descriptions are kept). The other Person's Routines and Reminders, its Relations and the app links to it move to the kept Person, and it goes to the trash. Read both with read_note first.",
            false,
            json!({
                "id": string("The id of the Person to keep"),
                "other": string("The id of the Person joined into it, then moved to the trash"),
                "picks": {
                    "description": "Which value to take of each field both hold differently; one left out takes left",
                    "properties": JOIN_PICKS
                        .iter()
                        .map(|(name, _)| {
                            let choices: &[&str] = if matches!(*name, "name" | "description") {
                                &["left", "right", "both"]
                            } else {
                                &["left", "right"]
                            };
                            ((*name).to_string(), json!({"enum": choices, "type": "string"}))
                        })
                        .collect::<serde_json::Map<String, Value>>(),
                    "type": ["object", "null"],
                },
            }),
            &["id", "other"],
        ),
    ]
}

/// The bank details `make_account` and `set_account` set (obf-1363, ADR
/// 0092), as described to the model.
const IBAN_SAYS: &str =
    "The IBAN, with or without spaces; one whose check fails is kept and marked";
const BIC_SAYS: &str = "The BIC of its bank";
const HOLDER_SAYS: &str = "The name of its holder as the bank has it";

/// The tool that makes a Note an Account (obf-1245, ADR 0078): its
/// Transactions stay read-only for the AI, as ADR 0026 keeps a Tally's
/// entries; and the tools that read and set up the columns a CSV
/// statement of an Account is imported by (obf-1247, ADR 0080). None
/// imports.
fn account_tools() -> Vec<Value> {
    let column = |what: &str| string(&format!("The header name of the column of {what}"));
    vec![
        tool(
            "make_account",
            "Makes a Note an Account (a household book) in a currency: its first line stays its name. The currency is fixed once made. iban, bic and holder set its bank details when given. With person, it is someone else's bank account that Person holds by a Relation oldbrainfix.holds: the currency may be left out, and it stays out of the user's Finances.",
            false,
            json!({
                "bic": string(BIC_SAYS),
                "currency": string("The currency, an ISO 4217 code such as EUR; left out only with person"),
                "holder": string(HOLDER_SAYS),
                "iban": string(IBAN_SAYS),
                "id": string("The id of the Note"),
                "person": string("The id of the Note of the Person who holds it, for someone else's bank account; left out for the user's own"),
            }),
            &["id"],
        ),
        tool(
            "set_account",
            "Sets an Account's bank details: its IBAN, its bank's BIC and its holder; what is left out stays, an empty one removes it. Whether it is the user's own is the user's to set.",
            false,
            json!({
                "bic": string(BIC_SAYS),
                "holder": string(HOLDER_SAYS),
                "iban": string(IBAN_SAYS),
                "id": string("The id of the Account's Note"),
            }),
            &["id"],
        ),
        tool(
            "read_import_columns",
            "Reads the columns the user's CSV bank statements of an Account are imported by, each by its header name: date, amount, the payee of money out (payeeOut) and of money in (payeeIn), text (a list of columns), status and reference, null or empty where none; null when none are remembered yet. A change drafted here shows only once accepted.",
            true,
            json!({"note": string("The id of the Account's Note")}),
            &["note"],
        ),
        tool(
            "set_import_columns",
            "Sets the columns the user's CSV bank statements of an Account are imported by, each by its header name as the bank writes it: the date and the amount needed; the payee of money out and of money in, the status and the reference empty or left out for none; the text a list of columns whose values are joined, empty for none. A row whose status is vorgemerkt or pending is left out; every column not set is kept as the transaction's details. The next CSV import of that Account reads the file by them.",
            false,
            json!({
                "amount": column("the amount, money out negative"),
                "date": column("the day it counts for"),
                "note": string("The id of the Account's Note"),
                "payeeIn": column("who paid, for money in; empty for none"),
                "payeeOut": column("who was paid, for money out; empty for none"),
                "reference": column("the bank's reference of the booking; empty for none"),
                "status": column("the status, booked or pending; empty for none"),
                "text": {"description": "The header names of the columns of the purpose or text, in their order; empty for none", "items": {"type": "string"}, "type": "array"},
            }),
            &["note", "date", "amount"],
        ),
    ]
}

/// The columns `columns` as `read_import_columns` and
/// `set_import_columns` answer them.
fn columns_json(columns: &ImportColumns) -> Value {
    json!({
        "amount": columns.amount,
        "date": columns.date,
        "payeeIn": columns.payee_in,
        "payeeOut": columns.payee_out,
        "reference": columns.reference,
        "status": columns.status,
        "text": columns.text,
    })
}

/// The tools that read the person's categories and set them up with
/// payee rules (obf-1246, ADR 0079): none removes a category, which
/// removes payee rules it cannot read, and none hands out the rules,
/// whose payees may come from Accounts Hidden from AI.
fn category_tools() -> Vec<Value> {
    let category = |what: &str| string(&format!("The category, by its value or name{what}"));
    vec![
        tool(
            "read_categories",
            "Reads the user's categories of transactions in their order, each with its value, which a transaction keeps, and the name shown. Transfer (oldbrainfix.transfer) is built in and not among them. A change drafted here shows only once accepted.",
            true,
            json!({}),
            &[],
        ),
        tool(
            "add_category",
            "Adds a category to the end of the user's list, its value the name given. Refused for a name the list or Transfer shows already.",
            false,
            json!({"name": string("The name, one line")}),
            &["name"],
        ),
        tool(
            "rename_category",
            "Gives a category of the user's list a new name; the transactions keep it and show the new name.",
            false,
            json!({"category": category(""), "name": string("The new name, one line")}),
            &["category", "name"],
        ),
        tool(
            "set_payee_rule",
            "Gives a payee a category: every later transaction of that payee, typed or imported, gets it. An empty category removes the payee's rule.",
            false,
            json!({
                "category": category(", Transfer included; empty to remove the rule"),
                "payee": string("The payee, such as REWE; case and spaces around it do not count"),
            }),
            &["payee", "category"],
        ),
    ]
}

/// The values of a Login `set_login` sets.
const LOGIN_VALUES: [&str; 4] = ["username", "password", "addresses", "oneTimeCode"];

/// A Login's values as `make_login` and `set_login` take them.
fn login_properties() -> Value {
    let text = |what: &str| json!({"description": what, "type": ["string", "null"]});
    json!({
        "addresses": {"description": "Its web addresses, domains and apps (androidapp://<package>); null or empty for none", "items": {"type": "string"}, "type": ["array", "null"]},
        "id": string("The id of the Note"),
        "oneTimeCode": text("Its one-time code: an otpauth:// link or the base32 secret; null or empty for none"),
        "password": text("Its password, as given; null or empty for none"),
        "username": text("Its username; null or empty for none"),
    })
}

/// The tools that make a Note a Login and set its values (obf-1260),
/// star what the user keeps among their Favourites, and relate Notes
/// (obf-1237).
fn login_tools() -> Vec<Value> {
    let id = |what: &str| string(&format!("The id of the {what}"));
    vec![
        tool(
            "make_login",
            "Makes a Note a Login: its lines with a label (user:, pass:, otp:, url:) or an address fill its values, then the values given replace them.",
            false,
            login_properties(),
            &["id"],
        ),
        tool(
            "set_login",
            "Sets a Login's username, password, addresses or one-time code; what is left out stays.",
            false,
            login_properties(),
            &["id"],
        ),
        tool(
            "set_favourite",
            "Stars an Area, Topic or Note among the user's Favourites, or takes the star off.",
            false,
            json!({
                "favourite": {"description": "true to star it, false to take the star off", "type": "boolean"},
                "id": string("The id of the Area, Topic or Note"),
            }),
            &["id", "favourite"],
        ),
        tool(
            "relate_notes",
            "Gives a Note a Relation to another Note, of a kind and with an optional note about it; both Notes show it, read_note lists it under relations. The Note given it holds it, and the kind reads from it to the other: axt.related (the two are related), oldbrainfix.part_of (it is part of the other), oldbrainfix.about (it is about the other), oldbrainfix.met (it met the other), oldbrainfix.follows (it follows the other) or oldbrainfix.holds (it, a Person, holds the other, an Account of a bank account). Refused for a Note in the trash or merged, for the Note itself and where the Note holds a Relation of that kind to the other already.",
            false,
            json!({
                "id": id("Note that holds the Relation"),
                "kind": {"enum": relation_kinds::ALL, "type": "string"},
                "note": string("A note about the Relation, empty when left out"),
                "other": id("other Note"),
            }),
            &["id", "other", "kind"],
        ),
        tool(
            "remove_relation",
            "Removes a Relation from both Notes, by its id and the Note that holds it, as read_note lists them: the Note read when holds is true, else the other Note.",
            false,
            json!({
                "id": id("Note that holds the Relation"),
                "relation": string("The id of the Relation"),
            }),
            &["id", "relation"],
        ),
        tool(
            "order_parts",
            "Sets the order of a Note's parts, the Notes that are part of it, as it shows them below itself as one document; read_note lists them under parts. Give the ids of its parts in the new order; a part left out keeps its place.",
            false,
            json!({
                "id": id("Note the parts are part of"),
                "parts": {"description": "The ids of its parts in the new order", "items": {"type": "string"}, "type": "array"},
            }),
            &["id", "parts"],
        ),
    ]
}

/// What `read_transactions` does, the same in Ask and the AI port, as
/// the Dart core's `_transactionsDescription` (obf-1245, ADR 0078).
const READ_TRANSACTIONS: &str = "Reads the transactions of an Account (a household book), newest first, everyone's, the latest 200 at most (found counts them all), only those of a range of days when one is given: each with its day, amount in the Account's currency (money out negative), payee, category by its name (transfer: true for money moved between the user's own Accounts) and text. Beside them the Account's currency and balance, and for each month of the range its income, spending and the sum of each category, reckoned for you. The range goes by the transaction's day. When the user lets the AI read bank details, each also has its details: the further columns of the bank's statement, each with its name and value.";

/// What `read_transactions`' `search` takes, the same in Ask and the AI
/// port, as the Dart core's `_transactionsSearch` (obf-1362, ADR 0090).
const TRANSACTIONS_SEARCH: &str = "Only the transactions holding every word of this in their payee, text, category, amount (such as 42.50) or, when the user lets the AI read bank details, reference and details, ignoring case";

/// How many Transactions `read_transactions` gives at most, the latest
/// (obf-1245).
const TRANSACTIONS_MAX: usize = 200;

/// The tools that read the user's own data, each with its date: a
/// Tally's entries, an Account's Transactions (obf-1245), the ticks of Lines and Boxes, the check-offs, the
/// eaten Frogs and a Session's picks.
fn data_tools() -> Vec<Value> {
    let id = |what: &str| string(&format!("The id of the {what}"));
    vec![
        tool(
            "read_tally_entries",
            "Reads the entries of a Tally, newest first, everyone's: when each counts for, what it counts for each field in the field's unit (a number field its rule over the entry's sets, a Check field 1 when ticked), its sets, each a row across the number fields, and its line of text.",
            true,
            range_properties(json!({"note": id("Note of the Tally")})),
            &["note"],
        ),
        tool(
            "read_transactions",
            READ_TRANSACTIONS,
            true,
            range_properties(json!({
                "note": id("Note of the Account"),
                "search": string(TRANSACTIONS_SEARCH),
            })),
            &["note"],
        ),
        tool(
            "read_ticks",
            "Reads the ticks of a Note, newest first: each time a Line of its Checklist or Shopping List was checked, for the list itself or for an Occurrence of a Routine spawned from it, and each tick of a Box in its text or its Sections' texts, with its state.",
            true,
            range_properties(json!({"note": id("Note")})),
            &["note"],
        ),
        tool(
            "read_check_offs",
            "Reads the check-offs of Routines and Reminders, of one, of those of a Note, or all: each Occurrence checked off, with its day and when it was checked off. The range goes by the Occurrence's day.",
            true,
            range_properties(
                json!({"note": string("Only those spawned from this Note"), "routine": string("Only this Routine")}),
            ),
            &[],
        ),
        tool(
            "read_skips",
            "Reads the skipped Occurrences of Routines and Reminders, of one, of those of a Note, or all: each Occurrence the user skipped (Not today), with its day, when it was skipped and, when they chose Tomorrow, the one-time Occurrence added the day after. Skipping is the user's own; it is read only. The range goes by the Occurrence's day.",
            true,
            range_properties(
                json!({"note": string("Only those spawned from this Note"), "routine": string("Only this Routine")}),
            ),
            &[],
        ),
        tool(
            "read_eaten_frogs",
            "Reads the Frogs eaten (checked off), most recently first, with when each was eaten and its Note.",
            true,
            range_properties(json!({})),
            &[],
        ),
        tool(
            "read_note_history",
            "Reads a Note's History, newest first: each change of its text, its settings (Importance, Area or Topic, kind, text format, trash), its photos and recordings, its Amends and the Notes merged into it, and its Lines, with what it was before and after, who made it and when.",
            true,
            range_properties(json!({"note": id("Note")})),
            &["note"],
        ),
        tool(
            "read_session_picks",
            "Reads a Session's picks, newest first: for each Occurrence the Tallies picked, the entries recorded for them and whether it was checked off. The range goes by the Occurrence's day.",
            true,
            range_properties(json!({"id": id("Session")})),
            &["id"],
        ),
    ]
}

/// The tools the Ask panel offers its model (#267, ADR 0051): finding
/// and reading Notes, what is new, the Areas, Topics, tags and Routines
/// with their check-offs, the Notes by title, and filing what is new,
/// which an AI Task drafts. Its `list_notes` is the phone's
/// ([`READ_TOOLS`], obf-1224), titles without text, not the AI port's,
/// which hands out every Note's text at once; a Tally's entries, the
/// latest 200 (obf-1225); the user guide (obf-1223) and its compendium
/// (obf-1336); no `read_photo`:
/// only what the model finds and reads is sent.
pub const ASK_TOOLS: [&str; 17] = [
    "find_notes",
    "list_new",
    "list_notes",
    "read_note",
    "read_attachment_text",
    "list_places",
    "list_tags",
    "list_routines",
    "read_check_offs",
    "read_tally_entries",
    "read_transactions",
    "read_guide",
    "read_compendium",
    "file_note",
    "add_area",
    "add_topic",
    "edit_note",
];

/// The tools of [`ASK_TOOLS`], with their input schemas, in the order
/// [`tools`] names them: those that only read as the phone's Ask has them
/// ([`read_tools`]), its own `list_notes` (obf-1224), `read_tally_entries`
/// (obf-1225) and the `list_tags` that points to `find_notes` included;
/// then those only Ask has, such as `read_guide` (obf-1223).
pub fn ask_tools() -> Vec<Value> {
    let read = read_tools();
    let name_of = |t: &Value| {
        t.get("name")
            .and_then(Value::as_str)
            .unwrap_or_default()
            .to_string()
    };
    let mut out: Vec<Value> = tools()
        .into_iter()
        .filter_map(|t| {
            let name = name_of(&t);
            if !ASK_TOOLS.contains(&name.as_str()) {
                return None;
            }
            read.iter()
                .find(|r| name_of(r) == name)
                .cloned()
                .or(Some(t))
        })
        .collect();
    // Those only Ask has, which the AI port does not offer.
    out.extend(
        read.iter()
            .filter(|r| {
                let name = name_of(r);
                ASK_TOOLS.contains(&name.as_str()) && !is_tool(&name)
            })
            .cloned(),
    );
    out
}

/// Whether `name` is a tool of [`tools`].
/// The words of `text`, lowercased, without "note": what a made-up id
/// or a title is compared by (obf-1345).
fn words_of(text: &str) -> Vec<String> {
    text.split(|c: char| !c.is_alphanumeric())
        .filter(|w| !w.is_empty())
        .map(str::to_lowercase)
        .filter(|w| w != "note")
        .collect()
}

/// The arguments of the tool `name` that name a Note, as its schema
/// describes them (obf-1345).
fn note_args(name: &str) -> Vec<String> {
    let names_a_note =
        |d: &str| d.starts_with("The id of the Note") && d != "The id of the Note or Section";
    tools()
        .iter()
        .filter(|t| t.get("name").and_then(Value::as_str) == Some(name))
        .filter_map(|t| {
            t.pointer("/inputSchema/properties")
                .and_then(Value::as_object)
        })
        .flat_map(|properties| {
            properties
                .iter()
                .filter(|(_, p)| {
                    p.get("description")
                        .and_then(Value::as_str)
                        .is_some_and(names_a_note)
                })
                .map(|(key, _)| key.clone())
        })
        .collect()
}

pub fn is_tool(name: &str) -> bool {
    tools()
        .iter()
        .any(|t| t.get("name").and_then(Value::as_str) == Some(name))
}

/// Whether the Ask panel's tool `name` changes the Notes (obf-1346): one
/// of [`ASK_TOOLS`] that neither only reads nor is of the phone's read
/// set ([`READ_TOOLS`]). While the user lets Ask change nothing, it is not
/// offered, and a call of it is refused.
pub fn ask_changes(name: &str) -> bool {
    ASK_TOOLS.contains(&name) && !(reads_only(name) || READ_TOOLS.contains(&name))
}

/// The output of a call refused because there is no tool `name`, as
/// [`Store::ask_tool_in`] says it (obf-1346).
pub fn no_tool(name: &str) -> ToolOutput {
    ToolOutput::failed(&format!("no tool {name}"))
}

/// Whether the tool `name` only reads.
fn reads_only(name: &str) -> bool {
    tools().iter().any(|t| {
        t.get("name").and_then(Value::as_str) == Some(name)
            && t.pointer("/annotations/readOnlyHint") == Some(&Value::Bool(true))
    })
}

fn text_arg<'a>(args: &'a Value, key: &str) -> Result<&'a str> {
    args.get(key)
        .and_then(Value::as_str)
        .ok_or_else(|| Error::Invalid(format!("{key} is missing")))
}

fn optional_text<'a>(args: &'a Value, key: &str) -> Option<&'a str> {
    args.get(key).and_then(Value::as_str)
}

/// The bank detail under `key` of `make_account` and `set_account`
/// (obf-1363): its text, `None` when left out or null.
fn detail_arg(args: &Value, key: &str) -> Result<Option<String>> {
    match args.get(key) {
        None | Some(Value::Null) => Ok(None),
        Some(Value::String(text)) => Ok(Some(text.clone())),
        Some(_) => Err(Error::Invalid(format!("{key} is no text"))),
    }
}

/// A number or null under `key`, which must be given.
fn optional_number(args: &Value, key: &str) -> Result<Option<i64>> {
    match args.get(key) {
        Some(Value::Null) => Ok(None),
        Some(v) => v
            .as_i64()
            .map(Some)
            .ok_or_else(|| Error::Invalid(format!("{key} is no whole number"))),
        None => Err(Error::Invalid(format!("{key} is missing"))),
    }
}

fn schedule_arg(args: &Value) -> Result<Schedule> {
    let start = Day::parse(text_arg(args, "start")?)
        .ok_or_else(|| Error::Invalid("start is no day YYYY-MM-DD".into()))?;
    let times = args
        .get("times")
        .and_then(Value::as_array)
        .ok_or_else(|| Error::Invalid("times is missing".into()))?
        .iter()
        .map(|t| {
            t.as_str()
                .and_then(ClockTime::parse)
                .ok_or_else(|| Error::Invalid(format!("not a time HH:MM: {t}")))
        })
        .collect::<Result<Vec<_>>>()?;
    let rule = match optional_text(args, "rule") {
        Some(rule) => {
            Some(Recurrence::parse(rule).map_err(|e| Error::Invalid(format!("rule: {e}")))?)
        }
        None => None,
    };
    Schedule::new(start, &times, rule)
        .ok_or_else(|| Error::Invalid("that schedule never happens".into()))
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

/// An error when the text of the Note `note` is code (#213): it becomes
/// no other kind, as the editors offer none.
fn refuse_code(notes: &Notes, note: &str) -> Result<()> {
    match notes.by_id(note)? {
        Some(n) if n.text_format == text_format::CODE => Err(Error::Invalid(format!(
            "the text of {note} is code: set_text_format makes it plain first"
        ))),
        _ => Ok(()),
    }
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

/// The title the AI tools give `note`: its name as the app shows it
/// (obf-1364), the first line of [`Note::shown_name`], past the header of
/// an Extracted text block. Without words, the English word the apps
/// show there, as their `wordlessTitle` and `l10n::wordless` pick it by
/// [`Note::wordless`], since the cores name built-in things by their
/// English word (ADR 0079): "Photo", "Voice recording", a file by its name
/// ([`Note::wordless_name`]) or "Attachment" when it has none,
/// "Checklist", "Shopping List", "Login", "Person", "Account", as its
/// card names one without a name (obf-1245, obf-1384), "Tally" and
/// "Session" (obf-1389), and "Plain Note" for a Note that holds nothing
/// (obf-1395). As the Dart core's `_noteTitle`.
fn note_title(note: &Note) -> String {
    let name = note.shown_name();
    if let Some(line) = name.lines().map(str::trim).find(|l| !l.is_empty()) {
        return line.to_string();
    }
    match note.wordless() {
        Wordless::Photo => "Photo".into(),
        Wordless::VoiceRecording => "Voice recording".into(),
        Wordless::File => match note.wordless_name() {
            file if file.is_empty() => "Attachment".into(),
            file => file,
        },
        Wordless::Checklist => "Checklist".into(),
        Wordless::ShoppingList => "Shopping List".into(),
        Wordless::Login => "Login".into(),
        Wordless::Person => "Person".into(),
        Wordless::Account => "Account".into(),
        Wordless::Tally => "Tally".into(),
        Wordless::Session => "Session".into(),
        Wordless::Plain => "Plain Note".into(),
    }
}

/// A Note as the asking tools list it (#267): its id, title
/// ([`note_title`], obf-1364), capture time and where it is filed,
/// without its text.
fn found_json(note: &Note) -> Value {
    json!({
        "captured": dart_iso(note.captured),
        "id": note.id,
        "place": note.place,
        "title": cut_to(&note_title(note), TITLE_CHARS),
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
    if start.saturating_add(EXCERPT_CHARS) < chars.len() {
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

/// The list, the Login, the Person or the Account the Note `note` is by
/// its kind: `checklist`, `shoppingList`, `login`, `person`, `account`,
/// or `None` for none.
fn list_of(store: &Store, note: &str) -> Result<Option<&'static str>> {
    let kind = store.current(note, checklist_keys::KIND)?;
    Ok(
        match parse_list_kind(kind.as_deref()).map(|(list, _)| list) {
            Some(checklist_keys::CHECKLIST) => Some(CHECKLIST),
            Some(shopping_keys::SHOPPING) => Some(SHOPPING_LIST),
            Some(login_keys::LOGIN) => Some(LOGIN),
            Some(person_keys::PERSON) => Some(PERSON),
            Some(account_keys::ACCOUNT) => Some(ACCOUNT),
            _ => None,
        },
    )
}

const PLAIN: &str = "plain";
const CHECKLIST: &str = "checklist";
const SHOPPING_LIST: &str = "shoppingList";
const SESSION: &str = "session";
const LOGIN: &str = "login";
const PERSON: &str = "person";
const ACCOUNT: &str = "account";
const PENDING: &str = "kept once the user accepts it";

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

fn rule_arg(args: &Value) -> Result<Option<TallyRule>> {
    match optional_text(args, "rule") {
        None => Ok(None),
        Some(rule) => TallyRule::parse(rule)
            .map(Some)
            .ok_or_else(|| Error::Invalid(format!("no rule {rule}: sum or max"))),
    }
}

fn picking_arg(args: &Value) -> Result<Option<SessionRule>> {
    match optional_text(args, "picking") {
        None => Ok(None),
        Some(rule) => SessionRule::parse(rule)
            .map(Some)
            .ok_or_else(|| Error::Invalid(format!("no picking rule {rule}"))),
    }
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

/// The reappear time `set_reappear` asks for: `reappear` none, once or
/// after, the last with `count` from 1 to 99 and `unit`.
fn reappear_arg(args: &Value) -> Result<Reappear> {
    match text_arg(args, "reappear")? {
        "none" => Ok(Reappear::Unset),
        "once" => Ok(Reappear::Once),
        "after" => {
            let name = text_arg(args, "unit")?;
            let unit = ReappearUnit::ALL
                .into_iter()
                .find(|u| unit_name(*u) == name)
                .ok_or_else(|| Error::Invalid(format!("no unit {name}")))?;
            let count =
                count_arg(args)?.ok_or_else(|| Error::Invalid("count is missing".into()))?;
            u32::try_from(count)
                .ok()
                .and_then(|count| Reappear::after(count, unit))
                .ok_or_else(|| Error::Invalid(format!("count {count} is not from 1 to 99")))
        }
        other => Err(Error::Invalid(format!("no reappear time {other}"))),
    }
}

fn count_arg(args: &Value) -> Result<Option<i64>> {
    match args.get("count") {
        None => Ok(None),
        Some(v) => v
            .as_i64()
            .map(Some)
            .ok_or_else(|| Error::Invalid("count is no whole number".into())),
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

fn texts_of(map: &std::collections::BTreeMap<String, String>, key: &str) -> Vec<Value> {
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
        // Its Ring's shipped sound, null for the Device's own (obf-1256),
        // and `own` for a sound of one's own, never its hash, name or
        // bytes (obf-1258).
        "sound": if routine.own_sound.is_some() { Some("own") } else { routine.sound.as_deref() },
        "start": schedule.start.to_string(),
        "times": schedule.times.iter().map(ToString::to_string).collect::<Vec<_>>(),
        "trashed": routine.is_trashed(),
    })
}

/// `bytes` decoded and scaled down to `edge` on its longest side, as JPEG.
fn scaled_jpeg(bytes: &[u8], edge: u32) -> Option<Vec<u8>> {
    let image = crate::profile::decode(bytes, PHOTO_READ_MAX)?;
    let small = image.thumbnail(edge, edge).to_rgb8();
    let mut out = Cursor::new(Vec::new());
    image::codecs::jpeg::JpegEncoder::new_with_quality(&mut out, 80)
        .encode_image(&small)
        .ok()?;
    Some(out.into_inner())
}

impl Store {
    /// Answers the call of the tool `name` with `args` for the AI Task
    /// `task`. A change is drafted into the task; one that fails leaves
    /// it as it was, and says why in an output marked as an error. An
    /// error only for a tool there is none of.
    /// `wall` is this computer's clock, for the days of the user's data
    /// and for a Shopping List's struck Lines. It runs as the AI sees the
    /// store ([`Store::for_ai`]): what is Hidden from AI does not exist.
    pub fn ai_tool(
        &self,
        task: &str,
        name: &str,
        args: &Value,
        wall: &WallClock,
    ) -> Result<ToolOutput> {
        self.ai_tool_read(task, name, args, wall, None)
    }

    /// [`Store::ai_tool`]; with the Notes `read` in Ask's question, a
    /// change of a Note not among them does nothing (obf-1345).
    fn ai_tool_read(
        &self,
        task: &str,
        name: &str,
        args: &Value,
        wall: &WallClock,
        read: Option<&[String]>,
    ) -> Result<ToolOutput> {
        if !is_tool(name) {
            return Err(Error::Invalid(format!("no tool {name}")));
        }
        // What is Hidden from AI does not exist for it (#267, ADR 0049).
        let done = self.for_ai(|| {
            if reads_only(name) {
                self.ai_read_as(name, args, wall, true)
            } else {
                // Looked up while drafting: a Note this task captured counts.
                // A Note this task drafted on counts as read.
                let known = read.map(|r| {
                    let drafted = self.pending_set(task).ok().flatten();
                    let mut known = r.to_vec();
                    known.extend(
                        drafted
                            .iter()
                            .flat_map(|s| s.drafts())
                            .map(|d| d.entity.clone()),
                    );
                    known
                });
                self.drafting(task, || {
                    match self.note_ids(name, args, wall, known.as_deref())? {
                        Err(why) => Ok(Err(why)),
                        Ok(args) => self.ai_change(name, &args, wall).map(Ok),
                    }
                })
                .map(|done| match done {
                    Ok(value) => ToolOutput::json(&value),
                    Err(why) => ToolOutput::failed(&why),
                })
            }
        });
        Ok(done.unwrap_or_else(|e| ToolOutput::failed(&e.to_string())))
    }

    /// Answers the call of the Ask panel's tool `name` ([`ASK_TOOLS`])
    /// with `args` (#267, ADR 0051), as the AI sees the store. A tool that
    /// reads runs in no AI Task; the first change opens the AI Task
    /// ([`Store::open_ai_task`]) into `task`, where it and every later one
    /// are drafted as [`Store::ai_tool`] drafts them. A tool the panel does
    /// not offer, or one that fails, says why in an output marked as an
    /// error. `read_guide` and `read_compendium` read the English guide
    /// ([`Store::ask_tool_in`]).
    pub fn ask_tool(
        &self,
        name: &str,
        args: &Value,
        wall: &WallClock,
        task: &mut Option<String>,
    ) -> Result<ToolOutput> {
        self.ask_tool_in(name, args, wall, task, "en")
    }

    /// [`Store::ask_tool`], `read_guide` and `read_compendium` reading the
    /// guide in `language`, the app's, English where the guide has none
    /// (obf-1223, obf-1336). A tool of
    /// the phone's read set opens no AI Task, also one the AI port has
    /// not.
    pub fn ask_tool_in(
        &self,
        name: &str,
        args: &Value,
        wall: &WallClock,
        task: &mut Option<String>,
        language: &str,
    ) -> Result<ToolOutput> {
        self.ask_tool_read(name, args, wall, task, language, None)
    }

    /// [`Store::ask_tool_in`]; with the Notes `read` in the question, a
    /// change of a Note not among them does nothing (obf-1345).
    pub(crate) fn ask_tool_read(
        &self,
        name: &str,
        args: &Value,
        wall: &WallClock,
        task: &mut Option<String>,
        language: &str,
        read: Option<&[String]>,
    ) -> Result<ToolOutput> {
        if !ASK_TOOLS.contains(&name) {
            return Ok(no_tool(name));
        }
        if reads_only(name) || READ_TOOLS.contains(&name) {
            let done = self.for_ai(|| self.ask_read(name, args, wall, language));
            return Ok(done.unwrap_or_else(|e| ToolOutput::failed(&e.to_string())));
        }
        let id = match task {
            // One decided meanwhile is gone (ADR 0095).
            Some(id) if self.ai_task()?.as_ref() == Some(id) => id.clone(),
            _ => {
                let id = self.open_ai_task()?;
                *task = Some(id.clone());
                id
            }
        };
        let drafts = || -> Result<Vec<String>> {
            Ok(self
                .pending_set(&id)?
                .iter()
                .flat_map(|set| set.drafts())
                .map(|d| d.entity.clone())
                .collect())
        };
        let waited = drafts()?.len();
        let output = self.ai_tool_read(&id, name, args, wall, read)?;
        // Which drafts are this call's, for the chat (obf-1418).
        let made: Vec<String> = drafts()?.into_iter().skip(waited).collect();
        self.note_ask_call(&made)?;
        Ok(output)
    }

    /// `args` of the change tool `name` with each argument that names a
    /// Note by its schema holding a Note's id (obf-1345). A model that
    /// gives a Note's title, or its words, instead gets the one Note
    /// whose title holds all those words, or without one, in Ask's
    /// question, the one Note `find_notes` finds for them; with none or
    /// several, why the tool does nothing, with the Notes `find_notes`
    /// finds for them. An id of a Note's form (`note:…`) is never a title.
    /// With the Notes `read` in Ask's question (and those its AI Task
    /// drafted on), one not among them is not changed: the model is told
    /// to read it first.
    fn note_ids(
        &self,
        name: &str,
        args: &Value,
        wall: &WallClock,
        read: Option<&[String]>,
    ) -> Result<std::result::Result<Value, String>> {
        let notes = Notes::new(self);
        let mut resolved = args.clone();
        let unread = |id: &str| {
            read.filter(|r| !r.iter().any(|n| n == id)).map(|_| {
                let call = json!({"id": id});
                format!("not read yet: {id}; call read_note {call} first, then call {name} again by what it holds")
            })
        };
        for key in note_args(name) {
            let Some(id) = args.get(&key).and_then(Value::as_str) else {
                continue;
            };
            if notes.by_id(id)?.is_some() {
                if let Some(why) = unread(id) {
                    return Ok(Err(why));
                }
                continue;
            }
            // An id of a Note's form names that Note, never a title.
            let words = if id.starts_with("note:") {
                Vec::new()
            } else {
                words_of(id)
            };
            if words.is_empty() {
                return Ok(Err(format!("not a Note: {id}; find_notes finds its id")));
            }
            let search = json!({"words": words});
            let found = self.ai_read_as("find_notes", &search, wall, true)?;
            let text: String = found
                .content
                .iter()
                .filter_map(|c| match c {
                    ToolContent::Text(t) => Some(t.as_str()),
                    ToolContent::Jpeg(_) => None,
                })
                .collect();
            let shown = serde_json::from_str::<Value>(&text).unwrap_or(Value::Null);
            let listed = shown.get("notes").and_then(Value::as_array);
            let titled: Vec<&str> = listed
                .into_iter()
                .flatten()
                .filter(|n| {
                    let title =
                        words_of(n.get("title").and_then(Value::as_str).unwrap_or_default());
                    words.iter().all(|w| title.contains(w))
                })
                .filter_map(|n| n.get("id").and_then(Value::as_str))
                .collect();
            // Else, in Ask's question only, where the Note must be read
            // before it changes, the one Note find_notes finds at all.
            let only: Vec<&str> = match (read, listed.map(Vec::as_slice)) {
                (Some(_), Some([n])) => n.get("id").and_then(Value::as_str).into_iter().collect(),
                _ => Vec::new(),
            };
            let titled = if titled.is_empty() { only } else { titled };
            if let ([one], Some(all)) = (titled.as_slice(), resolved.as_object_mut()) {
                if let Some(why) = unread(one) {
                    return Ok(Err(why));
                }
                all.insert(key, json!(one));
                continue;
            }
            if listed.is_some_and(|l| !l.is_empty()) {
                return Ok(Err(format!(
                    "not a Note: {id}; find_notes {search} found these, give one of their ids: {text}"
                )));
            }
            return Ok(Err(format!("not a Note: {id}; find_notes finds its id")));
        }
        Ok(Ok(resolved))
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
    /// pool, count and picking rule, and while this person paused it,
    /// when it comes back on `wall` (obf-1378).
    fn routine_value(&self, routine: &Routine, wall: &WallClock) -> Result<Value> {
        let mut out = routine_json(routine);
        let routines = Routines::new(self);
        // The user's own Heads-ups (obf-1046), as they ring here.
        let heads_ups = routines.heads_ups(&routine.id)?;
        // Their own pause, only while it holds: read, never set (ADR 0091).
        let pause = routines.pauses()?.holding(routine, self.now(), wall);
        if let Some(all) = out.as_object_mut() {
            all.insert("headsUpMinutes".into(), json!(heads_ups));
            if let Some(pause) = pause {
                all.insert("paused".into(), json!(true));
                if let Some(day) = pause.back_on {
                    all.insert("backOn".into(), json!(day.to_string()));
                }
            }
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

    fn routines_value(&self, routines: &[Routine], wall: &WallClock) -> Result<Value> {
        Ok(Value::Array(
            routines
                .iter()
                .map(|r| self.routine_value(r, wall))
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

    /// A tool that only reads, as Ask has it: never a Login's secrets.
    fn ai_read(&self, name: &str, args: &Value, wall: &WallClock) -> Result<ToolOutput> {
        self.ai_read_as(name, args, wall, false)
    }

    /// A tool that only reads; `port` for the AI port's own, where
    /// `read_note` hands out a Login's password and one-time code when
    /// asked with `secrets` (obf-1260). Ask never does: its model may be
    /// a provider's.
    fn ai_read_as(
        &self,
        name: &str,
        args: &Value,
        wall: &WallClock,
        port: bool,
    ) -> Result<ToolOutput> {
        let notes = Notes::new(self);
        Ok(match name {
            "list_notes" => {
                let place = optional_text(args, "place");
                let found = match (optional_text(args, "search"), optional_text(args, "which")) {
                    // A Transaction's bank details only while the person
                    // lets the AI read them (obf-1362, ADR 0090).
                    (Some(query), _) => Search::new(self)
                        .reading_bank_details(AccountStatements::new(self).ai_reads_details()?)
                        .notes(query, place)?,
                    (None, Some("trash")) => notes.trashed()?,
                    (None, Some("unsorted")) => notes.unsorted()?,
                    (None, _) => match place {
                        Some(place) => notes.inside(place)?,
                        None => notes.all()?,
                    },
                };
                let kinds = self.kinds()?;
                let mut out = Vec::new();
                for note in &found {
                    out.push(note_summary(note, &self.kind_of(&kinds, note)?));
                }
                ToolOutput::json(&Value::Array(out))
            }
            "read_transactions" => ToolOutput::json(&self.transactions_json(args)?),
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
                let routines = self.routines_value(&Routines::new(self).of_note(id)?, wall)?;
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
                    // it holds its secrets (obf-1195, ADR 0064); the
                    // password and the one-time code only on the AI port
                    // asked with secrets (obf-1260), a passkey never.
                    let login = match kind.kind {
                        LOGIN => Logins::new(self).by_note(id)?,
                        _ => None,
                    };
                    let secrets = port && args.get("secrets") == Some(&Value::Bool(true));
                    all.insert(
                        "login".into(),
                        match login {
                            Some(login) => {
                                let mut shown = json!({
                                    "addresses": login.addresses,
                                    "hasOneTimeCode": login.one_time_code.is_some(),
                                    "hasPasskey": !login.passkeys.is_empty(),
                                    "hasPassword": login.password.is_some(),
                                    "username": login.username,
                                });
                                if let (true, Some(values)) = (secrets, shown.as_object_mut()) {
                                    values.insert("oneTimeCode".into(), json!(login.one_time_code));
                                    values.insert("password".into(), json!(login.password));
                                }
                                shown
                            }
                            None => Value::Null,
                        },
                    );
                    all.insert("mayChange".into(), json!(self.may_change(id)?));
                    all.insert(
                        "photoTexts".into(),
                        json!(texts_of(&note.photo_texts, "photo")),
                    );
                    all.insert("photos".into(), json!(note.photos));
                    // Its parts in the order it shows them (obf-1238), as
                    // the AI sees the Notes.
                    let parts: Vec<String> = Relations::new(self)
                        .parts_of(id, &HashSet::new())?
                        .into_iter()
                        .map(|r| r.other.id)
                        .collect();
                    all.insert("parts".into(), json!(parts));
                    // A Person's fields (obf-1241, ADR 0075), its picture
                    // only as whether it has one.
                    let person = match kind.kind {
                        PERSON => PersonNotes::new(self).by_note(id)?,
                        _ => None,
                    };
                    all.insert(
                        "person".into(),
                        person.as_ref().map_or(Value::Null, person_json),
                    );
                    // An Account's currency, balance and how many
                    // Transactions it holds (obf-1245, ADR 0078);
                    // read_transactions reads them. Its IBAN, BIC, holder
                    // and whether it is the user's own, as a Person's
                    // phone numbers are read, not behind "AI reads the
                    // bank details" (obf-1363, ADR 0092).
                    let accounts = AccountNotes::new(self);
                    let account = match kind.kind {
                        ACCOUNT => accounts.by_note(id)?,
                        _ => None,
                    };
                    let account = match account {
                        Some(account) => {
                            let currency = account.currency.as_deref();
                            // Its payment card (obf-1379, ADR 0093): the
                            // last four digits of its number, never the
                            // whole number nor the code, not even with
                            // secrets; the clock read only for an expiry.
                            let card = match &account.card {
                                Some(card) => json!({
                                    "expired": card
                                        .expiry
                                        .as_ref()
                                        .map(|_| card.is_expired(Day::today(self.now(), wall))),
                                    "expiry": card.expiry,
                                    "hasCode": card.code.is_some(),
                                    "last4": card.last_four(),
                                    "luhnValid": card.number.as_ref().map(|_| card.luhn_valid()),
                                    "nameOnCard": card.name_on_card,
                                }),
                                None => Value::Null,
                            };
                            json!({
                                "balance": account_notes::format_amount(
                                    accounts.balance(id)?,
                                    currency,
                                    ".",
                                ),
                                "bic": account.bic,
                                "card": card,
                                "currency": currency,
                                "holder": account.holder,
                                "iban": account.iban,
                                "ibanValid": account.iban.as_ref().map(|_| account.iban_valid()),
                                "mine": account.is_mine,
                                "transactions": accounts.transactions(id)?.len(),
                            })
                        }
                        None => Value::Null,
                    };
                    all.insert("account".into(), account);
                    // Its Relations both ways (obf-1237), as the AI sees
                    // the Notes: one to a Note Hidden from AI is none.
                    let relations: Vec<Value> = Relations::new(self)
                        .of(id, &HashSet::new())?
                        .iter()
                        .map(|r| {
                            json!({
                                "holds": r.outgoing,
                                "id": r.relation.id,
                                "kind": r.relation.kind,
                                "note": r.relation.note,
                                "other": r.other.id,
                                "title": found_json(&r.other).get("title").cloned().unwrap_or(Value::Null),
                            })
                        })
                        .collect();
                    all.insert("relations".into(), Value::Array(relations));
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
            "read_photo" => {
                let id = text_arg(args, "note")?;
                let hash = text_arg(args, "photo")?;
                let held = notes
                    .by_id(id)?
                    .is_some_and(|n| n.photos.iter().any(|p| p == hash))
                    || notes
                        .sections(id)?
                        .iter()
                        .any(|s| s.photos.iter().any(|p| p == hash));
                if !held {
                    return Err(Error::Invalid(format!("no photo {hash} on {id}")));
                }
                let edge = args
                    .get("size")
                    .and_then(Value::as_u64)
                    .map_or(PHOTO_EDGE, |s| u32::try_from(s).unwrap_or(PHOTO_EDGE_MAX))
                    .clamp(64, PHOTO_EDGE_MAX);
                let bytes = self
                    .photo(hash)
                    .ok_or_else(|| Error::Invalid(format!("the photo {hash} is not here")))?;
                let jpeg = scaled_jpeg(&bytes, edge)
                    .ok_or_else(|| Error::Invalid(format!("the photo {hash} cannot be read")))?;
                ToolOutput {
                    content: vec![ToolContent::Jpeg(jpeg)],
                    is_error: false,
                }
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
            // The person's list with the English words (obf-1246, ADR
            // 0079), from the log alone, as the stars are; never the
            // payee rules.
            "read_categories" => {
                let categories = AccountCategories::new(self);
                let english = ShownWords::new();
                let list = categories.categories()?;
                let out: Vec<Value> = list
                    .iter()
                    .map(|c| {
                        json!({
                            "name": account_categories::name_in(&list, &c.value, &english),
                            "value": c.value,
                        })
                    })
                    .collect();
                ToolOutput::json(&Value::Array(out))
            }
            // An Account's import columns (obf-1247, ADR 0080), from the
            // log alone, as the categories are; an Account Hidden from AI
            // is none.
            "read_import_columns" => {
                let note = text_arg(args, "note")?;
                if AccountNotes::new(self).by_note(note)?.is_none() {
                    return Err(Error::Invalid(format!("not an Account: {note}")));
                }
                let columns = AccountStatements::new(self).import_columns(note)?;
                ToolOutput::json(&columns.as_ref().map_or(Value::Null, columns_json))
            }
            "list_favourites" => {
                // As the place Favourites lists them; what is Hidden from
                // AI does not exist here, and the desktop has no Area
                // Locks.
                let starred = self.favourites(&HashSet::new())?;
                let place = |id: &str, name: &str| json!({"id": id, "name": name});
                ToolOutput::json(&json!({
                    "areas": starred.areas.iter().map(|a| place(&a.id, &a.name)).collect::<Vec<_>>(),
                    "notes": starred.notes.iter().map(found_json).collect::<Vec<_>>(),
                    "topics": starred
                        .topics
                        .iter()
                        .map(|t| json!({"area": t.area_id, "id": t.id, "name": t.name}))
                        .collect::<Vec<_>>(),
                }))
            }
            "list_code_languages" => {
                let all: Vec<Value> = PersonSettings::new(self)
                    .grammars()?
                    .all
                    .iter()
                    .map(|g| {
                        json!({
                            "fenceNames": g.file_extensions,
                            "name": g.name,
                            "scope": g.scope,
                        })
                    })
                    .collect();
                ToolOutput::json(&Value::Array(all))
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
                // A Transaction's bank details only while the person lets
                // the AI read them (obf-1362, ADR 0090).
                let search = Search::new(self)
                    .reading_bank_details(AccountStatements::new(self).ai_reads_details()?);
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
                ToolOutput::json(&self.routines_value(&found, wall)?)
            }
            "read_settings" => {
                let settings = DeviceSettings::new(self);
                let quiet = settings.quiet_hours()?;
                let shows = |control| settings.quick_note_shows(control);
                ToolOutput::json(&json!({
                    "agendaHidesChecked": settings.agenda_hides_checked()?,
                    "groomingSections": settings
                        .grooming_sections()?
                        .into_iter()
                        .collect::<std::collections::BTreeSet<_>>()
                        .into_iter()
                        .map(|section| section.name())
                        .collect::<Vec<_>>(),
                    "dateStyle": match PersonSettings::new(self).date_style()? {
                        crate::DateStyle::Region => "region",
                        style => style.wire(),
                    },
                    "features": if PersonSettings::new(self).advanced()? {
                        "advanced"
                    } else {
                        "simple"
                    },
                    "aiOn": self.ai_on()?,
                    "aiReach": self.ai_reach()?.name(),
                    "aiKeepsOpen": self.ai_keeps_open()?,
                    "alertsOn": settings.alerts_on()?,
                    "askThinks": self.ask_thinks()?,
                    "askModel": match self.ask_provider()?.model.trim() {
                        "" => Value::Null,
                        model => json!(model),
                    },
                    "askModelsRemoved": self.ask_models_removed()?,
                    "allDayFrom": settings.all_day_from()?.to_string(),
                    "fatFingers": settings.fat_fingers()?,
                    "pictograms": settings.pictograms()?,
                    "textSize": settings.text_size()?.name(),
                    "tipsOn": settings.tips_on()?,
                    "recordingPauseSeconds": settings.recording_pause_seconds()?,
                    "nudgeRepeatMinutes": settings.nudge_repeat()?.num_minutes(),
                    "quickNote": {
                        "fileInto": shows(QuickNoteControl::FileInto)?,
                        "formatBar": shows(QuickNoteControl::FormatBar)?,
                        "importance": shows(QuickNoteControl::Importance)?,
                        "nudgeButtons": settings.quick_note_nudge_buttons_on()?,
                        "schedule": shows(QuickNoteControl::Schedule)?,
                        "shopping": shows(QuickNoteControl::Shopping)?,
                    },
                    "quietHours": {
                        "from": quiet.start.to_string(),
                        "on": settings.quiet_hours_on()?,
                        "until": quiet.end.to_string(),
                    },
                    "renagMinutes": settings.renag_interval()?.num_minutes(),
                    "theme": settings.theme()?.name(),
                    "trashesDoneReminder": PersonSettings::new(self).trashes_done_reminder()?,
                    // The person's own grammars, by name and scope only
                    // (obf-1037): their files are added in the apps.
                    "grammars": PersonSettings::new(self)
                        .grammars()?
                        .added
                        .iter()
                        .map(|g| json!({"name": g.name, "scope": g.scope}))
                        .collect::<Vec<_>>(),
                    // Read only, as every setting (ADR 0026, obf-1044).
                    "quietDayUntil": PersonSettings::new(self).quiet_until(wall)?.map(dart_iso),
                }))
            }
            // The mailbox (obf-1323, ADR 0089), from the log alone, as the
            // categories are; never its password.
            "read_mailbox" => {
                let setup = crate::mail::Mail::new(self).setup()?;
                ToolOutput::json(&match setup {
                    None => Value::Null,
                    Some(setup) => json!({
                        "area": (!self.ai_hides(&setup.area)?).then_some(&setup.area),
                        "hasPassword": setup.has_password(),
                        "host": setup.host,
                        "port": setup.port,
                        "username": setup.username,
                    }),
                })
            }
            other => ToolOutput::json(&self.ai_read_data(other, args, wall)?),
        })
    }

    /// The Transactions of the Account asked for (obf-1245, ADR 0078), as
    /// Ask and the AI port read them alike, as the Dart core's
    /// `_transactions`: everyone's, narrowed to the days of `from` and
    /// `until`, newest first, the latest [`TRANSACTIONS_MAX`] of them,
    /// with how many there are, the Account's currency and balance, and
    /// the months of the range reckoned here. Each category by the name
    /// shown, a built-in one by its English word (obf-1246, ADR 0079);
    /// none for none and for "Transfer". With `search`, only those holding
    /// every word of it ([`AccountNotes::transactions_matching`]), each
    /// category by its English word as handed out, the details searched
    /// only while the AI may read them; the months then reckon only those
    /// (obf-1362).
    fn transactions_json(&self, args: &Value) -> Result<Value> {
        let range = Range::of(args)?;
        let note = text_arg(args, "note")?;
        let accounts = AccountNotes::new(self);
        let account = accounts
            .by_note(note)?
            .ok_or_else(|| Error::Invalid(format!("not an Account: {note}")))?;
        let currency = account.currency.as_deref();
        let amount = |minor: i64| account_notes::format_amount(minor, currency, ".");
        // Each with its details while the user lets the AI read them, and
        // with `search` only those holding every word of it, the details
        // searched only then (obf-1362, ADR 0090).
        let details = AccountStatements::new(self).ai_reads_details()?;
        let english = ShownWords::new();
        let search = optional_text(args, "search").unwrap_or_default();
        let found: Vec<_> = accounts
            .transactions_matching(note, search, &english, details)?
            .into_iter()
            .filter(|t| range.holds(t.date))
            .collect();
        let transfer = account_keys::TRANSFER_CATEGORY;
        let list = AccountCategories::new(self).categories()?;
        let named = |category: Option<&str>| match category {
            None | Some("") => None,
            Some(c) if c == transfer => None,
            Some(c) => Some(account_categories::name_in(&list, c, &english)),
        };
        let months: Vec<Value> = account_notes::months_of(&found)
            .into_iter()
            .map(|m| {
                let categories: Vec<Value> = m
                    .categories
                    .iter()
                    .map(|(category, sum)| {
                        json!({
                            "category": named(Some(category)),
                            "sum": amount(*sum),
                            "transfer": category == transfer,
                        })
                    })
                    .collect();
                json!({
                    "categories": categories,
                    "income": amount(m.income),
                    "month": m.month,
                    "spending": amount(m.spending),
                })
            })
            .collect();
        let transactions: Vec<Value> = found
            .iter()
            .take(TRANSACTIONS_MAX)
            .map(|t| {
                let mut out = json!({
                    "amount": amount(t.amount),
                    "category": named(t.category.as_deref()),
                    "date": t.date.to_string(),
                    "id": t.id,
                    "payee": t.payee,
                    "text": t.text,
                    "transfer": t.is_transfer(),
                });
                if details && let Some(map) = out.as_object_mut() {
                    let pairs: Vec<Value> = t
                        .details
                        .iter()
                        .map(|(name, value)| json!({"name": name, "value": value}))
                        .collect();
                    map.insert("details".into(), Value::Array(pairs));
                }
                out
            })
            .collect();
        Ok(json!({
            "balance": amount(accounts.balance(note)?),
            "currency": currency,
            "found": found.len(),
            "months": months,
            "transactions": transactions,
        }))
    }

    /// The user's own data, each with its date, narrowed to the days of
    /// `from` and `until`: read only.
    fn ai_read_data(&self, name: &str, args: &Value, wall: &WallClock) -> Result<Value> {
        let range = Range::of(args)?;
        let day = |at: DateTime<Utc>| Day::today(at, wall);
        let mut found: Vec<(DateTime<Utc>, Value)> = Vec::new();
        match name {
            "read_tally_entries" => {
                let note = text_arg(args, "note")?;
                let tallies = Tallies::new(self);
                let tally = tallies
                    .by_note(note)?
                    .ok_or_else(|| Error::Invalid(format!("not a Tally: {note}")))?;
                for entry in tallies.entries(note, &PersonFilter::default())? {
                    if !range.holds(day(entry.at)) {
                        continue;
                    }
                    let shown = |base: f64, unit: &str| {
                        tally_units::from_base(base, unit, UnitSystem::Metric)
                    };
                    let values: Vec<Value> = tally
                        .fields
                        .iter()
                        .filter_map(|f| {
                            let base = tally.counted(&entry, &f.id)?;
                            Some(json!({
                                "field": f.id,
                                "name": f.name,
                                "unit": f.unit,
                                "value": shown(base, &f.unit),
                            }))
                        })
                        .collect();
                    let sets: Vec<Value> = tally
                        .sets_of(&entry)
                        .iter()
                        .map(|set| {
                            let row: serde_json::Map<String, Value> = tally
                                .fields
                                .iter()
                                .filter_map(|f| {
                                    let base = *set.get(&f.id)?;
                                    Some((f.id.clone(), json!(shown(base, &f.unit))))
                                })
                                .collect();
                            Value::Object(row)
                        })
                        .collect();
                    let value = json!({
                        "at": dart_iso(entry.at),
                        "day": day(entry.at).to_string(),
                        "id": entry.id,
                        "line": entry.line,
                        "sets": sets,
                        "values": values,
                    });
                    found.push((entry.at, value));
                }
            }
            "read_ticks" => {
                let note = text_arg(args, "note")?;
                let lines: Vec<(String, String)> = match list_of(self, note)? {
                    Some(CHECKLIST) => Checklists::new(self)
                        .by_note(note)?
                        .map(|l| l.lines.into_iter().map(|l| (l.id, l.text)).collect())
                        .unwrap_or_default(),
                    Some(_) => ShoppingLists::new(self)
                        .by_note(note, wall)?
                        .map(|l| {
                            l.lines
                                .iter()
                                .chain(l.gone())
                                .map(|l| (l.id.clone(), l.text.clone()))
                                .collect()
                        })
                        .unwrap_or_default(),
                    None => Vec::new(),
                };
                for (line, text) in &lines {
                    for e in self.history(line)? {
                        let at = e.value.as_deref().and_then(|v| parse_time(v).ok());
                        let Some(at) = at.filter(|_| e.field == checklist_keys::CHECKED) else {
                            continue;
                        };
                        if range.holds(day(at)) {
                            let value = json!({"at": dart_iso(at), "day": day(at).to_string(), "line": line, "text": text});
                            found.push((at, value));
                        }
                    }
                }
                for routine in Routines::new(self).of_note(note)? {
                    let checks = LineChecks::of(self, &routine.id)?;
                    for (key, by_line) in &checks.by_occurrence {
                        for (line, e) in by_line {
                            let Some(at) = e.value.as_deref().and_then(|v| parse_time(v).ok())
                            else {
                                continue;
                            };
                            if !range.holds(day(at)) {
                                continue;
                            }
                            let text = lines.iter().find(|(id, _)| id == line).map(|(_, t)| t);
                            let value = json!({
                                "at": dart_iso(at),
                                "day": day(at).to_string(),
                                "line": line,
                                "occurrence": key,
                                "routine": routine.id,
                                "text": text,
                            });
                            found.push((at, value));
                        }
                    }
                }
                let mut texts = vec![note.to_string()];
                texts.extend(Notes::new(self).sections(note)?.into_iter().map(|s| s.id));
                let boxes = Boxes::new(self);
                for entity in &texts {
                    for shown in boxes.of(entity)? {
                        for tick in boxes.history(entity, &shown.id)? {
                            if !range.holds(day(tick.at)) {
                                continue;
                            }
                            let value = json!({
                                "at": dart_iso(tick.at),
                                "box": shown.id,
                                "day": day(tick.at).to_string(),
                                "in": entity,
                                "state": tick.state.name(),
                            });
                            found.push((tick.at, value));
                        }
                    }
                }
            }
            "read_check_offs" => {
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
            }
            "read_skips" => {
                let routines = Routines::new(self);
                let all = match (optional_text(args, "routine"), optional_text(args, "note")) {
                    (Some(id), _) => routines.by_id(id)?.into_iter().collect(),
                    (None, Some(note)) => routines.of_note(note)?,
                    (None, None) => routines.all()?,
                };
                for routine in all {
                    for (key, at) in &routine.skipped {
                        let Some(occurrence) = Occurrence::parse(key) else {
                            continue;
                        };
                        // Done wins over a skip (ADR 0006).
                        if !range.holds(occurrence.day) || routine.done_at(&occurrence).is_some() {
                            continue;
                        }
                        let tomorrow = Occurrence::new(occurrence.day.add_days(1), occurrence.time);
                        let value = json!({
                            "at": dart_iso(*at),
                            "day": occurrence.day.to_string(),
                            "note": routine.note_id,
                            "occurrence": key,
                            "routine": routine.id,
                            "tomorrow": routine.is_moved(&tomorrow).then(|| tomorrow.key()),
                        });
                        found.push((*at, value));
                    }
                }
            }
            "read_eaten_frogs" => {
                let frogs = Frogs::new(self);
                for frog in frogs.done()? {
                    let Some(at) = frog.done.filter(|at| range.holds(day(*at))) else {
                        continue;
                    };
                    let note = frogs.note(&frog)?;
                    let value = json!({
                        "at": dart_iso(at),
                        "day": day(at).to_string(),
                        "id": frog.id,
                        "note": note.as_ref().map(|n| n.id.clone()),
                        "text": note.map(|n| n.text),
                    });
                    found.push((at, value));
                }
            }
            "read_note_history" => {
                let note = text_arg(args, "note")?;
                if Notes::new(self).by_id(note)?.is_none() {
                    return Err(Error::Invalid(format!("not a Note: {note}")));
                }
                // An Area, Topic or Note Hidden from AI it was filed in
                // or merged into reads as none (#267).
                let seen = |value: Option<String>| -> Result<Option<String>> {
                    match value {
                        Some(v) if self.ai_hides(&v)? => Ok(None),
                        other => Ok(other),
                    }
                };
                for c in NoteHistory::new(self).of(note)? {
                    if !range.holds(day(c.at)) || self.ai_hides(&c.entity)? {
                        continue;
                    }
                    let value = json!({
                        "after": seen(c.after)?,
                        "at": dart_iso(c.at),
                        "before": seen(c.before)?,
                        "by": c.by.as_ref().map(|p| p.name.clone()),
                        "change": c.kind.name(),
                        "day": day(c.at).to_string(),
                        "in": c.entity,
                    });
                    found.push((c.at, value));
                }
            }
            "read_session_picks" => {
                let id = text_arg(args, "id")?;
                let session = Sessions::new(self)
                    .by_id(id)?
                    .ok_or_else(|| Error::Invalid(format!("not a Session: {id}")))?;
                let marks = SessionMarks::of(self, id)?;
                let mut picked: Vec<(String, Value)> = Vec::new();
                for (key, picks) in &marks.picks {
                    let Some(occurrence) = Occurrence::parse(key) else {
                        continue;
                    };
                    if !range.holds(occurrence.day) {
                        continue;
                    }
                    let mut tallies = Vec::new();
                    for note in picks {
                        // A pick of a Tally Hidden from AI is not there.
                        if self.ai_hides(note)? {
                            continue;
                        }
                        let entries: Vec<Value> = marks
                            .entries_for(self, key, note)?
                            .iter()
                            .map(|e| json!({"at": dart_iso(e.at), "id": e.id}))
                            .collect();
                        tallies.push(json!({"entries": entries, "note": note}));
                    }
                    let value = json!({
                        "checkedOff": session.routine.done.get(key).map(|at| dart_iso(*at)),
                        "day": occurrence.day.to_string(),
                        "occurrence": key,
                        "picks": tallies,
                    });
                    picked.push((key.clone(), value));
                }
                picked.sort_by(|a, b| b.0.cmp(&a.0));
                return Ok(Value::Array(picked.into_iter().map(|(_, v)| v).collect()));
            }
            _ => return Err(Error::Invalid(format!("no tool {name}"))),
        }
        Ok(newest_first(found))
    }

    /// One change, inside [`Store::drafting`]; what it made, by id.
    fn ai_change(&self, name: &str, args: &Value, wall: &WallClock) -> Result<Value> {
        let notes = Notes::new(self);
        let places = Places::new(self);
        let routines = Routines::new(self);
        let id = || text_arg(args, "id");
        let made = match name {
            "capture_note" => {
                // Formatted unless plain is asked for (obf-1227), so the
                // links an AI Task writes work; never code.
                let format = match args.get("textFormat") {
                    None | Some(Value::Null) => text_format::MARKDOWN,
                    Some(Value::String(f)) if f == text_format::PLAIN => text_format::PLAIN,
                    Some(Value::String(f)) if f == text_format::MARKDOWN => text_format::MARKDOWN,
                    Some(other) => {
                        return Err(Error::Invalid(format!("no text format {other}")));
                    }
                };
                notes
                    .capture_as(
                        text_arg(args, "text")?,
                        format,
                        optional_text(args, "place"),
                        None,
                    )?
                    .id
            }
            "edit_note" => {
                notes.edit(id()?, text_arg(args, "text")?)?;
                id()?.to_string()
            }
            "amend_note" => notes.amend(id()?, text_arg(args, "text")?)?.id,
            "edit_section" => {
                notes.edit_section(id()?, text_arg(args, "text")?)?;
                id()?.to_string()
            }
            "file_note" => {
                notes.file(id()?, text_arg(args, "place")?)?;
                id()?.to_string()
            }
            "merge_notes" => {
                // A Login never merges (obf-1216): its secrets would go
                // into another Note's Section.
                let into = text_arg(args, "into")?;
                for note in [id()?, into] {
                    if Logins::new(self).is_login(note)? {
                        return Err(Error::Invalid(format!("a Login does not merge: {note}")));
                    }
                }
                // Only Notes of a kind that fits merge (obf-1236), as in
                // the app: said by their kinds here, the rest as
                // `merge` refuses it.
                let kinds = self.kinds()?;
                let mut named = Vec::new();
                for note in [id()?, into] {
                    if let Some(note) = notes.by_id(note)? {
                        named.push(self.kind_of(&kinds, &note)?.kind);
                    }
                }
                // A plain Note into a list too (obf-1350), and a list into
                // the other (obf-1351).
                let lists = [CHECKLIST, SHOPPING_LIST];
                if let [from, to] = named[..]
                    && !(from == to && from == PLAIN)
                    && !([PLAIN, CHECKLIST, SHOPPING_LIST].contains(&from) && lists.contains(&to))
                {
                    return Err(Error::Invalid(format!(
                        "a {from} Note does not merge into a {to} Note: a plain Note merges \
                         into a plain Note, a checklist or a shoppingList, a checklist or a \
                         shoppingList into a checklist or a shoppingList; a tally and a \
                         session never merge"
                    )));
                }
                notes.merge(id()?, into)?;
                id()?.to_string()
            }
            "set_importance" => {
                let importance = match text_arg(args, "importance")? {
                    "unimportant" => Importance::Unimportant,
                    "normal" => Importance::Normal,
                    "important" => Importance::Important,
                    other => return Err(Error::Invalid(format!("no Importance {other}"))),
                };
                notes.set_importance(id()?, importance)?;
                id()?.to_string()
            }
            "set_text_format" => {
                let format = text_arg(args, "format")?;
                let format = text_format::KNOWN
                    .into_iter()
                    .find(|f| *f == format)
                    .ok_or_else(|| Error::Invalid(format!("no text format {format}")))?;
                let note = notes
                    .by_id(id()?)?
                    .ok_or_else(|| Error::Invalid(format!("not a Note: {}", id().unwrap_or(""))))?;
                // As the editor's badge: a plain Note's text only (#213).
                if self.kind_of(&self.kinds()?, &note)?.kind != "plain" {
                    return Err(Error::Invalid(format!("not a plain Note: {}", note.id)));
                }
                notes.set_format(&note.id, format)?;
                note.id
            }
            "set_code_language" => {
                let language = text_arg(args, "language")?;
                let note = notes
                    .by_id(id()?)?
                    .ok_or_else(|| Error::Invalid(format!("not a Note: {}", id().unwrap_or(""))))?;
                // As the badge: a Code text only, and a grammar known here.
                if note.text_format != text_format::CODE {
                    return Err(Error::Invalid(format!(
                        "the text of {} is not code: set_text_format makes it code first",
                        note.id
                    )));
                }
                if !language.is_empty()
                    && PersonSettings::new(self)
                        .grammars()?
                        .by_scope(Some(language))
                        .is_none()
                {
                    return Err(Error::Invalid(format!(
                        "no code language {language}: list_code_languages names them"
                    )));
                }
                notes.set_code_language(&note.id, Some(language))?;
                note.id
            }
            "remove_captured" => {
                let detail = text_arg(args, "detail")?;
                let detail = CapturedDetail::parse(detail)
                    .ok_or_else(|| Error::Invalid(format!("no captured detail {detail}")))?;
                notes.remove_captured(id()?, detail)?;
                id()?.to_string()
            }
            "trash_note" => {
                routines.trash_note(id()?)?;
                id()?.to_string()
            }
            "restore_note" => {
                routines.restore_note(id()?)?;
                id()?.to_string()
            }
            "add_area" => places.add_area(text_arg(args, "name")?)?.id,
            "add_topic" => {
                places
                    .add_topic(text_arg(args, "area")?, text_arg(args, "name")?)?
                    .id
            }
            "rename_place" => {
                places.rename(id()?, text_arg(args, "name")?)?;
                id()?.to_string()
            }
            "set_area_colour" => {
                places.set_colour(id()?, optional_text(args, "colour"))?;
                id()?.to_string()
            }
            "set_area_icon" => {
                places.set_icon(id()?, optional_text(args, "icon"))?;
                id()?.to_string()
            }
            "set_topic_icon" => {
                places.set_topic_icon(id()?, optional_text(args, "icon"))?;
                id()?.to_string()
            }
            "delete_place" => {
                let go = match text_arg(args, "notesGo")? {
                    "unsorted" => NotesGo::Unsorted,
                    "trash" => NotesGo::Trash,
                    "area" => NotesGo::Area,
                    other => return Err(Error::Invalid(format!("notesGo cannot be {other}"))),
                };
                let place = id()?;
                let topic = places.topic_by_id(place)?.is_some();
                // A Note Hidden from AI would be left behind in a deleted
                // place or moved unseen (#267): the user deletes it.
                if (topic || places.area_by_id(place)?.is_some())
                    && self.holds_hidden_from_ai(place)?
                {
                    return Err(Error::Invalid(format!(
                        "{place} can only be deleted in the app"
                    )));
                }
                if topic {
                    places.delete_topic(place, go)?;
                } else {
                    places.delete_area(place, go)?;
                }
                place.to_string()
            }
            "merge_places" => {
                let (from, into) = (id()?, text_arg(args, "into")?);
                // A Note Hidden from AI would be moved unseen (#267): the
                // user merges such a place.
                for place in [from, into] {
                    if places.is_place(place)? && self.holds_hidden_from_ai(place)? {
                        return Err(Error::Invalid(format!(
                            "{place} can only be merged in the app"
                        )));
                    }
                }
                places.merge_place(from, into)?;
                into.to_string()
            }
            "add_routine" => {
                let schedule = schedule_arg(args)?;
                match (optional_text(args, "note"), optional_text(args, "text")) {
                    (Some(note), _) => routines.spawn(note, &schedule)?.id,
                    (None, Some(text)) => routines.create(text, &schedule)?.id,
                    (None, None) => {
                        return Err(Error::Invalid("a note or a text is needed".into()));
                    }
                }
            }
            "reschedule_routine" => {
                routines.reschedule(id()?, &schedule_arg(args)?)?;
                id()?.to_string()
            }
            "set_renag" => {
                let minutes = optional_number(args, "minutes")?;
                routines.set_renag(id()?, minutes.map(Duration::minutes))?;
                id()?.to_string()
            }
            "set_escalation" => {
                routines.set_escalation(id()?, optional_number(args, "after")?)?;
                id()?.to_string()
            }
            "set_sound" => {
                let sound = match args.get("sound") {
                    Some(Value::Null) => None,
                    Some(Value::String(name)) => Some(name.as_str()),
                    Some(_) => return Err(Error::Invalid("sound is no name".into())),
                    None => return Err(Error::Invalid("sound is missing".into())),
                };
                // A sound of one's own is the person's (obf-1258).
                if routines
                    .by_id(id()?)?
                    .is_some_and(|r| r.own_sound.is_some())
                {
                    return Err(Error::Invalid(format!(
                        "{} rings with the user's own sound, which the AI port does not change",
                        id()?
                    )));
                }
                routines.set_sound(id()?, sound)?;
                id()?.to_string()
            }
            "set_heads_ups" => {
                let minutes = args
                    .get("minutes")
                    .and_then(Value::as_array)
                    .ok_or_else(|| Error::Invalid("minutes needs a list".into()))?
                    .iter()
                    .map(|m| {
                        m.as_i64()
                            .ok_or_else(|| Error::Invalid(format!("not a number of minutes: {m}")))
                    })
                    .collect::<Result<Vec<_>>>()?;
                routines.set_heads_ups(id()?, &minutes)?;
                id()?.to_string()
            }
            "trash_routine" => {
                routines.trash(id()?)?;
                id()?.to_string()
            }
            "restore_routine" => {
                routines.restore(id()?)?;
                id()?.to_string()
            }
            other => return self.ai_set_up(other, args, wall),
        };
        Ok(json!({"id": made, "pending": PENDING}))
    }

    /// One set-up of a Tally, Session, Checklist, Shopping List, Frog or
    /// Login, or a star (obf-1260), inside [`Store::drafting`]; what it
    /// made, by id.
    fn ai_set_up(&self, name: &str, args: &Value, wall: &WallClock) -> Result<Value> {
        let tallies = Tallies::new(self);
        let sessions = Sessions::new(self);
        let checklists = Checklists::new(self);
        let shopping = ShoppingLists::new(self);
        let frogs = Frogs::new(self);
        let id = || text_arg(args, "id");
        let field = || text_arg(args, "field");
        let done = |id: &str| json!({"id": id, "pending": PENDING});
        Ok(match name {
            "make_tally" => {
                let note = id()?;
                refuse_code(&Notes::new(self), note)?;
                if tallies.is_tally(note)? {
                    return Err(Error::Invalid(format!(
                        "{note} is a Tally already: add_tally_field adds a field"
                    )));
                }
                let fields = args
                    .get("fields")
                    .and_then(Value::as_array)
                    .filter(|f| !f.is_empty())
                    .ok_or_else(|| Error::Invalid("fields needs at least one field".into()))?;
                let made = fields
                    .iter()
                    .map(|f| self.ai_add_field(note, f))
                    .collect::<Result<Vec<_>>>()?;
                self.ai_set_tally(note, args)?;
                json!({"fields": made, "id": note, "pending": PENDING})
            }
            "add_tally_field" => {
                let note = id()?;
                let made = self.ai_add_field(note, args)?;
                json!({"field": made, "id": note, "pending": PENDING})
            }
            "rename_tally_field" => {
                tallies.rename_field(id()?, field()?, text_arg(args, "name")?)?;
                done(id()?)
            }
            "set_tally_field" => {
                let (note, field) = (id()?, field()?);
                let mut set = false;
                if let Some(unit) = optional_text(args, "unit") {
                    tallies.set_unit(note, field, unit)?;
                    set = true;
                }
                if let Some(target) = args.get("target") {
                    let unit = tallies
                        .by_note(note)?
                        .and_then(|t| t.field(field).map(|f| f.unit.clone()))
                        .ok_or_else(|| Error::Invalid(format!("not a field of {note}: {field}")))?;
                    let base = match target {
                        Value::Null => None,
                        v => Some(tally_units::to_base(
                            v.as_f64()
                                .ok_or_else(|| Error::Invalid("target is no number".into()))?,
                            &unit,
                            UnitSystem::Metric,
                        )),
                    };
                    tallies.set_target(note, field, base)?;
                    set = true;
                }
                if let Some(rule) = rule_arg(args)? {
                    tallies.set_rule(note, field, rule)?;
                    set = true;
                }
                if !set {
                    return Err(Error::Invalid(
                        "nothing to set: give a unit, a target or a rule".into(),
                    ));
                }
                done(note)
            }
            "set_tally" => {
                let note = id()?;
                if !tallies.is_tally(note)? {
                    return Err(Error::Invalid(format!("not a Tally: {note}")));
                }
                if !self.ai_set_tally(note, args)? {
                    return Err(Error::Invalid(
                        "nothing to set: give a bar or a number of sets".into(),
                    ));
                }
                done(note)
            }
            "remove_tally_field" => {
                tallies.hide_field(id()?, field()?)?;
                done(id()?)
            }
            "make_session" => {
                let pool = strings_arg(args, "pool")?;
                let count = count_arg(args)?.unwrap_or(1);
                let rule = picking_arg(args)?.unwrap_or(SessionRule::Rolling);
                let scheduled = ["start", "times", "rule"]
                    .iter()
                    .any(|key| args.get(key).is_some());
                let schedule = match scheduled {
                    true => Some(schedule_arg(args)?),
                    false => None,
                };
                let note = optional_text(args, "note");
                let text = optional_text(args, "text");
                let (note, routine) = match (note, text, &schedule) {
                    (Some(note), _, Some(schedule)) => {
                        refuse_code(&Notes::new(self), note)?;
                        let made = sessions.spawn(note, schedule, &pool, count, rule)?;
                        (made.setup.note_id, Some(made.routine.id))
                    }
                    (Some(note), _, None) => {
                        refuse_code(&Notes::new(self), note)?;
                        sessions.make(note, &pool, count, rule)?;
                        (note.to_string(), None)
                    }
                    (None, Some(text), Some(schedule)) => {
                        let made = sessions.create(text, schedule, &pool, count, rule)?;
                        (made.setup.note_id, Some(made.routine.id))
                    }
                    (None, Some(text), None) => {
                        let text = text.trim();
                        if text.is_empty() {
                            return Err(Error::Invalid("the text must not be empty".into()));
                        }
                        let note = Notes::new(self).capture(text, None, None)?.id;
                        sessions.make(&note, &pool, count, rule)?;
                        (note, None)
                    }
                    (None, None, _) => {
                        return Err(Error::Invalid("a note or a text is needed".into()));
                    }
                };
                json!({"id": note, "pending": PENDING, "routine": routine})
            }
            "set_session" => {
                let note = id()?;
                let mut set = false;
                if args.get("pool").is_some() {
                    let mut pool = strings_arg(args, "pool")?;
                    // The Tallies Hidden from AI it held stay, unseen (#267).
                    if let Some(setup) = sessions.setup_of(note)? {
                        for id in self.hidden_of(&setup.pool)? {
                            if !pool.contains(&id) {
                                pool.push(id);
                            }
                        }
                    }
                    sessions.set_pool(note, &pool)?;
                    set = true;
                }
                if let Some(count) = count_arg(args)? {
                    sessions.set_count(note, count)?;
                    set = true;
                }
                if let Some(rule) = picking_arg(args)? {
                    sessions.set_rule(note, rule)?;
                    set = true;
                }
                if let Some(days) = args.get("weekdayCounts") {
                    let days = days
                        .as_object()
                        .ok_or_else(|| Error::Invalid("weekdayCounts is no object".into()))?;
                    for (weekday, count) in days {
                        let weekday: u32 = weekday
                            .parse()
                            .map_err(|_| Error::Invalid(format!("no weekday {weekday}")))?;
                        let count = match count {
                            Value::Null => None,
                            v => Some(v.as_i64().ok_or_else(|| {
                                Error::Invalid(format!("the count of {weekday} is no whole number"))
                            })?),
                        };
                        sessions.set_count_on(note, weekday, count)?;
                        set = true;
                    }
                }
                if !set {
                    return Err(Error::Invalid(
                        "nothing to set: give a pool, a count, a picking rule or weekdayCounts"
                            .into(),
                    ));
                }
                done(note)
            }
            "make_list" => {
                let note = id()?;
                // The Lines the typed text becomes (#309), its first line
                // among them unless it is a heading.
                let text = Notes::new(self).by_id(note)?.map(|n| {
                    let markdown = n.text_format == text_format::MARKDOWN;
                    list_of_text(&n.text, markdown).1.iter().any(|l| l.checked)
                });
                if text == Some(true) {
                    return Err(Error::Invalid(format!(
                        "the text of {note} has lines marked \"✓ \", which would be checked Lines, and an AI Task checks nothing: take the marks out with edit_note first, or leave this to the user"
                    )));
                }
                match text_arg(args, "list")? {
                    CHECKLIST => checklists.make_from_text(note)?,
                    SHOPPING_LIST => shopping.make_from_text(note)?,
                    other => return Err(Error::Invalid(format!("no list {other}"))),
                }
                done(note)
            }
            "list_to_plain" => {
                let note = id()?;
                match list_of(self, note)? {
                    Some(CHECKLIST) => checklists.to_plain(note)?,
                    Some(_) => shopping.to_plain(note, wall)?,
                    None => {
                        return Err(Error::Invalid(format!(
                            "neither a Checklist nor a Shopping List: {note}"
                        )));
                    }
                }
                done(note)
            }
            "switch_list" => {
                let note = id()?;
                let ticked = match list_of(self, note)? {
                    Some(CHECKLIST) => checklists
                        .by_note(note)?
                        .is_some_and(|l| l.lines.iter().any(|l| l.checked)),
                    Some(_) => shopping
                        .by_note(note, wall)?
                        .is_some_and(|l| l.lines.iter().any(|l| l.struck)),
                    None => {
                        return Err(Error::Invalid(format!(
                            "neither a Checklist nor a Shopping List: {note}"
                        )));
                    }
                };
                if ticked {
                    return Err(Error::Invalid(format!(
                        "{note} has checked Lines, which would be checked again in the other list, and an AI Task checks nothing: leave this to the user"
                    )));
                }
                shopping.switch_list(note, wall)?;
                done(note)
            }
            "add_line" => {
                let (note, text) = (id()?, text_arg(args, "text")?);
                let line = match list_of(self, note)? {
                    Some(CHECKLIST) => {
                        let at = args
                            .get("at")
                            .and_then(Value::as_u64)
                            .and_then(|at| usize::try_from(at).ok());
                        let under = args.get("under").and_then(Value::as_bool) == Some(true);
                        checklists.add(note, text, at, under)?
                    }
                    Some(_) => {
                        let wanted = ShoppingLists::name_key(text);
                        let checked = shopping.by_note(note, wall)?.is_some_and(|list| {
                            list.struck()
                                .into_iter()
                                .chain(list.gone())
                                .any(|l| ShoppingLists::name_key(&l.text) == wanted)
                        });
                        if checked {
                            return Err(Error::Invalid(format!(
                                "{note} holds a checked Line of that name, and adding it would bring it back, which only the user does"
                            )));
                        }
                        shopping.add(note, text, wall)?
                    }
                    None => {
                        return Err(Error::Invalid(format!(
                            "neither a Checklist nor a Shopping List: {note}"
                        )));
                    }
                };
                json!({"id": note, "line": line, "pending": PENDING})
            }
            "rename_line" => {
                let (line, text) = (id()?, text_arg(args, "text")?);
                match self.list_of_line(line)? {
                    CHECKLIST => checklists.rename(line, text)?,
                    _ => shopping.rename(line, text)?,
                }
                done(line)
            }
            "move_line" => {
                let line = id()?;
                let before = optional_text(args, "before");
                match self.list_of_line(line)? {
                    CHECKLIST => checklists.move_line(line, before)?,
                    _ => shopping.move_line(line, wall, before)?,
                }
                done(line)
            }
            "group_line" => {
                let line = self.checklist_line(id()?)?;
                let under = args
                    .get("under")
                    .and_then(Value::as_bool)
                    .ok_or_else(|| Error::Invalid("under is missing".into()))?;
                checklists.indent(line, under)?;
                done(line)
            }
            "set_reappear" => {
                let line = id()?;
                if self.list_of_line(line)? != SHOPPING_LIST {
                    return Err(Error::Invalid(format!(
                        "not a Line of a Shopping List: {line}"
                    )));
                }
                shopping.set_reappear(line, reappear_arg(args)?)?;
                done(line)
            }
            "remove_line" => {
                let line = id()?;
                match self.list_of_line(line)? {
                    CHECKLIST => checklists.delete(line)?,
                    _ => shopping.delete(line)?,
                }
                done(line)
            }
            "set_shopping_agenda" => {
                let note = id()?;
                let code = text_arg(args, "agenda")?;
                let shows = ShoppingOnAgenda::parse(code)
                    .ok_or_else(|| Error::Invalid(format!("no way to show {code}")))?;
                shopping.set_on_agenda(note, shows)?;
                done(note)
            }
            "set_checklist_agenda" => {
                let note = id()?;
                let code = text_arg(args, "agenda")?;
                let shows = ListOnAgenda::parse(code)
                    .ok_or_else(|| Error::Invalid(format!("no way to show {code}")))?;
                if !checklists.may_show_on_agenda(note)? {
                    return Err(Error::Invalid(format!(
                        "not a Checklist without a Routine: {note}"
                    )));
                }
                checklists.set_on_agenda(note, shows)?;
                done(note)
            }
            "make_frog" => {
                let note = id()?;
                let frog = frogs.spawn(note)?;
                json!({"frog": frog.id, "id": note, "pending": PENDING})
            }
            "frog_to_plain" => {
                let note = id()?;
                let open: Vec<String> = frogs
                    .of_note(note)?
                    .into_iter()
                    .filter(|f| !f.is_done())
                    .map(|f| f.id)
                    .collect();
                if open.is_empty() {
                    return Err(Error::Invalid(format!("no open Frog of {note}")));
                }
                for frog in &open {
                    frogs.trash(frog)?;
                }
                done(note)
            }
            "make_login" => {
                let note = id()?;
                // A made-up id (obf-1345): say how to find the Note.
                if Notes::new(self).by_id(note)?.is_none() {
                    return Err(Error::Invalid(format!(
                        "not a Note: {note}; find_notes finds its id"
                    )));
                }
                let logins = Logins::new(self);
                if logins.is_login(note)? {
                    return Err(Error::Invalid(format!(
                        "{note} is a Login already: set_login sets its values"
                    )));
                }
                logins.make(note)?;
                self.ai_set_login(note, args)?;
                done(note)
            }
            "set_login" => {
                let note = id()?;
                if !Logins::new(self).is_login(note)? {
                    return Err(Error::Invalid(format!(
                        "not a Login: {note}; make_login makes one"
                    )));
                }
                if LOGIN_VALUES.iter().all(|key| args.get(key).is_none()) {
                    return Err(Error::Invalid(format!(
                        "nothing to set: give {}",
                        LOGIN_VALUES.join(", ")
                    )));
                }
                self.ai_set_login(note, args)?;
                done(note)
            }
            "make_person" => {
                let note = id()?;
                let persons = PersonNotes::new(self);
                if persons.is_person(note)? {
                    return Err(Error::Invalid(format!(
                        "{note} is a Person already: set_person sets its values"
                    )));
                }
                persons.make(note)?;
                self.ai_set_person(note, args)?;
                done(note)
            }
            "join_persons" => {
                let keep = id()?;
                let other = text_arg(args, "other")?;
                let join = PersonJoin::new(self);
                if !join.may_join(keep, other)? {
                    return Err(Error::Invalid(format!(
                        "{other} may not be joined into {keep}: two Persons in the lists \
                         that may be changed here, in one Area or neither in a Shared Area"
                    )));
                }
                let picks = join_picks(args.get("picks"))?;
                // Only this Join moves the other's Routines (ADR 0087).
                self.joining_persons(other, keep, || join.join(keep, other, &picks))?;
                done(keep)
            }
            "set_person" => {
                let note = id()?;
                if !PersonNotes::new(self).is_person(note)? {
                    return Err(Error::Invalid(format!(
                        "not a Person: {note}; make_person makes one"
                    )));
                }
                let names = PERSON_LINES
                    .iter()
                    .map(|(name, _)| *name)
                    .chain(PERSON_LISTS);
                if names.clone().all(|key| args.get(key).is_none()) {
                    return Err(Error::Invalid(format!(
                        "nothing to set: give {}",
                        names.collect::<Vec<_>>().join(", ")
                    )));
                }
                self.ai_set_person(note, args)?;
                done(note)
            }
            // An Account, the user's own, or with person someone else's
            // bank account that Person holds (obf-1363, ADR 0092): never
            // Mine set by the AI.
            "make_account" => {
                let note = id()?;
                let accounts = AccountNotes::new(self);
                if accounts.is_account(note)? {
                    return Err(Error::Invalid(format!(
                        "{note} is an Account already; its currency is fixed, set_account sets its bank details"
                    )));
                }
                let person = optional_text(args, "person");
                let currency = match optional_text(args, "currency") {
                    None => None,
                    Some(typed) => Some(
                        account_notes::account_currencies::code_of(typed).ok_or_else(|| {
                            Error::Invalid(format!(
                                "no currency: {typed}; an ISO 4217 code such as EUR"
                            ))
                        })?,
                    ),
                };
                let details = account_notes::AccountDetails {
                    iban: detail_arg(args, "iban")?,
                    bic: detail_arg(args, "bic")?,
                    holder: detail_arg(args, "holder")?,
                };
                if let Some(person) = person {
                    if !PersonNotes::new(self).is_person(person)? {
                        return Err(Error::Invalid(format!("not a Person: {person}")));
                    }
                    accounts.make_held(note, person, currency.as_deref(), &details)?;
                    return Ok(done(note));
                }
                let currency = currency.ok_or_else(|| {
                    Error::Invalid("currency is missing; an ISO 4217 code such as EUR".into())
                })?;
                accounts.make(note, &currency)?;
                if details != account_notes::AccountDetails::default() {
                    accounts.set_details(note, &details)?;
                }
                done(note)
            }
            "set_account" => {
                let note = id()?;
                let accounts = AccountNotes::new(self);
                let account = accounts.by_note(note)?.ok_or_else(|| {
                    Error::Invalid(format!("not an Account: {note}; make_account makes one"))
                })?;
                let names = ["iban", "bic", "holder"];
                if names.iter().all(|key| args.get(key).is_none()) {
                    return Err(Error::Invalid(format!(
                        "nothing to set: give {}",
                        names.join(", ")
                    )));
                }
                let value = |key: &str, held: Option<String>| -> Result<Option<String>> {
                    match args.get(key) {
                        None => Ok(held),
                        Some(_) => detail_arg(args, key),
                    }
                };
                let details = account_notes::AccountDetails {
                    iban: value("iban", account.iban)?,
                    bic: value("bic", account.bic)?,
                    holder: value("holder", account.holder)?,
                };
                accounts.set_details(note, &details)?;
                done(note)
            }
            // The person's categories and payee rules (obf-1246, ADR
            // 0079), named with the English words; read with this task's
            // drafts, so a second call builds on the first.
            "add_category" => {
                let name = text_arg(args, "name")?;
                let categories = AccountCategories::new(self);
                let english = ShownWords::new();
                if !categories.may_add(name, &english)? {
                    return Err(Error::Invalid(format!(
                        "not a new category: {name}; a name of one line, not starting with oldbrainfix., that neither the list nor Transfer shows"
                    )));
                }
                categories.add_category(name, &english)?;
                json!({"category": name.trim(), "pending": PENDING})
            }
            "rename_category" => {
                let given = text_arg(args, "category")?;
                let name = text_arg(args, "name")?;
                let categories = AccountCategories::new(self);
                let english = ShownWords::new();
                let value = categories
                    .value_named(given)?
                    .filter(|v| v != account_keys::TRANSFER_CATEGORY)
                    .ok_or_else(|| {
                        Error::Invalid(format!(
                            "not a category of the list: {given}; read_categories lists them"
                        ))
                    })?;
                if !categories.may_rename(&value, name, &english)? {
                    return Err(Error::Invalid(format!(
                        "not a new name: {name}; a name of one line, not starting with oldbrainfix., that neither another category nor Transfer shows"
                    )));
                }
                categories.rename_category(&value, name, &english)?;
                json!({"category": value, "name": name.trim(), "pending": PENDING})
            }
            "set_payee_rule" => {
                let payee = text_arg(args, "payee")?;
                // Only an empty category given removes the rule.
                let given = text_arg(args, "category")?;
                let categories = AccountCategories::new(self);
                let value = if given.trim().is_empty() {
                    None
                } else {
                    Some(categories.value_named(given)?.ok_or_else(|| {
                        Error::Invalid(format!(
                            "not a category: {given}; read_categories lists them, add_category adds one"
                        ))
                    })?)
                };
                categories.set_payee_rule(payee, value.as_deref())?;
                json!({
                    "category": value,
                    "payee": account_categories::payee_key(payee),
                    "pending": PENDING,
                })
            }
            // The columns an Account's CSV statements are imported by
            // (obf-1247, ADR 0080), a setting of the person's.
            "set_import_columns" => {
                let note = text_arg(args, "note")?;
                if AccountNotes::new(self).by_note(note)?.is_none() {
                    return Err(Error::Invalid(format!("not an Account: {note}")));
                }
                let date = text_arg(args, "date")?;
                let amount = text_arg(args, "amount")?;
                let text = match args.get("text") {
                    None | Some(Value::Null) => Vec::new(),
                    Some(_) => strings_arg(args, "text")?,
                };
                let text: Vec<&str> = text.iter().map(String::as_str).collect();
                let columns = ImportColumns::of(
                    date,
                    amount,
                    optional_text(args, "payeeOut"),
                    optional_text(args, "payeeIn"),
                    &text,
                    optional_text(args, "status"),
                    optional_text(args, "reference"),
                )
                .ok_or_else(|| {
                    Error::Invalid("a date and an amount column, by their header names".into())
                })?;
                AccountStatements::new(self).set_import_columns(note, Some(&columns))?;
                json!({"columns": columns_json(&columns), "note": note, "pending": PENDING})
            }
            "set_favourite" => {
                let starred = id()?;
                let on = args
                    .get("favourite")
                    .and_then(Value::as_bool)
                    .ok_or_else(|| Error::Invalid("favourite is missing".into()))?;
                // What is Hidden from AI does not exist for it (#267).
                if self.ai_hides(starred)? || (on && !self.may_star(starred)?) {
                    return Err(Error::Invalid(format!(
                        "not an Area, Topic or Note: {starred}"
                    )));
                }
                // Read with this task's drafts, as a star is written as
                // the screens write it (Store::set_starred) but read from
                // the log alone: a second call undoes the first.
                let entity = favourite_keys::of(starred);
                let value = on.then_some(favourite_keys::ON);
                if self.current(&entity, favourite_keys::STARRED)?.as_deref() != value {
                    self.append(&entity, favourite_keys::STARRED, value, None)?;
                }
                done(starred)
            }
            "relate_notes" => {
                let note = id()?;
                let other = text_arg(args, "other")?;
                let kind = text_arg(args, "kind")?;
                // Only the kinds the app makes (obf-1237).
                if !relation_kinds::ALL.contains(&kind) {
                    return Err(Error::Invalid(format!(
                        "not a kind of Relation: {kind}; one of {}",
                        relation_kinds::ALL.join(", ")
                    )));
                }
                let about = optional_text(args, "note").unwrap_or_default();
                Relations::new(self).relate(note, other, kind, about)?;
                done(note)
            }
            "remove_relation" => {
                let note = id()?;
                Relations::new(self).remove(note, text_arg(args, "relation")?)?;
                done(note)
            }
            "order_parts" => {
                let note = id()?;
                Relations::new(self).order_parts(note, &strings_arg(args, "parts")?)?;
                done(note)
            }
            // The mailbox's server, port and username (obf-1323, ADR
            // 0089), a setting of the person; never its password.
            "set_up_mailbox" => {
                let port = match args.get("port") {
                    None | Some(Value::Null) => i64::from(crate::mail::keys::IMAPS_PORT),
                    Some(v) => v
                        .as_i64()
                        .ok_or_else(|| Error::Invalid("port is a whole number".into()))?,
                };
                let setup = crate::mail::Mail::new(self).set_up(
                    text_arg(args, "host")?,
                    port,
                    text_arg(args, "username")?,
                    None,
                )?;
                json!({
                    "hasPassword": setup.has_password(),
                    "host": setup.host,
                    "pending": PENDING,
                    "port": setup.port,
                    "username": setup.username,
                })
            }
            _ => return Err(Error::Invalid(format!("no tool {name}"))),
        })
    }

    /// Sets the values `args` gives on the Login `note` (obf-1260): a
    /// value null or empty takes it off, one left out stays. A one-time
    /// code is taken as the screens take it typed or pasted
    /// ([`OneTimeCode::link_of`]), under the Login's name.
    fn ai_set_login(&self, note: &str, args: &Value) -> Result<()> {
        let logins = Logins::new(self);
        // `None` when left out, `Some(None)` for none.
        let given = |key: &str| -> Result<Option<Option<&str>>> {
            match args.get(key) {
                None => Ok(None),
                Some(Value::Null) => Ok(Some(None)),
                Some(Value::String(value)) => Ok(Some(Some(value.as_str()))),
                Some(_) => Err(Error::Invalid(format!("{key} is no text"))),
            }
        };
        if let Some(username) = given("username")? {
            logins.set_username(note, username)?;
        }
        if let Some(password) = given("password")? {
            logins.set_password(note, password)?;
        }
        match args.get("addresses") {
            None => {}
            Some(Value::Null) => logins.set_addresses(note, &[])?,
            Some(Value::Array(all)) => {
                let addresses = all
                    .iter()
                    .map(|a| {
                        a.as_str()
                            .ok_or_else(|| Error::Invalid(format!("not an address: {a}")))
                    })
                    .collect::<Result<Vec<_>>>()?;
                logins.set_addresses(note, &addresses)?;
            }
            Some(_) => return Err(Error::Invalid("addresses needs a list".into())),
        }
        if let Some(code) = given("oneTimeCode")? {
            match code.filter(|c| !c.trim().is_empty()) {
                None => logins.set_one_time_code(note, None)?,
                Some(typed) => {
                    let name = Notes::new(self)
                        .by_id(note)?
                        .map(|n| note_kinds::name(&n.text).trim().to_string())
                        .unwrap_or_default();
                    let link = OneTimeCode::link_of(typed, &name).map_err(|problem| {
                        Error::Invalid(format!("no one-time code: {}", problem.name()))
                    })?;
                    logins.set_one_time_code(note, Some(&link))?;
                }
            }
        }
        Ok(())
    }

    /// Sets the values `args` gives on the Person `note` (obf-1241): a
    /// value null or empty takes it off, one left out stays, a list given
    /// replaces the whole list.
    fn ai_set_person(&self, note: &str, args: &Value) -> Result<()> {
        let persons = PersonNotes::new(self);
        for (name, field) in PERSON_LINES {
            match args.get(name) {
                None => {}
                Some(Value::Null) => persons.set_text(note, field, None)?,
                Some(Value::String(value)) => persons.set_text(note, field, Some(value))?,
                Some(_) => return Err(Error::Invalid(format!("{name} is no text"))),
            }
        }
        match args.get("birthday") {
            None => {}
            Some(Value::Null) => persons.set_birthday(note, None)?,
            Some(Value::String(value)) if value.trim().is_empty() => {
                persons.set_birthday(note, None)?;
            }
            Some(Value::String(value)) => {
                let birthday =
                    person_notes::Birthday::parse(Some(value.trim())).ok_or_else(|| {
                        Error::Invalid(format!("no birthday: {value}; YYYY-MM-DD or --MM-DD"))
                    })?;
                persons.set_birthday(note, Some(birthday))?;
            }
            Some(_) => return Err(Error::Invalid("birthday is no text".into())),
        }
        // The objects of the list `name`; `None` when left out.
        let objects = |name: &str| -> Result<Option<Vec<&serde_json::Map<String, Value>>>> {
            match args.get(name) {
                None => Ok(None),
                Some(Value::Null) => Ok(Some(Vec::new())),
                Some(Value::Array(all)) => all
                    .iter()
                    .map(|item| {
                        item.as_object()
                            .ok_or_else(|| Error::Invalid(format!("{name} needs objects")))
                    })
                    .collect::<Result<Vec<_>>>()
                    .map(Some),
                Some(_) => Err(Error::Invalid(format!("{name} needs a list"))),
            }
        };
        let part = |o: &serde_json::Map<String, Value>, key: &str| -> Result<String> {
            match o.get(key) {
                None | Some(Value::Null) => Ok(String::new()),
                Some(Value::String(value)) => Ok(value.clone()),
                Some(_) => Err(Error::Invalid(format!("{key} is no text"))),
            }
        };
        if let Some(all) = objects("phones")? {
            let phones = all
                .iter()
                .map(|o| {
                    Ok(person_notes::PersonPhone {
                        label: part(o, "label")?,
                        number: part(o, "number")?,
                    })
                })
                .collect::<Result<Vec<_>>>()?;
            persons.set_phones(note, &phones)?;
        }
        if let Some(all) = objects("emails")? {
            let emails = all
                .iter()
                .map(|o| {
                    Ok(person_notes::PersonEmail {
                        label: part(o, "label")?,
                        address: part(o, "address")?,
                    })
                })
                .collect::<Result<Vec<_>>>()?;
            persons.set_emails(note, &emails)?;
        }
        if let Some(all) = objects("addresses")? {
            let addresses = all
                .iter()
                .map(|o| {
                    Ok(person_notes::PersonAddress {
                        label: part(o, "label")?,
                        street: part(o, "street")?,
                        postal_code: part(o, "postalCode")?,
                        locality: part(o, "locality")?,
                        region: part(o, "region")?,
                        country: part(o, "country")?,
                    })
                })
                .collect::<Result<Vec<_>>>()?;
            persons.set_addresses(note, &addresses)?;
        }
        Ok(())
    }

    /// Adds the field `field` asks for to the Note `note`, its target
    /// given in its unit; the field's id.
    fn ai_add_field(&self, note: &str, field: &Value) -> Result<String> {
        let name = text_arg(field, "name")?;
        let unit = optional_text(field, "unit").unwrap_or("").trim();
        let target = match field.get("target") {
            None | Some(Value::Null) => None,
            Some(v) => Some(tally_units::to_base(
                v.as_f64()
                    .ok_or_else(|| Error::Invalid("target is no number".into()))?,
                unit,
                UnitSystem::Metric,
            )),
        };
        let tallies = Tallies::new(self);
        match field.get("check") {
            None | Some(Value::Bool(false)) => {
                tallies.add_field(note, name, unit, target, rule_arg(field)?)
            }
            Some(Value::Bool(true)) => tallies.add_check(note, name, target),
            Some(_) => Err(Error::Invalid("check is no true or false".into())),
        }
    }

    /// Sets the bar length and the number of sets of the Tally of `note`
    /// as `args` give them; whether they gave any. `sets` as true or false,
    /// as the tools took it before (obf-1159), still counts: true as 2
    /// unless it counts in sets already, false as 1.
    fn ai_set_tally(&self, note: &str, args: &Value) -> Result<bool> {
        let tallies = Tallies::new(self);
        let mut set = false;
        if let Some(bar) = args.get("bar") {
            let bar = bar
                .as_str()
                .and_then(TallyPeriod::parse)
                .ok_or_else(|| Error::Invalid("bar is no day, week, month or year".into()))?;
            tallies.set_bar(note, bar)?;
            set = true;
        }
        if let Some(sets) = args.get("sets") {
            let count = match sets {
                Value::Bool(false) => 1,
                Value::Bool(true) => match tallies.by_note(note)? {
                    Some(tally) if tally.counts_in_sets() => tally.sets,
                    _ => 2,
                },
                _ => sets
                    .as_u64()
                    .and_then(|n| usize::try_from(n).ok())
                    .filter(|n| (1..=crate::tallies::keys::MAX_SETS).contains(n))
                    .ok_or_else(|| Error::Invalid("sets is no whole number from 1 to 99".into()))?,
            };
            tallies.set_sets(note, count)?;
            set = true;
        }
        Ok(set)
    }

    /// The list the Line `line` belongs to: [`CHECKLIST`] or
    /// [`SHOPPING_LIST`].
    fn list_of_line(&self, line: &str) -> Result<&'static str> {
        let note = self
            .current(line, checklist_keys::NOTE)?
            .filter(|_| line.starts_with(checklist_keys::LINE_PREFIX))
            .ok_or_else(|| Error::Invalid(format!("not a Line: {line}")))?;
        list_of(self, &note)?.ok_or_else(|| Error::Invalid(format!("not a Line of a list: {line}")))
    }

    /// `line`, when it is a Line of a Checklist.
    fn checklist_line<'a>(&self, line: &'a str) -> Result<&'a str> {
        if self.list_of_line(line)? != CHECKLIST {
            return Err(Error::Invalid(format!("not a Line of a Checklist: {line}")));
        }
        Ok(line)
    }
}

mod guide;
mod read_set;
pub use read_set::{READ_TOOLS, read_tools};

/// The Person `person` as `read_note` hands it out (obf-1241, ADR 0075),
/// as the Dart core's `_personJson`, its picture only as whether it has
/// one.
fn person_json(person: &PersonNote) -> Value {
    let addresses: Vec<Value> = person
        .addresses
        .iter()
        .map(|a| {
            json!({
                "country": a.country,
                "label": a.label,
                "locality": a.locality,
                "postalCode": a.postal_code,
                "region": a.region,
                "street": a.street,
            })
        })
        .collect();
    json!({
        "addresses": addresses,
        "birthday": person.birthday.map(|b| b.value()),
        "company": person.company,
        "emails": person.emails.iter().map(person_notes::PersonEmail::to_json).collect::<Vec<_>>(),
        "familyName": person.family_name,
        "givenName": person.given_name,
        "hasPhoto": person.photo.is_some(),
        "middleName": person.middle_name,
        "phones": person.phones.iter().map(person_notes::PersonPhone::to_json).collect::<Vec<_>>(),
        "prefix": person.prefix,
        "role": person.role,
        "suffix": person.suffix,
        "website": person.website,
    })
}

#[cfg(test)]
pub(crate) mod tests;
