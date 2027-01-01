//! "Import statement" on an Account's page (obf-1247, ADR 0080), as the
//! phone's `account_statements_view.dart` has it: the Import columns of
//! a CSV statement asked in a dialog over the Note dialog, and what an
//! import says at the top. Picking and reading the file, and the import
//! itself, are the window's ([`crate::App`]).
//!
//! The dialog holds the hint, then Date, Amount, Payee for money out and
//! Payee for money in, each a wrapping row of choice chips of the
//! header's names (UI laws, Desktop, "The control may stand beside its
//! text"); the Text, a list of columns in the order picked, each taken
//! out by its ✕, and "Add a text column"; then Status and Bank reference
//! (obf-1362, ADR 0090). The header's suggestions are picked first; all
//! but Date and Amount have "None". Under them the first row as it would
//! be imported, or that none reads. Import waits for a date, an amount
//! and a row that reads.

use egui::{RichText, Ui};
use oldbrainfix_core::account_statements::{
    ImportColumns, StatementImport, StatementRow, StatementRows, StatementTable,
};

use crate::account_view::{date_text, signed_text};
use crate::design;
use crate::icons;
use crate::l10n::L10n;
use crate::tally_view::decimal_sign;

/// What an import `done` into an Account in `currency` says at the top,
/// as the phone's `statementSaid`: how many came in, were already there
/// and did not read; nothing at all coming in said so, naming the
/// statement's other currency when that is why. The rows left out as
/// pending are counted after those that did not read (obf-1362).
pub fn said(t: &L10n, done: &StatementImport, currency: Option<&str>) -> String {
    let mut parts = Vec::new();
    if !done.added.is_empty() {
        parts.push(t.statement_imported(done.added.len() as i64));
    }
    if done.skipped > 0 {
        parts.push(t.statement_there(done.skipped as i64));
    }
    if done.refused > 0 {
        parts.push(t.statement_not_read(done.refused as i64));
    }
    if done.pending > 0 {
        parts.push(t.statement_pending(done.pending as i64));
    }
    if !done.added.is_empty() {
        return parts.join(", ");
    }
    if done.skipped == 0 && done.pending == 0 {
        return match (&done.other_currency, currency) {
            (Some(other), Some(keeps)) => t.statement_other_currency(other, keeps),
            _ => t.statement_none_read().to_string(),
        };
    }
    t.statement_nothing(&parts.join(", "))
}

/// A column picked by its place among the header's names; none for none.
type Pick = Option<usize>;

/// The columns of one choice chip row, in the dialog's order: the date,
/// the amount, the payee of money out and of money in, the status and
/// the bank's reference (obf-1362). The text is a list of its own.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Slot {
    Date,
    Amount,
    PayeeOut,
    PayeeIn,
    Status,
    Reference,
}

/// The Import columns asked of a CSV statement for the Account
/// `note_id`, as picked so far.
#[derive(Debug, Clone)]
pub struct ColumnsForm {
    pub note_id: String,
    /// The Account's currency, for the amount of the first row.
    currency: Option<String>,
    table: StatementTable,
    /// The columns picked for each [`Slot`], by its place among the
    /// header's names.
    date: Pick,
    amount: Pick,
    payee_out: Pick,
    payee_in: Pick,
    status: Pick,
    reference: Pick,
    /// The text's columns in the order picked (obf-1362).
    text: Vec<usize>,
    /// Whether the columns to add to the text are offered.
    adding_text: bool,
    /// The columns picked, once the date and the amount are.
    columns: Option<ImportColumns>,
    /// The first row they read; none for none. Read again only when a
    /// pick changes, as reading walks the whole file.
    preview: Option<StatementRow>,
}

/// Two forms are the same while they ask the same of the same Account:
/// the table read from one file stays as it was read.
impl PartialEq for ColumnsForm {
    fn eq(&self, other: &Self) -> bool {
        self.note_id == other.note_id
            && self.date == other.date
            && self.amount == other.amount
            && self.payee_out == other.payee_out
            && self.payee_in == other.payee_in
            && self.status == other.status
            && self.reference == other.reference
            && self.text == other.text
            && self.adding_text == other.adding_text
            && self.table.columns == other.table.columns
    }
}

