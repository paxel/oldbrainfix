//! Tables (GFM, #128) of a formatted text, as the Dart core's
//! `markdown_table.dart` reads and edits them: a header row, the
//! delimiter row under it with as many cells, and every line under those
//! that is a row too, each row a line of its own. Offsets are bytes.
//!
//! Every edit writes the whole table anew in one form, every other byte
//! of the text kept: each row on a line of its own between pipes,
//! `| a | b |`, the delimiter row `| --- | :-: |`, a cell's content as it
//! was written, and the line break that followed the header row. The
//! change it gives selects the table in the new text, so [`at`] finds it
//! again; an edit that cannot be made gives the text as it was and its
//! cursor where it was asked for. Sorting the rows ([`sort_rows`]) alone
//! moves their lines as they were written instead.

use std::collections::BTreeMap;
use std::sync::Arc;

use crate::text_boxes::{self, BoxState};

use super::{Block, BlockKind, Change, Inline, Span, blank, floor, line_at, skip_blank, slice};

mod sort;

pub use sort::{SortKind, sort_kind, sort_rows, sorted_rows};

/// The line right before a header row that marks the first column of
/// its table as headings. GFM has no such flag; a comment shows nowhere
/// in a Markdown viewer and reads as what it says where the source shows.
pub const HEADING_COLUMN_LINE: &str = "<!-- first column headings -->";

/// How a column of a table lines up its cells, as its cell of the
/// delimiter row says: `---` none, `:--` left, `:-:` center, `--:` right.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Align {
    None,
    Left,
    Center,
    Right,
}

impl Align {
    /// The name the Dart core gives it.
    pub fn name(self) -> &'static str {
        match self {
            Align::None => "none",
            Align::Left => "left",
            Align::Center => "center",
            Align::Right => "right",
        }
    }
}

/// A cell of a table: where its content lies in the text, `start..end`,
/// without the spaces and tabs around it, and its parts, one line of
/// bold, italic, strike-through, code and links. A cell a short row
/// lacks is empty, both offsets at the end of its row.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Cell {
    pub start: usize,
    pub end: usize,
    pub spans: Vec<Span>,
}

impl Cell {
    /// The text this cell shows, without its marks.
    pub fn visible(&self) -> String {
        self.spans.iter().map(Span::visible).collect()
    }
}

/// A row of a table: the line it is, where it lies in the text,
/// `start..end` without its line break, and its cells, one per column of
/// the table.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Row {
    pub line: usize,
    pub start: usize,
    pub end: usize,
    pub cells: Vec<Cell>,
    /// The cells written beyond the table's columns: shown nowhere, as GFM
    /// has it, and kept when the table is written anew.
    beyond: Vec<(usize, usize)>,
}

impl Row {
    /// What the row reads as: the cells that show something, a space
    /// between them.
    pub fn visible(&self) -> String {
        self.cells
            .iter()
            .map(Cell::visible)
            .filter(|shown| !shown.is_empty())
            .collect::<Vec<_>>()
            .join(" ")
    }
}

/// A table of a formatted text: where it lies, `start..end`; its lines,
/// `first_line..=last_line`, the line saying its first column holds
/// headings first when `heading_column`; the `delimiter_line` under the
/// header row; how each column lines up its cells; and its rows, the
/// header row first.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Table {
    pub start: usize,
    pub end: usize,
    pub first_line: usize,
    pub delimiter_line: usize,
    pub last_line: usize,
    /// Whether the first column holds headings, said by
    /// [`HEADING_COLUMN_LINE`] right before the header row.
    pub heading_column: bool,
    pub aligns: Vec<Align>,
    pub rows: Vec<Row>,
}

impl Table {
    pub fn columns(&self) -> usize {
        self.aligns.len()
    }
}

/// Every table of `text`, top first.
pub fn all(text: &str) -> Vec<Arc<Table>> {
    super::parsed(text)
        .iter()
        .filter_map(|b| b.table.as_ref().filter(|t| t.first_line == b.line))
        .cloned()
        .collect()
}

