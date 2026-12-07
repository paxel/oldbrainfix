//! Doodles on the words of a formatted text (obf-1184, ADR 0061), as the
//! Dart core's `markdown_doodle.dart` reads and edits them: an arrow from
//! some words to others, or a ring around some words, drawn by the apps
//! over those words wherever they are laid out. Offsets are bytes.
//!
//! A doodle hangs on words through a bracketed span whose braces hold
//! only the names of doodles, each once, `.` before each, spaces and tabs
//! between them: `ring`, a ring around the span's words; `from-` and a
//! number, the start of that arrow; `to-` and the number, its end. A
//! number is 1 to 9999, written without a leading 0. A span may hold
//! several, `[Mama]{.ring .from-1}`, and any format of a line, and may
//! stand in any; it is read wherever a bracketed span is, so not in code,
//! a code block or an image's line. The words keep everything else they
//! have, and the visible text, search, previews and the HTML have the
//! words alone.
//!
//! A span showing nothing but spaces hangs nothing. Of each number, the
//! first span holding its `from-` and the first holding its `to-` are the
//! arrow, both in one span none; a later one of the same name, as a copy
//! pasted brings, hangs nothing, and an arrow one of whose ends is gone is
//! none, its other span showing its words as they are.

use std::collections::{BTreeMap, BTreeSet};

use super::{
    Block, Change, Edit, Span, SpanKind, apply, autolinks, deepest, floor, line_at, ordered,
    parsed, slice, tags, touched, trimmed, unchanged, unwrap_span, word_at,
};
use crate::text_boxes;

/// The name of a ring.
pub const RING: &str = "ring";

/// What the name of an arrow's start begins with, its number after it.
pub const FROM: &str = "from-";

/// What the name of an arrow's end begins with, its number after it.
pub const TO: &str = "to-";

/// The highest number of an arrow.
pub const MOST_ARROWS: u32 = 9999;

/// Where a doodle hangs: a doodle's span, `[words]{.ring}`,
/// `start..end` with its marks, on the line `line`, counted as
/// [`line_at`] counts lines. Its words lie between `[` and `]`,
/// `content_start..content_end`: what the apps draw a ring around, or an
/// arrow from or to, by where those characters are laid out.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Anchor {
    pub start: usize,
    pub end: usize,
    pub content_start: usize,
    pub content_end: usize,
    pub line: usize,
}

/// A doodle of a formatted text: an arrow from the words of `from` to
/// those of `to`, its ends written with its `number`, `[a]{.from-1}` and
/// `[b]{.to-1}`, or a ring around the words of `at`, `[word]{.ring}`. A
/// later kind is another variant here, so every place that draws them is
/// told of it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Doodle {
    Arrow {
        number: u32,
        from: Anchor,
        to: Anchor,
    },
    Ring {
        at: Anchor,
    },
}

impl Doodle {
    /// Where it hangs: an arrow's start and end, a ring's one.
    pub fn anchors(&self) -> Vec<&Anchor> {
        match self {
            Doodle::Arrow { from, to, .. } => vec![from, to],
            Doodle::Ring { at } => vec![at],
        }
    }
}

/// Whether `name`, without its `.`, is the name of a doodle.
pub(super) fn is_name(name: &str) -> bool {
    name == RING || arrow_end(name).is_some()
}

/// The number of the arrow whose start, or else end, `name` names, and
/// whether it is the start.
fn arrow_end(name: &str) -> Option<(u32, bool)> {
    let (digits, from) = match name.strip_prefix(FROM) {
        Some(digits) => (digits, true),
        None => (name.strip_prefix(TO)?, false),
    };
    if digits.is_empty()
        || digits.len() > 4
        || digits.starts_with('0')
        || !digits.bytes().all(|b| b.is_ascii_digit())
    {
        return None;
    }
    Some((digits.parse().ok()?, from))
}

