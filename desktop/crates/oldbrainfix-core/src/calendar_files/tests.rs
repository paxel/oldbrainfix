// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use super::*;
use crate::checklists::tests::{exchange, invite};
use crate::ics::{routine_events, routines_ics, write_ics};
use crate::settings::DEFAULT_ALL_DAY_FROM;
use crate::signing::SigningKey;
use crate::store::tests::ticking;
use crate::{AreaRole, Routine};
use std::collections::BTreeMap;

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;
type Made<T> = std::result::Result<T, Box<dyn std::error::Error>>;

/// A Google export: a series in a named zone, an all-day event and one
/// in UTC that starts on the next day here.
const GOOGLE: [&str; 42] = [
    "BEGIN:VCALENDAR",
    "PRODID:-//Google Inc//Google Calendar 70.9054//EN",
    "VERSION:2.0",
    "METHOD:PUBLISH",
    "BEGIN:VTIMEZONE",
    "TZID:Europe/Berlin",
    "BEGIN:DAYLIGHT",
    "DTSTART:19700329T020000",
    "RRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=-1SU",
    "END:DAYLIGHT",
    "END:VTIMEZONE",
    "BEGIN:VEVENT",
    "DTSTART;TZID=Europe/Berlin:20260601T090000",
    "DTEND;TZID=Europe/Berlin:20260601T093000",
    "RRULE:FREQ=WEEKLY;BYDAY=MO;UNTIL=20261231T225959Z",
    "UID:standup@google.com",
    r"DESCRIPTION:Bring notes\;\nand C:\\coffee",
    r"LOCATION:Room 4\, second floor",
    "STATUS:CONFIRMED",
    "SUMMARY:Stand-up",
    "BEGIN:VALARM",
    "ACTION:DISPLAY",
    "DESCRIPTION:This is an event reminder",
    "SUMMARY:Alarm",
    "TRIGGER:-P0DT0H30M0S",
    "END:VALARM",
    "END:VEVENT",
    "BEGIN:VEVENT",
    "DTSTART;VALUE=DATE:20260714",
    "DTEND;VALUE=DATE:20260715",
    "UID:holiday@google.com",
    "SUMMARY:Holiday",
    "END:VEVENT",
    "BEGIN:VTODO",
    "SUMMARY:Not an event",
    "END:VTODO",
    "BEGIN:VEVENT",
    "DTSTART:20260610T233000Z",
    "UID:flight@google.com",
    "SUMMARY:Flight",
    "END:VEVENT",
    "END:VCALENDAR",
];

fn file(lines: &[&str]) -> Vec<u8> {
    let mut out = lines.join("\r\n");
    out.push_str("\r\n");
    out.into_bytes()
}

/// A calendar of one event of `lines`.
fn one(lines: &[&str]) -> Vec<u8> {
    let mut all = vec!["BEGIN:VCALENDAR", "BEGIN:VEVENT"];
    all.extend(lines);
    all.extend(["END:VEVENT", "END:VCALENDAR"]);
    file(&all)
}

/// An hour ahead of UTC the whole year.
fn wall_clock(utc: DateTime<Utc>) -> chrono::NaiveDateTime {
    (utc + chrono::Duration::hours(1)).naive_utc()
}

/// Sunday, 10:00 on [`wall_clock`].
fn now() -> DateTime<Utc> {
    Utc.with_ymd_and_hms(2026, 3, 1, 9, 0, 0)
        .single()
        .unwrap_or_default()
}

fn read(bytes: &[u8]) -> Option<Vec<CalendarFileEvent>> {
    read_calendar_events(bytes, now(), &wall_clock)
}

fn single(lines: &[&str]) -> Made<CalendarFileEvent> {
    let events = read(&one(lines)).ok_or("a calendar file")?;
    assert_eq!(events.len(), 1, "{lines:?}");
    Ok(events.into_iter().next().ok_or("an event")?)
}

fn key_of(event: &CalendarFileEvent) -> String {
    event.start.map(|s| s.key()).unwrap_or_default()
}

fn rule_text(event: &CalendarFileEvent) -> Option<String> {
    event.rule.as_ref().map(Recurrence::format)
}

fn skips_of(events: &[CalendarFileEvent]) -> Vec<Option<CalendarSkip>> {
    events.iter().map(|e| e.skip).collect()
}

