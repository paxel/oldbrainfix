//! The window's frame driven headless (#145): the menu bar's File, Edit,
//! View, AI, Sync and Help, each entry reaching what it names, and the
//! Note dialog holding what its Note menu had (obf-1065); their
//! keys; the dialogs that hold the Settings and everything under Sync,
//! closed by their button, Esc and back, and back to the one they were
//! opened from; and the sidebar marking the place the list shows.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing
)]

mod rail;
use oldbrainfix_gui::app::open_note_groups;
use std::sync::{Arc, Mutex};

use egui::accesskit::{Role, Toggled};
use egui::{Key, Modifiers};
use egui_kittest::kittest::{NodeT, Queryable};
use egui_kittest::{Harness, Node};
use oldbrainfix_core::{Notes, Places, SigningKey, Store};
use oldbrainfix_gui::settings_search::SettingsGroup;
use oldbrainfix_gui::{App, Page, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// A store with the Area Household, its Topic Repairs holding "Fix the
/// tap", and the Unsorted Note "Call the bank"; the ids of Repairs and
/// of the tap's Note.
fn store() -> Result<(Store, String, String), Box<dyn std::error::Error>> {
    let store = Store::in_memory(Box::new(chrono::Utc::now), || {
        Ok(SigningKey::from_seed([7; 32]))
    })?;
    open_note_groups(&store)?;
    let places = Places::new(&store);
    let household = places.add_area("Household")?;
    let repairs = places.add_topic(&household.id, "Repairs")?;
    let notes = Notes::new(&store);
    let tap = notes.capture("Fix the tap", None, None)?;
    notes.file(&tap.id, &repairs.id)?;
    notes.capture("Call the bank", None, None)?;
    Ok((store, repairs.id, tap.id))
}

fn window(app: App) -> Harness<'static, App> {
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 900.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    harness.run();
    harness
}

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label_contains(label).next().is_some()
}

/// The last widget labelled `label`: a menu's entry, drawn over the
/// window's buttons of the same name. Since egui 0.37 a menu lies in
/// the tree under the button that opened it, ahead of the window's
/// buttons, so an entry of a menu open goes first.
fn last<'a>(harness: &'a Harness<'_, App>, label: &'a str) -> Node<'a> {
    let in_menu = |node: &Node<'_>| {
        let mut up = node.accesskit_node().parent();
        while let Some(node) = up {
            if node.role() == Role::Menu {
                return true;
            }
            up = node.parent();
        }
        false
    };
    let all: Vec<Node<'a>> = harness.get_all_by_label(label).collect();
    match all.iter().rev().find(|n| in_menu(n)).or(all.last()) {
        Some(node) => *node,
        None => panic!("no {label}"),
    }
}

/// The menu bar's `menu`, ahead of the window's buttons of the same name.
fn bar<'a>(harness: &'a Harness<'_, App>, menu: &'a str) -> Node<'a> {
    match harness.get_all_by_label(menu).next() {
        Some(node) => node,
        None => panic!("no menu {menu}"),
    }
}

/// Opens the menu bar's `menu`.
fn open(harness: &mut Harness<'_, App>, menu: &str) {
    bar(harness, menu).click();
    harness.run();
}

/// Opens the submenus of `path` in the menu open, such as "Open ▸
/// Pack…" (obf-1014), and gives its last entry's label.
fn open_path(harness: &mut Harness<'_, App>, path: &str) -> String {
    let mut parts: Vec<&str> = path.split(" ▸ ").collect();
    let entry = parts.pop().unwrap_or_default().to_string();
    for part in parts {
        last(harness, part).click();
        harness.run();
    }
    entry
}

/// Picks `entry` of the menu bar's `menu`, one step: what it asked is
/// done in that frame.
fn pick(harness: &mut Harness<'_, App>, menu: &str, entry: &str) {
    open(harness, menu);
    let entry = open_path(harness, entry);
    last(harness, &entry).click();
    harness.step();
}

