//! Attachments on the desktop (#267, ADR 0047): any file dropped onto
//! the window or picked waits in the quick note and becomes its Note's
//! Attachment, onto the Note open in the Note dialog it goes onto that
//! Note; its row on the card and in the Note dialog opens it with the
//! system's program; its Attachment Text is read in the background, a
//! PDF page by page with its scans through the OCR, into the Note's text
//! (obf-1234), read again into one more block, and the file removed on
//! its own, asked once; its row's menu moves it to another Note or makes
//! a Note of it (obf-1404), imports the events of a calendar
//! file (obf-1407) and the contacts of a vCard file
//! (obf-1405). Driven headless by egui_kittest with a fake OCR
//! and a fake opener.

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
use std::cell::RefCell;
use std::path::PathBuf;
use std::rc::Rc;
use std::sync::Arc;
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::{Duration, Instant};

use egui::accesskit::Role;
use egui::{Key, Modifiers};
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::extracted_text::HEADER;
use oldbrainfix_core::vcards::PersonCards;
use oldbrainfix_core::{
    Mail, NewFile, Note, Notes, Places, Routines, SigningKey, Store, parse_time,
};
use oldbrainfix_gui::enrich::{Engine, Enricher, Kind};
use oldbrainfix_gui::{App, Page, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

fn store() -> Result<Arc<Store>, Box<dyn std::error::Error>> {
    let now = parse_time("2026-11-13T09:00:00.000Z")?;
    let store = Store::in_memory(Box::new(move || now), || Ok(SigningKey::from_seed([7; 32])))?;
    open_note_groups(&store)?;
    Ok(Arc::new(store))
}

/// A PDF of `pages`, each a page's content stream; `/Im` draws a
/// 300 × 300 JPEG holding `scan`.
fn pdf(pages: &[&str], scan: &[u8]) -> Vec<u8> {
    let mut objects: Vec<Vec<u8>> = Vec::new();
    let kids: Vec<String> = (0..pages.len())
        .map(|i| format!("{} 0 R", 3 + 2 * i))
        .collect();
    let image = 3 + 2 * pages.len();
    let font = image + 1;
    objects.push(b"<< /Type /Catalog /Pages 2 0 R >>".to_vec());
    objects.push(
        format!(
            "<< /Type /Pages /Kids [{}] /Count {} >>",
            kids.join(" "),
            pages.len()
        )
        .into_bytes(),
    );
    for (i, content) in pages.iter().enumerate() {
        objects.push(
            format!(
                "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 {font} 0 R >> /XObject << /Im {image} 0 R >> >> /Contents {} 0 R >>",
                4 + 2 * i
            )
            .into_bytes(),
        );
        let mut stream = format!("<< /Length {} >>\nstream\n", content.len()).into_bytes();
        stream.extend_from_slice(content.as_bytes());
        stream.extend_from_slice(b"\nendstream");
        objects.push(stream);
    }
    let mut picture = format!(
        "<< /Type /XObject /Subtype /Image /Width 300 /Height 300 /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length {} >>\nstream\n",
        scan.len()
    )
    .into_bytes();
    picture.extend_from_slice(scan);
    picture.extend_from_slice(b"\nendstream");
    objects.push(picture);
    objects.push(
        b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>"
            .to_vec(),
    );
    let mut out = b"%PDF-1.7\n".to_vec();
    for (i, body) in objects.iter().enumerate() {
        out.extend_from_slice(format!("{} 0 obj\n", i + 1).as_bytes());
        out.extend_from_slice(body);
        out.extend_from_slice(b"\nendobj\n");
    }
    out.extend_from_slice(b"trailer\n<< /Root 1 0 R >>\n%%EOF\n");
    out
}

/// The JPEG the scanned page holds: only its start and end markers.
const SCAN: &[u8] = b"\xff\xd8\xff\xe0 the scanned page \xff\xd9";

/// A page with the text `text`, and a page that is a scan.
fn lease_pdf() -> Vec<u8> {
    pdf(
        &[
            "BT /F1 12 Tf 72 720 Td (Lease of the flat) Tj ET",
            "q 595 0 0 842 0 0 cm /Im Do Q",
        ],
        SCAN,
    )
}

/// The OCR: the JPEG of the scan reads as a line, anything else not.
struct FakeOcr;

impl Engine for FakeOcr {
    fn read(&mut self, bytes: Vec<u8>) -> Option<String> {
        (bytes == SCAN).then(|| "Rent 900 EUR".to_string())
    }
}

/// What the fake opener was handed, by path and content.
type Opened = Rc<RefCell<Vec<(PathBuf, Vec<u8>)>>>;

/// The window over `store` showing All Notes, its file dialog answering
/// `picked`, its opener noting what it opens into `opened`.
fn window(store: Arc<Store>, picked: Vec<PathBuf>, opened: &Opened) -> Harness<'static, App> {
    let mut app = App::new(store, "en");
    app.set_files_picker(Box::new(move |_| picked.clone()));
    let seen = opened.clone();
    // Where the copies to open go: beside the build, not in /tmp.
    let dir = PathBuf::from(env!("CARGO_TARGET_TMPDIR")).join("opened");
    app.set_photo_opener(
        dir,
        Box::new(move |path| {
            let bytes = std::fs::read(path)?;
            seen.borrow_mut().push((path.to_path_buf(), bytes));
            Ok(())
        }),
    );
    app.select(Selection::All);
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 900.0))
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

fn notes(store: &Store) -> Result<Vec<Note>, Box<dyn std::error::Error>> {
    Ok(Notes::new(store).all()?)
}

fn shows<S>(harness: &Harness<'_, S>, label: &str) -> bool {
    harness.query_all_by_label(label).next().is_some()
}

/// Whether a field of the editor holds `text`.
fn field_holds<S>(harness: &Harness<'_, S>, text: &str) -> bool {
    let typed = |role| matches!(role, Role::TextInput | Role::MultilineTextInput);
    harness
        .query_all_by(|n| typed(n.role()) && n.value().as_deref() == Some(text))
        .next()
        .is_some()
}

/// What every text field of the window holds.
fn fields<S>(harness: &Harness<'_, S>) -> Vec<Option<String>> {
    let typed = |role| matches!(role, Role::TextInput | Role::MultilineTextInput);
    harness
        .query_all_by(|n| typed(n.role()))
        .map(|n| n.value())
        .collect()
}

/// Waits until `done` holds, for at most ten seconds.
fn eventually(done: impl Fn() -> bool) -> bool {
    let until = Instant::now() + Duration::from_secs(10);
    while !done() {
        if Instant::now() > until {
            return false;
        }
        std::thread::sleep(Duration::from_millis(5));
    }
    true
}

