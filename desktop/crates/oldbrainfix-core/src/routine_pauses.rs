//! Pausing a Routine (obf-1378, ADR 0091), as the Dart core's
//! `routine_pauses.dart` has it: the person's own, on their settings, and
//! the plans have no Occurrence in it.

use std::collections::{BTreeMap, HashMap};
use std::sync::Arc;

use chrono::{DateTime, Utc};

use crate::alarms::{instant_of, start_of};
use crate::entry::Entry;
use crate::person_settings::keys::ENTITY;
use crate::routines::{Routine, Routines};
use crate::schedule::{ClockTime, Day, Occurrence, Schedule, WallClock};
use crate::settings::{DEFAULT_ALL_DAY_FROM, DeviceSettings};
use crate::store::Store;
use crate::{Error, Result};

/// Where a pause lies in the log (obf-1378, ADR 0091): on the person's
/// settings ([`ENTITY`]), one field per Routine, so it goes to the user's
/// own Devices only and only what they wrote counts.
pub mod keys {
    /// What the field of a Routine's pauses starts with, the Routine's id
    /// after it.
    pub const PREFIX: &str = "pause@";
    /// Paused until Unpause.
    pub const ON: &str = "on";
    /// What Unpause writes.
    pub const OFF: &str = "off";

    /// The field of the Routine `routine_id`'s pauses. Each entry of it
    /// starts a pause at its date, [`ON`] until Unpause or a Day as
    /// written (`2027-01-11`), the first day it runs again, or ends the
    /// one before it at its date: [`OFF`] as Unpause writes it, and any
    /// other value.
    pub fn pause(routine_id: &str) -> String {
        format!("{PREFIX}{routine_id}")
    }
}

/// One pause of a Routine, on the log's dates, as the Dart core's
/// `RoutinePause`: from `from`, when the entry that paused it was dated,
/// to the midnight `back_on` begins with, or to `ended`, when the next
/// entry of its field was dated, whichever comes first; on while both
/// are `None`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct RoutinePause {
    pub from: DateTime<Utc>,
    /// The first day it runs again; `None` until Unpause.
    pub back_on: Option<Day>,
    /// When the next entry ended it; `None` while none did.
    pub ended: Option<DateTime<Utc>>,
}

impl RoutinePause {
    /// When it ends on `wall`: at the midnight `back_on` begins with, or
    /// at `ended` when that came first; `None` while it lasts until
    /// Unpause.
    pub fn until(&self, wall: &WallClock) -> Option<DateTime<Utc>> {
        let Some(day) = self.back_on else {
            return self.ended;
        };
        let back = instant_of(day, ClockTime { hour: 0, minute: 0 }, wall);
        Some(match self.ended {
            Some(end) if end < back => end,
            _ => back,
        })
    }

    /// Whether `instant` lies in it on `wall`, its start included.
    pub fn holds(&self, instant: DateTime<Utc>, wall: &WallClock) -> bool {
        instant >= self.from && self.until(wall).is_none_or(|end| instant < end)
    }
}

/// The person's pauses (obf-1378, CONTEXT.md, Pause), by Routine, as the
/// Dart core's `RoutinePauses`: an Occurrence that starts in one of its
/// Routine's is not there for the plans. It neither rings, Re-nags nor
/// warns ahead, is not on the Agenda, never Missed and left out of the
/// Adherence; one that began before the pause stays as it is. Each
/// Device ends a pause at the midnight its back-on day begins with on its
/// own wall clock.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct RoutinePauses {
    /// Each Routine's pauses, the oldest first, by Routine id.
    pub by_routine: BTreeMap<String, Vec<RoutinePause>>,
}

impl RoutinePauses {
    /// The pauses of `routine`; none for a Reminder, which is never
    /// paused, also when it was a Routine when it was.
    pub fn of(&self, routine: &Routine) -> &[RoutinePause] {
        if routine.is_reminder() {
            return &[];
        }
        self.by_routine
            .get(&routine.id)
            .map(Vec::as_slice)
            .unwrap_or_default()
    }

