use super::*;
use crate::markdown::{
    self, BlockKind, Colour, Embed, Highlight, SpanKind, colour, highlight, link, toggle,
    toggle_line,
};
use crate::text_format::{MARKDOWN, PLAIN};

/// A photo's hash, 64 times `c`.
fn hash(c: char) -> String {
    c.to_string().repeat(64)
}

/// The image of the photo `hash(c)` with the alt text `alt`.
fn image(alt: &str, c: char) -> String {
    format!("![{alt}](photo:{})", hash(c))
}

fn kinds(text: &str) -> Vec<&'static str> {
    markdown::parse(text)
        .iter()
        .map(|b| b.kind.name())
        .collect()
}

fn change(text: String, cursor: usize) -> Change {
    Change {
        text,
        start: cursor,
        end: cursor,
    }
}

#[test]
fn an_image_is_a_line_of_its_own_naming_a_photo_by_its_hash() {
    let text = format!("a\n  {}\t\nc", image(r"A \] b 🧠", 'a'));
    assert_eq!(kinds(&text), ["paragraph", "image", "paragraph"]);
    let blocks = markdown::parse(&text);
    let block = &blocks[1];
    let found = block.image.as_ref().expect("an image");
    assert_eq!(found.photo, hash('a'));
    assert_eq!(found.alt, "A ] b 🧠");
    assert_eq!((found.start, found.line, found.alt_start), (2, 1, 6));
    assert_eq!(slice(&text, found.alt_start, found.alt_end), r"A \] b 🧠");
    assert_eq!(block.content_start, block.start);
    assert_eq!(block.visible(), "A ] b 🧠");
    assert_eq!(markdown::plain(&text), "a\nA ] b 🧠\nc");
    assert!(markdown::uses(&image("", 'a')));
}

#[test]
fn what_is_no_image_shows_as_written() {
    for text in [
        format!("{} more", image("x", 'a')),
        format!("x {}", image("x", 'a')),
        "![x](https://x.org/a.png)".to_string(),
        format!("![x](photo:{})", "a".repeat(63)),
        format!("![x](photo:{})", "A".repeat(64)),
        format!("![x](Photo:{})", hash('a')),
        format!("\\{}", image("x", 'a')),
        format!("- {}", image("x", 'a')),
        format!("> {}", image("x", 'a')),
        format!("![x\\](photo:{})", hash('a')),
    ] {
        assert!(
            markdown::parse(&text).iter().all(|b| b.image.is_none()),
            "{text:?}"
        );
    }
    let fenced = format!("```\n{}\n```", image("x", 'a'));
    assert_eq!(kinds(&fenced), ["code", "code", "code"]);
}

#[test]
fn an_image_ends_a_table_and_is_no_header_row() {
    let text = format!("| a |\n|---|\n{}\nb", image("x | y", 'a'));
    assert_eq!(kinds(&text), ["table", "table", "image", "paragraph"]);
    let header = format!("{}\n-|-", image("x | y", 'a'));
    assert_eq!(kinds(&header), ["image", "paragraph"]);
}

#[test]
fn an_image_shows_only_a_photo_of_its_own_note() {
    let text = image("", 'a');
    let found = all(&text);
    let one = found.first().expect("an image");
    assert!(one.shows(&[hash('b'), hash('a')]));
    // A hash the Note does not have, another person's blob or one not
    // synced yet, shows as a placeholder.
    assert!(!one.shows(&[hash('b')]));
    assert!(!one.shows(&[]));
}

#[test]
fn the_photos_beside_a_text_are_those_it_does_not_place() {
    let text = format!(
        "{}\nx\n{}\n{}",
        image("", 'b'),
        image("again", 'b'),
        image("", 'd')
    );
    assert_eq!(photos(&text), [hash('b'), hash('d')]);
    let note = [hash('a'), hash('b'), hash('c')];
    assert_eq!(beside(MARKDOWN, &text, &note), [hash('a'), hash('c')]);
    // A plain text places none.
    assert_eq!(beside(PLAIN, &text, &note), note);
    assert_eq!(beside(MARKDOWN, "", &note), note);
}

#[test]
fn the_alt_text_holds_no_tag_and_no_box() {
    let text = format!("#a\n{}", image("#tag ☐", 'a'));
    let tags: Vec<String> = markdown::tags(&text).into_iter().map(|t| t.tag).collect();
    assert_eq!(tags, ["#a"]);
    assert!(
        markdown::literal_ranges(&text)
            .iter()
            .any(|&(s, e)| s == 3 && e == text.len())
    );
    assert!(markdown::autolinks(&image("https://x.org", 'a')).is_empty());
}

#[test]
fn formats_and_line_formats_leave_an_image_as_it_is() -> crate::Result<()> {
    let text = image("milk", 'a');
    let unchanged = change(text.clone(), 4);
    assert_eq!(toggle(&text, 4, 4, SpanKind::Bold)?, unchanged);
    assert_eq!(link(&text, 4, 4, "https://x.org"), unchanged);
    assert_eq!(colour(&text, 4, 4, Some(Colour::Red)), unchanged);
    assert_eq!(highlight(&text, 4, 4, Some(Highlight::Green)), unchanged);
    assert_eq!(toggle_line(&text, 4, 4, BlockKind::Quote), unchanged);
    assert_eq!(toggle_line(&text, 4, 4, BlockKind::Image), unchanged);
    let two = format!("a\n{text}");
    let bold = toggle(&two, 0, two.len(), SpanKind::Bold)?;
    assert_eq!(bold.text, format!("**a**\n{text}"));
    Ok(())
}

