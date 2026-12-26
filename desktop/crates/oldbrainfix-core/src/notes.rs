//! Notes and their Sections as the Dart core's `Notes` reads and writes
//! them: the text, the capture time, the Importance, where a Note is
//! filed, whether it is in the trash, what was merged into it, and its
//! photos and voice recordings with their Photo Texts and Transcripts,
//! the files attached to it with their Attachment Texts (ADR 0047),
//! and the Capture Context of Notes and Sections. Every write appends the same entries, in the same order and read from the
//! clock as often, as the Dart core's, so both logs come out alike.

use std::collections::{BTreeMap, BTreeSet, HashMap, HashSet};
use std::sync::{Arc, OnceLock};

use chrono::{DateTime, Duration, Utc};

use crate::boxes::{self, Boxes};
use crate::entry::{Entry, dart_iso, parse_time};
use crate::extracted_text;
use crate::file_text::{self, FileKind};
use crate::logins::Logins;
use crate::named_places::{Coordinates, NamedPlace, NamedPlaces, named_place_at};
use crate::note_kinds::NoteKind;
use crate::nudges::NudgeAnchor;
use crate::places::Places;
use crate::profile::Profile;
use crate::saturating::SaturatingAdd;
use crate::schedule::WallClock;
use crate::shopping_lists::ShoppingLists;
use crate::store::{Fields, Store};
use crate::text_boxes::{self, ShownBox};
use crate::text_format::{self, StoredText};
use crate::transcript_prompts::{dart_trim, is_space};
use crate::{Error, Result};

/// Field keys of a Note.
pub mod keys {
    pub const TYPE: &str = "$type";
    pub const TYPE_NOTE: &str = "note";
    pub const TEXT: &str = "text";
    pub const CAPTURED: &str = "captured";
    /// The Area or Topic the Note is filed in; absent while Unsorted.
    pub const PLACE: &str = "place";
    /// The Note's Importance by name; absent means normal.
    pub const IMPORTANCE: &str = "importance";
    /// The language of its Code text (obf-1036): the scope of its
    /// grammar, `source.rust`; absent or empty when it has none.
    pub const LANGUAGE: &str = "language";
    /// When the Note was moved to the trash; absent while it is not there.
    pub const TRASHED: &str = "trashed";
    /// The Note this one was merged into; absent while it stands alone,
    /// null once its Merge was undone.
    pub const MERGED: &str = "merged";
    /// When the Note first spawned a Routine or Reminder.
    pub const SPAWNED: &str = "spawned";
    /// When the Note's Nudge is due, chosen at Capture.
    pub const NUDGE: &str = "nudge";

    /// One field per photo, `photo:<hash>` = [`ADDED`], so photos added on
    /// two Devices at once are both kept. The bytes are in the store's
    /// photos, under the hash. Null once the photo was removed (ADR 0020).
    pub const PHOTO_PREFIX: &str = "photo:";
    /// One field per voice recording, `audio:<hash>` = [`ADDED`], as for
    /// photos. The bytes are in the store's audio, under the hash. Null
    /// once the recording was removed (ADR 0020).
    pub const AUDIO_PREFIX: &str = "audio:";
    /// The value of a photo's or a recording's field.
    pub const ADDED: &str = "added";
    /// The Transcript of a voice recording, `transcript:<hash>`, on the
    /// Note holding `audio:<hash>`. Null once it was read out into the
    /// Note's text (obf-1234, ADR 0025), or removed by a version before;
    /// absent means not transcribed (yet). A text is one versions before
    /// obf-1234 kept beside the recording, moved into the Note's text
    /// once ([`super::Notes::move_extracted_texts`]); an empty one means
    /// no words were heard.
    pub const TRANSCRIPT_PREFIX: &str = "transcript:";
    /// The Photo Text of a photo, `ocr:<hash>`, on the Note holding
    /// `photo:<hash>`, as for [`TRANSCRIPT_PREFIX`].
    pub const OCR_PREFIX: &str = "ocr:";
    /// One field per attached file (ADR 0047), `file:<hash>` = its name,
    /// media type and size as JSON ([`super::Attachment`]), so files
    /// attached on two Devices at once are both kept. The bytes are in
    /// the store's files, under the hash. Null once the file was removed
    /// (ADR 0020).
    pub const FILE_PREFIX: &str = "file:";
    /// The Attachment Text of an attached file, `fileText:<hash>`, on the
    /// Note holding `file:<hash>`, as for [`TRANSCRIPT_PREFIX`].
    pub const FILE_TEXT_PREFIX: &str = "fileText:";
    /// Where a Note or Section was captured, `<latitude>,<longitude>`;
    /// absent while unknown.
    pub const LOCATION: &str = "location";
    /// The app something was shared in from, its package and its label;
    /// absent for anything not shared in, or when the platform did not
    /// say.
    pub const SOURCE_PACKAGE: &str = "sourcePackage";
    pub const SOURCE_LABEL: &str = "sourceLabel";
    /// The titles of the calendar events running at Capture, as a JSON
    /// list; absent while unknown or off.
    pub const CALENDAR: &str = "calendar";
    /// The names of the Bluetooth devices connected at Capture, as a JSON
    /// list; absent while unknown or off.
    pub const BLUETOOTH: &str = "bluetooth";

    pub fn photo(hash: &str) -> String {
        format!("{PHOTO_PREFIX}{hash}")
    }

    pub fn audio(hash: &str) -> String {
        format!("{AUDIO_PREFIX}{hash}")
    }

    pub fn transcript(hash: &str) -> String {
        format!("{TRANSCRIPT_PREFIX}{hash}")
    }

    pub fn ocr(hash: &str) -> String {
        format!("{OCR_PREFIX}{hash}")
    }

    pub fn file(hash: &str) -> String {
        format!("{FILE_PREFIX}{hash}")
    }

    pub fn file_text(hash: &str) -> String {
        format!("{FILE_TEXT_PREFIX}{hash}")
    }

    /// Field keys of a Section.
    pub const TYPE_SECTION: &str = "section";
    /// The Note a Section belongs to.
    pub const NOTE: &str = "note";
}

/// How much a Note matters (CONTEXT.md).
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Default)]
pub enum Importance {
    Unimportant,
    #[default]
    Normal,
    Important,
}

impl Importance {
    /// The name the log stores.
    pub fn name(self) -> &'static str {
        match self {
            Importance::Unimportant => "unimportant",
            Importance::Normal => "normal",
            Importance::Important => "important",
        }
    }

    /// The Importance stored as `name`; normal for anything else.
    pub fn from_name(name: Option<&str>) -> Importance {
        match name {
            Some("unimportant") => Importance::Unimportant,
            Some("important") => Importance::Important,
            _ => Importance::Normal,
        }
    }
}

/// What a Note without words is titled as where only its words fit, as
/// in a row or an alarm: a photo, a voice recording, or a file, which
/// goes by its name ([`Note::wordless_name`]); a list without a Name and
/// any of them by the list it is (#309), a Login, a Person, an Account,
/// a Tally and a Session by its kind (obf-1195, obf-1384, obf-1389), and
/// a Plain Note that holds nothing as one (obf-1395).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Default)]
pub enum Wordless {
    #[default]
    Photo,
    VoiceRecording,
    File,
    Checklist,
    ShoppingList,
    Login,
    Person,
    /// An Account without a name (obf-1384), as its card names it.
    Account,
    /// A Tally without words (obf-1389).
    Tally,
    /// A Session without words (obf-1389).
    Session,
    /// A Plain Note that holds nothing (obf-1395).
    Plain,
}

/// Whether a Note of the list kind `kind` is titled by it while it has no
/// words ([`Note::wordless`]).
fn titled_by_list(kind: Option<&str>) -> bool {
    matches!(
        kind,
        Some(
            crate::checklists::keys::CHECKLIST
                | crate::shopping_lists::keys::SHOPPING
                | crate::logins::keys::LOGIN
                | crate::person_notes::keys::PERSON
                | crate::account_notes::keys::ACCOUNT
        )
    )
}

/// The Notes a Tally merged into them makes Tallies, and the Notes that a
/// Routine holding the pool of a Session names ([`Notes::kind_holders`],
/// obf-1389, obf-1395).
struct KindHolders {
    merged_tallies: HashSet<String>,
    /// The Notes a Routine holding a pool names (obf-1395).
    session_notes: HashSet<String>,
}

impl Wordless {
    /// Its name, as the Dart core's enum has it.
    pub fn name(self) -> &'static str {
        match self {
            Wordless::Photo => "photo",
            Wordless::VoiceRecording => "voiceRecording",
            Wordless::File => "file",
            Wordless::Checklist => "checklist",
            Wordless::ShoppingList => "shoppingList",
            Wordless::Login => "login",
            Wordless::Person => "person",
            Wordless::Account => "account",
            Wordless::Tally => "tally",
            Wordless::Session => "session",
            Wordless::Plain => "plain",
        }
    }
}

/// The app something was shared in from (CONTEXT.md, Capture Context).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SourceApp {
    /// Its Android package, such as `com.whatsapp`.
    pub package: String,
    /// Its name as the Device showed it at capture time, or `None` when
    /// the Device could not tell.
    pub label: Option<String>,
}

impl SourceApp {
    /// What to show: the label, else the package.
    pub fn name(&self) -> &str {
        match self.label.as_deref().map(dart_trim) {
            Some(label) if !label.is_empty() => label,
            _ => &self.package,
        }
    }
}

/// What was true when a Note or Section was captured (CONTEXT.md),
/// beyond the time, which is its `captured`: where it was, the app it
/// was shared in from, the calendar events running and the Bluetooth
/// devices connected. Notes and Sections keep it under the same keys.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct CaptureContext {
    /// Where it was captured, or `None` when that is unknown: denied,
    /// unavailable, not arrived yet, or not readable.
    pub location: Option<Coordinates>,
    /// The Named Place `location` lies in, resolved when read, so a
    /// renamed, deleted or new Named Place shows on Notes captured before.
    pub named_place: Option<NamedPlace>,
    /// The app it was shared in from, or `None` when it was not shared in
    /// or the platform did not say.
    pub source_app: Option<SourceApp>,
    /// The titles of the calendar events running at capture; empty when
    /// none, unknown or off.
    pub calendar_events: Vec<String>,
    /// The names of the Bluetooth devices connected at capture; empty
    /// when none, unknown or off.
    pub bluetooth_devices: Vec<String>,
}

impl CaptureContext {
    /// Whether there is more than the time and place a card shows (UI
    /// laws, "Cards").
    pub fn has_more(&self) -> bool {
        self.source_app.is_some()
            || !self.calendar_events.is_empty()
            || !self.bluetooth_devices.is_empty()
    }

    /// Whether `detail` shows in it.
    pub fn holds(&self, detail: CapturedDetail) -> bool {
        match detail {
            CapturedDetail::Place => self.location.is_some(),
            CapturedDetail::Event => !self.calendar_events.is_empty(),
            CapturedDetail::Device => !self.bluetooth_devices.is_empty(),
            CapturedDetail::App => self.source_app.is_some(),
        }
    }
}

/// A detail of a Capture Context the user can remove on its own (ADR
/// 0037), as the Dart core's `CapturedDetail`: where it was captured (the
/// coordinates, and with them the Named Place), the calendar events
/// running, the Bluetooth devices connected and the app it was shared in
/// from. The capture time is none: it stays.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum CapturedDetail {
    Place,
    Event,
    Device,
    App,
}

impl CapturedDetail {
    /// Every detail, in the Dart core's order.
    pub const ALL: [CapturedDetail; 4] = [
        CapturedDetail::Place,
        CapturedDetail::Event,
        CapturedDetail::Device,
        CapturedDetail::App,
    ];

    /// Its name, as the Dart core's enum names it.
    pub fn name(self) -> &'static str {
        match self {
            CapturedDetail::Place => "place",
            CapturedDetail::Event => "event",
            CapturedDetail::Device => "device",
            CapturedDetail::App => "app",
        }
    }

    /// The detail named `name`, if there is one.
    pub fn parse(name: &str) -> Option<CapturedDetail> {
        Self::ALL.into_iter().find(|d| d.name() == name)
    }

    /// The fields it is kept under, on a Note and a Section alike; the
    /// app's label goes with its package.
    fn fields(self) -> &'static [&'static str] {
        match self {
            CapturedDetail::Place => &[keys::LOCATION],
            CapturedDetail::Event => &[keys::CALENDAR],
            CapturedDetail::Device => &[keys::BLUETOOTH],
            CapturedDetail::App => &[keys::SOURCE_PACKAGE, keys::SOURCE_LABEL],
        }
    }
}

/// A Note as the screens want it (CONTEXT.md).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Note {
    /// Entity id, `note:<id>`.
    pub id: String,
    /// The text, the source text when its format is not known here.
    pub text: String,
    /// The format `text` is in ([`crate::text_format`]).
    pub text_format: String,
    /// The version of the structure `text` is stored in
    /// ([`StoredText`]).
    pub text_version: i64,
    /// Whether this version may change `text`: never one in a format it
    /// does not know, which it shows as its source text (ADR 0018).
    pub text_editable: bool,
    /// The language its text is coloured by while it is a Code text, the
    /// scope of a grammar (`source.rust`, obf-1036), or `None`.
    pub code_language: Option<String>,
    pub captured: DateTime<Utc>,
    /// Where it was captured and what else was true then.
    pub context: CaptureContext,
    /// The Area or Topic the Note is filed in, or `None` when it has
    /// none or that place is gone.
    pub place: Option<String>,
    pub importance: Importance,
    /// When the Note was moved to the trash.
    pub trashed: Option<DateTime<Utc>>,
    /// The Note this one was merged into and now is a Section of.
    pub merged_into: Option<String>,
    /// Whether the Note ever spawned a Routine or Reminder.
    pub spawned: bool,
    /// When its Nudge is due, as chosen at Capture; `None` when none was.
    pub nudge: Option<DateTime<Utc>>,
    /// The hashes of its photos, in the order they were added.
    pub photos: Vec<String>,
    /// The hashes of its voice recordings, in the order they were added.
    pub recordings: Vec<String>,
    /// The Transcripts of its voice recordings still beside them, by
    /// recording hash: only those versions before obf-1234 kept there and
    /// not moved into its text yet ([`Notes::move_extracted_texts`]).
    pub transcripts: BTreeMap<String, String>,
    /// The Photo Texts of its photos still beside them, as for
    /// `transcripts`.
    pub photo_texts: BTreeMap<String, String>,
    /// The hashes of its photos that were removed while their Photo Text
    /// stays, in the order they were added; the text is in
    /// `photo_texts`. Only versions before obf-1084 removed one so.
    pub removed_photos: Vec<String>,
    /// The hashes of its voice recordings that were removed while their
    /// Transcript stays (obf-1207), in the order they were added; the
    /// text is in `transcripts`.
    pub removed_recordings: Vec<String>,
    /// The hashes of its voice recordings whose Transcript was read out
    /// into its text (obf-1234), or removed by a version before, while
    /// the recording stays, in the order they were added; they are not
    /// transcribed again unless asked to (ADR 0025).
    pub removed_transcripts: Vec<String>,
    /// The hashes of its photos whose Photo Text was read out while the
    /// photo stays, as for `removed_transcripts`.
    pub removed_photo_texts: Vec<String>,
    /// The files attached to it (ADR 0047), in the order they were
    /// attached.
    pub attachments: Vec<Attachment>,
    /// The Attachment Texts of its files still beside them, as for
    /// `transcripts`.
    pub attachment_texts: BTreeMap<String, String>,
    /// Its files that were removed while their Attachment Text stays, in
    /// the order they were attached, as they were before; the text is in
    /// `attachment_texts`.
    pub removed_attachments: Vec<Attachment>,
    /// The hashes of its files whose Attachment Text was read out while
    /// the file stays, as for `removed_photo_texts`.
    pub removed_attachment_texts: Vec<String>,
    /// The boxes of `text` as they show now, in the order they come (ADR
    /// 0035); none in a text this version may not change.
    pub boxes: Vec<ShownBox>,
    /// The list its `kind` names ([`crate::checklists::parse_list_kind`]),
    /// `checklist` or `shopping` and any other an app may write, or
    /// `None`: what a list without a Name is titled as
    /// ([`Note::wordless`], #309).
    pub list_kind: Option<String>,
    /// The username and the addresses of a Login (obf-1195, ADR 0064),
    /// which search reads beside its text; never its password or
    /// one-time code. Empty for any other Note.
    pub login_texts: Vec<String>,
    /// The names, company, email addresses and phone numbers of a Person
    /// (obf-1241, ADR 0075), which search reads beside its text. Empty
    /// for any other Note.
    pub person_texts: Vec<String>,
    /// The IBAN of an Account, compact and in groups of four (obf-1363,
    /// ADR 0092), and the last four digits of its card's number
    /// (obf-1379, ADR 0093), which search reads beside its text. Empty
    /// for any other Note.
    pub account_texts: Vec<String>,
    /// Whether it is titled a Tally while it has no words
    /// ([`Note::wordless`], obf-1389): a field of a Tally lies on it
    /// ([`crate::tallies::holds_a_field`]), or, for a Note without media
    /// or a list kind that shows no words, decided exactly for every text
    /// (obf-1395), on a Note merged into it, as [`NoteKind::of`] reads a
    /// Tally. Only such a Note is looked up: the set the lookup asks is
    /// kept until the log changes, but worked out again for each Note
    /// asked while another thread writes, so a Note with words never asks
    /// it. For one with words it means nothing.
    pub wordless_tally: bool,
    /// Whether it is titled a Session while it has no words
    /// ([`Note::wordless`], obf-1389): it holds the pool of a Session
    /// ([`crate::sessions::keys::POOL`]), or, for a Note as
    /// `wordless_tally` looks up, an older version left its setup on a
    /// Routine of it, as [`NoteKind::of`] reads a Session: asked only of
    /// a Note that a Routine holding a pool names, a set kept as
    /// `wordless_tally`'s (obf-1395). As `wordless_tally`, it means
    /// nothing for a Note with words.
    pub wordless_session: bool,
}

impl Note {
    /// `text` as it shows: each box in the glyph of its current state,
    /// without its id; what `boxes` count their offsets in, and what is
    /// copied, shared and saved (ADR 0035). `text` as it is in a format
    /// not known here.
    pub fn shown_text(&self) -> String {
        shown_text(&self.text, self.text_editable, &self.boxes)
    }

    /// [`Note::shown_text`] as it reads without its marks, for search and
    /// previews.
    pub fn visible_text(&self) -> String {
        text_format::visible(&self.text_format, &self.shown_text())
    }

    /// [`Note::visible_text`] as it reads on the screen where no tap
    /// uncovers it, each covered text as [`crate::markdown::COVERED_MASK`]
    /// ([`text_format::screen`], obf-1190).
    pub fn screen_text(&self) -> String {
        text_format::screen(&self.text_format, &self.shown_text())
    }

