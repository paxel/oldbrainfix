//! Tallies on the desktop's screen (#103, ADR 0028), as the phone's
//! `tally_view.dart`, `tally_field_screen.dart` and
//! `tally_entry_screen.dart` draw them: the setup in the Note dialog, the
//! Tally on its Note's detailed card, and the field page and the entry
//! page, each in a dialog over the window as the Routine editor is, Save
//! at their top.
//!
//! The setup (#190) shows the Tally's bar length and whether it counts in
//! sets as badges (#264), then lists the fields, each its name and its
//! settings as badges, opening its field page for who may change the
//! Note, and "Add field". The detailed card shows "Add entry"; in a Shared
//! Area the choice of whose entries show, the user's own by default; one
//! chart per number field shown, a bar per the Tally's bar length, and
//! for a Check field a grid of its ticks over the last three weeks
//! (obf-1375); the
//! entries, newest first, the older folded under the latest five until a
//! click shows them, kept per Note on this Device, each clicked to edit
//! it and right-clicked for a menu; and a folded "Removed entries" with
//! Restore, closed until opened, remembered on this Device.

use std::collections::{BTreeMap, BTreeSet, HashSet};

use chrono::{DateTime, Duration, Utc};
use egui::{Id, RichText, Role, Sense, Ui, WidgetInfo};
use oldbrainfix_core::tally_units::{self, KnownUnit};
use oldbrainfix_core::{
    Day, Error, Occurrence, PersonFilter, Profile, Sessions, Store, Tallies, Tally, TallyBucket,
    TallyCheckCounts, TallyEntry, TallyField, TallyLastCheck, TallyPeriod, TallyRule, UnitKind,
    UnitSystem, WallClock,
};

use crate::app::{chip_row, embossed, icon_button, when};
use crate::capture_choices::TallyFieldChoice;
use crate::design;
use crate::icons;
use crate::l10n::L10n;
use crate::leave_saves::Leaving;
use crate::pictograms::Symbol;
use crate::profile_view;
use crate::schedule_text::{day_text, month_short, short_day_text, weekday_text};
use crate::setting_badges::BadgeValue::{self, Icon, Text};
use crate::setting_badges::{badge, badge_row, switch_icon};
use crate::tally_unit_match::{self, UnitNames};
use crate::theme::{self, Tones};
use oldbrainfix_core::saturating::{SaturatingAdd, SaturatingSub};

/// The local setting that keeps "Removed entries" open, the phone's.
pub const REMOVED_OPEN: &str = "tallyRemovedOpen";

/// How many entries a card shows before the older ones fold (#190).
pub const SHOWN_ENTRIES: usize = 5;

/// The setting of this Device that keeps all entries of the Tally of
/// `note` shown on its card (#190), the phone's; nothing kept means
/// folded after [`SHOWN_ENTRIES`].
pub fn entries_shown_setting(note: &str) -> String {
    format!("tallyEntriesShown:{note}")
}

/// The name of `period` as a bar's length.
pub fn period_label(t: &L10n, period: TallyPeriod) -> &'static str {
    match period {
        TallyPeriod::Day => t.tally_period_day(),
        TallyPeriod::Week => t.tally_period_week(),
        TallyPeriod::Month => t.tally_period_month(),
        TallyPeriod::Year => t.tally_period_year(),
    }
}

/// The person filter the Tally of `note_id` counts by unless one is
/// picked: the user's own entries in a Shared Area (ADR 0028), everyone's,
/// which are the user's own too, elsewhere. The compact view's totals and
/// the detailed view count alike (#190).
pub fn default_filter(store: &Store, note_id: &str) -> oldbrainfix_core::Result<PersonFilter> {
    let shared = match store.area_of(note_id)? {
        Some(area) => store.is_shared(&area)?,
        None => false,
    };
    Ok(if shared {
        Whose::Mine.filter()
    } else {
        Whose::Everyone.filter()
    })
}

/// How wide a bar of a chart is, with the gap after it (#264).
const SLOT: f32 = 12.0;

/// How wide the gap after a bar is.
const GAP: f32 = 4.0;

/// How tall the bars of a chart are at most.
const CHART_HEIGHT: f32 = 120.0;

/// How many weeks a Check field's grid shows (obf-1375).
const GRID_WEEKS: i64 = 3;

/// How wide and tall a day of a Check field's grid is.
const GRID_CELL: f32 = 28.0;

/// Whose entries the table and the charts show in a Shared Area.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Whose {
    Mine,
    Everyone,
    /// The person with this Profile id.
    Person(String),
}

impl Whose {
    pub fn filter(&self) -> PersonFilter {
        match self {
            Whose::Mine => PersonFilter {
                me: true,
                people: BTreeSet::new(),
            },
            Whose::Everyone => PersonFilter::default(),
            Whose::Person(id) => PersonFilter::person(id),
        }
    }
}

/// An entry with who wrote it, `None` for the user's own (ADR 0017),
/// and whether this Device may change it.
#[derive(Debug, Clone)]
pub struct EntryShown {
    pub entry: TallyEntry,
    pub author: Option<Profile>,
    pub changes: bool,
}

/// A Tally as its setup and its detailed card show it.
#[derive(Debug, Clone)]
pub struct TallyShown {
    pub tally: Tally,
    /// Whether the Note lies in a Shared Area.
    pub shared: bool,
    /// Whose entries show.
    pub whose: Whose,
    pub entries: Vec<EntryShown>,
    /// The other people who wrote entries, for "Show entries".
    pub authors: Vec<Profile>,
    /// The chart of each number field shown, by field id.
    pub charts: BTreeMap<String, Vec<TallyBucket>>,
    /// When each Check field shown was last ticked and how often this
    /// week, month and year (obf-1203), by field id.
    pub checks: BTreeMap<String, CheckSummary>,
    /// The ticks of each Check field shown over the last three weeks
    /// (obf-1375), by field id.
    pub grids: BTreeMap<String, CheckGrid>,
    /// The removed entries, the last removed first.
    pub removed: Vec<EntryShown>,
    pub removed_open: bool,
    /// Whether the older entries show, kept per Note.
    pub all_shown: bool,
    /// Whether this Device may add entries and fields.
    pub adds: bool,
    pub defines: bool,
    /// The fields whose Note this Device may change, by id.
    pub changeable: HashSet<String>,
    pub system: UnitSystem,
}

/// When a Check field was last ticked and how often in today's week,
/// month and year (obf-1203).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct CheckSummary {
    pub last: Option<TallyLastCheck>,
    pub counts: TallyCheckCounts,
}

impl CheckSummary {
    /// The summary of the Check field `id` of `tally` over `entries`, on
    /// `wall` at `now`, weeks from `week_start`.
    pub fn of(
        tally: &Tally,
        id: &str,
        entries: &[TallyEntry],
        (now, wall): (DateTime<Utc>, &WallClock),
        week_start: u32,
    ) -> CheckSummary {
        CheckSummary {
            last: tally.last_check(id, entries, now, wall),
            counts: tally.check_counts(id, entries, now, wall, week_start),
        }
    }

    /// Its lines (obf-1203): "Last: 3 days ago", then "This week 1 ·
    /// this month 2 · this year 3"; "Not yet" alone while never ticked,
    /// when all its counts are 0 too.
    pub fn lines(&self, t: &L10n) -> Vec<String> {
        let Some(last) = self.last else {
            return vec![t.tally_check_never().to_string()];
        };
        let counts = self.counts;
        vec![
            t.tally_check_last(last.days_ago),
            t.tally_check_counts(counts.week as i64, counts.month as i64, counts.year as i64),
        ]
    }
}

/// The days of the last three weeks a Check field was ticked on
/// (obf-1375): a row per week from the first day of the week, today's
/// week the last.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CheckGrid {
    /// The first day of the top row.
    pub first: Day,
    pub today: Day,
    /// The days of the grid up to today on which at least one entry
    /// ticks the field.
    pub ticked: BTreeSet<Day>,
}

impl CheckGrid {
    /// The grid of the Check field `id` of `tally` over `entries`, on
    /// `wall` at `now`, weeks from `week_start`, 1 for Monday to 7 for
    /// Sunday. It counts the entries the counts line does: by the day
    /// each counts for, a tick a value above 0, one after today not yet,
    /// a removed one never.
    pub fn of(
        tally: &Tally,
        id: &str,
        entries: &[TallyEntry],
        (now, wall): (DateTime<Utc>, &WallClock),
        week_start: u32,
    ) -> CheckGrid {
        let today = Day::today(now, wall);
        let week = today.add_days(
            i64::from(today.weekday())
                .saturating_sub(i64::from(week_start))
                .rem_euclid(7)
                .saturating_neg(),
        );
        let first = week.add_days(
            GRID_WEEKS
                .saturating_sub(1)
                .saturating_mul(7)
                .saturating_neg(),
        );
        let ticked = entries
            .iter()
            .filter(|e| !e.is_trashed() && tally.counted_micro(e, id).is_some_and(|m| m > 0))
            .map(|e| Day::today(e.at, wall))
            .filter(|day| first <= *day && *day <= today)
            .collect();
        CheckGrid {
            first,
            today,
            ticked,
        }
    }
}

