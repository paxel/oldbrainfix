//! A table of a formatted text full screen (#128, ADR 0033), as the
//! phone's `table_screen.dart` shows it: over the whole window, scrolled
//! both ways with the mouse wheel, Shift and the wheel, or the scroll
//! bars, its header row always on screen and its first column too while
//! that column holds headings. Back (Alt+Left, the mouse's back button,
//! Esc or the arrow at the top) leaves it.
//!
//! Where the Note may be changed, a click on a cell edits its words on
//! one line in the cell, framed: Enter or a click elsewhere writes them,
//! Tab goes on to the next cell, Shift+Tab back, Esc leaves the cell as
//! it was. The rows' numbers and the columns' letters open their menus
//! on a click or a right-click: put one in before or after, move it,
//! delete it (asked once while it holds words; the last row or column
//! takes the table with it and leaves the view), and on the first column
//! whether it holds headings. An empty row and column after the last add
//! one when words are typed into them. Every edit writes the whole table
//! anew through the core. A box in a cell (ADR 0035) shows the state of
//! its latest tick and, where this Device may tick it, opens Check, Fail,
//! Open and its History as on a card; a tick is no edit of the table.
//! Copy in the bar, and in the ⋮ at its top right corner (obf-1050),
//! puts the table on the clipboard as an HTML table and, as plain text,
//! as Markdown (#324), each box in the state it shows.
//!
//! The rows show sorted by a column in the view only (obf-1052), the
//! Note's text as written: where the table is only read a click on a
//! cell of the header row sorts them by its column ascending, then
//! descending, then shows them as written; where it may change, the
//! column's letter offers that, and putting in, moving or deleting a row
//! or column shows them as written again. The view forgets it as it
//! closes.
//!
//! A drag that starts on a cell picks the cells from it to the one under
//! the pointer, in the rows as they show, and Shift+click picks too
//! (obf-1054, [`cell_pick`]): Ctrl+C and Copy in the right-click menu of
//! a cell picked put them on the clipboard as a table of their own. Esc,
//! a click on a cell and a press beside them end the pick, the click
//! doing nothing else; the cell edited selects its own words.

use egui::{Color32, Frame, Id, Key, Margin, Modifiers, Rect, RichText, Sense, TextEdit, Ui};
use std::collections::BTreeSet;

use egui::{FontId, Popup, Role, Vec2, WidgetInfo};
use oldbrainfix_core::markdown::Change;
use oldbrainfix_core::markdown::table::{self, Align, Table};
use oldbrainfix_core::{BoxState, text_boxes, text_format};

use crate::cell_pick::{self, Span};
use crate::design;
use crate::format_bar;
use crate::icons;
use crate::l10n::L10n;
use crate::text_marks_view::{
    self, BoxAsk, BoxLook, Found, LaidCell, Look, Spots, TABLE_MENU, TableAct, TableSort,
};
use crate::theme::{self, Tones};

/// A table to show full screen: the text it is in and where it begins
/// there, in bytes; the Note to write it to while this Device may change
/// it (none to read it only); the cell to edit at once, by row and
/// column; whether a click on a tag searches for it; and the Note or
/// Section whose text holds its boxes, to tick them (none for a text
/// that is not stored).
#[derive(Debug, Clone, PartialEq)]
pub struct Opening {
    pub note: Option<String>,
    pub text: String,
    pub at: usize,
    pub cell: Option<(usize, usize)>,
    pub tags: bool,
    pub boxes: Option<String>,
}

/// What the view asks of the window.
#[derive(Debug, Clone, PartialEq)]
pub enum Asked {
    /// Keep the Note's text as this, the table edited.
    Write(String),
    /// Leave the view; the cell edited is written first.
    Close,
    /// Search for this tag, as written.
    SearchFor(String),
    /// Tick the box of this id to this state.
    Tick(String, BoxState),
    /// Show the History of the box of this id.
    History(String),
    /// Put the table on the clipboard, its HTML beside its Markdown
    /// (#324); the cell edited is written first.
    Copy(table::TableCopy),
}

/// The table shown full screen and what is being done to it.
#[derive(Debug, Clone, PartialEq)]
pub struct TableView {
    note: Option<String>,
    text: String,
    at: usize,
    tags: bool,
    boxes: Option<String>,
    ticking: Ticking,
    editing: Option<Editing>,
    deleting: Option<Deleting>,
    sort: Option<TableSort>,
    /// The cells picked (obf-1054), by their row as shown.
    pick: Option<Span>,
}

/// How the boxes of the table show and what a click on one offers: as
/// the window read them for the Note or Section they are in.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct Ticking {
    pub look: BoxLook,
    pub may_tick: bool,
    pub ticked: BTreeSet<String>,
}

/// The cell being edited, the row or column after the last adding one,
/// its words as typed, and whether the field is to take the keyboard.
#[derive(Debug, Clone, PartialEq)]
struct Editing {
    row: usize,
    column: usize,
    typed: String,
    focus: bool,
}

/// The row or column whose delete is asked about, and whether it is the
/// last, taking the table with it.
#[derive(Debug, Clone, Copy, PartialEq)]
pub(crate) struct Deleting {
    pub(crate) column: bool,
    pub(crate) index: usize,
    pub(crate) gone: bool,
}

/// What a heading's menu does.
#[derive(Debug, Clone, Copy, PartialEq)]
pub(crate) enum Op {
    Before,
    After,
    Back,
    Forward,
    Delete,
    Headings,
    /// Lines the column's cells up so (#257).
    Align(Align),
    /// Shows the rows sorted by the column, ascending or descending, in
    /// the view only, and as written again (obf-1052).
    ShowSorted(bool),
    AsWritten,
    /// Sorts the rows in the text by the column, ascending or descending
    /// (obf-1052).
    SortRows(bool),
}

