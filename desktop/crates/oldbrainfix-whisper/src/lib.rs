//! Transcripts for the Old Brain Fix desktop (ADR 0007): Whisper from the
//! whisper.cpp submodule the phone builds too, built unchanged and reached
//! through the small C bridge in `native/`, in English or German as on
//! the phone, led in with the prompt for the language it hears; the
//! speech model it needs, fetched from the phone's mirror
//! and checked against the phone's checksum ([`model`]); and voice
//! recordings decoded as Whisper hears them, the phone's AAC `.m4a` and
//! the desktop's WAV alike, and the sound files made into voice Notes:
//! MP3, Ogg Vorbis and Ogg Opus, as messengers send voice messages
//! ([`decode`]).

// The FFI to the whisper.cpp bridge is the crate's one unsafe code (#229):
// allowed here, in this module only, with a `// SAFETY:` reason on each
// block; `model` stays under the workspace's deny.
#![allow(unsafe_code)]

use std::ffi::{CStr, CString, c_char, c_int, c_void};
use std::path::Path;

use opus_decoder::OpusDecoder;
use symphonia::core::codecs::audio::well_known::CODEC_ID_OPUS;
use symphonia::core::codecs::audio::{AudioDecoder, AudioDecoderOptions, CODEC_ID_NULL_AUDIO};
use symphonia::core::errors::Error as DecodeError;
use symphonia::core::formats::probe::Hint;
use symphonia::core::formats::{FormatOptions, FormatReader};
use symphonia::core::io::MediaSourceStream;
use symphonia::core::meta::MetadataOptions;

#[deny(unsafe_code)]
pub mod model;

// SAFETY: the declarations match the bridge's `native/` C signatures; each
// call states below what it relies on.
unsafe extern "C" {
    fn obf_whisper_open(path: *const c_char) -> *mut c_void;
    fn obf_whisper_transcribe(
        ctx: *mut c_void,
        samples: *const f32,
        count: c_int,
        threads: c_int,
        english: *const c_char,
        german: *const c_char,
    ) -> *mut c_char;
    fn obf_whisper_free_text(text: *mut c_char);
    fn obf_whisper_close(ctx: *mut c_void);
}

/// What Whisper is led in with (its initial prompt), by the language it
/// hears; an empty one leads in nothing. The core's `TranscriptPrompts`
/// makes them.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Prompts {
    pub english: String,
    pub german: String,
}

/// `text` as a C string; a NUL inside it, which no name should hold, is
/// left out.
fn c_text(text: &str) -> CString {
    CString::new(text.replace('\0', "")).unwrap_or_default()
}

/// Whisper's own rate: 16 kHz.
pub const WHISPER_RATE: u32 = 16_000;

/// A loaded speech model. Used from one thread at a time; dropping it
/// lets the model's memory go.
pub struct Whisper {
    ctx: *mut c_void,
}

// SAFETY: a whisper context belongs to no thread; `&mut self` on every
// use keeps it to one thread at a time.
unsafe impl Send for Whisper {}

impl Whisper {
    /// The model in the file at `path`, or `None` when it cannot be
    /// loaded.
    pub fn open(path: &Path) -> Option<Whisper> {
        let path = CString::new(path.to_str()?).ok()?;
        // SAFETY: a valid C string; the bridge answers null on failure.
        let ctx = unsafe { obf_whisper_open(path.as_ptr()) };
        (!ctx.is_null()).then_some(Whisper { ctx })
    }

    /// The words in `samples`, 16 kHz mono from -1 to 1, in English or
    /// German, trimmed; `None` when they could not be transcribed.
    /// Whisper is led in with `prompts`, the one in the language it hears.
    pub fn transcribe(
        &mut self,
        samples: &[f32],
        threads: usize,
        prompts: &Prompts,
    ) -> Option<String> {
        let count = c_int::try_from(samples.len()).ok()?;
        let threads = c_int::try_from(threads).unwrap_or(1);
        let english = c_text(&prompts.english);
        let german = c_text(&prompts.german);
        // SAFETY: `ctx` is a live context, `samples` holds `count` floats,
        // and both prompts are C strings that live until the call returns.
        let text = unsafe {
            obf_whisper_transcribe(
                self.ctx,
                samples.as_ptr(),
                count,
                threads,
                english.as_ptr(),
                german.as_ptr(),
            )
        };
        if text.is_null() {
            return None;
        }
        // SAFETY: the bridge answers a NUL-terminated string it malloc'd.
        let out = unsafe { CStr::from_ptr(text) }
            .to_string_lossy()
            .trim()
            .to_string();
        // SAFETY: freed once, by the bridge that allocated it.
        unsafe { obf_whisper_free_text(text) };
        Some(out)
    }
}