fn drop_paths(harness: &mut Harness<'_, App>, paths: &[PathBuf]) {
    harness.input_mut().dropped_files = paths
        .iter()
        .map(|path| std::sync::Arc::new(Dropped(path.clone())) as egui::DroppedFileHandle)
        .collect();
    harness.run();
}

#[test]
fn files_dropped_onto_the_window_wait_in_the_quick_note_and_are_attached() -> TestResult {
    let store = store()?;
    let dir = tempfile::tempdir()?;
    let (lease, list) = (dir.path().join("Lease.pdf"), dir.path().join("list.zip"));
    std::fs::write(&lease, lease_pdf())?;
    std::fs::write(&list, b"PK\x03\x04 not really")?;
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    drop_paths(&mut harness, &[lease, list]);
    // They wait in the quick note, nothing written yet.
    assert!(harness.state().quick_note_open());
    assert!(notes(&store)?.is_empty());
    assert!(shows(&harness, "Lease.pdf") && shows(&harness, "list.zip"));
    harness.key_press_modifiers(Modifiers::COMMAND, Key::Enter);
    harness.run();
    let saved = notes(&store)?;
    assert_eq!(saved.len(), 1);
    let files = &saved[0].attachments;
    assert_eq!(files.len(), 2);
    // The PDF's pages were counted: this computer reads it either way,
    // and a phone too, up to ten pages (Q645).
    assert_eq!(
        (files[0].name.as_str(), files[0].pages),
        ("Lease.pdf", Some(2))
    );
    assert!(!files[0].computer);
    assert_eq!(files[1].media_type, "application/zip");
    assert!(Notes::new(&store).has_file(&files[1].hash));
    // Each file is a row of the card that opens it.
    assert!(shows(&harness, "Open Lease.pdf") && shows(&harness, "Open list.zip"));
    Ok(())
}

#[test]
fn a_file_dropped_onto_the_note_dialog_goes_onto_its_note() -> TestResult {
    let store = store()?;
    let note = Notes::new(&store).capture("Flat", None, None)?;
    let dir = tempfile::tempdir()?;
    let deed = dir.path().join("deed.odt");
    std::fs::write(&deed, b"not really odt")?;
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    harness.state_mut().select_note(&note.id);
    harness.run();
    drop_paths(&mut harness, &[deed]);
    assert!(!harness.state().quick_note_open());
    let flat = Notes::new(&store).by_id(&note.id)?.ok_or("Flat")?;
    assert_eq!(flat.attachments.len(), 1);
    assert_eq!(flat.attachments[0].name, "deed.odt");
    assert_eq!(notes(&store)?.len(), 1);
    // Its row in the dialog opens it.
    assert!(shows(&harness, "Open deed.odt"));
    Ok(())
}

#[test]
fn attach_a_file_picks_files_for_the_note_open_or_a_cards_note() -> TestResult {
    let store = store()?;
    let note = Notes::new(&store).capture("Flat", None, None)?;
    let lease = Notes::new(&store).capture("Lease", None, None)?;
    let dir = tempfile::tempdir()?;
    let deed = dir.path().join("deed.txt");
    std::fs::write(&deed, b"The deed")?;
    let opened = Opened::default();
    let mut harness = window(store.clone(), vec![deed], &opened);
    // From the Note dialog, onto its Note.
    harness.state_mut().select_note(&note.id);
    harness.run();
    rail::choose(&mut harness, "Add");
    harness.get_by_label("Attach a file…").click_accesskit();
    harness.run();
    let flat = Notes::new(&store).by_id(&note.id)?.ok_or("Flat")?;
    assert_eq!(flat.attachments.len(), 1);
    // From a card's Add ▸, onto the card's Note (obf-1014); File has
    // no Attach a file… any more.
    harness.state_mut().close_note();
    harness.run();
    harness.get_by_label("File").click();
    harness.run();
    assert!(harness.query_by_label("Attach a file…").is_none());
    harness.key_press(Key::Escape);
    harness.run();
    harness
        .get_by_role_and_label(egui::accesskit::Role::Button, "Lease")
        .click_secondary();
    harness.run();
    harness.get_by_label("Add").click();
    harness.run();
    harness.get_by_label("Attach a file…").click_accesskit();
    harness.run();
    assert!(!harness.state().quick_note_open());
    let lease = Notes::new(&store).by_id(&lease.id)?.ok_or("Lease")?;
    assert_eq!(lease.attachments.len(), 1);
    Ok(())
}

#[test]
fn a_file_too_large_is_not_attached_and_is_announced() -> TestResult {
    let store = store()?;
    let dir = tempfile::tempdir()?;
    let huge = dir.path().join("film.mkv");
    // Sparse: told by its size, never read.
    std::fs::File::create(&huge)?.set_len(oldbrainfix_core::notes::MAX_FILE_BYTES + 1)?;
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    drop_paths(&mut harness, &[huge]);
    assert!(!harness.state().quick_note_open());
    assert_eq!(harness.state().notice(), Some("A file was not attached."));
    assert!(notes(&store)?.is_empty());
    Ok(())
}

#[test]
fn a_click_on_an_attachment_opens_a_copy_with_the_systems_program() -> TestResult {
    let store = store()?;
    let bytes = lease_pdf();
    let file = NewFile {
        name: "Lease.pdf",
        media_type: "application/pdf",
        bytes: &bytes,
        pages: Some(2),
    };
    let captured = Notes::new(&store).capture_with_files("", None, None, &[], &[], &[file])?;
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    // A Note of a file alone: the file is its card, titled by its name.
    assert!(captured.alone_file().is_some());
    harness.get_by_label("Open Lease.pdf").click();
    harness.run();
    let seen = opened.borrow();
    assert_eq!(seen.len(), 1);
    // The copy is named by the file's hash and its ending alone.
    let hash = &captured.attachments[0].hash;
    let copy = seen[0].0.file_name().and_then(|n| n.to_str()).unwrap();
    assert_eq!(copy, format!("{}.pdf", &hash[..16]));
    assert_eq!(seen[0].1, bytes);
    // A PDF opens without a question; nothing selected or opened besides.
    assert!(!shows(&harness, "Open this file?"));
    assert!(!harness.state().note_open());
    Ok(())
}

