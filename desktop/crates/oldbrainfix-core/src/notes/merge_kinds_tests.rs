//! Merge by Kind, Lines merged and given back, each Section's own format
//! and Split to own Note (obf-1236), as the Dart core's
//! `merge_by_kind_test.dart` has them.

// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use chrono::NaiveDateTime;

use super::*;
use crate::checklists::tests::{exchange as sync_with, invite};
use crate::checklists::{Checklists, keys as line_keys};
use crate::shopping_lists::{Reappear, ShoppingLists};
use crate::signing::SigningKey;
use crate::store::tests::ticking;
use crate::text_boxes::BoxState;
use crate::{OwnProfile, Places, SessionRule, Sessions, Tallies};

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;
type Made<T> = std::result::Result<T, Box<dyn std::error::Error>>;

/// One clock for every Device of a test, so what was written later wins
/// everywhere.
static TICKS: std::sync::atomic::AtomicI64 = std::sync::atomic::AtomicI64::new(0);

fn device(seed: u8, name: &str) -> Made<Store> {
    let start = ticking()();
    let clock: crate::Clock = Box::new(move || {
        let n = TICKS.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
        start + Duration::seconds(n)
    });
    let store = Store::in_memory(clock, move || Ok(SigningKey::from_seed([seed; 32])))?;
    OwnProfile::new(&store).apply_defaults(name, None)?;
    Ok(store)
}

/// The wall clock an hour ahead of UTC.
fn wall(utc: DateTime<Utc>) -> NaiveDateTime {
    (utc + Duration::hours(1)).naive_utc()
}

fn checklist(store: &Store, text: &str, place: Option<&str>) -> Made<String> {
    let id = Notes::new(store).capture(text, place, None)?.id;
    Checklists::new(store).make(&id)?;
    Ok(id)
}

fn shopping(store: &Store, text: &str, place: Option<&str>) -> Made<String> {
    let id = Notes::new(store).capture(text, place, None)?.id;
    ShoppingLists::new(store).make(&id)?;
    Ok(id)
}

fn login(store: &Store, text: &str) -> Made<String> {
    let id = Notes::new(store).capture(text, None, None)?.id;
    Logins::new(store).make(&id)?;
    Ok(id)
}

fn tally(store: &Store, name: &str) -> Made<String> {
    let id = Notes::new(store).capture(name, None, None)?.id;
    Tallies::new(store).add_field(&id, "Reps", "", None, None)?;
    Ok(id)
}

/// The Lines of the Checklist of `note`, `  text` for one in a group.
fn lines(store: &Store, note: &str) -> Made<Vec<String>> {
    Ok(Checklists::new(store)
        .by_note(note)?
        .map(|l| l.lines)
        .unwrap_or_default()
        .iter()
        .map(|l| format!("{}{}", if l.in_group() { "  " } else { "" }, l.text))
        .collect())
}

/// The Lines of the Shopping List of `note`, ` (struck)` after one.
fn shopped(store: &Store, note: &str) -> Made<Vec<String>> {
    Ok(ShoppingLists::new(store)
        .by_note(note, &wall)?
        .map(|l| l.lines)
        .unwrap_or_default()
        .iter()
        .map(|l| format!("{}{}", l.text, if l.struck { " (struck)" } else { "" }))
        .collect())
}