/// The table the line of the byte offset `offset` belongs to.
pub fn at(text: &str, offset: usize) -> Option<Arc<Table>> {
    let blocks = super::parsed(text);
    blocks.get(line_at(text, offset))?.table.clone()
}

/// A table as Copy puts it on the clipboard (#324): its lines as GFM for
/// a target that takes plain text, and an HTML table for one that takes
/// formatted text, as a table copied from a browser goes.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TableCopy {
    pub markdown: String,
    pub html: String,
}

/// The table at `at` of `text`, as stored, as Copy puts it on the
/// clipboard (#324); `None` where there is none. Each box shows the glyph
/// of its state in `states`, by its id, else the glyph it is written
/// with, and no id (ADR 0035). The Markdown is the table as its editor
/// writes it: each row between pipes, `| a | b |`, the delimiter row with
/// each column's alignment, [`HEADING_COLUMN_LINE`] first while the first
/// column holds headings, each cell as written, a `|` in it as `\|`, the
/// cells beyond the columns left out, `\n` between the lines. The HTML is
/// the table as [`super::html`] writes it.
pub fn copy(text: &str, at: usize, states: &BTreeMap<String, BoxState>) -> Option<TableCopy> {
    let stored = self::at(text, floor(text, at))?;
    let lines = shown(slice(text, stored.start, stored.end), states);
    let table = self::at(&lines, 0)?;
    let grid = Grid {
        rows: table
            .rows
            .iter()
            .map(|row| {
                row.cells
                    .iter()
                    .map(|c| slice(&lines, c.start, c.end).to_string())
                    .collect()
            })
            .collect(),
        aligns: table.aligns.clone(),
        headings: table.heading_column,
    };
    let mut html = String::new();
    super::html_table(&mut html, &table, |_| true);
    Some(TableCopy {
        markdown: grid.write("\n"),
        html,
    })
}

/// `text` with each box in the glyph of its state in `states`, else the
/// one it is written with, and no id.
fn shown(text: &str, states: &BTreeMap<String, BoxState>) -> String {
    let mut out = String::with_capacity(text.len());
    let mut from = 0;
    for b in text_boxes::find(text) {
        out.push_str(slice(text, from, b.start));
        out.push(states.get(&b.id).copied().unwrap_or(b.state).glyph());
        from = b.end;
    }
    out.push_str(slice(text, from, text.len()));
    // A second box of an id keeps its own glyph.
    text_boxes::strip(&out)
}

/// What the table editor edits of the cell in `row` and `column` of the
/// table at `at`: its content as written, `\|` read as `|`. `None` when
/// there is no such table or cell.
pub fn cell(text: &str, at: usize, row: usize, column: usize) -> Option<String> {
    let table = self::at(text, at)?;
    let cell = table.rows.get(row)?.cells.get(column)?;
    Some(slice(text, cell.start, cell.end).replace("\\|", "|"))
}

/// `text` with the cell in `row` and `column` of the table at `at`
/// holding `cell`, as [`cell`] reads it: each line break becomes a space
/// and each `|` is written `\|`, so the cell stays one cell of one line;
/// the spaces and tabs at its ends go.
pub fn set_cell(text: &str, at: usize, row: usize, column: usize, cell: &str) -> Change {
    change(text, at, |grid| {
        if column >= grid.aligns.len() {
            return false;
        }
        let Some(cells) = grid.rows.get_mut(row) else {
            return false;
        };
        let flat = cell.replace("\r\n", " ").replace(['\r', '\n'], " ");
        let trimmed = flat.trim_matches([' ', '\t']);
        match cells.get_mut(column) {
            Some(slot) => {
                *slot = trimmed.replace('|', "\\|");
                true
            }
            None => false,
        }
    })
}

/// `text` with an empty row put in at `index` of the rows of the table at
/// `at`: 0 makes it the header row, the rows' count puts it last.
pub fn insert_row(text: &str, at: usize, index: usize) -> Change {
    change(text, at, |grid| {
        if index > grid.rows.len() {
            return false;
        }
        grid.rows
            .insert(index, vec![String::new(); grid.aligns.len()]);
        true
    })
}

