//! Transcripts, Photo Texts and Attachment Texts made in the background
//! (ADR 0007, ADR 0047): one thread each, one recording, photo or file at
//! a time, while the window stays responsive. Each new one is taken after its Note is saved, and those
//! that came from the phone before they were read there. A recording or
//! photo that cannot be read, or whose bytes are not on this computer
//! yet, is left alone until the next start; it is never lost, as the
//! recording or photo itself is always kept. Asked to, one reads a
//! recording or photo again, ahead of the others and whether or not it
//! has a text, as "Transcribe again" and "Read the text again" do
//! (ADR 0025). What waits for the recordings of a Note is told once each
//! has a Transcript or one could not be read. A voice capture said into a
//! Shopping List gets the items said as Lines with its last Transcript
//! (#311).
//!
//! The engines sit behind a trait: Whisper and RustO in the app, fakes in
//! the tests. Whisper is led in with the Area and Topic names as the user
//! reads them, and for German speech with the English words German is
//! full of (`TranscriptPrompts`); what it only repeats of that lead-in
//! is taken out of the Transcript. Aborted on the page Running
//! (obf-1078), the one being read ends and is kept, and the others wait
//! until Go on there or the next start; what is asked to be read again is
//! read meanwhile.

use std::collections::{HashMap, HashSet, VecDeque};
use std::path::PathBuf;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{Receiver, Sender};
use std::time::Instant;

use oldbrainfix_core::file_text::{self, FileKind, FileReading};
use oldbrainfix_core::{
    Blob, Notes, Places, ShoppingLists, Store, TranscriptPrompts, markdown, pdf,
};
use oldbrainfix_whisper::Prompts;
use parking_lot::Mutex;
use rten_tensor::prelude::*;
use rusto::ArrayD;
use rusto::engine::{CoreError, InferenceSession};

use crate::app::local_wall;
use crate::l10n::L10n;
use crate::names;

/// Reads the text out of a recording or photo.
pub trait Engine: Send {
    /// The text in `bytes`, empty when there is none; `None` when they
    /// cannot be read.
    fn read(&mut self, bytes: Vec<u8>) -> Option<String>;

    /// Nothing more to read for now: whatever memory the engine holds
    /// can go.
    fn idle(&mut self) {}
}

/// What an [`Enricher`] works on.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Kind {
    /// The voice recordings, into Transcripts.
    Transcripts,
    /// The photos, into Photo Texts.
    PhotoTexts,
    /// The attached files, into Attachment Texts (ADR 0047): every file
    /// waiting, as a computer reads those left to it too (Q645); the
    /// engine reads a PDF's scanned pages.
    AttachmentTexts,
}

impl Kind {
    fn waiting(self, notes: &Notes) -> oldbrainfix_core::Result<Vec<Blob>> {
        match self {
            Kind::Transcripts => notes.untranscribed(),
            Kind::PhotoTexts => notes.unread_photos(),
            Kind::AttachmentTexts => {
                count_pdfs(notes)?;
                notes.unread_attachments(true)
            }
        }
    }

    fn bytes(self, notes: &Notes, hash: &str) -> Option<Vec<u8>> {
        match self {
            Kind::Transcripts => notes.recording_bytes(hash),
            Kind::PhotoTexts => notes.photo_bytes(hash),
            Kind::AttachmentTexts => notes.file_bytes(hash),
        }
    }

    /// The text `engine` reads out of `bytes`, the file of `blob`; for an
    /// Attachment, the text its kind gives, an empty one when it does not
    /// read as that kind, so it does not wait to be read for ever.
    fn read(
        self,
        notes: &Notes,
        blob: &Blob,
        bytes: Vec<u8>,
        engine: &mut dyn Engine,
    ) -> Option<String> {
        match self {
            Kind::Transcripts | Kind::PhotoTexts => engine.read(bytes),
            Kind::AttachmentTexts => {
                let note = notes.by_id(&blob.note_id).ok()??;
                let file = note.attachments.iter().find(|a| a.hash == blob.hash)?;
                Some(attachment_text(file.kind(), &bytes, engine))
            }
        }
    }

