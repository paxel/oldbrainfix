//! Shopping Lists on the desktop's screen (#122, ADR 0030), as the
//! phone's `shopping_list_view.dart` draws them: the Lines of a Shopping
//! List as a Checklist's are drawn, without groups, the open ones first
//! and the struck ones at the end, the soonest back first, each with when
//! it comes back beside it (#328);
//! on a full card checkable, on a compact one "N open"; and the Shopping
//! List part of a Note's editor.
//!
//! The editor's part lists the Lines with their boxes, typed in place as
//! one block of text as a Checklist's are (#141, #184, `line_editing`):
//! each where this Device may change it, new ones by anyone with a role
//! in its Area, every one staying in its row while the editor is open; a
//! new list starts with one empty Line. Each Line ends in the badge of
//! its reappear time (#195), "—", "Once", "4w", whose click opens its
//! dialog where this Device may change the Line: None, Once or After,
//! After with its number and Day, Week, Month or Year, each written at
//! once. For such a Line, ⋮ and a right-click on its box's row hold
//! Delete, which asks nothing: the deleted Lines fold under "Removed
//! Lines", each with Restore, and Ctrl+Z brings the last one back (#268).
//! An open one also has Move up and Move down there, which Alt+Up and
//! Alt+Down in its field take too, and the handle beside its ⋮ drags it
//! up or down, a line showing the gap it goes into: each among the open
//! Lines as they show, a struck Line staying where it is (#283).
//! "Back to a plain Note" is a badge
//! of the Note dialog (#160), as is "Show on the Agenda" (#186), whose
//! three ways the card's ⋮ offers as radio buttons too, and "Reappear
//! time for new Lines" (obf-1358), whose dialog is a Line's.
//! Nothing is written when a struck Line comes back: the window
//! reads the list again every half minute, so it shows open soon after
//! the start of its day.

use std::collections::{BTreeSet, HashSet};

use egui::{RichText, Ui};
use oldbrainfix_core::{
    BackIn, Note, Reappear, ReappearUnit, ShoppingList, ShoppingLists, ShoppingOnAgenda, Store,
    WallClock,
};

use crate::checklist_view::{
    self, CardMenu, Drags, LineAsk, LineStep, RemovedAsk, RemovedLines, ShownLine,
};
use crate::l10n::L10n;
use crate::line_editing::{self, FieldOf, TypedLine, TypedLines, Typing};
use crate::setting_badges::{BadgeValue, badge};
use crate::theme::{self, Tones};
use crate::{icons, routine_editor};

/// What a Shopping List's Line is asked from its badge, its reappear time
/// dialog and its menu.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ShopStep {
    /// Opens its reappear time dialog (#195).
    PickReappear,
    Reappear(Reappear),
    /// Its box clicked while "Select Lines" is on (obf-1359), with
    /// whether it is ticked now.
    Tick(bool),
    /// Move up and Move down among the open Lines (#283), which the
    /// editor asks as a [`ShoppingAction::Drop`].
    Up,
    Down,
    Delete,
}

/// Something asked of a Shopping List, on a card or in the editor.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ShoppingAction {
    /// Makes the Note with this id a Shopping List.
    Make(String),
    /// Turns the Shopping List of the Note back into a plain Note.
    ToPlain(String),
    /// Checks the Line with this id, striking it, or unchecks it.
    Check(String, bool),
    /// What a Line's field asked as it was typed in (#141, #184).
    Typed(Typing),
    /// A step of the menu of the Line with this id.
    Step(String, ShopStep),
    /// Chooses how the Note's Shopping List shows on this person's
    /// Agenda (#186).
    OnAgenda(String, ShoppingOnAgenda),
    /// Sets the reappear time the new Lines of the Note's Shopping List
    /// get (obf-1358).
    NewReappear(String, Reappear),
    /// "Select Lines" of the Note with this id (obf-1359): a box on each
    /// Line this Device may change.
    Select(String),
    /// Ticks the Line with this id, or unticks it, while selecting.
    Tick(String, bool),
    /// Opens the reappear time dialog of the Lines ticked.
    PickSelected,
    /// Sets the reappear time of the Lines with these ids at once.
    ReappearOf(Vec<String>, Reappear),
    /// Ends "Select Lines": Cancel, or the dialog's Close.
    SelectEnd,
    /// Something asked of "Removed Lines" (#268).
    Removed(RemovedAsk),
    /// The Line of the typed row with this key moved to just before the
    /// row of the other key, or after the open Lines (#283): dragged, or
    /// by Move up and Move down, Alt+Up and Alt+Down.
    Drop(u64, Option<u64>),
}

