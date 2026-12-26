// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use super::*;

#[test]
fn importance_reads_its_stored_name_and_defaults_to_normal() {
    for i in [
        Importance::Unimportant,
        Importance::Normal,
        Importance::Important,
    ] {
        assert_eq!(Importance::from_name(Some(i.name())), i);
    }
    assert_eq!(Importance::from_name(None), Importance::Normal);
    assert_eq!(Importance::from_name(Some("huge")), Importance::Normal);
}

#[test]
fn a_note_without_words_is_titled_by_what_it_holds() -> Result<()> {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let wordless =
        |id: &str| -> Result<Option<Wordless>> { Ok(notes.by_id(id)?.map(|n| n.wordless())) };
    let untranscribed = notes.capture_with("", None, None, &[], &[voice(1)])?;
    let silent = notes.capture_with("", None, None, &[], &[voice(2)])?;
    notes.set_transcript(&silent.id, &silent.recordings[0], "")?;
    let receipt = notes.capture_with("", None, None, &[photo(1)], &[])?;
    let both = notes.capture_with("", None, None, &[photo(2)], &[voice(3)])?;
    assert_eq!(wordless(&untranscribed.id)?, Some(Wordless::VoiceRecording));
    assert_eq!(wordless(&silent.id)?, Some(Wordless::VoiceRecording));
    assert_eq!(wordless(&receipt.id)?, Some(Wordless::Photo));
    assert_eq!(wordless(&both.id)?, Some(Wordless::Photo));
    // A file gone while its text stays still counts, as versions before
    // obf-1084 removed one.
    let memo = notes.capture_with("", None, None, &[], &[voice(4)])?;
    let heard = &memo.recordings[0];
    store.append(
        &memo.id,
        &keys::transcript(heard),
        Some("call the bank"),
        None,
    )?;
    store.append(&memo.id, &keys::audio(heard), None, None)?;
    store.append(&both.id, &keys::ocr(&both.photos[0]), Some("RECEIPT"), None)?;
    store.append(&both.id, &keys::photo(&both.photos[0]), None, None)?;
    assert_eq!(notes.by_id(&memo.id)?.map(|n| n.recordings.len()), Some(0));
    assert_eq!(wordless(&memo.id)?, Some(Wordless::VoiceRecording));
    assert_eq!(notes.by_id(&both.id)?.map(|n| n.photos.len()), Some(0));
    assert_eq!(wordless(&both.id)?, Some(Wordless::Photo));
    Ok(())
}

#[test]
fn a_note_that_holds_nothing_is_titled_a_plain_note() -> Result<()> {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let wordless =
        |id: &str| -> Result<Option<Wordless>> { Ok(notes.by_id(id)?.map(|n| n.wordless())) };
    // Not a photo (obf-1395).
    let empty = notes.capture("", None, None)?.id;
    let blank = notes.capture(" \n ", None, None)?.id;
    assert_eq!(wordless(&empty)?, Some(Wordless::Plain));
    assert_eq!(wordless(&blank)?, Some(Wordless::Plain));
    assert_eq!(
        notes.by_id(&empty)?.map(|n| n.wordless_name()),
        Some(String::new())
    );
    assert_eq!(Wordless::Plain.name(), "plain");
    Ok(())
}

#[test]
fn a_photo_note_is_titled_a_photo_also_once_its_photo_went_and_its_text_stayed() -> Result<()> {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let receipt = notes.capture_with("", None, None, &[photo(1)], &[])?;
    let titled =
        || -> Result<Option<Wordless>> { Ok(notes.by_id(&receipt.id)?.map(|n| n.wordless())) };
    assert_eq!(titled()?, Some(Wordless::Photo));
    // As versions before obf-1084 removed a photo: its Photo Text stayed
    // beside the Note, and no words went into its text (obf-1395).
    let shot = receipt.photos[0].clone();
    store.append(&receipt.id, &keys::ocr(&shot), Some("RECEIPT"), None)?;
    store.append(&receipt.id, &keys::photo(&shot), None, None)?;
    let removed = notes
        .by_id(&receipt.id)?
        .ok_or(Error::Invalid("the Note".into()))?;
    assert!(removed.photos.is_empty());
    assert_eq!(removed.removed_photos, [shot]);
    assert_eq!(removed.shown_name(), "");
    assert_eq!(titled()?, Some(Wordless::Photo));
    Ok(())
}

#[test]
fn an_account_without_words_is_titled_an_account_unless_it_holds_a_photo() -> Result<()> {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let accounts = crate::account_notes::AccountNotes::new(&store);
    let wordless =
        |id: &str| -> Result<Option<Wordless>> { Ok(notes.by_id(id)?.map(|n| n.wordless())) };
    // Not a photo (obf-1384), as its card and the AI tools name it.
    let giro = notes.capture("", None, None)?;
    accounts.make(&giro.id, "EUR")?;
    assert_eq!(wordless(&giro.id)?, Some(Wordless::Account));
    assert_eq!(Wordless::Account.name(), "account");
    // What it holds comes first, as for a list.
    let card = notes.capture_with("", None, None, &[photo(5)], &[])?;
    accounts.make(&card.id, "EUR")?;
    assert_eq!(wordless(&card.id)?, Some(Wordless::Photo));
    Ok(())
}

/// A daily schedule from 1 January 2026, as a Session's Routine runs.
fn daily() -> Result<crate::schedule::Schedule> {
    use crate::schedule::{Day, Frequency, Recurrence, Schedule};
    let rule = Some(Recurrence::every(Frequency::Daily, 1));
    Schedule::new(Day::new(2026, 1, 1), &[], rule)
        .ok_or_else(|| crate::Error::Invalid("a schedule".into()))
}

#[test]
fn a_tally_and_a_session_without_words_are_titled_by_their_kind() -> Result<()> {
    use crate::sessions::{SessionRule, Sessions};
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let tallies = crate::tallies::Tallies::new(&store);
    let sessions = Sessions::new(&store);
    let wordless =
        |id: &str| -> Result<Option<Wordless>> { Ok(notes.by_id(id)?.map(|n| n.wordless())) };
    // Not a photo (obf-1389), by the kind its card shows.
    let push_ups = notes.capture("", None, None)?;
    tallies.add_field(&push_ups.id, "Times", "", None, None)?;
    assert_eq!(wordless(&push_ups.id)?, Some(Wordless::Tally));
    assert_eq!(Wordless::Tally.name(), "tally");
    let sport = notes.capture("", None, None)?;
    let pool = [push_ups.id];
    sessions.spawn(&sport.id, &daily()?, &pool, 1, SessionRule::Rolling)?;
    assert_eq!(wordless(&sport.id)?, Some(Wordless::Session));
    assert_eq!(Wordless::Session.name(), "session");
    // A Plain Note again (obf-1395).
    sessions.unmake(&sport.id)?;
    assert_eq!(wordless(&sport.id)?, Some(Wordless::Plain));
    // What it holds comes first, as for a list.
    let chart = notes.capture_with("", None, None, &[photo(6)], &[])?;
    tallies.add_field(&chart.id, "Times", "", None, None)?;
    assert_eq!(wordless(&chart.id)?, Some(Wordless::Photo));
    Ok(())
}

#[test]
fn a_tally_or_a_session_whose_kind_lies_elsewhere_as_older_versions_wrote_it_is_titled_by_it()
-> Result<()> {
    use crate::note_kinds::NoteKind;
    use crate::sessions::{Sessions, keys as session_keys};
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let tallies = crate::tallies::Tallies::new(&store);
    let wordless =
        |id: &str| -> Result<Option<Wordless>> { Ok(notes.by_id(id)?.map(|n| n.wordless())) };
    // A Tally merged into a Note without words, as a version before
    // obf-1236 merged any Kinds (obf-1389).
    let host = notes.capture("", None, None)?.id;
    let laps = notes.capture("Laps", None, None)?.id;
    tallies.add_field(&laps, "Laps", "", None, None)?;
    store.append(&laps, keys::MERGED, Some(&host), None)?;
    assert_eq!(NoteKind::of(&store, &host)?, NoteKind::Tally);
    assert_eq!(wordless(&host)?, Some(Wordless::Tally));
    // The Merge undone, a Plain Note (obf-1395).
    store.append(&laps, keys::MERGED, None, None)?;
    assert_eq!(NoteKind::of(&store, &host)?, NoteKind::Plain);
    assert_eq!(wordless(&host)?, Some(Wordless::Plain));
    // A Session whose setup an older version left on its Routine.
    let push_ups = notes.capture("Push-ups", None, None)?.id;
    tallies.add_field(&push_ups, "Times", "", None, None)?;
    let sport = notes.capture("", None, None)?.id;
    crate::routines::Routines::new(&store).spawn_with(&sport, &daily()?, |id| {
        store.append(id, session_keys::POOL, Some(&push_ups), None)?;
        store.append(id, session_keys::COUNT, Some("1"), None)?;
        store.append(id, session_keys::RULE, Some("rolling"), None)?;
        Ok(())
    })?;
    assert_eq!(NoteKind::of(&store, &sport)?, NoteKind::Session);
    assert_eq!(wordless(&sport)?, Some(Wordless::Session));
    // Made a plain Note again, its Routine a plain one.
    Sessions::new(&store).unmake(&sport)?;
    assert_eq!(NoteKind::of(&store, &sport)?, NoteKind::Plain);
    assert_eq!(wordless(&sport)?, Some(Wordless::Plain));
    Ok(())
}

/// A photo's hash, as an image in a formatted text names it.
fn hash() -> String {
    "0123456789abcdef".repeat(4)
}

/// Formatted texts that show no words, one per way a text can hide all
/// of them (obf-1395): an empty code block, one with a language, a link
/// without a label, an image without an alt text, a bracketed and a
/// doodle's span without words, a highlight of its colour around a byte
/// order mark, a numbered item without words, an empty table marked to
/// head its first column, a table's cell beyond its header's, an
/// Extracted text header with nothing under it.
fn showing_no_words() -> Vec<String> {
    use crate::markdown::table::HEADING_COLUMN_LINE;
    vec![
        "```\n```".to_string(),
        "```js\n```".to_string(),
        "[](https://example.org)".to_string(),
        format!("![](photo:{})", hash()),
        "[]{.red}".to_string(),
        "[]{.ring}".to_string(),
        "==\u{feff}=={.green}".to_string(),
        "1.".to_string(),
        format!("{HEADING_COLUMN_LINE}\n| |\n|-|"),
        "| |\n|-|\n| | Laps".to_string(),
        format!("{}\n", extracted_text::HEADER),
    ]
}

#[test]
fn a_kind_lying_elsewhere_titles_a_note_whatever_its_text_while_it_shows_no_words() -> Result<()> {
    use crate::note_kinds::NoteKind;
    use crate::sessions::keys as session_keys;
    use crate::text_format::MARKDOWN;
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let tallies = crate::tallies::Tallies::new(&store);
    let routines = crate::routines::Routines::new(&store);
    let wordless =
        |id: &str| -> Result<Option<Wordless>> { Ok(notes.by_id(id)?.map(|n| n.wordless())) };
    let shown =
        |id: &str| -> Result<Option<String>> { Ok(notes.by_id(id)?.map(|n| n.shown_name())) };
    let capture =
        |text: &str| -> Result<String> { Ok(notes.capture_as(text, MARKDOWN, None, None)?.id) };
    let merge_tally = |into: &str| -> Result<()> {
        let tally = notes.capture("Laps", None, None)?.id;
        tallies.add_field(&tally, "Laps", "", None, None)?;
        store.append(&tally, keys::MERGED, Some(into), None)?;
        Ok(())
    };
    let push_ups = notes.capture("Push-ups", None, None)?.id;
    tallies.add_field(&push_ups, "Times", "", None, None)?;
    let leave_session = |note: &str| -> Result<()> {
        routines.spawn_with(note, &daily()?, |id| {
            store.append(id, session_keys::POOL, Some(&push_ups), None)?;
            store.append(id, session_keys::COUNT, Some("1"), None)?;
            store.append(id, session_keys::RULE, Some("rolling"), None)?;
            Ok(())
        })?;
        Ok(())
    };
    for text in &showing_no_words() {
        let host = capture(text)?;
        assert_eq!(shown(&host)?, Some(String::new()), "{text}");
        merge_tally(&host)?;
        assert_eq!(wordless(&host)?, Some(Wordless::Tally), "{text}");
        let sport = capture(text)?;
        leave_session(&sport)?;
        assert_eq!(NoteKind::of(&store, &sport)?, NoteKind::Session, "{text}");
        assert_eq!(shown(&sport)?, Some(String::new()), "{text}");
        assert_eq!(wordless(&sport)?, Some(Wordless::Session), "{text}");
    }
    // One with words goes by them; what it would be titled without them
    // is never read.
    let named = capture("Lap log")?;
    merge_tally(&named)?;
    assert_eq!(NoteKind::of(&store, &named)?, NoteKind::Tally);
    assert_eq!(shown(&named)?, Some("Lap log".to_string()));
    // So does one whose words its text alone cannot tell (obf-1395).
    for text in [
        "[Lap log](https://example.org)",
        "```js\n```\nLap log",
        "| Lap | log |\n|-|-|",
    ] {
        let host = capture(text)?;
        merge_tally(&host)?;
        assert_eq!(NoteKind::of(&store, &host)?, NoteKind::Tally, "{text}");
        let name = shown(&host)?.unwrap_or_default();
        assert_eq!(dart_trim(&name), "Lap log", "{text}");
    }
    Ok(())
}

#[test]
fn a_note_is_told_by_its_text_alone_to_show_words_only_when_it_shows_some() -> Result<()> {
    use crate::markdown::table::HEADING_COLUMN_LINE as LINE;
    use crate::text_format::{MARKDOWN, PLAIN};
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let h = extracted_text::HEADER;
    // The samples the tests of the formatted text and of the text read
    // out use, the ways to hide words and mixes of them with words.
    let mut samples: Vec<String> = [
        "# Héading\r\n- **milk** 🧠\n\t* x\\y",
        "# Shop\r\n- **milk**\n\n> `x` [y](z)",
        "<b>bold</b>",
        "&amp;",
        "-x",
        "1.x",
        "1234567890. ten digits",
        "---",
        "    > four spaces",
        "[no link] (u)",
        "[a](u \"title\")",
        "[a [b](c)](d)",
        "**not bold** *nor* ~~this~~ `or` [this](u) ![or](this)",
        r"C:\path\*x \\ end\",
        "#tag snake_case my_tag _x_ a~b ~~",
        "| a | b |\n|---|:-:|\n| c | d |",
        "- | -\n|-|\nx",
        "a | b\n-|-",
        "a\nb\n| c | d |\n|---|---|\n# e",
        "```",
        "```\n```",
        "~~~ x\n~~~",
        "```sh\necho hi\n```",
        "☐ milk\n✅ eggs",
        "- ☐ milk",
        "||secret||",
        "a ||b|| c",
        "==x=={.green}",
        "==x==",
        "[text]{.red .large}",
        "[word]{.ring}",
        "[a]{.from-1} [b]{.to-1}",
        "#a `#b` [#c](https://x.org/#d) #e\n# Heading #f",
        " -----8<-------- \r\n# Extracted text \r\nA",
        "-----8<--------\nA",
        "  \nShed",
        "",
        " \n\t",
        "#",
        "# ",
        "> ",
        "- ",
        "12. ",
        "`` ``",
        "**",
        "\u{a0}",
        "\u{feff}",
        "\u{2003}x",
        "\u{200b}",
        "[](https://example.org) Lap",
        "[]{.red} x",
        "1. one",
        "| a |\n|-|\n| | x",
    ]
    .into_iter()
    .map(str::to_string)
    .collect();
    samples.extend([
        format!("{LINE}\na|b\n-|-"),
        format!("{LINE}\nx"),
        format!("# T\r\n{LINE}\r\n| a | *b* |\r\n|---|---|\r\n|  | c |"),
        format!("{h}\nRECEIPT\nTotal"),
        format!("\n \n{h}\n\n  \nRECEIPT\n\nTotal"),
        format!("{h}\n{h}\nA\n{h}\nB"),
        format!("{h}\n \n"),
        h.to_string(),
        format!("Shed\n\n{h}\nA"),
        format!("![x](photo:{})", hash()),
        format!("{h}\nLap"),
    ]);
    samples.extend(showing_no_words());
    for format in [MARKDOWN, PLAIN] {
        for text in &samples {
            let note = notes.capture_as(text, format, None, None)?;
            if !certainly_shows_words(&note.text_format, &note.text) {
                continue;
            }
            let shown = notes.by_id(&note.id)?.map(|n| n.shown_name());
            assert!(shown.is_some_and(|s| !s.is_empty()), "{format}: {text:?}");
        }
    }
    // And mixes of the marks, as a Note's name would be worked out.
    let alphabet = [
        " ",
        "\n",
        "\r\n",
        "\t",
        "|",
        "-",
        ":",
        "[",
        "]",
        "(",
        ")",
        "{",
        "}",
        ".",
        "=",
        "==",
        "1",
        "1.",
        "a",
        "é",
        "`",
        "```",
        "~",
        "~~~",
        "<!--",
        LINE,
        extracted_text::SCISSORS,
        "# Extracted text",
        "☐",
        "\u{a0}",
        "!",
        "\\",
        ".red",
        ".ring",
        "#",
        ">",
        "*",
        "_",
        "+",
        "||",
        "https://x.org",
    ];
    let mut seed: u64 = 1395;
    let mut next = |n: usize| {
        seed = seed
            .wrapping_mul(6364136223846793005)
            .wrapping_add(1442695040888963407);
        (seed >> 33) as usize % n.max(1)
    };
    for _ in 0..5000 {
        let mut text = String::new();
        for _ in 0..next(12) {
            text.push_str(alphabet[next(alphabet.len())]);
        }
        for format in [MARKDOWN, PLAIN] {
            if !certainly_shows_words(format, &text) {
                continue;
            }
            let shown = name_shown(format, &shown_text(&text, true, &[]));
            assert!(!shown.is_empty(), "{format}: {text:?}");
        }
    }
    // A text with words and none of the marks is told by itself.
    assert!(certainly_shows_words(MARKDOWN, "# Lap log"));
    assert!(certainly_shows_words(PLAIN, "[](x)"));
    assert!(!certainly_shows_words(MARKDOWN, "[](x)"));
    assert!(!certainly_shows_words(PLAIN, " \n"));
    Ok(())
}

#[test]
fn a_note_of_every_kind_without_words_is_titled_by_its_kind_a_plain_one_as_a_plain_note()
-> Result<()> {
    use crate::note_kinds::NoteKind;
    use crate::sessions::{SessionRule, Sessions};
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let tallies = crate::tallies::Tallies::new(&store);
    let picked = notes.capture("Push-ups", None, None)?;
    tallies.add_field(&picked.id, "Times", "", None, None)?;
    let pool = [picked.id];
    let every = [
        NoteKind::Plain,
        NoteKind::Checklist,
        NoteKind::ShoppingList,
        NoteKind::Tally,
        NoteKind::Session,
        NoteKind::Login,
        NoteKind::Person,
        NoteKind::Account,
    ];
    for kind in every {
        let id = notes.capture("", None, None)?.id;
        // A kind added to NoteKind breaks this match until the walk makes
        // one of it too (obf-1389).
        match kind {
            NoteKind::Plain => {}
            NoteKind::Checklist => crate::checklists::Checklists::new(&store).make(&id)?,
            NoteKind::ShoppingList => {
                crate::shopping_lists::ShoppingLists::new(&store).make(&id)?
            }
            NoteKind::Tally => {
                tallies.add_field(&id, "Times", "", None, None)?;
            }
            NoteKind::Session => {
                Sessions::new(&store).spawn(&id, &daily()?, &pool, 1, SessionRule::Rolling)?;
            }
            NoteKind::Login => crate::logins::Logins::new(&store).make(&id)?,
            NoteKind::Person => crate::person_notes::PersonNotes::new(&store).make(&id)?,
            NoteKind::Account => {
                crate::account_notes::AccountNotes::new(&store).make(&id, "EUR")?
            }
        }
        assert_eq!(NoteKind::of(&store, &id)?, kind);
        let titled = notes.by_id(&id)?.map(|n| n.wordless());
        if kind == NoteKind::Plain {
            assert_eq!(titled, Some(Wordless::Plain));
        } else {
            assert!(
                titled.is_some_and(|w| w != Wordless::Photo && w != Wordless::Plain),
                "{kind:?} is titled {titled:?}"
            );
        }
    }
    Ok(())
}

#[test]
fn a_note_without_typed_text_is_named_by_the_text_read_out_of_its_files() -> Result<()> {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let named = |id: &str| -> Result<Option<(String, String)>> {
        Ok(notes
            .by_id(id)?
            .map(|n| (n.shown_name(), n.calendar_text())))
    };
    let pair = |name: &str, calendar: &str| Some((name.to_string(), calendar.to_string()));
    // As its own text, from the first line with words after the block's
    // header, for the calendar too.
    let memo = notes.capture_with("", None, None, &[], &[voice(1)])?;
    let call = "\n  Call the plumber  \nabout the leak\n";
    notes.set_transcript(&memo.id, &memo.recordings[0], call)?;
    let read = extracted("Call the plumber  \nabout the leak");
    assert_eq!(notes.by_id(&memo.id)?.map(|n| n.text), Some(read.clone()));
    let name = "Call the plumber  \nabout the leak";
    assert_eq!(named(&memo.id)?, pair(name, name));
    // Not by a Transcript a version before kept beside it.
    let old = notes.capture_with("", None, None, &[], &[voice(2)])?;
    let plumber = Some("Call the plumber");
    store.append(
        &old.id,
        &keys::transcript(&old.recordings[0]),
        plumber,
        None,
    )?;
    assert_eq!(named(&old.id)?, pair("", ""));
    assert_eq!(
        notes.by_id(&old.id)?.map(|n| n.wordless()),
        Some(Wordless::VoiceRecording)
    );
    // By its own text first while it has any.
    let groceries = notes.capture_with("Groceries", None, None, &[], &[voice(3)])?;
    notes.set_transcript(&groceries.id, &groceries.recordings[0], "Milk")?;
    let text = format!("Groceries\n\n{}", extracted("Milk"));
    assert_eq!(named(&groceries.id)?, pair(&text, &text));
    // By nothing while nothing was read out of it, titled by what it
    // holds.
    let untranscribed = notes.capture_with("", None, None, &[], &[voice(4)])?;
    let silent = notes.capture_with("", None, None, &[], &[voice(5)])?;
    notes.set_transcript(&silent.id, &silent.recordings[0], "  ")?;
    for id in [&untranscribed.id, &silent.id] {
        assert_eq!(named(id)?, pair("", ""));
        assert_eq!(
            notes.by_id(id)?.map(|n| n.wordless()),
            Some(Wordless::VoiceRecording)
        );
    }
    // The calendar takes the first line with words after the header as
    // the title, the text from there as the description.
    let pills = notes.capture_with("", None, None, &[], &[voice(8)])?;
    notes.set_transcript(&pills.id, &pills.recordings[0], "Pills\nthe blue")?;
    let ten = crate::schedule::ClockTime::new(10, 0)
        .into_iter()
        .collect::<Vec<_>>();
    let schedule =
        crate::schedule::Schedule::new(crate::schedule::Day::new(2026, 1, 2), &ten, None)
            .ok_or_else(|| Error::Invalid("a schedule".into()))?;
    let routine = crate::Routines::new(&store).spawn(&pills.id, &schedule)?;
    let text = notes
        .by_id(&pills.id)?
        .map(|n| n.calendar_text())
        .unwrap_or_default();
    let events = crate::ics::routine_events(&routine, &text);
    let event = events
        .first()
        .ok_or_else(|| Error::Invalid("an event".into()))?;
    assert_eq!(event.summary, "Pills");
    assert_eq!(event.description, "Pills\nthe blue");
    Ok(())
}

#[test]
fn a_note_of_files_without_words_is_titled_by_its_first_files_name() -> Result<()> {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let titled = |id: &str| -> Result<Option<(Wordless, String)>> {
        Ok(notes.by_id(id)?.map(|n| (n.wordless(), n.wordless_name())))
    };
    let file = |name: &'static str, byte: &'static [u8]| NewFile {
        name,
        media_type: "",
        bytes: byte,
        pages: None,
    };
    let lease = notes.capture_with_files(
        "",
        None,
        None,
        &[],
        &[],
        &[file("Lease 2026.pdf", &[1]), file("Plan.zip", &[2])],
    )?;
    let nameless = notes.capture_with_files("", None, None, &[], &[], &[file("", &[3])])?;
    let with_photo =
        notes.capture_with_files("", None, None, &[photo(1)], &[], &[file("a.pdf", &[4])])?;
    let with_voice =
        notes.capture_with_files("", None, None, &[], &[voice(1)], &[file("b.pdf", &[5])])?;
    let file_of = |name: &str| Some((Wordless::File, name.to_string()));
    assert_eq!(titled(&lease.id)?, file_of("Lease 2026.pdf"));
    assert_eq!(titled(&nameless.id)?, file_of(""));
    assert_eq!(
        titled(&with_photo.id)?,
        Some((Wordless::Photo, String::new()))
    );
    assert_eq!(
        titled(&with_voice.id)?,
        Some((Wordless::VoiceRecording, String::new()))
    );
    // The file went, its text a version before kept beside it stayed:
    // still titled by it.
    let rent = notes.capture_with_files("", None, None, &[], &[], &[file("Rent.txt", &[6])])?;
    let hash = rent.attachments[0].hash.clone();
    store.append(&rent.id, &keys::file_text(&hash), Some("500 EUR"), None)?;
    notes.remove_attachment(&rent.id, &hash)?;
    assert_eq!(notes.by_id(&rent.id)?.map(|n| n.attachments.len()), Some(0));
    assert_eq!(titled(&rent.id)?, file_of("Rent.txt"));
    let words = notes.capture("Words", None, None)?;
    assert_eq!(titled(&words.id)?, Some((Wordless::Plain, String::new())));
    Ok(())
}

