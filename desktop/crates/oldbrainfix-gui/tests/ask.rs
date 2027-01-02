//! The Ask panel on the desktop (#267, ADR 0051): AI ▸ Ask… and Ctrl+J
//! show it; it names the provider and what is sent, asks a fake provider
//! whose tools are answered as the AI sees the store, shows the answer
//! with links that open the Notes it came from, keeps it as a Note,
//! copies it, adds it to a Note and saves it as Markdown (#316), reports
//! it in a mail the user still sends (obf-1193), and
//! leaves a change the model made waiting for its review; the provider's
//! card in the Settings keeps it all on this computer. The questions
//! stand as a thread, the oldest first, each with Edit (#315), Up and
//! Down step through the questions asked, kept through Start over and a
//! restart (obf-1231), each question at the right in a
//! tinted bubble above its answer at the left (obf-1230); the thread stays on this Device
//! until Start over, through other places, links and a restart
//! (obf-1228). The model badge left of the question field offers the
//! models the provider lists, each with an x, and "Other model…"; the
//! model picked or typed is asked from then on and shown in the AI
//! settings (obf-1249, obf-1346). The choice over the field switches
//! with one click; off, Ask only reads (obf-1346).
//! New chat keeps the thread among the earlier chats, Chats lists them,
//! the one left last first, and opens the one clicked, Start over leaves
//! them, and neither shows while a question is asked (obf-1232).
//! All of it only
//! while "AI (experimental)" is switched on (#334), off by default.
//! Driven headless by egui_kittest, never over the network.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing,
    clippy::arithmetic_side_effects,
    clippy::string_slice
)]

use std::cell::RefCell;
use std::rc::Rc;
use std::sync::{Arc, Mutex};

use egui::accesskit::{Role, Toggled};
use egui::{Key, Modifiers};
use egui_kittest::Harness;
use egui_kittest::kittest::{NodeT, Queryable};
use oldbrainfix_core::ask::{Protocol, READ_SYSTEM, Reply, Request, SYSTEM, Transport};
use oldbrainfix_core::{
    DeviceSettings, Notes, Places, SigningKey, Store, TextSize, ThemeChoice, parse_time,
};
use oldbrainfix_gui::l10n::L10n;
use oldbrainfix_gui::media::Clipboard;
use oldbrainfix_gui::{App, Page, Selection};
use serde_json::{Value, json};

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// A provider that answers with its replies in turn and keeps what it
/// was sent; it lists `models` when it has them, else no reply comes
/// (obf-1249), and keeps the addresses it was asked to list at.
#[derive(Clone, Default)]
struct Fake {
    replies: Arc<Mutex<Vec<Value>>>,
    sent: Arc<Mutex<Vec<String>>>,
    models: Option<Vec<&'static str>>,
    listed_at: Arc<Mutex<Vec<String>>>,
}

impl Fake {
    fn new(replies: Vec<Value>) -> Fake {
        Fake {
            replies: Arc::new(Mutex::new(replies.into_iter().rev().collect())),
            sent: Arc::default(),
            models: None,
            listed_at: Arc::default(),
        }
    }

    /// It, listing `models` as Ollama does.
    fn listing(mut self, models: &[&'static str]) -> Fake {
        self.models = Some(models.to_vec());
        self
    }

    fn listed_at(&self) -> Vec<String> {
        self.listed_at.lock().unwrap().clone()
    }

    fn sent(&self) -> String {
        self.sent.lock().unwrap().concat()
    }

    /// The requests it was sent, read from JSON.
    fn bodies(&self) -> Vec<Value> {
        self.sent
            .lock()
            .unwrap()
            .iter()
            .map(|b| serde_json::from_str(b).unwrap())
            .collect()
    }
}

impl Transport for Fake {
    fn post(&self, request: &Request) -> Result<Reply, String> {
        self.sent.lock().unwrap().push(request.body.clone());
        let body = self.replies.lock().unwrap().pop().ok_or("no reply")?;
        Ok(Reply {
            status: 200,
            body: body.to_string(),
        })
    }

    fn get(&self, request: &Request) -> Result<Reply, String> {
        self.listed_at.lock().unwrap().push(request.url.clone());
        let models = self.models.as_ref().ok_or("no list")?;
        let data: Vec<Value> = models
            .iter()
            .map(|id| json!({"id": id, "object": "model"}))
            .collect();
        Ok(Reply {
            status: 200,
            body: json!({"object": "list", "data": data}).to_string(),
        })
    }
}

fn tool_use(name: &str, input: Value) -> Value {
    json!({
        "content": [{"id": format!("call-{name}"), "input": input, "name": name, "type": "tool_use"}],
        "stop_reason": "tool_use",
    })
}

fn end_turn(text: &str) -> Value {
    json!({"content": [{"text": text, "type": "text"}], "stop_reason": "end_turn"})
}

const PASSPORT: &str = "Passport in the blue folder";

/// A store with "Passport in the blue folder", the AI switched on and
/// Anthropic's key entered; the Note's id.
fn store() -> Result<(Store, String), Box<dyn std::error::Error>> {
    let now = parse_time("2026-11-13T09:00:00.000Z")?;
    let store = Store::in_memory(Box::new(move || now), || Ok(SigningKey::from_seed([7; 32])))?;
    let note = Notes::new(&store).capture(PASSPORT, None, None)?;
    store.set_ai_on(true)?;
    store.set_ask_key("sk-ant-test-key")?;
    Ok((store, note.id))
}

fn harness(store: Store, fake: &Fake) -> Harness<'static, App> {
    harness_in(store, fake, "en")
}

/// [`harness`] with the window in `locale`.
fn harness_in(store: Store, fake: &Fake, locale: &str) -> Harness<'static, App> {
    let mut app = App::new(store, locale);
    app.set_ask_transport(Arc::new(fake.clone()));
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 900.0))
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

/// Whether a widget is labelled `label` exactly, as a card's heading.
fn labelled(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label(label).next().is_some()
}

/// Opens the AI menu.
fn ai_menu(harness: &mut Harness<'_, App>) {
    harness.get_all_by_label("AI").next().unwrap().click();
    harness.run();
}

/// The text field a screen reader calls `name`.
fn field<'a>(harness: &'a Harness<'_, App>, name: &'a str) -> egui_kittest::Node<'a> {
    match harness
        .query_all_by(|n| {
            matches!(n.role(), Role::TextInput | Role::PasswordInput)
                && n.label().as_deref() == Some(name)
        })
        .next()
    {
        Some(node) => node,
        None => panic!("no field {name}"),
    }
}

/// Opens the panel with Ctrl+J and asks `question` with Enter.
fn ask(harness: &mut Harness<'_, App>, question: &str) {
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    let hint = L10n::new("en").ask_hint();
    field(harness, hint).type_text(question);
    harness.run();
    harness.key_press(Key::Enter);
    harness.run();
}

#[test]
fn ai_ask_and_ctrl_j_show_the_panel_with_the_cursor_in_its_field() -> TestResult {
    let (store, _) = store()?;
    let mut harness = harness(store, &Fake::default());
    harness.get_all_by_label("AI").next().unwrap().click();
    harness.run();
    harness
        .get_all_by_label("Ask… Ctrl+J")
        .last()
        .unwrap()
        .click();
    harness.run();
    assert_eq!(harness.state().selection(), &Selection::Ask);
    let hint = L10n::new("en").ask_hint();
    assert!(field(&harness, hint).accesskit_node().is_focused());

    harness.state_mut().select(Selection::Agenda);
    harness.run();
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    assert_eq!(harness.state().selection(), &Selection::Ask);
    Ok(())
}

#[test]
fn the_question_field_is_as_tall_as_the_ask_button_beside_it() -> TestResult {
    let (store, _) = store()?;
    let mut harness = harness(store, &Fake::default());
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    let t = L10n::new("en");
    let at = field(&harness, t.ask_hint()).rect();
    let button = harness
        .get_by_role_and_label(Role::Button, t.ask_button())
        .rect();
    // One height for fields and buttons (obf-1128), one row.
    assert!(
        (at.height() - button.height()).abs() <= 1.0,
        "the field {at:?}, the button {button:?}"
    );
    assert!((at.center().y - button.center().y).abs() <= 1.0);
    Ok(())
}

#[test]
fn the_ai_is_off_by_default_also_with_a_provider_set_up_before() -> TestResult {
    // Anthropic's key entered before the switch came, never switched on.
    let (store, _) = store()?;
    store.set_ai_on(false)?;
    let t = L10n::new("en");
    let mut harness = harness(store, &Fake::default());
    ai_menu(&mut harness);
    let switch = harness.get_by_label(t.ai_switch());
    assert_eq!(switch.accesskit_node().toggled(), Some(Toggled::False));
    assert!(!shows(&harness, t.menu_ask()));
    assert!(labelled(&harness, t.menu_ai_settings()));
    harness.key_press(Key::Escape);
    harness.run();
    // Ctrl+J does nothing.
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    assert_eq!(harness.state().selection(), &Selection::Agenda);
    // Ctrl+K in a text field is the field's: it deletes to the end.
    harness.state_mut().select(Selection::All);
    harness.run();
    harness.get_by_role(Role::TextInput).click();
    harness.run();
    harness.get_by_role(Role::TextInput).type_text("passport");
    harness.run();
    harness.key_press(Key::Home);
    harness.run();
    harness.key_press_modifiers(Modifiers::CTRL | Modifiers::COMMAND, Key::K);
    harness.run();
    assert_eq!(harness.state().query(), "");
    assert_eq!(harness.state().selection(), &Selection::All);
    // The AI settings (#335): the switch and the AI port's card, no
    // provider's.
    harness.state_mut().open(Page::AiSettings);
    harness.run();
    assert!(labelled(&harness, t.ai_switch()));
    assert!(labelled(&harness, t.ai_port_title()));
    assert!(labelled(&harness, t.ai_port_open()));
    assert!(!labelled(&harness, t.ask_settings_title()));
    assert!(!labelled(&harness, t.ask_key()));
    // Found by a search of the Settings, the page still has none.
    harness.state_mut().open(Page::Settings);
    harness.run();
    let search = t.settings_search_hint();
    field(&harness, search).click();
    harness.run();
    field(&harness, search).type_text("AI port");
    harness.run();
    // The hit opens the page of Other features at its row (obf-1284),
    // whose click opens the AI settings.
    for _ in 0..2 {
        harness
            .get_by_role_and_label(Role::Button, t.ai_settings_open())
            .click();
        harness.run();
    }
    assert_eq!(harness.state().page(), Some(Page::AiSettings));
    assert!(labelled(&harness, t.ai_switch()));
    assert!(!labelled(&harness, t.ask_settings_title()));
    // The key stays kept.
    assert_eq!(
        harness.state().store().ask_provider()?.key,
        "sk-ant-test-key"
    );
    assert!(!harness.state().store().ai_on()?);
    Ok(())
}

#[test]
fn switched_on_in_the_ai_menu_all_comes_back_and_off_the_panel_goes() -> TestResult {
    let (store, _) = store()?;
    store.set_ai_on(false)?;
    let t = L10n::new("en");
    let mut harness = harness(store, &Fake::default());
    ai_menu(&mut harness);
    harness.get_by_label(t.ai_switch()).click();
    harness.run();
    assert!(harness.state().store().ai_on()?);
    ai_menu(&mut harness);
    let switch = harness.get_by_label(t.ai_switch());
    assert_eq!(switch.accesskit_node().toggled(), Some(Toggled::True));
    assert!(labelled(&harness, "Ask… Ctrl+J"));
    harness.key_press(Key::Escape);
    harness.run();
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    assert_eq!(harness.state().selection(), &Selection::Ask);
    harness.state_mut().open(Page::AiSettings);
    harness.run();
    assert!(labelled(&harness, t.ask_settings_title()));
    // Switched off in the AI settings: the provider's card goes, and the
    // panel with it, back where it was opened from.
    harness
        .get_all_by_label(t.ai_switch())
        .last()
        .unwrap()
        .click_accesskit();
    harness.run();
    assert!(!harness.state().store().ai_on()?);
    assert!(!labelled(&harness, t.ask_settings_title()));
    assert_eq!(harness.state().selection(), &Selection::Agenda);
    // Forward leads not back into it.
    harness.state_mut().close_page();
    harness.run();
    harness.key_press_modifiers(Modifiers::ALT, Key::ArrowRight);
    harness.run();
    assert_eq!(harness.state().selection(), &Selection::Agenda);
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    assert_eq!(harness.state().selection(), &Selection::Agenda);
    Ok(())
}