/// Reads the Tally of the Note `note_id`, with the entries of `whose`
/// when picked, or `None` while it is no Tally; each Check field's
/// summary of those entries (obf-1203) and its grid of the last three
/// weeks (obf-1375), weeks from `week_start`.
pub fn read(
    store: &Store,
    note_id: &str,
    whose: Option<&Whose>,
    (system, week_start): (UnitSystem, u32),
    wall: &WallClock,
) -> oldbrainfix_core::Result<Option<TallyShown>> {
    let tallies = Tallies::new(store);
    let Some(tally) = tallies.by_note(note_id)? else {
        return Ok(None);
    };
    let shared = match store.area_of(note_id)? {
        Some(area) => store.is_shared(&area)?,
        None => false,
    };
    let shown = |entry: TallyEntry| -> oldbrainfix_core::Result<EntryShown> {
        Ok(EntryShown {
            author: store.author_of(&entry.id)?,
            changes: store.may_change(&entry.id)?,
            entry,
        })
    };
    let mut authors: Vec<Profile> = Vec::new();
    if shared {
        for entry in tallies.entries(note_id, &PersonFilter::default())? {
            if let Some(author) = store.author_of(&entry.id)?
                && !authors.iter().any(|a| a.id == author.id)
            {
                authors.push(author);
            }
        }
    }
    let mut whose = match whose {
        Some(whose) => whose.clone(),
        None if shared => Whose::Mine,
        None => Whose::Everyone,
    };
    // The person picked may have no entries any more.
    if let Whose::Person(id) = &whose
        && !authors.iter().any(|a| &a.id == id)
    {
        whose = Whose::Mine;
    }
    let filter = whose.filter();
    let listed = tallies.entries(note_id, &filter)?;
    // As the charts count, by whose entries show (obf-1203).
    let now = store.now();
    let checks = tally
        .checks()
        .into_iter()
        .map(|field| {
            let summary = CheckSummary::of(&tally, &field.id, &listed, (now, wall), week_start);
            (field.id.clone(), summary)
        })
        .collect();
    let grids = tally
        .checks()
        .into_iter()
        .map(|field| {
            let grid = CheckGrid::of(&tally, &field.id, &listed, (now, wall), week_start);
            (field.id.clone(), grid)
        })
        .collect();
    let mut entries = Vec::new();
    for entry in listed {
        entries.push(shown(entry)?);
    }
    let mut charts = BTreeMap::new();
    // A Check field shows its grid instead (obf-1375).
    for field in tally.numbers() {
        let bars = tallies.chart(note_id, &field.id, None, wall, &filter)?;
        charts.insert(field.id.clone(), bars);
    }
    let mut removed = Vec::new();
    for entry in tallies.removed_entries(note_id)? {
        removed.push(shown(entry)?);
    }
    removed.sort_by_key(|s| std::cmp::Reverse(s.entry.trashed.unwrap_or(s.entry.at)));
    let mut changeable = HashSet::new();
    for field in &tally.fields {
        if store.may_change(&field.note_id)? {
            changeable.insert(field.id.clone());
        }
    }
    Ok(Some(TallyShown {
        shared,
        whose,
        entries,
        authors,
        charts,
        checks,
        grids,
        removed,
        removed_open: store.local_setting(REMOVED_OPEN)?.as_deref() == Some("true"),
        all_shown: store
            .local_setting(&entries_shown_setting(note_id))?
            .as_deref()
            == Some("true"),
        adds: store.may_write_in(note_id)?,
        defines: store.may_change(note_id)?,
        changeable,
        system,
        tally,
    }))
}

/// What the user asked of a Tally's setup or of its detailed card.
#[derive(Debug, Clone, PartialEq)]
pub enum TallyAction {
    /// Opens the field page for the first field of the Note with this
    /// id, which makes it a Tally.
    Make(String),
    /// Opens the entry page for a new entry.
    AddEntry,
    /// Opens the entry page of the entry with this id.
    EditEntry(String),
    /// Removes the entry with this id, without asking; Ctrl+Z and
    /// "Removed entries" bring it back (#268).
    Delete(String),
    Restore(String),
    /// Opens the field page of the field with this id, or of a new one.
    OpenField(Option<String>),
    Whose(Whose),
    /// Opens the small editor of one of the Tally's own settings (#264).
    Badge(TallyBadge),
    /// Sets the length of a bar of the Tally's charts (#264).
    Bar(TallyPeriod),
    /// Sets how many sets a new entry starts with (obf-1159).
    Sets(usize),
    /// Keeps whether the older entries show.
    AllShown(bool),
    /// Keeps whether "Removed entries" is open.
    RemovedOpen(bool),
}

/// A Tally's own setting, a badge of its setup (#264).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TallyBadge {
    Bar,
    Sets,
}

/// The decimal sign of the app's language.
pub fn decimal_sign(t: &L10n) -> &'static str {
    match t.locale() {
        "de" => ",",
        _ => ".",
    }
}

/// `base`, stored in the base unit of `unit`, as shown with its unit.
pub fn shown_value(base: f64, unit: &str, system: UnitSystem, decimal: &str) -> String {
    let number = tally_units::format_shown(base, unit, system, decimal);
    let shown = tally_units::shown_unit(unit, system);
    if shown.is_empty() {
        number
    } else {
        format!("{number} {shown}")
    }
}

/// `base` as typed into a field of `unit`: as shown, without the unit.
pub(crate) fn typed_value(
    base: Option<f64>,
    unit: &str,
    system: UnitSystem,
    decimal: &str,
) -> String {
    base.map(|b| tally_units::format_shown(b, unit, system, decimal))
        .unwrap_or_default()
}

/// The rule `rule` as the value of a field's rule badge (#192): its icon
/// and its short words, the phone's `tallyRuleIcon`.
pub(crate) fn rule_value(t: &L10n, rule: TallyRule) -> BadgeValue<'static> {
    match rule {
        TallyRule::Sum => Icon(icons::TALLY_SUM, t.tally_rule_sum_short()),
        TallyRule::Max => Icon(icons::TALLY_MAX, t.tally_rule_max_short()),
    }
}

/// The name of a kind of unit; "Another unit" for a typed one.
pub(crate) fn kind_name(t: &L10n, kind: UnitKind) -> &'static str {
    match kind {
        UnitKind::Mass => t.unit_kind_mass(),
        UnitKind::Distance => t.unit_kind_distance(),
        UnitKind::Speed => t.unit_kind_speed(),
        UnitKind::Temperature => t.unit_kind_temperature(),
        UnitKind::Angle => t.unit_kind_angle(),
        UnitKind::Time => t.unit_kind_time(),
        UnitKind::Typed => t.tally_unit_typed(),
    }
}

/// What `entry` holds for the fields shown (#264): the Check fields it
/// ticks, then how many sets it holds of the Tally's number while fewer
/// ("2/3 sets", obf-1159), then its sets, each a line of its values one
/// after the other, numbered while there are several ("1. Weight 60 kg ·
/// Reps 10"), as the phone's `_values`.
fn values_lines(t: &L10n, tally: &Tally, entry: &TallyEntry, system: UnitSystem) -> Vec<String> {
    let decimal = decimal_sign(t);
    let ticked: Vec<String> = tally
        .checks()
        .into_iter()
        .filter(|f| entry.values.contains_key(&f.id))
        .map(|f| format!("✓ {}", f.name))
        .collect();
    let numbers = tally.numbers();
    let sets: Vec<String> = tally
        .sets_of(entry)
        .iter()
        .map(|set| {
            numbers
                .iter()
                .filter_map(|field| {
                    let value = set.get(&field.id)?;
                    let shown = shown_value(*value, &field.unit, system, decimal);
                    Some(format!("{} {shown}", field.name))
                })
                .collect::<Vec<_>>()
                .join(" · ")
        })
        .filter(|line| !line.is_empty())
        .collect();
    let mut lines = Vec::new();
    if !ticked.is_empty() {
        lines.push(ticked.join(" · "));
    }
    // Fewer sets than the Tally's number (obf-1159); one holding no
    // number, only ticks or a line, says nothing of its sets.
    let held = tally.sets_of(entry).len();
    if held > 0 && held < tally.sets {
        lines.push(t.tally_entry_sets(held as i64, tally.sets as i64));
    }
    if sets.len() == 1 {
        lines.extend(sets);
    } else {
        lines.extend(
            sets.into_iter()
                .enumerate()
                .map(|(i, line)| format!("{}. {line}", i.saturating_add(1))),
        );
    }
    lines
}

