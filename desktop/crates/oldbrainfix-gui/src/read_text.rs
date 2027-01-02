//! The texts the Note dialog only shows (#255): another person's text,
//! Sections, Transcripts, Photo Texts and the History. They select as
//! labels do, by a drag, across their lines and formats, and Ctrl+C
//! copies what is selected; a right-click on one opens Copy and Select
//! all at the pointer, and, on a text of the Note open, Search, which
//! puts the words selected into its find bar (obf-1055). Nothing there
//! is edited, so the menu has no Paste.
//!
//! The selection is egui's own, which takes any press for a new one: a
//! right-click would lose it, and so would the click on the menu. So the
//! window keeps a right-click on such a text from the labels, and copies
//! what is selected there and then, as Ctrl+C would, for the menu's
//! Copy. Select all drags over the text, from its first character to its
//! last, as the mouse would, a frame after it is picked, the cells of its
//! tables taking no drag meanwhile.
//!
//! While cells of a table in it are picked (obf-1054,
//! [`crate::cell_pick`]), Copy copies them and Search takes the words of
//! a single cell.
//!
//! What a formatted text shows copies with its formats too (obf-1175):
//! in a frame that copies, each label drawn notes its words and, when it
//! shows a formatted text, which bytes of the Markdown its characters
//! stand for. The words egui copies are found among the labels' again,
//! and the bytes of those selected become HTML through the one writer,
//! [`markdown::html_part`]; the App puts the words and the HTML on the
//! clipboard together ([`take_copy`]). A copy of other texts alone stays
//! egui's.

use std::collections::BTreeMap;

use egui::plugin::Plugin;
use egui::{
    Context, Event, FullOutput, Id, Key, LayerId, Modifiers, OutputCommand, PointerButton, Pos2,
    RawInput, Rect, RichText, Ui, ViewportId, ViewportIdMap,
};
use oldbrainfix_core::markdown;
use oldbrainfix_core::text_boxes::{self, BoxState};

use crate::icons;
use crate::l10n::L10n;

/// A text only shown, where it lay last drawn.
#[derive(Debug, Clone, Copy, PartialEq)]
struct Region {
    rect: Rect,
    layer: LayerId,
    /// Whether its menu offers Search ([`crate::text_menu::searches`]).
    searches: bool,
}

/// The menu, open at `at` over `region`, with what was selected there;
/// where it lay last drawn, and where it was clicked.
#[derive(Debug, Clone, PartialEq)]
struct Open {
    at: Pos2,
    region: Region,
    selected: String,
    /// What is selected as HTML, where it shows a formatted text.
    html: Option<String>,
    rect: Option<Rect>,
    clicked: Option<Pos2>,
}

/// A drag over a whole text, one step a frame: first a frame in which
/// the tables' cells stand down, so the press reaches the words.
#[derive(Debug, Clone, Copy, PartialEq)]
enum Drag {
    Wait(Pos2, Pos2),
    Press(Pos2, Pos2),
    Move(Pos2),
    Release(Pos2),
    Back,
}

/// Which characters of a label show which bytes of its formatted text
/// (obf-1175): each run of them, `(characters, bytes)`.
pub type Run = ((usize, usize), (usize, usize));

/// What a label of a formatted text is drawn from (obf-1175): the
/// Markdown, the runs of its characters ([`Run`]) and the states its
/// boxes show, asked only in a frame that copies.
pub struct Source<'a> {
    pub text: &'a str,
    pub runs: &'a [Run],
    pub boxes: &'a dyn Fn() -> BTreeMap<String, BoxState>,
}

/// A label drawn in a frame that copies: where, its words, and the
/// formatted text it shows, by its place among [`Seen::parts`], with
/// its runs.
#[derive(Debug)]
struct Piece {
    layer: LayerId,
    rect: Rect,
    shown: Vec<char>,
    from: Option<(usize, Vec<Run>)>,
}

/// A formatted text labels drawn in a frame that copies show: its
/// Markdown, known by where it lies while the frame is drawn, and the
/// states of its boxes.
#[derive(Debug)]
struct Part {
    key: (usize, usize),
    text: String,
    boxes: BTreeMap<String, BoxState>,
}

