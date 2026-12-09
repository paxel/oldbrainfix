//! Text read out of a Note's file, a Transcript, Photo Text or
//! Attachment Text, as it goes into the Note's own text (obf-1234): a
//! block of its own after the text, under [`HEADER`]. As the Dart core's
//! `ExtractedText`.

use crate::checklists::split_lines;
use crate::markdown;
use crate::text_boxes;
use crate::text_format;
use crate::transcript_prompts::{dart_trim, is_space};

/// The first line of each block, a line to cut along.
pub const SCISSORS: &str = "-----8<--------";

/// The second line of each block.
const TITLE: &str = "# Extracted text";

/// The two lines each block starts with, before the text read out.
pub const HEADER: &str = "-----8<--------\n# Extracted text";

/// The block `text` read out goes into a Note's text in `format` as:
/// [`HEADER`], then the text trimmed, escaped into a formatted text so
/// that it reads as itself ([`text_format::literal`]).
pub fn block(format: &str, text: &str) -> String {
    format!(
        "{HEADER}\n{}",
        text_format::literal(format, dart_trim(text))
    )
}

/// The block the formatted text `text`, read out of a file as Markdown
/// ([`crate::file_text::FileKind::gives_markdown`], obf-1235), goes into
/// a Note's text in `format` as: [`HEADER`], then the text trimmed, as
/// written; into a Note's text that is not formatted, a text that uses
/// no format as it reads ([`markdown::plain`]), so it shows no `\` that
/// escapes a mark. As the Dart core's `ExtractedText.markdownBlock`.
pub fn markdown_block(format: &str, text: &str) -> String {
    let trimmed = dart_trim(text);
    if format != text_format::MARKDOWN && !markdown::uses(trimmed) {
        format!("{HEADER}\n{}", markdown::plain(trimmed))
    } else {
        format!("{HEADER}\n{trimmed}")
    }
}

/// Whether the editor offers to show the Note's text `text` in `format`
/// as formatted text (obf-1235): it is plain, and a block read out into
/// it ([`split`]) uses a format ([`markdown::uses`]).
pub fn offers_formatting(format: &str, text: &str) -> bool {
    format == text_format::PLAIN && split(text).1.iter().any(|b| markdown::uses(b))
}

/// `text` with `block` after it, a blank line between; `block` alone
/// when `text` is blank.
pub fn append(text: &str, block: &str) -> String {
    if dart_trim(text).is_empty() {
        block.to_string()
    } else {
        format!("{}\n\n{block}", text.trim_end_matches(is_space))
    }
}

/// What `after` has appended to `before`, the Note's text as a field
/// showed it, without the ids of their boxes (ADR 0035): the blocks read
/// out meanwhile, to put after what the field holds by [`append`]. Empty
/// when `after` does not go on from `before`.
pub fn appended(before: &str, after: &str) -> String {
    let was = text_boxes::strip(before);
    let was = was.trim_end_matches(is_space);
    let now = text_boxes::strip(after);
    match now.strip_prefix(was) {
        Some(rest) if !rest.is_empty() => dart_trim(rest).to_string(),
        _ => String::new(),
    }
}

/// `text` as it names a Note (obf-1234): from [`name_start`] on. As the
/// Dart core's `ExtractedText.unheaded`.
pub fn unheaded(text: &str) -> &str {
    text.get(name_start(text)..).unwrap_or_default()
}

/// Where the name of a Note whose text is `text` starts (obf-1234): past
/// the [`HEADER`] of a block it starts with, of one right after that too,
/// and the blank lines before and after them, at the first line after
/// them with words; the end of `text` when none follows, 0 when it does
/// not start with a block. A byte offset; the Dart core's
/// `ExtractedText.nameStart` counts the same place in UTF-16 code units.
pub fn name_start(text: &str) -> usize {
    // Where each line starts and ends, at "\n", "\r\n" or "\r".
    let mut lines = Vec::new();
    let mut start = 0;
    let mut after_cr = false;
    for (i, &c) in text.as_bytes().iter().enumerate() {
        if c == b'\n' && after_cr {
            start = i.saturating_add(1);
            after_cr = false;
            continue;
        }
        after_cr = c == b'\r';
        if c == b'\n' || c == b'\r' {
            lines.push((start, i));
            start = i.saturating_add(1);
        }
    }
    lines.push((start, text.len()));
    let row = |k: usize| {
        lines
            .get(k)
            .and_then(|&(a, b)| text.get(a..b))
            .map(dart_trim)
    };
    let mut at = 0;
    let mut headed = false;
    loop {
        let mut i = at;
        while row(i).is_some_and(str::is_empty) {
            i = i.saturating_add(1);
        }
        if row(i) == Some(SCISSORS) && row(i.saturating_add(1)) == Some(TITLE) {
            at = i.saturating_add(2);
            headed = true;
            continue;
        }
        if !headed {
            return 0;
        }
        return lines.get(i).map_or(text.len(), |&(a, _)| a);
    }
}

/// `text` split at each block's [`HEADER`]: what stands before the first
/// one, and the text of each block, in their order.
pub fn split(text: &str) -> (String, Vec<String>) {
    let rows = split_lines(text);
    let starts: Vec<usize> = rows
        .windows(2)
        .enumerate()
        .filter(|(_, pair)| {
            matches!(pair, [cut, title] if dart_trim(cut) == SCISSORS && dart_trim(title) == TITLE)
        })
        .map(|(i, _)| i)
        .collect();
    let Some(&first) = starts.first() else {
        return (text.to_string(), Vec::new());
    };
    let blocks = starts
        .iter()
        .enumerate()
        .map(|(k, &start)| {
            let end = starts
                .get(k.saturating_add(1))
                .copied()
                .unwrap_or(rows.len());
            rows.get(start.saturating_add(2)..end)
                .unwrap_or_default()
                .join("\n")
        })
        .collect();
    (rows.get(..first).unwrap_or_default().join("\n"), blocks)
}

#[cfg(test)]
mod tests;
