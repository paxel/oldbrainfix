//! Images in a formatted text (obf-1183, ADR 0060), as the Dart core's
//! `markdown_image.dart` reads and edits them: a line that is, without
//! the spaces and tabs at its ends, `![alt](photo:<hash>)`, one of the
//! Note's photos placed in the text by the hash it is kept under. The
//! alt text runs to the first `]` that is not escaped, a `\` before ASCII
//! punctuation showing that character; the hash is a blob's name, 64
//! lowercase hex digits. Anything else, an image inside a line among
//! them, shows as written. Offsets are bytes.
//!
//! The text only names the photo. An image shows a photo only when it is
//! one of the photos of the Note or the merged Note whose text holds it
//! ([`Image::shows`]), never another blob of the store by its hash: the
//! text may be another person's. One it does not have, not synced yet or
//! removed, stays in the text and shows as a placeholder; removing an
//! image from the text leaves the photo the Note's, shown beside the
//! text ([`beside`]).

use std::sync::Arc;

use crate::blobs::is_hash;

use super::table::{break_at, first_break};
use super::{Change, Span, SpanKind, blank, floor, line_at, parse, parsed, skip_blank, slice};

/// What an image's destination starts with, the hash after it.
pub const PHOTO: &str = "photo:";

/// An image of a formatted text: the line it is, `start..end` without its
/// line break, that line's number, counted as [`line_at`] counts lines,
/// its alt text between `![` and `]`, `alt_start..alt_end` as written and
/// `alt` as it shows, its escapes resolved, and the hash of the photo it
/// places.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Image {
    pub start: usize,
    pub end: usize,
    pub line: usize,
    pub alt_start: usize,
    pub alt_end: usize,
    pub alt: String,
    pub photo: String,
}

impl Image {
    /// Whether it shows its photo: only when that is one of `photos`, the
    /// photos of the Note or the merged Note whose text holds it, never
    /// another blob by its hash. Else it shows as a placeholder.
    pub fn shows(&self, photos: &[String]) -> bool {
        photos.contains(&self.photo)
    }
}

/// Whether a `\` at `at` escapes the ASCII punctuation after it, before
/// `to`.
fn escaped(bytes: &[u8], at: usize, to: usize) -> bool {
    bytes.get(at) == Some(&b'\\')
        && at.saturating_add(1) < to
        && bytes
            .get(at.saturating_add(1))
            .is_some_and(u8::is_ascii_punctuation)
}

/// The image the line `start..end` of `text`, the line `line`, is.
pub(super) fn image_at(text: &str, (start, end): (usize, usize), line: usize) -> Option<Image> {
    let bytes = text.as_bytes();
    let from = skip_blank(bytes, start, end);
    let mut to = end;
    while to > from && bytes.get(to.saturating_sub(1)).is_some_and(|&c| blank(c)) {
        to = to.saturating_sub(1);
    }
    if !slice(text, from, to).starts_with("![") {
        return None;
    }
    let alt_start = from.saturating_add(2);
    let mut at = alt_start;
    while at < to && bytes.get(at) != Some(&b']') {
        at = at.saturating_add(if escaped(bytes, at, to) { 2 } else { 1 });
    }
    if at >= to {
        return None;
    }
    let photo = slice(text, at, to)
        .strip_prefix("](")?
        .strip_prefix(PHOTO)?
        .strip_suffix(')')?;
    if !is_hash(photo) {
        return None;
    }
    let alt = alt_spans(text, alt_start, at)
        .iter()
        .map(Span::visible)
        .collect();
    Some(Image {
        start,
        end,
        line,
        alt_start,
        alt_end: at,
        alt,
        photo: photo.to_string(),
    })
}

/// The parts of an alt text `from..to` of `text`: runs shown as written
/// and escaped characters.
pub(super) fn alt_spans(text: &str, from: usize, to: usize) -> Vec<Span> {
    let bytes = text.as_bytes();
    let mut spans = Vec::new();
    let (mut run, mut at) = (from, from);
    while at < to {
        if !escaped(bytes, at, to) {
            at = at.saturating_add(1);
            continue;
        }
        if run < at {
            spans.push(Span::literal(text, run, at));
        }
        spans.push(Span {
            kind: SpanKind::Text,
            start: at,
            end: at.saturating_add(2),
            content_start: at.saturating_add(1),
            content_end: at.saturating_add(2),
            text: slice(text, at.saturating_add(1), at.saturating_add(2)).to_string(),
            url: String::new(),
            colour: None,
            size: None,
            highlight: None,
            children: Vec::new(),
        });
        at = at.saturating_add(2);
        run = at;
    }
    if run < to {
        spans.push(Span::literal(text, run, to));
    }
    spans
}

