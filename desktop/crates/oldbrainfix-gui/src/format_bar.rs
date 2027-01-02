//! The format bar of the desktop's Note editor (#127, ADR 0033), with the
//! phone's buttons: ☐ at the cursor (ADR 0035), bold, italic,
//! strike-through, underline, the kind of a line (obf-1189: normal
//! text, the two headings, bulleted and numbered items or a quote), a
//! link, a text colour, a highlight (obf-1182) and a
//! font size (obf-1181, ADR 0059), a ring around words and an arrow from
//! words to words (obf-1184, ADR 0061), Cover last, which covers words on
//! the screen until they are clicked (obf-1190, ADR 0062), code, a code
//! block (#212), an item one level in and out, three levels deep
//! (obf-1187; Tab and Shift+Tab in the field do it too), and a table (#128),
//! which the window puts in or opens; in the Note dialog also Image
//! (obf-1183), whose menu places one of the Note's photos in the text. The Amend field has the bar too,
//! without ☐, as the phone's "Add to Note". Each works on the selection of the
//! edit field, or on the word at its cursor, with the core's helpers; a
//! button whose format holds there shows it. The line kind, the text
//! colour, the highlight and the font size open a menu of their choices,
//! the one shown there marked, and say it to a screen reader. The
//! bar sits above the field and never keeps the keyboard: the field has
//! it again after a click, its selection on what was formatted, and after
//! a menu closed with nothing picked.
//!
//! Arrow takes two steps (obf-1184): it keeps the selection, or the word
//! at the cursor, as the arrow's start, and the bar gets a line under its
//! buttons, "Select the words the arrow points to", with Put the arrow,
//! which puts it on to the selection or the word at the cursor then, and
//! Cancel; Esc cancels too. Ring shows highlighted in ringed words, where
//! it takes that ring off. Ring and Arrow are greyed in a cell of a table,
//! as the colours are. Cover is greyed there too: a table's cell holds no
//! covered text.

use egui::text::{CCursor, CCursorRange};
use egui::widgets::text_edit::TextEditState;
use egui::{
    Color32, FontId, Id, Key, Modifiers, Popup, Rect, RichText, Role, Sense, Ui, WidgetInfo,
};
use oldbrainfix_core::BoxState;
use oldbrainfix_core::markdown::{
    self, BlockKind, Change, Colour, Highlight, Size, Span, SpanKind,
};

use crate::l10n::L10n;
use crate::pictograms;
use crate::text_marks_view::{HEADING1, HEADING2, line_at};
use crate::theme;
use crate::{design, doodles, icons};

/// A button of the format bar.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Format {
    Mark,
    Bold,
    Italic,
    Strike,
    Underline,
    /// A line's kind (obf-1189): `None` for normal text, else a heading,
    /// bullets, numbers or a quote; in the bar, the button whose menu
    /// picks one for every line the selection touches.
    Line(Option<BlockKind>),
    Link,
    /// "Link to…" (#261): a picker of the app's pages, Areas, Topics and
    /// Notes, whose pick becomes an app link.
    LinkTo,
    /// A text colour, `None` for none (obf-1181): in the bar, the button
    /// whose menu picks one.
    Colour(Option<Colour>),
    /// A highlight, `None` for none (obf-1182): in the bar, the button
    /// whose menu picks one.
    Highlight(Option<Highlight>),
    /// A font size, `None` for the normal one (obf-1181): in the bar,
    /// the button whose menu picks one.
    Size(Option<Size>),
    /// Covered text (obf-1190): words covered on the screen until they
    /// are clicked.
    Cover,
    /// A ring around the selection or the word at the cursor (obf-1184).
    Ring,
    /// An arrow from the selection or the word at the cursor: its first
    /// step, which keeps its start (obf-1184).
    Arrow,
    /// The arrow's second step, Put the arrow: on to the selection or the
    /// word at the cursor; in no list of [`Format::ALL`].
    ArrowEnd,
    /// The arrow's Cancel; in no list of [`Format::ALL`].
    ArrowCancel,
    Code,
    CodeBlock,
    Indent,
    Outdent,
    Table,
    /// "Image" (obf-1183): the button whose menu places a photo in the
    /// text, after the others where the field's photos are known; in no
    /// list of [`Format::ALL`].
    Image,
}

impl Format {
    /// The buttons in the phone's order; Ring and Arrow (obf-1184) and
    /// Cover (obf-1190), last, follow Image where the bar has it, as on
    /// the phone.
    pub const ALL: [Format; 19] = [
        Format::Mark,
        Format::Bold,
        Format::Italic,
        Format::Strike,
        Format::Underline,
        Format::Line(None),
        Format::Link,
        Format::LinkTo,
        Format::Colour(None),
        Format::Highlight(None),
        Format::Size(None),
        Format::Code,
        Format::CodeBlock,
        Format::Indent,
        Format::Outdent,
        Format::Table,
        Format::Ring,
        Format::Arrow,
        Format::Cover,
    ];

