// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use super::*;
use crate::schedule::Frequency;

fn daily_at_eight() -> Schedule {
    let eight = ClockTime::new(8, 0).into_iter().collect::<Vec<_>>();
    let rule = Recurrence::every(Frequency::Daily, 1);
    match Schedule::new(Day::new(2026, 1, 1), &eight, Some(rule)) {
        Some(s) => s,
        None => panic!("a schedule"),
    }
}

fn fields(pairs: &[(&str, &str)]) -> Fields {
    Fields::new(
        pairs
            .iter()
            .map(|(k, v)| (k.to_string(), Some(v.to_string())))
            .collect(),
    )
}

#[test]
fn a_schedule_reads_as_newer_by_its_version_or_a_part_not_known() {
    let daily = [
        (keys::START, "2026-10-24"),
        (keys::TIMES, "08:00"),
        (keys::RULE, "FREQ=DAILY"),
    ];
    let with = |key: &'static str, value: &'static str| {
        let mut out: Vec<(&str, &str)> = daily.iter().filter(|(k, _)| *k != key).copied().collect();
        out.push((key, value));
        out
    };
    for known in [
        daily.to_vec(),
        with(keys::SCHEDULE_VERSION, "1"),
        with(keys::TIMES, ""),
    ] {
        let f = fields(&known);
        assert!(Routines::schedule_of(&f).is_some(), "{known:?}");
        assert!(!Routines::schedule_is_newer(&f), "{known:?}");
    }
    for newer in [
        with(keys::SCHEDULE_VERSION, "2"),
        with(keys::SCHEDULE_VERSION, "01"),
        with(keys::SCHEDULE_VERSION, " 1"),
        with(keys::SCHEDULE_VERSION, "1.0"),
        with(keys::SCHEDULE_VERSION, ""),
        vec![(keys::SCHEDULE_VERSION, "2")],
        with(keys::TIMES, "08:00,8pm"),
        with(keys::TIMES, "08:00,"),
        with(keys::RULE, "FREQ=DAILY;BYEASTER=1"),
        with(keys::START, "2026-13-01"),
    ] {
        let f = fields(&newer);
        assert!(Routines::schedule_of(&f).is_none(), "{newer:?}");
        assert!(Routines::schedule_is_newer(&f), "{newer:?}");
    }
    for none in [
        vec![],
        vec![(keys::TIMES, "08:00"), (keys::RULE, "FREQ=DAILY")],
        vec![(keys::SCHEDULE_VERSION, "1")],
    ] {
        assert!(!Routines::schedule_is_newer(&fields(&none)), "{none:?}");
    }
}

#[test]
fn a_routine_of_a_later_version_fires_nothing_and_nothing_here_changes_it() -> Result<()> {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let routines = Routines::new(&store);
    let pills = notes.capture("pills", None, None)?;
    let id = "routine:later";
    store.batch(|| {
        store.append(id, keys::TYPE, Some(keys::TYPE_ROUTINE), None)?;
        store.append(id, keys::NOTE, Some(&pills.id), None)?;
        store.append(id, keys::START, Some("2026-01-01"), None)?;
        store.append(id, keys::TIMES, Some("08:00"), None)?;
        store.append(id, keys::RULE, Some("FREQ=DAILY"), None)?;
        store.append(id, keys::SCHEDULE_VERSION, Some("2"), None)?;
        Ok(())
    })?;
    assert_eq!(routines.by_id(id)?, None);
    assert!(routines.all()?.is_empty());
    let newer = NewerRoutine {
        id: id.to_string(),
        note_id: pills.id.clone(),
    };
    assert_eq!(routines.newer()?, vec![newer.clone()]);
    assert_eq!(routines.newer_of_note(&pills.id)?, vec![newer]);
    let before = store.history(id)?.len();
    let occurrence = Occurrence::new(Day::new(2026, 1, 1), ClockTime::new(8, 0));
    assert!(routines.reschedule(id, &daily_at_eight()).is_err());
    assert!(routines.set_renag(id, Some(Duration::minutes(5))).is_err());
    assert!(routines.set_escalation(id, Some(2)).is_err());
    assert!(routines.set_sound(id, Some("bell")).is_err());
    assert!(routines.trash(id).is_err());
    assert!(routines.mark_done(id, &occurrence, None).is_err());
    assert!(routines.unmark_done(id, &occurrence).is_err());
    assert_eq!(store.history(id)?.len(), before);
    // Merged into another Note, it shows under that one.
    let bx = notes.capture("pill box", None, None)?;
    notes.merge(&pills.id, &bx.id)?;
    assert_eq!(routines.newer_of_note(&bx.id)?.len(), 1);
    assert!(routines.newer_of_note(&pills.id)?.is_empty());
    // In the trash, by a newer version, it is listed no more.
    store.append(id, keys::TRASHED, Some("2026-01-01T10:00:00.000Z"), None)?;
    assert!(routines.newer()?.is_empty());
    Ok(())
}

#[test]
fn a_routine_rings_with_a_shipped_sound_of_its_own_or_the_devices() -> Result<()> {
    let store = crate::store::tests::store();
    let routines = Routines::new(&store);
    let id = routines.create("pills", &daily_at_eight())?.id;
    let read = |id: &str| -> Result<(Option<String>, bool)> {
        let r = routines
            .by_id(id)?
            .ok_or_else(|| Error::Invalid("the Routine".into()))?;
        Ok((r.sound, r.ring_newer))
    };
    assert_eq!(read(&id)?, (None, false));
    routines.set_sound(&id, Some("marimba"))?;
    assert_eq!(read(&id)?, (Some("marimba".into()), false));
    assert_eq!(store.current(&id, keys::SOUND)?.as_deref(), Some("marimba"));
    let entries = store.all_entries()?.len();
    routines.set_sound(&id, Some("marimba"))?;
    assert_eq!(store.all_entries()?.len(), entries, "unchanged");
    routines.set_sound(&id, None)?;
    assert_eq!(read(&id)?, (None, false));
    assert_eq!(store.all_entries()?.len(), entries + 1);
    routines.set_sound(&id, None)?;
    assert_eq!(store.all_entries()?.len(), entries + 1, "unchanged");
    for name in SHIPPED_SOUNDS {
        routines.set_sound(&id, Some(name))?;
        assert_eq!(read(&id)?.0.as_deref(), Some(name));
    }
    Ok(())
}

#[test]
fn a_name_that_is_no_shipped_sound_is_refused() -> Result<()> {
    let store = crate::store::tests::store();
    let routines = Routines::new(&store);
    let id = routines.create("pills", &daily_at_eight())?.id;
    let entries = store.all_entries()?.len();
    for name in ["cowbell", "", "Bell", " bell", "shipped:bell"] {
        assert!(routines.set_sound(&id, Some(name)).is_err(), "{name}");
    }
    assert_eq!(store.all_entries()?.len(), entries);
    Ok(())
}

