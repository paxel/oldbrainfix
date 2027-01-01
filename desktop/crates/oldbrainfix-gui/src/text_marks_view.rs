//! Boxes in text on the desktop's screen (ADR 0035), as the phone's
//! `text_marks_view.dart` draws them: a ☐, ✅ or ❌ anywhere in a text
//! that carries an id of its own shows the state of its latest tick and
//! is read by a screen reader as that state; where this Device may tick
//! it, a click on it opens Check, Fail and Open at the pointer, the
//! current state left out, and its History once it has been ticked. A
//! tick is an entry beside the text, never an edit of it. The ids are
//! never drawn: a text is laid out from its source, each box as the
//! glyph of its state, its id left out (or, in an edit field, kept but
//! drawn invisibly small, so the field's cursor counts every character).
//! With Show ticks on, a box says after it who ticked it last and when.
//!
//! The boxes are found in the text as it is drawn and taken as widgets
//! of their own afterwards, over whatever lies under them (a card, the
//! editor's field), so that they get the click.
//!
//! A `#tag` in a text (#126, ADR 0032) is drawn in the accent colour,
//! and where the text is read, on a card or in a Section, a click on it
//! opens the search with the tag as written; a screen reader reads it as
//! a link. In the editor's field it is only coloured: a click there
//! places the cursor.
//!
//! A formatted text (#127, ADR 0033) is drawn as it reads, without its
//! marks: bold, italic, struck through, underlined, in a text colour in
//! the shade of the theme and in a font size a step from the line's
//! (obf-1181, ADR 0059), on the ground of a highlight in the shade of
//! the theme (obf-1182), two sizes of heading, bulleted
//! and numbered items, quotes, links and code, line by line as the core
//! reads it. Its boxes and tags are found in its source and take clicks
//! as in a plain text; a link to a web or e-mail address opens in the
//! system's browser or mail program on a click, and any other stays
//! text.
//!
//! A bare web address, `http://` or `https://` (#222), in a plain or a
//! formatted text is drawn and opens as such a link does, but none in
//! code, a code block or a link ([`markdown::autolinks`]); a tag or a box
//! inside one is none. Nothing about it is stored.
//!
//! A table of a formatted text (#128, ADR 0033) is drawn as a grid at
//! the text's own size (obf-1048): its header row bold on grey, its
//! first column bold while it holds headings, each cell the formats
//! above with its boxes and tags taking clicks, a long one wrapped once
//! the table is wider than its room. Still wider, it moves sideways
//! inside its room, its first column staying while it holds headings;
//! its header row stays in view while its rows scroll. On a card it
//! shows its first rows until "Show all" unfolds the rest in place. A
//! click elsewhere on it opens it in the full-screen table view.
//!
//! Covered text of a formatted text (obf-1190, ADR 0062), `||secret||`,
//! is drawn as a dot for each of its characters on a grey ground until a
//! click uncovers it ([`cover_clicks`], [`covered`]); a screen reader
//! hears "Covered text, click to show", never its words. In the edit
//! field its words are drawn invisibly on that ground until the cursor
//! is in them.
//!
//! An image of a formatted text (obf-1183, ADR 0060), one of the Note's
//! photos placed in it, is drawn as a block of its own between two lines
//! where the photos of its Note or Section are handed in
//! ([`picture_label`], [`text_images`]); elsewhere, and cut off, it reads
//! as its words.
//!
//! Code is coloured by its language (obf-1036, ADR 0054): a Code text by
//! the language its Note keeps, a fenced code block by the one its fence
//! names, each part in the colour of its kind ([`theme::code_colour`]);
//! only the glyphs' colour changes, the font, the tint and the sizes
//! stay. Without a language, or with one not known here, it shows in one
//! colour as before. The grammars are the person's (obf-1037): the
//! built-in ones and those they added, which the app hands in each frame
//! ([`set_grammars`]).

use std::collections::BTreeMap;
use std::sync::Arc;

use chrono::{DateTime, Local, Utc};
use egui::cache::{CacheTrait, ComputerMut, FrameCache};
use egui::text::{CCursor, CharIndex, Galley, LayoutJob, TextFormat};
use egui::{
    Color32, FontId, FontSelection, Id, Modifiers, Popup, Pos2, Rect, RichText, Role, Sense,
    Stroke, TextStyle, TextWrapMode, Ui, Vec2, WidgetInfo, WidgetText,
};
use oldbrainfix_core::app_link::{self, AppLink};
use oldbrainfix_core::highlight::{CodeSpan, Grammar, Grammars};
use oldbrainfix_core::markdown::table::{Align, Cell, Table};
use oldbrainfix_core::markdown::{
    self, Block, BlockKind, CodeBlock, Colour, Embed, Highlight, Size, Span, SpanKind,
};
use oldbrainfix_core::text_boxes::{self, FoundBox};
use oldbrainfix_core::{BoxState, BoxTick, FoundTag, ShownBox, text_format};

use crate::doodles::{self, DoodleSpot};
use crate::l10n::L10n;
use crate::text_images::{self, ImageSpot, TextPhotos};
use crate::{cell_pick, covered, find_marks, icons, schedule_text, theme, whole_tables};
use oldbrainfix_core::saturating::SaturatingSub;

/// How far apart the lines of a formatted text lie (#327, obf-1020), as
/// on the phone: a line's height in parts of its font's size.
pub const LINE_HEIGHT: f32 = 1.5;

/// A code block's line height, in parts of its font's size.
pub const CODE_LINE_HEIGHT: f32 = 1.3;

/// Code's font size, in parts of the words' around it.
pub const CODE_SCALE: f32 = 0.9;

/// How far code's tint reaches past its words, in parts of the font's
/// size.
pub const CODE_PAD: f32 = 0.12;

/// A first heading's size, in parts of the words' size.
pub const HEADING1: f32 = 1.3;

/// A second heading's size, in parts of the words' size.
pub const HEADING2: f32 = 1.15;

/// The room a blank line between two lines of a formatted text makes as
/// it reads, in parts of the font's size, instead of the room between
/// the two.
pub const BLANK_GAP: f32 = 1.0;

/// The room before a line of a formatted text of the kind `next` after
/// one of `prev`, besides the line height, in parts of the font's size:
/// more before a heading, less after one, little between two items or
/// two quote lines, half the size between all others (#327).
pub fn line_gap(prev: BlockKind, next: BlockKind) -> f32 {
    let item = |k| matches!(k, BlockKind::Bullet | BlockKind::Numbered);
    match (prev, next) {
        (_, BlockKind::Heading1 | BlockKind::Heading2) => 0.8,
        (BlockKind::Heading1 | BlockKind::Heading2, _) => 0.3,
        (BlockKind::Quote, BlockKind::Quote) => 0.2,
        (a, b) if item(a) && item(b) => 0.2,
        _ => 0.5,
    }
}

/// How much farther apart two rows of `font` lie than the font's own
/// row height for a line height of `height` parts of its size.
pub fn line_extra(ui: &Ui, font: &FontId, height: f32) -> f32 {
    let row = ui.fonts_mut(|f| f.row_height(font));
    (height * font.size - row).max(0.0)
}

/// `galley` with each row after the first moved down by what `before`
/// gives for it: the line it is on (counted from 0) and whether it is
/// that line's first row, rounded to whole pixels. egui lays a taller
/// line height out with all its room under the words, which takes an
/// underline and a strike-through along, so rows are moved apart instead;
/// a click still finds its character, as rows are found by where they
/// lie.
pub fn spread(mut galley: Arc<Galley>, before: impl Fn(usize, bool) -> f32) -> Arc<Galley> {
    if galley.rows.len() < 2 {
        return galley;
    }
    let laid = Arc::make_mut(&mut galley);
    let pixels = laid.pixels_per_point.max(1.0);
    let (mut line, mut first, mut down) = (0, true, 0.0);
    for (i, placed) in laid.rows.iter_mut().enumerate() {
        if i > 0 {
            down += (before(line, first) * pixels).round() / pixels;
        }
        placed.pos.y += down;
        first = placed.ends_with_newline;
        if first {
            line = line.saturating_add(1);
        }
    }
    laid.rect.max.y += down;
    laid.mesh_bounds.max.y += down;
    galley
}

/// A box as it is drawn: its id, the state it shows and where it lies
/// on the screen.
#[derive(Debug, Clone, PartialEq)]
pub struct BoxSpot {
    pub id: String,
    pub state: BoxState,
    pub rect: Rect,
}

/// How the boxes of a text show (ADR 0035): the state each shows now, by
/// its id, a box not among them in the state its glyph was written in;
/// and, with Show ticks on, what each ticked box says after it.
#[derive(Debug, Clone, Default, PartialEq, Hash)]
pub struct BoxLook {
    pub states: BTreeMap<String, BoxState>,
    pub after: BTreeMap<String, String>,
}

impl BoxLook {
    /// The states of `boxes`, a Note's or a Section's, nothing said after
    /// them.
    pub fn of(boxes: &[ShownBox]) -> BoxLook {
        BoxLook {
            states: boxes.iter().map(|b| (b.id.clone(), b.state)).collect(),
            after: BTreeMap::new(),
        }
    }

    /// The state the box `found` shows.
    pub fn state(&self, found: &FoundBox) -> BoxState {
        self.states.get(&found.id).copied().unwrap_or(found.state)
    }
}

/// A tag as it is drawn: where it begins in the whole text, in bytes,
/// the tag as written ("#Garten") and where it lies on the screen.
#[derive(Debug, Clone, PartialEq)]
pub struct TagSpot {
    pub start: usize,
    pub written: String,
    pub rect: Rect,
}

/// A link of a formatted text that may be opened, as it is drawn: where
/// it begins in the whole text, in bytes, where it goes, the words it
/// shows and where they lie on the screen, a rectangle for each row.
#[derive(Debug, Clone, PartialEq)]
pub struct LinkSpot {
    pub start: usize,
    pub url: String,
    pub label: String,
    pub rects: Vec<Rect>,
}

/// A table of a formatted text as it is drawn: where it begins in the
/// whole text, in bytes, where it lies on the screen, where what is kept
/// of it between frames is ([`TableState`]), where its "Show all" goes
/// with how many rows it has under its header while it is folded on a
/// card, and where the bar under it lies while it moves sideways, with
/// how far its cells move per point the bar is dragged and how far they
/// move at most (obf-1048); where its ⋮ lies, and whether there is a
/// block of the text above it and below it to move past (obf-1050);
/// what of each cell of its header row shows, with its column and its
/// words, and how its rows show sorted (obf-1052); whether its cells
/// are picked by a drag (obf-1054).
#[derive(Debug, Clone, PartialEq)]
pub struct TableSpot {
    pub at: usize,
    pub rect: Rect,
    pub key: Id,
    pub more: Option<(Rect, usize)>,
    pub bar: Option<(Rect, f32, f32)>,
    pub menu: Rect,
    pub moves: (bool, bool),
    pub heads: Vec<(usize, Rect, String)>,
    pub sort: Option<TableSort>,
    pub picks: bool,
}

/// What was done to a table drawn (obf-1050): a click on it, or a pick
/// in its ⋮.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TableAct {
    /// A click on the table: it opens full screen, or in the editor its
    /// cell is edited.
    Open,
    /// Copy, as in the bar of the table full screen (#324).
    Copy,
    /// Move up and Move down, past the block above or below it.
    Up,
    Down,
    /// Delete table.
    Delete,
}

/// How many rows under its header a table shows on a card until "Show
/// all" unfolds the rest in place (obf-1048).
pub const CARD_ROWS: usize = 10;

/// Where the tables of a text are drawn (obf-1048): on the card of the
/// Note or Section whose clicks [`table_clicks`] takes as `card`, each
/// folded to its first [`CARD_ROWS`] rows under its header; elsewhere
/// whole. `wide` is the room across a table may take beyond the text's
/// column, centred on it, as the Markdown viewer gives the window's width;
/// without it a table takes the column's.
#[derive(Debug, Clone, Copy, Default, PartialEq)]
pub struct TableRoom {
    pub card: Option<Id>,
    pub wide: Option<egui::Rangef>,
    /// Whether a click on the text edits it, as the Note dialog's text as
    /// it reads: its cells are picked by no drag (obf-1054, obf-1175).
    pub edits: bool,
}

/// What is kept of a table drawn between frames, under its
/// [`TableSpot::key`]: whether "Show all" unfolded it, how far its cells
/// moved sideways, the row to bring into view once it is drawn, how its
/// rows show sorted (obf-1052) and the frame it was drawn in last, which
/// forgets the sort once a frame goes by without it.
#[derive(Debug, Clone, Copy, Default, PartialEq)]
struct TableState {
    unfolded: bool,
    offset: f32,
    reveal: Option<usize>,
    sort: Option<TableSort>,
    drawn: u64,
}

/// How a table being read shows its rows (obf-1052): sorted by its
/// column `column`, ascending or `descending`, in the view only, the
/// Note's text as written.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct TableSort {
    pub column: usize,
    pub descending: bool,
}

/// The sort a click on the heading of `column` gives after `sort`:
/// ascending, then descending, then as written.
pub fn next_sort(sort: Option<TableSort>, column: usize) -> Option<TableSort> {
    match sort {
        Some(s) if s.column == column && !s.descending => Some(TableSort {
            column,
            descending: true,
        }),
        Some(s) if s.column == column => None,
        _ => Some(TableSort {
            column,
            descending: false,
        }),
    }
}

/// A table to sort, for [`SortCache`]: told apart by its lines as
/// written, the column and the direction.
#[derive(Clone, Copy)]
struct Sorting<'a> {
    table: &'a Table,
    lines: &'a str,
    sort: TableSort,
}

impl std::hash::Hash for Sorting<'_> {
    fn hash<H: std::hash::Hasher>(&self, state: &mut H) {
        self.lines.hash(state);
        self.sort.column.hash(state);
        self.sort.descending.hash(state);
    }
}

/// Sorts the rows of a table by the core, for [`SortCache`].
#[derive(Default)]
struct Sorter;

impl ComputerMut<Sorting<'_>, Arc<Vec<usize>>> for Sorter {
    fn compute(&mut self, key: Sorting<'_>) -> Arc<Vec<usize>> {
        let sorted = markdown::table::sorted_rows(key.table, key.sort.column, key.sort.descending);
        Arc::new(std::iter::once(0).chain(sorted).collect())
    }
}

/// The orders of the tables shown sorted, kept while they are drawn
/// frame after frame, so a long table is not sorted again each frame.
type SortCache = FrameCache<Arc<Vec<usize>>, Sorter>;

/// The rows of `table` of `text` in the order `sort` shows them, each by
/// its index in [`Table::rows`], the header row first; as written
/// without a sort or with one by a column the table does not have.
pub(crate) fn row_order(
    ctx: &egui::Context,
    (text, table): (&str, &Table),
    sort: Option<TableSort>,
) -> Arc<Vec<usize>> {
    match sort {
        Some(sort) if sort.column < table.columns() => {
            let lines = text.get(table.start..table.end).unwrap_or_default();
            let key = Sorting { table, lines, sort };
            ctx.memory_mut(|m| m.caches.cache::<SortCache>().get(key).clone())
        }
        _ => Arc::new((0..table.rows.len()).collect()),
    }
}

/// How much wider the heading of the column a table is sorted by is for
/// its arrow, at the text size `size`.
pub(crate) fn sort_room(size: f32) -> f32 {
    size + 4.0
}

/// Paints the arrow of the direction a table's rows are sorted by the
/// column whose heading lies in `cell`, up for ascending, down for
/// `descending`, `size` high at its top right, `pad` in from its edges.
pub(crate) fn paint_sort_arrow(
    ui: &Ui,
    cell: Rect,
    (descending, size, pad): (bool, f32, Vec2),
    colour: Color32,
) {
    let at = Rect::from_min_size(
        egui::pos2(cell.right() - pad.x - size, cell.top() + pad.y),
        egui::vec2(size, size),
    );
    if ui.is_rect_visible(at) {
        let icon = if descending {
            icons::SORTED_DOWN
        } else {
            icons::SORTED_UP
        };
        icons::paint(ui.painter(), at, icon, colour);
    }
}

/// What a screen reader says of the heading of a column a click sorts
/// the rows by, `words` reading as it does: the click's "Sort by this
/// column", and which way the rows are sorted by it while they are.
pub(crate) fn sort_info(t: &L10n, words: &str, descending: Option<bool>) -> WidgetInfo {
    let label = if words.trim().is_empty() {
        t.table_sort().to_string()
    } else {
        format!("{}: {}", words.trim(), t.table_sort())
    };
    let mut info = WidgetInfo::labeled(Role::Button, true, label);
    info.current_text_value = descending.map(|down| {
        if down {
            t.table_sorted_down().to_string()
        } else {
            t.table_sorted_up().to_string()
        }
    });
    info
}

/// Where what is kept of the table beginning at the byte `at` of the text
/// whose tables are drawn under `of` lies.
fn table_key(of: Id, at: usize) -> Id {
    of.with(("table rows", at))
}

/// Unfolds the table beginning at the byte `at` of the text whose card
/// takes its clicks as `of` (its [`TableRoom::card`]) and brings its row
/// `row` into view once it is drawn, the header row counted as 0: for a
/// search hit further down it (obf-1047). The card must be drawn to
/// show it; bringing the card into view is the list's.
pub fn unfold_table(ctx: &egui::Context, of: Id, at: usize, row: usize) {
    let key = table_key(of, at);
    ctx.data_mut(|d| {
        let state: &mut TableState = d.get_temp_mut_or_default(key);
        state.unfolded = true;
        state.reveal = Some(row);
    });
    ctx.request_repaint();
}

/// Unfolds the table beginning at the byte `at` of the text whose card
/// takes its clicks as `of`, as "Show all" does, and brings no row into
/// view: on a card of a search's list whose Note was found in a row the
/// card folds away (obf-1047).
pub fn show_all_rows(ctx: &egui::Context, of: Id, at: usize) {
    let key = table_key(of, at);
    ctx.data_mut(|d| {
        let state: &mut TableState = d.get_temp_mut_or_default(key);
        state.unfolded = true;
    });
}

/// A cell of a table of a formatted text as it is drawn: the table's
/// [`TableSpot::at`], the cell's row and column, and where it lies.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct CellSpot {
    pub at: usize,
    pub cell: (usize, usize),
    pub rect: Rect,
}

/// Covered text drawn (obf-1190): where the uncovering of its text is
/// kept ([`covered::Shown::key`]), where it starts in the source, whether
/// it is uncovered, and where it lies, a rectangle on each row.
#[derive(Debug, Clone, PartialEq)]
pub struct CoverSpot {
    pub key: Id,
    pub start: usize,
    pub open: bool,
    pub rects: Vec<Rect>,
}