/// Which sorting a column's menu offers (obf-1052).
#[derive(Debug, Clone, Copy, PartialEq)]
pub(crate) enum Sorts {
    /// None, as a row's menu.
    Nothing,
    /// Showing the rows sorted, full screen where the table may change:
    /// how they show sorted now.
    View(Option<TableSort>),
    /// Sorting the rows in the text, on the editor's grid.
    Rows,
}

/// The room around a cell's words.
const PAD: Vec2 = egui::vec2(10.0, 6.0);
/// The narrowest a column is drawn.
const NARROWEST: f32 = 72.0;
/// How wide the rows' numbers are, how high the columns' letters, and
/// how wide the empty column that adds one.
const NUMBERS: f32 = 44.0;
const LETTERS: f32 = 28.0;
const ADDING: f32 = 56.0;
/// How wide the field of the cell edited is at least.
const FIELD_WIDTH: f32 = 160.0;
/// The size the cells' words are drawn at.
const SIZE: f32 = 16.0;

impl TableView {
    pub fn new(opening: Opening) -> TableView {
        let mut view = TableView {
            note: opening.note,
            text: opening.text,
            at: opening.at,
            tags: opening.tags,
            boxes: opening.boxes,
            ticking: Ticking::default(),
            editing: None,
            deleting: None,
            sort: None,
            pick: None,
        };
        if let Some((row, column)) = opening.cell {
            view.start_editing(row, column);
        }
        view
    }

    /// The Note it writes to; none while it is only read.
    pub fn note(&self) -> Option<&str> {
        self.note.as_deref()
    }

    /// The text the table is in, as edited here.
    pub fn text(&self) -> &str {
        &self.text
    }

    /// Where the table begins in its text, in bytes.
    pub fn at(&self) -> usize {
        self.at
    }

    /// The Note or Section whose text holds its boxes, while it is stored.
    pub fn boxes(&self) -> Option<&str> {
        self.boxes.as_deref()
    }

    /// Shows its boxes as `ticking` says.
    pub fn set_ticking(&mut self, ticking: Ticking) {
        self.ticking = ticking;
    }

    /// Takes `text` as the text the table is in, the table at `at`: the
    /// text as it was stored, its new boxes with their ids.
    pub fn take_stored(&mut self, text: String, at: usize) {
        self.text = text;
        self.at = at;
    }

    /// The table shown, while it is there.
    fn table(&self) -> Option<std::sync::Arc<Table>> {
        table::at(&self.text, self.at)
    }

    fn edits(&self) -> bool {
        self.note.is_some()
    }

    fn start_editing(&mut self, row: usize, column: usize) {
        if !self.edits() {
            return;
        }
        let typed = table::cell(&self.text, self.at, row, column).unwrap_or_default();
        self.editing = Some(Editing {
            row,
            column,
            typed,
            focus: true,
        });
    }

    /// Takes `change` as the text now; gives it to write when it changed.
    fn take(&mut self, change: Change) -> Option<String> {
        if change.text == self.text {
            return None;
        }
        self.text = change.text;
        self.at = change.start;
        Some(self.text.clone())
    }

    /// The table as Copy puts it on the clipboard (#324), each box in the
    /// state it shows.
    pub fn copy(&self) -> Option<table::TableCopy> {
        table::copy(&self.text, self.at, &self.ticking.look.states)
    }

    /// Ends editing the cell, its words written when they changed; one
    /// in the empty row or column adds that row or column, but only with
    /// words. Gives the text to write.
    pub fn commit(&mut self) -> Option<String> {
        let editing = self.editing.take()?;
        let table = self.table()?;
        let (rows, columns) = (table.rows.len(), table.columns());
        let (row, column) = (editing.row, editing.column);
        let adds = row >= rows || column >= columns;
        if adds && editing.typed.trim().is_empty() {
            return None;
        }
        if !adds
            && table::cell(&self.text, self.at, row, column).as_deref()
                == Some(editing.typed.as_str())
        {
            return None;
        }
        let (mut text, mut at) = (self.text.clone(), self.at);
        if row >= rows {
            let change = table::insert_row(&text, at, rows);
            (text, at) = (change.text, change.start);
        }
        if column >= columns {
            let change = table::insert_column(&text, at, columns);
            (text, at) = (change.text, change.start);
        }
        // What is typed goes into the row or column now there.
        self.take(table::set_cell(&text, at, row, column, &editing.typed))
    }

    /// Ends editing the cell, written, and edits the one at `row` and
    /// `column`.
    fn edit(&mut self, (row, column): (usize, usize), asked: &mut Vec<Asked>) {
        if self
            .editing
            .as_ref()
            .is_some_and(|e| (e.row, e.column) == (row, column))
        {
            return;
        }
        if let Some(text) = self.commit() {
            asked.push(Asked::Write(text));
        }
        self.start_editing(row, column);
    }

    /// Does `op` to the row (or, `column`, the column) `index`.
    fn operate(&mut self, op: Op, column: bool, index: usize, asked: &mut Vec<Asked>) {
        if let Some(text) = self.commit() {
            asked.push(Asked::Write(text));
        }
        match op {
            Op::ShowSorted(descending) => {
                self.sort = Some(TableSort {
                    column: index,
                    descending,
                });
                return;
            }
            Op::AsWritten => {
                self.sort = None;
                return;
            }
            Op::SortRows(_) => return,
            _ => {}
        }
        let Some(table) = self.table() else {
            return;
        };
        let (text, at) = (self.text.as_str(), self.at);
        let change = match (op, column) {
            (Op::Before, false) => table::insert_row(text, at, index),
            (Op::After, false) => table::insert_row(text, at, index.saturating_add(1)),
            (Op::Back, false) if index > 0 => {
                table::move_row(text, at, index, index.saturating_sub(1))
            }
            (Op::Forward, false) => table::move_row(text, at, index, index.saturating_add(1)),
            (Op::Before, true) => table::insert_column(text, at, index),
            (Op::After, true) => table::insert_column(text, at, index.saturating_add(1)),
            (Op::Back, true) if index > 0 => {
                table::move_column(text, at, index, index.saturating_sub(1))
            }
            (Op::Forward, true) => table::move_column(text, at, index, index.saturating_add(1)),
            (Op::Headings, _) => table::toggle_heading_column(text, at),
            (Op::Align(align), _) => table::set_align(text, at, index, align),
            (Op::Delete, _) => {
                let gone = if column {
                    table.columns() == 1
                } else {
                    table.rows.len() == 1
                };
                let deleting = Deleting {
                    column,
                    index,
                    gone,
                };
                if holds_words(&table, deleting) {
                    self.deleting = Some(deleting);
                } else {
                    self.delete(deleting, asked);
                }
                return;
            }
            (Op::Back, _) | (Op::ShowSorted(_) | Op::AsWritten | Op::SortRows(_), _) => return,
        };
        // A row or column put in or moved shows the rows as written.
        let reshapes = matches!(op, Op::Before | Op::After | Op::Back | Op::Forward);
        if let Some(text) = self.take(change) {
            if reshapes {
                self.sort = None;
            }
            asked.push(Asked::Write(text));
        }
    }

