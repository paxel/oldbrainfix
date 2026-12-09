//! Photos placed in a formatted text as images (obf-1183, ADR 0060): the
//! format bar's Image menu puts one of the Note's photos into the text
//! on a line of its own and it leaves the photos beside the text; "Add a
//! photo…" adds a picture file as a photo and places it; an image's ⋮
//! takes it out of the text, the photo staying beside it, and moves it
//! up and down; one the Note does not have shows a placeholder; an image
//! is never wider than its pixels nor than the text's column, and in the
//! editor's field it lies in room under its line.

// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, Utc};
use egui::accesskit::Role;
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::text_format::MARKDOWN;
use oldbrainfix_core::{Notes, OwnProfile, Places, SigningKey, Store};
use oldbrainfix_gui::{App, Selection};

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

/// A picture of `width` × `height` pixels, as a PNG.
fn png(width: u32, height: u32) -> Result<Vec<u8>, Box<dyn std::error::Error>> {
    let image = image::RgbaImage::from_pixel(width, height, image::Rgba([20, 120, 200, 255]));
    let mut out = std::io::Cursor::new(Vec::new());
    image::DynamicImage::ImageRgba8(image).write_to(&mut out, image::ImageFormat::Png)?;
    Ok(out.into_inner())
}

/// A store with a formatted Note filed in "Work" holding a photo of
/// `width` × `height` pixels, its text what `text` makes of the photo's
/// hash: the store, the Note's id and the hash.
fn with_photo(
    (width, height): (u32, u32),
    text: impl Fn(&str) -> String,
) -> Result<(Arc<Store>, String, String), Box<dyn std::error::Error>> {
    let store = device()?;
    let work = Places::new(&store).add_area("Work")?;
    let notes = Notes::new(&store);
    let note = notes
        .capture_as("draft", MARKDOWN, Some(&work.id), None)?
        .id;
    let hash = notes.add_photo(&note, &png(width, height)?)?;
    notes.edit_as(&note, &text(&hash), MARKDOWN)?;
    Ok((Arc::new(store), note, hash))
}

/// The window over `store` in English, `setup` done to it, the Note
/// `note` open in its editor.
fn editor_with(
    store: &Arc<Store>,
    note: &str,
    setup: impl FnOnce(&mut App),
) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), "en");
    setup(&mut app);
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

fn editor(store: &Arc<Store>, note: &str) -> Harness<'static, App> {
    editor_with(store, note, |_| {})
}

/// The text of `note` as it is stored.
fn stored(store: &Store, note: &str) -> Result<String, Box<dyn std::error::Error>> {
    Ok(Notes::new(store).by_id(note)?.ok_or("the Note")?.text)
}

/// The photos of `note` and those of them beside its text.
fn photos(
    store: &Store,
    note: &str,
) -> Result<(Vec<String>, Vec<String>), Box<dyn std::error::Error>> {
    let note = Notes::new(store).by_id(note)?.ok_or("the Note")?;
    let beside = note.photos_beside();
    Ok((note.photos, beside))
}

/// Where the pictures a screen reader calls `label` lie.
fn pictures(harness: &Harness<'_, App>, label: &str) -> Vec<egui::Rect> {
    harness
        .query_all_by_role_and_label(Role::Image, label)
        .map(|n| n.rect())
        .collect()
}

/// Clicks the first button `label`, as a screen reader would.
fn press(harness: &mut Harness<'_, App>, label: &str) -> TestResult {
    harness
        .query_all_by_role_and_label(Role::Button, label)
        .next()
        .ok_or(format!("{label:?}"))?
        .click_accesskit();
    harness.run();
    Ok(())
}

/// Picks `entry` in the ⋮ of the first image.
fn image_menu(harness: &mut Harness<'_, App>, entry: &str) -> TestResult {
    press(harness, "More for this photo")?;
    press(harness, entry)
}

#[test]
fn image_puts_a_photo_in_the_text_and_takes_it_from_beside_it() -> TestResult {
    let (store, note, hash) = with_photo((40, 30), |_| "Before\n\nAfter".into())?;
    let mut harness = editor(&store, &note);
    // Beside the text, as every photo was.
    assert_eq!(pictures(&harness, "Photo").len(), 1);
    press(&mut harness, "Image")?;
    // The field was never typed into: its cursor is at the start.
    press(&mut harness, "Photo 1")?;
    assert_eq!(
        stored(&store, &note)?,
        format!("![](photo:{hash})\nBefore\n\nAfter")
    );
    let (all, beside) = photos(&store, &note)?;
    assert_eq!(all, std::slice::from_ref(&hash));
    assert!(beside.is_empty());
    // Only the image shows it now, in room under its line in the field.
    let shown = pictures(&harness, "Photo");
    assert_eq!(shown.len(), 1);
    let field = harness
        .query_all_by(|n| {
            n.role() == Role::MultilineTextInput && n.value().is_some_and(|v| v.contains("photo:"))
        })
        .next()
        .ok_or("the field")?
        .rect();
    let picture = shown.first().ok_or("the image")?;
    assert!(field.top() < picture.top() && picture.bottom() <= field.bottom() + 0.5);
    Ok(())
}

