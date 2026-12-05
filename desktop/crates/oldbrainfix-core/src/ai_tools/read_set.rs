//! The eight tools that only read, as the phone's Ask offers them
//! (ADR 0063): the twin of `ask_tools.dart`, word for word and byte for
//! byte, which the cross-core fixtures check. The desktop's Ask panel
//! offers [`super::ASK_TOOLS`] with the AI port's drafting instead.

use serde_json::{Value, json};

use super::{ToolOutput, range_properties, string};
use crate::schedule::WallClock;
use crate::store::Store;

/// The tools the phone's Ask offers its model (#267, ADR 0063):
/// finding and reading Notes, what is new, the Areas, Topics, tags and
/// Routines with their check-offs. Every one only reads. No tool hands
/// out every Note's text at once, nor a photo: only what the model finds
/// and reads is sent.
pub const READ_TOOLS: [&str; 8] = [
    "read_note",
    "read_attachment_text",
    "list_places",
    "list_tags",
    "find_notes",
    "list_new",
    "list_routines",
    "read_check_offs",
];

/// The tools of [`READ_TOOLS`], in that order, with their input schemas.
pub fn read_tools() -> Vec<Value> {
    let id = |what: &str| string(&format!("The id of the {what}"));
    vec![
        read_def(
            "read_note",
            "Reads one Note in full: its text and its format (textFormat: plain, markdown for formatted text, or code for a text shown as written in a fixed-width font) with a Code text's language (codeLanguage: the scope of the grammar it is coloured by, such as source.rust, or null), Sections, Transcripts of its recordings, Photo Texts, photos, attached files (attachments: each file's hash, name, media type, size, pages when counted, and its Attachment Text, the text read out of it, cut after 4000 characters with its whole length in textLength; textState says read, empty when none was found, waiting while it is still to be read, fromComputer while the user's computer is still to read it, removed when the user removed it, or none for a kind of file without text; fileRemoved marks a file the user removed while its text stays), Capture Context, Boxes, Routines and Reminders with each Session's pool, count and picking rule, and its kind with its parts: for every kind but a plain Note its name (the text's first line, shown as its title) and description (the rest of the text, shown small under the name), a Tally's fields, a Session's setup (its pool, count, weekday counts and picking rule) with the Routines that run it, the Lines of a Checklist or Shopping List (on a Shopping List also those checked Once today, marked gone, as they stay struck through on the Agenda for the day), how a Shopping List or a Checklist without a Routine shows on the user's own Agenda (agenda: off, count or lines), a Login's username and addresses (web addresses and domains, apps as androidapp:// and their package) with whether it holds a password, a one-time code and a passkey, which are never read here, and its Frogs. A Note copied from a Pack another person sent, kept with its \"From\" badge, names that person under from. A Note an Import made names under importedFrom the path of its file inside the folder or export imported (path) and the Area that Import made (importArea), where a second Import of the same source adds only what is missing; it cannot be changed here. A Note taken from an AXT file another app or one of the user's Devices wrote names under axtFrom the key of the app that signed it (sender, hexadecimal), the record's id, its type and the version taken; it cannot be changed here.",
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
        read_def(
            "list_new",
            "Lists what is new since a time (#267): the Notes captured since then and those given an Amend or a merged Note since then, newest first, each with its id, title (its first line), capture time, when it was last amended, its Area or Topic or that it is Unsorted, and a short excerpt of its text; read_note reads it in full. Neither the trash nor merged Notes count.",
            json!({
                "limit": {"description": "How many Notes at most, 50 when left out, at most 200", "type": "integer"},
                "since": string("From when: a day, YYYY-MM-DD, on this computer's clock, or a time, ISO 8601 such as 2026-11-07T09:30:00Z"),
            }),
            &["since"],
        ),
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
    ]
}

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
    /// that fails, says why in an output marked as an error.
    pub fn read_tool(&self, name: &str, args: &Value, wall: &WallClock) -> ToolOutput {
        if !READ_TOOLS.contains(&name) {
            return ToolOutput::failed(&format!("no tool {name}"));
        }
        self.for_ai(|| self.ai_read(name, args, wall))
            .unwrap_or_else(|e| ToolOutput::failed(&e.to_string()))
    }
}
