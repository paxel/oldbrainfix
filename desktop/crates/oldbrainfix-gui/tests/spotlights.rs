//! The tips that explain each screen (obf-1043), driven headless by
//! egui_kittest with the tours switched on, as only the desktop binary
//! does: which tips are due, a Device updated from 0.6.1 counting what it
//! had as shown while 0.7.0's tips stay due, each tip marked before it
//! shows, Next chaining, Skip, Esc and a click beside the card ending the
//! tour and counting the rest as shown, a tip whose element is not on the
//! screen staying due, Show tips again bringing them back, the card's
//! place, and the guide's frames marking every tip; "Show tips" off
//! showing none and marking none, and No more tips switching it off at
//! once (obf-1060); a tip following its element, closing once it is not
//! drawn with the rest still due, the Agenda's tour waiting for its first
//! read, and the tips of what 1.0.0 added (obf-1214).

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing
)]

use std::sync::mpsc::channel;
use std::sync::{Arc, Mutex};
use std::time::Duration;

use chrono::{DateTime, NaiveDateTime, Utc};
use egui::accesskit::Role;
use egui::{Key, Modifiers, Pos2, Rect, Vec2};
use egui_kittest::Harness;
use egui_kittest::kittest::NodeT;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::logins::Logins;
use oldbrainfix_core::relations::{Relations, kinds};
use oldbrainfix_core::{
    DeviceSettings, Notes, PersonSettings, Places, SigningKey, Store, parse_time,
};
use oldbrainfix_gui::settings_search::SettingsGroup;
use oldbrainfix_gui::spotlight::{self, BEFORE_070, MANIFEST};
use oldbrainfix_gui::{App, Page, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

fn utc(at: DateTime<Utc>) -> NaiveDateTime {
    at.naive_utc()
}

fn store() -> Result<Arc<Store>, Box<dyn std::error::Error>> {
    let now = parse_time("2026-10-26T08:30:00.000Z")?;
    let store = Store::in_memory(Box::new(move || now), || {
        Ok(SigningKey::from_seed([43; 32]))
    })?;
    Ok(Arc::new(store))
}

/// The ids of `screen`'s tips not shown yet.
fn due(store: &Store, screen: &str) -> Result<Vec<&'static str>, Box<dyn std::error::Error>> {
    let seen = spotlight::seen(store, screen)?;
    Ok(spotlight::due(&seen, spotlight::tips(screen))
        .into_iter()
        .map(|tip| tip.id)
        .collect())
}

/// The window over `store` on `selection`, its tours on and every tip
/// due, as on a fresh Device.
fn window(
    store: &Arc<Store>,
    selection: Selection,
) -> Result<Harness<'static, App>, Box<dyn std::error::Error>> {
    let mut app = App::new(store.clone(), "en");
    app.set_wall_clock(Arc::new(utc));
    app.select(selection);
    app.set_spotlights(true)?;
    spotlight::show_again(store)?;
    Ok(shown(app))
}

/// `app` in a window of 1280 by 800, drawn.
fn shown(app: App) -> Harness<'static, App> {
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 800.0))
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

/// Whether the Settings' switch "Show tips" shows ticked.
fn switch_on(harness: &Harness<'_, App>) -> Result<bool, Box<dyn std::error::Error>> {
    let switch = harness
        .query_all_by_role_and_label(Role::CheckBox, "Show tips")
        .next()
        .ok_or("no Show tips")?;
    Ok(switch.accesskit_node().toggled() == Some(egui::accesskit::Toggled::True))
}

/// Whether a Label says `text` (egui gives a Label its text as the
/// value).
fn says(harness: &Harness<'_, App>, text: &str) -> bool {
    harness.query_all_by_value(text).next().is_some()
}

fn click(harness: &mut Harness<'_, App>, label: &str) -> TestResult {
    harness
        .get_all_by_role_and_label(Role::Button, label)
        .last()
        .ok_or(format!("no {label}"))?
        .click();
    harness.run();
    Ok(())
}

/// A screen reader's click on the button `label`: one below the fold of
/// the Settings, such as Show tips again under This computer's rows
/// (obf-1143), which a pointer would miss.
fn press(harness: &mut Harness<'_, App>, label: &str) -> TestResult {
    harness
        .get_all_by_role_and_label(Role::Button, label)
        .last()
        .ok_or(format!("no {label}"))?
        .click_accesskit();
    harness.run();
    Ok(())
}

/// A click at `at`, away from every button.
fn click_at(harness: &mut Harness<'_, App>, at: Pos2) {
    harness.hover_at(at);
    harness.step();
    harness.drag_at(at);
    harness.step();
    harness.drop_at(at);
    harness.run();
}

#[test]
fn due_tips_are_those_not_shown_in_the_manifests_order() {
    let tips = spotlight::tips(spotlight::AGENDA);
    let all: Vec<&str> = spotlight::due("", tips).iter().map(|t| t.id).collect();
    assert_eq!(all.first(), Some(&"agenda-places"));
    assert_eq!(all.len(), tips.len());
    let rest: Vec<&str> = spotlight::due("agenda-places, agenda-back", tips)
        .iter()
        .map(|t| t.id)
        .collect();
    assert!(!rest.contains(&"agenda-places") && !rest.contains(&"agenda-back"));
    assert_eq!(rest.first(), Some(&"agenda-all-routines"));
    assert!(spotlight::tips("no such screen").is_empty());
}

#[test]
fn every_tip_id_is_unique_and_every_frozen_one_is_in_its_manifest() {
    for screen in MANIFEST {
        let mut ids: Vec<&str> = screen.tips.iter().map(|t| t.id).collect();
        ids.sort_unstable();
        ids.dedup();
        assert_eq!(ids.len(), screen.tips.len(), "{}", screen.id);
    }
    // The capture "+" left the Agenda for the Dashboard (obf-1277), and
    // its tip with it.
    let gone = ["agenda-add"];
    for (screen, frozen) in BEFORE_070 {
        let tips = spotlight::tips(screen);
        for id in frozen.iter().filter(|id| !gone.contains(id)) {
            assert!(tips.iter().any(|t| t.id == *id), "{screen}: {id}");
        }
    }
}

