use super::*;

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// A tone of `hz` at `level` for `seconds`.
fn tone(hz: f64, level: f32, seconds: f64) -> Vec<f32> {
    (0..(seconds * f64::from(RATE)) as usize)
        .map(|i| {
            level * (2.0 * std::f64::consts::PI * hz * i as f64 / f64::from(RATE)).sin() as f32
        })
        .collect()
}

/// The samples `m4a` decodes to through the desktop's player, with its
/// channels and rate.
fn decoded(m4a: Vec<u8>) -> Result<(Vec<f32>, u16, u32), Box<dyn std::error::Error>> {
    let source = crate::media::playable(m4a).ok_or("does not decode")?;
    let channels = rodio::Source::channels(&source).get();
    let rate = rodio::Source::sample_rate(&source).get();
    Ok((source.collect(), channels, rate))
}

#[test]
fn the_fast_transform_is_the_cosine_sum() {
    let mut seed = 7u32;
    let block: Vec<f32> = (0..2 * FRAME)
        .map(|_| {
            seed = seed.wrapping_mul(1_664_525).wrapping_add(1_013_904_223);
            (seed >> 8) as f32 / (1u32 << 24) as f32 - 0.5
        })
        .collect();
    let fast = Mdct::new().transform(&block);
    let m = FRAME as f64;
    for k in [0, 1, 2, 100, 511, 512, 1000, 1023] {
        let direct: f64 = block
            .iter()
            .enumerate()
            .map(|(n, z)| {
                f64::from(*z)
                    * (std::f64::consts::PI / m * (n as f64 + 0.5 + m / 2.0) * (k as f64 + 0.5))
                        .cos()
            })
            .sum::<f64>()
            * 2.0;
        assert!(
            (fast[k] - direct).abs() < 1e-6,
            "{k}: {} against {direct}",
            fast[k]
        );
    }
}

#[test]
fn a_tone_plays_back_as_itself() -> TestResult {
    let sound = tone(440.0, 0.5, 1.0);
    let m4a = encode(&sound);
    assert_eq!(&m4a[4..8], b"ftyp");
    // About 64 kbit/s.
    assert!(m4a.len() < 64_000 / 8 * 12 / 10, "{} bytes", m4a.len());
    let (out, channels, rate) = decoded(m4a)?;
    assert_eq!((channels, rate), (1, RATE));
    assert_eq!(out.len(), frame_count(sound.len()) * FRAME);
    // One frame of the start before the sound.
    let heard = &out[FRAME..FRAME + sound.len()];
    let noise: f64 = heard
        .iter()
        .zip(&sound)
        .map(|(a, b)| f64::from(a - b).powi(2))
        .sum();
    let signal: f64 = sound.iter().map(|s| f64::from(*s).powi(2)).sum();
    let snr = 10.0 * (signal / noise).log10();
    assert!(snr > 20.0, "{snr} dB");
    Ok(())
}

#[test]
fn a_voice_like_sound_keeps_its_loudness() -> TestResult {
    // Three tones at once, rising and falling, as a voice holds many.
    let a = tone(220.0, 0.3, 2.0);
    let b = tone(1_250.0, 0.2, 2.0);
    let c = tone(3_100.0, 0.1, 2.0);
    let sound: Vec<f32> = (0..a.len())
        .map(|i| (a[i] + b[i] + c[i]) * (i as f32 / a.len() as f32 * 6.0).sin().abs())
        .collect();
    let (out, _, _) = decoded(encode(&sound))?;
    let heard = &out[FRAME..FRAME + sound.len()];
    let noise: f64 = heard
        .iter()
        .zip(&sound)
        .map(|(a, b)| f64::from(a - b).powi(2))
        .sum();
    let signal: f64 = sound.iter().map(|s| f64::from(*s).powi(2)).sum();
    let snr = 10.0 * (signal / noise).log10();
    assert!(snr > 12.0, "{snr} dB");
    Ok(())
}

#[test]
fn silence_and_nothing_are_files_too() -> TestResult {
    let (out, _, _) = decoded(encode(&[]))?;
    assert_eq!(out.len(), FRAME);
    let (out, _, _) = decoded(encode(&vec![0.0; 5000]))?;
    assert!(out.iter().all(|s| s.abs() < 1e-3));
    Ok(())
}

#[test]
fn the_length_counts_the_start_and_the_end() {
    assert_eq!(frame_count(0), 1);
    assert_eq!(frame_count(1), 2);
    assert_eq!(frame_count(FRAME), 2);
    assert_eq!(frame_count(FRAME + 1), 3);
    // 29.9 s of sound lasts under 30 s as a file.
    assert!(duration_ms((29.9 * f64::from(RATE)) as usize) < 30_000);
    assert!(duration_ms(30 * RATE as usize) >= 30_000);
}