/// The setup of a Tally in the Note dialog (#190), in the card of its
/// name (obf-1071): the Tally's own
/// settings as badges (#264), the length of a bar, only while it has a
/// number field shown that counts values of its own, as nothing else
/// reads it (obf-1375), and its number of sets (obf-1159); then a row
/// per field, its name and its settings as badges as on the New Tally
/// page (#161), how several sets or entries in a bar
/// count, its unit and its target with ` ×N` for N sets, a Check field
/// its kind alone, as nothing reads its target (obf-1381), a field that
/// counted sets as a multiplier did (#200) that it counts the sets of
/// older entries, "Hidden" while it is hidden, a
/// Check field shown when it was last ticked and its counts (obf-1203);
/// a click on the name or a badge opens the field's
/// page for who may change the Note, and "Add field" the page of a new
/// one. The chart and the entries show on the card, not here.
pub fn setup(
    ui: &mut Ui,
    t: &L10n,
    tones: Tones,
    shown: &TallyShown,
    actions: &mut Vec<TallyAction>,
) {
    let tally = &shown.tally;
    let system = shown.system;
    let decimal = decimal_sign(t);
    // In the card of its name, which heads it (obf-1071).
    ui.scope(|ui| {
        ui.label(RichText::new(t.tally_fields()).strong());
        badge_row(ui, |ui| {
            let look = (t, tones);
            // Only charts and totals of number fields count per bar; a
            // Check field shows its grid for every length (obf-1375).
            if !tally.numbers().is_empty() {
                let bar = Text(period_label(t, tally.bar));
                let setting = t.tally_period();
                if badge(
                    ui,
                    look,
                    (icons::TALLY_BAR, None),
                    setting,
                    Some(bar),
                    shown.defines,
                )
                .clicked()
                {
                    actions.push(TallyAction::Badge(TallyBadge::Bar));
                }
            }
            let count = tally.sets.to_string();
            let sets = Text(&count);
            let setting = t.tally_sets();
            if badge(
                ui,
                look,
                (icons::TALLY_SETS, None),
                setting,
                Some(sets),
                shown.defines,
            )
            .clicked()
            {
                actions.push(TallyAction::Badge(TallyBadge::Sets));
            }
        });
        ui.add_space(8.0);
        for field in &tally.fields {
            let changes = shown.changeable.contains(&field.id);
            let name = RichText::new(&field.name).strong();
            if !changes {
                ui.label(name);
            } else {
                let strong = ui.visuals().strong_text_color();
                let button = egui::Button::new(name).frame(false);
                if crate::alt_keys::add(ui, button, Symbol::bare(icons::EDIT), &field.name, strong)
                    .clicked()
                {
                    actions.push(TallyAction::OpenField(Some(field.id.clone())));
                }
            }
            let unit = tally_units::shown_unit(&field.unit, system);
            let rule = rule_value(t, field.rule);
            let unit_value = if unit.is_empty() {
                t.tally_no_unit().to_string()
            } else {
                unit
            };
            let target_value = match field.target {
                Some(target) => format!(
                    "{}{}",
                    shown_value(target, &field.unit, system, decimal),
                    sets_times(t, tally)
                ),
                None => t.tally_no_target().to_string(),
            };
            let counts_sets = field.multiplies.is_some();
            let mut badges = Vec::new();
            if field.check {
                let kind = Text(t.tally_field_kind_check());
                badges.push((icons::TALLY_CHECK, t.tally_field_kind(), kind));
            }
            if counts_sets {
                let value = Text(t.tally_set_counter());
                badges.push((icons::TALLY_SETS, t.tally_counts_in_sets(), value));
            }
            // A field counting sets counts no value: no rule, no target.
            if !counts_sets && !field.check {
                badges.push((icons::TALLY_RULE, t.tally_rule(), rule));
            }
            if !field.check {
                badges.push((icons::TALLY_UNIT, t.tally_unit(), Text(&unit_value)));
            }
            // A Check field shows ticked days, never against a target
            // (obf-1381); one stored before stays unread.
            if !counts_sets && !field.check {
                let target = Text(&target_value);
                badges.push((icons::TALLY_TARGET, t.tally_target_badge(), target));
            }
            if field.hidden {
                // Only while on: the switch's on, as the other switches.
                let hidden = Icon(switch_icon(true), t.tally_field_hidden());
                badges.push((icons::TALLY_HIDDEN, t.tally_hide_field(), hidden));
            }
            badge_row(ui, |ui| {
                for (icon, setting, value) in badges {
                    if badge(ui, (t, tones), (icon, None), setting, Some(value), changes).clicked()
                    {
                        actions.push(TallyAction::OpenField(Some(field.id.clone())));
                    }
                }
            });
            // A Check field's last tick and counts (obf-1203).
            if let Some(summary) = shown.checks.get(&field.id) {
                let text = ui.visuals().text_color();
                for line in summary.lines(t) {
                    ui.label(RichText::new(line).color(text));
                }
            }
            ui.add_space(8.0);
        }
        if shown.defines && design::text_button(ui, icons::ADD, t.tally_add_field()).clicked() {
            actions.push(TallyAction::OpenField(None));
        }
    });
}

/// A Tally on its Note's detailed card (#190): "Add entry" for who may
/// add one; in a Shared Area the choice of whose entries show; one chart
/// per number field shown but those counting sets, a bar per the Tally's
/// bar length (#264); for a Check field, under when it was last ticked
/// and how often this week, month and year (obf-1203), the grid of its
/// ticks over the last three weeks whatever the bar length (obf-1375); the
/// entries, newest
/// first, each with its ticks and its sets, the
/// older folded under the latest [`SHOWN_ENTRIES`]; and the folded
/// "Removed entries" with Restore. The card leaves its own click out of
/// where this lies, so its buttons take theirs.
pub fn card(ui: &mut Ui, t: &L10n, shown: &TallyShown, actions: &mut Vec<TallyAction>) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let tally = &shown.tally;
    let system = shown.system;
    let heading = |ui: &mut Ui, words: &str| {
        ui.add_space(4.0);
        ui.label(RichText::new(words).strong());
    };
    ui.vertical(|ui| {
        ui.spacing_mut().item_spacing.y = 6.0;
        if shown.adds && design::text_button(ui, icons::ADD, t.add_tally_entry()).clicked() {
            actions.push(TallyAction::AddEntry);
        }
        if shown.shared {
            heading(ui, t.tally_show_entries());
            let mut options = vec![
                (Whose::Mine, t.tally_entries_mine().to_string()),
                (Whose::Everyone, t.tally_entries_everyone().to_string()),
            ];
            for person in &shown.authors {
                let name = profile_view::display_name(t, &person.name).to_string();
                options.push((Whose::Person(person.id.clone()), name));
            }
            for (whose, label) in options {
                let on = shown.whose == whose;
                if crate::alt_keys::radio(ui, on, label, text).clicked() && !on {
                    actions.push(TallyAction::Whose(whose));
                }
            }
        }
        for field in tally.counting() {
            let unit = tally_units::shown_unit(&field.unit, system);
            let words = if unit.is_empty() {
                field.name.clone()
            } else {
                format!("{} ({unit})", field.name)
            };
            heading(ui, &words);
            // A Check field's last tick and counts (obf-1203).
            if let Some(summary) = shown.checks.get(&field.id) {
                for line in summary.lines(t) {
                    ui.label(RichText::new(line).color(text));
                }
            }
            if field.check {
                if let Some(grid) = shown.grids.get(&field.id) {
                    check_grid(ui, t, grid);
                }
                continue;
            }
            let bars = shown.charts.get(&field.id).map_or(&[][..], Vec::as_slice);
            chart(ui, t, field, bars, (tally.bar, system));
        }
        heading(ui, t.tally_entries());
        if shown.entries.is_empty() {
            ui.label(RichText::new(t.tally_no_entries()).color(weak));
        }
        let older = shown.entries.len().saturating_sub(SHOWN_ENTRIES);
        let count = if shown.all_shown || older == 0 {
            shown.entries.len()
        } else {
            SHOWN_ENTRIES
        };
        for entry in shown.entries.iter().take(count) {
            entry_row(ui, t, (tally, system), entry, false, actions);
        }
        // The older ones folded under the latest (#190).
        if older > 0 {
            let icon = if shown.all_shown {
                icons::EXPAND_LESS
            } else {
                icons::EXPAND_MORE
            };
            let said = t.tally_older_entries(older as i64);
            let fold = ui.horizontal(|ui| {
                icons::show(ui, icon, 20.0, weak);
                let button = egui::Button::new(RichText::new(&said).color(weak))
                    .frame(false)
                    .selected(shown.all_shown);
                crate::alt_keys::add(ui, button, Symbol::bare(icon), &said, weak)
            });
            if fold.inner.clicked() {
                actions.push(TallyAction::AllShown(!shown.all_shown));
            }
        }
        if shown.removed.is_empty() {
            return;
        }
        let open = shown.removed_open;
        let fold =
            egui::CollapsingHeader::new(RichText::new(t.tally_removed_entries()).color(text))
                .id_salt(("tally removed", &tally.note_id))
                .open(Some(open))
                .show(ui, |ui| {
                    for entry in &shown.removed {
                        entry_row(ui, t, (tally, system), entry, true, actions);
                    }
                });
        if fold.header_response.clicked() {
            actions.push(TallyAction::RemovedOpen(!open));
        }
    });
}

