//! Voice recordings, photos, Transcripts, Photo Texts and the search over
//! them in the window, recorded in the Note dialog (#352), driven headless by
//! egui_kittest with a fake microphone, speakers, clipboard and engines.
//! The real microphone, speakers, clipboard and Whisper are device-only.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing
)]

use std::cell::RefCell;
use std::path::PathBuf;
use std::rc::Rc;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::time::{Duration as StdDuration, Instant};

use egui::Key;
use egui::accesskit::{Role, Toggled};
use egui_kittest::Harness;
use egui_kittest::kittest::{NodeT, Queryable};
use oldbrainfix_core::{DeviceSettings, Notes, SigningKey, Store, WireEntry, parse_time};
use oldbrainfix_gui::enrich::{Engine, Enricher, Kind};
use oldbrainfix_gui::media::{self, Clipboard, Player, Recorder};
use oldbrainfix_gui::speech::{Download, SpeechModel, Status};
use oldbrainfix_gui::{App, Page, Selection};
use oldbrainfix_whisper::model::{ModelDir, Outcome as ModelOutcome, WhisperModel, copy_hashing};

type TestResult = Result<(), Box<dyn std::error::Error>>;

fn empty_store() -> Result<Arc<Store>, Box<dyn std::error::Error>> {
    let now = parse_time("2026-10-26T09:00:00.000Z")?;
    let store = Store::in_memory(Box::new(move || now), || Ok(SigningKey::from_seed([9; 32])))?;
    Ok(Arc::new(store))
}

/// The fixtures' `media` scenario with its photos and recordings, as
/// the Dart core wrote them.
fn media_store() -> Result<Arc<Store>, Box<dyn std::error::Error>> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../fixtures/media");
    let expected: serde_json::Value =
        serde_json::from_str(&std::fs::read_to_string(dir.join("expected.json"))?)?;
    let now = parse_time(expected["now"].as_str().ok_or("expected.json names now")?)?;
    let store = Store::in_memory(Box::new(move || now), || Ok(SigningKey::from_seed([9; 32])))?;
    for line in std::fs::read_to_string(dir.join("log.jsonl"))?.lines() {
        let entry: WireEntry = serde_json::from_str(line)?;
        store.insert(&entry)?;
    }
    for entry in std::fs::read_dir(dir.join("photos"))? {
        store.put_photo(&std::fs::read(entry?.path())?)?;
    }
    for entry in std::fs::read_dir(dir.join("audio"))? {
        store.put_audio(&std::fs::read(entry?.path())?)?;
    }
    Ok(Arc::new(store))
}

/// What the fake devices were asked.
#[derive(Default)]
struct Devices {
    /// Whether the microphone may start.
    mic: bool,
    recording: bool,
    starts: u32,
    played: Vec<Vec<u8>>,
    playing: bool,
    stopped: u32,
    /// Every playback speed the speakers were given.
    speeds: Vec<f64>,
    /// The clipboard's photo, if any.
    clipboard: Option<Vec<u8>>,
    /// The level the microphone tells while it records (obf-1053).
    level: Option<f32>,
    /// How often the level was asked.
    asked: u32,
}

type Shared = Rc<RefCell<Devices>>;

struct FakeMic(Shared);

/// What the fake microphone hears: a tenth of a second of silence.
fn heard() -> Vec<u8> {
    media::wav(&[0.0; 1600])
}

impl Recorder for FakeMic {
    fn start(&mut self) -> bool {
        let mut d = self.0.borrow_mut();
        d.starts += 1;
        d.recording = d.mic;
        d.mic
    }

    fn stop(&mut self) -> Option<Vec<u8>> {
        let mut d = self.0.borrow_mut();
        std::mem::take(&mut d.recording).then(heard)
    }

    fn recording(&self) -> bool {
        self.0.borrow().recording
    }

    fn elapsed(&self) -> StdDuration {
        StdDuration::from_secs(75)
    }

    fn level(&mut self) -> Option<f32> {
        let mut d = self.0.borrow_mut();
        d.asked += 1;
        d.level.filter(|_| d.recording)
    }
}

struct FakeSpeakers(Shared);

impl Player for FakeSpeakers {
    fn play(&mut self, bytes: Vec<u8>) -> bool {
        let mut d = self.0.borrow_mut();
        d.played.push(bytes);
        d.playing = true;
        true
    }

    fn stop(&mut self) {
        let mut d = self.0.borrow_mut();
        d.stopped += 1;
        d.playing = false;
    }

    fn playing(&self) -> bool {
        self.0.borrow().playing
    }

    fn set_speed(&mut self, speed: f64) {
        self.0.borrow_mut().speeds.push(speed);
    }
}

struct FakeClipboard(Shared);

impl Clipboard for FakeClipboard {
    fn photo(&mut self) -> Option<Vec<u8>> {
        self.0.borrow().clipboard.clone()
    }
}

/// A picture as a PNG file.
fn png(width: u32, height: u32) -> Vec<u8> {
    let image = image::RgbaImage::from_pixel(width, height, image::Rgba([20, 120, 200, 255]));
    let mut out = std::io::Cursor::new(Vec::new());
    let written =
        image::DynamicImage::ImageRgba8(image).write_to(&mut out, image::ImageFormat::Png);
    assert!(written.is_ok());
    out.into_inner()
}

/// The window over `store`, with the fake devices.
fn window(store: Arc<Store>, devices: &Shared) -> Harness<'static, App> {
    window_in(store, devices, "en")
}

/// The window over `store` speaking `locale`, with the fake devices.
fn window_in(store: Arc<Store>, devices: &Shared, locale: &str) -> Harness<'static, App> {
    let mut app = App::new(store, locale);
    app.set_recorder(Box::new(FakeMic(devices.clone())));
    app.set_player(Box::new(FakeSpeakers(devices.clone())));
    app.set_clipboard(Box::new(FakeClipboard(devices.clone())));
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

/// The text field with the hint `hint`.
fn field<'a, S>(harness: &'a Harness<'_, S>, hint: &'a str) -> egui_kittest::Node<'a> {
    harness.get_by(|n| n.placeholder() == Some(hint))
}

/// Types `text` into the field with the hint `hint`.
fn type_into<S>(harness: &mut Harness<'_, S>, hint: &str, text: &str) {
    field(harness, hint).click();
    harness.run();
    harness.get_by(|n| n.is_focused()).type_text(text);
    harness.run();
}

fn shows<S>(harness: &Harness<'_, S>, label: &str) -> bool {
    harness.query_all_by_label(label).next().is_some()
}

/// The text a field of the editor holds, which has `words` in it.
fn field_with<S>(harness: &Harness<'_, S>, words: &str) -> Option<String> {
    let typed = |role| matches!(role, Role::TextInput | Role::MultilineTextInput);
    harness
        .query_all_by(|n| typed(n.role()) && n.value().is_some_and(|v| v.contains(words)))
        .find_map(|n| n.value())
}

/// Where `label` shows last: in the Note dialog, over the card in the
/// list that shows it too (#114, #146).
fn rightmost<S>(harness: &Harness<'_, S>, label: &str) -> egui::Rect {
    harness
        .query_all_by_label(label)
        .map(|n| n.rect())
        .next_back()
        .unwrap_or_else(|| panic!("no {label:?}"))
}

/// Opens the quick note's dialog, as File ▸ New Note does (#146).
fn quick(harness: &mut Harness<'_, App>) {
    harness.state_mut().new_note();
    harness.run();
}

/// The Note "Garage", made and opened in the Note dialog; its id.
fn open_garage(harness: &mut Harness<'_, App>) -> String {
    let id = Notes::new(harness.state().store())
        .capture("Garage", None, None)
        .unwrap()
        .id;
    harness.state_mut().select_note(&id);
    harness.run();
    id
}

#[test]
fn the_quick_note_offers_no_record_voice_and_no_paste() -> TestResult {
    let store = empty_store()?;
    let devices: Shared = Rc::default();
    devices.borrow_mut().mic = true;
    let mut harness = window(store, &devices);
    quick(&mut harness);
    // They are the Note dialog's (#352).
    assert!(!shows(&harness, "Voice"));
    assert!(
        harness
            .query_by_role_and_label(Role::Button, "Paste")
            .is_none()
    );
    Ok(())
}

