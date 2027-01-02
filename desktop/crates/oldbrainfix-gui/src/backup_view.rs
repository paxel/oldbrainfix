//! Backups on the desktop's screen (ADR 0010, 0016): the card in the
//! Backups dialog (#145) that sets them up with a passphrase, or shows them set
//! up on another of the user's Devices, the backup key belonging to the
//! Profile; saves the Recovery Sheet, picks the folder, switches the
//! weekly Backup and writes one now; and the first start's view that
//! asks whether the user is new, then offers the Starter Set, adds a
//! Device of their own or restores a Backup into the empty log with the
//! passphrase or the recovery key, or rebuilds a vault into it (#267);
//! and a Backup opened to take Notes back from it (#285), on a page of
//! its own.

use std::collections::BTreeSet;
use std::path::PathBuf;

use egui::{Id, RichText, Ui};
use oldbrainfix_core::backup::{self, Header, MIN_PASSPHRASE, Problem};
use oldbrainfix_core::profile::OwnProfile;
use oldbrainfix_core::recovery::{self, Sheet};
use oldbrainfix_core::{Error, PackTicks, Store};

use crate::app::Wall;
use crate::design;
use crate::icons;
use crate::l10n::L10n;
use crate::{pack_view, theme};

/// The local setting saying the first start's view was answered.
const RESTORE_OFFERED: &str = "restoreOffered";

/// Whether the first start's view is due: nothing written yet, and the
/// view not answered before.
pub fn restore_due(store: &Store) -> oldbrainfix_core::Result<bool> {
    Ok(store.current_seq()? == 0 && store.local_setting(RESTORE_OFFERED)?.is_none())
}

/// The first start's view was answered; it does not come again.
pub fn restore_answered(store: &Store) -> oldbrainfix_core::Result<()> {
    store.set_local_setting(RESTORE_OFFERED, "true")
}

/// What the user asked for on the Backups card.
#[derive(Debug, Clone, PartialEq)]
pub enum BackupAction {
    /// Set Backups up with the passphrase typed twice.
    SetUp,
    /// Save the Recovery Sheet with the system's dialog.
    SaveSheet,
    /// Choose the folder with the system's dialog.
    PickFolder,
    /// Write a Backup every week, or not.
    Weekly(bool),
    /// Write a Backup now.
    Now,
    /// Open a Backup… to take Notes back from it (#285).
    OpenNotes,
    /// Name a legacy contact…: the Devices to pick from (obf-1201).
    NameLegacy,
    /// Save the Legacy Sheet of the Legacy Contact with this id.
    LegacySheet(String),
    /// Remove the Legacy Contact with this id, once asked.
    RemoveLegacy(String),
    /// Open… the Legacy copy held of the person with this Profile id
    /// (obf-1202): the Legacy key is asked.
    OpenLegacy(String),
    /// Show the Legacy space with this id in its window.
    ShowSpace(String),
    /// Close the Legacy space with this id, once asked.
    CloseSpace(String),
}

/// The passphrase as typed into the Backups card, and why it was not
/// taken.
#[derive(Debug, Clone, Default)]
pub struct Passphrase {
    pub first: String,
    pub again: String,
    pub problem: Option<String>,
}

impl Passphrase {
    /// The passphrase when both fields hold the same one, long enough;
    /// otherwise why not, kept to show.
    pub fn taken(&mut self, t: &L10n) -> Option<String> {
        self.problem = if self.first.trim().chars().count() < MIN_PASSPHRASE {
            Some(t.backup_passphrase_short().to_string())
        } else if self.first != self.again {
            Some(t.backup_passphrase_mismatch().to_string())
        } else {
            None
        };
        self.problem.is_none().then(|| self.first.clone())
    }
}

