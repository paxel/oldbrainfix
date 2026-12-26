//! A Note handed to another app from the window (#129): the card's ⋮
//! and the editor offer "Send to a person", "Copy text" and "Save as
//! Markdown…". Copying puts the Note's text and its Sections on the
//! clipboard, a Checklist's or Shopping List's Lines after its text as a
//! task list (#323) that pastes back as boxes, with HTML beside formatted text, or plain text through the
//! window's clipboard when the system's cannot be reached; saving writes
//! the Markdown file, plain text escaped, with its photos and recordings
//! in a folder of its own beside it, under the phone's names, and its
//! Attachments under their own (obf-1402). Copied and saved say nothing; a Note without words
//! to copy is announced.

// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

mod rail;
use oldbrainfix_gui::app::open_note_groups;
use std::cell::RefCell;
use std::path::PathBuf;
use std::rc::Rc;
use std::sync::Arc;

use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::text_format;
use oldbrainfix_core::{Checklists, NewFile, Notes, OwnProfile, ShoppingLists, SigningKey, Store};
use oldbrainfix_gui::media::{self, Clipboard};
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// What went to the fake clipboard: each text with its HTML.
type Copied = Rc<RefCell<Vec<(String, Option<String>)>>>;

struct FakeClipboard(Copied);

impl Clipboard for FakeClipboard {
    fn photo(&mut self) -> Option<Vec<u8>> {
        None
    }

    fn put_text(&mut self, text: &str, html: Option<&str>) -> bool {
        self.0
            .borrow_mut()
            .push((text.to_string(), html.map(str::to_string)));
        true
    }

    /// The text put on it last.
    fn text(&mut self) -> Option<String> {
        self.0.borrow().last().map(|(text, _)| text.clone())
    }
}

fn store() -> Result<Arc<Store>, Box<dyn std::error::Error>> {
    let store = Store::in_memory(Box::new(chrono::Utc::now), || {
        Ok(SigningKey::from_seed([4; 32]))
    })?;
    open_note_groups(&store)?;
    store.set_local_setting("author", "Desk")?;
    OwnProfile::new(&store).apply_defaults("Desk", None)?;
    Ok(Arc::new(store))
}

/// A picture as a PNG file.
fn png() -> Result<Vec<u8>, Box<dyn std::error::Error>> {
    let image = image::RgbImage::from_pixel(8, 6, image::Rgb([20, 120, 200]));
    let mut out = std::io::Cursor::new(Vec::new());
    image::DynamicImage::ImageRgb8(image).write_to(&mut out, image::ImageFormat::Png)?;
    Ok(out.into_inner())
}

fn window(app: App) -> Harness<'static, App> {
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 1200.0))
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

/// Clicks the last of the widgets labelled `label`.
fn click(harness: &mut Harness<'_, App>, label: &str) -> TestResult {
    rail::reveal(harness, label);
    harness
        .query_all_by_label(label)
        .last()
        .ok_or(format!("{label:?}"))?
        .click_accesskit();
    harness.run();
    Ok(())
}

/// Opens Share ▸ of the card's menu open (obf-1014).
fn share_menu(harness: &mut Harness<'_, App>) -> TestResult {
    harness
        .query_all_by_label("Share")
        .last()
        .ok_or("Share")?
        .click();
    harness.run();
    Ok(())
}

/// Opens the ⋮ of the card `line` and picks `entry` under Share ▸.
fn pick(harness: &mut Harness<'_, App>, line: &str, entry: &str) -> TestResult {
    click(harness, &format!("More: {line}"))?;
    share_menu(harness)?;
    click(harness, entry)
}

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label_contains(label).next().is_some()
}

#[test]
fn the_editor_copies_formatted_text_with_html_beside_it_and_says_nothing() -> TestResult {
    let store = store()?;
    let notes = Notes::new(&store);
    let note = notes.capture_as("**Milk** now", text_format::MARKDOWN, None, None)?;
    notes.amend_as(&note.id, "2*3", text_format::PLAIN)?;
    let copied = Copied::default();
    let mut app = App::new(store, "en");
    app.set_clipboard(Box::new(FakeClipboard(copied.clone())));
    app.select(Selection::All);
    app.select_note(&note.id);
    let mut harness = window(app);
    click(&mut harness, "Copy text")?;
    let copied = copied.borrow();
    let [(text, html)] = copied.as_slice() else {
        return Err(format!("{copied:?}").into());
    };
    assert!(text.starts_with("**Milk** now\n\n"), "{text}");
    assert!(text.ends_with("\n2*3"), "{text}");
    let html = html.as_deref().ok_or("no html")?;
    assert!(
        html.starts_with("<p><strong>Milk</strong> now</p>\n<p>"),
        "{html}"
    );
    assert!(html.ends_with("<br>2*3</p>\n"), "{html}");
    assert_eq!(harness.state().notice(), None);
    Ok(())
}