#[test]
fn recording_in_the_note_dialog_starts_at_once_and_the_big_stop_button_adds_it() -> TestResult {
    let store = empty_store()?;
    let devices: Shared = Rc::default();
    devices.borrow_mut().mic = true;
    let mut harness = window(store.clone(), &devices);
    let garage = open_garage(&mut harness);
    harness.get_by_label("Voice").click();
    harness.run();
    assert!(harness.state().recording());
    assert!(shows(&harness, "Recording… 1:15"));
    harness.get_by_label("Stop").click();
    harness.run();
    assert!(!harness.state().recording());
    // Stopped, it is the open Note's, which stays open.
    let note = Notes::new(&store).by_id(&garage)?.ok_or("Garage")?;
    assert_eq!(note.recordings.len(), 1);
    assert_eq!(store.audio(&note.recordings[0]), Some(heard()));
    assert_eq!(Notes::new(&store).all()?.len(), 1);
    assert_eq!(harness.state().selected_note(), Some(garage.as_str()));
    // Its play button shows in the dialog.
    harness
        .get_all_by_label("Play the voice recording")
        .last()
        .ok_or("the dialog's play button")?
        .click();
    // While it plays, the window looks every quarter second.
    harness.run_steps(3);
    assert_eq!(devices.borrow().played, vec![heard()]);
    harness.get_by_label("Stop").click();
    harness.run();
    assert_eq!(devices.borrow().stopped, 2, "before playing, and asked");
    Ok(())
}

#[test]
fn leaving_the_note_dialog_while_recording_keeps_the_recording_on_its_note() -> TestResult {
    let store = empty_store()?;
    let devices: Shared = Rc::default();
    devices.borrow_mut().mic = true;
    let mut harness = window(store.clone(), &devices);
    let garage = open_garage(&mut harness);
    harness.get_by_label("Voice").click();
    harness.run();
    harness.key_press(Key::Escape);
    harness.run();
    assert!(!harness.state().recording());
    assert_eq!(harness.state().selected_note(), None);
    let note = Notes::new(&store).by_id(&garage)?.ok_or("Garage")?;
    assert_eq!(note.recordings.len(), 1);
    // The quick note opened and left meanwhile holds nothing of it.
    quick(&mut harness);
    harness.key_press(Key::Escape);
    harness.run();
    assert!(!harness.state().quick_note_open());
    let notes = Notes::new(&store).all()?;
    assert_eq!(notes.len(), 1);
    assert_eq!(notes[0].recordings.len(), 1);
    Ok(())
}

#[test]
fn closing_the_window_while_recording_keeps_the_recording() -> TestResult {
    let store = empty_store()?;
    let devices: Shared = Rc::default();
    devices.borrow_mut().mic = true;
    let mut harness = window(store.clone(), &devices);
    let garage = open_garage(&mut harness);
    harness.get_by_label("Voice").click();
    harness.run();
    harness.state_mut().flush();
    let notes = Notes::new(&store).all()?;
    assert_eq!(notes.len(), 1);
    assert_eq!(notes[0].id, garage);
    assert_eq!(notes[0].recordings.len(), 1);
    Ok(())
}

#[test]
fn without_a_microphone_the_top_says_so_and_nothing_is_kept() -> TestResult {
    let store = empty_store()?;
    let devices: Shared = Rc::default();
    let mut harness = window(store.clone(), &devices);
    let garage = open_garage(&mut harness);
    harness.get_by_label("Voice").click();
    harness.run();
    assert_eq!(devices.borrow().starts, 1);
    assert_eq!(
        harness.state().notice(),
        Some("Voice Notes need the microphone.")
    );
    let note = Notes::new(&store).by_id(&garage)?.ok_or("Garage")?;
    assert!(note.recordings.is_empty());
    // The click opens what to do, with Close and Report.
    harness
        .get_by_label("Voice Notes need the microphone.")
        .click();
    harness.run();
    assert_eq!(harness.state().notice(), None);
    assert!(shows(&harness, "Not done"));
    assert!(shows(&harness, "Report"));
    Ok(())
}

#[test]
fn pictures_dropped_onto_the_window_become_one_photo_note() -> TestResult {
    let store = empty_store()?;
    let devices: Shared = Rc::default();
    let mut harness = window(store.clone(), &devices);
    let dir = tempfile::tempdir()?;
    let path = dir.path().join("receipt.png");
    std::fs::write(&path, png(3000, 1000))?;
    // Dropped by their paths, as egui 0.37 hands every file over.
    let (small, text) = (dir.path().join("small.png"), dir.path().join("notes.txt"));
    std::fs::write(&small, png(10, 10))?;
    std::fs::write(&text, b"plain text")?;
    harness.input_mut().dropped_files = vec![
        std::sync::Arc::new(Dropped(path)) as egui::DroppedFileHandle,
        std::sync::Arc::new(Dropped(small)) as egui::DroppedFileHandle,
        // Not a picture: an Attachment of the same Note (#267).
        std::sync::Arc::new(Dropped(text)) as egui::DroppedFileHandle,
    ];
    harness.run();
    // Both pictures wait on the empty field until the capture is saved.
    assert!(Notes::new(&store).all()?.is_empty());
    assert_eq!(harness.query_all_by_label("Photo").count(), 2);
    field(&harness, "What's on your mind?").click();
    harness.run();
    harness.key_press_modifiers(egui::Modifiers::COMMAND, Key::Enter);
    harness.run();
    let notes = Notes::new(&store).all()?;
    assert_eq!(notes.len(), 1);
    assert_eq!(notes[0].photos.len(), 2);
    assert_eq!(notes[0].attachments.len(), 1);
    let kept = store.photo(&notes[0].photos[0]).ok_or("the photo")?;
    let size = image::load_from_memory(&kept).map(|i| (i.width(), i.height()))?;
    assert_eq!(size, (2048, 683));
    Ok(())
}

#[test]
fn the_editor_shows_photos_recordings_and_their_transcripts() -> TestResult {
    let store = media_store()?;
    let devices: Shared = Rc::default();
    let mut harness = window(store, &devices);
    // Shed: two Photos, an empty Transcript; Groceries: the Transcript
    // of its removed recording beside its text (obf-1207).
    harness
        .state_mut()
        .select_note("note:00000000000000000000000000000003");
    harness.run();
    assert!(shows(&harness, "No words heard."));
    harness
        .state_mut()
        .select_note("note:00000000000000000000000000000002");
    harness.run();
    assert!(shows(&harness, "Milk, eggs and bread"));
    assert_eq!(
        field_with(&harness, "Groceries").as_deref(),
        Some("Groceries")
    );
    // Dentist: a photo from another Device whose bytes are not here, and
    // the merged Notes' photo and recording in its Sections.
    harness
        .state_mut()
        .select_note("note:00000000000000000000000000000004");
    harness.run();
    assert!(shows(&harness, "Photo not on this device"));
    assert!(
        harness
            .query_all_by_label("Play the voice recording")
            .count()
            >= 1
    );
    Ok(())
}

#[test]
fn search_finds_transcripts_photo_texts_and_sections() -> TestResult {
    let store = media_store()?;
    let devices: Shared = Rc::default();
    let mut harness = window(store, &devices);
    type_into(&mut harness, "Search all Notes", "milk");
    assert_eq!(
        harness.state().shown_notes(),
        vec!["note:00000000000000000000000000000002"]
    );
    // The Photo Text of a Note merged into another, in its Section.
    harness.state_mut().set_query("MÜLLER");
    harness.run();
    assert_eq!(
        harness.state().shown_notes(),
        vec!["note:00000000000000000000000000000004"]
    );
    harness.get_by_label("Clear search").click();
    harness.run();
    assert_eq!(harness.state().shown_notes().len(), 10);
    // Another level starts with a search of its own.
    harness.state_mut().set_query("receipt");
    harness.state_mut().select(Selection::Unsorted);
    harness.state_mut().select(Selection::All);
    harness.run();
    assert_eq!(harness.state().shown_notes().len(), 10);
    Ok(())
}

/// Reads every recording or photo as "heard <length>", and fails on
/// what is longer than `fail_over` bytes.
struct FakeEngine {
    fail_over: usize,
}

impl Engine for FakeEngine {
    fn read(&mut self, bytes: Vec<u8>) -> Option<String> {
        (bytes.len() <= self.fail_over).then(|| format!(" heard {} ", bytes.len()))
    }
}

/// Waits until `done` holds, for at most ten seconds.
fn eventually(done: impl Fn() -> bool) -> bool {
    let until = Instant::now() + StdDuration::from_secs(10);
    while !done() {
        if Instant::now() > until {
            return false;
        }
        std::thread::sleep(StdDuration::from_millis(5));
    }
    true
}