/// The labels drawn in a frame that copies, in the order drawn.
#[derive(Debug, Default)]
struct Seen {
    pieces: Vec<Piece>,
    parts: Vec<Part>,
}

/// The texts only shown and their menu, kept beside egui's selection.
#[derive(Debug, Default)]
pub struct ReadText {
    /// The texts drawn this frame; at its start, those of the last.
    drawn: Vec<Region>,
    open: Option<Open>,
    /// Whether this frame copies what is selected, for the menu.
    copying: bool,
    drag: Option<Drag>,
    /// Where the mouse really is, to go back to after a drag.
    pointer: Option<Pos2>,
    /// The labels drawn in each window's frame that copies (obf-1175).
    seen: ViewportIdMap<Seen>,
    /// Where the primary button was pressed last in each window.
    pressed: ViewportIdMap<Pos2>,
    /// The HTML of what the menu's copy took, for its Copy.
    menu_html: Option<String>,
    /// A copy's words and HTML, for the App of its window to put on the
    /// clipboard.
    copied: Option<(ViewportId, String, String)>,
    /// Whether the labels drawn now copy their words alone.
    plain: bool,
}

impl ReadText {
    /// The text at `pos`, where nothing lies over it.
    fn at(&self, ctx: &Context, pos: Pos2) -> Option<Region> {
        let top = ctx.layer_id_at(pos)?;
        self.drawn
            .iter()
            .copied()
            .find(|r| r.layer == top && r.rect.contains(pos))
    }

    /// Where a drag over all of `region` starts and ends: its first
    /// label's first character and its last label's last.
    fn ends(ctx: &Context, region: Region) -> Option<(Pos2, Pos2)> {
        let labels: Vec<Rect> = ctx.viewport(|v| {
            v.this_pass
                .widgets
                .get_layer(region.layer)
                // A label senses clicks too; a table's cells, which a
                // drag picks (obf-1054), do not.
                .filter(|w| {
                    w.sense.senses_drag()
                        && w.sense.senses_click()
                        && region.rect.contains_rect(w.rect)
                })
                .map(|w| w.rect)
                .collect()
        });
        let first = labels.iter().min_by(|a, b| {
            (a.top(), a.left())
                .partial_cmp(&(b.top(), b.left()))
                .unwrap_or(std::cmp::Ordering::Equal)
        })?;
        let last = labels.iter().max_by(|a, b| {
            (a.bottom(), a.right())
                .partial_cmp(&(b.bottom(), b.right()))
                .unwrap_or(std::cmp::Ordering::Equal)
        })?;
        Some((
            first.left_top() + egui::vec2(1.0, 1.0),
            last.right_bottom() - egui::vec2(1.0, 1.0),
        ))
    }
}

fn is_pointer(event: &Event) -> bool {
    matches!(
        event,
        Event::PointerMoved(_) | Event::PointerButton { .. } | Event::PointerGone
    )
}

fn button(pos: Pos2, pressed: bool) -> Event {
    Event::PointerButton {
        pos,
        button: PointerButton::Primary,
        pressed,
        modifiers: Modifiers::NONE,
    }
}

