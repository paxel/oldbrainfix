//! Checklists on the desktop's screen (#120, ADR 0030), as the phone's
//! `checklist_view.dart` draws them: the Lines of a Checklist, each with
//! its checkbox and its text, struck through in place once checked, the
//! group of a Line drawn as one frame under it; on a full card checkable,
//! on a compact one "x of y checked"; and the Checklist part of a Note's
//! editor. A Line with a group is drawn in one frame with its group
//! under it (#184).
//!
//! The editor's part lists the Lines with their boxes, close together as
//! one block of text, each typed in place where this Device may change it
//! and new ones typed by anyone with a role in its Area (#141, #184,
//! `line_editing`); for who may change a Line, ⋮ and a right-click on its
//! box's row with Move up, Move down, putting it under the Line above or
//! back to the top level, and Delete; and "Uncheck all" while one is
//! checked. "Show on the Agenda" and "Back to a plain Note" are badges of
//! the Note dialog (#160). Delete asks nothing: the deleted Lines fold
//! under "Removed Lines", each with Restore where this Device may change
//! it, and Ctrl+Z brings the last one back (#268). Alt+Up and Alt+Down
//! in a Line's field move it as Move up and Move down do, and the handle
//! beside its ⋮ drags it up or down within its group or the top level, a
//! line showing the gap it goes into (#283).
//!
//! A Checklist with a Routine or Reminder (#121) shows on its card and in
//! its editor as checked for the Occurrence it is on now, and on the
//! Agenda each Occurrence's row shows its Lines as checked for that
//! Occurrence; a check made there counts for that Occurrence only.
//!
//! A Shopping List's Lines (#122) are drawn by the same rows, with the
//! day a struck one comes back under it and a menu of its own, and the
//! card's menu offers making a Note one (`shopping_view`).

use std::collections::{HashMap, HashSet};

use egui::{Frame, Id, Key, KeyboardShortcut, Modifiers, Rect, RichText, Sense, Ui, WidgetInfo};
use oldbrainfix_core::logins::Logins;
use oldbrainfix_core::person_notes::PersonNotes;
use oldbrainfix_core::sent::SentLine;
use oldbrainfix_core::{
    Checklist, Checklists, DeletedLine, Line, ListOnAgenda, Note, RoutineOccurrence, Sessions,
    ShoppingLists, ShoppingOnAgenda, Store, WallClock,
};

use crate::app::{check, more_button};
use crate::icons;
use crate::l10n::L10n;
use crate::line_editing::{self, FieldOf, TypedLine, TypedLines, Typing};
use crate::shopping_view;
use crate::theme::{self, Tones};

/// A Line as it is drawn: its id, its text, whether it is in the group
/// of the Line above it, whether it shows checked, what shows dimmed
/// under it, as a Sent Item's reappear time, and what shows dimmed beside
/// it at the end of its row, as when a Shopping List's struck Line comes
/// back, "in 3 days" (#328).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ShownLine {
    pub id: String,
    pub text: String,
    pub in_group: bool,
    pub checked: bool,
    pub below: Option<String>,
    pub beside: Option<String>,
}

/// `shown` as clicked while their saves wait (#338), checked on the
/// Occurrence `on`, or on none.
pub fn as_clicked(
    ctx: &egui::Context,
    shown: &[ShownLine],
    on: Option<&RoutineOccurrence>,
) -> Vec<ShownLine> {
    shown
        .iter()
        .map(|line| ShownLine {
            checked: crate::tick_saves::done(
                ctx,
                &crate::tick_saves::line_key(&line.id, on),
                line.checked,
            ),
            ..line.clone()
        })
        .collect()
}

impl ShownLine {
    fn of_line(line: &Line) -> ShownLine {
        ShownLine {
            id: line.id.clone(),
            text: line.text.clone(),
            in_group: line.in_group(),
            checked: line.checked,
            below: None,
            beside: None,
        }
    }

    /// A Line of a Sent Item, a Shopping List's with its reappear time
    /// under it, as the phone's preview shows it.
    fn of_sent(t: &L10n, line: &SentLine) -> ShownLine {
        ShownLine {
            id: line.id.clone(),
            text: line.text.clone(),
            in_group: line.indent,
            checked: line.checked,
            below: line
                .reappear
                .map(|r| t.sent_item_line_reappear(&shopping_view::reappear_label(t, r))),
            beside: None,
        }
    }
}

/// The Lines of `list` as they are drawn.
pub fn shown_lines(list: &Checklist) -> Vec<ShownLine> {
    list.lines.iter().map(ShownLine::of_line).collect()
}

/// The Lines of a Sent Item as they are drawn.
pub fn sent_lines(t: &L10n, lines: &[SentLine]) -> Vec<ShownLine> {
    lines
        .iter()
        .map(|line| ShownLine::of_sent(t, line))
        .collect()
}

/// What the menu of a Line does.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum LineStep {
    Up,
    Down,
    Indent,
    Outdent,
    Delete,
}

/// Something asked of a Checklist, on a card or in the editor.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ChecklistAction {
    /// Makes the Note with this id a Checklist.
    Make(String),
    /// Turns the Checklist of the Note back into a plain Note.
    ToPlain(String),
    /// Unchecks every Line of the Note's Checklist as it shows now.
    UncheckAll(String),
    /// Sets how the Note's Checklist shows on this person's Agenda (#143,
    /// #219).
    OnAgenda(String, ListOnAgenda),
    /// Checks the Line with this id, or unchecks it: for the Occurrence
    /// given, or by its own checks without one.
    Check(String, bool, Option<RoutineOccurrence>),
    /// What a Line's field asked as it was typed in (#141).
    Typed(Typing),
    /// A step of the menu of the Line with this id.
    Step(String, LineStep),
    /// Reads what the menu of the card of the Note with this id offers,
    /// as it opens.
    Menu(String),
    /// Something asked of "Removed Lines" (#268).
    Removed(RemovedAsk),
    /// The Line of the typed row with this key dragged to just before
    /// the row of the other key, or to the end of its group or the top
    /// level (#283).
    Drop(u64, Option<u64>),
}

/// What a Line's handle carries while it is dragged (#283): the id it
/// shows under.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DraggedLine(pub String);

/// A Line's row as drawn, for where a dragged Line goes (#283).
#[derive(Debug, Clone, PartialEq)]
pub struct DragRow {
    pub id: String,
    pub in_group: bool,
    pub rect: Rect,
}

