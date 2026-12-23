//! Boxes in user text (ADR 0035), as the Dart core's `text_boxes.dart`
//! finds, makes and shows them: a ☐, ✅ or ❌ anywhere in a Note's or a
//! Section's text that carries an id of its own, written right after it
//! in invisible tag characters, so a tick can name it. The glyph in the
//! text is the box's starting state; each tick is an entry of its own
//! beside the text ([`crate::boxes::Boxes`]). Saving a text gives every
//! bare glyph an id ([`convert`]).
//!
//! A box is ☐, ✅ or ❌, one variation selector after it (U+FE0E or
//! U+FE0F) belonging to it, then [`ID_LENGTH`] tag characters, each a
//! digit or a small letter (U+E0030–U+E0039, U+E0061–U+E007A), then a
//! cancel tag (U+E007F). A zero-width joiner after the glyph, or after
//! its selector, makes it part of another emoji, which is no box. An id
//! that shows up a second time in a text makes no second box. Offsets
//! are in UTF-8 bytes here, where the Dart core counts UTF-16 code
//! units.

use std::cell::RefCell;
use std::collections::{BTreeMap, BTreeSet};

use chrono::{DateTime, Utc};
use sha2::{Digest, Sha256};

use crate::error::{Error, Result};
use crate::markdown;
use crate::text_format;

/// The state a box shows, and the character it is written as.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum BoxState {
    /// ☐: not done yet.
    Open,
    /// ✅: done.
    Done,
    /// ❌: failed, or not to be done.
    Failed,
}

impl BoxState {
    /// Every state, in the Dart core's order.
    pub const ALL: [BoxState; 3] = [BoxState::Open, BoxState::Done, BoxState::Failed];

    /// The character the box is written as, without a variation
    /// selector.
    pub fn glyph(self) -> char {
        match self {
            BoxState::Open => '\u{2610}',
            BoxState::Done => '\u{2705}',
            BoxState::Failed => '\u{274C}',
        }
    }

    /// Its name, as a tick stores it.
    pub fn name(self) -> &'static str {
        match self {
            BoxState::Open => "open",
            BoxState::Done => "done",
            BoxState::Failed => "failed",
        }
    }

    /// The state named `name` as a tick stores it.
    pub fn named(name: Option<&str>) -> Option<BoxState> {
        match name {
            Some("open") => Some(BoxState::Open),
            Some("done") => Some(BoxState::Done),
            Some("failed") => Some(BoxState::Failed),
            _ => None,
        }
    }

    fn of_glyph(c: char) -> Option<BoxState> {
        BoxState::ALL.into_iter().find(|s| s.glyph() == c)
    }
}

/// A box as the source text holds it: its id, the state its glyph shows
/// (the starting state), and where it lies in bytes: the glyph from
/// `start`, a variation selector after it included, up to `id_start`;
/// the id from there up to `end`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FoundBox {
    pub id: String,
    pub state: BoxState,
    pub start: usize,
    pub id_start: usize,
    pub end: usize,
}

/// One tick of a box: the state it set, when (`at`, its entry's date),
/// the Device that wrote it, and whether that is one of the user's own.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct BoxTick {
    pub state: BoxState,
    pub at: DateTime<Utc>,
    pub device: String,
    pub own: bool,
}

/// A box as it shows: its id, the state it shows now and the one its
/// glyph started with (`starting`), its glyph `start..end` in the shown
/// text ([`shown`]), where the whole box lies in the source text,
/// `source_start..source_end` with its id from `id_start`, and its latest
/// tick, `None` while nobody ticked it. Offsets in bytes.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ShownBox {
    pub id: String,
    pub state: BoxState,
    pub starting: BoxState,
    pub start: usize,
    pub end: usize,
    pub source_start: usize,
    pub id_start: usize,
    pub source_end: usize,
    pub last: Option<BoxTick>,
}

/// A text as it shows: every box with the glyph of its current state,
/// without its id, and the boxes in it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ShownText {
    pub text: String,
    pub boxes: Vec<ShownBox>,
}

/// How many characters an id has.
pub const ID_LENGTH: usize = 4;

/// The characters of an id, as a tick names it.
pub const ID_ALPHABET: &str = "0123456789abcdefghijklmnopqrstuvwxyz";

const TEXT_STYLE: char = '\u{FE0E}';
const EMOJI_STYLE: char = '\u{FE0F}';
const JOINER: char = '\u{200D}';
const TAG_BASE: u32 = 0xE0000;
const CANCEL_TAG: char = '\u{E007F}';
/// The bytes of one tag character in UTF-8.
const TAG_BYTES: usize = 4;