#[test]
fn a_list_without_a_name_is_titled_by_its_kind() -> Result<()> {
    use crate::{Checklists, ShoppingLists};
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let wordless =
        |id: &str| -> Result<Option<Wordless>> { Ok(notes.by_id(id)?.map(|n| n.wordless())) };
    let socks = notes.capture("Socks\nTent", None, None)?.id;
    Checklists::new(&store).make_from_text(&socks)?;
    assert_eq!(wordless(&socks)?, Some(Wordless::Checklist));
    let milk = notes.capture("Milk", None, None)?.id;
    ShoppingLists::new(&store).make_from_text(&milk)?;
    assert_eq!(wordless(&milk)?, Some(Wordless::ShoppingList));
    assert_eq!(Wordless::ShoppingList.name(), "shoppingList");
    // What it holds wins.
    let receipt = notes
        .capture_with("Bread", None, None, &[photo(1)], &[])?
        .id;
    ShoppingLists::new(&store).make_from_text(&receipt)?;
    assert_eq!(wordless(&receipt)?, Some(Wordless::Photo));
    // Back to a plain Note, and a kind no app writes, a Plain Note
    // (obf-1395).
    Checklists::new(&store).to_plain(&socks)?;
    assert_eq!(wordless(&socks)?, Some(Wordless::Plain));
    store.append(&milk, crate::checklists::keys::KIND, Some("tally:x"), None)?;
    assert_eq!(wordless(&milk)?, Some(Wordless::Plain));
    Ok(())
}

#[test]
fn writes_check_what_they_write_to() -> Result<()> {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    assert!(notes.capture("x", Some("area:none"), None).is_err());
    let a = notes.capture("  kept as typed ", None, None)?;
    assert_eq!(a.text, "  kept as typed ");
    assert!(notes.edit(&a.id, "   ").is_err());
    assert!(notes.edit("note:none", "x").is_err());
    assert!(notes.amend(&a.id, "").is_err());
    assert!(notes.file(&a.id, "topic:none").is_err());
    assert!(notes.merge(&a.id, &a.id).is_err());
    assert!(notes.merge(&a.id, "note:none").is_err());
    notes.edit(&a.id, " fixed ")?;
    assert_eq!(notes.by_id(&a.id)?.map(|n| n.text), Some("fixed".into()));
    let b = notes.capture("other", None, Some(Duration::minutes(10)))?;
    notes.trash(&b.id)?;
    assert!(notes.merge(&a.id, &b.id).is_err());
    notes.restore(&b.id)?;
    notes.merge(&a.id, &b.id)?;
    assert_eq!(notes.sections(&b.id)?.len(), 1);
    assert_eq!(
        store.current(&b.id, keys::NUDGE)?.as_deref(),
        Some("2026-01-01T10:10:06.000Z")
    );
    Ok(())
}

#[test]
fn the_sections_of_many_notes_read_at_once_are_those_of_each() -> Result<()> {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let plain = notes.capture("plain", None, None)?;
    let amended = notes.capture("amended", None, None)?;
    notes.amend(&amended.id, "amend")?;
    // A chain a → b → c, with Amends on a and b, read for all three.
    let a = notes.capture("a", None, None)?;
    notes.amend(&a.id, "a amend")?;
    let b = notes.capture("b", None, None)?;
    notes.amend(&b.id, "b amend")?;
    let c = notes.capture("c", None, None)?;
    notes.merge(&a.id, &b.id)?;
    notes.merge(&b.id, &c.id)?;
    // Two Notes merged into each other, and a Merge into a Note gone.
    let x = notes.capture("x", None, None)?;
    let y = notes.capture("y", None, None)?;
    notes.amend(&y.id, "y amend")?;
    store.append(&x.id, keys::MERGED, Some(&y.id), None)?;
    store.append(&y.id, keys::MERGED, Some(&x.id), None)?;
    let lost = notes.capture("lost", None, None)?;
    store.append(&lost.id, keys::MERGED, Some("note:never-synced"), None)?;
    notes.amend(&lost.id, "lost amend")?;
    // A Section whose Note never arrived.
    let orphan = "section:orphan";
    store.append(orphan, keys::TYPE, Some(keys::TYPE_SECTION), None)?;
    store.append(orphan, keys::NOTE, Some("note:never-synced"), None)?;
    store.append(orphan, keys::TEXT, Some("orphan"), None)?;
    let at = dart_iso(store.now());
    store.append(orphan, keys::CAPTURED, Some(&at), None)?;

    let mut ids: Vec<String> = [&plain, &amended, &a, &b, &c, &x, &y, &lost]
        .iter()
        .map(|n| n.id.clone())
        .collect();
    ids.push("note:never-synced".into());
    ids.push("note:unknown".into());
    let read = notes.sections_of(&ids)?;
    assert_eq!(read.len(), ids.len());
    for id in &ids {
        assert_eq!(read.get(id), Some(&notes.sections(id)?), "{id}");
        let alone = notes.sections_of(std::slice::from_ref(id))?;
        assert_eq!(alone.get(id), read.get(id), "{id}");
    }
    let texts = |id: &str| -> Vec<String> {
        read.get(id)
            .map(|list| list.iter().map(|s| s.text.clone()).collect())
            .unwrap_or_default()
    };
    assert_eq!(texts(&b.id), ["b amend"]);
    assert_eq!(texts(&c.id), ["a", "a amend", "b", "b amend"]);
    assert!(
        read.get(&c.id)
            .into_iter()
            .flatten()
            .all(|s| s.note_id == c.id)
    );
    assert_eq!(texts("note:never-synced"), ["orphan"]);
    assert_eq!(read.get("note:unknown"), Some(&Vec::new()));
    assert!(notes.sections_of(&[])?.is_empty());
    Ok(())
}

#[test]
fn a_plain_text_becomes_formatted_at_its_first_format_and_stays_so() -> Result<()> {
    use crate::text_format::{MARKDOWN, PLAIN};
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let shop = notes.capture_as("# Shop", MARKDOWN, None, None)?;
    assert_eq!(
        store.current(&shop.id, keys::TEXT)?.as_deref(),
        Some(r##"{"format":"markdown","text":"# Shop"}"##)
    );
    let section = notes.amend_as(&shop.id, "~~old~~ new", MARKDOWN)?;
    assert_eq!(section.visible_text(), "old new");
    assert!(notes.capture_as("x", "x-future", None, None).is_err());
    let note = notes.capture("Call mum", None, None)?;
    notes.edit(&note.id, "Call mum later")?;
    let format =
        |id: &str| -> Result<Option<String>> { Ok(notes.by_id(id)?.map(|n| n.text_format)) };
    assert_eq!(format(&note.id)?.as_deref(), Some(PLAIN));
    notes.edit_as(&note.id, "Call **mum**", MARKDOWN)?;
    // An edit without a format, or asking for plain, keeps it formatted.
    notes.edit(&note.id, "Call **mum** now")?;
    notes.edit_as(&note.id, "Call mum", PLAIN)?;
    assert_eq!(
        store.current(&note.id, keys::TEXT)?.as_deref(),
        Some(r#"{"format":"markdown","text":"Call mum"}"#)
    );
    assert!(notes.edit_as(&note.id, "x", "x-future").is_err());
    // set_format makes a plain text formatted, never back.
    let list = notes.capture("- milk", None, None)?;
    notes.set_format(&list.id, MARKDOWN)?;
    assert_eq!(format(&list.id)?.as_deref(), Some(MARKDOWN));
    let entries = store.history(&list.id)?.len();
    notes.set_format(&list.id, PLAIN)?;
    notes.set_format(&list.id, MARKDOWN)?;
    assert_eq!(store.history(&list.id)?.len(), entries);
    Ok(())
}

#[test]
fn a_code_text_keeps_its_glyphs_its_format_and_has_no_boxes()
-> std::result::Result<(), Box<dyn std::error::Error>> {
    use crate::text_format::{CODE, MARKDOWN, PLAIN};
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let stored = |id: &str| store.current(id, keys::TEXT);
    let note = notes.capture_as("☐ echo", CODE, None, None)?;
    assert_eq!(
        stored(&note.id)?.as_deref(),
        Some(r#"{"format":"code","text":"☐ echo"}"#)
    );
    let read = notes.by_id(&note.id)?.ok_or("the Note")?;
    assert!(read.boxes.is_empty());
    assert_eq!(read.visible_text(), "☐ echo");
    // An edit keeps it code, whatever format it asks.
    notes.edit(&note.id, "ls -l")?;
    notes.edit_as(&note.id, "**ls**", MARKDOWN)?;
    notes.edit_as(&note.id, "ls -la", PLAIN)?;
    assert_eq!(
        stored(&note.id)?.as_deref(),
        Some(r#"{"format":"code","text":"ls -la"}"#)
    );
    // A box with its id that came in a code text is no box.
    let boxed = format!("☐{} x", text_boxes::encode_id("ab12"));
    let came = notes.capture("x", None, None)?;
    let value = StoredText::of(CODE, &boxed, text_format::VERSION).encode();
    store.append(&came.id, keys::TEXT, Some(&value), None)?;
    let came = notes.by_id(&came.id)?.ok_or("the Note")?;
    assert!(came.boxes.is_empty());
    assert_eq!(came.visible_text(), "☐ x");
    // Its words are found.
    let grep = notes.capture_as("grep -r **needle** .", CODE, None, None)?;
    let found = crate::search::Search::new(&store).notes("**needle**", None)?;
    assert_eq!(found.iter().map(|n| &n.id).collect::<Vec<_>>(), [&grep.id]);
    Ok(())
}

#[test]
fn set_format_puts_a_plain_or_formatted_text_into_code_and_back()
-> std::result::Result<(), Box<dyn std::error::Error>> {
    use crate::text_format::{CODE, MARKDOWN, PLAIN};
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let stored = |id: &str| store.current(id, keys::TEXT);
    let format =
        |id: &str| -> Result<Option<String>> { Ok(notes.by_id(id)?.map(|n| n.text_format)) };
    let note = notes.capture("# comment\necho hi", None, None)?;
    notes.set_format(&note.id, MARKDOWN)?;
    notes.set_format(&note.id, CODE)?;
    assert_eq!(
        stored(&note.id)?.as_deref(),
        Some(r##"{"format":"code","text":"# comment\necho hi"}"##)
    );
    let entries = store.history(&note.id)?.len();
    notes.set_format(&note.id, CODE)?;
    assert_eq!(store.history(&note.id)?.len(), entries);
    notes.set_format(&note.id, PLAIN)?;
    assert_eq!(
        stored(&note.id)?.as_deref(),
        Some(r##"{"format":"plain","text":"# comment\necho hi"}"##)
    );
    notes.set_format(&note.id, CODE)?;
    notes.set_format(&note.id, MARKDOWN)?;
    assert_eq!(format(&note.id)?.as_deref(), Some(MARKDOWN));
    // A formatted text still never goes back to plain.
    notes.set_format(&note.id, PLAIN)?;
    assert_eq!(format(&note.id)?.as_deref(), Some(MARKDOWN));
    // Into code a text goes as it shows; back, its glyphs are boxes.
    let list = notes.capture("☐ milk ☐ eggs", None, None)?;
    Boxes::new(&store).tick(
        &list.id,
        &list.boxes[0].id,
        crate::text_boxes::BoxState::Done,
    )?;
    notes.set_format(&list.id, CODE)?;
    assert_eq!(
        stored(&list.id)?.as_deref(),
        Some(r#"{"format":"code","text":"✅ milk ☐ eggs"}"#)
    );
    notes.set_format(&list.id, PLAIN)?;
    let back = notes.by_id(&list.id)?.ok_or("the Note")?;
    assert_eq!(back.boxes.len(), 2);
    assert_eq!(back.visible_text(), "✅ milk ☐ eggs");
    // A code Note becomes no Checklist or Shopping List.
    let script = notes.capture_as("Script\nls\npwd", CODE, None, None)?;
    let lists = crate::checklists::Checklists::new(&store);
    let shopping = crate::shopping_lists::ShoppingLists::new(&store);
    assert!(!lists.may_make(&script.id)?);
    assert!(!shopping.may_make(&script.id)?);
    notes.set_format(&script.id, PLAIN)?;
    assert!(lists.may_make(&script.id)?);
    assert!(shopping.may_make(&script.id)?);
    Ok(())
}

#[test]
fn a_photo_text_read_out_into_a_formatted_text_reads_as_itself() -> Result<()> {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let note = notes.capture_full(
        "**Todo**",
        crate::text_format::MARKDOWN,
        None,
        None,
        &[photo(1)],
        &[],
        &[],
    )?;
    notes.set_photo_text(&note.id, &note.photos[0], "2*3*4 and #tag_x\n- not a list ")?;
    let got = notes
        .by_id(&note.id)?
        .ok_or(Error::Invalid("gone".into()))?;
    assert_eq!(
        got.text,
        format!(
            "**Todo**\n\n{}",
            extracted("2\\*3\\*4 and #tag_x\n\\- not a list")
        )
    );
    assert!(
        got.visible_text()
            .ends_with("Extracted text\n2*3*4 and #tag_x\n- not a list")
    );
    // Into a plain text it goes as it is.
    let plain = notes.capture_with("Plain", None, None, &[photo(2)], &[])?;
    notes.set_photo_text(&plain.id, &plain.photos[0], "*x*")?;
    let read = notes
        .by_id(&plain.id)?
        .ok_or(Error::Invalid("gone".into()))?;
    assert_eq!(read.text, format!("Plain\n\n{}", extracted("*x*")));
    Ok(())
}

#[test]
fn a_checklist_or_shopping_list_keeps_the_text_formatted() -> Result<()> {
    use crate::text_format::MARKDOWN;
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let format =
        |id: &str| -> Result<Option<String>> { Ok(notes.by_id(id)?.map(|n| n.text_format)) };
    let packing = notes.capture_as("**Packing**\n- socks", MARKDOWN, None, None)?;
    let checklists = crate::Checklists::new(&store);
    checklists.make(&packing.id)?;
    assert_eq!(
        store.current(&packing.id, keys::TEXT)?.as_deref(),
        Some(r#"{"format":"markdown","text":"**Packing**"}"#)
    );
    checklists.to_plain(&packing.id)?;
    assert_eq!(format(&packing.id)?.as_deref(), Some(MARKDOWN));
    let weekly = notes.capture_as("# Weekly\nmilk", MARKDOWN, None, None)?;
    let shopping = crate::ShoppingLists::new(&store);
    shopping.make(&weekly.id)?;
    assert_eq!(format(&weekly.id)?.as_deref(), Some(MARKDOWN));
    shopping.to_plain(&weekly.id, &|utc| utc.naive_utc())?;
    assert_eq!(format(&weekly.id)?.as_deref(), Some(MARKDOWN));
    Ok(())
}

#[test]
fn a_text_in_an_unknown_format_is_never_overwritten_here() -> Result<()> {
    const FUTURE: &str = r##"{"format":"x-future","text":"# Heading"}"##;
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let a = notes.capture("x", None, None)?;
    assert_eq!(
        store.current(&a.id, keys::TEXT)?.as_deref(),
        Some(r#"{"format":"plain","text":"x"}"#)
    );
    store.append(&a.id, keys::TEXT, Some("Old milk"), None)?;
    let old = notes.by_id(&a.id)?.ok_or(Error::Invalid("note".into()))?;
    assert_eq!((old.text.as_str(), old.text_editable), ("Old milk", true));
    store.append(&a.id, keys::TEXT, Some(FUTURE), None)?;
    let other = notes.capture("Other", None, None)?;
    let note = notes.by_id(&a.id)?.ok_or(Error::Invalid("note".into()))?;
    assert_eq!(note.text, "# Heading");
    assert_eq!(note.text_format, "x-future");
    assert!(!note.text_editable);
    assert!(notes.edit(&a.id, "Plain now").is_err());
    // Amend adds a Section; Merge points at the other Note.
    let section = notes.amend(&a.id, "Amended")?;
    assert!(section.text_editable);
    notes.merge(&a.id, &other.id)?;
    assert_eq!(store.current(&a.id, keys::TEXT)?.as_deref(), Some(FUTURE));
    store.append(&section.id, keys::TEXT, Some(FUTURE), None)?;
    let shown = notes.sections(&other.id)?;
    assert_eq!(shown.len(), 2);
    assert!(
        shown
            .iter()
            .all(|s| !s.text_editable && s.text == "# Heading")
    );
    Ok(())
}

#[test]
fn a_text_in_a_later_structure_is_never_overwritten_here() -> Result<()> {
    const LATER: &str = r#"{"format":"plain","more":1,"text":"Later milk","v":2}"#;
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let a = notes.capture("x", None, None)?;
    store.append(&a.id, keys::TEXT, Some(LATER), None)?;
    let note = notes.by_id(&a.id)?.ok_or(Error::Invalid("note".into()))?;
    assert_eq!(note.text, "Later milk");
    assert_eq!(note.text_version, 2);
    assert!(!note.text_editable);
    assert!(notes.edit(&a.id, "Plain now").is_err());
    let section = notes.amend(&a.id, "Amended")?;
    store.append(&section.id, keys::TEXT, Some(LATER), None)?;
    let shown = notes.sections(&a.id)?;
    assert_eq!(shown.len(), 1);
    assert_eq!(shown[0].text_version, 2);
    assert!(!shown[0].text_editable);
    assert_eq!(store.current(&a.id, keys::TEXT)?.as_deref(), Some(LATER));
    Ok(())
}

// ------------------------------------------ removing media (ADR 0020)

use crate::lan::{Joining, answer_sync_inviting, apply_answer_as, sync_request_as};
use crate::shared::{AreaRole, Invite};
use crate::signing::SigningKey;
use crate::store::Clock;
use crate::sync::split_blob_ref;
use crate::{PairedDevice, Search};
use chrono::TimeZone;
use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;

/// Devices sharing one clock, a second per read, so they write in a
/// known order; each with a Profile of its own.
struct Devices(Arc<AtomicI64>);

impl Devices {
    fn new() -> Devices {
        Devices(Arc::new(AtomicI64::new(0)))
    }

    fn device(&self, seed: u8, name: &str) -> Result<Store> {
        let ticks = Arc::clone(&self.0);
        let clock: Clock = Box::new(move || {
            let n = ticks.fetch_add(1, Ordering::SeqCst) + 1;
            let start = Utc.with_ymd_and_hms(2026, 3, 1, 9, 0, 0).single();
            start.unwrap_or_default() + Duration::seconds(n)
        });
        let store = Store::in_memory(clock, move || Ok(SigningKey::from_seed([seed; 32])))?;
        crate::profile::OwnProfile::new(&store).apply_defaults(name, None)?;
        Ok(store)
    }
}

#[test]
fn a_discarded_note_is_gone_at_once_without_the_trash() -> Result<()> {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let note = notes.capture_with("milk", None, None, &[], &[voice(1)])?;
    let kept = notes.capture("kept", None, None)?;
    notes.discard(&note.id)?;
    assert!(notes.by_id(&note.id)?.is_none());
    let ids: Vec<String> = notes.all()?.into_iter().map(|n| n.id).collect();
    assert_eq!(ids, [kept.id]);
    assert!(notes.trashed()?.is_empty());
    assert!(notes.untranscribed()?.is_empty());
    assert!(notes.discard(&note.id).is_err());
    let frog = notes.capture("frog", None, None)?;
    crate::Frogs::new(&store).spawn(&frog.id)?;
    assert!(notes.discard(&frog.id).is_err(), "it spawned a Frog");
    assert!(notes.by_id(&frog.id)?.is_some());
    Ok(())
}

/// Stand-ins: a JPEG start, so the store keeps the photo as it is.
fn photo(n: u8) -> Vec<u8> {
    vec![0xFF, 0xD8, 0xFF, 0xD9, n]
}

fn voice(n: u8) -> Vec<u8> {
    vec![0x52, 0x49, 0x46, 0x46, n]
}

/// `text` as a block read out of a file puts it into a plain Note's text
/// (obf-1234).
fn extracted(text: &str) -> String {
    format!("{}\n{text}", extracted_text::HEADER)
}

/// The wall clock at UTC.
fn wall(utc: DateTime<Utc>) -> chrono::NaiveDateTime {
    utc.naive_utc()
}

/// A Note with a photo and a recording; with `old`, their texts beside
/// them as versions before obf-1234 kept them, else read out into its
/// text.
fn with_texts(
    store: &Store,
    place: Option<&str>,
    n: u8,
    old: bool,
) -> Result<(String, String, String)> {
    let notes = Notes::new(store);
    let note = notes.capture_with("Dentist", place, None, &[photo(n)], &[voice(n)])?;
    let (p, r) = (note.photos[0].clone(), note.recordings[0].clone());
    if old {
        store.append(&note.id, &keys::ocr(&p), Some("Dr. Weber, Mon 9-12"), None)?;
        store.append(
            &note.id,
            &keys::transcript(&r),
            Some("Bring the old X-ray"),
            None,
        )?;
    } else {
        notes.set_photo_text(&note.id, &p, "Dr. Weber, Mon 9-12")?;
        notes.set_transcript(&note.id, &r, "Bring the old X-ray")?;
    }
    Ok((note.id, p, r))
}

/// The text of a Note `with_texts` captured, its texts read out.
fn dentist() -> String {
    format!(
        "Dentist\n\n{}\n\n{}",
        extracted("Dr. Weber, Mon 9-12"),
        extracted("Bring the old X-ray")
    )
}

/// The fields of the entries `store` wrote after `mark`.
fn fields_after(store: &Store, mark: i64) -> Result<Vec<String>> {
    Ok(store
        .entries_after(mark)?
        .into_iter()
        .map(|e| e.field)
        .collect())
}

/// The blobs `to` lacks, carried over from `from`.
fn carry(from: &Store, to: &Store) -> Result<()> {
    for reference in to.missing_blobs()? {
        let (kind, hash) = split_blob_ref(&reference);
        if let Some(bytes) = from.blob(kind, hash) {
            to.put_blob(kind, hash, &bytes)?;
        }
    }
    Ok(())
}

/// One LAN session without the network, the blobs after it both
/// ways: `joiner` joins `host`, which invites it when `inviting`.
/// Both remember each other, as the apps do.
fn exchange(joiner: &Store, host: &Store, inviting: Option<&Invite>) -> TestResult {
    let host_id = host.device_id()?;
    let joiner_id = joiner.device_id()?;
    let shared = inviting.is_some() || joiner.is_shared_peer(&host_id)?;
    let joining = match inviting {
        Some(_) => Joining::Invited,
        None => Joining::Plain,
    };
    let vector = host.version_vector()?;
    let request = sync_request_as(joiner, &vector, "Phone", &host_id, "", joining)?;
    let (answer, _) = answer_sync_inviting(host, &request, "Desk", inviting)?.ok_or("an answer")?;
    apply_answer_as(joiner, &answer, shared, None)?;
    for (store, id) in [(host, &joiner_id), (joiner, &host_id)] {
        store.remember_device(&PairedDevice {
            id: id.clone(),
            name: "Other".into(),
            fingerprint: String::new(),
            host: None,
            port: None,
            last_sync: store.now(),
            shared,
        })?;
    }
    carry(host, joiner)?;
    carry(joiner, host)?;
    Ok(())
}

fn found(store: &Store, query: &str) -> Result<Vec<String>> {
    Ok(Search::new(store)
        .notes(query, None)?
        .into_iter()
        .map(|n| n.id)
        .collect())
}

fn note(store: &Store, id: &str) -> Result<Note> {
    Notes::new(store)
        .by_id(id)?
        .ok_or_else(|| Error::Invalid(format!("no Note {id}")))
}

/// Ann's Household shared with Ben as a Member, and her private
/// Health beside it: (area, private).
fn household(
    ann: &Store,
    ben: &Store,
) -> std::result::Result<(String, String), Box<dyn std::error::Error>> {
    let places = Places::new(ann);
    let area = ann.share(&places.add_area("Household")?.id)?;
    let private = places.add_area("Health")?.id;
    let invite = Invite {
        area: area.clone(),
        role: AreaRole::Member,
    };
    exchange(ben, ann, Some(&invite))?;
    Ok((area, private))
}

/// The Transcript `with_texts` gives a recording, by its hash.
fn heard(r: &str) -> BTreeMap<String, String> {
    BTreeMap::from([(r.to_string(), "Bring the old X-ray".to_string())])
}

#[test]
fn the_photo_and_recording_go_and_the_text_read_out_of_them_stays_in_the_notes_text() -> TestResult
{
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let (id, p, r) = with_texts(&ann, None, 1, false)?;
    assert_eq!(note(&ann, &id)?.text, dentist());
    assert!(notes.may_remove_photo(&id, &p)?);
    assert!(notes.may_remove_recording(&id, &r)?);
    let mark = ann.current_seq()?;
    notes.remove_photo(&id, &p)?;
    assert_eq!(
        fields_after(&ann, mark)?,
        vec![keys::photo(&p)],
        "the photo's field alone"
    );
    let mark = ann.current_seq()?;
    notes.remove_recording(&id, &r)?;
    assert_eq!(
        fields_after(&ann, mark)?,
        vec![keys::audio(&r)],
        "the recording's field alone"
    );
    let read = note(&ann, &id)?;
    assert!(read.photos.is_empty() && read.recordings.is_empty());
    assert_eq!(read.text, dentist());
    assert!(read.removed_photos.is_empty() && read.removed_recordings.is_empty());
    assert!(read.photo_texts.is_empty() && read.transcripts.is_empty());
    assert!(read.removed_transcripts.is_empty());
    assert_eq!(ann.photo(&p), None);
    assert_eq!(ann.audio(&r), None);
    assert!(ann.missing_blobs()?.is_empty(), "not wanted back");
    assert!(!ann.knows_blob(&format!("photo/{p}"))?);
    assert_eq!(found(&ann, "weber")?, vec![id.clone()]);
    assert_eq!(found(&ann, "x-ray")?, vec![id.clone()]);
    assert!(!notes.may_remove_photo(&id, &p)?);
    assert_eq!(ann.current(&id, &keys::photo(&p))?, None);
    let last = ann.history(&id)?.pop().map(|e| e.field);
    assert_eq!(last, Some(keys::audio(&r)));
    Ok(())
}

#[test]
fn a_photo_or_recording_goes_whether_it_was_read_or_not_and_nothing_is_left_of_it() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let n = notes.capture_with("", None, None, &[photo(1), photo(2)], &[voice(1)])?;
    let (p1, p2, r) = (&n.photos[0], &n.photos[1], &n.recordings[0]);
    assert!(notes.set_photo_text(&n.id, p2, "   ")?);
    assert!(
        notes.remove_photo(&n.id, r).is_err(),
        "a recording is no photo"
    );
    assert!(!notes.may_remove_photo("note:none", p1)?);
    for hash in [p1, p2] {
        assert!(notes.may_remove_photo(&n.id, hash)?);
        notes.remove_photo(&n.id, hash)?;
        assert_eq!(ann.photo(hash), None);
    }
    let other = notes.capture_with("Hum", None, None, &[], &[voice(2)])?;
    let hum = &other.recordings[0];
    notes.set_transcript(&other.id, hum, "Words")?;
    for (id, hash) in [(&n.id, r), (&other.id, hum)] {
        assert!(notes.may_remove_recording(id, hash)?);
        notes.remove_recording(id, hash)?;
        let read = note(&ann, id)?;
        assert!(read.recordings.is_empty() && read.removed_recordings.is_empty());
        assert!(read.removed_transcripts.is_empty());
        assert_eq!(ann.audio(hash), None);
    }
    let read = note(&ann, &n.id)?;
    assert!(read.photos.is_empty() && read.removed_photos.is_empty());
    assert_eq!(read.text, "");
    assert_eq!(
        note(&ann, &other.id)?.text,
        format!("Hum\n\n{}", extracted("Words"))
    );
    assert!(notes.remove_recording(&n.id, r).is_err(), "gone already");
    assert!(!notes.may_remove_recording("note:none", r)?);
    Ok(())
}

#[test]
fn a_transcript_kept_beside_its_removed_recording_does_not_name_the_note_and_is_moved_in()
-> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let n = notes.capture_with("", None, None, &[], &[voice(1)])?;
    let r = &n.recordings[0];
    let call = "Call the bank\nabout the loan";
    ann.append(&n.id, &keys::transcript(r), Some(call), None)?;
    notes.remove_recording(&n.id, r)?;
    let read = note(&ann, &n.id)?;
    assert_eq!(read.text, "");
    assert_eq!(read.removed_recordings, vec![r.clone()]);
    assert_eq!(read.shown_name(), "");
    assert_eq!(read.calendar_text(), "");
    assert_eq!(read.wordless(), Wordless::VoiceRecording);
    assert_eq!(found(&ann, "loan")?, vec![n.id.clone()]);
    assert_eq!(notes.move_extracted_texts(&wall)?, 1);
    let read = note(&ann, &n.id)?;
    assert_eq!(read.text, extracted(call));
    assert!(read.removed_recordings.is_empty() && read.transcripts.is_empty());
    assert_eq!(found(&ann, "loan")?, vec![n.id.clone()]);
    Ok(())
}

#[test]
fn the_words_read_out_are_edited_and_deleted_as_typed_text_and_not_read_out_again() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let (id, p, _) = with_texts(&ann, None, 1, false)?;
    notes.remove_photo(&id, &p)?;
    assert_eq!(found(&ann, "weber")?, vec![id.clone()]);
    let tuesday = format!("Dentist\n\n{}", extracted("Dr. Weber, Tue 9-12"));
    notes.edit(&id, &tuesday)?;
    assert_eq!(note(&ann, &id)?.text, tuesday);
    notes.edit(&id, "Dentist")?;
    let read = note(&ann, &id)?;
    assert_eq!(read.text, "Dentist");
    assert!(read.photo_texts.is_empty() && read.transcripts.is_empty());
    assert!(found(&ann, "weber")?.is_empty());
    assert!(found(&ann, "x-ray")?.is_empty());
    assert!(notes.untranscribed()?.is_empty(), "read once");
    assert_eq!(notes.move_extracted_texts(&wall)?, 0);
    assert_eq!(note(&ann, &id)?.text, "Dentist");
    Ok(())
}

#[test]
fn a_text_in_a_format_not_known_here_takes_nothing_read_out_while_its_files_go() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let n = notes.capture_with("Dentist", None, None, &[photo(1)], &[voice(1)])?;
    let (p, r) = (&n.photos[0], &n.recordings[0]);
    let future = r#"{"format":"x-future","text":"T"}"#;
    ann.append(&n.id, keys::TEXT, Some(future), None)?;
    let mark = ann.current_seq()?;
    assert!(!notes.set_photo_text(&n.id, p, "Dr. Weber")?);
    assert!(ann.entries_after(mark)?.is_empty(), "nothing written");
    assert!(notes.may_remove_photo(&n.id, p)?);
    assert!(notes.may_remove_recording(&n.id, r)?);
    notes.remove_photo(&n.id, p)?;
    notes.remove_recording(&n.id, r)?;
    assert_eq!(
        fields_after(&ann, mark)?,
        vec![keys::photo(p), keys::audio(r)]
    );
    assert_eq!(ann.current(&n.id, keys::TEXT)?.as_deref(), Some(future));
    Ok(())
}

#[test]
fn a_file_removed_before_keeps_its_text_beside_the_note_until_it_is_moved_in() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let (id, p, r) = with_texts(&ann, None, 1, true)?;
    // As versions before obf-1084 wrote a removal.
    ann.append(&id, &keys::photo(&p), None, None)?;
    ann.append(&id, &keys::audio(&r), None, None)?;
    let read = note(&ann, &id)?;
    assert_eq!(read.text, "Dentist");
    assert_eq!(read.removed_photos, vec![p.clone()]);
    assert_eq!(read.removed_recordings, vec![r.clone()]);
    assert_eq!(
        read.photo_texts.get(&p).map(String::as_str),
        Some("Dr. Weber, Mon 9-12")
    );
    assert_eq!(read.transcripts, heard(&r));
    assert_eq!(found(&ann, "weber")?, vec![id.clone()]);
    assert_eq!(notes.move_extracted_texts(&wall)?, 1);
    let read = note(&ann, &id)?;
    assert_eq!(read.text, dentist());
    assert!(read.removed_photos.is_empty() && read.removed_recordings.is_empty());
    assert!(read.photo_texts.is_empty() && read.transcripts.is_empty());
    assert_eq!(found(&ann, "weber")?, vec![id.clone()]);
    Ok(())
}

#[test]
fn the_bytes_stay_while_another_note_shows_the_same_photo() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let (id, p, _) = with_texts(&ann, None, 1, false)?;
    let other = notes.capture_with("Same card", None, None, &[photo(1)], &[])?;
    assert_eq!(other.photos, vec![p.clone()]);
    notes.remove_photo(&id, &p)?;
    assert_eq!(ann.photo(&p), Some(photo(1)));
    assert!(ann.removed_blobs()?.is_empty());
    assert_eq!(note(&ann, &other.id)?.photos, vec![p.clone()]);
    Ok(())
}

#[test]
fn a_merged_note_keeps_the_text_in_its_section() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let (id, p, r) = with_texts(&ann, None, 1, false)?;
    let target = notes.capture("Health", None, None)?;
    notes.merge(&id, &target.id)?;
    assert!(notes.may_remove_photo(&id, &p)?);
    notes.remove_photo(&id, &p)?;
    notes.remove_recording(&id, &r)?;
    let sections = notes.sections(&target.id)?;
    let section = sections.first().ok_or("the Section")?;
    assert!(section.photos.is_empty() && section.removed_photos.is_empty());
    assert_eq!(section.text, dentist());
    assert!(section.photo_texts.is_empty());
    assert!(section.recordings.is_empty() && section.removed_recordings.is_empty());
    assert!(section.transcripts.is_empty());
    assert_eq!(note(&ann, &target.id)?.text, "Health");
    assert_eq!(ann.photo(&p), None);
    assert_eq!(found(&ann, "weber")?, vec![target.id.clone()]);
    Ok(())
}

#[test]
fn the_removal_reaches_another_own_device() -> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let desk = devices.device(3, "Ann")?;
    let (id, p, r) = with_texts(&ann, None, 1, false)?;
    exchange(&desk, &ann, None)?;
    assert!(desk.photo(&p).is_some() && desk.audio(&r).is_some());
    Notes::new(&ann).remove_photo(&id, &p)?;
    exchange(&desk, &ann, None)?;
    Notes::new(&desk).remove_recording(&id, &r)?;
    exchange(&desk, &ann, None)?;
    for store in [&ann, &desk] {
        let read = note(store, &id)?;
        assert!(read.photos.is_empty() && read.recordings.is_empty());
        assert_eq!(read.text, dentist());
        assert!(read.photo_texts.is_empty() && read.transcripts.is_empty());
        assert!(read.removed_recordings.is_empty());
        assert_eq!(store.photo(&p), None);
        assert_eq!(store.audio(&r), None);
        assert!(store.missing_blobs()?.is_empty());
        assert_eq!(found(store, "weber")?, vec![id.clone()]);
        assert_eq!(found(store, "x-ray")?, vec![id.clone()]);
    }
    Ok(())
}

#[test]
fn texts_read_out_on_two_devices_at_once_are_a_conflict_that_keeps_both() -> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let desk = devices.device(3, "Ann")?;
    let n = Notes::new(&ann).capture_with("Dentist", None, None, &[photo(1), photo(2)], &[])?;
    let (p1, p2) = (&n.photos[0], &n.photos[1]);
    exchange(&desk, &ann, None)?;
    Notes::new(&ann).set_photo_text(&n.id, p1, "Dr. Weber, Mon 9-12")?;
    Notes::new(&ann).remove_photo(&n.id, p1)?;
    Notes::new(&desk).set_photo_text(&n.id, p2, "Room 4")?;
    Notes::new(&desk).remove_photo(&n.id, p2)?;
    exchange(&desk, &ann, None)?;
    let conflict = ann.conflict_on(&n.id, keys::TEXT)?.ok_or("a Conflict")?;
    let mut texts: Vec<String> = conflict.versions.iter().map(|v| v.text().text).collect();
    texts.sort();
    let mut want = vec![
        format!("Dentist\n\n{}", extracted("Dr. Weber, Mon 9-12")),
        format!("Dentist\n\n{}", extracted("Room 4")),
    ];
    want.sort();
    assert_eq!(texts, want);
    // Photos removed meanwhile are none.
    assert!(ann.conflict_on(&n.id, &keys::photo(p1))?.is_none());
    assert!(ann.conflict_on(&n.id, &keys::photo(p2))?.is_none());
    assert!(note(&ann, &n.id)?.photos.is_empty());
    Ok(())
}