/// A password field with its hint, as wide as the card but for the eye
/// beside it that shows what is typed (obf-1398).
fn secret(ui: &mut Ui, t: &L10n, id: &str, hint: &str, value: &mut String) {
    let text = ui.visuals().text_color();
    let key = crate::covered::secret_key(ui, id);
    let open = crate::covered::secret_shown(ui.ctx(), key);
    ui.horizontal(|ui| {
        let field = ui.add(
            crate::theme::field(ui, value)
                .id(Id::unique(id))
                .password(!open)
                .hint_text(hint)
                .text_color(text)
                .desired_width(ui.available_width() - crate::covered::eye_room(ui, t)),
        );
        crate::text_menu::secret(ui, t, &field, value);
        crate::covered::eye(ui, t, key, open);
    });
}

/// How the last Backup went, in words, and whether that is a failure.
pub fn status(t: &L10n, store: &Store, wall: &Wall) -> (String, bool) {
    let when = |at| crate::dates::stamp(wall(at));
    if let Some(failed) = store.backup_failed().ok().flatten() {
        return (t.backup_failed_at(&when(failed)), true);
    }
    match store.last_backup().ok().flatten() {
        Some(last) => (t.backup_last(&when(last)), false),
        None => (t.backup_not_yet().to_string(), false),
    }
}

/// The Backups card's content.
pub fn card(
    ui: &mut Ui,
    t: &L10n,
    store: &Store,
    wall: &Wall,
    form: &mut Passphrase,
    actions: &mut Vec<BackupAction>,
) {
    let weak = ui.visuals().weak_text_color();
    let title = ui.label(RichText::new(t.backups_title()).strong());
    crate::spotlight::anchor(ui, "backups-pin", title.rect);
    ui.label(RichText::new(t.backups_intro()).small().color(weak));
    own_backups(ui, t, store, wall, form, actions);
}

/// The card "Take Notes back" (#285), set up or not: what it is for,
/// then Open a Backup…; whether that was clicked.
pub fn notes_card(ui: &mut Ui, t: &L10n) -> bool {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    ui.label(RichText::new(t.backup_open_title()).strong());
    ui.label(RichText::new(t.backup_open_intro()).small().color(weak));
    crate::alt_keys::button(ui, icons::RESTORE_PAGE, t.backup_open(), text).clicked()
}

/// The Backups: set up, the Recovery Sheet, the folder, the weekly
/// switch and "Back up now".
fn own_backups(
    ui: &mut Ui,
    t: &L10n,
    store: &Store,
    wall: &Wall,
    form: &mut Passphrase,
    actions: &mut Vec<BackupAction>,
) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let error = ui.visuals().error_fg_color;
    if !store.backups_set_up().unwrap_or(false) {
        ui.label(RichText::new(t.backup_set_up_elsewhere()).color(text));
        secret(
            ui,
            t,
            "backup passphrase",
            t.backup_passphrase(),
            &mut form.first,
        );
        secret(
            ui,
            t,
            "backup passphrase again",
            t.backup_passphrase_again(),
            &mut form.again,
        );
        ui.label(
            RichText::new(t.backup_passphrase_hint())
                .small()
                .color(weak),
        );
        if let Some(problem) = &form.problem {
            ui.label(RichText::new(problem).color(error));
        }
        if crate::alt_keys::button(ui, icons::BACKUP, t.backup_set_up(), text).clicked() {
            actions.push(BackupAction::SetUp);
        }
        return;
    }
    ui.label(RichText::new(t.backup_sheet_title()).strong());
    ui.label(RichText::new(t.backup_sheet_intro()).small().color(weak));
    if crate::alt_keys::button(ui, icons::SAVE_FILE, t.backup_sheet_save(), text).clicked() {
        actions.push(BackupAction::SaveSheet);
    }
    ui.label(RichText::new(t.backup_folder_title()).strong());
    let folder = store.backup_folder().ok().flatten();
    let shown = match &folder {
        Some(path) => t.backup_folder_chosen(path),
        None => t.backup_folder_none().to_string(),
    };
    ui.label(RichText::new(shown).color(text));
    if crate::alt_keys::button(ui, icons::FOLDER_OPEN, t.backup_choose_folder(), text).clicked() {
        actions.push(BackupAction::PickFolder);
    }
    if folder.is_none() {
        return;
    }
    let mut weekly = store.backups_weekly().unwrap_or(true);
    if theme::checkbox(
        ui,
        &mut weekly,
        RichText::new(t.backup_weekly()).color(text),
    )
    .changed()
    {
        actions.push(BackupAction::Weekly(weekly));
    }
    ui.label(RichText::new(t.backup_weekly_detail()).small().color(weak));
    let (line, failed) = status(t, store, wall);
    ui.label(RichText::new(line).color(if failed { error } else { text }));
    if crate::alt_keys::button(ui, icons::BACKUP, t.backup_now(), text).clicked() {
        actions.push(BackupAction::Now);
    }
}

