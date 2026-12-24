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

/// `text` counted from `before`'s counts must hold what counting it
/// whole holds.
fn recounted(before: &str, text: &str) {
    let now = Counted::of(before).then(text);
    assert_eq!(now.counts(), count(text), "{before:?} then {text:?}");
}

#[test]
fn a_changed_text_is_counted_from_its_changed_lines_as_if_counted_whole() {
    let id = text_boxes::encode_id("ab12");
    let boxed = format!("# List\n☐{id} milk and eggs\n☐ tea\nlast line");
    let texts = [
        String::new(),
        "one".to_string(),
        "one two\nthree four\nfive".to_string(),
        // A letter typed in a word, at a line's start and at its end.
        "one twoo\nthree four\nfive".to_string(),
        "one two\nxthree four\nfive".to_string(),
        "one two\nthree four\nfivex".to_string(),
        // A word cut in two and two made one.
        "one two\nth ree four\nfive".to_string(),
        "one two\nthreefour\nfive".to_string(),
        // A line added, removed, emptied; the same line twice.
        "one two\nnew - line\nthree four\nfive".to_string(),
        "one two\nfive".to_string(),
        "one two\n\nfive".to_string(),
        "one two\none two\none two".to_string(),
        "one two\none two".to_string(),
        // Letters of more than one byte, and a line break of two.
        "Müller, 3 Eier\r\nKäse ß\r\n".to_string(),
        "Müller, 3 Eier\r\nKäse ßé\r\n".to_string(),
        // Boxes with an id, one ticked, a letter typed beside the id.
        boxed.clone(),
        boxed.replace("milk", "milkk"),
        boxed.replace('☐', "✅"),
        boxed.replace(&id, ""),
    ];
    for before in &texts {
        for text in &texts {
            recounted(before, text);
        }
    }
}

#[test]
fn a_letter_typed_into_a_long_text_counts_its_line_alone() {
    let line = "seven words stand in each of these lines\n";
    let long = line.repeat(20_000);
    let at = long.len() / 2;
    let typed = format!("{}x{}", &long[..at], &long[at..]);
    let before = Counted::of(&long);
    let (old, new) = before.changed(&typed).unwrap_or_default();
    assert_eq!(old, line.trim_end());
    assert_eq!(new.len(), old.len() + 1);
    assert_eq!(before.then(&typed).counts(), count(&typed));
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
