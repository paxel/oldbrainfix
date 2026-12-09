//! Lists nested three levels, items moved in and out, Enter in an item
//! further in and Backspace at an item's words (obf-1187), the same cases
//! as the Dart core's `markdown_lists_test.dart`: `‸` is the cursor, `«`
//! and `»` the ends of a selection.

// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use super::*;

/// Texts and the level of each line, `L` for a bullet, `L:N` for a
/// numbered item showing N, `.` for a line that is no item.
const LEVELS: &[(&str, &str)] = &[
    ("- a\n  - b\n    - c\n      - d\n- e", "0 1 2 2 0"),
    ("- a\n    - b\n        - c", "0 1 2"),
    ("- a\n\t- b\n\t\t- c", "0 1 2"),
    ("1. a\n   - b\n      1. c", "0:1 1 2:1"),
    (" - a\n  - b", "0 0"),
    ("- a\n - b", "0 0"),
    ("x\n  - a\n    - b", ". 0 1"),
    ("- a\n\n  - b", "0 . 0"),
    ("- a\n    - b\n  - c", "0 1 1"),
    ("- a\n  - b\n- c\n  - d", "0 1 0 1"),
    (
        "1. a\n   1. b\n      1. c\n      1. d\n   1. e\n1. f",
        "0:1 1:1 2:1 2:2 1:2 0:2",
    ),
    (
        "1. a\n   1. b\n      1. c\n         1. d\n         1. e",
        "0:1 1:1 2:1 2:2 2:3",
    ),
    ("> - a\n>   - b", ". ."),
    ("```\n- a\n  - b\n```\n  - c", ". . . . 0"),
];

/// One level in, or out: the text and the selection, and what it gives.
const INS: &[(&str, &str)] = &[
    ("- a\n- b‸", "- a\n  - b‸"),
    ("- a‸", "- a‸"),
    ("a\n- b‸", "a\n- b‸"),
    ("x‸", "x‸"),
    ("1. a\n2. b‸", "1. a\n   1. b‸"),
    ("10. a\n11. b‸", "10. a\n    1. b‸"),
    ("1. a\n   1. b\n2. c‸", "1. a\n   1. b\n   2. c‸"),
    ("- a\n  - b\n  - c‸", "- a\n  - b\n    - c‸"),
    ("- a\n  - b\n    - c‸", "- a\n  - b\n    - c‸"),
    ("- a\n«- b\n  - c»", "- a\n  «- b\n    - c»"),
    ("- a\n- b‸\n  - c", "- a\n  - b‸\n    - c"),
    ("- a\n«- b\n- c»", "- a\n  «- b\n  - c»"),
    ("\t- a\n\t- b‸", "\t- a\n\t  - b‸"),
    ("-\n- b‸", "-\n  - b‸"),
    ("-\tx\n- b‸", "-\tx\n \t- b‸"),
    ("- a\r\n- b‸", "- a\r\n  - b‸"),
];

const OUTS: &[(&str, &str)] = &[
    ("- a\n  - b‸", "- a\n- b‸"),
    ("- a‸", "- a‸"),
    ("- a\n  - b\n    - c‸", "- a\n  - b\n  - c‸"),
    ("- a\n  - b‸\n    - c", "- a\n- b‸\n  - c"),
    ("- a\n  «- b\n    - c»", "- a\n«- b\n  - c»"),
    ("- a\n  1. x\n  2. b‸", "- a\n  1. x\n1. b‸"),
    ("1. a\n   1. b\n   2. c‸", "1. a\n   1. b\n2. c‸"),
    ("  - a\n\t- b‸", "  - a\n  - b‸"),
    ("\t- a\n\t\t- b‸", "\t- a\n\t- b‸"),
];

/// Enter in an item further in.
const ENTERS: &[(&str, Option<&str>)] = &[
    ("- a\n  - b‸", Some("- a\n  - b\n  - ‸")),
    ("- a\n  - b\n    - c‸", Some("- a\n  - b\n    - c\n    - ‸")),
    ("1. a\n   1. b‸", Some("1. a\n   1. b\n   2. ‸")),
    ("- a\n  - ‸", Some("- a\n- ‸")),
    ("- a\n  - b\n    - ‸", Some("- a\n  - b\n  - ‸")),
    ("1. a\n   1. b\n   2. ‸", Some("1. a\n   1. b\n2. ‸")),
    ("- a\n  - ☐ ‸", Some("- a\n- ☐ ‸")),
    ("a\n  - ‸", Some("a\n‸")),
    ("> - a\n>   - ‸", Some("> - a\n> ‸")),
];

