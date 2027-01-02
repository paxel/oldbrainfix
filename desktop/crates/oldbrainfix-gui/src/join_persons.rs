//! "Join two Persons" on the desktop (obf-1281), as the phone's: the
//! dialog of the fields two Persons hold differently, each with both
//! values side by side, the kept Person's on the left, a picture as
//! itself (obf-1319), and Left, Right
//! and, for the Name and the Description, Both; Left at first. Two
//! Persons that differ in no field are joined without it.

use std::collections::BTreeMap;

use egui::{RichText, Ui};
use oldbrainfix_core::note_kinds;
use oldbrainfix_core::notes::Notes;
use oldbrainfix_core::person_join::{JoinDifference, JoinPick, JoinRefusal, PersonJoin, fields};
use oldbrainfix_core::person_notes::{Birthday, keys};
use oldbrainfix_core::{Result, Store};

use crate::app::chip_row;
use crate::design;
use crate::icons;
use crate::l10n::L10n;
use crate::media_view::PhotoCache;
use crate::person_note_view;
use crate::theme;

/// Why two Persons may not be joined, as the phone says it.
pub fn refusal_text(t: &L10n, why: JoinRefusal) -> String {
    match why {
        JoinRefusal::Same => t.people_join_refused_same(),
        JoinRefusal::MayNotChange => t.people_join_refused_may_not_change(),
        JoinRefusal::SharedArea => t.people_join_refused_shared_area(),
        JoinRefusal::HiddenFromAi => t.people_join_refused_hidden_from_ai(),
    }
    .to_string()
}

/// What the Join dialog holds: the Person kept and the one joined into
/// it, their names, the fields they hold differently and what is picked
/// of each so far.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct JoinForm {
    pub keep: String,
    pub other: String,
    pub keep_name: String,
    pub other_name: String,
    pub differences: Vec<JoinDifference>,
    pub picks: BTreeMap<String, JoinPick>,
}

impl JoinForm {
    /// The form for joining the Person `other` into the Person `keep`.
    pub fn of(store: &Store, keep: &str, other: &str) -> Result<JoinForm> {
        let notes = Notes::new(store);
        let name = |id: &str| -> Result<String> {
            Ok(notes
                .by_id(id)?
                .map(|n| note_kinds::name(&n.shown_text()).to_string())
                .unwrap_or_default())
        };
        Ok(JoinForm {
            keep: keep.to_string(),
            other: other.to_string(),
            keep_name: name(keep)?,
            other_name: name(other)?,
            differences: PersonJoin::new(store).differences(keep, other)?,
            picks: BTreeMap::new(),
        })
    }
}

/// What a click in the dialog asked.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum JoinAsk {
    Cancel,
    Join,
}

/// The dialog of `form` (obf-1281): its title and the line naming the
/// Person kept, then for each field its label, both values side by side,
/// a picture as itself (obf-1319), and its choice chips, then Cancel and
/// Join, which Ctrl+Enter also runs.
pub fn dialog(
    ui: &mut Ui,
    t: &L10n,
    (cache, store): (&mut PhotoCache, &Store),
    form: &mut JoinForm,
) -> Option<JoinAsk> {
    design::dialog_title(ui, t.people_join());
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    ui.label(RichText::new(t.people_join_keeps(&form.keep_name, &form.other_name)).color(text));
    egui::ScrollArea::vertical()
        .max_height(FIELDS_HEIGHT)
        .auto_shrink([false, true])
        .show(ui, |ui| {
            for d in &form.differences {
                ui.add_space(12.0);
                ui.label(RichText::new(label(t, &d.field)).strong().color(text));
                ui.columns(2, |columns| {
                    if let [left, right] = columns {
                        if d.field == fields::PICTURE {
                            picture(left, t, (&mut *cache, store), &d.left);
                            picture(right, t, (&mut *cache, store), &d.right);
                        } else {
                            left.label(RichText::new(shown(t, &d.field, &d.left)).color(text));
                            right.label(RichText::new(shown(t, &d.field, &d.right)).color(weak));
                        }
                    }
                });
                let mut pick = form.picks.get(&d.field).copied().unwrap_or(JoinPick::Left);
                let mut options = vec![
                    (JoinPick::Left, t.people_join_left().to_string()),
                    (JoinPick::Right, t.people_join_right().to_string()),
                ];
                if d.offers_both() {
                    options.push((JoinPick::Both, t.people_join_both().to_string()));
                }
                ui.push_id(("join", d.field.as_str()), |ui| {
                    if chip_row(ui, &mut pick, options) {
                        form.picks.insert(d.field.clone(), pick);
                    }
                });
            }
        });
    ui.add_space(12.0);
    let mut asked = None;
    crate::dialog_box::buttons(ui, |ui| {
        if design::row_button(ui, icons::CLOSE, t.cancel()).clicked() {
            asked = Some(JoinAsk::Cancel);
        }
        if theme::main_action(ui, true, icons::JOIN, t.people_join_do()) {
            asked = Some(JoinAsk::Join);
        }
    });
    asked
}

/// How tall the fields grow before they scroll.
const FIELDS_HEIGHT: f32 = 420.0;

/// How tall a picture is drawn in the dialog (obf-1319).
const PICTURE_HEIGHT: f32 = 96.0;

/// The photo `hash` as a picture, or the photo icon while its bytes are
/// not on this Device.
fn picture(ui: &mut Ui, t: &L10n, (cache, store): (&mut PhotoCache, &Store), hash: &str) {
    let Some(texture) = cache.get(ui, store, hash) else {
        let weak = ui.visuals().weak_text_color();
        icons::show(ui, icons::PHOTO, 32.0, weak);
        return;
    };
    let size = texture.resolution_vec2();
    let width = size.x * PICTURE_HEIGHT / size.y.max(1.0);
    ui.add(
        egui::Image::new(&texture)
            .fit_to_exact_size(egui::vec2(width, PICTURE_HEIGHT))
            .corner_radius(6.0)
            .alt_text(t.photo()),
    );
}

/// `value` of `field` as the Person's page shows it: a birthday in
/// words, any other as it is.
fn shown(t: &L10n, field: &str, value: &str) -> String {
    match (field, Birthday::parse(Some(value))) {
        (keys::BIRTHDAY, Some(birthday)) => person_note_view::birthday_text(t, birthday),
        _ => value.to_string(),
    }
}

/// The label of `field`, as the Person's page names it.
fn label<'a>(t: &'a L10n, field: &str) -> &'a str {
    match field {
        fields::NAME => t.note_name(),
        fields::DESCRIPTION => t.note_description(),
        fields::PICTURE => t.desk_person_picture(),
        keys::PREFIX => t.person_note_prefix(),
        keys::GIVEN_NAME => t.person_note_given_name(),
        keys::MIDDLE_NAME => t.person_note_middle_name(),
        keys::FAMILY_NAME => t.person_note_family_name(),
        keys::SUFFIX => t.person_note_suffix(),
        keys::BIRTHDAY => t.person_note_birthday(),
        keys::COMPANY => t.person_note_company(),
        keys::ROLE => t.person_note_role(),
        keys::WEBSITE => t.person_note_website(),
        _ => "",
    }
}
