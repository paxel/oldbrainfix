//! The AI port on the desktop's screen (#112, ADR 0026): the AI settings
//! card that opens it for one AI Task, for this computer only or for its
//! Docker containers (#167), shows where a client reaches it
//! and copies the client's config, and "Done, review", which shows the
//! review with the port still open (obf-1388);
//! and the review of the AI Task, its changes grouped by kind, each with
//! what the log holds and what the task wrote, accepted or rejected as a
//! whole. Sync goes on meanwhile (obf-1076): the review marks a change
//! another Device's edit, synced in since, touches, and which one Accept
//! keeps.

use egui::{Id, RichText, Ui};
use oldbrainfix_core::account_categories::{
    AccountCategories, AccountCategory, ShownWords, built_in_word, keys as category_keys, list_of,
};
use oldbrainfix_core::account_notes::cards as account_cards;
use oldbrainfix_core::account_notes::ibans as account_ibans;
use oldbrainfix_core::account_notes::keys as account_keys;
use oldbrainfix_core::account_statements::{ImportColumns, keys as statement_keys};
use oldbrainfix_core::ai_port::{Reach, bridged_client_config, claude_code_command, client_config};
use oldbrainfix_core::ai_task::{AiChangeKind, AiFieldChange, AiReviewItem};
use oldbrainfix_core::checklists::{keys as line_keys, parse_list_kind};
use oldbrainfix_core::favourites::keys as star_keys;
use oldbrainfix_core::frogs::keys as frog_keys;
use oldbrainfix_core::highlight::Grammars;
use oldbrainfix_core::logins::keys as login_keys;
use oldbrainfix_core::notes::keys as note_keys;
use oldbrainfix_core::person_notes::keys as person_keys;
use oldbrainfix_core::person_settings::keys as person_setting_keys;
use oldbrainfix_core::places::keys as place_keys;
use oldbrainfix_core::relations::{Relation, keys as relation_keys, read_parts_order};
use oldbrainfix_core::routines::{heads_up_keys, keys as routine_keys};
use oldbrainfix_core::sessions::keys as session_keys;
use oldbrainfix_core::shopping_lists::{Reappear, keys as shopping_keys};
use oldbrainfix_core::tallies::keys as tally_keys;
use oldbrainfix_core::tally_units::{self, UnitSystem};
use oldbrainfix_core::{
    Checklists, DeviceSettings, Importance, ListOnAgenda, Notes, PersonSettings, Places, Routines,
    SessionRule, ShoppingOnAgenda, Store, StoredText, parse_time,
};

use crate::account_view::category_words;
use crate::app::{embossed, list_scroll, row_title, when};
use crate::icons;
use crate::l10n::L10n;
use crate::names::{area_name, topic_name};
use crate::schedule_text::{schedule_text, weekday_long};
use crate::shopping_view::on_agenda_label;
use crate::theme::{self, Tones};

/// What the user asked of the AI port's card or of the review.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum AiAction {
    /// Opens the port, for the AI Task that waits or a new one.
    Open,
    /// Keeps who may connect the next time the port opens.
    Reach(Reach),
    /// Copies what this client needs to reach the port.
    Copy(Client),
    /// Closes the port and shows the review.
    Done,
    /// Shows the review, the port left open under it (obf-1388); a task
    /// that changed nothing ends as at [`AiAction::Done`].
    DoneReview,
    /// Shows the review of the AI Task that waits.
    Review,
    /// Keeps every change of the AI Task.
    Accept,
    /// Asks whether to reject every change of the AI Task, and does.
    AskReject,
    Reject,
    /// Keeps whether the port stays open for the next AI Task after
    /// Accept all or Reject all (obf-1212).
    KeepOpen(bool),
}

/// The clients the card copies a config for.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Client {
    /// Any client that reads `mcpServers` and speaks HTTP.
    Config,
    /// Claude Code's command line.
    ClaudeCode,
    /// Claude Desktop, through `mcp-remote`.
    ClaudeDesktop,
}

/// What `client` needs to reach the port at `url` with `token`.
pub fn client_text(client: Client, url: &str, token: &str) -> String {
    match client {
        Client::Config => client_config(url, token),
        Client::ClaudeCode => claude_code_command(url, token),
        Client::ClaudeDesktop => bridged_client_config(url, token),
    }
}

/// The review of an AI Task as it shows: its groups in order, each item
/// with what it is about and its changes in words.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct ReviewShown {
    /// The AI Task's id.
    pub task: String,
    pub groups: Vec<(AiChangeKind, Vec<ReviewItem>)>,
}

/// One Note, Section, Routine, Area or Topic the AI Task changes: its
/// title as the log holds it, the Note to open for it, and its changes.
#[derive(Debug, Clone, PartialEq)]
pub struct ReviewItem {
    pub entity: String,
    pub title: String,
    pub note: Option<String>,
    pub changes: Vec<ReviewChange>,
}

/// One change in words: what changes, before and after; neither for a
/// deletion. `mine_wins` when the user's own edit came later and stays;
/// `synced` when another Device's later edit came in by sync while the
/// AI Task waited (obf-1076): with `mine_wins` one of the user's own,
/// which stays, without another person's, which Accept writes over.
#[derive(Debug, Clone, PartialEq)]
pub struct ReviewChange {
    pub label: String,
    pub before: Option<String>,
    pub after: Option<String>,
    pub mine_wins: bool,
    pub synced: bool,
    /// A text (a Note's, a Section's, a Transcript): shown as a diff of
    /// its lines (obf-1166), not before and after whole.
    pub diff: bool,
    /// A secret, a Login's password or one-time code (obf-1260): before
    /// and after shown covered until clicked, as in a Note's History.
    pub secret: bool,
}

/// What a group of the review is called.
pub fn kind_label(t: &L10n, kind: AiChangeKind) -> &'static str {
    match kind {
        AiChangeKind::NoteAdded => t.ai_kind_note_added(),
        AiChangeKind::NoteFiled => t.ai_kind_note_filed(),
        AiChangeKind::NoteMerged => t.ai_kind_note_merged(),
        AiChangeKind::NoteTrashed => t.ai_kind_note_trashed(),
        AiChangeKind::NoteRestored => t.ai_kind_note_restored(),
        AiChangeKind::NoteText => t.ai_kind_note_text(),
        AiChangeKind::NoteImportance => t.ai_kind_note_importance(),
        AiChangeKind::Tally => t.ai_kind_tally(),
        AiChangeKind::List => t.ai_kind_list(),
        AiChangeKind::Login => t.ai_kind_login(),
        AiChangeKind::Person => t.ai_kind_person(),
        AiChangeKind::Account => t.ai_kind_account(),
        AiChangeKind::Categories => t.ai_kind_categories(),
        AiChangeKind::Frog => t.ai_kind_frog(),
        AiChangeKind::Routine => t.ai_kind_routine(),
        AiChangeKind::Session => t.ai_kind_session(),
        AiChangeKind::Place => t.ai_kind_place(),
        AiChangeKind::Other => t.ai_kind_other(),
    }
}