/// Where a dragged Line goes when let go (#283): before the Line with
/// this id, or with `None` at the end of its group or the top level; and
/// the line that shows the gap.
#[derive(Debug, Clone, PartialEq)]
pub struct LineDrop {
    pub before: Option<String>,
    pub y: f32,
    pub x: egui::Rangef,
}

/// Where the Line `dragged` of `rows`, drawn in their order, goes with
/// the pointer at `pos` (#283): among the Lines of its own group, or at
/// the top level with its group, into the gap above the first whose row
/// lies with its middle below the pointer. In the gaps beside itself and
/// away from its level it stays, and nothing is written.
pub fn line_drop(rows: &[DragRow], dragged: &str, pos: egui::Pos2) -> Option<LineDrop> {
    let at = rows.iter().position(|r| r.id == dragged)?;
    let in_group = rows.get(at)?.in_group;
    // The rows of its level, each with the rows of its group under it.
    let mut blocks: Vec<(usize, Rect)> = Vec::new();
    if in_group {
        let start = rows
            .get(..at)?
            .iter()
            .rposition(|r| !r.in_group)?
            .saturating_add(1);
        for (i, row) in rows.iter().enumerate().skip(start) {
            if !row.in_group {
                break;
            }
            blocks.push((i, row.rect));
        }
    } else {
        for (i, row) in rows.iter().enumerate() {
            match blocks.last_mut() {
                Some((_, rect)) if row.in_group => *rect = rect.union(row.rect),
                _ if row.in_group => {}
                _ => blocks.push((i, row.rect)),
            }
        }
    }
    let from = blocks.iter().position(|(i, _)| *i == at)?;
    let (first, last) = (blocks.first()?.1, blocks.last()?.1);
    let level = first.union(last);
    if !level.expand2(egui::vec2(20.0, 15.0)).contains(pos) {
        return None;
    }
    // Over a Line's group, the gap after the group.
    let middle = |i: usize| rows.get(i).map(|r| r.rect.center().y);
    let slot = blocks
        .iter()
        .filter(|(i, _)| middle(*i).is_some_and(|y| y < pos.y))
        .count();
    if slot == from || slot == from.saturating_add(1) {
        return None;
    }
    let (before, y) = match blocks.get(slot) {
        Some((i, rect)) => (Some(rows.get(*i)?.id.clone()), rect.top() - 1.0),
        None => (None, last.bottom() + 1.0),
    };
    Some(LineDrop {
        before,
        y,
        x: level.x_range(),
    })
}

/// The local setting that keeps "Removed Lines" open, on this Device, as
/// the phone's.
pub const LINES_REMOVED_OPEN: &str = "linesRemovedOpen";

/// What "Removed Lines" under a Checklist's or a Shopping List's Lines
/// was asked (#268).
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum RemovedAsk {
    /// Brings the deleted Line with this id back, where it was.
    Restore(String),
    /// Keeps it open, or folded.
    Open(bool),
}

/// The deleted Lines of a list as "Removed Lines" shows them (#268), the
/// last deleted first.
#[derive(Debug, Clone, Default)]
pub struct RemovedLines {
    pub lines: Vec<DeletedLine>,
    /// The ones this Device may bring back, by id.
    pub restorable: HashSet<String>,
    /// Whether it is open, as last left on this Device.
    pub open: bool,
}

impl RemovedLines {
    /// Takes the deleted `lines`, with what `may_edit` allows.
    pub fn read(
        store: &Store,
        lines: Vec<DeletedLine>,
        may_edit: impl Fn(&str) -> oldbrainfix_core::Result<bool>,
    ) -> oldbrainfix_core::Result<Self> {
        let mut restorable = HashSet::new();
        for line in &lines {
            if may_edit(&line.id)? {
                restorable.insert(line.id.clone());
            }
        }
        Ok(Self {
            lines,
            restorable,
            open: store.local_setting(LINES_REMOVED_OPEN)?.as_deref() == Some("true"),
        })
    }
}

/// "Removed Lines" folded under a list's Lines in the Note dialog while
/// it has any (#268), as a Tally's "Removed entries": each deleted Line's
/// text, with Restore below it where this Device may change it.
pub fn removed_lines(
    ui: &mut Ui,
    t: &L10n,
    note: &str,
    removed: &RemovedLines,
    asked: &mut Vec<RemovedAsk>,
) {
    if removed.lines.is_empty() {
        return;
    }
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let open = removed.open;
    let fold = egui::CollapsingHeader::new(RichText::new(t.lines_removed()).color(text))
        .id_salt(("lines removed", note))
        .open(Some(open))
        .show(ui, |ui| {
            for line in &removed.lines {
                ui.label(RichText::new(&line.text).color(weak));
                // The control goes below its text.
                if removed.restorable.contains(&line.id)
                    && crate::alt_keys::button(ui, icons::OPEN_TRASH, t.restore(), text)
                        .on_hover_text(&line.text)
                        .clicked()
                {
                    asked.push(RemovedAsk::Restore(line.id.clone()));
                }
            }
        });
    if fold.header_response.clicked() {
        asked.push(RemovedAsk::Open(!open));
    }
}

/// The Checklist of the selected Note as its editor shows it.
#[derive(Debug, Clone)]
pub struct ChecklistShown {
    pub list: Checklist,
    /// Whether this Device may check its Lines as they show.
    pub checks: bool,
    /// Whether it may add Lines.
    pub adds: bool,
    /// The Lines it may rename, delete, move and indent, by id.
    pub editable: HashSet<String>,
    /// Whether it may turn it back into a plain Note.
    pub plain: bool,
    /// How it shows on this person's Agenda, while "Show on the Agenda"
    /// applies to it: a Checklist without a Routine (#143, #219).
    pub on_agenda: Option<ListOnAgenda>,
    /// Its deleted Lines (#268).
    pub removed: RemovedLines,
}

/// Whether this Device may check the Lines of `list` as it shows: for
/// its Occurrence who may check that off, else who may check the Note's
/// Lines.
pub fn may_check_shown(store: &Store, list: &Checklist) -> oldbrainfix_core::Result<bool> {
    match &list.on {
        Some(on) => store.may_check_off(&on.routine_id),
        None => Checklists::new(store).may_check(&list.note_id),
    }
}

