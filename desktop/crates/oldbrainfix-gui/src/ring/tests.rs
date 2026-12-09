// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use super::*;

type TestResult = Result<(), Box<dyn std::error::Error>>;

#[test]
fn the_own_chime_rings_until_a_playable_file_is_chosen() -> TestResult {
    assert!(plays(OWN_SOUND));
    assert_eq!(alarm_sound(None), (Cow::Borrowed(OWN_SOUND), Rung::Own));
    let dir = tempfile::tempdir()?;
    let gone = dir.path().join("gone.wav");
    assert_eq!(alarm_sound(gone.to_str()).1, Rung::Own);
    let broken = dir.path().join("broken.mp3");
    std::fs::write(&broken, b"not a sound at all")?;
    assert_eq!(alarm_sound(broken.to_str()).1, Rung::Own);
    // A WAV with nothing in it would ring silently.
    let empty = dir.path().join("empty.wav");
    std::fs::write(&empty, silent_wav())?;
    assert_eq!(alarm_sound(empty.to_str()).1, Rung::Own);
    let bell = dir.path().join("bell.wav");
    let tone = tone_wav();
    std::fs::write(&bell, &tone)?;
    let (sound, rung) = alarm_sound(bell.to_str());
    assert_eq!(rung, Rung::Chosen);
    assert_eq!(sound.as_ref(), tone.as_slice());
    Ok(())
}

#[test]
fn every_shipped_sound_plays_and_a_name_not_known_rings_the_chime() {
    // obf-1256: each of the six has bytes that play, chime the own one.
    for name in oldbrainfix_core::routines::SHIPPED_SOUNDS {
        let bytes = shipped_sound(name).unwrap_or_else(|| panic!("no {name}"));
        assert!(plays(bytes), "{name} plays");
        let planned = format!("{SHIPPED_SOUND_PREFIX}{name}");
        assert_eq!(
            alarm_sound(Some(&planned)),
            (Cow::Borrowed(bytes), Rung::Shipped)
        );
    }
    assert_eq!(shipped_sound("chime"), Some(OWN_SOUND));
    // The five beside it are sounds of their own.
    let others: std::collections::BTreeSet<&[u8]> =
        ["bell", "marimba", "pulse", "rising", "urgent"]
            .into_iter()
            .filter_map(shipped_sound)
            .collect();
    assert_eq!(others.len(), 5);
    assert!(!others.contains(OWN_SOUND));
    // A later version's name rings the own chime, never a file of that
    // name, nor nothing.
    assert_eq!(shipped_sound("harp"), None);
    assert_eq!(
        alarm_sound(Some("shipped:harp")),
        (Cow::Borrowed(OWN_SOUND), Rung::Own)
    );
    assert_eq!(alarm_sound(Some("shipped:")).1, Rung::Own);
}

#[test]
fn a_recording_ringer_keeps_what_rang() {
    let ringer = RecordingRinger::default();
    let mut boxed: Box<dyn Ringer> = Box::new(ringer.clone());
    boxed.ring(Cow::Borrowed(OWN_SOUND));
    assert_eq!(ringer.take(), [OWN_SOUND.to_vec()]);
    assert!(ringer.take().is_empty());
}

/// A mono 16-bit WAV of `samples`.
fn wav(samples: &[i16]) -> Vec<u8> {
    let data = (samples.len() * 2) as u32;
    let mut out = Vec::new();
    out.extend_from_slice(b"RIFF");
    out.extend_from_slice(&(36 + data).to_le_bytes());
    out.extend_from_slice(b"WAVEfmt ");
    out.extend_from_slice(&16u32.to_le_bytes());
    out.extend_from_slice(&1u16.to_le_bytes());
    out.extend_from_slice(&1u16.to_le_bytes());
    out.extend_from_slice(&8000u32.to_le_bytes());
    out.extend_from_slice(&16000u32.to_le_bytes());
    out.extend_from_slice(&2u16.to_le_bytes());
    out.extend_from_slice(&16u16.to_le_bytes());
    out.extend_from_slice(b"data");
    out.extend_from_slice(&data.to_le_bytes());
    for sample in samples {
        out.extend_from_slice(&sample.to_le_bytes());
    }
    out
}

fn silent_wav() -> Vec<u8> {
    wav(&[])
}

/// A tenth of a second of 440 Hz.
fn tone_wav() -> Vec<u8> {
    let samples: Vec<i16> = (0..800)
        .map(|i| ((i as f32 * 440.0 * std::f32::consts::TAU / 8000.0).sin() * 8000.0) as i16)
        .collect();
    wav(&samples)
}

#[test]
fn a_sound_of_ones_own_rings_its_bytes_or_the_chime() {
    // obf-1258: the bytes the store holds for the hash, when they play.
    let hash = "a".repeat(64);
    let planned = format!("own:{hash}");
    let samples: Vec<f32> = (0..22_050)
        .map(|i| 0.5 * (i as f32 * 440.0 * std::f32::consts::TAU / 44_100.0).sin())
        .collect();
    let tone = crate::aac::encode(&samples);
    let held = tone.clone();
    let sounds = move |h: &str| (h == "a".repeat(64)).then(|| held.clone());
    assert_eq!(
        planned_sound(Some(&planned), &sounds),
        (Cow::Owned(tone), Rung::OwnSound)
    );
    // Missing, broken or malformed: the own chime, never nothing.
    let none = |_: &str| None;
    assert_eq!(
        planned_sound(Some(&planned), &none),
        (Cow::Borrowed(OWN_SOUND), Rung::Own)
    );
    let broken = |_: &str| Some(b"not a sound at all".to_vec());
    assert_eq!(planned_sound(Some(&planned), &broken).1, Rung::Own);
    assert_eq!(planned_sound(Some("own:xyz"), &sounds).1, Rung::Own);
    // A WAV, which no Device keeps as a sound of one's own, rings the chime.
    let wav = |_: &str| Some(tone_wav());
    assert_eq!(planned_sound(Some(&planned), &wav).1, Rung::Own);
    // Everything else as before.
    assert_eq!(planned_sound(Some("shipped:bell"), &none).1, Rung::Shipped);
    assert_eq!(planned_sound(None, &none).1, Rung::Own);
}
