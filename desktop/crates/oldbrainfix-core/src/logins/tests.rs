use serde_json::{Value, json};

use super::*;
use crate::ai_tools::ToolContent;
use crate::checklists::Checklists;
use crate::note_history::{NoteChangeKind, NoteHistory};
use crate::search::Search;
use crate::store::tests::store;

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;
type Made<T> = std::result::Result<T, Box<dyn std::error::Error>>;

fn capture(store: &Store, text: &str) -> Made<String> {
    Ok(Notes::new(store).capture(text, None, None)?.id)
}

/// The Login of the Note `id`, which must be one.
fn login(store: &Store, id: &str) -> Made<Login> {
    Ok(Logins::new(store)
        .by_note(id)?
        .ok_or(format!("{id} is a Login"))?)
}

fn text_of(store: &Store, id: &str) -> Made<String> {
    Ok(Notes::new(store).by_id(id)?.ok_or("the Note")?.text)
}

fn utc(t: chrono::DateTime<chrono::Utc>) -> chrono::NaiveDateTime {
    t.naive_utc()
}

/// What the tool `name` hands out for `args`, as text.
fn tool_text(store: &Store, name: &str, args: &Value) -> Made<String> {
    let out = store.read_tool(name, args, &utc);
    let [ToolContent::Text(text)] = &out.content[..] else {
        return Err(format!("no text: {out:?}").into());
    };
    Ok(text.clone())
}

#[test]
fn its_labelled_lines_and_its_address_fill_the_fields() {
    let made = login_of_text(
        "Amazon\nuser: emil@example.org\nPass: geheim 42\nhttps://www.amazon.de/login\nCustomer 123",
        false,
    );
    assert_eq!(made.name, "Amazon");
    assert_eq!(made.username.as_deref(), Some("emil@example.org"));
    assert_eq!(made.password.as_deref(), Some("geheim 42"));
    assert_eq!(made.addresses, ["https://www.amazon.de/login"]);
    assert_eq!(made.one_time_code, None);
    assert_eq!(made.description, "Customer 123");
}

#[test]
fn several_labels_share_a_line_a_comma_before_each() {
    let made = login_of_text("Mail\nuser: emil, pass: link->locked/emailpass.md", false);
    assert_eq!(made.username.as_deref(), Some("emil"));
    assert_eq!(made.password.as_deref(), Some("link->locked/emailpass.md"));
    assert_eq!(made.description, "");
    assert_eq!(
        login_of_text("X\npw: a, b, c", false).password.as_deref(),
        Some("a, b, c")
    );
}

#[test]
fn german_labels_an_app_and_a_one_time_code_link_fill_theirs() {
    let made = login_of_text(
        "Bank\nBenutzername: 4711\nKENNWORT: x y\napp: de.bank.app\nurl: bank.de\notpauth://totp/Bank?secret=ABC",
        false,
    );
    assert_eq!(made.username.as_deref(), Some("4711"));
    assert_eq!(made.password.as_deref(), Some("x y"));
    assert_eq!(made.addresses, ["androidapp://de.bank.app", "bank.de"]);
    assert_eq!(
        made.one_time_code.as_deref(),
        Some("otpauth://totp/Bank?secret=ABC")
    );
}

#[test]
fn a_second_value_an_empty_one_and_other_lines_stay_as_written() {
    let made = login_of_text(
        "X\n\npass: one\nnote: two\npass: two\nuser:\nuser: a, pass: b\n\n",
        false,
    );
    assert_eq!(made.password.as_deref(), Some("one"));
    assert_eq!(made.username, None);
    assert_eq!(
        made.description,
        "note: two\npass: two\nuser:\nuser: a, pass: b"
    );
}

#[test]
fn without_a_name_line_it_is_named_by_its_first_web_address() {
    let made = login_of_text(
        "androidapp://org.example\nhttps://user@WWW.example.org:8080/a?b\nuser: x",
        false,
    );
    assert_eq!(made.name, "example.org");
    assert_eq!(made.description, "");
    assert_eq!(login_of_text("user: x", false).name, "");
}

#[test]
fn a_formatted_text_is_read_as_it_shows() {
    let made = login_of_text(
        "# Shop\n**pass:** ||a\\*b||\n- user: emil\n> https://shop.example",
        true,
    );
    assert_eq!(made.name, "# Shop");
    assert_eq!(made.password.as_deref(), Some("a*b"));
    assert_eq!(made.username.as_deref(), Some("emil"));
    assert_eq!(made.addresses, ["https://shop.example"]);
}

