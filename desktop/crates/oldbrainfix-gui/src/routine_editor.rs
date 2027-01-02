//! Making or changing a Routine or Reminder in its dialog, as the
//! phone's Routine editor does: the Note it comes from (or a text for a
//! new Note), its schedule in a simple editor (once, every N days, weeks,
//! months or years, chosen weekdays, every N months on a day or on the
//! Nth or last weekday, each but once ending never, on a day or after a
//! number of times) or as an RRULE in the advanced mode, its start day
//! and times of day, the next Occurrences, its Ring (obf-1256): the sound
//! every Device rings it with, one shipped with the app or this Device's
//! own, with Listen to hear it ([`Intent::Listen`]); in Advanced under it
//! its own Re-nag interval or this Device's default, and Escalation
//! (obf-1257), which Simple keeps as they are. A new Session
//! (#104) has its pool, count, weekdays' counts and rule on top of the
//! schedule ([`SessionDraft`]); Save says under each field what to fix.
//! A Routine of a Session Note only says when it runs it: the setup lies
//! on the Note, on its page (#191), and making a plain Note a Session
//! shows the setup alone ([`RoutineEditor::make_session`]). Save
//! writes it, and so does leaving it by Esc, a click beside it or back
//! with a change that can be saved (#275, [`crate::leave_saves`]); Cancel
//! drops the edit. Opened from a
//! capture for the Note not written yet (#113), Save hands back what was
//! set up instead ([`RoutineEditor::choice`]), as the phone's
//! `chooseSchedule`. A saved Routine has History beside its heading, as
//! in the phone's bar (Q400). Under the schedule it lists the person's
//! own Heads-ups, each removable, and offers more (obf-1046); a Member
//! who may not change the Routine sees the rest without editing it, and
//! Save keeps only the Heads-ups ([`RoutineEditor::heads_ups_only`]). A
//! Ring a newer version saved is shown so, and kept as it is, its Re-nag
//! and Escalation too. The Ring offers a sound of one's own (obf-1258): a
//! file picked or a recording made, converted beside the window
//! ([`crate::own_sound`]), refused with the reason where it lasts 30
//! seconds or more or holds no sound; Save stores it, and in a Shared
//! Area a line says everyone there hears it. Before the Heads-ups a saved
//! repeating Routine offers Pause… ([`Intent::Pause`], obf-1378), and
//! while paused shows its line, "Back on 11 Jan" or "Paused", with
//! Unpause; both write at once.

use std::collections::BTreeSet;
use std::sync::Arc;

use chrono::{DateTime, Duration, NaiveDateTime, Utc};
use egui::{Id, RichText, TextEdit, Ui};
use oldbrainfix_core::alarms::DEFAULT_ESCALATION;
use oldbrainfix_core::routines::keys::OWN_SOUND_PREFIX;
use oldbrainfix_core::routines::{OWN_SOUND_KIND, SHIPPED_SOUNDS, heads_up_keys};
use oldbrainfix_core::schedule::WallClock;
use oldbrainfix_core::schedule::WeekdayRule;
use oldbrainfix_core::schedule_sentence::{
    self, QuickChip, QuickReminder, SentenceNow, SimpleSchedule,
};
use oldbrainfix_core::settings::{DEFAULT_DAY_START, DeviceSettings};
use oldbrainfix_core::{
    ClockTime, Day, Note, Notes, Occurrence, Recurrence, RepeatEnd, RepeatKind, RepeatUnit,
    Routine, RoutinePause, RoutinePauses, Routines, Schedule, SimpleRepeat, Store,
};

use crate::all_routines_view::routine_name;
use crate::app::{Wall, chip_row, embossed, icon_button};
use crate::capture_choices::{OwnSoundChoice, ScheduleChoice, SessionChoice};
use crate::design;
use crate::icons;
use crate::l10n::L10n;
use crate::leave_saves::Leaving;
use crate::own_sound::{self, Converting, Made, Refusal};
use crate::schedule_text::{
    clock_text, day_text, heads_up_before, occurrence_time, pause_line, schedule_text,
    weekday_long, weekday_text,
};
use crate::session_editor::{SessionDraft, SessionIntent};
use crate::spotlight;
use crate::theme::{self, Tones};
use oldbrainfix_core::saturating::SaturatingAdd;

/// The Re-nag intervals offered, in minutes (the phone's choices).
pub const RENAG_CHOICES: [i64; 5] = [5, 10, 15, 30, 60];

/// The numbers of ignored Re-nags offered before Escalation.
pub const ESCALATION_CHOICES: [i64; 5] = [1, 2, 3, 5, 10];

/// How many coming Occurrences the editor shows.
const PREVIEW: usize = 3;

/// The most times a repeat can end after, as on the phone.
const MAX_COUNT: i64 = 99_999;

/// Now by the store's clock on `wall`, with this Device's day start: what
/// the sentence's relative words and a new Reminder's chips are read at
/// (#271). Asked anew each frame; while the day start cannot be read, at
/// 09:00.
pub fn sentence_now(store: &Store, wall: &WallClock) -> SentenceNow {
    DeviceSettings::new(store)
        .sentence_now(wall)
        .unwrap_or_else(|_| SentenceNow::at(wall(store.now()), DEFAULT_DAY_START))
}

/// The label of a new Reminder's chip, with its time (#271).
pub fn quick_label(t: &L10n, quick: &QuickReminder) -> String {
    let time = clock_text(quick.time);
    match quick.chip {
        QuickChip::InAnHour => t.quick_in_an_hour(&time),
        QuickChip::Tonight => t.quick_tonight(&time),
        QuickChip::Tomorrow => t.quick_tomorrow(&time),
        QuickChip::InAWeek => t.quick_in_a_week(&time),
    }
}

/// What the user asked of the editor.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Intent {
    Save,
    /// Delete, without asking; Ctrl+Z brings it back (#268).
    Delete,
    Close,
    /// Show the Note it comes from.
    OpenNote(String),
    /// Show the History of the Routine with this id.
    History(String),
    /// Ask for a custom Heads-up, a number and a unit (obf-1087).
    CustomHeadsUp,
    /// Play the shipped sound named, or this Device's own for `None`
    /// (obf-1256), the editor staying open.
    Listen(Option<&'static str>),
    /// Play the sound of one's own offered ([`RoutineEditor::own_bytes`],
    /// obf-1258), the editor staying open.
    ListenOwn,
    /// Pick, record or stop recording a sound of one's own (obf-1258).
    OwnSound(OwnAsk),
    /// Something asked of a Session's part.
    Session(SessionIntent),
    /// Ask how long to pause the Routine with this id (obf-1378).
    Pause(String),
    /// End the pause of the Routine with this id at once (obf-1378).
    Unpause(String),
}

/// One Routine or Reminder being made or changed.
#[derive(Debug, Clone)]
pub struct RoutineEditor {
    /// The Routine changed; `None` for a new one.
    pub routine: Option<String>,
    /// The Note it comes from: the one a new one spawns from, or the one
    /// an existing one links back to; `None` for a new one made with its
    /// Note behind the scenes, or when the Note is gone.
    pub note: Option<Note>,
    /// Whether it comes from a Note at all (it does unless new from text).
    from_note: bool,
    /// The text of the Note made behind the scenes.
    pub text: String,
    /// The text so far of the Note being captured, not written yet, that
    /// a new one is set up for; `None` otherwise.
    capture: Option<String>,
    pub advanced: bool,
    pub kind: RepeatKind,
    pub every: i64,
    pub unit: RepeatUnit,
    pub weekdays: BTreeSet<u32>,
    /// N in every N months, for the month kinds.
    pub months: i64,
    /// The day of the month; the start's until one is chosen.
    pub month_day: Option<i64>,
    /// 1 to 4 or -1 for the last, and the weekday; the start's position
    /// in its month until they are chosen.
    pub ordinal: Option<i64>,
    pub nth_weekday: Option<u32>,
    pub end: RepeatEnd,
    /// The end day and number, kept while another end is chosen.
    pub until: Option<Day>,
    /// The end day as typed.
    pub until_text: String,
    pub count: i64,
    /// The RRULE of the advanced mode.
    pub rule: String,
    pub start: Day,
    /// The start day as typed.
    pub start_text: String,
    pub times: Vec<ClockTime>,
    /// A time of day being typed in, the current time at first.
    pub time_text: String,
    /// Whether the time field takes the current time when it shows next:
    /// when the editor opens and after a time is added.
    time_now: bool,
    /// Its own Re-nag interval in minutes; `None` for the Device's.
    pub renag: Option<i64>,
    /// After how many ignored Re-nags it escalates; `None` when off.
    pub escalation: Option<i64>,
    /// The shipped sound it rings with, one of [`SHIPPED_SOUNDS`];
    /// `None` for each Device's own (obf-1256).
    pub sound: Option<&'static str>,
    /// Whether its Ring was saved by a newer version: shown so, never
    /// written ([`Routine::ring_newer`]).
    ring_newer: bool,
    /// Whether the person chose Advanced (ADR 0041), never chosen
    /// counting as Advanced: only then does the Ring show its Re-nag and
    /// Escalation (obf-1257). Set before each [`RoutineEditor::show`].
    pub person_advanced: bool,
    /// The sound Listen was clicked for, for [`RoutineEditor::show`] to
    /// hand on.
    listen_asked: Option<Option<&'static str>>,
    /// The Ring's sound of one's own (obf-1258).
    own: OwnRing,
    device_renag: i64,
    today: Day,
    /// What is edited now; `None` while it is no schedule.
    schedule: Option<Schedule>,
    rule_error: Option<String>,
    next: Vec<Occurrence>,
    /// The schedule as a sentence, as typed or as written (#227).
    pub sentence: String,
    /// The byte ranges of `sentence` not understood.
    sentence_unknown: Vec<std::ops::Range<usize>>,
    /// The schedule `sentence` is of; `None` on an Advanced schedule.
    sentence_shown: Option<SimpleSchedule>,
    /// Whether the sentence is being typed: its line has the keyboard,
    /// or had it when a click began, which may be on a suggestion.
    sentence_typing: bool,
    /// Whether its first field still waits for the keyboard it takes as
    /// it opens (#277): the text, else the sentence.
    focus_first: bool,
    /// A new Reminder's chips as last shown (#271): drawn a frame on, so
    /// a click lands on the chip it was aimed at though one went since.
    quick_shown: Vec<QuickReminder>,
    /// Opened on a day of the month calendar, which the chips would
    /// move away from: none are offered.
    on_day: bool,
    /// A new Session's part.
    session: Option<SessionDraft>,
    /// Whether it makes its plain Note a Session, its setup alone,
    /// without a schedule (#191).
    makes: bool,
    /// Whether it has a History to open: a Routine saved, not a
    /// Reminder, as it was opened.
    history: bool,
    /// Where the Note made behind the scenes is filed; `None` for
    /// Unsorted.
    pub place: Option<String>,
    /// Whether the text made behind the scenes is the name of what is
    /// made, as on the New Session page (#161): asked for as its name,
    /// and said when missing, which `name_missing` holds.
    named: bool,
    name_missing: bool,
    /// The person's own Heads-ups in minutes before an Occurrence,
    /// ascending (obf-1046); on an all-day schedule only the whole days
    /// among them count ([`RoutineEditor::kept_heads_ups`]), the others
    /// kept for a time set again.
    pub heads_ups: Vec<i64>,
    /// Whether "Custom…" was picked in "Add heads-up" (obf-1087), for
    /// [`RoutineEditor::show`] to ask for it.
    custom_asked: bool,
    /// Whether only the Heads-ups are edited, the rest shown as it is: a
    /// Routine this Device may not change (obf-1046).
    locked: bool,
    /// What Save writes, as the editor opened, to tell on leaving whether
    /// anything changed (#275).
    opened: Edited,
    /// The pause the Routine is in now, as the app read it (obf-1378);
    /// written at once by Pause… and Unpause, never by Save.
    pub pause: Option<RoutinePause>,
    /// What its panel asked, Pause… or Unpause, for
    /// [`RoutineEditor::show`] to hand on.
    pause_asked: Option<Intent>,
    /// What the preview leaves out of a saved Routine's next Occurrences,
    /// as the app read it ([`RoutineEditor::set_paused`], obf-1378).
    paused: Option<PausedPreview>,
    /// `next` as the preview shows it: of a saved Routine without what
    /// starts in the person's pauses of it (obf-1378).
    shown_next: Vec<Occurrence>,
}

