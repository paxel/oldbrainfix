//! Coloured highlights in formatted text (obf-1182, ADR 0059): the
//! format bar's Highlight menu puts `==…==` on the word at the cursor,
//! its colour after it, and No highlight takes it off; the bar says what
//! the cursor shows; a text as it reads and the editor's field draw the
//! ground in the shade of the theme, and a place a find found on one is
//! underlined beside its tint.

// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use std::cell::RefCell;
use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, Utc};
use egui::accesskit::Role;
use egui::epaint::{ClippedShape, Shape};
use egui::{Color32, Stroke, TextFormat};
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::markdown::{Colour, Highlight};
use oldbrainfix_core::text_format::MARKDOWN;
use oldbrainfix_core::{Notes, OwnProfile, Places, SigningKey, Store};
use oldbrainfix_gui::find_marks::{self, FindMarks};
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
/// choice the menu brought, as a choice chip elsewhere in the dialog may
/// have the same name. The menu closes.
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
fn the_menu_puts_a_highlight_on_the_word_and_the_bar_says_it() -> TestResult {
    let (store, note) = with_note("buy milk", "plain")?;
    let mut harness = editor(&store, &note);
    assert_eq!(
        shows(&harness, "Highlight").as_deref(),
        Some("No highlight")
    );
    // A field never typed into has its cursor at the start: the first
    // word. The first format makes the text formatted at once.
    pick(&mut harness, "Highlight", "Yellow")?;
    assert_eq!(
        stored(&store, &note)?,
        ("==buy== milk".into(), MARKDOWN.into())
    );
    assert!(field(&harness, "==buy== milk"));
    assert_eq!(shows(&harness, "Highlight").as_deref(), Some("Yellow"));
    // The cursor stays in the highlight, which changes its colour.
    pick(&mut harness, "Highlight", "Green")?;
    assert!(field(&harness, "==buy=={.green} milk"));
    assert_eq!(shows(&harness, "Highlight").as_deref(), Some("Green"));
    // The text colour is its own, beside it.
    assert_eq!(shows(&harness, "Text colour").as_deref(), Some("No colour"));
    // No highlight takes it off.
    pick(&mut harness, "Highlight", "No highlight")?;
    assert!(field(&harness, "buy milk"));
    assert_eq!(
        shows(&harness, "Highlight").as_deref(),
        Some("No highlight")
    );
    Ok(())
}

#[test]
fn no_highlight_on_a_plain_text_keeps_it_plain() -> TestResult {
    let (store, note) = with_note("buy milk", "plain")?;
    let mut harness = editor(&store, &note);
    pick(&mut harness, "Highlight", "No highlight")?;
    assert_eq!(stored(&store, &note)?, ("buy milk".into(), "plain".into()));
    Ok(())
}

const SIZE: f32 = 16.0;

