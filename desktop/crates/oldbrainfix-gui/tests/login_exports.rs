//! An export of a Login asks once whether its password and one-time code
//! go along (obf-1200, ADR 0064): Copy text, Save as Markdown…, Export as
//! AXT file…, Export as Pack…, Send to a person and Export as vault… ask
//! in a dialog with "No" holding the keyboard; without them a Login goes
//! with its name, username and addresses. Esc exports nothing, and an
//! export without a Login asks nothing.

use std::cell::RefCell;
use std::path::{Path, PathBuf};
use std::rc::Rc;
use std::sync::Arc;
use std::time::Duration;

use egui::Key;
use egui_kittest::Harness;
use egui_kittest::kittest::{NodeT, Queryable};
use oldbrainfix_core::logins::Logins;
use oldbrainfix_core::sent::SentItem;
use oldbrainfix_core::{Notes, OwnProfile, Places, SigningKey, Store};
use oldbrainfix_gui::media::Clipboard;
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;
type Made<T> = Result<T, Box<dyn std::error::Error>>;

const WITHOUT: &str = "Bank\nuser: emil\nhttps://bank.example\nGiro";
const WHOLE: &str = "Bank\nuser: emil\npass: geheim\notp: otpauth://totp/Bank?secret=JBSWY3DP\nhttps://bank.example\nGiro";
const QUESTION: &str = "Include the password and one-time code of 1 Login?";

/// What went to the fake clipboard: each text.
type Copied = Rc<RefCell<Vec<String>>>;

struct FakeClipboard(Copied);

impl Clipboard for FakeClipboard {
    fn photo(&mut self) -> Option<Vec<u8>> {
        None
    }

    fn put_text(&mut self, text: &str, _: Option<&str>) -> bool {
        self.0.borrow_mut().push(text.to_string());
        true
    }

    fn text(&mut self) -> Option<String> {
        self.0.borrow().last().cloned()
    }
}

/// A computer with its own Profile, the Login "Bank" with a password and
/// a one-time code in Health, and the Plain Note "Milk".
fn store() -> Made<Arc<Store>> {
    let store = Store::in_memory(Box::new(chrono::Utc::now), || {
        Ok(SigningKey::from_seed([6; 32]))
    })?;
    store.set_local_setting("author", "Desk")?;
    OwnProfile::new(&store).apply_defaults("Desk", None)?;
    let health = Places::new(&store).add_area("Health")?;
    let notes = Notes::new(&store);
    let bank = notes.capture(
        "Bank\nuser: emil\npass: geheim\nhttps://bank.example\notpauth://totp/Bank?secret=JBSWY3DP\nGiro",
        Some(&health.id),
        None,
    )?;
    Logins::new(&store).make(&bank.id)?;
    notes.capture("Milk", Some(&health.id), None)?;
    Ok(Arc::new(store))
}

fn window(app: App) -> Harness<'static, App> {
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 1200.0))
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

/// Clicks the last of the widgets labelled `label`.
fn click(harness: &mut Harness<'_, App>, label: &str) -> TestResult {
    harness
        .query_all_by_label(label)
        .last()
        .ok_or(format!("{label:?}"))?
        .click_accesskit();
    settle(harness)?;
    Ok(())
}

/// Steps the window until no vault export runs, its spinner turning
/// meanwhile, then until it is still.
fn settle(harness: &mut Harness<'_, App>) -> TestResult {
    for _ in 0..300 {
        harness.step();
        if !harness.state().vault_running() {
            harness.run();
            return Ok(());
        }
        std::thread::sleep(std::time::Duration::from_millis(20));
    }
    Err("the vault export never ended".into())
}

/// Opens the ⋮ of the card `line` and picks `entry` under Share ▸.
fn pick(harness: &mut Harness<'_, App>, line: &str, entry: &str) -> TestResult {
    click(harness, &format!("More: {line}"))?;
    harness
        .query_all_by_label("Share")
        .last()
        .ok_or("Share")?
        .click();
    harness.run();
    click(harness, entry)
}

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label_contains(label).next().is_some()
}

/// The window over `store` with every Note listed and a fake clipboard.
fn copying(store: Arc<Store>) -> (Harness<'static, App>, Copied) {
    let copied = Copied::default();
    let mut app = App::new(store, "en");
    app.set_clipboard(Box::new(FakeClipboard(copied.clone())));
    app.select(Selection::All);
    (window(app), copied)
}

