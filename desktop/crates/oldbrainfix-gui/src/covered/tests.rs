use super::*;

#[test]
fn a_preview_shows_covered_words_as_dots() {
    let md = text_format::MARKDOWN;
    // Three dots, whatever its length.
    assert_eq!(screen_text(md, "pin ||1234|| ok"), "pin ••• ok");
    assert_eq!(screen_text(md, "**||my long pass||** x"), "••• x");
    // Beside a letter, the marks around it still flank.
    assert_eq!(screen_text(md, "a **b ||c||** d"), "a b ••• d");
    // Nothing is covered in a plain text, nor by bars that do not flank.
    assert_eq!(screen_text("plain", "pin ||1234||"), "pin ||1234||");
    assert_eq!(screen_text(md, "a || b"), "a || b");
    // As written, only the covered words change.
    assert_eq!(screen_source(md, "**pin** ||12||"), "**pin** •••");
    // As it reads, a dot for each character, the spaces kept.
    assert_eq!(dots("ab c"), "•• •");
}

#[test]
fn a_covered_span_holds_the_cursor_inside_its_marks() {
    let blocks = markdown::parsed("x ||abc|| y");
    let span = blocks
        .first()
        .and_then(|b| b.spans.iter().find(|s| s.kind == SpanKind::Covered));
    let Some(span) = span.map(|s| (s.content_start, s.content_end)) else {
        panic!("no covered span");
    };
    assert_eq!(span, (4, 7));
    assert!(holds(span, Some((4, 4))));
    assert!(holds(span, Some((4, 7))));
    assert!(holds(span, Some((7, 7))));
    assert!(!holds(span, Some((2, 2))));
    assert!(!holds(span, Some((0, 5))));
    assert!(!holds(span, None));
}
