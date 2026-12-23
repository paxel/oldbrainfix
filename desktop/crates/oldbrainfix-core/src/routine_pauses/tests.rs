// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use chrono::{Duration, NaiveDateTime};
use parking_lot::Mutex;

use super::*;
use crate::alarms::Alarms;
use crate::entry::parse_time;
use crate::history::MONDAY;
use crate::lan::{Joining, answer_sync_inviting, apply_answer_as, sync_request_as};
use crate::notes::Notes;
use crate::places::Places;
use crate::schedule::{Recurrence, Schedule};
use crate::shared::{AreaRole, Invite};
use crate::signing::{ImportReport, SigningKey};
use crate::store::tests::ticking;
use crate::{OwnProfile, PairedDevice};

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;
type Made<T> = std::result::Result<T, Box<dyn std::error::Error>>;

/// Central European time, as the fixtures keep it.
fn europe(utc: DateTime<Utc>) -> NaiveDateTime {
    utc.with_timezone(&chrono_tz::Europe::Berlin).naive_local()
}

fn at(hour: u32) -> ClockTime {
    ClockTime { hour, minute: 0 }
}

/// A store whose clock stands where `now` is set.
struct World {
    now: Arc<Mutex<DateTime<Utc>>>,
    store: Store,
}

impl World {
    /// Monday, 5 January 2026, 13:00 in Europe.
    fn new() -> Made<World> {
        let now = Arc::new(Mutex::new(parse_time("2026-01-05T12:00:00.000Z")?));
        let held = now.clone();
        let store = Store::in_memory(Box::new(move || *held.lock()), || {
            Ok(SigningKey::from_seed([1; 32]))
        })?;
        Ok(World { now, store })
    }

    fn set(&self, now: &str) -> TestResult {
        *self.now.lock() = parse_time(now)?;
        Ok(())
    }

    fn routines(&self) -> Routines<'_> {
        Routines::new(&self.store)
    }

    /// A Routine of a new Note `text` every day from 1 January 2026 at
    /// 08:00 and 20:00.
    fn pills(&self) -> Made<Routine> {
        let note = Notes::new(&self.store).capture("pills", None, None)?;
        let rule = Recurrence::parse("FREQ=DAILY").map_err(|e| e.to_string())?;
        let schedule =
            Schedule::new(Day::new(2026, 1, 1), &[at(8), at(20)], Some(rule)).ok_or("schedule")?;
        Ok(self.routines().spawn(&note.id, &schedule)?)
    }

    /// A Routine of a new Note "bins" every Tuesday from 6 January 2026,
    /// all day.
    fn bins(&self) -> Made<Routine> {
        let note = Notes::new(&self.store).capture("bins", None, None)?;
        let rule = Recurrence::parse("FREQ=WEEKLY").map_err(|e| e.to_string())?;
        let schedule = Schedule::new(Day::new(2026, 1, 6), &[], Some(rule)).ok_or("schedule")?;
        Ok(self.routines().spawn(&note.id, &schedule)?)
    }

    /// The keys of the next three Occurrences of `id` from Monday 5
    /// January, as a Session's card reads them.
    fn next(&self, id: &str) -> Made<Vec<String>> {
        let routines = self.routines();
        let routine = routines.by_id(id)?.ok_or("the Routine")?;
        let next = routines.next_running(&routine, Day::new(2026, 1, 5), 3, &europe)?;
        Ok(next.iter().map(Occurrence::key).collect())
    }

    /// The keys of the Occurrences of `id` the alarm plan rings.
    fn rung(&self, id: &str) -> Made<Vec<String>> {
        Ok(Alarms::new(&self.store)
            .plan(&europe)?
            .iter()
            .filter(|a| a.routine_id == id)
            .map(|a| a.occurrence.key())
            .collect())
    }

    /// The keys of the Occurrences of `id` the Missed Summary holds.
    fn missed(&self, id: &str) -> Made<Vec<String>> {
        Ok(Alarms::new(&self.store)
            .missed(&europe)?
            .routines
            .iter()
            .filter(|m| m.routine.id == id)
            .flat_map(|m| m.missed.iter().map(|o| o.occurrence.key()))
            .collect())
    }

    /// The Occurrences in the history of `id`, as "key status".
    fn history(&self, id: &str) -> Made<Vec<String>> {
        let routine = self.routines().by_id(id)?.ok_or("the Routine")?;
        Ok(self
            .routines()
            .history(&routine, &europe, MONDAY)?
            .entries
            .iter()
            .map(|e| format!("{} {}", e.occurrence.key(), e.status.name()))
            .collect())
    }
}