#[test]
fn an_image_is_its_alt_text_in_html() {
    let text = format!("a\nb\n{}\n{}\n- c", image("x < y", 'a'), image("", 'b'));
    assert_eq!(
        markdown::html(&text),
        "<p>a<br>b</p>\n<p>x &lt; y</p>\n<ul><li>c</li></ul>\n"
    );
}

#[test]
fn an_escaped_image_reads_as_itself() {
    let text = image("x", 'a');
    let escaped = markdown::escape(&text);
    assert!(markdown::parse(&escaped).iter().all(|b| b.image.is_none()));
    assert_eq!(markdown::plain(&escaped), text);
}

#[test]
fn tables_and_images_are_the_embedded_blocks() {
    let text = format!("| a |\n|---|\n{}\nx", image("", 'a'));
    let found: Vec<(&str, usize, usize)> = markdown::embeds(&text)
        .iter()
        .map(|e| {
            let kind = match e {
                Embed::Table(_) => "table",
                Embed::Image(_) => "image",
            };
            (kind, e.first_line(), e.last_line())
        })
        .collect();
    assert_eq!(found, [("table", 0, 1), ("image", 2, 2)]);
}

#[test]
fn an_image_goes_in_on_a_line_of_its_own() {
    let a = hash('a');
    let mark = image("", 'a');
    let n = mark.len();
    // A blank line becomes it.
    assert_eq!(
        insert("a\n\nb", 2, &a),
        change(format!("a\n{mark}\nb"), 2 + n + 1)
    );
    assert_eq!(
        insert("a\n", 2, &a),
        change(format!("a\n{mark}\n"), 2 + n + 1)
    );
    // Before a line's words, after them, and between them.
    assert_eq!(
        insert("abc def", 0, &a),
        change(format!("{mark}\nabc def"), n + 1)
    );
    assert_eq!(
        insert("abc def", 4, &a),
        change(format!("abc \n{mark}\ndef"), 4 + 1 + n + 1)
    );
    assert_eq!(
        insert("abc\ndef", 3, &a),
        change(format!("abc\n{mark}\ndef"), 4 + n + 1)
    );
    assert_eq!(
        insert("abc", 3, &a),
        change(format!("abc\n{mark}\n"), 4 + n + 1)
    );
    assert_eq!(
        insert("a\r\nb", 1, &a),
        change(format!("a\r\n{mark}\r\nb"), 3 + n + 2)
    );
    // After a table, a closed code block or an image; before a code
    // block that runs to the end.
    assert_eq!(
        insert("| a |\n|---|\n\nb", 2, &a),
        change(format!("| a |\n|---|\n{mark}\n\nb"), 12 + n + 1)
    );
    // The line under a table is a row of it.
    assert_eq!(
        insert("| a |\n|---|\nb", 2, &a),
        change(format!("| a |\n|---|\nb\n{mark}\n"), 14 + n + 1)
    );
    assert_eq!(
        insert("```\nx\n```", 4, &a),
        change(format!("```\nx\n```\n{mark}\n"), 10 + n + 1)
    );
    assert_eq!(
        insert("x\n```\ny", 6, &a),
        change(format!("x\n{mark}\n```\ny"), 2 + n + 1)
    );
    let b = image("", 'b');
    assert_eq!(
        insert(&b, 3, &a),
        change(format!("{b}\n{mark}\n"), b.len() + 1 + n + 1)
    );
    // No hash, no image.
    assert_eq!(insert("abc", 1, "../x"), change("abc".to_string(), 1));
    assert_eq!(
        insert("abc", 1, &"A".repeat(64)),
        change("abc".to_string(), 1)
    );
}

#[test]
fn removing_an_image_takes_its_line_away() {
    let mark = image("x", 'a');
    assert_eq!(
        remove(&format!("a\n{mark}\nb"), 3),
        change("a\nb".to_string(), 2)
    );
    assert_eq!(remove(&format!("a\n{mark}"), 3), change("a".to_string(), 1));
    assert_eq!(
        remove(&format!("a\r\n{mark}"), 4),
        change("a".to_string(), 1)
    );
    assert_eq!(remove(&mark, 0), change(String::new(), 0));
    assert_eq!(remove("abc", 1), change("abc".to_string(), 1));
}

#[test]
fn an_image_moves_past_a_line_or_a_whole_block() {
    let mark = image("x", 'a');
    assert_eq!(
        move_up(&format!("a\n{mark}\nb"), 2),
        change(format!("{mark}\na\nb"), 0)
    );
    assert_eq!(
        move_down(&format!("a\n{mark}\nb"), 2),
        change(format!("a\nb\n{mark}"), 4)
    );
    // A table is passed whole, the line under it one of its rows.
    assert_eq!(
        move_down(&format!("{mark}\n| a |\n|---|\nb"), 0),
        change(format!("| a |\n|---|\nb\n{mark}"), 14)
    );
    assert_eq!(
        move_up(&format!("| a |\n|---|\n{mark}"), 12),
        change(format!("{mark}\n| a |\n|---|"), 0)
    );
    // Not past the top or the end, and not into a code block that runs to
    // the end of the text.
    let top = format!("{mark}\na");
    assert_eq!(move_up(&top, 0), change(top.clone(), 0));
    let last = format!("a\n{mark}");
    assert_eq!(move_down(&last, 2), change(last.clone(), 2));
    let open = format!("{mark}\n```\nx");
    assert_eq!(move_down(&open, 0), change(open.clone(), 0));
    assert_eq!(move_up("a\nb", 2), change("a\nb".to_string(), 2));
}
