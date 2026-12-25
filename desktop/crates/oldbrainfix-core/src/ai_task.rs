//! AI Tasks (CONTEXT.md, ADR 0026, #112): one job an AI client does
//! through the desktop's AI port ([`crate::ai_port`]), every change of
//! it a Pending Change (ADR 0022) of one set of kind [`AI_TASK_KIND`],
//! shown while it waits and kept only when the user accepts it.
//!
//! The tools ([`crate::ai_tools`]) write through the same calls as the
//! screens. On the thread that answers a tool, inside
//! [`Store::drafting`], every [`Store::append`] becomes a draft of the
//! set instead, after two checks: the field is one an AI Task may write
//! at all (nothing that reaches other people or decides trust), and this
//! Device's role in the Shared Area, as the log has it, allows it. The
//! user's own edits on other threads, or after the call, reach the log
//! as ever.
//!
//! Sync goes on meanwhile (obf-1076): the drafts are no entries, so
//! nothing that syncs, sends or backs up carries them, and what comes in
//! goes into the log, the review marking where it touches a draft
//! ([`AiFieldChange::synced`]). The alarms fire from the log alone
//! ([`Store::log_only`]): an alarm never moves or comes because of a
//! change nobody accepted yet.

use std::collections::{BTreeMap, HashMap};
use std::thread::ThreadId;

use chrono::{DateTime, Utc};

use crate::account_categories::{self, AccountCategories, keys as category_keys};
use crate::account_notes::{AccountNotes, keys as account_keys};
use crate::account_statements::keys as statement_keys;
use crate::checklists::{Checklists, keys as line_keys, parse_list_kind};
use crate::entry::Entry;
use crate::favourites::keys as star_keys;
use crate::frogs::keys as frog_keys;
use crate::logins::keys as login_keys;
use crate::notes::keys as note_keys;
use crate::pending::{GiveWay, PendingDraft, unit_fields};
use crate::person_notes::keys as person_keys;
use crate::person_settings::keys as setting_keys;
use crate::places::keys as place_keys;
use crate::relations::keys as relation_keys;
use crate::routines::{
    Routines, SHIPPED_SOUNDS, heads_up_keys, keys as routine_keys, own_sound_of,
};
use crate::sessions::{Sessions, keys as session_keys};
use crate::shopping_lists::{ShoppingLists, keys as shopping_keys};
use crate::store::Store;
use crate::tallies::keys as tally_keys;
use crate::{Error, Result};

/// The kind of pending set an AI Task is.
pub const AI_TASK_KIND: &str = "ai-task";

