//! The Ask panel on the desktop's screen (#267, ADR 0051): AI ▸ Ask…
//! (Ctrl+J) shows it in the list. A question goes to the provider the
//! user entered in the AI settings (#335), the line under the heading
//! naming it and that only what the model finds and reads is sent; while
//! it runs, a status line under it says whom it asks and how many Notes
//! the model has read, and a question not answered stays under its
//! question with its cause and fix until the next is asked (#317). The
//! questions stand as a thread, the oldest first, the question field
//! under it (#315), each question at the right in a tinted bubble, its
//! answer under it at the left, as chat apps show them (obf-1230): each
//! with "Edit" at the bubble's left, which puts it into the field to
//! ask again. Up and Down in the field step through the last 100
//! questions asked on this Device (obf-1231), kept through Start over,
//! from what was typed to an empty field under it. Each
//! answer shows with links to the Notes it came from, then to the other
//! Notes the model read for it under "Also read" (#314), which open them,
//! and "Copy text", "Keep as Note", "Add to Note…" and "Save as
//! Markdown…" (#316), and "Report answer", which opens a mail to the
//! developer with the question, the answer, the provider and the model
//! (obf-1193). What the model changed waits as an AI Task for its
//! review. The thread stays until Start over (obf-1228, ADR 0051): kept
//! on this Device after each answer, Keep as Note and Add to Note…, it
//! comes back when the list shows the panel again, also after a restart.
//! Left of the question field two setting badges (obf-1346): the model
//! asked, whose list offers the models the provider lists, each with an
//! x that takes it off the list on this computer, and "Other model…" to
//! type one; the one picked is the provider's model from then on, which
//! the AI settings show too (obf-1249, ADR 0081). Changes, on until
//! switched off with one click, lets the model change the Notes; off, it
//! only reads. New chat
//! keeps the thread among the earlier chats and leaves an empty one, and
//! Chats lists them, the one left last first, by their first questions,
//! to open one again (obf-1232, ADR 0082).
//!
//! The AI settings' card where the provider is entered is here too: the
//! protocol, the base URL of an OpenAI-compatible provider, the model and
//! the API key, a local setting of this computer.

use egui::text::{CCursor, CCursorRange};
use egui::{Align, Id, Key, Layout, RichText, Ui};
use oldbrainfix_core::ai_task::AiChangeKind;
use oldbrainfix_core::ask::offered_models;
use oldbrainfix_core::ask::{Answer, AskError, Exchange, Protocol, Provider, Unready};
use oldbrainfix_core::ask_judged::AskChange;
use oldbrainfix_core::ask_thread::ThreadEntry;
use oldbrainfix_core::share::NoteShare;
use oldbrainfix_core::{Store, markdown, text_format};

use crate::ai_view::{self, ReviewItem};
use crate::app::{self, REPORT_MAIL, embossed, name_field};
use crate::design;
use crate::icons;
use crate::l10n::L10n;
use crate::pictograms::Symbol;
use crate::setting_badges::{BadgeValue, badge};
use crate::text_marks_view::{self, BoxLook};
use crate::theme::{self, Tones};

/// The questions asked in the panel, the oldest first, as kept on this
/// Device until Start over (obf-1228), and the one being asked.
#[derive(Debug, Default)]
pub struct AskPanel {
    /// What is typed in the question field.
    pub question: String,
    pub exchanges: Vec<Asked>,
    /// The question waiting for its answer.
    pub asking: Option<String>,
    /// How many Notes the model read in full for it so far (#317).
    pub read: usize,
    /// The last question not answered, with why, until the next is asked
    /// (#317).
    pub failed: Option<AskFailed>,
    /// Whether the question field takes the keyboard.
    pub focus: bool,
    /// Whether the cursor goes to the end of the field's text, put there
    /// by Edit or Up (#315).
    pub to_end: bool,
    /// Whether the thread scrolls to its newest question, once it was
    /// asked or came back (#315).
    pub scroll: bool,
    /// The questions asked on this Device, the oldest first, which Up
    /// and Down step through (obf-1231); Start over leaves them.
    pub history: Vec<String>,
    /// What was typed, the newest step of Up and Down (obf-1231).
    pub draft: String,
    /// How many questions back Up went from what was typed (obf-1231).
    pub back: usize,
    /// Whether Down went past what was typed to the empty field under it
    /// (obf-1231).
    pub blank: bool,
    /// What is typed into "Other model…" at the end of the model badge's
    /// list (obf-1346), kept until Enter takes it.
    pub other_model: String,
    /// The models the provider listed, in its order, none while it
    /// listed none (obf-1249).
    pub listed: Vec<String>,
    /// The provider they were listed for, by protocol, base URL and key:
    /// another one is listed anew.
    pub listed_for: Option<ListedFor>,
    /// The models taken off the list on this computer.
    pub removed: Vec<String>,
    /// The earlier chats kept on this Device, the one left last first,
    /// each by the first line of its first question, which Chats lists
    /// (obf-1232); read when the thread comes back and after New chat,
    /// a chat opened and Start over.
    pub chats: Vec<String>,
}

/// The provider a list of models belongs to (obf-1249): its protocol,
/// base URL and key; its model plays no part.
pub type ListedFor = (Protocol, String, String);

/// Whom a list of `provider`'s models belongs to.
pub fn listed_for(provider: &Provider) -> ListedFor {
    (
        provider.protocol,
        provider.url.clone(),
        provider.key.clone(),
    )
}

/// A question not answered (#317): why, how to fix it, and what the
/// provider said, which "Details…" shows with Report.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AskFailed {
    pub question: String,
    pub cause: String,
    pub fix: String,
    pub details: String,
}

impl AskPanel {
    /// Whether nothing was asked nor typed.
    pub fn is_empty(&self) -> bool {
        self.question.is_empty()
            && self.exchanges.is_empty()
            && self.asking.is_none()
            && self.failed.is_none()
    }

    /// Puts `question` into the field to be asked again, the cursor at
    /// its end (#315).
    pub fn put(&mut self, question: &str) {
        self.question = question.to_string();
        self.focus = true;
        self.to_end = true;
        self.typed();
    }

    /// What the field holds now is what was typed, the newest step of Up
    /// and Down (obf-1231).
    pub fn typed(&mut self) {
        self.draft = self.question.clone();
        self.back = 0;
        self.blank = false;
    }

    /// Up (`older`) or Down in the field (obf-1231): Up an older question
    /// asked, Down a newer one, then what was typed, then the empty
    /// field, the cursor at the end; past the oldest question or the
    /// empty field nothing moves. Typed text does not filter them, as
    /// fish's history does not.
    pub fn step(&mut self, older: bool) {
        // 0 the empty field, 1 what was typed, 1 + n the n-th newest.
        let at = if self.blank {
            0
        } else {
            self.back.saturating_add(1)
        };
        let to = if older {
            at.saturating_add(1)
                .min(self.history.len().saturating_add(1))
        } else {
            at.saturating_sub(1)
        };
        if to == at {
            return;
        }
        let text = match to {
            0 => String::new(),
            1 => self.draft.clone(),
            n => {
                let newest = self.history.len().saturating_sub(n.saturating_sub(1));
                self.history.get(newest).cloned().unwrap_or_default()
            }
        };
        self.blank = to == 0;
        self.back = to.saturating_sub(1);
        self.question = text;
        self.to_end = true;
    }

