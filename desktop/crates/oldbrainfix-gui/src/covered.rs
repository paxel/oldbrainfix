//! Covered text on the desktop's screen (obf-1190, ADR 0062): the words
//! of `||secret||` in a formatted text are drawn as dots on a grey ground
//! wherever the text shows, until a click uncovers them, and a click on
//! them covers them again. Nothing of it is stored: which covered text a
//! click uncovered is kept here for the place it is drawn in, by the
//! window, the layer and the text, and forgotten the first frame it is
//! not drawn there (the dialog closed, another Note shown, the text
//! changed) and while its window is not focused or minimised.
//!
//! In the editor's field the words of covered text keep every character
//! for the cursor and are drawn invisibly on the grey ground, unless the
//! cursor is in them while the field and its window have the keyboard
//! ([`field_cursor`]).
//!
//! A preview, a title or a name drawn as a plain string, such as a
//! window's title or a card's name for a screen reader, takes the text
//! as it reads with each covered text as "•••", as the core gives it
//! ([`text_format::screen`], [`Note::shown_name`]) and the phone shows
//! it, which tells nothing of its length ([`screen_text`],
//! [`shown_name`]); search, copy, share, the AI and the sync go on
//! reading the visible text with the words.

use std::collections::HashMap;
use std::sync::Arc;

use egui::text::{ByteIndex, LayoutJob, LayoutSection};
use egui::{Color32, Context, Id, Stroke, TextFormat, Ui};
use oldbrainfix_core::markdown::{self, Span, SpanKind};
use oldbrainfix_core::{Note, text_format};

/// What a covered word's characters are drawn as: one dot each, the
/// spaces between words kept.
pub const DOT: char = '•';

/// Stands for a covered text's dots in the source until it is read as
/// the visible text: a character no mark is made of, which keeps the
/// marks around it as they flank.
const HOLD: char = '\u{E000}';

/// How many dots a covered text is in a preview, whatever its length.
const PREVIEW_DOTS: usize = 3;

/// The covered text of one text drawn in one place: where what was
/// uncovered there is kept, and the covered spans uncovered, each by
/// where it starts in the source.
#[derive(Debug, Clone, PartialEq)]
pub struct Shown {
    pub key: Id,
    pub open: Vec<usize>,
}

impl Shown {
    /// Whether the covered span starting at `start` is uncovered.
    pub fn is_open(&self, start: usize) -> bool {
        self.open.contains(&start)
    }
}

/// The covered spans uncovered in a place, and the pass they were last
/// drawn in.
#[derive(Debug, Clone, Default)]
struct Opened {
    pass: u64,
    starts: Vec<usize>,
}

type Opens = HashMap<Id, Opened>;

fn opens_id() -> Id {
    Id::unique("covered text uncovered")
}

/// Whether the window drawn now is in the background: not focused, or
/// minimised. Covered text shows nowhere in it then.
pub fn away(ctx: &Context) -> bool {
    ctx.input(|i| !i.focused || i.viewport().minimized == Some(true))
}

/// The covered text of the source `text` drawn by `ui`: what was
/// uncovered there and drawn in the pass before, nothing in a window in
/// the background. `None` for a text without two bars.
pub fn shown(ui: &Ui, text: &str) -> Option<Arc<Shown>> {
    if !text.contains("||") {
        return None;
    }
    let ctx = ui.ctx();
    let place = ("covered text", ctx.viewport_id(), ui.layer_id());
    let key = Id::unique(place).with(egui::util::hash(text));
    let open = opened(ctx, key);
    Some(Arc::new(Shown { key, open }))
}

/// What was uncovered at `key` and drawn in the pass before, which this
/// pass draws again; nothing, and forgotten, in a window in the
/// background or after a pass it was not drawn in.
fn opened(ctx: &Context, key: Id) -> Vec<usize> {
    let pass = ctx.cumulative_pass_nr();
    let away = away(ctx);
    ctx.data_mut(|d| {
        let opens = d.get_temp_mut_or_default::<Opens>(opens_id());
        let Some(opened) = opens.get_mut(&key) else {
            return Vec::new();
        };
        if away || opened.pass.saturating_add(1) < pass {
            opens.remove(&key);
            return Vec::new();
        }
        opened.pass = pass;
        opened.starts.clone()
    })
}

/// Where a secret that lies in no text, such as a Login's password
/// (obf-1195), is kept uncovered while `ui` draws it: by the window, the
/// layer and `of`.
pub fn secret_key(ui: &Ui, of: impl std::hash::Hash + std::fmt::Debug) -> Id {
    let ctx = ui.ctx();
    Id::unique(("covered secret", ctx.viewport_id(), ui.layer_id())).with(of)
}