#[test]
fn an_updated_device_counts_what_it_had_as_shown_and_keeps_the_new_tips() -> TestResult {
    let store = store()?;
    assert!(spotlight::seed(&store, false)?);
    // 1.0.0's tips stay due too (obf-1214), and 1.2.1's folds of the
    // Agenda's days (obf-1305).
    assert_eq!(
        due(&store, spotlight::AGENDA)?,
        ["agenda-quiet", "agenda-fold"]
    );
    assert_eq!(due(&store, spotlight::QUICK_NOTE)?, ["quick-more"]);
    assert_eq!(
        due(&store, spotlight::NOTE_DIALOG)?,
        [
            "note-code-language",
            "note-turn",
            "note-remind",
            "note-linked-from",
            "note-favourite",
            "note-format-bar",
            "note-login-password",
            "note-login-code",
            "note-outline",
            "note-replace",
            "note-show-formatted",
            "note-rich-paste",
            "note-split",
            "note-section-more",
            "note-relate",
            "note-make-login",
            "note-parts",
            "note-read-pages",
            "note-person",
            "note-person-birthday",
            "note-person-vcards",
            "note-person-bank-accounts",
            "note-account",
            "note-import-statement"
        ]
    );
    assert_eq!(
        due(&store, spotlight::ROUTINE_EDITOR)?,
        [
            "routine-heads-ups",
            "routine-ring",
            "routine-own-sound",
            "routine-pause"
        ]
    );
    assert_eq!(
        due(&store, spotlight::SETTINGS)?,
        [
            "settings-show-tips",
            "settings-tips-switch",
            "settings-date-style",
            "settings-snooze-level",
            "settings-first-day",
            "settings-pictograms"
        ]
    );
    // Code languages left the Settings for their own page (obf-1285),
    // their tip with them.
    assert_eq!(
        due(&store, spotlight::CODE_LANGUAGES)?,
        ["settings-grammar"]
    );
    // 1.2.0's Finances page (obf-1283), and its Categories, whose tip
    // left the Settings with them.
    assert_eq!(
        due(&store, spotlight::FINANCES)?,
        [
            "finances-actions",
            "settings-categories",
            "finances-add-card"
        ]
    );
    // obf-1065's ⋮ of an Area or a Topic came after.
    assert_eq!(
        due(&store, spotlight::LIST)?,
        ["list-place-more", "list-selection", "attachment-menu"]
    );
    assert_eq!(
        due(&store, spotlight::UNSORTED)?,
        ["unsorted-selection", "attachment-menu"]
    );
    // 1.1.0's tip of the calendar file (obf-1248).
    assert_eq!(
        due(&store, spotlight::ALL_ROUTINES)?,
        ["all-routines-export"]
    );
    // 1.1.0's tips of the Ask panel's model box (obf-1249) and New chat
    // (obf-1232), 1.2.0's of Review of what Ask changed (obf-1288), and
    // 1.3.0's of the phone's Ask widget (obf-1337).
    assert_eq!(
        due(&store, spotlight::ASK)?,
        [
            "ask-model",
            "ask-new-chat",
            "ask-review",
            "ask-side-by-side",
            "ask-widget"
        ]
    );
    // 1.1.0's tip of Grooming's empty Areas and Topics (obf-1250), and
    // 1.2.0's of its Persons that are one (obf-1282).
    assert_eq!(
        due(&store, spotlight::GROOMING)?,
        ["grooming-empty-places", "grooming-same-person"]
    );
    // 1.1.0's tips of apps nearby and an app's first AXT file (obf-1033).
    // 1.3.0's tip of the Mailbox (obf-1323).
    assert_eq!(
        due(&store, spotlight::IMPORTS)?,
        ["imports-nearby", "imports-mail"]
    );
    assert_eq!(due(&store, spotlight::AXT)?, ["axt-remember"]);
    // 1.2.0's tip of the paired Devices' Sync now (obf-1298).
    assert_eq!(due(&store, spotlight::SYNC)?, ["sync-now"]);
    // 1.3.0's tip of Pause and Resume on the page Running (obf-1325).
    assert_eq!(due(&store, spotlight::RUNNING)?, ["running-pause"]);
    // 1.3.3's emoji as the icon of an Area or a Topic (obf-1426).
    assert_eq!(due(&store, spotlight::AREA_LOOK)?, ["own-emoji"]);
    assert_eq!(due(&store, spotlight::BACKUPS)?, ["backups-pin"]);
    // 1.2.0's tips of the Dashboard (obf-1276), its Kind buttons
    // (obf-1299), its Quick section (obf-1277) and its Favourites
    // (obf-1278); 1.3.0's of the phone's place widget (obf-1329).
    assert_eq!(
        due(&store, spotlight::DASHBOARD)?,
        [
            "dashboard-buttons",
            "dashboard-kinds",
            "dashboard-quick",
            "dashboard-favourites",
            "dashboard-place-widget"
        ]
    );
    // Once only.
    spotlight::show_again(&store)?;
    assert!(!spotlight::seed(&store, false)?);
    assert_eq!(
        due(&store, spotlight::AGENDA)?.len(),
        spotlight::tips(spotlight::AGENDA).len()
    );
    Ok(())
}

#[test]
fn a_fresh_device_gets_every_tip() -> TestResult {
    let store = store()?;
    assert!(spotlight::seed(&store, true)?);
    assert_eq!(
        store.local_setting(spotlight::STARTED)?.as_deref(),
        Some("1")
    );
    for screen in MANIFEST {
        assert_eq!(due(&store, screen.id)?.len(), screen.tips.len());
    }
    Ok(())
}

#[test]
fn the_guide_frames_mark_every_tip_and_show_tips_again_brings_them_back() -> TestResult {
    let store = store()?;
    spotlight::seed(&store, true)?;
    spotlight::mark_all_seen(&store)?;
    for screen in MANIFEST {
        assert!(due(&store, screen.id)?.is_empty(), "{}", screen.id);
    }
    spotlight::show_again(&store)?;
    for screen in MANIFEST {
        assert_eq!(due(&store, screen.id)?.len(), screen.tips.len());
    }
    assert!(store.local_setting(spotlight::STARTED)?.is_some());
    Ok(())
}

