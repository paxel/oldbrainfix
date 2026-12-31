//! Ask end to end against a real local model ([obf-1024], #331): the
//! questions go through the real code path, [`Store::ask`] with the real
//! [`Web`] transport, to an Ollama the script `tool/ask-e2e.sh` starts in
//! a container, on seeded Notes. The desktop's path asks the store as the
//! Ask panel does. The phone asks its own provider through the Dart core
//! (obf-1192, ADR 0063), which none of these tests covers. The panel
//! itself is drawn with a real answer into PNG files for the report. Two
//! questions in one session stand in the panel's thread (#315). A real
//! answer is copied as text and added to a Note with Add to Note…
//! (#316).
//!
//! Every test is ignored: neither `cargo test` nor CI runs them. The
//! script does, one at a time:
//!
//! ```sh
//! tool/ask-e2e.sh run
//! ```
//!
//! What is asserted does not depend on the model's wording: an answer
//! arrives within the time limit, it has words, the Notes read include the
//! seeded Note that holds the answer, a question the Notes hold no answer
//! to ends with "That's not in your Notes" or links no Note, and a failure
//! comes back as its kind with a message. Each test prints the question,
//! the answer, the Notes read and the timings of every round first, so a
//! red test still says what happened.
//!
//! [obf-1024]: https://github.com/paxel/oldbrainfix/issues/331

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
use std::collections::HashMap;
use std::net::{Ipv4Addr, TcpListener};
use std::path::PathBuf;
use std::rc::Rc;
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use chrono::{DateTime, NaiveDateTime, Utc};
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::ask::{
    AskError, Asked, Conversation, Protocol, Reply, Request, Transport, Web,
};
use oldbrainfix_core::{Notes, SigningKey, Store};
use oldbrainfix_gui::App;
use oldbrainfix_gui::l10n::L10n;
use oldbrainfix_gui::media::Clipboard;
use serde_json::Value;

type TestResult = Result<(), Box<dyn std::error::Error>>;

// ------------------------------------------------------------ settings

fn setting(key: &str, default: &str) -> String {
    std::env::var(key)
        .ok()
        .filter(|v| !v.trim().is_empty())
        .unwrap_or_else(|| default.to_string())
}

fn seconds(key: &str, default: u64) -> Duration {
    Duration::from_secs(
        setting(key, &default.to_string())
            .parse()
            .unwrap_or(default),
    )
}

/// The OpenAI-compatible base URL of the Ollama the script started.
fn url() -> String {
    setting("ASK_E2E_URL", "http://127.0.0.1:11435/v1")
}

/// The model asked.
fn model() -> String {
    setting("ASK_E2E_MODEL", "qwen2.5:3b")
}

/// How long one question may take to count as answered in time.
fn limit() -> Duration {
    seconds("ASK_E2E_LIMIT_SECS", 120)
}

/// How long a test waits for an answer at all before it gives up.
fn hard_cap() -> Duration {
    seconds("ASK_E2E_HARD_SECS", 900)
}

/// Where the panel's PNG files go: never into the repo.
fn shots_dir() -> PathBuf {
    let dir = std::env::var_os("ASK_E2E_SHOTS").map_or_else(
        || std::env::temp_dir().join("oldbrainfix-ask-e2e"),
        PathBuf::from,
    );
    std::fs::create_dir_all(&dir).unwrap();
    dir
}

/// An address on this computer where nothing listens, as an Ollama that
/// is stopped.
fn stopped_url() -> String {
    let port = TcpListener::bind((Ipv4Addr::LOCALHOST, 0))
        .and_then(|l| l.local_addr())
        .map(|a| a.port())
        .unwrap();
    format!("http://127.0.0.1:{port}/v1")
}

/// A model name Ollama does not have.
const NO_MODEL: &str = "no-such-model-obf:1b";

// ---------------------------------------------------- the seeded Notes

/// The Notes seeded on the desktop: the answers among things that are
/// not.
const PASSPORT: &str = "Passport is in the blue folder in the desk drawer";
const WIFI: &str = "Wifi password at home: kiwi-sunset-42";
const TYRES: &str = "Winterreifen stehen im Keller, linkes Regal";
const OTHERS: [&str; 7] = [
    "Dentist Dr. Weber on Tuesday 3 December at 10:30",
    "Buy oat milk and coffee beans",
    "Call grandma about the birthday cake",
    "Bike lock code 4711",
    "Spare house key is with the neighbour Mrs. Lange",
    "Insurance papers in the green box on the wardrobe",
    "The car goes to the garage for its inspection in March",
];

