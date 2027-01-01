//! Payment cards (obf-1379, ADR 0093) on the desktop: a card lies on an
//! Account, with its number, expiry, name on it and security code. The
//! desktop has no autofill, so each part has a copy button. An Account's
//! page shows "Card" under its bank details: the number covered as
//! "•••• 4821" and the code as "••••" until their eye is clicked, as a
//! Login's password is, each copied by its button, the number as its
//! digits alone; both go off the clipboard after 30 seconds, as a
//! password does. The expiry is marked "Expired" once past; the number
//! where its check digit does not match. The pencil changes them in a
//! dialog; an Account without a card has "Add card…" there. The
//! Finances page's "Add card…" asks "New card", which makes the person's
//! own Account with the card. A card of the list says the masked number
//! and "Expired", never a secret. Copied says nothing (UI laws,
//! "Announcements").

use egui::{Id, RichText, Ui};
use oldbrainfix_core::account_notes::{AccountNote, CardDetails, account_currencies, cards};

use crate::app::{icon_button, name_field};
use crate::covered;
use crate::design;
use crate::icons;
use crate::l10n::L10n;
use crate::theme;

/// A part of a card a copy button puts on the clipboard; the handler
/// reads its value again, so no secret travels in an action.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CardPart {
    /// Its number, digits alone; a secret.
    Number,
    /// Its expiry, `MM/YY`.
    Expiry,
    /// The name on it.
    Name,
    /// Its security code; a secret.
    Code,
}

impl CardPart {
    /// Whether the part goes off the clipboard after 30 seconds, as a
    /// Login's password does.
    pub fn is_secret(self) -> bool {
        matches!(self, CardPart::Number | CardPart::Code)
    }

    /// The text of the part of `account`'s card a copy button puts on
    /// the clipboard; `None` where it has none.
    pub fn text_of(self, account: &AccountNote) -> Option<String> {
        let card = account.card.as_ref()?;
        match self {
            CardPart::Number => card.number.clone(),
            CardPart::Expiry => card.expiry.as_deref().map(cards::shown_expiry),
            CardPart::Name => card.name_on_card.clone(),
            CardPart::Code => card.code.clone(),
        }
    }
}

/// What the card section of an Account's page asked.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CardAsk {
    /// The pencil, or "Add card…" while it has none.
    Edit,
    /// A copy button.
    Copy(CardPart),
}

/// The masked number of `account`'s card and "Expired" once it is past,
/// `expired`, on one line under a card's balance; nothing while it has
/// neither. Never a secret.
pub fn card_line(ui: &mut Ui, t: &L10n, account: &AccountNote, expired: bool) {
    let masked = account.card.as_ref().and_then(|card| card.masked());
    if masked.is_none() && !expired {
        return;
    }
    let weak = ui.visuals().weak_text_color();
    crate::pictograms::wrapped(ui, |ui| {
        if let Some(masked) = masked {
            ui.label(RichText::new(masked).color(weak));
        }
        if expired {
            expired_mark(ui, t);
        }
    });
}

/// "Expired" in the error colour.
fn expired_mark(ui: &mut Ui, t: &L10n) {
    let error = ui.visuals().error_fg_color;
    ui.label(RichText::new(t.card_expired()).color(error));
}

/// "Check this number: …" in the error colour.
fn invalid_mark(ui: &mut Ui, t: &L10n) {
    let error = ui.visuals().error_fg_color;
    ui.add(egui::Label::new(RichText::new(t.card_number_invalid()).color(error)).wrap());
}

/// A secret part on the covered ground, kept at `key`: `covered_words`
/// until its eye shows `open_words`, selectable only then; the eye named
/// `show` or `hide`, then the copy button named `copy`; whether that was
/// clicked.
fn secret_row(
    ui: &mut Ui,
    (key, covered_words, open_words): (Id, String, &str),
    (show, hide, copy): (&str, &str, &str),
) -> bool {
    let text = ui.visuals().text_color();
    let open = covered::secret_shown(ui.ctx(), key);
    ui.horizontal(|ui| {
        let words = match open {
            true => open_words.to_string(),
            false => covered_words,
        };
        let ground = covered::ground(ui.visuals().dark_mode);
        let label = egui::Label::new(RichText::new(words).color(text).background_color(ground))
            .selectable(open);
        ui.add(label);
        let (eye, said) = match open {
            true => (icons::HIDE_SECRET, hide),
            false => (icons::SHOW_SECRET, show),
        };
        if icon_button(ui, eye, said, text).clicked() {
            covered::toggle_secret(ui.ctx(), key);
        }
        icon_button(ui, icons::COPY, copy, text).clicked()
    })
    .inner
}

