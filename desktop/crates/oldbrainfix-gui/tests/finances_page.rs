//! The Finances page on the desktop (obf-1283): the Dashboard's Finances
//! leads there; its This month card adds up every Account's month per
//! currency with the categories most spent on; its band's search finds
//! Accounts only, All lists them all again; its actions import a
//! statement, asking which Account while there are more, open the
//! Categories and the Payee rules, and make a New Account of a name and
//! a currency; every Account shows as a compact card with its balance, by
//! name. Its switch "AI reads the bank details" (obf-1362) is off at
//! first and switches the person's setting.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing,
    clippy::arithmetic_side_effects
)]

use std::sync::atomic::{AtomicI64, Ordering};
use std::sync::{Arc, Mutex};

use chrono::{DateTime, Utc};
use egui::accesskit::Role;
use egui_kittest::Harness;
use egui_kittest::kittest::{NodeT, Queryable};
use oldbrainfix_core::account_notes::AccountNotes;
use oldbrainfix_core::account_statements::AccountStatements;
use oldbrainfix_core::{Day, Notes, OwnProfile, SigningKey, Store, parse_time};
use oldbrainfix_gui::app::{Page, open_note_groups};
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

fn store() -> Result<Store, Box<dyn std::error::Error>> {
    let now = parse_time("2026-12-11T09:00:00.000Z")?;
    let store = Store::in_memory(Box::new(move || now), || Ok(SigningKey::from_seed([5; 32])))?;
    OwnProfile::new(&store).apply_defaults("Ann", None)?;
    open_note_groups(&store)?;
    Ok(store)
}

fn harness(app: App) -> Harness<'static, App> {
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 900.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    harness.run();
    harness
}

fn app(store: impl Into<Arc<Store>>, selection: Selection) -> App {
    let mut app = App::new(store.into(), "en");
    app.set_wall_clock(Arc::new(|utc: DateTime<Utc>| utc.naive_utc()));
    app.set_region(Some("DE"));
    app.select(selection);
    app
}

fn window(store: impl Into<Arc<Store>>) -> Harness<'static, App> {
    harness(app(store, Selection::Finances))
}

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label(label).next().is_some()
}

fn click(harness: &mut Harness<'_, App>, label: &str) {
    harness
        .query_all_by_role_and_label(Role::Button, label)
        .last()
        .unwrap()
        .click();
    harness.run();
}

/// An Account named `name` in `currency`.
fn account(store: &Store, name: &str, currency: &str) -> String {
    let id = Notes::new(store).capture(name, None, None).unwrap().id;
    AccountNotes::new(store).make(&id, currency).unwrap();
    id
}

fn day(text: &str) -> Day {
    Day::parse(text).unwrap()
}

/// The texts of the Notes the list shows, in its order.
fn shown(harness: &Harness<'_, App>, store: &Store) -> Vec<String> {
    let notes = Notes::new(store);
    harness
        .state()
        .shown_notes()
        .iter()
        .map(|id| notes.by_id(id).unwrap().unwrap().text)
        .collect()
}

#[test]
fn the_dashboards_finances_leads_to_it() -> TestResult {
    let mut harness = harness(app(store()?, Selection::Dashboard));
    harness
        .query_all_by_label("Finances")
        .last()
        .unwrap()
        .click();
    harness.run();
    assert_eq!(harness.state().selection(), &Selection::Finances);
    assert_eq!(harness.state().page(), None);
    Ok(())
}

#[test]
fn it_lists_every_account_by_name_with_its_balance_and_nothing_else() -> TestResult {
    let store = Arc::new(store()?);
    let giro = account(&store, "Giro", "EUR");
    account(&store, "Cash", "EUR");
    Notes::new(&store).capture("Giro is no Account", None, None)?;
    AccountNotes::new(&store).add(&giro, day("2026-12-02"), 12_345, None, None, None)?;
    let harness = window(store.clone());
    assert_eq!(shown(&harness, &store), ["Cash", "Giro"]);
    assert!(shows(&harness, "Balance 123.45 EUR"));
    for action in [
        "All",
        "Import statement",
        "Categories",
        "Payee rules",
        "New Account",
        "Add card…",
    ] {
        assert!(shows(&harness, action), "{action}");
    }
    // No person filter: an Account is no one's Note to filter by.
    assert!(!shows(&harness, "Show Notes by…"));
    Ok(())
}

