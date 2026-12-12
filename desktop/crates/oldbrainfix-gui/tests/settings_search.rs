//! The search at the top of the Settings dialog (#282): on their first
//! page, in place of the groups' rows (obf-1284), it lists the settings
//! of every group that hold every word typed, in any case and in the
//! language on screen, each with where it is, a whole card when its
//! heading matches, and says so when none does; a hit opens its group's
//! page there. Ctrl+F puts the cursor into it, nothing on opening; ✕ and
//! opening the Settings anew show the groups. The row "AI…" is found by
//! the words of every AI setting (#335).

// A test may panic, its helpers too (#229).
#![allow(clippy::panic)]

use egui::accesskit::Role;
use egui::{Key, Modifiers};
use egui_kittest::Harness;
use egui_kittest::kittest::{NodeT, Queryable};
use oldbrainfix_core::{DeviceSettings, Notes, SigningKey, Store};
use oldbrainfix_gui::settings_search::SettingsGroup;
use oldbrainfix_gui::{App, Page, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// A store with the Unsorted Note "Call the bank".
fn store() -> Result<Store, Box<dyn std::error::Error>> {
    let store = Store::in_memory(Box::new(chrono::Utc::now), || {
        Ok(SigningKey::from_seed([7; 32]))
    })?;
    Notes::new(&store).capture("Call the bank", None, None)?;
    Ok(store)
}

/// The window in `language` over the Unsorted list with the Settings
/// open.
fn settings(language: &str) -> Result<Harness<'static, App>, Box<dyn std::error::Error>> {
    let mut app = App::new(store()?, language);
    app.select(Selection::Unsorted);
    app.open(Page::Settings);
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 2400.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    harness.run();
    Ok(harness)
}

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label_contains(label).next().is_some()
}

/// The search field of the Settings, by the name a screen reader says.
fn field<'a>(harness: &'a Harness<'_, App>, name: &'a str) -> egui_kittest::Node<'a> {
    match harness
        .query_all_by(|n| n.role() == Role::TextInput && n.label().as_deref() == Some(name))
        .next()
    {
        Some(node) => node,
        None => panic!("no field {name}"),
    }
}

/// Types `text` into the empty search field.
fn search(harness: &mut Harness<'_, App>, text: &str) {
    let name = harness.state().t().settings_search_hint();
    field(harness, name).click();
    harness.run();
    field(harness, name).type_text(text);
    harness.run();
}

/// The label of the widget with the keyboard.
fn focused(harness: &Harness<'_, App>) -> Option<String> {
    let node = harness.query_by(|n| n.is_focused())?.accesskit_node();
    node.label()
        .or_else(|| node.placeholder().map(str::to_string))
}

/// Clicks the button `label`, the last of that name: a hit or a group's
/// row over the menu bar's.
fn press(harness: &mut Harness<'_, App>, label: &str) -> TestResult {
    harness
        .query_all_by_role_and_label(Role::Button, label)
        .last()
        .ok_or(format!("no {label}"))?
        .click_accesskit();
    harness.run();
    Ok(())
}

/// Whether the button `label` is drawn.
fn button(harness: &Harness<'_, App>, label: &str) -> bool {
    harness
        .query_all_by_role_and_label(Role::Button, label)
        .next()
        .is_some()
}

#[test]
fn the_first_page_is_a_row_per_group_each_opening_its_page() -> TestResult {
    let mut harness = settings("en")?;
    let t = *harness.state().t();
    for group in SettingsGroup::ALL {
        assert!(button(&harness, group.title(&t)), "{group:?}");
    }
    assert!(shows(&harness, "This computer, Units"));
    assert!(shows(&harness, "Alarms, Nudges, Agenda"));
    assert!(shows(&harness, "Quick capture, Quick note"));
    // Code languages left for the text format dialog (obf-1285).
    assert!(shows(&harness, "AI settings"));
    assert!(!shows(&harness, "Code languages"));
    assert!(shows(&harness, "Tips, Send feedback, Complexity"));
    // No setting itself.
    assert!(!shows(&harness, "Bigger text and icons"));
    press(&mut harness, "Privacy")?;
    assert_eq!(
        harness.state().page(),
        Some(Page::SettingsGroup(SettingsGroup::Privacy))
    );
    assert!(shows(&harness, "Show Streaks on this computer"));
    assert!(!shows(&harness, "Bigger text and icons"));
    // No search of its own.
    assert!(
        harness
            .query_all_by(|n| n.placeholder() == Some(t.settings_search_hint()))
            .next()
            .is_none()
    );
    harness.get_by_label("Back to Settings").click();
    harness.run();
    assert_eq!(harness.state().page(), Some(Page::Settings));
    Ok(())
}

