//! Send feedback on the desktop (#214, Q536 (a)), as the phone's
//! `feedback_screen.dart` has it: Settings ▸ "Send feedback" opens a
//! page over the window with a text field, ticks for what goes along
//! (the version, the system and the install method ticked at first,
//! Notes as a Pack not), the preview of exactly what is sent, always
//! shown above the buttons, and Mail, a mail link to the developer, and
//! "Save as file…". A mail link cannot carry the Pack: it is saved with
//! "Save the Pack…" to be attached. The desktop keeps no crash report,
//! so it offers none; it offers the trace of the last clicks on its
//! notifications (obf-1039), ticked at first, while it holds any, and
//! the latest hang the watchdog wrote (obf-1218), ticked at first, while
//! there is one.

use std::path::Path;

use egui::{RichText, TextEdit, Ui};
use oldbrainfix_core::{Pack, PackTicks};

use crate::app::{self, REPORT_MAIL};
use crate::icons;
use crate::l10n::L10n;
use crate::pack_view;
use crate::theme;

/// How much text a mail link carries, as on the phone (`mailBodyLimit`):
/// mail apps cap the link around 2000 characters.
pub const MAIL_BODY_LIMIT: usize = 1800;

/// The subject of every feedback mail, as on the phone.
pub const SUBJECT: &str = "Old Brain Fix feedback";

/// What the feedback can say of this build and this computer.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FeedbackFacts {
    /// The app's version, "0.4.0".
    pub version: String,
    /// The system and the processor, "Fedora Linux 44 (KDE Plasma), x86_64".
    pub system: String,
    /// Where the app was installed from ([`install_method`]).
    pub install: String,
}

impl FeedbackFacts {
    /// The facts of the computer this runs on.
    pub fn of_this_computer() -> FeedbackFacts {
        let env = |name: &str| std::env::var(name).ok();
        let exe = std::env::current_exe().ok();
        let deb = Path::new("/var/lib/dpkg/info/oldbrainfix.list").exists();
        let release = ["/run/host/os-release", "/etc/os-release"]
            .iter()
            .find_map(|p| std::fs::read_to_string(p).ok());
        FeedbackFacts {
            version: env!("CARGO_PKG_VERSION").to_string(),
            system: system_line(
                release.as_deref(),
                std::env::consts::OS,
                std::env::consts::ARCH,
            ),
            install: install_method(&env, exe.as_deref(), deb, std::env::consts::OS),
        }
    }
}

/// Where the app came from, by its packaging: an AppImage by
/// `APPIMAGE`, Homebrew and Scoop by the path of the executable `exe`,
/// the .deb by `/usr/bin` and dpkg's list of it (`deb_listed`), else a
/// binary unpacked by hand. On macOS an app
/// outside Homebrew's paths may be the .dmg's or Homebrew's cask, so it
/// is "unknown", as is any executable whose path cannot be read.
pub fn install_method(
    env: &dyn Fn(&str) -> Option<String>,
    exe: Option<&Path>,
    deb_listed: bool,
    os: &str,
) -> String {
    if env("APPIMAGE").is_some_and(|p| !p.is_empty()) {
        return "AppImage".into();
    }
    let Some(exe) = exe else {
        return "unknown".into();
    };
    let path = exe.to_string_lossy().replace('\\', "/").to_lowercase();
    if ["/cellar/", "/caskroom/", "/homebrew/", "/linuxbrew/"]
        .iter()
        .any(|p| path.contains(p))
    {
        return "Homebrew".into();
    }
    if path.contains("/scoop/apps/") {
        return "Scoop".into();
    }
    if os == "linux" && path == "/usr/bin/oldbrainfix" && deb_listed {
        return ".deb".into();
    }
    if os == "macos" {
        return "unknown".into();
    }
    "binary".into()
}

/// The system as `os-release` names it (`PRETTY_NAME`, else `NAME`),
/// else `os`, with the processor `arch`.
pub fn system_line(os_release: Option<&str>, os: &str, arch: &str) -> String {
    let field = |key: &str| {
        os_release?.lines().find_map(|line| {
            let value = line.strip_prefix(key)?.strip_prefix('=')?;
            let value = value.trim().trim_matches('"').trim();
            (!value.is_empty()).then(|| value.to_string())
        })
    };
    let name = field("PRETTY_NAME")
        .or_else(|| field("NAME"))
        .unwrap_or_else(|| os.to_string());
    format!("{name}, {arch}")
}

/// The text the feedback sends, exactly as the preview shows it, as the
/// phone writes it: the user's `text`, then each fact given.
pub fn feedback_body(
    text: &str,
    version: Option<&str>,
    system: Option<&str>,
    install: Option<&str>,
) -> String {
    let facts: Vec<String> = [
        version.map(|v| format!("Version: {v}")),
        system.map(|s| format!("System: {s}")),
        install.map(|i| format!("Installed from: {i}")),
    ]
    .into_iter()
    .flatten()
    .collect();
    let mut body = text.trim().to_string();
    if !facts.is_empty() {
        body.push_str("\n\n");
        body.push_str(&facts.join("\n"));
    }
    body
}