/// The names in the braces of the doodle's span `span` of `text`, as
/// written, without their `.`.
fn names<'t>(text: &'t str, span: &Span) -> Vec<&'t str> {
    slice(
        text,
        span.content_end.saturating_add(2),
        span.end.saturating_sub(1),
    )
    .split([' ', '\t'])
    .filter(|name| !name.is_empty())
    .map(|name| name.strip_prefix('.').unwrap_or(name))
    .collect()
}

/// Whether `span` shows something other than spaces.
fn shows(span: &Span) -> bool {
    span.visible().chars().any(|c| !c.is_whitespace())
}

/// A doodle with the doodle's spans it hangs on: an arrow's start and
/// end, a ring's one.
type Found<'b> = (Doodle, Vec<&'b Span>);

/// What a walk of the lines has met: the doodles, the first anchor of
/// each arrow's start and end by number, and the numbers settled.
#[derive(Default)]
struct Walk<'b> {
    found: Vec<Found<'b>>,
    starts: BTreeMap<u32, (Anchor, &'b Span)>,
    ends: BTreeMap<u32, (Anchor, &'b Span)>,
    done: BTreeSet<u32>,
}

/// Adds the doodles of `spans` of `text`, on the line `line`, to `seen`.
fn collect<'b>(text: &str, spans: &'b [Span], line: usize, seen: &mut Walk<'b>) {
    for span in spans {
        if span.kind == SpanKind::Doodle && shows(span) {
            let anchor = Anchor {
                start: span.start,
                end: span.end,
                content_start: span.content_start,
                content_end: span.content_end,
                line,
            };
            for name in names(text, span) {
                if name == RING {
                    seen.found
                        .push((Doodle::Ring { at: anchor.clone() }, vec![span]));
                    continue;
                }
                let Some((number, is_from)) = arrow_end(name) else {
                    continue;
                };
                let side = if is_from {
                    &mut seen.starts
                } else {
                    &mut seen.ends
                };
                side.entry(number).or_insert_with(|| (anchor.clone(), span));
                if seen.done.contains(&number) {
                    continue;
                }
                let pair = match (seen.starts.get(&number), seen.ends.get(&number)) {
                    (Some((from, from_span)), Some((to, to_span))) => {
                        Some((from.clone(), *from_span, to.clone(), *to_span))
                    }
                    _ => None,
                };
                if let Some((from, from_span, to, to_span)) = pair {
                    seen.done.insert(number);
                    if from.start != to.start {
                        seen.found
                            .push((Doodle::Arrow { number, from, to }, vec![from_span, to_span]));
                    }
                }
            }
        }
        collect(text, &span.children, line, seen);
    }
}

/// The doodles of `text`, whose lines are `blocks`, each with the
/// doodle's spans it hangs on.
fn found<'b>(text: &str, blocks: &'b [Block]) -> Vec<Found<'b>> {
    let mut so_far = Walk::default();
    for block in blocks.iter().filter(|b| !b.as_written()) {
        collect(text, &block.spans, block.line, &mut so_far);
    }
    so_far.found
}

/// Every doodle of `text`, in the order a walk of its lines from the top
/// meets them: a ring at its span, an arrow at the later of its ends, a
/// span before the spans inside it.
pub fn all(text: &str) -> Vec<Doodle> {
    let blocks = parsed(text);
    found(text, &blocks)
        .into_iter()
        .map(|(doodle, _)| doodle)
        .collect()
}

/// `text` with a ring around the words `start..end`, or around the word
/// at a cursor; the selection keeps what it selected. The words are taken
/// as [`arrow`] takes an end; when they are the words of a doodle's span
/// already, its braces get `.ring`, else they become a span
/// `[words]{.ring}`. As it was when they are no words to hang on or have
/// a ring already.
pub fn ring(text: &str, start: usize, end: usize) -> Change {
    let (s, e) = ordered(text, start, end);
    let blocks = parsed(text);
    match target(text, &blocks, s, e).and_then(|t| put(text, t, RING)) {
        Some(edits) => apply(text, edits, s, e),
        None => unchanged(text, s, e),
    }
}