    /// The questions answered so far, which a follow-up is asked after;
    /// an answer without words is left out, as a provider takes no
    /// empty turn.
    pub fn earlier(&self) -> Vec<Exchange> {
        self.exchanges
            .iter()
            .filter(|asked| !asked.answer.text.trim().is_empty())
            .map(|asked| Exchange {
                question: asked.question.clone(),
                answer: asked.answer.text.clone(),
            })
            .collect()
    }
}

/// A question asked and its answer.
#[derive(Debug, Clone, PartialEq)]
pub struct Asked {
    pub question: String,
    pub answer: Answer,
    /// The Notes its answer links that are here, by id with their titles.
    pub sources: Vec<(String, String)>,
    /// The other Notes the model read in full for it that are here, in
    /// the order read, by id with their titles: "Also read" (#314).
    pub also_read: Vec<(String, String)>,
    /// The Note it was kept as.
    pub kept: Option<String>,
    /// The Note it was added to last with Add to Note… (#316), by id with
    /// its title.
    pub added: Option<(String, String)>,
    /// The provider it was asked of, as the panel names it, which Report
    /// answer names (obf-1193).
    pub provider: String,
    /// The model it was asked of.
    pub model: String,
    /// The tool calls that changed something for it (obf-1418).
    pub changes: Vec<String>,
}

impl Asked {
    /// It as this Device keeps it in the thread (obf-1228).
    pub fn entry(&self) -> ThreadEntry {
        ThreadEntry {
            question: self.question.clone(),
            answer: self.answer.clone(),
            provider: self.provider.clone(),
            model: self.model.clone(),
            kept: self.kept.clone(),
            added: self.added.as_ref().map(|(id, _)| id.clone()),
            changes: self.changes.clone(),
        }
    }
}

/// What was asked of the panel.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum AskAsked {
    /// Asks the question typed.
    Ask,
    /// Stops waiting for the answer.
    Stop,
    /// Drops the questions asked, for a new one.
    StartOver,
    /// Keeps the thread among the earlier chats and leaves an empty one
    /// (obf-1232).
    NewChat,
    /// Opens the earlier chat at this place of Chats (obf-1232).
    OpenChat(usize),
    /// Keeps the question and answer at this place as a Note.
    Keep(usize),
    /// Puts the answer at this place on the clipboard (#316).
    Copy(usize),
    /// Adds the question and answer at this place to a Note picked in Add
    /// to Note… (#316).
    AddToNote(usize),
    /// Saves the answer at this place as a Markdown file, the desktop's
    /// Share to an app (#316).
    Save(usize),
    /// Puts the question at this place into the field (#315).
    Edit(usize),
    /// Opens a mail reporting the answer at this place (obf-1193).
    Report(usize),
    /// Opens a Note an answer came from, or the one it was kept as.
    OpenNote(String),
    /// Makes the model picked or typed the one asked (obf-1249).
    Model(String),
    /// Lets the model change the Notes, or only read, the choice over the question field
    /// (obf-1346).
    MayChange(bool),
    /// Takes a model off the list the provider offers (obf-1249).
    RemoveModel(String),
    /// Accepts (`true`) or rejects these changes of Ask (obf-1418).
    Decide(bool, Vec<AskChange>),
    /// Opens the AI settings at the provider's card (#335).
    Settings,
    /// Shows why the question failed, with the provider's message and
    /// Report (#317).
    Details,
}

/// One change of Ask in words (obf-1418, ADR 0095).
#[derive(Debug, Clone, PartialEq)]
pub struct ChangeShown {
    pub change: AskChange,
    pub items: Vec<(AiChangeKind, ReviewItem)>,
    /// The other changes it cannot be kept without, by their place among
    /// all that wait.
    needs: Vec<usize>,
    /// The other changes that cannot be kept without it.
    needed: Vec<usize>,
}

impl ChangeShown {
    /// What stands in a list of names for it.
    fn name(&self) -> &str {
        self.items
            .first()
            .map_or("", |(_, item)| item.title.as_str())
    }
}

/// Reads Ask's changes that wait ([`Store::ask_changes`]) in words.
pub fn read_changes(store: &Store, t: &L10n) -> oldbrainfix_core::Result<Vec<ChangeShown>> {
    let all = store.ask_changes()?;
    let mut out = Vec::new();
    for change in &all {
        let one = std::slice::from_ref(change);
        let places = |reached: Vec<AskChange>| -> Vec<usize> {
            all.iter()
                .enumerate()
                .filter(|(_, c)| *c != change && reached.contains(c))
                .map(|(at, _)| at)
                .collect()
        };
        let mut items = Vec::new();
        for item in &change.items {
            items.push((item.kind, ai_view::review_item(store, t, item.clone())?));
        }
        out.push(ChangeShown {
            items,
            needs: places(store.needed_by(one)?),
            needed: places(store.needing(one)?),
            change: change.clone(),
        });
    }
    Ok(out)
}

/// Where the changes that wait stand (obf-1418): for each its answer in
/// the thread, `None` for one of no answer of this chat.
fn placed(panel: &AskPanel, changes: &[ChangeShown]) -> Vec<Option<usize>> {
    changes
        .iter()
        .map(|c| {
            let call = c.change.calls.last()?;
            panel
                .exchanges
                .iter()
                .rposition(|asked| asked.changes.contains(call))
        })
        .collect()
}

/// How many rows of a change show before "Show all".
const FEW: usize = 6;

