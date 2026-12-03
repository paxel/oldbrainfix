//! The Import of passwords driven headless (obf-1199, ADR 0036): File ▸
//! Import… ▸ "Passwords (CSV)…" picks the CSV export of a password
//! manager with the system's dialog, and each of its rows becomes a
//! Login in a new Area named after the file, its password, username,
//! addresses and one-time code in the Login's fields, never in its text.
//! The top says it finished, what went where behind the click, and the
//! window offers to hide the new Area from AI; a file that is no export
//! says why and makes no Area.

use std::path::PathBuf;
use std::time::Duration;

use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::logins::Logins;
use oldbrainfix_core::{Notes, Places, SigningKey, Store};
use oldbrainfix_gui::App;

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// The button in the Import dialog.
const OPEN: &str = "Passwords (CSV)…";

/// A Chrome export: two Logins, one named by its address, and a row of
/// neither a password nor an address.
const CHROME: &str = concat!(
    "name,url,username,password,note\n",
    "Example,https://example.com,emil,s3cret,Note\n",
    ",https://second.example,ann,other,\n",
    "Nothing,,ann,,\n",
);

fn store() -> Result<Store, Box<dyn std::error::Error>> {
    Ok(Store::in_memory(Box::new(chrono::Utc::now), || {
        Ok(SigningKey::from_seed([1; 32]))
    })?)
}

fn step_until(harness: &mut Harness<'_, App>, done: impl Fn(&App) -> bool) -> TestResult {
    for _ in 0..400 {
        if done(harness.state()) {
            return Ok(());
        }
        harness.step();
        std::thread::sleep(Duration::from_millis(10));
    }
    Err("the window never got there".into())
}

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label_contains(label).next().is_some()
}

/// The window, its file dialog for passwords answering `file`.
fn window(store: Store, file: Option<PathBuf>) -> Harness<'static, App> {
    let mut app = App::new(store, "en");
    app.set_import_csv_picker(Box::new(move |title| {
        assert_eq!(title, "Choose the CSV export of your passwords");
        file.clone()
    }));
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
    harness.step();
    harness
}

/// File ▸ Import… ▸ "Passwords (CSV)…", then waits for the announcement.
fn import(harness: &mut Harness<'_, App>) -> TestResult {
    harness.get_by_label("File").click();
    harness.step();
    // The menu shows its entries from its second frame (egui 0.37).
    harness.step();
    harness.get_by_label("Import…").click();
    harness.step();
    harness.step();
    // The dialog shows from its second frame (egui 0.37).
    harness.step();
    assert!(shows(
        harness,
        "Each row of a CSV export of Chrome, Google Password Manager"
    ));
    harness.get_by_label(OPEN).click_accesskit();
    harness.step();
    step_until(harness, |app| app.notice().is_some())?;
    harness.step();
    harness.step();
    Ok(())
}

#[test]
fn a_chrome_export_becomes_logins_in_a_new_area_offered_hidden_from_ai() -> TestResult {
    let root = tempfile::tempdir()?;
    let file = root.path().join("Chrome Passwords.csv");
    std::fs::write(&file, CHROME)?;
    let mut harness = window(store()?, Some(file.clone()));
    import(&mut harness)?;
    // Only that it finished, no value.
    assert_eq!(harness.state().notice(), Some("Import finished."));
    assert!(!harness.state().importing());

    let desk = harness.state().store();
    let areas = Places::new(desk).areas()?;
    let area = areas
        .iter()
        .find(|a| a.name == "From Chrome Passwords")
        .ok_or("the new Area")?
        .id
        .clone();
    let notes = Notes::new(desk).inside(&area)?;
    let mut texts: Vec<&str> = notes.iter().map(|n| n.text.as_str()).collect();
    texts.sort_unstable();
    assert_eq!(texts, ["Example\nNote", "second.example"]);
    let example = notes
        .iter()
        .find(|n| n.text.starts_with("Example"))
        .ok_or("Example")?;
    let login = Logins::new(desk).by_note(&example.id)?.ok_or("a Login")?;
    assert_eq!(login.username.as_deref(), Some("emil"));
    assert_eq!(login.password.as_deref(), Some("s3cret"));
    assert_eq!(login.addresses, ["https://example.com"]);
    assert!(Notes::new(desk).unsorted()?.is_empty());
    // The file picked stays where it was.
    assert!(file.is_file());

    // Offered once the Import ended.
    assert!(shows(&harness, "Hide the imported passwords from AI?"));
    harness.get_by_label("Hide from AI").click_accesskit();
    harness.step();
    harness.step();
    let desk = harness.state().store();
    assert!(desk.is_marked_hidden_from_ai(&area)?);
    let made = Places::new(desk).area_by_id(&area)?.ok_or("the Area")?;
    assert_eq!(made.icon.as_deref(), Some("key"));
    assert!(!shows(&harness, "Hide the imported passwords from AI?"));

    // What went where, behind the click; never a password.
    harness.get_by_label("Import finished.").click_accesskit();
    harness.step();
    harness.step();
    assert!(shows(
        &harness,
        "2 Notes went into the new Area From Chrome Passwords."
    ));
    assert!(shows(&harness, "1 row was skipped:"));
    assert!(shows(&harness, "No password and no address: 1"));
    assert!(!shows(&harness, "s3cret"));
    Ok(())
}

#[test]
fn a_file_that_is_no_password_export_makes_no_area_and_says_why() -> TestResult {
    let root = tempfile::tempdir()?;
    let file = root.path().join("list.csv");
    std::fs::write(&file, "item,count\nmilk,2\n")?;
    let mut harness = window(store()?, Some(file));
    import(&mut harness)?;
    assert_eq!(
        harness.state().notice(),
        Some("This file is no password export.")
    );
    assert!(Places::new(harness.state().store()).areas()?.is_empty());
    assert!(!shows(&harness, "Hide the imported passwords from AI?"));
    Ok(())
}