/// The Recovery Sheet of `store` in the app's language, made now for the
/// own Profile; none before Backups are set up.
pub fn sheet(t: &L10n, store: &Store, wall: &Wall) -> Option<Vec<u8>> {
    let code = store.recovery_code().ok().flatten()?;
    let made = crate::dates::stamp(wall(store.now()));
    let name = OwnProfile::new(store)
        .get()
        .ok()
        .flatten()
        .map(|p| p.name)
        .filter(|n| !n.is_empty())
        .unwrap_or_else(|| t.profile_no_name().to_string());
    let sheet = Sheet {
        title: t.recovery_sheet_pdf_title().to_string(),
        about: vec![
            t.recovery_sheet_made(&made),
            t.recovery_sheet_profile(&name),
        ],
        intro: vec![t.recovery_sheet_pdf_intro().to_string()],
        code_label: t.recovery_sheet_key().to_string(),
        steps: vec![
            t.recovery_sheet_step_restore().to_string(),
            t.recovery_sheet_step_settings().to_string(),
        ],
    };
    Some(recovery::sheet_pdf(&sheet, &code))
}

/// What the user asked for on the first start's view.
#[derive(Debug, Clone, PartialEq)]
pub enum WelcomeAction {
    /// New to Old Brain Fix: the Starter Set shows.
    New,
    /// Plant what is left ticked of the Starter Set and start.
    Plant,
    /// Add a Device of one's own: pair with it and sync.
    AddDevice,
    /// Choose the Backup file with the system's dialog.
    Pick,
    /// Restore the file chosen with what was typed.
    Restore,
    /// Choose a vault's folder and rebuild it into the empty log (#267,
    /// ADR 0050).
    Rebuild,
    /// A sync with the other Device went through; go on.
    Synced,
    /// Back to the three choices, nothing kept.
    Back,
}

/// The first start's view: the three choices, or the Starter Set for
/// someone new, or adding a Device of one's own, or the Backup file
/// chosen, with its header, and what was typed to open it.
#[derive(Debug, Clone, Default)]
pub struct Welcome {
    /// The Starter Set's slugs ticked, while it shows.
    pub starter: Option<BTreeSet<String>>,
    /// Whether Advanced is picked on the Starter Set (#197); Simple
    /// until it is.
    pub advanced: bool,
    /// Whether a Device of one's own is being added.
    pub adding: bool,
    pub file: Option<(PathBuf, Header)>,
    pub passphrase: String,
    pub code: String,
    /// Whether the key typed is no recovery key; said red under the
    /// field until it changes.
    pub code_invalid: bool,
    /// While a vault is rebuilt: how many of its files were read, of how
    /// many.
    pub rebuilding: Option<(usize, usize)>,
}

impl Welcome {
    /// Whether the view shows the choices.
    pub fn choosing(&self) -> bool {
        self.starter.is_none() && !self.adding && self.file.is_none() && self.rebuilding.is_none()
    }
}

