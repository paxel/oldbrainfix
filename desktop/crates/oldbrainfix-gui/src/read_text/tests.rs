//! How a copy of labels is found among their words again, and the HTML
//! the formatted text they show gives for it (obf-1175).

use super::*;

fn chars(words: &[&str]) -> Vec<Vec<char>> {
    words.iter().map(|w| w.chars().collect()).collect()
}

/// Where `copied` lies among the labels `words`, in each way found.
fn found(words: &[&str], copied: &str) -> Vec<Picked> {
    let shown = chars(words);
    let shown: Vec<&[char]> = shown.iter().map(Vec::as_slice).collect();
    let copied: Vec<char> = copied.chars().collect();
    selections(&shown, &copied)
}

#[test]
fn a_copy_is_found_across_labels_as_egui_joins_them() {
    let words = ["Buy fresh milk", "eggs", "bread"];
    // The end of one, the next whole, the start of the last, each after
    // a line break or two.
    assert_eq!(
        found(&words, "fresh milk\neggs\n\nbr"),
        vec![vec![(0, (4, 14)), (1, (0, 4)), (2, (0, 2))]]
    );
    // Labels on one row, a space between them or nothing.
    assert_eq!(
        found(&["a", "b", "c"], "a b c"),
        vec![vec![(0, (0, 1)), (1, (0, 1)), (2, (0, 1))]]
    );
    assert_eq!(
        found(&["a ", "b"], "a b"),
        vec![vec![(0, (0, 2)), (1, (0, 1))]]
    );
    // Within one label.
    assert_eq!(found(&words, "esh mi"), vec![vec![(0, (6, 12))]]);
    // A label without words is passed over.
    assert_eq!(
        found(&["one", "", "two"], "one\ntwo"),
        vec![vec![(0, (0, 3)), (2, (0, 3))]]
    );
    // What no label holds is not found.
    assert!(found(&words, "fresh milk\ncheese").is_empty());
    assert!(found(&words, "").is_empty());
}

#[test]
fn the_characters_selected_stand_for_the_bytes_they_show() {
    let text = "Buy **fresh milk** \\* x";
    // "Buy ", "fresh milk", " ", the escaped "*" and " x", as a line of
    // the text is laid out.
    let shown: Vec<char> = "Buy fresh milk * x".chars().collect();
    let runs = [
        ((0, 4), (0, 4)),
        ((4, 14), (6, 16)),
        ((14, 15), (18, 19)),
        ((15, 16), (19, 21)),
        ((16, 18), (21, 23)),
    ];
    // Shown as written: to the byte.
    assert_eq!(source_bytes(&shown, &runs, text, (6, 11)), Some((8, 13)));
    // An escaped character: whole.
    assert_eq!(source_bytes(&shown, &runs, text, (15, 16)), Some((19, 21)));
    assert_eq!(source_bytes(&shown, &runs, text, (0, 18)), Some((0, 23)));
    // Characters no run holds.
    assert_eq!(source_bytes(&shown, &runs, text, (20, 22)), None);
}

#[test]
fn a_box_in_the_html_shows_the_glyph_of_its_state_without_its_id() {
    let html = format!("<li>\u{2610}{} milk</li>", text_boxes::encode_id("a1b2"));
    let Some(found) = text_boxes::find(&html).into_iter().next() else {
        panic!("no box in {html:?}");
    };
    assert_eq!(found.id, "a1b2");
    let states = BTreeMap::from([(found.id, BoxState::Done)]);
    assert_eq!(shown_boxes(&html, &states), "<li>\u{2705} milk</li>");
    assert_eq!(
        shown_boxes(&html, &BTreeMap::new()),
        "<li>\u{2610} milk</li>"
    );
}

#[test]
fn a_copy_of_a_formatted_text_comes_with_its_html() {
    let text = "Buy **fresh milk** at [the shop](https://shop.example.org)\n- eggs";
    let line = "Buy fresh milk at the shop";
    let layer = LayerId::background();
    let rect = Rect::from_min_size(Pos2::ZERO, egui::vec2(100.0, 20.0));
    let below = rect.translate(egui::vec2(0.0, 30.0));
    let seen = Seen {
        pieces: vec![
            Piece {
                layer,
                rect,
                shown: line.chars().collect(),
                from: Some((
                    0,
                    vec![
                        ((0, 4), (0, 4)),
                        ((4, 14), (6, 16)),
                        ((14, 18), (18, 22)),
                        ((18, 26), (23, 31)),
                    ],
                )),
            },
            Piece {
                layer,
                rect: below,
                shown: "eggs".chars().collect(),
                from: Some((0, vec![((0, 4), (61, 65))])),
            },
        ],
        parts: vec![Part {
            key: (0, text.len()),
            text: text.to_string(),
            boxes: BTreeMap::new(),
        }],
    };
    assert_eq!(text.get(61..65), Some("eggs"));
    assert_eq!(
        seen.html(&format!("{line}\neggs"), None).as_deref(),
        Some(
            "<p>Buy <strong>fresh milk</strong> at \
             <a href=\"https://shop.example.org\">the shop</a></p>\n\
             <ul><li>eggs</li></ul>\n"
        )
    );
    // A part of it, its format kept.
    assert_eq!(
        seen.html("milk at", None).as_deref(),
        Some("<p><strong>milk</strong> at</p>\n")
    );
    // Words no formatted text shows: egui's copy alone.
    let plain = Seen {
        pieces: vec![Piece {
            layer,
            rect,
            shown: "Lock code".chars().collect(),
            from: None,
        }],
        parts: Vec::new(),
    };
    assert_eq!(plain.html("Lock code", None), None);
}