/// The changes at the places `chosen` of `all` under one answer, or at
/// the end of the thread (obf-1418): how many they are, Accept, Reject
/// and Inspect, which opens them here row by row, each with its own
/// Accept and Reject. `block` tells it from the others.
fn change_rows(
    ui: &mut Ui,
    t: &L10n,
    (all, chosen): (&[ChangeShown], &[usize]),
    block: Option<usize>,
    enabled: bool,
    asked: &mut Vec<AskAsked>,
) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let id = Id::unique(("ask changes", block));
    let mut open = ui.data(|d| d.get_temp::<bool>(id)).unwrap_or(false);
    let count = i64::try_from(chosen.len()).unwrap_or(i64::MAX);
    let said = ui.label(
        RichText::new(t.phone_ask_changed(count))
            .strong()
            .color(text),
    );
    crate::spotlight::anchor(ui, "ask-review", said.rect);
    crate::pictograms::wrapped(ui, |ui| {
        decide(ui, t, (all, chosen), enabled, asked);
        let (icon, words) = match open {
            true => (icons::EXPAND_LESS, t.phone_ask_inspect_close()),
            false => (icons::EXPAND_MORE, t.phone_ask_inspect()),
        };
        if crate::alt_keys::button(ui, icon, words, text).clicked() {
            open = !open;
            ui.data_mut(|d| d.insert_temp(id, open));
        }
    });
    goes_along(ui, t, all, chosen);
    if !open {
        return;
    }
    for at in chosen {
        let Some(shown) = all.get(*at) else { continue };
        ui.separator();
        for (kind, item) in &shown.items {
            let whole = Id::unique(("ask change whole", *kind, &item.entity));
            let cut = !ui.data(|d| d.get_temp::<bool>(whole)).unwrap_or(false);
            ui.label(
                RichText::new(ai_view::kind_label(t, *kind))
                    .small()
                    .color(weak),
            );
            ui.label(RichText::new(&item.title).strong().color(text));
            let more = ai_view::patch(ui, t, (*kind, item), cut.then_some(FEW));
            let more = i64::try_from(more).unwrap_or(i64::MAX);
            if more > 0
                && crate::alt_keys::button(ui, icons::EXPAND_MORE, t.phone_ask_show_all(more), text)
                    .clicked()
            {
                ui.data_mut(|d| d.insert_temp(whole, true));
            }
        }
        if chosen.len() > 1 {
            let one = std::slice::from_ref(at);
            crate::pictograms::wrapped(ui, |ui| decide(ui, t, (all, one), enabled, asked));
            goes_along(ui, t, all, one);
        }
    }
}

/// Accept and Reject of the changes at `chosen`.
fn decide(
    ui: &mut Ui,
    t: &L10n,
    (all, chosen): (&[ChangeShown], &[usize]),
    enabled: bool,
    asked: &mut Vec<AskAsked>,
) {
    let accept = theme::primary(ui, enabled, icons::CHECK, t.phone_ask_review_accept()).clicked();
    let reject =
        theme::destructive(ui, enabled, icons::CLOSE, t.phone_ask_review_reject()).clicked();
    if accept || reject {
        let changes = chosen
            .iter()
            .filter_map(|at| all.get(*at))
            .map(|c| c.change.clone())
            .collect();
        asked.push(AskAsked::Decide(accept, changes));
    }
}

/// What else Accept keeps, and Reject drops, with the changes at `chosen`.
fn goes_along(ui: &mut Ui, t: &L10n, all: &[ChangeShown], chosen: &[usize]) {
    let weak = ui.visuals().weak_text_color();
    let others = |of: fn(&ChangeShown) -> &Vec<usize>| -> String {
        let mut names: Vec<&str> = Vec::new();
        for at in chosen
            .iter()
            .filter_map(|at| all.get(*at))
            .flat_map(of)
            .filter(|at| !chosen.contains(at))
        {
            if let Some(name) = all.get(*at).map(ChangeShown::name)
                && !names.contains(&name)
            {
                names.push(name);
            }
        }
        names.join(", ")
    };
    let keeps = others(|c| &c.needs);
    let drops = others(|c| &c.needed);
    if !keeps.is_empty() {
        ui.label(
            RichText::new(t.phone_ask_also_accepts(&keeps))
                .small()
                .color(weak),
        );
    }
    if !drops.is_empty() {
        ui.label(
            RichText::new(t.phone_ask_also_rejects(&drops))
                .small()
                .color(weak),
        );
    }
}

/// What the panel shows besides its questions.
pub struct PanelShown<'a> {
    pub provider: &'a Provider,
    /// Ask's changes that wait (obf-1418).
    pub changes: &'a [ChangeShown],
    /// Whether the model may change the Notes (obf-1346).
    pub may_change: bool,
}

/// Why a question was not answered, how to fix it, and what the
/// provider said, shown under its question (#317); `None` for one
/// stopped, which nobody waits for.
pub fn failure(t: &L10n, provider: &str, why: &AskError) -> Option<(String, String, String)> {
    let said = |message: &str| message.to_string();
    Some(match why {
        AskError::Refused => (
            t.ask_refused().to_string(),
            t.ask_refused_fix().to_string(),
            String::new(),
        ),
        AskError::Key(message) => (
            t.ask_key_refused(provider),
            t.ask_key_fix().to_string(),
            said(message),
        ),
        AskError::Provider(status, message) => (
            t.ask_provider_failed(provider),
            t.ask_provider_fix().to_string(),
            format!("HTTP {status}: {message}"),
        ),
        AskError::Network(message) => (
            t.ask_no_reply(provider),
            t.ask_no_reply_fix().to_string(),
            said(message),
        ),
        AskError::Unreadable(message) => (
            t.ask_unreadable(provider),
            t.ask_unreadable_fix().to_string(),
            said(message),
        ),
        AskError::TooManyRounds => (
            t.ask_too_many_rounds().to_string(),
            t.ask_too_many_rounds_fix().to_string(),
            String::new(),
        ),
        AskError::Stopped => return None,
    })
}

/// The words of why `provider` cannot be asked yet.
pub fn unready_line(t: &L10n, unready: Unready) -> &'static str {
    match unready {
        Unready::NoModel => t.ask_unready_model(),
        Unready::NoKey => t.ask_unready_key(),
        Unready::BadUrl => t.ask_unready_url(),
        Unready::AiOff => t.ask_unready_ai_off(),
    }
}

/// The panel: its heading, whom the questions go to and what is sent,
/// the questions asked as a thread, the
/// oldest first (#315): each answered with "Edit", its answer, the Notes
/// it came from and what can be done with it (#316), then the one asked
/// with its status line, or the last one not answered with its cause and
/// fix (#317);
/// under the thread the question field with Ask (Stop while asking,
/// Start over once something was asked), and under it what the provider
/// lacks while it cannot be asked.
pub fn page(
    ui: &mut Ui,
    t: &L10n,
    tones: Tones,
    panel: &mut AskPanel,
    shown: PanelShown<'_>,
    asked: &mut Vec<AskAsked>,
) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let provider = shown.provider;
    let unready = provider.unready();
    // The provider, its model and key behind the ⚙ (obf-1285), out of
    // the Settings.
    ui.horizontal(|ui| {
        ui.heading(RichText::new(t.ask_title()).color(text));
        ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
            if app::icon_button(ui, icons::SETTINGS, t.ask_settings_button(), text).clicked() {
                asked.push(AskAsked::Settings);
            }
        });
    });
    if unready.is_none() {
        ui.label(
            RichText::new(t.ask_sends(&provider.name(), provider.model.trim()))
                .small()
                .color(weak),
        );
    }
    let at = placed(panel, shown.changes);
    // The newest answer, when it is the last of the thread.
    let last = match panel.asking.is_none() && panel.failed.is_none() {
        true => panel.exchanges.len().checked_sub(1),
        false => None,
    };
    // The first that wait elsewhere: under an earlier answer, else at the
    // end (obf-1418).
    let elsewhere = at
        .iter()
        .copied()
        .filter(|place| place.is_none() || *place != last)
        .min_by_key(|place| place.unwrap_or(usize::MAX));
    ui.add_space(6.0);
    // The field under the thread: laid out from the bottom up, so the
    // thread takes the room left above it.
    ui.with_layout(Layout::bottom_up(Align::LEFT), |ui| {
        ui.add_space(8.0);
        let plain = ui.spacing().interact_size.y;
        crate::pictograms::high_rows(ui);
        field_rows(ui, (t, tones), panel, (provider, shown.may_change), asked);
        ui.add_space(6.0);
        let mut show = None;
        if let Some(place) = elsewhere {
            ui.horizontal(|ui| {
                ui.label(RichText::new(t.phone_ask_changes_waiting()).color(text));
                let button = crate::alt_keys::button(
                    ui,
                    icons::SHOW_SECRET,
                    t.phone_ask_changes_show(),
                    text,
                );
                show = button.clicked().then_some(place);
            });
            ui.add_space(6.0);
        }
        ui.spacing_mut().interact_size.y = plain;
        ui.with_layout(Layout::top_down(Align::LEFT), |ui| {
            thread(
                ui,
                (t, tones),
                panel,
                provider,
                (shown.changes, &at, show),
                asked,
            );
        });
    });
}

