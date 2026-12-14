// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use super::*;
use crate::lan::{
    Joining, answer_sync, answer_sync_inviting, apply_answer_as, sync_request, sync_request_as,
};
use crate::shared::{AreaRole, Invite};
use crate::signing::SigningKey;
use crate::store::tests::ticking;
use crate::{Checklists, Entry, OwnProfile, Places};
use chrono::Duration;
use serde_json::{Value, json};

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;
type Made<T> = std::result::Result<T, Box<dyn std::error::Error>>;

/// One clock for every Device of a test, a second further at each
/// reading, so what was written later wins everywhere.
static TICKS: std::sync::atomic::AtomicI64 = std::sync::atomic::AtomicI64::new(0);

/// A Device of the user's own, on the test's one clock.
fn clocked(seed: u8) -> Made<Store> {
    let start = ticking()();
    let clock: crate::Clock = Box::new(move || {
        let n = TICKS.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
        start + Duration::seconds(n)
    });
    Ok(Store::in_memory(clock, move || {
        Ok(SigningKey::from_seed([seed; 32]))
    })?)
}

fn device(seed: u8, name: &str) -> Made<Store> {
    let store = clocked(seed)?;
    OwnProfile::new(&store).apply_defaults(name, None)?;
    Ok(store)
}

fn day(y: i64, m: i64, d: i64) -> Day {
    Day::new(y, m, d)
}

/// A new Note of `text` made an Account in `currency`.
fn account(store: &Store, text: &str, currency: &str, place: Option<&str>) -> Made<String> {
    let id = Notes::new(store).capture(text, place, None)?.id;
    AccountNotes::new(store).make(&id, currency)?;
    Ok(id)
}

/// One LAN session, `joiner` asking `host`, between two people.
fn exchange(joiner: &Store, host: &Store) -> TestResult {
    let request = sync_request(
        joiner,
        &host.version_vector()?,
        "Phone",
        &host.device_id()?,
        "",
    )?;
    let (answer, _) = answer_sync(host, &request, "Desk")?.ok_or("an answer")?;
    apply_answer_as(joiner, &answer, true, None)?;
    Ok(())
}

/// Ann's Household shared with Ben as a Member.
fn household() -> Made<(Store, Store, String)> {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let house = Places::new(&ann).add_area("Household")?;
    let area = ann.share(&house.id)?;
    let invite = Invite {
        area: area.clone(),
        role: AreaRole::Member,
    };
    let request = sync_request_as(
        &ben,
        &ann.version_vector()?,
        "Phone",
        &ann.device_id()?,
        "",
        Joining::Invited,
    )?;
    let (answer, _) =
        answer_sync_inviting(&ann, &request, "Desk", Some(&invite))?.ok_or("an answer")?;
    apply_answer_as(&ben, &answer, true, None)?;
    for (store, peer) in [(&ann, &ben), (&ben, &ann)] {
        store.remember_device(&crate::PairedDevice {
            id: peer.device_id()?,
            name: String::new(),
            fingerprint: String::new(),
            host: None,
            port: None,
            last_sync: store.now(),
            shared: true,
        })?;
    }
    Ok((ann, ben, area))
}

#[test]
fn currencies_are_three_letters_each_with_its_decimals() {
    use account_currencies::{code_of, decimals, for_region, is_code};
    assert!(is_code(Some("EUR")));
    for code in [
        Some("eur"),
        Some("EU"),
        Some("EURO"),
        Some("E1R"),
        Some(""),
        None,
    ] {
        assert!(!is_code(code), "{code:?}");
    }
    assert_eq!(code_of(" chf ").as_deref(), Some("CHF"));
    assert_eq!(code_of("ch"), None);
    assert_eq!(code_of("çhf"), None);
    assert_eq!(
        [
            decimals(Some("EUR")),
            decimals(Some("JPY")),
            decimals(Some("KWD"))
        ],
        [2, 0, 3]
    );
    assert_eq!(
        [decimals(Some("UYW")), decimals(Some("XYZ")), decimals(None)],
        [4, 2, 2]
    );
    assert_eq!(for_region("DE"), Some("EUR"));
    assert_eq!(for_region("ch"), Some("CHF"));
    assert_eq!(for_region("AQ"), None);
    assert_eq!(for_region("DEU"), None);
    assert_eq!(for_region(""), None);
}

