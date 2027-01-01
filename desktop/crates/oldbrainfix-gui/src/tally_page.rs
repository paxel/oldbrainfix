//! The New Tally page (#161), as the phone's `tally_form_screen.dart`
//! draws it, in a dialog over the window: its name, then a row per
//! field, one at first, with "Add field" for the next. A field's row is
//! its name and its settings as badges ([`crate::setting_badges`]): its
//! kind (#264), a number or a Check field, how several sets or entries
//! in a bar count and its unit, which a Check field has not, and its
//! target, each opening its small editor. The unit is typed with the known units it
//! may mean as suggestions under it (#159), and the rule follows its kind
//! until it is picked. Save files the Tally where the page was opened
//! from, Unsorted for none, with every row that has a name; rows left
//! without one are dropped. Leaving it by Esc, a click beside it or back
//! saves as Save does once something was typed or picked (#275); while
//! it can't be saved it asks once whether to discard it. Left as it
//! opened, or by Cancel, it makes nothing.
//!
//! "Met with someone…" (obf-1203), while no field is typed and not on the
//! way to a Session, turns the page into one that asks who was met: a
//! name, with the Persons whose name holds what is typed listed under it
//! to pick (obf-1244). Save makes "Met with" and the Person's name, a
//! Tally of the one Check field "Met" holding the Relation "Met" to the
//! Person picked, or to a new Person of the name typed, made where the
//! Tally goes, as the phone's makes it; "New Tally" in its place turns
//! it back, the name kept.

use egui::{Id, RichText, Ui};
use oldbrainfix_core::person_notes::PersonNotes;
use oldbrainfix_core::tally_units;
use oldbrainfix_core::{Notes, Store, Tallies, TallyRule, UnitSystem};

use crate::app::{chip_row, embossed};
use crate::design;
use crate::icons;
use crate::l10n::L10n;
use crate::leave_saves::Leaving;
use crate::setting_badges::{BadgeValue, badge, badge_dialog, badge_row};
use crate::tally_unit_match::{self, UnitNames};
use crate::tally_view::{self, kind_name};
use crate::theme::{self, Tones};

/// What was asked of the page.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PageIntent {
    Save,
    Close,
}

/// The setting of a field whose small editor is open.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Editing {
    Kind,
    Rule,
    Unit,
    Target,
}

/// One field as it is typed: its name, its unit as typed and the known
/// one a suggestion picked, its rule, which follows the unit until it is
/// picked, and its target as typed.
#[derive(Debug, Clone)]
struct FieldDraft {
    /// Keeps its text fields' ids while rows are added.
    key: u64,
    name: String,
    unit_text: String,
    /// The code of the known unit a suggestion put into the unit, until
    /// it is typed in again.
    picked: Option<&'static str>,
    rule: TallyRule,
    rule_picked: bool,
    /// Whether it is a Check field (#264): no unit, no rule and no target
    /// (obf-1381).
    check: bool,
    target: String,
    /// Set by a Save that found the target no number.
    target_invalid: bool,
}

impl FieldDraft {
    fn new(key: u64) -> FieldDraft {
        FieldDraft {
            key,
            name: String::new(),
            unit_text: String::new(),
            picked: None,
            rule: TallyRule::Sum,
            rule_picked: false,
            check: false,
            target: String::new(),
            target_invalid: false,
        }
    }

    /// The unit as it is stored; a Check field has none.
    fn unit(&self, system: UnitSystem) -> String {
        if self.check {
            return String::new();
        }
        match self.picked {
            Some(code) => code.to_string(),
            None => tally_unit_match::unit_of_typed(&self.unit_text, system),
        }
    }

    /// The target in the base unit; `None` for none or no number, and for
    /// a Check field, which takes none (obf-1381).
    fn target(&self, system: UnitSystem) -> Option<f64> {
        let text = self.target.trim();
        if self.check || text.is_empty() {
            return None;
        }
        tally_units::parse_shown(text, &self.unit(system), system)
    }

    /// Whether nothing was typed or picked in it.
    fn blank(&self) -> bool {
        self.name.trim().is_empty()
            && self.unit_text.trim().is_empty()
            && self.picked.is_none()
            && !self.rule_picked
            && !self.check
            && self.target.trim().is_empty()
    }