fn device(seed: u8, name: &str) -> Made<Store> {
    let store = Store::in_memory(ticking(), move || Ok(SigningKey::from_seed([seed; 32])))?;
    OwnProfile::new(&store).apply_defaults(name, None)?;
    Ok(store)
}

fn import(store: &Store, note: &str, bytes: &[u8]) -> Result<Vec<String>> {
    CalendarFiles::new(store).import_into(note, bytes, &wall_clock)
}

fn skips(store: &Store, bytes: &[u8]) -> Made<Vec<Option<CalendarSkip>>> {
    let events = CalendarFiles::new(store)
        .read(bytes, &wall_clock)?
        .ok_or("a calendar file")?;
    Ok(skips_of(&events))
}

fn text_of(store: &Store, note: &str) -> Made<String> {
    Ok(Notes::new(store).by_id(note)?.ok_or("the Note")?.text)
}

/// What the ids of the event `uid` end in when `store`'s person imports
/// it the first time.
fn ids_of(store: &Store, uid: &str) -> Made<String> {
    let person = OwnProfile::new(store).get()?.ok_or("the Profile")?.id;
    let digest = hex::encode(Sha256::digest(format!("0\n{person}\n{uid}").as_bytes()));
    Ok(digest[..32].to_string())
}

// ------------------------------------------------------------- reading

#[test]
fn a_google_export_reads_with_its_zone_its_rule_and_its_texts() -> TestResult {
    let events = read(&file(&GOOGLE)).ok_or("a calendar file")?;
    assert_eq!(skips_of(&events), [None, None, None]);
    let [standup, holiday, flight] = events.as_slice() else {
        return Err("three events".into());
    };
    assert_eq!(standup.uid, "standup@google.com");
    assert_eq!(standup.title, "Stand-up");
    assert_eq!(
        standup.text,
        "Stand-up\nRoom 4, second floor\nBring notes;\nand C:\\coffee"
    );
    assert_eq!(key_of(standup), "2026-06-01T09:00");
    assert_eq!(standup.zone.as_deref(), Some("Europe/Berlin"));
    assert_eq!(
        rule_text(standup).as_deref(),
        Some("FREQ=WEEKLY;UNTIL=20261231T235900;BYDAY=MO"),
        "its end is in UTC"
    );
    assert_eq!(key_of(holiday), "2026-07-14");
    assert_eq!(holiday.zone, None);
    assert_eq!(holiday.text, "Holiday");
    assert_eq!(key_of(flight), "2026-06-11T00:30");
    Ok(())
}

#[test]
fn an_outlook_invitation_reads_with_quoted_parameters_tabs_and_a_cut_letter() -> TestResult {
    let mut bytes = [
        "BEGIN:VCALENDAR",
        "METHOD:REQUEST",
        "BEGIN:VEVENT",
        "dtstart;tzid=\"(UTC+01:00) Berlin; Bern\":20260602T140000",
        "SUMMARY;LANGUAGE=de-DE:Zahn\n\tarzt Dr. M",
    ]
    .join("\n")
    .into_bytes();
    // An umlaut cut in two by a fold.
    bytes.extend([0xc3, b'\n', b' ', 0xbc, b'\n']);
    bytes.extend(
        [
            "UID:040000008200E0\n 0074C5B7101A82E008",
            "RRULE:FREQ=MONTHLY;INTERVAL=2;BYDAY=1TU;WKST=SU",
            "END:VEVENT",
            "END:VCALENDAR",
        ]
        .join("\n")
        .into_bytes(),
    );
    let events = read(&bytes).ok_or("a calendar file")?;
    let [event] = events.as_slice() else {
        return Err("one event".into());
    };
    assert_eq!(event.title, "Zahnarzt Dr. Mü");
    assert_eq!(event.uid, "040000008200E00074C5B7101A82E008");
    assert_eq!(event.zone.as_deref(), Some("(UTC+01:00) Berlin; Bern"));
    assert_eq!(key_of(event), "2026-06-02T14:00");
    assert_eq!(
        rule_text(event).as_deref(),
        Some("FREQ=MONTHLY;INTERVAL=2;BYDAY=1TU;WKST=SU")
    );
    assert_eq!(event.skip, None);
    Ok(())
}

