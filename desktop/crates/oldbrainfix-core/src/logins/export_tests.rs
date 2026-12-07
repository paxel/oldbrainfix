//! What a Login's export carries with and without its secrets (obf-1200,
//! ADR 0064), as the Dart core's `login_exports_test.dart`: its username
//! and addresses always, its password and one-time code only when the
//! person said so, in every export.

use std::collections::HashSet;

use chrono::{DateTime, Utc};
use serde_json::Value;

use super::*;
use crate::packs::{OpenedPack, Pack, PackError};
use crate::sent::SentItem;
use crate::share;
use crate::signing::SigningKey;
use crate::store::tests::ticking;
use crate::{OwnProfile, vault};

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;
type Made<T> = std::result::Result<T, Box<dyn std::error::Error>>;

const WITHOUT: &str = "Bank\nuser: emil\nhttps://bank.example\nGiro";
const WHOLE: &str = "Bank\nuser: emil\npass: geheim\notp: otpauth://totp/Bank?secret=JBSWY3DP\nhttps://bank.example\nGiro";
const OTP: &str = "otpauth://totp/Bank?secret=JBSWY3DP";

fn wall(at: DateTime<Utc>) -> chrono::NaiveDateTime {
    at.naive_utc()
}

/// A Device of its own person named `name`.
fn device(seed: u8, name: &str) -> Made<Store> {
    let store = Store::in_memory(ticking(), move || Ok(SigningKey::from_seed([seed; 32])))?;
    OwnProfile::new(&store).apply_defaults(name, None)?;
    OwnProfile::new(&store).rename(name)?;
    Ok(store)
}

/// Ann's Login of a bank with a password and a one-time code, and a
/// Plain Note beside it.
fn bank(ann: &Store) -> Made<(String, String)> {
    let notes = Notes::new(ann);
    let login = notes
        .capture(
            &format!("Bank\nuser: emil\npass: geheim\nhttps://bank.example\n{OTP}\nGiro"),
            None,
            None,
        )?
        .id;
    Logins::new(ann).make(&login)?;
    let plain = notes.capture("Milk", None, None)?.id;
    Ok((login, plain))
}

fn payload_of(bytes: &[u8]) -> Made<String> {
    let json: Value = serde_json::from_slice(bytes)?;
    Ok(json["pack"].as_str().ok_or("a payload")?.to_string())
}

/// The Pack file of `payload`, unsigned.
fn pack_file(payload: &str) -> Vec<u8> {
    let mut map = serde_json::Map::new();
    map.insert("pack".into(), Value::String(payload.into()));
    map.insert("type".into(), Value::String("oldbrainfix-pack".into()));
    Value::Object(map).to_string().into_bytes()
}

fn write(ann: &Store, login: &str, secrets: bool) -> Made<Vec<u8>> {
    let pack = ann.pack_of_with(login, &HashSet::new(), secrets)?;
    Ok(ann.write_pack(&pack, &pack.export_ticks(), false)?)
}

fn opened(store: &Store, bytes: &[u8]) -> Made<OpenedPack> {
    Ok(store
        .open_pack(bytes)?
        .map_err(|e| format!("not opened: {}", e.name()))?)
}

#[test]
fn the_export_text_keeps_the_username_and_addresses_the_secrets_only_when_asked() -> TestResult {
    let ann = device(1, "Ann")?;
    let (login, plain) = bank(&ann)?;
    let logins = Logins::new(&ann);
    assert_eq!(logins.export_text(&login, false)?.as_deref(), Some(WITHOUT));
    assert_eq!(logins.export_text(&login, true)?.as_deref(), Some(WHOLE));
    assert_eq!(logins.export_text(&plain, true)?, None);
    let given = Login {
        note_id: "note:x".into(),
        username: Some("emil".into()),
        password: Some("pw".into()),
        addresses: Vec::new(),
        one_time_code: None,
        passkeys: vec!["p1".into()],
    };
    assert_eq!(
        login_export_text("Site", &given, text_format::MARKDOWN, true),
        "Site\nuser: emil\npass: ||pw||"
    );
    assert_eq!(
        login_export_text("Site", &given, text_format::MARKDOWN, false),
        "Site\nuser: emil"
    );
    Ok(())
}