    /// Whether its target is typed but no number, for a number field with
    /// a name.
    fn target_wrong(&self, system: UnitSystem) -> bool {
        !self.check
            && !self.name.trim().is_empty()
            && !self.target.trim().is_empty()
            && self.target(system).is_none()
    }

    /// The rule follows the kind of unit until it is picked.
    fn unit_changed(&mut self, system: UnitSystem) {
        if !self.rule_picked {
            self.rule = tally_units::default_rule(tally_units::kind_of(&self.unit(system)));
        }
    }
}

/// The New Tally page as it is filled in.
#[derive(Debug, Clone)]
pub struct TallyPage {
    /// The Area or Topic it goes into; `None` for none.
    pub place: Option<String>,
    /// Whether it was opened from the New Session page, which gets the
    /// Tally made, ticked in its pool.
    pub for_session: bool,
    name: String,
    /// The name as the page opened, to tell on leaving whether anything
    /// changed (#275).
    name_opened: String,
    fields: Vec<FieldDraft>,
    name_missing: bool,
    fields_missing: bool,
    system: UnitSystem,
    /// The names the known units are matched by, in every language.
    unit_names: UnitNames,
    /// The field, by its row's key, whose small editor is open.
    editing: Option<(u64, Editing)>,
    /// The text field to take the keyboard, until it has it.
    focus: Option<Id>,
    next: u64,
    /// Once "Met with someone…" was clicked (obf-1203): the words before
    /// the person's name and the Check field's name, in the app's
    /// language; the name then is the person's.
    met: Option<(String, String)>,
    /// The Persons "Met with someone…" offers, by id and name (obf-1244).
    persons: Vec<(String, String)>,
    /// The Person picked among them, until the name is typed otherwise.
    picked: Option<String>,
    /// The Person the last Save made for "Met with someone…", to offer
    /// the Area for people when it is the first.
    pub made_person: Option<String>,
}

const NAME_FIELD: &str = "new tally name";

/// The Persons "Met with someone…" offers (obf-1244): those in the lists
/// with a name, by id and name, ordered by name whatever its case; the
/// desktop has no Area Locks, so none is closed.
pub fn persons_of(store: &Store) -> oldbrainfix_core::Result<Vec<(String, String)>> {
    let persons = PersonNotes::new(store);
    let mut shown = Vec::new();
    for note in Notes::new(store).all()? {
        if !persons.is_person(&note.id)? {
            continue;
        }
        let text = note.screen_text();
        let name = oldbrainfix_core::note_kinds::name(&text).trim();
        if !name.is_empty() {
            shown.push((note.id.clone(), name.to_string()));
        }
    }
    shown.sort_by_cached_key(|(_, name)| name.to_lowercase());
    Ok(shown)
}

fn field_id(key: u64) -> Id {
    Id::unique(("new tally field", key))
}

impl TallyPage {
    /// An empty page, filed into `place`, for units in `system`.
    pub fn new(place: Option<String>, for_session: bool, system: UnitSystem) -> TallyPage {
        TallyPage {
            place,
            for_session,
            name: String::new(),
            name_opened: String::new(),
            fields: vec![FieldDraft::new(1)],
            name_missing: false,
            fields_missing: false,
            system,
            unit_names: tally_unit_match::unit_names(system),
            editing: None,
            focus: Some(Id::unique(NAME_FIELD)),
            next: 1,
            met: None,
            persons: Vec::new(),
            picked: None,
            made_person: None,
        }
    }

    /// The page offering the Persons `persons`, by id and name, to "Met
    /// with someone…" (obf-1244).
    pub fn with_persons(mut self, persons: Vec<(String, String)>) -> TallyPage {
        self.persons = persons;
        self
    }

    /// The page with its name starting as `name`, such as the tags a
    /// Session's pool is filtered by (#220).
    pub fn with_name(mut self, name: String) -> TallyPage {
        self.name_opened = name.clone();
        self.name = name;
        self
    }

    /// Whether anything was typed or picked since the page opened
    /// (#275); a row added and left empty is nothing.
    pub fn changed(&self) -> bool {
        self.name.trim() != self.name_opened.trim() || !self.fields.iter().all(FieldDraft::blank)
    }

