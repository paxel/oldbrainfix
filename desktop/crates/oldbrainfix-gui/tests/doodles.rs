//! Doodles on the words of a formatted text (obf-1184, ADR 0061): the
//! format bar's Ring puts `[word]{.ring}` on the word at the cursor and
//! takes it off again; Arrow keeps its start and Put the arrow its end;
//! the field's right-click menu removes a ring or an arrow. A text as it
//! reads draws a ring around its words and an arrow from words to words
//! where they are laid out, so at another width they go with their
//! words, and an arrow missing an end draws nothing.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing,
    clippy::arithmetic_side_effects,
    clippy::string_slice
)]

use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, Utc};
use egui::accesskit::{Role, Toggled};
use egui::epaint::{ClippedShape, ColorMode, Shape};
use egui::text::CCursor;
use egui::{Key, Pos2, Rect};
use egui_kittest::Harness;
use egui_kittest::kittest::{NodeT, Queryable};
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
        .with_size(egui::vec2(1280.0, 1000.0))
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

/// The text field holding `text`.
fn field<'a>(harness: &'a Harness<'_, App>, text: &str) -> Option<egui_kittest::Node<'a>> {
    let text = text.to_string();
    harness
        .query_all_by(move |n| {
            n.role() == Role::MultilineTextInput && n.value().as_deref() == Some(text.as_str())
        })
        .next()
}

/// The text of `note` as it is stored, and its format.
fn stored(store: &Store, note: &str) -> Result<(String, String), Box<dyn std::error::Error>> {
    let note = Notes::new(store).by_id(note)?.ok_or("the Note")?;
    Ok((note.text, note.text_format))
}

/// Clicks the first button `label`: the format bar's of the Note's text,
/// as the Amend field's bar comes after it.
fn button(harness: &mut Harness<'_, App>, label: &str) -> TestResult {
    harness
        .query_all_by_role_and_label(Role::Button, label)
        .next()
        .ok_or(format!("{label:?}"))?
        .click_accesskit();
    harness.run();
    Ok(())
}

/// Whether the first button `label` is shown pressed.
fn pressed(harness: &Harness<'_, App>, label: &str) -> bool {
    harness
        .query_all_by_role_and_label(Role::Button, label)
        .next()
        .is_some_and(|n| n.accesskit_node().toggled() == Some(Toggled::True))
}

/// Edits the formatted text the Note dialog shows as it reads.
fn edit(harness: &mut Harness<'_, App>) -> TestResult {
    harness
        .query_all_by_role_and_label(Role::Button, "Edit")
        .last()
        .ok_or("the text")?
        .click_accesskit();
    harness.run();
    Ok(())
}

#[test]
fn ring_puts_a_ring_on_the_word_at_the_cursor_and_takes_it_off() -> TestResult {
    let (store, note) = with_note("buy milk", "plain")?;
    let mut harness = editor(&store, &note);
    // A field never typed into has its cursor at the start: the first
    // word. The first format makes the text formatted at once.
    button(&mut harness, "Ring")?;
    assert_eq!(
        stored(&store, &note)?,
        ("[buy]{.ring} milk".into(), MARKDOWN.into())
    );
    assert!(field(&harness, "[buy]{.ring} milk").is_some());
    // In the ringed word it shows pressed, and takes the ring off.
    assert!(pressed(&harness, "Ring"));
    button(&mut harness, "Ring")?;
    assert!(field(&harness, "buy milk").is_some());
    assert!(!pressed(&harness, "Ring"));
    Ok(())
}

#[test]
fn arrow_takes_its_start_then_its_end() -> TestResult {
    let (store, note) = with_note("buy milk", "plain")?;
    let mut harness = editor(&store, &note);
    // Its start: the word at the cursor. Nothing is written yet.
    button(&mut harness, "Arrow")?;
    assert_eq!(stored(&store, &note)?, ("buy milk".into(), "plain".into()));
    assert!(
        harness
            .query_all_by_value("Select the words the arrow points to")
            .next()
            .is_some()
    );
    // Its end: the word at the cursor then.
    harness.key_press(Key::End);
    harness.run();
    button(&mut harness, "Put the arrow")?;
    assert!(field(&harness, "[buy]{.from-1} [milk]{.to-1}").is_some());
    assert_eq!(stored(&store, &note)?.1, MARKDOWN);
    // The line under the bar is gone.
    assert!(
        harness
            .query_all_by_role_and_label(Role::Button, "Put the arrow")
            .next()
            .is_none()
    );
    Ok(())
}