/// A part shown openly with its copy button named `copy`, and `after` it
/// on the same line; whether the button was clicked.
fn open_row(ui: &mut Ui, words: &str, copy: &str, after: impl FnOnce(&mut Ui)) -> bool {
    let text = ui.visuals().text_color();
    ui.horizontal(|ui| {
        ui.label(RichText::new(words).color(text));
        after(ui);
        icon_button(ui, icons::COPY, copy, text).clicked()
    })
    .inner
}

/// The card of `account` on its page, headed "Card" as the phone's: its
/// number covered as "•••• 4821" with its eye, which shows it in groups
/// of four, and its copy button, marked where its check digit does not
/// match; its expiry, "Expired" beside it once `expired`; the name on
/// it; its code covered as "••••" with its eye; each with a copy button,
/// "—" for none. The pencil where this Device `changes` it. Without a
/// card, "Add card…" under the heading where it may be given one, else
/// nothing.
pub fn section(
    ui: &mut Ui,
    t: &L10n,
    account: &AccountNote,
    (changes, expired): (bool, bool),
) -> Option<CardAsk> {
    let weak = ui.visuals().weak_text_color();
    let text = ui.visuals().text_color();
    if account.card.is_none() && !changes {
        return None;
    }
    let mut asked = None;
    ui.add_space(8.0);
    ui.horizontal(|ui| {
        ui.label(RichText::new(t.account_card()).strong());
        if account.card.is_some()
            && changes
            && icon_button(ui, icons::EDIT, t.edit(), weak).clicked()
        {
            asked = Some(CardAsk::Edit);
        }
    });
    let Some(card) = &account.card else {
        if design::text_button(ui, icons::CREDIT_CARD, t.card_add()).clicked() {
            asked = Some(CardAsk::Edit);
        }
        return asked;
    };
    let none = |ui: &mut Ui| {
        ui.label(RichText::new("—").color(text));
    };
    let note = account.note_id.as_str();
    ui.label(RichText::new(t.card_number()).small().color(weak));
    match &card.number {
        Some(number) => {
            let key = covered::secret_key(ui, ("card number", note));
            let grouped = cards::grouped(number);
            let named = (
                t.card_show_number(),
                t.card_hide_number(),
                t.card_copy_number(),
            );
            if secret_row(ui, (key, cards::masked(number), &grouped), named) {
                asked = Some(CardAsk::Copy(CardPart::Number));
            }
            if !cards::is_luhn_valid(number) {
                invalid_mark(ui, t);
            }
        }
        None => none(ui),
    }
    ui.label(RichText::new(t.card_expiry()).small().color(weak));
    match &card.expiry {
        Some(expiry) => {
            let shown = cards::shown_expiry(expiry);
            let copied = open_row(ui, &shown, t.card_copy_expiry(), |ui| {
                if expired {
                    expired_mark(ui, t);
                }
            });
            if copied {
                asked = Some(CardAsk::Copy(CardPart::Expiry));
            }
        }
        None => none(ui),
    }
    ui.label(RichText::new(t.card_name_on_card()).small().color(weak));
    match &card.name_on_card {
        Some(name) => {
            if open_row(ui, name, t.card_copy_name(), |_| {}) {
                asked = Some(CardAsk::Copy(CardPart::Name));
            }
        }
        None => none(ui),
    }
    ui.label(RichText::new(t.card_code()).small().color(weak));
    match &card.code {
        Some(code) => {
            let key = covered::secret_key(ui, ("card code", note));
            let named = (t.card_show_code(), t.card_hide_code(), t.card_copy_code());
            // Dots of one length, so not even its length shows.
            if secret_row(ui, (key, cards::DOTS.to_string(), code), named) {
                asked = Some(CardAsk::Copy(CardPart::Code));
            }
        }
        None => none(ui),
    }
    asked
}

/// Why the dialog of a card took no Create or Save.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CardProblem {
    /// Nothing names the new card: no name, number or name on card.
    Nothing,
    /// The number has not 12 to 19 digits.
    Number,
    /// The expiry is no month and year.
    Expiry,
    /// The currency is no code.
    Currency,
}

