//! The Dashboard on the desktop's screen (obf-1276): the sidebar's first
//! page and the window's start, a button for every place of the app with
//! a count where one says what waits, as the phone's
//! `dashboard_screen.dart` draws them. The counts are read on a thread
//! of their own while it shows ([`read_counts`]); until they are in, the
//! buttons show none. On top the Quick section (obf-1277): Text, the
//! quick note; File, files picked into it; Editor, the Note dialog on an
//! empty Note; Reminder, the editor of a new Reminder. The phone's Voice,
//! Photo, Gallery and Paste have no way of their own on the desktop: a
//! recording and a paste go onto a Note in its dialog, a picture comes
//! from a file, and there is no camera. The navigation buttons go under
//! the Favourites, under the heading "Go to" (obf-1299).

use egui::{Color32, FontId, Rect, RichText, Role, Sense, Ui, WidgetInfo};
use oldbrainfix_core::account_notes::AccountNotes;
use oldbrainfix_core::note_kinds::NoteKind;
use oldbrainfix_core::notes::Notes;
use oldbrainfix_core::vcards::PersonCards;
use oldbrainfix_core::{Routines, Store, WallClock};

use crate::icons;
use crate::l10n::L10n;
use crate::pictograms;

/// The counts on the Dashboard's buttons, as the phone's
/// `DashboardCounts`.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct DashboardCounts {
    /// Today's Occurrences of Routines and Reminders neither Done nor
    /// skipped, as the Agenda lists them.
    pub due_today: usize,
    /// The Notes that are Unsorted.
    pub unsorted: usize,
    /// The Persons.
    pub people: usize,
    /// The Accounts.
    pub accounts: usize,
    /// The Notes in the lists of each of [`KINDS`] (obf-1299), as many as
    /// its search lists, in that order.
    pub kinds: [usize; 4],
}

/// The Kinds with a button on the Dashboard (obf-1299), in its order.
pub const KINDS: [NoteKind; 4] = [
    NoteKind::Login,
    NoteKind::Tally,
    NoteKind::ShoppingList,
    NoteKind::Checklist,
];

/// The Dashboard's counts of `store`, with days as `wall` shows them.
pub fn read_counts(store: &Store, wall: &WallClock) -> oldbrainfix_core::Result<DashboardCounts> {
    let today = Routines::new(store).agenda(wall)?.today_rows;
    let due_today = today
        .iter()
        .filter(|row| row.done().is_none() && row.routine.skipped_at(&row.occurrence).is_none())
        .count();
    Ok(DashboardCounts {
        due_today,
        unsorted: Notes::new(store).unsorted_count()?,
        // As many as the People page lists (obf-1280).
        people: PersonCards::new(store).persons()?.len(),
        accounts: AccountNotes::new(store).accounts()?.len(),
        kinds: kind_counts(store)?,
    })
}

/// How many Notes in the lists are of each of [`KINDS`]: the Notes their
/// Kind filter finds, read in one pass.
fn kind_counts(store: &Store) -> oldbrainfix_core::Result<[usize; 4]> {
    let mut counts = [0usize; 4];
    for note in Notes::new(store).all()? {
        let kind = NoteKind::of_note(store, &note)?;
        if let Some(n) = KINDS
            .iter()
            .zip(counts.iter_mut())
            .find_map(|(k, n)| (*k == kind).then_some(n))
        {
            *n = n.saturating_add(1);
        }
    }
    Ok(counts)
}

/// What a click on the Dashboard asks for.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum DashboardAsked {
    Agenda,
    Areas,
    People,
    Finances,
    /// One of [`KINDS`]: the search of All Notes with its Kind filter
    /// typed in (obf-1299).
    Kind(NoteKind),
    Grooming,
    Imports,
    Settings,
    Ask,
    Profile,
    /// The Quick section's Text: the quick note (obf-1277).
    Text,
    /// The Quick section's File: files picked into the quick note.
    File,
    /// The Quick section's Editor: the Note dialog on an empty Note.
    Editor,
    /// The Quick section's Reminder: the editor of a new Reminder.
    Reminder,
}

/// The space between the Dashboard's buttons.
const GAP: f32 = 12.0;

/// How many columns of equal width the Dashboard's buttons take, two and
/// more as the page grows, and how wide each is.
fn columns(ui: &Ui) -> (usize, f32) {
    let width = ui.available_width();
    let columns = ((width / 200.0).floor() as usize).clamp(2, 4);
    (
        columns,
        (width - GAP * (columns as f32 - 1.0)) / columns as f32,
    )
}