    /// The pause of `routine` `instant` lies in on `wall`; `None` when
    /// none.
    pub fn holding(
        &self,
        routine: &Routine,
        instant: DateTime<Utc>,
        wall: &WallClock,
    ) -> Option<RoutinePause> {
        self.of(routine)
            .iter()
            .find(|p| p.holds(instant, wall))
            .copied()
    }

    /// Whether what of `routine` starts at `start` lies in one of its
    /// pauses on `wall`, so the plans leave it out.
    pub fn holds(&self, routine: &Routine, start: DateTime<Utc>, wall: &WallClock) -> bool {
        self.holding(routine, start, wall).is_some()
    }

    /// Whether `occurrence` of `routine` starts in one of its pauses on
    /// `wall`, an all-day one at `all_day_from` as the alarm plan has it.
    pub fn holds_occurrence(
        &self,
        routine: &Routine,
        occurrence: &Occurrence,
        wall: &WallClock,
        all_day_from: ClockTime,
    ) -> bool {
        if self.of(routine).is_empty() {
            return false;
        }
        let start = start_of(occurrence, all_day_from);
        self.holds(routine, instant_of(start.day, start.time, wall), wall)
    }

    /// The first `count` Occurrences of `schedule` on `from` or after it,
    /// within [`Schedule::LOOK_AHEAD_YEARS`], those that start in a pause
    /// of `routine` on `wall` left out, Done or not, an all-day one's at
    /// `all_day_from` (obf-1378): none after the start of a pause until
    /// Unpause. `schedule` is the Routine's own or an edit of it, as the
    /// Routine editor previews; one that happens once is a Reminder's,
    /// which is never paused. As the Dart core's `RoutinePauses.nextOf`.
    pub fn next_of(
        &self,
        routine: &Routine,
        schedule: &Schedule,
        from: Day,
        count: usize,
        wall: &WallClock,
        all_day_from: ClockTime,
    ) -> Vec<Occurrence> {
        let pauses = self.of(routine);
        if schedule.once() || pauses.is_empty() {
            return schedule.next(from, count);
        }
        // A pause until Unpause holds all that starts after the day it
        // began.
        let to = pauses
            .iter()
            .filter(|p| p.until(wall).is_none())
            .map(|p| Day::today(p.from, wall))
            .min();
        schedule.next_kept(from, count, to, |occurrence| {
            !self.holds_occurrence(routine, occurrence, wall, all_day_from)
        })
    }
}

/// The start of the pause an entry of a Routine's field opens: `ON` or
/// a Day as written; `None` for any other value.
fn opens(value: Option<&str>, at: DateTime<Utc>) -> Option<(DateTime<Utc>, Option<Day>)> {
    match value? {
        keys::ON => Some((at, None)),
        text => {
            let day = Day::parse(text)?;
            (day.to_string() == text).then_some((at, Some(day)))
        }
    }
}