#[test]
fn make_a_login_offers_every_line_as_it_shows_once() {
    assert_eq!(
        login_lines("Amazon\n\n user: emil \nAmazon\nhttps://amazon.de\n", false),
        ["Amazon", "user: emil", "https://amazon.de"]
    );
    assert_eq!(
        login_lines("# Shop\n**pass:** ||a\\*b||", true),
        ["Shop", "pass: a*b"]
    );
}

#[test]
fn a_line_picked_gives_the_value_its_label_fills() {
    assert_eq!(login_line_value("user: bob", keys::USERNAME), "bob");
    assert_eq!(
        login_line_value("user: emil, pass: geheim", keys::PASSWORD),
        "geheim"
    );
    assert_eq!(login_line_value("url: bank.de", keys::ADDRESSES), "bank.de");
    assert_eq!(
        login_line_value("app: de.bank", keys::ADDRESSES),
        "androidapp://de.bank"
    );
    // Another field's line, or one without a label, goes as it is.
    assert_eq!(login_line_value("user: bob", keys::PASSWORD), "user: bob");
    assert_eq!(login_line_value("s3cret", keys::PASSWORD), "s3cret");
}

#[test]
fn make_a_login_as_it_starts_is_the_kind_badge() -> TestResult {
    let store = store();
    let text = "Amazon\nuser: emil\npass: geheim\nhttps://amazon.de\nurl: amazon.com\nNote";
    let badge = capture(&store, text)?;
    let wizard = capture(&store, text)?;
    let logins = Logins::new(&store);
    logins.make(&badge)?;
    let made = login_of_text(text, false);
    logins.make_with(
        &wizard,
        made.username.as_deref().unwrap_or(""),
        made.password.as_deref().unwrap_or(""),
        made.addresses.first().map_or("", String::as_str),
    )?;
    assert_eq!(text_of(&store, &wizard)?, text_of(&store, &badge)?);
    let (a, b) = (login(&store, &badge)?, login(&store, &wizard)?);
    assert_eq!(b.username, a.username);
    assert_eq!(b.password, a.password);
    assert_eq!(b.addresses, ["https://amazon.de", "amazon.com"]);
    assert_eq!(b.addresses, a.addresses);
    Ok(())
}

#[test]
fn make_a_login_takes_the_values_picked_and_typed() -> TestResult {
    let store = store();
    let id = capture(
        &store,
        "Bank\nemil@example.org\nuser: 4711\nhttps://bank.de\nbank.com",
    )?;
    let logins = Logins::new(&store);
    logins.make_with(&id, "emil@example.org", "typed one", "bank.com")?;
    let made = login(&store, &id)?;
    assert_eq!(made.username.as_deref(), Some("emil@example.org"));
    assert_eq!(made.password.as_deref(), Some("typed one"));
    assert_eq!(made.addresses, ["bank.com"]);
    assert_eq!(text_of(&store, &id)?, "Bank\nemil@example.org\nbank.com");
    let empty = capture(&store, "Site\nuser: x")?;
    logins.make_with(&empty, "", "", "")?;
    assert_eq!(login(&store, &empty)?.username, None);
    let list = capture(&store, "Trip")?;
    Checklists::new(&store).make(&list)?;
    assert!(logins.make_with(&list, "", "", "").is_err());
    Ok(())
}

#[test]
fn make_a_login_takes_the_passwords_line_out_of_the_text() -> TestResult {
    let store = store();
    let logins = Logins::new(&store);
    let id = capture(&store, "Bank\nsecret 42\nNote")?;
    logins.make_with(&id, "", "secret 42", "")?;
    assert_eq!(login(&store, &id)?.password.as_deref(), Some("secret 42"));
    assert_eq!(text_of(&store, &id)?, "Bank\nNote");
    // A labelled line the badge left gives its value, and leaves too.
    let two = capture(&store, "Mail\npass: one\npass: two\nhi")?;
    logins.make_with(&two, "", "two", "")?;
    assert_eq!(text_of(&store, &two)?, "Mail\nhi");
    // A typed one found in no line takes none; a username line stays.
    let typed = capture(&store, "Shop\nada")?;
    logins.make_with(&typed, "ada", "x", "")?;
    assert_eq!(text_of(&store, &typed)?, "Shop\nada");
    Ok(())
}

