// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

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

#[test]
fn the_line_of_an_offset_counts_every_line_break_once() {
    let text = "a\r\nb\rc\nd";
    assert_eq!(
        (0..=text.len())
            .map(|i| line_at(text, i))
            .collect::<Vec<_>>(),
        [0, 0, 0, 1, 1, 2, 2, 3, 3]
    );
    assert_eq!(line_at("a\nb", 99), 1);
    assert_eq!(line_at("", 0), 0);
    assert_eq!(line_at("a\n", 2), 1);
    // An offset inside a character is taken as it comes.
    assert_eq!(line_at("☐\n☐", 1), 0);
}

#[test]
fn each_format_is_a_part_of_its_line_its_source_where_it_lies() {
    let text = "**bold** *it* ~~gone~~ `co de` [site](https://x.org)";
    assert_eq!(
        line(text),
        "bold(\"bold\") \" \" italic(\"it\") \" \" strike(\"gone\") \" \" code\"co de\" \
         \" \" link<https://x.org>(\"site\")"
    );
    let spans = &parse(text)[0].spans;
    let link = &spans[spans.len() - 1];
    assert_eq!(&text[spans[0].start..spans[0].end], "**bold**");
    assert_eq!(&text[link.content_end..link.end], "](https://x.org)");
    assert_eq!(line("***x***"), "italic(bold(\"x\"))");
    assert_eq!(line("2 * 3 * 4"), "\"2 * 3 * 4\"");
    assert_eq!(line("snake_case_name"), "\"snake_case_name\"");
    assert_eq!(line("[a [b](c)](d)"), "link<d>(\"a [b](c)\")");
    assert_eq!(line("![photo](u)"), "\"![photo](u)\"");
}

#[test]
fn offsets_are_bytes_and_never_split_a_character() {
    let text = "ü **ö** 🧠";
    let bold = &parse(text)[0].spans[1];
    assert_eq!((bold.start, bold.end), (3, 9));
    assert_eq!(word_at(text, 1), (0, 2));
    // Inside a character, the offset goes back to its start.
    assert_eq!(word_at("🧠x", 2), (0, 0));
    assert_eq!(word_at("🧠x", 4), (4, 5));
    let change = toggle("ü", 1, 1, SpanKind::Bold).ok();
    assert_eq!(change.map(|c| c.text), Some("**ü**".to_string()));
    assert!(toggle("x", 0, 1, SpanKind::Link).is_err());
}

#[test]
fn a_plain_text_escaped_reads_as_itself() {
    for text in [
        "# x\n1. y\n* z\n> q",
        "**b** `c` [l](u) ~~s~~ snake_case #my_tag \\* \\",
        "ü_ü _ü 🧠~~",
        "| a | b |\n|---|:-:|\n| c | d |",
        "- | -\n|-|\nx",
    ] {
        let escaped = escape(text);
        assert_eq!(plain(&escaped), text, "{escaped}");
        assert!(!uses(&escaped), "{escaped}");
    }
}

#[test]
fn a_tag_in_code_or_in_a_links_destination_is_no_tag() {
    let text = "#a `#b` [#c](https://x.org/#d) #e\n# Heading #f";
    let found: Vec<String> = tags(text).into_iter().map(|t| t.tag).collect();
    assert_eq!(found, ["#a", "#c", "#e", "#f"]);
    // As plain text all count.
    assert_eq!(text_tags::find(text).len(), 5);
}

#[test]
fn a_tag_inside_a_web_address_is_no_tag() {
    let text = "see https://x.org/?#frag and #a";
    let tags_of =
        |found: Vec<FoundTag>| -> Vec<String> { found.into_iter().map(|t| t.tag).collect() };
    assert_eq!(tags_of(text_tags::find(text)), ["#frag", "#a"]);
    assert_eq!(tags_of(plain_tags(text)), ["#a"]);
    assert_eq!(tags_of(tags(text)), ["#a"]);
}

fn plain_links(text: &str) -> Vec<&str> {
    plain_autolinks(text)
        .into_iter()
        .map(|(s, e)| &text[s..e])
        .collect()
}

#[test]
fn a_bare_http_or_https_address_is_one_in_any_case() {
    assert_eq!(
        plain_links("see https://x.org/a?b=1 and HTTP://y.de now"),
        ["https://x.org/a?b=1", "HTTP://y.de"]
    );
    assert!(plain_links("www.x.org ftp://x.org mailto:a@x.org https:// x").is_empty());
    assert!(plain_links("xhttps://x.org 1https://x.org").is_empty());
    assert_eq!(plain_links("(https://x.org)"), ["https://x.org"]);
}

#[test]
fn a_web_address_ends_as_githubs_autolinks_end() {
    assert_eq!(
        plain_links("https://x.org. https://x.org/a, https://x.org/b:;!?"),
        ["https://x.org", "https://x.org/a", "https://x.org/b"]
    );
    assert_eq!(
        plain_links("(see https://x.org/a_(b)) and https://x.org/c)."),
        ["https://x.org/a_(b)", "https://x.org/c"]
    );
    assert_eq!(
        plain_links("<https://x.org>\nhttps://y.org\u{a0}z https://z.org\u{3000}"),
        ["https://x.org", "https://y.org", "https://z.org"]
    );
    assert_eq!(plain_links("https://x.org/a.b.c"), ["https://x.org/a.b.c"]);
    assert_eq!(
        plain_links("https://x.org\u{202f}https://y.org\u{2028}"),
        ["https://x.org", "https://y.org"]
    );
}