/// The fields an AI Task may write, by the type of the entity: what the
/// user can do with Notes, Areas, Topics, Merges, the trash, Importance,
/// Routines and Reminders with the user's own Heads-ups (obf-1046), and
/// the set-up of Tallies, Sessions, Checklists, Shopping Lists and Frogs
/// (#168), a Login's username, password, addresses and one-time code
/// (obf-1260), never its passkeys, a Person's fields but its picture
/// (obf-1241), an Account's currency when it makes the Account
/// (obf-1245, ADR 0078), its IBAN, BIC and holder, and Mine only as not
/// Mine while it makes one a Person holds (obf-1363, ADR 0092), the
/// user's own stars, a Note's Relations
/// (`relation:<id>`, obf-1237), the order of its parts
/// (`parts:order`, obf-1238), and of the person's settings their
/// categories, none taken out, payee rules (obf-1246, ADR 0079) and the
/// import columns of an Account it sees (obf-1247, ADR 0080).
/// Not a role,
/// a block, an Override, a Sent Item's link, a Profile, nor a photo or
/// recording, nor a payment card's number, expiry, name or code
/// (obf-1379, ADR 0093); and none of the user's own data: no check-off, Tally
/// entry, tick of a Line or Box, Session pick, eaten Frog nor
/// Transaction.
const NOTE_FIELDS: [&str; 38] = [
    note_keys::TYPE,
    note_keys::CAPTURED,
    note_keys::TEXT,
    note_keys::LANGUAGE,
    note_keys::PLACE,
    note_keys::IMPORTANCE,
    note_keys::TRASHED,
    note_keys::MERGED,
    note_keys::SPAWNED,
    note_keys::NUDGE,
    line_keys::KIND,
    session_keys::POOL,
    session_keys::COUNT,
    session_keys::RULE,
    tally_keys::BAR,
    tally_keys::SETS,
    tally_keys::SET_COUNT,
    login_keys::USERNAME,
    login_keys::PASSWORD,
    login_keys::ADDRESSES,
    login_keys::ONE_TIME_CODE,
    person_keys::PREFIX,
    person_keys::GIVEN_NAME,
    person_keys::MIDDLE_NAME,
    person_keys::FAMILY_NAME,
    person_keys::SUFFIX,
    person_keys::BIRTHDAY,
    person_keys::PHONES,
    person_keys::EMAILS,
    person_keys::ADDRESSES,
    person_keys::COMPANY,
    person_keys::ROLE,
    person_keys::WEBSITE,
    account_keys::CURRENCY,
    account_keys::IBAN,
    account_keys::BIC,
    account_keys::HOLDER,
    account_keys::MINE,
];
/// The fields of an Account an AI Task writes (obf-1245, obf-1363).
const ACCOUNT_FIELDS: [&str; 5] = [
    account_keys::CURRENCY,
    account_keys::IBAN,
    account_keys::BIC,
    account_keys::HOLDER,
    account_keys::MINE,
];
/// The keys of a Tally's field on its Note, `tally:<field id>:<key>`.
const TALLY_FIELD_KEYS: [&str; 6] = [
    tally_keys::NAME,
    tally_keys::UNIT,
    tally_keys::TARGET,
    tally_keys::RULE,
    tally_keys::HIDDEN,
    tally_keys::KIND,
];
const SECTION_FIELDS: [&str; 4] = [
    note_keys::TYPE,
    note_keys::NOTE,
    note_keys::CAPTURED,
    note_keys::TEXT,
];
/// A Routine: never a Session's setup, which lies on its Note (ADR 0039).
const ROUTINE_FIELDS: [&str; 11] = [
    routine_keys::TYPE,
    routine_keys::NOTE,
    routine_keys::START,
    routine_keys::TIMES,
    routine_keys::RULE,
    routine_keys::RENAG,
    routine_keys::ESCALATION,
    // The shipped sound of its Ring (obf-1256).
    routine_keys::SOUND,
    routine_keys::TRASHED,
    routine_keys::TRASHED_WITH,
    // The birthday a Person's Routine follows (obf-1243).
    routine_keys::BIRTHDAY,
];
/// A Line of a Checklist or Shopping List: never whether it is checked.
const LINE_FIELDS: [&str; 9] = [
    line_keys::TYPE,
    line_keys::NOTE,
    line_keys::MADE,
    line_keys::TEXT,
    line_keys::ORDER,
    line_keys::INDENT,
    line_keys::TRASHED,
    // The Note a Line was merged from (obf-1350).
    line_keys::FROM,
    shopping_keys::REAPPEAR,
];
/// A Frog: never when it was eaten.
const FROG_FIELDS: [&str; 3] = [frog_keys::TYPE, frog_keys::NOTE, frog_keys::TRASHED];
const AREA_FIELDS: [&str; 4] = [
    place_keys::TYPE,
    place_keys::NAME,
    place_keys::COLOUR,
    place_keys::ICON,
];
const TOPIC_FIELDS: [&str; 4] = [
    place_keys::TYPE,
    place_keys::AREA,
    place_keys::NAME,
    place_keys::ICON,
];
/// The type of the user's own Agenda choices for a Note, the entity
/// `agenda:<note id>`
/// ([`crate::checklists::keys::AGENDA_PREFIX`]).
const AGENDA_TYPE: &str = "agenda";
/// The user's own choices for the Agenda, `agenda:<note id>`: how a
/// Shopping List (#186) or a Checklist without a Routine (#219) shows
/// there.
const AGENDA_FIELDS: [&str; 2] = [shopping_keys::AGENDA, line_keys::AGENDA];
/// The type of the user's own Heads-ups of a Routine, the entity
/// `headsups:<routine id>` ([`heads_up_keys::PREFIX`], obf-1046).
const HEADS_UPS_TYPE: &str = "headsups";
/// The user's own Heads-ups of a Routine: its offsets.
const HEADS_UPS_FIELDS: [&str; 1] = [heads_up_keys::HEADS_UPS];
/// The type of the user's own star on an Area, Topic or Note, the entity
/// `star:<id>` ([`star_keys::PREFIX`], obf-1208, obf-1260).
const STAR_TYPE: &str = "star";
/// The user's own star: whether it is set.
const STAR_FIELDS: [&str; 1] = [star_keys::STARRED];