/// Reads the review of what the AI port changed in the AI Task `task`
/// ([`Store::port_review`]) in words.
pub fn read_review(store: &Store, t: &L10n, task: &str) -> oldbrainfix_core::Result<ReviewShown> {
    let mut groups = Vec::new();
    // Ask's are judged in its chat (ADR 0095).
    for (kind, items) in store.port_review()?.groups {
        let mut shown = Vec::new();
        for item in items {
            shown.push(review_item(store, t, item)?);
        }
        groups.push((kind, shown));
    }
    Ok(ReviewShown {
        task: task.to_string(),
        groups,
    })
}

pub fn review_item(
    store: &Store,
    t: &L10n,
    item: AiReviewItem,
) -> oldbrainfix_core::Result<ReviewItem> {
    let ty = item.entity.split_once(':').map_or("", |(ty, _)| ty);
    let title = item_title(store, t, &item)?;
    let mut changes = Vec::new();
    // A Routine's schedule shows as one, as the log holds it and as the
    // task leaves it.
    let schedule = |c: &&AiFieldChange| routine_keys::SCHEDULE_FIELDS.contains(&c.field.as_str());
    if ty == routine_keys::TYPE_ROUTINE && item.changes.iter().any(|c| schedule(&c)) {
        let routines = Routines::new(store);
        let before = store.log_only(|| routines.by_id(&item.entity))?;
        let after = routines.by_id(&item.entity)?;
        let text = |r: Option<oldbrainfix_core::Routine>| {
            r.map_or_else(
                || t.conflict_empty().to_string(),
                |r| schedule_text(t, &r.schedule),
            )
        };
        changes.push(ReviewChange {
            label: t.conflict_schedule().to_string(),
            before: Some(text(before)),
            after: Some(text(after)),
            mine_wins: item.changes.iter().filter(schedule).any(|c| c.mine_wins),
            synced: item.changes.iter().filter(schedule).any(|c| c.synced),
            diff: false,
            secret: false,
        });
    }
    // The Import columns of more than one Account (obf-1247) each name
    // theirs.
    let mut accounts = item
        .changes
        .iter()
        .filter_map(|c| import_columns_of(&item.entity, &c.field))
        .collect::<Vec<_>>();
    accounts.sort_unstable();
    accounts.dedup();
    let several_accounts = accounts.len() > 1;
    let names = category_names(store, t, &item)?;
    for change in &item.changes {
        if ty == routine_keys::TYPE_ROUTINE && schedule(&change) {
            continue;
        }
        if let Some(line) = change_line(
            store,
            t,
            (ty, several_accounts, names.as_ref()),
            &item.entity,
            change,
        )? {
            changes.push(line);
        }
    }
    Ok(ReviewItem {
        entity: item.entity,
        title,
        note: item.note,
        changes,
    })
}

/// What an item is about: its Note as the log holds it, or as the task
/// made it; the Area or Topic by its name.
fn item_title(store: &Store, t: &L10n, item: &AiReviewItem) -> oldbrainfix_core::Result<String> {
    if let Some(note) = &item.note {
        return note_title(store, t, note);
    }
    // The Import columns of Accounts (obf-1247) by the Accounts' names.
    let mut accounts = Vec::new();
    for change in &item.changes {
        if let Some(note) = import_columns_of(&item.entity, &change.field) {
            let name = note_title(store, t, note)?;
            if !accounts.contains(&name) {
                accounts.push(name);
            }
        }
    }
    if !accounts.is_empty() {
        return Ok(accounts.join(", "));
    }
    // The person's categories and payee rules (obf-1246).
    if item
        .changes
        .iter()
        .any(|c| category_field(&item.entity, &c.field))
    {
        return Ok(t.settings_categories().to_string());
    }
    // A star on an Area or Topic by its name (obf-1260).
    let place = item
        .entity
        .strip_prefix(star_keys::PREFIX)
        .unwrap_or(&item.entity);
    Ok(place_name(store, t, place)?.unwrap_or_else(|| t.conflict_other().to_string()))
}

/// The Account whose Import columns `field` of `entity` holds, when it
/// is such a field of the person's settings (obf-1247).
fn import_columns_of<'f>(entity: &str, field: &'f str) -> Option<&'f str> {
    field
        .strip_prefix(statement_keys::IMPORT_COLUMNS_PREFIX)
        .filter(|_| entity == person_setting_keys::ENTITY)
}

/// The stored Import columns `value` in words: "Date Buchungstag,
/// Amount Betrag, Payee for money out Name, Payee for money in Name,
/// Text Verwendungszweck · Umsatztyp, Status Status, Bank reference
/// Kundenreferenz", each column picked by its name in the file, the
/// text's in their order (obf-1362), those none left out; "Empty" for
/// none.
fn import_columns_text(t: &L10n, value: Option<&str>) -> String {
    let Some(columns) = ImportColumns::read(value) else {
        return t.conflict_empty().to_string();
    };
    let text = (!columns.text.is_empty()).then(|| columns.text.join(statement_keys::TEXT_JOIN));
    [
        (t.account_date(), Some(columns.date)),
        (t.account_amount(), Some(columns.amount)),
        (t.statement_column_payee_out(), columns.payee_out),
        (t.statement_column_payee_in(), columns.payee_in),
        (t.account_text(), text),
        (t.statement_column_status(), columns.status),
        (t.statement_column_reference(), columns.reference),
    ]
    .into_iter()
    .filter_map(|(label, name)| name.map(|name| format!("{label} {name}")))
    .collect::<Vec<_>>()
    .join(", ")
}

/// Whether `field` of `entity` holds the person's list of categories or
/// a payee rule (obf-1246).
fn category_field(entity: &str, field: &str) -> bool {
    entity == person_setting_keys::ENTITY
        && (field == category_keys::CATEGORIES
            || field.starts_with(category_keys::PAYEE_RULE_PREFIX))
}

/// The person's list of categories that names a category in the review
/// (obf-1246): as the log holds it, and as the task leaves it, which a
/// task that renamed or added one changed; with the app's words for the
/// built-in ones.
struct CategoryNames {
    before: Vec<AccountCategory>,
    after: Vec<AccountCategory>,
    words: ShownWords,
}

/// The [`CategoryNames`] of `item`, when it changes the person's
/// categories or payee rules.
fn category_names(
    store: &Store,
    t: &L10n,
    item: &AiReviewItem,
) -> oldbrainfix_core::Result<Option<CategoryNames>> {
    if !item
        .changes
        .iter()
        .any(|c| category_field(&item.entity, &c.field))
    {
        return Ok(None);
    }
    // Outside the task's drafting, the list as the log holds it.
    let before = AccountCategories::new(store).categories()?;
    let after = item
        .changes
        .iter()
        .find(|c| c.field == category_keys::CATEGORIES)
        .map_or_else(|| before.clone(), |c| list_of(c.after.as_deref()));
    Ok(Some(CategoryNames {
        before,
        after,
        words: category_words(t),
    }))
}

/// The name `list` shows for the category `value`: the one the person
/// gave it, else the app's word for a built-in one, else the value.
fn category_named(list: &[AccountCategory], value: &str, words: &ShownWords) -> String {
    list.iter()
        .find(|c| c.value == value)
        .and_then(|c| c.name.clone())
        .or_else(|| built_in_word(value, words))
        .unwrap_or_else(|| value.to_string())
}

/// The stored list of categories `value` in words: their names shown,
/// in their order; the starter set for none.
fn categories_text(t: &L10n, words: &ShownWords, value: Option<&str>) -> String {
    let list = list_of(value);
    if list.is_empty() {
        return t.conflict_empty().to_string();
    }
    list.iter()
        .map(|c| category_named(&list, &c.value, words))
        .collect::<Vec<_>>()
        .join(", ")
}

