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

/// The names the queries read with, as `kind_filter_test.dart` has them.
fn names() -> FilterNames {
    fn set(names: &[&str]) -> HashSet<String> {
        names.iter().map(|n| n.to_string()).collect()
    }
    FilterNames {
        areas: HashMap::from([
            ("area:car".into(), set(&["car"])),
            ("area:work".into(), set(&["work"])),
            ("area:old".into(), set(&["old car"])),
            ("area:garden".into(), set(&["garten", "garden"])),
        ]),
        topics: HashMap::from([
            ("topic:people".into(), set(&["people"])),
            ("topic:strasse".into(), set(&["strasse"])),
        ]),
        area_of_topic: HashMap::from([
            ("topic:people".into(), "area:work".into()),
            ("topic:strasse".into(), "area:car".into()),
        ]),
        tags: set(&["life", "life/health", "garten"]),
    }
}

fn field_name(field: Field) -> &'static str {
    match field {
        Field::Kind => "kind",
        Field::Area => "area",
        Field::Topic => "topic",
        Field::Tag => "tag",
    }
}

/// Each filter as `+field:value,value` and the words.
fn read(query: &str) -> (Vec<String>, String) {
    let read = parse(query, &names());
    (
        read.filters
            .iter()
            .map(|f| {
                format!(
                    "{}{}:{}",
                    if f.include { '+' } else { '-' },
                    field_name(f.field),
                    f.values.join(",")
                )
            })
            .collect(),
        read.words,
    )
}

fn filters(found: &[&str], words: &str) -> (Vec<String>, String) {
    (
        found.iter().map(|f| f.to_string()).collect(),
        words.to_string(),
    )
}

#[test]
fn a_kind_filter_alone_keeps_its_kind_and_searches_no_text() {
    assert_eq!(read("+kind:login"), filters(&["+kind:login"], ""));
    assert_eq!(read("  -kind:tally  "), filters(&["-kind:tally"], ""));
    assert_eq!(
        parse("+kind:login,tally", &FilterNames::default()).filters[0].kinds,
        [NoteKind::Login, NoteKind::Tally]
    );
}

#[test]
fn words_beside_filters_are_what_is_searched_for() {
    assert_eq!(read("+kind:login bank"), filters(&["+kind:login"], "bank"));
    assert_eq!(read("bank +kind:login"), filters(&["+kind:login"], "bank"));
    assert_eq!(
        read("my  bank +kind:login card -area:Car x  y"),
        filters(&["+kind:login", "-area:Car"], "my  bank card x  y")
    );
}

#[test]
fn values_are_comma_separated_names_quoted() {
    assert_eq!(
        read("-area:Car,Work -topic:People"),
        filters(&["-area:Car,Work", "-topic:People"], "")
    );
    assert_eq!(
        read("+area:\"Old car\",Work milk"),
        filters(&["+area:Old car,Work"], "milk")
    );
    assert_eq!(read("+area:„Old car“"), filters(&["+area:Old car"], ""));
    assert_eq!(read("+area:“Old car”"), filters(&["+area:Old car"], ""));
    assert_eq!(read("+area:\"Car\""), filters(&["+area:Car"], ""));
}

#[test]
fn names_tags_and_kinds_are_matched_folded_in_any_language() {
    assert_eq!(read("+bereich:CAR"), filters(&["+area:CAR"], ""));
    assert_eq!(read("+thema:Straße"), filters(&["+topic:Straße"], ""));
    assert_eq!(read("+area:Garten"), filters(&["+area:Garten"], ""));
    assert_eq!(
        read("+tag:#Life/Health"),
        filters(&["+tag:#Life/Health"], "")
    );
    assert_eq!(read("-wort:life"), filters(&["-tag:life"], ""));
    assert_eq!(read("+Art:Zugang"), filters(&["+kind:Zugang"], ""));
    assert_eq!(read("+kind:zugang"), filters(&["+kind:zugang"], ""));
    assert_eq!(
        read("+ART:Einkaufsliste milch"),
        filters(&["+kind:Einkaufsliste"], "milch")
    );
}

