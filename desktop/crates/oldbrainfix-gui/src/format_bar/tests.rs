use super::*;

#[test]
fn an_address_without_a_scheme_gets_the_one_it_reads_as() {
    assert_eq!(address(" ann@example.org "), "mailto:ann@example.org");
    assert_eq!(address("example.org/a@b"), "https://example.org/a@b");
    assert_eq!(address("example.org"), "https://example.org");
    assert_eq!(address("https://example.org"), "https://example.org");
    assert_eq!(address("  "), "");
}

#[test]
fn the_buttons_work_on_the_word_or_the_line_at_the_cursor() {
    let bold = change(Format::Bold, "buy milk", (5, 5));
    assert_eq!(bold.map(|c| c.text).as_deref(), Some("buy **milk**"));
    let list = change(Format::Line(Some(BlockKind::Bullet)), "milk", (0, 0));
    assert_eq!(list.map(|c| c.text).as_deref(), Some("- milk"));
    assert_eq!(change(Format::Link, "milk", (0, 0)), None);
    assert_eq!(change(Format::Table, "milk", (0, 0)), None);
    let marked = change(Format::Mark, "Pack\nPassport", (7, 7));
    assert_eq!(
        marked,
        Some(Change {
            text: "Pack\nPa☐ssport".into(),
            start: 10,
            end: 10,
        })
    );
}

#[test]
fn a_button_shows_the_format_at_the_cursor() {
    let text = "## Shop **milk**";
    let at = At::of(text, (11, 11), true);
    assert!(at.holds(Format::Line(None)));
    assert_eq!(at.kind, Some(BlockKind::Heading2));
    assert!(at.holds(Format::Bold));
    assert!(!at.holds(Format::Italic));
    assert_eq!(At::of(text, (11, 11), false), At::default());
    let table = At::of("| a | b |\n| --- | --- |", (2, 2), true);
    assert!(table.holds(Format::Table));
    assert!(!at.holds(Format::Table));
    let link = At::of("[a](https://x.org)", (1, 1), true);
    assert_eq!(link.url.as_deref(), Some("https://x.org"));
}

#[test]
fn the_bar_shows_the_colour_and_the_size_at_the_cursor() {
    let text = "a [b [c]{.blue} d]{.red .large}";
    let inner = At::of(text, (7, 7), true);
    assert_eq!(inner.colour, Some(Colour::Blue));
    assert_eq!(inner.size, Some(Size::Large));
    assert!(inner.holds(Format::Colour(None)));
    assert!(inner.holds(Format::Size(None)));
    let outer = At::of(text, (4, 4), true);
    assert_eq!(outer.colour, Some(Colour::Red));
    for at in [(0, 0), (7, 7), (4, 4)] {
        assert_eq!(
            (At::of(text, at, true).colour, At::of(text, at, true).size),
            markdown::style_at(text, at.0, at.1),
            "{at:?}"
        );
    }
    let plain = At::of(text, (0, 0), true);
    assert!(!plain.holds(Format::Colour(None)));
    assert!(!plain.holds(Format::Size(None)));
    assert!(At::of("++a++", (2, 2), true).holds(Format::Underline));
}

#[test]
fn a_colour_or_a_size_that_changes_nothing_is_no_change() {
    assert_eq!(change(Format::Colour(None), "buy milk", (0, 0)), None);
    assert_eq!(change(Format::Size(None), "buy milk", (0, 0)), None);
    let red = change(Format::Colour(Some(Colour::Red)), "buy milk", (5, 5));
    assert_eq!(red.map(|c| c.text).as_deref(), Some("buy [milk]{.red}"));
    let large = change(Format::Size(Some(Size::Large)), "buy milk", (0, 0));
    assert_eq!(large.map(|c| c.text).as_deref(), Some("[buy]{.large} milk"));
    let under = change(Format::Underline, "buy milk", (5, 5));
    assert_eq!(under.map(|c| c.text).as_deref(), Some("buy ++milk++"));
}

#[test]
fn the_bar_shows_the_highlight_at_the_cursor() {
    let text = "a ==b ==c=={.green} d== e";
    for at in [(0, 0), (4, 4), (9, 9), (5, 9)] {
        assert_eq!(
            At::of(text, at, true).highlight,
            markdown::highlight_at(text, at.0, at.1),
            "{at:?}"
        );
    }
    let inner = At::of(text, (9, 9), true);
    assert_eq!(inner.highlight, Some(Highlight::Green));
    assert!(inner.holds(Format::Highlight(None)));
    assert_eq!(
        At::of(text, (4, 4), true).highlight,
        Some(Highlight::Yellow)
    );
    assert!(!At::of(text, (0, 0), true).holds(Format::Highlight(None)));
}

