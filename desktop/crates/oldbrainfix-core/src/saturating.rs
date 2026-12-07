//! Date and time arithmetic that stops at the ends of chrono's range
//! instead of panicking, as the integer arithmetic saturates (the Rust
//! lint set of paxel/gates, obf-1252): `clippy::arithmetic_side_effects`
//! refuses chrono's `+`, `-` and `*`, which panic on overflow. The ends
//! lie hundreds of thousands of years away, so no real date reaches
//! them; a date read from a damaged file stops there instead of
//! stopping the app.

use chrono::{DateTime, TimeDelta, Utc};

/// `self + rhs`, at the end of the range when it overflows.
pub trait SaturatingAdd<Rhs> {
    type Output;
    fn saturating_add(self, rhs: Rhs) -> Self::Output;
}

/// `self - rhs`, at the end of the range when it overflows.
pub trait SaturatingSub<Rhs> {
    type Output;
    fn saturating_sub(self, rhs: Rhs) -> Self::Output;
}

/// `self * rhs`, at the end of the range when it overflows.
pub trait SaturatingMul<Rhs> {
    type Output;
    fn saturating_mul(self, rhs: Rhs) -> Self::Output;
}

fn end_of_time(forward: bool) -> DateTime<Utc> {
    if forward {
        DateTime::<Utc>::MAX_UTC
    } else {
        DateTime::<Utc>::MIN_UTC
    }
}

fn end_of_span(positive: bool) -> TimeDelta {
    if positive {
        TimeDelta::MAX
    } else {
        TimeDelta::MIN
    }
}

impl SaturatingAdd<TimeDelta> for DateTime<Utc> {
    type Output = DateTime<Utc>;
    fn saturating_add(self, rhs: TimeDelta) -> DateTime<Utc> {
        self.checked_add_signed(rhs)
            .unwrap_or_else(|| end_of_time(rhs >= TimeDelta::zero()))
    }
}

impl SaturatingSub<TimeDelta> for DateTime<Utc> {
    type Output = DateTime<Utc>;
    fn saturating_sub(self, rhs: TimeDelta) -> DateTime<Utc> {
        self.checked_sub_signed(rhs)
            .unwrap_or_else(|| end_of_time(rhs < TimeDelta::zero()))
    }
}

/// The span from `rhs` to `self`; every two dates of chrono's range lie
/// within a [`TimeDelta`] of each other, so it never overflows.
impl SaturatingSub<DateTime<Utc>> for DateTime<Utc> {
    type Output = TimeDelta;
    fn saturating_sub(self, rhs: DateTime<Utc>) -> TimeDelta {
        self.signed_duration_since(rhs)
    }
}

impl SaturatingAdd<TimeDelta> for TimeDelta {
    type Output = TimeDelta;
    fn saturating_add(self, rhs: TimeDelta) -> TimeDelta {
        self.checked_add(&rhs)
            .unwrap_or_else(|| end_of_span(rhs >= TimeDelta::zero()))
    }
}

impl SaturatingSub<TimeDelta> for TimeDelta {
    type Output = TimeDelta;
    fn saturating_sub(self, rhs: TimeDelta) -> TimeDelta {
        self.checked_sub(&rhs)
            .unwrap_or_else(|| end_of_span(rhs < TimeDelta::zero()))
    }
}

/// chrono's `checked_mul` refuses only what overflows its own fields, so
/// a product beyond [`TimeDelta::MAX`] is stopped here too.
impl SaturatingMul<i32> for TimeDelta {
    type Output = TimeDelta;
    fn saturating_mul(self, rhs: i32) -> TimeDelta {
        self.checked_mul(rhs)
            .filter(|d| (TimeDelta::MIN..=TimeDelta::MAX).contains(d))
            .unwrap_or_else(|| end_of_span((self >= TimeDelta::zero()) == (rhs >= 0)))
    }
}

#[cfg(test)]
mod tests;
