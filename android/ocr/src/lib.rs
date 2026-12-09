//! Text in photos for Old Brain Fix on Android (ADR 0007): RustO with
//! the PP-OCRv6 Tiny detection and recognition models and their
//! character list bundled in the app, behind three JNI functions for
//! `OcrNative` in the app's Kotlin. Fully offline, no Google library.
//! The iPhone links the same crate as a static library and calls the C
//! functions of its `ios` module (#239).
//!
//! It also reads the PDFs attached to Notes (#267, ADR 0047) with the
//! desktop's `oldbrainfix-pdf`, in its `pdf` module.
//!
//! The app decodes the photo itself (an upright JPEG of at most 2048
//! px) and hands in its RGBA pixels and the bytes of the model files, so
//! neither an image decoder nor a file path is needed.

pub mod pdf;

use std::collections::HashMap;
use std::panic::catch_unwind;
use std::ptr;

use jni::objects::{JByteArray, JObject};
use jni::sys::{jint, jlong, jstring};
use jni::{EnvUnowned, Outcome};
use rten::{Model, Value};
use rten_tensor::prelude::*;
use rten_tensor::Tensor;
use rusto::engine::{CoreError, InferenceSession};
use rusto::{
    ArrayD, DetectTextResult, InitializeConfig, OcrRunOptions, OutputGranularity,
    PostDetectionOptions, RustO,
};

/// RustO with both models loaded, ready to read photos.
pub struct Reader {
    engine: RustO,
}

impl Reader {
    /// Loads the text-detection and text-recognition models from the
    /// bytes of their `.rten` files, and the recognition model's
    /// characters from its `dict.txt`, one per line.
    pub fn new(
        detection: Vec<u8>,
        recognition: Vec<u8>,
        characters: &str,
    ) -> Result<Reader, String> {
        let detection = Session::new(detection, None)?;
        let recognition = Session::new(recognition, Some(character_list(characters)))?;
        // The PP-OCRv6 settings; the model paths are not read, the
        // sessions hold the models. No dictionary file: RustO 0.4 would
        // read it, the recognition session holds the characters. The
        // detection's side, score mode and recognition batch as RustO
        // 0.3.2 read with them, so a photo reads as before.
        let mut config = InitializeConfig::ppv6("det.rten", "rec.rten", "dict.txt");
        config.rec.rec_keys_path = None;
        config.det.limit_side_len = 736;
        config.det.score_mode = "fast".to_string();
        config.rec.rec_batch_num = 6;
        let engine = RustO::with_custom_engines(config, detection, recognition)
            .map_err(|e| e.to_string())?;
        Ok(Reader { engine })
    }

    /// The text in a picture of `width` × `height` RGBA pixels, row by
    /// row: one line per line of text, top to bottom, words on one line
    /// spaced as on the picture; empty when there is none.
    pub fn read(&mut self, rgba: &[u8], width: u32, height: u32) -> Result<String, String> {
        check_pixels(rgba.len(), width, height)?;
        let rgb: Vec<u8> = rgba
            .as_chunks::<4>()
            .0
            .iter()
            .flat_map(|&[r, g, b, _]| [r, g, b])
            .collect();
        let stride = width as usize * 3;
        let result = self
            .engine
            .detect_text_rgb(&rgb, width, height, stride, &options())
            .map_err(|e| e.to_string())?;
        Ok(match result {
            DetectTextResult::Spatial(text) => join_lines(text.lines().map(String::from)),
            DetectTextResult::Structured(lines) => {
                join_lines(lines.into_iter().map(|line| line.text))
            }
        })
    }
}

/// How RustO reads (ADR 0007): the text laid out as on the picture, and
/// a box kept from a probability of 0.3 instead of 0.6, so the lines of
/// a curved page are not dropped. The threshold is RustO 0.4's
/// `post_detection`, where 0.3.2's top-level `postprocess` went.
pub fn options() -> OcrRunOptions {
    OcrRunOptions {
        output: OutputGranularity::Spatial,
        post_detection: Some(PostDetectionOptions {
            box_threshold: Some(BOX_THRESHOLD),
            ..Default::default()
        }),
        ..Default::default()
    }
}

/// The detection score from which a box of text is read.
pub const BOX_THRESHOLD: f32 = 0.3;

/// The characters of `dict.txt`, one per line, as RustO reads the file.
pub fn character_list(dict: &str) -> Vec<String> {
    dict.lines().map(String::from).collect()
}