/// The fields of a Note's or Section's Capture Context, which an AI Task
/// only ever removes (ADR 0037): it never says where or when something
/// was captured.
const CONTEXT_FIELDS: [&str; 5] = [
    note_keys::LOCATION,
    note_keys::SOURCE_PACKAGE,
    note_keys::SOURCE_LABEL,
    note_keys::CALENDAR,
    note_keys::BLUETOOTH,
];
/// The fields written only when an entity is made: its type, when it was
/// captured, the Note it belongs to and the making of a Line's list.
const MADE_ONCE: [&str; 4] = [
    note_keys::TYPE,
    note_keys::CAPTURED,
    note_keys::NOTE,
    line_keys::MADE,
];

/// Whether `field` is the key of a Tally's field on a Note.
fn is_tally_field(field: &str) -> bool {
    field
        .strip_prefix(tally_keys::FIELD_PREFIX)
        .and_then(|rest| rest.rsplit_once(':'))
        .is_some_and(|(id, key)| !id.is_empty() && TALLY_FIELD_KEYS.contains(&key))
}

/// Whether `field` of `entity` is one of the person's settings an AI
/// Task may write (obf-1246, ADR 0079): their categories and payee
/// rules, no other.
fn is_category_setting(entity: &str, field: &str) -> bool {
    entity == setting_keys::ENTITY
        && (field == category_keys::CATEGORIES
            || field.starts_with(category_keys::PAYEE_RULE_PREFIX))
}

/// The Account whose import columns `field` of `entity` is, when it is
/// such a field of the person's settings (obf-1247, ADR 0080).
pub(crate) fn import_columns_of<'f>(entity: &str, field: &'f str) -> Option<&'f str> {
    field
        .strip_prefix(statement_keys::IMPORT_COLUMNS_PREFIX)
        .filter(|_| entity == setting_keys::ENTITY)
}

/// Whether `field` is the count of a Session for one weekday, on its
/// Note.
fn is_weekday_count(field: &str) -> bool {
    (1..=7).any(|weekday| field == session_keys::count_on(weekday))
}

/// Which thread drafts into which set, which read the log alone, and
/// which read as the AI ([`Store::for_ai`]).
#[derive(Default)]
pub(crate) struct Scopes {
    drafting: HashMap<ThreadId, String>,
    log_only: HashMap<ThreadId, usize>,
    pub(crate) for_ai: HashMap<ThreadId, crate::hidden::AiView>,
    /// The Join of two Persons `join_persons` drafts on the thread
    /// (obf-1281, ADR 0087): the Person going and the one kept, whose
    /// Routines alone may be moved from the one to the other.
    joining: HashMap<ThreadId, (String, String)>,
}

/// Ends [`Store::joining_persons`] for the thread, also on a panic.
struct JoinEnd<'a>(&'a Store);

impl Drop for JoinEnd<'_> {
    fn drop(&mut self) {
        let thread = std::thread::current().id();
        self.0.scopes.lock().joining.remove(&thread);
    }
}

/// Ends a scope of [`Scopes`] for the thread, also when its body panics.
struct ScopeEnd<'a> {
    store: &'a Store,
    drafting: bool,
}

impl Drop for ScopeEnd<'_> {
    fn drop(&mut self) {
        let thread = std::thread::current().id();
        let mut scopes = self.store.scopes.lock();
        if self.drafting {
            scopes.drafting.remove(&thread);
        } else if let Some(depth) = scopes.log_only.get_mut(&thread) {
            *depth = (*depth).saturating_sub(1);
            if *depth == 0 {
                scopes.log_only.remove(&thread);
            }
        }
    }
}

/// What a group of the review holds (#112, #168): the Notes added, filed,
/// merged, moved to the trash or back, whose text or Importance changed,
/// the Tallies set up, the Checklists and Shopping Lists with their
/// Lines, the Logins made and their values set (obf-1260), the Persons
/// made and their values set (obf-1241), the Accounts made (obf-1245),
/// the person's categories and payee rules (obf-1246), the Frogs, the
/// Routines and Reminders changed, the Sessions,
/// the Areas and Topics changed, and anything else. In the order the
/// review shows them.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub enum AiChangeKind {
    NoteAdded,
    NoteFiled,
    NoteMerged,
    NoteTrashed,
    NoteRestored,
    NoteText,
    NoteImportance,
    Tally,
    List,
    Login,
    Person,
    Account,
    Categories,
    Frog,
    Routine,
    Session,
    Place,
    Other,
}

