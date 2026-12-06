use super::*;
use crate::notes::Notes;

/// `text` as a block puts it into a plain Note's text.
fn extracted(text: &str) -> String {
    format!("{HEADER}\n{text}")
}

#[test]
fn a_block_starts_with_the_header_and_escapes_into_a_formatted_text() {
    assert_eq!(HEADER, "-----8<--------\n# Extracted text");
    assert_eq!(SCISSORS, "-----8<--------");
    assert_eq!(
        block("plain", "  *Milk*  "),
        "-----8<--------\n# Extracted text\n*Milk*"
    );
    assert_eq!(
        block("plain", "  2*3\n- x \n"),
        "-----8<--------\n# Extracted text\n2*3\n- x"
    );
    assert_eq!(
        block("markdown", "*Milk*"),
        "-----8<--------\n# Extracted text\n\\*Milk\\*"
    );
    assert_eq!(
        block("markdown", "2*3\n- x"),
        "-----8<--------\n# Extracted text\n2\\*3\n\\- x"
    );
    assert_eq!(
        block("code", "# x"),
        "-----8<--------\n# Extracted text\n# x"
    );
    assert_eq!(
        block("code", " 2*3\n- x"),
        "-----8<--------\n# Extracted text\n2*3\n- x"
    );
}

#[test]
fn a_text_that_starts_with_a_block_names_a_note_from_the_first_line_with_words_after_its_header() {
    let h = HEADER;
    assert_eq!(unheaded(&format!("{h}\nRECEIPT\nTotal")), "RECEIPT\nTotal");
    assert_eq!(
        unheaded(&format!("\n \n{h}\n\n  \nRECEIPT\n\nTotal")),
        "RECEIPT\n\nTotal"
    );
    assert_eq!(unheaded(" -----8<-------- \r\n# Extracted text \r\nA"), "A");
    // A header right after another one, its block empty, goes too.
    assert_eq!(
        unheaded(&format!("{h}\n{h}\nA\n{h}\nB")),
        format!("A\n{h}\nB")
    );
    assert_eq!(unheaded(&format!("{h}\n \n")), "");
    assert_eq!(unheaded(h), "");
    // Not a block: the scissors alone, or a block after the text.
    assert_eq!(unheaded("-----8<--------\nA"), "-----8<--------\nA");
    let after = format!("Shed\n\n{h}\nA");
    assert_eq!(unheaded(&after), after);
    assert_eq!(unheaded("  \nShed"), "  \nShed");
    assert_eq!(unheaded(""), "");
    assert_eq!(name_start(&format!("{h}\r\n\r\nA")), h.len() + 4);
    assert_eq!(name_start("Shed"), 0);
    assert_eq!(name_start(h), h.len());
}

#[test]
fn a_markdown_block_goes_in_as_written_a_plain_one_into_a_note_not_formatted_as_it_reads() {
    assert_eq!(
        markdown_block("plain", " # A\n\\* b "),
        extracted("# A\n\\* b")
    );
    assert_eq!(markdown_block("plain", "a \\* b"), extracted("a * b"));
    assert_eq!(markdown_block("markdown", "a \\* b"), extracted("a \\* b"));
}

#[test]
fn a_plain_note_with_a_formatted_block_offers_formatted_text() {
    assert!(offers_formatting(
        "plain",
        &format!("x\n\n{}", extracted("# A"))
    ));
    assert!(!offers_formatting("markdown", &extracted("# A")));
    assert!(!offers_formatting(
        "plain",
        &format!("# typed\n\n{}", extracted("b"))
    ));
    assert!(!offers_formatting("plain", "- typed"));
}

#[test]
fn a_block_goes_after_the_text_with_a_blank_line_or_alone() {
    assert_eq!(append("", "B"), "B");
    assert_eq!(append(" \n\t", "B"), "B");
    assert_eq!(append("  \n", "B"), "B");
    assert_eq!(append("Hi", "B"), "Hi\n\nB");
    assert_eq!(append("Text \n\n", "B"), "Text\n\nB");
    assert_eq!(append("  Hi  \n\n\n", "B"), "  Hi\n\nB");
}

#[test]
fn what_was_appended_is_what_the_stored_text_goes_on_with() {
    assert_eq!(appended("Text\n", "Text\n\nB"), "B");
    assert_eq!(appended("", "B"), "B");
    assert_eq!(appended("Text", "Text"), "");
    assert_eq!(appended("Text", "Other\n\nB"), "");
    assert_eq!(appended("Hi  \n", "Hi\n\nB\n"), "B");
    assert_eq!(appended("Hi there", "Hi"), "");
}

#[test]
fn what_was_appended_after_a_text_with_boxes_leaves_out_their_ids() -> crate::Result<()> {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let photo = vec![0xFF, 0xD8, 0xFF, 0xD9, 1];
    let note = notes.capture_with("☐ milk", None, None, &[photo], &[])?;
    notes.set_photo_text(&note.id, &note.photos[0], "Eggs")?;
    let after = notes.by_id(&note.id)?.map(|n| n.text).unwrap_or_default();
    assert!(!after.starts_with("☐ milk"), "its box has an id");
    assert_eq!(appended(&note.shown_text(), &after), extracted("Eggs"));
    Ok(())
}

#[test]
fn a_text_splits_at_each_header() {
    let (typed, blocks) = split(
        "Milk\n\n-----8<--------\n# Extracted text\nTea\n-----8<--------\n# Extracted text\nJam",
    );
    assert_eq!(typed, "Milk\n");
    assert_eq!(blocks, ["Tea", "Jam"]);
    assert_eq!(split("Milk"), ("Milk".to_string(), Vec::new()));
    assert_eq!(split("Milk\nEggs"), ("Milk\nEggs".to_string(), Vec::new()));
    let text = format!(
        "Sugar\n\n{}\n\n -----8<--------  \n # Extracted text \nMilk\nHoney",
        extracted("Salt and tea")
    );
    let (typed, blocks) = split(&text);
    assert_eq!(typed, "Sugar\n");
    assert_eq!(blocks, ["Salt and tea\n", "Milk\nHoney"]);
    assert_eq!(
        split(&extracted("Tea")),
        (String::new(), vec!["Tea".to_string()])
    );
    // The scissors alone, or the heading alone, is no block.
    for text in [
        "A\n-----8<--------\nB",
        "A\n# Extracted text\nB",
        "A\n-----8<--------",
    ] {
        assert_eq!(split(text), (text.to_string(), Vec::new()));
    }
}
