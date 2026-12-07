//! Formatted text (ADR 0033), as the Dart core's `markdown.dart` reads
//! and edits it: the subset of Markdown a Note's or a Section's text in
//! [`crate::text_format::MARKDOWN`] is read in, the visible text without
//! its marks, and the edits the editors make. Offsets are in UTF-8 bytes
//! here, where the Dart core counts UTF-16 code units.
//!
//! The text is kept as it was written; nothing here rewrites it, and
//! whatever the subset does not know shows as the characters it is.
//! Every line is a block of its own, so a line break always shows as
//! one. A line is, the first that fits:
//!
//! - a heading: up to three spaces, `#` or `##`, then a space, a tab or
//!   the line's end;
//! - a quote: up to three spaces and `>`, one space or tab after it
//!   belonging to the mark;
//! - a bulleted item: any spaces and tabs, `-`, `*` or `+`, then a space,
//!   a tab or the line's end;
//! - a numbered item: any spaces and tabs, one to nine digits and `.`,
//!   then a space, a tab or the line's end;
//! - a paragraph line otherwise, its spaces at the start included.
//!
//! Spaces count one and a tab four. Lists nest three levels (obf-1187):
//! an item indented by two or more beyond the item above it, with only
//! items between them, is one level further in than that one; any other
//! line ends the list, so the item after it starts on the first level.
//! An item deeper than the third level shows on the third. The spaces
//! and tabs after an item's or a heading's mark belong to the mark. A
//! numbered item right after one of its level, with only items further
//! in between, shows the number after that one's; any other shows its
//! own.
//!
//! Within a line: `\` before ASCII punctuation shows that character; a
//! run of backticks up to the next run of as many is code, shown as it
//! is, one space at both ends dropped when there is one at both; `[`
//! with its `]` and `(destination)` right after it is a link, its
//! destination without spaces, any parentheses in it balanced, and no
//! link inside; `*` and `_` runs are emphasis by CommonMark's flanking
//! rules, ASCII punctuation counting as punctuation and the start and
//! end of the line as space, one for italic and two for bold; a run of
//! exactly two `~` is strike-through, of exactly two `+` underline, of
//! exactly two `=` a highlight (ADR 0059) and of exactly two `|` covered
//! text (ADR 0062), by the flanking rules of `*`, a highlight's closing
//! `==` followed by `{.name}` of its colour, `==text=={.green}`. A line of
//! a table is split into its cells first, at every `|`, so no covered
//! text is read there. A `[` with its `]` and `{…}` right after it,
//! holding a colour's name and a size's mark, `[text]{.red .large}`, is
//! a bracketed span (ADR 0059); one holding the names of doodles,
//! `[word]{.ring}`, `[a]{.from-1}` and `[b]{.to-1}`, is a doodle's span,
//! a ring around its words or an end of an arrow (ADR 0061, [`doodle`]).
//! A `[` right after a `!` is neither a link nor a span, so an image
//! within a line shows as written.
//!
//! A table (GFM, #128) takes a line of its own per row: a header row,
//! the delimiter row under it, `| --- | :-: |`, with as many cells, and
//! the rows under those; [`table`] reads and edits them, every line of
//! one a [`BlockKind::Table`] block.
//!
//! A fenced code block (#212) is CommonMark's: a line of up to three
//! spaces and at least three backticks or tildes opens it, an info string
//! after them, whose first word is the language; it runs to the first
//! line of up to three spaces and at least as many of the same character
//! with only spaces and tabs after them, or to the end of the text. Its
//! lines are [`BlockKind::Code`] blocks, shown as written; nothing in
//! them is read as a format, a table, a tag or a box.
//!
//! An image (obf-1183, ADR 0060) is a line that is, without the spaces
//! and tabs at its ends, `![alt](photo:<hash>)`: one of the Note's photos
//! placed in the text by its hash; [`image`] reads and edits them, each a
//! [`BlockKind::Image`] block. A table and an image are the blocks that
//! stand in place of their lines ([`Embed`]).

pub mod doodle;
pub mod image;
pub mod table;

use std::borrow::Cow;
use std::cell::{OnceCell, RefCell};
use std::collections::{HashMap, VecDeque};
use std::rc::Rc;
use std::sync::Arc;

use self::image::Image;
use crate::text_boxes::{self, BoxState};
use crate::text_tags::{self, FoundTag};
use crate::{Error, Result};
use table::Table;

/// What a line of a formatted text is.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum BlockKind {
    Paragraph,
    Heading1,
    Heading2,
    Bullet,
    Numbered,
    Quote,
    /// A line of a table: its header row, its delimiter row, one of its
    /// rows, or the line marking its first column as headings.
    Table,
    /// A line of a fenced code block: one of its fences or a line between
    /// them, shown as written.
    Code,
    /// A line that is one of the Note's photos placed in the text
    /// (obf-1183, ADR 0060).
    Image,
}

impl BlockKind {
    /// The name the Dart core gives it.
    pub fn name(self) -> &'static str {
        match self {
            BlockKind::Paragraph => "paragraph",
            BlockKind::Heading1 => "heading1",
            BlockKind::Heading2 => "heading2",
            BlockKind::Bullet => "bullet",
            BlockKind::Numbered => "numbered",
            BlockKind::Quote => "quote",
            BlockKind::Table => "table",
            BlockKind::Code => "code",
            BlockKind::Image => "image",
        }
    }

    fn listed(self) -> bool {
        matches!(self, BlockKind::Bullet | BlockKind::Numbered)
    }
}

/// What a part of a line is: `Text` and `Code` hold what shows, the
/// others the parts inside them. `Styled` is a bracketed span with a
/// colour, a size or both, `Highlight` a ground of a colour behind its
/// words (ADR 0059), `Doodle` a bracketed span a ring or an arrow's end
/// hangs on (ADR 0061), `Covered` words covered on the screen until
/// tapped (ADR 0062).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SpanKind {
    Text,
    Bold,
    Italic,
    Strike,
    Code,
    Link,
    Underline,
    Styled,
    Highlight,
    Doodle,
    Covered,
}

impl SpanKind {
    /// The name the Dart core gives it.
    pub fn name(self) -> &'static str {
        match self {
            SpanKind::Text => "text",
            SpanKind::Bold => "bold",
            SpanKind::Italic => "italic",
            SpanKind::Strike => "strike",
            SpanKind::Code => "code",
            SpanKind::Link => "link",
            SpanKind::Underline => "underline",
            SpanKind::Styled => "styled",
            SpanKind::Highlight => "highlight",
            SpanKind::Doodle => "doodle",
            SpanKind::Covered => "covered",
        }
    }
}

/// A text colour of formatted text (ADR 0059), written as `.` and its
/// name in a bracketed span, `[text]{.red}`. The text holds only the
/// name; each app draws it in its [`Colour::light`] or [`Colour::dark`]
/// shade by its theme, each at least 4.5:1 against the ground, the
/// question marks and the cards of that theme.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Colour {
    Red,
    Orange,
    Green,
    Blue,
    Purple,
    Grey,
}

impl Colour {
    /// Every colour, in the Dart core's order.
    pub const ALL: [Colour; 6] = [
        Colour::Red,
        Colour::Orange,
        Colour::Green,
        Colour::Blue,
        Colour::Purple,
        Colour::Grey,
    ];

    /// The name the Dart core gives it, as it is written in a text.
    pub fn name(self) -> &'static str {
        match self {
            Colour::Red => "red",
            Colour::Orange => "orange",
            Colour::Green => "green",
            Colour::Blue => "blue",
            Colour::Purple => "purple",
            Colour::Grey => "grey",
        }
    }

    /// Its shade on the light theme, `0xRRGGBB`.
    pub fn light(self) -> u32 {
        match self {
            Colour::Red => 0xA31515,
            Colour::Orange => 0x9A4000,
            Colour::Green => 0x1B5E20,
            Colour::Blue => 0x0D47A1,
            Colour::Purple => 0x7B1FA2,
            Colour::Grey => 0x455A64,
        }
    }

    /// Its shade on the dark theme, `0xRRGGBB`.
    pub fn dark(self) -> u32 {
        match self {
            Colour::Red => 0xFF9A9A,
            Colour::Orange => 0xFFB74D,
            Colour::Green => 0x81C784,
            Colour::Blue => 0x90CAF9,
            Colour::Purple => 0xDBA8E5,
            Colour::Grey => 0xB0BEC5,
        }
    }

    /// Its light shade as CSS, `#a31515`, for [`html`].
    pub fn css(self) -> String {
        format!("#{:06x}", self.light())
    }
}

/// The colour of a highlight of formatted text (ADR 0059), the ground
/// behind its words: `Yellow` for `==text==`, any other written as `.`
/// and its name after the closing `==`, `==text=={.green}`. The text
/// holds only the name; each app draws it in its [`Highlight::light`] or
/// [`Highlight::dark`] shade by its theme, the words keeping the colour
/// they have, the text's own at least 4.5:1 on each.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Highlight {
    Yellow,
    Green,
    Blue,
    Pink,
    Orange,
    Purple,
}

impl Highlight {
    /// Every highlight's colour, in the Dart core's order.
    pub const ALL: [Highlight; 6] = [
        Highlight::Yellow,
        Highlight::Green,
        Highlight::Blue,
        Highlight::Pink,
        Highlight::Orange,
        Highlight::Purple,
    ];

    /// The name the Dart core gives it, as it is written in a text.
    pub fn name(self) -> &'static str {
        match self {
            Highlight::Yellow => "yellow",
            Highlight::Green => "green",
            Highlight::Blue => "blue",
            Highlight::Pink => "pink",
            Highlight::Orange => "orange",
            Highlight::Purple => "purple",
        }
    }

    /// Its shade on the light theme, `0xRRGGBB`.
    pub fn light(self) -> u32 {
        match self {
            Highlight::Yellow => 0xFFF176,
            Highlight::Green => 0xC5E1A5,
            Highlight::Blue => 0xBBDEFB,
            Highlight::Pink => 0xF8BBD0,
            Highlight::Orange => 0xFFCC80,
            Highlight::Purple => 0xE1BEE7,
        }
    }

    /// Its shade on the dark theme, `0xRRGGBB`.
    pub fn dark(self) -> u32 {
        match self {
            Highlight::Yellow => 0x6B5B00,
            Highlight::Green => 0x2E5E30,
            Highlight::Blue => 0x1F4E79,
            Highlight::Pink => 0x7A2E4E,
            Highlight::Orange => 0x7A4500,
            Highlight::Purple => 0x5B3470,
        }
    }

    /// Its light shade as CSS, `#fff176`, for [`html`].
    pub fn css(self) -> String {
        format!("#{:06x}", self.light())
    }
}

/// A font size of formatted text (ADR 0059), a fixed step from the size
/// of the text around it, written as `.` and its [`Size::mark`] in a
/// bracketed span, `[text]{.large}`; the normal size has no mark.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Size {
    Small,
    Large,
    VeryLarge,
}

impl Size {
    /// Every size, in the Dart core's order.
    pub const ALL: [Size; 3] = [Size::Small, Size::Large, Size::VeryLarge];

    /// The name the Dart core gives it.
    pub fn name(self) -> &'static str {
        match self {
            Size::Small => "small",
            Size::Large => "large",
            Size::VeryLarge => "veryLarge",
        }
    }

    /// How it is written in a text.
    pub fn mark(self) -> &'static str {
        match self {
            Size::Small => "small",
            Size::Large => "large",
            Size::VeryLarge => "x-large",
        }
    }

    /// The factor of the size of the text around it.
    pub fn scale(self) -> f64 {
        match self {
            Size::Small => 0.85,
            Size::Large => 1.25,
            Size::VeryLarge => 1.5,
        }
    }

    /// The same as CSS, for [`html`].
    pub fn css(self) -> &'static str {
        match self {
            Size::Small => "0.85em",
            Size::Large => "1.25em",
            Size::VeryLarge => "1.5em",
        }
    }
}

/// A part of a line: its kind, where it lies in the text, `start..end`
/// with its marks, and its content between them,
/// `content_start..content_end`: a link's label, the characters between
/// a code part's backticks, a bracketed span's between `[` and `]`, a
/// highlight's between its `==`, its end after its `{…}` when it has
/// one. Offsets are bytes of the whole text.
///
/// A `Text` part is either a run of characters shown as written, `text`
/// the same as the source `start..end`, or one escaped character, `\*`
/// showing `*`, its `content_start` one after `start`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Span {
    pub kind: SpanKind,
    pub start: usize,
    pub end: usize,
    pub content_start: usize,
    pub content_end: usize,
    /// What a text or a code part shows; empty for the others.
    pub text: String,
    /// Where a link goes, its escapes resolved, as written by whoever
    /// wrote the text; empty for the others.
    pub url: String,
    /// The colour and the size of a bracketed span, one of them at least;
    /// `None` for the others. A span inside another shows its own.
    pub colour: Option<Colour>,
    pub size: Option<Size>,
    /// The colour of a highlight, [`Highlight::Yellow`] when none is
    /// written; `None` for the others.
    pub highlight: Option<Highlight>,
    /// The parts inside bold, italic, strike-through, underline, a
    /// bracketed span, a highlight, a doodle's span, covered text and a
    /// link's label.
    pub children: Vec<Span>,
}

impl Span {
    /// The text this part shows, without its marks.
    pub fn visible(&self) -> String {
        match self.kind {
            SpanKind::Text | SpanKind::Code => self.text.clone(),
            _ => self.children.iter().map(Span::visible).collect(),
        }
    }

    /// [`Span::visible`], but covered text as [`COVERED_MASK`] (obf-1190).
    fn screen(&self) -> String {
        match self.kind {
            SpanKind::Covered => COVERED_MASK.to_string(),
            SpanKind::Text | SpanKind::Code => self.text.clone(),
            _ => self.children.iter().map(Span::screen).collect(),
        }
    }

    fn literal(text: &str, start: usize, end: usize) -> Span {
        Span {
            kind: SpanKind::Text,
            start,
            end,
            content_start: start,
            content_end: end,
            text: text.get(start..end).unwrap_or_default().to_string(),
            url: String::new(),
            colour: None,
            size: None,
            highlight: None,
            children: Vec::new(),
        }
    }

    /// Whether it is a run of characters shown as written.
    fn written(&self) -> bool {
        self.kind == SpanKind::Text && self.content_start == self.start
    }
}

/// A fenced code block: where it lies in the text, `start..end`, its
/// fences included, on the lines from `first_line`, its opening fence, to
/// `last_line`, its closing fence when `closed`, else the text's last
/// line. Its `fence` is the run of backticks or tildes that opened it,
/// its `info` the info string after that without the spaces and tabs
/// around it, as written. Offsets are bytes.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CodeBlock {
    pub start: usize,
    pub end: usize,
    pub first_line: usize,
    pub last_line: usize,
    pub fence: String,
    pub info: String,
    pub closed: bool,
}

impl CodeBlock {
    /// The first word of `info`, what a highlighter would go by; empty
    /// when there is none.
    pub fn language(&self) -> &str {
        self.info.split([' ', '\t']).next().unwrap_or_default()
    }

    /// Whether the line `line` is one of its fences rather than a line of
    /// its content.
    pub fn is_fence(&self, line: usize) -> bool {
        line == self.first_line || (self.closed && line == self.last_line)
    }
}