#[test]
fn an_amount_shows_with_its_currencys_decimals() {
    assert_eq!(format_amount(123_450, Some("EUR"), "."), "1234.50");
    assert_eq!(format_amount(-5, Some("EUR"), "."), "-0.05");
    assert_eq!(format_amount(0, Some("EUR"), "."), "0.00");
    assert_eq!(format_amount(1250, Some("EUR"), ","), "12,50");
    assert_eq!(format_amount(-1234, Some("JPY"), "."), "-1234");
    assert_eq!(format_amount(1234, Some("KWD"), "."), "1.234");
    assert_eq!(format_amount(12345, Some("CLF"), "."), "1.2345");
    assert_eq!(format_amount(7, None, "."), "0.07");
    assert_eq!(
        format_amount(i64::MIN, Some("EUR"), "."),
        "-92233720368547758.08"
    );
    assert_eq!(
        format_amount(i64::MAX, Some("JPY"), "."),
        "9223372036854775807"
    );
}

#[test]
fn an_amount_is_read_as_typed_up_to_its_currencys_decimals() {
    let eur = Some("EUR");
    assert_eq!(parse_amount("12,5", eur), Some(1250));
    assert_eq!(parse_amount("12,5", Some("JPY")), None);
    assert_eq!(parse_amount(" -3.75 ", eur), Some(-375));
    assert_eq!(parse_amount("+5", eur), Some(500));
    assert_eq!(parse_amount("007", eur), Some(700));
    assert_eq!(parse_amount("-0", eur), Some(0));
    assert_eq!(parse_amount("1.234", Some("KWD")), Some(1234));
    assert_eq!(parse_amount("1.2345", Some("KWD")), None);
    assert_eq!(parse_amount("12", None), Some(1200));
    for typed in ["1.", ".5", "1.234,56", "1 234", "", "-", "1e3", "+-1", "１"] {
        assert_eq!(parse_amount(typed, eur), None, "{typed}");
    }
    assert_eq!(parse_amount("10000000000000", eur), Some(MAX_AMOUNT));
    assert_eq!(parse_amount("-10000000000000", eur), Some(-MAX_AMOUNT));
    assert_eq!(parse_amount("10000000000000.01", eur), None);
    assert_eq!(parse_amount("1000000000000001", Some("JPY")), None);
    assert_eq!(parse_amount(&"9".repeat(40), eur), None);
}

#[test]
fn an_amount_is_read_from_the_log_only_in_its_one_form() {
    assert_eq!(amount_of(Some("0")), Some(0));
    assert_eq!(amount_of(Some("-1250")), Some(-1250));
    assert_eq!(amount_of(Some("1000000000000000")), Some(MAX_AMOUNT));
    for value in ["+5", "01", "-0", "1.0", "1000000000000001", " 5", "", "-"] {
        assert_eq!(amount_of(Some(value)), None, "{value}");
    }
    assert_eq!(amount_of(Some(&"9".repeat(30))), None);
    assert_eq!(amount_of(None), None);
}

#[test]
fn sums_are_held_at_the_64_bit_limits() {
    assert_eq!(sum_held([i64::MAX, 1]), i64::MAX);
    assert_eq!(sum_held([i64::MIN, -1]), i64::MIN);
    assert_eq!(sum_held([i64::MAX, i64::MAX, -5]), i64::MAX - 5);
    assert_eq!(sum_held([]), 0);
}

#[test]
fn a_plain_note_becomes_an_account_in_one_batch_and_stays_one() -> TestResult {
    let store = device(1, "Ann")?;
    let accounts = AccountNotes::new(&store);
    let note = Notes::new(&store)
        .capture("Giro\nThe current account", None, None)?
        .id;
    assert!(accounts.may_make(&note)?);
    let before = store.all_entries()?.len();
    accounts.make(&note, "EUR")?;
    let written: Vec<String> = store.all_entries()?[before..]
        .iter()
        .map(|e| e.field.clone())
        .collect();
    assert_eq!(
        written,
        [checklist_keys::KIND, keys::CURRENCY, note_keys::SPAWNED]
    );
    assert_eq!(NoteKind::of(&store, &note)?, NoteKind::Account);
    assert_eq!(
        accounts.by_note(&note)?.and_then(|a| a.currency).as_deref(),
        Some("EUR")
    );
    // An Account stays an Account.
    assert!(!accounts.may_make(&note)?);
    assert!(!crate::person_notes::PersonNotes::new(&store).may_make(&note)?);
    assert!(Checklists::new(&store).make(&note).is_err());
    assert!(crate::logins::Logins::new(&store).make(&note).is_err());
    assert!(
        Tallies::new(&store)
            .add_field(&note, "x", "km", None, None)
            .is_err()
    );
    assert_eq!(NoteKind::of(&store, &note)?, NoteKind::Account);
    // Refused: another currency, and what is no Plain Note.
    let plain = Notes::new(&store).capture("Cash", None, None)?.id;
    assert!(accounts.make(&plain, "eur").is_err());
    assert!(accounts.make(&note, "EUR").is_err());
    assert!(!Notes::new(&store).kind_merges(&note)?);
    let other = account(&store, "Giro", "EUR", None)?;
    assert!(!Notes::new(&store).may_merge_into(&note, &other)?);
    Ok(())
}

