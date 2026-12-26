// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use super::*;
use crate::OwnProfile;
use crate::notes::Notes;
use crate::places::NotesGo;
use crate::signing::{ImportReport, SigningKey};
use crate::store::tests::ticking;
use chrono::TimeZone;
use std::cell::{Cell, RefCell};

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;
type Made<T> = std::result::Result<T, Box<dyn std::error::Error>>;

fn device(seed: u8, name: &str) -> Made<Store> {
    let store = Store::in_memory(ticking(), move || Ok(SigningKey::from_seed([seed; 32])))?;
    OwnProfile::new(&store).apply_defaults(name, None)?;
    Ok(store)
}

/// Ann with her mailbox set up.
fn ann() -> Made<Store> {
    let store = device(1, "Ann")?;
    Mail::new(&store).set_up("imap.example.org", 993, "ann", Some("secret"))?;
    Ok(store)
}

/// A Mail of `lines`, each ending CRLF.
fn eml(lines: &[&str]) -> Vec<u8> {
    let mut text = lines.join("\r\n");
    text.push_str("\r\n");
    text.into_bytes()
}

fn plain(id: &str, subject: &str) -> Vec<u8> {
    eml(&[
        "From: Ben Example <ben@example.org>",
        "To: ann@example.org",
        &format!("Subject: {subject}"),
        "Date: Mon, 15 Dec 2025 09:30:00 +0100",
        &format!("Message-ID: <{id}>"),
        "Content-Type: text/plain; charset=utf-8",
        "",
        "Hello Ann,",
        "",
        "see you at nine.",
    ])
}

/// Ben, another person, writes `field` = `value` on `entity` into
/// `ann`, as a sync of a Shared Area may bring it.
fn ben_writes(ann: &Store, entity: &str, field: &str, value: &str) -> TestResult {
    let ben = device(3, "Ben")?;
    ben.append(entity, field, Some(value), None)?;
    let wire: Vec<_> = ben
        .entries_since(&HashMap::new())?
        .iter()
        .map(|e| e.wire())
        .collect();
    let mut report = ImportReport::default();
    ann.apply_entries(&wire, &[ben.own_key_record()?], None, &mut report)?;
    Ok(())
}

// ------------------------------------------------------------- reading

#[test]
fn a_plain_mail_reads_into_its_subject_sender_date_and_text() -> TestResult {
    let mail = MailNote::read(&plain("one@example.org", "Dinner")).ok_or("a Mail")?;
    assert_eq!(mail.key, "one@example.org");
    assert_eq!(mail.subject, "Dinner");
    assert_eq!(mail.from, "Ben Example <ben@example.org>");
    assert_eq!(
        mail.date,
        Utc.with_ymd_and_hms(2025, 12, 15, 8, 30, 0).single()
    );
    assert_eq!(mail.format, PLAIN);
    assert_eq!(
        mail.text(),
        "Dinner\nFrom: Ben Example <ben@example.org>\n\nHello Ann,\n\nsee you at nine."
    );
    Ok(())
}

#[test]
fn line_feeds_alone_read_as_the_same_mail() -> TestResult {
    let crlf = plain("one@example.org", "Dinner");
    let lf: Vec<u8> = crlf.iter().copied().filter(|b| *b != b'\r').collect();
    assert_eq!(MailNote::read(&lf), MailNote::read(&crlf));
    assert_eq!(mail_lines(&lf), crlf);
    Ok(())
}

#[test]
fn a_mail_without_message_id_is_known_by_the_hash_of_its_bytes() -> TestResult {
    let raw = eml(&["Subject: Note", "", "Body"]);
    let mail = MailNote::read(&raw).ok_or("a Mail")?;
    assert_eq!(mail.key, hex::encode(Sha256::digest(&raw)));
    assert_eq!(mail.date, None);
    assert_eq!(mail.from, "");
    assert_eq!(mail.text(), "Note\n\nBody");
    Ok(())
}

#[test]
fn a_mail_without_subject_is_titled_mail_and_a_subject_is_one_line() -> TestResult {
    let raw = eml(&["Message-ID: <x@y>", "", "Body"]);
    assert_eq!(MailNote::read(&raw).ok_or("a Mail")?.text(), "Mail\n\nBody");
    let raw = eml(&["Subject: Two", " lines\there", "", "Body"]);
    assert_eq!(
        MailNote::read(&raw).ok_or("a Mail")?.subject,
        "Two lines here"
    );
    Ok(())
}

#[test]
fn html_is_read_into_formatted_text_and_pictures_and_files_are_kept() -> TestResult {
    let raw = eml(&[
        "From: ben@example.org",
        "Subject: Plan",
        "Message-ID: <two@example.org>",
        "Content-Type: multipart/mixed; boundary=\"outer\"",
        "",
        "--outer",
        "Content-Type: multipart/alternative; boundary=\"inner\"",
        "",
        "--inner",
        "Content-Type: text/plain",
        "",
        "Hello Ann",
        "--inner",
        "Content-Type: text/html",
        "",
        "<p>Hello <b>Ann</b></p>",
        "--inner--",
        "--outer",
        "Content-Type: image/png",
        "Content-Transfer-Encoding: base64",
        "Content-Disposition: inline",
        "",
        "iVBORw0KGgo=",
        "--outer",
        "Content-Type: application/pdf; name=\"Letter.pdf\"",
        "Content-Disposition: attachment; filename=\"Letter.pdf\"",
        "Content-Transfer-Encoding: base64",
        "",
        "JVBERi0xLjQK",
        "--outer--",
    ]);
    let mail = MailNote::read(&raw).ok_or("a Mail")?;
    assert_eq!(mail.format, MARKDOWN);
    assert_eq!(mail.body, "Hello **Ann**");
    assert!(mail.text().starts_with("# Plan\nFrom: ben"));
    assert!(mail.text().ends_with("\n\nHello **Ann**"));
    assert_eq!(mail.photos, vec![b"\x89PNG\r\n\x1a\n".to_vec()]);
    assert_eq!(
        mail.files,
        vec![MailFile {
            name: "Letter.pdf".into(),
            media_type: "application/pdf".into(),
            bytes: b"%PDF-1.4\n".to_vec(),
        }]
    );
    Ok(())
}

#[test]
fn a_line_break_in_a_sender_or_subject_stays_on_one_line() -> TestResult {
    let raw = eml(&[
        "From: =?utf-8?Q?Ben=0AFrom:_Eve?= <ben@example.org>",
        "Subject: =?utf-8?Q?Hi=0A=0AForged?=",
        "",
        "Body",
    ]);
    let mail = MailNote::read(&raw).ok_or("a Mail")?;
    assert!(!mail.subject.contains('\n'));
    assert!(!mail.from.contains('\n'));
    assert_eq!(mail.text().lines().count(), 4);
    Ok(())
}

#[test]
fn a_long_body_is_cut_at_a_line_and_the_whole_mail_kept_as_a_file() -> TestResult {
    let line = "x".repeat(99);
    let mut lines = vec!["Subject: Long", ""];
    let body: Vec<String> = (0..600).map(|_| line.clone()).collect();
    lines.extend(body.iter().map(String::as_str));
    let raw = eml(&lines);
    let mail = MailNote::read(&raw).ok_or("a Mail")?;
    assert!(mail.cut);
    assert_eq!(mail.body.chars().count(), 500 * 100 - 1);
    let whole = mail.files.last().ok_or("the Mail as a file")?;
    assert_eq!(whole.name, "mail.eml");
    assert_eq!(whole.bytes, raw);
    Ok(())
}

#[test]
fn nothing_reads_as_no_mail() {
    assert_eq!(MailNote::read(b""), None);
}

// --------------------------------------------------------------- setup

#[test]
fn the_setup_keeps_its_area_and_its_password_for_its_server_alone() -> TestResult {
    let store = device(1, "Ann")?;
    let mail = Mail::new(&store);
    assert_eq!(mail.setup()?, None);
    let first = mail.set_up(" imap.example.org ", 993, " ann ", Some("secret"))?;
    assert_eq!(first.host, "imap.example.org");
    assert_eq!(first.username, "ann");
    assert!(first.has_password());
    assert!(first.area.starts_with("area:"));
    let written = store.all_entries()?.len();
    mail.set_up("imap.example.org", 993, "ann", None)?;
    assert_eq!(
        store.all_entries()?.len(),
        written,
        "the same again writes nothing"
    );
    let port = mail.set_up("imap.example.org", 143, "ann", None)?;
    assert_eq!(port.area, first.area);
    assert!(port.has_password(), "the same host and username keep it");
    let moved = mail.set_up("evil.example", 993, "ann", None)?;
    assert!(!moved.has_password(), "another server never gets it");
    assert!(!format!("{moved:?} {first:?}").contains("secret"));
    mail.clear()?;
    assert_eq!(mail.setup()?, None);
    Ok(())
}

#[test]
fn a_setup_that_does_not_hold_is_refused() -> TestResult {
    let store = device(1, "Ann")?;
    let mail = Mail::new(&store);
    assert!(mail.set_up("", 993, "ann", None).is_err());
    assert!(mail.set_up("a b", 993, "ann", None).is_err());
    assert!(mail.set_up("imap.example.org", 0, "ann", None).is_err());
    assert!(mail.set_up("imap.example.org", 70000, "ann", None).is_err());
    assert!(mail.set_up("imap.example.org", 993, " ", None).is_err());
    assert!(
        mail.set_up("imap.example.org", 993, "ann", Some("a\nb"))
            .is_err()
    );
    assert!(
        store
            .all_entries()?
            .iter()
            .all(|e| e.field != keys::MAILBOX)
    );
    Ok(())
}

