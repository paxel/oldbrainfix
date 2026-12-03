use super::*;
use crate::imports::{ImportFile, Imports, MAX_PASSWORD_BYTES};
use crate::logins::{Logins, keys as login_keys};
use crate::notes::Notes;
use crate::places::Places;
use crate::signing::SigningKey;
use crate::store::Store;
use chrono::{DateTime, TimeZone, Utc};

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// The header rows of the exports, as each manager writes it, as the
/// Dart core's test has them.
const HEADERS: [(PasswordExport, &str); 6] = [
    (PasswordExport::Chrome, "name,url,username,password,note"),
    (
        PasswordExport::Firefox,
        concat!(
            r#""url","username","password","httpRealm","formActionOrigin","guid","#,
            r#""timeCreated","timeLastUsed","timePasswordChanged""#
        ),
    ),
    (
        PasswordExport::Apple,
        "Title,URL,Username,Password,Notes,OTPAuth",
    ),
    (
        PasswordExport::Bitwarden,
        concat!(
            "folder,favorite,type,name,notes,fields,reprompt,login_uri,",
            "login_username,login_password,login_totp"
        ),
    ),
    (
        PasswordExport::KeepassXc,
        concat!(
            r#""Group","Title","Username","Password","URL","Notes","TOTP","Icon","#,
            r#""Last Modified","Created""#
        ),
    ),
    (
        PasswordExport::Keepass,
        r#""Account","Login Name","Password","Web Site","Comments""#,
    ),
];

fn header(export: PasswordExport) -> &'static str {
    HEADERS
        .iter()
        .find(|(e, _)| *e == export)
        .map_or("", |(_, h)| *h)
}

fn owned(rows: &[&[&str]]) -> Vec<Vec<String>> {
    rows.iter()
        .map(|r| r.iter().map(|f| f.to_string()).collect())
        .collect()
}

#[test]
fn the_rows_are_apart_by_commas_and_line_breaks() {
    assert_eq!(records("a,b\nc,d\n"), owned(&[&["a", "b"], &["c", "d"]]));
    assert_eq!(records("a,b\nc,d"), owned(&[&["a", "b"], &["c", "d"]]));
    assert!(records("").is_empty());
    assert_eq!(records("a,\n,\n"), owned(&[&["a", ""], &["", ""]]));
}