/// Reads the Checklist of the Note `note` as it shows now, days as
/// `wall` shows them, or `None` while it is none; `changes` says whether
/// this Device may change the Note.
pub fn read(
    store: &Store,
    note: &Note,
    changes: bool,
    wall: &WallClock,
) -> oldbrainfix_core::Result<Option<ChecklistShown>> {
    let lists = Checklists::new(store);
    let Some(list) = lists.shown_now(&note.id, wall)? else {
        return Ok(None);
    };
    let mut editable = HashSet::new();
    for line in &list.lines {
        if lists.may_edit(&line.id)? {
            editable.insert(line.id.clone());
        }
    }
    let deleted = lists.deleted_lines(&note.id)?;
    Ok(Some(ChecklistShown {
        checks: may_check_shown(store, &list)?,
        adds: lists.may_check(&note.id)?,
        editable,
        plain: changes && note.text_editable,
        on_agenda: on_agenda(&lists, &note.id)?,
        removed: RemovedLines::read(store, deleted, |id| lists.may_edit(id))?,
        list,
    }))
}

/// How the Checklist of `note` shows on this person's Agenda, or `None`
/// while "Show on the Agenda" does not apply to it (#143, #219): offered
/// while no Line is open too, for when Lines open again.
fn on_agenda(lists: &Checklists, note: &str) -> oldbrainfix_core::Result<Option<ListOnAgenda>> {
    if !lists.may_show_on_agenda(note)? {
        return Ok(None);
    }
    Ok(Some(lists.on_agenda(note)?))
}

/// What the menu of a Note's card offers of a Checklist (#120), a
/// Shopping List (#122) and a Login (obf-1195), read as it opens: making
/// it one, "Show on the Agenda" of a Checklist (#143) and of a Shopping
/// List (#186), unchecking all of its Lines and turning any of them back
/// into a plain Note.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CardMenu {
    pub note: String,
    pub make: bool,
    pub make_shopping: bool,
    /// How the Checklist shows on this person's Agenda, while the choice
    /// applies to it (#219).
    pub on_agenda: Option<ListOnAgenda>,
    /// How the Shopping List shows on this person's Agenda, while the
    /// choice applies to it (#186).
    pub shopping_on_agenda: Option<ShoppingOnAgenda>,
    pub uncheck_all: bool,
    pub to_plain: bool,
    pub make_login: bool,
    pub login_to_plain: bool,
    /// Making it a Person and back (obf-1241).
    pub make_person: bool,
    pub person_to_plain: bool,
}

/// Reads what the card menu of `note` offers, its Checklist as it shows
/// now with days as `wall` shows them.
pub fn card_menu(
    store: &Store,
    note: &Note,
    wall: &WallClock,
) -> oldbrainfix_core::Result<CardMenu> {
    let lists = Checklists::new(store);
    let list = lists.shown_now(&note.id, wall)?;
    let uncheck_all = match &list {
        Some(list) => list.checked_count() > 0 && may_check_shown(store, list)?,
        None => false,
    };
    let shopping = ShoppingLists::new(store);
    let is_list = list.is_some() || shopping.is_shopping_list(&note.id)?;
    let to_plain = is_list && note.text_editable && store.may_change(&note.id)?;
    // A Session Note becomes no list (ADR 0039).
    let session = Sessions::new(store).is_session_note(&note.id)?;
    let logins = Logins::new(store);
    let persons = PersonNotes::new(store);
    Ok(CardMenu {
        note: note.id.clone(),
        make: list.is_none() && !session && lists.may_make(&note.id)?,
        make_shopping: !session && shopping.may_make(&note.id)?,
        on_agenda: on_agenda(&lists, &note.id)?,
        shopping_on_agenda: shopping_view::on_agenda(&shopping, &note.id)?,
        uncheck_all,
        to_plain,
        make_login: logins.may_make(&note.id)?,
        login_to_plain: logins.may_change(&note.id)?,
        make_person: persons.may_make(&note.id)?,
        person_to_plain: persons.may_change(&note.id)?,
    })
}

/// The Lines on the level of `line`: its group, or the top.
fn level<'a>(list: &'a Checklist, line: &Line) -> Vec<&'a Line> {
    match &line.parent {
        Some(parent) => list.group_of(parent),
        None => list.lines.iter().filter(|l| !l.in_group()).collect(),
    }
}

/// The Line `line` goes before when it moves up, or `None` at the top of
/// its level; and whether it can move down: Lines of a group move within
/// it, Lines at the top past the next one with its group.
fn neighbours(list: &Checklist, line: &Line) -> (Option<String>, bool) {
    let level = level(list, line);
    let Some(at) = level.iter().position(|l| l.id == line.id) else {
        return (None, false);
    };
    let before = at
        .checked_sub(1)
        .and_then(|i| level.get(i))
        .map(|l| l.id.clone());
    (before, at.saturating_add(1) < level.len())
}

/// The steps the menu of `line` offers, as `list` stands.
pub fn steps(list: &Checklist, line: &Line) -> Vec<LineStep> {
    let at = list.lines.iter().position(|l| l.id == line.id);
    let (before, after) = neighbours(list, line);
    let mut steps = Vec::new();
    if before.is_some() {
        steps.push(LineStep::Up);
    }
    if after {
        steps.push(LineStep::Down);
    }
    if !line.in_group() && at.is_some_and(|at| at > 0) {
        steps.push(LineStep::Indent);
    }
    if line.in_group() {
        steps.push(LineStep::Outdent);
    }
    steps.push(LineStep::Delete);
    steps
}

/// The steps the menu of the new Line at `at` of `rows` offers, as if it
/// were stored where it shows among the stored Lines (#202).
pub fn new_line_steps(rows: &[TypedLine], at: usize) -> Vec<LineStep> {
    // The stored Lines and it: whether each is it, and in a group.
    let lines: Vec<(bool, bool)> = rows
        .iter()
        .enumerate()
        .filter(|(i, r)| *i == at || r.id.is_some())
        .map(|(i, r)| (i == at, r.in_group))
        .collect();
    let Some(me) = lines.iter().position(|(it, _)| *it) else {
        return Vec::new();
    };
    let grouped = |i: usize| lines.get(i).is_some_and(|(_, g)| *g);
    let in_group = grouped(me) && me > 0;
    // Its level: the Lines of its group, or those at the top.
    let level: Vec<usize> = if in_group {
        let head = lines.iter().take(me).rposition(|(_, g)| !g).unwrap_or(0);
        (head.saturating_add(1)..lines.len())
            .take_while(|&i| grouped(i))
            .collect()
    } else {
        (0..lines.len())
            .filter(|&i| i == me || !grouped(i))
            .collect()
    };
    let Some(on) = level.iter().position(|&i| i == me) else {
        return Vec::new();
    };
    let mut steps = Vec::new();
    if on > 0 {
        steps.push(LineStep::Up);
    }
    if on.saturating_add(1) < level.len() {
        steps.push(LineStep::Down);
    }
    if !in_group && me > 0 {
        steps.push(LineStep::Indent);
    }
    if in_group {
        steps.push(LineStep::Outdent);
    }
    steps.push(LineStep::Delete);
    steps
}