#[test]
fn making_a_login_takes_its_fields_out_of_the_text() -> TestResult {
    let store = store();
    let logins = Logins::new(&store);
    let id = capture(
        &store,
        "Amazon\nuser: emil\npass: geheim\nhttps://amazon.de\nNote",
    )?;
    assert!(logins.may_make(&id)?);
    logins.make(&id)?;
    assert_eq!(NoteKind::of(&store, &id)?, NoteKind::Login);
    assert_eq!(text_of(&store, &id)?, "Amazon\nNote");
    let made = login(&store, &id)?;
    assert_eq!(made.username.as_deref(), Some("emil"));
    assert_eq!(made.password.as_deref(), Some("geheim"));
    assert_eq!(made.addresses, ["https://amazon.de"]);
    assert!(!logins.may_make(&id)?);
    assert!(!Checklists::new(&store).may_make(&id)?);
    assert!(logins.make(&id).is_err());
    Ok(())
}

#[test]
fn back_to_a_plain_note_its_fields_are_lines_again() -> TestResult {
    let store = store();
    let logins = Logins::new(&store);
    let id = capture(
        &store,
        "Bank\nuser: 4711\npass: x y\notp: otpauth://totp/B\nhi",
    )?;
    logins.make(&id)?;
    logins.set_addresses(&id, &[" bank.de ", "https://bank.de", "bank.de"])?;
    logins.to_plain(&id)?;
    assert_eq!(NoteKind::of(&store, &id)?, NoteKind::Plain);
    assert_eq!(
        text_of(&store, &id)?,
        "Bank\nuser: 4711\npass: x y\notp: otpauth://totp/B\nurl: bank.de\nhttps://bank.de\nhi"
    );
    for field in keys::FROM_TEXT {
        assert_eq!(store.current(&id, field)?, None, "{field}");
    }
    logins.make(&id)?;
    let again = login(&store, &id)?;
    assert_eq!(again.username.as_deref(), Some("4711"));
    assert_eq!(again.password.as_deref(), Some("x y"));
    assert_eq!(again.one_time_code.as_deref(), Some("otpauth://totp/B"));
    assert_eq!(again.addresses, ["bank.de", "https://bank.de"]);
    assert_eq!(text_of(&store, &id)?, "Bank\nhi");
    Ok(())
}

#[test]
fn in_a_formatted_text_the_secrets_go_back_covered() -> TestResult {
    let store = store();
    let logins = Logins::new(&store);
    let id = Notes::new(&store)
        .capture_as("Shop", text_format::MARKDOWN, None, None)?
        .id;
    logins.make(&id)?;
    logins.set_username(&id, Some("a*b"))?;
    logins.set_password(&id, Some("p|q*"))?;
    logins.to_plain(&id)?;
    let text = text_of(&store, &id)?;
    assert_eq!(text, "Shop\nuser: a\\*b\npass: ||p\\|q\\*||");
    assert_eq!(markdown::plain(&text), "Shop\nuser: a*b\npass: p|q*");
    logins.make(&id)?;
    assert_eq!(login(&store, &id)?.password.as_deref(), Some("p|q*"));
    assert_eq!(login(&store, &id)?.username.as_deref(), Some("a*b"));
    Ok(())
}

#[test]
fn its_passkeys_stay_on_the_note_and_come_back_with_it() -> TestResult {
    let store = store();
    let logins = Logins::new(&store);
    let id = capture(&store, "Site\npass: s")?;
    logins.make(&id)?;
    store.append(&id, &keys::passkey("cred-1"), Some("{}"), None)?;
    assert_eq!(login(&store, &id)?.passkeys, ["cred-1"]);
    logins.to_plain(&id)?;
    assert_eq!(
        store.current(&id, &keys::passkey("cred-1"))?.as_deref(),
        Some("{}")
    );
    logins.make(&id)?;
    assert_eq!(login(&store, &id)?.passkeys, ["cred-1"]);
    assert_eq!(login(&store, &id)?.password.as_deref(), Some("s"));
    Ok(())
}

#[test]
fn without_words_it_goes_by_its_kind() -> TestResult {
    let store = store();
    let id = capture(&store, "user: x\npass: y")?;
    Logins::new(&store).make(&id)?;
    let note = Notes::new(&store).by_id(&id)?.ok_or("the Note")?;
    assert_eq!(note.text, "");
    assert_eq!(note.wordless(), crate::notes::Wordless::Login);
    Ok(())
}

