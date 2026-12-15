//! A Note's Relations to other Notes on the desktop (obf-1237, ADR
//! 0072), as the phone's: after its Sections and parts and before Linked
//! from, "Related" over one row per Relation that is none of its parts
//! (obf-1238), its wording from the Note open and the other Note's first
//! line with words, the Relation's note under it, and under a "Met" one
//! with a Tally that Tally's last tick and counts, as "Met with …" links
//! a Person (obf-1244); a click opens the other Note as an app link does,
//! and a remove button stands where this Device may change the Note
//! holding it.
//! "How is it related?" asks the kind of a new one, worded from the Note
//! open, which holds it, and its optional note.

use std::collections::HashSet;

use egui::accesskit::Role;
use egui::{Id, RichText, Sense, TextEdit, Ui, WidgetInfo};
use oldbrainfix_core::app_link::AppLink;
use oldbrainfix_core::relations::{Relations, ShownRelation, keys, kinds};
use oldbrainfix_core::{Note, Store, Tallies, WallClock};

use crate::app::{icon_button, when};
use crate::app_links::name_of;
use crate::design;
use crate::icons;
use crate::l10n::L10n;
use crate::tally_view::{self, CheckSummary};
use crate::text_marks_view;
use crate::theme;

/// A Relation of the Note open as it shows, and whether this Device may
/// remove it: it may change the Note holding it.
#[derive(Debug, Clone)]
pub struct RelationRow {
    pub shown: ShownRelation,
    pub removable: bool,
    /// For a "Met" Relation to a Tally with a Check field, that field's
    /// last tick and counts (obf-1244).
    pub met: Option<CheckSummary>,
}

/// The Relations of the Note `note` as it shows them, read once per read
/// of the window: the desktop has no Area Locks, so nothing is closed.
/// Its parts show apart, below it as one document (obf-1238). A "Met"
/// one to a Tally reads its first Check field's last tick and counts on
/// `wall`, weeks from `week_start`, of the entries its cards count
/// (obf-1244).
pub fn read(
    store: &Store,
    note: &str,
    (wall, week_start): (&WallClock, u32),
) -> oldbrainfix_core::Result<Vec<RelationRow>> {
    let relations = Relations::new(store);
    let mut rows = Vec::new();
    for shown in relations.related_of(note, &HashSet::new())? {
        let removable = relations.may_remove(&shown.relation.holder)?;
        let met = match shown.relation.kind.as_str() {
            kinds::MET => met_summary(store, &shown.other.id, (wall, week_start))?,
            _ => None,
        };
        rows.push(RelationRow {
            shown,
            removable,
            met,
        });
    }
    Ok(rows)
}

/// The last tick and counts of the first Check field of the Tally of
/// `note`, as its cards count them; `None` for a Note that is no Tally
/// or a Tally without one.
fn met_summary(
    store: &Store,
    note: &str,
    (wall, week_start): (&WallClock, u32),
) -> oldbrainfix_core::Result<Option<CheckSummary>> {
    let tallies = Tallies::new(store);
    let Some(tally) = tallies.by_note(note)? else {
        return Ok(None);
    };
    let Some(field) = tally.checks().first().map(|f| f.id.clone()) else {
        return Ok(None);
    };
    let entries = tallies.entries(note, &tally_view::default_filter(store, note)?)?;
    Ok(Some(CheckSummary::of(
        &tally,
        &field,
        &entries,
        (store.now(), wall),
        week_start,
    )))
}

/// The kind `kind` in words, from the Note that holds it when `outgoing`,
/// else from the Note it points at; a kind the app does not make by its
/// name, both ways.
pub fn wording(t: &L10n, kind: &str, outgoing: bool) -> String {
    match (kind, outgoing) {
        (kinds::RELATED, _) => t.desk_relation_related(),
        (kinds::PART_OF, true) => t.desk_relation_part_of(),
        (kinds::PART_OF, false) => t.desk_relation_has_part(),
        (kinds::ABOUT, true) => t.desk_relation_about(),
        (kinds::ABOUT, false) => t.desk_relation_written_about_in(),
        (kinds::MET, _) => t.desk_relation_met(),
        (kinds::FOLLOWS, true) => t.desk_relation_follows(),
        (kinds::FOLLOWS, false) => t.desk_relation_followed_by(),
        (other, _) => other,
    }
    .to_string()
}

/// The other Note of a Relation by its first line with words, its
/// capture time where it has none, as Linked from names it.
fn other_name(t: &L10n, note: &Note) -> String {
    match name_of(note) {
        name if name.is_empty() => when(t, note.captured),
        name => name,
    }
}