/// Moves `line` one place up on its level.
pub fn move_up(store: &Store, list: &Checklist, line: &Line) -> oldbrainfix_core::Result<()> {
    match neighbours(list, line).0 {
        Some(before) => Checklists::new(store).move_line(&line.id, Some(&before)),
        None => Ok(()),
    }
}

/// Moves `line` one place down on its level: past the next Line of its
/// group, or past the next Line at the top with that one's group.
pub fn move_down(store: &Store, list: &Checklist, line: &Line) -> oldbrainfix_core::Result<()> {
    let lists = Checklists::new(store);
    let level = level(list, line);
    let Some(at) = level.iter().position(|l| l.id == line.id) else {
        return Ok(());
    };
    if let Some(past) = level.get(at.saturating_add(2)) {
        return lists.move_line(&line.id, Some(&past.id));
    }
    if !line.in_group() {
        return lists.move_line(&line.id, None);
    }
    // Last but one of its group: after the group's last Line, under it
    // again.
    let Some(last) = level
        .last()
        .and_then(|last| list.lines.iter().position(|l| l.id == last.id))
    else {
        return Ok(());
    };
    let before = list.lines.get(last.saturating_add(1)).map(|l| l.id.clone());
    lists.move_line(&line.id, before.as_deref())?;
    lists.indent(&line.id, true)
}

/// Moves `line`, dragged, to just before the Line `before` of its
/// level, or to the end of its level: of its group, under it again, or of
/// the list (#283). A Line not of its level stays.
pub fn move_before(
    store: &Store,
    list: &Checklist,
    line: &Line,
    before: Option<&str>,
) -> oldbrainfix_core::Result<()> {
    let lists = Checklists::new(store);
    let level = level(list, line);
    if let Some(before) = before {
        if before == line.id || !level.iter().any(|l| l.id == before) {
            return Ok(());
        }
        return lists.move_line(&line.id, Some(before));
    }
    if !line.in_group() {
        return lists.move_line(&line.id, None);
    }
    if level.last().is_some_and(|last| last.id == line.id) {
        return Ok(());
    }
    // After the group's last Line, under it again.
    let Some(last) = level
        .last()
        .and_then(|last| list.lines.iter().position(|l| l.id == last.id))
    else {
        return Ok(());
    };
    let after = list.lines.get(last.saturating_add(1)).map(|l| l.id.clone());
    lists.move_line(&line.id, after.as_deref())?;
    lists.indent(&line.id, true)
}

/// The label of a Line's ⋮.
pub fn menu_label(t: &L10n, line: &str) -> String {
    format!("{}: {line}", t.more())
}

/// The words of a step of a Line's menu.
fn step_label(t: &L10n, step: LineStep) -> &'static str {
    match step {
        LineStep::Up => t.checklist_move_up(),
        LineStep::Down => t.checklist_move_down(),
        LineStep::Indent => t.checklist_indent(),
        LineStep::Outdent => t.checklist_outdent(),
        LineStep::Delete => t.delete(),
    }
}

/// The keys that take a step while the cursor is in the Line (#283).
fn step_keys(step: LineStep) -> Option<KeyboardShortcut> {
    match step {
        LineStep::Up => Some(KeyboardShortcut::new(Modifiers::ALT, Key::ArrowUp)),
        LineStep::Down => Some(KeyboardShortcut::new(Modifiers::ALT, Key::ArrowDown)),
        _ => None,
    }
}

/// The menu of a Line, from its ⋮ and a right-click on it, Move up and
/// Move down with their keys beside them: the step clicked.
fn line_menu(ui: &mut Ui, t: &L10n, steps: &[LineStep]) -> Option<LineStep> {
    let mut picked = None;
    for step in steps {
        if step_button(ui, t, *step) {
            picked = Some(*step);
        }
    }
    picked
}

/// The entry of `step` in a Line's menu, with its keys beside it, as a
/// Shopping List's menu has Move up and Move down too (#283): whether it
/// was clicked.
pub fn step_button(ui: &mut Ui, t: &L10n, step: LineStep) -> bool {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let words = step_label(t, step);
    if crate::pictograms::on(ui.ctx()) {
        let icon = match step {
            LineStep::Up => icons::ARROW_UP,
            LineStep::Down => icons::ARROW_DOWN,
            LineStep::Indent => icons::INDENT,
            LineStep::Outdent => icons::OUTDENT,
            LineStep::Delete => icons::TRASH,
        };
        let keys = step_keys(step).map(|keys| ui.ctx().format_shortcut(&keys));
        let symbol = crate::pictograms::Symbol::from(icon).keys(keys);
        return crate::pictograms::button(ui, symbol, words, text).clicked();
    }
    let mut button = egui::Button::new(RichText::new(words).color(text));
    if let Some(keys) = step_keys(step) {
        let keys = ui.ctx().format_shortcut(&keys);
        button = button.shortcut_text(RichText::new(keys).color(weak));
    }
    let resp = ui.add(button);
    let left = resp.rect.left() + ui.spacing().button_padding.x;
    crate::alt_keys::mark_after(ui, &resp, words, text, left);
    resp.clicked()
}

/// The handle a Line is dragged by (#283), beside its ⋮: the pointer a
/// hand over it, what it carries once dragged.
fn drag_handle(ui: &mut Ui, t: &L10n, line: &ShownLine, colour: egui::Color32) {
    let label = t.line_drag(&line.text);
    let (rect, resp) = ui.allocate_exact_size(egui::vec2(24.0, 24.0), Sense::drag());
    resp.widget_info(|| WidgetInfo::labeled(egui::Role::Unknown, true, &label));
    theme::icon_button_back(ui, &resp, rect);
    icons::paint(ui.painter(), rect.shrink(2.0), icons::DRAG_HANDLE, colour);
    if resp.drag_started() {
        egui::DragAndDrop::set_payload(ui.ctx(), DraggedLine(line.id.clone()));
    }
    if resp.dragged() {
        ui.ctx().set_cursor_icon(egui::CursorIcon::Grabbing);
    }
    resp.on_hover_cursor(egui::CursorIcon::Grab)
        .on_hover_text(label);
}