    /// What a screen reader and the tooltip say for it.
    pub fn label(self, t: &L10n) -> &'static str {
        match self {
            Format::Mark => t.box_insert(),
            Format::Bold => t.format_bold(),
            Format::Italic => t.format_italic(),
            Format::Strike => t.format_strike(),
            Format::Underline => t.desk_format_underline(),
            Format::Colour(_) => t.desk_format_colour(),
            Format::Highlight(_) => t.desk_format_highlight(),
            Format::Size(_) => t.desk_format_size(),
            Format::Cover => t.desk_format_cover(),
            Format::Ring => t.desk_format_ring(),
            Format::Arrow => t.desk_format_arrow(),
            Format::ArrowEnd => t.desk_arrow_put(),
            Format::ArrowCancel => t.cancel(),
            Format::Line(_) => t.format_line_kind(),
            Format::Link => t.format_link(),
            Format::LinkTo => t.format_link_to(),
            Format::Code => t.format_code(),
            Format::CodeBlock => t.format_code_block(),
            Format::Indent => t.format_indent(),
            Format::Outdent => t.format_outdent(),
            Format::Table => t.format_table(),
            Format::Image => t.desk_format_image(),
        }
    }

    /// Its symbol as a pictogram (obf-1422), that of text where its
    /// button shows words.
    pub fn icon(self) -> char {
        self.glyph().unwrap_or(icons::SHORT_TEXT)
    }

    /// The phone's icon, or the words it shows instead.
    fn glyph(self) -> Result<char, &'static str> {
        match self {
            Format::Mark => Ok(icons::UNCHECKED),
            Format::Bold => Ok(icons::FORMAT_BOLD),
            Format::Italic => Ok(icons::FORMAT_ITALIC),
            Format::Strike => Ok(icons::FORMAT_STRIKE),
            Format::Underline => Ok(icons::FORMAT_UNDERLINE),
            Format::Colour(_) => Ok(icons::FORMAT_COLOUR),
            Format::Highlight(_) => Ok(icons::FORMAT_HIGHLIGHT),
            Format::Size(_) => Ok(icons::FORMAT_SIZE),
            Format::Cover => Ok(icons::FORMAT_COVER),
            Format::Ring => Ok(icons::DOODLE_RING),
            Format::Arrow | Format::ArrowEnd => Ok(icons::DOODLE_ARROW),
            Format::ArrowCancel => Ok(icons::CLOSE),
            // Its button shows the line's kind in words, this after them.
            Format::Line(_) => Ok(icons::ARROW_DROP_DOWN),
            Format::Link => Ok(icons::LINK),
            Format::LinkTo => Ok(icons::ADD_LINK),
            Format::Code => Ok(icons::CODE),
            Format::CodeBlock => Ok(icons::CODE_BLOCK),
            Format::Indent => Ok(icons::INDENT),
            Format::Outdent => Ok(icons::OUTDENT),
            Format::Table => Ok(icons::TABLE),
            Format::Image => Ok(icons::PHOTO),
        }
    }

    /// The format it puts on words, for the word buttons.
    fn span(self) -> Option<SpanKind> {
        Some(match self {
            Format::Bold => SpanKind::Bold,
            Format::Italic => SpanKind::Italic,
            Format::Strike => SpanKind::Strike,
            Format::Underline => SpanKind::Underline,
            Format::Code => SpanKind::Code,
            Format::Cover => SpanKind::Covered,
            _ => return None,
        })
    }
}

/// The formats that hold at a selection: its first line's, the kind of
/// the lines it touches (obf-1189), those of the parts holding all of
/// it, the address of the link it is in, the text colour and the font
/// size it shows, as [`markdown::style_at`] reads them (obf-1181), and
/// the highlight it shows, as [`markdown::highlight_at`] reads it
/// (obf-1182).
#[derive(Debug, Clone, PartialEq, Default)]
pub struct At {
    pub line: Option<BlockKind>,
    pub spans: Vec<SpanKind>,
    pub url: Option<String>,
    pub colour: Option<Colour>,
    pub size: Option<Size>,
    pub highlight: Option<Highlight>,
    /// Whether it lies in words with a ring (obf-1184).
    pub ring: bool,
    /// The kind the lines it touches share (obf-1189), the lines of a
    /// table, a code block or a photo left out, as
    /// [`markdown::toggle_line`] leaves them; `None` for normal text.
    pub kind: Option<BlockKind>,
    /// Whether those lines are of more than one kind.
    pub mixed: bool,
    /// Whether it touches only such lines, which take no kind.
    pub kindless: bool,
}

