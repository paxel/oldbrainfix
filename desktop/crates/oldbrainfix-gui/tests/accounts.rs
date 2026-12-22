//! Accounts on the desktop (obf-1245), driven headless by egui_kittest:
//! the kind badge makes a plain Note an Account in the currency asked,
//! the region's first, and Cancel leaves it plain; an Account's badge
//! offers no other kind; a Transaction is added, edited and deleted on
//! its form, Ctrl+Z bringing it back; the balance and the months show
//! with the decimal sign of the app's language; "All accounts" adds the
//! balances per currency while more than one Account is listed; a
//! compact card says the balance; an Account has no Merge into…. The
//! person's categories (obf-1246): the form offers them, fills one in
//! from the payee's rule and remembers it on Save; the Finances page's
//! Categories and Payee rules (obf-1283) add, rename, refuse a name
//! taken, remove a category after asking once and a payee rule at once,
//! Ctrl+Z bringing the rule back; the months show a category by its new
//! name. Import statement (obf-1247): on an Account's page only, while
//! this Device may add to it; a CSV
//! file asks its Import columns, suggested by its header, with its first
//! row, and imports, the next one asking nothing and skipping what is
//! there; Ctrl+Z takes an import back; a CAMT statement imports at once;
//! a file of no statement, one that can't be read and a statement in
//! another currency say so. A DKB file (obf-1362) picks a payee for
//! money out and one for money in, its status and its reference; the
//! text takes columns added and removed; pending rows are left out and
//! counted; a Transaction's bank details show on its form and an edit
//! keeps them.

// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use oldbrainfix_gui::app::open_note_groups;
use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, Utc};
use egui::Modifiers;
use egui::accesskit::{Role, Toggled};
use egui_kittest::Harness;
use egui_kittest::kittest::{NodeT, Queryable};
use oldbrainfix_core::account_categories::{self, AccountCategories, ShownWords};
use oldbrainfix_core::account_notes::{AccountNotes, keys};
use oldbrainfix_core::account_statements::{AccountStatements, ImportColumns};
use oldbrainfix_core::{Day, Notes, OwnProfile, Places, SigningKey, Store};
use oldbrainfix_gui::account_view::{self, category_words};
use oldbrainfix_gui::l10n::L10n;
use oldbrainfix_gui::{App, Page, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// A store on a clock that moves a microsecond per read, from Monday
/// 2 March 2026, with the Area Elsewhere, which none of the Notes is in:
/// the store and the Area.
fn store() -> Result<(Arc<Store>, String), Box<dyn std::error::Error>> {
    let start = DateTime::parse_from_rfc3339("2026-03-02T11:00:00Z")?.with_timezone(&Utc);
    let ticks = Arc::new(AtomicI64::new(0));
    let clock =
        Box::new(move || start + Duration::microseconds(ticks.fetch_add(1, Ordering::SeqCst)));
    let store = Store::in_memory(clock, || Ok(SigningKey::from_seed([7; 32])))?;
    open_note_groups(&store)?;
    OwnProfile::new(&store).apply_defaults("Desk", None)?;
    let elsewhere = Places::new(&store).add_area("Elsewhere")?.id;
    Ok((Arc::new(store), elsewhere))
}

/// The window over `store` in `language` showing `selection`, in the
/// region DE.
fn window_in(store: &Arc<Store>, language: &str, selection: Selection) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), language);
    app.set_wall_clock(Arc::new(|utc: DateTime<Utc>| utc.naive_utc()));
    app.set_region(Some("DE"));
    app.select(selection);
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 1400.0))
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

/// The Note dialog open on `note` in `language` over a list that does
/// not show it.
fn dialog_in(
    store: &Arc<Store>,
    language: &str,
    elsewhere: &str,
    note: &str,
) -> Harness<'static, App> {
    let mut harness = window_in(store, language, Selection::Place(elsewhere.to_string()));
    harness.state_mut().select_note(note);
    harness.run();
    harness
}

fn dialog(store: &Arc<Store>, elsewhere: &str, note: &str) -> Harness<'static, App> {
    dialog_in(store, "en", elsewhere, note)
}

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label(label).next().is_some()
}

fn click(harness: &mut Harness<'_, App>, label: &str) -> TestResult {
    harness
        .query_all_by_label(label)
        .last()
        .ok_or(format!("{label:?}"))?
        .click_accesskit();
    harness.run();
    Ok(())
}

/// Clicks the button whose label holds `part`.
fn click_holding(harness: &mut Harness<'_, App>, part: &str) -> TestResult {
    harness
        .query_all_by(|n| n.role() == Role::Button && n.label().is_some_and(|l| l.contains(part)))
        .last()
        .ok_or(format!("{part:?}"))?
        .click_accesskit();
    harness.run();
    Ok(())
}

/// Picks the radio button `label`.
fn pick(harness: &mut Harness<'_, App>, label: &str) {
    harness
        .get_by_role_and_label(Role::RadioButton, label)
        .click_accesskit();
    harness.run();
}

/// Clicks the field named `name`, empties it and types `text` into it.
fn type_into(harness: &mut Harness<'_, App>, name: &str, text: &str) -> TestResult {
    harness
        .query_all_by_role_and_label(Role::TextInput, name)
        .last()
        .ok_or(format!("{name:?}"))?
        .click();
    harness.run();
    harness.key_press_modifiers(Modifiers::COMMAND, egui::Key::A);
    harness.get_by(|n| n.is_focused()).type_text(text);
    harness.run();
    Ok(())
}

/// The value of the field named `name`.
fn value_of(harness: &Harness<'_, App>, name: &str) -> Option<String> {
    harness
        .query_all_by_role_and_label(Role::TextInput, name)
        .last()
        .and_then(|n| n.value())
}

