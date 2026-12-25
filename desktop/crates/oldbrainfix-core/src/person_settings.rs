//! The settings of the person rather than of this Device (#211), under
//! the keys and in the forms the Dart core's `person_settings.dart` uses:
//! kept in the log like an Override, so they are the same on all of the
//! user's own Devices and never reach another person. What another
//! person's Device wrote counts for nothing. The per-Device ones are
//! [`crate::DeviceSettings`].

use std::cmp::Ordering;
use std::collections::HashMap;
use std::sync::{Arc, OnceLock};

use chrono::{DateTime, Utc};
use parking_lot::Mutex;

use serde_json::{Value, json};

use crate::alarms::QuietDays;
use crate::entry::{Entry, dart_iso};
use crate::highlight::{Grammar, GrammarRefused, Grammars};
use crate::places::{Area, Places};
use crate::routines::skip_of;
use crate::schedule::{Day, WallClock};
use crate::search::lower_case;
use crate::store::{Store, utf16_cmp};
use crate::{Error, Result};

/// How the apps write a date in numbers (obf-1328): as the region of the
/// Device does (obf-1377), or in one of four fixed forms, as `DateStyle`
/// in person_settings.dart.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum DateStyle {
    /// As the region the Device reports writes it
    /// ([`date_style_of_region`]), else as the app's language.
    #[default]
    Region,
    /// 15.12.2026
    DayMonthYear,
    /// 15/12/2026 (obf-1377)
    DayMonthYearSlashed,
    /// 2026-12-15
    YearMonthDay,
    /// 12/15/2026
    MonthDayYear,
}

impl DateStyle {
    /// Every style, in the order offered.
    pub const ALL: [DateStyle; 5] = [
        DateStyle::Region,
        DateStyle::DayMonthYear,
        DateStyle::DayMonthYearSlashed,
        DateStyle::YearMonthDay,
        DateStyle::MonthDayYear,
    ];

    /// Its value in the log; [`DateStyle::Region`] is written as null.
    pub fn wire(self) -> &'static str {
        match self {
            DateStyle::Region => "",
            DateStyle::DayMonthYear => "dmy",
            DateStyle::DayMonthYearSlashed => "d/m/y",
            DateStyle::YearMonthDay => "ymd",
            DateStyle::MonthDayYear => "mdy",
        }
    }

    /// The style `value` names; anything else, none included, reads as
    /// [`DateStyle::Region`].
    pub fn of(value: Option<&str>) -> DateStyle {
        DateStyle::ALL
            .into_iter()
            .find(|style| *style != DateStyle::Region && Some(style.wire()) == value)
            .unwrap_or_default()
    }

    /// The chrono pattern of a fixed order; `None` for
    /// [`DateStyle::Region`].
    pub fn pattern(self) -> Option<&'static str> {
        match self {
            DateStyle::Region => None,
            DateStyle::DayMonthYear => Some("%d.%m.%Y"),
            DateStyle::DayMonthYearSlashed => Some("%d/%m/%Y"),
            DateStyle::YearMonthDay => Some("%Y-%m-%d"),
            DateStyle::MonthDayYear => Some("%m/%d/%Y"),
        }
    }
}

/// The regions writing a date month first, 12/15/2026 (obf-1377), as the
/// Dart core's `_monthFirstRegions`.
const MONTH_FIRST_REGIONS: &str = "AS GU MH MP PA PH PR UM US VI";

/// The regions writing a date year first, 2026-12-15 (obf-1377).
const YEAR_FIRST_REGIONS: &str = "AX BT CA CN GL HU IR JP KP KR LT MN NP SE TW ZA";

/// The regions writing a date day first with dots, 15.12.2026
/// (obf-1377).
const DOTTED_REGIONS: &str = "AL AM AT AZ BA BG BV BY CH CZ DE DK EE FI FO GE HR IL IS KZ LI LV \
     MD ME MK NO PL RO RS RU SI SJ SK TJ TM TR UA XK";