#[test]
fn esc_and_cancel_drop_an_arrow_not_put_on() -> TestResult {
    let (store, note) = with_note("buy milk", "plain")?;
    let mut harness = editor(&store, &note);
    button(&mut harness, "Arrow")?;
    button(&mut harness, "Cancel")?;
    assert!(
        harness
            .query_all_by_role_and_label(Role::Button, "Put the arrow")
            .next()
            .is_none()
    );
    button(&mut harness, "Arrow")?;
    harness.key_press(Key::Escape);
    harness.run();
    assert!(
        harness
            .query_all_by_role_and_label(Role::Button, "Put the arrow")
            .next()
            .is_none()
    );
    // Esc cancelled the arrow, not the Note: its field is still there.
    assert!(field(&harness, "buy milk").is_some());
    assert_eq!(stored(&store, &note)?, ("buy milk".into(), "plain".into()));
    Ok(())
}

/// Right-clicks the field holding `text` and picks the menu's `entry`:
/// the field's middle is past its one short line, so its cursor goes to
/// the line's end.
fn remove_by_menu(harness: &mut Harness<'_, App>, text: &str, entry: &str) -> TestResult {
    field(harness, text).ok_or("the field")?.click_secondary();
    harness.run();
    harness
        .query_all_by_role_and_label(Role::Button, entry)
        .last()
        .ok_or(format!("{entry:?}"))?
        .click();
    harness.run();
    Ok(())
}

#[test]
fn the_right_click_menu_removes_a_ring_and_an_arrow() -> TestResult {
    let (store, note) = with_note("buy [milk]{.ring}", MARKDOWN)?;
    let mut harness = editor(&store, &note);
    edit(&mut harness)?;
    remove_by_menu(&mut harness, "buy [milk]{.ring}", "Remove ring")?;
    assert!(field(&harness, "buy milk").is_some());

    let (store, note) = with_note("[buy]{.from-1} [milk]{.to-1}", MARKDOWN)?;
    let mut harness = editor(&store, &note);
    edit(&mut harness)?;
    remove_by_menu(&mut harness, "[buy]{.from-1} [milk]{.to-1}", "Remove arrow")?;
    assert!(field(&harness, "buy milk").is_some());
    Ok(())
}

const SIZE: f32 = 16.0;