fn id_char(c: char) -> bool {
    c.is_ascii_digit() || c.is_ascii_lowercase()
}

/// Whether `id` has the shape of a box id.
pub fn is_id(id: &str) -> bool {
    id.chars().count() == ID_LENGTH && id.chars().all(id_char)
}

/// A glyph [`scan`] found, as it describes.
struct Scanned {
    id: Option<String>,
    state: BoxState,
    start: usize,
    id_start: usize,
    end: usize,
    repeated: bool,
}

/// Every ☐, ✅ and ❌ of `text` that is no part of another emoji: from
/// `start`, to `id_start` after a variation selector, to `end` after its
/// id when it has one, else `end == id_start`. `repeated` when its id
/// came up before in the text.
fn scan(text: &str) -> Vec<Scanned> {
    let mut found = Vec::new();
    let mut seen = BTreeSet::new();
    let mut at = 0;
    while let Some(c) = text.get(at..).unwrap_or_default().chars().next() {
        let start = at;
        at = at.saturating_add(c.len_utf8());
        let Some(state) = BoxState::of_glyph(c) else {
            continue;
        };
        let mut id_start = at;
        if let Some(next @ (TEXT_STYLE | EMOJI_STYLE)) =
            text.get(id_start..).unwrap_or_default().chars().next()
        {
            id_start = id_start.saturating_add(next.len_utf8());
        }
        if text.get(id_start..).unwrap_or_default().starts_with(JOINER) {
            // Part of another emoji; what follows is read on its own.
            at = id_start;
            continue;
        }
        let id = id_at(text, id_start);
        let end = if id.is_some() {
            id_start.saturating_add(TAG_BYTES * (ID_LENGTH + 1))
        } else {
            id_start
        };
        let repeated = id.as_ref().is_some_and(|id| !seen.insert(id.clone()));
        found.push(Scanned {
            id,
            state,
            start,
            id_start,
            end,
            repeated,
        });
        at = end;
    }
    found
}

/// The id written at `at` in `text`, or `None` when there is none.
fn id_at(text: &str, at: usize) -> Option<String> {
    let mut chars = text.get(at..)?.chars();
    let mut id = String::new();
    for _ in 0..ID_LENGTH {
        let c = chars.next()?;
        let ascii = char::from_u32((c as u32).checked_sub(TAG_BASE)?)?;
        if !id_char(ascii) {
            return None;
        }
        id.push(ascii);
    }
    (chars.next()? == CANCEL_TAG).then_some(id)
}

/// The id `id` as it is written after a glyph: its tag characters and
/// the cancel tag.
pub fn encode_id(id: &str) -> String {
    id.chars()
        .filter_map(|c| char::from_u32(TAG_BASE.saturating_add(c as u32)))
        .chain(std::iter::once(CANCEL_TAG))
        .collect()
}

/// Every box in `text`, in the order they come.
pub fn find(text: &str) -> Vec<FoundBox> {
    // A box has an id, and a text without the first byte every character
    // of an id is written with holds none: it is not read character by
    // character (obf-1385).
    if !may_hold_id(text) {
        return Vec::new();
    }
    if text.len() < KEPT_FROM {
        return found(text);
    }
    KEPT.with(|kept| {
        let mut kept = kept.borrow_mut();
        let boxes = match kept.as_ref() {
            Some((was, boxes)) if was == text => return boxes.clone(),
            Some((was, boxes)) => moved(was, boxes, text).unwrap_or_else(|| found(text)),
            None => found(text),
        };
        *kept = Some((text.to_string(), boxes.clone()));
        boxes
    })
}

/// From how many bytes on a text's boxes are kept by [`find`].
const KEPT_FROM: usize = 16 * 1024;

thread_local! {
    /// The long text [`find`] read last in this thread, and its boxes
    /// (obf-1385): an editor asks for the boxes of a text of 500,000
    /// characters several times in each frame, and a letter typed moves
    /// most of them without changing one.
    static KEPT: RefCell<Option<(String, Vec<FoundBox>)>> = const { RefCell::new(None) };
}

/// How many bytes `a` and `b` share at their start.
pub fn shared_start(a: &[u8], b: &[u8]) -> usize {
    const CHUNK: usize = 4096;
    let mut at = 0_usize;
    for (x, y) in a.chunks(CHUNK).zip(b.chunks(CHUNK)) {
        if x != y {
            return at.saturating_add(x.iter().zip(y).take_while(|(p, q)| p == q).count());
        }
        at = at.saturating_add(x.len().min(y.len()));
    }
    at
}