#[test]
fn an_export_counts_each_login_once_and_nothing_else() -> TestResult {
    let ann = device(1, "Ann")?;
    let (login, plain) = bank(&ann)?;
    let logins = Logins::new(&ann);
    assert_eq!(logins.holds_logins(&[&login, &plain, &login])?, 1);
    assert_eq!(logins.holds_logins(&[&plain])?, 0);
    assert_eq!(logins.holds_logins::<&str>(&[])?, 0);
    Ok(())
}

#[test]
fn copy_text_and_save_as_markdown_hand_along_the_export_text() -> TestResult {
    let ann = device(1, "Ann")?;
    let (login, _) = bank(&ann)?;
    let note = Notes::new(&ann).by_id(&login)?.ok_or("the Login")?;
    for (secrets, want) in [(false, WITHOUT), (true, WHOLE)] {
        let text = Logins::new(&ann)
            .export_text(&login, secrets)?
            .ok_or("a Login")?;
        let shared = share::login_share(&note, &text, &[], |_| String::new());
        assert_eq!(shared.text, want);
    }
    assert_eq!(
        share::note_share(&note, &[], |_| String::new()).text,
        "Bank\nGiro"
    );
    Ok(())
}

#[test]
fn a_pack_carries_the_secrets_only_when_asked() -> TestResult {
    let ann = device(1, "Ann")?;
    let (login, plain) = bank(&ann)?;
    assert_eq!(ann.pack_of(&login, &HashSet::new())?.logins(), 1);
    assert_eq!(ann.pack_of(&plain, &HashSet::new())?.logins(), 0);
    let left = payload_of(&write(&ann, &login, false)?)?;
    assert!(left.contains(r#""login":{"addresses":["https://bank.example"],"username":"emil"}"#));
    assert!(!left.contains("geheim") && !left.contains("JBSWY3DP"));
    let whole = payload_of(&write(&ann, &login, true)?)?;
    assert!(whole.contains(&format!(
        r#""login":{{"addresses":["https://bank.example"],"otp":"{OTP}","password":"geheim","username":"emil"}}"#
    )));
    Ok(())
}

#[test]
fn a_pack_lands_as_a_login_with_what_it_holds() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let (login, _) = bank(&ann)?;
    for secrets in [false, true] {
        let open = opened(&ben, &write(&ann, &login, secrets)?)?;
        assert_eq!(
            open.pack.notes.first().map(|n| n.kind()),
            Some(NoteKind::Login)
        );
        ben.add_pack(
            &open,
            &open.pack.all_keys(),
            true,
            &wall,
            "Pack",
            "From a Pack",
        )?;
    }
    let mut added = Vec::new();
    for n in Notes::new(&ben).all()? {
        if let Some(got) = Logins::new(&ben).by_note(&n.id)? {
            assert_eq!(n.text, "Bank\nGiro");
            added.push(got);
        }
    }
    assert_eq!(added.len(), 2);
    for got in &added {
        assert_eq!(got.username.as_deref(), Some("emil"));
        assert_eq!(got.addresses, ["https://bank.example"]);
    }
    let passwords: HashSet<Option<&str>> = added.iter().map(|g| g.password.as_deref()).collect();
    assert_eq!(passwords, HashSet::from([None, Some("geheim")]));
    let codes: HashSet<Option<&str>> = added.iter().map(|g| g.one_time_code.as_deref()).collect();
    assert_eq!(codes, HashSet::from([None, Some(OTP)]));
    Ok(())
}

#[test]
fn a_backups_pack_holds_the_secrets_feedbacks_never() -> TestResult {
    let ann = device(1, "Ann")?;
    bank(&ann)?;
    let of = |pack: &Pack| pack.notes.iter().find_map(|n| n.login.clone());
    let none = HashSet::new();
    let size_of = |_: &str, _: &str| -> Option<usize> { None };
    let everything = ann.pack_of_everything(&none, |a| a.name.clone(), &size_of)?;
    assert_eq!(
        of(&everything.pack).and_then(|l| l.password).as_deref(),
        Some("geheim")
    );
    let feedback = of(&ann.pack_of_all(&none)?).ok_or("the Login")?;
    assert_eq!(feedback.password, None);
    assert_eq!(feedback.one_time_code, None);
    assert_eq!(feedback.username.as_deref(), Some("emil"));
    Ok(())
}

#[test]
fn a_pack_whose_login_holds_a_line_break_or_is_a_list_too_is_none() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let (login, _) = bank(&ann)?;
    let payload = payload_of(&write(&ann, &login, true)?)?;
    for changed in [
        payload.replacen(r#""emil""#, r#""em\nil""#, 1),
        payload.replacen(r#""geheim""#, r#""geh\reim""#, 1),
        payload.replacen(r#""geheim""#, r#""""#, 1),
        payload.replacen(r#""geheim""#, "42", 1),
        payload.replacen(r#"["https://bank.example"]"#, r#""bank.example""#, 1),
        payload.replacen(
            r#""login":"#,
            r#""lines":[],"list":"checklist","login":"#,
            1,
        ),
    ] {
        assert_ne!(changed, payload);
        assert_eq!(
            ben.open_pack(&pack_file(&changed))?.err(),
            Some(PackError::NotAPack),
            "{changed}"
        );
    }
    assert_eq!(opened(&ben, &pack_file(&payload))?.pack.notes.len(), 1);
    Ok(())
}

#[test]
fn a_sent_item_carries_the_secrets_only_when_asked() -> TestResult {
    let ann = device(1, "Ann")?;
    let (login, plain) = bank(&ann)?;
    let left = ann.sent_item_of(&login, false)?;
    let fields = left.login.clone().ok_or("the Login's fields")?;
    assert_eq!(fields.username.as_deref(), Some("emil"));
    assert_eq!(fields.password, None);
    assert!(!left.encode()?.contains("geheim"));
    let whole = ann.sent_item_with(&login, false, true)?;
    assert_eq!(
        whole.login.as_ref().and_then(|l| l.password.as_deref()),
        Some("geheim")
    );
    let again = SentItem::parse(&whole.encode()?).ok_or("parsed")?;
    assert_eq!(again.login, whole.login);
    assert_eq!(ann.sent_item_of(&plain, false)?.login, None);
    Ok(())
}

#[test]
fn a_sent_item_lands_as_a_login_with_what_it_holds_an_update_leaving_it() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let (login, _) = bank(&ann)?;
    let first = ben
        .open_sent_item(&ann.send_note(&login, None, false)?)?
        .map_err(|_| "opened")?;
    let id = ben
        .accept_sent_item(&first.item, false)?
        .ok_or("accepted")?;
    assert_eq!(
        Notes::new(&ben).by_id(&id)?.map(|n| n.text).as_deref(),
        Some("Bank\nGiro")
    );
    let got = Logins::new(&ben).by_note(&id)?.ok_or("a Login")?;
    assert_eq!(got.username.as_deref(), Some("emil"));
    assert_eq!(got.addresses, ["https://bank.example"]);
    assert_eq!(got.password, None);
    assert_eq!(got.one_time_code, None);

    // The next file is an update: the fields stay as they are here.
    Logins::new(&ben).set_username(&id, Some("kept"))?;
    let update = ben
        .open_sent_item(&ann.send_note_with(&login, None, false, true)?)?
        .map_err(|_| "update")?;
    assert_eq!(
        ben.accept_sent_item(&update.item, false)?.as_deref(),
        Some(id.as_str())
    );
    let after = Logins::new(&ben).by_note(&id)?.ok_or("a Login")?;
    assert_eq!(after.username.as_deref(), Some("kept"));
    assert_eq!(after.password, None);

    let cy = device(3, "Cy")?;
    let whole = cy
        .open_sent_item(&ann.send_note_with(&login, None, false, true)?)?
        .map_err(|_| "whole")?;
    let held = cy.accept_sent_item(&whole.item, false)?.ok_or("accepted")?;
    let got = Logins::new(&cy).by_note(&held)?.ok_or("a Login")?;
    assert_eq!(got.password.as_deref(), Some("geheim"));
    assert_eq!(got.one_time_code.as_deref(), Some(OTP));
    Ok(())
}

#[test]
fn a_sent_item_whose_login_holds_a_line_break_or_is_a_list_too_is_none() -> TestResult {
    let ann = device(1, "Ann")?;
    let (login, _) = bank(&ann)?;
    let text = ann.sent_item_with(&login, false, true)?.encode()?;
    assert!(SentItem::parse(&text).is_some());
    for changed in [
        text.replacen(r#""emil""#, r#""em\nil""#, 1),
        text.replacen(r#""geheim""#, r#""""#, 1),
        text.replacen(r#""login":"#, r#""lines":[],"login":"#, 1),
    ] {
        assert_ne!(changed, text);
        assert!(SentItem::parse(&changed).is_none(), "{changed}");
    }
    Ok(())
}

#[test]
fn an_axt_record_holds_the_export_text_its_title_the_notes_own() -> TestResult {
    let ann = device(1, "Ann")?;
    let (login, _) = bank(&ann)?;
    let text = |value: &axt_protocol::Value, name: &str| match value.field(name) {
        Some(axt_protocol::Value::String(text)) => text.clone(),
        other => format!("{other:?}"),
    };
    let (kind, left) = ann.axt_record_of(&login)?.ok_or("a record")?;
    assert_eq!(kind, crate::axt::types::NOTE);
    assert_eq!(text(&left, "title"), "Bank");
    assert_eq!(text(&left, "text"), WITHOUT);
    let (_, whole) = ann.axt_record_with(&login, true)?.ok_or("a record")?;
    assert!(text(&whole, "text").contains("pass: geheim"));
    assert_eq!(text(&whole, "title"), "Bank");
    Ok(())
}

#[test]
fn a_vault_carries_the_secrets_only_when_asked_and_reads_them_back() -> TestResult {
    let ann = device(1, "Ann")?;
    bank(&ann)?;
    let area = |a: &crate::places::Area| a.name.clone();
    let topic = |t: &crate::places::Topic| t.name.clone();
    let names = vault::VaultNames {
        area: &area,
        topic: &topic,
        unsorted: "Unsorted",
        untitled: "Untitled",
    };
    for secrets in [false, true] {
        let dir = tempfile::tempdir()?;
        let out = vault::export_with(&ann, dir.path(), &names, &wall, secrets, &|_, _| {})?;
        let mut files = Vec::new();
        for entry in walkdir(&out.folder)? {
            let text = std::fs::read_to_string(&entry)?;
            if text.contains("Bank") {
                files.push(text);
            }
        }
        let [file] = files.as_slice() else {
            return Err(format!("one file of the Login: {files:?}").into());
        };
        assert!(file.contains("kind: \"login\""), "{file}");
        assert!(file.contains("emil") && file.contains("https://bank.example"));
        assert_eq!(file.contains("geheim"), secrets, "{file}");
        assert_eq!(file.contains("JBSWY3DP"), secrets, "{file}");

        // A rebuild goes into an empty app only.
        let fresh = Store::in_memory(ticking(), || Ok(SigningKey::from_seed([2; 32])))?;
        vault::rebuild(&fresh, &out.folder, "Vault", &|_, _| {})?;
        let mut back = Vec::new();
        for n in Notes::new(&fresh).all()? {
            if let Some(got) = Logins::new(&fresh).by_note(&n.id)? {
                assert_eq!(n.text, "Bank\nGiro");
                back.push(got);
            }
        }
        let [got] = back.as_slice() else {
            return Err(format!("one Login back: {back:?}").into());
        };
        assert_eq!(got.username.as_deref(), Some("emil"));
        assert_eq!(got.addresses, ["https://bank.example"]);
        assert_eq!(got.password.is_some(), secrets);
        assert_eq!(got.one_time_code.is_some(), secrets);
    }
    Ok(())
}

/// Every file under `dir`.
fn walkdir(dir: &std::path::Path) -> Made<Vec<std::path::PathBuf>> {
    let mut out = Vec::new();
    for entry in std::fs::read_dir(dir)? {
        let path = entry?.path();
        if path.is_dir() {
            out.extend(walkdir(&path)?);
        } else {
            out.push(path);
        }
    }
    Ok(out)
}