/// The boxes, the tags, the links and the tables of a text as it is
/// drawn, and the tables' cells; its images (obf-1183); the words of its
/// doodles' spans (obf-1184); its covered text (obf-1190).
#[derive(Debug, Clone, Default, PartialEq)]
pub struct Spots {
    pub boxes: Vec<BoxSpot>,
    pub tags: Vec<TagSpot>,
    pub links: Vec<LinkSpot>,
    pub tables: Vec<TableSpot>,
    pub cells: Vec<CellSpot>,
    pub images: Vec<ImageSpot>,
    pub doodles: Vec<DoodleSpot>,
    pub covers: Vec<CoverSpot>,
}

impl Spots {
    /// Adds the spots of another text drawn.
    pub fn extend(&mut self, other: Spots) {
        self.boxes.extend(other.boxes);
        self.tags.extend(other.tags);
        self.links.extend(other.links);
        self.tables.extend(other.tables);
        self.cells.extend(other.cells);
        self.images.extend(other.images);
        self.doodles.extend(other.doodles);
        self.covers.extend(other.covers);
    }

    /// The cell of the table at `at` drawn under `pos`, by row and
    /// column.
    pub fn cell_at(&self, at: usize, pos: Option<Pos2>) -> Option<(usize, usize)> {
        let pos = pos?;
        self.cells
            .iter()
            .find(|spot| spot.at == at && spot.rect.contains(pos))
            .map(|spot| spot.cell)
    }
}

/// The bytes `from..to` of `text` laid out in `font` and `colour`, each
/// tag in it in `accent`, unwrapped.
pub fn tag_job(
    text: &str,
    (from, to): (usize, usize),
    font: FontId,
    (colour, accent): (Color32, Color32),
) -> LayoutJob {
    let mut job = LayoutJob::default();
    let plain = TextFormat::simple(font.clone(), colour);
    let tagged = TextFormat::simple(font, accent);
    let mut at = from;
    for tag in markdown::plain_tags(text) {
        if tag.start < from || tag.end > to {
            continue;
        }
        if let (Some(before), Some(written)) =
            (text.get(at..tag.start), text.get(tag.start..tag.end))
        {
            job.append(before, 0.0, plain.clone());
            job.append(written, 0.0, tagged.clone());
            at = tag.end;
        }
    }
    job.append(text.get(at..to).unwrap_or_default(), 0.0, plain);
    job
}

/// What a screen reader says for a box showing `state`.
pub fn box_label(t: &L10n, state: BoxState) -> &'static str {
    match state {
        BoxState::Open => t.text_mark_open(),
        BoxState::Done => t.text_mark_checked(),
        BoxState::Failed => t.text_mark_failed(),
    }
}

/// The menu entry that ticks a box to `to`, its glyph first.
pub fn menu_entry(t: &L10n, to: BoxState) -> String {
    let word = match to {
        BoxState::Done => t.text_mark_check(),
        BoxState::Failed => t.text_mark_fail(),
        BoxState::Open => t.text_mark_reopen(),
    };
    format!("{} {word}", to.glyph())
}

/// Who wrote `tick` and when, as "Ann, Tue 14:02", the phone's
/// `tickText`: "You" for the user's own, the time alone when the person
/// is not known (`by` none) or blocked. The weekday stands for a time
/// within six days of `now`, the date before; `full`, as the History
/// lists them, always the weekday and the date.
pub fn tick_text(
    t: &L10n,
    tick: &BoxTick,
    by: Option<&str>,
    (now, full): (DateTime<Utc>, bool),
) -> String {
    let at = tick.at.with_timezone(&Local);
    let day = oldbrainfix_core::Day {
        year: i64::from(chrono::Datelike::year(&at)),
        month: chrono::Datelike::month(&at),
        day: chrono::Datelike::day(&at),
    };
    let clock = at.format("%H:%M");
    let when = if full {
        format!("{} {clock}", schedule_text::day_text(t, day))
    } else if now.saturating_sub(tick.at) < chrono::Duration::days(6) {
        let weekday = schedule_text::weekday_text(t, day.weekday());
        format!("{weekday} {clock}")
    } else {
        format!("{} {clock}", schedule_text::short_day_text(t, day))
    };
    let name = if tick.own { Some(t.box_tick_you()) } else { by };
    match name {
        Some(name) => t.box_tick_by(name, &when),
        None => when,
    }
}

/// Draws the bytes `shown` of the source `text` as a label of `size`
/// (the body's while `None`) in `colour`, its tags in the accent colour,
/// its boxes as `boxes` says without their ids, cut off at the edge with
/// `truncate` and wrapped otherwise, and gives where its boxes and tags
/// lie. Without either it is the plain label it was.
pub fn marked_label(
    ui: &mut Ui,
    (text, boxes): (&str, &BoxLook),
    shown: (usize, usize),
    look: (Option<f32>, Color32),
    truncate: bool,
) -> Spots {
    let (from, to) = shown;
    let Some(part) = text.get(from..to) else {
        return Spots::default();
    };
    let found = Found::in_parsed(&parsed(ui.ctx(), text, false), boxes);
    let marked = found
        .boxes
        .iter()
        .any(|b| b.0.start >= from && b.0.end <= to);
    let tagged = found.tags.iter().any(|t| t.start >= from && t.end <= to);
    let linked = found.links.iter().any(|&(s, e)| s >= from && e <= to);
    // The places a find found in it (obf-1047).
    let finds = TextFound::of(ui.ctx(), text, text_format::PLAIN);
    let finding = finds.as_ref().is_some_and(|f| !f.ranges(shown).is_empty());
    if !marked && !tagged && !linked && !finding {
        // At the Device's text size, as [`Look::of`] has it (#326,
        // obf-1019).
        let size = look.0.unwrap_or(crate::theme::LABEL);
        let rich = RichText::new(part)
            .color(look.1)
            .size(crate::theme::content(ui, size));
        let label = egui::Label::new(rich);
        crate::read_text::label(ui, if truncate { label.truncate() } else { label });
        return Spots::default();
    }
    let wrap = if truncate {
        TextWrapMode::Truncate
    } else {
        TextWrapMode::Wrap
    };
    let mut look = Look::of(ui, look);
    look.found = finds;
    let mut line = Line::default();
    add_written(&mut line, text, shown, Style::default(), (&found, &look));
    let galley = WidgetText::from(std::mem::take(&mut line.job)).into_galley(
        ui,
        Some(wrap),
        ui.available_width(),
        FontSelection::Default,
    );
    let response = crate::read_text::label(ui, egui::Label::new(galley.clone()));
    reveal_line(
        ui,
        (&galley, response.rect.min),
        &line,
        look.found.as_deref(),
    );
    line_spots(&galley, response.rect.min, &line)
}

/// Draws the bytes `shown` of the source `text`, in `format`, its boxes
/// as `boxes` says, as [`marked_label`] draws them: a formatted text as
/// it reads, line by line, a table as a grid (a row's cells one after
/// another while cut off), a code block as its lines in the fixed-width
/// font on the background of code (its lines without the fences while
/// cut off), a plain one as it is written. Gives where its boxes, tags,
/// links and tables lie.
pub fn formatted_label(
    ui: &mut Ui,
    text: (&str, &str, &BoxLook),
    shown: (usize, usize),
    look: (Option<f32>, Color32),
    truncate: bool,
) -> Spots {
    note_label(ui, text, None, shown, look, truncate)
}

/// As [`formatted_label`], a Code text coloured by `language`, the scope
/// of the grammar its Note keeps (obf-1036).
pub fn note_label(
    ui: &mut Ui,
    text: (&str, &str, &BoxLook),
    language: Option<&str>,
    shown: (usize, usize),
    look: (Option<f32>, Color32),
    truncate: bool,
) -> Spots {
    room_label(
        ui,
        text,
        language,
        shown,
        look,
        truncate,
        TableRoom::default(),
    )
}

/// As [`note_label`], its tables drawn in `room` (obf-1048): folded on a
/// card, as wide as the reading view's window.
pub fn room_label(
    ui: &mut Ui,
    text: (&str, &str, &BoxLook),
    language: Option<&str>,
    shown: (usize, usize),
    look: (Option<f32>, Color32),
    truncate: bool,
    tables: TableRoom,
) -> Spots {
    picture_label(ui, text, language, shown, look, (truncate, tables), None)
}

/// As [`room_label`], its images drawn with `photos`, those of the Note
/// or Section whose text it is (obf-1183, [`text_images`]): each a block
/// of its own between two lines, its picture or its placeholder. Without
/// them, and cut off, an image reads as its words.
pub fn picture_label(
    ui: &mut Ui,
    (text, format, boxes): (&str, &str, &BoxLook),
    language: Option<&str>,
    shown: (usize, usize),
    look: (Option<f32>, Color32),
    (truncate, tables): (bool, TableRoom),
    mut photos: Option<&mut TextPhotos<'_>>,
) -> Spots {
    if format == text_format::CODE {
        code_text_label(ui, (text, language), shown, look, (truncate, false));
        return Spots::default();
    }
    if format != text_format::MARKDOWN {
        return marked_label(ui, (text, boxes), shown, look, truncate);
    }
    let (from, to) = shown;
    if text.get(from..to).is_none() {
        return Spots::default();
    }
    let look = Look::of(ui, look)
        .finding(ui.ctx(), text, format)
        .covering(ui, text);
    let parsed = parsed(ui.ctx(), text, true);
    let found = Found::in_parsed(&parsed, boxes);
    let blocks: &[Block] = &parsed.blocks;
    let (first, last) = (line_at(text, from), line_at(text, to));
    let mut spots = Spots::default();
    let size = look.font.size;
    let extra = line_extra(ui, &look.font, LINE_HEIGHT);
    // Under the Note dialog, a text drawn in full before is drawn only
    // down to the edge of what shows, its room below kept (obf-1179).
    let height = egui::Id::unique((
        TEXT_HEIGHT,
        Arc::as_ptr(&parsed) as usize,
        text.len(),
        ui.available_width().to_bits(),
        size.to_bits(),
    ));
    let known = (!truncate && under_dialog(ui.ctx()))
        .then(|| ui.ctx().data(|d| d.get_temp::<f32>(height)))
        .flatten();
    let mut cut = false;
    let drawn_rect = ui
        .scope(|ui| {
            ui.spacing_mut().item_spacing.y = 0.0;
            let top = ui.cursor().top();
            // The kind of the line drawn last and the blank lines since.
            let mut drawn: Option<BlockKind> = None;
            let mut blank = 0;
            // Room before each line drawn (#327): by the kinds of the two,
            // or a blank line's; cut off, only the line height.
            let mut room = |ui: &mut Ui, kind: BlockKind, blank: &mut usize| {
                let gap = match drawn {
                    _ if truncate => 0.0,
                    _ if *blank > 0 => *blank as f32 * BLANK_GAP,
                    Some(prev) => line_gap(prev, kind),
                    None => 0.0,
                };
                if drawn.is_some() || *blank > 0 {
                    ui.add_space(extra + gap * size);
                }
                *blank = 0;
                drawn = Some(kind);
            };
            for block in blocks.get(first..=last).unwrap_or_default() {
                if let Some(known) = known
                    && ui.cursor().top() > ui.clip_rect().bottom()
                {
                    ui.add_space((top + known - ui.cursor().top()).max(0.0));
                    cut = true;
                    break;
                }
                if let Some(code) = &block.code {
                    if !truncate {
                        if block.line == code.first_line.max(first) {
                            room(ui, BlockKind::Code, &mut blank);
                            code_label(ui, text, (blocks, code), (first, last), &look);
                        }
                    } else if !code.is_fence(block.line) {
                        room(ui, BlockKind::Code, &mut blank);
                        let line = (block.line, block.line);
                        let colours = block_colours(ui.ctx(), text, (blocks, code), line);
                        let drawn =
                            block_label(ui, (text, block), &found, &look, (truncate, &colours));
                        spots.extend(drawn);
                    }
                    continue;
                }
                match block.embed() {
                    // A table is drawn once, at its first line shown; cut
                    // off, each line as its row reads.
                    Some(Embed::Table(table)) if !truncate => {
                        if block.line == table.first_line.max(first) {
                            room(ui, BlockKind::Table, &mut blank);
                            let moves = whole_tables::moves(text, &table);
                            let table = (text, table.as_ref(), moves);
                            spots.extend(table_label(ui, table, (&found, &look), tables));
                        }
                    }
                    // An image as a block of its own (obf-1183), where the
                    // photos it may show are known.
                    Some(Embed::Image(image)) if !truncate && photos.is_some() => {
                        room(ui, BlockKind::Image, &mut blank);
                        if let Some(photos) = photos.as_deref_mut() {
                            let spot = text_images::block(ui, &image, text.len(), photos);
                            spots.images.push(spot);
                        }
                    }
                    // A blank line reads as room, not as a line.
                    None if !truncate
                        && block.kind == BlockKind::Paragraph
                        && text
                            .get(block.start..block.end)
                            .is_some_and(|l| l.trim().is_empty()) =>
                    {
                        blank = blank.saturating_add(1);
                    }
                    _ => {
                        room(ui, block.kind, &mut blank);
                        let drawn = block_label(ui, (text, block), &found, &look, (truncate, &[]));
                        spots.extend(drawn);
                    }
                }
            }
            // Blank lines at the end keep their room.
            if blank > 0 && !cut {
                ui.add_space(blank as f32 * BLANK_GAP * size);
            }
        })
        .response
        .rect;
    if !truncate && !cut {
        let drawn = drawn_rect.height();
        ui.ctx().data_mut(|d| d.insert_temp(height, drawn));
    }
    // Its doodles over its words, where they are laid out (obf-1184); a
    // line cut off shows none, as an arrow's other end may be cut off.
    if !truncate {
        doodles::paint_read(ui, text, &spots.doodles);
    }
    spots
}

/// Draws the bytes `shown` of a Code text (#213) as written in the
/// fixed-width font, unwrapped, nothing in it a format, a tag or a box:
/// on the background of code, cut off at the edge, or moved sideways
/// with `sideways`; one line cut off without the background with
/// `truncate`, as a compact card shows it. Its parts are coloured by
/// `language`, the scope of its Note's grammar (obf-1036).
pub fn code_text_label(
    ui: &mut Ui,
    (text, language): (&str, Option<&str>),
    (from, to): (usize, usize),
    look: (Option<f32>, Color32),
    (truncate, sideways): (bool, bool),
) {
    let Some(part) = text.get(from..to) else {
        return;
    };
    let look = Look::of(ui, look);
    let format = TextFormat::simple(FontId::monospace(look.font.size * CODE_SCALE), look.colour);
    let shown = text_boxes::strip(part);
    let grammars = grammars(ui.ctx());
    let colours = match grammars.by_scope(language) {
        Some(grammar) => code_text_colours(ui.ctx(), grammar, text, (from, &shown)),
        None => Vec::new(),
    };
    // The places a find found in it (obf-1047), where its ids took no
    // room.
    let found = TextFound::of(ui.ctx(), text, text_format::CODE);
    let ranges = found
        .as_ref()
        .filter(|_| shown.len() == part.len())
        .map(|f| f.ranges((from, to)))
        .unwrap_or_default();
    let reveals = found.as_ref().filter(|f| f.reveals((from, to)));
    let mut job = LayoutJob::single_section(shown, format);
    paint_code(&mut job, 0, &colours, look.dark);
    find_marks::mark_job(&mut job, &ranges, look.dark);
    if truncate {
        crate::read_text::label(ui, egui::Label::new(job).truncate());
        return;
    }
    let framed = egui::Frame::NONE
        .fill(look.code)
        .corner_radius(4.0)
        .inner_margin(egui::Margin::symmetric(8, 6))
        .show(ui, |ui| {
            ui.set_width(ui.available_width());
            if sideways {
                egui::ScrollArea::horizontal()
                    .id_salt(("code text", from))
                    .show(ui, |ui| {
                        crate::read_text::label(ui, egui::Label::new(job).extend())
                    });
                return;
            }
            // Cut off at the edge, every line kept.
            let galley = ui.fonts_mut(|f| f.layout_job(job));
            let size = Vec2::new(ui.available_width(), galley.size().y);
            let (rect, response) = ui.allocate_exact_size(size, Sense::hover());
            let said = galley.text().to_string();
            response.widget_info(|| WidgetInfo::labeled(Role::Label, true, &said));
            ui.painter()
                .with_clip_rect(rect.intersect(ui.clip_rect()))
                .galley(rect.min, galley, look.colour);
        });
    if let Some(found) = reveals {
        find_marks::reveal(ui, &found.marks, framed.response.rect);
    }
}

/// Draws the lines of `code`, among `blocks` of `text`, from the line
/// `first` to `last` as written, in the fixed-width font on the
/// background of code: nothing in them is a format, a tag or a box.
fn code_label(
    ui: &mut Ui,
    text: &str,
    (blocks, code): (&[Block], &CodeBlock),
    (first, last): (usize, usize),
    look: &Look,
) {
    let shown: Vec<&Block> = (code.first_line.max(first)..=code.last_line.min(last))
        .filter(|&l| !code.is_fence(l))
        .filter_map(|l| blocks.get(l))
        .collect();
    let lines: Vec<String> = shown
        .iter()
        .map(|b| text_boxes::strip(text.get(b.start..b.end).unwrap_or_default()))
        .collect();
    // The places a find found in its lines (obf-1047), each where it
    // lies among the lines joined; a line whose ids took room has none.
    let mut ranges = Vec::new();
    let mut reveals = None;
    if let Some(found) = &look.found {
        let mut at = 0;
        for (block, line) in shown.iter().zip(&lines) {
            let source = (block.start, block.end);
            if line.len() == block.end.saturating_sub(block.start) {
                let found_here = found.ranges(source);
                ranges.extend(
                    found_here
                        .into_iter()
                        .map(|(a, b, c)| (a.saturating_add(at), b.saturating_add(at), c)),
                );
            }
            if found.reveals(source) {
                reveals = Some(found.marks.clone());
            }
            at = at.saturating_add(line.len().saturating_add(1));
        }
    }
    // Only its closing fence shown: nothing to draw.
    if lines.is_empty() && code.first_line < first {
        return;
    }
    let font = FontId::monospace(look.font.size * CODE_SCALE);
    let extra = line_extra(ui, &font, CODE_LINE_HEIGHT);
    let format = TextFormat::simple(font, look.colour);
    let colours = block_colours(ui.ctx(), text, (blocks, code), (first, last));
    let mut job = LayoutJob::single_section(lines.join("\n"), format);
    paint_code(&mut job, 0, &colours, look.dark);
    find_marks::mark_job(&mut job, &ranges, look.dark);
    let framed = egui::Frame::NONE
        .fill(look.code)
        .corner_radius(4.0)
        .inner_margin(egui::Margin::symmetric(8, 6))
        .show(ui, |ui| {
            ui.set_width(ui.available_width());
            let galley = WidgetText::from(job).into_galley(
                ui,
                Some(TextWrapMode::Wrap),
                ui.available_width(),
                FontSelection::Default,
            );
            let galley = spread(galley, |_, _| extra);
            // Each line the bytes it shows, for a copy's formats
            // (obf-1175).
            let mut runs = Vec::new();
            let mut at: usize = 0;
            for (block, line) in shown.iter().zip(&lines) {
                let chars = line.chars().count();
                runs.push(((at, at.saturating_add(chars)), (block.start, block.end)));
                at = at.saturating_add(chars.saturating_add(1));
            }
            let from = crate::read_text::Source {
                text,
                runs: &runs,
                boxes: &BTreeMap::<String, BoxState>::new,
            };
            crate::read_text::label_from(ui, egui::Label::new(galley), Some(from));
        });
    if let Some(marks) = reveals {
        find_marks::reveal(ui, &marks, framed.response.rect);
    }
}