/// What the preview of a saved Routine's next Occurrences leaves out
/// (obf-1378): the Routine as saved, the person's pauses, the wall clock
/// they are read on and the Device's all-day time, as the app read them.
#[derive(Clone)]
pub struct PausedPreview {
    pub routine: Routine,
    pub pauses: Arc<RoutinePauses>,
    pub wall: Wall,
    pub all_day: ClockTime,
}

impl std::fmt::Debug for PausedPreview {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("PausedPreview")
            .field("routine", &self.routine.id)
            .field("pauses", &self.pauses)
            .field("all_day", &self.all_day)
            .finish_non_exhaustive()
    }
}

/// What Save writes of the editor, to compare with how it opened: the
/// schedule, or while there is none the rule typed, Re-nag, Escalation,
/// the text and a Session's part; not the view, such as the sentence,
/// the time being typed or the pool's filter.
#[derive(Debug, Clone, Default, PartialEq)]
struct Edited {
    schedule: Option<Schedule>,
    rule: Option<(bool, String)>,
    renag: Option<i64>,
    escalation: Option<i64>,
    sound: Option<&'static str>,
    own: Option<OwnKey>,
    text: String,
    session: Option<SessionChoice>,
    heads_ups: Vec<i64>,
}

impl RoutineEditor {
    /// A new Routine, or a Reminder at the next full hour when
    /// `reminder`, spawned from `note` or, without, with its Note made
    /// from a text.
    pub fn new(
        note: Option<Note>,
        reminder: bool,
        now: DateTime<Utc>,
        wall: &dyn Fn(DateTime<Utc>) -> NaiveDateTime,
        device_renag: Duration,
    ) -> RoutineEditor {
        let shown = wall(now);
        let today = Day::of(shown);
        let (kind, start, times) = if reminder {
            // The next full hour, today or just after midnight.
            let next = Day::of(wall(now.saturating_add(Duration::hours(1))));
            let hour = chrono::Timelike::hour(&shown).saturating_add(1) % 24;
            (
                RepeatKind::Once,
                next,
                ClockTime::new(hour, 0).into_iter().collect(),
            )
        } else {
            // A new Routine or Session: every day, All day.
            (RepeatKind::Every, today, Vec::new())
        };
        let mut editor = RoutineEditor {
            routine: None,
            from_note: note.is_some(),
            note,
            text: String::new(),
            capture: None,
            advanced: false,
            kind,
            every: 1,
            unit: RepeatUnit::Days,
            weekdays: BTreeSet::new(),
            months: 1,
            month_day: None,
            ordinal: None,
            nth_weekday: None,
            end: RepeatEnd::Never,
            until: None,
            until_text: String::new(),
            count: 10,
            rule: String::new(),
            start,
            start_text: start.to_string(),
            times,
            time_text: String::new(),
            time_now: true,
            renag: None,
            escalation: None,
            sound: None,
            ring_newer: false,
            person_advanced: true,
            listen_asked: None,
            own: OwnRing::default(),
            device_renag: device_renag.num_minutes(),
            today,
            schedule: None,
            rule_error: None,
            next: Vec::new(),
            sentence: String::new(),
            sentence_unknown: Vec::new(),
            sentence_shown: None,
            sentence_typing: false,
            focus_first: true,
            quick_shown: Vec::new(),
            on_day: false,
            session: None,
            makes: false,
            history: false,
            place: None,
            named: false,
            name_missing: false,
            heads_ups: Vec::new(),
            custom_asked: false,
            locked: false,
            opened: Edited::default(),
            pause: None,
            pause_asked: None,
            paused: None,
            shown_next: Vec::new(),
        };
        editor.update();
        editor.opened_now()
    }

    /// The New Session page (#161): its name, its pool of `draft` with
    /// "New Tally" at its end, its count and rule, and its schedule every
    /// day, all day, at first, as any new Session; its Note filed into
    /// `place`.
    pub fn new_session_page(
        place: Option<String>,
        draft: SessionDraft,
        now: DateTime<Utc>,
        wall: &dyn Fn(DateTime<Utc>) -> NaiveDateTime,
        device_renag: Duration,
    ) -> RoutineEditor {
        let mut editor = RoutineEditor::new(None, false, now, wall, device_renag);
        editor.place = place;
        editor.named = true;
        let mut draft = draft;
        draft.new_tally = true;
        editor.session = Some(draft);
        editor.update();
        editor.opened_now()
    }

    /// The setup's page of a Session made of the plain Note `note` from
    /// its kind badge (#191): the Note, then its pool of `draft` with
    /// "New Tally" at its end, filed where the Note is, its count, its
    /// weekdays' counts and its rule; no schedule, its Routines being
    /// that. Save makes the Note a Session.
    pub fn make_session(
        note: Note,
        draft: SessionDraft,
        now: DateTime<Utc>,
        wall: &dyn Fn(DateTime<Utc>) -> NaiveDateTime,
        device_renag: Duration,
    ) -> RoutineEditor {
        let place = note.place.clone();
        let mut editor = RoutineEditor::new(Some(note), false, now, wall, device_renag);
        editor.place = place;
        editor.makes = true;
        let mut draft = draft;
        draft.new_tally = true;
        editor.session = Some(draft);
        editor.opened_now()
    }

    /// Whether it makes its plain Note a Session (#191).
    pub fn makes_session(&self) -> bool {
        self.makes
    }

    /// Puts the Tally `id`, shown as `name`, made from the New Session
    /// page, first in its pool, ticked.
    pub fn add_made_tally(&mut self, id: &str, name: &str) {
        if let Some(draft) = &mut self.session {
            draft.add_made(id, name);
        }
    }

    /// A new Routine, or a Reminder when `reminder`, set up for the Note
    /// being captured with `text` so far: Save hands it back as a
    /// [`ScheduleChoice`] instead of writing it.
    pub fn choose(
        text: &str,
        reminder: bool,
        now: DateTime<Utc>,
        wall: &dyn Fn(DateTime<Utc>) -> NaiveDateTime,
        device_renag: Duration,
    ) -> RoutineEditor {
        let mut editor = RoutineEditor::new(None, reminder, now, wall, device_renag);
        editor.from_note = true;
        editor.capture = Some(text.trim().to_string());
        editor
    }

    /// Whether it is set up for the Note being captured.
    pub fn capturing(&self) -> bool {
        self.capture.is_some()
    }

    /// Makes it a new Session, `draft` for its part.
    pub fn with_session(mut self, draft: SessionDraft) -> RoutineEditor {
        self.session = Some(draft);
        self.opened_now()
    }

    /// Makes it a new Reminder on `day`, all day, as "+" on a day of the
    /// month calendar opens it; left so, it makes nothing.
    pub fn on_day(mut self, day: Day) -> RoutineEditor {
        self.kind = RepeatKind::Once;
        self.start = day;
        self.start_text = day.to_string();
        self.times.clear();
        self.on_day = true;
        self.update();
        self.opened_now()
    }

    /// The Session's part, when it is one.
    pub fn session(&self) -> Option<&SessionDraft> {
        self.session.as_ref()
    }

    /// The editor of `routine`, which links back to `note`.
    pub fn edit(
        routine: &Routine,
        note: Option<Note>,
        today: Day,
        device_renag: Duration,
    ) -> RoutineEditor {
        let schedule = &routine.schedule;
        let mut editor = RoutineEditor {
            routine: Some(routine.id.clone()),
            note,
            from_note: true,
            text: String::new(),
            capture: None,
            advanced: false,
            kind: RepeatKind::Every,
            every: 1,
            unit: RepeatUnit::Days,
            weekdays: BTreeSet::new(),
            months: 1,
            month_day: None,
            ordinal: None,
            nth_weekday: None,
            end: RepeatEnd::Never,
            until: None,
            until_text: String::new(),
            count: 10,
            rule: schedule
                .rule
                .as_ref()
                .map(Recurrence::format)
                .unwrap_or_default(),
            start: schedule.start,
            start_text: schedule.start.to_string(),
            times: schedule.times.clone(),
            time_text: String::new(),
            time_now: true,
            renag: routine.renag.map(|r| r.num_minutes()),
            escalation: routine.escalation,
            sound: shipped_name(routine.sound.as_deref()),
            ring_newer: routine.ring_newer,
            person_advanced: true,
            listen_asked: None,
            own: OwnRing::of(routine),
            device_renag: device_renag.num_minutes(),
            today,
            schedule: None,
            rule_error: None,
            next: Vec::new(),
            sentence: String::new(),
            sentence_unknown: Vec::new(),
            sentence_shown: None,
            sentence_typing: false,
            focus_first: true,
            quick_shown: Vec::new(),
            on_day: false,
            session: None,
            makes: false,
            history: !routine.is_reminder(),
            place: None,
            named: false,
            name_missing: false,
            heads_ups: Vec::new(),
            custom_asked: false,
            locked: false,
            opened: Edited::default(),
            pause: None,
            pause_asked: None,
            paused: None,
            shown_next: Vec::new(),
        };
        match SimpleRepeat::of(schedule.rule.as_ref()) {
            Some(simple) => editor.take_simple(&simple),
            None => editor.advanced = true,
        }
        editor.update();
        editor.opened_now()
    }

