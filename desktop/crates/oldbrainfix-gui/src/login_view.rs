//! Logins on the desktop (obf-1195, ADR 0064): the fields of a Login in
//! the Note dialog and a Note's own window, under its name and
//! description as every kind's content (#188), and what its card shows.
//! Its addresses, a web address a click opens; its username, copied with
//! a click; its password covered, an eye showing it until it is not drawn
//! for a frame or its window is in the background, as covered text
//! (obf-1190), copied for [`CLIPBOARD_SECONDS`], and made by the
//! generator beside it; its one-time code (obf-1196), the code of now
//! with the seconds it still holds, copied as the password is by a click
//! on it (obf-1296), set from
//! a link pasted or a secret typed, replaced and removed; whether it
//! holds a passkey.
//! What is typed into a field is written once the field is left or the
//! Note is, never a key at a time: each write is a row of the Note's
//! History, the password's with the value it had.

use std::time::Duration;

use chrono::{DateTime, Utc};
use egui::{Id, Key, RichText, TextEdit, Ui};
use oldbrainfix_core::logins::{self, Login, Logins, PasswordRules, keys};
use oldbrainfix_core::one_time_codes::{OneTimeCode, OneTimeCodeProblem};
use oldbrainfix_core::{Result, Store};

use crate::app::{icon_button, name_field};
use crate::covered;
use crate::design;
use crate::icons;
use crate::l10n::L10n;
use crate::pictograms::Symbol;
use crate::theme;

/// How long a password or a one-time code copied stays on the
/// clipboard, in seconds (obf-1195, obf-1196): cleared then, if it still
/// holds it.
pub const CLIPBOARD_SECONDS: f64 = 30.0;

/// The Login of the Note open, and whether this Device may change it:
/// its fields and back to a plain Note; its one-time code where its link
/// gives one (obf-1196), computed when it is drawn.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LoginShown {
    pub login: Login,
    pub changes: bool,
    pub code: Option<OneTimeCode>,
}

/// The Login the Note `note_id` is, as its page shows it; `None` while it
/// is none.
pub fn read(store: &Store, note_id: &str) -> Result<Option<LoginShown>> {
    let logins = Logins::new(store);
    let Some(login) = logins.by_note(note_id)? else {
        return Ok(None);
    };
    let changes = logins.may_change(note_id)?;
    let code = logins.one_time_code_of(note_id)?;
    Ok(Some(LoginShown {
        login,
        changes,
        code,
    }))
}

/// What a Login's card shows under its name (obf-1195): its username and
/// its first address, never a secret; its detailed view its one-time code
/// where its link gives one (obf-1294), computed when it is drawn.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct LoginCard {
    pub username: Option<String>,
    pub address: Option<String>,
    pub code: Option<OneTimeCode>,
}

