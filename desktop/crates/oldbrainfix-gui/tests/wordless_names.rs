//! A Note without typed text gets the Transcript or Photo Text read out
//! of its file as its text, under the header `-----8<--------` / `# Extracted
//! text`, and is named by the first line with words after the header
//! (obf-1049, obf-1234), driven headless by egui_kittest: on the Agenda,
//! on All Routines and Reminders, in the calendar file, whose entry is
//! described by the text from there, and on its compact card. Never by
//! the scissors line. An Account without a name is called "Account"
//! there, as its card calls it, not "Photo" (obf-1384), a Tally and a
//! Session without words "Tally" and "Session" (obf-1389), and a Note
//! that holds nothing "Plain Note" (obf-1395).

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing
)]

use std::path::Path;
use std::sync::Arc;

use chrono::{DateTime, NaiveDateTime, Utc};
use egui::accesskit::Role;
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::account_notes::AccountNotes;
use oldbrainfix_core::extracted_text::{HEADER, SCISSORS};
use oldbrainfix_core::{
    ClockTime, Day, Notes, Routines, Schedule, SessionRule, Sessions, SigningKey, Store, Tallies,
    parse_time,
};
use oldbrainfix_gui::media;
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

fn berlin(utc: DateTime<Utc>) -> NaiveDateTime {
    utc.with_timezone(&chrono_tz::Europe::Berlin).naive_local()
}

/// Wednesday noon in Europe.
const NOW: &str = "2026-10-28T11:00:00.000Z";

/// What the voice Note's recording says.
const PILLS: &str = "Pills\nthe blue ones";

fn store() -> Result<Arc<Store>, Box<dyn std::error::Error>> {
    let now = parse_time(NOW)?;
    let store = Store::in_memory(Box::new(move || now), || Ok(SigningKey::from_seed([9; 32])))?;
    Ok(Arc::new(store))
}

/// A picture as a PNG file.
fn png(width: u32, height: u32) -> Vec<u8> {
    let image = image::RgbaImage::from_pixel(width, height, image::Rgba([20, 120, 200, 255]));
    let mut out = std::io::Cursor::new(Vec::new());
    let written =
        image::DynamicImage::ImageRgba8(image).write_to(&mut out, image::ImageFormat::Png);
    assert!(written.is_ok());
    out.into_inner()
}

/// A Reminder today at `hour` of the Note `id`.
fn remind(store: &Store, id: &str, hour: u32) -> TestResult {
    let times: Vec<ClockTime> = ClockTime::new(hour, 0).into_iter().collect();
    let schedule = Schedule::new(Day::new(2026, 10, 28), &times, None).ok_or("a schedule")?;
    Routines::new(store).spawn(id, &schedule)?;
    Ok(())
}

/// A voice Note whose Transcript reads [`PILLS`] and one whose recording
/// is not transcribed, each with a Reminder this evening; their ids.
fn voice_notes(store: &Store) -> Result<(String, String), Box<dyn std::error::Error>> {
    let notes = Notes::new(store);
    let pills = notes.capture_with("", None, None, &[], &[media::wav(&[0.0; 160])])?;
    notes.set_transcript(&pills.id, &pills.recordings[0], PILLS)?;
    let silent = notes.capture_with("", None, None, &[], &[media::wav(&[0.1; 160])])?;
    remind(store, &pills.id, 18)?;
    remind(store, &silent.id, 19)?;
    Ok((pills.id, silent.id))
}

/// The window over `app` on `selection`.
fn window(mut app: App, selection: Selection) -> Harness<'static, App> {
    app.set_wall_clock(Arc::new(berlin));
    app.select(selection);
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 1400.0))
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

/// Where the node not a button labelled or reading exactly `text` lies.
fn named(harness: &Harness<'_, App>, text: &str) -> Option<egui::Rect> {
    harness
        .query_all_by(|n| {
            n.role() != Role::Button
                && (n.label().as_deref() == Some(text) || n.value().as_deref() == Some(text))
        })
        .next()
        .map(|n| n.rect())
}