#[test]
fn a_formatted_text_has_no_web_address_in_code_a_code_block_or_a_link() {
    let text = "`https://a.org` [https://b.org](https://c.org) **https://d.org** \
                *https://e.org*, https://f.org\\_x\n```\nhttps://g.org\n```\n\
                | https://h.org | b |\n|---|---|";
    let found: Vec<&str> = autolinks(text)
        .into_iter()
        .map(|(s, e)| &text[s..e])
        .collect();
    assert_eq!(
        found,
        [
            "https://d.org",
            "https://e.org",
            "https://f.org",
            "https://h.org"
        ]
    );
    assert_eq!(plain_links(text).len(), 7);
}

#[test]
fn only_a_web_or_e_mail_address_or_an_app_link_is_opened() {
    assert!(may_open("HTTPS://x.org") && may_open("mailto:a@x.org"));
    assert!(may_open("oldbrainfix://settings/backups"));
    assert_eq!(
        html("[Backups](oldbrainfix://settings/backups)"),
        "<p>Backups</p>\n"
    );
    assert_eq!(
        link_labelled(
            "go ",
            3,
            3,
            "oldbrainfix://unsorted",
            Some("Unsorted [all]")
        )
        .text,
        "go [Unsorted \\[all\\]](oldbrainfix://unsorted)"
    );
    for url in [
        "oldbrainfix://x",
        "oldbrainfix://file/../a",
        "javascript:x",
        "file:///etc",
        "intent://x",
        "x.org",
        "ʜttps://x",
    ] {
        assert!(!may_open(url), "{url}");
    }
}

#[test]
fn html_groups_lines_escapes_and_links_only_what_may_open() {
    assert_eq!(
        html("one\ntwo\n\n  \nthree\n> a\n> **b**\n- a\n  - b\n  1. c\n- d\n\n3. f\n# H"),
        "<p>one<br>two</p>\n<p>three</p>\n<blockquote>a<br><strong>b</strong></blockquote>\n\
         <ul><li>a<ul><li>b</li></ul><ol><li>c</li></ol></li><li>d</li></ul>\n\
         <ol start=\"3\"><li>f</li></ol>\n<h1>H</h1>\n"
    );
    assert_eq!(
        html("<b>&</b> 'q' `<i>` [w](https://x.org/?a&b) [no](javascript:x)"),
        "<p>&lt;b&gt;&amp;&lt;/b&gt; &#39;q&#39; <code>&lt;i&gt;</code> \
         <a href=\"https://x.org/?a&amp;b\">w</a> no</p>\n"
    );
    assert_eq!(
        html("<!-- first column headings -->\n| A | B |\n|:-:|--:|\n| x | **y** |"),
        "<table><thead><tr><th align=\"center\">A</th><th align=\"right\">B</th></tr></thead>\
         <tbody><tr><th align=\"center\">x</th><td align=\"right\"><strong>y</strong></td></tr>\
         </tbody></table>\n"
    );
    assert_eq!(html(""), "");
}

/// The bytes of `text` from where `from` starts to where `to` ends.
fn between(text: &str, from: &str, to: &str) -> (usize, usize) {
    let start = text.find(from).unwrap_or_default();
    let end = text.find(to).map_or(text.len(), |at| at + to.len());
    (start, end)
}

#[test]
fn html_part_of_whole_lines_writes_them_as_html_does() {
    let text = "# H\none\ntwo\n- a\n  - b\n> q";
    assert_eq!(
        html_part(text, between(text, "one", "two")),
        "<p>one<br>two</p>\n"
    );
    assert_eq!(
        html_part(text, between(text, "two", "b")),
        "<p>two</p>\n<ul><li>a<ul><li>b</li></ul></li></ul>\n"
    );
    assert_eq!(html_part(text, (0, text.len())), html(text));
}

#[test]
fn html_part_keeps_the_formats_of_the_words_selected() {
    let text = "Buy **fresh milk** at [the shop](https://shop.example.org)\n- eggs\n- bread";
    assert_eq!(
        html_part(text, between(text, "fresh", "eggs")),
        "<p><strong>fresh milk</strong> at <a href=\"https://shop.example.org\">the shop</a></p>\n\
         <ul><li>eggs</li></ul>\n"
    );
    // Cut inside a word, inside its bold.
    let text = "a **bold** b";
    assert_eq!(
        html_part(text, between(text, "ld", "ld")),
        "<p><strong>ld</strong></p>\n"
    );
    // Nothing touched, nothing written.
    assert_eq!(html_part("a\nb", (1, 1)), "");
}

#[test]
fn html_part_cuts_a_code_block_and_keeps_a_table_s_rows_touched() {
    let text = "```\nalpha\nbeta\n```";
    assert_eq!(
        html_part(text, between(text, "pha", "be")),
        "<pre><code>pha\nbe\n</code></pre>\n"
    );
    let text = "| A | B |\n|---|---|\n| x | y |\n| z | w |";
    assert_eq!(
        html_part(text, between(text, "z", "w")),
        "<table><tbody><tr><td>z</td><td>w</td></tr></tbody></table>\n"
    );
}

// ------------------------------------------------------ Code blocks

/// The kinds of the lines of `text`, `c` for a code block's.
fn kinds(text: &str) -> String {
    parse(text)
        .iter()
        .map(|b| match b.kind {
            BlockKind::Code => 'c',
            kind => kind.name().chars().next().unwrap_or('?'),
        })
        .collect()
}

/// The content lines of the code blocks of `text`.
fn content(text: &str) -> Vec<&str> {
    parse(text)
        .iter()
        .filter(|b| b.code.as_ref().is_some_and(|c| !c.is_fence(b.line)))
        .map(|b| slice(text, b.start, b.end))
        .collect()
}

fn code_of(text: &str, line: usize) -> Option<Arc<CodeBlock>> {
    parse(text).get(line).and_then(|b| b.code.clone())
}