#[test]
fn a_ring_reads_as_newer_by_its_version_or_a_sound_not_known() {
    let daily = [
        (keys::START, "2026-10-24"),
        (keys::TIMES, "08:00"),
        (keys::RULE, "FREQ=DAILY"),
    ];
    let with = |more: &[(&'static str, &'static str)]| {
        let mut out = daily.to_vec();
        out.extend_from_slice(more);
        fields(&out)
    };
    for known in [
        with(&[]),
        with(&[(keys::RING_VERSION, "1")]),
        with(&[(keys::SOUND, "bell")]),
        with(&[(keys::SOUND, "chime"), (keys::RING_VERSION, "1")]),
    ] {
        assert!(!Routines::ring_is_newer(&known), "{known:?}");
    }
    let null_sound = Fields::new(vec![(keys::SOUND.to_string(), None)]);
    assert!(!Routines::ring_is_newer(&null_sound));
    for later in [
        with(&[(keys::RING_VERSION, "2")]),
        with(&[(keys::RING_VERSION, "01")]),
        with(&[(keys::RING_VERSION, "")]),
        with(&[(keys::SOUND, "bell"), (keys::RING_VERSION, "2")]),
        with(&[(keys::SOUND, "cowbell")]),
        with(&[(keys::SOUND, "")]),
        with(&[(keys::SOUND, "Bell")]),
    ] {
        assert!(Routines::ring_is_newer(&later), "{later:?}");
    }
}

#[test]
fn a_ring_of_a_later_version_stays_a_routine_and_nothing_here_changes_it() -> Result<()> {
    let store = crate::store::tests::store();
    let routines = Routines::new(&store);
    for (field, value) in [(keys::RING_VERSION, "2"), (keys::SOUND, "cowbell")] {
        let id = routines.create("pills", &daily_at_eight())?.id;
        routines.set_sound(&id, Some("bell"))?;
        routines.set_renag(&id, Some(Duration::minutes(15)))?;
        routines.set_escalation(&id, Some(3))?;
        store.append(&id, field, Some(value), None)?;
        let routine = routines
            .by_id(&id)?
            .ok_or_else(|| Error::Invalid("still a Routine".into()))?;
        assert!(routine.ring_newer);
        assert_eq!(routine.sound, None);
        assert!(routines.all()?.iter().any(|r| r.id == id));
        let before = store.history(&id)?.len();
        assert!(routines.set_sound(&id, Some("urgent")).is_err());
        assert!(routines.set_sound(&id, Some("cowbell")).is_err());
        // None is what it reads as already, so asking for none again
        // writes nothing either.
        routines.set_sound(&id, None)?;
        assert_eq!(store.history(&id)?.len(), before);
        // Its Re-nag and Escalation ring as read, and change no more
        // than its sound (obf-1257); the same again writes nothing.
        assert_eq!(routine.renag, Some(Duration::minutes(15)));
        assert_eq!(routine.escalation, Some(3));
        assert!(routines.set_renag(&id, Some(Duration::minutes(5))).is_err());
        assert!(routines.set_renag(&id, None).is_err());
        assert!(routines.set_escalation(&id, Some(2)).is_err());
        assert!(routines.set_escalation(&id, None).is_err());
        routines.set_renag(&id, Some(Duration::minutes(15)))?;
        routines.set_escalation(&id, Some(3))?;
        assert_eq!(store.history(&id)?.len(), before);
        // The rest of the Routine changes as ever.
        let later = Schedule::new(Day::new(2026, 2, 1), &daily_at_eight().times, None)
            .ok_or_else(|| Error::Invalid("a schedule".into()))?;
        routines.reschedule(&id, &later)?;
        assert!(store.history(&id)?.len() > before);
    }
    Ok(())
}

#[test]
fn a_spawned_routine_takes_its_note_out_of_unsorted() -> Result<()> {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let note = notes.capture("Take the pills", None, None)?;
    assert!(note.is_unsorted());
    let routines = Routines::new(&store);
    let routine = routines.spawn(&note.id, &daily_at_eight())?;
    assert!(!routine.is_reminder());
    assert_eq!(notes.unsorted()?, vec![]);
    assert_eq!(routines.of_note(&note.id)?, vec![routine.clone()]);
    // The same schedule again writes nothing.
    let before = store.all_entries()?.len();
    routines.reschedule(&routine.id, &daily_at_eight())?;
    assert_eq!(store.all_entries()?.len(), before);
    Ok(())
}

#[test]
fn a_card_ticks_the_first_open_occurrence_today_else_the_last_done() -> Result<()> {
    let store = crate::store::tests::store();
    let routines = Routines::new(&store);
    let wall = |utc: DateTime<Utc>| utc.naive_utc();
    let times: Vec<ClockTime> = [ClockTime::new(8, 0), ClockTime::new(20, 0)]
        .into_iter()
        .flatten()
        .collect();
    let rule = Recurrence::every(Frequency::Daily, 1);
    let Some(schedule) = Schedule::new(Day::new(2026, 1, 1), &times, Some(rule)) else {
        panic!("a schedule");
    };
    let routine = routines.create("pills", &schedule)?;
    let note = routine.note_id.clone();
    let ticked = || -> Result<Vec<(String, bool)>> {
        let by_note = routines.today_by_note(&wall)?;
        let rows = by_note.iter().find(|(id, _)| *id == note);
        Ok(rows
            .map(|(_, rows)| rows.as_slice())
            .unwrap_or_default()
            .iter()
            .map(|r| (r.occurrence.key(), r.done().is_some()))
            .collect())
    };
    assert_eq!(ticked()?, [("2026-01-01T08:00".to_string(), false)]);
    let at = |hour| Occurrence::new(Day::new(2026, 1, 1), ClockTime::new(hour, 0));
    routines.mark_done(&routine.id, &at(8), None)?;
    assert_eq!(ticked()?, [("2026-01-01T20:00".to_string(), false)]);
    routines.mark_done(&routine.id, &at(20), None)?;
    assert_eq!(ticked()?, [("2026-01-01T20:00".to_string(), true)]);
    Ok(())
}

/// A one-time Reminder at 08:00 on 2026-01-01 and its Occurrence.
fn once_at_eight() -> (Schedule, Occurrence) {
    let eight = ClockTime::new(8, 0).into_iter().collect::<Vec<_>>();
    let Some(schedule) = Schedule::new(Day::new(2026, 1, 1), &eight, None) else {
        panic!("a schedule");
    };
    (
        schedule,
        Occurrence::new(Day::new(2026, 1, 1), ClockTime::new(8, 0)),
    )
}

