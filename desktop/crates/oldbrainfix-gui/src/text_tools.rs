//! What the Note editor tells and does about its text as a whole
//! (obf-1180): how many words and characters it holds, the Outline of
//! its headings, and the text with the places the find bar found
//! replaced.
//!
//! A count is kept per text and made again only when the text changed
//! ([`counts`]); the Outline is read from the blocks the editor already
//! parsed ([`oldbrainfix_core::markdown::parsed`]), and only while it is
//! open. Neither is made anew in each frame on a long text.

use egui::cache::{ComputerMut, FrameCache};
use oldbrainfix_core::markdown::{self, BlockKind};

use crate::find_marks;

/// From how many bytes on a text counts as long: its words and
/// characters are counted again once its typing rests, not for each
/// letter (obf-1385).
pub const LONG: usize = 50_000;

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

/// Counts each text once while it is drawn frame after frame.
#[derive(Default)]
struct Counter;

impl ComputerMut<&str, (usize, usize)> for Counter {
    fn compute(&mut self, text: &str) -> (usize, usize) {
        count(text)
    }
}

type Counted = FrameCache<(usize, usize), Counter>;

/// [`count`] of `text`, counted again only once it changed.
pub fn counts(ctx: &egui::Context, text: &str) -> (usize, usize) {
    ctx.memory_mut(|m| *m.caches.cache::<Counted>().get(text))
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
