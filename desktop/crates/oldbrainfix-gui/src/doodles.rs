//! Doodles on the words of a formatted text (obf-1184, ADR 0061): a ring
//! around some words, an arrow from some words to others. Nothing of
//! where they lie is kept: each frame draws them from where the words
//! they hang on are laid out, so when the text wraps otherwise, at
//! another width of the window, they go with their words. They are drawn
//! over the text in the ink of [`theme::doodle_ink`] and take no click.
//!
//! A text as it reads gives where the words of its doodles' spans lie as
//! [`DoodleSpot`]s, from the lines it drew ([`paint_read`]); the editor's
//! field draws them from its own galley ([`paint_field`]). The doodles of
//! a text are read once while it is drawn frame after frame, and only a
//! text that holds a doodle's span reads them at all.
//!
//! The format bar puts a ring on with the core's edit at once; an arrow
//! takes two steps, its start kept here ([`start_arrow`]) until its end
//! is picked ([`put_arrow`]) or it is cancelled. The field's right-click
//! menu takes one off ([`at`], [`remove`]).

use std::collections::hash_map::DefaultHasher;
use std::hash::{Hash, Hasher};
use std::sync::Arc;

use egui::cache::{ComputerMut, FrameCache};
use egui::epaint::Shape;
use egui::text::{CharIndex, Galley};
use egui::{Id, Pos2, Rect, Stroke, Ui, Vec2};
use oldbrainfix_core::markdown::doodle::{self, Anchor, Doodle};
use oldbrainfix_core::markdown::{self, Change};

use crate::theme;

/// Where the words of a doodle's span lie as a text drawn shows them:
/// the span, by where it starts in the source, and a rectangle on each
/// row its words are on.
#[derive(Debug, Clone, PartialEq)]
pub struct DoodleSpot {
    pub start: usize,
    pub rects: Vec<Rect>,
}

/// How thick a doodle's line is.
const LINE: f32 = 2.0;

/// The doodles of a text, and where the words of each of their anchors
/// lie in it, in characters, in the order of [`Doodle::anchors`].
struct Laid {
    doodles: Vec<Doodle>,
    chars: Vec<Vec<(usize, usize)>>,
}

impl Laid {
    fn of(text: &str) -> Laid {
        let doodles = doodle::all(text);
        let mut offsets: Vec<usize> = doodles
            .iter()
            .flat_map(Doodle::anchors)
            .flat_map(|a| [a.content_start, a.content_end])
            .collect();
        offsets.sort_unstable();
        offsets.dedup();
        // The character each offset is at, in one walk of the text.
        let mut at = Vec::with_capacity(offsets.len());
        let mut wanted = offsets.iter().copied().peekable();
        let mut chars: usize = 0;
        for (byte, _) in text.char_indices() {
            while wanted.next_if(|&o| o <= byte).is_some() {
                at.push(chars);
            }
            if wanted.peek().is_none() {
                break;
            }
            chars = chars.saturating_add(1);
        }
        at.extend(wanted.map(|_| chars));
        let char_of = |o: usize| {
            offsets
                .binary_search(&o)
                .ok()
                .and_then(|i| at.get(i).copied())
                .unwrap_or(0)
        };
        let chars = doodles
            .iter()
            .map(|d| {
                d.anchors()
                    .into_iter()
                    .map(|a| (char_of(a.content_start), char_of(a.content_end)))
                    .collect()
            })
            .collect();
        Laid { doodles, chars }
    }
}

/// Reads the doodles of each text once while it is drawn frame after
/// frame, forgotten the first frame it is not.
#[derive(Default)]
struct Reader;

impl ComputerMut<&str, Arc<Laid>> for Reader {
    fn compute(&mut self, text: &str) -> Arc<Laid> {
        Arc::new(Laid::of(text))
    }
}

type ReadTexts = FrameCache<Arc<Laid>, Reader>;

/// The doodles of `text`, from what was drawn the frame before where it
/// was.
fn laid(ctx: &egui::Context, text: &str) -> Arc<Laid> {
    ctx.memory_mut(|m| m.caches.cache::<ReadTexts>().get(text).clone())
}