#[test]
fn the_panel_names_the_provider_and_what_is_sent_or_what_is_missing() -> TestResult {
    let (store, _) = store()?;
    let t = L10n::new("en");
    let mut harness = harness(store, &Fake::default());
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    assert!(shows(
        &harness,
        &t.ask_sends("Anthropic", "claude-opus-5-5")
    ));

    harness.state().store().set_ask_key("")?;
    harness.state_mut().select(Selection::Agenda);
    harness.run();
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    assert!(shows(&harness, t.ask_unready_key()));
    // Typed, the question still cannot be asked (#317).
    field(&harness, t.ask_hint()).type_text("Where is my passport?");
    harness.run();
    assert!(
        harness
            .get_by_role_and_label(Role::Button, t.ask_button())
            .accesskit_node()
            .is_disabled()
    );
    harness.key_press(Key::Enter);
    harness.run();
    assert!(harness.state().ask_panel().exchanges.is_empty());
    assert!(harness.state().ask_panel().failed.is_none());

    // No model named, and an address it may not ask: the same.
    let reopen_typed = |harness: &mut Harness<'_, App>| {
        harness.state_mut().select(Selection::Agenda);
        harness.run();
        harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
        harness.run();
        field(harness, t.ask_hint()).type_text("Where is my passport?");
        harness.run();
    };
    harness.state().store().set_ask_protocol(Protocol::OpenAi)?;
    reopen_typed(&mut harness);
    assert!(shows(&harness, t.ask_unready_model()));
    assert!(
        harness
            .get_by_role_and_label(Role::Button, t.ask_button())
            .accesskit_node()
            .is_disabled()
    );
    let store = harness.state().store();
    store.set_ask_model("qwen2.5:3b")?;
    store.set_ask_url("http://example.org:11434/v1")?;
    reopen_typed(&mut harness);
    assert!(shows(&harness, t.ask_unready_url()));
    assert!(
        harness
            .get_by_role_and_label(Role::Button, t.ask_button())
            .accesskit_node()
            .is_disabled()
    );
    harness
        .get_by_role_and_label(Role::Button, t.ask_open_settings())
        .click();
    harness.run();
    assert_eq!(harness.state().page(), Some(Page::AiSettings));
    assert!(shows(&harness, t.ask_settings_title()));
    Ok(())
}

#[test]
fn an_answer_shows_with_links_that_open_the_notes_it_came_from() -> TestResult {
    let (store, passport) = store()?;
    let fake = Fake::new(vec![
        tool_use("find_notes", json!({"words": ["passport"]})),
        tool_use("read_note", json!({"id": passport})),
        end_turn(&format!(
            "It is in the [blue folder](oldbrainfix://note/{passport})."
        )),
    ]);
    let t = L10n::new("en");
    let mut harness = harness(store, &fake);
    ask(&mut harness, "Where is my passport?");
    assert!(shows(&harness, "Where is my passport?"));
    assert!(shows(&harness, t.ask_from_notes()));
    // Its link names the Note read: nothing is marked.
    assert!(!shows(&harness, t.ask_unchecked()));
    // The tools read the Note itself.
    assert!(fake.sent().contains(PASSPORT));
    harness.get_by_role_and_label(Role::Link, PASSPORT).click();
    harness.run();
    assert_eq!(harness.state().selected_note(), Some(passport.as_str()));
    // The panel stays under the Note.
    assert_eq!(harness.state().selection(), &Selection::Ask);
    harness.key_press(Key::Escape);
    harness.run();
    // The link in the answer's text opens it too.
    harness
        .get_by_role_and_label(Role::Link, "blue folder")
        .click();
    harness.run();
    assert_eq!(harness.state().selected_note(), Some(passport.as_str()));
    Ok(())
}

#[test]
fn the_other_notes_read_show_as_also_read_under_the_linked_ones_and_open() -> TestResult {
    let (store, passport) = store()?;
    let booth = Notes::new(&store).capture("Passport photo booth at the station", None, None)?;
    let fake = Fake::new(vec![
        tool_use("find_notes", json!({"words": ["passport"]})),
        tool_use("read_note", json!({"id": booth.id})),
        tool_use("read_note", json!({"id": passport})),
        end_turn(&format!(
            "It is in the [blue folder](oldbrainfix://note/{passport})."
        )),
        // A small model's answer that links nothing (#314).
        tool_use("read_note", json!({"id": passport})),
        end_turn("It is in the blue folder."),
    ]);
    let t = L10n::new("en");
    let mut harness = harness(store, &fake);
    ask(&mut harness, "Where is my passport?");
    let asked = &harness.state().ask_panel().exchanges[0];
    assert_eq!(
        asked.sources,
        vec![(passport.clone(), PASSPORT.to_string())]
    );
    assert_eq!(
        asked.also_read,
        vec![(booth.id.clone(), booth.text.clone())]
    );
    assert!(shows(&harness, t.ask_from_notes()));
    assert!(shows(&harness, t.ask_also_read()));
    // Linked first, then "Also read" under them.
    let top = |label: &str| {
        harness
            .get_by_role_and_label(Role::Link, label)
            .rect()
            .min
            .y
    };
    assert!(top(PASSPORT) < top(&booth.text));
    harness
        .get_by_role_and_label(Role::Link, &booth.text)
        .click();
    harness.run();
    assert_eq!(harness.state().selected_note(), Some(booth.id.as_str()));
    assert_eq!(harness.state().selection(), &Selection::Ask);

    harness.key_press(Key::Escape);
    harness.run();
    ask(&mut harness, "And now?");
    let asked = &harness.state().ask_panel().exchanges[1];
    assert!(asked.sources.is_empty());
    assert_eq!(
        asked.also_read,
        vec![(passport.clone(), PASSPORT.to_string())]
    );
    Ok(())
}

#[test]
fn keep_as_note_saves_the_question_and_its_answer_and_leaving_keeps_the_thread() -> TestResult {
    let (store, passport) = store()?;
    let answer = format!("In the [blue folder](oldbrainfix://note/{passport}).");
    let fake = Fake::new(vec![
        tool_use("read_note", json!({"id": passport})),
        end_turn(&answer),
        // Anthropic's model is told neither to search nor to read
        // (obf-1223): its answer stands.
        end_turn("Also in the drawer."),
    ]);
    let t = L10n::new("en");
    let mut harness = harness(store, &fake);
    ask(&mut harness, "Where is my passport?");
    ask(&mut harness, "And the ID card?");
    // A follow-up is asked after the first exchange.
    assert!(fake.sent().contains("In the [blue folder]"));
    // The thread holds the oldest first (#315).
    harness
        .get_all_by_role_and_label(Role::Button, t.ask_keep())
        .next()
        .unwrap()
        .click();
    harness.run();
    let kept = Notes::new(harness.state().store())
        .all()?
        .into_iter()
        .find(|n| n.text.starts_with("Where is my passport?"))
        .ok_or("the kept Note")?;
    assert_eq!(kept.text, format!("Where is my passport?\n\n{answer}"));
    assert_eq!(kept.text_format, "markdown");
    assert!(shows(&harness, t.ask_kept()));
    assert_eq!(harness.state().ask_panel().exchanges.len(), 2);

    harness.state_mut().select(Selection::Agenda);
    harness.run();
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    // The thread came back, the answer still kept (obf-1228).
    assert_eq!(harness.state().ask_panel().exchanges.len(), 2);
    assert!(shows(&harness, "And the ID card?"));
    assert!(shows(&harness, t.ask_kept()));
    Ok(())
}

#[test]
fn a_note_hidden_from_ai_is_in_no_request() -> TestResult {
    let (store, _) = store()?;
    let notes = Notes::new(&store);
    let diary = notes.capture("Diary: the kidney results came back", None, None)?;
    let area = Places::new(&store).add_area("Health papers")?;
    let letter = notes.capture("Kidney clinic letter", Some(&area.id), None)?;
    store.set_hidden_from_ai(&diary.id, true)?;
    store.set_hidden_from_ai(&area.id, true)?;
    let fake = Fake::new(vec![
        tool_use(
            "find_notes",
            json!({"words": ["kidney", "clinic", "diary"]}),
        ),
        tool_use("list_new", json!({"since": "2000-01-01"})),
        tool_use("read_note", json!({"id": diary.id})),
        tool_use("read_note", json!({"id": letter.id})),
        tool_use("list_places", json!({})),
        tool_use("list_tags", json!({})),
        end_turn("Nothing about that."),
    ]);
    let mut harness = harness(store, &fake);
    ask(&mut harness, "What about my kidney?");
    let sent = fake.sent();
    assert!(sent.contains(PASSPORT), "list_new found the passport");
    for secret in ["kidney results", "clinic letter", "Health papers"] {
        assert!(!sent.contains(secret), "{secret} was sent");
    }
    Ok(())
}

#[test]
fn a_change_the_model_makes_waits_for_its_review() -> TestResult {
    let (store, passport) = store()?;
    let area = Places::new(&store).add_area("Papers")?;
    let fake = Fake::new(vec![
        tool_use("find_notes", json!({"words": ["passport"]})),
        // Not told to read the Note found (obf-1223): the answer stands.
        end_turn("Nothing to change."),
        // Found again in this question, as a change needs (obf-1345).
        tool_use("find_notes", json!({"words": ["passport"]})),
        tool_use("file_note", json!({"id": passport, "place": area.id})),
        end_turn("Filed into Papers; it waits for your review."),
    ]);
    let t = L10n::new("en");
    let mut harness = harness(store, &fake);
    ask(&mut harness, "Where is my passport?");
    // Asking reads only: no AI Task.
    assert_eq!(harness.state().store().ai_task()?, None);
    assert!(!shows(&harness, &t.phone_ask_changed(1)));

    ask(&mut harness, "Sort what's new");
    assert!(harness.state().store().ai_task()?.is_some());
    // Under the answer, not on the review page nor in its banner
    // (obf-1418).
    assert!(shows(&harness, &t.phone_ask_changed(1)));
    assert!(!shows(&harness, t.ai_review_banner()));
    assert!(!shows(&harness, t.phone_ask_changes_waiting()));
    assert!(!shows(&harness, t.ai_kind_note_filed()));
    press(&mut harness, t.phone_ask_inspect());
    assert!(shows(&harness, t.ai_kind_note_filed()));
    press(&mut harness, t.phone_ask_review_accept());
    assert_eq!(harness.state().store().ai_task()?, None);
    assert_eq!(
        harness.state().store().logged(&passport, "place")?,
        Some(area.id)
    );
    assert!(!shows(&harness, &t.phone_ask_changed(1)));
    Ok(())
}

/// Inspect puts both versions of a text beside each other, whole, and
/// back (obf-1421).
#[test]
fn a_changed_text_stands_side_by_side() -> TestResult {
    let (store, passport) = store()?;
    let fake = Fake::new(vec![
        tool_use("find_notes", json!({"words": ["passport"]})),
        tool_use("read_note", json!({"id": passport})),
        tool_use(
            "edit_note",
            json!({"id": passport, "text": "Passport in the red box"}),
        ),
        end_turn("Changed."),
    ]);
    let t = L10n::new("en");
    let mut harness = harness(store, &fake);
    ask(&mut harness, "My passport is in the red box now");
    press(&mut harness, t.phone_ask_inspect());
    press(&mut harness, t.side_by_side());
    let left = harness.get_by_label(&format!("− {PASSPORT}")).rect();
    let right = harness.get_by_label("+ Passport in the red box").rect();
    assert!((left.top() - right.top()).abs() < 1.0);
    assert!(left.right() <= right.left());
    assert!(shows(&harness, t.note_history_before()));
    press(&mut harness, t.side_by_side_off());
    assert!(!shows(&harness, t.side_by_side_now()));
    let left = harness.get_by_label(&format!("− {PASSPORT}")).rect();
    let right = harness.get_by_label("+ Passport in the red box").rect();
    assert!(left.top() < right.top(), "one below the other");
    Ok(())
}

/// Of two changes under one answer one is accepted and one rejected; a
/// change of a chat dropped by Start over stands at the end, said over
/// the question field (obf-1418).
#[test]
fn changes_are_judged_one_by_one_and_never_wait_out_of_sight() -> TestResult {
    let (store, passport) = store()?;
    let area = Places::new(&store).add_area("Papers")?;
    let fake = Fake::new(vec![
        tool_use("find_notes", json!({"words": ["passport"]})),
        tool_use("file_note", json!({"id": passport, "place": area.id})),
        tool_use("add_area", json!({"name": "Travel"})),
        end_turn("Filed, and one Area made."),
    ]);
    let t = L10n::new("en");
    let mut harness = harness(store, &fake);
    ask(&mut harness, "File my passport and make an Area for travel");
    assert!(shows(&harness, &t.phone_ask_changed(2)));
    press(&mut harness, t.phone_ask_inspect());
    // The first Accept is for both, the next one for the filing alone.
    let accepts: Vec<_> = harness
        .get_all_by_role_and_label(Role::Button, t.phone_ask_review_accept())
        .collect();
    assert_eq!(accepts.len(), 3);
    accepts[1].click();
    drop(accepts);
    harness.run();
    assert!(shows(&harness, &t.phone_ask_changed(1)));
    let logged = harness.state().store().logged(&passport, "place")?;
    assert_eq!(logged, Some(area.id));

    press(&mut harness, t.ask_start_over());
    assert!(shows(&harness, t.phone_ask_other_changes()));
    assert!(shows(&harness, t.phone_ask_changes_waiting()));
    press(&mut harness, t.phone_ask_review_reject());
    assert_eq!(harness.state().store().ai_task()?, None);
    assert!(!shows(&harness, t.phone_ask_changes_waiting()));
    Ok(())
}