#[test]
fn a_pause_holds_until_unpause_and_the_same_again_writes_nothing() -> TestResult {
    let w = World::new()?;
    let pills = w.pills()?;
    let routines = w.routines();
    assert_eq!(routines.pause_of(&pills.id, &europe)?, None);
    routines.pause(&pills.id, None, &europe)?;
    let held = routines.pause_of(&pills.id, &europe)?.ok_or("paused")?;
    assert_eq!(held.from, w.store.now());
    assert_eq!(held.back_on, None);
    assert_eq!(
        w.store.current(ENTITY, &keys::pause(&pills.id))?.as_deref(),
        Some(keys::ON)
    );
    let written = w.store.all_entries()?.len();
    routines.pause(&pills.id, None, &europe)?;
    assert_eq!(w.store.all_entries()?.len(), written);

    // A month later it still holds; Unpause ends it at once.
    w.set("2026-02-05T12:00:00.000Z")?;
    assert!(routines.pause_of(&pills.id, &europe)?.is_some());
    routines.unpause(&pills.id, &europe)?;
    assert_eq!(routines.pause_of(&pills.id, &europe)?, None);
    assert_eq!(
        w.store.current(ENTITY, &keys::pause(&pills.id))?.as_deref(),
        Some(keys::OFF)
    );
    let written = w.store.all_entries()?.len();
    routines.unpause(&pills.id, &europe)?;
    assert_eq!(w.store.all_entries()?.len(), written);
    Ok(())
}

#[test]
fn a_pause_until_a_day_ends_at_the_midnight_it_begins_with() -> TestResult {
    let w = World::new()?;
    let pills = w.pills()?;
    let routines = w.routines();
    routines.pause(&pills.id, Some(Day::new(2026, 1, 9)), &europe)?;
    let held = routines.pause_of(&pills.id, &europe)?.ok_or("paused")?;
    assert_eq!(held.back_on, Some(Day::new(2026, 1, 9)));
    // 23:59 on Thursday in Europe, then midnight.
    w.set("2026-01-08T22:59:00.000Z")?;
    assert!(routines.pause_of(&pills.id, &europe)?.is_some());
    w.set("2026-01-08T23:00:00.000Z")?;
    assert_eq!(routines.pause_of(&pills.id, &europe)?, None);
    assert_eq!(
        w.rung(&pills.id)?.first().map(String::as_str),
        Some("2026-01-09T08:00")
    );
    Ok(())
}

#[test]
fn a_reminder_a_trashed_routine_and_a_day_not_after_today_are_refused() -> TestResult {
    let w = World::new()?;
    let note = Notes::new(&w.store).capture("dentist", None, None)?;
    let schedule = Schedule::new(Day::new(2026, 1, 7), &[at(10)], None).ok_or("schedule")?;
    let routines = w.routines();
    let dentist = routines.spawn(&note.id, &schedule)?;
    assert!(routines.pause(&dentist.id, None, &europe).is_err());
    // Written all the same, as a modified app would: it rings.
    w.store
        .append(ENTITY, &keys::pause(&dentist.id), Some(keys::ON), None)?;
    assert_eq!(routines.pause_of(&dentist.id, &europe)?, None);
    assert_eq!(w.rung(&dentist.id)?, ["2026-01-07T10:00"]);

    let pills = w.pills()?;
    for day in [Day::new(2026, 1, 4), Day::new(2026, 1, 5)] {
        assert!(routines.pause(&pills.id, Some(day), &europe).is_err());
    }
    assert!(
        routines
            .pause(&pills.id, Some(Day::new(2026, 1, 6)), &europe)
            .is_ok()
    );
    let bins = w.pills()?;
    routines.trash(&bins.id)?;
    assert!(routines.pause(&bins.id, None, &europe).is_err());
    assert!(routines.pause("routine:none", None, &europe).is_err());
    Ok(())
}