/// The regions writing a date day first with slashes, 15/12/2026
/// (obf-1377).
const SLASHED_REGIONS: &str = "AD AE AG AI AO AR AU BB BD BE BH BJ BL BM BN BO BR BS BW BZ CC CD \
     CG CI CK CM CO CR CU CV CX CY DJ DM DO EC EG EH ES FJ FK FM FR GA \
     GB GD GF GG GI GM GN GP GQ GR GS GT GW GY HK HN HT ID IE IM IN IO \
     IT JE JM JO KE KH KI KM KN KW KY LA LB LC LR LU LY MC MF MM MO MQ \
     MR MS MU MV MW MX MY MZ NC NF NG NI NR NU NZ OM PE PF PG PK PM PN \
     PS PT PW PY QA RE SA SB SC SD SG SH SL SM SS ST SV SX SY SZ TC TD \
     TF TG TH TK TL TN TO TT TV TZ UG UY UZ VA VC VE VG VN VU WF WS YE \
     YT ZM";

/// The fixed order `region`, an ISO country code in any case, writes a
/// date in numbers (obf-1377), as CLDR's short date pattern in the
/// Gregorian calendar has it for the region's likely language (CLDR's
/// likely subtags), else, without dates for that language, for its
/// English or Norwegian, or Haiti's French and Paraguay's Spanish:
/// [`DateStyle::MonthDayYear`] where that writes the month first with
/// slashes, [`DateStyle::YearMonthDay`] where it writes the year first,
/// [`DateStyle::DayMonthYear`] where it writes the day first with dots,
/// [`DateStyle::DayMonthYearSlashed`] where it writes the day first with
/// slashes (Britain, France, India; Arabic's marks of direction left
/// aside). `None` where it writes another form (15-12-2026 in the
/// Netherlands or Chile), where CLDR's locale of another official
/// language there writes another order (Afghanistan, Algeria, Burkina
/// Faso, Burundi, the Central African Republic, Eritrea, Ethiopia, Ghana,
/// Iraq, Lesotho, Madagascar, Mali, Malta, Morocco, Namibia, Niger,
/// Somalia, Sri Lanka, Zimbabwe; South Africa keeps the year first its
/// English and Afrikaans write, Singapore the day first of its English,
/// Malay and Tamil, the Isle of Man that of its English, not Manx's year
/// first, Hong Kong and Macao that of their Chinese in traditional
/// characters and their English or Portuguese, not Cantonese's year
/// first), in the codes ISO 3166 withdrew or only
/// reserved (`UK`, `ZR`), and when `region` is no two ASCII letters: the
/// app's language decides there. Never [`DateStyle::Region`]. As the
/// Dart core's `dateStyleOfRegion`.
pub fn date_style_of_region(region: Option<&str>) -> Option<DateStyle> {
    let region = region?;
    if region.len() != 2 || !region.chars().all(|c| c.is_ascii_alphabetic()) {
        return None;
    }
    let code = region.to_ascii_uppercase();
    let listed = |regions: &str| regions.split_ascii_whitespace().any(|r| r == code);
    if listed(MONTH_FIRST_REGIONS) {
        Some(DateStyle::MonthDayYear)
    } else if listed(YEAR_FIRST_REGIONS) {
        Some(DateStyle::YearMonthDay)
    } else if listed(DOTTED_REGIONS) {
        Some(DateStyle::DayMonthYear)
    } else if listed(SLASHED_REGIONS) {
        Some(DateStyle::DayMonthYearSlashed)
    } else {
        None
    }
}

/// The day weeks start on (obf-1376): as the region of the Device, or
/// one the person chose, as `FirstDay` in person_settings.dart.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum FirstDay {
    /// As the region the Device reports, else as the app's language.
    #[default]
    Region,
    Monday,
    Sunday,
    Saturday,
}

impl FirstDay {
    /// Every choice, in the order offered.
    pub const ALL: [FirstDay; 4] = [
        FirstDay::Region,
        FirstDay::Monday,
        FirstDay::Sunday,
        FirstDay::Saturday,
    ];