/// What the dialog of a card holds as typed: for the Finances page's
/// "Add card…" without a `note`, with the new Account's name and
/// currency; for the pencil or "Add card…" of the Account `note`,
/// without.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CardForm {
    pub note: Option<String>,
    /// The new Account's name; empty for one named by its card.
    pub name: String,
    /// The new Account's currency as typed.
    pub currency: String,
    pub number: String,
    pub expiry: String,
    pub name_on_card: String,
    pub code: String,
    /// Whether the code shows in its field.
    pub code_shown: bool,
    /// What the last Create or Save found wrong.
    pub problems: Vec<CardProblem>,
}

impl CardForm {
    /// "New card" of the Finances page, its currency ready with `code`,
    /// the one of this Device's region.
    pub fn adding(code: &str) -> CardForm {
        CardForm {
            note: None,
            name: String::new(),
            currency: code.to_string(),
            number: String::new(),
            expiry: String::new(),
            name_on_card: String::new(),
            code: String::new(),
            code_shown: false,
            problems: Vec::new(),
        }
    }

    /// The card of the Account `account` to change, or to give it one:
    /// its number in groups of four, its expiry `MM/YY`, the name on it
    /// and its code.
    pub fn editing(account: &AccountNote) -> CardForm {
        let card = account.card.clone().unwrap_or_default();
        CardForm {
            note: Some(account.note_id.clone()),
            name: String::new(),
            currency: String::new(),
            number: card
                .number
                .as_deref()
                .map(cards::grouped)
                .unwrap_or_default(),
            expiry: card
                .expiry
                .as_deref()
                .map(cards::shown_expiry)
                .unwrap_or_default(),
            name_on_card: card.name_on_card.unwrap_or_default(),
            code: card.code.unwrap_or_default(),
            code_shown: false,
            problems: Vec::new(),
        }
    }

    /// Whether it makes a new Account.
    pub fn adds(&self) -> bool {
        self.note.is_none()
    }

    /// The new Account's currency code typed; `None` for none.
    pub fn currency_code(&self) -> Option<String> {
        account_currencies::code_of(&self.currency)
    }

    /// Finds what keeps Create or Save from taking it, kept in
    /// `problems`; whether nothing does. A number whose check digit does
    /// not match is taken.
    pub fn check(&mut self) -> bool {
        let mut problems = Vec::new();
        let number = self.number.trim();
        let named = !self.name.trim().is_empty()
            || !number.is_empty()
            || !one_line(&self.name_on_card).is_empty();
        if self.adds() && !named {
            problems.push(CardProblem::Nothing);
        }
        if !number.is_empty() && cards::number_of(number).is_none() {
            problems.push(CardProblem::Number);
        }
        let expiry = self.expiry.trim();
        if !expiry.is_empty() && cards::expiry_of(expiry).is_none() {
            problems.push(CardProblem::Expiry);
        }
        if self.adds() && self.currency_code().is_none() {
            problems.push(CardProblem::Currency);
        }
        self.problems = problems;
        self.problems.is_empty()
    }

    /// The card as typed, for the core, each part on one line.
    pub fn details(&self) -> CardDetails {
        CardDetails {
            number: Some(self.number.clone()),
            expiry: Some(self.expiry.clone()),
            name_on_card: Some(one_line(&self.name_on_card)),
            code: Some(one_line(&self.code)),
        }
    }

    /// Whether the last Create or Save found `problem`.
    fn has(&self, problem: CardProblem) -> bool {
        self.problems.contains(&problem)
    }

    /// Forgets what the last Create or Save found wrong with `problem`,
    /// and that nothing named the card, once a field is typed into.
    fn typed(&mut self, problem: Option<CardProblem>) {
        self.problems
            .retain(|p| *p != CardProblem::Nothing && Some(*p) != problem);
    }
}

/// `typed` on one line, trimmed.
fn one_line(typed: &str) -> String {
    typed.replace(['\r', '\n'], " ").trim().to_string()
}

/// What a click in the dialog of a card asked.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CardFormAsk {
    Cancel,
    Done,
}