/// A Line's text, struck through and dimmed once checked.
fn line_text(ui: &Ui, line: &ShownLine) -> RichText {
    // At the Device's text size (#326, obf-1019).
    let words = RichText::new(&line.text).size(crate::theme::content(ui, 16.0));
    if line.checked {
        words.strikethrough().color(ui.visuals().weak_text_color())
    } else {
        words.color(ui.visuals().text_color())
    }
}

/// The frame a Line with a group is drawn in, `gap` around its rows.
fn group_frame(ui: &Ui, gap: f32) -> Frame {
    let stroke = ui.visuals().weak_text_color().gamma_multiply(0.5);
    Frame::NONE
        .stroke(egui::Stroke::new(1.0, stroke))
        .corner_radius(12.0)
        .inner_margin(egui::Margin::same(gap.max(2.0) as i8))
}

/// Draws `lines` one after another, `gap` apart, a Line with a group in
/// one frame with its group indented under it, every Line by `row`.
fn grouped(ui: &mut Ui, lines: &[ShownLine], gap: f32, row: &mut dyn FnMut(&mut Ui, &ShownLine)) {
    ui.spacing_mut().item_spacing.y = gap;
    let mut rest = lines;
    while let Some((head, after)) = rest.split_first() {
        let size = after.iter().take_while(|l| l.in_group).count();
        // `size` counts Lines of `after`, so never more than it holds.
        let (group, next) = after.split_at_checked(size).unwrap_or((after, &[]));
        rest = next;
        if group.is_empty() {
            row(ui, head);
            continue;
        }
        // The frame holds the Line of the group and the Lines under it.
        group_frame(ui, gap).show(ui, |ui| {
            ui.set_width(ui.available_width());
            row(ui, head);
            let under = egui::Margin {
                left: 20,
                ..egui::Margin::ZERO
            };
            Frame::NONE.inner_margin(under).show(ui, |ui| {
                for line in group {
                    row(ui, line);
                }
            });
        });
    }
}

/// The Lines that have a menu, by id, and the steps the menu of each
/// gives.
pub type LineMenus<'a> = (&'a HashSet<String>, &'a dyn Fn(&str) -> Vec<LineStep>);

/// The Lines that have a menu, by id, and what draws the menu of each,
/// by its id: what was picked in it (#122).
pub type MenuOf<'a, P> = (&'a HashSet<String>, &'a dyn Fn(&mut Ui, &str) -> Option<P>);

/// What was asked of a Line drawn by [`line_rows`]: its checkbox clicked,
/// with whether it is checked now, or something picked in its menu.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum LineAsk<P> {
    Check(String, bool),
    Menu(String, P),
}

/// What draws the field a Line is typed in, in place of its words, in
/// the width given: whether it drew one (#141).
pub type LineField<'f> = dyn FnMut(&mut Ui, &ShownLine, f32) -> bool + 'f;

/// A [`LineField`] lent to the rows that draw it.
pub type FieldFor<'a> = &'a mut LineField<'a>;

/// What draws something at the end of a Line, before its ⋮, such as a
/// Shopping List Line's reappear time badge (#195): what was asked by a
/// click on it.
pub type Trailing<'a, P> = &'a dyn Fn(&mut Ui, &ShownLine) -> Option<P>;

/// The room a [`Trailing`] badge takes at a Line's end.
const TRAILING_ROOM: f32 = 112.0;

/// Where the rows drawn go, each as [`DragRow`], while the Lines with ⋮
/// have a handle to drag them by (#283); without `checked` a checked Line
/// has none, as a Shopping List's struck Lines do not move.
pub struct Drags<'a> {
    pub rows: &'a mut Vec<DragRow>,
    pub checked: bool,
}

/// The Lines of a Checklist, each with its checkbox, checkable with
/// `checks` for the Occurrence `on` (by their own checks without one),
/// and its text, or the field `field` draws for it; with `menus`, the
/// Lines whose ids it holds have ⋮ and a right-click with the steps
/// `steps` gives each, and with `drags` a handle beside ⋮ (#283). What
/// is asked goes to `actions`.
pub fn lines(
    ui: &mut Ui,
    (t, tones): (&L10n, Tones),
    shown: &[ShownLine],
    (checks, on): (bool, Option<&RoutineOccurrence>),
    (menus, field, drags): (Option<LineMenus>, Option<FieldFor>, Option<Drags>),
    actions: &mut Vec<ChecklistAction>,
) {
    let menu = |ui: &mut Ui, id: &str| menus.and_then(|(_, steps)| line_menu(ui, t, &steps(id)));
    let menus = menus.map(|(editable, _)| {
        (
            editable,
            &menu as &dyn Fn(&mut Ui, &str) -> Option<LineStep>,
        )
    });
    let shown = &as_clicked(ui.ctx(), shown, on);
    for asked in line_rows(ui, (t, tones), shown, checks, (menus, field, None), drags) {
        actions.push(match asked {
            LineAsk::Check(id, checked) => ChecklistAction::Check(id, checked, on.cloned()),
            LineAsk::Menu(id, step) => ChecklistAction::Step(id, step),
        });
    }
}

/// How high a Line's box is.
const BOX: f32 = 28.0;

/// How far a Line's words lie below the top of its box, so their line of
/// text stands beside the middle of the box.
const TO_MIDDLE: f32 = 5.0;

