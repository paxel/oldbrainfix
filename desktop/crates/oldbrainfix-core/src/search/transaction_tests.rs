//! A Transaction's payee, text, reference and the values of its bank
//! details finding its Account (obf-1362, ADR 0090), the search inside an
//! Account, and what the AI's searches read of them: the Dart core's
//! `transaction_search_test.dart`.

// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use serde_json::{Value, json};

use super::*;
use crate::account_categories::{AccountCategories, ShownWords, keys as category_keys};
use crate::account_notes::AccountNotes;
use crate::account_statements::{AccountStatements, StatementKind, StatementRow, StatementRows};
use crate::ai_tools::{ToolContent, ToolOutput};
use crate::schedule::Day;

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;
type Made<T> = std::result::Result<T, Box<dyn std::error::Error>>;

/// What every comparison of the index with reading every Note searches
/// for, as the Dart core's test does: a payee, a text, a reference, a
/// detail's value and its name, short and folded queries, and one no
/// Transaction holds.
const QUERIES: &[&str] = &[
    "müller",
    "MULLER",
    "brötchen",
    "bread-7",
    "mandate-0815",
    "0815",
    "mandatsreferenz",
    "iban",
    "DE89",
    "kiosk",
    "zeitung",
    "e",
    "ex",
    "nothing at all",
];

/// An Account "Giro" with an imported Transaction of a reference and
/// bank details and one typed by hand.
struct Giro {
    store: Store,
    giro: String,
    bakery: String,
    kiosk: String,
}

fn giro() -> Made<Giro> {
    let store = crate::store::tests::store();
    let giro = Notes::new(&store).capture("Giro", None, None)?.id;
    let accounts = AccountNotes::new(&store);
    accounts.make(&giro, "EUR")?;
    let rows = StatementRows {
        kind: StatementKind::Csv,
        rows: vec![StatementRow {
            date: Day::new(2026, 3, 2),
            amount: -4250,
            payee: Some("Bäckerei Müller".into()),
            text: Some("Brötchen".into()),
            reference: Some("E2E-BREAD-7".into()),
            details: vec![
                ("IBAN".into(), "DE89370400440532013000".into()),
                ("Mandatsreferenz".into(), "MANDATE-0815".into()),
            ],
        }],
        refused: 0,
        pending: 0,
        other_currency: None,
        columns: None,
    };
    let bakery = AccountStatements::new(&store)
        .import_rows(&giro, &rows)?
        .added
        .into_iter()
        .next()
        .ok_or("bakery")?;
    let kiosk = accounts
        .add(
            &giro,
            Day::new(2026, 3, 3),
            -200,
            Some("Kiosk"),
            None,
            Some("Zeitung"),
        )?
        .id;
    Ok(Giro {
        store,
        giro,
        bakery,
        kiosk,
    })
}

fn found(search: &Search<'_>, query: &str) -> Made<Vec<String>> {
    Ok(search
        .notes(query, None)?
        .into_iter()
        .map(|n| n.id)
        .collect())
}

/// Every query found with the index as without it, the bank details read
/// or not.
fn same(store: &Store, reason: &str) -> TestResult {
    for details in [true, false] {
        for query in QUERIES {
            assert_eq!(
                found(&Search::new(store).reading_bank_details(details), query)?,
                found(
                    &Search::scanning(store).reading_bank_details(details),
                    query
                )?,
                "{reason}: {query:?}, details {details}"
            );
        }
    }
    Ok(())
}

#[test]
fn a_payee_a_text_a_reference_and_a_detail_value_find_the_account_a_detail_name_does_not()
-> TestResult {
    let g = giro()?;
    for search in [Search::new(&g.store), Search::scanning(&g.store)] {
        assert_eq!(found(&search, "MULLER")?, [g.giro.as_str()]);
        assert_eq!(found(&search, "brotchen")?, [g.giro.as_str()]);
        assert_eq!(found(&search, "bread-7")?, [g.giro.as_str()]);
        assert_eq!(found(&search, "mandate-0815")?, [g.giro.as_str()]);
        assert_eq!(found(&search, "DE8937")?, [g.giro.as_str()]);
        assert!(found(&search, "mandatsreferenz")?.is_empty());
        assert!(found(&search, "iban")?.is_empty());
    }
    same(&g.store, "imported")
}

