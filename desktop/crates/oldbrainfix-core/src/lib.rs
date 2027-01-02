//! Core of the Old Brain Fix desktop app: a reimplementation of the Dart
//! core's signed, append-only entry log (ADR 0002) and of what the
//! screens read from it and write to it, Notes with their Sections, Areas
//! and Topics, Routines and Reminders with the alarm plan, the Nudge,
//! the Missed Summary, their history and their calendar file, Frogs with today's pick, Tallies with their entries and charts, Checklists and Shopping Lists with their Lines, this Device's settings, and the question marks of
//! the background; and of the photos, voice recordings and attached
//! files kept beside the log, with their Photo Texts, Transcripts and
//! Attachment Texts and the search over them; and the LAN sync between Devices with its pair codes, keys and
//! paired Devices, the Area keys and the shared folder and bundle files they seal, the Sent Items one person sends another, the Packs of copied Notes one hands another, the encrypted Backups with their Recovery Sheet, the user's own Profile, the Imports of a folder of files and of a Google Keep export, and the vault of Markdown files written for another tool and rebuilt from it. The Dart core
//! writes the fixtures under `desktop/fixtures`; this crate must read them
//! the same and write the same entries.

pub mod account_categories;
pub mod account_notes;
pub mod account_statements;
pub mod ai_port;
pub mod ai_task;
pub mod ai_tools;
pub mod alarms;
pub mod app_link;
mod area_emoji;
pub mod ask;
pub mod ask_judged;
pub mod ask_thread;
pub mod axt;
pub mod backlinks;
pub mod backup;
pub mod backup_local;
pub mod backup_settings;
pub mod blobs;
pub mod blocks;
pub mod box_keys;
pub mod boxes;
pub mod bundle;
pub mod calendar_files;
pub mod cards;
pub mod changes_nudges;
pub mod checklists;
pub mod conflicts;
pub mod discovery;
pub mod entry;
pub mod error;
pub mod extracted_text;
pub mod favourites;
pub mod file_text;
pub mod findings;
pub mod folder;
pub mod frogs;
pub mod grooming;
pub mod help_notes;
pub mod hidden;
pub mod highlight;
pub mod history;
pub mod ics;
pub mod import_formats;
pub mod imports;
pub mod join;
pub mod keys;
pub mod kind_filter;
pub mod lan;
pub mod legacy;
pub mod legacy_space;
pub mod legacy_transfer;
pub mod logins;
pub mod mail;
pub mod markdown;
pub mod named_places;
pub mod note_history;
pub mod note_kinds;
pub mod notes;
pub mod nudges;
pub mod obsidian;
pub mod offers;
pub mod one_time_codes;
pub mod overrides;
pub mod packs;
pub mod pairing;
pub mod password_exports;
pub mod pending;
pub mod people;
pub mod person_join;
pub mod person_notes;
pub mod person_settings;
pub mod photos;
pub mod places;
pub mod profile;
pub mod question_marks;
pub mod recovery;
pub mod relations;
pub mod routine_pauses;
pub mod routines;
pub mod saturating;
pub mod schedule;
pub mod schedule_sentence;
pub mod search;
pub(crate) mod search_index;
pub mod sent;
pub mod sessions;
pub mod settings;
pub mod share;
pub mod shared;
pub mod shopping_lists;
pub mod signing;
pub mod store;
pub mod successor;
pub mod sync;
pub mod tag_tree;
pub mod tallies;
pub mod tally_units;
pub mod text_boxes;
pub mod text_format;
pub mod text_pages;
pub mod text_tags;
pub mod transcript_prompts;
pub mod trash;
pub mod vault;
pub mod vcards;

/// The symbol of `alphabet` for the low five bits of `value`, as the
/// pair codes, the Recovery Sheet and the Profile codes write base32.
pub(crate) fn base32_symbol(alphabet: &[u8; 32], value: u64) -> char {
    // Proof: the mask keeps the index in 0..=31, and the alphabet's type
    // holds exactly 32 symbols, so the index is always in bounds.
    #[expect(
        clippy::indexing_slicing,
        reason = "the mask keeps the index below the alphabet's 32 symbols"
    )]
    let symbol = alphabet[(value & 31) as usize];
    char::from(symbol)
}