/// How a formatted text is drawn: its font, its colour, the accent for
/// links, tags and a quote's bar, the dimmer colour of a quote's words,
/// the background of code and whether the colours of code's parts are
/// the dark look's.
#[derive(Clone)]
pub(crate) struct Look {
    font: FontId,
    colour: Color32,
    accent: Color32,
    weak: Color32,
    code: Color32,
    dark: bool,
    /// The places a find found in the text drawn (obf-1047).
    found: Option<Arc<TextFound>>,
    /// Its covered text uncovered where it is drawn (obf-1190); none
    /// uncovered while `None`.
    covers: Option<Arc<covered::Shown>>,
}

/// The places the find marks set found in a text drawn, and which of them
/// is the current one (obf-1047).
pub(crate) struct TextFound {
    hits: Arc<find_marks::Hits>,
    marks: Arc<find_marks::FindMarks>,
    current: Option<usize>,
}

impl TextFound {
    /// Those of the source `text` in `format`, while find marks are set
    /// that find something in it.
    fn of(ctx: &egui::Context, text: &str, format: &str) -> Option<Arc<TextFound>> {
        let (hits, marks) = find_marks::hits(ctx, text, format)?;
        let current = hits.current(&marks);
        Some(Arc::new(TextFound {
            hits,
            marks,
            current,
        }))
    }

    /// The ranges of the source bytes `from..to` that are places found,
    /// in bytes of that part from its start, each with whether it is the
    /// current one.
    fn ranges(&self, (from, to): (usize, usize)) -> Vec<(usize, usize, bool)> {
        self.hits
            .across((from, to), self.current)
            .into_iter()
            .map(|(h, current)| {
                let a = h.source.0.max(from).saturating_sub(from);
                let b = h.source.1.min(to).saturating_sub(from);
                (a, b, current)
            })
            .collect()
    }

    /// Whether the current place lies across the source bytes
    /// `from..to` and is to come into view.
    fn reveals(&self, (from, to): (usize, usize)) -> bool {
        self.marks.reveal
            && self
                .current
                .and_then(|i| self.hits.found.get(i))
                .is_some_and(|h| {
                    h.source.0 < to && from < h.source.1.max(h.source.0.saturating_add(1))
                })
    }
}

impl Look {
    /// The body's font of `size` (its own while `None`) in `colour`, at
    /// the Device's text size (#326, obf-1019), the rest as `ui`'s
    /// visuals have it.
    pub(crate) fn of(ui: &Ui, (size, colour): (Option<f32>, Color32)) -> Look {
        // The body's own size before the text size grows it (obf-1081).
        let mut font = TextStyle::Body.resolve(ui.style());
        font.size = crate::theme::content(ui, size.unwrap_or(crate::theme::LABEL));
        let visuals = ui.visuals();
        Look {
            font,
            colour,
            accent: visuals.hyperlink_color,
            weak: visuals.weak_text_color(),
            code: visuals.code.bg_color,
            dark: visuals.dark_mode,
            found: None,
            covers: None,
        }
    }

    /// As it is, with the places a find found in the source `text` in
    /// `format` (obf-1047).
    pub(crate) fn finding(mut self, ctx: &egui::Context, text: &str, format: &str) -> Look {
        self.found = TextFound::of(ctx, text, format);
        self
    }

    /// As it is, with the covered text of the source `text` uncovered
    /// where `ui` draws it (obf-1190).
    pub(crate) fn covering(mut self, ui: &Ui, text: &str) -> Look {
        self.covers = covered::shown(ui, text);
        self
    }

    /// Its font, at the size it shows.
    pub(crate) fn font(&self) -> FontId {
        self.font.clone()
    }
}

/// The grammars code is coloured with around a context (obf-1037) and
/// how often the person's own ones changed, so colours worked out with
/// one that is gone are not taken again.
#[derive(Clone)]
struct Held {
    grammars: Arc<Grammars>,
    generation: u64,
}

/// Where the context keeps the [`Held`] grammars.
fn grammars_id() -> Id {
    Id::unique("oldbrainfix-grammars")
}

/// The built-in grammars alone, as the person's grammars before any are
/// handed in.
fn built_in() -> Arc<Grammars> {
    static BUILT_IN: std::sync::OnceLock<Arc<Grammars>> = std::sync::OnceLock::new();
    BUILT_IN
        .get_or_init(|| Arc::new(Grammars::with_added(Vec::new())))
        .clone()
}

/// Colours code around `ctx` with `grammars`, the person's (obf-1037),
/// for every window; set each frame, so one added, removed or arriving
/// by sync colours at once.
pub fn set_grammars(ctx: &egui::Context, grammars: Arc<Grammars>) {
    ctx.data_mut(|d| {
        let held = d.get_temp::<Held>(grammars_id());
        let generation = match held {
            Some(held) if Arc::ptr_eq(&held.grammars, &grammars) => return,
            Some(held) => {
                let same = held.grammars.added.len() == grammars.added.len()
                    && held
                        .grammars
                        .added
                        .iter()
                        .zip(&grammars.added)
                        .all(|(a, b)| Arc::ptr_eq(a, b));
                held.generation.saturating_add(u64::from(!same))
            }
            None => 0,
        };
        d.insert_temp(
            grammars_id(),
            Held {
                grammars,
                generation,
            },
        );
    });
}

/// The grammars code is coloured with around `ctx`: the person's as last
/// handed in, the built-in ones until then.
pub fn grammars(ctx: &egui::Context) -> Arc<Grammars> {
    ctx.data(|d| d.get_temp::<Held>(grammars_id()))
        .map_or_else(built_in, |held| held.grammars)
}

/// How often the person's own grammars changed around `ctx`.
fn generation(ctx: &egui::Context) -> u64 {
    ctx.data(|d| d.get_temp::<Held>(grammars_id()))
        .map_or(0, |held| held.generation)
}

/// A text to colour in a grammar, for [`ColourCache`]: told apart by the
/// grammar, the generation of the person's grammars it is one of, and
/// the text.
#[derive(Clone, Copy)]
struct Colouring<'a> {
    grammar: &'a Grammar,
    generation: u64,
    text: &'a str,
}

impl std::hash::Hash for Colouring<'_> {
    fn hash<H: std::hash::Hasher>(&self, state: &mut H) {
        std::ptr::from_ref(self.grammar).hash(state);
        self.grammar.scope.hash(state);
        self.generation.hash(state);
        self.text.hash(state);
    }
}

/// Colours code by its grammar, for [`ColourCache`].
#[derive(Default)]
struct Colourer;

impl ComputerMut<Colouring<'_>, Arc<Vec<CodeSpan>>> for Colourer {
    fn compute(&mut self, key: Colouring<'_>) -> Arc<Vec<CodeSpan>> {
        Arc::new(key.grammar.colour(key.text))
    }
}

/// The coloured parts of the texts drawn, by their grammar and the text,
/// kept while they are drawn frame after frame.
type ColourCache = FrameCache<Arc<Vec<CodeSpan>>, Colourer>;

/// The coloured parts of `text` in `grammar` (obf-1036), in bytes of
/// `text`: from the context's cache while the same text was drawn in the
/// frame before, so a frame does not colour it again.
pub fn code_colours(ctx: &egui::Context, grammar: &Grammar, text: &str) -> Arc<Vec<CodeSpan>> {
    if text.is_empty() {
        return Arc::default();
    }
    let key = Colouring {
        grammar,
        generation: generation(ctx),
        text,
    };
    ctx.memory_mut(|m| m.caches.cache::<ColourCache>().get(key).clone())
}

/// The parts of `spans` within the bytes `from..to`, counted from `from`.
fn clipped(spans: &[CodeSpan], (from, to): (usize, usize)) -> Vec<CodeSpan> {
    spans
        .iter()
        .filter(|s| s.end > from && s.start < to)
        .map(|s| CodeSpan {
            start: s.start.max(from).saturating_sub(from),
            end: s.end.min(to).saturating_sub(from),
            colour: s.colour,
        })
        .collect()
}

/// The coloured parts of `shown`, the bytes from `from` of the Code text
/// `text` as they show, without the ids of boxes: the whole text coloured
/// in `grammar`, so a part in the middle of a comment or a string reads
/// as one; `shown` coloured alone where the ids taken out move it.
fn code_text_colours(
    ctx: &egui::Context,
    grammar: &Grammar,
    text: &str,
    (from, shown): (usize, &str),
) -> Vec<CodeSpan> {
    let whole = text_boxes::strip(text);
    let at = text_boxes::strip(text.get(..from).unwrap_or_default()).len();
    let end = at.saturating_add(shown.len());
    if whole.get(at..end) == Some(shown) {
        clipped(&code_colours(ctx, grammar, &whole), (at, end))
    } else {
        code_colours(ctx, grammar, shown).to_vec()
    }
}

/// The grammar among `grammars` the fence of `code` names (obf-1036);
/// none for a fence naming none or one not known here.
fn fence_grammar<'a>(grammars: &'a Grammars, code: &CodeBlock) -> Option<&'a Grammar> {
    grammars.for_fence(code.language())
}

/// The coloured parts of the lines `first..=last` of `code`, among
/// `blocks` of `text`, as they show, without its fences and the ids of
/// boxes and joined by line breaks: all its lines coloured as one text by
/// the language its fence names, so what spans lines reads as one; none
/// for a fence naming none or one not known.
fn block_colours(
    ctx: &egui::Context,
    text: &str,
    (blocks, code): (&[Block], &CodeBlock),
    (first, last): (usize, usize),
) -> Vec<CodeSpan> {
    let grammars = grammars(ctx);
    let Some(grammar) = fence_grammar(&grammars, code) else {
        return Vec::new();
    };
    let (mut whole, mut from, mut to) = (String::new(), None, 0);
    let lines = (code.first_line..=code.last_line).filter(|&l| !code.is_fence(l));
    for (i, l) in lines.enumerate() {
        let Some(block) = blocks.get(l) else {
            continue;
        };
        if i > 0 {
            whole.push('\n');
        }
        if l >= first && from.is_none() {
            from = Some(whole.len());
        }
        whole.push_str(&text_boxes::strip(
            text.get(block.start..block.end).unwrap_or_default(),
        ));
        if l <= last {
            to = whole.len();
        }
    }
    let Some(from) = from.filter(|&f| f <= to) else {
        return Vec::new();
    };
    clipped(&code_colours(ctx, grammar, &whole), (from, to))
}

/// Draws the coloured parts `spans` of `job`'s text, counted from its
/// byte `from`, in their colours, the dark look's while `dark`
/// (obf-1036): its sections are cut where a part begins and ends, and
/// only their glyphs' colour changes; font, background and every byte
/// stay.
pub fn paint_code(job: &mut LayoutJob, from: usize, spans: &[CodeSpan], dark: bool) {
    if spans.is_empty() {
        return;
    }
    let sections = std::mem::take(&mut job.sections);
    let mut out = Vec::with_capacity(sections.len().saturating_add(spans.len().saturating_mul(2)));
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
                out.push(egui::text::LayoutSection {
                    leading_space: lead,
                    wrap_indent: 0.0,
                    byte_range: egui::text::ByteIndex(a)..egui::text::ByteIndex(b),
                    format,
                });
            }
        };
        for span in spans {
            let (a, b) = (
                span.start.saturating_add(from).max(at),
                span.end.saturating_add(from).min(end),
            );
            if a >= b {
                continue;
            }
            piece(at, a, section.format.clone());
            let mut coloured = section.format.clone();
            coloured.color = theme::code_colour(dark, span.colour);
            piece(a, b, coloured);
            at = b;
        }
        piece(at, end, section.format);
    }
    job.sections = out;
}

/// The coloured parts of every fenced code block of the formatted source
/// `text` whose fence names a language known here (obf-1036), in bytes
/// of `text`, for its edit field: each block's lines between its fences
/// coloured as one text, as written.
pub fn fence_colours(ctx: &egui::Context, text: &str) -> Vec<CodeSpan> {
    let blocks = markdown::parsed(text);
    let grammars = grammars(ctx);
    let mut spans = Vec::new();
    let mut done = None;
    for block in blocks.iter() {
        let Some(code) = &block.code else {
            continue;
        };
        if done == Some(code.first_line) {
            continue;
        }
        done = Some(code.first_line);
        let Some(grammar) = fence_grammar(&grammars, code) else {
            continue;
        };
        let mut content = (code.first_line..=code.last_line)
            .filter(|&l| !code.is_fence(l))
            .filter_map(|l| blocks.get(l));
        let (Some(start), Some(end)) = (
            content.clone().next().map(|b| b.start),
            content.next_back().map(|b| b.end),
        ) else {
            continue;
        };
        let Some(written) = text.get(start..end) else {
            continue;
        };
        spans.extend(
            code_colours(ctx, grammar, written)
                .iter()
                .map(|s| CodeSpan {
                    start: s.start.saturating_add(start),
                    end: s.end.saturating_add(start),
                    colour: s.colour,
                }),
        );
    }
    spans
}

/// The line `at`, a byte of `text`, lies on, counted from 0.
pub(crate) fn line_at(text: &str, at: usize) -> usize {
    text.get(..at)
        .unwrap_or(text)
        .bytes()
        .filter(|&b| b == b'\n')
        .count()
}

/// The boxes, the tags and the web addresses (#222) of a text, in its
/// source, a table's cells' among them: each box with the state it shows
/// and what it says after it. A box or a tag inside a web address is
/// none.
pub(crate) struct Found {
    boxes: Vec<(FoundBox, BoxState, Option<String>)>,
    tags: Vec<FoundTag>,
    links: Vec<(usize, usize)>,
}

impl Found {
    /// Those of the source `text` in `format`, its boxes as `look` says.
    pub(crate) fn of(text: &str, format: &str, look: &BoxLook) -> Found {
        let markdown = format == text_format::MARKDOWN;
        Found::in_parsed(&Parsed::of(text, markdown), look)
    }

    /// The states its boxes show, by their ids.
    fn states(&self) -> BTreeMap<String, BoxState> {
        self.boxes
            .iter()
            .map(|(b, state, _)| (b.id.clone(), *state))
            .collect()
    }

    /// Those `parsed` holds, its boxes as `look` says.
    fn in_parsed(parsed: &Parsed, look: &BoxLook) -> Found {
        let links = parsed.links.clone();
        let boxes = parsed
            .boxes
            .iter()
            .filter(|b| !links.iter().any(|&(s, e)| b.start < e && s < b.end))
            .map(|b| {
                let state = look.state(b);
                let after = look.after.get(&b.id).cloned();
                (b.clone(), state, after)
            })
            .collect();
        Found {
            boxes,
            tags: parsed.tags.clone(),
            links,
        }
    }
}

/// What a text is parsed into before it is drawn: its lines, its web
/// addresses, boxes and tags, as Markdown or as plain text.
struct Parsed {
    /// Shared with the other reads of the same long text (obf-1179).
    blocks: Arc<Vec<Block>>,
    links: Vec<(usize, usize)>,
    boxes: Vec<FoundBox>,
    tags: Vec<FoundTag>,
}

impl Parsed {
    fn of(text: &str, markdown: bool) -> Parsed {
        let (blocks, links, tags) = if markdown {
            (
                markdown::parsed(text),
                markdown::autolinks(text),
                markdown::tags(text),
            )
        } else {
            (
                Arc::default(),
                markdown::plain_autolinks(text),
                markdown::plain_tags(text),
            )
        };
        Parsed {
            blocks,
            links,
            boxes: text_boxes::find(text),
            tags,
        }
    }
}

/// Parses each text once while it is drawn frame after frame (obf-1069),
/// forgotten the first frame it is not.
#[derive(Default)]
struct Parser;

impl ComputerMut<(&str, bool), Arc<Parsed>> for Parser {
    fn compute(&mut self, (text, markdown): (&str, bool)) -> Arc<Parsed> {
        Arc::new(Parsed::of(text, markdown))
    }
}

type ParsedTexts = FrameCache<Arc<Parsed>, Parser>;

/// Where [`parses`] counts.
const PARSES: &str = "text parses";

/// Where the height a formatted text took when drawn in full is kept,
/// and whether the texts drawn now lie under the Note dialog (obf-1179).
const TEXT_HEIGHT: &str = "text height";
const UNDER_DIALOG: &str = "text under the dialog";

/// Has the texts drawn in `ctx` from now on lie under the Note dialog
/// or not (obf-1179): beneath it, where nothing in them takes a click, a
/// long one drawn in full before is drawn only down to the edge of what
/// shows, so a letter typed in the dialog does not wait for the
/// thousands of lines of its own card below.
pub fn set_under_dialog(ctx: &egui::Context, under: bool) {
    ctx.data_mut(|d| d.insert_temp(egui::Id::unique(UNDER_DIALOG), under));
}

/// Whether the texts drawn now lie under the Note dialog.
fn under_dialog(ctx: &egui::Context) -> bool {
    ctx.data(|d| d.get_temp::<bool>(egui::Id::unique(UNDER_DIALOG)))
        .unwrap_or_default()
}

/// `text` parsed, as Markdown or plain, from what was drawn the frame
/// before where it was.
fn parsed(ctx: &egui::Context, text: &str, markdown: bool) -> Arc<Parsed> {
    ctx.memory_mut(|m| {
        let cache = m.caches.cache::<ParsedTexts>();
        let held = CacheTrait::len(cache);
        let parsed = cache.get((text, markdown)).clone();
        if CacheTrait::len(cache) > held {
            *m.data
                .get_temp_mut_or_default::<usize>(egui::Id::unique(PARSES)) = (*m
                .data
                .get_temp_mut_or_default::<usize>(egui::Id::unique(PARSES)))
            .saturating_add(1);
        }
        parsed
    })
}

