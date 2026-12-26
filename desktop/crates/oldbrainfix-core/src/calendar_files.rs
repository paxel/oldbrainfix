//! Reading a calendar file (iCalendar, RFC 5545; obf-1407, ADR 0006), as
//! the Dart core's `calendar_files.dart`: the events of an attached
//! `.ics` as they would become Reminders and Routines, each that would
//! not with the reason, and their import. The other way round of
//! [`crate::ics`].
//!
//! A time in UTC is read as this Device's wall clock shows it. A time
//! without a zone, and one in a named zone (TZID), is taken as it stands:
//! the core has no table of time zones, so the zone's name goes with the
//! event ([`CalendarFileEvent::zone`]) for the screen to say.

use std::collections::{HashMap, HashSet};

use chrono::{DateTime, Datelike, TimeZone, Timelike, Utc};
use sha2::{Digest, Sha256};

use crate::entry::dart_iso;
use crate::error::{Error, Result};
use crate::imports;
use crate::notes::{Notes, keys as note_keys};
use crate::places::Places;
use crate::profile::OwnProfile;
use crate::relations::{Relation, keys as relation_keys, kinds};
use crate::routines::{Routines, keys as routine_keys};
use crate::schedule::{
    ClockTime, Day, Frequency, Occurrence, Recurrence, Schedule, Until, WallClock,
};
use crate::store::Store;
use crate::text_boxes;
use crate::text_format::{PLAIN, StoredText, VERSION};
use crate::transcript_prompts::dart_trim;

/// Why an event of a calendar file is not imported.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CalendarSkip {
    /// It was called off.
    Cancelled,
    /// It has no start, or none that reads.
    NoStart,
    /// It has no title.
    NoTitle,
    /// It repeats in a way the app has no rule for: a rule that does not
    /// read or does not fall on the event's own start, dates left out or
    /// added, or one date moved out of a series.
    Repetition,
    /// It is over: its one time, or the last of its series.
    Past,
    /// Its Reminder or Routine is here already, or the file has it twice.
    Already,
}

impl CalendarSkip {
    /// The name the Dart core's enum has for it.
    pub fn name(self) -> &'static str {
        match self {
            CalendarSkip::Cancelled => "cancelled",
            CalendarSkip::NoStart => "noStart",
            CalendarSkip::NoTitle => "noTitle",
            CalendarSkip::Repetition => "repetition",
            CalendarSkip::Past => "past",
            CalendarSkip::Already => "already",
        }
    }
}

/// One event of a calendar file as it reads.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CalendarFileEvent {
    /// The file's own id of the event; empty for one without.
    pub uid: String,
    /// Its title on one line; empty for one without.
    pub title: String,
    /// What its Note holds: the title, the place and the description,
    /// each on lines of its own; a description that starts with the
    /// title, as the app's own files have it, does not repeat it.
    pub text: String,
    /// The day it starts, with its time or all day; none for none that
    /// reads.
    pub start: Option<Occurrence>,
    /// The zone its start names (TZID), whose time is taken as it stands.
    pub zone: Option<String>,
    /// Its repetition; none for one time only, and for one the app has no
    /// rule for.
    pub rule: Option<Recurrence>,
    /// Why it is not imported; none when it is.
    pub skip: Option<CalendarSkip>,
}

impl CalendarFileEvent {
    /// When it happens; none for one without a start.
    pub fn schedule(&self) -> Option<Schedule> {
        schedule_of(self.start?, self.rule.clone())
    }

    /// What tells it apart in the file: its uid, or what it says for one
    /// without. A uid is trimmed, so none starts with a line break.
    fn key(&self) -> String {
        if !self.uid.is_empty() {
            return self.uid.clone();
        }
        format!(
            "\n{}\n{}\n{}",
            self.start.map(|s| s.key()).unwrap_or_default(),
            self.rule
                .as_ref()
                .map(Recurrence::format)
                .unwrap_or_default(),
            self.title
        )
    }
}

fn schedule_of(start: Occurrence, rule: Option<Recurrence>) -> Option<Schedule> {
    Schedule::new(start.day, start.time.as_slice(), rule)
}