#[test]
fn its_fields_are_set_one_line_each_and_the_same_writes_nothing() -> TestResult {
    let store = store();
    let logins = Logins::new(&store);
    let id = capture(&store, "Site")?;
    logins.make(&id)?;
    assert!(logins.set_password(&id, Some("a\nb")).is_err());
    logins.set_username(&id, Some("  emil "))?;
    assert_eq!(login(&store, &id)?.username.as_deref(), Some("emil"));
    logins.set_password(&id, Some(" pw "))?;
    assert_eq!(login(&store, &id)?.password.as_deref(), Some(" pw "));
    let before = store.history(&id)?.len();
    logins.set_username(&id, Some("emil"))?;
    assert_eq!(store.history(&id)?.len(), before);
    logins.set_password(&id, Some(""))?;
    assert_eq!(login(&store, &id)?.password, None);
    let plain = capture(&store, "Plain")?;
    assert!(logins.set_password(&plain, Some("x")).is_err());
    Ok(())
}

/// A Login with a password, a one-time code and a passkey: its id.
fn secret_login(store: &Store) -> Made<String> {
    let logins = Logins::new(store);
    let id = capture(
        store,
        "Mail\nuser: emil\npass: Zebra-Kiwi-77\nhttps://mail.example",
    )?;
    logins.make(&id)?;
    logins.set_one_time_code(&id, Some("otpauth://totp/Mail?secret=QUOKKA"))?;
    store.append(
        &id,
        &keys::passkey("cred-1"),
        Some("{\"key\":\"WOMBAT\"}"),
        None,
    )?;
    Ok(id)
}

#[test]
fn search_finds_a_login_by_its_username_and_addresses_never_its_secrets() -> TestResult {
    let store = store();
    let id = secret_login(&store)?;
    for search in [Search::new(&store), Search::scanning(&store)] {
        for secret in ["Zebra-Kiwi", "QUOKKA", "WOMBAT"] {
            assert!(search.notes(secret, None)?.is_empty(), "{secret}");
        }
        for word in ["emil", "mail.example"] {
            let found: Vec<String> = search
                .notes(word, None)?
                .into_iter()
                .map(|n| n.id)
                .collect();
            assert_eq!(found, std::slice::from_ref(&id), "{word}");
        }
    }
    Ok(())
}

#[test]
fn ask_reads_a_login_without_its_secrets() -> TestResult {
    let store = store();
    let id = secret_login(&store)?;
    let read: Value = serde_json::from_str(&tool_text(&store, "read_note", &json!({"id": id}))?)?;
    assert_eq!(read["kind"], "login");
    assert_eq!(read["name"], "Mail");
    assert_eq!(
        read["login"],
        json!({
            "addresses": ["https://mail.example"],
            "hasOneTimeCode": true,
            "hasPasskey": true,
            "hasPassword": true,
            "username": "emil",
        })
    );
    for (name, args) in [
        ("read_note", json!({"id": id})),
        (
            "find_notes",
            json!({"words": ["emil", "Zebra", "QUOKKA", "WOMBAT"]}),
        ),
        ("list_new", json!({"since": "2026-01-01"})),
    ] {
        let out = tool_text(&store, name, &args)?;
        for secret in ["Zebra", "QUOKKA", "WOMBAT"] {
            assert!(!out.contains(secret), "{name} {secret}");
        }
    }
    let found: Value = serde_json::from_str(&tool_text(
        &store,
        "find_notes",
        &json!({"words": ["Zebra-Kiwi-77"]}),
    )?)?;
    assert_eq!(found["found"], 0);
    let plain = capture(&store, "Plain")?;
    let read: Value =
        serde_json::from_str(&tool_text(&store, "read_note", &json!({"id": plain}))?)?;
    assert_eq!(read["login"], Value::Null);
    Ok(())
}

#[test]
fn the_history_marks_a_logins_secrets() -> TestResult {
    let store = store();
    let id = secret_login(&store)?;
    Logins::new(&store).set_password(&id, Some("Yak-12"))?;
    let changes = NoteHistory::new(&store).of(&id)?;
    let passwords: Vec<(Option<String>, Option<String>)> = changes
        .iter()
        .filter(|c| c.kind == NoteChangeKind::LoginPassword)
        .map(|c| (c.before.clone(), c.after.clone()))
        .collect();
    assert_eq!(
        passwords,
        [
            (
                Some("Zebra-Kiwi-77".to_string()),
                Some("Yak-12".to_string())
            ),
            (None, Some("Zebra-Kiwi-77".to_string())),
        ]
    );
    let secret: Vec<NoteChangeKind> = changes
        .iter()
        .filter(|c| c.kind.secret())
        .map(|c| c.kind)
        .collect();
    assert!(secret.contains(&NoteChangeKind::LoginOneTimeCode));
    assert!(secret.iter().all(|k| matches!(
        k,
        NoteChangeKind::LoginPassword | NoteChangeKind::LoginOneTimeCode
    )));
    let username = changes
        .iter()
        .find(|c| c.kind == NoteChangeKind::LoginUsername)
        .ok_or("the username's change")?;
    assert_eq!(username.after.as_deref(), Some("emil"));
    assert!(!username.kind.secret());
    assert!(changes.iter().any(|c| c.kind == NoteChangeKind::Kind));
    Ok(())
}

