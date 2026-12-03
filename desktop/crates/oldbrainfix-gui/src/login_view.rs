//! Logins on the desktop (obf-1195, ADR 0064): the fields of a Login in
//! the Note dialog and a Note's own window, under its name and
//! description as every kind's content (#188), and what its card shows.
//! Its addresses, a web address a click opens; its username, copied with
//! a click; its password covered, an eye showing it until it is not drawn
//! for a frame or its window is in the background, as covered text
//! (obf-1190), copied for [`CLIPBOARD_SECONDS`], and made by the
//! generator beside it; whether it holds a one-time code and a passkey.
//! What is typed into a field is written once the field is left or the
//! Note is, never a key at a time: each write is a row of the Note's
//! History, the password's with the value it had.

use egui::{Id, RichText, TextEdit, Ui};
use oldbrainfix_core::logins::{self, Login, Logins, PasswordRules, keys};
use oldbrainfix_core::{Result, Store};

use crate::app::{icon_button, name_field};
use crate::covered;
use crate::icons;
use crate::l10n::L10n;
use crate::theme;

/// How long a password copied stays on the clipboard, in seconds
/// (obf-1195): cleared then, if it still holds it.
pub const CLIPBOARD_SECONDS: f64 = 30.0;

/// The Login of the Note open, and whether this Device may change it:
/// its fields and back to a plain Note.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LoginShown {
    pub login: Login,
    pub changes: bool,
}

/// The Login the Note `note_id` is, as its page shows it; `None` while it
/// is none.
pub fn read(store: &Store, note_id: &str) -> Result<Option<LoginShown>> {
    let logins = Logins::new(store);
    let Some(login) = logins.by_note(note_id)? else {
        return Ok(None);
    };
    let changes = logins.may_change(note_id)?;
    Ok(Some(LoginShown { login, changes }))
}

/// What a Login's card shows under its name (obf-1195): its username and
/// its first address, never a secret.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct LoginCard {
    pub username: Option<String>,
    pub address: Option<String>,
}

/// What the card of the Note `note_id` shows of it while it is a Login.
pub fn card_of(store: &Store, note_id: &str) -> Result<Option<LoginCard>> {
    Ok(Logins::new(store).by_note(note_id)?.map(|login| LoginCard {
        username: login.username,
        address: login
            .addresses
            .first()
            .map(String::as_str)
            .map(shown_address),
    }))
}

/// What a Login's page asks of the window.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum LoginAsk {
    /// Writes what is typed into its fields: one was left, or the
    /// generator filled the password.
    Keep,
    /// Puts its username on the clipboard.
    CopyUsername,
    /// Puts its password on the clipboard for [`CLIPBOARD_SECONDS`].
    CopyPassword,
    /// Opens a web address in the browser.
    Open(String),
}

/// What is typed into the fields of the Login open, and the Login as it
/// was stored when they were filled; the generator's rules with them.
#[derive(Debug, Clone, Default)]
pub struct Typed {
    from: Option<Login>,
    pub username: String,
    pub password: String,
    /// The addresses, one a line.
    pub addresses: String,
    pub rules: PasswordRules,
}

/// A Login's username, password and addresses as its fields hold them.
fn values(login: &Login) -> (String, String, String) {
    (
        login.username.clone().unwrap_or_default(),
        login.password.clone().unwrap_or_default(),
        login.addresses.join("\n"),
    )
}

/// `typed` on one line: a line break pasted in goes.
fn one_line(typed: &str) -> String {
    typed.replace(['\r', '\n'], "")
}

impl Typed {
    /// Follows `login`, the Login open as stored now: another Note's
    /// fills the fields anew; the same one stored otherwise meanwhile, by
    /// a save or a sync, fills those not typed into; none empties them.
    pub fn follow(&mut self, login: Option<&Login>) {
        let Some(login) = login else {
            *self = Typed {
                rules: self.rules,
                ..Typed::default()
            };
            return;
        };
        let now = values(login);
        match &self.from {
            Some(from) if from.note_id == login.note_id => {
                if from == login {
                    return;
                }
                let was = values(from);
                if self.username == was.0 {
                    self.username = now.0;
                }
                if self.password == was.1 {
                    self.password = now.1;
                }
                if self.addresses == was.2 {
                    self.addresses = now.2;
                }
            }
            _ => (self.username, self.password, self.addresses) = now,
        }
        self.from = Some(login.clone());
    }

