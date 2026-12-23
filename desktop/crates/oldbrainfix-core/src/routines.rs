//! Routines and Reminders as the Dart core's `routines.dart` reads and
//! writes them: spawned from a Note (ADR 0005), on a fixed schedule (ADR
//! 0006), each Occurrence checked off on its own, with a Re-nag interval
//! and Escalation of their own, and a trash. Every write appends the same
//! entries, in the same order and read from the clock as often, as the
//! Dart core's.

use std::cmp::Ordering;
use std::collections::{BTreeMap, BTreeSet, HashMap};

use chrono::{DateTime, Duration, Utc};
use sha2::{Digest, Sha256};

use crate::checklists::{LineChecks, keys as checklist_keys};
use crate::entry::{Entry, dart_iso, parse_time};
use crate::note_kinds::NoteKind;
use crate::notes::{Note, Notes, clean_name, keys as note_keys};
use crate::person_settings::PersonSettings;
use crate::saturating::SaturatingAdd;
use crate::schedule::{ClockTime, Day, Occurrence, Recurrence, Schedule, WallClock};
use crate::sessions::{SessionMarks, keys as session_keys};
use crate::settings::{DEFAULT_ALL_DAY_FROM, DeviceSettings};
use crate::store::{Fields, Store, utf16_cmp};
use crate::transcript_prompts::{dart_trim, lower};
use crate::{Error, Result};

/// Field keys of a Routine.
pub mod keys {
    pub const TYPE: &str = "$type";
    pub const TYPE_ROUTINE: &str = "routine";
    /// The Note the Routine was spawned from (ADR 0005).
    pub const NOTE: &str = "note";
    /// The schedule's start day, `YYYY-MM-DD`.
    pub const START: &str = "start";
    /// The schedule's times as `HH:MM` joined by commas; empty for all day.
    pub const TIMES: &str = "times";
    /// The schedule's rule as an RRULE value; absent for a Reminder.
    pub const RULE: &str = "rule";
    /// The version of the schedule's structure (ADR 0034): version 1
    /// holds [`START`], [`TIMES`] and [`RULE`]; it is the default and never
    /// written, so it is absent.
    pub const SCHEDULE_VERSION: &str = "scheduleVersion";
    /// Prefix of the field marking an Occurrence Done, keyed by its
    /// wall-clock key; the value is when it was checked off.
    pub const DONE_PREFIX: &str = "done@";
    /// Prefix of the field marking an Occurrence skipped (CONTEXT.md,
    /// Skip), keyed as [`DONE_PREFIX`]: the value is when it was skipped,
    /// followed by a space and [`TOMORROW_MARK`] when Not today ▸
    /// Tomorrow added a one-time Occurrence the day after at the same
    /// time; null when it was unskipped again. The moved Occurrence is
    /// never written: it follows from the key (ADR 0006).
    pub const SKIP_PREFIX: &str = "skip@";
    /// The word after the moment in a skip value written by Tomorrow.
    pub const TOMORROW_MARK: &str = "tomorrow";
    /// The Routine's own Re-nag interval in minutes, part of its Ring
    /// (obf-1257).
    pub const RENAG: &str = "renag";
    /// After how many ignored Re-nags the Routine escalates, part of its
    /// Ring (obf-1257).
    pub const ESCALATION: &str = "escalation";
    /// What the Routine rings with on every Device: a shipped sound by its
    /// name, one of [`super::SHIPPED_SOUNDS`] (obf-1256, ADR 0086), or a
    /// sound of one's own, [`OWN_SOUND_PREFIX`] and the hash of its bytes
    /// (obf-1258); absent or null when each Device rings its own.
    pub const SOUND: &str = "sound";
    /// What [`SOUND`] starts with when it names a sound of one's own, 64
    /// lowercase hex digits after it: the SHA-256 of its bytes (obf-1258).
    pub const OWN_SOUND_PREFIX: &str = "own:";
    /// Prefix of the field holding a sound of one's own, its hash after it
    /// (obf-1258, ADR 0086): what the Device that made it wrote down, as
    /// [`super::OwnSound::value`]. Its bytes are the blob
    /// [`super::OWN_SOUND_KIND`] of that hash; null lets them go (ADR
    /// 0020).
    pub const SOUND_FILE_PREFIX: &str = "sound:";
    /// The version of the Ring's structure (ADR 0034): version 1 holds
    /// [`SOUND`], [`RENAG`] and [`ESCALATION`] (obf-1257), and the sounds
    /// of one's own of [`SOUND_FILE_PREFIX`] (obf-1258); it is the default
    /// and never written, so it is absent.
    pub const RING_VERSION: &str = "ringVersion";
    /// When the Routine was moved to the trash.
    pub const TRASHED: &str = "trashed";
    /// The Note the Routine went to the trash with.
    pub const TRASHED_WITH: &str = "trashedWith";
    /// On a Routine made for a Person's birthday (obf-1243, ADR 0076):
    /// the birthday it follows, as `person:birthday` holds it. A new
    /// birthday moves the Routines of its Note that hold one and are not
    /// in the trash; absent on every other Routine.
    pub const BIRTHDAY: &str = "birthday";
    /// The fields that make up the schedule.
    pub const SCHEDULE_FIELDS: [&str; 4] = [START, TIMES, RULE, SCHEDULE_VERSION];

    /// The field marking `occurrence` Done.
    pub fn done(occurrence: &crate::schedule::Occurrence) -> String {
        format!("{DONE_PREFIX}{}", occurrence.key())
    }

    /// The field marking `occurrence` skipped.
    pub fn skip(occurrence: &crate::schedule::Occurrence) -> String {
        format!("{SKIP_PREFIX}{}", occurrence.key())
    }

    /// The field holding the sound of one's own `hash` (obf-1258).
    pub fn sound_file(hash: &str) -> String {
        format!("{SOUND_FILE_PREFIX}{hash}")
    }
}

/// Refuses a change to the Ring of `routine` while it is of a later
/// version ([`Routine::ring_newer`]): nothing here changes it.
fn refuse_newer_ring(routine: &Routine) -> Result<()> {
    if routine.ring_newer {
        return Err(Error::Invalid(format!(
            "the Ring of {} is of a structure not known here",
            routine.id
        )));
    }
    Ok(())
}

/// The sounds that ship with Old Brain Fix, gentle to urgent, by the
/// names a Routine's Ring stores ([`keys::SOUND`], obf-1256): `chime` is
/// the app's own alarm sound, the others are synthesized beside it by
/// `tool/alarm_sound.py`.
pub const SHIPPED_SOUNDS: [&str; 6] = ["chime", "bell", "marimba", "pulse", "rising", "urgent"];

/// The kind of blob a sound of one's own is kept as, `sound/<hash>`
/// (obf-1258, ADR 0086): AAC in `.m4a`, synced, backed up and let go as a
/// Note's photo is.
pub const OWN_SOUND_KIND: &str = "sound";

/// How long a sound of one's own lasts at most, in milliseconds: it must
/// be under it (obf-1258).
pub const OWN_SOUND_MAX_MS: i64 = 30_000;

/// The most bytes a sound of one's own may weigh (obf-1258): 4 MiB, far
/// more than 30 seconds of AAC take.
pub const OWN_SOUND_MAX_BYTES: usize = 4 << 20;

/// The largest length a sound of one's own is read as: what a double
/// holds exactly, so both cores read the same.
const MAX_MS_READ: u64 = 1 << 53;

/// The hash a sound of one's own `sound` names, as a Routine's
/// [`keys::SOUND`] or a planned alarm's sound holds it:
/// [`keys::OWN_SOUND_PREFIX`] and 64 lowercase hex digits (obf-1258).
/// `None` for anything else, a shipped sound and a malformed one included.
pub fn own_sound_of(sound: Option<&str>) -> Option<&str> {
    let hash = sound?.strip_prefix(keys::OWN_SOUND_PREFIX)?;
    let hex = hash.len() == 64
        && hash
            .bytes()
            .all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b));
    hex.then_some(hash)
}

/// Whether `bytes` are an ISO media file, as an `.m4a` is: `ftyp` at
/// byte 4 (obf-1258).
pub fn is_iso_media(bytes: &[u8]) -> bool {
    bytes.get(4..8) == Some(b"ftyp".as_slice())
}

/// A sound of one's own a Routine rings with (CONTEXT.md, Ring; obf-1258,
/// ADR 0086), as the Dart core's `OwnSound`: a file picked or a recording
/// made, under 30 seconds, its bytes the blob [`OWN_SOUND_KIND`] of
/// `hash`. `name` and `ms` are what the Device that made it wrote in its
/// field ([`keys::sound_file`]). Another person's Device may have written
/// that, so it is read as data only, as an attachment's is: a name
/// without folders or control characters, a length that is a whole
/// number.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct OwnSound {
    /// The SHA-256 of its bytes, 64 lowercase hex digits.
    pub hash: String,
    /// The name of the file it was picked as ([`clean_name`]); `None` for
    /// a recording, and when none reads.
    pub name: Option<String>,
    /// How long it lasts in whole milliseconds; `None` when that does not
    /// read.
    pub ms: Option<i64>,
}

impl OwnSound {
    /// The sound of one's own `hash` from the `value` of its field,
    /// `None` when there is none: whatever does not read is left `None`,
    /// never an error.
    pub fn read(hash: &str, value: Option<&str>) -> OwnSound {
        let json = value.and_then(|v| serde_json::from_str::<serde_json::Value>(v).ok());
        let object = json.as_ref().and_then(serde_json::Value::as_object);
        let field = |key: &str| object.and_then(|o| o.get(key));
        let name = clean_name(field("name").and_then(|v| v.as_str()).unwrap_or(""));
        OwnSound {
            hash: hash.to_string(),
            name: (!name.is_empty()).then_some(name),
            ms: field("ms")
                .and_then(serde_json::Value::as_u64)
                .filter(|n| *n <= MAX_MS_READ)
                .and_then(|n| i64::try_from(n).ok()),
        }
    }

