//! People in and out of vCard files driven headless (obf-1242): File ▸
//! Import… ▸ "A vCard file (.vcf)…" makes a Person of each card in the
//! Area for people, made as "People", its birthday with its yearly
//! Routine; "Export people as vCard…" saves every Person into one vCard
//! 3.0 file.

use std::path::PathBuf;
use std::time::Duration;

use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::person_notes::PersonNotes;
use oldbrainfix_core::vcards::PersonCards;
use oldbrainfix_core::{Places, SigningKey, Store};
use oldbrainfix_gui::App;

type TestResult = Result<(), Box<dyn std::error::Error>>;

const CARDS: &str = concat!(
    "BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Anna Schmidt\r\nN:Schmidt;Anna;;;\r\n",
    "TEL;TYPE=CELL:0171 5550123\r\nBDAY:--05-03\r\nEND:VCARD\r\n",
    "BEGIN:VCARD\r\nVERSION:3.0\r\nNOTE:nobody\r\nEND:VCARD\r\n",
);

fn store() -> Result<Store, Box<dyn std::error::Error>> {
    Ok(Store::in_memory(Box::new(chrono::Utc::now), || {
        Ok(SigningKey::from_seed([1; 32]))
    })?)
}

/// The window, its vCard dialogs answering `open` and `save`.
fn window(store: Store, open: PathBuf, save: PathBuf) -> Harness<'static, App> {
    let mut app = App::new(store, "en");
    app.set_vcard_files(
        Box::new(move |_| Some(open.clone())),
        Box::new(move |_, name| {
            assert_eq!(name, "people.vcf");
            Some(save.clone())
        }),
    );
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

/// File ▸ Import… ▸ the button `label`, then waits until the top says
/// `said`.
fn import_dialog(harness: &mut Harness<'_, App>, label: &str, said: &str) -> TestResult {
    harness.get_by_label("File").click();
    harness.step();
    // The menu shows its entries from its second frame (egui 0.37).
    harness.step();
    harness.get_by_label("Import…").click();
    harness.step();
    harness.step();
    // The dialog shows from its second frame (egui 0.37).
    harness.step();
    harness.get_by_label(label).click_accesskit();
    for _ in 0..100 {
        harness.step();
        if harness.state().notice() == Some(said) {
            return Ok(());
        }
        std::thread::sleep(Duration::from_millis(10));
    }
    Err("nothing was said".into())
}

#[test]
fn a_vcard_file_becomes_persons_in_people_and_goes_out_again() -> TestResult {
    let root = tempfile::tempdir()?;
    let open = root.path().join("contacts.vcf");
    let save = root.path().join("people.vcf");
    std::fs::write(&open, CARDS)?;
    let mut harness = window(store()?, open, save.clone());
    import_dialog(&mut harness, "A vCard file (.vcf)…", "Import finished.")?;
    let desk = harness.state().store();
    let people = Places::new(desk)
        .areas()?
        .into_iter()
        .find(|a| a.name == "People")
        .ok_or("the Area People")?;
    assert_eq!(people.icon.as_deref(), Some("meetings"));
    let persons = PersonCards::new(desk).persons()?;
    assert_eq!(persons.len(), 1);
    let anna = PersonNotes::new(desk)
        .by_note(&persons[0])?
        .ok_or("a Person")?;
    assert_eq!(anna.given_name.as_deref(), Some("Anna"));
    assert_eq!(
        PersonNotes::new(desk).birthday_routines(&persons[0])?.len(),
        1
    );

    import_dialog(
        &mut harness,
        "Export people as vCard…",
        "The vCard file was saved.",
    )?;
    let written = std::fs::read_to_string(&save)?;
    assert!(written.starts_with("BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Anna Schmidt\r\n"));
    assert!(written.contains("TEL;TYPE=CELL:0171 5550123\r\n"));
    Ok(())
}