/// How many bytes `a` and `b` share at their end.
pub fn shared_end(a: &[u8], b: &[u8]) -> usize {
    const CHUNK: usize = 4096;
    let mut at = 0_usize;
    for (x, y) in a.rchunks(CHUNK).zip(b.rchunks(CHUNK)) {
        if x != y {
            let more = x.iter().rev().zip(y.iter().rev());
            return at.saturating_add(more.take_while(|(p, q)| p == q).count());
        }
        at = at.saturating_add(x.len().min(y.len()));
    }
    at
}

/// The lines in which `was` and `text` differ, as bytes of each: from
/// the start of the first such line, the same in both, to the end of the
/// last in `was` and in `text`. `None` when a bound is no character's.
pub fn changed_lines(was: &str, text: &str) -> Option<(usize, usize, usize)> {
    let (a, b) = (was.as_bytes(), text.as_bytes());
    let start = shared_start(a, b);
    let end = shared_end(a.get(start..)?, b.get(start..)?);
    let from = a
        .get(..start)?
        .iter()
        .rposition(|&c| c == b'\n')
        .map_or(0, |at| at.saturating_add(1));
    let to = |bytes: &[u8]| {
        let shared = bytes.len().saturating_sub(end);
        let after = bytes.get(shared..)?;
        let at = after.iter().position(|&c| c == b'\n');
        Some(at.map_or(bytes.len(), |at| shared.saturating_add(at)))
    };
    let (to_was, to_text) = (to(a)?, to(b)?);
    (was.is_char_boundary(from) && was.is_char_boundary(to_was) && text.is_char_boundary(to_text))
        .then_some((from, to_was, to_text))
}

/// The boxes of `text` from `boxes`, those of `was`, when the lines in
/// which the two differ hold no box's glyph in either: a box lies on one
/// line, so those before stay and those after move with the text.
/// `None` when a glyph is among them, and `text` is read anew.
fn moved(was: &str, boxes: &[FoundBox], text: &str) -> Option<Vec<FoundBox>> {
    let (from, to_was, to_text) = changed_lines(was, text)?;
    let glyph = |c: char| BoxState::of_glyph(c).is_some();
    if was.get(from..to_was)?.chars().any(glyph) || text.get(from..to_text)?.chars().any(glyph) {
        return None;
    }
    let mut out = Vec::with_capacity(boxes.len());
    for b in boxes {
        if b.end <= from {
            out.push(b.clone());
            continue;
        }
        let shift = |at: usize| at.checked_sub(to_was)?.checked_add(to_text);
        out.push(FoundBox {
            id: b.id.clone(),
            state: b.state,
            start: shift(b.start)?,
            id_start: shift(b.id_start)?,
            end: shift(b.end)?,
        });
    }
    Some(out)
}

/// Every box in `text`, read character by character.
fn found(text: &str) -> Vec<FoundBox> {
    scan(text)
        .into_iter()
        .filter(|b| !b.repeated)
        .filter_map(|b| {
            Some(FoundBox {
                id: b.id?,
                state: b.state,
                start: b.start,
                id_start: b.id_start,
                end: b.end,
            })
        })
        .collect()
}

/// `text` as it shows with `ticks`, the latest tick of each box by id:
/// every box with the bare glyph of its current state, the state of its
/// latest tick or else its starting state, and no id. A second box of
/// an id shows its own bare glyph and is no box.
pub fn shown(text: &str, ticks: &BTreeMap<String, BoxTick>) -> ShownText {
    let mut out = String::with_capacity(text.len());
    let mut boxes = Vec::new();
    let mut from = 0;
    for b in scan(text) {
        let Some(id) = b.id else {
            continue;
        };
        out.push_str(text.get(from..b.start).unwrap_or_default());
        from = b.end;
        let last = if b.repeated {
            None
        } else {
            ticks.get(&id).cloned()
        };
        let state = last.as_ref().map_or(b.state, |t| t.state);
        if !b.repeated {
            boxes.push(ShownBox {
                id,
                state,
                starting: b.state,
                start: out.len(),
                end: out.len().saturating_add(state.glyph().len_utf8()),
                source_start: b.start,
                id_start: b.id_start,
                source_end: b.end,
                last,
            });
        }
        out.push(state.glyph());
    }
    out.push_str(text.get(from..).unwrap_or_default());
    ShownText { text: out, boxes }
}

/// Whether `text` may hold a character of a box's id: it holds the byte
/// each of them begins with in UTF-8.
pub fn may_hold_id(text: &str) -> bool {
    text.as_bytes().contains(&0xF3)
}