#[test]
fn the_card_stays_inside_the_window_and_off_what_it_explains() {
    let screen = Rect::from_min_size(Pos2::ZERO, Vec2::new(1280.0, 800.0));
    let size = Vec2::new(400.0, 120.0);
    let targets = [
        // A "+" at the top right, an arrow at the top left.
        Rect::from_min_size(Pos2::new(1240.0, 40.0), Vec2::splat(24.0)),
        Rect::from_min_size(Pos2::new(0.0, 0.0), Vec2::splat(24.0)),
        // A button near the bottom, past the edge.
        Rect::from_min_size(Pos2::new(600.0, 790.0), Vec2::new(80.0, 30.0)),
        // The sidebar, as high as the window.
        Rect::from_min_size(Pos2::new(0.0, 30.0), Vec2::new(260.0, 770.0)),
        // A panel in the middle.
        Rect::from_center_size(screen.center(), Vec2::new(600.0, 300.0)),
    ];
    for target in targets {
        let card = spotlight::card_rect(target, screen, size);
        assert!(
            screen.shrink(spotlight::MARGIN).contains_rect(card),
            "{target:?} {card:?}"
        );
        assert!(!card.intersects(target), "{target:?} {card:?}");
        assert!(card.width() <= spotlight::CARD_WIDTH);
    }
    // A window too small for anything beside it: inside it all the same.
    let small = Rect::from_min_size(Pos2::ZERO, Vec2::new(300.0, 200.0));
    let card = spotlight::card_rect(small.shrink(10.0), small, size);
    assert!(small.contains_rect(card));
}

#[test]
fn the_window_shows_no_tip_unless_they_are_switched_on() -> TestResult {
    let store = store()?;
    spotlight::show_again(&store)?;
    let mut app = App::new(store.clone(), "en");
    app.set_wall_clock(Arc::new(utc));
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 800.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    harness.run();
    assert_eq!(harness.state().spotlight_showing(), None);
    assert!(store.local_setting(spotlight::STARTED)?.is_none());
    Ok(())
}

#[test]
fn the_agendas_tour_marks_each_tip_before_it_shows_and_next_chains() -> TestResult {
    let store = store()?;
    let mut harness = window(&store, Selection::Agenda)?;
    assert_eq!(harness.state().spotlight_showing(), Some("agenda-places"));
    assert!(says(
        &harness,
        "Unsorted, All Notes and your Areas with their Topics are here."
    ));
    assert!(!due(&store, spotlight::AGENDA)?.contains(&"agenda-places"));
    assert!(due(&store, spotlight::AGENDA)?.contains(&"agenda-back"));

    click(&mut harness, "Next")?;
    assert_eq!(harness.state().spotlight_showing(), Some("agenda-back"));
    assert!(!due(&store, spotlight::AGENDA)?.contains(&"agenda-back"));

    // To the last, whose button says Got it and ends the tour.
    for _ in 0..10 {
        if harness
            .query_all_by_role_and_label(Role::Button, "Got it")
            .next()
            .is_some()
        {
            break;
        }
        click(&mut harness, "Next")?;
    }
    click(&mut harness, "Got it")?;
    assert_eq!(harness.state().spotlight_showing(), None);
    assert!(due(&store, spotlight::AGENDA)?.is_empty());
    Ok(())
}

#[test]
fn skip_ends_the_tour_and_counts_the_rest_as_shown() -> TestResult {
    let store = store()?;
    let mut harness = window(&store, Selection::Agenda)?;
    assert!(harness.state().spotlight_showing().is_some());
    click(&mut harness, "Skip")?;
    assert_eq!(harness.state().spotlight_showing(), None);
    assert!(due(&store, spotlight::AGENDA)?.is_empty());
    // And it does not come back.
    harness.run_steps(4);
    assert_eq!(harness.state().spotlight_showing(), None);
    Ok(())
}

#[test]
fn a_click_beside_the_card_ends_the_tour_and_nothing_beneath_takes_it() -> TestResult {
    let store = store()?;
    let mut harness = window(&store, Selection::Agenda)?;
    assert_eq!(harness.state().spotlight_showing(), Some("agenda-places"));
    click_at(&mut harness, Pos2::new(1270.0, 790.0));
    assert_eq!(harness.state().spotlight_showing(), None);
    assert!(due(&store, spotlight::AGENDA)?.is_empty());
    assert!(!harness.state().quick_note_open());
    Ok(())
}

#[test]
fn esc_ends_the_tour_and_leaves_the_dialog_beneath_open() -> TestResult {
    let store = store()?;
    let mut harness = window(&store, Selection::Agenda)?;
    click(&mut harness, "Skip")?;
    harness.state_mut().new_note();
    harness.run();
    assert_eq!(harness.state().spotlight_showing(), Some("quick-text"));
    harness.key_press(Key::Escape);
    harness.run();
    assert_eq!(harness.state().spotlight_showing(), None);
    assert!(harness.state().quick_note_open());
    Ok(())
}

/// File ▸ Import…'s tip lights "Take from an app nearby" (obf-1033), a
/// dialog's tip as a page's; Esc ends the tour and leaves the dialog
/// open.
#[test]
fn the_imports_tip_points_at_apps_nearby() -> TestResult {
    let store = store()?;
    let mut harness = window(&store, Selection::Agenda)?;
    click(&mut harness, "Skip")?;
    harness.get_by_label("File").click();
    harness.step();
    harness.step();
    harness.get_by_label("Import…").click();
    harness.run();
    assert_eq!(harness.state().spotlight_showing(), Some("imports-nearby"));
    let button = harness
        .get_all_by_role_and_label(Role::Button, "Take from an app nearby")
        .last()
        .ok_or("no Take from an app nearby")?
        .rect();
    let lit = harness.state().spotlight_lit().ok_or("nothing lit")?;
    assert!(lit.contains_rect(button), "{lit:?} {button:?}");
    harness.key_press(Key::Escape);
    harness.run();
    assert_eq!(harness.state().spotlight_showing(), None);
    assert!(says(&harness, "Apps nearby"));
    Ok(())
}

