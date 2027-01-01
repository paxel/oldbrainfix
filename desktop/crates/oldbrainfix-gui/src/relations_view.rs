//! A Note's Relations to other Notes on the desktop (obf-1237, ADR
//! 0072), as the phone's: after its Sections and parts and before Linked
//! from, "Related" over one row per Relation that is none of its parts
//! (obf-1238), its wording from the Note open and the other Note's first
//! line with words, the Relation's note under it, and under a "Met" one
//! with a Tally that Tally's last tick and counts, as "Met with …" links
//! a Person (obf-1244); a click opens the other Note as an app link does.
//! In the Note dialog and a Note's own window (obf-1352) each row ends in
//! "Add entry" where the other Note is a Tally it may add to, the pencil,
//! which opens the other Note in its own editor on top of this one, and
//! where this Device may change the Note holding it, Change Relation and
//! the remove button.
//! "How is it related?" asks the kind of a new one, worded from the Note
//! open, which holds it, and its optional note; Change Relation asks the
//! same of one there is.

use std::collections::{HashMap, HashSet};

use egui::accesskit::Role;
use egui::{Id, RichText, Sense, TextEdit, Ui, WidgetInfo};
use oldbrainfix_core::app_link::AppLink;
use oldbrainfix_core::person_notes::PersonNote;
use oldbrainfix_core::relations::{Relation, Relations, ShownRelation, keys, kinds};
use oldbrainfix_core::{Note, Store, Tallies, UnitSystem, WallClock};

use crate::app::{icon_button, when};
use crate::app_links::name_of;
use crate::design;
use crate::icons;
use crate::l10n::L10n;
use crate::tally_view::{self, CheckSummary, TallyAction, TallyShown, Whose};
use crate::text_marks_view;
use crate::theme;

