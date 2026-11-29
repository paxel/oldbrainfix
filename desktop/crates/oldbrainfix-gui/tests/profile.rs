//! The own Profile driven headless (ADR 0017): the Profile dialog of the
//! Sync menu (#145) in its order, the name typed, a picture chosen and its
//! square picked, and Backups and People in dialogs of their own.

use egui::accesskit::Role;
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::profile::{self, OwnProfile};
use oldbrainfix_core::{SigningKey, Store};
use oldbrainfix_gui::login::{self, Login};
use oldbrainfix_gui::{App, Page, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// A store whose own Profile came from the login "Ada Lovelace".
fn store() -> Result<Store, Box<dyn std::error::Error>> {
    let store = Store::in_memory(Box::new(chrono::Utc::now), || {
        Ok(SigningKey::from_seed([4; 32]))
    })?;
    let ada = Login {
        name: "Ada Lovelace".into(),
        picture: None,
    };
    login::apply_defaults(&store, &ada, "desk")?;
    Ok(store)
}

fn window(app: App) -> Harness<'static, App> {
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

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label_contains(label).next().is_some()
}

fn click(harness: &mut Harness<'_, App>, label: &str) {
    harness.get_by_label(label).click_accesskit();
    // The Sync view keeps drawing while it hosts.
    harness.step();
    harness.step();
    // A dialog shows from its second frame (egui 0.37).
    harness.step();
}

/// A PNG of `width` × `height`, red on the left half, blue on the right.
fn halves(width: u32, height: u32) -> Result<Vec<u8>, Box<dyn std::error::Error>> {
    let image = image::RgbImage::from_fn(width, height, |x, _| {
        if x < width / 2 {
            image::Rgb([255, 0, 0])
        } else {
            image::Rgb([0, 0, 255])
        }
    });
    let mut out = std::io::Cursor::new(Vec::new());
    image::DynamicImage::ImageRgb8(image).write_to(&mut out, image::ImageFormat::Png)?;
    Ok(out.into_inner())
}

/// Picks `entry` of the menu bar's `menu`.
fn menu(harness: &mut Harness<'_, App>, menu: &str, entry: &str) {
    harness.get_by_label(menu).click();
    harness.run();
    harness.get_by_label(entry).click();
    harness.step();
    harness.step();
    // A dialog shows from its second frame (egui 0.37).
    harness.step();
}

#[test]
fn the_sync_menu_opens_the_profile_and_backups_and_people_on_their_own() -> TestResult {
    let mut harness = window(App::new(store()?, "en"));
    assert_eq!(harness.state().selection(), &Selection::Agenda);
    // Nothing of it on the main window.
    assert!(!shows(&harness, "Settings"));
    assert!(!shows(&harness, "Change the picture"));
    menu(&mut harness, "Sync", "Profile");
    assert_eq!(harness.state().page(), Some(Page::Profile));
    assert_eq!(harness.state().selection(), &Selection::Agenda);

    // Picture, name and code, without Backups, Devices or settings.
    let code = OwnProfile::new(harness.state().store())
        .code()?
        .ok_or("a code")?;
    assert_eq!(code.len(), 9);
    let top = |label: &str| harness.get_by_label_contains(label).rect().top();
    let order = [
        top("Change the picture"),
        harness
            .get_by_role_and_label(Role::TextInput, "Name")
            .rect()
            .top(),
        top(&code),
    ];
    let mut sorted = order;
    sorted.sort_by(f32::total_cmp);
    assert_eq!(order, sorted);
    assert!(harness.query_all_by_value("Ada Lovelace").next().is_some());
    for gone in [
        "Set up Backups",
        "Your Devices",
        "Settings of this Device",
        "Sync with another Device",
    ] {
        assert!(!shows(&harness, gone), "{gone}");
    }

    // Closed, Backups and People open from the menu the same way.
    click(&mut harness, "Close Profile");
    assert_eq!(harness.state().page(), None);
    menu(&mut harness, "Sync", "Backups…");
    assert_eq!(harness.state().page(), Some(Page::Backups));
    assert!(shows(&harness, "Set up Backups"));
    assert!(!shows(&harness, "Change the picture"));
    harness.key_press(egui::Key::Escape);
    harness.run();
    assert_eq!(harness.state().page(), None);
    menu(&mut harness, "Sync", "People");
    assert_eq!(harness.state().page(), Some(Page::People));
    assert!(shows(&harness, "Add a person from a link"));
    assert!(!shows(&harness, "Set up Backups"));
    Ok(())
}