    /// Whether Save would make the Tally: a name, a field with a name and
    /// no target that is no number.
    pub fn valid(&self) -> bool {
        if self.met.is_some() {
            return !self.name.trim().is_empty();
        }
        !self.name.trim().is_empty()
            && self.fields.iter().any(|f| !f.name.trim().is_empty())
            && !self.fields.iter().any(|f| f.target_wrong(self.system))
    }

    /// What leaving the page comes to (#275).
    pub fn leaving(&self) -> Leaving {
        Leaving::of(self.changed(), self.valid())
    }

    /// Says what to fix and gives the first field to fix the keyboard, as
    /// Save and Keep editing do; whether anything needs fixing.
    pub fn show_what_to_fix(&mut self) -> bool {
        let system = self.system;
        self.name_missing = self.name.trim().is_empty();
        if self.met.is_some() {
            if self.name_missing {
                self.focus = Some(Id::unique(NAME_FIELD));
            }
            return self.name_missing;
        }
        self.fields_missing = self.fields.iter().all(|f| f.name.trim().is_empty());
        for field in &mut self.fields {
            field.target_invalid = field.target_wrong(system);
        }
        self.focus = if self.name_missing {
            Some(Id::unique(NAME_FIELD))
        } else if self.fields_missing {
            self.fields.first().map(|f| field_id(f.key))
        } else {
            self.fields
                .iter()
                .find(|f| f.target_invalid)
                .map(|f| field_id(f.key))
        };
        self.name_missing || self.fields_missing || self.fields.iter().any(|f| f.target_invalid)
    }

    /// The name as typed, without the blanks around it.
    pub fn name(&self) -> &str {
        self.name.trim()
    }

    /// Writes the Tally when nothing needs fixing, its Note filed into
    /// [`TallyPage::place`] with every field that has a name, in their
    /// order; the new Note's id, or `None` while something needs fixing,
    /// which then says so and takes the keyboard.
    pub fn save(&mut self, store: &Store) -> oldbrainfix_core::Result<Option<String>> {
        if self.show_what_to_fix() {
            return Ok(None);
        }
        let name = self.name.trim().to_string();
        let place = self.place.as_deref();
        if let Some((prefix, check)) = &self.met {
            // A sync while the page was open may have taken the Person
            // away; then a new one is made of the name.
            let picked = match &self.picked {
                Some(id) => match Notes::new(store).by_id(id)? {
                    Some(note)
                        if !note.is_trashed()
                            && !note.is_merged()
                            && PersonNotes::new(store).is_person(id)? =>
                    {
                        Some(id.clone())
                    }
                    _ => None,
                },
                None => None,
            };
            let (id, made) = store.batch(|| {
                let (person, made) = match &picked {
                    Some(id) => (id.clone(), None),
                    None => {
                        let id = PersonNotes::new(store).add(&name, place)?;
                        (id.clone(), Some(id))
                    }
                };
                let tally =
                    Tallies::new(store).make_met_with_person(&person, prefix, check, place)?;
                Ok((tally, made))
            })?;
            self.made_person = made;
            return Ok(Some(id));
        }
        let system = self.system;
        let fields: Vec<&FieldDraft> = self
            .fields
            .iter()
            .filter(|f| !f.name.trim().is_empty())
            .collect();
        let id = store.batch(|| {
            let note = Notes::new(store).capture(&name, place, None)?;
            let tallies = Tallies::new(store);
            for field in &fields {
                if field.check {
                    tallies.add_check(&note.id, field.name.trim(), field.target(system))?;
                } else {
                    tallies.add_field(
                        &note.id,
                        field.name.trim(),
                        &field.unit(system),
                        field.target(system),
                        Some(field.rule),
                    )?;
                }
            }
            Ok(note.id)
        })?;
        Ok(Some(id))
    }