#[test]
fn copy_text_of_a_login_asks_no_holding_the_keyboard_and_leaves_the_secrets_out() -> TestResult {
    let (mut harness, copied) = copying(store()?);
    pick(&mut harness, "Bank", "Copy text")?;
    assert!(shows(&harness, QUESTION));
    assert!(shows(&harness, "Without them, a Login goes with"));
    assert!(copied.borrow().is_empty(), "nothing before the answer");
    let focused = harness.get_by(|n| n.is_focused());
    assert_eq!(focused.accesskit_node().label().as_deref(), Some("No"));
    // Enter takes the button with the keyboard: No.
    harness.key_press(Key::Enter);
    settle(&mut harness)?;
    assert!(!shows(&harness, QUESTION));
    assert_eq!(copied.borrow().as_slice(), [WITHOUT]);
    Ok(())
}

#[test]
fn include_them_puts_the_secrets_in() -> TestResult {
    let (mut harness, copied) = copying(store()?);
    pick(&mut harness, "Bank", "Copy text")?;
    click(&mut harness, "Include them")?;
    assert_eq!(copied.borrow().as_slice(), [WHOLE]);
    Ok(())
}

#[test]
fn esc_exports_nothing() -> TestResult {
    let (mut harness, copied) = copying(store()?);
    pick(&mut harness, "Bank", "Copy text")?;
    harness.key_press(Key::Escape);
    harness.run();
    assert!(!shows(&harness, QUESTION));
    assert!(copied.borrow().is_empty());
    Ok(())
}

#[test]
fn an_export_without_a_login_asks_nothing() -> TestResult {
    let (mut harness, copied) = copying(store()?);
    pick(&mut harness, "Milk", "Copy text")?;
    assert!(!shows(&harness, QUESTION));
    assert_eq!(copied.borrow().as_slice(), ["Milk"]);
    Ok(())
}

#[test]
fn save_as_markdown_asks_and_no_keeps_the_username_and_addresses() -> TestResult {
    let dir = tempfile::tempdir()?;
    let mut app = App::new(store()?, "en");
    let to = dir.path().to_path_buf();
    app.set_markdown_saver(Box::new(move |_, name| Some(to.join(name))));
    app.select(Selection::All);
    let mut harness = window(app);
    pick(&mut harness, "Bank", "Save as Markdown…")?;
    assert!(!dir.path().join("Bank.md").exists(), "asked first");
    click(&mut harness, "No")?;
    let written = std::fs::read_to_string(dir.path().join("Bank.md"))?;
    assert!(
        written.contains("emil") && written.contains("bank"),
        "{written}"
    );
    assert!(
        !written.contains("geheim") && !written.contains("JBSWY3DP"),
        "{written}"
    );
    Ok(())
}

/// The texts of the records of the AXT file at `path`.
fn axt_texts(store: &Store, path: &Path) -> Made<Vec<String>> {
    let bytes = std::fs::read(path)?;
    let utc = |at: chrono::DateTime<chrono::Utc>| at.naive_utc();
    let file = store.axt_read(&bytes, &utc)?.map_err(|_| "no AXT file")?;
    Ok(file
        .records
        .iter()
        .filter_map(|r| r.draft.as_ref().map(|d| d.text.clone()))
        .collect())
}

#[test]
fn export_as_axt_file_asks_no_leaving_them_out_include_putting_them_in() -> TestResult {
    let store = store()?;
    for (answer, want) in [("No", WITHOUT), ("Include them", WHOLE)] {
        let dir = tempfile::tempdir()?;
        let mut app = App::new(store.clone(), "en");
        let to = dir.path().to_path_buf();
        app.set_axt_saver(Box::new(move |_, name| Some(to.join(name))));
        app.select(Selection::All);
        let mut harness = window(app);
        pick(&mut harness, "Bank", "Export as AXT file…")?;
        assert!(shows(&harness, QUESTION));
        click(&mut harness, answer)?;
        harness.run_steps(20);
        assert_eq!(axt_texts(&store, &dir.path().join("Bank.axt"))?, [want]);
    }
    Ok(())
}