/// One entry: its date, its author when it is another person's, its
/// values and its line. A click opens it for who may change it, a
/// right-click offers Edit and Delete; a removed one has Restore below.
fn entry_row(
    ui: &mut Ui,
    t: &L10n,
    (tally, system): (&Tally, UnitSystem),
    shown: &EntryShown,
    removed: bool,
    actions: &mut Vec<TallyAction>,
) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let entry = &shown.entry;
    let date = when(t, entry.at);
    let mut lines = Vec::new();
    if let Some(author) = &shown.author {
        lines.push(profile_view::display_name(t, &author.name).to_string());
    }
    lines.extend(values_lines(t, tally, entry, system));
    if !entry.line.is_empty() {
        lines.push(entry.line.clone());
    }
    let body = ui.vertical(|ui| {
        ui.set_min_width(ui.available_width());
        ui.label(RichText::new(&date).color(text));
        for line in &lines {
            ui.label(RichText::new(line).small().color(weak));
        }
    });
    let label = std::iter::once(date)
        .chain(lines)
        .collect::<Vec<_>>()
        .join(" · ");
    if removed {
        if shown.changes
            && crate::alt_keys::button(ui, icons::OPEN_TRASH, t.restore(), text)
                .on_hover_text(&label)
                .clicked()
        {
            actions.push(TallyAction::Restore(entry.id.clone()));
        }
        return;
    }
    if !shown.changes {
        return;
    }
    // Its id holds the layer: a Tally shows on its card and, as a part,
    // below another Note in the Note dialog over it (obf-1238).
    let open = ui
        .interact(
            body.response.rect,
            Id::unique(("tally entry", ui.layer_id(), &entry.id)),
            Sense::click(),
        )
        .on_hover_cursor(egui::CursorIcon::PointingHand);
    open.widget_info(|| WidgetInfo::labeled(Role::Button, true, &label));
    if open.clicked() {
        actions.push(TallyAction::EditEntry(entry.id.clone()));
    }
    open.context_menu(|ui| {
        // A pick closes the menu, also one by keyboard or screen reader,
        // which no pointer click closes.
        if crate::alt_keys::button(ui, icons::EDIT, t.edit(), text).clicked() {
            actions.push(TallyAction::EditEntry(entry.id.clone()));
            ui.close();
        }
        if crate::alt_keys::button(ui, icons::TRASH, t.delete(), text).clicked() {
            actions.push(TallyAction::Delete(entry.id.clone()));
            ui.close();
        }
    });
}

/// A day as the charts name it: a date for a day or a week, a month and
/// its year, or a year.
fn bar_date(t: &L10n, day: Day, period: TallyPeriod) -> String {
    match period {
        TallyPeriod::Day | TallyPeriod::Week => {
            crate::dates::numeric(t, day.year, day.month, day.day)
        }
        TallyPeriod::Month => format!("{} {}", month_short(t, day.month), day.year),
        TallyPeriod::Year => day.year.to_string(),
    }
}

/// One field's chart (#264): a slim bar of a fixed width per day, week,
/// month or year, with gaps, the newest on the right and as many of the
/// latest as fit the width, never scrolled sideways (older values are in
/// the entries); the target per bar as a thin line; under it the days
/// the bars cover and the highest bar's value.
fn chart(
    ui: &mut Ui,
    t: &L10n,
    field: &TallyField,
    buckets: &[TallyBucket],
    (period, system): (TallyPeriod, UnitSystem),
) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    if buckets.is_empty() {
        ui.label(RichText::new(t.tally_chart_empty()).color(weak));
        return;
    }
    let width = ui.available_width().max(SLOT);
    let fit = ((width / SLOT).floor() as usize).max(1);
    let shown = buckets
        .get(buckets.len().saturating_sub(fit)..)
        .unwrap_or(buckets);
    let (rect, resp) = ui.allocate_exact_size(egui::vec2(width, CHART_HEIGHT), Sense::hover());
    let label = t.tally_chart_label(&field.name, shown.len() as i64);
    resp.widget_info(|| WidgetInfo::labeled(Role::Image, true, &label));
    let values: Vec<f64> = shown.iter().filter_map(|b| b.value).collect();
    let highest = values.iter().copied().reduce(f64::max);
    if ui.is_rect_visible(rect) {
        let all = values.iter().copied().chain(field.target);
        let top = all.clone().fold(0.0, f64::max);
        let bottom = all.fold(0.0, f64::min);
        let span = top - bottom;
        let y = |value: f64| -> f32 {
            if span == 0.0 {
                rect.bottom()
            } else {
                rect.top() + rect.height() * ((top - value) / span) as f32
            }
        };
        let painter = ui.painter();
        let zero = y(0.0);
        painter.line_segment(
            [
                egui::pos2(rect.left(), zero),
                egui::pos2(rect.right(), zero),
            ],
            egui::Stroke::new(1.0, weak),
        );
        let fill = ui.visuals().selection.bg_fill;
        let count = shown.len();
        for (i, bucket) in shown.iter().enumerate() {
            let Some(value) = bucket.value else { continue };
            let right = rect.right() - count.saturating_sub(1).saturating_sub(i) as f32 * SLOT;
            let (a, b) = (zero, y(value));
            painter.rect_filled(
                egui::Rect::from_min_max(
                    egui::pos2(right - SLOT + GAP, a.min(b)),
                    egui::pos2(right, a.max(b)),
                ),
                0.0,
                fill,
            );
        }
        if let Some(target) = field.target {
            let at = y(target);
            painter.line_segment(
                [egui::pos2(rect.left(), at), egui::pos2(rect.right(), at)],
                egui::Stroke::new(1.0, ui.visuals().warn_fg_color),
            );
        }
    }
    if let (Some(first), Some(last)) = (shown.first(), shown.last()) {
        let range = t.tally_chart_range(
            &bar_date(t, first.start, period),
            &bar_date(t, last.end, period),
        );
        ui.label(RichText::new(range).small().color(text));
    }
    if let Some(highest) = highest {
        let value = shown_value(highest, &field.unit, system, decimal_sign(t));
        ui.label(
            RichText::new(t.tally_chart_highest(&value))
                .small()
                .color(text),
        );
    }
}

/// A Check field's grid (obf-1375): the weekdays' short names over seven
/// columns from the first day of the week, then a row per week, today's
/// the last; one X on a day ticked however often, today outlined, the
/// days still to come empty. It only shows: no click. A screen reader
/// reads each day's date and, up to today, whether it was ticked.
pub(crate) fn check_grid(ui: &mut Ui, t: &L10n, grid: &CheckGrid) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let mark = ui.visuals().selection.bg_fill;
    let week_start = grid.first.weekday();
    ui.scope(|ui| {
        ui.spacing_mut().item_spacing = egui::vec2(4.0, 4.0);
        ui.horizontal(|ui| {
            for column in 0..7_u32 {
                let weekday =
                    (week_start.saturating_sub(1).saturating_add(column) % 7).saturating_add(1);
                let (rect, _) = ui.allocate_exact_size(egui::vec2(GRID_CELL, 16.0), Sense::hover());
                ui.painter().text(
                    rect.center(),
                    egui::Align2::CENTER_CENTER,
                    weekday_text(t, weekday),
                    egui::FontId::proportional(12.0),
                    weak,
                );
            }
        });
        for week in 0..GRID_WEEKS {
            ui.horizontal(|ui| {
                for column in 0..7_i64 {
                    let day = grid
                        .first
                        .add_days(week.saturating_mul(7).saturating_add(column));
                    grid_day(ui, t, grid, day, (text, weak, mark));
                }
            });
        }
    });
}

/// One day of a Check field's grid: framed up to today, an X when
/// ticked, today's frame in `mark`.
fn grid_day(
    ui: &mut Ui,
    t: &L10n,
    grid: &CheckGrid,
    day: Day,
    (text, weak, mark): (egui::Color32, egui::Color32, egui::Color32),
) {
    let (rect, resp) = ui.allocate_exact_size(egui::vec2(GRID_CELL, GRID_CELL), Sense::hover());
    let ticked = grid.ticked.contains(&day);
    let date = short_day_text(t, day);
    let date = if day == grid.today {
        t.desk_tally_check_today(&date)
    } else {
        date
    };
    // A day still to come only its date.
    let label = if day > grid.today {
        date
    } else if ticked {
        t.tally_check_day_ticked(&date)
    } else {
        t.tally_check_day_not_ticked(&date)
    };
    resp.widget_info(|| WidgetInfo::labeled(Role::Image, true, &label));
    if day > grid.today || !ui.is_rect_visible(rect) {
        return;
    }
    let painter = ui.painter();
    if day == grid.today {
        painter.rect_stroke(
            rect,
            4.0,
            egui::Stroke::new(2.0, mark),
            egui::StrokeKind::Inside,
        );
    } else {
        painter.rect_stroke(
            rect,
            4.0,
            egui::Stroke::new(1.0, weak),
            egui::StrokeKind::Inside,
        );
    }
    if ticked {
        let inner = rect.shrink(8.0);
        let stroke = egui::Stroke::new(2.0, text);
        painter.line_segment([inner.left_top(), inner.right_bottom()], stroke);
        painter.line_segment([inner.right_top(), inner.left_bottom()], stroke);
    }
}

/// `at`, moved to the day `day` on `wall` at the same time of day.
pub fn moved_to(at: DateTime<Utc>, day: Day, wall: &WallClock) -> DateTime<Utc> {
    let from = Day::of(wall(at));
    let moved = at.saturating_add(Duration::days(from.days_until(day)));
    // Across a change of the clocks the time of day is off by the change.
    let mut drift = wall(at).time().signed_duration_since(wall(moved).time());
    if drift > Duration::hours(12) {
        drift = drift.saturating_sub(Duration::days(1));
    } else if drift < Duration::hours(-12) {
        drift = drift.saturating_add(Duration::days(1));
    }
    moved.saturating_add(drift)
}

