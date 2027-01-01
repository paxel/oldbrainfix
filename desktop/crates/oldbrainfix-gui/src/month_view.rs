//! The month calendar, a page of the sidebar as the phone's
//! `MonthScreen` is a page of its Agenda: a month's grid from the first
//! day of the week (obf-1376), today in a ring, the day picked filled and a dot under each day with a
//! Reminder or a Routine due once a week or rarer
//! ([`oldbrainfix_core::Routines::month_marks`]); the arrows beside the
//! month's name go a month back and on. The day picked lists under it in
//! the Agenda's form, which `app.rs` draws, under its heading with "+" at
//! its end. The desktop reads no calendar, so it marks no appointments.
//! The same grid picks a Routine's back-on day in Pause this Routine
//! ([`pick_grid`], obf-1378).

use std::collections::BTreeSet;

use egui::{Align2, FontId, RichText, Role, Sense, Ui, WidgetInfo};
use oldbrainfix_core::Day;

use crate::app::icon_button;
use crate::icons;
use crate::l10n::L10n;
use crate::schedule_text::{agenda_day_text, weekday_text};
use crate::theme::{self, Tones};

/// What the page asked for.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum MonthAction {
    /// The month whose first day this is.
    Show(Day),
    /// The day to list under the grid.
    Pick(Day),
    /// A new Reminder on this day, in the Routine editor.
    Add(Day),
}

/// The month the page shows and the day picked in it, with today.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Shown {
    /// The first day of the month shown.
    pub first: Day,
    pub picked: Day,
    pub today: Day,
    /// The day the grid's weeks start on, 1 for Monday to 7 for Sunday
    /// (obf-1376).
    pub week_start: u32,
}

/// A day cell's side.
const CELL: f32 = 40.0;

/// The month's long name and its year, "November 2026".
pub fn month_title(t: &L10n, first: Day) -> String {
    format!("{} {}", month_long(t, first.month), first.year)
}

/// The long name of `month`, 1 for January to 12 for December.
pub fn month_long(t: &L10n, month: u32) -> &'static str {
    match month {
        1 => t.month_long_jan(),
        2 => t.month_long_feb(),
        3 => t.month_long_mar(),
        4 => t.month_long_apr(),
        5 => t.month_long_may(),
        6 => t.month_long_jun(),
        7 => t.month_long_jul(),
        8 => t.month_long_aug(),
        9 => t.month_long_sep(),
        10 => t.month_long_oct(),
        11 => t.month_long_nov(),
        _ => t.month_long_dec(),
    }
}

/// The days of the month shown, from its first.
fn days_of(first: Day) -> i64 {
    first.days_until(Day::new(
        first.year,
        i64::from(first.month).saturating_add(1),
        1,
    ))
}

/// The month's name between the arrows to the month before and after,
/// then the grid of its days under the weekdays' short names, each week
/// from `shown.week_start`.
pub fn grid(
    ui: &mut Ui,
    t: &L10n,
    tones: Tones,
    shown: Shown,
    marked: &BTreeSet<Day>,
    actions: &mut Vec<MonthAction>,
) {
    let look = Look {
        first: shown.first,
        picked: Some(shown.picked),
        today: shown.today,
        week_start: shown.week_start,
        from: None,
    };
    days(ui, t, tones, look, marked, actions);
}

/// A month to pick a day in, as a dialog shows it (obf-1378): the day
/// picked, if any, and the first day that may be picked.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Picking {
    /// The first day of the month shown.
    pub first: Day,
    pub picked: Option<Day>,
    pub today: Day,
    /// The first day that takes a click; the days before it are dimmed.
    pub from: Day,
    /// The day the grid's weeks start on, 1 for Monday to 7 for Sunday.
    pub week_start: u32,
}

/// The month's grid as [`grid`] draws it, to pick a day in from
/// `picking.from` on, nothing marked; a click on the day picked asks for
/// it again, to take it back.
pub fn pick_grid(
    ui: &mut Ui,
    t: &L10n,
    tones: Tones,
    picking: Picking,
    actions: &mut Vec<MonthAction>,
) {
    let look = Look {
        first: picking.first,
        picked: picking.picked,
        today: picking.today,
        week_start: picking.week_start,
        from: Some(picking.from),
    };
    days(ui, t, tones, look, &BTreeSet::new(), actions);
}

/// What a grid shows: its month, the day picked and today, its weeks'
/// first day and, where days before it take no click, the first that
/// does.
#[derive(Debug, Clone, Copy)]
struct Look {
    first: Day,
    picked: Option<Day>,
    today: Day,
    week_start: u32,
    from: Option<Day>,
}