    /// Deletes the row or column `deleting` says; the last one leaves the
    /// view with the table.
    fn delete(&mut self, deleting: Deleting, asked: &mut Vec<Asked>) {
        let (text, at) = (self.text.as_str(), self.at);
        let change = if deleting.column {
            table::delete_column(text, at, deleting.index)
        } else {
            table::delete_row(text, at, deleting.index)
        };
        if let Some(text) = self.take(change) {
            self.sort = None;
            asked.push(Asked::Write(text));
        }
        if deleting.gone {
            asked.push(Asked::Close);
        }
    }

    /// Draws the view over the whole window, and the question before a
    /// delete over it; gives what it asks of the window.
    pub fn show(&mut self, ctx: &egui::Context, t: &L10n, tones: Tones) -> Vec<Asked> {
        let mut asked = Vec::new();
        // Esc ends the cells picked first, the view staying open.
        if self.pick.is_some()
            && self.deleting.is_none()
            && ctx.input_mut(|i| i.consume_key(Modifiers::NONE, Key::Escape))
        {
            self.pick = None;
        }
        // Esc in a cell leaves its words as they were, and the view open.
        if self.editing.is_some()
            && self.deleting.is_none()
            && ctx.input_mut(|i| i.consume_key(Modifiers::NONE, Key::Escape))
        {
            self.editing = None;
        }
        let modal = egui::Modal::new(Id::unique("table view"))
            .frame(Frame::NONE.fill(tones.background))
            .show(ctx, |ui| {
                let screen = ui.ctx().content_rect();
                ui.set_min_size(screen.size());
                ui.set_max_size(screen.size());
                let text = ui.visuals().text_color();
                Frame::NONE.inner_margin(Margin::same(12)).show(ui, |ui| {
                    ui.horizontal(|ui| {
                        let back = crate::app::icon_button(ui, icons::ARROW_BACK, t.close(), text);
                        if back.clicked() {
                            asked.push(Asked::Close);
                        }
                        ui.add_space(8.0);
                        crate::design::dialog_title(ui, t.table_title());
                        ui.with_layout(egui::Layout::right_to_left(egui::Align::Center), |ui| {
                            // Its ⋮ at the top right corner, as on every
                            // table drawn (obf-1050): Copy.
                            let side = egui::vec2(TABLE_MENU, TABLE_MENU);
                            let (at, _) = ui.allocate_exact_size(side, Sense::hover());
                            let menu = (Id::unique("table view menu"), at);
                            let (_, act) =
                                text_marks_view::table_menu(ui, t, menu, (false, false, false));
                            let copy =
                                crate::alt_keys::button(ui, icons::COPY, t.table_copy(), text);
                            if copy.clicked() || act == Some(TableAct::Copy) {
                                if let Some(text) = self.commit() {
                                    asked.push(Asked::Write(text));
                                }
                                asked.extend(self.copy().map(Asked::Copy));
                            }
                        });
                    });
                });
                egui::ScrollArea::both()
                    .id_salt("table view")
                    .auto_shrink([false, false])
                    .show_viewport(ui, |ui, viewport| {
                        self.grid(ui, viewport, (t, tones), &mut asked);
                    });
            });
        if let Some(deleting) = self.deleting {
            self.question(ctx, t, tones, deleting, &mut asked);
        } else if modal.should_close() {
            asked.push(Asked::Close);
        }
        if self.table().is_none() && !asked.contains(&Asked::Close) {
            // The table is gone from under it.
            asked.push(Asked::Close);
        }
        asked
    }

    /// The question before a row or column holding words is deleted.
    fn question(
        &mut self,
        ctx: &egui::Context,
        t: &L10n,
        tones: Tones,
        deleting: Deleting,
        asked: &mut Vec<Asked>,
    ) {
        if let Some(sure) = question(ctx, t, tones, deleting) {
            self.deleting = None;
            if sure {
                self.delete(deleting, asked);
            }
        }
    }