#[test]
fn a_file_that_could_run_a_program_asks_first_once() -> TestResult {
    let store = store()?;
    let bytes = b"MZ not really a program".to_vec();
    let file = NewFile {
        name: "Lease.pdf.exe",
        media_type: "application/pdf",
        bytes: &bytes,
        pages: None,
    };
    let captured = Notes::new(&store).capture_with_files("", None, None, &[], &[], &[file])?;
    let hash = captured.attachments[0].hash.clone();
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    harness.get_by_label("Open Lease.pdf.exe").click();
    harness.run();
    // Its media type says PDF, its ending a program: it asks, naming it.
    assert!(shows(&harness, "Open this file?"));
    assert!(shows(
        &harness,
        "\"Lease.pdf.exe\" could run a program. Open it anyway?"
    ));
    // The user's own file names nobody.
    assert!(
        harness
            .query_all_by_label_contains("added it.")
            .next()
            .is_none()
    );
    assert!(opened.borrow().is_empty());
    // Cancel opens nothing.
    harness.get_by_label("Cancel").click();
    harness.run();
    assert!(!shows(&harness, "Open this file?"));
    assert!(opened.borrow().is_empty());
    // Asked again on the next click, and "Open anyway" opens it once.
    harness.get_by_label("Open Lease.pdf.exe").click();
    harness.run();
    harness.get_by_label("Open anyway").click();
    harness.run();
    assert!(!shows(&harness, "Open this file?"));
    let seen = opened.borrow();
    assert_eq!(seen.len(), 1);
    let copy = seen[0].0.file_name().and_then(|n| n.to_str()).unwrap();
    assert_eq!(copy, format!("{}.exe", &hash[..16]));
    assert_eq!(seen[0].1, bytes);
    Ok(())
}

#[test]
fn the_question_comes_over_the_note_dialog_and_cancel_leaves_the_note_open() -> TestResult {
    let store = store()?;
    let file = NewFile {
        name: "fix.sh",
        media_type: "",
        bytes: b"echo hi",
        pages: None,
    };
    let note = Notes::new(&store).capture_with_files("Tap", None, None, &[], &[], &[file])?;
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    harness.state_mut().select_note(&note.id);
    harness.run();
    assert!(harness.state().note_open());
    // The row in the Note dialog, drawn after the card's.
    let rows: Vec<_> = harness.query_all_by_label("Open fix.sh").collect();
    rows.last().ok_or("the dialog's row")?.click_accesskit();
    harness.run();
    assert!(shows(
        &harness,
        "\"fix.sh\" could run a program. Open it anyway?"
    ));
    // Ctrl+Enter, the key of a dialog's main action, opens nothing here.
    harness.key_press_modifiers(Modifiers::COMMAND, Key::Enter);
    harness.run();
    assert!(opened.borrow().is_empty());
    assert!(shows(&harness, "Open this file?"));
    // Cancel: the question goes, the Note dialog stays.
    harness.get_by_label("Cancel").click();
    harness.run();
    assert!(!shows(&harness, "Open this file?"));
    assert!(harness.state().note_open());
    assert!(opened.borrow().is_empty());
    Ok(())
}

#[test]
fn the_reader_reads_every_waiting_file_a_pdf_page_by_page_with_its_scans() -> TestResult {
    let store = store()?;
    let notes = Notes::new(&store);
    let lease = lease_pdf();
    let broken = b"%PDF-1.7 cut off".to_vec();
    let files = [
        ("Lease.pdf", lease.as_slice()),
        ("Broken.pdf", broken.as_slice()),
        ("milk.txt", b"Milk\r\neggs".as_slice()),
        ("photos.zip", b"PK\x03\x04".as_slice()),
    ];
    let mut hashes = Vec::new();
    let note = notes.capture("Papers", None, None)?;
    for (name, bytes) in files {
        let file = NewFile {
            name,
            media_type: "",
            bytes,
            // Not counted: left to a computer, which this is.
            pages: None,
        };
        hashes.push(notes.attach_file(&note.id, &file)?);
    }
    let reader = Enricher::spawn(
        store.clone(),
        Kind::AttachmentTexts,
        Box::new(FakeOcr),
        Box::new(|| {}),
    );
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    harness
        .state_mut()
        .set_attachment_reader(Some(reader.clone()));
    // Read, its text field null: the text went into the Note's (obf-1234).
    let read = |hash: &str| {
        notes
            .by_id(&note.id)
            .ok()
            .flatten()
            .is_some_and(|n| n.removed_attachment_texts.iter().any(|h| h == hash))
    };
    assert!(eventually(|| read(&hashes[0])
        && read(&hashes[1])
        && read(&hashes[2])));
    let text = notes.by_id(&note.id)?.ok_or("Papers")?.text;
    // The text page and the scan, a blank line between them, each file a
    // block of its own; a PDF that does not read appends nothing, and is
    // not read again and again.
    assert!(text.starts_with("Papers\n\n"), "{text:?}");
    assert!(text.contains(&format!("{HEADER}\nLease of the flat\n\nRent 900 EUR")));
    assert!(text.contains(&format!("{HEADER}\nMilk\neggs")));
    assert_eq!(text.matches(HEADER).count(), 2, "{text:?}");
    // A file of a kind without text is never read.
    assert!(!read(&hashes[3]));
    assert!(notes.unread_attachments(true)?.is_empty());
    // The Note dialog shows it in the Note's text, nothing under the file.
    harness.state_mut().select_note(&note.id);
    harness.run();
    assert!(field_holds(&harness, &text));
    assert!(!shows(&harness, "Attachment Text"));
    Ok(())
}

#[test]
fn removing_a_file_asks_once_and_touches_only_the_file() -> TestResult {
    let store = store()?;
    let notes = Notes::new(&store);
    let note = notes.capture("Shopping", None, None)?;
    let file = NewFile {
        name: "milk.txt",
        media_type: "text/plain",
        bytes: b"Milk",
        pages: None,
    };
    let hash = notes.attach_file(&note.id, &file)?;
    assert!(notes.set_attachment_text(&note.id, &hash, "Milk")?);
    let text = format!("Shopping\n\n{HEADER}\nMilk");
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    harness.state_mut().select_note(&note.id);
    harness.run();
    // Nothing of its text under it to take over or remove (obf-1234).
    assert!(!shows(&harness, "Remove generated text"));
    assert!(!shows(&harness, "Replace Note text"));
    let shown = || notes.by_id(&note.id).ok().flatten().ok_or("Shopping");
    // The file goes after one question; the text stays as it is.
    harness.get_by_label("Remove Attachment").click_accesskit();
    harness.run();
    assert!(shows(&harness, "Remove this Attachment?"));
    assert!(shows(
        &harness,
        "The file goes from all your Devices and from everyone you share the Note's Area with. The text stays on the Note."
    ));
    assert_eq!(shown()?.attachments.len(), 1);
    harness
        .query_all_by_label("Remove")
        .next_back()
        .ok_or("Remove")?
        .click_accesskit();
    harness.run();
    let after = shown()?;
    assert!(after.attachments.is_empty());
    assert!(after.removed_attachments.is_empty());
    assert_eq!(after.text, text);
    assert!(field_holds(&harness, &text));
    Ok(())
}