#[test]
fn every_kind_has_a_word_in_english_and_in_german() {
    let none = FilterNames::default();
    for language in &LANGUAGES {
        for (kind, _) in language.kinds {
            assert_eq!(parse(&typed(kind, "en"), &none).filters[0].kinds, [kind]);
            assert_eq!(parse(&typed(kind, "de"), &none).filters[0].kinds, [kind]);
        }
    }
    assert_eq!(typed(NoteKind::Login, "de"), "+art:zugang");
    assert_eq!(typed(NoteKind::ShoppingList, "en"), "+kind:shoppinglist");
    assert_eq!(typed(NoteKind::Login, "fr"), "+kind:login");
}

#[test]
fn anything_else_is_text() {
    for query in [
        "kind:login",
        "area:Car",
        "+kind:frog",
        "+kind:login,frog",
        "+area:Boat",
        "+topic:Car",
        "+tag:nothing",
        "+tag:#",
        "+kind:",
        "+kind: login",
        "+kind:login,",
        "+kind:,login",
        "+area:\"Old car",
        "+area:\"\"",
        "+area:\"Old car\"x",
        "+colour:red",
        "+kind login",
        "+49 170 1234",
        "-5",
        "+",
        "- milk",
        "x+kind:login",
        "#+kind:login",
        "\"Old car\"",
        "",
    ] {
        assert_eq!(read(query), filters(&[], query), "{query}");
    }
}

#[test]
fn an_unclosed_quote_leaves_its_words_as_text() {
    assert_eq!(
        read("+area:\"Old car +kind:login"),
        filters(&["+kind:login"], "+area:\"Old car")
    );
}

#[test]
fn the_first_filter_of_a_field_and_sign_counts_a_later_one_is_text() {
    assert_eq!(
        read("+kind:login +kind:tally"),
        filters(&["+kind:login"], "+kind:tally")
    );
    assert_eq!(
        read("+kind:login +art:konto"),
        filters(&["+kind:login"], "+art:konto")
    );
    assert_eq!(
        read("+kind:frog +kind:tally"),
        filters(&["+kind:tally"], "+kind:frog")
    );
    assert_eq!(
        read("+kind:login -kind:tally"),
        filters(&["+kind:login", "-kind:tally"], "")
    );
}

#[test]
fn a_query_may_hold_a_filter_only_with_a_sign_and_a_colon() {
    assert!(may_filter("+kind:login"));
    assert!(may_filter("bank -area:x"));
    assert!(!may_filter("kind:login"));
    assert!(!may_filter("+49 170"));
    assert!(!may_filter("x+kind:login"));
}

