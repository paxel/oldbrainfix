//! Logins on the desktop (obf-1195), driven headless by egui_kittest:
//! the kind badge makes a plain Note a Login of its lines and offers
//! the Area for passwords after the first one; the Note dialog shows its
//! fields, the password covered, never in the window's words, an eye
//! showing it; Copy password puts it on the clipboard and empties it 30
//! seconds later unless something else went there; the generator fills
//! the password with 20 characters; a Login goes back to a plain Note;
//! its card shows its username and address; the History covers a
//! password's change. Its one-time code (obf-1196): a link pasted or a
//! secret typed gives the code of RFC 6238's test secret at the store's
//! time with the seconds it still holds, the next period another; what
//! gives none says why; a click on the code, on its page or its detailed
//! card, copies it and empties the clipboard as Copy password does, with
//! no Copy button of its own (obf-1296); Replace code and Remove code,
//! which asks first.

// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use oldbrainfix_gui::app::open_note_groups;
use std::cell::RefCell;
use std::rc::Rc;
use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, Utc};
use egui::accesskit::Role;
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::logins::{Logins, PasswordRules};
use oldbrainfix_core::{Notes, OwnProfile, Places, SigningKey, Store};
use oldbrainfix_gui::media::Clipboard;
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// The text the Login of these tests is made of.
const BANK: &str = "Bank\nuser: ada\npass: x\nhttps://bank.example";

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

/// RFC 6238's test secret, "12345678901234567890", in base32.
const RFC_SECRET: &str = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ";

/// A time of RFC 6238's table, in seconds since 1970, less 9: its code
/// of 6 digits is 081804, which holds 10 seconds more; at 1111111111 it
/// is 050471, which holds 29.
const RFC_TIME: i64 = 1_111_111_100;

/// A link to RFC 6238's test secret, as a site gives it.
fn rfc_link() -> String {
    format!("otpauth://totp/Bank:ada?secret={RFC_SECRET}&issuer=Bank")
}

/// A store as [`store`] makes it on a clock at `seconds` since 1970 that
/// the test moves on, a microsecond per read besides: the store, the
/// Area Elsewhere and the clock in microseconds.
type Clocked = (Arc<Store>, String, Arc<AtomicI64>);

fn clocked_store(seconds: i64) -> Result<Clocked, Box<dyn std::error::Error>> {
    let micros = Arc::new(AtomicI64::new(seconds * 1_000_000));
    let ticks = micros.clone();
    let clock = Box::new(move || {
        DateTime::from_timestamp_micros(ticks.fetch_add(1, Ordering::SeqCst)).unwrap_or_default()
    });
    let store = Store::in_memory(clock, || Ok(SigningKey::from_seed([7; 32])))?;
    open_note_groups(&store)?;
    OwnProfile::new(&store).apply_defaults("Desk", None)?;
    let elsewhere = Places::new(&store).add_area("Elsewhere")?.id;
    Ok((Arc::new(store), elsewhere, micros))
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

/// The window over `store` in English showing `selection`, with the
/// fake clipboard `copied` and the addresses it opened kept in `opened`.
fn window(
    store: &Arc<Store>,
    selection: Selection,
    (copied, opened): (&Copied, &Rc<RefCell<Vec<String>>>),
) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), "en");
    app.set_wall_clock(Arc::new(|utc: DateTime<Utc>| utc.naive_utc()));
    app.select(selection);
    app.set_clipboard(Box::new(FakeClipboard(copied.clone())));
    let kept = opened.clone();
    app.set_url_opener(Box::new(move |url| kept.borrow_mut().push(url.to_string())));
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

/// What a test window holds besides itself: the fake clipboard's texts
/// and the addresses opened.
struct Kept {
    copied: Copied,
    opened: Rc<RefCell<Vec<String>>>,
}

impl Kept {
    fn new() -> Kept {
        Kept {
            copied: Rc::default(),
            opened: Rc::default(),
        }
    }

    /// The Note dialog open on `note` over a list that does not show it.
    fn dialog(&self, store: &Arc<Store>, elsewhere: &str, note: &str) -> Harness<'static, App> {
        let shown = Selection::Place(elsewhere.to_string());
        let mut harness = window(store, shown, (&self.copied, &self.opened));
        harness.state_mut().select_note(note);
        harness.run();
        harness
    }

    /// What the clipboard holds last, "" where it was emptied.
    fn last(&self) -> Option<String> {
        self.copied.borrow().last().cloned()
    }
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

