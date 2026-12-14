// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use super::*;
use crate::Result;
use crate::account_notes::AccountNotes;
use crate::checklists::Checklists;
use crate::logins::Logins;
use crate::notes::{Note, Notes};
use crate::person_notes::PersonNotes;
use crate::places::Places;
use crate::search::Search;
use crate::sessions::{SessionRule, Sessions};
use crate::shopping_lists::ShoppingLists;
use crate::tallies::Tallies;

fn read(query: &str) -> (Option<NoteKind>, String) {
    let filter = parse(query);
    (filter.kind, filter.words)
}

#[test]
fn a_filter_alone_keeps_its_kind_and_searches_no_text() {
    assert_eq!(read("kind:login"), (Some(NoteKind::Login), String::new()));
    assert_eq!(
        read("  kind:tally  "),
        (Some(NoteKind::Tally), String::new())
    );
}

#[test]
fn words_beside_it_are_what_is_searched_for() {
    let login = Some(NoteKind::Login);
    assert_eq!(read("kind:login bank"), (login, "bank".into()));
    assert_eq!(read("bank kind:login"), (login, "bank".into()));
    assert_eq!(
        read("my  bank kind:login card"),
        (login, "my  bank card".into())
    );
}

#[test]
fn every_kind_has_a_word_in_english_and_in_german() {
    for language in &LANGUAGES {
        for (kind, _) in language.words {
            assert_eq!(parse(&typed(kind, "en")).kind, Some(kind));
            assert_eq!(parse(&typed(kind, "de")).kind, Some(kind));
        }
    }
    assert_eq!(typed(NoteKind::Login, "de"), "art:zugang");
    assert_eq!(typed(NoteKind::ShoppingList, "en"), "kind:shoppinglist");
    assert_eq!(typed(NoteKind::Login, "fr"), "kind:login");
}

#[test]
fn english_is_understood_in_german_too_case_and_umlauts_folded() {
    assert_eq!(read("art:zugang"), (Some(NoteKind::Login), String::new()));
    assert_eq!(read("Kind:Login"), (Some(NoteKind::Login), String::new()));
    assert_eq!(
        read("ART:Einkaufsliste milch"),
        (Some(NoteKind::ShoppingList), "milch".into())
    );
    assert_eq!(read("art:login"), (Some(NoteKind::Login), String::new()));
}

#[test]
fn anything_else_is_text() {
    for query in [
        "kind:frog",
        "kind:",
        "kind: login",
        "kind login",
        "kindof:login",
        "xkind:login",
        "kind:login,",
        "#kind:login",
        "",
    ] {
        assert_eq!(read(query), (None, query.to_string()), "{query}");
    }
}

#[test]
fn the_first_filter_counts_a_later_one_is_text() {
    assert_eq!(
        read("kind:login kind:tally"),
        (Some(NoteKind::Login), "kind:tally".into())
    );
    assert_eq!(
        read("kind:frog kind:tally"),
        (Some(NoteKind::Tally), "kind:frog".into())
    );
}

#[test]
fn a_search_finds_the_notes_of_its_kind_alone_with_words_those_holding_them() -> Result<()> {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let capture = |text: &str| notes.capture(text, None, None).map(|n| n.id);
    let plain = capture("bank opening hours")?;
    let check = capture("Bank errands\nform")?;
    Checklists::new(&store).make(&check)?;
    let shop = capture("Shop\nMilk")?;
    ShoppingLists::new(&store).make(&shop)?;
    let gym = capture("Gym")?;
    Tallies::new(&store).add_field(&gym, "Reps", "reps", None, None)?;
    let login = capture("Bank")?;
    Logins::new(&store).make(&login)?;
    let mail = capture("Mail")?;
    Logins::new(&store).make(&mail)?;
    let anna = capture("Anna")?;
    PersonNotes::new(&store).make(&anna)?;
    let giro = capture("Giro")?;
    AccountNotes::new(&store).make(&giro, "EUR")?;
    let search = Search::new(&store);
    let ids = |found: Vec<Note>| found.into_iter().map(|n| n.id).collect::<Vec<_>>();
    assert_eq!(
        ids(search.notes("kind:login", None)?),
        [mail.clone(), login.clone()]
    );
    assert_eq!(
        ids(search.notes("kind:login bank", None)?),
        std::slice::from_ref(&login)
    );
    assert_eq!(
        ids(search.notes("art:zugang BANK", None)?),
        std::slice::from_ref(&login)
    );
    assert_eq!(
        ids(search.notes("kind:checklist", None)?),
        std::slice::from_ref(&check)
    );
    assert_eq!(
        ids(search.notes("kind:shoppinglist", None)?),
        std::slice::from_ref(&shop)
    );
    assert_eq!(
        ids(search.notes("kind:tally", None)?),
        std::slice::from_ref(&gym)
    );
    assert_eq!(
        ids(search.notes("kind:person", None)?),
        std::slice::from_ref(&anna)
    );
    assert_eq!(
        ids(search.notes("kind:account", None)?),
        std::slice::from_ref(&giro)
    );
    assert_eq!(
        ids(search.notes("kind:plainnote bank", None)?),
        std::slice::from_ref(&plain)
    );
    assert_eq!(
        ids(search.notes("bank", None)?),
        [login.clone(), check.clone(), plain.clone()]
    );
    // An unknown Kind is text.
    assert!(search.notes("kind:frog", None)?.is_empty());
    // Without the index alike.
    let scanning = Search::scanning(&store);
    for query in ["kind:login", "kind:login bank", "kind:tally"] {
        assert_eq!(
            ids(scanning.notes(query, None)?),
            ids(search.notes(query, None)?),
            "{query}"
        );
    }
    // Among a list given, in its order.
    let all = notes.all()?;
    let reversed: Vec<Note> = all.iter().rev().cloned().collect();
    assert_eq!(
        ids(search.among("kind:login", reversed)?),
        [login.clone(), mail.clone()]
    );
    assert_eq!(
        ids(search.among("kind:login bank", all.clone())?),
        std::slice::from_ref(&login)
    );
    // As the kind of a Note is read.
    for note in &all {
        assert_eq!(
            NoteKind::of_note(&store, note)?,
            NoteKind::of(&store, &note.id)?,
            "{}",
            note.text
        );
    }
    Ok(())
}

#[test]
fn a_session_is_its_kind_inside_an_area_too() -> Result<()> {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let home = Places::new(&store).add_area("Home")?;
    let run = notes.capture("Run", None, None)?.id;
    Tallies::new(&store).add_field(&run, "km", "km", None, None)?;
    let workout = notes.capture("Workout", None, None)?.id;
    Sessions::new(&store).make(&workout, std::slice::from_ref(&run), 1, SessionRule::Least)?;
    notes.file(&workout, &home.id)?;
    let search = Search::new(&store);
    let ids = |found: Vec<Note>| found.into_iter().map(|n| n.id).collect::<Vec<_>>();
    assert_eq!(
        ids(search.notes("kind:session", None)?),
        std::slice::from_ref(&workout)
    );
    assert_eq!(
        ids(search.notes("art:einheit", Some(&home.id))?),
        std::slice::from_ref(&workout)
    );
    assert!(search.notes("kind:tally", Some(&home.id))?.is_empty());
    Ok(())
}