impl At {
    /// What holds at the bytes `start..end` of the formatted text `text`;
    /// nothing in a plain one.
    pub fn of(text: &str, (start, end): (usize, usize), formatted: bool) -> At {
        if !formatted {
            return At::default();
        }
        fn inside(
            spans: &[Span],
            (start, end): (usize, usize),
            at: &mut At,
            ringed: &dyn Fn(&Span) -> bool,
        ) {
            for span in spans {
                if span.content_start <= start && end <= span.content_end {
                    at.spans.push(span.kind);
                    if span.kind == SpanKind::Link {
                        at.url = Some(span.url.clone());
                    }
                    // The innermost span's, in the same walk as
                    // `style_at` takes, no second read of the line.
                    at.colour = span.colour.or(at.colour);
                    at.size = span.size.or(at.size);
                    at.highlight = span.highlight.or(at.highlight);
                    at.ring |= span.kind == SpanKind::Doodle && ringed(span);
                    inside(&span.children, (start, end), at, ringed);
                }
            }
        }
        // The braces of a doodle's span, `{.ring .from-1}`, name a ring.
        let ringed = |span: &Span| {
            text.get(span.content_end..span.end)
                .unwrap_or_default()
                .split([' ', '\t', ']', '{', '}'])
                .any(|name| name == ".ring")
        };
        // Shared with the field's own read of the text (obf-1179).
        let blocks = markdown::parsed(text);
        let mut at = At::default();
        if let Some(block) = blocks.get(line_at(text, start)) {
            at.line = Some(block.kind);
            inside(&block.spans, (start, end), &mut at, &ringed);
        }
        // The lines it touches as `toggle_line` takes them: one it ends
        // right at the start of is not among them.
        let first = line_at(text, start);
        let mut last = match end > start {
            true => line_at(text, end).max(first),
            false => first,
        };
        if last > first && blocks.get(last).is_some_and(|b| end == b.start) {
            last = last.saturating_sub(1);
        }
        let last = last.min(blocks.len().saturating_sub(1));
        let touched = blocks.get(first..=last).unwrap_or_default();
        let mut kinds = touched
            .iter()
            .map(|b| b.kind)
            .filter(|k| !matches!(k, BlockKind::Table | BlockKind::Code | BlockKind::Image));
        let shared = kinds.next();
        at.kindless = !touched.is_empty() && shared.is_none();
        at.mixed = shared.is_some_and(|k| kinds.any(|other| other != k));
        at.kind = shared.filter(|k| *k != BlockKind::Paragraph);
        at
    }

    /// Whether `format` holds here.
    pub fn holds(&self, format: Format) -> bool {
        if format == Format::Link {
            return self.url.is_some();
        }
        if format == Format::Table {
            return self.line == Some(BlockKind::Table);
        }
        if format == Format::CodeBlock {
            return self.line == Some(BlockKind::Code);
        }
        match format {
            Format::Line(_) => !self.mixed && self.kind.is_some(),
            Format::Ring => self.ring,
            Format::Colour(_) => self.colour.is_some(),
            Format::Highlight(_) => self.highlight.is_some(),
            Format::Size(_) => self.size.is_some(),
            _ => format.span().is_some_and(|kind| self.spans.contains(&kind)),
        }
    }
}

/// What `format` makes of `text` with the bytes `start..end` selected;
/// none for the link, which asks for its address first, for "Link to…",
/// which asks for its target, for the table,
/// which the table view takes, for the arrow's steps, which
/// [`doodles`] keeps, and for a text colour, a highlight, a font size or
/// a ring that changes nothing, as no colour where there is none, and
/// for Cover on a table's lines, which take no covered text (obf-1190). A line
/// kind (obf-1189) is put on every line the selection touches, normal
/// text taking theirs off; none when they all have it already, as a
/// picked kind never takes itself off. ☐
/// goes in at the cursor, also in the middle of a word, or before the
/// selection, which stays after it.
pub fn change(format: Format, text: &str, (start, end): (usize, usize)) -> Option<Change> {
    if let Some(kind) = format.span() {
        let changed = markdown::toggle(text, start, end, kind).ok();
        // Covered text never goes into a table's lines, which stay as
        // they are (obf-1190, ADR 0062): no change there.
        return changed.filter(|c| kind != SpanKind::Covered || c.text != text);
    }
    let styled = match format {
        Format::Colour(colour) => Some(markdown::colour(text, start, end, colour)),
        Format::Highlight(highlight) => Some(markdown::highlight(text, start, end, highlight)),
        Format::Size(size) => Some(markdown::size(text, start, end, size)),
        Format::Ring => Some(ring(text, (start, end))),
        _ => None,
    };
    if let Some(changed) = styled {
        return (changed.text != text).then_some(changed);
    }
    if let Format::Line(kind) = format {
        let kind = kind.filter(|k| *k != BlockKind::Paragraph);
        let at = At::of(text, (start.min(end), start.max(end)), true);
        if !at.mixed && at.kind == kind {
            return None;
        }
        let target = kind.unwrap_or(BlockKind::Paragraph);
        let changed = markdown::toggle_line(text, start, end, target);
        return (changed.text != text).then_some(changed);
    }
    match format {
        Format::Indent => Some(markdown::indent(text, start, end, false)),
        Format::Outdent => Some(markdown::indent(text, start, end, true)),
        Format::CodeBlock => Some(markdown::code_block(text, start, end)),
        Format::Mark => {
            let at = start.min(end);
            if !text.is_char_boundary(at) {
                return None;
            }
            let glyph = BoxState::Open.glyph();
            let mut inserted = text.to_string();
            inserted.insert(at, glyph);
            let moved = glyph.len_utf8();
            Some(Change {
                text: inserted,
                start: start.saturating_add(moved),
                end: end.saturating_add(moved),
            })
        }
        _ => None,
    }
}

/// `text` with a ring around the selection `start..end` or the word at
/// the cursor (obf-1184); in ringed words, without that ring, as a
/// second click takes a format off.
fn ring(text: &str, (start, end): (usize, usize)) -> Change {
    let ringed = markdown::doodle::ring(text, start, end);
    if ringed.text != text {
        return ringed;
    }
    let ring = doodles::at(text, (start.min(end), start.max(end)))
        .into_iter()
        .find(|w| matches!(w, doodles::Which::Ring(_)));
    ring.and_then(|w| doodles::remove(text, w))
        .unwrap_or(ringed)
}