/// The text, then its button below it (UI laws, "Dialogs and pages").
fn choice(ui: &mut Ui, detail: &str, icon: char, label: &str) -> bool {
    let weak = ui.visuals().weak_text_color();
    ui.add_space(8.0);
    ui.label(RichText::new(detail).color(weak));
    if crate::pictograms::on(ui.ctx()) {
        let strong = ui.visuals().strong_text_color();
        return crate::pictograms::wide(ui, icon, label, strong).clicked();
    }
    let resp = ui.add_sized(
        [ui.available_width(), 32.0],
        egui::Button::new(RichText::new(label).strong()),
    );
    let strong = ui.visuals().strong_text_color();
    crate::alt_keys::mark_centred(ui, &resp, label, strong);
    resp.clicked()
}

/// The first start's view's content, but for the adding of a Device of
/// one's own, which the Sync dialogs' pieces draw.
pub fn welcome(
    ui: &mut Ui,
    t: &L10n,
    wall: &Wall,
    state: &mut Welcome,
    actions: &mut Vec<WelcomeAction>,
) {
    if let Some(picked) = &mut state.starter {
        let advanced = &mut state.advanced;
        crate::starter_set_view::starter_set(ui, t, (picked, advanced), actions);
        return;
    }
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    if let Some((done, total)) = state.rebuilding {
        crate::design::dialog_title(ui, t.vault_rebuild());
        ui.horizontal(|ui| {
            ui.add(egui::Spinner::new());
            let said = t.vault_rebuilding(done as i64, total as i64);
            ui.label(RichText::new(said).color(weak));
        });
        return;
    }
    let Some((_, header)) = &state.file else {
        crate::design::dialog_title(ui, t.first_start_title());
        ui.label(RichText::new(t.first_start_intro()).color(text));
        // Actions, each with what it means; not a choice of value.
        if choice(ui, t.welcome_new_detail(), icons::ADD, t.first_start_new()) {
            actions.push(WelcomeAction::New);
        }
        if choice(
            ui,
            t.first_start_device_detail(),
            icons::DEVICES,
            t.first_start_device(),
        ) {
            actions.push(WelcomeAction::AddDevice);
        }
        if choice(
            ui,
            t.restore_offer_detail(),
            icons::RESTORE_PAGE,
            t.restore_offer(),
        ) {
            actions.push(WelcomeAction::Pick);
        }
        if choice(
            ui,
            t.vault_rebuild_detail(),
            icons::FOLDER_OPEN,
            t.vault_rebuild(),
        ) {
            actions.push(WelcomeAction::Rebuild);
        }
        return;
    };
    crate::design::dialog_title(ui, t.restore_offer());
    ui.label(RichText::new(t.restore_intro()).small().color(weak));
    ui.add_space(8.0);
    let made = crate::dates::stamp(wall(header.created));
    ui.label(RichText::new(t.restore_file(&made)).strong());
    if crate::alt_keys::button(ui, icons::FOLDER_OPEN, t.restore_pick(), text).clicked() {
        actions.push(WelcomeAction::Pick);
    }
    secret(
        ui,
        t,
        "restore passphrase",
        t.backup_passphrase(),
        &mut state.passphrase,
    );
    ui.label(RichText::new(t.restore_or()).color(weak));
    let code = ui.add(
        crate::theme::field(ui, &mut state.code)
            .id(Id::unique("restore code"))
            .hint_text(t.restore_code_label())
            .text_color(text)
            .desired_width(f32::INFINITY),
    );
    crate::text_menu::show(ui, t, &code, &state.code);
    if code.changed() {
        state.code_invalid = false;
    }
    if state.code_invalid {
        let error = ui.visuals().error_fg_color;
        ui.label(RichText::new(t.restore_invalid_code()).color(error));
    }
    ui.horizontal(|ui| {
        if theme::primary(ui, true, icons::RESTORE_PAGE, t.restore_start()).clicked() {
            actions.push(WelcomeAction::Restore);
        }
        if design::row_button(ui, icons::CLOSE, t.cancel()).clicked() {
            actions.push(WelcomeAction::Back);
        }
    });
}