#[test]
fn a_removal_in_a_shared_area_reaches_the_member_and_the_manager() -> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let ben = devices.device(2, "Ben")?;
    let (area, _) = household(&ann, &ben)?;
    let (id, p, _) = with_texts(&ann, Some(&area), 1, false)?;
    let (own, own_p, own_r) = with_texts(&ben, Some(&area), 2, false)?;
    exchange(&ben, &ann, None)?;
    assert!(ben.photo(&p).is_some() && ann.photo(&own_p).is_some());
    assert!(!Notes::new(&ben).may_remove_photo(&id, &p)?);
    Notes::new(&ann).remove_photo(&id, &p)?;
    // A Member removes from their own Note, a Manager from anyone's.
    assert!(Notes::new(&ben).may_remove_photo(&own, &own_p)?);
    Notes::new(&ben).remove_photo(&own, &own_p)?;
    exchange(&ben, &ann, None)?;
    assert!(Notes::new(&ann).may_remove_recording(&own, &own_r)?);
    Notes::new(&ann).remove_recording(&own, &own_r)?;
    exchange(&ben, &ann, None)?;
    for store in [&ann, &ben] {
        let read = note(store, &id)?;
        assert!(read.photos.is_empty());
        assert_eq!(read.text, dentist());
        assert!(read.photo_texts.is_empty());
        let own_note = note(store, &own)?;
        assert_eq!(own_note.text, dentist());
        assert!(own_note.photo_texts.is_empty() && own_note.transcripts.is_empty());
        assert_eq!(store.photo(&p), None);
        assert_eq!(store.photo(&own_p), None);
        assert_eq!(store.audio(&own_r), None);
        assert!(store.missing_blobs()?.is_empty());
        assert_eq!(found(store, "weber")?.len(), 2);
    }
    Ok(())
}

#[test]
fn a_members_removal_on_anothers_note_is_refused_and_ignored() -> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let ben = devices.device(2, "Ben")?;
    let (area, _) = household(&ann, &ben)?;
    let (id, p, r) = with_texts(&ann, Some(&area), 1, true)?;
    exchange(&ben, &ann, None)?;
    assert!(!Notes::new(&ben).may_remove_photo(&id, &p)?);
    let mark = ben.current_seq()?;
    assert!(Notes::new(&ben).remove_photo(&id, &p).is_err());
    assert!(Notes::new(&ben).remove_recording(&id, &r).is_err());
    assert!(ben.entries_after(mark)?.is_empty(), "nothing written");
    // As a modified app would write it.
    let gone = StoredText::of(text_format::PLAIN, "Gone", text_format::VERSION).encode();
    ben.append(&id, keys::TEXT, Some(&gone), None)?;
    ben.append(&id, &keys::ocr(&p), None, None)?;
    ben.append(&id, &keys::photo(&p), None, None)?;
    ben.drop_removed_blobs()?;
    exchange(&ben, &ann, None)?;
    for store in [&ann, &ben] {
        let read = note(store, &id)?;
        assert_eq!(read.photos, vec![p.clone()]);
        assert_eq!(read.text, "Dentist");
        assert_eq!(
            read.photo_texts.get(&p).map(String::as_str),
            Some("Dr. Weber, Mon 9-12")
        );
        assert!(store.photo(&p).is_some());
    }
    Ok(())
}

#[test]
fn a_members_sound_of_ones_own_on_a_shared_routine_is_ignored_and_its_bytes_stay() -> TestResult {
    use crate::routines::{OWN_SOUND_KIND, Routines, keys as routine_keys};
    use crate::schedule::{ClockTime, Day, Frequency, Recurrence, Schedule};
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let ben = devices.device(2, "Ben")?;
    let (area, _) = household(&ann, &ben)?;
    let pills = Notes::new(&ann).capture("Pills", Some(&area), None)?.id;
    let eight: Vec<ClockTime> = ClockTime::new(8, 0).into_iter().collect();
    let daily = Recurrence::every(Frequency::Daily, 1);
    let schedule = Schedule::new(Day::new(2026, 3, 1), &eight, Some(daily)).ok_or("daily")?;
    let routine = Routines::new(&ann).spawn(&pills, &schedule)?.id;
    let ours = b"\0\0\0\x18ftypM4A \0\0\0\0ann".to_vec();
    Routines::new(&ann).set_own_sound(&routine, &ours, Some("Pills.m4a"), 2000)?;
    let x = sound_of(&ann, &routine)?;
    assert!(ann.blob_in(&format!("sound/{x}"), &HashSet::from([area.clone()]))?);
    exchange(&ben, &ann, None)?;
    assert_eq!(ben.sound(&x), Some(ours.clone()), "it went to the Member");
    // As a modified app would write it: Ben's own sound in its place,
    // Ann's let go.
    let theirs = b"\0\0\0\x18ftypM4A \0\0\0\0ben".to_vec();
    let y = ben.put_sound(&theirs)?;
    ben.append(
        &routine,
        &routine_keys::sound_file(&y),
        Some("{\"ms\":1}"),
        None,
    )?;
    ben.append(
        &routine,
        routine_keys::SOUND,
        Some(&format!("own:{y}")),
        None,
    )?;
    ben.append(&routine, &routine_keys::sound_file(&x), None, None)?;
    ben.drop_removed_blobs()?;
    exchange(&ben, &ann, None)?;
    for store in [&ann, &ben] {
        assert_eq!(sound_of(store, &routine)?, x);
        assert_eq!(store.sound(&x), Some(ours.clone()));
        assert!(store.removed_blobs()?.is_empty());
        assert!(store.missing_blobs()?.is_empty());
        assert!(!store.knows_blob(&format!("{OWN_SOUND_KIND}/{y}"))?);
    }
    assert_eq!(ann.sound(&y), None, "never taken in");
    Ok(())
}

/// The hash of the sound of one's own the Routine `id` rings with.
fn sound_of(store: &Store, id: &str) -> Result<String> {
    crate::routines::Routines::new(store)
        .by_id(id)?
        .and_then(|r| r.own_sound)
        .map(|o| o.hash)
        .ok_or_else(|| Error::Invalid(format!("no own sound on {id}")))
}

#[test]
fn another_persons_removal_outside_a_shared_area_keeps_the_bytes() -> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let ben = devices.device(2, "Ben")?;
    let (area, private) = household(&ann, &ben)?;
    let (id, p, _) = with_texts(&ann, Some(&area), 1, false)?;
    exchange(&ben, &ann, None)?;
    // Ann takes the Note out of the Shared Area; Ben has not seen it
    // and writes a removal as a modified app would.
    Notes::new(&ann).file(&id, &private)?;
    ben.append(&id, &keys::photo(&p), None, None)?;
    exchange(&ben, &ann, None)?;
    assert_eq!(ann.current(&id, &keys::photo(&p))?, None);
    assert!(ann.removed_blobs()?.is_empty());
    assert_eq!(ann.photo(&p), Some(photo(1)));
    Ok(())
}

#[test]
fn a_members_removal_of_the_transcript_kept_beside_anothers_removed_recording_is_ignored()
-> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let ben = devices.device(2, "Ben")?;
    let (area, _) = household(&ann, &ben)?;
    let (id, _, r) = with_texts(&ann, Some(&area), 1, true)?;
    Notes::new(&ann).remove_recording(&id, &r)?;
    exchange(&ben, &ann, None)?;
    // As a modified app would write it.
    ben.append(&id, &keys::transcript(&r), None, None)?;
    exchange(&ben, &ann, None)?;
    for store in [&ann, &ben] {
        let read = note(store, &id)?;
        assert_eq!(read.removed_recordings, vec![r.clone()]);
        assert_eq!(read.transcripts, heard(&r));
    }
    Ok(())
}

#[test]
fn a_removed_photo_leaves_the_shared_folder() -> TestResult {
    use crate::folder::{MemoryFolder, folder_sync, random_nonce};
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let desk = devices.device(3, "Ann")?;
    exchange(&desk, &ann, None)?;
    let (id, p, r) = with_texts(&ann, None, 1, false)?;
    let mut folder = MemoryFolder::default();
    let blobs = |folder: &MemoryFolder| folder.dirs.get("blobs").map_or(0, |b| b.len());
    folder_sync(&ann, &mut folder, &mut random_nonce)?;
    assert_eq!(blobs(&folder), 2);
    folder_sync(&desk, &mut folder, &mut random_nonce)?;
    assert!(desk.photo(&p).is_some());
    Notes::new(&ann).remove_photo(&id, &p)?;
    folder_sync(&ann, &mut folder, &mut random_nonce)?;
    assert_eq!(blobs(&folder), 1);
    folder_sync(&desk, &mut folder, &mut random_nonce)?;
    assert_eq!(desk.photo(&p), None);
    assert!(desk.audio(&r).is_some());
    assert_eq!(note(&desk, &id)?.text, dentist());
    Ok(())
}

#[test]
fn a_note_without_a_capture_time_is_no_note() -> Result<()> {
    let store = crate::store::tests::store();
    store.append("note:a", keys::TYPE, Some(keys::TYPE_NOTE), None)?;
    assert_eq!(Notes::new(&store).by_id("note:a")?, None);
    store.append(
        "note:a",
        keys::CAPTURED,
        Some("2026-01-01T10:00:00.000Z"),
        None,
    )?;
    let note = Notes::new(&store).by_id("note:a")?;
    assert!(note.is_some_and(|n| n.is_unsorted() && n.text.is_empty()));
    Ok(())
}