/// How wide the model badge's list is at least (obf-1346).
const MODELS_WIDTH: f32 = 260.0;

/// How tall the model badge's list grows before it scrolls: a provider
/// such as OpenRouter lists hundreds (obf-1249); "Other model…" stays
/// under it.
const MODELS_HEIGHT: f32 = 280.0;

/// How many characters of a model's name its badge shows before "…",
/// so a long name leaves the question field its room (obf-1346).
const MODEL_CHARS: usize = 28;

/// The two choices whether the model may change the Notes (obf-1419), the
/// model's badge (obf-1346), the question field, Ask or
/// Stop, New chat, Chats and Start over (obf-1232), and
/// under it what the provider lacks while it cannot be asked (#317). Up
/// in the empty field fetches the last question (#315).
fn field_rows(
    ui: &mut Ui,
    (t, tones): (&L10n, Tones),
    panel: &mut AskPanel,
    (provider, may_change): (&Provider, bool),
    asked: &mut Vec<AskAsked>,
) {
    let text = ui.visuals().text_color();
    let error = ui.visuals().error_fg_color;
    let asking = panel.asking.is_some();
    let unready = provider.unready();
    let id = Id::unique("ask question");
    // Laid out from the bottom up: the line under the field comes first.
    // The field says what the provider lacks, and Ask waits (#317).
    if let Some(why) = unready {
        ui.with_layout(Layout::top_down(Align::LEFT), |ui| {
            crate::pictograms::wrapped(ui, |ui| {
                ui.label(RichText::new(unready_line(t, why)).color(error));
                if crate::alt_keys::button(ui, icons::SETTINGS, t.ask_open_settings(), text)
                    .clicked()
                {
                    asked.push(AskAsked::Settings);
                }
            });
        });
    }
    // Up and Down in the field step through the questions asked
    // (obf-1231), taken before the one-line field moves its cursor.
    if ui.memory(|m| m.has_focus(id)) && !asking {
        for (key, older) in [(Key::ArrowUp, true), (Key::ArrowDown, false)] {
            if ui.input_mut(|i| i.consume_key(egui::Modifiers::NONE, key)) {
                panel.step(older);
            }
        }
    }
    ui.horizontal(|ui| {
        // The badge left of the field, greyed while a question is asked
        // (obf-1346).
        model_badge(ui, (t, tones), panel, provider, asked);
        let room = buttons_width(ui, t, panel).max(220.0) + ui.spacing().item_spacing.x;
        let width = (ui.available_width() - room).max(160.0);
        // What is typed and its hint at the answers' size, content's
        // (obf-1229).
        let font = egui::FontId::proportional(theme::content(ui, theme::CONTENT));
        let field = ui.add_enabled(
            !asking,
            crate::theme::field(ui, &mut panel.question)
                .id(id)
                .font(font.clone())
                .margin(theme::field_margin(ui, &font))
                .hint_text(RichText::new(t.ask_hint()).font(font))
                .text_color(text)
                .desired_width(width),
        );
        name_field(ui, &field, t.ask_hint());
        // What is typed is the newest step of Up and Down (obf-1231).
        if field.changed() {
            panel.typed();
        }
        if panel.focus && !asking {
            field.request_focus();
            if !ui.is_sizing_pass() && field.has_focus() {
                panel.focus = false;
            }
        }
        if std::mem::take(&mut panel.to_end)
            && let Some(mut state) = egui::text_edit::TextEditState::load(ui.ctx(), id)
        {
            let end = CCursor::new(panel.question.chars().count());
            state.cursor.set_char_range(Some(CCursorRange::one(end)));
            state.store(ui.ctx(), id);
        }
        let typed = !panel.question.trim().is_empty();
        let may = unready.is_none() && !asking && typed;
        let entered = field.lost_focus() && ui.input(|i| i.key_pressed(Key::Enter));
        if asking {
            if crate::alt_keys::button(ui, icons::STOP, t.ask_stop(), text).clicked() {
                asked.push(AskAsked::Stop);
            }
        } else if theme::main_action(ui, may, icons::QUESTION_ANSWER, t.ask_button())
            || (entered && may)
        {
            asked.push(AskAsked::Ask);
        }
        // New chat and Start over as Start over always was; Chats while
        // there are earlier chats; none while a question runs, so an
        // answer never lands in another chat (obf-1232).
        if !asking && !panel.exchanges.is_empty() {
            let new_chat = crate::alt_keys::button(ui, icons::ADD_COMMENT, t.ask_new_chat(), text);
            crate::spotlight::anchor(ui, "ask-new-chat", new_chat.rect);
            if new_chat.clicked() {
                asked.push(AskAsked::NewChat);
            }
        }
        if !asking && !panel.chats.is_empty() {
            chats_menu(ui, t, panel, asked);
        }
        if !asking
            && !panel.exchanges.is_empty()
            && crate::alt_keys::button(ui, icons::RESTART_ALT, t.ask_start_over(), text).clicked()
        {
            asked.push(AskAsked::StartOver);
        }
    });
    ui.add_space(6.0);
    changes_choice(ui, t, asking, may_change, asked);
}

/// How wide Chats' list grows before a first question is cut
/// (obf-1232).
const CHATS_WIDTH: f32 = 360.0;

/// How tall Chats' list grows before it scrolls: it holds up to 50.
const CHATS_HEIGHT: f32 = 400.0;