/// The payee rule of `payee` holding the category `value`, named by
/// `list`, in words: "Payee rewe, Category Food"; "Empty" for none.
fn payee_rule_text(
    t: &L10n,
    (list, words): (&[AccountCategory], &ShownWords),
    payee: &str,
    value: Option<&str>,
) -> String {
    match value.filter(|v| !v.trim().is_empty() && !v.contains(['\n', '\r'])) {
        Some(value) => format!(
            "{} {payee}, {} {}",
            t.account_payee(),
            t.account_category(),
            category_named(list, value, words)
        ),
        None => t.conflict_empty().to_string(),
    }
}

/// The Note `id` titled as the log holds it, or as the task made it.
fn note_title(store: &Store, t: &L10n, id: &str) -> oldbrainfix_core::Result<String> {
    let notes = Notes::new(store);
    let note = match store.log_only(|| notes.by_id(id))? {
        Some(note) => Some(note),
        None => notes.by_id(id)?,
    };
    Ok(row_title(t, note.as_ref()))
}

/// The name of the Area or Topic `id`, as it shows now or, when the task
/// deleted it, as the log holds it.
fn place_name(store: &Store, t: &L10n, id: &str) -> oldbrainfix_core::Result<Option<String>> {
    let places = Places::new(store);
    let named = |places: &Places| -> oldbrainfix_core::Result<Option<String>> {
        if let Some(area) = places.area_by_id(id)? {
            return Ok(Some(area_name(t, &area)));
        }
        Ok(places.topic_by_id(id)?.map(|topic| topic_name(t, &topic)))
    };
    match named(&places)? {
        Some(name) => Ok(Some(name)),
        None => store.log_only(|| named(&places)),
    }
}