/// Draws the doodles of the formatted `text` whose words a drawing of it
/// laid out at `spots`, over it: a ring around each row of its words, an
/// arrow from its start's words to its end's, only where both are laid
/// out. A text without a doodle's span drawn reads nothing.
pub(crate) fn paint_read(ui: &Ui, text: &str, spots: &[DoodleSpot]) {
    if spots.is_empty() {
        return;
    }
    let laid = laid(ui.ctx(), text);
    let rects = |anchor: &Anchor, _: usize, _: usize| -> Vec<Rect> {
        spots
            .iter()
            .filter(|s| s.start == anchor.start)
            .flat_map(|s| s.rects.iter().copied())
            .collect()
    };
    paint(ui, &laid, rects);
}

/// Draws the doodles of the formatted `text` over its edit field, whose
/// `galley` lies at `origin`, from where its characters are laid out:
/// its marks are in the galley too, dimmed. With `grids`, while its
/// tables are edited as grids over their lines, none whose words are in
/// a table is drawn.
pub fn paint_field(ui: &Ui, text: &str, (galley, origin): (&Galley, Pos2), grids: bool) {
    let laid = laid(ui.ctx(), text);
    if laid.doodles.is_empty() {
        return;
    }
    // The first character of each row, for a look-up of a row by a
    // character, not a walk down the rows for each (obf-1179).
    let mut starts = Vec::with_capacity(galley.rows.len());
    let mut chars: usize = 0;
    for row in &galley.rows {
        starts.push(chars);
        chars = chars.saturating_add(row.char_count_including_newline().0);
    }
    let blocks = grids.then(|| markdown::parsed(text));
    let rects = |anchor: &Anchor, doodle: usize, end: usize| -> Vec<Rect> {
        let in_table = blocks
            .as_ref()
            .and_then(|b| b.get(anchor.line))
            .is_some_and(|b| b.table.is_some());
        let range = laid.chars.get(doodle).and_then(|c| c.get(end));
        match range {
            Some(&range) if !in_table => rows_of(galley, &starts, range)
                .into_iter()
                .map(|r| r.translate(origin.to_vec2()))
                .collect(),
            _ => Vec::new(),
        }
    };
    paint(ui, &laid, rects);
}

/// Where the characters `start..end` of `galley`, whose rows start at the
/// characters `starts`, lie: a rectangle on each row they are on.
fn rows_of(galley: &Galley, starts: &[usize], (start, end): (usize, usize)) -> Vec<Rect> {
    let first = starts.partition_point(|&s| s <= start).saturating_sub(1);
    let mut out = Vec::new();
    for (row, &at) in galley.rows.iter().zip(starts).skip(first) {
        if at >= end {
            break;
        }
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
    }
    out
}

/// Draws the doodles of `laid` in view, the words of each anchor where
/// `rects` puts them, given the anchor, the doodle's place and the
/// anchor's among the doodle's.
fn paint(ui: &Ui, laid: &Laid, rects: impl Fn(&Anchor, usize, usize) -> Vec<Rect>) {
    let stroke = Stroke::new(LINE, theme::doodle_ink(ui.visuals().dark_mode));
    let view = ui.clip_rect();
    let painter = ui.painter();
    for (i, doodle) in laid.doodles.iter().enumerate() {
        match doodle {
            Doodle::Ring { at } => {
                for rect in rects(at, i, 0) {
                    let shape = ring(rect, stroke);
                    if shape.visual_bounding_rect().intersects(view) {
                        painter.add(shape);
                    }
                }
            }
            Doodle::Arrow { from, to, .. } => {
                let shapes = arrow(&rects(from, i, 0), &rects(to, i, 1), stroke);
                let bounds = shapes
                    .iter()
                    .map(Shape::visual_bounding_rect)
                    .reduce(|a, b| a.union(b));
                if bounds.is_some_and(|b| b.intersects(view)) {
                    painter.extend(shapes);
                }
            }
        }
    }
}