#[test]
fn a_file_dropped_over_a_dialog_on_the_note_dialog_waits_for_a_new_note() -> TestResult {
    let store = store()?;
    let note = Notes::new(&store).capture("Flat", None, None)?;
    let dir = tempfile::tempdir()?;
    let deed = dir.path().join("deed.odt");
    std::fs::write(&deed, b"not really odt")?;
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    harness.state_mut().select_note(&note.id);
    harness.run();
    // The Settings lie over the Note dialog: the file is not the Note's.
    harness.state_mut().open(Page::Settings);
    harness.run();
    assert!(harness.state().note_open());
    drop_paths(&mut harness, &[deed]);
    let flat = Notes::new(&store).by_id(&note.id)?.ok_or("Flat")?;
    assert!(flat.attachments.is_empty());
    assert!(harness.state().quick_note_open());
    assert!(shows(&harness, "deed.odt"));
    Ok(())
}

#[test]
fn a_file_whose_bytes_are_not_here_yet_is_not_read_and_says_so_when_opened() -> TestResult {
    let store = store()?;
    let notes = Notes::new(&store);
    let file = NewFile {
        name: "milk.txt",
        media_type: "text/plain",
        bytes: b"Milk",
        pages: None,
    };
    let note = notes.capture_with_files("Shopping", None, None, &[], &[], &[file])?;
    let hash = note.attachments[0].hash.clone();
    // As a file another Device attached arrives before its bytes; one
    // beside it is here, read first.
    store.drop_blob("file", &hash)?;
    let here = NewFile {
        name: "eggs.txt",
        media_type: "text/plain",
        bytes: b"Eggs",
        pages: None,
    };
    let other = notes.capture_with_files("Breakfast", None, None, &[], &[], &[here])?;
    let reader = Enricher::spawn(
        store.clone(),
        Kind::AttachmentTexts,
        Box::new(FakeOcr),
        Box::new(|| {}),
    );
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    harness
        .state_mut()
        .set_attachment_reader(Some(reader.clone()));
    // The one here is read, so the reader ran past the other.
    assert!(eventually(|| {
        notes
            .by_id(&other.id)
            .ok()
            .flatten()
            .is_some_and(|n| !n.removed_attachment_texts.is_empty())
    }));
    assert!(eventually(|| reader.current().is_none()));
    let kept = notes.by_id(&note.id)?.ok_or("Shopping")?;
    assert!(kept.attachment_texts.is_empty() && kept.removed_attachment_texts.is_empty());
    assert_eq!(kept.text, "Shopping");
    assert_eq!(notes.unread_attachments(true)?.len(), 1);
    harness.get_by_label("Open milk.txt").click();
    harness.run();
    assert!(opened.borrow().is_empty());
    assert_eq!(
        harness.state().notice(),
        Some("An Attachment was not opened.")
    );
    Ok(())
}

#[test]
fn a_files_text_is_read_again_into_one_more_block_of_the_notes_text() -> TestResult {
    let store = store()?;
    let notes = Notes::new(&store);
    let note = notes.capture("", None, None)?;
    let file = NewFile {
        name: "list.md",
        media_type: "",
        bytes: b"Milk\neggs",
        pages: None,
    };
    let hash = notes.attach_file(&note.id, &file)?;
    assert!(notes.set_attachment_text(&note.id, &hash, "Old text")?);
    // As the app's shell does: the reader tells the window it wrote, and
    // the window reads the log again.
    let changes = Arc::new(AtomicU64::new(0));
    let told = changes.clone();
    let reader = Enricher::spawn(
        store.clone(),
        Kind::AttachmentTexts,
        Box::new(FakeOcr),
        Box::new(move || {
            told.fetch_add(1, Ordering::SeqCst);
        }),
    );
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    harness.state_mut().watch_changes(changes);
    harness.state_mut().set_attachment_reader(Some(reader));
    harness.state_mut().select_note(&note.id);
    harness.run();
    let text = || notes.by_id(&note.id).ok().flatten().map(|n| n.text);
    let both = format!("{HEADER}\nOld text\n\n{HEADER}\nMilk\neggs");
    harness
        .get_by_label("Read the text again")
        .click_accesskit();
    harness.run();
    assert!(eventually(|| text().as_deref() == Some(both.as_str())));
    // The open dialog's field takes it, and keeps it as it closes. The
    // reader tells the window only after its write is seen here, so frames
    // run until the window has heard of it.
    let until = Instant::now() + Duration::from_secs(10);
    while !field_holds(&harness, &both) && Instant::now() < until {
        std::thread::sleep(Duration::from_millis(5));
        harness.run();
    }
    assert!(
        field_holds(&harness, &both),
        "fields {:?}, stored {:?}",
        fields(&harness),
        text()
    );
    harness.state_mut().close_note();
    harness.run();
    assert_eq!(text().as_deref(), Some(both.as_str()));
    Ok(())
}

/// The entries of a file's menu, in their order (obf-1401).
const ENTRIES: [&str; 2] = ["Open", "Save as…"];

/// Those after them where the file may leave its Note (obf-1404).
const LEAVING: [&str; 2] = ["Move to another Note…", "Make a Note of it"];

/// The Note `text` with the text file "milk.txt" holding "Milk".
fn with_milk(store: &Store, text: &str) -> Result<Note, Box<dyn std::error::Error>> {
    let file = NewFile {
        name: "milk.txt",
        media_type: "text/plain",
        bytes: b"Milk",
        pages: None,
    };
    Ok(Notes::new(store).capture_with_files(text, None, None, &[], &[], &[file])?)
}

/// The names the save dialog was offered.
type Proposed = Rc<RefCell<Vec<String>>>;

/// Lets the save dialog answer `to`, noting the names it is offered.
fn save_to(harness: &mut Harness<'_, App>, to: Option<PathBuf>) -> Proposed {
    let proposed = Proposed::default();
    let seen = proposed.clone();
    harness
        .state_mut()
        .set_file_saver(Box::new(move |title, name| {
            assert_eq!(title, "Save Attachment");
            seen.borrow_mut().push(name.to_string());
            to.clone()
        }));
    proposed
}

