//! Accounts, the kind of Note (obf-1245, ADR 0078), on the desktop, as
//! the phone's `account_note_view.dart` and `transaction_screen.dart`
//! show them: under its name and description, its balance; in the Note
//! dialog, while more than one Account shows, "All accounts", their
//! balances added per currency side by side; "Add transaction" for who
//! may add one; its Transactions, newest first, the latest
//! [`SHOWN_TRANSACTIONS`] and the older folded under how many they are,
//! each opening its form for who may change it; then its months, the
//! latest with its income, spending and categories, the older folded
//! under "Older months". The folds are kept per Note on this Device, by
//! the phone's settings. A compact card says its balance under its name.
//!
//! A Transaction's form is a dialog over the window as a Tally entry's
//! is ([`crate::tally_view::TallyForm`]): its date, today for a new one,
//! with a day back and on; Spent or Received, Spent first; the amount
//! in the Account's currency, typed without a sign; the payee; the
//! category, typed or "Transfer"; and one line of text. One that exists
//! has Delete, which removes it without asking; Ctrl+Z brings it back.

use egui::{Align, Id, Layout, RichText, Role, Sense, Ui, WidgetInfo};
use oldbrainfix_core::account_notes::{
    self, AccountMonth, AccountNote, AccountNotes, AccountTotal, AccountTransaction, keys,
};
use oldbrainfix_core::{Day, Result, Store};

use crate::app::{chip_row, embossed, icon_button};
use crate::design;
use crate::icons;
use crate::l10n::L10n;
use crate::leave_saves::Leaving;
use crate::month_view;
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

/// The stored `category` of a Transaction in words: "Transfer" for the
/// built-in one in the app's language, "No category" for none, else as
/// typed; never the stored key.
pub fn category_name(t: &L10n, category: Option<&str>) -> String {
    match category {
        None | Some("") => t.account_no_category().to_string(),
        Some(keys::TRANSFER_CATEGORY) => t.account_transfer().to_string(),
        Some(typed) => typed.to_string(),
    }
}

/// `day` as a short date without its weekday: `3/2/2026` or `2.3.2026`.
fn date_text(t: &L10n, day: Day) -> String {
    match t.locale() {
        "de" => format!("{}.{}.{}", day.day, day.month, day.year),
        _ => format!("{}/{}/{}", day.month, day.day, day.year),
    }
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
    /// The balances of the Accounts in the lists per currency, while more
    /// than one is; read for the Note dialog only.
    pub totals: Vec<AccountTotal>,
    /// Whether the older Transactions and the older months show.
    pub all_shown: bool,
    pub months_shown: bool,
}

/// The Account the Note `note_id` is, as its card shows it and, with
/// `page`, the Note dialog with "All accounts"; `None` while it is none.
/// The desktop has no Area Locks (UI laws, "What the desktop does not
/// have"), so every Account in the lists counts there.
pub fn read(store: &Store, note_id: &str, page: bool) -> Result<Option<AccountShown>> {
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
    let totals = match page {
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
    Ok(Some(AccountShown {
        adds: accounts.may_add_to(note_id)?,
        all_shown: shown(transactions_shown_setting(note_id))?,
        months_shown: shown(months_shown_setting(note_id))?,
        account,
        balance,
        transactions,
        months,
        totals,
    }))
}

/// What was asked of an Account on its card or in the Note dialog.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum AccountAction {
    /// Opens the form of a new Transaction of the Account of this Note.
    Add(String),
    /// Opens the form of the Transaction `id` of the Account `note`.
    Edit { note: String, id: String },
    /// Removes the Transaction with this id without asking (#268).
    Delete(String),
    /// Keeps whether the older Transactions of this Note's Account show.
    AllShown(String, bool),
    /// Keeps whether its older months show.
    MonthsShown(String, bool),
}