/// What the user asked of the field page or the entry page.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FormIntent {
    Save,
    Close,
    /// Hides the field, or shows it again.
    Hide(bool),
    /// Deletes the entry, without asking (#268).
    Delete,
}

/// The field page, the entry page or a Transaction's form (obf-1245) in
/// its dialog over the window.
#[derive(Debug, Clone)]
pub enum TallyForm {
    Field(FieldForm),
    Entry(EntryForm),
    /// A Transaction of an Account (obf-1245), in the same dialog.
    Transaction(crate::account_view::TransactionForm),
}

impl TallyForm {
    /// The Note whose Tally it changes.
    pub fn note_id(&self) -> &str {
        match self {
            TallyForm::Field(form) => &form.note_id,
            TallyForm::Entry(form) => &form.note_id,
            TallyForm::Transaction(form) => &form.note_id,
        }
    }

    /// Whether it is the field page of the Note being captured.
    pub fn capturing(&self) -> bool {
        matches!(self, TallyForm::Field(form) if form.capturing)
    }

    /// The page; `store` answers what a Transaction's form looks up as
    /// it is typed (obf-1246).
    pub fn show(
        &mut self,
        ui: &mut Ui,
        t: &L10n,
        tones: Tones,
        store: &Store,
    ) -> Option<FormIntent> {
        match self {
            TallyForm::Field(form) => form.show(ui, t, tones),
            TallyForm::Entry(form) => form.show(ui, t, tones),
            TallyForm::Transaction(form) => form.show(ui, t, tones, store),
        }
    }
}

/// The heading of a page and its bar: Save, Cancel and, with `delete`,
/// Delete, last.
pub(crate) fn page_bar(ui: &mut Ui, t: &L10n, heading: &str, delete: bool) -> Option<FormIntent> {
    let mut intent = None;
    crate::design::dialog_title(ui, heading);
    crate::pictograms::wrapped(ui, |ui| {
        if theme::main_action(ui, true, icons::SAVE_FILE, t.save()) {
            intent = Some(FormIntent::Save);
        }
        if design::row_button(ui, icons::CLOSE, t.cancel()).clicked() {
            intent = Some(FormIntent::Close);
        }
        if delete && theme::destructive(ui, true, icons::TRASH, t.delete()).clicked() {
            intent = Some(FormIntent::Delete);
        }
    });
    intent
}

/// An error under its field, in red.
pub(crate) fn field_error(ui: &mut Ui, error: &str) {
    ui.label(RichText::new(error).color(ui.visuals().error_fg_color));
}

/// One field of a Tally: its name; a new one's kind (#264), a number or a
/// Check field, which has no unit, no rule and no target, as nothing
/// reads it (obf-1381), so they leave the page while it is picked, a
/// target stored before staying as it was; its unit, typed into one
/// field under which the known units it may mean show as small buttons
/// in this Device's system (#159), a known one or one as typed, only of
/// its kind once entries hold values for it; its target, optional, per
/// bar; and how several sets or entries in a bar count, which follows
/// the kind of unit until it is picked. A field that counted sets as a
/// multiplier did (#200) has no target and no rule. A field that exists
/// has "Hide field", or "Show field again", at the bottom. Leaving
/// without Save changes nothing. For the Note being captured (#113) Save
/// hands the field back instead ([`FieldForm::choice`]), as the phone's
/// `chooseTallyField`.
#[derive(Debug, Clone)]
pub struct FieldForm {
    pub note_id: String,
    /// Whether it is the first field of the Note being captured, which
    /// is not written yet.
    capturing: bool,
    /// The field shown; `None` for a new one.
    field: Option<TallyField>,
    pub name: String,
    /// The unit as typed.
    pub unit_text: String,
    /// The unit as the page opened, shown in this Device's system.
    unit_as_opened: String,
    /// The code of the known unit a suggestion put into the field, until
    /// it is typed in again.
    picked: Option<&'static str>,
    /// Once entries hold values, only units of the field's kind are left.
    fixed: Option<UnitKind>,
    /// The names the known units are matched by, in every language.
    unit_names: UnitNames,
    pub target: String,
    target_as_opened: String,
    pub rule: TallyRule,
    rule_picked: bool,
    /// Whether it is a Check field (#264): chosen for a new field only.
    pub check: bool,
    /// Whether it counts the sets of older entries (#264): no target, no
    /// rule.
    counts_sets: bool,
    system: UnitSystem,
    name_missing: bool,
    target_invalid: bool,
    unit_invalid: bool,
    /// The text field to take the keyboard on the next frame.
    focus: Option<&'static str>,
}

const NAME_FIELD: &str = "tally field name";
const UNIT_FIELD: &str = "tally unit text";
const TARGET_FIELD: &str = "tally field target";
const LINE_FIELD: &str = "tally entry line";
const DAY_FIELD: &str = "tally entry day";

impl FieldForm {
    /// The page of `field` of the Tally of `note_id`, or of a new one.
    pub fn new(
        note_id: &str,
        field: Option<TallyField>,
        system: UnitSystem,
        t: &L10n,
    ) -> FieldForm {
        let decimal = decimal_sign(t);
        let unit_as_opened = field
            .as_ref()
            .map(|f| tally_units::shown_unit(&f.unit, system))
            .unwrap_or_default();
        let target = field
            .as_ref()
            .map(|f| typed_value(f.target, &f.unit, system, decimal))
            .unwrap_or_default();
        FieldForm {
            note_id: note_id.to_string(),
            capturing: false,
            name: field.as_ref().map(|f| f.name.clone()).unwrap_or_default(),
            unit_text: unit_as_opened.clone(),
            unit_as_opened,
            picked: None,
            fixed: field
                .as_ref()
                .filter(|f| f.has_entries)
                .map(TallyField::kind),
            unit_names: tally_unit_match::unit_names(system),
            target_as_opened: target.clone(),
            target,
            rule: field.as_ref().map_or(TallyRule::Sum, |f| f.rule),
            rule_picked: false,
            check: field.as_ref().is_some_and(|f| f.check),
            counts_sets: field.as_ref().is_some_and(|f| f.multiplies.is_some()),
            system,
            name_missing: false,
            target_invalid: false,
            unit_invalid: false,
            // The name takes the keyboard as it opens (#277).
            focus: Some(NAME_FIELD),
            field,
        }
    }

    /// The unit a suggestion picked, else the unit typed: the field's own
    /// while the text is as it opened, so a unit of the user's own that
    /// reads like a known symbol stays theirs.
    fn chosen_unit(&self) -> String {
        match (self.picked, &self.field) {
            (Some(code), _) => code.to_string(),
            (None, Some(field)) if self.unit_text == self.unit_as_opened => field.unit.clone(),
            (None, _) => tally_unit_match::unit_of_typed(&self.unit_text, self.system),
        }
    }

