//! Accounts, the kind of Note (obf-1245, ADR 0078), on the desktop, as
//! the phone's `account_note_view.dart` and `transaction_screen.dart`
//! show them: under its name and description, its balance; in the Note
//! dialog, while more than one Account shows, "All accounts", their
//! balances added per currency side by side; "Add transaction" for who
//! may add one, and in the Note dialog "Import statement" beside it
//! (obf-1247, [`crate::statement_view`]); its Transactions, newest first, the latest
//! [`SHOWN_TRANSACTIONS`] and the older folded under how many they are,
//! each opening its form for who may change it, in the Note dialog under
//! the search of its Transactions on its band (obf-1362, obf-1387),
//! which shows only those holding every word typed, unfolded, All
//! beside it emptying it (obf-1392); then its months, the
//! latest with its income, spending and categories, the older folded
//! under "Older months". The folds are kept per Note on this Device, by
//! the phone's settings. A compact card says its balance under its name.
//!
//! A Transaction's form is a dialog over the window as a Tally entry's
//! is ([`crate::tally_view::TallyForm`]): its date, today for a new one,
//! with a day back and on; Spent or Received, Spent first; the amount
//! in the Account's currency, typed without a sign; the payee; the
//! category, typed or picked from the person's list and "Transfer",
//! filled from the payee's rule while it is empty (obf-1246); and one
//! line of text. Save remembers the category for the payee. One that
//! exists has Delete, which removes it without asking; Ctrl+Z brings it
//! back.

use std::collections::{HashMap, HashSet};

use egui::{Align, Id, Layout, Response, RichText, Role, Sense, Ui, WidgetInfo};
use oldbrainfix_core::account_categories::{self as categories, AccountCategories, ShownWords};
use oldbrainfix_core::account_notes::{
    self, AccountMonth, AccountMonthTotal, AccountNote, AccountNotes, AccountTotal,
    AccountTransaction, keys,
};
use oldbrainfix_core::account_statements::AccountStatements;
use oldbrainfix_core::{Day, Result, Store};

use crate::app::{
    BandSizes, band_button, band_button_width, band_search, chip_row, embossed, icon_button,
    name_field,
};
use crate::bank_account_view::DetailsAsk;
use crate::design;
use crate::icons;
use crate::l10n::L10n;
use crate::leave_saves::Leaving;
use crate::month_view;
use crate::payment_card_view::{self, CardAsk, CardPart};
use crate::pictograms::Symbol;
use crate::schedule_text::day_text;
use crate::tally_view::{FormIntent, decimal_sign, field_error, page_bar};
use crate::theme::{self, Tones};

/// How many Transactions show before the older ones fold.
pub const SHOWN_TRANSACTIONS: usize = 5;

/// The setting of this Device that keeps the older Transactions of the
/// Account of `note` shown, the phone's.
pub fn transactions_shown_setting(note: &str) -> String {
    format!("accountTransactionsShown:{note}")
}

/// The setting of this Device that keeps the older months of the Account
/// of `note` shown, the phone's.
pub fn months_shown_setting(note: &str) -> String {
    format!("accountMonthsShown:{note}")
}

/// `minor` in the minor units of `currency` as shown, with `decimal` as
/// the decimal sign and the code after it ("1234.50 EUR"); without a
/// code for none.
pub fn amount_text(minor: i64, currency: Option<&str>, decimal: &str) -> String {
    let amount = account_notes::format_amount(minor, currency, decimal);
    match currency.filter(|c| !c.is_empty()) {
        Some(code) => format!("{amount} {code}"),
        None => amount,
    }
}

/// [`amount_text`] with a `+` before money in, as a Transaction's row
/// shows it.
pub fn signed_text(minor: i64, currency: Option<&str>, decimal: &str) -> String {
    let plus = if minor > 0 { "+" } else { "" };
    format!("{plus}{}", amount_text(minor, currency, decimal))
}

/// The app's word for each built-in category value, "Transfer" and the
/// starter set (obf-1246, ADR 0079): the `shown` the core's categories
/// take, as the phone's `categoryWords`.
pub fn category_words(t: &L10n) -> ShownWords {
    use categories::keys as k;
    [
        (keys::TRANSFER_CATEGORY, t.account_transfer()),
        (k::INCOME, t.category_income()),
        (k::RENT, t.category_rent()),
        (k::FOOD, t.category_food()),
        (k::TRANSPORT, t.category_transport()),
        (k::HEALTH, t.category_health()),
        (k::INSURANCE, t.category_insurance()),
        (k::LEISURE, t.category_leisure()),
        (k::SHOPPING, t.category_shopping()),
    ]
    .into_iter()
    .map(|(value, word)| (value.to_string(), word.to_string()))
    .collect()
}

/// The stored `category` of a Transaction in words: "No category" for
/// none, else its name shown by the person's list as read into `names`
/// (obf-1246), the value itself where it was not read; never the stored
/// key of a built-in one.
pub fn category_name(t: &L10n, names: &HashMap<String, String>, category: Option<&str>) -> String {
    match category {
        None | Some("") => t.account_no_category().to_string(),
        Some(value) => names
            .get(value)
            .cloned()
            .unwrap_or_else(|| value.to_string()),
    }
}

/// `day` as a short date without its weekday: `3/2/2026` or `2.3.2026`.
pub(crate) fn date_text(t: &L10n, day: Day) -> String {
    crate::dates::numeric(t, day.year, day.month, day.day)
}