/// The Dashboard's top: its heading, then the Quick section (obf-1277)
/// in columns of equal width. The Favourites go under it, then
/// [`go_to`] (obf-1299).
pub fn page(ui: &mut Ui, t: &L10n, asked: &mut Vec<DashboardAsked>) {
    let text = ui.visuals().text_color();
    ui.horizontal(|ui| {
        icons::show(ui, icons::DASHBOARD, 22.0, text);
        ui.heading(RichText::new(t.dashboard_title()).color(text));
    });
    ui.add_space(8.0);
    ui.label(RichText::new(t.dashboard_quick()).strong().color(text));
    ui.add_space(8.0);
    let (columns, button_width) = columns(ui);
    let quick = [
        (DashboardAsked::Text, icons::NEW_NOTE, t.text()),
        (DashboardAsked::File, icons::ATTACH_FILE, t.file()),
        (DashboardAsked::Editor, icons::EDIT, t.capture_fan_editor()),
        (DashboardAsked::Reminder, icons::ADD_ALARM, t.reminder()),
    ];
    let all = ui.vertical(|ui| {
        ui.spacing_mut().item_spacing.y = GAP;
        for row in quick.chunks(columns) {
            ui.horizontal(|ui| {
                ui.spacing_mut().item_spacing.x = GAP;
                for (what, icon, label) in row {
                    if quick_button(ui, *icon, label, button_width).clicked() {
                        asked.push(*what);
                    }
                }
            });
        }
    });
    crate::spotlight::anchor(ui, "dashboard-quick", all.response.rect);
}

/// The Dashboard's navigation buttons under the heading "Go to", under
/// the Favourites (obf-1299), in the Quick section's columns; `ai_on`
/// shows Ask.
pub fn go_to(
    ui: &mut Ui,
    t: &L10n,
    counts: Option<&DashboardCounts>,
    ai_on: bool,
    asked: &mut Vec<DashboardAsked>,
) {
    let text = ui.visuals().text_color();
    ui.label(RichText::new(t.dashboard_navigation()).strong().color(text));
    ui.add_space(8.0);
    let count = |n: Option<usize>, said: &dyn Fn(i64) -> String| match n {
        Some(n) if n > 0 => Some(said(n as i64)),
        _ => None,
    };
    let mut buttons = vec![
        (
            DashboardAsked::Agenda,
            icons::AGENDA,
            t.agenda_title().to_string(),
            count(counts.map(|c| c.due_today), &|n| t.dashboard_due_today(n)),
        ),
        (
            DashboardAsked::Areas,
            icons::NO_AREA_ICON,
            t.areas_title().to_string(),
            count(counts.map(|c| c.unsorted), &|n| t.dashboard_unsorted(n)),
        ),
        (
            DashboardAsked::People,
            icons::PEOPLE,
            t.dashboard_people().to_string(),
            count(counts.map(|c| c.people), &|n| t.dashboard_persons(n)),
        ),
        (
            DashboardAsked::Finances,
            icons::FINANCES,
            t.dashboard_finances().to_string(),
            count(counts.map(|c| c.accounts), &|n| t.dashboard_accounts(n)),
        ),
    ];
    for (at, kind) in KINDS.into_iter().enumerate() {
        let (icon, label, said): (char, &str, &dyn Fn(i64) -> String) = match kind {
            NoteKind::Login => (icons::LOGIN, t.dashboard_logins(), &|n| {
                t.dashboard_login_count(n)
            }),
            NoteKind::Tally => (icons::TALLY, t.dashboard_tallies(), &|n| {
                t.dashboard_tally_count(n)
            }),
            NoteKind::ShoppingList => (icons::SHOPPING_CART, t.dashboard_shopping_lists(), &|n| {
                t.dashboard_shopping_list_count(n)
            }),
            _ => (icons::CHECKLIST, t.dashboard_checklists(), &|n| {
                t.dashboard_checklist_count(n)
            }),
        };
        let n = counts.and_then(|c| c.kinds.get(at).copied());
        buttons.push((
            DashboardAsked::Kind(kind),
            icon,
            label.to_string(),
            count(n, said),
        ));
    }
    buttons.extend([
        (
            DashboardAsked::Grooming,
            icons::GROOMING,
            t.desk_grooming_title().to_string(),
            None,
        ),
        (
            DashboardAsked::Imports,
            icons::DOWNLOAD,
            t.dashboard_imports().to_string(),
            None,
        ),
        (
            DashboardAsked::Settings,
            icons::SETTINGS,
            t.settings_title().to_string(),
            None,
        ),
    ]);
    // While the AI is switched on (#334).
    if ai_on {
        buttons.push((
            DashboardAsked::Ask,
            icons::QUESTION_ANSWER,
            t.phone_ask_title().to_string(),
            None,
        ));
    }
    buttons.push((
        DashboardAsked::Profile,
        icons::PERSON_OUTLINE,
        t.profile_title().to_string(),
        None,
    ));
    let (columns, button_width) = columns(ui);
    let all = ui.vertical(|ui| {
        ui.spacing_mut().item_spacing.y = GAP;
        for row in buttons.chunks(columns) {
            ui.horizontal(|ui| {
                ui.spacing_mut().item_spacing.x = GAP;
                for (what, icon, label, count) in row {
                    let clicked = button(ui, *icon, label, count.as_deref(), button_width);
                    // The tip on the first Kind stands for all four.
                    if *what == DashboardAsked::Kind(NoteKind::Login) {
                        crate::spotlight::anchor(ui, "dashboard-kinds", clicked.rect);
                    }
                    if clicked.clicked() {
                        asked.push(*what);
                    }
                }
            });
        }
    });
    crate::spotlight::anchor(ui, "dashboard-buttons", all.response.rect);
}

