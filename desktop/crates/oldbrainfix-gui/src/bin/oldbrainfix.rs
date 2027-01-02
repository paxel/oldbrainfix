//! The desktop launcher: opens the store, starts the alarm layer, the
//! tray, the capture hotkey and the login start, and opens the native
//! window, which hands every frame to `oldbrainfix_gui::App`. Closing the
//! window leaves the app running in the tray, where Open brings the
//! window back; without a tray, closing it quits. On Linux the window
//! closes and the tray runs on its own thread; on Windows and macOS the
//! tray is heard only through the window's event loop, so the window
//! hides instead and its loop runs for as long as the app. `--tray` (the
//! login start) starts without the window. A second start hands its wish to the
//! running app and ends. A database a newer version saved opens nothing:
//! a window of its own says so, whatever the start, and the command line
//! prints it.
//!
//! The hotkey, the tray's Capture and `oldbrainfix capture` open the
//! capture popup: over the window while it is open, else on its own. Its
//! "To full editor" opens the window, which shows the Note in its Note
//! editor.
//! `oldbrainfix capture TEXT` keeps TEXT without any window, through the
//! running app when there is one, and `oldbrainfix import FILE` imports
//! the sync bundle FILE the same way. `oldbrainfix open FILE` shows the
//! Sent Item FILE in the window, the running app's or a new one. On
//! Windows it is built without a console window.
//!
//! Transcripts and Photo Texts are made on threads of their own for as
//! long as the app runs, the Transcripts once the speech model in the
//! data directory's `whisper` folder is checked. So are the alerts, and
//! the host paired Devices sync with on their own and the shared folder's
//! sync; after such a sync the alerts plan again and the window reads the
//! log again.
#![cfg_attr(windows, windows_subsystem = "windows")]

use std::cell::{Cell, RefCell};
use std::io::Read;
use std::path::Path;
use std::rc::Rc;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::mpsc::{Receiver, Sender};
use std::sync::{Arc, Mutex};

use oldbrainfix_core::legacy_transfer::LegacyDirs;
use oldbrainfix_core::{
    APP_ID, APP_NAME, DeviceSettings, Error, Notes, SigningKey, Store, ThemeChoice,
};
use oldbrainfix_gui::alerts::{self, Alerts, Event, OccurrenceWanted};
use oldbrainfix_gui::app::BIGGER_ZOOM;
use oldbrainfix_gui::auto_sync::{self, Syncing};
use oldbrainfix_gui::autostart::{Autostart, TRAY_ARG};
use oldbrainfix_gui::backups;
use oldbrainfix_gui::cli::{self, Launch};
use oldbrainfix_gui::click_trace::ClickTrace;
use oldbrainfix_gui::enrich::{
    Enricher, Kind, OcrEngine, PromptsNow, WhisperEngine, transcript_prompts,
};
use oldbrainfix_gui::folder_sync;
use oldbrainfix_gui::hotkey::{self, Hotkey};
use oldbrainfix_gui::instance::Way;
use oldbrainfix_gui::l10n::{L10n, locale_for_system};
use oldbrainfix_gui::login;
use oldbrainfix_gui::mail_fetch::{self, MailFetching};
use oldbrainfix_gui::media::{
    MicRecorder, SpeakerPlayer, SystemClipboard, system_clipboard_html, system_clipboard_text,
};
use oldbrainfix_gui::notify::DesktopNotifier;
use oldbrainfix_gui::older_app::OlderAppView;
use oldbrainfix_gui::popup::{self, CapturePopup, Outcome};
use oldbrainfix_gui::ring::SpeakerRinger;
use oldbrainfix_gui::speech::SpeechModel;
use oldbrainfix_gui::store_needs_update::StoreNeedsUpdateView;
use oldbrainfix_gui::sync_view::{device_name, import_bundle_text};
use oldbrainfix_gui::system_theme::SystemTheme;
use oldbrainfix_gui::text_menu;
use oldbrainfix_gui::theme;
use oldbrainfix_gui::tray::{self, Closing, Command, OnClose, Tray};
use oldbrainfix_gui::window_sizes::{self, WindowPlace};
use oldbrainfix_gui::{App, hang_watch, instance, local_wall};

/// The window's context while it is open, to wake it from other threads.
type Window = Arc<Mutex<Option<egui::Context>>>;

/// Told after every Note kept outside the window: the window reads the
/// log again, the alerts plan its Nudge.
type Saved = Arc<dyn Fn() + Send + Sync>;

/// Makes a fresh capture popup.
type NewPopup = Rc<dyn Fn() -> CapturePopup>;

fn wake(window: &Window) {
    if let Ok(held) = window.lock()
        && let Some(ctx) = held.as_ref()
    {
        ctx.request_repaint();
    }
}

/// Wakes the window, from any thread.
fn waker(window: &Window) -> Box<dyn Fn() + Send> {
    let window = window.clone();
    Box::new(move || wake(&window))
}

/// The tray once it is up; shared by the windows.
type TrayHeld = Rc<RefCell<Option<Tray>>>;

fn waiting(commands: &Mutex<Receiver<Command>>) -> Vec<Command> {
    match commands.lock() {
        Ok(rx) => rx.try_iter().collect(),
        Err(_) => Vec::new(),
    }
}

/// The capture popup over the window.
fn popup_id() -> egui::ViewportId {
    egui::ViewportId::from_hash_of("capture popup")
}

struct Native {
    app: App,
    commands: Arc<Mutex<Receiver<Command>>>,
    quit: Arc<AtomicBool>,
    /// The tray: closing the window leaves the app there.
    tray: TrayHeld,
    /// Whether the window is to hide into the tray at once, as a login
    /// start on Windows and macOS runs.
    start_hidden: bool,
    new_popup: NewPopup,
    popup: Option<CapturePopup>,
    system_theme: SystemTheme,
    /// Where the window is kept (#278), and where and how large it was
    /// while it showed last, as it was kept until then.
    store: Arc<Store>,
    place: WindowPlace,
    /// Closing into the tray, held back while other windows of the app
    /// go first (obf-1251).
    closing: Closing,
}

impl Native {
    /// Notes where and how large the window is while it shows (#278).
    fn note_place(&mut self, ctx: &egui::Context) {
        let zoom = ctx.zoom_factor();
        self.place = ctx.input(|i| window_sizes::noticed(self.place, i.viewport(), zoom));
    }

