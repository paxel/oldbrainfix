//! The Dashboard on the desktop (obf-1276): the sidebar's first row and
//! the window's start, a button for every place with the counts of what
//! waits, each leading to its place. Driven headless by egui_kittest.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing
)]

use std::sync::Arc;

use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::account_notes::AccountNotes;
use oldbrainfix_core::checklists::Checklists;
use oldbrainfix_core::logins::Logins;
use oldbrainfix_core::person_notes::PersonNotes;
use oldbrainfix_core::places::{keys as place_keys, starter_id};
use oldbrainfix_core::search::Search;
use oldbrainfix_core::tallies::Tallies;
use oldbrainfix_core::{
    ClockTime, Day, Notes, Places, Recurrence, Routines, Schedule, SigningKey, Store, parse_time,
};
use oldbrainfix_gui::app::open_note_groups;
use oldbrainfix_gui::{App, Page, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

fn store() -> Result<Store, Box<dyn std::error::Error>> {
    let now = parse_time("2026-12-11T09:00:00.000Z")?;
    let store = Store::in_memory(Box::new(move || now), || Ok(SigningKey::from_seed([5; 32])))?;
    open_note_groups(&store)?;
    Ok(store)
}

fn harness(app: App) -> Harness<'static, App> {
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

fn window(store: Store) -> Harness<'static, App> {
    let mut app = App::new(store, "en");
    app.select(Selection::Dashboard);
    harness(app)
}

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label(label).next().is_some()
}

/// Clicks the Dashboard's button named `label` (with its count, where it
/// has one), the last of that name: the sidebar's row comes first.
fn click(harness: &mut Harness<'_, App>, label: &str) {
    harness.query_all_by_label(label).last().unwrap().click();
    harness.run();
}

#[test]
fn the_window_opens_on_it_and_the_sidebar_leads_there_first() -> TestResult {
    let db = tempfile::tempdir()?;
    let path = db.path().join("oldbrainfix.db");
    let open = |path: &std::path::Path| -> Result<Store, Box<dyn std::error::Error>> {
        Ok(Store::open(path, Box::new(chrono::Utc::now), || {
            Ok(SigningKey::from_seed([3; 32]))
        })?)
    };
    let shown = Arc::new(open(&path)?);
    let own = Arc::new(open(&path)?);
    let app = App::opening(shown.clone(), "en", move || own.clone());
    assert_eq!(app.selection(), &Selection::Dashboard);
    let mut harness = harness(app);
    for _ in 0..200 {
        if shows(&harness, "Settings") {
            break;
        }
        harness.step();
    }
    for label in [
        "Agenda", "Areas", "People", "Finances", "Grooming", "Imports",
    ] {
        assert!(shows(&harness, label), "{label}");
    }
    assert!(shows(&harness, "Settings") && shows(&harness, "Profile"));
    // The sidebar's first row: above the Agenda's; the page's heading
    // has the name too, right of the sidebar.
    let sidebar_row = |harness: &Harness<'_, App>| {
        harness
            .query_all_by_label("Dashboard")
            .min_by(|a, b| a.rect().left().total_cmp(&b.rect().left()))
            .map(|node| node.rect())
    };
    let row = sidebar_row(&harness).ok_or("the sidebar's row")?;
    let agenda = harness
        .query_all_by_label("Agenda")
        .min_by(|a, b| a.rect().left().total_cmp(&b.rect().left()))
        .ok_or("the sidebar's Agenda")?
        .rect();
    assert!(row.bottom() <= agenda.top());
    harness.state_mut().select(Selection::Agenda);
    harness.run();
    // On the Agenda only the sidebar's row has the name.
    harness.get_by_label("Dashboard").click();
    harness.run();
    assert_eq!(harness.state().selection(), &Selection::Dashboard);
    Ok(())
}

#[test]
fn the_counts_say_what_is_due_today_unsorted_the_people_and_the_accounts() -> TestResult {
    let store = store()?;
    let notes = Notes::new(&store);
    notes.capture("Call the bank", None, None)?;
    let water = notes.capture("Water the plants", None, None)?;
    let rule = Recurrence::parse("FREQ=DAILY").map_err(|e| e.source)?;
    let at = [ClockTime::new(18, 0).ok_or("a time")?];
    let schedule = Schedule::new(Day::new(2026, 12, 1), &at, Some(rule)).ok_or("a schedule")?;
    Routines::new(&store).spawn(&water.id, &schedule)?;
    let anna = notes.capture("Anna", None, None)?;
    PersonNotes::new(&store).make(&anna.id)?;
    let giro = notes.capture("Giro", None, None)?;
    AccountNotes::new(&store).make(&giro.id, "EUR")?;
    let unsorted = Notes::new(&store).unsorted_count()?;
    let harness = window(store);
    assert!(shows(&harness, "Agenda, 1 due today"));
    assert!(shows(&harness, &format!("Areas, {unsorted} Unsorted")));
    assert!(shows(&harness, "People, 1 Person"));
    assert!(shows(&harness, "Finances, 1 Account"));
    Ok(())
}