/// One field an AI Task changes: what the log holds now (`before`) and
/// what the task wrote (`after`). `mine_wins` when one of the user's own
/// Devices wrote the field after the task did: Accept keeps the user's.
/// `synced` when another Device's edit of it came in by sync after the
/// task wrote it (obf-1076): with `mine_wins` one of the user's own,
/// which Accept keeps; without, another person's, which Accept writes
/// the task's value over.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AiFieldChange {
    pub field: String,
    pub before: Option<String>,
    pub after: Option<String>,
    pub mine_wins: bool,
    pub synced: bool,
}

/// One entity an AI Task changes, within one group: a Note, Section,
/// Routine, Area or Topic, with the Note to open for it, if any.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AiReviewItem {
    pub kind: AiChangeKind,
    pub entity: String,
    pub note: Option<String>,
    pub changes: Vec<AiFieldChange>,
}

/// The review of an AI Task: its changes grouped by kind, each group in
/// the order the task first changed its entities.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct AiReview {
    pub groups: Vec<(AiChangeKind, Vec<AiReviewItem>)>,
}

impl AiReview {
    /// Whether the task changed nothing.
    pub fn is_empty(&self) -> bool {
        self.groups.is_empty()
    }
}

/// The group the change of `field` to `after` on an entity of type `ty`
/// falls in; `made` for an entity the task made, `session` for a Routine
/// that runs a Session.
fn kind_of(ty: &str, made: bool, session: bool, field: &str, after: Option<&str>) -> AiChangeKind {
    match ty {
        "note" if is_tally_field(field) => AiChangeKind::Tally,
        "note" if session_keys::is_setup(field) => AiChangeKind::Session,
        "note" if login_keys::FROM_TEXT.contains(&field) => AiChangeKind::Login,
        "note"
            if field == line_keys::KIND
                && parse_list_kind(after).map(|(kind, _)| kind) == Some(login_keys::LOGIN) =>
        {
            AiChangeKind::Login
        }
        "note" if person_keys::ALL.contains(&field) => AiChangeKind::Person,
        "note"
            if field == line_keys::KIND
                && parse_list_kind(after).map(|(kind, _)| kind) == Some(person_keys::PERSON) =>
        {
            AiChangeKind::Person
        }
        "note" if ACCOUNT_FIELDS.contains(&field) => AiChangeKind::Account,
        "note"
            if field == line_keys::KIND
                && parse_list_kind(after).map(|(kind, _)| kind) == Some(account_keys::ACCOUNT) =>
        {
            AiChangeKind::Account
        }
        "note" if field == line_keys::KIND => AiChangeKind::List,
        "note" if made => AiChangeKind::NoteAdded,
        "note" => match field {
            note_keys::PLACE | note_keys::SPAWNED | note_keys::NUDGE => AiChangeKind::NoteFiled,
            note_keys::MERGED if after.is_some() => AiChangeKind::NoteMerged,
            note_keys::TRASHED if after.is_some() => AiChangeKind::NoteTrashed,
            note_keys::TRASHED => AiChangeKind::NoteRestored,
            note_keys::TEXT | note_keys::LANGUAGE => AiChangeKind::NoteText,
            note_keys::IMPORTANCE => AiChangeKind::NoteImportance,
            _ => AiChangeKind::Other,
        },
        "section" => AiChangeKind::NoteText,
        "routine" if session => AiChangeKind::Session,
        "routine" => AiChangeKind::Routine,
        line_keys::TYPE_LINE | AGENDA_TYPE => AiChangeKind::List,
        HEADS_UPS_TYPE => AiChangeKind::Routine,
        frog_keys::TYPE_FROG => AiChangeKind::Frog,
        "area" | "topic" => AiChangeKind::Place,
        "settings"
            if field == category_keys::CATEGORIES
                || field.starts_with(category_keys::PAYEE_RULE_PREFIX) =>
        {
            AiChangeKind::Categories
        }
        "settings" if field.starts_with(statement_keys::IMPORT_COLUMNS_PREFIX) => {
            AiChangeKind::Account
        }
        _ => AiChangeKind::Other,
    }
}