    /// Keeps where and how large the window was, for the next start.
    fn keep_place(&self) {
        if let Err(e) = window_sizes::keep_window(&self.store, &self.place) {
            eprintln!("window size: {e}");
        }
    }
}

impl eframe::App for Native {
    /// Runs while the window is hidden too, which `ui` does not.
    fn logic(&mut self, ctx: &egui::Context, _frame: &mut eframe::Frame) {
        // Watched for hangs (obf-1218), as each part of a frame is.
        let _watched = hang_watch::frame("frame (logic)");
        App::install(ctx);
        text_menu::read_clipboard_by(ctx, system_clipboard_text);
        text_menu::read_clipboard_html_by(ctx, system_clipboard_html);
        self.system_theme.hand_to(ctx);
        hang_watch::step("lock: tray commands");
        for command in waiting(&self.commands) {
            match command {
                Command::Open => {
                    focus(ctx);
                    self.app.set_shown(true);
                }
                // The window stays where it is, so the keyboard goes back
                // to whatever had it once the popup closes.
                Command::Capture => match &mut self.popup {
                    Some(popup) => popup.refocus(),
                    None => self.popup = Some((self.new_popup)()),
                },
                Command::Quit => {
                    self.quit.store(true, Ordering::SeqCst);
                    ctx.send_viewport_cmd(egui::ViewportCommand::Close);
                    ctx.request_repaint();
                }
            }
        }
        let tray = self.tray.borrow().is_some();
        // Without a tray it stays, or nothing would bring it back.
        if std::mem::take(&mut self.start_hidden) && tray {
            ctx.send_viewport_cmd(egui::ViewportCommand::Visible(false));
            self.app.set_shown(false);
        }
        // A Note window or the capture popup open beside it.
        let others = ctx.input(|i| i.raw.viewports.len() > 1);
        if ctx.input(|i| i.viewport().close_requested()) {
            self.keep_place();
            let quitting = self.quit.load(Ordering::SeqCst);
            match tray::on_close(tray, tray::IN_EVENT_LOOP, quitting) {
                OnClose::Hide => {
                    ctx.send_viewport_cmd(egui::ViewportCommand::CancelClose);
                    ctx.send_viewport_cmd(egui::ViewportCommand::Visible(false));
                    self.app.set_shown(false);
                    // Kept as closing the window keeps it.
                    self.app.flush();
                }
                // The others go first, or the window may stay on the
                // screen unanswered (obf-1251).
                OnClose::Close => {
                    if !self.closing.close(others) {
                        ctx.send_viewport_cmd(egui::ViewportCommand::CancelClose);
                        ctx.request_repaint();
                    }
                }
                OnClose::Quit => self.quit.store(true, Ordering::SeqCst),
            }
        }
        if self.closing.frame(others) {
            ctx.send_viewport_cmd(egui::ViewportCommand::Close);
        }
        if self.closing.holding() {
            ctx.request_repaint();
        }
        if let Some(popup) = &mut self.popup
            && !self.closing.holding()
        {
            hang_watch::step("capture popup");
            let builder = popup.viewport();
            let outcome = ctx.show_viewport_immediate(popup_id(), builder, |ui, _| popup.show(ui));
            match outcome {
                Outcome::Open => {}
                Outcome::Closed => self.popup = None,
                // Hidden into the tray on Windows and macOS, the window
                // comes back for it.
                Outcome::Edit(id) => {
                    self.popup = None;
                    self.app.edit_note(&id);
                    focus(ctx);
                    self.app.set_shown(true);
                }
            }
        }
    }

    fn ui(&mut self, ui: &mut egui::Ui, _frame: &mut eframe::Frame) {
        let _watched = hang_watch::frame("frame (ui)");
        // Held back from closing, its Note windows are not drawn, so they
        // go first (obf-1251).
        if self.closing.holding() {
            return;
        }
        self.app.show(ui);
        // Drawn only while it shows, not while in the tray.
        self.note_place(ui.ctx());
        let ctx = ui.ctx();
        // File ▸ Quick note: the popup, as the hotkey opens it.
        if self.app.take_quick_note() {
            match &mut self.popup {
                Some(popup) => popup.refocus(),
                None => self.popup = Some((self.new_popup)()),
            }
            ctx.request_repaint();
        }
        // File ▸ Quit: the app ends, not into the tray.
        if self.app.take_quit() {
            self.quit.store(true, Ordering::SeqCst);
            ctx.send_viewport_cmd(egui::ViewportCommand::Close);
            ctx.request_repaint();
        }
    }

    fn on_exit(&mut self) {
        let _watched = hang_watch::frame("window closes");
        if let Some(popup) = &mut self.popup {
            popup.leave();
        }
        self.app.flush();
        self.keep_place();
    }
}

/// The capture popup on its own, while the window is closed.
struct PopupWindow {
    popup: CapturePopup,
    commands: Arc<Mutex<Receiver<Command>>>,
    /// What the app does once the popup is gone: open the window, quit.
    next: Rc<Cell<Option<Command>>>,
    /// The Note "To full editor" saved, for the window to open in its
    /// Note editor.
    edit: Rc<RefCell<Option<String>>>,
    /// The theme this Device chose, until it is shown.
    theme: Option<ThemeChoice>,
    /// The zoom this Device chose (#224), until it is set.
    zoom: Option<f32>,
    /// Whether its actions show as pictograms (obf-1422).
    pictograms: bool,
    system_theme: SystemTheme,
}

impl eframe::App for PopupWindow {
    fn ui(&mut self, ui: &mut egui::Ui, _frame: &mut eframe::Frame) {
        let _watched = hang_watch::frame("frame (capture popup)");
        App::install(ui.ctx());
        text_menu::read_clipboard_by(ui.ctx(), system_clipboard_text);
        self.system_theme.hand_to(ui.ctx());
        if let Some(choice) = self.theme.take() {
            theme::prefer(ui.ctx(), choice);
        }
        if let Some(zoom) = self.zoom.take() {
            ui.ctx().set_zoom_factor(zoom);
            oldbrainfix_gui::pictograms::set(ui.ctx(), self.pictograms);
        }
        let mut outcome = Outcome::Open;
        hang_watch::step("lock: tray commands");
        for command in waiting(&self.commands) {
            match command {
                Command::Capture => self.popup.refocus(),
                Command::Open | Command::Quit => {
                    outcome = self.popup.leave();
                    self.next.set(Some(command));
                }
            }
        }
        if outcome == Outcome::Open {
            outcome = self.popup.show(ui);
        }
        if let Outcome::Edit(id) = &outcome {
            *self.edit.borrow_mut() = Some(id.clone());
            self.next.set(Some(Command::Open));
            outcome = Outcome::Closed;
        }
        if outcome == Outcome::Closed {
            ui.ctx().send_viewport_cmd(egui::ViewportCommand::Close);
        }
    }

