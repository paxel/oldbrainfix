// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use super::*;
use crate::account_notes::AccountNotes;
use crate::lan::{
    Joining, answer_sync, answer_sync_inviting, apply_answer, apply_answer_as, sync_request,
    sync_request_as,
};
use crate::schedule::Day;
use crate::shared::{AreaRole, Invite};
use crate::signing::{ImportReport, SigningKey};
use crate::store::tests::ticking;
use crate::{Notes, OwnProfile, PairedDevice, Places};
use chrono::Duration;

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;
type Made<T> = std::result::Result<T, Box<dyn std::error::Error>>;

/// One clock for every Device of a test, a second further at each
/// reading, so what was written later wins everywhere.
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

/// One LAN session, `joiner` asking `host`.
fn exchange(joiner: &Store, host: &Store, shared: bool) -> TestResult {
    let request = sync_request(
        joiner,
        &host.version_vector()?,
        "Phone",
        &host.device_id()?,
        "",
    )?;
    let (answer, _) = answer_sync(host, &request, "Desk")?.ok_or("an answer")?;
    if shared {
        apply_answer_as(joiner, &answer, true, None)?;
    } else {
        apply_answer(joiner, &answer)?;
    }
    Ok(())
}

fn remember(store: &Store, peer: &Store, shared: bool) -> TestResult {
    store.remember_device(&PairedDevice {
        id: peer.device_id()?,
        name: String::new(),
        fingerprint: String::new(),
        host: None,
        port: None,
        last_sync: store.now(),
        shared,
    })?;
    Ok(())
}

