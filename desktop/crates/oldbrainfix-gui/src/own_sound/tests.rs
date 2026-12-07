use super::*;

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// `seconds` of 440 Hz at 16 kHz, as a WAV file.
fn tone_wav(seconds: f64) -> Vec<u8> {
    let rate = f64::from(crate::media::SAMPLE_RATE);
    let samples: Vec<f32> = (0..(seconds * rate) as usize)
        .map(|i| 0.5 * (std::f64::consts::TAU * 440.0 * i as f64 / rate).sin() as f32)
        .collect();
    crate::media::wav(&samples)
}

#[test]
fn a_short_tone_converts_and_plays_back() -> TestResult {
    let made = convert(tone_wav(0.5)).map_err(|r| format!("{r:?}"))?;
    assert!(oldbrainfix_core::routines::is_iso_media(&made.bytes));
    // Half a second, the encoder's start and end frames with it.
    assert!((500..600).contains(&made.ms), "{}", made.ms);
    let source = crate::media::playable(made.bytes).ok_or("does not decode")?;
    assert_eq!(rodio::Source::channels(&source).get(), 1);
    assert_eq!(rodio::Source::sample_rate(&source).get(), aac::RATE);
    let samples: Vec<f32> = source.collect();
    let loudest = samples.iter().fold(0f32, |m, s| m.max(s.abs()));
    assert!(loudest > 0.3, "{loudest}");
    Ok(())
}

#[test]
fn a_sound_of_thirty_seconds_or_more_is_refused_with_its_length() {
    match convert(tone_wav(31.0)) {
        Err(Refusal::TooLong { ms }) => assert!((31_000..31_200).contains(&ms), "{ms}"),
        other => panic!("{other:?}"),
    }
    // Just under the limit with the encoder's frames is too long too.
    assert!(matches!(
        convert(tone_wav(29.99)),
        Err(Refusal::TooLong { .. })
    ));
}

#[test]
fn a_recording_is_cut_where_it_stops_by_itself() -> TestResult {
    let made = convert_recording(tone_wav(31.0)).map_err(|r| format!("{r:?}"))?;
    assert!((29_500..30_000).contains(&made.ms), "{}", made.ms);
    Ok(())
}

#[test]
fn what_holds_no_sound_is_refused() {
    assert_eq!(
        convert(b"not a sound at all".to_vec()),
        Err(Refusal::NoSound)
    );
    assert_eq!(convert(crate::media::wav(&[])), Err(Refusal::NoSound));
    assert_eq!(
        convert(crate::media::wav(&[0.0; 1600])),
        Err(Refusal::NoSound)
    );
}

#[test]
fn the_length_reads_as_minutes_and_seconds() {
    assert_eq!(length_text(4_200), "0:04");
    assert_eq!(length_text(29_990), "0:29");
    assert_eq!(length_text(42_000), "0:42");
    assert_eq!(length_text(300), "0:01");
    assert_eq!(length_text(0), "0:00");
}

#[test]
fn a_conversion_beside_the_window_is_taken_once() {
    let converting = Converting::start(Some("Pills.wav".into()), None, || convert(tone_wav(0.2)));
    let started = std::time::Instant::now();
    let made = loop {
        if let Some(made) = converting.take() {
            break made;
        }
        assert!(started.elapsed() < Duration::from_secs(30));
        std::thread::sleep(Duration::from_millis(10));
    };
    assert!(made.is_ok());
    assert!(converting.take().is_none());
    assert_eq!(converting.name.as_deref(), Some("Pills.wav"));
}
