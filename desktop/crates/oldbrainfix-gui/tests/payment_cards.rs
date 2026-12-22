//! Payment cards on the desktop (obf-1379, ADR 0093), driven headless by
//! egui_kittest: the Finances page's "Add card…" asks "New card", its
//! currency ready with the region's, marks a number whose check digit
//! does not match and makes the person's own Account with the card all
//! the same; a number of too few digits, an expiry that is no month and
//! nothing at all are refused and said. An Account's page shows "Card":
//! the number covered as "•••• 1111" until its eye shows it in groups of
//! four, the code as dots, each copied by its button, the number as its
//! digits alone and both emptied off the clipboard 30 seconds later; the
//! expiry and the name copied as they show. A card past its month is
//! "Expired", on the page and on its card in the list, which shows the
//! masked number and never a secret. The pencil changes the card in a
//! dialog; an Account without one is given one by "Add card…".

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing,
    clippy::arithmetic_side_effects,
    clippy::string_slice
)]

use std::cell::RefCell;
use std::rc::Rc;
use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, Utc};
use egui::Modifiers;
use egui::accesskit::Role;
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::account_notes::{AccountNotes, CardDetails};
use oldbrainfix_core::{Notes, OwnProfile, Places, SigningKey, Store};
use oldbrainfix_gui::app::open_note_groups;
use oldbrainfix_gui::media::Clipboard;
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// A test card's number as typed, kept, masked and shown.
const TYPED: &str = "4111 1111 1111 1111";
const DIGITS: &str = "4111111111111111";
const MASKED: &str = "\u{2022}\u{2022}\u{2022}\u{2022} 1111";
/// The code as it shows covered, whatever its length.
const CODE_DOTS: &str = "\u{2022}\u{2022}\u{2022}\u{2022}";
const INVALID: &str = "Check this number: its check digit does not match.";

/// A store on a clock at 2 March 2026 that moves a microsecond per read,
/// with the Area Elsewhere, which none of the Notes is in: the store and
/// the Area.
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

/// What went onto the fake clipboard, the last at the end; an empty text
/// where it was emptied.
type Copied = Rc<RefCell<Vec<String>>>;

struct FakeClipboard(Copied);

impl Clipboard for FakeClipboard {
    fn photo(&mut self) -> Option<Vec<u8>> {
        None
    }

    fn put_text(&mut self, text: &str, _html: Option<&str>) -> bool {
        self.0.borrow_mut().push(text.to_string());
        true
    }

    fn text(&mut self) -> Option<String> {
        self.0
            .borrow()
            .last()
            .filter(|t| !t.trim().is_empty())
            .cloned()
    }

    fn clear(&mut self) -> bool {
        self.0.borrow_mut().push(String::new());
        true
    }
}

/// The window over `store` in English showing `selection`, in the region
/// DE, with the fake clipboard `copied`.
fn window(store: &Arc<Store>, selection: Selection, copied: &Copied) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), "en");
    app.set_wall_clock(Arc::new(|utc: DateTime<Utc>| utc.naive_utc()));
    app.set_region(Some("DE"));
    app.select(selection);
    app.set_clipboard(Box::new(FakeClipboard(copied.clone())));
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
fn dialog(
    store: &Arc<Store>,
    (elsewhere, note): (&str, &str),
    copied: &Copied,
) -> Harness<'static, App> {
    let mut harness = window(store, Selection::Place(elsewhere.to_string()), copied);
    harness.state_mut().select_note(note);
    harness.run();
    harness
}

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label(label).next().is_some()
}

/// Whether any widget's label or value holds `words`.
fn anywhere_in(harness: &Harness<'_, App>, words: &str) -> bool {
    harness
        .query_all_by(|n| {
            n.label().is_some_and(|l| l.contains(words))
                || n.value().is_some_and(|v| v.contains(words))
        })
        .next()
        .is_some()
}

/// A screen reader's click on the last button labelled `label`: a
/// dialog's, drawn over the window's of the same name.
fn click(harness: &mut Harness<'_, App>, label: &str) -> TestResult {
    harness
        .query_all_by_role_and_label(Role::Button, label)
        .last()
        .ok_or(format!("no button {label:?}"))?
        .click_accesskit();
    harness.run();
    Ok(())
}