/// A line of a formatted text: its kind, the line it is, counted as
/// [`line_at`] counts lines, where it lies in the text, `start..end`
/// without its line break, and where its content begins after the mark,
/// `content_start`. Offsets are bytes.
///
/// A line of a table holds the table it belongs to and, a row of it, its
/// row there, the header row 0; its spans are those of its cells, left to
/// right. The delimiter row and the line marking the first column as
/// headings have no row.
///
/// A line of a fenced code block holds the code block it belongs to; a
/// line of its content is one part shown as written, a fence none.
///
/// An image holds the image it is; its spans are those of its alt text,
/// runs shown as written and escaped characters.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Block {
    pub kind: BlockKind,
    pub line: usize,
    /// How far in an item is: 0, 1 or 2 (obf-1187); 0 for any other line.
    pub level: usize,
    /// The number a numbered item shows; 0 for any other line.
    pub number: u64,
    pub start: usize,
    pub end: usize,
    pub content_start: usize,
    pub spans: Vec<Span>,
    pub table: Option<Arc<Table>>,
    pub row: Option<usize>,
    pub code: Option<Arc<CodeBlock>>,
    pub image: Option<Arc<Image>>,
}

/// A block of a formatted text that stands in place of its lines, drawn
/// as a thing of its own rather than as lines of words (ADR 0060): a
/// table on the lines from its first to its last, or an image on its
/// one line. A later kind of such a block is another variant here, so
/// every place that draws them is told of it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Embed {
    Table(Arc<Table>),
    Image(Arc<Image>),
}

impl Embed {
    /// Where it lies in the text, from the start of its first line, in
    /// bytes.
    pub fn start(&self) -> usize {
        match self {
            Embed::Table(table) => table.start,
            Embed::Image(image) => image.start,
        }
    }

    /// Where it ends in the text, at the end of its last line without its
    /// line break, in bytes.
    pub fn end(&self) -> usize {
        match self {
            Embed::Table(table) => table.end,
            Embed::Image(image) => image.end,
        }
    }

    /// Its first line, counted as [`line_at`] counts lines.
    pub fn first_line(&self) -> usize {
        match self {
            Embed::Table(table) => table.first_line,
            Embed::Image(image) => image.line,
        }
    }

    /// Its last line.
    pub fn last_line(&self) -> usize {
        match self {
            Embed::Table(table) => table.last_line,
            Embed::Image(image) => image.line,
        }
    }
}

impl Block {
    /// The text this line shows, without its marks: a table's row its
    /// cells that show something, a space between them, its other lines
    /// nothing; a code block's fence nothing.
    pub fn visible(&self) -> String {
        match (&self.table, self.row) {
            (Some(table), Some(row)) => table
                .rows
                .get(row)
                .map(table::Row::visible)
                .unwrap_or_default(),
            (Some(_), None) => String::new(),
            _ if self.is_fence() => String::new(),
            _ => self.spans.iter().map(Span::visible).collect(),
        }
    }

    /// The table or the image it is a line of ([`Embed`]).
    pub fn embed(&self) -> Option<Embed> {
        if let Some(table) = &self.table {
            return Some(Embed::Table(Arc::clone(table)));
        }
        self.image.as_ref().map(|i| Embed::Image(Arc::clone(i)))
    }

    /// [`Block::visible`], but each covered text as [`COVERED_MASK`]
    /// (obf-1190); a table's row, which never holds any, as it reads.
    fn screen(&self) -> String {
        if self.table.is_none() && !self.is_fence() {
            self.spans.iter().map(Span::screen).collect()
        } else {
            self.visible()
        }
    }

    /// Whether it is one of a code block's fences.
    fn is_fence(&self) -> bool {
        self.code.as_ref().is_some_and(|c| c.is_fence(self.line))
    }

    /// Whether formats, links and line formats leave it as it is: a line
    /// of a code block or an image.
    fn as_written(&self) -> bool {
        self.code.is_some() || self.image.is_some()
    }

    /// Whether it shows nothing and goes with a line break: a table's
    /// delimiter row and the line marking its first column as headings,
    /// and a code block's fence.
    fn hidden(&self) -> bool {
        (self.table.is_some() && self.row.is_none()) || self.is_fence()
    }
}

/// A text after an edit and the selection in it, in bytes; `start` and
/// `end` are equal for a cursor.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Change {
    pub text: String,
    pub start: usize,
    pub end: usize,
}

/// Every line of `text` as a block, top line first.
pub fn parse(text: &str) -> Vec<Block> {
    parse_from(text, &lines(text), Vec::new(), 0)
}

/// The blocks of `text`, whose `lines` they are, from the line `from` on
/// after `blocks`, the blocks of the lines above it. The lines above
/// pass nothing on to it but through `blocks`, whose last one, if any,
/// is a blank line outside a code block and a table ([`reparse`]).
fn parse_from(
    text: &str,
    lines: &[(usize, usize)],
    mut blocks: Vec<Block>,
    from: usize,
) -> Vec<Block> {
    // How far in each item of the list above is written, the outer
    // first: the items it is further in than (obf-1187). A blank line
    // above ends the list, as the first item below clears them.
    let mut widths: Vec<usize> = Vec::new();
    let mut i = from;
    while let Some(&(start, end)) = lines.get(i) {
        if let Some(code) = code_at(text, lines, i) {
            i = code.last_line.saturating_add(1);
            blocks.extend(code_blocks(text, code, lines));
            continue;
        }
        if let Some(table) = table::table_at(text, lines, i) {
            i = table.last_line.saturating_add(1);
            blocks.extend(table::blocks(table, lines));
            continue;
        }
        if let Some(image) = image::image_at(text, (start, end), i) {
            blocks.push(Block {
                kind: BlockKind::Image,
                line: i,
                level: 0,
                number: 0,
                start,
                end,
                content_start: start,
                spans: image::alt_spans(text, image.alt_start, image.alt_end),
                table: None,
                row: None,
                code: None,
                image: Some(Arc::new(image)),
            });
            i = i.saturating_add(1);
            continue;
        }
        let (kind, width, written, content) = block(text, start, end);
        let mut level = 0;
        if kind.listed() {
            // A line that is no item ends the list above.
            if blocks.last().is_some_and(|b| !b.kind.listed()) {
                widths.clear();
            }
            while widths.last().is_some_and(|&w| width < w.saturating_add(2)) {
                widths.pop();
            }
            level = widths.len().min(2);
            widths.push(width);
        }
        let number = if kind == BlockKind::Numbered {
            match number_after(&blocks, blocks.len(), level) {
                0 => written,
                n => n,
            }
        } else {
            0
        };
        let spans = Inline {
            text,
            from: content,
            to: end,
            links: true,
            cell: false,
        }
        .parse();
        blocks.push(Block {
            kind,
            line: i,
            level,
            number,
            start,
            end,
            content_start: content,
            spans,
            table: None,
            row: None,
            code: None,
            image: None,
        });
        i = i.saturating_add(1);
    }
    blocks
}

/// [`parse`] of `text`, which reads as `before`, whose blocks are
/// `read`, up to the byte where they first differ: the blocks of the
/// lines above the last blank line before that byte are taken from
/// `read` and only the lines from there on read again (obf-1179), as a
/// key typed into a long text changes nothing above it. A blank line
/// outside a code block and a table passes nothing on to the lines
/// below it: a code block, a table and an image are read from their
/// first line down, a list ends at it and a number counts on from no
/// item above it.
fn reparse(text: &str, before: &str, read: &[Block]) -> Vec<Block> {
    let from = restart(text, before, read);
    let kept = read.get(..from).unwrap_or_default().to_vec();
    parse_from(text, &lines(text), kept, from)
}

/// The line [`reparse`] reads `text` again from: the last one below a
/// blank line that starts, its line break above too, within the bytes
/// `text` and `before` have the same; 0 for none.
fn restart(text: &str, before: &str, read: &[Block]) -> usize {
    let same = text
        .bytes()
        .zip(before.bytes())
        .take_while(|(a, b)| a == b)
        .count();
    let blank = |b: &Block| {
        b.kind == BlockKind::Paragraph
            && b.code.is_none()
            && b.table.is_none()
            && b.image.is_none()
            && before
                .get(b.start..b.end)
                .is_some_and(|l| l.trim().is_empty())
    };
    // The last line that starts within what is the same, its line break
    // above too, and below a blank line.
    let mut from = read.partition_point(|b| b.start <= same).saturating_sub(1);
    while from > 0 && !read.get(from.saturating_sub(1)).is_some_and(blank) {
        from = from.saturating_sub(1);
    }
    from
}

/// Every table and image of `text`, top first, each once ([`Embed`]).
pub fn embeds(text: &str) -> Vec<Embed> {
    parsed(text)
        .iter()
        .filter_map(|b| b.embed().filter(|e| e.first_line() == b.line))
        .collect()
}

/// How long a text is, in bytes, before what is read of it is kept for
/// the next read of the same text ([`parsed`]).
const KEPT_FROM: usize = 16 * 1024;

/// How many long texts a thread keeps what was read of: the text a field
/// showed before a key and the one after it, and a few others drawn
/// beside them.
const KEPT: usize = 4;

/// What was read of a long text: its blocks, and its web addresses and
/// the characters taken as written once they were asked for.
struct Kept {
    blocks: Arc<Vec<Block>>,
    autolinks: OnceCell<Vec<(usize, usize)>>,
    literal: OnceCell<Vec<(usize, usize)>>,
}

/// A long text and what was read of it.
type KeptText = (String, Rc<Kept>);

thread_local! {
    /// The long texts read last in this thread, the latest last.
    static KEPT_TEXTS: RefCell<VecDeque<KeptText>> = const { RefCell::new(VecDeque::new()) };
}

/// What is read of `text` while it is long, read once in this thread
/// (obf-1179): the editor and its format bar, tables and marks read a
/// Note of 500,000 characters several times in each frame, and a key
/// typed makes only the text after it a new one. `None` for a short text,
/// read anew each time.
fn kept(text: &str) -> Option<Rc<Kept>> {
    if text.len() < KEPT_FROM {
        return None;
    }
    let found = KEPT_TEXTS.with(|texts| {
        let mut texts = texts.borrow_mut();
        let at = texts.iter().position(|(t, _)| t.as_str() == text)?;
        // Read again: the last to go.
        let entry = texts.remove(at)?;
        let read = entry.1.clone();
        texts.push_back(entry);
        Some(read)
    });
    if found.is_some() {
        return found;
    }
    // Read from the text kept that is the same for longest, as the text
    // a field showed before the key typed into it (obf-1179).
    let blocks = KEPT_TEXTS.with(|texts| {
        let texts = texts.borrow();
        let same = |t: &str| {
            t.bytes()
                .zip(text.bytes())
                .take_while(|(a, b)| a == b)
                .count()
        };
        texts
            .iter()
            .max_by_key(|(t, _)| same(t))
            .map(|(t, read)| reparse(text, t, &read.blocks))
    });
    let read = Rc::new(Kept {
        blocks: Arc::new(blocks.unwrap_or_else(|| parse(text))),
        autolinks: OnceCell::new(),
        literal: OnceCell::new(),
    });
    KEPT_TEXTS.with(|texts| {
        let mut texts = texts.borrow_mut();
        while texts.len() >= KEPT {
            texts.pop_front();
        }
        texts.push_back((text.to_string(), read.clone()));
    });
    Some(read)
}

/// Every line of `text` as a block, as [`parse`] gives them, shared: a
/// long text read again in the same thread is parsed once (obf-1179).
pub fn parsed(text: &str) -> Arc<Vec<Block>> {
    match kept(text) {
        Some(read) => read.blocks.clone(),
        None => Arc::new(parse(text)),
    }
}

/// `text` as it reads without its marks, its line breaks as they are:
/// what search looks in and what a preview shows. A table's delimiter row
/// and the line marking its first column as headings go with a line
/// break; each of its rows reads as its cells that show something, a
/// space between them. So does a code block's fence, its other lines
/// reading as written. An image reads as its alt text, its escapes
/// resolved, an empty line when it has none.
pub fn plain(text: &str) -> String {
    read(text, Block::visible)
}

/// What covered text reads as where a text shows as a plain string
/// (obf-1190, ADR 0062): the same three dots for any words, so their
/// length tells nothing either.
pub const COVERED_MASK: &str = "•••";

/// `text` as it reads on the screen where no tap uncovers it, such as a
/// notification, a row of the Agenda or a calendar entry (obf-1190, ADR
/// 0062): [`plain`], but each covered text as [`COVERED_MASK`]. Search,
/// Copy, Share, the AI and the sync go on taking [`plain`].
pub fn screen_text(text: &str) -> String {
    if text.contains("||") {
        read(text, Block::screen)
    } else {
        plain(text)
    }
}

/// `text` as [`plain`] reads it, each line that shows as `shows` gives it.
fn read(text: &str, shows: fn(&Block) -> String) -> String {
    let mut out = String::new();
    let mut at = 0;
    let blocks = parse(text);
    for (i, block) in blocks.iter().enumerate() {
        if block.hidden() {
            // The line break before it goes, or the one after the first
            // line.
            at = if i == 0 {
                blocks.get(1).map_or(block.end, |b| b.start)
            } else {
                block.end
            };
            continue;
        }
        out.push_str(slice(text, at, block.start));
        out.push_str(&shows(block));
        at = block.end;
    }
    out
}

/// `text` as HTML, for an app that shows formatted text another app
/// hands it (#129), the same in both cores. Lines in a row of paragraph
/// lines are one `<p>`, of quote lines one `<blockquote>`, with `<br>`
/// between them; a line of only spaces and tabs ends either and shows
/// nothing. Headings are `<h1>` and `<h2>`. Items in a row are one `<ul>`
/// or `<ol>`, `start` its first number unless that is 1, those one level
/// further in a list inside the item above them, three levels deep at
/// most (obf-1187); another kind of item starts a list of its own. A
/// table is a `<table>`, its header row in `<thead>` with `<th>` cells,
/// the first cell of each other row a `<th>` too when its first column
/// holds headings, a column's alignment as `align`. A
/// code block is a `<pre><code>`, `class="language-…"` its language when
/// it has one, each line of its content followed by a line break. Bold
/// is `<strong>`, italic `<em>`, strike-through `<del>`, underline `<u>`,
/// code `<code>`, a bracketed span a `<span>` styled with its colour's
/// light shade and its size from their fixed tables, a highlight a
/// `<mark>` with its colour's light shade as its background (ADR 0059),
/// a doodle's span its words alone (ADR 0061), covered text its words in
/// a `<span>`, not covered (ADR 0062); a link is an `<a>` only
/// when its destination is a web or
/// e-mail address [`may_open`] allows, else its label alone, an app
/// link's too (ADR 0046). An image is its alt text as a `<p>` of its own,
/// nothing when it has none: no `<img>`, as no address of the text names
/// a photo another app could load (ADR 0060). Every character of the text is
/// escaped, so nothing in it is markup; status marks and tags are text. A
/// line break follows each part at the top.
pub fn html(text: &str) -> String {
    html_part(text, (0, text.len()))
}

