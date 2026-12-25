//! Bank accounts on the desktop (obf-1363, ADR 0092), driven headless by
//! egui_kittest: "Add bank account…" of a Person asks "New bank account",
//! its holder ready with the Person's name, marks an IBAN whose check
//! fails and makes the Account all the same, not Mine and without a
//! currency, held by the Person; every field empty is refused and said.
//! The Person lists it with its IBAN in groups of four, the copy button
//! copying it without spaces; a click opens it. The Account's page shows
//! its bank details, Mine and "Held by"; Mine off takes an Account out of
//! Finances but not out of All Notes; "Currency" gives a held one its
//! currency once. A Relation Holds reads "Holds" from the Person and
//! "Held by" from the Account, and Relate to… offers it.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing,
    clippy::arithmetic_side_effects,
    clippy::string_slice
)]

mod rail;
use oldbrainfix_gui::app::open_note_groups;
use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, Utc};
use egui::accesskit::Role;
use egui::{Modifiers, OutputCommand};
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::account_notes::{AccountDetails, AccountNotes};
use oldbrainfix_core::person_notes::PersonNotes;
use oldbrainfix_core::relations::{Relations, kinds};
use oldbrainfix_core::{Notes, OwnProfile, Places, SigningKey, Store};
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// The IBAN that brought obf-1363, compact, and in groups of four.
const IBAN: &str = "DE89370400440532013000";
const GROUPED: &str = "DE89 3704 0044 0532 0130 00";
const INVALID: &str = "Check this IBAN: its check digits do not match.";

/// A store on a clock that moves a microsecond per read, with the Area
/// Elsewhere, which none of the Notes is in: the store and the Area.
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

/// The window over `store` in English showing `selection`, in the region
/// DE.
fn window(store: &Arc<Store>, selection: Selection) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), "en");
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

/// The Note dialog open on `note` over a list that does not show it.
fn dialog(store: &Arc<Store>, elsewhere: &str, note: &str) -> Harness<'static, App> {
    let mut harness = window(store, Selection::Place(elsewhere.to_string()));
    harness.state_mut().select_note(note);
    harness.run();
    harness
}

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label(label).next().is_some()
}

fn has(harness: &Harness<'_, App>, role: Role, label: &str) -> bool {
    harness
        .query_all_by_role_and_label(role, label)
        .next()
        .is_some()
}