#[test]
fn quotes_keep_commas_line_breaks_and_doubled_quotes() {
    assert_eq!(
        records("\"a,b\",\"say \"\"hi\"\"\",\"x\ny\"\nz"),
        owned(&[&["a,b", "say \"hi\"", "x\ny"], &["z"]])
    );
    assert_eq!(records(r#""","""""#), owned(&[&["", "\""]]));
}

#[test]
fn a_quote_not_at_a_field_start_and_what_follows_a_closing_one_stay() {
    assert_eq!(
        records(r#"pa"ss,"q"x,"open"#),
        owned(&[&["pa\"ss", "qx", "open"]])
    );
    assert_eq!(
        records("\"never closed,\nstill"),
        owned(&[&["never closed,\nstill"]])
    );
}

#[test]
fn an_export_is_known_by_its_header_row_and_no_other_claims_it() {
    for (export, text) in HEADERS {
        let header = records(text);
        let [row] = header.as_slice() else {
            panic!("one row: {text}");
        };
        assert_eq!(export_of(row), Some(export), "{text}");
    }
    let names = |names: &[&str]| names.iter().map(|n| n.to_string()).collect::<Vec<_>>();
    // Firefox's three columns alone, and Apple's without OTPAuth, are no
    // export known here.
    assert_eq!(export_of(&names(&["url", "username", "password"])), None);
    assert_eq!(
        export_of(&names(&["Title", "URL", "Username", "Password"])),
        None
    );
    // In any case and with blanks around.
    assert_eq!(
        export_of(&names(&[" NAME ", "Url", "userName", "PASSWORD"])),
        Some(PasswordExport::Chrome)
    );
    assert_eq!(read("a,b,c\n1,2,3\n"), None);
    assert_eq!(read("\n\n"), None);
}

#[test]
fn chrome_makes_logins_an_app_by_its_package() -> TestResult {
    let text = format!(
        concat!(
            "\n{}\n",
            "Example,https://www.example.com/login,emil,geheim,\"Line one\nLine two\"\n",
            ",android://AbC-_x==@com.example.app/,,pin1234,\n",
            "Mail,https://mail.example.org,emil@example.org,,\n",
            "No secret,,someone,,\n",
            ",,,,\n"
        ),
        header(PasswordExport::Chrome)
    );
    let read = read(&text).ok_or("an export")?;
    assert_eq!(read.export, PasswordExport::Chrome);
    assert_eq!(read.no_secret, 1);
    assert_eq!(read.not_login, 0);
    let names: Vec<&str> = read.logins.iter().map(|l| l.name.as_str()).collect();
    assert_eq!(names, ["Example", "", "Mail"]);
    let [example, app, mail] = read.logins.as_slice() else {
        return Err("three Logins".into());
    };
    assert_eq!(example.description, "Line one\nLine two");
    assert_eq!(example.login.username.as_deref(), Some("emil"));
    assert_eq!(example.login.password.as_deref(), Some("geheim"));
    assert_eq!(example.login.addresses, ["https://www.example.com/login"]);
    assert_eq!(app.login.addresses, ["androidapp://com.example.app"]);
    assert_eq!(app.login.username, None);
    // An address alone is taken, without a password.
    assert_eq!(mail.login.password, None);
    Ok(())
}

#[test]
fn firefox_is_named_by_the_host_of_its_address() -> TestResult {
    let text = format!(
        concat!(
            "{}\n",
            r#""https://www.example.com","emil","pw","","https://www.example.com","#,
            r#""{{guid}}","1700000000000","1700000000000","1700000000000""#,
            "\n"
        ),
        header(PasswordExport::Firefox)
    );
    let read = read(&text).ok_or("an export")?;
    assert_eq!(read.export, PasswordExport::Firefox);
    let [login] = read.logins.as_slice() else {
        return Err("one Login".into());
    };
    assert_eq!(login.name, "example.com");
    assert_eq!(login.description, "");
    Ok(())
}

#[test]
fn bitwarden_skips_its_notes_and_takes_several_addresses_fields_and_folder() -> TestResult {
    let text = format!(
        concat!(
            "{}\n",
            "Mail,1,login,Webmail,\"Note\",\"PIN: 1234\nCode: 9\",0,",
            "\"https://a.example,androidapp://com.example.mail, https://a.example\",",
            " emil ,\"p,w\",\"otpauth://totp/A?secret=JBSWY3DPEHPK3PXP\"\n",
            ",,note,Shopping list,milk,,0,,,,\n",
            ",,LOGIN,Bank,,,0,https://bank.example,,\"two\nlines\",\n"
        ),
        header(PasswordExport::Bitwarden)
    );
    let read = read(&text).ok_or("an export")?;
    assert_eq!(read.export, PasswordExport::Bitwarden);
    assert_eq!(read.not_login, 2);
    let [login] = read.logins.as_slice() else {
        return Err("one Login".into());
    };
    assert_eq!(login.name, "Webmail");
    assert_eq!(login.description, "Note\nPIN: 1234\nCode: 9\nMail");
    assert_eq!(login.login.username.as_deref(), Some("emil"));
    assert_eq!(login.login.password.as_deref(), Some("p,w"));
    assert_eq!(
        login.login.addresses,
        ["https://a.example", "androidapp://com.example.mail"]
    );
    assert_eq!(
        login.login.one_time_code.as_deref(),
        Some("otpauth://totp/A?secret=JBSWY3DPEHPK3PXP")
    );
    Ok(())
}

#[test]
fn keepassxc_keeps_the_group_as_the_last_line() -> TestResult {
    let text = format!(
        concat!(
            "{}\n",
            r#""Root/Mail","Webmail","emil","pw","https://mail.example","","#,
            r#""otpauth://totp/Webmail:emil?secret=JBSWY3DPEHPK3PXP&period=30"#,
            r#"&digits=6&issuer=Webmail","0","2024-01-01T00:00:00Z","#,
            r#""2024-01-01T00:00:00Z""#,
            "\n"
        ),
        header(PasswordExport::KeepassXc)
    );
    let read = read(&text).ok_or("an export")?;
    assert_eq!(read.export, PasswordExport::KeepassXc);
    let [login] = read.logins.as_slice() else {
        return Err("one Login".into());
    };
    assert_eq!(login.description, "Root/Mail");
    assert!(
        login
            .login
            .one_time_code
            .as_deref()
            .is_some_and(|c| c.starts_with("otpauth://"))
    );
    Ok(())
}

#[test]
fn apple_and_keepass_are_read_by_their_columns() -> TestResult {
    let apple = read(&format!(
        "{}\nexample.com (emil),https://example.com/,emil,pw,Note,\n",
        header(PasswordExport::Apple)
    ))
    .ok_or("an export")?;
    assert_eq!(apple.export, PasswordExport::Apple);
    let [login] = apple.logins.as_slice() else {
        return Err("one Login".into());
    };
    assert_eq!(login.name, "example.com (emil)");
    assert_eq!(login.login.one_time_code, None);
    let keepass = read(&format!(
        "{}\n\"Bank\",\"emil\",\"pw\",\"https://bank.example\",\"Comment\"\n",
        header(PasswordExport::Keepass)
    ))
    .ok_or("an export")?;
    assert_eq!(keepass.export, PasswordExport::Keepass);
    let [login] = keepass.logins.as_slice() else {
        return Err("one Login".into());
    };
    assert_eq!(login.login.username.as_deref(), Some("emil"));
    assert_eq!(login.description, "Comment");
    Ok(())
}

fn now() -> DateTime<Utc> {
    Utc.with_ymd_and_hms(2026, 12, 3, 12, 0, 0)
        .single()
        .unwrap_or_default()
}

fn store() -> Store {
    match Store::in_memory(Box::new(now), || Ok(SigningKey::from_seed([1; 32]))) {
        Ok(s) => s,
        Err(e) => panic!("store: {e}"),
    }
}

fn csv(name: &str, text: &str) -> ImportFile {
    ImportFile {
        name: name.into(),
        modified: None,
        bytes: text.as_bytes().to_vec(),
    }
}

#[test]
fn an_import_makes_a_login_of_each_row_its_secrets_never_in_its_text() -> TestResult {
    let store = store();
    Places::new(&store).add_area("From Chrome Passwords")?;
    let mut bytes = vec![0xef, 0xbb, 0xbf];
    bytes.extend(
        format!(
            concat!(
                "{}\r\n",
                "Example,https://example.com,emil,s3cret!,Note\r\n",
                "Second,https://second.example,ann,other,\r\n",
                "Nothing,,ann,,\r\n"
            ),
            header(PasswordExport::Chrome)
        )
        .bytes(),
    );
    let file = ImportFile {
        name: "Downloads/Chrome Passwords.csv".into(),
        modified: None,
        bytes,
    };
    let summary = Imports::new(&store).passwords("From Chrome Passwords", &file)?;
    assert_eq!(summary.password_export, Some(PasswordExport::Chrome));
    assert_eq!(summary.notes, 2);
    assert_eq!(summary.no_secret, 1);
    assert_eq!(summary.skipped(), 1);
    let area_id = summary.area_id.ok_or("the Area")?;
    let area = Places::new(&store)
        .area_by_id(&area_id)?
        .ok_or("the Area")?;
    assert_eq!(area.name, "From Chrome Passwords (2)");
    let made = Notes::new(&store).inside(&area_id)?;
    let mut texts: Vec<&str> = made.iter().map(|n| n.text.as_str()).collect();
    texts.sort_unstable();
    assert_eq!(texts, ["Example\nNote", "Second"]);
    assert!(made.iter().all(|n| n.captured == now()));
    let example = made
        .iter()
        .find(|n| n.text.starts_with("Example"))
        .ok_or("Example")?;
    let logins = Logins::new(&store);
    let first = logins.by_note(&example.id)?.ok_or("a Login")?;
    assert_eq!(first.username.as_deref(), Some("emil"));
    assert_eq!(first.password.as_deref(), Some("s3cret!"));
    assert_eq!(first.addresses, ["https://example.com"]);
    for e in store.all_entries()? {
        if e.field == login_keys::PASSWORD {
            continue;
        }
        assert!(
            !e.value.as_deref().unwrap_or_default().contains("s3cret!"),
            "{}",
            e.field
        );
    }
    assert!(Notes::new(&store).unsorted()?.is_empty());
    assert!(logins.offers_passwords_area_for(&area_id)?);
    Ok(())
}

#[test]
fn an_import_says_what_a_file_is_not() -> TestResult {
    let store = store();
    let imports = Imports::new(&store);
    let other = imports.passwords("From list", &csv("list.csv", "a,b\n"))?;
    assert_eq!(other.area_id, None);
    assert_eq!(other.not_passwords, 1);
    assert_eq!(other.password_export, None);
    let zero = ImportFile {
        name: "x.csv".into(),
        modified: None,
        bytes: vec![0x61, 0, 0x62],
    };
    assert_eq!(imports.passwords("From x", &zero)?.not_text, 1);
    let large = ImportFile {
        name: "big.csv".into(),
        modified: None,
        bytes: vec![0; MAX_PASSWORD_BYTES + 1],
    };
    assert_eq!(imports.passwords("From big", &large)?.too_large, 1);
    let empty = imports.passwords(
        "From empty",
        &csv(
            "empty.csv",
            &format!("{}\n,,,,\n", header(PasswordExport::Chrome)),
        ),
    )?;
    assert_eq!(empty.area_id, None);
    assert_eq!(empty.password_export, Some(PasswordExport::Chrome));
    assert!(Places::new(&store).areas()?.is_empty());
    Ok(())
}

#[test]
fn the_imported_area_is_offered_for_passwords_key_and_hidden_from_ai() -> TestResult {
    let store = store();
    let summary = Imports::new(&store).passwords(
        "From logins",
        &csv(
            "logins.csv",
            &format!(
                "{}\nA,https://a.example,u,p,\n",
                header(PasswordExport::Chrome)
            ),
        ),
    )?;
    let area_id = summary.area_id.ok_or("the Area")?;
    let logins = Logins::new(&store);
    assert!(logins.offers_passwords_area_for(&area_id)?);
    assert!(!logins.offers_passwords_area_for("area:gone")?);
    let area = logins.make_passwords_area_of(&area_id)?;
    assert_eq!(area.icon.as_deref(), Some("key"));
    assert!(store.is_marked_hidden_from_ai(&area_id)?);
    assert!(!logins.offers_passwords_area_for(&area_id)?);
    Ok(())
}