#[test]
fn an_event_that_is_not_imported_says_why() -> TestResult {
    use CalendarSkip::{Cancelled, NoStart, NoTitle, Past, Repetition};
    const START: &str = "DTSTART:20260601T090000";
    const X: &str = "SUMMARY:x";
    let cases: &[(&[&str], Option<CalendarSkip>)] = &[
        (&[START, X, "STATUS:CANCELLED"], Some(Cancelled)),
        (&[X], Some(NoStart)),
        (&["DTSTART:20260231T090000", X], Some(NoStart)),
        (&["DTSTART:20260601T240000", X], Some(NoStart)),
        (&["DTSTART:tomorrow", X], Some(NoStart)),
        (&["DTSTART:2026060é", X], Some(NoStart)),
        (&[START], Some(NoTitle)),
        (&[START, r"SUMMARY: \n "], Some(NoTitle)),
        (
            &[START, X, "RRULE:FREQ=MONTHLY;BYDAY=MO,TU;BYSETPOS=-1"],
            Some(Repetition),
        ),
        (&[START, X, "RRULE:FREQ=HOURLY"], Some(Repetition)),
        // The 1st is a Monday: the app would leave it out.
        (&[START, X, "RRULE:FREQ=WEEKLY;BYDAY=TU"], Some(Repetition)),
        // Monday and Tuesday in UTC are Tuesday and Wednesday here.
        (
            &[
                "DTSTART:20260601T233000Z",
                X,
                "RRULE:FREQ=WEEKLY;BYDAY=MO,TU",
            ],
            Some(Repetition),
        ),
        (&["DTSTART:20260601T233000Z", X, "RRULE:FREQ=DAILY"], None),
        (
            &[
                "DTSTART:20260601T090000Z",
                X,
                "RRULE:FREQ=DAILY;BYHOUR=9,10",
            ],
            Some(Repetition),
        ),
        (
            &[START, X, "RRULE:FREQ=DAILY", "RRULE:FREQ=WEEKLY"],
            Some(Repetition),
        ),
        (
            &[START, X, "RRULE:FREQ=DAILY", "EXDATE:20260605T090000"],
            Some(Repetition),
        ),
        (
            &[START, X, "RECURRENCE-ID:20260601T080000"],
            Some(Repetition),
        ),
        (&["DTSTART:20260301T095900", X], Some(Past)),
        (&["DTSTART:20260301T100000", X], None),
        (&["DTSTART:20260228", X], Some(Past)),
        (&["DTSTART:20260301", X], None),
        (
            &[
                "DTSTART:20260101T090000",
                X,
                "RRULE:FREQ=DAILY;UNTIL=20260301T080000Z",
            ],
            Some(Past),
        ),
        (
            &["DTSTART:20260101T090000", X, "RRULE:FREQ=DAILY;COUNT=2"],
            Some(Past),
        ),
        (&["DTSTART:20250101T090000", X, "RRULE:FREQ=DAILY"], None),
    ];
    for (lines, skip) in cases {
        assert_eq!(single(lines)?.skip, *skip, "{lines:?}");
    }
    let called = read(&file(&[
        "BEGIN:VCALENDAR",
        "METHOD:CANCEL",
        "BEGIN:VEVENT",
        START,
        X,
        "END:VEVENT",
        "END:VCALENDAR",
    ]))
    .ok_or("a calendar file")?;
    assert_eq!(skips_of(&called), [Some(Cancelled)]);
    Ok(())
}

#[test]
fn the_end_of_a_series_past_the_last_year_stays_as_written() -> TestResult {
    let event = single(&[
        "DTSTART:20260601T090000",
        "SUMMARY:x",
        "RRULE:FREQ=DAILY;UNTIL=99991231T235959Z",
    ])?;
    assert_eq!(
        rule_text(&event).as_deref(),
        Some("FREQ=DAILY;UNTIL=99991231T235900")
    );
    Ok(())
}

#[test]
fn what_is_no_calendar_file_reads_as_none() {
    assert_eq!(read(&file(&["Buy milk", "BEGIN:VEVENT"])), None);
    assert_eq!(read(&[]), None);
    let mut zero = file(&GOOGLE);
    zero.push(0);
    assert_eq!(read(&zero), None, "no text file holds a zero");
    assert_eq!(
        read(&file(&["BEGIN:VCALENDAR", "END:VCALENDAR"])),
        Some(Vec::new())
    );
    assert_eq!(
        read(&file(&["BEGIN:VCALENDAR", "BEGIN:VEVENT", "SUMMARY:Cut"])),
        Some(Vec::new())
    );
}