/// The address typed for a link as it is written: one without a scheme
/// goes to an e-mail address when it has an "@" and no "/", and to a web
/// address otherwise. Blank stays blank, which takes a link off.
pub fn address(typed: &str) -> String {
    let typed = typed.trim();
    if typed.is_empty() || typed.contains(':') {
        return typed.to_string();
    }
    if typed.contains('@') && !typed.contains('/') {
        format!("mailto:{typed}")
    } else {
        format!("https://{typed}")
    }
}

/// The selection of the edit field `id` holding `text`, in bytes, its
/// start first; the start of the text in a field never typed into.
pub fn selection(ui: &Ui, id: Id, text: &str) -> (usize, usize) {
    let range = TextEditState::load(ui.ctx(), id).and_then(|s| s.cursor.char_range());
    let byte = |chars: usize| {
        text.char_indices()
            .nth(chars)
            .map_or(text.len(), |(b, _)| b)
    };
    match range {
        Some(range) => {
            let (a, b) = (byte(range.primary.index.0), byte(range.secondary.index.0));
            (a.min(b), a.max(b))
        }
        None => (0, 0),
    }
}

/// Selects the bytes `start..end` of `text` in the edit field `id` and
/// gives it the keyboard.
pub fn select(ui: &Ui, id: Id, text: &str, (start, end): (usize, usize)) {
    let chars = |b: usize| {
        text.get(..b)
            .map_or(text.chars().count(), |s| s.chars().count())
    };
    let mut state = TextEditState::load(ui.ctx(), id).unwrap_or_default();
    state.cursor.set_char_range(Some(CCursorRange::two(
        CCursor::new(chars(start)),
        CCursor::new(chars(end)),
    )));
    state.store(ui.ctx(), id);
    ui.memory_mut(|m| m.request_focus(id));
}

/// Draws the bar of the buttons `formats` over the edit field `field`,
/// each showing whether its format holds `at`; gives the button clicked,
/// or the line kind, the text colour, the highlight or the font size
/// picked in its menu. While a cell of a table is edited (`in_cell`) the
/// text colour, the highlight and the font size are greyed: a click on
/// them would end the cell's editing; the line kind too, as a cell has
/// no line kinds (obf-1189). With `image`, the drawing of its menu's entries,
/// Image follows them (obf-1183), greyed in a cell too; what its menu
/// picks the caller keeps. Ring and Arrow are greyed in a cell as well
/// (obf-1184), and so is Cover (obf-1190); while an arrow is being put
/// on from the field, a line under the buttons says to select its end
/// and holds Put the arrow and
/// Cancel, given as [`Format::ArrowEnd`] and [`Format::ArrowCancel`], and
/// Esc cancels it here.
pub fn bar(
    ui: &mut Ui,
    t: &L10n,
    at: &At,
    (colour, accent): (Color32, Color32),
    formats: &[Format],
    (field, in_cell): (Id, bool),
    image: Option<&mut dyn FnMut(&mut Ui)>,
) -> Option<Format> {
    let mut picked = None;
    crate::pictograms::wrapped(ui, |ui| {
        ui.spacing_mut().item_spacing.x = 2.0;
        // Ring, Arrow and Cover after Image, as on the phone (obf-1184,
        // obf-1190).
        let doodle = |f: &&Format| matches!(f, Format::Ring | Format::Arrow | Format::Cover);
        let (last, others): (Vec<&Format>, Vec<&Format>) = formats.iter().partition(doodle);
        let image_at = others.len();
        let mut image = image;
        for (i, &format) in others.into_iter().chain(last).enumerate() {
            if i == image_at
                && let Some(entries) = image.take()
            {
                image_picker(ui, t, colour, (field, !in_cell), entries);
            }
            if let Format::Line(_) = format {
                if let Some(chosen) = line_picker(ui, t, at, colour, (field, !in_cell)) {
                    picked = Some(chosen);
                }
                continue;
            }
            if is_picker(format) {
                let shown = (field, !in_cell);
                if let Some(chosen) = picker(ui, t, (format, at), (colour, accent), shown) {
                    picked = Some(chosen);
                }
                continue;
            }
            let greyed = matches!(format, Format::Ring | Format::Arrow | Format::Cover);
            let enabled = !(in_cell && greyed);
            let holds = at.holds(format);
            if button(ui, t, format, (holds, enabled), (colour, accent)).clicked() {
                picked = Some(format);
            }
        }
        if let Some(entries) = image {
            image_picker(ui, t, colour, (field, !in_cell), entries);
        }
        // The arrow's second step (obf-1184).
        if doodles::arrow_pending(ui.ctx(), field) {
            doodles::shown_arrow(ui.ctx());
            if ui.input_mut(|i| i.consume_key(Modifiers::NONE, Key::Escape)) {
                doodles::cancel_arrow(ui.ctx());
                return;
            }
            ui.end_row();
            ui.label(RichText::new(t.desk_arrow_end()).color(colour));
            let put = Format::ArrowEnd.label(t);
            if design::text_button(ui, icons::DOODLE_ARROW, put).clicked() {
                picked = Some(Format::ArrowEnd);
            }
            if design::row_button(ui, icons::CLOSE, t.cancel()).clicked() {
                picked = Some(Format::ArrowCancel);
            }
        }
    });
    picked
}