/// As [`html`], only the bytes `from..to` of `text`, as words selected
/// where it shows are copied (obf-1175), the one HTML writer of a
/// formatted text: the lines they touch, each as [`html`] writes it, a
/// line they cut with its parts cut there too, in their formats, a part
/// shown other than written (an escaped character) whole; a code block
/// its lines they touch, cut there too; a table its rows they touch,
/// each whole, its header row in `<thead>` only when touched; an image
/// its alt text whole. Over all of `text` it is [`html`]; a range that
/// touches no line is empty.
pub fn html_part(text: &str, (from, to): (usize, usize)) -> String {
    let bytes = text.as_bytes();
    let mut html = Html::default();
    let blocks = parse(text);
    let all = from == 0 && to >= text.len();
    let touches = |start: usize, end: usize| {
        all || (start < to && end > from) || (start == end && from <= start && start < to)
    };
    let Some(first) = blocks.iter().position(|b| touches(b.start, b.end)) else {
        return String::new();
    };
    // A line's parts, cut where the range cuts it.
    let range = if all { (0, text.len()) } else { (from, to) };
    for block in &blocks {
        if !touches(block.start, block.end) {
            continue;
        }
        match block.kind {
            BlockKind::Code => {
                let Some(code) = &block.code else { continue };
                if block.line != code.first_line.max(first) {
                    continue;
                }
                html.close();
                match code.language() {
                    "" => html.out.push_str("<pre><code>"),
                    language => {
                        html.out.push_str("<pre><code class=\"language-");
                        html_escape(&mut html.out, language);
                        html.out.push_str("\">");
                    }
                }
                for line in code.first_line.saturating_add(1)..=code.last_line {
                    if code.is_fence(line) {
                        continue;
                    }
                    match blocks.get(line) {
                        Some(b) if !touches(b.start, b.end) => continue,
                        Some(b) => {
                            let shown = text
                                .get(b.start.max(from)..b.end.min(to))
                                .filter(|_| !all)
                                .unwrap_or(slice(text, b.start, b.end));
                            html_escape(&mut html.out, shown);
                        }
                        None if !all => continue,
                        None => {}
                    }
                    html.out.push('\n');
                }
                html.out.push_str("</code></pre>\n");
            }
            BlockKind::Table => {
                let Some(table) = &block.table else { continue };
                if block.line != table.first_line.max(first) {
                    continue;
                }
                html.close();
                html_table(&mut html.out, table, |row| touches(row.start, row.end));
            }
            BlockKind::Image => {
                // Its alt text whole, wherever the range cuts it.
                html.close();
                if !block.spans.is_empty() {
                    html.out.push_str("<p>");
                    html_spans(&mut html.out, &block.spans);
                    html.out.push_str("</p>\n");
                }
            }
            BlockKind::Paragraph => {
                if skip_blank(bytes, block.start, block.end) == block.end {
                    html.close();
                    continue;
                }
                html.open_as("p");
                html_spans(&mut html.out, &line_parts(text, block, range));
            }
            BlockKind::Quote => {
                html.open_as("blockquote");
                html_spans(&mut html.out, &line_parts(text, block, range));
            }
            BlockKind::Heading1 | BlockKind::Heading2 => {
                html.close();
                let tag = if block.kind == BlockKind::Heading1 {
                    "h1"
                } else {
                    "h2"
                };
                html.out.push_str(&format!("<{tag}>"));
                html_spans(&mut html.out, &line_parts(text, block, range));
                html.out.push_str(&format!("</{tag}>\n"));
            }
            BlockKind::Bullet | BlockKind::Numbered => {
                if html.open.is_some() {
                    html.close();
                }
                // One level further in only inside an item.
                let level = block.level.min(html.lists.len());
                html.close_lists(level.saturating_add(1));
                if html.lists.len() == level.saturating_add(1)
                    && html.lists.get(level) == Some(&block.kind)
                {
                    html.out.push_str("</li><li>");
                } else {
                    html.close_lists(level);
                    match block.kind {
                        BlockKind::Numbered if block.number != 1 => {
                            html.out
                                .push_str(&format!("<ol start=\"{}\"><li>", block.number));
                        }
                        BlockKind::Numbered => html.out.push_str("<ol><li>"),
                        _ => html.out.push_str("<ul><li>"),
                    }
                    html.lists.push(block.kind);
                }
                html_spans(&mut html.out, &line_parts(text, block, range));
            }
        }
    }
    html.close();
    html.out
}

/// The parts of the line `block` of `text` within its bytes `from..to`,
/// all of them when it lies within.
fn line_parts<'a>(text: &str, block: &'a Block, (from, to): (usize, usize)) -> Cow<'a, [Span]> {
    if block.start >= from && block.end <= to {
        Cow::Borrowed(&block.spans)
    } else {
        Cow::Owned(cut_spans(text, &block.spans, (from, to)))
    }
}

/// The parts of `spans`, of `text`, within its bytes `from..to`: a run
/// shown as written, or code, cut there, any other kept whole; bold,
/// italic, strike-through and a link with the parts of theirs within,
/// gone with none.
fn cut_spans(text: &str, spans: &[Span], (from, to): (usize, usize)) -> Vec<Span> {
    let mut out = Vec::new();
    for s in spans {
        if s.end <= from || s.start >= to {
            continue;
        }
        if s.start >= from && s.end <= to {
            out.push(s.clone());
            continue;
        }
        match s.kind {
            SpanKind::Text | SpanKind::Code => {
                let (start, end) = (s.content_start.max(from), s.content_end.min(to));
                let written = text.get(s.content_start..s.content_end) == Some(s.text.as_str());
                match text.get(start..end).filter(|_| written) {
                    Some("") => {}
                    Some(part) => out.push(Span {
                        text: part.to_string(),
                        start,
                        end,
                        content_start: start,
                        content_end: end,
                        ..s.clone()
                    }),
                    None => out.push(s.clone()),
                }
            }
            _ => {
                let children = cut_spans(text, &s.children, (from, to));
                if !children.is_empty() {
                    out.push(Span {
                        children,
                        ..s.clone()
                    });
                }
            }
        }
    }
    out
}

/// What [`html`] has written and has open: the paragraph or quote, and
/// the kinds of the lists, the outer one first, each with an item open.
#[derive(Default)]
struct Html {
    out: String,
    open: Option<&'static str>,
    lists: Vec<BlockKind>,
}

impl Html {
    fn close_lists(&mut self, keep: usize) {
        while self.lists.len() > keep {
            let kind = self.lists.pop();
            self.out.push_str(if kind == Some(BlockKind::Numbered) {
                "</li></ol>"
            } else {
                "</li></ul>"
            });
            if self.lists.is_empty() {
                self.out.push('\n');
            }
        }
    }

    fn close(&mut self) {
        if let Some(tag) = self.open.take() {
            self.out.push_str(&format!("</{tag}>\n"));
        }
        self.close_lists(0);
    }

    fn open_as(&mut self, tag: &'static str) {
        if self.open == Some(tag) {
            self.out.push_str("<br>");
        } else {
            self.close();
            self.out.push_str(&format!("<{tag}>"));
            self.open = Some(tag);
        }
    }
}

/// `table` as a `<table>`, only its rows `shows` keeps.
fn html_table(out: &mut String, table: &Table, shows: impl Fn(&table::Row) -> bool) {
    let row = |out: &mut String, row: &table::Row, header: bool| {
        out.push_str("<tr>");
        for (c, cell) in row.cells.iter().enumerate() {
            let tag = if header || (c == 0 && table.heading_column) {
                "th"
            } else {
                "td"
            };
            match table.aligns.get(c).copied().unwrap_or(table::Align::None) {
                table::Align::None => out.push_str(&format!("<{tag}>")),
                align => out.push_str(&format!("<{tag} align=\"{}\">", align.name())),
            }
            html_spans(out, &cell.spans);
            out.push_str(&format!("</{tag}>"));
        }
        out.push_str("</tr>");
    };
    out.push_str("<table>");
    if let Some(header) = table.rows.first().filter(|h| shows(h)) {
        out.push_str("<thead>");
        row(&mut *out, header, true);
        out.push_str("</thead>");
    }
    let body: Vec<&table::Row> = table.rows.iter().skip(1).filter(|r| shows(r)).collect();
    if !body.is_empty() {
        out.push_str("<tbody>");
        for r in body {
            row(&mut *out, r, false);
        }
        out.push_str("</tbody>");
    }
    out.push_str("</table>\n");
}

fn html_spans(out: &mut String, spans: &[Span]) {
    for s in spans {
        match s.kind {
            SpanKind::Text => html_escape(out, &s.text),
            SpanKind::Code => {
                out.push_str("<code>");
                html_escape(out, &s.text);
                out.push_str("</code>");
            }
            SpanKind::Link if web_or_mail(&s.url) => {
                out.push_str("<a href=\"");
                html_escape(out, &s.url);
                out.push_str("\">");
                html_spans(out, &s.children);
                out.push_str("</a>");
            }
            SpanKind::Link => html_spans(out, &s.children),
            SpanKind::Bold | SpanKind::Italic | SpanKind::Strike | SpanKind::Underline => {
                let tag = match s.kind {
                    SpanKind::Bold => "strong",
                    SpanKind::Italic => "em",
                    SpanKind::Underline => "u",
                    _ => "del",
                };
                out.push_str(&format!("<{tag}>"));
                html_spans(out, &s.children);
                out.push_str(&format!("</{tag}>"));
            }
            SpanKind::Styled => {
                // Only the tables' own values, never a character of the text.
                let style: Vec<String> = s
                    .colour
                    .map(|c| format!("color:{}", c.css()))
                    .into_iter()
                    .chain(s.size.map(|z| format!("font-size:{}", z.css())))
                    .collect();
                out.push_str(&format!("<span style=\"{}\">", style.join(";")));
                html_spans(out, &s.children);
                out.push_str("</span>");
            }
            SpanKind::Highlight => {
                let ground = s.highlight.unwrap_or(Highlight::Yellow).css();
                out.push_str(&format!("<mark style=\"background:{ground}\">"));
                html_spans(out, &s.children);
                out.push_str("</mark>");
            }
            // Its words alone: a doodle is drawn by the apps, and nothing
            // of its braces is written (ADR 0061).
            SpanKind::Doodle => html_spans(out, &s.children),
            // Its words, not covered: a copy takes them as text (ADR 0062).
            SpanKind::Covered => {
                out.push_str("<span>");
                html_spans(out, &s.children);
                out.push_str("</span>");
            }
        }
    }
}

/// `text` with `&`, `<`, `>`, `"` and `'` written as HTML references.
fn html_escape(out: &mut String, text: &str) {
    for c in text.chars() {
        match c {
            '&' => out.push_str("&amp;"),
            '<' => out.push_str("&lt;"),
            '>' => out.push_str("&gt;"),
            '"' => out.push_str("&quot;"),
            '\'' => out.push_str("&#39;"),
            _ => out.push(c),
        }
    }
}

/// Whether `text` uses any format: a line other than a paragraph line,
/// or bold, italic, strike-through, underline, code, a link, a bracketed
/// span, a highlight, a doodle's span or covered text. An escaped
/// character is none.
pub fn uses(text: &str) -> bool {
    parse(text)
        .iter()
        .any(|b| b.kind != BlockKind::Paragraph || b.spans.iter().any(|s| s.kind != SpanKind::Text))
}

/// `text`, taken as plain text, written so that it reads as itself:
/// [`plain`] of the result is `text`, and it uses no format. For a
/// Transcript or Photo Text put into a formatted text. A `\` goes before
/// a line's mark, every `*`, `` ` ``, `[` and `|`, a `~`, a `+` or a `=`
/// next to another of its kind, a `_` not between two characters that are
/// neither space nor punctuation, and a `\` before ASCII punctuation.
/// With every `|` escaped no line is a table's, so a line's mark is the
/// one it has as a line of its own, and none is covered text.
pub fn escape(text: &str) -> String {
    let bytes = text.as_bytes();
    let mut out = String::new();
    let mut at = 0;
    for block in parse(text) {
        out.push_str(slice(text, at, block.start));
        let mark = match self::block(text, block.start, block.end).0 {
            BlockKind::Paragraph => None,
            BlockKind::Numbered => text
                .get(block.start..)
                .and_then(|rest| rest.find('.'))
                .map(|i| block.start.saturating_add(i)),
            _ => Some(skip_blank(bytes, block.start, block.end)),
        };
        let mut from = block.start;
        for i in block.start..block.end {
            if !text.is_char_boundary(i) {
                continue;
            }
            if Some(i) == mark || needs_escape(text, i, block.start, block.end) {
                out.push_str(slice(text, from, i));
                out.push('\\');
                from = i;
            }
        }
        out.push_str(slice(text, from, block.end));
        at = block.end;
    }
    out
}

/// The tags of `text` as [`text_tags::find`] finds them, but those in
/// code, in a code block, in a link's destination or in a web address
/// ([`autolinks`]).
pub fn tags(text: &str) -> Vec<FoundTag> {
    outside(&literal_ranges(text), text)
}

/// The tags of the plain text `text` as [`text_tags::find`] finds them,
/// but those in a web address ([`plain_autolinks`]).
pub fn plain_tags(text: &str) -> Vec<FoundTag> {
    outside(&plain_autolinks(text), text)
}

fn outside(hidden: &[(usize, usize)], text: &str) -> Vec<FoundTag> {
    // By where they start, each with the farthest end of those up to it:
    // a tag is looked up, not held against every range (obf-1179).
    let mut sorted = hidden.to_vec();
    sorted.sort_unstable();
    let reach: Vec<usize> = sorted
        .iter()
        .scan(0, |far, &(_, b)| {
            *far = b.max(*far);
            Some(*far)
        })
        .collect();
    text_tags::find(text)
        .into_iter()
        .filter(|t| {
            // Those starting before the tag ends; one of them reaches into it.
            let before = sorted.partition_point(|&(a, _)| a < t.end);
            !before
                .checked_sub(1)
                .and_then(|last| reach.get(last))
                .is_some_and(|&far| far > t.start)
        })
        .collect()
}

/// The bare web addresses of the plain text `text`, each drawn as a link
/// and opened as one (#222), as (start, end) in bytes; nothing about
/// them is stored. One starts with `http://` or `https://`, in any case
/// of ASCII letters, not right after an ASCII letter or digit, and an
/// ASCII letter or digit or a character beyond ASCII must follow. It
/// runs up to a space of any kind (Unicode's White_Space), a `<`, a `>`
/// or the end, then, as GitHub's autolinks do, loses its last character
/// while that is one of `.,:;!?`, or a `)` with more `)` than `(` in it.
/// The same as the Dart core's `Markdown.plainAutolinks`.
pub fn plain_autolinks(text: &str) -> Vec<(usize, usize)> {
    let mut found = Vec::new();
    addresses(text, (0, text.len()), &mut found);
    found
}

/// The bare web addresses of the formatted `text` as
/// [`plain_autolinks`] finds them, each within the characters a part
/// shows as written: none in code, in a code block or in a link, its
/// label included.
pub fn autolinks(text: &str) -> Vec<(usize, usize)> {
    match kept(text) {
        Some(read) => read
            .autolinks
            .get_or_init(|| autolinks_in(text, &read.blocks))
            .clone(),
        None => autolinks_in(text, &parse(text)),
    }
}

/// [`autolinks`] of `text`, whose lines are `blocks`.
fn autolinks_in(text: &str, blocks: &[Block]) -> Vec<(usize, usize)> {
    fn walk(text: &str, spans: &[Span], found: &mut Vec<(usize, usize)>) {
        for s in spans {
            match s.kind {
                // An escaped character starts none.
                SpanKind::Text => addresses(text, (s.start, s.end), found),
                SpanKind::Bold
                | SpanKind::Italic
                | SpanKind::Strike
                | SpanKind::Underline
                | SpanKind::Styled
                | SpanKind::Highlight
                | SpanKind::Doodle
                | SpanKind::Covered => walk(text, &s.children, found),
                SpanKind::Code | SpanKind::Link => {}
            }
        }
    }
    let mut found = Vec::new();
    for block in blocks {
        if !block.as_written() {
            walk(text, &block.spans, &mut found);
        }
    }
    found
}

