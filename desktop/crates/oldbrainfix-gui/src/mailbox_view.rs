//! The Mailbox page on the desktop (obf-1323, ADR 0089), as the phone's
//! `mailbox_screen.dart`, from File ▸ Import…'s "Mail" and the Area
//! "Mail"'s ⋮ ▸ More… ▸ "Mailbox…": IMAP or POP3 (obf-1372), the server,
//! port, username and password of the Mailbox Mails are forwarded to, and
//! for IMAP whether a Mail fetched moves into "Old Brain Fix" or is
//! deleted, set up for all of the user's own Devices; Save and Fetch now, which saves first what was
//! typed; how far a fetch is, and what the last one came to in plain
//! words, each problem a sentence; Remove, which asks once. The password
//! is never shown, nor read back into its field: the page only says that
//! one is kept, and an empty field keeps it.

use std::fmt;

use egui::{Id, RichText, Ui};
use oldbrainfix_core::{MailAfterFetch, MailFetchSummary, MailProblem, MailProtocol, MailboxSetup};

use crate::app::name_field;
use crate::covered;
use crate::icons;
use crate::l10n::L10n;
use crate::mail_fetch::Fetched;
use crate::theme::{self, Tones};

/// What the page holds as typed: the setup's server, port and username,
/// a new password (empty keeps the one there); as read when it opened or
/// was saved last, the setup there is and whether it keeps a password;
/// and whether Save was refused or kept it.
#[derive(Clone, Default, PartialEq, Eq)]
pub struct MailboxForm {
    pub host: String,
    pub port: String,
    pub username: String,
    pub password: String,
    /// IMAP or POP3, and what follows a fetch over IMAP (obf-1372).
    pub protocol: MailProtocol,
    pub after: MailAfterFetch,
    /// The setup's server, port and username, without its password.
    pub setup: Option<(String, u16, String)>,
    /// The setup's protocol and what follows a fetch.
    pub setup_how: (MailProtocol, MailAfterFetch),
    pub kept: bool,
    pub refused: bool,
    pub saved: bool,
}

impl MailboxForm {
    /// The form of `setup`, a new one on the port of IMAP over TLS
    /// without; its password field empty either way.
    pub fn of(setup: Option<&MailboxSetup>) -> MailboxForm {
        match setup {
            Some(setup) => MailboxForm {
                host: setup.host.clone(),
                port: setup.port.to_string(),
                username: setup.username.clone(),
                password: String::new(),
                protocol: setup.protocol,
                after: setup.after_fetch,
                setup: Some((setup.host.clone(), setup.port, setup.username.clone())),
                setup_how: (setup.protocol, setup.after_fetch),
                kept: setup.has_password(),
                refused: false,
                saved: false,
            },
            None => MailboxForm {
                port: oldbrainfix_core::mail::keys::IMAPS_PORT.to_string(),
                ..MailboxForm::default()
            },
        }
    }

    /// Whether a Mailbox is set up.
    pub fn set_up(&self) -> bool {
        self.setup.is_some()
    }

    /// Whether the fields differ from the Mailbox set up, a password
    /// typed counting.
    pub fn changed(&self) -> bool {
        match &self.setup {
            None => true,
            Some((host, port, username)) => {
                self.host.trim() != host.as_str()
                    || self.port.trim() != port.to_string()
                    || self.username.trim() != username.as_str()
                    || (self.protocol, self.after) != self.setup_how
                    || !self.password.is_empty()
            }
        }
    }

    /// The password typed, none for an empty field: the one kept stays.
    pub fn new_password(&self) -> Option<&str> {
        (!self.password.is_empty()).then_some(self.password.as_str())
    }

    /// IMAP or POP3 picked: the port follows where it still held the
    /// other's.
    pub fn pick_protocol(&mut self, picked: MailProtocol) {
        if self.port.trim() == self.protocol.port().to_string() {
            self.port = picked.port().to_string();
        }
        self.protocol = picked;
    }

    /// The port typed, as a number; none for anything else, which Save
    /// refuses.
    pub fn port_number(&self) -> Option<i64> {
        self.port.trim().parse().ok()
    }
}

// Never the password typed, as the core's setup says nothing of it.
impl fmt::Debug for MailboxForm {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(
            f,
            "MailboxForm({}@{}:{}, set up {}, kept {}, refused {}, saved {})",
            self.username,
            self.host,
            self.port,
            self.set_up(),
            self.kept,
            self.refused,
            self.saved
        )
    }
}