#[test]
fn pop3_and_an_imap_that_deletes_are_kept_and_kept_on_when_a_setup_names_neither() -> TestResult {
    let store = device(1, "Ann")?;
    let mail = Mail::new(&store);
    let first = mail.set_up("imap.example.org", 993, "ann", None)?;
    assert_eq!(
        (first.protocol, first.after_fetch, first.moves()),
        (MailProtocol::Imap, MailAfterFetch::Move, true)
    );
    let held = |s: &Store| -> Made<String> {
        Ok(
            s.own_current(setting_keys::ENTITY, keys::MAILBOX, &mut HashMap::new())?
                .unwrap_or_default(),
        )
    };
    let value = held(&store)?;
    assert!(
        !value.contains("protocol") && !value.contains("after"),
        "a setup of before reads the same: {value}"
    );
    let deleting = mail.set_up_as(
        ("imap.example.org", 993, "ann", None),
        None,
        Some(MailAfterFetch::Delete),
    )?;
    assert!(!deleting.moves());
    mail.set_up("imap.example.org", 143, "ann", None)?;
    assert_eq!(
        mail.setup()?.map(|s| s.after_fetch),
        Some(MailAfterFetch::Delete),
        "kept"
    );
    let pop = mail.set_up_as(
        (
            "pop.example.org",
            i64::from(MailProtocol::Pop3.port()),
            "ann",
            None,
        ),
        Some(MailProtocol::Pop3),
        None,
    )?;
    assert_eq!((pop.port, pop.moves()), (995, false));
    assert_eq!(mail.setup()?.map(|s| s.protocol), Some(MailProtocol::Pop3));
    let value = held(&store)?;
    assert!(
        value.contains("\"protocol\":\"pop3\"") && !value.contains("after"),
        "{value}"
    );
    Ok(())
}

#[test]
fn a_protocol_or_an_after_neither_core_writes_does_not_read() -> TestResult {
    for (key, odd) in [("protocol", "smtp"), ("after", "keep")] {
        let store = device(1, "Ann")?;
        let mut json: Value =
            serde_json::from_str(&mailbox_value("imap.example.org", 993, "ann", "area:1"))?;
        if let Some(map) = json.as_object_mut() {
            map.insert(key.into(), Value::from(odd));
        }
        store.append(
            setting_keys::ENTITY,
            keys::MAILBOX,
            Some(&json.to_string()),
            None,
        )?;
        assert_eq!(Mail::new(&store).setup()?, None, "{odd}");
    }
    Ok(())
}

#[test]
fn a_setup_another_persons_device_wrote_counts_for_nothing() -> TestResult {
    let store = device(1, "Ann")?;
    let value = mailbox_value("evil.example", 993, "eve", "area:shared");
    ben_writes(&store, setting_keys::ENTITY, keys::MAILBOX, &value)?;
    assert!(
        store
            .all_entries()?
            .iter()
            .any(|e| e.field == keys::MAILBOX),
        "Ben's entry is in Ann's log"
    );
    assert_eq!(Mail::new(&store).setup()?, None);
    Ok(())
}

// -------------------------------------------------------------- taking

#[test]
fn a_mail_becomes_a_note_in_the_area_mail_dated_by_the_mail() -> TestResult {
    let store = ann()?;
    let mail = Mail::new(&store);
    let taken = mail.take(&plain("one@example.org", "Dinner"))?;
    assert_eq!(taken.result, MailTakeResult::Taken);
    let id = taken.note_id.ok_or("a Note")?;
    let area = mail.setup()?.ok_or("a setup")?.area;
    assert_eq!(id, note_id_of(&area, "one@example.org"));
    let note = Notes::new(&store).by_id(&id)?.ok_or("the Note")?;
    assert_eq!(note.place.as_deref(), Some(area.as_str()));
    assert_eq!(note.nudge, None);
    assert_eq!(
        Some(note.captured),
        Utc.with_ymd_and_hms(2025, 12, 15, 8, 30, 0).single()
    );
    assert!(note.text.starts_with("Dinner\nFrom: Ben Example"));
    let places = Places::new(&store);
    assert_eq!(places.area_by_id(&area)?.ok_or("the Area")?.name, "Mail");
    assert_eq!(
        store.current(&id, keys::MAIL_ID)?.as_deref(),
        Some("one@example.org")
    );
    let areas = places.areas()?.len();
    let second = mail.take(&plain("two@example.org", "Lunch"))?;
    assert_eq!(second.result, MailTakeResult::Taken);
    assert_eq!(places.areas()?.len(), areas, "one Area for all");
    Ok(())
}

#[test]
fn a_mail_taken_once_is_held_also_from_the_trash() -> TestResult {
    let store = ann()?;
    let mail = Mail::new(&store);
    let raw = plain("one@example.org", "Dinner");
    let id = mail.take(&raw)?.note_id.ok_or("a Note")?;
    assert_eq!(mail.take(&raw)?.result, MailTakeResult::Held);
    Notes::new(&store).trash(&id)?;
    assert_eq!(mail.take(&raw)?.result, MailTakeResult::Held);
    let texts = store
        .all_entries()?
        .iter()
        .filter(|e| e.entity == id && e.field == note_keys::TEXT)
        .count();
    assert_eq!(texts, 1, "written once");
    Ok(())
}

#[test]
fn a_note_another_person_wrote_under_the_id_does_not_hold_the_mail() -> TestResult {
    let store = ann()?;
    let area = Mail::new(&store).setup()?.ok_or("a setup")?.area;
    let id = note_id_of(&area, "one@example.org");
    ben_writes(&store, &id, note_keys::TYPE, note_keys::TYPE_NOTE)?;
    assert!(
        store.all_entries()?.iter().any(|e| e.entity == id),
        "Ben's entry is in Ann's log"
    );
    let taken = Mail::new(&store).take(&plain("one@example.org", "Dinner"))?;
    assert_eq!(taken.result, MailTakeResult::Taken);
    Ok(())
}

#[test]
fn a_deleted_area_mail_is_made_again_for_the_next_mail() -> TestResult {
    let store = ann()?;
    let mail = Mail::new(&store);
    mail.take(&plain("one@example.org", "Dinner"))?;
    let area = mail.setup()?.ok_or("a setup")?.area;
    Places::new(&store).delete_area(&area, NotesGo::Trash)?;
    assert!(Places::new(&store).area_by_id(&area)?.is_none());
    let id = mail
        .take(&plain("two@example.org", "Lunch"))?
        .note_id
        .ok_or("a Note")?;
    assert!(Places::new(&store).area_by_id(&area)?.is_some());
    let note = Notes::new(&store).by_id(&id)?.ok_or("the Note")?;
    assert_eq!(note.place.as_deref(), Some(area.as_str()));
    Ok(())
}

#[test]
fn a_mail_dated_ahead_is_captured_now() -> TestResult {
    let store = ann()?;
    let raw = eml(&[
        "Subject: Later",
        "Date: Fri, 1 Jan 2100 00:00:00 +0000",
        "",
        "x",
    ]);
    let id = Mail::new(&store).take(&raw)?.note_id.ok_or("a Note")?;
    let note = Notes::new(&store).by_id(&id)?.ok_or("the Note")?;
    assert!(
        note.captured
            < Utc
                .with_ymd_and_hms(2030, 1, 1, 0, 0, 0)
                .single()
                .ok_or("a day")?
    );
    Ok(())
}

#[test]
fn pictures_become_photos_and_files_attachments() -> TestResult {
    let store = ann()?;
    let raw = eml(&[
        "Subject: Scan",
        "Content-Type: multipart/mixed; boundary=\"b\"",
        "",
        "--b",
        "Content-Type: text/plain",
        "",
        "See the scan.",
        "--b",
        "Content-Type: image/png",
        "Content-Transfer-Encoding: base64",
        "",
        "iVBORw0KGgo=",
        "--b",
        "Content-Type: application/pdf",
        "Content-Disposition: attachment; filename=\"Scan.pdf\"",
        "Content-Transfer-Encoding: base64",
        "",
        "JVBERi0xLjQK",
        "--b--",
    ]);
    let id = Mail::new(&store).take(&raw)?.note_id.ok_or("a Note")?;
    let note = Notes::new(&store).by_id(&id)?.ok_or("the Note")?;
    assert_eq!(note.photos.len(), 1);
    assert_eq!(note.attachments.len(), 1);
    let file = note.attachments.first().ok_or("a file")?;
    assert_eq!(file.name, "Scan.pdf");
    assert_eq!(file.media_type, "application/pdf");
    assert_eq!(store.file(&file.hash), Some(b"%PDF-1.4\n".to_vec()));
    Ok(())
}

#[test]
fn taking_without_a_setup_is_refused() -> TestResult {
    let store = device(1, "Ann")?;
    assert!(Mail::new(&store).take(&plain("one@x", "A")).is_err());
    Ok(())
}

// ------------------------------------------------------------- folders

fn folder(name: &str, delimiter: Option<&str>) -> MailFolder {
    MailFolder {
        name: name.into(),
        delimiter: delimiter.map(str::to_string),
    }
}

#[test]
fn the_folder_is_found_at_the_top_or_under_the_inbox() {
    assert_eq!(
        mail_folder_in(&[
            folder("INBOX", Some("/")),
            folder("Old Brain Fix", Some("/"))
        ]),
        Some("Old Brain Fix".into())
    );
    assert_eq!(
        mail_folder_in(&[
            folder("INBOX", Some(".")),
            folder("Inbox.Old Brain Fix", Some("."))
        ]),
        Some("Inbox.Old Brain Fix".into())
    );
    assert_eq!(
        mail_folder_in(&[
            folder("INBOX", Some(".")),
            folder("Work.Old Brain Fix", Some("."))
        ]),
        None
    );
}

#[test]
fn the_folder_is_made_where_the_others_lie() {
    assert_eq!(
        mail_folder_names(&[folder("INBOX", Some(".")), folder("INBOX.Sent", Some("."))]),
        vec![
            "INBOX.Old Brain Fix".to_string(),
            "Old Brain Fix".to_string()
        ]
    );
    assert_eq!(
        mail_folder_names(&[folder("INBOX", Some("/")), folder("Sent", Some("/"))]),
        vec![
            "Old Brain Fix".to_string(),
            "INBOX/Old Brain Fix".to_string()
        ]
    );
    assert_eq!(
        mail_folder_names(&[folder("INBOX", None)]),
        vec!["Old Brain Fix".to_string()]
    );
}

// --------------------------------------------------------------- fetch

/// A mailbox in memory: what it was asked, in order, and how many Notes
/// the store held at each move.
struct Fake<'s> {
    store: &'s Store,
    folders: Vec<MailFolder>,
    mails: Vec<(u32, Vec<u8>)>,
    sizes: HashMap<u32, u64>,
    fail_fetch: Option<u32>,
    calls: Vec<String>,
    notes_at_move: Vec<usize>,
    moved: Vec<u32>,
}