#[test]
fn the_background_reads_what_waits_and_leaves_what_it_cannot() -> TestResult {
    let store = media_store()?;
    let changes = Arc::new(AtomicU64::new(0));
    let bumped = changes.clone();
    let photos = Enricher::spawn(
        store.clone(),
        Kind::PhotoTexts,
        Box::new(FakeEngine { fail_over: 1000 }),
        Box::new(move || {
            bumped.fetch_add(1, Ordering::SeqCst);
        }),
    );
    photos.kick();
    let notes = Notes::new(&store);
    // The photo from another Device is not here; it waits for its bytes.
    let left = || notes.unread_photos().map(|w| w.len()).unwrap_or(0);
    assert!(eventually(|| left() == 1), "{:?}", notes.unread_photos());
    let shed = notes
        .by_id("note:00000000000000000000000000000003")?
        .ok_or("shed")?;
    let read = shed.photo_texts.get(&shed.photos[1]).ok_or("read")?;
    assert!(read.starts_with("heard "), "trimmed: {read:?}");
    assert!(changes.load(Ordering::SeqCst) > 0);
    let transcripts = Enricher::spawn(
        store.clone(),
        Kind::Transcripts,
        Box::new(FakeEngine { fail_over: 0 }),
        Box::new(|| {}),
    );
    transcripts.kick();
    std::thread::sleep(StdDuration::from_millis(100));
    // None could be read: all still wait, none is lost.
    assert_eq!(notes.untranscribed()?.len(), 2);
    assert_eq!(transcripts.current(), None);
    Ok(())
}

#[test]
fn transcripts_wait_for_the_speech_model_and_the_settings_fetch_it() -> TestResult {
    let store = media_store()?;
    let tmp = tempfile::tempdir()?;
    let wrong: Download = Arc::new(|_, _, _, _| ModelOutcome::Mismatch);
    let dir = ModelDir::new(tmp.path().join("whisper"));
    let speech = SpeechModel::with_download(dir, wrong, Arc::new(|| {}));
    assert!(eventually(|| speech.status() == Status::Missing));
    let transcripts = Enricher::spawn(
        store.clone(),
        Kind::Transcripts,
        Box::new(FakeEngine { fail_over: 1000 }),
        Box::new(|| {}),
    );
    let mut app = App::new(store.clone(), "en");
    app.set_enrichers(Some(transcripts), None, Some(speech.clone()));
    // The system's dialog hands back the file of the user's own.
    let file = tmp.path().join("ggml-base.bin");
    std::fs::write(&file, b"not whisper")?;
    let picked = file.clone();
    app.set_model_picker(Box::new(move |title| {
        assert_eq!(title, "Use a file of my own");
        Some(picked.clone())
    }));
    app.open(Page::Settings);
    let mut harness = settings(app);
    harness.run();
    std::thread::sleep(StdDuration::from_millis(100));
    // The speech model's card lies below the AI cards, out of the
    // dialog's view: its buttons are clicked as a screen reader does.
    assert_eq!(Notes::new(&store).untranscribed()?.len(), 2, "no model yet");
    assert!(shows(&harness, "Speech model"));
    assert!(shows(&harness, "No speech model yet"));
    assert!(shows(
        &harness,
        "The speech models are the base and small models of Whisper by OpenAI, Copyright (c) 2022 OpenAI, under the MIT License."
    ));
    assert!(shows(
        &harness,
        "Better with English words in German speech, but slower, and it needs more memory."
    ));
    harness.get_by_label("Small, 488 MB").click_accesskit();
    harness.run();
    assert!(eventually(|| speech.outcome().is_some()));
    harness.run();
    assert!(shows(
        &harness,
        "That is not the expected speech model, so it was not kept."
    ));
    // A file of the user's own that is not the model is refused alike.
    harness
        .get_by_label("Use a file of my own")
        .click_accesskit();
    harness.run();
    assert!(eventually(|| speech.status() == Status::Missing));
    assert_eq!(Notes::new(&store).untranscribed()?.len(), 2);
    Ok(())
}

/// The Settings of `app`, tall enough for the speech model's card.
fn settings(app: App) -> Harness<'static, App> {
    Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 1600.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        )
}

/// The SHA-256 of `bytes`, as the model directory reads it.
fn sha(bytes: &[u8]) -> String {
    let hash = copy_hashing(bytes, std::io::sink(), &AtomicBool::new(false), |_| {});
    hash.ok().flatten().unwrap_or_default()
}

#[test]
fn choosing_a_model_downloads_it_and_keeps_only_that_one() -> TestResult {
    let store = media_store()?;
    let tmp = tempfile::tempdir()?;
    let whisper = tmp.path().join("whisper");
    // Stand-ins for the models: the bytes "base" and "small".
    let dir = ModelDir::pinned_to(&whisper, &sha(b"base"), &sha(b"small"));
    let gate = Arc::new(AtomicBool::new(false));
    let open = gate.clone();
    let mirror: Download = Arc::new(move |dir, model, stop, _| {
        let bytes: &[u8] = match model {
            WhisperModel::Base => b"base",
            WhisperModel::Small => {
                while !open.load(Ordering::SeqCst) {
                    std::thread::sleep(StdDuration::from_millis(1));
                }
                b"small"
            }
        };
        dir.take_in(bytes, None, Some(model), stop, |_, _| {})
    });
    let speech = SpeechModel::with_download(dir, mirror, Arc::new(|| {}));
    assert!(eventually(|| speech.status() == Status::Missing));
    let transcripts = Enricher::spawn(
        store.clone(),
        Kind::Transcripts,
        Box::new(FakeEngine {
            fail_over: usize::MAX,
        }),
        Box::new(|| {}),
    );
    let mut app = App::new(store.clone(), "en");
    app.set_enrichers(Some(transcripts), None, Some(speech.clone()));
    app.open(Page::Settings);
    let mut harness = settings(app);
    harness.run();
    harness.get_by_label("Base, 148 MB").click_accesskit();
    // A download in progress repaints, so step instead of waiting for stillness.
    harness.run_steps(4);
    assert!(eventually(|| speech.current() == Some(WhisperModel::Base)));
    harness.run_steps(4);
    assert!(shows(
        &harness,
        "The speech model is ready. Voice Notes are transcribed on this computer."
    ));
    // The model came: what waited is transcribed.
    assert!(eventually(|| Notes::new(&store)
        .untranscribed()
        .is_ok_and(|w| w.is_empty())));
    // The small one downloads while the base one stays in use.
    harness.get_by_label("Small, 488 MB").click_accesskit();
    // A download repaints to show how far it came.
    harness.run_steps(3);
    assert!(matches!(
        speech.status(),
        Status::Fetching {
            downloading: true,
            ..
        }
    ));
    assert_eq!(speech.current(), Some(WhisperModel::Base));
    assert_eq!(speech.chosen(), Some(WhisperModel::Small));
    assert!(shows(&harness, "Downloading: 0 of 488 MB"));
    gate.store(true, Ordering::SeqCst);
    assert!(eventually(|| speech.status() == Status::Ready));
    harness.run();
    assert_eq!(speech.current(), Some(WhisperModel::Small));
    assert_eq!(std::fs::read(speech.model())?, b"small");
    let mut kept: Vec<_> = std::fs::read_dir(&whisper)?
        .filter_map(|e| e.ok().map(|e| e.file_name()))
        .collect();
    kept.sort();
    // The model, with the record of its checksum.
    assert_eq!(
        kept,
        ["ggml-base.bin", "ggml-base.bin.checked"],
        "only the chosen model is kept"
    );
    Ok(())
}

/// The choice of speech model this Device keeps, as text.
fn kept(store: &Store) -> Result<Option<String>, Box<dyn std::error::Error>> {
    Ok(DeviceSettings::new(store)
        .speech_model()?
        .map(|c| format!("{}:{:?}", c.name, c.source)))
}

