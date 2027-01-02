//! Bank accounts (obf-1363, ADR 0092) on the desktop, as the phone's
//! `bank_accounts_view.dart`: a bank account is an Account a Person holds
//! by the Relation Holds. A Person's page lists those it holds under
//! "Bank accounts", each by its name, a click opening it, with its IBAN
//! in groups of four, marked where its check fails, and a button copying
//! it without spaces; copied says nothing (UI laws, "Announcements").
//! "Add bank account…" asks "New bank account": the bank, the IBAN, the
//! BIC and the holder, ready with the Person's name, refused only while
//! all four are empty. An Account's page shows "Account details" above its
//! balance: its IBAN, BIC and holder, the pencil changing them in the
//! same dialog without the bank; the switch Mine; and, while it has no
//! currency, "Currency", which gives it one once. Its card and page name
//! who holds it: "Held by Anna Weber".

use std::collections::HashSet;

use egui::accesskit::Role;
use egui::{Id, RichText, Sense, Ui, WidgetInfo};
use oldbrainfix_core::account_notes::{self, AccountDetails, AccountNote, AccountNotes, ibans};
use oldbrainfix_core::app_link::AppLink;
use oldbrainfix_core::{Notes, Result, Store};

use crate::app::{icon_button, name_field};
use crate::design;
use crate::icons;
use crate::l10n::L10n;
use crate::text_marks_view;
use crate::theme;

/// One Account a Person holds, as the Person's page lists it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct HeldRow {
    pub note_id: String,
    /// Its first line with words.
    pub name: String,
    /// Its IBAN, [`ibans::compact`]; `None` for none.
    pub iban: Option<String>,
}

/// The Accounts a Person holds and whether this Device may add one.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct HeldShown {
    pub accounts: Vec<HeldRow>,
    pub adds: bool,
}

/// The Accounts the Person `person_id` holds, Mine or not, and whether
/// this Device may add one to it. The desktop has no Area Locks, so
/// nothing is closed.
pub fn held_of(store: &Store, person_id: &str) -> Result<HeldShown> {
    let accounts = AccountNotes::new(store);
    let rows = accounts
        .accounts_held_by(person_id, &HashSet::new())?
        .into_iter()
        .map(|held| HeldRow {
            name: crate::app_links::name_of(&held.note),
            note_id: held.note.id,
            iban: held.account.iban,
        })
        .collect();
    Ok(HeldShown {
        accounts: rows,
        adds: accounts.may_add_bank_account(person_id)?,
    })
}

/// The names of the Persons holding the Account `note_id`, those with a
/// name, in the order the core gives them; the desktop has no Area
/// Locks, so nothing is closed.
pub fn holder_names(store: &Store, note_id: &str) -> Result<Vec<String>> {
    Ok(AccountNotes::new(store)
        .holders_of(note_id, &HashSet::new())?
        .into_iter()
        .map(|holder| holder.name)
        .filter(|name| !name.is_empty())
        .collect())
}

/// "Held by Anna Weber" of `names`, joined by commas; `None` for none.
pub fn held_by(t: &L10n, names: &[String]) -> Option<String> {
    match names.is_empty() {
        true => None,
        false => Some(t.bank_account_held_by(&names.join(", "))),
    }
}

/// The IBAN `iban` in groups of four with the button copying it without
/// spaces beside it, and under it the mark where its check fails;
/// whether the button was clicked.
fn iban_row(ui: &mut Ui, t: &L10n, iban: &str) -> bool {
    let text = ui.visuals().text_color();
    let copied = ui
        .horizontal(|ui| {
            ui.label(RichText::new(ibans::grouped(iban)).color(text));
            icon_button(ui, icons::COPY, t.bank_account_copy_iban(), text).clicked()
        })
        .inner;
    if !ibans::is_valid(iban) {
        invalid_mark(ui, t);
    }
    copied
}

/// "Check this IBAN: …" in the error colour.
fn invalid_mark(ui: &mut Ui, t: &L10n) {
    let error = ui.visuals().error_fg_color;
    ui.add(egui::Label::new(RichText::new(t.bank_account_iban_invalid()).color(error)).wrap());
}

/// What the bank accounts of a Person's page asked.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum HeldAsk {
    /// Puts this IBAN, without spaces, on the clipboard.
    Copy(String),
    /// "Add bank account…".
    Add,
}