    /// The value of its field: JSON, keys sorted, `name` and `ms` only
    /// when there are.
    pub fn value(&self) -> String {
        let mut out = serde_json::Map::new();
        if let Some(ms) = self.ms {
            out.insert("ms".into(), ms.into());
        }
        if let Some(name) = &self.name {
            out.insert("name".into(), name.clone().into());
        }
        serde_json::Value::Object(out).to_string()
    }
}

/// A Routine's Ring as a Pack or a Sent Item carries it to another
/// person (obf-1259, ADR 0043, 0015), as the Dart core's `RingCopy`: its
/// sound, its Re-nag interval and its Escalation, a sound of one's own
/// with its bytes. In the file it is the Routine's `ring`, keys sorted:
/// `escalation` and `renag` whole numbers from 1, `sound` a shipped name
/// or [`keys::OWN_SOUND_PREFIX`] and its hash, and with that `own`,
/// `{"bytes":…,"ms":…,"name":…}`. A part the Ring does not have is not
/// written, and a Routine without any carries no `ring`, so its file is
/// as before. The Ring's version is `v`, 1 when absent and never written
/// (ADR 0034); a later one is read as `later` and nothing of it is taken.
#[derive(Debug, Clone, PartialEq, Eq, Default)]
pub struct RingCopy {
    /// The sound by the name the Routine stores ([`keys::SOUND`]).
    pub sound: Option<String>,
    /// The Re-nag interval in minutes.
    pub renag: Option<i64>,
    /// After how many ignored Re-nags it escalates.
    pub escalation: Option<i64>,
    /// The sound of one's own `sound` names, with the name and length its
    /// field holds; `None` for any other sound.
    pub own: Option<OwnSound>,
    /// The bytes of `own` when they are at hand: read from the file, or
    /// for a Sent Item from this Device; a Pack's are read when it is
    /// written.
    pub bytes: Option<Vec<u8>>,
    /// How many bytes `own` has; 0 without it.
    pub size: usize,
    /// Whether it is of a later version this one does not know: nothing
    /// of it is taken, and nothing here changes for it.
    pub later: bool,
}

impl RingCopy {
    /// The Ring of `routine` as it travels, `None` when it has no part. A
    /// sound of one's own goes only with its bytes, `bytes` or `size` of
    /// them read later; without them the Ring goes without its sound. A
    /// Ring of a later version goes as it rings here
    /// ([`Routine::ring_newer`]): its Re-nag and Escalation, no sound.
    pub fn of(routine: &Routine, bytes: Option<Vec<u8>>, size: Option<usize>) -> Option<RingCopy> {
        let own = routine.own_sound.clone();
        let held = own
            .as_ref()
            .and_then(|_| bytes.as_ref().map(Vec::len).or(size));
        let sound = if own.is_some() && held.is_none() {
            None
        } else {
            routine.sound.clone()
        };
        let with = sound.is_some();
        let ring = RingCopy {
            sound,
            renag: routine.renag.map(|r| r.num_minutes()),
            escalation: routine.escalation,
            own: own.filter(|_| with),
            bytes: bytes.filter(|_| with),
            size: if with { held.unwrap_or(0) } else { 0 },
            later: false,
        };
        (ring.sound.is_some() || ring.renag.is_some() || ring.escalation.is_some()).then_some(ring)
    }

    /// The parts a Routine holds in its log, by their fields, as the log
    /// holds them: `None` for a part it does not have.
    pub fn parts(&self) -> [(&'static str, Option<String>); 3] {
        [
            (keys::SOUND, self.sound.clone()),
            (keys::RENAG, self.renag.map(|n| n.to_string())),
            (keys::ESCALATION, self.escalation.map(|n| n.to_string())),
        ]
    }

    /// As the file holds it, keys sorted; with `with_bytes` the bytes of
    /// a sound of one's own, `bytes` or read by `bytes_of`, else without
    /// them (to count a Pack's size). A Ring of a later version holds
    /// nothing this version can write: an empty object.
    pub fn to_json(
        &self,
        with_bytes: bool,
        bytes_of: &dyn Fn(&str) -> Option<Vec<u8>>,
    ) -> Result<serde_json::Value> {
        use base64::Engine;
        use base64::engine::general_purpose::STANDARD as BASE64;
        let mut out = serde_json::Map::new();
        if let Some(escalation) = self.escalation {
            out.insert("escalation".into(), escalation.into());
        }
        if let Some(own) = &self.own {
            let mut o = serde_json::Map::new();
            if with_bytes {
                let bytes = match &self.bytes {
                    Some(bytes) => bytes.clone(),
                    None => bytes_of(&own.hash)
                        .ok_or_else(|| Error::Invalid(format!("no bytes of sound {}", own.hash)))?,
                };
                o.insert("bytes".into(), BASE64.encode(bytes).into());
            }
            if let Some(ms) = own.ms {
                o.insert("ms".into(), ms.into());
            }
            if let Some(name) = &own.name {
                o.insert("name".into(), name.clone().into());
            }
            out.insert("own".into(), serde_json::Value::Object(o));
        }
        if let Some(renag) = self.renag {
            out.insert("renag".into(), renag.into());
        }
        if let Some(sound) = &self.sound {
            out.insert("sound".into(), sound.clone().into());
        }
        Ok(serde_json::Value::Object(out))
    }

    /// The Ring `json` holds; `None` when it is damaged, as the Dart
    /// core's `RingCopy.fromJson`: no object, a Re-nag or Escalation that
    /// is no whole number from 1, a sound that is no string, a sound of
    /// one's own without bytes, or with bytes that are more than
    /// [`OWN_SOUND_MAX_BYTES`], no ISO media file or not the hash it
    /// names, or as long as [`OWN_SOUND_MAX_MS`] or longer, or `own`
    /// beside any other sound. A `v` other than the whole number 1 is a
    /// later version, and so is a sound that is none of
    /// [`SHIPPED_SOUNDS`] and no sound of one's own.
    pub fn from_json(json: &serde_json::Value) -> Option<RingCopy> {
        use base64::Engine;
        use base64::engine::general_purpose::STANDARD as BASE64;
        use serde_json::Value;
        let json = json.as_object()?;
        let later = RingCopy {
            later: true,
            ..RingCopy::default()
        };
        if json.get("v").is_some_and(|v| v.as_i64() != Some(1)) {
            return Some(later);
        }
        let count = |key: &str| -> Option<Option<i64>> {
            match json.get(key) {
                None => Some(None),
                Some(v) => v.as_i64().filter(|n| *n >= 1).map(Some),
            }
        };
        let renag = count("renag")?;
        let escalation = count("escalation")?;
        let sound = match json.get("sound") {
            None => None,
            Some(Value::String(s)) => Some(s.clone()),
            Some(_) => return None,
        };
        let hash = own_sound_of(sound.as_deref()).map(str::to_string);
        let own_json = json.get("own");
        if hash.is_none() != own_json.is_none() {
            return None;
        }
        if let Some(s) = &sound
            && hash.is_none()
            && !SHIPPED_SOUNDS.contains(&s.as_str())
        {
            return Some(later);
        }
        let mut own = None;
        let mut bytes = None;
        if let (Some(hash), Some(o)) = (&hash, own_json) {
            let b = o.as_object()?.get("bytes")?.as_str()?;
            let read = BASE64.decode(b).ok()?;
            if read.len() > OWN_SOUND_MAX_BYTES
                || !is_iso_media(&read)
                || hex::encode(Sha256::digest(&read)) != *hash
            {
                return None;
            }
            let ms = match o.get("ms") {
                None => None,
                Some(v) => Some(v.as_i64().filter(|n| (0..OWN_SOUND_MAX_MS).contains(n))?),
            };
            let name = match o.get("name") {
                None => String::new(),
                Some(Value::String(n)) => clean_name(n),
                Some(_) => return None,
            };
            own = Some(OwnSound {
                hash: hash.clone(),
                name: (!name.is_empty()).then_some(name),
                ms,
            });
            bytes = Some(read);
        }
        Some(RingCopy {
            sound,
            renag,
            escalation,
            own,
            size: bytes.as_ref().map_or(0, Vec::len),
            bytes,
            later: false,
        })
    }
}

/// Gives the new Routine `id` the Ring `ring` as it came in a Pack or a
/// Sent Item (obf-1259), at `date`, as the Dart core's `writeRingCopy`:
/// the bytes of a sound of one's own kept first when they are at hand,
/// then its field, its sound, Re-nag and Escalation, each only when it
/// has it. A Ring of a later version writes nothing.
pub fn write_ring_copy(
    store: &Store,
    id: &str,
    ring: &RingCopy,
    date: Option<DateTime<Utc>>,
) -> Result<()> {
    if ring.later {
        return Ok(());
    }
    if let Some(own) = &ring.own {
        if let Some(bytes) = &ring.bytes {
            store.put_sound(bytes)?;
        }
        store.append(id, &keys::sound_file(&own.hash), Some(&own.value()), date)?;
    }
    for (field, value) in ring.parts() {
        if let Some(value) = value {
            store.append(id, field, Some(&value), date)?;
        }
    }
    Ok(())
}

/// Writes null to every field of a sound of one's own the Routine `id`
/// holds but the one of `keep`, in the order of their names, so its
/// bytes go (ADR 0020), also one a concurrent edit on another Device
/// left behind; returns whether it wrote any.
pub fn let_go_own_sounds(
    store: &Store,
    id: &str,
    keep: Option<&str>,
    date: Option<DateTime<Utc>>,
) -> Result<bool> {
    let kept = keep.map(keys::sound_file);
    let mut held: Vec<String> = store
        .current_fields(id)?
        .iter()
        .filter(|(k, v)| {
            k.starts_with(keys::SOUND_FILE_PREFIX) && v.is_some() && kept.as_deref() != Some(*k)
        })
        .map(|(k, _)| k.to_string())
        .collect();
    held.sort_by(|a, b| utf16_cmp(a, b));
    for field in &held {
        store.append(id, field, None, date)?;
    }
    Ok(!held.is_empty())
}

/// Where a person's own Heads-ups of a Routine lie (obf-1046, ADR 0052):
/// the entity `headsups:<routine id>`, outside every Area like an
/// Override, so it is sealed under the personal key, goes only to the
/// user's own Devices, and only what they wrote counts.
pub mod heads_up_keys {
    /// The id prefix, before the Routine's id.
    pub const PREFIX: &str = "headsups:";
    /// On that entity: the offsets before the Occurrence's start in whole
    /// minutes, as decimal numbers joined by `,`, ascending, without
    /// duplicates; absent or `None` for none.
    pub const HEADS_UPS: &str = "headsUps";
    /// The largest offset: 30 days, as far as the alarm plan looks ahead.
    pub const MAX_MINUTES: i64 = 43200;