#[test]
fn the_speech_model_in_use_is_kept_as_the_choice_with_how_it_came() -> TestResult {
    let store = media_store()?;
    let tmp = tempfile::tempdir()?;
    let whisper = tmp.path().join("whisper");
    let pinned = || ModelDir::pinned_to(&whisper, &sha(b"base"), &sha(b"small"));
    let mirror: Download = Arc::new(|dir, model, stop, _| {
        let bytes: &[u8] = match model {
            WhisperModel::Base => b"base",
            WhisperModel::Small => b"small",
        };
        dir.take_in(bytes, None, Some(model), stop, |_, _| {})
    });
    let start = |store: &Arc<Store>| {
        let speech = SpeechModel::with_download(pinned(), mirror.clone(), Arc::new(|| {}));
        assert!(eventually(|| matches!(
            speech.status(),
            Status::Missing | Status::Ready
        )));
        let mut app = App::new(store.clone(), "en");
        app.set_enrichers(None, None, Some(speech.clone()));
        let mut harness = settings(app);
        harness.run();
        (harness, speech)
    };
    // No model, none kept.
    let (mut harness, speech) = start(&store);
    assert_eq!(kept(&store)?, None);
    harness.state_mut().open(Page::Settings);
    harness.run();
    harness.get_by_label("Small, 488 MB").click_accesskit();
    harness.run_steps(4);
    assert!(eventually(
        || speech.status() == Status::Ready && speech.current() == Some(WhisperModel::Small)
    ));
    harness.run_steps(4);
    assert_eq!(kept(&store)?.as_deref(), Some("small:Download"));
    // Taken from a file, it says so.
    let file = tmp.path().join("mine.bin");
    std::fs::write(&file, b"base")?;
    let picked = file.clone();
    harness
        .state_mut()
        .set_model_picker(Box::new(move |_| Some(picked.clone())));
    harness
        .get_by_label("Use a file of my own")
        .click_accesskit();
    harness.run_steps(4);
    assert!(eventually(
        || speech.status() == Status::Ready && speech.current() == Some(WhisperModel::Base)
    ));
    harness.run_steps(4);
    assert_eq!(kept(&store)?.as_deref(), Some("base:File"));
    drop(harness);
    // The next start finds it and keeps how it came.
    let (harness, _) = start(&store);
    assert_eq!(kept(&store)?.as_deref(), Some("base:File"));
    drop(harness);
    // A model there from before anything was kept counts as downloaded.
    DeviceSettings::new(&store).set_speech_model(None)?;
    let (harness, _) = start(&store);
    assert_eq!(kept(&store)?.as_deref(), Some("base:Download"));
    drop(harness);
    // Gone from the folder, none is kept.
    std::fs::remove_dir_all(&whisper)?;
    let (_harness, speech) = start(&store);
    assert_eq!(speech.status(), Status::Missing);
    assert_eq!(kept(&store)?, None);
    Ok(())
}

#[test]
fn the_merge_dialog_finds_notes_by_their_transcripts_too() -> TestResult {
    let store = media_store()?;
    let devices: Shared = Rc::default();
    let mut harness = window(store, &devices);
    harness
        .state_mut()
        .select_note("note:00000000000000000000000000000001");
    harness.run();
    harness.get_by_label("Merge into…").click_accesskit();
    harness.run();
    let count = |harness: &Harness<'_, App>, label| harness.query_all_by_label(label).count();
    let (groceries, shed) = (count(&harness, "Groceries"), count(&harness, "Shed"));
    // The dialog's field has the keyboard as it opens.
    harness.get_by(|n| n.is_focused()).type_text("bread");
    harness.run();
    // Its row in the dialog stays; the other's goes, its card stays.
    assert_eq!(count(&harness, "Groceries"), groceries);
    assert_eq!(count(&harness, "Shed"), shed - 1);
    Ok(())
}

const SHED: &str = "note:00000000000000000000000000000003";
const DENTIST: &str = "note:00000000000000000000000000000004";

#[test]
fn a_photo_with_a_text_and_every_recording_offer_their_removal() -> TestResult {
    let store = media_store()?;
    let devices: Shared = Rc::default();
    let mut harness = window(store, &devices);
    // Shed: a photo with a Photo Text, one with an empty one and one
    // without; a recording with an empty Transcript and one without,
    // which go all the same (obf-1207).
    harness.state_mut().select_note(SHED);
    harness.run();
    assert_eq!(
        harness
            .query_all_by_label("Remove photo, keep text")
            .count(),
        1
    );
    assert_eq!(harness.query_all_by_label("Remove recording").count(), 2);
    // Groceries: a photo without a Photo Text; its recording removed, its
    // Transcript kept beside the text with a Remove of its own
    // (obf-1207).
    harness
        .state_mut()
        .select_note("note:00000000000000000000000000000002");
    harness.run();
    assert!(!shows(&harness, "Remove photo, keep text"));
    assert!(!shows(&harness, "Remove recording"));
    assert!(!shows(&harness, "Transcribe again"));
    assert_eq!(
        harness.query_all_by_label("Remove generated text").count(),
        1
    );
    assert!(field_with(&harness, "Milk, eggs and bread").is_none());
    // A Note whose only photo was removed has its words as its text.
    harness
        .state_mut()
        .select_note("note:00000000000000000000000000000001");
    harness.run();
    assert_eq!(
        field_with(&harness, "RECEIPT").as_deref(),
        Some("RECEIPT\nTotal 12,50")
    );
    // Dentist: the removed photo of a merged Note, its words in its
    // Section's text.
    harness.state_mut().select_note(DENTIST);
    harness.run();
    assert_eq!(
        field_with(&harness, "Dr. Müller").as_deref(),
        Some("Dr. Müller, Tuesday 9:00")
    );
    // And the untranscribed recording of the other merged Note.
    assert_eq!(harness.query_all_by_label("Remove recording").count(), 1);
    Ok(())
}

/// The sizes `words` are drawn at, wherever they are drawn.
fn sizes_of(harness: &Harness<'_, App>, words: &str) -> Vec<f32> {
    fn flat(shape: &egui::Shape, words: &str, into: &mut Vec<f32>) {
        match shape {
            egui::Shape::Vec(shapes) => shapes.iter().for_each(|s| flat(s, words, into)),
            egui::Shape::Text(text) if text.galley.text() == words => into.extend(
                text.galley
                    .job
                    .sections
                    .iter()
                    .map(|s| s.format.font_id.size),
            ),
            _ => {}
        }
    }
    let mut sizes = Vec::new();
    for clipped in &harness.output().shapes {
        flat(&clipped.shape, words, &mut sizes);
    }
    sizes
}

#[test]
fn a_photo_text_reads_at_content_size() -> TestResult {
    let store = media_store()?;
    let devices: Shared = Rc::default();
    let mut harness = window(store, &devices);
    harness.state_mut().select_note(SHED);
    harness.run();
    // Under its photo in the Note dialog (obf-1123).
    let sizes = sizes_of(&harness, "Spare key under the pot");
    assert!(!sizes.is_empty(), "not drawn");
    assert!(
        sizes.iter().all(|s| (s - 16.0).abs() < 0.01),
        "drawn at {sizes:?}"
    );
    Ok(())
}

#[test]
fn removing_a_photo_asks_once_and_puts_its_words_into_the_text() -> TestResult {
    let store = media_store()?;
    let devices: Shared = Rc::default();
    let mut harness = window(store.clone(), &devices);
    harness.state_mut().select_note(SHED);
    harness.run();
    let photo = "0b6a0c7fce2f928971ccdff4431e34871dabb53e11455a29afc2fd5bed4d2e90";
    // The editor shows the Photo Text under its photo, above its button
    // (#97); the full card shows it under the photo too (#114).
    let spare = "Spare key under the pot";
    assert_eq!(harness.query_all_by_label(spare).count(), 2);
    let button = harness.get_by_label("Remove photo, keep text").rect();
    assert!(rightmost(&harness, spare).bottom() <= button.top());
    // Cancel keeps it.
    harness.get_by_label("Remove photo, keep text").click();
    harness.run();
    assert!(shows(
        &harness,
        "Remove this photo and keep its words in the text?"
    ));
    harness.get_by_label("Cancel").click();
    harness.run();
    assert!(!shows(
        &harness,
        "Remove this photo and keep its words in the text?"
    ));
    let shed = Notes::new(&store).by_id(SHED)?.ok_or("Shed")?;
    assert_eq!(shed.photos.len(), 3);
    assert!(shed.removed_photos.is_empty());
    // Remove takes it; its words go into the text, which the editor's
    // field shows at once (obf-1084).
    harness.get_by_label("Remove photo, keep text").click();
    harness.run();
    assert!(shows(
        &harness,
        "The file goes from all your Devices and from everyone you share the Note's Area with. Its words go into the text, to be edited or deleted like typed text."
    ));
    harness.get_by_label("Remove").click();
    harness.run();
    assert!(!shows(
        &harness,
        "Remove this photo and keep its words in the text?"
    ));
    assert_eq!(harness.state().error(), None);
    let shed = Notes::new(&store).by_id(SHED)?.ok_or("Shed")?;
    assert_eq!(shed.photos.len(), 2);
    assert!(!shed.photos.contains(&photo.to_string()));
    assert!(store.photo(photo).is_none(), "its bytes go");
    assert!(
        !shed.photo_texts.contains_key(photo),
        "no Photo Text is left"
    );
    let words = "Shed\n\nSpare key under the pot";
    assert_eq!(shed.text, words);
    assert_eq!(field_with(&harness, spare).as_deref(), Some(words));
    assert!(!shows(&harness, "Remove photo, keep text"));
    // Leaving writes no old text back; search still finds it.
    harness.state_mut().close_note();
    harness.run();
    let shed = Notes::new(&store).by_id(SHED)?.ok_or("Shed")?;
    assert_eq!(shed.text, words);
    type_into(&mut harness, "Search all Notes", "spare key");
    assert_eq!(harness.state().shown_notes(), vec![SHED]);
    Ok(())
}