/// Where the row `key` of the open rows `open`, in the order they show,
/// goes by Move up, or with `up` false by Move down (#283): before the row
/// of the key given, after the open Lines with `Some(None)`; `None` at its
/// end.
pub fn moved(open: &[u64], key: u64, up: bool) -> Option<Option<u64>> {
    let at = open.iter().position(|k| *k == key)?;
    if up {
        return Some(Some(*open.get(at.checked_sub(1)?)?));
    }
    open.get(at.saturating_add(1))?;
    Some(open.get(at.saturating_add(2)).copied())
}

/// The Shopping List of the selected Note as its editor shows it.
#[derive(Debug, Clone)]
pub struct ShoppingShown {
    pub list: ShoppingList,
    /// Whether this Device may check and add Lines.
    pub checks: bool,
    /// The Lines it may rename, delete and give a reappear time, by id.
    pub editable: HashSet<String>,
    /// Whether it may turn it back into a plain Note.
    pub plain: bool,
    /// How it shows on this person's Agenda, while "Show on the Agenda"
    /// applies to it (#186).
    pub on_agenda: Option<ShoppingOnAgenda>,
    /// Its deleted Lines (#268).
    pub removed: RemovedLines,
    /// The reappear time its new Lines get (obf-1358).
    pub new_reappear: Reappear,
    /// Whether this Device may set it.
    pub sets_new_reappear: bool,
}

/// Reads the Shopping List of the Note `note` as it shows now, days as
/// `wall` shows them, or `None` while it is none; `changes` says whether
/// this Device may change the Note.
pub fn read(
    store: &Store,
    note: &Note,
    changes: bool,
    wall: &WallClock,
) -> oldbrainfix_core::Result<Option<ShoppingShown>> {
    let lists = ShoppingLists::new(store);
    let Some(list) = lists.by_note(&note.id, wall)? else {
        return Ok(None);
    };
    let mut editable = HashSet::new();
    for line in &list.lines {
        if lists.may_edit(&line.id)? {
            editable.insert(line.id.clone());
        }
    }
    let deleted = lists.deleted_lines(&note.id)?;
    Ok(Some(ShoppingShown {
        checks: lists.may_check(&note.id)?,
        editable,
        plain: changes && note.text_editable,
        on_agenda: on_agenda(&lists, &note.id)?,
        removed: RemovedLines::read(store, deleted, |id| lists.may_edit(id))?,
        new_reappear: lists.new_reappear(&note.id)?,
        sets_new_reappear: lists.may_set_new_reappear(&note.id)?,
        list,
    }))
}

/// How the Shopping List of `note` shows on this person's Agenda, or
/// `None` while "Show on the Agenda" does not apply to it (#186): offered
/// while no Line is open too, for when Lines come back.
pub fn on_agenda(
    lists: &ShoppingLists,
    note: &str,
) -> oldbrainfix_core::Result<Option<ShoppingOnAgenda>> {
    if !lists.may_show_on_agenda(note)? {
        return Ok(None);
    }
    Ok(Some(lists.on_agenda(note)?))
}

/// The words of a way a Shopping List or a Checklist shows on the Agenda.
pub fn on_agenda_label(t: &L10n, shows: ShoppingOnAgenda) -> &'static str {
    match shows {
        ShoppingOnAgenda::Off => t.setting_off(),
        ShoppingOnAgenda::Count => t.shopping_on_agenda_count(),
        ShoppingOnAgenda::Lines => t.shopping_on_agenda_lines(),
    }
}