    /// The Persons whose name holds the name typed, all while none is,
    /// each a chip a click picks, which puts its name into the field; the
    /// pick goes once the name is typed otherwise (obf-1244).
    fn show_persons(&mut self, ui: &mut Ui, t: &L10n) {
        let typed = self.name.trim().to_lowercase();
        if let Some(picked) = &self.picked
            && !self
                .persons
                .iter()
                .any(|(id, name)| id == picked && name.to_lowercase() == typed)
        {
            self.picked = None;
        }
        let matching: Vec<&(String, String)> = self
            .persons
            .iter()
            .filter(|(_, name)| name.to_lowercase().contains(&typed))
            .collect();
        let weak = ui.visuals().weak_text_color();
        ui.label(RichText::new(t.tally_met_with_hint()).color(weak));
        if matching.is_empty() {
            return;
        }
        let mut clicked = None;
        egui::ScrollArea::vertical()
            .id_salt("met with persons")
            .max_height(200.0)
            .show(ui, |ui| {
                crate::pictograms::wrapped(ui, |ui| {
                    for (id, name) in matching {
                        let picked = self.picked.as_deref() == Some(id.as_str());
                        if design::chip(ui, picked, name).clicked() {
                            clicked = Some((id.clone(), name.clone()));
                        }
                    }
                });
            });
        if let Some((id, name)) = clicked {
            self.name = name;
            self.picked = Some(id);
            self.name_missing = false;
        }
    }