    /// Every known unit left while the unit is as the page opened, so
    /// another one is a click away; then those the text typed may mean.
    fn matches(&self) -> Vec<&'static KnownUnit> {
        let typed = if self.unit_text == self.unit_as_opened {
            ""
        } else {
            &self.unit_text
        };
        tally_unit_match::matching_units(typed, self.system, &self.unit_names, self.fixed)
    }

    /// The rule follows the kind of unit until it is picked, for a new
    /// field.
    fn unit_changed(&mut self) {
        if !self.rule_picked && self.field.is_none() {
            self.rule = tally_units::default_rule(tally_units::kind_of(&self.chosen_unit()));
        }
    }

    /// The page of the first field of the Note being captured.
    pub fn choose(system: UnitSystem, t: &L10n) -> FieldForm {
        FieldForm {
            capturing: true,
            ..FieldForm::new("", None, system, t)
        }
    }

    /// The field as typed, written nowhere; `None` while something needs
    /// fixing, which then says so under its field.
    pub fn choice(&mut self) -> Option<TallyFieldChoice> {
        let (name, unit, target) = self.checked()?;
        Some(TallyFieldChoice {
            name,
            unit,
            target,
            rule: if self.check {
                TallyRule::Sum
            } else {
                self.rule
            },
            check: self.check,
        })
    }

    /// Writes the field when nothing needs fixing; whether it did.
    pub fn save(&mut self, store: &Store) -> oldbrainfix_core::Result<bool> {
        let Some((name, unit, target)) = self.checked() else {
            return Ok(false);
        };
        let target_text = self.target.trim().to_string();
        let tallies = Tallies::new(store);
        let note = &self.note_id;
        match &self.field {
            None if self.check => {
                tallies.add_check(note, &name, target)?;
            }
            None => {
                tallies.add_field(note, &name, &unit, target, Some(self.rule))?;
            }
            Some(field) => {
                if name != field.name {
                    tallies.rename_field(note, &field.id, &name)?;
                }
                let unit_changed = !field.check && unit != field.unit;
                if unit_changed {
                    tallies.set_unit(note, &field.id, &unit)?;
                }
                // A field counting sets keeps its target and rule, a
                // Check field its target (obf-1381).
                if !self.counts_sets {
                    // Read again in the unit now shown next to it.
                    let retyped = unit_changed || target_text != self.target_as_opened;
                    if !field.check && retyped {
                        tallies.set_target(note, &field.id, target)?;
                    }
                    if !field.check && self.rule != field.rule {
                        tallies.set_rule(note, &field.id, self.rule)?;
                    }
                }
            }
        }
        Ok(true)
    }

    /// The name, unit and target as typed, the target in the base unit;
    /// `None` while one needs fixing, which then says so under its field
    /// and takes the keyboard.
    fn checked(&mut self) -> Option<(String, String, Option<f64>)> {
        let name = self.name.trim().to_string();
        let unit = if self.check {
            String::new()
        } else {
            self.chosen_unit()
        };
        // Neither takes a target: one typed before Check was picked goes.
        let target_text = if self.counts_sets || self.check {
            String::new()
        } else {
            self.target.trim().to_string()
        };
        let target = if target_text.is_empty() {
            None
        } else {
            tally_units::parse_shown(&target_text, &unit, self.system)
        };
        self.name_missing = name.is_empty();
        self.target_invalid = !target_text.is_empty() && target.is_none();
        self.unit_invalid = self
            .field
            .as_ref()
            .is_some_and(|f| !f.check && f.has_entries && tally_units::kind_of(&unit) != f.kind());
        // The field to fix takes the keyboard.
        self.focus = if self.name_missing {
            Some(NAME_FIELD)
        } else if self.unit_invalid {
            Some(UNIT_FIELD)
        } else if self.target_invalid {
            Some(TARGET_FIELD)
        } else {
            None
        };
        if self.focus.is_some() {
            return None;
        }
        Some((name, unit, target))
    }

    /// Hides the field shown, or shows it again.
    pub fn set_hidden(&self, store: &Store, hidden: bool) -> oldbrainfix_core::Result<()> {
        let Some(field) = &self.field else {
            return Ok(());
        };
        let tallies = Tallies::new(store);
        if hidden {
            tallies.hide_field(&self.note_id, &field.id)
        } else {
            tallies.restore_field(&self.note_id, &field.id)
        }
    }

    fn show(&mut self, ui: &mut Ui, t: &L10n, tones: Tones) -> Option<FormIntent> {
        let text = ui.visuals().text_color();
        let weak = ui.visuals().weak_text_color();
        // Asked again past the dialog's first, sizing pass, which drops
        // it (#277).
        let focus = if ui.is_sizing_pass() {
            self.focus
        } else {
            self.focus.take()
        };
        let heading = if self.field.is_none() {
            t.tally_new_field()
        } else {
            t.tally_field()
        };
        let mut intent = None;
        let fixed = self.fixed;
        egui::ScrollArea::vertical()
            .id_salt("tally field")
            .auto_shrink([false, false])
            .show(ui, |ui| {
                ui.spacing_mut().item_spacing.y = 16.0;
                ui.add_space(4.0);
                intent = page_bar(ui, t, heading, false);
                embossed(ui, tones, false, None, |ui| {
                    let label = ui.label(RichText::new(t.tally_field_name()).strong());
                    let field = ui
                        .add(
                            crate::theme::field(ui, &mut self.name)
                                .id(Id::unique(NAME_FIELD))
                                .hint_text(t.tally_field_name_hint())
                                .text_color(text)
                                .desired_width(f32::INFINITY),
                        )
                        .labelled_by(label.id);
                    crate::text_menu::show(ui, t, &field, &self.name);
                    if focus == Some(NAME_FIELD) {
                        field.request_focus();
                    }
                    if self.name_missing {
                        field_error(ui, t.tally_field_name_missing());
                    }
                });
                let new = self.field.is_none();
                if new || self.check {
                    embossed(ui, tones, false, None, |ui| {
                        ui.label(RichText::new(t.tally_field_kind()).strong());
                        if new {
                            let options = [
                                (false, t.tally_field_kind_number().to_string()),
                                (true, t.tally_field_kind_check().to_string()),
                            ];
                            chip_row(ui, &mut self.check, options);
                            if self.check {
                                let detail = t.tally_field_kind_check_detail();
                                ui.label(RichText::new(detail).small().color(weak));
                            }
                        } else {
                            ui.label(RichText::new(t.tally_field_kind_check()).color(text));
                        }
                    });
                }
                if !self.check {
                    embossed(ui, tones, false, None, |ui| {
                        ui.spacing_mut().item_spacing.y = 6.0;
                        let label = ui.label(RichText::new(t.tally_unit()).strong());
                        if fixed.is_some() {
                            ui.label(RichText::new(t.tally_unit_fixed()).small().color(weak));
                        }
                        let field = ui
                            .add(
                                crate::theme::field(ui, &mut self.unit_text)
                                    .id(Id::unique(UNIT_FIELD))
                                    .hint_text(t.tally_unit_hint())
                                    .text_color(text)
                                    .desired_width(f32::INFINITY),
                            )
                            .labelled_by(label.id);
                        crate::text_menu::show(ui, t, &field, &self.unit_text);
                        if focus == Some(UNIT_FIELD) {
                            field.request_focus();
                        }
                        // Typing again leaves the known unit picked; the
                        // kind typed may change the rule.
                        let mut changed = field.changed();
                        if changed {
                            self.picked = None;
                        }
                        if self.unit_invalid {
                            field_error(ui, t.tally_unit_fixed());
                        }
                        // A unit of the user's own takes no known one.
                        if fixed != Some(UnitKind::Typed) {
                            ui.label(RichText::new(t.tally_unit_helper()).small().color(weak));
                        }
                        let matches = self.matches();
                        if !matches.is_empty() {
                            // Suggestions that fill in the field, not a
                            // choice of their own.
                            crate::pictograms::wrapped(ui, |ui| {
                                for known in matches {
                                    let shown = tally_units::shown_unit(known.code, self.system);
                                    let chip = ui
                                        .small_button(RichText::new(&shown).color(text))
                                        .on_hover_text(kind_name(t, known.kind));
                                    if chip.clicked() {
                                        self.picked = Some(known.code);
                                        self.unit_text = shown;
                                        changed = true;
                                    }
                                }
                            });
                        }
                        if changed {
                            self.unit_changed();
                        }
                    });
                }
                // A Check field's grid shows no target (obf-1381).
                if !self.counts_sets && !self.check {
                    embossed(ui, tones, false, None, |ui| {
                        let label = ui.label(RichText::new(t.tally_target()).strong());
                        ui.horizontal(|ui| {
                            let unit = tally_units::shown_unit(&self.chosen_unit(), self.system);
                            let field = ui
                                .add(
                                    crate::theme::field(ui, &mut self.target)
                                        .id(Id::unique(TARGET_FIELD))
                                        .text_color(text)
                                        .desired_width(120.0),
                                )
                                .labelled_by(label.id);
                            crate::text_menu::show(ui, t, &field, &self.target);
                            if focus == Some(TARGET_FIELD) {
                                field.request_focus();
                            }
                            ui.label(RichText::new(unit).color(text));
                        });
                        if self.target_invalid {
                            field_error(ui, t.tally_not_a_number());
                        }
                        ui.label(RichText::new(t.tally_target_hint()).small().color(weak));
                    });
                }
                if !self.counts_sets && !self.check {
                    embossed(ui, tones, false, None, |ui| {
                        ui.label(RichText::new(t.tally_rule()).strong());
                        let options = [
                            (TallyRule::Sum, t.tally_rule_sum().to_string()),
                            (TallyRule::Max, t.tally_rule_max().to_string()),
                        ];
                        if chip_row(ui, &mut self.rule, options) {
                            self.rule_picked = true;
                        }
                    });
                }
                // A secondary state change: a row at the bottom.
                if let Some(field) = &self.field {
                    embossed(ui, tones, false, None, |ui| {
                        let (icon, label) = if field.hidden {
                            (icons::SHOW_SECRET, t.tally_show_field())
                        } else {
                            (icons::HIDE_SECRET, t.tally_hide_field())
                        };
                        if crate::alt_keys::button(ui, icon, label, text).clicked() {
                            intent = Some(FormIntent::Hide(!field.hidden));
                        }
                        ui.label(
                            RichText::new(t.tally_hide_field_detail())
                                .small()
                                .color(weak),
                        );
                    });
                }
            });
        intent
    }
}