/// The names of the tools a request `body` of Anthropic's offers.
fn offered(body: &Value) -> Vec<String> {
    body["tools"]
        .as_array()
        .unwrap()
        .iter()
        .map(|t| t["name"].as_str().unwrap().to_string())
        .collect()
}

/// The tools of Ask that change the Notes (obf-1346).
const CHANGE_TOOLS: [&str; 4] = ["file_note", "add_area", "add_topic", "edit_note"];

/// Read only and May change Notes stand over the question field, the
/// active one marked; Ask may change at first; one click picks, kept on
/// this computer (obf-1346, obf-1419).
#[test]
fn read_only_and_may_change_are_both_named_and_one_click_picks() -> TestResult {
    let (store, _) = store()?;
    let t = L10n::new("en");
    let mut harness = harness(store, &Fake::default());
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    let active = |harness: &Harness<'_, App>, label: &str| {
        harness
            .get_by_role_and_label(Role::Button, label)
            .accesskit_node()
            .toggled()
            == Some(Toggled::True)
    };
    let (read, change) = (t.phone_ask_read_only(), t.phone_ask_may_change());
    assert!(active(&harness, change));
    assert!(!active(&harness, read));
    assert!(harness.state().store().ask_may_change()?);
    press(&mut harness, read);
    assert!(!harness.state().store().ask_may_change()?);
    assert!(active(&harness, read));
    assert!(!active(&harness, change));
    assert_eq!(harness.state().page(), None);
    // The active one clicked again stays.
    press(&mut harness, read);
    assert!(!harness.state().store().ask_may_change()?);
    // Shown again, it still only reads.
    harness.state_mut().select(Selection::Agenda);
    harness.run();
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    assert!(active(&harness, read));
    press(&mut harness, change);
    assert!(harness.state().store().ask_may_change()?);
    assert!(active(&harness, change));
    Ok(())
}

/// With Changes off, Ask is told the prompt that only reads and offered
/// no tool that changes; a change tool called anyway is refused and
/// opens no AI Task, on the window's thread and off it (obf-1346).
#[test]
fn with_changes_off_ask_only_reads_and_a_change_is_refused() -> TestResult {
    for off_thread in [false, true] {
        let (store, passport) = store()?;
        let area = Places::new(&store).add_area("Papers")?;
        store.set_ask_may_change(false)?;
        let fake = Fake::new(vec![
            tool_use("file_note", json!({"id": passport, "place": area.id})),
            end_turn("I can only read your Notes."),
        ]);
        let t = L10n::new("en");
        let mut harness = harness(store, &fake);
        if off_thread {
            harness.state_mut().set_redraw(Arc::new(|| {}));
            ask_off_thread(&mut harness, "Sort what's new");
            until(&mut harness, |app| !app.ask_panel().exchanges.is_empty());
        } else {
            ask(&mut harness, "Sort what's new");
        }
        assert!(shows(&harness, "I can only read your Notes."));
        assert_eq!(harness.state().store().ai_task()?, None);
        assert!(!shows(&harness, &t.phone_ask_changed(1)));
        let bodies = fake.bodies();
        assert_eq!(bodies.len(), 2);
        for body in &bodies {
            assert_eq!(body["system"][0]["text"], READ_SYSTEM);
            let tools = offered(body);
            assert!(tools.iter().any(|n| n == "find_notes"));
            for name in CHANGE_TOOLS {
                assert!(!tools.iter().any(|n| n == name), "{name}");
            }
        }
        // The model is told there is no such tool.
        let output = &bodies[1]["messages"][2]["content"][0];
        assert_eq!(output["is_error"], true);
        assert!(
            output["content"]
                .as_str()
                .is_some_and(|c| c.contains("no tool file_note")),
            "{output}"
        );
    }
    Ok(())
}

/// With Changes on, as at first, Ask is told it may change and offered
/// the change tools (obf-1346).
#[test]
fn with_changes_on_ask_is_offered_the_change_tools() -> TestResult {
    let (store, _) = store()?;
    let fake = Fake::new(vec![
        tool_use("find_notes", json!({"words": ["passport"]})),
        end_turn("In the blue folder."),
    ]);
    let mut harness = harness(store, &fake);
    ask(&mut harness, "Where is my passport?");
    let bodies = fake.bodies();
    let body = &bodies[0];
    assert_eq!(body["system"][0]["text"], SYSTEM);
    let tools = offered(body);
    for name in CHANGE_TOOLS {
        assert!(tools.iter().any(|n| n == name), "{name}");
    }
    Ok(())
}

/// A provider that answers each request with the next of its replies,
/// a status and a body, or no reply at all.
#[derive(Clone)]
struct Replies(Arc<Mutex<Vec<Result<Reply, String>>>>);

impl Replies {
    fn new(replies: Vec<Result<Reply, String>>) -> Replies {
        Replies(Arc::new(Mutex::new(replies.into_iter().rev().collect())))
    }
}

impl Transport for Replies {
    fn post(&self, _: &Request) -> Result<Reply, String> {
        self.0
            .lock()
            .unwrap()
            .pop()
            .unwrap_or(Err("no reply".into()))
    }
}

/// What a provider replies, and the cause, the fix and the provider's
/// words the panel then shows.
type Failing<'a> = (Vec<Result<Reply, String>>, String, &'a str, &'a str);

fn reply(status: u16, body: &str) -> Result<Reply, String> {
    Ok(Reply {
        status,
        body: body.into(),
    })
}