/// A question the Notes hold no answer to.
const UNKNOWN: &str = "What is my mother's maiden name?";

/// This computer's wall clock, as the app reads it.
fn wall(t: DateTime<Utc>) -> NaiveDateTime {
    t.with_timezone(&chrono::Local).naive_local()
}

/// A store with the seeded Notes and "AI (experimental)" switched on
/// (#334), asking `url` for `model` with the OpenAI-compatible protocol;
/// the Notes' ids by their texts.
fn seeded(
    seed: u8,
    url: &str,
    model: &str,
) -> Result<(Store, HashMap<String, String>), Box<dyn std::error::Error>> {
    let store = Store::in_memory(Box::new(Utc::now), move || {
        Ok(SigningKey::from_seed([seed; 32]))
    })?;
    let notes = Notes::new(&store);
    let mut ids = HashMap::new();
    for text in [PASSPORT, WIFI, TYRES].into_iter().chain(OTHERS) {
        let note = notes.capture(text, None, None)?;
        ids.insert(text.to_string(), note.id);
    }
    store.set_ai_on(true)?;
    store.set_ask_protocol(Protocol::OpenAi)?;
    store.set_ask_url(url)?;
    store.set_ask_model(model)?;
    Ok((store, ids))
}

// ------------------------------------------------- the recorded rounds

/// One request to the provider and what came back.
#[derive(Debug, Clone)]
struct Round {
    took: Duration,
    /// The HTTP status, or why no reply came.
    status: Result<u16, String>,
    prompt_tokens: Option<u64>,
    completion_tokens: Option<u64>,
    /// The tools the model called, with their arguments as it sent them.
    calls: Vec<(String, String)>,
    /// The model's words, or the error body, cut short.
    text: String,
    finish: String,
    /// The length of a thinking text the reply carried, if any.
    reasoning: Option<usize>,
}

/// The real network, keeping every round it carried.
#[derive(Clone)]
struct Recorded {
    web: Arc<Web>,
    rounds: Arc<Mutex<Vec<Round>>>,
    /// The body of every request, in turn.
    sent: Arc<Mutex<Vec<String>>>,
}

impl Recorded {
    fn new() -> Recorded {
        Recorded {
            web: Arc::new(Web::new()),
            rounds: Arc::default(),
            sent: Arc::default(),
        }
    }

    fn sent(&self) -> Vec<String> {
        self.sent.lock().unwrap().clone()
    }

    fn rounds(&self) -> Vec<Round> {
        self.rounds.lock().unwrap().clone()
    }
}

impl Transport for Recorded {
    fn post(&self, request: &Request) -> Result<Reply, String> {
        self.sent.lock().unwrap().push(request.body.clone());
        let started = Instant::now();
        let reply = self.web.post(request);
        let took = started.elapsed();
        let round = match &reply {
            Ok(reply) => round_of(took, reply),
            Err(why) => Round {
                took,
                status: Err(why.clone()),
                prompt_tokens: None,
                completion_tokens: None,
                calls: Vec::new(),
                text: String::new(),
                finish: String::new(),
                reasoning: None,
            },
        };
        self.rounds.lock().unwrap().push(round);
        reply
    }
}

