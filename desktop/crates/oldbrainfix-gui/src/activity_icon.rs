//! The activity icon at the right end of the menu bar while a job runs
//! (obf-1326), in place of the sync line (#225): a small ring in the
//! accent, open on one side, slowly turning, the same for every job. It
//! takes no more height than the menus beside it, so the bar keeps its
//! height. The desktop reads no "remove animations" setting yet, so it
//! always turns, as the question marks do. A screen reader finds it by
//! the job's name, "Syncing…" for a sync. A click on it opens the page
//! Running (obf-1078).

use std::f32::consts::TAU;
use std::time::Duration;

use egui::{Color32, CursorIcon, Pos2, Response, Role, Sense, Shape, Stroke, Ui, WidgetInfo, vec2};

/// How wide the icon takes its clicks, in points; as high as the menus.
pub const SIDE: f32 = 22.0;

/// The ring's width across, in points.
pub const RING: f32 = 14.0;

/// How thick the ring is drawn, in points.
const THICK: f32 = 2.0;

/// How much of a turn the ring covers; the rest stays open, so it is
/// seen to turn.
const COVERS: f32 = 0.75;

/// How many straight pieces draw the ring.
const PIECES: usize = 24;

/// How long the ring takes for one turn, in seconds.
pub const TURN: f64 = 2.0;

/// How long the icon waits before its next frame: about 30 a second,
/// smooth enough for the ring, and a sync that runs for long keeps the
/// window from drawing as fast as it can (#292).
pub const FRAME: Duration = Duration::from_millis(33);

/// How long the icon shows for one sync at most: a sync that hangs past
/// it keeps running, the icon goes (#292).
pub const LIMIT: Duration = Duration::from_secs(120);

/// Where the ring's open end starts at `time` seconds, as an angle from
/// 0 to one turn, clockwise on the screen.
pub fn angle(time: f64) -> f32 {
    ((time / TURN).rem_euclid(1.0) as f32) * TAU
}

/// The points of the ring around `center` starting at `start`.
fn ring(center: Pos2, start: f32) -> Vec<Pos2> {
    let radius = (RING - THICK) / 2.0;
    (0..=PIECES)
        .map(|i| {
            let at = start + COVERS * TAU * i as f32 / PIECES as f32;
            center + radius * vec2(at.cos(), at.sin())
        })
        .collect()
}

/// Draws the icon as the next item of `ui`, named `label` for screen
/// readers, and keeps the window drawing at [`FRAME`]'s pace while it
/// shows; its response says when it was clicked.
pub fn show(ui: &mut Ui, accent: Color32, label: &str) -> Response {
    let size = vec2(SIDE, ui.spacing().interact_size.y.max(RING));
    // Clicked, not a stop for Tab, which View ▸ Running stands in for: the
    // icon comes and goes with the jobs.
    let (rect, response) = ui.allocate_exact_size(size, Sense::CLICK);
    response.widget_info(|| WidgetInfo::labeled(Role::ProgressIndicator, true, label));
    if ui.is_rect_visible(rect) {
        let start = angle(ui.input(|i| i.time));
        let points = ring(rect.center(), start);
        ui.painter()
            .add(Shape::line(points, Stroke::new(THICK, accent)));
    }
    // The frame's own drawing taken off, as egui did itself before 0.37,
    // so the frames still come FRAME apart.
    let drawing = Duration::try_from_secs_f32(ui.input(|i| i.predicted_dt)).unwrap_or_default();
    ui.ctx()
        .request_repaint_after(FRAME.saturating_sub(drawing));
    response.on_hover_cursor(CursorIcon::PointingHand)
}

#[cfg(test)]
mod tests;