    /// Its photos shown beside its text (obf-1183, ADR 0060): those its
    /// formatted text does not place as images, in the order they were
    /// added; every one beside a text of another format.
    pub fn photos_beside(&self) -> Vec<String> {
        crate::markdown::image::beside(&self.text_format, &self.text, &self.photos)
    }

    pub fn is_trashed(&self) -> bool {
        self.trashed.is_some()
    }

    pub fn is_merged(&self) -> bool {
        self.merged_into.is_some()
    }

    /// Not filed, not merged, not deleted and without a Routine or
    /// Reminder spawned from it (CONTEXT.md).
    pub fn is_unsorted(&self) -> bool {
        self.place.is_none() && !self.is_trashed() && !self.is_merged() && !self.spawned
    }

    /// When the Nudge for this Note is due: as chosen at Capture, else
    /// [`Notes::default_nudge`] after it.
    pub fn nudge_at(&self) -> DateTime<Utc> {
        self.nudge
            .unwrap_or(self.captured.saturating_add(Notes::default_nudge()))
    }

    /// The file a Note made from a file alone shows as its card (ADR
    /// 0047): its one attached file, while its text is blank and it has
    /// no photo, recording or other file, removed ones included.
    pub fn alone_file(&self) -> Option<&Attachment> {
        let [file] = self.attachments.as_slice() else {
            return None;
        };
        let alone = dart_trim(&self.shown_text()).is_empty()
            && self.photos.is_empty()
            && self.removed_photos.is_empty()
            && self.recordings.is_empty()
            && self.removed_recordings.is_empty()
            && self.removed_attachments.is_empty();
        alone.then_some(file)
    }

    /// What the Note is titled as while its text is blank, removed
    /// photos, recordings and files whose texts stay included: a photo
    /// when it has one; else a voice recording when it has one; else a
    /// file when it has one, by [`Note::wordless_name`]; else a Tally or
    /// a Session by its kind, as [`NoteKind::of`] orders them
    /// (obf-1389); else a Checklist or a Shopping List by the list it is
    /// (#309), a Login, a Person or an Account by its kind (obf-1384); a
    /// Plain Note otherwise, one that holds nothing (obf-1395). Only
    /// meaningful while [`Note::shown_name`] is empty, as nothing titles a
    /// Note with words by it; then it is right for every text, as a legacy
    /// Session or a Note a Tally was merged into is looked up for every
    /// text that shows no words: blank, marks alone, an empty code block,
    /// a link without a label, an Extracted text header with nothing
    /// under it ([`certainly_shows_words`]).
    pub fn wordless(&self) -> Wordless {
        if !(self.photos.is_empty() && self.removed_photos.is_empty()) {
            Wordless::Photo
        } else if !(self.recordings.is_empty() && self.removed_recordings.is_empty()) {
            Wordless::VoiceRecording
        } else if !(self.attachments.is_empty() && self.removed_attachments.is_empty()) {
            Wordless::File
        } else if self.wordless_tally {
            Wordless::Tally
        } else if self.wordless_session {
            Wordless::Session
        } else {
            match self.list_kind.as_deref() {
                Some(crate::checklists::keys::CHECKLIST) => Wordless::Checklist,
                Some(crate::shopping_lists::keys::SHOPPING) => Wordless::ShoppingList,
                Some(crate::logins::keys::LOGIN) => Wordless::Login,
                Some(crate::person_notes::keys::PERSON) => Wordless::Person,
                Some(crate::account_notes::keys::ACCOUNT) => Wordless::Account,
                _ => Wordless::Plain,
            }
        }
    }

    /// The name a Note titled [`Wordless::File`] goes by (#267): its
    /// first attached file's, else its first removed one's; empty when
    /// that file has no name, or for any other Note.
    pub fn wordless_name(&self) -> String {
        if self.wordless() != Wordless::File {
            return String::new();
        }
        self.attachments
            .first()
            .or_else(|| self.removed_attachments.first())
            .map(|a| a.name.clone())
            .unwrap_or_default()
    }

    /// The name the Note is shown by where only its words fit: on cards,
    /// the Agenda, in the calendar and in notifications (obf-1049). Its
    /// text as it reads on the screen ([`Note::screen_text`], its covered
    /// text as [`crate::markdown::COVERED_MASK`], obf-1190), text read out
    /// of its files included (obf-1234), from the first line with words
    /// after the header of a block it starts with
    /// ([`extracted_text::unheaded`]); empty when it has none, and then it
    /// is titled by [`Note::wordless`]. As the Dart core's `shownName`.
    pub fn shown_name(&self) -> String {
        name_shown(&self.text_format, &self.shown_text())
    }

    /// What a calendar entry of the Note reads, its first line the
    /// entry's title and the whole its description: its text as it reads
    /// on the screen ([`Note::screen_text`], obf-1190), as a calendar
    /// shows it where no tap uncovers it, from the first line with words
    /// after the header of a block it starts with, as
    /// [`Note::shown_name`]; empty when it has none. As the Dart core's
    /// `calendarText`.
    pub fn calendar_text(&self) -> String {
        self.shown_name()
    }
}

/// A dated part of a Note, added by Amend or Merge (CONTEXT.md).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Section {
    /// `section:<id>` for an Amend, the merged Note's `note:<id>` for a
    /// Merge.
    pub id: String,
    pub note_id: String,
    /// The text, the source text when its format is not known here.
    pub text: String,
    /// The format `text` is in, the version of its structure and whether
    /// this version may change it, as for [`Note::text_format`],
    /// [`Note::text_version`] and [`Note::text_editable`].
    pub text_format: String,
    pub text_version: i64,
    pub text_editable: bool,
    pub captured: DateTime<Utc>,
    /// Where it was captured and what else was true then; a merged
    /// Note's own.
    pub context: CaptureContext,
    /// A merged Note's photos and recordings travel with it, with their
    /// Photo Texts and Transcripts; an Amend has none.
    pub photos: Vec<String>,
    pub recordings: Vec<String>,
    pub transcripts: BTreeMap<String, String>,
    pub photo_texts: BTreeMap<String, String>,
    /// The photos and voice recordings removed while their texts stay,
    /// as for [`Note::removed_photos`] and [`Note::removed_recordings`].
    pub removed_photos: Vec<String>,
    pub removed_recordings: Vec<String>,
    /// The recordings and photos whose texts were removed while they
    /// stay, as for [`Note::removed_transcripts`] and
    /// [`Note::removed_photo_texts`].
    pub removed_transcripts: Vec<String>,
    pub removed_photo_texts: Vec<String>,
    /// A merged Note's attached files with their Attachment Texts, those
    /// removed and those whose texts were removed, as for
    /// [`Note::attachments`]; an Amend has none.
    pub attachments: Vec<Attachment>,
    pub attachment_texts: BTreeMap<String, String>,
    pub removed_attachments: Vec<Attachment>,
    pub removed_attachment_texts: Vec<String>,
    /// The boxes of `text` as they show now, as for [`Note::boxes`].
    pub boxes: Vec<ShownBox>,
    /// The language its Code text is coloured by, as for
    /// [`Note::code_language`]: its own (obf-1236), under
    /// [`keys::LANGUAGE`] as a Note keeps it; a merged Note's that of the
    /// Note.
    pub code_language: Option<String>,
    /// When `text` was last edited, as the Dart core's `modified` (#183):
    /// the date of the text that shows, once more than the text it was
    /// captured with is kept; `None` while it was never edited. Whatever
    /// date it shows, [`Section::created`] stays.
    pub modified: Option<DateTime<Utc>>,
    /// Who edited `text` last, as their Profile shows
    /// ([`Store::editor_of`]): the user's own Profile for an edit on one
    /// of their Devices; `None` while it was never edited (`modified` is
    /// `None`) and for a writer not known.
    pub edited_by: Option<Profile>,
}

/// An Amend's Section in the trash (obf-1349), as the Dart core's
/// `TrashedSection`: the `section` as it read, the Note it belongs to and
/// when it was deleted.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TrashedSection {
    pub section: Section,
    pub note: Note,
    pub trashed: DateTime<Utc>,
}

impl TrashedSection {
    /// When it is purged.
    pub fn purge_at(&self) -> DateTime<Utc> {
        self.trashed.saturating_add(Notes::trash_keep())
    }
}

/// What a text is split from ([`Notes::split_to_own_note`]): the text,
/// its format, boxes and language, the place the new Note goes, and the
/// Notes whose own Hidden from AI mark it takes on.
struct SplitFrom {
    text: String,
    format: String,
    boxes: Vec<ShownBox>,
    language: Option<String>,
    place: Option<String>,
    marked: Vec<String>,
}

/// Whether `c` is a space, a tab or a line break: all [`has_words`],
/// [`blank_lines_off`] and [`cut`] take as blank, as the Dart core's.
fn blank(c: u8) -> bool {
    matches!(c, b' ' | b'\t' | b'\n' | b'\r')
}

/// Whether `text` holds anything but blanks ([`blank`]).
fn has_words(text: &str) -> bool {
    text.bytes().any(|c| !blank(c))
}

/// `text` without the blank lines it starts with and the blanks it ends
/// with; its first line keeps its indent.
fn blank_lines_off(text: &str) -> &str {
    let bytes = text.as_bytes();
    let mut from = 0;
    let mut i = 0;
    while let Some(&c) = bytes.get(i)
        && blank(c)
    {
        if c == b'\n' {
            from = i.saturating_add(1);
        }
        i = i.saturating_add(1);
    }
    if i == bytes.len() {
        return "";
    }
    let mut to = bytes.len();
    while to > from && bytes.get(to.saturating_sub(1)).is_some_and(|&c| blank(c)) {
        to = to.saturating_sub(1);
    }
    text.get(from..to).unwrap_or("")
}

/// The text left of `before` and `after` once a part between them was
/// cut out: as they are when the cut was inside a line; else the blank
/// lines around the cut taken down to one, the line breaks of a whole
/// line cut out to one, the indent of the first line after kept.
fn cut(before: &str, after: &str) -> String {
    let (b, a) = (before.as_bytes(), after.as_bytes());
    let mut to = b.len();
    let mut breaks: usize = 0;
    while to > 0 && b.get(to.saturating_sub(1)).is_some_and(|&c| blank(c)) {
        if b.get(to.saturating_sub(1)) == Some(&b'\n') {
            breaks = breaks.saturating_add(1);
        }
        to = to.saturating_sub(1);
    }
    let mut from = 0;
    for (i, &c) in a.iter().enumerate() {
        if !blank(c) {
            break;
        }
        if c == b'\n' {
            breaks = breaks.saturating_add(1);
            from = i.saturating_add(1);
        }
    }
    if breaks == 0 {
        return format!("{before}{after}");
    }
    let left = before.get(..to).unwrap_or("");
    let right = after.get(from..).unwrap_or("");
    if left.is_empty() {
        return right.to_string();
    }
    if !has_words(right) {
        return left.to_string();
    }
    if before.ends_with('\n') && (after.starts_with('\n') || after.starts_with("\r\n")) {
        breaks = breaks.saturating_sub(1);
    }
    format!("{left}{}{right}", "\n".repeat(breaks.min(2)))
}

/// An error unless `file` is small enough to attach.
fn require_size(file: &NewFile) -> Result<()> {
    if file.bytes.len() as u64 > MAX_FILE_BYTES {
        return Err(Error::Invalid(format!(
            "{} is larger than {MAX_FILE_BYTES} bytes",
            file.name
        )));
    }
    Ok(())
}

/// An error unless `format` is a format this version writes.
fn require_format(format: &str) -> Result<()> {
    if text_format::KNOWN.contains(&format) {
        Ok(())
    } else {
        Err(Error::Invalid(format!("not a format known here: {format}")))
    }
}

impl Section {
    /// When the Section was captured, by Amend or as the merged Note; an
    /// edit of its text leaves it as it is.
    pub fn created(&self) -> DateTime<Utc> {
        self.captured
    }

    /// `text` as it shows, as for [`Note::shown_text`].
    pub fn shown_text(&self) -> String {
        shown_text(&self.text, self.text_editable, &self.boxes)
    }

    /// [`Section::shown_text`] as it reads without its marks, as for
    /// [`Note::visible_text`].
    pub fn visible_text(&self) -> String {
        text_format::visible(&self.text_format, &self.shown_text())
    }

    /// Its photos shown beside its text, as for [`Note::photos_beside`].
    pub fn photos_beside(&self) -> Vec<String> {
        crate::markdown::image::beside(&self.text_format, &self.text, &self.photos)
    }
}

/// The name a Note's `shown_text` in `format` is shown by
/// ([`Note::shown_name`]); empty when it shows no words.
fn name_shown(format: &str, shown_text: &str) -> String {
    let screen = text_format::screen(format, extracted_text::unheaded(shown_text));
    if dart_trim(&screen).is_empty() {
        String::new()
    } else {
        screen
    }
}

/// Whether a Note whose stored text is `text`, with `boxes`, shows words
/// as its name ([`Note::shown_name`]), decided exactly: none when it is
/// blank, else by the text alone where that tells
/// ([`certainly_shows_words`]), else by working the name out (obf-1395).
fn shows_words(text: &StoredText, boxes: &[ShownBox]) -> bool {
    if dart_trim(&text.text).is_empty() {
        return false;
    }
    if certainly_shows_words(&text.format, &text.text) {
        return true;
    }
    let shown = shown_text(&text.text, text.editable, boxes);
    !name_shown(&text.format, &shown).is_empty()
}

/// The marks without which nothing of a formatted text hides its
/// letters ([`certainly_shows_words`]).
const HIDING_MARKS: [&str; 6] = ["](", "]{", "=={", "```", "~~~", "|"];

/// Whether the Note whose stored text is `text` in `format` certainly
/// shows words as its name ([`Note::shown_name`]), told from the text
/// alone by looking for a few marks and a letter in it (obf-1395). Never
/// yes for a text whose name is empty; no for some that show words,
/// whose name [`Notes`] then works out.
///
/// What can hide every word of a text: an Extracted text header
/// ([`extracted_text::unheaded`], `8<` in its scissors line), in any
/// format; in a formatted one also a link's or an image's destination
/// (`](`), the names of a bracketed or a doodle's span (`]{`) and of a
/// highlight's colour (`=={`), a code fence's info string (three
/// backticks or tildes), a table's delimiter row, the line marking its
/// first column and its cells beyond its header's (`|`, which every
/// delimiter row holds) and a numbered item's number. A text of any other format shows all it holds but a
/// box's id, whose glyph stays; a formatted one without those marks
/// shows every letter, and every character beyond ASCII that is no
/// space Dart's `trim` takes off. As the Dart core's
/// `certainlyShowsWords`.
pub(crate) fn certainly_shows_words(format: &str, text: &str) -> bool {
    if text.contains("8<") {
        return false;
    }
    if format != text_format::MARKDOWN {
        return !dart_trim(text).is_empty();
    }
    if HIDING_MARKS.iter().any(|mark| text.contains(mark)) {
        return false;
    }
    // Beyond ASCII, every character but a space Dart's `trim` takes off
    // shows.
    let shows = |c: char| c.is_ascii_alphabetic() || (!c.is_ascii() && !is_space(c));
    text.chars().any(shows)
}

/// `text` with each of `boxes` in the glyph of its state and no ids,
/// when `editable`; else as it is.
fn shown_text(text: &str, editable: bool, boxes: &[ShownBox]) -> String {
    if !editable {
        return text.to_string();
    }
    if boxes.is_empty() {
        return text_boxes::strip(text);
    }
    let ticks = boxes
        .iter()
        .filter_map(|b| Some((b.id.clone(), b.last.clone()?)))
        .collect();
    text_boxes::shown(text, &ticks).text
}

/// A photo or a voice recording of a Note, by its hash.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Blob {
    pub note_id: String,
    pub hash: String,
}

/// The largest file that can be attached: the most a bundle, a Backup
/// and the local network carry of one (ADR 0003, 0047).
pub const MAX_FILE_BYTES: u64 = 256 << 20;

/// The largest whole number a size or a page count is read as: what a
/// double holds exactly, so both cores read the same.
const MAX_COUNT: u64 = 1 << 53;

/// The most characters of a file's name kept.
const MAX_NAME_CHARS: usize = 255;

/// The media type of a file no app named one for.
pub const UNKNOWN_TYPE: &str = "application/octet-stream";

/// A file attached to a Note (ADR 0047): its bytes are a blob, kept by
/// its hash; the rest is what the attaching Device wrote down. Another
/// person's Device may have written it, so it is read as data only: a
/// name without folders or control characters, a media type of the
/// usual shape, numbers that are whole.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Attachment {
    pub hash: String,
    /// Its file name, without any folder; empty when none was given.
    pub name: String,
    /// Its media type in lower case, such as `application/pdf`;
    /// [`UNKNOWN_TYPE`] when none was given.
    pub media_type: String,
    /// Its size in bytes.
    pub size: u64,
    /// How many pages it has, when the attaching Device or one after it
    /// ([`Notes::set_attachment_pages`]) counted them.
    pub pages: Option<u64>,
    /// Whether only a computer reads its text (Q645,
    /// [`file_text::computer_reads`]); until one has, a phone shows that
    /// the text follows from the computer.
    pub computer: bool,
}

impl Attachment {
    /// What the file is, as far as its text goes.
    pub fn kind(&self) -> FileKind {
        file_text::kind_of(&self.name, &self.media_type)
    }

    /// The attachment `hash` from the value of its field: whatever does
    /// not read is left empty, never an error.
    pub fn read(hash: &str, value: &str) -> Attachment {
        let json = serde_json::from_str::<serde_json::Value>(value).ok();
        let object = json.as_ref().and_then(serde_json::Value::as_object);
        let field = |key: &str| object.and_then(|o| o.get(key));
        let count = |key: &str| {
            field(key)
                .and_then(serde_json::Value::as_u64)
                .filter(|n| *n <= MAX_COUNT)
        };
        Attachment {
            hash: hash.to_string(),
            name: clean_name(field("name").and_then(|v| v.as_str()).unwrap_or("")),
            media_type: clean_type(field("type").and_then(|v| v.as_str()).unwrap_or("")),
            size: count("size").unwrap_or(0),
            pages: count("pages"),
            computer: field("computer") == Some(&serde_json::Value::Bool(true)),
        }
    }

    /// The value of its field: JSON, keys sorted, `computer` only when
    /// true and `pages` only when counted.
    pub fn value(&self) -> String {
        let mut out = serde_json::Map::new();
        if self.computer {
            out.insert("computer".into(), true.into());
        }
        out.insert("name".into(), self.name.clone().into());
        if let Some(pages) = self.pages {
            out.insert("pages".into(), pages.into());
        }
        out.insert("size".into(), self.size.into());
        out.insert("type".into(), self.media_type.clone().into());
        serde_json::Value::Object(out).to_string()
    }
}