/// The Note `text` made an Account in `currency` without the window.
fn account(
    store: &Store,
    text: &str,
    currency: &str,
) -> Result<String, Box<dyn std::error::Error>> {
    let id = Notes::new(store).capture(text, None, None)?.id;
    AccountNotes::new(store).make(&id, currency)?;
    Ok(id)
}

fn day(text: &str) -> Result<Day, Box<dyn std::error::Error>> {
    Ok(Day::parse(text).ok_or(text.to_string())?)
}

#[test]
fn the_kind_badge_makes_an_account_in_the_currency_asked() -> TestResult {
    let (store, elsewhere) = store()?;
    let text = "Current account\nAt the savings bank";
    let id = Notes::new(&store).capture(text, None, None)?.id;
    let accounts = AccountNotes::new(&store);
    let mut harness = dialog(&store, &elsewhere, &id);
    click(&mut harness, "Kind: Plain Note")?;
    pick(&mut harness, "Account");
    // Asked first, the region's currency in the field.
    assert!(!accounts.is_account(&id)?);
    assert_eq!(value_of(&harness, "Currency").as_deref(), Some("EUR"));
    // Only a code of three letters.
    type_into(&mut harness, "Currency", "Euro")?;
    click(&mut harness, "Create")?;
    assert!(!accounts.is_account(&id)?);
    assert!(shows(
        &harness,
        "A currency is three letters; type one such as EUR."
    ));
    type_into(&mut harness, "Currency", "chf")?;
    click(&mut harness, "Create")?;
    let made = accounts.by_note(&id)?.ok_or("an Account")?;
    assert_eq!(made.currency.as_deref(), Some("CHF"));
    // Its text stays: the name and the description.
    let note = Notes::new(&store).by_id(&id)?.ok_or("the Note")?;
    assert_eq!(note.text, text);
    assert!(shows(&harness, "Kind: Account"));
    assert!(shows(&harness, "Balance 0.00 CHF"));
    assert!(shows(&harness, "Add transaction"));
    // An Account stays an Account: its badge offers no other kind.
    click(&mut harness, "Kind: Account")?;
    assert!(
        harness
            .query_all_by_role_and_label(Role::RadioButton, "Plain Note")
            .next()
            .is_none()
    );
    Ok(())
}

#[test]
fn cancel_leaves_the_note_plain() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = Notes::new(&store).capture("Wallet", None, None)?.id;
    let mut harness = dialog(&store, &elsewhere, &id);
    click(&mut harness, "Kind: Plain Note")?;
    pick(&mut harness, "Account");
    click(&mut harness, "Cancel")?;
    assert!(!AccountNotes::new(&store).is_account(&id)?);
    assert!(shows(&harness, "Kind: Plain Note"));
    Ok(())
}

#[test]
fn a_transaction_is_added_edited_deleted_and_brought_back() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = account(&store, "Wallet", "EUR")?;
    let accounts = AccountNotes::new(&store);
    let mut harness = dialog(&store, &elsewhere, &id);
    assert!(shows(&harness, "No transactions yet."));

    // No amount: said under it, nothing written.
    click(&mut harness, "Add transaction")?;
    assert!(shows(&harness, "New transaction"));
    type_into(&mut harness, "Amount", "12.505")?;
    click(&mut harness, "Save")?;
    assert!(shows(&harness, "Not an amount; type one such as 12.50."));
    assert!(accounts.transactions(&id)?.is_empty());

    // Spent at first, today, stored negative.
    type_into(&mut harness, "Amount", "12,5")?;
    type_into(&mut harness, "Payee", "Bakery")?;
    type_into(&mut harness, "Category", "Food")?;
    type_into(&mut harness, "Text", "Rolls")?;
    click(&mut harness, "Save")?;
    let added = accounts.transactions(&id)?;
    assert_eq!(added.len(), 1);
    let first = &added[0];
    assert_eq!(first.amount, -1250);
    assert_eq!(first.date, day("2026-03-02")?);
    assert_eq!(first.payee.as_deref(), Some("Bakery"));
    // The starter "Food" typed: its value, the same in every language
    // (obf-1246).
    assert_eq!(
        first.category.as_deref(),
        Some(account_categories::keys::FOOD)
    );
    assert_eq!(first.text.as_deref(), Some("Rolls"));
    assert!(!shows(&harness, "New transaction"));
    assert!(shows(&harness, "Balance -12.50 EUR"));
    assert!(shows(&harness, "-12.50 EUR"));

    // Its row opens it: Received, a day back, in "Transfer".
    click_holding(&mut harness, "Bakery")?;
    assert!(shows(&harness, "Transaction"));
    assert_eq!(value_of(&harness, "Amount").as_deref(), Some("12.50"));
    // Typed by hand: no bank details (obf-1362).
    assert!(!shows(&harness, "Bank details"));
    pick(&mut harness, "Received");
    click(&mut harness, "Day before")?;
    click(&mut harness, "Transfer")?;
    click(&mut harness, "Save")?;
    let edited = accounts.transactions(&id)?;
    assert_eq!(edited[0].amount, 1250);
    assert_eq!(edited[0].date, day("2026-03-01")?);
    assert!(edited[0].is_transfer());
    assert!(shows(&harness, "Balance 12.50 EUR"));
    assert!(shows(&harness, "+12.50 EUR"));

    // Delete removes it without asking; Ctrl+Z over the Note dialog
    // brings it back, with no announcement (ui-laws, Menu bar and keys).
    click_holding(&mut harness, "Bakery")?;
    click(&mut harness, "Delete")?;
    assert!(accounts.transactions(&id)?.is_empty());
    assert!(!shows(&harness, "Transaction deleted"));
    assert!(shows(&harness, "Balance 0.00 EUR"));
    harness.key_press_modifiers(Modifiers::COMMAND, egui::Key::Z);
    harness.run();
    assert_eq!(accounts.transactions(&id)?.len(), 1);
    assert!(shows(&harness, "Balance 12.50 EUR"));
    Ok(())
}