    fn on_exit(&mut self) {
        let _watched = hang_watch::frame("capture popup closes");
        self.popup.leave();
    }
}

fn focus(ctx: &egui::Context) {
    // Hidden into the tray on Windows and macOS.
    ctx.send_viewport_cmd(egui::ViewportCommand::Visible(true));
    ctx.send_viewport_cmd(egui::ViewportCommand::Minimized(false));
    ctx.send_viewport_cmd(egui::ViewportCommand::Focus);
    come_forward();
}

/// Brings the app before the others on macOS (obf-1039). As winit 0.30
/// reads, shown again the window is ordered front as the app's key
/// window, and egui's Focus asks winit to activate the app only for a
/// window not key, so the window may stay behind the app in front, as
/// reported after a click on a notification. Activated here in any case.
/// Called on the main thread, as the window's frames run.
#[cfg(target_os = "macos")]
fn come_forward() {
    if let Some(main) = objc2::MainThreadMarker::new() {
        #[expect(
            deprecated,
            reason = "activateIgnoringOtherApps is the call that brings the app forward on every supported macOS"
        )]
        objc2_app_kit::NSApplication::sharedApplication(main).activateIgnoringOtherApps(true);
    }
}

/// Elsewhere Focus brings the window forward.
#[cfg(not(target_os = "macos"))]
fn come_forward() {}

/// Everything the windows share while the app runs.
struct Shell {
    store: Arc<Store>,
    /// The Agenda's own connection, which reads it beside the window
    /// (#207).
    agenda_store: Arc<Store>,
    /// Where the database lies: each Import opens a connection of its
    /// own to it, to write beside the window (obf-1061).
    dir: std::path::PathBuf,
    locale: &'static str,
    changes: Arc<AtomicU64>,
    events: Sender<Event>,
    commands: Arc<Mutex<Receiver<Command>>>,
    window: Window,
    autostart: Option<Autostart>,
    hotkey: Rc<RefCell<Hotkey>>,
    new_popup: NewPopup,
    transcriber: Enricher,
    reader: Enricher,
    /// The Attachment Texts' (#267).
    files_reader: Enricher,
    speech: SpeechModel,
    folder_wanted: Arc<AtomicBool>,
    /// Whether a sync of this Device runs, for the activity icon in the
    /// menu bar (#225, obf-1326).
    syncing: Syncing,
    /// Mail fetched from the Mailbox (obf-1323), by the rhythm's thread
    /// and the window's "Fetch now", never two at once.
    mail: MailFetching,
    /// Raised by a click on the Nudge, for the window to show Unsorted.
    unsorted_wanted: Arc<AtomicBool>,
    /// Raised by a click on the Changes Nudge, for the window to save the
    /// bundles.
    changes_wanted: Arc<AtomicBool>,
    /// Given the Occurrence by a click on its notification, the Agenda by
    /// one on the Catch-up Notification, for the window to show them.
    occurrence_wanted: OccurrenceWanted,
    /// Every click on a notification, for Send feedback (obf-1039).
    click_trace: ClickTrace,
    /// The speakers the alarm layer rings through, for the Routine
    /// editor's Listen too (obf-1256).
    ringer: SpeakerRinger,
    /// Files for the window to open.
    handed: Arc<Mutex<Vec<std::path::PathBuf>>>,
    tray: TrayHeld,
    /// The tray's texts and where it sends, until it goes up in the first
    /// event loop (Windows, macOS).
    tray_wanted: RefCell<Option<(tray::Labels, Sender<Command>)>>,
    /// The Note the popup's "To full editor" saved while the window was
    /// closed, for the window to open in its Note editor.
    edit: Rc<RefCell<Option<String>>>,
    system_theme: SystemTheme,
}

impl Shell {
    /// Runs `app` in a native window with `viewport` until it closes.
    /// Runs `app` in a window opened as `viewport` says; one `placed`
    /// where it was left (#278) is centred instead where it no longer
    /// lies on a monitor enough to grab it.
    fn run(
        &self,
        viewport: egui::ViewportBuilder,
        placed: Option<egui::Rect>,
        app: Box<dyn eframe::App + '_>,
    ) -> Result<(), String> {
        let options = eframe::NativeOptions {
            viewport,
            // The app's own fonts only, as before eframe 0.37.
            system_font_fallback: false,
            ..Default::default()
        };
        let window = self.window.clone();
        let ran = eframe::run_native(
            APP_NAME,
            options,
            Box::new(move |cc| {
                if let Ok(mut held) = window.lock() {
                    *held = Some(cc.egui_ctx.clone());
                }
                // Made, still hidden, it knows the monitors: where it
                // was left lies on none of them enough to grab it, as
                // when the monitor it was on is gone, it is centred on
                // the main one (#278). Where the system tells no
                // monitors it stays.
                if let (Some(placed), Some(window)) = (placed, cc.winit_window()) {
                    let monitors: Vec<egui::Rect> = window
                        .available_monitors()
                        .map(|m| {
                            let scale = m.scale_factor() as f32;
                            let (at, size) = (m.position(), m.size());
                            egui::Rect::from_min_size(
                                egui::pos2(at.x as f32, at.y as f32) / scale,
                                egui::vec2(size.width as f32, size.height as f32) / scale,
                            )
                        })
                        .collect();
                    let main = window
                        .primary_monitor()
                        .or_else(|| window.available_monitors().next());
                    if let Some(main) = main
                        && !window_sizes::on_a_monitor(placed, &monitors)
                    {
                        // In the monitor's pixels, as the window moves.
                        let (at, size, outer) = (main.position(), main.size(), window.outer_size());
                        let screen = egui::Rect::from_min_size(
                            egui::pos2(at.x as f32, at.y as f32),
                            egui::vec2(size.width as f32, size.height as f32),
                        );
                        let outer = egui::vec2(outer.width as f32, outer.height as f32);
                        let centred = window_sizes::centred(outer, screen);
                        let mut to = at;
                        to.x = centred.x.round() as i32;
                        to.y = centred.y.round() as i32;
                        window.set_outer_position(to);
                    }
                }
                // On the main thread with its event loop running, where
                // Windows and macOS put a tray up.
                if let Some((labels, commands)) = self.tray_wanted.borrow_mut().take() {
                    *self.tray.borrow_mut() = tray::spawn(labels, commands, waker(&window));
                }
                Ok(app)
            }),
        );
        if let Ok(mut held) = self.window.lock() {
            *held = None;
        }
        ran.map_err(|e| e.to_string())
    }