/// A file to attach: its name, the media type the app was told (empty,
/// or `application/octet-stream`, for the one its name's ending says,
/// [`file_text::media_type_of`]), its bytes and, for a PDF, how many
/// pages it has when the app counted them ([`crate::pdf::page_count`] on
/// the desktop).
#[derive(Debug, Clone, Copy)]
pub struct NewFile<'b> {
    pub name: &'b str,
    pub media_type: &'b str,
    pub bytes: &'b [u8],
    pub pages: Option<u64>,
}

/// `name` as a file's name is kept: the part after its last `/` or `\`,
/// without control characters and the marks that turn the direction of
/// text (which could make `exe.pdf` of `fdp.exe`), its blanks at the
/// ends trimmed, at most [`MAX_NAME_CHARS`] characters; `.` and `..` are
/// no name.
pub fn clean_name(name: &str) -> String {
    let base = name.rsplit(['/', '\\']).next().unwrap_or(name);
    let kept: String = base
        .chars()
        .filter(|&c| {
            !(c < ' '
                || ('\u{7f}'..='\u{9f}').contains(&c)
                || ('\u{202a}'..='\u{202e}').contains(&c)
                || ('\u{2066}'..='\u{2069}').contains(&c)
                || c == '\u{200e}'
                || c == '\u{200f}')
        })
        .collect();
    let trimmed: String = dart_trim(&kept).chars().take(MAX_NAME_CHARS).collect();
    let trimmed = dart_trim(&trimmed);
    if trimmed == "." || trimmed == ".." {
        String::new()
    } else {
        trimmed.to_string()
    }
}

/// `media_type` as a file's media type is kept: in lower case, without
/// its parameters, when it has the shape `type/subtype` of letters,
/// digits and `!#$&^_.+-`, at most 127 characters; [`UNKNOWN_TYPE`]
/// otherwise.
pub fn clean_type(media_type: &str) -> String {
    let bare = media_type.split(';').next().unwrap_or("");
    let lower = dart_trim(bare).to_ascii_lowercase();
    let part = |p: &str| {
        !p.is_empty()
            && p.bytes()
                .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b"!#$&^_.+-".contains(&b))
    };
    match lower.split_once('/') {
        Some((top, sub)) if lower.len() <= 127 && part(top) && part(sub) => lower,
        _ => UNKNOWN_TYPE.to_string(),
    }
}

/// Reading Notes.
pub struct Notes<'a> {
    store: &'a Store,
}

impl<'a> Notes<'a> {
    /// How long a deleted Note stays in the trash before it is purged.
    pub fn trash_keep() -> Duration {
        Duration::days(30)
    }

    /// How long after Capture the Nudge comes when none was picked (UI
    /// laws, "Capture").
    pub fn default_nudge() -> Duration {
        Duration::hours(1)
    }