/// The `mailto:` link of the feedback mail carrying `body` as it is.
pub fn mail_url(body: &str) -> String {
    format!(
        "mailto:{REPORT_MAIL}?subject={}&body={}",
        app::percent_encoded(SUBJECT),
        app::percent_encoded(body),
    )
}

/// The name a saved feedback is offered under, on `day` (YYYY-MM-DD).
pub fn file_name(day: &str) -> String {
    format!("oldbrainfix-feedback-{day}.txt")
}

/// What a click on the page asks beyond its ticks.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FeedbackAsk {
    /// Mail: the mail link with the preview's text.
    Mail,
    /// "Save as file…": the preview's text into a file.
    SaveFile,
    /// "Save the Pack…": the Notes ticked as a Pack.
    SavePack,
    /// "Notes as a Pack" ticked or not; the Pack is made at the first.
    Notes(bool),
}

/// The page's state while it shows, made anew each time it opens.
#[derive(Debug, Clone)]
pub struct FeedbackForm {
    pub text: String,
    pub version: bool,
    pub system: bool,
    pub install: bool,
    pub notes: bool,
    /// The Pack of everything the tree offers, nothing ticked at first.
    pub pack: Option<Pack>,
    pub ticks: PackTicks,
    /// What the ticks pick and the size, worked out once for each
    /// change of them.
    pub worked: pack_view::Worked,
    /// Whether the Pack is being saved: "Save the Pack…" waits meanwhile.
    pub busy: bool,
    /// Whether the text still waits for the keyboard it takes as the
    /// page opens (#277).
    pub focus: bool,
    /// Whether the trace of the notification clicks goes along.
    pub clicks: bool,
    /// The trace as the page opened, a line per click ([`crate::click_trace`]).
    pub click_lines: Vec<String>,
    /// Whether the latest hang goes along.
    pub hang: bool,
    /// The latest hang as the page opened and how many the file holds
    /// ([`crate::hang_watch`]); none without one.
    pub hangs: Option<(String, usize)>,
}

impl Default for FeedbackForm {
    fn default() -> FeedbackForm {
        FeedbackForm {
            text: String::new(),
            version: true,
            system: true,
            install: true,
            notes: false,
            pack: None,
            ticks: PackTicks::new(),
            worked: pack_view::Worked::default(),
            busy: false,
            focus: true,
            clicks: true,
            click_lines: Vec::new(),
            hang: true,
            hangs: None,
        }
    }
}

impl FeedbackForm {
    /// The text sent with `facts` as ticked, then the notification
    /// clicks under their heading and the latest hang while ticked.
    pub fn body(&self, facts: &FeedbackFacts) -> String {
        let mut body = feedback_body(
            &self.text,
            self.version.then_some(facts.version.as_str()),
            self.system.then_some(facts.system.as_str()),
            self.install.then_some(facts.install.as_str()),
        );
        if self.clicks && !self.click_lines.is_empty() {
            if !body.is_empty() {
                body.push_str("\n\n");
            }
            body.push_str("Notification clicks:\n");
            body.push_str(&self.click_lines.join("\n"));
        }
        if let Some((hang, _)) = self.hangs.as_ref().filter(|_| self.hang) {
            if !body.is_empty() {
                body.push_str("\n\n");
            }
            body.push_str(hang.trim_end());
        }
        body
    }

    /// The Pack going along: Notes ticked, at least one picked.
    pub fn picked(&self) -> Option<&Pack> {
        let pack = self.pack.as_ref().filter(|_| self.notes)?;
        (!pack.picked(&self.ticks).notes.is_empty()).then_some(pack)
    }
}