/// An app's first AXT file lights "Always take from this sender"
/// (obf-1033); a click beside the card ends the tour and leaves the
/// dialog open.
#[test]
fn the_axt_tip_points_at_always_take_from_this_sender() -> TestResult {
    let store = store()?;
    let mut harness = window(&store, Selection::Agenda)?;
    click(&mut harness, "Skip")?;
    let catalog = std::path::PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../oldbrainfix-core/tests/axt/catalog.axt");
    harness.input_mut().dropped_files = vec![Arc::new(Dropped(catalog)) as egui::DroppedFileHandle];
    harness.run();
    assert_eq!(harness.state().spotlight_showing(), Some("axt-remember"));
    let tick = harness
        .get_all_by_role_and_label(Role::CheckBox, "Always take from this sender")
        .last()
        .ok_or("no tick")?
        .rect();
    let lit = harness.state().spotlight_lit().ok_or("nothing lit")?;
    assert!(lit.contains_rect(tick), "{lit:?} {tick:?}");
    click_at(&mut harness, Pos2::new(1270.0, 790.0));
    assert_eq!(harness.state().spotlight_showing(), None);
    assert!(due(&store, spotlight::AXT)?.is_empty());
    assert!(harness.query_all_by_label("Accept").next().is_some());
    Ok(())
}

/// A file dropped in by its path, as eframe hands one over (egui 0.37).
#[derive(Debug)]
struct Dropped(std::path::PathBuf);

impl egui::DroppedFile for Dropped {
    fn path(&self) -> &std::path::Path {
        &self.0
    }

    fn bytes(&self) -> Result<Vec<u8>, String> {
        std::fs::read(&self.0).map_err(|e| e.to_string())
    }
}

/// The Ask panel's tip lights its model badge (obf-1249, obf-1346);
/// Anthropic without a key lists nothing, so nothing goes out.
#[test]
fn the_ask_panels_tip_points_at_its_model_badge() -> TestResult {
    let store = store()?;
    store.set_ai_on(true)?;
    let harness = window(&store, Selection::Ask)?;
    assert_eq!(harness.state().spotlight_showing(), Some("ask-model"));
    let model = harness
        .query_all_by(|n| {
            n.role() == Role::Button && n.label().is_some_and(|l| l.starts_with("Model: "))
        })
        .next()
        .ok_or("no model badge")?
        .rect();
    let lit = harness.state().spotlight_lit().ok_or("nothing lit")?;
    assert!(lit.contains_rect(model), "{lit:?} {model:?}");
    Ok(())
}

/// Once a thread is open, the Ask panel's next tip lights New chat
/// (obf-1232).
#[test]
fn the_ask_panels_next_tip_points_at_new_chat_once_a_thread_is_open() -> TestResult {
    let store = store()?;
    store.set_ai_on(true)?;
    let thread = [oldbrainfix_core::ask_thread::ThreadEntry {
        question: "Where is my passport?".into(),
        answer: oldbrainfix_core::ask::Answer {
            text: "In the blue folder.".into(),
            notes: Vec::new(),
            read: Vec::new(),
            cut: false,
            unchecked: false,
        },
        provider: "Anthropic".into(),
        model: "claude".into(),
        kept: None,
        added: None,
        changes: Vec::new(),
    }];
    oldbrainfix_core::ask_thread::keep_thread(&store, &thread)?;
    let mut harness = window(&store, Selection::Ask)?;
    assert_eq!(harness.state().spotlight_showing(), Some("ask-model"));
    click(&mut harness, "Next")?;
    assert_eq!(harness.state().spotlight_showing(), Some("ask-new-chat"));
    let new_chat = harness
        .get_by_role_and_label(Role::Button, "New chat")
        .rect();
    let lit = harness.state().spotlight_lit().ok_or("nothing lit")?;
    assert!(lit.contains_rect(new_chat), "{lit:?} {new_chat:?}");
    Ok(())
}

#[test]
fn a_tip_whose_element_is_missing_stays_due() -> TestResult {
    let store = store()?;
    // An Area without Notes: no first card to point at.
    let house = Places::new(&store).add_area("Household")?;
    let mut harness = window(&store, Selection::Place(house.id))?;
    assert_eq!(harness.state().spotlight_showing(), Some("list-path"));
    click(&mut harness, "Skip")?;
    assert_eq!(
        due(&store, spotlight::LIST)?,
        ["list-card", "list-selection", "attachment-menu"]
    );
    Ok(())
}

/// An Area's and Unsorted's cards explain the ⋮ of an Attachment's row
/// (obf-1401): of several files, the topmost one's lights.
#[test]
fn a_lists_tour_points_at_the_first_files_menu() -> TestResult {
    let store = store()?;
    let house = Places::new(&store).add_area("Household")?;
    let places = [
        (
            Some(house.id.as_str()),
            Selection::Place(house.id.clone()),
            spotlight::LIST,
        ),
        (None, Selection::Unsorted, spotlight::UNSORTED),
    ];
    for (area, selection, screen) in places {
        for name in ["Lease.pdf", "Deed.pdf"] {
            let file = oldbrainfix_core::NewFile {
                name,
                media_type: "application/pdf",
                bytes: name.as_bytes(),
                pages: Some(1),
            };
            Notes::new(&store).capture_with_files("", area, None, &[], &[], &[file])?;
        }
        let mut harness = window(&store, selection)?;
        next_to(&mut harness, "attachment-menu")?;
        let more = harness
            .query_all_by(|n| {
                // The ⋮ of a file, not that of the Area's band.
                n.role() == Role::Button
                    && n.label()
                        .is_some_and(|l| l.starts_with("More for ") && l.ends_with(".pdf"))
            })
            .map(|n| n.rect())
            .min_by(|a, b| a.top().total_cmp(&b.top()))
            .ok_or("no ⋮ of a file")?;
        let lit = harness.state().spotlight_lit().ok_or("nothing lit")?;
        assert!(lit.contains_rect(more), "{lit:?} {more:?}");
        assert!(!due(&store, screen)?.contains(&"attachment-menu"));
    }
    Ok(())
}

#[test]
fn a_tip_of_what_comes_up_while_typing_shows_once_the_keys_rest() -> TestResult {
    let store = store()?;
    let mut harness = window(&store, Selection::Agenda)?;
    click(&mut harness, "Skip")?;
    harness.state_mut().new_note();
    harness.run();
    click(&mut harness, "Skip")?;
    assert_eq!(
        due(&store, spotlight::QUICK_NOTE)?,
        ["quick-more", "quick-nudges"]
    );
    harness.event(egui::Event::Text("Milk".into()));
    harness.step();
    assert_eq!(harness.state().spotlight_showing(), None);
    harness.run_steps(10);
    assert_eq!(harness.state().spotlight_showing(), Some("quick-more"));
    Ok(())
}