/// Adds the web addresses in the bytes `from..to` of `text` to `found`.
fn addresses(text: &str, (from, to): (usize, usize), found: &mut Vec<(usize, usize)>) {
    let bytes = text.as_bytes();
    let mut i = from;
    while i < to {
        let rest = text.get(i..to).unwrap_or_default();
        let lower = |scheme: &str| {
            rest.get(..scheme.len())
                .is_some_and(|s| s.eq_ignore_ascii_case(scheme))
        };
        let after = if lower("https://") {
            Some(i.saturating_add(8))
        } else if lower("http://") {
            Some(i.saturating_add(7))
        } else {
            None
        };
        let starts = after.filter(|&after| {
            !i.checked_sub(1)
                .and_then(|before| bytes.get(before))
                .is_some_and(u8::is_ascii_alphanumeric)
                && text
                    .get(after..to)
                    .and_then(|r| r.chars().next())
                    .is_some_and(|c| {
                        c.is_ascii_alphanumeric() || (!c.is_ascii() && !c.is_whitespace())
                    })
        });
        let Some(after) = starts else {
            i = i.saturating_add(rest.chars().next().map_or(1, char::len_utf8));
            continue;
        };
        let mut end = text
            .get(after..to)
            .unwrap_or_default()
            .char_indices()
            .find(|&(_, c)| c == '<' || c == '>' || c.is_whitespace())
            .map_or(to, |(k, _)| after.saturating_add(k));
        loop {
            let link = bytes.get(i..end).unwrap_or_default();
            let count = |c: u8| link.iter().filter(|&&b| b == c).count();
            match link.last() {
                Some(b'.' | b',' | b':' | b';' | b'!' | b'?') => end = end.saturating_sub(1),
                Some(b')') if count(b')') > count(b'(') => end = end.saturating_sub(1),
                _ => break,
            }
        }
        found.push((i, end));
        i = end;
    }
}

/// Where `text` holds characters taken as written, so no tag and no box:
/// code, a code block, its fences included, a link's destination, a web
/// address ([`autolinks`]) and an image's line, as (start, end) in bytes.
pub fn literal_ranges(text: &str) -> Vec<(usize, usize)> {
    match kept(text) {
        Some(read) => read
            .literal
            .get_or_init(|| literal_in(text, &read.blocks))
            .clone(),
        None => literal_in(text, &parse(text)),
    }
}

/// [`literal_ranges`] of `text`, whose lines are `blocks`.
fn literal_in(text: &str, blocks: &[Block]) -> Vec<(usize, usize)> {
    fn hide(spans: &[Span], hidden: &mut Vec<(usize, usize)>) {
        for s in spans {
            if s.kind == SpanKind::Code {
                hidden.push((s.start, s.end));
            }
            if s.kind == SpanKind::Link {
                hidden.push((s.content_end, s.end));
            }
            hide(&s.children, hidden);
        }
    }
    let mut hidden = autolinks(text);
    for block in blocks {
        if let Some(code) = &block.code {
            if block.line == code.first_line {
                hidden.push((code.start, code.end));
            }
            continue;
        }
        if block.image.is_some() {
            // Its alt text holds no tag and no box (ADR 0060).
            hidden.push((block.start, block.end));
            continue;
        }
        hide(&block.spans, &mut hidden);
    }
    hidden
}

/// Whether a link to `url` may be opened: a web address, `http://` or
/// `https://`, or an e-mail address, `mailto:`, in any case of ASCII
/// letters, or an app link [`crate::app_link::parse`] reads (#261, ADR
/// 0046). A text may come from another person's Device, so nothing else
/// is opened from it: no file outside the shared folder, no other app's
/// address, no script.
pub fn may_open(url: &str) -> bool {
    web_or_mail(url) || crate::app_link::parse(url).is_some()
}

/// Whether `url` is a web or an e-mail address, which another app can
/// open too.
fn web_or_mail(url: &str) -> bool {
    let lower = url.to_ascii_lowercase();
    lower.starts_with("https://") || lower.starts_with("http://") || lower.starts_with("mailto:")
}

/// The word at the byte offset `offset` of `text`, from where to where:
/// letters, digits and `_`, and `'`, `’` and `-` between them, with a
/// tag's `#` before it. A word ending at `offset` counts. Both are
/// `offset`, on a character's start, when there is none.
pub fn word_at(text: &str, offset: usize) -> (usize, usize) {
    let at = floor(text, offset);
    let after = |i: usize| text.get(i..).and_then(|r| r.chars().next());
    let before = |i: usize| text.get(..i).and_then(|r| r.chars().next_back());
    let word_after = |i: usize| after(i).is_some_and(word);
    let word_before = |i: usize| before(i).is_some_and(word);
    let mut end = at;
    loop {
        match after(end) {
            Some(c) if word(c) => end = end.saturating_add(c.len_utf8()),
            Some(c)
                if joiner(c)
                    && word_before(end)
                    && word_after(end.saturating_add(c.len_utf8())) =>
            {
                end = end.saturating_add(c.len_utf8());
            }
            _ => break,
        }
    }
    let mut start = at;
    loop {
        match before(start) {
            Some(c) if word(c) => start = start.saturating_sub(c.len_utf8()),
            Some(c)
                if joiner(c)
                    && word_after(start)
                    && word_before(start.saturating_sub(c.len_utf8())) =>
            {
                start = start.saturating_sub(c.len_utf8());
            }
            _ => break,
        }
    }
    if start == end {
        return (at, at);
    }
    if start > 0
        && text.as_bytes().get(start.saturating_sub(1)) == Some(&b'#')
        && text_tags::find(text)
            .iter()
            .any(|t| t.start == start.saturating_sub(1))
    {
        start = start.saturating_sub(1);
    }
    (start, end)
}

/// `text` with bold, italic, strike-through, underline, code or covered
/// text (`kind`) put on the selection `start..end`, or taken off when it
/// has it; an error for any other kind.
///
/// A cursor takes the format off the part its content holds the cursor
/// in, puts it on the word at the cursor, or, without a word, puts both
/// marks there with the cursor between them. A selection is taken line
/// by line without the spaces at its ends: when every such piece lies in
/// a part of that kind, marks included, those parts lose their marks;
/// otherwise every piece that does not gets them. Code gets more
/// backticks than any run inside it, and a space inside when it starts
/// or ends with one. The selection keeps what it selected. The lines of
/// a code block and an image stay as they are, and for covered text the
/// lines of a table too, as its `||` would split a cell there (ADR 0062).
pub fn toggle(text: &str, start: usize, end: usize, kind: SpanKind) -> Result<Change> {
    if !matches!(
        kind,
        SpanKind::Bold
            | SpanKind::Italic
            | SpanKind::Strike
            | SpanKind::Underline
            | SpanKind::Code
            | SpanKind::Covered
    ) {
        return Err(Error::Invalid(format!(
            "not bold, italic, strike, underline, code or covered: {}",
            kind.name()
        )));
    }
    let kept =
        |block: &Block| block.as_written() || (kind == SpanKind::Covered && block.table.is_some());
    let (s, e) = ordered(text, start, end);
    let blocks = parse(text);
    if s == e {
        let Some(block) = blocks.get(line_at(text, s)) else {
            return Ok(unchanged(text, s, e));
        };
        if kept(block) {
            return Ok(unchanged(text, s, e));
        }
        if let Some(inside) = deepest(&block.spans, kind, &|span| {
            span.content_start <= s && s <= span.content_end
        }) {
            return Ok(apply(text, unwrap_span(inside), s, e));
        }
        let (from, to) = word_at(text, s);
        if from == to {
            let (open, close) = span_marks(kind, "");
            return Ok(Change {
                text: format!(
                    "{}{open}{close}{}",
                    slice(text, 0, s),
                    slice(text, s, text.len())
                ),
                start: s.saturating_add(open.len()),
                end: s.saturating_add(open.len()),
            });
        }
        return Ok(apply(text, wrap(text, from, to, kind), s, e));
    }
    let pieces: Vec<_> = pieces(text, &blocks, s, e)
        .into_iter()
        .filter(|&(block, _, _)| !kept(block))
        .collect();
    if pieces.is_empty() {
        return Ok(unchanged(text, s, e));
    }
    let within: Vec<Option<&Span>> = pieces
        .iter()
        .map(|&(block, from, to)| {
            deepest(&block.spans, kind, &|span| {
                span.start <= from && to <= span.end
            })
        })
        .collect();
    if within.iter().all(Option::is_some) {
        let edits = within.into_iter().flatten().flat_map(unwrap_span).collect();
        return Ok(apply(text, edits, s, e));
    }
    let edits = pieces
        .iter()
        .zip(&within)
        .filter(|(_, w)| w.is_none())
        .flat_map(|(&(_, from, to), _)| wrap(text, from, to, kind))
        .collect();
    Ok(apply(text, edits, s, e))
}

/// `text` with a link to `url` on the selection `start..end` on its
/// first line, or on the word at a cursor. In a link already, its
/// destination becomes `url`, and a blank `url` takes the link off.
/// Without a word, the link is put at the cursor with `url` as its
/// label, selected. Spaces and control characters in `url` are written
/// %-encoded, `(`, `)` and `\` escaped. A code block's lines and an
/// image stay as they are.
pub fn link(text: &str, start: usize, end: usize, url: &str) -> Change {
    link_labelled(text, start, end, url, None)
}

/// [`link`], with `label` in place of `url` as the label of a link put
/// at a cursor without a word, as "Link to…" puts one (#261).
pub fn link_labelled(
    text: &str,
    start: usize,
    end: usize,
    url: &str,
    label: Option<&str>,
) -> Change {
    let (s, e) = ordered(text, start, end);
    let blocks = parse(text);
    let Some(block) = blocks.get(line_at(text, s)) else {
        return unchanged(text, s, e);
    };
    if block.as_written() {
        return unchanged(text, s, e);
    }
    let e = e.min(block.end);
    let address = trimmed_url(url);
    let destination = destination(address);
    if let Some(inside) = deepest(&block.spans, SpanKind::Link, &|span| {
        span.start <= s && e <= span.end
    }) {
        if destination.is_empty() {
            return apply(text, unwrap_span(inside), s, e);
        }
        let edit = Edit {
            at: inside.content_end,
            remove: inside.end.saturating_sub(inside.content_end),
            insert: format!("]({destination})"),
            after: false,
        };
        return apply(text, vec![edit], s, e);
    }
    if destination.is_empty() {
        return unchanged(text, s, e);
    }
    let (from, to) = if s == e {
        word_at(text, s)
    } else {
        trimmed(text, s, e)
    };
    if from == to {
        // A `]` would end the label.
        let label = escape(label.unwrap_or(address)).replace(']', "\\]");
        return Change {
            text: format!(
                "{}[{label}]({destination}){}",
                slice(text, 0, s),
                slice(text, s, text.len())
            ),
            start: s.saturating_add(1),
            end: s.saturating_add(1).saturating_add(label.len()),
        };
    }
    let edits = vec![
        Edit {
            at: from,
            remove: 0,
            insert: "[".into(),
            after: true,
        },
        Edit {
            at: to,
            remove: 0,
            insert: format!("]({destination})"),
            after: false,
        },
    ];
    apply(text, edits, s, e)
}

/// `text` with the colour `colour` put on the selection `start..end` as a
/// bracketed span, or a colour taken off with `None` (ADR 0059).
///
/// At a cursor, the innermost bracketed span around it that has a colour
/// gets `colour` in place of its own, or loses it; else, putting one on,
/// a span whose `]{…}` holds the cursor gets it, else the word at the
/// cursor, and without a word an empty span goes at the cursor, the
/// cursor in it. A selection is taken line by line without the spaces at
/// its ends: a piece that is a bracketed span, with or without its marks,
/// gets `colour` in place of its own or loses it, and any other piece
/// becomes a span with `colour`; the spans lying within a piece lose
/// their colours. Taking the colour off a piece that holds no span with
/// one takes it off the innermost span around it that has one. A span is
/// written `{.colour .size}`, and one left with neither loses its marks.
/// The selection keeps what it selected. The lines of a code block and
/// an image stay as they are.
pub fn colour(text: &str, start: usize, end: usize, colour: Option<Colour>) -> Change {
    styled_change(text, start, end, Styling::Colour(colour))
}

/// `text` with the size `size` put on the selection `start..end` as a
/// bracketed span, or a size taken off with `None`, as [`colour`] puts on
/// a colour (ADR 0059).
pub fn size(text: &str, start: usize, end: usize, size: Option<Size>) -> Change {
    styled_change(text, start, end, Styling::Size(size))
}

/// The colour and the size the selection `start..end` shows, for the
/// format bars: those of the innermost bracketed spans on the line of
/// `start` whose content holds the selection; `None` for none.
pub fn style_at(text: &str, start: usize, end: usize) -> (Option<Colour>, Option<Size>) {
    fn walk(spans: &[Span], (s, e): (usize, usize), found: &mut Style) {
        for span in spans {
            if span.kind == SpanKind::Text || s < span.content_start || span.content_end < e {
                continue;
            }
            found.0 = span.colour.or(found.0);
            found.1 = span.size.or(found.1);
            walk(&span.children, (s, e), found);
        }
    }
    let (s, e) = ordered(text, start, end);
    let blocks = parsed(text);
    let mut found = (None, None);
    if let Some(block) = blocks.get(line_at(text, s)) {
        walk(&block.spans, (s, e), &mut found);
    }
    found
}

/// `text` with the highlight `highlight` put on the selection
/// `start..end`, or a highlight taken off with `None` (ADR 0059): `==`
/// around it, its colour's `{.name}` after the closing one but for
/// [`Highlight::Yellow`].
///
/// At a cursor, the innermost highlight around it, its marks included,
/// gets `highlight` in place of its own colour, or loses its marks; else,
/// putting one on, the word at the cursor gets it, and without a word an
/// empty highlight goes at the cursor, the cursor in it. A selection is
/// taken line by line without the spaces at its ends: a piece within a
/// highlight, its marks included, changes the innermost highlight around
/// it, which gets `highlight` in place of its own colour or loses its
/// marks, as a highlight is neither split nor put in another by an edit;
/// any other piece gets one, or with `None` stays as it is; the
/// highlights lying within a piece lose their marks. The selection keeps
/// what it selected. The lines of a code block and an image stay as they
/// are.
pub fn highlight(text: &str, start: usize, end: usize, highlight: Option<Highlight>) -> Change {
    let (s, e) = ordered(text, start, end);
    let blocks = parse(text);
    if s == e {
        let Some(block) = blocks.get(line_at(text, s)) else {
            return unchanged(text, s, e);
        };
        if block.as_written() {
            return unchanged(text, s, e);
        }
        if let Some(holder) = deepest(&block.spans, SpanKind::Highlight, &|span| {
            span.start < s && s < span.end
        }) {
            return apply(text, rehighlighted(holder, highlight), s, e);
        }
        let Some(on) = highlight else {
            return unchanged(text, s, e);
        };
        let (from, to) = word_at(text, s);
        if from == to {
            let mark = format!("===={}", highlight_mark(on));
            return Change {
                text: format!("{}{mark}{}", slice(text, 0, s), slice(text, s, text.len())),
                start: s.saturating_add(2),
                end: s.saturating_add(2),
            };
        }
        return apply(text, highlighted_piece(block, from, to, highlight), s, e);
    }
    let edits: Vec<Edit> = pieces(text, &blocks, s, e)
        .into_iter()
        .filter(|(block, _, _)| !block.as_written())
        .flat_map(|(block, from, to)| highlighted_piece(block, from, to, highlight))
        .collect();
    if edits.is_empty() {
        return unchanged(text, s, e);
    }
    apply(text, edits, s, e)
}

/// The colour of the highlight the selection `start..end` shows, for the
/// format bars: that of the innermost highlight on the line of `start`
/// whose content holds the selection; `None` for none.
pub fn highlight_at(text: &str, start: usize, end: usize) -> Option<Highlight> {
    fn walk(spans: &[Span], (s, e): (usize, usize), found: &mut Option<Highlight>) {
        for span in spans {
            if span.kind == SpanKind::Text || s < span.content_start || span.content_end < e {
                continue;
            }
            *found = span.highlight.or(*found);
            walk(&span.children, (s, e), found);
        }
    }
    let (s, e) = ordered(text, start, end);
    let blocks = parsed(text);
    let mut found = None;
    if let Some(block) = blocks.get(line_at(text, s)) {
        walk(&block.spans, (s, e), &mut found);
    }
    found
}