/// Whether `c` is a character a box's id is written in.
pub fn in_id(c: char) -> bool {
    (TAG_BASE..=CANCEL_TAG as u32).contains(&(c as u32))
}

/// `text` without the ids of its boxes, each with the glyph it was
/// written with: what search and the plain projections read when no
/// ticks are at hand.
pub fn strip(text: &str) -> String {
    if text
        .chars()
        .any(|c| (c as u32) >= TAG_BASE && (c as u32) <= CANCEL_TAG as u32)
    {
        shown(text, &BTreeMap::new()).text
    } else {
        text.to_string()
    }
}

/// `text` with every box written in the bare glyph of its current state
/// by `ticks`, its id kept: what a Sent Item carries, so its receiver
/// starts from the sender's states and the ids stay the same.
pub fn baked(text: &str, ticks: &BTreeMap<String, BoxTick>) -> String {
    let mut out = String::with_capacity(text.len());
    let mut from = 0;
    for b in scan(text) {
        let Some(id) = b.id else {
            continue;
        };
        if b.repeated {
            continue;
        }
        let state = ticks.get(&id).map_or(b.state, |t| t.state);
        out.push_str(text.get(from..b.start).unwrap_or_default());
        out.push(state.glyph());
        from = b.id_start;
    }
    out.push_str(text.get(from..).unwrap_or_default());
    out
}

/// `text` in `format` as it is saved: in a formatted text every task
/// list item, `- [ ] milk` or `- [x] bread`, first becomes an item with a
/// bare ☐ or ✅ ([`markdown::task_boxes`], #263); every bare ☐, ✅ or ❌,
/// one not part of another emoji, becomes a box with a new id, and a box whose
/// id came up before in the text gets a new one. In a formatted text a
/// glyph in inline code, in a code block or in a link's address stays as
/// it is, and in any text one in a web address (#222). Each id is drawn from `new_id`, the store's maker of entity
/// ids, again while it is in the text already.
pub fn convert(
    text: &str,
    format: &str,
    mut new_id: impl FnMut() -> Result<String>,
) -> Result<String> {
    if format == text_format::CODE {
        return Ok(text.to_string());
    }
    // A task list item of GFM is an item with a box (#263).
    let tasks;
    let text = if format == text_format::MARKDOWN {
        tasks = markdown::task_boxes(text, 0, text.len()).text;
        tasks.as_str()
    } else {
        text
    };
    let found = scan(text);
    if found.iter().all(|b| b.id.is_some() && !b.repeated) {
        return Ok(text.to_string());
    }
    let mut used: BTreeSet<String> = found
        .iter()
        .filter(|b| !b.repeated)
        .filter_map(|b| b.id.clone())
        .collect();
    let skipped = if format == text_format::MARKDOWN {
        markdown::literal_ranges(text)
    } else {
        markdown::plain_autolinks(text)
    };
    let mut out = String::with_capacity(text.len());
    let mut from = 0;
    for b in &found {
        if b.id.is_some() && !b.repeated {
            continue;
        }
        if b.id.is_none() && skipped.iter().any(|&(s, e)| b.start >= s && b.start < e) {
            continue;
        }
        let mut id = drawn(&mut new_id)?;
        while used.contains(&id) {
            id = drawn(&mut new_id)?;
        }
        out.push_str(text.get(from..b.id_start).unwrap_or_default());
        out.push_str(&encode_id(&id));
        used.insert(id);
        from = b.end;
    }
    out.push_str(text.get(from..).unwrap_or_default());
    Ok(out)
}