/// What a compact card says under the Account's name: its balance with
/// its currency code.
pub fn card_rows(ui: &mut Ui, t: &L10n, shown: &AccountShown) {
    let weak = ui.visuals().weak_text_color();
    let currency = shown.account.currency.as_deref();
    let balance = amount_text(shown.balance, currency, decimal_sign(t));
    ui.label(RichText::new(t.account_balance(&balance)).color(weak));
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
        ui.add(
            egui::Button::new(RichText::new(said).color(weak))
                .frame(false)
                .selected(open),
        )
        .clicked()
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
/// dialog, where "All accounts" and its tip show too. The card leaves its
/// own click out of where this lies, so its buttons take theirs.
pub fn card(
    ui: &mut Ui,
    t: &L10n,
    shown: &AccountShown,
    page: bool,
    actions: &mut Vec<AccountAction>,
) {
    let weak = ui.visuals().weak_text_color();
    let note = &shown.account.note_id;
    let currency = shown.account.currency.as_deref();
    let decimal = decimal_sign(t);
    ui.vertical(|ui| {
        ui.spacing_mut().item_spacing.y = 6.0;
        let balance = amount_text(shown.balance, currency, decimal);
        // A section's heading, as the phone's.
        let drawn = ui.label(RichText::new(t.account_balance(&balance)).strong());
        if page {
            // Its tip says what an Account keeps and how a transfer is
            // written (obf-1245).
            crate::spotlight::anchor(ui, "note-account", drawn.rect);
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
        if shown.adds && design::text_button(ui, icons::ADD, t.account_add_transaction()).clicked()
        {
            actions.push(AccountAction::Add(note.clone()));
        }
        ui.add_space(4.0);
        ui.label(RichText::new(t.account_transactions()).strong());
        if shown.transactions.is_empty() {
            ui.label(RichText::new(t.account_no_transactions()).color(weak));
        }
        let older = shown.transactions.len().saturating_sub(SHOWN_TRANSACTIONS);
        let count = if shown.all_shown || older == 0 {
            shown.transactions.len()
        } else {
            SHOWN_TRANSACTIONS
        };
        for transaction in shown.transactions.iter().take(count) {
            transaction_row(ui, t, (note, currency), transaction, actions);
        }
        // The older ones folded under the latest, as a Tally's entries
        // (#190).
        if older > 0
            && fold(
                ui,
                &t.account_older_transactions(older as i64),
                shown.all_shown,
            )
        {
            actions.push(AccountAction::AllShown(note.clone(), !shown.all_shown));
        }
        let Some((latest, rest)) = shown.months.split_first() else {
            return;
        };
        month_rows(ui, t, latest, currency);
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
                month_rows(ui, t, month, currency);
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
    (note, currency): (&String, Option<&str>),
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
            .map(|c| category_name(t, Some(c)))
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
        if ui.button(RichText::new(t.edit()).color(text)).clicked() {
            actions.push(edit());
            ui.close();
        }
        if ui.button(RichText::new(t.delete()).color(text)).clicked() {
            actions.push(AccountAction::Delete(transaction.id.clone()));
            ui.close();
        }
    });
}

/// A month: its name, its income and spending, then the sum of each
/// category.
fn month_rows(ui: &mut Ui, t: &L10n, month: &AccountMonth, currency: Option<&str>) {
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
        sum_row(ui, &category_name(t, Some(category)), &amount(*sum), 16.0);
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
    pub category: String,
    category_as_opened: String,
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
        let category = match &transaction {
            Some(found) if !transfer => found.category.clone().unwrap_or_default(),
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
            -typed.abs()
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
        let category = match self.transfer {
            true => keys::TRANSFER_CATEGORY.to_string(),
            false => line(&self.category),
        };
        let (payee, text) = (line(&self.payee), line(&self.text));
        let accounts = AccountNotes::new(store);
        // A sync while the form was open may have changed what it may.
        match &self.transaction {
            None if accounts.may_add_to(&self.note_id)? => {
                accounts.add(
                    &self.note_id,
                    self.day,
                    amount,
                    Some(&payee),
                    Some(&category),
                    Some(&text),
                )?;
            }
            Some(found) if accounts.may_change_transaction(&found.id)? => {
                accounts.edit_transaction(
                    &found.id,
                    self.day,
                    amount,
                    Some(&payee),
                    Some(&category),
                    Some(&text),
                )?;
            }
            _ => {}
        }
        Ok(true)
    }

    pub fn show(&mut self, ui: &mut Ui, t: &L10n, tones: Tones) -> Option<FormIntent> {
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
                        line_field(
                            ui,
                            t,
                            (t.account_payee(), "transaction payee"),
                            &mut self.payee,
                        );
                    });
                    embossed(ui, tones, false, None, |ui| {
                        ui.add_enabled_ui(!self.transfer, |ui| {
                            let words = (t.account_category(), "transaction category");
                            line_field(ui, t, words, &mut self.category);
                        });
                        // The built-in category, the same in every
                        // language.
                        if design::chip(ui, self.transfer, t.account_transfer()).clicked() {
                            self.transfer = !self.transfer;
                        }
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
            });
        intent
    }

    /// The day the Transaction counts for: a day back or on, or typed.
    fn day_editor(&mut self, ui: &mut Ui, t: &L10n, (label, focus): (Id, bool)) {
        let text = ui.visuals().text_color();
        ui.horizontal_wrapped(|ui| {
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

/// A typed field in one line, as the core keeps it.
fn line(typed: &str) -> String {
    typed.replace(['\r', '\n'], " ").trim().to_string()
}

/// A field of one line under its `name`, its id `id`.
fn line_field(ui: &mut Ui, t: &L10n, (name, id): (&str, &str), value: &mut String) {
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
}
