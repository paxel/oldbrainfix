//! Underline, text colours and font sizes in formatted text (obf-1181,
//! ADR 0059): Ctrl+U underlines the word at the cursor, the format bar's
//! Text colour and Font size menus put a bracketed span on it, the bar
//! says what the cursor shows, and a text as it reads draws a colour in
//! the shade of the theme, a size as a step from the line's and
//! underlined words underlined. The bar's Line kind menu (obf-1189) puts
//! a line's kind on every line the selection touches.

// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use std::cell::RefCell;
use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, Utc};
use egui::accesskit::Role;
use egui::epaint::{ClippedShape, Shape};
use egui::{Color32, Key, Modifiers, Stroke, TextFormat};
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::markdown::Colour;
use oldbrainfix_core::text_format::MARKDOWN;
use oldbrainfix_core::{Notes, OwnProfile, Places, SigningKey, Store};
use oldbrainfix_gui::text_marks_view::{self, BoxLook};
use oldbrainfix_gui::{App, Selection, theme};

type TestResult = Result<(), Box<dyn std::error::Error>>;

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

/// A store with the Note `text` in `format` filed in "Work", and its id.
fn with_note(text: &str, format: &str) -> Result<(Arc<Store>, String), Box<dyn std::error::Error>> {
    let store = device()?;
    let work = Places::new(&store).add_area("Work")?;
    let note = Notes::new(&store).capture_as(text, format, Some(&work.id), None)?;
    Ok((Arc::new(store), note.id))
}

/// The window over `store` in English, the Note `note` open in its
/// editor.
fn editor(store: &Arc<Store>, note: &str) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), "en");
    app.select(Selection::Unsorted);
    app.select_note(note);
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

/// Whether a text field holds `text`: the editor's, as the Amend field
/// beside it holds nothing.
fn field(harness: &Harness<'_, App>, text: &str) -> bool {
    harness
        .query_all_by(move |n| {
            n.role() == Role::MultilineTextInput && n.value().as_deref() == Some(text)
        })
        .next()
        .is_some()
}

/// Gives the editor's field, holding `text`, the keyboard.
fn focus_field(harness: &mut Harness<'_, App>, text: &str) -> TestResult {
    let text = text.to_string();
    harness
        .query_all_by(move |n| {
            n.role() == Role::MultilineTextInput && n.value().as_deref() == Some(text.as_str())
        })
        .next()
        .ok_or("the field")?
        .focus();
    harness.run();
    Ok(())
}

/// The text of `note` as it is stored, and its format.
fn stored(store: &Store, note: &str) -> Result<(String, String), Box<dyn std::error::Error>> {
    let note = Notes::new(store).by_id(note)?.ok_or("the Note")?;
    Ok((note.text, note.text_format))
}

/// What the first format bar's button `label` says it shows.
fn shows(harness: &Harness<'_, App>, label: &str) -> Option<String> {
    let said = RefCell::new(Vec::new());
    let _ = harness
        .query_all_by(|n| {
            let hit = n.role() == Role::Button && n.label().as_deref() == Some(label);
            if hit {
                said.borrow_mut().push(n.value());
            }
            hit
        })
        .count();
    said.into_inner().into_iter().next().flatten()
}

/// Opens the first format bar's menu `menu` and picks `choice` in it: the
/// choice the menu brought, as a choice chip elsewhere in the dialog, an
/// Importance's "Normal", may have the same name. The menu closes.
fn pick(harness: &mut Harness<'_, App>, menu: &str, choice: &str) -> TestResult {
    let choices = |harness: &Harness<'_, App>| -> Vec<egui::Rect> {
        harness
            .query_all_by_role_and_label(Role::RadioButton, choice)
            .map(|n| n.rect())
            .collect()
    };
    let before = choices(harness);
    harness
        .query_all_by_role_and_label(Role::Button, menu)
        .next()
        .ok_or(format!("{menu:?}"))?
        .click_accesskit();
    harness.run();
    harness
        .query_all_by_role_and_label(Role::RadioButton, choice)
        .find(|n| !before.contains(&n.rect()))
        .ok_or(format!("{choice:?} in {menu:?}"))?
        .click_accesskit();
    harness.run();
    assert_eq!(choices(harness).len(), before.len(), "{menu:?} closed");
    Ok(())
}

#[test]
fn ctrl_u_underlines_the_word() -> TestResult {
    let (store, note) = with_note("milk", "plain")?;
    let mut harness = editor(&store, &note);
    focus_field(&mut harness, "milk")?;
    harness.key_press_modifiers(Modifiers::COMMAND, Key::U);
    harness.run();
    assert_eq!(stored(&store, &note)?, ("++milk++".into(), MARKDOWN.into()));
    Ok(())
}