/// Picks the radio button `label` of the open small editor.
fn pick(harness: &mut Harness<'_, App>, label: &str) {
    harness
        .get_by_role_and_label(Role::RadioButton, label)
        .click_accesskit();
    harness.run();
}

/// Opens the entries `path` of a menu one after another.
fn sub(harness: &mut Harness<'_, App>, path: &[&str]) -> TestResult {
    for part in path {
        harness
            .query_all_by_label(part)
            .last()
            .ok_or(format!("{part:?}"))?
            .click();
        harness.run();
    }
    Ok(())
}

/// Clicks the field whose hint is `hint` and types `text` into it.
fn type_into(harness: &mut Harness<'_, App>, hint: &str, text: &str) {
    harness.get_by(|n| n.placeholder() == Some(hint)).click();
    harness.run();
    harness.get_by(|n| n.is_focused()).type_text(text);
    harness.run();
}

/// The hint of the field for a one-time code.
const CODE_HINT: &str = "Paste the otpauth:// link or type the secret";

/// Whether the field for a one-time code shows.
fn code_field(harness: &Harness<'_, App>) -> bool {
    harness
        .query_all_by_role_and_label(Role::TextInput, "One-time code")
        .next()
        .is_some()
}

/// The one-time code the Login `id` keeps, its link.
fn code_link(store: &Store, id: &str) -> Result<Option<String>, Box<dyn std::error::Error>> {
    Ok(Logins::new(store)
        .by_note(id)?
        .ok_or("a Login")?
        .one_time_code)
}

fn text_of(store: &Store, id: &str) -> Result<String, Box<dyn std::error::Error>> {
    Ok(Notes::new(store).by_id(id)?.ok_or("the Note")?.text)
}

/// Whether any widget is labelled `words` or holds them as its value.
fn anywhere(harness: &Harness<'_, App>, words: &str) -> bool {
    harness
        .query_all_by(|n| {
            n.label().as_deref() == Some(words) || n.value().as_deref() == Some(words)
        })
        .next()
        .is_some()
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

/// The Note `BANK` made a Login without the window: no offer shows.
fn bank_login(store: &Store) -> Result<String, Box<dyn std::error::Error>> {
    let id = Notes::new(store).capture(BANK, None, None)?.id;
    Logins::new(store).make(&id)?;
    Ok(id)
}

#[test]
fn the_kind_badge_makes_a_login_of_the_lines_its_password_covered() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = Notes::new(&store).capture(BANK, None, None)?.id;
    let kept = Kept::new();
    let mut harness = kept.dialog(&store, &elsewhere, &id);
    click(&mut harness, "Kind: Plain Note")?;
    pick(&mut harness, "Login");
    let login = Logins::new(&store).by_note(&id)?.ok_or("a Login")?;
    assert_eq!(login.username.as_deref(), Some("ada"));
    assert_eq!(login.password.as_deref(), Some("x"));
    assert_eq!(login.addresses, ["https://bank.example"]);
    assert_eq!(text_of(&store, &id)?, "Bank");
    // The first Login: the Area for passwords is offered.
    assert!(shows(
        &harness,
        "Keep your passwords in an Area of their own, hidden from AI?"
    ));
    click(&mut harness, "Not now")?;
    assert!(!shows(&harness, "Make Passwords Area"));
    assert!(shows(&harness, "Kind: Login"));
    // Its fields: the name, the username, the address to open.
    let name = harness.get_by_role_and_label(Role::TextInput, "Name");
    assert_eq!(name.value().as_deref(), Some("Bank"));
    let username = harness.get_by_role_and_label(Role::TextInput, "Username");
    assert_eq!(username.value().as_deref(), Some("ada"));
    assert!(shows(&harness, "https://bank.example"));
    // The password covered: one masked character, in no words of the
    // window.
    let password = harness.get_by_role_and_label(Role::PasswordInput, "Password");
    let masked = password.value().unwrap_or_default();
    assert_eq!(masked.chars().count(), 1);
    assert_ne!(masked, "x");
    assert!(!anywhere(&harness, "x"));
    assert!(!anywhere_in(&harness, "pass: x"));
    // The address opens in the browser.
    click(&mut harness, "https://bank.example")?;
    assert_eq!(*kept.opened.borrow(), ["https://bank.example"]);
    // Left, the Note keeps its name alone: nothing typed before writes
    // its lines back.
    harness.state_mut().close_note();
    harness.run();
    assert_eq!(text_of(&store, &id)?, "Bank");
    assert!(Logins::new(&store).is_login(&id)?);
    Ok(())
}