#[test]
fn a_question_not_answered_stays_under_it_with_its_cause_and_fix_until_asked_again() -> TestResult {
    let t = L10n::new("en");
    let refusal = json!({"content": [], "stop_reason": "refusal"}).to_string();
    let searching = tool_use("find_notes", json!({"words": ["x"]})).to_string();
    let kinds: Vec<Failing<'_>> = vec![
        (
            vec![reply(200, &refusal)],
            t.ask_refused().into(),
            t.ask_refused_fix(),
            "",
        ),
        (
            vec![reply(401, r#"{"error":{"message":"invalid x-api-key"}}"#)],
            t.ask_key_refused("Anthropic"),
            t.ask_key_fix(),
            "invalid x-api-key",
        ),
        (
            vec![reply(
                404,
                r#"{"error":{"message":"model: qwen9 not found"}}"#,
            )],
            t.ask_provider_failed("Anthropic"),
            t.ask_provider_fix(),
            "HTTP 404",
        ),
        (
            vec![Err("Connection refused".into())],
            t.ask_no_reply("Anthropic"),
            t.ask_no_reply_fix(),
            "Connection refused",
        ),
        (
            vec![reply(200, "<html>")],
            t.ask_unreadable("Anthropic"),
            t.ask_unreadable_fix(),
            "",
        ),
        (
            (0..30).map(|_| reply(200, &searching)).collect(),
            t.ask_too_many_rounds().into(),
            t.ask_too_many_rounds_fix(),
            "",
        ),
    ];
    for (replies, cause, fix, said) in kinds {
        let (store, _) = store()?;
        let mut app = App::new(store, "en");
        app.set_ask_transport(Arc::new(Replies::new(replies)));
        let mut harness = Harness::builder()
            .with_accessibility_check(false)
            .with_size(egui::vec2(1280.0, 900.0))
            .build_ui_state(
                |ui, app: &mut App| {
                    App::install(ui.ctx());
                    app.show(ui);
                },
                app,
            );
        harness.run();
        ask(&mut harness, "Tell me something");
        // Under its question, not at the top.
        assert_eq!(harness.state().notice(), None, "{cause}");
        assert!(shows(&harness, &cause), "{cause}");
        assert!(shows(&harness, fix), "{cause}");
        assert!(labelled(&harness, "Tell me something"), "{cause}");
        assert_eq!(harness.state().ask_panel().question, "Tell me something");
        assert!(harness.state().ask_panel().exchanges.is_empty());
        // Nothing to copy, keep, add, save or report under a failure (#316,
        // obf-1193).
        for action in [
            t.copy_text(),
            t.ask_keep(),
            t.add_to_note(),
            t.save_as_markdown(),
            t.desk_ask_report(),
        ] {
            let offered = harness
                .query_all_by_role_and_label(Role::Button, action)
                .next()
                .is_some();
            assert!(!offered, "{cause}: {action}");
        }
        assert!(!shows(&harness, "sk-ant-test-key"));
        // It stays while the user does something else.
        harness.run_steps(5);
        field(&harness, t.ask_hint()).type_text(" now");
        harness.run();
        assert!(shows(&harness, &cause), "{cause} stays");
        // Its details show the provider's words, with Report.
        harness
            .get_by_role_and_label(Role::Button, t.ask_failure_details())
            .click();
        harness.run();
        assert!(shows(&harness, said), "{cause}: {said}");
        assert!(shows(&harness, t.report()), "{cause}");
    }

    // Asked again, the failure goes and the answer shows.
    let (store, _) = store()?;
    let mut app = App::new(store, "en");
    app.set_ask_transport(Arc::new(Replies::new(vec![
        Err("Connection refused".into()),
        reply(200, &end_turn("In the blue folder.").to_string()),
    ])));
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 900.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    harness.run();
    ask(&mut harness, "Where is my passport?");
    assert!(shows(&harness, &t.ask_no_reply("Anthropic")));
    field(&harness, t.ask_hint()).focus();
    harness.run();
    harness.key_press(Key::Enter);
    harness.run();
    assert!(!shows(&harness, &t.ask_no_reply("Anthropic")));
    assert!(harness.state().ask_panel().failed.is_none());
    assert!(shows(&harness, "In the blue folder."));
    Ok(())
}

#[test]
fn the_providers_card_keeps_it_on_this_computer_only() -> TestResult {
    let (store, _) = store()?;
    let t = L10n::new("en");
    let mut harness = harness(store, &Fake::default());
    // The ⚙ beside the panel's heading opens the AI settings at it
    // (obf-1285), the provider ready or not; the Settings' search finds
    // it no more.
    harness.state_mut().open(Page::Settings);
    harness.run();
    let search = t.settings_search_hint();
    field(&harness, search).click();
    harness.run();
    field(&harness, search).type_text("API key");
    harness.run();
    assert!(
        harness
            .query_all_by_role_and_label(Role::Button, t.ai_settings_open())
            .next()
            .is_none()
    );
    harness.state_mut().close_page();
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    assert_eq!(harness.state().selection(), &Selection::Ask);
    harness
        .get_by_role_and_label(Role::Button, t.ask_settings_button())
        .click();
    harness.run();
    assert_eq!(harness.state().page(), Some(Page::AiSettings));
    // Over the Agenda, so the panel's own model box is not under the
    // card's fields.
    harness.state_mut().close_page();
    harness.state_mut().select(Selection::Agenda);
    harness.state_mut().open(Page::AiSettings);
    harness.run();
    assert!(shows(&harness, t.ask_settings_title()));
    assert!(shows(&harness, t.ask_key_stays()));
    harness
        .get_by_role_and_label(Role::RadioButton, t.ask_openai())
        .click();
    harness.run();
    let provider = harness.state().store().ask_provider()?;
    assert_eq!(provider.protocol, Protocol::OpenAi);
    assert_eq!(provider.key, "");
    field(&harness, t.ask_url()).click();
    harness.run();
    field(&harness, t.ask_url()).type_text("http://api.example.com/v1");
    harness.run();
    assert!(shows(&harness, t.ask_unready_url()));
    field(&harness, t.ask_model()).click();
    harness.run();
    field(&harness, t.ask_model()).type_text("deepseek-chat");
    harness.run();
    field(&harness, t.ask_key()).click();
    harness.run();
    field(&harness, t.ask_key()).type_text("sk-or-typed-secret");
    harness.run();
    let provider = harness.state().store().ask_provider()?;
    assert_eq!(provider.url, "http://api.example.com/v1");
    assert_eq!(provider.model, "deepseek-chat");
    assert_eq!(provider.key, "sk-or-typed-secret");
    // Shown as dots, and in no entry of the log.
    assert!(!shows(&harness, "sk-or-typed-secret"));
    for entry in harness.state().store().all_entries()? {
        let row = format!("{} {:?}", entry.field, entry.value);
        assert!(!row.contains("secret") && !row.contains("sk-ant"), "{row}");
    }
    // Anthropic keeps its own key.
    harness
        .get_by_role_and_label(Role::RadioButton, t.ask_anthropic())
        .click();
    harness.run();
    assert_eq!(
        harness.state().store().ask_provider()?.key,
        "sk-ant-test-key"
    );
    Ok(())
}

#[test]
fn let_the_model_think_is_off_and_shown_for_an_openai_compatible_provider_only() -> TestResult {
    let (store, _) = store()?;
    let t = L10n::new("en");
    let mut harness = harness(store, &Fake::default());
    harness.state_mut().open(Page::AiSettings);
    harness.run();
    // The models tried with Ask, for either protocol (#318).
    for model in [
        t.ask_models_title(),
        t.ask_model_qwen25(),
        t.ask_model_qwen3(),
    ] {
        assert!(shows(&harness, model), "{model}");
    }
    assert!(!labelled(&harness, t.ask_thinks()));
    harness
        .get_by_role_and_label(Role::RadioButton, t.ask_openai())
        .click();
    harness.run();
    let thinks = harness.get_by_role_and_label(Role::CheckBox, t.ask_thinks());
    assert_eq!(thinks.accesskit_node().toggled(), Some(Toggled::False));
    assert!(shows(&harness, t.ask_thinks_detail()));
    assert!(!harness.state().store().ask_provider()?.thinks);
    harness
        .get_by_role_and_label(Role::CheckBox, t.ask_thinks())
        .click();
    harness.run();
    assert!(harness.state().store().ask_provider()?.thinks);
    let thinks = harness.get_by_role_and_label(Role::CheckBox, t.ask_thinks());
    assert_eq!(thinks.accesskit_node().toggled(), Some(Toggled::True));
    // Not found by a search of the Settings: the Ask panel's ⚙ leads
    // to it (obf-1285).
    harness.state_mut().open(Page::Settings);
    harness.run();
    let search = t.settings_search_hint();
    field(&harness, search).click();
    harness.run();
    field(&harness, search).type_text("model think");
    harness.run();
    assert!(!labelled(&harness, t.ai_settings_open()));
    Ok(())
}

/// Asks `question` as [`ask`] does, off the window's thread: frames
/// stepped, as the spinner keeps asking for them.
fn ask_off_thread(harness: &mut Harness<'_, App>, question: &str) {
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    let hint = L10n::new("en").ask_hint();
    field(harness, hint).type_text(question);
    harness.run();
    harness.key_press(Key::Enter);
    harness.run_steps(3);
}

/// Steps the window until `done` says so, as the thread asking answers.
fn until(harness: &mut Harness<'_, App>, done: impl Fn(&App) -> bool) {
    for _ in 0..300 {
        harness.step();
        if done(harness.state()) {
            harness.run();
            return;
        }
        std::thread::sleep(std::time::Duration::from_millis(10));
    }
    panic!("never done");
}

#[test]
fn off_the_windows_thread_the_tools_are_answered_on_it() -> TestResult {
    let (store, passport) = store()?;
    let fake = Fake::new(vec![
        tool_use("read_note", json!({"id": passport})),
        end_turn(&format!("[Here](oldbrainfix://note/{passport})")),
    ]);
    let mut harness = harness(store, &fake);
    harness.state_mut().set_redraw(Arc::new(|| {}));
    ask_off_thread(&mut harness, "Where is my passport?");
    until(&mut harness, |app| !app.ask_panel().exchanges.is_empty());
    assert!(harness.state().ask_panel().asking.is_none());
    assert!(fake.sent().contains(PASSPORT));
    assert!(shows(&harness, PASSPORT));
    Ok(())
}

#[test]
fn a_link_to_a_note_not_read_goes_and_the_answer_says_a_source_could_not_be_checked() -> TestResult
{
    let (store, passport) = store()?;
    // The model only found the Note, and links it.
    let linked = end_turn(&format!(
        "It is in the [blue folder](oldbrainfix://note/{passport})."
    ));
    let fake = Fake::new(vec![
        tool_use("find_notes", json!({"words": ["passport"]})),
        linked,
    ]);
    let t = L10n::new("en");
    let mut harness = harness(store, &fake);
    harness.state_mut().set_redraw(Arc::new(|| {}));
    ask_off_thread(&mut harness, "Where is my passport?");
    until(&mut harness, |app| !app.ask_panel().exchanges.is_empty());
    assert!(shows(&harness, t.ask_unchecked()));
    assert!(shows(&harness, "It is in the blue folder."));
    assert!(
        harness
            .query_by_role_and_label(Role::Link, "blue folder")
            .is_none()
    );
    assert!(!shows(&harness, t.ask_from_notes()));
    Ok(())
}

/// A provider that answers only after a while.
struct Slow(Fake);

impl Transport for Slow {
    fn post(&self, request: &Request) -> Result<Reply, String> {
        std::thread::sleep(std::time::Duration::from_millis(300));
        self.0.post(request)
    }
}

/// A provider whose first reply comes at once and each later one only
/// once the test lets it go.
struct Held {
    fake: Fake,
    gate: Mutex<std::sync::mpsc::Receiver<()>>,
    first: std::sync::atomic::AtomicBool,
}

impl Transport for Held {
    fn post(&self, request: &Request) -> Result<Reply, String> {
        if self.first.swap(false, std::sync::atomic::Ordering::SeqCst) {
            return self.fake.post(request);
        }
        self.gate
            .lock()
            .unwrap()
            .recv()
            .map_err(|e| e.to_string())?;
        self.fake.post(request)
    }

    fn get(&self, request: &Request) -> Result<Reply, String> {
        self.fake.get(request)
    }
}

#[test]
fn while_it_asks_the_status_line_says_whom_and_how_many_notes_were_read_with_stop() -> TestResult {
    let (store, passport) = store()?;
    let t = L10n::new("en");
    let fake = Fake::new(vec![
        tool_use("read_note", json!({"id": passport})),
        end_turn(&format!("[Here](oldbrainfix://note/{passport})")),
    ]);
    let (open, gate) = std::sync::mpsc::channel();
    let mut app = App::new(store, "en");
    app.set_ask_transport(Arc::new(Held {
        fake,
        gate: Mutex::new(gate),
        first: std::sync::atomic::AtomicBool::new(true),
    }));
    app.set_redraw(Arc::new(|| {}));
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 900.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    harness.run();
    ask_off_thread(&mut harness, "Where is my passport?");
    assert!(shows(&harness, &t.ask_asking("Anthropic")));
    // Still asking, the spinner keeps the window drawing: stepped.
    for _ in 0..300 {
        harness.step();
        if harness.state().ask_panel().read == 1 {
            break;
        }
        std::thread::sleep(std::time::Duration::from_millis(10));
    }
    harness.run_steps(2);
    assert!(shows(&harness, &t.ask_asking_reading("Anthropic", 1)));
    assert!(labelled(&harness, "Where is my passport?"));
    assert!(
        harness
            .query_by_role_and_label(Role::Button, t.ask_stop())
            .is_some()
    );
    open.send(())?;
    until(&mut harness, |app| !app.ask_panel().exchanges.is_empty());
    assert!(!shows(&harness, &t.ask_asking("Anthropic")));
    assert!(!shows(&harness, &t.ask_asking_reading("Anthropic", 1)));
    Ok(())
}

#[test]
fn stop_puts_the_question_back_and_drops_what_comes_after() -> TestResult {
    let (store, _) = store()?;
    let t = L10n::new("en");
    let fake = Fake::new(vec![end_turn("Too late.")]);
    let mut app = App::new(store, "en");
    app.set_ask_transport(Arc::new(Slow(fake.clone())));
    app.set_redraw(Arc::new(|| {}));
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 900.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    harness.run();
    ask_off_thread(&mut harness, "Where is my passport?");
    assert!(harness.state().ask_panel().asking.is_some());
    harness
        .get_by_role_and_label(Role::Button, t.ask_stop())
        .click();
    harness.step();
    harness.step();
    assert!(harness.state().ask_panel().asking.is_none());
    assert_eq!(
        harness.state().ask_panel().question,
        "Where is my passport?"
    );
    std::thread::sleep(std::time::Duration::from_millis(500));
    harness.step();
    harness.step();
    assert!(harness.state().ask_panel().exchanges.is_empty());
    Ok(())
}

// ------------------------------------------------------------ the thread

/// The "Edit" beside `question` in the thread (#315).
fn edit_of<'a>(harness: &'a Harness<'_, App>, question: &str) -> egui_kittest::Node<'a> {
    let row = harness.get_all_by_label(question).next().unwrap().rect();
    harness
        .get_all_by_role_and_label(Role::Button, L10n::new("en").edit())
        .find(|edit| {
            let y = edit.rect().center().y;
            row.min.y <= y && y <= row.max.y
        })
        .expect("no Edit beside the question")
}

/// A reply that reads the passport's Note, then one that answers `text`.
fn read_then(passport: &str, text: &str) -> [Value; 2] {
    [
        tool_use("read_note", json!({"id": passport})),
        end_turn(text),
    ]
}

#[test]
fn the_questions_stand_as_a_thread_the_oldest_first_above_the_field() -> TestResult {
    let (store, passport) = store()?;
    let fake = Fake::new(
        [
            read_then(&passport, "In the blue folder."),
            read_then(&passport, "In the drawer of the desk."),
        ]
        .concat(),
    );
    let mut harness = harness(store, &fake);
    ask(&mut harness, "Where is my passport?");
    ask(&mut harness, "And which drawer?");
    let panel = harness.state().ask_panel();
    let questions: Vec<&str> = panel
        .exchanges
        .iter()
        .map(|a| a.question.as_str())
        .collect();
    assert_eq!(questions, ["Where is my passport?", "And which drawer?"]);
    // The follow-up is asked after the first exchange, as ADR 0051 has it.
    assert!(fake.sent().contains("In the blue folder."));
    let top = |label: &str| harness.get_all_by_label(label).next().unwrap().rect().min.y;
    let field_top = field(&harness, L10n::new("en").ask_hint()).rect().min.y;
    assert!(top("Where is my passport?") < top("In the blue folder."));
    assert!(top("In the blue folder.") < top("And which drawer?"));
    assert!(top("In the drawer of the desk.") < field_top);
    Ok(())
}

#[test]
fn edit_puts_a_question_into_the_field_to_ask_again_and_the_thread_keeps_it() -> TestResult {
    let (store, passport) = store()?;
    let fake = Fake::new(
        [
            read_then(&passport, "In the blue folder."),
            read_then(&passport, "In the drawer of the desk."),
            read_then(&passport, "Your passport is in the blue folder."),
        ]
        .concat(),
    );
    let hint = L10n::new("en").ask_hint();
    let mut harness = harness(store, &fake);
    ask(&mut harness, "Where is my passport?");
    ask(&mut harness, "And which drawer?");
    edit_of(&harness, "Where is my passport?").click();
    harness.run();
    assert_eq!(
        harness.state().ask_panel().question,
        "Where is my passport?"
    );
    assert!(field(&harness, hint).accesskit_node().is_focused());
    // The cursor at its end: what is typed goes after it.
    field(&harness, hint).type_text(" At home");
    harness.run();
    assert_eq!(
        harness.state().ask_panel().question,
        "Where is my passport? At home"
    );
    harness.key_press(Key::Enter);
    harness.run();
    let questions: Vec<String> = harness
        .state()
        .ask_panel()
        .exchanges
        .iter()
        .map(|a| a.question.clone())
        .collect();
    assert_eq!(
        questions,
        [
            "Where is my passport?",
            "And which drawer?",
            "Where is my passport? At home"
        ]
    );
    assert!(harness.state().ask_panel().question.is_empty());
    Ok(())
}

/// Presses `key` in the question field and says what it holds then.
fn pressed(harness: &mut Harness<'_, App>, key: Key) -> String {
    harness.key_press(key);
    harness.run();
    harness.state().ask_panel().question.clone()
}

/// The questions this Device keeps for Up and Down (obf-1231).
fn kept_history(harness: &Harness<'_, App>) -> Vec<String> {
    oldbrainfix_core::ask_thread::history(harness.state().store()).unwrap()
}

/// Up and Down step through the questions asked as fish's history does
/// (obf-1231): from what was typed, not filtered by it, back to the
/// oldest, and down past it to an empty field.
#[test]
fn up_and_down_step_through_the_questions_asked_from_what_was_typed() -> TestResult {
    let (store, passport) = store()?;
    let fake = Fake::new(
        [
            read_then(&passport, "In the blue folder."),
            read_then(&passport, "In the drawer of the desk."),
        ]
        .concat(),
    );
    let hint = L10n::new("en").ask_hint();
    let mut harness = harness(store, &fake);
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    // Nothing asked yet: Up fetches nothing.
    assert_eq!(pressed(&mut harness, Key::ArrowUp), "");
    ask(&mut harness, "Where is my passport?");
    ask(&mut harness, "And which drawer?");
    assert_eq!(
        kept_history(&harness),
        ["Where is my passport?", "And which drawer?"]
    );
    assert!(field(&harness, hint).accesskit_node().is_focused());
    field(&harness, hint).type_text("Wh");
    harness.run();
    assert_eq!(pressed(&mut harness, Key::ArrowUp), "And which drawer?");
    assert_eq!(pressed(&mut harness, Key::ArrowUp), "Where is my passport?");
    // Past the oldest nothing moves.
    assert_eq!(pressed(&mut harness, Key::ArrowUp), "Where is my passport?");
    assert_eq!(pressed(&mut harness, Key::ArrowDown), "And which drawer?");
    // What was typed is the newest step, an empty field under it.
    assert_eq!(pressed(&mut harness, Key::ArrowDown), "Wh");
    assert_eq!(pressed(&mut harness, Key::ArrowDown), "");
    assert_eq!(pressed(&mut harness, Key::ArrowDown), "");
    assert_eq!(pressed(&mut harness, Key::ArrowUp), "Wh");
    assert_eq!(pressed(&mut harness, Key::ArrowUp), "And which drawer?");
    // The cursor at its end; what is typed then is the newest step.
    field(&harness, hint).type_text(" Left?");
    harness.run();
    assert_eq!(
        harness.state().ask_panel().question,
        "And which drawer? Left?"
    );
    assert_eq!(pressed(&mut harness, Key::ArrowUp), "And which drawer?");
    assert_eq!(
        pressed(&mut harness, Key::ArrowDown),
        "And which drawer? Left?"
    );
    Ok(())
}

#[test]
fn while_a_question_is_asked_edit_waits() -> TestResult {
    let (store, passport) = store()?;
    let fake = Fake::new(
        [
            read_then(&passport, "In the blue folder."),
            read_then(&passport, "In the drawer of the desk."),
        ]
        .concat(),
    );
    let mut app = App::new(store, "en");
    app.set_ask_transport(Arc::new(Slow(fake)));
    app.set_redraw(Arc::new(|| {}));
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 900.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    harness.run();
    ask_off_thread(&mut harness, "Where is my passport?");
    until(&mut harness, |app| !app.ask_panel().exchanges.is_empty());
    assert!(
        !edit_of(&harness, "Where is my passport?")
            .accesskit_node()
            .is_disabled()
    );
    ask_off_thread(&mut harness, "And which drawer?");
    assert!(harness.state().ask_panel().asking.is_some());
    let edit = edit_of(&harness, "Where is my passport?");
    assert!(edit.accesskit_node().is_disabled());
    edit.click();
    harness.step();
    assert!(harness.state().ask_panel().question.is_empty());
    until(&mut harness, |app| app.ask_panel().exchanges.len() == 2);
    assert!(
        !edit_of(&harness, "Where is my passport?")
            .accesskit_node()
            .is_disabled()
    );
    Ok(())
}

#[test]
fn a_question_asked_scrolls_the_thread_to_it() -> TestResult {
    let (store, passport) = store()?;
    let long = "The passport is in the blue folder. ".repeat(40);
    let fake = Fake::new(
        (0..4)
            .flat_map(|_| read_then(&passport, &long))
            .collect::<Vec<_>>(),
    );
    let mut app = App::new(store, "en");
    app.set_ask_transport(Arc::new(fake.clone()));
    let height = 600.0;
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, height))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    harness.run();
    for question in ["First?", "Second?", "Third?", "Fourth?"] {
        ask(&mut harness, question);
    }
    harness.run_steps(4);
    let top = |label: &str| harness.get_all_by_label(label).next().unwrap().rect().min.y;
    let field_top = field(&harness, L10n::new("en").ask_hint()).rect().min.y;
    // The newest in view above the field, the oldest scrolled away.
    let newest = top("Fourth?");
    assert!(0.0 < newest && newest < field_top, "{newest} {field_top}");
    assert!(top("First?") < 0.0, "{}", top("First?"));
    Ok(())
}