/// One Transaction and whether this Device may change it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TransactionShown {
    pub transaction: AccountTransaction,
    pub changes: bool,
}

/// An Account as its card and the Note dialog show it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AccountShown {
    pub account: AccountNote,
    pub balance: i64,
    /// Its Transactions not removed, newest first.
    pub transactions: Vec<TransactionShown>,
    pub months: Vec<AccountMonth>,
    /// Whether this Device may add a Transaction to it.
    pub adds: bool,
    /// Whether this Device may import a statement into it; read for the
    /// Note dialog only (obf-1247).
    pub imports: bool,
    /// The balances of the Accounts in the lists per currency, while more
    /// than one is; read for the Note dialog only.
    pub totals: Vec<AccountTotal>,
    /// Whether the older Transactions and the older months show.
    pub all_shown: bool,
    pub months_shown: bool,
    /// The name shown for the category of each of its Transactions, by
    /// value (obf-1246).
    pub names: HashMap<String, String>,
    /// The names of the Persons holding it (obf-1363), for "Held by".
    pub holders: Vec<String>,
    /// Whether this Device may change its bank details and Mine, and
    /// give it a currency it has none of; read for the Note dialog only
    /// (obf-1363).
    pub details: bool,
    pub gives_currency: bool,
    /// Whether this Device may change its payment card, or give it one;
    /// read for the Note dialog only (obf-1379).
    pub card_changes: bool,
    /// Whether its card has expired today (obf-1379).
    pub expired: bool,
    /// The ids of its Transactions the search of the Note dialog finds,
    /// [`found`]; `None` while nothing is typed (obf-1362).
    pub found: Option<HashSet<String>>,
}

/// The Account the Note `note_id` is, as its card shows it and, with
/// `page`, the Note dialog with "All accounts"; `None` while it is none.
/// The desktop has no Area Locks (UI laws, "What the desktop does not
/// have"), so every Account in the lists counts there. Its categories
/// show by their names in `t`'s language; its card is "Expired" once
/// past `today` (obf-1379).
pub fn read(
    store: &Store,
    t: &L10n,
    (note_id, today): (&str, Day),
    page: bool,
) -> Result<Option<AccountShown>> {
    let accounts = AccountNotes::new(store);
    let Some(account) = accounts.by_note(note_id)? else {
        return Ok(None);
    };
    let mut transactions = Vec::new();
    for transaction in accounts.transactions(note_id)? {
        let changes = store.may_change(&transaction.id)?;
        transactions.push(TransactionShown {
            transaction,
            changes,
        });
    }
    let balance = account_notes::sum_held(transactions.iter().map(|t| t.transaction.amount));
    let months = account_notes::months_of(transactions.iter().map(|t| &t.transaction));
    // Someone else's Account shows no sums of the person's own, as on
    // the phone (obf-1363).
    let totals = match page && account.is_mine {
        true => {
            let ids = accounts.accounts()?;
            match ids.len() > 1 {
                true => accounts.totals(ids.iter().map(String::as_str))?,
                false => Vec::new(),
            }
        }
        false => Vec::new(),
    };
    let shown = |setting: String| -> Result<bool> {
        Ok(store.local_setting(&setting)?.as_deref() == Some("true"))
    };
    let (list, words) = (AccountCategories::new(store), category_words(t));
    let mut names = HashMap::new();
    for value in transactions
        .iter()
        .filter_map(|shown| shown.transaction.category.as_deref())
    {
        if !names.contains_key(value) {
            names.insert(value.to_string(), list.name_of(value, &words)?);
        }
    }
    Ok(Some(AccountShown {
        names,
        holders: crate::bank_account_view::holder_names(store, note_id)?,
        details: page && accounts.may_change_details(note_id)?,
        gives_currency: page && accounts.may_set_currency(note_id, None)?,
        card_changes: page && accounts.may_change_card(note_id)?,
        expired: account.card.as_ref().is_some_and(|c| c.is_expired(today)),
        adds: accounts.may_add_to(note_id)?,
        imports: page && AccountStatements::new(store).may_import(note_id)?,
        all_shown: shown(transactions_shown_setting(note_id))?,
        months_shown: shown(months_shown_setting(note_id))?,
        account,
        balance,
        transactions,
        months,
        totals,
        found: None,
    }))
}

/// What is typed into the search of the Transactions of the Account
/// shown in the Note dialog (obf-1362), kept for that Account alone.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct TransactionSearch {
    note: String,
    pub query: String,
}

impl TransactionSearch {
    /// Follows the Account of the Note `note` shown: another one, or
    /// none, starts with nothing typed.
    pub fn follow(&mut self, note: Option<&str>) {
        let note = note.unwrap_or_default();
        if self.note != note {
            *self = TransactionSearch {
                note: note.to_string(),
                query: String::new(),
            };
        }
    }

    /// What is typed for the Account of the Note `note`, nothing for
    /// another one.
    pub fn of(&self, note: &str) -> &str {
        match self.note == note {
            true => &self.query,
            false => "",
        }
    }
}