/// The edits that put `highlight` on the piece `from..to` of the line
/// `block`, or take a highlight off with `None`.
fn highlighted_piece(
    block: &Block,
    from: usize,
    to: usize,
    highlight: Option<Highlight>,
) -> Vec<Edit> {
    fn within(
        spans: &[Span],
        (from, to): (usize, usize),
        holder: Option<usize>,
        edits: &mut Vec<Edit>,
    ) {
        for span in spans {
            if span.kind == SpanKind::Highlight
                && Some(span.start) != holder
                && from <= span.start
                && span.end <= to
            {
                edits.extend(unwrap_span(span));
            }
            within(&span.children, (from, to), holder, edits);
        }
    }
    let holder = deepest(&block.spans, SpanKind::Highlight, &|span| {
        span.start <= from && to <= span.end
    });
    let mut edits = Vec::new();
    within(
        &block.spans,
        (from, to),
        holder.map(|h| h.start),
        &mut edits,
    );
    if let Some(holder) = holder {
        edits.extend(rehighlighted(holder, highlight));
        return edits;
    }
    if let Some(on) = highlight {
        edits.push(Edit {
            at: from,
            remove: 0,
            insert: "==".into(),
            after: true,
        });
        edits.push(Edit {
            at: to,
            remove: 0,
            insert: format!("=={}", highlight_mark(on)),
            after: false,
        });
    }
    edits
}

/// The edits that give the highlight `span` the colour `highlight`, its
/// `{…}` after the closing `==` written anew, or take its marks off with
/// `None`.
fn rehighlighted(span: &Span, highlight: Option<Highlight>) -> Vec<Edit> {
    let Some(on) = highlight else {
        return unwrap_span(span);
    };
    // The closing `==` is two bytes.
    vec![Edit {
        at: span.content_end.saturating_add(2),
        remove: span.end.saturating_sub(span.content_end).saturating_sub(2),
        insert: highlight_mark(on),
        after: true,
    }]
}

/// What follows a highlight's closing `==`: nothing for yellow, else
/// `{.name}`.
fn highlight_mark(highlight: Highlight) -> String {
    if highlight == Highlight::Yellow {
        String::new()
    } else {
        format!("{{.{}}}", highlight.name())
    }
}

/// The colour and the size of a bracketed span.
type Style = (Option<Colour>, Option<Size>);

/// A colour or a size to put on, or to take off when it is `None`.
#[derive(Clone, Copy)]
enum Styling {
    Colour(Option<Colour>),
    Size(Option<Size>),
}

impl Styling {
    /// Whether it takes its colour or size off.
    fn off(self) -> bool {
        matches!(self, Styling::Colour(None) | Styling::Size(None))
    }

    /// Whether `span` has a colour, or a size.
    fn has(self, span: &Span) -> bool {
        match self {
            Styling::Colour(_) => span.colour.is_some(),
            Styling::Size(_) => span.size.is_some(),
        }
    }

    /// The style of `span` with it put on, or taken off when [`off`]; of
    /// a new span with `None`.
    ///
    /// [`off`]: Styling::off
    fn onto(self, span: Option<&Span>) -> Style {
        let (colour, size) = span.map_or((None, None), |s| (s.colour, s.size));
        match self {
            Styling::Colour(to) => (to, size),
            Styling::Size(to) => (colour, to),
        }
    }

    /// The style of `span` with its colour, or its size, taken off.
    fn without(self, span: &Span) -> Style {
        match self {
            Styling::Colour(_) => (None, span.size),
            Styling::Size(_) => (span.colour, None),
        }
    }
}

fn styled_change(text: &str, start: usize, end: usize, styling: Styling) -> Change {
    let (s, e) = ordered(text, start, end);
    let blocks = parse(text);
    if s == e {
        let Some(block) = blocks.get(line_at(text, s)) else {
            return unchanged(text, s, e);
        };
        if block.as_written() {
            return unchanged(text, s, e);
        }
        let around = |span: &Span| span.start < s && s < span.end;
        if let Some(holder) = deepest(&block.spans, SpanKind::Styled, &|span| {
            around(span) && styling.has(span)
        }) {
            return apply(text, restyled(holder, styling.onto(Some(holder))), s, e);
        }
        if styling.off() {
            return unchanged(text, s, e);
        }
        if let Some(marked) = deepest(&block.spans, SpanKind::Styled, &|span| {
            around(span) && s > span.content_end
        }) {
            return apply(text, restyled(marked, styling.onto(Some(marked))), s, e);
        }
        let (from, to) = word_at(text, s);
        if from == to {
            let mark = format!("[]{}", attributes(styling.onto(None)));
            return Change {
                text: format!("{}{mark}{}", slice(text, 0, s), slice(text, s, text.len())),
                start: s.saturating_add(1),
                end: s.saturating_add(1),
            };
        }
        return apply(text, styled_piece(block, from, to, styling), s, e);
    }
    let edits: Vec<Edit> = pieces(text, &blocks, s, e)
        .into_iter()
        .filter(|(block, _, _)| !block.as_written())
        .flat_map(|(block, from, to)| styled_piece(block, from, to, styling))
        .collect();
    if edits.is_empty() {
        return unchanged(text, s, e);
    }
    apply(text, edits, s, e)
}

/// The edits that put `styling` on the piece `from..to` of the line
/// `block`, or take it off.
fn styled_piece(block: &Block, from: usize, to: usize, styling: Styling) -> Vec<Edit> {
    fn within(
        spans: &[Span],
        (from, to): (usize, usize),
        fit: Option<usize>,
        styling: Styling,
        edits: &mut Vec<Edit>,
    ) {
        for span in spans {
            if span.kind == SpanKind::Styled
                && Some(span.start) != fit
                && from <= span.start
                && span.end <= to
                && styling.has(span)
            {
                edits.extend(restyled(span, styling.without(span)));
            }
            within(&span.children, (from, to), fit, styling, edits);
        }
    }
    let fit = deepest(&block.spans, SpanKind::Styled, &|span| {
        span.start <= from && to <= span.end && from <= span.content_start && span.content_end <= to
    });
    let mut edits = Vec::new();
    within(
        &block.spans,
        (from, to),
        fit.map(|f| f.start),
        styling,
        &mut edits,
    );
    if let Some(fit) = fit {
        edits.extend(restyled(fit, styling.onto(Some(fit))));
        return edits;
    }
    if !styling.off() {
        edits.push(Edit {
            at: from,
            remove: 0,
            insert: "[".into(),
            after: true,
        });
        edits.push(Edit {
            at: to,
            remove: 0,
            insert: format!("]{}", attributes(styling.onto(None))),
            after: false,
        });
        return edits;
    }
    if !edits.is_empty() {
        return edits;
    }
    deepest(&block.spans, SpanKind::Styled, &|span| {
        span.start <= from && to <= span.end && styling.has(span)
    })
    .map(|holder| restyled(holder, styling.without(holder)))
    .unwrap_or_default()
}

/// The edits that give the bracketed span `span` the colour and the size
/// of `style`, its `{…}` written anew, or take its marks off when it has
/// neither.
fn restyled(span: &Span, style: Style) -> Vec<Edit> {
    if style.0.is_none() && style.1.is_none() {
        return unwrap_span(span);
    }
    // The `]` is one byte.
    vec![Edit {
        at: span.content_end.saturating_add(1),
        remove: span.end.saturating_sub(span.content_end).saturating_sub(1),
        insert: attributes(style),
        after: true,
    }]
}

/// The `{…}` of a bracketed span of `style`: the colour first.
fn attributes((colour, size): Style) -> String {
    let names: Vec<String> = colour
        .map(|c| format!(".{}", c.name()))
        .into_iter()
        .chain(size.map(|z| format!(".{}", z.mark())))
        .collect();
    format!("{{{}}}", names.join(" "))
}

/// `text` with every line the selection `start..end` touches made a
/// `kind` line, or made paragraph lines when they all are of `kind`
/// already. A selection ending at a line's start leaves that line out.
/// The old mark goes and the new one comes at the line's start, an item
/// keeping how far in it is; numbered items count on from one of their
/// level right above, or from 1. A cursor in a line's mark goes after
/// the new one. A table's, a code block's and an image's lines stay as
/// they are, and [`BlockKind::Table`], [`BlockKind::Code`] and
/// [`BlockKind::Image`] change nothing; [`code_block`] makes one.
pub fn toggle_line(text: &str, start: usize, end: usize, kind: BlockKind) -> Change {
    let (s, e) = ordered(text, start, end);
    if matches!(kind, BlockKind::Table | BlockKind::Code | BlockKind::Image) {
        return unchanged(text, s, e);
    }
    let bytes = text.as_bytes();
    let blocks = parse(text);
    let (first, last) = touched(text, &blocks, s, e);
    let Some(lines) = blocks.get(first..=last) else {
        return unchanged(text, s, e);
    };
    // A table's, a code block's and an image's lines stay their own.
    let lines: Vec<&Block> = lines
        .iter()
        .filter(|b| {
            !matches!(
                b.kind,
                BlockKind::Table | BlockKind::Code | BlockKind::Image
            )
        })
        .collect();
    let target = if kind != BlockKind::Paragraph && lines.iter().all(|b| b.kind == kind) {
        BlockKind::Paragraph
    } else {
        kind
    };
    let mut next = [0, 1, 2].map(|level| match number_after(&blocks, first, level) {
        0 => 1,
        n => n,
    });
    let mut edits = Vec::new();
    for b in lines {
        let listed = b.kind.listed();
        let level = if listed { b.level } else { 0 };
        let lead = if listed {
            slice(text, b.start, skip_blank(bytes, b.start, b.end))
        } else {
            ""
        };
        let prefix = match target {
            BlockKind::Paragraph | BlockKind::Table | BlockKind::Code | BlockKind::Image => {
                String::new()
            }
            BlockKind::Heading1 => "# ".into(),
            BlockKind::Heading2 => "## ".into(),
            BlockKind::Quote => "> ".into(),
            BlockKind::Bullet => format!("{lead}- "),
            BlockKind::Numbered => {
                let mut n = 1;
                if let Some(counter) = next.get_mut(level) {
                    n = *counter;
                    *counter = (*counter).saturating_add(1);
                }
                format!("{lead}{n}. ")
            }
        };
        // The levels further in count anew under it.
        for counter in next.iter_mut().skip(level.saturating_add(1)) {
            *counter = 1;
        }
        if target == BlockKind::Paragraph && b.kind == BlockKind::Paragraph {
            continue;
        }
        let mark_end = if b.kind == BlockKind::Paragraph {
            skip_blank(bytes, b.start, b.end)
        } else {
            b.content_start
        };
        if slice(text, b.start, mark_end) == prefix {
            continue;
        }
        edits.push(Edit {
            at: b.start,
            remove: mark_end.saturating_sub(b.start),
            insert: prefix,
            after: true,
        });
    }
    apply(text, edits, s, e)
}

/// `text` with every item the selection `start..end` touches one level
/// in, or one level out with `out` (obf-1187); other lines stay as they
/// are. An item goes in under the item of its level above it, its start
/// under that one's words, as CommonMark nests it, and only up to the
/// third level; the first item of a list, or of the items under another,
/// stays. An item goes out to where the item it is in starts. The items
/// further in under one that moves go along, each under the words of the
/// item it is in, so the list keeps its shape. A numbered item that moves
/// and is then the first of its level is numbered 1. The selection moves
/// along.
pub fn indent(text: &str, start: usize, end: usize, out: bool) -> Change {
    let (s, e) = ordered(text, start, end);
    let bytes = text.as_bytes();
    let blocks = parse(text);
    let (first, last) = touched(text, &blocks, s, e);
    // The indent each item that moves gets, by its line, and the lines of
    // those that move by themselves rather than along.
    let mut leads: HashMap<usize, String> = HashMap::new();
    let mut own = Vec::new();
    let mut edits = Vec::new();
    for (i, b) in blocks.iter().enumerate().skip(first) {
        if !b.kind.listed() {
            if i > last {
                break;
            }
            continue;
        }
        let parent = b
            .level
            .checked_sub(1)
            .and_then(|level| item_above(&blocks, i, level));
        let along = parent.and_then(|p| leads.get(&p.line).cloned());
        let lead = match (parent, along.as_deref()) {
            // Along with the item it is in.
            (Some(p), Some(moved)) => Some(format!("{moved}{}", under(text, p))),
            _ if i > last => break,
            (parent, _) if out => parent.map(|p| lead_of(text, p).to_string()),
            _ if b.level < 2 => item_above(&blocks, i, b.level)
                .filter(|sibling| sibling.level == b.level)
                .map(|sibling| format!("{}{}", lead_of(text, sibling), under(text, sibling))),
            _ => None,
        };
        let Some(lead) = lead else {
            continue;
        };
        let lead_end = skip_blank(bytes, b.start, b.end);
        let same = slice(text, b.start, lead_end) == lead;
        leads.insert(i, lead.clone());
        if same {
            continue;
        }
        if along.is_none() {
            own.push(i);
        }
        edits.push(Edit {
            at: b.start,
            remove: lead_end.saturating_sub(b.start),
            insert: lead,
            after: true,
        });
    }
    let moved = apply(text, edits, s, e);
    // A numbered item now the first of its level counts from 1.
    let now = parse(&moved.text);
    let bytes = moved.text.as_bytes();
    let mut numbers = Vec::new();
    for line in own {
        let Some(b) = now.get(line) else {
            continue;
        };
        if b.kind != BlockKind::Numbered || number_after(&now, line, b.level) != 0 {
            continue;
        }
        let digits = skip_blank(bytes, b.start, b.end);
        let dot = digits.saturating_add(
            bytes
                .get(digits..b.end)
                .unwrap_or_default()
                .iter()
                .take_while(|c| c.is_ascii_digit())
                .count(),
        );
        if slice(&moved.text, digits, dot) == "1" {
            continue;
        }
        numbers.push(Edit {
            at: digits,
            remove: dot.saturating_sub(digits),
            insert: "1".into(),
            after: true,
        });
    }
    if numbers.is_empty() {
        return moved;
    }
    apply(&moved.text, numbers, moved.start, moved.end)
}

/// The nearest item above the line `line` of `blocks` whose level is
/// `level` or less, only items further in between; `None` when a line
/// that is no item comes first.
fn item_above(blocks: &[Block], line: usize, level: usize) -> Option<&Block> {
    for b in blocks.get(..line).unwrap_or_default().iter().rev() {
        if !b.kind.listed() {
            return None;
        }
        if b.level <= level {
            return Some(b);
        }
    }
    None
}

/// The spaces and tabs `item` of `text` starts with.
fn lead_of<'t>(text: &'t str, item: &Block) -> &'t str {
    slice(
        text,
        item.start,
        skip_blank(text.as_bytes(), item.start, item.end),
    )
}

/// What puts an item under the words of `item` of `text` after its lead:
/// a space for each character of its mark and the spaces after it, a tab
/// kept a tab, two at least.
fn under(text: &str, item: &Block) -> String {
    let bytes = text.as_bytes();
    let from = skip_blank(bytes, item.start, item.end);
    let mut out = String::new();
    let mut width: usize = 0;
    for &c in bytes.get(from..item.content_start).unwrap_or_default() {
        let tab = c == b'\t';
        out.push(if tab { '\t' } else { ' ' });
        width = width.saturating_add(if tab { 4 } else { 1 });
    }
    while width < 2 {
        out.push(' ');
        width = width.saturating_add(1);
    }
    out
}