#[test]
fn an_empty_count_shows_none() -> TestResult {
    let harness = window(store()?);
    for label in ["Agenda", "Areas", "People", "Finances"] {
        assert!(shows(&harness, label), "{label}");
    }
    assert!(
        harness
            .query_all_by_label_contains("due today")
            .next()
            .is_none()
    );
    Ok(())
}

#[test]
fn its_buttons_lead_to_their_places() -> TestResult {
    let mut harness = window(store()?);
    click(&mut harness, "Agenda");
    assert_eq!(harness.state().selection(), &Selection::Agenda);

    let back = |harness: &mut Harness<'_, App>| {
        harness.state_mut().select(Selection::Dashboard);
        harness.run();
    };
    back(&mut harness);
    click(&mut harness, "Areas");
    assert_eq!(harness.state().selection(), &Selection::All);

    back(&mut harness);
    click(&mut harness, "Grooming");
    assert_eq!(harness.state().selection(), &Selection::Grooming);

    back(&mut harness);
    click(&mut harness, "Settings");
    assert_eq!(harness.state().page(), Some(Page::Settings));
    harness.state_mut().close_page();
    harness.run();

    click(&mut harness, "Profile");
    assert_eq!(harness.state().page(), Some(Page::Profile));
    harness.state_mut().close_page();
    harness.run();

    // The Finances page (obf-1283).
    click(&mut harness, "Finances");
    assert_eq!(harness.state().selection(), &Selection::Finances);
    assert_eq!(harness.state().page(), None);

    // The People page (obf-1280), with or without an Area for people.
    back(&mut harness);
    click(&mut harness, "People");
    assert_eq!(harness.state().selection(), &Selection::People);
    Ok(())
}

/// Logins, Tallies, Shopping Lists and Checklists (obf-1299) count their
/// Notes and open the search of All Notes with their Kind filter typed
/// in, in the app's language.
#[test]
fn the_kind_buttons_count_and_open_the_search_filtered_to_their_kind() -> TestResult {
    let store = Arc::new(store()?);
    let notes = Notes::new(&store);
    let bank = notes.capture("Bank", None, None)?.id;
    Logins::new(&store).make(&bank)?;
    let mail = notes.capture("Mail", None, None)?.id;
    Logins::new(&store).make(&mail)?;
    let gym = notes.capture("Gym", None, None)?.id;
    Tallies::new(&store).add_field(&gym, "Reps", "reps", None, None)?;
    let trip = notes.capture("Trip\nSocks", None, None)?.id;
    Checklists::new(&store).make(&trip)?;
    notes.capture("Bank holiday", None, None)?;
    let mut app = App::new(store.clone(), "en");
    app.select(Selection::Dashboard);
    let mut harness = harness(app);
    assert!(shows(&harness, "Logins, 2 Logins"));
    assert!(shows(&harness, "Tallies, 1 Tally"));
    assert!(shows(&harness, "Checklists, 1 Checklist"));
    assert!(shows(&harness, "Shopping Lists"));
    // As many as the search lists.
    assert_eq!(Search::new(&store).notes("+kind:login", None)?.len(), 2);

    click(&mut harness, "Logins, 2 Logins");
    assert_eq!(harness.state().selection(), &Selection::All);
    assert_eq!(harness.state().query(), "+kind:login");
    let mut shown = harness.state().shown_notes();
    shown.sort();
    let mut logins = vec![bank.clone(), mail];
    logins.sort();
    assert_eq!(shown, logins);

    // With a word, the Logins holding it.
    harness.state_mut().set_query("+kind:login bank");
    harness.run();
    assert_eq!(harness.state().shown_notes(), vec![bank]);

    harness.state_mut().select(Selection::Dashboard);
    harness.run();
    click(&mut harness, "Tallies, 1 Tally");
    assert_eq!(harness.state().shown_notes(), vec![gym]);

    // In German, its words.
    let mut app = App::new(store, "de");
    app.select(Selection::Dashboard);
    let mut harness = self::harness(app);
    click(&mut harness, "Zugänge, 2 Zugänge");
    assert_eq!(harness.state().query(), "+art:zugang");
    assert_eq!(harness.state().shown_notes().len(), 2);
    Ok(())
}