/// The dialog of `form`: "New card" with its name and currency first, or
/// "Card"; the number, marked as typed where its check digit does not
/// match; the expiry; the name on the card; the code masked, its eye
/// showing it; what the last Create or Save found wrong under its field;
/// Cancel and Create or Save. `focus` gives the first field the
/// keyboard.
pub fn dialog(ui: &mut Ui, t: &L10n, form: &mut CardForm, focus: bool) -> Option<CardFormAsk> {
    let adds = form.adds();
    let title = match adds {
        true => t.card_new(),
        false => t.account_card(),
    };
    design::dialog_title(ui, title);
    let error = ui.visuals().error_fg_color;
    let wrong = |ui: &mut Ui, words: &str| {
        ui.add(egui::Label::new(RichText::new(words).color(error)).wrap());
    };
    let mut first = true;
    if adds {
        let name = field(ui, ("name", t.card_title()), &mut form.name);
        if focus {
            name.request_focus();
        }
        if name.changed() {
            form.typed(None);
        }
        let currency = field(ui, ("currency", t.account_currency()), &mut form.currency);
        if currency.changed() {
            form.typed(Some(CardProblem::Currency));
        }
        if form.has(CardProblem::Currency) {
            wrong(ui, t.account_currency_invalid());
        }
        first = false;
    }
    let number = field(ui, ("number", t.card_number()), &mut form.number);
    if focus && first {
        number.request_focus();
    }
    if number.changed() {
        form.typed(Some(CardProblem::Number));
    }
    if form.has(CardProblem::Nothing) {
        wrong(ui, t.card_nothing());
    } else if form.has(CardProblem::Number) {
        wrong(ui, t.card_number_bad());
    } else if cards::number_of(&form.number).is_some_and(|n| !cards::is_luhn_valid(&n)) {
        // Marked as typed, never refused.
        invalid_mark(ui, t);
    }
    let expiry = field(ui, ("expiry", t.card_expiry()), &mut form.expiry);
    if expiry.changed() {
        form.typed(Some(CardProblem::Expiry));
    }
    if form.has(CardProblem::Expiry) {
        wrong(ui, t.card_expiry_bad());
    }
    let on_card = ("name on card", t.card_name_on_card());
    if field(ui, on_card, &mut form.name_on_card).changed() {
        form.typed(None);
    }
    let text = ui.visuals().text_color();
    ui.label(RichText::new(t.card_code()).color(text));
    let code = ui
        .horizontal(|ui| {
            let masked = !form.code_shown;
            let code = field_only(ui, ("code", t.card_code()), &mut form.code, masked);
            let (eye, said) = match form.code_shown {
                true => (icons::HIDE_SECRET, t.card_hide_code()),
                false => (icons::SHOW_SECRET, t.card_show_code()),
            };
            if icon_button(ui, eye, said, text).clicked() {
                form.code_shown = !form.code_shown;
            }
            code
        })
        .inner;
    if code.changed() {
        form.typed(None);
    }
    let mut asked = None;
    crate::dialog_box::buttons(ui, |ui| {
        if design::row_button(ui, icons::CLOSE, t.cancel()).clicked() {
            asked = Some(CardFormAsk::Cancel);
        }
        let (icon, done) = match adds {
            true => (icons::ADD, t.create()),
            false => (icons::SAVE_FILE, t.save()),
        };
        if theme::main_action(ui, true, icon, done) {
            asked = Some(CardFormAsk::Done);
        }
    });
    asked
}

/// How wide the code's field is, its eye beside it.
const CODE_WIDTH: f32 = 160.0;

/// One field of the dialog: `label` over the field of `value`, `name`
/// its id.
fn field(ui: &mut Ui, (name, label): (&str, &str), value: &mut String) -> egui::Response {
    let text = ui.visuals().text_color();
    ui.label(RichText::new(label).color(text));
    let field = ui.add(
        theme::field(ui, value)
            .id(Id::unique(("payment card", name)))
            .text_color(text)
            .desired_width(f32::INFINITY),
    );
    name_field(ui, &field, label);
    field
}

/// The code's field without its label, masked where `masked`, a screen
/// reader then getting no character of it.
fn field_only(
    ui: &mut Ui,
    (name, label): (&str, &str),
    value: &mut String,
    masked: bool,
) -> egui::Response {
    let text = ui.visuals().text_color();
    let field = ui.add(
        theme::field(ui, value)
            .id(Id::unique(("payment card", name)))
            .text_color(text)
            .password(masked)
            .desired_width(CODE_WIDTH),
    );
    name_field(ui, &field, label);
    field
}