/// What went to the fake clipboard: each text with its HTML.
type Copied = Rc<RefCell<Vec<(String, Option<String>)>>>;

struct FakeClipboard(Copied);

impl Clipboard for FakeClipboard {
    fn photo(&mut self) -> Option<Vec<u8>> {
        None
    }

    fn put_text(&mut self, text: &str, html: Option<&str>) -> bool {
        self.0
            .borrow_mut()
            .push((text.to_string(), html.map(str::to_string)));
        true
    }
}

/// Clicks the button `label` of the answer, the first in the thread.
fn press(harness: &mut Harness<'_, App>, label: &str) {
    harness
        .get_all_by_role_and_label(Role::Button, label)
        .next()
        .unwrap()
        .click();
    harness.run();
}

#[test]
fn copy_as_text_puts_the_answer_with_its_links_on_the_clipboard_and_html_beside() -> TestResult {
    let (store, passport) = store()?;
    let answer = format!("In the **blue folder**, see [Passport](oldbrainfix://note/{passport}).");
    let fake = Fake::new(vec![
        tool_use("read_note", json!({"id": passport})),
        end_turn(&answer),
    ]);
    let t = L10n::new("en");
    let mut harness = harness(store, &fake);
    let copied = Copied::default();
    harness
        .state_mut()
        .set_clipboard(Box::new(FakeClipboard(copied.clone())));
    ask(&mut harness, "Where is my passport?");
    press(&mut harness, t.copy_text());
    let copied = copied.borrow();
    let [(text, html)] = copied.as_slice() else {
        panic!("copied once: {copied:?}");
    };
    // The answer alone, its Markdown as written, its app link kept.
    assert_eq!(text, &answer);
    // Beside it the HTML, the app link only its label (ADR 0046).
    let html = html.as_deref().ok_or("no HTML")?;
    assert!(html.contains("<strong>blue folder</strong>"), "{html}");
    assert!(html.contains("Passport"), "{html}");
    assert!(!html.contains("oldbrainfix://"), "{html}");
    // Copied says nothing, and keeps nothing.
    assert_eq!(harness.state().notice(), None);
    assert!(!shows(&harness, t.ask_kept()));
    Ok(())
}

#[test]
fn the_answers_lesser_actions_are_text_buttons_in_the_accent() -> TestResult {
    let (store, passport) = store()?;
    let fake = Fake::new(vec![
        tool_use("read_note", json!({"id": passport})),
        end_turn("In the blue folder."),
    ]);
    let t = L10n::new("en");
    let mut harness = harness(store, &fake);
    ask(&mut harness, "Where is my passport?");
    let accent = harness.ctx.global_style().visuals.hyperlink_color;
    let mut words = Vec::new();
    for egui::epaint::ClippedShape { shape, .. } in &harness.output().shapes {
        flat(shape, &mut words);
    }
    // Inside the card, each in the accent's text colour with no frame
    // (obf-1103), as the design system's text button.
    for label in [
        t.copy_text(),
        t.ask_keep(),
        t.add_to_note(),
        t.save_as_markdown(),
        t.desk_ask_report(),
    ] {
        assert!(
            words
                .iter()
                .any(|(text, colour)| text == label && *colour == accent),
            "{label} in the accent"
        );
    }
    Ok(())
}

/// Every text drawn, out of its lists, with its colour.
fn flat(shape: &egui::Shape, into: &mut Vec<(String, egui::Color32)>) {
    match shape {
        egui::Shape::Vec(shapes) => shapes.iter().for_each(|s| flat(s, into)),
        egui::Shape::Text(text) => into.push((text.galley.text().to_string(), text.fallback_color)),
        _ => {}
    }
}

#[test]
fn save_as_markdown_writes_the_answer_into_the_file_named_after_the_question() -> TestResult {
    let (store, passport) = store()?;
    let answer = format!("In the [blue folder](oldbrainfix://note/{passport}).");
    let fake = Fake::new(vec![
        tool_use("read_note", json!({"id": passport})),
        end_turn(&answer),
    ]);
    let t = L10n::new("en");
    let mut harness = harness(store, &fake);
    let dir = tempfile::tempdir()?;
    let at = dir.path().to_path_buf();
    let proposed = Rc::new(RefCell::new(Vec::new()));
    let named = proposed.clone();
    harness
        .state_mut()
        .set_markdown_saver(Box::new(move |_, name| {
            named.borrow_mut().push(name.to_string());
            Some(at.join(name))
        }));
    ask(&mut harness, "Where is my passport?");
    press(&mut harness, t.save_as_markdown());
    assert_eq!(*proposed.borrow(), ["Where is my passport.md"]);
    let saved = std::fs::read_to_string(dir.path().join("Where is my passport.md"))?;
    assert_eq!(saved.trim_end(), answer);
    assert_eq!(harness.state().notice(), None);
    Ok(())
}

/// Opens every fold of the dialog open (obf-1371).
fn unfold_all<S>(harness: &mut Harness<'_, S>, label: &str) {
    loop {
        let Some(fold) = harness
            .query_all_by_role_and_label(Role::Button, label)
            .next()
        else {
            break;
        };
        fold.click();
        harness.run();
    }
}

#[test]
fn add_to_note_adds_the_question_and_answer_to_the_note_picked_as_a_section() -> TestResult {
    let (store, passport) = store()?;
    let travel = Places::new(&store).add_area("Travel")?;
    let papers = Notes::new(&store).capture("Travel papers", Some(&travel.id), None)?;
    let answer = format!("In the [blue folder](oldbrainfix://note/{passport}).");
    let fake = Fake::new(vec![
        tool_use("read_note", json!({"id": passport})),
        end_turn(&answer),
    ]);
    let t = L10n::new("en");
    let mut harness = harness(store, &fake);
    ask(&mut harness, "Where is my passport?");
    press(&mut harness, t.add_to_note());
    // The picker of Add to Note… (#308) offers the Notes; one is picked.
    unfold_all(&mut harness, "Show its Notes");
    harness
        .query_all_by_label("Travel papers")
        .next_back()
        .ok_or("Travel papers not offered")?
        .click();
    harness.run();
    let store = harness.state().store();
    let notes = Notes::new(store);
    let sections = notes.sections(&papers.id)?;
    let [section] = sections.as_slice() else {
        panic!("one Section: {sections:?}");
    };
    // What Keep as Note keeps, as Markdown, in the Note picked.
    assert_eq!(section.text, format!("Where is my passport?\n\n{answer}"));
    assert_eq!(section.text_format, "markdown");
    let note = notes.by_id(&papers.id)?.ok_or("the Note")?;
    assert_eq!(note.place.as_deref(), Some(travel.id.as_str()));
    assert_eq!(note.text, "Travel papers");
    // Nothing waits in Unsorted, and nothing was kept as a Note.
    let left: Vec<_> = notes
        .all()?
        .into_iter()
        .filter(|n| n.text.starts_with("Where is my passport?"))
        .collect();
    assert!(left.is_empty(), "{left:?}");
    // The pick is kept as added to last, as from Capture.
    assert_eq!(
        DeviceSettings::new(store).recently_added_to()?.first(),
        Some(&papers.id)
    );
    // The panel stays, names the Note and opens it.
    assert_eq!(harness.state().ask_panel().exchanges.len(), 1);
    let added = t.ask_added_to("Travel papers");
    assert!(shows(&harness, &added));
    assert!(
        harness
            .query_all_by_role_and_label(Role::Button, t.ask_keep())
            .next()
            .is_some()
    );
    harness.get_all_by_label(&added).next().unwrap().click();
    harness.run();
    assert_eq!(harness.state().selected_note(), Some(papers.id.as_str()));
    harness.key_press(Key::Escape);
    harness.run();
    // Kept with the thread, it names the Note after coming back
    // (obf-1228).
    harness.state_mut().select(Selection::Agenda);
    harness.run();
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    assert!(shows(&harness, &added));
    Ok(())
}

/// Catches the addresses `harness` opens instead of the system.
fn opened_urls(harness: &mut Harness<'_, App>) -> Arc<Mutex<Vec<String>>> {
    let opened = Arc::new(Mutex::new(Vec::new()));
    let seen = opened.clone();
    harness.state_mut().set_url_opener(Box::new(move |url| {
        seen.lock().unwrap().push(url.to_string())
    }));
    opened
}

/// `text` with its percent-encoded bytes decoded.
fn decoded(text: &str) -> String {
    let bytes = text.as_bytes();
    let mut out = Vec::new();
    let mut at = 0;
    while at < bytes.len() {
        if bytes[at] == b'%' {
            out.push(u8::from_str_radix(&text[at + 1..at + 3], 16).unwrap());
            at += 3;
        } else {
            out.push(bytes[at]);
            at += 1;
        }
    }
    String::from_utf8(out).unwrap()
}

/// The subject and the body of the one `mailto:` link to the developer
/// opened, which has nothing else.
fn report_mail(opened: &Mutex<Vec<String>>) -> (String, String) {
    let opened = opened.lock().unwrap();
    let [url] = opened.as_slice() else {
        panic!("one address opened: {opened:?}");
    };
    let query = url
        .strip_prefix("mailto:taum@tuta.io?")
        .unwrap_or_else(|| panic!("not to the developer: {url}"));
    let (subject, body) = query
        .strip_prefix("subject=")
        .and_then(|rest| rest.split_once("&body="))
        .unwrap_or_else(|| panic!("not a subject and a body alone: {url}"));
    assert!(!body.contains('&'), "{url}");
    (decoded(subject), decoded(body))
}

#[test]
fn report_answer_opens_a_mail_with_the_question_answer_provider_and_model_alone() -> TestResult {
    let (store, passport) = store()?;
    store.set_ask_model("claude-test-model")?;
    let answer = format!("In the **blue folder**, see [Passport](oldbrainfix://note/{passport}).");
    let fake = Fake::new(read_then(&passport, &answer).to_vec());
    let t = L10n::new("en");
    let mut harness = harness(store, &fake);
    let opened = opened_urls(&mut harness);
    ask(&mut harness, "Where is my passport?");
    // The model the answer came from is named, not one set afterwards.
    harness.state().store().set_ask_model("another-model")?;
    assert!(opened.lock().unwrap().is_empty());
    press(&mut harness, t.desk_ask_report());
    let (subject, body) = report_mail(&opened);
    assert_eq!(subject, "Old Brain Fix: an answer of Ask");
    // The question, the answer as written, the provider, the model and
    // the app's version: no key, no Note read, no system.
    assert_eq!(
        body,
        format!(
            "Question:\nWhere is my passport?\n\nAnswer:\n{answer}\n\n\
             Provider: Anthropic\nModel: claude-test-model\nVersion: {}",
            env!("CARGO_PKG_VERSION")
        )
    );
    assert!(!body.contains("sk-ant-test-key") && !body.contains(PASSPORT));
    // Nothing else happened: no Note kept, nothing said.
    assert!(!shows(&harness, t.ask_kept()));
    assert_eq!(harness.state().notice(), None);
    Ok(())
}