/// `text` with the lines the selection `start..end` touches put into a
/// fenced code block, or, when they all are lines of one block, that
/// block's fences taken off. A selection ending at a line's start leaves
/// that line out; a code block or a table it touches goes in whole. The
/// fences are backticks, more than any run of them inside and at least
/// three, on lines of their own with the text's first kind of line
/// break, `\n` when there is none. At an empty line the block is empty,
/// the cursor in it. The selection keeps what it selected.
pub fn code_block(text: &str, start: usize, end: usize) -> Change {
    let (s, e) = ordered(text, start, end);
    let blocks = parse(text);
    let (first, last) = touched(text, &blocks, s, e);
    let (Some(top), Some(bottom)) = (blocks.get(first), blocks.get(last)) else {
        return unchanged(text, s, e);
    };
    if let (Some(code), Some(other)) = (&top.code, &bottom.code)
        && Arc::ptr_eq(code, other)
    {
        return unfence(text, &blocks, code, s, e);
    }
    let first = top
        .table
        .as_ref()
        .map(|t| t.first_line)
        .or(top.code.as_ref().map(|c| c.first_line))
        .unwrap_or(first);
    let last = bottom
        .table
        .as_ref()
        .map(|t| t.last_line)
        .or(bottom.code.as_ref().map(|c| c.last_line))
        .unwrap_or(last);
    let (Some(top), Some(bottom)) = (blocks.get(first), blocks.get(last)) else {
        return unchanged(text, s, e);
    };
    let (from, to) = (top.start, bottom.end);
    let br = table::first_break(text);
    let (mut longest, mut run) = (0_usize, 0_usize);
    for c in slice(text, from, to).bytes() {
        run = if c == b'`' { run.saturating_add(1) } else { 0 };
        longest = longest.max(run);
    }
    let fence = "`".repeat(if longest < 3 {
        3
    } else {
        longest.saturating_add(1)
    });
    if from == to {
        let cursor = from.saturating_add(fence.len()).saturating_add(br.len());
        return Change {
            text: format!(
                "{}{fence}{br}{br}{fence}{}",
                slice(text, 0, from),
                slice(text, from, text.len())
            ),
            start: cursor,
            end: cursor,
        };
    }
    let edits = vec![
        Edit {
            at: from,
            remove: 0,
            insert: format!("{fence}{br}"),
            after: true,
        },
        Edit {
            at: to,
            remove: 0,
            insert: format!("{br}{fence}"),
            after: false,
        },
    ];
    apply(text, edits, s, e)
}

/// `text` with the fences of `code` taken off, each with the line break
/// between it and the content; a block without content goes whole.
fn unfence(text: &str, blocks: &[Block], code: &CodeBlock, s: usize, e: usize) -> Change {
    let last = if code.closed {
        code.last_line.saturating_sub(1)
    } else {
        code.last_line
    };
    let content = blocks
        .get(code.first_line.saturating_add(1))
        .zip(blocks.get(last))
        .filter(|_| last > code.first_line)
        .map(|(a, b)| (a.start, b.end));
    let Some((content_start, content_end)) = content else {
        let edit = Edit {
            at: code.start,
            remove: code.end.saturating_sub(code.start),
            insert: String::new(),
            after: false,
        };
        return apply(text, vec![edit], s, e);
    };
    let mut edits = vec![Edit {
        at: code.start,
        remove: content_start.saturating_sub(code.start),
        insert: String::new(),
        after: true,
    }];
    if code.end > content_end {
        edits.push(Edit {
            at: content_end,
            remove: code.end.saturating_sub(content_end),
            insert: String::new(),
            after: false,
        });
    }
    apply(text, edits, s, e)
}

/// Whether a shortcut ends at the byte offset `cursor` of `text`: a
/// line's mark with its space typed just before it, such as "# ", "- "
/// or "1. ", or the closing mark of bold, italic, strike-through,
/// underline, code, a link, a bracketed span, a highlight, its `{…}`
/// when it has one, or covered text, or a code block's closing fence. A
/// plain text becomes formatted when one is typed.
pub fn shortcut_at(text: &str, cursor: usize) -> bool {
    let at = floor(text, cursor);
    let blocks = parsed(text);
    let Some(block) = blocks.get(line_at(text, at)) else {
        return false;
    };
    if let Some(code) = &block.code {
        if !code.closed || block.line != code.last_line {
            return false;
        }
        let bytes = text.as_bytes();
        let mark = code.fence.as_bytes().first().copied();
        let mut end = skip_blank(bytes, block.start, block.end);
        while end < block.end && bytes.get(end).copied() == mark {
            end = end.saturating_add(1);
        }
        return at == end;
    }
    if block.kind != BlockKind::Paragraph
        && at == block.content_start
        && at > block.start
        && text
            .as_bytes()
            .get(at.saturating_sub(1))
            .is_some_and(|&c| blank(c))
    {
        return true;
    }
    fn ends(spans: &[Span], at: usize) -> bool {
        spans
            .iter()
            .any(|s| (s.kind != SpanKind::Text && s.end == at) || ends(&s.children, at))
    }
    ends(&block.spans, at)
}

/// `text` with every task list item of GFM on the lines the selection
/// `start..end` touches made an item with a box (#263): a bulleted or
/// numbered item whose content starts with `[ ]`, `[x]` or `[X]` and a
/// space gets ☐ for `[ ]` and ✅ for the others in place of those three
/// characters. A selection ending at a line's start leaves that line
/// out. A code block's and a table's lines are no items, so they stay as
/// they are. The selection keeps what it selected, a cursor right after
/// a mark going after its glyph. Both glyphs are three bytes, as the
/// marks are, so no offset after them moves.
pub fn task_boxes(text: &str, start: usize, end: usize) -> Change {
    let (s, e) = ordered(text, start, end);
    let blocks = parsed(text);
    let (first, last) = touched(text, &blocks, s, e);
    let edits: Vec<Edit> = blocks
        .get(first..=last)
        .unwrap_or_default()
        .iter()
        .filter_map(|b| {
            task_mark(text, b).map(|glyph| Edit {
                at: b.content_start,
                remove: 3,
                insert: glyph.to_string(),
                after: true,
            })
        })
        .collect();
    if edits.is_empty() {
        return unchanged(text, s, e);
    }
    apply(text, edits, s, e)
}

/// The glyph of the box a task list item `block` of `text` becomes, or
/// `None` when it is none.
fn task_mark(text: &str, block: &Block) -> Option<&'static str> {
    let at = block.content_start;
    if !block.kind.listed() || at.saturating_add(4) > block.end {
        return None;
    }
    match text.as_bytes().get(at..at.saturating_add(4))? {
        [b'[', b' ', b']', b' '] => Some("☐"),
        [b'[', b'x' | b'X', b']', b' '] => Some("✅"),
        _ => None,
    }
}

/// `text`, a formatted text as it shows ([`crate::text_boxes::shown`]),
/// with each bulleted or numbered item whose content starts with a box
/// and a space written as a task list item of GFM (#263), so another
/// Markdown app reads it: ☐ as `[ ]`, ✅ as `[x]`, and ❌ as `[x]` with
/// the rest of its content struck through, `~~` around it without the
/// spaces at its ends, unless it is one strike-through already or empty.
/// Any other box, a code block's lines and a table's stay as they are.
pub fn task_lists(text: &str) -> String {
    let bytes = text.as_bytes();
    let mut edits = Vec::new();
    let mark = |at: usize, insert: &str| Edit {
        at,
        remove: 3,
        insert: insert.to_string(),
        after: false,
    };
    let around = |at: usize| Edit {
        at,
        remove: 0,
        insert: "~~".to_string(),
        after: false,
    };
    for b in parse(text) {
        let at = b.content_start;
        if !b.kind.listed()
            || at.saturating_add(4) > b.end
            || bytes.get(at.saturating_add(3)) != Some(&b' ')
        {
            continue;
        }
        match slice(text, at, at.saturating_add(3)) {
            "☐" => edits.push(mark(at, "[ ]")),
            "✅" => edits.push(mark(at, "[x]")),
            "❌" => {
                edits.push(mark(at, "[x]"));
                let from = skip_blank(bytes, at.saturating_add(4), b.end);
                let mut to = b.end;
                while to > from && bytes.get(to.saturating_sub(1)).is_some_and(|&c| blank(c)) {
                    to = to.saturating_sub(1);
                }
                let struck = b
                    .spans
                    .iter()
                    .any(|s| s.kind == SpanKind::Strike && s.start == from && s.end == to);
                if from < to && !struck {
                    edits.push(around(from));
                    edits.push(around(to));
                }
            }
            _ => {}
        }
    }
    if edits.is_empty() {
        return text.to_string();
    }
    apply(text, edits, 0, 0).text
}

/// What Enter does in a list item of `text` (obf-1186): the selection
/// `start..end` replaced by a line break and the next item's mark, the
/// cursor after it; `None` where Enter puts in a line break alone. The
/// next item has the indent, the mark and the spaces after it as
/// written, a numbered one the number after the one the item shows, and
/// in a quote, `> - a`, the quote's marks in front, a numbered item there
/// the number after the written one. An item whose content starts with a
/// box ([`text_boxes::box_end`]) gives the next one a ☐ and a space when
/// the cursor is after the box. The words after the cursor go into the
/// next item, the blanks in front of them dropped. Enter in an empty
/// item, its mark and its box alone, ends the list: they go, the line
/// stays, empty but for a quote's marks, the cursor on it; an empty item
/// further in goes one level out instead ([`indent`], obf-1187). A
/// selection over more than one line, a cursor before an item's content
/// or inside its box, a line of a code block, a line that is no item and
/// a number past nine digits give `None`. The line break is the text's
/// first kind, `\n` when it has none. The same in both cores
/// (`markdown.dart`), the offsets in bytes.
pub fn enter(text: &str, start: usize, end: usize) -> Option<Change> {
    let (s, e) = ordered(text, start, end);
    let bytes = text.as_bytes();
    // The cursor's line read alone first: a long text is parsed only for
    // a line that is an item.
    let breaks = |c: &u8| *c == b'\n' || *c == b'\r';
    let line_start = bytes
        .get(..s)?
        .iter()
        .rposition(breaks)
        .map_or(0, |at| at.saturating_add(1));
    let line_end = bytes
        .get(s..)?
        .iter()
        .position(breaks)
        .map_or(text.len(), |at| s.saturating_add(at));
    if e > line_end {
        return None;
    }
    let mut from = line_start;
    let mut read = block(text, from, line_end);
    let quoted = read.0 == BlockKind::Quote;
    while read.0 == BlockKind::Quote {
        from = read.3;
        read = block(text, from, line_end);
    }
    let (kind, _, written, content) = read;
    if !kind.listed() {
        return None;
    }
    let blocks = parsed(text);
    let line = blocks.get(line_at(text, s))?;
    let expected = if quoted { BlockKind::Quote } else { kind };
    if line.kind != expected {
        return None;
    }
    let box_end = text_boxes::box_end(text, content);
    let head = box_end.map_or(content, |at| skip_blank(bytes, at, line_end));
    if skip_blank(bytes, head, line_end) == line_end {
        if s < content {
            return None;
        }
        if !quoted && line.level > 0 {
            return Some(indent(text, s, s, true));
        }
        let out = format!("{}{}", text.get(..from)?, text.get(line_end..)?);
        return Some(Change {
            text: out,
            start: from,
            end: from,
        });
    }
    if s < content || box_end.is_some_and(|at| s > content && s < at) {
        return None;
    }
    let indent = skip_blank(bytes, from, line_end);
    let mut mark = slice(text, line_start, content).to_string();
    if kind == BlockKind::Numbered {
        let shown = if quoted { written } else { line.number };
        let next = shown.saturating_add(1);
        if next > 999_999_999 {
            return None;
        }
        let digits = indent.saturating_add(
            bytes
                .get(indent..line_end)?
                .iter()
                .take_while(|c| c.is_ascii_digit())
                .count(),
        );
        mark = format!(
            "{}{next}{}",
            slice(text, line_start, indent),
            slice(text, digits, content)
        );
    }
    if box_end.is_some_and(|at| s >= at) {
        mark.push(BoxState::Open.glyph());
        mark.push(' ');
    }
    let put = format!("{}{mark}", table::first_break(text));
    let rest = skip_blank(bytes, e, line_end);
    let out = format!("{}{put}{}", text.get(..s)?, text.get(rest..)?);
    let cursor = s.saturating_add(put.len());
    Some(Change {
        text: out,
        start: cursor,
        end: cursor,
    })
}

/// What Backspace does at the byte offset `at` of `text` when it is where
/// an item's words start, right after its mark (obf-1187): the bullet or
/// number taken off with the spaces and tabs in front of it and after
/// it, the words staying as a paragraph line, the cursor where the mark
/// began; an item in a quote, `> - a`, keeps the quote's marks. A box at
/// the start of the words stays with them. `None` anywhere else, where
/// Backspace deletes as it does: elsewhere in an item, on a line of a
/// code block or a table, on an image's line, on a line that is no item,
/// and on `1)`, which shows as written. The same in both cores
/// (`markdown.dart`).
pub fn unlist(text: &str, at: usize) -> Option<Change> {
    let a = floor(text, at);
    let bytes = text.as_bytes();
    let breaks = |c: &u8| *c == b'\n' || *c == b'\r';
    let line_start = bytes
        .get(..a)?
        .iter()
        .rposition(breaks)
        .map_or(0, |at| at.saturating_add(1));
    let line_end = bytes
        .get(a..)?
        .iter()
        .position(breaks)
        .map_or(text.len(), |at| a.saturating_add(at));
    let mut from = line_start;
    let mut read = block(text, from, line_end);
    let quoted = read.0 == BlockKind::Quote;
    while read.0 == BlockKind::Quote {
        from = read.3;
        read = block(text, from, line_end);
    }
    let (kind, _, _, content) = read;
    if !kind.listed() || a != content {
        return None;
    }
    let blocks = parsed(text);
    let line = blocks.get(line_at(text, a))?;
    let expected = if quoted { BlockKind::Quote } else { kind };
    if line.kind != expected {
        return None;
    }
    Some(Change {
        text: format!("{}{}", text.get(..from)?, text.get(content..)?),
        start: from,
        end: from,
    })
}

/// `text` from `start` to `end`, empty where they are no character
/// boundaries.
fn slice(text: &str, start: usize, end: usize) -> &str {
    text.get(start..end).unwrap_or_default()
}

fn unchanged(text: &str, s: usize, e: usize) -> Change {
    Change {
        text: text.to_string(),
        start: s,
        end: e,
    }
}

/// `offset` within `text`, moved back to a character's start.
fn floor(text: &str, offset: usize) -> usize {
    let mut at = offset.min(text.len());
    while !text.is_char_boundary(at) {
        at = at.saturating_sub(1);
    }
    at
}

fn ordered(text: &str, start: usize, end: usize) -> (usize, usize) {
    let (a, b) = (floor(text, start), floor(text, end));
    if a <= b { (a, b) } else { (b, a) }
}

/// The line the byte offset `offset` of `text` lies on, as [`parse`]
/// counts lines: a cursor between the `\r` and the `\n` of a line break
/// is still on the line before. An offset past the text is taken as its
/// end.
pub fn line_at(text: &str, offset: usize) -> usize {
    let bytes = text.as_bytes();
    let stop = offset.min(bytes.len());
    let mut line: usize = 0;
    let mut i = 0;
    while i < stop {
        let Some(&byte) = bytes.get(i) else {
            break;
        };
        match byte {
            b'\r' if bytes.get(i.saturating_add(1)) == Some(&b'\n') => {
                if i.saturating_add(1) < stop {
                    line = line.saturating_add(1);
                }
                i = i.saturating_add(1);
            }
            b'\n' | b'\r' => line = line.saturating_add(1),
            _ => {}
        }
        i = i.saturating_add(1);
    }
    line
}