/// Opens the menu of the last row of "milk.txt" drawn, the Note
/// dialog's while it is open: by its ⋮, or by a right-click on the row.
fn open_file_menu(harness: &mut Harness<'_, App>, by_more: bool) -> TestResult {
    open_menu_of(harness, "milk.txt", by_more)
}

/// [`open_file_menu`] of the last row of the file `name`.
fn open_menu_of(harness: &mut Harness<'_, App>, name: &str, by_more: bool) -> TestResult {
    let label = if by_more {
        format!("More for {name}")
    } else {
        format!("Open {name}")
    };
    let label = label.as_str();
    harness
        .query_all_by_role_and_label(Role::Button, label)
        .last()
        .ok_or("no row")?
        .scroll_to_me();
    harness.run();
    let row = harness
        .query_all_by_role_and_label(Role::Button, label)
        .last()
        .ok_or("no row")?;
    if by_more {
        row.click();
    } else {
        row.click_secondary();
    }
    harness.run();
    for entry in ENTRIES {
        assert!(shows(harness, entry), "{entry}");
    }
    Ok(())
}

/// Picks `entry` in the menu open.
fn pick(harness: &mut Harness<'_, App>, entry: &str) {
    harness.get_by_role_and_label(Role::Button, entry).click();
    harness.run();
    assert!(!shows(harness, "Save as…"), "the menu stays open");
}

#[test]
fn a_files_menu_on_its_card_saves_a_copy_where_the_user_says() -> TestResult {
    let store = store()?;
    with_milk(&store, "")?;
    let dir = tempfile::tempdir()?;
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    // Its ⋮ and a right-click offer the same.
    for (by_more, name) in [(true, "a.txt"), (false, "b.txt")] {
        let to = dir.path().join(name);
        let proposed = save_to(&mut harness, Some(to.clone()));
        open_file_menu(&mut harness, by_more)?;
        // Neither opens the file or the Note.
        assert!(opened.borrow().is_empty());
        assert!(!harness.state().note_open());
        pick(&mut harness, "Save as…");
        assert_eq!(*proposed.borrow(), ["milk.txt"]);
        assert_eq!(std::fs::read(&to)?, b"Milk");
        // Saved says nothing.
        assert_eq!(harness.state().notice(), None);
    }
    assert!(opened.borrow().is_empty());
    assert!(!harness.state().note_open());
    Ok(())
}

#[test]
fn open_in_a_files_menu_opens_it_as_a_click_does() -> TestResult {
    let store = store()?;
    with_milk(&store, "")?;
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    harness.get_by_label("Open milk.txt").click();
    harness.run();
    open_file_menu(&mut harness, true)?;
    pick(&mut harness, "Open");
    open_file_menu(&mut harness, false)?;
    pick(&mut harness, "Open");
    let seen = opened.borrow();
    assert_eq!(seen.len(), 3);
    assert_eq!(seen[0], seen[1]);
    assert_eq!(seen[0], seen[2]);
    assert!(!harness.state().note_open());
    Ok(())
}

#[test]
fn a_files_menu_in_the_note_dialog_offers_the_same() -> TestResult {
    let store = store()?;
    let note = with_milk(&store, "Shopping")?;
    let dir = tempfile::tempdir()?;
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    harness.state_mut().select_note(&note.id);
    harness.run();
    for (by_more, name) in [(true, "a.txt"), (false, "b.txt")] {
        let to = dir.path().join(name);
        save_to(&mut harness, Some(to.clone()));
        open_file_menu(&mut harness, by_more)?;
        pick(&mut harness, "Save as…");
        assert_eq!(std::fs::read(&to)?, b"Milk");
    }
    // What stands under the row stays.
    assert!(shows(&harness, "Remove Attachment"));
    assert!(harness.state().note_open());
    assert!(opened.borrow().is_empty());
    Ok(())
}

#[test]
fn a_sections_file_on_a_full_card_saves_too() -> TestResult {
    let store = store()?;
    let shopping = Notes::new(&store).capture("Shopping", None, None)?;
    let list = with_milk(&store, "List")?;
    Notes::new(&store).merge(&list.id, &shopping.id)?;
    let dir = tempfile::tempdir()?;
    let to = dir.path().join("a.txt");
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    // Only the detailed view shows the Section.
    let compact = harness
        .query_by_role_and_label(Role::Button, "Show detailed view")
        .map(|view| view.click());
    if compact.is_some() {
        harness.run();
    }
    let proposed = save_to(&mut harness, Some(to.clone()));
    open_file_menu(&mut harness, true)?;
    pick(&mut harness, "Save as…");
    // Found by the Section holding it, its name with it.
    assert_eq!(*proposed.borrow(), ["milk.txt"]);
    assert_eq!(std::fs::read(&to)?, b"Milk");
    Ok(())
}

#[test]
fn backing_out_of_saving_a_file_writes_and_says_nothing() -> TestResult {
    let store = store()?;
    with_milk(&store, "")?;
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    let proposed = save_to(&mut harness, None);
    open_file_menu(&mut harness, true)?;
    pick(&mut harness, "Save as…");
    assert_eq!(proposed.borrow().len(), 1);
    assert_eq!(harness.state().notice(), None);
    Ok(())
}

#[test]
fn a_file_that_cannot_be_written_there_is_announced() -> TestResult {
    let store = store()?;
    with_milk(&store, "")?;
    let dir = tempfile::tempdir()?;
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    let to = dir.path().join("no such folder/milk.txt");
    save_to(&mut harness, Some(to));
    open_file_menu(&mut harness, true)?;
    pick(&mut harness, "Save as…");
    let said = "An Attachment was not saved.";
    assert_eq!(harness.state().notice(), Some(said));
    // Its click opens the cause and the fix.
    harness.get_by_label(said).click();
    harness.run();
    let cause = "The file could not be written there.";
    assert!(harness.query_all_by_label_contains(cause).next().is_some());
    Ok(())
}

#[test]
fn saving_a_file_whose_bytes_are_not_here_is_announced_before_the_dialog() -> TestResult {
    let store = store()?;
    let note = with_milk(&store, "")?;
    store.drop_blob("file", &note.attachments[0].hash)?;
    let dir = tempfile::tempdir()?;
    let to = dir.path().join("milk.txt");
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    let proposed = save_to(&mut harness, Some(to.clone()));
    open_file_menu(&mut harness, true)?;
    pick(&mut harness, "Save as…");
    assert!(proposed.borrow().is_empty());
    assert!(!to.exists());
    let said = "An Attachment was not saved.";
    assert_eq!(harness.state().notice(), Some(said));
    harness.get_by_label(said).click();
    harness.run();
    let cause = "The Attachment is not on this Device yet.";
    assert!(harness.query_all_by_label_contains(cause).next().is_some());
    Ok(())
}