/// The page: the field, the ticks with their values beside them, the
/// Pack's tree under "Notes as a Pack" while it is ticked, the preview,
/// Mail and "Save as file…", greyed until there are words, Mail also
/// while the text is longer than a mail link carries, and "Save the
/// Pack…" while Notes go along.
pub fn form(
    ui: &mut Ui,
    t: &L10n,
    facts: &FeedbackFacts,
    form: &mut FeedbackForm,
) -> Option<FeedbackAsk> {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let mut asked = None;
    egui::ScrollArea::vertical()
        .id_salt("feedback")
        .auto_shrink([false, true])
        .show(ui, |ui| {
            ui.spacing_mut().item_spacing.y = 8.0;
            // A page's title (obf-1121).
            ui.heading(RichText::new(t.feedback_title()).color(text));
            let field = ui.add(
                TextEdit::multiline(&mut form.text)
                    .id(egui::Id::unique("feedback-text"))
                    .hint_text(t.feedback_text_label())
                    .text_color(text)
                    .desired_rows(4)
                    .desired_width(f32::INFINITY),
            );
            crate::text_menu::show(ui, t, &field, &form.text);
            app::name_field(ui, &field, t.feedback_text_label());
            // Asked again past a dialog's first, sizing pass, which drops it.
            if form.focus {
                field.request_focus();
                form.focus = ui.is_sizing_pass() || !field.has_focus();
            }
            ui.label(RichText::new(t.feedback_goes_along()).strong());
            for (on, label, value) in [
                (&mut form.version, t.feedback_version(), &facts.version),
                (&mut form.system, t.feedback_system(), &facts.system),
                (&mut form.install, t.feedback_install(), &facts.install),
            ] {
                ui.vertical(|ui| {
                    ui.spacing_mut().item_spacing.y = 2.0;
                    theme::checkbox(ui, on, RichText::new(label).color(text));
                    ui.label(RichText::new(value).small().color(weak));
                });
            }
            if !form.click_lines.is_empty() {
                let count = form.click_lines.len() as i64;
                ui.vertical(|ui| {
                    ui.spacing_mut().item_spacing.y = 2.0;
                    let label = RichText::new(t.feedback_notification_clicks()).color(text);
                    theme::checkbox(ui, &mut form.clicks, label);
                    let value = t.feedback_notification_clicks_value(count);
                    ui.label(RichText::new(value).small().color(weak));
                });
            }
            if let Some((_, count)) = &form.hangs {
                let count = *count as i64;
                ui.vertical(|ui| {
                    ui.spacing_mut().item_spacing.y = 2.0;
                    let label = RichText::new(t.feedback_hang()).color(text);
                    theme::checkbox(ui, &mut form.hang, label);
                    let value = t.feedback_hang_value(count);
                    ui.label(RichText::new(value).small().color(weak));
                });
            }
            let mut notes = form.notes;
            if theme::checkbox(
                ui,
                &mut notes,
                RichText::new(t.feedback_notes()).color(text),
            )
            .changed()
            {
                asked = Some(FeedbackAsk::Notes(notes));
            }
            let worked = match &form.pack {
                Some(pack) => form.worked.of(pack, &form.ticks),
                None => (0, 0),
            };
            let picked = (form.notes && worked.0 > 0).then(|| {
                let size = pack_view::size_text(t, worked.1);
                t.feedback_notes_picked(worked.0 as i64, &size)
            });
            let hint = picked
                .clone()
                .unwrap_or_else(|| t.feedback_notes_hint().to_string());
            ui.label(RichText::new(hint).small().color(weak));
            if form.notes
                && let Some(pack) = &form.pack
            {
                egui::Frame::NONE
                    .inner_margin(egui::Margin {
                        left: 20,
                        ..Default::default()
                    })
                    .show(ui, |ui| {
                        let size = pack_view::size_text(t, worked.1);
                        ui.label(RichText::new(t.pack_size(&size)).strong());
                        pack_view::tick_buttons(ui, t, pack, &mut form.ticks);
                        pack_view::tree(ui, t, pack, &mut form.ticks, &Default::default());
                    });
            }
            ui.separator();
            ui.label(RichText::new(t.feedback_preview()).strong());
            let body = form.body(facts);
            egui::Frame::NONE
                .fill(ui.visuals().extreme_bg_color)
                .corner_radius(8.0)
                .inner_margin(egui::Margin::same(8))
                .show(ui, |ui| {
                    ui.set_width(ui.available_width());
                    ui.add(
                        egui::Label::new(RichText::new(&body).monospace().color(text))
                            .selectable(true),
                    );
                });
            if let Some(notes) = &picked {
                ui.label(RichText::new(t.feedback_pack_along(notes)).color(text));
            }
            let written = !form.text.trim().is_empty();
            let fits = body.chars().count() <= MAIL_BODY_LIMIT;
            ui.horizontal(|ui| {
                if theme::main_action(ui, written && fits, icons::MAIL_OUTLINE, t.feedback_mail()) {
                    asked = Some(FeedbackAsk::Mail);
                }
                let save = egui::Button::new(RichText::new(t.feedback_save_file()).color(text));
                let words = t.feedback_save_file();
                if crate::alt_keys::add_enabled(ui, written, save, icons::SAVE_FILE, words, text)
                    .clicked()
                {
                    asked = Some(FeedbackAsk::SaveFile);
                }
                if picked.is_some() {
                    let save = egui::Button::new(RichText::new(t.feedback_save_pack()).color(text));
                    let words = t.feedback_save_pack();
                    if crate::alt_keys::add_enabled(
                        ui,
                        !form.busy,
                        save,
                        icons::REDEEM,
                        words,
                        text,
                    )
                    .clicked()
                    {
                        asked = Some(FeedbackAsk::SavePack);
                    }
                    if form.busy {
                        ui.spinner();
                    }
                }
            });
            if !written {
                ui.label(RichText::new(t.feedback_text_first()).color(weak));
            } else if !fits {
                ui.label(RichText::new(t.feedback_too_long_desktop()).color(weak));
            }
            if picked.is_some() {
                ui.label(RichText::new(t.feedback_pack_attach()).color(weak));
            }
        });
    asked
}

#[cfg(test)]
mod tests;
