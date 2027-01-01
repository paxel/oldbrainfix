//! A Note's parts below it as one document on the desktop (obf-1238,
//! ADR 0073), as the phone's: in the Note dialog and a Note's own window,
//! after its own Sections and files, each Note that is part of it in the
//! order kept with it, under a tear line as a Section and in no box of
//! its own, with its own Kind and its own buttons. Its first line opens
//! it, as a Relation's row does; where this Device may order the parts,
//! a handle drags it to another place and its ⋮ moves it with the
//! keyboard, each move written at once; a remove button takes it out of
//! the document where this Device may change the part, which holds the
//! Relation. What each part shows under its first line, the app draws.

use std::collections::{HashMap, HashSet};

use egui::accesskit::Role;
use egui::{Id, RichText, Sense, Ui, WidgetInfo};
use oldbrainfix_core::app_link::AppLink;
use oldbrainfix_core::note_kinds::{self, NoteKind};
use oldbrainfix_core::relations::{Relations, ShownRelation};
use oldbrainfix_core::{
    Checklist, Checklists, Note, ShoppingList, ShoppingLists, Store, Tallies, UnitSystem, WallClock,
};

use crate::app::{icon_button, more_button, when};
use crate::app_links::name_of;
use crate::checklist_view::{self, DragRow};
use crate::icons;
use crate::l10n::{self, L10n};
use crate::pictograms::beside;
use crate::tally_view::{self, TallyShown, Whose};
use crate::text_marks_view;
use crate::theme::{self, Tones};

/// A part of the Note open as it shows: the part's Relation, whether
/// this Device may take it out (it may change the part, which holds the
/// Relation), whether it is of a kind (its text a name and a
/// description), and its kind's content as its detailed card shows it,
/// each with whether this Device may check its Lines.
#[derive(Debug, Clone)]
pub struct PartRow {
    pub shown: ShownRelation,
    pub removable: bool,
    pub kinded: bool,
    pub checklist: Option<(Checklist, bool)>,
    pub shopping: Option<(ShoppingList, bool)>,
    pub tally: Option<TallyShown>,
}

impl PartRow {
    /// The part itself.
    pub fn note(&self) -> &Note {
        &self.shown.other
    }
}

/// The parts of the Note open in their order, and whether this Device
/// may order them.
#[derive(Debug, Clone, Default)]
pub struct Parts {
    pub rows: Vec<PartRow>,
    pub orders: bool,
}

impl Parts {
    /// Whether each part has its handle and its moves: where this Device
    /// may order them and there is somewhere to move to.
    pub fn moves(&self) -> bool {
        self.orders && self.rows.len() > 1
    }

    /// The ids of the parts as they show.
    pub fn ids(&self) -> Vec<String> {
        self.rows.iter().map(|r| r.note().id.clone()).collect()
    }
}

/// The parts of the Note `note` as they show, read once per read of the
/// window, with what each one's kind shows: the desktop has no Area
/// Locks, so nothing is closed. A Tally wins over a list (ADR 0030);
/// its entries are `whose` says, counted in `counted`.
pub fn read(
    store: &Store,
    note: &str,
    whose: &HashMap<String, Whose>,
    counted: (UnitSystem, u32),
    wall: &WallClock,
) -> oldbrainfix_core::Result<Parts> {
    let relations = Relations::new(store);
    let shown = relations.parts_of(note, &HashSet::new())?;
    if shown.is_empty() {
        return Ok(Parts::default());
    }
    let ids: Vec<String> = shown.iter().map(|s| s.other.id.clone()).collect();
    let mut lists = Checklists::new(store).of_notes_now(&ids, wall)?;
    let shopping = ShoppingLists::new(store);
    let mut shopping_lists = shopping.of_notes(&ids, wall)?;
    let tallies = Tallies::new(store);
    let mut rows = Vec::new();
    for shown in shown {
        let id = shown.other.id.clone();
        let removable = relations.may_remove(&shown.relation.holder)?;
        let kinded = NoteKind::of(store, &id)? != NoteKind::Plain;
        let (mut checklist, mut list, mut tally) = (None, None, None);
        if tallies.is_tally(&id)? {
            tally = tally_view::read(store, &id, whose.get(&id), counted, wall)?;
        } else if let Some(shown) = lists.remove(&id) {
            let checks = checklist_view::may_check_shown(store, &shown)?;
            checklist = Some((shown, checks));
        } else if let Some(shown) = shopping_lists.remove(&id) {
            list = Some((shown, shopping.may_check(&id)?));
        }
        rows.push(PartRow {
            shown,
            removable,
            kinded,
            checklist,
            shopping: list,
            tally,
        });
    }
    Ok(Parts {
        orders: relations.may_order_parts(note)?,
        rows,
    })
}

