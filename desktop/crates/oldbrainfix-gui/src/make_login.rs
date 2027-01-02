//! "Make a Login" on the desktop (obf-1287), as the phone's: the dialog
//! that makes a plain Note a Login with the web address, the username
//! and the password picked among the Note's lines or typed. Each field
//! is an editable combo box: a field to type into and beside it a button
//! whose list offers every line of the Note ([`logins::login_lines`]), a
//! line picked putting in the value its label fills
//! ([`logins::login_line_value`]). The fields start on what the Kind
//! badge fills them with ([`logins::login_of_text`]), else empty.

use egui::{Id, RichText, Ui};
use oldbrainfix_core::logins::{self, keys};
use oldbrainfix_core::notes::Notes;
use oldbrainfix_core::text_format;
use oldbrainfix_core::{Result, Store};

use crate::app::{name_field, step_button};
use crate::design;
use crate::icons;
use crate::l10n::L10n;
use crate::theme;

/// What "Make a Login" holds for the plain Note `note` (obf-1287): the
/// lines it offers and what each field holds, as typed or picked.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct MakeLoginForm {
    pub note: String,
    pub lines: Vec<String>,
    pub address: String,
    pub username: String,
    pub password: String,
}

impl MakeLoginForm {
    /// The form for the Note `note_id` as its text is stored: each field
    /// on what the Kind badge would fill it with, else empty; `None`
    /// when there is no such Note.
    pub fn of(store: &Store, note_id: &str) -> Result<Option<MakeLoginForm>> {
        let Some(note) = Notes::new(store).by_id(note_id)? else {
            return Ok(None);
        };
        let markdown = note.text_format == text_format::MARKDOWN;
        let made = logins::login_of_text(&note.text, markdown);
        Ok(Some(MakeLoginForm {
            note: note.id,
            lines: logins::login_lines(&note.text, markdown),
            address: made.addresses.first().cloned().unwrap_or_default(),
            username: made.username.unwrap_or_default(),
            password: made.password.unwrap_or_default(),
        }))
    }
}

/// What a click in the dialog asked.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum MakeLoginAsk {
    Cancel,
    Create,
}

/// The dialog of `form` (obf-1287): its title and line, the three combo
/// boxes, then Cancel and Create, which Ctrl+Enter also runs; `focus`
/// gives the first field the keyboard.
pub fn dialog(
    ui: &mut Ui,
    t: &L10n,
    form: &mut MakeLoginForm,
    focus: bool,
) -> Option<MakeLoginAsk> {
    design::dialog_title(ui, t.make_login_title());
    let text = ui.visuals().text_color();
    ui.label(RichText::new(t.make_login_text()).color(text));
    let lines = &form.lines;
    let address = combo_box(
        ui,
        t,
        ("address", t.make_login_address(), keys::ADDRESSES),
        &mut form.address,
        lines,
    );
    if focus {
        address.request_focus();
    }
    combo_box(
        ui,
        t,
        ("username", t.login_username(), keys::USERNAME),
        &mut form.username,
        lines,
    );
    combo_box(
        ui,
        t,
        ("password", t.login_password(), keys::PASSWORD),
        &mut form.password,
        lines,
    );
    let mut asked = None;
    crate::dialog_box::buttons(ui, |ui| {
        if design::row_button(ui, icons::CLOSE, t.cancel()).clicked() {
            asked = Some(MakeLoginAsk::Cancel);
        }
        if theme::main_action(ui, true, icons::ADD, t.create()) {
            asked = Some(MakeLoginAsk::Create);
        }
    });
    asked
}

/// One combo box of the dialog (obf-1287): `label` over the field of
/// `value`, `name` its id, and beside it the button whose list offers
/// every line of `lines`, a click putting in the value the line gives
/// the field `field`. The field's response.
fn combo_box(
    ui: &mut Ui,
    t: &L10n,
    (name, label, field): (&str, &str, &str),
    value: &mut String,
    lines: &[String],
) -> egui::Response {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    ui.label(RichText::new(label).color(text));
    ui.horizontal(|ui| {
        let usual = 24.0 + ui.spacing().item_spacing.x;
        let list_width = crate::pictograms::beside(ui, t.make_login_lines(), usual);
        let edit = ui.add(
            theme::field(ui, value)
                .id(Id::unique(("make login", name)))
                .text_color(text)
                .desired_width((ui.available_width() - list_width).max(0.0)),
        );
        name_field(ui, &edit, label);
        let said = t.make_login_lines();
        let list = step_button(ui, (icons::ARROW_DROP_DOWN, said, said), true, text);
        let whole = edit.rect.union(list.rect);
        egui::Popup::menu(&list)
            .anchor(whole)
            .width(whole.width())
            .accessible_name(said)
            .close_behavior(egui::PopupCloseBehavior::CloseOnClickOutside)
            .show(|ui| {
                if lines.is_empty() {
                    ui.label(RichText::new(t.login_empty()).small().color(weak));
                }
                egui::ScrollArea::vertical()
                    .max_height(LINES_HEIGHT)
                    .show(ui, |ui| {
                        for line in lines {
                            let row = egui::Button::selectable(
                                false,
                                RichText::new(line.as_str()).color(text),
                            )
                            .min_size(egui::vec2(ui.available_width(), 0.0));
                            let words = line.as_str();
                            if crate::alt_keys::add(ui, row, icons::SHORT_TEXT, words, text)
                                .clicked()
                            {
                                *value = logins::login_line_value(line, field);
                                ui.close();
                            }
                        }
                    });
            });
        edit
    })
    .inner
}

/// How tall the list of a combo box grows before it scrolls.
const LINES_HEIGHT: f32 = 240.0;