#[test]
fn names_read_only_the_strings_of_a_json_list() {
    let read = |json: Option<&str>| names(json);
    assert_eq!(read(None), Vec::<String>::new());
    assert_eq!(read(Some(r#"["Standup","Lunch"]"#)), ["Standup", "Lunch"]);
    // As the Dart core's `whereType<String>`: in their order, empty
    // and repeated ones kept.
    assert_eq!(
        read(Some(r#" ["Dentist",3,null,"",["x"],{"a":"b"},"Dentist"] "#)),
        ["Dentist", "", "Dentist"]
    );
    for garbled in [
        "",
        "not json",
        r#""Car kit""#,
        r#"{"name":"Car kit"}"#,
        "[]",
        r#"["a",]"#,
        "[\"a\"] x",
    ] {
        assert_eq!(read(Some(garbled)), Vec::<String>::new(), "{garbled:?}");
    }
}

#[test]
fn a_source_app_is_named_by_its_label_else_its_package() {
    let app = |label: Option<&str>| SourceApp {
        package: "com.whatsapp".into(),
        label: label.map(str::to_string),
    };
    assert_eq!(app(Some("WhatsApp")).name(), "WhatsApp");
    assert_eq!(app(Some(" WhatsApp\u{a0}")).name(), "WhatsApp");
    for blank in [None, Some(""), Some("  "), Some("\u{feff}\n")] {
        assert_eq!(app(blank).name(), "com.whatsapp", "{blank:?}");
    }
}

/// Writes `values` on `id`, as another version or Device might have.
fn put(store: &Store, id: &str, values: &[(&str, Option<&str>)]) -> Result<()> {
    for (field, value) in values {
        store.append(id, field, *value, None)?;
    }
    Ok(())
}

#[test]
fn notes_and_sections_read_their_capture_context() -> Result<()> {
    use crate::named_places::keys as place_keys;
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    for (id, name, centre, radius) in [
        ("namedplace:home", "Home", "52.52,13.405", "300.0"),
        ("namedplace:kitchen", "Kitchen", "52.521,13.405", "30.0"),
    ] {
        put(
            &store,
            id,
            &[
                (place_keys::TYPE, Some(place_keys::TYPE_NAMED_PLACE)),
                (place_keys::NAME, Some(name)),
                (place_keys::CENTRE, Some(centre)),
                (place_keys::RADIUS, Some(radius)),
            ],
        )?;
    }
    let shared = notes.capture("Shared in", None, None)?;
    assert_eq!(shared.context, CaptureContext::default());
    assert!(!shared.context.has_more());
    put(
        &store,
        &shared.id,
        &[
            (keys::LOCATION, Some("52.521,13.405")),
            (keys::SOURCE_PACKAGE, Some("com.whatsapp")),
            (keys::CALENDAR, Some(r#"["Standup"]"#)),
            (keys::BLUETOOTH, Some(r#"["Car kit"]"#)),
        ],
    )?;
    let context = note(&store, &shared.id)?.context;
    assert_eq!(context.location, Coordinates::new(52.521, 13.405));
    // The smaller of the two holding it.
    assert_eq!(
        context.named_place.map(|p| p.id).as_deref(),
        Some("namedplace:kitchen")
    );
    let app = context.source_app.ok_or(Error::Invalid("no app".into()))?;
    assert_eq!((app.package.as_str(), app.label), ("com.whatsapp", None));
    assert_eq!(context.calendar_events, ["Standup"]);
    assert_eq!(context.bluetooth_devices, ["Car kit"]);
    // An Amend keeps its own, under the same keys; garbled values
    // read as nothing, and an empty package as no app.
    let host = notes.capture("Host", None, None)?;
    let amend = notes.amend(&host.id, "Later")?;
    put(
        &store,
        &amend.id,
        &[
            (keys::LOCATION, Some(" 52.52 , 13.405 ")),
            (keys::SOURCE_PACKAGE, Some("")),
            (keys::SOURCE_LABEL, Some("Ghost")),
            (keys::CALENDAR, Some("not json")),
            (keys::BLUETOOTH, Some(r#"["Ear buds"]"#)),
        ],
    )?;
    put(&store, &host.id, &[(keys::LOCATION, Some("91,0"))])?;
    notes.merge(&shared.id, &host.id)?;
    let host_context = note(&store, &host.id)?.context;
    assert_eq!(host_context.location, None);
    assert_eq!(host_context.named_place, None);
    let sections = notes.sections(&host.id)?;
    let at_once = notes.sections_of(std::slice::from_ref(&host.id))?;
    assert_eq!(at_once.get(&host.id), Some(&sections));
    let by_id = |id: &str| sections.iter().find(|s| s.id == id).map(|s| &s.context);
    // The merged Note brings its own.
    assert_eq!(by_id(&shared.id), Some(&note(&store, &shared.id)?.context));
    let amended = by_id(&amend.id).cloned().unwrap_or_default();
    assert_eq!(
        amended.named_place.as_ref().map(|p| p.name.as_str()),
        Some("Home")
    );
    assert_eq!(amended.source_app, None);
    assert!(amended.calendar_events.is_empty());
    assert_eq!(amended.bluetooth_devices, ["Ear buds"]);
    assert!(amended.has_more());
    // A Named Place renamed or deleted shows on what was captured
    // before.
    put(&store, "namedplace:kitchen", &[(place_keys::TYPE, None)])?;
    let moved = note(&store, &shared.id)?.context.named_place;
    assert_eq!(moved.map(|p| p.name).as_deref(), Some("Home"));
    put(
        &store,
        "namedplace:home",
        &[(place_keys::NAME, Some("Flat"))],
    )?;
    let renamed = note(&store, &shared.id)?.context.named_place;
    assert_eq!(renamed.map(|p| p.name).as_deref(), Some("Flat"));
    // A cleared field reads as unknown again.
    put(
        &store,
        &shared.id,
        &[(keys::CALENDAR, None), (keys::LOCATION, None)],
    )?;
    let cleared = note(&store, &shared.id)?.context;
    assert!(cleared.calendar_events.is_empty() && cleared.location.is_none());
    Ok(())
}

// ------------------------------- removing a captured detail (ADR 0037)

/// What the phone records on `id` when capturing at Work, shared in
/// from a chat, during a meeting and with a headset connected.
fn with_context(store: &Store, id: &str) -> Result<()> {
    put(
        store,
        id,
        &[
            (keys::SOURCE_PACKAGE, Some("org.example.chat")),
            (keys::SOURCE_LABEL, Some("Chat")),
            (keys::LOCATION, Some("52.52,13.405")),
            (keys::CALENDAR, Some(r#"["Katzenklo"]"#)),
            (keys::BLUETOOTH, Some(r#"["Headset"]"#)),
        ],
    )
}

#[test]
fn each_captured_detail_goes_on_its_own_and_the_time_stays() -> TestResult {
    use crate::named_places::keys as place_keys;
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    put(
        &store,
        "namedplace:work",
        &[
            (place_keys::TYPE, Some(place_keys::TYPE_NAMED_PLACE)),
            (place_keys::NAME, Some("Work")),
            (place_keys::CENTRE, Some("52.52,13.405")),
            (place_keys::RADIUS, Some("100.0")),
        ],
    )?;
    let id = notes.capture("Order toner", None, None)?.id;
    with_context(&store, &id)?;
    let at = note(&store, &id)?.captured;
    for detail in CapturedDetail::ALL {
        assert!(notes.may_remove_captured(&id, detail)?, "{detail:?}");
        assert_eq!(CapturedDetail::parse(detail.name()), Some(detail));
    }
    assert_eq!(CapturedDetail::parse("time"), None);

    notes.remove_captured(&id, CapturedDetail::Event)?;
    let context = note(&store, &id)?.context;
    assert!(context.calendar_events.is_empty());
    assert_eq!(context.bluetooth_devices, ["Headset"]);
    assert_eq!(context.named_place.map(|p| p.name).as_deref(), Some("Work"));
    notes.remove_captured(&id, CapturedDetail::Place)?;
    let context = note(&store, &id)?.context;
    assert!(context.location.is_none() && context.named_place.is_none());
    assert_eq!(NamedPlaces::new(&store).all()?.len(), 1);
    notes.remove_captured(&id, CapturedDetail::Device)?;
    notes.remove_captured(&id, CapturedDetail::App)?;
    let read = note(&store, &id)?;
    assert_eq!(read.context, CaptureContext::default());
    assert_eq!(read.captured, at);
    let last: Vec<(String, Option<String>)> = store
        .history(&id)?
        .into_iter()
        .rev()
        .take(5)
        .map(|e| (e.field, e.value))
        .collect();
    let nulls: Vec<(String, Option<String>)> = [
        keys::SOURCE_LABEL,
        keys::SOURCE_PACKAGE,
        keys::BLUETOOTH,
        keys::LOCATION,
        keys::CALENDAR,
    ]
    .iter()
    .map(|f| (f.to_string(), None))
    .collect();
    assert_eq!(last, nulls);

    // What does not show is not removed: gone once, garbled, typed.
    let typed = notes.capture("Typed", None, None)?.id;
    put(
        &store,
        &typed,
        &[
            (keys::LOCATION, Some("somewhere")),
            (keys::CALENDAR, Some("[]")),
        ],
    )?;
    let mark = store.current_seq()?;
    for (on, detail) in CapturedDetail::ALL
        .iter()
        .flat_map(|d| [(&id, *d), (&typed, *d)])
    {
        assert!(!notes.may_remove_captured(on, detail)?);
        assert!(notes.remove_captured(on, detail).is_err());
    }
    assert_eq!(store.current_seq()?, mark);
    assert!(
        notes
            .remove_captured("note:none", CapturedDetail::Place)
            .is_err()
    );
    let area = Places::new(&store).add_area("Work")?.id;
    assert!(!notes.may_remove_captured(&area, CapturedDetail::Place)?);
    Ok(())
}

#[test]
fn an_amend_and_a_merged_note_lose_theirs_as_sections() -> TestResult {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let host = notes.capture("Toner", None, None)?;
    let amend = notes.amend(&host.id, "Ordered")?;
    with_context(&store, &amend.id)?;
    let merged = notes.capture("Order toner", None, None)?.id;
    with_context(&store, &merged)?;
    notes.merge(&merged, &host.id)?;
    assert!(notes.may_remove_captured(&amend.id, CapturedDetail::Event)?);
    notes.remove_captured(&amend.id, CapturedDetail::Event)?;
    notes.remove_captured(&merged, CapturedDetail::Device)?;
    let sections = notes.sections(&host.id)?;
    let of = |id: &str| {
        sections
            .iter()
            .find(|s| s.id == id)
            .map(|s| s.context.clone())
            .unwrap_or_default()
    };
    assert!(of(&amend.id).calendar_events.is_empty());
    assert!(of(&amend.id).location.is_some());
    assert!(of(&merged).bluetooth_devices.is_empty());
    assert_eq!(of(&merged).calendar_events, ["Katzenklo"]);
    Ok(())
}

#[test]
fn a_members_removal_of_a_captured_detail_is_refused_and_ignored() -> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let ben = devices.device(2, "Ben")?;
    let (area, _) = household(&ann, &ben)?;
    let id = Notes::new(&ann)
        .capture("Order toner", Some(&area), None)?
        .id;
    with_context(&ann, &id)?;
    let own = Notes::new(&ben)
        .capture("Ben's toner", Some(&area), None)?
        .id;
    with_context(&ben, &own)?;
    exchange(&ben, &ann, None)?;
    let mark = ben.current_seq()?;
    for detail in CapturedDetail::ALL {
        assert!(!Notes::new(&ben).may_remove_captured(&id, detail)?);
        assert!(Notes::new(&ben).remove_captured(&id, detail).is_err());
    }
    assert_eq!(ben.current_seq()?, mark);
    // As a modified app would write them.
    put(
        &ben,
        &id,
        &[
            (keys::LOCATION, None),
            (keys::CALENDAR, None),
            (keys::BLUETOOTH, None),
            (keys::SOURCE_PACKAGE, None),
        ],
    )?;
    // A Member removes from their own Note, a Manager from anyone's.
    Notes::new(&ben).remove_captured(&own, CapturedDetail::Place)?;
    Notes::new(&ann).remove_captured(&own, CapturedDetail::Event)?;
    exchange(&ben, &ann, None)?;
    for store in [&ann, &ben] {
        let context = note(store, &id)?.context;
        assert!(context.location.is_some());
        assert_eq!(context.calendar_events, ["Katzenklo"]);
        assert_eq!(context.bluetooth_devices, ["Headset"]);
        assert_eq!(
            context.source_app.map(|a| a.package).as_deref(),
            Some("org.example.chat")
        );
        let theirs = note(store, &own)?.context;
        assert!(theirs.location.is_none() && theirs.calendar_events.is_empty());
        assert_eq!(theirs.bluetooth_devices, ["Headset"]);
    }
    Ok(())
}

// ------------------------------------------ editing a Section (#183)

fn section_of(store: &Store, id: &str) -> Result<Section> {
    Notes::new(store)
        .section_by_id(id)?
        .ok_or_else(|| Error::Invalid(format!("no Section {id}")))
}

#[test]
fn an_amend_is_fixed_in_place_and_shows_when_and_by_whom() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let note = notes.capture("Dentist on Tuesday", None, None)?;
    let amend = notes.amend(&note.id, "Moved to Wednesday")?;
    let later = notes.amend(&note.id, "Called, all set")?;
    assert!(amend.modified.is_none() && amend.edited_by.is_none());
    assert!(notes.may_edit_section(&amend.id)?);
    notes.edit_section(&amend.id, "  Moved to Thursday  ")?;
    let edited = section_of(&ann, &amend.id)?;
    assert_eq!(edited.text, "Moved to Thursday");
    assert_eq!(edited.created(), amend.created());
    assert!(edited.modified.is_some_and(|at| at > edited.created()));
    assert_eq!(edited.edited_by.map(|p| p.name).as_deref(), Some("Ann"));
    let order: Vec<String> = notes
        .sections(&note.id)?
        .into_iter()
        .map(|s| s.id)
        .collect();
    assert_eq!(order, [amend.id.clone(), later.id.clone()]);
    assert!(section_of(&ann, &later.id)?.modified.is_none());
    let texts: Vec<String> = ann
        .history(&amend.id)?
        .into_iter()
        .filter(|e| e.field == keys::TEXT)
        .map(|e| StoredText::read(e.value.as_deref()).text)
        .collect();
    assert_eq!(texts, ["Moved to Wednesday", "Moved to Thursday"]);
    Ok(())
}

#[test]
fn an_unchanged_section_text_writes_nothing_and_a_blank_one_is_refused() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let note = notes.capture("Dentist", None, None)?;
    let amend = notes.amend(&note.id, "Bring ☐ the X-ray")?;
    let mark = ann.current_seq()?;
    let stored = section_of(&ann, &amend.id)?.text;
    notes.edit_section(&amend.id, &stored)?;
    notes.edit_section(&amend.id, &format!(" {stored}\n"))?;
    assert_eq!(ann.current_seq()?, mark);
    assert!(section_of(&ann, &amend.id)?.modified.is_none());
    assert!(notes.edit_section(&amend.id, "  ").is_err());
    assert!(notes.edit_section("section:none", "Text").is_err());
    assert!(notes.edit_section(&note.id, "Text").is_err());
    assert!(notes.edit_section_as(&amend.id, "Text", "x-later").is_err());
    assert_eq!(ann.current_seq()?, mark);
    Ok(())
}

#[test]
fn a_section_edit_keeps_the_format_and_the_boxes_as_a_note_edit_does() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let note = notes.capture("Trip", None, None)?;
    let amend = notes.amend(&note.id, "Tent")?;
    notes.edit_section_as(&amend.id, "**Tent** ☐", text_format::MARKDOWN)?;
    let section = section_of(&ann, &amend.id)?;
    assert_eq!(section.text_format, text_format::MARKDOWN);
    assert_eq!(section.boxes.len(), 1);
    assert_eq!(section.shown_text(), "**Tent** ☐");
    let id = section.boxes[0].id.clone();
    notes.edit_section_as(
        &amend.id,
        &format!("{} torch", section.text),
        text_format::PLAIN,
    )?;
    let section = section_of(&ann, &amend.id)?;
    assert_eq!(section.text_format, text_format::MARKDOWN);
    assert_eq!(section.boxes[0].id, id);
    assert_eq!(section.shown_text(), "**Tent** ☐ torch");
    // A text in a format not known here is never overwritten.
    ann.append(
        &amend.id,
        keys::TEXT,
        Some(r##"{"format":"x-future","text":"# Tent"}"##),
        None,
    )?;
    assert!(!notes.may_edit_section(&amend.id)?);
    let mark = ann.current_seq()?;
    assert!(notes.edit_section(&amend.id, "Tent").is_err());
    assert_eq!(ann.current_seq()?, mark);
    Ok(())
}

#[test]
fn a_merged_note_is_edited_as_a_section_of_its_target() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let host = notes.capture("Dentist number", None, None)?;
    let merged = notes.capture("Ask about the crown", None, None)?;
    notes.merge(&merged.id, &host.id)?;
    assert!(notes.may_edit_section(&merged.id)?);
    notes.edit_section(&merged.id, "Ask about the bridge")?;
    let sections = notes.sections(&host.id)?;
    assert_eq!(sections.len(), 1);
    assert_eq!(sections[0].id, merged.id);
    assert_eq!(sections[0].text, "Ask about the bridge");
    assert!(sections[0].modified.is_some());
    assert_eq!(
        sections[0].edited_by.as_ref().map(|p| p.name.as_str()),
        Some("Ann")
    );
    assert_eq!(note(&ann, &merged.id)?.text, "Ask about the bridge");
    Ok(())
}

#[test]
fn a_member_edits_their_own_amend_and_a_manager_anyones() -> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let ben = devices.device(2, "Ben")?;
    let (area, _) = household(&ann, &ben)?;
    let note = Notes::new(&ann).capture("Buy milk", Some(&area), None)?;
    exchange(&ben, &ann, None)?;
    let own = Notes::new(&ben).amend(&note.id, "Oat milk please")?;
    assert!(Notes::new(&ben).may_edit_section(&own.id)?);
    Notes::new(&ben).edit_section(&own.id, "Oat milk, two litres")?;
    exchange(&ben, &ann, None)?;
    for store in [&ann, &ben] {
        let section = section_of(store, &own.id)?;
        assert_eq!(section.text, "Oat milk, two litres");
        assert_eq!(section.edited_by.map(|p| p.name).as_deref(), Some("Ben"));
    }
    assert!(Notes::new(&ann).may_edit_section(&own.id)?);
    Notes::new(&ann).edit_section(&own.id, "Oat milk, three litres")?;
    exchange(&ben, &ann, None)?;
    for store in [&ann, &ben] {
        let section = section_of(store, &own.id)?;
        assert_eq!(section.text, "Oat milk, three litres");
        assert_eq!(section.created(), own.created());
        assert_eq!(section.edited_by.map(|p| p.name).as_deref(), Some("Ann"));
    }
    assert_eq!(
        section_of(&ann, &own.id)?.modified,
        section_of(&ben, &own.id)?.modified
    );
    Ok(())
}

#[test]
fn a_members_edit_of_anothers_amend_is_refused_and_ignored() -> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let ben = devices.device(2, "Ben")?;
    let (area, _) = household(&ann, &ben)?;
    let note = Notes::new(&ann).capture("Buy milk", Some(&area), None)?;
    let theirs = Notes::new(&ann).amend(&note.id, "Two litres")?;
    exchange(&ben, &ann, None)?;
    let mark = ben.current_seq()?;
    assert!(!Notes::new(&ben).may_edit_section(&theirs.id)?);
    assert!(
        Notes::new(&ben)
            .edit_section(&theirs.id, "Ten litres")
            .is_err()
    );
    assert_eq!(ben.current_seq()?, mark);
    // As a modified app would write it.
    let forged = StoredText::of(text_format::PLAIN, "Ten litres", text_format::VERSION).encode();
    ben.append(&theirs.id, keys::TEXT, Some(&forged), None)?;
    exchange(&ben, &ann, None)?;
    for store in [&ann, &ben] {
        let section = section_of(store, &theirs.id)?;
        assert_eq!(section.text, "Two litres");
        assert!(section.modified.is_none() && section.edited_by.is_none());
    }
    Ok(())
}

fn ids(notes: Vec<Note>) -> Vec<String> {
    notes.into_iter().map(|n| n.id).collect()
}

fn merged_into(store: &Store, id: &str) -> Result<Option<String>> {
    Ok(Notes::new(store).by_id(id)?.and_then(|n| n.merged_into))
}

#[test]
fn an_undone_merge_brings_the_note_back_where_it_was_with_all_it_holds() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let home = Places::new(&ann).add_area("Home")?.id;
    let keys = notes.capture("Spare keys at the neighbours", Some(&home), None)?;
    let amend = notes.amend(&keys.id, "Back by Friday")?;
    use crate::schedule::{ClockTime, Day, Frequency, Recurrence, Schedule};
    let eight = ClockTime::new(8, 0).into_iter().collect::<Vec<_>>();
    let rule = Recurrence::every(Frequency::Daily, 1);
    let daily = Schedule::new(Day::new(2026, 3, 1), &eight, Some(rule)).ok_or("a Schedule")?;
    let routine = crate::Routines::new(&ann).spawn(&keys.id, &daily)?;
    let frog = crate::Frogs::new(&ann).spawn(&keys.id)?;
    let loose = notes.capture("Ask about the plants", None, None)?;
    let into = notes.capture("Neighbours on holiday", None, None)?;
    notes.merge(&keys.id, &into.id)?;
    notes.merge(&loose.id, &into.id)?;
    assert_eq!(ids(notes.all()?), std::slice::from_ref(&into.id));
    let routines_of = |id: &str| -> Result<Vec<String>> {
        Ok(crate::Routines::new(&ann)
            .of_note(id)?
            .into_iter()
            .map(|r| r.id)
            .collect())
    };
    let frogs_of = |id: &str| -> Result<Vec<String>> {
        Ok(crate::Frogs::new(&ann)
            .of_note(id)?
            .into_iter()
            .map(|f| f.id)
            .collect())
    };
    assert_eq!(routines_of(&into.id)?, std::slice::from_ref(&routine.id));
    assert_eq!(frogs_of(&into.id)?, std::slice::from_ref(&frog.id));

    let mark = ann.current_seq()?;
    assert!(notes.may_undo_merge(&keys.id)?);
    notes.undo_merge(&keys.id)?;
    notes.undo_merge(&loose.id)?;
    let written: Vec<_> = ann
        .entries_after(mark)?
        .into_iter()
        .map(|e| (e.entity, e.field, e.value))
        .collect();
    assert_eq!(
        written,
        [
            (keys.id.clone(), keys::MERGED.to_string(), None),
            (loose.id.clone(), keys::MERGED.to_string(), None),
        ]
    );
    assert_eq!(
        ids(notes.all()?),
        [into.id.clone(), loose.id.clone(), keys.id.clone()]
    );
    assert_eq!(ids(notes.inside(&home)?), std::slice::from_ref(&keys.id));
    assert_eq!(ids(notes.unsorted()?), [loose.id.clone(), into.id.clone()]);
    let back = note(&ann, &keys.id)?;
    assert_eq!(back.merged_into, None);
    assert_eq!(back.place.as_deref(), Some(home.as_str()));
    assert!(notes.sections(&into.id)?.is_empty());
    let sections: Vec<String> = notes
        .sections(&keys.id)?
        .into_iter()
        .map(|s| s.id)
        .collect();
    assert_eq!(sections, [amend.id]);
    assert_eq!(routines_of(&keys.id)?, [routine.id]);
    assert!(routines_of(&into.id)?.is_empty());
    assert_eq!(frogs_of(&keys.id)?, [frog.id]);
    assert!(frogs_of(&into.id)?.is_empty());
    // Nothing is left to undo.
    assert!(!notes.may_undo_merge(&keys.id)?);
    assert!(notes.undo_merge(&keys.id).is_err());
    Ok(())
}

#[test]
fn undoing_a_merge_is_refused_where_nothing_shows_merged_and_writes_nothing() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let alone = notes.capture("alone", None, None)?;
    let stranger = notes.capture("merged into a stranger", None, None)?;
    ann.append(&stranger.id, keys::MERGED, Some("note:never-synced"), None)?;
    let mark = ann.current_seq()?;
    for id in [alone.id.as_str(), &stranger.id, "note:none", "section:x"] {
        assert!(!notes.may_undo_merge(id)?, "{id}");
        assert!(notes.undo_merge(id).is_err(), "{id}");
    }
    assert_eq!(ann.current_seq()?, mark);
    Ok(())
}

#[test]
fn undoing_a_merge_of_a_chain_takes_out_only_the_one_note_and_what_is_in_it() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let a = notes.capture("a", None, None)?;
    let b = notes.capture("b", None, None)?;
    let c = notes.capture("c", None, None)?;
    notes.merge(&a.id, &b.id)?;
    notes.merge(&b.id, &c.id)?;
    notes.undo_merge(&b.id)?;
    assert_eq!(ids(notes.all()?), [c.id.clone(), b.id.clone()]);
    assert_eq!(merged_into(&ann, &a.id)?, Some(b.id.clone()));
    let sections: Vec<String> = notes.sections(&b.id)?.into_iter().map(|s| s.id).collect();
    assert_eq!(sections, [a.id]);
    assert!(notes.sections(&c.id)?.is_empty());
    Ok(())
}

#[test]
fn undoing_a_merge_of_two_notes_merged_into_each_other_leaves_the_other() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let x = notes.capture("x", None, None)?;
    let y = notes.capture("y", None, None)?;
    // Both merges arrive, as after a sync of two Devices.
    ann.append(&x.id, keys::MERGED, Some(&y.id), None)?;
    ann.append(&y.id, keys::MERGED, Some(&x.id), None)?;
    let (low, high) = if x.id < y.id { (x, y) } else { (y, x) };
    assert!(!notes.may_undo_merge(&low.id)?);
    notes.undo_merge(&high.id)?;
    assert_eq!(ids(notes.all()?), std::slice::from_ref(&high.id));
    assert_eq!(merged_into(&ann, &low.id)?, Some(high.id));
    Ok(())
}

#[test]
fn an_undone_merge_reaches_the_users_other_device_and_a_later_merge_wins() -> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let desk = devices.device(3, "Ann")?;
    let notes = Notes::new(&ann);
    let a = notes.capture("a", None, None)?;
    let b = notes.capture("b", None, None)?;
    notes.merge(&a.id, &b.id)?;
    exchange(&desk, &ann, None)?;
    Notes::new(&desk).undo_merge(&a.id)?;
    exchange(&desk, &ann, None)?;
    for store in [&ann, &desk] {
        assert_eq!(merged_into(store, &a.id)?, None);
    }
    notes.merge(&a.id, &b.id)?;
    exchange(&desk, &ann, None)?;
    for store in [&ann, &desk] {
        assert_eq!(merged_into(store, &a.id)?, Some(b.id.clone()));
    }
    Ok(())
}

#[test]
fn a_member_undoes_the_merge_of_their_own_note_a_manager_anyones() -> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let ben = devices.device(2, "Ben")?;
    let (area, _) = household(&ann, &ben)?;
    let into = Notes::new(&ann).capture("Toner", Some(&area), None)?;
    let own = Notes::new(&ben).capture("Ben's toner", Some(&area), None)?;
    exchange(&ben, &ann, None)?;
    Notes::new(&ben).merge(&own.id, &into.id)?;
    assert!(Notes::new(&ben).may_undo_merge(&own.id)?);
    Notes::new(&ben).undo_merge(&own.id)?;
    exchange(&ben, &ann, None)?;
    for store in [&ann, &ben] {
        assert_eq!(merged_into(store, &own.id)?, None);
    }
    Notes::new(&ben).merge(&own.id, &into.id)?;
    exchange(&ben, &ann, None)?;
    assert!(Notes::new(&ann).may_undo_merge(&own.id)?);
    Notes::new(&ann).undo_merge(&own.id)?;
    exchange(&ben, &ann, None)?;
    for store in [&ann, &ben] {
        assert_eq!(merged_into(store, &own.id)?, None);
    }
    Ok(())
}

#[test]
fn a_members_undo_of_anothers_merge_is_refused_and_ignored() -> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let ben = devices.device(2, "Ben")?;
    let (area, _) = household(&ann, &ben)?;
    let into = Notes::new(&ann).capture("Toner", Some(&area), None)?;
    let merged = Notes::new(&ann).capture("Order more", Some(&area), None)?;
    Notes::new(&ann).merge(&merged.id, &into.id)?;
    exchange(&ben, &ann, None)?;
    let mark = ben.current_seq()?;
    assert!(!Notes::new(&ben).may_undo_merge(&merged.id)?);
    assert!(Notes::new(&ben).undo_merge(&merged.id).is_err());
    assert_eq!(ben.current_seq()?, mark);
    // As a modified app would write it.
    ben.append(&merged.id, keys::MERGED, None, None)?;
    exchange(&ben, &ann, None)?;
    for store in [&ann, &ben] {
        assert_eq!(merged_into(store, &merged.id)?, Some(into.id.clone()));
    }
    Ok(())
}

#[test]
fn several_notes_merge_into_one_in_one_batch_and_come_back_together() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let home = Places::new(&ann).add_area("Home")?.id;
    let keys = notes.capture("Spare keys at the neighbours", Some(&home), None)?;
    let plants = notes.capture("Water the plants", None, None)?;
    let post = notes.capture("Empty the letter box", None, None)?;
    let into = notes.capture("Neighbours on holiday", None, None)?;
    let mark = ann.current_seq()?;
    let merged = notes.merge_all([&keys.id, &plants.id, &plants.id, &post.id], &into.id)?;
    assert_eq!(
        merged,
        [keys.id.clone(), plants.id.clone(), post.id.clone()]
    );
    let written: Vec<_> = ann
        .entries_after(mark)?
        .into_iter()
        .map(|e| (e.entity, e.field, e.value))
        .collect();
    let pointer = |id: &str| {
        (
            id.to_string(),
            keys::MERGED.to_string(),
            Some(into.id.clone()),
        )
    };
    assert_eq!(
        written,
        [pointer(&keys.id), pointer(&plants.id), pointer(&post.id)]
    );
    assert_eq!(ids(notes.all()?), std::slice::from_ref(&into.id));
    let sections: Vec<String> = notes
        .sections(&into.id)?
        .into_iter()
        .map(|s| s.id)
        .collect();
    assert_eq!(sections, merged);

    // Another step got to one of them first.
    notes.undo_merge(&plants.id)?;
    let mark = ann.current_seq()?;
    let undone = notes.undo_merge_all(merged.iter().chain([&"note:none".to_string()]))?;
    assert_eq!(undone, [keys.id.clone(), post.id.clone()]);
    let written: Vec<_> = ann
        .entries_after(mark)?
        .into_iter()
        .map(|e| (e.entity, e.field, e.value))
        .collect();
    assert_eq!(
        written,
        [
            (keys.id.clone(), keys::MERGED.to_string(), None),
            (post.id.clone(), keys::MERGED.to_string(), None),
        ]
    );
    assert_eq!(place_of(&ann, &keys.id)?.as_deref(), Some(home.as_str()));
    assert!(notes.sections(&into.id)?.is_empty());
    Ok(())
}

#[test]
fn merging_several_writes_nothing_when_one_note_or_the_target_is_refused() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let a = notes.capture("a", None, None)?;
    let b = notes.capture("b", None, None)?;
    let into = notes.capture("into", None, None)?;
    let trashed = notes.capture("trashed", None, None)?;
    notes.trash(&trashed.id)?;
    let merged = notes.capture("merged", None, None)?;
    notes.merge(&merged.id, &into.id)?;
    let mark = ann.current_seq()?;
    let cases: [([&str; 2], &str); 6] = [
        ([&a.id, &trashed.id], &into.id),
        ([&a.id, &merged.id], &into.id),
        ([&a.id, "note:none"], &into.id),
        ([&a.id, &b.id], &trashed.id),
        ([&a.id, &b.id], &merged.id),
        ([&a.id, &into.id], &into.id),
    ];
    for (from, target) in cases {
        assert!(
            notes.merge_all(from, target).is_err(),
            "{from:?} into {target}"
        );
    }
    assert_eq!(ann.current_seq()?, mark);
    assert!(notes.merge_all(Vec::<String>::new(), &into.id)?.is_empty());
    assert_eq!(ann.current_seq()?, mark);
    Ok(())
}

