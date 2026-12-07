//! Remembered senders (obf-1033, ADR 0085), as the Dart core's
//! `axt_senders_test.dart`.

use super::types_tests::{App, bare_visit, visit, visit_type};
use super::*;
use crate::store::tests::ticking;
use crate::{OwnProfile, SigningKey};

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;
type Made<T> = std::result::Result<T, Box<dyn std::error::Error>>;
type Rows = Vec<(String, Vec<u8>)>;

fn utc(at: DateTime<Utc>) -> chrono::NaiveDateTime {
    at.naive_utc()
}

/// A Device of its own person named `name`.
fn device(seed: u8, name: &str) -> Made<Store> {
    let store = Store::in_memory(ticking(), move || Ok(SigningKey::from_seed([seed; 32])))?;
    OwnProfile::new(&store).apply_defaults(name, None)?;
    Ok(store)
}

fn read(store: &Store, bytes: &[u8]) -> Made<AxtFile> {
    Ok(store.axt_read(bytes, &utc)?.map_err(|_| "no AXT file")?)
}

/// Every row of the library's state of `store`, by key.
fn rows(store: &Store) -> Made<Rows> {
    Ok(store.with_connection(|db| {
        let mut stmt = db.prepare("SELECT key, value FROM axt_state ORDER BY key")?;
        let rows = stmt.query_map([], |r| Ok((r.get(0)?, r.get(1)?)))?;
        Ok(rows.collect::<rusqlite::Result<Rows>>()?)
    })?)
}

fn note(text: &str) -> Value {
    ax::Note {
        title: text.split('\n').next().unwrap_or("").into(),
        text: text.into(),
        format: ax::NoteFormat::Plain,
        created: None,
        updated: None,
        tags: Vec::new(),
        relations: Vec::new(),
        extensions: Vec::new(),
    }
    .into()
}

fn note_type() -> Made<TypeDescription> {
    type_descriptions()?
        .into_iter()
        .find(|d| d.name() == types::NOTE)
        .ok_or_else(|| "a type".into())
}

fn ids(file: &AxtFile) -> Vec<String> {
    file.records.iter().map(|r| r.id.clone()).collect()
}

const MILK: &str = "3c4d5e6f-7a8b-4c9d-8e0f-1a2b3c4d5e6f";
const BREAD: &str = "4d5e6f7a-8b9c-4d0e-9f1a-2b3c4d5e6f7a";
const VISIT: &str = "5e6f7a8b-9c0d-4e1f-8a2b-3c4d5e6f7a8b";
/// In upper case, as a sender may write it.
const TEA: &str = "6F7A8B9C-0D1E-4F2A-9B3C-4D5E6F7A8B9C";

#[test]
fn a_first_file_asks_a_remembered_sender_does_not_and_an_own_file_always_asks() -> TestResult {
    let ben = device(2, "Ben")?;
    let note_type = note_type()?;
    let mut app = App::new(150);
    let first = read(
        &ben,
        &app.write(0, &[OutgoingRecord::new(MILK, &note_type, note("Milk"))])?,
    )?;
    assert!(first.asks);
    assert!(!first.from_own_device);
    ben.axt_take_with(&first, &ids(&first), None, true)?;
    assert!(!rows(&ben)?.is_empty());
    let second = read(
        &ben,
        &app.write(1, &[OutgoingRecord::new(BREAD, &note_type, note("Bread"))])?,
    )?;
    assert!(!second.asks);
    // Another app is asked about.
    let mut other = App::new(90);
    let theirs = read(
        &ben,
        &other.write(0, &[OutgoingRecord::new(TEA, &note_type, note("Tea"))])?,
    )?;
    assert!(theirs.asks);

    // A file of the user's own always asks, and never goes through the
    // library, even when it is to be remembered.
    let id = Notes::new(&ben).capture("Shopping", None, None)?.id;
    let own = read(&ben, &ben.axt_write(&[id])?)?;
    assert!(own.from_own_device);
    assert!(own.asks);
    let before = rows(&ben)?;
    ben.axt_take_with(&own, &ids(&own), None, true)?;
    assert_eq!(rows(&ben)?, before);
    assert!(read(&ben, &ben.axt_write(&[])?)?.asks);
    Ok(())
}