/// How wide the buttons after the question field are together: Ask or Stop, and New chat, Chats and Start over where they
/// show (obf-1232), so the field leaves them their room; the field
/// leaves 220 points at least, as it did for Ask and Start over.
fn buttons_width(ui: &Ui, t: &L10n, panel: &AskPanel) -> f32 {
    let asking = panel.asking.is_some();
    let thread = !asking && !panel.exchanges.is_empty();
    let mut words = vec![if asking { t.ask_stop() } else { t.ask_button() }];
    if thread {
        words.push(t.ask_new_chat());
    }
    if !asking && !panel.chats.is_empty() {
        words.push(t.ask_chats());
    }
    if thread {
        words.push(t.ask_start_over());
    }
    if crate::pictograms::on(ui.ctx()) {
        return words
            .into_iter()
            .map(|w| crate::pictograms::beside(ui, w, 0.0))
            .sum();
    }
    let font = egui::TextStyle::Button.resolve(ui.style());
    let padding = ui.spacing().button_padding.x;
    let gap = ui.spacing().item_spacing.x;
    words
        .into_iter()
        .map(|w| {
            let galley =
                ui.painter()
                    .layout_no_wrap(w.to_string(), font.clone(), egui::Color32::GRAY);
            galley.size().x + 2.0 * padding + gap
        })
        .sum()
}

/// Chats (obf-1232): a menu of the earlier chats, the one left last
/// first, each by its first question on one line; the one clicked is
/// opened.
fn chats_menu(ui: &mut Ui, t: &L10n, panel: &AskPanel, asked: &mut Vec<AskAsked>) {
    let text = ui.visuals().text_color();
    crate::pictograms::menu(ui, icons::FORUM, t.ask_chats(), text, |ui| {
        ui.set_max_width(CHATS_WIDTH);
        egui::ScrollArea::vertical()
            .max_height(CHATS_HEIGHT)
            .show(ui, |ui| {
                for (at, question) in panel.chats.iter().enumerate() {
                    let row = egui::Button::new(RichText::new(question).color(text)).truncate();
                    if crate::alt_keys::add(ui, row, icons::FORUM, question, text).clicked() {
                        asked.push(AskAsked::OpenChat(at));
                        ui.close();
                    }
                }
            });
    });
}

/// The model badge left of the question field (obf-1346): the model
/// asked, cut where it is long, with ▾; its click opens a list of the
/// models the provider listed that were not taken off (obf-1249), the
/// one asked marked, each picked by a click and with an x that takes it
/// off, one weak line while it lists none, and last "Other model…",
/// whose name Enter takes. Greyed while a question is asked.
fn model_badge(
    ui: &mut Ui,
    look: (&L10n, Tones),
    panel: &mut AskPanel,
    provider: &Provider,
    asked: &mut Vec<AskAsked>,
) {
    let t = look.0;
    let weak = ui.visuals().weak_text_color();
    let asking = panel.asking.is_some();
    let model = provider.model.trim();
    let shown = if model.is_empty() {
        t.desk_ask_model_none().to_string()
    } else if model.chars().count() > MODEL_CHARS {
        let cut: String = model.chars().take(MODEL_CHARS.saturating_sub(1)).collect();
        format!("{cut}…")
    } else {
        model.to_string()
    };
    let value = Some(BadgeValue::Choice(&shown));
    let icon = (icons::ASK_MODEL, None);
    let model_badge = ui
        .add_enabled_ui(!asking, |ui| {
            badge(ui, look, icon, t.ask_model(), value, true)
        })
        .inner;
    // The whole name where the badge cuts it.
    let model_badge = if !model.is_empty() && shown != model {
        model_badge.on_hover_text(model)
    } else {
        model_badge
    };
    crate::spotlight::anchor(ui, "ask-model", model_badge.rect);
    // A question asked closes the list, as it greys the badge.
    if asking {
        egui::Popup::close_id(ui.ctx(), egui::Popup::default_response_id(&model_badge));
    }
    egui::Popup::menu(&model_badge)
        .width(MODELS_WIDTH.max(model_badge.rect.width()))
        .accessible_name(t.desk_ask_models())
        .close_behavior(egui::PopupCloseBehavior::CloseOnClickOutside)
        .show(|ui| {
            let offered = offered_models(&panel.listed, &panel.removed);
            if offered.is_empty() {
                ui.label(RichText::new(t.desk_ask_models_none()).small().color(weak));
            }
            egui::ScrollArea::vertical()
                .max_height(MODELS_HEIGHT)
                .show(ui, |ui| model_rows(ui, t, provider, offered, asked));
            other_model(ui, t, panel, asked);
        });
}

/// The rows of the model badge's list (obf-1249): each model `offered`,
/// the one asked marked, picked by a click, with its x.
fn model_rows(
    ui: &mut Ui,
    t: &L10n,
    provider: &Provider,
    offered: Vec<String>,
    asked: &mut Vec<AskAsked>,
) {
    let text = ui.visuals().text_color();
    for model in offered {
        ui.horizontal(|ui| {
            let x = crate::pictograms::beside(ui, t.remove(), 24.0 + ui.spacing().item_spacing.x);
            let room = (ui.available_width() - x).max(0.0);
            let on = model == provider.model;
            let row = egui::Button::selectable(on, RichText::new(model.as_str()).color(text))
                .min_size(egui::vec2(room, 0.0));
            if crate::alt_keys::add(
                ui,
                row,
                Symbol::chosen(icons::ASK_MODEL, on),
                model.as_str(),
                text,
            )
            .clicked()
            {
                asked.push(AskAsked::Model(model.clone()));
                ui.close();
            }
            let remove = t.desk_ask_model_remove(&model);
            let x = match crate::pictograms::on(ui.ctx()) {
                true => {
                    let symbol = Symbol::bare(icons::CLOSE).said(&remove);
                    crate::pictograms::button(ui, symbol, t.remove(), text)
                }
                false => app::icon_button(ui, icons::CLOSE, &remove, text),
            };
            if x.clicked() {
                asked.push(AskAsked::RemoveModel(model.clone()));
            }
        });
    }
}

/// "Other model…" at the end of the model badge's list (obf-1346): a
/// name typed is the model asked once Enter takes it, and the list
/// closes; what is typed stays until then, also with the list closed.
fn other_model(ui: &mut Ui, t: &L10n, panel: &mut AskPanel, asked: &mut Vec<AskAsked>) {
    let text = ui.visuals().text_color();
    let id = Id::unique("ask other model");
    let edit = ui.add(
        theme::field(ui, &mut panel.other_model)
            .id(id)
            .hint_text(t.desk_ask_other_model())
            .text_color(text)
            .desired_width(ui.available_width()),
    );
    name_field(ui, &edit, t.desk_ask_other_model());
    let model = panel.other_model.trim();
    if edit.lost_focus() && ui.input(|i| i.key_pressed(Key::Enter)) && !model.is_empty() {
        asked.push(AskAsked::Model(model.to_string()));
        panel.other_model.clear();
        ui.close();
    }
}