impl Plugin for ReadText {
    fn debug_name(&self) -> &'static str {
        "read text"
    }

    fn input_hook(&mut self, ctx: &Context, input: &mut RawInput) {
        for event in &input.events {
            match event {
                Event::PointerMoved(pos) => self.pointer = Some(*pos),
                Event::PointerButton {
                    pos,
                    button: PointerButton::Primary,
                    pressed: true,
                    ..
                } => {
                    self.pressed.insert(input.viewport_id, *pos);
                }
                _ => {}
            }
        }
        // Select all: the drag, in place of the mouse.
        if let Some(step) = self.drag.take() {
            input.events.retain(|e| !is_pointer(e));
            let (events, next) = match step {
                Drag::Wait(from, to) => (Vec::new(), Some(Drag::Press(from, to))),
                Drag::Press(from, to) => (
                    vec![Event::PointerMoved(from), button(from, true)],
                    Some(Drag::Move(to)),
                ),
                Drag::Move(to) => (vec![Event::PointerMoved(to)], Some(Drag::Release(to))),
                Drag::Release(to) => (vec![button(to, false)], Some(Drag::Back)),
                // The mouse where it is, the selection made.
                Drag::Back => (
                    self.pointer.map(Event::PointerMoved).into_iter().collect(),
                    None,
                ),
            };
            input.events.extend(events);
            self.drag = next;
            ctx.request_repaint();
            return;
        }
        // A click on the menu is the menu's alone: the labels keep their
        // selection.
        if let Some(open) = &mut self.open
            && let Some(rect) = open.rect
        {
            input.events.retain(|e| match e {
                Event::PointerButton {
                    pos,
                    button: PointerButton::Primary,
                    pressed,
                    ..
                } if rect.contains(*pos) => {
                    if !*pressed {
                        open.clicked = Some(*pos);
                    }
                    false
                }
                _ => true,
            });
        }
        // Esc closes the menu alone.
        if self.open.is_some() {
            let before = input.events.len();
            input.events.retain(|e| {
                !matches!(
                    e,
                    Event::Key {
                        key: Key::Escape,
                        ..
                    }
                )
            });
            if input.events.len() != before {
                self.open = None;
            }
        }
        // Esc ends the cells of a table picked alone (obf-1054): the Note
        // dialog stays. Ctrl+C is theirs, not a field's that kept the
        // keyboard.
        if crate::cell_pick::read_pick(ctx).is_some() {
            let (mut escape, mut copy) = (false, false);
            input.events.retain(|e| match e {
                Event::Key {
                    key: Key::Escape, ..
                } => {
                    escape = true;
                    false
                }
                Event::Copy => {
                    copy = true;
                    false
                }
                _ => true,
            });
            if escape {
                crate::cell_pick::end_any_read(ctx);
                ctx.request_repaint();
            } else if copy {
                crate::cell_pick::ask_copy(ctx);
            }
        }
        // A right-click on a text only shown opens the menu, the labels
        // never seeing it.
        let mut opened = None;
        let drawn: Vec<(Pos2, Option<Region>)> = input
            .events
            .iter()
            .filter_map(|e| match e {
                Event::PointerButton {
                    pos,
                    button: PointerButton::Secondary,
                    ..
                } => Some((*pos, self.at(ctx, *pos))),
                _ => None,
            })
            .collect();
        let mut on = drawn.into_iter();
        input.events.retain(|e| match e {
            Event::PointerButton {
                button: PointerButton::Secondary,
                pressed,
                ..
            } => match on.next() {
                Some((pos, Some(region))) => {
                    if !*pressed {
                        opened = Some((pos, region));
                    }
                    false
                }
                _ => true,
            },
            _ => true,
        });
        if let Some((at, region)) = opened {
            self.open = Some(Open {
                at,
                region,
                selected: String::new(),
                html: None,
                rect: None,
                clicked: None,
            });
            self.copying = true;
            // Only the labels' selection is copied.
            ctx.memory_mut(|m| m.stop_text_input());
            input.events.push(Event::Copy);
            ctx.request_repaint();
        }
    }

    fn on_begin_pass(&mut self, ui: &mut Ui) {
        self.drawn.clear();
        self.seen.remove(&ui.ctx().viewport_id());
    }

    /// After egui's selection put what it copies into the output: with
    /// HTML beside it where it shows a formatted text, for the menu, or
    /// for the App in place of egui's copy (obf-1175).
    fn on_end_pass(&mut self, ui: &mut Ui) {
        let ctx = ui.ctx().clone();
        let viewport = ctx.viewport_id();
        let Some(seen) = self.seen.remove(&viewport) else {
            return;
        };
        let copied = ctx.output(|o| {
            o.commands.iter().rev().find_map(|c| match c {
                OutputCommand::CopyText(text) => Some(text.clone()),
                _ => None,
            })
        });
        let Some(copied) = copied else {
            return;
        };
        let pressed = self.pressed.get(&viewport).copied();
        let Some(html) = seen.html(&copied, pressed) else {
            return;
        };
        if self.copying {
            self.menu_html = Some(html);
            return;
        }
        ctx.output_mut(|o| {
            o.commands
                .retain(|c| !matches!(c, OutputCommand::CopyText(text) if *text == copied));
        });
        self.copied = Some((viewport, copied, html));
        ctx.request_repaint();
    }

    fn output_hook(&mut self, _ctx: &Context, output: &mut FullOutput) {
        if !std::mem::take(&mut self.copying) {
            return;
        }
        let mut selected = String::new();
        output.platform_output.commands.retain(|c| match c {
            OutputCommand::CopyText(text) => {
                selected.push_str(text);
                false
            }
            _ => true,
        });
        let html = self.menu_html.take();
        if let Some(open) = &mut self.open {
            open.selected = selected;
            open.html = html;
        }
    }
}