/// The text the field `label` of "Make a Login" holds (obf-1287).
fn box_text(harness: &Harness<'_, App>, label: &str) -> Option<String> {
    harness
        .get_by_role_and_label(Role::TextInput, label)
        .value()
}

/// Picks the line `line` in the list of the `at`th combo box of "Make a
/// Login" (obf-1287), the web address's first.
fn pick_line(harness: &mut Harness<'_, App>, at: usize, line: &str) -> TestResult {
    harness
        .query_all_by_label("Lines of the Note")
        .nth(at)
        .ok_or("the list button")?
        .click();
    harness.run();
    harness
        .query_all_by_label(line)
        .last()
        .ok_or(format!("{line:?}"))?
        .click();
    harness.run();
    Ok(())
}

#[test]
fn make_a_login_starts_on_the_kind_badges_fields_and_takes_a_line_picked() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = Notes::new(&store).capture(BANK, None, None)?.id;
    let kept = Kept::new();
    let mut harness = kept.dialog(&store, &elsewhere, &id);
    click(&mut harness, "Make a Login…")?;
    assert!(shows(&harness, "Make a Login"));
    assert_eq!(
        box_text(&harness, "Web address").as_deref(),
        Some("https://bank.example")
    );
    assert_eq!(box_text(&harness, "Username").as_deref(), Some("ada"));
    assert_eq!(box_text(&harness, "Password").as_deref(), Some("x"));
    // Every line of the Note is offered, its name too; another field's
    // line goes in as it is.
    pick_line(&mut harness, 1, "Bank")?;
    assert_eq!(box_text(&harness, "Username").as_deref(), Some("Bank"));
    pick_line(&mut harness, 2, "user: ada")?;
    assert_eq!(box_text(&harness, "Password").as_deref(), Some("user: ada"));
    click(&mut harness, "Create")?;
    // The first Login offers the Area for passwords, as the badge's does.
    assert!(shows(&harness, "Make Passwords Area"));
    click(&mut harness, "Not now")?;
    let login = Logins::new(&store).by_note(&id)?.ok_or("a Login")?;
    assert_eq!(login.username.as_deref(), Some("Bank"));
    assert_eq!(login.password.as_deref(), Some("user: ada"));
    assert_eq!(login.addresses, ["https://bank.example"]);
    assert_eq!(text_of(&store, &id)?, "Bank");
    assert!(shows(&harness, "Kind: Login"));
    // A Login is offered it no more.
    assert!(!shows(&harness, "Make a Login…"));
    Ok(())
}

#[test]
fn make_a_login_takes_what_is_typed_and_cancel_leaves_the_note_plain() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = Notes::new(&store)
        .capture("Shop\nada@example.org\nsecret 42", None, None)?
        .id;
    let kept = Kept::new();
    let mut harness = kept.dialog(&store, &elsewhere, &id);
    click(&mut harness, "Make a Login…")?;
    assert_eq!(box_text(&harness, "Web address").as_deref(), Some(""));
    click(&mut harness, "Cancel")?;
    assert!(!Logins::new(&store).is_login(&id)?);
    click(&mut harness, "Make a Login…")?;
    harness
        .get_by_role_and_label(Role::TextInput, "Web address")
        .click();
    harness.run();
    harness.get_by(|n| n.is_focused()).type_text("shop.example");
    harness.run();
    pick_line(&mut harness, 1, "ada@example.org")?;
    pick_line(&mut harness, 2, "secret 42")?;
    click(&mut harness, "Create")?;
    let login = Logins::new(&store).by_note(&id)?.ok_or("a Login")?;
    assert_eq!(login.addresses, ["shop.example"]);
    assert_eq!(login.username.as_deref(), Some("ada@example.org"));
    assert_eq!(login.password.as_deref(), Some("secret 42"));
    // The password's line left the text (ADR 0064); the username's stays.
    assert_eq!(text_of(&store, &id)?, "Shop\nada@example.org");
    Ok(())
}

