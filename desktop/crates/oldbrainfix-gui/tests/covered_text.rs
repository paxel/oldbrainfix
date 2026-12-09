//! Covered text (obf-1190, ADR 0062): the words of `||secret||` show as
//! dots on the card, in the Note dialog and to a screen reader, never as
//! themselves; a click uncovers them, a second click covers them again,
//! and so do leaving the text and the window losing the keyboard. In the
//! editor's field they are drawn invisibly until the cursor is in them,
//! and the format bar's Cover puts the marks around the word at the
//! cursor.

// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, Utc};
use egui::accesskit::Role;
use egui::epaint::{ClippedShape, Shape};
use egui::{Color32, Key, TextFormat};
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::text_format::MARKDOWN;
use oldbrainfix_core::{Notes, OwnProfile, Places, SigningKey, Store};
use oldbrainfix_gui::l10n::L10n;
use oldbrainfix_gui::text_marks_view::{self, BoxLook};
use oldbrainfix_gui::{App, Selection, covered, theme};

type TestResult = Result<(), Box<dyn std::error::Error>>;

const SECRET: &str = "hunter2";

/// A store on a clock that moves a second per read, with its own
/// Profile.
fn device() -> Result<Store, Box<dyn std::error::Error>> {
    let start = DateTime::parse_from_rfc3339("2026-03-02T11:00:00Z")?.with_timezone(&Utc);
    let ticks = Arc::new(AtomicI64::new(0));
    let clock = Box::new(move || start + Duration::seconds(ticks.fetch_add(1, Ordering::SeqCst)));
    let store = Store::in_memory(clock, move || Ok(SigningKey::from_seed([3; 32])))?;
    store.set_local_setting("author", "Desk")?;
    OwnProfile::new(&store).apply_defaults("Desk", None)?;
    Ok(store)
}

/// A store with the Unsorted Note `text` in `format`, and its id.
fn with_note(text: &str, format: &str) -> Result<(Arc<Store>, String), Box<dyn std::error::Error>> {
    let store = device()?;
    let note = Notes::new(&store).capture_as(text, format, None, None)?;
    Ok((Arc::new(store), note.id))
}

/// A store with the Note `text` in `format` filed in "Work", off the
/// Unsorted list, and its id.
fn with_filed_note(
    text: &str,
    format: &str,
) -> Result<(Arc<Store>, String), Box<dyn std::error::Error>> {
    let store = device()?;
    let work = Places::new(&store).add_area("Work")?;
    let note = Notes::new(&store).capture_as(text, format, Some(&work.id), None)?;
    Ok((Arc::new(store), note.id))
}

/// The window over `store` in English on Unsorted, the Note `note` open
/// in the Note dialog where one is given.
fn window(store: &Arc<Store>, note: Option<&str>) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), "en");
    app.select(Selection::Unsorted);
    if let Some(note) = note {
        app.select_note(note);
    }
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 1600.0))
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

/// Whether anything shown says `words`, to the eye or to a screen
/// reader: a label's words, a button's name or a field's text.
fn says<S>(harness: &Harness<'_, S>, words: &str) -> bool {
    harness
        .query_all_by(|n| {
            n.label().is_some_and(|l| l.contains(words))
                || n.value().is_some_and(|v| v.contains(words))
        })
        .next()
        .is_some()
}

#[test]
fn covered_words_show_nowhere_on_the_card_or_in_the_dialog() -> TestResult {
    let (store, note) = with_note("||hunter2|| is the pin", MARKDOWN)?;
    // On its card in the list.
    let harness = window(&store, None);
    assert!(!says(&harness, SECRET));
    // A dot for each of its characters on the card's first line.
    assert!(says(&harness, "••••••• is the pin"));
    assert!(says(&harness, "Covered text, click to show"));
    // The card's name for a screen reader covers it too.
    let card = harness
        .query_all_by(|n| {
            n.role() == Role::Button && n.label().is_some_and(|l| l.contains("is the pin"))
        })
        .next()
        .is_some();
    assert!(card, "the card is named by its text");
    drop(harness);
    // In the Note dialog, as its text reads, and on the card behind it.
    let harness = window(&store, Some(&note));
    assert!(!says(&harness, SECRET));
    assert!(says(&harness, "Covered text, click to show"));
    Ok(())
}