/// One entry of a Tally: a box per Check field (#264), ticked once per
/// entry above the sets; a value per number field shown, a new entry's
/// prefilled with the field's target, so that saving the targets is one
/// click, or for a field without one with the value of the user's latest
/// entry that has one, selected as the field takes the keyboard so typing
/// replaces it (#276). A Tally that counts in sets shows each set as a row of those
/// values with "Add set" under them, which adds one that starts with the
/// values of the set before; a set after the first can be removed. Then
/// the day it counts for, today for a new one, at the same time of day;
/// and one line of text. A value left empty is none. An entry that exists
/// has Delete, which asks nothing; Ctrl+Z restores it (#268). Leaving it
/// by Esc, a click beside it or back saves a change as Save does (#275);
/// one that can't be saved, a value that is no number or a new entry left
/// empty, asks once whether to discard it. Left as it opened, targets and
/// all, it writes nothing; Cancel writes nothing either.
///
/// For a Session's pick (ADR 0029) a new entry is recorded for its
/// Occurrence instead; it counts for now, so the day does not show.
#[derive(Debug, Clone)]
pub struct EntryForm {
    pub note_id: String,
    /// The entry shown; `None` for a new one.
    pub entry: Option<TallyEntry>,
    /// The number fields shown: a set is a row across them.
    fields: Vec<TallyField>,
    /// Each set, its values as typed, in the order of the fields.
    pub sets: Vec<Vec<String>>,
    /// The sets as the page opened, to write only what changed.
    opened: Vec<Vec<String>>,
    /// Each Check field shown, whether it is ticked.
    pub checks: Vec<(TallyField, bool)>,
    /// The ticks as the page opened, to tell on leaving whether anything
    /// changed (#275).
    checks_opened: Vec<bool>,
    /// How many sets a new entry starts with (obf-1159): "Add set" shows
    /// while above 1.
    target_sets: usize,
    pub line: String,
    pub day: Day,
    day_as_opened: Day,
    pub day_text: String,
    /// Whether this Device may delete it.
    changes: bool,
    system: UnitSystem,
    /// The values that are no number, as `<set>:<field id>`.
    invalid: HashSet<String>,
    empty: bool,
    focus: Option<String>,
    /// The fields of a new entry that start with the value of the user's
    /// latest entry (#276), by id.
    from_latest: HashSet<String>,
    /// The value of one of them that took the keyboard holding that
    /// value, by its key: selected while the pointer that gave the
    /// keyboard is down, which would place the cursor.
    selecting: Option<String>,
    /// The Session and its Occurrence a new entry is recorded for.
    pick: Option<(String, Occurrence)>,
}

/// What a new entry of `tally` starts with (#276): each number field's
/// target, and for one of `fields` without, the value of the first set
/// of the latest of `mine`, the user's entries newest first, that holds
/// one; with the fields that start so.
fn start_values(
    tally: &Tally,
    fields: &[TallyField],
    mine: &[TallyEntry],
) -> (BTreeMap<String, f64>, HashSet<String>) {
    let mut values = tally.targets();
    let mut wanted: HashSet<String> = fields
        .iter()
        .filter(|f| f.target.is_none())
        .map(|f| f.id.clone())
        .collect();
    let mut latest = HashSet::new();
    for entry in mine {
        if wanted.is_empty() {
            break;
        }
        let Some(first) = tally.sets_of(entry).into_iter().next() else {
            continue;
        };
        for (id, value) in first {
            if wanted.remove(&id) {
                values.entry(id.clone()).or_insert(value);
                latest.insert(id);
            }
        }
    }
    (values, latest)
}

/// ` ×N` after a Tally's targets, its number of sets N (obf-1159), while
/// above 1; empty otherwise.
pub fn sets_times(t: &L10n, tally: &Tally) -> String {
    if tally.counts_in_sets() {
        format!(" {}", t.tally_sets_times(tally.sets as i64))
    } else {
        String::new()
    }
}

/// The key of the value of `field` in the set `set` of the entry page.
fn value_key(set: usize, field: &str) -> String {
    format!("{set}:{field}")
}

impl EntryForm {
    /// The page of `entry` of `tally`, or of a new one, on `today`,
    /// starting from `mine`, the user's entries newest first.
    pub fn new(
        tally: &Tally,
        (entry, mine): (Option<(TallyEntry, bool)>, &[TallyEntry]),
        (system, today): (UnitSystem, Day),
        wall: &WallClock,
        t: &L10n,
    ) -> EntryForm {
        let decimal = decimal_sign(t);
        let fields: Vec<TallyField> = tally.numbers().into_iter().cloned().collect();
        let mut from_latest = HashSet::new();
        let rows = match &entry {
            // As many sets as the Tally's number, each from the one
            // before, as "Add set" starts them (obf-1159).
            None => {
                let (values, latest) = start_values(tally, &fields, mine);
                from_latest = latest;
                vec![values; tally.sets.max(1)]
            }
            Some((entry, _)) => tally.sets_of(entry),
        };
        let rows = if rows.is_empty() {
            vec![BTreeMap::new()]
        } else {
            rows
        };
        let sets: Vec<Vec<String>> = rows
            .iter()
            .map(|row| {
                fields
                    .iter()
                    .map(|f| typed_value(row.get(&f.id).copied(), &f.unit, system, decimal))
                    .collect()
            })
            .collect();
        let checks: Vec<(TallyField, bool)> = tally
            .checks()
            .into_iter()
            .map(|f| {
                let on = entry
                    .as_ref()
                    .is_some_and(|(e, _)| e.values.contains_key(&f.id));
                (f.clone(), on)
            })
            .collect();
        let day = entry
            .as_ref()
            .map_or(today, |(entry, _)| Day::of(wall(entry.at)));
        EntryForm {
            note_id: tally.note_id.clone(),
            line: entry
                .as_ref()
                .map(|(e, _)| e.line.clone())
                .unwrap_or_default(),
            changes: entry.as_ref().is_some_and(|(_, changes)| *changes),
            entry: entry.map(|(e, _)| e),
            focus: fields.first().map(|f| value_key(0, &f.id)),
            fields,
            opened: sets.clone(),
            sets,
            checks_opened: checks.iter().map(|(_, on)| *on).collect(),
            checks,
            target_sets: tally.sets,
            day,
            day_as_opened: day,
            day_text: day.to_string(),
            system,
            invalid: HashSet::new(),
            empty: false,
            from_latest,
            selecting: None,
            pick: None,
        }
    }

    /// Records a new entry for the pick of `occurrence` of the Session
    /// `session`.
    pub fn for_pick(mut self, session: &str, occurrence: Occurrence) -> EntryForm {
        if self.entry.is_none() {
            self.pick = Some((session.to_string(), occurrence));
        }
        self
    }

    /// "Add set": a set that starts with the values of the set before.
    pub fn add_set(&mut self) {
        if let Some(last) = self.sets.last().cloned()
            && self.sets.len() < oldbrainfix_core::tallies::keys::MAX_SETS
        {
            self.sets.push(last);
            self.focus = self
                .fields
                .first()
                .map(|f| value_key(self.sets.len().saturating_sub(1), &f.id));
        }
    }

    /// The values of each set, `None` where empty or no number, and the
    /// values that are no number, as `<set>:<field id>`.
    fn parsed(&self) -> (Vec<BTreeMap<String, Option<f64>>>, HashSet<String>) {
        let mut parsed: Vec<BTreeMap<String, Option<f64>>> = Vec::new();
        let mut invalid = HashSet::new();
        for (i, set) in self.sets.iter().enumerate() {
            let mut row = BTreeMap::new();
            for (field, typed) in self.fields.iter().zip(set) {
                let typed = typed.trim();
                if typed.is_empty() {
                    row.insert(field.id.clone(), None);
                    continue;
                }
                let value = tally_units::parse_shown(typed, &field.unit, self.system);
                if value.is_none() {
                    invalid.insert(value_key(i, &field.id));
                }
                row.insert(field.id.clone(), value);
            }
            parsed.push(row);
        }
        (parsed, invalid)
    }

    /// A new entry with nothing in it, its values `parsed`.
    fn is_empty(&self, parsed: &[BTreeMap<String, Option<f64>>]) -> bool {
        self.entry.is_none()
            && self.line.trim().is_empty()
            && !self.checks.iter().any(|(_, on)| *on)
            && parsed.iter().all(|row| row.values().all(Option::is_none))
    }

    /// Whether the day typed is no day, or not the one shown.
    fn day_wrong(&self) -> bool {
        Day::parse(self.day_text.trim()) != Some(self.day)
    }

    /// Whether Save would save: every value a number or empty, the day a
    /// day, and a new entry not empty.
    pub fn valid(&self) -> bool {
        let (parsed, invalid) = self.parsed();
        invalid.is_empty() && !self.day_wrong() && !self.is_empty(&parsed)
    }

    /// Whether anything differs from the page as it opened (#275).
    pub fn changed(&self) -> bool {
        let typed = |sets: &[Vec<String>]| -> Vec<Vec<String>> {
            sets.iter()
                .map(|set| set.iter().map(|v| v.trim().to_string()).collect())
                .collect()
        };
        let line_opened = self.entry.as_ref().map_or("", |e| e.line.as_str());
        self.day != self.day_as_opened
            || self.day_text.trim() != self.day_as_opened.to_string()
            || self.line.trim() != line_opened.trim()
            || self
                .checks
                .iter()
                .map(|(_, on)| *on)
                .ne(self.checks_opened.iter().copied())
            || typed(&self.sets) != typed(&self.opened)
    }

    /// What leaving the page comes to (#275).
    pub fn leaving(&self) -> Leaving {
        Leaving::of(self.changed(), self.valid())
    }

    /// Says under each field what to fix, the first taking the keyboard,
    /// as Save and Keep editing do; whether anything needs fixing.
    pub fn show_what_to_fix(&mut self) -> bool {
        let (parsed, invalid) = self.parsed();
        self.empty = invalid.is_empty() && self.is_empty(&parsed);
        let day_wrong = self.day_wrong();
        // The field to fix takes the keyboard.
        let first_invalid = (0..self.sets.len()).find_map(|i| {
            self.fields
                .iter()
                .map(|f| value_key(i, &f.id))
                .find(|key| invalid.contains(key))
        });
        self.focus = first_invalid
            .or_else(|| day_wrong.then(|| DAY_FIELD.to_string()))
            .or_else(|| self.empty.then(|| LINE_FIELD.to_string()));
        self.invalid = invalid;
        self.focus.is_some()
    }