    /// With the person's own Heads-ups `minutes` (obf-1046), as it
    /// opens.
    pub fn with_heads_ups(mut self, minutes: &[i64]) -> RoutineEditor {
        self.heads_ups = minutes.to_vec();
        self.heads_ups.sort_unstable();
        self.heads_ups.dedup();
        self.opened_now()
    }

    /// Only its Heads-ups edited (obf-1046): of a Routine this Device may
    /// not change, the rest shown as it is, and Save keeping only them.
    pub fn heads_ups_only(mut self) -> RoutineEditor {
        self.locked = true;
        // No field to type in takes the keyboard.
        self.focus_first = false;
        self.opened_now()
    }

    /// Whether only its Heads-ups are edited.
    pub fn locked(&self) -> bool {
        self.locked
    }

    /// The sound of one's own the Ring offers (obf-1258), and whether it
    /// is the one chosen.
    pub fn own_sound(&self) -> Option<(&OwnShown, bool)> {
        self.own.shown.as_ref().map(|own| (own, self.own.chosen))
    }

    /// Whether a sound of one's own is being recorded or converted.
    pub fn own_busy(&self) -> bool {
        self.own.busy()
    }

    /// The bytes of the sound of one's own offered, for Listen: the one
    /// made now, or the one `store` holds; `None` where they are missing.
    pub fn own_bytes(&self, store: &Store) -> Option<Vec<u8>> {
        let own = self.own.shown.as_ref()?;
        match (&own.bytes, &own.hash) {
            (Some(bytes), _) => Some(bytes.to_vec()),
            (None, Some(hash)) => store.blob(OWN_SOUND_KIND, hash),
            (None, None) => None,
        }
    }

    /// Converts the sound file at `path` beside the window (obf-1258):
    /// chosen once done, or refused with the reason.
    pub fn convert_file(&mut self, path: std::path::PathBuf) {
        let name = path.file_name().map(|n| n.to_string_lossy().into_owned());
        self.own.convert(name, move || {
            // A file larger than any Attachment may be (256 MiB, ADR 0047)
            // is no sound of under 30 seconds: refused before it is read.
            let size = std::fs::metadata(&path)
                .map_err(|_| Refusal::NoSound)?
                .len();
            if size > 256 << 20 {
                return Err(Refusal::NoSound);
            }
            let bytes = std::fs::read(&path).map_err(|_| Refusal::NoSound)?;
            own_sound::convert(bytes)
        });
    }

    /// Converts what the microphone recorded, `None` when it heard
    /// nothing (obf-1258).
    pub fn convert_recorded(&mut self, recorded: Option<Vec<u8>>) {
        self.own.recording = None;
        match recorded {
            Some(bytes) => self
                .own
                .convert(None, move || own_sound::convert_recording(bytes)),
            None => self.own.refused = Some(OwnRefusal::Sound(Refusal::NoSound)),
        }
    }

    /// How long the recording for a sound of one's own runs, `None` when
    /// none does; the window tells before each frame.
    pub fn set_recording(&mut self, elapsed: Option<std::time::Duration>) {
        self.own.recording = elapsed;
    }

    /// Says there is no microphone to record with.
    pub fn refuse_microphone(&mut self) {
        self.own.refused = Some(OwnRefusal::NoMicrophone);
    }

    /// Whether the Routine lies in a Shared Area, `None` until told.
    pub fn shared(&self) -> Option<bool> {
        self.own.shared
    }

    /// Tells it whether the Routine lies in a Shared Area, which a sound
    /// of one's own says (obf-1258).
    pub fn set_shared(&mut self, shared: bool) {
        self.own.shared = Some(shared);
    }

    /// The entity whose Area the Routine lies in: the Routine, else its
    /// Note, else the place a new one is filed in.
    pub fn area_entity(&self) -> Option<&str> {
        self.routine
            .as_deref()
            .or(self.note.as_ref().map(|n| n.id.as_str()))
            .or(self.place.as_deref())
    }

    /// The Heads-ups Save writes: those set, ascending, on an all-day
    /// schedule only the whole days among them.
    pub fn kept_heads_ups(&self) -> Vec<i64> {
        let all_day = self.times.is_empty();
        self.heads_ups
            .iter()
            .copied()
            .filter(|m| !all_day || m % 1440 == 0)
            .collect()
    }

    /// Whether the schedule is all-day, without times, which takes whole
    /// days only as Heads-ups.
    pub fn all_day(&self) -> bool {
        self.times.is_empty()
    }

    /// The Heads-ups offered to add: those of the schedule's kind not set
    /// yet; "Custom…" follows them (obf-1087).
    pub fn heads_up_choices(&self) -> Vec<i64> {
        let kept = self.kept_heads_ups();
        heads_up_keys::choices(self.all_day())
            .iter()
            .copied()
            .filter(|m| !kept.contains(m))
            .collect()
    }

    /// Adds the Heads-up `minutes` before an Occurrence.
    pub fn add_heads_up(&mut self, minutes: i64) {
        if !self.heads_ups.contains(&minutes) {
            self.heads_ups.push(minutes);
            self.heads_ups.sort_unstable();
        }
    }

    /// What Save writes of it now.
    fn edited(&self) -> Edited {
        Edited {
            schedule: self.schedule.clone(),
            rule: self
                .schedule
                .is_none()
                .then(|| (self.advanced, self.rule.trim().to_string())),
            renag: self.renag,
            escalation: self.escalation,
            sound: self.sound,
            own: self.own.key(),
            text: self.text.trim().to_string(),
            session: self.session.as_ref().map(SessionDraft::choice),
            heads_ups: self.kept_heads_ups(),
        }
    }

    /// Gives `field`, the first field shown, the keyboard as the editor
    /// opens; asked again past the dialog's first, sizing pass, which
    /// drops it.
    fn take_first_focus(&mut self, ui: &Ui, field: &egui::Response) {
        if self.focus_first {
            field.request_focus();
            self.focus_first = ui.is_sizing_pass() || !field.has_focus();
        }
    }

    /// Takes what it holds now as how it opened.
    fn opened_now(mut self) -> RoutineEditor {
        self.opened = self.edited();
        self
    }

    /// Whether anything Save writes differs from how it opened (#275).
    pub fn changed(&self) -> bool {
        self.edited() != self.opened
    }

    /// Whether leaving may save (#275): what Save takes, a Session's part
    /// and name that need no fixing, and a schedule that still happens,
    /// unless it is the one it opened with, such as a past Reminder's.
    pub fn leave_valid(&self) -> bool {
        self.can_save()
            && self.session.as_ref().is_none_or(SessionDraft::valid)
            && !(self.named && self.text.trim().is_empty())
            && (self.makes || !self.next.is_empty() || self.schedule == self.opened.schedule)
    }

    /// What leaving it comes to (#275).
    pub fn leaving(&self) -> Leaving {
        Leaving::of(self.changed(), self.leave_valid())
    }

    /// Keep editing after "Discard changes?": a missing name and a
    /// Session's part to fix say so under their fields, as Save does.
    pub fn show_what_to_fix(&mut self) {
        self.name_missing = self.named && self.text.trim().is_empty();
        self.session_to_fix();
    }

    fn take_simple(&mut self, simple: &SimpleRepeat) {
        self.kind = simple.kind;
        match simple.kind {
            RepeatKind::Once => {}
            RepeatKind::Every => {
                self.every = simple.every;
                self.unit = simple.unit;
            }
            RepeatKind::Weekdays => self.weekdays = simple.weekdays.clone(),
            RepeatKind::MonthDay => {
                self.months = simple.every;
                self.month_day = simple.month_day;
            }
            RepeatKind::MonthWeekday => {
                if let Some(nth) = simple.nth {
                    self.months = simple.every;
                    self.ordinal = nth.ordinal;
                    self.nth_weekday = Some(nth.weekday);
                }
            }
        }
        self.end = simple.end();
        if let Some(until) = simple.until {
            self.until = Some(until);
            self.until_text = until.to_string();
        }
        if let Some(count) = simple.count {
            self.count = count;
        }
    }

    /// Where `day` lies in its month: the 1st to 4th of its weekday, or
    /// -1 for a 5th, which is the last.
    fn ordinal_of(day: Day) -> i64 {
        let nth = i64::from((day.day.saturating_sub(1) / 7).saturating_add(1));
        if nth > 4 { -1 } else { nth }
    }

    /// The end day, or a month after the start while none is chosen.
    fn until_day(&self) -> Day {
        self.until.unwrap_or_else(|| {
            Day::new(
                self.start.year,
                i64::from(self.start.month).saturating_add(1),
                i64::from(self.start.day),
            )
        })
    }

    /// The repeat the simple editor shows.
    fn simple_repeat(&self) -> SimpleRepeat {
        let count = (self.end == RepeatEnd::Count).then_some(self.count);
        let until = (self.end == RepeatEnd::Until).then(|| self.until_day());
        let simple = match self.kind {
            RepeatKind::Once => return SimpleRepeat::once(),
            RepeatKind::Every => SimpleRepeat::every(self.every, self.unit),
            RepeatKind::Weekdays => SimpleRepeat::weekdays(self.weekdays.clone()),
            RepeatKind::MonthDay => SimpleRepeat::month_day(
                self.month_day.unwrap_or(i64::from(self.start.day)),
                self.months,
            ),
            RepeatKind::MonthWeekday => SimpleRepeat::month_weekday(
                WeekdayRule {
                    weekday: self.nth_weekday.unwrap_or(self.start.weekday()),
                    ordinal: Some(self.ordinal.unwrap_or(Self::ordinal_of(self.start))),
                },
                self.months,
            ),
        };
        simple.ending(count, until)
    }

    /// The rule the simple editor shows.
    fn simple_rule(&self) -> Option<Recurrence> {
        self.simple_repeat().to_rule()
    }

    /// The schedule as the simple editor holds it; `None` in the advanced
    /// mode.
    pub fn simple_schedule(&self) -> Option<SimpleSchedule> {
        (!self.advanced).then(|| SimpleSchedule::new(self.simple_repeat(), self.start, &self.times))
    }

    /// Reads `text` typed into the schedule's sentence in the language
    /// of `t`, its relative words at `now` (#271): a schedule it reads
    /// fills the chips and times, the parts not understood are marked and
    /// change nothing (#227).
    pub fn type_sentence(&mut self, t: &L10n, text: &str, now: &SentenceNow) {
        self.sentence = text.to_string();
        let read = schedule_sentence::read_at(text, t.locale(), now);
        self.sentence_unknown = read.unknown;
        if let Some(schedule) = read.schedule {
            self.take_schedule(&schedule);
            self.sentence_shown = Some(schedule);
        }
    }