impl Drop for Whisper {
    fn drop(&mut self) {
        // SAFETY: `ctx` came from `obf_whisper_open` and is freed once.
        unsafe { obf_whisper_close(self.ctx) };
    }
}

/// How many threads Whisper gets on `cores` cores: one is left for the
/// app, at most four, as on the phone.
pub fn threads_for(cores: usize) -> usize {
    cores.saturating_sub(1).clamp(1, 4)
}

/// The voice recording `bytes` as Whisper hears it: 16 kHz mono samples
/// from -1 to 1; `None` when it cannot be read. AAC in MPEG-4, as the
/// phone records, WAV, as the desktop records, and the sound files
/// made into voice Notes ([`pcm`]) are all read.
pub fn decode(bytes: Vec<u8>) -> Option<Vec<f32>> {
    let pcm = pcm(bytes)?;
    Some(to_whisper(&pcm.samples, pcm.channels, pcm.rate))
}

/// A sound file's samples as it holds them: interleaved, from -1 to 1.
#[derive(Debug, Clone, PartialEq)]
pub struct Pcm {
    pub samples: Vec<f32>,
    pub channels: usize,
    pub rate: u32,
}

/// Why a sound file cannot be decoded here, as the phone tells it
/// (Speech.kt).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Problem {
    /// No sound found: not a sound file, or a damaged one.
    Unreadable,
    /// A format this computer has no decoder for.
    Unsupported,
}

/// The rate Opus decodes at: its own, whatever rate the sound was
/// recorded at.
const OPUS_RATE: u32 = 48_000;

/// What decodes a sound file's track: symphonia, or the Opus decoder
/// for Ogg Opus, which symphonia only unpacks.
enum Sound {
    Symphonia(Box<dyn AudioDecoder>),
    Opus {
        decoder: Box<OpusDecoder>,
        channels: usize,
        /// The samples at the start that only prime the decoder (the
        /// pre-skip), of all channels.
        skip: usize,
    },
}

/// A sound file opened for decoding.
struct Opened {
    format: Box<dyn FormatReader>,
    track_id: u32,
    sound: Sound,
    rate: Option<u32>,
    channels: Option<usize>,
}

/// The sound file `bytes` opened, its first track with sound ready to
/// decode; why not when it cannot be. Decodes nothing yet.
fn open(bytes: Vec<u8>) -> Result<Opened, Problem> {
    let source = MediaSourceStream::new(Box::new(std::io::Cursor::new(bytes)), Default::default());
    let format = symphonia::default::get_probe()
        .probe(
            &Hint::new(),
            source,
            FormatOptions::default(),
            MetadataOptions::default(),
        )
        .map_err(|_| Problem::Unreadable)?;
    let (track, params) = format
        .tracks()
        .iter()
        .find_map(|t| {
            let params = t.codec_params.as_ref()?.audio()?;
            (params.codec != CODEC_ID_NULL_AUDIO).then_some((t, params))
        })
        .ok_or(Problem::Unreadable)?;
    let track_id = track.id;
    let (sound, rate, channels) = if params.codec == CODEC_ID_OPUS {
        let channels = opus_channels(params.extra_data.as_deref()).ok_or(Problem::Unsupported)?;
        let decoder = OpusDecoder::new(OPUS_RATE, channels).map_err(|_| Problem::Unsupported)?;
        let decoder = Box::new(decoder);
        let skip = (track.delay.unwrap_or(0) as usize).saturating_mul(channels);
        let sound = Sound::Opus {
            decoder,
            channels,
            skip,
        };
        (sound, Some(OPUS_RATE), Some(channels))
    } else {
        // Every sample as it was decoded, the encoder's delay and padding
        // too, as symphonia 0.5 gave them: 0.6 trims them by default.
        let decoder = symphonia::default::get_codecs()
            .make_audio_decoder(params, &AudioDecoderOptions::default().gapless(false))
            .map_err(|_| Problem::Unsupported)?;
        let channels = params.channels.as_ref().map(|c| c.count());
        (Sound::Symphonia(decoder), params.sample_rate, channels)
    };
    Ok(Opened {
        format,
        track_id,
        sound,
        rate,
        channels,
    })
}