/// A ring around the words at `rect`, drawn as by hand: an ellipse a
/// little round them, its end running on past its start a little further
/// out.
pub fn ring(rect: Rect, stroke: Stroke) -> Shape {
    let centre = rect.center();
    let half = rect.size() / 2.0;
    let radius = Vec2::new(half.x * 1.15 + 4.0, half.y * 1.25 + 1.0);
    const POINTS: usize = 48;
    let start = std::f32::consts::PI * 1.1;
    let sweep = std::f32::consts::TAU * 1.07;
    let points = (0..=POINTS)
        .map(|n| {
            let t = n as f32 / POINTS as f32;
            let angle = start + sweep * t;
            // Not quite round, and wider where it ends.
            let wobble = 1.0 + 0.03 * (2.0 * angle + 0.7).sin() + 0.08 * t * t;
            centre + Vec2::new(angle.cos() * radius.x, angle.sin() * radius.y) * wobble
        })
        .collect();
    Shape::line(points, stroke)
}

/// An arrow from the words at `from` to those at `to`, a rectangle on
/// each row they are on: a curved line from the row of the one nearest
/// the other, with a head at its end. Nothing when either is not laid
/// out.
pub fn arrow(from: &[Rect], to: &[Rect], stroke: Stroke) -> Vec<Shape> {
    let nearest = from
        .iter()
        .flat_map(|a| to.iter().map(move |b| (*a, *b)))
        .min_by(|x, y| {
            let d = |(a, b): &(Rect, Rect)| a.center().distance_sq(b.center());
            d(x).total_cmp(&d(y))
        });
    let Some((a, b)) = nearest else {
        return Vec::new();
    };
    let gap = 3.0;
    // On one row, from the top of the one to the top of the other in an
    // arc above them; else from edge to edge in a gentle bend.
    let same_row = (a.center().y - b.center().y).abs() < a.height().min(b.height()) / 2.0;
    let (start, end) = if same_row {
        (
            egui::pos2(a.center().x, a.top() - gap),
            egui::pos2(b.center().x, b.top() - gap),
        )
    } else {
        (
            edge(a.expand(gap), b.center()),
            edge(b.expand(gap), a.center()),
        )
    };
    let along = end - start;
    let length = along.length();
    if length < 1.0 {
        return Vec::new();
    }
    let mut normal = Vec2::new(along.y, -along.x) / length;
    if normal.y > 0.0 {
        normal = -normal;
    }
    let bow = (length * 0.25).clamp(8.0, 60.0);
    let control = start + along / 2.0 + normal * bow;
    const POINTS: usize = 24;
    let curve: Vec<Pos2> = (0..=POINTS)
        .map(|n| {
            let t = n as f32 / POINTS as f32;
            let u = 1.0 - t;
            let p = start.to_vec2() * (u * u)
                + control.to_vec2() * (2.0 * u * t)
                + end.to_vec2() * (t * t);
            p.to_pos2()
        })
        .collect();
    let mut way = end - control;
    if way.length() < 0.5 {
        way = along;
    }
    let way = way.normalized();
    let side = Vec2::new(-way.y, way.x);
    let size = 6.0 + stroke.width * 1.5;
    let head = vec![
        end - way * size + side * size * 0.6,
        end,
        end - way * size - side * size * 0.6,
    ];
    vec![Shape::line(curve, stroke), Shape::line(head, stroke)]
}

/// Where the line from the centre of `rect` towards `toward` leaves it.
fn edge(rect: Rect, toward: Pos2) -> Pos2 {
    let centre = rect.center();
    let d = toward - centre;
    let half = rect.size() / 2.0;
    let scale = |h: f32, d: f32| {
        if d.abs() > f32::EPSILON {
            h / d.abs()
        } else {
            f32::INFINITY
        }
    };
    let t = scale(half.x, d.x).min(scale(half.y, d.y)).min(1.0);
    centre + d * t
}

/// The start of an arrow being put on: in the field `field`, the words
/// `from` of its text as it was, `text`, and the frame its bar last
/// showed it in.
#[derive(Clone, Copy)]
struct Pending {
    field: Id,
    from: (usize, usize),
    text: u64,
    shown: u64,
}

fn pending_id() -> Id {
    Id::unique("doodle arrow from")
}

fn hash_of(text: &str) -> u64 {
    let mut hasher = DefaultHasher::new();
    text.hash(&mut hasher);
    hasher.finish()
}

/// Keeps the words `from` of `text` in the field `field` as the start of
/// an arrow, whose end is picked next; one at a time.
pub fn start_arrow(ctx: &egui::Context, field: Id, text: &str, from: (usize, usize)) {
    let pending = Pending {
        field,
        from,
        text: hash_of(text),
        shown: ctx.cumulative_pass_nr(),
    };
    ctx.data_mut(|d| d.insert_temp(pending_id(), pending));
}

