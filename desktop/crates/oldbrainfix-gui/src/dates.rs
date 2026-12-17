//! How the window writes a date in numbers (obf-1328): as its language
//! does, or in the order the person chose, a setting of theirs on all of
//! their Devices. The window sets it each frame from what it read last.

use std::cell::Cell;

use chrono::{Datelike, NaiveDateTime};
use oldbrainfix_core::DateStyle;

use crate::l10n::L10n;

thread_local! {
    static STYLE: Cell<DateStyle> = const { Cell::new(DateStyle::Language) };
}

/// Writes dates in `style` on this thread from now on.
pub fn set_style(style: DateStyle) {
    STYLE.with(|s| s.set(style));
}

/// The style dates are written in on this thread.
pub fn style() -> DateStyle {
    STYLE.with(Cell::get)
}

/// The date `year`-`month`-`day` in numbers: `3/2/2026` or `2.3.2026` as
/// the language writes it, else in the chosen order.
pub fn numeric(t: &L10n, year: i64, month: u32, day: u32) -> String {
    match style() {
        DateStyle::Language => match t.locale() {
            "de" => format!("{day}.{month}.{year}"),
            _ => format!("{month}/{day}/{year}"),
        },
        DateStyle::DayMonthYear => format!("{day:02}.{month:02}.{year:04}"),
        DateStyle::YearMonthDay => format!("{year:04}-{month:02}-{day:02}"),
        DateStyle::MonthDayYear => format!("{month:02}/{day:02}/{year:04}"),
    }
}

/// `at` as a date and time where the window wrote `2026-03-02 14:05`
/// before: so as the language, else in the chosen order.
pub fn stamp(at: NaiveDateTime) -> String {
    let time = at.format("%H:%M");
    match style().pattern() {
        Some(pattern) => format!("{} {time}", at.format(pattern)),
        None => format!("{} {time}", at.format("%Y-%m-%d")),
    }
}

/// `at` as a date and time in the language's order, where the window
/// wrote the phone's `yMd` and `Hm`, else in the chosen order.
pub fn when(t: &L10n, at: NaiveDateTime) -> String {
    let date = numeric(t, i64::from(at.year()), at.month(), at.day());
    format!("{date} {}", at.format("%H:%M"))
}

#[cfg(test)]
mod tests;