/// Draws the formatted `text` as it reads, in the light look, in a
/// window `width` wide.
fn reading(text: &'static str, width: f32) -> Harness<'static> {
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(width, 600.0))
        .build_ui(move |ui| {
            ui.style_mut().visuals = theme::visuals(false);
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

/// Every line drawn in the doodles' ink in the last frame: its points.
fn inked(shapes: &[ClippedShape], dark: bool) -> Vec<Vec<Pos2>> {
    fn collect(shape: &Shape, ink: egui::Color32, out: &mut Vec<Vec<Pos2>>) {
        match shape {
            Shape::Path(path) if path.stroke.color == ColorMode::Solid(ink) => {
                out.push(path.points.clone());
            }
            Shape::Vec(shapes) => shapes.iter().for_each(|s| collect(s, ink, out)),
            _ => {}
        }
    }
    let ink = theme::doodle_ink(dark);
    let mut out = Vec::new();
    for clipped in shapes {
        collect(&clipped.shape, ink, &mut out);
    }
    out
}

/// Where the words `words` were drawn in the last frame, on one row.
fn drawn_at(shapes: &[ClippedShape], words: &str) -> Option<Rect> {
    fn find(shape: &Shape, words: &str) -> Option<Rect> {
        match shape {
            Shape::Text(text) => {
                let all = text.galley.text();
                let byte = all.find(words)?;
                let first = all[..byte].chars().count();
                let last = first + words.chars().count();
                let at = |i| text.galley.pos_from_cursor(CCursor::new(i));
                // From inside its first letter: at a wrap the place
                // before a word is the end of the row above.
                let rect = at(first + 1).union(at(last));
                Some(rect.translate(text.pos.to_vec2()))
            }
            Shape::Vec(shapes) => shapes.iter().find_map(|s| find(s, words)),
            _ => None,
        }
    }
    shapes.iter().find_map(|c| find(&c.shape, words))
}

/// The smallest rectangle holding `points`.
fn bounds(points: &[Pos2]) -> Rect {
    Rect::from_points(points)
}

const LONG: &str = "one two three four five six seven eight nine ten eleven twelve \
                    [thirteen]{.ring} fourteen";

#[test]
fn a_ring_goes_with_its_words_at_another_width() {
    let mut centres = Vec::new();
    for width in [900.0, 220.0] {
        let harness = reading(LONG, width);
        let shapes = &harness.output().shapes;
        let words = drawn_at(shapes, "thirteen").expect("the words");
        let rings = inked(shapes, false);
        assert_eq!(rings.len(), 1, "one ring at {width}");
        let ring = bounds(&rings[0]);
        // Around the words, a little wider and taller than they are.
        assert!(ring.contains(words.left_center() + egui::vec2(1.0, 0.0)));
        assert!(ring.contains(words.right_center() - egui::vec2(1.0, 0.0)));
        assert!(ring.width() > words.width() && ring.width() < words.width() + 40.0);
        assert!(
            (ring.center() - words.center()).length() < 6.0,
            "at {width}"
        );
        centres.push(ring.center());
    }
    // The words wrap onto another row at the narrow width, the ring with
    // them.
    assert!((centres[0] - centres[1]).length() > 20.0, "{centres:?}");
}

#[test]
fn an_arrow_runs_from_its_words_to_its_words_at_any_width() {
    const TEXT: &str = "[one]{.from-1} two three four five six seven eight nine ten \
                        eleven [twelve]{.to-1} thirteen";
    let mut ends = Vec::new();
    for width in [900.0, 220.0] {
        let harness = reading(TEXT, width);
        let shapes = &harness.output().shapes;
        let from = drawn_at(shapes, "one").expect("its start");
        let to = drawn_at(shapes, "twelve").expect("its end");
        let lines = inked(shapes, false);
        // The curve and its head.
        assert_eq!(lines.len(), 2, "at {width}");
        let curve = &lines[0];
        let (first, last) = (curve[0], curve[curve.len() - 1]);
        assert!(from.expand(8.0).contains(first), "{first:?} {from:?}");
        assert!(to.expand(8.0).contains(last), "{last:?} {to:?}");
        // The head's tip is the curve's end.
        assert!(lines[1].contains(&last));
        ends.push(last);
    }
    assert!((ends[0] - ends[1]).length() > 20.0, "{ends:?}");
}

#[test]
fn an_arrow_missing_an_end_draws_nothing() {
    let harness = reading("[one]{.from-1} two three", 600.0);
    assert!(inked(&harness.output().shapes, false).is_empty());
    let harness = reading("[one]{.from-1} two [three]{.from-2}", 600.0);
    assert!(inked(&harness.output().shapes, false).is_empty());
}

#[test]
fn the_note_dialog_draws_a_ring_as_it_reads_and_while_edited() -> TestResult {
    let (store, note) = with_note("buy [milk]{.ring}", MARKDOWN)?;
    let mut harness = editor(&store, &note);
    let dark = harness.ctx.theme() == egui::Theme::Dark;
    assert!(!inked(&harness.output().shapes, dark).is_empty());
    edit(&mut harness)?;
    assert!(field(&harness, "buy [milk]{.ring}").is_some());
    assert!(!inked(&harness.output().shapes, dark).is_empty());
    Ok(())
}