    /// The entity holding the Heads-ups of the Routine `routine_id`.
    pub fn of(routine_id: &str) -> String {
        format!("{PREFIX}{routine_id}")
    }

    /// The offsets `value` holds, ascending and each once: a part that is
    /// not a number from 1 to [`MAX_MINUTES`] in plain digits, without a
    /// sign or a leading zero, is left out.
    pub fn read(value: Option<&str>) -> Vec<i64> {
        let Some(value) = value else {
            return Vec::new();
        };
        let mut minutes: Vec<i64> = value
            .split(',')
            .filter(|part| {
                !part.is_empty()
                    && part.len() <= 5
                    && !part.starts_with('0')
                    && part.bytes().all(|b| b.is_ascii_digit())
            })
            .filter_map(|part| part.parse::<i64>().ok())
            .filter(|n| *n <= MAX_MINUTES)
            .collect();
        minutes.sort_unstable();
        minutes.dedup();
        minutes
    }

    /// `minutes` as [`HEADS_UPS`] holds them: those from 1 to
    /// [`MAX_MINUTES`], ascending and each once; `None` for none.
    pub fn write(minutes: &[i64]) -> Option<String> {
        let mut kept: Vec<i64> = minutes
            .iter()
            .copied()
            .filter(|m| (1..=MAX_MINUTES).contains(m))
            .collect();
        kept.sort_unstable();
        kept.dedup();
        (!kept.is_empty()).then(|| {
            kept.iter()
                .map(ToString::to_string)
                .collect::<Vec<_>>()
                .join(",")
        })
    }

    /// The Heads-ups the Routine editor offers for a timed schedule, in
    /// minutes: 5, 10, 15 and 30 min, 1 h, 2 h, 1 day, 2 days and 1 week.
    pub const TIMED_CHOICES: [i64; 9] = [5, 10, 15, 30, 60, 120, 1440, 2880, 10080];
    /// Those for an all-day schedule, which takes whole days only: 1, 2
    /// and 3 days and 1 week.
    pub const ALL_DAY_CHOICES: [i64; 4] = [1440, 2880, 4320, 10080];

    /// The Heads-ups the editor offers for a schedule all-day or not;
    /// "Custom…" follows them (obf-1087).
    pub fn choices(all_day: bool) -> &'static [i64] {
        if all_day {
            &ALL_DAY_CHOICES
        } else {
            &TIMED_CHOICES
        }
    }

    /// The units a custom Heads-up is given in: all four for a timed
    /// schedule, days and weeks for an all-day one (obf-1087).
    pub fn units(all_day: bool) -> &'static [super::HeadsUpUnit] {
        use super::HeadsUpUnit::{Days, Weeks};
        if all_day {
            &[Days, Weeks]
        } else {
            &super::HeadsUpUnit::ALL
        }
    }

    /// A custom Heads-up of `count` `unit`s in minutes, as [`HEADS_UPS`]
    /// holds it (obf-1087); `None` when `count` is not from 1 to
    /// [`super::HeadsUpUnit::most`], or `unit` is not one of [`units`]
    /// for the schedule.
    pub fn minutes_of(count: i64, unit: super::HeadsUpUnit, all_day: bool) -> Option<i64> {
        if !units(all_day).contains(&unit) || !(1..=unit.most()).contains(&count) {
            return None;
        }
        Some(count.saturating_mul(unit.in_minutes()))
    }
}

/// A unit a custom Heads-up is given in (obf-1087).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum HeadsUpUnit {
    Minutes,
    Hours,
    Days,
    Weeks,
}

impl HeadsUpUnit {
    /// Every unit, in the Dart core's `HeadsUpUnit.values` order.
    pub const ALL: [HeadsUpUnit; 4] = [
        HeadsUpUnit::Minutes,
        HeadsUpUnit::Hours,
        HeadsUpUnit::Days,
        HeadsUpUnit::Weeks,
    ];

    /// How many minutes one of it is.
    pub const fn in_minutes(self) -> i64 {
        match self {
            HeadsUpUnit::Minutes => 1,
            HeadsUpUnit::Hours => 60,
            HeadsUpUnit::Days => 1440,
            HeadsUpUnit::Weeks => 10080,
        }
    }

    /// The most of it a Heads-up can be, so it lies no further ahead than
    /// [`heads_up_keys::MAX_MINUTES`]: 43200 minutes, 720 hours, 30 days
    /// or 4 weeks.
    pub const fn most(self) -> i64 {
        match heads_up_keys::MAX_MINUTES.checked_div(self.in_minutes()) {
            Some(most) => most,
            None => 0,
        }
    }

    /// Its name as the Dart core's `HeadsUpUnit.name` spells it.
    pub const fn name(self) -> &'static str {
        match self {
            HeadsUpUnit::Minutes => "minutes",
            HeadsUpUnit::Hours => "hours",
            HeadsUpUnit::Days => "days",
            HeadsUpUnit::Weeks => "weeks",
        }
    }
}

/// Something to be done on a schedule, spawned from a Note (CONTEXT.md).
/// A Reminder is a Routine whose schedule happens once (ADR 0005).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Routine {
    /// Entity id, `routine:<id>`.
    pub id: String,
    /// The Note it was spawned from, as stored.
    pub note_id: String,
    pub schedule: Schedule,
    /// When each Done Occurrence was checked off, by its key.
    pub done: BTreeMap<String, DateTime<Utc>>,
    /// Its own Re-nag interval; `None` for the Device's default.
    pub renag: Option<Duration>,
    /// After how many ignored Re-nags it escalates; `None` when off.
    pub escalation: Option<i64>,
    /// The sound it rings with on every Device in place of the Device's
    /// own (CONTEXT.md, Ring), as stored: a shipped one by its name, one
    /// of [`SHIPPED_SOUNDS`] (obf-1256), or a sound of one's own,
    /// [`keys::OWN_SOUND_PREFIX`] and its hash (`own_sound`, obf-1258);
    /// `None` for none, and for a Ring of a later version (`ring_newer`).
    pub sound: Option<String>,
    /// The sound of one's own it rings with when `sound` names one, as its
    /// field reads (obf-1258); `None` otherwise. Its name and length are
    /// `None` while that field is not here.
    pub own_sound: Option<OwnSound>,
    /// Whether its Ring is of a structure this version does not know (ADR
    /// 0034, [`Routines::ring_is_newer`]): it rings with the Device's own
    /// sound here, its own Re-nag and Escalation as read, and nothing here
    /// changes any of the three (obf-1257).
    pub ring_newer: bool,
    /// When the schedule was last written or the Routine last left the
    /// trash: Occurrences due before then were never asked for.
    pub scheduled_at: Option<DateTime<Utc>>,
    pub trashed: Option<DateTime<Utc>>,
    /// The Note it went to the trash with.
    pub trashed_with: Option<String>,
    /// When each skipped Occurrence was skipped, by its key: by Skip or
    /// by Tomorrow (CONTEXT.md, Not today).
    pub skipped: BTreeMap<String, DateTime<Utc>>,
    /// The keys of the Occurrences of `skipped` that Tomorrow skipped.
    pub tomorrow: BTreeSet<String>,
    /// The one-time Occurrences Tomorrow added that the schedule does not
    /// have, in order ([`moved_occurrences`]).
    pub moved: Vec<Occurrence>,
}

impl Routine {
    pub fn is_reminder(&self) -> bool {
        self.schedule.once()
    }

    pub fn is_trashed(&self) -> bool {
        self.trashed.is_some()
    }

    /// When `occurrence` was checked off; `None` while it is not Done.
    pub fn done_at(&self, occurrence: &Occurrence) -> Option<DateTime<Utc>> {
        self.done.get(&occurrence.key()).copied()
    }

    /// When `occurrence` was skipped; `None` while it is not. One that is
    /// Done as well counts as Done.
    pub fn skipped_at(&self, occurrence: &Occurrence) -> Option<DateTime<Utc>> {
        self.skipped.get(&occurrence.key()).copied()
    }