#[test]
fn show_tips_again_in_the_settings_brings_them_back_on_the_next_visit() -> TestResult {
    let store = store()?;
    let mut harness = window(&store, Selection::Agenda)?;
    click(&mut harness, "Skip")?;
    harness.state_mut().open(Page::Settings);
    harness.run();
    assert_eq!(harness.state().spotlight_showing(), Some("settings-search"));
    click(&mut harness, "Skip")?;
    // On the page of Help (obf-1284), its own tips skipped too.
    press(&mut harness, "Help")?;
    for _ in 0..4 {
        if harness.state().spotlight_showing().is_none() {
            break;
        }
        click(&mut harness, "Skip")?;
    }
    press(&mut harness, "Show tips again")?;
    assert_eq!(
        harness.state().notice(),
        Some("Each screen shows its tips again.")
    );
    // Not on this visit; every screen's on its next.
    harness.run_steps(4);
    assert_eq!(harness.state().spotlight_showing(), None);
    assert_eq!(
        due(&store, spotlight::AGENDA)?.len(),
        spotlight::tips(spotlight::AGENDA).len()
    );
    assert!(store.local_setting(spotlight::STARTED)?.is_some());
    // Back on the Agenda, its tour starts again.
    harness.state_mut().close_page();
    harness.run();
    assert_eq!(harness.state().spotlight_showing(), Some("agenda-places"));
    Ok(())
}

#[test]
fn switched_on_a_first_start_gets_every_tip_and_an_updated_device_the_new_ones() -> TestResult {
    // Nothing written yet: the first start is due.
    let fresh = store()?;
    let mut app = App::new(fresh.clone(), "en");
    app.offer_restore();
    assert!(app.welcoming());
    app.set_spotlights(true)?;
    for screen in MANIFEST {
        assert_eq!(due(&fresh, screen.id)?.len(), screen.tips.len());
    }
    // A Device that ran before.
    let updated = store()?;
    let mut app = App::new(updated.clone(), "en");
    app.set_spotlights(true)?;
    assert_eq!(
        due(&updated, spotlight::AGENDA)?,
        ["agenda-quiet", "agenda-fold"]
    );
    Ok(())
}

#[test]
fn show_tips_off_shows_no_tip_and_counts_none_as_shown() -> TestResult {
    let store = store()?;
    let mut app = App::new(store.clone(), "en");
    app.set_wall_clock(Arc::new(utc));
    app.select(Selection::Agenda);
    app.set_spotlights(true)?;
    spotlight::show_again(&store)?;
    DeviceSettings::new(&store).set_tips_on(false)?;
    // As the binary reads it at its start.
    app.set_spotlights(true)?;
    let mut harness = shown(app);
    harness.run_steps(4);
    assert_eq!(harness.state().spotlight_showing(), None);
    assert!(store.local_setting(spotlight::STARTED)?.is_some());
    for screen in MANIFEST {
        assert_eq!(due(&store, screen.id)?.len(), screen.tips.len());
    }
    // Nor in the Settings, where the switch shows off.
    harness.state_mut().open_settings(SettingsGroup::Help);
    harness.run();
    assert_eq!(harness.state().spotlight_showing(), None);
    assert!(!switch_on(&harness)?);
    // Switched on: not on this visit, on the next screen's.
    harness
        .get_all_by_role_and_label(Role::CheckBox, "Show tips")
        .next()
        .ok_or("no Show tips")?
        .click();
    harness.run();
    assert!(switch_on(&harness)?);
    assert_eq!(store.local_setting("tipsOff")?, None);
    harness.run_steps(4);
    assert_eq!(harness.state().spotlight_showing(), None);
    harness.state_mut().close_page();
    harness.run();
    assert_eq!(harness.state().spotlight_showing(), Some("agenda-places"));
    Ok(())
}

#[test]
fn no_more_tips_switches_them_off_at_once_and_show_tips_again_on() -> TestResult {
    let store = store()?;
    let mut harness = window(&store, Selection::Agenda)?;
    assert_eq!(harness.state().spotlight_showing(), Some("agenda-places"));
    click(&mut harness, "No more tips")?;
    assert_eq!(harness.state().spotlight_showing(), None);
    assert_eq!(store.local_setting("tipsOff")?.as_deref(), Some("true"));
    assert!(!DeviceSettings::new(&store).tips_on()?);
    // The rest stays due for when they are on again.
    assert!(due(&store, spotlight::AGENDA)?.contains(&"agenda-back"));
    harness.state_mut().open_settings(SettingsGroup::Help);
    harness.run();
    harness.run_steps(4);
    assert_eq!(harness.state().spotlight_showing(), None);
    assert!(!switch_on(&harness)?);
    press(&mut harness, "Show tips again")?;
    assert!(switch_on(&harness)?);
    assert!(DeviceSettings::new(&store).tips_on()?);
    harness.state_mut().close_page();
    harness.run();
    assert_eq!(harness.state().spotlight_showing(), Some("agenda-places"));
    Ok(())
}

#[test]
fn the_settings_tour_points_at_the_switch_once() -> TestResult {
    let store = store()?;
    let mut harness = window(&store, Selection::Agenda)?;
    click(&mut harness, "Skip")?;
    harness.state_mut().open_settings(SettingsGroup::Help);
    harness.run();
    for _ in 0..10 {
        if harness.state().spotlight_showing() == Some("settings-tips-switch") {
            break;
        }
        // The switch lies below the fold: the Settings scroll to it.
        harness
            .get_all_by_role_and_label(Role::Button, "Next")
            .last()
            .ok_or("no Next")?
            .click();
        harness.run_steps(8);
    }
    assert_eq!(
        harness.state().spotlight_showing(),
        Some("settings-tips-switch")
    );
    assert!(says(
        &harness,
        "Switched off, no screen shows a tip; No more tips does the same."
    ));
    assert!(!due(&store, spotlight::SETTINGS)?.contains(&"settings-tips-switch"));
    Ok(())
}

