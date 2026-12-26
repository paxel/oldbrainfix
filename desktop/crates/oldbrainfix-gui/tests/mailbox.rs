//! The Mailbox on the desktop (obf-1323, ADR 0089): File ▸ Import…'s
//! "Mail" and the Area "Mail"'s More… ▸ "Mailbox…" open its page, which
//! saves and removes the setup and never shows the password; Fetch now
//! takes the Mails and says in plain words what came of it, each problem
//! a sentence; the page Running lists a fetch while it runs; the rhythm
//! fetches at once and every time it is due, and quietly does nothing
//! while no Mailbox with a password is set up. Driven headless by
//! egui_kittest against a fake server.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing,
    clippy::arithmetic_side_effects,
    clippy::string_slice
)]

use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use chrono::Utc;
use egui::accesskit::Role;
use egui_kittest::Harness;
use egui_kittest::kittest::{NodeT, Queryable};
use oldbrainfix_core::mail::{MailFolder, MailOnServer, MailServerError, ServerResult};
use oldbrainfix_core::{
    Mail, MailAfterFetch, MailFetch, MailProblem, MailProtocol, MailServer, MailboxSetup, Notes,
    SigningKey, Store, fetch_mail,
};
use oldbrainfix_gui::l10n::L10n;
use oldbrainfix_gui::mail_fetch::{self, MailFetching, MailServerMaker};
use oldbrainfix_gui::mailbox_view;
use oldbrainfix_gui::{App, Page, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// What no node of the window may ever show.
const SECRET: &str = "s3cret-pass";
/// What the fake server answers when it refuses (obf-1399).
const SAID: &str = "[AUTH] Application-specific password required";

fn mem() -> Result<Arc<Store>, Box<dyn std::error::Error>> {
    Ok(Arc::new(Store::in_memory(Box::new(Utc::now), || {
        Ok(SigningKey::from_seed([3; 32]))
    })?))
}

/// A Mailbox set up on `store` with a password.
fn set_up(store: &Store) -> TestResult {
    Mail::new(store).set_up("imap.example.org", 993, "ann", Some(SECRET))?;
    Ok(())
}

/// A plain Mail with the Message-ID `id` and the subject `subject`.
fn eml(id: &str, subject: &str) -> Vec<u8> {
    format!(
        "Message-ID: <{id}@example.org>\r\nFrom: Ben <ben@example.org>\r\n\
         Subject: {subject}\r\nDate: Mon, 2 Mar 2026 09:00:00 +0000\r\n\
         Content-Type: text/plain; charset=utf-8\r\n\r\nSee you at nine.\r\n"
    )
    .into_bytes()
}

/// The Mails in the fake inbox: each UID with its raw bytes.
type Inbox = Arc<Mutex<Vec<(u32, Vec<u8>)>>>;

/// The mailbox behind the fake server, shared by every server made of
/// it and the test: its inbox, how often it was opened, what opening it
/// fails with, and whether fetching a Mail waits.
#[derive(Clone, Default)]
struct Mailbox {
    inbox: Inbox,
    folders: Arc<Mutex<Vec<MailFolder>>>,
    opened: Arc<AtomicUsize>,
    refuse: Arc<Mutex<Option<MailProblem>>>,
    hold: Arc<AtomicBool>,
}

impl Mailbox {
    fn with(mails: &[(&str, &str)]) -> Mailbox {
        let mailbox = Mailbox::default();
        {
            let mut inbox = mailbox.inbox.lock().unwrap();
            for (uid, (id, subject)) in mails.iter().enumerate() {
                inbox.push((uid as u32 + 1, eml(id, subject)));
            }
        }
        mailbox.folders.lock().unwrap().push(MailFolder {
            name: "INBOX".into(),
            delimiter: Some("/".into()),
        });
        mailbox
    }

    /// Makes a fake server over this mailbox, as the app makes IMAP.
    fn maker(&self) -> MailServerMaker {
        let mailbox = self.clone();
        Arc::new(move || Ok::<Box<dyn MailServer>, String>(Box::new(Fake(mailbox.clone()))))
    }

    fn left(&self) -> usize {
        self.inbox.lock().unwrap().len()
    }
}

struct Fake(Mailbox);

impl MailServer for Fake {
    fn open(&mut self, setup: &MailboxSetup) -> ServerResult<()> {
        assert_eq!(setup.password.as_deref(), Some(SECRET));
        self.0.opened.fetch_add(1, Ordering::SeqCst);
        match *self.0.refuse.lock().unwrap() {
            Some(problem) => Err(MailServerError::refused(problem, "refused", SAID)),
            None => Ok(()),
        }
    }

    fn folders(&mut self) -> ServerResult<Vec<MailFolder>> {
        Ok(self.0.folders.lock().unwrap().clone())
    }

    fn create_folder(&mut self, name: &str) -> ServerResult<()> {
        self.0.folders.lock().unwrap().push(MailFolder {
            name: name.into(),
            delimiter: Some("/".into()),
        });
        Ok(())
    }

    fn inbox(&mut self) -> ServerResult<Vec<MailOnServer>> {
        Ok(self
            .0
            .inbox
            .lock()
            .unwrap()
            .iter()
            .map(|(uid, raw)| MailOnServer {
                uid: *uid,
                size: raw.len() as u64,
            })
            .collect())
    }

    fn fetch(&mut self, uid: u32) -> ServerResult<Vec<u8>> {
        // Held by the test, outside any transaction of the store.
        while self.0.hold.load(Ordering::SeqCst) {
            std::thread::sleep(Duration::from_millis(5));
        }
        self.0
            .inbox
            .lock()
            .unwrap()
            .iter()
            .find(|(u, _)| *u == uid)
            .map(|(_, raw)| raw.clone())
            .ok_or_else(|| MailServerError::new(MailProblem::Server, "none"))
    }

    fn move_to(&mut self, uid: u32, _folder: &str) -> ServerResult<()> {
        self.0.inbox.lock().unwrap().retain(|(u, _)| *u != uid);
        Ok(())
    }

    fn delete(&mut self, uid: u32) -> ServerResult<()> {
        self.0.inbox.lock().unwrap().retain(|(u, _)| *u != uid);
        Ok(())
    }

    fn close(&mut self) {}
}

fn window(app: App) -> Harness<'static, App> {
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
    harness.step();
    harness
}

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label(label).next().is_some()
}