/// A file dropped in by its path, as eframe hands one over (egui 0.37).
#[derive(Debug)]
struct Dropped(std::path::PathBuf);

impl egui::DroppedFile for Dropped {
    fn path(&self) -> &std::path::Path {
        &self.0
    }

    fn bytes(&self) -> Result<Vec<u8>, String> {
        std::fs::read(&self.0).map_err(|e| e.to_string())
    }
}

/// The names of the files the Note `id` holds.
fn files_of(store: &Store, id: &str) -> Result<Vec<String>, Box<dyn std::error::Error>> {
    let note = Notes::new(store).by_id(id)?.ok_or("the Note")?;
    Ok(note.attachments.into_iter().map(|a| a.name).collect())
}

/// Clicks Open in the line at the top, as the split's tests find it.
fn open_at_the_top(harness: &mut Harness<'_, App>) -> TestResult {
    harness
        .query_all_by_role_and_label(Role::Button, "Open")
        .last()
        .ok_or("Open at the top")?
        .click();
    harness.run();
    Ok(())
}

/// Clicks the last `label` drawn, the picker's row while it is open.
fn click_last(harness: &mut Harness<'_, App>, label: &str) -> TestResult {
    harness
        .query_all_by_label(label)
        .last()
        .ok_or_else(|| format!("no {label:?}"))?
        .click();
    harness.run();
    Ok(())
}

#[test]
fn move_to_another_note_in_a_files_menu_puts_it_on_the_note_picked() -> TestResult {
    let store = store()?;
    let plumber = Notes::new(&store).capture("Plumber", None, None)?;
    let shopping = with_milk(&store, "Shopping")?;
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    let count = |harness: &Harness<'_, App>, label| harness.query_all_by_label(label).count();
    let (sources, others) = (count(&harness, "Shopping"), count(&harness, "Plumber"));
    open_file_menu(&mut harness, true)?;
    for entry in LEAVING {
        assert!(shows(&harness, entry), "{entry}");
    }
    pick(&mut harness, "Move to another Note…");
    harness.run_steps(8);
    // The picker lists every Note but the file's own.
    assert_eq!(count(&harness, "Shopping"), sources);
    assert_eq!(count(&harness, "Plumber"), others + 1);
    assert_eq!(files_of(&store, &shopping.id)?, ["milk.txt"]);

    click_last(&mut harness, "Plumber")?;
    assert_eq!(files_of(&store, &plumber.id)?, ["milk.txt"]);
    assert!(files_of(&store, &shopping.id)?.is_empty());
    assert!(!shows(&harness, "Move to another Note…"));
    // Said at the top, whose Open shows the Note it went to.
    assert!(shows(&harness, "Moved to “Plumber”"));
    open_at_the_top(&mut harness)?;
    assert!(field_holds(&harness, "Plumber"));
    assert!(!shows(&harness, "Moved to “Plumber”"));
    Ok(())
}

#[test]
fn a_file_whose_note_went_meanwhile_stays_and_is_announced() -> TestResult {
    let store = store()?;
    let plumber = Notes::new(&store).capture("Plumber", None, None)?;
    let shopping = with_milk(&store, "Shopping")?;
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    open_file_menu(&mut harness, true)?;
    pick(&mut harness, "Move to another Note…");
    harness.run_steps(8);
    // A sync puts the Note in the trash while the picker shows.
    Routines::new(&store).trash_note(&plumber.id)?;
    click_last(&mut harness, "Plumber")?;
    assert_eq!(
        harness.state().notice(),
        Some("An Attachment was not moved.")
    );
    assert_eq!(files_of(&store, &shopping.id)?, ["milk.txt"]);
    assert!(files_of(&store, &plumber.id)?.is_empty());
    Ok(())
}

#[test]
fn a_file_moved_is_read_in_its_new_note() -> TestResult {
    let store = store()?;
    let notes = Notes::new(&store);
    let plumber = notes.capture("Plumber", None, None)?;
    let shopping = with_milk(&store, "Shopping")?;
    let reader = Enricher::spawn(
        store.clone(),
        Kind::AttachmentTexts,
        Box::new(FakeOcr),
        Box::new(|| {}),
    );
    let holds = |id: &str| {
        let note = notes.by_id(id).ok().flatten();
        note.is_some_and(|n| n.text.contains(&format!("{HEADER}\nMilk")))
    };
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    // The reader starts with the window.
    harness.state_mut().set_attachment_reader(Some(reader));
    assert!(eventually(|| holds(&shopping.id)));
    harness.run_steps(4);
    open_file_menu(&mut harness, true)?;
    pick(&mut harness, "Move to another Note…");
    harness.run_steps(8);
    click_last(&mut harness, "Plumber")?;
    assert!(eventually(|| holds(&plumber.id)));
    // What was read out of it before stays where it was.
    assert!(holds(&shopping.id));
    Ok(())
}

#[test]
fn make_a_note_of_it_files_a_new_note_with_the_file_beside_its_note() -> TestResult {
    let store = store()?;
    let area = Places::new(&store).add_area("Household")?;
    let shopping = with_milk(&store, "Shopping")?;
    Notes::new(&store).file(&shopping.id, &area.id)?;
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    // From the Note dialog, whose row goes with the file.
    harness.state_mut().select_note(&shopping.id);
    harness.run();
    open_file_menu(&mut harness, false)?;
    pick(&mut harness, "Make a Note of it");
    let made = notes(&store)?
        .into_iter()
        .find(|n| n.id != shopping.id)
        .ok_or("the Note made")?;
    assert_eq!(made.place.as_deref(), Some(area.id.as_str()));
    assert_eq!(made.text, "");
    assert_eq!(files_of(&store, &made.id)?, ["milk.txt"]);
    assert!(files_of(&store, &shopping.id)?.is_empty());
    assert!(!shows(&harness, "Remove Attachment"));
    // Its Note stays open, and the top's Open shows the one made.
    assert!(field_holds(&harness, "Shopping"));
    assert!(shows(&harness, "Moved to its own Note"));
    open_at_the_top(&mut harness)?;
    assert!(!field_holds(&harness, "Shopping"));
    assert!(shows(&harness, "Remove Attachment"));
    assert!(!shows(&harness, "Moved to its own Note"));
    Ok(())
}