#[test]
fn the_editor_copies_boxes_as_task_list_items() -> TestResult {
    let store = store()?;
    let notes = Notes::new(&store);
    let note = notes.capture_as("- [ ] milk\n- [x] bread", text_format::MARKDOWN, None, None)?;
    let copied = Copied::default();
    let mut app = App::new(store, "en");
    app.set_clipboard(Box::new(FakeClipboard(copied.clone())));
    app.select(Selection::All);
    app.select_note(&note.id);
    let mut harness = window(app);
    click(&mut harness, "Copy text")?;
    let copied = copied.borrow();
    let [(text, html)] = copied.as_slice() else {
        return Err(format!("{copied:?}").into());
    };
    assert_eq!(text, "- [ ] milk\n- [x] bread");
    assert_eq!(
        html.as_deref(),
        Some("<ul><li>☐ milk</li><li>✅ bread</li></ul>\n")
    );
    Ok(())
}

#[test]
fn without_the_systems_clipboard_the_card_copies_plain_text_through_the_window() -> TestResult {
    let store = store()?;
    Notes::new(&store).capture("Milk\nEggs", None, None)?;
    let mut app = App::new(store, "en");
    app.select(Selection::All);
    let mut harness = window(app);
    click(&mut harness, "More: Milk")?;
    share_menu(&mut harness)?;
    harness
        .query_all_by_label("Copy text")
        .last()
        .ok_or("Copy text")?
        .click_accesskit();
    let mut copied = None;
    for _ in 0..4 {
        harness.step();
        for command in &harness.output().platform_output.commands {
            if let egui::OutputCommand::CopyText(text) = command {
                copied = Some(text.clone());
            }
        }
    }
    harness.run();
    assert_eq!(copied.as_deref(), Some("Milk\nEggs"));
    assert_eq!(harness.state().notice(), None);
    Ok(())
}

#[test]
fn a_note_without_words_is_not_copied_and_says_why() -> TestResult {
    let store = store()?;
    Notes::new(&store).capture_with("", None, None, &[png()?], &[])?;
    let copied = Copied::default();
    let mut app = App::new(store, "en");
    app.set_clipboard(Box::new(FakeClipboard(copied.clone())));
    app.select(Selection::All);
    let mut harness = window(app);
    harness
        .query_all_by_label_contains("More: ")
        .last()
        .ok_or("no ⋮")?
        .click_accesskit();
    harness.run();
    share_menu(&mut harness)?;
    click(&mut harness, "Copy text")?;
    assert!(copied.borrow().is_empty());
    assert_eq!(harness.state().notice(), Some("The Note was not shared."));
    Ok(())
}

#[test]
fn the_card_saves_markdown_with_its_photos_and_recordings_in_a_folder_of_its_own() -> TestResult {
    let store = store()?;
    let photo = png()?;
    let voice = media::wav(&[0.0; 160]);
    let notes = Notes::new(&store);
    let note = notes.capture_with(
        "Milk *2*, eggs",
        None,
        None,
        std::slice::from_ref(&photo),
        std::slice::from_ref(&voice),
    )?;
    let other = image::RgbImage::from_pixel(4, 4, image::Rgb([200, 20, 20]));
    let mut bread_photo = std::io::Cursor::new(Vec::new());
    image::DynamicImage::ImageRgb8(other).write_to(&mut bread_photo, image::ImageFormat::Png)?;
    let bread_photo = bread_photo.into_inner();
    let bread = notes.capture_with("Bread", None, None, std::slice::from_ref(&bread_photo), &[])?;
    let dir = tempfile::tempdir()?;
    let targets = Rc::new(RefCell::new(vec![
        dir.path().join("Bakery"),
        dir.path().join("Shopping"),
    ]));
    let asked: Rc<RefCell<Vec<String>>> = Rc::default();
    let mut app = App::new(store, "en");
    {
        let asked = asked.clone();
        let targets = targets.clone();
        app.set_markdown_saver(Box::new(move |_, name| {
            asked.borrow_mut().push(name.to_string());
            targets.borrow_mut().pop()
        }));
    }
    app.select(Selection::All);
    let mut harness = window(app);
    pick(&mut harness, "Milk *2*, eggs", "Save as Markdown…")?;
    pick(&mut harness, "Bread", "Save as Markdown…")?;
    assert_eq!(asked.borrow().as_slice(), ["Milk 2 eggs.md", "Bread.md"]);
    // Each Note's files in the folder named as its file, beside it.
    let photo_name = format!("photo-{}.png", &note.photos[0][..12]);
    let voice_name = format!("recording-{}.wav", &note.recordings[0][..12]);
    let shopping = dir.path().join("Shopping");
    assert_eq!(std::fs::read(shopping.join(&photo_name))?, photo);
    assert_eq!(std::fs::read(shopping.join(&voice_name))?, voice);
    let written = std::fs::read_to_string(dir.path().join("Shopping.md"))?;
    // The plain text is escaped, so it reads as written.
    assert_eq!(
        written,
        format!(
            "Milk \\*2\\*, eggs\n\n![{photo_name}](Shopping/{photo_name})\n\n[{voice_name}](Shopping/{voice_name})\n"
        )
    );
    let bread_name = format!("photo-{}.png", &bread.photos[0][..12]);
    let bakery: Vec<_> = std::fs::read_dir(dir.path().join("Bakery"))?
        .map(|e| e.map(|e| e.file_name().to_string_lossy().into_owned()))
        .collect::<std::io::Result<_>>()?;
    assert_eq!(bakery, vec![bread_name.clone()]);
    let written = std::fs::read_to_string(dir.path().join("Bakery.md"))?;
    assert_eq!(
        written,
        format!("Bread\n\n![{bread_name}](Bakery/{bread_name})\n")
    );
    assert_eq!(harness.state().notice(), None);
    Ok(())
}