/// Why a restore took nothing in, and what to do, one sentence each, as
/// the phone says them.
pub fn restore_failure(t: &L10n, error: &Error) -> (&'static str, &'static str) {
    match error {
        Error::Backup(Problem::NotABackup) => (t.restore_not_a_backup(), t.restore_pick_fix()),
        Error::Backup(Problem::NeedsUpdate) => {
            (t.restore_needs_update(), t.update_open_again_fix())
        }
        Error::Backup(Problem::WrongSecret) => (t.restore_wrong(), t.restore_wrong_fix()),
        Error::Backup(Problem::Damaged) => (t.restore_damaged_cause(), t.restore_damaged_fix()),
        Error::Backup(Problem::NotEmpty) => (t.restore_not_empty(), t.restore_not_empty_fix()),
        _ => (t.restore_failed_cause(), t.restore_failed_fix()),
    }
}

/// Why what was typed opens no Backup.
#[derive(Debug, Clone, PartialEq)]
pub enum Unlocked {
    /// The key typed is no recovery key: said under its field.
    NotAKey,
    /// Nothing opens it: why, what to do, and the full text.
    Failed(&'static str, &'static str, String),
}

/// The backup key that opens `welcome`'s file with what was typed: the
/// recovery key when one was, else the passphrase.
pub fn unlock(t: &L10n, welcome: &Welcome) -> Result<[u8; backup::KEY_BYTES], Unlocked> {
    let Some((_, header)) = &welcome.file else {
        return Err(Unlocked::Failed(
            t.restore_not_a_backup(),
            t.restore_pick_fix(),
            "backup: no file picked".into(),
        ));
    };
    let code = welcome.code.trim();
    if !code.is_empty() && recovery::decode_code(code).is_none() {
        return Err(Unlocked::NotAKey);
    }
    let opened = if code.is_empty() {
        backup::unlock(header, Some(&welcome.passphrase), None)
    } else {
        backup::unlock(header, None, Some(code))
    };
    match opened {
        Ok(Some(key)) => Ok(key),
        Ok(None) => Err(Unlocked::Failed(
            t.restore_wrong(),
            t.restore_wrong_fix(),
            "backup: the passphrase or recovery key does not open it".into(),
        )),
        Err(e) => {
            let (cause, fix) = restore_failure(t, &e);
            Err(Unlocked::Failed(cause, fix, format!("restore: {e}")))
        }
    }
}

/// Why a Backup opened to take Notes back from it (#285) refuses, and
/// what to do, as the phone's `backupRefusal` says it: a damaged one
/// asks for an older Backup, as nothing was changed.
pub fn open_refusal(t: &L10n, error: &Error) -> (&'static str, &'static str) {
    match error {
        Error::Backup(Problem::Damaged) => (t.restore_damaged_cause(), t.backup_open_damaged_fix()),
        _ => restore_failure(t, error),
    }
}

/// What the user asked for on the page of a Backup opened (#285).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum BackupNotesAction {
    /// Open it with what was typed.
    Open,
    /// Take the ticked Notes in as copies.
    Add,
}

/// A Backup opened to take Notes back from it (#285, Q682 (a)), on a
/// page of its own over the Backups dialog: the file and its header,
/// what is typed to open it, then its Notes as a Pack's tree, the ones
/// ticked, and whether it is being read or added off the window's
/// thread. The passphrase and the recovery key go once it is open.
pub struct BackupNotes {
    pub path: PathBuf,
    pub header: Header,
    pub passphrase: String,
    pub code: String,
    /// Whether the key typed is no recovery key; said red under the
    /// field until it changes.
    pub code_invalid: bool,
    pub opened: Option<Box<backup::OpenedBackup>>,
    pub ticks: PackTicks,
    pub worked: pack_view::Worked,
    pub busy: bool,
}