#[test]
fn the_eye_shows_the_password_and_covers_it_again() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = bank_login(&store)?;
    let kept = Kept::new();
    let mut harness = kept.dialog(&store, &elsewhere, &id);
    assert!(!anywhere(&harness, "x"));
    click(&mut harness, "Show password")?;
    let shown = harness.get_by_role_and_label(Role::TextInput, "Password");
    assert_eq!(shown.value().as_deref(), Some("x"));
    click(&mut harness, "Hide password")?;
    assert!(
        harness
            .query_all_by_role_and_label(Role::PasswordInput, "Password")
            .next()
            .is_some()
    );
    assert!(!anywhere(&harness, "x"));
    // Shown, then the Note left and opened again: covered.
    click(&mut harness, "Show password")?;
    harness.state_mut().close_note();
    harness.run();
    harness.state_mut().select_note(&id);
    harness.run();
    assert!(!anywhere(&harness, "x"));
    Ok(())
}

#[test]
fn a_password_copied_leaves_the_clipboard_after_30_seconds() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = bank_login(&store)?;
    let kept = Kept::new();
    let mut harness = kept.dialog(&store, &elsewhere, &id);
    click(&mut harness, "Copy password")?;
    assert_eq!(kept.last().as_deref(), Some("x"));
    // A step is a quarter of a second: 25 seconds on, it is there.
    harness.run_steps(100);
    assert_eq!(kept.last().as_deref(), Some("x"));
    // 32 seconds on, it is gone.
    harness.run_steps(28);
    assert_eq!(kept.last().as_deref(), Some(""));
    // The username stays.
    click(&mut harness, "Copy username")?;
    harness.run_steps(130);
    assert_eq!(kept.last().as_deref(), Some("ada"));
    Ok(())
}

#[test]
fn what_was_copied_after_the_password_stays() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = bank_login(&store)?;
    let kept = Kept::new();
    let mut harness = kept.dialog(&store, &elsewhere, &id);
    click(&mut harness, "Copy password")?;
    assert_eq!(kept.last().as_deref(), Some("x"));
    // Another app put something there meanwhile.
    kept.copied.borrow_mut().push("a recipe".to_string());
    harness.run_steps(130);
    assert_eq!(kept.last().as_deref(), Some("a recipe"));
    Ok(())
}

#[test]
fn the_generator_fills_the_password_with_20_characters() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = Notes::new(&store)
        .capture("Mail\nuser: ada", None, None)?
        .id;
    Logins::new(&store).make(&id)?;
    let kept = Kept::new();
    let mut harness = kept.dialog(&store, &elsewhere, &id);
    click(&mut harness, "Make a password")?;
    assert!(shows(&harness, "Letters"));
    assert!(shows(&harness, "Digits"));
    assert!(shows(&harness, "Symbols"));
    click(&mut harness, "Generate")?;
    let login = Logins::new(&store).by_note(&id)?.ok_or("a Login")?;
    let password = login.password.ok_or("a password")?;
    assert_eq!(password.chars().count(), PasswordRules::DEFAULT_LENGTH);
    let kinds = [
        PasswordRules::LETTER_CHARS,
        PasswordRules::DIGIT_CHARS,
        PasswordRules::SIGN_CHARS,
    ];
    assert!(
        password
            .chars()
            .all(|c| kinds.iter().any(|k| k.contains(c)))
    );
    assert!(
        kinds
            .iter()
            .all(|k| password.chars().any(|c| k.contains(c)))
    );
    // Masked in its field.
    assert!(!anywhere(&harness, &password));
    Ok(())
}

#[test]
fn a_login_goes_back_to_a_plain_note_with_its_lines() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = bank_login(&store)?;
    let kept = Kept::new();
    let mut harness = kept.dialog(&store, &elsewhere, &id);
    click(&mut harness, "Kind: Login")?;
    pick(&mut harness, "Plain Note");
    assert!(!Logins::new(&store).is_login(&id)?);
    // A plain text keeps the password as typed, as before.
    assert_eq!(text_of(&store, &id)?, BANK);
    assert!(shows(&harness, "Kind: Plain Note"));
    // Left, it stays as it went back.
    harness.state_mut().close_note();
    harness.run();
    assert_eq!(text_of(&store, &id)?, BANK);
    Ok(())
}