fn trashed(store: &Store, routine: &Routine) -> Result<bool> {
    Ok(Notes::new(store)
        .by_id(&routine.note_id)?
        .is_some_and(|n| n.is_trashed()))
}

#[test]
fn done_moves_nothing_by_default() -> Result<()> {
    let store = crate::store::tests::store();
    let routines = Routines::new(&store);
    let (once, eight) = once_at_eight();
    let dentist = routines.create("dentist", &once)?;
    assert!(!PersonSettings::new(&store).trashes_done_reminder()?);
    assert!(!routines.check_off(&dentist.id, &eight, None)?);
    let done = routines.by_id(&dentist.id)?;
    assert!(done.is_some_and(|r| r.done_at(&eight).is_some()));
    assert!(!trashed(&store, &dentist)?);
    Ok(())
}

#[test]
fn done_on_a_notes_only_reminder_trashes_it_when_chosen() -> Result<()> {
    let store = crate::store::tests::store();
    let routines = Routines::new(&store);
    let (once, eight) = once_at_eight();
    let dentist = routines.create("dentist", &once)?;
    PersonSettings::new(&store).set_trashes_done_reminder(true)?;
    assert!(routines.check_off(&dentist.id, &eight, None)?);
    assert!(trashed(&store, &dentist)?);
    let gone = routines
        .by_id(&dentist.id)?
        .ok_or(Error::Invalid("gone".into()))?;
    assert!(gone.done_at(&eight).is_some());
    assert_eq!(gone.trashed_with.as_deref(), Some(dentist.note_id.as_str()));
    // No unchecking brings it back: it comes back from the trash, Done.
    assert!(routines.unmark_done(&dentist.id, &eight).is_err());
    routines.restore_note(&dentist.note_id)?;
    assert!(!trashed(&store, &dentist)?);
    let back = routines.by_id(&dentist.id)?;
    assert!(back.is_some_and(|r| r.done_at(&eight).is_some()));
    routines.unmark_done(&dentist.id, &eight)?;
    assert!(!trashed(&store, &dentist)?);
    // A notification's Done, applied later, trashes too.
    let flyer = routines.create("flyer", &once)?;
    let at = store.now();
    assert!(crate::Alarms::new(&store).apply_done(&flyer.id, &eight.key(), at)?);
    assert!(trashed(&store, &flyer)?);
    Ok(())
}

#[test]
fn a_routine_a_second_schedule_or_a_note_of_a_kind_never_go() -> Result<()> {
    use crate::{Checklists, SessionRule, Sessions, ShoppingLists, Tallies};
    let store = crate::store::tests::store();
    let routines = Routines::new(&store);
    let notes = Notes::new(&store);
    let (once, eight) = once_at_eight();
    PersonSettings::new(&store).set_trashes_done_reminder(true)?;
    let pills = routines.create("pills", &daily_at_eight())?;
    let twice = routines.create("passport", &once)?;
    routines.spawn(&twice.note_id, &daily_at_eight())?;
    let packing = routines.create("packing", &once)?;
    Checklists::new(&store).make(&packing.note_id)?;
    let groceries = routines.create("groceries", &once)?;
    ShoppingLists::new(&store).make(&groceries.note_id)?;
    let gym = routines.create("gym", &once)?;
    Tallies::new(&store).add_field(&gym.note_id, "Push-ups", "times", None, None)?;
    let squats = notes.capture("squats", None, None)?.id;
    Tallies::new(&store).add_field(&squats, "Squats", "times", None, None)?;
    let workout = routines.create("workout", &once)?;
    Sessions::new(&store).make(&workout.note_id, &[squats], 1, SessionRule::Least)?;
    for r in [&pills, &twice, &packing, &groceries, &gym, &workout] {
        assert!(!routines.check_off(&r.id, &eight, None)?, "{}", r.note_id);
        assert!(!trashed(&store, r)?, "{}", r.note_id);
        let done = routines.by_id(&r.id)?;
        assert!(
            done.is_some_and(|d| d.done_at(&eight).is_some()),
            "{}",
            r.note_id
        );
    }
    // Its other schedule in the trash, the Reminder is the only one.
    let last = routines.create("last one", &once)?;
    let other = routines.spawn(&last.note_id, &daily_at_eight())?;
    routines.trash(&other.id)?;
    assert!(routines.check_off(&last.id, &eight, None)?);
    Ok(())
}

#[test]
fn done_and_its_undoing_and_the_trash() -> Result<()> {
    let store = crate::store::tests::store();
    let routines = Routines::new(&store);
    let routine = routines.create("  Water  ", &daily_at_eight())?;
    let note = routines.note(&routine)?;
    assert_eq!(note.map(|n| n.text), Some("Water".to_string()));
    let o = Occurrence::new(Day::new(2026, 1, 2), ClockTime::new(8, 0));
    routines.mark_done(&routine.id, &o, None)?;
    assert!(
        routines
            .by_id(&routine.id)?
            .is_some_and(|r| r.done_at(&o).is_some())
    );
    let not_due = Occurrence::new(Day::new(2026, 1, 2), ClockTime::new(9, 0));
    assert!(routines.mark_done(&routine.id, &not_due, None).is_err());
    routines.unmark_done(&routine.id, &o)?;
    assert!(
        routines
            .by_id(&routine.id)?
            .is_some_and(|r| r.done_at(&o).is_none())
    );
    routines.trash(&routine.id)?;
    assert!(routines.all()?.is_empty());
    assert_eq!(routines.trashed()?.len(), 1);
    routines.restore(&routine.id)?;
    assert_eq!(routines.all()?.len(), 1);
    assert!(
        routines
            .set_renag(&routine.id, Some(Duration::seconds(5)))
            .is_err()
    );
    routines.set_renag(&routine.id, Some(Duration::minutes(5)))?;
    routines.set_escalation(&routine.id, Some(3))?;
    let read = routines.by_id(&routine.id)?;
    assert_eq!(
        read.as_ref().and_then(|r| r.renag),
        Some(Duration::minutes(5))
    );
    assert_eq!(read.and_then(|r| r.escalation), Some(3));
    Ok(())
}

#[test]
fn a_note_trashed_with_its_routines_brings_them_back() -> Result<()> {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let routines = Routines::new(&store);
    let note = notes.capture("Walk the dog", None, None)?;
    routines.spawn(&note.id, &daily_at_eight())?;
    routines.trash_note(&note.id)?;
    assert!(routines.all()?.is_empty());
    // Trashed with the Note, they come back with it, not on their own.
    assert!(routines.trashed()?.is_empty());
    routines.restore_note(&note.id)?;
    assert_eq!(routines.all()?.len(), 1);
    // One left behind before #262 stays, linking to the Note in the
    // trash.
    notes.trash(&note.id)?;
    assert_eq!(routines.all()?.len(), 1);
    Ok(())
}

