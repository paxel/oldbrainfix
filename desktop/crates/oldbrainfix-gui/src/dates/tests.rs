use super::*;

#[test]
fn each_style_writes_the_date_in_its_order_and_the_language_as_before() {
    let en = L10n::new("en");
    let de = L10n::new("de");
    set_style(DateStyle::Language);
    assert_eq!(numeric(&en, 2026, 3, 2), "3/2/2026");
    assert_eq!(numeric(&de, 2026, 3, 2), "2.3.2026");
    set_style(DateStyle::DayMonthYear);
    assert_eq!(numeric(&en, 2026, 3, 2), "02.03.2026");
    set_style(DateStyle::YearMonthDay);
    assert_eq!(numeric(&de, 2026, 3, 2), "2026-03-02");
    set_style(DateStyle::MonthDayYear);
    assert_eq!(numeric(&de, 2026, 3, 2), "03/02/2026");
    set_style(DateStyle::Language);
}

#[test]
fn a_stamp_keeps_its_iso_date_as_the_language_and_follows_a_chosen_order() {
    let at = chrono::NaiveDate::from_ymd_opt(2026, 12, 15)
        .and_then(|d| d.and_hms_opt(14, 5, 0))
        .unwrap_or_default();
    set_style(DateStyle::Language);
    assert_eq!(stamp(at), "2026-12-15 14:05");
    set_style(DateStyle::DayMonthYear);
    assert_eq!(stamp(at), "15.12.2026 14:05");
    set_style(DateStyle::Language);
}