#[test]
fn what_the_app_writes_reads_back() -> TestResult {
    let text = "Pills; two, with\\water\n\n  after a good long breakfast, zwölf \
                Tropfen für die müden Ohren";
    let start = Day::new(2026, 10, 24);
    let at = |hour, minute| ClockTime { hour, minute };
    let cases: [(Vec<ClockTime>, Option<&str>); 4] = [
        (vec![], None),
        (vec![at(8, 0)], None),
        (vec![at(8, 0), at(20, 30)], Some("FREQ=DAILY;COUNT=5")),
        (vec![], Some("FREQ=MONTHLY;BYDAY=-1FR;UNTIL=20270401")),
    ];
    for (times, rule) in cases {
        let rule = rule.map(Recurrence::parse).transpose()?;
        let routine = Routine {
            id: "routine:r1".into(),
            note_id: "note:n1".into(),
            schedule: Schedule::new(start, &times, rule).ok_or("a schedule")?,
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
        };
        let written = routine_events(&routine, text);
        let bytes = write_ics(&written, now(), DEFAULT_ALL_DAY_FROM).into_bytes();
        let back = read(&bytes).ok_or("a calendar file")?;
        assert_eq!(back.len(), written.len());
        for (back, written) in back.iter().zip(&written) {
            assert_eq!(back.uid, written.uid);
            assert_eq!(back.title, "Pills; two, with\\water");
            assert_eq!(back.text, text);
            assert_eq!(back.start, written.start);
            assert_eq!(rule_text(back), written.rule);
            assert_eq!(back.skip, None);
        }
    }
    Ok(())
}

#[test]
fn a_calendar_file_is_told_by_its_ending_or_its_media_type() {
    const OTHER: &str = "application/octet-stream";
    assert!(is_calendar_file("Trip.ICS", OTHER));
    assert!(is_calendar_file("invite", "Text/Calendar; method=REQUEST"));
    assert!(!is_calendar_file("ics", OTHER));
    assert!(!is_calendar_file("trip.ics.pdf", OTHER));
    assert!(!is_calendar_file("trip.txt", "text/plain"));
}

// ----------------------------------------------------------- importing

#[test]
fn each_event_becomes_a_note_with_its_reminder_filed_and_related() -> TestResult {
    let ann = device(1, "Ann")?;
    let area = Places::new(&ann).add_area("Work")?.id;
    let holder = Notes::new(&ann).capture("Calendar", Some(&area), None)?.id;
    let made = import(&ann, &holder, &file(&GOOGLE))?;
    let mut expected = Vec::new();
    for uid in ["standup", "holiday", "flight"] {
        expected.push(format!(
            "note:ics-{}",
            ids_of(&ann, &format!("{uid}@google.com"))?
        ));
    }
    assert_eq!(made, expected);
    let mut texts = Vec::new();
    let mut routines = Vec::new();
    for id in &made {
        texts.push(text_of(&ann, id)?);
        let of_note = Routines::new(&ann).of_note(id)?;
        assert_eq!(of_note.len(), 1);
        routines.extend(of_note);
        let note = Notes::new(&ann).by_id(id)?.ok_or("the Note")?;
        assert_eq!(note.place.as_deref(), Some(area.as_str()));
        let related = crate::relations::Relations::new(&ann).of(id, &HashSet::new())?;
        assert_eq!(related.len(), 1);
        assert_eq!(related[0].other.id, holder);
        assert_eq!(related[0].relation.kind, kinds::RELATED);
    }
    assert_eq!(
        texts,
        [
            "Stand-up\nRoom 4, second floor\nBring notes;\nand C:\\coffee",
            "Holiday",
            "Flight"
        ]
    );
    let once: Vec<bool> = routines.iter().map(|r| r.schedule.once()).collect();
    assert_eq!(once, [false, true, true]);
    assert_eq!(
        routines[0].schedule.rule.as_ref().map(Recurrence::format),
        Some("FREQ=WEEKLY;UNTIL=20261231T235900;BYDAY=MO".to_string())
    );
    assert_eq!(routines[2].schedule.start, Day::new(2026, 6, 11));
    assert_eq!(
        routines[2].schedule.times,
        [ClockTime {
            hour: 0,
            minute: 30
        }]
    );
    Ok(())
}