#[test]
fn the_plans_leave_out_what_starts_in_a_pause_and_keep_what_began_before() -> TestResult {
    let w = World::new()?;
    let pills = w.pills()?;
    let routines = w.routines();
    routines.set_heads_ups(&pills.id, &[60])?;
    // Tuesday 09:00, back on Friday.
    w.set("2026-01-06T08:00:00.000Z")?;
    routines.pause(&pills.id, Some(Day::new(2026, 1, 9)), &europe)?;
    // This morning's began before: it Re-nags on; the next rings Friday.
    assert_eq!(
        w.rung(&pills.id)?.get(..2),
        Some(
            &[
                "2026-01-06T08:00".to_string(),
                "2026-01-09T08:00".to_string()
            ][..]
        )
    );
    let warned: Vec<String> = Alarms::new(&w.store)
        .heads_ups(&europe)?
        .iter()
        .map(|h| h.occurrence.key())
        .collect();
    assert_eq!(warned.first().map(String::as_str), Some("2026-01-09T08:00"));
    let agenda = routines.agenda(&europe)?;
    let keys_of = |rows: &[crate::routines::AgendaRow]| -> Vec<String> {
        rows.iter().map(|r| r.occurrence.key()).collect()
    };
    assert_eq!(keys_of(&agenda.today_rows), ["2026-01-06T08:00"]);
    assert!(agenda.tomorrow_rows.is_empty());
    // Its notifications showing may close.
    assert!(Alarms::new(&w.store).recently_done(&europe)?.contains(&(
        pills.id.clone(),
        Occurrence::new(Day::new(2026, 1, 7), Some(at(8)))
    )));

    // Friday 13:00: only what began before the pause was Missed.
    w.set("2026-01-09T12:00:00.000Z")?;
    assert_eq!(
        w.missed(&pills.id)?,
        ["2026-01-06T08:00", "2026-01-05T20:00"]
    );
    let open: Vec<String> = Alarms::new(&w.store)
        .open_of(&pills.note_id, &europe)?
        .iter()
        .map(|o| format!("{} {}", o.occurrence.key(), o.missed))
        .collect();
    assert_eq!(open, ["2026-01-09T08:00 false"]);
    assert_eq!(
        w.history(&pills.id)?,
        [
            "2026-01-05T20:00 missed",
            "2026-01-06T08:00 missed",
            "2026-01-09T08:00 open",
            "2026-01-09T20:00 coming",
        ]
    );
    let routine = routines.by_id(&pills.id)?.ok_or("the Routine")?;
    let week = routines.history(&routine, &europe, MONDAY)?.this_week;
    assert_eq!((week.done, week.missed, week.skipped), (0, 2, 0));
    assert_eq!(
        keys_of(&routines.agenda(&europe)?.today_rows),
        ["2026-01-09T08:00", "2026-01-09T20:00"]
    );
    Ok(())
}

#[test]
fn what_is_done_in_a_pause_stays_done() -> TestResult {
    let w = World::new()?;
    let pills = w.pills()?;
    let routines = w.routines();
    let morning = Occurrence::new(Day::new(2026, 1, 6), Some(at(8)));
    routines.mark_done(&pills.id, &morning, None)?;
    routines.pause(&pills.id, Some(Day::new(2026, 1, 8)), &europe)?;
    w.set("2026-01-06T12:00:00.000Z")?;
    let entries = w.history(&pills.id)?;
    assert!(entries.contains(&"2026-01-06T08:00 done".to_string()));
    assert!(!entries.iter().any(|e| e.starts_with("2026-01-06T20:00")));
    assert_eq!(
        routines
            .agenda(&europe)?
            .today_rows
            .iter()
            .map(|r| r.occurrence.key())
            .collect::<Vec<_>>(),
        ["2026-01-06T08:00"]
    );
    Ok(())
}