    pub fn new(store: &'a Store) -> Notes<'a> {
        Notes { store }
    }

    /// Captures a new Note at the store's now with `text`, filed into the
    /// Area or Topic `place` when one is given, nudged `nudge_in` from now
    /// while it is Unsorted. The text is kept as given.
    pub fn capture(
        &self,
        text: &str,
        place: Option<&str>,
        nudge_in: Option<Duration>,
    ) -> Result<Note> {
        self.capture_full(text, text_format::PLAIN, place, nudge_in, &[], &[], &[])
    }

    /// Captures a new Note as [`Notes::capture`] does, its text in
    /// `format`.
    pub fn capture_as(
        &self,
        text: &str,
        format: &str,
        place: Option<&str>,
        nudge_in: Option<Duration>,
    ) -> Result<Note> {
        self.capture_full(text, format, place, nudge_in, &[], &[], &[])
    }

    /// Captures a new Note as [`Notes::capture`] does, with `photos` and
    /// voice `recordings`; the text may be empty for a photo or voice
    /// Note. The photos are kept without their metadata.
    pub fn capture_with(
        &self,
        text: &str,
        place: Option<&str>,
        nudge_in: Option<Duration>,
        photos: &[Vec<u8>],
        recordings: &[Vec<u8>],
    ) -> Result<Note> {
        self.capture_full(
            text,
            text_format::PLAIN,
            place,
            nudge_in,
            photos,
            recordings,
            &[],
        )
    }

    /// Captures a new Note as [`Notes::capture_with`] does, with `files`
    /// attached (ADR 0047): the text may be empty for a Note made from a
    /// file alone, which shows the file as its card
    /// ([`Note::alone_file`]). The files are kept as they are; one larger
    /// than [`MAX_FILE_BYTES`] is refused and nothing is written.
    pub fn capture_with_files(
        &self,
        text: &str,
        place: Option<&str>,
        nudge_in: Option<Duration>,
        photos: &[Vec<u8>],
        recordings: &[Vec<u8>],
        files: &[NewFile],
    ) -> Result<Note> {
        self.capture_full(
            text,
            text_format::PLAIN,
            place,
            nudge_in,
            photos,
            recordings,
            files,
        )
    }

    #[expect(
        clippy::too_many_arguments,
        reason = "its inputs are separate values its callers hold; a struct for them would be built only to be taken apart"
    )]
    fn capture_full(
        &self,
        text: &str,
        format: &str,
        place: Option<&str>,
        nudge_in: Option<Duration>,
        photos: &[Vec<u8>],
        recordings: &[Vec<u8>],
        files: &[NewFile],
    ) -> Result<Note> {
        require_format(format)?;
        for file in files {
            require_size(file)?;
        }
        if let Some(place) = place
            && !Places::new(self.store).is_place(place)?
        {
            return Err(Error::Invalid(format!("not an Area or Topic: {place}")));
        }
        if let Some(place) = place
            && !self.store.may_write_in(place)?
        {
            return Err(Error::Invalid(format!(
                "no role in the Shared Area of {place}"
            )));
        }
        let id = format!("note:{}", self.store.new_id()?);
        let now = self.store.now();
        let at = Some(now);
        // The bytes are kept before the log names them.
        let photos = photos
            .iter()
            .map(|p| self.store.put_photo(p))
            .collect::<Result<Vec<_>>>()?;
        let audio = recordings
            .iter()
            .map(|r| self.store.put_audio(r))
            .collect::<Result<Vec<_>>>()?;
        let files = files
            .iter()
            .map(|f| self.keep_file(f))
            .collect::<Result<Vec<_>>>()?;
        self.store.batch(|| {
            let s = self.store;
            s.append(&id, keys::TYPE, Some(keys::TYPE_NOTE), at)?;
            s.append(&id, keys::CAPTURED, Some(&dart_iso(now)), at)?;
            let text = StoredText::of(format, &Self::boxed(s, text, format)?, text_format::VERSION)
                .encode();
            s.append(&id, keys::TEXT, Some(&text), at)?;
            if let Some(place) = place {
                s.append(&id, keys::PLACE, Some(place), at)?;
            }
            if let Some(nudge_in) = nudge_in {
                s.append(
                    &id,
                    keys::NUDGE,
                    Some(&dart_iso(now.saturating_add(nudge_in))),
                    at,
                )?;
            }
            for hash in &photos {
                s.append(&id, &keys::photo(hash), Some(keys::ADDED), at)?;
            }
            for hash in &audio {
                s.append(&id, &keys::audio(hash), Some(keys::ADDED), at)?;
            }
            for file in &files {
                s.append(&id, &keys::file(&file.hash), Some(&file.value()), at)?;
            }
            Ok(())
        })?;
        self.by_id(&id)?
            .ok_or_else(|| Error::Invalid("the captured Note is gone".into()))
    }

    /// Adds the photo `bytes` to the Note `note_id`, without their
    /// metadata; returns the hash it is kept under.
    pub fn add_photo(&self, note_id: &str, bytes: &[u8]) -> Result<String> {
        self.require_note(note_id)?;
        let hash = self.store.put_photo(bytes)?;
        self.store
            .append(note_id, &keys::photo(&hash), Some(keys::ADDED), None)?;
        Ok(hash)
    }

    /// The bytes of the photo `hash`, or `None` when they are not on this
    /// Device (yet).
    pub fn photo_bytes(&self, hash: &str) -> Option<Vec<u8>> {
        self.store.photo(hash)
    }

    /// Whether the photo `hash` is on this Device, without reading it.
    pub fn has_photo(&self, hash: &str) -> bool {
        self.store.has_blob("photo", hash)
    }

    /// Adds the voice recording `bytes` to the Note `note_id`; returns
    /// the hash it is kept under.
    pub fn add_recording(&self, note_id: &str, bytes: &[u8]) -> Result<String> {
        self.require_note(note_id)?;
        let hash = self.store.put_audio(bytes)?;
        self.store
            .append(note_id, &keys::audio(&hash), Some(keys::ADDED), None)?;
        Ok(hash)
    }

    /// The bytes of the voice recording `hash`, or `None` when they are
    /// not on this Device (yet).
    pub fn recording_bytes(&self, hash: &str) -> Option<Vec<u8>> {
        self.store.audio(hash)
    }

    /// Whether the voice recording `hash` is on this Device, without
    /// reading it.
    pub fn has_recording(&self, hash: &str) -> bool {
        self.store.has_blob("audio", hash)
    }

    /// Attaches the file `file` to the Note `note_id` (ADR 0047), its
    /// bytes kept as they are; returns the hash they are kept under. A
    /// file larger than [`MAX_FILE_BYTES`] is refused. The same file
    /// attached again keeps one field, written anew.
    pub fn attach_file(&self, note_id: &str, file: &NewFile) -> Result<String> {
        self.require_note(note_id)?;
        require_size(file)?;
        let attachment = self.keep_file(file)?;
        self.store.append(
            note_id,
            &keys::file(&attachment.hash),
            Some(&attachment.value()),
            None,
        )?;
        Ok(attachment.hash)
    }

    /// Keeps the bytes of `file` and gives what its field holds.
    fn keep_file(&self, file: &NewFile) -> Result<Attachment> {
        let hash = self.store.put_file(file.bytes)?;
        let name = clean_name(file.name);
        // A type not named is the one its name's ending says.
        let media_type = match clean_type(file.media_type) {
            t if t == UNKNOWN_TYPE => file_text::media_type_of(&name).to_string(),
            t => t,
        };
        let size = file.bytes.len() as u64;
        let pages = file.pages.filter(|p| *p <= MAX_COUNT);
        let kind = file_text::kind_of(&name, &media_type);
        Ok(Attachment {
            hash,
            computer: file_text::computer_reads(kind, size, pages),
            name,
            media_type,
            size,
            pages,
        })
    }

    /// The bytes of the attached file `hash`, or `None` when they are not
    /// on this Device (yet).
    pub fn file_bytes(&self, hash: &str) -> Option<Vec<u8>> {
        self.store.file(hash)
    }

    /// Whether the attached file `hash` is on this Device, without
    /// reading it.
    pub fn has_file(&self, hash: &str) -> bool {
        self.store.has_blob("file", hash)
    }

    /// Puts `text`, the Attachment Text read out of the file `hash` of the
    /// Note `note_id`, a merged one included, tidied
    /// ([`file_text::tidy`]), into the Note's text as [`Notes::read_out`]
    /// does; whether it did. A text read out of a file of a kind that
    /// gives Markdown ([`FileKind::gives_markdown`]) goes in as formatted
    /// text ([`extracted_text::markdown_block`], obf-1235).
    pub fn set_attachment_text(&self, note_id: &str, hash: &str, text: &str) -> Result<bool> {
        self.require_attached(note_id, hash)?;
        let markdown = self.by_id(note_id)?.is_some_and(|n| {
            n.attachments
                .iter()
                .any(|a| a.hash == hash && a.kind().gives_markdown())
        });
        self.read_out(
            note_id,
            &keys::file_text(hash),
            &file_text::tidy(text),
            markdown,
        )
    }

    /// Puts `text`, read out of a file of the Note `note_id`, into its
    /// text at once (obf-1234): a block of its own after the text, under
    /// [`extracted_text::HEADER`] ([`extracted_text::block`]), whatever
    /// its length; nothing when it has no words. Its `field`, the file's
    /// text field, becomes null in the same batch: nothing stays beside
    /// the file, and the file counts as read, so no Device reads it again
    /// on its own. Read again, the file adds one more block. Whether it
    /// did: nothing is written, and the file stays unread for the owner's
    /// Device, while the Note is not this Device's to change
    /// ([`Store::may_change`]) or its text is in a format not known here
    /// (ADR 0018). A `markdown` text goes in as formatted text
    /// ([`extracted_text::markdown_block`]). As the Dart core's
    /// `_readOut`.
    fn read_out(&self, note_id: &str, field: &str, text: &str, markdown: bool) -> Result<bool> {
        let Some(note) = self.by_id(note_id)? else {
            return Ok(false);
        };
        if !self.may_read_out_into(&note)? {
            return Ok(false);
        }
        self.store.batch(|| {
            if !dart_trim(text).is_empty() {
                let block = if markdown {
                    extracted_text::markdown_block(&note.text_format, text)
                } else {
                    extracted_text::block(&note.text_format, text)
                };
                self.edit(note_id, &extracted_text::append(&note.text, &block))?;
            }
            self.store.append(note_id, field, None, None).map(drop)
        })?;
        Ok(true)
    }

    /// Those of the Notes `ids` this Device may change
    /// ([`Store::may_change`]), their Areas read once for all of them and
    /// a Note's entries only for a Member (obf-1069), as the Dart core's
    /// `_changeable`.
    fn changeable(&self, ids: &[String]) -> Result<HashSet<String>> {
        if ids.is_empty() {
            return Ok(HashSet::new());
        }
        let scopes = self.store.scopes_of(ids)?;
        let mut out = HashSet::new();
        for id in ids {
            let area = scopes
                .get(id)
                .map(String::as_str)
                .filter(|s| *s != crate::keys::PERSONAL_SCOPE);
            let may = self.store.may_change_in(area, || {
                Ok(self
                    .store
                    .history(id)?
                    .into_iter()
                    .find(|e| e.field == "$type")
                    .map(|e| e.device))
            })?;
            if may {
                out.insert(id.clone());
            }
        }
        Ok(out)
    }

    /// Whether text read out of a file may go into the text of `note`: it
    /// is in a format known here and the Note is this Device's to change.
    fn may_read_out_into(&self, note: &Note) -> Result<bool> {
        Ok(note.text_editable && self.store.may_change(&note.id)?)
    }

    /// Moves every Transcript, Photo Text and Attachment Text still
    /// beside a file, of a removed file too, into its Note's text
    /// (obf-1234), each as [`Notes::read_out`] puts one there, Note by
    /// Note in the order of their ids, the texts of one Note in the order
    /// their fields were first written, in one batch per Note; an empty
    /// one, of a reading that found nothing, stays as it is. Notes this
    /// Device may not change, or whose text is in a format not known
    /// here, are skipped: their owner's Device moves them. Run at each
    /// start, it moves only what came from versions before since. A
    /// voice capture still owing a Shopping List the items said
    /// ([`ShoppingLists::owed_to`]) gets them added first, as
    /// [`ShoppingLists::add_owed_lines`] adds them. Returns how many
    /// Notes it changed. As the Dart core's `moveExtractedTexts`.
    pub fn move_extracted_texts(&self, wall: &WallClock) -> Result<usize> {
        const PREFIXES: [&str; 3] = [
            keys::TRANSCRIPT_PREFIX,
            keys::OCR_PREFIX,
            keys::FILE_TEXT_PREFIX,
        ];
        let mut ids = BTreeSet::new();
        for prefix in PREFIXES {
            for (id, _) in self.store.fields_with_prefix(prefix)? {
                ids.insert(id);
            }
        }
        let mut moved: usize = 0;
        for id in ids {
            let fields = self.store.current_fields(&id)?;
            if fields.get(keys::TYPE) != Some(keys::TYPE_NOTE) {
                continue;
            }
            let texts: Vec<(String, String)> = fields
                .iter()
                .filter_map(|(key, value)| {
                    let value = value?;
                    (!dart_trim(value).is_empty() && PREFIXES.iter().any(|p| key.starts_with(p)))
                        .then(|| (key.to_string(), value.to_string()))
                })
                .collect();
            if texts.is_empty() {
                continue;
            }
            let Some(note) = self.by_id(&id)? else {
                continue;
            };
            if !self.may_read_out_into(&note)? {
                continue;
            }
            self.store.batch(|| {
                let mut text = note.text.clone();
                for (_, value) in &texts {
                    let block = extracted_text::block(&note.text_format, value);
                    text = extracted_text::append(&text, &block);
                }
                self.edit(&id, &text)?;
                // Each before its field is null, so the owed Lines are
                // settled only with the last.
                let shopping = ShoppingLists::new(self.store);
                for (key, value) in &texts {
                    self.store.append(&id, key, None, None)?;
                    if key.starts_with(keys::TRANSCRIPT_PREFIX) {
                        shopping.add_owed_lines(&id, value, wall)?;
                    }
                }
                Ok(())
            })?;
            moved = moved.saturating_add(1);
        }
        Ok(moved)
    }

    /// The attached files whose text is still to be read, newest capture
    /// first: those of a kind with text ([`FileKind::has_text`]) not read
    /// yet, on every Note not in the trash, merged ones included, whose
    /// text may take it ([`Notes::read_out`]). On a phone (`computer`
    /// false) those only a computer reads are left out (Q645).
    pub fn unread_attachments(&self, computer: bool) -> Result<Vec<Blob>> {
        self.unread_files(|note, file| {
            note.text_editable && file.kind().has_text() && (computer || !file.computer)
        })
    }

    /// The attached PDFs still to be read whose pages nobody counted, as
    /// those of a Mail (obf-1400), in the order of
    /// [`Notes::unread_attachments`]: on every Note not in the trash,
    /// merged ones included, that is this Device's to change. Each is left
    /// to a computer until [`Notes::set_attachment_pages`] writes its
    /// count down. One another person added is left to their Devices, as
    /// whoever writes its field next to them would be shown as the one
    /// who added it ([`Store::file_added_by`]).
    pub fn uncounted_pdfs(&self) -> Result<Vec<Blob>> {
        self.unread_files(|note, file| {
            file.kind() == FileKind::Pdf
                && file.pages.is_none()
                && matches!(self.store.file_added_by(&note.id, &file.hash), Ok(None))
        })
    }

    /// Writes down that the attached PDF `hash` of the Note `note_id`, a
    /// merged one included, has `pages` pages, and anew whether only a
    /// computer reads it ([`file_text::computer_reads`]); its name, type
    /// and size stay (obf-1400). Whether it did: nothing is written for a
    /// file not there, no PDF or counted already, for a number no page
    /// count is read as, and on a Note that is not this Device's to change
    /// ([`Store::may_change`]).
    pub fn set_attachment_pages(&self, note_id: &str, hash: &str, pages: u64) -> Result<bool> {
        if pages > MAX_COUNT {
            return Ok(false);
        }
        let Some(note) = self.by_id(note_id)? else {
            return Ok(false);
        };
        let Some(file) = note.attachments.into_iter().find(|a| a.hash == hash) else {
            return Ok(false);
        };
        let kind = file.kind();
        if kind != FileKind::Pdf || file.pages.is_some() || !self.store.may_change(note_id)? {
            return Ok(false);
        }
        let counted = Attachment {
            pages: Some(pages),
            computer: file_text::computer_reads(kind, file.size, Some(pages)),
            ..file
        };
        self.store
            .append(note_id, &keys::file(hash), Some(&counted.value()), None)?;
        Ok(true)
    }

    /// The attached files not read yet that `wanted` takes, newest capture
    /// first, on every Note not in the trash, merged ones included, that
    /// is this Device's to change.
    fn unread_files(&self, wanted: impl Fn(&Note, &Attachment) -> bool) -> Result<Vec<Blob>> {
        let waits = |note: &Note, file: &Attachment| {
            wanted(note, file)
                && !note.attachment_texts.contains_key(&file.hash)
                && !note.removed_attachment_texts.contains(&file.hash)
        };
        let mut notes = Vec::new();
        for id in self.store.entities_of_type(keys::TYPE_NOTE)? {
            if let Some(note) = self.by_id(&id)?
                && !note.is_trashed()
                && note.attachments.iter().any(|a| waits(&note, a))
            {
                notes.push(note);
            }
        }
        let ids: Vec<String> = notes.iter().map(|n| n.id.clone()).collect();
        let changeable = self.changeable(&ids)?;
        notes.retain(|n| changeable.contains(&n.id));
        // By id within one capture time, so both cores list them alike.
        notes.sort_by(|a, b| b.captured.cmp(&a.captured).then_with(|| a.id.cmp(&b.id)));
        let mut out = Vec::new();
        for note in &notes {
            for file in &note.attachments {
                if waits(note, file) {
                    out.push(Blob {
                        note_id: note.id.clone(),
                        hash: file.hash.clone(),
                    });
                }
            }
        }
        Ok(out)
    }

    /// Whether this Device may remove the attached file `hash` of the
    /// Note `note_id`, a merged one included: the file is there, and the
    /// Note is this Device's to change.
    pub fn may_remove_attachment(&self, note_id: &str, hash: &str) -> Result<bool> {
        let Some(note) = self.by_id(note_id)? else {
            return Ok(false);
        };
        if !note.attachments.iter().any(|a| a.hash == hash) {
            return Ok(false);
        }
        self.store.may_change(note_id)
    }

    /// Removes the attached file `hash` from the Note `note_id`; nothing
    /// else changes, its text read out stays in the Note's text (ADR
    /// 0020, obf-1234). Refused unless [`Notes::may_remove_attachment`].
    pub fn remove_attachment(&self, note_id: &str, hash: &str) -> Result<()> {
        self.require_attached(note_id, hash)?;
        if !self.may_remove_attachment(note_id, hash)? {
            return Err(Error::Invalid(format!(
                "the file {hash} of {note_id} may not be removed here"
            )));
        }
        self.store.append(note_id, &keys::file(hash), None, None)?;
        self.store.drop_removed_blobs().map(drop)
    }

    /// Whether this Device may move the attached file `hash` of the Note
    /// `note_id`, a merged one included, to the Note `into_id` (obf-1404):
    /// two Notes, the file there, the first Note and the one it is merged
    /// into not in the trash, the second in the lists, both this Device's
    /// to change ([`Store::may_change`]), and Hidden from AI and a Shared
    /// Area not meeting, as for a Merge ([`Notes::merge`]). What the apps
    /// offer under Move to another Note….
    pub fn may_move_attachment(&self, note_id: &str, hash: &str, into_id: &str) -> Result<bool> {
        if !self.may_pass_attachment(note_id, hash, into_id)? {
            return Ok(false);
        }
        match self.refuse_hidden_merge(&[note_id.to_string()], into_id) {
            Ok(()) => Ok(true),
            Err(Error::HiddenFromAi(_)) => Ok(false),
            Err(e) => Err(e),
        }
    }

    /// [`Notes::may_move_attachment`] but for Hidden from AI.
    fn may_pass_attachment(&self, note_id: &str, hash: &str, into_id: &str) -> Result<bool> {
        if note_id == into_id || self.leaving(note_id, hash)?.is_none() {
            return Ok(false);
        }
        let listed = self
            .by_id(into_id)?
            .is_some_and(|n| !n.is_trashed() && !n.is_merged());
        Ok(listed && self.store.may_change(into_id)?)
    }

    /// Moves the attached file `hash` from the Note `note_id`, a merged
    /// one included, to the Note `into_id` (obf-1404), in one batch: the
    /// second holds it, its name, type, size and pages as they read,
    /// before the first lets it go, so its bytes always have a Note. One
    /// that holds the file already keeps it as it is, and the first only
    /// lets it go.
    ///
    /// The text read out of the file stays in the first Note's text:
    /// nothing there says which file a block came from or where it ends
    /// (obf-1234). In the second the file waits to be read as one just
    /// attached, unless it was read there before. Refused unless
    /// [`Notes::may_move_attachment`], with [`Error::HiddenFromAi`] where
    /// Hidden from AI and a Shared Area would meet.
    pub fn move_attachment(&self, note_id: &str, hash: &str, into_id: &str) -> Result<()> {
        self.require_attached(note_id, hash)?;
        let refused = || {
            Error::Invalid(format!(
                "the file {hash} of {note_id} may not be moved to {into_id} here"
            ))
        };
        let (file, _) = self.leaving(note_id, hash)?.ok_or_else(refused)?;
        if !self.may_pass_attachment(note_id, hash, into_id)? {
            return Err(refused());
        }
        self.refuse_hidden_merge(&[note_id.to_string()], into_id)?;
        let held = self
            .by_id(into_id)?
            .is_some_and(|n| n.attachments.iter().any(|a| a.hash == hash));
        self.store.batch(|| {
            let s = self.store;
            if !held {
                s.append(into_id, &keys::file(hash), Some(&file.value()), None)?;
            }
            s.append(note_id, &keys::file(hash), None, None).map(drop)
        })
    }

    /// Makes a Note of the attached file `hash` of the Note `note_id`, a
    /// merged one included (obf-1404), and gives its id: a Plain Note
    /// captured now without a text, filed where the Note lies (the one it
    /// is merged into), Unsorted when that is, which takes the file as
    /// [`Notes::move_attachment`] moves it, in the same batch. The file
    /// waits to be read, and its text becomes the Note's. It carries the
    /// Hidden from AI mark when the Note, or the one it is merged into,
    /// carries one of its own, as [`Notes::split_to_own_note`]. Refused
    /// for a Note in the trash or merged into one, and unless
    /// [`Notes::may_remove_attachment`].
    pub fn note_of_attachment(&self, note_id: &str, hash: &str) -> Result<String> {
        self.require_attached(note_id, hash)?;
        let Some((file, shown)) = self.leaving(note_id, hash)? else {
            return Err(Error::Invalid(format!(
                "the file {hash} of {note_id} may not leave it here"
            )));
        };
        let hidden = self.store.is_marked_hidden_from_ai(note_id)?
            || self.store.is_marked_hidden_from_ai(&shown.id)?;
        self.store.batch(|| {
            let s = self.store;
            let made = self.capture("", shown.place.as_deref(), None)?.id;
            s.append(&made, &keys::file(hash), Some(&file.value()), None)?;
            if hidden {
                s.append(
                    &crate::hidden::keys::of(&made),
                    crate::hidden::keys::HIDDEN,
                    Some(crate::hidden::keys::ON),
                    None,
                )?;
            }
            s.append(note_id, &keys::file(hash), None, None)?;
            Ok(made)
        })
    }

    /// The attached file `hash` of the Note `note_id` and the Note that
    /// shows it, the one `note_id` is merged into or itself; `None` when it
    /// is not there or may not leave: neither Note may be in the trash, and
    /// `note_id` is this Device's to change.
    fn leaving(&self, note_id: &str, hash: &str) -> Result<Option<(Attachment, Note)>> {
        let Some(note) = self.by_id(note_id)?.filter(|n| !n.is_trashed()) else {
            return Ok(None);
        };
        let Some(file) = note.attachments.iter().find(|a| a.hash == hash).cloned() else {
            return Ok(None);
        };
        let shown = match note.merged_into.clone() {
            Some(into) => self.by_id(&into)?,
            None => Some(note),
        };
        let Some(shown) = shown.filter(|n| !n.is_trashed()) else {
            return Ok(None);
        };
        Ok(self.store.may_change(note_id)?.then_some((file, shown)))
    }

    /// An error unless `hash` is a file attached to the Note `note_id`.
    fn require_attached(&self, note_id: &str, hash: &str) -> Result<()> {
        let held = self
            .by_id(note_id)?
            .is_some_and(|n| n.attachments.iter().any(|a| a.hash == hash));
        if held {
            Ok(())
        } else {
            Err(Error::Invalid(format!("not a file of {note_id}: {hash}")))
        }
    }

    /// Puts `text`, the Transcript of the voice recording `hash` of the
    /// Note `note_id`, a merged one included, into the Note's text as
    /// [`Notes::read_out`] does; whether it did. The recording stays as
    /// it is.
    pub fn set_transcript(&self, note_id: &str, hash: &str, text: &str) -> Result<bool> {
        let held = self
            .by_id(note_id)?
            .is_some_and(|n| n.recordings.iter().any(|h| h == hash));
        if !held {
            return Err(Error::Invalid(format!(
                "not a recording of {note_id}: {hash}"
            )));
        }
        self.read_out(note_id, &keys::transcript(hash), text, false)
    }

    /// Puts `text`, the Photo Text of the photo `hash` of the Note
    /// `note_id`, a merged one included, into the Note's text as
    /// [`Notes::read_out`] does; whether it did. The photo stays as it is.
    pub fn set_photo_text(&self, note_id: &str, hash: &str, text: &str) -> Result<bool> {
        let held = self
            .by_id(note_id)?
            .is_some_and(|n| n.photos.iter().any(|h| h == hash));
        if !held {
            return Err(Error::Invalid(format!("not a photo of {note_id}: {hash}")));
        }
        self.read_out(note_id, &keys::ocr(hash), text, false)
    }

    /// The voice recordings not transcribed yet, newest capture first:
    /// those of every Note not in the trash, merged ones included, whose
    /// text may take their Transcript ([`Notes::read_out`]).
    pub fn untranscribed(&self) -> Result<Vec<Blob>> {
        self.waiting(keys::AUDIO_PREFIX, keys::transcript)
    }

    /// The photos not read yet, newest capture first, as for
    /// [`Notes::untranscribed`].
    pub fn unread_photos(&self) -> Result<Vec<Blob>> {
        self.waiting(keys::PHOTO_PREFIX, keys::ocr)
    }

    /// Whether this Device may remove the photo `hash` of the Note
    /// `note_id`, a merged one included: the photo is there, and the Note
    /// is this Device's to change ([`Store::may_change`]).
    pub fn may_remove_photo(&self, note_id: &str, hash: &str) -> Result<bool> {
        let held = self
            .by_id(note_id)?
            .is_some_and(|n| n.photos.iter().any(|h| h == hash));
        if !held {
            return Ok(false);
        }
        self.store.may_change(note_id)
    }

    /// Whether this Device may remove the voice recording `hash` of the
    /// Note `note_id`, a merged one included: the recording is there,
    /// with or without a Transcript, and the Note is this Device's to
    /// change ([`Store::may_change`]).
    pub fn may_remove_recording(&self, note_id: &str, hash: &str) -> Result<bool> {
        let held = self
            .by_id(note_id)?
            .is_some_and(|n| n.recordings.iter().any(|h| h == hash));
        if !held {
            return Ok(false);
        }
        self.store.may_change(note_id)
    }

    /// Removes the photo `hash` from the Note `note_id`; nothing else
    /// changes, its text read out stays in the Note's text (ADR 0020,
    /// obf-1234). The edit syncs like any other; every Device lets the
    /// bytes go once no Note refers to them. Refused unless
    /// [`Notes::may_remove_photo`].
    pub fn remove_photo(&self, note_id: &str, hash: &str) -> Result<()> {
        let held = self
            .by_id(note_id)?
            .is_some_and(|n| n.photos.iter().any(|h| h == hash));
        if !held {
            return Err(Error::Invalid(format!("not a photo of {note_id}: {hash}")));
        }
        if !self.may_remove_photo(note_id, hash)? {
            return Err(Error::Invalid(format!(
                "the photo {hash} of {note_id} may not be removed here"
            )));
        }
        self.store.append(note_id, &keys::photo(hash), None, None)?;
        self.store.drop_removed_blobs().map(drop)
    }

    /// Removes the voice recording `hash` from the Note `note_id`, as
    /// [`Notes::remove_photo`] removes a photo. Refused unless
    /// [`Notes::may_remove_recording`].
    pub fn remove_recording(&self, note_id: &str, hash: &str) -> Result<()> {
        let held = self
            .by_id(note_id)?
            .is_some_and(|n| n.recordings.iter().any(|h| h == hash));
        if !held {
            return Err(Error::Invalid(format!(
                "not a recording of {note_id}: {hash}"
            )));
        }
        if !self.may_remove_recording(note_id, hash)? {
            return Err(Error::Invalid(format!(
                "the recording {hash} of {note_id} may not be removed here"
            )));
        }
        self.store.append(note_id, &keys::audio(hash), None, None)?;
        self.store.drop_removed_blobs().map(drop)
    }

    /// Whether this Device may remove `detail` from the Capture Context
    /// of the Note or Section `id`, a merged Note included: it shows
    /// there, and the Note or Section is this Device's to change
    /// ([`Store::may_change`]).
    pub fn may_remove_captured(&self, id: &str, detail: CapturedDetail) -> Result<bool> {
        match self.captured_of(id)? {
            Some(context) if context.holds(detail) => self.store.may_change(id),
            _ => Ok(false),
        }
    }

    /// Removes `detail` from the Capture Context of the Note or Section
    /// `id` (ADR 0037): its fields set to null, an edit like any other,
    /// signed, synced and judged by the roles of a Shared Area. The
    /// capture time and every other detail stay. Refused unless
    /// [`Notes::may_remove_captured`].
    pub fn remove_captured(&self, id: &str, detail: CapturedDetail) -> Result<()> {
        if self.captured_of(id)?.is_none() {
            return Err(Error::Invalid(format!("not a Note or Section: {id}")));
        }
        if !self.may_remove_captured(id, detail)? {
            return Err(Error::Invalid(format!(
                "the {} of {id} may not be removed here",
                detail.name()
            )));
        }
        self.store.batch(|| {
            for field in detail.fields() {
                self.store.append(id, field, None, None)?;
            }
            Ok(())
        })
    }

    /// The Capture Context of the Note or Section `id`, or `None` when it
    /// is neither.
    fn captured_of(&self, id: &str) -> Result<Option<CaptureContext>> {
        let fields = self.store.current_fields(id)?;
        match fields.get(keys::TYPE) {
            Some(keys::TYPE_NOTE) => Ok(self.by_id(id)?.map(|n| n.context)),
            Some(keys::TYPE_SECTION) => {
                let note = fields.get(keys::NOTE).unwrap_or_default().to_string();
                Ok(self.section(id, &note, &fields)?.map(|s| s.context))
            }
            _ => Ok(None),
        }
    }

    /// The photos or recordings, fields under `prefix` holding
    /// [`keys::ADDED`], without their `text` field, newest capture first:
    /// those of every Note not in the trash, merged ones included, whose
    /// text may take their text ([`Notes::read_out`]). Told from the fields of the Notes
    /// holding one, read in one query, without making a Note: made one by
    /// one, they held the reader up for each photo or recording read after
    /// an import (obf-1094), as the Dart core's `_waiting`.
    fn waiting(&self, prefix: &str, text: fn(&str) -> String) -> Result<Vec<Blob>> {
        let holding: HashSet<String> = self
            .store
            .fields_with_prefix(prefix)?
            .into_iter()
            .map(|(id, _)| id)
            .collect();
        let mut ids = self.store.ever_of_type(keys::TYPE_NOTE)?;
        ids.retain(|id| holding.contains(id));
        let mut read = self
            .store
            .current_fields_of(ids.iter().map(String::as_str))?;
        let mut notes = Vec::new();
        for id in ids {
            let Some(fields) = read.remove(&id) else {
                continue;
            };
            if fields.get(keys::TYPE) != Some(keys::TYPE_NOTE)
                || fields.get(keys::TRASHED).is_some()
            {
                continue;
            }
            let Some(captured) = fields.get(keys::CAPTURED) else {
                continue;
            };
            // Absent means not read yet; null or a text, read.
            let hashes: Vec<String> = added(&fields, prefix)
                .into_iter()
                .filter(|hash| {
                    let field = text(hash);
                    !fields.iter().any(|(key, _)| key == field.as_str())
                })
                .collect();
            if hashes.is_empty() || !StoredText::read(fields.get(keys::TEXT)).editable {
                continue;
            }
            notes.push((parse_time(captured)?, id, hashes));
        }
        let ids: Vec<String> = notes.iter().map(|(_, id, _)| id.clone()).collect();
        let changeable = self.changeable(&ids)?;
        notes.retain(|(_, id, _)| changeable.contains(id));
        notes.sort_by_key(|(captured, _, _)| std::cmp::Reverse(*captured));
        Ok(notes
            .into_iter()
            .flat_map(|(_, note_id, hashes)| {
                hashes.into_iter().map(move |hash| Blob {
                    note_id: note_id.clone(),
                    hash,
                })
            })
            .collect())
    }

    /// Files the Note `note_id` into the Area or Topic `place_id`, out of
    /// wherever it was before. A Note Hidden from AI, by its own mark or
    /// its Area's, does not go into a Shared Area
    /// ([`Error::HiddenFromAi`], #267).
    pub fn file(&self, note_id: &str, place_id: &str) -> Result<()> {
        self.require_note(note_id)?;
        if !Places::new(self.store).is_place(place_id)? {
            return Err(Error::Invalid(format!("not an Area or Topic: {place_id}")));
        }
        if let Some(area) = self.store.area_of(place_id)?
            && self.store.is_shared(&area)?
        {
            Store::refuse_hidden_from_ai(self.store.hidden_from_ai_by(note_id)?)?;
        }
        self.store
            .append(note_id, keys::PLACE, Some(place_id), None)
            .map(drop)
    }

    /// Whether this Device may take the Note `note_id` out of its Area
    /// or Topic (#268): it shows filed in one that exists, and it is this
    /// Device's to change ([`Store::may_change`]), as filing it was.
    pub fn may_unfile(&self, note_id: &str) -> Result<bool> {
        Ok(self.by_id(note_id)?.is_some_and(|n| n.place.is_some())
            && self.store.may_change(note_id)?)
    }

    /// Takes the Note `note_id` out of its Area or Topic, filed nowhere
    /// again: back in Unsorted unless something else keeps it out, such
    /// as a Routine it spawned. One entry clears the place
    /// [`Notes::file`] wrote; latest wins, so the user's other Devices
    /// follow. Refused unless [`Notes::may_unfile`].
    pub fn unfile(&self, note_id: &str) -> Result<()> {
        if !self.by_id(note_id)?.is_some_and(|n| n.place.is_some()) {
            return Err(Error::Invalid(format!("not a filed Note: {note_id}")));
        }
        if !self.store.may_change(note_id)? {
            return Err(Error::Invalid(format!(
                "{note_id} may not be taken out of its place here"
            )));
        }
        self.store
            .append(note_id, keys::PLACE, None, None)
            .map(drop)
    }

    /// Fixes the text of the Note `note_id` in place. The old text stays
    /// in the log only. A text in a format this version does not know is
    /// never overwritten (ADR 0018). The text keeps the Note's format.
    pub fn edit(&self, note_id: &str, text: &str) -> Result<()> {
        self.edit_in(note_id, text, None)
    }

    /// Fixes the text of the Note `note_id` as [`Notes::edit`] does, in
    /// `format`; a formatted text stays formatted and a code text code,
    /// whatever `format` says (ADR 0033): [`Notes::set_format`] changes
    /// them.
    pub fn edit_as(&self, note_id: &str, text: &str, format: &str) -> Result<()> {
        self.edit_in(note_id, text, Some(format))
    }

    fn edit_in(&self, note_id: &str, text: &str, format: Option<&str>) -> Result<()> {
        if let Some(format) = format {
            require_format(format)?;
        }
        let Some(note) = self.by_id(note_id)? else {
            return Err(Error::Invalid(format!("not a Note: {note_id}")));
        };
        if !note.text_editable {
            return Err(Error::Invalid(format!(
                "the text of {note_id} is in a format not known here"
            )));
        }
        let written = match note.text_format.as_str() {
            text_format::MARKDOWN | text_format::CODE => &note.text_format,
            _ => format.unwrap_or(&note.text_format),
        };
        let boxed = Self::boxed(self.store, Self::text(text)?, written)?;
        let text = StoredText::of(written, &boxed, text_format::VERSION).encode();
        self.store
            .append(note_id, keys::TEXT, Some(&text), None)
            .map(drop)
    }

    /// Puts the text of the Note `note_id` in `format` as it is: a plain
    /// text becomes formatted, for its first format, and a plain or
    /// formatted text becomes code and back (#213). A formatted text
    /// never becomes plain, and nothing is written when the format is the
    /// same. Into code the text goes as it shows, each box in the glyph of
    /// its state and without its id; out of it, its glyphs become boxes.
    ///
    /// `note_id` may name a Section too, an Amend or a Note merged into
    /// another, whose text is put in `format` on its own, by the same
    /// rules (obf-1236); refused unless [`Notes::may_edit_section`].
    pub fn set_format(&self, note_id: &str, format: &str) -> Result<()> {
        require_format(format)?;
        let (text, shown, now) = match self.by_id(note_id)? {
            Some(note) if !note.is_merged() => {
                if !note.text_editable {
                    return Err(Error::Invalid(format!(
                        "the text of {note_id} is in a format not known here"
                    )));
                }
                let shown = note.shown_text();
                (note.text, shown, note.text_format)
            }
            _ => {
                let section = self.require_section(note_id)?;
                let shown = section.shown_text();
                (section.text, shown, section.text_format)
            }
        };
        if now == format
            || (now == text_format::MARKDOWN && format == text_format::PLAIN)
            || text.trim().is_empty()
        {
            return Ok(());
        }
        let text = if format == text_format::CODE {
            shown
        } else {
            text
        };
        let boxed = Self::boxed(self.store, &text, format)?;
        let text = StoredText::of(format, &boxed, text_format::VERSION).encode();
        // A Section keeps its text under the same key as a Note.
        self.store
            .append(note_id, keys::TEXT, Some(&text), None)
            .map(drop)
    }

    /// The Section `id`, an Amend or a Note merged into another, whose
    /// text this Device may change ([`Notes::may_edit_section`]).
    fn require_section(&self, id: &str) -> Result<Section> {
        let Some(section) = self.section_by_id(id)? else {
            return Err(Error::Invalid(format!("not a Note or Section: {id}")));
        };
        if !self.may_edit_section(id)? {
            return Err(Error::Invalid(format!(
                "the text of {id} may not be changed here"
            )));
        }
        Ok(section)
    }

    /// Amends the Note `note_id` with a new Section holding `text`,
    /// captured at the store's now.
    pub fn amend(&self, note_id: &str, text: &str) -> Result<Section> {
        self.amend_as(note_id, text, text_format::PLAIN)
    }

    /// Amends the Note `note_id` as [`Notes::amend`] does, the Section's
    /// text in `format`.
    pub fn amend_as(&self, note_id: &str, text: &str, format: &str) -> Result<Section> {
        require_format(format)?;
        self.require_note(note_id)?;
        if !self.store.may_write_in(note_id)? {
            return Err(Error::Invalid(format!(
                "no role in the Shared Area of {note_id}"
            )));
        }
        let trimmed = Self::text(text)?;
        let id = format!("section:{}", self.store.new_id()?);
        let now = self.store.now();
        let at = Some(now);
        self.store.batch(|| {
            let s = self.store;
            let text = StoredText::of(
                format,
                &Self::boxed(s, trimmed, format)?,
                text_format::VERSION,
            )
            .encode();
            s.append(&id, keys::TYPE, Some(keys::TYPE_SECTION), at)?;
            s.append(&id, keys::NOTE, Some(note_id), at)?;
            s.append(&id, keys::CAPTURED, Some(&dart_iso(now)), at)?;
            s.append(&id, keys::TEXT, Some(&text), at)?;
            Ok(())
        })?;
        let fields = self.store.current_fields(&id)?;
        self.section(&id, note_id, &fields)?
            .ok_or_else(|| Error::Invalid("the new Section is gone".into()))
    }

    /// Whether this Device may edit the text of the Section `id`, an
    /// Amend or a Note merged into another (#183), as the text of a Note:
    /// it is in a format known here (ADR 0018), and the Section is this
    /// Device's to change ([`Store::may_change`]), its author's or, in a
    /// Shared Area, a Manager's.
    pub fn may_edit_section(&self, id: &str) -> Result<bool> {
        Ok(
            self.section_by_id(id)?.is_some_and(|s| s.text_editable)
                && self.store.may_change(id)?,
        )
    }

    /// Fixes the text of the Section `id` in place, as [`Notes::edit`]
    /// fixes the text of a Note: a new entry on the Section, the old text
    /// stays in the log only, and the Section keeps its place and its
    /// Capture Context. The text keeps the Section's format; its bare
    /// glyphs become Boxes (ADR 0035). Nothing is written when the text
    /// stays as it is. Refused unless [`Notes::may_edit_section`].
    pub fn edit_section(&self, id: &str, text: &str) -> Result<()> {
        self.edit_section_in(id, text, None)
    }

    /// Fixes the text of the Section `id` as [`Notes::edit_section`]
    /// does, in `format`; a formatted text stays formatted, whatever
    /// `format` says (ADR 0033).
    pub fn edit_section_as(&self, id: &str, text: &str, format: &str) -> Result<()> {
        self.edit_section_in(id, text, Some(format))
    }

    fn edit_section_in(&self, id: &str, text: &str, format: Option<&str>) -> Result<()> {
        if let Some(format) = format {
            require_format(format)?;
        }
        let Some(section) = self.section_by_id(id)? else {
            return Err(Error::Invalid(format!("not a Section: {id}")));
        };
        if !self.may_edit_section(id)? {
            return Err(Error::Invalid(format!(
                "the text of {id} may not be edited here"
            )));
        }
        let written = if section.text_format == text_format::MARKDOWN {
            text_format::MARKDOWN
        } else {
            format.unwrap_or(&section.text_format)
        };
        // A Note merged into another keeps its text under the same key.
        let boxed = Self::boxed(self.store, Self::text(text)?, written)?;
        let value = StoredText::of(written, &boxed, text_format::VERSION).encode();
        if self.store.current(id, keys::TEXT)?.as_deref() == Some(value.as_str()) {
            return Ok(());
        }
        self.store
            .append(id, keys::TEXT, Some(&value), None)
            .map(drop)
    }

    /// Splits the part `start..end` of the text of the Note or Section
    /// `id` out into a Note of its own (obf-1236), in one batch, and gives
    /// that Note, as the Dart core's `splitToOwnNote`. `id` is a Plain
    /// Note in the lists, or a Section, an Amend or a merged Note, of one,
    /// whose text is in a format known here and which this Device may
    /// change ([`Store::may_change`], [`Notes::may_edit_section`]).
    /// `start` and `end` are byte offsets into its stored text, on
    /// character boundaries; one inside a box, between its glyph and the
    /// end of its id, takes in the whole box.
    ///
    /// The part, as it shows ([`Note::shown_text`]: each box in the glyph
    /// of its state, without its id), without blank lines at its ends,
    /// becomes a Note captured now, in the text format of the text and,
    /// for a Code text, its language, filed where the Note lies (the Note
    /// a Section belongs to), Unsorted when that is; a formatted text's
    /// glyphs become boxes of their own. It carries the Hidden from AI
    /// mark when the Note, the Section's Note or the merged Note carries
    /// one of its own. The text keeps the rest, its boxes with their ids,
    /// the blank lines the cut leaves taken down to one, and a whole line
    /// cut out leaves none. An image placed in a formatted text (ADR 0060)
    /// stays in it: its photo is the Note's. A doodle (ADR 0061) lies in
    /// the text and goes with its words; an arrow with one end on each
    /// side hangs nothing.
    ///
    /// Refused for a range that is empty, outside the text or off a
    /// character boundary, holds nothing but blanks, or holds all the
    /// words of the text, so nothing would stay; for a Note of another
    /// Kind, in the trash or merged into one, and for a text this Device
    /// may not change.
    pub fn split_to_own_note(&self, id: &str, start: usize, end: usize) -> Result<Note> {
        let plain =
            |id: &str| -> Result<bool> { Ok(NoteKind::of(self.store, id)? == NoteKind::Plain) };
        let note = self.by_id(id)?;
        let from = match note {
            Some(note) if !note.is_merged() => {
                if note.is_trashed() || !plain(id)? {
                    return Err(Error::Invalid(format!(
                        "not a Plain Note in the lists: {id}"
                    )));
                }
                if !note.text_editable {
                    return Err(Error::Invalid(format!(
                        "the text of {id} is in a format not known here"
                    )));
                }
                if !self.store.may_change(id)? {
                    return Err(Error::Invalid(format!(
                        "the text of {id} may not be changed here"
                    )));
                }
                SplitFrom {
                    text: note.text,
                    format: note.text_format,
                    boxes: note.boxes,
                    language: note.code_language,
                    place: note.place,
                    marked: vec![id.to_string()],
                }
            }
            note => {
                let section = self.section_by_id(id)?;
                let held = match &section {
                    Some(section) => self.by_id(&section.note_id)?,
                    None => None,
                };
                let owner = match held.as_ref().and_then(|h| h.merged_into.clone()) {
                    Some(into) => self.by_id(&into)?,
                    None => held.clone(),
                };
                let refused = || Error::Invalid(format!("not a Section of a Plain Note: {id}"));
                let (Some(section), Some(held), Some(owner)) = (section, held, owner) else {
                    return Err(refused());
                };
                if owner.is_trashed() || !plain(&owner.id)? || (note.is_some() && !plain(id)?) {
                    return Err(refused());
                }
                if !self.may_edit_section(id)? {
                    return Err(Error::Invalid(format!(
                        "the text of {id} may not be changed here"
                    )));
                }
                let mut marked = vec![id.to_string()];
                for other in [held.id, owner.id] {
                    if !marked.contains(&other) {
                        marked.push(other);
                    }
                }
                SplitFrom {
                    text: section.text,
                    format: section.text_format,
                    boxes: section.boxes,
                    language: section.code_language,
                    place: owner.place,
                    marked,
                }
            }
        };
        let text = from.text.as_str();
        if start >= end
            || end > text.len()
            || !text.is_char_boundary(start)
            || !text.is_char_boundary(end)
        {
            return Err(Error::Invalid(format!(
                "{start} to {end} is no part of the text of {id}"
            )));
        }
        let (mut start, mut end) = (start, end);
        for b in &from.boxes {
            if b.source_start < start && start < b.source_end {
                start = b.source_start;
            }
            if b.source_start < end && end < b.source_end {
                end = b.source_end;
            }
        }
        // The images in the part stay, each with its line break, and the
        // blank lines are taken down where something was cut.
        let mut kept: Vec<(usize, usize)> = Vec::new();
        if from.format == text_format::MARKDOWN {
            let mut at = start;
            for image in crate::markdown::image::all(text) {
                let rest = text.get(image.end..).unwrap_or("");
                let to = image.end.saturating_add(if rest.starts_with("\r\n") {
                    2
                } else if rest.starts_with('\n') {
                    1
                } else {
                    0
                });
                let range = (image.start.max(at), to.min(end));
                if range.0 < range.1 {
                    kept.push(range);
                    at = range.1;
                }
            }
        }
        kept.push((end, text.len()));
        let slice = |a: usize, b: usize| text.get(a..b).unwrap_or("");
        let mut moved = String::new();
        let mut rest = slice(0, start).to_string();
        let mut at = start;
        for (a, b) in kept {
            moved.push_str(slice(at, a));
            let piece = slice(a, b);
            rest = if a > at {
                cut(&rest, piece)
            } else {
                format!("{rest}{piece}")
            };
            at = b;
        }
        let part = blank_lines_off(&shown_text(&moved, true, &from.boxes)).to_string();
        if !has_words(&part) {
            return Err(Error::Invalid(format!("nothing but blanks marked in {id}")));
        }
        if !has_words(&rest) {
            return Err(Error::Invalid(format!("all of the text of {id} marked")));
        }
        let mut hidden = false;
        for marked in &from.marked {
            hidden = hidden || self.store.is_marked_hidden_from_ai(marked)?;
        }
        let made = self.store.batch(|| {
            let s = self.store;
            let made = self.capture_as(&part, &from.format, from.place.as_deref(), None)?;
            if from.format == text_format::CODE
                && let Some(language) = &from.language
            {
                s.append(&made.id, keys::LANGUAGE, Some(language), None)?;
            }
            if hidden {
                s.append(
                    &crate::hidden::keys::of(&made.id),
                    crate::hidden::keys::HIDDEN,
                    Some(crate::hidden::keys::ON),
                    None,
                )?;
            }
            let boxed = Self::boxed(s, Self::text(&rest)?, &from.format)?;
            let value = StoredText::of(&from.format, &boxed, text_format::VERSION).encode();
            // A Section keeps its text under the same key as a Note.
            s.append(id, keys::TEXT, Some(&value), None)?;
            Ok(made.id)
        })?;
        self.by_id(&made)?
            .ok_or_else(|| Error::Invalid("the split Note is gone".into()))
    }

    /// Merges the Note `note_id` into the Note `into_id`: it becomes a
    /// dated Section of it and leaves every list and Unsorted. Nothing is
    /// copied; the merged Note only points at its target. Hidden and
    /// shared do not meet (#267): a Note Hidden from AI does not merge
    /// into a Note of a Shared Area, nor a Note of a Shared Area into a
    /// hidden one ([`Error::HiddenFromAi`]).
    ///
    /// Only Notes whose Kinds fit merge ([`Notes::may_merge_into`],
    /// obf-1236); the others are refused with [`Error::Invalid`]. A
    /// Checklist or Shopping List merged into one of its kind gives it
    /// its Lines, and a Plain Note merged into one the lines of its text
    /// (obf-1350), in the same batch.
    pub fn merge(&self, note_id: &str, into_id: &str) -> Result<()> {
        self.require_mergeable(note_id, into_id)?;
        if !self.kinds_merge(note_id, into_id)? {
            return Err(Error::Invalid(format!(
                "{note_id} may not merge by its kind into {into_id}"
            )));
        }
        self.refuse_hidden_merge(&[note_id.to_string()], into_id)?;
        self.store.batch(|| {
            self.store
                .append(note_id, keys::MERGED, Some(into_id), None)?;
            crate::checklists::move_merged_lines(self.store, &[note_id.to_string()], into_id)
        })
    }

    /// Merges the Note `note_id` into the Note `into_id` as
    /// [`Notes::merge`] does, whatever their Kinds, and moves no Line: for
    /// a voice capture that stays on a Shopping List as a Section (#311).
    /// Refused as [`Notes::merge`] refuses but for the Kinds.
    pub(crate) fn merge_as_section(&self, note_id: &str, into_id: &str) -> Result<()> {
        self.require_mergeable(note_id, into_id)?;
        self.refuse_hidden_merge(&[note_id.to_string()], into_id)?;
        self.store
            .append(note_id, keys::MERGED, Some(into_id), None)
            .map(drop)
    }

    /// Refuses to merge `note_id` into `into_id` unless both are Notes in
    /// the lists and two of them.
    fn require_mergeable(&self, note_id: &str, into_id: &str) -> Result<()> {
        for id in [note_id, into_id] {
            let listed = self
                .by_id(id)?
                .is_some_and(|n| !n.is_trashed() && !n.is_merged());
            if !listed {
                return Err(Error::Invalid(format!("not a Note in the lists: {id}")));
            }
        }
        if note_id == into_id {
            return Err(Error::Invalid("a Note cannot merge into itself".into()));
        }
        Ok(())
    }

    /// Whether the Note `note_id` ever merges by its Kind (obf-1236): a
    /// Plain Note, a Checklist, a Shopping List and a Login do; a Tally, a
    /// Session, a Person (ADR 0075) and an Account (ADR 0078) never. The
    /// apps show no Merge into… for one that never does. False for no
    /// Note.
    pub fn kind_merges(&self, note_id: &str) -> Result<bool> {
        if self.by_id(note_id)?.is_none() {
            return Ok(false);
        }
        Ok(match NoteKind::of(self.store, note_id)? {
            NoteKind::Plain | NoteKind::Checklist | NoteKind::ShoppingList | NoteKind::Login => {
                true
            }
            NoteKind::Tally | NoteKind::Session | NoteKind::Person | NoteKind::Account => false,
        })
    }

    /// Whether this Device may merge the Note `note_id` into the Note
    /// `into_id` (obf-1236): both in the lists, two of them, `note_id`
    /// this Device's to change ([`Store::may_change`]), Hidden from AI and
    /// a Shared Area not meeting ([`Notes::merge`]), and their Kinds
    /// fitting: a Plain Note into a Plain Note, of any text format; a
    /// Checklist into a Checklist and a Shopping List into a Shopping
    /// List, whose Lines move, where this Device may add Lines to the
    /// target and both lie in one Area or neither in a Shared Area, as a
    /// Line is judged by the Area of the Note it was made in; a Login into
    /// a Login of the same account ([`Logins::same_account`]). A Tally and
    /// a Session never merge, nor any other pair. What the apps offer
    /// under Merge into….
    pub fn may_merge_into(&self, note_id: &str, into_id: &str) -> Result<bool> {
        if note_id == into_id {
            return Ok(false);
        }
        for id in [note_id, into_id] {
            let listed = self
                .by_id(id)?
                .is_some_and(|n| !n.is_trashed() && !n.is_merged());
            if !listed {
                return Ok(false);
            }
        }
        if !self.store.may_change(note_id)? || !self.kinds_merge(note_id, into_id)? {
            return Ok(false);
        }
        match self.refuse_hidden_merge(&[note_id.to_string()], into_id) {
            Ok(()) => Ok(true),
            Err(Error::HiddenFromAi(_)) => Ok(false),
            Err(e) => Err(e),
        }
    }

    /// Whether the Kinds of `note_id` and `into_id` let the one merge
    /// into the other ([`Notes::may_merge_into`]).
    fn kinds_merge(&self, note_id: &str, into_id: &str) -> Result<bool> {
        let kind = NoteKind::of(self.store, note_id)?;
        let into = NoteKind::of(self.store, into_id)?;
        // A Plain Note into a list gives it its text's lines as new Lines
        // (obf-1350), made in the list: no Line moves Areas.
        if kind == NoteKind::Plain && matches!(into, NoteKind::Checklist | NoteKind::ShoppingList) {
            return Ok(self.store.may_write_in(into_id)?
                && self.by_id(note_id)?.is_some_and(|n| n.text_editable));
        }
        // A Checklist and a Shopping List merge into each other (obf-1351).
        let list = |k: NoteKind| matches!(k, NoteKind::Checklist | NoteKind::ShoppingList);
        if into != kind && !(list(kind) && list(into)) {
            return Ok(false);
        }
        match kind {
            NoteKind::Plain => Ok(true),
            NoteKind::Checklist | NoteKind::ShoppingList => {
                if !self.store.may_write_in(into_id)? {
                    return Ok(false);
                }
                let from = self.store.area_of(note_id)?;
                let into = self.store.area_of(into_id)?;
                if from == into {
                    return Ok(true);
                }
                let shared = |area: &Option<String>| -> Result<bool> {
                    match area {
                        Some(area) => self.store.is_shared(area),
                        None => Ok(false),
                    }
                };
                Ok(!(shared(&from)? || shared(&into)?))
            }
            NoteKind::Login => {
                let logins = Logins::new(self.store);
                Ok(match (logins.by_note(note_id)?, logins.by_note(into_id)?) {
                    (Some(a), Some(b)) => Logins::same_account(&a, &b),
                    _ => false,
                })
            }
            NoteKind::Tally | NoteKind::Session | NoteKind::Person | NoteKind::Account => Ok(false),
        }
    }

    /// [`Error::HiddenFromAi`] when merging `note_ids` into `into_id`
    /// would put something Hidden from AI together with a Shared Area: a
    /// hidden Note into a Note of one, by the marks that hide it, or a
    /// Note of one into a hidden Note, by the marks that hide the target.
    /// The marks of all of them, sorted, each once. A Join of two Persons
    /// refuses the same (obf-1281).
    pub(crate) fn refuse_hidden_merge(&self, note_ids: &[String], into_id: &str) -> Result<()> {
        let marks = self.store.hidden_from_ai_marks()?;
        if marks.is_empty() {
            return Ok(());
        }
        let shared = |id: &str| -> Result<bool> {
            match self.store.area_of(id)? {
                Some(area) => self.store.is_shared(&area),
                None => Ok(false),
            }
        };
        let mut found: BTreeSet<String> = BTreeSet::new();
        let into_shared = shared(into_id)?;
        let into_hidden = self.store.hidden_by(into_id, &marks)?;
        for id in note_ids {
            if into_shared {
                found.extend(self.store.hidden_by(id, &marks)?);
            }
            if !into_hidden.is_empty() && shared(id)? {
                found.extend(into_hidden.iter().cloned());
            }
        }
        let mut found: Vec<String> = found.into_iter().collect();
        found.sort_by(|a, b| crate::store::utf16_cmp(a, b));
        Store::refuse_hidden_from_ai(found)
    }

    /// Whether this Device may undo the Merge of the Note `note_id`
    /// (#268): it shows merged into another, and it is this Device's to
    /// change ([`Store::may_change`]), in no Area or one it manages, or as
    /// a Member when they made it.
    pub fn may_undo_merge(&self, note_id: &str) -> Result<bool> {
        Ok(
            self.by_id(note_id)?.is_some_and(|n| n.is_merged())
                && self.store.may_change(note_id)?,
        )
    }

    /// Undoes the Merge of the Note `note_id`: it stands alone again, in
    /// the lists and where it was filed, with its Sections, Routines,
    /// Reminders and Frogs, all of which never left it. One entry clears
    /// the pointer [`Notes::merge`] wrote; latest wins, so the user's
    /// other Devices follow. A list takes back the Lines its Merge moved,
    /// in the same batch (obf-1236). Refused unless
    /// [`Notes::may_undo_merge`].
    pub fn undo_merge(&self, note_id: &str) -> Result<()> {
        if !self.by_id(note_id)?.is_some_and(|n| n.is_merged()) {
            return Err(Error::Invalid(format!("not a merged Note: {note_id}")));
        }
        if !self.store.may_change(note_id)? {
            return Err(Error::Invalid(format!(
                "the Merge of {note_id} may not be undone here"
            )));
        }
        self.store.batch(|| self.unmerge(note_id))
    }

    /// Clears the pointer of the merged Note `note_id` and takes back the
    /// Lines its Merge moved into the Note it pointed at.
    fn unmerge(&self, note_id: &str) -> Result<()> {
        let into = self.store.current(note_id, keys::MERGED)?;
        self.store.append(note_id, keys::MERGED, None, None)?;
        let kind = self.store.current(note_id, crate::checklists::keys::KIND)?;
        match into {
            Some(into) if crate::checklists::parse_list_kind(kind.as_deref()).is_some() => {
                crate::checklists::return_merged_lines(self.store, note_id, &into)
            }
            // A Plain Note merged into a list (obf-1350).
            Some(into) => crate::checklists::take_back_merged_text(self.store, note_id, &into),
            None => Ok(()),
        }
    }

    /// Merges every Note of `note_ids` into the Note `into_id` in one
    /// batch (#273), each as [`Notes::merge`] does: all of them or, when
    /// one is refused, none. A Note named twice merges once. Refused for
    /// the target among `note_ids`, a Note or target not in the lists, a
    /// Note this Device may not change ([`Store::may_change`]), a Note
    /// whose Kind does not fit the target's ([`Notes::may_merge_into`],
    /// obf-1236), and what is Hidden from AI meeting a Shared Area as for
    /// [`Notes::merge`]. The Lines of the lists move after every pointer
    /// is written. Gives the Notes merged, in the order named, for
    /// [`Notes::undo_merge_all`].
    pub fn merge_all<I, S>(&self, note_ids: I, into_id: &str) -> Result<Vec<String>>
    where
        I: IntoIterator<Item = S>,
        S: AsRef<str>,
    {
        let mut ids: Vec<String> = Vec::new();
        for id in note_ids {
            let id = id.as_ref();
            if !ids.iter().any(|known| known == id) {
                ids.push(id.to_string());
            }
        }
        for id in ids.iter().map(String::as_str).chain([into_id]) {
            let listed = self
                .by_id(id)?
                .is_some_and(|n| !n.is_trashed() && !n.is_merged());
            if !listed {
                return Err(Error::Invalid(format!("not a Note in the lists: {id}")));
            }
        }
        if ids.iter().any(|id| id == into_id) {
            return Err(Error::Invalid(format!(
                "the target is among the Notes merged: {into_id}"
            )));
        }
        for id in &ids {
            if !self.store.may_change(id)? {
                return Err(Error::Invalid(format!("{id} may not be merged here")));
            }
        }
        for id in &ids {
            if !self.kinds_merge(id, into_id)? {
                return Err(Error::Invalid(format!(
                    "{id} may not merge by its kind into {into_id}"
                )));
            }
        }
        self.refuse_hidden_merge(&ids, into_id)?;
        self.store.batch(|| {
            for id in &ids {
                self.store.append(id, keys::MERGED, Some(into_id), None)?;
            }
            crate::checklists::move_merged_lines(self.store, &ids, into_id)
        })?;
        Ok(ids)
    }

    /// Undoes the Merge of each Note of `note_ids` in one batch, as
    /// [`Notes::undo_merge`] does for each one that
    /// [`Notes::may_undo_merge`]; the others, which a sync or another step
    /// got to first, are left as they are. Gives the Notes that stand
    /// alone again.
    pub fn undo_merge_all<I, S>(&self, note_ids: I) -> Result<Vec<String>>
    where
        I: IntoIterator<Item = S>,
        S: AsRef<str>,
    {
        let note_ids: Vec<S> = note_ids.into_iter().collect();
        self.store.batch(|| {
            let mut undone: Vec<String> = Vec::new();
            for id in &note_ids {
                let id = id.as_ref();
                if undone.iter().any(|known| known == id) || !self.may_undo_merge(id)? {
                    continue;
                }
                self.unmerge(id)?;
                undone.push(id.to_string());
            }
            Ok(undone)
        })
    }

    /// Sets the language the Code text of the Note `note_id` is coloured
    /// by (obf-1036): the scope of a grammar, `source.rust`, or `None` or
    /// empty for none. Nothing is written when it is the same; it stays
    /// with the Note while its text is plain or formatted.
    ///
    /// `note_id` may name a Section too, as for [`Notes::set_format`]:
    /// each Section has its own language (obf-1236); refused unless
    /// [`Notes::may_edit_section`].
    pub fn set_code_language(&self, note_id: &str, language: Option<&str>) -> Result<()> {
        let value = language.filter(|l| !l.is_empty());
        let now = match self.by_id(note_id)? {
            Some(note) if !note.is_merged() => note.code_language,
            _ => self.require_section(note_id)?.code_language,
        };
        if now.as_deref() == value {
            return Ok(());
        }
        // A Section keeps its language under the same key as a Note.
        self.store
            .append(note_id, keys::LANGUAGE, value, None)
            .map(drop)
    }

    /// Sets the Importance of the Note `note_id`.
    pub fn set_importance(&self, note_id: &str, importance: Importance) -> Result<()> {
        self.require_note(note_id)?;
        self.store
            .append(note_id, keys::IMPORTANCE, Some(importance.name()), None)
            .map(drop)
    }

    /// Moves the Note `note_id` to the trash: it leaves every list and
    /// Unsorted, and can be restored until [`Notes::trash_keep`] has
    /// passed.
    pub fn trash(&self, note_id: &str) -> Result<()> {
        self.require_note(note_id)?;
        // The time is read on its own before the entry reads it again, as
        // in the Dart core.
        let at = dart_iso(self.store.now());
        self.store
            .append(note_id, keys::TRASHED, Some(&at), None)
            .map(drop)
    }

    /// Removes the Note `note_id` for good, without the trash, as purging
    /// does: for a Note just captured whose content went elsewhere, such as
    /// a capture sorted into a Shopping List (#124). Refused for a Note that
    /// spawned something, which would be left without its Note, and where
    /// this Device may not change it.
    pub fn discard(&self, note_id: &str) -> Result<()> {
        let Some(note) = self.by_id(note_id)? else {
            return Err(Error::Invalid(format!("not a Note: {note_id}")));
        };
        if note.spawned || !self.store.may_change(note_id)? {
            return Err(Error::Invalid(format!("{note_id} may not be discarded")));
        }
        self.store.append(note_id, keys::TYPE, None, None).map(drop)
    }

    /// Brings the Note `note_id` back from the trash, to where it was
    /// filed.
    pub fn restore(&self, note_id: &str) -> Result<()> {
        self.require_note(note_id)?;
        self.store
            .append(note_id, keys::TRASHED, None, None)
            .map(drop)
    }

    /// Whether this Device may delete the Section `id` (obf-1349): an
    /// Amend's Section shown under its Note, or a Note merged into
    /// another ([`Notes::may_undo_merge`]), that this Device may change
    /// ([`Store::may_change`]), as for its text.
    pub fn may_delete_section(&self, id: &str) -> Result<bool> {
        if id.starts_with("note:") {
            return self.may_undo_merge(id);
        }
        Ok(self.section_by_id(id)?.is_some() && self.store.may_change(id)?)
    }

    /// Moves the Amend's Section `id` to the trash (obf-1349): it leaves
    /// its Note and can be restored until [`Notes::trash_keep`] has
    /// passed. A merged Note's Section goes as the Note it is
    /// ([`crate::routines::Routines::trash_merged_note`]). Refused unless
    /// [`Notes::may_delete_section`].
    pub fn delete_section(&self, id: &str) -> Result<()> {
        if id.starts_with("note:") || !self.may_delete_section(id)? {
            return Err(Error::Invalid(format!(
                "the Section {id} may not be deleted here"
            )));
        }
        let at = dart_iso(self.store.now());
        self.store
            .append(id, keys::TRASHED, Some(&at), None)
            .map(drop)
    }

    /// Brings the Amend's Section `id` back from the trash, to its place
    /// in its Note (obf-1349). Refused for one not in the trash or that
    /// this Device may not change.
    pub fn restore_section(&self, id: &str) -> Result<()> {
        let fields = self.store.current_fields(id)?;
        if fields.get(keys::TYPE) != Some(keys::TYPE_SECTION) || fields.get(keys::TRASHED).is_none()
        {
            return Err(Error::Invalid(format!("not a Section in the trash: {id}")));
        }
        if !self.store.may_change(id)? {
            return Err(Error::Invalid(format!(
                "the Section {id} may not be restored here"
            )));
        }
        self.store.append(id, keys::TRASHED, None, None).map(drop)
    }

    /// The Amends' Sections in the trash that can still be restored, most
    /// recently deleted first (obf-1349): those whose Note is there and
    /// not in the trash itself, with which they would come back.
    pub fn trashed_sections(&self) -> Result<Vec<TrashedSection>> {
        let now = self.store.now();
        let mut found = Vec::new();
        for id in self.store.entities_of_type(keys::TYPE_SECTION)? {
            let fields = self.store.current_fields(&id)?;
            let Some(at) = fields.get(keys::TRASHED).and_then(|at| parse_time(at).ok()) else {
                continue;
            };
            if now >= at.saturating_add(Self::trash_keep()) {
                continue;
            }
            let Some(owner) = fields.get(keys::NOTE) else {
                continue;
            };
            let Some(note) = self.by_id(owner)?.filter(|n| n.trashed.is_none()) else {
                continue;
            };
            // Read as it showed, without its mark of the trash.
            let shown = Fields::new(
                fields
                    .iter()
                    .filter(|(field, _)| *field != keys::TRASHED)
                    .map(|(field, value)| (field.to_string(), value.map(str::to_string)))
                    .collect(),
            );
            if let Some(section) = self.section(&id, &note.id, &shown)? {
                found.push(TrashedSection {
                    section,
                    note,
                    trashed: at,
                });
            }
        }
        found.sort_by_key(|s| std::cmp::Reverse(s.trashed));
        Ok(found)
    }

    /// The Amends' Sections in the trash a purge removes, by id
    /// (obf-1349), as the Dart core's `purgeableSections`: with `due`,
    /// those that have been there for [`Notes::trash_keep`] by then;
    /// without, every one, as "Empty the trash now" removes them. Only
    /// those in the trash in the log that this Device may change; one
    /// whose Note is in the trash goes with it, not here.
    pub fn purgeable_sections(&self, due: Option<DateTime<Utc>>) -> Result<Vec<String>> {
        let mut ids = Vec::new();
        for id in self.store.entities_of_type(keys::TYPE_SECTION)? {
            let Some(at) = self
                .store
                .current(&id, keys::TRASHED)?
                .and_then(|at| parse_time(&at).ok())
            else {
                continue;
            };
            if due.is_some_and(|due| due < at.saturating_add(Self::trash_keep())) {
                continue;
            }
            // One whose Note is in the trash goes with it, not here.
            let owner = self.store.current(&id, keys::NOTE)?.unwrap_or_default();
            if self.by_id(&owner)?.is_some_and(|n| n.trashed.is_some()) {
                continue;
            }
            if self.store.logged(&id, keys::TRASHED)?.is_some() && self.store.may_change(&id)? {
                ids.push(id);
            }
        }
        Ok(ids)
    }

    /// The Amends of the Note `note_id` in the trash, by id (obf-1349):
    /// they go with it when it is purged.
    pub fn trashed_sections_of(&self, note_id: &str) -> Result<Vec<String>> {
        let mut ids: Vec<String> = Vec::new();
        for id in self.store.ever_with(keys::NOTE, note_id)? {
            let fields = self.store.current_fields(&id)?;
            if fields.get(keys::TYPE) == Some(keys::TYPE_SECTION)
                && fields.get(keys::NOTE) == Some(note_id)
                && fields.get(keys::TRASHED).is_some()
            {
                ids.push(id);
            }
        }
        ids.sort();
        Ok(ids)
    }

    fn require_note(&self, id: &str) -> Result<()> {
        match self.by_id(id)? {
            Some(_) => Ok(()),
            None => Err(Error::Invalid(format!("not a Note: {id}"))),
        }
    }

    /// `text` trimmed; an error when nothing is left.
    /// `text` in `format` as it is saved: every bare ☐, ✅ and ❌ a box
    /// with an id of its own (ADR 0035).
    fn boxed(store: &Store, text: &str, format: &str) -> Result<String> {
        text_boxes::convert(text, format, || store.new_id())
    }

    fn text(text: &str) -> Result<&str> {
        let trimmed = text.trim();
        if trimmed.is_empty() {
            return Err(Error::Invalid("the text must not be empty".into()));
        }
        Ok(trimmed)
    }

    /// The Note `id`, trashed or not, or `None` when there is none.
    pub fn by_id(&self, id: &str) -> Result<Option<Note>> {
        let fields = self.store.current_fields(id)?;
        self.note_of(id, &fields, None)
    }

    /// The Notes of `ids`, trashed or not, by id, each as
    /// [`Notes::by_id`] reads it; an id that is no Note is left out. Read
    /// in one pass for all of them, not once per Note (obf-1069), as the
    /// Dart core's `byIds`.
    pub fn by_ids<'i>(
        &self,
        ids: impl IntoIterator<Item = &'i str>,
    ) -> Result<HashMap<String, Note>> {
        self.by_ids_read(ids, &HashMap::new())
    }

    /// [`Notes::by_ids`], where the current fields of the entities in
    /// `known` were read already ([`Store::current_fields_of`]) and are
    /// not read again.
    pub(crate) fn by_ids_read<'i>(
        &self,
        ids: impl IntoIterator<Item = &'i str>,
        known: &HashMap<String, Fields>,
    ) -> Result<HashMap<String, Note>> {
        let pass = Pass::of(self.store, ids, known)?;
        let mut notes = HashMap::new();
        for id in &pass.ever {
            if let Some(held) = pass.notes.get(id)
                && let Some(note) = self.note_of(id, held, Some(&pass))?
            {
                notes.insert(id.clone(), note);
            }
        }
        Ok(notes)
    }

    /// The Note `id` made of its current `fields`, as [`Notes::by_id`]
    /// reads it; what `pass` read once for a list of many Notes is not
    /// read again.
    fn note_of(&self, id: &str, fields: &Fields, pass: Option<&Pass>) -> Result<Option<Note>> {
        if fields.get(keys::TYPE) != Some(keys::TYPE_NOTE) {
            return Ok(None);
        }
        let Some(captured) = fields.get(keys::CAPTURED) else {
            return Ok(None);
        };
        // A place that is gone leaves the Note Unsorted.
        let place = match fields.get(keys::PLACE) {
            Some(p) if self.is_place(p, pass)? => Some(p.to_string()),
            _ => None,
        };
        let text = StoredText::read(fields.get(keys::TEXT));
        let transcripts = texts(fields, keys::TRANSCRIPT_PREFIX);
        let photo_texts = texts(fields, keys::OCR_PREFIX);
        let removed = |prefix: &str, texts: &BTreeMap<String, String>| -> Vec<String> {
            removed(fields, prefix)
                .into_iter()
                .filter(|hash| has_text(texts.get(hash)))
                .collect()
        };
        let photos = added(fields, keys::PHOTO_PREFIX);
        let recordings = added(fields, keys::AUDIO_PREFIX);
        // Only while the file stays: of a file that is gone, nothing is
        // left once its text is removed (obf-1207).
        let removed_texts = |blobs: &[String], field: fn(&str) -> String| -> Vec<String> {
            blobs
                .iter()
                .filter(|hash| removed_text(fields, &field(hash)))
                .cloned()
                .collect()
        };
        let removed_transcripts = removed_texts(&recordings, keys::transcript);
        let removed_photo_texts = removed_texts(&photos, keys::ocr);
        let attachment_texts = texts(fields, keys::FILE_TEXT_PREFIX);
        let attachments: Vec<Attachment> = fields
            .iter()
            .filter_map(|(key, value)| {
                let hash = key.strip_prefix(keys::FILE_PREFIX)?;
                Some(Attachment::read(hash, value?))
            })
            .collect();
        let hashes: Vec<String> = attachments.iter().map(|a| a.hash.clone()).collect();
        let removed_attachment_texts = removed_texts(&hashes, keys::file_text);
        let gone = removed(keys::FILE_PREFIX, &attachment_texts);
        let removed_attachments = if gone.is_empty() {
            Vec::new()
        } else {
            self.as_attached(id, &gone)?
        };
        let boxes = self.boxes(id, &text, fields)?;
        let removed_photos = removed(keys::PHOTO_PREFIX, &photo_texts);
        let removed_recordings = removed(keys::AUDIO_PREFIX, &transcripts);
        let list_kind =
            crate::checklists::parse_list_kind(fields.get(crate::checklists::keys::KIND))
                .map(|(list, _)| list.to_string());
        let own_tally = crate::tallies::holds_a_field(fields);
        let own_pool = fields.get(crate::sessions::keys::POOL).is_some();
        // Only a Note that would be titled a Plain Note and shows no
        // words is looked up further (obf-1389): the sets the lookups ask
        // are not kept while another thread writes, and then they are
        // worked out for each Note asked. Whether it shows words is
        // decided exactly, its name worked out only where its text alone
        // does not tell (obf-1395).
        let bare = !own_tally
            && !own_pool
            && photos.is_empty()
            && removed_photos.is_empty()
            && recordings.is_empty()
            && removed_recordings.is_empty()
            && attachments.is_empty()
            && gone.is_empty()
            && !titled_by_list(list_kind.as_deref())
            && !shows_words(&text, &boxes);
        let tally = own_tally || (bare && self.merged_tally(id)?);
        let session = own_pool || (bare && !tally && self.left_session(id, fields)?);
        Ok(Some(Note {
            id: id.to_string(),
            text: text.text,
            text_format: text.format,
            text_version: text.version,
            text_editable: text.editable,
            code_language: fields
                .get(keys::LANGUAGE)
                .filter(|l| !l.is_empty())
                .map(str::to_string),
            captured: parse_time(captured)?,
            context: self.context(fields, pass)?,
            place,
            importance: Importance::from_name(fields.get(keys::IMPORTANCE)),
            trashed: fields.get(keys::TRASHED).map(parse_time).transpose()?,
            merged_into: self.merged_into(id, pass)?,
            spawned: fields.get(keys::SPAWNED).is_some(),
            nudge: fields.get(keys::NUDGE).and_then(|n| parse_time(n).ok()),
            // The fields come in the order they were first written.
            photos,
            recordings,
            removed_photos,
            removed_recordings,
            transcripts,
            photo_texts,
            removed_transcripts,
            removed_photo_texts,
            attachments,
            attachment_texts,
            removed_attachments,
            removed_attachment_texts,
            boxes,
            list_kind,
            login_texts: login_texts(fields),
            person_texts: crate::person_notes::search_texts_of(fields),
            account_texts: crate::account_notes::search_texts_of(fields),
            wordless_tally: tally,
            wordless_session: session,
        }))
    }

    /// Whether a Note merged into the Note `id` makes it a Tally, as
    /// [`crate::Tallies::is_tally`] reads one (obf-1389), without reading
    /// Tallies, which read Notes.
    fn merged_tally(&self, id: &str) -> Result<bool> {
        Ok(self.kind_holders()?.merged_tallies.contains(id))
    }

    /// Whether an older version left the setup of a Session on a Routine
    /// of the Note `id`, whose current `fields` hold no pool, as
    /// [`crate::Sessions::setup_of`] reads one (obf-1389): asked only when
    /// a Routine holding a pool names it (obf-1395), the only Notes
    /// [`crate::Sessions::setup_of`] finds such a setup for.
    fn left_session(&self, id: &str, fields: &Fields) -> Result<bool> {
        if fields
            .iter()
            .any(|(field, _)| field == crate::sessions::keys::POOL)
        {
            return Ok(false);
        }
        if !self.kind_holders()?.session_notes.contains(id) {
            return Ok(false);
        }
        crate::sessions::Sessions::new(self.store).is_session_note(id)
    }

    /// The Notes a Tally merged into them makes Tallies, and the Notes
    /// that a Routine holding the pool of a Session names (obf-1389,
    /// obf-1395), kept until the log changes; worked out while another
    /// thread writes, it is not kept, so only a Note that shows no words
    /// asks it. Only a Note that holds a field of a Tally and was merged,
    /// and an entity that holds a pool, is read; the others are found by
    /// their fields' keys alone. As the Dart core's `_kindHolders`.
    fn kind_holders(&self) -> Result<Arc<KindHolders>> {
        self.store.worked_out("notes:kind-holders", || {
            let merged: HashSet<String> = self
                .store
                .fields_with_prefix(keys::MERGED)?
                .into_iter()
                .filter(|(_, field)| field == keys::MERGED)
                .map(|(id, _)| id)
                .collect();
            let holders: BTreeSet<String> = self
                .store
                .fields_with_prefix(crate::tallies::keys::FIELD_PREFIX)?
                .into_iter()
                .filter(|(id, _)| merged.contains(id))
                .map(|(id, _)| id)
                .collect();
            let mut merged_tallies = HashSet::new();
            if !holders.is_empty() {
                let read = self
                    .store
                    .current_fields_of(holders.iter().map(String::as_str))?;
                for (id, fields) in &read {
                    if fields.get(keys::TYPE) != Some(keys::TYPE_NOTE)
                        || fields.get(keys::CAPTURED).is_none()
                        || !crate::tallies::holds_a_field(fields)
                    {
                        continue;
                    }
                    if let Some(target) = self.merged_into(id, None)? {
                        merged_tallies.insert(target);
                    }
                }
            }
            let pools: BTreeSet<String> = self
                .store
                .fields_with_prefix(crate::sessions::keys::POOL)?
                .into_iter()
                .filter(|(_, field)| field == crate::sessions::keys::POOL)
                .map(|(id, _)| id)
                .collect();
            // As `Sessions::setup_of` finds a setup left on a Routine: by
            // the Note a Routine not in the trash that holds a pool names
            // now.
            let mut session_notes = HashSet::new();
            if !pools.is_empty() {
                use crate::routines::keys as routine_keys;
                let read = self
                    .store
                    .current_fields_of(pools.iter().map(String::as_str))?;
                for fields in read.values() {
                    let Some(note) = fields.get(routine_keys::NOTE) else {
                        continue;
                    };
                    if fields.get(routine_keys::TYPE) == Some(routine_keys::TYPE_ROUTINE)
                        && fields.get(routine_keys::TRASHED).is_none()
                        && fields.get(crate::sessions::keys::POOL).is_some()
                    {
                        session_notes.insert(note.to_string());
                    }
                }
            }
            Ok(KindHolders {
                merged_tallies,
                session_notes,
            })
        })
    }

    /// The removed files `hashes` of the Note `id` as they were attached:
    /// each by the value of its field that wins by latest wins among
    /// those that name the file.
    fn as_attached(&self, id: &str, hashes: &[String]) -> Result<Vec<Attachment>> {
        let history = self.store.history(id)?;
        Ok(hashes
            .iter()
            .map(|hash| {
                let field = keys::file(hash);
                let mut held: Option<&Entry> = None;
                for e in &history {
                    if e.field == field
                        && e.value.is_some()
                        && held
                            .is_none_or(|h| Store::latest_wins(e, h) == std::cmp::Ordering::Greater)
                    {
                        held = Some(e);
                    }
                }
                Attachment::read(hash, held.and_then(|e| e.value.as_deref()).unwrap_or(""))
            })
            .collect())
    }

    /// The boxes of the stored `text` of `id` with the ticks that count
    /// (ADR 0035); none in a text this version may not change, nor in a
    /// code text (#213).
    fn boxes(&self, id: &str, text: &StoredText, fields: &Fields) -> Result<Vec<ShownBox>> {
        if !text.editable || text.format == text_format::CODE {
            return Ok(Vec::new());
        }
        let ticked = fields.iter().any(|(k, _)| k.starts_with(boxes::PREFIX));
        let ticks = if ticked {
            Boxes::new(self.store).ticks(id)?
        } else {
            BTreeMap::new()
        };
        Ok(text_boxes::shown(&text.text, &ticks).boxes)
    }

    /// The Section `id` as it shows under its Note: an Amend, or a Note
    /// merged into another; `None` when there is none.
    pub fn section_by_id(&self, id: &str) -> Result<Option<Section>> {
        if !id.starts_with("note:") {
            let fields = self.store.current_fields(id)?;
            let Some(note_id) = fields.get(keys::NOTE).map(str::to_string) else {
                return Ok(None);
            };
            return self.section(id, &note_id, &fields);
        }
        let Some(note) = self.by_id(id)? else {
            return Ok(None);
        };
        match note.merged_into.clone() {
            Some(into) => Ok(Some(self.merged_section(note, &into)?)),
            None => Ok(None),
        }
    }

    /// Every Note neither in the trash nor merged, newest capture first.
    pub fn all(&self) -> Result<Vec<Note>> {
        let pass = Pass::read(self.store)?;
        let mut notes = Vec::new();
        for id in &pass.ever {
            let Some(held) = pass.notes.get(id) else {
                continue;
            };
            if self.listed(id, held, &pass)?
                && let Some(note) = self.note_of(id, held, Some(&pass))?
            {
                notes.push(note);
            }
        }
        notes.sort_by_key(|n| std::cmp::Reverse(n.captured));
        Ok(notes)
    }

    /// How many Notes are Unsorted: [`Notes::unsorted`]'s length, worked
    /// out from the fields alone, without making a Note (obf-1069), as the
    /// Dart core's `unsortedCount`.
    pub fn unsorted_count(&self) -> Result<usize> {
        let pass = Pass::read(self.store)?;
        Ok(self.unsorted_fields(&pass)?.len())
    }

    /// Every Unsorted Note's id with its own Nudge time and its capture,
    /// what the Nudge is planned over ([`Alarms::nudge`]): worked out from
    /// the fields alone, as [`Notes::unsorted_count`], without making a
    /// Note (obf-1091), as the Dart core's `nudgeAnchors`. Read as
    /// [`Note::nudge_at`] and [`Note::captured`] are.
    ///
    /// [`Alarms::nudge`]: crate::Alarms::nudge
    pub fn nudge_anchors(&self) -> Result<Vec<(String, NudgeAnchor)>> {
        let pass = Pass::read(self.store)?;
        let mut anchors = Vec::new();
        for (id, fields) in self.unsorted_fields(&pass)? {
            let Some(captured) = fields.get(keys::CAPTURED) else {
                continue;
            };
            let captured = parse_time(captured)?;
            let nudge = fields.get(keys::NUDGE).and_then(|n| parse_time(n).ok());
            let due = nudge.unwrap_or(captured.saturating_add(Notes::default_nudge()));
            anchors.push((id.clone(), NudgeAnchor { due, captured }));
        }
        Ok(anchors)
    }

    /// The ids and fields of every Unsorted Note `pass` read, in its
    /// order, told from the fields alone.
    fn unsorted_fields<'p>(&self, pass: &'p Pass) -> Result<Vec<(&'p String, &'p Fields)>> {
        let mut unsorted = Vec::new();
        for id in &pass.ever {
            let Some(fields) = pass.notes.get(id) else {
                continue;
            };
            let filed = match fields.get(keys::PLACE) {
                Some(place) => pass.places()?.contains(place),
                None => false,
            };
            if fields.get(keys::CAPTURED).is_some()
                && fields.get(keys::SPAWNED).is_none()
                && !filed
                && self.listed(id, fields, pass)?
            {
                unsorted.push((id, fields));
            }
        }
        Ok(unsorted)
    }

    /// Whether the Note `id` of `fields` is neither in the trash nor
    /// merged: told before it is made.
    fn listed(&self, id: &str, fields: &Fields, pass: &Pass) -> Result<bool> {
        Ok(fields.get(keys::TRASHED).is_none() && self.merged_into(id, Some(pass))?.is_none())
    }

    /// Whether `id` is an Area or a Topic that exists, as `pass` read
    /// them when given.
    fn is_place(&self, id: &str, pass: Option<&Pass>) -> Result<bool> {
        match pass {
            Some(pass) => Ok(pass.places()?.contains(id)),
            None => Places::new(self.store).is_place(id),
        }
    }

    /// Every Unsorted Note, oldest capture first.
    pub fn unsorted(&self) -> Result<Vec<Note>> {
        Ok(self
            .all()?
            .into_iter()
            .rev()
            .filter(Note::is_unsorted)
            .collect())
    }

    /// The Notes filed in the Area or Topic `place_id`, newest capture
    /// first; an Area holds its Topics' Notes too.
    pub fn inside(&self, place_id: &str) -> Result<Vec<Note>> {
        let mut ids: HashSet<String> = HashSet::from([place_id.to_string()]);
        ids.extend(
            Places::new(self.store)
                .topics(place_id)?
                .into_iter()
                .map(|t| t.id),
        );
        Ok(self
            .all()?
            .into_iter()
            .filter(|n| n.place.as_ref().is_some_and(|p| ids.contains(p)))
            .collect())
    }

    /// The places some Note not in the trash names as its place, merged
    /// ones too, of any writer (obf-1250): those Grooming never offers as
    /// empty. Told from the fields of one pass, without making a Note, as
    /// the Dart core's `placesHeld`.
    pub fn places_held(&self) -> Result<HashSet<String>> {
        let pass = Pass::read(self.store)?;
        Ok(pass
            .notes
            .values()
            .filter(|f| f.get(keys::CAPTURED).is_some() && f.get(keys::TRASHED).is_none())
            .filter_map(|f| f.get(keys::PLACE).map(str::to_string))
            .collect())
    }

    /// How many Notes [`Notes::inside`] lists for `place_id`: worked out
    /// from the fields alone, without making a Note (obf-1093), as
    /// [`Notes::unsorted_count`] and the Dart core's `countInside`.
    pub fn count_inside(&self, place_id: &str) -> Result<usize> {
        let pass = Pass::read(self.store)?;
        let mut ids: HashSet<String> = HashSet::from([place_id.to_string()]);
        ids.extend(
            Places::new(self.store)
                .topics(place_id)?
                .into_iter()
                .map(|t| t.id),
        );
        let mut count: usize = 0;
        for id in &pass.ever {
            let Some(fields) = pass.notes.get(id) else {
                continue;
            };
            let filed = match fields.get(keys::PLACE) {
                Some(place) => ids.contains(place) && pass.places()?.contains(place),
                None => false,
            };
            if fields.get(keys::CAPTURED).is_some() && filed && self.listed(id, fields, &pass)? {
                count = count.saturating_add(1);
            }
        }
        Ok(count)
    }

    /// The Notes in the trash that can still be restored, most recently
    /// deleted first.
    pub fn trashed(&self) -> Result<Vec<Note>> {
        let now = self.store.now();
        let mut notes = Vec::new();
        for id in self.store.entities_of_type(keys::TYPE_NOTE)? {
            if let Some(note) = self.by_id(&id)?
                && !note.is_merged()
                && let Some(at) = note.trashed
                && now < at.saturating_add(Self::trash_keep())
            {
                notes.push(note);
            }
        }
        notes.sort_by(|a, b| {
            let a = a.trashed.unwrap_or(a.captured);
            let b = b.trashed.unwrap_or(b.captured);
            b.cmp(&a)
        });
        Ok(notes)
    }

    /// The Sections of the Note `note_id`, oldest first: its Amends, the
    /// Notes merged into it, and their Amends.
    pub fn sections(&self, note_id: &str) -> Result<Vec<Section>> {
        // Only a Note that was merged can be merged into this one, and
        // only a Section that once named one of them can belong to it:
        // the others are not read, which made opening a Note wait on all
        // of them (#339). In the order every Note and Section is listed.
        let was_merged: HashSet<String> = self
            .store
            .fields_with_prefix(keys::MERGED)?
            .into_iter()
            .map(|(id, _)| id)
            .collect();
        let mut merged: Vec<String> = Vec::new();
        for id in self
            .store
            .entities_of_type_among(keys::TYPE_NOTE, &was_merged)?
        {
            if self.merged_into(&id, None)?.as_deref() == Some(note_id) && !merged.contains(&id) {
                merged.push(id);
            }
        }
        let mut named = self.store.ever_with(keys::NOTE, note_id)?;
        for id in &merged {
            named.extend(self.store.ever_with(keys::NOTE, id)?);
        }
        let mut sections = Vec::new();
        for id in &merged {
            if let Some(note) = self.by_id(id)? {
                sections.push(self.merged_section(note, note_id)?);
            }
        }
        for id in self
            .store
            .entities_of_type_among(keys::TYPE_SECTION, &named)?
        {
            let owner = self.store.current(&id, keys::NOTE)?;
            let owned = owner
                .as_deref()
                .is_some_and(|o| o == note_id || merged.iter().any(|m| m == o));
            if owned {
                let fields = self.store.current_fields(&id)?;
                sections.extend(self.section(&id, note_id, &fields)?);
            }
        }
        sections.sort_by_key(|s| s.captured);
        Ok(sections)
    }

    /// The Sections of each Note of `note_ids`, exactly as
    /// [`Notes::sections`] gives them, read in one pass over the Notes and
    /// Sections: for a list that shows many Notes in full (#114). Every id
    /// asked for is a key, one that is not a Note with the Sections that
    /// name it, if any.
    pub fn sections_of(&self, note_ids: &[String]) -> Result<BTreeMap<String, Vec<Section>>> {
        let mut of: BTreeMap<String, Vec<Section>> =
            note_ids.iter().map(|id| (id.clone(), Vec::new())).collect();
        // Every Note's fields, and the histories of the Sections and of
        // the Notes merged into them, each read once for all of them
        // however many there are (obf-1069).
        let pass = Pass::read(self.store)?;
        // Where each Note merged into one of them shows: its Amends show
        // there as well as under itself.
        let mut into: HashMap<String, String> = HashMap::new();
        let mut merged: Vec<String> = Vec::new();
        for id in &pass.ever {
            if !pass.notes.contains_key(id) {
                continue;
            }
            let Some(end) = self.merged_into(id, Some(&pass))? else {
                continue;
            };
            if !of.contains_key(&end) || into.contains_key(id) {
                continue;
            }
            merged.push(id.clone());
            into.insert(id.clone(), end);
        }
        let sections = self.store.ever_of_type(keys::TYPE_SECTION)?;
        let histories = self
            .store
            .histories_of(merged.iter().chain(sections.iter()).map(String::as_str))?;
        let history_of = |id: &str| histories.get(id).map(Vec::as_slice).unwrap_or(&[]);
        for id in &merged {
            let (Some(end), Some(held)) = (into.get(id), pass.notes.get(id)) else {
                continue;
            };
            let note = self.note_of(id, held, Some(&pass))?;
            if let (Some(note), Some(list)) = (note, of.get_mut(end)) {
                list.push(self.merged_section_in(note, end, Some(history_of(id)))?);
            }
        }
        for id in &sections {
            let history = history_of(id);
            let fields = Store::latest_fields(history.iter().cloned());
            // As [`Store::entities_of_type`] lists them.
            if fields.get(keys::TYPE) != Some(keys::TYPE_SECTION) {
                continue;
            }
            let Some(owner) = fields.get(keys::NOTE) else {
                continue;
            };
            let under: Vec<&str> = [Some(owner), into.get(owner).map(String::as_str)]
                .into_iter()
                .flatten()
                .filter(|note_id| of.contains_key(*note_id))
                .collect();
            for note_id in under {
                if let Some(section) =
                    self.section_in(id, note_id, &fields, Some(history), Some(&pass))?
                    && let Some(list) = of.get_mut(note_id)
                {
                    list.push(section);
                }
            }
        }
        for list in of.values_mut() {
            list.sort_by_key(|s| s.captured);
        }
        Ok(of)
    }

    /// The Note `note`, merged into `note_id`, as a Section of it.
    fn merged_section(&self, note: Note, note_id: &str) -> Result<Section> {
        self.merged_section_in(note, note_id, None)
    }

    /// [`Notes::merged_section`], its edits told by `history` when
    /// given.
    fn merged_section_in(
        &self,
        note: Note,
        note_id: &str,
        history: Option<&[Entry]>,
    ) -> Result<Section> {
        let (modified, edited_by) = self.last_edit(&note.id, history)?;
        Ok(Section {
            id: note.id,
            note_id: note_id.to_string(),
            text: note.text,
            text_format: note.text_format,
            text_version: note.text_version,
            text_editable: note.text_editable,
            captured: note.captured,
            context: note.context,
            photos: note.photos,
            recordings: note.recordings,
            transcripts: note.transcripts,
            photo_texts: note.photo_texts,
            removed_photos: note.removed_photos,
            removed_recordings: note.removed_recordings,
            removed_transcripts: note.removed_transcripts,
            removed_photo_texts: note.removed_photo_texts,
            attachments: note.attachments,
            attachment_texts: note.attachment_texts,
            removed_attachments: note.removed_attachments,
            removed_attachment_texts: note.removed_attachment_texts,
            boxes: note.boxes,
            code_language: note.code_language,
            modified,
            edited_by,
        })
    }

    /// When the text of the Note or Section `id` was last edited, as
    /// [`Section::modified`] says it (#183), as the Dart core's
    /// `textEdited`; `None` while it was never edited.
    pub fn text_edited(&self, id: &str) -> Result<Option<DateTime<Utc>>> {
        Ok(self.last_edit(id, None)?.0)
    }

    /// When the text of the Note or Section `id` was last edited, and who
    /// edited it, as the Dart core's `_lastEdit` (#183): the text that wins
    /// by latest wins, among those that count, once there is more than
    /// one; `None` while there is only the text it was captured with.
    /// Ordered by latest wins, not by the log, so every Device finds the
    /// same.
    fn last_edit(
        &self,
        id: &str,
        history: Option<&[Entry]>,
    ) -> Result<(Option<DateTime<Utc>>, Option<Profile>)> {
        let read;
        let history = match history {
            Some(given) => given,
            None => {
                read = self.store.history(id)?;
                &read
            }
        };
        let mut latest: Option<&Entry> = None;
        let mut texts: usize = 0;
        for e in history {
            if e.field != keys::TEXT {
                continue;
            }
            texts = texts.saturating_add(1);
            let newer = latest
                .is_none_or(|held| Store::latest_wins(e, held) == std::cmp::Ordering::Greater);
            if newer {
                latest = Some(e);
            }
        }
        match latest {
            Some(e) if texts > 1 => Ok((Some(e.date_at), self.store.editor_of(id, &e.device)?)),
            _ => Ok((None, None)),
        }
    }

    /// The Section `id` from its `fields`, shown under `note_id`.
    fn section(&self, id: &str, note_id: &str, fields: &Fields) -> Result<Option<Section>> {
        self.section_in(id, note_id, fields, None, None)
    }

    /// [`Notes::section`]; its `history`, when given, is not read again,
    /// nor what `pass` read.
    fn section_in(
        &self,
        id: &str,
        note_id: &str,
        fields: &Fields,
        history: Option<&[Entry]>,
        pass: Option<&Pass>,
    ) -> Result<Option<Section>> {
        if fields.get(keys::TYPE) != Some(keys::TYPE_SECTION) {
            return Ok(None);
        }
        // One in the trash shows nowhere but there (obf-1349).
        if fields.get(keys::TRASHED).is_some() {
            return Ok(None);
        }
        let (Some(_), Some(captured)) = (fields.get(keys::NOTE), fields.get(keys::CAPTURED)) else {
            return Ok(None);
        };
        let text = StoredText::read(fields.get(keys::TEXT));
        let boxes = self.boxes(id, &text, fields)?;
        let (modified, edited_by) = self.last_edit(id, history)?;
        Ok(Some(Section {
            id: id.to_string(),
            note_id: note_id.to_string(),
            text: text.text,
            text_format: text.format,
            text_version: text.version,
            text_editable: text.editable,
            captured: parse_time(captured)?,
            context: self.context(fields, pass)?,
            photos: Vec::new(),
            recordings: Vec::new(),
            transcripts: BTreeMap::new(),
            photo_texts: BTreeMap::new(),
            removed_photos: Vec::new(),
            removed_recordings: Vec::new(),
            removed_transcripts: Vec::new(),
            removed_photo_texts: Vec::new(),
            attachments: Vec::new(),
            attachment_texts: BTreeMap::new(),
            removed_attachments: Vec::new(),
            removed_attachment_texts: Vec::new(),
            boxes,
            code_language: fields
                .get(keys::LANGUAGE)
                .filter(|l| !l.is_empty())
                .map(str::to_string),
            modified,
            edited_by,
        }))
    }

    /// The Capture Context in the `fields` of a Note or Section, with the
    /// Named Place its location lies in: among those `pass` read, when
    /// given.
    fn context(&self, fields: &Fields, pass: Option<&Pass>) -> Result<CaptureContext> {
        let location = Coordinates::decode(fields.get(keys::LOCATION));
        let named_place = match (location, pass) {
            (Some(at), Some(pass)) => named_place_at(pass.named()?, at).cloned(),
            (Some(at), None) => NamedPlaces::new(self.store).at(at)?,
            (None, _) => None,
        };
        let source_app = match fields.get(keys::SOURCE_PACKAGE) {
            Some(package) if !package.is_empty() => Some(SourceApp {
                package: package.to_string(),
                label: fields.get(keys::SOURCE_LABEL).map(str::to_string),
            }),
            _ => None,
        };
        Ok(CaptureContext {
            location,
            named_place,
            source_app,
            calendar_events: names(fields.get(keys::CALENDAR)),
            bluetooth_devices: names(fields.get(keys::BLUETOOTH)),
        })
    }

    /// The Note `id` ends up in at the end of its Merge chain, or `None`
    /// when it stands alone. A chain stops before a Note this Device does
    /// not hold. A loop stops at its lowest id, so every Device keeps the
    /// same Note. With `pass`, the chain is followed in the fields it
    /// read.
    fn merged_into(&self, id: &str, pass: Option<&Pass>) -> Result<Option<String>> {
        let mut chain = vec![id.to_string()];
        loop {
            let Some(last) = chain.last() else {
                return Ok(None);
            };
            let next = match pass {
                Some(pass) => pass
                    .notes
                    .get(last)
                    .and_then(|f| f.get(keys::MERGED))
                    .map(str::to_string),
                None => self.store.current(last, keys::MERGED)?,
            };
            let Some(next) = next else {
                break;
            };
            let is_note = match pass {
                Some(pass) => pass.notes.contains_key(&next),
                None => self.store.current(&next, keys::TYPE)?.as_deref() == Some(keys::TYPE_NOTE),
            };
            if !is_note {
                break;
            }
            if let Some(start) = chain.iter().position(|c| *c == next) {
                let kept = chain
                    .iter()
                    .skip(start)
                    .min_by(|a, b| crate::store::utf16_cmp(a, b))
                    .cloned();
                return Ok(kept.filter(|k| k != id));
            }
            chain.push(next);
        }
        Ok(chain.last().filter(|last| *last != id).cloned())
    }
}