/// `text` with an arrow from the words `from` to the words `to`, each the
/// word at a cursor when it is one offset; the selection is that of its
/// end, kept on what it selected. A selection is taken without the spaces
/// at its ends and within one line's content, inside one cell of a table;
/// it may not cut a part, code, a web address, a tag or a box, and it
/// lies in no code block and no image. The arrow takes the lowest number
/// no doodle's span of `text` names; each end, the words of a doodle's
/// span already, gets its name in that span's braces, else becomes a span
/// of its own. As it was when either end is no words to hang on, when the
/// two overlap, or when every number is taken.
pub fn arrow(text: &str, from: (usize, usize), to: (usize, usize)) -> Change {
    let (s, e) = ordered(text, to.0, to.1);
    let blocks = parsed(text);
    let (fs, fe) = ordered(text, from.0, from.1);
    let (Some(start), Some(finish)) = (target(text, &blocks, fs, fe), target(text, &blocks, s, e))
    else {
        return unchanged(text, s, e);
    };
    if start.1 < finish.2 && finish.1 < start.2 {
        return unchanged(text, s, e);
    }
    let Some(number) = free(text, &blocks) else {
        return unchanged(text, s, e);
    };
    let (Some(first), Some(second)) = (
        put(text, start, &format!("{FROM}{number}")),
        put(text, finish, &format!("{TO}{number}")),
    ) else {
        return unchanged(text, s, e);
    };
    // In the order they lie in, so edits at one offset keep it.
    let edits = if start.1 < finish.1 {
        first.into_iter().chain(second).collect()
    } else {
        second.into_iter().chain(first).collect()
    };
    apply(text, edits, s, e)
}

/// `text` without `doodle`, one of [`all`] of it, found again by its
/// number or, a ring, by where its span starts: its name goes from the
/// braces of each span it hangs on, and a span left with none loses its
/// marks, its words staying as they are. The cursor goes to the start of
/// the words of its first anchor. As it was when `text` has no such
/// doodle.
pub fn remove(text: &str, doodle: &Doodle) -> Change {
    let first = |d: &Doodle| d.anchors().first().map_or(0, |a| a.content_start);
    let cursor = floor(text, first(doodle));
    let blocks = parsed(text);
    let doodles = found(text, &blocks);
    let matched = doodles.iter().find(|(d, _)| match (d, doodle) {
        (Doodle::Ring { at: a }, Doodle::Ring { at: b }) => a.start == b.start,
        (Doodle::Arrow { number: a, .. }, Doodle::Arrow { number: b, .. }) => a == b,
        _ => false,
    });
    let Some((hit, spans)) = matched else {
        return unchanged(text, cursor, cursor);
    };
    let gone = match hit {
        Doodle::Ring { .. } => vec![RING.to_string()],
        Doodle::Arrow { number, .. } => vec![format!("{FROM}{number}"), format!("{TO}{number}")],
    };
    let edits = spans
        .iter()
        .zip(&gone)
        .flat_map(|(span, name)| {
            let kept: Vec<&str> = names(text, span)
                .into_iter()
                .filter(|n| *n != name.as_str())
                .collect();
            renamed(span, &kept)
        })
        .collect();
    let at = first(hit);
    apply(text, edits, at, at)
}

/// The lowest number of an arrow no doodle's span of `text`, whose lines
/// are `blocks`, names; `None` when every one is taken.
fn free(text: &str, blocks: &[Block]) -> Option<u32> {
    fn walk(text: &str, spans: &[Span], used: &mut BTreeSet<u32>) {
        for span in spans {
            if span.kind == SpanKind::Doodle {
                used.extend(
                    names(text, span)
                        .into_iter()
                        .filter_map(|n| arrow_end(n).map(|(number, _)| number)),
                );
            }
            walk(text, &span.children, used);
        }
    }
    let mut used = BTreeSet::new();
    for block in blocks.iter().filter(|b| !b.as_written()) {
        walk(text, &block.spans, &mut used);
    }
    (1..=MOST_ARROWS).find(|n| !used.contains(n))
}