fn days(
    ui: &mut Ui,
    t: &L10n,
    tones: Tones,
    look: Look,
    marked: &BTreeSet<Day>,
    actions: &mut Vec<MonthAction>,
) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let width = CELL * 7.0 + ui.spacing().item_spacing.x * 6.0;
    let first = look.first;
    ui.allocate_ui(egui::vec2(width, CELL), |ui| {
        ui.horizontal(|ui| {
            if icon_button(ui, icons::CHEVRON_LEFT, t.month_previous(), text).clicked() {
                let before = Day::new(first.year, i64::from(first.month).saturating_sub(1), 1);
                actions.push(MonthAction::Show(before));
            }
            let title = month_title(t, first);
            let usual = 24.0 + ui.spacing().item_spacing.x;
            let before = crate::pictograms::beside(ui, t.month_previous(), usual);
            let after = crate::pictograms::beside(ui, t.month_next(), usual);
            let room = (width - before - after).max(0.0);
            ui.allocate_ui_with_layout(
                egui::vec2(room, CELL),
                egui::Layout::centered_and_justified(egui::Direction::LeftToRight),
                |ui| ui.heading(RichText::new(title).color(text)),
            );
            if icon_button(ui, icons::CHEVRON_RIGHT, t.month_next(), text).clicked() {
                let after = Day::new(first.year, i64::from(first.month).saturating_add(1), 1);
                actions.push(MonthAction::Show(after));
            }
        });
    });
    let week_start = look.week_start;
    ui.horizontal(|ui| {
        for column in 0..7_u32 {
            let weekday =
                (week_start.saturating_sub(1).saturating_add(column) % 7).saturating_add(1);
            let (rect, _) = ui.allocate_exact_size(egui::vec2(CELL, 20.0), Sense::hover());
            ui.painter().text(
                rect.center(),
                Align2::CENTER_CENTER,
                weekday_text(t, weekday),
                FontId::proportional(12.0),
                weak,
            );
        }
    });
    let lead = i64::from(first.weekday())
        .saturating_sub(i64::from(week_start))
        .rem_euclid(7);
    let length = days_of(first);
    let weeks = lead.saturating_add(length).saturating_add(6) / 7;
    for week in 0..weeks {
        ui.horizontal(|ui| {
            for column in 0..7 {
                let index = week
                    .saturating_mul(7)
                    .saturating_add(column)
                    .saturating_sub(lead);
                if index < 0 || index >= length {
                    ui.allocate_exact_size(egui::vec2(CELL, CELL), Sense::hover());
                    continue;
                }
                let day = first.add_days(index);
                if cell(ui, t, tones, look, (day, marked.contains(&day))).clicked() {
                    actions.push(MonthAction::Pick(day));
                }
            }
        });
    }
}

/// One day: its number, in a ring when it is today, filled when it is
/// picked, a dot under it when something lies on it, dimmed and without
/// a click before `look.from`. A screen reader reads its date, and that
/// something is planned.
fn cell(
    ui: &mut Ui,
    t: &L10n,
    tones: Tones,
    look: Look,
    (day, marked): (Day, bool),
) -> egui::Response {
    let open = look.from.is_none_or(|from| day >= from);
    let sense = if open { Sense::click() } else { Sense::hover() };
    let (rect, resp) = ui.allocate_exact_size(egui::vec2(CELL, CELL), sense);
    let date = agenda_day_text(t, day);
    let label = if marked {
        t.month_day_planned(&date)
    } else {
        date
    };
    let picked = look.picked == Some(day);
    resp.widget_info(|| WidgetInfo::selected(Role::Button, open, picked, &label));
    let painter = ui.painter();
    let centre = rect.center() - egui::vec2(0.0, 4.0);
    let text = if open {
        ui.visuals().text_color()
    } else {
        ui.visuals().weak_text_color()
    };
    if picked {
        painter.circle_filled(centre, 14.0, tones.accent);
    } else if open && resp.hovered() {
        painter.circle_filled(centre, 14.0, ui.visuals().widgets.hovered.bg_fill);
    }
    if day == look.today && !picked {
        painter.circle_stroke(centre, 14.0, egui::Stroke::new(2.0, tones.accent));
    }
    let colour = if picked {
        theme::on_accent(ui.visuals().dark_mode)
    } else {
        text
    };
    painter.text(
        centre,
        Align2::CENTER_CENTER,
        day.day.to_string(),
        FontId::proportional(14.0),
        colour,
    );
    if marked {
        painter.circle_filled(rect.center() + egui::vec2(0.0, 14.0), 3.0, tones.accent);
    }
    if open {
        resp.on_hover_cursor(egui::CursorIcon::PointingHand)
    } else {
        resp
    }
}

/// The heading of the day picked, its weekday and date, with "+" at its
/// end for a new Reminder on it.
pub fn day_heading(ui: &mut Ui, t: &L10n, day: Day, actions: &mut Vec<MonthAction>) {
    let text = ui.visuals().text_color();
    ui.horizontal(|ui| {
        ui.label(RichText::new(agenda_day_text(t, day)).strong().size(16.0));
        if icon_button(ui, icons::ADD, t.new_routine_tooltip(), text).clicked() {
            actions.push(MonthAction::Add(day));
        }
    });
}