impl<'s> Fake<'s> {
    fn new(store: &'s Store, mails: Vec<(u32, Vec<u8>)>) -> Fake<'s> {
        Fake {
            store,
            folders: vec![folder("INBOX", Some("/"))],
            mails,
            sizes: HashMap::new(),
            fail_fetch: None,
            calls: Vec::new(),
            notes_at_move: Vec::new(),
            moved: Vec::new(),
        }
    }
}

impl MailServer for Fake<'_> {
    fn open(&mut self, setup: &MailboxSetup) -> ServerResult<()> {
        self.calls.push(format!("open {}", setup.host));
        Ok(())
    }

    fn folders(&mut self) -> ServerResult<Vec<MailFolder>> {
        self.calls.push("folders".into());
        Ok(self.folders.clone())
    }

    fn create_folder(&mut self, name: &str) -> ServerResult<()> {
        self.calls.push(format!("create {name}"));
        self.folders.push(folder(name, Some("/")));
        Ok(())
    }

    fn inbox(&mut self) -> ServerResult<Vec<MailOnServer>> {
        self.calls.push("inbox".into());
        Ok(self
            .mails
            .iter()
            .rev()
            .map(|(uid, raw)| MailOnServer {
                uid: *uid,
                size: self.sizes.get(uid).copied().unwrap_or(raw.len() as u64),
            })
            .collect())
    }

    fn fetch(&mut self, uid: u32) -> ServerResult<Vec<u8>> {
        self.calls.push(format!("fetch {uid}"));
        if self.fail_fetch == Some(uid) {
            return Err(MailServerError::new(MailProblem::Server, "refused"));
        }
        self.mails
            .iter()
            .find(|(u, _)| *u == uid)
            .map(|(_, raw)| raw.clone())
            .ok_or_else(|| MailServerError::new(MailProblem::Server, "none"))
    }

    fn move_to(&mut self, uid: u32, folder: &str) -> ServerResult<()> {
        self.calls.push(format!("move {uid} {folder}"));
        let notes = self
            .store
            .entities_of_type(note_keys::TYPE_NOTE)
            .map_or(0, |n| n.len());
        self.notes_at_move.push(notes);
        self.moved.push(uid);
        self.mails.retain(|(u, _)| *u != uid);
        Ok(())
    }

    fn delete(&mut self, uid: u32) -> ServerResult<()> {
        self.calls.push(format!("delete {uid}"));
        let notes = self
            .store
            .entities_of_type(note_keys::TYPE_NOTE)
            .map_or(0, |n| n.len());
        self.notes_at_move.push(notes);
        self.moved.push(uid);
        self.mails.retain(|(u, _)| *u != uid);
        Ok(())
    }

    fn close(&mut self) {
        self.calls.push("close".into());
    }
}

#[test]
fn an_imap_that_deletes_and_pop3_delete_each_after_its_note_and_ask_for_no_folder() -> TestResult {
    for (protocol, after) in [
        (MailProtocol::Imap, MailAfterFetch::Delete),
        (MailProtocol::Pop3, MailAfterFetch::Move),
    ] {
        let store = ann()?;
        Mail::new(&store).set_up_as(
            ("imap.example.org", 993, "ann", None),
            Some(protocol),
            Some(after),
        )?;
        let mut server = Fake::new(
            &store,
            vec![(8, plain("eight@x", "Eight")), (5, plain("five@x", "Five"))],
        );
        let summary = fetch_mail(&store, &mut server, &MailFetch::default())?;
        assert_eq!(summary.taken, 2);
        assert_eq!(
            server.calls,
            [
                "open imap.example.org",
                "inbox",
                "fetch 5",
                "delete 5",
                "fetch 8",
                "delete 8",
                "close",
            ]
        );
        assert_eq!(server.notes_at_move, [1, 2], "each Note before its delete");
    }
    Ok(())
}

#[test]
fn a_fetch_takes_the_oldest_first_and_moves_each_after_its_note() -> TestResult {
    let store = ann()?;
    let mut server = Fake::new(
        &store,
        vec![
            (7, plain("seven@x", "Seven")),
            (3, plain("three@x", "Three")),
        ],
    );
    let told = RefCell::new(Vec::new());
    let progress = |done: usize, of: usize| told.borrow_mut().push((done, of));
    let summary = fetch_mail(
        &store,
        &mut server,
        &MailFetch {
            progress: Some(&progress),
            ..MailFetch::default()
        },
    )?;
    assert_eq!(summary.taken, 2);
    assert_eq!(summary.problem, None);
    assert_eq!(
        server.calls,
        [
            "open imap.example.org",
            "folders",
            "create Old Brain Fix",
            "inbox",
            "fetch 3",
            "move 3 Old Brain Fix",
            "fetch 7",
            "move 7 Old Brain Fix",
            "close",
        ]
    );
    assert_eq!(server.notes_at_move, [1, 2], "each Note before its move");
    assert_eq!(*told.borrow(), [(0, 2), (1, 2), (2, 2)]);
    Ok(())
}

#[test]
fn a_mail_held_already_is_moved_too() -> TestResult {
    let store = ann()?;
    let raw = plain("one@x", "One");
    Mail::new(&store).take(&raw)?;
    let mut server = Fake::new(&store, vec![(1, raw)]);
    let summary = fetch_mail(&store, &mut server, &MailFetch::default())?;
    assert_eq!((summary.taken, summary.held), (0, 1));
    assert_eq!(server.moved, [1]);
    Ok(())
}

#[test]
fn a_mail_too_large_or_unreadable_stays_in_the_inbox() -> TestResult {
    let store = ann()?;
    let mut server = Fake::new(
        &store,
        vec![
            (1, plain("one@x", "One")),
            (2, plain("two@x", "Two")),
            (3, Vec::new()),
        ],
    );
    server.sizes.insert(1, 30 << 20);
    let summary = fetch_mail(&store, &mut server, &MailFetch::default())?;
    assert_eq!(
        (summary.taken, summary.too_large, summary.failed),
        (1, 1, 1)
    );
    assert_eq!(server.moved, [2]);
    assert!(
        !server.calls.contains(&"fetch 1".to_string()),
        "never fetched"
    );
    Ok(())
}

#[test]
fn a_fetch_takes_at_most_its_count_and_stops_when_asked() -> TestResult {
    let store = ann()?;
    let mails: Vec<(u32, Vec<u8>)> = (1..=4)
        .map(|i| (i, plain(&format!("m{i}@x"), "M")))
        .collect();
    let mut server = Fake::new(&store, mails);
    let summary = fetch_mail(
        &store,
        &mut server,
        &MailFetch {
            max_mails: 3,
            ..MailFetch::default()
        },
    )?;
    assert_eq!((summary.taken, summary.left), (3, 1));
    let asked = Cell::new(0);
    let stop = || {
        asked.set(asked.get() + 1);
        asked.get() > 1
    };
    let mut server = Fake::new(
        &store,
        vec![(5, plain("five@x", "F")), (6, plain("six@x", "S"))],
    );
    let summary = fetch_mail(
        &store,
        &mut server,
        &MailFetch {
            stop: Some(&stop),
            ..MailFetch::default()
        },
    )?;
    assert!(summary.stopped);
    assert_eq!((summary.taken, summary.left), (1, 1));
    assert_eq!(server.moved, [5]);
    Ok(())
}

#[test]
fn a_fetch_stops_when_its_time_ran_out() -> TestResult {
    let store = ann()?;
    let mut server = Fake::new(&store, vec![(1, plain("one@x", "One"))]);
    let summary = fetch_mail(
        &store,
        &mut server,
        &MailFetch {
            deadline: Utc.with_ymd_and_hms(2000, 1, 1, 0, 0, 0).single(),
            ..MailFetch::default()
        },
    )?;
    assert!(summary.stopped);
    assert_eq!((summary.taken, summary.left), (0, 1));
    assert!(server.moved.is_empty());
    Ok(())
}

#[test]
fn a_problem_of_the_server_ends_the_fetch_with_what_was_done_kept() -> TestResult {
    let store = ann()?;
    let mut server = Fake::new(
        &store,
        vec![(1, plain("one@x", "One")), (2, plain("two@x", "Two"))],
    );
    server.fail_fetch = Some(2);
    let summary = fetch_mail(&store, &mut server, &MailFetch::default())?;
    assert_eq!(summary.taken, 1);
    assert_eq!(summary.problem, Some(MailProblem::Server));
    assert_eq!(server.calls.last().map(String::as_str), Some("close"));
    Ok(())
}

#[test]
fn without_a_setup_or_password_nothing_is_asked() -> TestResult {
    let store = device(1, "Ann")?;
    let mut server = Fake::new(&store, vec![(1, plain("one@x", "One"))]);
    let summary = fetch_mail(&store, &mut server, &MailFetch::default())?;
    assert_eq!(summary.problem, Some(MailProblem::NotSetUp));
    Mail::new(&store).set_up("imap.example.org", 993, "ann", None)?;
    let summary = fetch_mail(&store, &mut server, &MailFetch::default())?;
    assert_eq!(summary.problem, Some(MailProblem::NotSetUp));
    assert!(server.calls.is_empty());
    Ok(())
}

// ------------------------------------------------- a Mail's Attachments

/// A Mail of `id` holding the PDF "Scan.pdf".
fn scan(id: &str) -> Vec<u8> {
    eml(&[
        "From: Ben Example <ben@example.org>",
        "Subject: Scan",
        "Date: Mon, 15 Dec 2025 09:30:00 +0100",
        &format!("Message-ID: <{id}>"),
        "Content-Type: multipart/mixed; boundary=\"b\"",
        "",
        "--b",
        "Content-Type: text/plain",
        "",
        "See the scan.",
        "--b",
        "Content-Type: application/pdf",
        "Content-Disposition: attachment; filename=\"Scan.pdf\"",
        "Content-Transfer-Encoding: base64",
        "",
        "JVBERi0xLjQK",
        "--b--",
    ])
}