/// Whether anything in the window is labelled or reads with `text` in it.
fn shows(harness: &Harness<'_, App>, text: &str) -> bool {
    harness
        .query_all_by(|n| {
            [n.label(), n.value()]
                .into_iter()
                .flatten()
                .any(|s| s.contains(text))
        })
        .next()
        .is_some()
}

#[test]
fn a_voice_note_is_named_by_its_transcript_read_out_on_the_agenda_and_all_routines() -> TestResult {
    let store = store()?;
    let (pills, _) = voice_notes(&store)?;
    let harness = window(App::new(store.clone(), "en"), Selection::Agenda);
    assert!(shows(&harness, "Pills"));
    assert!(!shows(&harness, SCISSORS), "never the scissors line");
    assert!(shows(&harness, "Voice recording"), "the untranscribed one");
    let harness = window(App::new(store.clone(), "en"), Selection::AllRoutines);
    assert!(
        harness
            .query_by_role_and_label(Role::Button, "Pills")
            .is_some()
    );
    assert!(
        harness
            .query_by_role_and_label(Role::Button, "Voice recording")
            .is_some()
    );
    assert!(!shows(&harness, SCISSORS));
    // Its own text now, under the header (obf-1234).
    let note = Notes::new(&store).by_id(&pills)?.ok_or("the Note")?;
    assert_eq!(note.text, format!("{HEADER}\n{PILLS}"));
    Ok(())
}

#[test]
fn the_calendar_file_titles_a_voice_note_by_its_transcript_and_describes_it_from_there()
-> TestResult {
    let store = store()?;
    voice_notes(&store)?;
    let dir = tempfile::tempdir()?;
    let saved = dir.path().join("routines.ics");
    let mut app = App::new(store, "en");
    let path = saved.clone();
    app.set_calendar_saver(Box::new(move |_, _| Some(path.clone())));
    let mut harness = window(app, Selection::AllRoutines);
    harness.get_by_label("Export").click_accesskit();
    harness.run();
    let written = read(&saved)?;
    assert!(written.contains("SUMMARY:Pills\r\n"), "{written}");
    assert!(
        written.contains("DESCRIPTION:Pills\\nthe blue ones\r\n"),
        "{written}"
    );
    assert!(written.contains("SUMMARY:Voice recording\r\n"), "{written}");
    Ok(())
}

/// The calendar file at `path`, its folded lines unfolded.
fn read(path: &Path) -> Result<String, Box<dyn std::error::Error>> {
    Ok(std::fs::read_to_string(path)?.replace("\r\n ", ""))
}

#[test]
fn a_photo_note_read_out_is_named_on_its_compact_card_after_the_header() -> TestResult {
    let store = store()?;
    let notes = Notes::new(&store);
    let receipt = notes.capture_with("", None, None, &[png(40, 30)], &[])?;
    notes.set_photo_text(&receipt.id, &receipt.photos[0], "  RECEIPT\nTotal 12,50")?;
    // Two blocks: named by the first one's.
    let both = notes.capture_with("", None, None, &[png(30, 40)], &[media::wav(&[0.0; 160])])?;
    notes.set_photo_text(&both.id, &both.photos[0], "SALE")?;
    notes.set_transcript(&both.id, &both.recordings[0], PILLS)?;
    let mut harness = window(App::new(store, "en"), Selection::All);
    harness
        .get_by_role_and_label(Role::Button, "Show compact views")
        .click();
    harness.run();
    assert!(harness.state().compact());
    // Its card's first line is the first line with words after the
    // header, inside the card.
    let card_of = |name: &'static str| {
        harness
            .query_all_by(move |n| {
                n.role() == Role::Button && n.label().is_some_and(|l| l.starts_with(name))
            })
            .next()
            .map(|n| n.rect())
    };
    let card = card_of("RECEIPT\nTotal 12,50").ok_or("its card")?;
    let name = named(&harness, "RECEIPT").ok_or("the name")?;
    assert!(card.contains_rect(name));
    assert!(card_of("SALE\n").is_some());
    // Never named by the scissors line; the second block's header stays
    // in the text the card shows under the name.
    assert!(
        named(&harness, SCISSORS).is_none(),
        "never the scissors line"
    );
    Ok(())
}

