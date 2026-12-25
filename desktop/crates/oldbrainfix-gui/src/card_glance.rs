//! What the compact view of a card says under the Note's name of its
//! Tally or of its Session (#189, #191), as the phone's `card_glance.dart`
//! writes it.

use std::collections::{BTreeMap, HashMap};

use oldbrainfix_core::{
    Day, Occurrence, Result, Routines, Sessions, Store, Tallies, TallyField, UnitSystem, WallClock,
};

use crate::l10n::L10n;
use crate::schedule_text::{day_text, occurrence_time};
use crate::tally_view::{self, CheckGrid, CheckSummary, decimal_sign, shown_value, typed_value};

/// What the compact view of a card shows under the Note's name (#189):
/// its lines and, after the line at an index of `grids`, that Check
/// field's last three weeks (obf-1375).
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Glance {
    pub lines: Vec<String>,
    pub grids: BTreeMap<usize, CheckGrid>,
}

impl Glance {
    /// Lines alone, without a grid.
    fn of_lines(lines: Vec<String>) -> Glance {
        Glance {
            lines,
            grids: BTreeMap::new(),
        }
    }
}

/// The lines of each Note of `listed` that is a Tally or a Session, by
/// its id: a Tally's fields shown but those counting sets, each number
/// field with its total of the current bar of the Tally's bar length
/// (#264), today's for a day, and its target per bar ("Pages 30 / 50
/// pages"), a Check field with no total of a bar but its name, then
/// when it was last ticked and how often this week, month and year
/// (obf-1203) and under that its last three weeks as a grid (obf-1375),
/// of the user's own entries in a Shared
/// Area as its detailed view counts unless another choice is picked
/// (#190); else of a Session Note (#191) the next run of any of its
/// Routines neither Done nor skipped nor in a pause (obf-1378) and how
/// many runs of all of them were Done and skipped this week (#269), or
/// without a Routine how many it picks; weeks from `week_start`, 1 for Monday to 7 for Sunday
/// (obf-1376).
pub fn read(
    store: &Store,
    t: &L10n,
    wall: &WallClock,
    (system, week_start): (UnitSystem, u32),
    listed: &[String],
) -> Result<HashMap<String, Glance>> {
    let mut glances = HashMap::new();
    if listed.is_empty() {
        return Ok(glances);
    }
    let tallies = Tallies::new(store);
    let routines = Routines::new(store);
    let sessions = Sessions::new(store);
    let decimal = decimal_sign(t);
    let now = store.now();
    let today = Day::today(now, wall);
    for id in listed {
        if let Some(tally) = tallies.by_note(id)? {
            let filter = tally_view::default_filter(store, id)?;
            // Read once, only for a Tally with a Check field (obf-1203).
            let entries = if tally.checks().is_empty() {
                Vec::new()
            } else {
                tallies.entries(id, &filter)?
            };
            let mut lines = Vec::new();
            let mut grids = BTreeMap::new();
            for field in tally.counting() {
                // A Check field's grid is its view for every bar length:
                // it is in no total of a bar (obf-1375).
                if !field.check {
                    let bars = tallies.chart(id, &field.id, None, wall, &filter)?;
                    // The current bar's total (#264): today's for a day.
                    let total = bars
                        .last()
                        .filter(|b| b.start <= today && today <= b.end)
                        .and_then(|b| b.value)
                        .unwrap_or(0.0);
                    let times = tally_view::sets_times(t, &tally);
                    lines.push(field_line(t, (field, &times), total, system, decimal));
                    continue;
                }
                // Its name alone, so two Check fields are told apart.
                lines.push(field.name.clone());
                // Its last tick and counts (obf-1203).
                let summary =
                    CheckSummary::of(&tally, &field.id, &entries, (now, wall), week_start);
                lines.extend(summary.lines(t));
                // The grid under its counts (obf-1375).
                let grid = CheckGrid::of(&tally, &field.id, &entries, (now, wall), week_start);
                grids.insert(lines.len().saturating_sub(1), grid);
            }
            glances.insert(id.clone(), Glance { lines, grids });
        } else if let Some(setup) = sessions.setup_of(id)? {
            let runs = sessions.of_note(id)?;
            // Without a Routine it runs never; its count says what it is.
            if runs.is_empty() {
                glances.insert(
                    id.clone(),
                    Glance::of_lines(vec![t.session_picks(setup.count)]),
                );
                continue;
            }
            let mut next: Option<Occurrence> = None;
            let (mut done, mut skipped) = (0_i64, 0_i64);
            for run in &runs {
                let routine = &run.routine;
                let history = routines.history(routine, wall, week_start)?;
                done = done.saturating_add(history.this_week.done as i64);
                skipped = skipped.saturating_add(history.this_week.skipped as i64);
                // The Routine's own Occurrences, those Tomorrow added
                // among them (#269), without those in a pause (obf-1378).
                let upcoming = routines.next_running(routine, history.today, 64, wall)?;
                let first = upcoming
                    .into_iter()
                    .find(|o| routine.done_at(o).is_none() && routine.skipped_at(o).is_none());
                if let Some(first) = first
                    && next.is_none_or(|n| first < n)
                {
                    next = Some(first);
                }
            }
            let mut lines = Vec::new();
            if let Some(next) = next {
                let when = format!("{} {}", day_text(t, next.day), occurrence_time(t, &next));
                lines.push(t.session_card_next(&when));
            }
            lines.push(t.session_card_week(done, skipped));
            glances.insert(id.clone(), Glance::of_lines(lines));
        }
    }
    Ok(glances)
}

/// `field`'s `total` today against its target, with `times`, the
/// Tally's ` ×N` (obf-1159), after it.
fn field_line(
    t: &L10n,
    (field, times): (&TallyField, &str),
    total: f64,
    system: UnitSystem,
    decimal: &str,
) -> String {
    match field.target {
        Some(target) => {
            let target = shown_value(target, &field.unit, system, decimal);
            t.tally_card_total(
                &field.name,
                &typed_value(Some(total), &field.unit, system, decimal),
                &format!("{target}{times}"),
            )
        }
        None => t.tally_card_total_only(
            &field.name,
            &shown_value(total, &field.unit, system, decimal),
        ),
    }
}