/// The ids of the Transactions of the Account `note_id` that hold every
/// word of `query` (obf-1362, ADR 0090): in its payee, text, reference,
/// the values of its bank details, its category's name in `t`'s language
/// or its amount written with either decimal sign, as the phone's search
/// of an Account finds them; `None` while `query` is blank.
pub fn found(
    store: &Store,
    t: &L10n,
    note_id: &str,
    query: &str,
) -> Result<Option<HashSet<String>>> {
    if query.trim().is_empty() {
        return Ok(None);
    }
    let words = category_words(t);
    let found = AccountNotes::new(store).transactions_matching(note_id, query, &words, true)?;
    Ok(Some(found.into_iter().map(|hit| hit.id).collect()))
}

/// What was asked of an Account on its card or in the Note dialog.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum AccountAction {
    /// The search of the Transactions of the Account of this Note
    /// changed: what it finds is looked for again (obf-1362).
    Search(String),
    /// Opens the form of a new Transaction of the Account of this Note.
    Add(String),
    /// Picks a bank's statement and imports it into the Account of this
    /// Note (obf-1247).
    ImportStatement(String),
    /// Opens the form of the Transaction `id` of the Account `note`.
    Edit { note: String, id: String },
    /// Removes the Transaction with this id without asking (#268).
    Delete(String),
    /// Keeps whether the older Transactions of this Note's Account show.
    AllShown(String, bool),
    /// Keeps whether its older months show.
    MonthsShown(String, bool),
    /// The pencil of its bank details: changes the IBAN, BIC and holder
    /// of the Account of this Note (obf-1363).
    EditDetails(String),
    /// Puts this IBAN, without spaces, on the clipboard.
    CopyIban(String),
    /// Switches Mine of the Account of this Note on or off.
    Mine(String, bool),
    /// Gives the Account of this Note, which has none, its currency.
    GiveCurrency(String),
    /// The pencil of its card, or "Add card…": changes the payment card
    /// of the Account of this Note, or gives it one (obf-1379).
    EditCard(String),
    /// Puts this part of the card of the Account of this Note on the
    /// clipboard, read again there.
    CopyCard(String, CardPart),
}

/// What a compact card says under the Account's name: its balance with
/// its currency code, then who holds it (obf-1363).
pub fn card_rows(ui: &mut Ui, t: &L10n, shown: &AccountShown) {
    let weak = ui.visuals().weak_text_color();
    let currency = shown.account.currency.as_deref();
    let balance = amount_text(shown.balance, currency, decimal_sign(t));
    ui.label(RichText::new(t.account_balance(&balance)).color(weak));
    if let Some(held) = crate::bank_account_view::held_by(t, &shown.holders) {
        ui.label(RichText::new(held).color(weak));
    }
    // Its card's masked number and "Expired" (obf-1379), never a secret.
    payment_card_view::card_line(ui, t, &shown.account, shown.expired);
}

/// A fold under a part of the Account: `said` beside its arrow, open or
/// not; whether it was clicked.
fn fold(ui: &mut Ui, said: &str, open: bool) -> bool {
    let weak = ui.visuals().weak_text_color();
    let icon = if open {
        icons::EXPAND_LESS
    } else {
        icons::EXPAND_MORE
    };
    ui.horizontal(|ui| {
        icons::show(ui, icon, 20.0, weak);
        let button = egui::Button::new(RichText::new(said).color(weak))
            .frame(false)
            .selected(open);
        crate::alt_keys::add(ui, button, Symbol::bare(icon), said, weak).clicked()
    })
    .inner
}

/// A line of a sum: `label` and its amount at the end, indented by
/// `indent`.
fn sum_row(ui: &mut Ui, label: &str, amount: &str, indent: f32) {
    let text = ui.visuals().text_color();
    ui.horizontal(|ui| {
        ui.set_min_width(ui.available_width());
        ui.add_space(indent);
        ui.label(RichText::new(label).color(text));
        ui.with_layout(Layout::right_to_left(Align::Min), |ui| {
            ui.label(RichText::new(amount).color(text));
        });
    });
}