#[test]
fn a_highlight_that_changes_nothing_is_no_change() {
    assert_eq!(change(Format::Highlight(None), "buy milk", (0, 0)), None);
    let yellow = change(
        Format::Highlight(Some(Highlight::Yellow)),
        "buy milk",
        (5, 5),
    );
    assert_eq!(yellow.map(|c| c.text).as_deref(), Some("buy ==milk=="));
    let green = change(
        Format::Highlight(Some(Highlight::Green)),
        "buy milk",
        (0, 0),
    );
    assert_eq!(
        green.map(|c| c.text).as_deref(),
        Some("==buy=={.green} milk")
    );
    let off = change(Format::Highlight(None), "buy ==milk==", (7, 7));
    assert_eq!(off.map(|c| c.text).as_deref(), Some("buy milk"));
}

#[test]
fn ring_rings_the_word_and_takes_its_ring_off_again() {
    let ringed = change(Format::Ring, "buy milk", (5, 5));
    assert_eq!(
        ringed.as_ref().map(|c| c.text.as_str()),
        Some("buy [milk]{.ring}")
    );
    let at = ringed.map_or((0, 0), |c| (c.start, c.end));
    assert!(At::of("buy [milk]{.ring}", at, true).holds(Format::Ring));
    assert!(!At::of("buy [milk]{.ring}", (1, 1), true).holds(Format::Ring));
    assert!(!At::of("buy [milk]{.from-1}", (6, 6), true).holds(Format::Ring));
    let off = change(Format::Ring, "buy [milk]{.ring}", (7, 7));
    assert_eq!(off.map(|c| c.text).as_deref(), Some("buy milk"));
    // The arrow's steps are the field's.
    assert_eq!(change(Format::Arrow, "buy milk", (0, 0)), None);
    assert_eq!(change(Format::ArrowEnd, "buy milk", (0, 0)), None);
}

#[test]
fn the_line_kind_is_the_one_the_lines_touched_share() {
    let text = "- milk\n- eggs\n## Shop\nbread";
    let both = At::of(text, (2, 9), true);
    assert_eq!((both.kind, both.mixed), (Some(BlockKind::Bullet), false));
    let mixed = At::of(text, (2, 17), true);
    assert!(mixed.mixed);
    // A selection ending right at a line's start leaves that line out.
    let up_to = At::of(text, (0, 14), true);
    assert_eq!((up_to.kind, up_to.mixed), (Some(BlockKind::Bullet), false));
    let plain = At::of(text, (24, 24), true);
    assert_eq!((plain.kind, plain.mixed), (None, false));
    assert!(!plain.holds(Format::Line(None)));
    // A code block's lines take no kind; an empty text's line does.
    let code = At::of("```\nx\n```", (4, 4), true);
    assert!(code.kindless);
    assert!(!At::of("", (0, 0), true).kindless);
}

#[test]
fn a_line_kind_is_put_on_every_line_and_never_takes_itself_off() {
    let bullets = Format::Line(Some(BlockKind::Bullet));
    let both = change(bullets, "milk\neggs", (0, 9));
    assert_eq!(both.map(|c| c.text).as_deref(), Some("- milk\n- eggs"));
    assert_eq!(change(bullets, "- milk\n- eggs", (0, 13)), None);
    let mixed = change(bullets, "- milk\n# eggs", (0, 13));
    assert_eq!(mixed.map(|c| c.text).as_deref(), Some("- milk\n- eggs"));
    let normal = change(Format::Line(None), "- milk\n## eggs", (0, 14));
    assert_eq!(normal.map(|c| c.text).as_deref(), Some("milk\neggs"));
    assert_eq!(change(Format::Line(None), "milk", (0, 0)), None);
    let numbers = change(Format::Line(Some(BlockKind::Numbered)), "- a\n- b", (0, 7));
    assert_eq!(numbers.map(|c| c.text).as_deref(), Some("1. a\n2. b"));
}

#[test]
fn cover_wraps_the_word_and_leaves_a_table_as_it_is() {
    let covered = change(Format::Cover, "pin 1234", (5, 5));
    assert_eq!(covered.map(|c| c.text).as_deref(), Some("pin ||1234||"));
    assert!(At::of("pin ||1234||", (8, 8), true).holds(Format::Cover));
    assert!(!At::of("pin ||1234||", (1, 1), true).holds(Format::Cover));
    let off = change(Format::Cover, "pin ||1234||", (8, 8));
    assert_eq!(off.map(|c| c.text).as_deref(), Some("pin 1234"));
    let table = "| a | b |\n|---|---|\n| 1 | 2 |";
    assert_eq!(change(Format::Cover, table, (22, 22)), None);
}
