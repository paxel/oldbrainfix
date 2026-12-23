// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use super::*;

fn boxed(id: &str, state: BoxState) -> String {
    format!("{}{}", state.glyph(), encode_id(id))
}

fn counted() -> impl FnMut() -> Result<String> {
    let mut n = 0;
    move || {
        n += 1;
        Ok(n.to_string())
    }
}

#[test]
fn no_glyph_of_a_code_text_becomes_a_box() -> Result<()> {
    let mut drawn = 0;
    let text = convert("☐ x ✅", text_format::CODE, || {
        drawn += 1;
        Ok(drawn.to_string())
    })?;
    assert_eq!(text, "☐ x ✅");
    assert_eq!(drawn, 0);
    Ok(())
}

#[test]
fn a_glyph_with_an_id_is_a_box_and_a_bare_one_becomes_one() -> Result<()> {
    let text = format!(
        "a{}b ✅\u{FE0F}{} ✅\u{200D}🔥 {}",
        boxed("a7k2", BoxState::Open),
        encode_id("0000"),
        boxed("a7k2", BoxState::Done)
    );
    let found = find(&text);
    assert_eq!(found.len(), 2);
    assert_eq!(
        (found[0].start, found[0].id_start, found[0].end),
        (1, 4, 24)
    );
    assert_eq!(found[1].id_start - found[1].start, 6);
    let saved = convert(&text, text_format::PLAIN, counted())?;
    assert_eq!(find(&saved).len(), 3);
    assert_eq!(strip(&saved), "a☐b ✅ ✅\u{200D}🔥 ✅");
    assert_eq!(
        convert(&saved, text_format::PLAIN, || Err(crate::Error::Invalid(
            "no id wanted".into()
        )))?,
        saved
    );
    for id in ["A7K2", "a7k", "a7k22", "a-k2", ""] {
        assert!(!is_id(id), "{id}");
    }
    Ok(())
}

#[test]
fn an_id_the_text_holds_already_is_drawn_again() -> Result<()> {
    let mut ids = ["x", "x", "y"].into_iter();
    let mut drawn = 0;
    let saved = convert("☐ ☐", text_format::PLAIN, || {
        drawn += 1;
        Ok(ids.next().unwrap_or("z").to_string())
    })?;
    assert_eq!(drawn, 3);
    assert_eq!(
        find(&saved)
            .into_iter()
            .map(|b| b.id)
            .collect::<BTreeSet<_>>()
            .len(),
        2
    );
    Ok(())
}

#[test]
fn formatted_text_keeps_glyphs_in_code_and_link_addresses() -> Result<()> {
    let text = "- ☐ a `☐` [☐ b](https://x.org/☐)\n\n| ☐ c | d |\n| --- | --- |";
    let saved = convert(text, text_format::MARKDOWN, counted())?;
    assert_eq!(find(&saved).len(), 3);
    assert_eq!(strip(&saved), text);
    // As plain text only the glyph in the web address stays bare.
    assert_eq!(
        find(&convert(text, text_format::PLAIN, counted())?).len(),
        4
    );
    Ok(())
}

#[test]
fn a_glyph_inside_a_web_address_gets_no_id() -> Result<()> {
    for format in [text_format::PLAIN, text_format::MARKDOWN] {
        let saved = convert("https://x.org/☐ ☐", format, counted())?;
        assert!(saved.starts_with("https://x.org/☐ ☐"), "{saved:?}");
        assert_eq!(find(&saved).len(), 1);
    }
    Ok(())
}

#[test]
fn each_box_shows_its_latest_tick_without_its_id() {
    let text = format!(
        "Pack {} {} x",
        boxed("aaaa", BoxState::Open),
        boxed("bbbb", BoxState::Done)
    );
    let tick = BoxTick {
        state: BoxState::Failed,
        at: DateTime::<Utc>::UNIX_EPOCH,
        device: "d".into(),
        own: true,
    };
    let ticks = BTreeMap::from([("aaaa".to_string(), tick.clone())]);
    let shown = shown(&text, &ticks);
    assert_eq!(shown.text, "Pack ❌ ✅ x");
    for b in &shown.boxes {
        assert_eq!(&shown.text[b.start..b.end], b.state.glyph().to_string());
        assert_eq!(&text[b.id_start..b.source_end], encode_id(&b.id));
    }
    assert_eq!(shown.boxes[0].last.as_ref(), Some(&tick));
    assert_eq!(
        baked(&text, &ticks),
        format!(
            "Pack {} {} x",
            boxed("aaaa", BoxState::Failed),
            boxed("bbbb", BoxState::Done)
        )
    );
    assert_eq!(
        text_format::visible(text_format::PLAIN, &text),
        "Pack ☐ ✅ x"
    );
}