/// The Account on its Note's detailed card and, with `page`, in the Note
/// dialog, where its bank details and its payment card above it
/// (obf-1363, obf-1379), "All accounts" and its tip show too; "Held by"
/// under its balance on both, and on the card the card's masked number. The card leaves
/// its own click out of where this lies, so its buttons take theirs.
/// With `search`, what is typed into it, the search of its Transactions
/// stands on its band under their heading while it has any (obf-1362,
/// obf-1387).
pub fn card(
    ui: &mut Ui,
    t: &L10n,
    shown: &AccountShown,
    (page, search): (bool, Option<&mut String>),
    actions: &mut Vec<AccountAction>,
) {
    let weak = ui.visuals().weak_text_color();
    let note = &shown.account.note_id;
    let currency = shown.account.currency.as_deref();
    let decimal = decimal_sign(t);
    ui.vertical(|ui| {
        ui.spacing_mut().item_spacing.y = 6.0;
        // Its IBAN, BIC, holder and Mine above it, as the phone's
        // (obf-1363).
        if page {
            let may = (shown.details, shown.gives_currency);
            let asked = crate::bank_account_view::details(ui, t, &shown.account, may);
            actions.extend(asked.map(|ask| match ask {
                DetailsAsk::Edit => AccountAction::EditDetails(note.clone()),
                DetailsAsk::Copy(iban) => AccountAction::CopyIban(iban),
                DetailsAsk::Mine(on) => AccountAction::Mine(note.clone(), on),
                DetailsAsk::Currency => AccountAction::GiveCurrency(note.clone()),
            }));
            // Its payment card under them (obf-1379).
            let may = (shown.card_changes, shown.expired);
            let asked = payment_card_view::section(ui, t, &shown.account, may);
            actions.extend(asked.map(|ask| match ask {
                CardAsk::Edit => AccountAction::EditCard(note.clone()),
                CardAsk::Copy(part) => AccountAction::CopyCard(note.clone(), part),
            }));
            ui.add_space(8.0);
        }
        let balance = amount_text(shown.balance, currency, decimal);
        // A section's heading, as the phone's.
        let drawn = ui.label(RichText::new(t.account_balance(&balance)).strong());
        if page {
            // Its tip says what an Account keeps and how a transfer is
            // written (obf-1245).
            crate::spotlight::anchor(ui, "note-account", drawn.rect);
        }
        if let Some(held) = crate::bank_account_view::held_by(t, &shown.holders) {
            ui.label(RichText::new(held).color(ui.visuals().text_color()));
        }
        // The page shows the card whole above; a card says its masked
        // number and "Expired" (obf-1379).
        if !page {
            payment_card_view::card_line(ui, t, &shown.account, shown.expired);
        }
        if page && !shown.totals.is_empty() {
            let sums = shown
                .totals
                .iter()
                .map(|total| amount_text(total.balance, Some(&total.currency), decimal))
                .collect::<Vec<_>>()
                .join(" · ");
            let said = format!("{}: {sums}", t.account_all_accounts());
            ui.label(RichText::new(said).color(weak));
        }
        let add = |ui: &mut Ui, actions: &mut Vec<AccountAction>| {
            if shown.adds
                && design::text_button(ui, icons::ADD, t.account_add_transaction()).clicked()
            {
                actions.push(AccountAction::Add(note.clone()));
            }
        };
        if shown.imports {
            // Beside "Add transaction" (obf-1247).
            crate::pictograms::wrapped(ui, |ui| {
                add(ui, actions);
                let import =
                    design::text_button(ui, icons::UPLOAD_FILE, t.account_import_statement());
                // Its tip says what it reads and that nothing comes in
                // twice.
                crate::spotlight::anchor(ui, "note-import-statement", import.rect);
                if import.clicked() {
                    actions.push(AccountAction::ImportStatement(note.clone()));
                }
            });
        } else {
            add(ui, actions);
        }
        ui.add_space(4.0);
        ui.label(RichText::new(t.account_transactions()).strong());
        if shown.transactions.is_empty() {
            ui.label(RichText::new(t.account_no_transactions()).color(weak));
        }
        // Their search (obf-1362): the list band's field, its magnifier
        // and ✕, under their heading on a band of its own as every search
        // over what it lists (obf-1387, UI laws, "The header band"), the
        // Transactions 4 under its line, as on the phone; inside the
        // card, so it scrolls with the Note, and nothing scrolls under
        // it. All beside the field empties it, as the phone's (obf-1392).
        // Ctrl+F stays the Note's find bar. The balance and the
        // months stay the whole Account's, as the Finances page's This
        // month does whatever its search.
        let found = shown.found.as_ref().filter(|_| search.is_some());
        if let Some(query) = search.filter(|_| !shown.transactions.is_empty()) {
            let hint = t.transactions_search_hint();
            let id = Id::unique(("transactions search", ui.layer_id(), note));
            let sizes = BandSizes::of(ui);
            let all = t.people_all();
            let (field, cleared, emptied) = theme::search_band(ui, |ui| {
                ui.horizontal(|ui| {
                    // Inside the band's margins, All's room kept.
                    let gap = ui.spacing().item_spacing.x;
                    let room = band_button_width(ui, all, sizes) + gap;
                    let width = ui.available_width() - room;
                    let (field, cleared) =
                        band_search(ui, t, query, (id, hint), width, sizes, None);
                    let button = (icons::ACCOUNT, all, all);
                    let emptied = band_button(ui, button, sizes, None).clicked();
                    (field, cleared, emptied)
                })
                .inner
            });
            ui.add_space(4.0);
            name_field(ui, &field, hint);
            // All: the search emptied, every Transaction listed, the
            // older folded as before.
            if emptied {
                query.clear();
            }
            if field.changed() || cleared || emptied {
                actions.push(AccountAction::Search(note.clone()));
            }
            // The cursor back in the field, to type anew.
            if cleared {
                field.request_focus();
            }
        }
        let row = (note, currency, &shown.names);
        match found.filter(|_| !shown.transactions.is_empty()) {
            // A search lists its hits alone, all of them, none folded.
            Some(found) => {
                let mut hits = shown
                    .transactions
                    .iter()
                    .filter(|shown| found.contains(&shown.transaction.id))
                    .peekable();
                if hits.peek().is_none() {
                    ui.label(RichText::new(t.transactions_search_none()).color(weak));
                }
                for transaction in hits {
                    transaction_row(ui, t, row, transaction, actions);
                }
            }
            None => {
                let older = shown.transactions.len().saturating_sub(SHOWN_TRANSACTIONS);
                let count = if shown.all_shown || older == 0 {
                    shown.transactions.len()
                } else {
                    SHOWN_TRANSACTIONS
                };
                for transaction in shown.transactions.iter().take(count) {
                    transaction_row(ui, t, row, transaction, actions);
                }
                // The older ones folded under the latest, as a Tally's
                // entries (#190).
                if older > 0
                    && fold(
                        ui,
                        &t.account_older_transactions(older as i64),
                        shown.all_shown,
                    )
                {
                    actions.push(AccountAction::AllShown(note.clone(), !shown.all_shown));
                }
            }
        }
        let Some((latest, rest)) = shown.months.split_first() else {
            return;
        };
        month_rows(ui, t, latest, (currency, &shown.names));
        if rest.is_empty() {
            return;
        }
        if fold(ui, t.account_older_months(), shown.months_shown) {
            actions.push(AccountAction::MonthsShown(
                note.clone(),
                !shown.months_shown,
            ));
        }
        if shown.months_shown {
            for month in rest {
                month_rows(ui, t, month, (currency, &shown.names));
            }
        }
    });
}