#[test]
fn a_member_merges_several_of_their_own_notes_and_none_of_anothers() -> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let ben = devices.device(2, "Ben")?;
    let (area, _) = household(&ann, &ben)?;
    let into = Notes::new(&ann).capture("Toner", Some(&area), None)?;
    let anns = Notes::new(&ann).capture("Order more", Some(&area), None)?;
    let bens = Notes::new(&ben);
    let own = bens.capture("Ben's toner", Some(&area), None)?;
    let also = bens.capture("Ben's paper", Some(&area), None)?;
    exchange(&ben, &ann, None)?;
    let mark = ben.current_seq()?;
    assert!(bens.merge_all([&own.id, &anns.id], &into.id).is_err());
    assert_eq!(ben.current_seq()?, mark);
    let merged = bens.merge_all([&own.id, &also.id], &into.id)?;
    assert_eq!(merged, [own.id.clone(), also.id.clone()]);
    exchange(&ben, &ann, None)?;
    for id in [&own.id, &also.id] {
        assert_eq!(merged_into(&ann, id)?, Some(into.id.clone()));
    }
    assert_eq!(bens.undo_merge_all(&merged)?, merged);
    Ok(())
}

fn place_of(store: &Store, id: &str) -> Result<Option<String>> {
    Ok(Notes::new(store).by_id(id)?.and_then(|n| n.place))
}

#[test]
fn taking_a_note_out_of_its_place_sends_it_back_to_unsorted_with_one_entry() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let home = Places::new(&ann).add_area("Home")?.id;
    let keys = notes.capture("Spare keys at the neighbours", None, None)?;
    notes.file(&keys.id, &home)?;
    assert!(notes.unsorted()?.is_empty());

    let mark = ann.current_seq()?;
    assert!(notes.may_unfile(&keys.id)?);
    notes.unfile(&keys.id)?;
    let written: Vec<_> = ann
        .entries_after(mark)?
        .into_iter()
        .map(|e| (e.entity, e.field, e.value))
        .collect();
    assert_eq!(written, [(keys.id.clone(), keys::PLACE.to_string(), None)]);
    assert_eq!(place_of(&ann, &keys.id)?, None);
    assert_eq!(ids(notes.unsorted()?), std::slice::from_ref(&keys.id));
    assert!(notes.inside(&home)?.is_empty());
    // Nothing is left to take out.
    assert!(!notes.may_unfile(&keys.id)?);
    assert!(notes.unfile(&keys.id).is_err());
    Ok(())
}

#[test]
fn taking_a_note_out_of_its_place_leaves_one_that_spawned_a_routine_out_of_unsorted() -> TestResult
{
    use crate::schedule::{ClockTime, Day, Frequency, Recurrence, Schedule};
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let home = Places::new(&ann).add_area("Home")?.id;
    let bins = notes.capture("Bins out", Some(&home), None)?;
    let eight = ClockTime::new(8, 0).into_iter().collect::<Vec<_>>();
    let rule = Recurrence::every(Frequency::Daily, 1);
    let daily = Schedule::new(Day::new(2026, 3, 1), &eight, Some(rule)).ok_or("a Schedule")?;
    crate::Routines::new(&ann).spawn(&bins.id, &daily)?;
    let mark = ann.current_seq()?;
    notes.unfile(&bins.id)?;
    let fields: Vec<_> = ann
        .entries_after(mark)?
        .into_iter()
        .map(|e| e.field)
        .collect();
    assert_eq!(fields, [keys::PLACE]);
    let back = note(&ann, &bins.id)?;
    assert_eq!(back.place, None);
    assert!(back.spawned);
    assert!(notes.unsorted()?.is_empty());
    assert_eq!(ids(notes.all()?), std::slice::from_ref(&bins.id));
    Ok(())
}

#[test]
fn taking_a_note_out_is_refused_where_nothing_shows_filed_and_writes_nothing() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let places = Places::new(&ann);
    let loose = notes.capture("never filed", None, None)?;
    let gone = places.add_area("Gone")?.id;
    let stranded = notes.capture("filed where nothing is", Some(&gone), None)?;
    // The place deleted elsewhere, its Notes not moved here yet.
    ann.append(&gone, crate::places::keys::TYPE, None, None)?;
    let mark = ann.current_seq()?;
    for id in [loose.id.as_str(), &stranded.id, "note:none", &gone] {
        assert!(!notes.may_unfile(id)?, "{id}");
        assert!(notes.unfile(id).is_err(), "{id}");
    }
    assert_eq!(ann.current_seq()?, mark);
    Ok(())
}

#[test]
fn taking_a_note_out_reaches_the_users_other_device_and_a_later_filing_wins() -> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let desk = devices.device(3, "Ann")?;
    let notes = Notes::new(&ann);
    let home = Places::new(&ann).add_area("Home")?.id;
    let keys = notes.capture("Spare keys", Some(&home), None)?;
    exchange(&desk, &ann, None)?;
    Notes::new(&desk).unfile(&keys.id)?;
    exchange(&desk, &ann, None)?;
    for store in [&ann, &desk] {
        assert_eq!(
            ids(Notes::new(store).unsorted()?),
            std::slice::from_ref(&keys.id)
        );
    }
    notes.file(&keys.id, &home)?;
    exchange(&desk, &ann, None)?;
    for store in [&ann, &desk] {
        assert_eq!(place_of(store, &keys.id)?, Some(home.clone()));
    }
    Ok(())
}

#[test]
fn a_member_takes_out_their_own_note_a_manager_anyones() -> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let ben = devices.device(2, "Ben")?;
    let (area, _) = household(&ann, &ben)?;
    let own = Notes::new(&ben).capture("Ben's toner", Some(&area), None)?;
    let more = Notes::new(&ben).capture("Ben's stapler", Some(&area), None)?;
    exchange(&ben, &ann, None)?;
    assert!(Notes::new(&ben).may_unfile(&own.id)?);
    Notes::new(&ben).unfile(&own.id)?;
    assert_eq!(
        ids(Notes::new(&ben).unsorted()?),
        std::slice::from_ref(&own.id)
    );
    assert!(Notes::new(&ann).may_unfile(&more.id)?);
    Notes::new(&ann).unfile(&more.id)?;
    assert_eq!(
        ids(Notes::new(&ann).unsorted()?),
        std::slice::from_ref(&more.id)
    );
    // Out of the Area, neither leaves for the other person: each
    // stays filed there for them (ADR 0013).
    exchange(&ben, &ann, None)?;
    assert_eq!(place_of(&ann, &own.id)?, Some(area.clone()));
    assert_eq!(place_of(&ben, &more.id)?, Some(area));
    Ok(())
}

#[test]
fn a_members_try_on_anothers_note_is_refused_and_ignored() -> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let ben = devices.device(2, "Ben")?;
    let (area, _) = household(&ann, &ben)?;
    let theirs = Notes::new(&ann).capture("Order paper", Some(&area), None)?;
    exchange(&ben, &ann, None)?;
    let mark = ben.current_seq()?;
    assert!(!Notes::new(&ben).may_unfile(&theirs.id)?);
    assert!(Notes::new(&ben).unfile(&theirs.id).is_err());
    assert_eq!(ben.current_seq()?, mark);
    // As a modified app would write it.
    ben.append(&theirs.id, keys::PLACE, None, None)?;
    exchange(&ben, &ann, None)?;
    for store in [&ann, &ben] {
        assert_eq!(place_of(store, &theirs.id)?, Some(area.clone()));
        assert!(Notes::new(store).unsorted()?.is_empty());
    }
    Ok(())
}

// ------------------------------------------ attached files (ADR 0047)

fn new_file<'b>(name: &'b str, bytes: &'b [u8], pages: Option<u64>) -> NewFile<'b> {
    NewFile {
        name,
        media_type: "",
        bytes,
        pages,
    }
}

#[test]
fn the_text_of_a_word_document_goes_in_as_markdown_and_as_it_reads_without_formats() -> TestResult {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let files = [
        new_file("Lease.docx", b"docx", None),
        new_file("Plain.docx", b"plain", None),
        new_file("Lease.txt", b"txt", None),
    ];
    let note = notes.capture_with_files("Lease", None, None, &[], &[], &files)?;
    let h = |i: usize| note.attachments[i].hash.clone();
    notes.set_attachment_text(&note.id, &h(0), "# Lease\n**900** \\* 2")?;
    notes.set_attachment_text(&note.id, &h(1), "3 \\* 4")?;
    notes.set_attachment_text(&note.id, &h(2), "# Lease\n3 * 4")?;
    let read = notes.by_id(&note.id)?.ok_or("note")?;
    assert_eq!(
        read.text,
        format!(
            "Lease\n\n{}\n\n{}\n\n{}",
            extracted("# Lease\n**900** \\* 2"),
            extracted("3 * 4"),
            extracted("# Lease\n3 * 4")
        )
    );
    Ok(())
}

#[test]
fn a_file_is_attached_as_it_is_and_waits_to_be_read_where_its_kind_allows() -> TestResult {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let big = vec![b'a'; (file_text::PHONE_BYTES + 1) as usize];
    let note = notes.capture_with_files(
        "Papers",
        None,
        None,
        &[],
        &[],
        &[
            new_file("Lease.pdf", b"%PDF-1.4 lease", Some(2)),
            new_file("Scan.pdf", b"%PDF-1.4 scan", Some(40)),
            new_file("notes.md", b"# Notes", None),
            new_file("big.txt", &big, None),
            new_file("plan.dwg", b"dwg", None),
        ],
    )?;
    let names: Vec<&str> = note.attachments.iter().map(|a| a.name.as_str()).collect();
    assert_eq!(
        names,
        ["Lease.pdf", "Scan.pdf", "notes.md", "big.txt", "plan.dwg"]
    );
    let computer: Vec<bool> = note.attachments.iter().map(|a| a.computer).collect();
    assert_eq!(computer, [false, true, false, true, false]);
    let lease = &note.attachments[0];
    assert_eq!(lease.media_type, "application/pdf");
    assert_eq!((lease.size, lease.pages), (14, Some(2)));
    assert_eq!(
        store
            .current(&note.id, &keys::file(&lease.hash))?
            .as_deref(),
        Some(r#"{"name":"Lease.pdf","pages":2,"size":14,"type":"application/pdf"}"#)
    );
    assert_eq!(
        notes.file_bytes(&lease.hash).as_deref(),
        Some(&b"%PDF-1.4 lease"[..])
    );
    assert!(notes.has_file(&lease.hash) && !notes.has_photo(&lease.hash));
    let hashes = |blobs: Vec<Blob>| -> Vec<String> { blobs.into_iter().map(|b| b.hash).collect() };
    let h = |i: usize| note.attachments[i].hash.clone();
    assert_eq!(hashes(notes.unread_attachments(false)?), [h(0), h(2)]);
    assert_eq!(
        hashes(notes.unread_attachments(true)?),
        [h(0), h(1), h(2), h(3)]
    );
    assert!(notes.set_attachment_text(&note.id, &h(0), "  Rent \r\n\r\n\r\n due ")?);
    assert!(notes.set_attachment_text(&note.id, &h(2), "")?);
    let read = notes.by_id(&note.id)?.ok_or("note")?;
    assert_eq!(
        read.text,
        format!("Papers\n\n{}", extracted("Rent\n\n due"))
    );
    assert!(read.attachment_texts.is_empty());
    assert_eq!(read.removed_attachment_texts, [h(0), h(2)]);
    assert_eq!(hashes(notes.unread_attachments(true)?), [h(1), h(3)]);
    assert!(
        notes
            .set_attachment_text(&note.id, &"0".repeat(64), "x")
            .is_err()
    );
    assert!(
        notes
            .attach_file("note:none", &new_file("a.txt", b"a", None))
            .is_err()
    );
    assert_eq!(read.alone_file(), None, "it has words and five files");
    // Neither waits in the trash.
    notes.trash(&note.id)?;
    assert!(notes.unread_attachments(true)?.is_empty());
    Ok(())
}

#[test]
fn a_note_made_from_a_file_alone_shows_the_file() -> TestResult {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let letter = notes.capture_with_files(
        "",
        None,
        None,
        &[],
        &[],
        &[new_file("Letter.odt", b"PK", None)],
    )?;
    assert_eq!(
        letter.alone_file().map(|a| a.name.as_str()),
        Some("Letter.odt")
    );
    let hash = notes.attach_file(&letter.id, &new_file("Other.ods", b"PK2", None))?;
    assert_eq!(notes.by_id(&letter.id)?.ok_or("note")?.alone_file(), None);
    let with_photo = notes.capture_with_files(
        "",
        None,
        None,
        &[photo(1)],
        &[],
        &[new_file("a.zip", b"z", None)],
    )?;
    assert_eq!(with_photo.alone_file(), None);
    let worded = notes.capture_with_files(
        "About it",
        None,
        None,
        &[],
        &[],
        &[new_file("a.zip", b"z", None)],
    )?;
    assert_eq!(worded.alone_file(), None);
    assert_eq!(
        notes.by_id(&letter.id)?.ok_or("note")?.attachments[1].hash,
        hash
    );
    Ok(())
}

#[test]
fn a_file_goes_whether_read_or_not_its_text_read_out_stays_and_reading_again_adds_a_block()
-> TestResult {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let note = notes.capture_with_files(
        "",
        None,
        None,
        &[],
        &[],
        &[
            new_file("Lease.txt", b"lease", None),
            new_file("Bill.txt", b"bill", None),
            new_file("x.zip", b"zip", None),
        ],
    )?;
    let [lease, bill, zip] = [0, 1, 2].map(|i| note.attachments[i].hash.clone());
    notes.set_attachment_text(&note.id, &lease, "Rent due")?;
    notes.set_attachment_text(&note.id, &bill, "Power bill")?;
    let both = format!("{}\n\n{}", extracted("Rent due"), extracted("Power bill"));
    let read = notes.by_id(&note.id)?.ok_or("note")?;
    assert_eq!(read.text, both);
    assert!(read.attachment_texts.is_empty());
    assert_eq!(read.removed_attachment_texts, [lease.clone(), bill.clone()]);
    assert!(notes.unread_attachments(true)?.is_empty());
    assert!(notes.may_remove_attachment(&note.id, &zip)?);
    notes.remove_attachment(&note.id, &zip)?;
    let mark = store.current_seq()?;
    notes.remove_attachment(&note.id, &lease)?;
    assert_eq!(
        fields_after(&store, mark)?,
        vec![keys::file(&lease)],
        "the file's field alone"
    );
    let read = notes.by_id(&note.id)?.ok_or("note")?;
    let held: Vec<&str> = read.attachments.iter().map(|a| a.hash.as_str()).collect();
    assert_eq!(held, [bill.as_str()]);
    assert!(read.removed_attachments.is_empty());
    assert_eq!(read.text, both);
    assert_eq!(notes.file_bytes(&lease), None, "its bytes go");
    assert!(!store.knows_blob(&format!("file/{lease}"))?);
    assert!(store.missing_blobs()?.is_empty());
    assert!(!notes.may_remove_attachment(&note.id, &lease)?);
    notes.set_attachment_text(&note.id, &bill, "Power bill, March")?;
    assert_eq!(
        notes.by_id(&note.id)?.ok_or("note")?.text,
        format!("{both}\n\n{}", extracted("Power bill, March"))
    );
    Ok(())
}

#[test]
fn what_another_device_wrote_of_a_file_is_read_as_data_only() {
    let hash = "a".repeat(64);
    let read = |value: &str| Attachment::read(&hash, value);
    let plain = read(r#"{"name":"../../.bashrc","size":5,"type":"Text/Plain; charset=utf-8"}"#);
    assert_eq!(
        (plain.name.as_str(), plain.media_type.as_str()),
        (".bashrc", "text/plain")
    );
    assert_eq!((plain.size, plain.pages, plain.computer), (5, None, false));
    let crafted = read(
        r#"{"computer":"yes","name":"inv\u202Efdp.exe\u0007","pages":1.0,"size":-3,"type":"<script>"}"#,
    );
    assert_eq!(crafted.name, "invfdp.exe");
    assert_eq!(crafted.media_type, UNKNOWN_TYPE);
    assert_eq!(
        (crafted.size, crafted.pages, crafted.computer),
        (0, None, false)
    );
    let huge = read(r#"{"name":"..","pages":9007199254740993,"size":9007199254740992}"#);
    assert_eq!(
        (huge.name.as_str(), huge.pages, huge.size),
        ("", None, 1 << 53)
    );
    for garbled in ["", "null", "[1]", "\"name\"", "{\"name\":3}"] {
        let a = read(garbled);
        assert_eq!(
            (a.name.as_str(), a.media_type.as_str(), a.size),
            ("", UNKNOWN_TYPE, 0)
        );
    }
    assert_eq!(clean_name("C:\\Users\\ann\\ Brief.pdf "), "Brief.pdf");
    assert_eq!(clean_name(&"ä".repeat(300)).chars().count(), 255);
    assert_eq!(
        clean_type("application/vnd.oasis.opendocument.text"),
        "application/vnd.oasis.opendocument.text"
    );
    assert_eq!(clean_type("text"), UNKNOWN_TYPE);
    assert_eq!(clean_type("tëxt/plain"), UNKNOWN_TYPE);
}

#[test]
fn a_file_goes_only_to_the_people_of_its_area() -> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let ben = devices.device(2, "Ben")?;
    let (area, private) = household(&ann, &ben)?;
    let notes = Notes::new(&ann);
    let inside = notes.capture("In", Some(&area), None)?;
    let outside = notes.capture("Out", Some(&private), None)?;
    let lease = notes.attach_file(&inside.id, &new_file("Lease.pdf", b"lease", None))?;
    let bill = notes.attach_file(&outside.id, &new_file("Bill.pdf", b"bill", None))?;
    let areas = ann.areas_shared_with(&ben.device_id()?)?;
    assert!(ann.blob_in(&format!("file/{lease}"), &areas)?);
    assert!(!ann.blob_in(&format!("file/{bill}"), &areas)?);
    Ok(())
}

/// A Note captured with `files` in `place`.
fn with_files(notes: &Notes, text: &str, place: Option<&str>, files: &[NewFile]) -> Result<Note> {
    notes.capture_with_files(text, place, None, &[], &[], files)
}

/// Every entry after `mark`: its entity, field and value.
fn entries_written(store: &Store, mark: i64) -> Result<Vec<(String, String, Option<String>)>> {
    Ok(store
        .entries_after(mark)?
        .into_iter()
        .map(|e| (e.entity, e.field, e.value))
        .collect())
}

/// The files waiting to be read by a computer: Note and hash, sorted.
fn waiting(notes: &Notes) -> Result<Vec<(String, String)>> {
    let mut out: Vec<(String, String)> = notes
        .unread_attachments(true)?
        .into_iter()
        .map(|b| (b.note_id, b.hash))
        .collect();
    out.sort();
    Ok(out)
}

#[test]
fn a_moved_file_is_held_before_it_is_let_go_as_written_down_and_is_read_again() -> TestResult {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let mail = with_files(
        &notes,
        "Your invoice",
        None,
        &[
            new_file("Scan.pdf", b"%PDF-1.4 scan", Some(40)),
            new_file("Bill.txt", b"bill", None),
        ],
    )?;
    let [scan, bill] = [0, 1].map(|i| mail.attachments[i].clone());
    notes.set_attachment_text(&mail.id, &bill.hash, "Power bill")?;
    let into = notes.capture("Tax", None, None)?;
    assert!(notes.may_move_attachment(&mail.id, &scan.hash, &into.id)?);
    let mark = store.current_seq()?;
    notes.move_attachment(&mail.id, &scan.hash, &into.id)?;
    assert_eq!(
        entries_written(&store, mark)?,
        [
            (
                into.id.clone(),
                keys::file(&scan.hash),
                Some(
                    r#"{"computer":true,"name":"Scan.pdf","pages":40,"size":13,"type":"application/pdf"}"#
                        .to_string()
                )
            ),
            (mail.id.clone(), keys::file(&scan.hash), None),
        ]
    );
    notes.move_attachment(&mail.id, &bill.hash, &into.id)?;
    let left = note(&store, &mail.id)?;
    assert!(left.attachments.is_empty());
    assert!(left.removed_attachments.is_empty());
    assert_eq!(
        left.text,
        format!("Your invoice\n\n{}", extracted("Power bill"))
    );
    let got = note(&store, &into.id)?;
    assert_eq!(got.attachments, [scan.clone(), bill.clone()]);
    assert_eq!(got.text, "Tax");
    let mut both = vec![
        (into.id.clone(), scan.hash.clone()),
        (into.id.clone(), bill.hash.clone()),
    ];
    both.sort();
    assert_eq!(waiting(&notes)?, both);
    assert!(store.drop_removed_blobs()?.is_empty());
    assert_eq!(
        notes.file_bytes(&scan.hash).as_deref(),
        Some(&b"%PDF-1.4 scan"[..])
    );
    assert_eq!(notes.file_bytes(&bill.hash).as_deref(), Some(&b"bill"[..]));

    // Back where its text still stands, it is not read a second time.
    notes.move_attachment(&into.id, &bill.hash, &mail.id)?;
    assert_eq!(note(&store, &mail.id)?.attachments, [bill]);
    assert_eq!(waiting(&notes)?, [(into.id, scan.hash)]);
    Ok(())
}

#[test]
fn a_note_that_holds_the_file_already_keeps_its_own_and_the_other_only_lets_it_go() -> TestResult {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let from = with_files(&notes, "Mail", None, &[new_file("a.txt", b"same", None)])?;
    let into = with_files(&notes, "Tax", None, &[new_file("b.txt", b"same", None)])?;
    let hash = from.attachments[0].hash.clone();
    let mark = store.current_seq()?;
    notes.move_attachment(&from.id, &hash, &into.id)?;
    assert_eq!(
        entries_written(&store, mark)?,
        [(from.id, keys::file(&hash), None)]
    );
    assert_eq!(note(&store, &into.id)?.attachments[0].name, "b.txt");
    assert_eq!(notes.file_bytes(&hash).as_deref(), Some(&b"same"[..]));
    Ok(())
}

#[test]
fn a_note_of_a_file_lies_where_its_note_lies_and_the_text_read_out_becomes_its_own() -> TestResult {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let places = Places::new(&store);
    let area = places.add_area("Papers")?.id;
    let topic = places.add_topic(&area, "Tax")?.id;
    let mail = with_files(
        &notes,
        "Your invoice",
        Some(&topic),
        &[new_file("Bill.txt", b"bill", None)],
    )?;
    let bill = mail.attachments[0].clone();
    notes.set_attachment_text(&mail.id, &bill.hash, "Power bill")?;
    let id = notes.note_of_attachment(&mail.id, &bill.hash)?;
    let made = note(&store, &id)?;
    assert_eq!(
        (made.text.as_str(), made.place.as_deref()),
        ("", Some(topic.as_str()))
    );
    assert_eq!(made.alone_file(), Some(&bill));
    assert!(NoteKind::of(&store, &id)? == NoteKind::Plain);
    assert!(!store.is_hidden_from_ai(&id)?);
    let left = note(&store, &mail.id)?;
    assert!(left.attachments.is_empty());
    assert_eq!(
        left.text,
        format!("Your invoice\n\n{}", extracted("Power bill"))
    );
    assert_eq!(waiting(&notes)?, [(id.clone(), bill.hash.clone())]);
    assert!(store.drop_removed_blobs()?.is_empty());
    assert!(notes.set_attachment_text(&id, &bill.hash, "Power bill")?);
    assert_eq!(note(&store, &id)?.text, extracted("Power bill"));
    Ok(())
}

#[test]
fn a_sections_file_goes_to_its_note_to_another_and_to_one_of_its_own() -> TestResult {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let area = Places::new(&store).add_area("Papers")?.id;
    let lease = notes.capture("Lease", Some(&area), None)?;
    let merged = with_files(
        &notes,
        "Mail",
        None,
        &[
            new_file("a.txt", b"a", None),
            new_file("b.txt", b"b", None),
            new_file("c.txt", b"c", None),
        ],
    )?;
    let other = notes.capture("Other", None, None)?;
    notes.merge(&merged.id, &lease.id)?;
    let [a, b, c] = [0, 1, 2].map(|i| merged.attachments[i].hash.clone());
    notes.move_attachment(&merged.id, &a, &lease.id)?;
    notes.move_attachment(&merged.id, &b, &other.id)?;
    let id = notes.note_of_attachment(&merged.id, &c)?;
    let held = |id: &str| -> Result<Vec<String>> {
        Ok(note(&store, id)?
            .attachments
            .into_iter()
            .map(|f| f.hash)
            .collect())
    };
    assert_eq!(held(&lease.id)?, [a]);
    assert_eq!(held(&other.id)?, [b]);
    assert_eq!(held(&id)?, [c]);
    assert_eq!(note(&store, &id)?.place, Some(area), "the Section's Note's");
    assert!(notes.sections(&lease.id)?[0].attachments.is_empty());
    Ok(())
}

#[test]
fn moving_a_file_is_refused_without_the_file_to_itself_to_a_section_and_in_the_trash() -> TestResult
{
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let one = |text: &str, name: &str| -> Result<(String, String)> {
        let made = with_files(&notes, text, None, &[new_file(name, name.as_bytes(), None)])?;
        Ok((made.id, made.attachments[0].hash.clone()))
    };
    let (lease, hash) = one("Lease", "a.txt")?;
    let into = notes.capture("Tax", None, None)?.id;
    let (merged, old) = one("Old", "m.txt")?;
    let (gone, lost) = one("Gone", "g.txt")?;
    let under = notes.capture("Under", None, None)?.id;
    notes.merge(&merged, &under)?;
    notes.trash(&under)?;
    notes.trash(&gone)?;
    let section = notes.capture("Section", None, None)?.id;
    notes.merge(&section, &into)?;
    let none = "0".repeat(64);
    let mark = store.current_seq()?;
    let moves: [(&str, &str, &str); 8] = [
        (&lease, &none, &into),
        ("note:none", &hash, &into),
        (&lease, &hash, "note:none"),
        (&lease, &hash, &lease),
        (&lease, &hash, &section),
        (&lease, &hash, &gone),
        (&gone, &lost, &into),
        (&merged, &old, &into),
    ];
    for (from, file, to) in moves {
        assert!(!notes.may_move_attachment(from, file, to)?, "{from} {to}");
        assert!(
            notes.move_attachment(from, file, to).is_err(),
            "{from} {to}"
        );
    }
    let made_of: [(&str, &str); 4] = [
        (&lease, &none),
        ("note:none", &hash),
        (&gone, &lost),
        (&merged, &old),
    ];
    for (from, file) in made_of {
        assert!(notes.note_of_attachment(from, file).is_err(), "{from}");
    }
    assert!(store.entries_after(mark)?.is_empty());
    Ok(())
}

#[test]
fn a_hidden_notes_file_does_not_meet_a_shared_area_and_a_note_made_of_it_is_hidden() -> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let area = ann.share(&Places::new(&ann).add_area("Household")?.id)?;
    let shared = with_files(
        &notes,
        "Shared",
        Some(&area),
        &[new_file("s.txt", b"s", None)],
    )?;
    let hidden = with_files(&notes, "Hidden", None, &[new_file("h.txt", b"h", None)])?;
    ann.set_hidden_from_ai(&hidden.id, true)?;
    let mark = ann.current_seq()?;
    for (from, to) in [(&hidden, &shared), (&shared, &hidden)] {
        let hash = &from.attachments[0].hash;
        assert!(!notes.may_move_attachment(&from.id, hash, &to.id)?);
        assert!(matches!(
            notes.move_attachment(&from.id, hash, &to.id),
            Err(Error::HiddenFromAi(_))
        ));
    }
    assert!(ann.entries_after(mark)?.is_empty());
    let id = notes.note_of_attachment(&hidden.id, &hidden.attachments[0].hash)?;
    assert!(ann.is_marked_hidden_from_ai(&id)?);
    Ok(())
}

#[test]
fn a_member_moves_no_file_from_or_to_anothers_note_and_one_the_owner_moves_is_hers() -> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let ben = devices.device(2, "Ben")?;
    let (area, _) = household(&ann, &ben)?;
    let (hers_notes, his_notes) = (Notes::new(&ann), Notes::new(&ben));
    let hers = with_files(
        &hers_notes,
        "Hers",
        Some(&area),
        &[new_file("hers.txt", b"hers", None)],
    )?;
    let his = with_files(
        &his_notes,
        "His",
        Some(&area),
        &[new_file("his.txt", b"his", None)],
    )?;
    exchange(&ben, &ann, None)?;
    let (a, b) = (&hers.attachments[0].hash, &his.attachments[0].hash);
    let mark = ben.current_seq()?;
    for (from, hash, to) in [(&hers.id, a, &his.id), (&his.id, b, &hers.id)] {
        assert!(!his_notes.may_move_attachment(from, hash, to)?);
        assert!(his_notes.move_attachment(from, hash, to).is_err());
    }
    assert!(his_notes.note_of_attachment(&hers.id, a).is_err());
    assert!(ben.entries_after(mark)?.is_empty(), "nothing written");

    assert_eq!(
        ann.file_added_by(&his.id, b)?.map(|p| p.name),
        Some("Ben".into())
    );
    hers_notes.move_attachment(&his.id, b, &hers.id)?;
    assert_eq!(ann.file_added_by(&hers.id, b)?, None);
    exchange(&ben, &ann, None)?;
    assert!(note(&ben, &his.id)?.attachments.is_empty());
    let got = note(&ben, &hers.id)?.attachments;
    let got: Vec<&String> = got.iter().map(|f| &f.hash).collect();
    assert_eq!(got, [a, b]);
    assert_eq!(his_notes.file_bytes(b).as_deref(), Some(&b"his"[..]));
    Ok(())
}