    /// The table in the scrolled part, `viewport` of it on screen: the
    /// cells, the headings and the field of the cell edited.
    fn grid(
        &mut self,
        ui: &mut Ui,
        viewport: Rect,
        (t, tones): (&L10n, Tones),
        asked: &mut Vec<Asked>,
    ) {
        // Tab and Shift+Tab in a cell: on to the next one, or back.
        let field = Id::unique("table cell");
        if self.editing.is_some() && ui.memory(|m| m.has_focus(field)) {
            let (on, back) = ui.input_mut(|i| {
                (
                    i.consume_key(Modifiers::NONE, Key::Tab),
                    i.consume_key(Modifiers::SHIFT, Key::Tab),
                )
            });
            if (on || back)
                && let Some(editing) = &self.editing
            {
                let from = (editing.row, editing.column);
                if let Some(text) = self.commit() {
                    asked.push(Asked::Write(text));
                }
                if let Some(table) = self.table() {
                    let next = if on {
                        next_cell(&table, from)
                    } else {
                        previous_cell(&table, from)
                    };
                    self.start_editing(next.0, next.1);
                }
            }
        }
        let Some(table) = self.table() else {
            return;
        };
        let edits = self.edits();
        let colour = ui.visuals().text_color();
        let look = Look::of(ui, (Some(SIZE), colour));
        let found = Found::of(&self.text, text_format::MARKDOWN, &self.ticking.look);
        let laid = text_marks_view::lay_table(ui, (&self.text, &table), (&found, &look));
        let (mut widths, mut heights) = text_marks_view::grid(ui, &laid, &look, PAD);
        let lowest = ui.fonts_mut(|f| f.row_height(&look.font())) + PAD.y * 2.0;
        for width in &mut widths {
            *width = width.max(NARROWEST);
        }
        for height in &mut heights {
            *height = height.max(lowest);
        }
        let (rows, columns) = (table.rows.len(), table.columns());
        // The heading of the column the rows show sorted by holds its
        // arrow after its words (obf-1052).
        let sort = self.sort.filter(|s| s.column < columns);
        let arrow = text_marks_view::sort_room(look.font().size);
        if let Some(width) = sort.and_then(|s| widths.get_mut(s.column)) {
            *width += arrow;
        }
        if edits {
            widths.push(ADDING);
            heights.push(lowest);
        }
        let (lead, top) = if edits {
            (NUMBERS, LETTERS)
        } else {
            (0.0, 0.0)
        };
        let xs = starts(lead, &widths);
        // Each row where the order shown puts it, by its index in the
        // table, the empty row adding one last.
        let mut order = text_marks_view::row_order(ui.ctx(), (&self.text, &table), sort).to_vec();
        if edits {
            order.push(rows);
        }
        let placed: Vec<f32> = order
            .iter()
            .map(|&r| heights.get(r).copied().unwrap_or_default())
            .collect();
        let placed = starts(top, &placed);
        let mut ys = vec![top; heights.len().saturating_add(1)];
        for (&r, &y) in order.iter().zip(&placed) {
            if let Some(slot) = ys.get_mut(r) {
                *slot = y;
            }
        }
        if let (Some(end), Some(&y)) = (ys.last_mut(), placed.last()) {
            *end = y;
        }
        let size = egui::vec2(
            xs.last().copied().unwrap_or(lead),
            ys.last().copied().unwrap_or(top),
        );
        let origin = ui.max_rect().min;
        // The space beside the cells ends editing, the cell written.
        let room = Rect::from_min_size(origin, size.max(viewport.size()));
        if ui.allocate_rect(room, Sense::click()).clicked()
            && let Some(text) = self.commit()
        {
            asked.push(Asked::Write(text));
        }
        let sticky_column = table.heading_column;
        let x_of = |c: usize| {
            let x = xs.get(c).copied().unwrap_or_default();
            if c == 0 && sticky_column {
                x.max(viewport.min.x + lead)
            } else {
                x
            }
        };
        let y_of = |r: usize| {
            let y = ys.get(r).copied().unwrap_or_default();
            if r == 0 {
                y.max(viewport.min.y + top)
            } else {
                y
            }
        };
        let rect_of = |r: usize, c: usize| {
            Rect::from_min_size(
                origin + egui::vec2(x_of(c), y_of(r)),
                egui::vec2(
                    widths.get(c).copied().unwrap_or_default(),
                    heights.get(r).copied().unwrap_or_default(),
                ),
            )
        };
        // The cells, those that stay on screen last, over the others.
        let (all_rows, all_columns) = if edits {
            (rows.saturating_add(1), columns.saturating_add(1))
        } else {
            (rows, columns)
        };
        let mut cells: Vec<(usize, usize)> = (0..all_rows)
            .flat_map(|r| (0..all_columns).map(move |c| (r, c)))
            .filter(|&(r, c)| r < rows || c < columns)
            .collect();
        cells.sort_by_key(|&(r, c)| (r == 0, c == 0 && sticky_column));
        // The cells picked by a drag that starts on one, or Shift+click,
        // by their row as shown (obf-1054); the drag is taken under the
        // cells' clicks, over the scrolling's.
        let mut shown_at = vec![0; rows];
        for (place, &r) in order.iter().enumerate() {
            if let Some(slot) = shown_at.get_mut(r) {
                *slot = place;
            }
        }
        let bottom = placed.get(rows).copied().unwrap_or(top);
        let right = xs.get(columns).copied().unwrap_or(lead);
        let bounds = Rect::from_min_max(
            origin + egui::vec2(lead, top),
            origin + egui::vec2(right, bottom),
        )
        .intersect(ui.clip_rect());
        let cell_at = |pos: egui::Pos2| {
            cells
                .iter()
                .rev()
                .filter(|&&(r, c)| r < rows && c < columns)
                .find(|&&(r, c)| rect_of(r, c).contains(pos))
                .and_then(|&(r, c)| Some((*shown_at.get(r)?, c)))
        };
        let pick_id = Id::unique("table view pick");
        let before = self.pick;
        cell_pick::follow(ui, pick_id, &mut self.pick, bounds, cell_at);
        self.pick = self.pick.filter(|s| s.within((rows, columns)));
        // The cell edited is written and left.
        if self.pick.is_some()
            && self.pick != before
            && self.editing.is_some()
            && let Some(text) = self.commit()
        {
            asked.push(Asked::Write(text));
        }
        ui.interact(bounds, pick_id, Sense::drag());
        let picked = self.pick.map(Span::cells);
        let mut copy = picked.is_some() && cell_pick::copy_asked(ui);
        let tint = ui.visuals().selection.bg_fill;
        let of = Id::unique("table view cells");
        let (stroke, header) = text_marks_view::table_tones(colour);
        for (r, c) in cells {
            let rect = rect_of(r, c);
            let laid = laid.get(r).and_then(|row| row.get(c));
            if ui.is_rect_visible(rect) {
                ui.painter().rect_filled(rect, 0.0, tones.card);
                if r == 0 {
                    ui.painter().rect_filled(rect, 0.0, header);
                }
            }
            let real = r < rows && c < columns;
            let shown = (shown_at.get(r).copied().unwrap_or(r), c);
            let in_pick = real && picked.is_some_and(|p| p.holds(shown));
            if in_pick && ui.is_rect_visible(rect) {
                ui.painter().rect_filled(rect, 0.0, tint);
            }
            let mut spots = Spots::default();
            let sorted = sort.filter(|s| r == 0 && s.column == c);
            if let Some(laid) = laid {
                let align = table.aligns.get(c).copied().unwrap_or(Align::None);
                let mut words = rect;
                if sorted.is_some() {
                    words.max.x -= arrow;
                }
                spots = paint_cell(ui, laid, words, align, &look);
            }
            if let Some(sort) = sorted {
                let size = look.font().size;
                let shown = (sort.descending, size, PAD);
                text_marks_view::paint_sort_arrow(ui, rect, shown, colour);
            }
            if ui.is_rect_visible(rect) {
                ui.painter()
                    .rect_stroke(rect, 0.0, stroke, egui::StrokeKind::Inside);
            }
            // Where it is only read, a cell of the header row sorts the
            // rows shown by its column.
            let sorts = !edits && r == 0 && c < columns;
            // A click on any cell ends the cells picked.
            let sense = if edits || real {
                Sense::click()
            } else {
                Sense::hover()
            };
            let resp = ui.interact(rect, of.with((r, c)), sense);
            let words = table
                .rows
                .get(r)
                .and_then(|row| row.cells.get(c))
                .map(|cell| text_boxes::strip(&cell.visible()))
                .unwrap_or_default();
            let label = if r >= rows {
                t.table_add_row().to_string()
            } else if c >= columns {
                t.table_add_column().to_string()
            } else {
                words
            };
            let typ = if edits { Role::Button } else { Role::Label };
            if sorts {
                let now = sort.filter(|s| s.column == c).map(|s| s.descending);
                resp.widget_info(|| text_marks_view::sort_info(t, &label, now));
                if resp
                    .clone()
                    .on_hover_cursor(egui::CursorIcon::PointingHand)
                    .on_hover_text(t.table_sort())
                    .clicked()
                    && !cell_pick::takes_click(ui, &mut self.pick)
                {
                    self.sort = text_marks_view::next_sort(self.sort, c);
                }
            } else {
                resp.widget_info(|| WidgetInfo::labeled(typ, true, &label));
                let clicked = if edits {
                    resp.clone()
                        .on_hover_cursor(egui::CursorIcon::Text)
                        .clicked()
                } else {
                    resp.clicked()
                };
                let taken = clicked && real && cell_pick::takes_click(ui, &mut self.pick);
                if clicked && edits && !taken {
                    self.edit((r, c), asked);
                }
            }
            // The right-click menu of a cell picked.
            if in_pick {
                let one = picked.is_some_and(|p| p.one());
                let said = one.then_some(label.as_str());
                if cell_pick::menu(&resp, t, said) == Some(cell_pick::Pick::Copy) {
                    copy = true;
                }
            }
            // The cell's boxes, tags and links over it, under the cells
            // drawn after it; none while cells are picked or Shift picks.
            if self.pick.is_some() || ui.input(|i| i.modifiers.shift) {
                spots = Spots::default();
            }
            let ticked = |id: &str| self.ticking.ticked.contains(id);
            let ticks = self.ticking.may_tick && self.boxes.is_some();
            match text_marks_view::box_clicks(ui, t, of, &spots.boxes, (ticks, &ticked)) {
                Some(BoxAsk::Tick(id, to)) => asked.push(Asked::Tick(id, to)),
                Some(BoxAsk::History(id)) => asked.push(Asked::History(id)),
                None => {}
            }
            if self.tags
                && let Some(tag) = text_marks_view::tag_clicks(ui, t, of, &spots.tags)
            {
                asked.push(Asked::SearchFor(tag));
            }
            text_marks_view::link_clicks(ui, of, &spots.links);
        }
        if let Some(cells) = picked.filter(|_| copy) {
            let shown: Vec<usize> = order
                .get(cells.top..=cells.bottom)
                .unwrap_or_default()
                .iter()
                .copied()
                .filter(|&r| r < rows)
                .collect();
            let columns = (cells.left, cells.right);
            let states = &self.ticking.look.states;
            let copied = cell_pick::copy(&self.text, self.at, (&shown, columns), states);
            asked.extend(copied.map(Asked::Copy));
        }
        if edits {
            self.headings(
                ui,
                (&table, viewport, origin),
                (&xs, &ys),
                (&widths, &heights),
                (t, tones),
                asked,
            );
            self.field(ui, t, field, rect_of, asked);
        }
    }