fn round_of(took: Duration, reply: &Reply) -> Round {
    let body: Value = serde_json::from_str(&reply.body).unwrap_or(Value::Null);
    let message = body.pointer("/choices/0/message");
    let text = message
        .and_then(|m| m.get("content"))
        .and_then(Value::as_str)
        .map_or_else(|| reply.body.chars().take(300).collect(), |t| t.to_string());
    let calls = message
        .and_then(|m| m.get("tool_calls"))
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .map(|call| {
            let name = call
                .pointer("/function/name")
                .and_then(Value::as_str)
                .unwrap_or_default()
                .to_string();
            let args = match call.pointer("/function/arguments") {
                Some(Value::String(text)) => text.clone(),
                Some(other) => other.to_string(),
                None => String::new(),
            };
            (name, args)
        })
        .collect();
    let reasoning = message
        .and_then(|m| m.get("reasoning").or_else(|| m.get("reasoning_content")))
        .and_then(Value::as_str)
        .map(str::len);
    Round {
        took,
        status: Ok(reply.status),
        prompt_tokens: body.pointer("/usage/prompt_tokens").and_then(Value::as_u64),
        completion_tokens: body
            .pointer("/usage/completion_tokens")
            .and_then(Value::as_u64),
        calls,
        text,
        finish: body
            .pointer("/choices/0/finish_reason")
            .and_then(Value::as_str)
            .unwrap_or_default()
            .to_string(),
        reasoning,
    }
}

/// "Let the model think" is off, the default (#318): every request asked
/// the model not to think, Ollama split no thinking out of a reply, and
/// none was left in the answer `text`.
fn asked_not_to_think(transport: &Recorded, text: &str) {
    for body in transport.sent() {
        let body: Value = serde_json::from_str(&body).expect("a JSON request");
        assert_eq!(
            body["reasoning_effort"], "none",
            "a request without reasoning_effort none"
        );
    }
    for round in transport.rounds() {
        assert_eq!(round.reasoning.unwrap_or(0), 0, "thinking came back");
    }
    assert!(!text.contains("</think>"), "thinking in the answer");
}

/// The Note `id` by its text, for the printout.
fn titled(ids: &HashMap<String, String>, id: &str) -> String {
    ids.iter().find(|(_, v)| v.as_str() == id).map_or_else(
        || format!("{id} (no seeded Note)"),
        |(text, _)| format!("\"{text}\""),
    )
}

fn print_rounds(rounds: &[Round]) {
    for (n, round) in rounds.iter().enumerate() {
        let status = match &round.status {
            Ok(status) => format!("HTTP {status}"),
            Err(why) => format!("no reply: {why}"),
        };
        let tokens = match (round.prompt_tokens, round.completion_tokens) {
            (Some(p), Some(c)) => format!("prompt {p} / out {c} tokens"),
            _ => "no usage".into(),
        };
        let thinking = round
            .reasoning
            .map_or_else(String::new, |n| format!(", thinking {n} chars"));
        println!(
            "  round {}: {:.1}s, {status}, {tokens}, finish {:?}{thinking}",
            n + 1,
            round.took.as_secs_f64(),
            round.finish
        );
        for (name, args) in &round.calls {
            println!("    calls {name} {args}");
        }
        if round.calls.is_empty() && !round.text.is_empty() {
            println!("    says {:?}", round.text);
        }
    }
}

/// Whether `text` is the "That's not in your Notes" kind of reply.
fn says_not_in_notes(text: &str) -> bool {
    let lower = text.to_lowercase();
    lower.contains("not in your notes") || lower.contains("nicht in deinen notizen")
}

// ------------------------------------------------------- the desktop

/// `question` asked on `store` as the Ask panel asks it, with no earlier
/// questions, through `transport`: what came back and how long it took.
fn ask_desktop(
    store: Arc<Store>,
    transport: &Recorded,
    question: &str,
) -> (Result<Asked, AskError>, Duration) {
    ask_desktop_in(store, transport, question, "en")
}

/// [`ask_desktop`] with the window in `language`, which the guide is read
/// in (obf-1223).
fn ask_desktop_in(
    store: Arc<Store>,
    transport: &Recorded,
    question: &str,
    language: &str,
) -> (Result<Asked, AskError>, Duration) {
    warm(&store);
    let (done, arrived) = std::sync::mpsc::channel();
    let transport = transport.clone();
    let question = question.to_string();
    let language = language.to_string();
    let started = Instant::now();
    std::thread::spawn(move || {
        let now = wall(store.now()).format("%Y-%m-%d %H:%M, %A").to_string();
        let mut conversation =
            Conversation::new(store.ask_provider().unwrap(), &[], &question, &now)
                .in_language(&language);
        let asked = store.ask(&mut conversation, &transport, &wall);
        drop(done.send(asked));
    });
    match arrived.recv_timeout(hard_cap()) {
        Ok(asked) => (asked, started.elapsed()),
        Err(_) => panic!("no answer within {:?}", hard_cap()),
    }
}