    /// Opens the window, at once hidden into the tray when `hidden`, and
    /// runs it until it closes; whether the app is to quit.
    fn window(&self, hidden: bool) -> Result<bool, String> {
        // The Agenda read on its thread from the start (obf-1090): the
        // window shows at once.
        let agenda = self.agenda_store.clone();
        let mut app = App::opening(self.store.clone(), self.locale, move || agenda.clone());
        // Each Import on a connection of its own (obf-1061), and each Area
        // being deleted (obf-1093).
        let (dir, shared) = (self.dir.clone(), self.store.clone());
        app.set_import_store(move || own_store(&dir, &shared));
        // What is typed and not saved, copied beside the database, and
        // what a crash left there offered (obf-1178).
        app.set_crash_copies(&self.dir);
        // The Legacy copies held for others and the spaces opened from
        // them, beside the database (obf-1202).
        app.set_legacy_dir(&self.dir);
        app.watch_changes(self.changes.clone());
        app.set_wake(self.events.clone());
        let window = self.window.clone();
        app.set_redraw(Arc::new(move || wake(&window)));
        app.set_folder_wanted(self.folder_wanted.clone());
        app.set_syncing(self.syncing.clone());
        app.set_mail_fetching(self.mail.clone());
        app.set_unsorted_wanted(self.unsorted_wanted.clone());
        app.set_changes_wanted(self.changes_wanted.clone());
        app.set_occurrence_wanted(self.occurrence_wanted.clone());
        app.set_click_trace(self.click_trace.clone());
        app.set_ringer(Box::new(self.ringer.clone()));
        // The hangs the watchdog wrote, for Send feedback (obf-1218).
        app.set_hang_log(self.dir.join(hang_watch::FILE));
        app.set_handed_files(self.handed.clone());
        app.set_autostart(self.autostart.clone());
        // Nothing written here yet: a Backup may be restored first.
        app.offer_restore();
        // The tips explaining each screen (obf-1043), counted as shown
        // for what an earlier version had before the first start's view
        // or the help Notes run.
        if let Err(e) = app.set_spotlights(true) {
            eprintln!("tips: {e}");
        }
        // The help Notes this version owes (#180); after the first start
        // once it is answered.
        if let Err(e) = app.set_help(env!("CARGO_PKG_VERSION")) {
            eprintln!("help Notes: {e}");
        }
        if let Some(id) = self.edit.borrow_mut().take() {
            app.edit_note(&id);
        }
        let hotkey: Rc<RefCell<dyn hotkey::Control>> = self.hotkey.clone();
        app.set_hotkey(Some(hotkey));
        app.set_recorder(Box::new(MicRecorder::default()));
        app.set_player(Box::new(SpeakerPlayer::default()));
        app.set_clipboard(Box::new(SystemClipboard::default()));
        app.set_enrichers(
            Some(self.transcriber.clone()),
            Some(self.reader.clone()),
            Some(self.speech.clone()),
        );
        app.set_attachment_reader(Some(self.files_reader.clone()));
        let quit = Arc::new(AtomicBool::new(false));
        // Where and as large as it was left on this computer (#278),
        // read again at every opening.
        let kept = window_sizes::window(&self.store);
        let mut viewport = oldbrainfix_gui::with_window_icon(egui::ViewportBuilder::default())
            .with_title(app.t().app_title())
            // The app id a launcher entry's StartupWMClass names.
            .with_app_id(APP_ID)
            .with_inner_size(kept.size)
            .with_min_inner_size(window_sizes::MIN_WINDOW)
            .with_maximized(kept.maximized);
        if let Some(at) = kept.position {
            viewport = viewport.with_position(at);
        }
        let placed = kept
            .position
            .map(|at| egui::Rect::from_min_size(at, kept.size));
        let native = Native {
            app,
            commands: self.commands.clone(),
            quit: quit.clone(),
            tray: self.tray.clone(),
            start_hidden: hidden,
            new_popup: self.new_popup.clone(),
            popup: None,
            system_theme: self.system_theme.clone(),
            store: self.store.clone(),
            place: kept,
            closing: Closing::default(),
        };
        let ran = self.run(viewport, placed, Box::new(native));
        // A click from now on comes while it waits in the tray.
        self.click_trace.set_shown(false);
        ran?;
        // Where the tray lives in the window's event loop, its end is the
        // app's: nothing hears the tray or the hotkey after it.
        Ok(quit.load(Ordering::SeqCst) || self.tray.borrow().is_none() || tray::IN_EVENT_LOOP)
    }

    /// Opens the capture popup on its own and runs it until it closes;
    /// what was asked of the app meanwhile.
    fn popup(&self) -> Result<Option<Command>, String> {
        let popup = (self.new_popup)();
        let next = Rc::new(Cell::new(None));
        // "Bigger text and icons" (#224): its own window opens unzoomed,
        // so it is opened as large as the zoom set on its first frame
        // needs.
        let bigger = DeviceSettings::new(&self.store)
            .fat_fingers()
            .unwrap_or(false);
        let zoom = if bigger { BIGGER_ZOOM } else { 1.0 };
        let mut viewport = popup.viewport();
        viewport.inner_size = viewport.inner_size.map(|size| size * zoom);
        let window = PopupWindow {
            popup,
            commands: self.commands.clone(),
            next: next.clone(),
            edit: self.edit.clone(),
            // The system's when it cannot be read.
            theme: Some(DeviceSettings::new(&self.store).theme().unwrap_or_default()),
            zoom: Some(zoom),
            pictograms: DeviceSettings::new(&self.store)
                .pictograms()
                .unwrap_or(false),
            system_theme: self.system_theme.clone(),
        };
        self.run(viewport, None, Box::new(window))?;
        Ok(next.get())
    }
}