/// Backspace where an item's words start; `None` where it deletes as it
/// does.
const UNLISTS: &[(&str, Option<&str>)] = &[
    ("- ‸milk", Some("‸milk")),
    ("* ‸milk", Some("‸milk")),
    ("1. ‸milk", Some("‸milk")),
    ("  - ‸milk", Some("‸milk")),
    ("- a\n  - ‸b", Some("- a\n‸b")),
    ("\t-\t‸a", Some("‸a")),
    ("- ‸", Some("‸")),
    ("- ‸☐ milk", Some("‸☐ milk")),
    ("> - ‸a", Some("> ‸a")),
    ("- a\r\n- ‸b", Some("- a\r\n‸b")),
    ("🧠\n- ‸ü", Some("🧠\n‸ü")),
    ("- ☐ ‸milk", None),
    ("- m‸ilk", None),
    ("-‸ milk", None),
    ("‸- milk", None),
    ("1) ‸a", None),
    ("```\n- ‸a\n```", None),
    ("a ‸b", None),
    ("> ‸a", None),
    ("‸", None),
];

/// `marked` without its marks, and the selection they give.
fn unmarked(marked: &str) -> (String, usize, usize) {
    if let Some(at) = marked.find('‸') {
        return (marked.replacen('‸', "", 1), at, at);
    }
    let start = marked.find('«').unwrap_or(0);
    let text = marked.replacen('«', "", 1);
    let end = text.find('»').unwrap_or(start);
    (text.replacen('»', "", 1), start, end)
}

/// `change` with its selection marked.
fn marked(change: &Change) -> String {
    let text = &change.text;
    if change.start == change.end {
        return format!("{}‸{}", &text[..change.start], &text[change.start..]);
    }
    format!(
        "{}«{}»{}",
        &text[..change.start],
        &text[change.start..change.end],
        &text[change.end..]
    )
}

#[test]
fn lists_nest_three_levels() {
    for (text, expected) in LEVELS {
        let got: Vec<String> = parse(text)
            .iter()
            .map(|b| match b.kind {
                BlockKind::Bullet => b.level.to_string(),
                BlockKind::Numbered => format!("{}:{}", b.level, b.number),
                _ => ".".into(),
            })
            .collect();
        assert_eq!(got.join(" "), *expected, "{text:?}");
    }
}

#[test]
fn the_html_nests_them_as_lists_inside_the_items() {
    assert_eq!(
        html("- a\n  - b\n    - c\n      - d\n- e"),
        "<ul><li>a<ul><li>b<ul><li>c</li><li>d</li></ul></li></ul></li>\
         <li>e</li></ul>\n"
    );
    assert_eq!(
        html("1. a\n   1. b\n      1. c\n2. d"),
        "<ol><li>a<ol><li>b<ol><li>c</li></ol></li></ol></li>\
         <li>d</li></ol>\n"
    );
}

#[test]
fn a_line_format_keeps_each_item_where_it_is_and_counts_per_level() {
    assert_eq!(
        toggle_line(
            "- a\n  - b\n    - c\n    - d\n- e",
            0,
            29,
            BlockKind::Numbered
        )
        .text,
        "1. a\n  1. b\n    1. c\n    2. d\n2. e"
    );
}

#[test]
fn an_item_goes_one_level_in_and_out() {
    for (typed, expected) in INS {
        let (text, start, end) = unmarked(typed);
        assert_eq!(
            marked(&indent(&text, start, end, false)),
            *expected,
            "in {typed:?}"
        );
    }
    for (typed, expected) in OUTS {
        let (text, start, end) = unmarked(typed);
        assert_eq!(
            marked(&indent(&text, start, end, true)),
            *expected,
            "out {typed:?}"
        );
    }
}

#[test]
fn an_item_moved_in_reads_one_level_further_in() {
    for mark in ["- ", "1. ", "10. ", "-\t"] {
        let text = format!("{mark}a\n{mark}b");
        let moved = indent(&text, text.len(), text.len(), false).text;
        let levels: Vec<usize> = parse(&moved).iter().map(|b| b.level).collect();
        assert_eq!(levels, [0, 1], "{mark:?}");
    }
}

#[test]
fn enter_in_an_item_further_in() {
    for (typed, expected) in ENTERS {
        let (text, start, end) = unmarked(typed);
        let got = enter(&text, start, end).map(|c| marked(&c));
        assert_eq!(got.as_deref(), *expected, "{typed:?}");
    }
}

#[test]
fn backspace_takes_an_items_mark_off() {
    for (typed, expected) in UNLISTS {
        let (text, at, _) = unmarked(typed);
        let got = unlist(&text, at).map(|c| marked(&c));
        assert_eq!(got.as_deref(), *expected, "{typed:?}");
    }
}

#[test]
fn a_mark_typed_at_a_lines_start_makes_it_an_item() {
    for typed in ["- ", "1. "] {
        let text = format!("Shop\n{typed}");
        assert!(shortcut_at(&text, text.len()), "{typed:?}");
        let last = parse(&text).last().map(|b| b.kind);
        assert_ne!(last, Some(BlockKind::Paragraph), "{typed:?}");
    }
}