    /// The rows' numbers on the left and the columns' letters at the top,
    /// both always on screen, each opening its menu; the "+" of the empty
    /// row or column edits its first cell.
    fn headings(
        &mut self,
        ui: &mut Ui,
        (table, viewport, origin): (&Table, Rect, egui::Pos2),
        (xs, ys): (&[f32], &[f32]),
        (widths, heights): (&[f32], &[f32]),
        (t, tones): (&L10n, Tones),
        asked: &mut Vec<Asked>,
    ) {
        let (rows, columns) = (table.rows.len(), table.columns());
        let colour = ui.visuals().weak_text_color();
        let left = viewport.min.x;
        let top = viewport.min.y;
        let sticky_column = table.heading_column;
        let mut picked: Option<(Op, bool, usize)> = None;
        let mut adding: Option<(usize, usize)> = None;
        // The rows' numbers, the header row's last, over the others.
        let mut order: Vec<usize> = (1..=rows).collect();
        order.push(0);
        for r in order {
            let y = ys.get(r).copied().unwrap_or_default();
            let y = if r == 0 { y.max(top + LETTERS) } else { y };
            let rect = Rect::from_min_size(
                origin + egui::vec2(left, y),
                egui::vec2(NUMBERS, heights.get(r).copied().unwrap_or_default()),
            );
            let (shown, label) = if r < rows {
                (
                    r.saturating_add(1).to_string(),
                    t.table_row((r as i64).saturating_add(1)),
                )
            } else {
                ("+".to_string(), t.table_add_row().to_string())
            };
            let resp = heading(
                ui,
                rect,
                (&shown, &label),
                Id::unique(("table row", r)),
                (tones, colour),
            );
            if r >= rows {
                if resp.clicked() {
                    adding = Some((rows, 0));
                }
            } else if let Some(op) = menu(t, &resp, (false, r, rows), (false, None, Sorts::Nothing))
            {
                picked = Some((op, false, r));
            }
        }
        // The columns' letters, the first's last while it stays.
        let mut order: Vec<usize> = (0..=columns).collect();
        if sticky_column {
            order.retain(|&c| c != 0);
            order.push(0);
        }
        for c in order {
            let x = xs.get(c).copied().unwrap_or_default();
            let x = if c == 0 && sticky_column {
                x.max(left + NUMBERS)
            } else {
                x
            };
            let rect = Rect::from_min_size(
                origin + egui::vec2(x, top),
                egui::vec2(widths.get(c).copied().unwrap_or_default(), LETTERS),
            );
            let (shown, label) = if c < columns {
                let letter = letter(c);
                let label = t.table_column(&letter);
                (letter, label)
            } else {
                ("+".to_string(), t.table_add_column().to_string())
            };
            let resp = heading(
                ui,
                rect,
                (&shown, &label),
                Id::unique(("table column", c)),
                (tones, colour),
            );
            if c >= columns {
                if resp.clicked() {
                    adding = Some((0, columns));
                }
            } else if let Some(op) = menu(
                t,
                &resp,
                (true, c, columns),
                (table.heading_column, None, Sorts::View(self.sort)),
            ) {
                picked = Some((op, true, c));
            }
        }
        // The corner over both.
        let corner =
            Rect::from_min_size(origin + egui::vec2(left, top), egui::vec2(NUMBERS, LETTERS));
        ui.painter().rect_filled(corner, 0.0, tones.background);
        if let Some((op, column, index)) = picked {
            self.operate(op, column, index, asked);
        }
        if let Some(cell) = adding {
            self.edit(cell, asked);
        }
    }