impl Store {
    /// The AI Task waiting for its review, or open: the id of its set;
    /// `None` when there is none.
    pub fn ai_task(&self) -> Result<Option<String>> {
        Ok(self
            .pending_sets()?
            .into_iter()
            .find(|s| s.kind == AI_TASK_KIND)
            .map(|s| s.id))
    }

    /// Opens an AI Task, shown at once, and returns its id: the one that
    /// waits, when one does, as there is one at a time.
    pub fn open_ai_task(&self) -> Result<String> {
        match self.ai_task()? {
            Some(id) => Ok(id),
            None => self.open_pending(AI_TASK_KIND, true, None),
        }
    }

    /// Runs `body` with every write this thread makes drafted into the AI
    /// Task `id` ([`Store::append`]): the reads see it as stored, the log
    /// sees nothing. Photos, recordings, local settings and entries from
    /// elsewhere cannot be written meanwhile. When `body` fails, the set
    /// is left as it was before.
    pub fn drafting<T>(&self, id: &str, body: impl FnOnce() -> Result<T>) -> Result<T> {
        let before = self
            .pending_set(id)?
            .filter(|s| s.kind == AI_TASK_KIND)
            .ok_or_else(|| Error::Invalid(format!("no AI Task {id}")))?;
        let thread = std::thread::current().id();
        {
            let mut scopes = self.scopes.lock();
            if scopes.drafting.contains_key(&thread) {
                return Err(Error::Invalid("already drafting".into()));
            }
            scopes.drafting.insert(thread, id.to_string());
        }
        let out = {
            let _end = ScopeEnd {
                store: self,
                drafting: true,
            };
            body()
        };
        if out.is_err() {
            self.keep_pending_set(before)?;
        }
        out
    }

    /// Runs `body`, the Join of the Person `gone` into the Person `keep`
    /// that `join_persons` drafts (obf-1281, ADR 0087), letting it move
    /// a Routine of `gone` to `keep`: the one rewrite of a Routine's Note
    /// an AI Task makes, which it may nowhere else.
    pub(crate) fn joining_persons<T>(
        &self,
        gone: &str,
        keep: &str,
        body: impl FnOnce() -> Result<T>,
    ) -> Result<T> {
        let thread = std::thread::current().id();
        self.scopes
            .lock()
            .joining
            .insert(thread, (gone.to_string(), keep.to_string()));
        let _end = JoinEnd(self);
        body()
    }

    /// Whether the thread drafts the Join of `gone` into `keep`, which may
    /// move `routine`, now of `gone`, to `keep` ([`Store::joining_persons`]).
    fn joins_routine(&self, routine: &str, keep: Option<&str>) -> Result<bool> {
        let thread = std::thread::current().id();
        let joining = self.scopes.lock().joining.get(&thread).cloned();
        let Some((gone, kept)) = joining else {
            return Ok(false);
        };
        Ok(keep == Some(kept.as_str())
            && self.current(routine, routine_keys::NOTE)?.as_deref() == Some(gone.as_str()))
    }

    /// The set this thread drafts into, inside [`Store::drafting`].
    pub(crate) fn drafting_into(&self) -> Option<String> {
        let thread = std::thread::current().id();
        self.scopes.lock().drafting.get(&thread).cloned()
    }

    /// An error inside [`Store::drafting`]: what is no entry cannot wait
    /// for Accept, nor be left behind by a Reject.
    pub(crate) fn refuse_while_drafting(&self) -> Result<()> {
        match self.drafting_into() {
            Some(_) => Err(Error::Invalid(
                "an AI Task writes only Pending Changes".into(),
            )),
            None => Ok(()),
        }
    }

    /// Runs `body` with the reads seeing the log alone, without the shown
    /// pending sets: what is kept, not what waits.
    pub fn log_only<T>(&self, body: impl FnOnce() -> T) -> T {
        let thread = std::thread::current().id();
        {
            let mut scopes = self.scopes.lock();
            let slot = scopes.log_only.entry(thread).or_insert(0);
            *slot = slot.saturating_add(1);
        }
        let _end = ScopeEnd {
            store: self,
            drafting: false,
        };
        body()
    }

    /// Whether this thread reads the log alone ([`Store::log_only`]).
    pub(crate) fn reads_log_only(&self) -> bool {
        let thread = std::thread::current().id();
        self.scopes.lock().log_only.contains_key(&thread)
    }