/// Whether the card's No more tips, Skip and `next` sit side by side,
/// in that order, under its sentence and inside its width.
fn the_row_fits(harness: &Harness<'_, App>, next: &str) -> TestResult {
    let t = harness.state().t();
    let tip = harness.state().spotlight_showing().ok_or("no tip")?;
    let text = MANIFEST
        .iter()
        .flat_map(|screen| screen.tips)
        .find(|candidate| candidate.id == tip)
        .map(|candidate| (candidate.text)(t))
        .ok_or("no such tip")?;
    let sentence = harness
        .query_all_by_value(text)
        .next()
        .ok_or("no sentence")?
        .rect();
    let button = |label: &str| -> Result<Rect, Box<dyn std::error::Error>> {
        Ok(harness
            .query_all_by_role_and_label(Role::Button, label)
            .last()
            .ok_or(format!("no {label}"))?
            .rect())
    };
    let off = button(t.spot_no_more_tips())?;
    let skip = button(t.spot_skip())?;
    let next = button(next)?;
    assert!(off.max.x <= skip.min.x && skip.max.x <= next.min.x);
    assert!(off.min.x >= sentence.min.x - 1.0, "{off:?} {sentence:?}");
    assert!(next.max.x <= sentence.min.x + spotlight::CARD_WIDTH);
    assert!(off.min.y > sentence.max.y);
    Ok(())
}

#[test]
fn the_cards_three_buttons_sit_side_by_side_under_its_sentence_in_german() -> TestResult {
    let store = store()?;
    let mut app = App::new(store.clone(), "de");
    app.set_wall_clock(Arc::new(utc));
    app.select(Selection::Agenda);
    app.set_spotlights(true)?;
    spotlight::show_again(&store)?;
    let mut harness = shown(app);
    assert_eq!(harness.state().spotlight_showing(), Some("agenda-places"));
    the_row_fits(&harness, "Weiter")?;
    // The last tip's Verstanden, wider than Weiter.
    for _ in 0..10 {
        if harness
            .query_all_by_role_and_label(Role::Button, "Verstanden")
            .next()
            .is_some()
        {
            break;
        }
        click(&mut harness, "Weiter")?;
    }
    the_row_fits(&harness, "Verstanden")
}

/// Clicks Next until the tip `id` shows.
fn next_to(harness: &mut Harness<'_, App>, id: &str) -> TestResult {
    for _ in 0..12 {
        if harness.state().spotlight_showing() == Some(id) {
            return Ok(());
        }
        click(harness, "Next")?;
    }
    Err(format!("{id} never showed").into())
}

#[test]
fn the_backups_page_says_that_it_helps_after_a_forgotten_pin() -> TestResult {
    let store = store()?;
    let mut harness = window(&store, Selection::Dashboard)?;
    harness.state_mut().open(Page::Backups);
    for _ in 0..40 {
        harness.run();
    }
    assert_eq!(harness.state().spotlight_showing(), Some("backups-pin"));
    assert!(harness.state().spotlight_lit().is_some());
    Ok(())
}

#[test]
fn the_dialog_of_an_areas_look_shows_its_tip_on_the_emoji_field() -> TestResult {
    let store = store()?;
    let house = Places::new(&store).add_area("Household")?;
    let mut harness = window(&store, Selection::Place(house.id))?;
    harness.key_press(egui::Key::F2);
    for _ in 0..40 {
        harness.run();
    }
    assert_eq!(harness.state().spotlight_showing(), Some("own-emoji"));
    assert!(harness.state().spotlight_lit().is_some());
    Ok(())
}

#[test]
fn a_tip_follows_its_element_as_the_window_moves_it() -> TestResult {
    let store = store()?;
    let mut harness = window(&store, Selection::Agenda)?;
    next_to(&mut harness, "agenda-all-routines")?;
    let before = harness.state().spotlight_lit().ok_or("nothing lit")?;
    // At the bar's right end: 200 narrower, it moves 200 to the left,
    // and the light with it.
    harness.set_size(egui::vec2(1080.0, 800.0));
    harness.run();
    assert_eq!(
        harness.state().spotlight_showing(),
        Some("agenda-all-routines")
    );
    let after = harness.state().spotlight_lit().ok_or("nothing lit")?;
    assert!(
        (before.center().x - after.center().x - 200.0).abs() < 1.0,
        "{before:?} {after:?}"
    );
    assert!((before.center().y - after.center().y).abs() < 1.0);
    Ok(())
}

#[test]
fn a_tip_whose_element_goes_closes_and_the_rest_stays_due() -> TestResult {
    let store = store()?;
    let house = Places::new(&store).add_area("Household")?;
    let notes = Notes::new(&store);
    let milk = notes.capture("Buy milk", None, None)?;
    notes.file(&milk.id, &house.id)?;
    let mut harness = window(&store, Selection::Place(house.id))?;
    next_to(&mut harness, "list-card")?;
    assert!(harness.state().spotlight_lit().is_some());
    // The only card goes: nothing is lit where it was, and the tour
    // does not go on to the ⋮.
    notes.trash(&milk.id)?;
    harness.state_mut().set_region(None);
    harness.run();
    assert_eq!(harness.state().spotlight_showing(), None);
    assert_eq!(harness.state().spotlight_lit(), None);
    assert!(due(&store, spotlight::LIST)?.contains(&"list-place-more"));
    assert!(!due(&store, spotlight::LIST)?.contains(&"list-card"));
    // Not again on this visit.
    harness.run_steps(4);
    assert_eq!(harness.state().spotlight_showing(), None);
    Ok(())
}

#[test]
fn the_agendas_tour_waits_for_its_first_read_and_takes_quiet_today_along() -> TestResult {
    let db = tempfile::tempdir()?;
    let path = db.path().join("oldbrainfix.db");
    let open = |path: &std::path::Path| -> Result<Store, Box<dyn std::error::Error>> {
        Ok(Store::open(path, Box::new(Utc::now), || {
            Ok(SigningKey::from_seed([3; 32]))
        })?)
    };
    let shown = Arc::new(open(&path)?);
    let own = Arc::new(open(&path)?);
    // The Agenda's thread waits for the test's go before it reads.
    let (go, gate) = channel::<()>();
    let gate = Mutex::new(gate);
    let mut app = App::opening(shown.clone(), "en", move || {
        if let Ok(gate) = gate.lock() {
            let _ = gate.recv();
        }
        own.clone()
    });
    // It opens on the Dashboard (obf-1276); the Agenda clicked before
    // the first frame.
    app.select(Selection::Agenda);
    app.set_spotlights(true)?;
    spotlight::show_again(&shown)?;
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 800.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    // Steps only while it reads: the activity icon in the menu bar turns.
    for _ in 0..8 {
        harness.step();
    }
    assert_eq!(harness.state().agenda_read(), (false, true));
    assert_eq!(harness.state().spotlight_showing(), None);
    assert_eq!(
        due(&shown, spotlight::AGENDA)?.len(),
        spotlight::tips(spotlight::AGENDA).len()
    );
    go.send(())?;
    for _ in 0..2000 {
        if harness.state().agenda_read().0 {
            break;
        }
        harness.step();
        std::thread::sleep(Duration::from_millis(5));
    }
    assert!(harness.state().agenda_read().0, "the read never came");
    harness.run();
    assert_eq!(harness.state().spotlight_showing(), Some("agenda-places"));
    // One tour, Quiet today in it, then the folds' (obf-1305).
    next_to(&mut harness, "agenda-quiet")?;
    next_to(&mut harness, "agenda-fold")?;
    click(&mut harness, "Got it")?;
    assert!(due(&shown, spotlight::AGENDA)?.is_empty());
    Ok(())
}