#[test]
fn a_remembered_sender_brings_only_what_the_library_hands_on() -> TestResult {
    let ben = device(2, "Ben")?;
    let note_type = note_type()?;
    let visit_type = visit_type()?;
    let mut app = App::new(150);
    let first = read(
        &ben,
        &app.write(
            0,
            &[
                OutgoingRecord::new(MILK, &note_type, note("Milk")),
                OutgoingRecord::new(BREAD, &note_type, note("Bread")),
                OutgoingRecord::new(VISIT, &visit_type, visit("Vet visit", Vec::new())),
            ],
        )?,
    )?;
    // Bread is not chosen; the sender is remembered.
    let made = ben.axt_take_with(&first, &[MILK.to_string(), VISIT.to_string()], None, true)?;
    let [milk, visit_note] = made.as_slice() else {
        return Err("two Notes".into());
    };
    // Milk changes, Bread and the visit stay as they were, Tea is new.
    let second = read(
        &ben,
        &app.write(
            1,
            &[
                OutgoingRecord::new(MILK, &note_type, note("Milk and eggs")),
                OutgoingRecord::new(BREAD, &note_type, note("Bread")),
                OutgoingRecord::new(VISIT, &visit_type, visit("Vet visit", Vec::new())),
                OutgoingRecord::new(TEA, &note_type, note("Tea")),
            ],
        )?,
    )?;
    assert!(!second.asks);
    let kinds: Vec<_> = second.records.iter().map(|r| r.kind).collect();
    assert_eq!(
        kinds,
        vec![
            AxtRecordKind::Update,
            AxtRecordKind::New,
            AxtRecordKind::Stale,
            AxtRecordKind::New
        ]
    );
    let made = ben.axt_take_with(&second, &ids(&second), None, false)?;
    // Bread, unchanged since the file the person took, is not offered
    // again; Tea is.
    let [tea] = made.as_slice() else {
        return Err("one Note".into());
    };
    let text = |id: &str| -> Made<String> { Ok(Notes::new(&ben).by_id(id)?.ok_or("a Note")?.text) };
    assert_eq!(text(tea)?, "Tea");
    assert_eq!(text(milk)?, "Milk and eggs");
    assert_eq!(text(visit_note)?, VISIT_TEXT_HEAD);
    // A later file with the visit changed updates it through the library.
    let third = read(
        &ben,
        &app.write(2, &[OutgoingRecord::new(VISIT, &visit_type, bare_visit())])?,
    )?;
    ben.axt_take_with(&third, &ids(&third), None, false)?;
    assert!(text(visit_note)?.starts_with("Visit\nKind: SHOT"));
    Ok(())
}

/// The first line of the visit's text.
const VISIT_TEXT_HEAD: &str = super::types_tests::VISIT_TEXT;

#[test]
fn unticked_the_librarys_state_stays_and_the_next_file_asks_again() -> TestResult {
    let ben = device(2, "Ben")?;
    let note_type = note_type()?;
    let mut app = App::new(150);
    let bytes = app.write(0, &[OutgoingRecord::new(MILK, &note_type, note("Milk"))])?;
    let file = read(&ben, &bytes)?;
    let before = rows(&ben)?;
    assert_eq!(ben.axt_take_with(&file, &ids(&file), None, false)?.len(), 1);
    assert_eq!(rows(&ben)?, before);
    let later = read(
        &ben,
        &app.write(1, &[OutgoingRecord::new(BREAD, &note_type, note("Bread"))])?,
    )?;
    assert!(later.asks);
    Ok(())
}

#[test]
fn a_take_refused_writes_neither_notes_nor_the_librarys_state() -> TestResult {
    let ben = device(2, "Ben")?;
    let note_type = note_type()?;
    let mut app = App::new(150);
    let file = read(
        &ben,
        &app.write(0, &[OutgoingRecord::new(MILK, &note_type, note("Milk"))])?,
    )?;
    let (rows_before, entries_before) = (rows(&ben)?, ben.all_entries()?.len());
    assert!(
        ben.axt_take_with(&file, &ids(&file), Some("area:x"), true)
            .is_err()
    );
    assert_eq!(rows(&ben)?, rows_before);
    assert_eq!(ben.all_entries()?.len(), entries_before);
    assert!(read(&ben, &app.write(1, &[])?)?.asks);
    Ok(())
}
