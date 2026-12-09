//! Enter in a list item (obf-1186), the same cases as the Dart core's
//! `markdown_enter_test.dart`: `‸` is the cursor, `«` and `»` the ends of
//! a selection, `{id}` a box's id; `None` where Enter puts in a line
//! break alone.

// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use super::*;
use crate::text_boxes::encode_id;

const CASES: &[(&str, Option<&str>)] = &[
    // The next item, as the item is written.
    ("- milk‸", Some("- milk\n- ‸")),
    ("* milk‸", Some("* milk\n* ‸")),
    ("  + milk‸", Some("  + milk\n  + ‸")),
    ("\t- milk‸", Some("\t- milk\n\t- ‸")),
    ("-\tmilk‸", Some("-\tmilk\n-\t‸")),
    ("- a‸\n- b", Some("- a\n- ‸\n- b")),
    // The number after the one shown.
    ("1. milk‸", Some("1. milk\n2. ‸")),
    ("1. a\n1. b‸", Some("1. a\n1. b\n3. ‸")),
    ("  1. a\n  1. b‸", Some("  1. a\n  1. b\n  3. ‸")),
    ("3.\tmilk‸", Some("3.\tmilk\n4.\t‸")),
    ("007. x‸", Some("007. x\n8. ‸")),
    ("- a\n\n1. b‸", Some("- a\n\n1. b\n2. ‸")),
    ("999999999. x‸", None),
    ("1) a‸", None),
    // The words after the cursor go into the next item.
    ("- milk and‸ eggs", Some("- milk and\n- ‸eggs")),
    ("- ‸milk", Some("- \n- ‸milk")),
    ("- milk« old»", Some("- milk\n- ‸")),
    ("-‸ milk", None),
    ("‸- milk", None),
    ("- «a\n- »b", None),
    // An empty item ends the list.
    ("- ‸", Some("‸")),
    ("-‸", Some("‸")),
    ("1. ‸", Some("‸")),
    ("a\n  - ‸", Some("a\n‸")),
    ("a\n- ‸\nb", Some("a\n‸\nb")),
    // A box gives the next item a ☐.
    ("- ☐ milk‸", Some("- ☐ milk\n- ☐ ‸")),
    ("- ☐{id} milk‸", Some("- ☐{id} milk\n- ☐ ‸")),
    ("1. ✅ milk‸", Some("1. ✅ milk\n2. ☐ ‸")),
    ("* ❌\u{fe0f} x‸", Some("* ❌\u{fe0f} x\n* ☐ ‸")),
    ("- ☐‸ milk", Some("- ☐\n- ☐ ‸milk")),
    ("- ‸☐ milk", Some("- \n- ‸☐ milk")),
    ("- ☐‸\u{fe0f} milk", None),
    ("- ☐\u{200d}🔥 x‸", Some("- ☐\u{200d}🔥 x\n- ‸")),
    ("- ☐{id} ‸", Some("‸")),
    ("- ☐‸", Some("‸")),
    // In a quote, its marks stay.
    ("> - milk‸", Some("> - milk\n> - ‸")),
    ("> 1. milk‸", Some("> 1. milk\n> 2. ‸")),
    ("> > * a‸", Some("> > * a\n> > * ‸")),
    ("> - ‸", Some("> ‸")),
    ("> milk‸", None),
    // Not in a code block, and no other line.
    ("```\n- milk‸\n```", None),
    ("| a |\n|---|\n- x‸", Some("| a |\n|---|\n- x\n- ‸")),
    ("🧠 x\n- ü‸", Some("🧠 x\n- ü\n- ‸")),
    ("- a\r\n- b‸", Some("- a\r\n- b\r\n- ‸")),
    ("# a‸", None),
    ("a‸", None),
    ("‸", None),
];

fn spelt(s: &str) -> String {
    s.replace("{id}", &encode_id("a7k2"))
}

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

#[test]
fn enter_starts_the_next_item_and_ends_the_list_in_an_empty_one() {
    for (typed, expected) in CASES {
        let (text, start, end) = unmarked(&spelt(typed));
        let got = enter(&text, start, end).map(|c| {
            assert_eq!(c.start, c.end, "{typed:?}");
            format!("{}‸{}", &c.text[..c.start], &c.text[c.start..])
        });
        assert_eq!(got, expected.map(spelt), "{typed:?}");
    }
}

#[test]
fn a_selection_backwards_is_the_same() {
    let text = "- milk old";
    assert_eq!(enter(text, 10, 6), enter(text, 6, 10));
    assert!(enter(text, 10, 6).is_some());
}