#[test]
fn on_a_quiet_day_the_tip_of_quiet_today_stays_due() -> TestResult {
    let store = store()?;
    PersonSettings::new(&store).quiet_today(&utc)?;
    let mut harness = window(&store, Selection::Agenda)?;
    assert_eq!(harness.state().spotlight_showing(), Some("agenda-places"));
    for _ in 0..12 {
        if harness
            .query_all_by_role_and_label(Role::Button, "Got it")
            .next()
            .is_some()
        {
            break;
        }
        assert_ne!(harness.state().spotlight_showing(), Some("agenda-quiet"));
        click(&mut harness, "Next")?;
    }
    assert_ne!(harness.state().spotlight_showing(), Some("agenda-quiet"));
    click(&mut harness, "Got it")?;
    assert_eq!(due(&store, spotlight::AGENDA)?, ["agenda-quiet"]);
    Ok(())
}

#[test]
fn all_routines_explains_export_into_a_calendar() -> TestResult {
    let store = store()?;
    let mut harness = window(&store, Selection::AllRoutines)?;
    harness.run_steps(4);
    assert_eq!(
        harness.state().spotlight_showing(),
        Some("all-routines-export")
    );
    assert!(says(
        &harness,
        "Saves all Routines and Reminders as one calendar file for your calendar app."
    ));
    click(&mut harness, "Got it")?;
    assert_eq!(harness.state().spotlight_showing(), None);
    assert!(due(&store, spotlight::ALL_ROUTINES)?.is_empty());
    Ok(())
}

#[test]
fn the_selection_bars_tip_shows_once_two_cards_are_selected() -> TestResult {
    let store = store()?;
    let house = Places::new(&store).add_area("Household")?;
    let notes = Notes::new(&store);
    for text in ["Buy milk", "Water the roses"] {
        let note = notes.capture(text, None, None)?;
        notes.file(&note.id, &house.id)?;
    }
    let mut harness = window(&store, Selection::Place(house.id))?;
    click(&mut harness, "Skip")?;
    assert_eq!(
        due(&store, spotlight::LIST)?,
        ["list-selection", "attachment-menu"]
    );
    for (text, modifiers) in [
        ("Buy milk", Modifiers::NONE),
        ("Water the roses", Modifiers::COMMAND),
    ] {
        // egui's time for a double-click runs out first.
        harness.run_steps(50);
        harness
            .get_by_role_and_label(Role::Button, text)
            .click_modifiers(modifiers);
        harness.run();
    }
    harness.run_steps(4);
    assert_eq!(harness.state().spotlight_showing(), Some("list-selection"));
    assert!(says(
        &harness,
        "Each button here acts on all selected cards; Select all selects the whole list."
    ));
    Ok(())
}

/// Grooming's tip (obf-1250) points at the empty Areas and Topics, and
/// waits while there are none.
#[test]
fn groomings_tip_points_at_the_empty_places_and_waits_without_them() -> TestResult {
    let store = store()?;
    // Empty places ticked at the top (obf-1271).
    oldbrainfix_core::DeviceSettings::new(&store)
        .set_grooming_sections(&oldbrainfix_core::GroomingSection::ALL.into_iter().collect())?;
    let mut harness = window(&store, Selection::Grooming)?;
    harness.run_steps(4);
    assert_eq!(harness.state().spotlight_showing(), None);
    assert_eq!(
        due(&store, spotlight::GROOMING)?,
        ["grooming-empty-places", "grooming-same-person"]
    );
    drop(harness);
    Places::new(&store).add_area("Health")?;
    let mut harness = window(&store, Selection::Grooming)?;
    harness.run_steps(4);
    assert_eq!(
        harness.state().spotlight_showing(),
        Some("grooming-empty-places")
    );
    assert!(says(
        &harness,
        "Areas and Topics that hold no Note show here; Do it deletes the ticked ones."
    ));
    Ok(())
}

#[test]
fn the_note_dialogs_tour_points_at_favourite_and_a_logins_one_time_code() -> TestResult {
    let store = store()?;
    let bank = Notes::new(&store).capture("Bank\nann\nsecret", None, None)?;
    Logins::new(&store).make(&bank.id)?;
    let mut harness = window(&store, Selection::Unsorted)?;
    click(&mut harness, "Skip")?;
    harness.state_mut().select_note(&bank.id);
    harness.run();
    let mut shown = Vec::new();
    for _ in 0..12 {
        let Some(tip) = harness.state().spotlight_showing() else {
            break;
        };
        shown.push(tip);
        if harness
            .query_all_by_role_and_label(Role::Button, "Got it")
            .next()
            .is_some()
        {
            break;
        }
        click(&mut harness, "Next")?;
    }
    assert!(shown.contains(&"note-favourite"), "{shown:?}");
    assert!(shown.contains(&"note-login-code"), "{shown:?}");
    Ok(())
}