/// Whether `entry` of `menu` can be picked; the menu is closed again.
fn enabled(harness: &mut Harness<'_, App>, menu: &str, entry: &str) -> bool {
    open(harness, menu);
    let entry = open_path(harness, entry);
    let on = !last(harness, &entry).accesskit_node().is_disabled();
    bar(harness, menu).click();
    harness.run();
    on
}

/// What the frame just drawn put on the clipboard.
fn copied(harness: &Harness<'_, App>) -> Vec<String> {
    harness
        .output()
        .platform_output
        .commands
        .iter()
        .filter_map(|c| match c {
            egui::OutputCommand::CopyText(text) => Some(text.clone()),
            _ => None,
        })
        .collect()
}

/// The label of the widget with the keyboard.
fn focused(harness: &Harness<'_, App>) -> Option<String> {
    let node = harness.query_by(|n| n.is_focused())?.accesskit_node();
    node.label()
        .or_else(|| node.placeholder().map(str::to_string))
}

#[test]
fn the_file_menu_reaches_new_note_quick_note_import_and_quit() -> TestResult {
    let (store, _, _) = store()?;
    let mut app = App::new(store, "en");
    app.select(Selection::Frogs);
    let mut harness = window(app);
    // New Note opens the quick note's dialog over the list (#146).
    pick(&mut harness, "File", "New Note Ctrl+N");
    harness.run();
    assert!(harness.state().quick_note_open());
    assert_eq!(harness.state().selection(), &Selection::Frogs);
    assert_eq!(focused(&harness).as_deref(), Some("Capture"));
    harness.key_press(Key::Escape);
    harness.run();
    assert!(!harness.state().quick_note_open());

    assert!(!harness.state_mut().take_quick_note());
    pick(&mut harness, "File", "Quick note");
    assert!(harness.state_mut().take_quick_note());
    assert!(!harness.state_mut().take_quick_note());

    pick(&mut harness, "File", "Import…");
    harness.run();
    assert!(shows(&harness, "A folder…"));
    assert!(shows(&harness, "Google Keep…"));
    assert!(shows(
        &harness,
        "Each Markdown, text, AsciiDoc, Org, reStructuredText or HTML file in it becomes a Note"
    ));
    harness.get_by_label("Close").click();
    harness.run();
    assert!(!shows(&harness, "A folder…"));

    // Open ▸ Pack… wants no Note (#165).
    assert!(enabled(&mut harness, "File", "Open ▸ Pack…"));
    // At most seven entries (obf-1014): Attach a file… and Save as
    // Markdown… are the Note dialog's.
    open(&mut harness, "File");
    let entries: Vec<String> = harness
        .query_all_by(|n| n.role() == egui::accesskit::Role::Button)
        .filter_map(|n| n.accesskit_node().label())
        .filter(|l| {
            [
                "New Note Ctrl+N",
                "Quick note",
                "Import…",
                "Open",
                "Export as vault…",
                "Quit",
                "Attach a file…",
                "Save as Markdown…",
            ]
            .contains(&l.as_str())
        })
        .collect();
    assert_eq!(
        entries,
        [
            "New Note Ctrl+N",
            "Quick note",
            "Import…",
            "Open",
            "Export as vault…",
            "Quit"
        ]
    );
    bar(&harness, "File").click();
    harness.run();
    assert!(!harness.state_mut().take_quit());
    pick(&mut harness, "File", "Quit");
    assert!(harness.state_mut().take_quit());
    Ok(())
}