/// The Lines `shown`, each with its checkbox, checkable with `checks`,
/// its text, or the field `field` draws for it, and what shows under it;
/// with `menus`, the Lines whose ids it holds have ⋮ and, where no field
/// takes the clicks, a right-click with the menu it draws; with
/// `trailing`, what it draws at each Line's end, before ⋮; with `drags`,
/// the Lines with ⋮ have a handle beside it, a checked one as `drags`
/// says, and the rows go there (#283). What is asked, in the order
/// clicked.
pub fn line_rows<P>(
    ui: &mut Ui,
    (t, tones): (&L10n, Tones),
    shown: &[ShownLine],
    checks: bool,
    (menus, mut field, trailing): (Option<MenuOf<P>>, Option<FieldFor>, Option<Trailing<P>>),
    mut drags: Option<Drags>,
) -> Vec<LineAsk<P>> {
    let weak = ui.visuals().weak_text_color();
    let mut asked = Vec::new();
    // Typed in place, the rows lie close together, as one block of text
    // (#184).
    let gap = if field.is_some() { 0.0 } else { 4.0 };
    let top_down = egui::Layout::top_down(egui::Align::Min);
    ui.vertical(|ui| {
        let handles = drags.is_some();
        grouped(ui, shown, gap, &mut |ui, line| {
            let handle = drags.as_ref().is_some_and(|d| d.checked || !line.checked);
            let row = ui.horizontal(|ui| {
                let toggled = ui
                    .add_enabled_ui(checks, |ui| check(ui, tones, line.checked, &line.text))
                    .inner;
                if toggled.clicked() {
                    asked.push(LineAsk::Check(line.id.clone(), !line.checked));
                }
                let editable = menus.filter(|(editable, _)| editable.contains(&line.id));
                let reserved = if editable.is_some() { 32.0 } else { 0.0 }
                    + if editable.is_some() && handles {
                        28.0
                    } else {
                        0.0
                    }
                    + if trailing.is_some() {
                        TRAILING_ROOM
                    } else {
                        0.0
                    }
                    + beside_width(ui, line);
                let room = (ui.available_width() - reserved).max(40.0);
                // Its words take the right-click where it has a menu.
                let sense = if editable.is_some() {
                    Sense::click()
                } else {
                    Sense::hover()
                };
                let words = ui
                    // As high as the box, the words beside its middle.
                    .allocate_ui_with_layout(egui::vec2(room, BOX), top_down, |ui| {
                        ui.add_space(TO_MIDDLE);
                        words_or_field(ui, line, sense, (field.as_deref_mut(), room))
                    })
                    .inner;
                let Some((_, menu)) = editable else {
                    // The badge at the right edge, where no ⋮ is, and
                    // what shows beside the Line before it.
                    if trailing.is_some() || line.beside.is_some() {
                        let asked_here = ui
                            .with_layout(egui::Layout::right_to_left(egui::Align::Center), |ui| {
                                let asked = trailing.and_then(|trailing| trailing(ui, line));
                                beside(ui, line);
                                asked
                            })
                            .inner;
                        if let Some(step) = asked_here {
                            asked.push(LineAsk::Menu(line.id.clone(), step));
                        }
                    }
                    return;
                };
                let mut picked = None;
                // A pick closes the menu, also one made with the keyboard
                // or a screen reader, which no pointer click closes.
                let mut entries = |ui: &mut Ui| {
                    let step = menu(ui, &line.id);
                    if step.is_some() {
                        ui.close();
                    }
                    picked = picked.take().or(step);
                };
                if let Some(words) = words {
                    words.context_menu(&mut entries);
                }
                // ⋮ at the right edge, as on an Agenda row, what `trailing`
                // draws before it.
                let (more, asked_here) = ui
                    .with_layout(egui::Layout::right_to_left(egui::Align::Center), |ui| {
                        let more = more_button(ui, t, &menu_label(t, &line.text), weak);
                        if handle {
                            drag_handle(ui, t, line, weak);
                        } else if handles {
                            // Its room kept, so the badges stay in line.
                            ui.allocate_exact_size(egui::vec2(24.0, 24.0), Sense::hover());
                        }
                        let asked = trailing.and_then(|trailing| trailing(ui, line));
                        beside(ui, line);
                        (more, asked)
                    })
                    .inner;
                if let Some(step) = asked_here {
                    asked.push(LineAsk::Menu(line.id.clone(), step));
                }
                egui::Popup::menu(&more).show(&mut entries);
                if let Some(step) = picked {
                    asked.push(LineAsk::Menu(line.id.clone(), step));
                }
            });
            if let Some(drags) = drags.as_mut() {
                drags.rows.push(DragRow {
                    id: line.id.clone(),
                    in_group: line.in_group,
                    rect: row.response.rect,
                });
            }
        });
    });
    asked
}

/// How wide what shows beside `line` is, with the gap before it; 0 for
/// none.
fn beside_width(ui: &Ui, line: &ShownLine) -> f32 {
    line.beside.as_ref().map_or(0.0, |beside| {
        let font = egui::FontId::proportional(BESIDE_SIZE);
        let galley = ui.fonts_mut(|f| f.layout_no_wrap(beside.clone(), font, egui::Color32::GRAY));
        galley.size().x + ui.spacing().item_spacing.x
    })
}

/// What shows dimmed beside `line` at the end of its row (#328), in a
/// layout from right to left.
fn beside(ui: &mut Ui, line: &ShownLine) {
    if let Some(beside) = &line.beside {
        let weak = ui.visuals().weak_text_color();
        ui.label(RichText::new(beside).size(BESIDE_SIZE).color(weak));
    }
}

/// The size of what shows dimmed under or beside a Line.
const BESIDE_SIZE: f32 = 13.0;

/// A Line's words, sensing as `sense` says, and under them, dimmed, what
/// shows below it: the response of the words.
fn words(ui: &mut Ui, line: &ShownLine, sense: Sense) -> egui::Response {
    let words = words_or_field(ui, line, sense, (None, 0.0));
    words.unwrap_or_else(|| ui.response())
}

/// A Line's words, sensing as `sense` says, or the field `field` draws
/// for it `width` wide, and under them, dimmed, what shows below it: the
/// response of the words, none for a field.
fn words_or_field<'f>(
    ui: &mut Ui,
    line: &ShownLine,
    sense: Sense,
    (field, width): (Option<&mut LineField<'f>>, f32),
) -> Option<egui::Response> {
    ui.vertical(|ui| {
        ui.spacing_mut().item_spacing.y = 0.0;
        let typed = field.is_some_and(|field| field(ui, line, width));
        let words = (!typed).then(|| ui.add(egui::Label::new(line_text(ui, line)).sense(sense)));
        if let Some(below) = &line.below {
            let weak = ui.visuals().weak_text_color();
            ui.label(RichText::new(below).size(BESIDE_SIZE).color(weak));
        }
        words
    })
    .inner
}

/// A Line's checkbox drawn on a card, where the card takes the clicks:
/// its place, the Line's id, text and whether it shows checked.
#[derive(Debug, Clone)]
pub struct CardBox {
    pub rect: egui::Rect,
    pub line: ShownLine,
}