#[test]
fn the_local_network_carries_a_file_as_large_as_a_bundle_does() {
    assert_eq!(
        crate::lan::MAX_BLOB_BYTES as u64,
        crate::bundle::MAX_BLOB_BYTES
    );
    assert_eq!(crate::lan::MAX_BLOB_BYTES as u64, MAX_FILE_BYTES);
}

#[test]
fn a_file_and_its_text_travel_to_the_other_device() -> TestResult {
    let devices = Devices::new();
    let phone = devices.device(1, "Ann")?;
    let desk = devices.device(3, "Ann")?;
    exchange(&desk, &phone, None)?;
    let scan = Notes::new(&phone).capture_with_files(
        "",
        None,
        None,
        &[],
        &[],
        &[new_file("Scan.pdf", b"%PDF-1.4 thick", Some(30))],
    )?;
    let hash = scan.attachments[0].hash.clone();
    assert!(
        Notes::new(&phone).unread_attachments(false)?.is_empty(),
        "left to the computer"
    );
    exchange(&desk, &phone, None)?;
    assert_eq!(desk.missing_blobs()?, Vec::<String>::new());
    assert_eq!(
        Notes::new(&desk).file_bytes(&hash).as_deref(),
        Some(&b"%PDF-1.4 thick"[..])
    );
    let waiting = Notes::new(&desk).unread_attachments(true)?;
    let waiting: Vec<&str> = waiting.iter().map(|b| b.hash.as_str()).collect();
    assert_eq!(waiting, [hash.as_str()]);
    Notes::new(&desk).set_attachment_text(&scan.id, &hash, "Page one\n\nPage two")?;
    exchange(&desk, &phone, None)?;
    let read = note(&phone, &scan.id)?;
    assert_eq!(read.text, extracted("Page one\n\nPage two"));
    assert!(Notes::new(&phone).unread_attachments(true)?.is_empty());
    Ok(())
}

#[test]
fn a_pdf_nobody_counted_waits_for_its_count_and_then_for_who_reads_so_many_pages() -> TestResult {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let pdf = |name: &'static str, bytes: &'static [u8]| NewFile {
        media_type: "application/pdf",
        ..new_file(name, bytes, None)
    };
    let mail = notes.capture_with_files(
        "Your invoice",
        None,
        None,
        &[],
        &[],
        &[
            pdf("Invoice.pdf", b"%PDF-1.4 inv"),
            pdf("Terms.pdf", b"%PDF-1.4 terms"),
            pdf("Read.pdf", b"%PDF-1.4 read"),
            new_file("Lease.pdf", b"%PDF-1.4 lease", Some(2)),
            new_file("notes.md", b"# Notes", None),
            new_file("plan.dwg", b"dwg", None),
        ],
    )?;
    let [invoice, terms, read, lease, md] =
        [0, 1, 2, 3, 4].map(|i| mail.attachments[i].hash.clone());
    assert!(notes.set_attachment_text(&mail.id, &read, "Read by a computer")?);
    let value = |hash: &str| store.current(&mail.id, &keys::file(hash));
    assert_eq!(
        value(&invoice)?.as_deref(),
        Some(r#"{"computer":true,"name":"Invoice.pdf","size":12,"type":"application/pdf"}"#)
    );
    let hashes = |blobs: Vec<Blob>| -> Vec<String> { blobs.into_iter().map(|b| b.hash).collect() };
    let waiting = notes.uncounted_pdfs()?;
    assert!(waiting.iter().all(|b| b.note_id == mail.id));
    assert_eq!(hashes(waiting), [invoice.clone(), terms.clone()]);
    assert_eq!(
        hashes(notes.unread_attachments(false)?),
        [lease.clone(), md.clone()]
    );

    let mark = store.current_seq()?;
    assert!(notes.set_attachment_pages(&mail.id, &invoice, 3)?);
    assert_eq!(fields_after(&store, mark)?, vec![keys::file(&invoice)]);
    assert_eq!(
        value(&invoice)?.as_deref(),
        Some(r#"{"name":"Invoice.pdf","pages":3,"size":12,"type":"application/pdf"}"#)
    );
    // Counted already.
    assert!(!notes.set_attachment_pages(&mail.id, &invoice, 4)?);
    assert_eq!(
        hashes(notes.uncounted_pdfs()?),
        std::slice::from_ref(&terms)
    );
    // No count, no PDF, or not there.
    assert!(!notes.set_attachment_pages(&mail.id, &terms, MAX_COUNT + 1)?);
    assert!(!notes.set_attachment_pages(&mail.id, &md, 1)?);
    assert!(!notes.set_attachment_pages(&mail.id, &"0".repeat(64), 1)?);
    assert!(!notes.set_attachment_pages("note:none", &terms, 1)?);
    assert_eq!(fields_after(&store, mark)?.len(), 1, "nothing more written");
    assert!(notes.set_attachment_pages(&mail.id, &terms, 11)?);
    assert_eq!(
        value(&terms)?.as_deref(),
        Some(
            r#"{"computer":true,"name":"Terms.pdf","pages":11,"size":14,"type":"application/pdf"}"#
        )
    );
    assert!(notes.uncounted_pdfs()?.is_empty());
    let counted = notes.by_id(&mail.id)?.ok_or("note")?.attachments;
    assert_eq!(
        (counted[0].pages, counted[0].computer),
        (Some(3), false),
        "a phone reads it"
    );
    assert_eq!((counted[1].pages, counted[1].computer), (Some(11), true));
    assert_eq!(
        hashes(notes.unread_attachments(false)?),
        [invoice.clone(), lease.clone(), md.clone()]
    );
    assert_eq!(
        hashes(notes.unread_attachments(true)?),
        [invoice, terms, lease, md]
    );

    let later =
        notes.capture_with_files("", None, None, &[], &[], &[new_file("a.pdf", b"a", None)])?;
    assert_eq!(notes.uncounted_pdfs()?.len(), 1);
    notes.trash(&later.id)?;
    assert!(notes.uncounted_pdfs()?.is_empty());
    Ok(())
}

#[test]
fn a_members_device_counts_no_pages_on_anothers_note() -> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let ben = devices.device(2, "Ben")?;
    let (area, _) = household(&ann, &ben)?;
    let bill = Notes::new(&ann).capture_with_files(
        "Bill",
        Some(&area),
        None,
        &[],
        &[],
        &[new_file("Bill.pdf", b"%PDF-1.4 bill", None)],
    )?;
    let hash = bill.attachments[0].hash.clone();
    exchange(&ben, &ann, None)?;
    assert_eq!(note(&ben, &bill.id)?.attachments[0].hash, hash);
    let mark = ben.current_seq()?;
    assert!(Notes::new(&ben).uncounted_pdfs()?.is_empty());
    assert!(!Notes::new(&ben).set_attachment_pages(&bill.id, &hash, 2)?);
    assert!(ben.entries_after(mark)?.is_empty(), "nothing written");
    assert_eq!(Notes::new(&ann).uncounted_pdfs()?.len(), 1);
    assert!(Notes::new(&ann).set_attachment_pages(&bill.id, &hash, 2)?);
    exchange(&ben, &ann, None)?;
    assert_eq!(note(&ben, &bill.id)?.attachments[0].pages, Some(2));
    Ok(())
}

#[test]
fn a_members_machine_leaves_anothers_file_to_the_owners_and_a_text_of_his_beside_it_is_ignored()
-> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let ben = devices.device(2, "Ben")?;
    let (area, _) = household(&ann, &ben)?;
    let lease = Notes::new(&ann).capture_with_files(
        "Lease",
        Some(&area),
        None,
        &[],
        &[],
        &[
            new_file("Lease.docx", b"PK lease", None),
            new_file("Bill.txt", b"bill", None),
        ],
    )?;
    let [docx, bill] = [0, 1].map(|i| lease.attachments[i].hash.clone());
    Notes::new(&ann).set_attachment_text(&lease.id, &bill, "Power bill")?;
    let own = Notes::new(&ben).capture_with_files(
        "Receipt",
        Some(&area),
        None,
        &[],
        &[],
        &[new_file("Receipt.txt", b"receipt", None)],
    )?;
    let receipt = own.attachments[0].hash.clone();
    exchange(&ben, &ann, None)?;
    let hashes = |store: &Store| -> Result<Vec<String>> {
        Ok(Notes::new(store)
            .unread_attachments(true)?
            .into_iter()
            .map(|b| b.hash)
            .collect())
    };
    assert_eq!(hashes(&ben)?, std::slice::from_ref(&receipt));
    assert_eq!(hashes(&ann)?, [receipt.clone(), docx.clone()]);
    let mark = ben.current_seq()?;
    assert!(!Notes::new(&ben).set_attachment_text(&lease.id, &docx, "Rent due")?);
    assert!(ben.entries_after(mark)?.is_empty(), "nothing written");
    assert!(Notes::new(&ben).set_attachment_text(&own.id, &receipt, "Paid")?);
    // As a version before obf-1234 wrote it, then a modified app: a
    // removal, a text of his and a file of his.
    ben.append(&lease.id, &keys::file_text(&docx), Some("Rent due"), None)?;
    ben.append(&lease.id, &keys::file_text(&docx), None, None)?;
    let gone = StoredText::of(text_format::PLAIN, "Gone", text_format::VERSION).encode();
    ben.append(&lease.id, keys::TEXT, Some(&gone), None)?;
    ben.append(
        &lease.id,
        &keys::file(&"b".repeat(64)),
        Some(r#"{"name":"x.exe","size":1,"type":"application/x"}"#),
        None,
    )?;
    exchange(&ben, &ann, None)?;
    let read = format!("Lease\n\n{}", extracted("Power bill"));
    for store in [&ann, &ben] {
        let note = note(store, &lease.id)?;
        assert_eq!(note.text, read);
        assert!(note.attachment_texts.is_empty(), "his text is ignored");
        assert_eq!(note.attachments.len(), 2, "his file on her Note is ignored");
    }
    assert_eq!(Notes::new(&ben).move_extracted_texts(&wall)?, 0, "not his");
    assert_eq!(
        Notes::new(&ann).move_extracted_texts(&wall)?,
        0,
        "his is no text"
    );
    assert_eq!(hashes(&ann)?, std::slice::from_ref(&docx));
    assert!(Notes::new(&ann).set_attachment_text(&lease.id, &docx, "Rent")?);
    exchange(&ben, &ann, None)?;
    for store in [&ann, &ben] {
        let note = note(store, &lease.id)?;
        assert_eq!(note.text, format!("{read}\n\n{}", extracted("Rent")));
        assert!(note.attachment_texts.is_empty());
        assert_eq!(note.removed_attachment_texts, [docx.clone(), bill.clone()]);
    }
    Ok(())
}

/// The Notes [`Notes::all`] lists, each made on its own by
/// [`Notes::by_id`] from the entities whose current `$type` is a Note's,
/// as before obf-1069.
fn one_by_one(store: &Store) -> Result<Vec<Note>> {
    let notes = Notes::new(store);
    let mut listed = Vec::new();
    for id in store.ever_of_type(keys::TYPE_NOTE)? {
        if store.current(&id, keys::TYPE)?.as_deref() != Some(keys::TYPE_NOTE) {
            continue;
        }
        if let Some(note) = notes.by_id(&id)?
            && !note.is_trashed()
            && !note.is_merged()
        {
            listed.push(note);
        }
    }
    listed.sort_by_key(|n| std::cmp::Reverse(n.captured));
    Ok(listed)
}

/// A store with Areas and Topics, some gone, two Named Places and a
/// Note with a ticked box, as the Dart core's `many_notes_test`: (store,
/// home, gone, desk, orphan).
fn many_notes() -> Result<(Store, [String; 4])> {
    use crate::named_places::keys as named_keys;
    use crate::places::keys as place_keys;
    let store = crate::store::tests::store();
    let places = Places::new(&store);
    let home = places.add_area("Home")?.id;
    let gone = places.add_area("Gone")?.id;
    let work = places.add_area("Work")?.id;
    let desk = places.add_topic(&work, "Desk")?.id;
    let old = places.add_area("Old")?.id;
    let orphan = places.add_topic(&old, "Orphan")?.id;
    // An Area that is gone leaves its Notes and its Topics' Notes
    // Unsorted.
    store.append(&gone, place_keys::TYPE, None, None)?;
    store.append(&old, place_keys::TYPE, None, None)?;
    for (id, name, radius) in [
        ("namedplace:home", "Home", "500.0"),
        ("namedplace:kitchen", "Kitchen", "50.0"),
    ] {
        put(
            &store,
            id,
            &[
                (named_keys::TYPE, Some(named_keys::TYPE_NAMED_PLACE)),
                (named_keys::NAME, Some(name)),
                (named_keys::CENTRE, Some("52.5,13.4")),
                (named_keys::RADIUS, Some(radius)),
            ],
        )?;
    }
    let boxed = Notes::new(&store).capture("☐ milk", None, None)?;
    Boxes::new(&store).tick(
        &boxed.id,
        &boxed.boxes[0].id,
        crate::text_boxes::BoxState::Done,
    )?;
    Ok((store, [home, gone, desk, orphan]))
}

/// Adds `rounds` times one Note of every kind a list tells apart.
fn seed_many(store: &Store, places: &[String; 4], rounds: usize) -> Result<()> {
    let [home, gone, desk, orphan] = places;
    let notes = Notes::new(store);
    let plain = |text: &str| -> Result<String> { Ok(notes.capture(text, None, None)?.id) };
    for i in 0..rounds {
        plain(&format!("plain {i}"))?;
        notes.capture(&format!("home {i}"), Some(home), None)?;
        notes.capture(&format!("desk {i}"), Some(desk), None)?;
        store.append(&plain(&format!("gone {i}"))?, keys::PLACE, Some(gone), None)?;
        store.append(
            &plain(&format!("orphan {i}"))?,
            keys::PLACE,
            Some(orphan),
            None,
        )?;
        let located = plain(&format!("located {i}"))?;
        store.append(&located, keys::LOCATION, Some("52.5,13.4001"), None)?;
        let far = plain(&format!("far {i}"))?;
        store.append(&far, keys::LOCATION, Some("48.1,11.6"), None)?;
        store.append(
            &plain(&format!("spawned {i}"))?,
            keys::SPAWNED,
            Some("x"),
            None,
        )?;
        notes.trash(&plain(&format!("trashed {i}"))?)?;
        let a = plain(&format!("a {i}"))?;
        let b = plain(&format!("b {i}"))?;
        let c = plain(&format!("c {i}"))?;
        notes.merge(&a, &b)?;
        notes.merge(&b, &c)?;
        // Merged both ways on two Devices before they synced.
        let x = plain(&format!("x {i}"))?;
        let y = plain(&format!("y {i}"))?;
        store.append(&x, keys::MERGED, Some(&y), None)?;
        store.append(&y, keys::MERGED, Some(&x), None)?;
        // Merged into a Note this Device does not hold, and a Merge undone.
        let away = format!("note:away{i}");
        store.append(&plain(&format!("z {i}"))?, keys::MERGED, Some(&away), None)?;
        let undone = plain(&format!("undone {i}"))?;
        store.append(&undone, keys::MERGED, Some(&c), None)?;
        store.append(&undone, keys::MERGED, None, None)?;
    }
    Ok(())
}

#[test]
fn many_notes_are_listed_as_made_one_by_one() -> Result<()> {
    let (store, places) = many_notes()?;
    seed_many(&store, &places, 3)?;
    let listed = Notes::new(&store).all()?;
    assert_eq!(listed, one_by_one(&store)?);
    // The smaller of the two Named Places holding it.
    for note in &listed {
        let name = note.context.named_place.as_ref().map(|p| p.name.as_str());
        let located = note.text.starts_with("located");
        assert_eq!(name, located.then_some("Kitchen"), "{}", note.text);
    }
    assert!(listed.iter().any(|n| n.place.is_some()));
    assert!(listed.iter().any(|n| !n.boxes.is_empty()));
    Ok(())
}

#[test]
fn many_notes_are_read_by_their_ids_as_made_one_by_one() -> Result<()> {
    let (store, places) = many_notes()?;
    seed_many(&store, &places, 3)?;
    let notes = Notes::new(&store);
    let mut ids = store.ever_of_type(keys::TYPE_NOTE)?;
    ids.extend([places[0].clone(), places[2].clone(), "note:none".into()]);
    let mut one_by_one = HashMap::new();
    for id in &ids {
        if let Some(note) = notes.by_id(id)? {
            one_by_one.insert(id.clone(), note);
        }
    }
    let listed = notes.all()?;
    assert!(listed.iter().all(|n| one_by_one.get(&n.id) == Some(n)));
    assert!(one_by_one.len() > listed.len());
    let asked = || ids.iter().map(String::as_str);
    // Read anew, with some of their fields read already, and from the
    // pass over every Note a list keeps.
    store.changed_elsewhere();
    assert_eq!(notes.by_ids(asked())?, one_by_one);
    store.changed_elsewhere();
    let known = store.current_fields_of(asked().take(9))?;
    assert_eq!(notes.by_ids_read(asked(), &known)?, one_by_one);
    notes.all()?;
    assert_eq!(notes.by_ids(asked())?, one_by_one);
    Ok(())
}

#[test]
fn the_unsorted_notes_are_counted_as_they_are_listed() -> Result<()> {
    let (store, places) = many_notes()?;
    seed_many(&store, &places, 3)?;
    let notes = Notes::new(&store);
    assert_eq!(notes.unsorted_count()?, notes.unsorted()?.len());
    assert!(notes.unsorted_count()? > 0);
    Ok(())
}

#[test]
fn the_nudge_is_planned_over_the_unsorted_notes_as_they_are_listed() -> TestResult {
    use crate::Alarms;
    use crate::nudges::NudgeAnchor;
    let (store, places) = many_notes()?;
    seed_many(&store, &places, 3)?;
    let notes = Notes::new(&store);
    notes.capture("soon", None, Some(Duration::minutes(10)))?;
    let unreadable = notes.capture("unreadable", None, None)?.id;
    store.append(&unreadable, keys::NUDGE, Some("not a time"), None)?;
    let key = |(id, a): &(String, NudgeAnchor)| (id.clone(), a.captured, a.due);
    let mut listed: Vec<_> = notes
        .unsorted()?
        .iter()
        .map(|n| (n.id.clone(), n.captured, n.nudge_at()))
        .collect();
    let mut anchors: Vec<_> = notes.nudge_anchors()?.iter().map(key).collect();
    listed.sort();
    anchors.sort();
    assert_eq!(anchors, listed);
    // The Nudge counts what Unsorted lists, without making a Note
    // (obf-1091).
    let wall = |at: DateTime<Utc>| at.naive_utc();
    let nudge = Alarms::new(&store).nudge(&wall)?.ok_or("a Nudge")?;
    assert_eq!(nudge.count(), notes.unsorted()?.len());
    assert_eq!(nudge.count(), notes.unsorted_count()?);
    Ok(())
}

#[test]
fn many_notes_take_no_more_reads_than_a_few() -> Result<()> {
    let (store, places) = many_notes()?;
    let notes = Notes::new(&store);
    let reads_of = |read: &dyn Fn() -> Result<()>| -> Result<usize> {
        let before = store.history_reads.load(Ordering::SeqCst);
        read()?;
        Ok(store.history_reads.load(Ordering::SeqCst) - before)
    };
    let all = || notes.all().map(drop);
    let count = || notes.unsorted_count().map(drop);
    seed_many(&store, &places, 1)?;
    let few = reads_of(&all)?;
    let few_count = reads_of(&count)?;
    seed_many(&store, &places, 4)?;
    assert_eq!(reads_of(&all)?, few);
    assert_eq!(reads_of(&count)?, few_count);
    Ok(())
}

#[test]
fn a_type_the_roles_ignore_does_not_count_when_a_type_is_listed() -> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let ben = devices.device(2, "Ben")?;
    let (area, _) = household(&ann, &ben)?;
    let milk = Notes::new(&ann).capture("Buy milk", Some(&area), None)?.id;
    exchange(&ben, &ann, None)?;
    // Not Ben's to do, as a modified app would write it all the same.
    ben.append(&milk, keys::TYPE, None, None)?;
    exchange(&ben, &ann, None)?;
    assert!(!ann.judged()?.ignored.is_empty());
    let listed = ann.entities_of_type(keys::TYPE_NOTE)?;
    assert!(listed.contains(&milk));
    let mut by_one = Vec::new();
    for id in ann.ever_of_type(keys::TYPE_NOTE)? {
        if ann.current(&id, keys::TYPE)?.as_deref() == Some(keys::TYPE_NOTE) {
            by_one.push(id);
        }
    }
    assert_eq!(listed, by_one);
    assert_eq!(Notes::new(&ann).all()?, one_by_one(&ann)?);
    Ok(())
}