/// One changed field of `entity` of the type `ty` in words; `None` for
/// one that says nothing the group or the item's title does not, as the
/// type of a thing the task made. With `several_accounts`, the item holds
/// the Import columns of more than one Account; `names`, when it changes
/// the person's categories or payee rules, names a category.
fn change_line(
    store: &Store,
    t: &L10n,
    (ty, several_accounts, names): (&str, bool, Option<&CategoryNames>),
    entity: &str,
    change: &AiFieldChange,
) -> oldbrainfix_core::Result<Option<ReviewChange>> {
    let field = change.field.as_str();
    let only = |label: &str| {
        Some(ReviewChange {
            label: label.to_string(),
            before: None,
            after: None,
            mine_wins: change.mine_wins,
            synced: change.synced,
            diff: false,
            secret: false,
        })
    };
    let words = |label: String, text: &dyn Fn(Option<&str>) -> String| {
        Some(ReviewChange {
            label,
            before: Some(text(change.before.as_deref())),
            after: Some(text(change.after.as_deref())),
            mine_wins: change.mine_wins,
            synced: change.synced,
            diff: false,
            secret: false,
        })
    };
    if ty == note_keys::TYPE_NOTE
        && let Some((id, part)) = field
            .strip_prefix(tally_keys::FIELD_PREFIX)
            .and_then(|rest| rest.rsplit_once(':'))
    {
        return tally_change(store, t, entity, id, part, change);
    }
    // The order of a Note's parts (obf-1238), one title a line.
    if ty == note_keys::TYPE_NOTE && field == relation_keys::PARTS_ORDER {
        let text = |value: Option<&str>| -> oldbrainfix_core::Result<String> {
            let ids = read_parts_order(value);
            if ids.is_empty() {
                return Ok(t.conflict_empty().to_string());
            }
            let titles = ids
                .iter()
                .map(|id| note_title(store, t, id))
                .collect::<oldbrainfix_core::Result<Vec<_>>>()?;
            Ok(titles.join("\n"))
        };
        return Ok(Some(ReviewChange {
            label: t.desk_parts_order().to_string(),
            before: Some(text(change.before.as_deref())?),
            after: Some(text(change.after.as_deref())?),
            mine_wins: change.mine_wins,
            synced: change.synced,
            diff: false,
            secret: false,
        }));
    }
    // A Relation the Note holds (obf-1237), worded from it, with the
    // other Note's title and its note; none where it was removed.
    if ty == note_keys::TYPE_NOTE
        && let Some(id) = field.strip_prefix(relation_keys::PREFIX)
    {
        let text = |value: Option<&str>| -> oldbrainfix_core::Result<String> {
            let Some(relation) = Relation::read(entity, id, value) else {
                return Ok(t.conflict_empty().to_string());
            };
            let line = format!(
                "{}: {}",
                crate::relations_view::wording(t, &relation.kind, true),
                note_title(store, t, &relation.target)?
            );
            Ok(match relation.note.trim() {
                "" => line,
                note => format!("{line}\n{note}"),
            })
        };
        return Ok(Some(ReviewChange {
            label: t.desk_relation().to_string(),
            before: Some(text(change.before.as_deref())?),
            after: Some(text(change.after.as_deref())?),
            mine_wins: change.mine_wins,
            synced: change.synced,
            diff: false,
            secret: false,
        }));
    }
    // An Account's Import columns (obf-1247), in words; the item is
    // titled with the Account, the line too where the task set those of
    // more than one.
    if let Some(note) = import_columns_of(entity, field) {
        let label = match several_accounts {
            true => format!(
                "{} · {}",
                t.statement_columns_title(),
                note_title(store, t, note)?
            ),
            false => t.statement_columns_title().to_string(),
        };
        return Ok(words(label, &|v| import_columns_text(t, v)));
    }
    // The person's list of categories and their payee rules (obf-1246),
    // each category by the name shown.
    if let Some(names) = names.filter(|_| category_field(entity, field)) {
        if field == category_keys::CATEGORIES {
            return Ok(words(t.settings_categories().to_string(), &|v| {
                categories_text(t, &names.words, v)
            }));
        }
        let payee = field
            .strip_prefix(category_keys::PAYEE_RULE_PREFIX)
            .unwrap_or(field);
        let text = |list: &[AccountCategory], v: Option<&str>| {
            payee_rule_text(t, (list, &names.words), payee, v)
        };
        return Ok(Some(ReviewChange {
            label: t.payee_rules_heading().to_string(),
            before: Some(text(&names.before, change.before.as_deref())),
            after: Some(text(&names.after, change.after.as_deref())),
            mine_wins: change.mine_wins,
            synced: change.synced,
            diff: false,
            secret: false,
        }));
    }
    match (ty, field) {
        // A Code text's language (obf-1036) by its grammar's name; one not
        // known here as stored.
        (note_keys::TYPE_NOTE, note_keys::LANGUAGE) => {
            let grammars = PersonSettings::new(store).grammars()?;
            return Ok(words(t.code_language().to_string(), &|v| {
                language_text(t, &grammars, v)
            }));
        }
        (note_keys::TYPE_NOTE, line_keys::KIND) => {
            return Ok(words(t.ai_field_kind().to_string(), &|v| {
                list_text(t, v).to_string()
            }));
        }
        // A Login's values (obf-1260), each by its name; the password
        // and the one-time code covered, as in a Note's History.
        (note_keys::TYPE_NOTE, login_keys::USERNAME) => {
            return Ok(words(t.desk_login_username().to_string(), &|v| {
                v.unwrap_or(t.desk_login_none()).to_string()
            }));
        }
        (note_keys::TYPE_NOTE, login_keys::ADDRESSES) => {
            return Ok(words(t.desk_login_addresses().to_string(), &|v| match v {
                Some(v) => oldbrainfix_core::logins::addresses_of(Some(v)).join(", "),
                None => t.desk_login_none().to_string(),
            }));
        }
        (note_keys::TYPE_NOTE, login_keys::PASSWORD | login_keys::ONE_TIME_CODE) => {
            let label = match field {
                login_keys::PASSWORD => t.desk_login_password(),
                _ => t.desk_login_one_time_code(),
            };
            return Ok(Some(ReviewChange {
                label: label.to_string(),
                before: change.before.clone(),
                after: change.after.clone(),
                mine_wins: change.mine_wins,
                synced: change.synced,
                diff: false,
                secret: true,
            }));
        }
        // A Person's values (obf-1241), each by its name, its lists one
        // a line.
        (note_keys::TYPE_NOTE, field) if person_keys::ALL.contains(&field) => {
            let label = crate::person_note_view::field_label(t, field);
            return Ok(words(label.to_string(), &|v| {
                crate::person_note_view::field_text(t, field, v)
            }));
        }
        // An Account's currency (obf-1245), written as it is made.
        (note_keys::TYPE_NOTE, account_keys::CURRENCY) => {
            return Ok(words(t.account_currency().to_string(), &|v| {
                v.unwrap_or(t.conflict_empty()).to_string()
            }));
        }
        // An Account's bank details (obf-1363): the IBAN in groups of
        // four, the BIC and the holder as kept.
        (note_keys::TYPE_NOTE, account_keys::IBAN) => {
            return Ok(words(t.bank_account_iban().to_string(), &|v| match v {
                Some(v) => account_ibans::grouped(v),
                None => t.conflict_empty().to_string(),
            }));
        }
        (note_keys::TYPE_NOTE, account_keys::BIC | account_keys::HOLDER) => {
            let label = match field {
                account_keys::BIC => t.bank_account_bic(),
                _ => t.bank_account_holder(),
            };
            return Ok(words(label.to_string(), &|v| {
                v.unwrap_or(t.conflict_empty()).to_string()
            }));
        }
        // A payment card (obf-1379, ADR 0093), which no AI writes but a
        // sync may bring meanwhile: its number masked to its last four
        // digits and its code as dots, never shown; its expiry `MM/YY`.
        (note_keys::TYPE_NOTE, account_keys::CARD_NUMBER) => {
            return Ok(words(t.card_number().to_string(), &|v| match v {
                Some(v) => account_cards::masked(v),
                None => t.conflict_empty().to_string(),
            }));
        }
        (note_keys::TYPE_NOTE, account_keys::CARD_CODE) => {
            return Ok(words(t.card_code().to_string(), &|v| match v {
                Some(_) => account_cards::DOTS.to_string(),
                None => t.conflict_empty().to_string(),
            }));
        }
        (note_keys::TYPE_NOTE, account_keys::CARD_EXPIRY) => {
            return Ok(words(t.card_expiry().to_string(), &|v| match v {
                Some(v) => account_cards::shown_expiry(v),
                None => t.conflict_empty().to_string(),
            }));
        }
        (note_keys::TYPE_NOTE, account_keys::CARD_NAME) => {
            return Ok(words(t.card_name_on_card().to_string(), &|v| {
                v.unwrap_or(t.conflict_empty()).to_string()
            }));
        }
        // Mine (obf-1363): only "false" marks one that is not.
        (note_keys::TYPE_NOTE, account_keys::MINE) => {
            return Ok(words(t.account_mine().to_string(), &|v| {
                match v {
                    Some(account_keys::NOT_MINE) => t.setting_off(),
                    _ => t.setting_on(),
                }
                .to_string()
            }));
        }
        // The user's own star (obf-1260), on the entity `star:<id>`.
        (_, star_keys::STARRED) if entity.starts_with(star_keys::PREFIX) => {
            return Ok(words(t.favourite().to_string(), &|v| {
                match v {
                    Some(star_keys::ON) => t.setting_on(),
                    _ => t.setting_off(),
                }
                .to_string()
            }));
        }
        (line_keys::TYPE_LINE | frog_keys::TYPE_FROG, line_keys::NOTE | line_keys::MADE) => {
            // The item is titled with its Note.
            return Ok(None);
        }
        (line_keys::TYPE_LINE, line_keys::TEXT) => {
            let text = |v: Option<&str>| match v {
                Some(v) => StoredText::read(Some(v)).text,
                None => t.conflict_empty().to_string(),
            };
            return Ok(words(t.ai_field_line().to_string(), &text));
        }
        (line_keys::TYPE_LINE, line_keys::ORDER) => {
            let place = |store: &Store| line_place(store, entity);
            let before = store.log_only(|| place(store))?;
            let Some(after) = place(store)? else {
                return Ok(None);
            };
            return Ok(Some(ReviewChange {
                label: t.ai_field_line_order().to_string(),
                before: Some(
                    before.map_or_else(|| t.conflict_empty().to_string(), |n| n.to_string()),
                ),
                after: Some(after.to_string()),
                mine_wins: change.mine_wins,
                synced: change.synced,
                diff: false,
                secret: false,
            }));
        }
        (line_keys::TYPE_LINE, line_keys::INDENT) => {
            return Ok(words(t.ai_field_line_group().to_string(), &|v| {
                match v {
                    Some(_) => t.checklist_indent(),
                    None => t.checklist_outdent(),
                }
                .to_string()
            }));
        }
        (line_keys::TYPE_LINE, shopping_keys::REAPPEAR) => {
            return Ok(words(t.shopping_reappear().to_string(), &|v| {
                reappear_text(t, v)
            }));
        }
        // The user's own choice of how a Shopping List shows on their
        // Agenda (#186), on the entity `agenda:<note id>`.
        (agenda, shopping_keys::AGENDA)
            if line_keys::AGENDA_PREFIX.strip_suffix(':') == Some(agenda) =>
        {
            // None chosen yet: as this Device showed Shopping Lists.
            let standard =
                ShoppingOnAgenda::from_device(DeviceSettings::new(store).shopping_agenda()?);
            return Ok(words(t.checklist_show_on_agenda().to_string(), &|v| {
                let shows = match v {
                    Some(code) => ShoppingOnAgenda::parse(code).unwrap_or(ShoppingOnAgenda::Count),
                    None => standard,
                };
                on_agenda_label(t, shows).to_string()
            }));
        }
        // How a Checklist shows on the user's own Agenda (#219), on the
        // same entity: none chosen or a value no app writes is every open
        // Line.
        (agenda, line_keys::AGENDA)
            if line_keys::AGENDA_PREFIX.strip_suffix(':') == Some(agenda) =>
        {
            return Ok(words(t.checklist_show_on_agenda().to_string(), &|v| {
                let shows = match v {
                    Some(line_keys::AGENDA_OFF) => ListOnAgenda::Off,
                    Some(code) if code == ListOnAgenda::Count.code() => ListOnAgenda::Count,
                    _ => ListOnAgenda::Lines,
                };
                on_agenda_label(t, shows).to_string()
            }));
        }
        (line_keys::TYPE_LINE, line_keys::TRASHED) if change.after.is_some() => {
            return Ok(only(t.ai_deleted()));
        }
        (frog_keys::TYPE_FROG, frog_keys::TRASHED) if change.after.is_some() => {
            return Ok(only(t.checklist_to_plain()));
        }
        // The setup of a Session, on its Note (ADR 0039).
        (routine_keys::TYPE_ROUTINE | note_keys::TYPE_NOTE, session_keys::POOL) => {
            let pool = |v: Option<&str>| -> oldbrainfix_core::Result<String> {
                let mut names = Vec::new();
                for id in v.unwrap_or_default().split(',').filter(|id| !id.is_empty()) {
                    names.push(note_title(store, t, id)?);
                }
                Ok(match names.is_empty() {
                    true => t.conflict_empty().to_string(),
                    false => names.join(", "),
                })
            };
            return Ok(Some(ReviewChange {
                label: t.session_pool().to_string(),
                before: Some(pool(change.before.as_deref())?),
                after: Some(pool(change.after.as_deref())?),
                mine_wins: change.mine_wins,
                synced: change.synced,
                diff: false,
                secret: false,
            }));
        }
        (routine_keys::TYPE_ROUTINE | note_keys::TYPE_NOTE, session_keys::RULE) => {
            return Ok(words(t.session_rule().to_string(), &|v| {
                match v.and_then(SessionRule::parse) {
                    Some(SessionRule::Random) => t.session_rule_random(),
                    Some(SessionRule::Least) => t.session_rule_least(),
                    Some(SessionRule::Rolling) | None => t.session_rule_rolling(),
                }
                .to_string()
            }));
        }
        (note_keys::TYPE_NOTE, tally_keys::BAR) => {
            return Ok(words(t.tally_period().to_string(), &|v| {
                let bar = v
                    .and_then(oldbrainfix_core::TallyPeriod::parse)
                    .unwrap_or(oldbrainfix_core::TallyPeriod::Day);
                crate::tally_view::period_label(t, bar).to_string()
            }));
        }
        (note_keys::TYPE_NOTE, tally_keys::SETS) => {
            return Ok(words(t.tally_counts_in_sets().to_string(), &|v| {
                match v {
                    Some("true") => t.setting_on(),
                    _ => t.setting_off(),
                }
                .to_string()
            }));
        }
        (note_keys::TYPE_NOTE, tally_keys::SET_COUNT) => {
            return Ok(words(t.tally_sets().to_string(), &|v| {
                v.unwrap_or("1").to_string()
            }));
        }
        (routine_keys::TYPE_ROUTINE | note_keys::TYPE_NOTE, session_keys::COUNT) => {
            return Ok(words(t.session_count().to_string(), &|v| {
                v.unwrap_or("1").to_string()
            }));
        }
        _ => {}
    }
    if (ty == routine_keys::TYPE_ROUTINE || ty == note_keys::TYPE_NOTE)
        && let Some(weekday) = (1..=7).find(|d| field == session_keys::count_on(*d))
    {
        let label = t.ai_session_weekday_count(weekday_long(t, weekday));
        return Ok(words(label, &|v| {
            v.map_or_else(
                || t.session_weekday_count_hint().to_string(),
                str::to_string,
            )
        }));
    }
    if field == note_keys::TYPE {
        // Deleted: an Area or Topic the task deleted.
        return Ok(
            (change.before.is_some() && change.after.is_none()).then(|| ReviewChange {
                label: t.ai_deleted().to_string(),
                before: None,
                after: None,
                mine_wins: change.mine_wins,
                synced: change.synced,
                diff: false,
                secret: false,
            }),
        );
    }
    let label = match (ty, field) {
        (note_keys::TYPE_NOTE, note_keys::TEXT) => t.conflict_note_text(),
        (note_keys::TYPE_SECTION, note_keys::TEXT) => t.conflict_section_text(),
        (note_keys::TYPE_NOTE, note_keys::PLACE) => t.ai_field_place(),
        (note_keys::TYPE_NOTE, note_keys::IMPORTANCE) => t.importance(),
        (note_keys::TYPE_NOTE, note_keys::MERGED) => t.ai_field_merged(),
        (note_keys::TYPE_NOTE, note_keys::NUDGE) => t.ai_field_nudge(),
        (_, note_keys::CAPTURED) => t.captured_heading(),
        (_, note_keys::TRASHED) => t.trash_title(),
        (_, routine_keys::NOTE) => t.note_title(),
        (routine_keys::TYPE_ROUTINE, routine_keys::RENAG) => t.renag_heading(),
        (routine_keys::TYPE_ROUTINE, routine_keys::ESCALATION) => t.escalation_heading(),
        // The shipped sound of its Ring (obf-1256).
        (routine_keys::TYPE_ROUTINE, routine_keys::SOUND) => t.ring_sound(),
        // The birthday a Person's Routine follows (obf-1243).
        (routine_keys::TYPE_ROUTINE, routine_keys::BIRTHDAY) => t.desk_person_birthday(),
        // The user's own Heads-ups of a Routine (obf-1046), on the entity
        // `headsups:<routine id>`, as stored: minutes joined by commas.
        (_, heads_up_keys::HEADS_UPS) => t.ai_field_heads_ups(),
        (place_keys::TYPE_AREA, place_keys::NAME) => t.conflict_area_name(),
        (place_keys::TYPE_TOPIC, place_keys::NAME) => t.conflict_topic_name(),
        (place_keys::TYPE_AREA, place_keys::COLOUR) => t.colour_heading(),
        (place_keys::TYPE_AREA | place_keys::TYPE_TOPIC, place_keys::ICON) => t.icon_heading(),
        (place_keys::TYPE_TOPIC, place_keys::AREA) => t.ai_field_area(),
        _ => t.conflict_other(),
    };
    // A Note's or Section's text, or a Transcript, as a diff (obf-1166).
    let diff = matches!(
        (ty, field),
        (
            note_keys::TYPE_NOTE | note_keys::TYPE_SECTION,
            note_keys::TEXT
        )
    ) || field.starts_with(note_keys::TRANSCRIPT_PREFIX);
    Ok(Some(ReviewChange {
        label: label.to_string(),
        before: Some(value_text(store, t, ty, field, change.before.as_deref())?),
        after: Some(value_text(store, t, ty, field, change.after.as_deref())?),
        mine_wins: change.mine_wins,
        synced: change.synced,
        diff,
        secret: false,
    }))
}