/// How often a text drawn was parsed in `ctx`: what a test counts by
/// (obf-1069).
pub fn parses(ctx: &egui::Context) -> usize {
    ctx.data(|d| d.get_temp::<usize>(egui::Id::unique(PARSES)))
        .unwrap_or_default()
}

/// What a part of a line is inside of.
#[derive(Clone, Copy, Default)]
struct Style {
    bold: bool,
    italic: bool,
    strike: bool,
    underline: bool,
    /// Inside a link that may be opened.
    link: bool,
    quote: bool,
    /// The text colour and the font size of the innermost bracketed
    /// spans around it that have one (obf-1181, ADR 0059).
    colour: Option<Colour>,
    size: Option<Size>,
    /// The colour of the innermost highlight around it (obf-1182).
    highlight: Option<Highlight>,
    /// On a line cut off, which keeps one size, as its heading does.
    flat: bool,
}

/// A line of a formatted text laid out: what it shows, in `job`; its bold
/// parts once more, in `ghost`, drawn a little to the right over them, as
/// egui's fonts have no bold; and where its boxes, tags and links lie in
/// it, in characters.
#[derive(Default)]
struct Line {
    job: LayoutJob,
    ghost: LayoutJob,
    bold: bool,
    chars: usize,
    boxes: Vec<(String, BoxState, (usize, usize))>,
    tags: Vec<(usize, String, (usize, usize))>,
    links: Vec<(usize, String, (usize, usize))>,
    /// Where the words of its doodles' spans lie in it, in characters,
    /// each span by where it starts in the source (obf-1184).
    doodles: Vec<(usize, (usize, usize))>,
    /// Where the current place a find found lies in it, in characters,
    /// while it is to come into view (obf-1047).
    current: Option<(usize, usize)>,
    /// Which of its characters show which bytes of the source, for the
    /// formats a copy takes along (obf-1175).
    runs: Vec<crate::read_text::Run>,
    /// Where its covered text lies in it, in characters, each span by
    /// where its uncovering is kept, where it starts in the source and
    /// whether it is uncovered (obf-1190).
    covers: Vec<(Id, usize, bool, (usize, usize))>,
}

impl Line {
    /// Adds `shown`, which stands for the source bytes `source`, in
    /// `format`, the places found across them on their tints (obf-1047):
    /// cut where they lie while it shows as written, else on it whole, as
    /// a box's glyph or a link without an id. Gives where it lies, in
    /// characters.
    fn push_src(
        &mut self,
        shown: &str,
        format: (TextFormat, bool),
        source: (usize, usize),
        look: &Look,
    ) -> (usize, usize) {
        let chars = self.push_found(shown, format, source, look);
        if chars.1 > chars.0 {
            self.runs.push((chars, source));
        }
        chars
    }

    /// [`Line::push_src`] without noting where its characters come from.
    fn push_found(
        &mut self,
        shown: &str,
        (format, bold): (TextFormat, bool),
        source: (usize, usize),
        look: &Look,
    ) -> (usize, usize) {
        let Some(found) = look.found.as_ref() else {
            return self.push(shown, format, bold);
        };
        let ranges = found.ranges(source);
        if ranges.is_empty() {
            return self.push(shown, format, bold);
        }
        let from = self.chars;
        let reveal = found.reveals(source);
        let note = |line: &mut Line, chars: (usize, usize)| {
            line.current = Some(match line.current {
                Some((a, b)) => (a.min(chars.0), b.max(chars.1)),
                None => chars,
            });
        };
        if shown.len() != source.1.saturating_sub(source.0) {
            let current = ranges.iter().any(|r| r.2);
            let chars = self.push(shown, find_marks::marked(&format, look.dark, current), bold);
            if current && reveal {
                note(self, chars);
            }
            return (from, self.chars);
        }
        let mut at = 0;
        for (a, b, current) in ranges {
            let a = a.max(at);
            let (Some(before), Some(piece)) = (shown.get(at..a), shown.get(a..b)) else {
                continue;
            };
            self.push(before, format.clone(), bold);
            let marked = find_marks::marked(&format, look.dark, current);
            let chars = self.push(piece, marked, bold);
            if current && reveal {
                note(self, chars);
            }
            at = b;
        }
        self.push(shown.get(at..).unwrap_or_default(), format, bold);
        (from, self.chars)
    }

    /// Adds `shown` in `format`; gives where it lies, in characters.
    fn push(&mut self, shown: &str, format: TextFormat, bold: bool) -> (usize, usize) {
        let from = self.chars;
        if shown.is_empty() {
            return (from, from);
        }
        let mut ghost = format.clone();
        ghost.background = Color32::TRANSPARENT;
        ghost.underline = Stroke::NONE;
        ghost.strikethrough = Stroke::NONE;
        if !bold {
            ghost.color = Color32::TRANSPARENT;
        }
        self.bold |= bold;
        self.job.append(shown, 0.0, format);
        self.ghost.append(shown, 0.0, ghost);
        self.chars = self.chars.saturating_add(shown.chars().count());
        (from, self.chars)
    }
}

/// The format of a part inside `style`, code in the fixed-width font on
/// its background. A text colour is drawn in the shade of the look's
/// theme, but in a link, which keeps the link's colour; a font size is
/// a step from the size of the line (obf-1181). A highlight is a ground
/// in the shade of the theme behind the words, which keep their colour;
/// code in one has its tint over that ground (obf-1182).
fn part_format(look: &Look, style: Style, code: bool) -> TextFormat {
    let mut font = look.font.clone();
    if let Some(size) = style.size.filter(|_| !style.flat) {
        font.size *= size.scale() as f32;
    }
    if code {
        font = FontId::monospace(font.size * CODE_SCALE);
    }
    let colour = match style.colour {
        _ if style.link => look.accent,
        Some(colour) => theme::text_colour(look.dark, colour),
        None if style.quote => look.weak,
        None => look.colour,
    };
    let mut format = TextFormat::simple(font, colour);
    format.italics = style.italic;
    if style.strike {
        format.strikethrough = Stroke::new(1.0, colour);
    }
    if style.link || style.underline {
        format.underline = Stroke::new(1.0, colour);
    }
    let ground = style
        .highlight
        .map(|h| theme::highlight_ground(look.dark, h));
    if code {
        // A light tint behind the word, a little wider than it (#327).
        format.background = ground.map_or(look.code, |g| g.blend(look.code));
        format.expand_bg = CODE_PAD * look.font.size;
    } else if let Some(ground) = ground {
        format.background = ground;
        format.expand_bg = 1.0;
    }
    format
}

/// Adds the parts `spans` of `text` to `line`.
fn add_spans(line: &mut Line, text: &str, spans: &[Span], style: Style, ctx: (&Found, &Look)) {
    let look = ctx.1;
    for span in spans {
        match span.kind {
            SpanKind::Text if span.content_start == span.start => {
                add_written(line, text, (span.start, span.end), style, ctx);
            }
            // Never an id drawn, of a box or of a glyph copied in.
            SpanKind::Text => {
                let shown = text_boxes::strip(&span.text);
                let format = (part_format(look, style, false), style.bold);
                line.push_src(&shown, format, (span.start, span.end), look);
            }
            SpanKind::Code => {
                let shown = text_boxes::strip(&span.text);
                let format = (part_format(look, style, true), style.bold);
                let source = (span.content_start, span.content_end);
                line.push_src(&shown, format, source, look);
            }
            SpanKind::Bold => {
                let inner = Style {
                    bold: true,
                    ..style
                };
                add_spans(line, text, &span.children, inner, ctx);
            }
            SpanKind::Italic => {
                let inner = Style {
                    italic: true,
                    ..style
                };
                add_spans(line, text, &span.children, inner, ctx);
            }
            SpanKind::Strike => {
                let inner = Style {
                    strike: true,
                    ..style
                };
                add_spans(line, text, &span.children, inner, ctx);
            }
            SpanKind::Underline => {
                let inner = Style {
                    underline: true,
                    ..style
                };
                add_spans(line, text, &span.children, inner, ctx);
            }
            // Its own colour and size, in place of those of a span around
            // it (obf-1181, ADR 0059).
            SpanKind::Styled => {
                let inner = Style {
                    colour: span.colour.or(style.colour),
                    size: span.size.or(style.size),
                    ..style
                };
                add_spans(line, text, &span.children, inner, ctx);
            }
            // On its own ground, in place of that of a highlight around
            // it (obf-1182, ADR 0059).
            SpanKind::Highlight => {
                let inner = Style {
                    highlight: span.highlight.or(style.highlight),
                    ..style
                };
                add_spans(line, text, &span.children, inner, ctx);
            }
            // A doodle's span (obf-1184, ADR 0061): its words as they are,
            // and where they lie, for the doodle drawn over them.
            SpanKind::Doodle => {
                let from = line.chars;
                add_spans(line, text, &span.children, style, ctx);
                line.doodles.push((span.start, (from, line.chars)));
            }
            // Covered text (obf-1190, ADR 0062): a dot for each character
            // of its words on the covered ground, its words once a click
            // uncovered it where it is drawn; where it lies, for that
            // click. Its whole source stands behind the dots, so a copy
            // takes its words, as a copy does (ADR 0062).
            SpanKind::Covered => {
                let from = line.chars;
                let shown = look.covers.as_deref();
                let open = shown.is_some_and(|s| s.is_open(span.start));
                if open {
                    add_spans(line, text, &span.children, style, ctx);
                } else {
                    let dots = covered::dots(&text_boxes::strip(&span.visible()));
                    let mut format = part_format(look, style, false);
                    format.color = look.weak;
                    format.background = covered::ground(look.dark);
                    format.expand_bg = 1.0;
                    format.underline = Stroke::NONE;
                    format.strikethrough = Stroke::NONE;
                    let source = (span.start, span.end);
                    line.push_src(&dots, (format, style.bold), source, look);
                }
                if let Some(shown) = shown.filter(|_| line.chars > from) {
                    line.covers
                        .push((shown.key, span.start, open, (from, line.chars)));
                }
            }
            SpanKind::Link => {
                // Only to a web or e-mail address; any other is its words.
                let opens = !style.link && markdown::may_open(&span.url);
                let from = line.chars;
                let inner = Style {
                    link: style.link || opens,
                    ..style
                };
                add_spans(line, text, &span.children, inner, ctx);
                if opens {
                    line.links
                        .push((span.start, span.url.clone(), (from, line.chars)));
                }
            }
        }
    }
}

/// What a run of characters shown as written holds: a box, by its place
/// among those found, a tag or a web address.
enum Cut {
    Box(usize),
    Tag,
    Link,
}

/// Adds the bytes `start..end` of `text`, shown as written, to `line`,
/// its boxes, tags and web addresses cut out of it: a box as the glyph of
/// the state it shows, its id left out, and with Show ticks what it says
/// after it, small and dim; a web address as a link that opens (#222); a
/// tag in a link's words is part of the link.
fn add_written(
    line: &mut Line,
    text: &str,
    (start, end): (usize, usize),
    style: Style,
    (found, look): (&Found, &Look),
) {
    let format = part_format(look, style, false);
    let mut cuts: Vec<(usize, usize, Cut)> = found
        .boxes
        .iter()
        .enumerate()
        .filter(|(_, b)| b.0.start >= start && b.0.end <= end)
        .map(|(i, b)| (b.0.start, b.0.end, Cut::Box(i)))
        .collect();
    if !style.link {
        cuts.extend(
            found
                .tags
                .iter()
                .filter(|t| t.start >= start && t.end <= end)
                .map(|t| (t.start, t.end, Cut::Tag)),
        );
        cuts.extend(
            found
                .links
                .iter()
                .filter(|&&(s, e)| s >= start && e <= end)
                .map(|&(s, e)| (s, e, Cut::Link)),
        );
    }
    cuts.sort_by_key(|c| c.0);
    let mut at = start;
    for (a, b, cut) in cuts {
        let (Some(before), Some(piece)) = (text.get(at..a), text.get(a..b)) else {
            continue;
        };
        line.push_src(before, (format.clone(), style.bold), (at, a), look);
        match cut {
            Cut::Box(i) => {
                let Some((found, state, after)) = found.boxes.get(i) else {
                    continue;
                };
                let glyph = state.glyph().to_string();
                let chars = line.push_src(&glyph, (format.clone(), style.bold), (a, b), look);
                line.boxes.push((found.id.clone(), *state, chars));
                if let Some(after) = after {
                    let small =
                        TextFormat::simple(FontId::proportional(look.font.size * 0.75), look.weak);
                    line.push(&format!(" {after} "), small, false);
                }
            }
            Cut::Tag => {
                let mut tagged = format.clone();
                tagged.color = look.accent;
                let chars = line.push_src(piece, (tagged, style.bold), (a, b), look);
                line.tags.push((a, piece.to_string(), chars));
            }
            Cut::Link => {
                // Never an id drawn, of a glyph copied in.
                let url = text_boxes::strip(piece);
                let linked = Style {
                    link: true,
                    ..style
                };
                let format = (part_format(look, linked, false), style.bold);
                let chars = line.push_src(&url, format, (a, b), look);
                if markdown::may_open(&url) {
                    line.links.push((a, url, chars));
                }
            }
        }
        at = b;
    }
    let rest = text.get(at..end).unwrap_or_default();
    line.push_src(rest, (format, style.bold), (at, end), look);
}

/// What goes before an item's words: its bullet, one of its level, or
/// its number.
fn item_prefix(block: &Block, look: &Look, colour: Color32) -> Option<LayoutJob> {
    let (shown, font) = match block.kind {
        // The proportional font has no "◦" and "▪"; the fixed-width one has.
        BlockKind::Bullet if block.level > 1 => {
            ("▪".to_string(), FontId::monospace(look.font.size))
        }
        BlockKind::Bullet if block.level > 0 => {
            ("◦".to_string(), FontId::monospace(look.font.size))
        }
        BlockKind::Bullet => ("•".to_string(), look.font.clone()),
        BlockKind::Numbered => (format!("{}.", block.number), look.font.clone()),
        _ => return None,
    };
    Some(LayoutJob::simple_singleline(shown, font, colour))
}

/// Draws the line `block` of `text`, cut off at the edge with `truncate`
/// and wrapped otherwise, and gives where its marks, tags and links lie.
/// A heading cut off keeps the size of the words around it; a line of a
/// code block takes the colours `colours` of its parts (obf-1036).
fn block_label(
    ui: &mut Ui,
    (text, block): (&str, &Block),
    found: &Found,
    look: &Look,
    (truncate, colours): (bool, &[CodeSpan]),
) -> Spots {
    let mut font = look.font.clone();
    let heading = match block.kind {
        BlockKind::Heading1 => Some(HEADING1),
        BlockKind::Heading2 => Some(HEADING2),
        _ => None,
    };
    if let Some(scale) = heading
        && !truncate
    {
        font.size *= scale;
    }
    let look = Look {
        font,
        colour: look.colour,
        accent: look.accent,
        weak: look.weak,
        code: look.code,
        dark: look.dark,
        found: look.found.clone(),
        covers: look.covers.clone(),
    };
    let style = Style {
        bold: heading.is_some(),
        quote: block.kind == BlockKind::Quote,
        flat: truncate,
        ..Style::default()
    };
    let mut line = Line::default();
    match &block.table {
        // A row cut off: its cells that show something, one after
        // another; the line marking the first column as headings as the
        // header row, the delimiter row as nothing.
        Some(table) => {
            let shown = block
                .row
                .or((block.line.saturating_add(2) == table.delimiter_line).then_some(0))
                .and_then(|row| Some((row, table.rows.get(row)?)));
            if let Some((number, row)) = shown {
                let cells = row.cells.iter().filter(|c| c.end > c.start);
                for (i, cell) in cells.enumerate() {
                    if i > 0 {
                        line.push(" ", part_format(&look, style, false), false);
                    }
                    let style = Style {
                        bold: number == 0,
                        ..style
                    };
                    add_spans(&mut line, text, &cell.spans, style, (found, &look));
                }
            }
        }
        // A line of a code block as written, in the fixed-width font.
        None if block.kind == BlockKind::Code => {
            let shown = text_boxes::strip(text.get(block.start..block.end).unwrap_or_default());
            line.push(&shown, part_format(&look, style, true), false);
            paint_code(&mut line.job, 0, colours, look.dark);
            // The places found, over its colours (obf-1047).
            if let Some(found) = &look.found {
                let source = (block.start, block.end);
                let ranges = found.ranges(source);
                find_marks::mark_job(&mut line.job, &ranges, look.dark);
                if found.reveals(source)
                    && let Some(&(a, b, _)) = ranges.iter().find(|r| r.2)
                {
                    let chars = |at: usize| shown.get(..at).map_or(0, |s| s.chars().count());
                    line.current = Some((chars(a), chars(b)));
                }
            }
        }
        None => add_spans(&mut line, text, &block.spans, style, (found, &look)),
    }
    let quote = block.kind == BlockKind::Quote;
    let indent = match block.kind {
        // Each level further in by as much (obf-1187).
        BlockKind::Bullet | BlockKind::Numbered => 20.0 * block.level as f32,
        _ if quote => 12.0,
        _ => 0.0,
    };
    let wrap = if truncate {
        TextWrapMode::Truncate
    } else {
        TextWrapMode::Wrap
    };
    let row = ui.horizontal_top(|ui| {
        ui.spacing_mut().item_spacing.x = 0.0;
        // The indent grows with the text size (#326, obf-1019).
        ui.add_space(crate::theme::content(ui, indent));
        if let Some(prefix) = item_prefix(block, &look, look.colour) {
            let galley = WidgetText::from(prefix).into_galley(
                ui,
                Some(TextWrapMode::Extend),
                f32::INFINITY,
                FontSelection::Default,
            );
            let (rect, _) = ui.allocate_exact_size(
                egui::vec2(galley.size().x.max(14.0) + 6.0, galley.size().y),
                Sense::hover(),
            );
            ui.painter().galley(rect.min, galley, look.colour);
        }
        if line.chars == 0 {
            // A blank line keeps its height.
            let height = ui.fonts_mut(|f| f.row_height(&look.font));
            ui.allocate_exact_size(egui::vec2(1.0, height), Sense::hover());
            return Spots::default();
        }
        let galley = WidgetText::from(std::mem::take(&mut line.job)).into_galley(
            ui,
            Some(wrap),
            ui.available_width(),
            FontSelection::Default,
        );
        // Its rows as far apart as the line height says (#327).
        let extra = line_extra(ui, &look.font, LINE_HEIGHT);
        let galley = spread(galley, |_, _| extra);
        // A copy of it takes its formats along (obf-1175).
        let states = || found.states();
        let from = crate::read_text::Source {
            text,
            runs: &line.runs,
            boxes: &states,
        };
        let label = egui::Label::new(galley.clone());
        let response = crate::read_text::label_from(ui, label, Some(from));
        let origin = response.rect.min;
        reveal_line(ui, (&galley, origin), &line, look.found.as_deref());
        if line.bold && ui.is_rect_visible(response.rect) {
            let mut ghost = std::mem::take(&mut line.ghost);
            ghost.wrap = galley.job.wrap;
            ghost.halign = galley.job.halign;
            let ghost = spread(ui.fonts_mut(|f| f.layout_job(ghost)), |_, _| extra);
            ui.painter()
                .galley(origin + egui::vec2(0.6, 0.0), ghost, look.colour);
        }
        line_spots(&galley, origin, &line)
    });
    if quote && ui.is_rect_visible(row.response.rect) {
        let rect = row.response.rect;
        let x = rect.left() + 4.0;
        ui.painter()
            .vline(x, rect.y_range(), Stroke::new(3.0, look.accent));
    }
    row.inner
}