/// One model run as RustO runs its own models from a file, but loaded
/// from bytes: the first input in, the first output out. The recognition
/// model also holds its characters.
struct Session {
    model: Model,
    characters: Option<Vec<String>>,
}

impl Session {
    fn new(bytes: Vec<u8>, characters: Option<Vec<String>>) -> Result<Session, String> {
        let model = Model::load(bytes).map_err(|e| e.to_string())?;
        Ok(Session { model, characters })
    }
}

impl InferenceSession for Session {
    fn run(&mut self, input: ArrayD<f32>) -> Result<ArrayD<f32>, CoreError> {
        let shape = input.shape().to_vec();
        let tensor = Tensor::<f32>::from_data(&shape, input.iter().copied().collect::<Vec<_>>());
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
            Some(Value::FloatTensor(output)) => {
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

/// Whether `len` bytes are exactly `width` × `height` RGBA pixels of a
/// picture that is not empty.
pub fn check_pixels(len: usize, width: u32, height: u32) -> Result<(), String> {
    if width == 0 || height == 0 {
        return Err(format!("empty picture {width}×{height}"));
    }
    let wanted = (width as usize)
        .checked_mul(height as usize)
        .and_then(|pixels| pixels.checked_mul(4));
    match wanted {
        Some(wanted) if wanted == len => Ok(()),
        _ => Err(format!("{len} bytes are not {width}×{height} RGBA pixels")),
    }
}

/// The recognised `lines` as one text: each trimmed, blank ones left
/// out, one per line.
pub fn join_lines(lines: impl IntoIterator<Item = String>) -> String {
    lines
        .into_iter()
        .map(|line| line.trim().to_string())
        .filter(|line| !line.is_empty())
        .collect::<Vec<_>>()
        .join("\n")
}

/// A width or height from Java, which has no unsigned ints.
fn dimension(value: jint) -> Option<u32> {
    u32::try_from(value).ok()
}

/// `OcrNative.open(detection, recognition, characters)`: a handle to a
/// [Reader] with the two models and the characters of `dict.txt`, or 0
/// when they could not be loaded. A panic never crosses into Java.
// SAFETY: the one exported symbol of this name, with the signature
// OcrNative's `external fun open` declares.
#[expect(unsafe_code, reason = "a JNI export: an unmangled extern function")]
#[no_mangle]
pub extern "system" fn Java_io_github_paxel_oldbrainfix_OcrNative_open<'local>(
    mut env: EnvUnowned<'local>,
    _this: JObject<'local>,
    detection: JByteArray<'local>,
    recognition: JByteArray<'local>,
    characters: JByteArray<'local>,
) -> jlong {
    // jni 0.22 hands out the environment in a closure that also catches
    // a panic.
    let reader = env
        .with_env(|env| -> jni::errors::Result<Option<Reader>> {
            let open = || {
                let detection = env.convert_byte_array(&detection).ok()?;
                let recognition = env.convert_byte_array(&recognition).ok()?;
                let characters =
                    String::from_utf8(env.convert_byte_array(&characters).ok()?).ok()?;
                Reader::new(detection, recognition, &characters).ok()
            };
            Ok(open())
        })
        .into_outcome();
    match reader {
        Outcome::Ok(Some(reader)) => Box::into_raw(Box::new(reader)) as jlong,
        _ => 0,
    }
}

/// `OcrNative.read(reader, rgba, width, height)`: the text in the
/// picture, empty when there is none, or null when it could not be read.
// SAFETY: the export as in `open`, and the handle's use as said below.
#[expect(unsafe_code, reason = "a JNI export: an unmangled extern function")]
#[no_mangle]
pub extern "system" fn Java_io_github_paxel_oldbrainfix_OcrNative_read<'local>(
    mut env: EnvUnowned<'local>,
    _this: JObject<'local>,
    reader: jlong,
    rgba: JByteArray<'local>,
    width: jint,
    height: jint,
) -> jstring {
    if reader == 0 {
        return ptr::null_mut();
    }
    // SAFETY: a non-zero handle comes from `open` and stays valid until
    // `close`; the app uses it from one thread only, so this is the only
    // reference to the Reader while it reads.
    let reader = unsafe { &mut *(reader as *mut Reader) };
    let text = env
        .with_env(|env| -> jni::errors::Result<jstring> {
            let mut read = || {
                let pixels = env.convert_byte_array(&rgba).ok()?;
                reader
                    .read(&pixels, dimension(width)?, dimension(height)?)
                    .ok()
            };
            Ok(match read() {
                Some(text) => env
                    .new_string(text)
                    .map(|text| text.into_raw())
                    .unwrap_or(ptr::null_mut()),
                None => ptr::null_mut(),
            })
        })
        .into_outcome();
    match text {
        Outcome::Ok(text) => text,
        _ => ptr::null_mut(),
    }
}

/// `OcrNative.close(reader)`: frees the [Reader] and its models.
// SAFETY: the export as in `open`, and the handle's use as said below.
#[expect(unsafe_code, reason = "a JNI export: an unmangled extern function")]
#[no_mangle]
pub extern "system" fn Java_io_github_paxel_oldbrainfix_OcrNative_close<'local>(
    _env: EnvUnowned<'local>,
    _this: JObject<'local>,
    reader: jlong,
) {
    if reader == 0 {
        return;
    }
    // SAFETY: as in `read`; the app never uses the handle again.
    let _ = catch_unwind(|| drop(unsafe { Box::from_raw(reader as *mut Reader) }));
}