    /// Puts `text` for `blob` into its Note's text (obf-1234), unless its
    /// Note let go of the file meanwhile or is not this computer's to
    /// change, when its owner's Device reads it; whether it did. A voice
    /// capture said into a Shopping List gets the items said as Lines with
    /// its last Transcript, once (#311), the days on this computer's clock.
    fn keep(self, store: &Store, blob: &Blob, text: &str) -> oldbrainfix_core::Result<bool> {
        let notes = Notes::new(store);
        let Some(note) = notes.by_id(&blob.note_id)? else {
            return Ok(false);
        };
        match self {
            Kind::Transcripts if note.recordings.contains(&blob.hash) => store.batch(|| {
                if !notes.set_transcript(&blob.note_id, &blob.hash, text)? {
                    return Ok(false);
                }
                ShoppingLists::new(store).add_owed_lines(&blob.note_id, text, &local_wall)?;
                Ok(true)
            }),
            Kind::PhotoTexts if note.photos.contains(&blob.hash) => {
                notes.set_photo_text(&blob.note_id, &blob.hash, text)
            }
            Kind::AttachmentTexts if note.attachments.iter().any(|a| a.hash == blob.hash) => {
                notes.set_attachment_text(&blob.note_id, &blob.hash, text)
            }
            _ => Ok(false),
        }
    }
}

/// Counts the pages of the PDFs nobody counted, as those of a Mail, and
/// writes each count down (obf-1400): a phone then reads one of up to ten
/// pages itself. One whose bytes are not here, or that does not read as
/// a PDF, stays as it is; this computer reads its text all the same, and
/// once read it waits for no count.
fn count_pdfs(notes: &Notes) -> oldbrainfix_core::Result<()> {
    for pdf in notes.uncounted_pdfs()? {
        let pages = notes
            .file_bytes(&pdf.hash)
            .and_then(|bytes| oldbrainfix_core::pdf::page_count(&bytes));
        if let Some(pages) = pages {
            notes.set_attachment_pages(&pdf.note_id, &pdf.hash, pages)?;
        }
    }
    Ok(())
}