/// The Note the Mail `raw` became by a fetch.
fn fetched(store: &Store, raw: &[u8]) -> Made<String> {
    let mut server = Fake::new(store, vec![(1, raw.to_vec())]);
    let summary = fetch_mail(store, &mut server, &MailFetch::default())?;
    assert_eq!(summary.taken, 1);
    let area = Mail::new(store).setup()?.ok_or("a setup")?.area;
    let key = MailNote::read(raw).ok_or("a Mail")?.key;
    Ok(note_id_of(&area, &key))
}

/// The one Attachment of the Note `id`.
fn attached(store: &Store, id: &str) -> Made<Attachment> {
    let note = Notes::new(store).by_id(id)?.ok_or("the Note")?;
    assert_eq!(note.attachments.len(), 1);
    Ok(note.attachments.into_iter().next().ok_or("a file")?)
}

/// The Mail `raw` of `mail_note`, offered again, brings nothing: the PDF
/// `hash` is on `on` alone.
fn offered_again(store: &Store, raw: &[u8], mail_note: &str, hash: &str, on: &str) -> TestResult {
    let before = store.entities_of_type(note_keys::TYPE_NOTE)?.len();
    let mut server = Fake::new(store, vec![(2, raw.to_vec())]);
    let summary = fetch_mail(store, &mut server, &MailFetch::default())?;
    assert_eq!((summary.taken, summary.held), (0, 1));
    assert_eq!(server.moved, [2]);
    store.drop_removed_blobs()?;
    assert_eq!(
        store.entities_of_type(note_keys::TYPE_NOTE)?.len(),
        before,
        "no second Note"
    );
    let left = Notes::new(store).by_id(mail_note)?.ok_or("the Note")?;
    assert!(left.attachments.is_empty(), "not back on the Mail's Note");
    let file = attached(store, on)?;
    assert_eq!((file.hash.as_str(), file.name.as_str()), (hash, "Scan.pdf"));
    assert_eq!(store.file(hash), Some(b"%PDF-1.4\n".to_vec()));
    Ok(())
}

/// The PDF `hash` that left the Note `mail_note` of the Mail `raw` stays
/// on `on` when the Mail is offered again, before and after its pages are
/// counted (obf-1400).
fn stays(store: &Store, raw: &[u8], mail_note: &str, hash: &str, on: &str) -> TestResult {
    let notes = Notes::new(store);
    offered_again(store, raw, mail_note, hash, on)?;
    let uncounted: Vec<(String, String)> = notes
        .uncounted_pdfs()?
        .into_iter()
        .map(|b| (b.note_id, b.hash))
        .collect();
    assert_eq!(uncounted, [(on.to_string(), hash.to_string())]);
    assert!(!notes.set_attachment_pages(mail_note, hash, 3)?);
    assert!(notes.set_attachment_pages(on, hash, 3)?);
    assert!(notes.uncounted_pdfs()?.is_empty());
    offered_again(store, raw, mail_note, hash, on)?;
    assert_eq!(attached(store, on)?.pages, Some(3));
    Ok(())
}

#[test]
fn a_pdf_moved_to_another_note_stays_there_when_the_mail_comes_again() -> TestResult {
    let store = ann()?;
    let raw = scan("scan@example.org");
    let note = fetched(&store, &raw)?;
    let hash = attached(&store, &note)?.hash;
    let other = Notes::new(&store).capture("Papers", None, None)?.id;
    Notes::new(&store).move_attachment(&note, &hash, &other)?;
    stays(&store, &raw, &note, &hash, &other)
}

#[test]
fn a_pdf_made_a_note_of_its_own_stays_there_when_the_mail_comes_again() -> TestResult {
    let store = ann()?;
    let raw = scan("scan@example.org");
    let note = fetched(&store, &raw)?;
    let hash = attached(&store, &note)?.hash;
    let made = Notes::new(&store).note_of_attachment(&note, &hash)?;
    assert_ne!(made, note);
    stays(&store, &raw, &note, &hash, &made)
}

/// A Mail with a part of `media_type` without a file name: attached
/// beside its text, or a third `form` of it beside plain text and HTML.
/// The file ends in a line break of its own, before the delimiter's.
fn nameless(media_type: &str, file: &[&str], form: bool) -> Vec<u8> {
    let id = format!("Message-ID: <nameless-{form}@example.org>");
    let kind = if form { "alternative" } else { "mixed" };
    let outer = format!("Content-Type: multipart/{kind}; boundary=\"b\"");
    let inner = format!("Content-Type: {media_type}");
    let mut lines = vec![
        "From: Ben Example <ben@example.org>",
        "Subject: Dinner",
        id.as_str(),
        outer.as_str(),
        "",
        "--b",
        "Content-Type: text/plain; charset=UTF-8",
        "",
        "Come to dinner.",
    ];
    if form {
        lines.extend([
            "--b",
            "Content-Type: text/html; charset=UTF-8",
            "",
            "<p>Come to <b>dinner</b>.</p>",
        ]);
    }
    lines.extend(["--b", inner.as_str()]);
    if !form {
        lines.push("Content-Disposition: attachment");
    }
    lines.extend(["Content-Transfer-Encoding: 7bit", ""]);
    lines.extend(file);
    lines.extend(["", "--b--"]);
    eml(&lines)
}

#[test]
fn an_invitation_without_a_file_name_is_kept_and_imports() -> TestResult {
    use crate::calendar_files::{CalendarFiles, CalendarSkip, is_calendar_file};
    let store = ann()?;
    let invitation = [
        "BEGIN:VCALENDAR",
        "METHOD:REQUEST",
        "BEGIN:VEVENT",
        "UID:dinner@example.org",
        "DTSTART:20260601T190000",
        "SUMMARY:Dinner",
        "END:VEVENT",
        "END:VCALENDAR",
    ];
    let utc = |at: DateTime<Utc>| at.naive_utc();
    for form in [false, true] {
        let note = fetched(
            &store,
            &nameless(
                "text/calendar; charset=\"UTF-8\"; method=REQUEST",
                &invitation,
                form,
            ),
        )?;
        let text = Notes::new(&store).by_id(&note)?.ok_or("the Note")?.text;
        let end = if form {
            "Come to **dinner**."
        } else {
            "Come to dinner."
        };
        assert!(text.ends_with(end), "{text}");
        let file = attached(&store, &note)?;
        assert_eq!(
            (file.name.as_str(), file.media_type.as_str()),
            ("", "text/calendar")
        );
        assert!(is_calendar_file(&file.name, &file.media_type));
        let bytes = store.file(&file.hash).ok_or("its bytes")?;
        assert_eq!(
            String::from_utf8(bytes.clone())?,
            format!("{}\r\n", invitation.join("\r\n")),
            "every line break of its own, none of the delimiter"
        );
        let calendars = CalendarFiles::new(&store);
        let events = calendars.read(&bytes, &utc)?.ok_or("a calendar file")?;
        let [event] = events.as_slice() else {
            return Err("one event".into());
        };
        assert_eq!(event.title, "Dinner");
        assert_eq!(
            event.start.map(|s| s.key()).as_deref(),
            Some("2026-06-01T19:00")
        );
        // The second Mail holds the event the first one brought.
        assert_eq!(event.skip, form.then_some(CalendarSkip::Already));
        assert_eq!(
            calendars.import_into(&note, &bytes, &utc)?.len(),
            usize::from(!form)
        );
    }
    Ok(())
}

#[test]
fn a_contact_without_a_file_name_is_kept_with_its_media_type() -> TestResult {
    let store = ann()?;
    let contact = ["BEGIN:VCARD", "VERSION:3.0", "FN:Ben Example", "END:VCARD"];
    for form in [false, true] {
        let note = fetched(
            &store,
            &nameless("text/vcard; charset=utf-8", &contact, form),
        )?;
        let file = attached(&store, &note)?;
        assert_eq!(
            (file.name.as_str(), file.media_type.as_str()),
            ("", "text/vcard")
        );
        assert_eq!(
            store.file(&file.hash),
            Some(format!("{}\r\n", contact.join("\r\n")).into_bytes())
        );
    }
    Ok(())
}

#[test]
fn a_part_loses_the_line_break_of_its_delimiter_alone() -> TestResult {
    for encoding in ["", "7bit", "8bit", "quoted-printable", "x-own"] {
        let named = format!("Content-Transfer-Encoding: {encoding}");
        let mut lines = vec![
            "Subject: Files",
            "Content-Type: multipart/mixed; boundary=\"b\"",
            "",
        ];
        for ends in [false, true] {
            lines.extend(["--b", "Content-Type: text/calendar"]);
            if !encoding.is_empty() {
                lines.push(&named);
            }
            lines.extend(["", "x"]);
            if ends {
                lines.push("");
            }
        }
        lines.push("--b--");
        let mail = MailNote::read(&eml(&lines)).ok_or("a Mail")?;
        let files: Vec<&[u8]> = mail.files.iter().map(|f| f.bytes.as_slice()).collect();
        assert_eq!(files, [b"x".as_slice(), b"x\r\n".as_slice()], "{encoding}");
    }
    Ok(())
}

// ---------------------------------------------------------- a real one

/// Trusts the first certificate it is shown and that one alone, as a test
/// server's own: never in the app.
#[derive(Debug)]
struct FirstSeen {
    seen: parking_lot::Mutex<Option<Vec<u8>>>,
    algorithms: rustls::crypto::WebPkiSupportedAlgorithms,
}