#[test]
fn transactions_are_added_changed_removed_and_brought_back() -> TestResult {
    let store = device(1, "Ann")?;
    let accounts = AccountNotes::new(&store);
    let giro = account(&store, "Giro", "EUR", None)?;
    let t = accounts.add(
        &giro,
        day(2026, 3, 2),
        -1250,
        Some("  Bakery "),
        Some("Food"),
        Some(""),
    )?;
    assert!(t.id.starts_with(transaction_keys::PREFIX));
    assert_eq!(
        (t.payee.as_deref(), t.category.as_deref(), t.text.as_deref()),
        (Some("Bakery"), Some("Food"), None)
    );
    assert_eq!(accounts.balance(&giro)?, -1250);
    let before = store.all_entries()?.len();
    accounts.edit_transaction(
        &t.id,
        day(2026, 3, 2),
        -1350,
        Some("Bakery"),
        Some("Food"),
        Some("Cake"),
    )?;
    let written: Vec<String> = store.all_entries()?[before..]
        .iter()
        .map(|e| e.field.clone())
        .collect();
    assert_eq!(written, [transaction_keys::AMOUNT, transaction_keys::TEXT]);
    accounts.trash_transaction(&t.id)?;
    assert!(accounts.transactions(&giro)?.is_empty());
    assert!(!accounts.may_change_transaction(&t.id)?);
    assert!(accounts.trash_transaction(&t.id).is_err());
    accounts.restore_transaction(&t.id)?;
    assert_eq!(accounts.balance(&giro)?, -1350);
    assert!(accounts.restore_transaction(&t.id).is_err());
    // Refused: no Account, beyond 10^15, more than one line.
    let plain = Notes::new(&store).capture("Plain", None, None)?.id;
    assert!(
        accounts
            .add(&plain, day(2026, 1, 1), 1, None, None, None)
            .is_err()
    );
    assert!(
        accounts
            .add(&giro, day(2026, 1, 1), MAX_AMOUNT + 1, None, None, None)
            .is_err()
    );
    assert!(
        accounts
            .add(&giro, day(2026, 1, 1), 1, Some("a\nb"), None, None)
            .is_err()
    );
    Ok(())
}

