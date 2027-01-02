//! Apps nearby in the window (obf-1033, ADR 0085), as the phone's
//! `axt_nearby_screens.dart`: "Take from an app nearby" in File ▸
//! Import… opens a dialog with the code another app on the same local
//! network scans, or copies, asks there about an app it does not know,
//! and counts the records that come into Unsorted; "Send to an app
//! nearby…" beside every "Export as AXT file…" takes the other app's code
//! pasted, as the desktop has no camera, and sends the Notes as an AXT
//! file would.
//!
//! The connections are the core's ([`oldbrainfix_core::axt::nearby`]);
//! the app holds them beside its dialogs and polls them from its frame,
//! and these dialogs show only what they say.

use egui::{RichText, Ui};
use oldbrainfix_core::axt::nearby::NearbyEvent;

use crate::app::embossed;
use crate::design;
use crate::icons;
use crate::l10n::L10n;
use crate::sync_view::qr;
use crate::theme::{self, Tones};

/// How wide the code's picture is, in points.
const QR_SIZE: f32 = 240.0;

/// An app nearby the library does not know, connected on `connection`,
/// waiting for Accept or Decline.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Asking {
    pub connection: usize,
    pub app_name: Option<String>,
    pub fingerprint: String,
}

/// The take dialog: the code it shows, how many records came in, and
/// the apps it asks about, the first shown.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TakeShown {
    pub code: String,
    pub taken: usize,
    pub asking: Vec<Asking>,
}

impl TakeShown {
    pub fn new(code: &str) -> TakeShown {
        TakeShown {
            code: code.to_string(),
            taken: 0,
            asking: Vec::new(),
        }
    }

    /// Takes in what happened on the connections, `taken` the records
    /// that came in so far; whether one said it is the user's own.
    pub fn heard(&mut self, events: &[NearbyEvent], taken: usize) -> bool {
        let mut own = false;
        self.taken = taken;
        for event in events {
            match event {
                NearbyEvent::KeyUnknown {
                    connection,
                    app_name,
                    short_fingerprint,
                } => self.asking.push(Asking {
                    connection: *connection,
                    app_name: app_name.clone(),
                    fingerprint: short_fingerprint.clone(),
                }),
                NearbyEvent::OwnDevice { connection } => {
                    own = true;
                    self.answered(*connection);
                }
                // Gone meanwhile: nothing to answer.
                NearbyEvent::Failed { connection, .. } | NearbyEvent::Closed { connection } => {
                    self.answered(*connection);
                }
                NearbyEvent::Ready { .. } | NearbyEvent::Taken { .. } => {}
            }
        }
        own
    }

    /// The question about `connection` is answered or moot.
    pub fn answered(&mut self, connection: usize) {
        self.asking.retain(|a| a.connection != connection);
    }
}

/// What a click in the take dialog asks.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TakeAsk {
    Accept(usize),
    Decline(usize),
    Close,
}

/// The take dialog, as the phone's page: its title, an app it does not
/// know asked about first, its name and key with Decline and Accept;
/// the line on what to do, the code as a QR code and as text to copy,
/// for another computer to paste, how many records came in, and Close,
/// which ends listening and goes back to File ▸ Import….
pub fn take_form(
    ui: &mut Ui,
    (t, tones): (&L10n, Tones),
    shown: &TakeShown,
    asked: &mut Option<TakeAsk>,
) {
    design::dialog_title(ui, t.nearby_take());
    let text = ui.visuals().text_color();
    if let Some(asking) = shown.asking.first() {
        embossed(ui, tones, false, None, |ui| {
            let app = asking.app_name.as_deref().map(str::trim).unwrap_or("");
            let heading = if app.is_empty() {
                t.nearby_ask_title_no_name().to_string()
            } else {
                t.nearby_ask_title(app)
            };
            ui.label(RichText::new(heading).strong());
            ui.label(RichText::new(t.nearby_ask_text(&asking.fingerprint)).color(text));
            ui.horizontal(|ui| {
                if design::row_button(ui, icons::CLOSE, t.axt_decline()).clicked() {
                    *asked = Some(TakeAsk::Decline(asking.connection));
                }
                if theme::main_action(ui, true, icons::CHECK, t.axt_accept()) {
                    *asked = Some(TakeAsk::Accept(asking.connection));
                }
            });
        });
        ui.add_space(8.0);
    }
    ui.label(RichText::new(t.nearby_take_hint()).color(text));
    ui.add_space(8.0);
    ui.vertical_centered(|ui| {
        qr(
            ui,
            &shown.code,
            qrcode::EcLevel::M,
            QR_SIZE,
            Some(t.nearby_take()),
        );
    });
    ui.add_space(8.0);
    ui.add(egui::Label::new(RichText::new(&shown.code).monospace().color(text)).selectable(true));
    if crate::alt_keys::button(ui, icons::COPY, t.sync_copy_code(), text).clicked() {
        ui.ctx().copy_text(shown.code.clone());
    }
    ui.add_space(8.0);
    ui.label(RichText::new(t.nearby_taken_count(shown.taken as i64)).strong());
    if crate::dialog_box::buttons(ui, |ui| {
        design::row_button(ui, icons::CLOSE, t.close()).clicked()
    }) {
        *asked = Some(TakeAsk::Close);
    }
}