    /// Drafts the change of `field` on `entity` to `value` into the set
    /// `id`, once an AI Task may write it ([`Store::check_ai_draft`]), and
    /// returns it as the reads show it.
    pub(crate) fn draft_entry(
        &self,
        id: &str,
        entity: &str,
        field: &str,
        value: Option<&str>,
        date: Option<DateTime<Utc>>,
    ) -> Result<Entry> {
        self.check_ai_draft(entity, field, value)?;
        self.draft_pending(id, entity, field, value, date)?;
        let set = self
            .pending_set(id)?
            .ok_or_else(|| Error::Invalid(format!("no pending set {id}")))?;
        let drafts: Vec<&PendingDraft> = set.drafts();
        let draft = drafts
            .last()
            .ok_or_else(|| Error::Invalid("the draft is gone".into()))?;
        Ok(draft.as_entry(
            &self.device_id()?,
            &self.author()?,
            (drafts.len() as i64).saturating_neg(),
        ))
    }

    /// Whether an AI Task may write `field` on `entity` as `value`: a
    /// field of [`NOTE_FIELDS`] and the others, a field of
    /// [`CONTEXT_FIELDS`] only as null, an entity's type and links only
    /// when it is made, and only what this Device's role in
    /// the Shared Area allows, as the log has it, as the screens ask
    /// before they write.
    fn check_ai_draft(&self, entity: &str, field: &str, value: Option<&str>) -> Result<()> {
        // What is Hidden from AI does not exist for it (#267): refused as
        // an unknown id, before anything below reads it.
        if self.draft_reaches_hidden(entity, field, value)? {
            return Err(Error::Invalid(format!("not known: {entity}")));
        }
        let refuse = |why: &str| {
            Err(Error::Invalid(format!(
                "not for an AI Task: {field} of {entity}, {why}"
            )))
        };
        let ty = entity.split_once(':').map_or("", |(ty, _)| ty);
        let fields: &[&str] = match ty {
            "note" => &NOTE_FIELDS,
            "section" => &SECTION_FIELDS,
            "routine" => &ROUTINE_FIELDS,
            "area" => &AREA_FIELDS,
            "topic" => &TOPIC_FIELDS,
            line_keys::TYPE_LINE => &LINE_FIELDS,
            frog_keys::TYPE_FROG => &FROG_FIELDS,
            AGENDA_TYPE => &AGENDA_FIELDS,
            HEADS_UPS_TYPE => &HEADS_UPS_FIELDS,
            STAR_TYPE => &STAR_FIELDS,
            _ => &[],
        };
        let context = matches!(ty, "note" | "section") && CONTEXT_FIELDS.contains(&field);
        if context && value.is_some() {
            return refuse("a captured detail it only removes");
        }
        // A Relation to another Note (obf-1237) and the order of a Note's
        // parts (obf-1238), as the screens make them.
        let set_up = match ty {
            "note" => {
                is_tally_field(field)
                    || is_weekday_count(field)
                    || field.starts_with(relation_keys::PREFIX)
                    || field == relation_keys::PARTS_ORDER
            }
            _ => false,
        };
        // The import columns of an Account it sees (obf-1247, ADR 0080);
        // one Hidden from AI was refused above.
        let columns = match import_columns_of(entity, field) {
            Some(note) => AccountNotes::new(self).by_note(note)?.is_some(),
            None => false,
        };
        // The mailbox's setup (obf-1323, ADR 0089), filing into the Area
        // it has; never its password.
        let mailbox = crate::mail::Mail::new(self).ai_may_write(entity, field, value)?;
        if entity == setting_keys::ENTITY && field == crate::mail::keys::MAILBOX && !mailbox {
            return refuse("a mailbox that does not read or files into another Area");
        }
        let setting = is_category_setting(entity, field) || columns || mailbox;
        if !context && !set_up && !setting && !fields.contains(&field) {
            return refuse("a field it never writes");
        }
        // Every category of the person's list stays in it (ADR 0079): a
        // category taken out takes payee rules with it that the AI cannot
        // read.
        if setting && field == category_keys::CATEGORIES {
            let after: Vec<String> = account_categories::list_of(value)
                .into_iter()
                .map(|c| c.value)
                .collect();
            let kept = AccountCategories::new(self).kept_values()?;
            if !kept.iter().all(|v| after.contains(v)) {
                return refuse("a category of the person's it never takes out");
            }
        }
        // A sound of one's own is the person's (obf-1258, ADR 0086): never
        // set nor replaced by an AI Task, and its field is none of
        // ROUTINE_FIELDS.
        if ty == "routine" && field == routine_keys::SOUND {
            if value.is_some_and(|v| !SHIPPED_SOUNDS.contains(&v)) {
                return refuse("a sound that is none of the shipped ones");
            }
            if own_sound_of(self.current(entity, field)?.as_deref()).is_some() {
                return refuse("the user's own sound, which it never replaces");
            }
        }
        let made = self.logged_history(entity)?.is_empty();
        // Deleting an Area or Topic writes its type to null.
        let deletes = field == note_keys::TYPE && value.is_none() && matches!(ty, "area" | "topic");
        // A Join of two Persons moves the other's Routines and Reminders
        // to the kept one (obf-1281, ADR 0087): only inside
        // `join_persons`, from the Person going to the one kept, may a
        // Routine's Note be written again, to a Note whose Area it may
        // manage, as below.
        let moves_routine =
            ty == "routine" && field == routine_keys::NOTE && self.joins_routine(entity, value)?;
        if MADE_ONCE.contains(&field) && !made && !deletes && !moves_routine {
            return refuse("written when it was made");
        }
        if field == note_keys::TYPE && value != Some(ty) && !deletes {
            return refuse("another type");
        }
        // An Account's currency is written once, when it is made
        // (obf-1245, ADR 0078).
        if ty == "note" && field == account_keys::CURRENCY && self.logged(entity, field)?.is_some()
        {
            return refuse("written when the Account was made");
        }
        // Whether an Account is the user's own is the user's to say
        // (obf-1363, ADR 0092): an AI Task writes only not Mine, and only
        // while it makes the Account, one a Person holds, so it neither
        // takes an Account out of Finances nor puts one in.
        if ty == "note"
            && field == account_keys::MINE
            && (value != Some(account_keys::NOT_MINE)
                || parse_list_kind(self.logged(entity, line_keys::KIND)?.as_deref())
                    .map(|(kind, _)| kind)
                    == Some(account_keys::ACCOUNT))
        {
            return refuse("the user says whether an Account is their own");
        }
        let allowed = match ty {
            "note" => {
                (made || self.may_change(entity)?)
                    && match (field, value) {
                        (note_keys::PLACE, Some(place)) => self.may_write_in(place)?,
                        (note_keys::MERGED, Some(into)) => self.may_write_in(into)?,
                        _ => true,
                    }
            }
            "section" => {
                (made || self.may_change(entity)?)
                    && match (field, value) {
                        (note_keys::NOTE, Some(note)) => self.may_write_in(note)?,
                        _ => true,
                    }
            }
            "routine" => {
                (made || self.may_change_routine(entity)?)
                    && match (field, value) {
                        (routine_keys::NOTE, Some(note)) => {
                            self.may_manage(self.area_of(note)?.as_deref())?
                        }
                        _ => true,
                    }
            }
            line_keys::TYPE_LINE => {
                if made {
                    match (field, value) {
                        (line_keys::NOTE, Some(note)) => self.may_write_in(note)?,
                        _ => true,
                    }
                } else {
                    Checklists::new(self).may_edit(entity)?
                }
            }
            frog_keys::TYPE_FROG => {
                (made || self.may_change_routine(entity)?)
                    && match (field, value) {
                        (frog_keys::NOTE, Some(note)) => {
                            self.may_manage(self.area_of(note)?.as_deref())?
                        }
                        _ => true,
                    }
            }
            // The user's own, whatever their role in the list's Area.
            AGENDA_TYPE => {
                let note = entity.split_once(':').map_or("", |(_, note)| note);
                match field {
                    line_keys::AGENDA => Checklists::new(self).may_show_on_agenda(note)?,
                    _ => ShoppingLists::new(self).making(note)?.is_some(),
                }
            }
            // The user's own too (obf-1046): of a Routine it can read,
            // whatever their role in its Area.
            HEADS_UPS_TYPE => {
                let routine = entity.split_once(':').map_or("", |(_, routine)| routine);
                Routines::new(self).by_id(routine)?.is_some()
            }
            // The user's own star (obf-1260), whatever their role: set as
            // the apps offer it, taken off always.
            STAR_TYPE => {
                let starred = entity.split_once(':').map_or("", |(_, id)| id);
                value.is_none() || self.may_star(starred)?
            }
            // The person's own, whatever their role anywhere.
            "settings" => setting,
            "area" => made || self.may_manage(Some(entity))?,
            "topic" => {
                (made || self.may_manage(self.area_of(entity)?.as_deref())?)
                    && match (field, value) {
                        (place_keys::AREA, Some(area)) => self.may_manage(Some(area))?,
                        _ => true,
                    }
            }
            _ => false,
        };
        if !allowed {
            return refuse("not allowed by this Device's role in its Shared Area");
        }
        Ok(())
    }