/// The lines of `text` as offsets, from the first character to the line
/// break: split at `\n`, `\r\n` and a lone `\r`.
fn lines(text: &str) -> Vec<(usize, usize)> {
    let bytes = text.as_bytes();
    let mut lines = Vec::new();
    let (mut start, mut i) = (0, 0);
    while let Some(&c) = bytes.get(i) {
        if c != b'\n' && c != b'\r' {
            i = i.saturating_add(1);
            continue;
        }
        lines.push((start, i));
        let pair = c == b'\r' && bytes.get(i.saturating_add(1)) == Some(&b'\n');
        i = i.saturating_add(if pair { 2 } else { 1 });
        start = i;
    }
    lines.push((start, bytes.len()));
    lines
}

fn blank(c: u8) -> bool {
    c == b' ' || c == b'\t'
}

fn skip_blank(bytes: &[u8], mut at: usize, end: usize) -> usize {
    while at < end && bytes.get(at).is_some_and(|&c| blank(c)) {
        at = at.saturating_add(1);
    }
    at
}

/// The run of backticks or tildes a fence `start..end` is written with,
/// and where it ends: up to three spaces, at least three of one of them;
/// a run of backticks with no backtick after it. None when the line is
/// no fence.
fn fence_at(text: &str, start: usize, end: usize) -> Option<(&str, usize)> {
    let bytes = text.as_bytes();
    let mut at = start;
    while at < end && at.saturating_sub(start) < 4 && bytes.get(at) == Some(&b' ') {
        at = at.saturating_add(1);
    }
    if at.saturating_sub(start) > 3 || at >= end {
        return None;
    }
    let c = *bytes.get(at)?;
    if c != b'`' && c != b'~' {
        return None;
    }
    let mut to = at;
    while to < end && bytes.get(to) == Some(&c) {
        to = to.saturating_add(1);
    }
    if to.saturating_sub(at) < 3 || (c == b'`' && slice(text, to, end).contains('`')) {
        return None;
    }
    Some((slice(text, at, to), to))
}

/// The code block whose opening fence is the line `first` of `lines`:
/// up to the first line that closes it, a fence of its character at
/// least as long with only spaces and tabs after it, or to the last line.
fn code_at(text: &str, lines: &[(usize, usize)], first: usize) -> Option<CodeBlock> {
    let &(start, end) = lines.get(first)?;
    let (fence, after) = fence_at(text, start, end)?;
    let bytes = text.as_bytes();
    let closes = |&(s, e): &(usize, usize)| {
        fence_at(text, s, e).is_some_and(|(f, to)| {
            f.as_bytes().first() == fence.as_bytes().first()
                && f.len() >= fence.len()
                && skip_blank(bytes, to, e) == e
        })
    };
    let close = (first.saturating_add(1)..lines.len()).find(|&i| lines.get(i).is_some_and(closes));
    let last = close.unwrap_or(lines.len().saturating_sub(1));
    Some(CodeBlock {
        start,
        end: lines.get(last)?.1,
        first_line: first,
        last_line: last,
        fence: fence.to_string(),
        info: slice(text, after, end)
            .trim_matches([' ', '\t'])
            .to_string(),
        closed: close.is_some(),
    })
}

/// The blocks of the lines of `code`, each with the code block; a line of
/// its content one part shown as written.
fn code_blocks(text: &str, code: CodeBlock, lines: &[(usize, usize)]) -> Vec<Block> {
    let code = Arc::new(code);
    (code.first_line..=code.last_line)
        .map(|i| {
            let (start, end) = lines.get(i).copied().unwrap_or_default();
            let spans = if code.is_fence(i) || start == end {
                Vec::new()
            } else {
                vec![Span::literal(text, start, end)]
            };
            Block {
                kind: BlockKind::Code,
                line: i,
                level: 0,
                number: 0,
                start,
                end,
                content_start: start,
                spans,
                table: None,
                row: None,
                code: Some(Arc::clone(&code)),
                image: None,
            }
        })
        .collect()
}

/// A line's kind, how far in an item is written, spaces counting one and
/// a tab four, the number written for a numbered item and where its
/// content starts.
fn block(text: &str, start: usize, end: usize) -> (BlockKind, usize, u64, usize) {
    let bytes = text.as_bytes();
    let byte = |i: usize| bytes.get(i).copied().unwrap_or(0);
    let mut at = start;
    let mut width: usize = 0;
    while at < end && blank(byte(at)) {
        width = width.saturating_add(if byte(at) == b'\t' { 4 } else { 1 });
        at = at.saturating_add(1);
    }
    let ends_mark = |i: usize| i == end || blank(byte(i));
    if at < end && width <= 3 {
        let c = byte(at);
        if c == b'#' {
            let mut hashes = 1;
            while at.saturating_add(hashes) < end && byte(at.saturating_add(hashes)) == b'#' {
                hashes = hashes.saturating_add(1);
            }
            if hashes <= 2 && ends_mark(at.saturating_add(hashes)) {
                let kind = if hashes == 1 {
                    BlockKind::Heading1
                } else {
                    BlockKind::Heading2
                };
                return (
                    kind,
                    0,
                    0,
                    skip_blank(bytes, at.saturating_add(hashes), end),
                );
            }
        }
        if c == b'>' {
            let content = if at.saturating_add(1) < end && blank(byte(at.saturating_add(1))) {
                at.saturating_add(2)
            } else {
                at.saturating_add(1)
            };
            return (BlockKind::Quote, 0, 0, content);
        }
    }
    if at < end && matches!(byte(at), b'-' | b'*' | b'+') && ends_mark(at.saturating_add(1)) {
        return (
            BlockKind::Bullet,
            width,
            0,
            skip_blank(bytes, at.saturating_add(1), end),
        );
    }
    let mut digits = 0;
    while at.saturating_add(digits) < end && byte(at.saturating_add(digits)).is_ascii_digit() {
        digits = digits.saturating_add(1);
    }
    if (1..=9).contains(&digits)
        && at.saturating_add(digits) < end
        && byte(at.saturating_add(digits)) == b'.'
        && ends_mark(at.saturating_add(digits).saturating_add(1))
    {
        let number = slice(text, at, at.saturating_add(digits))
            .parse()
            .unwrap_or(0);
        let content = skip_blank(bytes, at.saturating_add(digits).saturating_add(1), end);
        return (BlockKind::Numbered, width, number, content);
    }
    (BlockKind::Paragraph, 0, 0, start)
}

/// One more than the number of the numbered item of `level` above the
/// line `line`, only items further in between; 0 when there is none.
fn number_after(blocks: &[Block], line: usize, level: usize) -> u64 {
    for b in blocks.get(..line).unwrap_or_default().iter().rev() {
        if b.kind.listed() && b.level > level {
            continue;
        }
        if b.kind == BlockKind::Numbered && b.level == level {
            return b.number.saturating_add(1);
        }
        return 0;
    }
    0
}

/// Whether `c` counts as space for the flanking rules.
fn white(c: char) -> bool {
    matches!(
        c,
        ' ' | '\t' | '\u{0C}' | '\u{A0}' | '\u{1680}' | '\u{2000}'
            ..='\u{200A}' | '\u{202F}' | '\u{205F}' | '\u{3000}'
    )
}

fn punct(c: char) -> bool {
    c.is_ascii_punctuation()
}

fn needs_escape(text: &str, i: usize, start: usize, end: usize) -> bool {
    let bytes = text.as_bytes();
    let byte = |j: usize| bytes.get(j).copied().unwrap_or(0);
    match byte(i) {
        b'\\' => i.saturating_add(1) < end && byte(i.saturating_add(1)).is_ascii_punctuation(),
        b'*' | b'`' | b'[' | b'|' => true,
        c @ (b'~' | b'+' | b'=') => {
            (i > start && byte(i.saturating_sub(1)) == c)
                || (i.saturating_add(1) < end && byte(i.saturating_add(1)) == c)
        }
        b'_' => {
            let plain = |c: Option<char>| c.is_some_and(|c| !white(c) && !punct(c));
            let before = slice(text, start, i).chars().next_back();
            let after = slice(text, i.saturating_add(1), end).chars().next();
            !(plain(before) && plain(after))
        }
        _ => false,
    }
}

fn word(c: char) -> bool {
    c.is_alphabetic() || c.is_numeric() || c == '_'
}

fn joiner(c: char) -> bool {
    matches!(c, '\'' | '\u{2019}' | '-')
}

/// `start..end` moved in past the spaces at both ends.
fn trimmed(text: &str, start: usize, end: usize) -> (usize, usize) {
    let part = slice(text, start, end);
    let inner = part.trim_start_matches(white);
    let s = start.saturating_add(part.len().saturating_sub(inner.len()));
    let e = s.saturating_add(inner.trim_end_matches(white).len());
    (s, e)
}

/// The first and the last line the selection `s..e` touches.
fn touched(text: &str, blocks: &[Block], s: usize, e: usize) -> (usize, usize) {
    let first = line_at(text, s);
    let mut last = line_at(text, e);
    if last > first && blocks.get(last).is_some_and(|b| e == b.start) {
        last = last.saturating_sub(1);
    }
    (first, last)
}

/// The pieces of the selection `s..e`, one per line, without the spaces
/// at their ends; blank ones left out.
fn pieces<'b>(
    text: &str,
    blocks: &'b [Block],
    s: usize,
    e: usize,
) -> Vec<(&'b Block, usize, usize)> {
    let (first, last) = touched(text, blocks, s, e);
    blocks
        .get(first..=last)
        .unwrap_or_default()
        .iter()
        .filter_map(|b| {
            let (from, to) = trimmed(text, s.max(b.start), e.min(b.end));
            (from < to).then_some((b, from, to))
        })
        .collect()
}

/// The innermost part of `kind` among `spans` that `test` holds for.
fn deepest<'s>(
    spans: &'s [Span],
    kind: SpanKind,
    test: &dyn Fn(&Span) -> bool,
) -> Option<&'s Span> {
    for span in spans {
        if let Some(inner) = deepest(&span.children, kind, test) {
            return Some(inner);
        }
        if span.kind == kind && test(span) {
            return Some(span);
        }
    }
    None
}

/// The marks `kind` puts around `content`.
fn span_marks(kind: SpanKind, content: &str) -> (String, String) {
    match kind {
        SpanKind::Bold => ("**".into(), "**".into()),
        SpanKind::Strike => ("~~".into(), "~~".into()),
        SpanKind::Underline => ("++".into(), "++".into()),
        SpanKind::Covered => ("||".into(), "||".into()),
        SpanKind::Code => {
            let (mut longest, mut run) = (0_usize, 0_usize);
            for c in content.bytes() {
                run = if c == b'`' { run.saturating_add(1) } else { 0 };
                longest = longest.max(run);
            }
            let ticks = "`".repeat(longest.saturating_add(1));
            let pad = if content.starts_with('`') || content.ends_with('`') {
                " "
            } else {
                ""
            };
            (format!("{ticks}{pad}"), format!("{pad}{ticks}"))
        }
        _ => ("*".into(), "*".into()),
    }
}

/// An edit of a text: `remove` bytes at `at` replaced by `insert`; an
/// offset within it goes after `insert` when `after`, else before.
struct Edit {
    at: usize,
    remove: usize,
    insert: String,
    after: bool,
}

fn wrap(text: &str, from: usize, to: usize, kind: SpanKind) -> Vec<Edit> {
    let (open, close) = span_marks(kind, slice(text, from, to));
    vec![
        Edit {
            at: from,
            remove: 0,
            insert: open,
            after: true,
        },
        Edit {
            at: to,
            remove: 0,
            insert: close,
            after: false,
        },
    ]
}

fn unwrap_span(span: &Span) -> Vec<Edit> {
    vec![
        Edit {
            at: span.start,
            remove: span.content_start.saturating_sub(span.start),
            insert: String::new(),
            after: false,
        },
        Edit {
            at: span.content_end,
            remove: span.end.saturating_sub(span.content_end),
            insert: String::new(),
            after: false,
        },
    ]
}

/// `text` with `edits` made, and the selection `s..e` moved along; of two
/// edits at one offset, one that only puts in comes first.
fn apply(text: &str, mut edits: Vec<Edit>, s: usize, e: usize) -> Change {
    edits.sort_by_key(|edit| (edit.at, edit.remove != 0));
    let mut out = String::new();
    let mut at = 0;
    for edit in &edits {
        out.push_str(slice(text, at, edit.at));
        out.push_str(&edit.insert);
        at = edit.at.saturating_add(edit.remove);
    }
    out.push_str(slice(text, at, text.len()));
    let moved = |p: usize| {
        let mut shift: isize = 0;
        for edit in &edits {
            if p < edit.at {
                break;
            }
            if p > edit.at.saturating_add(edit.remove) {
                shift = shift.saturating_add(
                    (edit.insert.len() as isize).saturating_sub(edit.remove as isize),
                );
                continue;
            }
            let inside = if edit.after { edit.insert.len() } else { 0 };
            return ((edit.at as isize).saturating_add(shift) as usize).saturating_add(inside);
        }
        (p as isize).saturating_add(shift) as usize
    };
    Change {
        start: moved(s),
        end: moved(e),
        text: out,
    }
}

/// `url` without the spaces and control characters at its ends.
fn trimmed_url(url: &str) -> &str {
    let edge = |c: char| c <= ' ' || c == '\u{7F}' || white(c);
    url.trim_matches(edge)
}

/// `url` as a link's destination.
fn destination(url: &str) -> String {
    let mut out = String::new();
    for c in url.chars() {
        if c <= ' ' || c == '\u{7F}' || white(c) {
            let mut bytes = [0; 4];
            for byte in c.encode_utf8(&mut bytes).bytes() {
                out.push_str(&format!("%{byte:02X}"));
            }
        } else if matches!(c, '(' | ')' | '\\') {
            out.push('\\');
            out.push(c);
        } else {
            out.push(c);
        }
    }
    out
}

/// A run of `*`, `_`, `~`, `+`, `=` or `|` that may open or close
/// emphasis, as far as it is not used yet: `start..end`. A highlight's
/// closing `==` may have its colour's `{…}` after it, the `attribute`
/// with where it ends.
struct Delim {
    char: u8,
    length: usize,
    open: bool,
    close: bool,
    attribute: Option<(Highlight, usize)>,
    start: usize,
    end: usize,
}

impl Delim {
    fn count(&self) -> usize {
        self.end.saturating_sub(self.start)
    }
}

enum Item {
    Span(Span),
    Delim(Delim),
}

/// The parts of the content of a line, `from..to`.
struct Inline<'t> {
    text: &'t str,
    from: usize,
    to: usize,
    links: bool,
    /// Whether it is a table's cell, where `\|` in code shows `|`, as GFM
    /// takes a cell's escaped pipes out before reading it.
    cell: bool,
}