impl Seen {
    /// The HTML of `copied`, the words egui copied from the labels seen:
    /// `None` unless it is found among them and a formatted text is
    /// among those selected. Where it could be found more than once, the
    /// labels holding `pressed` win.
    fn html(&self, copied: &str, pressed: Option<Pos2>) -> Option<String> {
        let copied: Vec<char> = copied.chars().collect();
        let mut found = Vec::new();
        let mut layers: Vec<LayerId> = Vec::new();
        for piece in &self.pieces {
            if !layers.contains(&piece.layer) {
                layers.push(piece.layer);
            }
        }
        for layer in layers {
            let on: Vec<&Piece> = self.pieces.iter().filter(|p| p.layer == layer).collect();
            let shown: Vec<&[char]> = on.iter().map(|p| p.shown.as_slice()).collect();
            for picked in selections(&shown, &copied) {
                found.push((on.clone(), picked));
            }
        }
        let holds = |(on, picked): &(Vec<&Piece>, Picked)| {
            pressed.is_some_and(|at| {
                picked
                    .iter()
                    .any(|(i, _)| on.get(*i).is_some_and(|p| p.rect.contains(at)))
            })
        };
        let best = found.iter().find(|&f| holds(f)).or(found.first())?;
        let (on, picked) = best;
        if !picked
            .iter()
            .any(|(i, _)| on.get(*i).is_some_and(|p| p.from.is_some()))
        {
            return None;
        }
        let mut out = String::new();
        // The part and the bytes of it selected so far.
        let mut run: Option<(usize, (usize, usize))> = None;
        let flush = |out: &mut String, run: Option<(usize, (usize, usize))>| {
            if let Some((part, range)) = run
                && let Some(part) = self.parts.get(part)
            {
                let html = markdown::html_part(&part.text, range);
                out.push_str(&shown_boxes(&html, &part.boxes));
            }
        };
        for &(i, chars) in picked {
            let piece = on.get(i)?;
            let bytes = piece.from.as_ref().and_then(|(part, runs)| {
                let text = &self.parts.get(*part)?.text;
                Some((*part, source_bytes(&piece.shown, runs, text, chars)?))
            });
            match bytes {
                // On in the same text: one range of it.
                Some((part, (a, b))) if run.is_some_and(|(now, _)| now == part) => {
                    if let Some((_, (from, to))) = &mut run {
                        *from = (*from).min(a);
                        *to = (*to).max(b);
                    }
                }
                Some(next) => {
                    flush(&mut out, run.take());
                    run = Some(next);
                }
                None => {
                    flush(&mut out, run.take());
                    let words: String = piece
                        .shown
                        .get(chars.0..chars.1)
                        .unwrap_or_default()
                        .iter()
                        .collect();
                    out.push_str(&markdown::html(&markdown::escape(&words)));
                }
            }
        }
        flush(&mut out, run);
        (!out.is_empty()).then_some(out)
    }
}

/// Of each label, by its place, the characters selected.
type Picked = Vec<(usize, (usize, usize))>;

/// The most ways [`selections`] finds `copied` in.
const MOST_FOUND: usize = 16;