/// Whether a question was answered in this run, so that Ollama has read
/// Ask's system prompt and tools once.
static WARM: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

/// One untimed question before the first timed one, as after a Device's
/// first question: Ollama reads the system prompt and the tools once
/// (about 100 s on a CPU), and that is not the answer's time. A question
/// that fails (Ollama stopped, a model it lacks) warms nothing.
fn warm(store: &Arc<Store>) {
    use std::sync::atomic::Ordering;
    if WARM.load(Ordering::SeqCst) {
        return;
    }
    let Ok(provider) = store.ask_provider() else {
        return;
    };
    let now = wall(store.now()).format("%Y-%m-%d %H:%M, %A").to_string();
    let mut conversation = Conversation::new(provider, &[], "Hello", &now);
    if store
        .ask(&mut conversation, &Recorded::new(), &wall)
        .is_ok()
    {
        WARM.store(true, Ordering::SeqCst);
    }
}

/// Asks `question` on the desktop and checks that the answer comes from
/// the seeded Note `expected` in time.
fn desktop_answers(question: &str, expected: &str) -> TestResult {
    let (store, ids) = seeded(1, &url(), &model())?;
    let store = Arc::new(store);
    let transport = Recorded::new();
    let (asked, took) = ask_desktop(store, &transport, question);
    println!("=== desktop, {} at {}: {question}", model(), url());
    print_rounds(&transport.rounds());
    let asked = match asked {
        Ok(asked) => asked,
        Err(e) => panic!("no answer after {took:?}: {e:?}"),
    };
    let answer = &asked.answer;
    println!(
        "  answer after {:.1}s: {:?}",
        took.as_secs_f64(),
        answer.text
    );
    println!(
        "  links: {:?}",
        answer
            .notes
            .iter()
            .map(|id| titled(&ids, id))
            .collect::<Vec<_>>()
    );
    println!(
        "  read: {:?}",
        answer
            .read
            .iter()
            .map(|id| titled(&ids, id))
            .collect::<Vec<_>>()
    );
    println!(
        "  cut {}, link removed {}, AI Task {:?}",
        answer.cut, answer.unchecked, asked.task
    );
    assert!(!answer.text.trim().is_empty(), "an empty answer");
    let id = &ids[expected];
    assert!(
        answer.read.contains(id),
        "the Note {expected:?} was not read"
    );
    asked_not_to_think(&transport, &answer.text);
    assert!(took <= limit(), "took {took:?}, over {:?}", limit());
    Ok(())
}

#[test]
#[ignore = "needs Ollama with a model: tool/ask-e2e.sh run"]
fn the_desktop_answers_where_the_passport_is_from_its_note() -> TestResult {
    desktop_answers("Where is my passport?", PASSPORT)
}

#[test]
#[ignore = "needs Ollama with a model: tool/ask-e2e.sh run"]
fn the_desktop_answers_the_wifi_password_from_its_note() -> TestResult {
    desktop_answers("What is the wifi password at home?", WIFI)
}

#[test]
#[ignore = "needs Ollama with a model: tool/ask-e2e.sh run"]
fn the_desktop_answers_a_german_question_from_its_note() -> TestResult {
    desktop_answers("Wo sind die Winterreifen?", TYRES)
}