// ------------------------------- the photos and recordings waiting (obf-1094)

/// What [`Notes::unread_photos`], or [`Notes::untranscribed`] when
/// `photos` is false, listed before obf-1094: each Note made on its own
/// by [`Notes::by_id`].
fn waiting_one_by_one(store: &Store, photos: bool) -> Result<Vec<Blob>> {
    let notes = Notes::new(store);
    let blobs = |note: &Note| -> Vec<String> {
        if photos {
            note.photos.clone()
        } else {
            note.recordings.clone()
        }
    };
    let waits = |note: &Note, hash: &String| {
        if photos {
            !note.photo_texts.contains_key(hash) && !note.removed_photo_texts.contains(hash)
        } else {
            !note.transcripts.contains_key(hash) && !note.removed_transcripts.contains(hash)
        }
    };
    let mut listed = Vec::new();
    for id in store.entities_of_type(keys::TYPE_NOTE)? {
        if let Some(note) = notes.by_id(&id)?
            && !note.is_trashed()
            && blobs(&note).iter().any(|h| waits(&note, h))
        {
            listed.push(note);
        }
    }
    listed.sort_by_key(|n| std::cmp::Reverse(n.captured));
    let mut out = Vec::new();
    for note in &listed {
        for hash in blobs(note) {
            if waits(note, &hash) {
                out.push(Blob {
                    note_id: note.id.clone(),
                    hash,
                });
            }
        }
    }
    Ok(out)
}

/// Notes of every kind the readers tell apart, their photos and
/// recordings made from `n` up to `n` + 10, as the Dart core's
/// `unread_media_test`; the photos left waiting.
fn seed_media(store: &Store, n: u8) -> Result<Vec<String>> {
    let notes = Notes::new(store);
    notes.capture(&format!("plain {n}"), None, None)?;
    let several = notes.capture_with(
        "several",
        None,
        None,
        &[photo(n), photo(n + 1), photo(n + 2)],
        &[voice(n), voice(n + 1)],
    )?;
    notes.set_photo_text(&several.id, &several.photos[1], "Read")?;
    notes.set_photo_text(&several.id, &several.photos[2], "")?;
    notes.set_transcript(&several.id, &several.recordings[0], "Heard")?;
    for (i, kind) in (0u8..).zip(["read", "removed text", "removed"]) {
        let note =
            notes.capture_with(kind, None, None, &[photo(n + 3 + i)], &[voice(n + 2 + i)])?;
        let (p, r) = (&note.photos[0], &note.recordings[0]);
        if kind == "removed text" {
            // As versions before obf-1234 kept a text beside, then
            // removed it.
            for field in [keys::ocr(p), keys::transcript(r)] {
                store.append(&note.id, &field, Some("Text"), None)?;
                store.append(&note.id, &field, None, None)?;
            }
            continue;
        }
        notes.set_photo_text(&note.id, p, "Text")?;
        notes.set_transcript(&note.id, r, "Words")?;
        if kind == "removed" {
            notes.remove_photo(&note.id, p)?;
            notes.remove_recording(&note.id, r)?;
        }
    }
    let trashed = notes.capture_with("trashed", None, None, &[photo(n + 6)], &[voice(n + 5)])?;
    notes.trash(&trashed.id)?;
    let restored = notes.capture_with("restored", None, None, &[photo(n + 7)], &[voice(n + 6)])?;
    notes.trash(&restored.id)?;
    notes.restore(&restored.id)?;
    let merged = notes.capture_with("merged", None, None, &[photo(n + 8)], &[voice(n + 7)])?;
    let target = notes.capture("target", None, None)?;
    notes.merge(&merged.id, &target.id)?;
    let discarded =
        notes.capture_with("discarded", None, None, &[photo(n + 9)], &[voice(n + 8)])?;
    notes.discard(&discarded.id)?;
    let twin = notes.capture_with("twin", None, None, &[photo(n + 10)], &[voice(n + 9)])?;
    let captured = store.current(&several.id, keys::CAPTURED)?;
    store.append(&twin.id, keys::CAPTURED, captured.as_deref(), None)?;
    Ok(vec![
        several.photos[0].clone(),
        restored.photos[0].clone(),
        merged.photos[0].clone(),
        twin.photos[0].clone(),
    ])
}

#[test]
fn the_photos_and_recordings_waiting_are_those_each_note_made_on_its_own_leaves() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let mut waiting = seed_media(&ann, 0)?;
    waiting.extend(seed_media(&ann, 20)?);
    let photos = notes.unread_photos()?;
    assert_eq!(photos, waiting_one_by_one(&ann, true)?);
    assert_eq!(notes.untranscribed()?, waiting_one_by_one(&ann, false)?);
    let mut hashes: Vec<String> = photos.into_iter().map(|b| b.hash).collect();
    hashes.sort();
    waiting.sort();
    assert_eq!(hashes, waiting);
    assert_eq!(notes.untranscribed()?.len(), 8);
    Ok(())
}

#[test]
fn the_reads_for_the_media_waiting_do_not_grow_with_the_notes() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let reads = |read: &dyn Fn() -> Result<Vec<Blob>>| -> Result<usize> {
        // What the store works out once per change is not counted.
        read()?;
        let count =
            || ann.history_reads.load(Ordering::SeqCst) + ann.logged_reads.load(Ordering::SeqCst);
        let before = count();
        read()?;
        Ok(count() - before)
    };
    let photos = || notes.unread_photos();
    let recordings = || notes.untranscribed();
    seed_media(&ann, 0)?;
    let few_photos = reads(&photos)?;
    let few_recordings = reads(&recordings)?;
    for i in 1..6 {
        seed_media(&ann, 20 * i)?;
    }
    for i in 0..40 {
        notes.capture(&format!("plain {i}"), None, None)?;
    }
    assert_eq!(reads(&photos)?, few_photos);
    assert_eq!(reads(&recordings)?, few_recordings);
    assert!(few_photos <= 2, "{few_photos}");
    Ok(())
}

#[test]
fn a_text_removal_written_by_one_who_may_not_leaves_the_media_waiting_for_the_owners_device()
-> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let ben = devices.device(2, "Ben")?;
    let (area, _) = household(&ann, &ben)?;
    let note =
        Notes::new(&ann).capture_with("Shed", Some(&area), None, &[photo(1)], &[voice(1)])?;
    let (p, r) = (note.photos[0].clone(), note.recordings[0].clone());
    exchange(&ben, &ann, None)?;
    // As a modified app would write it: a Member removes a text only on
    // their own Note.
    ben.append(&note.id, &keys::ocr(&p), None, None)?;
    ben.append(&note.id, &keys::transcript(&r), None, None)?;
    exchange(&ben, &ann, None)?;
    let blob = |hash: &str| Blob {
        note_id: note.id.clone(),
        hash: hash.to_string(),
    };
    assert_eq!(Notes::new(&ann).unread_photos()?, vec![blob(&p)]);
    assert_eq!(Notes::new(&ann).untranscribed()?, vec![blob(&r)]);
    // Ben's Device does not read them into Ann's Note (obf-1234).
    assert!(Notes::new(&ben).unread_photos()?.is_empty());
    assert!(Notes::new(&ben).untranscribed()?.is_empty());
    Ok(())
}

// ------------------------------- text read out of files (obf-1234)

/// The field and value of each entry `store` wrote after `mark`.
fn written_after(store: &Store, mark: i64) -> Result<Vec<(String, Option<String>)>> {
    Ok(store
        .entries_after(mark)?
        .into_iter()
        .map(|e| (e.field, e.value))
        .collect())
}

#[test]
fn reading_a_file_out_appends_a_block_escaped_into_markdown_only_and_nulls_the_field() -> TestResult
{
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let said = "2*3 = _six_\n- not a list";
    let cases = [
        (text_format::PLAIN, "Plain", said),
        (
            text_format::MARKDOWN,
            "**Bold**",
            "2\\*3 = \\_six\\_\n\\- not a list",
        ),
        (text_format::CODE, "x = 1;", said),
    ];
    for (n, (format, text, body)) in (1u8..).zip(cases) {
        let note = notes.capture_full(text, format, None, None, &[], &[voice(n)], &[])?;
        let hash = note.recordings[0].clone();
        let mark = ann.current_seq()?;
        assert!(notes.set_transcript(&note.id, &hash, &format!("  {said} \n"))?);
        let read = notes.by_id(&note.id)?.ok_or("the Note")?;
        assert_eq!(read.text_format, format);
        assert_eq!(
            read.text,
            format!("{text}\n\n{}\n{body}", extracted_text::HEADER)
        );
        let stored = StoredText::of(format, &read.text, text_format::VERSION).encode();
        let mut written = written_after(&ann, mark)?;
        written.sort();
        let mut want = vec![
            (keys::TEXT.to_string(), Some(stored)),
            (keys::transcript(&hash), None),
        ];
        want.sort();
        assert_eq!(written, want);
        assert!(read.transcripts.is_empty());
        assert_eq!(read.removed_transcripts, [hash]);
    }
    assert!(notes.untranscribed()?.is_empty());
    Ok(())
}

#[test]
fn a_markdown_note_shows_the_text_read_out_as_it_was_said() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let note = notes.capture_full(
        "**Todo**",
        text_format::MARKDOWN,
        None,
        None,
        &[photo(1)],
        &[],
        &[],
    )?;
    notes.set_photo_text(&note.id, &note.photos[0], "2*3 and #tag\n- x")?;
    let read = notes.by_id(&note.id)?.ok_or("the Note")?;
    assert!(
        read.visible_text()
            .ends_with("Extracted text\n2*3 and #tag\n- x")
    );
    Ok(())
}

#[test]
fn reading_a_file_out_gives_an_empty_note_the_block_as_its_whole_text_named_by_its_first_line_with_words()
-> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let note = notes.capture_with("", None, None, &[photo(1)], &[])?;
    assert_eq!(note.shown_name(), "");
    notes.set_photo_text(&note.id, &note.photos[0], "RECEIPT\nTotal 12,50")?;
    let read = notes.by_id(&note.id)?.ok_or("the Note")?;
    assert_eq!(read.text, extracted("RECEIPT\nTotal 12,50"));
    assert_eq!(read.shown_name(), "RECEIPT\nTotal 12,50");
    assert_eq!(read.calendar_text(), "RECEIPT\nTotal 12,50");
    assert_eq!(found(&ann, "total 12")?, vec![note.id.clone()]);
    Ok(())
}

#[test]
fn reading_a_file_out_with_no_words_appends_nothing_and_marks_the_file_read() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let note = notes.capture_full(
        "Shed",
        text_format::PLAIN,
        None,
        None,
        &[photo(1)],
        &[voice(1)],
        &[new_file("Blank.txt", b"blank", None)],
    )?;
    let p = note.photos[0].clone();
    let r = note.recordings[0].clone();
    let f = note.attachments[0].hash.clone();
    assert_eq!(notes.unread_photos()?.len(), 1);
    assert_eq!(notes.untranscribed()?.len(), 1);
    assert_eq!(notes.unread_attachments(true)?.len(), 1);
    let mark = ann.current_seq()?;
    assert!(notes.set_photo_text(&note.id, &p, "")?);
    assert!(notes.set_transcript(&note.id, &r, " \n ")?);
    assert!(notes.set_attachment_text(&note.id, &f, "\n\n")?);
    assert_eq!(
        written_after(&ann, mark)?,
        [
            (keys::ocr(&p), None),
            (keys::transcript(&r), None),
            (keys::file_text(&f), None),
        ]
    );
    let read = notes.by_id(&note.id)?.ok_or("the Note")?;
    assert_eq!(read.text, "Shed");
    assert_eq!(read.removed_photo_texts, [p]);
    assert_eq!(read.removed_transcripts, [r]);
    assert_eq!(read.removed_attachment_texts, [f]);
    assert!(notes.unread_photos()?.is_empty());
    assert!(notes.untranscribed()?.is_empty());
    assert!(notes.unread_attachments(true)?.is_empty());
    Ok(())
}

#[test]
fn a_file_read_again_adds_one_more_block_the_earlier_one_as_edited() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let note = notes.capture_with("Card", None, None, &[photo(1)], &[])?;
    let p = &note.photos[0];
    notes.set_photo_text(&note.id, p, "Dr. Weber")?;
    let edited = format!("Card\n\n{}", extracted("Dr. Weber, Mon 9-12"));
    notes.edit(&note.id, &edited)?;
    notes.set_photo_text(&note.id, p, "Dr. Weber")?;
    assert_eq!(
        notes.by_id(&note.id)?.ok_or("the Note")?.text,
        format!("{edited}\n\n{}", extracted("Dr. Weber"))
    );
    Ok(())
}

#[test]
fn a_file_read_out_into_a_merged_note_lands_in_its_section() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let target = notes.capture("Health", None, None)?;
    let merged = notes.capture_with("Dentist", None, None, &[photo(1)], &[])?;
    notes.merge(&merged.id, &target.id)?;
    let waiting = Blob {
        note_id: merged.id.clone(),
        hash: merged.photos[0].clone(),
    };
    assert_eq!(notes.unread_photos()?, [waiting]);
    notes.set_photo_text(&merged.id, &merged.photos[0], "Room 12")?;
    let sections = notes.sections(&target.id)?;
    let section = sections.first().ok_or("the Section")?;
    assert_eq!(section.text, format!("Dentist\n\n{}", extracted("Room 12")));
    assert_eq!(note(&ann, &target.id)?.text, "Health");
    Ok(())
}

#[test]
fn reading_a_file_out_is_refused_for_a_text_in_a_format_not_known_here() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let note = notes.capture_full(
        "Shed",
        text_format::PLAIN,
        None,
        None,
        &[photo(1)],
        &[voice(1)],
        &[new_file("Lease.txt", b"lease", None)],
    )?;
    let future = r#"{"format":"x-future","text":"T"}"#;
    ann.append(&note.id, keys::TEXT, Some(future), None)?;
    assert!(!notes.by_id(&note.id)?.ok_or("the Note")?.text_editable);
    assert!(notes.unread_photos()?.is_empty());
    assert!(notes.untranscribed()?.is_empty());
    assert!(notes.unread_attachments(true)?.is_empty());
    let mark = ann.current_seq()?;
    assert!(!notes.set_photo_text(&note.id, &note.photos[0], "A")?);
    assert!(!notes.set_transcript(&note.id, &note.recordings[0], "B")?);
    assert!(!notes.set_attachment_text(&note.id, &note.attachments[0].hash, "C")?);
    assert!(ann.entries_after(mark)?.is_empty(), "nothing written");
    assert_eq!(ann.current(&note.id, keys::TEXT)?.as_deref(), Some(future));
    Ok(())
}

#[test]
fn removing_a_photo_recording_or_file_leaves_the_text_read_out_of_it_alone() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let note = notes.capture_full(
        "Shed",
        text_format::PLAIN,
        None,
        None,
        &[photo(1)],
        &[voice(1)],
        &[new_file("Lease.txt", b"lease", None)],
    )?;
    let p = note.photos[0].clone();
    let r = note.recordings[0].clone();
    let f = note.attachments[0].hash.clone();
    notes.set_photo_text(&note.id, &p, "Photo")?;
    notes.set_transcript(&note.id, &r, "Voice")?;
    notes.set_attachment_text(&note.id, &f, "File")?;
    let text = notes.by_id(&note.id)?.ok_or("the Note")?.text;
    assert_eq!(
        text,
        format!(
            "Shed\n\n{}\n\n{}\n\n{}",
            extracted("Photo"),
            extracted("Voice"),
            extracted("File")
        )
    );
    let mark = ann.current_seq()?;
    notes.remove_photo(&note.id, &p)?;
    notes.remove_recording(&note.id, &r)?;
    notes.remove_attachment(&note.id, &f)?;
    assert_eq!(
        written_after(&ann, mark)?,
        [
            (keys::photo(&p), None),
            (keys::audio(&r), None),
            (keys::file(&f), None),
        ]
    );
    let read = notes.by_id(&note.id)?.ok_or("the Note")?;
    assert_eq!(read.text, text);
    assert!(read.photos.is_empty() && read.recordings.is_empty());
    assert!(read.attachments.is_empty());
    Ok(())
}

#[test]
fn a_members_device_reads_nothing_into_anothers_note_and_into_their_own_it_does() -> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let ben = devices.device(2, "Ben")?;
    let (area, _) = household(&ann, &ben)?;
    let hers = Notes::new(&ann).capture_full(
        "Shed",
        text_format::PLAIN,
        Some(&area),
        None,
        &[photo(1)],
        &[voice(1)],
        &[new_file("Lease.txt", b"lease", None)],
    )?;
    let his = Notes::new(&ben).capture_full(
        "Garage",
        text_format::PLAIN,
        Some(&area),
        None,
        &[photo(2)],
        &[voice(2)],
        &[new_file("Bill.txt", b"bill", None)],
    )?;
    exchange(&ben, &ann, None)?;
    let listed = |store: &Store| -> Result<Vec<String>> {
        let notes = Notes::new(store);
        let mut out = notes.unread_photos()?;
        out.extend(notes.untranscribed()?);
        out.extend(notes.unread_attachments(true)?);
        Ok(out.into_iter().map(|b| b.note_id).collect())
    };
    assert_eq!(
        listed(&ben)?,
        [his.id.clone(), his.id.clone(), his.id.clone()]
    );
    let of = |ids: &[String], id: &str| ids.iter().filter(|i| *i == id).count();
    let hers_listed = listed(&ann)?;
    assert_eq!(of(&hers_listed, &his.id), 3);
    assert_eq!(of(&hers_listed, &hers.id), 3);

    let theirs = Notes::new(&ben);
    let mark = ben.current_seq()?;
    assert!(!theirs.set_photo_text(&hers.id, &hers.photos[0], "Photo")?);
    assert!(!theirs.set_transcript(&hers.id, &hers.recordings[0], "Voice")?);
    assert!(!theirs.set_attachment_text(&hers.id, &hers.attachments[0].hash, "File")?);
    assert!(ben.entries_after(mark)?.is_empty(), "nothing written");

    assert!(theirs.set_photo_text(&his.id, &his.photos[0], "Mine")?);
    assert_eq!(
        note(&ben, &his.id)?.text,
        format!("Garage\n\n{}", extracted("Mine"))
    );

    exchange(&ben, &ann, None)?;
    assert_eq!(note(&ann, &hers.id)?.text, "Shed");
    assert_eq!(of(&listed(&ann)?, &hers.id), 3);
    assert!(Notes::new(&ann).set_photo_text(&hers.id, &hers.photos[0], "Photo")?);
    exchange(&ben, &ann, None)?;
    assert_eq!(
        note(&ben, &hers.id)?.text,
        format!("Shed\n\n{}", extracted("Photo"))
    );
    Ok(())
}