/// The window in place of the app's while this Device's database was
/// saved by a newer version.
struct Refusal(StoreNeedsUpdateView);

impl eframe::App for Refusal {
    fn ui(&mut self, ui: &mut egui::Ui, _frame: &mut eframe::Frame) {
        App::install(ui.ctx());
        self.0.show(ui);
    }
}

struct OlderApp(OlderAppView);

impl eframe::App for OlderApp {
    fn ui(&mut self, ui: &mut egui::Ui, _frame: &mut eframe::Frame) {
        App::install(ui.ctx());
        self.0.show(ui);
    }
}

/// An older app asked to make way for this start did not go: says so
/// on the command line and, for a start that would show the window, the
/// tray or the popup, in a window of its own, until it is closed; runs
/// nothing else, so reminders never come twice. The exit code.
fn older_stays(locale: &'static str, launch: &Launch) -> Result<i32, String> {
    let view = OlderAppView::new(locale);
    let t = view.t();
    eprintln!(
        "oldbrainfix: {} {}",
        t.older_app_stays(),
        t.older_app_stays_fix()
    );
    if !matches!(
        launch,
        Launch::Window | Launch::Tray | Launch::Popup | Launch::Open(_) | Launch::Files(_)
    ) {
        return Ok(cli::FAILED);
    }
    let viewport = oldbrainfix_gui::with_window_icon(egui::ViewportBuilder::default())
        .with_title(t.app_title())
        .with_app_id(APP_ID)
        .with_inner_size([640.0, 360.0]);
    let options = eframe::NativeOptions {
        viewport,
        // The app's own fonts only, as before eframe 0.37.
        system_font_fallback: false,
        ..Default::default()
    };
    eframe::run_native(
        APP_NAME,
        options,
        Box::new(move |_| Ok(Box::new(OlderApp(view)))),
    )
    .map_err(|e| e.to_string())?;
    Ok(cli::FAILED)
}

/// After an older app made way for a capture or an import, which end
/// on their own: the app runs on in the tray, as the older one did, so
/// reminders go on. `code` passes through.
fn run_on(way: Way, code: i32) -> i32 {
    if way != Way::Replaced {
        return code;
    }
    let started = std::env::current_exe().and_then(|exe| {
        std::process::Command::new(exe)
            .arg(TRAY_ARG)
            .stdin(std::process::Stdio::null())
            .stdout(std::process::Stdio::null())
            .stderr(std::process::Stdio::null())
            .spawn()
    });
    if let Err(e) = started {
        eprintln!("oldbrainfix: {e}");
    }
    code
}

/// Opens the store in `dir`.
fn open_store(dir: &Path) -> Result<Store, Error> {
    Store::open(
        &dir.join("oldbrainfix.db"),
        Box::new(chrono::Utc::now),
        SigningKey::generate,
    )
}

/// A store of its own on the database in `dir`, for a sync thread
/// (#225), the alarms (obf-1091), an Import (obf-1061) or deleting an
/// Area (obf-1093): its work never holds the window's connection. The
/// window's `shared` one when it does not open.
fn own_store(dir: &Path, shared: &Arc<Store>) -> Arc<Store> {
    match open_store(dir) {
        Ok(store) => Arc::new(store),
        Err(e) => {
            eprintln!("oldbrainfix: {e}");
            shared.clone()
        }
    }
}

/// What the command line says when the store does not open.
fn not_opened(t: &L10n, e: Error) -> String {
    match e {
        Error::StoreNeedsUpdate(_) => t.store_needs_update().to_string(),
        e => e.to_string(),
    }
}

/// This Device's database was saved by a newer version: says so on the
/// command line and in a window of its own, until it is closed, and
/// starts nothing else, no tray, hotkey, alerts or sync; the exit code.
fn refuse(locale: &'static str) -> Result<i32, String> {
    let view = StoreNeedsUpdateView::new(locale);
    eprintln!("oldbrainfix: {}", view.t().store_needs_update());
    let viewport = oldbrainfix_gui::with_window_icon(egui::ViewportBuilder::default())
        .with_title(view.t().app_title())
        .with_app_id(APP_ID)
        .with_inner_size([640.0, 360.0]);
    let options = eframe::NativeOptions {
        viewport,
        // The app's own fonts only, as before eframe 0.37.
        system_font_fallback: false,
        ..Default::default()
    };
    eframe::run_native(
        APP_NAME,
        options,
        Box::new(move |_| Ok(Box::new(Refusal(view)))),
    )
    .map_err(|e| e.to_string())?;
    Ok(cli::FAILED)
}

/// `oldbrainfix capture TEXT`: keeps `text` through the running app, or
/// on its own when none runs; the exit code.
fn capture_text(dir: &Path, socket: &Path, t: &L10n, text: &str) -> i32 {
    if cli::note_text(text).is_none() {
        eprintln!("oldbrainfix: {}", t.cli_nothing());
        return cli::USAGE;
    }
    let kept = instance::hand_over_text(socket, text).unwrap_or_else(|| {
        let store = open_store(dir).map_err(|e| not_opened(t, e))?;
        popup::capture(&store, text, Notes::default_nudge())
            .map(drop)
            .map_err(|e| e.to_string())
    });
    match kept {
        Ok(()) => cli::OK,
        Err(e) => {
            eprintln!("oldbrainfix: {}", t.cli_failed(&e));
            cli::FAILED
        }
    }
}

/// `oldbrainfix import FILE`: imports the bundle through the running
/// app, or on its own when none runs, and prints what came in; the exit
/// code.
fn import_file(dir: &Path, socket: &Path, t: &L10n, file: &str) -> i32 {
    // The running app has a working directory of its own.
    let path = std::path::absolute(file).unwrap_or_else(|_| file.into());
    let done = instance::hand_over_import(socket, &path).unwrap_or_else(|| {
        let store = open_store(dir).map_err(|e| not_opened(t, e))?;
        import_bundle_text(t, &store, &path)
    });
    match done {
        Ok(said) => {
            println!("{said}");
            cli::OK
        }
        Err(e) => {
            eprintln!("oldbrainfix: {e}");
            cli::FAILED
        }
    }
}

