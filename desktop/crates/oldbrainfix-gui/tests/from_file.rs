//! Notes made from files in the window: files dropped onto the window
//! with no Note open (File has no Attach a file… since obf-1014), held
//! on the quick note until it is saved with Save or on
//! leaving (#267, #352), driven headless by
//! egui_kittest over an empty store with its clock held still. The
//! pictures are made here; the sound file is the phone's test voice
//! message, an Ogg Opus file as messengers send. The system's dialog and
//! Whisper itself are device-only.

// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use std::path::PathBuf;
use std::sync::Arc;
use std::time::{Duration, Instant};

use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::{Note, Notes, SigningKey, Store, parse_time};
use oldbrainfix_gui::enrich::{Engine, Enricher, Kind};
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

fn store() -> Result<Arc<Store>, Box<dyn std::error::Error>> {
    let now = parse_time("2026-10-27T09:00:00.000Z")?;
    let store = Store::in_memory(Box::new(move || now), || Ok(SigningKey::from_seed([9; 32])))?;
    Ok(Arc::new(store))
}

/// The phone's test voice message: 0.2 s of a 440 Hz tone, 16 kHz mono,
/// encoded with libopus into an Ogg file.
fn voice_message() -> Result<Vec<u8>, std::io::Error> {
    std::fs::read(
        PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("../oldbrainfix-whisper/testdata/voice-message.ogg"),
    )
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

/// The window over `store` speaking `locale`, its file dialog answering
/// `picked`.
fn window(store: Arc<Store>, locale: &str, picked: Vec<PathBuf>) -> Harness<'static, App> {
    let mut app = App::new(store, locale);
    app.set_files_picker(Box::new(move |_| picked.clone()));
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

/// Drops `paths` onto the window: with no Note open, they wait in the
/// quick note, which they open.
fn attach<S>(harness: &mut Harness<'_, S>, paths: &[PathBuf]) {
    harness.input_mut().dropped_files = paths
        .iter()
        .map(|path| std::sync::Arc::new(Dropped(path.clone())) as egui::DroppedFileHandle)
        .collect();
    harness.run();
}

fn notes(store: &Store) -> Result<Vec<Note>, Box<dyn std::error::Error>> {
    Ok(Notes::new(store).all()?)
}

fn shows<S>(harness: &Harness<'_, S>, label: &str) -> bool {
    harness.query_all_by_label(label).next().is_some()
}

#[test]
fn dropped_files_make_one_note_of_a_picture_and_a_voice_message() -> TestResult {
    let store = store()?;
    let dir = tempfile::tempdir()?;
    let (picture, voice) = (dir.path().join("receipt.png"), dir.path().join("Ben.ogg"));
    std::fs::write(&picture, png(40, 30))?;
    std::fs::write(&voice, voice_message()?)?;
    let mut harness = window(store.clone(), "en", Vec::new());
    attach(&mut harness, &[picture, voice]);
    assert!(harness.state().quick_note_open());
    harness
        .get_by(|n| n.placeholder() == Some("What's on your mind?"))
        .click();
    harness.run();
    harness.get_by(|n| n.is_focused()).type_text("From Ben");
    harness.run();
    // Held above the text with what is typed, nothing saved yet.
    assert!(notes(&store)?.is_empty());
    assert!(shows(&harness, "Photo"));
    assert!(shows(&harness, "Voice recording"));
    harness.get_by_label("30 min").click();
    harness.run();
    let notes = notes(&store)?;
    assert_eq!(notes.len(), 1);
    assert_eq!(notes[0].text, "From Ben");
    assert_eq!(notes[0].photos.len(), 1);
    assert_eq!(notes[0].recordings.len(), 1);
    // The voice message is kept as it is.
    assert_eq!(store.audio(&notes[0].recordings[0]), Some(voice_message()?));
    // It decodes: nothing to announce.
    assert_eq!(harness.state().error(), None);
    assert!(!shows(
        &harness,
        "A recording from a file cannot be transcribed."
    ));
    Ok(())
}

/// Reads a recording as Whisper would hear it, telling how much it
/// heard; what does not decode is not read.
struct Decoding;

impl Engine for Decoding {
    fn read(&mut self, bytes: Vec<u8>) -> Option<String> {
        let samples = oldbrainfix_whisper::decode(bytes)?;
        Some(format!("{} samples", samples.len()))
    }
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

#[test]
fn a_dropped_voice_message_becomes_a_voice_note_and_is_transcribed() -> TestResult {
    let store = store()?;
    let dir = tempfile::tempdir()?;
    let voice = dir.path().join("PTT-20261027-WA0001.opus");
    std::fs::write(&voice, voice_message()?)?;
    let mut harness = window(store.clone(), "en", Vec::new());
    let transcriber = Enricher::spawn(
        store.clone(),
        Kind::Transcripts,
        Box::new(Decoding),
        Box::new(|| {}),
    );
    harness
        .state_mut()
        .set_enrichers(Some(transcriber), None, None);
    harness.input_mut().dropped_files =
        vec![std::sync::Arc::new(Dropped(voice)) as egui::DroppedFileHandle];
    harness.run();
    assert!(notes(&store)?.is_empty());
    assert!(shows(&harness, "Voice recording"));
    harness.get_by_label("1 h").click();
    harness.run();
    let notes_now = notes(&store)?;
    assert_eq!(notes_now.len(), 1);
    assert!(notes_now[0].photos.is_empty());
    assert_eq!(notes_now[0].recordings.len(), 1);
    let hash = notes_now[0].recordings[0].clone();
    // Read out into the Note's text, its field null (obf-1234).
    let heard = || {
        notes(&store).ok().and_then(|n| {
            n.first()
                .filter(|n| n.removed_transcripts.contains(&hash))
                .map(|n| {
                    oldbrainfix_core::extracted_text::split(&n.text)
                        .1
                        .join("\n")
                })
        })
    };
    assert!(eventually(|| heard().is_some()), "never transcribed");
    // 0.2 s at Whisper's 16 kHz, give or take a frame.
    let count: usize = heard()
        .unwrap_or_default()
        .trim_end_matches(" samples")
        .parse()?;
    assert!((2_880..=3_520).contains(&count), "{count}");
    Ok(())
}

#[test]
fn a_dropped_sound_file_that_does_not_decode_is_kept_and_says_why() -> TestResult {
    let store = store()?;
    let mut harness = window(store.clone(), "en", Vec::new());
    // Dropped by their paths, as egui 0.37 hands every file over.
    let dir = tempfile::tempdir()?;
    let (voice, text) = (dir.path().join("voice.ogg"), dir.path().join("notes.txt"));
    std::fs::write(&voice, b"not a recording")?;
    std::fs::write(&text, b"plain text")?;
    harness.input_mut().dropped_files = vec![
        std::sync::Arc::new(Dropped(voice)) as egui::DroppedFileHandle,
        // Neither a picture nor a sound file: left alone.
        std::sync::Arc::new(Dropped(text)) as egui::DroppedFileHandle,
    ];
    harness.run();
    // Said once the Note is saved, not while it is held.
    assert!(notes(&store)?.is_empty());
    assert!(!shows(
        &harness,
        "A recording from a file cannot be transcribed."
    ));
    harness.state_mut().flush();
    harness.run();
    let notes = notes(&store)?;
    assert_eq!(notes.len(), 1);
    assert_eq!(notes[0].recordings.len(), 1);
    assert_eq!(
        store.audio(&notes[0].recordings[0]),
        Some(b"not a recording".to_vec())
    );
    // Announced at the top; the click shows why.
    harness
        .get_by_label("A recording from a file cannot be transcribed.")
        .click();
    harness.run();
    assert!(!shows(
        &harness,
        "A recording from a file cannot be transcribed."
    ));
    assert!(shows(&harness, "Recording not transcribed"));
    assert!(
        harness
            .query_all_by_label_contains("No sound was found in the file")
            .next()
            .is_some()
    );
    assert!(shows(&harness, "unreadable: .ogg"));
    assert!(shows(&harness, "Report"));
    harness.get_by_label("Close").click();
    harness.run();
    assert!(!shows(&harness, "Recording not transcribed"));
    Ok(())
}

#[test]
fn a_dropped_file_and_its_announcement_speak_german() -> TestResult {
    let store = store()?;
    let dir = tempfile::tempdir()?;
    let broken = dir.path().join("Sprachnachricht.mp3");
    std::fs::write(&broken, b"ID3 but nothing after it")?;
    let mut harness = window(store.clone(), "de", Vec::new());
    attach(&mut harness, &[broken]);
    assert!(notes(&store)?.is_empty());
    harness.get_by_label("1 Std.").click();
    harness.run();
    assert_eq!(notes(&store)?.len(), 1);
    harness
        .get_by_label("Eine Aufnahme aus einer Datei kann nicht transkribiert werden.")
        .click();
    harness.run();
    assert!(shows(&harness, "Aufnahme nicht transkribiert"));
    assert!(shows(&harness, "Schließen"));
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