/// A stored value of `field` in words: a text as its source text, a
/// place or a Note by its name, an Importance translated, a time in the
/// app's format; anything else as stored.
fn value_text(
    store: &Store,
    t: &L10n,
    ty: &str,
    field: &str,
    value: Option<&str>,
) -> oldbrainfix_core::Result<String> {
    let Some(value) = value else {
        return Ok(match field {
            note_keys::TRASHED => t.ai_not_in_trash(),
            note_keys::PLACE if ty == note_keys::TYPE_NOTE => t.unsorted(),
            note_keys::IMPORTANCE => t.importance_normal(),
            routine_keys::SOUND if ty == routine_keys::TYPE_ROUTINE => t.ring_device_sound(),
            _ => t.conflict_empty(),
        }
        .to_string());
    };
    Ok(match (ty, field) {
        (_, note_keys::TEXT) => {
            let text = StoredText::read(Some(value)).text;
            if text.is_empty() {
                t.conflict_empty().to_string()
            } else {
                text
            }
        }
        (_, note_keys::TRASHED) => t.ai_in_trash().to_string(),
        (note_keys::TYPE_NOTE, note_keys::IMPORTANCE) => match Importance::from_name(Some(value)) {
            Importance::Unimportant => t.importance_unimportant(),
            Importance::Normal => t.importance_normal(),
            Importance::Important => t.importance_important(),
        }
        .to_string(),
        (note_keys::TYPE_NOTE, note_keys::PLACE) | (place_keys::TYPE_TOPIC, place_keys::AREA) => {
            place_name(store, t, value)?.unwrap_or_else(|| t.conflict_empty().to_string())
        }
        (note_keys::TYPE_NOTE, note_keys::MERGED) | (_, routine_keys::NOTE) => {
            note_title(store, t, value)?
        }
        // By the names the picker gives them (obf-1424, obf-1425); an emoji
        // is its own.
        (place_keys::TYPE_AREA | place_keys::TYPE_TOPIC, place_keys::ICON)
            if crate::icons::area_icon(Some(value)).is_some() =>
        {
            t.icon_name(value).to_string()
        }
        (place_keys::TYPE_AREA, place_keys::COLOUR)
            if crate::theme::AREA_PALETTE.contains(&value) =>
        {
            t.area_colour_name(&format!("c{value}")).to_string()
        }
        (routine_keys::TYPE_ROUTINE, routine_keys::BIRTHDAY) => {
            crate::person_note_view::field_text(t, person_keys::BIRTHDAY, Some(value))
        }
        (routine_keys::TYPE_ROUTINE, routine_keys::RENAG) => match value.parse::<i64>() {
            Ok(minutes) => t.renag_minutes(minutes),
            Err(_) => value.to_string(),
        },
        (routine_keys::TYPE_ROUTINE, routine_keys::SOUND) => {
            crate::routine_editor::sound_name(t, value).to_string()
        }
        _ => match parse_time(value) {
            Ok(at) => when(t, at),
            Err(_) => value.to_string(),
        },
    })
}