#[test]
fn removing_a_recording_of_a_merged_note_keeps_its_transcript_in_its_section() -> TestResult {
    let store = media_store()?;
    let merged = "note:00000000000000000000000000000006";
    let recording = "f30aa31ce85ada5e75454198abfd7a73294f261d712e5ec3dbe7a8846606879d";
    Notes::new(&store).set_transcript(merged, recording, "Bring the X-ray")?;
    let devices: Shared = Rc::default();
    let mut harness = window(store.clone(), &devices);
    harness.state_mut().select_note(DENTIST);
    harness.run();
    // The Capture Context above takes room: it lies at the bottom.
    harness.get_by_label("Remove recording").scroll_to_me();
    harness.run();
    harness.get_by_label("Remove recording").click();
    harness.run();
    // Asked once, about the recording alone (obf-1207).
    assert!(shows(&harness, "Remove this recording?"));
    assert!(shows(
        &harness,
        "The recording goes from all your Devices and from everyone you share the Note's Area with."
    ));
    harness.get_by_label("Cancel").click();
    harness.run();
    let note = Notes::new(&store).by_id(merged)?.ok_or("merged")?;
    assert_eq!(note.recordings, vec![recording.to_string()]);
    harness.get_by_label("Remove recording").click();
    harness.run();
    harness.get_by_label("Remove").click();
    harness.run();
    assert_eq!(harness.state().error(), None);
    let note = Notes::new(&store).by_id(merged)?.ok_or("merged")?;
    assert!(note.recordings.is_empty());
    assert_eq!(note.removed_recordings, vec![recording.to_string()]);
    assert_eq!(
        note.transcripts.get(recording).map(String::as_str),
        Some("Bring the X-ray")
    );
    assert_eq!(note.text, "", "the Section's text stays as it was");
    assert!(store.audio(recording).is_none(), "its bytes go");
    assert!(shows(&harness, "Bring the X-ray"));
    assert!(!shows(&harness, "Remove recording"));
    // Leaving writes nothing over it.
    harness.state_mut().close_note();
    harness.run();
    let note = Notes::new(&store).by_id(merged)?.ok_or("merged")?;
    assert_eq!(note.text, "");
    assert_eq!(note.removed_recordings, vec![recording.to_string()]);
    Ok(())
}

/// The window over `store` with a transcriber that hears every
/// recording, so "Transcribe again" shows where it may.
fn window_transcribing(store: Arc<Store>) -> Harness<'static, App> {
    let transcriber = Enricher::spawn(
        store.clone(),
        Kind::Transcripts,
        Box::new(FakeEngine {
            fail_over: usize::MAX,
        }),
        Box::new(|| {}),
    );
    let mut app = App::new(store, "en");
    app.set_enrichers(Some(transcriber), None, None);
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

/// The Note "Bike" with a recording and its Transcript "Lock code 1234":
/// its id and the recording's hash.
fn bike_with_recording(store: &Store) -> Result<(String, String), Box<dyn std::error::Error>> {
    let notes = Notes::new(store);
    let note = notes.capture("Bike", None, None)?;
    let hash = notes.add_recording(&note.id, &heard())?;
    notes.set_transcript(&note.id, &hash, "Lock code 1234")?;
    Ok((note.id, hash))
}

#[test]
fn removing_a_recording_keeps_its_transcript_which_goes_on_its_own() -> TestResult {
    let store = empty_store()?;
    let (id, hash) = bike_with_recording(&store)?;
    let mut harness = window_transcribing(store.clone());
    harness.state_mut().select_note(&id);
    harness.run();
    // A recording with a Transcript offers all three (obf-1207).
    assert!(shows(&harness, "Remove generated text"));
    assert!(shows(&harness, "Remove recording"));
    assert!(shows(&harness, "Transcribe again"));
    harness.get_by_label("Remove recording").click();
    harness.run();
    assert!(shows(&harness, "Remove this recording?"));
    harness.get_by_label("Remove").click();
    harness.run();
    assert_eq!(harness.state().error(), None);
    let bike = Notes::new(&store).by_id(&id)?.ok_or("Bike")?;
    assert!(bike.recordings.is_empty());
    assert_eq!(bike.removed_recordings, vec![hash.clone()]);
    assert_eq!(bike.text, "Bike");
    assert!(store.audio(&hash).is_none(), "its bytes go");
    // Its Transcript stays with its Remove; nothing makes it again, and
    // the text is as it was.
    assert!(shows(&harness, "Lock code 1234"));
    assert!(shows(&harness, "Remove generated text"));
    assert!(!shows(&harness, "Remove recording"));
    assert!(!shows(&harness, "Transcribe again"));
    assert_eq!(field_with(&harness, "Bike").as_deref(), Some("Bike"));
    // It cannot be made again: removing it asks once; Cancel keeps it.
    harness.get_by_label("Remove generated text").click();
    harness.run();
    assert!(shows(&harness, "Remove this Transcript?"));
    assert!(shows(
        &harness,
        "Search no longer finds it, on all your Devices. Its recording was removed, so it cannot be made again."
    ));
    harness.get_by_label("Cancel").click();
    harness.run();
    let bike = Notes::new(&store).by_id(&id)?.ok_or("Bike")?;
    assert_eq!(bike.removed_recordings, vec![hash.clone()]);
    harness.get_by_label("Remove generated text").click();
    harness.run();
    harness.get_by_label("Remove").click();
    harness.run();
    let bike = Notes::new(&store).by_id(&id)?.ok_or("Bike")?;
    assert!(bike.transcripts.is_empty() && bike.removed_recordings.is_empty());
    assert!(!shows(&harness, "Lock code 1234"));
    assert!(!shows(&harness, "Remove generated text"));
    Ok(())
}

#[test]
fn removing_a_transcript_keeps_the_recording_with_its_remove_and_transcribe_again() -> TestResult {
    let store = empty_store()?;
    let (id, hash) = bike_with_recording(&store)?;
    let mut harness = window_transcribing(store.clone());
    harness.state_mut().select_note(&id);
    harness.run();
    harness.get_by_label("Remove generated text").click();
    harness.run();
    let bike = Notes::new(&store).by_id(&id)?.ok_or("Bike")?;
    assert_eq!(bike.recordings, vec![hash.clone()]);
    assert_eq!(bike.removed_transcripts, vec![hash.clone()]);
    assert!(store.audio(&hash).is_some());
    assert!(!shows(&harness, "Lock code 1234"));
    assert!(!shows(&harness, "Remove generated text"));
    assert!(shows(&harness, "Remove recording"));
    assert!(shows(&harness, "Transcribe again"));
    Ok(())
}

/// A store on disk in `dir`, opened anew on every call.
fn disk_store(dir: &std::path::Path) -> Result<Arc<Store>, Box<dyn std::error::Error>> {
    let now = parse_time("2026-10-26T09:00:00.000Z")?;
    let store = Store::open(&dir.join("log.db"), Box::new(move || now), || {
        Ok(SigningKey::from_seed([9; 32]))
    })?;
    Ok(Arc::new(store))
}

/// Records a voice Note through the fake microphone in the Note dialog
/// (#352), which stays open with its play button.
fn record_note(harness: &mut Harness<'_, App>, devices: &Shared) {
    devices.borrow_mut().mic = true;
    open_garage(harness);
    harness.get_by_label("Voice").click();
    harness.run();
    harness.get_by_label("Stop").click();
    harness.run();
    open_newest(harness);
}

/// Opens the Note captured last in the Note dialog.
fn open_newest(harness: &mut Harness<'_, App>) {
    let notes = Notes::new(harness.state().store())
        .all()
        .unwrap_or_default();
    if let Some(newest) = notes.first() {
        let id = newest.id.clone();
        harness.state_mut().select_note(&id);
        harness.run();
    }
}

#[test]
fn a_recording_plays_on_after_its_note_closes_and_the_bar_on_top_stops_it() -> TestResult {
    let store = empty_store()?;
    let devices: Shared = Rc::default();
    let mut harness = window(store, &devices);
    record_note(&mut harness, &devices);
    let garage = harness
        .state()
        .selected_note()
        .ok_or("Garage open")?
        .to_string();
    harness
        .get_all_by_label("Play the voice recording")
        .last()
        .ok_or("the dialog's play button")?
        .click();
    harness.run_steps(3);
    // In its own dialog only its own stop button shows (obf-1155).
    assert_eq!(harness.query_all_by_label("Stop").count(), 1);
    harness.state_mut().close_note();
    harness.run_steps(3);
    assert!(devices.borrow().playing, "it plays on");
    // The bar at the top: the Note's name beside Stop.
    let stop = harness.get_by_label("Stop").rect();
    let name = harness
        .query_all_by_label("Garage")
        .find(|n| (n.rect().center().y - stop.center().y).abs() < 8.0)
        .ok_or("the Note's name in the bar")?;
    let top = name.rect().top();
    assert!(top < 80.0, "at the top, under the menu bar: {top}");
    // A click on the name opens the Note, where the bar goes.
    name.click();
    harness.run_steps(3);
    assert_eq!(harness.state().selected_note(), Some(garage.as_str()));
    assert_eq!(harness.query_all_by_label("Stop").count(), 1);
    harness.state_mut().close_note();
    harness.run_steps(3);
    let stopped = devices.borrow().stopped;
    harness.get_by_label("Stop").click();
    harness.run_steps(3);
    assert_eq!(devices.borrow().stopped, stopped + 1);
    assert!(!devices.borrow().playing);
    assert!(harness.query_by_label("Stop").is_none(), "the bar went");
    Ok(())
}