impl ColumnsForm {
    /// The form for `table`, read for the Account `note_id` in
    /// `currency`, the header's suggestions picked.
    pub fn new(note_id: &str, currency: Option<String>, table: StatementTable) -> ColumnsForm {
        let at = |name: &str| table.columns.iter().position(|c| c == name);
        let suggested = &table.suggested;
        let pick = |name: &Option<String>| name.as_deref().and_then(at);
        let mut form = ColumnsForm {
            note_id: note_id.to_string(),
            currency,
            date: pick(&suggested.date),
            amount: pick(&suggested.amount),
            payee_out: pick(&suggested.payee_out),
            payee_in: pick(&suggested.payee_in),
            status: pick(&suggested.status),
            reference: pick(&suggested.reference),
            text: suggested
                .text
                .iter()
                .filter_map(|n| at(n.as_str()))
                .collect(),
            adding_text: false,
            table,
            columns: None,
            preview: None,
        };
        form.read();
        form
    }

    fn pick(&self, slot: Slot) -> Pick {
        match slot {
            Slot::Date => self.date,
            Slot::Amount => self.amount,
            Slot::PayeeOut => self.payee_out,
            Slot::PayeeIn => self.payee_in,
            Slot::Status => self.status,
            Slot::Reference => self.reference,
        }
    }

    fn pick_mut(&mut self, slot: Slot) -> &mut Pick {
        match slot {
            Slot::Date => &mut self.date,
            Slot::Amount => &mut self.amount,
            Slot::PayeeOut => &mut self.payee_out,
            Slot::PayeeIn => &mut self.payee_in,
            Slot::Status => &mut self.status,
            Slot::Reference => &mut self.reference,
        }
    }

    /// The header's name at `at`.
    fn named(&self, at: usize) -> Option<&str> {
        self.table.columns.get(at).map(String::as_str)
    }

    fn name(&self, slot: Slot) -> Option<&str> {
        self.pick(slot).and_then(|at| self.named(at))
    }

    /// Reads the columns picked and their first row again.
    fn read(&mut self) {
        let text: Vec<&str> = self.text.iter().filter_map(|at| self.named(*at)).collect();
        self.columns = match (self.name(Slot::Date), self.name(Slot::Amount)) {
            (Some(date), Some(amount)) => ImportColumns::of(
                date,
                amount,
                self.name(Slot::PayeeOut),
                self.name(Slot::PayeeIn),
                &text,
                self.name(Slot::Status),
                self.name(Slot::Reference),
            ),
            _ => None,
        };
        self.preview = self
            .columns
            .as_ref()
            .and_then(|columns| self.table.preview(columns));
    }

    /// Whether Import imports: a date and an amount picked, and a row
    /// that reads with them.
    pub fn ready(&self) -> bool {
        self.columns.is_some() && self.preview.is_some()
    }

    /// The rows the columns picked read, ready to import; none while
    /// [`ColumnsForm::ready`] is not.
    pub fn rows(&self) -> Option<StatementRows> {
        let columns = self.columns.as_ref().filter(|_| self.preview.is_some())?;
        Some(self.table.rows_with(columns))
    }

    /// The dialog's title, hint, rows of chips, the text's columns and
    /// the first row; its Cancel and Import are the window's.
    pub fn show(&mut self, ui: &mut Ui, t: &L10n) {
        let text = ui.visuals().text_color();
        let weak = ui.visuals().weak_text_color();
        design::dialog_title(ui, t.statement_columns_title());
        ui.label(RichText::new(t.statement_columns_hint()).color(text));
        // The dialog scrolls them when the window is too small, its
        // buttons staying under them (obf-1302).
        let mut changed = false;
        for slot in [Slot::Date, Slot::Amount, Slot::PayeeOut, Slot::PayeeIn] {
            changed |= self.column_row(ui, t, slot);
        }
        changed |= self.text_rows(ui, t);
        for slot in [Slot::Status, Slot::Reference] {
            changed |= self.column_row(ui, t, slot);
        }
        if changed {
            self.read();
        }
        ui.add_space(4.0);
        ui.label(RichText::new(t.statement_first_row()).strong());
        match &self.preview {
            None => {
                ui.label(RichText::new(t.statement_no_row()).color(weak));
            }
            Some(row) => {
                let currency = self.currency.as_deref();
                let what = [
                    Some(date_text(t, row.date)),
                    Some(signed_text(row.amount, currency, decimal_sign(t))),
                    row.payee.clone(),
                ]
                .into_iter()
                .flatten()
                .collect::<Vec<_>>()
                .join(" · ");
                ui.label(RichText::new(what).color(text));
                if let Some(said) = &row.text {
                    ui.label(RichText::new(said).color(weak));
                }
                if let Some(reference) = &row.reference {
                    let said = format!("{}: {reference}", t.statement_column_reference());
                    ui.label(RichText::new(said).color(weak));
                }
            }
        }
    }