/// Whether the secret kept at `key` is uncovered, as covered text is: a
/// click on its eye uncovered it ([`toggle_secret`]), and it was drawn in
/// the pass before in a window that is not in the background. Drawn
/// only after this is asked, every pass.
pub fn secret_shown(ctx: &Context, key: Id) -> bool {
    !opened(ctx, key).is_empty()
}

/// Uncovers the secret kept at `key`, or covers it again.
pub fn toggle_secret(ctx: &Context, key: Id) {
    toggle(ctx, key, 0);
}

/// The room a field leaves beside it for its [`eye`].
/// With Pictograms on (obf-1422) that is the wider of its two names.
pub fn eye_room(ui: &Ui, t: &crate::l10n::L10n) -> f32 {
    [t.secret_show(), t.secret_hide()]
        .into_iter()
        .map(|said| crate::pictograms::beside(ui, said, 32.0))
        .fold(0.0, f32::max)
}

/// The eye beside a field that hides what is typed (obf-1398), as a
/// Login's password has it: a click shows what the field at `key`
/// holds, the next hides it again. `open` is [`secret_shown`], asked
/// before the field was drawn.
pub fn eye(ui: &mut Ui, t: &crate::l10n::L10n, key: Id, open: bool) {
    let (icon, said) = match open {
        true => (crate::icons::HIDE_SECRET, t.secret_hide()),
        false => (crate::icons::SHOW_SECRET, t.secret_show()),
    };
    let text = ui.visuals().text_color();
    if crate::app::icon_button(ui, icon, said, text).clicked() {
        toggle_secret(ui.ctx(), key);
    }
}

/// Uncovers the covered span starting at `start` of the text kept at
/// `key`, or covers it again.
pub fn toggle(ctx: &Context, key: Id, start: usize) {
    let pass = ctx.cumulative_pass_nr();
    ctx.data_mut(|d| {
        let opens = d.get_temp_mut_or_default::<Opens>(opens_id());
        let opened = opens.entry(key).or_default();
        opened.pass = pass;
        match opened.starts.iter().position(|&s| s == start) {
            Some(i) => {
                opened.starts.remove(i);
            }
            None => opened.starts.push(start),
        }
    });
    ctx.request_repaint();
}

/// The ground covered words lie on, in the light or the `dark` look.
pub fn ground(dark: bool) -> Color32 {
    if dark {
        Color32::from_gray(0x5A)
    } else {
        Color32::from_gray(0xB4)
    }
}

/// `words`, the visible words of a covered span, as they are drawn
/// covered: a dot for each character, the spaces kept.
pub fn dots(words: &str) -> String {
    words
        .chars()
        .map(|c| if c.is_whitespace() { c } else { DOT })
        .collect()
}

/// The selection of the edit field `id` holding the formatted `text`, in
/// bytes, while the field and its window have the keyboard and `text`
/// may hold covered text: the covered text it lies in shows its words.
pub fn field_cursor(ui: &Ui, id: Id, text: &str) -> Option<(usize, usize)> {
    if !text.contains("||") || away(ui.ctx()) || !ui.memory(|m| m.has_focus(id)) {
        return None;
    }
    Some(crate::format_bar::selection(ui, id, text))
}

/// Draws the field `id` again once its cursor moved after it was laid
/// out with the cursor `laid` ([`field_cursor`]), so covered text it
/// moved into or out of shows so at once.
pub fn follow_cursor(ui: &Ui, id: Id, text: &str, laid: Option<(usize, usize)>) {
    if field_cursor(ui, id, text) != laid {
        ui.ctx().request_repaint();
    }
}

/// Whether the cursor or the selection `cursor` lies in the words
/// `from..to` of a covered span, its marks' inner edges included, as the
/// format bar finds a format there.
pub fn holds((from, to): (usize, usize), cursor: Option<(usize, usize)>) -> bool {
    cursor.is_some_and(|(a, b)| from <= a && b <= to)
}

/// `format` as covered words are drawn in a field: nothing of them but
/// the covered ground behind them.
pub fn hidden(format: &TextFormat, dark: bool) -> TextFormat {
    let mut hidden = format.clone();
    hidden.color = Color32::TRANSPARENT;
    hidden.background = ground(dark);
    hidden.expand_bg = 1.0;
    hidden.underline = Stroke::NONE;
    hidden.strikethrough = Stroke::NONE;
    hidden
}