#[test]
fn the_menus_put_a_colour_and_a_size_on_the_word_and_the_bar_says_them() -> TestResult {
    let (store, note) = with_note("buy milk", "plain")?;
    let mut harness = editor(&store, &note);
    assert_eq!(shows(&harness, "Text colour").as_deref(), Some("No colour"));
    assert_eq!(shows(&harness, "Font size").as_deref(), Some("Normal"));
    // A field never typed into has its cursor at the start: the first
    // word. The first format makes the text formatted at once.
    pick(&mut harness, "Text colour", "Red")?;
    assert_eq!(
        stored(&store, &note)?,
        ("[buy]{.red} milk".into(), MARKDOWN.into())
    );
    assert!(field(&harness, "[buy]{.red} milk"));
    assert_eq!(shows(&harness, "Text colour").as_deref(), Some("Red"));
    // The cursor stays in the span, which gets the size too.
    pick(&mut harness, "Font size", "Large")?;
    assert!(field(&harness, "[buy]{.red .large} milk"));
    assert_eq!(shows(&harness, "Font size").as_deref(), Some("Large"));
    // No colour takes the colour off, the size stays.
    pick(&mut harness, "Text colour", "No colour")?;
    assert!(field(&harness, "[buy]{.large} milk"));
    assert_eq!(shows(&harness, "Text colour").as_deref(), Some("No colour"));
    Ok(())
}

/// Whether a text field holds words with `mark` in them.
fn field_with(harness: &Harness<'_, App>, mark: &str) -> bool {
    harness
        .query_all_by(move |n| {
            n.role() == Role::MultilineTextInput && n.value().is_some_and(|v| v.contains(mark))
        })
        .next()
        .is_some()
}

#[test]
fn a_menu_opened_with_the_mouse_keeps_the_text_edited() -> TestResult {
    let (store, note) = with_note("buy milk", MARKDOWN)?;
    let mut harness = editor(&store, &note);
    harness
        .query_all_by_role_and_label(Role::Button, "Edit")
        .last()
        .ok_or("the text")?
        .click_accesskit();
    harness.run();
    assert!(field(&harness, "buy milk"));
    harness
        .query_all_by_role_and_label(Role::Button, "Text colour")
        .next()
        .ok_or("Text colour")?
        .click();
    harness.run();
    // The field still shows its Markdown under the open menu.
    assert!(field(&harness, "buy milk"));
    harness
        .query_all_by_role_and_label(Role::RadioButton, "Red")
        .next()
        .ok_or("Red")?
        .click();
    harness.run();
    assert!(field_with(&harness, "{.red}"));
    Ok(())
}

#[test]
fn no_colour_on_a_plain_text_keeps_it_plain() -> TestResult {
    let (store, note) = with_note("buy milk", "plain")?;
    let mut harness = editor(&store, &note);
    pick(&mut harness, "Text colour", "No colour")?;
    pick(&mut harness, "Font size", "Normal")?;
    assert_eq!(stored(&store, &note)?, ("buy milk".into(), "plain".into()));
    Ok(())
}

#[test]
fn the_line_kind_shows_the_cursors_line_and_normal_text_takes_it_off() -> TestResult {
    let (store, note) = with_note("buy milk\neggs", "plain")?;
    let mut harness = editor(&store, &note);
    assert_eq!(shows(&harness, "Line kind").as_deref(), Some("Normal text"));
    // The cursor at the start: the first line.
    pick(&mut harness, "Line kind", "Large heading")?;
    assert_eq!(
        stored(&store, &note)?,
        ("# buy milk\neggs".into(), MARKDOWN.into())
    );
    assert_eq!(
        shows(&harness, "Line kind").as_deref(),
        Some("Large heading")
    );
    // Over both lines, of two kinds.
    focus_field(&mut harness, "# buy milk\neggs")?;
    harness.key_press_modifiers(Modifiers::COMMAND, Key::A);
    harness.run();
    assert_eq!(shows(&harness, "Line kind").as_deref(), Some("Mixed"));
    pick(&mut harness, "Line kind", "Normal text")?;
    assert!(field(&harness, "buy milk\neggs"));
    assert_eq!(shows(&harness, "Line kind").as_deref(), Some("Normal text"));
    Ok(())
}

#[test]
fn bullets_picked_over_two_lines_bullet_both() -> TestResult {
    let (store, note) = with_note("milk\neggs", "plain")?;
    let mut harness = editor(&store, &note);
    focus_field(&mut harness, "milk\neggs")?;
    harness.key_press_modifiers(Modifiers::COMMAND, Key::A);
    harness.run();
    pick(&mut harness, "Line kind", "Bulleted list")?;
    assert!(field(&harness, "- milk\n- eggs"));
    assert_eq!(
        shows(&harness, "Line kind").as_deref(),
        Some("Bulleted list")
    );
    // The kind shown picked again changes nothing.
    pick(&mut harness, "Line kind", "Bulleted list")?;
    assert!(field(&harness, "- milk\n- eggs"));
    pick(&mut harness, "Line kind", "Normal text")?;
    assert!(field(&harness, "milk\neggs"));
    Ok(())
}

const SIZE: f32 = 16.0;