#[test]
fn the_edit_menu_finds_opens_the_settings_and_hands_the_clipboard_to_the_field() -> TestResult {
    let (store, _, tap) = store()?;
    let mut harness = window(App::new(store, "en"));
    // Cut, Copy and Paste want a field the cursor was in: the Note
    // dialog's, under the menu bar at hand (#146). Undo wants something
    // to undo (#268).
    assert!(!enabled(&mut harness, "Edit", "Copy"));
    assert!(!enabled(&mut harness, "Edit", "Undo Ctrl+Z"));
    harness.state_mut().select_note(&tap);
    harness.run();
    harness.get_by_label("Note text").click();
    harness.run();
    harness.get_by(|n| n.is_focused()).type_text(" now");
    harness.run();
    harness.key_press_modifiers(Modifiers::COMMAND, Key::A);
    harness.run();
    // The field copies what is selected in the next frame, as Ctrl+C
    // would have it (#319).
    pick(&mut harness, "Edit", "Copy");
    harness.step();
    assert_eq!(copied(&harness), ["Fix the tap now"]);
    harness.run();
    // The cursor is back in the field.
    assert_eq!(focused(&harness).as_deref(), Some("Note text"));
    pick(&mut harness, "Edit", "Cut");
    harness.step();
    assert_eq!(copied(&harness), ["Fix the tap now"]);
    harness.run();
    let value = harness.query_by(|n| n.is_focused()).and_then(|n| n.value());
    assert_eq!(value.as_deref(), Some(""));

    // Find: over the Note its find bar (obf-1047), the Note staying;
    // without one All Notes' search on the Agenda, which has none.
    // Named Find in Note there, else Search (obf-1014, C3).
    pick(&mut harness, "Edit", "Find in Note Ctrl+F");
    harness.run();
    assert!(harness.state().note_open());
    assert_eq!(focused(&harness).as_deref(), Some("Find in this Note"));
    harness.state_mut().close_note();
    harness.run();
    pick(&mut harness, "Edit", "Search Ctrl+F");
    harness.run();
    assert_eq!(harness.state().selection(), &Selection::All);
    assert_eq!(focused(&harness).as_deref(), Some("Search all Notes"));

    pick(&mut harness, "Edit", "Settings… Ctrl+,");
    harness.run();
    assert_eq!(harness.state().page(), Some(Page::Settings));
    // Its first page, one row per group (obf-1284).
    assert!(shows(&harness, "Agenda and alarms"));
    // The list stays where it was under it.
    assert_eq!(harness.state().selection(), &Selection::All);
    Ok(())
}

#[test]
fn the_view_menu_shows_the_places_and_switches_the_cards() -> TestResult {
    let (store, _, _) = store()?;
    let mut harness = window(App::new(store, "en"));
    for (entry, place) in [
        ("Unsorted", Selection::Unsorted),
        ("All Notes", Selection::All),
        ("Frogs", Selection::Frogs),
        ("All Routines and Reminders", Selection::AllRoutines),
        ("Agenda", Selection::Agenda),
    ] {
        // Under Go to ▸ (obf-1014).
        pick(&mut harness, "View", &format!("Go to ▸ {entry}"));
        harness.run();
        assert_eq!(harness.state().selection(), &place, "{entry}");
    }
    // The Agenda has no cards to switch.
    assert!(!enabled(&mut harness, "View", "Compact views"));
    pick(&mut harness, "View", "Go to ▸ All Notes");
    harness.run();
    assert!(!harness.state().compact());
    pick(&mut harness, "View", "Compact views");
    harness.run();
    assert!(harness.state().compact());
    pick(&mut harness, "View", "Detailed views");
    harness.run();
    assert!(!harness.state().compact());
    // The theme: the system's, light or dark (#147).
    open(&mut harness, "View");
    last(&harness, "Theme").hover();
    harness.run();
    for entry in ["System", "Light", "Dark"] {
        assert!(shows(&harness, entry), "{entry}");
    }
    Ok(())
}