/// Where Move up, Move down, Move to the start and Move to the end in a
/// part's ⋮ take it.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PartStep {
    Up,
    Down,
    Start,
    End,
}

/// What was asked of a part's first line.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum PartAsk {
    /// Takes the part out of the document: the Relation `id` the part
    /// `holder` holds goes.
    Remove { holder: String, id: String },
    /// The parts in this new order, every id shown.
    Order(Vec<String>),
}

/// The ids `order` with the id `id` taken `step`; `None` where it is
/// not among them or is already there.
pub fn stepped(order: &[String], id: &str, step: PartStep) -> Option<Vec<String>> {
    let at = order.iter().position(|o| o == id)?;
    let to = match step {
        PartStep::Up | PartStep::Start if at == 0 => return None,
        PartStep::Down | PartStep::End if at.saturating_add(1) == order.len() => return None,
        PartStep::Up => at.saturating_sub(1),
        PartStep::Down => at.saturating_add(1),
        PartStep::Start => 0,
        PartStep::End => order.len().saturating_sub(1),
    };
    let mut out = order.to_vec();
    let moving = out.remove(at);
    out.insert(to, moving);
    Some(out)
}

/// The ids `order` with the id `id` put before the id `before`, or at
/// the end with `None`; `None` where either is not among them.
pub fn dropped(order: &[String], id: &str, before: Option<&str>) -> Option<Vec<String>> {
    let mut out = order.to_vec();
    let at = out.iter().position(|o| o == id)?;
    let moving = out.remove(at);
    let to = match before {
        Some(before) => out.iter().position(|o| o == before)?,
        None => out.len(),
    };
    out.insert(to, moving);
    Some(out)
}

/// What a part's handle carries while it is dragged: the part's id.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DraggedPart(pub String);

/// The name the part `row` shows by: its first line with words, a list
/// without a name by its kind (#309), its capture time where it has
/// none.
pub fn title(t: &L10n, row: &PartRow) -> String {
    let note = row.note();
    let unnamed = row.kinded && note_kinds::name(&note.text).trim().is_empty();
    match name_of(note) {
        name if !name.is_empty() && !unnamed => name,
        _ => l10n::untitled_list(t, note).unwrap_or_else(|| when(t, note.captured)),
    }
}

/// The first line of the part `row`, the `at`th of `parts`: its title,
/// whose click opens it as a Relation's row does; then where this Device
/// may take it out its remove button, and where `moves` its ⋮ with Move
/// up, Move down, Move to the start and Move to the end, greyed where it
/// cannot go, and its handle. Without `edits` (a Note in the trash, the
/// reading view) none of them. The first part's carries the tip where it
/// has a handle.
pub fn head(ui: &mut Ui, t: &L10n, (parts, at): (&Parts, usize), edits: bool) -> Option<PartAsk> {
    let row = parts.rows.get(at)?;
    let note = row.note();
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let moves = edits && parts.moves();
    let remove = edits && row.removable;
    let name = title(t, row);
    let mut asked = None;
    let drawn = ui.horizontal_top(|ui| {
        // Room for the buttons beside the words, which wrap.
        let buttons: f32 = [
            remove.then(|| beside(ui, t.part_take_out(), 32.0)),
            moves.then(|| 32.0 + beside(ui, t.more(), 32.0)),
        ]
        .into_iter()
        .flatten()
        .sum();
        let room = ui.available_width() - buttons;
        let words = ui
            .vertical(|ui| {
                ui.set_max_width(room.max(40.0));
                let size = theme::content(ui, 20.0);
                ui.add(egui::Label::new(RichText::new(&name).size(size).color(text)).wrap())
            })
            .inner;
        // The click over the words alone, so the buttons take their own;
        // its id holds the layer, as a Relation's row.
        let id = Id::unique(("part", ui.layer_id(), &note.id));
        let click = ui.interact(words.rect, id, Sense::click());
        click.widget_info(|| WidgetInfo::labeled(Role::Link, true, &name));
        if click
            .on_hover_cursor(egui::CursorIcon::PointingHand)
            .clicked()
        {
            text_marks_view::hand_app_link(ui.ctx(), AppLink::Note(note.id.clone()));
        }
        ui.with_layout(egui::Layout::right_to_left(egui::Align::Min), |ui| {
            if moves {
                drag_handle(ui, t, (&note.id, &name), weak);
                let order = parts.ids();
                let more = more_button(ui, t, &t.desk_part_more(&name), weak);
                egui::Popup::menu(&more).show(|ui| {
                    let steps = [
                        (PartStep::Up, icons::ARROW_UP, t.desk_part_move_up()),
                        (PartStep::Down, icons::ARROW_DOWN, t.desk_part_move_down()),
                        (
                            PartStep::Start,
                            icons::FIRST_PAGE,
                            t.desk_part_move_to_start(),
                        ),
                        (PartStep::End, icons::LAST_PAGE, t.desk_part_move_to_end()),
                    ];
                    for (step, icon, label) in steps {
                        let moved = stepped(&order, &note.id, step);
                        let button = egui::Button::new(RichText::new(label).color(text));
                        let moves = moved.is_some();
                        if crate::alt_keys::add_enabled(ui, moves, button, icon, label, text)
                            .clicked()
                        {
                            asked = moved.map(PartAsk::Order);
                            ui.close();
                        }
                    }
                });
            }
            if remove && icon_button(ui, icons::LINK_OFF, t.part_take_out(), weak).clicked() {
                asked = Some(PartAsk::Remove {
                    holder: row.shown.relation.holder.clone(),
                    id: row.shown.relation.id.clone(),
                });
            }
        });
    });
    if at == 0 && moves {
        crate::spotlight::anchor(ui, "note-parts", drawn.response.rect);
    }
    asked
}