/// The Lines of a Checklist on a full card (#120), under its text, each
/// checkbox only painted: the card lies over them, so [`card_checks`]
/// takes their clicks once the card is.
pub fn card_lines(ui: &mut Ui, tones: Tones, shown: &[ShownLine]) -> Vec<CardBox> {
    let mut boxes = Vec::new();
    ui.vertical(|ui| {
        grouped(ui, shown, 4.0, &mut |ui, line| {
            ui.horizontal(|ui| {
                let (rect, _) = ui.allocate_exact_size(egui::vec2(28.0, 28.0), Sense::hover());
                paint_box(ui, tones, rect, line.checked, false);
                if line.beside.is_some() {
                    // Its words beside the box's middle, what shows beside
                    // the Line at the right edge.
                    let room = (ui.available_width() - beside_width(ui, line)).max(40.0);
                    let top_down = egui::Layout::top_down(egui::Align::Min);
                    ui.allocate_ui_with_layout(egui::vec2(room, BOX), top_down, |ui| {
                        ui.add_space(TO_MIDDLE);
                        words(ui, line, Sense::hover());
                    });
                    ui.with_layout(egui::Layout::right_to_left(egui::Align::Center), |ui| {
                        beside(ui, line);
                    });
                } else {
                    words(ui, line, Sense::hover());
                }
                boxes.push(CardBox {
                    rect,
                    line: line.clone(),
                });
            });
        });
    });
    boxes
}

pub(crate) fn paint_box(ui: &Ui, tones: Tones, rect: egui::Rect, checked: bool, hovered: bool) {
    if hovered {
        ui.painter()
            .rect_filled(rect, 6.0, ui.visuals().widgets.hovered.weak_bg_fill);
    }
    let (icon, colour) = if checked {
        (icons::CHECKED, tones.accent)
    } else {
        (icons::UNCHECKED, ui.visuals().text_color())
    };
    icons::paint(ui.painter(), rect.shrink(2.0), icon, colour);
}

/// Takes the clicks on the checkboxes `boxes` of the card of the Note
/// `note`, painted by [`card_lines`], checkable with `checks`: the Line
/// clicked and whether it is checked now.
pub fn card_checks(
    ui: &mut Ui,
    tones: Tones,
    note: &str,
    boxes: &[CardBox],
    checks: bool,
) -> Option<(String, bool)> {
    let mut clicked = None;
    let sense = if checks {
        Sense::click()
    } else {
        Sense::hover()
    };
    for b in boxes {
        let id = Id::unique(("card line", note, &b.line.id));
        let resp = ui.interact(b.rect, id, sense);
        resp.widget_info(|| {
            WidgetInfo::selected(egui::Role::CheckBox, checks, b.line.checked, &b.line.text)
        });
        if checks && resp.hovered() && ui.is_rect_visible(b.rect) {
            paint_box(ui, tones, b.rect, b.line.checked, true);
        }
        if resp.clicked() {
            clicked = Some((b.line.id.clone(), !b.line.checked));
        }
        if checks {
            resp.on_hover_cursor(egui::CursorIcon::PointingHand);
        }
    }
    clicked
}

/// How many Lines of `list` are open, on a compact card (#189).
pub fn card_count(ui: &mut Ui, t: &L10n, list: &Checklist) {
    let text = ui.visuals().text_color();
    let said = t.checklist_open_count(list.open_count() as i64, list.count() as i64);
    ui.label(RichText::new(said).size(14.0).color(text));
}

/// The Checklist part of a Note's editor (#120), under its text in its
/// card (obf-1071): its Lines, each typed in place in `typed` where this
/// Device may change it (#141, #184), the empty space under them that
/// takes a click into the last of them (obf-1374), and "Uncheck all" as
/// `shown` allows.
pub fn section(
    ui: &mut Ui,
    (t, tones): (&L10n, Tones),
    shown: &ChecklistShown,
    typed: &mut TypedLines,
    actions: &mut Vec<ChecklistAction>,
) {
    let text = ui.visuals().text_color();
    let list = &shown.list;
    let note = &list.note_id;
    // In the card of its name, which heads it (obf-1071).
    ui.scope(|ui| {
        let rows: Vec<ShownLine> = typed
            .rows
            .iter()
            .map(|row| ShownLine {
                id: row.shown_id(),
                text: row.typed(),
                in_group: row.in_group,
                checked: row
                    .id
                    .as_ref()
                    .and_then(|id| list.line(id))
                    .is_some_and(|l| l.checked),
                below: None,
                beside: None,
            })
            .collect();
        // A new Line, and one this Device may change, by anyone who may add.
        let in_place = |row: &TypedLine| {
            shown.adds && row.id.as_ref().is_none_or(|id| shown.editable.contains(id))
        };
        let fields: Vec<u64> = typed
            .rows
            .iter()
            .filter(|r| in_place(r))
            .map(|r| r.key)
            .collect();
        let menus = typed.with_menus(&shown.editable);
        // A new Line's ⋮ offers what it would once stored where it shows.
        let new_steps: HashMap<String, Vec<LineStep>> = typed
            .rows
            .iter()
            .enumerate()
            .filter(|(_, r)| menus.contains(&r.shown_id()) && r.id.is_none())
            .map(|(at, r)| (r.shown_id(), new_line_steps(&typed.rows, at)))
            .collect();
        let mut typing = Vec::new();
        let mut drags = Vec::new();
        let mut field = |ui: &mut Ui, line: &ShownLine, width: f32| {
            let Some(key) = typed.shown(&line.id).filter(|r| in_place(r)).map(|r| r.key) else {
                return false;
            };
            let at = fields.iter().position(|k| *k == key);
            let above = at
                .and_then(|at| at.checked_sub(1))
                .and_then(|at| fields.get(at))
                .copied();
            let below = at.and_then(|at| fields.get(at.saturating_add(1))).copied();
            line_editing::field(
                ui,
                t,
                typed,
                (key, FieldOf::Checklist),
                (line.checked, width),
                (above, below),
                &mut typing,
            );
            true
        };
        let steps = |id: &str| match list.line(id) {
            Some(line) => steps(list, line),
            None => new_steps.get(id).cloned().unwrap_or_default(),
        };
        lines(
            ui,
            (t, tones),
            &rows,
            (shown.checks, list.on.as_ref()),
            (
                Some((&menus, &steps)),
                Some(&mut field),
                Some(Drags {
                    rows: &mut drags,
                    checked: true,
                }),
            ),
            actions,
        );
        for asked in typing {
            actions.push(match asked {
                // Alt+Up and Alt+Down take the steps of its ⋮ (#283).
                Typing::Move(key, up) => {
                    let Some(id) = typed.keyed(key).map(TypedLine::shown_id) else {
                        continue;
                    };
                    let step = if up { LineStep::Up } else { LineStep::Down };
                    if !menus.contains(&id) || !steps(&id).contains(&step) {
                        continue;
                    }
                    ChecklistAction::Step(id, step)
                }
                asked => ChecklistAction::Typed(asked),
            });
        }
        if let Some((from, before)) = line_drop_shown(ui, tones, typed, &drags) {
            actions.push(ChecklistAction::Drop(from, before));
        }
        under_lines(ui, typed, fields.last().copied());
        // Show on the Agenda and Back to a plain Note are the Note
        // dialog's badges (#160).
        if shown.checks
            && list.checked_count() > 0
            && crate::alt_keys::button(ui, icons::UNCHECKED, t.checklist_uncheck_all(), text)
                .clicked()
        {
            actions.push(ChecklistAction::UncheckAll(note.clone()));
        }
        let mut removed = Vec::new();
        removed_lines(ui, t, note, &shown.removed, &mut removed);
        actions.extend(removed.into_iter().map(ChecklistAction::Removed));
    });
}