#[test]
fn a_fence_of_backticks_or_tildes_holds_lines_read_as_nothing() -> Result<()> {
    let text = "```\n# no *heading*\n- ☐ `x` [a](b)\n```\nafter";
    assert_eq!(kinds(text), "ccccp");
    let blocks = parse(text);
    let code = blocks[0]
        .code
        .clone()
        .ok_or(Error::Invalid("no block".into()))?;
    assert_eq!((code.first_line, code.last_line, code.closed), (0, 3, true));
    assert_eq!(
        (code.fence.as_str(), code.info.as_str(), code.language()),
        ("```", "", "")
    );
    assert_eq!(
        slice(text, code.start, code.end),
        "```\n# no *heading*\n- ☐ `x` [a](b)\n```"
    );
    assert_eq!(tree(&blocks[1].spans), "\"# no *heading*\"");
    assert_eq!(tree(&blocks[2].spans), "\"- ☐ `x` [a](b)\"");
    assert!(blocks[0].spans.is_empty() && blocks[3].spans.is_empty());
    assert!(blocks[4].code.is_none());
    assert_eq!(kinds("~~~\n**x**\n~~~"), "ccc");
    assert_eq!(
        code_of("~~~~ x", 0).map(|c| c.fence.clone()).as_deref(),
        Some("~~~~")
    );
    assert_eq!(kinds("``\nx\n``"), "ppp");
    assert_eq!(kinds("``` a`b\nx"), "pp");
    Ok(())
}

#[test]
fn the_closing_fence_is_of_the_same_character_and_at_least_as_long() {
    let four = "````\n```\nx\n````\ny";
    assert_eq!(kinds(four), "ccccp");
    assert_eq!(content(four), ["```", "x"]);
    assert_eq!(kinds("```\nx\n`````\ny"), "cccp");
    assert_eq!(code_of("```\nx\n`````\ny", 0).map(|c| c.last_line), Some(2));
    assert_eq!(content("~~~\n```\n~~~"), ["```"]);
    assert_eq!(content("```\n~~~\n```"), ["~~~"]);
    assert_eq!(kinds("```\n~~~\n```\n~~~"), "cccc");
    assert_eq!(
        code_of("```\n~~~\n```\n~~~", 3).map(|c| c.first_line),
        Some(3)
    );
    let nested = "`````\n````\n```\nx\n```\n````\n`````\nz";
    assert_eq!(kinds(nested), "cccccccp");
    assert_eq!(content(nested), ["````", "```", "x", "```", "````"]);
}

#[test]
fn a_closing_fence_is_up_to_three_spaces_in_with_only_blanks_after() {
    assert_eq!(kinds("```\nx\n   ```  \t\ny"), "cccp");
    assert_eq!(kinds("```\nx\n    ```\ny"), "cccc");
    assert_eq!(kinds("```\nx\n``` no\ny"), "cccc");
    assert_eq!(kinds("   ```\nx\n```"), "ccc");
    assert_eq!(kinds("    ```\nx\n```"), "ppc");
    assert_eq!(kinds("\t```\nx"), "pp");
}

#[test]
fn an_unclosed_fence_runs_to_the_end_of_the_text() -> Result<()> {
    let text = "a\n```js\nb\n| c | d |\n|---|---|\n# e";
    assert_eq!(kinds(text), "pccccc");
    let code = code_of(text, 1).ok_or(Error::Invalid("no block".into()))?;
    assert_eq!(
        (code.first_line, code.last_line, code.closed),
        (1, 5, false)
    );
    assert!(!code.is_fence(5));
    assert!(table::all(text).is_empty());
    assert_eq!(plain(text), "a\nb\n| c | d |\n|---|---|\n# e");
    assert_eq!(kinds("```"), "c");
    assert_eq!(plain("```"), "");
    assert_eq!(plain("```\n```"), "");
    Ok(())
}

#[test]
fn the_info_string_is_kept_its_first_word_the_language() -> Result<()> {
    let text = "```bash  -e  \necho hi\n```";
    let code = code_of(text, 0).ok_or(Error::Invalid("no block".into()))?;
    assert_eq!((code.info.as_str(), code.language()), ("bash  -e", "bash"));
    assert_eq!(plain(text), "echo hi");
    assert_eq!(
        code_of("~~~ py `x`\n", 0)
            .map(|c| c.language().to_string())
            .as_deref(),
        Some("py")
    );
    Ok(())
}

#[test]
fn a_table_a_tag_and_a_box_in_a_block_are_text() -> Result<()> {
    let text = "#a\n```\n| x | y |\n|---|---|\n#b ☐ c\n```\n#c";
    assert!(table::all(text).is_empty());
    let found: Vec<String> = tags(text).into_iter().map(|t| t.tag).collect();
    assert_eq!(found, ["#a", "#c"]);
    assert!(tags("``` #x\ny").is_empty());
    let mut n = 0;
    let saved = crate::text_boxes::convert(
        "☐ a\n```\n☐ b\n```",
        crate::text_format::MARKDOWN,
        || {
            n += 1;
            Ok(n.to_string())
        },
    )?;
    assert_eq!(crate::text_boxes::find(&saved).len(), 1);
    assert!(saved.contains("☐ b"));
    Ok(())
}

#[test]
fn a_fence_ends_a_table_and_a_table_may_follow_a_block() {
    let text = "a | b\n-|-\nc\n```\nx\n```\nd | e\n-|-";
    assert_eq!(kinds(text), "tttccctt");
    assert_eq!(table::all(text).len(), 2);
    assert_eq!(
        table::insert("```\nx\n```\ny", 5).text,
        "```\nx\n```\n\n|  |  |\n| --- | --- |\n|  |  |\n\ny"
    );
}

#[test]
fn lines_of_any_line_break_are_lines_of_the_block() {
    let text = "```\r\na\rb\r\n```\r\nc";
    assert_eq!(kinds(text), "ccccp");
    assert_eq!(plain(text), "a\rb\r\nc");
}