#[test]
fn from_an_unsorted_note_none_of_them_is_unsorted() -> TestResult {
    let ann = device(1, "Ann")?;
    let holder = Notes::new(&ann).capture("Calendar", None, None)?.id;
    assert_eq!(import(&ann, &holder, &file(&GOOGLE))?.len(), 3);
    let unsorted: Vec<String> = Notes::new(&ann)
        .unsorted()?
        .into_iter()
        .map(|n| n.id)
        .collect();
    assert_eq!(unsorted, [holder]);
    Ok(())
}

#[test]
fn the_same_file_again_adds_nothing_from_another_note_neither() -> TestResult {
    let ann = device(1, "Ann")?;
    let notes = Notes::new(&ann);
    let holder = notes.capture("Calendar", None, None)?.id;
    import(&ann, &holder, &file(&GOOGLE))?;
    let other = notes.capture("Again", None, None)?.id;
    let before = ann.all_entries()?.len();
    assert!(import(&ann, &holder, &file(&GOOGLE))?.is_empty());
    assert!(import(&ann, &other, &file(&GOOGLE))?.is_empty());
    assert_eq!(ann.all_entries()?.len(), before);
    assert_eq!(
        skips(&ann, &file(&GOOGLE))?,
        [Some(CalendarSkip::Already); 3]
    );
    Ok(())
}

#[test]
fn one_whose_note_went_to_the_trash_is_imported_again() -> TestResult {
    let ann = device(1, "Ann")?;
    let holder = Notes::new(&ann).capture("Calendar", None, None)?.id;
    let first = import(&ann, &holder, &file(&GOOGLE))?;
    Routines::new(&ann).trash_note(&first[1])?;
    assert_eq!(
        skips(&ann, &file(&GOOGLE))?,
        [
            Some(CalendarSkip::Already),
            None,
            Some(CalendarSkip::Already)
        ]
    );
    let again = import(&ann, &holder, &file(&GOOGLE))?;
    assert_eq!(again.len(), 1);
    assert_ne!(again[0], first[1]);
    assert_eq!(text_of(&ann, &again[0])?, "Holiday");
    assert!(import(&ann, &holder, &file(&GOOGLE))?.is_empty());
    Ok(())
}

#[test]
fn an_event_twice_in_the_file_and_one_without_an_id_come_once() -> TestResult {
    let ann = device(1, "Ann")?;
    let bytes = file(&[
        "BEGIN:VCALENDAR",
        "BEGIN:VEVENT",
        "UID:a",
        "DTSTART:20260601T090000",
        "SUMMARY:First",
        "END:VEVENT",
        "BEGIN:VEVENT",
        "UID:a",
        "DTSTART:20260602T090000",
        "SUMMARY:Second",
        "END:VEVENT",
        "BEGIN:VEVENT",
        "DTSTART:20260601T090000",
        "SUMMARY:No id",
        "END:VEVENT",
        "BEGIN:VEVENT",
        "DTSTART:20260602T090000",
        "SUMMARY:No id",
        "END:VEVENT",
        "END:VCALENDAR",
    ]);
    assert_eq!(
        skips(&ann, &bytes)?,
        [None, Some(CalendarSkip::Already), None, None]
    );
    let holder = Notes::new(&ann).capture("Calendar", None, None)?.id;
    assert_eq!(import(&ann, &holder, &bytes)?.len(), 3);
    assert!(import(&ann, &holder, &bytes)?.is_empty());
    Ok(())
}

#[test]
fn the_apps_own_export_finds_its_routines_here() -> TestResult {
    let ann = device(1, "Ann")?;
    let routines = Routines::new(&ann);
    let at = |hour| ClockTime { hour, minute: 0 };
    let daily = Schedule::new(
        Day::new(2026, 6, 1),
        &[at(8), at(20)],
        Some(Recurrence::parse("FREQ=DAILY")?),
    )
    .ok_or("a schedule")?;
    let pills = routines.create("Pills", &daily)?;
    let once = Schedule::new(Day::new(2026, 6, 2), &[], None).ok_or("a schedule")?;
    let party = routines.create("Party", &once)?;
    let bytes = routines_ics(
        [&pills, &party],
        |r| r.note_id.clone(),
        now(),
        DEFAULT_ALL_DAY_FROM,
    )
    .into_bytes();
    let already = Some(CalendarSkip::Already);
    assert_eq!(skips(&ann, &bytes)?, [already; 3]);
    routines.trash(&party.id)?;
    assert_eq!(skips(&ann, &bytes)?, [already, already, None]);
    let ben = device(2, "Ben")?;
    assert_eq!(skips(&ben, &bytes)?, [None; 3]);
    Ok(())
}