    /// The words of `slot`.
    fn label(t: &L10n, slot: Slot) -> &'static str {
        match slot {
            Slot::Date => t.account_date(),
            Slot::Amount => t.account_amount(),
            Slot::PayeeOut => t.statement_column_payee_out(),
            Slot::PayeeIn => t.statement_column_payee_in(),
            Slot::Status => t.statement_column_status(),
            Slot::Reference => t.statement_column_reference(),
        }
    }

    /// One column: its name, "Choose a column" under it while a needed
    /// one is none, and its chips, heard with the column's name; whether
    /// a click picked another.
    fn column_row(&mut self, ui: &mut Ui, t: &L10n, slot: Slot) -> bool {
        let label = Self::label(t, slot);
        let optional = !matches!(slot, Slot::Date | Slot::Amount);
        let current = self.pick(slot);
        ui.label(RichText::new(label).strong());
        if !optional && current.is_none() {
            let weak = ui.visuals().weak_text_color();
            ui.label(RichText::new(t.statement_column_choose()).color(weak));
        }
        let mut picked = None;
        crate::pictograms::wrapped(ui, |ui| {
            ui.ctx().accesskit_node_builder(ui.unique_id(), |node| {
                node.set_role(egui::accesskit::Role::RadioGroup);
            });
            let none = optional.then(|| (None, t.statement_column_none()));
            let names = self
                .table
                .columns
                .iter()
                .enumerate()
                .map(|(at, name)| (Some(at), name.as_str()));
            for (value, words) in none.into_iter().chain(names) {
                let heard = format!("{label}: {words}");
                let chip = design::Chip::new(words)
                    .on(current == value)
                    .radio()
                    .said(&heard);
                if chip.show(ui).clicked() && current != value {
                    picked = Some(value);
                }
            }
        });
        let Some(value) = picked else {
            return false;
        };
        *self.pick_mut(slot) = value;
        true
    }

    /// The text (obf-1362): its columns in the order picked, each a chip
    /// whose ✕ takes it out, heard "Remove: …"; then "Add a text column",
    /// which offers the columns not in it, heard "Add a text column: …",
    /// a pick adding one at the end. Whether the text changed.
    fn text_rows(&mut self, ui: &mut Ui, t: &L10n) -> bool {
        ui.label(RichText::new(t.account_text()).strong());
        let mut removed = None;
        if !self.text.is_empty() {
            crate::pictograms::wrapped(ui, |ui| {
                for (place, at) in self.text.iter().enumerate() {
                    let Some(words) = self.named(*at) else {
                        continue;
                    };
                    let heard = format!("{}: {words}", t.remove());
                    let chip = design::Chip::new(words).closing().said(&heard);
                    if chip.show(ui).clicked() {
                        removed = Some(place);
                    }
                }
            });
        }
        let add = t.statement_column_text_add();
        let offered: Vec<usize> = (0..self.table.columns.len())
            .filter(|at| !self.text.contains(at))
            .collect();
        let mut added = None;
        if !offered.is_empty() {
            if design::text_button(ui, icons::ADD, add).clicked() {
                self.adding_text = !self.adding_text;
            }
            if self.adding_text {
                crate::pictograms::wrapped(ui, |ui| {
                    for at in &offered {
                        let Some(words) = self.named(*at) else {
                            continue;
                        };
                        let heard = format!("{add}: {words}");
                        if design::Chip::new(words).said(&heard).show(ui).clicked() {
                            added = Some(*at);
                        }
                    }
                });
            }
        }
        if let Some(place) = removed
            && place < self.text.len()
        {
            self.text.remove(place);
            return true;
        }
        let Some(at) = added else {
            return false;
        };
        self.text.push(at);
        self.adding_text = false;
        true
    }
}
