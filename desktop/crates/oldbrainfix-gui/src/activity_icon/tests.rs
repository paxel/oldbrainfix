use std::f32::consts::{PI, TAU};

use egui::pos2;

use super::*;

#[test]
fn it_turns_once_in_a_turn_and_on() {
    assert_eq!(angle(0.0), 0.0);
    assert!((angle(TURN / 2.0) - PI).abs() < 1e-5);
    assert!(angle(TURN).abs() < 1e-5);
    assert!((angle(TURN * 1.25) - TAU / 4.0).abs() < 1e-5);
    assert!(angle(TURN * 0.99) < TAU);
}

#[test]
fn its_ring_lies_inside_its_width_open_on_one_side() {
    let center = pos2(50.0, 20.0);
    let points = ring(center, 1.0);
    for point in &points {
        assert!((point.distance(center) - (RING - THICK) / 2.0).abs() < 1e-3);
    }
    let (first, last) = (points[0], points[PIECES]);
    // A quarter left open between its ends.
    assert!(first.distance(last) > RING / 4.0, "{first:?} {last:?}");
}

#[test]
fn it_asks_for_the_next_frame_at_its_pace_not_at_once() {
    let ctx = egui::Context::default();
    let frame = || {
        let mut output = ctx.run_ui(egui::RawInput::default(), |ui| {
            show(ui, Color32::RED, "Syncing…");
        });
        // Nothing paints here: the font atlas is dropped on purpose.
        output.textures_delta.clear();
        output
    };
    // egui's first pass always asks for another, and since 0.37 its
    // second too: it hands the window its theme (`SetTheme`) once. The
    // third is the icon's own.
    frame();
    frame();
    let output = frame();
    // egui waits the delay after drawing the frame, so the icon takes the
    // frame's own predicted time off what it asks for (egui did so itself
    // before 0.37).
    let drawing = Duration::from_secs_f32(1.0 / 60.0);
    let delay = output.viewport_output[&egui::ViewportId::ROOT].repaint_delay + drawing;
    assert!(
        delay + Duration::from_millis(1) >= FRAME,
        "asked again after {delay:?}"
    );
    assert!(
        delay <= FRAME + Duration::from_millis(1),
        "asked again after {delay:?}"
    );
}