#[test]
fn every_word_typed_must_be_in_a_settings_label_or_detail_line_in_any_case() -> TestResult {
    let mut harness = settings("en")?;
    assert!(shows(&harness, "belong to this computer"));
    // "login" in the label, "brain" in the detail line of one setting.
    search(&mut harness, "LOGIN Brain");
    assert!(button(&harness, "Start at login"));
    assert!(shows(&harness, "Look ▸ This computer"));
    assert!(!shows(&harness, "Bigger text and icons"));
    assert!(!shows(&harness, "Notifications on this computer"));
    assert!(!shows(&harness, "Quiet Hours"));
    assert!(!button(&harness, "Agenda and alarms"));
    // The intro line goes while a search runs.
    assert!(!shows(&harness, "belong to this computer"));
    assert!(!shows(&harness, "No setting matches"));
    Ok(())
}

#[test]
fn words_from_two_settings_find_neither_and_the_dialog_says_so() -> TestResult {
    let mut harness = settings("en")?;
    search(&mut harness, " login quiet ");
    assert!(!shows(&harness, "Start at login"));
    assert!(!shows(&harness, "Quiet Hours"));
    assert!(shows(&harness, "No setting matches “login quiet”."));
    // ✕ shows the groups again.
    harness.get_by_label("Clear search").click();
    harness.run();
    assert!(button(&harness, "Agenda and alarms"));
    assert!(shows(&harness, "belong to this computer"));
    assert!(!shows(&harness, "No setting matches"));
    Ok(())
}

#[test]
fn a_heading_that_matches_finds_its_card_whole() -> TestResult {
    let mut harness = settings("en")?;
    search(&mut harness, "nudges");
    assert!(button(&harness, "Nudge again after"));
    assert!(button(&harness, "Quiet Hours"));
    assert!(shows(&harness, "Agenda and alarms ▸ Nudges"));
    // "Nudge buttons" of the quick note holds no "nudges".
    assert!(!shows(&harness, "Nudge buttons"));
    assert!(!shows(&harness, "Start at login"));
    harness.get_by_label("Clear search").click();
    harness.run();
    // A word of one switch of the quick note: that switch.
    search(&mut harness, "nudge buttons");
    assert!(button(&harness, "Nudge buttons"));
    assert!(shows(&harness, "Capture ▸ Quick note"));
    assert!(!shows(&harness, "File into"));
    assert!(!shows(&harness, "Nudge again after"));
    Ok(())
}

#[test]
fn only_the_language_on_screen_is_searched() -> TestResult {
    let mut harness = settings("de")?;
    search(&mut harness, "login");
    assert!(shows(&harness, "Keine Einstellung passt zu „login“."));
    harness.get_by_label("Suche leeren").click();
    harness.run();
    search(&mut harness, "ANMELDEN");
    assert!(button(&harness, "Beim Anmelden starten"));
    assert!(shows(&harness, "Aussehen ▸ Dieser Computer"));
    assert!(!shows(&harness, "Ruhezeit"));
    Ok(())
}

#[test]
fn a_hit_opens_its_groups_page_where_it_switches_and_back_the_search_stays() -> TestResult {
    let mut harness = settings("en")?;
    search(&mut harness, "bigger");
    assert!(!DeviceSettings::new(harness.state().store()).fat_fingers()?);
    assert!(
        harness
            .query_all_by_role_and_label(Role::CheckBox, "Bigger text and icons")
            .next()
            .is_none()
    );
    press(&mut harness, "Bigger text and icons")?;
    assert_eq!(
        harness.state().page(),
        Some(Page::SettingsGroup(SettingsGroup::Look))
    );
    harness
        .get_by_role_and_label(Role::CheckBox, "Bigger text and icons")
        .click();
    harness.run();
    assert!(DeviceSettings::new(harness.state().store()).fat_fingers()?);
    harness.get_by_label("Back to Settings").click();
    harness.run();
    assert_eq!(harness.state().page(), Some(Page::Settings));
    assert!(button(&harness, "Bigger text and icons"));
    Ok(())
}

#[test]
fn a_hit_scrolls_its_card_into_view() -> TestResult {
    let mut app = App::new(store()?, "en");
    app.select(Selection::Unsorted);
    app.open(Page::Settings);
    // Short, so the Agenda's card lies below the page's first view.
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 700.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    harness.run();
    let t = *harness.state().t();
    let label = t.trash_done_reminder();
    search(&mut harness, "one-time reminder is done");
    press(&mut harness, label)?;
    harness.run();
    assert_eq!(
        harness.state().page(),
        Some(Page::SettingsGroup(SettingsGroup::Agenda))
    );
    let card = harness
        .query_all_by_label(label)
        .last()
        .ok_or(label)?
        .rect();
    assert!(
        card.top() >= 0.0 && card.bottom() <= 700.0,
        "{label} on the screen: {card:?}"
    );
    Ok(())
}

#[test]
fn ctrl_f_puts_the_cursor_into_the_search_and_opening_does_not() -> TestResult {
    let mut harness = settings("en")?;
    assert_eq!(focused(&harness), None);
    harness.key_press_modifiers(Modifiers::COMMAND, Key::F);
    harness.run();
    assert_eq!(focused(&harness).as_deref(), Some("Search Settings"));
    // The list beneath stays as it was, its search untouched.
    assert_eq!(harness.state().selection(), &Selection::Unsorted);
    assert_eq!(harness.state().page(), Some(Page::Settings));
    Ok(())
}