#[test]
fn transactions_list_newest_first_and_sum_to_months() -> TestResult {
    let store = device(1, "Ann")?;
    let accounts = AccountNotes::new(&store);
    let giro = account(&store, "Giro", "EUR", None)?;
    let add = |d: Day, amount: i64, category: Option<&str>| {
        accounts.add(&giro, d, amount, None, category, None)
    };
    let a = add(day(2026, 1, 5), 1, None)?;
    let b = add(day(2026, 1, 9), 2, None)?;
    let c = add(day(2026, 1, 5), 3, None)?;
    let at = Some(store.now() + Duration::days(400));
    for id in ["transaction:x1", "transaction:x2"] {
        store.append(id, transaction_keys::TYPE, Some("transaction"), at)?;
        store.append(id, transaction_keys::NOTE, Some(&giro), at)?;
        store.append(id, transaction_keys::DATE, Some("2026-01-05"), at)?;
        store.append(id, transaction_keys::AMOUNT, Some("4"), at)?;
    }
    // Not read: no day there is, an amount in no form of the log.
    for (id, date, amount) in [
        ("transaction:y1", "2026-02-30", "1"),
        ("transaction:y2", "2026-01-05", "+1"),
    ] {
        store.append(id, transaction_keys::TYPE, Some("transaction"), None)?;
        store.append(id, transaction_keys::NOTE, Some(&giro), None)?;
        store.append(id, transaction_keys::DATE, Some(date), None)?;
        store.append(id, transaction_keys::AMOUNT, Some(amount), None)?;
    }
    let ids: Vec<String> = accounts
        .transactions(&giro)?
        .into_iter()
        .map(|t| t.id)
        .collect();
    assert_eq!(
        ids,
        [
            b.id,
            "transaction:x2".into(),
            "transaction:x1".into(),
            c.id,
            a.id
        ]
    );

    let book = account(&store, "Book", "EUR", None)?;
    let add = |d: Day, amount: i64, category: Option<&str>| {
        accounts.add(&book, d, amount, None, category, None)
    };
    let transfer = Some(keys::TRANSFER_CATEGORY);
    add(day(2026, 1, 1), 300_000, Some("Salary"))?;
    add(day(2026, 1, 3), -4520, Some("Food"))?;
    add(day(2026, 1, 4), -1000, Some("Food"))?;
    add(day(2026, 1, 5), -50_000, transfer)?;
    add(day(2026, 1, 6), -700, None)?;
    add(day(2026, 1, 7), 2000, Some("🍎"))?;
    add(day(2026, 1, 8), 100, Some("\u{FF21}"))?;
    add(day(2026, 2, 1), 10_000, transfer)?;
    add(day(2026, 2, 2), -999, Some("Food"))?;
    assert_eq!(
        accounts.balance(&book)?,
        300_000 - 4520 - 1000 - 50_000 - 700 + 2000 + 100 + 10_000 - 999
    );
    let months = accounts.months(&book, None, None)?;
    let [feb, jan] = &months[..] else {
        return Err("two months".into());
    };
    assert_eq!(
        (feb.month.as_str(), feb.income, feb.spending),
        ("2026-02", 0, -999)
    );
    assert_eq!(
        (jan.month.as_str(), jan.income, jan.spending),
        ("2026-01", 302_100, -6220)
    );
    // By the stored value in UTF-16 code-unit order, none first.
    let names: Vec<&str> = jan.categories.iter().map(|(c, _)| c.as_str()).collect();
    assert_eq!(
        names,
        [
            "",
            "Food",
            "Salary",
            keys::TRANSFER_CATEGORY,
            "🍎",
            "\u{FF21}"
        ]
    );
    let some = accounts.months(&book, Some(day(2026, 1, 7)), Some(day(2026, 2, 1)))?;
    let read: Vec<(&str, i64, usize)> = some
        .iter()
        .map(|m| (m.month.as_str(), m.income, m.categories.len()))
        .collect();
    assert_eq!(read, [("2026-02", 0, 1), ("2026-01", 2100, 2)]);
    Ok(())
}

#[test]
fn totals_add_up_per_currency() -> TestResult {
    let store = device(1, "Ann")?;
    let accounts = AccountNotes::new(&store);
    let giro = account(&store, "Giro", "EUR", None)?;
    let savings = account(&store, "Savings", "EUR", None)?;
    let franc = account(&store, "Franken", "CHF", None)?;
    let odd = account(&store, "Odd", "EUR", None)?;
    store.append(&odd, keys::CURRENCY, Some(""), None)?;
    let plain = Notes::new(&store).capture("Plain", None, None)?.id;
    let d = day(2026, 1, 1);
    accounts.add(&giro, d, 1000, None, None, None)?;
    accounts.add(&savings, d, 500, None, None, None)?;
    accounts.add(&franc, d, 800, None, None, None)?;
    accounts.add(&odd, d, 7, None, None, None)?;
    Notes::new(&store).trash(&savings)?;
    let mut listed = vec![giro.clone(), franc.clone(), odd.clone()];
    listed.sort();
    assert_eq!(accounts.accounts()?, listed);
    let totals: Vec<(String, i64)> = accounts
        .totals([&giro, &savings, &franc, &odd, &giro, &plain].map(String::as_str))?
        .into_iter()
        .map(|t| (t.currency, t.balance))
        .collect();
    assert_eq!(
        totals,
        [
            ("".to_string(), 7),
            ("CHF".into(), 800),
            ("EUR".into(), 1500)
        ]
    );
    Ok(())
}