/// Ann's Household shared with Ben as a Member.
fn household() -> Made<(Store, Store)> {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let house = Places::new(&ann).add_area("Household")?;
    let area = ann.share(&house.id)?;
    let invite = Invite {
        area,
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
    remember(&ann, &ben, true)?;
    remember(&ben, &ann, true)?;
    Ok((ann, ben))
}

fn none() -> ShownWords {
    ShownWords::new()
}

fn german() -> ShownWords {
    [
        (TRANSFER_CATEGORY, "Umbuchung"),
        (keys::FOOD, "Lebensmittel"),
    ]
    .into_iter()
    .map(|(v, w)| (v.to_string(), w.to_string()))
    .collect()
}

fn values(categories: &AccountCategories) -> Made<Vec<String>> {
    Ok(categories
        .categories()?
        .into_iter()
        .map(|c| c.value)
        .collect())
}

fn stored(store: &Store) -> Made<Option<String>> {
    Ok(store.current(ENTITY, keys::CATEGORIES)?)
}

fn written(store: &Store) -> Made<usize> {
    Ok(store.all_entries()?.len())
}

fn named(value: &str, name: Option<&str>) -> AccountCategory {
    AccountCategory {
        value: value.to_string(),
        name: name.map(str::to_string),
    }
}

fn rule(payee: &str, category: &str) -> PayeeRule {
    PayeeRule {
        payee: payee.to_string(),
        category: category.to_string(),
    }
}

#[test]
fn the_list_is_the_starter_set_until_changed_and_writes_nothing() -> TestResult {
    let ann = device(1, "Ann")?;
    let categories = AccountCategories::new(&ann);
    assert_eq!(values(&categories)?, keys::STARTERS);
    assert!(categories.categories()?.iter().all(|c| c.name.is_none()));
    assert_eq!(stored(&ann)?, None);
    assert_eq!(categories.name_of(keys::FOOD, &none())?, "Food");
    assert_eq!(categories.name_of(keys::FOOD, &german())?, "Lebensmittel");
    // A built-in value the app holds no word for shows in English.
    assert_eq!(categories.name_of(keys::RENT, &german())?, "Rent");
    assert_eq!(categories.name_of(TRANSFER_CATEGORY, &none())?, "Transfer");
    // A value of nobody's list shows as it is.
    assert_eq!(categories.name_of("Pets", &german())?, "Pets");
    assert_eq!(
        categories.name_of("oldbrainfix.unknown", &none())?,
        "oldbrainfix.unknown"
    );
    Ok(())
}

#[test]
fn what_no_app_writes_reads_as_the_starter_set_or_is_skipped() -> TestResult {
    let starters: Vec<AccountCategory> = keys::STARTERS.iter().map(|v| named(v, None)).collect();
    for value in ["", "x", r#"{"value":"a"}"#, "7", "null", r#""[]""#] {
        assert_eq!(list_of(Some(value)), starters, "{value}");
    }
    assert_eq!(list_of(None), starters);
    assert!(list_of(Some("[]")).is_empty());
    let read = list_of(Some(
        r#"[1,"Pets",null,[],{},{"value":""},{"value":"  "},{"value":7},{"value":"a\nb"},{"value":"a\rb"},{"value":"oldbrainfix.transfer"},{"value":"Pets","name":"Animals"},{"value":"Pets","name":"Twice"},{"name":"No value"},{"value":"Car","name":""},{"value":"Bike","name":7},{"value":"Boat","name":"x\ny"},{"value":" Sea ","name":" Ship "}]"#,
    ));
    assert_eq!(
        read,
        vec![
            named("Pets", Some("Animals")),
            named("Car", None),
            named("Bike", None),
            named("Boat", None),
            named(" Sea ", Some(" Ship ")),
        ]
    );
    Ok(())
}

#[test]
fn emptied_it_stays_empty() -> TestResult {
    let ann = device(1, "Ann")?;
    let categories = AccountCategories::new(&ann);
    for value in keys::STARTERS {
        categories.remove_category(value)?;
    }
    assert!(values(&categories)?.is_empty());
    assert_eq!(stored(&ann)?.as_deref(), Some("[]"));
    Ok(())
}

#[test]
fn add_appends_the_name_as_typed_written_compactly() -> TestResult {
    let ann = device(1, "Ann")?;
    let categories = AccountCategories::new(&ann);
    categories.add_category(" Pets ", &none())?;
    let mut expected: Vec<String> = keys::STARTERS.iter().map(|v| v.to_string()).collect();
    expected.push("Pets".into());
    assert_eq!(values(&categories)?, expected);
    assert_eq!(
        stored(&ann)?.as_deref(),
        Some(
            r#"[{"value":"oldbrainfix.income"},{"value":"oldbrainfix.rent"},{"value":"oldbrainfix.food"},{"value":"oldbrainfix.transport"},{"value":"oldbrainfix.health"},{"value":"oldbrainfix.insurance"},{"value":"oldbrainfix.leisure"},{"value":"oldbrainfix.shopping"},{"value":"Pets"}]"#
        )
    );
    Ok(())
}

#[test]
fn add_is_refused_for_a_name_taken_empty_of_two_lines_or_built_in() -> TestResult {
    let ann = device(1, "Ann")?;
    let categories = AccountCategories::new(&ann);
    categories.add_category("Pets", &none())?;
    let before = written(&ann)?;
    for name in [
        "",
        "   ",
        "Two\nlines",
        "Two\rlines",
        "oldbrainfix.cats",
        "PETS",
        " food ",
        "TRANSFER ",
        "transfer",
    ] {
        assert!(!categories.may_add(name, &none())?, "{name}");
        assert!(categories.add_category(name, &none()).is_err(), "{name}");
    }
    assert_eq!(written(&ann)?, before);
    // Against the names the app shows: in German "Transfer" is free,
    // "Lebensmittel" taken.
    assert!(categories.may_add("Transfer", &german())?);
    assert!(!categories.may_add("lebensmittel", &german())?);
    assert!(!categories.may_add("Umbuchung", &german())?);
    assert!(categories.may_add("Food", &german())?);
    // A value the list holds under another name.
    categories.rename_category("Pets", "Animals", &none())?;
    assert!(!categories.may_add("Pets", &none())?);
    assert!(categories.may_add("pets", &none())?);
    Ok(())
}

#[test]
fn rename_names_a_value_and_its_transactions_show_the_new_name() -> TestResult {
    let ann = device(1, "Ann")?;
    let categories = AccountCategories::new(&ann);
    let account = Notes::new(&ann).capture("Giro", None, None)?.id;
    let accounts = AccountNotes::new(&ann);
    accounts.make(&account, "EUR")?;
    let bread = accounts.add(
        &account,
        Day::new(2026, 1, 1),
        -350,
        None,
        Some(keys::FOOD),
        None,
    )?;
    categories.rename_category(keys::FOOD, " Groceries ", &none())?;
    assert_eq!(
        categories.categories()?.get(2),
        Some(&named(keys::FOOD, Some("Groceries")))
    );
    assert!(
        stored(&ann)?
            .unwrap_or_default()
            .contains(r#"{"name":"Groceries","value":"oldbrainfix.food"}"#)
    );
    assert_eq!(
        accounts
            .transaction_by_id(&bread.id)?
            .and_then(|t| t.category),
        Some(keys::FOOD.to_string())
    );
    assert_eq!(categories.name_of(keys::FOOD, &none())?, "Groceries");
    assert_eq!(categories.name_of(keys::FOOD, &german())?, "Groceries");
    Ok(())
}

#[test]
fn rename_to_the_name_shown_writes_nothing_and_back_takes_the_name_off() -> TestResult {
    let ann = device(1, "Ann")?;
    let categories = AccountCategories::new(&ann);
    categories.rename_category(keys::FOOD, "Groceries", &none())?;
    let before = written(&ann)?;
    categories.rename_category(keys::FOOD, " Groceries", &none())?;
    assert_eq!(written(&ann)?, before);
    categories.rename_category(keys::FOOD, "Food", &none())?;
    assert_eq!(
        categories.categories()?.get(2),
        Some(&named(keys::FOOD, None))
    );
    assert!(
        stored(&ann)?
            .unwrap_or_default()
            .contains(r#"{"value":"oldbrainfix.food"}"#)
    );
    // The starter set's name in the app's language is no name either.
    categories.rename_category(keys::FOOD, "Lebensmittel", &german())?;
    assert_eq!(
        categories.categories()?.get(2),
        Some(&named(keys::FOOD, None))
    );
    // Renaming a built-in value to its own word, unrenamed, writes
    // nothing at all.
    let once = written(&ann)?;
    categories.rename_category(keys::RENT, "Rent", &none())?;
    assert_eq!(written(&ann)?, once);
    categories.add_category("Pets", &none())?;
    categories.rename_category("Pets", "Animals", &none())?;
    categories.rename_category("Pets", "Pets", &none())?;
    assert_eq!(categories.categories()?.last(), Some(&named("Pets", None)));
    // Another case of its own name is a new name.
    categories.rename_category("Pets", "pets", &none())?;
    assert_eq!(categories.name_of("Pets", &none())?, "pets");
    Ok(())
}

#[test]
fn rename_is_refused_against_the_other_names_and_for_transfer() -> TestResult {
    let ann = device(1, "Ann")?;
    let categories = AccountCategories::new(&ann);
    let before = written(&ann)?;
    for name in ["rent", "Transfer", "", "a\nb", "oldbrainfix.x"] {
        assert!(!categories.may_rename(keys::FOOD, name, &none())?, "{name}");
        assert!(
            categories
                .rename_category(keys::FOOD, name, &none())
                .is_err(),
            "{name}"
        );
    }
    assert!(
        categories
            .rename_category(TRANSFER_CATEGORY, "Moved", &none())
            .is_err()
    );
    assert!(
        categories
            .rename_category("Pets", "Animals", &none())
            .is_err()
    );
    assert_eq!(written(&ann)?, before);
    Ok(())
}

#[test]
fn remove_takes_the_value_out_with_its_payee_rules_in_one_batch() -> TestResult {
    let ann = device(1, "Ann")?;
    let categories = AccountCategories::new(&ann);
    categories.remember_category(Some("Bakery"), Some("Food"), &none())?;
    categories.remember_category(Some("Market"), Some("food"), &none())?;
    categories.remember_category(Some("Bus"), Some("Transport"), &none())?;
    let before = written(&ann)?;
    categories.remove_category(keys::FOOD)?;
    assert_eq!(written(&ann)?, before + 3);
    assert!(!values(&categories)?.iter().any(|v| v == keys::FOOD));
    assert_eq!(
        categories.payee_rules()?,
        vec![rule("bus", keys::TRANSPORT)]
    );
    assert_eq!(categories.category_for_payee("Bakery")?, None);
    // Its Transactions show it by the app's word still.
    assert_eq!(categories.name_of(keys::FOOD, &none())?, "Food");
    // Nothing for a value the list does not hold.
    categories.remove_category(keys::FOOD)?;
    categories.remove_category(TRANSFER_CATEGORY)?;
    assert_eq!(written(&ann)?, before + 3);
    // A removed category shows by its value as first typed.
    categories.add_category("Pets", &none())?;
    categories.rename_category("Pets", "Animals", &none())?;
    categories.remove_category("Pets")?;
    assert_eq!(categories.name_of("Pets", &none())?, "Pets");
    Ok(())
}

#[test]
fn what_a_transactions_form_types_turns_into_a_value() -> TestResult {
    let ann = device(1, "Ann")?;
    let categories = AccountCategories::new(&ann);
    categories.add_category("Pets", &none())?;
    categories.rename_category("Pets", "Animals", &none())?;
    categories.rename_category(keys::RENT, "Housing", &none())?;
    let value = |typed: &str, shown: &ShownWords| categories.category_value(typed, shown);
    assert_eq!(value("  ", &none())?, None);
    for (typed, shown, expected) in [
        (" transfer ", none(), TRANSFER_CATEGORY),
        ("oldbrainfix.transfer", none(), TRANSFER_CATEGORY),
        ("umbuchung", german(), TRANSFER_CATEGORY),
        ("Transfer", german(), "Transfer"),
        ("FOOD", none(), keys::FOOD),
        ("lebensmittel", german(), keys::FOOD),
        ("animals", none(), "Pets"),
        ("Housing", none(), keys::RENT),
        ("Rent", none(), "Rent"),
        (" Pets ", none(), "Pets"),
        (" Garden ", none(), "Garden"),
    ] {
        assert_eq!(value(typed, &shown)?.as_deref(), Some(expected), "{typed}");
    }
    Ok(())
}

#[test]
fn save_adds_a_new_category_and_learns_the_payees_rule() -> TestResult {
    let ann = device(1, "Ann")?;
    let categories = AccountCategories::new(&ann);
    categories.remember_category(Some("REWE "), Some(" Garden "), &none())?;
    assert_eq!(
        values(&categories)?.last().map(String::as_str),
        Some("Garden")
    );
    assert_eq!(categories.payee_rules()?, vec![rule("rewe", "Garden")]);
    assert_eq!(
        categories.category_for_payee("Rewe")?.as_deref(),
        Some("Garden")
    );
    assert_eq!(
        categories.category_for_payee(" rewe")?.as_deref(),
        Some("Garden")
    );
    let before = written(&ann)?;
    categories.remember_category(Some("Rewe"), Some("garden"), &none())?;
    assert_eq!(written(&ann)?, before);
    categories.remember_category(Some("rewe"), Some("Food"), &none())?;
    assert_eq!(
        categories.category_for_payee("REWE")?.as_deref(),
        Some(keys::FOOD)
    );
    assert_eq!(written(&ann)?, before + 1);
    // Without a category, the rule stays; without a payee, none.
    categories.remember_category(Some("Rewe"), Some(" "), &none())?;
    categories.remember_category(Some("Rewe"), None, &none())?;
    categories.remember_category(None, Some("Garden"), &none())?;
    assert_eq!(written(&ann)?, before + 1);
    assert_eq!(
        categories.category_for_payee("Rewe")?.as_deref(),
        Some(keys::FOOD)
    );
    // "Transfer" is learnt too, and never added to the list.
    categories.remember_category(Some("Savings"), Some("Transfer"), &none())?;
    assert_eq!(
        categories.category_for_payee("savings")?.as_deref(),
        Some(TRANSFER_CATEGORY)
    );
    assert!(!values(&categories)?.iter().any(|v| v == TRANSFER_CATEGORY));
    // What Add refuses is not added, and the rule is learnt still.
    categories.remember_category(Some("Odd"), Some("oldbrainfix.x"), &none())?;
    assert!(!values(&categories)?.iter().any(|v| v == "oldbrainfix.x"));
    assert_eq!(
        categories.category_for_payee("odd")?.as_deref(),
        Some("oldbrainfix.x")
    );
    assert!(
        categories
            .remember_category(Some("a\nb"), Some("Food"), &none())
            .is_err()
    );
    Ok(())
}

#[test]
fn a_rule_is_removed_and_the_same_again_writes_nothing() -> TestResult {
    let ann = device(1, "Ann")?;
    let categories = AccountCategories::new(&ann);
    categories.remember_category(Some("Bakery"), Some("Food"), &none())?;
    categories.remove_payee_rule(" BAKERY")?;
    assert!(categories.payee_rules()?.is_empty());
    let before = written(&ann)?;
    categories.remove_payee_rule("Bakery")?;
    assert_eq!(written(&ann)?, before);
    assert!(categories.remove_payee_rule("  ").is_err());
    Ok(())
}

#[test]
fn rules_read_in_code_unit_order_keys_as_written_and_empty_ones_left_out() -> TestResult {
    let ann = device(1, "Ann")?;
    let categories = AccountCategories::new(&ann);
    for payee in ["zoo", "Äpfel", "apple", "😀 cafe", "b"] {
        categories.set_payee_rule(payee, Some("Food"))?;
    }
    for (key, value) in [
        ("Upper", Some("Food")),
        (" padded", Some("Food")),
        ("", Some("Food")),
        ("empty", Some("")),
        ("blank", Some("  ")),
        ("lines", Some("a\nb")),
        ("gone", None),
    ] {
        ann.append(ENTITY, &keys::payee_rule(key), value, None)?;
    }
    let payees: Vec<String> = categories
        .payee_rules()?
        .into_iter()
        .map(|r| r.payee)
        .collect();
    assert_eq!(
        payees,
        [" padded", "Upper", "apple", "b", "zoo", "äpfel", "😀 cafe"]
    );
    assert_eq!(categories.category_for_payee("lines")?, None);
    assert_eq!(categories.category_for_payee("blank")?, None);
    Ok(())
}

#[test]
fn they_travel_between_own_devices() -> TestResult {
    let ann = device(1, "Ann")?;
    let desk = device(3, "Ann at the desk")?;
    exchange(&desk, &ann, false)?;
    remember(&ann, &desk, false)?;
    remember(&desk, &ann, false)?;
    let categories = AccountCategories::new(&ann);
    categories.add_category("Pets", &none())?;
    categories.remember_category(Some("Vet"), Some("Pets"), &none())?;
    exchange(&desk, &ann, false)?;
    let there = AccountCategories::new(&desk);
    assert_eq!(there.categories()?, categories.categories()?);
    assert_eq!(there.category_for_payee("VET")?.as_deref(), Some("Pets"));
    // Payees learnt apart are both kept; the list, the later one.
    there.remember_category(Some("Bus"), Some("Transport"), &none())?;
    there.rename_category("Pets", "Animals", &none())?;
    categories.remember_category(Some("Bakery"), Some("Food"), &none())?;
    exchange(&desk, &ann, false)?;
    let payees: Vec<String> = categories
        .payee_rules()?
        .into_iter()
        .map(|r| r.payee)
        .collect();
    assert_eq!(payees, ["bakery", "bus", "vet"]);
    assert_eq!(categories.name_of("Pets", &none())?, "Animals");
    Ok(())
}

#[test]
fn what_another_persons_device_wrote_counts_for_nothing() -> TestResult {
    let (ann, ben) = household()?;
    let categories = AccountCategories::new(&ann);
    categories.remember_category(Some("Bakery"), Some("Food"), &none())?;
    exchange(&ben, &ann, true)?;
    assert!(ben.logged_history(ENTITY)?.is_empty());
    // As a modified app would, later than Ann's: Ben slips a list and
    // rules into Ann's log.
    let forged = [
        ben.append(
            ENTITY,
            keys::CATEGORIES,
            Some(r#"[{"value":"Bens"}]"#),
            None,
        )?,
        ben.append(ENTITY, &keys::payee_rule("bakery"), Some("Bens"), None)?,
        ben.append(ENTITY, &keys::payee_rule("shop"), Some("Bens"), None)?,
    ];
    let wire: Vec<_> = forged.iter().map(Entry::wire).collect();
    let mut report = ImportReport::default();
    ann.apply_entries(&wire, &[], Some(&ben.device_id()?), &mut report)?;
    let all = ann.all_entries()?;
    assert!(forged.iter().all(|f| all.iter().any(|e| e.id() == f.id())));
    assert_eq!(values(&categories)?, keys::STARTERS);
    assert_eq!(
        categories.category_for_payee("Bakery")?.as_deref(),
        Some(keys::FOOD)
    );
    assert_eq!(categories.category_for_payee("Shop")?, None);
    assert_eq!(categories.payee_rules()?, vec![rule("bakery", keys::FOOD)]);
    Ok(())
}