#[test]
fn a_place_sending_its_notes_to_the_trash_takes_their_routines_along() -> Result<()> {
    let store = crate::store::tests::store();
    let notes = Notes::new(&store);
    let routines = Routines::new(&store);
    let places = crate::places::Places::new(&store);
    let health = places.add_area("Health")?;
    let note = notes.capture("pills", Some(&health.id), None)?;
    routines.spawn(&note.id, &daily_at_eight())?;
    places.delete_area(&health.id, crate::places::NotesGo::Trash)?;
    assert!(routines.all()?.is_empty());
    routines.restore_note(&note.id)?;
    assert_eq!(routines.of_note(&note.id)?.len(), 1);
    Ok(())
}

/// Fridays at 08:00 from 2 January 2026.
fn fridays() -> Result<Schedule> {
    let rule =
        Recurrence::parse("FREQ=WEEKLY;BYDAY=FR").map_err(|e| Error::Invalid(e.to_string()))?;
    let eight = ClockTime::new(8, 0).into_iter().collect::<Vec<_>>();
    Schedule::new(Day::new(2026, 1, 2), &eight, Some(rule))
        .ok_or_else(|| Error::Invalid("a schedule".into()))
}

fn store_at(now: &str) -> Result<Store> {
    let now = parse_time(now)?;
    Store::in_memory(Box::new(move || now), || {
        Ok(crate::signing::SigningKey::from_seed([1; 32]))
    })
}

fn weekly_store() -> Result<(Store, String)> {
    let store = store_at("2026-01-02T06:00:00.000Z")?;
    let id = Routines::new(&store).create("bins", &fridays()?)?.id;
    Ok((store, id))
}

#[test]
fn a_checklists_and_a_sessions_moved_occurrence_is_theirs_to_check() -> Result<()> {
    // Saturday, the day after the one moved.
    let store = store_at("2026-01-03T09:00:00.000Z")?;
    let wall = |at: DateTime<Utc>| at.naive_utc();
    let note = Notes::new(&store)
        .capture("Before the bins\nRinse\nSort", None, None)?
        .id;
    let lists = crate::Checklists::new(&store);
    lists.make(&note)?;
    let bins = Routines::new(&store).spawn(&note, &fridays()?)?.id;
    Routines::new(&store).tomorrow(&bins, &friday(0), None)?;
    let on = lists
        .occurrence_now(&note, &wall)?
        .ok_or_else(|| Error::Invalid("an Occurrence now".into()))?;
    assert_eq!(on.occurrence, friday(1));
    let list = lists
        .by_note(&note)?
        .ok_or_else(|| Error::Invalid("a Checklist".into()))?;
    for line in &list.lines {
        lists.check_for(&line.id, &on)?;
    }
    let read = Routines::new(&store).by_id(&bins)?;
    assert!(read.is_some_and(|r| r.done_at(&friday(1)).is_some()));

    let push_ups = Notes::new(&store).capture("Push-ups", None, None)?.id;
    crate::Tallies::new(&store).add_field(&push_ups, "Push-ups", "times", Some(20.0), None)?;
    let sessions = crate::Sessions::new(&store);
    let session = sessions.create(
        "Sport",
        &fridays()?,
        std::slice::from_ref(&push_ups),
        1,
        crate::SessionRule::Rolling,
    )?;
    assert!(sessions.on(session.id(), &friday(1)).is_err());
    Routines::new(&store).tomorrow(session.id(), &friday(0), None)?;
    assert!(sessions.on(session.id(), &friday(1)).is_ok());
    Ok(())
}

fn friday(days: i64) -> Occurrence {
    Occurrence::new(Day::new(2026, 1, 2).add_days(days), ClockTime::new(8, 0))
}

#[test]
fn tomorrow_adds_the_next_day_and_moves_on_and_nothing_else_is_planted() -> Result<()> {
    let (store, id) = weekly_store()?;
    let routines = Routines::new(&store);
    routines.tomorrow(&id, &friday(0), None)?;
    routines.tomorrow(&id, &friday(1), None)?;
    // As no app writes it: Tomorrow on what is no Occurrence.
    store.append(
        &id,
        &format!("{}2026-01-05T03:00", keys::SKIP_PREFIX),
        Some("2026-01-02T06:00:00.000Z tomorrow"),
        None,
    )?;
    let routine = routines.by_id(&id)?.ok_or(Error::Invalid("gone".into()))?;
    assert_eq!(routine.moved, [friday(1), friday(2)]);
    assert!(routine.skipped_at(&friday(1)).is_some());
    assert_eq!(routine.first_from(Day::new(2026, 1, 5)), Some(friday(7)));
    assert!(
        routine
            .schedule
            .rule
            .as_ref()
            .is_some_and(|r| r.format() == "FREQ=WEEKLY;BYDAY=FR")
    );
    routines.unskip(&id, &friday(0))?;
    let back = routines.by_id(&id)?.ok_or(Error::Invalid("gone".into()))?;
    assert!(back.moved.is_empty(), "the chain goes with its start");
    Ok(())
}

#[test]
fn only_an_occurrence_due_and_not_done_is_skipped() -> Result<()> {
    let (store, id) = weekly_store()?;
    let routines = Routines::new(&store);
    assert!(routines.skip(&id, &friday(1), None).is_err());
    routines.mark_done(&id, &friday(0), None)?;
    assert!(routines.skip(&id, &friday(0), None).is_err());
    assert!(routines.tomorrow(&id, &friday(0), None).is_err());
    let written = store.all_entries()?.len();
    routines.unskip(&id, &friday(7))?;
    assert_eq!(store.all_entries()?.len(), written, "nothing held");
    Ok(())
}

#[test]
fn a_skip_value_reads_as_the_dart_core_reads_it() -> Result<()> {
    let at = parse_time("2026-03-02T06:00:00.000123Z")?;
    assert_eq!(
        skip_of("2026-03-02T06:00:00.000123Z later"),
        Some((at, false))
    );
    assert_eq!(
        skip_of("2026-03-02T06:00:00.000123Z tomorrow"),
        Some((at, true))
    );
    for value in [
        "Rude",
        "2026-02-30T06:00:00.000Z tomorrow",
        "2026-03-02T24:00:00Z",
        "2026-03-02T06:00:60Z",
        "2026-03-02T06:00:00+01:00",
        "2026-03-02 06:00:00Z",
        " tomorrow",
    ] {
        assert_eq!(skip_of(value), None, "{value}");
    }
    Ok(())
}