#[test]
fn the_balance_and_the_months_show_their_sums() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = account(&store, "Current account", "EUR")?;
    let accounts = AccountNotes::new(&store);
    let add =
        |date: &str, amount: i64, payee: Option<&str>, category: Option<&str>| -> TestResult {
            accounts.add(&id, day(date)?, amount, payee, category, None)?;
            Ok(())
        };
    add("2026-03-01", 300_000, Some("Employer"), None)?;
    add("2026-03-02", -1_250, Some("Bakery"), Some("Food"))?;
    add("2026-03-02", -5_000, None, Some(keys::TRANSFER_CATEGORY))?;
    add("2026-02-10", -2_000, None, Some("Food"))?;
    for n in 0..4 {
        add(&format!("2026-01-1{n}"), -100, Some("Kiosk"), None)?;
    }
    let mut harness = dialog(&store, &elsewhere, &id);
    assert!(shows(&harness, "Balance 2913.50 EUR"));
    // The latest five, the older folded.
    assert!(shows(&harness, "3 older transactions"));
    // The latest month: transfers left out of income and spending.
    assert!(shows(&harness, "March 2026"));
    assert!(shows(&harness, "Income"));
    assert!(shows(&harness, "3000.00 EUR"));
    assert!(shows(&harness, "Spending"));
    assert!(shows(&harness, "-12.50 EUR"));
    assert!(shows(&harness, "No category"));
    assert!(shows(&harness, "Transfer"));
    assert!(shows(&harness, "-50.00 EUR"));
    // The older months folded, kept open on this Device.
    assert!(!shows(&harness, "February 2026"));
    click(&mut harness, "Older months")?;
    assert!(shows(&harness, "February 2026"));
    assert!(shows(&harness, "January 2026"));
    assert_eq!(
        store
            .local_setting(&format!("accountMonthsShown:{id}"))?
            .as_deref(),
        Some("true")
    );
    click(&mut harness, "3 older transactions")?;
    assert_eq!(
        store
            .local_setting(&format!("accountTransactionsShown:{id}"))?
            .as_deref(),
        Some("true")
    );

    // In German with its decimal sign.
    let harness = dialog_in(&store, "de", &elsewhere, &id);
    assert!(shows(&harness, "Kontostand 2913,50 EUR"));
    assert!(shows(&harness, "Einnahmen"));
    assert!(shows(&harness, "Umbuchung"));
    Ok(())
}

#[test]
fn all_accounts_adds_the_balances_per_currency() -> TestResult {
    let (store, elsewhere) = store()?;
    let accounts = AccountNotes::new(&store);
    let today = day("2026-03-02")?;
    let giro = account(&store, "Giro", "EUR")?;
    // One Account alone: no sum over several.
    let harness = dialog(&store, &elsewhere, &giro);
    assert!(
        !harness
            .query_all_by_label_contains("All accounts")
            .any(|_| true)
    );
    accounts.add(&giro, today, 123_450, None, None, None)?;
    let cash = account(&store, "Cash", "EUR")?;
    accounts.add(&cash, today, 100, None, None, None)?;
    let swiss = account(&store, "Swiss", "CHF")?;
    accounts.add(&swiss, today, 8_000, None, None, None)?;
    // One in the trash counts not.
    let old = account(&store, "Old", "EUR")?;
    accounts.add(&old, today, 50_000, None, None, None)?;
    Notes::new(&store).trash(&old)?;
    let harness = dialog(&store, &elsewhere, &giro);
    assert!(shows(&harness, "All accounts: 80.00 CHF · 1235.50 EUR"));
    // Only on its page, not on its card.
    let harness = window_in(&store, "en", Selection::All);
    assert!(
        !harness
            .query_all_by_label_contains("All accounts")
            .any(|_| true)
    );
    Ok(())
}

#[test]
fn the_cards_show_the_balance_and_add_a_transaction() -> TestResult {
    let (store, _) = store()?;
    let id = account(&store, "Wallet", "JPY")?;
    let accounts = AccountNotes::new(&store);
    accounts.add(&id, day("2026-03-02")?, 1_500, Some("Shop"), None, None)?;
    // Detailed: its Transactions, and "Add transaction" opens the form.
    let mut harness = window_in(&store, "en", Selection::All);
    assert!(shows(&harness, "Balance 1500 JPY"));
    assert!(shows(&harness, "Shop"));
    // A pointer's click: the card leaves its own out of where the
    // Account lies.
    harness.get_by_label("Add transaction").click();
    harness.run();
    assert!(shows(&harness, "New transaction"));
    // Compact: its name and balance only.
    store.set_local_setting("compactNotes:allNotes", "true")?;
    let harness = window_in(&store, "en", Selection::All);
    assert!(shows(&harness, "Balance 1500 JPY"));
    assert!(!shows(&harness, "Add transaction"));
    assert!(!shows(&harness, "Shop"));
    Ok(())
}

#[test]
fn an_account_has_no_merge_into_and_its_card_makes_it_no_other_kind() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = account(&store, "Wallet", "EUR")?;
    let harness = dialog(&store, &elsewhere, &id);
    assert!(shows(&harness, "Kind: Account"));
    assert!(!shows(&harness, "Merge into…"));
    // A plain Note's card offers the kinds under This Note ▸ Kind.
    Notes::new(&store).capture("Bo", None, None)?;
    let mut harness = window_in(&store, "en", Selection::All);
    let open_kinds = |harness: &mut Harness<'_, App>, note: &str| -> TestResult {
        click(harness, &format!("More: {note}"))?;
        for part in ["This Note", "Kind"] {
            if let Some(entry) = harness.query_all_by_label(part).next_back() {
                entry.click();
            }
            harness.run();
        }
        Ok(())
    };
    open_kinds(&mut harness, "Bo")?;
    assert!(shows(&harness, "Make it a Person"));
    // An Account's offers none.
    let mut harness = window_in(&store, "en", Selection::All);
    open_kinds(&mut harness, "Wallet")?;
    for offer in [
        "Make it a Checklist",
        "Make it a Shopping List",
        "Make it a Login",
        "Make it a Person",
        "Back to a plain Note",
    ] {
        assert!(!shows(&harness, offer), "{offer}");
    }
    Ok(())
}

