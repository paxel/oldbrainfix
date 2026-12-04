//! Covered text, `||secret||` (obf-1190, ADR 0062), the same cases as the
//! Dart core's `markdown_covered_test.dart`.

use super::*;

/// `spans` as a short string, as the Dart core's test writes them.
fn tree(spans: &[Span]) -> String {
    spans
        .iter()
        .map(|s| match s.kind {
            SpanKind::Text => format!("\"{}\"", s.text),
            SpanKind::Code => format!("code\"{}\"", s.text),
            SpanKind::Link => format!("link<{}>({})", s.url, tree(&s.children)),
            _ => format!("{}({})", s.kind.name(), tree(&s.children)),
        })
        .collect::<Vec<_>>()
        .join(" ")
}

fn line(text: &str) -> String {
    tree(&parse(text)[0].spans)
}

/// Whether any part of `spans`, or of the parts inside them, is covered.
fn covers(spans: &[Span]) -> bool {
    spans
        .iter()
        .any(|s| s.kind == SpanKind::Covered || covers(&s.children))
}

fn change(text: &str, start: usize, end: usize) -> Change {
    Change {
        text: text.to_string(),
        start,
        end,
    }
}

// ------------------------------------------------------------ Reading

#[test]
fn covered_text_is_two_bars_on_both_sides() {
    let text = "||pw|| a ||🧠 ü||";
    assert_eq!(line(text), "covered(\"pw\") \" a \" covered(\"🧠 ü\")");
    let pw = &parse(text)[0].spans[0];
    assert_eq!(
        (pw.start, pw.content_start, pw.content_end, pw.end),
        (0, 2, 4, 6)
    );
    assert_eq!(SpanKind::Covered.name(), "covered");
}

#[test]
fn it_holds_the_formats_of_a_line_and_they_hold_it() {
    assert_eq!(
        line("||**b** [c]{.red} ==d==||"),
        "covered(bold(\"b\") \" \" styled(\"c\") \" \" highlight(\"d\"))"
    );
    assert_eq!(
        line("**||a||** [||b||](https://x.org) ==||c||=="),
        "bold(covered(\"a\")) \" \" link<https://x.org>(covered(\"b\")) \" \" \
         highlight(covered(\"c\"))"
    );
}

#[test]
fn bars_that_do_not_flank_or_not_two_of_them_show_as_written() {
    for text in [
        "a || b", "|x|", "|||x|||", "||||", "\\||x||", "`||x||`", "|| x||", "||x ||", "a||b",
    ] {
        assert!(!covers(&parse(text)[0].spans), "{text:?}");
    }
    assert!(!uses("a || b"));
    assert!(!uses("\\||x||"));
}

#[test]
fn a_pair_that_flanks_between_words_covers_what_lies_between() {
    assert_eq!(line("x||y and y||z"), "\"x\" covered(\"y and y\") \"z\"");
    assert_eq!(line("||a||b||"), "covered(\"a\") \"b||\"");
}

#[test]
fn a_table_splits_its_lines_at_every_bar_so_none_is_covered() {
    let text = "| a | b |\n|---|---|\n| ||c|| | d |\n\
                | \\|\\|e\\|\\| | f |\n||g||\n\n||h||";
    let blocks = parse(text);
    for b in &blocks[..5] {
        assert_eq!(b.kind, BlockKind::Table, "{}", b.line);
        assert!(!covers(&b.spans), "{}", b.line);
    }
    let table = blocks[0].table.as_ref();
    assert_eq!(table.map(|t| t.rows.len()), Some(4));
    assert_eq!(
        table.map(|t| t.rows[2].cells[0].visible()),
        Some("||e||".to_string())
    );
    assert_eq!(
        table.map(|t| t.rows[3].cells[1].visible()),
        Some("g".to_string())
    );
    assert_eq!(
        blocks.last().map(|b| tree(&b.spans)),
        Some("covered(\"h\")".to_string())
    );
}

// ------------------------------------------------------ As plain text

#[test]
fn the_visible_text_has_its_words_search_and_the_ai_with_it() {
    assert_eq!(plain("pin ||1234|| ok"), "pin 1234 ok");
    assert!(uses("pin ||1234|| ok"));
}

#[test]
fn the_html_holds_its_words_in_a_span_not_covered() {
    assert_eq!(
        html("a ||b **c**|| d"),
        "<p>a <span>b <strong>c</strong></span> d</p>\n"
    );
}