#[test]
fn over_a_week_the_days_after_tomorrow_cross_a_month_end() -> Result<()> {
    let now = parse_time("2026-10-28T11:00:00.000Z")?;
    let store = Store::in_memory(Box::new(move || now), || {
        Ok(crate::signing::SigningKey::from_seed([1; 32]))
    })?;
    let routines = Routines::new(&store);
    routines.create("pills", &daily_at_eight())?;
    let Some(once) = Schedule::new(Day::new(2026, 11, 2), &[], None) else {
        panic!("a schedule");
    };
    routines.create("dentist", &once)?;
    let wall = |at: DateTime<Utc>| at.naive_utc();
    assert!(routines.agenda(&wall)?.later_rows.is_empty());
    let agenda = routines.agenda_over(&wall, 7)?;
    assert_eq!(agenda.today, Day::new(2026, 10, 28));
    assert_eq!(agenda.later_rows.len(), 5);
    let days: Vec<String> = (0..5).map(|i| agenda.later(i).to_string()).collect();
    assert_eq!(
        days,
        [
            "2026-10-30",
            "2026-10-31",
            "2026-11-01",
            "2026-11-02",
            "2026-11-03"
        ]
    );
    let texts = |rows: &[AgendaRow]| -> Vec<String> {
        rows.iter()
            .map(|r| r.note.as_ref().map_or(String::new(), |n| n.text.clone()))
            .collect()
    };
    assert_eq!(texts(&agenda.later_rows[1]), ["pills"]);
    // All-day first, then by time.
    assert_eq!(texts(&agenda.later_rows[3]), ["dentist", "pills"]);
    Ok(())
}

/// The ids of `names`, given in this order, listed by name.
fn named_order(names: &[(&str, &str)]) -> Vec<String> {
    let given = names.iter().map(|(id, _)| Routine {
        id: id.to_string(),
        note_id: format!("note:{id}"),
        schedule: daily_at_eight(),
        done: BTreeMap::new(),
        renag: None,
        escalation: None,
        sound: None,
        own_sound: None,
        ring_newer: false,
        scheduled_at: None,
        trashed: None,
        trashed_with: None,
        skipped: BTreeMap::new(),
        tomorrow: Default::default(),
        moved: Vec::new(),
    });
    let name_of = |r: &Routine| {
        names
            .iter()
            .find(|(id, _)| *id == r.id)
            .map(|(_, name)| name.to_string())
            .unwrap_or_default()
    };
    routines_by_name(given, name_of)
        .into_iter()
        .map(|r| r.id)
        .collect()
}

#[test]
fn by_name_alphabetical_whatever_the_case() {
    let order = named_order(&[
        ("routine:1", "Cherry"),
        ("routine:2", "apple"),
        ("routine:3", "Banana"),
    ]);
    assert_eq!(order, ["routine:2", "routine:3", "routine:1"]);
}

#[test]
fn by_name_equal_names_go_by_id() {
    let order = named_order(&[
        ("routine:b", "Pills"),
        ("routine:a", "pills"),
        ("routine:c", "PILLS"),
    ]);
    assert_eq!(order, ["routine:a", "routine:b", "routine:c"]);
}

#[test]
fn by_name_a_name_counts_by_its_first_line_trimmed() {
    let order = named_order(&[
        ("routine:1", "  Zebra"),
        ("routine:2", "Mango\nAardvark"),
        ("routine:3", "\u{feff}\n Kiwi "),
    ]);
    assert_eq!(order, ["routine:3", "routine:2", "routine:1"]);
}

#[test]
fn by_name_lowers_as_dart_does_and_compares_utf16() {
    // Dart lowers ΣΑΣ to σασ, with no final sigma, so σας comes first;
    // U+1F34E comes before U+FF41 in UTF-16, not in code points.
    let order = named_order(&[
        ("routine:1", "ΣΑΣ"),
        ("routine:2", "σας"),
        ("routine:3", "\u{ff21}"),
        ("routine:4", "\u{1f34e}"),
        ("routine:5", "Ärzte"),
        ("routine:6", "zoo"),
    ]);
    assert_eq!(
        order,
        [
            "routine:6",
            "routine:5",
            "routine:2",
            "routine:1",
            "routine:4",
            "routine:3"
        ]
    );
}

#[test]
fn heads_ups_are_each_persons_own() -> crate::checklists::tests::TestResult {
    use crate::checklists::tests::{exchange, invite};
    use crate::signing::{ImportReport, SigningKey};
    let device = |seed: u8, name: &str| -> std::result::Result<Store, Box<dyn std::error::Error>> {
        let store = Store::in_memory(crate::store::tests::ticking(), move || {
            Ok(SigningKey::from_seed([seed; 32]))
        })?;
        crate::OwnProfile::new(&store).apply_defaults(name, None)?;
        Ok(store)
    };
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let house = crate::Places::new(&ann).add_area("Household")?;
    let area = ann.share(&house.id)?;
    invite(&ann, &ben, &area)?;
    let note = Notes::new(&ann).capture("Dentist", Some(&area), None)?;
    let id = Routines::new(&ann).spawn(&note.id, &daily_at_eight())?.id;
    exchange(&ben, &ann)?;
    let kept = |store: &Store| -> Result<usize> {
        Ok(store
            .all_entries()?
            .iter()
            .filter(|e| e.entity.starts_with(heads_up_keys::PREFIX))
            .count())
    };
    let utc = |t: DateTime<Utc>| t.naive_utc();
    // A Member sets their own, without the right to change the Routine.
    assert!(!ben.may_change_routine(&id)?);
    Routines::new(&ben).set_heads_ups(&id, &[20])?;
    assert_eq!(Routines::new(&ben).heads_ups(&id)?, [20]);
    assert!(!crate::Alarms::new(&ben).heads_ups(&utc)?.is_empty());
    exchange(&ben, &ann)?;
    exchange(&ann, &ben)?;
    assert_eq!(kept(&ann)?, 0, "nobody else gets them");
    // As a modified app would: Ben slips Heads-ups into Ann's log.
    let forged = ben.append(
        &heads_up_keys::of(&id),
        heads_up_keys::HEADS_UPS,
        Some("20"),
        None,
    )?;
    ann.apply_entries(
        &[forged.wire()],
        &[],
        Some(&ben.device_id()?),
        &mut ImportReport::default(),
    )?;
    assert_eq!(kept(&ann)?, 1);
    assert!(Routines::new(&ann).heads_ups(&id)?.is_empty());
    assert!(crate::Alarms::new(&ann).heads_ups(&utc)?.is_empty());
    // Nor does it stop her setting her own.
    Routines::new(&ann).set_heads_ups(&id, &[20])?;
    assert_eq!(Routines::new(&ann).heads_ups(&id)?, [20]);
    assert!(!crate::Alarms::new(&ann).heads_ups(&utc)?.is_empty());
    Ok(())
}