/// The search's Area filter (obf-1360) knows a Starter Set Area by the
/// name the app shows in German as well as by the one stored, beside the
/// Kind filter a Kind button typed in; without its sign it is text.
#[test]
fn in_german_the_search_filters_by_an_area_named_as_shown() -> TestResult {
    let store = Arc::new(store()?);
    let places = Places::new(&store);
    places.plant_starter_set(&["household", "car"])?;
    let area = |slug: &str| starter_id(place_keys::TYPE_AREA, slug);
    let notes = Notes::new(&store);
    let home = notes.capture("Router", Some(&area("household")), None)?.id;
    Logins::new(&store).make(&home)?;
    let garage = notes.capture("Garage", Some(&area("car")), None)?.id;
    Logins::new(&store).make(&garage)?;
    let mut app = App::new(store, "de");
    app.select(Selection::Dashboard);
    let mut harness = harness(app);
    click(&mut harness, "Zugänge, 2 Zugänge");
    assert_eq!(harness.state().query(), "+art:zugang");
    let mut search = |query: &str| {
        harness.state_mut().set_query(query);
        harness.run();
        harness.state().shown_notes()
    };
    // The name shown and the one stored alike.
    for query in [
        "+art:zugang +bereich:Haushalt",
        "+kind:login +area:household",
    ] {
        assert_eq!(search(query), vec![home.clone()], "{query}");
    }
    assert_eq!(search("+art:zugang -bereich:haushalt"), vec![garage]);
    assert!(search("art:zugang").is_empty());
    Ok(())
}

#[test]
fn ask_shows_only_while_the_ai_is_on() -> TestResult {
    let store = store()?;
    let harness = window(store);
    assert!(!shows(&harness, "Ask"));
    Ok(())
}

/// The Quick section under the navigation buttons (obf-1277), the
/// Agenda's "+" once: Text opens the quick note, File holds the files
/// picked in it, Editor opens the Note dialog on an empty Unsorted Note
/// and Reminder the editor of a new Reminder. The phone's Voice, Photo,
/// Gallery and Paste have no button here, and the Agenda has no "+".
#[test]
fn the_quick_section_captures_and_sets_up_a_reminder() -> TestResult {
    let store = Arc::new(store()?);
    let dir = tempfile::tempdir()?;
    let file = dir.path().join("list.pdf");
    std::fs::write(&file, b"%PDF-1.4")?;
    let mut app = App::new(store.clone(), "en");
    app.select(Selection::Dashboard);
    app.set_files_picker(Box::new(move |_| vec![file.clone()]));
    let mut harness = harness(app);
    for label in ["Quick", "Text", "File", "Editor", "Reminder"] {
        assert!(shows(&harness, label), "{label}");
    }
    for label in ["Voice", "Photo", "Gallery", "Paste"] {
        assert!(!shows(&harness, label), "{label}");
    }

    click(&mut harness, "Text");
    assert!(harness.state().quick_note_open());
    harness.key_press(egui::Key::Escape);
    harness.run();
    assert!(!harness.state().quick_note_open());
    assert!(Notes::new(&store).all()?.is_empty());

    // The file waits in the quick note; leaving keeps it on a Note.
    click(&mut harness, "File");
    assert!(harness.state().quick_note_open());
    harness.key_press(egui::Key::Escape);
    harness.run();
    assert_eq!(Notes::new(&store).all()?.len(), 1);

    click(&mut harness, "Editor");
    assert!(harness.state().note_open());
    let id = harness
        .state()
        .selected_note()
        .ok_or("the Note")?
        .to_string();
    let made = Notes::new(&store).by_id(&id)?.ok_or("the Note")?;
    assert!(made.is_unsorted());
    assert_eq!(made.text, "");
    // Left empty, it makes nothing.
    harness.key_press(egui::Key::Escape);
    harness.run();
    assert!(!harness.state().note_open());
    assert_eq!(Notes::new(&store).all()?.len(), 1);

    click(&mut harness, "Reminder");
    let editor = harness.state().routine_editor().ok_or("the editor")?;
    assert!(editor.once());

    let mut app = App::new(store, "en");
    app.select(Selection::Agenda);
    let agenda = crate::harness(app);
    assert!(!shows(&agenda, "New Note"));
    Ok(())
}

/// The Quick section on top, the Favourites under it, the navigation
/// buttons under "Go to" last (obf-1299), without a starred Note and
/// under the starred Notes' cards.
#[test]
fn quick_comes_first_then_the_favourites_then_go_to() -> TestResult {
    let top = |harness: &Harness<'_, App>, label: &str| {
        harness
            .query_all_by_label(label)
            .last()
            .unwrap_or_else(|| panic!("no {label}"))
            .rect()
    };
    let harness = window(store()?);
    let text = top(&harness, "Text");
    let favourites = top(&harness, "Favourites");
    let go_to = top(&harness, "Go to");
    let agenda = top(&harness, "Agenda");
    assert!(text.bottom() <= favourites.top());
    assert!(favourites.bottom() <= go_to.top());
    assert!(go_to.bottom() <= agenda.top());

    let store = store()?;
    let id = Notes::new(&store)
        .capture("the kitchen tap drips", None, None)?
        .id;
    store.set_starred(&id, true)?;
    let harness = window(store);
    assert_eq!(harness.state().shown_notes(), std::slice::from_ref(&id));
    let text = top(&harness, "Text");
    let notes = top(&harness, "Notes");
    let go_to = top(&harness, "Go to");
    assert!(text.bottom() <= notes.top());
    assert!(notes.bottom() <= go_to.top());
    Ok(())
}
