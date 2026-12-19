//! The root windows carry the app's icon, so the Windows taskbar shows
//! it (obf-1340).

#[test]
fn every_root_window_carries_the_apps_icon() {
    let icon = oldbrainfix_gui::window_icon().expect("the icon decodes");
    assert_eq!((icon.width, icon.height), (256, 256));
    assert_eq!(icon.rgba.len(), 256 * 256 * 4);
    let viewport = oldbrainfix_gui::with_window_icon(egui::ViewportBuilder::default());
    assert_eq!(viewport.icon.as_deref(), Some(&*icon));
}