#[test]
fn the_menu_bar_has_no_area_or_note_menu_and_the_note_dialog_holds_its_entries() -> TestResult {
    let (store, repairs, tap) = store()?;
    let household = Places::new(&store)
        .areas()?
        .into_iter()
        .find(|a| a.name == "Household")
        .ok_or("Household")?
        .id;
    let mut harness = window(App::new(store, "en"));
    // Their entries went to the Area's band and the Note's ⋮ (obf-1065).
    let menus: Vec<String> = harness
        .query_all_by(|n| n.role() == egui::accesskit::Role::Button)
        .filter(|n| n.rect().bottom() <= bar(&harness, "File").rect().bottom())
        .filter_map(|n| n.accesskit_node().label())
        .collect();
    assert_eq!(menus, ["File", "Edit", "View", "AI", "Sync", "Help"]);

    harness.state_mut().select(Selection::Place(repairs));
    harness.state_mut().select_note(&tap);
    harness.run();
    // Save as Markdown… under Share in the dialog (obf-1014).
    rail::reveal(&mut harness, "Save as Markdown…");
    assert!(shows(&harness, "Save as Markdown…"));

    // Ctrl+M asks where, and files it there.
    press_file_into(&mut harness);
    last(&harness, "Household").click();
    harness.run();
    let filed = Notes::new(harness.state().store())
        .by_id(&tap)?
        .ok_or("the Note")?;
    assert_eq!(filed.place.as_deref(), Some(household.as_str()));

    // The History in the dialog's ⋮.
    harness.get_by_label("More for this Note").click();
    harness.run();
    last(&harness, "History").click();
    harness.run();
    assert!(shows(&harness, "Every change of this Note"));
    assert!(!shows(&harness, "Revert all changes"), "the menu closed");
    harness.key_press(Key::Escape);
    harness.run();
    assert!(harness.state().note_open());

    last(&harness, "Send to a person").click();
    harness.run();
    assert!(shows(&harness, "Send this Note"));
    harness.key_press(Key::Escape);
    harness.run();

    // Move to trash asks nothing (#268); Edit ▸ Undo brings it back.
    rail::reveal(&mut harness, "Move to trash");
    last(&harness, "Move to trash").click_accesskit();
    harness.step();
    harness.run();
    assert!(!shows(&harness, "Move this Note to the trash?"));
    let trashed = |h: &Harness<'_, App>| -> Result<bool, Box<dyn std::error::Error>> {
        Ok(Notes::new(h.state().store())
            .by_id(&tap)?
            .ok_or("the Note")?
            .is_trashed())
    };
    assert!(trashed(&harness)?);
    pick(&mut harness, "Edit", "Undo Ctrl+Z");
    harness.run();
    assert!(!trashed(&harness)?);
    Ok(())
}

#[test]
fn the_note_dialog_names_move_to_trash_as_the_phone_does_and_moves_the_open_note() -> TestResult {
    // #329: the phone's words in both languages, no Delete.
    for (language, entry, delete) in [
        ("en", "Move to trash", "Delete"),
        ("de", "In den Papierkorb", "Löschen"),
    ] {
        let (store, _, tap) = store()?;
        let mut harness = window(App::new(store, language));
        harness.state_mut().select_note(&tap);
        harness.run();
        assert!(harness.query_by_label(delete).is_none(), "{language}");
        rail::reveal(&mut harness, entry);
        last(&harness, entry).click_accesskit();
        harness.run();
        let note = Notes::new(harness.state().store())
            .by_id(&tap)?
            .ok_or("the Note")?;
        assert!(note.is_trashed(), "{language}");
    }
    Ok(())
}

#[test]
fn the_sync_menu_opens_its_dialogs() -> TestResult {
    let (store, _, _) = store()?;
    let mut app = App::new(store, "en");
    app.set_sync_host(
        Some(std::net::IpAddr::V4(std::net::Ipv4Addr::LOCALHOST)),
        "Desk",
    );
    let mut harness = window(app);
    for (entry, page) in [
        ("Sync now", Page::Sync),
        ("Pair a Device", Page::Pair),
        ("People", Page::People),
        ("Profile", Page::Profile),
        ("Backups…", Page::Backups),
    ] {
        pick(&mut harness, "Sync", entry);
        harness.step();
        assert_eq!(harness.state().page(), Some(page), "{entry}");
        // The list stays as it was under it.
        assert_eq!(harness.state().selection(), &Selection::Agenda);
        harness.key_press(Key::Escape);
        harness.step();
        harness.step();
        assert_eq!(harness.state().page(), None, "{entry}");
    }
    // Pair a Device takes the other Device's code; Sync lists the paired.
    pick(&mut harness, "Sync", "Pair a Device");
    harness.step();
    harness.step();
    assert!(shows(&harness, "Sync with this code"));
    assert!(!shows(&harness, "Paired Devices"));
    assert!(harness.state().sync_host().hosting());
    harness.key_press(Key::Escape);
    harness.step();
    assert!(!harness.state().sync_host().hosting());
    pick(&mut harness, "Sync", "Sync now");
    harness.step();
    harness.step();
    assert!(shows(&harness, "Paired Devices"));
    assert!(!shows(&harness, "Sync with this code"));
    // The Import left the Sync dialog for the File menu.
    assert!(!shows(&harness, "A folder…"));
    Ok(())
}