/// A cell of a table laid out on one line: what it shows, its bold parts
/// once more for the ghost, and where its marks, tags and links lie in
/// it.
pub(crate) struct LaidCell {
    galley: Arc<Galley>,
    ghost: Option<Arc<Galley>>,
    line: Line,
}

impl LaidCell {
    /// How much room its words take, at least a row of `look`'s font.
    pub(crate) fn size(&self, ui: &Ui, look: &Look) -> Vec2 {
        let height = ui.fonts_mut(|f| f.row_height(&look.font));
        let ghost = if self.ghost.is_some() { 0.6 } else { 0.0 };
        let size = self.galley.size();
        egui::vec2(size.x + ghost, size.y.max(height))
    }

    /// Draws it with its top left at `pos`, as a label to a screen reader
    /// while it is a cell of the source `text` in `label`, whose boxes
    /// show as `found` says, and gives where its marks, tags and links
    /// lie.
    pub(crate) fn paint(
        &self,
        ui: &mut Ui,
        pos: Pos2,
        colour: Color32,
        label: Option<(&str, &Found)>,
    ) -> Spots {
        let rect = Rect::from_min_size(pos, self.galley.size());
        if let Some((text, found)) = label {
            let response = ui.put(rect, egui::Label::new(self.galley.clone()));
            // A copy through it takes its formats along (obf-1175).
            let states = || found.states();
            let from = crate::read_text::Source {
                text,
                runs: &self.line.runs,
                boxes: &states,
            };
            crate::read_text::note(ui, response.rect, self.galley.text(), Some(from));
        } else if ui.is_rect_visible(rect) {
            ui.painter().galley(pos, self.galley.clone(), colour);
        }
        if let Some(ghost) = &self.ghost
            && ui.is_rect_visible(rect)
        {
            ui.painter()
                .galley(pos + egui::vec2(0.6, 0.0), ghost.clone(), colour);
        }
        line_spots(&self.galley, pos, &self.line)
    }
}

/// Lays out `cell` of `text`, bold while `bold`, on one line.
pub(crate) fn lay_cell(
    ui: &Ui,
    (text, cell): (&str, &Cell),
    ctx: (&Found, &Look),
    bold: bool,
) -> LaidCell {
    lay_wrapped(ui, (text, cell), ctx, bold, f32::INFINITY)
}

/// Lays out `cell` of `text`, bold while `bold`, its lines wrapped at
/// `width` (obf-1048).
fn lay_wrapped(
    ui: &Ui,
    (text, cell): (&str, &Cell),
    (found, look): (&Found, &Look),
    bold: bool,
    width: f32,
) -> LaidCell {
    let mut line = Line::default();
    let style = Style {
        bold,
        ..Style::default()
    };
    add_spans(&mut line, text, &cell.spans, style, (found, look));
    let mut job = std::mem::take(&mut line.job);
    job.wrap.max_width = width;
    let galley = ui.fonts_mut(|f| f.layout_job(job));
    let ghost = line.bold.then(|| {
        let mut ghost = std::mem::take(&mut line.ghost);
        ghost.wrap.max_width = width;
        ui.fonts_mut(|f| f.layout_job(ghost))
    });
    LaidCell {
        galley,
        ghost,
        line,
    }
}

/// Every cell of `table` laid out, row by row: the header row bold, and
/// the first column too while it holds headings.
pub(crate) fn lay_table(
    ui: &Ui,
    (text, table): (&str, &Table),
    ctx: (&Found, &Look),
) -> Vec<Vec<LaidCell>> {
    table
        .rows
        .iter()
        .enumerate()
        .map(|(r, row)| {
            row.cells
                .iter()
                .enumerate()
                .map(|(c, cell)| {
                    let bold = r == 0 || (table.heading_column && c == 0);
                    lay_cell(ui, (text, cell), ctx, bold)
                })
                .collect()
        })
        .collect()
}

/// How wide each column of `laid` is and how high each row, each with
/// `pad` around its words.
pub(crate) fn grid(
    ui: &Ui,
    laid: &[Vec<LaidCell>],
    look: &Look,
    pad: Vec2,
) -> (Vec<f32>, Vec<f32>) {
    let columns = laid.first().map_or(0, Vec::len);
    let mut widths = vec![0.0f32; columns];
    let mut heights = Vec::with_capacity(laid.len());
    for row in laid {
        let mut height = 0.0f32;
        for (c, cell) in row.iter().enumerate() {
            let size = cell.size(ui, look) + pad * 2.0;
            if let Some(width) = widths.get_mut(c) {
                *width = width.max(size.x);
            }
            height = height.max(size.y);
        }
        heights.push(height);
    }
    (widths, heights)
}

/// Where in a column `width` wide the words of a cell `size` wide begin,
/// from its left edge, as the column lines them up, `pad` in from either
/// edge.
pub(crate) fn aligned(align: Align, width: f32, size: f32, pad: f32) -> f32 {
    match align {
        Align::None | Align::Left => pad,
        Align::Center => (width - size) / 2.0,
        Align::Right => width - size - pad,
    }
}

/// How the lines of a table are drawn and its header row filled, in a
/// text drawn in `colour`.
pub(crate) fn table_tones(colour: Color32) -> (Stroke, Color32) {
    (
        Stroke::new(1.0, colour.gamma_multiply(0.35)),
        colour.gamma_multiply(0.12),
    )
}

/// The room around a cell's words in a table.
const CELL_PAD: Vec2 = egui::vec2(6.0, 3.0);

/// The widest a column is drawn while its table is wider than its room,
/// in parts of the text's size: longer words wrap (obf-1048).
const COLUMN_EMS: f32 = 20.0;

/// How high the bar under a table that moves sideways is, the room above
/// it, and the room above "Show all" (obf-1048).
const BAR: f32 = 6.0;
const BAR_GAP: f32 = 3.0;
const MORE_GAP: f32 = 4.0;

/// How large a table's ⋮ beside its top right corner is, and the room
/// before it (obf-1050).
pub(crate) const TABLE_MENU: f32 = 22.0;
const TABLE_MENU_GAP: f32 = 2.0;

/// How wide each column of a table is in `room` across, as wide as its
/// widest words with their room, `natural`, while the whole table fits;
/// else none wider than `cap`, the room left shared among the columns cut,
/// none past its words (obf-1048).
fn column_widths(natural: &[f32], room: f32, cap: f32) -> Vec<f32> {
    if natural.iter().sum::<f32>() <= room {
        return natural.to_vec();
    }
    let mut widths: Vec<f32> = natural.iter().map(|w| w.min(cap)).collect();
    let mut left = room - widths.iter().sum::<f32>();
    // Each round either uses up the room left or fills a column.
    for _ in 0..natural.len() {
        let cut = widths.iter().zip(natural).filter(|(w, n)| w < n).count();
        if left <= 0.5 || cut == 0 {
            break;
        }
        let share = left / cut as f32;
        for (width, wide) in widths.iter_mut().zip(natural) {
            if *width < *wide {
                let add = share.min(*wide - *width);
                *width += add;
                left -= add;
            }
        }
    }
    widths
}

/// Where each of `sizes` begins, one after another from 0, and where the
/// last ends.
fn running(sizes: &[f32]) -> (Vec<f32>, f32) {
    let mut at = 0.0;
    let starts = sizes
        .iter()
        .map(|size| {
            let start = at;
            at += size;
            start
        })
        .collect();
    (starts, at)
}

/// `spots` but those outside `clip`, each cut to it (obf-1048): what of a
/// table moved under its parts that stay, or past its edge, takes no
/// click.
fn spots_in(spots: Spots, clip: Rect) -> Spots {
    let cut = |rect: Rect| Some(rect.intersect(clip)).filter(Rect::is_positive);
    Spots {
        boxes: spots
            .boxes
            .into_iter()
            .filter_map(|mut spot| {
                spot.rect = cut(spot.rect)?;
                Some(spot)
            })
            .collect(),
        tags: spots
            .tags
            .into_iter()
            .filter_map(|mut spot| {
                spot.rect = cut(spot.rect)?;
                Some(spot)
            })
            .collect(),
        links: spots
            .links
            .into_iter()
            .filter_map(|mut spot| {
                spot.rects = spot.rects.into_iter().filter_map(cut).collect();
                (!spot.rects.is_empty()).then_some(spot)
            })
            .collect(),
        tables: spots.tables,
        cells: spots.cells,
        images: spots.images,
        doodles: spots
            .doodles
            .into_iter()
            .filter_map(|mut spot| {
                spot.rects = spot.rects.into_iter().filter_map(cut).collect();
                (!spot.rects.is_empty()).then_some(spot)
            })
            .collect(),
        covers: spots
            .covers
            .into_iter()
            .filter_map(|mut spot| {
                spot.rects = spot.rects.into_iter().filter_map(cut).collect();
                (!spot.rects.is_empty()).then_some(spot)
            })
            .collect(),
    }
}

/// Draws `table` of `text` as a grid at the text's own size in `room`
/// (obf-1048), and gives where its marks, tags, links and cells lie and
/// where it does. Wider than its room, its long cells wrap, no column
/// wider than [`COLUMN_EMS`]; still wider, it moves sideways inside its
/// room, by the bar under it or the wheel sideways, its first column
/// staying while it holds headings. Its header row stays in view while
/// its rows scroll under it. On a card it shows its first [`CARD_ROWS`]
/// rows under its header until "Show all" ([`table_clicks`]) unfolds the
/// rest; only the rows shown are laid out. Its ⋮ beside its top right
/// corner (obf-1050) takes the room it needs, `moves` saying whether
/// there is a block above and below it to move past. Its rows show in
/// the order its sort gives (obf-1052), the column sorted by with an
/// arrow in its heading; a card's first rows are the first of it. Where
/// its text selects, never on a card, a drag that starts on a cell picks
/// cells and Shift+click does too ([`cell_pick`], obf-1054): those
/// picked are tinted, Ctrl+C copies them, and while Shift is held its
/// links, tags and boxes take no click.
fn table_label(
    ui: &mut Ui,
    (text, table, moves): (&str, &Table, (bool, bool)),
    (found, look): (&Found, &Look),
    room: TableRoom,
) -> Spots {
    let key = table_key(room.card.unwrap_or_else(|| ui.scope_id()), table.start);
    let mut state: TableState = ui.data(|d| d.get_temp(key)).unwrap_or_default();
    // A sort goes with the view it was made in, which drew the table in
    // the frame before, and with the column it was by (obf-1052).
    let frame = ui.ctx().cumulative_frame_nr();
    if state.drawn.saturating_add(1) < frame
        || state.sort.is_some_and(|s| s.column >= table.columns())
    {
        state.sort = None;
    }
    state.drawn = frame;
    let order = row_order(ui.ctx(), (text, table), state.sort);
    let under = table.rows.len().saturating_sub(1);
    let folded = room.card.is_some() && !state.unfolded && under > CARD_ROWS;
    // The rows shown, each by its index in the table: on a card folded
    // the first of the order.
    let shown_rows: &[usize] = if folded {
        order.get(..=CARD_ROWS).unwrap_or(&order)
    } else {
        &order
    };
    let rows: Vec<_> = shown_rows
        .iter()
        .filter_map(|&r| table.rows.get(r))
        .collect();
    let column = ui.available_width().max(1.0);
    let menu = TABLE_MENU + TABLE_MENU_GAP;
    let space = (room.wide.map_or(column, |r| r.span().max(column)) - menu).max(1.0);
    let pad = CELL_PAD;
    // Each cell on one line first, for how wide its words are.
    let bold = |r: usize, c: usize| r == 0 || (table.heading_column && c == 0);
    let mut laid: Vec<Vec<LaidCell>> = rows
        .iter()
        .enumerate()
        .map(|(r, row)| {
            row.cells
                .iter()
                .enumerate()
                .map(|(c, cell)| lay_cell(ui, (text, cell), (found, look), bold(r, c)))
                .collect()
        })
        .collect();
    let columns = laid.first().map_or(0, Vec::len);
    let mut natural = vec![0.0f32; columns];
    for row in &laid {
        for (width, cell) in natural.iter_mut().zip(row) {
            *width = width.max(cell.size(ui, look).x + pad.x * 2.0);
        }
    }
    // The heading of the column the rows are sorted by holds its arrow
    // after its words.
    let arrow = sort_room(look.font.size);
    let sorted = state.sort.map(|s| s.column);
    let beside = |r: usize, c: usize| {
        if r == 0 && sorted == Some(c) {
            arrow
        } else {
            0.0
        }
    };
    if let Some(width) = sorted.and_then(|c| natural.get_mut(c)) {
        *width += arrow;
    }
    let mut widths = column_widths(&natural, space, look.font.size * COLUMN_EMS);
    // A first column of headings that stays while the rest moves takes at
    // most half the room, its words wrapped.
    if table.heading_column
        && widths.iter().sum::<f32>() > space + 0.5
        && let Some(first) = widths.first_mut()
    {
        *first = first.min(space / 2.0);
    }
    // The cells wider than their column laid out again, wrapped.
    for (r, (row, cells)) in rows.iter().zip(&mut laid).enumerate() {
        for (c, ((cell, slot), width)) in row.cells.iter().zip(cells).zip(&widths).enumerate() {
            if slot.size(ui, look).x + pad.x * 2.0 + beside(r, c) > *width + 0.5 {
                let wrap = (*width - pad.x * 2.0 - beside(r, c) - 1.0).max(1.0);
                *slot = lay_wrapped(ui, (text, cell), (found, look), bold(r, c), wrap);
            }
        }
    }
    let heights: Vec<f32> = laid
        .iter()
        .map(|row| {
            row.iter()
                .map(|cell| cell.size(ui, look).y + pad.y * 2.0)
                .fold(0.0, f32::max)
        })
        .collect();
    let (xs, wide) = running(&widths);
    let (ys, high) = running(&heights);
    let shown = wide.min(space);
    let sideways = wide > space + 0.5;
    let most = (wide - shown).max(0.0);
    state.offset = state.offset.clamp(0.0, most);
    // The text's column takes the table's height, the bar's and
    // "Show all"'s; the table itself lies across the room it has.
    let bar_room = if sideways { BAR_GAP + BAR } else { 0.0 };
    let more_height = ui.spacing().interact_size.y;
    let more_room = if folded { MORE_GAP + more_height } else { 0.0 };
    let size = egui::vec2(column, high + bar_room + more_room);
    let (taken, _) = ui.allocate_exact_size(size, Sense::hover());
    let left = match room.wide {
        Some(range) if shown + menu > column => {
            let most = (range.max - shown - menu).max(range.min);
            (taken.center().x - (shown + menu) / 2.0).clamp(range.min, most)
        }
        _ => taken.left(),
    };
    let rect = Rect::from_min_size(egui::pos2(left, taken.top()), egui::vec2(shown, high));
    let menu = Rect::from_min_size(
        egui::pos2(rect.right() + TABLE_MENU_GAP, rect.top()),
        egui::vec2(TABLE_MENU, TABLE_MENU),
    );
    // The wheel sideways, or with Shift, moves it while it is pointed at.
    if sideways && ui.rect_contains_pointer(rect) {
        let dx = ui.input(|i| i.smooth_scroll_delta.x);
        let to = (state.offset - dx).clamp(0.0, most);
        if (to - state.offset).abs() > f32::EPSILON {
            state.offset = to;
            ui.input_mut(|i| i.smooth_scroll_delta.x = 0.0);
        }
    }
    // The bar under it, its thumb as wide as the part shown; a drag on it
    // moves the cells along. Over a card, [`table_clicks`] takes it again.
    let bar = sideways.then(|| {
        let bar = Rect::from_min_size(
            egui::pos2(rect.left(), rect.bottom() + BAR_GAP),
            egui::vec2(shown, BAR),
        );
        let thumb = (shown * shown / wide.max(1.0)).clamp(BAR * 4.0, shown);
        let per_point = most / (shown - thumb).max(1.0);
        (bar, thumb, per_point)
    });
    if let Some((bar, _, per_point)) = bar {
        let drag = ui.interact(bar, key.with("bar"), Sense::drag());
        let dx = drag.drag_delta().x;
        state.offset = (state.offset + dx * per_point).clamp(0.0, most);
    }
    // The header row stays at the top of what shows while the rows scroll
    // under it, within the table.
    let clip = ui.clip_rect();
    let head = heights.first().copied().unwrap_or_default();
    let header_top = rect.top().max(clip.top()).min(rect.bottom() - head);
    let pinned = if table.heading_column && sideways {
        widths.first().copied().unwrap_or_default()
    } else {
        0.0
    };
    // The cell of the current place a find found moves into the part
    // shown, once (obf-1047).
    let current = laid.iter().enumerate().find_map(|(r, row)| {
        let c = row.iter().position(|cell| cell.line.current.is_some())?;
        Some((r, c))
    });
    if let Some((_, c)) = current
        && sideways
        && !(c == 0 && pinned > 0.0)
        && let (Some(x), Some(width)) = (xs.get(c), widths.get(c))
    {
        if *x - state.offset < pinned {
            state.offset = (*x - pinned).clamp(0.0, most);
        } else if *x + *width - state.offset > shown {
            state.offset = (*x + *width - shown).clamp(0.0, most);
        }
    }
    let split = (rect.left() + pinned, header_top + head);
    // Its cells picked (obf-1054), by their row as shown.
    let picks = ui.style().interaction.selectable_labels && room.card.is_none() && !room.edits;
    let pick_id = key.with("cells");
    let offset = state.offset;
    let cell_at = |pos: Pos2| -> Option<(usize, usize)> {
        if !rect.contains(pos) {
            return None;
        }
        let r = if pos.y < split.1 {
            0
        } else {
            (1..laid.len()).find(|&r| {
                let y = rect.top() + ys.get(r).copied().unwrap_or(high);
                (y..y + heights.get(r).copied().unwrap_or_default()).contains(&pos.y)
            })?
        };
        let c = if pinned > 0.0 && pos.x < split.0 {
            0
        } else {
            (0..columns).find(|&c| {
                let x = rect.left() + xs.get(c).copied().unwrap_or(wide) - offset;
                (x..x + widths.get(c).copied().unwrap_or_default()).contains(&pos.x)
            })?
        };
        Some((r, c))
    };
    let cell_words = |(r, c): (usize, usize)| {
        shown_rows
            .get(r)
            .and_then(|&r| table.rows.get(r))
            .and_then(|row| row.cells.get(c))
            .map(|cell| text_boxes::strip(&cell.visible()))
            .unwrap_or_default()
    };
    let picked = if picks {
        let bounds = rect.intersect(clip);
        let size = (laid.len(), columns);
        let (picked, copies) =
            cell_pick::read_table(ui, (key, pick_id), (bounds, size), cell_at, cell_words);
        if let Some(cells) = picked.filter(|_| copies) {
            let rows: Vec<usize> = shown_rows
                .get(cells.top..=cells.bottom)
                .unwrap_or_default()
                .to_vec();
            let states: BTreeMap<String, BoxState> = found
                .boxes
                .iter()
                .map(|(b, state, _)| (b.id.clone(), *state))
                .collect();
            let columns = (cells.left, cells.right);
            if let Some(copy) = cell_pick::copy(text, table.start, (&rows, columns), &states) {
                cell_pick::put_copy(ui.ctx(), copy);
            }
        }
        picked
    } else {
        None
    };
    let tint = ui.visuals().selection.bg_fill;
    // Four parts, each clipped to its own: the body, the first column, the
    // header row and the corner of the two, the cells' labels in parts of
    // their own, which move nothing after the table.
    let mut parts: Vec<(Rect, Ui)> = [(false, false), (false, true), (true, false), (true, true)]
        .into_iter()
        .map(|(header, first)| {
            let x = if first {
                egui::Rangef::new(rect.left(), split.0)
            } else {
                egui::Rangef::new(split.0, rect.right())
            };
            let y = if header {
                egui::Rangef::new(header_top, split.1)
            } else {
                egui::Rangef::new(split.1, rect.bottom())
            };
            let part = Rect::from_x_y_ranges(x, y).intersect(clip);
            let mut cells = ui.new_child(egui::UiBuilder::new().max_rect(rect).id_salt((
                "table",
                table.start,
                header,
                first,
            )));
            cells.set_clip_rect(part);
            (part, cells)
        })
        .collect();
    let (stroke, fill) = table_tones(look.colour);
    let mut spots = Spots::default();
    let mut heads = Vec::new();
    for (r, row) in laid.iter().enumerate() {
        let height = heights.get(r).copied().unwrap_or_default();
        let y = if r == 0 {
            header_top
        } else {
            rect.top() + ys.get(r).copied().unwrap_or(high)
        };
        for (c, cell) in row.iter().enumerate() {
            let first = c == 0 && pinned > 0.0;
            let width = widths.get(c).copied().unwrap_or_default();
            let x = if first {
                rect.left()
            } else {
                rect.left() + xs.get(c).copied().unwrap_or(wide) - state.offset
            };
            let Some((part, cells)) = parts.get_mut(
                usize::from(r == 0)
                    .saturating_mul(2)
                    .saturating_add(usize::from(first)),
            ) else {
                continue;
            };
            let part = *part;
            let at = Rect::from_min_size(egui::pos2(x, y), egui::vec2(width, height));
            let seen = at.intersect(part);
            let painter = ui.painter().with_clip_rect(part);
            if r == 0 && seen.is_positive() {
                painter.rect_filled(at, 0.0, fill);
            }
            if seen.is_positive() && picked.is_some_and(|p| p.holds((r, c))) {
                painter.rect_filled(at, 0.0, tint);
            }
            let align = table.aligns.get(c).copied().unwrap_or(Align::None);
            let words = cell.size(ui, look);
            let inset = aligned(align, width - beside(r, c), words.x, pad.x);
            let pos = egui::pos2(x + inset, y + pad.y);
            let from = Some((text, found));
            spots.extend(spots_in(cell.paint(cells, pos, look.colour, from), part));
            if let Some(sort) = state.sort.filter(|s| r == 0 && s.column == c) {
                let arrow = (sort.descending, look.font.size, pad);
                paint_sort_arrow(cells, at, arrow, look.colour);
            }
            let index = shown_rows.get(r).copied().unwrap_or(r);
            if current == Some((r, c))
                && let Some(found) = &look.found
            {
                find_marks::reveal(ui, &found.marks, at);
            }
            if seen.is_positive() {
                spots.cells.push(CellSpot {
                    at: table.start,
                    cell: (index, c),
                    rect: seen,
                });
                if let Some(head) = table.rows.first().and_then(|h| h.cells.get(c))
                    && r == 0
                {
                    let words = text_boxes::strip(&head.visible());
                    heads.push((c, seen, words));
                }
                painter.rect_stroke(at, 0.0, stroke, egui::StrokeKind::Inside);
            }
        }
    }
    // Over the cells' words: a drag on them picks cells, not words. With
    // Shift held, or cells picked, a click on its links, tags and boxes
    // is the pick's too.
    if picks && !crate::read_text::selecting_all(ui.ctx()) {
        ui.interact(rect, pick_id, Sense::drag());
        if picked.is_some() || ui.input(|i| i.modifiers.shift) {
            let outside = |r: &Rect| !rect.intersects(*r);
            spots.boxes.retain(|s| outside(&s.rect));
            spots.tags.retain(|s| outside(&s.rect));
            spots.links.retain(|s| s.rects.iter().all(outside));
        }
    }
    if let Some((bar, thumb, _)) = bar
        && ui.is_rect_visible(bar)
    {
        let painter = ui.painter();
        painter.rect_filled(bar, BAR / 2.0, look.colour.gamma_multiply(0.12));
        let along = if most > 0.0 {
            state.offset / most * (shown - thumb)
        } else {
            0.0
        };
        let knob = Rect::from_min_size(
            egui::pos2(bar.left() + along, bar.top()),
            egui::vec2(thumb, BAR),
        );
        painter.rect_filled(knob, BAR / 2.0, look.colour.gamma_multiply(0.45));
    }
    // A row asked for, as by a search hit in it, comes into view once.
    if let Some(row) = state.reveal.take()
        && let Some(row) = shown_rows.iter().position(|&r| r == row)
        && let (Some(y), Some(height)) = (ys.get(row), heights.get(row))
    {
        let target = Rect::from_min_size(
            egui::pos2(rect.left(), rect.top() + y),
            egui::vec2(shown, *height),
        );
        ui.scroll_to_rect_animation(
            target,
            Some(egui::Align::Center),
            egui::style::ScrollAnimation::none(),
        );
    }
    ui.data_mut(|d| d.insert_temp(key, state));
    let more = folded.then(|| {
        let top = rect.bottom() + bar_room + MORE_GAP;
        let at = Rect::from_min_size(
            egui::pos2(taken.left(), top),
            egui::vec2(column, more_height),
        );
        (at, under)
    });
    spots.tables.push(TableSpot {
        at: table.start,
        rect,
        key,
        more,
        bar: bar.map(|(bar, _, per_point)| (bar, per_point, most)),
        menu,
        moves,
        heads,
        sort: state.sort,
        picks,
    });
    spots
}