#[test]
fn html_of_a_block_is_a_pre_with_the_language_as_a_class() {
    assert_eq!(
        html("a\n```bash x\n<b> & \"q\"\n\n```\nb"),
        "<p>a</p>\n<pre><code class=\"language-bash\">&lt;b&gt; &amp; &quot;q&quot;\n\n</code></pre>\n<p>b</p>\n"
    );
    assert_eq!(html("~~~\n"), "<pre><code>\n</code></pre>\n");
    assert_eq!(html("```\nx"), "<pre><code>x\n</code></pre>\n");
}

#[test]
fn a_text_with_a_block_uses_a_format_an_escaped_one_has_no_block() {
    assert!(uses("```\nx\n```"));
    assert!(uses("~~~"));
    for text in ["```\nx\n```", "~~~ sh\n# y\n~~~", "````"] {
        let escaped = escape(text);
        assert!(!uses(&escaped), "{escaped}");
        assert_eq!(plain(&escaped), text);
    }
}

#[test]
fn formats_and_line_formats_leave_a_block_as_it_is() -> Result<()> {
    let text = "a\n```\nb c\n```";
    assert_eq!(toggle(text, 7, 7, SpanKind::Bold)?, unchanged(text, 7, 7));
    assert_eq!(
        toggle(text, 0, text.len(), SpanKind::Italic)?.text,
        "*a*\n```\nb c\n```"
    );
    assert_eq!(link(text, 6, 9, "https://x.org").text, text);
    assert_eq!(
        toggle_line(text, 0, text.len(), BlockKind::Quote).text,
        "> a\n```\nb c\n```"
    );
    assert_eq!(
        toggle_line(text, 0, 0, BlockKind::Code),
        unchanged(text, 0, 0)
    );
    Ok(())
}

#[test]
fn a_closing_fence_typed_is_a_shortcut_an_opening_one_is_not() {
    let text = "x\n```\na\n````";
    let at: Vec<usize> = (0..=text.len()).filter(|&i| shortcut_at(text, i)).collect();
    assert_eq!(at, [text.len()]);
    assert!(!shortcut_at("```\na\n```", 3));
}

fn change(text: &str, start: usize, end: usize) -> Change {
    Change {
        text: text.into(),
        start,
        end,
    }
}

#[test]
fn code_block_puts_the_lines_touched_into_a_fence() {
    assert_eq!(
        code_block("a\nb c\nd", 3, 4),
        change("a\n```\nb c\n```\nd", 7, 8)
    );
    assert_eq!(
        code_block("a\nb\nc", 0, 3),
        change("```\na\nb\n```\nc", 4, 7)
    );
    assert_eq!(code_block("a\n\nb", 2, 2), change("a\n```\n\n```\nb", 6, 6));
    assert_eq!(code_block("", 0, 0), change("```\n\n```", 4, 4));
    assert_eq!(
        code_block("x ```` y\r\nz", 0, 0).text,
        "`````\r\nx ```` y\r\n`````\r\nz"
    );
    assert_eq!(
        code_block("a\n```\nb\n```", 0, 3).text,
        "````\na\n```\nb\n```\n````"
    );
    assert_eq!(
        code_block("x | y\n-|-\nz", 0, 0).text,
        "```\nx | y\n-|-\nz\n```"
    );
}

#[test]
fn code_block_in_a_block_takes_its_fences_off() {
    assert_eq!(
        code_block("a\n```sh\nb\nc\n```\nd", 9, 9),
        change("a\nb\nc\nd", 3, 3)
    );
    assert_eq!(code_block("```\nb", 5, 5), change("b", 1, 1));
    assert_eq!(code_block("```\n```", 0, 0), change("", 0, 0));
    assert_eq!(code_block("x\n```", 3, 3), change("x\n", 2, 2));
    assert_eq!(
        code_block("```\na\n```\nb", 4, 11).text,
        "````\n```\na\n```\nb\n````"
    );
}

#[test]
fn a_task_list_item_becomes_an_item_with_a_box() {
    let boxes = |text: &str| task_boxes(text, 0, text.len()).text;
    assert_eq!(
        boxes("- [ ] milk\n* [x] bread\n+ [X] eggs\n1. [ ] call\n  - [x] in"),
        "- ☐ milk\n* ✅ bread\n+ ✅ eggs\n1. ☐ call\n  - ✅ in"
    );
    for text in [
        "- [ ]",
        "- [ ]milk",
        "- [y] milk",
        "- [  ] milk",
        "[ ] milk",
        "> - [ ] milk",
        "- \\[ ] milk",
        "- `[ ] milk`",
        "- [ ](https://x.org) milk",
        "```\n- [ ] milk\n```",
        "| a |\n|---|\n| - [ ] b |",
        "- ☐ milk",
    ] {
        assert_eq!(boxes(text), text, "{text:?}");
    }
}

#[test]
fn task_boxes_only_on_the_lines_touched_with_offsets_kept() {
    let text = "- [ ] a\n- [x] b\n- [ ] c";
    assert_eq!(
        task_boxes(text, 6, 6),
        change("- ☐ a\n- [x] b\n- [ ] c", 6, 6)
    );
    assert_eq!(
        task_boxes(text, 8, 16),
        change("- [ ] a\n- ✅ b\n- [ ] c", 8, 16)
    );
    assert_eq!(task_boxes("x\n- [ ] ", 8, 8), change("x\n- ☐ ", 8, 8));
    assert_eq!(task_boxes("- [ ]", 5, 5).text, "- [ ]");
}