#[test]
fn the_first_login_from_a_card_offers_the_passwords_area() -> TestResult {
    let (store, _) = store()?;
    let id = Notes::new(&store).capture(BANK, None, None)?.id;
    let kept = Kept::new();
    let mut harness = window(&store, Selection::All, (&kept.copied, &kept.opened));
    click(&mut harness, "More: Bank")?;
    sub(&mut harness, &["This Note", "Kind"])?;
    click(&mut harness, "Make it a Login")?;
    assert!(Logins::new(&store).is_login(&id)?);
    click(&mut harness, "Make Passwords Area")?;
    let places = Places::new(&store);
    let area = places
        .areas()?
        .into_iter()
        .find(|a| a.name == "Passwords")
        .ok_or("the Area Passwords")?;
    assert_eq!(area.icon.as_deref(), Some("key"));
    assert!(store.is_hidden_from_ai(&area.id)?);
    let note = Notes::new(&store).by_id(&id)?.ok_or("the Note")?;
    assert_eq!(note.place.as_deref(), Some(area.id.as_str()));
    assert!(!shows(&harness, "Make Passwords Area"));
    // Its card: the username and the address, never the password.
    harness
        .state_mut()
        .select(Selection::Place(area.id.clone()));
    harness.run();
    assert!(shows(&harness, "ada"));
    assert!(shows(&harness, "https://bank.example"));
    assert!(!anywhere(&harness, "x"));
    // A second Login offers nothing.
    let other = Notes::new(&store).capture("Mail\nuser: bo", None, None)?.id;
    harness.state_mut().select(Selection::All);
    harness.run();
    click(&mut harness, "More: Mail")?;
    sub(&mut harness, &["This Note", "Kind"])?;
    click(&mut harness, "Make it a Login")?;
    assert!(Logins::new(&store).is_login(&other)?);
    assert!(!shows(&harness, "Make Passwords Area"));
    Ok(())
}

#[test]
fn the_history_shows_a_password_changed_covered() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = bank_login(&store)?;
    Logins::new(&store).set_password(&id, Some("y"))?;
    let kept = Kept::new();
    let mut harness = kept.dialog(&store, &elsewhere, &id);
    harness.get_by_label("More for this Note").click();
    harness.run();
    harness
        .get_all_by_label("History")
        .last()
        .ok_or("History")?
        .click();
    harness.run();
    // Its values only as covered text, until clicked.
    assert!(shows(&harness, "Password"));
    assert!(!anywhere(&harness, "x"));
    assert!(!anywhere(&harness, "y"));
    assert!(shows(&harness, "Covered text, click to show"));
    Ok(())
}

#[test]
fn a_link_pasted_shows_the_code_with_the_seconds_it_holds() -> TestResult {
    let (store, elsewhere, clock) = clocked_store(RFC_TIME)?;
    let id = bank_login(&store)?;
    let kept = Kept::new();
    let mut harness = kept.dialog(&store, &elsewhere, &id);
    // None yet: the field for one, the link pasted into it.
    assert!(code_field(&harness));
    harness
        .get_by_role_and_label(Role::TextInput, "One-time code")
        .click();
    harness.run();
    harness.event(egui::Event::Paste(rfc_link()));
    harness.run();
    click(&mut harness, "Save code")?;
    assert_eq!(code_link(&store, &id)?, Some(rfc_link()));
    // The Note's text got nothing of it.
    assert_eq!(text_of(&store, &id)?, "Bank");
    // The code in two groups, shown openly, and the seconds it holds.
    assert!(shows(&harness, "081 804"));
    assert!(shows(&harness, "10 s left"));
    // The field is gone and holds nothing of the secret.
    assert!(!anywhere_in(&harness, RFC_SECRET));
    assert!(shows(&harness, "Replace code"));
    // The next period: another code.
    clock.fetch_add(11_000_000, Ordering::SeqCst);
    harness.run_steps(2);
    assert!(shows(&harness, "050 471"));
    assert!(shows(&harness, "29 s left"));
    assert!(!shows(&harness, "081 804"));
    Ok(())
}

