//! Legacy Contacts on the desktop's Backups page (obf-1201, ADR 0066):
//! the card that lists them, each with whether its Device holds the
//! newest Legacy copy, saves its Legacy Sheet and removes it; names a new
//! one from the Devices of other people pinned here; and offers a Backup
//! while the copy is for other contacts than those named now. What this
//! computer holds as others' contact shows on a card of its own
//! ([`crate::legacy_spaces`], obf-1202).

use egui::{RichText, Ui};
use oldbrainfix_core::Store;
use oldbrainfix_core::legacy::LegacyContact;
use oldbrainfix_core::profile::OwnProfile;
use oldbrainfix_core::recovery::{self, Sheet};

use crate::app::Wall;
use crate::backup_view::BackupAction;
use crate::l10n::L10n;

/// The local setting the core keeps the hash of the copy last handed to
/// a contact's Device under, by device (`legacy::offer_sent`). The core
/// has no reader of it yet: this is its one use here.
const SENT_PREFIX: &str = "legacy:sent:";

/// Where a contact stands with the Legacy copy this Device made last.
#[derive(Debug, Clone, PartialEq)]
pub enum CopyState {
    /// Their Device holds the copy of the Backup made then.
    Handed(String),
    /// The copy is sealed for them; their Device has not met this one
    /// since.
    Waiting,
    /// No copy is sealed for them yet: the next Backup makes one.
    NoCopy,
}

/// Where `contact` stands with the copy this Device made last, the
/// Backup's time as the wall clock says it.
pub fn copy_state(store: &Store, wall: &Wall, contact: &LegacyContact) -> CopyState {
    let Some(copy) = store.legacy_copy().ok().flatten() else {
        return CopyState::NoCopy;
    };
    if !copy.contacts.contains(&contact.id) {
        return CopyState::NoCopy;
    }
    let sent = store
        .local_setting(&format!("{SENT_PREFIX}{}", contact.device))
        .ok()
        .flatten();
    if sent.as_deref() == Some(copy.hash.as_str()) {
        CopyState::Handed(wall(copy.created).format("%Y-%m-%d %H:%M").to_string())
    } else {
        CopyState::Waiting
    }
}

/// The name of the person whose Profile `profile` is, as People shows
/// it; none when it is not kept here.
pub(crate) fn person_name(store: &Store, profile: Option<&str>) -> Option<String> {
    let id = store.resolve_person(profile?).ok()?;
    let shown = store.person_shown(&id).ok()?;
    (!shown.name.trim().is_empty()).then_some(shown.name)
}

/// Who a Legacy Contact on `device` is, in words: the person, and the
/// Device's name when it was paired with one, else its key's short code
/// (the person alone without a key pinned).
pub fn who(t: &L10n, store: &Store, device: &str, profile: Option<&str>) -> String {
    let person = person_name(store, profile).unwrap_or_else(|| t.desk_legacy_someone().to_string());
    let named = store
        .paired_devices()
        .ok()
        .and_then(|all| all.into_iter().find(|d| d.id == device))
        .map(|d| d.name)
        .filter(|n| !n.trim().is_empty())
        .or_else(|| {
            store
                .pinned_key(device)
                .ok()
                .flatten()
                .map(|k| k.record.code())
        });
    match named {
        Some(name) => t.desk_legacy_who(&person, &name),
        None => person,
    }
}

/// The Devices a Legacy Contact can be named on, each with who it is;
/// none when the core lists none.
pub fn candidates(t: &L10n, store: &Store) -> Vec<(String, String)> {
    store
        .legacy_candidates()
        .unwrap_or_default()
        .into_iter()
        .map(|device| {
            let profile = store.legacy_person_of(&device).ok().flatten();
            let said = who(t, store, &device, profile.as_deref());
            (device, said)
        })
        .collect()
}