    /// The field of the cell edited, framed, over it; Enter or a click
    /// elsewhere writes it.
    fn field(
        &mut self,
        ui: &mut Ui,
        t: &L10n,
        id: Id,
        rect_of: impl Fn(usize, usize) -> Rect,
        asked: &mut Vec<Asked>,
    ) {
        let Some(editing) = &mut self.editing else {
            return;
        };
        let cell = rect_of(editing.row, editing.column);
        let rect = Rect::from_min_size(
            cell.min,
            egui::vec2(cell.width().max(FIELD_WIDTH), cell.height()),
        );
        let accent = ui.visuals().hyperlink_color;
        let fill = ui.visuals().text_edit_bg_color();
        ui.painter().rect_filled(rect, 0.0, fill);
        let end = editing.typed.len();
        if editing.focus {
            format_bar::select(ui, id, &editing.typed, (end, end));
        }
        let text = ui.visuals().text_color();
        // Its boxes as they show, their ids not drawn and the cursor kept
        // out of them (ADR 0035).
        let look = &self.ticking.look;
        // Typed at the Device's text size, as the cells read (#326, obf-1019).
        let size = crate::theme::content(ui, SIZE);
        let mut layouter = |ui: &Ui, typed: &dyn egui::TextBuffer, width: f32| {
            let typed = typed.as_str();
            let font = FontId::proportional(size);
            let job = text_marks_view::tag_job(typed, (0, typed.len()), font, (text, accent));
            let mut job = text_marks_view::field_job(job, look, &|_| 0.0);
            job.wrap.max_width = width;
            ui.fonts_mut(|f| f.layout_job(job))
        };
        text_marks_view::guard_field(ui, id, &mut editing.typed, !editing.focus);
        let response = ui.put(
            rect.shrink2(egui::vec2(PAD.x, 0.0)),
            TextEdit::singleline(&mut editing.typed)
                .id(id)
                .font(FontId::proportional(size))
                .text_color(text)
                .layouter(&mut layouter)
                .lock_focus(true)
                .frame(Frame::NONE)
                .desired_width(f32::INFINITY)
                .align(egui::Align2::LEFT_CENTER),
        );
        crate::text_menu::show(ui, t, &response, &editing.typed);
        text_marks_view::guard_cursor(ui, id, &mut editing.typed);
        text_marks_view::remember_text(ui, id, &editing.typed);
        ui.painter().rect_stroke(
            rect,
            0.0,
            egui::Stroke::new(2.0, accent),
            egui::StrokeKind::Inside,
        );
        // The field takes the keyboard the moment editing starts. egui
        // drops that focus again while the field is new under the click
        // that started it, or in the view's first, unseen frame; it is
        // asked again after the field until it holds it.
        if editing.focus {
            if response.has_focus() {
                editing.focus = false;
            } else {
                format_bar::select(ui, id, &editing.typed, (end, end));
                ui.ctx().request_repaint();
            }
            return;
        }
        if response.lost_focus()
            && let Some(text) = self.commit()
        {
            asked.push(Asked::Write(text));
        } else if response.lost_focus() {
            self.editing = None;
        }
    }
}