/// A Relation of the Note open as it shows, and whether this Device may
/// remove and change it: it may change the Note holding it.
#[derive(Debug, Clone)]
pub struct RelationRow {
    pub shown: ShownRelation,
    pub removable: bool,
    /// Whether the other Note is a Tally this Device may add an entry to
    /// (obf-1352).
    pub adds_entry: bool,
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
        let adds_entry = Tallies::new(store).is_tally(&shown.other.id)?
            && store.may_write_in(&shown.other.id)?;
        rows.push(RelationRow {
            shown,
            removable,
            adds_entry,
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
        // A Person holding a bank account (obf-1363).
        (kinds::HOLDS, true) => t.relation_holds(),
        (kinds::HOLDS, false) => t.relation_held_by(),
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

/// What was asked of a Relation's row (obf-1352).
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum RelationAsk {
    /// Remove the Relation `id` the Note `holder` holds.
    Remove { holder: String, id: String },
    /// Change Relation: the kind and the note of the Relation `id` the
    /// Note `holder` holds to or from the Note `other`, `outgoing` where
    /// the Note open holds it.
    Edit {
        holder: String,
        id: String,
        outgoing: bool,
        other: String,
    },
    /// The pencil: the other Note, its id, in its own editor on top.
    Open(String),
    /// "Add entry" to the Tally of the other Note, its id.
    AddEntry(String),
}

/// The Relations `rows` of the Note `of` under their heading, nothing
/// while it has none; with `edits`, in the Note dialog and a Note's own
/// window, each row has its buttons (obf-1352): "Add entry" to a Tally,
/// the pencil, and Change Relation and remove where this Device may
/// change it. What was clicked is told.
pub fn show(
    ui: &mut Ui,
    t: &L10n,
    of: &str,
    rows: &[RelationRow],
    edits: bool,
) -> Option<RelationAsk> {
    if rows.is_empty() {
        return None;
    }
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    ui.add_space(8.0);
    ui.label(RichText::new(t.desk_relations()).strong().color(weak));
    let mut asked = None;
    for row in rows {
        let relation = &row.shown.relation;
        let other = &row.shown.other;
        let line = format!(
            "{}: {}",
            wording(t, &relation.kind, row.shown.outgoing),
            other_name(t, other)
        );
        let remove = edits && row.removable;
        let adds = edits && row.adds_entry;
        ui.horizontal_top(|ui| {
            // Room for the buttons beside the words, which wrap.
            let buttons: f32 = [
                (adds, t.add_tally_entry()),
                (edits, t.desk_relation_open()),
                (remove, t.desk_relation_edit()),
                (remove, t.desk_relation_remove()),
            ]
            .into_iter()
            .filter(|(shown, _)| *shown)
            .map(|(_, words)| crate::pictograms::beside(ui, words, 32.0))
            .sum();
            let room = ui.available_width() - buttons;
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
            if adds && icon_button(ui, icons::ADD, t.add_tally_entry(), weak).clicked() {
                asked = Some(RelationAsk::AddEntry(other.id.clone()));
            }
            if edits && icon_button(ui, icons::EDIT, t.desk_relation_open(), weak).clicked() {
                asked = Some(RelationAsk::Open(other.id.clone()));
            }
            if remove && icon_button(ui, icons::TUNE, t.desk_relation_edit(), weak).clicked() {
                asked = Some(RelationAsk::Edit {
                    holder: relation.holder.clone(),
                    id: relation.id.clone(),
                    outgoing: row.shown.outgoing,
                    other: other.id.clone(),
                });
            }
            if remove && icon_button(ui, icons::CLOSE, t.desk_relation_remove(), weak).clicked() {
                asked = Some(RelationAsk::Remove {
                    holder: relation.holder.clone(),
                    id: relation.id.clone(),
                });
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
    asked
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
        if design::row_button(ui, icons::CLOSE, t.cancel()).clicked() {
            asked = Some(KindAsk::Cancel);
        }
        if theme::main_action(ui, free, icons::HUB, t.desk_relation_relate()) {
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

/// The kinds the Relation `relation` may be given (obf-1352): its own
/// first where the app does not make it, then those of [`kinds::ALL`]
/// that are its own or its holder holds to the same Note under no other
/// Relation, among `held`, the Relations its holder holds.
pub fn edit_kinds(relation: &Relation, held: &[Relation]) -> Vec<String> {
    let taken = |kind: &str| {
        held.iter()
            .any(|r| r.id != relation.id && r.target == relation.target && r.kind == kind)
    };
    let own = (!kinds::ALL.contains(&relation.kind.as_str())).then(|| relation.kind.clone());
    own.into_iter()
        .chain(
            kinds::ALL
                .into_iter()
                .filter(|kind| *kind == relation.kind || !taken(kind))
                .map(str::to_string),
        )
        .collect()
}

/// Change Relation (obf-1352) of a Relation to the Note named `name`:
/// `choices` as radio buttons, worded from the Note open, from the Note
/// holding it where `outgoing`, its own kind chosen at first; its note,
/// cut at [`keys::MAX_NOTE_BYTES`]; Cancel and Save, which Ctrl+Enter
/// runs too. Save is [`KindAsk::Relate`].
pub fn edit_form(
    ui: &mut Ui,
    t: &L10n,
    (name, outgoing, focus): (&str, bool, bool),
    (kind, choices): (&mut String, &[String]),
    note: &mut String,
) -> Option<KindAsk> {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    design::dialog_title(ui, t.desk_relation_edit());
    let first = name.lines().map(str::trim).find(|line| !line.is_empty());
    ui.label(RichText::new(first.unwrap_or(name)).color(weak));
    for choice in choices {
        let words = wording(t, choice, outgoing);
        let radio = egui::RadioButton::new(*kind == *choice, RichText::new(&words).color(text));
        let radio = ui.add(radio);
        crate::alt_keys::mark_radio(ui, &radio, &words, text);
        if radio.clicked() {
            kind.clone_from(choice);
        }
    }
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
    if note.len() > keys::MAX_NOTE_BYTES {
        let mut end = keys::MAX_NOTE_BYTES;
        while !note.is_char_boundary(end) {
            end = end.saturating_sub(1);
        }
        note.truncate(end);
    }
    let mut asked = None;
    crate::dialog_box::buttons(ui, |ui| {
        if design::row_button(ui, icons::CLOSE, t.cancel()).clicked() {
            asked = Some(KindAsk::Cancel);
        }
        if theme::main_action(ui, true, icons::SAVE_FILE, t.save()) {
            asked = Some(KindAsk::Relate);
        }
    });
    asked
}

/// A Tally a Person met (obf-1353): the other Note of a Relation "Met"
/// of the Person that is a Tally, its name, and the Tally as its own
/// detailed card shows it.
#[derive(Debug, Clone)]
pub struct MetTally {
    pub note: String,
    pub name: String,
    pub shown: TallyShown,
}

/// What a Person's card shows under its name (obf-1241), and on its
/// detailed card the Tallies it met under that (obf-1353).
#[derive(Debug, Clone)]
pub struct PersonCard {
    pub person: PersonNote,
    pub met: Vec<MetTally>,
}

/// The Tallies the Person `person` met (obf-1353): the other Notes of
/// its Relations "Met" that are Tallies, each once, in the order its
/// Relations show, each read as its own detailed card reads it, with the
/// entries of whom `whose` picked for it, in `counted`'s units and
/// weeks, on `wall`. The desktop has no Area Locks, so nothing is closed.
pub fn met_tallies(
    store: &Store,
    t: &L10n,
    person: &str,
    whose: &HashMap<String, Whose>,
    counted: (UnitSystem, u32),
    wall: &WallClock,
) -> oldbrainfix_core::Result<Vec<MetTally>> {
    let tallies = Tallies::new(store);
    let mut seen = HashSet::new();
    let mut met = Vec::new();
    for shown in Relations::new(store).of(person, &HashSet::new())? {
        let other = &shown.other;
        if shown.relation.kind != kinds::MET
            || !seen.insert(other.id.clone())
            || !tallies.is_tally(&other.id)?
        {
            continue;
        }
        if let Some(read) = tally_view::read(store, &other.id, whose.get(&other.id), counted, wall)?
        {
            met.push(MetTally {
                note: other.id.clone(),
                name: other_name(t, other),
                shown: read,
            });
        }
    }
    Ok(met)
}

/// The Tallies `met` under a Person's detailed card (obf-1353), each
/// under its name as its own detailed card shows it: a chart per number
/// field, a grid of the last three weeks per Check field (obf-1375), its
/// latest five entries and "Add entry". What was asked of one is
/// told with its Note.
pub fn met_cards(ui: &mut Ui, t: &L10n, met: &[MetTally], asked: &mut Vec<(String, TallyAction)>) {
    let text = ui.visuals().text_color();
    for tally in met {
        ui.add_space(8.0);
        ui.label(RichText::new(&tally.name).strong().color(text));
        let mut own = Vec::new();
        tally_view::card(ui, t, &tally.shown, &mut own);
        asked.extend(own.into_iter().map(|a| (tally.note.clone(), a)));
    }
}