/// The bar's Image button (obf-1183) and its menu, whose `entries` the
/// caller draws: the photos it may place and "Add a photo…".
fn image_picker(
    ui: &mut Ui,
    t: &L10n,
    colour: Color32,
    (field, enabled): (Id, bool),
    entries: &mut dyn FnMut(&mut Ui),
) {
    let label = Format::Image.label(t);
    let (_, rect) = ui.allocate_space(room(ui, label, egui::vec2(28.0, 28.0)));
    let sense = if enabled {
        Sense::click()
    } else {
        Sense::hover()
    };
    let resp = ui.interact(rect, picker_id(field, Format::Image), sense);
    resp.widget_info(|| WidgetInfo::labeled(Role::Button, enabled, label));
    // Its Alt letter as a badge on the icon (obf-1303).
    crate::alt_keys::badged(ui, &resp, label);
    if ui.is_rect_visible(rect) {
        let fg = if enabled {
            theme::icon_button_back(ui, &resp, rect);
            colour
        } else {
            ui.visuals().weak_text_color()
        };
        if pictograms::on(ui.ctx()) {
            pictograms::laid(ui, label, fg, None).paint(ui, rect, icons::PHOTO, None);
        } else {
            icons::paint(ui.painter(), rect.shrink(4.0), icons::PHOTO, fg);
        }
    }
    let resp = if enabled {
        resp.on_hover_cursor(egui::CursorIcon::PointingHand)
    } else {
        resp
    };
    let resp = resp.on_hover_text(label);
    if resp.clicked() {
        let pass = ui.ctx().cumulative_pass_nr();
        ui.data_mut(|d| d.insert_temp(field.with("format picker clicked"), pass));
    }
    Popup::menu(&resp)
        .id(picker_id(field, Format::Image).with("popup"))
        .show(entries);
}

/// Whether `format` is a button of the bar that opens a menu of choices:
/// the text colour, the highlight and the font size.
fn is_picker(format: Format) -> bool {
    matches!(
        format,
        Format::Colour(_) | Format::Highlight(_) | Format::Size(_)
    )
}

/// The buttons of the bar that open a menu, Image's (obf-1183) and the
/// line kind's (obf-1189) too.
const PICKERS: [Format; 5] = [
    Format::Line(None),
    Format::Colour(None),
    Format::Highlight(None),
    Format::Size(None),
    Format::Image,
];

/// Where the menu of the line kind, the text colour, the highlight or the
/// font size of the bar over the field `field` keeps whether it is open: its own, the
/// same wherever the bar is drawn, pinned or not.
fn picker_id(field: Id, format: Format) -> Id {
    let which = match format {
        Format::Line(_) => "line kind",
        Format::Colour(_) => "colour",
        Format::Highlight(_) => "highlight",
        Format::Image => "image",
        _ => "size",
    };
    field.with(("format picker", which))
}

/// How a menu of the bar stands in a frame (obf-1181).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub struct MenuState {
    /// A menu is open: the field is still being edited, though the click
    /// on its button took the keyboard.
    pub open: bool,
    /// One closed since the frame before, by a key or by its own button.
    pub closed: bool,
    /// One closed since the frame before by a click beside it and its
    /// button.
    pub beside: bool,
}

/// How a menu of the bar over the field `field` stands; asked once a
/// frame, after the bar is drawn.
pub fn menu_state(ctx: &egui::Context, field: Id) -> MenuState {
    let open = PICKERS
        .into_iter()
        .any(|f| Popup::is_id_open(ctx, picker_id(field, f).with("popup")));
    let kept = field.with("format picker open");
    let pass = ctx.cumulative_pass_nr();
    let (was, own) = ctx.data_mut(|d| {
        let was = d.get_temp::<bool>(kept).unwrap_or(false);
        d.insert_temp(kept, open);
        let own = d.get_temp::<u64>(field.with("format picker clicked")) == Some(pass);
        (was, own)
    });
    let closed = was && !open;
    let beside = closed && !own && ctx.input(|i| i.pointer.any_click());
    MenuState {
        open,
        closed: closed && !beside,
        beside,
    }
}

/// What a screen reader says a text colour is: its name, or "No colour".
pub fn colour_name(t: &L10n, colour: Option<Colour>) -> &'static str {
    match colour {
        None => t.no_colour(),
        Some(Colour::Red) => t.desk_colour_red(),
        Some(Colour::Orange) => t.desk_colour_orange(),
        Some(Colour::Green) => t.desk_colour_green(),
        Some(Colour::Blue) => t.desk_colour_blue(),
        Some(Colour::Purple) => t.desk_colour_purple(),
        Some(Colour::Grey) => t.desk_colour_grey(),
    }
}

/// What a screen reader says a highlight is: its colour's name, or "No
/// highlight" (obf-1182).
pub fn highlight_name(t: &L10n, highlight: Option<Highlight>) -> &'static str {
    match highlight {
        None => t.desk_no_highlight(),
        Some(Highlight::Yellow) => t.desk_highlight_yellow(),
        Some(Highlight::Green) => t.desk_colour_green(),
        Some(Highlight::Blue) => t.desk_colour_blue(),
        Some(Highlight::Pink) => t.desk_highlight_pink(),
        Some(Highlight::Orange) => t.desk_colour_orange(),
        Some(Highlight::Purple) => t.desk_colour_purple(),
    }
}