#[test]
fn the_bar_on_top_keeps_stop_beside_a_long_name() -> TestResult {
    let store = empty_store()?;
    let devices: Shared = Rc::default();
    let mut harness = window(store.clone(), &devices);
    devices.borrow_mut().mic = true;
    let long = "Garage ".repeat(60);
    let id = Notes::new(&store).capture(long.trim(), None, None)?.id;
    harness.state_mut().select_note(&id);
    harness.run();
    harness.get_by_label("Voice").click();
    harness.run();
    harness.get_by_label("Stop").click();
    harness.run();
    harness
        .get_all_by_label("Play the voice recording")
        .last()
        .ok_or("the dialog's play button")?
        .click();
    harness.run_steps(3);
    harness.state_mut().close_note();
    harness.run_steps(3);
    let stop = harness.get_by_label("Stop").rect();
    assert!(stop.right() <= 1280.0, "in the window: {stop:?}");
    let name = harness
        .query_all_by(|n| {
            // A shortened label tells its words as its value.
            n.label()
                .or_else(|| n.value())
                .is_some_and(|l| l.starts_with("Garage Garage"))
        })
        .find(|n| (n.rect().center().y - stop.center().y).abs() < 8.0)
        .ok_or("the Note's name in the bar")?
        .rect();
    assert!(!name.intersects(stop), "{name:?} over {stop:?}");
    harness.get_by_label("Stop").click();
    harness.run_steps(3);
    assert!(!devices.borrow().playing);
    Ok(())
}

#[test]
fn the_bar_on_top_goes_once_the_recording_played_to_its_end() -> TestResult {
    let store = empty_store()?;
    let devices: Shared = Rc::default();
    let mut harness = window(store, &devices);
    record_note(&mut harness, &devices);
    harness
        .get_all_by_label("Play the voice recording")
        .last()
        .ok_or("the dialog's play button")?
        .click();
    harness.run_steps(3);
    harness.state_mut().close_note();
    harness.run_steps(3);
    assert!(harness.query_by_label("Stop").is_some());
    devices.borrow_mut().playing = false;
    harness.run_steps(3);
    assert!(harness.query_by_label("Stop").is_none());
    Ok(())
}

#[test]
fn the_playback_speed_changes_what_plays_and_stays_on_this_device() -> TestResult {
    let dir = tempfile::tempdir()?;
    let devices: Shared = Rc::default();
    {
        let mut harness = window(disk_store(dir.path())?, &devices);
        record_note(&mut harness, &devices);
        // Normal speed beside the play button until another is chosen.
        assert!(shows(&harness, "1×"));
        harness.get_by_label("Play the voice recording").click();
        harness.run_steps(3);
        assert_eq!(devices.borrow().speeds.last(), Some(&1.0));
        harness.get_by_label("1×").click();
        harness.run_steps(3);
        assert!(shows(&harness, "Playback speed"));
        for option in ["×0.5", "×0.75", "×1", "×2"] {
            assert!(shows(&harness, option), "{option}");
        }
        // Chosen while playing: the recording plays on, faster.
        harness.get_by_label("×1.5").click();
        harness.run_steps(3);
        assert!(shows(&harness, "1.5×"));
        assert!(!shows(&harness, "1×"));
        assert!(!shows(&harness, "×2"), "the menu closed");
        let d = devices.borrow();
        assert_eq!(d.speeds.last(), Some(&1.5));
        assert_eq!(d.played.len(), 1, "not started again");
        assert!(d.playing);
    }
    // The next start of the window plays at the speed chosen.
    devices.borrow_mut().speeds.clear();
    let store = disk_store(dir.path())?;
    assert_eq!(
        store.local_setting("playbackSpeed")?.as_deref(),
        Some("1.5")
    );
    let mut harness = window(store, &devices);
    assert_eq!(devices.borrow().speeds, vec![1.5]);
    let notes = Notes::new(harness.state().store()).all()?;
    harness.state_mut().select_note(&notes[0].id);
    harness.run();
    assert!(shows(&harness, "1.5×"));
    harness.get_by_label("Play the voice recording").click();
    harness.run_steps(3);
    assert_eq!(devices.borrow().speeds.last(), Some(&1.5));
    Ok(())
}

#[test]
fn an_unknown_playback_speed_plays_at_normal_speed() -> TestResult {
    let devices: Shared = Rc::default();
    for kept in ["3", "fast", "1.25"] {
        let store = empty_store()?;
        store.set_local_setting("playbackSpeed", kept)?;
        let mut harness = window(store, &devices);
        record_note(&mut harness, &devices);
        assert!(shows(&harness, "1×"), "{kept}");
    }
    Ok(())
}

#[test]
fn the_playback_speed_is_written_the_german_way_in_german() -> TestResult {
    let store = empty_store()?;
    store.set_local_setting("playbackSpeed", "1.5")?;
    let devices: Shared = Rc::default();
    let mut harness = window_in(store, &devices, "de");
    devices.borrow_mut().mic = true;
    // Recorded in the Note dialog, as the quick note has no recorder (#352).
    open_garage(&mut harness);
    harness.get_by_label("Sprache").click();
    harness.run();
    harness.get_by_label("Beenden").click();
    harness.run();
    open_newest(&mut harness);
    assert!(shows(&harness, "1,5×"));
    harness.get_by_label("1,5×").click();
    harness.run_steps(3);
    assert!(shows(&harness, "Wiedergabegeschwindigkeit"));
    assert!(shows(&harness, "×0,75"));
    Ok(())
}

#[test]
fn replace_and_append_take_a_photo_text_over_into_the_notes_text() -> TestResult {
    let store = media_store()?;
    let devices: Shared = Rc::default();
    let mut harness = window(store.clone(), &devices);
    harness.state_mut().select_note(SHED);
    harness.run();
    // Only the Photo Text that says something; one button per line, in
    // the phone's order, above the file's own.
    assert_eq!(harness.query_all_by_label("Replace Note text").count(), 1);
    assert_eq!(harness.query_all_by_label("Append to Note text").count(), 1);
    let order = [
        "Spare key under the pot",
        "Replace Note text",
        "Append to Note text",
        "Remove generated text",
        "Remove photo, keep text",
    ];
    for pair in order.windows(2) {
        let above = rightmost(&harness, pair[0]);
        let below = rightmost(&harness, pair[1]);
        assert!(above.bottom() <= below.top(), "{pair:?}");
    }
    let text = |store: &Store| -> Result<String, Box<dyn std::error::Error>> {
        Ok(Notes::new(store).by_id(SHED)?.ok_or("Shed")?.text)
    };
    harness.get_by_label("Append to Note text").click();
    harness.run();
    assert_eq!(text(&store)?, "Shed\nSpare key under the pot");
    // The editor's field took the new text: a second Append builds on it.
    harness.get_by_label("Append to Note text").click();
    harness.run();
    assert_eq!(
        text(&store)?,
        "Shed\nSpare key under the pot\nSpare key under the pot"
    );
    harness.get_by_label("Replace Note text").click();
    harness.run();
    assert_eq!(text(&store)?, "Spare key under the pot");
    assert_eq!(harness.state().error(), None);
    // The Photo Text itself stays as it was.
    let shed = Notes::new(&store).by_id(SHED)?.ok_or("Shed")?;
    let photo = "0b6a0c7fce2f928971ccdff4431e34871dabb53e11455a29afc2fd5bed4d2e90";
    assert_eq!(
        shed.photo_texts.get(photo).map(String::as_str),
        Some("Spare key under the pot")
    );
    Ok(())
}

