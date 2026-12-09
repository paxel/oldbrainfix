//! Long Notes read in pages (obf-1240, ADR 0074), as the Dart core's
//! `text_pages.dart` splits them, so the phone and the desktop show the
//! same page by the same number.
//!
//! A line counts as one line per [`WIDTH`] characters begun, at least
//! one, its characters counted in code points, so a long paragraph
//! written on one line counts as the lines it wraps to on a screen of
//! about that width, whatever the Device's width. A page ends after the
//! last blank line it holds, a line of nothing but spaces and tabs, or
//! before a heading of a formatted text, when that leaves at least half
//! of [`LINES`] on it; else after its last line that fits. A page never
//! ends inside a fenced code block or a table of a formatted text: one
//! that does not fit ends the page after it. A page takes up to
//! [`LINES`] lines; a text whose rest fits into [`LINES`] and [`SLACK`]
//! more stays on the page, so no page holds only a few lines at the end.
//! A text that fits is one page. Offsets are in UTF-8 bytes here, where
//! the Dart core counts UTF-16 code units.

use crate::markdown::{self, Block, BlockKind};

/// About how many lines a page shows.
pub const LINES: usize = 25;

/// How many characters a line holds before it counts as one more.
pub const WIDTH: usize = 70;

/// How many lines more the last page may take rather than leave a short
/// one.
pub const SLACK: usize = 5;

/// A page of a text: its lines from `first` to `last`, both included,
/// counted as [`markdown::line_at`] counts them.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct TextPage {
    pub first: usize,
    pub last: usize,
}

/// The pages of `text`, the first first; one for a text that fits, an
/// empty one too. A `formatted` text keeps its code blocks and tables on
/// one page and starts a page at a heading where it can.
pub fn of(text: &str, formatted: bool) -> Vec<TextPage> {
    let spans = lines(text);
    let n = spans.len();
    let costs: Vec<usize> = spans
        .iter()
        .map(|&(start, end)| line_cost(text.get(start..end).map_or(0, |l| l.chars().count())))
        .collect();
    let cost = |i: usize| costs.get(i).copied().unwrap_or(0);
    let blocks = match formatted {
        true => markdown::parse(text),
        false => Vec::new(),
    };
    let breaks = |i: usize| match (blocks.get(i.saturating_sub(1)), blocks.get(i)) {
        (Some(above), Some(below)) => apart(above, below),
        _ => true,
    };
    let paragraph = |i: usize| {
        if spans
            .get(i.wrapping_sub(1))
            .and_then(|&(start, end)| text.get(start..end))
            .is_some_and(|l| l.bytes().all(|b| b == b' ' || b == b'\t'))
        {
            return true;
        }
        blocks
            .get(i)
            .is_some_and(|b| matches!(b.kind, BlockKind::Heading1 | BlockKind::Heading2))
    };
    let mut pages = Vec::new();
    let mut start = 0;
    while start < n {
        let mut used: usize = 0;
        let mut i = start;
        let mut best = None;
        let mut best_used: usize = 0;
        let mut any = None;
        while i < n {
            if i > start && used.saturating_add(cost(i)) > LINES {
                break;
            }
            used = used.saturating_add(cost(i));
            i = i.saturating_add(1);
            if i < n && breaks(i) {
                any = Some(i);
                if paragraph(i) {
                    best = Some(i);
                    best_used = used;
                }
            }
        }
        let mut end = i;
        if i < n {
            let rest = used.saturating_add(costs.iter().skip(i).sum::<usize>());
            if rest <= LINES + SLACK {
                end = n;
            } else if let Some(best) = best.filter(|_| best_used.saturating_mul(2) >= LINES) {
                end = best;
            } else if let Some(any) = any {
                end = any;
            } else {
                while end < n && !breaks(end) {
                    end = end.saturating_add(1);
                }
            }
        }
        pages.push(TextPage {
            first: start,
            last: end.saturating_sub(1),
        });
        start = end;
    }
    pages
}

/// Where `page` lies in `text`, in bytes: from the start of its first
/// line to the end of its last, without its line break. A page past the
/// text's lines is taken as its end.
pub fn span(text: &str, page: TextPage) -> (usize, usize) {
    let spans = lines(text);
    let at = |line: usize| spans.get(line).or(spans.last()).copied().unwrap_or((0, 0));
    let first = at(page.first).0;
    let end = at(page.last).1;
    (first, end.max(first))
}

/// The page of `pages` that holds the line `line`; the last one for a
/// line after them.
pub fn at(pages: &[TextPage], line: usize) -> usize {
    pages
        .iter()
        .position(|p| line <= p.last)
        .unwrap_or(pages.len().saturating_sub(1))
}

fn line_cost(points: usize) -> usize {
    points.div_ceil(WIDTH).max(1)
}

/// Whether a page may end between the lines `above` and `below`: not
/// inside a code block or a table.
fn apart(above: &Block, below: &Block) -> bool {
    if let (Some(a), Some(b)) = (&above.code, &below.code)
        && a.first_line == b.first_line
    {
        return false;
    }
    if let (Some(a), Some(b)) = (&above.table, &below.table)
        && a.first_line == b.first_line
    {
        return false;
    }
    true
}

/// The lines of `text` as byte offsets, split as [`markdown::line_at`]
/// counts them: at `\n`, `\r\n` and a lone `\r`.
fn lines(text: &str) -> Vec<(usize, usize)> {
    let bytes = text.as_bytes();
    let mut lines = Vec::new();
    let mut start = 0;
    let mut i = 0;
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

#[cfg(test)]
mod tests;