#[test]
fn the_help_menu_opens_the_guide_in_the_browser_and_about() -> TestResult {
    let (store, _, _) = store()?;
    let mut app = App::new(store, "de");
    let opened = Arc::new(Mutex::new(Vec::new()));
    let kept = opened.clone();
    app.set_url_opener(Box::new(move |url| {
        if let Ok(mut kept) = kept.lock() {
            kept.push(url.to_string());
        }
    }));
    let mut harness = window(app);
    pick(&mut harness, "Hilfe", "Anleitung");
    assert_eq!(
        *opened.lock().map_err(|e| e.to_string())?,
        ["https://paxel.github.io/oldbrainfix/de/guide/desktop-app.html"]
    );
    pick(&mut harness, "Hilfe", "Über Old Brain Fix");
    harness.run();
    assert_eq!(harness.state().page(), Some(Page::About));
    assert!(shows(&harness, "Open-Source-Lizenzen"));
    Ok(())
}

#[test]
fn the_keys_open_what_their_entries_open() -> TestResult {
    let (store, repairs, tap) = store()?;
    let mut app = App::new(store, "en");
    app.select(Selection::Trash);
    let mut harness = window(app);
    let press = |harness: &mut Harness<'_, App>, key| {
        harness.key_press_modifiers(Modifiers::COMMAND, key);
        harness.run();
    };
    press(&mut harness, Key::N);
    assert!(harness.state().quick_note_open());
    assert_eq!(focused(&harness).as_deref(), Some("Capture"));
    // The keys rest over the quick note's dialog.
    press(&mut harness, Key::F);
    assert_eq!(harness.state().selection(), &Selection::Trash);
    assert_eq!(focused(&harness).as_deref(), Some("Capture"));
    harness.key_press(Key::Escape);
    harness.run();
    // The Trash has a search of its own (#274).
    press(&mut harness, Key::F);
    assert_eq!(harness.state().selection(), &Selection::Trash);
    assert_eq!(focused(&harness).as_deref(), Some("Search the Trash"));
    // Ctrl+M wants a Note.
    press(&mut harness, Key::M);
    assert!(!shows(&harness, "Cancel"));
    harness.state_mut().select(Selection::Place(repairs));
    harness.state_mut().select_note(&tap);
    harness.run();
    press(&mut harness, Key::M);
    assert!(shows(&harness, "Cancel"));
    assert_eq!(harness.get_all_by_label("Household").count(), 2);
    harness.get_by_label("Cancel").click();
    harness.run();
    press(&mut harness, Key::Comma);
    assert_eq!(harness.state().page(), Some(Page::Settings));
    Ok(())
}

