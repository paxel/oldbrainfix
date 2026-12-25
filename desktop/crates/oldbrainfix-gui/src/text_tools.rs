//! What the Note editor tells and does about its text as a whole
//! (obf-1180): how many words and characters it holds, the Outline of
//! its headings, and the text with the places the find bar found
//! replaced.
//!
//! A count is kept with its text and, once the text changed, made again
//! from the lines that differ alone ([`counts`], obf-1385); the Outline is
//! read from the blocks the editor already parsed
//! ([`oldbrainfix_core::markdown::parsed`]), and only while it is open.
//! Neither reads a long text whole for each letter typed.

use std::sync::Arc;

use egui::Id;
use oldbrainfix_core::markdown::{self, BlockKind};

use crate::find_marks;

/// How many words and characters `text` holds as it shows: a box's id
/// counts nothing. A word is a run between spaces or line breaks with a
/// letter or a digit in it, so a list's dash and a heading's # are none;
/// every character but a line break counts.
pub fn count(text: &str) -> (usize, usize) {
    let (shown, _) = find_marks::shown_of(text);
    let words = shown
        .split_whitespace()
        .filter(|w| w.chars().any(char::is_alphanumeric))
        .count();
    let characters = shown.chars().filter(|c| !matches!(c, '\n' | '\r')).count();
    (words, characters)
}

/// A text with its [`count`], kept while it is drawn frame after frame.
#[derive(Debug)]
pub struct Counted {
    text: String,
    counts: (usize, usize),
}

impl Counted {
    /// `text` counted whole.
    pub fn of(text: &str) -> Self {
        Self {
            text: text.to_string(),
            counts: count(text),
        }
    }

    /// What the text holds.
    pub fn counts(&self) -> (usize, usize) {
        self.counts
    }

    /// `text` counted by what this text holds (obf-1385): only the lines
    /// in which the two differ are counted, in both, so a letter typed
    /// into a long text counts its line, not the text. A word and a
    /// box's id never reach over a line break, so the counts of lines
    /// add up to the text's.
    pub fn then(&self, text: &str) -> Self {
        let counts = self.changed(text).map_or_else(
            || count(text),
            |(old, new)| {
                let (old, new) = (count(old), count(new));
                (
                    self.counts.0.saturating_sub(old.0).saturating_add(new.0),
                    self.counts.1.saturating_sub(old.1).saturating_add(new.1),
                )
            },
        );
        Self {
            text: text.to_string(),
            counts,
        }
    }

    /// The lines in which this text and `text` differ, of this text and
    /// of `text`: from the start of the first line that differs to the
    /// end of the last, what lies before and after being the same in
    /// both. `None` when they cannot be cut so.
    fn changed<'a>(&'a self, text: &'a str) -> Option<(&'a str, &'a str)> {
        let (old, new) = (self.text.as_bytes(), text.as_bytes());
        let same = old.iter().zip(new).take_while(|(a, b)| a == b).count();
        // Back to the start of the line the first difference lies in.
        let start = old
            .get(..same)?
            .iter()
            .rposition(|b| *b == b'\n')
            .map_or(0, |at| at.saturating_add(1));
        // The same end, not reaching into what the start already holds.
        let room = old.len().min(new.len()).saturating_sub(start);
        let tail = old
            .iter()
            .rev()
            .zip(new.iter().rev())
            .take(room)
            .take_while(|(a, b)| a == b)
            .count();
        // On from the end of the line the last difference lies in.
        let kept = old
            .get(old.len().saturating_sub(tail)..)?
            .iter()
            .position(|b| *b == b'\n')
            .map_or(0, |at| tail.saturating_sub(at));
        Some((
            self.text.get(start..old.len().saturating_sub(kept))?,
            text.get(start..new.len().saturating_sub(kept))?,
        ))
    }
}

/// [`count`] of `text`, kept under `id`: as counted while it is the text
/// counted last, else counted from the lines that changed since
/// ([`Counted::then`]).
pub fn counts(ctx: &egui::Context, id: Id, text: &str) -> (usize, usize) {
    let before: Option<Arc<Counted>> = ctx.data(|d| d.get_temp(id));
    let now = match before {
        Some(before) if before.text == text => return before.counts,
        Some(before) => before.then(text),
        None => Counted::of(text),
    };
    let counts = now.counts;
    ctx.data_mut(|d| d.insert_temp(id, Arc::new(now)));
    counts
}

/// A heading of a formatted text as its Outline lists it: its level, 1
/// or 2, the words it shows, and the byte of the text where those begin.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Heading {
    pub level: u8,
    pub title: String,
    pub at: usize,
}

/// The headings of the formatted `text`, top first; a heading that shows
/// no words is left out.
pub fn outline(text: &str) -> Vec<Heading> {
    markdown::parsed(text)
        .iter()
        .filter_map(|block| {
            let level = match block.kind {
                BlockKind::Heading1 => 1,
                BlockKind::Heading2 => 2,
                _ => return None,
            };
            let title = block.visible();
            let title = title.trim();
            (!title.is_empty()).then(|| Heading {
                level,
                title: title.to_string(),
                at: block.content_start,
            })
        })
        .collect()
}

/// `text` with each of the source byte `ranges` (top first, as the find
/// bar's places lie in it) replaced by `with`; a range that overlaps the
/// one before it or does not lie in `text` stays as it is.
pub fn replaced(text: &str, ranges: &[(usize, usize)], with: &str) -> String {
    let mut out = String::with_capacity(text.len());
    let mut from = 0;
    for &(start, end) in ranges {
        if start < from || end < start {
            continue;
        }
        let (Some(before), Some(_)) = (text.get(from..start), text.get(start..end)) else {
            continue;
        };
        out.push_str(before);
        out.push_str(with);
        from = end;
    }
    out.push_str(text.get(from..).unwrap_or_default());
    out
}

#[cfg(test)]
mod tests;