/// One Transaction: who was paid, or its category, with its date and its
/// text under it, and its signed amount at the end. A click opens it for
/// who may change it, a right-click offers Edit and Delete.
fn transaction_row(
    ui: &mut Ui,
    t: &L10n,
    (note, currency, names): (&String, Option<&str>, &HashMap<String, String>),
    shown: &TransactionShown,
    actions: &mut Vec<AccountAction>,
) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let transaction = &shown.transaction;
    let what = transaction.payee.clone().or_else(|| {
        transaction
            .category
            .as_deref()
            .map(|c| category_name(t, names, Some(c)))
    });
    let day = date_text(t, transaction.date);
    // The day under who was paid, or in its place without one.
    let mut lines = Vec::new();
    if what.is_some() {
        lines.push(day.clone());
    }
    lines.extend(transaction.text.clone());
    let title = what.unwrap_or(day);
    let amount = signed_text(transaction.amount, currency, decimal_sign(t));
    let body = ui.horizontal(|ui| {
        ui.set_min_width(ui.available_width());
        ui.vertical(|ui| {
            ui.label(RichText::new(&title).color(text));
            for line in &lines {
                ui.label(RichText::new(line).small().color(weak));
            }
        });
        ui.with_layout(Layout::right_to_left(Align::Min), |ui| {
            ui.label(RichText::new(&amount).color(text));
        });
    });
    if !shown.changes {
        return;
    }
    let label = std::iter::once(title)
        .chain(lines)
        .chain(std::iter::once(amount))
        .collect::<Vec<_>>()
        .join(" · ");
    // Its id holds the layer: an Account shows on its card and in the
    // Note dialog over it.
    let open = ui
        .interact(
            body.response.rect,
            Id::unique(("account transaction", ui.layer_id(), &transaction.id)),
            Sense::click(),
        )
        .on_hover_cursor(egui::CursorIcon::PointingHand);
    open.widget_info(|| WidgetInfo::labeled(Role::Button, true, &label));
    let edit = || AccountAction::Edit {
        note: note.clone(),
        id: transaction.id.clone(),
    };
    if open.clicked() {
        actions.push(edit());
    }
    open.context_menu(|ui| {
        // A pick closes the menu, also one by keyboard or screen reader,
        // which no pointer click closes.
        if crate::alt_keys::button(ui, icons::EDIT, t.edit(), text).clicked() {
            actions.push(edit());
            ui.close();
        }
        if crate::alt_keys::button(ui, icons::TRASH, t.delete(), text).clicked() {
            actions.push(AccountAction::Delete(transaction.id.clone()));
            ui.close();
        }
    });
}

/// A month: its name, its income and spending, then the sum of each
/// category.
fn month_rows(
    ui: &mut Ui,
    t: &L10n,
    month: &AccountMonth,
    (currency, names): (Option<&str>, &HashMap<String, String>),
) {
    let decimal = decimal_sign(t);
    let amount = |minor: i64| amount_text(minor, currency, decimal);
    let name = match Day::parse(&format!("{}-01", month.month)) {
        Some(first) => month_view::month_title(t, first),
        None => month.month.clone(),
    };
    ui.add_space(4.0);
    ui.label(RichText::new(name).strong());
    sum_row(ui, t.account_income(), &amount(month.income), 0.0);
    sum_row(ui, t.account_spending(), &amount(month.spending), 0.0);
    for (category, sum) in &month.categories {
        let name = category_name(t, names, Some(category));
        sum_row(ui, &name, &amount(*sum), 16.0);
    }
}

/// The Finances page's This month (obf-1283), as the phone's card: per
/// currency, its code heading it while there are more than one, In, Out
/// and Left, then the categories most spent on, each by `name` of its
/// stored value with its sum.
pub fn this_month(
    ui: &mut Ui,
    t: &L10n,
    totals: &[AccountMonthTotal],
    name: &dyn Fn(&str) -> String,
) {
    let decimal = decimal_sign(t);
    let weak = ui.visuals().weak_text_color();
    ui.label(RichText::new(t.finances_this_month()).strong());
    let many = totals.len() > 1;
    for total in totals {
        let currency = Some(total.currency.as_str());
        let amount = |minor: i64| amount_text(minor, currency, decimal);
        ui.add_space(4.0);
        if many {
            let code = match total.currency.is_empty() {
                true => t.finances_no_currency(),
                false => total.currency.as_str(),
            };
            ui.label(RichText::new(code).strong());
        }
        sum_row(ui, t.finances_in(), &amount(total.income), 0.0);
        sum_row(ui, t.finances_out(), &amount(total.spending), 0.0);
        sum_row(ui, t.finances_left(), &amount(total.left()), 0.0);
        if !total.most_spent.is_empty() {
            ui.label(RichText::new(t.finances_most_spent()).small().color(weak));
            for (category, sum) in &total.most_spent {
                sum_row(ui, &name(category), &amount(*sum), 16.0);
            }
        }
    }
}