/// Draws the formatted `text` as it reads in the light or the dark
/// look, in a window of its own, the places `found` finds marked as a
/// search marks them.
fn reading(text: &'static str, dark: bool, found: Option<&'static str>) -> Harness<'static> {
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(600.0, 400.0))
        .build_ui(move |ui| {
            ui.style_mut().visuals = theme::visuals(dark);
            let colour = ui.visuals().text_color();
            let marks = found.map(|query| {
                Arc::new(FindMarks {
                    query: query.to_string(),
                    ..FindMarks::default()
                })
            });
            find_marks::with(ui, marks, |ui| {
                text_marks_view::formatted_label(
                    ui,
                    (text, MARKDOWN, &BoxLook::default()),
                    (0, text.len()),
                    (Some(SIZE), colour),
                    false,
                );
            });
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
fn a_highlight_reads_on_the_ground_of_the_theme() -> TestResult {
    for dark in [false, true] {
        let harness = reading(
            "plain ==warm== and ==cool=={.blue} ==a *b* c=={.pink}",
            dark,
            None,
        );
        let text = theme::visuals(dark).text_color();
        let plain = drawn(&harness, "plain ")?;
        assert_eq!(plain.background, Color32::TRANSPARENT);
        let warm = drawn(&harness, "warm")?;
        assert_eq!(
            warm.background,
            theme::highlight_ground(dark, Highlight::Yellow)
        );
        // The words keep their colour.
        assert_eq!(warm.color, text);
        assert_eq!(
            drawn(&harness, "cool")?.background,
            theme::highlight_ground(dark, Highlight::Blue)
        );
        // A format inside one is on its ground too.
        let pink = theme::highlight_ground(dark, Highlight::Pink);
        assert_eq!(drawn(&harness, "a ")?.background, pink);
        assert_eq!(drawn(&harness, "b")?.background, pink);
    }
    // The core's grounds, never one of a find's tints.
    assert_eq!(
        theme::highlight_ground(false, Highlight::Yellow),
        Color32::from_rgb(0xFF, 0xF1, 0x76)
    );
    assert_eq!(
        theme::highlight_ground(true, Highlight::Yellow),
        Color32::from_rgb(0x6B, 0x5B, 0x00)
    );
    Ok(())
}

#[test]
fn a_place_found_on_a_highlight_is_underlined_beside_its_tint() -> TestResult {
    for dark in [false, true] {
        let harness = reading("==warm== and warm", dark, Some("warm"));
        let runs = drawn_runs(&harness.output().shapes);
        let warm: Vec<&TextFormat> = runs
            .iter()
            .filter(|(r, _)| r == "warm")
            .map(|(_, f)| f)
            .collect();
        let text = theme::visuals(dark).text_color();
        let tint = find_marks::tint(dark, false);
        // On the highlight: the tint and a thick line under it.
        let on = warm.first().ok_or("the first warm")?;
        assert_eq!(on.background, tint);
        assert_eq!(
            on.underline,
            Stroke::new(find_marks::FOUND_ON_HIGHLIGHT, text)
        );
        // Elsewhere the tint alone, as before.
        let off = warm.get(1).ok_or("the second warm")?;
        assert_eq!(off.background, tint);
        assert_eq!(off.underline, Stroke::NONE);
    }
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
fn the_field_shows_the_ground_behind_the_words_and_their_marks() -> TestResult {
    let (text, accent, dim, code) = (
        Color32::BLACK,
        Color32::BLUE,
        Color32::GRAY,
        Color32::LIGHT_GRAY,
    );
    let font = egui::FontId::proportional(SIZE);
    for dark in [false, true] {
        let typed = "==a **b** [c]{.red .large} d=={.green} plain";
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
        let green = theme::highlight_ground(dark, Highlight::Green);
        assert_eq!(run("a ")?.background, green);
        assert_eq!(run("a ")?.color, text);
        // The marks among its words dimmed on its ground.
        let bold = run("**")?;
        assert_eq!((bold.color, bold.background), (dim, green));
        // A colour and a size inside it keep theirs, on its ground.
        let c = run("c")?;
        assert_eq!(c.background, green);
        assert_eq!(c.color, theme::text_colour(dark, Colour::Red));
        assert!((c.font_id.size - SIZE * 1.25).abs() < 0.01);
        // Its own marks bare.
        let open = run("==")?;
        assert_eq!((open.color, open.background), (dim, Color32::TRANSPARENT));
        let close = run("=={.green}")?;
        assert_eq!((close.color, close.background), (dim, Color32::TRANSPARENT));
        assert_eq!(run(" plain")?.background, Color32::TRANSPARENT);
        assert_eq!(run(" plain")?.font_id.size, SIZE);

        // A place a find found in the field is underlined on it.
        let mut marked = job.clone();
        let at = typed.find('a').ok_or("a")?;
        find_marks::mark_job(&mut marked, &[(at, at + 1, false)], dark);
        let a = job_runs(&marked)
            .into_iter()
            .find(|(r, _)| r == "a")
            .map(|(_, f)| f)
            .ok_or("the run a")?;
        assert_eq!(a.background, find_marks::tint(dark, false));
        assert_eq!(
            a.underline,
            Stroke::new(find_marks::FOUND_ON_HIGHLIGHT, text)
        );
    }
    Ok(())
}