/// Steps the window, a spinner turning, until `done` holds.
fn step_until(
    harness: &mut Harness<'_, App>,
    done: impl Fn(&Harness<'_, App>) -> bool,
) -> TestResult {
    for _ in 0..1000 {
        if done(harness) {
            return Ok(());
        }
        harness.step();
        std::thread::sleep(Duration::from_millis(10));
    }
    Err("the window never got there".into())
}

/// Waits until `done` holds, for at most ten seconds.
fn eventually(done: impl Fn() -> bool) -> bool {
    let until = Instant::now() + Duration::from_secs(10);
    while !done() {
        if Instant::now() > until {
            return false;
        }
        std::thread::sleep(Duration::from_millis(5));
    }
    true
}

/// Clicks the button `label`.
fn press(harness: &mut Harness<'_, App>, label: &str) -> TestResult {
    harness
        .query_all_by_role_and_label(Role::Button, label)
        .last()
        .ok_or(format!("no button {label:?}"))?
        .click_accesskit();
    harness.run_steps(3);
    Ok(())
}

/// Clicks the field named `name` of `role`, empties it and types `text`.
fn type_into(harness: &mut Harness<'_, App>, (role, name): (Role, &str), text: &str) -> TestResult {
    harness
        .query_all_by_role_and_label(role, name)
        .last()
        .ok_or(format!("no field {name:?}"))?
        .click();
    harness.run_steps(2);
    harness.key_press_modifiers(egui::Modifiers::COMMAND, egui::Key::A);
    harness.get_by(|n| n.is_focused()).type_text(text);
    harness.run_steps(2);
    Ok(())
}

/// Whether any node's label or value holds `text`.
fn anywhere(harness: &Harness<'_, App>, text: &str) -> bool {
    harness
        .query_all_by(|n| {
            n.label().is_some_and(|l| l.contains(text))
                || n.value().is_some_and(|v| v.contains(text))
        })
        .next()
        .is_some()
}

#[test]
fn file_import_has_mail_which_opens_the_mailbox_page() -> TestResult {
    let t = L10n::new("en");
    let mut harness = window(App::new(mem()?, "en"));
    harness.get_by_label("File").click();
    harness.step();
    // The menu shows its entries from its second frame (egui 0.37).
    harness.step();
    harness.get_by_label("Import…").click();
    harness.run();
    assert!(shows(&harness, t.import_mail_detail()));
    press(&mut harness, t.import_mail())?;
    harness.run();
    assert_eq!(harness.state().page(), Some(Page::Mailbox));
    // In place of the Import dialog, on the port of IMAP over TLS.
    assert!(!shows(&harness, t.import_mail_detail()));
    assert!(shows(&harness, t.mailbox_intro()));
    assert_eq!(harness.state().mailbox_form().port, "993");
    assert!(!harness.state().mailbox_form().set_up());
    Ok(())
}

#[test]
fn save_keeps_the_setup_and_the_password_never_shows() -> TestResult {
    let t = L10n::new("en");
    let store = mem()?;
    let mut app = App::new(store.clone(), "en");
    app.open_mailbox();
    let mut harness = window(app);
    harness.run();
    type_into(
        &mut harness,
        (Role::TextInput, t.mailbox_host()),
        "imap.example.org",
    )?;
    type_into(&mut harness, (Role::TextInput, t.mailbox_username()), "ann")?;
    type_into(
        &mut harness,
        (Role::PasswordInput, t.mailbox_password()),
        SECRET,
    )?;
    // Typed, it is covered.
    assert!(!anywhere(&harness, SECRET));
    press(&mut harness, t.save())?;
    harness.run();
    let setup = Mail::new(&store).setup()?.ok_or("not set up")?;
    assert_eq!(
        (setup.host.as_str(), setup.port, setup.username.as_str()),
        ("imap.example.org", 993, "ann")
    );
    assert_eq!(setup.password.as_deref(), Some(SECRET));
    // Saved, the field is empty and the page says only that one is kept.
    assert!(harness.state().mailbox_form().password.is_empty());
    assert!(shows(&harness, t.mailbox_password_kept()));
    assert!(shows(&harness, t.mailbox_saved()));
    assert!(!anywhere(&harness, SECRET));
    // Opened again, neither.
    harness.state_mut().close_page();
    harness.run();
    harness.state_mut().open_mailbox();
    harness.run();
    assert!(harness.state().mailbox_form().password.is_empty());
    assert!(shows(&harness, t.mailbox_password_kept()));
    assert!(!anywhere(&harness, SECRET));
    // Saved again with the field empty, the password stays.
    press(&mut harness, t.save())?;
    harness.run();
    let setup = Mail::new(&store).setup()?.ok_or("not set up")?;
    assert_eq!(setup.password.as_deref(), Some(SECRET));
    Ok(())
}

#[test]
fn pop3_moves_the_port_and_imap_may_delete_what_it_fetched() -> TestResult {
    let t = L10n::new("en");
    let store = mem()?;
    let mut app = App::new(store.clone(), "en");
    app.open_mailbox();
    let mut harness = window(app);
    harness.run();
    // IMAP first, moving, with its After fetching.
    assert!(shows(&harness, t.mailbox_after_fetch()));
    type_into(
        &mut harness,
        (Role::TextInput, t.mailbox_host()),
        "mail.example.org",
    )?;
    type_into(&mut harness, (Role::TextInput, t.mailbox_username()), "ann")?;
    harness.get_by_label(t.mailbox_after_delete()).click();
    harness.run();
    press(&mut harness, t.save())?;
    let setup = Mail::new(&store).setup()?.ok_or("not set up")?;
    assert_eq!(
        (setup.protocol, setup.after_fetch, setup.port),
        (MailProtocol::Imap, MailAfterFetch::Delete, 993)
    );
    // POP3: the port follows, and After fetching goes, as POP3 deletes.
    harness.get_by_label(t.mailbox_pop3()).click();
    harness.run();
    assert_eq!(harness.state().mailbox_form().port, "995");
    assert!(!shows(&harness, t.mailbox_after_fetch()));
    press(&mut harness, t.save())?;
    let setup = Mail::new(&store).setup()?.ok_or("not set up")?;
    assert_eq!((setup.protocol, setup.port), (MailProtocol::Pop3, 995));
    Ok(())
}

#[test]
fn the_eye_shows_the_password_typed_and_hides_it_again() -> TestResult {
    let t = L10n::new("en");
    let mut app = App::new(mem()?, "en");
    app.open_mailbox();
    let mut harness = window(app);
    harness.run();
    type_into(
        &mut harness,
        (Role::PasswordInput, t.mailbox_password()),
        SECRET,
    )?;
    harness.run();
    assert!(!anywhere(&harness, SECRET));
    press(&mut harness, t.secret_show())?;
    harness.run();
    assert!(anywhere(&harness, SECRET));
    press(&mut harness, t.secret_hide())?;
    harness.run();
    assert!(!anywhere(&harness, SECRET));
    Ok(())
}

#[test]
fn save_refused_says_so_and_keeps_nothing() -> TestResult {
    let t = L10n::new("en");
    let store = mem()?;
    let mut app = App::new(store.clone(), "en");
    app.open_mailbox();
    let mut harness = window(app);
    harness.run();
    type_into(&mut harness, (Role::TextInput, t.mailbox_port()), "99999")?;
    press(&mut harness, t.save())?;
    harness.run();
    assert!(shows(&harness, t.mailbox_refused()));
    assert!(Mail::new(&store).setup()?.is_none());
    Ok(())
}

#[test]
fn remove_asks_once_and_the_mailbox_goes() -> TestResult {
    let t = L10n::new("en");
    let store = mem()?;
    set_up(&store)?;
    let mut app = App::new(store.clone(), "en");
    app.open_mailbox();
    let mut harness = window(app);
    harness.run();
    assert!(harness.state().mailbox_form().set_up());
    press(&mut harness, t.mailbox_remove())?;
    harness.run();
    assert!(shows(&harness, t.mailbox_remove_ask()));
    // Nothing went yet.
    assert!(Mail::new(&store).setup()?.is_some());
    press(&mut harness, t.remove())?;
    harness.run();
    assert!(Mail::new(&store).setup()?.is_none());
    assert!(!shows(&harness, t.mailbox_remove_ask()));
    assert!(!harness.state().mailbox_form().set_up());
    assert!(
        harness
            .query_all_by_role_and_label(Role::Button, t.mailbox_remove())
            .next()
            .is_none()
    );
    Ok(())
}

#[test]
fn fetch_now_takes_the_mails_and_says_how_it_went() -> TestResult {
    let t = L10n::new("en");
    let store = mem()?;
    set_up(&store)?;
    let mailbox = Mailbox::with(&[("one", "Dentist on Friday"), ("two", "Train tickets")]);
    let mut app = App::new(store.clone(), "en");
    app.set_mail_server(mailbox.maker());
    app.open_mailbox();
    let mut harness = window(app);
    harness.run();
    press(&mut harness, t.mailbox_fetch_now())?;
    step_until(&mut harness, |h| {
        !h.state().fetching_mail() && shows(h, &t.mail_fetched_taken(2))
    })?;
    harness.run_steps(2);
    assert_eq!(mailbox.opened.load(Ordering::SeqCst), 1);
    assert_eq!(mailbox.left(), 0);
    let texts: Vec<String> = Notes::new(&store)
        .all()?
        .into_iter()
        .map(|n| n.text)
        .collect();
    for subject in ["Dentist on Friday", "Train tickets"] {
        assert!(texts.iter().any(|t| t.starts_with(subject)), "{texts:?}");
    }
    let when = t.mailbox_last("");
    assert!(
        harness
            .query_all_by_label_contains(when.trim())
            .next()
            .is_some()
    );
    // Again: nothing new.
    press(&mut harness, t.mailbox_fetch_now())?;
    step_until(&mut harness, |h| {
        !h.state().fetching_mail() && shows(h, t.mail_fetched_none())
    })?;
    Ok(())
}

#[test]
fn each_problem_of_the_server_is_a_sentence() -> TestResult {
    let t = L10n::new("en");
    let store = mem()?;
    set_up(&store)?;
    let mailbox = Mailbox::with(&[("one", "Dentist on Friday")]);
    let mut app = App::new(store.clone(), "en");
    app.set_mail_server(mailbox.maker());
    app.open_mailbox();
    let mut harness = window(app);
    harness.run();
    for problem in [
        MailProblem::Unreachable,
        MailProblem::Certificate,
        MailProblem::Login,
        MailProblem::Server,
    ] {
        *mailbox.refuse.lock().unwrap() = Some(problem);
        press(&mut harness, t.mailbox_fetch_now())?;
        let said = mailbox_view::problem_sentence(&t, problem);
        step_until(&mut harness, |h| {
            !h.state().fetching_mail() && shows(h, said)
        })?;
        // The server's own answer stands under a refusal only (obf-1399).
        let refusal = matches!(problem, MailProblem::Login | MailProblem::Server);
        assert_eq!(shows(&harness, &t.mail_server_said(SAID)), refusal);
    }
    // The Mail stays for the next fetch.
    assert_eq!(mailbox.left(), 1);
    Ok(())
}

#[test]
fn fetch_now_without_a_password_says_to_set_one_up() -> TestResult {
    let t = L10n::new("en");
    let store = mem()?;
    Mail::new(&store).set_up("imap.example.org", 993, "ann", None)?;
    let mailbox = Mailbox::with(&[("one", "Dentist on Friday")]);
    let mut app = App::new(store.clone(), "en");
    app.set_mail_server(mailbox.maker());
    app.open_mailbox();
    let mut harness = window(app);
    harness.run();
    press(&mut harness, t.mailbox_fetch_now())?;
    harness.run();
    assert!(shows(&harness, t.mail_problem_not_set_up()));
    assert_eq!(mailbox.opened.load(Ordering::SeqCst), 0);
    Ok(())
}

#[test]
fn the_page_running_lists_a_fetch_and_abort_stops_it() -> TestResult {
    let t = L10n::new("en");
    let store = mem()?;
    set_up(&store)?;
    let mailbox = Mailbox::with(&[("one", "Dentist on Friday"), ("two", "Train tickets")]);
    mailbox.hold.store(true, Ordering::SeqCst);
    let mut app = App::new(store.clone(), "en");
    app.set_mail_server(mailbox.maker());
    app.open_mailbox();
    let mut harness = window(app);
    harness.run();
    press(&mut harness, t.mailbox_fetch_now())?;
    // Held at its first Mail: Fetch now is greyed meanwhile.
    step_until(&mut harness, |h| h.state().fetching_mail())?;
    harness.run_steps(2);
    let fetching = harness
        .query_all_by_role_and_label(Role::Button, t.mailbox_fetching())
        .last()
        .ok_or("no Fetching…")?;
    assert!(fetching.accesskit_node().is_disabled());
    harness.state_mut().open(Page::Running);
    // "0 of 2 Mails" is on the Mailbox page too: wait for Running's own
    // sentence of what Abort does.
    step_until(&mut harness, |h| shows(h, t.jobs_mail_abort()))?;
    assert!(shows(&harness, &t.jobs_mail_fetched(0, 2)));
    assert!(shows(&harness, t.jobs_mail()));
    press(&mut harness, t.running_abort())?;
    step_until(&mut harness, |h| shows(h, t.running_stopping()))?;
    mailbox.hold.store(false, Ordering::SeqCst);
    // It stops before the second Mail, the first one kept.
    step_until(&mut harness, |h| {
        !h.state().fetching_mail() && shows(h, &t.jobs_mail_stopped(1, 2))
    })?;
    assert_eq!(mailbox.opened.load(Ordering::SeqCst), 1);
    assert_eq!(mailbox.left(), 1);
    let mails: Vec<String> = Notes::new(&store)
        .all()?
        .into_iter()
        .map(|n| n.text)
        .filter(|t| t.starts_with("Dentist on Friday") || t.starts_with("Train tickets"))
        .collect();
    assert_eq!(mails.len(), 1, "{mails:?}");
    Ok(())
}

#[test]
fn the_area_mails_menu_opens_the_mailbox_page() -> TestResult {
    let t = L10n::new("en");
    let store = mem()?;
    set_up(&store)?;
    // The first Mail made the Area "Mail".
    let mailbox = Mailbox::with(&[("one", "Dentist on Friday")]);
    let mut server = Fake(mailbox.clone());
    let fetched = fetch_mail(&store, &mut server, &MailFetch::default())?;
    let area = fetched.area_id.ok_or("no Area")?;
    let household = oldbrainfix_core::Places::new(&store).add_area("Household")?;
    // Another Area's More… has no Mailbox….
    let mut app = App::new(store.clone(), "en");
    app.select(Selection::Place(household.id.clone()));
    let mut harness = window(app);
    harness.run();
    open_more(&mut harness)?;
    assert!(!shows(&harness, t.mailbox_menu()));
    // Closed again by its ⋮.
    harness.get_by_label("More for this Area").click();
    harness.run();
    // The Area "Mail"'s has.
    harness.state_mut().select(Selection::Place(area.clone()));
    harness.run();
    open_more(&mut harness)?;
    harness
        .query_all_by_label(t.mailbox_menu())
        .last()
        .ok_or("no Mailbox…")?
        .click_accesskit();
    harness.run();
    assert_eq!(harness.state().page(), Some(Page::Mailbox));
    assert_eq!(harness.state().mailbox_form().host, "imap.example.org");
    assert!(harness.state().mailbox_form().kept);
    Ok(())
}

/// Opens the band's ⋮ of the Area shown, then its More….
fn open_more(harness: &mut Harness<'_, App>) -> TestResult {
    harness.get_by_label("More for this Area").click();
    harness.run();
    harness
        .query_all_by_label_contains("More…")
        .last()
        .ok_or("no More…")?
        .click();
    harness.run();
    Ok(())
}

#[test]
fn a_fetch_does_nothing_while_no_mailbox_with_a_password_is_set_up() -> TestResult {
    let store = mem()?;
    let made = Arc::new(AtomicUsize::new(0));
    let counted = made.clone();
    let maker: MailServerMaker = Arc::new(move || {
        counted.fetch_add(1, Ordering::SeqCst);
        Err::<Box<dyn MailServer>, String>("no server in this test".to_string())
    });
    let fetching = MailFetching::with_server(maker);
    assert!(fetching.fetch(&store, None).is_none());
    // Without its password, neither.
    Mail::new(&store).set_up("imap.example.org", 993, "ann", None)?;
    assert!(fetching.fetch(&store, None).is_none());
    // Nor does the rhythm, however often it is due.
    let stop = AtomicBool::new(false);
    std::thread::scope(|s| {
        s.spawn(|| mail_fetch::run(&store, &stop, &fetching, Duration::ZERO, |_| {}));
        std::thread::sleep(Duration::from_millis(600));
        stop.store(true, Ordering::SeqCst);
    });
    assert_eq!(made.load(Ordering::SeqCst), 0);
    assert_eq!(fetching.ended(), 0);
    assert!(fetching.last().is_none());
    assert!(!fetching.running());
    Ok(())
}

#[test]
fn the_rhythm_fetches_at_once_then_when_due_never_two_at_once() -> TestResult {
    let now = Instant::now();
    assert!(mail_fetch::due(None, now, mail_fetch::EVERY));
    assert!(!mail_fetch::due(Some(now), now, mail_fetch::EVERY));
    assert!(mail_fetch::due(
        Some(now),
        now + mail_fetch::EVERY,
        mail_fetch::EVERY
    ));
    assert_eq!(mail_fetch::EVERY, Duration::from_secs(15 * 60));

    let store = mem()?;
    set_up(&store)?;
    let mailbox = Mailbox::with(&[("one", "Dentist on Friday")]);
    let fetching = MailFetching::with_server(mailbox.maker());
    let stop = AtomicBool::new(false);
    let runs = AtomicUsize::new(0);
    // Asserted once the rhythm's thread stopped, so a failure never
    // leaves it running.
    let (started, second_ran, ran) = std::thread::scope(|s| {
        // Held at its Mail: a second fetch beside it does not run.
        mailbox.hold.store(true, Ordering::SeqCst);
        s.spawn(|| {
            mail_fetch::run(&store, &stop, &fetching, Duration::from_secs(3600), |_| {
                runs.fetch_add(1, Ordering::SeqCst);
            });
        });
        let started = eventually(|| fetching.running());
        let second_ran = started && fetching.fetch(&store, None).is_some();
        mailbox.hold.store(false, Ordering::SeqCst);
        let ran = eventually(|| runs.load(Ordering::SeqCst) == 1);
        // Not due again within the hour.
        std::thread::sleep(Duration::from_millis(600));
        stop.store(true, Ordering::SeqCst);
        (started, second_ran, ran)
    });
    assert!(started && ran);
    assert!(!second_ran);
    assert_eq!(runs.load(Ordering::SeqCst), 1);
    assert_eq!(mailbox.opened.load(Ordering::SeqCst), 1);
    assert_eq!(mailbox.left(), 0);
    let texts: Vec<String> = Notes::new(&store)
        .all()?
        .into_iter()
        .map(|n| n.text)
        .collect();
    assert!(
        texts.iter().any(|t| t.starts_with("Dentist on Friday")),
        "{texts:?}"
    );
    let last = fetching.last().ok_or("no last fetch")?;
    assert_eq!(last.fetched.map(|s| s.taken), Ok(1));
    Ok(())
}