/// What a screen reader says a font size is: its name, or "Normal".
pub fn size_name(t: &L10n, size: Option<Size>) -> &'static str {
    match size {
        None => t.desk_size_normal(),
        Some(Size::Small) => t.desk_size_small(),
        Some(Size::Large) => t.desk_size_large(),
        Some(Size::VeryLarge) => t.desk_size_very_large(),
    }
}

/// The kinds of a line, in the order of the line kind's menu (obf-1189).
const LINE_KINDS: [Option<BlockKind>; 6] = [
    None,
    Some(BlockKind::Heading1),
    Some(BlockKind::Heading2),
    Some(BlockKind::Bullet),
    Some(BlockKind::Numbered),
    Some(BlockKind::Quote),
];

/// What a screen reader says a line's kind is (obf-1189): the phone's
/// name of it, or "Normal text".
pub fn line_name(t: &L10n, kind: Option<BlockKind>) -> &'static str {
    match kind {
        Some(BlockKind::Heading1) => t.format_heading1(),
        Some(BlockKind::Heading2) => t.format_heading2(),
        Some(BlockKind::Bullet) => t.format_bullets(),
        Some(BlockKind::Numbered) => t.format_numbers(),
        Some(BlockKind::Quote) => t.format_quote(),
        _ => t.format_line_normal(),
    }
}

/// The short name of a line's kind on the line kind's button (obf-1189).
fn line_short(t: &L10n, kind: Option<BlockKind>) -> &'static str {
    match kind {
        Some(BlockKind::Heading1) => t.desk_line_short_heading1(),
        Some(BlockKind::Heading2) => t.desk_line_short_heading2(),
        Some(BlockKind::Bullet) => t.desk_line_short_bullets(),
        Some(BlockKind::Numbered) => t.desk_line_short_numbers(),
        Some(BlockKind::Quote) => t.desk_line_short_quote(),
        _ => t.desk_line_short_normal(),
    }
}

/// The button of the line kind (obf-1189): the short name of the kind of
/// the lines the selection touches, or "Mixed" while they differ, with an
/// arrow, as wide as its widest name so the bar keeps its shape as the
/// cursor moves; a screen reader hears "Line kind" and the kind's name.
/// A click opens its menu, which gives the kind picked: normal text, the
/// two headings, each in its size, bullets, numbers and a quote, the one
/// shown marked. Greyed, taking no click, unless `enabled`, and on lines
/// that take no kind, as the phone dims it there.
fn line_picker(
    ui: &mut Ui,
    t: &L10n,
    at: &At,
    colour: Color32,
    (field, enabled): (Id, bool),
) -> Option<Format> {
    let format = Format::Line(None);
    let label = format.label(t);
    let enabled = enabled && !at.kindless;
    let (said, short) = match at.mixed {
        true => (t.format_line_mixed(), t.format_line_mixed()),
        false => (line_name(t, at.kind), line_short(t, at.kind)),
    };
    let font = FontId::proportional(14.0);
    let widest = LINE_KINDS
        .into_iter()
        .map(|kind| line_short(t, kind))
        .chain([t.format_line_mixed()])
        .map(|words| {
            ui.painter()
                .layout_no_wrap(words.to_string(), font.clone(), colour)
                .size()
                .x
        })
        .fold(0.0, f32::max);
    // As a pictogram (obf-1422) the kind stands after the name.
    let named = format!("{label}: {said}");
    let room = room(ui, &named, egui::vec2(widest + 30.0, 28.0));
    let (_, rect) = ui.allocate_space(room);
    let sense = if enabled {
        Sense::click()
    } else {
        Sense::hover()
    };
    let resp = ui.interact(rect, picker_id(field, format), sense);
    resp.widget_info(|| {
        let mut info = WidgetInfo::labeled(Role::Button, enabled, label);
        info.current_text_value = Some(said.to_string());
        info
    });
    // Its Alt letter as a badge on the icon (obf-1303).
    crate::alt_keys::badged(ui, &resp, label);
    if ui.is_rect_visible(rect) {
        let fg = if enabled {
            theme::icon_button_back(ui, &resp, rect);
            colour
        } else {
            ui.visuals().weak_text_color()
        };
        let words = egui::pos2(rect.left() + 6.0, rect.center().y);
        let arrow = Rect::from_center_size(
            egui::pos2(rect.right() - 12.0, rect.center().y),
            egui::vec2(20.0, 20.0),
        );
        if pictograms::on(ui.ctx()) {
            pictograms::laid(ui, &named, fg, None).paint(ui, rect, icons::SHORT_TEXT, None);
        } else if let Ok(icon) = format.glyph() {
            let middle = egui::Align2::LEFT_CENTER;
            ui.painter().text(words, middle, short, font, fg);
            icons::paint(ui.painter(), arrow, icon, fg);
        }
    }
    let resp = if enabled {
        resp.on_hover_cursor(egui::CursorIcon::PointingHand)
    } else {
        resp
    };
    let resp = resp.on_hover_text(format!("{label}: {said}"));
    if resp.clicked() {
        let pass = ui.ctx().cumulative_pass_nr();
        ui.data_mut(|d| d.insert_temp(field.with("format picker clicked"), pass));
    }
    let mut picked = None;
    Popup::menu(&resp)
        .id(picker_id(field, format).with("popup"))
        .show(|ui| {
            for kind in LINE_KINDS {
                let choice = Format::Line(kind);
                if menu_choice(ui, t, choice, at).clicked() {
                    picked = Some(choice);
                    // Closed by keyboard and screen reader too.
                    ui.close();
                }
            }
        });
    picked
}