/// Takes the tables `spots` of the text `of`, by id, as buttons over
/// what was drawn of them, read as "Open the table". Gives where the
/// table clicked begins in the text, and what was done to it. Taken
/// before the marks, tags and links in them, those keep their clicks.
/// Over the table's own click and whatever else lies over it, as a card
/// does, the bar under a table moves it sideways, "Show all" unfolds a
/// table folded on a card (obf-1048), and its ⋮ (obf-1050) offers Copy
/// and, where the text is edited (`edits`), Move up, Move down and
/// Delete table. Where the text is only read, a click on a cell of a
/// table's header row sorts its rows shown by that column (obf-1052):
/// ascending, then descending, then as written. On a table whose cells a
/// drag picks (obf-1054), Shift+click picks, and a click while cells are
/// picked only ends that.
pub fn table_clicks(
    ui: &mut Ui,
    t: &L10n,
    of: Id,
    spots: &[TableSpot],
    edits: bool,
) -> Option<(usize, TableAct)> {
    let mut picked = None;
    for spot in spots {
        // A click the cells picked take, which does nothing else.
        let picking = |ui: &Ui| {
            spot.picks
                && (ui.input(|i| i.modifiers.shift) || cell_pick::end_read(ui.ctx(), spot.key))
        };
        let resp = ui.interact(spot.rect, of.with(("table", spot.at)), Sense::click());
        resp.widget_info(|| WidgetInfo::labeled(Role::Button, true, t.table_open()));
        if resp
            .on_hover_cursor(egui::CursorIcon::PointingHand)
            .on_hover_text(t.table_open())
            .clicked()
            && !picking(ui)
        {
            picked = Some((spot.at, TableAct::Open));
        }
        // Where it is only read, a click on a cell of its header row
        // sorts the rows shown by its column (obf-1052), over the
        // table's click; in the editor it edits the cell.
        for (c, rect, words) in spot.heads.iter().filter(|_| !edits) {
            let id = of.with(("table sort", spot.at, *c));
            let resp = ui.interact(*rect, id, Sense::click());
            let now = spot.sort.filter(|s| s.column == *c).map(|s| s.descending);
            resp.widget_info(|| sort_info(t, words, now));
            if resp
                .on_hover_cursor(egui::CursorIcon::PointingHand)
                .on_hover_text(t.table_sort())
                .clicked()
                && !picking(ui)
            {
                ui.data_mut(|d| {
                    let state: &mut TableState = d.get_temp_mut_or_default(spot.key);
                    state.sort = next_sort(state.sort, *c);
                });
                ui.ctx().request_repaint();
            }
        }
        let (up, down) = spot.moves;
        let menu = (of.with(("table menu", spot.at)), spot.menu);
        if let (_, Some(act)) = table_menu(ui, t, menu, (edits, up, down)) {
            picked = Some((spot.at, act));
        }
        if let Some((bar, per_point, most)) = spot.bar {
            let drag = ui.interact(bar, of.with(("table bar", spot.at)), Sense::drag());
            let dx = drag.drag_delta().x;
            if dx != 0.0 {
                ui.data_mut(|d| {
                    let state: &mut TableState = d.get_temp_mut_or_default(spot.key);
                    state.offset = (state.offset + dx * per_point).clamp(0.0, most);
                });
                ui.ctx().request_repaint();
            }
        }
        if let Some((rect, count)) = spot.more {
            let builder = egui::UiBuilder::new()
                .max_rect(rect)
                .layout(egui::Layout::left_to_right(egui::Align::Center));
            let said = t.table_show_all(count as i64);
            let shown = ui.scope_builder(builder, |ui| {
                let text = ui.visuals().text_color();
                crate::alt_keys::button(ui, icons::EXPAND_MORE, said, text).clicked()
            });
            if shown.inner {
                ui.data_mut(|d| {
                    let state: &mut TableState = d.get_temp_mut_or_default(spot.key);
                    state.unfolded = true;
                });
                ui.ctx().request_repaint();
            }
        }
    }
    picked
}

/// A table's ⋮ (obf-1050) as `id` at `rect`, weak until pointed at, and
/// its menu, opened by a click: Copy, and with `edits` Move up while
/// `up`, Move down while `down`, and Delete table. Gives the ⋮ and what
/// was picked.
pub(crate) fn table_menu(
    ui: &mut Ui,
    t: &L10n,
    (id, rect): (Id, Rect),
    (edits, up, down): (bool, bool, bool),
) -> (egui::Response, Option<TableAct>) {
    let resp = ui.interact(rect, id, Sense::click());
    let label = t.desk_table_more();
    resp.widget_info(|| WidgetInfo::labeled(Role::Button, true, label));
    if ui.is_rect_visible(rect) {
        if resp.hovered() {
            let fill = ui.visuals().widgets.hovered.weak_bg_fill;
            ui.painter().rect_filled(rect, 6.0, fill);
        }
        let weak = ui.visuals().weak_text_color();
        icons::paint(ui.painter(), rect.shrink(2.0), icons::MORE_VERT, weak);
    }
    let resp = resp
        .on_hover_cursor(egui::CursorIcon::PointingHand)
        .on_hover_text(label);
    let mut picked = None;
    Popup::menu(&resp).show(|ui| {
        let text = ui.visuals().text_color();
        let mut entries = vec![(TableAct::Copy, (icons::COPY, t.table_copy()), true)];
        if edits {
            entries.extend([
                (TableAct::Up, (icons::ARROW_UP, t.table_up()), up),
                (TableAct::Down, (icons::ARROW_DOWN, t.table_down()), down),
                (TableAct::Delete, (icons::TRASH, t.table_delete()), true),
            ]);
        }
        for (act, (icon, words), enabled) in entries {
            let colour = if act == TableAct::Delete {
                ui.visuals().error_fg_color
            } else {
                text
            };
            let entry = egui::Button::new(RichText::new(words).color(colour));
            if crate::alt_keys::add_enabled(ui, enabled, entry, icon, words, colour).clicked() {
                picked = Some(act);
                ui.close();
            }
        }
    });
    (resp, picked)
}

/// Where the boxes, tags and links of `line`, laid out in `galley` at
/// `origin`, lie on the screen.
/// Brings the current place a find found in `line`, laid out in `galley`
/// at `origin`, into view while it is to (obf-1047).
fn reveal_line(ui: &Ui, (galley, origin): (&Galley, Pos2), line: &Line, found: Option<&TextFound>) {
    let (Some(chars), Some(found)) = (line.current, found) else {
        return;
    };
    let rect = row_rects(galley, chars)
        .into_iter()
        .reduce(|a, b| a.union(b));
    if let Some(rect) = rect {
        find_marks::reveal(ui, &found.marks, rect.translate(origin.to_vec2()));
    }
}

fn line_spots(galley: &Galley, origin: Pos2, line: &Line) -> Spots {
    let at =
        |chars: (usize, usize)| place_chars(galley, chars).map(|r| r.translate(origin.to_vec2()));
    Spots {
        boxes: line
            .boxes
            .iter()
            .filter_map(|(id, state, chars)| {
                Some(BoxSpot {
                    id: id.clone(),
                    state: *state,
                    rect: at(*chars)?,
                })
            })
            .collect(),
        tags: line
            .tags
            .iter()
            .filter_map(|(start, written, chars)| {
                Some(TagSpot {
                    start: *start,
                    written: written.clone(),
                    rect: at(*chars)?,
                })
            })
            .collect(),
        links: line
            .links
            .iter()
            .filter_map(|(start, url, chars)| {
                let rects: Vec<Rect> = row_rects(galley, *chars)
                    .into_iter()
                    .map(|r| r.translate(origin.to_vec2()))
                    .collect();
                if rects.is_empty() {
                    return None;
                }
                let label = galley
                    .job
                    .text
                    .chars()
                    .skip(chars.0)
                    .take(chars.1.saturating_sub(chars.0))
                    .collect();
                Some(LinkSpot {
                    start: *start,
                    url: url.clone(),
                    label,
                    rects,
                })
            })
            .collect(),
        tables: Vec::new(),
        cells: Vec::new(),
        images: Vec::new(),
        doodles: line
            .doodles
            .iter()
            .filter_map(|&(start, chars)| {
                let rects: Vec<Rect> = row_rects(galley, chars)
                    .into_iter()
                    .map(|r| r.translate(origin.to_vec2()))
                    .collect();
                (!rects.is_empty()).then_some(DoodleSpot { start, rects })
            })
            .collect(),
        covers: line
            .covers
            .iter()
            .filter_map(|&(key, start, open, chars)| {
                let rects: Vec<Rect> = row_rects(galley, chars)
                    .into_iter()
                    .map(|r| r.translate(origin.to_vec2()))
                    .collect();
                (!rects.is_empty()).then_some(CoverSpot {
                    key,
                    start,
                    open,
                    rects,
                })
            })
            .collect(),
    }
}

/// Where the characters `start..end` of `galley` lie, a rectangle on each
/// row they are on.
pub(crate) fn row_rects(galley: &Galley, (start, end): (usize, usize)) -> Vec<Rect> {
    let mut out = Vec::new();
    let mut at = 0;
    for row in &galley.rows {
        let count = row.char_count_excluding_newline().0;
        let (a, b) = (start.max(at), end.min(at.saturating_add(count)));
        if a < b {
            let left = row.pos.x + row.x_offset(CharIndex(a.saturating_sub(at)));
            let right = row.pos.x + row.x_offset(CharIndex(b.saturating_sub(at)));
            out.push(Rect::from_min_max(
                egui::pos2(left, row.min_y()),
                egui::pos2(right.max(left + 4.0), row.max_y()),
            ));
        }
        at = at.saturating_add(row.char_count_including_newline().0);
    }
    out
}

/// Where a clicked app link waits for the window to follow it (#261).
fn app_link_id() -> Id {
    Id::unique("app link clicked")
}

/// The app link clicked this frame, which the window follows once;
/// `None` when there is none.
pub fn take_app_link(ctx: &egui::Context) -> Option<AppLink> {
    ctx.data_mut(|d| d.remove_temp::<Option<AppLink>>(app_link_id()))
        .flatten()
}

/// Hands the app link `link` to the window, as a click on one in a text
/// does: [`take_app_link`] gives it once.
pub fn hand_app_link(ctx: &egui::Context, link: AppLink) {
    ctx.data_mut(|d| d.insert_temp(app_link_id(), Some(link)));
}

/// Takes the links `spots` of the text `of`, by id, as links over what
/// was drawn under them; a click opens a web or e-mail address in the
/// system's browser or mail program, and hands an app link (ADR 0046) to
/// the window ([`take_app_link`]): these texts are drawn in many places
/// that know nothing of the window. Only what `markdown::may_open`
/// allows is ever among them.
pub fn link_clicks(ui: &mut Ui, of: Id, spots: &[LinkSpot]) {
    for spot in spots {
        for (i, rect) in spot.rects.iter().enumerate() {
            let resp = ui.interact(*rect, of.with(("link", spot.start, i)), Sense::click());
            resp.widget_info(|| WidgetInfo::labeled(Role::Link, true, &spot.label));
            if resp
                .on_hover_cursor(egui::CursorIcon::PointingHand)
                .on_hover_text(&spot.url)
                .clicked()
                && markdown::may_open(&spot.url)
            {
                match app_link::parse(&spot.url) {
                    Some(link) => hand_app_link(ui.ctx(), link),
                    None => ui.ctx().open_url(egui::OpenUrl::new_tab(&spot.url)),
                }
            }
        }
    }
}