#[test]
fn only_the_kinds_that_fit_merge_and_the_refused_write_nothing() -> TestResult {
    let ann = device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let plain = notes.capture("Plain", None, None)?.id;
    let code = notes
        .capture_as("fn main() {}", text_format::CODE, None, None)?
        .id;
    let list = checklist(&ann, "Packing\nSocks", None)?;
    let other = checklist(&ann, "Trip\nTent", None)?;
    let shop = shopping(&ann, "Groceries\nMilk", None)?;
    let shop2 = shopping(&ann, "Market\nEggs", None)?;
    let bank = login(&ann, "Bank\nuser: Ann\nhttps://www.bank.example/login")?;
    let same = login(&ann, "Bank again\nuser:  ann \nhttps://bank.EXAMPLE/")?;
    let stranger = login(&ann, "Bank\nuser: ben\nhttps://bank.example")?;
    let elsewhere = login(&ann, "Shop\nuser: ann\nhttps://shop.example")?;
    let reps = tally(&ann, "Push-ups")?;
    let sit = tally(&ann, "Sit-ups")?;
    let session = notes.capture("Sport", None, None)?.id;
    Sessions::new(&ann).make(
        &session,
        std::slice::from_ref(&reps),
        1,
        SessionRule::Rolling,
    )?;
    for (from, into, may) in [
        (&code, &plain, true),
        (&plain, &code, true),
        (&list, &other, true),
        (&shop, &shop2, true),
        (&bank, &same, true),
        (&same, &bank, true),
        // A Checklist and a Shopping List into each other (obf-1351).
        (&list, &shop, true),
        (&shop, &list, true),
        // A Plain Note gives a list its lines (obf-1350); not back.
        (&plain, &list, true),
        (&code, &shop, true),
        (&list, &plain, false),
        (&shop, &plain, false),
        (&bank, &stranger, false),
        (&bank, &elsewhere, false),
        (&bank, &plain, false),
        (&plain, &bank, false),
        (&reps, &sit, false),
        (&plain, &reps, false),
        (&reps, &plain, false),
        (&session, &plain, false),
        (&plain, &session, false),
    ] {
        assert_eq!(notes.may_merge_into(from, into)?, may, "{from} {into}");
        if may {
            continue;
        }
        let mark = ann.current_seq()?;
        assert!(matches!(notes.merge(from, into), Err(Error::Invalid(_))));
        assert!(matches!(
            notes.merge_all([from.as_str()], into),
            Err(Error::Invalid(_))
        ));
        assert!(ann.entries_after(mark)?.is_empty());
    }
    let merges: Vec<bool> = [&plain, &list, &shop, &bank, &reps, &session]
        .into_iter()
        .map(|id| notes.kind_merges(id))
        .chain([notes.kind_merges("note:none")])
        .collect::<Result<_>>()?;
    assert_eq!(merges, [true, true, true, true, false, false, false]);
    // Merged before, in a version that merged any Kinds: still a
    // Section, and undone.
    ann.append(&reps, keys::MERGED, Some(&plain), None)?;
    let sections: Vec<String> = notes.sections(&plain)?.into_iter().map(|s| s.id).collect();
    assert_eq!(sections, std::slice::from_ref(&reps));
    notes.undo_merge(&reps)?;
    assert!(!notes.by_id(&reps)?.is_some_and(|n| n.is_merged()));
    Ok(())
}

#[test]
fn a_username_or_an_address_alone_is_no_account() -> TestResult {
    let ann = device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let none = login(&ann, "Bank\nhttps://bank.example")?;
    let also = login(&ann, "Bank\nhttps://bank.example")?;
    let app = login(&ann, "Bank\nuser: ann\nandroidapp://com.bank")?;
    let app_too = login(&ann, "Bank\nuser: ann\nandroidapp://com.bank")?;
    assert!(!notes.may_merge_into(&none, &also)?);
    assert!(!notes.may_merge_into(&app, &app_too)?);
    Ok(())
}

#[test]
fn a_login_merged_into_its_account_keeps_its_password_to_itself() -> TestResult {
    let ann = device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let logins = Logins::new(&ann);
    let bank = login(&ann, "Bank\nuser: ann\nhttps://bank.example")?;
    let same = login(&ann, "Bank again\nuser: ann\nhttps://bank.example")?;
    logins.set_password(&bank, Some("kept"))?;
    logins.set_password(&same, Some("hunter2"))?;
    let password =
        |id: &str| -> Made<Option<String>> { Ok(logins.by_note(id)?.and_then(|l| l.password)) };
    notes.merge(&same, &bank)?;
    assert_eq!(password(&bank)?.as_deref(), Some("kept"));
    let sections = notes.sections(&bank)?;
    assert_eq!(sections.len(), 1);
    assert_eq!(sections[0].id, same);
    assert!(!sections[0].text.contains("hunter2"));
    notes.undo_merge(&same)?;
    assert_eq!(password(&same)?.as_deref(), Some("hunter2"));
    assert_eq!(password(&bank)?.as_deref(), Some("kept"));
    Ok(())
}