pub use alarms::{
    Alarms, MissedSummary, OpenOccurrence, PlannedAlarm, PlannedHeadsUp, QuietDays, QuietStretch,
};
pub use area_emoji::area_emoji;
pub use backlinks::Backlinks;
pub use boxes::Boxes;
pub use cards::{CardOpened, CardTaken};
pub use checklists::{
    Checklist, ChecklistAgendaRow, Checklists, DeletedLine, Line, LineChecks, RoutineOccurrence,
};
pub use conflicts::{Conflict, ConflictVersion};
pub use entry::{Entry, WireEntry, dart_iso, parse_time};
pub use error::{Error, Result};
pub use favourites::Favourites;
pub use file_text::{FileKind, FileReading};
pub use frogs::{Frog, Frogs, FrogsToday};
pub use grooming::{
    Duplicates, Grooming, GroomingGroup, GroomingSection, ImportArea, Junk, JunkKind,
    OlderVersions, OneSubject, SameName, SamePerson, SubjectWhy, VersionWhy,
};
pub use help_notes::{HelpNotes, HelpTexts, WhatsNew, compare_versions, parse_whats_new};
pub use history::{
    Adherence, DayTally, DoneTiming, HistoryEntry, OccurrenceStatus, RoutineHistory, ScheduleSpan,
};
pub use imports::{
    EarlierImport, ImportFile, ImportSourceKind, ImportSummary, ImportedFrom, ImportedLine,
    ImportedLogin, ImportedNote, Imports,
};
pub use mail::{
    ImapMailServer, Mail, MailAfterFetch, MailFetch, MailFetchSummary, MailNote, MailProblem,
    MailProtocol, MailServer, MailServerError, MailboxSetup, PopMailServer, TlsMailServer,
    fetch_mail,
};
pub use named_places::{Coordinates, NamedPlace, NamedPlaces};
pub use note_history::{NoteChange, NoteChangeKind, NoteHistory};
pub use notes::{
    Attachment, Blob, CaptureContext, CapturedDetail, Importance, NewFile, Note, Notes, Section,
    SourceApp, TrashedSection, Wordless,
};
pub use nudges::{PlannedChangesNudge, PlannedNudge, QuietHours};
/// The text of a PDF and the scans of its pages without one (ADR 0047).
pub use oldbrainfix_pdf as pdf;
pub use overrides::PersonOverride;
pub use packs::{
    OpenedPack, Pack, PackAdded, PackError, PackFrom, PackItem, PackItemKind, PackNote,
    PackRelation, PackRoutine, PackTicks,
};
pub use pairing::PairedDevice;
pub use pending::{
    AcceptedChanges, KeptEdit, PendingChange, PendingDraft, PendingEntry, PendingSet,
};
pub use people::{NoteAccess, PersonFilter, PersonTaken};
pub use person_settings::{
    DateStyle, FirstDay, PersonSettings, date_style_of_region, first_day_of_region,
};
pub use places::{
    AREA_ICON_GROUPS, Area, MoveProgress, NotesGo, Places, STARTER_SET, StarterPlace, Stopping,
    Topic,
};
pub use profile::{OwnProfile, Profile, ProfileChoice, SentProfile};
pub use routine_pauses::{RoutinePause, RoutinePauses};
pub use routines::{Agenda, AgendaRow, HeadsUpUnit, NewerRoutine, Routine, Routines};
pub use schedule::{
    ClockTime, Day, Occurrence, Recurrence, RepeatEnd, RepeatKind, RepeatUnit, Schedule,
    SimpleRepeat, WallClock,
};
pub use search::Search;
pub use sessions::{
    Session, SessionMarks, SessionOccurrence, SessionPick, SessionRule, SessionSetup, Sessions,
};
pub use settings::{
    DeviceSettings, QuickNoteControl, SnoozeLevel, SpeechModelChoice, SpeechModelSource, TextSize,
    ThemeChoice,
};
pub use shared::{AreaAccess, AreaRole, Grant, Invite, Person};
pub use shopping_lists::{
    BackIn, ListOnAgenda, Reappear, ReappearUnit, ShoppingAgenda, ShoppingAgendaRow, ShoppingLine,
    ShoppingList, ShoppingLists, ShoppingOnAgenda,
};
pub use signing::{ImportReport, KeyRecord, KeyTrust, PinnedKey, SigningKey};
pub use store::{Clock, Fields, IdMaker, MomentRow, RefusalMark, RefusedRun, STORE_VERSION, Store};
pub use sync::Moment;
pub use tag_tree::{TagNode, TagTree};
pub use tallies::{
    Tallies, Tally, TallyBucket, TallyCheckCounts, TallyEntry, TallyField, TallyLastCheck,
    TallyPeriod,
};
pub use tally_units::{TallyRule, UnitKind, UnitSystem};
pub use text_boxes::{BoxState, BoxTick, FoundBox, ShownBox, ShownText};
pub use text_format::StoredText;
pub use text_pages::TextPage;
pub use text_tags::FoundTag;
pub use transcript_prompts::TranscriptPrompts;
pub use trash::{Trash, TrashEmptied};

/// The app's name, as the window title shows it.
pub const APP_NAME: &str = "Old Brain Fix";

/// The application id, shared with the phone.
pub const APP_ID: &str = "io.github.paxel.oldbrainfix";