#[test]
fn a_file_in_a_legacy_space_only_opens_and_saves() -> TestResult {
    let store = store()?;
    let note = with_milk(&store, "Shopping")?;
    with_contacts(&store, CARDS)?;
    store.set_local_setting(oldbrainfix_core::store::LEGACY_SPACE_KEY, "yes")?;
    let mut app = App::for_legacy_space(store, "en", "Ann");
    let dir = PathBuf::from(env!("CARGO_TARGET_TMPDIR")).join("opened");
    app.set_photo_opener(dir, Box::new(|_| Ok(())));
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 900.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    harness.run();
    open_menu_of(&mut harness, "people.vcf", true)?;
    assert!(!shows(&harness, "Import…"));
    harness.key_press(egui::Key::Escape);
    harness.run();
    assert!(!shows(&harness, "Save as…"), "menu still open");
    // On the card, and in the Note dialog.
    for in_dialog in [false, true] {
        if in_dialog {
            harness.state_mut().select_note(&note.id);
            harness.run();
        }
        open_file_menu(&mut harness, true)?;
        for entry in LEAVING {
            assert!(!shows(&harness, entry), "{entry}");
        }
        pick(&mut harness, "Open");
    }
    Ok(())
}

/// Two contacts, and a card naming nobody.
const CARDS: &[u8] = b"BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Anna Schmidt\r\nEND:VCARD\r\n\
BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Ben Weber\r\nEND:VCARD\r\n\
BEGIN:VCARD\r\nVERSION:3.0\r\nNOTE:nobody\r\nEND:VCARD\r\n";

/// The Note "Contacts" with the vCard file "people.vcf" holding `bytes`.
fn with_contacts(store: &Store, bytes: &[u8]) -> Result<Note, Box<dyn std::error::Error>> {
    let file = NewFile {
        name: "people.vcf",
        media_type: "text/vcard",
        bytes,
        pages: None,
    };
    Ok(Notes::new(store).capture_with_files("Contacts", None, None, &[], &[], &[file])?)
}

/// Clicks the button `label` of the question asked.
fn answer(harness: &mut Harness<'_, App>, label: &str) -> TestResult {
    harness
        .query_all_by_role_and_label(Role::Button, label)
        .last()
        .ok_or_else(|| format!("no {label:?}"))?
        .click();
    // An Import repaints while it runs.
    harness.run_steps(4);
    Ok(())
}

#[test]
fn only_a_contact_files_menu_offers_import() -> TestResult {
    let store = store()?;
    with_milk(&store, "Shopping")?;
    with_contacts(&store, CARDS)?;
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    open_file_menu(&mut harness, true)?;
    assert!(!shows(&harness, "Import…"));
    pick(&mut harness, "Open");
    open_menu_of(&mut harness, "people.vcf", true)?;
    assert!(shows(&harness, "Import…"));
    Ok(())
}

#[test]
fn a_contact_file_is_imported_once_confirmed_and_stays_on_its_note() -> TestResult {
    const BODY: &str = "The file holds 2 contacts. Each becomes a Person.";
    let store = store()?;
    let note = with_contacts(&store, CARDS)?;
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    // Cancel makes nothing.
    open_menu_of(&mut harness, "people.vcf", true)?;
    pick(&mut harness, "Import…");
    harness.run_steps(8);
    assert!(shows(&harness, BODY));
    answer(&mut harness, "Cancel")?;
    assert!(!shows(&harness, BODY));
    assert!(!harness.state().importing());
    assert!(PersonCards::new(&store).persons()?.is_empty());

    open_menu_of(&mut harness, "people.vcf", true)?;
    pick(&mut harness, "Import…");
    harness.run_steps(8);
    answer(&mut harness, "Import")?;
    let until = Instant::now() + Duration::from_secs(10);
    while harness.state().notice() != Some("Import finished.") && Instant::now() < until {
        std::thread::sleep(Duration::from_millis(5));
        harness.step();
    }
    assert_eq!(harness.state().notice(), Some("Import finished."));
    assert!(!shows(&harness, BODY));
    assert_eq!(PersonCards::new(&store).persons()?.len(), 2);
    assert_eq!(files_of(&store, &note.id)?, ["people.vcf"]);
    Ok(())
}

#[test]
fn a_contact_file_without_a_contact_is_announced() -> TestResult {
    let store = store()?;
    with_contacts(&store, b"no card")?;
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    open_menu_of(&mut harness, "people.vcf", true)?;
    pick(&mut harness, "Import…");
    assert_eq!(harness.state().notice(), Some("The file holds no contact."));
    assert!(PersonCards::new(&store).persons()?.is_empty());
    Ok(())
}

/// Two events to come, the first in a named zone, and one over.
const EVENTS: &[u8] = b"BEGIN:VCALENDAR\r\nVERSION:2.0\r\n\
BEGIN:VEVENT\r\nUID:a\r\nSUMMARY:Dentist\r\n\
DTSTART;TZID=Europe/Berlin:20261120T150000\r\nEND:VEVENT\r\n\
BEGIN:VEVENT\r\nUID:b\r\nSUMMARY:Choir\r\n\
DTSTART:20261118T190000\r\nRRULE:FREQ=WEEKLY\r\nEND:VEVENT\r\n\
BEGIN:VEVENT\r\nUID:c\r\nSUMMARY:Garden party\r\n\
DTSTART:20260801T150000\r\nEND:VEVENT\r\n\
END:VCALENDAR\r\n";

/// The Note "Invitation" with the calendar file "invite.ics" holding
/// `bytes`.
fn with_events(store: &Store, bytes: &[u8]) -> Result<Note, Box<dyn std::error::Error>> {
    let file = NewFile {
        name: "invite.ics",
        media_type: "text/calendar",
        bytes,
        pages: None,
    };
    Ok(Notes::new(store).capture_with_files("Invitation", None, None, &[], &[], &[file])?)
}

/// Picks Import… in the menu of "invite.ics".
fn ask_import_events(harness: &mut Harness<'_, App>) -> TestResult {
    open_menu_of(harness, "invite.ics", true)?;
    pick(harness, "Import…");
    harness.run_steps(8);
    Ok(())
}

#[test]
fn only_a_calendar_files_menu_offers_its_import() -> TestResult {
    let store = store()?;
    with_milk(&store, "Shopping")?;
    with_events(&store, EVENTS)?;
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    open_file_menu(&mut harness, true)?;
    assert!(!shows(&harness, "Import…"));
    pick(&mut harness, "Open");
    open_menu_of(&mut harness, "invite.ics", true)?;
    assert!(shows(&harness, "Import…"));
    Ok(())
}