#[test]
fn a_dialog_closes_by_its_button_esc_and_back_and_leads_back_to_the_one_it_came_from() -> TestResult
{
    let (store, _, _) = store()?;
    let mut app = App::new(store, "en");
    app.open(Page::Settings);
    let mut harness = window(app);
    harness.get_by_label("Close Settings").click();
    harness.run();
    assert_eq!(harness.state().page(), None);

    harness.state_mut().open(Page::Settings);
    harness.run();
    harness.key_press(Key::Escape);
    harness.run();
    assert_eq!(harness.state().page(), None);

    // Send feedback from the Settings, the licences from About under
    // Help (#325); back leads through them, by the button and by Alt+Left.
    harness.state_mut().open(Page::Settings);
    harness.run();
    assert!(harness.query_by_label("Back to Settings").is_none());
    // On the page of Help (obf-1284).
    harness
        .query_all_by_label("Help")
        .last()
        .ok_or("the row of Help")?
        .click_accesskit();
    harness.run();
    assert_eq!(
        harness.state().page(),
        Some(Page::SettingsGroup(SettingsGroup::Help))
    );
    harness.get_by_label("Send feedback").click_accesskit();
    harness.run();
    assert_eq!(harness.state().page(), Some(Page::Feedback));
    harness.get_by_label("Back to Help").click();
    harness.run();
    assert_eq!(
        harness.state().page(),
        Some(Page::SettingsGroup(SettingsGroup::Help))
    );
    harness.get_by_label("Back to Settings").click();
    harness.run();
    assert_eq!(harness.state().page(), Some(Page::Settings));
    harness.key_press_modifiers(Modifiers::ALT, Key::ArrowLeft);
    harness.run();
    assert_eq!(harness.state().page(), None);
    pick(&mut harness, "Help", "About Old Brain Fix");
    harness.run();
    assert_eq!(harness.state().page(), Some(Page::About));
    assert!(harness.query_by_label("Back to Settings").is_none());
    harness.get_by_label("Open-source licenses").click();
    harness.run();
    assert_eq!(harness.state().page(), Some(Page::Licences));
    harness.get_by_label("Back to About Old Brain Fix").click();
    harness.run();
    assert_eq!(harness.state().page(), Some(Page::About));
    harness.key_press_modifiers(Modifiers::ALT, Key::ArrowLeft);
    harness.run();
    assert_eq!(harness.state().page(), None);
    // The list did not move meanwhile.
    assert_eq!(harness.state().selection(), &Selection::Agenda);
    assert!(!harness.state().can_go_back());
    Ok(())
}

#[test]
fn the_sidebar_marks_the_place_shown() -> TestResult {
    let (store, _, _) = store()?;
    let mut harness = window(App::new(store, "en"));
    // The heading of a list names it too, unmarked.
    let marked = |harness: &Harness<'_, App>, label: &str| {
        harness
            .get_all_by_label(label)
            .any(|n| n.accesskit_node().toggled() == Some(Toggled::True))
    };
    assert!(marked(&harness, "Agenda"));
    for place in [
        "Unsorted 1",
        "All Notes",
        "Frogs",
        "Household",
        "Repairs",
        "Trash",
    ] {
        // The sidebar's, first: a Topic also stands over its Area's
        // Notes (obf-1317).
        harness.get_all_by_label(place).next().ok_or(place)?.click();
        harness.run();
        assert!(marked(&harness, place), "{place}");
        assert!(!marked(&harness, "Agenda"), "{place}");
    }
    // The sidebar's order (#145).
    let top = |label: &str| harness.get_by_label(label).rect().top();
    let order = [
        top("Agenda"),
        top("Unsorted 1"),
        top("All Notes"),
        top("Frogs"),
        top("Household"),
        top("Repairs"),
    ];
    let mut sorted = order;
    sorted.sort_by(f32::total_cmp);
    assert_eq!(order, sorted);
    Ok(())
}