#[test]
fn a_checklist_gives_its_lines_groups_and_checks_along() -> TestResult {
    let ann = device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let into = checklist(&ann, "Packing\nSocks\nShirts\n  Blue", None)?;
    let from = checklist(&ann, "More\nTent\n  Pegs\n✓ Lamp", None)?;
    let moved = Checklists::new(&ann)
        .by_note(&from)?
        .ok_or("a Checklist")?
        .lines;
    let mark = ann.current_seq()?;
    notes.merge(&from, &into)?;
    let kind = ann.current(&into, line_keys::KIND)?;
    let making = crate::checklists::parse_list_kind(kind.as_deref())
        .map(|(_, m)| m.to_string())
        .ok_or("a making")?;
    let written: Vec<(String, String, Option<String>)> = ann
        .entries_after(mark)?
        .into_iter()
        .map(|e| (e.entity, e.field, e.value))
        .collect();
    let mut wanted = vec![(from.clone(), keys::MERGED.to_string(), Some(into.clone()))];
    for (l, key) in moved.iter().zip(["Y", "Z", "a"]) {
        for (field, value) in [
            (line_keys::NOTE, &into),
            (line_keys::MADE, &making),
            (line_keys::ORDER, &key.to_string()),
            (line_keys::FROM, &from),
        ] {
            wanted.push((l.id.clone(), field.to_string(), Some(value.clone())));
        }
    }
    assert_eq!(written, wanted);
    assert_eq!(
        lines(&ann, &into)?,
        ["Socks", "Shirts", "  Blue", "Tent", "  Pegs", "Lamp"]
    );
    assert_eq!(
        notes.by_id(&from)?.and_then(|n| n.merged_into),
        Some(into.clone())
    );
    Checklists::new(&ann).add(&from, "Added later", None, false)?;
    notes.undo_merge(&from)?;
    assert_eq!(lines(&ann, &into)?, ["Socks", "Shirts", "  Blue"]);
    // The Lines back are in their places again, before the one added to
    // the empty source after the Merge.
    assert_eq!(
        lines(&ann, &from)?,
        ["Tent", "  Pegs", "Lamp", "Added later"]
    );
    for l in &moved {
        assert_eq!(ann.current(&l.id, line_keys::FROM)?, None);
    }
    Ok(())
}

#[test]
fn a_shopping_list_gives_the_names_the_target_has_not() -> TestResult {
    let ann = device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let lists = ShoppingLists::new(&ann);
    let into = shopping(&ann, "Groceries\nMilk\nBread\nCheese", None)?;
    let from = shopping(&ann, "Market\nmilk \nEggs\nBREAD\ncheese", None)?;
    let target = lists.by_note(&into, &wall)?.ok_or("a list")?;
    let source = lists.by_note(&from, &wall)?.ok_or("a list")?;
    // A time set, as a new Line is Once (obf-1356).
    for line in [
        target.lines.first(),
        target.lines.get(2),
        source.lines.get(3),
    ] {
        let id = &line.ok_or("a Line")?.id;
        lists.set_reappear(id, Reappear::FALLBACK)?;
        lists.check(id, &wall)?;
    }
    notes.merge(&from, &into)?;
    // The open milk brings Milk back; the struck cheese leaves Cheese
    // struck.
    assert_eq!(
        shopped(&ann, &into)?,
        ["Milk", "Bread", "Eggs", "Cheese (struck)"]
    );
    notes.undo_merge(&from)?;
    assert_eq!(shopped(&ann, &into)?, ["Milk", "Bread", "Cheese (struck)"]);
    // The Line moved back is in its place again, before BREAD.
    assert_eq!(
        shopped(&ann, &from)?,
        ["milk", "Eggs", "BREAD", "cheese (struck)"]
    );
    Ok(())
}

#[test]
fn several_lists_merge_in_one_batch_and_one_merged_in_before_goes_back_with_its_own_undo()
-> TestResult {
    let ann = device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let into = checklist(&ann, "Packing\nSocks", None)?;
    let a = checklist(&ann, "A\nOne\nTwo", None)?;
    let b = checklist(&ann, "B\nThree", None)?;
    notes.merge_all([a.as_str(), b.as_str()], &into)?;
    assert_eq!(lines(&ann, &into)?, ["Socks", "One", "Two", "Three"]);
    notes.undo_merge_all([a.as_str(), b.as_str()])?;
    assert_eq!(lines(&ann, &into)?, ["Socks"]);
    assert_eq!(lines(&ann, &a)?, ["One", "Two"]);
    assert_eq!(lines(&ann, &b)?, ["Three"]);

    let c = checklist(&ann, "C\nSea", None)?;
    let b = checklist(&ann, "B\nBee", None)?;
    let a = checklist(&ann, "A\nAy", None)?;
    notes.merge(&a, &b)?;
    notes.merge(&b, &c)?;
    assert_eq!(lines(&ann, &c)?, ["Sea", "Bee", "Ay"]);
    notes.undo_merge(&b)?;
    assert_eq!(lines(&ann, &c)?, ["Sea"]);
    assert_eq!(lines(&ann, &b)?, ["Bee", "Ay"]);
    notes.undo_merge(&a)?;
    assert_eq!(lines(&ann, &b)?, ["Bee"]);
    assert_eq!(lines(&ann, &a)?, ["Ay"]);
    Ok(())
}

