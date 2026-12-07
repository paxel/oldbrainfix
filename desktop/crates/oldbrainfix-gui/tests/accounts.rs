//! Accounts on the desktop (obf-1245), driven headless by egui_kittest:
//! the kind badge makes a plain Note an Account in the currency asked,
//! the region's first, and Cancel leaves it plain; an Account's badge
//! offers no other kind; a Transaction is added, edited and deleted on
//! its form, Ctrl+Z bringing it back; the balance and the months show
//! with the decimal sign of the app's language; "All accounts" adds the
//! balances per currency while more than one Account is listed; a
//! compact card says the balance; an Account has no Merge into….

use oldbrainfix_gui::app::open_note_groups;
use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, Utc};
use egui::Modifiers;
use egui::accesskit::Role;
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::account_notes::{AccountNotes, keys};
use oldbrainfix_core::{Day, Notes, OwnProfile, Places, SigningKey, Store};
use oldbrainfix_gui::{App, Selection};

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
    assert_eq!(first.category.as_deref(), Some("Food"));
    assert_eq!(first.text.as_deref(), Some("Rolls"));
    assert!(!shows(&harness, "New transaction"));
    assert!(shows(&harness, "Balance -12.50 EUR"));
    assert!(shows(&harness, "-12.50 EUR"));

    // Its row opens it: Received, a day back, in "Transfer".
    click_holding(&mut harness, "Bakery")?;
    assert!(shows(&harness, "Transaction"));
    assert_eq!(value_of(&harness, "Amount").as_deref(), Some("12.50"));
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