#[test]
fn a_box_at_an_items_start_is_written_back_as_a_task_list_item() {
    assert_eq!(
        task_lists("- ☐ milk\n2. ✅ bread\n  * ❌ call Ann  \n- ❌ "),
        "- [ ] milk\n2. [x] bread\n  * [x] ~~call Ann~~  \n- [x] "
    );
    assert_eq!(task_lists("- ❌ ~~gone~~"), "- [x] ~~gone~~");
    assert_eq!(task_lists("- ❌ **a** b"), "- [x] ~~**a** b~~");
    for text in [
        "☐ milk",
        "buy ☐ milk",
        "- ☐",
        "- ☐milk",
        "- x ☐ milk",
        "> ☐ milk",
        "```\n- ☐ milk\n```",
        "| a |\n|---|\n| ☐ b |",
    ] {
        assert_eq!(task_lists(text), text, "{text:?}");
    }
    let shown = "# Shop\n- ☐ milk\n- ✅ bread";
    let back = task_lists(shown);
    assert_eq!(task_boxes(&back, 0, back.len()).text, shown);
}

#[test]
fn saving_a_formatted_text_gives_its_task_list_items_boxes() -> Result<()> {
    let mut n = 0;
    let mut new_id = || {
        n += 1;
        Ok(format!("id:{n}"))
    };
    let text = "- [ ] milk\n- [x] bread\n```\n- [ ] code\n```";
    let saved = crate::text_boxes::convert(text, crate::text_format::MARKDOWN, &mut new_id)?;
    assert_eq!(
        crate::text_boxes::strip(&saved),
        "- ☐ milk\n- ✅ bread\n```\n- [ ] code\n```"
    );
    assert_eq!(crate::text_boxes::find(&saved).len(), 2);
    for format in [crate::text_format::PLAIN, crate::text_format::CODE] {
        assert_eq!(crate::text_boxes::convert(text, format, &mut new_id)?, text);
    }
    Ok(())
}

/// A formatted text over the length [`parsed`] keeps what it read of
/// (obf-1179): headings, items, links, web addresses, code, tags, a code
/// block and a table, again and again.
fn long_formatted() -> String {
    let mut text = String::new();
    let mut n = 0;
    while text.len() < 2 * KEPT_FROM {
        text.push_str(&format!(
            "# Part {n}\n- **bold** see https://x.org/{n}. #tag{n}\n1. `#no` [link](https://y.org/#{n}) #yes\n> *quote* ~~gone~~\n\n"
        ));
        if n % 7 == 0 {
            text.push_str(
                "```\n#not a tag https://z.org\n```\n| a | b |\n| --- | --- |\n| #c | d |\n\n",
            );
        }
        n += 1;
    }
    text
}

#[test]
fn a_long_text_reads_the_same_kept_as_read_anew() {
    let text = long_formatted();
    assert!(text.len() >= KEPT_FROM);
    let blocks = parse(&text);
    for _ in 0..2 {
        assert_eq!(*parsed(&text), blocks);
        assert_eq!(autolinks(&text), autolinks_in(&text, &blocks));
        assert_eq!(literal_ranges(&text), literal_in(&text, &blocks));
        assert_eq!(tags(&text), outside(&literal_in(&text, &blocks), &text));
        assert!(!table::all(&text).is_empty());
    }
    // Another text is read anew, not taken for the one kept.
    let other = format!("{text}# More https://w.org");
    assert_eq!(*parsed(&other), parse(&other));
    assert_eq!(autolinks(&other), autolinks_in(&other, &parse(&other)));
}

#[test]
fn a_tag_is_hidden_by_any_range_reaching_into_it() {
    let text = "#one #two #three #four #five";
    // The range from 0 reaches over #three, past the short one after it.
    let hidden = [(2, 3), (0, 12), (26, 30)];
    let brute: Vec<FoundTag> = text_tags::find(text)
        .into_iter()
        .filter(|t| !hidden.iter().any(|&(a, b)| t.start < b && a < t.end))
        .collect();
    let kept: Vec<&str> = outside(&hidden, text)
        .iter()
        .map(|t| &text[t.start..t.end])
        .collect();
    assert_eq!(outside(&hidden, text), brute);
    assert_eq!(kept, ["#four"]);
}

// ------------------------------------------- Underline, colours and sizes

#[test]
fn underline_is_two_pluses_a_colour_and_a_size_a_bracketed_span() {
    assert_eq!(
        line("++under++ [red]{.red} [big]{.x-large} [both]{.green .small}"),
        "underline(\"under\") \" \" styled(\"red\") \" \" styled(\"big\") \" \" \
         styled(\"both\")"
    );
    let spans = &parse("[a]{.green .small} [b]{ .blue\t.x-large }")[0].spans;
    let styles: Vec<_> = spans.iter().map(|s| (s.colour, s.size)).collect();
    assert_eq!(
        styles,
        [
            (Some(Colour::Green), Some(Size::Small)),
            (None, None),
            (Some(Colour::Blue), Some(Size::VeryLarge)),
        ]
    );
    let first = &spans[0];
    assert_eq!(
        (
            first.start,
            first.content_start,
            first.content_end,
            first.end
        ),
        (0, 1, 2, 18)
    );
}

#[test]
fn what_names_no_colour_or_size_shows_as_it_is_written() {
    for text in [
        "[x]{.Red}",
        "[x]{.red .blue}",
        "[x]{.small .large}",
        "[x]{.pink}",
        "[x]{}",
        "[x]{red}",
        "[x] {.red}",
        "[x]{.red.large}",
        "[x]{.red",
        "![x]{.red}",
        "[x]{.red;color:x}",
        "[x]{style=\"color:red\"}",
        "C++ and C++",
        "+++x+++",
        "a ++ b ++ c",
    ] {
        assert_eq!(line(text), format!("\"{text}\""), "{text}");
    }
}