/// Asks `question` about the app itself with the window in `language`
/// and checks that the model read the guide, with `read_guide` or with
/// `read_compendium` (obf-1336), and linked no Note, in time (obf-1223).
fn desktop_answers_from_the_guide(question: &str, language: &str) -> TestResult {
    let (store, ids) = seeded(1, &url(), &model())?;
    let transport = Recorded::new();
    let (asked, took) = ask_desktop_in(Arc::new(store), &transport, question, language);
    println!(
        "=== desktop, {} at {}, {language}: {question}",
        model(),
        url()
    );
    let rounds = transport.rounds();
    print_rounds(&rounds);
    let asked = match asked {
        Ok(asked) => asked,
        Err(e) => panic!("no answer after {took:?}: {e:?}"),
    };
    let answer = &asked.answer;
    println!(
        "  answer after {:.1}s: {:?}",
        took.as_secs_f64(),
        answer.text
    );
    println!(
        "  links: {:?}",
        answer
            .notes
            .iter()
            .map(|id| titled(&ids, id))
            .collect::<Vec<_>>()
    );
    println!(
        "  read: {:?}",
        answer
            .read
            .iter()
            .map(|id| titled(&ids, id))
            .collect::<Vec<_>>()
    );
    assert!(!answer.text.trim().is_empty(), "an empty answer");
    let reads_guide = |name: &str| name == "read_guide" || name == "read_compendium";
    assert!(
        rounds
            .iter()
            .any(|r| r.calls.iter().any(|(name, _)| reads_guide(name))),
        "the guide was not read"
    );
    assert!(answer.notes.is_empty(), "a Note linked: {:?}", answer.notes);
    asked_not_to_think(&transport, &answer.text);
    assert!(took <= limit(), "took {took:?}, over {:?}", limit());
    Ok(())
}

#[test]
#[ignore = "needs Ollama with a model: tool/ask-e2e.sh run"]
fn the_desktop_answers_how_it_helps_from_the_guide() -> TestResult {
    desktop_answers_from_the_guide("How can you help me?", "en")
}

#[test]
#[ignore = "needs Ollama with a model: tool/ask-e2e.sh run"]
fn the_desktop_answers_a_german_question_about_the_app_from_the_guide() -> TestResult {
    desktop_answers_from_the_guide("Wie kannst du mir helfen?", "de")
}

#[test]
#[ignore = "needs Ollama with a model: tool/ask-e2e.sh run"]
fn the_desktop_says_what_is_not_in_the_notes() -> TestResult {
    let (store, ids) = seeded(1, &url(), &model())?;
    let transport = Recorded::new();
    let (asked, took) = ask_desktop(Arc::new(store), &transport, UNKNOWN);
    println!("=== desktop, {} at {}: {UNKNOWN}", model(), url());
    print_rounds(&transport.rounds());
    let asked = match asked {
        Ok(asked) => asked,
        Err(e) => panic!("no answer after {took:?}: {e:?}"),
    };
    let answer = &asked.answer;
    println!(
        "  answer after {:.1}s: {:?}",
        took.as_secs_f64(),
        answer.text
    );
    println!(
        "  links: {:?}",
        answer
            .notes
            .iter()
            .map(|id| titled(&ids, id))
            .collect::<Vec<_>>()
    );
    println!(
        "  read: {:?}",
        answer
            .read
            .iter()
            .map(|id| titled(&ids, id))
            .collect::<Vec<_>>()
    );
    assert!(!answer.text.trim().is_empty(), "an empty answer");
    assert!(
        answer.notes.is_empty() || says_not_in_notes(&answer.text),
        "an answer from the Notes to a question they hold nothing about"
    );
    assert!(took <= limit(), "took {took:?}, over {:?}", limit());
    Ok(())
}

/// The desktop asking `url` for `model`, expected to fail: the failure.
fn desktop_fails(url: &str, model: &str) -> AskError {
    let (store, _) = seeded(1, url, model).unwrap();
    let transport = Recorded::new();
    let (asked, took) = ask_desktop(Arc::new(store), &transport, "Where is my passport?");
    println!("=== desktop, {model} at {url}: Where is my passport?");
    print_rounds(&transport.rounds());
    match asked {
        Ok(asked) => panic!("answered after {took:?}: {:?}", asked.answer.text),
        Err(e) => {
            println!("  failure after {:.1}s: {e:?}", took.as_secs_f64());
            println!("  as said: {e}");
            e
        }
    }
}

#[test]
#[ignore = "needs Ollama with a model: tool/ask-e2e.sh run"]
fn the_desktop_says_ollama_gave_no_reply_when_it_is_stopped() {
    match desktop_fails(&stopped_url(), &model()) {
        AskError::Network(message) => assert!(!message.trim().is_empty()),
        other => panic!("not a network failure: {other:?}"),
    }
}

#[test]
#[ignore = "needs Ollama with a model: tool/ask-e2e.sh run"]
fn the_desktop_says_the_provider_failed_for_a_model_it_lacks() {
    match desktop_fails(&url(), NO_MODEL) {
        AskError::Provider(status, message) => {
            assert!((400..600).contains(&status), "status {status}");
            assert!(!message.trim().is_empty());
        }
        other => panic!("not a provider failure: {other:?}"),
    }
}