/// Whether the model only reads or may change the Notes, over the question
/// field (obf-1419): both choices named side by side, the active one
/// filled, greyed while a question is asked.
fn changes_choice(
    ui: &mut Ui,
    t: &L10n,
    asking: bool,
    may_change: bool,
    asked: &mut Vec<AskAsked>,
) {
    let text = ui.visuals().text_color();
    ui.add_enabled_ui(!asking, |ui| {
        ui.horizontal(|ui| {
            for (change, icon, label) in [
                (false, icons::EDIT_OFF, t.phone_ask_read_only()),
                (true, icons::EDIT, t.phone_ask_may_change()),
            ] {
                let active = change == may_change;
                let choice = match active {
                    true => theme::primary(ui, !asking, icon, label),
                    false => crate::alt_keys::button(ui, icon, label, text),
                };
                choice.widget_info(|| {
                    egui::WidgetInfo::selected(
                        egui::accesskit::Role::Button,
                        !asking,
                        active,
                        label,
                    )
                });
                if choice.clicked() && !active {
                    asked.push(AskAsked::MayChange(change));
                }
            }
        });
    });
}

/// The questions asked, the oldest first (#315), each answered with
/// "Edit", greyed while a question is asked; then the one asked with its
/// status line, or the last not answered with its cause and fix (#317).
/// Once a question was asked or came back, it scrolls to the newest.
///
/// Under each answer stand the `changes` it made that wait, `at` the
/// answer each is of, and at the end those of no answer here; `show` is
/// the place to scroll to (obf-1418).
fn thread(
    ui: &mut Ui,
    (t, tones): (&L10n, Tones),
    panel: &mut AskPanel,
    provider: &Provider,
    (changes, at_answer, show): (&[ChangeShown], &[Option<usize>], Option<Option<usize>>),
    asked: &mut Vec<AskAsked>,
) {
    let of = |place: Option<usize>| -> Vec<usize> {
        at_answer
            .iter()
            .enumerate()
            .filter(|(_, at)| **at == place)
            .map(|(change, _)| change)
            .collect()
    };
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let error = ui.visuals().error_fg_color;
    let asking = panel.asking.is_some();
    let scroll = std::mem::take(&mut panel.scroll);
    // The newest: the one asked or not answered after the answers, else
    // the last answered.
    let newest = panel.exchanges.len().saturating_sub(usize::from(
        panel.asking.is_none() && panel.failed.is_none(),
    ));
    egui::ScrollArea::vertical()
        .id_salt("ask thread")
        .auto_shrink([false, false])
        .show(ui, |ui| {
            ui.spacing_mut().item_spacing.y = 10.0;
            for (at, exchange) in panel.exchanges.iter().enumerate() {
                if scroll && at == newest {
                    ui.scroll_to_cursor(Some(Align::TOP));
                }
                embossed(ui, tones, false, None, |ui| {
                    let edit = Some((t.edit(), !asking));
                    if question_bubble(ui, &exchange.question, edit) {
                        asked.push(AskAsked::Edit(at));
                    }
                    answer_rows(ui, t, (at, exchange, &exchange.answer), asked);
                    let held = of(Some(at));
                    if !held.is_empty() {
                        if show == Some(Some(at)) {
                            ui.scroll_to_cursor(Some(Align::TOP));
                        }
                        change_rows(ui, t, (changes, &held), Some(at), !asking, asked);
                    }
                });
            }
            if scroll && newest == panel.exchanges.len() {
                ui.scroll_to_cursor(Some(Align::TOP));
            }
            if let Some(question) = &panel.asking {
                embossed(ui, tones, false, None, |ui| {
                    question_bubble(ui, question, None);
                    ui.horizontal(|ui| {
                        ui.spinner();
                        let status = match panel.read {
                            0 => t.ask_asking(&provider.name()),
                            read => t.ask_asking_reading(&provider.name(), read as i64),
                        };
                        ui.label(RichText::new(status).color(weak));
                    });
                });
            } else if let Some(failed) = &panel.failed {
                embossed(ui, tones, false, None, |ui| {
                    question_bubble(ui, &failed.question, None);
                    ui.label(RichText::new(&failed.cause).color(error));
                    ui.label(RichText::new(&failed.fix).color(text));
                    if crate::alt_keys::button(
                        ui,
                        icons::INFO_OUTLINE,
                        t.ask_failure_details(),
                        text,
                    )
                    .clicked()
                    {
                        asked.push(AskAsked::Details);
                    }
                });
            }
            let held = of(None);
            if !held.is_empty() {
                if show == Some(None) {
                    ui.scroll_to_cursor(Some(Align::TOP));
                }
                embossed(ui, tones, false, None, |ui| {
                    ui.label(RichText::new(t.phone_ask_other_changes()).color(text));
                    change_rows(ui, t, (changes, &held), None, !asking, asked);
                });
            }
        });
}

/// The room a question's bubble leaves at its left where no Edit stands
/// beside it, as chat apps leave it (obf-1230).
const BUBBLE_ROOM: f32 = 48.0;

/// The room between a question's bubble and its words (obf-1230).
const BUBBLE_PAD: egui::Margin = egui::Margin::symmetric(12, 8);

/// A question of the thread as chat apps show one (obf-1230): at the
/// right in a bubble tinted with the accent's container tone, its bottom
/// right corner nearly square, no outline or shadow, so no card in the
/// card; its words at the answers' size, which grows with Text size as
/// they do; the answer stands under it at the left. With `edit`, its
/// words and whether it may be clicked, Edit stands at the bubble's left;
/// whether it was clicked.
fn question_bubble(ui: &mut Ui, question: &str, edit: Option<(&str, bool)>) -> bool {
    let (fill, ink) = theme::question_bubble(ui.visuals().dark_mode);
    let pad = BUBBLE_PAD.sum();
    let words_of_edit = edit.map(|(words, _)| words);
    let edit = edit.map(|(words, enabled)| {
        let label = RichText::new(words).color(ui.visuals().text_color());
        (label, enabled)
    });
    let room = match &edit {
        Some((label, _)) => {
            let words = egui::WidgetText::from(label.clone()).into_galley(
                ui,
                Some(egui::TextWrapMode::Extend),
                f32::INFINITY,
                egui::TextStyle::Button,
            );
            words.size().x + 2.0 * ui.spacing().button_padding.x + ui.spacing().item_spacing.x
        }
        None => BUBBLE_ROOM,
    };
    let font = egui::FontId::proportional(theme::content(ui, theme::CONTENT));
    let words = egui::WidgetText::from(RichText::new(question).font(font).color(ink)).into_galley(
        ui,
        Some(egui::TextWrapMode::Wrap),
        (ui.available_width() - room - pad.x).max(1.0),
        egui::FontSelection::Default,
    );
    let height = words.size().y + pad.y;
    let mut clicked = false;
    ui.allocate_ui_with_layout(
        egui::vec2(ui.available_width(), height),
        Layout::right_to_left(Align::Center),
        |ui| {
            egui::Frame::new()
                .fill(fill)
                .corner_radius(egui::CornerRadius {
                    nw: 16,
                    ne: 16,
                    sw: 16,
                    se: 4,
                })
                .inner_margin(BUBBLE_PAD)
                .show(ui, |ui| ui.add(egui::Label::new(words)));
            if let Some((label, enabled)) = edit {
                let text = ui.visuals().text_color();
                let button = egui::Button::new(label);
                let words = words_of_edit.unwrap_or_default();
                clicked =
                    crate::alt_keys::add_enabled(ui, enabled, button, icons::EDIT, words, text)
                        .clicked();
            }
        },
    );
    clicked
}