    /// Draws the page and the small editor open over it; what was asked.
    pub fn show(&mut self, ui: &mut Ui, t: &L10n, tones: Tones) -> Option<PageIntent> {
        let text = ui.visuals().text_color();
        let error = ui.visuals().error_fg_color;
        let mut intent = None;
        let focus = self.focus;
        let system = self.system;
        let fields_missing = self.fields_missing;
        // Whether the field asked for took the keyboard, and the badge
        // clicked.
        let mut focused = false;
        let mut opened_badge = None;
        egui::ScrollArea::vertical()
            .id_salt("new tally")
            .auto_shrink([false, false])
            .show(ui, |ui| {
                ui.spacing_mut().item_spacing.y = 16.0;
                ui.add_space(4.0);
                let title = if self.met.is_some() {
                    t.tally_met_with_title()
                } else {
                    t.new_tally()
                };
                crate::design::dialog_title(ui, title);
                crate::pictograms::wrapped(ui, |ui| {
                    if theme::main_action(ui, true, icons::SAVE_FILE, t.save()) {
                        intent = Some(PageIntent::Save);
                    }
                    if design::row_button(ui, icons::CLOSE, t.cancel()).clicked() {
                        intent = Some(PageIntent::Close);
                    }
                });
                // The way to a Tally of meeting someone (obf-1203), while
                // no field is typed; a name typed stays, as the person's.
                // In its place then the way back to the whole page, the
                // name kept.
                let offers_met = self.met.is_none()
                    && !self.for_session
                    && self.fields.iter().all(FieldDraft::blank);
                if offers_met
                    && design::text_button(ui, icons::PERSON, t.tally_met_with()).clicked()
                {
                    let words = t.tally_met_with_prefix().to_string();
                    self.met = Some((words, t.tally_met_field().to_string()));
                    self.fields_missing = false;
                    self.editing = None;
                    self.focus = Some(Id::unique(NAME_FIELD));
                } else if self.met.is_some()
                    && design::text_button(ui, icons::TALLY, t.new_tally()).clicked()
                {
                    self.met = None;
                    self.name_missing = false;
                    self.focus = Some(Id::unique(NAME_FIELD));
                }
                let met = self.met.is_some();
                embossed(ui, tones, false, None, |ui| {
                    let label = ui.label(RichText::new(t.kind_name()).strong());
                    let field = ui
                        .add(
                            crate::theme::field(ui, &mut self.name)
                                .id(Id::unique(NAME_FIELD))
                                .text_color(text)
                                .desired_width(f32::INFINITY),
                        )
                        .labelled_by(label.id);
                    crate::text_menu::show(ui, t, &field, &self.name);
                    if focus == Some(field.id) {
                        field.request_focus();
                        focused |= field.has_focus();
                    }
                    if self.name_missing {
                        ui.label(RichText::new(t.kind_name_missing()).color(error));
                    }
                });
                // Its one Check field is made by Save; the Persons whose
                // name holds what is typed to pick from (obf-1244).
                if met {
                    self.show_persons(ui, t);
                    return;
                }
                ui.label(RichText::new(t.tally_fields()).strong());
                for (index, field) in self.fields.iter_mut().enumerate() {
                    embossed(ui, tones, false, None, |ui| {
                        ui.spacing_mut().item_spacing.y = 8.0;
                        let label = ui.label(RichText::new(t.tally_field_name()).strong());
                        let id = field_id(field.key);
                        let typed = ui
                            .add(
                                crate::theme::field(ui, &mut field.name)
                                    .id(id)
                                    .hint_text(t.tally_field_name_hint())
                                    .text_color(text)
                                    .desired_width(f32::INFINITY),
                            )
                            .labelled_by(label.id);
                        crate::text_menu::show(ui, t, &typed, &field.name);
                        if focus == Some(id) {
                            typed.request_focus();
                            focused |= typed.has_focus();
                        }
                        if index == 0 && fields_missing {
                            ui.label(RichText::new(t.tally_fields_missing()).color(error));
                        }
                        let unit = tally_units::shown_unit(&field.unit(system), system);
                        let target = field.target.trim();
                        let rule = tally_view::rule_value(t, field.rule);
                        let unit_value = if unit.is_empty() {
                            t.tally_no_unit().to_string()
                        } else {
                            unit.clone()
                        };
                        let target_value = match (target.is_empty(), unit.is_empty()) {
                            (true, _) => t.tally_no_target().to_string(),
                            (false, true) => target.to_string(),
                            (false, false) => format!("{target} {unit}"),
                        };
                        let shown = (t, tones);
                        let mut opened = None;
                        let kind = BadgeValue::Text(if field.check {
                            t.tally_field_kind_check()
                        } else {
                            t.tally_field_kind_number()
                        });
                        badge_row(ui, |ui| {
                            let mut badges = vec![(
                                icons::TALLY_CHECK,
                                t.tally_field_kind(),
                                kind,
                                Editing::Kind,
                            )];
                            if !field.check {
                                badges.push((
                                    icons::TALLY_RULE,
                                    t.tally_rule(),
                                    rule,
                                    Editing::Rule,
                                ));
                                badges.push((
                                    icons::TALLY_UNIT,
                                    t.tally_unit(),
                                    BadgeValue::Text(&unit_value),
                                    Editing::Unit,
                                ));
                                // A Check field's grid shows no
                                // target (obf-1381).
                                badges.push((
                                    icons::TALLY_TARGET,
                                    t.tally_target_badge(),
                                    BadgeValue::Text(&target_value),
                                    Editing::Target,
                                ));
                            }
                            for (icon, setting, value, editing) in badges {
                                if badge(ui, shown, (icon, None), setting, Some(value), true)
                                    .clicked()
                                {
                                    opened = Some(editing);
                                }
                            }
                        });
                        if let Some(editing) = opened {
                            opened_badge = Some((field.key, editing));
                        }
                        if field.target_invalid && !field.check {
                            ui.label(RichText::new(t.tally_not_a_number()).color(error));
                        }
                    });
                }
                if design::text_button(ui, icons::ADD, t.tally_add_field()).clicked() {
                    self.next = self.next.saturating_add(1);
                    let field = FieldDraft::new(self.next);
                    self.focus = Some(field_id(field.key));
                    self.fields.push(field);
                }
            });
        // Not in the dialog's first, sizing pass, which drops a focus.
        if focused && !ui.is_sizing_pass() {
            self.focus = None;
        }
        if opened_badge.is_some() {
            self.editing = opened_badge;
        }
        self.editor(ui.ctx(), t, tones);
        intent
    }