#[test]
fn a_list_does_not_take_lines_across_the_edge_of_a_shared_area() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let places = Places::new(&ann);
    let area = ann.share(&places.add_area("Office")?.id)?;
    invite(&ann, &ben, &area)?;
    let notes = Notes::new(&ann);
    let home = places.add_area("Home")?.id;
    let shared = checklist(&ann, "Office\nToner", Some(&area))?;
    let shared_too = checklist(&ann, "Desk\nPens", Some(&area))?;
    let own = checklist(&ann, "Home\nBulbs", Some(&home))?;
    let loose = checklist(&ann, "Loose\nTape", None)?;
    let own_too = shopping(&ann, "Shop\nMilk", Some(&home))?;
    let loose_too = shopping(&ann, "Loose\nEggs", None)?;
    for (from, into, may) in [
        (&shared, &own, false),
        (&own, &shared, false),
        (&loose, &shared, false),
        (&shared, &shared_too, true),
        (&own, &loose, true),
        (&loose_too, &own_too, true),
    ] {
        assert_eq!(notes.may_merge_into(from, into)?, may, "{from} {into}");
    }
    assert!(notes.merge(&shared, &own).is_err());
    assert_eq!(lines(&ann, &own)?, ["Bulbs"]);
    notes.merge(&shared, &shared_too)?;
    sync_with(&ben, &ann)?;
    assert_eq!(lines(&ben, &shared_too)?, ["Pens", "Toner"]);
    Ok(())
}

#[test]
fn a_section_is_put_in_its_own_format_and_language() -> TestResult {
    let ann = device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let note = notes.capture("Notes", None, None)?;
    let amend = notes.amend(&note.id, "let x = 1;")?;
    let other = notes.capture("fn main() {}", None, None)?;
    notes.merge(&other.id, &note.id)?;
    notes.set_format(&amend.id, text_format::CODE)?;
    notes.set_code_language(&amend.id, Some("source.rust"))?;
    notes.set_format(&other.id, text_format::MARKDOWN)?;
    let read = notes.sections(&note.id)?;
    let of = |id: &str| read.iter().find(|s| s.id == id).ok_or("a Section");
    assert_eq!(of(&amend.id)?.text_format, text_format::CODE);
    assert_eq!(of(&amend.id)?.code_language.as_deref(), Some("source.rust"));
    assert_eq!(of(&other.id)?.text_format, text_format::MARKDOWN);
    assert_eq!(of(&other.id)?.code_language, None);
    let own = notes.by_id(&note.id)?.ok_or("the Note")?;
    assert_eq!(
        (own.text_format.as_str(), own.code_language),
        (text_format::PLAIN, None)
    );
    let together = notes.sections_of(std::slice::from_ref(&note.id))?;
    assert_eq!(together.get(&note.id), Some(&read));
    // Formatted never goes back to plain; the same writes nothing.
    let mark = ann.current_seq()?;
    notes.set_format(&other.id, text_format::PLAIN)?;
    notes.set_code_language(&amend.id, Some("source.rust"))?;
    assert!(ann.entries_after(mark)?.is_empty());
    notes.set_code_language(&amend.id, Some(""))?;
    assert_eq!(
        notes
            .section_by_id(&amend.id)?
            .and_then(|s| s.code_language),
        None
    );
    Ok(())
}

#[test]
fn another_persons_section_is_not_theirs_to_format() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let area = ann.share(&Places::new(&ann).add_area("Office")?.id)?;
    invite(&ann, &ben, &area)?;
    let notes = Notes::new(&ann);
    let note = notes.capture("Toner", Some(&area), None)?;
    let amend = notes.amend(&note.id, "Order two")?;
    sync_with(&ben, &ann)?;
    let bens = Notes::new(&ben);
    assert!(!bens.may_edit_section(&amend.id)?);
    assert!(bens.set_format(&amend.id, text_format::CODE).is_err());
    assert!(
        bens.set_code_language(&amend.id, Some("source.rust"))
            .is_err()
    );
    Ok(())
}