#[test]
fn removing_a_transcript_asks_nothing_and_ctrl_z_writes_it_back() -> TestResult {
    let store = empty_store()?;
    let notes = Notes::new(&store);
    let note = notes.capture("Bike", None, None)?;
    let hash = notes.add_recording(&note.id, &heard())?;
    notes.set_transcript(&note.id, &hash, "Lock code 1234")?;
    let devices: Shared = Rc::default();
    let mut harness = window(store.clone(), &devices);
    harness.state_mut().select_note(&note.id);
    harness.run();
    harness.get_by_label("Remove generated text").click();
    harness.run();
    assert!(!shows(&harness, "Remove this Transcript?"));
    let bike = Notes::new(&store).by_id(&note.id)?.ok_or("Bike")?;
    assert_eq!(bike.removed_transcripts, vec![hash.clone()]);
    assert!(!shows(&harness, "Lock code 1234"));
    harness.key_press_modifiers(egui::Modifiers::COMMAND, egui::Key::Z);
    harness.run();
    let bike = Notes::new(&store).by_id(&note.id)?.ok_or("Bike")?;
    assert!(bike.removed_transcripts.is_empty());
    assert_eq!(
        bike.transcripts.get(&hash).map(String::as_str),
        Some("Lock code 1234")
    );
    assert_eq!(bike.recordings, vec![hash]);
    assert!(shows(&harness, "Lock code 1234"));
    Ok(())
}

#[test]
fn replace_and_append_take_a_transcript_over_into_the_notes_text() -> TestResult {
    let store = empty_store()?;
    let notes = Notes::new(&store);
    let note = notes.capture("Bike", None, None)?;
    let hash = notes.add_recording(&note.id, &heard())?;
    notes.set_transcript(&note.id, &hash, "Lock code 1234")?;
    let devices: Shared = Rc::default();
    let mut harness = window(store.clone(), &devices);
    harness.state_mut().select_note(&note.id);
    harness.run();
    assert_eq!(harness.query_all_by_label("Replace Note text").count(), 1);
    assert_eq!(harness.query_all_by_label("Append to Note text").count(), 1);
    let text = |store: &Store| -> Result<String, Box<dyn std::error::Error>> {
        Ok(Notes::new(store).by_id(&note.id)?.ok_or("Bike")?.text)
    };
    harness.get_by_label("Append to Note text").click();
    harness.run();
    assert_eq!(text(&store)?, "Bike\nLock code 1234");
    // The editor's field took the new text: a second Append builds on it.
    harness.get_by_label("Append to Note text").click();
    harness.run();
    assert_eq!(text(&store)?, "Bike\nLock code 1234\nLock code 1234");
    harness.get_by_label("Replace Note text").click();
    harness.run();
    assert_eq!(text(&store)?, "Lock code 1234");
    assert_eq!(harness.state().error(), None);
    // A Note text edit as any other: a signed entry of this Device, which
    // a sync carries.
    let device = store.device_id()?;
    let edits: Vec<_> = store
        .all_entries()?
        .into_iter()
        .filter(|e| e.entity == note.id && e.field == "text")
        .collect();
    assert!(edits.len() > 1, "captured, then edited");
    assert!(edits.iter().all(|e| e.device == device && e.sig.is_some()));
    // The Transcript itself stays as it was.
    let bike = Notes::new(&store).by_id(&note.id)?.ok_or("Bike")?;
    assert_eq!(
        bike.transcripts.get(&hash).map(String::as_str),
        Some("Lock code 1234")
    );
    assert!(shows(&harness, "Lock code 1234"));
    Ok(())
}

#[test]
fn removing_a_photo_text_asks_nothing_keeps_the_photo_and_ctrl_z_brings_it_back() -> TestResult {
    let store = media_store()?;
    let devices: Shared = Rc::default();
    let mut harness = window(store.clone(), &devices);
    harness.state_mut().select_note(SHED);
    harness.run();
    let photo = "0b6a0c7fce2f928971ccdff4431e34871dabb53e11455a29afc2fd5bed4d2e90";
    harness.get_by_label("Remove generated text").click();
    harness.run();
    assert!(!shows(&harness, "Remove this Photo Text?"));
    assert_eq!(harness.state().error(), None);
    let shed = Notes::new(&store).by_id(SHED)?.ok_or("Shed")?;
    assert_eq!(shed.removed_photo_texts, vec![photo.to_string()]);
    // Ctrl+Z writes the text back, and Remove takes it again.
    harness.key_press_modifiers(egui::Modifiers::COMMAND, egui::Key::Z);
    harness.run();
    let shed = Notes::new(&store).by_id(SHED)?.ok_or("Shed")?;
    assert!(shed.removed_photo_texts.is_empty());
    assert_eq!(
        shed.photo_texts.get(photo).map(String::as_str),
        Some("Spare key under the pot")
    );
    assert!(shows(&harness, "Spare key under the pot"));
    harness.get_by_label("Remove generated text").click();
    harness.run();
    let shed = Notes::new(&store).by_id(SHED)?.ok_or("Shed")?;
    assert_eq!(shed.removed_photo_texts, vec![photo.to_string()]);
    assert_eq!(shed.photos.len(), 3);
    assert!(store.photo(photo).is_some(), "the photo stays");
    // No text, nothing to take over, remove or remove the photo for.
    for gone in [
        "Spare key under the pot",
        "Replace Note text",
        "Remove generated text",
        "Remove photo, keep text",
    ] {
        assert!(!shows(&harness, gone), "{gone}");
    }
    // The search lies under the Note dialog.
    harness.state_mut().close_note();
    harness.run();
    type_into(&mut harness, "Search all Notes", "spare key");
    assert!(harness.state().shown_notes().is_empty());
    Ok(())
}

#[test]
fn a_removed_text_shows_only_again_and_comes_back_from_its_file() -> TestResult {
    let store = media_store()?;
    let bike = "note:0000000000000000000000000000000a";
    let photo = "557383277bf8ba9fdbe899439670c7a47a5e0abfb679f48025ce9d6cf1fd4872";
    let reader = Enricher::spawn(
        store.clone(),
        Kind::PhotoTexts,
        Box::new(FakeEngine {
            fail_over: usize::MAX,
        }),
        Box::new(|| {}),
    );
    let mut app = App::new(store.clone(), "en");
    app.set_enrichers(None, Some(reader), None);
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
    // The voice Note with Bike merged into it: Bike's photo lost its
    // Photo Text and shows only the button that reads it again; without
    // a transcriber nothing offers transcribing.
    harness
        .state_mut()
        .select_note("note:00000000000000000000000000000009");
    harness.run();
    assert_eq!(harness.query_all_by_label("Read the text again").count(), 1);
    assert!(!shows(&harness, "Transcribe again"));
    harness
        .get_by_label("Read the text again")
        .click_accesskit();
    harness.run();
    let notes = Notes::new(&store);
    let read = || {
        notes
            .by_id(bike)
            .ok()
            .flatten()
            .is_some_and(|n| n.photo_texts.contains_key(photo))
    };
    assert!(eventually(read));
    let section = notes.by_id(bike)?.ok_or("Bike")?;
    assert!(section.removed_photo_texts.is_empty());
    assert!(section.photo_texts[photo].starts_with("heard "));
    Ok(())
}

#[test]
fn transcribing_again_without_a_text_is_announced_at_the_top() -> TestResult {
    let store = media_store()?;
    let transcriber = Enricher::spawn(
        store.clone(),
        Kind::Transcripts,
        Box::new(FakeEngine { fail_over: 0 }),
        Box::new(|| {}),
    );
    let mut app = App::new(store.clone(), "en");
    app.set_enrichers(Some(transcriber), None, None);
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
    // Its own recording heard no words; Bike's has a Transcript.
    harness
        .state_mut()
        .select_note("note:00000000000000000000000000000009");
    harness.run();
    assert_eq!(harness.query_all_by_label("Transcribe again").count(), 2);
    assert!(shows(&harness, "Lock code 1234"));
    harness
        .query_all_by_label("Transcribe again")
        .next()
        .ok_or("again")?
        .click_accesskit();
    let announced = "A recording could not be transcribed.";
    let until = Instant::now() + StdDuration::from_secs(10);
    while !shows(&harness, announced) && Instant::now() < until {
        std::thread::sleep(StdDuration::from_millis(5));
        harness.run();
    }
    assert!(shows(&harness, announced));
    harness.get_by_label(announced).click();
    harness.run();
    assert!(shows(&harness, "Recording not transcribed"));
    // Cause and fix are one line.
    assert!(shows(
        &harness,
        "Whisper made no text from this recording. The file stays on the Note; try again later."
    ));
    // What was there before stays.
    let section = Notes::new(&store)
        .by_id("note:0000000000000000000000000000000a")?
        .ok_or("Bike")?;
    assert_eq!(
        section.transcripts.values().next().map(String::as_str),
        Some("Lock code 1234")
    );
    Ok(())
}

/// Speaking, as the fake microphone hears it (obf-1053).
const LOUD: Option<f32> = Some(0.4);