    /// Its value in the log; [`FirstDay::Region`] is written as null.
    pub fn wire(self) -> &'static str {
        match self {
            FirstDay::Region => "",
            FirstDay::Monday => "monday",
            FirstDay::Sunday => "sunday",
            FirstDay::Saturday => "saturday",
        }
    }

    /// The day it names, 1 for Monday to 7 for Sunday; `None` for
    /// [`FirstDay::Region`].
    pub fn weekday(self) -> Option<u32> {
        match self {
            FirstDay::Region => None,
            FirstDay::Monday => Some(1),
            FirstDay::Sunday => Some(7),
            FirstDay::Saturday => Some(6),
        }
    }

    /// The day `value` names; anything else, none included, reads as
    /// [`FirstDay::Region`].
    pub fn of(value: Option<&str>) -> FirstDay {
        FirstDay::ALL
            .into_iter()
            .find(|day| *day != FirstDay::Region && Some(day.wire()) == value)
            .unwrap_or_default()
    }
}

/// The regions whose weeks start on Sunday, as CLDR's week data has them
/// (obf-1376), as the Dart core's `_sundayRegions`.
const SUNDAY_REGIONS: &str = "AG AS BD BR BS BT BW BZ CA CN CO DM DO ET GT GU HK HN ID IL IN JM \
     JP KE KH KR LA MH MM MO MT MX MZ NI NP PA PE PH PK PR PT PY SA SG \
     SV TH TT TW UM US VE VI WS YE ZA ZW";

/// The regions whose weeks start on Saturday, as CLDR's week data has
/// them (obf-1376).
const SATURDAY_REGIONS: &str = "AE AF BH DJ DZ EG IQ IR JO KW LY OM QA SD SY";

/// The day weeks start on in `region`, an ISO country code in any case,
/// 1 for Monday to 7 for Sunday, as CLDR's week data has it (obf-1376):
/// Sunday or Saturday where it says so, Monday in every other region;
/// `None` when `region` is no two ASCII letters, so the app's language
/// decides. As the Dart core's `firstDayOfRegion`.
pub fn first_day_of_region(region: Option<&str>) -> Option<u32> {
    let region = region?;
    if region.len() != 2 || !region.chars().all(|c| c.is_ascii_alphabetic()) {
        return None;
    }
    let code = region.to_ascii_uppercase();
    let listed = |regions: &str| regions.split_ascii_whitespace().any(|r| r == code);
    Some(if listed(SUNDAY_REGIONS) {
        7
    } else if listed(SATURDAY_REGIONS) {
        6
    } else {
        1
    })
}

/// Where the person's own settings lie in the log.
pub mod keys {
    /// The entity holding them, outside every Area like an Override:
    /// sealed under the personal key, it goes to the user's own Devices
    /// only, and only what they wrote counts.
    pub const ENTITY: &str = "settings:person";
    /// "Move a Note to the Trash when its one-time Reminder is done":
    /// [`ON`] while it is on; absent, null or any other value for off.
    pub const TRASH_DONE_REMINDER: &str = "trashDoneReminder";
    pub const ON: &str = "on";
    /// Simple or Advanced (#197): [`SIMPLE`] or [`ADVANCED`] once
    /// chosen; absent, null or any other value reads as Advanced, so
    /// nothing is hidden from someone who never chose.
    pub const FEATURES: &str = "features";
    pub const SIMPLE: &str = "simple";
    pub const ADVANCED: &str = "advanced";
    /// How dates are written in numbers (obf-1328): a
    /// [`super::DateStyle`]'s [`super::DateStyle::wire`]; absent, null or
    /// any other value reads as [`super::DateStyle::Region`], null having
    /// been "As the language" before obf-1377.
    pub const DATE_STYLE: &str = "dateStyle";
    /// The first day of the week (obf-1376): a [`super::FirstDay`]'s
    /// [`super::FirstDay::wire`]; absent, null or any other value reads
    /// as [`super::FirstDay::Region`].
    pub const FIRST_DAY: &str = "firstDay";
    /// The person's own order of the Areas (#280): a JSON list of Area
    /// ids, first to last. Ids that are no Area here, repeats and
    /// anything not a string are skipped; absent, null or anything not a
    /// list reads as no order, so the Areas show by name.
    pub const AREA_ORDER: &str = "areaOrder";
    /// A quiet day (obf-1044): the field [`quiet_day`] of each Day made
    /// quiet, the Day as the wall clock of the Device that made it quiet
    /// showed it; [`ON`] while it lasts to midnight, the moment End was
    /// tapped once it ended, as an instant in UTC. Any other value reads
    /// as not quiet.
    pub const QUIET_DAY_PREFIX: &str = "quietDay@";