fn run() -> Result<i32, String> {
    let locale = locale_for_system(sys_locale::get_locale().as_deref());
    let t = L10n::new(locale);
    let args: Vec<String> = std::env::args().skip(1).collect();
    let Ok(launch) = cli::parse(&args) else {
        eprintln!("{}", t.cli_usage());
        return Ok(cli::USAGE);
    };
    if launch == Launch::Help {
        println!("{}", t.cli_usage());
        return Ok(cli::OK);
    }
    // Neither the running app nor the database is asked.
    if launch == Launch::Version {
        println!("{}", cli::version_line());
        return Ok(cli::OK);
    }
    let dir = oldbrainfix_gui::data_dir().ok_or("no data directory for this user")?;
    std::fs::create_dir_all(&dir).map_err(|e| format!("{}: {e}", dir.display()))?;
    let socket = dir.join("instance.sock");
    // Files for the window to open: from `open`, and later starts.
    let handed: Arc<Mutex<Vec<std::path::PathBuf>>> = Arc::default();
    // An older app running goes first (#290), before this start opens
    // the database; one of this version or newer takes the wish below.
    let way = instance::make_way(&socket, env!("CARGO_PKG_VERSION"), instance::QUIT_WAIT);
    if way == Way::Stays {
        return older_stays(locale, &launch);
    }
    let first = match launch {
        Launch::Text(text) => return Ok(run_on(way, capture_text(&dir, &socket, &t, &text))),
        Launch::Stdin => {
            let mut text = String::new();
            if let Err(e) = std::io::stdin().read_to_string(&mut text) {
                eprintln!("oldbrainfix: {}", t.cli_failed(&e.to_string()));
                return Ok(run_on(way, cli::FAILED));
            }
            return Ok(run_on(way, capture_text(&dir, &socket, &t, &text)));
        }
        Launch::Import(file) => return Ok(run_on(way, import_file(&dir, &socket, &t, &file))),
        Launch::Open(file) => {
            // The running app has a working directory of its own.
            let path = std::path::absolute(&file).unwrap_or_else(|_| file.into());
            if instance::hand_over_file(&socket, &path) {
                return Ok(cli::OK);
            }
            if let Ok(mut held) = handed.lock() {
                held.push(path);
            }
            Some(Command::Open)
        }
        Launch::Files(files) => {
            // Each in a viewer of the running app, an AXT file in its
            // dialog, one connection each (obf-1056, obf-1146); without
            // one, this start shows them.
            let paths: Vec<std::path::PathBuf> = files
                .iter()
                .map(|f| std::path::absolute(f).unwrap_or_else(|_| f.into()))
                .collect();
            if paths.iter().all(|p| instance::hand_over_file(&socket, p)) {
                return Ok(cli::OK);
            }
            if let Ok(mut held) = handed.lock() {
                held.extend(paths);
            }
            Some(Command::Open)
        }
        Launch::Window | Launch::Help | Launch::Version => Some(Command::Open),
        Launch::Popup => Some(Command::Capture),
        // A login start adds nothing to a running app.
        Launch::Tray => None,
    };
    // Already running: the window or the popup opens there.
    if instance::hand_over(&socket, first) {
        return Ok(cli::OK);
    }
    // A frame of the window's thread longer than 10 s is written down
    // beside the database (obf-1218).
    hang_watch::start(dir.join(hang_watch::FILE));
    // The menu entry and icon the window's app id names, kept current.
    #[cfg(target_os = "linux")]
    std::thread::spawn(oldbrainfix_gui::launcher::register);
    // Offered under "Open with" for Markdown and AXT files, kept current; a file
    // opened with it while it runs comes in over the named pipe (Q12).
    #[cfg(windows)]
    std::thread::spawn(oldbrainfix_gui::open_with::register);
    // A database of a newer version opens nothing: the window, the tray's
    // start and the capture popup's all show why instead.
    let store = match open_store(&dir) {
        Ok(store) => Arc::new(store),
        Err(Error::StoreNeedsUpdate(_)) => return refuse(locale),
        Err(e) => return Err(e.to_string()),
    };
    // The own Profile from the login's full name and account picture,
    // asking nothing; the window opens without it if that fails. On the
    // first start only once its view is answered (ADR 0017).
    if let Err(e) = login::apply_at_launch(&store) {
        eprintln!("oldbrainfix: {e}");
    }
    // Texts earlier versions kept beside files go into their Notes'
    // texts, before anything reads them (obf-1234).
    if let Err(e) = Notes::new(&store).move_extracted_texts(&local_wall) {
        eprintln!("oldbrainfix: {e}");
    }

    // On by default: set up unless switched off, so a moved program is
    // found again.
    let autostart = Autostart::for_this_user();
    if let Some(start) = &autostart {
        let on = DeviceSettings::new(&store).autostart_on().unwrap_or(true);
        if let Err(e) = start.set(on) {
            eprintln!("oldbrainfix: {} ({e})", t.autostart_failed());
        }
    }

    let window: Window = Arc::new(Mutex::new(None));
    let (command_tx, command_rx) = std::sync::mpsc::channel::<Command>();
    let commands = Arc::new(Mutex::new(command_rx));

    // The alarm layer, on its own thread for as long as the app runs, on
    // a connection of its own (obf-1091): its plan and Nudge never hold
    // the window's. A tap's Done or snooze is written there, so the
    // window forgets what it worked out before it reads again.
    let (events_tx, events_rx) = std::sync::mpsc::channel::<Event>();
    let changes = Arc::new(AtomicU64::new(0));
    let unsorted_wanted = Arc::new(AtomicBool::new(false));
    let changes_wanted = Arc::new(AtomicBool::new(false));
    let occurrence_wanted: OccurrenceWanted = Arc::new(Mutex::new(None));
    let click_trace = ClickTrace::default();
    let ringer = SpeakerRinger::new();
    {
        let (shown, tapped) = (store.clone(), changes.clone());
        let store = own_store(&dir, &store);
        let notifier = DesktopNotifier::new(events_tx.clone());
        let mut alerts = Alerts::new(Box::new(notifier), t, changes.clone());
        alerts.set_unsorted_wanted(unsorted_wanted.clone());
        alerts.set_changes_wanted(changes_wanted.clone());
        alerts.set_occurrence_wanted(occurrence_wanted.clone());
        alerts.set_trace(click_trace.clone());
        alerts.set_ringer(Box::new(ringer.clone()));
        let open = command_tx.clone();
        let wake_window = waker(&window);
        std::thread::spawn(move || {
            alerts::run(
                &store,
                &local_wall,
                &mut alerts,
                &events_rx,
                |open_window| {
                    if open_window {
                        let _ = open.send(Command::Open);
                    }
                    // The window reads a Done or a snooze at once.
                    shown.changed_elsewhere();
                    tapped.fetch_add(1, Ordering::SeqCst);
                    wake_window();
                },
            );
        });
    }
    // Legacy copies beside the database (ADR 0066), in no Backup: the
    // own one each Backup makes, those held for others; without the
    // directories, Backups and syncs go on without them.
    let legacy = match LegacyDirs::in_dir(&dir) {
        Ok(dirs) => {
            backups::keep_legacy_copies_in(dirs.own.clone());
            Some(dirs)
        }
        Err(e) => {
            eprintln!("oldbrainfix: legacy: {e}");
            None
        }
    };
    // While a sync of this Device runs, the activity icon in the menu
    // bar turns (#225, obf-1326).
    let syncing = {
        let window = window.clone();
        Syncing::new(move || wake(&window))
    };
    // Paired Devices sync on their own while the app runs, in the tray
    // too, on a connection of their own, so a merge never holds the
    // window's (#225): the alerts plan again after it (a Done elsewhere
    // closes the notification here), the window reads the log again.
    let auto_stop = Arc::new(AtomicBool::new(false));
    let auto_sync = {
        let (shown, changes, events) = (store.clone(), changes.clone(), events_tx.clone());
        let store = own_store(&dir, &store);
        let (stop, wake_window, syncing) = (auto_stop.clone(), waker(&window), syncing.clone());
        std::thread::spawn(move || {
            auto_sync::run(&store, &device_name(), &stop, &syncing, legacy, |session| {
                // Another person's Profile alone counts too: the window's
                // People were read on its own connection.
                if !session.applied.is_empty()
                    || session.profile.changed()
                    || session.people_changed
                {
                    shown.changed_elsewhere();
                    changes.fetch_add(1, Ordering::SeqCst);
                    let _ = events.send(Event::Wake);
                }
                wake_window();
            });
        })
    };
    // The shared folder syncs every half minute while the app runs, at
    // once when the Sync view asks; after a round the alerts plan again
    // and the window reads the log and the status again.
    let folder_wanted = Arc::new(AtomicBool::new(false));
    let folder_sync = {
        let (shown, changes, events) = (store.clone(), changes.clone(), events_tx.clone());
        let store = own_store(&dir, &store);
        let (stop, wanted, wake_window, syncing) = (
            auto_stop.clone(),
            folder_wanted.clone(),
            waker(&window),
            syncing.clone(),
        );
        std::thread::spawn(move || {
            folder_sync::run(&store, &stop, &wanted, &syncing, |result| {
                // Photos and recordings come on their own too, after
                // the entries naming them.
                if !result.applied.is_empty() || result.blobs_in > 0 || result.profile_changed {
                    shown.changed_elsewhere();
                    changes.fetch_add(1, Ordering::SeqCst);
                    let _ = events.send(Event::Wake);
                }
                wake_window();
            });
        })
    };
    // Mail from the Mailbox at the start and every quarter of an hour
    // while the app runs, in the tray too (obf-1323), on a connection of
    // its own; nothing while none is set up. Not waited for at the end: a
    // server that does not answer may hold it half a minute, and a Mail
    // whose Note is written moves on the next fetch.
    let mail = {
        let window = window.clone();
        MailFetching::new(move || wake(&window))
    };
    {
        let (shown, changes, events) = (store.clone(), changes.clone(), events_tx.clone());
        let store = own_store(&dir, &store);
        let (stop, fetching) = (auto_stop.clone(), mail.clone());
        std::thread::spawn(move || {
            mail_fetch::run(&store, &stop, &fetching, mail_fetch::EVERY, |done| {
                if done.as_ref().is_ok_and(|summary| summary.taken > 0) {
                    shown.changed_elsewhere();
                    changes.fetch_add(1, Ordering::SeqCst);
                    let _ = events.send(Event::Wake);
                }
            });
        });
    }
    // The weekly Backup while the app runs; the window reads its status
    // again after each.
    let backup_thread = {
        let store = store.clone();
        let (stop, wake_window) = (auto_stop.clone(), waker(&window));
        std::thread::spawn(move || backups::run(&store, &stop, wake_window))
    };
    // Transcripts and Photo Texts, each kept one tells the window.
    let enriched = {
        let (changes, window) = (changes.clone(), window.clone());
        move || -> Box<dyn Fn() + Send> {
            let (changes, window) = (changes.clone(), window.clone());
            Box::new(move || {
                changes.fetch_add(1, Ordering::SeqCst);
                wake(&window);
            })
        }
    };
    let speech = {
        let window = window.clone();
        SpeechModel::new(dir.join("whisper"), Arc::new(move || wake(&window)))
    };
    let prompts: PromptsNow = {
        let store = store.clone();
        Box::new(move || transcript_prompts(&store, &L10n::new(locale)))
    };
    let transcriber = Enricher::spawn(
        store.clone(),
        Kind::Transcripts,
        Box::new(WhisperEngine::new(speech.model(), prompts)),
        enriched(),
    );
    let reader = Enricher::spawn(
        store.clone(),
        Kind::PhotoTexts,
        Box::new(OcrEngine::default()),
        enriched(),
    );
    // Its own RustO for the scanned pages of PDFs (#267).
    let files_reader = Enricher::spawn(
        store.clone(),
        Kind::AttachmentTexts,
        Box::new(OcrEngine::default()),
        enriched(),
    );
    let saved: Saved = {
        let (changes, events, window) = (changes.clone(), events_tx.clone(), window.clone());
        let (transcriber, reader, speech) = (transcriber.clone(), reader.clone(), speech.clone());
        let files_reader = files_reader.clone();
        Arc::new(move || {
            changes.fetch_add(1, Ordering::SeqCst);
            let _ = events.send(Event::Wake);
            wake(&window);
            // A Note saved from the popup, a pasted picture held on it,
            // has its Photo Text read without the window; what else waits
            // to be read or transcribed is taken up too.
            reader.kick();
            files_reader.kick();
            if speech.current().is_some() {
                transcriber.kick();
            }
        })
    };
    let new_popup: NewPopup = {
        let (store, saved) = (store.clone(), saved.clone());
        Rc::new(move || {
            let mut popup = CapturePopup::new(store.clone(), locale);
            popup.set_clipboard(Box::new(SystemClipboard::default()));
            let saved = saved.clone();
            popup.on_saved(Box::new(move || saved()));
            popup
        })
    };

    let capture: instance::Capture = {
        let (store, saved) = (store.clone(), saved.clone());
        Box::new(move |text| {
            popup::capture(&store, text, Notes::default_nudge())
                .map_err(|e| e.to_string())?
                .ok_or_else(|| t.cli_nothing().to_string())?;
            saved();
            Ok(())
        })
    };
    let import: instance::Import = {
        let (store, saved) = (store.clone(), saved.clone());
        Box::new(move |path| {
            let said = import_bundle_text(&t, &store, path);
            saved();
            said
        })
    };
    let open_file: instance::OpenFile = {
        let handed = handed.clone();
        Box::new(move |path| {
            if let Ok(mut held) = handed.lock() {
                held.push(path.to_path_buf());
            }
        })
    };
    if let Err(e) = instance::listen(
        &socket,
        command_tx.clone(),
        waker(&window),
        (capture, import, open_file),
    ) {
        eprintln!("oldbrainfix: {e}");
    }
    // Markdown files the Finder opens with the app (Q12), as a later
    // start's; a click on the Dock icon opens the window (obf-1341).
    #[cfg(target_os = "macos")]
    {
        let (handed, commands, wake) = (handed.clone(), command_tx.clone(), waker(&window));
        let open: instance::OpenFile = Box::new(move |path| {
            if let Ok(mut held) = handed.lock() {
                held.push(path.to_path_buf());
            }
        });
        let (reopen, reopen_wake) = (command_tx.clone(), waker(&window));
        oldbrainfix_gui::mac_open::install(
            Box::new(move |path| {
                instance::file_handed(&path, &open, &commands, &*wake);
            }),
            Box::new(move || {
                let _ = reopen.send(Command::Open);
                reopen_wake();
            }),
        );
    }
    let labels = tray::Labels {
        title: t.app_title().into(),
        open: t.tray_open().into(),
        capture: t.settings_quick_note().into(),
        quit: t.tray_quit().into(),
    };
    // On Linux on ksni's own thread, now; on Windows and macOS in the
    // window's event loop, once it runs.
    let tray: TrayHeld = Rc::default();
    let mut tray_wanted = None;
    if tray::IN_EVENT_LOOP {
        tray_wanted = Some((labels, command_tx.clone()));
    } else {
        *tray.borrow_mut() = tray::spawn(labels, command_tx.clone(), waker(&window));
    }
    let asked = command_tx.clone();

    // On the main thread, where Windows and macOS hear the key.
    let chord = DeviceSettings::new(&store)
        .capture_hotkey()
        .ok()
        .and_then(|c| c.parse().ok());
    let pressed = {
        let (commands, window) = (command_tx, window.clone());
        Box::new(move || {
            let _ = commands.send(Command::Capture);
            wake(&window);
        })
    };
    let hotkey = Rc::new(RefCell::new(Hotkey::start(
        chord,
        t.capture_tooltip().into(),
        pressed,
    )));

    let system_theme = SystemTheme::follow(waker(&window));
    let shell = Shell {
        agenda_store: own_store(&dir, &store),
        dir: dir.clone(),
        store,
        locale,
        changes,
        events: events_tx,
        commands: commands.clone(),
        window,
        autostart,
        hotkey,
        new_popup,
        transcriber,
        reader,
        files_reader,
        speech,
        folder_wanted,
        syncing,
        mail,
        unsorted_wanted,
        changes_wanted,
        occurrence_wanted,
        click_trace,
        ringer,
        handed,
        tray: tray.clone(),
        tray_wanted: RefCell::new(tray_wanted),
        edit: Rc::new(RefCell::new(None)),
        system_theme,
    };
    if tray::IN_EVENT_LOOP {
        // Windows, macOS: the window runs for as long as the app, hidden
        // into the tray unless it was asked for, the popup over it.
        if first == Some(Command::Capture) {
            let _ = asked.send(Command::Capture);
        }
        shell.window(first != Some(Command::Open))?;
    }
    // A login start stays in the tray; without one it shows the window.
    let mut next = first.or(tray.borrow().is_none().then_some(Command::Open));
    loop {
        // There the window's loop has ended, and the app with it.
        if tray::IN_EVENT_LOOP {
            break;
        }
        let quit = match next.take() {
            Some(Command::Open) => shell.window(false)?,
            Some(Command::Capture) => match shell.popup()? {
                Some(Command::Open) => {
                    next = Some(Command::Open);
                    false
                }
                Some(Command::Quit) => true,
                // Without a tray nothing is left to come back to.
                _ => tray.borrow().is_none(),
            },
            Some(Command::Quit) => true,
            None => false,
        };
        if quit {
            break;
        }
        if next.is_some() {
            continue;
        }
        let waited = match commands.lock() {
            Ok(rx) => rx.recv(),
            Err(_) => break,
        };
        match waited {
            Ok(command) => next = Some(command),
            Err(_) => break,
        }
    }
    drop(tray.borrow_mut().take());
    // The mDNS record says goodbye before the app ends.
    auto_stop.store(true, Ordering::SeqCst);
    let _ = auto_sync.join();
    let _ = folder_sync.join();
    let _ = backup_thread.join();
    let _ = std::fs::remove_file(&socket);
    Ok(cli::OK)
}

fn main() {
    let code = match run() {
        Ok(code) => code,
        Err(e) => {
            eprintln!("oldbrainfix: {e}");
            cli::FAILED
        }
    };
    std::process::exit(code);
}
