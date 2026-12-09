//! A rich paste into a text of the Note dialog (obf-1174, ADR 0033), as
//! the phone's `TwoRowTextField` has it: where the clipboard carries
//! HTML with formats the subset keeps, as Word, Teams and web pages put
//! it there ([`file_text::pasted_markdown`]), a formatted text takes its
//! Markdown, and a plain one asks once "Make this a formatted text?":
//! Yes makes it formatted and pastes the Markdown, No pastes the words.
//! Ctrl+Shift+V pastes the words alone, as other apps do; a Code text
//! takes the clipboard's text exactly; a paste that looks like code
//! keeps "Keep as code" (#213).
//!
//! Ctrl+V, Paste of the right-click menu and of Edit all come to the
//! field as a paste event: it is rewritten, or held for the question,
//! before the field takes it.

use egui::{Context, Event, Frame, Id, Key, Margin, Modifiers, RichText, Ui, ViewportCommand};
use oldbrainfix_core::{file_text, text_format};

use crate::design;
use crate::l10n::L10n;
use crate::text_menu;
use crate::theme::{self, Tones};

/// A rich paste into a plain text, waiting for the answer: its words,
/// its Markdown and the selection it replaces, in bytes.
#[derive(Clone)]
struct Waiting {
    words: String,
    markdown: String,
    at: (usize, usize),
}

/// What the question was answered: whether the text is to be formatted,
/// what goes in, and the selection it replaces, in bytes.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Answer {
    pub formatted: bool,
    pub pasted: String,
    pub at: (usize, usize),
}

fn waiting_id(id: Id) -> Id {
    id.with("rich paste waiting")
}

/// Where the pass the question was last shown in is kept.
fn asking_id() -> Id {
    Id::unique("rich paste asking")
}

/// Where the pass the question was answered in is kept.
fn answered_id(id: Id) -> Id {
    id.with("rich paste answered")
}

/// What a paste into the field `id`, which has the keyboard and holds no
/// Code text, comes to, before the field takes its input: Ctrl+Shift+V
/// pastes the clipboard's text as it is; a paste whose clipboard carries
/// HTML with formats goes in as its Markdown into a `formatted` text,
/// and is held for [`question`] in a plain one with the field's
/// selection `at`. Where the field `offers_code`, a paste that looks
/// like code stays as it is. Whether a paste was rewritten as Markdown,
/// which then offers no code.
pub fn take(
    ui: &mut Ui,
    id: Id,
    (formatted, offers_code): (bool, bool),
    at: (usize, usize),
) -> bool {
    let ctx = ui.ctx().clone();
    if ui.input_mut(|i| i.consume_key(Modifiers::COMMAND | Modifiers::SHIFT, Key::V)) {
        // The words alone, as they are: no rewriting follows. Where the
        // clipboard cannot be read here, the window is asked, as Paste of
        // the menu asks it; its HTML cannot be read then either.
        match text_menu::clipboard_text(&ctx) {
            Some(words) => ui.input_mut(|i| i.events.push(Event::Paste(words))),
            None => ctx.send_viewport_cmd(ViewportCommand::RequestPaste),
        }
        return false;
    }
    let pasted = ui.input(|i| {
        i.events.iter().enumerate().find_map(|(at, e)| match e {
            Event::Paste(words) => Some((at, words.clone())),
            _ => None,
        })
    });
    let Some((event, words)) = pasted else {
        return false;
    };
    if offers_code && words.chars().nth(1).is_some() && text_format::looks_like_code(&words) {
        return false;
    }
    let Some(markdown) =
        text_menu::clipboard_html(&ctx).and_then(|html| file_text::pasted_markdown(&html, &words))
    else {
        return false;
    };
    ui.input_mut(|i| {
        if formatted {
            if let Some(Event::Paste(kept)) = i.events.get_mut(event) {
                kept.clone_from(&markdown);
            }
        } else {
            i.events.remove(event);
        }
    });
    if !formatted {
        let waiting = Waiting {
            words,
            markdown,
            at,
        };
        ctx.data_mut(|d| d.insert_temp(waiting_id(id), waiting));
    }
    formatted
}

/// Whether a rich paste into the field `id` waits for [`question`], or
/// it was answered just now: the field is still edited, though the
/// question took the keyboard, which goes back to the field after it.
pub fn waits(ctx: &Context, id: Id) -> bool {
    let answered = ctx.data(|d| d.get_temp::<u64>(answered_id(id)));
    ctx.data(|d| d.get_temp::<Waiting>(waiting_id(id)))
        .is_some()
        || answered.is_some_and(|pass| ctx.cumulative_pass_nr() <= pass.saturating_add(2))
}

/// Whether the question is open over the Note dialog, shown in this
/// frame or the one before: the Note dialog's Esc is then the
/// question's.
pub fn asking(ctx: &Context) -> bool {
    let shown = ctx.data(|d| d.get_temp::<u64>(asking_id()));
    shown.is_some_and(|pass| ctx.cumulative_pass_nr() <= pass.saturating_add(2))
}

/// "Make this a formatted text?" over the Note dialog while a rich paste
/// into the field `id` waits, with No and Yes: Yes gives its Markdown to
/// paste into the text made formatted, No its words; closed by Esc or a
/// click beside it, it pastes nothing.
pub fn question(ui: &Ui, (t, tones): (&L10n, Tones), id: Id) -> Option<Answer> {
    let ctx = ui.ctx().clone();
    let waiting: Waiting = ctx.data(|d| d.get_temp(waiting_id(id)))?;
    let pass = ctx.cumulative_pass_nr();
    ctx.data_mut(|d| d.insert_temp(asking_id(), pass));
    let frame = Frame::NONE
        .fill(tones.card)
        .corner_radius(theme::CARD_RADIUS)
        .inner_margin(Margin::same(20));
    let mut answer = None;
    let modal = egui::Modal::new(id.with("rich paste question"))
        .frame(frame)
        .show(&ctx, |ui| {
            ui.set_width(380.0);
            ui.spacing_mut().item_spacing.y = 10.0;
            let text = ui.visuals().text_color();
            design::dialog_title(ui, t.rich_paste_question());
            ui.label(RichText::new(t.rich_paste_body()).color(text));
            ui.horizontal_wrapped(|ui| {
                if design::row_button(ui, t.no()).clicked() {
                    answer = Some(false);
                }
                if theme::primary(ui, true, t.yes()).clicked() {
                    answer = Some(true);
                }
            });
        });
    if answer.is_none() && !modal.should_close() {
        return None;
    }
    ctx.data_mut(|d| {
        d.remove::<Waiting>(waiting_id(id));
        d.insert_temp(answered_id(id), pass);
    });
    let formatted = answer?;
    Some(Answer {
        formatted,
        pasted: if formatted {
            waiting.markdown
        } else {
            waiting.words
        },
        at: waiting.at,
    })
}

/// `text` with `answer`'s paste in place of its selection, and where
/// the cursor goes after it, in bytes; at the end where the selection
/// no longer fits the text.
pub fn pasted(text: &str, answer: &Answer) -> (String, usize) {
    let (start, end) = answer.at;
    let (head, tail) = match (text.get(..start), text.get(end..)) {
        (Some(head), Some(tail)) if start <= end => (head, tail),
        _ => (text, ""),
    };
    let changed = format!("{head}{}{tail}", answer.pasted);
    (changed, head.len().saturating_add(answer.pasted.len()))
}