/// Every image of `text`, top first.
pub fn all(text: &str) -> Vec<Arc<Image>> {
    parsed(text)
        .iter()
        .filter_map(|b| b.image.clone())
        .collect()
}

/// The image on the line of the byte offset `offset` of `text`.
pub fn at(text: &str, offset: usize) -> Option<Arc<Image>> {
    let blocks = parsed(text);
    blocks
        .get(line_at(text, floor(text, offset)))?
        .image
        .clone()
}

/// The photos `text` places, by hash, each once, in the order they first
/// come.
pub fn photos(text: &str) -> Vec<String> {
    let mut placed: Vec<String> = Vec::new();
    for image in all(text) {
        if !placed.contains(&image.photo) {
            placed.push(image.photo.clone());
        }
    }
    placed
}

/// The photos of `photos` that `text`, in the format `format`, does not
/// place, in their order: those shown beside the text. A text of another
/// format than [`crate::text_format::MARKDOWN`] places none.
pub fn beside(format: &str, text: &str, photos: &[String]) -> Vec<String> {
    if format != crate::text_format::MARKDOWN {
        return photos.to_vec();
    }
    let placed = self::photos(text);
    photos
        .iter()
        .filter(|p| !placed.contains(p))
        .cloned()
        .collect()
}

/// `text` with an image of the photo `photo`, `![](photo:<hash>)`, its
/// alt text empty, on a line of its own, the cursor at the start of the
/// line after it: at a blank line in place of it; before the words of a
/// line at their start; after the words of a line at their end; in a
/// table, a code block or an image after it, and in a code block that
/// runs to the end of the text before it; anywhere else in a line
/// between its two parts, the line split there. At the end of the text
/// an empty line comes after it. It takes the text's first kind of line
/// break, `\n` when there is none. As it was when `photo` is no hash.
pub fn insert(text: &str, at: usize, photo: &str) -> Change {
    let offset = floor(text, at);
    if !is_hash(photo) {
        return unchanged(text, offset);
    }
    let blocks = parse(text);
    let Some(block) = blocks.get(line_at(text, offset)) else {
        return unchanged(text, offset);
    };
    let br = first_break(text);
    let image = format!("![]({PHOTO}{photo})");
    let bytes = text.as_bytes();
    // After the line `line`: before the line under it, or at the end.
    let after = |line: usize| -> (usize, usize, String) {
        let end = blocks.get(line).map_or(text.len(), |b| b.end);
        if end >= text.len() {
            (end, end, format!("{br}{image}{br}"))
        } else {
            let next = end.saturating_add(break_at(text, end).len());
            (next, next, format!("{image}{br}"))
        }
    };
    let words = skip_blank(bytes, block.start, block.end);
    let mut words_end = block.end;
    while words_end > words
        && bytes
            .get(words_end.saturating_sub(1))
            .is_some_and(|&c| blank(c))
    {
        words_end = words_end.saturating_sub(1);
    }
    // A code block that runs to the end of the text.
    let open = block.code.as_ref().filter(|c| !c.closed);
    let (from, to, insert, cursor) = if let Some(code) = open {
        let insert = format!("{image}{br}");
        let cursor = code.start.saturating_add(insert.len());
        (code.start, code.start, insert, cursor)
    } else if block.table.is_some() || block.code.is_some() || block.image.is_some() {
        let last = block
            .table
            .as_ref()
            .map(|t| t.last_line)
            .or(block.code.as_ref().map(|c| c.last_line))
            .unwrap_or(block.line);
        let (from, to, insert) = after(last);
        let cursor = from.saturating_add(insert.len());
        (from, to, insert, cursor)
    } else if words == block.end {
        // A blank line becomes the image.
        if block.end >= text.len() {
            let insert = format!("{image}{br}");
            let cursor = block.start.saturating_add(insert.len());
            (block.start, block.end, insert, cursor)
        } else {
            let cursor = block
                .start
                .saturating_add(image.len())
                .saturating_add(break_at(text, block.end).len());
            (block.start, block.end, image.clone(), cursor)
        }
    } else if offset <= words {
        let insert = format!("{image}{br}");
        let cursor = block.start.saturating_add(insert.len());
        (block.start, block.start, insert, cursor)
    } else if offset >= words_end {
        let (from, to, insert) = after(block.line);
        let cursor = from.saturating_add(insert.len());
        (from, to, insert, cursor)
    } else {
        let insert = format!("{br}{image}{br}");
        let cursor = offset.saturating_add(insert.len());
        (offset, offset, insert, cursor)
    };
    Change {
        text: format!(
            "{}{insert}{}",
            slice(text, 0, from),
            slice(text, to, text.len())
        ),
        start: cursor,
        end: cursor,
    }
}