#[test]
fn the_marked_lines_become_a_note_where_the_note_lies() -> TestResult {
    let ann = device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let home = Places::new(&ann).add_area("Home")?.id;
    let note = notes.capture(
        "Shopping\nMilk\nEggs\n\nCall Mum\n\nBread",
        Some(&home),
        None,
    )?;
    let start = note.text.find("Call").ok_or("Call")?;
    let made = notes.split_to_own_note(&note.id, start, start + 8)?;
    assert_eq!(made.text, "Call Mum");
    assert_eq!(made.place.as_deref(), Some(home.as_str()));
    assert_eq!(
        notes.by_id(&note.id)?.map(|n| n.text).as_deref(),
        Some("Shopping\nMilk\nEggs\n\nBread")
    );
    assert_eq!(ann.current(&made.id, keys::NUDGE)?, None);

    let lines = notes.capture("One\nTwo\nThree", None, None)?;
    let two = lines.text.find("Two").ok_or("Two")?;
    assert_eq!(
        notes.split_to_own_note(&lines.id, two, two + 4)?.text,
        "Two"
    );
    assert_eq!(
        notes.by_id(&lines.id)?.map(|n| n.text).as_deref(),
        Some("One\nThree")
    );
    let words = notes.capture("Buy milk and bread", None, None)?;
    let at = words.text.find(" and").ok_or("and")?;
    notes.split_to_own_note(&words.id, at, at + 4)?;
    assert_eq!(
        notes.by_id(&words.id)?.map(|n| n.text).as_deref(),
        Some("Buy milk bread")
    );
    Ok(())
}

#[test]
fn a_formatted_part_takes_its_boxes_as_they_show_with_new_ids() -> TestResult {
    let ann = device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let note = notes.capture_as(
        "Tasks\n\n- ☐ Paint\n- ☐ Fix 🧠 door\n\nDone",
        text_format::MARKDOWN,
        None,
        None,
    )?;
    let first = note.boxes.first().ok_or("a box")?.id.clone();
    let last = note.boxes.last().ok_or("a box")?.id.clone();
    crate::boxes::Boxes::new(&ann).tick(&note.id, &last, BoxState::Done)?;
    let text = notes.by_id(&note.id)?.ok_or("the Note")?.text;
    let start = text.find("- ").ok_or("an item")?;
    let end = text.find("\n\nDone").ok_or("Done")?;
    let made = notes.split_to_own_note(&note.id, start, end)?;
    assert_eq!(made.text_format, text_format::MARKDOWN);
    assert_eq!(made.shown_text(), "- ☐ Paint\n- ✅ Fix 🧠 door");
    assert_eq!(made.boxes.len(), 2);
    assert!(made.boxes.iter().all(|b| b.id != first && b.id != last));
    assert_eq!(
        notes.by_id(&note.id)?.map(|n| n.text).as_deref(),
        Some("Tasks\n\nDone")
    );
    Ok(())
}

#[test]
fn a_sections_part_goes_where_its_note_lies_in_its_format() -> TestResult {
    let ann = device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let home = Places::new(&ann).add_area("Home")?.id;
    let note = notes.capture("Project", Some(&home), None)?;
    let amend = notes.amend(&note.id, "fn a() {}\n\nfn b() {}")?;
    notes.set_format(&amend.id, text_format::CODE)?;
    notes.set_code_language(&amend.id, Some("source.rust"))?;
    let text = notes.section_by_id(&amend.id)?.ok_or("a Section")?.text;
    let made = notes.split_to_own_note(&amend.id, text.find("fn b").ok_or("b")?, text.len())?;
    assert_eq!(made.text, "fn b() {}");
    assert_eq!(made.text_format, text_format::CODE);
    assert_eq!(made.code_language.as_deref(), Some("source.rust"));
    assert_eq!(made.place.as_deref(), Some(home.as_str()));
    assert_eq!(
        notes.section_by_id(&amend.id)?.map(|s| s.text).as_deref(),
        Some("fn a() {}")
    );
    let merged = notes.capture("Merged in\nTail", None, None)?;
    notes.merge(&merged.id, &note.id)?;
    let split = notes.split_to_own_note(&merged.id, 0, 9)?;
    assert_eq!(split.text, "Merged in");
    assert_eq!(split.place.as_deref(), Some(home.as_str()));
    assert_eq!(
        notes.section_by_id(&merged.id)?.map(|s| s.text).as_deref(),
        Some("Tail")
    );
    Ok(())
}

