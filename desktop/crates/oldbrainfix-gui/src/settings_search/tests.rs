use super::*;

#[test]
fn every_word_typed_is_in_the_label_or_the_detail_line_in_any_case() {
    let words = ["Start at login", "Old Brain Fix starts when you log in"];
    assert!(matches(&words, &query_of("  LOGIN ")));
    assert!(matches(&words, &query_of("start brain")));
    assert!(!matches(&words, &query_of("login quiet")));
    assert!(matches(&words, ""));
}

#[test]
fn a_matching_heading_shows_its_section_whole() {
    let shown = rows("alarms", Some("Alarms"), [&["Alarm sound"], &["Default"]]);
    assert_eq!(shown, [true, true]);
    let shown = rows("sound", Some("Alarms"), [&["Alarm sound"], &["Default"]]);
    assert_eq!(shown, [true, false]);
    let shown = rows("", None, [&["Send feedback"]]);
    assert_eq!(shown, [true]);
    let shown = rows("units", None, [&["Send feedback"]]);
    assert_eq!(shown, [false]);
}

#[test]
fn every_section_lies_in_a_group_and_an_unknown_name_in_none() {
    for (section, group) in [
        ("computer", SettingsGroup::Look),
        ("units", SettingsGroup::Look),
        ("agenda", SettingsGroup::Agenda),
        ("alarms", SettingsGroup::Agenda),
        ("nudges", SettingsGroup::Agenda),
        ("quick-capture", SettingsGroup::Capture),
        ("quick-note", SettingsGroup::Capture),
        ("capture", SettingsGroup::Capture),
        ("speech", SettingsGroup::Capture),
        ("history", SettingsGroup::Privacy),
        ("ai", SettingsGroup::Other),
        ("tips", SettingsGroup::Help),
        ("features", SettingsGroup::Help),
        ("feedback", SettingsGroup::Help),
    ] {
        assert_eq!(SettingsGroup::of_section(section), Some(group), "{section}");
    }
    assert_eq!(SettingsGroup::of_section("backups"), None);
    // The Categories left the Settings for the Finances page (obf-1283).
    assert_eq!(SettingsGroup::of_section("categories"), None);
    // Code languages left for the text format dialog (obf-1285).
    assert_eq!(SettingsGroup::of_section("grammars"), None);
}