/// A formatted `TEXT` as it reads, its covered text taking clicks, while
/// the state says it is drawn.
const TEXT: &str = "pin ||hunter2|| and ||1234||";

fn reading() -> Harness<'static, bool> {
    let t = L10n::new("en");
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(600.0, 300.0))
        .build_ui_state(
            move |ui, drawn: &mut bool| {
                if !*drawn {
                    return;
                }
                ui.style_mut().visuals = theme::visuals(false);
                let colour = ui.visuals().text_color();
                let spots = text_marks_view::formatted_label(
                    ui,
                    (TEXT, MARKDOWN, &BoxLook::default()),
                    (0, TEXT.len()),
                    (Some(16.0), colour),
                    false,
                );
                let of = egui::Id::unique("covered test");
                text_marks_view::cover_clicks(ui, &t, of, &spots.covers);
            },
            true,
        );
    harness.run();
    harness
}

#[test]
fn a_click_uncovers_one_covered_text_and_a_second_click_covers_it() -> TestResult {
    let mut harness = reading();
    assert!(says(&harness, "pin ••••••• and ••••"));
    assert!(!says(&harness, SECRET));
    harness
        .query_all_by_role_and_label(Role::Button, "Covered text, click to show")
        .next()
        .ok_or("the first covered text")?
        .click();
    harness.run();
    // That one alone shows its words.
    assert!(says(&harness, "pin hunter2 and ••••"));
    assert!(says(&harness, "Covered text shown, click to cover"));
    harness
        .get_by_role_and_label(Role::Button, "Covered text shown, click to cover")
        .click();
    harness.run();
    assert!(says(&harness, "pin ••••••• and ••••"));
    assert!(!says(&harness, SECRET));
    Ok(())
}

#[test]
fn leaving_the_text_covers_it_again() -> TestResult {
    let mut harness = reading();
    harness
        .query_all_by_role_and_label(Role::Button, "Covered text, click to show")
        .next()
        .ok_or("the first covered text")?
        .click_accesskit();
    harness.run();
    assert!(says(&harness, SECRET));
    // Not drawn for a frame, as a dialog closed or another Note shown.
    *harness.state_mut() = false;
    harness.run();
    *harness.state_mut() = true;
    harness.run();
    assert!(!says(&harness, SECRET));
    Ok(())
}

#[test]
fn the_window_losing_the_keyboard_covers_it_again() -> TestResult {
    let mut harness = reading();
    harness
        .query_all_by_role_and_label(Role::Button, "Covered text, click to show")
        .next()
        .ok_or("the first covered text")?
        .click_accesskit();
    harness.run();
    assert!(says(&harness, SECRET));
    harness.input_mut().focused = false;
    harness.run();
    assert!(!says(&harness, SECRET));
    // Back in front, it stays covered.
    harness.input_mut().focused = true;
    harness.run();
    assert!(!says(&harness, SECRET));
    assert!(says(&harness, "pin ••••••• and ••••"));
    Ok(())
}

/// Every run of text drawn in the last frame with its format.
fn drawn_runs(shapes: &[ClippedShape]) -> Vec<(String, TextFormat)> {
    fn collect(shape: &Shape, out: &mut Vec<(String, TextFormat)>) {
        match shape {
            Shape::Text(text) => {
                let job = &text.galley.job;
                for section in &job.sections {
                    let range = section.byte_range.start.0..section.byte_range.end.0;
                    let run = job.text.get(range).unwrap_or_default().to_string();
                    out.push((run, section.format.clone()));
                }
            }
            Shape::Vec(shapes) => shapes.iter().for_each(|s| collect(s, out)),
            _ => {}
        }
    }
    let mut out = Vec::new();
    for clipped in shapes {
        collect(&clipped.shape, &mut out);
    }
    out
}

/// The format the first run drawn that holds `words` was drawn in.
fn drawn(harness: &Harness<'_, App>, words: &str) -> Result<TextFormat, String> {
    drawn_runs(&harness.output().shapes)
        .into_iter()
        .find(|(r, _)| r.contains(words))
        .map(|(_, format)| format)
        .ok_or(format!("no run {words:?}"))
}