/// A pointer click on the last button labelled `label`, one of the
/// Finances band's.
fn click_band(harness: &mut Harness<'_, App>, label: &str) -> TestResult {
    harness
        .query_all_by_role_and_label(Role::Button, label)
        .last()
        .ok_or(format!("no button {label:?}"))?
        .click();
    harness.run();
    Ok(())
}

/// Clicks the field of `role` named `name`, empties it and types `text`
/// into it.
fn type_as(harness: &mut Harness<'_, App>, role: Role, name: &str, text: &str) -> TestResult {
    harness
        .query_all_by_role_and_label(role, name)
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

fn type_into(harness: &mut Harness<'_, App>, name: &str, text: &str) -> TestResult {
    type_as(harness, Role::TextInput, name, text)
}

/// The value of the field named `name`.
fn value_of(harness: &Harness<'_, App>, name: &str) -> Option<String> {
    harness
        .query_all_by_role_and_label(Role::TextInput, name)
        .last()
        .and_then(|n| n.value())
}

/// The Account "Visa" holding the test card with the code 737, expiring
/// `expiry`, made without the window.
fn visa(store: &Store, expiry: &str) -> Result<String, Box<dyn std::error::Error>> {
    let card = CardDetails {
        number: Some(TYPED.to_string()),
        expiry: Some(expiry.to_string()),
        name_on_card: Some("ANNA WEBER".to_string()),
        code: Some("737".to_string()),
    };
    Ok(AccountNotes::new(store).add_card("Visa", "EUR", &card)?)
}

/// Clicks the pencil nearest the heading `heading`: the text's reading
/// view and the bank details have an "Edit" of their own.
fn pencil_near(harness: &mut Harness<'_, App>, heading: &str) -> TestResult {
    let y = harness
        .query_all_by_label(heading)
        .next()
        .ok_or(format!("{heading:?}"))?
        .rect()
        .center()
        .y;
    harness
        .query_all_by_role_and_label(Role::Button, "Edit")
        .min_by(|a, b| {
            let off = |n: &egui_kittest::Node<'_>| (n.rect().center().y - y).abs();
            off(a).total_cmp(&off(b))
        })
        .ok_or("the pencil")?
        .click_accesskit();
    harness.run();
    Ok(())
}

#[test]
fn add_card_makes_an_own_account_with_its_card_and_keeps_a_number_marked_wrong() -> TestResult {
    let (store, _) = store()?;
    let copied = Copied::default();
    let mut harness = window(&store, Selection::Finances, &copied);
    click_band(&mut harness, "Add card…")?;
    assert!(shows(&harness, "New card"));
    // The currency of the region first.
    assert_eq!(value_of(&harness, "Currency").as_deref(), Some("EUR"));
    type_into(&mut harness, "Name", "Visa")?;
    // The last digit wrong: marked as typed, never refused.
    type_into(&mut harness, "Card number", "4111 1111 1111 1112")?;
    assert!(shows(&harness, INVALID));
    type_into(&mut harness, "Valid until (MM/YY)", "08/29")?;
    type_into(&mut harness, "Name on card", "ANNA WEBER")?;
    // The code's field masks it.
    type_as(&mut harness, Role::PasswordInput, "Security code", "737")?;
    assert!(!anywhere_in(&harness, "737"));
    click(&mut harness, "Create")?;
    assert!(!shows(&harness, "New card"));

    let accounts = AccountNotes::new(&store);
    let made = accounts.accounts()?;
    assert_eq!(made.len(), 1);
    let account = accounts.by_note(&made[0])?.ok_or("the Account")?;
    assert!(account.is_mine);
    assert_eq!(account.currency.as_deref(), Some("EUR"));
    let card = account.card.ok_or("its card")?;
    assert_eq!(card.number.as_deref(), Some("4111111111111112"));
    assert_eq!(card.expiry.as_deref(), Some("2029-08"));
    assert_eq!(card.name_on_card.as_deref(), Some("ANNA WEBER"));
    assert_eq!(card.code.as_deref(), Some("737"));
    assert!(!card.luhn_valid());
    assert_eq!(
        Notes::new(&store).by_id(&made[0])?.ok_or("Visa")?.text,
        "Visa"
    );
    // It opens, the number marked on its page too.
    assert_eq!(harness.state().selected_note(), Some(made[0].as_str()));
    assert!(shows(&harness, "Card"));
    assert!(shows(&harness, INVALID));
    Ok(())
}

#[test]
fn a_wrong_number_or_expiry_and_nothing_at_all_are_refused_and_said() -> TestResult {
    let (store, _) = store()?;
    let copied = Copied::default();
    let mut harness = window(&store, Selection::Finances, &copied);
    click_band(&mut harness, "Add card…")?;
    let nothing = "Type a card number or a name.";
    let few = "A card number has 12 to 19 digits.";
    let month = "Type the month and year, such as 08/27.";
    click(&mut harness, "Create")?;
    assert!(shows(&harness, "New card"));
    assert!(shows(&harness, nothing));
    assert!(AccountNotes::new(&store).all_accounts()?.is_empty());

    type_into(&mut harness, "Card number", "4111 1111")?;
    assert!(!shows(&harness, nothing));
    click(&mut harness, "Create")?;
    assert!(shows(&harness, few));
    assert!(AccountNotes::new(&store).all_accounts()?.is_empty());

    type_into(&mut harness, "Card number", TYPED)?;
    assert!(!shows(&harness, few));
    type_into(&mut harness, "Valid until (MM/YY)", "13/29")?;
    click(&mut harness, "Create")?;
    assert!(shows(&harness, month));
    assert!(AccountNotes::new(&store).all_accounts()?.is_empty());

    type_into(&mut harness, "Valid until (MM/YY)", "12/29")?;
    assert!(!shows(&harness, month));
    click(&mut harness, "Create")?;
    assert!(!shows(&harness, "New card"));
    let made = AccountNotes::new(&store).all_accounts()?;
    assert_eq!(made.len(), 1);
    // Without a name it is named by its masked number, never the whole.
    assert_eq!(
        Notes::new(&store).by_id(&made[0])?.ok_or("it")?.text,
        MASKED
    );
    Ok(())
}

#[test]
fn the_number_shows_covered_until_its_eye_and_copies_as_digits_for_30_seconds() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = visa(&store, "08/29")?;
    let copied = Copied::default();
    let mut harness = dialog(&store, (&elsewhere, &id), &copied);
    assert!(shows(&harness, "Card"));
    assert!(shows(&harness, MASKED));
    assert!(!anywhere_in(&harness, TYPED));
    assert!(!anywhere_in(&harness, DIGITS));
    // A valid number has no mark.
    assert!(!shows(&harness, INVALID));
    click(&mut harness, "Show card number")?;
    assert!(shows(&harness, TYPED));
    click(&mut harness, "Hide card number")?;
    assert!(!anywhere_in(&harness, TYPED));
    assert!(shows(&harness, MASKED));

    click(&mut harness, "Copy card number")?;
    assert_eq!(copied.borrow().last().map(String::as_str), Some(DIGITS));
    // Copied says nothing (UI laws); a step is a quarter of a second: 25
    // seconds on, it is there, 32 seconds on, it is gone.
    harness.run_steps(100);
    assert_eq!(copied.borrow().last().map(String::as_str), Some(DIGITS));
    harness.run_steps(28);
    assert_eq!(copied.borrow().last().map(String::as_str), Some(""));
    // The expiry and the name stay.
    click(&mut harness, "Copy expiry")?;
    assert_eq!(copied.borrow().last().map(String::as_str), Some("08/29"));
    click(&mut harness, "Copy name on card")?;
    harness.run_steps(130);
    assert_eq!(
        copied.borrow().last().map(String::as_str),
        Some("ANNA WEBER")
    );
    Ok(())
}