/// A quiet room: under 0.02 of full scale (obf-1053).
const QUIET: Option<f32> = Some(0.005);

/// The window over a Note "Garage" open in the Note dialog, recording
/// into it with "End a recording after a pause" at `pause` (obf-1053);
/// its id. Each step of the window is a quarter second.
fn recording_garage(
    store: &Arc<Store>,
    devices: &Shared,
    pause: Option<u32>,
) -> Result<(Harness<'static, App>, String), Box<dyn std::error::Error>> {
    DeviceSettings::new(store).set_recording_pause_seconds(pause)?;
    devices.borrow_mut().mic = true;
    let mut harness = window(store.clone(), devices);
    let garage = open_garage(&mut harness);
    harness.get_by_label("Voice").click();
    // With a pause set, the window looks five times a second.
    harness.run_steps(1);
    assert!(harness.state().recording());
    Ok((harness, garage))
}

/// How many recordings the Note `id` has.
fn recordings(store: &Store, id: &str) -> Result<usize, Box<dyn std::error::Error>> {
    Ok(Notes::new(store)
        .by_id(id)?
        .ok_or("the Note")?
        .recordings
        .len())
}

#[test]
fn with_a_pause_set_a_recording_ends_once_it_was_quiet_that_long_and_is_kept() -> TestResult {
    let store = empty_store()?;
    let devices: Shared = Rc::default();
    let (mut harness, garage) = recording_garage(&store, &devices, Some(2))?;
    devices.borrow_mut().level = LOUD;
    harness.run_steps(4);
    devices.borrow_mut().level = QUIET;
    // 2 s are eight steps from the first quiet one on.
    harness.run_steps(8);
    assert!(harness.state().recording(), "not yet 2 s");
    harness.run_steps(2);
    assert!(!harness.state().recording());
    // Kept as Stop keeps it: on the Note, which stays open.
    assert_eq!(recordings(&store, &garage)?, 1);
    assert_eq!(harness.state().selected_note(), Some(garage.as_str()));
    assert!(shows(&harness, "Voice"));
    assert_eq!(harness.state().notice(), None);
    Ok(())
}

#[test]
fn off_as_by_default_a_pause_is_ignored() -> TestResult {
    let store = empty_store()?;
    let devices: Shared = Rc::default();
    let (mut harness, garage) = recording_garage(&store, &devices, None)?;
    devices.borrow_mut().level = LOUD;
    harness.run_steps(2);
    devices.borrow_mut().level = QUIET;
    harness.run_steps(60);
    assert!(harness.state().recording());
    assert_eq!(devices.borrow().asked, 0, "the level is not even asked");
    harness.get_by_label("Stop").click();
    harness.run();
    assert_eq!(recordings(&store, &garage)?, 1);
    Ok(())
}

#[test]
fn a_recording_nothing_was_said_into_goes_on_however_quiet() -> TestResult {
    let store = empty_store()?;
    let devices: Shared = Rc::default();
    devices.borrow_mut().level = QUIET;
    let (mut harness, _) = recording_garage(&store, &devices, Some(2))?;
    harness.run_steps(60);
    assert!(harness.state().recording());
    assert!(devices.borrow().asked > 40, "asked every step");
    Ok(())
}

#[test]
fn speech_or_a_level_that_cannot_be_told_counts_the_pause_anew() -> TestResult {
    let store = empty_store()?;
    let devices: Shared = Rc::default();
    devices.borrow_mut().level = LOUD;
    let (mut harness, garage) = recording_garage(&store, &devices, Some(2))?;
    harness.run_steps(2);
    for breaks in [LOUD, None] {
        devices.borrow_mut().level = QUIET;
        harness.run_steps(6);
        devices.borrow_mut().level = breaks;
        harness.run_steps(1);
    }
    devices.borrow_mut().level = QUIET;
    harness.run_steps(8);
    assert!(harness.state().recording(), "1.75 s since the last break");
    harness.run_steps(2);
    assert!(!harness.state().recording());
    assert_eq!(recordings(&store, &garage)?, 1);
    Ok(())
}

#[test]
fn the_pause_is_read_as_each_recording_starts() -> TestResult {
    let store = empty_store()?;
    let devices: Shared = Rc::default();
    devices.borrow_mut().level = LOUD;
    let (mut harness, garage) = recording_garage(&store, &devices, None)?;
    DeviceSettings::new(&store).set_recording_pause_seconds(Some(2))?;
    harness.run_steps(2);
    devices.borrow_mut().level = QUIET;
    harness.run_steps(20);
    assert!(harness.state().recording(), "it started with Off");
    harness.get_by_label("Stop").click();
    harness.run();
    devices.borrow_mut().level = LOUD;
    harness.get_by_label("Voice").click();
    harness.run_steps(3);
    devices.borrow_mut().level = QUIET;
    harness.run_steps(12);
    assert!(!harness.state().recording(), "the next one ends on 2 s");
    assert_eq!(devices.borrow().starts, 2);
    // The fake hears the same both times, kept once.
    assert_eq!(recordings(&store, &garage)?, 1);
    Ok(())
}

/// The pill `label` of the choice "End a recording after a pause".
fn pause_pill<'a>(harness: &'a Harness<'_, App>, label: &'a str) -> egui_kittest::Node<'a> {
    let title = harness.get_by_label("End a recording after a pause").rect();
    harness
        .query_all_by(|n| n.role() == Role::RadioButton && n.label().as_deref() == Some(label))
        .filter(|n| n.rect().min.y > title.min.y)
        .min_by(|a, b| a.rect().min.y.total_cmp(&b.rect().min.y))
        .unwrap_or_else(|| panic!("no {label:?}"))
}

#[test]
fn settings_capture_sets_the_pause_on_this_computer_only() -> TestResult {
    let store = empty_store()?;
    let devices: Shared = Rc::default();
    let mut app = App::new(store.clone(), "en");
    app.set_recorder(Box::new(FakeMic(devices.clone())));
    app.open(Page::Settings);
    let mut harness = settings(app);
    harness.run();
    assert!(shows(&harness, "Capture"));
    assert!(shows(
        &harness,
        "Ends a voice recording on its own once you have said nothing this long, and keeps it as Stop does. Off: pauses are ignored."
    ));
    assert!(pause_pill(&harness, "Off").accesskit_node().toggled() == Some(Toggled::True));
    pause_pill(&harness, "3 s").click();
    harness.run();
    let settings = DeviceSettings::new(&store);
    assert_eq!(settings.recording_pause_seconds()?, Some(3));
    assert_eq!(
        store.local_setting("recordingPauseSeconds")?.as_deref(),
        Some("3")
    );
    assert!(store.all_entries()?.is_empty(), "never synced");
    pause_pill(&harness, "Off").click();
    harness.run();
    assert_eq!(settings.recording_pause_seconds()?, None);
    assert_eq!(store.local_setting("recordingPauseSeconds")?, None);
    // Found by its detail line, under the card's heading.
    type_into(&mut harness, "Search Settings", "pauses ignored");
    assert!(shows(&harness, "End a recording after a pause"));
    assert!(shows(&harness, "Capture"));
    assert!(!shows(&harness, "This computer"));
    Ok(())
}

#[test]
fn without_a_microphone_the_settings_offer_no_pause() -> TestResult {
    let store = empty_store()?;
    let mut app = App::new(store, "en");
    app.open(Page::Settings);
    let mut harness = settings(app);
    harness.run();
    assert!(!shows(&harness, "End a recording after a pause"));
    Ok(())
}

#[test]
fn a_pause_ending_the_recording_keeps_what_is_being_typed_and_the_cursor() -> TestResult {
    let store = empty_store()?;
    let devices: Shared = Rc::default();
    devices.borrow_mut().level = LOUD;
    let (mut harness, garage) = recording_garage(&store, &devices, Some(2))?;
    harness
        .get_by(|n| {
            matches!(n.role(), Role::TextInput | Role::MultilineTextInput)
                && n.value().as_deref() == Some("Garage")
        })
        .click();
    harness.run_steps(1);
    harness.get_by(|n| n.is_focused()).type_text(" in the loft");
    harness.run_steps(1);
    devices.borrow_mut().level = QUIET;
    harness.run_steps(12);
    assert!(!harness.state().recording());
    let focused = harness.get_by(|n| n.is_focused());
    let typed = focused.value().unwrap_or_default();
    assert!(typed.contains("in the loft"), "{typed:?}");
    // Typing on, then leaving, keeps both.
    focused.type_text(" too");
    harness.run();
    harness.key_press(Key::Escape);
    harness.run();
    let note = Notes::new(&store).by_id(&garage)?.ok_or("Garage")?;
    assert!(note.text.contains("in the loft too"), "{:?}", note.text);
    assert_eq!(note.recordings.len(), 1);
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