#[test]
fn unpause_and_a_later_pause_keep_what_an_earlier_pause_left_out() -> TestResult {
    let w = World::new()?;
    let pills = w.pills()?;
    let routines = w.routines();
    w.set("2026-01-06T08:00:00.000Z")?;
    routines.pause(&pills.id, None, &europe)?;
    // Thursday 13:00: Unpause.
    w.set("2026-01-08T12:00:00.000Z")?;
    routines.unpause(&pills.id, &europe)?;
    w.set("2026-01-09T12:00:00.000Z")?;
    let missed = ["2026-01-08T20:00", "2026-01-06T08:00", "2026-01-05T20:00"];
    assert_eq!(w.missed(&pills.id)?, missed);
    // Paused again, until Unpause: the first pause still leaves out
    // what started in it.
    routines.pause(&pills.id, None, &europe)?;
    let pauses = routines.pauses()?;
    assert_eq!(pauses.by_routine.get(&pills.id).map(Vec::len), Some(2));
    assert_eq!(w.missed(&pills.id)?, missed);
    Ok(())
}

#[test]
fn the_month_calendar_leaves_out_what_starts_in_a_pause_unless_it_is_done() -> TestResult {
    let w = World::new()?;
    let bins = w.bins()?;
    let routines = w.routines();
    let thirteenth = Occurrence::new(Day::new(2026, 1, 13), None);
    routines.mark_done(&bins.id, &thirteenth, None)?;
    routines.pause(&bins.id, Some(Day::new(2026, 1, 20)), &europe)?;
    let id = &bins.id;
    let marked: Vec<String> = routines
        .month_marks(2026, 1, &europe)?
        .iter()
        .flat_map(|(day, rows)| {
            rows.iter()
                .filter(move |r| r.routine.id == *id)
                .map(move |_| day.to_string())
        })
        .collect();
    assert_eq!(marked, ["2026-01-13", "2026-01-20", "2026-01-27"]);
    Ok(())
}

#[test]
fn the_next_occurrences_start_after_a_pause_and_none_follow_one_until_unpause() -> TestResult {
    let w = World::new()?;
    let pills = w.pills()?;
    let routines = w.routines();
    assert_eq!(
        w.next(&pills.id)?,
        ["2026-01-05T08:00", "2026-01-05T20:00", "2026-01-06T08:00"]
    );
    routines.pause(&pills.id, Some(Day::new(2026, 1, 9)), &europe)?;
    // This morning's began before it.
    assert_eq!(
        w.next(&pills.id)?,
        ["2026-01-05T08:00", "2026-01-09T08:00", "2026-01-09T20:00"]
    );
    routines.pause(&pills.id, None, &europe)?;
    assert_eq!(w.next(&pills.id)?, ["2026-01-05T08:00"]);
    Ok(())
}

#[test]
fn what_tomorrow_added_counts_among_the_next_and_is_left_out_in_a_pause_too() -> TestResult {
    let w = World::new()?;
    let bins = w.bins()?;
    let routines = w.routines();
    for day in [6, 13] {
        let skipped = Occurrence::new(Day::new(2026, 1, day), None);
        routines.tomorrow(&bins.id, &skipped, None)?;
    }
    routines.pause(&bins.id, Some(Day::new(2026, 1, 8)), &europe)?;
    assert_eq!(
        w.next(&bins.id)?,
        ["2026-01-13", "2026-01-14", "2026-01-20"]
    );
    Ok(())
}