#[test]
fn add_a_photo_adds_the_picture_file_and_places_it() -> TestResult {
    let store = Arc::new(device()?);
    let note = Notes::new(&store)
        .capture_as("Garden", MARKDOWN, None, None)?
        .id;
    let folder = tempfile::tempdir()?;
    let file = folder.path().join("roses.png");
    std::fs::write(&file, png(60, 40)?)?;
    let mut harness = editor_with(&store, &note, |app| {
        app.set_picture_picker(Box::new(move |_| Some(file.clone())));
    });
    press(&mut harness, "Image")?;
    press(&mut harness, "Add a photo…")?;
    let (all, beside) = photos(&store, &note)?;
    let hash = all.first().ok_or("the photo")?;
    assert!(beside.is_empty());
    assert!(stored(&store, &note)?.contains(&format!("![](photo:{hash})")));
    Ok(())
}

#[test]
fn remove_from_the_text_keeps_the_photo_beside_it() -> TestResult {
    let (store, note, hash) =
        with_photo((40, 30), |h| format!("Walk\n![Our dog](photo:{h})\nHome"))?;
    let mut harness = editor(&store, &note);
    assert_eq!(pictures(&harness, "Our dog").len(), 1);
    assert!(pictures(&harness, "Photo").is_empty());
    image_menu(&mut harness, "Remove from the text")?;
    assert_eq!(stored(&store, &note)?, "Walk\nHome");
    let (all, beside) = photos(&store, &note)?;
    assert_eq!(all, std::slice::from_ref(&hash));
    assert_eq!(beside, [hash]);
    assert!(pictures(&harness, "Our dog").is_empty());
    assert_eq!(pictures(&harness, "Photo").len(), 1);
    Ok(())
}

#[test]
fn move_up_and_move_down_pass_the_line_beside_it() -> TestResult {
    let (store, note, hash) = with_photo((40, 30), |h| format!("One\n![Dog](photo:{h})\nTwo"))?;
    let mut harness = editor(&store, &note);
    image_menu(&mut harness, "Move up")?;
    assert_eq!(
        stored(&store, &note)?,
        format!("![Dog](photo:{hash})\nOne\nTwo")
    );
    image_menu(&mut harness, "Move down")?;
    assert_eq!(
        stored(&store, &note)?,
        format!("One\n![Dog](photo:{hash})\nTwo")
    );
    image_menu(&mut harness, "Move down")?;
    assert_eq!(
        stored(&store, &note)?,
        format!("One\nTwo\n![Dog](photo:{hash})")
    );
    Ok(())
}

#[test]
fn a_photo_the_note_does_not_have_shows_a_placeholder() -> TestResult {
    // Another Note's photo, here on this computer, by its hash, and a
    // hash nothing is kept under. Both Notes are filed, out of the list
    // of Unsorted the window shows.
    let (store, note, _) = with_photo((40, 30), |_| "draft".into())?;
    let notes = Notes::new(&store);
    let place = notes.by_id(&note)?.ok_or("the Note")?.place;
    let other = notes
        .capture_as("Other", MARKDOWN, place.as_deref(), None)?
        .id;
    let theirs = notes.add_photo(&other, &png(20, 20)?)?;
    let nowhere = "a".repeat(64);
    let text = format!("![](photo:{theirs})\n\n![Grandma](photo:{nowhere})");
    notes.edit_as(&note, &text, MARKDOWN)?;
    let harness = editor(&store, &note);
    assert_eq!(pictures(&harness, "Photo not here yet").len(), 1);
    assert_eq!(pictures(&harness, "Grandma").len(), 1);
    // Nothing of the other Note's photo shows; the Note's own stays
    // beside the text.
    assert_eq!(pictures(&harness, "Photo").len(), 1);
    Ok(())
}

#[test]
fn an_image_is_no_wider_than_its_pixels_nor_than_the_column() -> TestResult {
    let (store, note, _) = with_photo((40, 30), |h| format!("Small\n![Small](photo:{h})"))?;
    let notes = Notes::new(&store);
    let wide = notes.add_photo(&note, &png(3000, 1000)?)?;
    let text = format!("{}\n![Wide](photo:{wide})", stored(&store, &note)?);
    notes.edit_as(&note, &text, MARKDOWN)?;
    let harness = editor(&store, &note);
    let small = *pictures(&harness, "Small").first().ok_or("the small one")?;
    assert!((small.width() - 40.0).abs() < 0.5, "{small:?}");
    assert!((small.height() - 30.0).abs() < 0.5, "{small:?}");
    // The wide one as wide as the text it reads in, a click on which
    // edits it, in its own proportions.
    let column = harness
        .query_all_by_role_and_label(Role::Button, "Edit")
        .map(|n| n.rect())
        .find(|r| r.contains_rect(small))
        .ok_or("the text")?;
    let wide = *pictures(&harness, "Wide").first().ok_or("the wide one")?;
    assert!(wide.width() < 3000.0);
    assert!(wide.left() >= column.left() - 0.5 && wide.right() <= column.right() + 0.5);
    assert!(
        wide.width() > column.width() - 2.0,
        "{wide:?} in {column:?}"
    );
    assert!((wide.height() * 3.0 - wide.width()).abs() < 1.0, "{wide:?}");
    Ok(())
}
