use super::*;

fn utc_wall(utc: DateTime<Utc>) -> NaiveDateTime {
    utc.naive_utc()
}

fn now() -> DateTime<Utc> {
    oldbrainfix_core::parse_time("2026-10-24T07:30:00.000Z").unwrap_or_default()
}

#[test]
fn a_new_reminder_starts_at_the_next_full_hour() {
    let editor = RoutineEditor::new(None, true, now(), &utc_wall, Duration::minutes(10));
    assert!(editor.once());
    assert_eq!(
        editor.times,
        ClockTime::new(8, 0).into_iter().collect::<Vec<_>>()
    );
    assert_eq!(editor.start, Day::new(2026, 10, 24));
    // No Note and no text: nothing to save yet.
    assert!(!editor.can_save());
}

#[test]
fn a_new_routine_starts_every_day_all_day() {
    let editor = RoutineEditor::new(None, false, now(), &utc_wall, Duration::minutes(10));
    assert!(!editor.once());
    assert!(editor.times.is_empty());
    assert_eq!(editor.start, Day::new(2026, 10, 24));
}

#[test]
fn modes_carry_the_rule_across() {
    let mut editor = RoutineEditor::new(None, false, now(), &utc_wall, Duration::minutes(10));
    editor.kind = RepeatKind::Weekdays;
    editor.weekdays = [1, 6].into_iter().collect();
    editor.switch_mode(true);
    editor.update();
    assert_eq!(editor.rule, "FREQ=WEEKLY;BYDAY=MO,SA");
    editor.rule = "FREQ=MONTHLY;BYDAY=1MO".into();
    editor.update();
    assert!(editor.schedule().is_some());
    editor.rule = "FREQ=HOURLY".into();
    editor.update();
    assert_eq!(editor.rule_error.as_deref(), Some("HOURLY"));
    assert!(editor.schedule().is_none());
    editor.rule = "FREQ=DAILY;INTERVAL=3".into();
    editor.switch_mode(false);
    editor.update();
    assert_eq!(
        (editor.kind, editor.every, editor.unit),
        (RepeatKind::Every, 3, RepeatUnit::Days)
    );
}

#[test]
fn the_monthly_kinds_and_ends_stay_in_the_simple_mode() {
    let mut editor = RoutineEditor::new(None, false, now(), &utc_wall, Duration::minutes(10));
    for rule in [
        "FREQ=MONTHLY;INTERVAL=2;COUNT=5;BYDAY=-1FR",
        "FREQ=MONTHLY;UNTIL=20270131;BYMONTHDAY=31",
        "FREQ=WEEKLY;COUNT=8;BYDAY=MO,TH",
    ] {
        editor.advanced = true;
        editor.rule = rule.into();
        editor.update();
        editor.switch_mode(false);
        editor.update();
        assert!(!editor.advanced, "{rule}");
        let Some(rule_back) = editor.simple_rule() else {
            panic!("a rule for {rule}")
        };
        assert_eq!(rule_back.format(), rule);
    }
    assert_eq!(editor.end, RepeatEnd::Count);
    assert_eq!(editor.count, 8);
    // The last-Friday kind kept its choices while another was shown.
    editor.kind = RepeatKind::MonthWeekday;
    assert_eq!((editor.ordinal, editor.nth_weekday), (Some(-1), Some(5)));
}

#[test]
fn a_new_monthly_repeat_starts_from_the_start_day() {
    // Saturday, 24 October 2026: the fourth Saturday of its month.
    let mut editor = RoutineEditor::new(None, false, now(), &utc_wall, Duration::minutes(10));
    editor.kind = RepeatKind::MonthWeekday;
    editor.update();
    assert_eq!(
        editor.simple_rule().map(|r| r.format()).as_deref(),
        Some("FREQ=MONTHLY;BYDAY=4SA")
    );
    editor.kind = RepeatKind::MonthDay;
    editor.end = RepeatEnd::Until;
    editor.update();
    // A month after the start while no end day is chosen.
    assert_eq!(
        editor.simple_rule().map(|r| r.format()).as_deref(),
        Some("FREQ=MONTHLY;UNTIL=20261124;BYMONTHDAY=24")
    );
    // The 31st of October is a fifth weekday: the last.
    assert_eq!(RoutineEditor::ordinal_of(Day::new(2026, 10, 31)), -1);
    assert_eq!(RoutineEditor::ordinal_of(Day::new(2026, 10, 28)), 4);
}