#[test]
fn the_code_shows_as_dots_until_its_eye_and_copies() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = visa(&store, "08/29")?;
    let copied = Copied::default();
    let mut harness = dialog(&store, (&elsewhere, &id), &copied);
    assert!(shows(&harness, CODE_DOTS));
    assert!(!anywhere_in(&harness, "737"));
    click(&mut harness, "Show security code")?;
    assert!(shows(&harness, "737"));
    click(&mut harness, "Hide security code")?;
    assert!(!anywhere_in(&harness, "737"));
    click(&mut harness, "Copy security code")?;
    assert_eq!(copied.borrow().last().map(String::as_str), Some("737"));
    harness.run_steps(128);
    assert_eq!(copied.borrow().last().map(String::as_str), Some(""));
    Ok(())
}

#[test]
fn a_card_past_its_month_is_expired_on_its_page_and_its_cards() -> TestResult {
    let (store, elsewhere) = store()?;
    let copied = Copied::default();
    // Valid through the last day of its month: March 2026 is not past.
    let current = visa(&store, "03/26")?;
    let harness = dialog(&store, (&elsewhere, &current), &copied);
    assert!(shows(&harness, "03/26"));
    assert!(!shows(&harness, "Expired"));

    let past = visa(&store, "02/26")?;
    AccountNotes::new(&store).set_card(
        &current,
        &CardDetails {
            number: Some("5555 5555 5555 4444".to_string()),
            expiry: Some("03/26".to_string()),
            ..CardDetails::default()
        },
    )?;
    let harness = dialog(&store, (&elsewhere, &past), &copied);
    assert!(shows(&harness, "02/26"));
    assert!(shows(&harness, "Expired"));
    // Its card in the list says the masked number and "Expired", detailed
    // and compact, and no secret.
    for compact in [false, true] {
        if compact {
            store.set_local_setting("compactNotes:allNotes", "true")?;
        }
        let harness = window(&store, Selection::All, &copied);
        assert!(shows(&harness, MASKED), "compact {compact}");
        assert!(shows(&harness, "\u{2022}\u{2022}\u{2022}\u{2022} 4444"));
        assert_eq!(harness.query_all_by_label("Expired").count(), 1);
        assert!(!anywhere_in(&harness, DIGITS));
        assert!(!anywhere_in(&harness, TYPED));
        assert!(!anywhere_in(&harness, "737"));
    }
    Ok(())
}

