// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use super::*;
use oldbrainfix_core::text_boxes;

#[test]
fn words_have_a_letter_or_a_digit_and_line_breaks_are_no_characters() {
    assert_eq!(count(""), (0, 0));
    assert_eq!(count("# Pancakes\n\n- 200 g flour"), (4, 23));
    assert_eq!(count("Müller, 3 eggs"), (3, 14));
}

#[test]
fn a_box_id_counts_nothing() {
    let text = format!("☐{} milk", text_boxes::encode_id("ab12"));
    assert_eq!(count(&text), (1, 6));
}

#[test]
fn the_outline_lists_the_two_heading_levels_by_their_words() {
    let text = "# Pancakes\nintro\n## The **batter**\n### Not this\n#\n## Baking";
    let headings = outline(text);
    let shown: Vec<(u8, &str)> = headings
        .iter()
        .map(|h| (h.level, h.title.as_str()))
        .collect();
    assert_eq!(shown, [(1, "Pancakes"), (2, "The batter"), (2, "Baking")]);
    // Where each heading's words begin.
    for h in &headings {
        let at = text.get(h.at..).unwrap_or_default();
        assert!(at.starts_with(&h.title[..3]), "{h:?}");
    }
}

#[test]
fn ranges_are_replaced_top_first_and_the_rest_kept() {
    let text = "milk, eggs and more milk";
    assert_eq!(
        replaced(text, &[(0, 4), (20, 24)], "tea"),
        "tea, eggs and more tea"
    );
    assert_eq!(replaced(text, &[], "tea"), text);
    // Overlapping or outside the text: left as they are.
    assert_eq!(
        replaced(text, &[(0, 4), (2, 6), (30, 34)], ""),
        ", eggs and more milk"
    );
}