#[test]
fn an_all_day_schedule_offers_and_keeps_whole_days_only() {
    let editor = RoutineEditor::new(None, false, now(), &utc_wall, Duration::minutes(10))
        .with_heads_ups(&[30, 1440, 30]);
    assert!(editor.times.is_empty());
    assert_eq!(editor.heads_ups, [30, 1440]);
    assert_eq!(editor.kept_heads_ups(), [1440]);
    assert_eq!(editor.heads_up_choices(), [2880, 4320, 10080]);
    assert!(!editor.changed());
    // With a time again the 30 min count once more: nothing was lost.
    let mut timed = editor.clone();
    timed.times = ClockTime::new(10, 0).into_iter().collect();
    assert_eq!(timed.kept_heads_ups(), [30, 1440]);
    assert_eq!(timed.heads_up_choices(), [5, 10, 15, 60, 120, 2880, 10080]);
}

#[test]
fn a_heads_up_added_or_removed_is_a_change() {
    let mut editor = RoutineEditor::new(None, true, now(), &utc_wall, Duration::minutes(10));
    assert!(!editor.changed());
    editor.add_heads_up(20);
    editor.add_heads_up(20);
    assert_eq!(editor.heads_ups, [20]);
    assert!(editor.changed());
    editor.heads_ups.clear();
    assert!(!editor.changed());
    assert!(!editor.locked());
    assert!(editor.clone().heads_ups_only().locked());
}

#[test]
fn a_capture_carries_its_ring_to_the_routine_made() -> oldbrainfix_core::Result<()> {
    // obf-1256: the sound picked for a Note not written yet is set once
    // it is.
    let store = Store::in_memory(Box::new(now), || {
        Ok(oldbrainfix_core::SigningKey::from_seed([1; 32]))
    })?;
    let mut editor = RoutineEditor::choose("Pills", true, now(), &utc_wall, Duration::minutes(10));
    editor.sound = Some("urgent");
    let choice = editor
        .choice()
        .ok_or(oldbrainfix_core::Error::Invalid("no choice".into()))?;
    assert_eq!(choice.sound.as_deref(), Some("urgent"));
    let note = Notes::new(&store).capture("Pills", None, None)?;
    let id = choice.spawn_from(&store, &note.id)?;
    let made = Routines::new(&store)
        .by_id(&id)?
        .ok_or(oldbrainfix_core::Error::Invalid("no Routine".into()))?;
    assert_eq!(made.sound.as_deref(), Some("urgent"));
    Ok(())
}

/// Half a second of 440 Hz, as the m4a a sound of one's own is kept as.
fn own_m4a() -> Vec<u8> {
    let tone: Vec<f32> = (0..22_050)
        .map(|i| 0.5 * (i as f32 * 440.0 * std::f32::consts::TAU / 44_100.0).sin())
        .collect();
    crate::aac::encode(&tone)
}

/// A store whose Routine "Pills" rings every day at 10:00 with the own
/// sound `Pills.m4a`: the store and the Routine.
fn pills_with_own_sound() -> oldbrainfix_core::Result<(Store, Routine)> {
    let store = Store::in_memory(Box::new(now), || {
        Ok(oldbrainfix_core::SigningKey::from_seed([1; 32]))
    })?;
    let schedule = Schedule {
        start: Day::new(2026, 10, 24),
        times: ClockTime::new(10, 0).into_iter().collect(),
        rule: Recurrence::parse("FREQ=DAILY").ok(),
    };
    let routines = Routines::new(&store);
    let id = routines.create("Pills", &schedule)?.id;
    routines.set_own_sound(&id, &own_m4a(), Some("Pills.m4a"), 500)?;
    let routine = routines
        .by_id(&id)?
        .ok_or(oldbrainfix_core::Error::Invalid("no Routine".into()))?;
    Ok((store, routine))
}

/// Waits for the conversion running to be taken in.
fn converted(editor: &mut RoutineEditor) {
    let started = std::time::Instant::now();
    while editor.own_busy() {
        assert!(started.elapsed() < std::time::Duration::from_secs(60));
        std::thread::sleep(std::time::Duration::from_millis(10));
        editor.own.take_converted();
    }
}