#[test]
fn a_secret_typed_becomes_a_link_under_the_logins_name() -> TestResult {
    let (store, elsewhere, _) = clocked_store(RFC_TIME)?;
    let id = bank_login(&store)?;
    let kept = Kept::new();
    let mut harness = kept.dialog(&store, &elsewhere, &id);
    type_into(
        &mut harness,
        CODE_HINT,
        "gezd gnbv gy3t qojq gezd gnbv gy3t qojq",
    );
    click(&mut harness, "Save code")?;
    let link = format!("otpauth://totp/Bank?secret={RFC_SECRET}");
    assert_eq!(code_link(&store, &id)?, Some(link));
    assert!(shows(&harness, "081 804"));
    Ok(())
}

#[test]
fn what_gives_no_code_says_why_and_is_not_kept() -> TestResult {
    let (store, elsewhere, _) = clocked_store(RFC_TIME)?;
    let id = bank_login(&store)?;
    let kept = Kept::new();
    let mut harness = kept.dialog(&store, &elsewhere, &id);
    let counted = format!("otpauth://hotp/Bank?secret={RFC_SECRET}");
    type_into(&mut harness, CODE_HINT, &counted);
    click(&mut harness, "Save code")?;
    let why = "This is a counter-based code (HOTP). Only codes that change with the time \
               (TOTP) are supported.";
    assert!(shows(&harness, why));
    assert_eq!(code_link(&store, &id)?, None);
    // Typed into again, it goes.
    harness
        .get_by_role_and_label(Role::TextInput, "One-time code")
        .click();
    harness.run();
    harness.get_by(|n| n.is_focused()).type_text("x");
    harness.run();
    assert!(!shows(&harness, why));
    // A secret that is no base32, typed over it.
    harness.key_press_modifiers(egui::Modifiers::COMMAND, egui::Key::A);
    harness.run();
    harness.get_by(|n| n.is_focused()).type_text("not 1 secret");
    harness.run();
    click(&mut harness, "Save code")?;
    assert!(shows(
        &harness,
        "The secret is missing or is not base32: letters A to Z and digits 2 to 7."
    ));
    assert_eq!(code_link(&store, &id)?, None);
    Ok(())
}

#[test]
fn a_code_copied_leaves_the_clipboard_after_30_seconds() -> TestResult {
    let (store, elsewhere, _) = clocked_store(RFC_TIME)?;
    let id = bank_login(&store)?;
    Logins::new(&store).set_one_time_code(&id, Some(&rfc_link()))?;
    let kept = Kept::new();
    let mut harness = kept.dialog(&store, &elsewhere, &id);
    // No button beside it (obf-1296): a click on the code, the pointer's.
    assert!(
        harness
            .query_by_role_and_label(Role::Button, "Copy one-time code")
            .is_none()
    );
    harness.get_by_label("081 804").click();
    harness.run();
    // Its digits alone.
    assert_eq!(kept.last().as_deref(), Some("081804"));
    // A step is a quarter of a second: 25 seconds on, it is there.
    harness.run_steps(100);
    assert_eq!(kept.last().as_deref(), Some("081804"));
    // 32 seconds on, it is gone.
    harness.run_steps(28);
    assert_eq!(kept.last().as_deref(), Some(""));
    Ok(())
}

#[test]
fn replace_code_takes_another_secret() -> TestResult {
    let (store, elsewhere, _) = clocked_store(RFC_TIME)?;
    let id = bank_login(&store)?;
    Logins::new(&store).set_one_time_code(&id, Some(&rfc_link()))?;
    let kept = Kept::new();
    let mut harness = kept.dialog(&store, &elsewhere, &id);
    // The field shows only after Replace code, and Cancel closes it.
    assert!(!code_field(&harness));
    click(&mut harness, "Replace code")?;
    assert!(code_field(&harness));
    click(&mut harness, "Cancel")?;
    assert!(!code_field(&harness));
    assert_eq!(code_link(&store, &id)?, Some(rfc_link()));
    assert!(shows(&harness, "081 804"));
    click(&mut harness, "Replace code")?;
    type_into(&mut harness, CODE_HINT, "JBSWY3DPEHPK3PXP");
    click(&mut harness, "Save code")?;
    let link = "otpauth://totp/Bank?secret=JBSWY3DPEHPK3PXP".to_string();
    assert_eq!(code_link(&store, &id)?, Some(link));
    assert!(!shows(&harness, "081 804"));
    Ok(())
}