/// What Return does to a line that starts with a box (obf-1154): `text`
/// in `format` right after a line break was typed at `cursor - 1`, the
/// cursor at `cursor` after it, as the editor holds it then; `None` when
/// the break stays as it is. A line starts with a box when after its
/// indent of spaces and tabs, and an optional `-` and blanks, comes a ☐,
/// ✅ or ❌ ([`find`]'s glyph, its selector and id with it). The break
/// after the box, the line's words or some of them still after it, gives
/// the new line the same indent and `-` and a bare ☐ and a space before
/// the words carried over, their blanks in front dropped; the cursor goes
/// before them. The break on a line that holds its box alone is taken
/// back with the indent, the `-` and the box, so the line is empty, the
/// cursor on it. A break before the box, a box later in the line, a Code
/// text (#213) and in a formatted text a box in a code block or in inline
/// code carry nothing. The same in both cores (`text_boxes.dart`); the
/// offsets in bytes. The text and the cursor after it.
pub fn carried_on(text: &str, cursor: usize, format: &str) -> Option<(String, usize)> {
    if format == text_format::CODE || cursor < 1 {
        return None;
    }
    let broke = cursor.saturating_sub(1);
    let before = text.get(..broke)?;
    if text.get(broke..cursor)? != "\n" {
        return None;
    }
    let blank = |c: char| c == ' ' || c == '\t';
    let line_start = before.rfind('\n').map_or(0, |at| at.saturating_add(1));
    let line = before.get(line_start..).unwrap_or_default();
    let mut rest = line.trim_start_matches(blank);
    if let Some(after) = rest.strip_prefix('-') {
        let words = after.trim_start_matches(blank);
        if words.len() < after.len() {
            rest = words;
        }
    }
    let glyph_start = broke.saturating_sub(rest.len());
    let glyph = rest.chars().next()?;
    BoxState::of_glyph(glyph)?;
    let mut box_end = glyph_start.saturating_add(glyph.len_utf8());
    if let Some(next @ (TEXT_STYLE | EMOJI_STYLE)) =
        text.get(box_end..).unwrap_or_default().chars().next()
    {
        box_end = box_end.saturating_add(next.len_utf8());
    }
    if text.get(box_end..).unwrap_or_default().starts_with(JOINER) {
        return None;
    }
    if id_at(text, box_end).is_some() {
        box_end = box_end.saturating_add(TAG_BYTES * (ID_LENGTH + 1));
    }
    if box_end > broke {
        return None;
    }
    if format == text_format::MARKDOWN
        && markdown::literal_ranges(text)
            .iter()
            .any(|&(s, e)| glyph_start >= s && glyph_start < e)
    {
        return None;
    }
    let line_end = text
        .get(cursor..)
        .unwrap_or_default()
        .find('\n')
        .map_or(text.len(), |at| cursor.saturating_add(at));
    let after = text.get(cursor..line_end).unwrap_or_default();
    if text
        .get(box_end..broke)
        .unwrap_or_default()
        .chars()
        .all(blank)
        && after.chars().all(blank)
    {
        let out = format!(
            "{}{}",
            text.get(..line_start).unwrap_or_default(),
            text.get(line_end..).unwrap_or_default()
        );
        return Some((out, line_start));
    }
    let words = cursor.saturating_add(
        after
            .len()
            .saturating_sub(after.trim_start_matches(blank).len()),
    );
    let carried = format!(
        "{}{} ",
        text.get(line_start..glyph_start).unwrap_or_default(),
        BoxState::Open.glyph()
    );
    let out = format!(
        "{}{}{}",
        text.get(..cursor).unwrap_or_default(),
        carried,
        text.get(words..).unwrap_or_default()
    );
    Some((out, cursor.saturating_add(carried.len())))
}

/// Where the box whose glyph is at the byte offset `at` of `text` ends,
/// its variation selector and its id with it; `None` when no ☐, ✅ or ❌
/// is there, or when it is part of another emoji. The same in both cores
/// (`text_boxes.dart`).
pub fn box_end(text: &str, at: usize) -> Option<usize> {
    let glyph = text.get(at..)?.chars().next()?;
    BoxState::of_glyph(glyph)?;
    let mut end = at.saturating_add(glyph.len_utf8());
    let after = text.get(end..).unwrap_or_default();
    if let Some(next @ (TEXT_STYLE | EMOJI_STYLE)) = after.chars().next() {
        end = end.saturating_add(next.len_utf8());
    }
    if text.get(end..).unwrap_or_default().starts_with(JOINER) {
        return None;
    }
    if id_at(text, end).is_some() {
        end = end.saturating_add(TAG_BYTES * (ID_LENGTH + 1));
    }
    Some(end)
}

/// A new id from `new_id`: the first bytes of the SHA-256 of a fresh
/// entity id, each taken modulo the alphabet.
fn drawn(new_id: &mut impl FnMut() -> Result<String>) -> Result<String> {
    let digest = Sha256::digest(new_id()?.as_bytes());
    let alphabet = ID_ALPHABET.as_bytes();
    digest
        .iter()
        .take(ID_LENGTH)
        .map(|b| {
            alphabet
                .get(
                    usize::from(*b)
                        .checked_rem(alphabet.len())
                        .unwrap_or_default(),
                )
                .map(|c| char::from(*c))
                .ok_or_else(|| Error::Invalid("an empty id alphabet".into()))
        })
        .collect()
}

#[cfg(test)]
mod tests;
