//! Frogs on the desktop's screen (#101, ADR 0027): the Agenda's "Eat a
//! frog" section under today's Occurrences, and the Frog view its heading
//! opens, as the phone's `frogs_screen.dart` draws them. A Frog's row has
//! the box to check it off, its Note's text, struck through when Done,
//! and its Area's colour and icon; a click opens its Note, a right-click
//! offers Delete to who may manage it.

use egui::{Id, RichText, Role, Sense, Ui, WidgetInfo};
use oldbrainfix_core::{Area, Day, Frog, Frogs, Note, Store, WallClock};

use crate::app::{agenda_card, area_colour, check, list_scroll, row_title};
use crate::icons;
use crate::l10n::L10n;
use crate::schedule_text::day_text;
use crate::theme::{self, Tones};

/// The frog that marks Frogs: there is none among the Material icons,
/// and egui's emoji font has it.
pub const FROG: &str = "\u{1F438}";

/// A Frog as it shows: with its Note, the Area that Note is filed in,
/// whether this Device may check it off and manage it (ADR 0013), and
/// the day it was Done on the wall clock.
#[derive(Debug, Clone)]
pub struct FrogShown {
    pub frog: Frog,
    pub note: Note,
    pub area: Option<Area>,
    pub may_check: bool,
    pub manages: bool,
    pub done_on: Option<Day>,
}

/// The Frog a Note's badge shows (#259), with whether it was eaten today
/// rather than yesterday, and whether this Device may check it off and
/// manage it (ADR 0013).
#[derive(Debug, Clone)]
pub struct NoteFrog {
    pub frog: Frog,
    pub eaten_today: bool,
    pub may_check: bool,
    pub manages: bool,
}

/// The Frog the Note `note_id` shows as its badge (#259), as the phone's
/// `badgeFrog`: its open one, else the one eaten last when that was today
/// or yesterday on `wall`; none otherwise. One in the trash shows none.
pub fn note_frog(
    store: &Store,
    note_id: &str,
    wall: &WallClock,
) -> oldbrainfix_core::Result<Option<NoteFrog>> {
    let today = Day::today(store.now(), wall);
    let mut shown: Option<(Frog, Day)> = None;
    for frog in Frogs::new(store).of_note(note_id)? {
        let Some(done) = frog.done else {
            shown = Some((frog, today));
            break;
        };
        let day = Day::of(wall(done));
        // Eaten today or yesterday.
        if day.days_until(today) > 1 {
            continue;
        }
        if shown
            .as_ref()
            .is_none_or(|(last, _)| last.done.is_some_and(|at| done > at))
        {
            shown = Some((frog, day));
        }
    }
    let Some((frog, day)) = shown else {
        return Ok(None);
    };
    Ok(Some(NoteFrog {
        may_check: store.may_check_off(&frog.id)?,
        manages: store.may_manage(store.area_of(&frog.id)?.as_deref())?,
        eaten_today: frog.is_done() && day == today,
        frog,
    }))
}

/// What the user asked of a Frog or the Frog view.
#[derive(Debug, Clone, PartialEq)]
pub enum FrogAction {
    /// Checks the Frog off, or unchecks it.
    Toggle(String),
    /// "Another one": swaps the Frog offered today for the next.
    Another(String),
    /// Opens the Note with this id.
    OpenNote(String),
    /// Moves the Frog to the trash, without asking; Ctrl+Z brings it
    /// back (#268).
    Delete(String),
    /// Opens the Frog view.
    OpenView,
    /// Keeps whether the Frog view's "Done" section is open.
    DoneOpen(bool),
}

/// The frog, `size` high, in `colour`.
pub fn frog_mark(ui: &mut Ui, size: f32, colour: egui::Color32) {
    ui.label(RichText::new(FROG).size(size).color(colour));
}

/// The heading of the "Eat a frog" section, with the frog; a click opens
/// the Frog view.
pub fn heading(ui: &mut Ui, t: &L10n, actions: &mut Vec<FrogAction>) {
    let text = ui.visuals().text_color();
    let label = t.eat_a_frog();
    let line = ui.horizontal(|ui| {
        ui.style_mut().interaction.selectable_labels = false;
        frog_mark(ui, 18.0, text);
        ui.label(RichText::new(label).strong().size(16.0));
        icons::show(ui, icons::NEXT, 20.0, text);
    });
    let open = ui
        .interact(
            line.response.rect,
            Id::unique("frogs heading"),
            Sense::click(),
        )
        .on_hover_cursor(egui::CursorIcon::PointingHand);
    open.widget_info(|| WidgetInfo::labeled(Role::Button, true, label));
    // A row, no button to mark (obf-1143).
    if open.clicked() {
        crate::design::no_tap_mark(ui.ctx());
        actions.push(FrogAction::OpenView);
    }
}