/// The bank accounts the Person `person` holds, `shown`, headed "Bank
/// accounts": each by its name, which a click opens as an app link
/// does, with its IBAN; then "Add bank account…" where this Device may
/// add one. Nothing while there is neither.
pub fn person_section(ui: &mut Ui, t: &L10n, person: &str, shown: &HeldShown) -> Option<HeldAsk> {
    if shown.accounts.is_empty() && !shown.adds {
        return None;
    }
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let mut asked = None;
    ui.add_space(8.0);
    ui.label(RichText::new(t.bank_accounts()).strong().color(weak));
    for row in &shown.accounts {
        ui.horizontal_top(|ui| {
            icons::show(ui, icons::ACCOUNT, 20.0, weak);
            ui.vertical(|ui| {
                let name = ui.add(egui::Label::new(RichText::new(&row.name).color(text)).wrap());
                // The click over its name alone, so the copy button takes
                // its own; its id holds the layer, as a Relation's row.
                let id = Id::unique(("bank account", ui.layer_id(), person, &row.note_id));
                let click = ui.interact(name.rect, id, Sense::click());
                click.widget_info(|| WidgetInfo::labeled(Role::Link, true, &row.name));
                if click
                    .on_hover_cursor(egui::CursorIcon::PointingHand)
                    .clicked()
                {
                    text_marks_view::hand_app_link(ui.ctx(), AppLink::Note(row.note_id.clone()));
                }
                if let Some(iban) = &row.iban
                    && iban_row(ui, t, iban)
                {
                    asked = Some(HeldAsk::Copy(iban.clone()));
                }
            });
        });
    }
    if shown.adds {
        let add = design::text_button(ui, icons::ADD, t.bank_account_add());
        crate::spotlight::anchor(ui, "note-person-bank-accounts", add.rect);
        if add.clicked() {
            asked = Some(HeldAsk::Add);
        }
    }
    asked
}

/// What the bank details of an Account's page asked.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum DetailsAsk {
    /// The pencil: change the IBAN, BIC and holder.
    Edit,
    /// Puts this IBAN, without spaces, on the clipboard.
    Copy(String),
    /// Mine switched on or off.
    Mine(bool),
    /// "Currency": give it one.
    Currency,
}

/// The bank details of `account` on its page, headed "Account details": its
/// IBAN, BIC and holder, "—" for none, the pencil where this Device
/// `changes` them; the switch Mine with its line, greyed where it may
/// not; and "Currency" while it `gives_currency`.
pub fn details(
    ui: &mut Ui,
    t: &L10n,
    account: &AccountNote,
    (changes, gives_currency): (bool, bool),
) -> Option<DetailsAsk> {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let mut asked = None;
    ui.horizontal(|ui| {
        ui.label(RichText::new(t.account_details()).strong());
        if changes && icon_button(ui, icons::EDIT, t.edit(), weak).clicked() {
            asked = Some(DetailsAsk::Edit);
        }
    });
    ui.label(RichText::new(t.bank_account_iban()).small().color(weak));
    match &account.iban {
        Some(iban) => {
            if iban_row(ui, t, iban) {
                asked = Some(DetailsAsk::Copy(iban.clone()));
            }
        }
        None => {
            ui.label(RichText::new("—").color(text));
        }
    }
    for (label, value) in [
        (t.bank_account_bic(), &account.bic),
        (t.bank_account_holder(), &account.holder),
    ] {
        ui.label(RichText::new(label).small().color(weak));
        ui.label(RichText::new(value.as_deref().unwrap_or("—")).color(text));
    }
    let mut mine = account.is_mine;
    let words = RichText::new(t.account_mine()).color(text);
    let switched = ui
        .add_enabled_ui(changes, |ui| theme::checkbox(ui, &mut mine, words))
        .inner;
    if switched.changed() {
        asked = Some(DetailsAsk::Mine(mine));
    }
    ui.label(RichText::new(t.account_mine_detail()).small().color(weak));
    if gives_currency && design::text_button(ui, icons::CURRENCY, t.account_currency()).clicked() {
        asked = Some(DetailsAsk::Currency);
    }
    asked
}

/// What the dialog of a bank account holds as typed: for "Add bank
/// account…" of the Person `note`, with the bank's name, `bank`; for the
/// pencil of the Account `note`, without.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct BankForm {
    pub note: String,
    /// The bank's name, the new Account's name; `None` for the pencil.
    pub bank: Option<String>,
    pub iban: String,
    pub bic: String,
    pub holder: String,
    /// Whether the last Create found every field empty.
    pub nothing: bool,
}