#[test]
fn the_editor_offers_a_list_per_schedule_and_a_custom_length() {
    use HeadsUpUnit::{Days, Hours, Minutes, Weeks};
    assert_eq!(
        heads_up_keys::choices(false),
        [5, 10, 15, 30, 60, 120, 1440, 2880, 10080]
    );
    assert_eq!(heads_up_keys::choices(true), [1440, 2880, 4320, 10080]);
    assert_eq!(heads_up_keys::units(false), HeadsUpUnit::ALL);
    assert_eq!(heads_up_keys::units(true), [Days, Weeks]);
    assert_eq!(HeadsUpUnit::ALL.map(HeadsUpUnit::most), [43200, 720, 30, 4]);
    let timed = |n, unit| heads_up_keys::minutes_of(n, unit, false);
    let all_day = |n, unit| heads_up_keys::minutes_of(n, unit, true);
    assert_eq!(timed(45, Minutes), Some(45));
    assert_eq!(timed(3, Hours), Some(180));
    assert_eq!(timed(5, Days), Some(7200));
    assert_eq!(timed(4, Weeks), Some(40320));
    assert_eq!(timed(43200, Minutes), Some(43200));
    assert_eq!(timed(720, Hours), Some(43200));
    assert_eq!(timed(30, Days), Some(43200));
    for unit in HeadsUpUnit::ALL {
        assert_eq!(timed(0, unit), None);
        assert_eq!(timed(-1, unit), None);
        assert_eq!(timed(unit.most() + 1, unit), None);
    }
    // Past the most even where multiplying would overflow.
    assert_eq!(timed(i64::MAX, Weeks), None);
    assert_eq!(all_day(2, Days), Some(2880));
    assert_eq!(all_day(3, Weeks), Some(30240));
    assert_eq!(all_day(31, Days), None);
    assert_eq!(all_day(5, Weeks), None);
    // Whole days given in minutes or hours are no unit it offers.
    assert_eq!(all_day(1440, Minutes), None);
    assert_eq!(all_day(24, Hours), None);
}

/// The month calendar's fixture, written by the Dart core.
fn month_fixture() -> Result<serde_json::Value> {
    serde_json::from_str(include_str!("../../../../fixtures/month_marks.json"))
        .map_err(|e| Error::Invalid(e.to_string()))
}

fn fixture_schedule(case: &serde_json::Value) -> Result<Schedule> {
    let bad = |what: &str| Error::Invalid(format!("{what} in {case}"));
    let start = case["start"]
        .as_str()
        .and_then(Day::parse)
        .ok_or_else(|| bad("start"))?;
    let mut times = Vec::new();
    for time in case["times"].as_array().ok_or_else(|| bad("times"))? {
        times.push(
            time.as_str()
                .and_then(ClockTime::parse)
                .ok_or_else(|| bad("time"))?,
        );
    }
    let rule = match case["rule"].as_str() {
        Some(rule) => Some(Recurrence::parse(rule).map_err(|_| bad("rule"))?),
        None => None,
    };
    Schedule::new(start, &times, rule).ok_or_else(|| bad("schedule"))
}

#[test]
fn what_is_due_more_than_once_a_week_is_as_the_fixture_says() -> Result<()> {
    let fixture = month_fixture()?;
    let cases = fixture["moreThanWeekly"]
        .as_array()
        .ok_or_else(|| Error::Invalid("cases".into()))?;
    assert!(!cases.is_empty());
    for case in cases {
        let more = fixture_schedule(case)?.more_than_weekly();
        assert_eq!(Some(more), case["more"].as_bool(), "{}", case["name"]);
    }
    Ok(())
}

#[test]
fn a_month_marks_the_days_of_what_is_due_once_a_week_or_rarer() -> Result<()> {
    let fixture = month_fixture()?;
    let month = &fixture["month"];
    let store = store_at("2026-11-29T08:00:00.000Z")?;
    let routines = Routines::new(&store);
    for routine in month["routines"]
        .as_array()
        .ok_or_else(|| Error::Invalid("routines".into()))?
    {
        let text = routine["text"].as_str().unwrap_or_default();
        routines.create(text, &fixture_schedule(routine)?)?;
    }
    let (year, of) = (month["year"].as_i64(), month["month"].as_i64());
    let wall = |utc: DateTime<Utc>| utc.naive_utc();
    let marks = routines.month_marks(year.unwrap_or_default(), of.unwrap_or_default(), &wall)?;
    assert_eq!(
        serde_json::Value::Object(month_texts(&marks)),
        month["days"]
    );
    Ok(())
}

/// The texts of the Notes on each day of `marks`, by day, as the
/// fixture keeps them.
fn month_texts(
    marks: &BTreeMap<Day, Vec<AgendaRow>>,
) -> serde_json::Map<String, serde_json::Value> {
    marks
        .iter()
        .map(|(day, rows)| {
            let texts = rows
                .iter()
                .map(|r| serde_json::Value::from(r.note.as_ref().map(|n| n.text.clone())))
                .collect();
            (day.to_string(), serde_json::Value::Array(texts))
        })
        .collect()
}

/// The keys of `occurrences`, as the fixture keeps them.
fn occurrence_keys(occurrences: &[Occurrence]) -> serde_json::Value {
    serde_json::Value::Array(
        occurrences
            .iter()
            .map(|o| serde_json::Value::from(o.key()))
            .collect(),
    )
}