    /// The Note whose Login the fields hold.
    pub fn note(&self) -> Option<&str> {
        self.from.as_ref().map(|l| l.note_id.as_str())
    }

    /// What of the fields differs from the Login as stored: the
    /// username, the password and the addresses, each as it would be
    /// written.
    fn differs(&self) -> (Option<String>, Option<String>, Option<Vec<String>>) {
        let Some(from) = &self.from else {
            return (None, None, None);
        };
        let username = one_line(&self.username).trim().to_string();
        let username = (username != from.username.clone().unwrap_or_default()).then_some(username);
        let password = one_line(&self.password);
        let password = (password != from.password.clone().unwrap_or_default()).then_some(password);
        let addresses = logins::addresses_of(Some(&self.addresses));
        let addresses = (addresses != from.addresses).then_some(addresses);
        (username, password, addresses)
    }

    /// Writes what is typed and differs from the Login as stored, where
    /// this Device may change it; whether it wrote anything. A field
    /// emptied empties it.
    pub fn keep(&self, store: &Store) -> Result<bool> {
        let Some(note) = self.note().map(str::to_string) else {
            return Ok(false);
        };
        let (username, password, addresses) = self.differs();
        if username.is_none() && password.is_none() && addresses.is_none() {
            return Ok(false);
        }
        let logins = Logins::new(store);
        if !logins.may_change(&note)? {
            return Ok(false);
        }
        if let Some(username) = username {
            logins.set_username(&note, Some(&username))?;
        }
        if let Some(password) = password {
            logins.set_password(&note, Some(&password))?;
        }
        if let Some(addresses) = addresses {
            let addresses: Vec<&str> = addresses.iter().map(String::as_str).collect();
            logins.set_addresses(&note, &addresses)?;
        }
        Ok(true)
    }
}

/// An Android app's package, from its address (`androidapp://…`).
fn app_package(address: &str) -> Option<&str> {
    let scheme = keys::APP_SCHEME;
    address
        .get(..scheme.len())
        .filter(|s| s.eq_ignore_ascii_case(scheme))
        .and_then(|_| address.get(scheme.len()..))
}

/// An address as it shows: an app's package, any other as stored.
fn shown_address(address: &str) -> String {
    match app_package(address) {
        Some(package) => package.to_string(),
        None => address.to_string(),
    }
}

/// What the browser opens for an address: a web address as it is, a
/// domain as its `https://` address; `None` for an app's and for any
/// other scheme, which nothing here opens.
pub fn web_address(address: &str) -> Option<String> {
    let lower = address.to_ascii_lowercase();
    if lower.starts_with("https://") || lower.starts_with("http://") {
        return Some(address.to_string());
    }
    let domain = !address.contains("://")
        && !address.contains(char::is_whitespace)
        && address.contains('.')
        && !address.starts_with('.')
        && !address.contains(':');
    domain.then(|| format!("https://{address}"))
}

/// The page of the Login `shown` (obf-1195): its addresses, username,
/// password, one-time code and passkey, each in a row after its label;
/// fields where this Device may change it, its words to read otherwise.
/// What it asks goes into `asks`.
pub fn page(
    ui: &mut Ui,
    t: &L10n,
    shown: &LoginShown,
    typed: &mut Typed,
    asks: &mut Vec<LoginAsk>,
) {
    let login = &shown.login;
    // Its fields hold another Note's until the window follows.
    let changes = shown.changes && typed.note() == Some(login.note_id.as_str());
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    ui.scope(|ui| {
        ui.spacing_mut().item_spacing.y = 8.0;
        egui::Grid::new(Id::unique(("login page", &login.note_id)))
            .num_columns(2)
            .spacing(egui::vec2(16.0, 8.0))
            .show(ui, |ui| {
                let label = |ui: &mut Ui, words: &str| {
                    ui.label(RichText::new(words).color(weak));
                };
                label(ui, t.desk_login_addresses());
                addresses(ui, t, (login, changes), typed, asks);
                ui.end_row();
                label(ui, t.desk_login_username());
                username(ui, t, (login, changes), typed, asks);
                ui.end_row();
                label(ui, t.desk_login_password());
                password(ui, t, (login, changes), typed, asks);
                ui.end_row();
                // Only whether it has one (obf-1196, obf-1198).
                label(ui, t.desk_login_one_time_code());
                let set = |on: bool| match on {
                    true => t.desk_login_saved(),
                    false => t.desk_login_none(),
                };
                ui.label(RichText::new(set(login.one_time_code.is_some())).color(text));
                ui.end_row();
                if !login.passkeys.is_empty() {
                    label(ui, t.desk_login_passkey());
                    ui.label(RichText::new(set(true)).color(text));
                    ui.end_row();
                }
            });
    });
}