    /// Fills the chips and times with `schedule`.
    fn take_schedule(&mut self, schedule: &SimpleSchedule) {
        self.start = schedule.start;
        self.start_text = schedule.start.to_string();
        self.times.clone_from(&schedule.times);
        self.take_simple(&schedule.repeat);
        self.update();
    }

    /// Whether it offers the chips In 1 h, Tonight, Tomorrow and In a
    /// week (#271): a new Reminder, or a new Routine set to Once, in the
    /// simple mode; not a Session or its setup.
    pub fn offers_quick(&self) -> bool {
        self.routine.is_none()
            && self.session.is_none()
            && !self.makes
            && !self.advanced
            && !self.on_day
            && self.kind == RepeatKind::Once
    }

    /// Sets the Reminder of `chip`, read again at `now`; a chip gone
    /// since, as Tonight from 19:00 on, sets nothing.
    pub fn take_quick(&mut self, chip: QuickChip, now: &SentenceNow) {
        if let Some(quick) = schedule_sentence::quick_reminders(now)
            .into_iter()
            .find(|q| q.chip == chip)
        {
            self.take_schedule(&quick.schedule());
        }
    }

    /// The parts of the sentence not understood, as byte ranges.
    pub fn sentence_unknown(&self) -> &[std::ops::Range<usize>] {
        &self.sentence_unknown
    }

    /// Writes the sentence of the schedule, unless the one being typed
    /// (`typing`) is of it; on an Advanced schedule its summary.
    fn show_sentence(&mut self, t: &L10n, typing: bool) {
        let simple = self.simple_schedule();
        if typing && simple.is_some() && simple == self.sentence_shown {
            return;
        }
        self.sentence = match (&simple, &self.schedule) {
            (Some(simple), _) => schedule_sentence::sentence(simple, t.locale(), self.today),
            (None, Some(schedule)) => schedule_text(t, schedule),
            (None, None) => String::new(),
        };
        self.sentence_unknown.clear();
        self.sentence_shown = simple;
    }

    /// Whether what is edited happens once.
    pub fn once(&self) -> bool {
        match &self.schedule {
            Some(schedule) => schedule.once(),
            None if self.advanced => self.rule.trim().is_empty(),
            None => self.kind == RepeatKind::Once,
        }
    }

    /// Reads the edit into the schedule and its coming Occurrences.
    fn update(&mut self) {
        self.rule_error = None;
        let rule = if self.advanced {
            let text = self.rule.trim();
            if text.is_empty() {
                None
            } else {
                match Recurrence::parse(text) {
                    Ok(rule) => Some(rule),
                    Err(e) => {
                        // The offending part; the core's message is not
                        // translated.
                        self.rule_error = Some(e.source);
                        None
                    }
                }
            }
        } else {
            self.simple_rule()
        };
        let once = if self.advanced {
            self.rule.trim().is_empty()
        } else {
            self.kind == RepeatKind::Once
        };
        if once && self.times.len() > 1 {
            self.times.truncate(1);
        }
        let weekdays_missing =
            !self.advanced && self.kind == RepeatKind::Weekdays && self.weekdays.is_empty();
        self.schedule = if self.rule_error.is_some() || weekdays_missing {
            None
        } else {
            Schedule::new(self.start, &self.times, rule)
        };
        self.next = self
            .schedule
            .as_ref()
            .map(|s| s.next(self.today, PREVIEW))
            .unwrap_or_default();
        self.read_shown_next();
    }

    /// Takes what the preview leaves out of the saved Routine's next
    /// Occurrences (obf-1378), as the app read it on opening and after
    /// Pause… and Unpause.
    pub fn set_paused(&mut self, paused: PausedPreview) {
        self.paused = Some(paused);
        self.read_shown_next();
    }

    /// Reads `next` as the preview shows it: of a saved Routine, those
    /// that start in one of the person's pauses of it left out, on the
    /// wall clock the app read them on (obf-1378).
    fn read_shown_next(&mut self) {
        self.shown_next = match (&self.paused, &self.schedule) {
            (Some(p), Some(schedule)) if !p.pauses.of(&p.routine).is_empty() => p.pauses.next_of(
                &p.routine, schedule, self.today, PREVIEW, &*p.wall, p.all_day,
            ),
            _ => self.next.clone(),
        };
    }

    /// The schedule as edited; `None` while it is none.
    pub fn schedule(&self) -> Option<&Schedule> {
        self.schedule.as_ref()
    }

    /// A Routine saves whatever became of its Note; a new one needs a Note
    /// in the lists to spawn from, or a text for one.
    pub fn can_save(&self) -> bool {
        // A sound of one's own on its way is waited for (obf-1258).
        if self.schedule.is_none() || self.own.busy() {
            return false;
        }
        if self.routine.is_some() || self.capture.is_some() {
            return true;
        }
        match &self.note {
            Some(note) => !note.is_trashed() && !note.is_merged(),
            // A missing name is said under its field once Save is
            // clicked.
            None if self.named => true,
            None => !self.from_note && !self.text.trim().is_empty(),
        }
    }

    /// Whether a Session's part needs fixing, which then says so under
    /// its fields.
    fn session_to_fix(&mut self) -> bool {
        let Some(draft) = &mut self.session else {
            return false;
        };
        if draft.valid() {
            return false;
        }
        draft.check();
        true
    }

    /// What was set up for the Note being captured, written nowhere;
    /// `None` while there is no schedule or a Session's part needs
    /// fixing, which then says so under its fields.
    pub fn choice(&mut self) -> Option<ScheduleChoice> {
        let schedule = self.schedule.clone()?;
        if self.session_to_fix() {
            return None;
        }
        Some(ScheduleChoice {
            schedule,
            renag: self.renag.map(Duration::minutes),
            escalation: self.escalation,
            sound: self.sound.map(str::to_string),
            own_sound: self.own.pending(),
            session: self.session.as_ref().map(SessionDraft::choice),
            heads_ups: self.kept_heads_ups(),
        })
    }

    /// Writes the Routine; its id, or `None` when a Session's part needs
    /// fixing first, which then says so under its fields and writes
    /// nothing.
    pub fn save(&mut self, store: &Store) -> oldbrainfix_core::Result<Option<String>> {
        if self.locked {
            let Some(id) = &self.routine else {
                return Err(oldbrainfix_core::Error::Invalid("no Routine".into()));
            };
            Routines::new(store).set_heads_ups(id, &self.kept_heads_ups())?;
            return Ok(Some(id.clone()));
        }
        self.name_missing = self.named && self.text.trim().is_empty();
        if self.session_to_fix() || self.name_missing {
            return Ok(None);
        }
        if self.makes {
            let (Some(note), Some(draft)) = (&self.note, &self.session) else {
                return Err(oldbrainfix_core::Error::Invalid("no Note".into()));
            };
            draft.choice().make(store, &note.id)?;
            return Ok(Some(note.id.clone()));
        }
        let routines = Routines::new(store);
        let Some(schedule) = &self.schedule else {
            return Err(oldbrainfix_core::Error::Invalid("no schedule".into()));
        };
        let id = match (&self.routine, &self.note, &self.session) {
            // Of a Session Note too: it only says when it runs it.
            (Some(id), _, _) => {
                routines.reschedule(id, schedule)?;
                id.clone()
            }
            (None, Some(note), Some(draft)) => draft.spawn(store, &note.id, schedule)?,
            (None, Some(note), None) => routines.spawn(&note.id, schedule)?.id,
            // A new Session without a Note: its Note is made from the text,
            // as a new Routine's is.
            (None, None, Some(draft)) => {
                let text = self.text.trim();
                if text.is_empty() {
                    return Err(oldbrainfix_core::Error::Invalid(
                        "the text must not be empty".into(),
                    ));
                }
                let place = self.place.as_deref();
                store.batch(|| {
                    let note = Notes::new(store).capture(text, place, None)?;
                    draft.spawn(store, &note.id, schedule)
                })?
            }
            (None, None, None) => routines.create(&self.text, schedule)?.id,
        };
        // A Ring a newer version saved is kept as it is, also one that
        // came by sync while the dialog was open: its sound, Re-nag and
        // Escalation (obf-1257).
        if routines.by_id(&id)?.is_some_and(|r| !r.ring_newer) {
            routines.set_renag(&id, self.renag.map(Duration::minutes))?;
            routines.set_escalation(&id, self.escalation)?;
            // The sound of one's own kept as it is unless a new one came
            // (obf-1258).
            match (
                self.own.pending(),
                self.own.chosen && self.own.shown.is_some(),
            ) {
                (Some(own), _) => own.set(&routines, &id)?,
                (None, true) => {}
                (None, false) => routines.set_sound(&id, self.sound)?,
            }
        }
        routines.set_heads_ups(&id, &self.kept_heads_ups())?;
        Ok(Some(id))
    }