#[test]
fn a_transaction_lies_in_its_accounts_area_and_is_sealed_so() -> TestResult {
    let (ann, _ben, area) = household()?;
    let giro = account(&ann, "Giro", "EUR", Some(&area))?;
    let t = AccountNotes::new(&ann).add(&giro, day(2026, 1, 1), 1, None, None, None)?;
    assert_eq!(ann.scope_of(&t.id)?, area);
    ann.ensure_area_keys()?;
    assert_eq!(ann.sealing_key(&t.id)?.map(|k| k.scope), Some(area));
    Ok(())
}

#[test]
fn anyone_adds_and_only_its_author_or_a_manager_changes_one() -> TestResult {
    let (ann, ben, area) = household()?;
    let giro = account(&ann, "Giro", "EUR", Some(&area))?;
    let own = AccountNotes::new(&ann).add(&giro, day(2026, 1, 1), -100, None, None, None)?;
    exchange(&ben, &ann)?;
    let his = AccountNotes::new(&ben);
    assert!(his.may_add_to(&giro)?);
    assert!(!his.may_change_transaction(&own.id)?);
    assert!(his.trash_transaction(&own.id).is_err());
    let added = his.add(&giro, day(2026, 1, 2), -50, None, None, None)?;
    assert!(his.may_change_transaction(&added.id)?);
    // Nor does he pick a version of a Conflict on hers.
    let ty = transaction_keys::TYPE_TRANSACTION;
    assert!(!ben.may_resolve(&own.id, ty)?);
    assert!(ben.may_resolve(&added.id, ty)?);
    // As a modified app would.
    let forged = ben.append(&own.id, transaction_keys::AMOUNT, Some("-1"), None)?;
    exchange(&ben, &ann)?;
    let held: Vec<String> = ann.all_entries()?.iter().map(Entry::id).collect();
    assert!(held.contains(&forged.id()));
    let accounts = AccountNotes::new(&ann);
    assert_eq!(
        accounts.transaction_by_id(&own.id)?.map(|t| t.amount),
        Some(-100)
    );
    assert_eq!(accounts.balance(&giro)?, -150);
    assert!(accounts.may_change_transaction(&added.id)?);
    Ok(())
}

#[test]
fn transactions_written_before_the_account_was_filed_in_go_along() -> TestResult {
    let (ann, ben, area) = household()?;
    let giro = account(&ann, "Giro", "EUR", None)?;
    let t = AccountNotes::new(&ann).add(&giro, day(2026, 1, 1), 42, None, None, None)?;
    // Written in the Area since, so Ben's vector passes the entry.
    Notes::new(&ann).capture("Milk", Some(&area), None)?;
    exchange(&ben, &ann)?;
    assert_eq!(AccountNotes::new(&ben).transaction_by_id(&t.id)?, None);
    Notes::new(&ann).file(&giro, &area)?;
    exchange(&ben, &ann)?;
    assert_eq!(AccountNotes::new(&ben).balance(&giro)?, 42);
    Ok(())
}

#[test]
fn an_account_hidden_from_ai_is_never_read() -> TestResult {
    let store = device(1, "Ann")?;
    let giro = account(&store, "Giro", "EUR", None)?;
    let t = AccountNotes::new(&store).add(&giro, day(2026, 1, 1), 1, None, None, None)?;
    let wall = |at: DateTime<Utc>| at.naive_utc();
    let read = store.read_tool("read_transactions", &json!({"note": giro}), &wall);
    assert!(!read.is_error, "{read:?}");
    store.set_hidden_from_ai(&giro, true)?;
    assert!(
        store
            .for_ai(|| store.current_fields(&t.id))?
            .iter()
            .next()
            .is_none()
    );
    assert_eq!(
        store.for_ai(|| AccountNotes::new(&store).transaction_by_id(&t.id))?,
        None
    );
    assert!(
        store
            .read_tool("read_transactions", &json!({"note": giro}), &wall)
            .is_error
    );
    assert!(
        store
            .read_tool("read_note", &json!({"id": giro}), &wall)
            .is_error
    );
    Ok(())
}