#[test]
fn this_month_adds_up_every_account_per_currency_with_the_most_spent_on() -> TestResult {
    let store = Arc::new(store()?);
    let giro = account(&store, "Giro", "EUR");
    let cash = account(&store, "Cash", "EUR");
    let franc = account(&store, "Franken", "CHF");
    let accounts = AccountNotes::new(&store);
    let add = |id: &str, date: &str, amount: i64, category: Option<&str>| {
        accounts
            .add(id, day(date), amount, None, category, None)
            .unwrap();
    };
    add(&giro, "2026-12-01", 200_000, Some("Salary"));
    add(&giro, "2026-12-02", -5_000, Some("oldbrainfix.food"));
    add(&cash, "2026-12-03", -2_000, Some("Bus"));
    add(&cash, "2026-12-04", -1_000, Some("Toys"));
    add(&cash, "2026-12-05", -500, Some("Gifts"));
    // Last month's counts not.
    add(&giro, "2026-11-30", -99_900, Some("Old"));
    add(&franc, "2026-12-06", -700, None);
    let harness = window(store.clone());
    assert!(shows(&harness, "This month"));
    for said in [
        "In",
        "2000.00 EUR",
        "Out",
        "-85.00 EUR",
        "Left",
        "1915.00 EUR",
        "Most spent on",
        "Food",
        "-50.00 EUR",
        "Bus",
        "Toys",
        "-7.00 CHF",
        "CHF",
        "EUR",
    ] {
        assert!(shows(&harness, said), "{said}");
    }
    // The 3 most only, and last month's none.
    assert!(!shows(&harness, "Gifts"));
    assert!(!shows(&harness, "Old"));
    Ok(())
}

#[test]
fn its_search_finds_accounts_only_and_all_lists_them_again() -> TestResult {
    let store = Arc::new(store()?);
    account(&store, "Giro", "EUR");
    account(&store, "Savings", "EUR");
    Notes::new(&store).capture("Savings plan", None, None)?;
    let mut harness = window(store.clone());
    harness.state_mut().set_query("Savings");
    harness.run();
    assert_eq!(shown(&harness, &store), ["Savings"]);

    harness.state_mut().set_query("Nobody");
    harness.run();
    assert!(shows(&harness, "No Account matches."));
    click(&mut harness, "All");
    assert_eq!(harness.state().query(), "");
    assert_eq!(shown(&harness, &store), ["Giro", "Savings"]);
    Ok(())
}

#[test]
fn with_none_it_says_how_to_get_some_and_offers_no_import() -> TestResult {
    let harness = window(store()?);
    assert!(shows(&harness, "No Accounts yet. Make a New Account."));
    assert!(!shows(&harness, "This month"));
    assert!(!shows(&harness, "Import statement"));
    Ok(())
}

#[test]
fn categories_and_payee_rules_open_their_pages() -> TestResult {
    let mut harness = window(store()?);
    click(&mut harness, "Categories");
    assert_eq!(harness.state().page(), Some(Page::Categories));
    assert!(shows(&harness, "Add category"));
    harness.state_mut().close_page();
    harness.run();
    click(&mut harness, "Payee rules");
    assert_eq!(harness.state().page(), Some(Page::PayeeRules));
    assert!(shows(&harness, "No payee rules yet."));
    Ok(())
}

