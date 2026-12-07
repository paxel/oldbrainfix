use super::*;

#[test]
fn dates_move_within_the_range() {
    let at = DateTime::<Utc>::UNIX_EPOCH;
    let day = TimeDelta::days(1);
    assert_eq!(at.saturating_add(day).saturating_sub(day), at);
    assert_eq!(at.saturating_add(day).saturating_sub(at), day);
    assert_eq!(day.saturating_add(day), TimeDelta::days(2));
    assert_eq!(day.saturating_sub(day), TimeDelta::zero());
    assert_eq!(day.saturating_mul(3), TimeDelta::days(3));
}

#[test]
fn overflow_stops_at_the_ends() {
    let day = TimeDelta::days(1);
    assert_eq!(
        DateTime::<Utc>::MAX_UTC.saturating_add(day),
        DateTime::<Utc>::MAX_UTC
    );
    assert_eq!(
        DateTime::<Utc>::MIN_UTC.saturating_sub(day),
        DateTime::<Utc>::MIN_UTC
    );
    assert_eq!(
        DateTime::<Utc>::MIN_UTC.saturating_add(-day),
        DateTime::<Utc>::MIN_UTC
    );
    assert_eq!(TimeDelta::MAX.saturating_add(day), TimeDelta::MAX);
    assert_eq!(TimeDelta::MIN.saturating_sub(day), TimeDelta::MIN);
    assert_eq!(TimeDelta::MAX.saturating_mul(2), TimeDelta::MAX);
    assert_eq!(TimeDelta::MAX.saturating_mul(-2), TimeDelta::MIN);
}
