//! The + or − in front of a folding row (obf-1371), as the phone's
//! `fold_row.dart`: outside the row, with a click of its own, so it never
//! picks what the row picks; a row with nothing to fold gets as much room,
//! so the names stay lined up.

use egui::{Color32, Role, Ui, WidgetInfo};

use crate::icons;

/// How wide the + or − is.
pub const FOLD_WIDTH: f32 = 22.0;
/// How big its box is drawn.
const MARK: f32 = 16.0;

/// Draws the + of a folded row or the − of an open one, `open`, named
/// `fold` or `unfold` for who cannot see it; as much room for `None`.
/// Whether it was clicked.
pub fn fold(
    ui: &mut Ui,
    open: Option<bool>,
    (fold, unfold): (&str, &str),
    colour: Color32,
) -> bool {
    let size = egui::vec2(FOLD_WIDTH, ui.spacing().interact_size.y);
    let Some(open) = open else {
        ui.allocate_exact_size(size, egui::Sense::hover());
        return false;
    };
    let (mark, name) = if open {
        (icons::FOLD_BRANCH, fold)
    } else {
        (icons::OPEN_BRANCH, unfold)
    };
    let response = ui
        .add_sized(size, egui::Button::new("").frame(false))
        .on_hover_text(name);
    let at = egui::Rect::from_center_size(response.rect.center(), egui::Vec2::splat(MARK));
    icons::paint(ui.painter(), at, mark, colour);
    response.widget_info(|| WidgetInfo::labeled(Role::Button, true, name));
    response.clicked()
}