/// The channels of the Ogg Opus stream whose identification header
/// (`OpusHead`, RFC 7845) is `head`: one or two, in one stream; `None`
/// for more, which this decoder does not take.
fn opus_channels(head: Option<&[u8]>) -> Option<usize> {
    let head = head?;
    if head.get(..8) != Some(b"OpusHead".as_slice()) {
        return None;
    }
    let (channels, family) = (usize::from(*head.get(9)?), *head.get(18)?);
    ((family == 0 || family == 1) && (1..=2).contains(&channels)).then_some(channels)
}

/// Why the sound file `bytes` cannot be decoded here, or `None` when it
/// can, as the phone tells it: only opens the decoder, decodes nothing.
pub fn problem(bytes: &[u8]) -> Option<Problem> {
    open(bytes.to_vec()).err()
}

/// The sound file `bytes` decoded: AAC in MPEG-4, WAV, MP3, Ogg Vorbis
/// and Ogg Opus; `None` when it cannot be read. A damaged packet is
/// skipped, as players do.
pub fn pcm(bytes: Vec<u8>) -> Option<Pcm> {
    let Opened {
        mut format,
        track_id,
        mut sound,
        mut rate,
        mut channels,
    } = open(bytes).ok()?;
    let mut samples: Vec<f32> = Vec::new();
    let mut opus = Vec::new();
    loop {
        let packet = match format.next_packet() {
            Ok(Some(packet)) => packet,
            Ok(None) => break,
            Err(DecodeError::IoError(e)) if e.kind() == std::io::ErrorKind::UnexpectedEof => break,
            Err(_) => return None,
        };
        if packet.track_id != track_id {
            continue;
        }
        match &mut sound {
            Sound::Symphonia(decoder) => match decoder.decode(&packet) {
                Ok(decoded) => {
                    // What comes out may differ from what went in.
                    let spec = decoded.spec();
                    rate = Some(spec.rate());
                    channels = Some(spec.channels().count());
                    let mut buffer: Vec<f32> = Vec::new();
                    decoded.copy_to_vec_interleaved(&mut buffer);
                    samples.extend_from_slice(&buffer);
                }
                Err(DecodeError::DecodeError(_)) => continue,
                Err(_) => return None,
            },
            Sound::Opus {
                decoder, channels, ..
            } => {
                opus.resize(
                    decoder
                        .max_frame_size_per_channel()
                        .saturating_mul(*channels),
                    0.0,
                );
                if let Ok(frames) = decoder.decode_float(&packet.data, &mut opus, false) {
                    let decoded = opus
                        .get(..frames.saturating_mul(*channels))
                        .unwrap_or(&opus);
                    samples.extend_from_slice(decoded);
                }
            }
        }
    }
    if let Sound::Opus { skip, .. } = sound {
        // Nothing decoded is no sound.
        if samples.is_empty() {
            return None;
        }
        samples.drain(..skip.min(samples.len()));
    }
    Some(Pcm {
        samples,
        channels: channels?,
        rate: rate?,
    })
}

/// `interleaved` samples of `channels` channels at `rate` as Whisper
/// wants them: mono, the channels averaged, at 16 kHz. A recording
/// already so comes back as it is.
pub fn to_whisper(interleaved: &[f32], channels: usize, rate: u32) -> Vec<f32> {
    resample(&downmix(interleaved, channels), rate, WHISPER_RATE)
}

/// The average of the `channels` channels of `interleaved`; a cut-off
/// last frame is dropped.
pub fn downmix(interleaved: &[f32], channels: usize) -> Vec<f32> {
    if channels <= 1 {
        return interleaved.to_vec();
    }
    interleaved
        .chunks_exact(channels)
        .map(|frame| frame.iter().sum::<f32>() / channels as f32)
        .collect()
}

/// `samples` at `from` Hz linearly interpolated to `to` Hz.
pub fn resample(samples: &[f32], from: u32, to: u32) -> Vec<f32> {
    if from == to || samples.is_empty() || from == 0 {
        return samples.to_vec();
    }
    let count = (samples.len() as u64)
        .saturating_mul(u64::from(to))
        .checked_div(u64::from(from))
        .unwrap_or_default() as usize;
    let step = f64::from(from) / f64::from(to);
    let last = samples.len().saturating_sub(1);
    // `left` and `right` are clamped to `last`, so both are always found
    // and no sample is left out.
    (0..count)
        .filter_map(|i| {
            let at = i as f64 * step;
            let left = (at as usize).min(last);
            let right = left.saturating_add(1).min(last);
            let part = (at - left as f64) as f32;
            let (&l, &r) = (samples.get(left)?, samples.get(right)?);
            Some(l + (r - l) * part)
        })
        .collect()
}

#[cfg(test)]
mod tests;