/// A file to attach, named `name`, holding `bytes`.
fn file<'b>(name: &'b str, bytes: &'b [u8]) -> NewFile<'b> {
    NewFile {
        name,
        media_type: "",
        bytes,
        pages: None,
    }
}

/// Saves the only card's Note as "Flat.md" in `dir`; what the file holds,
/// `None` when none was written, and what was announced.
fn save_flat(
    store: Arc<Store>,
    dir: &std::path::Path,
) -> Result<(Option<String>, Option<String>), Box<dyn std::error::Error>> {
    let path = dir.join("Flat.md");
    let mut app = App::new(store, "en");
    let to = path.clone();
    app.set_markdown_saver(Box::new(move |_, _| Some(to.clone())));
    app.select(Selection::All);
    let mut harness = window(app);
    harness
        .query_all_by_label_contains("More: ")
        .last()
        .ok_or("no ⋮")?
        .click_accesskit();
    harness.run();
    share_menu(&mut harness)?;
    click(&mut harness, "Save as Markdown…")?;
    let notice = harness.state().notice().map(str::to_string);
    Ok((std::fs::read_to_string(path).ok(), notice))
}

/// The names of the files in `folder`, sorted.
fn names_in(folder: &std::path::Path) -> Result<Vec<String>, Box<dyn std::error::Error>> {
    let mut names = std::fs::read_dir(folder)?
        .map(|e| e.map(|e| e.file_name().to_string_lossy().into_owned()))
        .collect::<std::io::Result<Vec<_>>>()?;
    names.sort();
    Ok(names)
}

#[test]
fn a_notes_files_are_saved_beside_the_markdown_under_their_names() -> TestResult {
    let store = store()?;
    let photo = png()?;
    let files = [file("Lease 2026.pdf", b"lease"), file("keys.txt", b"keys")];
    let note = Notes::new(&store).capture_with_files(
        "Flat",
        None,
        None,
        std::slice::from_ref(&photo),
        &[],
        &files,
    )?;
    let dir = tempfile::tempdir()?;
    let (written, notice) = save_flat(store, dir.path())?;
    let folder = dir.path().join("Flat");
    assert_eq!(std::fs::read(folder.join("Lease 2026.pdf"))?, b"lease");
    assert_eq!(std::fs::read(folder.join("keys.txt"))?, b"keys");
    let photo_name = format!("photo-{}.png", &note.photos[0][..12]);
    let written = written.ok_or("no Markdown")?;
    // After the photos and recordings, in their form.
    let start = format!("Flat\n\n![{photo_name}](Flat/{photo_name})\n\n[");
    assert!(written.starts_with(&start), "{written}");
    assert!(
        written.contains("\n\n[Lease 2026.pdf](Flat/Lease%202026.pdf)\n"),
        "{written}"
    );
    assert!(
        written.contains("\n\n[keys.txt](Flat/keys.txt)\n"),
        "{written}"
    );
    assert_eq!(notice, None);
    Ok(())
}