#[test]
fn remove_code_asks_first() -> TestResult {
    let (store, elsewhere, _) = clocked_store(RFC_TIME)?;
    let id = bank_login(&store)?;
    Logins::new(&store).set_one_time_code(&id, Some(&rfc_link()))?;
    let kept = Kept::new();
    let mut harness = kept.dialog(&store, &elsewhere, &id);
    click(&mut harness, "Remove code")?;
    assert!(shows(&harness, "Remove the one-time code?"));
    click(&mut harness, "Cancel")?;
    assert!(!shows(&harness, "Remove the one-time code?"));
    assert_eq!(code_link(&store, &id)?, Some(rfc_link()));
    click(&mut harness, "Remove code")?;
    click(&mut harness, "Remove")?;
    assert_eq!(code_link(&store, &id)?, None);
    assert!(!shows(&harness, "081 804"));
    // None again: the field for one.
    assert!(code_field(&harness));
    Ok(())
}

#[test]
fn a_detailed_card_shows_the_code_with_the_seconds_it_holds() -> TestResult {
    let (store, _, clock) = clocked_store(RFC_TIME)?;
    let id = bank_login(&store)?;
    Logins::new(&store).set_one_time_code(&id, Some(&rfc_link()))?;
    let kept = Kept::new();
    let mut harness = window(&store, Selection::All, (&kept.copied, &kept.opened));
    // The detailed card, the Login not opened: the code and the seconds
    // it holds (obf-1294), never the password.
    assert_eq!(harness.state().selected_note(), None);
    assert!(shows(&harness, "ada"));
    assert!(shows(&harness, "One-time code"));
    assert!(shows(&harness, "081 804"));
    assert!(shows(&harness, "10 s left"));
    assert!(!anywhere(&harness, "x"));
    // The next period: another code.
    clock.fetch_add(11_000_000, Ordering::SeqCst);
    harness.run_steps(2);
    assert!(shows(&harness, "050 471"));
    assert!(shows(&harness, "29 s left"));
    assert!(!shows(&harness, "081 804"));
    // The compact card: its username and address, and the code with the
    // seconds it holds as on the detailed card (obf-1322).
    harness
        .get_by_role_and_label(Role::Button, "Show compact views")
        .click();
    harness.run();
    assert!(shows(&harness, "ada"));
    assert!(shows(&harness, "One-time code"));
    assert!(shows(&harness, "050 471"));
    assert!(!anywhere(&harness, "x"));
    // A click on it copies it, as on the detailed card (obf-1296).
    harness.get_by_label("050 471").click();
    harness.run();
    assert_eq!(kept.last().as_deref(), Some("050471"));
    assert_eq!(harness.state().selected_note(), None);
    Ok(())
}

#[test]
fn a_click_on_the_detailed_cards_code_copies_it_and_leaves_the_card() -> TestResult {
    let (store, _, _) = clocked_store(RFC_TIME)?;
    let id = bank_login(&store)?;
    Logins::new(&store).set_one_time_code(&id, Some(&rfc_link()))?;
    let kept = Kept::new();
    let mut harness = window(&store, Selection::All, (&kept.copied, &kept.opened));
    assert!(
        harness
            .query_by_role_and_label(Role::Button, "Copy one-time code")
            .is_none()
    );
    // The pointer's click on the code (obf-1296): copied, its digits
    // alone, and the card neither selected nor opened.
    harness.get_by_label("081 804").click();
    harness.run();
    assert_eq!(kept.last().as_deref(), Some("081804"));
    assert_eq!(harness.state().selected_note(), None);
    assert!(harness.state().selected_cards().is_empty());
    assert!(shows(&harness, "081 804"));
    // Emptied as the page's copy is, 32 seconds on.
    harness.run_steps(128);
    assert_eq!(kept.last().as_deref(), Some(""));
    Ok(())
}