/// Where `copied`, the words egui's selection copies, lies among the
/// words `shown` of the labels drawn one after another, as egui puts
/// them together: the end of one label, those after it whole, the start
/// of the last, each after a line break or two, a space or nothing; or
/// a part of one label. A label without words is passed over.
fn selections(shown: &[&[char]], copied: &[char]) -> Vec<Picked> {
    let mut found = Vec::new();
    let Some(head) = copied.first() else {
        return found;
    };
    for (i, words) in shown.iter().enumerate() {
        for (a, c) in words.iter().enumerate() {
            if c != head {
                continue;
            }
            let rest = words.get(a..).unwrap_or_default();
            if copied.len() <= rest.len() {
                if rest.starts_with(copied) {
                    found.push(vec![(i, (a, a.saturating_add(copied.len())))]);
                }
            } else if copied.starts_with(rest) {
                let mut picked = vec![(i, (a, words.len()))];
                let after = copied.get(rest.len()..).unwrap_or_default();
                if follows(shown, i.saturating_add(1), after, &mut picked) {
                    found.push(picked);
                }
            }
            if found.len() >= MOST_FOUND {
                return found;
            }
        }
    }
    found
}

/// Whether `rest` of a copy is what the labels from `next` on hold, each
/// after what egui puts between two: noted in `picked`.
fn follows(shown: &[&[char]], mut next: usize, mut rest: &[char], picked: &mut Picked) -> bool {
    while !rest.is_empty() {
        let Some(words) = shown.get(next) else {
            return false;
        };
        if words.is_empty() {
            next = next.saturating_add(1);
            continue;
        }
        let blank = rest
            .iter()
            .take(2)
            .take_while(|c| **c == ' ' || **c == '\n')
            .count();
        let mut went = false;
        for skip in 0..=blank {
            let tail = rest.get(skip..).unwrap_or_default();
            if tail.is_empty() {
                continue;
            }
            if tail.len() <= words.len() {
                if words.starts_with(tail) {
                    picked.push((next, (0, tail.len())));
                    return true;
                }
            } else if tail.starts_with(words) {
                picked.push((next, (0, words.len())));
                rest = tail.get(words.len()..).unwrap_or_default();
                next = next.saturating_add(1);
                went = true;
                break;
            }
        }
        if !went {
            return false;
        }
    }
    true
}

/// The bytes of `text` the characters `from..to` of a label's words
/// `shown` stand for, by its `runs`: within a run shown as written to the
/// byte, a run shown otherwise (a box's glyph, an escaped character)
/// whole. `None` where none of them shows the text.
fn source_bytes(
    shown: &[char],
    runs: &[Run],
    text: &str,
    (from, to): (usize, usize),
) -> Option<(usize, usize)> {
    let mut range: Option<(usize, usize)> = None;
    for &((a, b), (start, end)) in runs {
        if b <= from || a >= to {
            continue;
        }
        let words = shown.get(a..b)?;
        let written: String = words.iter().collect();
        let (s, e) = if text.get(start..end) == Some(written.as_str()) {
            let at = |c: usize| {
                start.saturating_add(
                    words
                        .get(..c.saturating_sub(a))
                        .unwrap_or_default()
                        .iter()
                        .map(|ch| ch.len_utf8())
                        .sum::<usize>(),
                )
            };
            (at(from.max(a)), at(to.min(b)))
        } else {
            (start, end)
        };
        range = Some(match range {
            Some((x, y)) => (x.min(s), y.max(e)),
            None => (s, e),
        });
    }
    range
}

/// `html` with each box in the glyph of its state in `states`, without
/// its id, as Copy text puts it (#323).
fn shown_boxes(html: &str, states: &BTreeMap<String, BoxState>) -> String {
    let mut out = String::with_capacity(html.len());
    let mut at = 0;
    for b in text_boxes::find(html) {
        let Some(before) = html.get(at..b.start) else {
            continue;
        };
        out.push_str(before);
        out.push(states.get(&b.id).copied().unwrap_or(b.state).glyph());
        at = b.end;
    }
    out.push_str(html.get(at..).unwrap_or_default());
    text_boxes::strip(&out)
}