#[test]
fn a_plain_text_escaped_holds_no_covered_text() {
    let text = "||x|| a||b";
    let escaped = escape(text);
    assert_eq!(escaped, "\\|\\|x\\|\\| a\\|\\|b");
    assert_eq!(plain(&escaped), text);
    assert!(!uses(&escaped));
}

#[test]
fn its_closing_bars_typed_are_a_shortcut() {
    assert!(shortcut_at("||pw||", 6));
    assert!(!shortcut_at("||pw||", 5));
    assert!(!shortcut_at("||pw|", 5));
}

// ------------------------------------------------------- On the screen

#[test]
fn covered_text_reads_as_three_dots_whatever_its_length() {
    assert_eq!(COVERED_MASK, "•••");
    assert_eq!(screen_text("pin ||1234|| ok"), "pin ••• ok");
    assert_eq!(screen_text("**||my long pass||** x"), "••• x");
    assert_eq!(screen_text("a **b ||c||** d"), "a b ••• d");
    assert_eq!(screen_text("||a1|| and **||b2||**"), "••• and •••");
    assert_eq!(screen_text("# ||h||\n- ||i||"), "•••\n•••");
}

#[test]
fn what_covers_nothing_reads_as_the_visible_text() {
    for text in [
        "a || b",
        "`||x||` y",
        "\\||x||",
        "pin ||1234|| ok\n| a | b |\n|---|---|\n| ||c|| | d |",
    ] {
        assert_eq!(
            screen_text(text),
            plain(text).replace("1234", "•••"),
            "{text:?}"
        );
    }
}

#[test]
fn only_a_formatted_text_covers() {
    use crate::text_format::{self, CODE, MARKDOWN, PLAIN};
    assert_eq!(text_format::screen(PLAIN, "pin ||1"), "pin ||1");
    assert_eq!(text_format::screen(MARKDOWN, "pin ||1234||"), "pin •••");
    assert_eq!(text_format::screen(CODE, "||x||"), "||x||");
}

#[test]
fn a_notes_name_and_calendar_entry_cover_it_search_does_not() -> Result<()> {
    let store = crate::store::tests::store();
    let note = crate::notes::Notes::new(&store).capture_as(
        "PIN ||1234||\nfor the bank",
        crate::text_format::MARKDOWN,
        None,
        None,
    )?;
    assert_eq!(note.screen_text(), "PIN •••\nfor the bank");
    assert_eq!(note.shown_name(), "PIN •••\nfor the bank");
    assert_eq!(note.calendar_text(), "PIN •••\nfor the bank");
    assert_eq!(note.visible_text(), "PIN 1234\nfor the bank");
    let found = crate::search::Search::new(&store).notes("1234", None)?;
    assert_eq!(
        found.iter().map(|n| n.id.as_str()).collect::<Vec<_>>(),
        [note.id.as_str()]
    );
    Ok(())
}

// ------------------------------------------------------------ Editing

#[test]
fn a_cursor_covers_the_word_or_uncovers_it() -> Result<()> {
    assert_eq!(
        toggle("buy milk now", 5, 5, SpanKind::Covered)?,
        change("buy ||milk|| now", 7, 7)
    );
    assert_eq!(
        toggle("buy ||milk|| now", 7, 7, SpanKind::Covered)?,
        change("buy milk now", 5, 5)
    );
    assert_eq!(toggle("", 0, 0, SpanKind::Covered)?, change("||||", 2, 2));
    Ok(())
}

#[test]
fn a_selection_of_covered_lines_uncovers_them() -> Result<()> {
    assert_eq!(
        toggle("||a||\n||b||", 0, 11, SpanKind::Covered)?,
        change("a\nb", 0, 3)
    );
    Ok(())
}

#[test]
fn the_lines_of_a_table_stay_as_they_are() -> Result<()> {
    let table = "| a | b |\n|---|---|\n| c | d |";
    assert_eq!(toggle(table, 22, 22, SpanKind::Covered)?.text, table);
    assert_eq!(
        toggle(table, 0, table.len(), SpanKind::Covered)?.text,
        table
    );
    // Bold goes into a cell, as before.
    assert_eq!(
        toggle(table, 22, 22, SpanKind::Bold)?.text,
        "| a | b |\n|---|---|\n| **c** | d |"
    );
    // A line above the table gets it, the table's lines not.
    assert_eq!(
        toggle("x\n| a | b |\n|---|---|", 0, 21, SpanKind::Covered)?.text,
        "||x||\n| a | b |\n|---|---|"
    );
    Ok(())
}