    /// Writes the entry when nothing needs fixing; whether it did.
    pub fn save(&mut self, store: &Store, wall: &WallClock) -> oldbrainfix_core::Result<bool> {
        if self.show_what_to_fix() {
            return Ok(false);
        }
        let (parsed, _) = self.parsed();
        let line = self.line.trim().to_string();
        let held = |row: &BTreeMap<String, Option<f64>>| -> BTreeMap<String, f64> {
            row.iter()
                .filter_map(|(id, value)| Some((id.clone(), (*value)?)))
                .collect()
        };
        let more: Vec<BTreeMap<String, f64>> = parsed.iter().skip(1).map(held).collect();
        let first = parsed.first().cloned().unwrap_or_default();
        let tallies = Tallies::new(store);
        let base = self.entry.as_ref().map_or_else(|| store.now(), |e| e.at);
        let at = (self.day != self.day_as_opened).then(|| moved_to(base, self.day, wall));
        match &self.entry {
            None => {
                let mut values = held(&first);
                for (field, on) in &self.checks {
                    if *on {
                        values.insert(field.id.clone(), 1.0);
                    }
                }
                let recorded = match &self.pick {
                    Some((session, occurrence)) => {
                        let sessions = Sessions::new(store);
                        let note = &self.note_id;
                        match sessions.record_sets(session, occurrence, note, &values, &more, &line)
                        {
                            // The pick changed meanwhile, such as by a
                            // sync: the entry still goes to its Tally, so
                            // nothing typed is lost.
                            Err(Error::Invalid(_)) => false,
                            done => done.map(|_| true)?,
                        }
                    }
                    None => false,
                };
                if !recorded {
                    tallies.add_with(&self.note_id, &values, &more, &line, at, |_| Ok(()))?;
                }
            }
            Some(entry) => {
                // Only those typed anew: one shown rounded stays as it is.
                let opened = self.opened.first();
                let typed = self.sets.first();
                let mut retyped: BTreeMap<String, Option<f64>> = self
                    .fields
                    .iter()
                    .enumerate()
                    .filter(|(i, _)| {
                        let now = typed.and_then(|s| s.get(*i)).map(|s| s.trim());
                        now != opened.and_then(|s| s.get(*i)).map(String::as_str)
                    })
                    .filter_map(|(_, field)| Some((field.id.clone(), *first.get(&field.id)?)))
                    .collect();
                for (field, on) in &self.checks {
                    if *on != entry.values.contains_key(&field.id) {
                        retyped.insert(field.id.clone(), on.then_some(1.0));
                    }
                }
                // The further sets as typed, while there were or are
                // several.
                let sets = (self.sets.len() > 1 || self.opened.len() > 1).then_some(&more[..]);
                tallies.edit_entry_sets(&entry.id, &retyped, sets, Some(&line), at)?;
            }
        }
        Ok(true)
    }

    fn show(&mut self, ui: &mut Ui, t: &L10n, tones: Tones) -> Option<FormIntent> {
        let text = ui.visuals().text_color();
        // Asked again past the dialog's first, sizing pass, which drops
        // it (#277).
        let focus = if ui.is_sizing_pass() {
            self.focus.clone()
        } else {
            self.focus.take()
        };
        let heading = if self.entry.is_none() {
            t.tally_new_entry()
        } else {
            t.tally_entry()
        };
        let mut intent = None;
        let system = self.system;
        let in_sets = self.target_sets > 1 || self.sets.len() > 1;
        egui::ScrollArea::vertical()
            .id_salt("tally entry")
            .auto_shrink([false, false])
            .show(ui, |ui| {
                ui.spacing_mut().item_spacing.y = 16.0;
                ui.add_space(4.0);
                intent = page_bar(ui, t, heading, self.entry.is_some() && self.changes);
                if !self.checks.is_empty() {
                    embossed(ui, tones, false, None, |ui| {
                        for (field, on) in &mut self.checks {
                            ui.checkbox(on, RichText::new(&field.name).color(text));
                        }
                    });
                }
                let mut removed = None;
                for (i, set) in self.sets.iter_mut().enumerate() {
                    if in_sets {
                        ui.horizontal(|ui| {
                            let words = t.tally_set((i as i64).saturating_add(1));
                            ui.label(RichText::new(words).strong());
                            if i > 0 {
                                let remove = t.tally_remove_set((i as i64).saturating_add(1));
                                if icon_button(ui, icons::CLOSE, &remove, text).clicked() {
                                    removed = Some(i);
                                }
                            }
                        });
                    }
                    for (field, typed) in self.fields.iter().zip(set.iter_mut()) {
                        let key = value_key(i, &field.id);
                        embossed(ui, tones, false, None, |ui| {
                            let label = ui.label(RichText::new(&field.name).strong());
                            ui.horizontal(|ui| {
                                let id = if i == 0 {
                                    Id::unique(("tally value", &field.id))
                                } else {
                                    Id::unique(("tally value", i, &field.id))
                                };
                                let edit = ui
                                    .add(
                                        crate::theme::field(ui, typed)
                                            .id(id)
                                            .text_color(text)
                                            .desired_width(120.0),
                                    )
                                    .labelled_by(label.id);
                                crate::text_menu::show(ui, t, &edit, typed);
                                if focus.as_deref() == Some(key.as_str()) {
                                    edit.request_focus();
                                }
                                // The latest value, as it opened, is
                                // selected as it takes the keyboard
                                // (#276), also against a click's cursor.
                                let as_opened = self.opened.first().and_then(|s| {
                                    let at = self.fields.iter().position(|f| f.id == field.id)?;
                                    s.get(at)
                                });
                                if i == 0
                                    && edit.gained_focus()
                                    && self.from_latest.contains(&field.id)
                                    && as_opened == Some(&*typed)
                                {
                                    self.selecting = Some(key.clone());
                                }
                                if self.selecting.as_deref() == Some(key.as_str()) {
                                    if edit.has_focus() {
                                        crate::format_bar::select(ui, id, typed, (0, typed.len()));
                                    }
                                    if !edit.has_focus() || !ui.input(|i| i.pointer.any_down()) {
                                        self.selecting = None;
                                    }
                                }
                                let unit = tally_units::shown_unit(&field.unit, system);
                                ui.label(RichText::new(unit).color(text));
                            });
                            if self.invalid.contains(&key) {
                                field_error(ui, t.tally_not_a_number());
                            }
                        });
                    }
                }
                if let Some(i) = removed {
                    self.sets.remove(i);
                }
                if self.target_sets > 1
                    && !self.fields.is_empty()
                    && design::text_button(ui, icons::ADD, t.tally_add_set()).clicked()
                {
                    self.add_set();
                }
                if self.pick.is_none() {
                    embossed(ui, tones, false, None, |ui| {
                        let label = ui.label(RichText::new(t.tally_entry_date()).strong());
                        self.day_editor(ui, t, (label.id, focus.as_deref() == Some(DAY_FIELD)));
                    });
                }
                embossed(ui, tones, false, None, |ui| {
                    let label = ui.label(RichText::new(t.tally_entry_line()).strong());
                    let field = ui
                        .add(
                            crate::theme::field(ui, &mut self.line)
                                .id(Id::unique(LINE_FIELD))
                                .text_color(text)
                                .desired_width(f32::INFINITY),
                        )
                        .labelled_by(label.id);
                    crate::text_menu::show(ui, t, &field, &self.line);
                    if focus.as_deref() == Some(LINE_FIELD) {
                        field.request_focus();
                    }
                    if self.empty {
                        field_error(ui, t.tally_entry_empty());
                    }
                });
            });
        intent
    }

    /// The day the entry counts for: a day back or on, or typed.
    fn day_editor(&mut self, ui: &mut Ui, t: &L10n, (label, focus): (Id, bool)) {
        let text = ui.visuals().text_color();
        crate::pictograms::wrapped(ui, |ui| {
            let mut moved = false;
            if icon_button(ui, icons::PREVIOUS, t.day_before(), text).clicked() {
                self.day = self.day.add_days(-1);
                moved = true;
            }
            ui.label(RichText::new(day_text(t, self.day)).strong());
            if icon_button(ui, icons::NEXT, t.day_after(), text).clicked() {
                self.day = self.day.add_days(1);
                moved = true;
            }
            if moved {
                self.day_text = self.day.to_string();
            }
            let field = ui
                .add(
                    crate::theme::field(ui, &mut self.day_text)
                        .id(Id::unique(DAY_FIELD))
                        .hint_text(t.date_hint())
                        .text_color(text)
                        .desired_width(110.0),
                )
                .labelled_by(label);
            crate::text_menu::show(ui, t, &field, &self.day_text);
            if focus {
                field.request_focus();
            }
            if field.changed()
                && let Some(day) = Day::parse(self.day_text.trim())
            {
                self.day = day;
            }
        });
        if Day::parse(self.day_text.trim()) != Some(self.day) {
            field_error(ui, t.date_invalid());
        }
    }
}