/// The form of one Transaction of an Account, new or one that exists, in
/// its dialog over the window. Leaving it by Esc, a click beside it or
/// back saves a change as Save does (#275); one that can't be saved, an
/// amount that is none, asks once whether to discard it. Left as it
/// opened, it writes nothing.
#[derive(Debug, Clone)]
pub struct TransactionForm {
    pub note_id: String,
    currency: Option<String>,
    /// The Transaction shown; `None` for a new one.
    pub transaction: Option<AccountTransaction>,
    /// Whether this Device may add it, or change the one shown.
    changes: bool,
    pub day: Day,
    day_as_opened: Day,
    pub day_text: String,
    pub spent: bool,
    spent_as_opened: bool,
    pub amount: String,
    amount_as_opened: String,
    pub payee: String,
    /// The category as typed or picked, by the name shown for its value.
    pub category: String,
    category_as_opened: String,
    /// The person's categories offered to pick, by value with the name
    /// shown, read as the form opened (obf-1246).
    offered: Vec<(String, String)>,
    /// Whether the category shown was filled in by the payee's rule and
    /// left so: a payee typed on changes it again.
    by_rule: bool,
    /// The app's words for the built-in categories.
    words: ShownWords,
    pub transfer: bool,
    transfer_as_opened: bool,
    pub text: String,
    /// Set by a Save that found the amount none.
    wrong: bool,
    focus: Option<&'static str>,
    decimal: &'static str,
}

const DAY_FIELD: &str = "transaction day";
const AMOUNT_FIELD: &str = "transaction amount";

impl TransactionForm {
    /// The form of a new Transaction of the Account `note_id`, on
    /// `today`, or of its Transaction `id`; `None` when the Note is no
    /// Account, or the Transaction none or removed.
    pub fn new(
        store: &Store,
        t: &L10n,
        (note_id, id): (&str, Option<&str>),
        today: Day,
    ) -> Result<Option<TransactionForm>> {
        let accounts = AccountNotes::new(store);
        let Some(account) = accounts.by_note(note_id)? else {
            return Ok(None);
        };
        let transaction = match id {
            Some(id) => match accounts.transaction_by_id(id)? {
                Some(found) if !found.is_trashed => Some(found),
                _ => return Ok(None),
            },
            None => None,
        };
        let changes = match &transaction {
            Some(found) => accounts.may_change_transaction(&found.id)?,
            None => accounts.may_add_to(note_id)?,
        };
        let decimal = decimal_sign(t);
        let currency = account.currency;
        let day = transaction.as_ref().map_or(today, |found| found.date);
        let spent = transaction.as_ref().is_none_or(|found| found.amount <= 0);
        // Shown without its sign: Spent or Received holds it.
        let amount = transaction.as_ref().map_or_else(String::new, |found| {
            account_notes::format_amount(found.amount.abs(), currency.as_deref(), decimal)
        });
        let transfer = transaction
            .as_ref()
            .is_some_and(AccountTransaction::is_transfer);
        let list = AccountCategories::new(store);
        let words = category_words(t);
        let mut offered = Vec::new();
        for category in list.categories()? {
            let name = list.name_of(&category.value, &words)?;
            offered.push((category.value, name));
        }
        // By the name shown for its value.
        let category = match transaction.as_ref().and_then(|f| f.category.as_deref()) {
            Some(value) if !transfer => list.name_of(value, &words)?,
            _ => String::new(),
        };
        Ok(Some(TransactionForm {
            note_id: note_id.to_string(),
            payee: transaction
                .as_ref()
                .and_then(|found| found.payee.clone())
                .unwrap_or_default(),
            text: transaction
                .as_ref()
                .and_then(|found| found.text.clone())
                .unwrap_or_default(),
            currency,
            transaction,
            changes,
            day,
            day_as_opened: day,
            day_text: day.to_string(),
            spent,
            spent_as_opened: spent,
            amount_as_opened: amount.clone(),
            amount,
            category_as_opened: category.clone(),
            category,
            offered,
            by_rule: false,
            words,
            transfer,
            transfer_as_opened: transfer,
            wrong: false,
            focus: Some(AMOUNT_FIELD),
            decimal,
        }))
    }

    /// The amount typed, signed as Spent or Received; `None` when it is
    /// none in the Account's currency. A sign typed counts for nothing.
    fn parsed(&self) -> Option<i64> {
        let typed = account_notes::parse_amount(&self.amount, self.currency.as_deref())?;
        Some(if self.spent {
            typed.abs().saturating_neg()
        } else {
            typed.abs()
        })
    }

    /// Whether the day typed is no day, or not the one shown.
    fn day_wrong(&self) -> bool {
        Day::parse(self.day_text.trim()) != Some(self.day)
    }

    /// Whether Save would save: an amount, and the day a day.
    pub fn valid(&self) -> bool {
        self.changes && self.parsed().is_some() && !self.day_wrong()
    }

    /// Whether anything differs from the form as it opened (#275).
    pub fn changed(&self) -> bool {
        let found = self.transaction.as_ref();
        self.day != self.day_as_opened
            || self.day_text.trim() != self.day_as_opened.to_string()
            || self.spent != self.spent_as_opened
            || self.transfer != self.transfer_as_opened
            || self.amount.trim() != self.amount_as_opened
            || line(&self.payee) != found.and_then(|f| f.payee.as_deref()).unwrap_or("")
            || (!self.transfer && line(&self.category) != self.category_as_opened)
            || line(&self.text) != found.and_then(|f| f.text.as_deref()).unwrap_or("")
    }