/// The words a doodle hangs on, the line they lie on and where.
type Target<'b> = (&'b Block, usize, usize);

/// The words a doodle may hang on in `s..e` of `text`, whose lines are
/// `blocks`; the word at a cursor. `None` when there are none or they
/// cannot hang one: across lines, in a code block, an image or a table's
/// delimiter row, beyond a table's cell, cutting a part, a web address, a
/// tag or a box.
fn target<'b>(text: &str, blocks: &'b [Block], s: usize, e: usize) -> Option<Target<'b>> {
    let block = blocks.get(line_at(text, s))?;
    if block.as_written() || block.hidden() {
        return None;
    }
    let (from, to) = if s == e {
        let (from, to) = word_at(text, s);
        if from < block.content_start {
            return None;
        }
        (from, to)
    } else {
        let (first, last) = touched(text, blocks, s, e);
        if first != last {
            return None;
        }
        trimmed(text, s.max(block.content_start), e.min(block.end))
    };
    if from >= to {
        return None;
    }
    if let (Some(table), Some(row)) = (&block.table, block.row) {
        let row = table.rows.get(row)?;
        if !row.cells.iter().any(|c| c.start <= from && to <= c.end) {
            return None;
        }
    }
    let cuts = |a: usize, b: usize| a < to && from < b && !(from <= a && b <= to);
    if autolinks(text).iter().any(|&(a, b)| cuts(a, b))
        || tags(text).iter().any(|t| cuts(t.start, t.end))
        || text_boxes::find(text).iter().any(|b| cuts(b.start, b.end))
        || !fits(&block.spans, from, to)
    {
        return None;
    }
    Some((block, from, to))
}

/// Whether a span `from..to` fits among `spans`: each part it touches
/// lies within it, or holds it in its content and the span fits among the
/// parts there; a run shown as written may be cut, an escaped character
/// and code may not.
fn fits(spans: &[Span], from: usize, to: usize) -> bool {
    for span in spans {
        if span.end <= from || to <= span.start {
            continue;
        }
        if from <= span.start && span.end <= to {
            continue;
        }
        if span.written() {
            continue;
        }
        if matches!(span.kind, SpanKind::Text | SpanKind::Code)
            || from < span.content_start
            || span.content_end < to
        {
            return false;
        }
        return fits(&span.children, from, to);
    }
    true
}

/// The edits that hang the doodle `name` on the words of `target`: in the
/// braces of the innermost doodle's span whose words or whole they are,
/// else as a span of their own; `None` when that span has it.
fn put<'t>(text: &'t str, (block, from, to): Target<'_>, name: &'t str) -> Option<Vec<Edit>> {
    let holder = deepest(&block.spans, SpanKind::Doodle, &|span| {
        (span.content_start == from && span.content_end == to)
            || (span.start == from && span.end == to)
    });
    let Some(holder) = holder else {
        return Some(vec![
            Edit {
                at: from,
                remove: 0,
                insert: "[".to_string(),
                after: true,
            },
            Edit {
                at: to,
                remove: 0,
                insert: format!("]{{.{name}}}"),
                after: false,
            },
        ]);
    };
    let mut names = names(text, holder);
    if names.contains(&name) {
        return None;
    }
    names.push(name);
    Some(renamed(holder, &names))
}

/// The edits that give the doodle's span `span` the braces of `names`,
/// written anew, or take its marks off when there are none.
fn renamed(span: &Span, names: &[&str]) -> Vec<Edit> {
    if names.is_empty() {
        return unwrap_span(span);
    }
    let marks: Vec<String> = names.iter().map(|n| format!(".{n}")).collect();
    vec![Edit {
        at: span.content_end.saturating_add(1),
        remove: span.end.saturating_sub(span.content_end.saturating_add(1)),
        insert: format!("{{{}}}", marks.join(" ")),
        after: true,
    }]
}

#[cfg(test)]
mod tests;
