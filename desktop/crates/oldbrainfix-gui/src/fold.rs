//! The + or − in front of a folding row (obf-1371), as the phone's
//! `fold_row.dart`: outside the row, with a click of its own, so it never
//! picks what the row picks; a row with nothing to fold gets as much room,
//! so the names stay lined up.

use egui::{Color32, Role, Ui, WidgetInfo};

/// How wide the + or − is.
pub const FOLD_WIDTH: f32 = 22.0;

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
    let (mark, name) = if open { ("−", fold) } else { ("+", unfold) };
    let response = ui
        .add_sized(
            size,
            egui::Button::new(egui::RichText::new(mark).color(colour).strong()).frame(false),
        )
        .on_hover_text(name);
    response.widget_info(|| WidgetInfo::labeled(Role::Button, true, name));
    response.clicked()
}