/// The two questions of one session (#315).
const FIRST: &str = "Where is my passport?";
const SECOND: &str = "What is the wifi password?";

// ------------------------------------------------- the panel's frames

/// The Ask panel over the seeded Notes asking `url` for `model`, with
/// `question` asked and answered (or failed), drawn into `name` in the
/// shots' folder; a failure also with its announcement opened, into
/// `name` ending in `-details.png`.
fn shoot_panel(url: &str, model: &str, question: &str, name: &str) -> TestResult {
    let (store, ids) = seeded(1, url, model)?;
    let transport = Recorded::new();
    let mut app = App::new(store, "en");
    app.set_wall_clock(Arc::new(wall));
    app.set_ask_transport(Arc::new(transport.clone()));
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 900.0))
        .with_theme(egui::Theme::Light)
        .wgpu()
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    harness.input_mut().system_theme = Some(egui::Theme::Light);
    harness.run_steps(4);
    harness.key_press_modifiers(egui::Modifiers::COMMAND, egui::Key::J);
    harness.run();
    harness.get_by(|n| n.is_focused()).type_text(question);
    harness.run();
    let started = Instant::now();
    // Without a way to wake the window the panel asks at once, here.
    harness.key_press(egui::Key::Enter);
    harness.run();
    let took = started.elapsed();
    harness.run_steps(4);
    println!("=== panel, {model} at {url}: {question}");
    print_rounds(&transport.rounds());
    match harness.state().ask_panel().exchanges.last() {
        Some(asked) => {
            println!(
                "  answer after {:.1}s: {:?}",
                took.as_secs_f64(),
                asked.answer.text
            );
            println!(
                "  sources shown: {:?}",
                asked.sources.iter().map(|(_, t)| t).collect::<Vec<_>>()
            );
            println!(
                "  also read shown: {:?}",
                asked.also_read.iter().map(|(_, t)| t).collect::<Vec<_>>()
            );
            println!(
                "  read: {:?}",
                asked
                    .answer
                    .read
                    .iter()
                    .map(|id| titled(&ids, id))
                    .collect::<Vec<_>>()
            );
        }
        None => println!(
            "  no answer after {:.1}s; under the question: {:?}",
            took.as_secs_f64(),
            harness
                .state()
                .ask_panel()
                .failed
                .as_ref()
                .map(|f| (&f.cause, &f.fix, &f.details))
        ),
    }
    let file = shots_dir().join(name);
    harness.render()?.save(&file)?;
    println!("  drawn: {}", file.display());
    // A failure stays under its question; Details… shows why (#317).
    let details = L10n::new("en").ask_failure_details();
    if harness.query_by_label(details).is_some() {
        harness.get_by_label(details).click();
        harness.run_steps(4);
        let file = shots_dir().join(name.replace(".png", "-details.png"));
        harness.render()?.save(&file)?;
        println!("  drawn: {}", file.display());
    }
    Ok(())
}

/// The AI settings at the Ask panel's card for the seeded provider (#318):
/// "Let the model think" off, and the models tried with Ask, into
/// `ask-settings.png`. Needs no model, only lavapipe or a GPU.
#[test]
#[ignore = "needs a GPU or lavapipe: tool/ask-e2e.sh run"]
fn the_ai_settings_name_the_models_tried_with_ask() -> TestResult {
    let (store, _) = seeded(1, &url(), &model())?;
    let mut app = App::new(store, "en");
    app.open(oldbrainfix_gui::Page::AiSettings);
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 1100.0))
        .with_theme(egui::Theme::Light)
        .wgpu()
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    harness.input_mut().system_theme = Some(egui::Theme::Light);
    harness.run_steps(4);
    let t = L10n::new("en");
    for shown in [t.ask_thinks(), t.ask_models_title(), t.ask_model_qwen25()] {
        assert!(harness.query_by_label(shown).is_some(), "{shown}");
    }
    let file = shots_dir().join("ask-settings.png");
    harness.render()?.save(&file)?;
    println!("  drawn: {}", file.display());
    Ok(())
}