#[test]
fn the_search_stays_into_send_feedback_and_back_and_goes_when_the_settings_open_anew() -> TestResult
{
    let mut harness = settings("en")?;
    search(&mut harness, "feedback");
    assert!(shows(&harness, "Help"));
    press(&mut harness, "Send feedback")?;
    assert_eq!(
        harness.state().page(),
        Some(Page::SettingsGroup(SettingsGroup::Help))
    );
    press(&mut harness, "Send feedback")?;
    assert_eq!(harness.state().page(), Some(Page::Feedback));
    harness.get_by_label("Back to Help").click();
    harness.run();
    harness.get_by_label("Back to Settings").click();
    harness.run();
    assert_eq!(harness.state().page(), Some(Page::Settings));
    assert!(!button(&harness, "Agenda and alarms"));
    assert!(button(&harness, "Send feedback"));
    harness.key_press(Key::Escape);
    harness.run();
    assert_eq!(harness.state().page(), None);
    harness.state_mut().open(Page::Settings);
    harness.run();
    assert!(button(&harness, "Agenda and alarms"));
    assert!(!button(&harness, "Send feedback"));
    Ok(())
}

#[test]
fn the_settings_hold_no_about_and_its_words_find_none_as_it_is_under_help() -> TestResult {
    let mut harness = settings("en")?;
    assert!(shows(&harness, "Send feedback"));
    assert!(!shows(&harness, "About Old Brain Fix"));
    for words in [
        "about old brain fix",
        "third-party component",
        "source code",
    ] {
        search(&mut harness, words);
        assert!(!shows(&harness, "About Old Brain Fix"), "{words}");
    }
    Ok(())
}

#[test]
fn a_word_of_any_ai_setting_finds_the_row_that_opens_the_ai_settings() -> TestResult {
    let mut harness = settings("en")?;
    harness.state().store().set_ai_on(true)?;
    let t = *harness.state().t();
    for (word, there) in [
        ("port", t.ai_port_open()),
        ("docker", t.ai_reach_docker()),
        ("experimental", t.ai_switch()),
    ] {
        search(&mut harness, word);
        assert!(shows(&harness, t.settings_page_other()), "{word}");
        // The hit opens the page of Other features, whose row opens the
        // AI settings.
        press(&mut harness, t.ai_settings_open())?;
        assert!(shows(&harness, t.ai_settings_detail()), "{word}");
        press(&mut harness, t.ai_settings_open())?;
        assert_eq!(harness.state().page(), Some(Page::AiSettings), "{word}");
        assert!(shows(&harness, there), "{word}: {there}");
        // Back, the search still there, for the next word anew.
        harness.get_by_label("Back to Other features").click();
        harness.run();
        harness.get_by_label("Back to Settings").click();
        harness.run();
        assert_eq!(harness.state().page(), Some(Page::Settings));
        assert!(!button(&harness, "Agenda and alarms"), "{word}");
        harness.get_by_label("Clear search").click();
        harness.run();
    }
    // A word of none of them leaves the row out, so do the Ask panel's
    // provider, model and key, which its ⚙ leads to (obf-1285).
    for word in ["login", "api key", "anthropic", "tried"] {
        search(&mut harness, word);
        assert!(!button(&harness, t.ai_settings_open()), "{word}");
        harness.get_by_label("Clear search").click();
        harness.run();
    }
    Ok(())
}

#[test]
fn the_tips_card_holds_show_tips_and_show_tips_again_under_it() -> TestResult {
    let mut harness = settings("en")?;
    let exactly = |harness: &Harness<'_, App>, label: &str| {
        harness
            .query_all_by(|n| n.label().as_deref() == Some(label))
            .next()
            .map(|n| n.rect())
    };
    // Found by the switch's detail line, where it is.
    search(&mut harness, "explains buttons");
    assert!(shows(&harness, "Help ▸ Tips"));
    assert!(exactly(&harness, "Show tips").is_some());
    assert!(exactly(&harness, "Show tips again").is_none());
    assert!(!shows(&harness, "This computer"));
    press(&mut harness, "Show tips")?;
    let switch = exactly(&harness, "Show tips").ok_or("no Show tips")?;
    let again = exactly(&harness, "Show tips again").ok_or("no Show tips again")?;
    assert!(switch.max.y <= again.min.y);
    assert!(shows(&harness, "Each screen explains its buttons once."));
    Ok(())
}

#[test]
fn categories_and_payee_rules_are_found_no_more() -> TestResult {
    // They left for the Finances page (obf-1283).
    let mut harness = settings("en")?;
    for query in ["categories", "payee rules", "add category"] {
        search(&mut harness, query);
        assert!(!button(&harness, "Categories"), "{query}");
        assert!(!button(&harness, "Add category"), "{query}");
    }
    Ok(())
}