/// The handle a part is dragged by, as a Line's (#283): the pointer a
/// hand over it, what it carries once dragged.
fn drag_handle(ui: &mut Ui, t: &L10n, (id, name): (&str, &str), colour: egui::Color32) {
    let label = t.line_drag(name);
    let (rect, resp) = ui.allocate_exact_size(egui::vec2(24.0, 24.0), Sense::drag());
    resp.widget_info(|| WidgetInfo::labeled(Role::Unknown, true, &label));
    theme::icon_button_back(ui, &resp, rect);
    icons::paint(ui.painter(), rect.shrink(2.0), icons::DRAG_HANDLE, colour);
    if resp.drag_started() {
        egui::DragAndDrop::set_payload(ui.ctx(), DraggedPart(id.to_string()));
    }
    if resp.dragged() {
        ui.ctx().set_cursor_icon(egui::CursorIcon::Grabbing);
    }
    resp.on_hover_cursor(egui::CursorIcon::Grab)
        .on_hover_text(label);
}

/// The drop of a part dragged by its handle among the parts `drawn`, in
/// their order, by the Lines' rule (#283): a line in the gap it would go
/// into, and once let go the parts in their new order. Let go where it
/// stands or away from them, it stays and nothing is asked.
pub fn drop_shown(ui: &Ui, tones: Tones, drawn: &[DragRow]) -> Option<PartAsk> {
    let dragged = egui::DragAndDrop::payload::<DraggedPart>(ui.ctx())?;
    let pos = ui.ctx().pointer_interact_pos()?;
    let drop = checklist_view::line_drop(drawn, &dragged.0, pos)?;
    ui.painter()
        .hline(drop.x, drop.y, egui::Stroke::new(2.0, tones.accent));
    if !ui.input(|i| i.pointer.any_released()) {
        return None;
    }
    let order: Vec<String> = drawn.iter().map(|r| r.id.clone()).collect();
    dropped(&order, &dragged.0, drop.before.as_deref()).map(PartAsk::Order)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn ids(of: &[&str]) -> Vec<String> {
        of.iter().map(|s| s.to_string()).collect()
    }

    #[test]
    fn a_step_moves_one_part_and_none_past_an_end() {
        let order = ids(&["a", "b", "c"]);
        assert_eq!(
            stepped(&order, "b", PartStep::Up),
            Some(ids(&["b", "a", "c"]))
        );
        assert_eq!(
            stepped(&order, "b", PartStep::Down),
            Some(ids(&["a", "c", "b"]))
        );
        assert_eq!(
            stepped(&order, "c", PartStep::Start),
            Some(ids(&["c", "a", "b"]))
        );
        assert_eq!(
            stepped(&order, "a", PartStep::End),
            Some(ids(&["b", "c", "a"]))
        );
        assert_eq!(stepped(&order, "a", PartStep::Up), None);
        assert_eq!(stepped(&order, "c", PartStep::End), None);
        assert_eq!(stepped(&order, "x", PartStep::Down), None);
    }

    #[test]
    fn a_drop_puts_the_part_before_another_or_at_the_end() {
        let order = ids(&["a", "b", "c"]);
        assert_eq!(dropped(&order, "c", Some("a")), Some(ids(&["c", "a", "b"])));
        assert_eq!(dropped(&order, "a", None), Some(ids(&["b", "c", "a"])));
        assert_eq!(dropped(&order, "a", Some("x")), None);
    }
}