/// Whether a file `name` of `media_type` is a calendar file: its name
/// ends in `.ics`, or it came as `text/calendar`.
pub fn is_calendar_file(name: &str, media_type: &str) -> bool {
    let media_type = media_type.split(';').next().unwrap_or_default();
    name.to_ascii_uppercase().ends_with(".ICS")
        || dart_trim(media_type).eq_ignore_ascii_case("text/calendar")
}

/// An event, and with one to import what its new ids end in.
type Planned = (CalendarFileEvent, Option<String>);

/// Calendar files attached to Notes: what they hold, and its import.
pub struct CalendarFiles<'a> {
    store: &'a Store,
}

impl<'a> CalendarFiles<'a> {
    pub fn new(store: &'a Store) -> CalendarFiles<'a> {
        CalendarFiles { store }
    }

    /// The events of the calendar file `bytes` in its order, each with
    /// the reason when it is not imported, as [`Self::import_into`] would
    /// now take them; none when it is no calendar file.
    pub fn read(
        &self,
        bytes: &[u8],
        wall_clock: &WallClock,
    ) -> Result<Option<Vec<CalendarFileEvent>>> {
        Ok(self
            .plan(bytes, self.store.now(), wall_clock)?
            .map(|plan| plan.into_iter().map(|(event, _)| event).collect()))
    }

    /// Imports the calendar file `bytes`, attached to the Note `note_id`:
    /// each event [`Self::read`] gives no reason against becomes a Note
    /// of its own, which holds what a Reminder has no place for (ADR
    /// 0005), with one Reminder or Routine, filed where `note_id` is and
    /// related to it, all in one batch. Returns the ids of the new Notes,
    /// in the file's order; none for a file that does not read. A merged
    /// Note stands for the one it went into. Refused, as
    /// [`Routines::spawn`], for a Note not in the lists and where this
    /// Device may not manage its Area.
    pub fn import_into(
        &self,
        note_id: &str,
        bytes: &[u8],
        wall_clock: &WallClock,
    ) -> Result<Vec<String>> {
        let s = self.store;
        let notes = Notes::new(s);
        let mut holder = notes.by_id(note_id)?;
        if let Some(into) = holder.as_ref().and_then(|n| n.merged_into.clone()) {
            holder = notes.by_id(&into)?;
        }
        let Some(holder) = holder.filter(|n| !n.is_trashed() && !n.is_merged()) else {
            return Err(Error::Invalid(format!(
                "not a Note in the lists: {note_id}"
            )));
        };
        if !s.may_manage(s.area_of(&holder.id)?.as_deref())? {
            return Err(Error::Invalid(format!(
                "not a Manager of the Area of {note_id}"
            )));
        }
        let place = match &holder.place {
            Some(held) if Places::new(s).is_place(held)? => Some(held.as_str()),
            _ => None,
        };
        let now = s.now();
        let at = dart_iso(now);
        let mut made = Vec::new();
        let plan = self.plan(bytes, now, wall_clock)?.unwrap_or_default();
        s.batch(|| {
            for (event, hash) in &plan {
                let (Some(hash), Some(schedule)) = (hash, event.schedule()) else {
                    continue;
                };
                let note = format!("note:ics-{hash}");
                let routine = format!("routine:ics-{hash}");
                let write = |entity: &str, field: &str, value: &str| -> Result<()> {
                    s.append(entity, field, Some(value), Some(now)).map(drop)
                };
                let boxed = text_boxes::convert(&event.text, PLAIN, || s.new_id())?;
                write(&note, note_keys::TYPE, note_keys::TYPE_NOTE)?;
                write(&note, note_keys::CAPTURED, &at)?;
                write(
                    &note,
                    note_keys::TEXT,
                    &StoredText::of(PLAIN, &boxed, VERSION).encode(),
                )?;
                if let Some(place) = place {
                    write(&note, note_keys::PLACE, place)?;
                }
                write(&note, note_keys::SPAWNED, &at)?;
                write(
                    &note,
                    &relation_keys::of(hash),
                    &Relation::value(kinds::RELATED, &holder.id, ""),
                )?;
                write(&routine, routine_keys::TYPE, routine_keys::TYPE_ROUTINE)?;
                write(&routine, routine_keys::NOTE, &note)?;
                write(&routine, routine_keys::START, &schedule.start.to_string())?;
                let times: Vec<String> = schedule.times.iter().map(ToString::to_string).collect();
                write(&routine, routine_keys::TIMES, &times.join(","))?;
                if let Some(rule) = &schedule.rule {
                    write(&routine, routine_keys::RULE, &rule.format())?;
                }
                made.push(note);
            }
            Ok(())
        })?;
        Ok(made)
    }

    /// The events of `bytes`, and with each one to import what its new
    /// ids end in; none when `bytes` are no calendar file.
    fn plan(
        &self,
        bytes: &[u8],
        now: DateTime<Utc>,
        wall_clock: &WallClock,
    ) -> Result<Option<Vec<Planned>>> {
        let Some(events) = read_calendar_events(bytes, now, wall_clock) else {
            return Ok(None);
        };
        let mut own = HashMap::new();
        let mut seen = HashSet::new();
        let profile = OwnProfile::new(self.store);
        let aliases = profile.aliases()?;
        let person = profile.get()?.map(|p| p.id).unwrap_or_default();
        let mut out = Vec::with_capacity(events.len());
        for mut event in events {
            if event.skip.is_some() {
                out.push((event, None));
                continue;
            }
            let key = event.key();
            let mut here = !seen.insert(key.clone()) || self.is_own_routine(&event.uid)?;
            for id in &aliases {
                here = here || self.free_ids(id, &key, &mut own)?.is_none();
            }
            let hash = if here {
                None
            } else {
                self.free_ids(&person, &key, &mut own)?
            };
            if hash.is_none() {
                event.skip = Some(CalendarSkip::Already);
            }
            out.push((event, hash));
        }
        Ok(Some(out))
    }

    /// What the ids of the event `key` end in when the Profile `person`
    /// imports it now: the same on every own Device, so two that import a
    /// file before they meet write the same Notes, and no other person's.
    /// None when it is here already: one of the user's own Devices wrote
    /// it and its Reminder is still in the lists. Ids once written that
    /// no longer are, in the trash or purged, and ids another person's
    /// Device wrote, which say nothing, are passed over for the next.
    fn free_ids(
        &self,
        person: &str,
        key: &str,
        own: &mut HashMap<String, bool>,
    ) -> Result<Option<String>> {
        let s = self.store;
        let mut n: u64 = 0;
        loop {
            let digest = hex::encode(Sha256::digest(format!("{n}\n{person}\n{key}").as_bytes()));
            let hash = digest.get(..32).unwrap_or(&digest);
            let routine = format!("routine:ics-{hash}");
            let logged = s.logged_history(&routine)?;
            if logged.is_empty() && s.logged_history(&format!("note:ics-{hash}"))?.is_empty() {
                return Ok(Some(hash.to_string()));
            }
            let mut mine = false;
            for e in &logged {
                if s.written_by_own_in(&e.device, own)? {
                    mine = true;
                    break;
                }
            }
            if mine && self.listed(&routine)? {
                return Ok(None);
            }
            n = n.saturating_add(1);
        }
    }

    /// Whether `uid` is one the app itself wrote
    /// ([`crate::ics::routine_events`]) for a Routine or Reminder in the
    /// lists here.
    fn is_own_routine(&self, uid: &str) -> Result<bool> {
        let Some(id) = uid.strip_suffix("@oldbrainfix") else {
            return Ok(false);
        };
        if !id.starts_with("routine:") {
            return Ok(false);
        }
        if self.listed(id)? {
            return Ok(true);
        }
        match id.rsplit_once('-') {
            Some((id, time)) if time.len() == 4 && time.bytes().all(|b| b.is_ascii_digit()) => {
                self.listed(id)
            }
            _ => Ok(false),
        }
    }

    /// Whether the Routine or Reminder `id` and its Note are here and not
    /// in the trash.
    fn listed(&self, id: &str) -> Result<bool> {
        let Some(routine) = Routines::new(self.store).by_id(id)? else {
            return Ok(false);
        };
        if routine.trashed.is_some() {
            return Ok(false);
        }
        Ok(Notes::new(self.store)
            .by_id(&routine.note_id)?
            .is_some_and(|n| !n.is_trashed()))
    }
}

/// The events of the calendar file `bytes` in its order, read at `now` on
/// `wall_clock`, without what a store knows of them; none when it is no
/// calendar file. Every other component (VTIMEZONE, VTODO), what is
/// nested in an event (VALARM) and every property it does not know are
/// passed over, and so is an event the file ends in the middle of.
pub fn read_calendar_events(
    bytes: &[u8],
    now: DateTime<Utc>,
    wall_clock: &WallClock,
) -> Option<Vec<CalendarFileEvent>> {
    let text = imports::decode(&unfolded(bytes))?;
    let mut is_calendar = false;
    let mut cancelled = false;
    let mut found: Vec<Properties> = Vec::new();
    let mut open: Option<Properties> = None;
    let mut nested: usize = 0;
    for line in text.split('\n') {
        let Some(property) = Property::read(line) else {
            continue;
        };
        let value = dart_trim(&property.value).to_ascii_uppercase();
        match (property.name.as_str(), &mut open) {
            ("BEGIN", _) if value == "VCALENDAR" => is_calendar = true,
            ("BEGIN", _) if value == "VEVENT" => {
                open = Some(Properties::new());
                nested = 0;
            }
            ("BEGIN", Some(_)) => nested = nested.saturating_add(1),
            ("END", Some(event)) if value == "VEVENT" => {
                found.push(std::mem::take(event));
                open = None;
            }
            ("END", _) if nested > 0 => nested = nested.saturating_sub(1),
            ("METHOD", None) if value == "CANCEL" => cancelled = true,
            (name, Some(event)) if nested == 0 => {
                // Two rules are one the app has none for.
                let name = if name == "RRULE" && event.contains_key(name) {
                    "EXRULE".to_string()
                } else {
                    name.to_string()
                };
                event.entry(name).or_insert(property);
            }
            _ => {}
        }
    }
    if !is_calendar {
        return None;
    }
    let from = moment_of(wall_clock(now));
    Some(
        found
            .iter()
            .map(|event| event_of(event, cancelled, from, wall_clock))
            .collect(),
    )
}

/// The properties of one event by name, the first of each.
type Properties = HashMap<String, Property>;

/// `wall` to the minute.
fn moment_of(wall: chrono::NaiveDateTime) -> Occurrence {
    Occurrence::new(Day::of(wall), ClockTime::new(wall.hour(), wall.minute()))
}

/// The event of the `properties`, judged at the moment `from`.
fn event_of(
    properties: &Properties,
    cancelled: bool,
    from: Occurrence,
    wall_clock: &WallClock,
) -> CalendarFileEvent {
    let text_of = |name: &str| -> String {
        let value = properties.get(name).map_or("", |p| p.value.as_str());
        dart_trim(&unescaped(value)).to_string()
    };
    let title = text_of("SUMMARY").replace('\n', " ");
    let place = text_of("LOCATION");
    let description = text_of("DESCRIPTION");
    let rest = match description.split_once('\n') {
        Some((first, more)) if dart_trim(first) == title => more,
        None if description == title => "",
        _ => description.as_str(),
    };
    let start = properties
        .get("DTSTART")
        .and_then(|p| Moment::read(p, wall_clock));
    let raw = properties.get("RRULE").map(|p| p.value.as_str());
    let rule = match (&start, raw) {
        (Some(start), Some(raw)) => rule_of(raw, start, wall_clock),
        _ => None,
    };
    let at = start.as_ref().map(|s| s.at);
    let skip = skip_of(properties, cancelled, &title, at, rule.as_ref(), from);
    let mut lines = vec![title.as_str()];
    if !place.is_empty() {
        lines.push(&place);
    }
    if !dart_trim(rest).is_empty() {
        lines.push(rest);
    }
    CalendarFileEvent {
        uid: text_of("UID"),
        text: lines.join("\n"),
        title,
        start: at,
        zone: start.and_then(|s| s.zone),
        rule,
        skip,
    }
}

/// Why the event of the `properties`, starting `at` and repeating by
/// `rule`, is not imported at the moment `from`.
fn skip_of(
    properties: &Properties,
    cancelled: bool,
    title: &str,
    at: Option<Occurrence>,
    rule: Option<&Recurrence>,
    from: Occurrence,
) -> Option<CalendarSkip> {
    let called_off = properties
        .get("STATUS")
        .is_some_and(|p| dart_trim(&p.value).eq_ignore_ascii_case("CANCELLED"));
    if cancelled || called_off {
        return Some(CalendarSkip::Cancelled);
    }
    let Some(at) = at else {
        return Some(CalendarSkip::NoStart);
    };
    if title.is_empty() {
        return Some(CalendarSkip::NoTitle);
    }
    let repeats = properties.contains_key("RRULE");
    if !repeats && over(&at, &from) {
        return Some(CalendarSkip::Past);
    }
    if (repeats && rule.is_none())
        || ["RECURRENCE-ID", "RDATE", "EXDATE", "EXRULE"]
            .iter()
            .any(|name| properties.contains_key(*name))
    {
        return Some(CalendarSkip::Repetition);
    }
    if let Some(rule) = rule {
        let schedule = schedule_of(at, Some(rule.clone()))?;
        // One more than a day has, as today's may all be over.
        let next = schedule.next(
            from.day.max(at.day),
            schedule.day_times().len().saturating_add(1),
        );
        if next.iter().all(|o| over(o, &from)) {
            return Some(CalendarSkip::Past);
        }
    }
    None
}

/// Whether `occurrence` is over at `from`: its day, or its time.
fn over(occurrence: &Occurrence, from: &Occurrence) -> bool {
    match occurrence.time {
        None => occurrence.day < from.day,
        Some(_) => occurrence < from,
    }
}

/// The rule `raw` of an event from `start` on as the app has it; none
/// when it has none that says the same.
fn rule_of(raw: &str, start: &Moment, wall_clock: &WallClock) -> Option<Recurrence> {
    let mut rule = Recurrence::parse(raw).ok()?;
    // Its days are those of UTC: named ones are others on this clock.
    if start.other_day
        && (!rule.by_day.is_empty()
            || !rule.by_month_day.is_empty()
            || !rule.by_month.is_empty()
            || matches!(rule.frequency, Frequency::Monthly | Frequency::Yearly))
    {
        return None;
    }
    // Its times are those of UTC as well.
    if start.utc && rule.times().is_some() {
        return None;
    }
    if let Some(until) = &mut rule.until {
        if start.at.time.is_none() {
            until.time = None;
        } else if let Some(end) = until.time
            && ends_in_utc(raw)
            && let Some(wall) = wall(until.day, end, wall_clock)
        {
            *until = Until {
                day: wall.day,
                time: wall.time,
            };
        }
    }
    // A calendar shows the start whatever the rule says; the app only
    // where the rule falls on it.
    let schedule = schedule_of(start.at, Some(rule.clone()))?;
    schedule.has(&start.at).then_some(rule)
}

/// Whether the UNTIL of the rule `raw` is a time in UTC.
fn ends_in_utc(raw: &str) -> bool {
    dart_trim(raw)
        .to_ascii_uppercase()
        .split(';')
        .any(|part| part.starts_with("UNTIL=") && part.ends_with('Z'))
}

/// `time` on `day` in UTC as `wall_clock` shows it; none past the years a
/// day is written with.
fn wall(day: Day, time: ClockTime, wall_clock: &WallClock) -> Option<Occurrence> {
    let utc = Utc
        .with_ymd_and_hms(
            i32::try_from(day.year).ok()?,
            day.month,
            day.day,
            time.hour,
            time.minute,
            0,
        )
        .single()?;
    let wall = wall_clock(utc);
    (1..=9999).contains(&wall.year()).then(|| moment_of(wall))
}

/// The start of an event.
struct Moment {
    at: Occurrence,
    zone: Option<String>,
    /// Whether the file has it in UTC, and whether this clock shows it on
    /// another day than UTC does.
    utc: bool,
    other_day: bool,
}

impl Moment {
    /// `YYYYMMDD`, or `YYYYMMDDTHHMMSS` with a `Z` after it for UTC.
    fn read(property: &Property, wall_clock: &WallClock) -> Option<Moment> {
        let value = dart_trim(&property.value).to_ascii_uppercase();
        let digits = |from: usize, to: usize| -> Option<&str> {
            value
                .get(from..to)
                .filter(|s| s.bytes().all(|b| b.is_ascii_digit()))
        };
        let day = Day::parse(&format!(
            "{}-{}-{}",
            digits(0, 4)?,
            digits(4, 6)?,
            digits(6, 8)?
        ))?;
        let local = |at: Occurrence, zone: Option<String>| Moment {
            at,
            zone,
            utc: false,
            other_day: false,
        };
        let rest = value.get(8..)?;
        if rest.is_empty() {
            return Some(local(Occurrence::new(day, None), None));
        }
        if !rest.starts_with('T') {
            return None;
        }
        digits(13, 15)?;
        let time = ClockTime::parse(&format!("{}:{}", digits(9, 11)?, digits(11, 13)?))?;
        match value.get(15..)? {
            "" => Some(local(
                Occurrence::new(day, Some(time)),
                property.zone.clone().filter(|z| !z.is_empty()),
            )),
            "Z" => {
                let at = wall(day, time, wall_clock)?;
                Some(Moment {
                    at,
                    zone: None,
                    utc: true,
                    other_day: at.day != day,
                })
            }
            _ => None,
        }
    }
}

/// One line of a calendar file: its name in upper case, the zone among
/// its parameters, and its value as written.
struct Property {
    name: String,
    zone: Option<String>,
    value: String,
}

impl Property {
    /// The property of the unfolded `line`; none for a line that is none.
    /// A `;` or `:` in a quoted parameter belongs to it.
    fn read(line: &str) -> Option<Property> {
        let mut quoted = false;
        let (head, value) = line.split_once(|c: char| {
            if c == '"' {
                quoted = !quoted;
            }
            c == ':' && !quoted
        })?;
        let mut quoted = false;
        let mut parts = head.split(|c: char| {
            if c == '"' {
                quoted = !quoted;
            }
            c == ';' && !quoted
        });
        let name = dart_trim(parts.next().unwrap_or_default()).to_ascii_uppercase();
        let zone = parts.find_map(|parameter| {
            let (key, zone) = parameter.split_once('=')?;
            key.eq_ignore_ascii_case("TZID")
                .then(|| dart_trim(&zone.replace('"', "")).to_string())
        });
        Some(Property {
            name,
            zone,
            value: value.to_string(),
        })
    }
}

/// `bytes` with their folded lines joined (RFC 5545, 3.1): a line break
/// with a space or a tab after it is none. Done on the bytes, as a fold
/// may cut a letter in two.
fn unfolded(bytes: &[u8]) -> Vec<u8> {
    let mut out = Vec::with_capacity(bytes.len());
    let mut rest = bytes;
    while let Some((&c, after)) = rest.split_first() {
        rest = after;
        if c == b'\n' || c == b'\r' {
            let next = match (c, after) {
                (b'\r', [b'\n', next @ ..]) => next,
                _ => after,
            };
            if let [b' ' | b'\t', next @ ..] = next {
                rest = next;
                continue;
            }
        }
        out.push(c);
    }
    out
}

/// The TEXT `value` without its escapes (RFC 5545, 3.3.11); a backslash
/// before anything else stands for itself.
fn unescaped(value: &str) -> String {
    let mut out = String::with_capacity(value.len());
    let mut chars = value.chars().peekable();
    while let Some(c) = chars.next() {
        match chars.next_if(|next| c == '\\' && matches!(next, '\\' | ';' | ',' | 'n' | 'N')) {
            Some('n' | 'N') => out.push('\n'),
            Some(escaped) => out.push(escaped),
            None => out.push(c),
        }
    }
    out
}

#[cfg(test)]
mod tests;