    /// Draws the editor, `shown_now` being the time on the wall clock and
    /// `now` what the sentence and the chips are read at
    /// ([`sentence_now`]); what was asked of it.
    pub fn show(
        &mut self,
        ui: &mut Ui,
        t: &L10n,
        tones: Tones,
        shown_now: NaiveDateTime,
        now: &SentenceNow,
    ) -> Option<Intent> {
        let mut intent = None;
        let mut changed = false;
        let text = ui.visuals().text_color();
        let weak = ui.visuals().weak_text_color();
        let once = self.once();
        self.own.waker = Some(ui.ctx().clone());
        self.own.take_converted();
        let heading = match (&self.routine, once) {
            _ if self.makes => t.session(),
            _ if self.session.is_some() => t.new_session(),
            (None, true) => t.new_reminder(),
            (None, false) => t.new_routine(),
            (Some(_), true) => t.reminder(),
            (Some(_), false) => t.routine(),
        };
        egui::ScrollArea::vertical()
            .id_salt("routine")
            .auto_shrink([false, false])
            .show(ui, |ui| {
                // The bar's width as room on the right, so the bar,
                // hovered and wide too, never draws over a card's edge
                // (obf-1120).
                let bar = ui.spacing().scroll.bar_width;
                ui.set_max_width((ui.available_width() - bar).max(0.0));
                ui.spacing_mut().item_spacing.y = 16.0;
                ui.add_space(4.0);
                ui.horizontal(|ui| {
                    crate::design::dialog_title(ui, heading);
                    // As in the bar of the phone's editor.
                    if let Some(id) = self.routine.as_ref().filter(|_| self.history) {
                        let room = crate::pictograms::beside(ui, t.history_title(), 28.0);
                        ui.add_space((ui.available_width() - room).max(0.0));
                        if icon_button(ui, icons::HISTORY, t.history_title(), text).clicked() {
                            intent = Some(Intent::History(id.clone()));
                        }
                    }
                });
                // One card, its fields in headed groups (obf-1118).
                embossed(ui, tones, false, None, |ui| {
                    ui.vertical(|ui| {
                        if self.named {
                            let label = ui.label(RichText::new(t.kind_name()).strong());
                            let field = ui
                                .add(
                                    crate::theme::field(ui, &mut self.text)
                                        .id(Id::unique("routine text"))
                                        .text_color(text)
                                        .desired_width(f32::INFINITY),
                                )
                                .labelled_by(label.id);
                            crate::text_menu::show(ui, t, &field, &self.text);
                            self.take_first_focus(ui, &field);
                            if self.name_missing {
                                let error = ui.visuals().error_fg_color;
                                ui.label(RichText::new(t.kind_name_missing()).color(error));
                                if field.changed() {
                                    self.name_missing = false;
                                }
                            }
                            return;
                        }
                        if !self.from_note {
                            let field = ui.add(
                                TextEdit::multiline(&mut self.text)
                                    .id(Id::unique("routine text"))
                                    .hint_text(t.routine_what_hint())
                                    .text_color(text)
                                    .desired_rows(1)
                                    .desired_width(f32::INFINITY)
                                    .frame(egui::Frame::NONE),
                            );
                            crate::text_menu::show(ui, t, &field, &self.text);
                            self.take_first_focus(ui, &field);
                            return;
                        }
                        ui.label(RichText::new(t.from_note()).strong());
                        if let Some(captured) = &self.capture {
                            let shown = if captured.is_empty() {
                                t.note_being_captured()
                            } else {
                                captured.as_str()
                            };
                            ui.horizontal(|ui| {
                                icons::show(ui, icons::NOTE, 18.0, text);
                                ui.label(RichText::new(shown).color(text));
                            });
                            return;
                        }
                        match &self.note {
                            None => drop(ui.label(RichText::new(t.note_deleted()).color(weak))),
                            Some(note) if note.is_trashed() => {
                                ui.label(RichText::new(routine_name(t, Some(note))).color(text));
                                ui.label(RichText::new(t.note_in_trash()).color(weak));
                            }
                            Some(note) => {
                                let link = ui.horizontal(|ui| {
                                    icons::show(ui, icons::NOTE, 18.0, text);
                                    ui.add(
                                        egui::Label::new(
                                            RichText::new(routine_name(t, Some(note))).color(text),
                                        )
                                        .sense(egui::Sense::click()),
                                    )
                                });
                                if link
                                    .inner
                                    .on_hover_cursor(egui::CursorIcon::PointingHand)
                                    .clicked()
                                {
                                    intent = Some(Intent::OpenNote(note.id.clone()));
                                }
                            }
                        }
                    });
                    if let Some(draft) = &mut self.session
                        && let Some(asked) = draft.show(ui, t)
                    {
                        intent = Some(Intent::Session(asked));
                    }
                    // Making a Note a Session sets it up alone (#191).
                    if !self.makes {
                        changed |= self.schedule_panels(ui, t, (once, shown_now, now));
                    }
                });
                ui.horizontal(|ui| {
                    if design::row_button(ui, icons::CLOSE, t.cancel()).clicked() {
                        intent = Some(Intent::Close);
                    }
                    if self.routine.is_some()
                        && !self.locked
                        && theme::destructive(ui, true, icons::TRASH, t.delete()).clicked()
                    {
                        intent = Some(Intent::Delete);
                    }
                    if theme::main_action(ui, self.can_save(), icons::SAVE_FILE, t.save()) {
                        intent = Some(Intent::Save);
                    }
                });
            });
        if changed {
            self.update();
        }
        // Asked as it opens only: with no field to take it, a field
        // shown later does not pull the keyboard in.
        if !ui.is_sizing_pass() {
            self.focus_first = false;
        }
        if std::mem::take(&mut self.custom_asked) {
            intent = Some(Intent::CustomHeadsUp);
        }
        if let Some(sound) = self.listen_asked.take() {
            intent = Some(Intent::Listen(sound));
        }
        if std::mem::take(&mut self.own.listen) {
            intent = Some(Intent::ListenOwn);
        }
        if let Some(asked) = self.own.asked.take() {
            intent = Some(Intent::OwnSound(asked));
        }
        if let Some(asked) = self.pause_asked.take() {
            intent = Some(asked);
        }
        intent
    }

    /// The panel before the Heads-ups of a saved repeating Routine
    /// (obf-1378): while it is paused its line, "Back on 11 Jan" or
    /// "Paused", with Unpause, and Pause… to pause it or change the day it
    /// comes back. Offered as it opened, not as its schedule is being
    /// changed, and also to a Member who may not change it: the pause is
    /// the person's own. What was clicked.
    fn pause_row(&self, ui: &mut Ui, t: &L10n) -> Option<Intent> {
        let id = self.routine.as_ref().filter(|_| self.history)?;
        let text = ui.visuals().text_color();
        let mut asked = None;
        design::group_gap(ui);
        crate::pictograms::wrapped(ui, |ui| {
            if let Some(pause) = &self.pause {
                let line = pause_line(t, pause.back_on, self.today);
                ui.label(RichText::new(line).strong().color(text));
                if crate::alt_keys::button(
                    ui,
                    icons::PLAY_CIRCLE_OUTLINE,
                    t.routine_unpause(),
                    text,
                )
                .clicked()
                {
                    asked = Some(Intent::Unpause(id.clone()));
                }
            }
            let pause = crate::alt_keys::button(ui, icons::PAUSE, t.routine_pause(), text);
            spotlight::anchor(ui, "routine-pause", pause.rect);
            if pause.clicked() {
                asked = Some(Intent::Pause(id.clone()));
            }
        });
        asked
    }

    /// The schedule's panels: the repeat with its start and end, the
    /// times of day, the next Occurrences, the Heads-ups, the Ring, Re-nag
    /// and Escalation, all but the Heads-ups and Listen not editable while
    /// [`RoutineEditor::locked`]; whether the schedule changed.
    fn schedule_panels(
        &mut self,
        ui: &mut Ui,
        t: &L10n,
        (once, shown_now, now): (bool, NaiveDateTime, &SentenceNow),
    ) -> bool {
        let text = ui.visuals().text_color();
        let open = !self.locked;
        let mut changed = false;
        ui.add_enabled_ui(open, |ui| {
            design::group_gap(ui);
            let schedule = ui.vertical(|ui| {
                changed |= self.sentence_line(ui, t, now);
                changed |= self.quick_line(ui, t, now);
                let mut advanced = self.advanced;
                let modes = [
                    (false, t.schedule_simple().to_string()),
                    (true, t.schedule_advanced().to_string()),
                ];
                if chip_row(ui, &mut advanced, modes) && advanced != self.advanced {
                    self.switch_mode(advanced);
                    changed = true;
                }
                if self.advanced {
                    changed |= self.advanced_editor(ui, t);
                } else {
                    changed |= self.simple_editor(ui, t);
                }
                changed |= self.start_editor(ui, t, once);
                if !self.advanced && self.kind != RepeatKind::Once {
                    changed |= self.end_editor(ui, t);
                }
            });
            spotlight::anchor(ui, "routine-schedule", schedule.response.rect);
            design::group_gap(ui);
            ui.vertical(|ui| {
                changed |= self.times_editor(ui, t, once, shown_now);
            });
        });
        design::group_gap(ui);
        let next = ui.vertical(|ui| {
            ui.label(RichText::new(t.next_occurrences()).strong());
            if self.schedule.is_some() && self.next.is_empty() {
                ui.label(RichText::new(t.never_due()).color(text));
            }
            for o in &self.shown_next {
                let line = format!("{}  {}", day_text(t, o.day), occurrence_time(t, o));
                ui.label(RichText::new(line).color(text));
            }
        });
        spotlight::anchor(ui, "routine-next", next.response.rect);
        if let Some(asked) = self.pause_row(ui, t) {
            self.pause_asked = Some(asked);
        }
        design::group_gap(ui);
        let heads_ups = ui.vertical(|ui| self.heads_ups_editor(ui, t));
        spotlight::anchor(ui, "routine-heads-ups", heads_ups.response.rect);
        design::group_gap(ui);
        let ring = ui.vertical(|ui| self.ring_editor(ui, t, open));
        spotlight::anchor(ui, "routine-ring", ring.response.rect);
        // The Ring's Re-nag and Escalation, in Advanced only (obf-1257).
        if self.person_advanced {
            ui.indent("ring parts", |ui| {
                ui.add_enabled_ui(open, |ui| {
                    ui.add_space(8.0);
                    let renag = ui.vertical(|ui| self.renag_editor(ui, t));
                    spotlight::anchor(ui, "routine-renag", renag.response.rect);
                    ui.add_space(8.0);
                    ui.vertical(|ui| self.escalation_editor(ui, t));
                });
            });
        }
        changed
    }

    /// The person's own Heads-ups (obf-1046): each set, the earliest
    /// warning first, a custom one too, with its ✕, and "Add heads-up"
    /// offering those not set yet, whole days only on an all-day
    /// schedule, and "Custom…" at the end (obf-1087).
    fn heads_ups_editor(&mut self, ui: &mut Ui, t: &L10n) {
        let text = ui.visuals().text_color();
        ui.label(RichText::new(t.heads_ups_heading()).strong());
        let mut removed = None;
        for minutes in self.kept_heads_ups().into_iter().rev() {
            // Its own id: every ✕ says the same.
            ui.push_id(("heads-up", minutes), |ui| {
                ui.horizontal(|ui| {
                    ui.label(RichText::new(heads_up_before(t, minutes)).color(text));
                    if icon_button(ui, icons::CLOSE, t.remove_heads_up(), text).clicked() {
                        removed = Some(minutes);
                    }
                });
            });
        }
        if let Some(gone) = removed {
            self.heads_ups.retain(|m| *m != gone);
        }
        let offered = self.heads_up_choices();
        let add = crate::alt_keys::button(ui, icons::ADD, t.add_heads_up(), text);
        let mut picked = None;
        egui::Popup::menu(&add).show(|ui| {
            let text = ui.visuals().text_color();
            for minutes in offered {
                if crate::alt_keys::button(ui, icons::REMINDER, heads_up_before(t, minutes), text)
                    .clicked()
                {
                    picked = Some(minutes);
                    ui.close();
                }
            }
            // Also with every one above set.
            if crate::alt_keys::button(ui, icons::EDIT_CALENDAR, t.heads_up_custom(), text)
                .clicked()
            {
                self.custom_asked = true;
                ui.close();
            }
        });
        if let Some(minutes) = picked {
            self.add_heads_up(minutes);
        }
    }