#[test]
fn files_of_one_name_do_not_overwrite_each_other_nor_one_there_before() -> TestResult {
    let store = store()?;
    let files = [file("scan.pdf", b"one"), file("Scan.PDF", b"two")];
    let note = Notes::new(&store).capture_with_files("Flat", None, None, &[], &[], &files)?;
    let attached = &note.attachments;
    assert_eq!(attached.len(), 2);
    let dir = tempfile::tempdir()?;
    save_flat(store.clone(), dir.path())?;
    let folder = dir.path().join("Flat");
    let bytes_of = |name: &str| -> &[u8] { if name == "scan.pdf" { b"one" } else { b"two" } };
    let (first, second) = (&attached[0], &attached[1]);
    let second_name = format!("{}-{}", &second.hash[..12], second.name);
    assert_eq!(
        std::fs::read(folder.join(&first.name))?,
        bytes_of(&first.name)
    );
    assert_eq!(
        std::fs::read(folder.join(&second_name))?,
        bytes_of(&second.name)
    );
    // Saved again, they are the same two files.
    save_flat(store.clone(), dir.path())?;
    assert_eq!(names_in(&folder)?.len(), 2);
    // Another file of that name lying in the folder stays as it is.
    std::fs::write(folder.join(&first.name), b"the user's own")?;
    save_flat(store, dir.path())?;
    assert_eq!(std::fs::read(folder.join(&first.name))?, b"the user's own");
    let first_name = format!("{}-{}", &first.hash[..12], first.name);
    assert_eq!(
        std::fs::read(folder.join(first_name))?,
        bytes_of(&first.name)
    );
    Ok(())
}

#[test]
fn a_note_of_one_file_alone_is_saved() -> TestResult {
    let store = store()?;
    let lease = [file("Lease.pdf", b"lease")];
    Notes::new(&store).capture_with_files("", None, None, &[], &[], &lease)?;
    let dir = tempfile::tempdir()?;
    let (written, notice) = save_flat(store, dir.path())?;
    assert_eq!(written.as_deref(), Some("[Lease.pdf](Flat/Lease.pdf)\n"));
    assert_eq!(std::fs::read(dir.path().join("Flat/Lease.pdf"))?, b"lease");
    assert_eq!(notice, None);
    Ok(())
}

#[test]
fn a_file_not_here_yet_stays_behind_and_the_rest_is_saved() -> TestResult {
    let store = store()?;
    let files = [file("Lease.pdf", b"lease"), file("keys.txt", b"keys")];
    let note = Notes::new(&store).capture_with_files("Flat", None, None, &[], &[], &files)?;
    let lease = note
        .attachments
        .iter()
        .find(|a| a.name == "Lease.pdf")
        .ok_or("the lease")?;
    store.drop_blob("file", &lease.hash)?;
    let dir = tempfile::tempdir()?;
    let (written, notice) = save_flat(store, dir.path())?;
    assert_eq!(
        written.as_deref(),
        Some("Flat\n\n[keys.txt](Flat/keys.txt)\n")
    );
    assert_eq!(names_in(&dir.path().join("Flat"))?, ["keys.txt"]);
    assert_eq!(notice, None);
    Ok(())
}

#[test]
fn a_note_of_a_file_not_here_yet_is_announced_before_the_dialog() -> TestResult {
    let store = store()?;
    let lease = [file("Lease.pdf", b"lease")];
    let note = Notes::new(&store).capture_with_files("", None, None, &[], &[], &lease)?;
    store.drop_blob("file", &note.attachments[0].hash)?;
    let dir = tempfile::tempdir()?;
    let (written, notice) = save_flat(store, dir.path())?;
    assert_eq!(written, None);
    assert_eq!(notice.as_deref(), Some("The Note was not shared."));
    Ok(())
}

#[test]
fn backing_out_of_the_save_dialog_writes_nothing() -> TestResult {
    let store = store()?;
    Notes::new(&store).capture("Milk", None, None)?;
    let mut app = App::new(store, "en");
    app.set_markdown_saver(Box::new(|_, _| None::<PathBuf>));
    app.select(Selection::All);
    let mut harness = window(app);
    pick(&mut harness, "Milk", "Save as Markdown…")?;
    assert_eq!(harness.state().notice(), None);
    Ok(())
}

#[test]
fn the_card_still_sends_to_a_person() -> TestResult {
    let store = store()?;
    Notes::new(&store).capture("Milk", None, None)?;
    let mut app = App::new(store, "en");
    app.select(Selection::All);
    let mut harness = window(app);
    pick(&mut harness, "Milk", "Send to a person")?;
    let title = harness.state().t().send_title().to_string();
    assert!(shows(&harness, &title));
    Ok(())
}