/// The addresses row: their field, one a line, and under it each stored
/// address, a web address or a domain a link the browser opens, an app's
/// its package.
fn addresses(
    ui: &mut Ui,
    t: &L10n,
    (login, changes): (&Login, bool),
    typed: &mut Typed,
    asks: &mut Vec<LoginAsk>,
) {
    let text = ui.visuals().text_color();
    let accent = ui.visuals().hyperlink_color;
    ui.vertical(|ui| {
        if changes {
            let field = ui.add(
                TextEdit::multiline(&mut typed.addresses)
                    .id(Id::unique(("login addresses", &login.note_id)))
                    .hint_text(t.desk_login_addresses_hint())
                    .desired_rows(1)
                    .desired_width(FIELD_WIDTH),
            );
            name_field(ui, &field, t.desk_login_addresses());
            if field.lost_focus() {
                asks.push(LoginAsk::Keep);
            }
        }
        for address in &login.addresses {
            if let Some(package) = app_package(address) {
                ui.label(RichText::new(t.desk_login_app(package)).color(text));
            } else if let Some(url) = web_address(address) {
                let link = egui::Button::new(RichText::new(address).color(accent)).frame(false);
                if ui
                    .add(link)
                    .on_hover_cursor(egui::CursorIcon::PointingHand)
                    .on_hover_text(&url)
                    .clicked()
                {
                    asks.push(LoginAsk::Open(url));
                }
            } else {
                ui.label(RichText::new(address).color(text));
            }
        }
    });
}

/// How wide a Login's fields are.
const FIELD_WIDTH: f32 = 280.0;

/// The username row: its field or its words, and Copy.
fn username(
    ui: &mut Ui,
    t: &L10n,
    (login, changes): (&Login, bool),
    typed: &mut Typed,
    asks: &mut Vec<LoginAsk>,
) {
    let text = ui.visuals().text_color();
    ui.horizontal(|ui| {
        if changes {
            let field = ui.add(
                theme::field(ui, &mut typed.username)
                    .id(Id::unique(("login username", &login.note_id)))
                    .desired_width(FIELD_WIDTH),
            );
            name_field(ui, &field, t.desk_login_username());
            if field.lost_focus() {
                asks.push(LoginAsk::Keep);
            }
        } else if let Some(username) = &login.username {
            ui.label(RichText::new(username).color(text));
        }
        let has = !typed.username.trim().is_empty() || login.username.is_some();
        let copy = icon_button(ui, icons::COPY, t.desk_login_copy_username(), text);
        if has && copy.clicked() {
            asks.push(LoginAsk::CopyUsername);
        }
    });
}

/// The password row: its field or its dots, covered until its eye shows
/// it; Copy; and, where it may be changed, the generator.
fn password(
    ui: &mut Ui,
    t: &L10n,
    (login, changes): (&Login, bool),
    typed: &mut Typed,
    asks: &mut Vec<LoginAsk>,
) {
    let text = ui.visuals().text_color();
    let key = covered::secret_key(ui, ("login password", &login.note_id));
    let open = covered::secret_shown(ui.ctx(), key);
    ui.horizontal(|ui| {
        if changes {
            // Masked, a screen reader and Copy get no character of it.
            let field = ui.add(
                theme::field(ui, &mut typed.password)
                    .id(Id::unique(("login password", &login.note_id)))
                    .password(!open)
                    .desired_width(FIELD_WIDTH),
            );
            name_field(ui, &field, t.desk_login_password());
            if field.lost_focus() {
                asks.push(LoginAsk::Keep);
            }
        } else if let Some(password) = &login.password {
            let words = match open {
                true => password.clone(),
                false => covered::dots(password),
            };
            let ground = covered::ground(ui.visuals().dark_mode);
            let label = egui::Label::new(RichText::new(words).color(text).background_color(ground))
                .selectable(open);
            ui.add(label);
        }
        let (eye, said) = match open {
            true => (icons::HIDE_SECRET, t.desk_login_hide_password()),
            false => (icons::SHOW_SECRET, t.desk_login_show_password()),
        };
        if icon_button(ui, eye, said, text).clicked() {
            covered::toggle_secret(ui.ctx(), key);
        }
        let has = !typed.password.is_empty() || login.password.is_some();
        let copy = icon_button(ui, icons::COPY, t.desk_login_copy_password(), text);
        if has && copy.clicked() {
            asks.push(LoginAsk::CopyPassword);
        }
        if changes {
            generator(ui, t, typed, asks);
        }
    });
}