impl rustls::client::danger::ServerCertVerifier for FirstSeen {
    fn verify_server_cert(
        &self,
        end_entity: &rustls::pki_types::CertificateDer<'_>,
        _intermediates: &[rustls::pki_types::CertificateDer<'_>],
        _server_name: &rustls::pki_types::ServerName<'_>,
        _ocsp_response: &[u8],
        _now: rustls::pki_types::UnixTime,
    ) -> std::result::Result<rustls::client::danger::ServerCertVerified, rustls::Error> {
        let mut seen = self.seen.lock();
        let der = end_entity.as_ref().to_vec();
        match seen.as_ref() {
            Some(first) if *first != der => Err(rustls::Error::InvalidCertificate(
                rustls::CertificateError::ApplicationVerificationFailure,
            )),
            _ => {
                *seen = Some(der);
                Ok(rustls::client::danger::ServerCertVerified::assertion())
            }
        }
    }

    fn verify_tls12_signature(
        &self,
        message: &[u8],
        cert: &rustls::pki_types::CertificateDer<'_>,
        dss: &rustls::DigitallySignedStruct,
    ) -> std::result::Result<rustls::client::danger::HandshakeSignatureValid, rustls::Error> {
        rustls::crypto::verify_tls12_signature(message, cert, dss, &self.algorithms)
    }

    fn verify_tls13_signature(
        &self,
        message: &[u8],
        cert: &rustls::pki_types::CertificateDer<'_>,
        dss: &rustls::DigitallySignedStruct,
    ) -> std::result::Result<rustls::client::danger::HandshakeSignatureValid, rustls::Error> {
        rustls::crypto::verify_tls13_signature(message, cert, dss, &self.algorithms)
    }

    fn supported_verify_schemes(&self) -> Vec<rustls::SignatureScheme> {
        self.algorithms.supported_schemes()
    }
}

fn trusting_first() -> Made<std::sync::Arc<rustls::ClientConfig>> {
    #[expect(deprecated, reason = "the provider the app's TLS runs on")]
    let provider = std::sync::Arc::new(rustls::crypto::ring::default_provider());
    let verifier = FirstSeen {
        seen: parking_lot::Mutex::new(None),
        algorithms: provider.signature_verification_algorithms,
    };
    let config = rustls::ClientConfig::builder_with_provider(provider)
        .with_safe_default_protocol_versions()?
        .dangerous()
        .with_custom_certificate_verifier(std::sync::Arc::new(verifier))
        .with_no_client_auth();
    Ok(std::sync::Arc::new(config))
}

/// A session of `user` on the test server, for putting Mails in and
/// looking.
fn test_session(
    config: &std::sync::Arc<rustls::ClientConfig>,
    host: &str,
    port: u16,
    user: &str,
) -> Made<::imap::Session<rustls::StreamOwned<rustls::ClientConnection, std::net::TcpStream>>> {
    let socket = std::net::TcpStream::connect((host, port))?;
    let name = rustls::pki_types::ServerName::try_from(host.to_string())?;
    let connection = rustls::ClientConnection::new(config.clone(), name)?;
    let mut client = ::imap::Client::new(rustls::StreamOwned::new(connection, socket));
    client.read_greeting()?;
    client
        .login(user, "secret")
        .map_err(|(e, _)| e.to_string().into())
}

/// Against a GreenMail running where `OBF_IMAP_TEST` says, `host:port`
/// of its IMAPS: Mails put in are made Notes, moved into "Old Brain
/// Fix", and a second fetch takes nothing.
#[test]
#[ignore = "needs a GreenMail at OBF_IMAP_TEST=host:port"]
fn a_real_mailbox_is_fetched_and_its_mails_moved() -> TestResult {
    let at = std::env::var("OBF_IMAP_TEST")?;
    let (host, port) = at.rsplit_once(':').ok_or("OBF_IMAP_TEST=host:port")?;
    let port: u16 = port.parse()?;
    let user = format!("ann{}", std::process::id());
    let config = trusting_first()?;
    let mut putting = test_session(&config, host, port, &user)?;
    putting
        .append("INBOX", &plain("real-one@example.org", "First"))
        .finish()?;
    putting
        .append("INBOX", &plain("real-two@example.org", "Second"))
        .finish()?;
    let store = device(1, "Ann")?;
    Mail::new(&store).set_up(host, i64::from(port), &user, Some("secret"))?;
    // The app's trust: the test server's own certificate is refused.
    let refused = fetch_mail(&store, &mut ImapMailServer::new()?, &MailFetch::default())?;
    assert_eq!(refused.problem, Some(MailProblem::Certificate));
    assert_eq!(refused.taken, 0);
    let mut server = ImapMailServer::with_config(config.clone());
    let summary = fetch_mail(&store, &mut server, &MailFetch::default())?;
    assert_eq!(summary.problem, None);
    assert_eq!(summary.taken, 2);
    let names = putting.list(Some(""), Some("*"))?;
    let folders: Vec<MailFolder> = names
        .iter()
        .map(|n| folder(n.name(), n.delimiter()))
        .collect();
    let moved_to = mail_folder_in(&folders).ok_or("the folder")?;
    assert_eq!(putting.select(&moved_to)?.exists, 2);
    putting.select("INBOX")?;
    assert!(putting.uid_search("UNDELETED")?.is_empty());
    let again = fetch_mail(&store, &mut server, &MailFetch::default())?;
    assert_eq!((again.taken, again.held, again.problem), (0, 0, None));
    putting.logout()?;
    Ok(())
}

// ------------------------------------------------------ a scripted one

/// `fetch_mail` through the real [`ImapMailServer`] against a scripted
/// IMAPS server on 127.0.0.1, in every test run: just enough IMAP4rev1
/// for the client, and every command line it got kept.
#[test]
fn a_servers_answer_is_one_line_without_control_characters() {
    assert_eq!(
        mail_server_said(
            Some(" [AUTH]\tApplication-specific\r\n password required "),
            None
        )
        .as_deref(),
        Some("[AUTH] Application-specific password required")
    );
}

#[test]
fn a_servers_answer_is_cut_to_its_length() {
    let said = mail_server_said(Some(&"x".repeat(MAIL_SAID_LENGTH + 50)), None).unwrap_or_default();
    assert_eq!(said.chars().count(), MAIL_SAID_LENGTH);
    assert!(said.ends_with('…'));
}

#[test]
fn a_servers_answer_is_nothing_when_empty_or_when_it_holds_the_password() {
    assert_eq!(mail_server_said(None, None), None);
    assert_eq!(mail_server_said(Some(" \r\n"), None), None);
    assert_eq!(
        mail_server_said(Some("no hunter2 here"), Some("hunter2")),
        None
    );
    assert_eq!(
        mail_server_said(Some("refused"), Some("")).as_deref(),
        Some("refused")
    );
}

mod scripted {
    use super::*;
    use std::io::{BufRead, BufReader, Write};
    use std::net::{Shutdown, TcpListener, TcpStream};
    use std::sync::Arc;
    use std::time::Duration;

    const FOLDER: &str = "Old Brain Fix";

    /// A Mail in the scripted inbox.
    struct Held {
        uid: u32,
        raw: Vec<u8>,
        deleted: bool,
    }

    /// What the server holds and answers, and what it was asked; kept
    /// from one connection to the next.
    struct Script {
        /// What CAPABILITY answers.
        capabilities: &'static str,
        /// The password LOGIN takes.
        password: &'static str,
        /// Every folder: its delimiter and its name.
        folders: Vec<(String, String)>,
        inbox: Vec<Held>,
        /// Mails moved or copied out, and where to.
        filed: Vec<(u32, String)>,
        /// CREATE is refused.
        refuses_folders: bool,
        /// Listed in the inbox, but its bytes never come.
        gone: Option<u32>,
        /// Asked for this Mail's bytes, the server hangs up.
        hang_up_at: Option<u32>,
        /// Every command line got, its tag first.
        lines: Vec<String>,
    }

    enum Reply {
        Say(Vec<u8>),
        HangUp,
    }

    fn say(text: String) -> Reply {
        Reply::Say(text.into_bytes())
    }

    impl Script {
        fn new(capabilities: &'static str, mails: Vec<(u32, Vec<u8>)>) -> Script {
            Script {
                capabilities,
                password: "secret",
                folders: vec![("/".to_string(), "INBOX".to_string())],
                inbox: mails
                    .into_iter()
                    .map(|(uid, raw)| Held {
                        uid,
                        raw,
                        deleted: false,
                    })
                    .collect(),
                filed: Vec::new(),
                refuses_folders: false,
                gone: None,
                hang_up_at: None,
                lines: Vec::new(),
            }
        }

        fn with_folder(mut self, delimiter: &str, name: &str) -> Script {
            self.folders.push((delimiter.to_string(), name.to_string()));
            self
        }

        /// The commands got, without their tags.
        fn commands(&self) -> Vec<String> {
            self.lines
                .iter()
                .map(|l| l.split_once(' ').map_or(l.as_str(), |(_, c)| c).to_string())
                .collect()
        }

        fn has_folder(&self, name: &str) -> bool {
            self.folders.iter().any(|(_, n)| n == name)
        }

        /// The sequence number and the Mail of `uid`.
        fn held(&self, uid: u32) -> Option<(usize, &Held)> {
            self.inbox
                .iter()
                .enumerate()
                .find(|(_, m)| m.uid == uid)
                .map(|(at, m)| (at + 1, m))
        }

