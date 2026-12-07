// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use super::*;

fn secs(s: u64) -> Duration {
    Duration::from_secs(s)
}

/// Looks every second from `from` to `to` seconds after `start`; the
/// hangs found.
fn looks(watch: &mut Watch, trail: &Trail, start: Instant, from: u64, to: u64) -> Vec<Hang> {
    (from..=to)
        .filter_map(|s| watch.look(start + secs(s), &trail.seen()))
        .collect()
}

#[test]
fn a_frame_longer_than_ten_seconds_is_a_hang_written_once() {
    let trail = Trail::new();
    let start = Instant::now();
    let mut watch = Watch::default();
    let _frame = trail.frame_at("frame (ui)", start);
    trail.step_at("show: refresh".into(), start + Duration::from_millis(5));
    assert!(looks(&mut watch, &trail, start, 1, 10).is_empty());
    let found = looks(&mut watch, &trail, start, 11, 40);
    assert_eq!(found.len(), 1);
    assert_eq!(found[0].busy.what, "frame (ui)");
    let names: Vec<&str> = found[0].steps.iter().map(|s| s.name.as_ref()).collect();
    assert_eq!(names, ["frame (ui)", "show: refresh"]);
}

#[test]
fn each_hanging_frame_is_written_once_of_its_own() {
    let trail = Trail::new();
    let start = Instant::now();
    let mut watch = Watch::default();
    let frame = trail.frame_at("frame (logic)", start);
    assert_eq!(looks(&mut watch, &trail, start, 1, 15).len(), 1);
    drop(frame);
    let _next = trail.frame_at("frame (ui)", start + secs(16));
    let found = looks(&mut watch, &trail, start, 16, 40);
    assert_eq!(found.len(), 1);
    assert_eq!(found[0].busy.what, "frame (ui)");
}

#[test]
fn no_frame_for_long_is_no_hang() {
    // Waiting for input draws nothing: the window is idle, not hung.
    let trail = Trail::new();
    let start = Instant::now();
    let mut watch = Watch::default();
    drop(trail.frame_at("frame (ui)", start));
    trail.step_at("tray: waits".into(), start);
    assert!(looks(&mut watch, &trail, start, 1, 120).is_empty());
}

#[test]
fn a_file_dialog_open_is_no_hang() {
    let trail = Trail::new();
    // The frame started a minute ago, the dialog with it, and the
    // watchdog looked each second since.
    let closed = Instant::now();
    let start = closed - secs(60);
    let mut watch = Watch::default();
    let _frame = trail.frame_at("frame (ui)", start);
    let asking = trail.asking_at("file dialog", start);
    assert!(looks(&mut watch, &trail, start, 1, 60).is_empty());
    // Closed now, the frame counts from then.
    drop(asking);
    assert!(looks(&mut watch, &trail, closed, 1, 10).is_empty());
    assert_eq!(looks(&mut watch, &trail, closed, 11, 20).len(), 1);
}

#[test]
fn a_sleep_of_the_computer_starts_the_count_again() {
    let trail = Trail::new();
    let start = Instant::now();
    let mut watch = Watch::default();
    let _frame = trail.frame_at("frame (ui)", start);
    assert!(looks(&mut watch, &trail, start, 1, 5).is_empty());
    // The next look an hour later: slept, not hung.
    assert!(looks(&mut watch, &trail, start, 3600, 3609).is_empty());
    assert_eq!(looks(&mut watch, &trail, start, 3610, 3620).len(), 1);
}

#[test]
fn only_the_latest_steps_are_held() {
    let trail = Trail::new();
    let start = Instant::now();
    for i in 0..40 {
        trail.step_at(Cow::Owned(format!("step {i}")), start);
    }
    let seen = trail.seen();
    assert_eq!(seen.steps.len(), STEPS);
    assert_eq!(seen.steps[0].name, format!("step {}", 40 - STEPS));
}

#[test]
fn an_action_is_noted_by_its_kind_alone() {
    #[derive(Debug)]
    #[expect(dead_code, reason = "the action is only ever printed, through Debug")]
    enum Asked {
        Back,
        Save(String),
        Move { note: String, to: u32 },
    }
    assert_eq!(kind_name(&Asked::Back), "Back");
    assert_eq!(kind_name(&Asked::Save("my secret Note".into())), "Save");
    let moved = Asked::Move {
        note: "secret".into(),
        to: 3,
    };
    assert_eq!(kind_name(&moved), "Move");
}