#[test]
fn the_area_for_passwords_is_offered_for_the_first_login_only() -> TestResult {
    let store = store();
    let logins = Logins::new(&store);
    let first = capture(&store, "A\npass: 1")?;
    logins.make(&first)?;
    assert!(logins.offers_passwords_area(&first)?);
    let second = capture(&store, "B\npass: 2")?;
    logins.make(&second)?;
    assert!(!logins.offers_passwords_area(&second)?);
    Notes::new(&store).trash(&first)?;
    assert!(logins.offers_passwords_area(&second)?);
    store.set_hidden_from_ai(&second, true)?;
    assert!(!logins.offers_passwords_area(&second)?);
    let plain = capture(&store, "C")?;
    assert!(!logins.offers_passwords_area(&plain)?);
    Ok(())
}

#[test]
fn the_area_for_passwords_is_hidden_from_ai_and_holds_the_login() -> TestResult {
    let store = store();
    let logins = Logins::new(&store);
    let id = capture(&store, "A\npass: 1")?;
    logins.make(&id)?;
    let area = logins.make_passwords_area("Passwords", Some(&id))?;
    assert_eq!(area.name, "Passwords");
    assert_eq!(area.icon.as_deref(), Some("key"));
    assert!(store.is_marked_hidden_from_ai(&area.id)?);
    assert_eq!(
        Notes::new(&store).by_id(&id)?.ok_or("the Note")?.place,
        Some(area.id.clone())
    );
    assert!(store.is_hidden_from_ai(&id)?);
    assert!(!logins.offers_passwords_area(&id)?);
    Ok(())
}

/// Bytes from `start` on, each of the 256 once a round, as a random
/// source for tests.
fn counting(start: u8) -> impl FnMut(&mut [u8]) -> Result<()> {
    let mut next = start;
    move |bytes: &mut [u8]| {
        for b in bytes.iter_mut() {
            *b = next;
            next = next.wrapping_mul(29).wrapping_add(17);
        }
        Ok(())
    }
}

#[test]
fn a_password_made_is_20_characters_of_each_kind() -> TestResult {
    let rules = PasswordRules::default();
    for _ in 0..200 {
        let password = generate_password(&rules)?;
        assert_eq!(password.len(), 20);
        for kind in [
            PasswordRules::LETTER_CHARS,
            PasswordRules::DIGIT_CHARS,
            PasswordRules::SIGN_CHARS,
        ] {
            assert!(password.chars().any(|c| kind.contains(c)), "{password}");
        }
    }
    assert_ne!(generate_password(&rules)?, generate_password(&rules)?);
    Ok(())
}

#[test]
fn a_password_made_holds_only_the_kinds_switched_on() -> TestResult {
    let letters = PasswordRules::LETTER_CHARS;
    let digits = PasswordRules::DIGIT_CHARS;
    let signs = PasswordRules::SIGN_CHARS;
    let on = |length, letters, digits, signs| PasswordRules {
        length,
        letters,
        digits,
        signs,
    };
    for (start, rules, allowed) in [
        (3, on(20, true, true, false), format!("{letters}{digits}")),
        (5, on(20, false, true, false), digits.to_string()),
        (7, on(4, true, false, true), format!("{letters}{signs}")),
        (9, on(128, false, true, true), format!("{digits}{signs}")),
    ] {
        let password = generate_password_with(&rules, &mut counting(start))?;
        assert_eq!(password.len(), rules.length);
        assert!(password.chars().all(|c| allowed.contains(c)), "{password}");
        for kind in rules.kinds() {
            assert!(password.chars().any(|c| kind.contains(c)), "{password}");
        }
    }
    Ok(())
}

#[test]
fn a_password_is_refused_with_no_kind_or_a_length_out_of_range() {
    let none = PasswordRules {
        letters: false,
        digits: false,
        signs: false,
        ..PasswordRules::default()
    };
    assert!(generate_password(&none).is_err());
    for length in [3, 129] {
        let rules = PasswordRules {
            length,
            ..PasswordRules::default()
        };
        assert!(generate_password(&rules).is_err(), "{length}");
    }
}