/// What a list of many Notes reads once rather than for each Note
/// (obf-1069), as the Dart core's `_Pass`: every Note's fields, its Merge
/// chain followed in them; which Areas and Topics exist; the Named
/// Places, once a Note has a location. The pass over every Note is kept
/// until the log changes ([`Store::worked_out`]), so the lists of one
/// read share it.
struct Pass<'a> {
    store: &'a Store,
    read: Arc<PassRead>,
}

/// What a [`Pass`] read.
struct PassRead {
    /// The entities whose `$type` was a Note's at some time, in the order
    /// [`Store::entities_of_type`] keeps; in a pass over some Notes
    /// ([`Pass::of`]), those asked for.
    ever: Vec<String>,
    /// The fields of every Note, by id: those whose current `$type` is a
    /// Note's, as [`Store::current_fields_of_type`] reads them; in a pass
    /// over some Notes, of those and of the Notes their Merge chains lead
    /// to.
    notes: HashMap<String, Fields>,
    places: OnceLock<HashSet<String>>,
    named: OnceLock<Vec<NamedPlace>>,
}

impl PassRead {
    fn new(ever: Vec<String>, notes: HashMap<String, Fields>) -> PassRead {
        PassRead {
            ever,
            notes,
            places: OnceLock::new(),
            named: OnceLock::new(),
        }
    }
}