/// Return on a line with a box (obf-1154), the same cases as
/// `boxes_test.dart`: `|` is the cursor, `{id}` a box's id; `None` where
/// the break stays as it is.
#[test]
fn return_on_a_line_with_a_box_carries_it_on() {
    let id = encode_id("a7k2");
    let spelt = |s: &str| s.replace("{id}", &id);
    let (plain, markdown, code) = (text_format::PLAIN, text_format::MARKDOWN, text_format::CODE);
    let cases: [(&str, &str, Option<&str>); 22] = [
        ("☐ milk\n|", plain, Some("☐ milk\n☐ |")),
        ("✅ milk\n|", plain, Some("✅ milk\n☐ |")),
        ("❌\u{FE0F} milk\n|", plain, Some("❌\u{FE0F} milk\n☐ |")),
        ("☐{id} milk\n|", plain, Some("☐{id} milk\n☐ |")),
        ("  - ☐{id} milk\n|", plain, Some("  - ☐{id} milk\n  - ☐ |")),
        ("\t☐ milk\n|", plain, Some("\t☐ milk\n\t☐ |")),
        ("☐ milk and\n| eggs", plain, Some("☐ milk and\n☐ |eggs")),
        ("☐\n|milk", plain, Some("☐\n☐ |milk")),
        (
            "Shop\n☐ milk\n|\nbread",
            plain,
            Some("Shop\n☐ milk\n☐ |\nbread"),
        ),
        ("☐ \n|", plain, Some("|")),
        ("Shop\n  - ☐{id}\n|\nbread", plain, Some("Shop\n|\nbread")),
        ("- ☐ milk\n|", markdown, Some("- ☐ milk\n- ☐ |")),
        ("```\n☐ milk\n|\n```", plain, Some("```\n☐ milk\n☐ |\n```")),
        ("```\n☐ milk\n|\n```", markdown, None),
        ("☐ milk\n|", code, None),
        ("buy ☐ milk\n|", plain, None),
        ("\n|☐ milk", plain, None),
        ("☐\u{200D}🔥 x\n|", plain, None),
        ("* ☐ milk\n|", plain, None),
        ("-☐ milk\n|", plain, None),
        ("milk\n|", plain, None),
        ("☐ milk|", plain, None),
    ];
    for (typed, format, carried) in cases {
        let text = spelt(typed);
        let at = text.find('|').unwrap_or(text.len());
        let got = carried_on(&text.replacen('|', "", 1), at, format).map(|(text, cursor)| {
            let mut marked = text;
            marked.insert(cursor, '|');
            marked
        });
        assert_eq!(got, carried.map(spelt), "{typed:?} in {format}");
    }
}

/// A long text, a box on every fourth line.
fn long_with_boxes() -> String {
    let mut text = String::new();
    let mut n = 0;
    while text.len() < 2 * KEPT_FROM {
        let id = format!("{:04}", n % 10_000);
        text.push_str(&format!(
            "words of line {n}\nmore words\n- {} do it\n\n",
            boxed(&id, BoxState::Open)
        ));
        n += 1;
    }
    text
}

#[test]
fn the_boxes_of_a_long_text_kept_are_those_read_anew() {
    let was = long_with_boxes();
    assert!(!find(&was).is_empty());
    let middle = was.len() / 2;
    let line = was[..middle].rfind("more words").unwrap_or(0);
    let boxed_line = was[..middle].rfind("do it").unwrap_or(0);
    let glyph = was[..middle].rfind(BoxState::Open.glyph()).unwrap_or(0);
    let id_end = find(&was).last().map_or(0, |b| b.end);
    let edits: Vec<String> = vec![
        // A letter typed on a line without a box, at the start and the end.
        format!("{}x{}", &was[..line], &was[line..]),
        format!("x{was}"),
        format!("{was}x"),
        // A line break, and a line taken out.
        format!("{}\n\n{}", &was[..line], &was[line..]),
        format!("{}{}", &was[..line], &was[line + 11..]),
        // On a line with a box, a box taken out, one put in, an id cut.
        format!("{}x{}", &was[..boxed_line], &was[boxed_line..]),
        format!("{}{}", &was[..glyph], &was[glyph + 3..]),
        format!(
            "{}{} {}",
            &was[..line],
            boxed("zzzz", BoxState::Done),
            &was[line..]
        ),
        format!("{}{}", &was[..id_end - 4], &was[id_end..]),
        String::new(),
    ];
    for text in edits {
        find(&was);
        assert_eq!(find(&text), found(&text));
        // And back, from the text changed.
        assert_eq!(find(&was), found(&was));
    }
}