/// The values of the person's list, in its order.
fn values(store: &Store) -> Result<Vec<String>, Box<dyn std::error::Error>> {
    Ok(AccountCategories::new(store)
        .categories()?
        .into_iter()
        .map(|c| c.value)
        .collect())
}

/// The English words of the built-in categories.
fn english() -> ShownWords {
    category_words(&L10n::new("en"))
}

#[test]
fn the_form_fills_the_category_from_the_payee_rule_and_save_remembers_it() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = account(&store, "Wallet", "EUR")?;
    let accounts = AccountNotes::new(&store);
    let categories = AccountCategories::new(&store);
    categories.set_payee_rule("Bakery", Some(account_categories::keys::FOOD))?;
    let mut harness = dialog(&store, &elsewhere, &id);
    click(&mut harness, "Add transaction")?;
    // The list and "Transfer" offered to pick.
    for name in ["Income", "Rent", "Food", "Shopping", "Transfer"] {
        assert!(shows(&harness, name), "{name}");
    }
    // A payee with a rule fills the empty category, in any case.
    type_into(&mut harness, "Payee", "BAKERY ")?;
    assert_eq!(value_of(&harness, "Category").as_deref(), Some("Food"));
    // A payee typed on without one takes the rule's category back out.
    type_into(&mut harness, "Payee", "Kiosk")?;
    assert_eq!(value_of(&harness, "Category").as_deref(), Some(""));
    type_into(&mut harness, "Payee", "Bakery")?;
    assert_eq!(value_of(&harness, "Category").as_deref(), Some("Food"));
    // A category typed stays, whatever payee is typed on.
    type_into(&mut harness, "Category", "Treats")?;
    type_into(&mut harness, "Payee", "Kiosk")?;
    type_into(&mut harness, "Payee", "Bakery")?;
    assert_eq!(value_of(&harness, "Category").as_deref(), Some("Treats"));
    type_into(&mut harness, "Amount", "3")?;
    click(&mut harness, "Save")?;
    // Saved as typed, added to the list's end and remembered for the
    // payee, in one batch.
    let saved = accounts.transactions(&id)?;
    assert_eq!(saved[0].category.as_deref(), Some("Treats"));
    assert_eq!(values(&store)?.last().map(String::as_str), Some("Treats"));
    assert_eq!(
        categories.category_for_payee("bakery")?.as_deref(),
        Some("Treats")
    );

    // A category picked from the list: its value.
    click(&mut harness, "Add transaction")?;
    type_into(&mut harness, "Amount", "800")?;
    type_into(&mut harness, "Payee", "Landlord")?;
    click(&mut harness, "Rent")?;
    assert_eq!(value_of(&harness, "Category").as_deref(), Some("Rent"));
    click(&mut harness, "Save")?;
    let rent = accounts.transactions(&id)?;
    let rent = rent
        .iter()
        .find(|t| t.payee.as_deref() == Some("Landlord"))
        .ok_or("the rent")?;
    assert_eq!(
        rent.category.as_deref(),
        Some(account_categories::keys::RENT)
    );
    assert_eq!(
        categories.category_for_payee("landlord")?.as_deref(),
        Some(account_categories::keys::RENT)
    );
    Ok(())
}

#[test]
fn an_untouched_category_keeps_its_value_on_save() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = account(&store, "Wallet", "EUR")?;
    let accounts = AccountNotes::new(&store);
    let day = day("2026-03-02")?;
    let health = account_categories::keys::HEALTH;
    accounts.add(&id, day, -2_000, Some("Pharmacy"), Some(health), None)?;
    // Removed from the list, it still shows by the app's word.
    AccountCategories::new(&store).remove_category(health)?;
    let mut harness = dialog(&store, &elsewhere, &id);
    click_holding(&mut harness, "Pharmacy")?;
    assert_eq!(value_of(&harness, "Category").as_deref(), Some("Health"));
    type_into(&mut harness, "Amount", "25")?;
    click(&mut harness, "Save")?;
    let saved = accounts.transactions(&id)?;
    assert_eq!(saved[0].amount, -2_500);
    assert_eq!(saved[0].category.as_deref(), Some(health));
    Ok(())
}

/// The Finances page's `page` (obf-1283), its Categories or its Payee
/// rules, opened by its button there, in `language`.
fn finances_in(
    store: &Arc<Store>,
    language: &str,
    page: Page,
) -> Result<Harness<'static, App>, Box<dyn std::error::Error>> {
    let mut harness = window_in(store, language, Selection::Finances);
    let t = L10n::new(language);
    let label = match page {
        Page::PayeeRules => t.payee_rules_heading(),
        _ => t.settings_categories(),
    };
    click(&mut harness, label)?;
    assert_eq!(harness.state().page(), Some(page));
    Ok(harness)
}

/// Whether the button `label` is enabled.
fn enabled(harness: &Harness<'_, App>, label: &str) -> Result<bool, Box<dyn std::error::Error>> {
    Ok(!harness
        .query_all_by_role_and_label(Role::Button, label)
        .last()
        .ok_or(format!("{label:?}"))?
        .accesskit_node()
        .is_disabled())
}