/// The Relations `rows` of the Note `of` under their heading, nothing
/// while it has none; with `removes` each one this Device may remove
/// has its remove button, and the one clicked is told by its holder and
/// its id.
pub fn show(
    ui: &mut Ui,
    t: &L10n,
    of: &str,
    rows: &[RelationRow],
    removes: bool,
) -> Option<(String, String)> {
    if rows.is_empty() {
        return None;
    }
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    ui.add_space(8.0);
    ui.label(RichText::new(t.desk_relations()).strong().color(weak));
    let mut removed = None;
    for row in rows {
        let relation = &row.shown.relation;
        let other = &row.shown.other;
        let line = format!(
            "{}: {}",
            wording(t, &relation.kind, row.shown.outgoing),
            other_name(t, other)
        );
        let remove = removes && row.removable;
        ui.horizontal_top(|ui| {
            // Room for the remove button beside the words, which wrap.
            let room = match remove {
                true => ui.available_width() - 32.0,
                false => ui.available_width(),
            };
            let words = ui
                .vertical(|ui| {
                    ui.set_max_width(room.max(40.0));
                    ui.add(egui::Label::new(RichText::new(&line).color(text)).wrap())
                })
                .inner;
            // The click over the words alone, so the remove button takes
            // its own; its id holds the layer, as Linked from's rows.
            let id = Id::unique((
                "relation",
                ui.layer_id(),
                of,
                &relation.holder,
                &relation.id,
            ));
            let click = ui.interact(words.rect, id, Sense::click());
            click.widget_info(|| WidgetInfo::labeled(Role::Link, true, &line));
            if click
                .on_hover_cursor(egui::CursorIcon::PointingHand)
                .clicked()
            {
                text_marks_view::hand_app_link(ui.ctx(), AppLink::Note(other.id.clone()));
            }
            if remove && icon_button(ui, icons::CLOSE, t.desk_relation_remove(), weak).clicked() {
                removed = Some((relation.holder.clone(), relation.id.clone()));
            }
        });
        // Its note under it in the weak colour, then what a Tally it met
        // counts (obf-1244).
        if !relation.note.trim().is_empty() {
            ui.add(egui::Label::new(RichText::new(relation.note.trim()).color(weak)).wrap());
        }
        for line in row.met.iter().flat_map(|met| met.lines(t)) {
            ui.add(egui::Label::new(RichText::new(line).color(weak)).wrap());
        }
    }
    removed
}

/// What was asked of "How is it related?".
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum KindAsk {
    Relate,
    Cancel,
}

/// "How is it related?" of a new Relation to the Note named `name`: the
/// kinds the app makes as radio buttons, worded from the Note open,
/// those it holds to that Note already greyed; the optional note, cut at
/// [`keys::MAX_NOTE_BYTES`]; Cancel and Relate, which Ctrl+Enter runs
/// too.
pub fn kind_form(
    ui: &mut Ui,
    t: &L10n,
    (name, focus): (&str, bool),
    (kind, held): (&mut &'static str, &[String]),
    note: &mut String,
) -> Option<KindAsk> {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    design::dialog_title(ui, t.desk_relation_how());
    // The other Note by its first line, as its row will show it.
    let first = name.lines().map(str::trim).find(|line| !line.is_empty());
    ui.label(RichText::new(first.unwrap_or(name)).color(weak));
    for choice in kinds::ALL {
        let taken = held.iter().any(|h| h == choice);
        let words = wording(t, choice, true);
        let radio = egui::RadioButton::new(*kind == choice, RichText::new(&words).color(text));
        let radio = ui.add_enabled(!taken, radio);
        crate::alt_keys::mark_radio(ui, &radio, &words, text);
        if radio.clicked() {
            *kind = choice;
        }
    }
    let free = !held.iter().any(|h| h.as_str() == *kind);
    ui.label(RichText::new(t.desk_relation_note()).color(text));
    let field = ui.add(
        TextEdit::multiline(note)
            .id(Id::unique("relation note"))
            .text_color(text)
            .desired_rows(3)
            .desired_width(f32::INFINITY),
    );
    crate::text_menu::show(ui, t, &field, note);
    if focus {
        field.request_focus();
    }
    // At most as many bytes as a Relation's note holds, cut where a
    // character ends.
    if note.len() > keys::MAX_NOTE_BYTES {
        let mut end = keys::MAX_NOTE_BYTES;
        while !note.is_char_boundary(end) {
            end = end.saturating_sub(1);
        }
        note.truncate(end);
    }
    let mut asked = None;
    crate::dialog_box::buttons(ui, |ui| {
        if design::row_button(ui, t.cancel()).clicked() {
            asked = Some(KindAsk::Cancel);
        }
        if theme::main_action(ui, free, t.desk_relation_relate()) {
            asked = Some(KindAsk::Relate);
        }
    });
    asked
}

/// The first kind the app makes that the Note does not hold to the
/// other Note already, among those `held`; the first of all where it
/// holds every one, which Relate then greys.
pub fn first_free(held: &[String]) -> &'static str {
    kinds::ALL
        .into_iter()
        .find(|kind| !held.iter().any(|h| h == kind))
        .unwrap_or(kinds::RELATED)
}