#[test]
fn an_edit_previews_without_a_pause_and_one_into_a_reminder_is_not_paused() -> TestResult {
    let w = World::new()?;
    let pills = w.pills()?;
    let routines = w.routines();
    routines.pause(&pills.id, Some(Day::new(2026, 1, 9)), &europe)?;
    let pauses = routines.pauses()?;
    let preview = |schedule: &Schedule| -> Vec<String> {
        let from = Day::new(2026, 1, 6);
        pauses
            .next_of(&pills, schedule, from, 3, &europe, DEFAULT_ALL_DAY_FROM)
            .iter()
            .map(Occurrence::key)
            .collect()
    };
    let rule = Recurrence::parse("FREQ=DAILY").map_err(|e| e.to_string())?;
    let daily = Schedule::new(Day::new(2026, 1, 1), &[at(9)], Some(rule)).ok_or("schedule")?;
    assert_eq!(
        preview(&daily),
        ["2026-01-09T09:00", "2026-01-10T09:00", "2026-01-11T09:00"]
    );
    let once = Schedule::new(Day::new(2026, 1, 7), &[at(9)], None).ok_or("schedule")?;
    assert_eq!(preview(&once), ["2026-01-07T09:00"]);
    Ok(())
}

#[test]
fn a_value_no_app_writes_ends_a_pause_and_starts_none() -> TestResult {
    let w = World::new()?;
    let pills = w.pills()?;
    let raw = |value: &str| -> TestResult {
        w.store
            .append(ENTITY, &keys::pause(&pills.id), Some(value), None)?;
        Ok(())
    };
    for value in ["2027-1-9", "yes", "2027-02-30", "2026-01-09T00:00:00.000Z"] {
        raw(value)?;
        assert_eq!(w.routines().pause_of(&pills.id, &europe)?, None, "{value}");
    }
    raw(keys::ON)?;
    w.set("2026-01-06T12:00:00.000Z")?;
    raw("Rude")?;
    assert_eq!(w.routines().pause_of(&pills.id, &europe)?, None);
    let pauses = w.routines().pauses()?;
    let [kept] = pauses
        .by_routine
        .get(&pills.id)
        .ok_or("a pause")?
        .as_slice()
    else {
        return Err("one pause".into());
    };
    assert_eq!(kept.ended, Some(w.store.now()));
    Ok(())
}

#[test]
fn an_ai_task_never_writes_a_pause() -> TestResult {
    let w = World::new()?;
    let pills = w.pills()?;
    let task = w.store.open_ai_task()?;
    for value in [keys::ON, keys::OFF, "2026-01-09"] {
        let drafted = w.store.drafting(&task, || {
            w.store
                .append(ENTITY, &keys::pause(&pills.id), Some(value), None)
                .map(drop)
        });
        assert!(drafted.is_err(), "{value}");
    }
    assert!(w.store.ai_review(&task)?.is_empty());
    assert_eq!(w.routines().pause_of(&pills.id, &europe)?, None);
    Ok(())
}

#[test]
fn ask_reads_a_pause_only_while_it_holds() -> TestResult {
    use crate::ai_tools::ToolContent;
    let w = World::new()?;
    let pills = w.pills()?;
    let listed = || -> Made<serde_json::Value> {
        let out = w
            .store
            .ask_tool("list_routines", &serde_json::json!({}), &europe, &mut None)?;
        let [ToolContent::Text(text)] = &out.content[..] else {
            return Err("no text".into());
        };
        let all: serde_json::Value = serde_json::from_str(text)?;
        let Some(first) = all.get(0).cloned() else {
            return Err("a Routine".into());
        };
        Ok(first)
    };
    let first = listed()?;
    assert!(first.get("paused").is_none());
    assert!(first.get("backOn").is_none());
    w.routines()
        .pause(&pills.id, Some(Day::new(2026, 1, 9)), &europe)?;
    let paused = listed()?;
    assert_eq!(paused["paused"], serde_json::json!(true));
    assert_eq!(paused["backOn"], serde_json::json!("2026-01-09"));
    w.routines().pause(&pills.id, None, &europe)?;
    let paused = listed()?;
    assert_eq!(paused["paused"], serde_json::json!(true));
    assert!(paused.get("backOn").is_none());
    Ok(())
}

