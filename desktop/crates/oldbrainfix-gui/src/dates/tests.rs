use super::*;

#[test]
fn each_style_writes_the_date_in_its_order_and_the_language_as_before() {
    let en = L10n::new("en");
    let de = L10n::new("de");
    set_region(&en, None);
    set_style(DateStyle::Region);
    assert_eq!(numeric(&en, 2026, 3, 2), "3/2/2026");
    assert_eq!(numeric(&de, 2026, 3, 2), "2.3.2026");
    set_style(DateStyle::DayMonthYear);
    assert_eq!(numeric(&en, 2026, 3, 2), "02.03.2026");
    set_style(DateStyle::YearMonthDay);
    assert_eq!(numeric(&de, 2026, 3, 2), "2026-03-02");
    set_style(DateStyle::MonthDayYear);
    assert_eq!(numeric(&de, 2026, 3, 2), "03/02/2026");
    // Day first with slashes (obf-1377), in either language.
    set_style(DateStyle::DayMonthYearSlashed);
    assert_eq!(numeric(&en, 2026, 3, 2), "02/03/2026");
    assert_eq!(numeric(&de, 2026, 12, 15), "15/12/2026");
    set_style(DateStyle::Region);
}

#[test]
fn as_the_region_writes_its_order_where_the_language_writes_another() {
    let en = L10n::new("en");
    let de = L10n::new("de");
    set_style(DateStyle::Region);
    // English in Berlin writes as Germany does (obf-1377).
    set_region(&en, Some("DE"));
    assert_eq!(numeric(&en, 2026, 12, 21), "21.12.2026");
    assert_eq!(numeric(&en, 2026, 3, 2), "02.03.2026");
    // The region's order the language writes too keeps its own form.
    set_region(&en, Some("US"));
    assert_eq!(numeric(&en, 2026, 3, 2), "3/2/2026");
    set_region(&de, Some("de"));
    assert_eq!(numeric(&de, 2026, 3, 2), "2.3.2026");
    set_region(&de, Some("US"));
    assert_eq!(numeric(&de, 2026, 3, 2), "03/02/2026");
    set_region(&de, Some("SE"));
    assert_eq!(numeric(&de, 2026, 3, 2), "2026-03-02");
    // English in Britain and German in France write the day first with
    // slashes (obf-1377).
    set_region(&en, Some("GB"));
    assert_eq!(numeric(&en, 2026, 3, 2), "02/03/2026");
    assert_eq!(numeric(&en, 2026, 12, 15), "15/12/2026");
    set_region(&de, Some("FR"));
    assert_eq!(numeric(&de, 2026, 3, 2), "02/03/2026");
    // A region of no form of the app's, or none: the language decides.
    set_region(&en, Some("NL"));
    assert_eq!(numeric(&en, 2026, 3, 2), "3/2/2026");
    set_region(&en, None);
    assert_eq!(numeric(&en, 2026, 3, 2), "3/2/2026");
    // An order the person chose wins over the region's.
    set_region(&en, Some("DE"));
    set_style(DateStyle::YearMonthDay);
    assert_eq!(numeric(&en, 2026, 3, 2), "2026-03-02");
    set_style(DateStyle::Region);
    set_region(&en, None);
}

#[test]
fn a_stamp_keeps_its_iso_date_as_the_language_and_follows_a_chosen_order() {
    let at = chrono::NaiveDate::from_ymd_opt(2026, 12, 15)
        .and_then(|d| d.and_hms_opt(14, 5, 0))
        .unwrap_or_default();
    let en = L10n::new("en");
    set_region(&en, None);
    set_style(DateStyle::Region);
    assert_eq!(stamp(at), "2026-12-15 14:05");
    set_style(DateStyle::DayMonthYear);
    assert_eq!(stamp(at), "15.12.2026 14:05");
    set_style(DateStyle::Region);
    // As a region writing another order than the language (obf-1377).
    set_region(&en, Some("DE"));
    assert_eq!(stamp(at), "15.12.2026 14:05");
    set_region(&en, Some("US"));
    assert_eq!(stamp(at), "2026-12-15 14:05");
    set_region(&en, Some("IN"));
    assert_eq!(stamp(at), "15/12/2026 14:05");
    assert_eq!(when(&en, at), "15/12/2026 14:05");
    set_region(&en, None);
    set_style(DateStyle::DayMonthYearSlashed);
    assert_eq!(stamp(at), "15/12/2026 14:05");
    assert_eq!(when(&L10n::new("de"), at), "15/12/2026 14:05");
    set_style(DateStyle::Region);
}