/// The card "Legacy contacts" of the Backups page: what they are, each
/// named with where it stands, Save the Legacy Sheet and Remove; "Name a
/// legacy contact…" once Backups are set up, and before that why not;
/// and while the copy made last is for other contacts than those named
/// now, that the next Backup changes it, with Back up now where a folder
/// is chosen.
pub fn card(ui: &mut Ui, t: &L10n, store: &Store, wall: &Wall, actions: &mut Vec<BackupAction>) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    ui.label(RichText::new(t.desk_legacy_title()).strong());
    ui.label(RichText::new(t.desk_legacy_intro()).small().color(weak));
    let set_up = store.backups_set_up().unwrap_or(false);
    for contact in store.legacy_contacts().unwrap_or_default() {
        ui.add_space(4.0);
        let said = who(t, store, &contact.device, contact.profile.as_deref());
        ui.label(RichText::new(said).color(text));
        let state = match copy_state(store, wall, &contact) {
            CopyState::Handed(when) => t.desk_legacy_handed(&when),
            CopyState::Waiting => t.desk_legacy_waiting().to_string(),
            CopyState::NoCopy => t.desk_legacy_no_copy().to_string(),
        };
        ui.label(RichText::new(state).small().color(weak));
        ui.horizontal_wrapped(|ui| {
            if ui
                .button(RichText::new(t.desk_legacy_sheet_save()).color(text))
                .clicked()
            {
                actions.push(BackupAction::LegacySheet(contact.id.clone()));
            }
            if ui.button(RichText::new(t.remove()).color(text)).clicked() {
                actions.push(BackupAction::RemoveLegacy(contact.id.clone()));
            }
        });
    }
    if !set_up {
        ui.label(RichText::new(t.desk_legacy_needs_backups()).color(text));
        return;
    }
    if store.legacy_copy_stale().unwrap_or(false) {
        if store.backup_folder().ok().flatten().is_some() {
            ui.label(RichText::new(t.desk_legacy_stale()).color(text));
            if ui
                .button(RichText::new(t.backup_now()).color(text))
                .clicked()
            {
                actions.push(BackupAction::Now);
            }
        } else {
            ui.label(RichText::new(t.desk_legacy_stale_no_folder()).color(text));
        }
    }
    if ui
        .button(RichText::new(t.desk_legacy_name()).color(text))
        .clicked()
    {
        actions.push(BackupAction::NameLegacy);
    }
}

/// The Legacy Sheet of `contact` in the app's language, made now: who it
/// is for and from, what it opens and to keep it safe, then the Legacy
/// key and its QR, as the Recovery Sheet shows its key.
pub fn sheet(t: &L10n, store: &Store, wall: &Wall, contact: &LegacyContact) -> Vec<u8> {
    let made = wall(store.now()).format("%Y-%m-%d %H:%M").to_string();
    let owner = OwnProfile::new(store)
        .get()
        .ok()
        .flatten()
        .map(|p| p.name)
        .filter(|n| !n.trim().is_empty())
        .unwrap_or_else(|| t.profile_no_name().to_string());
    let for_whom = who(t, store, &contact.device, contact.profile.as_deref());
    let sheet = Sheet {
        title: t.desk_legacy_sheet_title().to_string(),
        about: vec![
            t.recovery_sheet_made(&made),
            t.desk_legacy_sheet_from(&owner),
            t.desk_legacy_sheet_for(&for_whom),
        ],
        intro: vec![
            t.desk_legacy_sheet_intro(&owner),
            t.desk_legacy_sheet_safe().to_string(),
        ],
        code_label: t.desk_legacy_sheet_key().to_string(),
        steps: vec![
            t.desk_legacy_sheet_step_open().to_string(),
            t.desk_legacy_sheet_step_removed(&owner),
        ],
    };
    recovery::sheet_pdf(&sheet, &contact.sheet_code())
}

/// The file name the Legacy Sheet of the contact said as `who` is
/// proposed under.
pub fn sheet_file(who: &str) -> String {
    let name = oldbrainfix_core::vault::safe_name(who, "contact");
    format!("oldbrainfix-legacy-sheet-{name}.pdf")
}