/// The generator beside the password (obf-1195): a button whose popover
/// holds the length and a switch for letters, digits and symbols each;
/// Generate fills the password field with a new one and keeps it.
fn generator(ui: &mut Ui, t: &L10n, typed: &mut Typed, asks: &mut Vec<LoginAsk>) {
    let text = ui.visuals().text_color();
    let button = icon_button(ui, icons::GENERATE_PASSWORD, t.desk_login_generator(), text);
    egui::Popup::menu(&button)
        .close_behavior(egui::PopupCloseBehavior::CloseOnClickOutside)
        .show(|ui| {
            let rules = &mut typed.rules;
            ui.horizontal(|ui| {
                ui.label(RichText::new(t.desk_login_length()).color(text));
                let length = ui.add(
                    egui::DragValue::new(&mut rules.length)
                        .range(PasswordRules::MIN_LENGTH..=PasswordRules::MAX_LENGTH),
                );
                name_field(ui, &length, t.desk_login_length());
            });
            theme::checkbox(ui, &mut rules.letters, t.desk_login_letters());
            theme::checkbox(ui, &mut rules.digits, t.desk_login_digits());
            theme::checkbox(ui, &mut rules.signs, t.desk_login_symbols());
            let some = rules.letters || rules.digits || rules.signs;
            if theme::primary(ui, some, t.desk_login_generate()).clicked()
                && let Ok(made) = logins::generate_password(rules)
            {
                typed.password = made;
                asks.push(LoginAsk::Keep);
                ui.close();
            }
        });
}

/// A Login's lines on its card under its name (obf-1195): its username
/// and its first address, small; never its password.
pub fn card_rows(ui: &mut Ui, card: &LoginCard) {
    let weak = ui.visuals().weak_text_color();
    for words in [&card.username, &card.address].into_iter().flatten() {
        ui.add(
            egui::Label::new(
                RichText::new(words)
                    .size(theme::content(ui, 13.0))
                    .color(weak),
            )
            .truncate(),
        );
    }
}

/// A secret value of a change in a Note's History (obf-1195), the
/// password or the one-time code before or after it: dots on the covered
/// ground until a click shows it, none of its characters selected,
/// copied or read out while covered; "None" for none.
pub fn history_secret(
    ui: &mut Ui,
    t: &L10n,
    of: impl std::hash::Hash + std::fmt::Debug,
    value: Option<&str>,
) {
    let text = ui.visuals().text_color();
    let Some(value) = value else {
        ui.label(RichText::new(t.desk_login_none()).color(text));
        return;
    };
    let key = covered::secret_key(ui, ("history secret", of));
    let open = covered::secret_shown(ui.ctx(), key);
    let (words, said) = match open {
        true => (value.to_string(), t.desk_covered_shown()),
        false => (covered::dots(value), t.desk_covered_text()),
    };
    let ground = covered::ground(ui.visuals().dark_mode);
    let button =
        egui::Button::new(RichText::new(words).color(text).background_color(ground)).frame(false);
    let resp = ui.add(button);
    resp.widget_info(|| egui::WidgetInfo::labeled(egui::accesskit::Role::Button, true, said));
    if resp
        .on_hover_cursor(egui::CursorIcon::PointingHand)
        .on_hover_text(said)
        .clicked()
    {
        covered::toggle_secret(ui.ctx(), key);
    }
}