/// `text` without the image at `at`, its line gone with the line break
/// after it, or the one before it on the last line, the cursor where it
/// was. The photo stays the Note's, beside the text. As it was where
/// there is none.
pub fn remove(text: &str, at: usize) -> Change {
    let offset = floor(text, at);
    let Some(image) = self::at(text, offset) else {
        return unchanged(text, offset);
    };
    let (mut start, mut end) = (image.start, image.end);
    if end < text.len() {
        end = end.saturating_add(break_at(text, end).len());
    } else if start > 0 {
        start = start.saturating_sub(
            if start >= 2 && text.as_bytes().get(start.saturating_sub(2)..start) == Some(b"\r\n") {
                2
            } else {
                1
            },
        );
    }
    Change {
        text: format!("{}{}", slice(text, 0, start), slice(text, end, text.len())),
        start,
        end: start,
    }
}

/// `text` with the image at `at` moved one block up, past the line above
/// it, a whole table or code block, the cursor at the image's start. As
/// it was where there is none, at the top, or where it would be no image
/// any more.
pub fn move_up(text: &str, at: usize) -> Change {
    moved(text, at, true)
}

/// `text` with the image at `at` moved one block down, as [`move_up`]
/// moves it up; never into a code block that runs to the end of the
/// text.
pub fn move_down(text: &str, at: usize) -> Change {
    moved(text, at, false)
}

fn moved(text: &str, at: usize, up: bool) -> Change {
    let offset = floor(text, at);
    let blocks = parse(text);
    let Some(image) = blocks
        .get(line_at(text, offset))
        .and_then(|b| b.image.clone())
    else {
        return unchanged(text, offset);
    };
    let neighbour = if up {
        image.line.checked_sub(1)
    } else {
        Some(image.line.saturating_add(1))
    };
    let Some(other) = neighbour.and_then(|line| blocks.get(line)) else {
        return unchanged(text, offset);
    };
    // A table or a code block is passed whole.
    let (first, last) = match (&other.table, &other.code) {
        (Some(table), _) => (table.first_line, table.last_line),
        (_, Some(code)) => (code.first_line, code.last_line),
        _ => (other.line, other.line),
    };
    let (Some(top), Some(bottom)) = (blocks.get(first), blocks.get(last)) else {
        return unchanged(text, offset);
    };
    let passed = (top.start, bottom.end);
    let own = (image.start, image.end);
    // `upper` lies above `lower`; the line break between them stays.
    let (upper, lower) = if up { (passed, own) } else { (own, passed) };
    let moved = format!(
        "{}{}{}{}{}",
        slice(text, 0, upper.0),
        slice(text, lower.0, lower.1),
        slice(text, upper.1, lower.0),
        slice(text, upper.0, upper.1),
        slice(text, lower.1, text.len())
    );
    let start = if up {
        upper.0
    } else {
        upper.0.saturating_add(lower.1.saturating_sub(upper.1))
    };
    let still = self::at(&moved, start).is_some_and(|i| i.start == start && i.photo == image.photo);
    if !still {
        return unchanged(text, offset);
    }
    Change {
        text: moved,
        start,
        end: start,
    }
}

fn unchanged(text: &str, offset: usize) -> Change {
    Change {
        text: text.to_string(),
        start: offset,
        end: offset,
    }
}

#[cfg(test)]
mod tests;