/// The button of the text colour, the highlight or the font size,
/// `format`, on the accent while `at` shows one, the colour or the
/// highlight also as a line in its shade under its icon; a screen reader
/// hears its name and what `at` shows. A click opens its menu, which
/// gives the choice picked: the six colours and no colour, the six
/// highlights and no highlight (obf-1182), as the phone's, or small,
/// normal, large and very large, each in its size.
fn picker(
    ui: &mut Ui,
    t: &L10n,
    (format, at): (Format, &At),
    (colour, accent): (Color32, Color32),
    (field, enabled): (Id, bool),
) -> Option<Format> {
    let label = format.label(t);
    let said = match format {
        Format::Colour(_) => colour_name(t, at.colour),
        Format::Highlight(_) => highlight_name(t, at.highlight),
        _ => size_name(t, at.size),
    };
    let holds = at.holds(format);
    let dark = ui.visuals().dark_mode;
    let (_, rect) = ui.allocate_space(room(ui, label, egui::vec2(28.0, 28.0)));
    let sense = if enabled {
        Sense::click()
    } else {
        Sense::hover()
    };
    let resp = ui.interact(rect, picker_id(field, format), sense);
    resp.widget_info(|| {
        let mut info = WidgetInfo::labeled(Role::Button, enabled, label);
        info.current_text_value = Some(said.to_string());
        info
    });
    // Its Alt letter as a badge on the icon (obf-1303).
    crate::alt_keys::badged(ui, &resp, label);
    if ui.is_rect_visible(rect) {
        let fg = if !enabled {
            ui.visuals().weak_text_color()
        } else if holds {
            ui.painter().rect_filled(rect, theme::BUTTON_RADIUS, accent);
            theme::on_accent(dark)
        } else {
            theme::icon_button_back(ui, &resp, rect);
            colour
        };
        if pictograms::on(ui.ctx()) {
            pictograms::laid(ui, label, fg, None).paint(ui, rect, format.icon(), None);
        } else if let Ok(icon) = format.glyph() {
            icons::paint(ui.painter(), rect.shrink(4.0), icon, fg);
        }
        // The colour or the highlight shown, as a line under the icon.
        let shade = match format {
            Format::Colour(_) => at.colour.map(|c| theme::text_colour(dark, c)),
            Format::Highlight(_) => at.highlight.map(|h| theme::highlight_ground(dark, h)),
            _ => None,
        };
        if let (Some(shade), true) = (shade, enabled) {
            let line = Rect::from_min_max(
                egui::pos2(rect.left() + 7.0, rect.bottom() - 6.0),
                egui::pos2(rect.right() - 7.0, rect.bottom() - 3.0),
            );
            ui.painter().rect_filled(line, 1.0, shade);
        }
    }
    let resp = if enabled {
        resp.on_hover_cursor(egui::CursorIcon::PointingHand)
    } else {
        resp
    };
    let resp = resp.on_hover_text(format!("{label}: {said}"));
    if resp.clicked() {
        let pass = ui.ctx().cumulative_pass_nr();
        ui.data_mut(|d| d.insert_temp(field.with("format picker clicked"), pass));
    }
    let mut picked = None;
    Popup::menu(&resp)
        .id(picker_id(field, format).with("popup"))
        .show(|ui| {
            let choices: Vec<Format> = match format {
                Format::Colour(_) => Colour::ALL
                    .into_iter()
                    .map(Some)
                    .chain([None])
                    .map(Format::Colour)
                    .collect(),
                Format::Highlight(_) => Highlight::ALL
                    .into_iter()
                    .map(Some)
                    .chain([None])
                    .map(Format::Highlight)
                    .collect(),
                _ => [
                    Some(Size::Small),
                    None,
                    Some(Size::Large),
                    Some(Size::VeryLarge),
                ]
                .into_iter()
                .map(Format::Size)
                .collect(),
            };
            for choice in choices {
                if menu_choice(ui, t, choice, at).clicked() {
                    picked = Some(choice);
                    // Closed by keyboard and screen reader too.
                    ui.close();
                }
            }
        });
    picked
}