/// An answer as Markdown, its links opening the Notes they name, whether
/// it was cut off, whether a link to a Note not read was removed from it
/// (#294), the Notes it came from, then those the model also read
/// (#314), and in one row "Copy text", "Keep as Note" or that it was
/// kept, "Add to Note…", "Save as Markdown…" (#316) and "Report answer"
/// (obf-1193), Copy and Save only for an answer with words, then the
/// Note it was added to last.
fn answer_rows(
    ui: &mut Ui,
    t: &L10n,
    (at, exchange, answer): (usize, &Asked, &Answer),
    asked: &mut Vec<AskAsked>,
) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let look = BoxLook::default();
    // Content, as a Note's text, growing with Text size (obf-1229).
    let spots = text_marks_view::formatted_label(
        ui,
        (&answer.text, text_format::MARKDOWN, &look),
        (0, answer.text.len()),
        (Some(theme::CONTENT), text),
        false,
    );
    let of = Id::unique(("ask answer", at));
    text_marks_view::link_clicks(ui, of, &spots.links);
    text_marks_view::cover_clicks(ui, t, of, &spots.covers);
    if answer.cut {
        ui.label(RichText::new(t.ask_cut()).small().color(weak));
    }
    if answer.unchecked {
        ui.label(RichText::new(t.ask_unchecked()).small().color(weak));
    }
    for (heading, notes) in [
        (t.ask_from_notes(), &exchange.sources),
        (t.ask_also_read(), &exchange.also_read),
    ] {
        if notes.is_empty() {
            continue;
        }
        ui.label(RichText::new(heading).small().color(weak));
        for (id, title) in notes {
            let colour = ui.visuals().hyperlink_color;
            let link = ui.link(RichText::new(title).color(colour));
            crate::alt_keys::mark_link(ui, &link, title, colour);
            let link = link.on_hover_cursor(egui::CursorIcon::PointingHand);
            if link.clicked() {
                asked.push(AskAsked::OpenNote(id.clone()));
            }
        }
    }
    // An answer without words has nothing to copy or save.
    let words = !answer.text.trim().is_empty();
    // Lesser actions inside the card: text buttons with their icons
    // (obf-1103).
    crate::pictograms::wrapped(ui, |ui| {
        if words && design::text_button(ui, icons::COPY, t.copy_text()).clicked() {
            asked.push(AskAsked::Copy(at));
        }
        match &exchange.kept {
            None => {
                if design::text_button(ui, icons::NOTE_ADD, t.ask_keep()).clicked() {
                    asked.push(AskAsked::Keep(at));
                }
            }
            Some(note) => {
                let colour = ui.visuals().hyperlink_color;
                let link = ui.link(RichText::new(t.ask_kept()).color(colour));
                crate::alt_keys::mark_link(ui, &link, t.ask_kept(), colour);
                if link.clicked() {
                    asked.push(AskAsked::OpenNote(note.clone()));
                }
            }
        }
        if design::text_button(ui, icons::ADD_TO_NOTE, t.add_to_note()).clicked() {
            asked.push(AskAsked::AddToNote(at));
        }
        if words && design::text_button(ui, icons::SAVE_FILE, t.save_as_markdown()).clicked() {
            asked.push(AskAsked::Save(at));
        }
        if design::text_button(ui, icons::REPORT, t.desk_ask_report()).clicked() {
            asked.push(AskAsked::Report(at));
        }
    });
    if let Some((note, title)) = &exchange.added {
        let colour = ui.visuals().hyperlink_color;
        let words = t.ask_added_to(title);
        let link = ui.link(RichText::new(&words).color(colour));
        crate::alt_keys::mark_link(ui, &link, &words, colour);
        if link.clicked() {
            asked.push(AskAsked::OpenNote(note.clone()));
        }
    }
}

/// What the answer `text` hands to another app (#316), as a Note's
/// formatted text goes (#129): its Markdown source with each item that
/// starts with a box as a task list item, its links as written, and
/// beside it the HTML, whose app links are their labels (ADR 0046).
pub fn answer_share(text: &str) -> NoteShare {
    let text = text.trim();
    let tasks = markdown::task_lists(text);
    NoteShare {
        text: tasks.clone(),
        html: Some(markdown::html(text)),
        markdown: tasks,
        photos: Vec::new(),
        recordings: Vec::new(),
        attachments: Vec::new(),
    }
}

/// What Keep as Note keeps and Add to Note… adds of a question and its
/// answer (#316): the question its first line, the answer with its links
/// after it, as Markdown.
pub fn kept_text(asked: &Asked) -> String {
    format!("{}\n\n{}", asked.question.trim(), asked.answer.text.trim())
}

/// The longest a `mailto:` link of Report answer gets, which every mail
/// app and system takes (obf-1193).
pub const REPORT_LIMIT: usize = 1800;

/// What the mail of Report answer says under an answer cut to fit.
pub const REPORT_CUT: &str = "(The answer was cut to fit a mail.)";

/// The `mailto:` link of Report answer (obf-1193): to the developer, the
/// question, the answer, the provider and the model it was asked of and
/// this app's version, nothing else. A link longer than
/// [`REPORT_LIMIT`] cuts the answer with "…" and says so, and the
/// question too where the answer leaves it no room.
pub fn report_url(asked: &Asked) -> String {
    let question = asked.question.trim();
    let answer = asked.answer.text.trim();
    let whole = report_link(asked, (question, answer), false);
    if whole.len() <= REPORT_LIMIT {
        return whole;
    }
    // What the link holds besides the question and the answer.
    let room = REPORT_LIMIT.saturating_sub(report_link(asked, ("", ""), true).len());
    // The question keeps what the answer leaves, at least half the room;
    // the answer then all the room the question leaves.
    let kept = encoded_len(answer).min(room / 2);
    let question = cut(question, room.saturating_sub(kept));
    let short = cut(answer, room.saturating_sub(encoded_len(&question)));
    report_link(asked, (&question, &short), short != answer)
}

/// The `mailto:` link of Report answer with `question` and `answer` as
/// given, and [`REPORT_CUT`] under the answer when it `was_cut`.
fn report_link(asked: &Asked, (question, answer): (&str, &str), was_cut: bool) -> String {
    let note = if was_cut {
        format!("\n{REPORT_CUT}")
    } else {
        String::new()
    };
    let body = format!(
        "Question:\n{question}\n\nAnswer:\n{answer}{note}\n\nProvider: {}\nModel: {}\nVersion: {}",
        asked.provider,
        asked.model,
        env!("CARGO_PKG_VERSION"),
    );
    format!(
        "mailto:{REPORT_MAIL}?subject={}&body={}",
        app::percent_encoded(&format!("{}: an answer of Ask", oldbrainfix_core::APP_NAME)),
        app::percent_encoded(&body),
    )
}