/// `job`, laid out byte for byte from the formatted `text` in a field
/// that draws it as written, such as Add a part's, the words of its
/// covered text [`hidden`], but those the selection `cursor` lies in
/// ([`field_cursor`]).
pub fn hide_in_job(job: &mut LayoutJob, text: &str, cursor: Option<(usize, usize)>, dark: bool) {
    if !text.contains("||") {
        return;
    }
    fn words(spans: &[Span], out: &mut Vec<(usize, usize)>) {
        for span in spans {
            match span.kind {
                SpanKind::Covered => out.push((span.content_start, span.content_end)),
                _ => words(&span.children, out),
            }
        }
    }
    let mut ranges = Vec::new();
    for block in markdown::parsed(text).iter() {
        words(&block.spans, &mut ranges);
    }
    ranges.retain(|&range| !holds(range, cursor));
    if ranges.is_empty() {
        return;
    }
    ranges.sort_unstable();
    let sections = std::mem::take(&mut job.sections);
    let mut out = Vec::with_capacity(
        sections
            .len()
            .saturating_add(ranges.len().saturating_mul(2)),
    );
    for section in sections {
        let (start, end) = (section.byte_range.start.0, section.byte_range.end.0);
        let mut at = start;
        let mut piece = |a: usize, b: usize, format: TextFormat| {
            if a < b {
                let lead = if a == start {
                    section.leading_space
                } else {
                    0.0
                };
                out.push(LayoutSection {
                    leading_space: lead,
                    wrap_indent: 0.0,
                    byte_range: ByteIndex(a)..ByteIndex(b),
                    format,
                });
            }
        };
        for &(from, to) in &ranges {
            let (a, b) = (from.max(at), to.min(end));
            if a >= b {
                continue;
            }
            piece(at, a, section.format.clone());
            piece(a, b, hidden(&section.format, dark));
            at = b;
        }
        piece(at, end, section.format);
    }
    job.sections = out;
}

/// `text` in `format` as it reads ([`text_format::visible`]), each
/// covered text as "•••": what a preview, a title or a name shows on the
/// screen, the core's [`text_format::screen`].
pub fn screen_text(format: &str, text: &str) -> String {
    text_format::screen(format, text)
}

/// The text of `note` as it reads ([`Note::visible_text`]), each covered
/// text as "•••" ([`Note::screen_text`]).
pub fn visible_text(note: &Note) -> String {
    note.screen_text()
}

/// The name `note` is shown by ([`Note::shown_name`]), which shows each
/// covered text of its own text as "•••".
pub fn shown_name(note: &Note) -> String {
    note.shown_name()
}

/// From how many bytes on a Note's text counts as long for
/// [`card_name`].
const LONG: usize = 50_000;

/// [`shown_name`] of `note` for its card: of a long text read once, and
/// again only when the Note changed, not in each frame the card is drawn
/// in (obf-1385).
pub fn card_name(ctx: &Context, note: &Note) -> Arc<str> {
    if note.text.len() < LONG {
        return shown_name(note).into();
    }
    let id = Id::unique(("card name", &note.id));
    let kept: Option<Arc<(Note, Arc<str>)>> = ctx.data(|d| d.get_temp(id));
    if let Some(kept) = kept.filter(|k| k.0 == *note) {
        return kept.1.clone();
    }
    let name: Arc<str> = shown_name(note).into();
    ctx.data_mut(|d| d.insert_temp(id, Arc::new((note.clone(), name.clone()))));
    name
}

/// The source `text` in `format` as written, each covered text, its
/// marks too, as "•••": a text shown as written, such as a crash copy's
/// name.
pub fn screen_source(format: &str, text: &str) -> String {
    match held(format, text) {
        Some(held) => held.replace(HOLD, &DOT.to_string()),
        None => text.to_string(),
    }
}

/// The formatted `text` with each covered span, marks and all, replaced
/// by [`PREVIEW_DOTS`] of [`HOLD`]; `None` for a text that holds none.
fn held(format: &str, text: &str) -> Option<String> {
    if format != text_format::MARKDOWN || !text.contains("||") {
        return None;
    }
    fn outer<'a>(spans: &'a [Span], out: &mut Vec<&'a Span>) {
        for span in spans {
            match span.kind {
                SpanKind::Covered => out.push(span),
                _ => outer(&span.children, out),
            }
        }
    }
    let blocks = markdown::parsed(text);
    let mut covered = Vec::new();
    for block in blocks.iter() {
        outer(&block.spans, &mut covered);
    }
    if covered.is_empty() {
        return None;
    }
    covered.sort_by_key(|s| s.start);
    let mut out = String::with_capacity(text.len());
    let mut at = 0;
    for span in covered {
        let Some(before) = text.get(at..span.start) else {
            continue;
        };
        out.push_str(before);
        out.extend(std::iter::repeat_n(HOLD, PREVIEW_DOTS));
        at = span.end;
    }
    out.push_str(text.get(at..).unwrap_or_default());
    Some(out)
}

#[cfg(test)]
mod tests;