#[test]
fn finances_categories_add_rename_and_remove_categories() -> TestResult {
    let (store, _) = store()?;
    let food = account_categories::keys::FOOD;
    let mut harness = finances_in(&store, "en", Page::Categories)?;
    assert!(shows(&harness, "Categories"));
    assert!(shows(&harness, "Built in: money between your own accounts"));

    // A name taken, in any case, or reserved is refused under the field.
    click(&mut harness, "Add category")?;
    type_into(&mut harness, "Add category", "food")?;
    assert!(shows(&harness, "Another category already has this name."));
    assert!(!enabled(&harness, "Add")?);
    type_into(&mut harness, "Add category", "transfer")?;
    assert!(shows(&harness, "Another category already has this name."));
    type_into(&mut harness, "Add category", "oldbrainfix.pets")?;
    assert!(shows(&harness, "A name can't start with “oldbrainfix.”."));
    type_into(&mut harness, "Add category", "Pets")?;
    assert!(!shows(&harness, "Another category already has this name."));
    click(&mut harness, "Add")?;
    assert_eq!(values(&store)?.last().map(String::as_str), Some("Pets"));
    assert!(shows(&harness, "Pets"));

    // Rename: the value stays, the name shows.
    click(&mut harness, "Rename: Food")?;
    assert_eq!(
        value_of(&harness, "Rename category").as_deref(),
        Some("Food")
    );
    type_into(&mut harness, "Rename category", "pets")?;
    assert!(shows(&harness, "Another category already has this name."));
    type_into(&mut harness, "Rename category", "Groceries")?;
    click(&mut harness, "Rename")?;
    let categories = AccountCategories::new(&store);
    assert_eq!(categories.name_of(food, &english())?, "Groceries");
    assert!(values(&store)?.contains(&food.to_string()));
    assert!(shows(&harness, "Groceries"));

    // Remove asks once, Cancel keeping it; it takes its payee rules.
    categories.set_payee_rule("Landlord", Some(account_categories::keys::RENT))?;
    click(&mut harness, "Remove: Rent")?;
    assert!(shows(&harness, "Remove Rent?"));
    click(&mut harness, "Cancel")?;
    assert!(values(&store)?.contains(&account_categories::keys::RENT.to_string()));
    click(&mut harness, "Remove: Rent")?;
    click(&mut harness, "Remove")?;
    assert!(!values(&store)?.contains(&account_categories::keys::RENT.to_string()));
    assert_eq!(categories.category_for_payee("landlord")?, None);
    assert!(!shows(&harness, "Rent"));
    Ok(())
}

#[test]
fn finances_payee_rules_remove_one_and_ctrl_z_brings_it_back() -> TestResult {
    let (store, _) = store()?;
    let categories = AccountCategories::new(&store);
    categories.add_category("Pets", &english())?;
    categories.remember_category(Some("Vet Miller"), Some("Pets"), &english())?;
    let mut harness = finances_in(&store, "en", Page::PayeeRules)?;
    assert!(shows(&harness, "Payee rules"));
    assert!(shows(&harness, "vet miller"));
    click(&mut harness, "Remove: vet miller")?;
    assert_eq!(categories.category_for_payee("Vet Miller")?, None);
    assert!(shows(&harness, "No payee rules yet."));
    // At once, no question; the page stays.
    assert_eq!(harness.state().page(), Some(Page::PayeeRules));
    harness.key_press_modifiers(Modifiers::COMMAND, egui::Key::Z);
    harness.run();
    assert_eq!(
        categories.category_for_payee("Vet Miller")?.as_deref(),
        Some("Pets")
    );
    assert!(shows(&harness, "vet miller"));
    assert_eq!(harness.state().page(), Some(Page::PayeeRules));

    // A rule removed, then its category: Ctrl+Z brings no rule back for
    // a category the person no longer has.
    click(&mut harness, "Remove: vet miller")?;
    harness.state_mut().open(Page::Categories);
    harness.run();
    click(&mut harness, "Remove: Pets")?;
    click(&mut harness, "Remove")?;
    harness.state_mut().open(Page::PayeeRules);
    harness.run();
    harness.key_press_modifiers(Modifiers::COMMAND, egui::Key::Z);
    harness.run();
    assert_eq!(categories.category_for_payee("Vet Miller")?, None);
    Ok(())
}

#[test]
fn the_months_show_a_renamed_category_by_its_new_name() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = account(&store, "Wallet", "EUR")?;
    let accounts = AccountNotes::new(&store);
    let food = account_categories::keys::FOOD;
    accounts.add(
        &id,
        day("2026-03-02")?,
        -1_250,
        Some("Bakery"),
        Some(food),
        None,
    )?;
    let harness = dialog(&store, &elsewhere, &id);
    assert!(shows(&harness, "Food"));
    AccountCategories::new(&store).rename_category(food, "Groceries", &english())?;
    let harness = dialog(&store, &elsewhere, &id);
    assert!(shows(&harness, "Groceries"));
    assert!(!shows(&harness, "Food"));
    // A starter not renamed in the app's language.
    accounts.add(
        &id,
        day("2026-03-02")?,
        -300,
        None,
        Some(account_categories::keys::TRANSPORT),
        None,
    )?;
    let harness = dialog_in(&store, "de", &elsewhere, &id);
    assert!(shows(&harness, "Verkehr"));
    assert!(shows(&harness, "Groceries"));
    Ok(())
}

