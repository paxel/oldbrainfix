//! The Notes Merge into…, Add to Note… and Relate to… offer, as a tree
//! that folds (obf-1371), as the phone's `merge_into_screen.dart`: each
//! Area, then its Topics and its Notes in no Topic, each Topic then its
//! Notes, the Areas and Topics by name, each folding with the + or − in
//! front of it ([`crate::fold`]); the Notes in no Area after them. At
//! first only the Area and Topic the Note sits in are open; while a
//! search has text every one is.

use std::collections::HashSet;

use egui::Ui;
use oldbrainfix_core::{Area, Note, Notes, Places, Store, Topic};

use crate::app::{merge_row, row_title};
use crate::fold::{self, FOLD_WIDTH};
use crate::l10n::L10n;
use crate::names::{area_name, topic_name};
use crate::theme::Tones;

/// A Note offered to pick: its id, the title it shows under, and the
/// Area and Topic it sits in.
#[derive(Debug, Clone, PartialEq)]
pub struct Listed {
    pub id: String,
    pub title: String,
    pub area: Option<Area>,
    pub topic: Option<Topic>,
}

/// `note` as a tree lists it.
pub fn listed(store: &Store, t: &L10n, note: &Note) -> oldbrainfix_core::Result<Listed> {
    let (area, topic) = place_of(store, note.place.as_deref())?;
    Ok(Listed {
        id: note.id.clone(),
        title: row_title(t, Some(note)),
        area,
        topic,
    })
}

/// The Area and Topic `place` names, a Topic's Area with it.
fn place_of(
    store: &Store,
    place: Option<&str>,
) -> oldbrainfix_core::Result<(Option<Area>, Option<Topic>)> {
    let places = Places::new(store);
    let Some(place) = place else {
        return Ok((None, None));
    };
    Ok(match places.topic_by_id(place)? {
        Some(topic) => (places.area_by_id(&topic.area_id)?, Some(topic)),
        None => (places.area_by_id(place)?, None),
    })
}

/// The Area and Topic the Note `note` sits in, which a tree shows open
/// at first.
pub fn opened(store: &Store, note: Option<&str>) -> oldbrainfix_core::Result<HashSet<String>> {
    let Some(note) = note else {
        return Ok(HashSet::new());
    };
    let place = Notes::new(store).by_id(note)?.and_then(|n| n.place);
    let (area, topic) = place_of(store, place.as_deref())?;
    Ok(area
        .map(|a| a.id)
        .into_iter()
        .chain(topic.map(|p| p.id))
        .collect())
}

/// Draws `notes` as the tree, `open` the Areas and Topics shown open,
/// all of them while `searching`; the id of the Note clicked.
pub fn show(
    ui: &mut Ui,
    (t, tones): (&L10n, Tones),
    notes: &[Listed],
    (open, searching): (&mut HashSet<String>, bool),
) -> Option<String> {
    let text = ui.visuals().text_color();
    let by_name = |a: &str, b: &str| a.to_lowercase().cmp(&b.to_lowercase());
    let mut areas: Vec<&Area> = Vec::new();
    for area in notes.iter().filter_map(|n| n.area.as_ref()) {
        if !areas.iter().any(|a| a.id == area.id) {
            areas.push(area);
        }
    }
    areas.sort_by(|a, b| by_name(&area_name(t, a), &area_name(t, b)));
    let shows = |id: &str| searching || open.contains(id);
    let mut picked = None;
    let mut toggled = None;
    // A row that folds: the + or −, then its name, both folding it.
    let mut place_row = |ui: &mut Ui, id: &str, name: String, indent: f32| {
        let is_open = shows(id);
        let clicked = ui
            .horizontal(|ui| {
                ui.add_space(indent);
                let folds = fold::fold(
                    ui,
                    Some(is_open),
                    (t.merge_into_fold(), t.merge_into_unfold()),
                    text,
                );
                folds | crate::alt_keys::button(ui, crate::icons::NOTE, name, text).clicked()
            })
            .inner;
        if clicked && !searching {
            toggled = Some(id.to_string());
        }
        is_open
    };
    let mut note_rows = |ui: &mut Ui, under: &[&Listed], indent: f32| {
        for note in under {
            let clicked = ui
                .horizontal(|ui| {
                    ui.add_space(indent);
                    merge_row(ui, tones, &note.title).clicked()
                })
                .inner;
            if clicked {
                picked = Some(note.id.clone());
            }
        }
    };
    for area in areas {
        if !place_row(ui, &area.id, area_name(t, area), 0.0) {
            continue;
        }
        let in_area: Vec<&Listed> = notes
            .iter()
            .filter(|n| n.area.as_ref().is_some_and(|a| a.id == area.id))
            .collect();
        let mut topics: Vec<&Topic> = Vec::new();
        for topic in in_area.iter().filter_map(|n| n.topic.as_ref()) {
            if !topics.iter().any(|p| p.id == topic.id) {
                topics.push(topic);
            }
        }
        topics.sort_by(|a, b| by_name(&topic_name(t, a), &topic_name(t, b)));
        for topic in topics {
            if !place_row(ui, &topic.id, topic_name(t, topic), FOLD_WIDTH) {
                continue;
            }
            let under: Vec<&Listed> = in_area
                .iter()
                .copied()
                .filter(|n| n.topic.as_ref().is_some_and(|p| p.id == topic.id))
                .collect();
            note_rows(ui, &under, FOLD_WIDTH * 2.0);
        }
        let loose: Vec<&Listed> = in_area
            .iter()
            .copied()
            .filter(|n| n.topic.is_none())
            .collect();
        note_rows(ui, &loose, FOLD_WIDTH);
    }
    let loose: Vec<&Listed> = notes.iter().filter(|n| n.area.is_none()).collect();
    note_rows(ui, &loose, 0.0);
    if let Some(id) = toggled
        && !open.remove(&id)
    {
        open.insert(id);
    }
    picked
}