#[test]
fn a_note_hidden_from_ai_hands_its_mark_on() -> TestResult {
    let ann = device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let note = notes.capture("Secret\nPin 1234", None, None)?;
    ann.set_hidden_from_ai(&note.id, true)?;
    let made = notes.split_to_own_note(&note.id, 7, note.text.len())?;
    assert!(ann.is_marked_hidden_from_ai(&made.id)?);
    let open = notes.capture("Open\nWords", None, None)?;
    let amend = notes.amend(&open.id, "Kept\nAside")?;
    ann.set_hidden_from_ai(&open.id, true)?;
    let from_section = notes.split_to_own_note(&amend.id, 5, 10)?;
    assert!(ann.is_marked_hidden_from_ai(&from_section.id)?);
    let plain = notes.capture("Plain\nWords", None, None)?;
    let split = notes.split_to_own_note(&plain.id, 6, 11)?;
    assert!(!ann.is_marked_hidden_from_ai(&split.id)?);
    Ok(())
}

#[test]
fn an_image_placed_in_the_part_stays_in_the_text() -> TestResult {
    let ann = device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let note = notes.capture_as("Garden", text_format::MARKDOWN, None, None)?;
    let hash = notes.add_photo(&note.id, &[0x89, 0x50, 0x4E, 0x47, 9])?;
    let image = format!("![Rose](photo:{hash})");
    notes.edit(
        &note.id,
        &format!("Garden\n\nRoses\n{image}\nWater them\n\nEnd"),
    )?;
    let text = notes.by_id(&note.id)?.ok_or("the Note")?.text;
    let made = notes.split_to_own_note(
        &note.id,
        text.find("Roses").ok_or("Roses")?,
        text.find("\n\nEnd").ok_or("End")?,
    )?;
    assert_eq!(made.text, "Roses\nWater them");
    assert!(made.photos.is_empty());
    assert_eq!(
        notes.by_id(&note.id)?.map(|n| n.text),
        Some(format!("Garden\n\n{image}\n\nEnd"))
    );
    Ok(())
}

#[test]
fn what_may_not_be_split_is_refused_and_writes_nothing() -> TestResult {
    let ann = device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let note = notes.capture("Just this", None, None)?;
    let list = checklist(&ann, "Packing\nSocks", None)?;
    let emoji = notes.capture("Brain 🧠 here", None, None)?;
    let trashed = notes.capture("Gone\nWords", None, None)?;
    notes.trash(&trashed.id)?;
    let mark = ann.current_seq()?;
    let inside = emoji.text.find('🧠').ok_or("the brain")? + 1;
    for (id, start, end) in [
        (note.id.as_str(), 0, note.text.len()),
        (&note.id, 2, 2),
        (&note.id, 4, 5),
        (&note.id, 0, 99),
        (&list, 0, 3),
        (&emoji.id, inside, inside + 3),
        (&trashed.id, 0, 4),
        ("note:none", 0, 1),
    ] {
        assert!(
            notes.split_to_own_note(id, start, end).is_err(),
            "{id} {start} {end}"
        );
    }
    assert!(ann.entries_after(mark)?.is_empty());
    Ok(())
}

// ------------------------------ A Plain Note into a list (obf-1350)

#[test]
fn each_line_of_a_plain_notes_text_becomes_a_line_and_undo_gives_the_text_back() -> TestResult {
    let ann = device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let into = checklist(&ann, "Packing\nSocks", None)?;
    let plain = notes.capture("Camping\n\n  Tent \n\nLamp", None, None)?.id;
    let before = ann.current(&plain, keys::TEXT)?;
    notes.merge(&plain, &into)?;
    assert_eq!(lines(&ann, &into)?, ["Socks", "Camping", "Tent", "Lamp"]);
    let sections = notes.sections(&into)?;
    assert_eq!(sections.len(), 1);
    let section = sections.first().ok_or("its Section")?;
    assert_eq!(section.id, plain);
    assert_eq!(section.text, "", "its Section does not repeat them");
    let made: Vec<String> = Checklists::new(&ann)
        .by_note(&into)?
        .ok_or("a list")?
        .lines
        .iter()
        .skip(1)
        .map(|l| l.id.clone())
        .collect();
    for id in &made {
        assert_eq!(
            ann.current(id, line_keys::FROM)?.as_deref(),
            Some(plain.as_str())
        );
    }
    Checklists::new(&ann).check(made.first().ok_or("a Line")?)?;
    notes.undo_merge(&plain)?;
    assert_eq!(lines(&ann, &into)?, ["Socks"]);
    assert_eq!(ann.current(&plain, keys::TEXT)?, before);
    assert!(notes.sections(&into)?.is_empty());
    Ok(())
}