/// Draws the formatted `text` as it reads in the light or the dark
/// look, in a window of its own.
fn reading(text: &'static str, dark: bool) -> Harness<'static> {
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(600.0, 400.0))
        .build_ui(move |ui| {
            ui.style_mut().visuals = theme::visuals(dark);
            let colour = ui.visuals().text_color();
            text_marks_view::formatted_label(
                ui,
                (text, MARKDOWN, &BoxLook::default()),
                (0, text.len()),
                (Some(SIZE), colour),
                false,
            );
        });
    harness.run();
    harness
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

/// The format the run `run` was drawn in.
fn drawn(harness: &Harness<'_>, run: &str) -> Result<TextFormat, String> {
    drawn_runs(&harness.output().shapes)
        .into_iter()
        .find(|(r, _)| r == run)
        .map(|(_, format)| format)
        .ok_or(format!("no run {run:?}"))
}

#[test]
fn a_colour_reads_in_the_shade_of_the_theme() -> TestResult {
    for dark in [false, true] {
        let harness = reading("plain [warm]{.red} and [cool]{.blue}", dark);
        let text = theme::visuals(dark).text_color();
        assert_eq!(drawn(&harness, "plain ")?.color, text);
        assert_eq!(
            drawn(&harness, "warm")?.color,
            theme::text_colour(dark, Colour::Red)
        );
        assert_eq!(
            drawn(&harness, "cool")?.color,
            theme::text_colour(dark, Colour::Blue)
        );
    }
    // The core's shades, never one of the text.
    assert_eq!(
        theme::text_colour(false, Colour::Red),
        Color32::from_rgb(0xA3, 0x15, 0x15)
    );
    assert_eq!(
        theme::text_colour(true, Colour::Red),
        Color32::from_rgb(0xFF, 0x9A, 0x9A)
    );
    Ok(())
}

#[test]
fn a_size_is_a_step_from_the_line_and_the_innermost_wins() -> TestResult {
    let harness = reading(
        "plain [big]{.large} [tiny]{.small} [a [in]{.x-large} out]{.small}",
        false,
    );
    let plain = drawn(&harness, "plain ")?.font_id.size;
    let near = |got: f32, want: f32| (got - want).abs() < 0.01;
    assert!(near(drawn(&harness, "big")?.font_id.size, plain * 1.25));
    assert!(near(drawn(&harness, "tiny")?.font_id.size, plain * 0.85));
    assert!(near(drawn(&harness, "a ")?.font_id.size, plain * 0.85));
    assert!(near(drawn(&harness, "in")?.font_id.size, plain * 1.5));
    assert!(near(drawn(&harness, " out")?.font_id.size, plain * 0.85));
    Ok(())
}

#[test]
fn underlined_words_read_underlined_in_their_colour() -> TestResult {
    let harness = reading("plain ++under++ [++both++]{.green}", false);
    assert_eq!(drawn(&harness, "plain ")?.underline, Stroke::NONE);
    let under = drawn(&harness, "under")?;
    assert_eq!(under.underline, Stroke::new(1.0, under.color));
    let both = drawn(&harness, "both")?;
    let green = theme::text_colour(false, Colour::Green);
    assert_eq!(both.color, green);
    assert_eq!(both.underline, Stroke::new(1.0, green));
    Ok(())
}

/// The runs of `job` with their formats.
fn job_runs(job: &egui::text::LayoutJob) -> Vec<(String, TextFormat)> {
    job.sections
        .iter()
        .map(|s| {
            let range = s.byte_range.start.0..s.byte_range.end.0;
            let run = job.text.get(range).unwrap_or_default().to_string();
            (run, s.format.clone())
        })
        .collect()
}

#[test]
fn the_field_shows_the_words_styled_and_their_marks_dimmed() -> TestResult {
    let (text, accent, dim, code) = (
        Color32::BLACK,
        Color32::BLUE,
        Color32::GRAY,
        Color32::LIGHT_GRAY,
    );
    let font = egui::FontId::proportional(SIZE);
    for dark in [false, true] {
        let typed = "[a [in]{.blue .large} b]{.red} ++under++ plain";
        let (job, _) =
            text_marks_view::source_job(typed, font.clone(), (text, accent, dim, code), dark);
        // Every byte where it is.
        assert_eq!(job.text, typed);
        let runs = job_runs(&job);
        let run = |words: &str| {
            runs.iter()
                .find(|(r, _)| r == words)
                .map(|(_, f)| f.clone())
                .ok_or(format!("no run {words:?}"))
        };
        let red = theme::text_colour(dark, Colour::Red);
        assert_eq!(run("a ")?.color, red);
        assert_eq!(run(" b")?.color, red);
        // The inner span's colour and size.
        let inner = run("in")?;
        assert_eq!(inner.color, theme::text_colour(dark, Colour::Blue));
        assert!((inner.font_id.size - SIZE * 1.25).abs() < 0.01);
        assert_eq!(run("under")?.underline, Stroke::new(1.0, text));
        assert_eq!(run("++")?.color, dim);
        assert_eq!(run("]{.red}")?.color, dim);
        assert_eq!(run(" plain")?.color, text);
        assert_eq!(run(" plain")?.font_id.size, SIZE);
    }
    Ok(())
}