    /// The line at the top of the schedule (#227): the schedule as a
    /// sentence, typed to fill the chips and times, with the next words
    /// as suggestions under it and the words not understood marked; on
    /// an Advanced schedule a summary, read-only. Whether it changed the
    /// schedule.
    fn sentence_line(&mut self, ui: &mut Ui, t: &L10n, now: &SentenceNow) -> bool {
        let text = ui.visuals().text_color();
        let weak = ui.visuals().weak_text_color();
        let error = ui.visuals().error_fg_color;
        let id = Id::unique("schedule sentence");
        // A click takes the keyboard from the line as it begins; one on a
        // suggestion ends a frame later.
        let clicking = ui.input(|i| i.pointer.any_down() || i.pointer.any_released());
        let typing = ui.memory(|m| m.has_focus(id)) || (self.sentence_typing && clicking);
        self.sentence_typing = typing;
        self.show_sentence(t, typing);
        let simple = !self.advanced;
        let label = ui.label(RichText::new(t.schedule_sentence_label()).strong());
        let unknown = self.sentence_unknown.clone();
        let mut layouter = |ui: &Ui, typed: &dyn egui::TextBuffer, wrap: f32| {
            let typed = typed.as_str();
            let plain = egui::TextFormat {
                font_id: egui::FontId::proportional(14.0),
                color: text,
                ..Default::default()
            };
            let wrong = egui::TextFormat {
                color: error,
                underline: egui::Stroke::new(1.0, error),
                ..plain.clone()
            };
            let mut job = egui::text::LayoutJob::default();
            let mut at = 0;
            for range in unknown.iter().filter(|r| r.end <= typed.len()) {
                if range.start > at {
                    job.append(
                        typed.get(at..range.start).unwrap_or_default(),
                        0.0,
                        plain.clone(),
                    );
                }
                job.append(
                    typed.get(range.clone()).unwrap_or_default(),
                    0.0,
                    wrong.clone(),
                );
                at = range.end;
            }
            job.append(typed.get(at..).unwrap_or_default(), 0.0, plain);
            job.wrap.max_width = wrap;
            ui.fonts_mut(|f| f.layout_job(job))
        };
        let mut typed = self.sentence.clone();
        let field = ui
            .add(
                TextEdit::multiline(&mut typed)
                    .id(id)
                    .hint_text(t.schedule_sentence_hint())
                    .interactive(simple)
                    .return_key(None)
                    .desired_rows(1)
                    .desired_width(f32::INFINITY)
                    .layouter(&mut layouter),
            )
            .labelled_by(label.id);
        crate::text_menu::show(ui, t, &field, &typed);
        if simple {
            self.take_first_focus(ui, &field);
        }
        let mut changed = false;
        if simple && field.changed() {
            self.type_sentence(t, &typed, now);
            changed = true;
        }
        if !simple {
            ui.label(
                RichText::new(t.schedule_sentence_advanced())
                    .small()
                    .color(weak),
            );
            return changed;
        }
        if !self.sentence_unknown.is_empty() {
            ui.label(
                RichText::new(t.schedule_sentence_unknown())
                    .small()
                    .color(error),
            );
        }
        self.sentence_typing |= field.has_focus();
        if self.sentence_typing {
            let (cursor, end) = crate::format_bar::selection(ui, id, &self.sentence);
            let suggestions = if cursor == end {
                schedule_sentence::suggest(&self.sentence, cursor, t.locale())
            } else {
                Vec::new()
            };
            let mut picked = None;
            if !suggestions.is_empty() {
                // Suggestions that fill in the line, not a choice of
                // their own.
                crate::pictograms::wrapped(ui, |ui| {
                    for suggestion in &suggestions {
                        if ui
                            .small_button(RichText::new(&suggestion.text).color(text))
                            .clicked()
                        {
                            picked = Some(suggestion.clone());
                        }
                    }
                });
            }
            if let Some(suggestion) = picked {
                let mut typed = self.sentence.clone();
                let space = if typed
                    .get(suggestion.range.end..)
                    .unwrap_or_default()
                    .starts_with(' ')
                {
                    ""
                } else {
                    " "
                };
                typed.replace_range(
                    suggestion.range.clone(),
                    &format!("{}{space}", suggestion.text),
                );
                let at = suggestion
                    .range
                    .start
                    .saturating_add(suggestion.text.len())
                    .saturating_add(1);
                self.type_sentence(t, &typed, now);
                crate::format_bar::select(ui, id, &self.sentence, (at, at));
                changed = true;
            }
        }
        changed
    }

    /// A new Reminder's chips under the When line (#271), each with its
    /// time: shortcuts that set the schedule, then Save, not a choice, so
    /// none shows as picked. Whether one changed the schedule.
    fn quick_line(&mut self, ui: &mut Ui, t: &L10n, now: &SentenceNow) -> bool {
        if !self.offers_quick() {
            return false;
        }
        let text = ui.visuals().text_color();
        let fresh = schedule_sentence::quick_reminders(now);
        if self.quick_shown.is_empty() {
            self.quick_shown.clone_from(&fresh);
        }
        let mut picked = None;
        crate::pictograms::wrapped(ui, |ui| {
            for quick in &self.quick_shown {
                // Its own id, so a key meant for Tonight never lands on
                // Tomorrow once Tonight is gone.
                let button = ui.push_id(quick.chip, |ui| {
                    crate::alt_keys::button(ui, icons::ADD_ALARM, quick_label(t, quick), text)
                });
                if button.inner.clicked() {
                    picked = Some(quick.chip);
                }
            }
        });
        if self.quick_shown != fresh {
            self.quick_shown = fresh;
            ui.ctx().request_repaint();
        }
        let Some(chip) = picked else {
            return false;
        };
        self.take_quick(chip, now);
        true
    }

    fn switch_mode(&mut self, advanced: bool) {
        if advanced {
            self.rule = self.simple_rule().map(|r| r.format()).unwrap_or_default();
        } else {
            let text = self.rule.trim();
            let simple = if text.is_empty() {
                Some(SimpleRepeat::once())
            } else {
                Recurrence::parse(text)
                    .ok()
                    .and_then(|rule| SimpleRepeat::of(Some(&rule)))
            };
            if let Some(simple) = simple {
                self.take_simple(&simple);
            }
        }
        self.advanced = advanced;
    }

    fn simple_editor(&mut self, ui: &mut Ui, t: &L10n) -> bool {
        let text = ui.visuals().text_color();
        let mut kind = self.kind;
        let kinds = [
            (RepeatKind::Once, t.repeat_once()),
            (RepeatKind::Every, t.repeat_every()),
            (RepeatKind::Weekdays, t.repeat_weekdays()),
            (RepeatKind::MonthDay, t.repeat_month_day()),
            (RepeatKind::MonthWeekday, t.repeat_month_weekday()),
        ];
        chip_row(
            ui,
            &mut kind,
            kinds.map(|(k, label)| (k, label.to_string())),
        );
        let mut changed = kind != self.kind;
        if changed {
            self.kind = kind;
            match kind {
                RepeatKind::Weekdays if self.weekdays.is_empty() => {
                    self.weekdays.insert(self.start.weekday());
                }
                RepeatKind::MonthDay => {
                    self.month_day.get_or_insert(i64::from(self.start.day));
                }
                RepeatKind::MonthWeekday => {
                    self.ordinal.get_or_insert(Self::ordinal_of(self.start));
                    self.nth_weekday.get_or_insert(self.start.weekday());
                }
                _ => {}
            }
        }
        if self.kind == RepeatKind::Every {
            ui.label(RichText::new(t.every_label()).color(text));
            changed |= stepper(ui, t, &mut self.every, (1, None), None);
            let unit_text = |unit: RepeatUnit| match unit {
                RepeatUnit::Days => t.unit_days(self.every),
                RepeatUnit::Weeks => t.unit_weeks(self.every),
                RepeatUnit::Months => t.unit_months(self.every),
                RepeatUnit::Years => t.unit_years(self.every),
            };
            let mut unit = self.unit;
            let units = [
                RepeatUnit::Days,
                RepeatUnit::Weeks,
                RepeatUnit::Months,
                RepeatUnit::Years,
            ];
            chip_row(ui, &mut unit, units.map(|u| (u, unit_text(u))));
            if unit != self.unit {
                self.unit = unit;
                changed = true;
            }
        }
        if self.kind == RepeatKind::Weekdays {
            crate::pictograms::wrapped(ui, |ui| {
                for day in 1..=7 {
                    let on = self.weekdays.contains(&day);
                    if design::chip(ui, on, weekday_text(t, day)).clicked() {
                        if on {
                            self.weekdays.remove(&day);
                        } else {
                            self.weekdays.insert(day);
                        }
                        changed = true;
                    }
                }
            });
        }
        if matches!(self.kind, RepeatKind::MonthDay | RepeatKind::MonthWeekday) {
            changed |= self.month_editor(ui, t);
        }
        changed
    }

    /// The controls of the month kinds: every N months, and the day or
    /// the Nth weekday.
    fn month_editor(&mut self, ui: &mut Ui, t: &L10n) -> bool {
        let text = ui.visuals().text_color();
        let weak = ui.visuals().weak_text_color();
        ui.label(RichText::new(t.every_label()).color(text));
        let unit = t.unit_months(self.months);
        let mut changed = stepper(ui, t, &mut self.months, (1, None), Some(&unit));
        if self.kind == RepeatKind::MonthDay {
            let mut day = self.month_day.unwrap_or(i64::from(self.start.day));
            ui.label(RichText::new(t.day_of_month_label()).color(text));
            if day > 28 {
                ui.label(RichText::new(t.month_day_skipped()).small().color(weak));
            }
            if stepper(ui, t, &mut day, (1, Some(31)), None) {
                self.month_day = Some(day);
                changed = true;
            }
            return changed;
        }
        let mut ordinal = self.ordinal.unwrap_or(Self::ordinal_of(self.start));
        ui.label(RichText::new(t.which_in_month_label()).color(text));
        let ordinals = [1, 2, 3, 4, -1].map(|n| (n, t.nth_option(&n.to_string())));
        if chip_row(ui, &mut ordinal, ordinals) {
            self.ordinal = Some(ordinal);
            changed = true;
        }
        let mut weekday = self.nth_weekday.unwrap_or(self.start.weekday());
        ui.label(RichText::new(t.weekday_label()).color(text));
        let weekdays = (1..=7).map(|day| (day, weekday_long(t, day).to_string()));
        if chip_row(ui, &mut weekday, weekdays) {
            self.nth_weekday = Some(weekday);
            changed = true;
        }
        changed
    }