#[test]
fn import_statement_asks_which_account_while_there_are_more() -> TestResult {
    let store = Arc::new(store()?);
    account(&store, "Giro", "EUR");
    account(&store, "Cash", "EUR");
    let mut app = app(store.clone(), Selection::Finances);
    let asked = Arc::new(Mutex::new(0));
    let counted = asked.clone();
    app.set_statement_picker(Box::new(move |_| {
        *counted.lock().unwrap() += 1;
        None
    }));
    let mut harness = harness(app);
    click(&mut harness, "Import statement");
    assert!(shows(&harness, "Import into which Account?"));
    assert_eq!(*asked.lock().unwrap(), 0);
    click(&mut harness, "Cash");
    assert!(!shows(&harness, "Import into which Account?"));
    assert_eq!(*asked.lock().unwrap(), 1);
    Ok(())
}

#[test]
fn new_account_asks_a_name_and_a_currency_and_cancel_makes_nothing() -> TestResult {
    let store = Arc::new(store()?);
    let mut harness = window(store.clone());
    click(&mut harness, "New Account");
    harness.get_by(|n| n.is_focused()).type_text("Giro");
    harness.run();
    click(&mut harness, "Create");
    // The currency next, the region's in the field; Cancel makes nothing.
    assert!(shows(&harness, "Currency"));
    click(&mut harness, "Cancel");
    assert!(AccountNotes::new(&store).accounts()?.is_empty());
    assert!(Notes::new(&store).all()?.is_empty());

    click(&mut harness, "New Account");
    harness.get_by(|n| n.is_focused()).type_text("Giro");
    harness.run();
    click(&mut harness, "Create");
    click(&mut harness, "Create");
    let made = AccountNotes::new(&store).accounts()?;
    assert_eq!(made.len(), 1);
    let account = AccountNotes::new(&store).by_note(&made[0])?.unwrap();
    assert_eq!(account.currency.as_deref(), Some("EUR"));
    assert_eq!(Notes::new(&store).by_id(&made[0])?.unwrap().text, "Giro");
    assert!(shown(&harness, &store).contains(&"Giro".to_string()));
    Ok(())
}

/// Whether the switch "AI reads the bank details" shows ticked.
fn reads_details(harness: &Harness<'_, App>) -> bool {
    harness
        .get_by_role_and_label(Role::CheckBox, "AI reads the bank details")
        .accesskit_node()
        .toggled()
        == Some(egui::accesskit::Toggled::True)
}

#[test]
fn the_switch_ai_reads_the_bank_details_is_off_at_first_and_toggles_the_setting() -> TestResult {
    // A clock that moves, so the switch's newest entry wins.
    let start = parse_time("2026-12-11T09:00:00.000Z")?;
    let ticks = Arc::new(AtomicI64::new(0));
    let clock = Box::new(move || {
        start + chrono::Duration::microseconds(ticks.fetch_add(1, Ordering::SeqCst))
    });
    let store = Store::in_memory(clock, || Ok(SigningKey::from_seed([5; 32])))?;
    OwnProfile::new(&store).apply_defaults("Ann", None)?;
    open_note_groups(&store)?;
    let store = Arc::new(store);
    let statements = AccountStatements::new(&store);
    let mut harness = window(store.clone());
    // Off at first, with its line, also without an Account.
    assert!(!statements.ai_reads_details()?);
    assert!(!reads_details(&harness));
    assert!(shows(
        &harness,
        "Ask and the AI see the IBAN, mandate and the other columns of your statements. \
         Off: only the day, amount, payee, category and text."
    ));
    harness
        .get_by_role_and_label(Role::CheckBox, "AI reads the bank details")
        .click_accesskit();
    harness.run();
    assert!(statements.ai_reads_details()?);
    assert!(reads_details(&harness));
    // Shown as stored when the page opens again.
    let mut harness = window(store.clone());
    assert!(reads_details(&harness));
    harness
        .get_by_role_and_label(Role::CheckBox, "AI reads the bank details")
        .click_accesskit();
    harness.run();
    assert!(!statements.ai_reads_details()?);
    assert!(!reads_details(&harness));
    Ok(())
}