/// Walks the tour showing to its end, each tip still showing a few
/// frames after it came; the tips it showed.
fn walk(harness: &mut Harness<'_, App>) -> Result<Vec<&'static str>, Box<dyn std::error::Error>> {
    let mut shown = Vec::new();
    for _ in 0..16 {
        let Some(tip) = harness.state().spotlight_showing() else {
            break;
        };
        harness.run_steps(4);
        assert_eq!(harness.state().spotlight_showing(), Some(tip));
        shown.push(tip);
        if harness
            .query_all_by_role_and_label(Role::Button, "Got it")
            .next()
            .is_some()
        {
            click(harness, "Got it")?;
            break;
        }
        click(harness, "Next")?;
    }
    Ok(shown)
}

#[test]
fn the_note_dialogs_tour_points_at_the_format_bar_outline_and_replace() -> TestResult {
    let store = store()?;
    let note = Notes::new(&store).capture_as(
        "# Shopping\n\nmilk and eggs",
        oldbrainfix_core::text_format::MARKDOWN,
        None,
        None,
    )?;
    let mut harness = window(&store, Selection::Unsorted)?;
    click(&mut harness, "Skip")?;
    harness.state_mut().edit_note(&note.id);
    harness.run();
    let shown = walk(&mut harness)?;
    assert!(shown.contains(&"note-format-bar"), "{shown:?}");
    assert!(shown.contains(&"note-outline"), "{shown:?}");
    assert!(due(&store, spotlight::NOTE_DIALOG)?.contains(&"note-replace"));
    // The find bar: its Find and replace, once the keys rest.
    harness.key_press_modifiers(Modifiers::COMMAND, Key::F);
    harness.run_steps(10);
    assert_eq!(walk(&mut harness)?, ["note-replace"]);
    Ok(())
}

#[test]
fn the_note_dialogs_tour_points_at_show_as_formatted_text() -> TestResult {
    let store = store()?;
    let note = Notes::new(&store).capture(
        "Lease\n\n-----8<--------\n# Extracted text\n# Rent\n**900**",
        None,
        None,
    )?;
    let mut harness = window(&store, Selection::Unsorted)?;
    click(&mut harness, "Skip")?;
    harness.state_mut().edit_note(&note.id);
    harness.run();
    let shown = walk(&mut harness)?;
    assert!(shown.contains(&"note-show-formatted"), "{shown:?}");
    assert!(!due(&store, spotlight::NOTE_DIALOG)?.contains(&"note-show-formatted"));
    Ok(())
}

#[test]
fn the_note_dialogs_tour_points_at_the_text_a_rich_paste_goes_into() -> TestResult {
    // obf-1174: the tip of a rich paste, on the Note's text being edited.
    let store = store()?;
    let note = Notes::new(&store).capture("Plan", None, None)?;
    let mut harness = window(&store, Selection::Unsorted)?;
    click(&mut harness, "Skip")?;
    harness.state_mut().edit_note(&note.id);
    harness.run();
    let shown = walk(&mut harness)?;
    assert!(shown.contains(&"note-rich-paste"), "{shown:?}");
    assert!(!due(&store, spotlight::NOTE_DIALOG)?.contains(&"note-rich-paste"));
    Ok(())
}

#[test]
fn the_note_dialogs_tour_points_at_the_text_split_to_own_note_takes_from() -> TestResult {
    // obf-1236: the tip of Split to own Note, on a Plain Note's text.
    let store = store()?;
    let note = Notes::new(&store).capture("Plan", None, None)?;
    let mut harness = window(&store, Selection::Unsorted)?;
    click(&mut harness, "Skip")?;
    harness.state_mut().edit_note(&note.id);
    harness.run();
    let shown = walk(&mut harness)?;
    assert!(shown.contains(&"note-split"), "{shown:?}");
    assert!(!due(&store, spotlight::NOTE_DIALOG)?.contains(&"note-split"));
    Ok(())
}

#[test]
fn the_note_dialogs_tour_points_at_relate_to() -> TestResult {
    // obf-1237: the tip of Relate to…, under Add of a Note this Device
    // may change.
    let store = store()?;
    let note = Notes::new(&store).capture("Day one", None, None)?;
    let mut harness = window(&store, Selection::Unsorted)?;
    click(&mut harness, "Skip")?;
    harness.state_mut().edit_note(&note.id);
    harness.run();
    let shown = walk(&mut harness)?;
    assert!(shown.contains(&"note-relate"), "{shown:?}");
    assert!(!due(&store, spotlight::NOTE_DIALOG)?.contains(&"note-relate"));
    Ok(())
}

#[test]
fn the_note_dialogs_tour_points_at_a_parts_handle() -> TestResult {
    // obf-1238: the tip on the first part below a Note, where its parts
    // have their handles; none on a Note with one part, which has none.
    let store = store()?;
    let notes = Notes::new(&store);
    let trip = notes.capture("Paris trip", None, None)?;
    let relations = Relations::new(&store);
    let day = notes.capture("Day one", None, None)?;
    relations.relate(&day.id, &trip.id, kinds::PART_OF, "")?;
    let mut harness = window(&store, Selection::Unsorted)?;
    click(&mut harness, "Skip")?;
    harness.state_mut().edit_note(&trip.id);
    harness.run();
    let shown = walk(&mut harness)?;
    assert!(!shown.contains(&"note-parts"), "{shown:?}");
    assert!(due(&store, spotlight::NOTE_DIALOG)?.contains(&"note-parts"));
    let two = notes.capture("Day two", None, None)?;
    relations.relate(&two.id, &trip.id, kinds::PART_OF, "")?;
    harness.state_mut().close_note();
    harness.run();
    harness.state_mut().edit_note(&trip.id);
    harness.run();
    let shown = walk(&mut harness)?;
    assert!(shown.contains(&"note-parts"), "{shown:?}");
    assert!(!due(&store, spotlight::NOTE_DIALOG)?.contains(&"note-parts"));
    Ok(())
}

/// Grooming's tip of Persons that are one (obf-1282) points at their
/// group, and waits while there is none.
#[test]
fn groomings_tip_points_at_persons_that_are_one() -> TestResult {
    use oldbrainfix_core::person_notes::{PersonNotes, keys};
    let store = store()?;
    oldbrainfix_core::DeviceSettings::new(&store).set_grooming_sections(
        &[oldbrainfix_core::GroomingSection::SamePerson]
            .into_iter()
            .collect(),
    )?;
    let persons = PersonNotes::new(&store);
    persons.add("Carla", None)?;
    let other = persons.add("Carla", None)?;
    persons.set_text(&other, keys::COMPANY, Some("Acme"))?;
    let mut harness = window(&store, Selection::Grooming)?;
    harness.run_steps(4);
    assert_eq!(
        harness.state().spotlight_showing(),
        Some("grooming-same-person")
    );
    assert!(says(
        &harness,
        "Persons that are one show here; Do it joins them."
    ));
    Ok(())
}