#[test]
fn a_text_a_members_device_wrote_beside_anothers_file_is_ignored_and_on_his_own_note_moved()
-> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let ben = devices.device(2, "Ben")?;
    let (area, _) = household(&ann, &ben)?;
    let hers = Notes::new(&ann).capture_full(
        "Shed",
        text_format::PLAIN,
        Some(&area),
        None,
        &[photo(1)],
        &[voice(1)],
        &[new_file("Lease.txt", b"lease", None)],
    )?;
    let his = Notes::new(&ben).capture_full(
        "Garage",
        text_format::PLAIN,
        Some(&area),
        None,
        &[photo(2)],
        &[],
        &[],
    )?;
    exchange(&ben, &ann, None)?;
    let (shot, heard, file) = (
        hers.photos[0].clone(),
        hers.recordings[0].clone(),
        hers.attachments[0].hash.clone(),
    );
    // As a version before obf-1234 or a modified app would write them.
    ben.append(&hers.id, &keys::ocr(&shot), Some("Rude"), None)?;
    ben.append(&hers.id, &keys::transcript(&heard), Some("Rude"), None)?;
    ben.append(&hers.id, &keys::file_text(&file), Some("Rude"), None)?;
    ben.append(&his.id, &keys::ocr(&his.photos[0]), Some("His"), None)?;
    exchange(&ben, &ann, None)?;
    for store in [&ann, &ben] {
        let note = note(store, &hers.id)?;
        assert_eq!(note.text, "Shed");
        assert!(note.photo_texts.is_empty());
        assert!(note.transcripts.is_empty());
        assert!(note.attachment_texts.is_empty());
        assert!(found(store, "Rude")?.is_empty());
    }
    assert_eq!(Notes::new(&ben).move_extracted_texts(&wall)?, 1, "his own");
    exchange(&ben, &ann, None)?;
    let mark = ann.current_seq()?;
    assert_eq!(Notes::new(&ann).move_extracted_texts(&wall)?, 0);
    assert!(ann.entries_after(mark)?.is_empty(), "nothing written");

    let notes = Notes::new(&ann);
    let pairs = |list: Vec<Blob>| -> Vec<(String, String)> {
        list.into_iter().map(|b| (b.note_id, b.hash)).collect()
    };
    assert_eq!(
        pairs(notes.unread_photos()?),
        [(hers.id.clone(), shot.clone())]
    );
    assert_eq!(
        pairs(notes.untranscribed()?),
        [(hers.id.clone(), heard.clone())]
    );
    assert_eq!(
        pairs(notes.unread_attachments(true)?),
        [(hers.id.clone(), file.clone())]
    );
    assert!(notes.set_photo_text(&hers.id, &shot, "Photo")?);
    assert!(notes.set_transcript(&hers.id, &heard, "Voice")?);
    assert!(notes.set_attachment_text(&hers.id, &file, "File")?);
    exchange(&ben, &ann, None)?;
    for store in [&ann, &ben] {
        assert_eq!(
            note(store, &hers.id)?.text,
            format!(
                "Shed\n\n{}\n\n{}\n\n{}",
                extracted("Photo"),
                extracted("Voice"),
                extracted("File")
            )
        );
        assert_eq!(
            note(store, &his.id)?.text,
            format!("Garage\n\n{}", extracted("His"))
        );
        assert_eq!(Notes::new(store).move_extracted_texts(&wall)?, 0);
    }
    Ok(())
}

/// A Note in `format` holding a photo, a recording and a file:
/// (id, photo, recording, file).
fn held(store: &Store, text: &str, format: &str, n: u8) -> Result<[String; 4]> {
    let name = format!("Lease {n}.txt");
    let bytes = format!("lease {n}");
    let note = Notes::new(store).capture_full(
        text,
        format,
        None,
        None,
        &[photo(n)],
        &[voice(n)],
        &[new_file(&name, bytes.as_bytes(), None)],
    )?;
    Ok([
        note.id,
        note.photos[0].clone(),
        note.recordings[0].clone(),
        note.attachments[0].hash.clone(),
    ])
}

#[test]
fn moving_the_old_texts_appends_each_escaped_into_markdown_only_and_nothing_the_second_time()
-> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let plain = held(&ann, "Plain", text_format::PLAIN, 1)?;
    let markdown = held(&ann, "**Bold**", text_format::MARKDOWN, 2)?;
    let code = held(&ann, "x = 1;", text_format::CODE, 3)?;
    for [id, p, _, _] in [&plain, &markdown, &code] {
        ann.append(id, &keys::ocr(p), Some(" 2*3 "), None)?;
    }
    assert_eq!(notes.move_extracted_texts(&wall)?, 3);
    assert_eq!(
        note(&ann, &plain[0])?.text,
        format!("Plain\n\n{}", extracted("2*3"))
    );
    assert_eq!(
        note(&ann, &markdown[0])?.text,
        format!("**Bold**\n\n{}", extracted("2\\*3"))
    );
    assert_eq!(
        note(&ann, &code[0])?.text,
        format!("x = 1;\n\n{}", extracted("2*3"))
    );
    for [id, p, _, _] in [&plain, &markdown, &code] {
        let read = note(&ann, id)?;
        assert!(read.photo_texts.is_empty());
        assert_eq!(&read.removed_photo_texts, std::slice::from_ref(p));
        assert_eq!(ann.current(id, &keys::ocr(p))?, None);
    }
    let mark = ann.current_seq()?;
    assert_eq!(notes.move_extracted_texts(&wall)?, 0);
    assert!(ann.entries_after(mark)?.is_empty());
    Ok(())
}

#[test]
fn moving_takes_the_texts_of_one_note_in_the_order_their_fields_were_first_written() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let [id, p, r, f] = held(&ann, "Shed", text_format::PLAIN, 1)?;
    ann.append(&id, &keys::transcript(&r), Some(""), None)?;
    ann.append(&id, &keys::file_text(&f), Some("File"), None)?;
    ann.append(&id, &keys::ocr(&p), Some("Photo"), None)?;
    ann.append(&id, &keys::transcript(&r), Some("Voice"), None)?;
    let mark = ann.current_seq()?;
    assert_eq!(notes.move_extracted_texts(&wall)?, 1);
    assert_eq!(
        note(&ann, &id)?.text,
        format!(
            "Shed\n\n{}\n\n{}\n\n{}",
            extracted("Voice"),
            extracted("File"),
            extracted("Photo")
        )
    );
    let mut fields = fields_after(&ann, mark)?;
    fields.sort();
    let mut want = vec![
        keys::TEXT.to_string(),
        keys::transcript(&r),
        keys::file_text(&f),
        keys::ocr(&p),
    ];
    want.sort();
    assert_eq!(fields, want);
    Ok(())
}

#[test]
fn moving_takes_the_texts_of_removed_files_too() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let [id, p, r, f] = held(&ann, "Shed", text_format::PLAIN, 1)?;
    ann.append(&id, &keys::ocr(&p), Some("Photo"), None)?;
    ann.append(&id, &keys::photo(&p), None, None)?;
    ann.append(&id, &keys::transcript(&r), Some("Voice"), None)?;
    ann.append(&id, &keys::audio(&r), None, None)?;
    ann.append(&id, &keys::file_text(&f), Some("File"), None)?;
    ann.append(&id, &keys::file(&f), None, None)?;
    let read = note(&ann, &id)?;
    assert_eq!(read.removed_photos, std::slice::from_ref(&p));
    assert_eq!(read.removed_recordings, std::slice::from_ref(&r));
    assert_eq!(read.removed_attachments.len(), 1);
    assert_eq!(notes.move_extracted_texts(&wall)?, 1);
    let read = note(&ann, &id)?;
    assert_eq!(
        read.text,
        format!(
            "Shed\n\n{}\n\n{}\n\n{}",
            extracted("Photo"),
            extracted("Voice"),
            extracted("File")
        )
    );
    assert!(read.removed_photos.is_empty() && read.removed_recordings.is_empty());
    assert!(read.removed_attachments.is_empty());
    assert!(read.photo_texts.is_empty() && read.transcripts.is_empty());
    assert!(read.attachment_texts.is_empty());
    Ok(())
}

#[test]
fn moving_leaves_an_empty_text_as_it_is() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let [empty, empty_p, empty_r, _] = held(&ann, "Empty", text_format::PLAIN, 1)?;
    let [mixed, mixed_p, _, mixed_f] = held(&ann, "Mixed", text_format::PLAIN, 2)?;
    ann.append(&empty, &keys::ocr(&empty_p), Some(""), None)?;
    ann.append(&empty, &keys::transcript(&empty_r), Some(" \n "), None)?;
    ann.append(&mixed, &keys::ocr(&mixed_p), Some(""), None)?;
    ann.append(&mixed, &keys::file_text(&mixed_f), Some("File"), None)?;
    assert_eq!(notes.move_extracted_texts(&wall)?, 1);
    assert_eq!(note(&ann, &empty)?.text, "Empty");
    assert_eq!(
        ann.current(&empty, &keys::ocr(&empty_p))?.as_deref(),
        Some("")
    );
    assert_eq!(
        ann.current(&empty, &keys::transcript(&empty_r))?.as_deref(),
        Some(" \n ")
    );
    assert_eq!(
        note(&ann, &mixed)?.text,
        format!("Mixed\n\n{}", extracted("File"))
    );
    assert_eq!(
        ann.current(&mixed, &keys::ocr(&mixed_p))?.as_deref(),
        Some("")
    );
    assert_eq!(ann.current(&mixed, &keys::file_text(&mixed_f))?, None);
    assert_eq!(notes.move_extracted_texts(&wall)?, 0);
    Ok(())
}

#[test]
fn moving_skips_a_note_whose_text_is_in_a_format_not_known_here() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let [id, p, _, _] = held(&ann, "Shed", text_format::PLAIN, 1)?;
    let future = r#"{"format":"x-future","text":"T"}"#;
    ann.append(&id, keys::TEXT, Some(future), None)?;
    ann.append(&id, &keys::ocr(&p), Some("Photo"), None)?;
    let mark = ann.current_seq()?;
    assert_eq!(notes.move_extracted_texts(&wall)?, 0);
    assert!(ann.entries_after(mark)?.is_empty());
    assert_eq!(ann.current(&id, &keys::ocr(&p))?.as_deref(), Some("Photo"));
    assert_eq!(ann.current(&id, keys::TEXT)?.as_deref(), Some(future));
    Ok(())
}

#[test]
fn moving_skips_anothers_note_on_a_members_device_and_the_owners_moves_it() -> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let ben = devices.device(2, "Ben")?;
    let (area, _) = household(&ann, &ben)?;
    let hers = Notes::new(&ann).capture_with("Shed", Some(&area), None, &[photo(1)], &[])?;
    let his = Notes::new(&ben).capture_with("Garage", Some(&area), None, &[photo(2)], &[])?;
    ann.append(&hers.id, &keys::ocr(&hers.photos[0]), Some("Hers"), None)?;
    ben.append(&his.id, &keys::ocr(&his.photos[0]), Some("His"), None)?;
    exchange(&ben, &ann, None)?;
    let mark = ben.current_seq()?;
    assert_eq!(Notes::new(&ben).move_extracted_texts(&wall)?, 1, "his own");
    let entities: BTreeSet<String> = ben
        .entries_after(mark)?
        .into_iter()
        .map(|e| e.entity)
        .collect();
    assert_eq!(entities, BTreeSet::from([his.id.clone()]));
    assert_eq!(note(&ben, &hers.id)?.text, "Shed");
    exchange(&ben, &ann, None)?;
    assert_eq!(
        Notes::new(&ann).move_extracted_texts(&wall)?,
        1,
        "hers alone left"
    );
    exchange(&ben, &ann, None)?;
    for store in [&ann, &ben] {
        assert_eq!(
            note(store, &hers.id)?.text,
            format!("Shed\n\n{}", extracted("Hers"))
        );
        assert_eq!(
            note(store, &his.id)?.text,
            format!("Garage\n\n{}", extracted("His"))
        );
        assert_eq!(Notes::new(store).move_extracted_texts(&wall)?, 0);
    }
    Ok(())
}

#[test]
fn moving_on_two_own_devices_before_they_sync_moves_each_text_once_on_each() -> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let desk = devices.device(3, "Ann")?;
    let [id, p, _, _] = held(&ann, "Shed", text_format::PLAIN, 1)?;
    ann.append(&id, &keys::ocr(&p), Some("Photo"), None)?;
    exchange(&desk, &ann, None)?;
    assert_eq!(Notes::new(&ann).move_extracted_texts(&wall)?, 1);
    assert_eq!(Notes::new(&desk).move_extracted_texts(&wall)?, 1);
    exchange(&desk, &ann, None)?;
    for store in [&ann, &desk] {
        assert_eq!(
            note(store, &id)?.text,
            format!("Shed\n\n{}", extracted("Photo"))
        );
        assert!(store.conflict_on(&id, keys::TEXT)?.is_none());
        assert_eq!(Notes::new(store).move_extracted_texts(&wall)?, 0);
    }
    Ok(())
}

#[test]
fn moving_takes_the_texts_of_a_note_in_the_trash_too() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let [id, p, _, _] = held(&ann, "Old", text_format::PLAIN, 1)?;
    ann.append(&id, &keys::ocr(&p), Some("Photo"), None)?;
    notes.trash(&id)?;
    assert_eq!(notes.move_extracted_texts(&wall)?, 1);
    notes.restore(&id)?;
    assert_eq!(
        note(&ann, &id)?.text,
        format!("Old\n\n{}", extracted("Photo"))
    );
    Ok(())
}

/// Ann's Device with a Shopping List "Groceries" holding Flour, and its
/// id.
fn groceries() -> std::result::Result<(Store, String), Box<dyn std::error::Error>> {
    let ann = Devices::new().device(1, "Ann")?;
    let list = Notes::new(&ann).capture("Groceries\nFlour", None, None)?.id;
    crate::ShoppingLists::new(&ann).make(&list)?;
    Ok((ann, list))
}

/// The Lines of the Shopping List `list` as they show.
fn lines_of(store: &Store, list: &str) -> Result<Vec<String>> {
    Ok(crate::ShoppingLists::new(store)
        .by_note(list, &wall)?
        .map(|l| l.lines)
        .unwrap_or_default()
        .into_iter()
        .map(|l| l.text)
        .collect())
}

#[test]
fn moving_a_voice_captures_transcript_adds_the_items_said_to_the_list_it_owes() -> TestResult {
    let (ann, list) = groceries()?;
    let (notes, lists) = (Notes::new(&ann), crate::ShoppingLists::new(&ann));
    let capture = notes.capture_with("", None, None, &[], &[voice(1)])?;
    lists.add_voice_capture(&list, &capture.id, &wall)?;
    assert_eq!(lists.owed_to(&capture.id)?, Some(list.clone()));
    let said = Some("Milk und Eggs");
    ann.append(
        &capture.id,
        &keys::transcript(&capture.recordings[0]),
        said,
        None,
    )?;
    assert_eq!(notes.move_extracted_texts(&wall)?, 1);
    assert_eq!(lines_of(&ann, &list)?, ["Flour", "Milk", "Eggs"]);
    assert_eq!(lists.owed_to(&capture.id)?, None);
    let sections = notes.sections(&list)?;
    let section = sections.first().ok_or("the Section")?;
    assert_eq!(section.text, extracted("Milk und Eggs"));
    Ok(())
}

#[test]
fn moving_adds_the_items_said_of_each_transcript_of_a_voice_capture() -> TestResult {
    let (ann, list) = groceries()?;
    let (notes, lists) = (Notes::new(&ann), crate::ShoppingLists::new(&ann));
    let capture = notes.capture_with("", None, None, &[], &[voice(1)])?;
    notes.add_recording(&capture.id, &voice(2))?;
    let hashes = note(&ann, &capture.id)?.recordings;
    lists.add_voice_capture(&list, &capture.id, &wall)?;
    ann.append(
        &capture.id,
        &keys::transcript(&hashes[0]),
        Some("Milk"),
        None,
    )?;
    ann.append(
        &capture.id,
        &keys::transcript(&hashes[1]),
        Some("Tea"),
        None,
    )?;
    assert_eq!(notes.move_extracted_texts(&wall)?, 1);
    assert_eq!(lines_of(&ann, &list)?, ["Flour", "Milk", "Tea"]);
    assert_eq!(lists.owed_to(&capture.id)?, None);
    Ok(())
}

#[test]
fn moving_still_owes_the_items_of_a_recording_not_transcribed_yet() -> TestResult {
    let (ann, list) = groceries()?;
    let (notes, lists) = (Notes::new(&ann), crate::ShoppingLists::new(&ann));
    let capture = notes.capture_with("", None, None, &[], &[voice(1)])?;
    notes.add_recording(&capture.id, &voice(2))?;
    let hashes = note(&ann, &capture.id)?.recordings;
    lists.add_voice_capture(&list, &capture.id, &wall)?;
    ann.append(
        &capture.id,
        &keys::transcript(&hashes[0]),
        Some("Milk"),
        None,
    )?;
    assert_eq!(notes.move_extracted_texts(&wall)?, 1);
    assert_eq!(lines_of(&ann, &list)?, ["Flour", "Milk"]);
    assert_eq!(lists.owed_to(&capture.id)?, Some(list.clone()));
    Ok(())
}

// ------------------------------------- Deleting a Section (obf-1349)

fn section_ids(sections: &[Section]) -> Vec<String> {
    sections.iter().map(|s| s.id.clone()).collect()
}

#[test]
fn an_amends_section_goes_to_the_trash_and_out_of_search_and_backlinks() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let note = notes.capture("Plumber on Monday", None, None)?;
    let key = notes.amend(&note.id, "Bring the key")?;
    let kept = notes.amend(&note.id, "Ring twice")?;
    let linking = notes.capture("See the plumber", None, None)?;
    let link = notes.amend_as(
        &linking.id,
        &format!(
            "[Plumber]({})",
            crate::app_link::AppLink::Note(note.id.clone()).url()
        ),
        crate::text_format::MARKDOWN,
    )?;
    let backlinks = |id: &str| -> Result<Vec<String>> {
        Ok(crate::backlinks::Backlinks::new(&ann)
            .to(id, &HashSet::new())?
            .into_iter()
            .map(|n| n.id)
            .collect())
    };
    assert_eq!(backlinks(&note.id)?, vec![linking.id.clone()]);

    assert!(notes.may_delete_section(&key.id)?);
    notes.delete_section(&key.id)?;
    notes.delete_section(&link.id)?;

    assert_eq!(
        section_ids(&notes.sections(&note.id)?),
        vec![kept.id.clone()]
    );
    assert_eq!(notes.section_by_id(&key.id)?, None);
    assert!(found(&ann, "key")?.is_empty());
    assert_eq!(found(&ann, "twice")?, vec![note.id.clone()]);
    assert!(backlinks(&note.id)?.is_empty());
    assert!(!notes.may_delete_section(&key.id)?);
    assert!(notes.trashed()?.is_empty(), "a Note's trash as it was");
    let trashed = notes.trashed_sections()?;
    let listed: Vec<&str> = trashed.iter().map(|t| t.section.id.as_str()).collect();
    assert_eq!(listed, [link.id.as_str(), key.id.as_str()]);
    let last = trashed.last().ok_or("a Section in the trash")?;
    assert_eq!(last.note.id, note.id);
    assert_eq!(last.section.text, "Bring the key");
    assert_eq!(last.purge_at(), last.trashed + Notes::trash_keep());
    Ok(())
}

#[test]
fn a_deleted_section_comes_back_to_its_place() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let note = notes.capture("Plumber on Monday", None, None)?;
    let first = notes.amend(&note.id, "Bring the key")?;
    let second = notes.amend(&note.id, "Ring twice")?;
    notes.delete_section(&first.id)?;
    notes.restore_section(&first.id)?;
    assert_eq!(
        section_ids(&notes.sections(&note.id)?),
        vec![first.id.clone(), second.id.clone()]
    );
    assert!(notes.trashed_sections()?.is_empty());
    assert!(notes.restore_section(&first.id).is_err());
    Ok(())
}

#[test]
fn a_merged_notes_section_is_not_deleted_as_an_amend() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let into = notes.capture("Plumber", None, None)?;
    let merged = notes.capture("Plumber number", None, None)?;
    notes.merge(&merged.id, &into.id)?;
    assert!(notes.may_delete_section(&merged.id)?);
    assert!(notes.delete_section(&merged.id).is_err());
    Ok(())
}

#[test]
fn a_deleted_section_is_not_listed_once_its_note_is_in_the_trash_and_goes_with_it() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let note = notes.capture("Plumber on Monday", None, None)?;
    let key = notes.amend(&note.id, "Bring the key")?;
    notes.delete_section(&key.id)?;
    notes.trash(&note.id)?;
    assert!(notes.trashed_sections()?.is_empty());
    let emptied = crate::trash::Trash::new(&ann).empty()?;
    assert_eq!(emptied.notes, vec![note.id.clone()]);
    assert!(emptied.sections.is_empty());
    assert_eq!(ann.current(&key.id, keys::TYPE)?, None);
    Ok(())
}

#[test]
fn a_deleted_section_is_due_for_the_purge_after_30_days_and_emptied_at_once() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let note = notes.capture("Plumber on Monday", None, None)?;
    let key = notes.amend(&note.id, "Bring the key")?;
    let kept = notes.amend(&note.id, "Ring twice")?;
    notes.delete_section(&key.id)?;
    let at = notes
        .trashed_sections()?
        .first()
        .ok_or("a Section in the trash")?
        .trashed;
    let before = at + Notes::trash_keep() - Duration::seconds(1);
    assert!(notes.purgeable_sections(Some(before))?.is_empty());
    let due = at + Notes::trash_keep();
    assert_eq!(notes.purgeable_sections(Some(due))?, vec![key.id.clone()]);
    let trash = crate::trash::Trash::new(&ann);
    let to_empty = trash.to_empty()?;
    assert!(to_empty.notes.is_empty());
    assert_eq!(to_empty.sections, vec![key.id.clone()]);
    assert!(!to_empty.is_empty());
    let emptied = trash.empty()?;
    assert_eq!(emptied.sections, vec![key.id.clone()]);
    assert_eq!(ann.current(&key.id, keys::TYPE)?, None);
    assert_eq!(section_ids(&notes.sections(&note.id)?), vec![kept.id]);
    assert!(trash.to_empty()?.is_empty());
    Ok(())
}

#[test]
fn deleting_a_merged_notes_section_undoes_the_merge_and_trashes_it() -> TestResult {
    let ann = Devices::new().device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let routines = crate::routines::Routines::new(&ann);
    let into = notes.capture("Plumber", None, None)?;
    let merged = notes.capture("Plumber number", None, None)?;
    notes.merge(&merged.id, &into.id)?;
    routines.trash_merged_note(&merged.id)?;
    assert!(notes.sections(&into.id)?.is_empty());
    let gone = note(&ann, &merged.id)?;
    assert_eq!(gone.merged_into, None);
    assert!(gone.is_trashed());
    let in_trash: Vec<String> = notes.trashed()?.into_iter().map(|n| n.id).collect();
    assert_eq!(in_trash, vec![merged.id.clone()]);

    // Its undo: back and merged again; taken back twice, nothing more.
    routines.restore_merged_note(&merged.id, &into.id)?;
    let back = note(&ann, &merged.id)?;
    assert!(!back.is_trashed());
    assert_eq!(back.merged_into.as_deref(), Some(into.id.as_str()));
    assert_eq!(
        section_ids(&notes.sections(&into.id)?),
        vec![merged.id.clone()]
    );
    let mark = ann.current_seq()?;
    routines.restore_merged_note(&merged.id, &into.id)?;
    assert!(ann.entries_after(mark)?.is_empty());

    // Restored from the trash, it is a Note of its own; so where its
    // target went to the trash meanwhile.
    routines.trash_merged_note(&merged.id)?;
    notes.trash(&into.id)?;
    routines.restore_merged_note(&merged.id, &into.id)?;
    let alone = note(&ann, &merged.id)?;
    assert!(!alone.is_trashed());
    assert_eq!(alone.merged_into, None);
    Ok(())
}

#[test]
fn a_member_deletes_and_restores_an_amend_of_their_own_only() -> TestResult {
    let devices = Devices::new();
    let ann = devices.device(1, "Ann")?;
    let ben = devices.device(2, "Ben")?;
    let (area, _) = household(&ann, &ben)?;
    let note = Notes::new(&ann).capture("Toner", Some(&area), None)?;
    let amend = Notes::new(&ann).amend(&note.id, "Order more")?;
    let into = Notes::new(&ann).capture("Paper", Some(&area), None)?;
    let merged = Notes::new(&ann).capture("A4", Some(&area), None)?;
    Notes::new(&ann).merge(&merged.id, &into.id)?;
    exchange(&ben, &ann, None)?;
    let own = Notes::new(&ben).amend(&note.id, "Ben ordered it")?;
    assert!(Notes::new(&ben).may_delete_section(&own.id)?);
    Notes::new(&ben).delete_section(&own.id)?;
    exchange(&ben, &ann, None)?;
    for store in [&ann, &ben] {
        let shown = section_ids(&Notes::new(store).sections(&note.id)?);
        assert_eq!(shown, vec![amend.id.clone()]);
    }
    Notes::new(&ben).restore_section(&own.id)?;
    exchange(&ben, &ann, None)?;
    for store in [&ann, &ben] {
        let shown = section_ids(&Notes::new(store).sections(&note.id)?);
        assert_eq!(shown, vec![amend.id.clone(), own.id.clone()]);
    }

    // Another's Amend and merged Note: refused, and written all the
    // same, ignored everywhere.
    let mark = ben.current_seq()?;
    assert!(!Notes::new(&ben).may_delete_section(&amend.id)?);
    assert!(Notes::new(&ben).delete_section(&amend.id).is_err());
    assert!(!Notes::new(&ben).may_delete_section(&merged.id)?);
    assert!(
        crate::routines::Routines::new(&ben)
            .trash_merged_note(&merged.id)
            .is_err()
    );
    assert!(ben.entries_after(mark)?.is_empty(), "nothing written");
    ben.append(
        &amend.id,
        keys::TRASHED,
        Some("2026-03-01T09:00:00.000Z"),
        None,
    )?;
    exchange(&ben, &ann, None)?;
    for store in [&ann, &ben] {
        let shown = section_ids(&Notes::new(store).sections(&note.id)?);
        assert_eq!(shown, vec![amend.id.clone(), own.id.clone()]);
    }
    Ok(())
}