/// Pausing and unpausing Routines for this person (obf-1378), as the
/// Dart core's `RoutinePausing`.
impl Routines<'_> {
    /// The person's pauses, as the user's own Devices wrote them: of each
    /// Routine's field every entry, in the log's order, starts a pause at
    /// its date or ends the one before it there. What another person's
    /// Device wrote counts for nothing; a value no app writes ends a
    /// pause and starts none.
    pub fn pauses(&self) -> Result<Arc<RoutinePauses>> {
        self.store
            .worked_out("routine_pauses", || read_pauses(self.store))
    }

    /// The pause the Routine `id` is in at the store's now, on `wall`, for
    /// its line ("Back on 11 Jan", "Paused"); `None` when it runs.
    pub fn pause_of(&self, id: &str, wall: &WallClock) -> Result<Option<RoutinePause>> {
        let Some(routine) = self.by_id(id)? else {
            return Ok(None);
        };
        Ok(self.pauses()?.holding(&routine, self.store.now(), wall))
    }

    /// Pauses the Routine `id` for this person alone, from now until the
    /// midnight `back_on` begins with on each of their Devices, or until
    /// [`Routines::unpause`] when it is `None`. While it is paused already
    /// this sets when it comes back; the same again writes nothing.
    /// [`Error::Invalid`] for an id that is no Routine or one in the
    /// trash, for a Reminder, and for a `back_on` not after today on
    /// `wall`.
    pub fn pause(&self, id: &str, back_on: Option<Day>, wall: &WallClock) -> Result<()> {
        let Some(routine) = self.by_id(id)?.filter(|r| !r.is_trashed()) else {
            return Err(Error::Invalid(format!("not a Routine: {id}")));
        };
        if routine.is_reminder() {
            return Err(Error::Invalid(format!(
                "a Reminder, which is never paused: {id}"
            )));
        }
        let now = self.store.now();
        if back_on.is_some_and(|day| day <= Day::today(now, wall)) {
            return Err(Error::Invalid("back on a day not after today".into()));
        }
        let held = self.pauses()?.holding(&routine, now, wall);
        if held.is_some_and(|p| p.ended.is_none() && p.back_on == back_on) {
            return Ok(());
        }
        let value = back_on.map_or_else(|| keys::ON.to_string(), |day| day.to_string());
        self.store
            .append(ENTITY, &keys::pause(id), Some(&value), None)
            .map(drop)
    }

    /// The first `count` Occurrences of `routine` on `from` or after it,
    /// those Tomorrow added among them, as [`RoutinePauses::next_of`]
    /// leaves them with the person's pauses on `wall` at this Device's
    /// all-day time (obf-1378): what a Session's card tells its next run
    /// from. Done and skipped ones stay. As the Dart core's
    /// `nextRunning`.
    pub fn next_running(
        &self,
        routine: &Routine,
        from: Day,
        count: usize,
        wall: &WallClock,
    ) -> Result<Vec<Occurrence>> {
        let pauses = self.pauses()?;
        let all_day = if pauses.of(routine).is_empty() {
            DEFAULT_ALL_DAY_FROM
        } else {
            DeviceSettings::new(self.store).all_day_from()?
        };
        let mut kept = pauses.next_of(routine, &routine.schedule, from, count, wall, all_day);
        for o in &routine.moved {
            if o.day >= from && !pauses.holds_occurrence(routine, o, wall, all_day) {
                kept.push(*o);
            }
        }
        kept.sort();
        kept.truncate(count);
        Ok(kept)
    }

    /// Unpause: the pause the Routine `id` is in ends now, on all of this
    /// person's Devices; what starts from now on is there again, and what
    /// started in the pause stays left out. Nothing while it is not
    /// paused.
    pub fn unpause(&self, id: &str, wall: &WallClock) -> Result<()> {
        if self.pause_of(id, wall)?.is_none() {
            return Ok(());
        }
        self.store
            .append(ENTITY, &keys::pause(id), Some(keys::OFF), None)
            .map(drop)
    }
}

fn read_pauses(store: &Store) -> Result<RoutinePauses> {
    let mut own = HashMap::new();
    let mut by_field: BTreeMap<String, Vec<Entry>> = BTreeMap::new();
    for e in store.logged_history(ENTITY)? {
        if !e.field.starts_with(keys::PREFIX) || !store.written_by_own_in(&e.device, &mut own)? {
            continue;
        }
        by_field.entry(e.field.clone()).or_default().push(e);
    }
    let mut pauses = RoutinePauses::default();
    for (field, mut entries) in by_field {
        entries.sort_by(Store::latest_wins);
        let mut found = Vec::new();
        let mut open: Option<(DateTime<Utc>, Option<Day>)> = None;
        for e in &entries {
            let at = e.date_at;
            if let Some((from, back_on)) = open
                && at > from
            {
                found.push(RoutinePause {
                    from,
                    back_on,
                    ended: Some(at),
                });
            }
            open = opens(e.value.as_deref(), at);
        }
        if let Some((from, back_on)) = open {
            found.push(RoutinePause {
                from,
                back_on,
                ended: None,
            });
        }
        if found.is_empty() {
            continue;
        }
        let id = field.get(keys::PREFIX.len()..).unwrap_or_default();
        pauses.by_routine.insert(id.to_string(), found);
    }
    Ok(pauses)
}

#[cfg(test)]
mod tests;
