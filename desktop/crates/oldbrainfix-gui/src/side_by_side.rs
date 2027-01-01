//! Two versions beside each other (obf-1421), as the phone's
//! `SideBySideScreen`: always whole, the same line of both on one height,
//! what changed on red and green with its words marked. Here a button
//! switches to it in place.

use egui::text::{LayoutJob, TextFormat};
use egui::{Color32, Id, RichText, Ui};

use crate::l10n::L10n;
use crate::text_diff::{Word, paired};

/// One comparison: what stands left and right, and what each is called.
pub struct Part<'a> {
    /// What is compared, as "Colour"; none where the titles say enough.
    pub label: Option<&'a str>,
    pub titles: (&'a str, &'a str),
    /// `None` where that side has nothing, as before a new value.
    pub left: Option<&'a str>,
    pub right: Option<&'a str>,
}

/// The button that puts what `id` names beside each other and back.
/// Whether it is now.
pub fn toggle(ui: &mut Ui, t: &L10n, id: Id) -> bool {
    let mut on = ui.data(|d| d.get_temp::<bool>(id)).unwrap_or(false);
    let words = match on {
        true => t.side_by_side_off(),
        false => t.side_by_side(),
    };
    let colour = ui.visuals().text_color();
    let button = crate::alt_keys::button(ui, crate::icons::DIFFERENCE, words, colour);
    crate::spotlight::anchor(ui, "side-by-side", button.rect);
    if button.clicked() {
        on = !on;
        ui.data_mut(|d| d.insert_temp(id, on));
    }
    on
}

/// `parts` under each other, each with its two sides wrapped in halves of
/// the room there is.
pub fn show(ui: &mut Ui, parts: &[Part]) {
    let weak = ui.visuals().weak_text_color();
    let text = ui.visuals().text_color();
    for part in parts {
        if let Some(label) = part.label {
            ui.label(RichText::new(label).small().color(weak));
        }
        halves(
            ui,
            |ui| {
                ui.label(RichText::new(part.titles.0).strong().color(text));
            },
            |ui| {
                ui.label(RichText::new(part.titles.1).strong().color(text));
            },
        );
        ui.scope(|ui| {
            ui.spacing_mut().item_spacing.y = 0.0;
            for pair in paired(part.left, part.right) {
                let (red, green) = (ui.visuals().error_fg_color, ui.visuals().hyperlink_color);
                let tint = |colour| (!pair.same).then_some(colour);
                halves(
                    ui,
                    |ui| side(ui, "− ", pair.left.as_deref(), tint(red)),
                    |ui| side(ui, "+ ", pair.right.as_deref(), tint(green)),
                );
            }
        });
    }
}

fn halves(ui: &mut Ui, left: impl FnOnce(&mut Ui), right: impl FnOnce(&mut Ui)) {
    ui.columns_const(|[a, b]| {
        left(a);
        right(b);
    });
}

/// One side of a line: its words on `tint` behind `sign`, or weak and
/// without one where both sides say the same.
fn side(ui: &mut Ui, sign: &str, words: Option<&[Word]>, tint: Option<Color32>) {
    let Some(words) = words else { return };
    let font = egui::TextStyle::Monospace.resolve(ui.style());
    let format = |strength: f32| TextFormat {
        font_id: font.clone(),
        color: match tint {
            Some(_) => ui.visuals().text_color(),
            None => ui.visuals().weak_text_color(),
        },
        background: tint.map_or(Color32::TRANSPARENT, |c| c.gamma_multiply(strength)),
        ..Default::default()
    };
    let mut job = LayoutJob::default();
    let sign = if tint.is_some() { sign } else { "  " };
    job.append(sign, 0.0, format(0.12));
    for (word, changed) in words {
        job.append(word, 0.0, format(if *changed { 0.35 } else { 0.12 }));
    }
    ui.add(egui::Label::new(job).wrap());
}