/// How long `text` is percent-encoded.
fn encoded_len(text: &str) -> usize {
    app::percent_encoded(text).len()
}

/// `text` as far as it fits into `room` percent-encoded, ended with "…"
/// where it was cut.
fn cut(text: &str, room: usize) -> String {
    if encoded_len(text) <= room {
        return text.to_string();
    }
    let room = room.saturating_sub(encoded_len("…"));
    let mut taken: usize = 0;
    let mut out = String::new();
    let mut one = [0u8; 4];
    for c in text.chars() {
        let len = encoded_len(c.encode_utf8(&mut one));
        if taken.saturating_add(len) > room {
            break;
        }
        taken = taken.saturating_add(len);
        out.push(c);
    }
    out.push('…');
    out
}

/// What the provider's card edits: the protocol, the base URL, model
/// and key as typed, and "Let the model think" (#318).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AskFields {
    pub protocol: Protocol,
    pub url: String,
    pub model: String,
    pub key: String,
    pub thinks: bool,
}

impl AskFields {
    /// The fields of `provider`; its base URL and model empty where they
    /// are the defaults, which the fields show as their hints.
    pub fn of(provider: &Provider) -> AskFields {
        let default_model = match provider.protocol {
            Protocol::Anthropic => oldbrainfix_core::ask::ANTHROPIC_MODEL,
            Protocol::OpenAi => "",
        };
        AskFields {
            protocol: provider.protocol,
            url: match provider.url.as_str() {
                oldbrainfix_core::ask::OPENAI_URL | oldbrainfix_core::ask::ANTHROPIC_URL => {
                    String::new()
                }
                url => url.to_string(),
            },
            model: if provider.model == default_model {
                String::new()
            } else {
                provider.model.clone()
            },
            key: provider.key.clone(),
            thinks: provider.thinks,
        }
    }
}

/// A change made on the provider's card.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum AskSetting {
    Protocol(Protocol),
    Url(String),
    Model(String),
    Key(String),
    /// "Let the model think" switched on or off (#318).
    Thinks(bool),
}

/// The provider's card in the AI settings (#335): what it is for, the protocol as
/// radio buttons, the base URL of an OpenAI-compatible provider, the
/// model and the API key, hidden as it is typed, and that the key stays
/// on this computer; under the base URL why it cannot be asked, when it
/// cannot; for an OpenAI-compatible provider "Let the model think", and
/// last the models tried with Ask, with their size and what they need
/// (#318). `at` scrolls to it, as the Ask panel asks when the provider
/// cannot be asked.
pub fn settings_card(
    ui: &mut Ui,
    t: &L10n,
    tones: Tones,
    fields: &mut AskFields,
    at: bool,
) -> Option<AskSetting> {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let mut changed = None;
    embossed(ui, tones, false, None, |ui| {
        let title = ui.label(RichText::new(t.ask_settings_title()).strong());
        if at {
            title.scroll_to_me_animation(
                Some(egui::Align::TOP),
                egui::style::ScrollAnimation::none(),
            );
        }
        ui.label(RichText::new(t.ask_settings_intro()).small().color(weak));
        let mut protocol = fields.protocol;
        let options = [
            (Protocol::Anthropic, t.ask_anthropic().to_string()),
            (Protocol::OpenAi, t.ask_openai().to_string()),
        ];
        if crate::app::radio_column(ui, &mut protocol, options) && protocol != fields.protocol {
            changed = Some(AskSetting::Protocol(protocol));
        }
        let field = |ui: &mut Ui,
                     value: &mut String,
                     (id, label, hint): (&str, &str, &str),
                     password: bool| {
            ui.label(RichText::new(label).color(text));
            let width = ui.available_width().min(420.0);
            if !password {
                let edit = ui.add(
                    crate::theme::field(ui, value)
                        .id(Id::unique(("ask setting", id)))
                        .hint_text(hint)
                        .text_color(text)
                        .desired_width(width),
                );
                name_field(ui, &edit, label);
                return edit.changed();
            }
            // A hidden one shows what is typed by the eye beside it
            // (obf-1398).
            let key = crate::covered::secret_key(ui, ("ask setting", id));
            let open = crate::covered::secret_shown(ui.ctx(), key);
            ui.horizontal(|ui| {
                let edit = ui.add(
                    crate::theme::field(ui, value)
                        .id(Id::unique(("ask setting", id)))
                        .hint_text(hint)
                        .password(!open)
                        .text_color(text)
                        .desired_width(width),
                );
                name_field(ui, &edit, label);
                crate::covered::eye(ui, t, key, open);
                edit.changed()
            })
            .inner
        };
        if fields.protocol == Protocol::OpenAi {
            let hint = oldbrainfix_core::ask::OPENAI_URL;
            if field(ui, &mut fields.url, ("url", t.ask_url(), hint), false) {
                changed = Some(AskSetting::Url(fields.url.clone()));
            }
            ui.label(RichText::new(t.ask_url_detail()).small().color(weak));
            let url = match fields.url.trim() {
                "" => hint,
                url => url,
            };
            if !oldbrainfix_core::ask::url_allowed(url) {
                let error = ui.visuals().error_fg_color;
                ui.label(RichText::new(t.ask_unready_url()).color(error));
            }
        }
        let model_hint = match fields.protocol {
            Protocol::Anthropic => oldbrainfix_core::ask::ANTHROPIC_MODEL,
            Protocol::OpenAi => t.ask_model_hint(),
        };
        if field(
            ui,
            &mut fields.model,
            ("model", t.ask_model(), model_hint),
            false,
        ) {
            changed = Some(AskSetting::Model(fields.model.clone()));
        }
        let key_hint = match fields.protocol {
            Protocol::Anthropic => "",
            Protocol::OpenAi => t.ask_key_none(),
        };
        if field(ui, &mut fields.key, ("key", t.ask_key(), key_hint), true) {
            changed = Some(AskSetting::Key(fields.key.clone()));
        }
        ui.label(RichText::new(t.ask_key_stays()).small().color(weak));
        // In the words the search of the Settings' row "AI…" finds
        // (`ai_settings_words` in app.rs).
        if fields.protocol == Protocol::OpenAi {
            let mut thinks = fields.thinks;
            if theme::checkbox(ui, &mut thinks, RichText::new(t.ask_thinks()).color(text)).changed()
            {
                fields.thinks = thinks;
                changed = Some(AskSetting::Thinks(thinks));
            }
            ui.label(RichText::new(t.ask_thinks_detail()).small().color(weak));
        }
        ui.add_space(4.0);
        ui.label(RichText::new(t.ask_models_title()).color(text));
        ui.label(RichText::new(t.ask_models_intro()).small().color(weak));
        for model in [t.ask_model_qwen25(), t.ask_model_qwen3()] {
            ui.label(RichText::new(model).small().color(weak));
        }
    });
    changed
}