/// Takes the covered text `spots` of the text `of` (obf-1190) as buttons
/// over what was drawn under them: a click uncovers it where it is drawn,
/// and a click on its words covers it again. A screen reader hears that,
/// never its words.
pub fn cover_clicks(ui: &mut Ui, t: &L10n, of: Id, spots: &[CoverSpot]) {
    for spot in spots {
        let said = match spot.open {
            true => t.desk_covered_shown(),
            false => t.desk_covered_text(),
        };
        for (i, rect) in spot.rects.iter().enumerate() {
            let resp = ui.interact(*rect, of.with(("covered", spot.start, i)), Sense::click());
            resp.widget_info(|| WidgetInfo::labeled(Role::Button, true, said));
            if resp
                .on_hover_cursor(egui::CursorIcon::PointingHand)
                .on_hover_text(said)
                .clicked()
            {
                covered::toggle(ui.ctx(), spot.key, spot.start);
            }
        }
    }
}

/// What a byte of a formatted text's source is in its edit field: the
/// low two bits 0 words, 1 a mark, 2 a tag, 3 code; for words, the bit
/// [`UNDERLINED`], a text colour by its place in [`Colour::ALL`] plus one
/// at [`COLOUR_AT`], and a font size by its place in [`Size::ALL`] plus
/// one at [`SIZE_AT`] (obf-1181); for words, marks and tags, a highlight
/// by its place in [`Highlight::ALL`] plus one at [`HIGHLIGHT_AT`]
/// (obf-1182); for words, marks and tags, whether they lie in covered
/// text drawn covered, [`COVERED`] (obf-1190).
const KIND: u16 = 0b11;
const UNDERLINED: u16 = 0b100;
const COLOUR_AT: u16 = 3;
const SIZE_AT: u16 = 6;
const HIGHLIGHT_AT: u16 = 8;
const COVERED: u16 = 1 << 11;
/// The bits of a highlight, and of the rest but the kind, which only
/// words take.
const HIGHLIGHT_BITS: u16 = 0b111 << HIGHLIGHT_AT;
const WORD_BITS: u16 = !KIND & !HIGHLIGHT_BITS;

/// The source `text` of a formatted text laid out for its edit field in
/// `font` and `colour`: every character where it is, its marks in `dim`
/// and its tags in `accent`, unwrapped. A table's pipes, its delimiter
/// row and the line marking its first column as headings are marks; so
/// are a code block's fences, its lines in the fixed-width font on the
/// background `code`. Underlined words are underlined, and words in a
/// text colour or a font size show it, the colour in the dark look's
/// shade while `dark`, as they read (obf-1181). A highlight's ground lies
/// behind its words and the marks and tags among them, its own `==` and
/// colour bare (obf-1182). The words of covered text, and the marks and
/// tags among them, are drawn invisibly on the covered ground, every
/// character still there, its own `||` bare (obf-1190). Gives with it
/// what each line is, for [`source_spread`].
pub fn source_job(
    text: &str,
    font: FontId,
    colours: (Color32, Color32, Color32, Color32),
    dark: bool,
) -> (LayoutJob, Vec<SourceLine>) {
    source_job_at(text, font, colours, dark, None)
}

/// As [`source_job`], the words of the covered text the selection
/// `cursor` of the field lies in shown as they are (obf-1190): while the
/// field has the keyboard ([`covered::field_cursor`]).
pub fn source_job_at(
    text: &str,
    font: FontId,
    (colour, accent, dim, code): (Color32, Color32, Color32, Color32),
    dark: bool,
    cursor: Option<(usize, usize)>,
) -> (LayoutJob, Vec<SourceLine>) {
    // What each byte is, as [`KIND`] and the bits after it tell.
    let mut kind = vec![0u16; text.len()];
    let mut mark = |a: usize, b: usize, k: u16| {
        for slot in kind.get_mut(a..b).unwrap_or_default() {
            *slot = k;
        }
    };
    // The marks of the parts, and the underline, the colour, the size and
    // the highlight of their words, the outer before the inner.
    // The words of covered text, by where they lie, too.
    type Styled = (usize, usize, u16, u16);
    fn marks_of(
        spans: &[Span],
        out: &mut Vec<(usize, usize)>,
        styles: &mut Vec<Styled>,
        covers: &mut Vec<(usize, usize)>,
    ) {
        for s in spans {
            if s.kind == SpanKind::Covered {
                covers.push((s.content_start, s.content_end));
            }
            match s.kind {
                SpanKind::Text => out.push((s.start, s.content_start)),
                SpanKind::Code
                | SpanKind::Bold
                | SpanKind::Italic
                | SpanKind::Strike
                | SpanKind::Underline
                | SpanKind::Styled
                | SpanKind::Highlight
                | SpanKind::Doodle
                | SpanKind::Covered => {
                    out.push((s.start, s.content_start));
                    out.push((s.content_end, s.end));
                }
                SpanKind::Link => {
                    out.push((s.start, s.content_start));
                    out.push((s.content_end, s.end));
                }
            }
            let (mut keep, mut set) = (!0u16, 0u16);
            if s.kind == SpanKind::Underline {
                set |= UNDERLINED;
            }
            if let Some(i) = s
                .colour
                .and_then(|c| Colour::ALL.iter().position(|&x| x == c))
            {
                keep &= !(0b111 << COLOUR_AT);
                set |= (i as u16).saturating_add(1) << COLOUR_AT;
            }
            if let Some(i) = s.size.and_then(|z| Size::ALL.iter().position(|&x| x == z)) {
                keep &= !(0b11 << SIZE_AT);
                set |= (i as u16).saturating_add(1) << SIZE_AT;
            }
            if let Some(i) = s
                .highlight
                .and_then(|h| Highlight::ALL.iter().position(|&x| x == h))
            {
                keep &= !HIGHLIGHT_BITS;
                set |= (i as u16).saturating_add(1) << HIGHLIGHT_AT;
            }
            if set != 0 {
                styles.push((s.content_start, s.content_end, keep, set));
            }
            marks_of(&s.children, out, styles, covers);
        }
    }
    // A line's mark, or a table's line whole; then its cells' words
    // again; then the marks of its words.
    let (mut lines, mut cells, mut inline) = (Vec::new(), Vec::new(), Vec::new());
    let mut code_lines = Vec::new();
    let mut styles = Vec::new();
    let mut covers = Vec::new();
    let mut kinds = Vec::new();
    // Shared with the other reads of the same text in the frame, and with
    // the frame before while nothing was typed (obf-1179).
    for block in markdown::parsed(text).iter() {
        kinds.push(match (&block.code, &block.table) {
            (Some(_), _) => SourceLine::Code,
            (None, Some(table)) => SourceLine::Table {
                first: block.line == table.first_line,
            },
            _ if block.image.is_some() => SourceLine::Image { below: 0.0 },
            _ if text
                .get(block.start..block.end)
                .is_some_and(|l| l.trim().is_empty()) =>
            {
                SourceLine::Blank
            }
            _ => SourceLine::Words(block.kind),
        });
        if let Some(c) = &block.code {
            if c.is_fence(block.line) {
                lines.push((block.start, block.end));
            } else {
                code_lines.push((block.start, block.end));
            }
            continue;
        }
        match (&block.table, block.row) {
            (Some(table), row) => {
                lines.push((block.start, block.end));
                let row = row.and_then(|r| table.rows.get(r));
                cells.extend(
                    row.iter()
                        .flat_map(|r| r.cells.iter().map(|c| (c.start, c.end))),
                );
            }
            // An image's line is its marks around its words (obf-1183).
            (None, _) => match &block.image {
                Some(image) => {
                    lines.push((block.start, image.alt_start));
                    lines.push((image.alt_end, block.end));
                }
                None => lines.push((block.start, block.content_start)),
            },
        }
        marks_of(&block.spans, &mut inline, &mut styles, &mut covers);
    }
    for (a, b) in lines {
        mark(a, b, 1);
    }
    for (a, b) in cells {
        mark(a, b, 0);
    }
    for (a, b) in inline {
        mark(a, b, 1);
    }
    for (a, b) in code_lines {
        mark(a, b, 3);
    }
    for tag in markdown::tags(text) {
        mark(tag.start, tag.end, 2);
    }
    // Only words take them, but a highlight, which marks and tags among
    // its words take too: the inner part's after the outer's.
    for (a, b, keep, set) in styles {
        for slot in kind.get_mut(a..b).unwrap_or_default() {
            match *slot & KIND {
                0 => *slot = (*slot & keep) | set,
                1 | 2 => *slot = (*slot & (keep | WORD_BITS)) | (set & HIGHLIGHT_BITS),
                _ => {}
            }
        }
    }
    // Covered, but where the cursor is in it; never a code block's line.
    for (a, b) in covers {
        if covered::holds((a, b), cursor) {
            continue;
        }
        for slot in kind.get_mut(a..b).unwrap_or_default() {
            if *slot & KIND != 3 {
                *slot |= COVERED;
            }
        }
    }
    // The ground of the highlight a byte lies in, if any.
    let ground = |k: u16| {
        usize::from((k >> HIGHLIGHT_AT) & 0b111)
            .checked_sub(1)
            .and_then(|i| Highlight::ALL.get(i))
            .map(|&h| theme::highlight_ground(dark, h))
    };
    let grounded = |mut format: TextFormat, k: u16| {
        if let Some(ground) = ground(k) {
            format.background = ground;
            format.expand_bg = 1.0;
        }
        format
    };
    let shown = |k: u16| match k & KIND {
        1 => grounded(TextFormat::simple(font.clone(), dim), k),
        2 => grounded(TextFormat::simple(font.clone(), accent), k),
        3 => {
            let mut format = TextFormat::simple(FontId::monospace(font.size * CODE_SCALE), colour);
            format.background = code;
            format
        }
        _ => {
            let shade = usize::from((k >> COLOUR_AT) & 0b111)
                .checked_sub(1)
                .and_then(|i| Colour::ALL.get(i))
                .map_or(colour, |&c| theme::text_colour(dark, c));
            let mut sized = font.clone();
            if let Some(size) = usize::from((k >> SIZE_AT) & 0b11)
                .checked_sub(1)
                .and_then(|i| Size::ALL.get(i))
            {
                sized.size *= size.scale() as f32;
            }
            let mut format = TextFormat::simple(sized, shade);
            if k & UNDERLINED != 0 {
                format.underline = Stroke::new(1.0, shade);
            }
            grounded(format, k)
        }
    };
    // Covered: on its ground, nothing of it drawn but that.
    let format = |k: u16| match k & COVERED {
        0 => shown(k),
        _ => covered::hidden(&shown(k), dark),
    };
    let mut job = LayoutJob::default();
    let mut run = 0;
    let mut run_kind = kind.first().copied().unwrap_or(0);
    for (i, _) in text.char_indices() {
        let k = kind.get(i).copied().unwrap_or(0);
        if k != run_kind {
            job.append(text.get(run..i).unwrap_or_default(), 0.0, format(run_kind));
            run = i;
            run_kind = k;
        }
    }
    job.append(text.get(run..).unwrap_or_default(), 0.0, format(run_kind));
    (job, kinds)
}

/// What a line of a formatted text's source is, for the room before it
/// in its edit field.
#[derive(Debug, Clone, Copy, PartialEq)]
pub enum SourceLine {
    /// Words of this kind.
    Words(BlockKind),
    /// Nothing but spaces.
    Blank,
    /// A line of a code block, its fences too.
    Code,
    /// A line of a table, its first one or another.
    Table { first: bool },
    /// An image's line (obf-1183), with the room its picture takes under
    /// it, which the field sets ([`crate::text_images::make_room`]).
    Image { below: f32 },
}

/// `galley`, laid out from a formatted text's source whose lines are
/// `lines`, its rows as far apart as the text reads (#327): `extra`
/// more than its font's rows, and before a line the room [`line_gap`]
/// gives in parts of `size`. A blank line only has the line height;
/// a code block's rows lie together on their background, and so do the
/// rows of a table, of which only the first has room before it, so a
/// grid drawn over them keeps its place. Under an image's line lies the
/// room its picture takes (obf-1183), also at the text's end.
pub fn source_spread(
    galley: Arc<Galley>,
    lines: &[SourceLine],
    size: f32,
    extra: f32,
) -> Arc<Galley> {
    let kind = |line: SourceLine| match line {
        SourceLine::Words(kind) => kind,
        SourceLine::Code => BlockKind::Code,
        SourceLine::Image { .. } => BlockKind::Image,
        SourceLine::Table { .. } | SourceLine::Blank => BlockKind::Table,
    };
    let below = |line: SourceLine| match line {
        SourceLine::Image { below } => below,
        _ => 0.0,
    };
    let mut galley = spread(galley, |line, first| {
        let at = lines.get(line).copied().unwrap_or(SourceLine::Blank);
        if !first {
            return match at {
                SourceLine::Code | SourceLine::Table { .. } => 0.0,
                _ => extra,
            };
        }
        let prev = line
            .checked_sub(1)
            .and_then(|l| lines.get(l))
            .copied()
            .unwrap_or(SourceLine::Blank);
        let room = match (prev, at) {
            (SourceLine::Code, SourceLine::Code)
            | (SourceLine::Table { .. }, SourceLine::Table { first: false }) => 0.0,
            (SourceLine::Blank, _) | (_, SourceLine::Blank) => extra,
            (prev, at) => extra + line_gap(kind(prev), kind(at)) * size,
        };
        room + below(prev)
    });
    // An image on the text's last line has its room after it.
    let last = lines.last().copied().map_or(0.0, below);
    if last > 0.0 {
        let laid = Arc::make_mut(&mut galley);
        laid.rect.max.y += last;
        laid.mesh_bounds.max.y += last;
    }
    galley
}

/// Where the bytes `start..end` of `text`, laid out in `galley` from its
/// bytes `from..`, lie in it; none while a cut-off galley does not show
/// them.
fn place(galley: &Galley, text: &str, from: usize, (start, end): (usize, usize)) -> Option<Rect> {
    let start_at = text.get(from..start)?.chars().count();
    let end_at = start_at.saturating_add(text.get(start..end)?.chars().count());
    place_chars(galley, (start_at, end_at))
}

/// Where the characters `start_at..end_at` of `galley` lie in it, on the
/// row the first is on; none while a cut-off galley does not show them.
fn place_chars(galley: &Galley, (start_at, end_at): (usize, usize)) -> Option<Rect> {
    // What a cut-off galley still shows of it, in characters.
    let shown = galley.end().index.0;
    if end_at > shown || (galley.elided && end_at >= shown) {
        return None;
    }
    let at = |index: usize| {
        galley.pos_from_cursor(CCursor {
            index: CharIndex(index),
            prefer_next_row: true,
        })
    };
    Some(span_rect(galley, at(start_at), at(end_at)))
}

/// Where the characters from the cursor at `a` to the one at `b` lie in
/// `galley`, on the row `a` is on.
fn span_rect(galley: &Galley, a: Rect, b: Rect) -> Rect {
    if b.min.y > a.min.y {
        // Broken over two rows: the part on the first.
        return Rect::from_min_max(
            a.min,
            egui::pos2(galley.rect.max.x.max(a.min.x + 4.0), a.max.y),
        );
    }
    Rect::from_min_max(a.min, egui::pos2(b.max.x.max(a.min.x + 4.0), a.max.y))
}

/// [`place_chars`] of each of `ranges`, in characters, in the order of
/// the text and apart: found in one walk down the rows of `galley`, not
/// one walk for each (obf-1179), as a text of 500,000 characters has
/// thousands of rows and may have hundreds of boxes.
fn places_chars(galley: &Galley, ranges: &[(usize, usize)]) -> Vec<Option<Rect>> {
    let shown = galley.end().index.0;
    let ends: Vec<usize> = ranges.iter().flat_map(|&(a, b)| [a, b]).collect();
    let at = cursor_places(galley, &ends);
    ranges
        .iter()
        .enumerate()
        .map(|(i, &(_, end_at))| {
            if end_at > shown || (galley.elided && end_at >= shown) {
                return None;
            }
            let a = at.get(i.saturating_mul(2)).copied()?;
            let b = at.get(i.saturating_mul(2).saturating_add(1)).copied()?;
            Some(span_rect(galley, a, b))
        })
        .collect()
}

/// Where a cursor before each character of `at`, counted in the order of
/// the text, lies in `galley`, as [`Galley::pos_from_cursor`] puts one
/// that prefers the next row: in one walk down its rows.
pub(crate) fn cursor_places(galley: &Galley, at: &[usize]) -> Vec<Rect> {
    use egui::epaint::text::cursor::LayoutCursor;
    let mut rows = galley.rows.iter().enumerate().peekable();
    // The characters of the rows passed.
    let mut before = 0;
    at.iter()
        .map(|&index| {
            while let Some(&(nr, row)) = rows.peek() {
                let count = row.char_count_excluding_newline().0;
                let within = before <= index && index <= before.saturating_add(count);
                // At the end of a row broken by wrapping, it goes on to
                // the next row.
                if within && (row.ends_with_newline || index.saturating_sub(before) < count) {
                    let column = CharIndex(index.saturating_sub(before));
                    return galley.pos_from_layout_cursor(&LayoutCursor { row: nr, column });
                }
                before = before.saturating_add(row.char_count_including_newline().0);
                rows.next();
            }
            // Past every row: at the end of the last, as egui clamps it.
            let last = galley.rows.len().saturating_sub(1);
            let column = galley
                .rows
                .last()
                .map_or(CharIndex(0), |row| row.char_count_including_newline());
            galley.pos_from_layout_cursor(&LayoutCursor { row: last, column })
        })
        .collect()
}

/// Where the tags of `text` lie in `galley`, laid out at `origin` from
/// its bytes `shown`.
pub fn tag_spots(
    galley: &Arc<Galley>,
    origin: egui::Pos2,
    text: &str,
    (from, to): (usize, usize),
) -> Vec<TagSpot> {
    markdown::plain_tags(text)
        .into_iter()
        .filter(|tag| tag.start >= from && tag.end <= to)
        .filter_map(|tag| {
            let rect = place(galley, text, from, (tag.start, tag.end))?;
            Some(TagSpot {
                start: tag.start,
                written: text.get(tag.start..tag.end)?.to_string(),
                rect: rect.translate(origin.to_vec2()),
            })
        })
        .collect()
}