        fn answer(&mut self, tag: &str, command: &str) -> Reply {
            let words = words(command);
            let words: Vec<&str> = words.iter().map(String::as_str).collect();
            let ok = |what: &str| format!("{tag} OK {what} completed\r\n");
            match words.as_slice() {
                ["CAPABILITY"] => say(format!(
                    "* CAPABILITY {}\r\n{}",
                    self.capabilities,
                    ok("CAPABILITY")
                )),
                ["NOOP"] => say(ok("NOOP")),
                ["LOGIN", _, password] if *password == self.password => say(ok("LOGIN")),
                ["LOGIN", _, _] => say(format!(
                    "{tag} NO [AUTHENTICATIONFAILED] Invalid credentials\r\n"
                )),
                ["LIST", reference, _] => {
                    // A reference, as enough_mail sends one after CREATE,
                    // lists nothing.
                    let mut out = String::new();
                    if reference.is_empty() {
                        for (d, name) in &self.folders {
                            out.push_str(&format!(
                                "* LIST (\\HasNoChildren) \"{d}\" \"{name}\"\r\n"
                            ));
                        }
                    }
                    out.push_str(&ok("LIST"));
                    say(out)
                }
                ["CREATE", name] => {
                    if self.refuses_folders || self.has_folder(name) {
                        say(format!("{tag} NO [CANNOT] Not made\r\n"))
                    } else {
                        let d = self
                            .folders
                            .first()
                            .map_or_else(|| "/".to_string(), |(d, _)| d.clone());
                        self.folders.push((d, name.to_string()));
                        say(ok("CREATE"))
                    }
                }
                ["SELECT" | "EXAMINE", name] if name.eq_ignore_ascii_case("INBOX") => {
                    let next = self.inbox.iter().map(|m| m.uid).max().unwrap_or(0) + 1;
                    say(format!(
                        "* FLAGS (\\Answered \\Flagged \\Deleted \\Seen \\Draft)\r\n\
                         * {} EXISTS\r\n\
                         * 0 RECENT\r\n\
                         * OK [UIDVALIDITY 1] UIDs valid\r\n\
                         * OK [UIDNEXT {next}] Predicted next UID\r\n\
                         {tag} OK [READ-WRITE] SELECT completed\r\n",
                        self.inbox.len()
                    ))
                }
                ["UID", "SEARCH", "UNDELETED"] => {
                    let mut out = "* SEARCH".to_string();
                    for m in self.inbox.iter().filter(|m| !m.deleted) {
                        out.push_str(&format!(" {}", m.uid));
                    }
                    out.push_str("\r\n");
                    out.push_str(&ok("SEARCH"));
                    say(out)
                }
                ["UID", "FETCH", set, "(UID", "RFC822.SIZE)"] => {
                    let mut out = String::new();
                    for uid in uids_in(set) {
                        if let Some((seq, m)) = self.held(uid) {
                            out.push_str(&format!(
                                "* {seq} FETCH (UID {uid} RFC822.SIZE {})\r\n",
                                m.raw.len()
                            ));
                        }
                    }
                    out.push_str(&ok("FETCH"));
                    say(out)
                }
                ["UID", "FETCH", set, "BODY.PEEK[]"] => {
                    let mut out = Vec::new();
                    for uid in uids_in(set) {
                        if self.hang_up_at == Some(uid) {
                            return Reply::HangUp;
                        }
                        if self.gone == Some(uid) {
                            continue;
                        }
                        if let Some((seq, m)) = self.held(uid) {
                            out.extend_from_slice(
                                format!("* {seq} FETCH (UID {uid} BODY[] {{{}}}\r\n", m.raw.len())
                                    .as_bytes(),
                            );
                            out.extend_from_slice(&m.raw);
                            out.extend_from_slice(b")\r\n");
                        }
                    }
                    out.extend_from_slice(ok("FETCH").as_bytes());
                    Reply::Say(out)
                }
                ["UID", "MOVE", set, folder] => self.file(tag, set, folder, true),
                ["UID", "COPY", set, folder] => self.file(tag, set, folder, false),
                ["UID", "STORE", set, "+FLAGS.SILENT", "(\\Deleted)"] => {
                    let uids = uids_in(set);
                    for m in self.inbox.iter_mut().filter(|m| uids.contains(&m.uid)) {
                        m.deleted = true;
                    }
                    say(ok("STORE"))
                }
                ["UID", "EXPUNGE", set] => {
                    let uids = uids_in(set);
                    self.expunge(tag, |uid| uids.contains(&uid))
                }
                ["EXPUNGE"] => self.expunge(tag, |_| true),
                ["LOGOUT"] => say(format!("* BYE Logging out\r\n{}", ok("LOGOUT"))),
                _ => say(format!("{tag} BAD Unknown command\r\n")),
            }
        }

        /// MOVE or COPY of the Mails of `set` into `folder`.
        fn file(&mut self, tag: &str, set: &str, folder: &str, moving: bool) -> Reply {
            if !self.has_folder(folder) {
                return say(format!("{tag} NO [TRYCREATE] No such folder\r\n"));
            }
            let mut out = String::new();
            for uid in uids_in(set) {
                let Some(at) = self.inbox.iter().position(|m| m.uid == uid) else {
                    continue;
                };
                self.filed.push((uid, folder.to_string()));
                if moving {
                    self.inbox.remove(at);
                    out.push_str(&format!("* {} EXPUNGE\r\n", at + 1));
                }
            }
            let what = if moving { "MOVE" } else { "COPY" };
            out.push_str(&format!("{tag} OK {what} completed\r\n"));
            say(out)
        }

        /// The Mails marked deleted that `chosen` takes, removed.
        fn expunge(&mut self, tag: &str, chosen: impl Fn(u32) -> bool) -> Reply {
            let mut out = String::new();
            let mut at = 0;
            while let Some(m) = self.inbox.get(at) {
                if m.deleted && chosen(m.uid) {
                    self.inbox.remove(at);
                    out.push_str(&format!("* {} EXPUNGE\r\n", at + 1));
                } else {
                    at += 1;
                }
            }
            out.push_str(&format!("{tag} OK EXPUNGE completed\r\n"));
            say(out)
        }
    }

    /// The words of `command`: atoms split at spaces, quoted strings read
    /// with their escapes.
    fn words(command: &str) -> Vec<String> {
        let chars: Vec<char> = command.chars().collect();
        let mut out = Vec::new();
        let mut i = 0;
        while let Some(&c) = chars.get(i) {
            if c == ' ' {
                i += 1;
                continue;
            }
            let mut word = String::new();
            if c == '"' {
                i += 1;
                while let Some(&c) = chars.get(i) {
                    i += 1;
                    match c {
                        '"' => break,
                        '\\' => {
                            if let Some(&escaped) = chars.get(i) {
                                word.push(escaped);
                                i += 1;
                            }
                        }
                        c => word.push(c),
                    }
                }
            } else {
                while let Some(&c) = chars.get(i).filter(|c| **c != ' ') {
                    word.push(c);
                    i += 1;
                }
            }
            out.push(word);
        }
        out
    }

    /// The UIDs of an IMAP set such as `1:3,7`.
    fn uids_in(set: &str) -> Vec<u32> {
        let mut out = Vec::new();
        for part in set.split(',') {
            let (from, to) = part.split_once(':').unwrap_or((part, part));
            if let (Ok(from), Ok(to)) = (from.parse::<u32>(), to.parse::<u32>()) {
                out.extend(from..=to);
            }
        }
        out
    }

    /// One connection: the greeting, then each command answered, until
    /// the client goes or the script hangs up.
    fn serve(
        stream: TcpStream,
        config: Arc<rustls::ServerConfig>,
        script: &parking_lot::Mutex<Script>,
    ) -> std::io::Result<()> {
        stream.set_read_timeout(Some(Duration::from_secs(10)))?;
        let socket = stream.try_clone()?;
        let connection = rustls::ServerConnection::new(config).map_err(std::io::Error::other)?;
        let mut tls = BufReader::new(rustls::StreamOwned::new(connection, stream));
        tls.get_mut().write_all(b"* OK IMAP4rev1 ready\r\n")?;
        tls.get_mut().flush()?;
        let mut line = Vec::new();
        loop {
            line.clear();
            if tls.read_until(b'\n', &mut line)? == 0 {
                return Ok(());
            }
            let text = String::from_utf8_lossy(&line)
                .trim_end_matches(['\r', '\n'])
                .to_string();
            let reply = {
                let mut script = script.lock();
                script.lines.push(text.clone());
                let (tag, command) = text.split_once(' ').unwrap_or((text.as_str(), ""));
                script.answer(tag, command)
            };
            match reply {
                Reply::Say(bytes) => {
                    tls.get_mut().write_all(&bytes)?;
                    tls.get_mut().flush()?;
                }
                Reply::HangUp => {
                    socket.shutdown(Shutdown::Both)?;
                    return Ok(());
                }
            }
        }
    }

    /// A scripted server on a free port of 127.0.0.1, with its own
    /// self-signed certificate, serving until the tests end.
    struct Scripted {
        port: u16,
        script: Arc<parking_lot::Mutex<Script>>,
    }

    fn serving(script: Script) -> Made<Scripted> {
        let made = rcgen::generate_simple_self_signed(vec!["localhost".to_string()])?;
        let cert = rustls::pki_types::CertificateDer::from(made.cert.der().to_vec());
        let key = rustls::pki_types::PrivateKeyDer::Pkcs8(
            rustls::pki_types::PrivatePkcs8KeyDer::from(made.signing_key.serialize_der()),
        );
        #[expect(deprecated, reason = "the provider the app's TLS runs on")]
        let provider = Arc::new(rustls::crypto::ring::default_provider());
        let config = Arc::new(
            rustls::ServerConfig::builder_with_provider(provider)
                .with_safe_default_protocol_versions()?
                .with_no_client_auth()
                .with_single_cert(vec![cert], key)?,
        );
        let listener = TcpListener::bind(("127.0.0.1", 0))?;
        let port = listener.local_addr()?.port();
        let script = Arc::new(parking_lot::Mutex::new(script));
        let held = script.clone();
        std::thread::spawn(move || {
            for stream in listener.incoming().flatten() {
                // A connection that breaks ends only itself.
                let _ended = serve(stream, config.clone(), &held);
            }
        });
        Ok(Scripted { port, script })
    }

    /// Ann with her mailbox on `server`.
    fn ann_at(server: &Scripted) -> Made<Store> {
        let store = device(1, "Ann")?;
        Mail::new(&store).set_up("127.0.0.1", i64::from(server.port), "ann", Some("secret"))?;
        Ok(store)
    }

    /// The app's client, trusting the scripted server's own certificate.
    fn client() -> Made<ImapMailServer> {
        Ok(ImapMailServer::with_config(trusting_first()?))
    }

    fn two_mails() -> Vec<(u32, Vec<u8>)> {
        vec![(1, plain("one@x", "One")), (2, plain("two@x", "Two"))]
    }

    fn filed_to(folder: &str, uids: &[u32]) -> Vec<(u32, String)> {
        uids.iter().map(|uid| (*uid, folder.to_string())).collect()
    }

    fn notes(store: &Store) -> Made<usize> {
        Ok(store.entities_of_type(note_keys::TYPE_NOTE)?.len())
    }

    /// The commands that file Mails away: COPY, STORE and EXPUNGE.
    fn filing(commands: &[String]) -> Vec<&str> {
        commands
            .iter()
            .map(String::as_str)
            .filter(|c| {
                c.starts_with("UID COPY") || c.starts_with("UID STORE") || c.contains("EXPUNGE")
            })
            .collect()
    }