    /// The field of the quiet day `day`.
    pub fn quiet_day(day: crate::schedule::Day) -> String {
        format!("{QUIET_DAY_PREFIX}{day}")
    }

    /// A grammar the person added (obf-1037): the field [`grammar`] of
    /// its scope, holding the grammar's text, a Sublime syntax
    /// definition; null once removed. A text that does not read, is over
    /// [`super::MAX_GRAMMAR_BYTES`] or is of another scope counts for
    /// nothing.
    pub const GRAMMAR_PREFIX: &str = "grammar@";

    /// The field of the person's grammar of `scope`.
    pub fn grammar(scope: &str) -> String {
        format!("{GRAMMAR_PREFIX}{scope}")
    }
}

/// The largest grammar the person may add, in UTF-8 bytes (obf-1037).
pub const MAX_GRAMMAR_BYTES: usize = 256 * 1024;

/// The most grammars the person may add (obf-1037).
pub const MAX_ADDED_GRAMMARS: usize = 32;

/// The grammars read before, by their text, so a change of the log
/// elsewhere reads none again; none for one refused.
type ReadGrammars = HashMap<String, Option<Arc<Grammar>>>;

fn read_grammar(source: &str) -> Option<Arc<Grammar>> {
    static READ: OnceLock<Mutex<ReadGrammars>> = OnceLock::new();
    let mut read = READ.get_or_init(Mutex::default).lock();
    if read.len() > 2 * MAX_ADDED_GRAMMARS {
        read.clear();
    }
    read.entry(source.to_string())
        .or_insert_with(|| {
            if source.len() > MAX_GRAMMAR_BYTES {
                return None;
            }
            Grammar::parse(source).ok().map(Arc::new)
        })
        .clone()
}

/// The person's own settings in the log.
pub struct PersonSettings<'a> {
    store: &'a Store,
}

