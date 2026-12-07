//! A sound of one's own for a Routine's Ring (obf-1258, ADR 0086): a
//! file picked or a recording made in the Routine editor, made what the
//! phone keeps too: mono at 44.1 kHz, AAC in `.m4a` ([`crate::aac`]),
//! under 30 seconds. Anything the desktop plays converts
//! ([`crate::media::playable`]); what lasts 30 seconds or more, or holds
//! no sound, is refused with the reason. A recording stops by itself at
//! [`RECORD_LIMIT`] and is cut there, so a late frame never makes it too
//! long. Converting takes about a second for 30 seconds, so it runs on a
//! thread of its own ([`Converting`]).

use std::sync::Arc;
use std::time::Duration;

use oldbrainfix_core::routines::OWN_SOUND_MAX_MS;
use parking_lot::Mutex;

use crate::aac;

/// How long a recording runs at most before it stops by itself.
pub const RECORD_LIMIT: Duration = Duration::from_millis(29_500);

/// A sound converted, ready for [`oldbrainfix_core::Routines::set_own_sound`].
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Made {
    /// The `.m4a` file.
    pub bytes: Vec<u8>,
    /// How long it lasts, in milliseconds.
    pub ms: i64,
}

/// Why a sound is not taken.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Refusal {
    /// It lasts `ms` milliseconds, 30 seconds or more.
    TooLong { ms: u64 },
    /// Nothing the desktop decodes, or nothing but silence in it.
    NoSound,
}

/// The file `bytes` as a sound of one's own, or why not.
pub fn convert(bytes: Vec<u8>) -> Result<Made, Refusal> {
    convert_cut(bytes, None)
}

/// The recording `bytes`, cut at [`RECORD_LIMIT`], as a sound of one's
/// own, or why not.
pub fn convert_recording(bytes: Vec<u8>) -> Result<Made, Refusal> {
    convert_cut(bytes, Some(RECORD_LIMIT))
}

/// `bytes` decoded, mixed to mono, resampled to [`aac::RATE`] and
/// encoded, cut at `cut` when given. Samples past the limit are counted,
/// never kept, so a long file tells its length without filling memory.
fn convert_cut(bytes: Vec<u8>, cut: Option<Duration>) -> Result<Made, Refusal> {
    let source = crate::media::playable(bytes).ok_or(Refusal::NoSound)?;
    let channels = usize::from(rodio::Source::channels(&source).get());
    let rate = rodio::Source::sample_rate(&source).get();
    // Frames kept: up to the cut, else a little past the limit.
    let keep_ms = cut.map_or((OWN_SOUND_MAX_MS as u64).saturating_add(1000), |c| {
        c.as_millis() as u64
    });
    let keep = (keep_ms.saturating_mul(u64::from(rate)) / 1000) as usize;
    let mut mono = Vec::with_capacity(keep.min(rate as usize * 31));
    let mut frames = 0usize;
    let mut sum = 0f32;
    let mut in_frame = 0usize;
    for sample in source {
        sum += sample;
        in_frame = in_frame.saturating_add(1);
        if in_frame == channels {
            if frames < keep {
                mono.push(sum / channels as f32);
            }
            frames = frames.saturating_add(1);
            sum = 0.0;
            in_frame = 0;
        }
    }
    let frames = if cut.is_some() {
        frames.min(keep)
    } else {
        frames
    };
    let out = resampled_len(frames, rate);
    // The file's length, the encoder's frame before and after included,
    // must stay under the limit; the length told and kept is the sound's
    // own, as the phone counts it.
    let ms = (out as u64)
        .saturating_mul(1000)
        .checked_div(u64::from(aac::RATE))
        .unwrap_or_default();
    if aac::duration_ms(out) >= OWN_SOUND_MAX_MS as u64 {
        return Err(Refusal::TooLong { ms });
    }
    if mono.iter().all(|s| *s == 0.0) {
        return Err(Refusal::NoSound);
    }
    let samples = resample(&mono, rate);
    Ok(Made {
        bytes: aac::encode(&samples),
        ms: ms as i64,
    })
}

/// How many samples at [`aac::RATE`] `frames` at `rate` become.
fn resampled_len(frames: usize, rate: u32) -> usize {
    if rate == 0 {
        return 0;
    }
    ((frames as u64)
        .saturating_mul(u64::from(aac::RATE))
        .div_ceil(u64::from(rate))) as usize
}

/// `samples` at `rate`, linearly resampled to [`aac::RATE`].
fn resample(samples: &[f32], rate: u32) -> Vec<f32> {
    if rate == aac::RATE || samples.is_empty() {
        return samples.to_vec();
    }
    let step = f64::from(rate) / f64::from(aac::RATE);
    let last = samples.len().saturating_sub(1);
    (0..resampled_len(samples.len(), rate))
        .map(|i| {
            let at = i as f64 * step;
            let low = (at.floor() as usize).min(last);
            let high = low.saturating_add(1).min(last);
            let part = (at - low as f64) as f32;
            let (a, b) = (
                samples.get(low).copied().unwrap_or(0.0),
                samples.get(high).copied().unwrap_or(0.0),
            );
            a + (b - a) * part
        })
        .collect()
}

/// `ms` as minutes and seconds, `0:04`: whole seconds, never more than
/// it lasts, a sound shorter than a second as `0:01`.
pub fn length_text(ms: i64) -> String {
    let seconds = if ms > 0 { (ms / 1000).max(1) } else { 0 };
    format!("{}:{:02}", seconds / 60, seconds % 60)
}

/// What a conversion came to, `None` while it runs.
type Slot = Arc<Mutex<Option<Result<Made, Refusal>>>>;

/// A conversion running on a thread of its own, for the editor to take
/// once done; a clone looks at the same one.
#[derive(Debug, Clone)]
pub struct Converting {
    slot: Slot,
    /// The name of the file picked; `None` for a recording.
    pub name: Option<String>,
}

impl Converting {
    /// Runs `convert` beside the window, waking `ctx` once done.
    pub fn start(
        name: Option<String>,
        ctx: Option<egui::Context>,
        convert: impl FnOnce() -> Result<Made, Refusal> + Send + 'static,
    ) -> Converting {
        let slot: Slot = Arc::new(Mutex::new(None));
        let done = slot.clone();
        let spawned = std::thread::Builder::new()
            .name("own sound".into())
            .spawn(move || {
                let made = convert();
                *done.lock() = Some(made);
                if let Some(ctx) = ctx {
                    ctx.request_repaint();
                }
            });
        if spawned.is_err() {
            *slot.lock() = Some(Err(Refusal::NoSound));
        }
        Converting { slot, name }
    }

    /// What it came to, once; `None` while it runs.
    pub fn take(&self) -> Option<Result<Made, Refusal>> {
        self.slot.lock().take()
    }
}

#[cfg(test)]
mod tests;