/// The question before the row or column `deleting` says, holding
/// words, is deleted, over everything: whether it is to go, once
/// answered.
pub(crate) fn question(
    ctx: &egui::Context,
    t: &L10n,
    tones: Tones,
    deleting: Deleting,
) -> Option<bool> {
    let frame = Frame::NONE
        .fill(tones.card)
        .corner_radius(theme::CARD_RADIUS)
        .inner_margin(Margin::same(20));
    let mut answer = None;
    let id = Id::unique("table delete");
    let modal = crate::dialog_box::show(ctx, (id, ()), frame, |ui| {
        ui.spacing_mut().item_spacing.y = 10.0;
        let text = ui.visuals().text_color();
        let question = if deleting.gone {
            t.table_delete_table_question()
        } else if deleting.column {
            t.table_delete_column_question()
        } else {
            t.table_delete_row_question()
        };
        crate::design::dialog_title(ui, question);
        ui.label(RichText::new(t.table_delete_body()).color(text));
        crate::dialog_box::buttons(ui, |ui| {
            if design::row_button(ui, icons::CLOSE, t.cancel()).clicked() {
                answer = Some(false);
            }
            if theme::destructive(ui, true, icons::TRASH, t.delete()).clicked() {
                answer = Some(true);
            }
        });
    });
    if modal.should_close() && answer.is_none() {
        answer = Some(false);
    }
    answer
}

/// Paints the words `laid` of a cell in `rect`, lined up as `align` says,
/// and gives where its boxes, tags and links lie.
fn paint_cell(ui: &mut Ui, laid: &LaidCell, rect: Rect, align: Align, look: &Look) -> Spots {
    let words = laid.size(ui, look);
    let left = text_marks_view::aligned(align, rect.width(), words.x, PAD.x);
    let top = (rect.height() - words.y) / 2.0;
    let pos = rect.min + egui::vec2(left, top.max(0.0));
    let colour = ui.visuals().text_color();
    // Its words stay inside it, a long one cut at its edge.
    let mut clipped = ui.new_child(egui::UiBuilder::new().max_rect(rect));
    clipped.set_clip_rect(rect.intersect(ui.clip_rect()));
    laid.paint(&mut clipped, pos, colour, None)
}

/// A row's number or a column's letter in `rect`, `(shown, label)` its
/// text and what a screen reader says; a button.
pub(crate) fn heading(
    ui: &mut Ui,
    rect: Rect,
    (shown, label): (&str, &str),
    id: Id,
    (tones, colour): (Tones, Color32),
) -> egui::Response {
    let resp = ui.interact(rect, id, Sense::click());
    resp.widget_info(|| WidgetInfo::labeled(Role::Button, true, label));
    if ui.is_rect_visible(rect) {
        ui.painter().rect_filled(rect, 0.0, tones.background);
        if resp.hovered() {
            let fill = ui.visuals().widgets.hovered.weak_bg_fill;
            ui.painter().rect_filled(rect.shrink(2.0), 6.0, fill);
        }
        ui.painter().text(
            rect.center(),
            egui::Align2::CENTER_CENTER,
            shown,
            FontId::proportional(14.0),
            colour,
        );
    }
    resp.on_hover_cursor(egui::CursorIcon::PointingHand)
        .on_hover_text(label)
}

/// The menu of a row's number or a column's letter, `(column, index,
/// count)` saying which of how many, opened by a click or a right-click
/// where the pointer is; the first column's says whether it holds
/// headings, `headings`, a column's how it lines up its cells while
/// `align` is that (#257), and a column's the sorting `sorts` says
/// (obf-1052). Gives what was picked.
pub(crate) fn menu(
    t: &L10n,
    resp: &egui::Response,
    (column, index, count): (bool, usize, usize),
    (headings, align, sorts): (bool, Option<Align>, Sorts),
) -> Option<Op> {
    let mut picked = None;
    let mut entries = |ui: &mut Ui| {
        if column {
            column_entries(ui, t, (index, count), (headings, align, sorts), &mut picked);
            return;
        }
        let items = [
            (Op::Before, (icons::ADD, t.table_row_above())),
            (Op::After, (icons::ADD, t.table_row_below())),
            (Op::Back, (icons::ARROW_UP, t.table_row_up())),
            (Op::Forward, (icons::ARROW_DOWN, t.table_row_down())),
            (Op::Delete, (icons::TRASH, t.table_row_delete())),
        ];
        op_entries(ui, (index, count), items, &mut picked);
    };
    // The right-click's menu has its own id: on a click the context menu
    // closes its popup, which would otherwise be this one just opened.
    Popup::menu(resp).show(&mut entries);
    Popup::context_menu(resp)
        .id(Popup::default_response_id(resp).with("context"))
        .show(&mut entries);
    picked
}

/// The entries `items`, Move greyed at its end and Delete in the error
/// colour, the one picked put into `picked`, closing the menu.
fn op_entries<const N: usize>(
    ui: &mut Ui,
    (index, count): (usize, usize),
    items: [(Op, (char, &str)); N],
    picked: &mut Option<Op>,
) {
    let text = ui.visuals().text_color();
    for (op, (icon, words)) in items {
        let enabled = match op {
            Op::Back => index > 0,
            Op::Forward => index.saturating_add(1) < count,
            _ => true,
        };
        let colour = if op == Op::Delete {
            ui.visuals().error_fg_color
        } else {
            text
        };
        if crate::alt_keys::add_enabled(
            ui,
            enabled,
            egui::Button::new(RichText::new(words).color(colour)),
            icon,
            words,
            colour,
        )
        .clicked()
        {
            *picked = Some(op);
            ui.close();
        }
    }
}