/// What the card of the Note `note_id` shows of it while it is a Login.
pub fn card_of(store: &Store, note_id: &str) -> Result<Option<LoginCard>> {
    let logins = Logins::new(store);
    let Some(login) = logins.by_note(note_id)? else {
        return Ok(None);
    };
    Ok(Some(LoginCard {
        username: login.username,
        address: login
            .addresses
            .first()
            .map(String::as_str)
            .map(shown_address),
        code: logins.one_time_code_of(note_id)?,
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
    /// Puts its one-time code of now on the clipboard for
    /// [`CLIPBOARD_SECONDS`] (obf-1196).
    CopyCode,
    /// Sets its one-time code to what is typed into its field
    /// ([`Typed::code`]), or says why it is none.
    SetCode,
    /// Asks whether to remove its one-time code.
    RemoveCode,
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
    /// The link pasted or the secret typed for a one-time code
    /// (obf-1196), never the one stored; emptied once it is set.
    pub code: String,
    /// Whether the field for a one-time code shows over the one stored,
    /// by Replace.
    pub code_open: bool,
    /// Why what was typed for a one-time code is none, until it is typed
    /// into again.
    pub code_problem: Option<OneTimeCodeProblem>,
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
            _ => {
                (self.username, self.password, self.addresses) = now;
                // A secret typed for another Login goes.
                self.code_done();
            }
        }
        self.from = Some(login.clone());
    }

    /// Empties the field for a one-time code and closes it.
    pub fn code_done(&mut self) {
        self.code.clear();
        self.code_open = false;
        self.code_problem = None;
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
/// password, one-time code at `now` (obf-1196) and passkey, each in a
/// row after its label; fields where this Device may change it, its
/// words to read otherwise. What it asks goes into `asks`.
pub fn page(
    ui: &mut Ui,
    (t, now): (&L10n, DateTime<Utc>),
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
                label(ui, t.desk_login_one_time_code());
                one_time_code(ui, (t, now), (shown, changes), typed, asks);
                ui.end_row();
                // Only whether it has one (obf-1198).
                if !login.passkeys.is_empty() {
                    label(ui, t.desk_login_passkey());
                    ui.label(RichText::new(t.desk_login_saved()).color(text));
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
                if crate::alt_keys::add(ui, link, Symbol::bare(icons::OPEN_IN_NEW), address, accent)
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
    let row = ui.horizontal(|ui| {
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
    // That a password sent on an Android phone lands here (obf-1263).
    crate::spotlight::anchor(ui, "note-login-password", row.response.rect);
}

/// The one-time code row (obf-1196): the code of `now` in two groups,
/// shown as a password manager shows it, a click on it copying it
/// (obf-1296), and the seconds it still holds, the window woken at the
/// next second to count them down; where
/// this Device may change it, Replace code and Remove code, or, while
/// there is none or Replace was clicked, a field for a link or a secret
/// with Save code and under it why what was saved is none. A link stored that
/// gives no code says why instead of a code.
fn one_time_code(
    ui: &mut Ui,
    (t, now): (&L10n, DateTime<Utc>),
    (shown, changes): (&LoginShown, bool),
    typed: &mut Typed,
    asks: &mut Vec<LoginAsk>,
) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let error = ui.visuals().error_fg_color;
    let stored = shown.login.one_time_code.as_deref();
    let row = ui.vertical(|ui| {
        if let Some(code) = &shown.code {
            ui.horizontal(|ui| {
                if code_copied(ui, t, &code.code(now)).clicked() {
                    asks.push(LoginAsk::CopyCode);
                }
                let left = i64::from(code.seconds_left(now));
                ui.label(RichText::new(t.desk_login_code_left(left)).color(weak));
            });
            // The seconds count down and the code rolls over: drawn
            // again at the next second, a frame's time added, as the
            // wait counts from the next frame and one shorter than a
            // frame is drawn at once, without end.
            let into = now.timestamp_subsec_millis().min(999);
            let frame =
                Duration::try_from_secs_f32(ui.input(|i| i.predicted_dt)).unwrap_or_default();
            let next = Duration::from_millis(u64::from(1000_u32.saturating_sub(into)))
                .saturating_add(frame);
            ui.ctx().request_repaint_after(next);
        } else if let Some(link) = stored {
            // Kept as written, as a text made a Login gave it.
            let said = OneTimeCode::parse(link)
                .err()
                .map_or(t.desk_login_saved(), |p| problem_words(t, p));
            ui.label(RichText::new(said).color(weak));
        } else if !changes {
            ui.label(RichText::new(t.desk_login_none()).color(text));
        }
        if !changes {
            return;
        }
        let open = stored.is_none() || typed.code_open;
        if !open {
            ui.horizontal(|ui| {
                if design::text_button(ui, icons::EDIT, t.desk_login_replace_code()).clicked() {
                    typed.code_open = true;
                }
                if design::text_button(ui, icons::CLOSE, t.desk_login_remove_code()).clicked() {
                    asks.push(LoginAsk::RemoveCode);
                }
            });
            return;
        }
        ui.horizontal(|ui| {
            let field = ui.add(
                theme::field(ui, &mut typed.code)
                    .id(Id::unique(("login code", &shown.login.note_id)))
                    .hint_text(t.desk_login_code_hint())
                    .desired_width(FIELD_WIDTH),
            );
            name_field(ui, &field, t.desk_login_one_time_code());
            if field.changed() {
                typed.code_problem = None;
            }
            let some = !typed.code.trim().is_empty();
            let entered = field.lost_focus() && ui.input(|i| i.key_pressed(Key::Enter));
            // Outlined: the Note's Save is the main action (UI laws,
            // "Buttons").
            let words = t.desk_login_save_code();
            let save = egui::Button::new(RichText::new(words).color(text));
            if (crate::alt_keys::add_enabled(ui, some, save, icons::SAVE_FILE, words, text)
                .clicked()
                || entered)
                && some
            {
                asks.push(LoginAsk::SetCode);
            }
            if typed.code_open && design::text_button(ui, icons::CLOSE, t.cancel()).clicked() {
                typed.code_done();
            }
        });
        if let Some(problem) = typed.code_problem {
            ui.label(RichText::new(problem_words(t, problem)).color(error));
        }
    });
    crate::spotlight::anchor(ui, "note-login-code", row.response.rect);
}

/// The one-time code `code` in two groups ([`grouped`]), which a click
/// copies (obf-1296): no frame, the hand over it and "Copy one-time code"
/// in its tip, its digits its name, as a screen reader reads them.
fn code_copied(ui: &mut Ui, t: &L10n, code: &str) -> egui::Response {
    let text = ui.visuals().text_color();
    let digits = RichText::new(grouped(code))
        .size(theme::content(ui, 18.0))
        .color(text);
    let resp = ui.add(egui::Button::new(digits).frame(false));
    // Its Alt letter, of its tip's words, as a badge on the digits.
    if let Some(letter) = crate::alt_keys::name(ui, &resp, t.desk_login_copy_code()) {
        crate::alt_keys::badge(ui, resp.rect, letter);
    }
    resp.on_hover_cursor(egui::CursorIcon::PointingHand)
        .on_hover_text(t.desk_login_copy_code())
}

/// A one-time code as it shows (obf-1196): 6 digits in two groups of 3,
/// 8 in two of 4, "123 456".
pub fn grouped(code: &str) -> String {
    let count = code.chars().count();
    let size = match count {
        6 => 3,
        8 => 4,
        _ => return code.to_string(),
    };
    let (first, second) = code.split_at(code.char_indices().nth(size).map_or(0, |(at, _)| at));
    format!("{first} {second}")
}

/// Why a link or a secret gives no one-time code, in words (obf-1196).
pub fn problem_words(t: &L10n, problem: OneTimeCodeProblem) -> &str {
    match problem {
        OneTimeCodeProblem::NotALink => t.desk_login_code_not_a_link(),
        OneTimeCodeProblem::CounterBased => t.desk_login_code_counter_based(),
        OneTimeCodeProblem::UnknownKind => t.desk_login_code_unknown_kind(),
        OneTimeCodeProblem::Secret => t.desk_login_code_secret(),
        OneTimeCodeProblem::Algorithm => t.desk_login_code_algorithm(),
        OneTimeCodeProblem::Digits => t.desk_login_code_digits(),
        OneTimeCodeProblem::Period => t.desk_login_code_period(),
    }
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
            if theme::primary(ui, some, icons::GENERATE_PASSWORD, t.desk_login_generate()).clicked()
                && let Ok(made) = logins::generate_password(rules)
            {
                typed.password = made;
                asks.push(LoginAsk::Keep);
                ui.close();
            }
        });
}

/// A Login's lines on its card under its name (obf-1195): its username
/// and its first address, small; never its password. Under them its
/// one-time code at `now` with the seconds it still holds (obf-1294), as
/// its page does, on a detailed and a compact card alike (obf-1322), a
/// click on the code copying it (obf-1296): the code's response, which
/// the card's own click leaves out; none without it.
pub fn card_rows(
    ui: &mut Ui,
    (t, now): (&L10n, DateTime<Utc>),
    card: &LoginCard,
) -> Option<egui::Response> {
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
    let code = card.code.as_ref()?;
    ui.label(
        RichText::new(t.desk_login_one_time_code())
            .size(theme::content(ui, 13.0))
            .color(weak),
    );
    let copy = ui
        .horizontal(|ui| {
            let copy = code_copied(ui, t, &code.code(now));
            let left = i64::from(code.seconds_left(now));
            ui.label(RichText::new(t.desk_login_code_left(left)).color(weak));
            copy
        })
        .inner;
    // Drawn again at the next second, as its page is.
    let into = now.timestamp_subsec_millis().min(999);
    let frame = Duration::try_from_secs_f32(ui.input(|i| i.predicted_dt)).unwrap_or_default();
    let next =
        Duration::from_millis(u64::from(1000_u32.saturating_sub(into))).saturating_add(frame);
    ui.ctx().request_repaint_after(next);
    Some(copy)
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
    // Its Alt letter, of what it says, as a badge on the text.
    if let Some(letter) = crate::alt_keys::name(ui, &resp, said) {
        crate::alt_keys::badge(ui, resp.rect, letter);
    }
    if resp
        .on_hover_cursor(egui::CursorIcon::PointingHand)
        .on_hover_text(said)
        .clicked()
    {
        covered::toggle_secret(ui.ctx(), key);
    }
}