#[test]
fn a_formatted_text_gives_its_lines_as_they_read() -> TestResult {
    let ann = device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let into = checklist(&ann, "Packing\nSocks", None)?;
    let plain = notes
        .capture_as("# Trip\n\n**Tent**", text_format::MARKDOWN, None, None)?
        .id;
    notes.merge(&plain, &into)?;
    assert_eq!(lines(&ann, &into)?, ["Socks", "Trip", "Tent"]);
    Ok(())
}

#[test]
fn into_a_shopping_list_a_name_it_has_is_not_added_twice_a_struck_one_comes_back() -> TestResult {
    let ann = device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let lists = ShoppingLists::new(&ann);
    let into = shopping(&ann, "Groceries\nMilk\nBread", None)?;
    let bread = lists
        .by_note(&into, &wall)?
        .ok_or("a list")?
        .lines
        .get(1)
        .ok_or("Bread")?
        .id
        .clone();
    lists.set_reappear(&bread, Reappear::FALLBACK)?;
    lists.check(&bread, &wall)?;
    lists.set_new_reappear(&into, Reappear::FALLBACK)?;
    let plain = notes.capture("Market\nmilk\nbread\nEggs", None, None)?.id;
    notes.merge(&plain, &into)?;
    assert_eq!(shopped(&ann, &into)?, ["Milk", "Bread", "Market", "Eggs"]);
    let eggs = lists
        .by_note(&into, &wall)?
        .ok_or("a list")?
        .lines
        .last()
        .ok_or("Eggs")?
        .reappear;
    assert_eq!(eggs, Reappear::FALLBACK);
    notes.undo_merge(&plain)?;
    assert_eq!(shopped(&ann, &into)?, ["Milk", "Bread"]);
    assert_eq!(
        notes.by_id(&plain)?.ok_or("the Note")?.text,
        "Market\nmilk\nbread\nEggs"
    );
    Ok(())
}

#[test]
fn a_plain_note_and_a_list_merge_in_one_batch_and_back() -> TestResult {
    let ann = device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let into = checklist(&ann, "Packing\nSocks", None)?;
    let list = checklist(&ann, "A\nOne", None)?;
    let plain = notes.capture("Two\nThree", None, None)?.id;
    notes.merge_all([&list, &plain], &into)?;
    assert_eq!(lines(&ann, &into)?, ["Socks", "One", "Two", "Three"]);
    notes.undo_merge_all([&list, &plain])?;
    assert_eq!(lines(&ann, &into)?, ["Socks"]);
    assert_eq!(lines(&ann, &list)?, ["One"]);
    assert_eq!(notes.by_id(&plain)?.ok_or("the Note")?.text, "Two\nThree");
    Ok(())
}

#[test]
fn text_typed_into_the_merged_section_stays_at_undo() -> TestResult {
    let ann = device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let into = checklist(&ann, "Packing\nSocks", None)?;
    let plain = notes.capture("Tent", None, None)?.id;
    notes.merge(&plain, &into)?;
    notes.edit_section(&plain, "Lamp too")?;
    notes.undo_merge(&plain)?;
    assert_eq!(lines(&ann, &into)?, ["Socks"]);
    assert_eq!(notes.by_id(&plain)?.ok_or("the Note")?.text, "Lamp too");
    Ok(())
}

// ------------- A Checklist and a Shopping List into each other (obf-1351)

use crate::shopping_lists::ReappearUnit;

/// The Lines of the Checklist of `note`, by id.
fn line_ids(store: &Store, note: &str) -> Made<Vec<String>> {
    Ok(Checklists::new(store)
        .by_note(note)?
        .ok_or("a list")?
        .lines
        .iter()
        .map(|l| l.id.clone())
        .collect())
}

