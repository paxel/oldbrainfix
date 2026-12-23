//! How the window writes a date in numbers (obf-1328): as the region the
//! system reports does (obf-1377), else as its language does, or in the
//! order the person chose, a setting of theirs on all of their Devices.
//! The window sets it each frame from what it read last.

use std::cell::Cell;

use chrono::{Datelike, NaiveDateTime};
use oldbrainfix_core::DateStyle;

use crate::l10n::L10n;

thread_local! {
    static STYLE: Cell<DateStyle> = const { Cell::new(DateStyle::Region) };
    static REGION: Cell<Option<DateStyle>> = const { Cell::new(None) };
}

/// Writes dates in `style` on this thread from now on.
pub fn set_style(style: DateStyle) {
    STYLE.with(|s| s.set(style));
}

/// The style dates are written in on this thread.
pub fn style() -> DateStyle {
    STYLE.with(Cell::get)
}

/// Writes dates as `region`, the ISO country code the system reports,
/// does on this thread from now on, where the person kept
/// [`DateStyle::Region`] (obf-1377): as [`region_style`] has it.
pub fn set_region(t: &L10n, region: Option<&str>) {
    REGION.with(|r| r.set(region_style(t, region)));
}

/// The fixed order `region` writes dates in
/// ([`oldbrainfix_core::date_style_of_region`]) where `t`'s language
/// writes another; `None` for the language's own, as before, so
/// `3/2/2026` stays so in the US and `2.3.2026` in Germany (obf-1377).
pub fn region_style(t: &L10n, region: Option<&str>) -> Option<DateStyle> {
    let language = match t.locale() {
        "de" => DateStyle::DayMonthYear,
        _ => DateStyle::MonthDayYear,
    };
    oldbrainfix_core::date_style_of_region(region).filter(|style| *style != language)
}

/// The fixed order dates are written in on this thread: the person's,
/// else the region's; `None` for the language's own.
fn fixed() -> Option<DateStyle> {
    match style() {
        DateStyle::Region => REGION.with(Cell::get),
        chosen => Some(chosen),
    }
}

/// The date `year`-`month`-`day` in numbers: `3/2/2026` or `2.3.2026` as
/// the language writes it, else in the chosen order or the region's.
pub fn numeric(t: &L10n, year: i64, month: u32, day: u32) -> String {
    numeric_in(fixed(), t, (year, month, day))
}

/// The date `year`-`month`-`day` in numbers in `fixed`, else as `t`'s
/// language writes it.
pub fn numeric_in(
    fixed: Option<DateStyle>,
    t: &L10n,
    (year, month, day): (i64, u32, u32),
) -> String {
    match fixed {
        Some(DateStyle::DayMonthYear) => format!("{day:02}.{month:02}.{year:04}"),
        Some(DateStyle::DayMonthYearSlashed) => format!("{day:02}/{month:02}/{year:04}"),
        Some(DateStyle::YearMonthDay) => format!("{year:04}-{month:02}-{day:02}"),
        Some(DateStyle::MonthDayYear) => format!("{month:02}/{day:02}/{year:04}"),
        Some(DateStyle::Region) | None => match t.locale() {
            "de" => format!("{day}.{month}.{year}"),
            _ => format!("{month}/{day}/{year}"),
        },
    }
}

/// `at` as a date and time where the window wrote `2026-03-02 14:05`
/// before: so as the language, else in the chosen order or the region's.
pub fn stamp(at: NaiveDateTime) -> String {
    let time = at.format("%H:%M");
    match fixed().and_then(DateStyle::pattern) {
        Some(pattern) => format!("{} {time}", at.format(pattern)),
        None => format!("{} {time}", at.format("%Y-%m-%d")),
    }
}

/// `at` as a date and time in the language's order, where the window
/// wrote the phone's `yMd` and `Hm`, else in the chosen order or the
/// region's.
pub fn when(t: &L10n, at: NaiveDateTime) -> String {
    let date = numeric(t, i64::from(at.year()), at.month(), at.day());
    format!("{date} {}", at.format("%H:%M"))
}

#[cfg(test)]
mod tests;