/// The way `shows` as the value icon of its badge (#192), the phone's
/// `shoppingOnAgendaIcon`.
pub fn on_agenda_icon(shows: ShoppingOnAgenda) -> char {
    match shows {
        ShoppingOnAgenda::Off => crate::setting_badges::switch_icon(false),
        ShoppingOnAgenda::Count => crate::icons::COUNT,
        ShoppingOnAgenda::Lines => crate::icons::FORMAT_BULLETS,
    }
}

/// The Lines of `list` as they are drawn: open ones first, struck ones at
/// the end, the soonest back first, each with when it comes back beside
/// it ("in 3 days", #328).
pub fn shown_lines(t: &L10n, list: &ShoppingList) -> Vec<ShownLine> {
    list.lines
        .iter()
        .map(|line| ShownLine {
            id: line.id.clone(),
            text: line.text.clone(),
            in_group: false,
            checked: line.struck,
            below: None,
            beside: line
                .back_in
                .filter(|_| line.struck)
                .map(|back| back_in_words(t, back)),
        })
        .collect()
}

/// How far off a struck Line's day back is, in words (#328): "tomorrow",
/// "in 3 days", "in 3 weeks", "in 2 months", "in 1 year", as the phone's
/// `backInWords`.
pub fn back_in_words(t: &L10n, back: BackIn) -> String {
    match back.unit {
        ReappearUnit::Day => t.shopping_back_days(back.count),
        ReappearUnit::Week => t.shopping_back_weeks(back.count),
        ReappearUnit::Month => t.shopping_back_months(back.count),
        ReappearUnit::Year => t.shopping_back_years(back.count),
    }
}

/// The words of a reappear time: "Manual" (obf-1357), "Once", "2 weeks",
/// "3 months".
pub fn reappear_label(t: &L10n, reappear: Reappear) -> String {
    match reappear {
        Reappear::Unset => t.shopping_reappear_manual().to_string(),
        Reappear::Once => t.shopping_once().to_string(),
        Reappear::After(count, unit) => {
            let count = i64::from(count);
            match unit {
                ReappearUnit::Day => t.shopping_days(count),
                ReappearUnit::Week => t.shopping_weeks(count),
                ReappearUnit::Month => t.shopping_months(count),
                ReappearUnit::Year => t.shopping_years(count),
            }
        }
    }
}

/// A reappear time as its badge shows it, short text (#192, #195): "—"
/// for none, "Once", "4w", "3m".
pub fn reappear_short(t: &L10n, reappear: Reappear) -> String {
    match reappear {
        Reappear::Unset => "—".to_string(),
        Reappear::Once => t.shopping_once().to_string(),
        Reappear::After(count, unit) => {
            let count = i64::from(count);
            match unit {
                ReappearUnit::Day => t.shopping_short_days(count),
                ReappearUnit::Week => t.shopping_short_weeks(count),
                ReappearUnit::Month => t.shopping_short_months(count),
                ReappearUnit::Year => t.shopping_short_years(count),
            }
        }
    }
}

/// The badge of a Line's reappear time at its end (#195), read as
/// "Reappear time: 4 weeks"; clicked while `active`, it asks for its
/// dialog.
fn reappear_badge(
    ui: &mut Ui,
    shown: (&L10n, Tones),
    reappear: Reappear,
    active: bool,
) -> Option<ShopStep> {
    let t = shown.0;
    let short = reappear_short(t, reappear);
    let words = reappear_label(t, reappear);
    let value = BadgeValue::Short(&short, &words);
    let clicked = badge(
        ui,
        shown,
        (icons::REAPPEAR, None),
        t.shopping_reappear(),
        Some(value),
        active,
    )
    .clicked();
    (active && clicked).then_some(ShopStep::PickReappear)
}