/// The guide's scene (obf-1246), as `guide_frames` seeds it: Food
/// renamed, four starters removed, Pets added and a payee rule for it.
#[test]
fn the_guide_scene_shows_the_list_and_the_rule_on_its_page_in_german() -> TestResult {
    let (store, _) = store()?;
    let words = category_words(&L10n::new("de"));
    let categories = AccountCategories::new(&store);
    categories.rename_category(
        account_categories::keys::FOOD,
        "Lebensmittel und Drogerie",
        &words,
    )?;
    for value in [
        account_categories::keys::HEALTH,
        account_categories::keys::INSURANCE,
        account_categories::keys::LEISURE,
        account_categories::keys::SHOPPING,
    ] {
        categories.remove_category(value)?;
    }
    categories.add_category("Haustiere", &words)?;
    categories.remember_category(Some("Tierarzt Müller"), Some("Haustiere"), &words)?;
    // At the guide frame's size, scrolled as its scene scrolls: the rule
    // and the renamed category both on the screen.
    let mut app = App::new(store.clone(), "de");
    app.select(Selection::Agenda);
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 800.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    harness.run();
    harness.state_mut().open(Page::Categories);
    harness.run();
    for seen in ["Kategorie hinzufügen", "Lebensmittel und Drogerie"] {
        let at = harness
            .query_all_by_label(seen)
            .last()
            .ok_or(seen.to_string())?
            .rect();
        assert!(at.top() >= 0.0 && at.bottom() <= 800.0, "{seen}: {at:?}");
    }
    for said in [
        "Kategorien",
        "Einkommen",
        "Miete",
        "Lebensmittel und Drogerie",
        "Verkehr",
        "Haustiere",
        "Umbuchung",
        "Kategorie hinzufügen",
    ] {
        assert!(shows(&harness, said), "{said}");
    }
    assert!(!shows(&harness, "Gesundheit"));
    // The rule on the Payee rules, a page of its own (obf-1283).
    assert!(!shows(&harness, "tierarzt müller"));
    harness.state_mut().open(Page::PayeeRules);
    harness.run();
    assert!(shows(&harness, "Zahlungspartnerregeln"));
    assert!(shows(&harness, "tierarzt müller"));
    Ok(())
}

/// The bank's CSV file of the phone's guide frame, in English: a
/// preamble, then the header and two rows.
const STATEMENT: &str = "Account,DE12 5001 0517 0648 4898 90\n\nBooking date,Value date,Payee,Purpose,Amount,Currency\n2026-12-02,2026-12-02,City Power,Electricity December,-62.00,EUR\n2026-12-01,2026-12-01,Kern Lettings,Rent December,-820.00,EUR\n";

/// Writes `text` into the file `name` of `dir`, and has the statement
/// picker of the window answer it.
fn statement_file(
    harness: &mut Harness<'_, App>,
    dir: &tempfile::TempDir,
    (name, text): (&str, &str),
) -> Result<std::path::PathBuf, Box<dyn std::error::Error>> {
    let path = dir.path().join(name);
    std::fs::write(&path, text)?;
    let picked = path.clone();
    harness
        .state_mut()
        .set_statement_picker(Box::new(move |_| Some(picked.clone())));
    Ok(path)
}

/// Whether the chip `label` is picked.
fn picked(harness: &Harness<'_, App>, label: &str) -> Result<bool, Box<dyn std::error::Error>> {
    Ok(harness
        .query_all_by_role_and_label(Role::RadioButton, label)
        .last()
        .ok_or(format!("{label:?}"))?
        .accesskit_node()
        .toggled()
        == Some(Toggled::True))
}

/// Clicks the chip or button `label` of the Import columns, which
/// settle over a few more frames as their chips wrap anew.
fn press(harness: &mut Harness<'_, App>, label: &str) -> TestResult {
    harness
        .query_all_by_label(label)
        .last()
        .ok_or(format!("{label:?}"))?
        .click_accesskit();
    harness.run_steps(8);
    Ok(())
}

/// Clicks "Import statement" in `language`; the dialog of the Import
/// columns, when it opens, settles over a few more frames as its chips
/// wrap.
fn import(harness: &mut Harness<'_, App>, language: &str) -> TestResult {
    let label = L10n::new(language).account_import_statement().to_string();
    harness
        .query_all_by_label(&label)
        .last()
        .ok_or("Import statement")?
        .click_accesskit();
    harness.run_steps(8);
    Ok(())
}

#[test]
fn import_statement_shows_on_the_page_only_and_while_allowed() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = account(&store, "Current account", "EUR")?;
    let harness = dialog(&store, &elsewhere, &id);
    assert!(shows(&harness, "Add transaction"));
    assert!(shows(&harness, "Import statement"));
    // Its card does not offer it.
    let harness = window_in(&store, "en", Selection::All);
    assert!(shows(&harness, "Add transaction"));
    assert!(!shows(&harness, "Import statement"));
    // In the trash, nothing may be added.
    let t = L10n::new("en");
    let page = account_view::read(
        &store,
        &t,
        (&id, Day::parse("2026-03-02").ok_or("a day")?),
        true,
    )?
    .ok_or("an Account")?;
    assert!(page.imports);
    Notes::new(&store).trash(&id)?;
    let page = account_view::read(
        &store,
        &t,
        (&id, Day::parse("2026-03-02").ok_or("a day")?),
        true,
    )?
    .ok_or("an Account")?;
    assert!(!page.imports);
    Ok(())
}