impl std::ops::Deref for Pass<'_> {
    type Target = PassRead;

    fn deref(&self) -> &PassRead {
        &self.read
    }
}

/// What [`Pass::read`] is kept under.
const PASS: &str = "notes:pass";

/// What [`Store::current_fields_of`] gives for each of `entities`; those
/// of the Notes taken from the pass over every Note where one is kept
/// (obf-1069), not read again.
pub(crate) fn current_fields_of<'i>(
    store: &Store,
    entities: impl IntoIterator<Item = &'i str>,
) -> Result<HashMap<String, Fields>> {
    let Some(pass) = store.worked_out_held::<PassRead>(PASS)? else {
        return store.current_fields_of(entities);
    };
    let mut out = HashMap::new();
    let mut rest = Vec::new();
    for id in entities {
        match pass.notes.get(id) {
            Some(fields) => {
                out.insert(id.to_string(), fields.clone());
            }
            None => rest.push(id),
        }
    }
    out.extend(store.current_fields_of(rest)?);
    Ok(out)
}

impl<'a> Pass<'a> {
    fn read(store: &'a Store) -> Result<Pass<'a>> {
        let read = store.worked_out(PASS, || {
            let ever = store.ever_of_type(keys::TYPE_NOTE)?;
            let mut notes = store.current_fields_of(ever.iter().map(String::as_str))?;
            notes.retain(|_, fields| fields.get(keys::TYPE) == Some(keys::TYPE_NOTE));
            Ok(PassRead::new(ever, notes))
        })?;
        Ok(Pass { store, read })
    }

    /// The pass over the Notes of `ids` alone, `ever` in their order: the
    /// fields of those that are Notes, and of the Notes their Merge
    /// chains lead to, read a few hundred at a time; those in `known`,
    /// the current fields of some entities already read, not again.
    fn of<'i>(
        store: &'a Store,
        ids: impl IntoIterator<Item = &'i str>,
        known: &HashMap<String, Fields>,
    ) -> Result<Pass<'a>> {
        let mut ever = Vec::new();
        let mut seen = HashSet::new();
        for id in ids {
            if seen.insert(id.to_string()) {
                ever.push(id.to_string());
            }
        }
        let mut notes = HashMap::new();
        let mut reading = ever.clone();
        while !reading.is_empty() {
            let unknown = reading.iter().filter(|id| !known.contains_key(*id));
            let mut read = current_fields_of(store, unknown.map(String::as_str))?;
            let mut next = Vec::new();
            for id in reading {
                let Some(fields) = read.remove(&id).or_else(|| known.get(&id).cloned()) else {
                    continue;
                };
                if fields.get(keys::TYPE) != Some(keys::TYPE_NOTE) {
                    continue;
                }
                if let Some(into) = fields.get(keys::MERGED)
                    && seen.insert(into.to_string())
                {
                    next.push(into.to_string());
                }
                notes.insert(id, fields);
            }
            reading = next;
        }
        Ok(Pass {
            store,
            read: Arc::new(PassRead::new(ever, notes)),
        })
    }

    /// Every Area and Topic that exists ([`Places::ids`]).
    fn places(&self) -> Result<&HashSet<String>> {
        if let Some(held) = self.read.places.get() {
            return Ok(held);
        }
        let read = Places::new(self.store).ids()?;
        Ok(self.read.places.get_or_init(|| read))
    }

    /// Every Named Place ([`NamedPlaces::all`]).
    fn named(&self) -> Result<&[NamedPlace]> {
        if let Some(held) = self.read.named.get() {
            return Ok(held);
        }
        let read = NamedPlaces::new(self.store).all()?;
        Ok(self.read.named.get_or_init(|| read))
    }
}