/// The start of the arrow being put on in the field `field` holding
/// `text`; dropped once the text changed since, as its words may have
/// moved.
pub fn arrow_from(ctx: &egui::Context, field: Id, text: &str) -> Option<(usize, usize)> {
    let pending: Pending = ctx.data(|d| d.get_temp(pending_id()))?;
    if pending.field != field {
        return None;
    }
    if pending.text != hash_of(text) {
        cancel_arrow(ctx);
        return None;
    }
    Some(pending.from)
}

/// Whether an arrow is being put on in the field `field`, as kept: the
/// field asks [`keep_arrow`] first, which drops one its text has moved
/// past.
pub fn arrow_pending(ctx: &egui::Context, field: Id) -> bool {
    let pending: Option<Pending> = ctx.data(|d| d.get_temp(pending_id()));
    pending.is_some_and(|p| p.field == field)
}

/// Drops the arrow being put on in the field `field` once its text,
/// `text` now, has changed since its start was picked.
pub fn keep_arrow(ctx: &egui::Context, field: Id, text: &str) {
    arrow_from(ctx, field, text);
}

/// Notes that the bar of the field shows the arrow being put on, this
/// frame: Esc is its, not the dialog's.
pub fn shown_arrow(ctx: &egui::Context) {
    let pass = ctx.cumulative_pass_nr();
    let kept: Option<Pending> = ctx.data(|d| d.get_temp(pending_id()));
    if let Some(mut pending) = kept {
        pending.shown = pass;
        ctx.data_mut(|d| d.insert_temp(pending_id(), pending));
    }
}

/// Whether a format bar showed an arrow being put on in this frame or the
/// one before, whose Esc cancels it.
pub fn arrow_shown(ctx: &egui::Context) -> bool {
    let pending: Option<Pending> = ctx.data(|d| d.get_temp(pending_id()));
    let pass = ctx.cumulative_pass_nr();
    // A frame may take two passes.
    pending.is_some_and(|p| p.shown.saturating_add(2) >= pass)
}

/// Forgets the arrow being put on.
pub fn cancel_arrow(ctx: &egui::Context) {
    ctx.data_mut(|d| d.remove::<Pending>(pending_id()));
}

/// `text` of the field `field` with the arrow being put on there, from
/// its start to the words `to`, the start then forgotten; none when that
/// changes nothing, as when `to` is no words to hang on, and the arrow
/// keeps waiting for its end, as on the phone.
pub fn put_arrow(ctx: &egui::Context, field: Id, text: &str, to: (usize, usize)) -> Option<Change> {
    let from = arrow_from(ctx, field, text)?;
    let changed = doodle::arrow(text, from, to);
    if changed.text == text {
        return None;
    }
    cancel_arrow(ctx);
    Some(changed)
}

/// A doodle to take off, by what finds it again: a ring by where its span
/// starts, an arrow by its number.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Which {
    Ring(usize),
    Arrow(u32),
}

/// The doodles of `text` hanging on a span that holds the selection
/// `start..end`, or the cursor, each once, in the order of the text.
pub fn at(text: &str, (start, end): (usize, usize)) -> Vec<Which> {
    let mut out = Vec::new();
    for found in doodle::all(text) {
        let holds = found
            .anchors()
            .iter()
            .any(|a| a.start <= start && end <= a.end);
        let which = match &found {
            Doodle::Ring { at } => Which::Ring(at.start),
            Doodle::Arrow { number, .. } => Which::Arrow(*number),
        };
        if holds && !out.contains(&which) {
            out.push(which);
        }
    }
    out
}

/// `text` without the doodle `which`; none when it has no such doodle.
pub fn remove(text: &str, which: Which) -> Option<Change> {
    let found = doodle::all(text).into_iter().find(|d| match (d, which) {
        (Doodle::Ring { at }, Which::Ring(start)) => at.start == start,
        (Doodle::Arrow { number, .. }, Which::Arrow(n)) => *number == n,
        _ => false,
    })?;
    let changed = doodle::remove(text, &found);
    (changed.text != text).then_some(changed)
}