impl<'a> PersonSettings<'a> {
    pub fn new(store: &'a Store) -> PersonSettings<'a> {
        PersonSettings { store }
    }

    /// The person's quiet days (obf-1044), as the user's own Devices
    /// wrote them, the newest entry of each Day winning. A Day or a value
    /// no app writes is left out, so nothing is kept quiet by it.
    pub fn quiet_days(&self) -> Result<QuietDays> {
        let mut own = HashMap::new();
        let mut held: HashMap<String, Entry> = HashMap::new();
        for e in self.store.logged_history(keys::ENTITY)? {
            if !e.field.starts_with(keys::QUIET_DAY_PREFIX)
                || !self.store.written_by_own_in(&e.device, &mut own)?
            {
                continue;
            }
            let newer = held
                .get(&e.field)
                .is_none_or(|had| Store::latest_wins(&e, had) == Ordering::Greater);
            if newer {
                held.insert(e.field.clone(), e);
            }
        }
        let mut days = QuietDays::default();
        for (field, e) in held {
            let text = field
                .get(keys::QUIET_DAY_PREFIX.len()..)
                .unwrap_or_default();
            let (Some(day), Some(value)) = (Day::parse(text), e.value) else {
                continue;
            };
            if day.to_string() != text {
                continue;
            }
            if value == keys::ON {
                days.ends.insert(day, None);
            } else if !value.contains(' ')
                && let Some((at, _)) = skip_of(&value)
            {
                days.ends.insert(day, Some(at));
            }
        }
        Ok(days)
    }

    /// When the quiet stretch now lies in ends on `wall`: midnight, or
    /// End once tapped; `None` while today is not quiet (obf-1044).
    pub fn quiet_until(&self, wall: &WallClock) -> Result<Option<DateTime<Utc>>> {
        Ok(self
            .quiet_days()?
            .holding(self.store.now(), wall)
            .map(|s| s.until))
    }

    /// "Quiet today" (obf-1044): makes today, as `wall` shows it, a quiet
    /// day for all of the user's own Devices, until midnight on each.
    /// Nothing while it is quiet already.
    pub fn quiet_today(&self, wall: &WallClock) -> Result<()> {
        let now = self.store.now();
        if self.quiet_days()?.holding(now, wall).is_some() {
            return Ok(());
        }
        self.store
            .append(
                keys::ENTITY,
                &keys::quiet_day(Day::today(now, wall)),
                Some(keys::ON),
                None,
            )
            .map(drop)
    }

    /// End: today's quiet day ends now on all of the user's own Devices;
    /// what is still to come rings again. Nothing while today is not
    /// quiet.
    pub fn end_quiet_day(&self, wall: &WallClock) -> Result<()> {
        let now = self.store.now();
        if self.quiet_days()?.holding(now, wall).is_none() {
            return Ok(());
        }
        self.store
            .append(
                keys::ENTITY,
                &keys::quiet_day(Day::today(now, wall)),
                Some(&dart_iso(now)),
                None,
            )
            .map(drop)
    }

    /// The grammars code is coloured with for this person (obf-1037):
    /// the built-in ones and those the person added, as the user's own
    /// Devices wrote them, the newest entry of each scope winning. One
    /// that does not read, is over [`MAX_GRAMMAR_BYTES`] or is kept under
    /// another scope is left out, so the built-in one of its scope stays.
    /// Another person's grammars never count here: they never reach this
    /// Device, and what another person's Device wrote counts for nothing.
    pub fn grammars(&self) -> Result<Arc<Grammars>> {
        self.store
            .worked_out("person_settings:grammars", || self.read_grammars())
    }

    fn read_grammars(&self) -> Result<Grammars> {
        let mut own = HashMap::new();
        let mut held: HashMap<String, Entry> = HashMap::new();
        for e in self.store.logged_history(keys::ENTITY)? {
            if !e.field.starts_with(keys::GRAMMAR_PREFIX)
                || !self.store.written_by_own_in(&e.device, &mut own)?
            {
                continue;
            }
            let newer = held
                .get(&e.field)
                .is_none_or(|had| Store::latest_wins(&e, had) == Ordering::Greater);
            if newer {
                held.insert(e.field.clone(), e);
            }
        }
        let mut added: Vec<Arc<Grammar>> = held
            .into_iter()
            .filter_map(|(field, e)| {
                let grammar = read_grammar(e.value.as_deref()?)?;
                (grammar.scope == field.get(keys::GRAMMAR_PREFIX.len()..).unwrap_or_default())
                    .then_some(grammar)
            })
            .collect();
        added.sort_by(|a, b| utf16_cmp(&a.scope, &b.scope));
        Ok(Grammars::with_added(added))
    }

    /// "Add grammar…" (obf-1037): adds the grammar in the file `bytes`
    /// for all of the user's own Devices, in the place of the one of its
    /// scope, built in or added before; the same again writes nothing.
    /// Refused with what is wrong, adding nothing, when the file is over
    /// [`MAX_GRAMMAR_BYTES`], is no UTF-8 text, does not read as a
    /// grammar or goes beyond what the cores read, or when it would be
    /// one more than [`MAX_ADDED_GRAMMARS`].
    pub fn add_grammar(
        &self,
        bytes: &[u8],
    ) -> Result<std::result::Result<Arc<Grammar>, GrammarRefused>> {
        if bytes.len() > MAX_GRAMMAR_BYTES {
            return Ok(Err(GrammarRefused("over 256 KiB".into())));
        }
        let Ok(source) = std::str::from_utf8(bytes) else {
            return Ok(Err(GrammarRefused("not a UTF-8 text".into())));
        };
        let source = source.strip_prefix('\u{FEFF}').unwrap_or(source);
        let grammar = match Grammar::parse(source) {
            Ok(g) => Arc::new(g),
            Err(refused) => return Ok(Err(refused)),
        };
        let grammars = self.grammars()?;
        if grammars.added.iter().all(|g| g.scope != grammar.scope)
            && grammars.added.len() >= MAX_ADDED_GRAMMARS
        {
            return Ok(Err(GrammarRefused("more than 32 grammars".into())));
        }
        let field = keys::grammar(&grammar.scope);
        let held = self
            .store
            .own_current(keys::ENTITY, &field, &mut HashMap::new())?;
        if held.as_deref() != Some(source) {
            self.store
                .append(keys::ENTITY, &field, Some(source), None)?;
        }
        Ok(Ok(grammar))
    }

    /// Remove (obf-1037): the person's grammar of `scope` is gone from
    /// all of the user's own Devices, and the built-in one of its scope,
    /// if any, colours again. Nothing when there is none.
    pub fn remove_grammar(&self, scope: &str) -> Result<()> {
        let field = keys::grammar(scope);
        let held = self
            .store
            .own_current(keys::ENTITY, &field, &mut HashMap::new())?;
        if held.is_none() {
            return Ok(());
        }
        self.store
            .append(keys::ENTITY, &field, None, None)
            .map(drop)
    }

    /// Whether Done on a one-time Reminder that is the only Routine or
    /// Reminder of a plain Note moves the Note to the trash with it
    /// ([`crate::Routines::check_off`]). Off until switched on; a value
    /// no app writes reads as off, so nothing is trashed by it.
    pub fn trashes_done_reminder(&self) -> Result<bool> {
        let value =
            self.store
                .own_current(keys::ENTITY, keys::TRASH_DONE_REMINDER, &mut HashMap::new())?;
        Ok(value.as_deref() == Some(keys::ON))
    }

    /// Switches it on or off for all of the user's own Devices; the same
    /// again writes nothing.
    pub fn set_trashes_done_reminder(&self, on: bool) -> Result<()> {
        if self.trashes_done_reminder()? == on {
            return Ok(());
        }
        let value = on.then_some(keys::ON);
        self.store
            .append(keys::ENTITY, keys::TRASH_DONE_REMINDER, value, None)
            .map(drop)
    }

    /// Whether making Tallies, Sessions, Frogs and Topics, the format bar
    /// and Shared Area roles are offered (#197). Only [`keys::SIMPLE`]
    /// hides them; never chosen, or a value no app writes, reads as
    /// Advanced. What exists stays visible and usable either way.
    pub fn advanced(&self) -> Result<bool> {
        Ok(self.features()?.as_deref() != Some(keys::SIMPLE))
    }

    /// Chooses Simple or Advanced for all of the user's own Devices; the
    /// same value stored again writes nothing, while Advanced chosen
    /// where none was stored is written, so the choice is recorded.
    pub fn set_advanced(&self, on: bool) -> Result<()> {
        let value = if on { keys::ADVANCED } else { keys::SIMPLE };
        if self.features()?.as_deref() == Some(value) {
            return Ok(());
        }
        self.store
            .append(keys::ENTITY, keys::FEATURES, Some(value), None)
            .map(drop)
    }

    /// How dates are written in numbers on all of the user's own Devices
    /// (obf-1328); never chosen, "As the language" as before obf-1377, or
    /// a value no app writes, reads as [`DateStyle::Region`].
    pub fn date_style(&self) -> Result<DateStyle> {
        let value = self
            .store
            .own_current(keys::ENTITY, keys::DATE_STYLE, &mut HashMap::new())?;
        Ok(DateStyle::of(value.as_deref()))
    }

    /// Chooses it for all of the user's own Devices; the same again
    /// writes nothing.
    pub fn set_date_style(&self, style: DateStyle) -> Result<()> {
        if self.date_style()? == style {
            return Ok(());
        }
        let value = (style != DateStyle::Region).then(|| style.wire());
        self.store
            .append(keys::ENTITY, keys::DATE_STYLE, value, None)
            .map(drop)
    }

    /// The day weeks start on, on all of the user's own Devices
    /// (obf-1376); never chosen, or a value no app writes, reads as
    /// [`FirstDay::Region`].
    pub fn first_day(&self) -> Result<FirstDay> {
        let value = self
            .store
            .own_current(keys::ENTITY, keys::FIRST_DAY, &mut HashMap::new())?;
        Ok(FirstDay::of(value.as_deref()))
    }

    /// Chooses it for all of the user's own Devices; the same again
    /// writes nothing.
    pub fn set_first_day(&self, day: FirstDay) -> Result<()> {
        if self.first_day()? == day {
            return Ok(());
        }
        let value = (day != FirstDay::Region).then(|| day.wire());
        self.store
            .append(keys::ENTITY, keys::FIRST_DAY, value, None)
            .map(drop)
    }

    /// The day weeks start on, 1 for Monday to 7 for Sunday (obf-1376):
    /// the one the person chose, else the one of `region`, the ISO
    /// country code the Device reports ([`first_day_of_region`]); `None`
    /// when neither says, for the app's language to.
    pub fn week_start(&self, region: Option<&str>) -> Result<Option<u32>> {
        Ok(self
            .first_day()?
            .weekday()
            .or_else(|| first_day_of_region(region)))
    }

    fn features(&self) -> Result<Option<String>> {
        self.store
            .own_current(keys::ENTITY, keys::FEATURES, &mut HashMap::new())
    }

    /// Every Area in the person's own order (#280), as
    /// [`Self::areas_in_order_by`] lists them by stored name.
    pub fn areas_in_order(&self) -> Result<Vec<Area>> {
        self.areas_in_order_by(stored_name)
    }

    /// Every Area in the person's own order (#280), as the Areas list and
    /// the sidebar show them: those in the stored order first, as it has
    /// them, then the Areas missing from it (a new one, a Shared Area
    /// joined later) by the name `shown` gives each, the one the app
    /// shows, in lower case; equal names go by id. With no order stored,
    /// all of them by that name. As the Dart core's `areasInOrder`.
    pub fn areas_in_order_by(&self, shown: impl Fn(&Area) -> String) -> Result<Vec<Area>> {
        self.ordered(&shown)
    }

    /// Puts the Area `area_id` at `index` of [`Self::areas_in_order`], as
    /// [`Self::move_area_by`] by stored name.
    pub fn move_area(&self, area_id: &str, index: usize) -> Result<()> {
        self.move_area_by(area_id, index, stored_name)
    }

    /// Puts the Area `area_id` at `index` of [`Self::areas_in_order_by`]
    /// by `shown`, counted after it was taken out, for all of the user's
    /// own Devices. An index past the end puts it last. The whole order
    /// is stored, so a new Area goes to the end. Refused when `area_id` is
    /// no Area.
    pub fn move_area_by(
        &self,
        area_id: &str,
        index: usize,
        shown: impl Fn(&Area) -> String,
    ) -> Result<()> {
        let mut ids = self.shown_area_ids(&shown)?;
        let Some(at) = ids.iter().position(|id| id == area_id) else {
            return Err(Error::Invalid(format!("not an Area: {area_id}")));
        };
        let id = ids.remove(at);
        ids.insert(index.min(ids.len()), id);
        self.store_area_order(&ids, &shown)
    }

    /// Puts the Areas in the order of `area_ids`, as
    /// [`Self::set_area_order_by`] by stored name.
    pub fn set_area_order<S: AsRef<str>>(&self, area_ids: &[S]) -> Result<()> {
        self.set_area_order_by(area_ids, stored_name)
    }

    /// Puts the Areas in the order of `area_ids` for all of the user's
    /// own Devices; the Areas it leaves out follow in the order
    /// [`Self::areas_in_order_by`] by `shown` had them. Ids that are no
    /// Area are skipped.
    pub fn set_area_order_by<S: AsRef<str>>(
        &self,
        area_ids: &[S],
        shown: impl Fn(&Area) -> String,
    ) -> Result<()> {
        let had = self.shown_area_ids(&shown)?;
        let mut ids: Vec<String> = Vec::new();
        for id in area_ids.iter().map(AsRef::as_ref) {
            if had.iter().any(|s| s == id) && !ids.iter().any(|i| i == id) {
                ids.push(id.to_string());
            }
        }
        for id in had {
            if !ids.contains(&id) {
                ids.push(id);
            }
        }
        self.store_area_order(&ids, &shown)
    }

    /// Puts the Area `to` where `from` stands in the stored order, as a
    /// starter Area shared under a new id (#280). Nothing when `from` is
    /// not in it: `to` is then missing from it too, in the same place by
    /// name. As the Dart core's `putAreaInPlaceOf`.
    pub fn put_area_in_place_of(&self, from: &str, to: &str) -> Result<()> {
        let held = self.held_area_order()?;
        if !held.iter().any(|id| id == from) {
            return Ok(());
        }
        let areas: Vec<String> = Places::new(self.store)
            .areas()?
            .into_iter()
            .map(|a| a.id)
            .collect();
        let mut ids: Vec<String> = Vec::new();
        for id in held {
            let id = if id == from { to.to_string() } else { id };
            if !ids.contains(&id) {
                ids.push(id);
            }
        }
        ids.retain(|id| areas.contains(id));
        let value = json!(ids).to_string();
        self.store
            .append(keys::ENTITY, keys::AREA_ORDER, Some(&value), None)
            .map(drop)
    }

    fn ordered(&self, shown: &dyn Fn(&Area) -> String) -> Result<Vec<Area>> {
        let mut by_name: Vec<Option<Area>> = Places::new(self.store)
            .areas()?
            .into_iter()
            .map(Some)
            .collect();
        let mut ordered = Vec::new();
        for id in self.held_area_order()? {
            let slot = by_name
                .iter_mut()
                .find(|a| a.as_ref().is_some_and(|a| a.id == id));
            ordered.extend(slot.and_then(Option::take));
        }
        ordered.extend(by_shown_name(by_name.into_iter().flatten(), shown));
        Ok(ordered)
    }

    fn shown_area_ids(&self, shown: &dyn Fn(&Area) -> String) -> Result<Vec<String>> {
        Ok(self.ordered(shown)?.into_iter().map(|a| a.id).collect())
    }

    /// Stores `ids` as the order; the order already shown by `shown`
    /// writes nothing.
    fn store_area_order(&self, ids: &[String], shown: &dyn Fn(&Area) -> String) -> Result<()> {
        if self.shown_area_ids(shown)? == ids {
            return Ok(());
        }
        let value = json!(ids).to_string();
        self.store
            .append(keys::ENTITY, keys::AREA_ORDER, Some(&value), None)
            .map(drop)
    }

    /// The ids of the stored order, as written by the user's own Devices,
    /// the newest such entry winning; empty when there is none or it is
    /// not a list.
    fn held_area_order(&self) -> Result<Vec<String>> {
        let held = self
            .store
            .own_current(keys::ENTITY, keys::AREA_ORDER, &mut HashMap::new())?;
        let Some(Ok(Value::Array(list))) = held.map(|v| serde_json::from_str::<Value>(&v)) else {
            return Ok(Vec::new());
        };
        Ok(list
            .into_iter()
            .filter_map(|v| match v {
                Value::String(id) => Some(id),
                _ => None,
            })
            .collect())
    }
}

/// The stored name of `area`, for the calls that take no name shown.
fn stored_name(area: &Area) -> String {
    area.name.clone()
}

/// `areas` by the name `shown` gives each, in lower case as Dart's
/// `toLowerCase` has it and compared by UTF-16 code units, as the apps
/// listed the Areas before #280; equal names go by id, so the order is
/// the same every time and in both cores.
fn by_shown_name(
    areas: impl IntoIterator<Item = Area>,
    shown: &dyn Fn(&Area) -> String,
) -> Vec<Area> {
    let mut keyed: Vec<(Area, String)> = areas
        .into_iter()
        .map(|area| {
            let key = lower_case(&shown(&area));
            (area, key)
        })
        .collect();
    keyed.sort_by(|a, b| utf16_cmp(&a.1, &b.1).then_with(|| utf16_cmp(&a.0.id, &b.0.id)));
    keyed.into_iter().map(|(area, _)| area).collect()
}

#[cfg(test)]
mod tests;