#[test]
fn spans_hold_formats_and_links_and_a_link_label_holds_spans() {
    assert_eq!(
        line("[**a** [b]{.large} ++c++]{.red}"),
        "styled(bold(\"a\") \" \" styled(\"b\") \" \" underline(\"c\"))"
    );
    assert_eq!(
        line("[[l](https://x.org)]{.blue}"),
        "styled(link<https://x.org>(\"l\"))"
    );
    assert_eq!(
        line("[[m]{.purple}](https://x.org)"),
        "link<https://x.org>(styled(\"m\"))"
    );
    assert_eq!(line("[x](u){.red}"), "link<u>(\"x\") \"{.red}\"");
    assert_eq!(line("[]{.red}"), "styled()");
}

#[test]
fn the_visible_text_has_no_marks_and_escaping_keeps_them_text() {
    assert_eq!(plain("++a++ [b **c**]{.red}"), "a b c");
    assert!(uses("[b]{.red}"));
    assert!(!uses("[b]{.pink}"));
    let text = "a ++b++ [c]{.red}";
    let escaped = escape(text);
    assert_eq!(escaped, r"a \+\+b\+\+ \[c]{.red}");
    assert_eq!(plain(&escaped), text);
    assert!(!uses(&escaped));
}

#[test]
fn a_closing_mark_typed_is_a_shortcut() {
    assert!(shortcut_at("a ++b++", 7));
    assert!(shortcut_at("[b]{.red}", 9));
    assert!(!shortcut_at("[b]{.red}", 8));
}

#[test]
fn a_selection_shows_the_innermost_colour_and_size_around_it() {
    let text = "[a [b]{.large}]{.red}";
    assert_eq!(style_at(text, 4, 4), (Some(Colour::Red), Some(Size::Large)));
    assert_eq!(style_at(text, 1, 1), (Some(Colour::Red), None));
    assert_eq!(style_at("x", 0, 0), (None, None));
}

#[test]
fn html_writes_underline_as_u_and_a_span_styled_from_the_fixed_tables() {
    assert_eq!(
        html("++u++ [r]{.red} [s]{.small} [b]{.blue .x-large}"),
        "<p><u>u</u> <span style=\"color:#a31515\">r</span> \
         <span style=\"font-size:0.85em\">s</span> \
         <span style=\"color:#0d47a1;font-size:1.5em\">b</span></p>\n"
    );
    // No style written in the text comes through.
    assert_eq!(
        html("[x]{.red;color:x} [y]{style=\"color:red\"}"),
        "<p>[x]{.red;color:x} [y]{style=&quot;color:red&quot;}</p>\n"
    );
}

/// `change` as the Dart core's tests compare it.
fn edited(change: Change) -> (String, usize, usize) {
    (change.text, change.start, change.end)
}

fn owned(text: &str, start: usize, end: usize) -> (String, usize, usize) {
    (text.to_string(), start, end)
}

#[test]
fn underline_goes_on_the_word_at_the_cursor_and_comes_off_again() -> Result<()> {
    let on = toggle("buy milk now", 5, 5, SpanKind::Underline)?;
    assert_eq!(edited(on.clone()), owned("buy ++milk++ now", 7, 7));
    let off = toggle(&on.text, 7, 7, SpanKind::Underline)?;
    assert_eq!(edited(off), owned("buy milk now", 5, 5));
    Ok(())
}

#[test]
fn a_colour_and_a_size_go_on_change_and_come_off_at_a_cursor() {
    let red = colour("buy milk now", 5, 5, Some(Colour::Red));
    assert_eq!(edited(red.clone()), owned("buy [milk]{.red} now", 6, 6));
    let large = size(&red.text, 6, 6, Some(Size::Large));
    assert_eq!(
        edited(large.clone()),
        owned("buy [milk]{.red .large} now", 6, 6)
    );
    let unred = colour(&large.text, 6, 6, None);
    assert_eq!(edited(unred.clone()), owned("buy [milk]{.large} now", 6, 6));
    assert_eq!(
        edited(size(&unred.text, 6, 6, None)),
        owned("buy milk now", 5, 5)
    );
    // Without a word an empty span goes in, the cursor in it.
    assert_eq!(
        edited(colour("a  b", 2, 2, Some(Colour::Green))),
        owned("a []{.green} b", 3, 3)
    );
    // In the span's marks it is the span's.
    assert_eq!(
        edited(size("[x]{.red}", 6, 6, Some(Size::VeryLarge))),
        owned("[x]{.red .x-large}", 18, 18)
    );
    assert_eq!(
        edited(colour("[x]{.large}", 2, 2, Some(Colour::Red))),
        owned("[x]{.red .large}", 2, 2)
    );
    // A code block's lines stay as they are.
    assert_eq!(
        edited(colour("```\nx\n```", 4, 4, Some(Colour::Red))),
        owned("```\nx\n```", 4, 4)
    );
}

#[test]
fn a_selection_is_coloured_line_by_line_inner_colours_going() {
    assert_eq!(
        edited(colour("one\ntwo [x]{.red}", 0, 17, Some(Colour::Blue))),
        owned("[one]{.blue}\n[two x]{.blue}", 1, 19)
    );
    assert_eq!(
        edited(colour("a [b]{.red} c", 0, 13, Some(Colour::Blue))),
        owned("[a b c]{.blue}", 1, 6)
    );
    // A span at the selection's start loses its marks where the new one's
    // go.
    assert_eq!(
        edited(colour("[b]{.red} c", 0, 11, Some(Colour::Blue))),
        owned("[b c]{.blue}", 1, 4)
    );
}

#[test]
fn a_selection_that_is_a_span_changes_that_span() {
    assert_eq!(
        edited(colour("[x]{.red .small}", 0, 16, Some(Colour::Purple))),
        owned("[x]{.purple .small}", 0, 19)
    );
    assert_eq!(
        edited(colour("[a [b]{.blue} c]{.red}", 0, 22, Some(Colour::Green))),
        owned("[a b c]{.green}", 0, 15)
    );
    // Taken off a part of a span, it comes off the span.
    assert_eq!(
        edited(colour("[ab cd]{.red}", 4, 6, None)),
        owned("ab cd", 3, 5)
    );
}