// ------------------------------------------------ Between Devices

/// One clock for every Device of a test, a second further at each
/// reading, so what was written later wins everywhere.
static TICKS: std::sync::atomic::AtomicI64 = std::sync::atomic::AtomicI64::new(0);

fn device(seed: u8, name: &str) -> Made<Store> {
    let start = ticking()();
    let clock: crate::Clock = Box::new(move || {
        let n = TICKS.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
        start + Duration::seconds(n)
    });
    let store = Store::in_memory(clock, move || Ok(SigningKey::from_seed([seed; 32])))?;
    OwnProfile::new(&store).apply_defaults(name, None)?;
    Ok(store)
}

fn remember(store: &Store, peer: &Store) -> TestResult {
    store.remember_device(&PairedDevice {
        id: peer.device_id()?,
        name: String::new(),
        fingerprint: String::new(),
        host: None,
        port: None,
        last_sync: store.now(),
        shared: true,
    })?;
    Ok(())
}

/// Ann's Household shared with Ben as a Member, and a Routine of hers in
/// it.
fn household() -> Made<(Store, Store, Routine)> {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let house = Places::new(&ann).add_area("Household")?;
    let area = ann.share(&house.id)?;
    let note = Notes::new(&ann).capture("Bins out", Some(&area), None)?;
    let rule = Recurrence::parse("FREQ=DAILY").map_err(|e| e.to_string())?;
    let start = Day::today(ann.now(), &europe);
    let schedule = Schedule::new(start, &[at(20)], Some(rule)).ok_or("schedule")?;
    let bins = Routines::new(&ann).spawn(&note.id, &schedule)?;
    let invite = Invite {
        area,
        role: AreaRole::Member,
    };
    let request = sync_request_as(
        &ben,
        &ann.version_vector()?,
        "Phone",
        &ann.device_id()?,
        "",
        Joining::Invited,
    )?;
    let (answer, _) =
        answer_sync_inviting(&ann, &request, "Desk", Some(&invite))?.ok_or("an answer")?;
    apply_answer_as(&ben, &answer, true, None)?;
    remember(&ann, &ben)?;
    remember(&ben, &ann)?;
    Ok((ann, ben, bins))
}

#[test]
fn a_pause_another_persons_device_wrote_counts_for_nothing() -> TestResult {
    let (ann, ben, bins) = household()?;
    // As a modified app would: Ben slips a pause of Ann's Routine into
    // her log.
    let forged = ben.append(ENTITY, &keys::pause(&bins.id), Some(keys::ON), None)?;
    let mut report = ImportReport::default();
    ann.apply_entries(&[forged.wire()], &[], Some(&ben.device_id()?), &mut report)?;
    assert!(Routines::new(&ann).pauses()?.by_routine.is_empty());
    assert_eq!(Routines::new(&ann).pause_of(&bins.id, &europe)?, None);
    Ok(())
}

#[test]
fn a_pause_in_a_shared_area_is_this_persons_alone() -> TestResult {
    let (ann, ben, bins) = household()?;
    Routines::new(&ann).pause(&bins.id, None, &europe)?;
    assert!(Alarms::new(&ann).plan(&europe)?.is_empty());
    let request =
        crate::lan::sync_request(&ben, &ann.version_vector()?, "Phone", &ann.device_id()?, "")?;
    let (answer, _) = crate::lan::answer_sync(&ann, &request, "Desk")?.ok_or("an answer")?;
    apply_answer_as(&ben, &answer, true, None)?;
    assert!(ben.logged_history(ENTITY)?.is_empty());
    assert_eq!(Routines::new(&ben).pause_of(&bins.id, &europe)?, None);
    assert!(
        Alarms::new(&ben)
            .plan(&europe)?
            .iter()
            .any(|a| a.routine_id == bins.id)
    );
    Ok(())
}