/// Why sending did not happen, as a failure's dialog says it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Failed {
    pub cause: String,
    pub fix: String,
    pub details: String,
}

/// The send dialog: the Notes `ids` going, a Login's secrets with
/// them with `secrets` (obf-1200), the code pasted, how many records
/// went while it sends, and why the last try failed, shown over it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SendShown {
    pub ids: Vec<String>,
    pub secrets: bool,
    pub code: String,
    pub sending: Option<usize>,
    pub failed: Option<Failed>,
    /// The text pasted is no code of an app nearby: said under the field,
    /// in the error colour, until the code changes.
    pub not_a_code: bool,
}

impl SendShown {
    pub fn new(ids: Vec<String>, secrets: bool) -> SendShown {
        SendShown {
            ids,
            secrets,
            code: String::new(),
            sending: None,
            failed: None,
            not_a_code: false,
        }
    }
}

/// What a click in the send dialog asks.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SendAsk {
    Send,
    Cancel,
    /// Close on the failure shown over it: back to the code.
    Back,
}

/// The send dialog: its title, the line on what to do, the field for
/// the other app's code, then while it sends how many records went; Cancel
/// and Send, greyed while the field is empty or it sends. Enter in the
/// field sends; the field takes the keyboard as the dialog opens
/// (`focus`).
pub fn send_form(
    ui: &mut Ui,
    t: &L10n,
    (shown, focus): (&mut SendShown, bool),
    asked: &mut Option<SendAsk>,
) {
    design::dialog_title(ui, t.nearby_send_title());
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    ui.label(RichText::new(t.nearby_send_hint()).color(text));
    let label = ui.label(RichText::new(t.desk_nearby_code()).color(text));
    let mono = egui::TextStyle::Monospace.resolve(ui.style());
    let margin = theme::field_margin(ui, &mono);
    let sending = shown.sending.is_some();
    let field = ui
        .add_enabled(
            !sending,
            theme::field(ui, &mut shown.code)
                .font(mono)
                .margin(margin)
                .desired_width(f32::INFINITY),
        )
        .labelled_by(label.id);
    if focus {
        field.request_focus();
    }
    crate::text_menu::show(ui, t, &field, &shown.code);
    if field.changed() {
        shown.not_a_code = false;
    }
    if shown.not_a_code {
        let error = ui.visuals().error_fg_color;
        ui.label(RichText::new(t.nearby_no_code()).color(error));
        ui.label(RichText::new(t.nearby_no_code_fix()).color(error));
    }
    if let Some(sent) = shown.sending {
        ui.horizontal(|ui| {
            ui.add(egui::Spinner::new());
            ui.label(RichText::new(t.nearby_sending(sent as i64)).color(weak));
        });
    }
    let ready = !sending && !shown.code.trim().is_empty();
    let entered = ready && field.lost_focus() && ui.input(|i| i.key_pressed(egui::Key::Enter));
    crate::dialog_box::buttons(ui, |ui| {
        if design::row_button(ui, icons::CLOSE, t.cancel()).clicked() {
            *asked = Some(SendAsk::Cancel);
        }
        if theme::main_action(ui, ready, icons::SEND_TO_MOBILE, t.desk_nearby_send()) || entered {
            *asked = Some(SendAsk::Send);
        }
    });
}