/// A Code text's language `scope` in words (obf-1036): its grammar's
/// name among the person's `grammars` (obf-1037), "No language" for
/// none, and one not known here as stored.
fn language_text(t: &L10n, grammars: &Grammars, scope: Option<&str>) -> String {
    match scope.filter(|s| !s.is_empty()) {
        None => t.code_language_none().to_string(),
        Some(scope) => grammars
            .by_scope(Some(scope))
            .map_or_else(|| scope.to_string(), |g| g.name.clone()),
    }
}

/// What a Note is by its `kind`: a Checklist, a Shopping List, a Login,
/// a Person (obf-1241), an Account (obf-1245) or a plain Note.
fn list_text(t: &L10n, kind: Option<&str>) -> &'static str {
    match parse_list_kind(kind).map(|(list, _)| list) {
        Some(line_keys::CHECKLIST) => t.checklist_heading(),
        Some(shopping_keys::SHOPPING) => t.shopping_heading(),
        Some(login_keys::LOGIN) => t.kind_login(),
        Some(person_keys::PERSON) => t.kind_person(),
        Some(account_keys::ACCOUNT) => t.kind_account(),
        _ => t.ai_plain_note(),
    }
}

/// A Shopping List's reappear time in words.
fn reappear_text(t: &L10n, code: Option<&str>) -> String {
    crate::shopping_view::reappear_label(t, Reappear::read(code))
}

/// Where the Line `line` stands in its Checklist, from 1; `None` when it
/// is in none.
fn line_place(store: &Store, line: &str) -> oldbrainfix_core::Result<Option<usize>> {
    let Some(note) = store.current(line, line_keys::NOTE)? else {
        return Ok(None);
    };
    Ok(Checklists::new(store)
        .by_note(&note)?
        .and_then(|list| list.lines.iter().position(|l| l.id == line))
        .map(|i| i.saturating_add(1)))
}

/// One changed part `part` of the field `id` of the Tally of `note` in
/// words: the field by its name, a target in its unit, a rule
/// translated; hiding and showing it again without before and after.
fn tally_change(
    store: &Store,
    t: &L10n,
    note: &str,
    id: &str,
    part: &str,
    change: &AiFieldChange,
) -> oldbrainfix_core::Result<Option<ReviewChange>> {
    let held = |key: &str| -> oldbrainfix_core::Result<Option<String>> {
        let field = tally_keys::field(id, key);
        Ok(match store.current(note, &field)? {
            Some(value) => Some(value),
            None => store.log_only(|| store.current(note, &field))?,
        })
    };
    let name = held(tally_keys::NAME)?.unwrap_or_default();
    let unit = held(tally_keys::UNIT)?.unwrap_or_default();
    let label = |part: &str| t.ai_tally_field(&name, part);
    let shown = |label: String| ReviewChange {
        label,
        before: None,
        after: None,
        mine_wins: change.mine_wins,
        synced: change.synced,
        diff: false,
        secret: false,
    };
    let text = |value: Option<&str>| -> String {
        match (part, value) {
            (tally_keys::UNIT, None | Some("")) => t.tally_no_unit().to_string(),
            (tally_keys::TARGET, None) => t.tally_no_target().to_string(),
            (tally_keys::TARGET, Some(v)) => match tally_units::decode_number(Some(v)) {
                Some(base) => {
                    let value = tally_units::from_base(base, &unit, UnitSystem::Metric);
                    format!("{value} {unit}").trim().to_string()
                }
                None => v.to_string(),
            },
            (tally_keys::RULE, Some("max")) => t.tally_rule_max().to_string(),
            (tally_keys::KIND, Some(tally_keys::KIND_CHECK)) => {
                t.tally_field_kind_check().to_string()
            }
            (tally_keys::KIND, _) => t.tally_field_kind_number().to_string(),
            (tally_keys::RULE, _) => t.tally_rule_sum().to_string(),
            (_, Some(v)) => v.to_string(),
            (_, None) => t.conflict_empty().to_string(),
        }
    };
    let part_label = match part {
        tally_keys::NAME => t.tally_field_name(),
        tally_keys::UNIT => t.tally_unit(),
        tally_keys::TARGET => t.tally_target_badge(),
        tally_keys::RULE => t.tally_rule(),
        tally_keys::KIND => t.tally_field_kind(),
        tally_keys::HIDDEN => {
            return Ok(Some(shown(match change.after {
                Some(_) => label(t.tally_field_hidden()),
                None => label(t.tally_show_field()),
            })));
        }
        _ => t.conflict_other(),
    };
    Ok(Some(ReviewChange {
        label: label(part_label),
        before: Some(text(change.before.as_deref())),
        after: Some(text(change.after.as_deref())),
        mine_wins: change.mine_wins,
        synced: change.synced,
        diff: false,
        secret: false,
    }))
}

/// What the AI port's card shows.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct PortShown<'a> {
    /// Whether the AI settings opened at the card, by the port's
    /// announcement (#279, #335).
    pub at: bool,
    /// Where a client reaches the port while it is open.
    pub url: Option<&'a str>,
    /// Whether an AI Task waits for its review.
    pub waiting: bool,
    /// The client whose text was copied last.
    pub copied: Option<Client>,
    /// Who may connect the next time the port opens.
    pub reach: Reach,
    /// Whether the Docker choice found no Docker bridge, so the port
    /// cannot open.
    pub no_bridge: bool,
}