/// A column's menu, at most seven entries (obf-1014): Insert ▸, Move ▸,
/// on the editor's grid Align ▸ and Sort rows ▸ before Delete column,
/// full screen Show sorted ▸ after it, and First column as headings on
/// the first.
fn column_entries(
    ui: &mut Ui,
    t: &L10n,
    (index, count): (usize, usize),
    (headings, align, sorts): (bool, Option<Align>, Sorts),
    picked: &mut Option<Op>,
) {
    let text = ui.visuals().text_color();
    crate::pictograms::menu(ui, icons::ADD, t.table_insert_menu(), text, |ui| {
        let items = [
            (Op::Before, (icons::ADD, t.table_column_before())),
            (Op::After, (icons::ADD, t.table_column_after())),
        ];
        op_entries(ui, (index, count), items, picked);
    });
    let moves = count > 1;
    ui.add_enabled_ui(moves, |ui| {
        crate::pictograms::menu(ui, icons::OPEN_WITH, t.table_move_menu(), text, |ui| {
            let items = [
                (Op::Back, (icons::WEST, t.table_column_left())),
                (Op::Forward, (icons::EAST, t.table_column_right())),
            ];
            op_entries(ui, (index, count), items, picked);
        });
    });
    if let Some(now) = align {
        crate::pictograms::menu(
            ui,
            icons::FORMAT_ALIGN_LEFT,
            t.table_align_menu(),
            text,
            |ui| {
                let aligns = [
                    (
                        Align::Left,
                        (icons::FORMAT_ALIGN_LEFT, t.table_align_left()),
                    ),
                    (
                        Align::Center,
                        (icons::FORMAT_ALIGN_CENTER, t.table_align_center()),
                    ),
                    (
                        Align::Right,
                        (icons::FORMAT_ALIGN_RIGHT, t.table_align_right()),
                    ),
                ];
                for (to, (icon, words)) in aligns {
                    // A column lined up by default reads as left.
                    let on = now == to || (now == Align::None && to == Align::Left);
                    let entry = egui::Button::selectable(on, RichText::new(words).color(text));
                    if crate::alt_keys::add(
                        ui,
                        entry,
                        crate::pictograms::Symbol::chosen(icon, on),
                        words,
                        text,
                    )
                    .clicked()
                    {
                        *picked = Some(Op::Align(to));
                        ui.close();
                    }
                }
            },
        );
    }
    let delete = [(Op::Delete, (icons::TRASH, t.table_column_delete()))];
    // Shown sorted, the entry of how it shows now is left out, and As
    // written while the rows show so.
    let (sorting, label) = match sorts {
        Sorts::Nothing => (Vec::new(), ""),
        Sorts::View(now) => {
            let this = now.filter(|s| s.column == index).map(|s| s.descending);
            let mut entries = Vec::new();
            if this != Some(false) {
                entries.push((
                    Op::ShowSorted(false),
                    (icons::SORTED_UP, t.table_show_sorted_up()),
                ));
            }
            if this != Some(true) {
                entries.push((
                    Op::ShowSorted(true),
                    (icons::SORTED_DOWN, t.table_show_sorted_down()),
                ));
            }
            if now.is_some() {
                entries.push((
                    Op::AsWritten,
                    (icons::FORMAT_NUMBERS, t.table_show_as_written()),
                ));
            }
            (entries, t.table_show_sorted_menu())
        }
        Sorts::Rows => (
            vec![
                (Op::SortRows(false), (icons::SORTED_UP, t.table_sort_rows())),
                (
                    Op::SortRows(true),
                    (icons::SORTED_DOWN, t.table_sort_rows_down()),
                ),
            ],
            t.table_sort_rows_menu(),
        ),
    };
    // Full screen Delete column comes before Show sorted ▸, on the grid
    // after Sort rows ▸.
    let rows_sort = sorts == Sorts::Rows;
    if !rows_sort {
        op_entries(ui, (index, count), delete, picked);
    }
    if !sorting.is_empty() {
        crate::pictograms::menu(ui, icons::SORT, label, text, |ui| {
            for (op, (icon, words)) in sorting {
                if crate::alt_keys::button(ui, icon, words, text).clicked() {
                    *picked = Some(op);
                    ui.close();
                }
            }
        });
    }
    if rows_sort {
        op_entries(ui, (index, count), delete, picked);
    }
    if index == 0 {
        ui.separator();
        let mut on = headings;
        let words = RichText::new(t.table_heading_column()).color(text);
        if theme::checkbox(ui, &mut on, words).changed() {
            *picked = Some(Op::Headings);
            ui.close();
        }
    }
}

/// Where each of the lengths `sizes` begins, one after another from
/// `first`, and where the last ends.
fn starts(first: f32, sizes: &[f32]) -> Vec<f32> {
    let mut out = Vec::with_capacity(sizes.len().saturating_add(1));
    let mut at = first;
    out.push(at);
    for size in sizes {
        at += size;
        out.push(at);
    }
    out
}

/// Whether the row or column `deleting` says holds words.
pub(crate) fn holds_words(table: &Table, deleting: Deleting) -> bool {
    if deleting.column {
        table
            .rows
            .iter()
            .filter_map(|row| row.cells.get(deleting.index))
            .any(|cell| cell.end > cell.start)
    } else {
        table
            .rows
            .get(deleting.index)
            .is_some_and(|row| row.cells.iter().any(|cell| cell.end > cell.start))
    }
}

/// The cell after `(row, column)` in `table`, row by row, the empty row
/// after the last one included.
fn next_cell(table: &Table, (row, column): (usize, usize)) -> (usize, usize) {
    if column.saturating_add(1) < table.columns() {
        (row, column.saturating_add(1))
    } else if row < table.rows.len() {
        (row.saturating_add(1), 0)
    } else {
        (row, column)
    }
}

/// The cell before `(row, column)` in `table`, row by row.
fn previous_cell(table: &Table, (row, column): (usize, usize)) -> (usize, usize) {
    if column > 0 {
        (row, column.min(table.columns()).saturating_sub(1))
    } else if row > 0 {
        (row.saturating_sub(1), table.columns().saturating_sub(1))
    } else {
        (row, column)
    }
}

/// The letter of the column `index`: A to Z, then AA and on.
pub fn letter(index: usize) -> String {
    let mut name = Vec::new();
    let mut i = index;
    loop {
        name.push(char::from(b'A'.saturating_add((i % 26) as u8)));
        if i < 26 {
            break;
        }
        i = (i / 26).saturating_sub(1);
    }
    name.iter().rev().collect()
}

#[cfg(test)]
mod tests;