/// What a Line's reappear time dialog shows of `current` (#195): Manual,
/// Once or After as choice chips, After with its number from 1 to 99 and
/// Day, Week, Month or Year under it; the time picked, written at once by
/// the caller. After starts at a week.
pub fn reappear_editor(ui: &mut Ui, t: &L10n, current: Reappear) -> Option<Reappear> {
    #[derive(Clone, Copy, PartialEq)]
    enum Kind {
        None,
        Once,
        After,
    }
    let mut kind = match current {
        Reappear::Unset => Kind::None,
        Reappear::Once => Kind::Once,
        Reappear::After(..) => Kind::After,
    };
    let options = [
        (Kind::None, t.shopping_reappear_manual().to_string()),
        (Kind::Once, t.shopping_once().to_string()),
        (Kind::After, t.shopping_reappear_after().to_string()),
    ];
    if crate::app::chip_row(ui, &mut kind, options) {
        return Some(match kind {
            Kind::None => Reappear::Unset,
            Kind::Once => Reappear::Once,
            Kind::After => Reappear::FALLBACK,
        });
    }
    let Reappear::After(count, unit) = current else {
        return None;
    };
    let mut number = i64::from(count);
    let most = Some(i64::from(Reappear::MAX_COUNT));
    if routine_editor::stepper(ui, t, &mut number, (1, most), None) {
        return u32::try_from(number)
            .ok()
            .and_then(|n| Reappear::after(n, unit));
    }
    let mut picked = unit;
    let units = ReappearUnit::ALL.map(|u| {
        let words = match u {
            ReappearUnit::Day => t.unit_days(number),
            ReappearUnit::Week => t.unit_weeks(number),
            ReappearUnit::Month => t.unit_months(number),
            ReappearUnit::Year => t.unit_years(number),
        };
        (u, words)
    });
    (crate::app::chip_row(ui, &mut picked, units) && picked != unit)
        .then_some(Reappear::After(count, picked))
}

/// The menu of a Line, from its ⋮ and a right-click on it: Move up and
/// Move down with their keys as far as `(up, down)` say, and "Delete for
/// good"; the step clicked.
fn line_menu(ui: &mut Ui, t: &L10n, (up, down): (bool, bool)) -> Option<ShopStep> {
    let mut picked = None;
    if up && checklist_view::step_button(ui, t, LineStep::Up) {
        picked = Some(ShopStep::Up);
    }
    if down && checklist_view::step_button(ui, t, LineStep::Down) {
        picked = Some(ShopStep::Down);
    }
    if theme::destructive(
        ui,
        true,
        icons::DELETE_FOREVER,
        t.shopping_delete_for_good(),
    )
    .clicked()
    {
        picked = Some(ShopStep::Delete);
    }
    picked
}

/// How many Lines of `list` are open, on a compact card.
pub fn card_count(ui: &mut Ui, t: &L10n, list: &ShoppingList) {
    let text = ui.visuals().text_color();
    let said = t.shopping_open_count(list.open_count() as i64);
    ui.label(RichText::new(said).size(14.0).color(text));
}