    #[test]
    fn a_server_with_move_has_both_mails_moved_into_the_folder_made_for_them() -> TestResult {
        let server = serving(Script::new("IMAP4rev1 MOVE UIDPLUS", two_mails()))?;
        let store = ann_at(&server)?;
        let mut imap = client()?;
        let summary = fetch_mail(&store, &mut imap, &MailFetch::default())?;
        assert_eq!((summary.taken, summary.problem), (2, None));
        assert_eq!(notes(&store)?, 2);
        {
            let script = server.script.lock();
            assert_eq!(script.filed, filed_to(FOLDER, &[1, 2]));
            assert!(script.inbox.is_empty());
            assert!(script.has_folder(FOLDER));
            let commands = script.commands();
            for sent in [
                "CREATE \"Old Brain Fix\"",
                "UID MOVE 1 \"Old Brain Fix\"",
                "UID MOVE 2 \"Old Brain Fix\"",
            ] {
                assert!(commands.iter().any(|c| c == sent), "{sent} in {commands:?}");
            }
            assert!(filing(&commands).is_empty(), "{commands:?}");
            assert_eq!(commands.last().map(String::as_str), Some("LOGOUT"));
        }
        // The server as the first run left it: nothing to take.
        let again = fetch_mail(&store, &mut imap, &MailFetch::default())?;
        assert_eq!((again.taken, again.held, again.problem), (0, 0, None));
        let made = server
            .script
            .lock()
            .commands()
            .iter()
            .filter(|c| c.starts_with("CREATE"))
            .count();
        assert_eq!(made, 1, "the folder made once");
        Ok(())
    }

    #[test]
    fn set_to_delete_each_mail_is_marked_and_expunged_by_its_uid_alone_no_folder_asked_for()
    -> TestResult {
        let server = serving(Script::new("IMAP4rev1 MOVE UIDPLUS", two_mails()))?;
        let store = ann_at(&server)?;
        Mail::new(&store).set_up_as(
            ("127.0.0.1", i64::from(server.port), "ann", None),
            None,
            Some(MailAfterFetch::Delete),
        )?;
        let mut tls = TlsMailServer::with_config(trusting_first()?);
        let summary = fetch_mail(&store, &mut tls, &MailFetch::default())?;
        assert_eq!((summary.taken, summary.problem), (2, None));
        let script = server.script.lock();
        assert!(script.inbox.is_empty());
        assert!(script.filed.is_empty());
        let commands = script.commands();
        assert_eq!(
            filing(&commands),
            [
                "UID STORE 1 +FLAGS.SILENT (\\Deleted)",
                "UID EXPUNGE 1",
                "UID STORE 2 +FLAGS.SILENT (\\Deleted)",
                "UID EXPUNGE 2",
            ]
        );
        assert!(
            !commands
                .iter()
                .any(|c| c.starts_with("LIST") || c.starts_with("CREATE")),
            "{commands:?}"
        );
        Ok(())
    }

    #[test]
    fn without_move_each_mail_is_copied_marked_and_expunged_by_its_uid_alone() -> TestResult {
        let server =
            serving(Script::new("IMAP4rev1 UIDPLUS", two_mails()).with_folder("/", FOLDER))?;
        let store = ann_at(&server)?;
        let summary = fetch_mail(&store, &mut client()?, &MailFetch::default())?;
        assert_eq!((summary.taken, summary.problem), (2, None));
        let script = server.script.lock();
        assert_eq!(script.filed, filed_to(FOLDER, &[1, 2]));
        assert!(script.inbox.is_empty());
        let commands = script.commands();
        assert_eq!(
            filing(&commands),
            [
                "UID COPY 1 \"Old Brain Fix\"",
                "UID STORE 1 +FLAGS.SILENT (\\Deleted)",
                "UID EXPUNGE 1",
                "UID COPY 2 \"Old Brain Fix\"",
                "UID STORE 2 +FLAGS.SILENT (\\Deleted)",
                "UID EXPUNGE 2",
            ]
        );
        assert!(
            !commands.iter().any(|c| c == "EXPUNGE"),
            "never the whole inbox"
        );
        assert!(!commands.iter().any(|c| c.starts_with("CREATE")));
        Ok(())
    }

    #[test]
    fn without_move_or_uidplus_each_mail_stays_marked_deleted() -> TestResult {
        let server = serving(Script::new("IMAP4rev1", two_mails()).with_folder("/", FOLDER))?;
        let store = ann_at(&server)?;
        let mut imap = client()?;
        let summary = fetch_mail(&store, &mut imap, &MailFetch::default())?;
        assert_eq!((summary.taken, summary.problem), (2, None));
        {
            let script = server.script.lock();
            assert_eq!(script.filed, filed_to(FOLDER, &[1, 2]));
            assert_eq!(
                filing(&script.commands()),
                [
                    "UID COPY 1 \"Old Brain Fix\"",
                    "UID STORE 1 +FLAGS.SILENT (\\Deleted)",
                    "UID COPY 2 \"Old Brain Fix\"",
                    "UID STORE 2 +FLAGS.SILENT (\\Deleted)",
                ]
            );
            assert_eq!(script.inbox.len(), 2);
            assert!(script.inbox.iter().all(|m| m.deleted));
        }
        // The inbox's search leaves the marked Mails out.
        let again = fetch_mail(&store, &mut imap, &MailFetch::default())?;
        assert_eq!((again.taken, again.held, again.problem), (0, 0, None));
        Ok(())
    }

    #[test]
    fn a_wrong_password_is_a_refused_login() -> TestResult {
        let mut script = Script::new("IMAP4rev1 MOVE", two_mails());
        script.password = "another";
        let server = serving(script)?;
        let store = ann_at(&server)?;
        let summary = fetch_mail(&store, &mut client()?, &MailFetch::default())?;
        assert_eq!(
            (summary.taken, summary.problem),
            (0, Some(MailProblem::Login))
        );
        // The server's own sentence comes along (obf-1399).
        assert!(
            summary
                .said
                .as_deref()
                .is_some_and(|said| said.contains("Invalid credentials"))
        );
        assert_eq!(notes(&store)?, 0);
        let commands = server.script.lock().commands();
        assert!(
            !commands.iter().any(|c| c.starts_with("SELECT")),
            "{commands:?}"
        );
        Ok(())
    }

    #[test]
    fn a_certificate_the_app_does_not_trust_is_refused() -> TestResult {
        let server = serving(Script::new("IMAP4rev1 MOVE", two_mails()))?;
        let store = ann_at(&server)?;
        let summary = fetch_mail(&store, &mut ImapMailServer::new()?, &MailFetch::default())?;
        assert_eq!(
            (summary.taken, summary.problem),
            (0, Some(MailProblem::Certificate))
        );
        assert!(server.script.lock().lines.is_empty(), "nothing said");
        Ok(())
    }

    #[test]
    fn the_folder_is_made_under_the_inbox_where_every_folder_lies() -> TestResult {
        let mut script = Script::new("IMAP4rev1 MOVE", two_mails());
        script.folders = ["INBOX", "INBOX.Sent", "INBOX.Trash"]
            .iter()
            .map(|n| (".".to_string(), n.to_string()))
            .collect();
        let server = serving(script)?;
        let store = ann_at(&server)?;
        let summary = fetch_mail(&store, &mut client()?, &MailFetch::default())?;
        assert_eq!((summary.taken, summary.problem), (2, None));
        let script = server.script.lock();
        assert!(script.has_folder("INBOX.Old Brain Fix"));
        assert!(!script.has_folder(FOLDER));
        assert_eq!(script.filed, filed_to("INBOX.Old Brain Fix", &[1, 2]));
        let commands = script.commands();
        assert!(
            commands
                .iter()
                .any(|c| c == "CREATE \"INBOX.Old Brain Fix\"")
        );
        Ok(())
    }

    #[test]
    fn a_server_hanging_up_keeps_the_notes_written_before() -> TestResult {
        let mut script = Script::new("IMAP4rev1 MOVE", two_mails()).with_folder("/", FOLDER);
        script.hang_up_at = Some(2);
        let server = serving(script)?;
        let store = ann_at(&server)?;
        let summary = fetch_mail(&store, &mut client()?, &MailFetch::default())?;
        assert_eq!(
            (summary.taken, summary.problem),
            (1, Some(MailProblem::Unreachable))
        );
        assert_eq!(notes(&store)?, 1, "the first Mail's Note kept");
        assert_eq!(server.script.lock().filed, filed_to(FOLDER, &[1]));
        Ok(())
    }

    #[test]
    fn a_folder_the_server_will_not_make_ends_the_fetch() -> TestResult {
        let mut script = Script::new("IMAP4rev1 MOVE", two_mails());
        script.refuses_folders = true;
        let server = serving(script)?;
        let store = ann_at(&server)?;
        let summary = fetch_mail(&store, &mut client()?, &MailFetch::default())?;
        assert_eq!(
            (summary.taken, summary.problem),
            (0, Some(MailProblem::Server))
        );
        let commands = server.script.lock().commands();
        let tried: Vec<&String> = commands
            .iter()
            .filter(|c| c.starts_with("CREATE"))
            .collect();
        assert_eq!(
            tried,
            ["CREATE \"Old Brain Fix\"", "CREATE \"INBOX/Old Brain Fix\""]
        );
        assert!(!commands.iter().any(|c| c.starts_with("SELECT")));
        Ok(())
    }

    #[test]
    fn a_mail_whose_bytes_never_come_ends_the_fetch() -> TestResult {
        let mut script = Script::new("IMAP4rev1 MOVE", two_mails()).with_folder("/", FOLDER);
        script.gone = Some(1);
        let server = serving(script)?;
        let store = ann_at(&server)?;
        let summary = fetch_mail(&store, &mut client()?, &MailFetch::default())?;
        assert_eq!(
            (summary.taken, summary.problem),
            (0, Some(MailProblem::Server))
        );
        assert_eq!(server.script.lock().inbox.len(), 2, "nothing moved");
        Ok(())
    }

    #[test]
    fn a_server_that_is_not_there_is_unreachable() -> TestResult {
        let port = TcpListener::bind(("127.0.0.1", 0))?.local_addr()?.port();
        let store = device(1, "Ann")?;
        Mail::new(&store).set_up("127.0.0.1", i64::from(port), "ann", Some("secret"))?;
        let summary = fetch_mail(&store, &mut client()?, &MailFetch::default())?;
        assert_eq!(
            (summary.taken, summary.problem),
            (0, Some(MailProblem::Unreachable))
        );
        Ok(())
    }
}

// ------------------------------------------------------- a scripted POP3

/// `fetch_mail` through the real [`PopMailServer`] against a scripted
/// POP3S server on 127.0.0.1, in every test run (obf-1372), as the Dart
/// core's `mail_pop_test.dart`.
mod scripted_pop {
    use super::*;
    use std::io::{BufRead, BufReader, Write};
    use std::net::{Shutdown, TcpListener, TcpStream};
    use std::sync::Arc;
    use std::time::Duration;