/// `text` with an empty column put in at `index` of the columns of the
/// table at `at`, lining up as GFM does by default.
pub fn insert_column(text: &str, at: usize, index: usize) -> Change {
    change(text, at, |grid| {
        if index > grid.aligns.len() {
            return false;
        }
        for cells in &mut grid.rows {
            cells.insert(index, String::new());
        }
        grid.aligns.insert(index, Align::None);
        true
    })
}

/// `text` with the row `from` of the table at `at` moved to `to`; a row
/// moved to 0 becomes the header row.
pub fn move_row(text: &str, at: usize, from: usize, to: usize) -> Change {
    change(text, at, |grid| {
        let count = grid.rows.len();
        if from >= count || to >= count || from == to {
            return false;
        }
        let row = grid.rows.remove(from);
        grid.rows.insert(to, row);
        true
    })
}

/// `text` with the column `from` of the table at `at` moved to `to`, its
/// alignment with it.
pub fn move_column(text: &str, at: usize, from: usize, to: usize) -> Change {
    change(text, at, |grid| {
        let count = grid.aligns.len();
        if from >= count || to >= count || from == to {
            return false;
        }
        for cells in &mut grid.rows {
            let cell = cells.remove(from);
            cells.insert(to, cell);
        }
        let align = grid.aligns.remove(from);
        grid.aligns.insert(to, align);
        true
    })
}

/// `text` with the column `column` of the table at `at` lining up its
/// cells as `align` says; a column that lines up so already gives the
/// text as it was.
pub fn set_align(text: &str, at: usize, column: usize, align: Align) -> Change {
    change(text, at, |grid| match grid.aligns.get_mut(column) {
        Some(slot) if *slot != align => {
            *slot = align;
            true
        }
        _ => false,
    })
}

/// `text` with the row `row` of the table at `at` deleted; the header
/// row's going makes the next row the header row, and the last row's
/// going takes the table with it.
pub fn delete_row(text: &str, at: usize, row: usize) -> Change {
    change(text, at, |grid| {
        if row >= grid.rows.len() {
            return false;
        }
        grid.rows.remove(row);
        true
    })
}

/// `text` with the column `column` of the table at `at` deleted; the
/// last column's going takes the table with it.
pub fn delete_column(text: &str, at: usize, column: usize) -> Change {
    change(text, at, |grid| {
        if column >= grid.aligns.len() {
            return false;
        }
        for cells in &mut grid.rows {
            cells.remove(column);
        }
        grid.aligns.remove(column);
        true
    })
}

/// `text` with its table at `at` marking its first column as headings, or
/// no longer when it does.
pub fn toggle_heading_column(text: &str, at: usize) -> Change {
    change(text, at, |grid| {
        grid.headings = !grid.headings;
        true
    })
}