/// The C functions the iPhone's `OcrChannel.swift` calls (#239), the
/// twins of the JNI ones above: the same [Reader] behind an opaque
/// pointer, the text as a NUL-terminated UTF-8 string that only
/// [ios::obf_ocr_free_text] may free. Declared for Swift in
/// `ios/Runner/oldbrainfix_native.h`. Built for the host too in tests, so
/// they run here.
// SAFETY: FFI: the only place besides the JNI exports that may use
// unsafe code; each block says why it holds.
#[expect(
    unsafe_code,
    reason = "the iPhone's C functions take and hand back raw pointers"
)]
#[cfg(any(target_os = "ios", test))]
pub mod ios {
    use super::Reader;
    use std::ffi::{c_char, CString};
    use std::panic::{catch_unwind, AssertUnwindSafe};
    use std::{ptr, slice};

    /// The `len` bytes at `data` as a slice; empty for null.
    ///
    /// # Safety
    ///
    /// A non-null `data` points to `len` readable bytes that stay
    /// unchanged while the slice lives.
    unsafe fn bytes<'a>(data: *const u8, len: usize) -> &'a [u8] {
        if data.is_null() || len == 0 {
            return &[];
        }
        // SAFETY: the caller's promise above.
        unsafe { slice::from_raw_parts(data, len) }
    }

    /// A [Reader] with the bytes of the detection and recognition
    /// models and of `dict.txt`, or null when they could not be loaded.
    /// A panic never crosses into Swift.
    ///
    /// # Safety
    ///
    /// Each pointer is null or points to its length in readable bytes,
    /// for the length of the call.
    #[no_mangle]
    pub unsafe extern "C" fn obf_ocr_open(
        detection: *const u8,
        detection_len: usize,
        recognition: *const u8,
        recognition_len: usize,
        characters: *const u8,
        characters_len: usize,
    ) -> *mut Reader {
        // SAFETY: the caller's promise above, for each buffer.
        let (detection, recognition, characters) = unsafe {
            (
                bytes(detection, detection_len),
                bytes(recognition, recognition_len),
                bytes(characters, characters_len),
            )
        };
        let reader = catch_unwind(AssertUnwindSafe(|| {
            let characters = std::str::from_utf8(characters).ok()?;
            Reader::new(detection.to_vec(), recognition.to_vec(), characters).ok()
        }));
        match reader {
            Ok(Some(reader)) => Box::into_raw(Box::new(reader)),
            _ => ptr::null_mut(),
        }
    }

    /// The text in the picture of `width` × `height` RGBA pixels, row
    /// by row, at `rgba`: empty when there is none, null when it could
    /// not be read. Free it with [obf_ocr_free_text].
    ///
    /// # Safety
    ///
    /// `reader` is null or comes from [obf_ocr_open] and was not closed;
    /// no other call uses it meanwhile. `rgba` is null or points to
    /// `len` readable bytes.
    #[no_mangle]
    pub unsafe extern "C" fn obf_ocr_read(
        reader: *mut Reader,
        rgba: *const u8,
        len: usize,
        width: u32,
        height: u32,
    ) -> *mut c_char {
        if reader.is_null() {
            return ptr::null_mut();
        }
        // SAFETY: a non-null reader is open and used by this call only,
        // and the pixels are readable, as the caller promised.
        let (reader, pixels) = unsafe { (&mut *reader, bytes(rgba, len)) };
        let text = catch_unwind(AssertUnwindSafe(|| {
            let text = reader.read(pixels, width, height).ok()?;
            CString::new(text).ok()
        }));
        match text {
            Ok(Some(text)) => text.into_raw(),
            _ => ptr::null_mut(),
        }
    }