    /// How a repeat ends: never, on a day, or after a number of times.
    fn end_editor(&mut self, ui: &mut Ui, t: &L10n) -> bool {
        let text = ui.visuals().text_color();
        let weak = ui.visuals().weak_text_color();
        ui.label(RichText::new(t.ends_label()).color(text));
        let mut end = self.end;
        let ends = [
            (RepeatEnd::Never, t.end_never()),
            (RepeatEnd::Until, t.end_on_day()),
            (RepeatEnd::Count, t.end_after_count()),
        ];
        chip_row(ui, &mut end, ends.map(|(e, label)| (e, label.to_string())));
        let mut changed = end != self.end;
        if changed {
            self.end = end;
            // The day offered first is kept from here on.
            if end == RepeatEnd::Until && self.until.is_none() {
                let day = self.until_day();
                self.until = Some(day);
                self.until_text = day.to_string();
            }
        }
        match self.end {
            RepeatEnd::Never => {}
            RepeatEnd::Until => {
                ui.label(RichText::new(t.end_last_day()).color(text));
                let mut day = self.until_day();
                let stepped = ui
                    .horizontal_wrapped(|ui| {
                        day_stepper(ui, t, &mut day, &mut self.until_text, "until day")
                    })
                    .inner;
                if stepped {
                    self.until = Some(day);
                    changed = true;
                }
                if Day::parse(self.until_text.trim()) != Some(day) {
                    ui.label(RichText::new(t.date_invalid()).color(ui.visuals().error_fg_color));
                }
            }
            RepeatEnd::Count => {
                ui.label(RichText::new(t.end_count_label()).color(text));
                ui.label(RichText::new(t.end_count_explain()).small().color(weak));
                let unit = t.unit_times(self.count);
                changed |= stepper(ui, t, &mut self.count, (1, Some(MAX_COUNT)), Some(&unit));
            }
        }
        changed
    }

    fn advanced_editor(&mut self, ui: &mut Ui, t: &L10n) -> bool {
        let text = ui.visuals().text_color();
        let weak = ui.visuals().weak_text_color();
        ui.label(RichText::new(t.rrule_label()).color(text));
        let field = ui.add(
            crate::theme::field(ui, &mut self.rule)
                .id(Id::unique("rrule"))
                .hint_text(t.rrule_label())
                .text_color(text)
                .desired_width(f32::INFINITY),
        );
        crate::text_menu::show(ui, t, &field, &self.rule);
        ui.label(RichText::new(t.rrule_helper()).small().color(weak));
        if let Some(detail) = &self.rule_error {
            ui.label(RichText::new(t.rrule_invalid(detail)).color(ui.visuals().error_fg_color));
        }
        field.changed()
    }

    fn start_editor(&mut self, ui: &mut Ui, t: &L10n, once: bool) -> bool {
        let text = ui.visuals().text_color();
        let changed = ui
            .horizontal_wrapped(|ui| {
                ui.label(RichText::new(if once { t.on_day() } else { t.starts_on() }).color(text));
                day_stepper(ui, t, &mut self.start, &mut self.start_text, "start day")
            })
            .inner;
        if Day::parse(self.start_text.trim()) != Some(self.start) {
            ui.label(RichText::new(t.date_invalid()).color(ui.visuals().error_fg_color));
        }
        changed
    }

    fn times_editor(
        &mut self,
        ui: &mut Ui,
        t: &L10n,
        once: bool,
        shown_now: NaiveDateTime,
    ) -> bool {
        let mut changed = false;
        let text = ui.visuals().text_color();
        ui.label(RichText::new(t.times_heading()).strong());
        crate::pictograms::wrapped(ui, |ui| {
            if self.times.is_empty() {
                design::chip(ui, false, t.all_day());
            }
            let mut removed = None;
            for time in &self.times {
                ui.label(RichText::new(clock_text(*time)).strong());
                let label = t.remove_time(&clock_text(*time));
                if icon_button(ui, icons::CLOSE, &label, text).clicked() {
                    removed = Some(*time);
                }
            }
            if let Some(gone) = removed {
                self.times.retain(|kept| *kept != gone);
                changed = true;
            }
        });
        if !once || self.times.is_empty() {
            if std::mem::take(&mut self.time_now) {
                // "Add" takes the current time as is, or it is typed over.
                self.time_text = shown_now.format("%H:%M").to_string();
            }
            ui.horizontal(|ui| {
                let field = ui.add(
                    crate::theme::field(ui, &mut self.time_text)
                        .id(Id::unique("new time"))
                        .hint_text(t.time_hint())
                        .text_color(text)
                        .desired_width(70.0),
                );
                crate::text_menu::show(ui, t, &field, &self.time_text);
                let typed = ClockTime::parse(self.time_text.trim());
                let entered = field.lost_focus() && ui.input(|i| i.key_pressed(egui::Key::Enter));
                let add = crate::alt_keys::add_enabled(
                    ui,
                    typed.is_some(),
                    egui::Button::new(RichText::new(t.add_time()).color(text)),
                    icons::ADD,
                    t.add_time(),
                    text,
                );
                if let Some(time) = typed
                    && (add.clicked() || entered)
                {
                    if !self.times.contains(&time) {
                        self.times.push(time);
                        self.times.sort();
                    }
                    self.time_now = true;
                    changed = true;
                }
            });
            if !self.time_text.trim().is_empty()
                && ClockTime::parse(self.time_text.trim()).is_none()
            {
                ui.label(RichText::new(t.time_invalid()).color(ui.visuals().error_fg_color));
            }
        }
        changed
    }

    /// The Ring (obf-1256): the sound as a choice of this Device's, the
    /// shipped ones and a sound of one's own where there is one
    /// (obf-1258), editable when `open`, with "Pick a file…" and "Record"
    /// to make one, and Listen, which plays the one chosen also when not;
    /// a Ring a newer version saved says so in place of the choice.
    fn ring_editor(&mut self, ui: &mut Ui, t: &L10n, open: bool) {
        let text = ui.visuals().text_color();
        let weak = ui.visuals().weak_text_color();
        ui.label(RichText::new(t.ring_heading()).strong());
        ui.label(RichText::new(t.ring_explain()).small().color(weak));
        ui.label(RichText::new(t.ring_sound()).color(text));
        if self.ring_newer {
            ui.label(RichText::new(t.newer_version_needed()).color(weak));
        } else {
            ui.add_enabled_ui(open, |ui| {
                let mut picked = if self.own.chosen && self.own.shown.is_some() {
                    Picked::Own
                } else {
                    Picked::Shipped(self.sound)
                };
                let options =
                    std::iter::once((Picked::Shipped(None), t.ring_device_sound().to_string()))
                        .chain(SHIPPED_SOUNDS.into_iter().map(|name| {
                            (Picked::Shipped(Some(name)), sound_name(t, name).to_string())
                        }))
                        .chain(
                            self.own
                                .shown
                                .as_ref()
                                .map(|own| (Picked::Own, own.label(t))),
                        );
                if chip_row(ui, &mut picked, options) {
                    match picked {
                        Picked::Own => self.own.chosen = true,
                        Picked::Shipped(sound) => {
                            self.own.chosen = false;
                            self.sound = sound;
                        }
                    }
                }
            });
            if open {
                self.own_row(ui, t);
            }
            if let Some(refused) = self.own.refused {
                let error = ui.visuals().error_fg_color;
                ui.label(RichText::new(refused.text(t)).color(error));
            }
            if self.own.chosen && self.own.shown.is_some() && self.own.shared == Some(true) {
                ui.label(RichText::new(t.desk_ring_own_shared()).small().color(weak));
            }
        }
        if crate::alt_keys::button(ui, icons::PLAY, t.ring_listen(), text).clicked() {
            if self.own.chosen && self.own.shown.is_some() {
                self.own.listen = true;
            } else {
                self.listen_asked = Some(self.sound);
            }
        }
    }

    /// "Own sound" with "Pick a file…" and "Record", or "Stop" with the
    /// time running up to 0:30 while it records (obf-1258).
    fn own_row(&mut self, ui: &mut Ui, t: &L10n) {
        let text = ui.visuals().text_color();
        let row = crate::pictograms::wrapped(ui, |ui| {
            ui.label(RichText::new(t.desk_ring_own_sound()).color(text));
            if let Some(elapsed) = self.own.recording {
                if crate::alt_keys::button(ui, icons::STOP, t.desk_ring_own_stop(), text).clicked()
                {
                    self.own.asked = Some(OwnAsk::Stop);
                }
                let ms = i64::try_from(elapsed.as_millis()).unwrap_or(i64::MAX);
                let limit = own_sound::length_text(oldbrainfix_core::routines::OWN_SOUND_MAX_MS);
                ui.label(
                    RichText::new(format!("{} / {limit}", own_sound::length_text(ms))).color(text),
                );
                return;
            }
            let idle = self.own.converting.is_none();
            if crate::alt_keys::add_enabled(
                ui,
                idle,
                egui::Button::new(RichText::new(t.desk_ring_own_pick()).color(text)),
                icons::AUDIO_FILE,
                t.desk_ring_own_pick(),
                text,
            )
            .clicked()
            {
                self.own.asked = Some(OwnAsk::Pick);
            }
            if crate::alt_keys::add_enabled(
                ui,
                idle,
                egui::Button::new(RichText::new(t.desk_ring_own_record()).color(text)),
                icons::MIC,
                t.desk_ring_own_record(),
                text,
            )
            .clicked()
            {
                self.own.asked = Some(OwnAsk::Record);
            }
        });
        spotlight::anchor(ui, "routine-own-sound", row.response.rect);
    }

    fn renag_editor(&mut self, ui: &mut Ui, t: &L10n) {
        let text = ui.visuals().text_color();
        let weak = ui.visuals().weak_text_color();
        let own = self.renag;
        let device = self.device_renag;
        ui.label(RichText::new(t.renag_heading()).strong());
        ui.label(RichText::new(t.renag_summary(own.unwrap_or(device))).color(text));
        ui.label(RichText::new(t.renag_explain()).small().color(weak));
        // A Ring a newer version saved takes no change; its sound says so.
        if self.ring_newer {
            return;
        }
        // A value set elsewhere stays pickable.
        let mut choices: BTreeSet<i64> = RENAG_CHOICES.into_iter().collect();
        choices.extend(own);
        let label = |m: Option<i64>| match m {
            None => t.renag_device_default(device),
            Some(m) => t.renag_minutes(m),
        };
        ui.label(RichText::new(t.renag_this()).color(text));
        let mut picked = own;
        let options = std::iter::once(None)
            .chain(choices.into_iter().map(Some))
            .map(|m| (m, label(m)));
        chip_row(ui, &mut picked, options);
        self.renag = picked;
    }