#[test]
fn a_removed_transaction_is_not_read_a_restored_one_again() -> TestResult {
    let g = giro()?;
    let accounts = AccountNotes::new(&g.store);
    accounts.trash_transaction(&g.kiosk)?;
    for search in [Search::new(&g.store), Search::scanning(&g.store)] {
        assert!(found(&search, "kiosk")?.is_empty());
        assert_eq!(found(&search, "müller")?, [g.giro.as_str()]);
    }
    same(&g.store, "removed")?;
    accounts.restore_transaction(&g.kiosk)?;
    assert_eq!(found(&Search::new(&g.store), "kiosk")?, [g.giro.as_str()]);
    same(&g.store, "restored")
}

#[test]
fn an_account_not_mine_is_found_too() -> TestResult {
    let g = giro()?;
    let accounts = AccountNotes::new(&g.store);
    let held = Notes::new(&g.store).capture("Anna savings", None, None)?.id;
    accounts.make(&held, "EUR")?;
    accounts.set_mine(&held, false)?;
    accounts.add(&held, Day::new(2026, 3, 4), 900, Some("Oma"), None, None)?;
    for search in [Search::new(&g.store), Search::scanning(&g.store)] {
        assert_eq!(found(&search, "oma")?, [held.as_str()]);
    }
    same(&g.store, "not Mine")
}

#[test]
fn without_the_bank_details_payee_and_text_still_find_it_the_reference_not() -> TestResult {
    let g = giro()?;
    for search in [
        Search::new(&g.store).reading_bank_details(false),
        Search::scanning(&g.store).reading_bank_details(false),
    ] {
        assert!(found(&search, "mandate-0815")?.is_empty());
        assert!(found(&search, "DE8937")?.is_empty());
        assert_eq!(found(&search, "müller")?, [g.giro.as_str()]);
        assert_eq!(found(&search, "zeitung")?, [g.giro.as_str()]);
        assert!(found(&search, "bread-7")?.is_empty());
    }
    Ok(())
}

#[test]
fn a_transaction_added_edited_and_removed_after_the_index_was_built_is_found_as_it_is_now()
-> TestResult {
    let g = giro()?;
    let accounts = AccountNotes::new(&g.store);
    same(&g.store, "built")?;
    assert!(found(&Search::new(&g.store), "kranz")?.is_empty());
    let cafe = accounts.add(
        &g.giro,
        Day::new(2026, 3, 5),
        -250,
        Some("Café Kranz"),
        None,
        None,
    )?;
    assert_eq!(found(&Search::new(&g.store), "kranz")?, [g.giro.as_str()]);
    same(&g.store, "added")?;
    accounts.edit_transaction(
        &cafe.id,
        Day::new(2026, 3, 5),
        -250,
        Some("Bistro"),
        None,
        Some("Lunch"),
    )?;
    assert!(found(&Search::new(&g.store), "kranz")?.is_empty());
    assert_eq!(found(&Search::new(&g.store), "lunch")?, [g.giro.as_str()]);
    same(&g.store, "edited")?;
    accounts.trash_transaction(&cafe.id)?;
    assert!(found(&Search::new(&g.store), "bistro")?.is_empty());
    same(&g.store, "removed")
}

#[test]
fn an_index_of_the_version_before_is_built_anew() -> TestResult {
    let g = giro()?;
    assert_eq!(crate::search_index::VERSION, 7);
    same(&g.store, "built")?;
    // An index as version 6 left it: no row of a Transaction's payee,
    // reference or details, its text read as a Note's.
    g.store.with_connection(|db| {
        Ok(db.execute_batch(
            "DELETE FROM search_texts WHERE entity LIKE 'transaction:%';
             UPDATE search_state SET value = 6 WHERE key = 'version'",
        )?)
    })?;
    assert_eq!(
        found(&Search::new(&g.store), "mandate-0815")?,
        [g.giro.as_str()]
    );
    let version = g.store.with_connection(|db| {
        Ok(db.query_row(
            "SELECT value FROM search_state WHERE key = 'version'",
            [],
            |r| r.get::<_, i64>(0),
        )?)
    })?;
    assert_eq!(version, 7);
    same(&g.store, "built anew")
}