#[test]
fn an_account_without_a_name_is_called_account_on_the_agenda_and_all_routines() -> TestResult {
    let store = store()?;
    let giro = Notes::new(&store).capture("", None, None)?.id;
    AccountNotes::new(&store).make(&giro, "EUR")?;
    remind(&store, &giro, 18)?;
    let harness = window(App::new(store.clone(), "en"), Selection::Agenda);
    // Its Agenda row, whatever widget carries it.
    let exactly = |text: &str| {
        harness
            .query_all_by(|n| {
                n.label().as_deref() == Some(text) || n.value().as_deref() == Some(text)
            })
            .next()
            .is_some()
    };
    assert!(exactly("Account"), "its Agenda row");
    assert!(named(&harness, "Photo").is_none());
    let harness = window(App::new(store, "en"), Selection::AllRoutines);
    assert!(
        harness
            .query_by_role_and_label(Role::Button, "Account")
            .is_some()
    );
    assert!(
        harness
            .query_by_role_and_label(Role::Button, "Photo")
            .is_none()
    );
    Ok(())
}

#[test]
fn a_tally_and_a_session_without_words_are_called_by_their_kinds_on_all_routines() -> TestResult {
    let store = store()?;
    let notes = Notes::new(&store);
    let push_ups = notes.capture("", None, None)?.id;
    Tallies::new(&store).add_field(&push_ups, "Times", "", None, None)?;
    remind(&store, &push_ups, 18)?;
    let sport = notes.capture("", None, None)?.id;
    let times: Vec<ClockTime> = ClockTime::new(19, 0).into_iter().collect();
    let schedule = Schedule::new(Day::new(2026, 10, 28), &times, None).ok_or("a schedule")?;
    let pool = [push_ups];
    Sessions::new(&store).spawn(&sport, &schedule, &pool, 1, SessionRule::Rolling)?;
    let harness = window(App::new(store.clone(), "en"), Selection::Agenda);
    assert!(named(&harness, "Photo").is_none(), "on the Agenda");
    let harness = window(App::new(store, "en"), Selection::AllRoutines);
    let buttons = |label: &str| {
        harness
            .query_all_by(|n| n.role() == Role::Button && n.label().as_deref() == Some(label))
            .count()
    };
    assert!(buttons("Tally") >= 1, "the Tally's Reminder");
    assert!(buttons("Session") >= 1, "the Session's Routine");
    assert_eq!(buttons("Photo"), 0);
    Ok(())
}

#[test]
fn a_note_that_holds_nothing_is_a_plain_note_on_the_agenda_and_all_routines() -> TestResult {
    let store = store()?;
    let empty = Notes::new(&store).capture("", None, None)?.id;
    remind(&store, &empty, 18)?;
    let harness = window(App::new(store.clone(), "en"), Selection::Agenda);
    let exactly = |text: &str| {
        harness
            .query_all_by(|n| {
                n.label().as_deref() == Some(text) || n.value().as_deref() == Some(text)
            })
            .next()
            .is_some()
    };
    assert!(exactly("Plain Note"), "its Agenda row");
    assert!(named(&harness, "Photo").is_none());
    let harness = window(App::new(store, "en"), Selection::AllRoutines);
    assert!(
        harness
            .query_by_role_and_label(Role::Button, "Plain Note")
            .is_some()
    );
    assert!(
        harness
            .query_by_role_and_label(Role::Button, "Photo")
            .is_none()
    );
    Ok(())
}