#[test]
fn the_hang_says_when_where_the_steps_and_the_threads() {
    let trail = Trail::new();
    let start = Instant::now();
    let mut watch = Watch::default();
    let _frame = trail.frame_at("frame (ui)", start);
    trail.step_at(
        "lock: handed files".into(),
        start + Duration::from_millis(250),
    );
    let hang = looks(&mut watch, &trail, start, 1, 12).pop();
    let Some(hang) = hang else {
        panic!("no hang found");
    };
    let wall = DateTime::from_timestamp(1_796_464_812, 0).unwrap_or_default();
    let threads = threads_line(&[
        Thread {
            main: false,
            name: "oldbrainfix".into(),
            state: "S futex_wait_queue".into(),
        },
        Thread {
            main: true,
            name: "oldbrainfix".into(),
            state: "S futex_wait_queue".into(),
        },
        Thread {
            main: false,
            name: "oldbrainfix".into(),
            state: "S futex_wait_queue".into(),
        },
        Thread {
            main: false,
            name: "hang-watch".into(),
            state: "R".into(),
        },
    ]);
    let text = hang.text(start + secs(11), wall, &threads);
    assert_eq!(
        text,
        "Hang 2026-12-05 10:00:01Z, no frame for 11 s\n\
         In: frame (ui)\n\
         Steps:\n\
         \x20 10:00:01.000 frame (ui)\n\
         \x20 10:00:01.250 lock: handed files\n\
         Threads: oldbrainfix (main, S futex_wait_queue), hang-watch (R), \
         oldbrainfix ×2 (S futex_wait_queue)\n"
    );
}

#[test]
fn the_file_keeps_the_last_hangs() {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join(FILE);
    assert_eq!(latest(&path), None);
    for i in 0..8 {
        let hang = format!("Hang {i}, no frame for 11 s\nIn: frame (ui)\nThreads: x\n");
        write(&path, &hang).unwrap();
    }
    let log = std::fs::read_to_string(&path).unwrap();
    let all = hangs(&log);
    assert_eq!(all.len(), KEPT);
    assert!(all[0].starts_with("Hang 3,"));
    let (last, count) = latest(&path).unwrap();
    assert_eq!(
        last,
        "Hang 7, no frame for 11 s\nIn: frame (ui)\nThreads: x\n"
    );
    assert_eq!(count, KEPT);
}

#[test]
fn threads_are_named_where_the_system_tells_them() {
    assert_eq!(threads_line(&[]), NO_THREADS);
    assert_eq!(stat_state("42 (a (b) c) S 1 2 3"), Some("S"));
    if cfg!(target_os = "linux") {
        let threads = threads();
        assert!(threads.iter().any(|t| t.main));
        assert!(threads.iter().all(|t| !t.name.is_empty()));
    }
}

#[test]
fn the_longest_hang_leaves_a_mail_link_room_for_words() {
    let trail = Trail::new();
    let start = Instant::now();
    let mut watch = Watch::default();
    let _frame = trail.frame_at("frame (capture popup)", start);
    #[derive(Debug)]
    #[expect(dead_code, reason = "the action is only ever printed, through Debug")]
    enum Asked {
        AVeryLongActionNameThatGoesOnAndOnAndOnAndOn(String),
    }
    for _ in 0..40 {
        let long = Asked::AVeryLongActionNameThatGoesOnAndOnAndOnAndOn("x".repeat(5000));
        let name = format!("apply: {}", kind_name(&long));
        trail.step_at(Cow::Owned(name), start);
    }
    let threads: Vec<Thread> = (0..40)
        .map(|i| Thread {
            main: i == 0,
            name: format!("thread-name-{i:03}"),
            state: format!("S {}", "w".repeat(60)),
        })
        .collect();
    let line = threads_line(&threads);
    assert!(line.ends_with(", 28 more kinds"), "{line}");
    let hang = looks(&mut watch, &trail, start, 1, 11).pop();
    let Some(hang) = hang else {
        panic!("no hang found");
    };
    let text = hang.text(start + secs(9999), Utc::now(), &line);
    let room = crate::feedback_view::MAIL_BODY_LIMIT - text.chars().count();
    assert!(room >= 300, "{room} characters left: {text}");
}