/// Opens the ⋮ of the only card and picks "Copy text".
fn copy_from_the_card(harness: &mut Harness<'_, App>) -> TestResult {
    harness
        .query_all_by_label_contains("More: ")
        .last()
        .ok_or("no ⋮")?
        .click_accesskit();
    harness.run();
    share_menu(harness)?;
    click(harness, "Copy text")
}

#[test]
fn the_card_copies_a_checklist_as_a_task_list_with_html_beside_it() -> TestResult {
    let store = store()?;
    let note = Notes::new(&store).capture("Trip\nTent\n ✓ Pegs\n Poles\n✓ Map", None, None)?;
    Checklists::new(&store).make(&note.id)?;
    let copied = Copied::default();
    let mut app = App::new(store, "en");
    app.set_clipboard(Box::new(FakeClipboard(copied.clone())));
    app.select(Selection::All);
    let mut harness = window(app);
    copy_from_the_card(&mut harness)?;
    let copied = copied.borrow();
    let [(text, html)] = copied.as_slice() else {
        return Err(format!("{copied:?}").into());
    };
    assert_eq!(
        text,
        "Trip\n\n- [ ] Tent\n  - [x] Pegs\n  - [ ] Poles\n- [x] Map"
    );
    assert_eq!(
        html.as_deref(),
        Some(
            "<p>Trip</p>\n<ul><li>☐ Tent<ul><li>✅ Pegs</li><li>☐ Poles</li></ul></li><li>✅ Map</li></ul>\n"
        )
    );
    assert_eq!(harness.state().notice(), None);
    Ok(())
}

#[test]
fn the_editor_copies_a_shopping_list_its_struck_lines_checked_at_the_end() -> TestResult {
    let store = store()?;
    let note = Notes::new(&store).capture("Shop\nEggs\nMilk", None, None)?;
    let lists = ShoppingLists::new(&store);
    lists.make(&note.id)?;
    let wall = |at: chrono::DateTime<chrono::Utc>| at.naive_utc();
    let eggs = lists
        .by_note(&note.id, &wall)?
        .ok_or("a Shopping List")?
        .lines
        .into_iter()
        .find(|l| l.text == "Eggs")
        .ok_or("Eggs")?
        .id;
    // A week, as a new Line checked is gone (obf-1356).
    lists.set_reappear(
        &eggs,
        oldbrainfix_core::Reappear::After(1, oldbrainfix_core::ReappearUnit::Week),
    )?;
    lists.check(&eggs, &wall)?;
    let copied = Copied::default();
    let mut app = App::new(store, "en");
    app.set_clipboard(Box::new(FakeClipboard(copied.clone())));
    app.select(Selection::All);
    app.select_note(&note.id);
    let mut harness = window(app);
    click(&mut harness, "Copy text")?;
    let copied = copied.borrow();
    let [(text, _)] = copied.as_slice() else {
        return Err(format!("{copied:?}").into());
    };
    assert_eq!(text, "Shop\n\n- [ ] Milk\n- [x] Eggs");
    Ok(())
}

#[test]
fn a_copied_checklist_pasted_into_a_new_note_gives_the_same_boxes() -> TestResult {
    let store = store()?;
    let notes = Notes::new(&store);
    let list = notes.capture("Trip\nTent\n ✓ Pegs\n Poles\n✓ Map", None, None)?;
    Checklists::new(&store).make(&list.id)?;
    let copied = Copied::default();
    let mut app = App::new(store.clone(), "en");
    app.set_clipboard(Box::new(FakeClipboard(copied.clone())));
    app.select(Selection::All);
    let mut harness = window(app);
    copy_from_the_card(&mut harness)?;
    // File ▸ New Note, Ctrl+V in its empty field and Save.
    harness.state_mut().new_note();
    harness.run();
    harness.event(egui::Event::Key {
        key: egui::Key::V,
        physical_key: None,
        pressed: false,
        repeat: false,
        modifiers: egui::Modifiers::COMMAND,
    });
    harness.run();
    harness.key_press_modifiers(egui::Modifiers::COMMAND, egui::Key::Enter);
    harness.run();
    let pasted = notes
        .all()?
        .into_iter()
        .find(|n| n.id != list.id)
        .ok_or("the pasted Note")?;
    assert_eq!(pasted.text_format, text_format::MARKDOWN);
    assert_eq!(
        pasted.shown_text(),
        "Trip\n\n- ☐ Tent\n  - ✅ Pegs\n  - ☐ Poles\n- ✅ Map"
    );
    assert_eq!(pasted.boxes.len(), 4);
    Ok(())
}