/// The hashes of the photos or recordings under `prefix`, in the order
/// they were added.
fn added(fields: &Fields, prefix: &str) -> Vec<String> {
    fields
        .iter()
        .filter(|(_, value)| *value == Some(keys::ADDED))
        .filter_map(|(key, _)| key.strip_prefix(prefix).map(str::to_string))
        .collect()
}

/// The hashes of the photos or recordings under `prefix` that were
/// removed, in the order they were added.
fn removed(fields: &Fields, prefix: &str) -> Vec<String> {
    fields
        .iter()
        .filter(|(_, value)| value.is_none())
        .filter_map(|(key, _)| key.strip_prefix(prefix).map(str::to_string))
        .collect()
}

/// Whether the text `field` was written and then removed: it holds null.
fn removed_text(fields: &Fields, field: &str) -> bool {
    fields
        .iter()
        .any(|(key, value)| key == field && value.is_none())
}

/// Whether a Transcript or Photo Text says anything: an empty one means
/// nothing was found.
fn has_text(text: Option<&String>) -> bool {
    text.is_some_and(|t| !t.trim().is_empty())
}

/// A stored JSON list of names, its strings in their order; empty when
/// absent or unreadable.
fn names(json: Option<&str>) -> Vec<String> {
    match json.map(serde_json::from_str::<serde_json::Value>) {
        Some(Ok(serde_json::Value::Array(items))) => items
            .into_iter()
            .filter_map(|item| match item {
                serde_json::Value::String(name) => Some(name),
                _ => None,
            })
            .collect(),
        _ => Vec::new(),
    }
}

/// The texts under `prefix`, by the hash they belong to.
fn texts(fields: &Fields, prefix: &str) -> BTreeMap<String, String> {
    fields
        .iter()
        .filter_map(|(key, value)| {
            Some((key.strip_prefix(prefix)?.to_string(), value?.to_string()))
        })
        .collect()
}

/// The username and the addresses of the Note of the current `fields`
/// while it is a Login (ADR 0064), as the Dart core's `loginTexts`; none
/// for any other Note.
fn login_texts(fields: &Fields) -> Vec<String> {
    use crate::logins::{addresses_of, keys as login_keys};
    let kind = crate::checklists::parse_list_kind(fields.get(crate::checklists::keys::KIND));
    if kind.map(|(list, _)| list) != Some(login_keys::LOGIN) {
        return Vec::new();
    }
    fields
        .get(login_keys::USERNAME)
        .map(str::to_string)
        .into_iter()
        .chain(addresses_of(fields.get(login_keys::ADDRESSES)))
        .collect()
}

#[cfg(test)]
mod merge_kinds_tests;
#[cfg(test)]
mod tests;