#[test]
fn a_calendar_files_events_show_before_they_become_reminders() -> TestResult {
    let store = store()?;
    let note = with_events(&store, EVENTS)?;
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    ask_import_events(&mut harness)?;
    for line in [
        "Each becomes a Reminder.",
        "Dentist",
        "Once, Fri, 11/20/2026 · 15:00",
        "Time as written for Europe/Berlin, not converted",
        "Choir",
        "Not imported",
        "Garden party",
        "Is already over",
    ] {
        assert!(shows(&harness, line), "{line}");
    }
    // Cancel makes nothing.
    answer(&mut harness, "Cancel")?;
    assert!(!shows(&harness, "Each becomes a Reminder."));
    assert_eq!(notes(&store)?.len(), 1);

    ask_import_events(&mut harness)?;
    answer(&mut harness, "Import")?;
    assert_eq!(harness.state().notice(), Some("2 Reminders made."));
    assert!(!shows(&harness, "Each becomes a Reminder."));
    let made: Vec<Note> = notes(&store)?
        .into_iter()
        .filter(|n| n.id != note.id)
        .collect();
    let mut titles: Vec<&str> = made.iter().map(|n| n.text.as_str()).collect();
    titles.sort_unstable();
    assert_eq!(titles, ["Choir", "Dentist"]);
    for made in &made {
        assert_eq!(Routines::new(&store).of_note(&made.id)?.len(), 1);
    }
    assert_eq!(files_of(&store, &note.id)?, ["invite.ics"]);

    // Once more: all are here, and there is nothing to import.
    ask_import_events(&mut harness)?;
    assert!(shows(
        &harness,
        "The file holds no event that can be imported."
    ));
    assert!(shows(&harness, "Is already here"));
    let import = harness.query_all_by_role_and_label(Role::Button, "Import");
    assert_eq!(import.count(), 0);
    answer(&mut harness, "Cancel")?;
    assert_eq!(notes(&store)?.len(), 3);
    Ok(())
}

#[test]
fn a_file_that_is_no_calendar_is_announced() -> TestResult {
    let store = store()?;
    with_events(&store, b"no calendar")?;
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);
    ask_import_events(&mut harness)?;
    assert_eq!(
        harness.state().notice(),
        Some("The file is not a calendar file Old Brain Fix can read.")
    );
    assert!(!shows(&harness, "Not imported"));
    assert_eq!(notes(&store)?.len(), 1);
    Ok(())
}

/// A Mail with a PDF and an invitation, whose part names no file, as mail
/// clients send one.
const INVITATION_MAIL: &str = "From: Ben Example <ben@example.org>\r\n\
To: ann@example.org\r\n\
Subject: House meeting\r\n\
Date: Thu, 12 Nov 2026 09:30:00 +0100\r\n\
Message-ID: <meeting@example.org>\r\n\
MIME-Version: 1.0\r\n\
Content-Type: multipart/mixed; boundary=\"outer\"\r\n\
\r\n\
--outer\r\n\
Content-Type: multipart/alternative; boundary=\"inner\"\r\n\
\r\n\
--inner\r\n\
Content-Type: text/plain; charset=utf-8\r\n\
\r\n\
See you there.\r\n\
--inner\r\n\
Content-Type: text/calendar; charset=utf-8; method=REQUEST\r\n\
\r\n\
BEGIN:VCALENDAR\r\n\
VERSION:2.0\r\n\
METHOD:REQUEST\r\n\
BEGIN:VEVENT\r\n\
UID:meeting@example.org\r\n\
SUMMARY:Meeting of the house\r\n\
DTSTART:20261120T190000\r\n\
END:VEVENT\r\n\
END:VCALENDAR\r\n\
--inner--\r\n\
--outer\r\n\
Content-Type: application/pdf; name=\"Agenda.pdf\"\r\n\
Content-Disposition: attachment; filename=\"Agenda.pdf\"\r\n\
Content-Transfer-Encoding: base64\r\n\
\r\n\
JVBERi0xLjQK\r\n\
--outer--\r\n";

#[test]
fn the_files_of_a_mail_have_every_entry_of_the_menu() -> TestResult {
    let store = store()?;
    let plumber = Notes::new(&store).capture("Plumber", None, None)?;
    let mail = Mail::new(&store);
    mail.set_up("imap.example.org", 993, "ann", Some("secret"))?;
    let id = mail
        .take(INVITATION_MAIL.as_bytes())?
        .note_id
        .ok_or("the Mail's Note")?;
    let mut held = files_of(&store, &id)?;
    held.sort_unstable();
    // The invitation has no name.
    assert_eq!(held, ["", "Agenda.pdf"]);
    let opened = Opened::default();
    let mut harness = window(store.clone(), Vec::new(), &opened);

    // The nameless one goes by the word for an Attachment, and is saved
    // with a calendar file's ending.
    open_menu_of(&mut harness, "Attachment", true)?;
    for entry in LEAVING {
        assert!(shows(&harness, entry), "{entry}");
    }
    pick(&mut harness, "Import…");
    harness.run_steps(8);
    assert!(shows(&harness, "Each becomes a Reminder."));
    assert!(shows(&harness, "Meeting of the house"));
    answer(&mut harness, "Cancel")?;
    let proposed = save_to(&mut harness, None);
    open_menu_of(&mut harness, "Attachment", true)?;
    pick(&mut harness, "Save as…");
    assert_eq!(*proposed.borrow(), ["Attachment.ics"]);

    open_menu_of(&mut harness, "Agenda.pdf", true)?;
    assert!(!shows(&harness, "Import…"));
    pick(&mut harness, "Move to another Note…");
    harness.run_steps(8);
    click_last(&mut harness, "Plumber")?;
    assert_eq!(files_of(&store, &plumber.id)?, ["Agenda.pdf"]);
    assert_eq!(files_of(&store, &id)?, [""]);

    open_menu_of(&mut harness, "Attachment", true)?;
    pick(&mut harness, "Make a Note of it");
    assert!(files_of(&store, &id)?.is_empty());
    let made = notes(&store)?
        .into_iter()
        .find(|n| n.id != id && n.id != plumber.id)
        .ok_or("the Note made")?;
    assert_eq!(files_of(&store, &made.id)?, [""]);
    // Beside the Mail's Note, in the Area Mail.
    let from = Notes::new(&store).by_id(&id)?.ok_or("the Mail's Note")?;
    assert!(from.place.is_some());
    assert_eq!(made.place, from.place);
    Ok(())
}