impl BankForm {
    /// "New bank account" of the Person `person_id`, its holder ready
    /// with the Person's name; `None` where this Device may not add one.
    pub fn adding(store: &Store, person_id: &str) -> Result<Option<BankForm>> {
        if !AccountNotes::new(store).may_add_bank_account(person_id)? {
            return Ok(None);
        }
        let Some(person) = Notes::new(store).by_id(person_id)? else {
            return Ok(None);
        };
        Ok(Some(BankForm {
            note: person_id.to_string(),
            bank: Some(String::new()),
            iban: String::new(),
            bic: String::new(),
            holder: account_notes::holder_name(&person),
            nothing: false,
        }))
    }

    /// The pencil of the Account `account`: its IBAN in groups of four,
    /// its BIC and its holder.
    pub fn editing(account: &AccountNote) -> BankForm {
        BankForm {
            note: account.note_id.clone(),
            bank: None,
            iban: ibans::grouped(account.iban.as_deref().unwrap_or("")),
            bic: account.bic.clone().unwrap_or_default(),
            holder: account.holder.clone().unwrap_or_default(),
            nothing: false,
        }
    }

    /// The holder typed on one line, trimmed.
    fn holder_line(&self) -> String {
        self.holder.replace(['\r', '\n'], " ").trim().to_string()
    }

    /// Whether "New bank account" holds nothing to make an Account of:
    /// every field empty. The pencil's never does.
    pub fn is_empty(&self) -> bool {
        self.bank.as_deref().is_some_and(|bank| {
            bank.trim().is_empty()
                && ibans::compact(&self.iban).is_empty()
                && ibans::compact(&self.bic).is_empty()
                && self.holder_line().is_empty()
        })
    }

    /// The bank details as typed, for the core.
    pub fn details(&self) -> AccountDetails {
        AccountDetails {
            iban: Some(self.iban.clone()),
            bic: Some(self.bic.clone()),
            holder: Some(self.holder_line()),
        }
    }
}

/// What a click in the dialog of a bank account asked.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum BankAsk {
    Cancel,
    Done,
}

/// The dialog of `form`: "New bank account" with the bank first, or
/// "Account details"; the IBAN, marked as typed where its check fails, or
/// "Type an IBAN, …" after a Create that found every field empty; the
/// BIC and the holder; Cancel and Create or Save, which Ctrl+Enter also
/// runs. `focus` gives the first field the keyboard.
pub fn dialog(ui: &mut Ui, t: &L10n, form: &mut BankForm, focus: bool) -> Option<BankAsk> {
    let adds = form.bank.is_some();
    let title = match adds {
        true => t.bank_account_new(),
        false => t.account_details(),
    };
    design::dialog_title(ui, title);
    let mut typed = false;
    let mut first = true;
    if let Some(bank) = form.bank.as_mut() {
        let field = field(ui, ("bank", t.bank_account_bank()), bank);
        if focus {
            field.request_focus();
        }
        typed |= field.changed();
        first = false;
    }
    let iban = field(ui, ("iban", t.bank_account_iban()), &mut form.iban);
    if focus && first {
        iban.request_focus();
    }
    typed |= iban.changed();
    let compact = ibans::compact(&form.iban);
    if form.nothing {
        let error = ui.visuals().error_fg_color;
        ui.label(RichText::new(t.bank_account_nothing()).color(error));
    } else if !compact.is_empty() && !ibans::is_valid(&compact) {
        invalid_mark(ui, t);
    }
    typed |= field(ui, ("bic", t.bank_account_bic()), &mut form.bic).changed();
    typed |= field(ui, ("holder", t.bank_account_holder()), &mut form.holder).changed();
    // An answer about nothing typed goes once something is.
    if typed {
        form.nothing = false;
    }
    let mut asked = None;
    crate::dialog_box::buttons(ui, |ui| {
        if design::row_button(ui, icons::CLOSE, t.cancel()).clicked() {
            asked = Some(BankAsk::Cancel);
        }
        let (icon, done) = match adds {
            true => (icons::ADD, t.create()),
            false => (icons::SAVE_FILE, t.save()),
        };
        if theme::main_action(ui, true, icon, done) {
            asked = Some(BankAsk::Done);
        }
    });
    asked
}

/// One field of the dialog: `label` over the field of `value`, `name`
/// its id.
fn field(ui: &mut Ui, (name, label): (&str, &str), value: &mut String) -> egui::Response {
    let text = ui.visuals().text_color();
    ui.label(RichText::new(label).color(text));
    let field = ui.add(
        theme::field(ui, value)
            .id(Id::unique(("bank account", name)))
            .text_color(text)
            .desired_width(f32::INFINITY),
    );
    name_field(ui, &field, label);
    field
}