    /// Frees a text [obf_ocr_read] answered; null is ignored.
    ///
    /// # Safety
    ///
    /// `text` is null or comes from [obf_ocr_read] and was not freed.
    #[no_mangle]
    pub unsafe extern "C" fn obf_ocr_free_text(text: *mut c_char) {
        if text.is_null() {
            return;
        }
        // SAFETY: it came from CString::into_raw in obf_ocr_read, once.
        drop(unsafe { CString::from_raw(text) });
    }

    /// Frees the [Reader] and its models; null is ignored.
    ///
    /// # Safety
    ///
    /// `reader` is null or comes from [obf_ocr_open] and is never used
    /// again.
    #[no_mangle]
    pub unsafe extern "C" fn obf_ocr_close(reader: *mut Reader) {
        if reader.is_null() {
            return;
        }
        // SAFETY: it came from Box::into_raw in obf_ocr_open, once.
        let _ = catch_unwind(AssertUnwindSafe(|| drop(unsafe { Box::from_raw(reader) })));
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::path::PathBuf;

    fn root() -> PathBuf {
        PathBuf::from(env!("CARGO_MANIFEST_DIR"))
    }

    /// The model files exactly as the app bundles them.
    fn bundled(name: &str) -> Vec<u8> {
        std::fs::read(root().join("../app/src/main/assets/rusto").join(name)).unwrap()
    }

    fn reader() -> Reader {
        let characters = String::from_utf8(bundled("dict.txt")).unwrap();
        Reader::new(bundled("det.rten"), bundled("rec.rten"), &characters).unwrap()
    }

    fn read(photo: &str) -> String {
        let photo = image::open(root().join("testdata").join(photo))
            .unwrap()
            .into_rgba8();
        let (width, height) = photo.dimensions();
        reader().read(photo.as_raw(), width, height).unwrap()
    }

    #[test]
    fn pixels_must_fill_the_picture_exactly() {
        assert_eq!(check_pixels(2 * 3 * 4, 2, 3), Ok(()));
        assert!(check_pixels(2 * 3 * 3, 2, 3).is_err());
        assert!(check_pixels(2 * 3 * 4 + 1, 2, 3).is_err());
        assert!(check_pixels(0, 0, 3).is_err());
        assert!(check_pixels(0, 3, 0).is_err());
        assert!(check_pixels(usize::MAX, u32::MAX, u32::MAX).is_err());
    }

    #[test]
    fn lines_are_trimmed_and_blank_ones_left_out() {
        let lines = ["  Milk ", "", "   ", "eggs\t"].map(String::from);
        assert_eq!(join_lines(lines), "Milk\neggs");
        assert_eq!(join_lines(Vec::<String>::new()), "");
    }

    #[test]
    fn negative_dimensions_are_refused() {
        assert_eq!(dimension(-1), None);
        assert_eq!(dimension(2048), Some(2048));
    }

    #[test]
    fn the_characters_are_the_lines_of_the_dictionary() {
        assert_eq!(character_list("a\nß\r\n€\n"), ["a", "ß", "€"]);
    }

    /// The box threshold sits in `post_detection`, RustO 0.4's place for it.
    #[test]
    fn spatial_text_with_the_lower_box_threshold() {
        let options = options();
        assert_eq!(options.output, OutputGranularity::Spatial);
        assert!(options.detection.is_none());
        let postprocess = options.post_detection.unwrap();
        assert_eq!(postprocess.box_threshold, Some(0.3));
        assert_eq!(postprocess.threshold, None);
    }

    /// testdata/rust-book.jpg is copied unchanged from the examples of
    /// the ocrs 0.13.1 crate.
    #[test]
    fn the_bundled_models_read_a_photographed_page() {
        let text = read("rust-book.jpg");
        assert!(text.contains("THE RUST\nPROGRAMMING\nLANGUAGE"), "{text}");
        assert!(text
            .lines()
            .all(|line| line == line.trim() && !line.is_empty()));
    }

    /// testdata/german-receipt.jpg is rendered for #118 in Courier
    /// Prime; ocrs wrote "?" and "E" for its letters.
    #[test]
    fn german_letters_and_the_euro_sign_are_read() {
        let text = read("german-receipt.jpg");
        assert!(text.contains("Bäckerei Müller GmbH"), "{text}");
        assert!(text.contains("Hauptstraße 7, 80331 München"), "{text}");
        assert!(text.contains("für"), "{text}");
        // A price stays on the line of its item.
        assert!(
            text.lines()
                .any(|line| line.starts_with("Käsekuchen") && line.ends_with("3,90 €")),
            "{text}"
        );
    }

    /// testdata/curved-page.jpg is the page of the RustO issue on lines
    /// lost on curved pages (#118): with RustO's own box threshold of 0.6
    /// seven of its twelve lines are gone.
    #[test]
    fn every_line_of_a_curved_page_is_read() {
        let text = read("curved-page.jpg");
        assert_eq!(text.lines().count(), 12, "{text}");
        for (line, part) in text.lines().zip([
            "Alice was",
            "RUN_EXAMPLE 3",
            "once or twice",
            "book her",
            "thought",
            "considering in her own mind",
            "queue full",
            "BoundedBuffer",
            "previously reported",
            "rabbit/Watch",
            "daisy-chain",
            "picking the daisies",
        ]) {
            assert!(line.contains(part), "{part}: {text}");
        }
    }

    #[test]
    fn a_blank_picture_has_no_text() {
        let white = vec![255u8; 64 * 48 * 4];
        assert_eq!(reader().read(&white, 64, 48), Ok(String::new()));
    }

    #[test]
    fn pixels_that_do_not_fit_are_not_read() {
        assert!(reader().read(&[0; 10], 64, 48).is_err());
    }

    /// The iPhone's C functions (#239), with their pointers as Swift
    /// hands them in.
    #[expect(
        unsafe_code,
        reason = "calls the C functions with pointers as Swift hands them in"
    )]
    mod ios_ffi {
        use super::*;
        use crate::ios::*;
        use std::ffi::CStr;

        /// A reader opened through the C function, or null.
        fn open(detection: &[u8], recognition: &[u8], characters: &[u8]) -> *mut Reader {
            // SAFETY: each slice is alive and its length is its own.
            unsafe {
                obf_ocr_open(
                    detection.as_ptr(),
                    detection.len(),
                    recognition.as_ptr(),
                    recognition.len(),
                    characters.as_ptr(),
                    characters.len(),
                )
            }
        }

        /// The text read through the C function, freed with it; None for
        /// null.
        fn read(reader: *mut Reader, rgba: &[u8], width: u32, height: u32) -> Option<String> {
            // SAFETY: reader is open or null, rgba is alive.
            let text = unsafe { obf_ocr_read(reader, rgba.as_ptr(), rgba.len(), width, height) };
            if text.is_null() {
                return None;
            }
            // SAFETY: a non-null text is a NUL-terminated string from
            // obf_ocr_read, freed once right after it is copied.
            unsafe {
                let copy = CStr::from_ptr(text).to_str().unwrap().to_string();
                obf_ocr_free_text(text);
                Some(copy)
            }
        }

        #[test]
        fn the_bundled_models_read_a_photo_through_the_c_functions() {
            let reader = open(
                &bundled("det.rten"),
                &bundled("rec.rten"),
                &bundled("dict.txt"),
            );
            assert!(!reader.is_null());
            let photo = image::open(root().join("testdata/german-receipt.jpg"))
                .unwrap()
                .into_rgba8();
            let (width, height) = photo.dimensions();
            let text = read(reader, photo.as_raw(), width, height).unwrap();
            assert!(text.contains("Bäckerei Müller GmbH"), "{text}");
            let white = vec![255u8; 64 * 48 * 4];
            assert_eq!(read(reader, &white, 64, 48).as_deref(), Some(""));
            assert_eq!(read(reader, &white, 64, 47), None);
            // SAFETY: opened above and not used again.
            unsafe { obf_ocr_close(reader) };
        }

        #[test]
        fn models_that_do_not_load_give_no_reader() {
            assert!(open(b"no model", b"no model", b"a\nb").is_null());
            let characters = [0xff, 0xfe];
            assert!(open(&bundled("det.rten"), &bundled("rec.rten"), &characters).is_null());
            // SAFETY: null pointers with zero lengths, as allowed.
            let empty = unsafe { obf_ocr_open(ptr::null(), 0, ptr::null(), 0, ptr::null(), 0) };
            assert!(empty.is_null());
        }

        #[test]
        fn null_is_nothing_to_read_or_free() {
            assert_eq!(read(ptr::null_mut(), &[0; 4], 1, 1), None);
            // SAFETY: null is ignored by both.
            unsafe {
                obf_ocr_free_text(ptr::null_mut());
                obf_ocr_close(ptr::null_mut());
            }
        }
    }
}