#[test]
fn a_reminder_another_persons_device_wrote_under_the_ids_counts_for_nothing() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let ids = ids_of(&ann, "holiday@google.com")?;
    let house = Places::new(&ann).add_area("Household")?;
    let area = ann.share(&house.id)?;
    invite(&ann, &ben, &area)?;
    let person = OwnProfile::new(&ben).get()?.ok_or("Ben")?.id;
    ann.set_role(&area, &person, AreaRole::Manager)?;
    exchange(&ben, &ann)?;
    let note = format!("note:ics-{ids}");
    let routine = format!("routine:ics-{ids}");
    ben.batch(|| {
        for (entity, field, value) in [
            (&note, note_keys::TYPE, note_keys::TYPE_NOTE),
            (&note, note_keys::CAPTURED, "2026-03-01T09:00:00.000Z"),
            (&note, note_keys::TEXT, "Planted"),
            (&note, note_keys::PLACE, area.as_str()),
            (&routine, routine_keys::TYPE, routine_keys::TYPE_ROUTINE),
            (&routine, routine_keys::NOTE, note.as_str()),
            (&routine, routine_keys::START, "2030-01-01"),
            (&routine, routine_keys::TIMES, ""),
        ] {
            ben.append(entity, field, Some(value), None)?;
        }
        Ok(())
    })?;
    // Ann asks this time, and gets what Ben has.
    exchange(&ann, &ben)?;
    assert!(
        Routines::new(&ann).by_id(&routine)?.is_some(),
        "Ben's Reminder is in Ann's lists"
    );
    assert_eq!(skips(&ann, &file(&GOOGLE))?, [None; 3]);
    let holder = Notes::new(&ann).capture("Calendar", None, None)?.id;
    let made = import(&ann, &holder, &file(&GOOGLE))?;
    assert_eq!(made.len(), 3);
    assert_ne!(made[1], note);
    assert_eq!(text_of(&ann, &made[1])?, "Holiday");
    assert_eq!(text_of(&ann, &note)?, "Planted");
    Ok(())
}

#[test]
fn refused_for_a_note_in_the_trash_and_one_that_is_none() -> TestResult {
    let ann = device(1, "Ann")?;
    let holder = Notes::new(&ann).capture("Calendar", None, None)?.id;
    Notes::new(&ann).trash(&holder)?;
    assert!(import(&ann, &holder, &file(&GOOGLE)).is_err());
    assert!(import(&ann, "note:none", &file(&GOOGLE)).is_err());
    Ok(())
}

#[test]
fn refused_for_a_member_of_the_shared_area_of_the_note() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let house = Places::new(&ann).add_area("Household")?;
    let area = ann.share(&house.id)?;
    let holder = Notes::new(&ann).capture("Calendar", Some(&area), None)?.id;
    invite(&ann, &ben, &area)?;
    assert!(Notes::new(&ben).by_id(&holder)?.is_some());
    let before = ben.all_entries()?.len();
    assert!(import(&ben, &holder, &file(&GOOGLE)).is_err());
    assert_eq!(ben.all_entries()?.len(), before);
    assert_eq!(import(&ann, &holder, &file(&GOOGLE))?.len(), 3);
    Ok(())
}

#[test]
fn from_a_merged_note_it_goes_to_the_one_it_was_merged_into() -> TestResult {
    let ann = device(1, "Ann")?;
    let area = Places::new(&ann).add_area("Work")?.id;
    let notes = Notes::new(&ann);
    let into = notes.capture("Trip", Some(&area), None)?.id;
    let holder = notes.capture("Calendar", Some(&area), None)?.id;
    notes.merge(&holder, &into)?;
    let made = import(&ann, &holder, &file(&GOOGLE))?;
    let related = crate::relations::Relations::new(&ann).of(&made[0], &HashSet::new())?;
    assert_eq!(related.len(), 1);
    assert_eq!(related[0].other.id, into);
    Ok(())
}

#[test]
fn what_is_no_calendar_file_imports_nothing() -> TestResult {
    let ann = device(1, "Ann")?;
    let holder = Notes::new(&ann).capture("Calendar", None, None)?.id;
    let before = ann.all_entries()?.len();
    assert!(import(&ann, &holder, &file(&["Buy milk"]))?.is_empty());
    assert_eq!(ann.all_entries()?.len(), before);
    Ok(())
}