#[test]
fn a_csv_asks_its_columns_and_the_next_import_asks_nothing() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = account(&store, "Current account", "EUR")?;
    let accounts = AccountNotes::new(&store);
    let dir = tempfile::tempdir()?;
    let mut harness = dialog(&store, &elsewhere, &id);
    statement_file(&mut harness, &dir, ("statement.csv", STATEMENT))?;
    import(&mut harness, "en")?;
    // The header's names suggested, the first row as it comes in.
    assert!(shows(&harness, "Import columns"));
    assert!(shows(
        &harness,
        "Pick the columns of the file. They are remembered for this account."
    ));
    // One name column: the payee of money out and of money in
    // (obf-1362); no status, no reference.
    for chip in [
        "Date: Booking date",
        "Amount: Amount",
        "Payee for money out: Payee",
        "Payee for money in: Payee",
        "Status: None",
        "Bank reference: None",
    ] {
        assert!(picked(&harness, chip)?, "{chip}");
    }
    assert!(shows(&harness, "Remove: Purpose"));
    // English in Germany writes dates as Germany does (obf-1377).
    assert!(shows(&harness, "02.12.2026 · -62.00 EUR · City Power"));
    assert!(shows(&harness, "Electricity December"));
    assert!(enabled(&harness, "Import")?);
    // No text: the row without it.
    press(&mut harness, "Remove: Purpose")?;
    assert!(!shows(&harness, "Remove: Purpose"));
    assert!(!shows(&harness, "Electricity December"));
    // An amount no row reads: none, and Import waits.
    pick(&mut harness, "Amount: Payee");
    assert!(shows(&harness, "No row can be read with these columns."));
    assert!(!enabled(&harness, "Import")?);
    pick(&mut harness, "Amount: Amount");
    press(&mut harness, "Add a text column")?;
    press(&mut harness, "Add a text column: Purpose")?;
    assert!(shows(&harness, "Remove: Purpose"));
    click(&mut harness, "Import")?;
    assert!(!shows(&harness, "Import columns"));
    let added = accounts.transactions(&id)?;
    assert_eq!(added.len(), 2);
    assert_eq!(added[0].payee.as_deref(), Some("City Power"));
    assert_eq!(added[0].text.as_deref(), Some("Electricity December"));
    assert_eq!(added[0].amount, -6200);
    assert!(shows(&harness, "2 transactions imported"));
    assert!(shows(&harness, "Balance -882.00 EUR"));
    // Remembered for this Account.
    assert_eq!(
        AccountStatements::new(&store).import_columns(&id)?,
        ImportColumns::of(
            "Booking date",
            "Amount",
            Some("Payee"),
            Some("Payee"),
            &["Purpose"],
            None,
            None
        )
    );

    // The same file again asks nothing and adds nothing.
    import(&mut harness, "en")?;
    assert!(!shows(&harness, "Import columns"));
    assert_eq!(accounts.transactions(&id)?.len(), 2);
    assert!(shows(&harness, "Nothing imported: 2 already there."));

    // A month later, overlapping: only the new row; Ctrl+Z takes it
    // back.
    let later =
        format!("{STATEMENT}2026-12-03,2026-12-03,Bakery,Rolls,-4.50,EUR\n,,,,,\nsoon,,,,x,\n");
    statement_file(&mut harness, &dir, ("later.csv", &later))?;
    import(&mut harness, "en")?;
    assert_eq!(accounts.transactions(&id)?.len(), 3);
    assert!(shows(
        &harness,
        "1 transaction imported, 2 already there, 1 not read"
    ));
    harness.key_press_modifiers(Modifiers::COMMAND, egui::Key::Z);
    harness.run();
    let kept = accounts.transactions(&id)?;
    assert_eq!(kept.len(), 2);
    assert!(kept.iter().all(|t| t.payee.as_deref() != Some("Bakery")));
    assert!(shows(&harness, "Balance -882.00 EUR"));
    Ok(())
}

#[test]
fn needed_columns_without_a_suggestion_wait_and_cancel_imports_nothing() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = account(&store, "Wallet", "EUR")?;
    let dir = tempfile::tempdir()?;
    let mut harness = dialog_in(&store, "de", &elsewhere, &id);
    statement_file(
        &mut harness,
        &dir,
        ("x.csv", "Wann;Summe;Wer\n2.3.2026;-5,00;Bäcker\n"),
    )?;
    import(&mut harness, "de")?;
    assert!(shows(&harness, "Importspalten"));
    assert_eq!(harness.query_all_by_label("Spalte wählen").count(), 2);
    assert!(shows(
        &harness,
        "Mit diesen Spalten ist keine Zeile lesbar."
    ));
    assert!(!enabled(&harness, "Importieren")?);
    pick(&mut harness, "Datum: Wann");
    pick(&mut harness, "Betrag: Summe");
    assert!(shows(&harness, "2.3.2026 · -5,00 EUR"));
    assert!(enabled(&harness, "Importieren")?);
    pick(&mut harness, "Zahlungspartner bei Ausgang: Wer");
    assert!(shows(&harness, "2.3.2026 · -5,00 EUR · Bäcker"));
    click(&mut harness, "Abbrechen")?;
    assert!(!shows(&harness, "Importspalten"));
    assert!(AccountNotes::new(&store).transactions(&id)?.is_empty());
    assert_eq!(AccountStatements::new(&store).import_columns(&id)?, None);
    Ok(())
}

/// DKB's CSV file of the cores' fixture (obf-1362): a payee column for
/// money out and one for money in, a status, two pending rows, a
/// reference and further columns.
const DKB: &str = include_str!("../../../fixtures/account-statements/inputs/dkb.csv");

