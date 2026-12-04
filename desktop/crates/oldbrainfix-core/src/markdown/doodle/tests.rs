use super::*;
use crate::markdown::{self, Colour, Highlight, SpanKind, colour, highlight, link, toggle};

/// The byte offset of the first `needle` in `text`.
fn at(text: &str, needle: &str) -> usize {
    text.find(needle).unwrap_or(usize::MAX)
}

/// The words `anchor` hangs on in `text`.
fn words<'t>(text: &'t str, anchor: &Anchor) -> &'t str {
    slice(text, anchor.content_start, anchor.content_end)
}

/// The doodles of `text`, each as its kind and the words it hangs on.
fn drawn(text: &str) -> Vec<String> {
    all(text)
        .iter()
        .map(|d| match d {
            Doodle::Arrow { number, from, to } => {
                format!("{number}: {} -> {}", words(text, from), words(text, to))
            }
            Doodle::Ring { at } => format!("ring {}", words(text, at)),
        })
        .collect()
}

#[test]
fn a_doodle_hangs_on_the_words_of_its_span() {
    let text = "[Mama]{.from-1} calls\n[🧠 ü]{.ring} and [Papa]{.to-1}";
    assert_eq!(drawn(text), ["ring 🧠 ü", "1: Mama -> Papa"]);
    let doodles = all(text);
    let Some(Doodle::Arrow { from, to, .. }) = doodles.get(1) else {
        panic!("an arrow");
    };
    assert_eq!((from.start, from.content_start, from.line), (0, 1, 0));
    assert_eq!(from.end, at(text, " calls"));
    assert_eq!(to.line, 1);
    let blocks = markdown::parse(text);
    assert_eq!(blocks[0].spans[0].kind, SpanKind::Doodle);
    assert_eq!(SpanKind::Doodle.name(), "doodle");
    // Drawing only: the words alone everywhere else.
    assert_eq!(markdown::plain(text), "Mama calls\n🧠 ü and Papa");
    let html = markdown::html(text);
    assert_eq!(html, "<p>Mama calls<br>🧠 ü and Papa</p>\n");
    assert!(markdown::uses("[a]{.ring}"));
}

#[test]
fn a_span_holds_several_and_stands_in_any_format() {
    let text = "[**a** [b]{.red}]{.ring .from-2} ==[c]{.to-2}== [[d](https://x.org)]{.ring} \
                [[e]{.ring}](https://x.org)\n| [f]{.from-3} | g |\n|---|---|\n| [h]{.to-3} | i |";
    assert_eq!(
        drawn(text),
        [
            "ring **a** [b]{.red}",
            "2: **a** [b]{.red} -> c",
            "ring [d](https://x.org)",
            "ring e",
            "3: f -> h"
        ]
    );
    assert_eq!(
        markdown::autolinks("[https://x.org]{.ring}."),
        [(1, 14)],
        "a web address in one"
    );
}

#[test]
fn what_hangs_nothing_shows_as_written() {
    // Names it does not know, mixed with a colour, twice, or misspelt.
    for text in [
        "[x]{.Ring}",
        "[x]{.ring .ring}",
        "[x]{.red .ring}",
        "[x]{.ring.from-1}",
        "[x]{.from-0}",
        "[x]{.from-01}",
        "[x]{.to-10000}",
        "[x]{.from-}",
        "[x]{#a1}",
        "![x]{.ring}",
        "\\[x]{.ring}",
        "`[x]{.ring}`",
        "```\n[x]{.ring}\n```",
    ] {
        assert_eq!(drawn(text), Vec::<String>::new(), "{text:?}");
    }
    // Read as spans, but hanging nothing.
    for text in [
        "[ ]{.ring}",
        "[]{.from-1} [b]{.to-1}",
        "[a]{.from-4}",
        "[a]{.from-5 .to-5}",
    ] {
        assert_eq!(drawn(text), Vec::<String>::new(), "{text:?}");
    }
    assert_eq!(
        markdown::parse("[ ]{.ring}")[0].spans[0].kind,
        SpanKind::Doodle
    );
}

#[test]
fn the_first_of_each_end_counts() {
    // A copy pasted brings the same number again.
    let text = "[a]{.from-1} [b]{.to-1} [a]{.from-1} [c]{.to-1} [d]{.to-2} [e]{.from-2}";
    assert_eq!(drawn(text), ["1: a -> b", "2: e -> d"]);
}

#[test]
fn a_ring_goes_around_the_word_at_the_cursor_or_the_selection() {
    let ringed = |text: &str, s: usize, e: usize| ring(text, s, e).text;
    assert_eq!(ringed("call mum now", 6, 6), "call [mum]{.ring} now");
    assert_eq!(ringed("call mum now", 4, 9), "call [mum]{.ring} now");
    assert_eq!(ringed("- milk", 0, 6), "- [milk]{.ring}");
    assert_eq!(ringed("**mum**", 3, 3), "**[mum]{.ring}**");
    assert_eq!(ringed("**mum**", 0, 7), "[**mum**]{.ring}");
    assert_eq!(ringed("see #garten", 6, 6), "see [#garten]{.ring}");
    assert_eq!(ringed("[mum]{.from-1}", 2, 2), "[mum]{.from-1 .ring}");
    assert_eq!(ringed("[mum]{ .red }", 2, 2), "[[mum]{.ring}]{ .red }");
    assert_eq!(
        ringed("| a | b |\n|---|---|", 2, 2),
        "| [a]{.ring} | b |\n|---|---|"
    );
    let change = ring("call mum now", 6, 6);
    assert_eq!((change.start, change.end), (7, 7));
    // Nothing to hang on, or a ring there already.
    for (text, s, e) in [
        ("a  b", 2, 2),
        ("[mum]{.ring}", 2, 2),
        ("one\ntwo", 0, 7),
        ("a **b c** d", 0, 5),
        ("`code` x", 2, 2),
        ("```\nx\n```", 4, 4),
        ("see https://x.org/a now", 6, 6),
        ("#garten", 2, 4),
        ("\\*y", 1, 3),
        ("12. x", 1, 1),
        ("| a | b |\n|---|---|", 2, 6),
        ("| a | b |\n|---|---|", 12, 12),
    ] {
        assert_eq!(ringed(text, s, e), text, "{text:?} {s}..{e}");
    }
}