/// What a click on the page asked.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum MailboxAsk {
    /// Save: the setup as typed, for all own Devices.
    Save,
    /// Fetch now: saves first what was typed, then fetches.
    FetchNow,
    /// Remove: asks once.
    Remove,
}

/// What the page shows of the fetches: how far the one running is (the
/// outer none while none runs), and the last one's time, "14:32", with
/// what it came to.
pub type FetchShown<'a> = (
    Option<Option<(usize, usize)>>,
    Option<(String, &'a Fetched)>,
);

/// The page of `form`: its title and what it does, the four fields, Save
/// and Fetch now, how far a fetch is and what the last came to, then
/// Remove while a Mailbox is set up.
pub fn page(
    ui: &mut Ui,
    t: &L10n,
    tones: Tones,
    form: &mut MailboxForm,
    (fetching, last): FetchShown<'_>,
) -> Option<MailboxAsk> {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let mut asked = None;
    egui::ScrollArea::vertical()
        .id_salt("mailbox")
        .auto_shrink([false, true])
        .show(ui, |ui| {
            ui.spacing_mut().item_spacing.y = 8.0;
            // A page's title (obf-1121).
            ui.heading(RichText::new(t.mailbox_title()).color(text));
            ui.label(RichText::new(t.mailbox_intro()).color(text));
            ui.label(RichText::new(t.desk_mail_fetch_every()).color(weak));
            card(ui, tones, |ui| {
                ui.label(RichText::new(t.mailbox_protocol()).strong().color(text));
                let mut picked = form.protocol;
                crate::alt_keys::radio_value(
                    ui,
                    &mut picked,
                    MailProtocol::Imap,
                    t.mailbox_imap(),
                    text,
                );
                crate::alt_keys::radio_value(
                    ui,
                    &mut picked,
                    MailProtocol::Pop3,
                    t.mailbox_pop3(),
                    text,
                );
                ui.label(RichText::new(t.mailbox_pop3_deletes()).small().color(weak));
                if picked != form.protocol {
                    form.pick_protocol(picked);
                }
                let host = (t.mailbox_host(), Some(t.mailbox_host_hint()));
                field(ui, ("host", host), &mut form.host);
                field(ui, ("port", (t.mailbox_port(), None)), &mut form.port);
                let username = (t.mailbox_username(), None);
                field(ui, ("username", username), &mut form.username);
                let password = (t.mailbox_password(), None);
                secret_field(ui, t, ("password", password), &mut form.password);
                // That one is kept, never what it is.
                let said = if form.kept {
                    t.mailbox_password_kept()
                } else {
                    t.mailbox_password_help()
                };
                ui.label(RichText::new(said).small().color(weak));
                if form.protocol == MailProtocol::Imap {
                    ui.add_space(4.0);
                    ui.label(RichText::new(t.mailbox_after_fetch()).strong().color(text));
                    let move_into = t.mailbox_after_move();
                    crate::alt_keys::radio_value(
                        ui,
                        &mut form.after,
                        MailAfterFetch::Move,
                        move_into,
                        text,
                    );
                    let delete = t.mailbox_after_delete();
                    crate::alt_keys::radio_value(
                        ui,
                        &mut form.after,
                        MailAfterFetch::Delete,
                        delete,
                        text,
                    );
                }
                if form.refused {
                    let error = ui.visuals().error_fg_color;
                    ui.label(RichText::new(t.mailbox_refused()).color(error));
                }
            });
            ui.horizontal(|ui| {
                if theme::primary(ui, true, icons::SAVE_FILE, t.save()).clicked() {
                    asked = Some(MailboxAsk::Save);
                }
                let running = fetching.is_some();
                let label = if running {
                    t.mailbox_fetching()
                } else {
                    t.mailbox_fetch_now()
                };
                let fetch = ui
                    .add_enabled_ui(!running, |ui| {
                        crate::alt_keys::button(ui, icons::CLOUD_DOWNLOAD, label, text)
                    })
                    .inner;
                if fetch.clicked() {
                    asked = Some(MailboxAsk::FetchNow);
                }
            });
            if form.saved {
                ui.label(RichText::new(t.mailbox_saved()).color(text));
            }
            if let Some(far) = fetching {
                ui.horizontal(|ui| {
                    ui.add(egui::Spinner::new());
                    if let Some((done, of)) = far {
                        let said = t.jobs_mail_fetched(done as i64, of as i64);
                        ui.label(RichText::new(said).color(text));
                    }
                });
            } else if let Some((at, fetched)) = last {
                ui.add_space(8.0);
                ui.label(RichText::new(t.mailbox_last(&at)).color(weak));
                for line in result_lines(t, fetched) {
                    ui.label(RichText::new(line).color(text));
                }
            }
            if form.set_up() {
                ui.add_space(16.0);
                if crate::alt_keys::button(ui, icons::TRASH, t.mailbox_remove(), text).clicked() {
                    asked = Some(MailboxAsk::Remove);
                }
            }
        });
    asked
}