#[test]
fn a_routines_own_sound_shows_chosen_and_save_keeps_it() -> oldbrainfix_core::Result<()> {
    // obf-1258: `own:<hash>` is no shipped name, yet Save never lets it go.
    let (store, routine) = pills_with_own_sound()?;
    let stored = routine.sound.clone();
    assert!(stored.as_deref().is_some_and(|s| s.starts_with("own:")));
    let mut editor = RoutineEditor::edit(
        &routine,
        None,
        Day::new(2026, 10, 24),
        Duration::minutes(10),
    );
    let (own, chosen) = editor
        .own_sound()
        .ok_or(oldbrainfix_core::Error::Invalid("no own sound".into()))?;
    assert!(chosen);
    assert_eq!(own.name.as_deref(), Some("Pills.m4a"));
    assert_eq!(own.label(&L10n::new("en")), "Pills.m4a · 0:01");
    assert_eq!(editor.own_bytes(&store), Some(own_m4a()));
    assert!(!editor.changed());
    editor.save(&store)?;
    let saved = Routines::new(&store)
        .by_id(&routine.id)?
        .ok_or(oldbrainfix_core::Error::Invalid("no Routine".into()))?;
    assert_eq!(saved.sound, stored);
    assert_eq!(saved.own_sound, routine.own_sound);
    // A shipped sound chosen lets it go.
    editor.own.chosen = false;
    editor.sound = Some("bell");
    assert!(editor.changed());
    editor.save(&store)?;
    let saved = Routines::new(&store)
        .by_id(&routine.id)?
        .ok_or(oldbrainfix_core::Error::Invalid("no Routine".into()))?;
    assert_eq!(saved.sound.as_deref(), Some("bell"));
    assert_eq!(saved.own_sound, None);
    Ok(())
}

#[test]
fn a_file_picked_is_chosen_and_saved_a_long_one_refused() -> oldbrainfix_core::Result<()> {
    let (store, routine) = pills_with_own_sound()?;
    let dir = tempfile::tempdir()?;
    let tone = |seconds: f64| -> Vec<u8> {
        let rate = f64::from(crate::media::SAMPLE_RATE);
        let samples: Vec<f32> = (0..(seconds * rate) as usize)
            .map(|i| 0.5 * (std::f64::consts::TAU * 440.0 * i as f64 / rate).sin() as f32)
            .collect();
        crate::media::wav(&samples)
    };
    let long = dir.path().join("Song.wav");
    std::fs::write(&long, tone(31.0))?;
    let mut editor = RoutineEditor::edit(
        &routine,
        None,
        Day::new(2026, 10, 24),
        Duration::minutes(10),
    );
    editor.convert_file(long);
    assert!(editor.own_busy() && !editor.can_save());
    // While it converts, leaving asks rather than losing it.
    assert!(editor.changed());
    converted(&mut editor);
    let t = L10n::new("en");
    assert_eq!(
        editor.own.refused.map(|r| r.text(&t)).as_deref(),
        Some("This sound lasts 0:31. A sound of your own must be under 30 seconds.")
    );
    // The Routine's own one stays the one chosen.
    assert!(!editor.changed());
    let short = dir.path().join("Ding.wav");
    std::fs::write(&short, tone(2.0))?;
    editor.convert_file(short);
    converted(&mut editor);
    assert_eq!(editor.own.refused, None);
    let (own, chosen) = editor
        .own_sound()
        .ok_or(oldbrainfix_core::Error::Invalid("no own sound".into()))?;
    assert!(chosen && own.hash.is_none());
    assert_eq!(own.label(&t), "Ding.wav · 0:02");
    assert!(editor.changed() && editor.can_save());
    editor.save(&store)?;
    let saved = Routines::new(&store)
        .by_id(&routine.id)?
        .ok_or(oldbrainfix_core::Error::Invalid("no Routine".into()))?;
    let own = saved
        .own_sound
        .ok_or(oldbrainfix_core::Error::Invalid("no own sound".into()))?;
    assert_ne!(saved.sound, routine.sound);
    assert_eq!(own.name.as_deref(), Some("Ding.wav"));
    assert!(own.ms.is_some_and(|ms| (2000..2100).contains(&ms)));
    assert!(store.has_blob(OWN_SOUND_KIND, &own.hash));
    Ok(())
}