    /// What leaving the form comes to (#275).
    pub fn leaving(&self) -> Leaving {
        Leaving::of(self.changed(), self.valid())
    }

    /// Says under each field what to fix, the first taking the keyboard,
    /// as Save and Keep editing do; whether anything needs fixing.
    pub fn show_what_to_fix(&mut self) -> bool {
        self.wrong = self.parsed().is_none();
        self.focus = if self.wrong {
            Some(AMOUNT_FIELD)
        } else if self.day_wrong() {
            Some(DAY_FIELD)
        } else {
            None
        };
        self.focus.is_some()
    }

    /// Writes the Transaction when nothing needs fixing; whether it did,
    /// or there was nothing this Device may write.
    pub fn save(&mut self, store: &Store) -> Result<bool> {
        if !self.changes {
            return Ok(true);
        }
        if self.show_what_to_fix() {
            return Ok(false);
        }
        let Some(amount) = self.parsed() else {
            return Ok(false);
        };
        let list = AccountCategories::new(store);
        // The category as typed, and the value the Transaction keeps: one
        // left as it opened keeps its value, as a removed category's name
        // would read as a new one.
        let (typed, category) = if self.transfer {
            let transfer = keys::TRANSFER_CATEGORY.to_string();
            (transfer.clone(), Some(transfer))
        } else if !self.transfer_as_opened && line(&self.category) == self.category_as_opened {
            let kept = self.transaction.as_ref().and_then(|f| f.category.clone());
            (kept.clone().unwrap_or_default(), kept)
        } else {
            let typed = line(&self.category);
            let value = list.category_value(&typed, &self.words)?;
            (typed, value)
        };
        let (payee, text) = (line(&self.payee), line(&self.text));
        let accounts = AccountNotes::new(store);
        // Save remembers the category for the payee, with the Transaction.
        let remember = || list.remember_category(Some(&payee), Some(&typed), &self.words);
        // A sync while the form was open may have changed what it may.
        match &self.transaction {
            None if accounts.may_add_to(&self.note_id)? => store.batch(|| {
                accounts.add(
                    &self.note_id,
                    self.day,
                    amount,
                    Some(&payee),
                    category.as_deref(),
                    Some(&text),
                )?;
                remember()
            })?,
            Some(found) if accounts.may_change_transaction(&found.id)? => store.batch(|| {
                accounts.edit_transaction(
                    &found.id,
                    self.day,
                    amount,
                    Some(&payee),
                    category.as_deref(),
                    Some(&text),
                )?;
                remember()
            })?,
            _ => {}
        }
        Ok(true)
    }

    /// A payee typed while the category is empty, or still what a rule
    /// filled in, fills in the payee's rule (obf-1246); one without a
    /// rule takes a rule's category back out. A rule that can't be read
    /// fills in nothing.
    fn payee_typed(&mut self, store: &Store) {
        if !self.by_rule && (self.transfer || !line(&self.category).is_empty()) {
            return;
        }
        let list = AccountCategories::new(store);
        let value = list.category_for_payee(&line(&self.payee)).ok().flatten();
        if value.is_none() && !self.by_rule {
            return;
        }
        self.by_rule = value.is_some();
        self.transfer = value.as_deref() == Some(keys::TRANSFER_CATEGORY);
        self.category = match value {
            Some(value) if !self.transfer => list
                .name_of(&value, &self.words)
                .unwrap_or_else(|_| value.clone()),
            _ => String::new(),
        };
    }

    /// Whether the category typed reads as `name`, as the cores compare
    /// names.
    fn shows(&self, name: &str) -> bool {
        !self.transfer && line(&self.category).to_lowercase() == name.trim().to_lowercase()
    }