impl Inline<'_> {
    fn byte(&self, i: usize) -> u8 {
        self.text.as_bytes().get(i).copied().unwrap_or(0)
    }

    fn escaped(&self, p: usize) -> bool {
        self.byte(p) == b'\\'
            && p.saturating_add(1) < self.to
            && self.byte(p.saturating_add(1)).is_ascii_punctuation()
    }

    fn parse(&self) -> Vec<Span> {
        let mut items: Vec<Item> = Vec::new();
        let mut literal: Option<usize> = None;
        let flush = |items: &mut Vec<Item>, literal: &mut Option<usize>, p: usize| {
            if let Some(start) = literal.take()
                && start < p
            {
                items.push(Item::Span(Span::literal(self.text, start, p)));
            }
        };
        // Where the last `!` shown as written is, if any.
        let mut bang: Option<usize> = None;
        let mut p = self.from;
        while p < self.to {
            let c = self.byte(p);
            if self.escaped(p) {
                flush(&mut items, &mut literal, p);
                items.push(Item::Span(Span {
                    kind: SpanKind::Text,
                    start: p,
                    end: p.saturating_add(2),
                    content_start: p.saturating_add(1),
                    content_end: p.saturating_add(2),
                    text: slice(self.text, p.saturating_add(1), p.saturating_add(2)).to_string(),
                    url: String::new(),
                    colour: None,
                    size: None,
                    highlight: None,
                    children: Vec::new(),
                }));
                p = p.saturating_add(2);
                continue;
            }
            if c == b'`' {
                let n = self.run(p);
                if let Some(close) = self.closing(p.saturating_add(n), n) {
                    flush(&mut items, &mut literal, p);
                    items.push(Item::Span(self.code(p, n, close)));
                    p = close.saturating_add(n);
                } else {
                    literal.get_or_insert(p);
                    p = p.saturating_add(n);
                }
                continue;
            }
            if c == b'['
                && bang.is_none_or(|b| b.saturating_add(1) != p)
                && let Some(span) = self.bracket(p)
            {
                flush(&mut items, &mut literal, p);
                p = span.end;
                items.push(Item::Span(span));
                continue;
            }
            // A `|` is never one of a table's here: its line is split into
            // cells first (ADR 0062).
            if matches!(c, b'*' | b'_' | b'~' | b'+' | b'=' | b'|') {
                let n = self.run(p);
                if !matches!(c, b'~' | b'+' | b'=' | b'|') || n == 2 {
                    flush(&mut items, &mut literal, p);
                    items.push(Item::Delim(self.delim(c, p, p.saturating_add(n))));
                } else {
                    literal.get_or_insert(p);
                }
                p = p.saturating_add(n);
                continue;
            }
            if c == b'!' {
                bang = Some(p);
            }
            literal.get_or_insert(p);
            p = p.saturating_add(1);
        }
        flush(&mut items, &mut literal, self.to);
        emphasis(self.text, &mut items);
        merged(
            self.text,
            items.into_iter().map(|i| span_of(self.text, i)).collect(),
        )
    }

    /// The length of the run of the byte at `p`.
    fn run(&self, p: usize) -> usize {
        let c = self.byte(p);
        let mut q = p;
        while q < self.to && self.byte(q) == c {
            q = q.saturating_add(1);
        }
        q.saturating_sub(p)
    }

    /// Where the next run of exactly `n` backticks from `p` on starts.
    fn closing(&self, p: usize, n: usize) -> Option<usize> {
        let mut q = p;
        while q < self.to {
            if self.byte(q) != b'`' {
                q = q.saturating_add(1);
                continue;
            }
            let m = self.run(q);
            if m == n {
                return Some(q);
            }
            q = q.saturating_add(m);
        }
        None
    }

    fn code(&self, p: usize, n: usize, close: usize) -> Span {
        let unescaped;
        let mut content = slice(self.text, p.saturating_add(n), close);
        if self.cell {
            unescaped = content.replace("\\|", "|");
            content = &unescaped;
        }
        if content.len() >= 2
            && content.starts_with(' ')
            && content.ends_with(' ')
            && content.bytes().any(|c| c != b' ')
        {
            content = slice(content, 1, content.len().saturating_sub(1));
        }
        Span {
            kind: SpanKind::Code,
            start: p,
            end: close.saturating_add(n),
            content_start: p.saturating_add(n),
            content_end: close,
            text: content.to_string(),
            url: String::new(),
            colour: None,
            size: None,
            highlight: None,
            children: Vec::new(),
        }
    }

    /// The link at the `[` at `p` when links are read here, else the
    /// bracketed span there, if there is either.
    fn bracket(&self, p: usize) -> Option<Span> {
        let label_end = self.label_end(p)?;
        let link = if self.links {
            self.link(p, label_end)
        } else {
            None
        };
        link.or_else(|| self.styled(p, label_end))
    }

    /// Where the `]` of the `[` at `p` is, past escapes, code and the
    /// brackets in between.
    fn label_end(&self, p: usize) -> Option<usize> {
        let mut depth: usize = 1;
        let mut q = p.saturating_add(1);
        while q < self.to {
            let c = self.byte(q);
            if self.escaped(q) {
                q = q.saturating_add(2);
                continue;
            }
            if c == b'`' {
                let n = self.run(q);
                q = self
                    .closing(q.saturating_add(n), n)
                    .map_or(q.saturating_add(n), |close| close.saturating_add(n));
                continue;
            }
            if c == b'[' {
                depth = depth.saturating_add(1);
            }
            if c == b']' {
                depth = depth.saturating_sub(1);
                if depth == 0 {
                    break;
                }
            }
            q = q.saturating_add(1);
        }
        (q < self.to).then_some(q)
    }

    /// The link at the `[` at `p`, its `]` at `label_end`, if there is
    /// one.
    fn link(&self, p: usize, label_end: usize) -> Option<Span> {
        let mut q = label_end.saturating_add(1);
        if q >= self.to || self.byte(q) != b'(' {
            return None;
        }
        q = skip_blank(self.text.as_bytes(), q.saturating_add(1), self.to);
        let mut url = String::new();
        let mut parens: usize = 0;
        while q < self.to {
            if self.escaped(q) {
                url.push_str(slice(self.text, q.saturating_add(1), q.saturating_add(2)));
                q = q.saturating_add(2);
                continue;
            }
            let c = slice(self.text, q, self.to).chars().next()?;
            if white(c) {
                break;
            }
            if c < ' ' || c == '\u{7F}' {
                return None;
            }
            if c == '(' {
                parens = parens.saturating_add(1);
            }
            if c == ')' {
                if parens == 0 {
                    break;
                }
                parens = parens.saturating_sub(1);
            }
            url.push(c);
            q = q.saturating_add(c.len_utf8());
        }
        if parens != 0 {
            return None;
        }
        q = skip_blank(self.text.as_bytes(), q, self.to);
        if q >= self.to || self.byte(q) != b')' {
            return None;
        }
        let children = Inline {
            text: self.text,
            from: p.saturating_add(1),
            to: label_end,
            links: false,
            cell: self.cell,
        }
        .parse();
        Some(Span {
            kind: SpanKind::Link,
            start: p,
            end: q.saturating_add(1),
            content_start: p.saturating_add(1),
            content_end: label_end,
            text: String::new(),
            url,
            colour: None,
            size: None,
            highlight: None,
            children,
        })
    }

    /// The bracketed span at the `[` at `p`, its `]` at `label_end`, if
    /// there is one (ADR 0059): `{` right after the `]`, then `.` and a
    /// name for each of a colour and a size, at most one of each and one
    /// at least, spaces and tabs between them and inside the braces, and
    /// `}`. A name is matched as written; any other `{…}` is no span, so
    /// the whole shows as written. Braces holding only the names of
    /// doodles, each once, make a doodle's span instead (ADR 0061,
    /// [`doodle`]); with a colour or a size among them, none.
    fn styled(&self, p: usize, label_end: usize) -> Option<Span> {
        let mut q = label_end.saturating_add(1);
        if q >= self.to || self.byte(q) != b'{' {
            return None;
        }
        q = q.saturating_add(1);
        let (mut colour, mut size) = (None, None);
        let mut doodles: Vec<&str> = Vec::new();
        loop {
            q = skip_blank(self.text.as_bytes(), q, self.to);
            if q >= self.to {
                return None;
            }
            match self.byte(q) {
                b'}' => break,
                b'.' => {}
                _ => return None,
            }
            let mut name_end = q.saturating_add(1);
            while name_end < self.to && !blank(self.byte(name_end)) && self.byte(name_end) != b'}' {
                name_end = name_end.saturating_add(1);
            }
            let name = slice(self.text, q.saturating_add(1), name_end);
            if let Some(found) = Colour::ALL.into_iter().find(|c| c.name() == name) {
                if colour.replace(found).is_some() {
                    return None;
                }
            } else if let Some(found) = Size::ALL.into_iter().find(|z| z.mark() == name) {
                if size.replace(found).is_some() {
                    return None;
                }
            } else if doodle::is_name(name) && !doodles.contains(&name) {
                doodles.push(name);
            } else {
                return None;
            }
            q = name_end;
        }
        if !doodles.is_empty() && (colour.is_some() || size.is_some()) {
            return None;
        }
        if colour.is_none() && size.is_none() && doodles.is_empty() {
            return None;
        }
        let children = Inline {
            text: self.text,
            from: p.saturating_add(1),
            to: label_end,
            links: self.links,
            cell: self.cell,
        }
        .parse();
        let kind = if doodles.is_empty() {
            SpanKind::Styled
        } else {
            SpanKind::Doodle
        };
        Some(Span {
            kind,
            start: p,
            end: q.saturating_add(1),
            content_start: p.saturating_add(1),
            content_end: label_end,
            text: String::new(),
            url: String::new(),
            colour,
            size,
            highlight: None,
            children,
        })
    }

    fn delim(&self, c: u8, start: usize, end: usize) -> Delim {
        let before = if start == self.from {
            ' '
        } else {
            slice(self.text, self.from, start)
                .chars()
                .next_back()
                .unwrap_or(' ')
        };
        let after = if end == self.to {
            ' '
        } else {
            slice(self.text, end, self.to).chars().next().unwrap_or(' ')
        };
        let left = !white(after) && (!punct(after) || white(before) || punct(before));
        let right = !white(before) && (!punct(before) || white(after) || punct(after));
        let (open, mut close) = if c == b'_' {
            (
                left && (!right || punct(before)),
                right && (!left || punct(after)),
            )
        } else {
            (left, right)
        };
        let mut attribute = None;
        if c == b'=' {
            // A `{…}` naming no colour of a highlight keeps it from
            // closing one, so the whole shows as written.
            match self.attribute(end) {
                Some((Some(highlight), to)) => attribute = Some((highlight, to)),
                Some((None, _)) => close = false,
                None => {}
            }
        }
        Delim {
            char: c,
            length: end.saturating_sub(start),
            open,
            close,
            attribute,
            start,
            end,
        }
    }

    /// The `{…}` at `p`, right after a run of `==`, as a highlight's
    /// colour (ADR 0059): `None` when there is none, no `{` there or no
    /// `}` after it within the line; else the colour, `None` when it does
    /// not name exactly one, as `.` and its name with spaces and tabs
    /// around, and where it ends.
    fn attribute(&self, p: usize) -> Option<(Option<Highlight>, usize)> {
        if p >= self.to || self.byte(p) != b'{' {
            return None;
        }
        let close = p.saturating_add(slice(self.text, p, self.to).find('}')?);
        let names: Vec<&str> = slice(self.text, p.saturating_add(1), close)
            .split([' ', '\t'])
            .filter(|name| !name.is_empty())
            .collect();
        let found = match names.as_slice() {
            [name] => name
                .strip_prefix('.')
                .and_then(|name| Highlight::ALL.into_iter().find(|h| h.name() == name)),
            _ => None,
        };
        Some((found, close.saturating_add(1)))
    }
}

/// Matches openers and closers, as CommonMark's emphasis does: each
/// closer, left to right, with the nearest opener of its character
/// before it, two of each for bold when both have two, a pair whose
/// lengths add up to a multiple of three left alone when one of them can
/// both open and close, unless both are multiples of three.
fn emphasis(text: &str, items: &mut Vec<Item>) {
    let mut c = 0;
    while c < items.len() {
        let (char, closer_count, closer_length, closer_open) = match items.get(c) {
            Some(Item::Delim(d)) if d.close && d.count() > 0 => {
                (d.char, d.count(), d.length, d.open)
            }
            _ => {
                c = c.saturating_add(1);
                continue;
            }
        };
        // A highlight's `{…}` is the start of the run shown as written
        // after its closing `==`; it goes with the highlight.
        let attribute = match (items.get(c), items.get(c.saturating_add(1))) {
            (Some(Item::Delim(d)), Some(Item::Span(next))) => d
                .attribute
                .filter(|&(_, to)| next.written() && next.start == d.end && next.end >= to),
            _ => None,
        };
        let opener = (0..c).rev().find(|&o| match items.get(o) {
            Some(Item::Delim(d)) => {
                d.char == char
                    && d.open
                    && d.count() > 0
                    && !third(d.char, d.length, d.close, closer_length, closer_open)
            }
            Some(Item::Span(_)) | None => false,
        });
        let Some(o) = opener else {
            c = c.saturating_add(1);
            continue;
        };
        let opener_count = match items.get(o) {
            Some(Item::Delim(d)) => d.count(),
            Some(Item::Span(_)) | None => 0,
        };
        let used = if matches!(char, b'~' | b'+' | b'=' | b'|')
            || (opener_count >= 2 && closer_count >= 2)
        {
            2
        } else {
            1
        };
        let kind = match (char, used) {
            (b'~', _) => SpanKind::Strike,
            (b'+', _) => SpanKind::Underline,
            (b'=', _) => SpanKind::Highlight,
            (b'|', _) => SpanKind::Covered,
            (_, 2) => SpanKind::Bold,
            _ => SpanKind::Italic,
        };
        let inner: Vec<Span> = items
            .drain(o.saturating_add(1)..c)
            .map(|item| span_of(text, item))
            .collect();
        let (mut start, mut content_start) = (0, 0);
        if let Some(Item::Delim(d)) = items.get_mut(o) {
            content_start = d.end;
            d.end = d.end.saturating_sub(used);
            start = d.end;
        }
        let (mut end, mut content_end) = (0, 0);
        if let Some(Item::Delim(d)) = items.get_mut(o.saturating_add(1)) {
            content_end = d.start;
            d.start = d.start.saturating_add(used);
            end = d.start;
        }
        let span = Span {
            kind,
            start,
            end: attribute.map_or(end, |(_, to)| to),
            content_start,
            content_end,
            text: String::new(),
            url: String::new(),
            colour: None,
            size: None,
            highlight: (kind == SpanKind::Highlight)
                .then_some(attribute.map_or(Highlight::Yellow, |(h, _)| h)),
            children: merged(text, inner),
        };
        items.insert(o.saturating_add(1), Item::Span(span));
        c = o.saturating_add(2);
        if matches!(items.get(o), Some(Item::Delim(d)) if d.count() == 0) {
            items.remove(o);
            c = c.saturating_sub(1);
        }
        if matches!(items.get(c), Some(Item::Delim(d)) if d.count() == 0) {
            items.remove(c);
        }
        if let Some((_, to)) = attribute {
            let rest = match items.get(c) {
                Some(Item::Span(next)) => Some(next.end),
                _ => None,
            };
            match rest {
                Some(rest) if rest > to => {
                    if let Some(slot) = items.get_mut(c) {
                        *slot = Item::Span(Span::literal(text, to, rest));
                    }
                }
                Some(_) => {
                    items.remove(c);
                }
                None => {}
            }
        }
    }
}

fn third(char: u8, opener: usize, opener_closes: bool, closer: usize, closer_opens: bool) -> bool {
    if matches!(char, b'~' | b'+' | b'=' | b'|') {
        return false;
    }
    (opener_closes || closer_opens)
        && opener.saturating_add(closer).is_multiple_of(3)
        && !(opener.is_multiple_of(3) && closer.is_multiple_of(3))
}

fn span_of(text: &str, item: Item) -> Span {
    match item {
        Item::Span(span) => span,
        Item::Delim(d) => Span::literal(text, d.start, d.end),
    }
}

/// `spans` with neighbouring runs of characters shown as written joined
/// into one.
fn merged(text: &str, spans: Vec<Span>) -> Vec<Span> {
    let mut out: Vec<Span> = Vec::new();
    for span in spans {
        if let Some(last) = out.last_mut()
            && last.written()
            && span.written()
            && last.end == span.start
        {
            *last = Span::literal(text, last.start, span.end);
        } else {
            out.push(span);
        }
    }
    out
}

#[cfg(test)]
mod covered_tests;

#[cfg(test)]
mod enter_tests;

#[cfg(test)]
mod lists_tests;

#[cfg(test)]
mod tests;