#[test]
fn every_colour_reads_on_the_cards_of_both_themes() {
    fn luminance(rgb: u32) -> f64 {
        let linear = |c: u32| {
            let v = f64::from(c) / 255.0;
            if v <= 0.04045 {
                v / 12.92
            } else {
                ((v + 0.055) / 1.055).powf(2.4)
            }
        };
        0.2126 * linear((rgb >> 16) & 0xFF)
            + 0.7152 * linear((rgb >> 8) & 0xFF)
            + 0.0722 * linear(rgb & 0xFF)
    }
    let contrast = |a: u32, b: u32| {
        let (x, y) = (luminance(a), luminance(b));
        (x.max(y) + 0.05) / (x.min(y) + 0.05)
    };
    // The ground, the question marks and the cards of each theme
    // (`look.dart`, `theme.rs`).
    let light = [0xCDE8E4, 0xBCDDD8, 0xF8FCFB];
    let dark = [0x26292C, 0x31363A, 0x3E454A];
    for c in Colour::ALL {
        for surface in light {
            assert!(
                contrast(c.light(), surface) >= 4.5,
                "{} on {surface:06x}",
                c.name()
            );
        }
        for surface in dark {
            assert!(
                contrast(c.dark(), surface) >= 4.5,
                "{} on {surface:06x}",
                c.name()
            );
        }
    }
}

// ------------------------------------------------------------ Highlights

#[test]
fn a_highlight_is_two_equals_signs_its_colour_after_them() {
    let text = "==mark== ==m=={.green} ==p=={ .pink\t} ==y=={.yellow}";
    assert_eq!(
        line(text),
        "highlight(\"mark\") \" \" highlight(\"m\") \" \" highlight(\"p\") \" \" \
         highlight(\"y\")"
    );
    let spans = &parse(text)[0].spans;
    let highlights: Vec<_> = spans.iter().map(|s| s.highlight).collect();
    assert_eq!(
        highlights,
        [
            Some(Highlight::Yellow),
            None,
            Some(Highlight::Green),
            None,
            Some(Highlight::Pink),
            None,
            Some(Highlight::Yellow),
        ]
    );
    let green = &spans[2];
    assert_eq!(
        (
            green.start,
            green.content_start,
            green.content_end,
            green.end
        ),
        (9, 11, 12, 22)
    );
}

#[test]
fn what_names_no_colour_of_a_highlight_shows_as_it_is_written() {
    for text in [
        "a == b == c",
        "===x===",
        "=x=",
        "x==y",
        "==a=={.Green}",
        "==a=={.red}",
        "==a=={.green .large}",
        "==a=={.green.blue}",
        "==a=={green}",
        "==a=={}",
        "==a=={.green;background:red}",
        "[x]{.yellow}",
    ] {
        assert_eq!(line(text), format!("\"{text}\""), "{text}");
    }
    // A `{` without its `}`, or apart from the `==`, is no colour.
    assert_eq!(line("==a=={.green"), "highlight(\"a\") \"{.green\"");
    assert_eq!(line("==a== {.green}"), "highlight(\"a\") \" {.green}\"");
}

#[test]
fn a_highlight_holds_formats_and_spans_and_links_hold_it() {
    assert_eq!(
        line("==**b** [c]{.red} ++d++=="),
        "highlight(bold(\"b\") \" \" styled(\"c\") \" \" underline(\"d\"))"
    );
    assert_eq!(line("[==a==]{.red}"), "styled(highlight(\"a\"))");
    assert_eq!(line("[==a==](u)"), "link<u>(highlight(\"a\"))");
    assert_eq!(line("==[a](u)=="), "highlight(link<u>(\"a\"))");
    assert_eq!(
        line("==a ==b=={.green} c=="),
        "highlight(\"a \" highlight(\"b\") \" c\")"
    );
}

#[test]
fn a_highlight_has_no_marks_in_the_visible_text_and_escaping_keeps_them_text() {
    assert_eq!(plain("==a=={.green} b ==c=="), "a b c");
    assert!(uses("==a=="));
    assert!(!uses("==a=={.Green}"));
    let text = "a ==b== c=={.pink}";
    let escaped = escape(text);
    assert_eq!(escaped, r"a \=\=b\=\= c\=\={.pink}");
    assert_eq!(plain(&escaped), text);
    assert!(!uses(&escaped));
}

#[test]
fn a_highlight_closed_is_a_shortcut_its_colour_too() {
    assert!(shortcut_at("a ==b==", 7));
    assert!(shortcut_at("==b=={.pink}", 12));
    assert!(!shortcut_at("==b=={.pink}", 5));
}

#[test]
fn a_selection_shows_the_innermost_highlight_around_it() {
    let text = "==a ==b=={.green} c==";
    assert_eq!(highlight_at(text, 6, 6), Some(Highlight::Green));
    assert_eq!(highlight_at(text, 2, 2), Some(Highlight::Yellow));
    assert_eq!(highlight_at("x", 0, 0), None);
    assert_eq!(highlight_at("[a]{.red}", 1, 1), None);
}

#[test]
fn html_writes_a_highlight_as_a_mark_with_its_light_shade_behind_it() {
    assert_eq!(
        html("==y== ==g=={.green}"),
        "<p><mark style=\"background:#fff176\">y</mark> \
         <mark style=\"background:#c5e1a5\">g</mark></p>\n"
    );
    // No style written in the text comes through.
    assert_eq!(
        html("==x=={.green;background:red}"),
        "<p>==x=={.green;background:red}</p>\n"
    );
}