#[test]
fn a_transactions_text_that_reads_as_a_formatted_one_is_held_as_it_is() -> TestResult {
    let g = giro()?;
    AccountNotes::new(&g.store).add(
        &g.giro,
        Day::new(2026, 3, 6),
        -100,
        None,
        None,
        Some(r#"{"format":"markdown","text":"**Tip**"}"#),
    )?;
    for search in [Search::new(&g.store), Search::scanning(&g.store)] {
        assert_eq!(found(&search, "\"format\"")?, [g.giro.as_str()]);
    }
    Ok(())
}

/// The ids of the Transactions of "Giro" `query` finds.
fn matching(g: &Giro, query: &str, shown: &ShownWords, bank_details: bool) -> Made<Vec<String>> {
    Ok(AccountNotes::new(&g.store)
        .transactions_matching(&g.giro, query, shown, bank_details)?
        .into_iter()
        .map(|t| t.id)
        .collect())
}

#[test]
fn transactions_matching_takes_every_word_each_in_any_of_the_texts() -> TestResult {
    let g = giro()?;
    let english = ShownWords::new();
    let m = |query: &str| matching(&g, query, &english, true);
    assert_eq!(m("müller 0815")?, [g.bakery.as_str()]);
    assert_eq!(m("BROTCHEN  bread-7")?, [g.bakery.as_str()]);
    assert!(m("müller zeitung")?.is_empty());
    assert_eq!(m("kiosk")?, [g.kiosk.as_str()]);
    assert!(m("mandatsreferenz")?.is_empty());
    Ok(())
}

#[test]
fn transactions_matching_reads_the_bank_details_only_while_asked() -> TestResult {
    let g = giro()?;
    let english = ShownWords::new();
    assert!(matching(&g, "0815", &english, false)?.is_empty());
    assert!(matching(&g, "bread-7", &english, false)?.is_empty());
    assert_eq!(
        matching(&g, "bread-7", &english, true)?,
        [g.bakery.as_str()]
    );
    Ok(())
}

#[test]
fn transactions_matching_finds_the_category_by_the_name_shown() -> TestResult {
    let g = giro()?;
    let accounts = AccountNotes::new(&g.store);
    let food = accounts
        .add(
            &g.giro,
            Day::new(2026, 3, 1),
            -999,
            None,
            Some(category_keys::FOOD),
            None,
        )?
        .id;
    let pets = accounts
        .add(
            &g.giro,
            Day::new(2026, 3, 1),
            -1500,
            None,
            Some("Pets"),
            None,
        )?
        .id;
    let english = ShownWords::new();
    assert_eq!(matching(&g, "food", &english, true)?, [food.as_str()]);
    assert_eq!(matching(&g, "pets", &english, true)?, [pets.as_str()]);
    let german = ShownWords::from([(category_keys::FOOD.to_string(), "Lebensmittel".to_string())]);
    assert_eq!(
        matching(&g, "lebensmittel", &german, true)?,
        [food.as_str()]
    );
    assert!(matching(&g, "food", &german, true)?.is_empty());
    AccountCategories::new(&g.store).rename_category(category_keys::FOOD, "Eat", &english)?;
    assert_eq!(matching(&g, "eat", &english, true)?, [food.as_str()]);
    Ok(())
}

#[test]
fn transactions_matching_finds_the_amount_with_either_decimal_sign() -> TestResult {
    let g = giro()?;
    let english = ShownWords::new();
    let m = |query: &str| matching(&g, query, &english, true);
    assert_eq!(m("42,50")?, [g.bakery.as_str()]);
    assert_eq!(m("42.50")?, [g.bakery.as_str()]);
    assert_eq!(m("-42.5")?, [g.bakery.as_str()]);
    assert_eq!(m("2.00")?, [g.kiosk.as_str()]);
    assert!(m("42;50")?.is_empty());
    Ok(())
}

#[test]
fn transactions_matching_gives_all_for_a_blank_query_and_none_for_an_accent_alone() -> TestResult {
    let g = giro()?;
    let english = ShownWords::new();
    let m = |query: &str| matching(&g, query, &english, true);
    let all: Vec<String> = AccountNotes::new(&g.store)
        .transactions(&g.giro)?
        .into_iter()
        .map(|t| t.id)
        .collect();
    assert_eq!(all, [g.kiosk.as_str(), g.bakery.as_str()]);
    assert_eq!(m("")?, all);
    assert_eq!(m(" \t ")?, all);
    assert!(m("\u{0301}")?.is_empty());
    assert_eq!(m("e")?, all);
    Ok(())
}

fn wall(at: chrono::DateTime<chrono::Utc>) -> chrono::NaiveDateTime {
    at.naive_utc()
}

/// The text of `out`.
fn text(out: &ToolOutput) -> String {
    out.content
        .iter()
        .filter_map(|c| match c {
            ToolContent::Text(t) => Some(t.as_str()),
            ToolContent::Jpeg(_) => None,
        })
        .collect()
}

/// What Ask's read tool `name` handed back for `args`, read as JSON.
fn tool(store: &Store, name: &str, args: &Value) -> Made<Value> {
    let out = store.read_tool(name, args, &wall);
    assert!(!out.is_error, "{out:?}");
    Ok(serde_json::from_str(&text(&out))?)
}

fn find_notes(store: &Store, word: &str) -> Made<Value> {
    Ok(tool(store, "find_notes", &json!({"words": [word]}))?["found"].clone())
}

fn transactions_found(g: &Giro, search: &str) -> Made<Value> {
    let args = json!({"note": g.giro, "search": search});
    Ok(tool(&g.store, "read_transactions", &args)?["found"].clone())
}

/// How many Notes the AI port's `list_notes` lists for `search`.
fn listed(store: &Store, search: &str) -> Made<usize> {
    let out = store.ai_tool("", "list_notes", &json!({"search": search}), &wall)?;
    assert!(!out.is_error, "{out:?}");
    let read: Value = serde_json::from_str(&text(&out))?;
    Ok(read.as_array().map_or(0, Vec::len))
}

#[test]
fn find_notes_and_list_notes_read_the_bank_details_only_while_the_ai_may() -> TestResult {
    let g = giro()?;
    let statements = AccountStatements::new(&g.store);
    assert_eq!(find_notes(&g.store, "mandate-0815")?, json!(0));
    assert_eq!(find_notes(&g.store, "müller")?, json!(1));
    assert_eq!(find_notes(&g.store, "bread-7")?, json!(0));
    assert_eq!(listed(&g.store, "mandate-0815")?, 0);
    assert_eq!(listed(&g.store, "müller")?, 1);
    statements.set_ai_reads_details(true)?;
    assert_eq!(find_notes(&g.store, "bread-7")?, json!(1));
    assert_eq!(find_notes(&g.store, "mandate-0815")?, json!(1));
    assert_eq!(listed(&g.store, "mandate-0815")?, 1);
    statements.set_ai_reads_details(false)?;
    assert_eq!(find_notes(&g.store, "mandate-0815")?, json!(0));
    assert_eq!(listed(&g.store, "mandate-0815")?, 0);
    Ok(())
}

#[test]
fn read_transactions_searches_the_bank_details_only_while_the_ai_may() -> TestResult {
    let g = giro()?;
    assert_eq!(transactions_found(&g, "")?, json!(2));
    assert_eq!(transactions_found(&g, "müller")?, json!(1));
    assert_eq!(transactions_found(&g, "42.50")?, json!(1));
    assert_eq!(transactions_found(&g, "mandate-0815")?, json!(0));
    AccountStatements::new(&g.store).set_ai_reads_details(true)?;
    assert_eq!(transactions_found(&g, "mandate-0815")?, json!(1));
    let read = tool(
        &g.store,
        "read_transactions",
        &json!({"note": g.giro, "search": "zeitung"}),
    )?;
    assert_eq!(read["balance"], json!("-44.50"));
    assert_eq!(
        read["months"],
        json!([{
            "categories": [{"category": null, "sum": "-2.00", "transfer": false}],
            "income": "0.00",
            "month": "2026-03",
            "spending": "-2.00",
        }])
    );
    Ok(())
}

#[test]
fn an_account_hidden_from_ai_is_found_by_nothing() -> TestResult {
    let g = giro()?;
    AccountStatements::new(&g.store).set_ai_reads_details(true)?;
    g.store.set_hidden_from_ai(&g.giro, true)?;
    assert_eq!(find_notes(&g.store, "müller")?, json!(0));
    assert_eq!(find_notes(&g.store, "mandate-0815")?, json!(0));
    assert_eq!(listed(&g.store, "müller")?, 0);
    let out = g.store.read_tool(
        "read_transactions",
        &json!({"note": g.giro, "search": "müller"}),
        &wall,
    );
    assert!(out.is_error);
    assert_eq!(found(&Search::new(&g.store), "müller")?, [g.giro.as_str()]);
    Ok(())
}