/// How a fetch went, in plain words, a line each, as the phone's
/// `mailFetchLines`: why it did not run or ended early, then the Mails
/// taken, those already Notes, too large, unread and left for the next
/// one; "No new Mails." for none. A fetch the store failed says so.
pub fn result_lines(t: &L10n, fetched: &Fetched) -> Vec<String> {
    match fetched {
        Err(_) => vec![t.mail_fetch_failed().to_string()],
        Ok(summary) => summary_lines(t, summary),
    }
}

fn summary_lines(t: &L10n, summary: &MailFetchSummary) -> Vec<String> {
    let count = |n: usize| n as i64;
    let mut lines = Vec::new();
    if let Some(problem) = summary.problem {
        lines.push(problem_sentence(t, problem).to_string());
    }
    // The server's own answer to a refusal (obf-1399).
    if let Some(said) = &summary.said {
        lines.push(t.mail_server_said(said));
    }
    if summary.taken > 0 {
        lines.push(t.mail_fetched_taken(count(summary.taken)));
    }
    if summary.held > 0 {
        lines.push(t.mail_fetched_held(count(summary.held)));
    }
    if summary.too_large > 0 {
        lines.push(t.mail_fetched_too_large(count(summary.too_large)));
    }
    if summary.failed > 0 {
        lines.push(t.mail_fetched_failed(count(summary.failed)));
    }
    if summary.left > 0 {
        lines.push(t.mail_fetched_left(count(summary.left)));
    }
    if lines.is_empty() {
        lines.push(t.mail_fetched_none().to_string());
    }
    lines
}

/// Why a fetch did not run or ended early, as one sentence.
pub fn problem_sentence(t: &L10n, problem: MailProblem) -> &'static str {
    match problem {
        MailProblem::NotSetUp => t.mail_problem_not_set_up(),
        MailProblem::Area => t.mail_problem_area(),
        MailProblem::Unreachable => t.mail_problem_unreachable(),
        MailProblem::Certificate => t.mail_problem_certificate(),
        MailProblem::Login => t.mail_problem_login(),
        MailProblem::Server => t.mail_problem_server(),
    }
}

/// One field of the page: its label over it with a `hint` in it where
/// there is one, `name` its id.
fn field(ui: &mut Ui, (name, (label, hint)): (&str, (&str, Option<&str>)), value: &mut String) {
    let text = ui.visuals().text_color();
    ui.label(RichText::new(label).color(text));
    let mut edit = theme::field(ui, value)
        .id(Id::unique(("mailbox", name)))
        .text_color(text)
        .desired_width(ui.available_width());
    if let Some(hint) = hint {
        edit = edit.hint_text(hint);
    }
    let edit = ui.add(edit);
    name_field(ui, &edit, label);
}

/// A [`field`] that masks what is typed, to a screen reader too, until
/// the eye beside it shows it (obf-1398).
fn secret_field(
    ui: &mut Ui,
    t: &L10n,
    (name, (label, _)): (&str, (&str, Option<&str>)),
    value: &mut String,
) {
    let text = ui.visuals().text_color();
    ui.label(RichText::new(label).color(text));
    let key = covered::secret_key(ui, ("mailbox", name));
    let open = covered::secret_shown(ui.ctx(), key);
    ui.horizontal(|ui| {
        let edit = ui.add(
            theme::field(ui, value)
                .id(Id::unique(("mailbox", name)))
                .password(!open)
                .text_color(text)
                .desired_width(ui.available_width() - covered::eye_room(ui, t)),
        );
        name_field(ui, &edit, label);
        covered::eye(ui, t, key, open);
    });
}

/// A card of the page, as the page Running's.
fn card(ui: &mut Ui, tones: Tones, add: impl FnOnce(&mut Ui)) {
    egui::Frame::NONE
        .fill(tones.card)
        .corner_radius(theme::CARD_RADIUS)
        .inner_margin(egui::Margin::same(12))
        .show(ui, |ui| {
            ui.set_width(ui.available_width());
            ui.spacing_mut().item_spacing.y = 6.0;
            add(ui);
        });
}