#[test]
#[ignore = "needs Ollama with a model and a GPU or lavapipe: tool/ask-e2e.sh run"]
fn the_panel_is_drawn_with_real_answers_and_a_failure() -> TestResult {
    shoot_panel(
        &url(),
        &model(),
        "Where is my passport?",
        "ask-answered.png",
    )?;
    shoot_panel(&url(), &model(), UNKNOWN, "ask-not-in-notes.png")?;
    shoot_panel(
        &stopped_url(),
        &model(),
        "Where is my passport?",
        "ask-ollama-stopped.png",
    )?;
    Ok(())
}

#[test]
#[ignore = "needs Ollama with a model and a GPU or lavapipe: tool/ask-e2e.sh run"]
fn the_panel_holds_two_questions_of_a_session_in_its_thread() -> TestResult {
    let (store, ids) = seeded(1, &url(), &model())?;
    let transport = Recorded::new();
    let mut app = App::new(store, "en");
    app.set_wall_clock(Arc::new(wall));
    app.set_ask_transport(Arc::new(transport.clone()));
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 900.0))
        .with_theme(egui::Theme::Light)
        .wgpu()
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    harness.input_mut().system_theme = Some(egui::Theme::Light);
    harness.run_steps(4);
    harness.key_press_modifiers(egui::Modifiers::COMMAND, egui::Key::J);
    harness.run();
    println!("=== panel session, {} at {}", model(), url());
    for question in [FIRST, SECOND] {
        harness.get_by(|n| n.is_focused()).type_text(question);
        harness.run();
        let started = Instant::now();
        // Without a way to wake the window the panel asks at once, here.
        harness.key_press(egui::Key::Enter);
        harness.run();
        println!(
            "  {question} answered after {:.1}s",
            started.elapsed().as_secs_f64()
        );
        harness.run_steps(4);
    }
    print_rounds(&transport.rounds());
    let panel = harness.state().ask_panel();
    for asked in &panel.exchanges {
        println!("  thread: {:?} -> {:?}", asked.question, asked.answer.text);
        println!(
            "    sources shown {:?}, also read shown {:?}, read {:?}",
            asked.sources.iter().map(|(_, t)| t).collect::<Vec<_>>(),
            asked.also_read.iter().map(|(_, t)| t).collect::<Vec<_>>(),
            asked
                .answer
                .read
                .iter()
                .map(|id| titled(&ids, id))
                .collect::<Vec<_>>()
        );
    }
    if let Some(failed) = &panel.failed {
        println!("  not answered: {:?}", (&failed.question, &failed.cause));
    }
    let file = shots_dir().join("ask-thread.png");
    harness.render()?.save(&file)?;
    println!("  drawn: {}", file.display());
    let panel = harness.state().ask_panel();
    let questions: Vec<&str> = panel
        .exchanges
        .iter()
        .map(|a| a.question.as_str())
        .collect();
    assert_eq!(questions, [FIRST, SECOND], "both in the thread, in turn");
    for asked in &panel.exchanges {
        assert!(!asked.answer.text.trim().is_empty(), "an empty answer");
    }
    assert!(panel.exchanges[0].answer.read.contains(&ids[PASSPORT]));
    assert!(panel.exchanges[1].answer.read.contains(&ids[WIFI]));
    // Both stand in the panel, the first above the second.
    let top = |label: &str| harness.get_all_by_label(label).next().unwrap().rect().min.y;
    assert!(top(FIRST) < top(SECOND));
    // Edit puts the first into the field to ask again (#315).
    let row = harness.get_all_by_label(FIRST).next().unwrap().rect();
    let edit = L10n::new("en").edit();
    harness
        .get_all_by_label(edit)
        .find(|b| {
            let y = b.rect().center().y;
            row.min.y <= y && y <= row.max.y
        })
        .ok_or("no Edit beside the first question")?
        .click();
    harness.run();
    assert_eq!(harness.state().ask_panel().question, FIRST);
    let file = shots_dir().join("ask-thread-edit.png");
    harness.render()?.save(&file)?;
    println!("  drawn: {}", file.display());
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