/// The empty space under the Lines typed in place (obf-1374), as high as
/// a Line's row at least: a click puts the cursor at the end of the row
/// `last`, the last Line this Device may change, or the empty new row a
/// list without one has. It shows nothing and takes no focus; nothing
/// where there is no row to type in.
pub fn under_lines(ui: &mut Ui, typed: &mut TypedLines, last: Option<u64>) {
    let Some((key, end)) = last
        .and_then(|key| typed.keyed(key))
        .map(|row| (row.key, row.text.len()))
    else {
        return;
    };
    let font = egui::FontId::proportional(theme::content(ui, 16.0));
    let line = ui.fonts_mut(|f| f.row_height(&font)) + TO_MIDDLE * 2.0;
    let size = egui::vec2(ui.available_width(), line.max(BOX));
    let (_, under) = ui.allocate_exact_size(size, Sense::CLICK);
    let under = under.on_hover_cursor(egui::CursorIcon::Text);
    if under.clicked() {
        typed.focus = Some((key, end));
        // The fields are drawn already: the next frame takes it.
        ui.ctx().request_repaint();
    }
}

/// The drop of a Line dragged by its handle in the editor among the rows
/// `drawn` (#283): a line in the gap it would go into, and once let go
/// the key of its typed row with the key of the row it goes before, or
/// `None` at the end of its level. An empty new Line is no place to go
/// to.
pub fn line_drop_shown(
    ui: &Ui,
    tones: Tones,
    typed: &TypedLines,
    drawn: &[DragRow],
) -> Option<(u64, Option<u64>)> {
    let dragged = egui::DragAndDrop::payload::<DraggedLine>(ui.ctx())?;
    let pos = ui.ctx().pointer_interact_pos()?;
    let rows: Vec<DragRow> = drawn
        .iter()
        .filter(|r| {
            typed
                .shown(&r.id)
                .is_none_or(|row| row.id.is_some() || !row.typed().is_empty())
        })
        .cloned()
        .collect();
    let drop = line_drop(&rows, &dragged.0, pos)?;
    ui.painter()
        .hline(drop.x, drop.y, egui::Stroke::new(2.0, tones.accent));
    if !ui.input(|i| i.pointer.any_released()) {
        return None;
    }
    let key = |id: &str| typed.shown(id).map(|row| row.key);
    let from = key(&dragged.0)?;
    match drop.before {
        Some(before) => Some((from, Some(key(&before)?))),
        None => Some((from, None)),
    }
}

/// The entry of a card's menu, `label`, where `shown`: `action` when
/// clicked.
fn card_entry(
    ui: &mut Ui,
    (shown, icon, label): (bool, char, &str),
    action: ChecklistAction,
) -> Option<ChecklistAction> {
    let text = ui.visuals().text_color();
    (shown && crate::alt_keys::button(ui, icon, label, text).clicked()).then_some(action)
}

/// "Make it a Checklist" in a card's This Note ▸ Kind ▸ (obf-1014), as
/// `menu` offers it: the action clicked.
pub fn card_make(ui: &mut Ui, t: &L10n, menu: &CardMenu) -> Option<ChecklistAction> {
    let make = ChecklistAction::Make(menu.note.clone());
    card_entry(ui, (menu.make, icons::ADD, t.make_checklist()), make)
}

/// "Back to a plain Note" in a card's This Note ▸ Kind ▸ (obf-1014).
pub fn card_to_plain(ui: &mut Ui, t: &L10n, menu: &CardMenu) -> Option<ChecklistAction> {
    let plain = ChecklistAction::ToPlain(menu.note.clone());
    card_entry(
        ui,
        (menu.to_plain, icons::SHORT_TEXT, t.checklist_to_plain()),
        plain,
    )
}

/// "Uncheck all" in a card's Tidy ▸ (obf-1014).
pub fn card_uncheck_all(ui: &mut Ui, t: &L10n, menu: &CardMenu) -> Option<ChecklistAction> {
    let uncheck = ChecklistAction::UncheckAll(menu.note.clone());
    card_entry(
        ui,
        (
            menu.uncheck_all,
            icons::UNCHECKED,
            t.checklist_uncheck_all(),
        ),
        uncheck,
    )
}

/// "Show on the Agenda ▸" of a Checklist in a card's This Note ▸: its
/// three ways as a Shopping List's (#219).
pub fn card_on_agenda(ui: &mut Ui, t: &L10n, menu: &CardMenu) -> Option<ChecklistAction> {
    let current = menu.on_agenda?;
    let shows = shopping_view::agenda_menu(ui, t, current)?;
    Some(ChecklistAction::OnAgenda(menu.note.clone(), shows))
}

/// The Lines of a Sent Item's preview, to look at, not to check.
pub fn preview(ui: &mut Ui, (t, tones): (&L10n, Tones), lines_sent: &[SentLine]) {
    let mut ignored = Vec::new();
    lines(
        ui,
        (t, tones),
        &sent_lines(t, lines_sent),
        (false, None),
        (None, None, None),
        &mut ignored,
    );
}

#[cfg(test)]
mod tests;