#[test]
fn the_login_name_gives_the_initials_of_the_placeholder() -> TestResult {
    let store = store()?;
    let profile = OwnProfile::new(&store).get()?.ok_or("a Profile")?;
    assert_eq!(profile::initials(&profile.name), "AL");
    let mut app = App::new(store, "en");
    app.open(Page::Profile);
    let harness = window(app);
    assert!(shows(&harness, "Profile"));
    Ok(())
}

#[test]
fn a_typed_name_is_kept_sanitised() -> TestResult {
    let mut app = App::new(store()?, "en");
    app.open(Page::Profile);
    let mut harness = window(app);
    harness
        .get_by_role_and_label(Role::TextInput, "Name")
        .click();
    harness.run();
    harness.key_press_modifiers(egui::Modifiers::COMMAND, egui::Key::A);
    harness.run();
    harness
        .get_by(|n| n.is_focused())
        .type_text("\u{202E}Grace\u{200B} Hopper ");
    harness.run();
    harness.key_press(egui::Key::Enter);
    harness.run();
    let kept = OwnProfile::new(harness.state().store())
        .get()?
        .ok_or("a Profile")?;
    assert_eq!((kept.name.as_str(), kept.version), ("Grace Hopper", 2));
    assert!(harness.query_all_by_value("Grace Hopper").next().is_some());

    // An empty name shows as "No name".
    harness
        .get_by_role_and_label(Role::TextInput, "Name")
        .click();
    harness.run();
    harness.key_press_modifiers(egui::Modifiers::COMMAND, egui::Key::A);
    harness.run();
    harness.key_press(egui::Key::Backspace);
    harness.key_press(egui::Key::Enter);
    harness.run();
    let kept = OwnProfile::new(harness.state().store())
        .get()?
        .ok_or("a Profile")?;
    assert_eq!(kept.name, "");
    // The empty field shows "No name"; found or it fails.
    harness.get_by(|n| n.placeholder() == Some("No name"));
    Ok(())
}

#[test]
fn a_chosen_picture_is_cropped_to_a_square_and_kept() -> TestResult {
    let dir = tempfile::tempdir()?;
    let file = dir.path().join("me.png");
    std::fs::write(&file, halves(600, 400)?)?;
    let mut app = App::new(store()?, "en");
    let picked = file.clone();
    app.set_picture_picker(Box::new(move |title| {
        assert_eq!(title, "Choose a picture");
        Some(picked.clone())
    }));
    app.open(Page::Profile);
    let mut harness = window(app);
    click(&mut harness, "Choose a picture");
    assert!(shows(&harness, "Choose the square"));
    // Leaving keeps the picture as it was.
    click(&mut harness, "Cancel");
    assert!(!shows(&harness, "Choose the square"));
    assert_eq!(
        OwnProfile::new(harness.state().store())
            .get()?
            .ok_or("a Profile")?
            .picture,
        None
    );

    click(&mut harness, "Choose a picture");
    click(&mut harness, "Use this part");
    let kept = OwnProfile::new(harness.state().store())
        .get()?
        .ok_or("a Profile")?;
    let picture = kept.picture.ok_or("a picture")?;
    assert_eq!(&picture[..2], &[0xFF, 0xD8]);
    assert_eq!(profile::picture_size(&picture), Some((256, 256)));
    assert_eq!(kept.version, 2);

    // And back to the initials.
    click(&mut harness, "Show initials instead");
    let kept = OwnProfile::new(harness.state().store())
        .get()?
        .ok_or("a Profile")?;
    assert_eq!((kept.picture, kept.version), (None, 3));
    Ok(())
}

#[test]
fn a_file_that_is_no_picture_is_refused() -> TestResult {
    let dir = tempfile::tempdir()?;
    let file = dir.path().join("notes.png");
    std::fs::write(&file, b"not a picture")?;
    let mut app = App::new(store()?, "en");
    app.set_picture_picker(Box::new(move |_| Some(file.clone())));
    app.open(Page::Profile);
    let mut harness = window(app);
    click(&mut harness, "Choose a picture");
    // Only that it was not set; the click opens why and what to do.
    assert_eq!(harness.state().notice(), Some("The picture was not set."));
    assert!(!shows(&harness, "Choose the square"));
    click(&mut harness, "The picture was not set.");
    assert!(shows(&harness, "Picture not set"));
    assert!(shows(
        &harness,
        "This picture cannot be read. Pick another picture, or take a new photo."
    ));
    Ok(())
}

#[test]
fn the_profile_dialog_speaks_german() -> TestResult {
    let mut app = App::new(store()?, "de");
    app.open(Page::Profile);
    let harness = window(app);
    for label in ["Profil", "Dein Code", "Profil schließen"] {
        assert!(shows(&harness, label), "{label}");
    }
    Ok(())
}