/// The Shopping List part of a Note's editor (#122), under its text in
/// its card (obf-1071): its Lines as they are typed in `typed`, in their
/// rows, each typed in place where this Device may (#141, #184), and "Add
/// a Line". While "Select Lines" is on, `selecting` holds the Lines
/// ticked (obf-1359): a bar over the Lines with "Reappear time" for them
/// and Cancel, and a box in place of the badge of each Line this Device
/// may change.
pub fn section(
    ui: &mut Ui,
    (t, tones): (&L10n, Tones),
    (shown, selecting): (&ShoppingShown, Option<&BTreeSet<String>>),
    typed: &mut TypedLines,
    actions: &mut Vec<ShoppingAction>,
) {
    let list = &shown.list;
    // In the card of its name, which heads it (obf-1071).
    ui.scope(|ui| {
        if let Some(ticked) = selecting {
            select_bar(ui, t, !ticked.is_empty(), actions);
        }
        let menued = typed.with_menus(&shown.editable);
        let lines = shown_lines(t, list);
        let rows: Vec<ShownLine> = typed
            .rows
            .iter()
            .map(|row| {
                let line = row
                    .id
                    .as_ref()
                    .and_then(|id| lines.iter().find(|l| &l.id == id));
                match line {
                    Some(line) => ShownLine {
                        text: row.typed(),
                        ..line.clone()
                    },
                    // New, or gone from the list a moment ago.
                    None => ShownLine {
                        id: row.shown_id(),
                        text: row.typed(),
                        in_group: false,
                        checked: false,
                        below: None,
                        beside: None,
                    },
                }
            })
            .collect();
        // The rows of the open Lines, which move among themselves (#283);
        // an empty new Line is no place to go to.
        let open: Vec<u64> = typed
            .rows
            .iter()
            .zip(&rows)
            .filter(|(row, line)| !line.checked && (row.id.is_some() || !row.typed().is_empty()))
            .map(|(row, _)| row.key)
            .collect();
        let keys: Vec<(u64, String)> = typed
            .rows
            .iter()
            .map(|row| (row.key, row.shown_id()))
            .collect();
        let key_of = |id: &str| keys.iter().find(|(_, i)| i == id).map(|(key, _)| *key);
        let moves = |id: &str| {
            let can = |up| {
                key_of(id).is_some_and(|key| menued.contains(id) && moved(&open, key, up).is_some())
            };
            (can(true), can(false))
        };
        let menu = |ui: &mut Ui, id: &str| line_menu(ui, t, moves(id));
        let menus = (&menued, &menu as &dyn Fn(&mut Ui, &str) -> Option<ShopStep>);
        // A new Line, and one this Device may change, by anyone who may add.
        let in_place = |row: &TypedLine| {
            shown.checks && row.id.as_ref().is_none_or(|id| shown.editable.contains(id))
        };
        let fields: Vec<u64> = typed
            .rows
            .iter()
            .filter(|r| in_place(r))
            .map(|r| r.key)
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
                (key, FieldOf::Shopping),
                (line.checked, width),
                (above, below),
                &mut typing,
            );
            true
        };
        // A new Line gets the list's time for new Lines (obf-1358); a
        // click stores it first.
        let trailing = |ui: &mut Ui, line: &ShownLine| {
            if let Some(ticked) = selecting
                && list.line(&line.id).is_some()
                && shown.editable.contains(&line.id)
            {
                let on = ticked.contains(&line.id);
                return select_box(ui, t, &line.text, on).then_some(ShopStep::Tick(!on));
            }
            let (reappear, active) = match list.line(&line.id) {
                Some(stored) => (stored.reappear, shown.editable.contains(&line.id)),
                None => (
                    shown.new_reappear,
                    shown.checks && menued.contains(&line.id),
                ),
            };
            reappear_badge(ui, (t, tones), reappear, active)
        };
        let rows = checklist_view::as_clicked(ui.ctx(), &rows, None);
        let asked = checklist_view::line_rows(
            ui,
            (t, tones),
            &rows,
            shown.checks,
            (Some(menus), Some(&mut field), Some(&trailing)),
            Some(Drags {
                rows: &mut drags,
                checked: false,
            }),
        );
        // Move up and Move down, and Alt+Up and Alt+Down, among the open
        // rows as they show (#283).
        let step_to = |key: u64, up: bool| {
            let (_, id) = keys.iter().find(|(k, _)| *k == key)?;
            if !menued.contains(id) {
                return None;
            }
            moved(&open, key, up).map(|before| ShoppingAction::Drop(key, before))
        };
        for asked in asked {
            actions.extend(match asked {
                LineAsk::Check(id, checked) => Some(ShoppingAction::Check(id, checked)),
                LineAsk::Menu(id, step @ (ShopStep::Up | ShopStep::Down)) => {
                    key_of(&id).and_then(|key| step_to(key, step == ShopStep::Up))
                }
                LineAsk::Menu(id, ShopStep::Tick(on)) => Some(ShoppingAction::Tick(id, on)),
                LineAsk::Menu(id, step) => Some(ShoppingAction::Step(id, step)),
            });
        }
        // Back to a plain Note is the Note dialog's kind badge (#160).
        for asked in typing {
            actions.extend(match asked {
                Typing::Move(key, up) => step_to(key, up),
                asked => Some(ShoppingAction::Typed(asked)),
            });
        }
        let drawn: Vec<_> = drags
            .into_iter()
            .filter(|row| key_of(&row.id).is_some_and(|key| open.contains(&key)))
            .collect();
        if let Some((from, before)) = checklist_view::line_drop_shown(ui, tones, typed, &drawn) {
            actions.push(ShoppingAction::Drop(from, before));
        }
        checklist_view::under_lines(ui, typed, fields.last().copied());
        let mut removed = Vec::new();
        checklist_view::removed_lines(ui, t, &list.note_id, &shown.removed, &mut removed);
        actions.extend(removed.into_iter().map(ShoppingAction::Removed));
    });
}