#[test]
fn ctrl_z_in_a_field_is_the_fields_and_outside_one_undoes_the_last_delete() -> TestResult {
    let (store, _, tap) = store()?;
    let bank = Notes::new(&store)
        .all()?
        .into_iter()
        .find(|n| n.text == "Call the bank")
        .ok_or("the bank")?
        .id;
    let mut harness = window(App::new(store, "en"));
    let trashed = |h: &Harness<'_, App>| -> Result<bool, Box<dyn std::error::Error>> {
        Ok(Notes::new(h.state().store())
            .by_id(&tap)?
            .ok_or("the Note")?
            .is_trashed())
    };
    harness.state_mut().select_note(&tap);
    harness.run();
    trash_open(&mut harness);
    assert!(trashed(&harness)?);
    // Typing in another Note, Ctrl+Z takes back what was typed.
    harness.state_mut().select_note(&bank);
    harness.run();
    harness.get_by_label("Note text").click();
    harness.run();
    harness.get_by(|n| n.is_focused()).type_text(" now");
    harness.run();
    harness.key_press_modifiers(Modifiers::COMMAND, Key::Z);
    harness.run();
    assert!(trashed(&harness)?);
    assert_eq!(focused(&harness).as_deref(), Some("Note text"));
    // Over the list it brings the Note back; Ctrl+Shift+Z does not.
    for _ in 0..2 {
        harness.key_press(Key::Escape);
        harness.run();
    }
    assert!(harness.state().selected_note().is_none());
    harness.key_press_modifiers(Modifiers::COMMAND | Modifiers::SHIFT, Key::Z);
    harness.run();
    assert!(trashed(&harness)?);
    harness.key_press_modifiers(Modifiers::COMMAND, Key::Z);
    harness.run();
    assert!(!trashed(&harness)?);
    Ok(())
}

#[test]
fn an_undo_with_nothing_left_does_nothing_and_filing_from_unsorted_goes_back() -> TestResult {
    let (store, _, tap) = store()?;
    let bank = Notes::new(&store)
        .all()?
        .into_iter()
        .find(|n| n.text == "Call the bank")
        .ok_or("the bank")?
        .id;
    let mut harness = window(App::new(store, "en"));
    let trashed = |h: &Harness<'_, App>| -> Result<bool, Box<dyn std::error::Error>> {
        Ok(Notes::new(h.state().store())
            .by_id(&tap)?
            .ok_or("the Note")?
            .is_trashed())
    };
    // Restored from its dialog first, the undo finds nothing to bring back.
    harness.state_mut().select_note(&tap);
    harness.run();
    trash_open(&mut harness);
    harness.get_by_label("Restore").click_accesskit();
    harness.run();
    assert!(!trashed(&harness)?);
    harness.key_press_modifiers(Modifiers::COMMAND, Key::Z);
    harness.run();
    assert_eq!(harness.state().error(), None);
    assert!(!trashed(&harness)?);
    assert!(!enabled(&mut harness, "Edit", "Undo Ctrl+Z"));

    // A Note filed from Unsorted goes back to Unsorted; the delete before
    // it is not undone with it.
    trash_open(&mut harness);
    assert!(trashed(&harness)?);
    harness.state_mut().select_note(&bank);
    harness.run();
    press_file_into(&mut harness);
    last(&harness, "Household").click();
    harness.run();
    let place = |h: &Harness<'_, App>| -> Result<Option<String>, Box<dyn std::error::Error>> {
        Ok(Notes::new(h.state().store())
            .by_id(&bank)?
            .ok_or("the bank")?
            .place)
    };
    assert!(place(&harness)?.is_some());
    assert!(enabled(&mut harness, "Edit", "Undo Ctrl+Z"));
    harness.key_press_modifiers(Modifiers::COMMAND, Key::Z);
    harness.run();
    assert_eq!(harness.state().error(), None);
    assert_eq!(place(&harness)?, None);
    let unsorted: Vec<String> = Notes::new(harness.state().store())
        .unsorted()?
        .into_iter()
        .map(|n| n.id)
        .collect();
    assert_eq!(unsorted, [bank]);
    assert!(trashed(&harness)?);
    assert!(!enabled(&mut harness, "Edit", "Undo Ctrl+Z"));
    Ok(())
}

/// The Note dialog's Move to trash, for the Note open.
fn trash_open(harness: &mut Harness<'_, App>) {
    rail::reveal(harness, "Move to trash");
    last(harness, "Move to trash").click_accesskit();
    harness.step();
    harness.run();
}

/// Ctrl+M: File into… for the Note in the Note dialog.
fn press_file_into(harness: &mut Harness<'_, App>) {
    harness.key_press_modifiers(Modifiers::COMMAND, Key::M);
    harness.run();
}