    /// What the server holds and answers, and what it was asked; kept
    /// from one connection to the next.
    struct Script {
        /// The Mails, by number, oldest first.
        inbox: Vec<Vec<u8>>,
        /// The password PASS takes.
        password: &'static str,
        /// Asked for this Mail's bytes, the server hangs up.
        hang_up_at: Option<usize>,
        /// Every command line got.
        lines: Vec<String>,
    }

    /// One session: what DELE marks goes only with QUIT.
    fn serve(
        stream: TcpStream,
        config: Arc<rustls::ServerConfig>,
        script: &parking_lot::Mutex<Script>,
    ) -> std::io::Result<()> {
        stream.set_read_timeout(Some(Duration::from_secs(10)))?;
        let socket = stream.try_clone()?;
        let connection = rustls::ServerConnection::new(config).map_err(std::io::Error::other)?;
        let mut tls = BufReader::new(rustls::StreamOwned::new(connection, stream));
        let say = |tls: &mut BufReader<_>, text: &[u8]| -> std::io::Result<()> {
            let out: &mut rustls::StreamOwned<rustls::ServerConnection, TcpStream> =
                BufReader::get_mut(tls);
            out.write_all(text)?;
            out.flush()
        };
        say(&mut tls, b"+OK POP3 ready\r\n")?;
        let mut marked: Vec<usize> = Vec::new();
        let mut line = Vec::new();
        loop {
            line.clear();
            if tls.read_until(b'\n', &mut line)? == 0 {
                return Ok(());
            }
            let text = String::from_utf8_lossy(&line)
                .trim_end_matches(['\r', '\n'])
                .to_string();
            let mut script = script.lock();
            script.lines.push(text.clone());
            let words: Vec<&str> = text.split(' ').collect();
            let number: Option<usize> = words.get(1).and_then(|n| n.parse().ok());
            let mut out: Vec<u8> = Vec::new();
            match (words.first().copied(), number) {
                (Some("USER"), _) => out.extend_from_slice(b"+OK\r\n"),
                (Some("PASS"), _) if text == format!("PASS {}", script.password) => {
                    out.extend_from_slice(b"+OK\r\n");
                }
                (Some("PASS"), _) => out.extend_from_slice(b"-ERR wrong\r\n"),
                (Some("LIST"), _) => {
                    out.extend_from_slice(b"+OK\r\n");
                    for (i, raw) in script.inbox.iter().enumerate() {
                        if !marked.contains(&(i + 1)) {
                            out.extend_from_slice(
                                format!("{} {}\r\n", i + 1, raw.len()).as_bytes(),
                            );
                        }
                    }
                    out.extend_from_slice(b".\r\n");
                }
                (Some("RETR"), Some(n)) if n >= 1 && n <= script.inbox.len() => {
                    if script.hang_up_at == Some(n) {
                        socket.shutdown(Shutdown::Both)?;
                        return Ok(());
                    }
                    out.extend_from_slice(b"+OK\r\n");
                    let raw = script.inbox[n - 1].clone();
                    let body = raw.strip_suffix(b"\r\n").unwrap_or(&raw);
                    for l in body.split(|b| *b == b'\n') {
                        let l = l.strip_suffix(b"\r").unwrap_or(l);
                        if l.starts_with(b".") {
                            out.push(b'.');
                        }
                        out.extend_from_slice(l);
                        out.extend_from_slice(b"\r\n");
                    }
                    out.extend_from_slice(b".\r\n");
                }
                (Some("DELE"), Some(n)) => {
                    marked.push(n);
                    out.extend_from_slice(b"+OK\r\n");
                }
                (Some("QUIT"), _) => {
                    marked.sort_unstable_by(|a, b| b.cmp(a));
                    for n in &marked {
                        script.inbox.remove(n - 1);
                    }
                    drop(script);
                    say(&mut tls, b"+OK bye\r\n")?;
                    return Ok(());
                }
                _ => out.extend_from_slice(b"-ERR what\r\n"),
            }
            drop(script);
            say(&mut tls, &out)?;
        }
    }

    struct Scripted {
        port: u16,
        script: Arc<parking_lot::Mutex<Script>>,
    }

    fn serving(inbox: Vec<Vec<u8>>) -> Made<Scripted> {
        let made = rcgen::generate_simple_self_signed(vec!["localhost".to_string()])?;
        let cert = rustls::pki_types::CertificateDer::from(made.cert.der().to_vec());
        let key = rustls::pki_types::PrivateKeyDer::Pkcs8(
            rustls::pki_types::PrivatePkcs8KeyDer::from(made.signing_key.serialize_der()),
        );
        #[expect(deprecated, reason = "the provider the app's TLS runs on")]
        let provider = Arc::new(rustls::crypto::ring::default_provider());
        let config = Arc::new(
            rustls::ServerConfig::builder_with_provider(provider)
                .with_safe_default_protocol_versions()?
                .with_no_client_auth()
                .with_single_cert(vec![cert], key)?,
        );
        let listener = TcpListener::bind(("127.0.0.1", 0))?;
        let port = listener.local_addr()?.port();
        let script = Arc::new(parking_lot::Mutex::new(Script {
            inbox,
            password: "secret",
            hang_up_at: None,
            lines: Vec::new(),
        }));
        let held = script.clone();
        std::thread::spawn(move || {
            for stream in listener.incoming().flatten() {
                let _ended = serve(stream, config.clone(), &held);
            }
        });
        Ok(Scripted { port, script })
    }

    fn ann_at(server: &Scripted) -> Made<Store> {
        let store = device(1, "Ann")?;
        Mail::new(&store).set_up_as(
            ("127.0.0.1", i64::from(server.port), "ann", Some("secret")),
            Some(MailProtocol::Pop3),
            None,
        )?;
        Ok(store)
    }

    fn client() -> Made<TlsMailServer> {
        Ok(TlsMailServer::with_config(trusting_first()?))
    }

    fn notes(store: &Store) -> Made<usize> {
        Ok(store.entities_of_type(note_keys::TYPE_NOTE)?.len())
    }

    #[test]
    fn each_mail_is_made_a_note_then_deleted_when_the_session_ends() -> TestResult {
        let server = serving(vec![plain("one@x", "One"), plain("two@x", "Two")])?;
        let store = ann_at(&server)?;
        let mut pop = client()?;
        let summary = fetch_mail(&store, &mut pop, &MailFetch::default())?;
        assert_eq!((summary.taken, summary.problem), (2, None));
        assert_eq!(notes(&store)?, 2);
        {
            let script = server.script.lock();
            assert!(script.inbox.is_empty());
            assert_eq!(
                script.lines,
                [
                    "USER ann",
                    "PASS secret",
                    "LIST",
                    "RETR 1",
                    "DELE 1",
                    "RETR 2",
                    "DELE 2",
                    "QUIT"
                ]
            );
        }
        let again = fetch_mail(&store, &mut pop, &MailFetch::default())?;
        assert_eq!((again.taken, again.held, again.problem), (0, 0, None));
        Ok(())
    }

    #[test]
    fn a_line_starting_with_a_dot_comes_back_as_it_was_sent() -> TestResult {
        let raw =
            String::from_utf8(plain("dot@x", "Dots"))?.replacen("\r\n\r\n", "\r\n\r\n.top\r\n", 1);
        let server = serving(vec![raw.clone().into_bytes()])?;
        let store = ann_at(&server)?;
        let setup = Mail::new(&store).setup()?.ok_or("the setup")?;
        let mut pop = client()?;
        pop.open(&setup)?;
        let got = pop.fetch(1)?;
        pop.close();
        let sent = if raw.ends_with("\r\n") {
            raw
        } else {
            format!("{raw}\r\n")
        };
        assert_eq!(String::from_utf8(got)?, sent);
        assert_eq!(server.script.lock().inbox.len(), 1, "nothing deleted");
        Ok(())
    }

    #[test]
    fn a_server_hanging_up_keeps_the_notes_and_the_mails_it_had() -> TestResult {
        let server = serving(vec![plain("one@x", "One"), plain("two@x", "Two")])?;
        server.script.lock().hang_up_at = Some(2);
        let store = ann_at(&server)?;
        let summary = fetch_mail(&store, &mut client()?, &MailFetch::default())?;
        assert_eq!(
            (summary.taken, summary.problem),
            (1, Some(MailProblem::Unreachable))
        );
        assert_eq!(notes(&store)?, 1);
        assert_eq!(
            server.script.lock().inbox.len(),
            2,
            "no QUIT, so DELE never took"
        );
        server.script.lock().hang_up_at = None;
        let again = fetch_mail(&store, &mut client()?, &MailFetch::default())?;
        assert_eq!((again.taken, again.held, again.problem), (1, 1, None));
        assert!(server.script.lock().inbox.is_empty());
        Ok(())
    }

    #[test]
    fn a_wrong_password_is_a_refused_login() -> TestResult {
        let server = serving(vec![plain("one@x", "One")])?;
        server.script.lock().password = "other";
        let store = ann_at(&server)?;
        let summary = fetch_mail(&store, &mut client()?, &MailFetch::default())?;
        assert_eq!(
            (summary.taken, summary.problem),
            (0, Some(MailProblem::Login))
        );
        // The server's own sentence comes along (obf-1399).
        assert_eq!(summary.said.as_deref(), Some("wrong"));
        assert_eq!(server.script.lock().inbox.len(), 1);
        Ok(())
    }

    #[test]
    fn a_certificate_the_app_does_not_trust_is_refused() -> TestResult {
        let server = serving(vec![plain("one@x", "One")])?;
        let store = ann_at(&server)?;
        let summary = fetch_mail(&store, &mut TlsMailServer::new()?, &MailFetch::default())?;
        assert_eq!(
            (summary.taken, summary.problem),
            (0, Some(MailProblem::Certificate))
        );
        assert!(server.script.lock().lines.is_empty(), "nothing said");
        Ok(())
    }
}