#[test]
fn a_checklist_gives_a_shopping_list_flat_lines_and_undo_gives_them_back_as_they_were() -> TestResult
{
    let ann = device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let lists = ShoppingLists::new(&ann);
    let into = shopping(&ann, "Groceries\nMilk", None)?;
    let from = checklist(&ann, "Party\nSnacks\n  Chips\n  Nuts\nCups\nmilk", None)?;
    let ids = line_ids(&ann, &from)?;
    Checklists::new(&ann).check(ids.get(3).ok_or("Cups")?)?;
    notes.merge(&from, &into)?;
    // Once is what new Lines get: the ticked Cups stays behind; milk is a
    // name the list has.
    assert_eq!(shopped(&ann, &into)?, ["Milk", "Snacks", "Chips", "Nuts"]);
    for line in lists.by_note(&into, &wall)?.ok_or("a list")?.lines {
        assert_eq!(line.reappear, Reappear::Once, "{}", line.text);
        assert_eq!(ann.current(&line.id, line_keys::INDENT)?, None);
    }
    notes.undo_merge(&from)?;
    assert_eq!(shopped(&ann, &into)?, ["Milk"]);
    assert_eq!(
        lines(&ann, &from)?,
        ["Snacks", "  Chips", "  Nuts", "Cups", "milk"]
    );
    let chips = ids.get(1).ok_or("Chips")?;
    assert_eq!(
        ann.current(chips, crate::shopping_lists::keys::REAPPEAR)?,
        None
    );
    let back = Checklists::new(&ann).by_note(&from)?.ok_or("a list")?;
    assert!(back.lines.get(3).ok_or("Cups")?.checked);
    Ok(())
}

#[test]
fn a_ticked_line_comes_struck_where_the_list_gives_new_lines_a_time() -> TestResult {
    let ann = device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let lists = ShoppingLists::new(&ann);
    let into = shopping(&ann, "Groceries\nMilk", None)?;
    let week = Reappear::After(1, ReappearUnit::Week);
    lists.set_new_reappear(&into, week)?;
    let from = checklist(&ann, "Party\nCups", None)?;
    Checklists::new(&ann).check(line_ids(&ann, &from)?.first().ok_or("Cups")?)?;
    notes.merge(&from, &into)?;
    assert_eq!(shopped(&ann, &into)?, ["Milk", "Cups (struck)"]);
    let list = lists.by_note(&into, &wall)?.ok_or("a list")?;
    assert_eq!(list.lines.last().ok_or("Cups")?.reappear, week);
    Ok(())
}

#[test]
fn a_shopping_list_gives_a_checklist_its_lines_without_their_times_and_undo_gives_them_back()
-> TestResult {
    let ann = device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let lists = ShoppingLists::new(&ann);
    let into = checklist(&ann, "Packing\nSocks", None)?;
    let from = shopping(&ann, "Groceries\nMilk\nBread\nEggs", None)?;
    let shop = lists.by_note(&from, &wall)?.ok_or("a list")?.lines;
    let [milk, bread, eggs] = [0, 1, 2].map(|i| shop.get(i).map(|l| l.id.clone()));
    let (milk, bread, eggs) = (
        milk.ok_or("Milk")?,
        bread.ok_or("Bread")?,
        eggs.ok_or("Eggs")?,
    );
    let week = Reappear::After(1, ReappearUnit::Week);
    lists.set_reappear(&bread, week)?;
    lists.check(&bread, &wall)?;
    // Once: gone when checked.
    lists.check(&eggs, &wall)?;
    notes.merge(&from, &into)?;
    assert_eq!(lines(&ann, &into)?, ["Socks", "Milk", "Bread"]);
    let list = Checklists::new(&ann).by_note(&into)?.ok_or("a list")?;
    assert!(list.lines.last().ok_or("Bread")?.checked);
    let reappear = crate::shopping_lists::keys::REAPPEAR;
    assert_eq!(ann.current(&milk, reappear)?, None);
    assert_eq!(ann.current(&bread, reappear)?, None);
    notes.undo_merge(&from)?;
    assert_eq!(lines(&ann, &into)?, ["Socks"]);
    assert_eq!(ann.current(&bread, reappear)?, Some(week.code()));
    assert_eq!(ann.current(&milk, reappear)?, Some(Reappear::Once.code()));
    assert_eq!(
        ann.current(&eggs, line_keys::NOTE)?.as_deref(),
        Some(from.as_str())
    );
    Ok(())
}