    /// Whether another Device's edit of `field` on `entity` (its whole
    /// schedule, for a Routine's) came into the log after `mark`, as one
    /// that counts: by sync, while the AI Task waited (obf-1076).
    fn synced_over(&self, entity: &str, field: &str, mark: i64, by: &mut GiveWay) -> Result<bool> {
        let fields = unit_fields(field);
        if !by.histories.contains_key(entity) {
            let history = self.logged_history(entity)?;
            by.histories.insert(entity.to_string(), history);
        }
        let device = self.device_id()?;
        Ok(by.histories.get(entity).is_some_and(|history| {
            history
                .iter()
                .any(|e| e.seq > mark && e.device != device && fields.contains(&e.field))
        }))
    }

    /// The review of the AI Task `id`: every field it changes, by entity
    /// and grouped by kind ([`AiChangeKind`]), with what the log holds now
    /// and what the task wrote last, and whether an edit that came in by
    /// sync since touches it. A field written back to what the log holds
    /// is no change.
    pub fn ai_review(&self, id: &str) -> Result<AiReview> {
        let set = self
            .pending_set(id)?
            .ok_or_else(|| Error::Invalid(format!("no pending set {id}")))?;
        let mut entities: Vec<String> = Vec::new();
        let mut fields: HashMap<String, Vec<String>> = HashMap::new();
        let mut last: HashMap<(String, String), &PendingDraft> = HashMap::new();
        for d in set.drafts() {
            let held = fields.entry(d.entity.clone()).or_insert_with(|| {
                entities.push(d.entity.clone());
                Vec::new()
            });
            if !held.contains(&d.field) {
                held.push(d.field.clone());
            }
            last.insert((d.entity.clone(), d.field.clone()), d);
        }
        let mut groups: BTreeMap<AiChangeKind, Vec<AiReviewItem>> = BTreeMap::new();
        let mut by = GiveWay::default();
        for entity in &entities {
            let ty = entity.split_once(':').map_or("", |(ty, _)| ty);
            let made = self.logged_history(entity)?.is_empty();
            let note = match ty {
                "note" => Some(entity.clone()),
                "section" | "routine" | line_keys::TYPE_LINE | frog_keys::TYPE_FROG => {
                    self.current(entity, note_keys::NOTE)?
                }
                AGENDA_TYPE => entity.split_once(':').map(|(_, note)| note.to_string()),
                // A star on a Note opens it (obf-1260).
                STAR_TYPE => entity
                    .split_once(':')
                    .map(|(_, id)| id.to_string())
                    .filter(|id| id.starts_with("note:")),
                HEADS_UPS_TYPE => match entity.split_once(':') {
                    Some((_, routine)) => self.current(routine, routine_keys::NOTE)?,
                    None => None,
                },
                _ => None,
            };
            let session = ty == "routine" && Sessions::new(self).is_session(entity)?;
            let mut items: Vec<AiReviewItem> = Vec::new();
            for field in fields.get(entity).into_iter().flatten() {
                let Some(d) = last.get(&(entity.clone(), field.clone())) else {
                    continue;
                };
                let before = self.logged(entity, field)?;
                if before == d.value {
                    continue;
                }
                let change = AiFieldChange {
                    field: field.clone(),
                    before,
                    mine_wins: self.gives_way(entity, field, d.mark, &mut by)?,
                    synced: self.synced_over(entity, field, d.mark, &mut by)?,
                    after: d.value.clone(),
                };
                let kind = kind_of(ty, made, session, field, d.value.as_deref());
                match items.iter_mut().find(|i| i.kind == kind) {
                    Some(item) => item.changes.push(change),
                    None => items.push(AiReviewItem {
                        kind,
                        entity: entity.clone(),
                        note: note.clone(),
                        changes: vec![change],
                    }),
                }
            }
            for item in items {
                groups.entry(item.kind).or_default().push(item);
            }
        }
        Ok(AiReview {
            groups: groups.into_iter().collect(),
        })
    }
}

#[cfg(test)]
mod tests;