/// The text of `note` as it is stored, and its format.
fn stored(store: &Store, note: &str) -> Result<(String, String), Box<dyn std::error::Error>> {
    let note = Notes::new(store).by_id(note)?.ok_or("the Note")?;
    Ok((note.text, note.text_format))
}

#[test]
fn cover_wraps_the_word_and_the_field_shows_it_while_the_cursor_is_in_it() -> TestResult {
    // Filed, so no card behind the dialog shows its words.
    let (store, note) = with_filed_note("hunter2 ok", "plain")?;
    let mut harness = window(&store, Some(&note));
    // A field never typed into has its cursor at the start: the first
    // word. The first format makes the text formatted at once.
    harness
        .query_all_by_role_and_label(Role::Button, "Cover")
        .next()
        .ok_or("Cover")?
        .click_accesskit();
    harness.run();
    assert_eq!(
        stored(&store, &note)?,
        ("||hunter2|| ok".into(), MARKDOWN.into())
    );
    // The cursor stays in its words, which show.
    let shown = drawn(&harness, SECRET)?;
    assert_ne!(shown.color, Color32::TRANSPARENT);
    // At the line's end the words are covered: nothing of them drawn but
    // the ground.
    harness.key_press(Key::End);
    harness.run();
    let hidden = drawn(&harness, SECRET)?;
    assert_eq!(hidden.color, Color32::TRANSPARENT);
    let grounds = [covered::ground(false), covered::ground(true)];
    assert!(grounds.contains(&hidden.background));
    // Before its marks still covered; in its words shown again.
    harness.key_press(Key::Home);
    harness.run();
    assert_eq!(drawn(&harness, SECRET)?.color, Color32::TRANSPARENT);
    for _ in 0..3 {
        harness.key_press(Key::ArrowRight);
    }
    harness.run();
    assert_ne!(drawn(&harness, SECRET)?.color, Color32::TRANSPARENT);
    Ok(())
}

#[test]
fn the_field_draws_covered_words_invisibly_unless_the_cursor_is_in_them() -> TestResult {
    let (text, accent, dim, code) = (
        Color32::BLACK,
        Color32::BLUE,
        Color32::GRAY,
        Color32::LIGHT_GRAY,
    );
    let font = egui::FontId::proportional(16.0);
    let typed = "pin ||**hunter2**|| ok";
    let colours = (text, accent, dim, code);
    let runs = |cursor: Option<(usize, usize)>| {
        let (job, _) = text_marks_view::source_job_at(typed, font.clone(), colours, false, cursor);
        job.sections
            .iter()
            .map(|s| {
                let range = s.byte_range.start.0..s.byte_range.end.0;
                let run = job.text.get(range).unwrap_or_default().to_string();
                (run, s.format.clone())
            })
            .collect::<Vec<_>>()
    };
    let colour_of = |runs: &[(String, TextFormat)], words: &str| {
        runs.iter()
            .find(|(r, _)| r == words)
            .map(|(_, f)| f.color)
            .ok_or(format!("no run {words:?}"))
    };
    // Every character where it is; the words and the marks inside drawn
    // invisibly, its own bars dimmed.
    let (job, _) = text_marks_view::source_job_at(typed, font.clone(), colours, false, None);
    assert_eq!(job.text, typed);
    let covered = runs(None);
    // The words and the marks inside are one invisible run.
    assert_eq!(
        colour_of(&covered, &format!("**{SECRET}**"))?,
        Color32::TRANSPARENT
    );
    assert_eq!(colour_of(&covered, "||")?, dim);
    // The cursor in it shows them as they are, the marks inside dimmed
    // beside its own.
    let open = runs(Some((10, 10)));
    assert_eq!(colour_of(&open, SECRET)?, text);
    assert_eq!(colour_of(&open, "||**")?, dim);
    // Not on its own marks.
    assert_eq!(
        colour_of(&runs(Some((4, 4))), &format!("**{SECRET}**"))?,
        Color32::TRANSPARENT
    );
    Ok(())
}