/// Names the button `resp` of `label`, painted in `words` at `size` in
/// `colour`, and underlines its Alt letter while it shows (obf-1303).
fn underline(
    ui: &Ui,
    resp: &egui::Response,
    label: &str,
    (words, size, colour): (Rect, f32, Color32),
) {
    if let Some(letter) = crate::alt_keys::name(ui, resp, label) {
        let galley =
            ui.painter()
                .layout_no_wrap(label.to_string(), FontId::proportional(size), colour);
        crate::alt_keys::underline(ui, (words.min, &galley), letter, colour);
    }
}

/// A button of the Quick section (obf-1277): the outlined kind's frame
/// (UI laws, Buttons), its icon before its words, both in the accent.
fn quick_button(ui: &mut Ui, icon: char, label: &str, width: f32) -> egui::Response {
    if pictograms::on(ui.ctx()) {
        return pictograms::tile(ui, icon, (label, label), width);
    }
    let (rect, resp) = ui.allocate_exact_size(egui::vec2(width, 48.0), Sense::click());
    let enabled = ui.is_enabled();
    resp.widget_info(|| WidgetInfo::labeled(Role::Button, enabled, label));
    if ui.is_rect_visible(rect) {
        let look = *ui.style().visuals.widgets.state(resp.widget_state());
        let frame = rect.expand(look.expansion);
        ui.painter().rect(
            frame,
            8.0,
            look.weak_bg_fill,
            look.bg_stroke,
            egui::StrokeKind::Inside,
        );
        let accent = ui.visuals().hyperlink_color;
        let left = rect.left() + 16.0;
        let glyph = Rect::from_min_size(
            egui::pos2(left, rect.center().y - 10.0),
            egui::vec2(20.0, 20.0),
        );
        icons::paint(ui.painter(), glyph, icon, accent);
        let painter = ui.painter().with_clip_rect(rect.shrink(4.0));
        let words = painter.text(
            egui::pos2(left + 28.0, rect.center().y),
            egui::Align2::LEFT_CENTER,
            label,
            FontId::proportional(15.0),
            accent,
        );
        underline(ui, &resp, label, (words, 15.0, accent));
    }
    resp.on_hover_cursor(egui::CursorIcon::PointingHand)
}

/// A navigation button: the outlined kind's frame (UI laws, Buttons),
/// its icon over its words in the accent and its count under them; a
/// screen reader reads them as one.
fn button(ui: &mut Ui, icon: char, label: &str, count: Option<&str>, width: f32) -> egui::Response {
    let said = match count {
        Some(count) => format!("{label}, {count}"),
        None => label.to_string(),
    };
    if pictograms::on(ui.ctx()) {
        return pictograms::tile(ui, icon, (&said, &said), width);
    }
    let (rect, resp) = ui.allocate_exact_size(egui::vec2(width, 88.0), Sense::click());
    let enabled = ui.is_enabled();
    resp.widget_info(|| WidgetInfo::labeled(Role::Button, enabled, &said));
    if ui.is_rect_visible(rect) {
        // The frame egui's button paints, for this state.
        let look = *ui.style().visuals.widgets.state(resp.widget_state());
        let frame = rect.expand(look.expansion);
        ui.painter().rect(
            frame,
            16.0,
            look.weak_bg_fill,
            look.bg_stroke,
            egui::StrokeKind::Inside,
        );
        let accent = ui.visuals().hyperlink_color;
        let weak = ui.visuals().weak_text_color();
        let left = rect.left() + 16.0;
        let glyph =
            Rect::from_min_size(egui::pos2(left, rect.top() + 12.0), egui::vec2(24.0, 24.0));
        icons::paint(ui.painter(), glyph, icon, accent);
        let painter = ui.painter().with_clip_rect(rect.shrink(4.0));
        let words = painter.text(
            egui::pos2(left, rect.top() + 44.0),
            egui::Align2::LEFT_TOP,
            label,
            FontId::proportional(16.0),
            accent,
        );
        underline(ui, &resp, label, (words, 16.0, accent));
        if let Some(count) = count {
            painter.text(
                egui::pos2(left, rect.top() + 64.0),
                egui::Align2::LEFT_TOP,
                count,
                FontId::proportional(13.0),
                weak,
            );
        }
    }
    resp.on_hover_cursor(egui::CursorIcon::PointingHand)
}