/// The AI port's card in the AI settings (#335): closed, who may
/// connect, "Open the AI port", and the review when an AI Task waits for
/// one; open, the address, the three ways to copy what a client needs,
/// the copied one marked, and "Done, review".
pub fn port_card(ui: &mut Ui, t: &L10n, tones: Tones, shown: PortShown<'_>) -> Option<AiAction> {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let mut asked = None;
    embossed(ui, tones, false, None, |ui| {
        let title = ui.label(RichText::new(t.ai_port_title()).strong());
        if shown.at {
            title.scroll_to_me_animation(
                Some(egui::Align::TOP),
                egui::style::ScrollAnimation::none(),
            );
        }
        ui.label(RichText::new(t.ai_port_intro()).small().color(weak));
        let Some(url) = shown.url else {
            if shown.waiting {
                ui.label(RichText::new(t.ai_task_waiting()).color(text));
                if crate::alt_keys::button(ui, icons::SHOW_SECRET, t.ai_review_open(), text)
                    .clicked()
                {
                    asked = Some(AiAction::Review);
                }
            }
            ui.label(RichText::new(t.ai_reach_heading()).color(text));
            for (reach, label) in [
                (Reach::Local, t.ai_reach_local()),
                (Reach::Docker, t.ai_reach_docker()),
            ] {
                let on = shown.reach == reach;
                if crate::alt_keys::radio(ui, on, label, text).clicked() && !on {
                    asked = Some(AiAction::Reach(reach));
                }
            }
            if shown.reach == Reach::Docker {
                ui.label(
                    RichText::new(t.ai_reach_docker_detail())
                        .small()
                        .color(weak),
                );
            }
            if shown.no_bridge {
                let error = ui.visuals().error_fg_color;
                ui.label(RichText::new(t.ai_reach_no_bridge()).color(error));
            }
            let open = egui::Button::new(RichText::new(t.ai_port_open()).color(text));
            let words = t.ai_port_open();
            if crate::alt_keys::add_enabled(
                ui,
                !shown.no_bridge,
                open,
                icons::LOCK_OPEN,
                words,
                text,
            )
            .clicked()
            {
                asked = Some(AiAction::Open);
            }
            return;
        };
        ui.label(RichText::new(t.ai_port_address(url)).color(text));
        for (client, label, detail) in [
            (
                Client::Config,
                t.ai_port_copy_config(),
                t.ai_port_config_detail(),
            ),
            (Client::ClaudeCode, t.ai_port_copy_claude_code(), ""),
            (
                Client::ClaudeDesktop,
                t.ai_port_copy_claude_desktop(),
                t.ai_port_bridged_detail(),
            ),
        ] {
            if crate::alt_keys::button(ui, icons::COPY, label, text).clicked() {
                asked = Some(AiAction::Copy(client));
            }
            if !detail.is_empty() {
                ui.label(RichText::new(detail).small().color(weak));
            }
            if shown.copied == Some(client) {
                ui.label(RichText::new(t.ai_port_copied()).small().color(weak));
            }
        }
        if theme::primary(ui, true, icons::CHECK, t.ai_port_done()).clicked() {
            asked = Some(AiAction::DoneReview);
        }
    });
    asked
}

/// The review page: what it is, Accept all and Reject all, then a section
/// per kind of change, each item a card naming what it is about with its
/// changes, before and after, the user's own later edits marked as
/// staying. A click on an item with a Note opens that Note in the Note dialog,
/// as the task leaves it. With no change yet it says so (obf-1077).
/// While the port is `open`, "Close the port" stands beside Accept all
/// and Reject all, which close it first (obf-1168), and so does "Keep
/// the port open for the next task", ticked as `keeps_open`: then they
/// end the task and the next one starts on the open port (obf-1212).
/// Whether a Note was asked for, by its id.
pub fn review_page(
    ui: &mut Ui,
    t: &L10n,
    tones: Tones,
    shown: &ReviewShown,
    open: bool,
    keeps_open: bool,
    asked: &mut Option<AiAction>,
) -> Option<String> {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    ui.heading(RichText::new(t.ai_review_title()).color(text));
    if shown.groups.is_empty() {
        ui.label(RichText::new(t.ai_review_no_changes()).color(weak));
    } else {
        ui.label(RichText::new(t.ai_review_intro()).color(weak));
    }
    ui.add_space(4.0);
    ui.horizontal(|ui| {
        if !shown.groups.is_empty() {
            if theme::primary(ui, true, icons::CHECK, t.ai_accept_all()).clicked() {
                *asked = Some(AiAction::Accept);
            }
            if theme::destructive(ui, true, icons::CLOSE, t.ai_reject_all()).clicked() {
                *asked = Some(AiAction::AskReject);
            }
            // Only an open port can stay open (obf-1212).
            let mut keep = keeps_open;
            if open
                && theme::checkbox(ui, &mut keep, RichText::new(t.ai_keep_open()).color(text))
                    .changed()
            {
                *asked = Some(AiAction::KeepOpen(keep));
            }
        }
        let text = ui.visuals().text_color();
        if open && crate::alt_keys::button(ui, icons::CLOSE, t.ai_port_close(), text).clicked() {
            *asked = Some(AiAction::Done);
        }
    });
    ui.add_space(8.0);
    let mut open = None;
    list_scroll(ui, "ai review", |ui| {
        ui.spacing_mut().item_spacing.y = 12.0;
        for (kind, items) in &shown.groups {
            ui.add_space(4.0);
            ui.label(RichText::new(kind_label(t, *kind)).strong());
            for item in items {
                let content = |ui: &mut Ui| {
                    ui.label(RichText::new(&item.title).strong());
                    if besides(ui, t, *kind, item) {
                        return;
                    }
                    for change in &item.changes {
                        change_rows(ui, t, &item.entity, change);
                    }
                };
                match &item.note {
                    Some(note) => {
                        let id = Id::unique(("ai review", *kind, &item.entity));
                        // The card senses its click under its rows, so a
                        // covered secret on it takes its own (obf-1260).
                        let card = ui
                            .scope_builder(
                                egui::UiBuilder::new()
                                    .scope_id(id)
                                    .sense(egui::Sense::click()),
                                |ui| embossed(ui, tones, false, None, content),
                            )
                            .response;
                        card.widget_info(|| {
                            egui::WidgetInfo::labeled(
                                egui::accesskit::Role::Button,
                                true,
                                &item.title,
                            )
                        });
                        if card
                            .on_hover_cursor(egui::CursorIcon::PointingHand)
                            .clicked()
                        {
                            open = Some(note.clone());
                        }
                    }
                    None => {
                        embossed(ui, tones, false, None, content);
                    }
                }
            }
        }
        ui.add_space(8.0);
    });
    open
}