/// Whether the frame drawn now copies what labels select: Ctrl+C or the
/// menu's copy.
fn copies(ctx: &Context) -> bool {
    ctx.input(|i| {
        i.events
            .iter()
            .any(|e| matches!(e, Event::Copy | Event::Cut))
    })
}

/// Notes a label drawn at `rect` with the words `shown`, and what it
/// shows of a formatted text `from`, in a frame that copies (obf-1175).
pub fn note(ui: &Ui, rect: Rect, shown: &str, from: Option<Source<'_>>) {
    if !ui.style().interaction.selectable_labels || !copies(ui.ctx()) {
        return;
    }
    let viewport = ui.ctx().viewport_id();
    let plugin = ui.ctx().plugin_or_default::<ReadText>();
    let mut state = plugin.lock();
    let from = from.filter(|_| !state.plain);
    let seen = state.seen.entry(viewport).or_default();
    let from = from.map(|from| {
        // Known by where it lies, the same while the frame is drawn.
        let key = (from.text.as_ptr() as usize, from.text.len());
        let part = match seen.parts.iter().position(|p| p.key == key) {
            Some(part) => part,
            None => {
                seen.parts.push(Part {
                    key,
                    text: from.text.to_string(),
                    boxes: (from.boxes)(),
                });
                seen.parts.len().saturating_sub(1)
            }
        };
        (part, from.runs.to_vec())
    });
    seen.pieces.push(Piece {
        layer: ui.layer_id(),
        rect,
        shown: shown.chars().collect(),
        from,
    });
}

/// Sets whether the labels drawn from now on copy their words alone,
/// their formats not taken along (obf-1175): the Markdown viewer's,
/// which takes no HTML of its own. Gives what it was.
pub fn plain_copies(ctx: &Context, plain: bool) -> bool {
    let plugin = ctx.plugin_or_default::<ReadText>();
    let mut state = plugin.lock();
    std::mem::replace(&mut state.plain, plain)
}

/// A copy with its HTML the window drawn now is to put on the clipboard,
/// once (obf-1175): the words as they show, and the formatted text.
pub fn take_copy(ctx: &Context) -> Option<(String, String)> {
    let viewport = ctx.viewport_id();
    let plugin = ctx.plugin_or_default::<ReadText>();
    let mut state = plugin.lock();
    if state.copied.as_ref().is_some_and(|c| c.0 == viewport) {
        state.copied.take().map(|(_, text, html)| (text, html))
    } else {
        None
    }
}

/// Whether the frame drawn now copies what is selected for the menu: the
/// right-click's copy, which is no Ctrl+C.
pub fn copying(ctx: &Context) -> bool {
    ctx.plugin_or_default::<ReadText>().lock().copying
}

/// Whether Select all is dragging over a text: the cells of its tables
/// take no drag meanwhile (obf-1054).
pub fn selecting_all(ctx: &Context) -> bool {
    ctx.plugin_or_default::<ReadText>().lock().drag.is_some()
}

/// Marks `rect` as a text only shown: its right-click opens the menu.
pub fn region(ui: &Ui, rect: Rect) {
    let layer = ui.layer_id();
    let searches = crate::text_menu::offers_search(ui.ctx());
    ui.ctx()
        .plugin_or_default::<ReadText>()
        .lock()
        .drawn
        .push(Region {
            rect,
            layer,
            searches,
        });
}