/// What an announcement at the top says, a sentence without values, and
/// the full text behind its click.
pub type Said = (&'static str, String);

/// What runs on the thread once every recording of a Note has a
/// Transcript, told `true`, or one could not be read or the Note is gone,
/// told `false`; what it has to announce, if anything.
pub type Then = Box<dyn FnOnce(bool) -> Option<Said> + Send>;

/// One background thread reading recordings or photos into text; its
/// clones all tell the same thread.
#[derive(Clone)]
pub struct Enricher {
    kick: Sender<()>,
    current: Arc<Mutex<Option<String>>>,
    asked: Arc<Asked>,
}

/// The recordings or photos asked to be read again, oldest ask first,
/// and those of them that brought no text; what waits for the
/// recordings of a Note, by its id, and what that had to announce.
#[derive(Default)]
struct Asked {
    waiting: Mutex<VecDeque<Blob>>,
    failed: Mutex<Vec<Blob>>,
    waiters: Mutex<Vec<(String, Then)>>,
    said: Mutex<Vec<Said>>,
    /// Since when it reads without a rest, and how many of how many it
    /// read meanwhile, while it reads (obf-1078).
    busy: Mutex<Option<(Instant, usize, usize)>>,
    /// Raised by Abort on the page Running: only what is asked to be read
    /// again is read, until Go on.
    stopped: AtomicBool,
}

impl Enricher {
    /// Starts the thread reading `kind` from `store` with `engine`;
    /// `changed` runs on it after every text kept and whenever it starts
    /// or stops reading one.
    pub fn spawn(
        store: Arc<Store>,
        kind: Kind,
        engine: Box<dyn Engine>,
        changed: Box<dyn Fn() + Send>,
    ) -> Enricher {
        let (kick, kicked) = std::sync::mpsc::channel();
        let current = Arc::new(Mutex::new(None));
        let asked = Arc::new(Asked::default());
        let (shared, asks) = (current.clone(), asked.clone());
        std::thread::spawn(move || run(&store, kind, engine, (&kicked, &asks), &shared, &*changed));
        Enricher {
            kick,
            current,
            asked,
        }
    }

    /// Reads the recording or photo `blob` again, after the one being
    /// read if any, and keeps the result as its text in place of the one
    /// before or of a removed one (ADR 0025). One that could not be read
    /// before is tried again; one that brings no text now is among
    /// [`Enricher::take_failed`].
    pub fn again(&self, blob: Blob) {
        self.asked.waiting.lock().push_back(blob);
        self.kick();
    }

    /// Whether the recording or photo `hash` is being read, or waits to
    /// be read again.
    pub fn busy_with(&self, hash: &str) -> bool {
        self.current.lock().as_deref() == Some(hash)
            || self.asked.waiting.lock().iter().any(|b| b.hash == hash)
    }

    /// Those asked to be read again that brought no text since the last
    /// call.
    pub fn take_failed(&self) -> Vec<Blob> {
        std::mem::take(&mut *self.asked.failed.lock())
    }

    /// Runs `then` once every recording of the Note `note_id` has a
    /// Transcript or one could not be read; after the next look for
    /// something to read at the latest.
    pub fn when_read(&self, note_id: &str, then: Then) {
        self.asked.waiters.lock().push((note_id.to_string(), then));
        self.kick();
    }

    /// What the ones [`Enricher::when_read`] ran had to announce since
    /// the last call.
    pub fn take_said(&self) -> Vec<Said> {
        std::mem::take(&mut *self.asked.said.lock())
    }

    /// Looks for something to read, unless it reads already; it looks
    /// once more at the end.
    pub fn kick(&self) {
        self.kick.send(()).ok();
    }

    /// The hash of the recording or photo being read, if any.
    pub fn current(&self) -> Option<String> {
        self.current.lock().clone()
    }

    /// Since when it reads without a rest, and how many of how many it
    /// has read meanwhile; `None` while it rests (obf-1078).
    pub fn busy(&self) -> Option<(Instant, usize, usize)> {
        *self.asked.busy.lock()
    }

    /// Lets the one being read end, and leaves the others waiting until
    /// [`Enricher::go_on`] (obf-1078).
    pub fn stop(&self) {
        self.asked.stopped.store(true, Ordering::SeqCst);
    }

    /// Whether it was stopped.
    pub fn stopped(&self) -> bool {
        self.asked.stopped.load(Ordering::SeqCst)
    }

    /// Reads the ones waiting again, after [`Enricher::stop`].
    pub fn go_on(&self) {
        self.asked.stopped.store(false, Ordering::SeqCst);
        self.kick();
    }
}

fn run(
    store: &Store,
    kind: Kind,
    mut engine: Box<dyn Engine>,
    (kicked, asked): (&Receiver<()>, &Asked),
    current: &Mutex<Option<String>>,
    changed: &dyn Fn(),
) {
    let notes = Notes::new(store);
    let mut skipped: HashSet<String> = HashSet::new();
    // Gone when the window is.
    while kicked.recv().is_ok() {
        while kicked.try_recv().is_ok() {}
        let mut read = 0;
        loop {
            // What was asked for comes first, skipped before or not.
            let again = asked.waiting.lock().pop_front();
            let is_again = again.is_some();
            let mut left = asked.waiting.lock().len();
            let stopped = asked.stopped.load(Ordering::SeqCst);
            let next = again.or_else(|| {
                if stopped {
                    return None;
                }
                let mut waiting = kind
                    .waiting(&notes)
                    .ok()?
                    .into_iter()
                    .filter(|b| !skipped.contains(&b.hash));
                let next = waiting.next();
                left = left.saturating_add(waiting.count());
                next
            });
            let Some(blob) = next else {
                break;
            };
            {
                let mut busy = asked.busy.lock();
                let since = busy.map_or_else(Instant::now, |(since, ..)| since);
                *busy = Some((since, read, read.saturating_add(1).saturating_add(left)));
            }
            read = read.saturating_add(1);
            let Some(bytes) = kind.bytes(&notes, &blob.hash) else {
                skipped.insert(blob.hash.clone());
                if is_again {
                    asked.failed.lock().push(blob);
                    changed();
                }
                continue;
            };
            *current.lock() = Some(blob.hash.clone());
            changed();
            let text = kind.read(&notes, &blob, bytes, &mut *engine);
            *current.lock() = None;
            let kept = text.is_some_and(|text| kind.keep(store, &blob, &text).unwrap_or(false));
            if kept {
                skipped.remove(&blob.hash);
            } else {
                skipped.insert(blob.hash.clone());
                if is_again {
                    asked.failed.lock().push(blob);
                }
            }
            changed();
            settle(&notes, asked, &skipped, changed);
        }
        *asked.busy.lock() = None;
        if read > 0 {
            changed();
        }
        settle(&notes, asked, &skipped, changed);
        engine.idle();
    }
}

/// Runs what waits for the recordings of a Note that are all read now,
/// or of which one could not be read (`skipped`), keeping what they
/// have to announce; `changed` once any ran.
fn settle(notes: &Notes, asked: &Asked, skipped: &HashSet<String>, changed: &dyn Fn()) {
    let mut ready: Vec<(Then, bool)> = Vec::new();
    {
        let mut waiters = asked.waiters.lock();
        let mut i = 0;
        while let Some((then, _)) = waiters.get(i) {
            match read_all(notes, then, skipped) {
                Some(read) => ready.push((waiters.remove(i).1, read)),
                None => i = i.saturating_add(1),
            }
        }
    }
    if ready.is_empty() {
        return;
    }
    for (then, read) in ready {
        if let Some(said) = then(read) {
            asked.said.lock().push(said);
        }
    }
    changed();
}

/// Whether every recording of the Note `note_id` has a Transcript, or a
/// removed one: `Some(true)` when so, `Some(false)` when one could not be
/// read or the Note is gone, `None` while one still waits.
fn read_all(notes: &Notes, note_id: &str, skipped: &HashSet<String>) -> Option<bool> {
    let Ok(Some(note)) = notes.by_id(note_id) else {
        return Some(false);
    };
    let mut waiting = note.recordings.iter().filter(|hash| {
        !note.transcripts.contains_key(*hash) && !note.removed_transcripts.contains(hash)
    });
    match waiting.clone().next() {
        None => Some(true),
        Some(_) if waiting.any(|hash| skipped.contains(hash)) => Some(false),
        Some(_) => None,
    }
}

/// The Attachment Text of the file `bytes` of `kind` (ADR 0047): a PDF
/// page by page, at most one page's scan in memory, each scan read by
/// `engine` as a photo is and escaped into Markdown as the pages' own
/// texts are Markdown (obf-1235), the pages joined with a blank line
/// between them; a page whose scan cannot be read gives none. A file that does
/// not read as its kind says gives an empty text.
pub fn attachment_text(kind: FileKind, bytes: &[u8], engine: &mut dyn Engine) -> String {
    match file_text::read(kind, bytes) {
        FileReading::Text(text) => text,
        FileReading::Nothing => String::new(),
        FileReading::Pdf => {
            let Some(pdf) = pdf::Pdf::open(bytes) else {
                return String::new();
            };
            let mut pages = Vec::new();
            for index in 0..pdf.page_count() {
                let Some(page) = pdf.page(index) else {
                    continue;
                };
                // A page's own text is Markdown already (obf-1235); a
                // scan's reads as it was read.
                pages.push(match page.scan {
                    Some(scan) => markdown::escape(&engine.read(scan).unwrap_or_default()),
                    None => page.text,
                });
            }
            file_text::join_pages(&pages)
        }
    }
}

/// What Whisper is led in with for the next recording.
pub type PromptsNow = Box<dyn Fn() -> TranscriptPrompts + Send>;

/// Whisper with the speech model at `model`, loaded on first use and let
/// go when idle, led in for each recording with what `prompts` gives
/// then; its Transcript is guarded against those prompts. Device-only
/// beyond a missing model.
pub struct WhisperEngine {
    model: PathBuf,
    prompts: PromptsNow,
    whisper: Option<oldbrainfix_whisper::Whisper>,
}

impl WhisperEngine {
    pub fn new(model: PathBuf, prompts: PromptsNow) -> WhisperEngine {
        WhisperEngine {
            model,
            prompts,
            whisper: None,
        }
    }
}

/// The prompts for the next recording in `store`: its Areas and Topics as
/// they are now, as the user reads them in `t`, with the app's words
/// Unsorted, Routine and Agenda; none when the store cannot be read.
pub fn transcript_prompts(store: &Store, t: &L10n) -> TranscriptPrompts {
    TranscriptPrompts::for_places(
        &Places::new(store),
        [t.unsorted(), t.routine(), t.agenda()],
        &|area| names::area_name(t, area),
        &|topic| names::topic_name(t, topic),
    )
    .unwrap_or_default()
}

impl Engine for WhisperEngine {
    fn read(&mut self, bytes: Vec<u8>) -> Option<String> {
        let samples = oldbrainfix_whisper::decode(bytes)?;
        if self.whisper.is_none() {
            self.whisper = oldbrainfix_whisper::Whisper::open(&self.model);
        }
        let cores = std::thread::available_parallelism().map_or(1, |n| n.get());
        let prompts = (self.prompts)();
        let lead_in = Prompts {
            english: prompts.english.clone(),
            german: prompts.german.clone(),
        };
        let heard = self.whisper.as_mut()?.transcribe(
            &samples,
            oldbrainfix_whisper::threads_for(cores),
            &lead_in,
        )?;
        Some(prompts.guard(&heard))
    }

    fn idle(&mut self) {
        self.whisper = None;
    }
}

/// The PP-OCRv6 Tiny text-detection and text-recognition models and
/// their character list that the phone bundles
/// (android/app/src/main/assets/rusto, Apache-2.0, see its NOTICE), the
/// same files, built in.
static DETECTION: &[u8] = include_bytes!("../../../../android/app/src/main/assets/rusto/det.rten");
static RECOGNITION: &[u8] =
    include_bytes!("../../../../android/app/src/main/assets/rusto/rec.rten");
static CHARACTERS: &str = include_str!("../../../../android/app/src/main/assets/rusto/dict.txt");

/// RustO with the phone's models, loaded on first use and let go when
/// idle, as android/ocr reads photos.
#[derive(Default)]
pub struct OcrEngine {
    engine: Option<rusto::RustO>,
}

impl OcrEngine {
    fn engine() -> Option<rusto::RustO> {
        let detection = ModelSession::new(DETECTION.to_vec(), None)?;
        let characters = CHARACTERS.lines().map(String::from).collect();
        let recognition = ModelSession::new(RECOGNITION.to_vec(), Some(characters))?;
        // The PP-OCRv6 settings; the model paths are not read, the
        // sessions hold the models. No dictionary file: RustO 0.4 would
        // read it, the recognition session holds the characters. The
        // detection's side, score mode and recognition batch as RustO
        // 0.3.2 read with them, so a photo reads as before.
        let mut config = rusto::InitializeConfig::ppv6("det.rten", "rec.rten", "dict.txt");
        config.rec.rec_keys_path = None;
        config.det.limit_side_len = 736;
        config.det.score_mode = "fast".to_string();
        config.rec.rec_batch_num = 6;
        rusto::RustO::with_custom_engines(config, detection, recognition).ok()
    }
}

/// How RustO reads, as on the phone (ADR 0007): the text laid out as on
/// the picture, and a box kept from a probability of 0.3 instead of 0.6,
/// so the lines of a curved page are not dropped. The threshold is
/// RustO 0.4's `post_detection`, where 0.3.2's top-level `postprocess`
/// went.
pub fn ocr_options() -> rusto::OcrRunOptions {
    rusto::OcrRunOptions {
        output: rusto::OutputGranularity::Spatial,
        post_detection: Some(rusto::PostDetectionOptions {
            box_threshold: Some(0.3),
            ..Default::default()
        }),
        ..Default::default()
    }
}

impl Engine for OcrEngine {
    fn read(&mut self, bytes: Vec<u8>) -> Option<String> {
        let pixels = image::load_from_memory(&bytes).ok()?.into_rgb8();
        if self.engine.is_none() {
            self.engine = Self::engine();
        }
        let engine = self.engine.as_mut()?;
        let (width, height) = pixels.dimensions();
        let result = engine
            .detect_text_rgb(
                pixels.as_raw(),
                width,
                height,
                width as usize * 3,
                &ocr_options(),
            )
            .ok()?;
        Some(match result {
            rusto::DetectTextResult::Spatial(text) => join_lines(text.lines().map(String::from)),
            rusto::DetectTextResult::Structured(lines) => {
                join_lines(lines.into_iter().map(|line| line.text))
            }
        })
    }

    fn idle(&mut self) {
        self.engine = None;
    }
}

/// One model run as RustO runs its own models from a file, but loaded
/// from the bytes built in, as on the phone: the first input in, the
/// first output out. The recognition model also holds its characters.
struct ModelSession {
    model: rten::Model,
    characters: Option<Vec<String>>,
}

impl ModelSession {
    fn new(bytes: Vec<u8>, characters: Option<Vec<String>>) -> Option<ModelSession> {
        let model = rten::Model::load(bytes).ok()?;
        Some(ModelSession { model, characters })
    }
}

impl InferenceSession for ModelSession {
    fn run(&mut self, input: ArrayD<f32>) -> Result<ArrayD<f32>, CoreError> {
        let shape = input.shape().to_vec();
        let tensor = rten_tensor::Tensor::<f32>::from_data(
            &shape,
            input.iter().copied().collect::<Vec<_>>(),
        );
        let input_id = *self
            .model
            .input_ids()
            .first()
            .ok_or_else(|| CoreError::Model("Model has no inputs".into()))?;
        let outputs = self
            .model
            .run(
                vec![(input_id, tensor.view().into())],
                self.model.output_ids(),
                None,
            )
            .map_err(|e| CoreError::Model(e.to_string()))?;
        match outputs.first() {
            Some(rten::Value::FloatTensor(output)) => {
                ArrayD::from_shape_vec(output.shape().to_vec(), output.iter().copied().collect())
            }
            Some(_) => Err(CoreError::Model("Unsupported output tensor type".into())),
            None => Err(CoreError::Model("Model produced no outputs".into())),
        }
    }

    fn run_all(&mut self, _input: ArrayD<f32>) -> Result<HashMap<String, ArrayD<f32>>, CoreError> {
        Err(CoreError::Model("not used for text".into()))
    }

    fn run_with_inputs(
        &mut self,
        _inputs: HashMap<String, ArrayD<f32>>,
    ) -> Result<HashMap<String, ArrayD<f32>>, CoreError> {
        Err(CoreError::Model("not used for text".into()))
    }

    fn get_character_list(&self, key: &str) -> Option<Vec<String>> {
        (key == "character")
            .then(|| self.characters.clone())
            .flatten()
    }

    fn have_key(&self, key: &str) -> bool {
        key == "character" && self.characters.is_some()
    }
}

/// The recognised `lines` as one text: each trimmed, blank ones left
/// out, one per line, as on the phone.
pub fn join_lines(lines: impl IntoIterator<Item = String>) -> String {
    lines
        .into_iter()
        .map(|line| line.trim().to_string())
        .filter(|line| !line.is_empty())
        .collect::<Vec<_>>()
        .join("\n")
}

#[cfg(test)]
mod tests;