fn ids(found: Vec<Note>) -> Vec<String> {
    found.into_iter().map(|n| n.id).collect()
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
    let found = |query: &str| search.notes(query, None).map(ids);
    assert_eq!(found("+kind:login")?, [mail.clone(), login.clone()]);
    assert_eq!(found("+kind:login bank")?, std::slice::from_ref(&login));
    assert_eq!(found("+art:zugang BANK")?, std::slice::from_ref(&login));
    assert_eq!(found("+kind:checklist")?, std::slice::from_ref(&check));
    assert_eq!(found("+kind:shoppinglist")?, std::slice::from_ref(&shop));
    assert_eq!(found("+kind:tally")?, std::slice::from_ref(&gym));
    assert_eq!(found("+kind:person")?, std::slice::from_ref(&anna));
    assert_eq!(found("+kind:account")?, std::slice::from_ref(&giro));
    assert_eq!(found("+kind:plainnote bank")?, std::slice::from_ref(&plain));
    assert_eq!(
        found("+kind:login,checklist bank")?,
        [login.clone(), check.clone()]
    );
    assert_eq!(found("-kind:login bank")?, [check.clone(), plain.clone()]);
    assert_eq!(
        found("-kind:login,checklist bank")?,
        std::slice::from_ref(&plain)
    );
    assert_eq!(
        found("bank")?,
        [login.clone(), check.clone(), plain.clone()]
    );
    // Without a sign, or of an unknown Kind, it is text.
    assert!(found("kind:login")?.is_empty());
    assert!(found("+kind:frog")?.is_empty());
    // Without the index alike.
    let scanning = Search::scanning(&store);
    for query in [
        "+kind:login",
        "+kind:login bank",
        "+kind:tally",
        "-kind:login bank",
    ] {
        assert_eq!(ids(scanning.notes(query, None)?), found(query)?, "{query}");
    }
    // Among a list given, in its order.
    let all = notes.all()?;
    let reversed: Vec<Note> = all.iter().rev().cloned().collect();
    assert_eq!(
        ids(search.among("+kind:login", reversed)?),
        [login.clone(), mail.clone()]
    );
    assert_eq!(
        ids(search.among("+kind:login bank", all.clone())?),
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
    assert_eq!(
        ids(search.notes("+kind:session", None)?),
        std::slice::from_ref(&workout)
    );
    assert_eq!(
        ids(search.notes("+art:einheit", Some(&home.id))?),
        std::slice::from_ref(&workout)
    );
    assert!(search.notes("+kind:tally", Some(&home.id))?.is_empty());
    Ok(())
}

#[test]
fn a_search_keeps_or_leaves_out_the_notes_of_areas_and_topics_by_name() -> Result<()> {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let places = Places::new(&store);
    let car = places.add_area("Car")?;
    let work = places.add_area("Work")?;
    let old = places.add_area("Old car")?;
    let people = places.add_topic(&work.id, "People")?;
    let service = places.add_topic(&car.id, "Service")?;
    let other_people = places.add_topic(&old.id, "people")?;
    let filed = |text: &str, place: &str| -> Result<String> {
        let id = notes.capture(text, None, None)?.id;
        notes.file(&id, place)?;
        Ok(id)
    };
    let tyres = filed("tyres", &service.id)?;
    let boss = filed("boss", &people.id)?;
    let report = filed("report", &work.id)?;
    let rust = filed("rust", &other_people.id)?;
    let loose = notes.capture("loose", None, None)?.id;
    let search = Search::new(&store);
    let found = |query: &str| search.notes(query, None).map(ids);
    assert_eq!(found("+area:Car")?, std::slice::from_ref(&tyres));
    assert_eq!(
        found("+area:car,WORK")?,
        [report.clone(), boss.clone(), tyres.clone()]
    );
    assert_eq!(found("+area:\"Old car\"")?, std::slice::from_ref(&rust));
    assert_eq!(found("-area:Car,Work")?, [loose.clone(), rust.clone()]);
    // A Topic in any Area.
    assert_eq!(found("+topic:People")?, [rust.clone(), boss.clone()]);
    assert_eq!(
        found("-area:Car,Work -topic:People")?,
        std::slice::from_ref(&loose)
    );
    assert_eq!(
        found("+area:Work -topic:people")?,
        std::slice::from_ref(&report)
    );
    // A name that names nothing is text.
    assert!(found("+area:Boat")?.is_empty());
    assert_eq!(search.words("+area:Boat tyres")?, "+area:Boat tyres");
    assert_eq!(search.words("tyres +area:Car")?, "tyres");
    // The names the app shows count beside the stored ones.
    let shown = Search::new(&store).showing(HashMap::from([(car.id.clone(), "Auto".into())]));
    assert_eq!(
        ids(shown.notes("+bereich:auto", None)?),
        std::slice::from_ref(&tyres)
    );
    assert_eq!(
        ids(shown.notes("+area:Car", None)?),
        std::slice::from_ref(&tyres)
    );
    Ok(())
}

#[test]
fn a_search_keeps_or_leaves_out_the_notes_with_a_tag_or_one_below_it() -> Result<()> {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let capture = |text: &str| notes.capture(text, None, None).map(|n| n.id);
    let back = capture("ouch #Life/Health/Back")?;
    let life = capture("#life")?;
    let garden = capture("beans #garten")?;
    let amended = capture("plain")?;
    notes.amend(&amended, "later #life/work")?;
    let none = capture("nothing")?;
    let search = Search::new(&store);
    let found = |query: &str| search.notes(query, None).map(ids);
    assert_eq!(
        found("+tag:life")?,
        [amended.clone(), life.clone(), back.clone()]
    );
    assert_eq!(found("+tag:#life/health")?, std::slice::from_ref(&back));
    assert_eq!(found("+wort:Garten")?, std::slice::from_ref(&garden));
    assert_eq!(found("-tag:life")?, [none.clone(), garden.clone()]);
    assert_eq!(
        found("+tag:life,garten -tag:life/work")?,
        [garden.clone(), life.clone(), back.clone()]
    );
    // A tag nobody writes is text.
    assert!(found("+tag:frog")?.is_empty());
    Ok(())
}

// ------------------------------------------------- Completion (obf-1361)

/// The choices the completions are read with, as `kind_filter_test.dart`
/// has them.
fn choices() -> FilterChoices {
    let topic = |name: &str, area: &str| (name.to_string(), area.to_string());
    FilterChoices {
        areas: vec!["Car".into(), "Old car".into(), "Work".into()],
        topics: vec![
            topic("People", "Old car"),
            topic("People", "Work"),
            topic("Service", "Car"),
        ],
        tags: vec!["life".into(), "life/health".into(), "garten".into()],
    }
}

fn completed(text: &str, cursor: Option<usize>, language: &str) -> Option<FilterCompletion> {
    complete(text, cursor.unwrap_or(text.len()), language, &choices())
}

fn shown(text: &str, language: &str) -> Option<Vec<String>> {
    completed(text, None, language).map(|c| c.candidates.into_iter().map(|c| c.shown).collect())
}

fn insertions(text: &str) -> Option<Vec<String>> {
    completed(text, None, "en").map(|c| c.candidates.into_iter().map(|c| c.insertion).collect())
}

fn strings(list: &[&str]) -> Option<Vec<String>> {
    Some(list.iter().map(|s| s.to_string()).collect())
}

#[test]
fn a_sign_offers_the_filter_words_in_the_apps_language() {
    assert_eq!(
        shown("+", "en"),
        strings(&["+kind:", "+area:", "+topic:", "+tag:"])
    );
    assert_eq!(shown("+t", "en"), strings(&["+topic:", "+tag:"]));
    assert_eq!(shown("milk -a", "en"), strings(&["-area:"]));
    assert_eq!(completed("milk -a", None, "en").map(|c| c.start), Some(5));
    let steps: Vec<(CompletionStep, Field, bool)> = completed("+", None, "en")
        .map(|c| c.candidates)
        .unwrap_or_default()
        .into_iter()
        .map(|c| (c.step, c.field, c.include))
        .collect();
    assert_eq!(
        steps,
        [Field::Kind, Field::Area, Field::Topic, Field::Tag].map(|field| (
            CompletionStep::Filter,
            field,
            true
        ))
    );
    assert_eq!(
        shown("+", "de"),
        strings(&["+art:", "+bereich:", "+thema:", "+wort:"])
    );
    // English where the app's language has none that fits.
    assert_eq!(shown("+ta", "de"), strings(&["+tag:"]));
}

#[test]
fn after_the_colon_and_each_comma_the_values_that_fit() {
    assert_eq!(shown("+area:", "en"), strings(&["Car", "Old car", "Work"]));
    assert_eq!(
        insertions("+area:"),
        strings(&["+area:Car", "+area:\"Old car\"", "+area:Work"])
    );
    assert_eq!(shown("+area:c", "en"), strings(&["Car"]));
    assert_eq!(
        insertions("+area:Car,"),
        strings(&["+area:Car,\"Old car\"", "+area:Car,Work"])
    );
    assert_eq!(insertions("+area:\"Old"), strings(&["+area:\"Old car\""]));
    assert_eq!(insertions("+area:\"old c"), strings(&["+area:\"Old car\""]));
    assert_eq!(
        insertions("+area:\"Old car\","),
        strings(&["+area:\"Old car\",Car", "+area:\"Old car\",Work"])
    );
    // The name typed in full is offered no more.
    assert_eq!(completed("+area:car", None, "en"), None);
}

#[test]
fn a_topic_shows_its_areas_a_tag_its_hash() {
    let people = completed("+topic:p", None, "en")
        .map(|c| c.candidates)
        .unwrap_or_default();
    assert_eq!(people.len(), 1);
    assert_eq!(
        people
            .first()
            .map(|c| (c.shown.as_str(), c.areas.as_deref())),
        Some(("People", Some("Old car, Work")))
    );
    assert_eq!(shown("+tag:#li", "en"), strings(&["#life", "#life/health"]));
    assert_eq!(
        insertions("-wort:li"),
        strings(&["-wort:life", "-wort:life/health"])
    );
}

#[test]
fn the_kinds_in_their_order_those_taken_left_out() {
    assert_eq!(
        shown("+kind:", "en"),
        strings(&[
            "plainnote",
            "checklist",
            "shoppinglist",
            "tally",
            "session",
            "login",
            "person",
            "account",
        ])
    );
    assert_eq!(
        shown("+kind:login,s", "en"),
        strings(&["shoppinglist", "session"])
    );
    let zugang = completed("+art:z", None, "de")
        .map(|c| c.candidates)
        .unwrap_or_default();
    assert_eq!(
        zugang
            .iter()
            .map(|c| (c.shown.as_str(), c.kind))
            .collect::<Vec<_>>(),
        [("zugang", Some(NoteKind::Login))]
    );
    assert_eq!(shown("+art:log", "de"), strings(&["login"]));
}

#[test]
fn nothing_where_the_cursor_ends_no_filter() {
    for (text, cursor) in [
        ("+49", None),
        ("kind:", None),
        ("+colour:", None),
        ("+area:Car ", None),
        ("+area:\"Old car\"", None),
        ("+area:\"Old car\"x,", None),
        ("+area:Ca", Some(7)),
        ("", None),
    ] {
        assert_eq!(completed(text, cursor, "en"), None, "{text}");
    }
    assert_eq!(
        completed("+area:Ca rest", Some(8), "en").map(|c| c
            .candidates
            .into_iter()
            .map(|c| c.shown)
            .collect::<Vec<_>>()),
        strings(&["Car"])
    );
}

#[test]
fn a_row_taken_replaces_the_filter_typed_the_cursor_after_it() {
    let text = "milk +ar more";
    let completion = completed(text, Some(8), "en");
    let taken = completion
        .as_ref()
        .and_then(|c| c.candidates.first().map(|row| c.take(text, row)));
    assert_eq!(taken, Some(("milk +area: more".to_string(), 11)));
}

#[test]
fn the_choices_are_those_its_reader_may_see_by_the_names_shown() -> Result<()> {
    let store = crate::store::tests::store();
    let places = Places::new(&store);
    let notes = Notes::new(&store);
    let car = places.add_area("Car")?;
    let vault = places.add_area("Vault")?;
    let work = places.add_area("work")?;
    places.add_topic(&work.id, "People")?;
    places.add_topic(&car.id, "Service")?;
    places.add_topic(&vault.id, "Secrets")?;
    notes.capture("#open", Some(&car.id), None)?;
    notes.capture("#hidden", Some(&vault.id), None)?;
    let choices = FilterChoices::of(
        &store,
        &HashMap::from([(car.id.clone(), "Auto".to_string())]),
        &HashSet::from([vault.id.clone()]),
    )?;
    assert_eq!(choices.areas, ["Auto", "work"]);
    assert_eq!(
        choices.topics,
        [
            ("People".to_string(), "work".to_string()),
            ("Service".to_string(), "Auto".to_string())
        ]
    );
    assert_eq!(choices.tags, ["open"]);
    Ok(())
}