// ------------------------------------------- between one's own Devices

/// A phone of the same user with a Profile of its own, named by the user.
fn phone(name: &str) -> Result<Store, Box<dyn std::error::Error>> {
    let store = Store::in_memory(Box::new(chrono::Utc::now), || {
        Ok(SigningKey::from_seed([5; 32]))
    })?;
    let own = OwnProfile::new(&store);
    own.apply_defaults("Pixel", None)?;
    own.rename(name)?;
    Ok(store)
}

/// The phone joins the desktop's host once, as Pairing does.
fn pair(phone: &Store, desk: &Store) -> TestResult {
    use oldbrainfix_core::lan::{answer_sync, apply_answer, sync_request};
    let request = sync_request(phone, &desk.version_vector()?, "Phone", "", "")?;
    let (answer, _) = answer_sync(desk, &request, "Desk")?.ok_or("an answer")?;
    apply_answer(phone, &answer)?;
    Ok(())
}

/// The desktop's Profile named Ada by the user, paired with a phone whose
/// Profile is Ada L.: "Which one is you?" waits on both.
fn met() -> Result<(Store, Store), Box<dyn std::error::Error>> {
    let desk = store()?;
    OwnProfile::new(&desk).rename("Ada")?;
    let phone = phone("Ada L.")?;
    pair(&phone, &desk)?;
    Ok((desk, phone))
}

fn id(store: &Store) -> Result<String, Box<dyn std::error::Error>> {
    Ok(OwnProfile::new(store).get()?.ok_or("a Profile")?.id)
}

#[test]
fn two_profiles_meeting_ask_which_one_is_you_showing_both() -> TestResult {
    let (desk, phone) = met()?;
    let phone_code = OwnProfile::new(&phone).code()?.ok_or("a code")?;
    let desk_code = OwnProfile::new(&desk).code()?.ok_or("a code")?;
    let mut harness = window(App::new(desk, "en"));
    assert!(shows(&harness, "Which one is you?"));
    for label in [
        "Ada",
        "Ada L.",
        phone_code.as_str(),
        desk_code.as_str(),
        "On this Device",
        "On the other Device",
    ] {
        assert!(shows(&harness, label), "{label}");
    }
    // The phone's Profile is me: this Device takes it over.
    harness
        .get_all_by_label("This is me")
        .nth(1)
        .ok_or("two choices")?
        .click_accesskit();
    harness.step();
    harness.step();
    assert!(!shows(&harness, "Which one is you?"));
    let store = harness.state().store();
    assert_eq!(id(store)?, id(&phone)?);
    assert_eq!(OwnProfile::new(store).code()?, Some(phone_code));
    Ok(())
}

#[test]
fn later_leaves_the_question_in_the_profile_dialog() -> TestResult {
    let (desk, phone) = met()?;
    let mut harness = window(App::new(desk, "en"));
    click(&mut harness, "Later");
    assert!(!shows(&harness, "On the other Device"));
    assert!(
        OwnProfile::new(harness.state().store())
            .question()?
            .is_some()
    );

    menu(&mut harness, "Sync", "Profile");
    assert!(shows(
        &harness,
        "Your Devices have two Profiles. Pick yours."
    ));
    click(&mut harness, "Which one is you?");
    assert!(shows(&harness, "On the other Device"));
    harness
        .get_all_by_label("This is me")
        .next()
        .ok_or("two choices")?
        .click_accesskit();
    harness.step();
    harness.step();
    let store = harness.state().store();
    assert!(OwnProfile::new(store).question()?.is_none());
    assert_eq!(OwnProfile::new(store).aliases()?, vec![id(&phone)?]);
    assert!(!shows(
        &harness,
        "Your Devices have two Profiles. Pick yours."
    ));
    Ok(())
}

#[test]
fn a_name_changed_on_the_phone_shows_here_at_once() -> TestResult {
    use std::sync::Arc;
    use std::sync::atomic::{AtomicU64, Ordering};
    let desk = Arc::new(store()?);
    let phone = phone("Ada")?;
    pair(&phone, &desk)?;
    let changes = Arc::new(AtomicU64::new(0));
    let mut app = App::new(desk.clone(), "en");
    app.watch_changes(changes.clone());
    app.open(Page::Profile);
    let mut harness = window(app);
    assert!(harness.query_all_by_value("Ada").next().is_some());

    OwnProfile::new(&phone).rename("Ada Lovelace")?;
    pair(&phone, &desk)?;
    changes.fetch_add(1, Ordering::SeqCst);
    harness.run();
    assert!(harness.query_all_by_value("Ada Lovelace").next().is_some());
    Ok(())
}