/// One Frog as an embossed row: the box to check it off, disabled when
/// this Device may not, its Note's text, struck through when Done, and
/// its Area's colour and icon. Under the text `subtitle` and, with
/// `another`, "Another one" (the control goes below its text). A click
/// on the text opens its Note; a right-click offers Delete to a Manager.
pub fn frog_row(
    ui: &mut Ui,
    t: &L10n,
    tones: Tones,
    shown: &FrogShown,
    (another, subtitle): (bool, Option<&str>),
    actions: &mut Vec<FrogAction>,
) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let frog = &shown.frog;
    // As clicked while its save waits (#338).
    let done = crate::tick_saves::done(
        ui.ctx(),
        &crate::tick_saves::frog_key(&frog.id),
        frog.is_done(),
    );
    let colour = shown
        .area
        .as_ref()
        .and_then(|a| area_colour(a.colour.as_deref(), ui.visuals().dark_mode));
    let title = row_title(t, Some(&shown.note));
    agenda_card(ui, tones, colour, |ui| {
        ui.horizontal(|ui| {
            let label = format!("{}: {title}", t.mark_done());
            let toggled = ui
                .add_enabled_ui(shown.may_check, |ui| check(ui, tones, done, &label))
                .inner;
            if toggled.clicked() {
                actions.push(FrogAction::Toggle(frog.id.clone()));
            }
            ui.add_space(4.0);
            let width = (ui.available_width() - 32.0).max(40.0);
            let body = ui.vertical(|ui| {
                ui.set_max_width(width);
                let mut line = RichText::new(&title)
                    .size(theme::content(ui, 16.0))
                    .color(text);
                if done {
                    line = line.strikethrough();
                }
                ui.add(egui::Label::new(line).truncate());
                if let Some(subtitle) = subtitle {
                    ui.label(RichText::new(subtitle).small().color(weak));
                }
            });
            let open = ui
                .interact(
                    body.response.rect,
                    Id::unique(("frog", &frog.id)),
                    Sense::click(),
                )
                .on_hover_cursor(egui::CursorIcon::PointingHand);
            open.widget_info(|| WidgetInfo::labeled(Role::Button, true, &title));
            // A row, no button to mark (obf-1143).
            if open.clicked() {
                crate::design::no_tap_mark(ui.ctx());
                actions.push(FrogAction::OpenNote(shown.note.id.clone()));
            }
            if shown.manages {
                open.context_menu(|ui| {
                    if ui
                        .button(RichText::new(t.move_to_trash()).color(text))
                        .clicked()
                    {
                        actions.push(FrogAction::Delete(frog.id.clone()));
                        // Also a pick by keyboard or screen reader.
                        ui.close();
                    }
                });
            }
            ui.with_layout(egui::Layout::right_to_left(egui::Align::Center), |ui| {
                if let Some(icon) = shown
                    .area
                    .as_ref()
                    .and_then(|a| icons::area_icon(a.icon.as_deref()))
                {
                    icons::show(ui, icon, 20.0, colour.unwrap_or(weak));
                }
            });
        });
        if another
            && ui
                .button(RichText::new(t.another_frog()).color(text))
                .clicked()
        {
            actions.push(FrogAction::Another(frog.id.clone()));
        }
    });
}

/// The Frog view: the open Frogs, oldest first, each with a box to check
/// it off; below, a folded "Done" section, closed until opened, with
/// those checked off, most recently first, each with the day it was
/// Done, whose box unchecks it. Whether it is open is a setting of this
/// Device.
pub fn frogs_page(
    ui: &mut Ui,
    t: &L10n,
    tones: Tones,
    (open, done, done_open): (&[FrogShown], &[FrogShown], bool),
    actions: &mut Vec<FrogAction>,
) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    ui.horizontal(|ui| {
        frog_mark(ui, 22.0, text);
        ui.heading(RichText::new(t.frogs_title()).color(text));
    });
    ui.add_space(8.0);
    list_scroll(ui, "frogs", |ui| {
        ui.spacing_mut().item_spacing.y = 12.0;
        ui.add_space(4.0);
        if open.is_empty() {
            ui.label(RichText::new(t.frogs_empty_desk()).color(weak));
        }
        for shown in open {
            frog_row(ui, t, tones, shown, (false, None), actions);
        }
        if done.is_empty() {
            return;
        }
        let fold = egui::CollapsingHeader::new(RichText::new(t.frogs_done()).color(text))
            .id_salt("frogs done")
            .open(Some(done_open))
            .show(ui, |ui| {
                ui.spacing_mut().item_spacing.y = 12.0;
                for shown in done {
                    let on = shown.done_on.map(|day| t.frog_done_on(&day_text(t, day)));
                    frog_row(ui, t, tones, shown, (false, on.as_deref()), actions);
                }
            });
        if fold.header_response.clicked() {
            actions.push(FrogAction::DoneOpen(!done_open));
        }
    });
}