    fn escalation_editor(&mut self, ui: &mut Ui, t: &L10n) {
        let text = ui.visuals().text_color();
        let weak = ui.visuals().weak_text_color();
        ui.label(RichText::new(t.escalation_heading()).strong());
        let summary = match self.escalation {
            None => t.escalation_off().to_string(),
            Some(after) => t.escalation_summary(after),
        };
        ui.label(RichText::new(summary).color(text));
        ui.label(RichText::new(t.escalation_explain()).small().color(weak));
        if self.ring_newer {
            return;
        }
        let mut on = self.escalation.is_some();
        if theme::checkbox(
            ui,
            &mut on,
            RichText::new(t.escalation_switch()).color(text),
        )
        .changed()
        {
            self.escalation = on.then_some(DEFAULT_ESCALATION);
        }
        if let Some(after) = self.escalation {
            ui.label(RichText::new(t.escalation_after()).color(text));
            let mut choices: BTreeSet<i64> = ESCALATION_CHOICES.into_iter().collect();
            choices.insert(after);
            let mut picked = after;
            chip_row(
                ui,
                &mut picked,
                choices.into_iter().map(|n| (n, n.to_string())),
            );
            self.escalation = Some(picked);
        }
    }
}

/// What the Ring's chips pick: a shipped sound or this Device's own
/// ([`RoutineEditor::sound`]), or the sound of one's own (obf-1258).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Picked {
    Shipped(Option<&'static str>),
    Own,
}

/// What is asked of a sound of one's own (obf-1258).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum OwnAsk {
    /// "Pick a file…": the system's dialog for a sound file.
    Pick,
    /// "Record": the microphone, stopping by itself at
    /// [`own_sound::RECORD_LIMIT`].
    Record,
    /// "Stop": the recording ends and converts.
    Stop,
}

/// A sound of one's own the Ring offers (obf-1258): the one the Routine
/// rings with, or one picked or recorded now that Save stores.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct OwnShown {
    /// The hash of the one the Routine holds; `None` for one made now.
    pub hash: Option<String>,
    /// The `.m4a` made now; `None` for the one the Routine holds.
    pub bytes: Option<Arc<Vec<u8>>>,
    /// The name of the file picked; `None` for a recording.
    pub name: Option<String>,
    /// How long it lasts, when known.
    pub ms: Option<i64>,
    /// Which one made now it is, to tell two apart.
    serial: u32,
}

impl OwnShown {
    /// Its chip: its name or "Recording", and how long it lasts,
    /// `Pills.m4a · 0:04`; a long name cut.
    fn label(&self, t: &L10n) -> String {
        let name = match &self.name {
            Some(name) if name.chars().count() > 40 => {
                format!("{}…", name.chars().take(39).collect::<String>())
            }
            Some(name) => name.clone(),
            None => t.desk_ring_own_recording().to_string(),
        };
        match self.ms {
            Some(ms) => format!("{name} · {}", own_sound::length_text(ms)),
            None => name,
        }
    }
}

/// Why a sound of one's own was not taken, as said under the buttons.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum OwnRefusal {
    Sound(Refusal),
    /// No microphone to record with, or it is busy.
    NoMicrophone,
}

impl OwnRefusal {
    fn text(self, t: &L10n) -> String {
        match self {
            OwnRefusal::Sound(Refusal::TooLong { ms }) => {
                let ms = i64::try_from(ms).unwrap_or(i64::MAX);
                t.desk_ring_own_too_long(&own_sound::length_text(ms))
            }
            OwnRefusal::Sound(Refusal::NoSound) => t.desk_ring_own_no_sound().to_string(),
            OwnRefusal::NoMicrophone => t.desk_ring_own_no_microphone().to_string(),
        }
    }
}

/// Which sound of one's own Save writes, to tell whether it changed.
#[derive(Debug, Clone, PartialEq, Eq)]
enum OwnKey {
    /// The one the Routine holds, kept.
    Kept(String),
    /// One made now.
    Made(u32),
    /// One still being recorded or converted.
    Busy,
}

/// The Ring's sound of one's own as the editor holds it (obf-1258).
#[derive(Debug, Clone, Default)]
struct OwnRing {
    /// The one offered.
    shown: Option<OwnShown>,
    /// Whether it is the sound chosen.
    chosen: bool,
    /// Why the last one picked or recorded was not taken.
    refused: Option<OwnRefusal>,
    /// The conversion running.
    converting: Option<Converting>,
    /// How long the recording runs, while it does; the window tells.
    recording: Option<std::time::Duration>,
    /// What was asked, for [`RoutineEditor::show`] to hand on.
    asked: Option<OwnAsk>,
    /// Whether Listen was clicked for it.
    listen: bool,
    /// Whether the Routine lies in a Shared Area; `None` until the
    /// window tells.
    shared: Option<bool>,
    /// The serial of the last one made now.
    serial: u32,
    /// Wakes the window once a conversion is done.
    waker: Option<egui::Context>,
}

impl OwnRing {
    /// The sound of one's own `routine` rings with, chosen; none for one
    /// without.
    fn of(routine: &Routine) -> OwnRing {
        let shown = routine.own_sound.as_ref().map(|own| OwnShown {
            hash: Some(own.hash.clone()),
            bytes: None,
            name: own.name.clone(),
            ms: own.ms,
            serial: 0,
        });
        OwnRing {
            chosen: shown.is_some(),
            shown,
            ..OwnRing::default()
        }
    }

    /// Whether one is being recorded or converted.
    fn busy(&self) -> bool {
        self.converting.is_some() || self.recording.is_some()
    }

    fn key(&self) -> Option<OwnKey> {
        if self.busy() {
            return Some(OwnKey::Busy);
        }
        let own = self.shown.as_ref().filter(|_| self.chosen)?;
        Some(match &own.hash {
            Some(hash) if own.bytes.is_none() => OwnKey::Kept(hash.clone()),
            _ => OwnKey::Made(own.serial),
        })
    }

    /// The one made now and chosen, for Save to store.
    fn pending(&self) -> Option<OwnSoundChoice> {
        let own = self.shown.as_ref().filter(|_| self.chosen)?;
        Some(OwnSoundChoice {
            bytes: own.bytes.clone()?,
            name: own.name.clone(),
            ms: own.ms.unwrap_or_default(),
        })
    }

    /// Takes in what the conversion running came to, once done: the
    /// sound chosen, or why it was refused.
    fn take_converted(&mut self) {
        let Some(converting) = &self.converting else {
            return;
        };
        let Some(made) = converting.take() else {
            return;
        };
        let name = converting.name.clone();
        self.converting = None;
        self.took(name, made);
    }

    fn took(&mut self, name: Option<String>, made: Result<Made, Refusal>) {
        match made {
            Ok(made) => {
                self.serial = self.serial.saturating_add(1);
                self.shown = Some(OwnShown {
                    hash: None,
                    bytes: Some(Arc::new(made.bytes)),
                    name,
                    ms: Some(made.ms),
                    serial: self.serial,
                });
                self.chosen = true;
                self.refused = None;
            }
            Err(refusal) => self.refused = Some(OwnRefusal::Sound(refusal)),
        }
    }

    fn convert(
        &mut self,
        name: Option<String>,
        convert: impl FnOnce() -> Result<Made, Refusal> + Send + 'static,
    ) {
        self.refused = None;
        self.converting = Some(Converting::start(name, self.waker.clone(), convert));
    }
}

/// `stored`, a Routine's [`Routine::sound`], as the shipped name it is;
/// `None` for none or a name not known here.
fn shipped_name(stored: Option<&str>) -> Option<&'static str> {
    SHIPPED_SOUNDS
        .into_iter()
        .find(|name| Some(*name) == stored)
}

/// The words for the shipped sound `name` (obf-1256); a name not known
/// here as stored.
pub fn sound_name<'a>(t: &L10n, name: &'a str) -> &'a str {
    // A sound of one's own by what it is, never its hash (obf-1258).
    if name.starts_with(OWN_SOUND_PREFIX) {
        return t.desk_ring_own_sound();
    }
    match name {
        "chime" => t.ring_sound_chime(),
        "bell" => t.ring_sound_bell(),
        "marimba" => t.ring_sound_marimba(),
        "pulse" => t.ring_sound_pulse(),
        "rising" => t.ring_sound_rising(),
        "urgent" => t.ring_sound_urgent(),
        _ => name,
    }
}

/// A number from `min` to `max` with a minus and a plus button, each in
/// a frame ([`design::framed_icon_button`], obf-1112), and its `unit`
/// after it; whether it changed.
pub(crate) fn stepper(
    ui: &mut Ui,
    t: &L10n,
    value: &mut i64,
    (min, max): (i64, Option<i64>),
    unit: Option<&str>,
) -> bool {
    let text = ui.visuals().text_color();
    let mut changed = false;
    ui.horizontal(|ui| {
        if *value > min && design::framed_icon_button(ui, icons::REMOVE, t.fewer()).clicked() {
            *value = (*value).saturating_sub(1);
            changed = true;
        }
        ui.label(RichText::new(value.to_string()).strong());
        if max.is_none_or(|max| *value < max)
            && design::framed_icon_button(ui, icons::ADD, t.more()).clicked()
        {
            *value = (*value).saturating_add(1);
            changed = true;
        }
        if let Some(unit) = unit {
            ui.label(RichText::new(unit).color(text));
        }
    });
    changed
}

/// A day with the day before and after as buttons and a field to type it
/// in, `text` as typed, in a row; whether `day` changed.
fn day_stepper(ui: &mut Ui, t: &L10n, day: &mut Day, text: &mut String, id: &str) -> bool {
    let colour = ui.visuals().text_color();
    let mut changed = false;
    if icon_button(ui, icons::PREVIOUS, t.day_before(), colour).clicked() {
        *day = day.add_days(-1);
        changed = true;
    }
    ui.label(RichText::new(day_text(t, *day)).strong().color(colour));
    if icon_button(ui, icons::NEXT, t.day_after(), colour).clicked() {
        *day = day.add_days(1);
        changed = true;
    }
    if changed {
        *text = day.to_string();
    }
    let field = ui.add(
        crate::theme::field(ui, text)
            .id(Id::unique(id))
            .hint_text(t.date_hint())
            .text_color(colour)
            .desired_width(110.0),
    );
    crate::text_menu::show(ui, t, &field, text);
    if field.changed()
        && let Some(typed) = Day::parse(text.trim())
    {
        *day = typed;
        changed = true;
    }
    changed
}

#[cfg(test)]
mod tests;