/// Takes the tags `spots` of the text `of`, by id, as links over what was
/// drawn under them, each read as "Search for" the tag. Gives the tag
/// clicked, as written.
pub fn tag_clicks(ui: &mut Ui, t: &L10n, of: Id, spots: &[TagSpot]) -> Option<String> {
    let mut picked = None;
    for spot in spots {
        let resp = ui.interact(spot.rect, of.with(("tag", spot.start)), Sense::click());
        let label = t.search_for_tag(&spot.written);
        resp.widget_info(|| WidgetInfo::labeled(Role::Link, true, &label));
        if resp.hovered() && ui.is_rect_visible(spot.rect) {
            let stroke = egui::Stroke::new(1.0, ui.visuals().hyperlink_color);
            let y = spot.rect.bottom();
            ui.painter().hline(spot.rect.x_range(), y, stroke);
        }
        if resp
            .on_hover_cursor(egui::CursorIcon::PointingHand)
            .clicked()
        {
            picked = Some(spot.written.clone());
        }
    }
    picked
}

/// The format the characters of a box's id are drawn in, in an edit
/// field: too small and too faint to be seen, with room after them for
/// what the box says (`gap`, in points).
fn hidden_format(format: &TextFormat, gap: f32) -> TextFormat {
    let mut hidden = format.clone();
    hidden.font_id = FontId::new(1.0, format.font_id.family.clone());
    hidden.color = Color32::TRANSPARENT;
    hidden.background = Color32::TRANSPARENT;
    hidden.underline = Stroke::NONE;
    hidden.strikethrough = Stroke::NONE;
    hidden.extra_letter_spacing = gap;
    hidden
}

/// `job`, laid out for an edit field from the source text it holds, with
/// every box drawn as the glyph of the state it shows by `look` (each of
/// the three glyphs is three bytes, so every offset stays) and its id
/// drawn invisibly, every character still there for the field's cursor.
/// The last character of an id leaves `gap` of the text it says after
/// it room.
pub fn field_job(mut job: LayoutJob, look: &BoxLook, gap: &dyn Fn(&str) -> f32) -> LayoutJob {
    let found = text_boxes::find(&job.text);
    if found.is_empty() {
        return job;
    }
    // Where each id lies, with what its box says after it.
    let mut hidden = Vec::new();
    for b in &found {
        let glyph = look.state(b).glyph();
        let width = glyph.len_utf8();
        let written = job.text.get(b.start..).and_then(|s| s.chars().next());
        if written.is_some_and(|c| c.len_utf8() == width) {
            job.text.replace_range(
                b.start..b.start.saturating_add(width),
                glyph.encode_utf8(&mut [0; 4]),
            );
        }
        let after = look.after.get(&b.id).map_or(0.0, |a| gap(a));
        hidden.push((b.start.saturating_add(width), b.end, after));
    }
    let sections = std::mem::take(&mut job.sections);
    let mut out = Vec::with_capacity(
        sections
            .len()
            .saturating_add(hidden.len().saturating_mul(2)),
    );
    // Both in the order of the text: each section looks at the ids from
    // the first not behind it on, up to the first past it (obf-1179).
    let mut first = 0;
    for section in sections {
        let (from, to) = (section.byte_range.start.0, section.byte_range.end.0);
        while hidden.get(first).is_some_and(|&(_, h_to, _)| h_to <= from) {
            first = first.saturating_add(1);
        }
        let mut at = from;
        let mut piece = |a: usize, b: usize, format: TextFormat, lead: f32| {
            if a < b {
                out.push(egui::text::LayoutSection {
                    leading_space: lead,
                    wrap_indent: 0.0,
                    byte_range: egui::text::ByteIndex(a)..egui::text::ByteIndex(b),
                    format,
                });
            }
        };
        for &(h_from, h_to, after) in hidden.get(first..).unwrap_or_default() {
            if h_from >= to {
                break;
            }
            if h_to <= at {
                continue;
            }
            let lead = if at == from {
                section.leading_space
            } else {
                0.0
            };
            piece(at, h_from.max(at), section.format.clone(), lead);
            let (a, b) = (h_from.max(at), h_to.min(to));
            // The last character of the id leaves the room.
            let last = text_last_char(&job.text, b);
            if b == h_to && after > 0.0 && last > a {
                piece(a, last, hidden_format(&section.format, 0.0), 0.0);
                piece(last, b, hidden_format(&section.format, after), 0.0);
            } else {
                piece(a, b, hidden_format(&section.format, 0.0), 0.0);
            }
            at = b;
        }
        let lead = if at == from {
            section.leading_space
        } else {
            0.0
        };
        piece(at, to, section.format, lead);
    }
    job.sections = out;
    job
}

/// Brings the current place a find found in the text `typed` of an edit
/// field in `format`, laid out in `galley` at `origin`, into view while
/// it is to (obf-1047).
pub fn reveal_typed(ui: &Ui, (galley, origin): (&Galley, Pos2), (typed, format): (&str, &str)) {
    let Some((hits, marks)) = find_marks::hits(ui.ctx(), typed, format) else {
        return;
    };
    let Some(hit) = hits.current(&marks).and_then(|i| hits.found.get(i)) else {
        return;
    };
    if let Some(rect) = place(galley, typed, 0, hit.source) {
        find_marks::reveal(ui, &marks, rect.translate(origin.to_vec2()));
    }
}

/// Where the last character before the byte `end` of `text` begins.
fn text_last_char(text: &str, end: usize) -> usize {
    text.get(..end)
        .and_then(|s| s.char_indices().next_back())
        .map_or(end, |(i, _)| i)
}

/// Where the boxes of the source `text`, laid out in an edit field's
/// `galley` at `origin` with [`field_job`], lie on the screen, each as
/// `look` says it shows.
pub fn field_spots(galley: &Arc<Galley>, origin: Pos2, text: &str, look: &BoxLook) -> Vec<BoxSpot> {
    let boxes = boxes_in_chars(text);
    if boxes.is_empty() {
        return Vec::new();
    }
    let ranges: Vec<(usize, usize)> = boxes.iter().map(|(_, (a, b, _))| (*a, *b)).collect();
    let places = places_chars(galley, &ranges);
    boxes
        .into_iter()
        .zip(places)
        .filter_map(|((b, _), rect)| {
            let rect = rect?;
            Some(BoxSpot {
                state: look.state(&b),
                id: b.id,
                rect: rect.translate(origin.to_vec2()),
            })
        })
        .collect()
}

/// Paints what each box of the source `text` says after it, with Show
/// ticks on, into the room [`field_job`] left for it in an edit field's
/// `galley` at `origin`, in `font` and `colour`.
pub fn paint_after(
    ui: &Ui,
    (galley, origin): (&Arc<Galley>, Pos2),
    (text, look): (&str, &BoxLook),
    (font, colour): (FontId, Color32),
) {
    if look.after.is_empty() {
        return;
    }
    let boxes = boxes_in_chars(text);
    let ranges: Vec<(usize, usize)> = boxes.iter().map(|(_, (a, b, _))| (*a, *b)).collect();
    let places = places_chars(galley, &ranges);
    for ((b, _), glyph) in boxes.into_iter().zip(places) {
        let Some(after) = look.after.get(&b.id) else {
            continue;
        };
        let Some(glyph) = glyph else {
            continue;
        };
        let pos = origin + egui::vec2(glyph.right() + 2.0, glyph.center().y);
        ui.painter()
            .text(pos, egui::Align2::LEFT_CENTER, after, font.clone(), colour);
    }
}

/// What a click on a box asks: to tick it to a state, or to show its
/// History; each with the box's id.
#[derive(Debug, Clone, PartialEq)]
pub enum BoxAsk {
    Tick(String, BoxState),
    History(String),
}

/// Takes the boxes `spots` of the text `of`, by id, as widgets over what
/// was drawn under them: read as their state, and each a button opening
/// at the box, where the pointer is and where a screen reader's click
/// lands, Check, Fail and Open, the current state left out, while
/// `ticks`, and History while it was ticked (`ticked` holds its id).
/// Gives what was picked.
pub fn box_clicks(
    ui: &mut Ui,
    t: &L10n,
    of: Id,
    spots: &[BoxSpot],
    (ticks, ticked): (bool, &dyn Fn(&str) -> bool),
) -> Option<BoxAsk> {
    let mut picked = None;
    for spot in spots {
        let history = ticked(&spot.id);
        let opens = ticks || history;
        let sense = if opens {
            Sense::click()
        } else {
            Sense::hover()
        };
        let resp = ui.interact(spot.rect, of.with(("box", &spot.id)), sense);
        let label = box_label(t, spot.state);
        let typ = if opens { Role::Button } else { Role::Label };
        resp.widget_info(|| WidgetInfo::labeled(typ, true, label));
        if !opens {
            continue;
        }
        if resp.hovered() && ui.is_rect_visible(spot.rect) {
            let stroke = ui.visuals().widgets.hovered.fg_stroke;
            ui.painter().rect_stroke(
                spot.rect.expand(1.0),
                3.0,
                stroke,
                egui::StrokeKind::Outside,
            );
        }
        let resp = resp.on_hover_cursor(egui::CursorIcon::PointingHand);
        Popup::menu(&resp).show(|ui| {
            let text = ui.visuals().text_color();
            if ticks {
                for to in BoxState::ALL {
                    if to != spot.state
                        && crate::alt_keys::button(ui, to.glyph(), menu_entry(t, to), text)
                            .clicked()
                    {
                        picked = Some(BoxAsk::Tick(spot.id.clone(), to));
                        ui.close();
                    }
                }
            }
            if history
                && crate::alt_keys::button(ui, icons::HISTORY, t.history_title(), text).clicked()
            {
                picked = Some(BoxAsk::History(spot.id.clone()));
                ui.close();
            }
        });
    }
    picked
}

/// Where each box of the source `text` lies, in characters: its glyph's
/// first and the one after its id.
pub fn box_chars(text: &str) -> Vec<(usize, usize)> {
    boxes_in_chars(text)
        .into_iter()
        .map(|(_, (start, _, end))| (start, end))
        .collect()
}

/// The boxes of `text` in the order they come, each with where it lies
/// in characters: its glyph's first, the first of its id and the one
/// after the id; counted once through the text, not from its start for
/// each box (obf-1179).
fn boxes_in_chars(text: &str) -> Vec<(FoundBox, (usize, usize, usize))> {
    let count = |from: usize, to: usize| text.get(from..to).map(|s| s.chars().count());
    let (mut byte, mut chars) = (0_usize, 0_usize);
    text_boxes::find(text)
        .into_iter()
        .filter_map(|b| {
            let start = chars.saturating_add(count(byte, b.start)?);
            let id_start = start.saturating_add(count(b.start, b.id_start)?);
            let end = id_start.saturating_add(count(b.id_start, b.end)?);
            (byte, chars) = (b.start, start);
            Some((b, (start, id_start, end)))
        })
        .collect()
}

/// The cursor at the character `at` kept out of every box of `boxes`
/// ([`box_chars`]): one inside a box, behind its glyph, goes to its end
/// when it came from before it (`from`, where it was), and before its
/// glyph otherwise.
pub fn kept_out(boxes: &[(usize, usize)], at: usize, from: usize) -> usize {
    match boxes.iter().find(|&&(start, end)| start < at && at < end) {
        Some(&(start, end)) => {
            if from <= start {
                end
            } else {
                start
            }
        }
        None => at,
    }
}

/// Where the character `at` of `old` is in `new`, the text it became:
/// counted through what both share, what `new` put in between (the ids
/// saving gave its boxes) skipped; past a change that is no putting in,
/// as far from the end as it was.
pub fn followed(old: &str, new: &str, at: usize) -> usize {
    let (mut a, mut b) = (old.chars().peekable(), new.chars());
    let mut i = 0;
    let mut j: usize = 0;
    while i < at {
        let Some(&c) = a.peek() else {
            break;
        };
        match b.next() {
            Some(d) if d == c => {
                a.next();
                i = i.saturating_add(1);
                j = j.saturating_add(1);
            }
            Some(_) => j = j.saturating_add(1),
            None => {
                let (old_n, new_n) = (old.chars().count(), new.chars().count());
                return at.saturating_add(new_n).saturating_sub(old_n).min(new_n);
            }
        }
    }
    j
}

/// `text` without the characters of an id that belongs to no box, as a
/// cut through one leaves them; those of a flag's emoji stay.
pub fn without_stray_ids(text: &str) -> Option<String> {
    let tag = |c: char| ('\u{E0020}'..='\u{E007F}').contains(&c);
    // Most texts hold no id at all, and are not copied (obf-1179).
    if !text_boxes::may_hold_id(text) || !text.chars().any(tag) {
        return None;
    }
    // In the order they come: each character looks at the next one only.
    let kept: Vec<(usize, usize)> = text_boxes::find(text)
        .iter()
        .map(|b| (b.id_start, b.end))
        .collect();
    let mut next = 0;
    let mut out = String::with_capacity(text.len());
    let mut stray = false;
    let mut flag = false;
    for (i, c) in text.char_indices() {
        if tag(c) {
            while kept.get(next).is_some_and(|&(_, b)| b <= i) {
                next = next.saturating_add(1);
            }
            let inside = kept.get(next).is_some_and(|&(a, b)| a <= i && i < b);
            if flag || inside {
                out.push(c);
            } else {
                stray = true;
            }
            continue;
        }
        // A black flag begins the tags of a subdivision's flag.
        flag = c == '\u{1F3F4}';
        out.push(c);
    }
    stray.then_some(out)
}

/// Keeps the boxes of the source text `text` of the edit field `id` whole
/// before the field shows: Backspace right after a box, or Delete right
/// before one, takes the whole box, its id with it, and while `follow`,
/// a text changed since the field last showed it ([`remember_text`]; a
/// save gave its boxes ids) keeps the cursor where it was among its
/// characters. Whether `text` changed.
pub fn guard_field(ui: &mut Ui, id: Id, text: &mut String, follow: bool) -> bool {
    use egui::text::CCursorRange;
    use egui::widgets::text_edit::TextEditState;
    let seen_id = id.with("box text seen");
    let seen: Option<String> = ui.data(|d| d.get_temp(seen_id));
    let focused = ui.memory(|m| m.has_focus(id));
    let mut state = match TextEditState::load(ui.ctx(), id) {
        Some(state) => state,
        None if focused => TextEditState::default(),
        None => return false,
    };
    // A field with the keyboard and no cursor yet has it at its end.
    let mut range = match state.cursor.char_range() {
        Some(range) => range,
        None if focused => CCursorRange::one(CCursor::new(text.chars().count())),
        None => return false,
    };
    if let Some(seen) = seen.filter(|s| follow && s != text) {
        let follow = |c: CCursor| CCursor::new(followed(&seen, text, c.index.0));
        range = CCursorRange::two(follow(range.secondary), follow(range.primary));
        state.cursor.set_char_range(Some(range));
        state.clone().store(ui.ctx(), id);
    }
    if !focused || range.primary != range.secondary {
        return false;
    }
    let at = range.primary.index.0;
    let (back, forward) = ui.input(|i| {
        (
            i.key_pressed(egui::Key::Backspace) && i.modifiers.is_none(),
            i.key_pressed(egui::Key::Delete) && i.modifiers.is_none(),
        )
    });
    // Only those keys look for a box: no frame reads the whole text for
    // nothing (obf-1179).
    if !back && !forward {
        return false;
    }
    let boxes = boxes_in_chars(text);
    let hit = boxes
        .iter()
        .find(|(_, (start, _, end))| (back && *end == at) || (forward && *start == at));
    let Some((found, (start, _, _))) = hit else {
        return false;
    };
    let start = *start;
    let key = if back {
        egui::Key::Backspace
    } else {
        egui::Key::Delete
    };
    ui.input_mut(|i| i.consume_key(Modifiers::NONE, key));
    text.replace_range(found.start..found.end, "");
    state
        .cursor
        .set_char_range(Some(CCursorRange::one(CCursor::new(start))));
    state.store(ui.ctx(), id);
    true
}

/// Remembers `text` as the edit field `id` holds it at the end of this
/// frame, for [`guard_field`].
pub fn remember_text(ui: &Ui, id: Id, text: &str) {
    ui.data_mut(|d| d.insert_temp(id.with("box text seen"), text.to_string()));
}

/// From how many bytes on [`guard_cursor`] keeps a text it found without
/// stray ids.
const LONG_TEXT: usize = 16 * 1024;

/// Keeps the cursor of the edit field `id`, after it showed the source
/// text `text`, out of the ids of its boxes, and cuts the stray parts of
/// an id a cut through a box left.
pub fn guard_cursor(ui: &mut Ui, id: Id, text: &mut String) {
    use egui::text::CCursorRange;
    use egui::widgets::text_edit::TextEditState;
    // A long text that held no stray id when it was last looked at holds
    // none now, when the lines changed since hold no character of an id
    // (obf-1385): it is not read whole for each letter typed.
    let clean_id = id.with("box ids clean");
    let long = text.len() >= LONG_TEXT;
    let clean: Option<Arc<str>> = ui.data(|d| d.get_temp(clean_id)).filter(|_| long);
    let same = clean.as_ref().is_some_and(|was| **was == **text);
    let untouched = same
        || clean.as_ref().is_some_and(|was| {
            text_boxes::changed_lines(was, text).is_some_and(|(from, to_was, to)| {
                let plain =
                    |lines: Option<&str>| lines.is_some_and(|l| !l.chars().any(text_boxes::in_id));
                plain(was.get(from..to_was)) && plain(text.get(from..to))
            })
        });
    if !untouched && let Some(cleaned) = without_stray_ids(text) {
        *text = cleaned;
    }
    if long && !same {
        ui.data_mut(|d| d.insert_temp(clean_id, Arc::<str>::from(text.as_str())));
    }
    let Some(mut state) = TextEditState::load(ui.ctx(), id) else {
        return;
    };
    let Some(range) = state.cursor.char_range() else {
        return;
    };
    let was_id = id.with("box cursor was");
    let was: usize = ui.data(|d| d.get_temp(was_id)).unwrap_or(0);
    let chars = box_chars(text);
    let primary = kept_out(&chars, range.primary.index.0, was);
    let secondary = kept_out(&chars, range.secondary.index.0, was);
    ui.data_mut(|d| d.insert_temp(was_id, primary));
    if (primary, secondary) != (range.primary.index.0, range.secondary.index.0) {
        state.cursor.set_char_range(Some(CCursorRange::two(
            CCursor::new(secondary),
            CCursor::new(primary),
        )));
        state.store(ui.ctx(), id);
    }
}

#[cfg(test)]
mod tests;