/// `text` with a new empty table of two columns, a header row and one
/// more row, on lines of its own, a blank line between it and the lines
/// around it: at a blank line in place of it, at the start of a line
/// before that line, anywhere else in a line after that line, and in a
/// table or a code block after it. It takes the text's first kind of line break,
/// `\n` when there is none.
pub fn insert(text: &str, at: usize) -> Change {
    let offset = floor(text, at);
    let blocks = super::parse(text);
    let Some(block) = blocks.get(line_at(text, offset)) else {
        return unchanged(text, offset);
    };
    let br = first_break(text);
    let table = Grid {
        rows: vec![vec![String::new(); 2]; 2],
        aligns: vec![Align::None; 2],
        headings: false,
    }
    .write(br);
    let bytes = text.as_bytes();
    let blank = |line: usize| {
        blocks
            .get(line)
            .is_some_and(|b| skip_blank(bytes, b.start, b.end) == b.end)
    };
    let whole = block.table.is_some() || block.code.is_some();
    let line = block
        .table
        .as_ref()
        .map(|t| t.last_line)
        .or(block.code.as_ref().map(|c| c.last_line))
        .unwrap_or(block.line);
    let next_blank =
        |line: usize| line.saturating_add(1) >= blocks.len() || blank(line.saturating_add(1));
    let before_blank = |line: usize| line == 0 || blank(line.saturating_sub(1));
    let (split, before, after) = if !whole && blank(line) {
        let before = if before_blank(line) { "" } else { br };
        let after = if next_blank(line) { "" } else { br };
        (
            (block.start, block.end),
            before.to_string(),
            after.to_string(),
        )
    } else if !whole && offset <= skip_blank(bytes, block.start, block.end) {
        let before = if before_blank(line) { "" } else { br };
        (
            (block.start, block.start),
            before.to_string(),
            format!("{br}{br}"),
        )
    } else {
        let end = blocks.get(line).map_or(text.len(), |b| b.end);
        let after = if next_blank(line) { "" } else { br };
        ((end, end), format!("{br}{br}"), after.to_string())
    };
    let head = slice(text, 0, split.0);
    let start = head.len().saturating_add(before.len());
    Change {
        text: format!(
            "{head}{before}{table}{after}{}",
            slice(text, split.1, text.len())
        ),
        start,
        end: start.saturating_add(table.len()),
    }
}

fn unchanged(text: &str, offset: usize) -> Change {
    Change {
        text: text.to_string(),
        start: offset,
        end: offset,
    }
}

/// `text` with the table at `at` edited by `edit`, or as it was when
/// `edit` says it cannot be made.
fn change(text: &str, at: usize, edit: impl FnOnce(&mut Grid) -> bool) -> Change {
    let offset = floor(text, at);
    let Some(table) = self::at(text, offset) else {
        return unchanged(text, offset);
    };
    let mut grid = Grid::of(text, &table);
    if !edit(&mut grid) {
        return unchanged(text, offset);
    }
    let bytes = text.as_bytes();
    if grid.rows.is_empty() || grid.aligns.is_empty() {
        let (mut start, mut end) = (table.start, table.end);
        if end < text.len() {
            end = end.saturating_add(break_at(text, end).len());
        } else if start > 0 {
            start = start.saturating_sub(
                if start >= 2 && bytes.get(start.saturating_sub(2)..start) == Some(b"\r\n") {
                    2
                } else {
                    1
                },
            );
        }
        return Change {
            text: format!("{}{}", slice(text, 0, start), slice(text, end, text.len())),
            start,
            end: start,
        };
    }
    let header_end = table.rows.first().map_or(table.end, |r| r.end);
    let written = grid.write(break_at(text, header_end));
    Change {
        text: format!(
            "{}{written}{}",
            slice(text, 0, table.start),
            slice(text, table.end, text.len())
        ),
        start: table.start,
        end: table.start.saturating_add(written.len()),
    }
}

/// The line break at `at` of `text`.
pub(super) fn break_at(text: &str, at: usize) -> &'static str {
    let bytes = text.as_bytes();
    match bytes.get(at) {
        Some(b'\r') if bytes.get(at.saturating_add(1)) == Some(&b'\n') => "\r\n",
        Some(b'\r') => "\r",
        _ => "\n",
    }
}

pub(super) fn first_break(text: &str) -> &'static str {
    text.bytes()
        .position(|c| c == b'\n' || c == b'\r')
        .map_or("\n", |i| break_at(text, i))
}

/// A table as the edits change it: the content of each cell as written,
/// each row as long as the columns and with the cells written beyond them
/// after, the columns' alignment, and whether the first column holds
/// headings.
struct Grid {
    rows: Vec<Vec<String>>,
    aligns: Vec<Align>,
    headings: bool,
}

impl Grid {
    fn of(text: &str, table: &Table) -> Grid {
        let rows = table
            .rows
            .iter()
            .map(|row| {
                row.cells
                    .iter()
                    .map(|c| (c.start, c.end))
                    .chain(row.beyond.iter().copied())
                    .map(|(s, e)| slice(text, s, e).to_string())
                    .collect()
            })
            .collect();
        Grid {
            rows,
            aligns: table.aligns.clone(),
            headings: table.heading_column,
        }
    }