    /// Whether `occurrence` is one Tomorrow added, a day after the one it
    /// skipped.
    pub fn is_moved(&self, occurrence: &Occurrence) -> bool {
        self.moved.contains(occurrence)
    }

    /// Whether `occurrence` is one of the Routine's: of its schedule, or
    /// added by Tomorrow.
    pub fn has(&self, occurrence: &Occurrence) -> bool {
        self.schedule.has(occurrence) || self.moved.contains(occurrence)
    }

    /// The Routine's Occurrences from `from` to `to`, both days included,
    /// those Tomorrow added among them, in order.
    pub fn between(&self, from: Day, to: Day) -> Vec<Occurrence> {
        occurrences_between(&self.schedule, &self.moved, from, to)
    }

    /// The Routine's Occurrences on `day`, all-day first, then by time.
    pub fn on(&self, day: Day) -> Vec<Occurrence> {
        self.between(day, day)
    }

    /// The Routine's first Occurrence on `from` or after it, within the
    /// schedule's look-ahead.
    pub fn first_from(&self, from: Day) -> Option<Occurrence> {
        first_occurrence_from(&self.schedule, &self.moved, from)
    }
}

/// The one-time Occurrences that Tomorrow on the Occurrences `tomorrow`
/// names added to `schedule`, in order, as the Dart core's
/// `movedOccurrences`: each the day after the one it skipped, at the same
/// time, as long as that one is an Occurrence of `schedule` or one added
/// before it, and not one `schedule` has itself. Keys that name no
/// Occurrence are left out.
pub fn moved_occurrences<'k>(
    schedule: &Schedule,
    tomorrow: impl IntoIterator<Item = &'k String>,
) -> Vec<Occurrence> {
    let mut origins: Vec<Occurrence> = tomorrow
        .into_iter()
        .filter_map(|key| Occurrence::parse(key).filter(|o| o.key() == *key))
        .collect();
    origins.sort();
    let mut moved: Vec<Occurrence> = Vec::new();
    for origin in origins {
        if !schedule.has(&origin) && !moved.contains(&origin) {
            continue;
        }
        let target = Occurrence::new(origin.day.add_days(1), origin.time);
        if !schedule.has(&target) && !moved.contains(&target) {
            moved.push(target);
        }
    }
    moved
}

/// The Occurrences of `schedule` from `from` to `to` with those of
/// `moved` in that span, in order.
pub fn occurrences_between(
    schedule: &Schedule,
    moved: &[Occurrence],
    from: Day,
    to: Day,
) -> Vec<Occurrence> {
    let mut occurrences = schedule.between(from, to);
    let before = occurrences.len();
    occurrences.extend(moved.iter().filter(|o| o.day >= from && o.day <= to));
    if occurrences.len() > before {
        occurrences.sort();
    }
    occurrences
}

/// The first Occurrence of `schedule` or of `moved` on `from` or after
/// it.
pub fn first_occurrence_from(
    schedule: &Schedule,
    moved: &[Occurrence],
    from: Day,
) -> Option<Occurrence> {
    let first = schedule.next(from, 1).into_iter().next();
    match moved.iter().find(|o| o.day >= from) {
        Some(o) if first.is_none_or(|f| *o < f) => Some(*o),
        _ => first,
    }
}

/// What a skip value says, as the Dart core's `Routines.skipOf`: when
/// the Occurrence was skipped and whether by Tomorrow; `None` when it
/// says nothing this version reads. A word after the moment other than
/// [`keys::TOMORROW_MARK`] is a later version's: a skip, moving nothing.
pub fn skip_of(value: &str) -> Option<(DateTime<Utc>, bool)> {
    let (text, word) = match value.split_once(' ') {
        Some((text, word)) => (text, Some(word)),
        None => (value, None),
    };
    if !crate::blocks::is_instant(text) {
        return None;
    }
    // A moment the calendar has, as Dart's `DateTime.parse` keeps it.
    let at = parse_time(text)
        .ok()
        .filter(|at| at.timestamp_subsec_nanos() < 1_000_000_000)
        .filter(|at| dart_iso(*at).get(..19) == text.get(..19))?;
    Some((at, word == Some(keys::TOMORROW_MARK)))
}

/// A Routine or Reminder whose schedule this version cannot read, as the
/// Dart core's `NewerRoutine`: one of a later structure, or with a part
/// it does not know (ADR 0034). It is kept as it is, fires nothing here
/// and nothing here changes it; the apps show that a newer version of
/// the app is needed for it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct NewerRoutine {
    /// Entity id, `routine:<id>`.
    pub id: String,
    /// The Note it was spawned from, as stored.
    pub note_id: String,
}

/// `routines` in alphabetical order of their names, as the list of all
/// Routines and Reminders shows them; `name_of` gives the title the app
/// shows for one. A name counts by its first line, trimmed, in lower
/// case, compared by UTF-16 code units, as the Dart core's
/// `routinesByName`; equal names go by id, so the order is the same
/// every time and on every Device.
pub fn routines_by_name(
    routines: impl IntoIterator<Item = Routine>,
    mut name_of: impl FnMut(&Routine) -> String,
) -> Vec<Routine> {
    let mut keyed: Vec<(Routine, String)> = routines
        .into_iter()
        .map(|routine| {
            let key = name_key(&name_of(&routine));
            (routine, key)
        })
        .collect();
    keyed.sort_by(|a, b| utf16_cmp(&a.1, &b.1).then_with(|| utf16_cmp(&a.0.id, &b.0.id)));
    keyed.into_iter().map(|(routine, _)| routine).collect()
}

/// The first line of `name`, trimmed and in lower case as Dart's `trim`
/// and `toLowerCase` have it.
fn name_key(name: &str) -> String {
    let first = dart_trim(name).split('\n').next().unwrap_or_default();
    lower(dart_trim(first))
}

/// One row of the Agenda: an Occurrence of a Routine, with the Note it
/// comes from.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AgendaRow {
    pub routine: Routine,
    pub occurrence: Occurrence,
    /// The Note the Routine links back to; `None` when it is gone.
    pub note: Option<Note>,
}

impl AgendaRow {
    pub fn done(&self) -> Option<DateTime<Utc>> {
        self.routine.done_at(&self.occurrence)
    }

    /// When it was skipped; `None` while it is not (CONTEXT.md, Skip).
    pub fn skipped(&self) -> Option<DateTime<Utc>> {
        self.routine.skipped_at(&self.occurrence)
    }

    /// Whether Tomorrow added it, a day after the one it skipped.
    pub fn moved(&self) -> bool {
        self.routine.is_moved(&self.occurrence)
    }
}

/// The Agenda's content (CONTEXT.md): today's Occurrences, all-day first
/// and then by time, tomorrow's the same way, and those of the days
/// after when asked for.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Agenda {
    pub today: Day,
    pub today_rows: Vec<AgendaRow>,
    pub tomorrow_rows: Vec<AgendaRow>,
    /// The rows of each day after tomorrow, one list per day, in order.
    pub later_rows: Vec<Vec<AgendaRow>>,
}

impl Agenda {
    /// The day of `later_rows[index]`.
    pub fn later(&self, index: usize) -> Day {
        self.today.add_days((index as i64).saturating_add(2))
    }
}

/// Spawning, changing and checking off Routines and Reminders.
pub struct Routines<'a> {
    pub(crate) store: &'a Store,
}