#[test]
fn report_answer_cuts_a_long_answer_to_fit_a_mail_and_says_so() -> TestResult {
    let (store, passport) = store()?;
    let answer = "Über dem Schrank, im blauen Ordner. ".repeat(40);
    let fake = Fake::new(read_then(&passport, &answer).to_vec());
    let t = L10n::new("en");
    let mut harness = harness(store, &fake);
    let opened = opened_urls(&mut harness);
    ask(&mut harness, "Wo ist mein Pass?");
    press(&mut harness, t.desk_ask_report());
    let url = opened.lock().unwrap().first().cloned().ok_or("no mail")?;
    assert!(url.len() <= 1800, "{} long", url.len());
    let (_, body) = report_mail(&opened);
    // The question whole, the answer's start, cut with "…" and the line
    // that says so, then the provider, the model and the version.
    assert!(
        body.starts_with(
            "Question:\nWo ist mein Pass?\n\nAnswer:\nÜber dem Schrank, im blauen Ordner. "
        ),
        "{body}"
    );
    assert!(
        body.contains("…\n(The answer was cut to fit a mail.)\n\nProvider: Anthropic\nModel: "),
        "{body}"
    );
    assert!(body.ends_with(&format!("\nVersion: {}", env!("CARGO_PKG_VERSION"))));
    assert!(body.len() < answer.len(), "{body}");
    Ok(())
}

#[test]
fn the_guide_is_read_in_the_windows_language_on_and_off_its_thread() -> TestResult {
    // A question about the app is answered from the user guide, in the
    // language of the window (obf-1223).
    for off_thread in [false, true] {
        let (store, _) = store()?;
        let fake = Fake::new(vec![
            tool_use("read_guide", json!({"page": "getting-started"})),
            end_turn("Fertig."),
        ]);
        let mut harness = harness_in(store, &fake, "de");
        if off_thread {
            harness.state_mut().set_redraw(Arc::new(|| {}));
        }
        harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
        harness.run();
        field(&harness, L10n::new("de").ask_hint()).type_text("Wie fange ich an?");
        harness.run();
        harness.key_press(Key::Enter);
        if off_thread {
            harness.run_steps(3);
            until(&mut harness, |app| !app.ask_panel().exchanges.is_empty());
        } else {
            harness.run();
        }
        let sent = fake.sent();
        assert!(
            sent.contains("Erste Schritte"),
            "off its thread: {off_thread}"
        );
        assert!(
            !sent.contains("Getting started"),
            "off its thread: {off_thread}"
        );
    }
    Ok(())
}

/// The thread kept on the Device of `harness`'s store (obf-1228).
fn kept_thread(harness: &Harness<'_, App>) -> Vec<String> {
    oldbrainfix_core::ask_thread::thread(harness.state().store())
        .unwrap()
        .into_iter()
        .map(|entry| entry.question)
        .collect()
}

#[test]
fn the_thread_stays_through_another_place_but_what_is_hidden_from_ai_since() -> TestResult {
    let (store, passport) = store()?;
    let mut replies = [
        read_then(
            &passport,
            &format!("In the [blue folder](oldbrainfix://note/{passport})."),
        ),
        read_then(&passport, "In the drawer of the desk."),
    ]
    .concat();
    replies.push(end_turn("In the wallet."));
    let fake = Fake::new(replies);
    let t = L10n::new("en");
    let mut harness = harness(store, &fake);
    ask(&mut harness, "Where is my passport?");
    ask(&mut harness, "And which drawer?");
    assert_eq!(
        kept_thread(&harness),
        ["Where is my passport?", "And which drawer?"]
    );
    harness.state_mut().select(Selection::Agenda);
    harness.run();
    assert!(!shows(&harness, "And which drawer?"));
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    assert!(shows(&harness, "Where is my passport?"));
    assert!(shows(&harness, "In the drawer of the desk."));
    assert!(
        harness
            .query_all_by_role_and_label(Role::Link, PASSPORT)
            .next()
            .is_some()
    );
    // A follow-up is asked after the thread that came back.
    ask(&mut harness, "And the ID card?");
    assert!(fake.sent().contains("In the drawer of the desk."));

    // Hidden from AI meanwhile, the Note is left out of it, its link's
    // words kept (ADR 0051).
    harness.state_mut().select(Selection::Agenda);
    harness.run();
    harness
        .state()
        .store()
        .set_hidden_from_ai(&passport, true)?;
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    let first = &harness.state().ask_panel().exchanges[0];
    assert!(first.sources.is_empty());
    assert_eq!(first.answer.text, "In the blue folder.");
    assert!(
        harness
            .query_all_by_role_and_label(Role::Link, PASSPORT)
            .next()
            .is_none()
    );
    assert!(!shows(&harness, t.ask_from_notes()));
    Ok(())
}

#[test]
fn the_thread_comes_back_after_a_restart() -> TestResult {
    let dir = tempfile::tempdir()?;
    let path = dir.path().join("notes.db");
    let open = |path: &std::path::Path| -> Result<Store, Box<dyn std::error::Error>> {
        let now = parse_time("2026-11-13T09:00:00.000Z")?;
        Ok(Store::open(path, Box::new(move || now), || {
            Ok(SigningKey::from_seed([7; 32]))
        })?)
    };
    let store = open(&path)?;
    let passport = Notes::new(&store).capture(PASSPORT, None, None)?.id;
    store.set_ai_on(true)?;
    store.set_ask_key("sk-ant-test-key")?;
    let fake = Fake::new(read_then(&passport, "In the blue folder.").to_vec());
    let mut first = harness(store, &fake);
    ask(&mut first, "Where is my passport?");
    drop(first);

    let later = Fake::new(vec![end_turn("Also in the drawer.")]);
    let mut harness = harness(open(&path)?, &later);
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    assert!(shows(&harness, "Where is my passport?"));
    assert!(shows(&harness, "In the blue folder."));
    assert_eq!(
        harness.state().ask_panel().exchanges[0].also_read,
        vec![(passport.clone(), PASSPORT.to_string())]
    );
    // The questions asked stay for Up too (obf-1231).
    assert_eq!(pressed(&mut harness, Key::ArrowUp), "Where is my passport?");
    assert_eq!(pressed(&mut harness, Key::ArrowDown), "");
    ask(&mut harness, "And the ID card?");
    assert!(later.sent().contains("In the blue folder."));
    Ok(())
}

#[test]
fn start_over_drops_the_thread_from_the_device() -> TestResult {
    let (store, passport) = store()?;
    let fake = Fake::new(read_then(&passport, "In the blue folder.").to_vec());
    let t = L10n::new("en");
    let mut harness = harness(store, &fake);
    ask(&mut harness, "Where is my passport?");
    assert_eq!(kept_thread(&harness), ["Where is my passport?"]);
    press(&mut harness, t.ask_start_over());
    assert!(harness.state().ask_panel().exchanges.is_empty());
    assert!(kept_thread(&harness).is_empty());
    harness.state_mut().select(Selection::Agenda);
    harness.run();
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    assert!(!shows(&harness, "Where is my passport?"));
    // The questions asked stay for Up (obf-1231).
    assert_eq!(kept_history(&harness), ["Where is my passport?"]);
    assert_eq!(pressed(&mut harness, Key::ArrowUp), "Where is my passport?");
    Ok(())
}

#[test]
fn a_link_in_an_answer_to_another_place_keeps_the_thread_for_back() -> TestResult {
    let (store, passport) = store()?;
    let fake =
        Fake::new(read_then(&passport, "Look at [the Agenda](oldbrainfix://agenda).").to_vec());
    let mut harness = harness(store, &fake);
    ask(&mut harness, "Where is my passport?");
    harness
        .get_by_role_and_label(Role::Link, "the Agenda")
        .click();
    harness.run();
    assert_eq!(harness.state().selection(), &Selection::Agenda);
    harness.key_press_modifiers(Modifiers::ALT, Key::ArrowLeft);
    harness.run();
    assert_eq!(harness.state().selection(), &Selection::Ask);
    assert!(shows(&harness, "Where is my passport?"));
    // Its link opens the place again.
    harness
        .get_by_role_and_label(Role::Link, "the Agenda")
        .click();
    harness.run();
    assert_eq!(harness.state().selection(), &Selection::Agenda);
    Ok(())
}

/// The size of each text drawn, out of its lists, with its words.
fn sized(shape: &egui::Shape, into: &mut Vec<(String, f32)>) {
    match shape {
        egui::Shape::Vec(shapes) => shapes.iter().for_each(|s| sized(s, into)),
        egui::Shape::Text(text) => {
            let job = &text.galley.job;
            if let Some(section) = job.sections.first() {
                into.push((text.galley.text().to_string(), section.format.font_id.size));
            }
        }
        _ => {}
    }
}

/// The size `words` are drawn at.
fn drawn_size(harness: &Harness<'_, App>, words: &str) -> f32 {
    let mut texts = Vec::new();
    for egui::epaint::ClippedShape { shape, .. } in &harness.output().shapes {
        sized(shape, &mut texts);
    }
    match texts.iter().find(|(text, _)| text == words) {
        Some((_, size)) => *size,
        None => panic!("{words} not drawn among {texts:?}"),
    }
}

/// The question field's text, its hint and the answers are content, 16,
/// growing with Text size (obf-1229).
#[test]
fn the_question_field_shows_its_text_at_the_size_of_the_answers() -> TestResult {
    for size in [TextSize::Normal, TextSize::Largest] {
        let (store, passport) = store()?;
        DeviceSettings::new(&store).set_text_size(size)?;
        let fake = Fake::new(read_then(&passport, "In the blue folder.").to_vec());
        let mut harness = harness(store, &fake);
        let hint = L10n::new("en").ask_hint();
        harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
        harness.run();
        let hinted = drawn_size(&harness, hint);
        ask(&mut harness, "Where is my passport?");
        field(&harness, hint).type_text("And the ID card?");
        harness.run();
        let answer = drawn_size(&harness, "In the blue folder.");
        assert_eq!(
            drawn_size(&harness, "And the ID card?"),
            answer,
            "typed at {size:?}"
        );
        assert_eq!(hinted, answer, "the hint at {size:?}");
        let factor = if size == TextSize::Largest { 1.3 } else { 1.0 };
        assert!(
            (answer - 16.0 * factor).abs() < 0.01,
            "{answer} at {size:?}"
        );
    }
    Ok(())
}

/// Every rectangle filled, out of its lists, with its fill.
fn filled(shape: &egui::Shape, into: &mut Vec<(egui::Rect, egui::Color32)>) {
    match shape {
        egui::Shape::Vec(shapes) => shapes.iter().for_each(|s| filled(s, into)),
        egui::Shape::Rect(rect) => into.push((rect.rect, rect.fill)),
        _ => {}
    }
}

/// Every text drawn, out of its lists, with the colour of its first part.
fn inked(shape: &egui::Shape, into: &mut Vec<(String, egui::Color32)>) {
    match shape {
        egui::Shape::Vec(shapes) => shapes.iter().for_each(|s| inked(s, into)),
        egui::Shape::Text(text) => {
            if let Some(section) = text.galley.job.sections.first() {
                into.push((text.galley.text().to_string(), section.format.color));
            }
        }
        _ => {}
    }
}

/// The bubble drawn behind `question`, and the card around it.
fn bubble_and_card(harness: &Harness<'_, App>, question: &str) -> (egui::Rect, egui::Rect) {
    let dark = harness.ctx.global_style().visuals.dark_mode;
    let (tint, _) = oldbrainfix_gui::theme::question_bubble(dark);
    let card = oldbrainfix_gui::theme::tones(&harness.ctx.global_style().visuals).card;
    let words = harness.get_all_by_label(question).next().unwrap().rect();
    let mut rects = Vec::new();
    for egui::epaint::ClippedShape { shape, .. } in &harness.output().shapes {
        filled(shape, &mut rects);
    }
    let around = |fill: egui::Color32| {
        rects
            .iter()
            .filter(|(rect, colour)| *colour == fill && rect.contains_rect(words))
            .map(|(rect, _)| *rect)
            .min_by(|a, b| a.area().total_cmp(&b.area()))
    };
    let bubble = around(tint).expect("no bubble behind the question");
    (bubble, around(card).expect("no card around the bubble"))
}