    /// The table's lines, `br` between them.
    fn write(&self, br: &str) -> String {
        let line = |cells: &[String]| format!("| {} |", cells.join(" | "));
        let delimiter: Vec<String> = self
            .aligns
            .iter()
            .map(|a| {
                match a {
                    Align::None => "---",
                    Align::Left => ":--",
                    Align::Center => ":-:",
                    Align::Right => "--:",
                }
                .to_string()
            })
            .collect();
        let mut lines = Vec::new();
        if self.headings {
            lines.push(HEADING_COLUMN_LINE.to_string());
        }
        let mut rows = self.rows.iter();
        if let Some(header) = rows.next() {
            lines.push(line(header));
        }
        lines.push(line(&delimiter));
        lines.extend(rows.map(|r| line(r)));
        lines.join(br)
    }
}

/// The table whose first line is the line `first` of `lines`.
///
/// A table is a header row, the delimiter row right under it with as
/// many cells, and every line under those that is a row too; before its
/// header row may come [`HEADING_COLUMN_LINE`]. A row is a line of at
/// least one cell that would be a paragraph line, indented by at most
/// three, not blank, no comment (`<!--`), no code block's fence, no
/// rule (three `-`, `*` or `_`) and no image. The delimiter row holds a
/// `|` and cells of `-`, a `:` at either end telling the alignment.
pub(super) fn table_at(text: &str, lines: &[(usize, usize)], first: usize) -> Option<Table> {
    let flagged = is_heading_column_line(text, *lines.get(first)?);
    let header = if flagged {
        first.saturating_add(1)
    } else {
        first
    };
    let &(hs, he) = lines.get(header)?;
    if !is_row(text, hs, he) {
        return None;
    }
    let heads = cells(text, hs, he);
    let aligns = delimiter(text, *lines.get(header.saturating_add(1))?)?;
    if aligns.len() != heads.len() {
        return None;
    }
    let mut last = header.saturating_add(1);
    while let Some(&(s, e)) = lines.get(last.saturating_add(1))
        && is_row(text, s, e)
    {
        last = last.saturating_add(1);
    }
    let row = |line: usize| -> Row {
        let (start, end) = lines.get(line).copied().unwrap_or_default();
        let found = cells(text, start, end);
        let cells = (0..aligns.len())
            .map(|i| match found.get(i) {
                Some(&(s, e)) => Cell {
                    start: s,
                    end: e,
                    spans: Inline {
                        text,
                        from: s,
                        to: e,
                        links: true,
                        cell: true,
                    }
                    .parse(),
                },
                None => Cell {
                    start: end,
                    end,
                    spans: Vec::new(),
                },
            })
            .collect();
        Row {
            line,
            start,
            end,
            cells,
            beyond: found.get(aligns.len()..).unwrap_or_default().to_vec(),
        }
    };
    let rows = std::iter::once(row(header))
        .chain((header.saturating_add(2)..=last).map(row))
        .collect();
    Some(Table {
        start: lines.get(first)?.0,
        end: lines.get(last)?.1,
        first_line: first,
        delimiter_line: header.saturating_add(1),
        last_line: last,
        heading_column: flagged,
        aligns,
        rows,
    })
}

/// The blocks of the lines of `table`, each with the table and, a row of
/// it, its row there.
pub(super) fn blocks(table: Table, lines: &[(usize, usize)]) -> Vec<Block> {
    let table = Arc::new(table);
    let header = table.rows.first().map_or(0, |r| r.line);
    (table.first_line..=table.last_line)
        .map(|i| {
            let row = if i == header {
                Some(0)
            } else if i > table.delimiter_line {
                Some(i.saturating_sub(table.delimiter_line))
            } else {
                None
            };
            let spans = row
                .and_then(|r| table.rows.get(r))
                .map(|r| r.cells.iter().flat_map(|c| c.spans.clone()).collect())
                .unwrap_or_default();
            let (start, end) = lines.get(i).copied().unwrap_or_default();
            Block {
                kind: BlockKind::Table,
                line: i,
                level: 0,
                number: 0,
                start,
                end,
                content_start: start,
                spans,
                table: Some(Arc::clone(&table)),
                row,
                code: None,
                image: None,
            }
        })
        .collect()
}

