// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use super::*;

/// The pixel at `x`, `y` of a square ARGB icon `size` wide.
fn at(icon: &[u8], size: usize, x: usize, y: usize) -> &[u8] {
    &icon[(y * size + x) * 4..(y * size + x) * 4 + 4]
}

#[test]
fn closing_the_window_hides_it_into_a_tray_in_its_event_loop() {
    // Windows and macOS: the event loop goes on, the window hidden.
    assert_eq!(on_close(true, true, false), OnClose::Hide);
    // Linux: the window closes, ksni's thread keeps the tray.
    assert_eq!(on_close(true, false, false), OnClose::Close);
    // Without a tray nothing is left to come back to, and Quit ends
    // the app with a tray too.
    for in_event_loop in [true, false] {
        assert_eq!(on_close(false, in_event_loop, false), OnClose::Quit);
        assert_eq!(on_close(true, in_event_loop, true), OnClose::Quit);
        assert_eq!(on_close(false, in_event_loop, true), OnClose::Quit);
    }
    assert_eq!(IN_EVENT_LOOP, cfg!(any(windows, target_os = "macos")));
}

#[test]
fn alone_the_window_closes_into_the_tray_at_once() {
    let mut closing = Closing::default();
    assert!(closing.close(false));
    assert!(!closing.holding());
    assert!(!closing.frame(false));
}

#[test]
fn with_another_window_open_the_close_waits_until_it_was_alone_for_two_frames() {
    // A Note window open (obf-1251): held back, the window asks again
    // only once two frames in a row saw no other window.
    let mut closing = Closing::default();
    assert!(!closing.close(true));
    assert!(closing.holding());
    assert!(!closing.frame(true));
    assert!(!closing.frame(false));
    assert!(!closing.frame(true));
    assert!(!closing.frame(false));
    assert!(closing.frame(false));
    // Asked again, alone, it closes, the others still undrawn.
    assert!(closing.close(false));
    assert!(closing.holding());
    assert!(!closing.frame(false));
    assert!(!closing.frame(false));
    assert!(closing.close(true));
}

#[test]
fn a_window_that_does_not_go_holds_the_close_back_only_so_long() {
    let mut closing = Closing::default();
    assert!(!closing.close(true));
    for _ in 1..MOST_HELD_FRAMES {
        assert!(!closing.frame(true));
    }
    assert!(closing.frame(true));
    // Asked again, it closes even with the other still open.
    assert!(closing.close(true));
    assert!(closing.holding());
}

#[test]
fn the_tray_menu_entries_ask_for_open_capture_and_quit() {
    assert_eq!(command_of("open"), Some(Command::Open));
    assert_eq!(command_of("capture"), Some(Command::Capture));
    assert_eq!(command_of("quit"), Some(Command::Quit));
    assert_eq!(command_of("about"), None);
}

/// On Linux a click on the icon opens the window, and each menu entry
/// sends its command and wakes the window's thread (obf-1414).
#[cfg(target_os = "linux")]
#[test]
fn a_click_on_the_linux_tray_opens_and_each_menu_entry_sends_its_command() {
    use ksni::Tray as _;
    use std::sync::Arc;
    use std::sync::atomic::{AtomicUsize, Ordering};

    let (commands, sent) = std::sync::mpsc::channel();
    let woken = Arc::new(AtomicUsize::new(0));
    let count = Arc::clone(&woken);
    let mut item = Item {
        labels: Labels {
            title: "Old Brain Fix".into(),
            open: "Open".into(),
            capture: "Capture".into(),
            quit: "Quit".into(),
        },
        commands,
        wake: Box::new(move || {
            count.fetch_add(1, Ordering::SeqCst);
        }),
    };

    item.activate(0, 0, None);
    let mut labels = Vec::new();
    for entry in item.menu() {
        if let ksni::MenuItem::Standard(entry) = entry {
            labels.push(entry.label.clone());
            (entry.activate)(&mut item, None);
        }
    }

    assert_eq!(labels, ["Open", "Capture", "Quit"]);
    assert_eq!(
        sent.try_iter().collect::<Vec<_>>(),
        [
            Command::Open,
            Command::Open,
            Command::Capture,
            Command::Quit
        ]
    );
    assert_eq!(woken.load(Ordering::SeqCst), 4);
}

#[test]
fn the_rgba_tray_icon_is_the_argb_one_reordered() {
    let (argb, rgba) = (icon_argb(32), icon_rgba(32));
    assert_eq!(rgba.len(), 32 * 32 * 4);
    let reordered: Vec<u8> = rgba
        .chunks(4)
        .flat_map(|p| [p[3], p[0], p[1], p[2]])
        .collect();
    assert_eq!(reordered, argb);
}

#[test]
fn the_tray_icon_is_the_round_anthracite_app_icon() {
    for size in [22, 32, 64] {
        let icon = icon_argb(size);
        let size = size as usize;
        assert_eq!(icon.len(), size * size * 4);
        // The corner is clear, a point inside the disc is anthracite.
        assert_eq!(at(&icon, size, 0, 0)[0], 0);
        assert_eq!(
            at(&icon, size, size / 8, size / 2),
            &[255, 0x26, 0x29, 0x2C]
        );
    }
}

#[test]
fn the_packaged_icons_are_the_same_round_icon() {
    // Launcher, .deb, AppImage, macOS and Windows ship these.
    for (size, png) in [
        (
            256,
            &include_bytes!("../../../../packaging/icon/icon_256.png")[..],
        ),
        (
            1024,
            &include_bytes!("../../../../packaging/icon/icon.png")[..],
        ),
    ] {
        let rgba = image::load_from_memory(png).unwrap().to_rgba8();
        assert_eq!(rgba.dimensions(), (size, size));
        assert_eq!(rgba.get_pixel(0, 0)[3], 0);
        assert_eq!(
            rgba.get_pixel(size / 8, size / 2).0,
            [0x26, 0x29, 0x2C, 255]
        );
    }
}