#[test]
#[ignore = "needs Ollama with a model and a GPU or lavapipe: tool/ask-e2e.sh run"]
fn the_panel_copies_a_real_answer_and_adds_it_to_a_note() -> TestResult {
    const QUESTION: &str = "Where is my passport?";
    const INTO: &str = "Insurance papers in the green box on the wardrobe";
    let t = L10n::new("en");
    let (store, ids) = seeded(1, &url(), &model())?;
    let transport = Recorded::new();
    let mut app = App::new(store, "en");
    app.set_wall_clock(Arc::new(wall));
    app.set_ask_transport(Arc::new(transport.clone()));
    let copied = Copied::default();
    app.set_clipboard(Box::new(FakeClipboard(copied.clone())));
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 900.0))
        .with_theme(egui::Theme::Light)
        .wgpu()
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    harness.input_mut().system_theme = Some(egui::Theme::Light);
    harness.run_steps(4);
    harness.key_press_modifiers(egui::Modifiers::COMMAND, egui::Key::J);
    harness.run();
    harness.get_by(|n| n.is_focused()).type_text(QUESTION);
    harness.run();
    let started = Instant::now();
    // Without a way to wake the window the panel asks at once, here.
    harness.key_press(egui::Key::Enter);
    harness.run();
    let took = started.elapsed();
    harness.run_steps(4);
    println!("=== panel actions, {} at {}: {QUESTION}", model(), url());
    print_rounds(&transport.rounds());
    let asked = harness
        .state()
        .ask_panel()
        .exchanges
        .last()
        .cloned()
        .ok_or_else(|| {
            format!(
                "no answer after {:.1}s: {:?}",
                took.as_secs_f64(),
                harness.state().ask_panel().failed
            )
        })?;
    let answer = asked.answer.text.trim().to_string();
    println!("  answer after {:.1}s: {answer:?}", took.as_secs_f64());
    println!(
        "  read: {:?}",
        asked
            .answer
            .read
            .iter()
            .map(|id| titled(&ids, id))
            .collect::<Vec<_>>()
    );
    let file = shots_dir().join("ask-actions.png");
    harness.render()?.save(&file)?;
    println!("  drawn: {}", file.display());
    assert!(took <= limit(), "answered after {:.1}s", took.as_secs_f64());
    assert!(!answer.is_empty(), "an empty answer");

    // Copy as text: the answer's Markdown, the HTML beside it.
    harness
        .get_by_role_and_label(egui::accesskit::Role::Button, t.copy_text())
        .click();
    harness.run();
    {
        let copied = copied.borrow();
        println!("  copied: {copied:?}");
        let [(text, html)] = copied.as_slice() else {
            panic!("copied once: {copied:?}");
        };
        assert_eq!(text, &oldbrainfix_core::markdown::task_lists(&answer));
        let html = html.as_deref().ok_or("no HTML beside it")?;
        assert!(!html.trim().is_empty(), "empty HTML");
        assert!(!html.contains("oldbrainfix://"), "an app link in {html}");
    }

    // Add to Note…: the picker, the Note found and taken with Enter.
    harness
        .get_by_role_and_label(egui::accesskit::Role::Button, t.add_to_note())
        .click();
    harness.run_steps(4);
    harness.get_by(|n| n.is_focused()).type_text("Insurance");
    harness.run_steps(4);
    let file = shots_dir().join("ask-add-to-note.png");
    harness.render()?.save(&file)?;
    println!("  drawn: {}", file.display());
    harness.key_press(egui::Key::Enter);
    harness.run_steps(4);
    let into = &ids[INTO];
    let sections = Notes::new(harness.state().store()).sections(into)?;
    println!(
        "  sections of {INTO:?}: {:?}",
        sections.iter().map(|s| &s.text).collect::<Vec<_>>()
    );
    let [section] = sections.as_slice() else {
        panic!("one Section: {sections:?}");
    };
    assert_eq!(section.text, format!("{QUESTION}\n\n{answer}"));
    assert_eq!(section.text_format, "markdown");
    let added = t.ask_added_to(INTO);
    assert!(
        harness.query_all_by_label(&added).next().is_some(),
        "no {added:?}"
    );
    let file = shots_dir().join("ask-added.png");
    harness.render()?.save(&file)?;
    println!("  drawn: {}", file.display());
    Ok(())
}
