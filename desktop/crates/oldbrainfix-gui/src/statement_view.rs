//! "Import statement" on an Account's page (obf-1247, ADR 0080), as the
//! phone's `account_statements_view.dart` has it: the Import columns of
//! a CSV statement asked in a dialog over the Note dialog, and what an
//! import says at the top. Picking and reading the file, and the import
//! itself, are the window's ([`crate::App`]).
//!
//! The dialog holds the hint, then Date, Amount, Payee and Text, each a
//! wrapping row of choice chips of the header's names (UI laws, Desktop,
//! "The control may stand beside its text"), the header's suggestions
//! picked first, Payee and Text with "None"; under them the first row as
//! it would be imported, or that none reads. Import waits for a date, an
//! amount and a row that reads.

use egui::{RichText, ScrollArea, Ui};
use oldbrainfix_core::account_statements::{
    ImportColumns, StatementImport, StatementRow, StatementRows, StatementTable,
};

use crate::account_view::{date_text, signed_text};
use crate::design;
use crate::l10n::L10n;
use crate::tally_view::decimal_sign;

/// What an import `done` into an Account in `currency` says at the top,
/// as the phone's `statementSaid`: how many came in, were already there
/// and did not read; nothing at all coming in said so, naming the
/// statement's other currency when that is why.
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
    if !done.added.is_empty() {
        return parts.join(", ");
    }
    if done.skipped == 0 {
        return match (&done.other_currency, currency) {
            (Some(other), Some(keeps)) => t.statement_other_currency(other, keeps),
            _ => t.statement_none_read().to_string(),
        };
    }
    t.statement_nothing(&parts.join(", "))
}

/// The four columns, in the dialog's order.
const DATE: usize = 0;
const AMOUNT: usize = 1;
const PAYEE: usize = 2;
const TEXT: usize = 3;

/// The Import columns asked of a CSV statement for the Account
/// `note_id`, as picked so far.
#[derive(Debug, Clone)]
pub struct ColumnsForm {
    pub note_id: String,
    /// The Account's currency, for the amount of the first row.
    currency: Option<String>,
    table: StatementTable,
    /// The column picked for the date, the amount, the payee and the
    /// text, each by its place among the header's names; none for none.
    picks: [Option<usize>; 4],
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
            && self.picks == other.picks
            && self.table.columns == other.table.columns
    }
}

impl ColumnsForm {
    /// The form for `table`, read for the Account `note_id` in
    /// `currency`, the header's suggestions picked.
    pub fn new(note_id: &str, currency: Option<String>, table: StatementTable) -> ColumnsForm {
        let at = |name: &Option<String>| {
            name.as_ref()
                .and_then(|name| table.columns.iter().position(|c| c == name))
        };
        let suggested = &table.suggested;
        let picks = [
            at(&suggested.date),
            at(&suggested.amount),
            at(&suggested.payee),
            at(&suggested.text),
        ];
        let mut form = ColumnsForm {
            note_id: note_id.to_string(),
            currency,
            table,
            picks,
            columns: None,
            preview: None,
        };
        form.read();
        form
    }

    fn name(&self, column: usize) -> Option<&str> {
        let at = self.picks.get(column).copied().flatten()?;
        self.table.columns.get(at).map(String::as_str)
    }

    /// Reads the columns picked and their first row again.
    fn read(&mut self) {
        self.columns = match (self.name(DATE), self.name(AMOUNT)) {
            (Some(date), Some(amount)) => {
                ImportColumns::of(date, amount, self.name(PAYEE), self.name(TEXT))
            }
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

    /// The dialog's title, hint, four rows of chips and first row; its
    /// Cancel and Import are the window's.
    pub fn show(&mut self, ui: &mut Ui, t: &L10n) {
        let text = ui.visuals().text_color();
        let weak = ui.visuals().weak_text_color();
        design::dialog_title(ui, t.statement_columns_title());
        ui.label(RichText::new(t.statement_columns_hint()).color(text));
        // As high as the window allows, the title, the first row and the
        // buttons around it.
        let high = (ui.ctx().content_rect().height() - 280.0).max(200.0);
        let mut changed = false;
        ScrollArea::vertical()
            .id_salt("statement columns")
            .max_height(high)
            .show(ui, |ui| {
                for column in [DATE, AMOUNT, PAYEE, TEXT] {
                    changed |= self.column_row(ui, t, column);
                }
            });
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
            }
        }
    }

    /// One column: its name, "Choose a column" under it while a needed
    /// one is none, and its chips, heard with the column's name; whether
    /// a click picked another.
    fn column_row(&mut self, ui: &mut Ui, t: &L10n, column: usize) -> bool {
        let label = match column {
            DATE => t.account_date(),
            AMOUNT => t.account_amount(),
            PAYEE => t.account_payee(),
            _ => t.account_text(),
        };
        let optional = column == PAYEE || column == TEXT;
        let current = self.picks.get(column).copied().flatten();
        ui.label(RichText::new(label).strong());
        if !optional && current.is_none() {
            let weak = ui.visuals().weak_text_color();
            ui.label(RichText::new(t.statement_column_choose()).color(weak));
        }
        let mut picked = None;
        ui.horizontal_wrapped(|ui| {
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
        if let Some(slot) = self.picks.get_mut(column) {
            *slot = value;
        }
        true
    }
}