#[test]
fn an_arrow_takes_the_lowest_free_number() {
    let text = "Mama calls Papa";
    let change = arrow(text, (1, 1), (12, 12));
    assert_eq!(change.text, "[Mama]{.from-1} calls [Papa]{.to-1}");
    assert_eq!(drawn(&change.text), ["1: Mama -> Papa"]);
    assert_eq!(
        arrow(text, (12, 12), (1, 1)).text,
        "[Mama]{.to-1} calls [Papa]{.from-1}"
    );
    assert_eq!(
        arrow("[a]{.from-1} [b]{.to-1} c d", (24, 24), (26, 26)).text,
        "[a]{.from-1} [b]{.to-1} [c]{.from-2} [d]{.to-2}"
    );
    assert_eq!(
        arrow("[a]{.from-2} b c", (13, 13), (15, 15)).text,
        "[a]{.from-2} [b]{.from-1} [c]{.to-1}"
    );
    assert_eq!(
        arrow("[a]{.ring} b", (1, 1), (11, 11)).text,
        "[a]{.ring .from-1} [b]{.to-1}"
    );
    assert_eq!(arrow("ab", (0, 1), (1, 2)).text, "[a]{.from-1}[b]{.to-1}");
    assert_eq!(
        arrow("a\n| b |\n|---|", (0, 0), (4, 4)).text,
        "[a]{.from-1}\n| [b]{.to-1} |\n|---|"
    );
    for (text, from, to) in [
        ("a b", (0, 0), (1, 1)),
        ("a b", (0, 3), (2, 2)),
        ("a `b`", (0, 0), (3, 3)),
        ("a\nb", (0, 3), (2, 2)),
        ("a  b", (2, 2), (3, 3)),
    ] {
        assert_eq!(arrow(text, from, to).text, text, "{text:?}");
    }
}

#[test]
fn removing_one_leaves_the_words_and_the_others() {
    let text = "[a]{.ring .from-1} [b]{.to-1}";
    let doodles = all(text);
    assert_eq!(drawn(text), ["ring a", "1: a -> b"]);
    let ring = &doodles[0];
    let arrow = &doodles[1];
    assert_eq!(remove(text, ring).text, "[a]{.from-1} [b]{.to-1}");
    let change = remove(text, arrow);
    assert_eq!(change.text, "[a]{.ring} b");
    assert_eq!((change.start, change.end), (1, 1));
    assert_eq!(remove("[a]{ .ring }", &all("[a]{ .ring }")[0]).text, "a");
    // Nested: the inner one goes, the outer stays.
    let nested = "[[c]{.ring}]{.from-1} [d]{.to-1}";
    let doodles = all(nested);
    assert_eq!(drawn(nested), ["ring c", "1: [c]{.ring} -> d"]);
    assert_eq!(remove(nested, &doodles[0]).text, "[c]{.from-1} [d]{.to-1}");
    assert_eq!(remove(nested, &doodles[1]).text, "[c]{.ring} d");
    // One the text no longer has changes nothing.
    assert_eq!(remove("x", arrow).text, "x");
}

#[test]
fn the_format_bar_keeps_the_doodles() {
    let text = "[Mama]{.ring} calls [Papa]{.to-1} [x]{.from-1}";
    let kept = |changed: &str| {
        assert_eq!(drawn(changed).len(), 2, "{changed:?}");
    };
    let bold = toggle(text, 2, 2, SpanKind::Bold).map(|c| c.text);
    assert_eq!(
        bold.as_deref().ok(),
        Some("[**Mama**]{.ring} calls [Papa]{.to-1} [x]{.from-1}")
    );
    kept(bold.as_deref().unwrap_or_default());
    let whole = toggle(text, 0, 13, SpanKind::Bold).map(|c| c.text);
    assert_eq!(
        whole.as_deref().ok(),
        Some("**[Mama]{.ring}** calls [Papa]{.to-1} [x]{.from-1}")
    );
    kept(whole.as_deref().unwrap_or_default());
    let code = toggle(text, 2, 2, SpanKind::Code).map(|c| c.text);
    kept(code.as_deref().unwrap_or_default());
    let under = toggle(text, 2, 2, SpanKind::Underline).map(|c| c.text);
    assert_eq!(
        under.as_deref().ok(),
        Some("[++Mama++]{.ring} calls [Papa]{.to-1} [x]{.from-1}")
    );
    kept(under.as_deref().unwrap_or_default());
    assert_eq!(
        drawn("++[a]{.ring}++ [++b++]{.ring} **[c]{.from-1}** [~~d~~]{.to-1}"),
        ["ring a", "ring ++b++", "1: c -> ~~d~~"]
    );
    let red = colour(text, 2, 2, Some(Colour::Red)).text;
    assert_eq!(
        red,
        "[[Mama]{.red}]{.ring} calls [Papa]{.to-1} [x]{.from-1}"
    );
    kept(&red);
    kept(&highlight(text, 23, 23, Some(Highlight::Green)).text);
    kept(&link(text, 23, 23, "https://x.org").text);
    assert!(toggle(text, 2, 2, SpanKind::Doodle).is_err());
}