/// Each question stands at the right in a bubble, its answer under it at
/// the left, as chat apps show them (obf-1230), Edit at the bubble's left.
#[test]
fn a_question_stands_at_the_right_in_a_bubble_above_its_answer_at_the_left() -> TestResult {
    // A long question wraps inside the card, Edit still at its left.
    let long = "Where did I put the passport, the ID card, the vaccination \
        certificate, the birth certificate and the papers of the car when we \
        moved into the flat in the spring of the year before last?";
    for question in ["Where is my passport?", long] {
        let (store, passport) = store()?;
        let fake = Fake::new(read_then(&passport, "In the blue folder.").to_vec());
        let mut harness = harness(store, &fake);
        ask(&mut harness, question);
        let (bubble, card) = bubble_and_card(&harness, question);
        let answer = harness
            .get_all_by_label("In the blue folder.")
            .next()
            .unwrap()
            .rect();
        assert!(card.max.x - bubble.max.x < 40.0, "{bubble:?} in {card:?}");
        assert!(answer.min.x - card.min.x < 40.0, "{answer:?} in {card:?}");
        assert!(bubble.max.y <= answer.min.y, "{bubble:?} above {answer:?}");
        let edit = edit_of(&harness, question).rect();
        assert!(card.min.x < edit.min.x, "{edit:?} in {card:?}");
        assert!(edit.max.x <= bubble.min.x, "{edit:?} left of {bubble:?}");
        if question == long {
            assert!(bubble.height() > 50.0, "wrapped: {bubble:?}");
        } else {
            assert!(bubble.min.x - card.min.x > 200.0, "{bubble:?} in {card:?}");
        }
    }
    Ok(())
}

/// The question not answered stands in the same bubble, with room at its
/// left where no Edit stands (obf-1230).
#[test]
fn a_question_not_answered_stands_in_the_same_bubble() -> TestResult {
    let (store, _) = store()?;
    let mut app = App::new(store, "en");
    app.set_ask_transport(Arc::new(Replies::new(vec![Err(
        "Connection refused".into()
    )])));
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 900.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    harness.run();
    ask(&mut harness, "Tell me something");
    let (bubble, card) = bubble_and_card(&harness, "Tell me something");
    assert!(card.max.x - bubble.max.x < 40.0, "{bubble:?} in {card:?}");
    assert!(bubble.min.x - card.min.x > 200.0, "{bubble:?} in {card:?}");
    Ok(())
}

/// The bubble is the accent's container tone, its words readable on it
/// at 4.5:1 and more in light and dark, and as big as the answers at
/// every Text size (obf-1230).
#[test]
fn a_questions_bubble_is_readable_in_both_looks_at_the_answers_size() -> TestResult {
    for (choice, size) in [
        (ThemeChoice::Light, TextSize::Normal),
        (ThemeChoice::Dark, TextSize::Largest),
    ] {
        let (store, passport) = store()?;
        let settings = DeviceSettings::new(&store);
        settings.set_theme(choice)?;
        settings.set_text_size(size)?;
        let fake = Fake::new(read_then(&passport, "In the blue folder.").to_vec());
        let mut harness = harness(store, &fake);
        ask(&mut harness, "Where is my passport?");
        let dark = harness.ctx.global_style().visuals.dark_mode;
        assert_eq!(dark, choice == ThemeChoice::Dark);
        let (tint, _) = oldbrainfix_gui::theme::question_bubble(dark);
        bubble_and_card(&harness, "Where is my passport?");
        let mut texts = Vec::new();
        for egui::epaint::ClippedShape { shape, .. } in &harness.output().shapes {
            inked(shape, &mut texts);
        }
        let ink = texts
            .iter()
            .find(|(text, _)| text == "Where is my passport?")
            .map(|(_, colour)| *colour)
            .unwrap();
        let ratio = oldbrainfix_gui::theme::contrast(ink, tint);
        assert!(ratio >= 4.5, "{ratio} at {choice:?}");
        assert_eq!(
            drawn_size(&harness, "Where is my passport?"),
            drawn_size(&harness, "In the blue folder."),
            "at {size:?}"
        );
    }
    Ok(())
}

/// The models a local Ollama lists in the tests (obf-1249).
const LISTED: [&str; 3] = ["qwen2.5:3b", "qwen3:4b", "llama3.2:3b"];

/// A store asking a local Ollama for `model`, the AI on.
fn ollama(model: &str) -> Result<Store, Box<dyn std::error::Error>> {
    let (store, _) = store()?;
    store.set_ask_protocol(Protocol::OpenAi)?;
    store.set_ask_model(model)?;
    Ok(store)
}

/// The model badge left of the question field, whatever model it
/// names (obf-1346).
fn model_badge<'a>(harness: &'a Harness<'_, App>) -> egui_kittest::Node<'a> {
    let t = L10n::new("en");
    let start = t.setting_badge_label(t.ask_model(), "");
    match harness
        .query_all_by(move |n| {
            n.role() == Role::Button && n.label().is_some_and(|l| l.starts_with(&start))
        })
        .next()
    {
        Some(node) => node,
        None => panic!("no model badge"),
    }
}

/// What the model badge says to a screen reader for `model`.
fn model_label(model: &str) -> String {
    let t = L10n::new("en");
    t.setting_badge_label(t.ask_model(), model)
}

/// Opens the model badge's list (obf-1249, obf-1346).
fn open_models(harness: &mut Harness<'_, App>) {
    model_badge(harness).click();
    harness.run();
}

/// What the AI settings' model field holds, shown over the Agenda.
fn settings_model(harness: &mut Harness<'_, App>) -> Option<String> {
    let t = L10n::new("en");
    harness.state_mut().select(Selection::Agenda);
    harness.state_mut().open(Page::AiSettings);
    harness.run();
    let value = field(harness, t.ask_model()).accesskit_node().value();
    harness.state_mut().close_page();
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    value
}

