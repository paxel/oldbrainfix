// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use super::*;

fn numbered(count: usize, word: &str) -> String {
    (1..=count)
        .map(|i| format!("{word} {i}"))
        .collect::<Vec<_>>()
        .join("\n")
}

fn page(first: usize, last: usize) -> TextPage {
    TextPage { first, last }
}

#[test]
fn a_text_that_fits_is_one_page() {
    assert_eq!(of("", false), vec![page(0, 0)]);
    assert_eq!(of(&numbered(30, "line"), false), vec![page(0, 29)]);
}

#[test]
fn a_long_text_ends_its_pages_after_the_last_line_that_fits() {
    let pages = of(&numbered(60, "line"), false);
    assert_eq!(pages, vec![page(0, 24), page(25, 49), page(50, 59)]);
    assert_eq!(at(&pages, 30), 1);
    assert_eq!(at(&pages, 99), 2);
}

#[test]
fn a_page_ends_after_a_blank_line_that_leaves_half_of_it() {
    let text = format!(
        "{}\n\n{}\n\n{}",
        numbered(20, "line"),
        numbered(20, "more"),
        numbered(20, "end")
    );
    let pages = of(&text, false);
    let (start, end) = span(&text, pages[0]);
    assert_eq!(&text[start..end], format!("{}\n", numbered(20, "line")));
}

#[test]
fn a_code_block_stays_on_one_page() {
    let text = format!(
        "{}\n```\n{}\n```\n{}",
        numbered(20, "line"),
        numbered(10, "code"),
        numbered(20, "after")
    );
    assert_eq!(of(&text, true)[0], page(0, 19));
    assert_eq!(of(&text, false)[0], page(0, 24));
}