#[test]
fn ask_reads_an_account_and_its_transactions_with_their_sums() -> TestResult {
    use crate::ai_tools::ToolContent;
    let store = device(1, "Ann")?;
    let accounts = AccountNotes::new(&store);
    let giro = account(&store, "Giro\nThe current account", "EUR", None)?;
    accounts.add(
        &giro,
        day(2026, 1, 3),
        -4520,
        Some("Market"),
        Some("Food"),
        None,
    )?;
    accounts.add(
        &giro,
        day(2026, 1, 5),
        -50_000,
        None,
        Some(keys::TRANSFER_CATEGORY),
        None,
    )?;
    accounts.add(&giro, day(2026, 1, 1), 300_000, None, None, None)?;
    let wall = |at: DateTime<Utc>| at.naive_utc();
    let json_of = |out: crate::ai_tools::ToolOutput| -> Made<Value> {
        let text: String = out
            .content
            .iter()
            .filter_map(|c| match c {
                ToolContent::Text(t) => Some(t.as_str()),
                ToolContent::Jpeg(_) => None,
            })
            .collect();
        Ok(serde_json::from_str(&text)?)
    };
    let note = json_of(store.read_tool("read_note", &json!({"id": giro}), &wall))?;
    assert_eq!(note["kind"], "account");
    assert_eq!(
        note["account"],
        json!({"balance": "2454.80", "currency": "EUR", "transactions": 3})
    );
    let read = json_of(store.read_tool(
        "read_transactions",
        &json!({"note": giro, "from": "2026-01-02"}),
        &wall,
    ))?;
    assert_eq!(read["found"], 2);
    assert_eq!(
        read["months"],
        json!([{
            "categories": [
                {"category": "Food", "sum": "-45.20", "transfer": false},
                {"category": null, "sum": "-500.00", "transfer": true},
            ],
            "income": "0.00",
            "month": "2026-01",
            "spending": "-45.20",
        }])
    );
    assert_eq!(read["transactions"][0]["transfer"], true);
    assert_eq!(read["transactions"][1]["amount"], "-45.20");
    Ok(())
}

#[test]
fn two_texts_of_one_transaction_are_a_conflict_picked_like_a_texts() -> TestResult {
    use crate::checklists::tests::send;
    let phone = clocked(1)?;
    let desk = clocked(2)?;
    let giro = Notes::new(&phone).capture("Giro", None, None)?.id;
    AccountNotes::new(&phone).make(&giro, "EUR")?;
    let paid =
        AccountNotes::new(&phone).add(&giro, day(2026, 3, 2), -350, None, None, Some("Bread"))?;
    send(&phone, &desk)?;
    let edit = |store: &Store, text: &str| {
        AccountNotes::new(store).edit_transaction(
            &paid.id,
            paid.date,
            paid.amount,
            None,
            None,
            Some(text),
        )
    };
    edit(&phone, "Rye bread")?;
    edit(&desk, "Spelt bread")?;
    send(&phone, &desk)?;
    send(&desk, &phone)?;
    let conflicts = desk.conflicts()?;
    assert_eq!(conflicts.len(), 1);
    let conflict = &conflicts[0];
    assert_eq!(conflict.entity, paid.id);
    assert_eq!(conflict.unit, note_keys::TEXT);
    assert_eq!(conflict.entity_type, transaction_keys::TYPE_TRANSACTION);
    assert!(conflict.resolvable());
    assert!(desk.may_resolve(&paid.id, &conflict.entity_type)?);
    let picked = conflict.versions[1].text().text;
    desk.resolve_conflict(conflict, &conflict.versions[1])?;
    send(&desk, &phone)?;
    assert!(phone.conflicts()?.is_empty());
    let text = |store: &Store| -> Made<Option<String>> {
        Ok(AccountNotes::new(store)
            .transaction_by_id(&paid.id)?
            .and_then(|t| t.text))
    };
    assert_eq!(text(&phone)?, Some(picked));
    assert_eq!(text(&desk)?, text(&phone)?);
    Ok(())
}

#[test]
fn an_ai_task_adds_no_transaction_to_an_account_of_an_area_left() -> TestResult {
    let (ann, ben, area) = household()?;
    let giro = account(&ann, "Giro", "EUR", Some(&area))?;
    exchange(&ben, &ann)?;
    ben.leave_area(&area)?;
    let task = ben.open_ai_task()?;
    let id = format!("{}left", transaction_keys::PREFIX);
    let drafted = ben.drafting(&task, || {
        for (field, value) in [
            (transaction_keys::TYPE, transaction_keys::TYPE_TRANSACTION),
            (transaction_keys::NOTE, giro.as_str()),
            (transaction_keys::DATE, "2026-01-01"),
            (transaction_keys::AMOUNT, "-1"),
        ] {
            ben.append(&id, field, Some(value), None)?;
        }
        Ok(())
    });
    assert!(drafted.is_err());
    assert!(ben.ai_review(&task)?.is_empty());
    Ok(())
}