#[test]
fn export_as_pack_asks_before_its_tree() -> TestResult {
    let store = store()?;
    let dir = tempfile::tempdir()?;
    let saved: Rc<RefCell<Option<PathBuf>>> = Rc::default();
    let mut app = App::new(store.clone(), "en");
    {
        let (saved, to) = (saved.clone(), dir.path().to_path_buf());
        app.set_pack_saver(Box::new(move |_, name| {
            let path = to.join(name);
            *saved.borrow_mut() = Some(path.clone());
            Some(path)
        }));
    }
    app.select(Selection::All);
    let mut harness = window(app);
    pick(&mut harness, "Bank", "Export as Pack…")?;
    assert!(shows(&harness, QUESTION));
    assert!(!shows(&harness, "Save…"), "the tree waits");
    click(&mut harness, "No")?;
    click(&mut harness, "Save…")?;
    harness.run_steps(20);
    let path = saved.borrow().clone().ok_or("saved")?;
    let bytes = std::fs::read(path)?;
    let ben = Store::in_memory(Box::new(chrono::Utc::now), || {
        Ok(SigningKey::from_seed([7; 32]))
    })?;
    let opened = ben.open_pack(&bytes)?.map_err(|e| e.name())?;
    let login = opened
        .pack
        .notes
        .iter()
        .find_map(|n| n.login.clone())
        .ok_or("the Login")?;
    assert_eq!(login.username.as_deref(), Some("emil"));
    assert_eq!(login.addresses, ["https://bank.example"]);
    assert_eq!(login.password, None);
    assert_eq!(login.one_time_code, None);
    Ok(())
}

#[test]
fn send_to_a_person_asks_before_whom() -> TestResult {
    let store = store()?;
    let dir = tempfile::tempdir()?;
    let saved = dir.path().join("for-anyone");
    let mut app = App::new(store, "en");
    {
        let save = saved.clone();
        app.set_item_saver(Box::new(move |_, _| Some(save.clone())));
    }
    app.select(Selection::All);
    let mut harness = window(app);
    pick(&mut harness, "Bank", "Send to a person")?;
    assert!(shows(&harness, QUESTION));
    assert!(!shows(&harness, "Anyone, not encrypted"), "asked first");
    click(&mut harness, "Include them")?;
    click(&mut harness, "Anyone, not encrypted")?;
    click(&mut harness, "Send")?;
    let bytes = std::fs::read(saved.with_extension("oldbrain"))?;
    let file: serde_json::Value = serde_json::from_slice(&bytes)?;
    let item = SentItem::parse(file["item"].as_str().ok_or("item")?).ok_or("a Sent Item")?;
    let login = item.login.ok_or("the Login")?;
    assert_eq!(login.username.as_deref(), Some("emil"));
    assert_eq!(login.password.as_deref(), Some("geheim"));
    Ok(())
}

#[test]
fn export_as_vault_asks_and_no_leaves_the_secrets_out() -> TestResult {
    let dir = tempfile::tempdir()?;
    let mut app = App::new(store()?, "en");
    let to = dir.path().to_path_buf();
    app.set_vault_picker(Box::new(move |_| Some(to.clone())));
    let mut harness = window(app);
    harness.get_by_label("File").click();
    harness.step();
    // The menu shows its entries from its second frame (egui 0.37).
    harness.step();
    harness.get_by_label("Export as vault…").click();
    settle(&mut harness)?;
    assert!(shows(&harness, QUESTION));
    click(&mut harness, "No")?;
    for _ in 0..400 {
        if !harness.state().vault_running() {
            break;
        }
        harness.step();
        std::thread::sleep(Duration::from_millis(10));
    }
    let mut written = String::new();
    let mut folders = vec![dir.path().to_path_buf()];
    while let Some(folder) = folders.pop() {
        for entry in std::fs::read_dir(folder)? {
            let path = entry?.path();
            if path.is_dir() {
                folders.push(path);
            } else if path.extension().is_some_and(|e| e == "md") {
                written.push_str(&std::fs::read_to_string(path)?);
            }
        }
    }
    assert!(written.contains("emil"), "{written}");
    assert!(!written.contains("geheim") && !written.contains("JBSWY3DP"));
    Ok(())
}