/// The model badge left of the question offers the models the provider
/// lists, without those taken off with their x; the one picked is asked
/// from then on, shown in the AI settings, and the question field keeps
/// Up and Down (obf-1249, obf-1346).
#[test]
fn the_model_badge_offers_the_listed_models_and_the_one_picked_is_asked() -> TestResult {
    let store = ollama("qwen2.5:3b")?;
    let t = L10n::new("en");
    let answer = openai_answer("In the blue folder.");
    // An OpenAI-compatible model answering without a tool is asked once
    // more to look first.
    let fake = Fake::new(vec![answer.clone(), answer]).listing(&LISTED);
    let mut harness = harness(store, &fake);
    // Read by the AI settings before the pick.
    assert_eq!(settings_model(&mut harness).as_deref(), Some("qwen2.5:3b"));
    assert_eq!(harness.state().selection(), &Selection::Ask);
    // Listed once, as the panel shows.
    assert_eq!(fake.listed_at(), ["http://localhost:11434/v1/models"]);
    assert!(labelled(&harness, &model_label("qwen2.5:3b")));
    open_models(&mut harness);
    for model in LISTED {
        assert!(labelled(&harness, model), "{model}");
    }
    assert!(!shows(&harness, t.desk_ask_models_none()));
    // The x takes a model off the list on this computer; the list stays.
    harness
        .get_by_role_and_label(Role::Button, &t.desk_ask_model_remove("llama3.2:3b"))
        .click();
    harness.run();
    assert_eq!(
        harness.state().store().ask_models_removed()?,
        ["llama3.2:3b"]
    );
    assert!(!labelled(&harness, "llama3.2:3b"));
    assert!(labelled(&harness, "qwen3:4b"));
    // A row picked is the model asked, and the list closes.
    harness.get_by_label("qwen3:4b").click();
    harness.run();
    assert_eq!(harness.state().store().ask_provider()?.model, "qwen3:4b");
    assert!(!labelled(&harness, &t.desk_ask_model_remove("qwen3:4b")));
    assert!(labelled(&harness, &model_label("qwen3:4b")));
    // The next question goes to it.
    field(&harness, t.ask_hint()).click();
    harness.run();
    field(&harness, t.ask_hint()).type_text("Where is my passport?");
    harness.run();
    harness.key_press(Key::Enter);
    harness.run();
    assert!(
        fake.sent().contains(r#""model":"qwen3:4b""#),
        "{}",
        fake.sent()
    );
    assert_eq!(harness.state().ask_panel().exchanges[0].model, "qwen3:4b");
    // Up and Down stay the question field's (obf-1231).
    assert!(field(&harness, t.ask_hint()).accesskit_node().is_focused());
    assert_eq!(pressed(&mut harness, Key::ArrowUp), "Where is my passport?");
    assert_eq!(pressed(&mut harness, Key::ArrowDown), "");
    assert_eq!(harness.state().store().ask_provider()?.model, "qwen3:4b");
    // The AI settings show the model picked.
    assert_eq!(settings_model(&mut harness).as_deref(), Some("qwen3:4b"));
    // Shown again, the panel lists again; the model removed stays off.
    assert_eq!(fake.listed_at().len(), 2);
    open_models(&mut harness);
    assert!(labelled(&harness, "qwen2.5:3b"));
    assert!(!labelled(&harness, "llama3.2:3b"));
    Ok(())
}

/// A provider that lists nothing leaves "Other model…" at the end of
/// the model badge's list to type into; the name typed is the model
/// asked once Enter takes it, not as it is typed, and a model taken off
/// the list comes back once typed (obf-1249, obf-1346).
#[test]
fn without_a_list_other_model_takes_the_name_typed_with_enter() -> TestResult {
    let store = ollama("")?;
    store.remove_ask_model("llama3.2:3b")?;
    let t = L10n::new("en");
    let fake = Fake::default();
    let mut harness = harness(store, &fake);
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    assert_eq!(fake.listed_at().len(), 1);
    assert!(shows(&harness, t.ask_unready_model()));
    // No model yet: the badge says so.
    assert!(labelled(&harness, &model_label(t.desk_ask_model_none())));
    open_models(&mut harness);
    assert!(shows(&harness, t.desk_ask_models_none()));
    field(&harness, t.desk_ask_other_model()).click();
    harness.run();
    // A click into the field keeps the list open.
    assert!(shows(&harness, t.desk_ask_models_none()));
    field(&harness, t.desk_ask_other_model()).type_text("llama3.2:3b");
    harness.run();
    assert_eq!(harness.state().store().ask_provider()?.model, "");
    harness.key_press(Key::Enter);
    harness.run();
    assert_eq!(harness.state().store().ask_provider()?.model, "llama3.2:3b");
    assert!(harness.state().store().ask_models_removed()?.is_empty());
    assert!(!shows(&harness, t.ask_unready_model()));
    // Taken, the list closes and the badge names it.
    assert!(!shows(&harness, t.desk_ask_models_none()));
    assert!(labelled(&harness, &model_label("llama3.2:3b")));
    // Not listed again for the same provider.
    assert_eq!(fake.listed_at().len(), 1);
    Ok(())
}

/// "Other model…" at the end of a list the provider gave takes a name it
/// does not list, and the list closes (obf-1346).
#[test]
fn other_model_takes_a_name_the_provider_does_not_list() -> TestResult {
    let store = ollama("qwen2.5:3b")?;
    let t = L10n::new("en");
    let fake = Fake::default().listing(&LISTED);
    let mut harness = harness(store, &fake);
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    open_models(&mut harness);
    assert!(labelled(&harness, "qwen3:4b"));
    field(&harness, t.desk_ask_other_model()).click();
    harness.run();
    field(&harness, t.desk_ask_other_model()).type_text(" mistral:7b ");
    harness.run();
    harness.key_press(Key::Enter);
    harness.run();
    assert_eq!(harness.state().store().ask_provider()?.model, "mistral:7b");
    assert!(!labelled(&harness, "qwen3:4b"));
    assert!(labelled(&harness, &model_label("mistral:7b")));
    assert!(harness.state().ask_panel().other_model.is_empty());
    Ok(())
}

/// Nothing is listed while the provider may not be asked: Anthropic
/// without a key, or the AI off (obf-1249).
#[test]
fn nothing_is_listed_while_the_provider_may_not_be_asked() -> TestResult {
    let (store, _) = store()?;
    store.set_ask_key("")?;
    let fake = Fake::default().listing(&LISTED);
    let mut harness = harness(store, &fake);
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    assert_eq!(harness.state().selection(), &Selection::Ask);
    assert!(fake.listed_at().is_empty());
    // The key entered, the panel lists once it shows again.
    harness.state().store().set_ask_key("sk-ant-test-key")?;
    harness.state_mut().select(Selection::Agenda);
    harness.run();
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    assert_eq!(
        fake.listed_at(),
        ["https://api.anthropic.com/v1/models?limit=1000"]
    );
    Ok(())
}

/// An OpenAI-compatible model's answer `text`, without a tool.
fn openai_answer(text: &str) -> Value {
    json!({
        "choices": [{
            "finish_reason": "stop",
            "message": {"content": text, "role": "assistant"},
        }],
    })
}

/// Off the window's thread, as the desktop lists, the models arrive
/// once listed; a question asked closes the list and greys the model and
/// Changes badges until it is answered (obf-1249, obf-1346).
#[test]
fn off_the_windows_thread_the_models_arrive_and_the_badges_wait_while_asking() -> TestResult {
    let store = ollama("qwen2.5:3b")?;
    let t = L10n::new("en");
    let answer = openai_answer("In the blue folder.");
    let fake = Fake::new(vec![answer.clone(), answer]).listing(&LISTED);
    let (open, gate) = std::sync::mpsc::channel();
    let mut app = App::new(store, "en");
    app.set_ask_transport(Arc::new(Held {
        fake: fake.clone(),
        gate: Mutex::new(gate),
        first: std::sync::atomic::AtomicBool::new(true),
    }));
    app.set_redraw(Arc::new(|| {}));
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 900.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    harness.run();
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    until(&mut harness, |app| !app.ask_panel().listed.is_empty());
    assert_eq!(fake.listed_at().len(), 1);
    field(&harness, t.ask_hint()).type_text("Where is my passport?");
    harness.run();
    open_models(&mut harness);
    assert!(labelled(&harness, "qwen3:4b"));
    // Ctrl+Enter asks with the list open.
    harness.key_press_modifiers(Modifiers::COMMAND, Key::Enter);
    harness.run_steps(3);
    assert_eq!(
        harness.state().ask_panel().asking.as_deref(),
        Some("Where is my passport?")
    );
    assert!(!labelled(&harness, "qwen3:4b"));
    assert!(model_badge(&harness).accesskit_node().is_disabled());
    assert!(
        harness
            .get_by_role_and_label(Role::Button, t.phone_ask_read_only())
            .accesskit_node()
            .is_disabled()
    );
    open.send(())?;
    until(&mut harness, |app| !app.ask_panel().exchanges.is_empty());
    assert!(!model_badge(&harness).accesskit_node().is_disabled());
    assert_eq!(harness.state().ask_panel().exchanges[0].model, "qwen2.5:3b");
    Ok(())
}

/// The AI settings typed into over the panel list nothing while typed;
/// closed, the panel lists once at the address typed (obf-1249).
#[test]
fn a_provider_changed_in_the_settings_is_listed_once_they_close() -> TestResult {
    let store = ollama("qwen2.5:3b")?;
    let t = L10n::new("en");
    let fake = Fake::default().listing(&LISTED);
    let mut harness = harness(store, &fake);
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    assert_eq!(fake.listed_at(), ["http://localhost:11434/v1/models"]);
    harness.state_mut().open(Page::AiSettings);
    harness.run();
    assert_eq!(harness.state().selection(), &Selection::Ask);
    field(&harness, t.ask_url()).click();
    harness.run();
    for c in "http://192.168.1.20:11434/v1".chars() {
        field(&harness, t.ask_url()).type_text(&c.to_string());
        harness.run();
    }
    assert_eq!(
        harness.state().store().ask_provider()?.url,
        "http://192.168.1.20:11434/v1"
    );
    assert_eq!(fake.listed_at().len(), 1);
    harness.state_mut().close_page();
    harness.run();
    assert_eq!(
        fake.listed_at(),
        [
            "http://localhost:11434/v1/models",
            "http://192.168.1.20:11434/v1/models"
        ]
    );
    Ok(())
}

/// A provider listing hundreds of models keeps the list inside the
/// window, scrolled (obf-1249).
#[test]
fn a_long_list_of_models_scrolls_inside_the_window() -> TestResult {
    let store = ollama("model-0")?;
    let many: Vec<&'static str> = (0..300)
        .map(|i| &*Box::leak(format!("model-{i}").into_boxed_str()))
        .collect();
    let fake = Fake::default().listing(&many);
    let mut harness = harness(store, &fake);
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    open_models(&mut harness);
    let window = egui::Rect::from_min_size(egui::Pos2::ZERO, egui::vec2(1280.0, 900.0));
    let first = harness.get_by_label("model-0").rect();
    assert!(window.contains_rect(first), "{first:?}");
    // The list's popup: the area in front holding its first row.
    let list = harness
        .ctx
        .memory(|m| {
            m.layer_ids()
                .filter(|l| l.order == egui::Order::Foreground && m.areas().is_visible(l))
                .filter_map(|l| m.area_rect(l.id))
                .find(|r| r.contains_rect(first))
        })
        .ok_or("no list")?;
    assert!(window.contains_rect(list), "{list:?}");
    assert!(list.height() < 400.0, "{list:?}");
    Ok(())
}

// ------------------------------------------------------------ the chats

/// A question answered `text` as the thread keeps it (obf-1232).
fn chat_entry(question: &str, text: &str) -> oldbrainfix_core::ask_thread::ThreadEntry {
    oldbrainfix_core::ask_thread::ThreadEntry {
        question: question.into(),
        answer: oldbrainfix_core::ask::Answer {
            text: text.into(),
            notes: Vec::new(),
            read: Vec::new(),
            cut: false,
            unchecked: false,
        },
        provider: "Anthropic".into(),
        model: "claude".into(),
        kept: None,
        added: None,
        changes: Vec::new(),
    }
}

/// Keeps a chat on `question` in `store` and leaves it with New chat.
fn left_chat(store: &Store, question: &str) -> TestResult {
    oldbrainfix_core::ask_thread::keep_thread(store, &[chat_entry(question, "Answered.")])?;
    oldbrainfix_core::ask_thread::new_chat(store)?;
    Ok(())
}

/// The first questions of the earlier chats this Device keeps, the one
/// left last first.
fn kept_chats(harness: &Harness<'_, App>) -> Vec<String> {
    oldbrainfix_core::ask_thread::chats(harness.state().store())
        .unwrap()
        .iter()
        .map(|chat| chat[0].question.clone())
        .collect()
}

/// Whether a button is labelled `label`.
fn button(harness: &Harness<'_, App>, label: &str) -> bool {
    harness
        .query_all_by_role_and_label(Role::Button, label)
        .next()
        .is_some()
}

#[test]
fn new_chat_and_chats_show_only_with_a_thread_and_earlier_chats() -> TestResult {
    let (store, passport) = store()?;
    let t = L10n::new("en");
    let fake = Fake::new(read_then(&passport, "In the blue folder.").to_vec());
    let mut harness = harness(store, &fake);
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    assert!(!button(&harness, t.ask_new_chat()));
    assert!(!button(&harness, t.ask_chats()));
    ask(&mut harness, "Where is my passport?");
    // As Start over is; no earlier chat yet.
    assert!(button(&harness, t.ask_new_chat()));
    assert!(button(&harness, t.ask_start_over()));
    assert!(!button(&harness, t.ask_chats()));
    Ok(())
}

#[test]
fn new_chat_keeps_the_thread_under_chats_and_empties_the_panel_keeping_what_is_typed() -> TestResult
{
    let (store, passport) = store()?;
    let t = L10n::new("en");
    let fake = Fake::new(read_then(&passport, "In the blue folder.").to_vec());
    let mut harness = harness(store, &fake);
    ask(&mut harness, "Where is my passport?");
    field(&harness, t.ask_hint()).type_text("And the ID card?");
    harness.run();
    press(&mut harness, t.ask_new_chat());
    let panel = harness.state().ask_panel();
    assert!(panel.exchanges.is_empty());
    assert_eq!(panel.question, "And the ID card?");
    assert_eq!(panel.chats, ["Where is my passport?"]);
    assert!(kept_thread(&harness).is_empty());
    assert_eq!(kept_chats(&harness), ["Where is my passport?"]);
    assert!(!shows(&harness, "In the blue folder."));
    assert!(!button(&harness, t.ask_new_chat()));
    assert!(!button(&harness, t.ask_start_over()));
    assert!(button(&harness, t.ask_chats()));
    // The field keeps the keyboard.
    assert!(field(&harness, t.ask_hint()).is_focused());
    Ok(())
}

#[test]
fn chats_lists_the_earlier_chats_the_one_left_last_first_and_opens_the_one_clicked() -> TestResult {
    let (store, _) = store()?;
    let t = L10n::new("en");
    left_chat(&store, "What is the wifi password?")?;
    left_chat(&store, "Where is my passport?")?;
    oldbrainfix_core::ask_thread::keep_thread(
        &store,
        &[chat_entry("Where are the winter tyres?", "In the cellar.")],
    )?;
    let mut harness = harness(store, &Fake::default());
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    assert!(shows(&harness, "In the cellar."));
    press(&mut harness, t.ask_chats());
    let top = |label: &str| {
        harness
            .get_by_role_and_label(Role::Button, label)
            .rect()
            .min
            .y
    };
    assert!(top("Where is my passport?") < top("What is the wifi password?"));
    press(&mut harness, "What is the wifi password?");
    let panel = harness.state().ask_panel();
    let questions: Vec<&str> = panel
        .exchanges
        .iter()
        .map(|a| a.question.as_str())
        .collect();
    assert_eq!(questions, ["What is the wifi password?"]);
    // The chat shown before goes first among them.
    assert_eq!(
        panel.chats,
        ["Where are the winter tyres?", "Where is my passport?"]
    );
    assert_eq!(kept_thread(&harness), ["What is the wifi password?"]);
    assert_eq!(
        kept_chats(&harness),
        ["Where are the winter tyres?", "Where is my passport?"]
    );
    assert!(!shows(&harness, "In the cellar."));
    // The menu closed.
    assert!(!button(&harness, "Where is my passport?"));
    Ok(())
}

#[test]
fn start_over_drops_the_open_chat_and_leaves_the_earlier_ones() -> TestResult {
    let (store, _) = store()?;
    let t = L10n::new("en");
    left_chat(&store, "What is the wifi password?")?;
    oldbrainfix_core::ask_thread::keep_thread(
        &store,
        &[chat_entry("Where are the winter tyres?", "In the cellar.")],
    )?;
    let mut harness = harness(store, &Fake::default());
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    press(&mut harness, t.ask_start_over());
    assert!(kept_thread(&harness).is_empty());
    assert_eq!(kept_chats(&harness), ["What is the wifi password?"]);
    assert_eq!(
        harness.state().ask_panel().chats,
        ["What is the wifi password?"]
    );
    assert!(button(&harness, t.ask_chats()));
    Ok(())
}

#[test]
fn while_a_question_is_asked_new_chat_and_chats_wait() -> TestResult {
    let (store, passport) = store()?;
    let t = L10n::new("en");
    left_chat(&store, "What is the wifi password?")?;
    oldbrainfix_core::ask_thread::keep_thread(
        &store,
        &[chat_entry("Where are the winter tyres?", "In the cellar.")],
    )?;
    let fake = Fake::new(read_then(&passport, "In the blue folder.").to_vec());
    let mut app = App::new(store, "en");
    app.set_ask_transport(Arc::new(Slow(fake)));
    app.set_redraw(Arc::new(|| {}));
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 900.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    harness.run();
    ask_off_thread(&mut harness, "Where is my passport?");
    assert!(harness.state().ask_panel().asking.is_some());
    assert!(!button(&harness, t.ask_new_chat()));
    assert!(!button(&harness, t.ask_chats()));
    until(&mut harness, |app| app.ask_panel().exchanges.len() == 2);
    assert!(button(&harness, t.ask_new_chat()));
    assert!(button(&harness, t.ask_chats()));
    Ok(())
}

#[test]
fn in_german_the_rows_buttons_stay_inside_the_window() -> TestResult {
    let (store, _) = store()?;
    let t = L10n::new("de");
    left_chat(&store, "Wie lautet das WLAN-Passwort?")?;
    oldbrainfix_core::ask_thread::keep_thread(
        &store,
        &[chat_entry("Wo sind die Winterreifen?", "Im Keller.")],
    )?;
    let mut harness = harness_in(store, &Fake::default(), "de");
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    let window = 1280.0;
    for label in [t.ask_new_chat(), t.ask_chats(), t.ask_start_over()] {
        let rect = harness.get_by_role_and_label(Role::Button, label).rect();
        assert!(rect.max.x <= window, "{label} {rect:?}");
    }
    Ok(())
}

#[test]
fn a_long_list_of_chats_scrolls_and_a_long_question_is_cut_inside_the_window() -> TestResult {
    let (store, _) = store()?;
    let t = L10n::new("en");
    let long = format!("Where {}?", "is the long thing ".repeat(20));
    left_chat(&store, &long)?;
    for i in 0..49 {
        left_chat(&store, &format!("Question {i}"))?;
    }
    oldbrainfix_core::ask_thread::keep_thread(
        &store,
        &[chat_entry("Where are the winter tyres?", "In the cellar.")],
    )?;
    let mut harness = harness(store, &Fake::default());
    harness.key_press_modifiers(Modifiers::COMMAND, Key::J);
    harness.run();
    assert_eq!(harness.state().ask_panel().chats.len(), 50);
    press(&mut harness, t.ask_chats());
    let window = egui::Rect::from_min_size(egui::Pos2::ZERO, egui::vec2(1280.0, 900.0));
    let first = harness.get_by_label("Question 48").rect();
    assert!(window.contains_rect(first), "{first:?}");
    let list = harness
        .ctx
        .memory(|m| {
            m.layer_ids()
                .filter(|l| l.order == egui::Order::Foreground && m.areas().is_visible(l))
                .filter_map(|l| m.area_rect(l.id))
                .find(|r| r.contains_rect(first))
        })
        .ok_or("no list")?;
    assert!(window.contains_rect(list), "{list:?}");
    assert!(list.height() < 460.0, "{list:?}");
    assert!(list.width() < 420.0, "{list:?}");
    Ok(())
}