#[test]
fn an_account_goes_into_a_pack_as_a_plain_note_of_its_name_and_description() -> TestResult {
    let store = device(1, "Ann")?;
    let area = Places::new(&store).add_area("Money")?.id;
    let giro = account(&store, "Giro\nAt the bank", "EUR", Some(&area))?;
    AccountNotes::new(&store).add(
        &giro,
        day(2026, 1, 1),
        -7777,
        Some("Secret payee"),
        None,
        None,
    )?;
    let pack = store.pack_of(&area, &std::collections::HashSet::new())?;
    let [note] = &pack.notes[..] else {
        return Err("one Note".into());
    };
    assert_eq!(note.kind(), NoteKind::Plain);
    assert_eq!(note.text, "Giro\nAt the bank");
    let file: Value = serde_json::from_slice(&store.write_pack(&pack, &pack.all_keys(), false)?)?;
    let payload = file["pack"].as_str().ok_or("a payload")?;
    let kind = format!("\"{}", keys::ACCOUNT);
    for leak in [
        "7777",
        "Secret payee",
        keys::CURRENCY,
        transaction_keys::PREFIX,
        kind.as_str(),
    ] {
        assert!(!payload.contains(leak), "{leak}");
    }
    Ok(())
}

#[test]
fn the_months_of_several_accounts_add_up_with_the_most_spent_on() -> TestResult {
    let store = device(1, "Ann")?;
    let accounts = AccountNotes::new(&store);
    let giro = account(&store, "Giro", "EUR", None)?;
    let cash = account(&store, "Cash", "EUR", None)?;
    let franc = account(&store, "Franken", "CHF", None)?;
    let plain = Notes::new(&store).capture("Plain", None, None)?.id;
    let add = |id: &str, d: Day, amount: i64, category: Option<&str>| {
        accounts.add(id, d, amount, None, category, None)
    };
    let transfer = Some(keys::TRANSFER_CATEGORY);
    add(&giro, day(2026, 3, 1), 300_000, Some("Salary"))?;
    add(&giro, day(2026, 3, 2), -4520, Some("Food"))?;
    add(&cash, day(2026, 3, 3), -1000, Some("Food"))?;
    add(&giro, day(2026, 3, 4), -50_000, transfer)?;
    add(&cash, day(2026, 3, 4), 50_000, transfer)?;
    add(&giro, day(2026, 3, 5), -9000, None)?;
    add(&giro, day(2026, 3, 6), -800, Some("Rent"))?;
    add(&cash, day(2026, 3, 7), -800, Some("Bus"))?;
    add(&cash, day(2026, 3, 8), -300, Some("Toys"))?;
    add(&giro, day(2026, 3, 9), 2000, Some("Gifts"))?;
    add(&giro, day(2026, 3, 31), -100, Some("Gifts"))?;
    // Other months count not.
    add(&giro, day(2026, 2, 28), -99_999, Some("Old"))?;
    add(&giro, day(2026, 4, 1), -99_999, Some("New"))?;
    let trashed = add(&cash, day(2026, 3, 9), -7, None)?;
    accounts.trash_transaction(&trashed.id)?;
    add(&franc, day(2026, 2, 1), -100, Some("Food"))?;
    let totals = accounts.month_totals(
        [&giro, &cash, &giro, &franc, &plain].map(String::as_str),
        day(2026, 3, 15),
    )?;
    type Read<'a> = (&'a str, i64, i64, i64, Vec<(&'a str, i64)>);
    let read: Vec<Read> = totals
        .iter()
        .map(|t| {
            (
                t.currency.as_str(),
                t.income,
                t.spending,
                t.left(),
                t.most_spent.iter().map(|(c, s)| (c.as_str(), *s)).collect(),
            )
        })
        .collect();
    assert_eq!(
        read,
        [
            ("CHF", 0, 0, 0, vec![]),
            (
                "EUR",
                302_000,
                -16_520,
                285_480,
                vec![("Food", -5520), ("Bus", -800), ("Rent", -800)]
            ),
        ]
    );
    Ok(())
}