    /// The small editor of the badge clicked, while it is open.
    fn editor(&mut self, ctx: &egui::Context, t: &L10n, tones: Tones) {
        let Some((key, editing)) = self.editing else {
            return;
        };
        let system = self.system;
        let names = &self.unit_names;
        let Some(field) = self.fields.iter_mut().find(|f| f.key == key) else {
            self.editing = None;
            return;
        };
        let shown = (t, tones);
        let mut done = false;
        let closed = match editing {
            Editing::Kind => badge_dialog(
                ctx,
                shown,
                (icons::TALLY_CHECK, None),
                t.tally_field_kind(),
                |ui| {
                    let options = [
                        (false, t.tally_field_kind_number().to_string()),
                        (true, t.tally_field_kind_check().to_string()),
                    ];
                    if chip_row(ui, &mut field.check, options) {
                        done = true;
                    }
                    let weak = ui.visuals().weak_text_color();
                    let detail = t.tally_field_kind_check_detail();
                    ui.label(RichText::new(detail).small().color(weak));
                },
            ),
            Editing::Rule => badge_dialog(
                ctx,
                shown,
                (icons::TALLY_RULE, None),
                t.tally_rule(),
                |ui| {
                    let options = [
                        (TallyRule::Sum, t.tally_rule_sum().to_string()),
                        (TallyRule::Max, t.tally_rule_max().to_string()),
                    ];
                    if chip_row(ui, &mut field.rule, options) {
                        field.rule_picked = true;
                        done = true;
                    }
                },
            ),
            Editing::Unit => badge_dialog(
                ctx,
                shown,
                (icons::TALLY_UNIT, None),
                t.tally_unit(),
                |ui| {
                    let text = ui.visuals().text_color();
                    let weak = ui.visuals().weak_text_color();
                    let id = Id::unique("new tally unit");
                    let typed = ui.add(
                        crate::theme::field(ui, &mut field.unit_text)
                            .id(id)
                            .hint_text(t.tally_unit_hint())
                            .text_color(text)
                            .desired_width(f32::INFINITY),
                    );
                    crate::text_menu::show(ui, t, &typed, &field.unit_text);
                    if !typed.has_focus()
                        && !typed.lost_focus()
                        && ui.memory(|m| m.focused().is_none())
                    {
                        typed.request_focus();
                    }
                    let mut changed = typed.changed();
                    if changed {
                        field.picked = None;
                    }
                    if typed.lost_focus() && ui.input(|i| i.key_pressed(egui::Key::Enter)) {
                        done = true;
                    }
                    ui.label(RichText::new(t.tally_unit_helper()).small().color(weak));
                    let matches =
                        tally_unit_match::matching_units(&field.unit_text, system, names, None);
                    if !matches.is_empty() {
                        // Suggestions that fill in the field, not a choice of
                        // their own.
                        crate::pictograms::wrapped(ui, |ui| {
                            for known in matches {
                                let unit = tally_units::shown_unit(known.code, system);
                                let chip = ui
                                    .small_button(RichText::new(&unit).color(text))
                                    .on_hover_text(kind_name(t, known.kind));
                                if chip.clicked() {
                                    field.picked = Some(known.code);
                                    field.unit_text = unit;
                                    changed = true;
                                }
                            }
                        });
                    }
                    if changed {
                        field.unit_changed(system);
                    }
                },
            ),
            Editing::Target => badge_dialog(
                ctx,
                shown,
                (icons::TALLY_TARGET, None),
                t.tally_target_badge(),
                |ui| {
                    let text = ui.visuals().text_color();
                    let weak = ui.visuals().weak_text_color();
                    let label = ui.label(RichText::new(t.tally_target()).color(text));
                    let unit = tally_units::shown_unit(&field.unit(system), system);
                    ui.horizontal(|ui| {
                        let typed = ui
                            .add(
                                crate::theme::field(ui, &mut field.target)
                                    .id(Id::unique("new tally target"))
                                    .text_color(text)
                                    .desired_width(120.0),
                            )
                            .labelled_by(label.id);
                        crate::text_menu::show(ui, t, &typed, &field.target);
                        if !typed.has_focus()
                            && !typed.lost_focus()
                            && ui.memory(|m| m.focused().is_none())
                        {
                            typed.request_focus();
                        }
                        if typed.changed() {
                            field.target_invalid = false;
                        }
                        if typed.lost_focus() && ui.input(|i| i.key_pressed(egui::Key::Enter)) {
                            done = true;
                        }
                        ui.label(RichText::new(unit).color(text));
                    });
                    let typed = field.target.trim();
                    if !typed.is_empty() && field.target(system).is_none() {
                        ui.label(
                            RichText::new(t.tally_not_a_number())
                                .color(ui.visuals().error_fg_color),
                        );
                    }
                    ui.label(RichText::new(t.tally_target_hint()).small().color(weak));
                },
            ),
        };
        if closed || done {
            self.editing = None;
        }
    }
}