/// A screen reader's click on the last widget of `role` labelled
/// `label`: a dialog's, drawn over the window's of the same name.
fn click(harness: &mut Harness<'_, App>, role: Role, label: &str) -> TestResult {
    harness
        .query_all_by_role_and_label(role, label)
        .last()
        .ok_or(format!("no {role:?} {label:?}"))?
        .click_accesskit();
    harness.run();
    Ok(())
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
    harness.key_press(egui::Key::Backspace);
    if !text.is_empty() {
        harness.get_by(|n| n.is_focused()).type_text(text);
    }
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

/// What the frames from now on copy.
fn copied(harness: &mut Harness<'_, App>) -> String {
    let mut copied = String::new();
    for _ in 0..4 {
        harness.step();
        for command in &harness.output().platform_output.commands {
            if let OutputCommand::CopyText(text) = command {
                copied.clone_from(text);
            }
        }
    }
    copied
}

/// The Note `text` made a Person without the window.
fn person(store: &Store, text: &str) -> Result<String, Box<dyn std::error::Error>> {
    let id = Notes::new(store).capture(text, None, None)?.id;
    PersonNotes::new(store).make(&id)?;
    Ok(id)
}

/// The Person "Anna Weber" holding the bank account "Sparkasse" with
/// the IBAN of obf-1363, made without the window: the Person and the
/// Account.
fn anna_and_sparkasse(store: &Store) -> Result<(String, String), Box<dyn std::error::Error>> {
    let anna = person(store, "Anna Weber")?;
    let details = AccountDetails {
        iban: Some(GROUPED.to_string()),
        bic: Some("COBADEFFXXX".to_string()),
        holder: Some("Anna Weber".to_string()),
    };
    let account = AccountNotes::new(store).add_bank_account(&anna, "Sparkasse", &details)?;
    Ok((anna, account))
}

/// The Notes the list shows.
fn listed(harness: &Harness<'_, App>) -> Vec<String> {
    harness.state().shown_notes()
}

#[test]
fn add_bank_account_prefills_the_holder_and_keeps_an_iban_marked_wrong() -> TestResult {
    let (store, elsewhere) = store()?;
    let anna = person(&store, "Anna Weber")?;
    let mut harness = dialog(&store, &elsewhere, &anna);
    assert!(shows(&harness, "Bank accounts"));
    click(&mut harness, Role::Button, "Add bank account…")?;
    assert!(shows(&harness, "New bank account"));
    // The holder ready with the Person's name.
    assert_eq!(
        value_of(&harness, "Account holder").as_deref(),
        Some("Anna Weber")
    );
    type_into(&mut harness, "Bank", "Sparkasse")?;
    // The last digit wrong: marked as typed, never refused.
    type_into(&mut harness, "IBAN", "de89 3704 0044 0532 0130 01")?;
    assert!(shows(&harness, INVALID));
    type_into(&mut harness, "BIC", "cobadeffxxx")?;
    click(&mut harness, Role::Button, "Create")?;
    assert!(!shows(&harness, "New bank account"));

    let accounts = AccountNotes::new(&store);
    let held = accounts.accounts_held_by(&anna, &Default::default())?;
    assert_eq!(held.len(), 1);
    let account = &held[0].account;
    assert_eq!(held[0].note.text, "Sparkasse");
    assert_eq!(account.iban.as_deref(), Some("DE89370400440532013001"));
    assert_eq!(account.bic.as_deref(), Some("COBADEFFXXX"));
    assert_eq!(account.holder.as_deref(), Some("Anna Weber"));
    assert!(!account.is_mine);
    assert_eq!(account.currency, None);
    assert!(!account.iban_valid());
    // The Person lists it by its name, with its IBAN in groups of four
    // and the mark under it.
    assert!(has(&harness, Role::Link, "Sparkasse"));
    assert!(shows(&harness, "DE89 3704 0044 0532 0130 01"));
    assert!(shows(&harness, INVALID));
    Ok(())
}

#[test]
fn every_field_empty_is_refused_and_said() -> TestResult {
    let (store, elsewhere) = store()?;
    let anna = person(&store, "Anna Weber")?;
    let mut harness = dialog(&store, &elsewhere, &anna);
    click(&mut harness, Role::Button, "Add bank account…")?;
    type_into(&mut harness, "Account holder", "")?;
    let nothing = "Type an IBAN, a BIC, a holder or a bank.";
    assert!(!shows(&harness, nothing));
    click(&mut harness, Role::Button, "Create")?;
    // The dialog stays and says why.
    assert!(shows(&harness, "New bank account"));
    assert!(shows(&harness, nothing));
    assert!(AccountNotes::new(&store).all_accounts()?.is_empty());
    // Typing takes the answer away; Cancel makes nothing.
    type_into(&mut harness, "BIC", "COBADEFFXXX")?;
    assert!(!shows(&harness, nothing));
    click(&mut harness, Role::Button, "Cancel")?;
    assert!(!shows(&harness, "New bank account"));
    assert!(AccountNotes::new(&store).all_accounts()?.is_empty());
    Ok(())
}

#[test]
fn the_copy_button_copies_the_iban_without_spaces_and_a_click_opens_it() -> TestResult {
    let (store, elsewhere) = store()?;
    let (anna, account) = anna_and_sparkasse(&store)?;
    let mut harness = dialog(&store, &elsewhere, &anna);
    assert!(shows(&harness, GROUPED));
    // A valid one has no mark.
    assert!(!shows(&harness, INVALID));
    harness
        .query_all_by_role_and_label(Role::Button, "Copy IBAN")
        .last()
        .ok_or("Copy IBAN")?
        .click_accesskit();
    assert_eq!(copied(&mut harness), IBAN);
    // Copied says nothing (UI laws).
    harness.run();
    assert!(!shows(&harness, "IBAN copied"));
    click(&mut harness, Role::Link, "Sparkasse")?;
    assert_eq!(harness.state().selected_note(), Some(account.as_str()));
    Ok(())
}

#[test]
fn the_account_shows_its_details_and_who_holds_it() -> TestResult {
    let (store, elsewhere) = store()?;
    let (_, account) = anna_and_sparkasse(&store)?;
    let mut harness = dialog(&store, &elsewhere, &account);
    assert!(shows(&harness, "Account details"));
    assert!(shows(&harness, GROUPED));
    assert!(shows(&harness, "COBADEFFXXX"));
    assert!(shows(&harness, "Held by Anna Weber"));
    // Without a currency its amounts show under none.
    assert!(shows(&harness, "Balance 0.00"));
    // The pencil changes the details in the same dialog, without the
    // bank.
    // The pencil beside the heading: the text's reading view has an
    // "Edit" of its own.
    let heading = harness.get_by_label("Account details").rect().center().y;
    harness
        .query_all_by_role_and_label(Role::Button, "Edit")
        .min_by(|a, b| {
            let off = |n: &egui_kittest::Node<'_>| (n.rect().center().y - heading).abs();
            off(a).total_cmp(&off(b))
        })
        .ok_or("the pencil")?
        .click_accesskit();
    harness.run();
    assert!(!has(&harness, Role::TextInput, "Bank"));
    assert_eq!(value_of(&harness, "IBAN").as_deref(), Some(GROUPED));
    type_into(&mut harness, "Account holder", "A. Weber")?;
    click(&mut harness, Role::Button, "Save")?;
    let kept = AccountNotes::new(&store)
        .by_note(&account)?
        .ok_or("the Account")?;
    assert_eq!(kept.holder.as_deref(), Some("A. Weber"));
    assert_eq!(kept.iban.as_deref(), Some(IBAN));
    // Its card names the holder too, compact and detailed.
    let harness = window(&store, Selection::All);
    assert!(shows(&harness, "Held by Anna Weber"));
    store.set_local_setting("compactNotes:allNotes", "true")?;
    let harness = window(&store, Selection::All);
    assert!(shows(&harness, "Held by Anna Weber"));
    Ok(())
}

#[test]
fn mine_off_takes_an_account_out_of_finances_but_not_out_of_all_notes() -> TestResult {
    let (store, elsewhere) = store()?;
    let giro = Notes::new(&store).capture("Giro", None, None)?.id;
    AccountNotes::new(&store).make(&giro, "EUR")?;
    let (_, held) = anna_and_sparkasse(&store)?;
    // A held one is no money of the person's own.
    let harness = window(&store, Selection::Finances);
    assert_eq!(listed(&harness), std::slice::from_ref(&giro));
    let harness = window(&store, Selection::All);
    assert!(listed(&harness).contains(&held));

    let mut harness = dialog(&store, &elsewhere, &giro);
    click(&mut harness, Role::CheckBox, "Mine")?;
    assert!(!AccountNotes::new(&store).is_mine(&giro)?);
    let harness = window(&store, Selection::Finances);
    assert!(listed(&harness).is_empty());
    let harness = window(&store, Selection::All);
    let all = listed(&harness);
    assert!(all.contains(&giro));
    assert!(all.contains(&held));
    Ok(())
}

#[test]
fn a_held_account_is_given_its_currency_once() -> TestResult {
    let (store, elsewhere) = store()?;
    let (_, held) = anna_and_sparkasse(&store)?;
    let mut harness = dialog(&store, &elsewhere, &held);
    click(&mut harness, Role::Button, "Currency")?;
    // The region's currency first.
    assert_eq!(value_of(&harness, "Currency").as_deref(), Some("EUR"));
    click(&mut harness, Role::Button, "Save")?;
    let accounts = AccountNotes::new(&store);
    let account = accounts.by_note(&held)?.ok_or("the Account")?;
    assert_eq!(account.currency.as_deref(), Some("EUR"));
    // Once: nothing offers it again.
    assert!(!has(&harness, Role::Button, "Currency"));
    assert!(shows(&harness, "Balance 0.00 EUR"));
    Ok(())
}

#[test]
fn mine_on_for_a_held_account_asks_its_currency() -> TestResult {
    let (store, elsewhere) = store()?;
    let (_, held) = anna_and_sparkasse(&store)?;
    let mut harness = dialog(&store, &elsewhere, &held);
    click(&mut harness, Role::CheckBox, "Mine")?;
    let accounts = AccountNotes::new(&store);
    assert!(accounts.is_mine(&held)?);
    assert_eq!(value_of(&harness, "Currency").as_deref(), Some("EUR"));
    type_into(&mut harness, "Currency", "chf")?;
    click(&mut harness, Role::Button, "Save")?;
    let account = accounts.by_note(&held)?.ok_or("the Account")?;
    assert_eq!(account.currency.as_deref(), Some("CHF"));
    let harness = window(&store, Selection::Finances);
    assert_eq!(listed(&harness), [held]);
    Ok(())
}

#[test]
fn holds_reads_holds_from_the_person_and_held_by_from_the_account() -> TestResult {
    let (store, elsewhere) = store()?;
    let (anna, sparkasse) = anna_and_sparkasse(&store)?;
    let harness = dialog(&store, &elsewhere, &anna);
    assert!(has(&harness, Role::Link, "Holds: Sparkasse"));
    let harness = dialog(&store, &elsewhere, &sparkasse);
    assert!(has(&harness, Role::Link, "Held by: Anna Weber"));
    Ok(())
}

#[test]
fn relate_to_offers_holds() -> TestResult {
    let (store, elsewhere) = store()?;
    let anna = person(&store, "Anna Weber")?;
    let postbank = Notes::new(&store).capture("Postbank", None, None)?.id;
    AccountNotes::new(&store).make(&postbank, "EUR")?;
    let mut harness = dialog(&store, &elsewhere, &anna);
    rail::reveal(&mut harness, "Relate to…");
    click(&mut harness, Role::Button, "Relate to…")?;
    click(&mut harness, Role::Button, "Postbank")?;
    click(&mut harness, Role::RadioButton, "Holds")?;
    click(&mut harness, Role::Button, "Relate")?;
    let held = Relations::new(&store).held_by(&anna)?;
    assert_eq!(held.len(), 1);
    assert_eq!(held[0].target, postbank);
    assert_eq!(held[0].kind, kinds::HOLDS);
    // The Person lists it under its bank accounts too.
    assert!(has(&harness, Role::Link, "Holds: Postbank"));
    assert!(has(&harness, Role::Link, "Postbank"));
    Ok(())
}