fn is_heading_column_line(text: &str, (start, end): (usize, usize)) -> bool {
    slice(text, start, end).trim_matches([' ', '\t']) == HEADING_COLUMN_LINE
}

/// Whether the line `start..end` may be a row of a table.
fn is_row(text: &str, start: usize, end: usize) -> bool {
    let bytes = text.as_bytes();
    let byte = |i: usize| bytes.get(i).copied().unwrap_or(0);
    let mut at = start;
    let mut width: usize = 0;
    while at < end && blank(byte(at)) {
        width = width.saturating_add(if byte(at) == b'\t' { 4 } else { 1 });
        at = at.saturating_add(1);
    }
    if at == end || width > 3 {
        return false;
    }
    if super::block(text, start, end).0 != BlockKind::Paragraph {
        return false;
    }
    // An image is a block of its own, so it ends a table (ADR 0060).
    if super::image::image_at(text, (start, end), 0).is_some() {
        return false;
    }
    let rest = slice(text, at, end);
    if rest.starts_with("<!--") || super::fence_at(text, start, end).is_some() {
        return false;
    }
    let c = byte(at);
    if matches!(c, b'-' | b'*' | b'_') {
        let rule = rest.bytes().all(|d| d == c || blank(d));
        if rule && rest.bytes().filter(|&d| d == c).count() >= 3 {
            return false;
        }
    }
    !cells(text, start, end).is_empty()
}

/// The cells of the line `start..end`, without the spaces and tabs
/// around them: split at each `|` that does not follow a `\`, a `|` at
/// the line's start or end opening or closing the row, not a cell.
fn cells(text: &str, start: usize, end: usize) -> Vec<(usize, usize)> {
    let bytes = text.as_bytes();
    let byte = |i: usize| bytes.get(i).copied().unwrap_or(0);
    let mut cells = Vec::new();
    let mut at = skip_blank(bytes, start, end);
    if at < end && byte(at) == b'|' {
        at = skip_blank(bytes, at.saturating_add(1), end);
    }
    while at < end {
        let mut stop = at;
        while stop < end
            && !(byte(stop) == b'|' && !(stop > start && byte(stop.saturating_sub(1)) == b'\\'))
        {
            stop = stop.saturating_add(1);
        }
        let mut to = stop;
        while to > at && blank(byte(to.saturating_sub(1))) {
            to = to.saturating_sub(1);
        }
        cells.push((at, to));
        if stop >= end {
            break;
        }
        at = skip_blank(bytes, stop.saturating_add(1), end);
    }
    cells
}

/// How the columns of the delimiter row `start..end` line up, or `None`
/// when it is none.
fn delimiter(text: &str, (start, end): (usize, usize)) -> Option<Vec<Align>> {
    if !is_row(text, start, end) || !slice(text, start, end).contains('|') {
        return None;
    }
    cells(text, start, end)
        .into_iter()
        .map(|(from, to)| {
            let cell = slice(text, from, to);
            let (left, inner) = match cell.strip_prefix(':') {
                Some(rest) => (true, rest),
                None => (false, cell),
            };
            let (right, inner) = match inner.strip_suffix(':') {
                Some(rest) => (true, rest),
                None => (false, inner),
            };
            if inner.is_empty() || !inner.bytes().all(|c| c == b'-') {
                return None;
            }
            Some(match (left, right) {
                (true, true) => Align::Center,
                (true, false) => Align::Left,
                (false, true) => Align::Right,
                (false, false) => Align::None,
            })
        })
        .collect()
}

#[cfg(test)]
mod tests;