/// "Side by side" on an item with an old and a new value (obf-1421), and
/// its changes beside each other, whole, while it is on. Whether they are.
fn besides(ui: &mut Ui, t: &L10n, kind: AiChangeKind, item: &ReviewItem) -> bool {
    let plain = || item.changes.iter().filter(|c| !c.secret);
    if !plain().any(|c| c.before.is_some() && c.after.is_some()) {
        return false;
    }
    let id = Id::unique(("side by side", kind, &item.entity));
    if !crate::side_by_side::toggle(ui, t, id) {
        return false;
    }
    let parts: Vec<_> = plain()
        .map(|c| crate::side_by_side::Part {
            label: Some(&c.label),
            titles: (t.note_history_before(), t.note_history_after()),
            left: c.before.as_deref(),
            right: c.after.as_deref(),
        })
        .collect();
    crate::side_by_side::show(ui, &parts);
    // A secret stays covered until clicked (obf-1260).
    for change in item.changes.iter().filter(|c| c.secret) {
        change_rows(ui, t, &item.entity, change);
    }
    for change in plain() {
        later_edit(ui, t, change);
    }
    true
}

/// The rows of `item`'s changes, for the Ask page (obf-1418): a text as
/// its diff, any other value as what it was on red and what it becomes on
/// green, never wrapped, scrolling left and right; at most `few` of them.
/// How many more there are.
pub fn patch(
    ui: &mut Ui,
    t: &L10n,
    (kind, item): (AiChangeKind, &ReviewItem),
    few: Option<usize>,
) -> usize {
    use crate::text_diff::{CONTEXT, DiffLine, unified};
    if besides(ui, t, kind, item) {
        return 0;
    }
    let whole = |sign: fn(Vec<(String, bool)>) -> DiffLine, value: &str| -> Vec<DiffLine> {
        value
            .split('\n')
            .map(|line| sign(vec![(line.to_string(), false)]))
            .collect()
    };
    let mut rows: Vec<DiffLine> = Vec::new();
    for change in item.changes.iter().filter(|c| !c.secret) {
        match (&change.before, &change.after) {
            (Some(before), Some(after)) if change.diff => {
                rows.extend(unified(before, after, CONTEXT));
            }
            (None, None) => rows.push(DiffLine::Same(change.label.clone())),
            (before, after) => {
                let said = |value: &String| match change.diff {
                    true => value.clone(),
                    false => format!("{}: {value}", change.label),
                };
                if let Some(before) = before {
                    rows.extend(whole(DiffLine::Removed, &said(before)));
                }
                if let Some(after) = after {
                    rows.extend(whole(DiffLine::Added, &said(after)));
                }
            }
        }
    }
    // One line more is shown rather than offered.
    let more = match few {
        Some(few) if rows.len() > few.saturating_add(1) => rows.len().saturating_sub(few),
        _ => 0,
    };
    rows.truncate(rows.len().saturating_sub(more));
    egui::ScrollArea::horizontal()
        .id_salt(("ask patch", &item.entity, &item.title))
        .show(ui, |ui| {
            ui.vertical(|ui| {
                ui.style_mut().wrap_mode = Some(egui::TextWrapMode::Extend);
                patch_rows(ui, t, rows);
            });
        });
    // A secret before and after stays covered until clicked (obf-1260).
    for change in item.changes.iter().filter(|c| c.secret) {
        change_rows(ui, t, &item.entity, change);
    }
    for change in item.changes.iter().filter(|c| !c.secret) {
        later_edit(ui, t, change);
    }
    more
}

/// One change of an item: what changes, before and after, and where a
/// later edit touches it which one Accept keeps: "Your edit stays" for
/// the user's own here, their other Device's newer value for one synced
/// from it, and a warning for another person's synced one, which Accept
/// writes over (obf-1076).
fn change_rows(ui: &mut Ui, t: &L10n, entity: &str, change: &ReviewChange) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    ui.label(RichText::new(&change.label).small().color(weak));
    match (&change.before, &change.after) {
        // A secret before and after, covered until clicked (obf-1260),
        // "None" for none.
        (before, after) if change.secret => {
            for (i, (said, value)) in [(t.ai_before(""), before), (t.ai_after(""), after)]
                .into_iter()
                .enumerate()
            {
                ui.horizontal(|ui| {
                    ui.label(RichText::new(said.trim_end()).color(weak));
                    crate::login_view::history_secret(
                        ui,
                        t,
                        ("ai review", entity, &change.label, i),
                        value.as_deref(),
                    );
                });
            }
        }
        (Some(before), Some(after)) if change.diff => diff_rows(ui, t, before, after),
        _ => {
            if let Some(before) = &change.before {
                ui.label(RichText::new(t.ai_before(before)).color(weak));
            }
            if let Some(after) = &change.after {
                ui.label(RichText::new(t.ai_after(after)).color(text));
            }
        }
    }
    later_edit(ui, t, change);
}

/// Where a later edit touches `change`, which one Accept keeps.
fn later_edit(ui: &mut Ui, t: &L10n, change: &ReviewChange) {
    let mark = match (change.synced, change.mine_wins) {
        (true, true) => Some((t.ai_synced_mine_stays(), ui.visuals().hyperlink_color)),
        (true, false) => Some((t.ai_synced_overwritten(), ui.visuals().warn_fg_color)),
        (false, true) => Some((t.ai_your_edit_stays(), ui.visuals().hyperlink_color)),
        (false, false) => None,
    };
    if let Some((said, colour)) = mark {
        ui.label(RichText::new(said).small().color(colour));
    }
}

/// A text's change as `git diff` shows it (obf-1166): removed lines on
/// red with "−", added ones on green with "+", the words that changed
/// brighter, unchanged lines around them and the rest folded.
fn diff_rows(ui: &mut Ui, t: &L10n, before: &str, after: &str) {
    use crate::text_diff::{CONTEXT, unified};
    patch_rows(ui, t, unified(before, after, CONTEXT));
}

/// The rows of a diff, as [`diff_rows`] shows them.
fn patch_rows(ui: &mut Ui, t: &L10n, rows: Vec<crate::text_diff::DiffLine>) {
    use crate::text_diff::DiffLine;
    use egui::text::{LayoutJob, TextFormat};
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let red = ui.visuals().error_fg_color;
    let green = ui.visuals().hyperlink_color;
    let mono = egui::TextStyle::Monospace.resolve(ui.style());
    let line = |sign: &str, words: &[(String, bool)], tint: egui::Color32| {
        let mut job = LayoutJob::default();
        let plain = TextFormat {
            font_id: mono.clone(),
            color: text,
            background: tint.gamma_multiply(0.12),
            ..Default::default()
        };
        let marked = TextFormat {
            background: tint.gamma_multiply(0.35),
            ..plain.clone()
        };
        job.append(sign, 0.0, plain.clone());
        for (word, changed) in words {
            job.append(
                word,
                0.0,
                if *changed {
                    marked.clone()
                } else {
                    plain.clone()
                },
            );
        }
        job
    };
    ui.spacing_mut().item_spacing.y = 0.0;
    for row in rows {
        match row {
            DiffLine::Same(same) => {
                ui.label(
                    RichText::new(format!("  {same}"))
                        .font(mono.clone())
                        .color(weak),
                );
            }
            DiffLine::Removed(words) => {
                ui.label(line("− ", &words, red));
            }
            DiffLine::Added(words) => {
                ui.label(line("+ ", &words, green));
            }
            DiffLine::Fold(n) => {
                ui.label(
                    RichText::new(t.ai_diff_folded(i64::try_from(n).unwrap_or(i64::MAX)))
                        .small()
                        .color(weak),
                );
            }
        }
    }
}