#[test]
fn a_dkb_file_picks_both_payees_its_status_and_reference_and_keeps_the_rest() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = account(&store, "Girokonto", "EUR")?;
    let accounts = AccountNotes::new(&store);
    let dir = tempfile::tempdir()?;
    let mut harness = dialog(&store, &elsewhere, &id);
    statement_file(&mut harness, &dir, ("dkb.csv", DKB))?;
    import(&mut harness, "en")?;
    assert!(shows(&harness, "Import columns"));
    for chip in [
        "Date: Buchungsdatum",
        "Amount: Betrag (€)",
        "Payee for money out: Zahlungsempfänger*in",
        "Payee for money in: Zahlungspflichtige*r",
        "Status: Status",
        "Bank reference: Kundenreferenz",
    ] {
        assert!(picked(&harness, chip)?, "{chip}");
    }
    assert!(shows(&harness, "Remove: Verwendungszweck"));
    // The first booked row, its payee the one who paid in.
    assert!(shows(&harness, "Gehalt März"));
    assert!(shows(&harness, "Bank reference: SAL-2026-03"));
    assert!(
        harness
            .query_all_by_label_contains("Example & Sons GmbH")
            .next()
            .is_some()
    );

    // A second text column joins the first; taken out, the text is one.
    press(&mut harness, "Add a text column")?;
    press(&mut harness, "Add a text column: Umsatztyp")?;
    assert!(shows(&harness, "Gehalt März · Eingang"));
    press(&mut harness, "Remove: Umsatztyp")?;
    assert!(!shows(&harness, "Remove: Umsatztyp"));
    assert!(shows(&harness, "Gehalt März"));
    // Without the status the pending row comes first; without the
    // reference none shows.
    pick(&mut harness, "Status: None");
    assert!(shows(&harness, "Brötchen"));
    pick(&mut harness, "Status: Status");
    assert!(!shows(&harness, "Brötchen"));
    pick(&mut harness, "Bank reference: None");
    assert!(!shows(&harness, "Bank reference: SAL-2026-03"));
    pick(&mut harness, "Bank reference: Kundenreferenz");
    assert!(shows(&harness, "Bank reference: SAL-2026-03"));

    // The pending rows left out and counted.
    click(&mut harness, "Import")?;
    assert!(!shows(&harness, "Import columns"));
    assert!(shows(
        &harness,
        "6 transactions imported, 2 pending, left out"
    ));
    assert_eq!(
        AccountStatements::new(&store).import_columns(&id)?,
        ImportColumns::of(
            "Buchungsdatum",
            "Betrag (€)",
            Some("Zahlungsempfänger*in"),
            Some("Zahlungspflichtige*r"),
            &["Verwendungszweck"],
            Some("Status"),
            Some("Kundenreferenz")
        )
    );
    let added = accounts.transactions(&id)?;
    assert_eq!(added.len(), 6);
    let salary = added
        .iter()
        .find(|t| t.amount == 250_000)
        .ok_or("the salary")?;
    assert_eq!(salary.payee.as_deref(), Some("Example & Sons GmbH"));
    assert_eq!(salary.reference.as_deref(), Some("SAL-2026-03"));
    let details = [
        ("Wertstellung".to_string(), "30.03.26".to_string()),
        ("Umsatztyp".to_string(), "Eingang".to_string()),
        ("IBAN".to_string(), "DE11520513735120710131".to_string()),
    ];
    assert_eq!(salary.details, details);

    // Nothing new again: the pending rows still counted.
    import(&mut harness, "en")?;
    assert!(!shows(&harness, "Import columns"));
    assert!(shows(
        &harness,
        "Nothing imported: 6 already there, 2 pending, left out."
    ));
    assert_eq!(accounts.transactions(&id)?.len(), 6);

    // Its form shows the bank details read-only; an edit keeps them.
    click_holding(&mut harness, "Example & Sons GmbH")?;
    assert!(shows(&harness, "Transaction"));
    for said in [
        "Bank details",
        "Wertstellung",
        "30.03.26",
        "Umsatztyp",
        "IBAN",
        "DE11520513735120710131",
    ] {
        assert!(shows(&harness, said), "{said}");
    }
    assert!(!shows(&harness, "Gläubiger-ID"));
    type_into(&mut harness, "Text", "Salary March")?;
    click(&mut harness, "Save")?;
    let edited = accounts
        .transaction_by_id(&salary.id)?
        .ok_or("the salary")?;
    assert_eq!(edited.text.as_deref(), Some("Salary March"));
    assert_eq!(edited.details, details);
    assert_eq!(edited.reference.as_deref(), Some("SAL-2026-03"));
    Ok(())
}

/// A CAMT.053 statement of one booked entry in `currency`.
fn camt(currency: &str) -> String {
    format!(
        "<?xml version=\"1.0\"?><Document xmlns=\"urn:iso:std:iso:20022:tech:xsd:camt.053.001.02\"><BkToCstmrStmt><Stmt><Acct><Ccy>{currency}</Ccy></Acct><Ntry><NtryRef>R1</NtryRef><Amt Ccy=\"{currency}\">10.00</Amt><CdtDbtInd>CRDT</CdtDbtInd><Sts>BOOK</Sts><BookgDt><Dt>2026-03-01</Dt></BookgDt><AddtlNtryInf>Refund</AddtlNtryInf></Ntry></Stmt></BkToCstmrStmt></Document>"
    )
}

#[test]
fn a_camt_statement_imports_at_once_and_what_is_none_says_so() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = account(&store, "Current account", "EUR")?;
    let accounts = AccountNotes::new(&store);
    let dir = tempfile::tempdir()?;
    let mut harness = dialog(&store, &elsewhere, &id);
    statement_file(&mut harness, &dir, ("camt.xml", &camt("EUR")))?;
    import(&mut harness, "en")?;
    assert!(!shows(&harness, "Import columns"));
    let added = accounts.transactions(&id)?;
    assert_eq!(added.len(), 1);
    assert_eq!(added[0].amount, 1000);
    assert_eq!(added[0].reference.as_deref(), Some("R1"));
    assert!(shows(&harness, "1 transaction imported"));

    statement_file(&mut harness, &dir, ("usd.xml", &camt("USD")))?;
    import(&mut harness, "en")?;
    assert!(shows(
        &harness,
        "Nothing imported: the statement is in USD, the account keeps EUR."
    ));
    statement_file(&mut harness, &dir, ("notes.txt", "Just a line of text"))?;
    import(&mut harness, "en")?;
    assert!(shows(
        &harness,
        "This file is no bank statement (CAMT or CSV)."
    ));
    harness.state_mut().set_statement_picker(Box::new(move |_| {
        Some(std::path::PathBuf::from("/nowhere/statement.csv"))
    }));
    import(&mut harness, "en")?;
    assert!(shows(&harness, "The file could not be read."));
    // Picked nothing: nothing imported.
    harness.state_mut().set_statement_picker(Box::new(|_| None));
    import(&mut harness, "en")?;
    assert_eq!(accounts.transactions(&id)?.len(), 1);
    Ok(())
}