#[test]
fn the_pencil_changes_the_card_in_a_dialog() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = visa(&store, "08/29")?;
    let copied = Copied::default();
    let mut harness = dialog(&store, (&elsewhere, &id), &copied);
    pencil_near(&mut harness, "Card")?;
    // Without the name and the currency of a new one.
    assert!(!shows(&harness, "New card"));
    assert_eq!(value_of(&harness, "Currency"), None);
    assert_eq!(value_of(&harness, "Card number").as_deref(), Some(TYPED));
    assert_eq!(
        value_of(&harness, "Valid until (MM/YY)").as_deref(),
        Some("08/29")
    );
    // A bad expiry keeps the dialog and the card.
    type_into(&mut harness, "Valid until (MM/YY)", "2029")?;
    click(&mut harness, "Save")?;
    assert!(shows(&harness, "Type the month and year, such as 08/27."));
    type_into(&mut harness, "Valid until (MM/YY)", "09/30")?;
    type_into(&mut harness, "Name on card", "A. WEBER")?;
    click(&mut harness, "Show security code")?;
    type_into(&mut harness, "Security code", "123")?;
    click(&mut harness, "Save")?;
    let card = AccountNotes::new(&store)
        .by_note(&id)?
        .and_then(|a| a.card)
        .ok_or("its card")?;
    assert_eq!(card.number.as_deref(), Some(DIGITS));
    assert_eq!(card.expiry.as_deref(), Some("2030-09"));
    assert_eq!(card.name_on_card.as_deref(), Some("A. WEBER"));
    assert_eq!(card.code.as_deref(), Some("123"));
    assert!(shows(&harness, "09/30"));
    assert!(shows(&harness, "A. WEBER"));
    Ok(())
}

#[test]
fn an_account_without_a_card_is_given_one_by_add_card() -> TestResult {
    let (store, elsewhere) = store()?;
    let giro = Notes::new(&store).capture("Giro", None, None)?.id;
    AccountNotes::new(&store).make(&giro, "EUR")?;
    let copied = Copied::default();
    let mut harness = dialog(&store, (&elsewhere, &giro), &copied);
    // The heading with "Add card…" under it, as the phone's.
    assert!(shows(&harness, "Card"));
    assert!(!shows(&harness, "Card number"));
    click(&mut harness, "Add card…")?;
    // The dialog without the name and the currency of a new one.
    assert!(!shows(&harness, "New card"));
    let field = harness.query_all_by_role_and_label(Role::TextInput, "Card number");
    assert_eq!(field.count(), 1);
    type_into(&mut harness, "Card number", TYPED)?;
    click(&mut harness, "Save")?;
    let account = AccountNotes::new(&store)
        .by_note(&giro)?
        .ok_or("the Account")?;
    assert_eq!(account.card.and_then(|c| c.number).as_deref(), Some(DIGITS));
    // Its name stays.
    assert_eq!(Notes::new(&store).by_id(&giro)?.ok_or("Giro")?.text, "Giro");
    assert!(shows(&harness, MASKED));
    Ok(())
}