/// The bar over the Lines while "Select Lines" is on (obf-1359): "Reappear
/// time", for the Lines ticked while `any` is, and Cancel.
fn select_bar(ui: &mut Ui, t: &L10n, any: bool, actions: &mut Vec<ShoppingAction>) {
    crate::pictograms::wrapped(ui, |ui| {
        let text = ui.visuals().text_color();
        let words = t.shopping_reappear();
        let set = egui::Button::new(RichText::new(words).color(text));
        if crate::alt_keys::add_enabled(ui, any, set, icons::REAPPEAR, words, text).clicked() {
            actions.push(ShoppingAction::PickSelected);
        }
        if crate::alt_keys::button(ui, icons::CLOSE, t.cancel(), text).clicked() {
            actions.push(ShoppingAction::SelectEnd);
        }
    });
    ui.add_space(8.0);
}

/// The box of the Line `text` while "Select Lines" is on (obf-1359),
/// ticked while `on`, named "Select Milk" for a screen reader; whether it
/// was clicked.
fn select_box(ui: &mut Ui, t: &L10n, text: &str, on: bool) -> bool {
    let mut ticked = on;
    let name = t.shopping_select_line(text);
    let tick = theme::square_boxes(ui, |ui| ui.add(egui::Checkbox::without_text(&mut ticked)));
    tick.widget_info(|| egui::WidgetInfo::selected(egui::Role::CheckBox, true, ticked, &name));
    tick.clicked()
}

/// "Show on the Agenda ▸" of a Shopping List in a card's This Note ▸ as
/// `menu` offers it (#186, obf-1014): its three ways as radio buttons;
/// the way clicked. A click on the way it has already changes nothing.
pub fn card_on_agenda(ui: &mut Ui, t: &L10n, menu: &CardMenu) -> Option<ShoppingAction> {
    let current = menu.shopping_on_agenda?;
    agenda_menu(ui, t, current).map(|shows| ShoppingAction::OnAgenda(menu.note.clone(), shows))
}

/// "Show on the Agenda ▸" of a Shopping List or a Checklist (#219) in a
/// card's menu: its three ways as radio buttons, `current` marked; the
/// other way clicked.
pub fn agenda_menu(ui: &mut Ui, t: &L10n, current: ShoppingOnAgenda) -> Option<ShoppingOnAgenda> {
    let text = ui.visuals().text_color();
    let mut picked = None;
    let label = t.checklist_show_on_agenda();
    crate::pictograms::menu(ui, icons::ON_AGENDA, label, text, |ui| {
        for shows in ShoppingOnAgenda::ALL {
            let on = shows == current;
            let label = RichText::new(on_agenda_label(t, shows)).color(text);
            if ui.radio(on, label).clicked() && !on {
                picked = Some(shows);
            }
        }
    });
    picked
}

/// The Shopping List entry of a card's menu as `menu` offers it, making
/// the Note one: whether it was clicked.
pub fn card_menu_entry(ui: &mut Ui, t: &L10n, menu: &CardMenu) -> Option<ShoppingAction> {
    let text = ui.visuals().text_color();
    (menu.make_shopping
        && crate::alt_keys::button(ui, icons::ADD, t.make_shopping_list(), text).clicked())
    .then(|| ShoppingAction::Make(menu.note.clone()))
}