impl<'a> Routines<'a> {
    pub fn new(store: &'a Store) -> Routines<'a> {
        Routines { store }
    }

    /// Spawns a Routine (or a Reminder, when `schedule` happens once) from
    /// the Note `note_id`. The Note leaves Unsorted; it can spawn several.
    pub fn spawn(&self, note_id: &str, schedule: &Schedule) -> Result<Routine> {
        self.spawn_with(note_id, schedule, |_| Ok(()))
    }

    /// [`Routines::spawn`], with `within` writing more of it in the same
    /// batch, given its id.
    pub fn spawn_with(
        &self,
        note_id: &str,
        schedule: &Schedule,
        within: impl FnOnce(&str) -> Result<()>,
    ) -> Result<Routine> {
        let note = Notes::new(self.store).by_id(note_id)?;
        let Some(note) = note.filter(|n| !n.is_trashed() && !n.is_merged()) else {
            return Err(Error::Invalid(format!(
                "not a Note in the lists: {note_id}"
            )));
        };
        if !self
            .store
            .may_manage(self.store.area_of(note_id)?.as_deref())?
        {
            return Err(Error::Invalid(format!(
                "not a Manager of the Area of {note_id}"
            )));
        }
        let id = format!("routine:{}", self.store.new_id()?);
        self.store.batch(|| {
            let s = self.store;
            s.append(&id, keys::TYPE, Some(keys::TYPE_ROUTINE), None)?;
            s.append(&id, keys::NOTE, Some(note_id), None)?;
            self.write_schedule(&id, schedule)?;
            if !note.spawned {
                let at = dart_iso(s.now());
                s.append(note_id, note_keys::SPAWNED, Some(&at), None)?;
            }
            within(&id)
        })?;
        self.by_id(&id)?
            .ok_or_else(|| Error::Invalid("the spawned Routine is gone".into()))
    }

    /// Creates a Routine without a Note at hand: its Note, holding
    /// `text`, is captured behind the scenes and is not Unsorted.
    pub fn create(&self, text: &str, schedule: &Schedule) -> Result<Routine> {
        let text = text.trim();
        if text.is_empty() {
            return Err(Error::Invalid("the text must not be empty".into()));
        }
        let note = Notes::new(self.store).capture(text, None, None)?;
        self.spawn(&note.id, schedule)
    }

    /// Gives the Routine `id` a new schedule. What was Done stays Done;
    /// the same schedule again writes nothing.
    pub fn reschedule(&self, id: &str, schedule: &Schedule) -> Result<()> {
        self.require(id)?;
        self.store.batch(|| self.write_schedule(id, schedule))
    }

    /// Gives the Routine `id` its own Re-nag interval, part of its Ring,
    /// or back the Device's default with `None`. The same again writes
    /// nothing; any other is refused while its Ring is of a later version
    /// ([`Routine::ring_newer`], obf-1257).
    pub fn set_renag(&self, id: &str, renag: Option<Duration>) -> Result<()> {
        let routine = self.require(id)?;
        if routine.renag == renag {
            return Ok(());
        }
        refuse_newer_ring(&routine)?;
        if let Some(renag) = renag
            && renag.num_minutes() < 1
        {
            return Err(Error::Invalid("a Re-nag needs at least a minute".into()));
        }
        let value = renag.map(|r| r.num_minutes().to_string());
        self.store
            .append(id, keys::RENAG, value.as_deref(), None)
            .map(drop)
    }

    /// Turns Escalation on for the Routine `id`, part of its Ring, after
    /// `after` ignored Re-nags, or off with `None`. The same again writes
    /// nothing; any other is refused while its Ring is of a later version
    /// ([`Routine::ring_newer`], obf-1257).
    pub fn set_escalation(&self, id: &str, after: Option<i64>) -> Result<()> {
        let routine = self.require(id)?;
        if routine.escalation == after {
            return Ok(());
        }
        refuse_newer_ring(&routine)?;
        if after.is_some_and(|a| a < 1) {
            return Err(Error::Invalid(
                "Escalation needs at least one Re-nag".into(),
            ));
        }
        let value = after.map(|a| a.to_string());
        self.store
            .append(id, keys::ESCALATION, value.as_deref(), None)
            .map(drop)
    }

    /// Gives the Routine `id` the shipped sound `sound` to ring with on
    /// every Device, one of [`SHIPPED_SOUNDS`], or with `None` back each
    /// Device's own (obf-1256). The same again writes nothing; any other
    /// is refused while its Ring is of a later version
    /// ([`Routine::ring_newer`]), and a name that is no shipped sound is
    /// refused. A sound of one's own it rang with is let go
    /// ([`Routines::set_own_sound`], obf-1258), but by an AI Task, which
    /// never writes one.
    pub fn set_sound(&self, id: &str, sound: Option<&str>) -> Result<()> {
        let routine = self.require(id)?;
        if routine.sound.as_deref() == sound {
            return Ok(());
        }
        refuse_newer_ring(&routine)?;
        if let Some(sound) = sound
            && !SHIPPED_SOUNDS.contains(&sound)
        {
            return Err(Error::Invalid(format!("not a shipped sound: {sound}")));
        }
        let let_go = self.store.batch(|| {
            self.store.append(id, keys::SOUND, sound, None)?;
            if self.store.drafting_into().is_some() {
                return Ok(false);
            }
            self.let_go_own_sounds(id, None)
        })?;
        if let_go {
            self.store.drop_removed_blobs()?;
        }
        Ok(())
    }

    /// Gives the Routine `id` a sound of one's own to ring with on every
    /// Device (obf-1258, ADR 0086): `bytes`, AAC in `.m4a`, kept as the
    /// blob [`OWN_SOUND_KIND`] of their hash, `ms` long, picked as the
    /// file `name` or recorded without one. Refused when it lasts
    /// [`OWN_SOUND_MAX_MS`] or longer, weighs more than
    /// [`OWN_SOUND_MAX_BYTES`] or is no ISO media file ([`is_iso_media`]),
    /// and while the Ring is of a later version ([`Routine::ring_newer`]).
    /// The sound it rings with already writes nothing; every other sound
    /// of one's own the Routine held is let go.
    pub fn set_own_sound(&self, id: &str, bytes: &[u8], name: Option<&str>, ms: i64) -> Result<()> {
        let routine = self.require(id)?;
        if !(0..OWN_SOUND_MAX_MS).contains(&ms) {
            return Err(Error::Invalid(format!("not under 30 seconds: {ms} ms")));
        }
        if bytes.len() > OWN_SOUND_MAX_BYTES {
            return Err(Error::Invalid("a sound of more than 4 MiB".into()));
        }
        if !is_iso_media(bytes) {
            return Err(Error::Invalid("no ISO media file".into()));
        }
        let hash = hex::encode(Sha256::digest(bytes));
        let sound = format!("{}{hash}", keys::OWN_SOUND_PREFIX);
        if routine.sound.as_deref() == Some(sound.as_str()) {
            return Ok(());
        }
        refuse_newer_ring(&routine)?;
        let kept = clean_name(name.unwrap_or_default());
        self.store.put_sound(bytes)?;
        let value = OwnSound {
            hash: hash.clone(),
            name: (!kept.is_empty()).then_some(kept),
            ms: Some(ms),
        }
        .value();
        let let_go = self.store.batch(|| {
            self.store
                .append(id, &keys::sound_file(&hash), Some(&value), None)?;
            self.store.append(id, keys::SOUND, Some(&sound), None)?;
            self.let_go_own_sounds(id, Some(&hash))
        })?;
        if let_go {
            self.store.drop_removed_blobs()?;
        }
        Ok(())
    }

    /// Writes null to every field of a sound of one's own the Routine `id`
    /// holds but the one of `keep`, in the order of their names, so its
    /// bytes go (ADR 0020), also one a concurrent edit on another Device
    /// left behind; returns whether it wrote any.
    fn let_go_own_sounds(&self, id: &str, keep: Option<&str>) -> Result<bool> {
        let_go_own_sounds(self.store, id, keep, None)
    }

    /// The Heads-ups of the Routine `routine_id` for this person
    /// (obf-1046): the offsets before an Occurrence's start in whole
    /// minutes, ascending, as one of the user's own Devices set them last.
    /// What another person's Device wrote counts for nothing, so in a
    /// Shared Area each person has their own.
    pub fn heads_ups(&self, routine_id: &str) -> Result<Vec<i64>> {
        self.heads_ups_by_own(routine_id, &mut HashMap::new())
    }

    /// [`Routines::heads_ups`], `own` remembering which Devices are the
    /// user's own.
    pub(crate) fn heads_ups_by_own(
        &self,
        routine_id: &str,
        own: &mut HashMap<String, bool>,
    ) -> Result<Vec<i64>> {
        let entity = heads_up_keys::of(routine_id);
        let value = self
            .store
            .own_current(&entity, heads_up_keys::HEADS_UPS, own)?;
        Ok(heads_up_keys::read(value.as_deref()))
    }

    /// Sets the Heads-ups of the Routine `routine_id` for this person
    /// alone (obf-1046), kept like an Override: on the user's own Devices
    /// only, whatever their role in its Area. Offsets outside 1 to
    /// [`heads_up_keys::MAX_MINUTES`] are left out; none clears them; the
    /// same again writes nothing. [`Error::Invalid`] for an id that is no
    /// Routine.
    pub fn set_heads_ups(&self, routine_id: &str, minutes: &[i64]) -> Result<()> {
        if self.by_id(routine_id)?.is_none() {
            return Err(Error::Invalid(format!("not a Routine: {routine_id}")));
        }
        let value = heads_up_keys::write(minutes);
        if value == heads_up_keys::write(&self.heads_ups(routine_id)?) {
            return Ok(());
        }
        self.store
            .append(
                &heads_up_keys::of(routine_id),
                heads_up_keys::HEADS_UPS,
                value.as_deref(),
                None,
            )
            .map(drop)
    }

    /// Moves the Routine `id` to the trash: it leaves the Agenda, fires no
    /// more and is never Missed. Its Note stays.
    pub fn trash(&self, id: &str) -> Result<()> {
        self.require(id)?;
        let at = dart_iso(self.store.now());
        self.store
            .append(id, keys::TRASHED, Some(&at), None)
            .map(drop)
    }

    /// Brings the Routine `id` back from the trash.
    pub fn restore(&self, id: &str) -> Result<()> {
        let routine = self.by_id(id)?.filter(Routine::is_trashed);
        let Some(routine) = routine else {
            return Err(Error::Invalid(format!("not a Routine in the trash: {id}")));
        };
        self.store.batch(|| self.untrash(&routine))
    }

    /// Moves the Note `note_id` to the trash with the Routines and
    /// Reminders it spawned, those of the Notes merged into it included:
    /// they come back with it. A Note never leaves a Routine behind
    /// (#262); one is kept only by moving it off the Note first.
    pub fn trash_note(&self, note_id: &str) -> Result<()> {
        let routines = self.of_note(note_id)?;
        self.store.batch(|| {
            Notes::new(self.store).trash(note_id)?;
            // The same moment as the Note's, so both are purged together.
            let at = match self.store.current(note_id, note_keys::TRASHED)? {
                Some(at) => at,
                None => dart_iso(self.store.now()),
            };
            for routine in &routines {
                self.store
                    .append(&routine.id, keys::TRASHED, Some(&at), None)?;
                self.store
                    .append(&routine.id, keys::TRASHED_WITH, Some(note_id), None)?;
            }
            Ok(())
        })
    }

    /// Moves the listed `notes` to the trash, in their order, each as
    /// [`Routines::trash_note`] moves it and with what it takes along: the
    /// Routines and Reminders are read once for all of them, not once per
    /// Note, and a Note's trash moment is the one just written, not read
    /// back (obf-1093). Each Note is a transaction of its own, so another
    /// connection to the database, such as the window's while this runs
    /// beside it, waits at most for one Note; `progress` hears how many
    /// are in, before the first and after each, as the Dart core's
    /// `trashNotes`.
    pub fn trash_notes(&self, notes: &[Note], progress: &dyn Fn(usize, usize)) -> Result<()> {
        self.trash_notes_stopping(notes, progress, &|| false)
            .map(drop)
    }

    /// As [`Routines::trash_notes`], asking `stop` before each Note
    /// (obf-1078): once it says so, the Notes in the trash stay there, the
    /// others where they are, and it answers `false`; `true` once all are
    /// in.
    pub fn trash_notes_stopping(
        &self,
        notes: &[Note],
        progress: &dyn Fn(usize, usize),
        stop: &dyn Fn() -> bool,
    ) -> Result<bool> {
        let mut by_note: HashMap<String, Vec<Routine>> = HashMap::new();
        for routine in self.all()? {
            if let Some(note) = self.note(&routine)? {
                by_note.entry(note.id).or_default().push(routine);
            }
        }
        progress(0, notes.len());
        for (i, note) in notes.iter().enumerate() {
            if stop() {
                return Ok(false);
            }
            self.store.batch(|| {
                let at = dart_iso(self.store.now());
                self.store
                    .append(&note.id, note_keys::TRASHED, Some(&at), None)?;
                for routine in by_note.get(&note.id).into_iter().flatten() {
                    self.store
                        .append(&routine.id, keys::TRASHED, Some(&at), None)?;
                    self.store
                        .append(&routine.id, keys::TRASHED_WITH, Some(&note.id), None)?;
                }
                Ok(())
            })?;
            progress(i.saturating_add(1), notes.len());
        }
        Ok(true)
    }

    /// Deletes the Section of the Note `note_id` merged into another
    /// (obf-1349), as the Dart core's `trashMergedNote`: its Merge undone
    /// ([`Notes::undo_merge`]), a list's Lines going back with it, then
    /// it goes to the trash as [`Routines::trash_note`] moves a Note, all
    /// in one batch. Restored, it is a Note of its own. Refused unless
    /// [`Notes::may_undo_merge`].
    pub fn trash_merged_note(&self, note_id: &str) -> Result<()> {
        let notes = Notes::new(self.store);
        if !notes.may_undo_merge(note_id)? {
            return Err(Error::Invalid(format!(
                "the Section {note_id} may not be deleted here"
            )));
        }
        self.store.batch(|| {
            notes.undo_merge(note_id)?;
            self.trash_note(note_id)
        })
    }

    /// Takes back [`Routines::trash_merged_note`] (obf-1349): the Note
    /// `note_id` out of the trash with what went there with it and merged
    /// into `into_id` again, in one batch. Nothing is written where a
    /// sync, the Trash or another step got there first: the Note not in
    /// the trash, not this Device's to change, or no longer fit to merge
    /// into `into_id`.
    pub fn restore_merged_note(&self, note_id: &str, into_id: &str) -> Result<()> {
        let notes = Notes::new(self.store);
        let Some(note) = notes.by_id(note_id)? else {
            return Ok(());
        };
        if note.trashed.is_none() || note.is_merged() || !self.store.may_change(note_id)? {
            return Ok(());
        }
        self.store.batch(|| {
            self.restore_note(note_id)?;
            if notes.may_merge_into(note_id, into_id)? {
                notes.merge(note_id, into_id)?;
            }
            Ok(())
        })
    }

    /// Brings the Note `note_id` back from the trash, with the Routines
    /// and Reminders that went there with it.
    pub fn restore_note(&self, note_id: &str) -> Result<()> {
        self.store.batch(|| {
            Notes::new(self.store).restore(note_id)?;
            for id in self.store.entities_of_type(keys::TYPE_ROUTINE)? {
                if let Some(routine) = self.by_id(&id)?
                    && routine.trashed_with.as_deref() == Some(note_id)
                {
                    self.untrash(&routine)?;
                }
            }
            Ok(())
        })
    }

    /// When the trashed `routine` is purged; `None` when it is not in the
    /// trash.
    pub fn purge_at(routine: &Routine) -> Option<DateTime<Utc>> {
        routine
            .trashed
            .map(|t| t.saturating_add(Notes::trash_keep()))
    }

    /// The Routines and Reminders trashed on their own that can still be
    /// restored, most recently deleted first.
    pub fn trashed(&self) -> Result<Vec<Routine>> {
        let now = self.store.now();
        let mut routines = Vec::new();
        for id in self.store.entities_of_type(keys::TYPE_ROUTINE)? {
            if let Some(routine) = self.by_id(&id)?
                && routine.trashed_with.is_none()
                && Self::purge_at(&routine).is_some_and(|at| now < at)
            {
                routines.push(routine);
            }
        }
        routines.sort_by_key(|r| std::cmp::Reverse(r.trashed));
        Ok(routines)
    }

    /// Checks off `occurrence` of the Routine `id` as Done, at `at` or the
    /// store's now. Early or late, the schedule stays as it is.
    pub fn mark_done(
        &self,
        id: &str,
        occurrence: &Occurrence,
        at: Option<DateTime<Utc>>,
    ) -> Result<()> {
        let routine = self.require(id)?;
        if !routine.has(occurrence) {
            return Err(Error::Invalid(format!("not due then: {occurrence}")));
        }
        let value = dart_iso(at.unwrap_or_else(|| self.store.now()));
        self.store
            .append(id, &keys::done(occurrence), Some(&value), None)
            .map(drop)
    }

    /// Skips `occurrence` of the Routine `id` (CONTEXT.md, Skip), at `at`
    /// or the store's now: it is neither Done nor Missed, rings no more
    /// and leaves the Adherence. The schedule stays as it is (ADR 0006).
    /// Refused for an Occurrence already Done, and where this Device may
    /// not check off.
    pub fn skip(&self, id: &str, occurrence: &Occurrence, at: Option<DateTime<Utc>>) -> Result<()> {
        self.write_skip(id, occurrence, at, false)
    }

    /// Not today ▸ Tomorrow: skips `occurrence` of the Routine `id` as
    /// [`Routines::skip`] does, and adds a one-time Occurrence of the
    /// Routine the day after it at the same time. The schedule stays as
    /// it is (ADR 0006); when it has that Occurrence already, nothing is
    /// added.
    pub fn tomorrow(
        &self,
        id: &str,
        occurrence: &Occurrence,
        at: Option<DateTime<Utc>>,
    ) -> Result<()> {
        self.write_skip(id, occurrence, at, true)
    }

    /// Takes back the Skip or Tomorrow of `occurrence` of the Routine
    /// `id`: it is due again as before, and an Occurrence Tomorrow added
    /// for it is gone; what was Done on that one stays Done.
    pub fn unskip(&self, id: &str, occurrence: &Occurrence) -> Result<()> {
        let routine = self.require(id)?;
        self.require_check_off(id)?;
        if routine.skipped_at(occurrence).is_none() {
            return Ok(());
        }
        self.store
            .append(id, &keys::skip(occurrence), None, None)
            .map(drop)
    }

    fn write_skip(
        &self,
        id: &str,
        occurrence: &Occurrence,
        at: Option<DateTime<Utc>>,
        tomorrow: bool,
    ) -> Result<()> {
        let routine = self.require(id)?;
        if !routine.has(occurrence) {
            return Err(Error::Invalid(format!("not due then: {occurrence}")));
        }
        self.require_check_off(id)?;
        if routine.done_at(occurrence).is_some() {
            return Err(Error::Invalid(format!("{occurrence} of {id} is Done")));
        }
        let when = dart_iso(at.unwrap_or_else(|| self.store.now()));
        let value = if tomorrow {
            format!("{when} {}", keys::TOMORROW_MARK)
        } else {
            when
        };
        self.store
            .append(id, &keys::skip(occurrence), Some(&value), None)
            .map(drop)
    }

    fn require_check_off(&self, id: &str) -> Result<()> {
        if !self.store.may_check_off(id)? {
            return Err(Error::Invalid(format!(
                "no role in the Shared Area of {id}"
            )));
        }
        Ok(())
    }

    /// Checks off `occurrence` of the Routine `id` as [`Routines::mark_done`]
    /// does, the way the user's Done does it everywhere (#211): with "Move
    /// a Note to the Trash when its one-time Reminder is done" on
    /// ([`PersonSettings::trashes_done_reminder`]), a Reminder that is the
    /// only Routine or Reminder of a plain Note this Device may change
    /// moves the Note to the trash with it, as "Done and move to trash"
    /// does (#215). Returns whether it did. Unchecking it later leaves the
    /// Note there; it comes back from the trash.
    pub fn check_off(
        &self,
        id: &str,
        occurrence: &Occurrence,
        at: Option<DateTime<Utc>>,
    ) -> Result<bool> {
        self.store.batch(|| {
            self.mark_done(id, occurrence, at)?;
            let Some(note) = self.trashed_when_done(&self.require(id)?)? else {
                return Ok(false);
            };
            self.trash_note(&note.id)?;
            Ok(true)
        })
    }

    /// The id of the Note that Done on the Routine `id` would move to
    /// the trash ([`Routines::check_off`]), so a dialog showing it can
    /// close first; `None` when none would.
    pub fn trashes_when_done(&self, id: &str) -> Result<Option<String>> {
        let Some(routine) = self.by_id(id)?.filter(|r| !r.is_trashed()) else {
            return Ok(None);
        };
        Ok(self.trashed_when_done(&routine)?.map(|n| n.id))
    }

    /// The Note Done on `routine` moves to the trash
    /// ([`Routines::check_off`]); `None` when none does.
    fn trashed_when_done(&self, routine: &Routine) -> Result<Option<Note>> {
        if !PersonSettings::new(self.store).trashes_done_reminder()? || !routine.is_reminder() {
            return Ok(None);
        }
        let Some(note) = self.note(routine)? else {
            return Ok(None);
        };
        if note.is_trashed() || note.is_merged() {
            return Ok(None);
        }
        if NoteKind::of(self.store, &note.id)? != NoteKind::Plain {
            return Ok(None);
        }
        if !self.store.may_change(&note.id)? {
            return Ok(None);
        }
        let linked = self.of_note(&note.id)?;
        if !matches!(linked.as_slice(), [only] if only.id == routine.id) {
            return Ok(None);
        }
        Ok(Some(note))
    }

    /// Unchecks `occurrence` of the Routine `id` again.
    pub fn unmark_done(&self, id: &str, occurrence: &Occurrence) -> Result<()> {
        self.require(id)?;
        self.store
            .append(id, &keys::done(occurrence), None, None)
            .map(drop)
    }

    /// The Routine `id`, trashed or not, or `None` when there is none.
    pub fn by_id(&self, id: &str) -> Result<Option<Routine>> {
        let fields = self.store.current_fields(id)?;
        if fields.get(keys::TYPE) != Some(keys::TYPE_ROUTINE) {
            return Ok(None);
        }
        let history = self.store.history(id)?;
        self.made(id, &fields, &history, &mut None)
    }

    /// The Routine `id` of its `fields` and its `history`, as
    /// [`Routines::by_id`] makes it; every Line's fields, against which
    /// its checks count, read into `every_line` when they are needed and
    /// not read yet, and kept there for the next (obf-1090).
    fn made(
        &self,
        id: &str,
        fields: &Fields,
        history: &[Entry],
        every_line: &mut Option<HashMap<String, Fields>>,
    ) -> Result<Option<Routine>> {
        let (Some(note_id), Some(schedule)) = (fields.get(keys::NOTE), Self::schedule_of(fields))
        else {
            return Ok(None);
        };
        let renag = fields
            .get(keys::RENAG)
            .and_then(|r| r.parse::<i64>().ok())
            .filter(|r| *r >= 1)
            .map(Duration::minutes);
        let escalation = fields
            .get(keys::ESCALATION)
            .and_then(|e| e.parse::<i64>().ok())
            .filter(|e| *e >= 1);
        let ring_newer = Self::ring_is_newer(fields);
        let sound = fields
            .get(keys::SOUND)
            .filter(|_| !ring_newer)
            .map(str::to_string);
        let own_sound = own_sound_of(sound.as_deref())
            .map(|hash| OwnSound::read(hash, fields.get(&keys::sound_file(hash))));
        let trashed = fields.get(keys::TRASHED).map(parse_time).transpose()?;
        let mut skipped = BTreeMap::new();
        let mut tomorrow = BTreeSet::new();
        for (key, value) in fields.iter() {
            let (Some(occurrence), Some(value)) = (key.strip_prefix(keys::SKIP_PREFIX), value)
            else {
                continue;
            };
            let Some((at, by_tomorrow)) = skip_of(value) else {
                continue;
            };
            if Occurrence::parse(occurrence).is_none_or(|o| o.key() != occurrence) {
                continue;
            }
            skipped.insert(occurrence.to_string(), at);
            if by_tomorrow {
                tomorrow.insert(occurrence.to_string());
            }
        }
        let mut scheduled_at: Option<DateTime<Utc>> = None;
        for entry in history {
            // Leaving the trash bounds what was asked for like a new
            // schedule.
            if !keys::SCHEDULE_FIELDS.contains(&entry.field.as_str())
                && entry.field != keys::TRASHED
            {
                continue;
            }
            if scheduled_at.is_none_or(|s| entry.date_at > s) {
                scheduled_at = Some(entry.date_at);
            }
        }
        // An Occurrence of a Routine that ran a Session is Done too once
        // every pick has an entry (ADR 0029), whether the Note is still a
        // Session or not (ADR 0039); a check-off, written below, keeps
        // its moment.
        let mut done = if fields
            .iter()
            .any(|(key, _)| key.starts_with(session_keys::PICK_PREFIX))
        {
            SessionMarks::of(self.store, id)?.done_from_entries(self.store)?
        } else {
            BTreeMap::new()
        };
        // Spawned from a Checklist, once every Line is checked for it
        // (ADR 0030).
        if fields
            .iter()
            .any(|(key, _)| key.starts_with(checklist_keys::CHECK_PREFIX))
        {
            let mut notes = vec![note_id.to_string()];
            if let Some(into) = Notes::new(self.store)
                .by_id(note_id)?
                .and_then(|n| n.merged_into)
            {
                notes.push(into);
            }
            let checks = LineChecks::read(self.store, id, history)?;
            if !checks.by_occurrence.is_empty() {
                let lines = match every_line {
                    Some(lines) => lines,
                    None => every_line.insert(
                        self.store
                            .current_fields_of_type(checklist_keys::TYPE_LINE)?,
                    ),
                };
                done.extend(checks.done_among(self.store, &notes, lines)?);
            }
        }
        for (key, value) in fields.iter() {
            if let (Some(occurrence), Some(value)) = (key.strip_prefix(keys::DONE_PREFIX), value) {
                done.insert(occurrence.to_string(), parse_time(value)?);
            }
        }
        let moved = moved_occurrences(&schedule, &tomorrow);
        Ok(Some(Routine {
            id: id.to_string(),
            note_id: note_id.to_string(),
            schedule,
            done,
            skipped,
            tomorrow,
            moved,
            renag,
            escalation,
            sound,
            own_sound,
            ring_newer,
            scheduled_at,
            trashed,
            trashed_with: trashed
                .and(fields.get(keys::TRASHED_WITH))
                .map(str::to_string),
        }))
    }

    /// Whether the Ring the Routine `fields` hold is of a structure this
    /// version does not know (ADR 0034, obf-1256): its
    /// [`keys::RING_VERSION`] anything but absent or `1`, or its
    /// [`keys::SOUND`] there and none of [`SHIPPED_SOUNDS`], an empty one
    /// included, nor a well-formed sound of one's own ([`own_sound_of`],
    /// obf-1258).
    pub fn ring_is_newer(fields: &Fields) -> bool {
        if fields.get(keys::RING_VERSION).is_some_and(|v| v != "1") {
            return true;
        }
        fields
            .get(keys::SOUND)
            .is_some_and(|s| !SHIPPED_SOUNDS.contains(&s) && own_sound_of(Some(s)).is_none())
    }

    /// The schedule the Routine `fields` hold, or `None` when they hold
    /// none or one this version cannot read ([`Routines::schedule_is_newer`]).
    pub fn schedule_of(fields: &Fields) -> Option<Schedule> {
        if !known_schedule_version(fields) {
            return None;
        }
        let start = Day::parse(fields.get(keys::START).unwrap_or_default())?;
        let rule = match fields.get(keys::RULE) {
            None => None,
            Some(text) => Some(Recurrence::parse(text).ok()?),
        };
        let text = fields.get(keys::TIMES).unwrap_or_default();
        // Empty for all day; a time this version cannot read is a part it
        // does not know, not one to leave out.
        let times: Vec<ClockTime> = if text.is_empty() {
            Vec::new()
        } else {
            text.split(',')
                .map(ClockTime::parse)
                .collect::<Option<_>>()?
        };
        Schedule::new(start, &times, rule)
    }

    /// Whether the Routine `fields` hold a schedule this version cannot
    /// read (ADR 0034): of a later structure, its
    /// [`keys::SCHEDULE_VERSION`] anything but absent or `1`, or with a
    /// start, times or rule it does not know. Fields without a start or a
    /// version hold no schedule.
    pub fn schedule_is_newer(fields: &Fields) -> bool {
        Self::schedule_of(fields).is_none()
            && (!known_schedule_version(fields) || fields.get(keys::START).is_some())
    }

    /// The Routine `id` when its schedule needs a newer version of the
    /// app ([`Routines::schedule_is_newer`]), trashed or not.
    pub fn newer_by_id(&self, id: &str) -> Result<Option<NewerRoutine>> {
        let fields = self.store.current_fields(id)?;
        if fields.get(keys::TYPE) != Some(keys::TYPE_ROUTINE) {
            return Ok(None);
        }
        let Some(note_id) = fields.get(keys::NOTE) else {
            return Ok(None);
        };
        if !Self::schedule_is_newer(&fields) {
            return Ok(None);
        }
        Ok(Some(NewerRoutine {
            id: id.to_string(),
            note_id: note_id.to_string(),
        }))
    }

    /// Every Routine and Reminder not in the trash whose schedule needs a
    /// newer version of the app, by id: [`Routines::all`] leaves them out.
    pub fn newer(&self) -> Result<Vec<NewerRoutine>> {
        let mut ids = self.store.entities_of_type(keys::TYPE_ROUTINE)?;
        ids.sort();
        let mut out = Vec::new();
        for id in ids {
            if let Some(routine) = self.newer_by_id(&id)?
                && self.store.current(&id, keys::TRASHED)?.is_none()
            {
                out.push(routine);
            }
        }
        Ok(out)
    }

    /// The Routines and Reminders of [`Routines::newer`] the Note
    /// `note_id` spawned, those of the Notes merged into it included.
    pub fn newer_of_note(&self, note_id: &str) -> Result<Vec<NewerRoutine>> {
        let mut out = Vec::new();
        for routine in self.newer()? {
            if self
                .note_of_newer(&routine)?
                .is_some_and(|n| n.id == note_id)
            {
                out.push(routine);
            }
        }
        Ok(out)
    }

    /// The Note `routine` shows under, as [`Routines::note`] finds it for
    /// a Routine.
    pub fn note_of_newer(&self, routine: &NewerRoutine) -> Result<Option<Note>> {
        let notes = Notes::new(self.store);
        let note = notes.by_id(&routine.note_id)?;
        match note.as_ref().and_then(|n| n.merged_into.clone()) {
            None => Ok(note),
            Some(into) => notes.by_id(&into),
        }
    }

    /// Every Routine and Reminder not in the trash.
    pub fn all(&self) -> Result<Vec<Routine>> {
        let ids = self.store.entities_of_type(keys::TYPE_ROUTINE)?;
        // Their entries and every Line read once for all of them, not
        // for each (obf-1090).
        let histories = self.store.histories_of(ids.iter().map(String::as_str))?;
        let mut every_line = None;
        let mut out = Vec::new();
        for id in &ids {
            let Some(history) = histories.get(id) else {
                continue;
            };
            let fields = Store::latest_fields(history.iter().cloned());
            if fields.get(keys::TYPE) != Some(keys::TYPE_ROUTINE) {
                continue;
            }
            if let Some(routine) = self.made(id, &fields, history, &mut every_line)?
                && !routine.is_trashed()
            {
                out.push(routine);
            }
        }
        Ok(out)
    }

    /// The Note `routine` links back to: the Note it was spawned from, or
    /// the one that Note was merged into; it may be in the trash. `None`
    /// when it is gone for good.
    pub fn note(&self, routine: &Routine) -> Result<Option<Note>> {
        let notes = Notes::new(self.store);
        let note = notes.by_id(&routine.note_id)?;
        match note.as_ref().and_then(|n| n.merged_into.clone()) {
            None => Ok(note),
            Some(into) => notes.by_id(&into),
        }
    }

    /// Every Routine and Reminder with the Note it links back to.
    pub fn all_with_notes(&self) -> Result<Vec<(Routine, Option<Note>)>> {
        let mut out = Vec::new();
        for routine in self.all()? {
            let note = self.note(&routine)?;
            out.push((routine, note));
        }
        Ok(out)
    }

    /// The Routines and Reminders the Note `note_id` spawned, those of the
    /// Notes merged into it included, without those in the trash.
    pub fn of_note(&self, note_id: &str) -> Result<Vec<Routine>> {
        let mut out = Vec::new();
        for routine in self.all()? {
            if self.note(&routine)?.is_some_and(|n| n.id == note_id) {
                out.push(routine);
            }
        }
        Ok(out)
    }

    /// The Agenda at the store's now, with days as `wall` shows them:
    /// today and tomorrow.
    pub fn agenda(&self, wall: &WallClock) -> Result<Agenda> {
        self.agenda_over(wall, 2)
    }

    /// The Agenda at the store's now, with days as `wall` shows them,
    /// over `days` days from today; never fewer than today and tomorrow.
    /// An Occurrence that starts in a pause of its Routine is not on it
    /// unless it is Done (obf-1378).
    pub fn agenda_over(&self, wall: &WallClock, days: usize) -> Result<Agenda> {
        let today = Day::today(self.store.now(), wall);
        let routines = self.all_with_notes()?;
        let pauses = self.pauses()?;
        let all_day = if pauses.by_routine.is_empty() {
            DEFAULT_ALL_DAY_FROM
        } else {
            DeviceSettings::new(self.store).all_day_from()?
        };
        let rows_on = |day: Day| {
            let mut rows: Vec<AgendaRow> = routines
                .iter()
                .flat_map(|(routine, note)| {
                    routine
                        .on(day)
                        .into_iter()
                        .filter(|occurrence| {
                            routine.done_at(occurrence).is_some()
                                || !pauses.holds_occurrence(routine, occurrence, wall, all_day)
                        })
                        .map(|occurrence| AgendaRow {
                            routine: routine.clone(),
                            occurrence,
                            note: note.clone(),
                        })
                })
                .collect();
            rows.sort_by(agenda_order);
            rows
        };
        Ok(Agenda {
            today,
            today_rows: rows_on(today),
            tomorrow_rows: rows_on(today.add_days(1)),
            later_rows: (2..days)
                .map(|i| rows_on(today.add_days(i as i64)))
                .collect(),
        })
    }

    /// What lies on each day of `month` in `year` for the month calendar:
    /// the Occurrences of the Routines and Reminders not due more than
    /// once a week ([`Schedule::more_than_weekly`]), those Tomorrow added
    /// among them, by day, each day's in the Agenda's order. A day with
    /// nothing on it is left out, and as on the Agenda an Occurrence that
    /// starts in a pause of its Routine on `wall` unless it is Done
    /// (obf-1378). Each Routine's Occurrences are read once for the month.
    pub fn month_marks(
        &self,
        year: i64,
        month: i64,
        wall: &WallClock,
    ) -> Result<BTreeMap<Day, Vec<AgendaRow>>> {
        let first = Day::new(year, month, 1);
        let last = Day::new(year, month.saturating_add(1), 1).add_days(-1);
        let pauses = self.pauses()?;
        let all_day = if pauses.by_routine.is_empty() {
            DEFAULT_ALL_DAY_FROM
        } else {
            DeviceSettings::new(self.store).all_day_from()?
        };
        let mut by_day: BTreeMap<Day, Vec<AgendaRow>> = BTreeMap::new();
        for routine in self.all()? {
            if routine.schedule.more_than_weekly() {
                continue;
            }
            let occurrences = routine.between(first, last);
            if occurrences.is_empty() {
                continue;
            }
            let note = self.note(&routine)?;
            for occurrence in occurrences {
                if routine.done_at(&occurrence).is_none()
                    && pauses.holds_occurrence(&routine, &occurrence, wall, all_day)
                {
                    continue;
                }
                by_day.entry(occurrence.day).or_default().push(AgendaRow {
                    routine: routine.clone(),
                    occurrence,
                    note: note.clone(),
                });
            }
        }
        for rows in by_day.values_mut() {
            rows.sort_by(agenda_order);
        }
        Ok(by_day)
    }

    /// What the cards tick today (#215), by the id of the Note each
    /// Routine and Reminder shows under, with days as `wall` shows them:
    /// of each with an Occurrence today, in the order of today's Agenda,
    /// its first one today neither Done nor skipped, else its last one
    /// today. Read once for all the cards of a list; the Notes in the
    /// order their first Routine comes.
    pub fn today_by_note(&self, wall: &WallClock) -> Result<Vec<(String, Vec<AgendaRow>)>> {
        let mut by_routine: Vec<AgendaRow> = Vec::new();
        for row in self.agenda(wall)?.today_rows {
            match by_routine
                .iter_mut()
                .find(|held| held.routine.id == row.routine.id)
            {
                None => by_routine.push(row),
                Some(held) if held.done().is_some() || held.skipped().is_some() => *held = row,
                Some(_) => {}
            }
        }
        let mut by_note: Vec<(String, Vec<AgendaRow>)> = Vec::new();
        for row in by_routine {
            let Some(id) = row.note.as_ref().map(|n| n.id.clone()) else {
                continue;
            };
            match by_note.iter_mut().find(|(held, _)| *held == id) {
                Some((_, rows)) => rows.push(row),
                None => by_note.push((id, vec![row])),
            }
        }
        Ok(by_note)
    }

    /// Writes the fields of `schedule` that differ from what is there.
    pub(crate) fn write_schedule(&self, id: &str, schedule: &Schedule) -> Result<()> {
        let current = self.store.current_fields(id)?;
        let write = |field: &str, value: Option<&str>| -> Result<()> {
            let held = current.iter().find(|(k, _)| *k == field);
            if held.is_some_and(|(_, v)| v == value) {
                return Ok(());
            }
            self.store.append(id, field, value, None).map(drop)
        };
        let times: Vec<String> = schedule.times.iter().map(ToString::to_string).collect();
        write(keys::START, Some(&schedule.start.to_string()))?;
        write(keys::TIMES, Some(&times.join(",")))?;
        let rule = schedule.rule.as_ref().map(Recurrence::format);
        write(keys::RULE, rule.as_deref())
    }

    fn untrash(&self, routine: &Routine) -> Result<()> {
        self.store.append(&routine.id, keys::TRASHED, None, None)?;
        if routine.trashed_with.is_some() {
            self.store
                .append(&routine.id, keys::TRASHED_WITH, None, None)?;
        }
        Ok(())
    }

    /// The Routine `id`, which must not be in the trash.
    fn require(&self, id: &str) -> Result<Routine> {
        self.by_id(id)?
            .filter(|r| !r.is_trashed())
            .ok_or_else(|| Error::Invalid(format!("not a Routine: {id}")))
    }
}

/// The Agenda's order: by Occurrence, then by the Note's text, then by
/// id, as the Dart core sorts.
/// Whether the schedule version the Routine `fields` hold is 1: absent
/// or `1` exactly.
fn known_schedule_version(fields: &Fields) -> bool {
    matches!(fields.get(keys::SCHEDULE_VERSION), None | Some("1"))
}

fn agenda_order(a: &AgendaRow, b: &AgendaRow) -> Ordering {
    let text = |r: &AgendaRow| r.note.as_ref().map(|n| n.text.clone()).unwrap_or_default();
    a.occurrence
        .cmp(&b.occurrence)
        .then_with(|| utf16_cmp(&text(a), &text(b)))
        .then_with(|| utf16_cmp(&a.routine.id, &b.routine.id))
}

#[cfg(test)]
mod tests;