/// The menu, where it is open: Copy, greyed while nothing is selected,
/// Search on a text of the Note open, greyed so too, and Select all.
/// While cells of a table are picked, Copy copies them and Search takes
/// the words of a single cell (obf-1054).
pub fn menu(ctx: &Context, t: &L10n) {
    let plugin = ctx.plugin_or_default::<ReadText>();
    let Some(open) = plugin.lock().open.clone() else {
        return;
    };
    let mut copy = false;
    let mut all = false;
    let mut search = false;
    let cells = crate::cell_pick::read_pick(ctx);
    let words = crate::text_menu::search_words(cells.as_deref().unwrap_or(&open.selected));
    let copies = cells.is_some() || !open.selected.is_empty();
    let shown = egui::Area::new(Id::unique("read text menu"))
        .order(egui::Order::Foreground)
        .fixed_pos(open.at)
        .show(ctx, |ui| {
            egui::Frame::menu(ui.style()).show(ui, |ui| {
                let colour = ui.visuals().text_color();
                let entry = |ui: &mut Ui, icon: char, label: &str, enabled: bool| {
                    let button = egui::Button::new(RichText::new(label).color(colour));
                    let picked =
                        crate::alt_keys::add_enabled(ui, enabled, button, icon, label, colour);
                    let at = |p: Pos2| picked.rect.contains(p);
                    picked.clicked() || (enabled && open.clicked.is_some_and(at))
                };
                copy = entry(ui, icons::COPY, t.menu_copy(), copies);
                if open.region.searches {
                    search = entry(
                        ui,
                        icons::SEARCH,
                        crate::text_menu::search_label(ctx, t),
                        !words.is_empty(),
                    );
                }
                all = entry(ui, icons::SELECT_ALL, t.menu_select_all(), true);
            });
        });
    let pressed_beside = ctx.input(|i| {
        i.pointer.any_pressed()
            && i.pointer
                .press_origin()
                .is_some_and(|at| !shown.response.rect.contains(at))
    });
    let mut state = plugin.lock();
    if copy && cells.is_some() {
        crate::cell_pick::ask_copy(ctx);
    } else if let Some(html) = open.html.clone().filter(|_| copy) {
        // With its formats, for the App to put beside the words.
        state.copied = Some((ctx.viewport_id(), open.selected.clone(), html));
        ctx.request_repaint();
    } else if copy {
        ctx.copy_text(open.selected.clone());
    }
    if all {
        crate::cell_pick::end_any_read(ctx);
        state.drag = ReadText::ends(ctx, open.region).map(|(from, to)| Drag::Wait(from, to));
        ctx.request_repaint();
    }
    if search {
        crate::text_menu::ask_search(ctx, &words);
    }
    if copy || all || search || pressed_beside {
        state.open = None;
    } else if let Some(open) = &mut state.open {
        open.rect = Some(shown.response.rect);
        open.clicked = None;
    }
}

/// Draws a text only shown with `add`, its labels selectable, and marks
/// it for the menu.
pub fn shown<R>(ui: &mut Ui, add: impl FnOnce(&mut Ui) -> R) -> R {
    let drawn = ui.scope(|ui| {
        ui.style_mut().interaction.selectable_labels = true;
        add(ui)
    });
    let rect = drawn.response.rect;
    region(ui, rect.intersect(ui.clip_rect()));
    // A selection dragged from it scrolls the view (#256).
    let dragging = ui.ctx().dragged_id().is_some()
        && ui.input(|i| {
            i.pointer.primary_down() && i.pointer.press_origin().is_some_and(|at| rect.contains(at))
        });
    crate::text_menu::follow(ui, dragging);
    drawn.inner
}

/// Draws `label`, selectable where the labels of `ui` are, as
/// [`egui::Label`] does, but taking part in the selection also while it
/// is scrolled out of view: egui drops a selection whose start or end it
/// did not see in a frame, and a label out of view is not seen. Its text
/// still shows only in view (#256).
pub fn label(ui: &mut Ui, label: egui::Label) -> egui::Response {
    label_from(ui, label, None)
}

/// As [`label`], a line of a formatted text drawn `from` its Markdown:
/// a copy of it takes its formats along (obf-1175).
pub fn label_from(ui: &mut Ui, label: egui::Label, from: Option<Source<'_>>) -> egui::Response {
    if !ui.style().interaction.selectable_labels {
        return ui.add(label);
    }
    let (pos, galley, response) = label.layout_in_ui(ui);
    response.widget_info(|| {
        egui::WidgetInfo::labeled(egui::Role::Label, ui.is_enabled(), galley.text())
    });
    note(ui, response.rect, galley.text(), from);
    let colour = ui.visuals().text_color();
    egui::text_selection::LabelSelectionState::label_text_selection(
        ui,
        &response,
        pos,
        galley,
        colour,
        egui::Stroke::NONE,
    );
    response
}

#[cfg(test)]
mod tests;