#[test]
fn a_capture_carries_a_sound_recorded_to_the_routine_made() -> oldbrainfix_core::Result<()> {
    let store = Store::in_memory(Box::new(now), || {
        Ok(oldbrainfix_core::SigningKey::from_seed([1; 32]))
    })?;
    let mut editor = RoutineEditor::choose("Pills", true, now(), &utc_wall, Duration::minutes(10));
    let tone: Vec<f32> = (0..16_000)
        .map(|i| 0.5 * (i as f32 * 440.0 * std::f32::consts::TAU / 16_000.0).sin())
        .collect();
    editor.convert_recorded(Some(crate::media::wav(&tone)));
    converted(&mut editor);
    let choice = editor
        .choice()
        .ok_or(oldbrainfix_core::Error::Invalid("no choice".into()))?;
    assert!(choice.own_sound.as_ref().is_some_and(|o| o.name.is_none()));
    let note = Notes::new(&store).capture("Pills", None, None)?;
    let id = choice.spawn_from(&store, &note.id)?;
    let made = Routines::new(&store)
        .by_id(&id)?
        .ok_or(oldbrainfix_core::Error::Invalid("no Routine".into()))?;
    let own = made
        .own_sound
        .ok_or(oldbrainfix_core::Error::Invalid("no own sound".into()))?;
    assert_eq!(own.name, None);
    assert_eq!(
        editor.own_sound().map(|(o, _)| o.label(&L10n::new("en"))),
        Some("Recording · 0:01".to_string())
    );
    // Nothing heard: refused, nothing chosen.
    let mut silent = RoutineEditor::choose("Pills", true, now(), &utc_wall, Duration::minutes(10));
    silent.convert_recorded(None);
    assert_eq!(
        silent.own.refused,
        Some(OwnRefusal::Sound(Refusal::NoSound))
    );
    assert!(silent.own_sound().is_none());
    Ok(())
}

#[test]
fn a_paused_routine_previews_what_starts_after_its_pause() -> oldbrainfix_core::Result<()> {
    // obf-1378: the preview leaves the pause out; `next`, which says
    // Never due and lets leaving save, keeps all.
    fn keys(occurrences: &[Occurrence]) -> Vec<String> {
        occurrences.iter().map(Occurrence::key).collect()
    }
    let store = Store::in_memory(Box::new(now), || {
        Ok(oldbrainfix_core::SigningKey::from_seed([1; 32]))
    })?;
    let schedule = Schedule {
        start: Day::new(2026, 10, 1),
        times: ClockTime::new(8, 0).into_iter().collect(),
        rule: Recurrence::parse("FREQ=DAILY").ok(),
    };
    let routines = Routines::new(&store);
    let routine = routines.create("Pills", &schedule)?;
    let mut editor = RoutineEditor::edit(
        &routine,
        None,
        Day::new(2026, 10, 24),
        Duration::minutes(10),
    );
    let read = |editor: &mut RoutineEditor| -> oldbrainfix_core::Result<()> {
        editor.set_paused(PausedPreview {
            routine: routine.clone(),
            pauses: Routines::new(&store).pauses()?,
            wall: Arc::new(utc_wall),
            all_day: DeviceSettings::new(&store).all_day_from()?,
        });
        Ok(())
    };
    read(&mut editor)?;
    let running = ["2026-10-24T08:00", "2026-10-25T08:00", "2026-10-26T08:00"];
    assert_eq!(keys(&editor.shown_next), running);

    routines.pause(&routine.id, Some(Day::new(2026, 10, 27)), &utc_wall)?;
    read(&mut editor)?;
    assert_eq!(
        keys(&editor.shown_next),
        ["2026-10-27T08:00", "2026-10-28T08:00", "2026-10-29T08:00"]
    );
    assert_eq!(keys(&editor.next), running);
    // An edit is previewed so too.
    editor.times = ClockTime::new(9, 0).into_iter().collect();
    editor.update();
    assert_eq!(
        keys(&editor.shown_next),
        ["2026-10-27T09:00", "2026-10-28T09:00", "2026-10-29T09:00"]
    );

    // Until Unpause: none after it began, yet it still comes up.
    routines.pause(&routine.id, None, &utc_wall)?;
    read(&mut editor)?;
    assert!(editor.shown_next.is_empty());
    assert_eq!(editor.next.len(), 3);
    Ok(())
}