impl BackupNotes {
    /// The Backup at `path`, with its `header`, not open yet.
    pub fn new(path: PathBuf, header: Header) -> BackupNotes {
        BackupNotes {
            path,
            header,
            passphrase: String::new(),
            code: String::new(),
            code_invalid: false,
            opened: None,
            ticks: PackTicks::new(),
            worked: pack_view::Worked::default(),
            busy: false,
        }
    }

    /// Its Notes shown, none ticked but everything under each; what was
    /// typed to open it gone.
    pub fn show(&mut self, opened: backup::OpenedBackup) {
        self.ticks = opened.pack.backup_ticks();
        self.opened = Some(Box::new(opened));
        self.passphrase.clear();
        self.code.clear();
        self.busy = false;
    }
}

/// The page of a Backup opened (#285), as the phone's
/// `BackupNotesScreen`: first the passphrase or the recovery key, as
/// restoring asks for them, then its Notes as a Pack's tree under its
/// date, the ones from its Trash said to be there, none ticked; "Untick
/// all" goes back to that start, and Add is greyed while no Note is
/// ticked or it is being read.
pub fn notes_page(
    ui: &mut Ui,
    t: &L10n,
    wall: &Wall,
    state: &mut BackupNotes,
    asked: &mut Option<BackupNotesAction>,
) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    crate::design::dialog_title(ui, t.backup_open_page_title());
    ui.add_space(8.0);
    let created = match &state.opened {
        Some(opened) => opened.created,
        None => state.header.created,
    };
    let made = crate::dates::stamp(wall(created));
    ui.label(RichText::new(t.restore_file(&made)).strong());
    let Some(opened) = &state.opened else {
        ui.label(RichText::new(t.backup_open_unlock_intro()).color(weak));
        ui.add_space(4.0);
        secret(
            ui,
            t,
            "backup notes passphrase",
            t.backup_passphrase(),
            &mut state.passphrase,
        );
        ui.label(RichText::new(t.restore_or()).color(weak));
        let code = ui.add(
            crate::theme::field(ui, &mut state.code)
                .id(Id::unique("backup notes code"))
                .hint_text(t.restore_code_label())
                .text_color(text)
                .desired_width(f32::INFINITY),
        );
        crate::text_menu::show(ui, t, &code, &state.code);
        if code.changed() {
            state.code_invalid = false;
        }
        if state.code_invalid {
            let error = ui.visuals().error_fg_color;
            ui.label(RichText::new(t.restore_invalid_code()).color(error));
        }
        ui.add_space(4.0);
        ui.horizontal(|ui| {
            if theme::main_action(ui, !state.busy, icons::RESTORE_PAGE, t.backup_open_start()) {
                *asked = Some(BackupNotesAction::Open);
            }
            if state.busy {
                ui.spinner();
                ui.label(RichText::new(t.backup_open_working()).color(weak));
            }
        });
        return;
    };
    let pack = &opened.pack;
    ui.label(RichText::new(t.backup_notes_hint()).color(weak));
    ui.horizontal(|ui| {
        if crate::alt_keys::button(ui, icons::SELECT_ALL, t.pack_tick_all(), text).clicked() {
            state.ticks = pack.all_keys();
        }
        // Nothing of a Note ticked, everything under each: a Note ticked
        // again comes back whole.
        if crate::alt_keys::button(ui, icons::DESELECT, t.pack_untick_all(), text).clicked() {
            state.ticks = pack.backup_ticks();
        }
    });
    pack_view::tree(ui, t, pack, &mut state.ticks, &opened.trashed);
    ui.separator();
    let picked = state.worked.of(pack, &state.ticks).0 > 0;
    ui.horizontal(|ui| {
        if theme::main_action(ui, picked && !state.busy, icons::REDEEM, t.pack_add()) {
            *asked = Some(BackupNotesAction::Add);
        }
        if state.busy {
            ui.spinner();
        }
    });
    pack_view::nothing_ticked(ui, t, picked);
}