#[test]
fn a_paused_month_and_next_occurrences_are_as_the_fixture_says() -> Result<()> {
    // obf-1378: written by the Dart core under `paused`.
    let fixture = month_fixture()?;
    let paused = &fixture["paused"];
    let bad = |what: &str| Error::Invalid(format!("{what} in the paused month"));
    let at = |key: &str| -> Result<DateTime<Utc>> {
        parse_time(paused[key].as_str().ok_or_else(|| bad(key))?)
    };
    let now = std::sync::Arc::new(parking_lot::Mutex::new(at("madeAt")?));
    let held = now.clone();
    let store = Store::in_memory(Box::new(move || *held.lock()), || {
        Ok(crate::signing::SigningKey::from_seed([1; 32]))
    })?;
    let routines = Routines::new(&store);
    let wall = |utc: DateTime<Utc>| utc.naive_utc();
    let mut ids: BTreeMap<String, String> = BTreeMap::new();
    for routine in paused["routines"]
        .as_array()
        .ok_or_else(|| bad("routines"))?
    {
        let text = routine["text"].as_str().ok_or_else(|| bad("text"))?;
        let made = routines.create(text, &fixture_schedule(routine)?)?;
        ids.insert(text.to_string(), made.id);
    }
    let steps = paused["steps"].as_array().ok_or_else(|| bad("steps"))?;
    assert_eq!(steps.len(), 5);
    for step in steps {
        *now.lock() = parse_time(step["at"].as_str().ok_or_else(|| bad("at"))?)?;
        let text = step["text"].as_str().ok_or_else(|| bad("text"))?;
        let id = ids.get(text).ok_or_else(|| bad(text))?;
        let occurrence = step["occurrence"].as_str().and_then(Occurrence::parse);
        match (step["do"].as_str(), occurrence) {
            (Some("tomorrow"), Some(o)) => routines.tomorrow(id, &o, None)?,
            (Some("done"), Some(o)) => routines.mark_done(id, &o, None)?,
            (Some("pause"), _) => {
                let back_on = step["backOn"].as_str().and_then(Day::parse);
                routines.pause(id, back_on, &wall)?;
            }
            _ => return Err(bad("a step")),
        }
    }
    *now.lock() = at("now")?;

    let (year, of) = (paused["year"].as_i64(), paused["month"].as_i64());
    let year = year.ok_or_else(|| bad("year"))?;
    let marks = routines.month_marks(year, of.ok_or_else(|| bad("month"))?, &wall)?;
    let days = paused["days"].as_object().ok_or_else(|| bad("days"))?;
    assert!(!days.is_empty());
    assert_eq!(&month_texts(&marks), days);

    let from = paused["from"]
        .as_str()
        .and_then(Day::parse)
        .ok_or_else(|| bad("from"))?;
    let expected = paused["next"].as_object().ok_or_else(|| bad("next"))?;
    assert_eq!(expected.len(), ids.len());
    for (text, id) in &ids {
        let routine = routines.by_id(id)?.ok_or_else(|| bad(text))?;
        let next = routines.next_running(&routine, from, 3, &wall)?;
        assert_eq!(Some(&occurrence_keys(&next)), expected.get(text), "{text}");
    }

    let previews = paused["previews"]
        .as_array()
        .ok_or_else(|| bad("previews"))?;
    assert_eq!(previews.len(), 4);
    let pauses = routines.pauses()?;
    let all_day = DeviceSettings::new(&store).all_day_from()?;
    for preview in previews {
        let text = preview["text"].as_str().ok_or_else(|| bad("text"))?;
        let id = ids.get(text).ok_or_else(|| bad(text))?;
        let routine = routines.by_id(id)?.ok_or_else(|| bad(text))?;
        let schedule = fixture_schedule(preview)?;
        let next = pauses.next_of(&routine, &schedule, from, 3, &wall, all_day);
        assert_eq!(occurrence_keys(&next), preview["next"], "{preview}");
    }
    Ok(())
}

#[test]
fn an_occurrence_tomorrow_added_lies_on_its_new_day_in_the_month() -> Result<()> {
    let store = store_at("2026-11-29T08:00:00.000Z")?;
    let routines = Routines::new(&store);
    let weekly = Schedule::new(
        Day::new(2026, 11, 3),
        &[],
        Some(Recurrence::every(Frequency::Weekly, 1)),
    )
    .ok_or_else(|| Error::Invalid("a schedule".into()))?;
    let bins = routines.create("Bins", &weekly)?;
    routines.tomorrow(
        &bins.id,
        &Occurrence::new(Day::new(2026, 11, 10), None),
        None,
    )?;
    let marks = routines.month_marks(2026, 11, &|utc: DateTime<Utc>| utc.naive_utc())?;
    let moved = marks
        .get(&Day::new(2026, 11, 11))
        .map(|rows| rows.iter().map(AgendaRow::moved).collect::<Vec<_>>());
    assert_eq!(moved, Some(vec![true]));
    let skipped = marks
        .get(&Day::new(2026, 11, 10))
        .map(|rows| rows.iter().all(|r| r.skipped().is_some()));
    assert_eq!(skipped, Some(true));
    Ok(())
}

/// An `.m4a` as a sound of one's own holds it: `ftyp` at byte 4, then
/// `n` to tell them apart (obf-1258).
fn m4a(n: u8) -> Vec<u8> {
    let mut bytes = b"\0\0\0\x18ftypM4A \0\0\0\0".to_vec();
    bytes.push(n);
    bytes
}

fn own_hash(bytes: &[u8]) -> String {
    hex::encode(Sha256::digest(bytes))
}