    /// The form; `store` answers the payee's rule as one is typed.
    pub fn show(
        &mut self,
        ui: &mut Ui,
        t: &L10n,
        tones: Tones,
        store: &Store,
    ) -> Option<FormIntent> {
        let text = ui.visuals().text_color();
        // Asked again past the dialog's first, sizing pass, which drops
        // it (#277).
        let focus = if ui.is_sizing_pass() {
            self.focus
        } else {
            self.focus.take()
        };
        let heading = match self.transaction {
            None => t.account_new_transaction(),
            Some(_) => t.account_transaction(),
        };
        let mut intent = None;
        let delete = self.transaction.is_some() && self.changes;
        egui::ScrollArea::vertical()
            .id_salt("account transaction")
            .auto_shrink([false, false])
            .show(ui, |ui| {
                ui.spacing_mut().item_spacing.y = 16.0;
                ui.add_space(4.0);
                intent = page_bar(ui, t, heading, delete);
                ui.add_enabled_ui(self.changes, |ui| {
                    embossed(ui, tones, false, None, |ui| {
                        let label = ui.label(RichText::new(t.account_date()).strong());
                        self.day_editor(ui, t, (label.id, focus == Some(DAY_FIELD)));
                    });
                    embossed(ui, tones, false, None, |ui| {
                        let options = [
                            (true, t.account_spent().to_string()),
                            (false, t.account_received().to_string()),
                        ];
                        chip_row(ui, &mut self.spent, options);
                        let label = ui.label(RichText::new(t.account_amount()).strong());
                        ui.horizontal(|ui| {
                            let example = account_notes::format_amount(
                                1250,
                                self.currency.as_deref(),
                                self.decimal,
                            );
                            let field = ui
                                .add(
                                    theme::field(ui, &mut self.amount)
                                        .id(Id::unique(AMOUNT_FIELD))
                                        .hint_text(&example)
                                        .text_color(text)
                                        .desired_width(160.0),
                                )
                                .labelled_by(label.id);
                            crate::text_menu::show(ui, t, &field, &self.amount);
                            if focus == Some(AMOUNT_FIELD) {
                                field.request_focus();
                            }
                            if field.changed() {
                                self.wrong = false;
                            }
                            if let Some(code) = &self.currency {
                                ui.label(RichText::new(code).color(text));
                            }
                        });
                        if self.wrong {
                            let example = account_notes::format_amount(
                                1250,
                                self.currency.as_deref(),
                                self.decimal,
                            );
                            field_error(ui, &t.account_amount_invalid(&example));
                        }
                    });
                    embossed(ui, tones, false, None, |ui| {
                        let payee = line_field(
                            ui,
                            t,
                            (t.account_payee(), "transaction payee"),
                            &mut self.payee,
                        );
                        if payee.changed() {
                            self.payee_typed(store);
                        }
                    });
                    embossed(ui, tones, false, None, |ui| {
                        ui.add_enabled_ui(!self.transfer, |ui| {
                            let words = (t.account_category(), "transaction category");
                            if line_field(ui, t, words, &mut self.category).changed() {
                                self.by_rule = false;
                            }
                        });
                        // The person's list to pick from, any name still
                        // typed, and the built-in "Transfer", the same in
                        // every language.
                        crate::pictograms::wrapped(ui, |ui| {
                            let mut picked = None;
                            for (_, name) in &self.offered {
                                let on = self.shows(name);
                                if design::chip(ui, on, name).clicked() {
                                    picked = Some((name.clone(), !on));
                                }
                            }
                            if let Some((name, on)) = picked {
                                self.transfer = false;
                                self.by_rule = false;
                                self.category = if on { name } else { String::new() };
                            }
                            if design::chip(ui, self.transfer, t.account_transfer()).clicked() {
                                self.transfer = !self.transfer;
                                self.by_rule = false;
                            }
                        });
                    });
                    embossed(ui, tones, false, None, |ui| {
                        line_field(
                            ui,
                            t,
                            (t.account_text(), "transaction text"),
                            &mut self.text,
                        );
                    });
                });
                // What else the bank wrote (obf-1362, ADR 0090): shown
                // as it is, never greyed; Save keeps it.
                if let Some(found) = &self.transaction
                    && !found.details.is_empty()
                {
                    embossed(ui, tones, false, None, |ui| {
                        details_rows(ui, t, &found.details);
                    });
                }
            });
        intent
    }

    /// The day the Transaction counts for: a day back or on, or typed.
    fn day_editor(&mut self, ui: &mut Ui, t: &L10n, (label, focus): (Id, bool)) {
        let text = ui.visuals().text_color();
        crate::pictograms::wrapped(ui, |ui| {
            let mut moved = false;
            if icon_button(ui, icons::PREVIOUS, t.day_before(), text).clicked() {
                self.day = self.day.add_days(-1);
                moved = true;
            }
            ui.label(RichText::new(day_text(t, self.day)).strong());
            if icon_button(ui, icons::NEXT, t.day_after(), text).clicked() {
                self.day = self.day.add_days(1);
                moved = true;
            }
            if moved {
                self.day_text = self.day.to_string();
            }
            let field = ui
                .add(
                    theme::field(ui, &mut self.day_text)
                        .id(Id::unique(DAY_FIELD))
                        .hint_text(t.date_hint())
                        .text_color(text)
                        .desired_width(110.0),
                )
                .labelled_by(label);
            crate::text_menu::show(ui, t, &field, &self.day_text);
            if focus {
                field.request_focus();
            }
            if field.changed()
                && let Some(day) = Day::parse(self.day_text.trim())
            {
                self.day = day;
            }
        });
        if self.day_wrong() {
            field_error(ui, t.date_invalid());
        }
    }
}

/// A Transaction's bank details (obf-1362) under "Bank details", read
/// only: each column's name small, its value under it, in the order of
/// the statement.
fn details_rows(ui: &mut Ui, t: &L10n, details: &[(String, String)]) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    ui.spacing_mut().item_spacing.y = 2.0;
    ui.label(RichText::new(t.transaction_details()).strong());
    for (name, value) in details {
        ui.add_space(4.0);
        ui.label(RichText::new(name).small().color(weak));
        ui.label(RichText::new(value).color(text));
    }
}

/// A typed field in one line, as the core keeps it.
fn line(typed: &str) -> String {
    typed.replace(['\r', '\n'], " ").trim().to_string()
}

/// A field of one line under its `name`, its id `id`.
fn line_field(ui: &mut Ui, t: &L10n, (name, id): (&str, &str), value: &mut String) -> Response {
    let text = ui.visuals().text_color();
    let label = ui.label(RichText::new(name).strong());
    let field = ui
        .add(
            theme::field(ui, value)
                .id(Id::unique(id))
                .text_color(text)
                .desired_width(f32::INFINITY),
        )
        .labelled_by(label.id);
    crate::text_menu::show(ui, t, &field, value);
    field
}