#[test]
fn a_highlight_goes_on_changes_and_comes_off_at_a_cursor() {
    let on = highlight("buy milk now", 5, 5, Some(Highlight::Yellow));
    assert_eq!(edited(on.clone()), owned("buy ==milk== now", 7, 7));
    let green = highlight(&on.text, 7, 7, Some(Highlight::Green));
    assert_eq!(
        edited(green.clone()),
        owned("buy ==milk=={.green} now", 7, 7)
    );
    assert_eq!(
        edited(highlight(&green.text, 7, 7, Some(Highlight::Yellow))),
        owned("buy ==milk== now", 7, 7)
    );
    assert_eq!(
        edited(highlight(&green.text, 7, 7, None)),
        owned("buy milk now", 5, 5)
    );
    // Without a word an empty highlight goes in, the cursor in it.
    assert_eq!(
        edited(highlight("a  b", 2, 2, Some(Highlight::Pink))),
        owned("a ===={.pink} b", 4, 4)
    );
    assert_eq!(edited(highlight("x y", 1, 1, None)), owned("x y", 1, 1));
    // A code block's lines stay as they are.
    assert_eq!(
        edited(highlight("```\nx\n```", 4, 4, Some(Highlight::Green))),
        owned("```\nx\n```", 4, 4)
    );
}

#[test]
fn a_selection_is_highlighted_line_by_line_inner_ones_going() {
    assert_eq!(
        edited(highlight("one\ntwo ==x==", 0, 13, Some(Highlight::Blue))),
        owned("==one=={.blue}\n==two x=={.blue}", 2, 22)
    );
}

#[test]
fn a_selection_in_a_highlight_changes_that_highlight() {
    assert_eq!(
        edited(highlight("==ab cd==", 2, 7, Some(Highlight::Green))),
        owned("==ab cd=={.green}", 2, 7)
    );
    // A part of one changes it whole: no highlight is split, nor put
    // into another where `====` would read as text.
    assert_eq!(
        edited(highlight("==ab cd==", 2, 4, Some(Highlight::Pink))),
        owned("==ab cd=={.pink}", 2, 4)
    );
    assert_eq!(
        edited(highlight("==ab cd==", 5, 7, None)),
        owned("ab cd", 3, 5)
    );
}

#[test]
fn the_text_reads_on_every_highlight_in_both_themes() {
    fn luminance(rgb: u32) -> f64 {
        let linear = |c: u32| {
            let v = f64::from(c) / 255.0;
            if v <= 0.04045 {
                v / 12.92
            } else {
                ((v + 0.055) / 1.055).powf(2.4)
            }
        };
        0.2126 * linear((rgb >> 16) & 0xFF)
            + 0.7152 * linear((rgb >> 8) & 0xFF)
            + 0.0722 * linear(rgb & 0xFF)
    }
    let contrast = |a: u32, b: u32| {
        let (x, y) = (luminance(a), luminance(b));
        (x.max(y) + 0.05) / (x.min(y) + 0.05)
    };
    // The text's own colour on the light and on the dark theme
    // (`theme.rs`).
    let (light, dark) = (0x3C3C3C, 0xDCDCDC);
    for h in Highlight::ALL {
        assert!(contrast(light, h.light()) >= 4.5, "{} light", h.name());
        assert!(contrast(dark, h.dark()) >= 4.5, "{} dark", h.name());
    }
}

#[test]
fn a_text_read_again_from_the_blank_line_above_an_edit_reads_as_read_whole() {
    // Lists, numbers, fences open and closed, tables, images, covered
    // text and blank lines with spaces, in pieces put together anew.
    const PIECES: [&str; 16] = [
        "# Heading\n",
        "Words with **bold** and ||covered|| and [a link](https://example.org).\n",
        "\n",
        "  \n",
        "- an item\n  - further in\n- back out\n",
        "1. one\n2. two\n   1. inner\n3. three\n",
        "```rust\nlet x = 1;\n```\n",
        "~~~\nopen fence\n",
        "| a | b |\n| --- | --- |\n| 1 | 2 |\n",
        "![alt *text*](photo:abc)\n",
        "> a quote\n",
        "- ☐ a box\n",
        "Ünïcödé — and ‖ text\r\n",
        "==highlight== {red}[styled]\n",
        "```\n",
        "| x |\n",
    ];
    const TYPED: [&str; 12] = [
        "a", "\n", "\n\n", "```", "|", "- ", "1. ", "ä", "**", " ", "~~~\n", "| --- |",
    ];
    let mut seed: u64 = 7;
    let mut next = |n: usize| {
        seed = seed
            .wrapping_mul(6364136223846793005)
            .wrapping_add(1442695040888963407);
        (seed >> 33) as usize % n.max(1)
    };
    let mut reused = 0;
    for _ in 0..1000 {
        let mut before = String::new();
        for _ in 0..12 {
            before.push_str(PIECES[next(PIECES.len())]);
        }
        let read = parse(&before);
        let at: Vec<usize> = before
            .char_indices()
            .map(|(i, _)| i)
            .chain([before.len()])
            .collect();
        let a = at[next(at.len())];
        let b = at[next(at.len())];
        let (from, to) = (a.min(b), a.max(b));
        // An insert, a delete, or a replace.
        let text = match next(3) {
            0 => format!(
                "{}{}{}",
                &before[..from],
                TYPED[next(TYPED.len())],
                &before[from..]
            ),
            1 => format!("{}{}", &before[..from], &before[to..]),
            _ => format!(
                "{}{}{}",
                &before[..from],
                TYPED[next(TYPED.len())],
                &before[to..]
            ),
        };
        if restart(&text, &before, &read) > 0 {
            reused += 1;
        }
        assert_eq!(
            reparse(&text, &before, &read),
            parse(&text),
            "{before:?} became {text:?}"
        );
    }
    // Most edits read again from a line below the top.
    assert!(reused > 250, "{reused} of 1000 read from below the top");
}