#[test]
fn a_routine_rings_with_a_sound_of_ones_own_and_lets_the_one_before_go() -> Result<()> {
    let store = crate::store::tests::store();
    let routines = Routines::new(&store);
    let id = routines.create("pills", &daily_at_eight())?.id;
    let read = |id: &str| {
        routines
            .by_id(id)?
            .ok_or_else(|| Error::Invalid("the Routine".into()))
    };
    let (one, two) = (m4a(1), m4a(2));
    let (h1, h2) = (own_hash(&one), own_hash(&two));
    routines.set_own_sound(&id, &one, Some("C:\\x\\Pills\u{202e}.m4a"), 4000)?;
    let routine = read(&id)?;
    assert_eq!(routine.sound, Some(format!("own:{h1}")));
    assert!(!routine.ring_newer);
    assert_eq!(
        routine.own_sound,
        Some(OwnSound {
            hash: h1.clone(),
            name: Some("Pills.m4a".into()),
            ms: Some(4000),
        })
    );
    assert_eq!(
        store.current(&id, &keys::sound_file(&h1))?.as_deref(),
        Some(r#"{"ms":4000,"name":"Pills.m4a"}"#)
    );
    assert_eq!(store.sound(&h1), Some(one.clone()));
    assert_eq!(store.blob(OWN_SOUND_KIND, &h1), Some(one.clone()));
    // The same sound again writes nothing, under any name.
    let entries = store.all_entries()?.len();
    routines.set_own_sound(&id, &one, None, 10)?;
    assert_eq!(store.all_entries()?.len(), entries);
    // A recording in its place: no name, and the first one goes.
    routines.set_own_sound(&id, &two, None, 29_999)?;
    let routine = read(&id)?;
    assert_eq!(routine.sound, Some(format!("own:{h2}")));
    assert_eq!(routine.own_sound.and_then(|o| o.name), None);
    assert_eq!(
        store.current(&id, &keys::sound_file(&h2))?.as_deref(),
        Some(r#"{"ms":29999}"#)
    );
    assert_eq!(store.current(&id, &keys::sound_file(&h1))?, None);
    assert_eq!(store.sound(&h1), None);
    assert_eq!(store.all_entries()?.len(), entries + 3);
    // A shipped one lets the own sound go, and so does none.
    routines.set_sound(&id, Some("bell"))?;
    let routine = read(&id)?;
    assert_eq!(
        (routine.sound.as_deref(), routine.own_sound),
        (Some("bell"), None)
    );
    assert_eq!(store.current(&id, &keys::sound_file(&h2))?, None);
    assert_eq!(store.sound(&h2), None);
    assert!(store.missing_blobs()?.is_empty());
    routines.set_own_sound(&id, &one, Some("Pills.m4a"), 4000)?;
    routines.set_sound(&id, None)?;
    assert_eq!(read(&id)?.sound, None);
    assert_eq!(store.sound(&h1), None);
    Ok(())
}

#[test]
fn a_sound_of_ones_own_is_refused_past_its_limits_and_on_a_later_ring() -> Result<()> {
    let store = crate::store::tests::store();
    let routines = Routines::new(&store);
    let id = routines.create("pills", &daily_at_eight())?.id;
    let entries = store.all_entries()?.len();
    let mut big = m4a(0);
    big.resize(OWN_SOUND_MAX_BYTES + 1, 0);
    for (bytes, ms) in [
        (m4a(1), OWN_SOUND_MAX_MS),
        (m4a(1), -1),
        (big, 1000),
        (b"RIFF\0\0\0\0WAVE".to_vec(), 1000),
        (b"\0\0\0\x18fty".to_vec(), 1000),
    ] {
        assert!(routines.set_own_sound(&id, &bytes, None, ms).is_err());
    }
    assert_eq!(store.all_entries()?.len(), entries);
    let mut at_most = m4a(0);
    at_most.resize(OWN_SOUND_MAX_BYTES, 0);
    routines.set_own_sound(&id, &at_most, None, OWN_SOUND_MAX_MS - 1)?;
    store.append(&id, keys::RING_VERSION, Some("2"), None)?;
    let before = store.history(&id)?.len();
    assert!(routines.set_own_sound(&id, &m4a(2), None, 1000).is_err());
    assert_eq!(store.history(&id)?.len(), before);
    Ok(())
}

#[test]
fn a_sound_of_ones_own_reads_as_data() {
    let hash = "a".repeat(64);
    let read = |value: Option<&str>| OwnSound::read(&hash, value);
    let sound = |name: Option<&str>, ms: Option<i64>| OwnSound {
        hash: hash.clone(),
        name: name.map(str::to_string),
        ms,
    };
    assert_eq!(read(None), sound(None, None));
    assert_eq!(read(Some("not json")), sound(None, None));
    assert_eq!(read(Some("[1]")), sound(None, None));
    assert_eq!(read(Some(r#"{"ms":4000}"#)), sound(None, Some(4000)));
    for ms in ["-1", "3.5", "4e3", "\"4000\"", "9007199254740993", "true"] {
        let value = format!(r#"{{"ms":{ms},"name":"a.m4a"}}"#);
        assert_eq!(read(Some(&value)), sound(Some("a.m4a"), None), "{ms}");
    }
    assert_eq!(
        read(Some(
            r#"{"ms":9007199254740992,"name":"/x/../y\u0007z.m4a "}"#
        )),
        sound(Some("yz.m4a"), Some(9_007_199_254_740_992))
    );
    for name in ["\"\"", "\"..\"", "\" \"", "7", "null"] {
        let value = format!(r#"{{"name":{name}}}"#);
        assert_eq!(read(Some(&value)), sound(None, None), "{name}");
    }
    assert_eq!(
        sound(Some("a.m4a"), Some(5)).value(),
        r#"{"ms":5,"name":"a.m4a"}"#
    );
    assert_eq!(sound(None, None).value(), "{}");
}

#[test]
fn a_ring_with_a_sound_of_ones_own_is_newer_only_when_malformed() {
    let hash = "0123456789abcdef".repeat(4);
    let ring = |sound: &str| fields(&[(keys::SOUND, sound)]);
    assert!(!Routines::ring_is_newer(&ring(&format!("own:{hash}"))));
    assert_eq!(
        own_sound_of(Some(&format!("own:{hash}"))),
        Some(hash.as_str())
    );
    for later in [
        "own:".to_string(),
        format!("own:{}", hash.to_uppercase()),
        format!("own:{}", &hash[1..]),
        format!("own:{hash}0"),
        format!("own:{}g", &hash[1..]),
        format!("Own:{hash}"),
        format!(" own:{hash}"),
        format!("shipped:{hash}"),
    ] {
        assert!(Routines::ring_is_newer(&ring(&later)), "{later}");
        assert_eq!(own_sound_of(Some(&later)), None, "{later}");
    }
    assert_eq!(own_sound_of(None), None);
    assert_eq!(own_sound_of(Some("bell")), None);
}

#[test]
fn a_sound_of_ones_own_left_by_a_concurrent_edit_goes_at_the_next_change() -> Result<()> {
    let store = crate::store::tests::store();
    let routines = Routines::new(&store);
    let id = routines.create("pills", &daily_at_eight())?.id;
    let (one, two) = (m4a(1), m4a(2));
    routines.set_own_sound(&id, &one, None, 1000)?;
    // Another Device chose a shipped sound meanwhile and won.
    store.append(&id, keys::SOUND, Some("bell"), None)?;
    let h1 = own_hash(&one);
    assert!(store.current(&id, &keys::sound_file(&h1))?.is_some());
    assert_eq!(store.missing_blobs()?, Vec::<String>::new());
    // Asking for the same shipped sound writes nothing.
    let entries = store.all_entries()?.len();
    routines.set_sound(&id, Some("bell"))?;
    assert_eq!(store.all_entries()?.len(), entries);
    routines.set_own_sound(&id, &two, None, 1000)?;
    assert_eq!(store.current(&id, &keys::sound_file(&h1))?, None);
    assert_eq!(store.sound(&h1), None);
    assert!(store.sound(&own_hash(&two)).is_some());
    Ok(())
}

#[test]
fn a_purged_routine_lets_its_sound_of_ones_own_go() -> Result<()> {
    let store = crate::store::tests::store();
    let routines = Routines::new(&store);
    let gone = routines.create("pills", &daily_at_eight())?.id;
    let kept = routines.create("drops", &daily_at_eight())?.id;
    let (one, two) = (m4a(1), m4a(2));
    routines.set_own_sound(&gone, &one, None, 1000)?;
    routines.set_own_sound(&gone, &two, None, 1000)?;
    routines.set_own_sound(&kept, &two, None, 1000)?;
    routines.set_own_sound(&gone, &one, None, 1000)?;
    routines.trash(&gone)?;
    let emptied = crate::trash::Trash::new(&store).empty()?;
    assert_eq!(emptied.routines, vec![gone.clone()]);
    let (h1, h2) = (own_hash(&one), own_hash(&two));
    assert_eq!(emptied.blobs, vec![format!("sound/{h1}")]);
    assert_eq!(store.sound(&h1), None);
    // The other Routine still rings the second one.
    assert!(store.sound(&h2).is_some());
    assert!(store.missing_blobs()?.is_empty());
    assert!(!store.knows_blob(&format!("sound/{h1}"))?);
    assert!(store.knows_blob(&format!("sound/{h2}"))?);
    Ok(())
}