/// A choice of a picker's menu: a text colour or a highlight with its
/// swatch in the shade of the theme, a font size in that size, or a
/// line's kind, a heading in its size (obf-1189); marked
/// while `at` shows it. A screen reader hears its name and whether it is
/// the one.
fn menu_choice(ui: &mut Ui, t: &L10n, choice: Format, at: &At) -> egui::Response {
    let text = ui.visuals().text_color();
    let dark = ui.visuals().dark_mode;
    let base = theme::content(ui, theme::LABEL);
    let (words, on, size) = match choice {
        Format::Colour(colour) => (colour_name(t, colour), at.colour == colour, base),
        Format::Highlight(highlight) => (
            highlight_name(t, highlight),
            at.highlight == highlight,
            base,
        ),
        Format::Size(size) => {
            let scale = size.map_or(1.0, |s| s.scale() as f32);
            (size_name(t, size), at.size == size, base * scale)
        }
        Format::Line(kind) => {
            let scale = match kind {
                Some(BlockKind::Heading1) => HEADING1,
                Some(BlockKind::Heading2) => HEADING2,
                _ => 1.0,
            };
            let on = !at.mixed && at.kind == kind;
            (line_name(t, kind), on, base * scale)
        }
        _ => return ui.label(""),
    };
    let galley = ui
        .painter()
        .layout_no_wrap(words.to_string(), FontId::proportional(size), text);
    let swatch = matches!(choice, Format::Colour(_) | Format::Highlight(_));
    let lead = if swatch { 28.0 } else { 8.0 };
    let width = (lead + galley.size().x + 32.0).max(160.0);
    let height = (galley.size().y + 8.0).max(28.0);
    let (rect, resp) = ui.allocate_exact_size(egui::vec2(width, height), Sense::click());
    resp.widget_info(|| WidgetInfo::selected(Role::RadioButton, true, on, words));
    if ui.is_rect_visible(rect) {
        let w = &ui.visuals().widgets;
        if on {
            ui.painter()
                .rect_filled(rect, 4.0, ui.visuals().selection.bg_fill);
        } else if resp.hovered() {
            ui.painter().rect_filled(rect, 4.0, w.hovered.weak_bg_fill);
        }
        if resp.has_focus() {
            let stroke = w.active.bg_stroke;
            ui.painter()
                .rect_stroke(rect, 4.0, stroke, egui::StrokeKind::Inside);
        }
        let centre = egui::pos2(rect.left() + 16.0, rect.center().y);
        match choice {
            Format::Colour(Some(colour)) => {
                ui.painter()
                    .circle_filled(centre, 7.0, theme::text_colour(dark, colour));
            }
            Format::Highlight(Some(highlight)) => {
                ui.painter()
                    .circle_filled(centre, 7.0, theme::highlight_ground(dark, highlight));
            }
            Format::Colour(None) | Format::Highlight(None) => {
                let room = Rect::from_center_size(centre, egui::vec2(20.0, 20.0));
                icons::paint(ui.painter(), room, icons::FORMAT_NO_COLOUR, text);
            }
            _ => {}
        }
        let place = egui::pos2(rect.left() + lead, rect.center().y - galley.size().y / 2.0);
        ui.painter().galley(place, galley, text);
    }
    resp.on_hover_cursor(egui::CursorIcon::PointingHand)
}

/// The room a button of the bar takes: `usual`, or with Pictograms on
/// (obf-1422) what its symbol over `words` needs.
fn room(ui: &Ui, words: &str, usual: egui::Vec2) -> egui::Vec2 {
    if pictograms::on(ui.ctx()) {
        pictograms::laid(ui, words, ui.visuals().text_color(), None).size
    } else {
        usual
    }
}

/// One button of the bar: its icon, on the accent while its format holds;
/// greyed and taking no click unless `enabled`.
fn button(
    ui: &mut Ui,
    t: &L10n,
    format: Format,
    (holds, enabled): (bool, bool),
    (colour, accent): (Color32, Color32),
) -> egui::Response {
    let label = format.label(t);
    let sense = if enabled {
        Sense::click()
    } else {
        Sense::hover()
    };
    let size = room(ui, label, egui::vec2(28.0, 28.0));
    let (rect, resp) = ui.allocate_exact_size(size, sense);
    let toggles =
        format.span().is_some() || matches!(format, Format::Link | Format::Table | Format::Ring);
    resp.widget_info(|| {
        if toggles {
            WidgetInfo::selected(Role::Button, enabled, holds, label)
        } else {
            WidgetInfo::labeled(Role::Button, enabled, label)
        }
    });
    // Its Alt letter as a badge on the icon (obf-1303).
    crate::alt_keys::badged(ui, &resp, label);
    if ui.is_rect_visible(rect) {
        let fg = if !enabled {
            ui.visuals().weak_text_color()
        } else if holds {
            ui.painter().rect_filled(rect, theme::BUTTON_RADIUS, accent);
            theme::on_accent(ui.visuals().dark_mode)
        } else {
            theme::icon_button_back(ui, &resp, rect);
            colour
        };
        match format.glyph() {
            _ if pictograms::on(ui.ctx()) => {
                pictograms::laid(ui, label, fg, None).paint(ui, rect, format.icon(), None);
            }
            Ok(icon) => icons::paint(ui.painter(), rect.shrink(4.0), icon, fg),
            Err(words) => {
                ui.painter().text(
                    rect.center(),
                    egui::Align2::CENTER_CENTER,
                    words,
                    egui::FontId::proportional(14.0),
                    fg,
                );
            }
        }
    }
    let resp = if enabled {
        resp.on_hover_cursor(egui::CursorIcon::PointingHand)
    } else {
        resp
    };
    resp.on_hover_text(label)
}

#[cfg(test)]
mod tests;
