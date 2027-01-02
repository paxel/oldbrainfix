//! The Old Brain Fix desktop app: an egui shell over `oldbrainfix_core`.
//!
//! The native window and the eframe glue live in the `oldbrainfix`
//! binary; everything that can be tested headless lives here so the
//! kittest harness can drive it: the window, the alarm layer behind the
//! notifications, the tray, the login start, the one-instance rule, the
//! command line, the capture popup and its hotkey, voice recordings and
//! photos, Paste in the capture, the Transcripts and Photo Texts made of
//! them, the LAN sync it hosts, for pairing in the Sync dialogs and for paired Devices on their
//! own, the shared folder it syncs through, the folders and Google Keep
//! exports it imports Notes from, the Mails it fetches from the
//! Mailbox, the Backups it writes and
//! restores, the About view with every third-party component's
//! licence, and the view in place of the window for a database of a
//! newer version.

pub mod aac;
pub mod about_view;
pub mod account_view;
pub mod activity_icon;
pub mod add_to_note;
pub mod ai_view;
pub mod alerts;
pub mod all_routines_view;
pub mod alt_keys;
pub mod app;
pub mod app_links;
pub mod area_deletion;
pub mod ask_view;
pub mod attachment_view;
pub mod auto_sync;
pub mod autostart;
pub mod axt_nearby;
pub mod axt_view;
pub mod background;
pub mod backup_view;
pub mod backups;
pub mod bank_account_view;
pub mod calendar_preview;
pub mod capture_choices;
pub mod card_glance;
pub mod card_occurrences;
pub mod card_selection;
pub mod category_view;
pub mod cell_pick;
pub mod checklist_view;
pub mod cli;
pub mod click_trace;
pub mod covered;
pub mod crash_copies;
pub mod dashboard_view;
pub mod dates;
pub mod design;
pub mod dialog_box;
pub mod doodles;
pub mod enrich;
pub mod feedback_view;
pub mod file_into;
pub mod find_bar;
pub mod find_marks;
pub mod fold;
pub mod folder_import;
pub mod folder_sync;
pub mod format_bar;
pub mod frogs_view;
pub mod grooming_view;
pub mod hang_watch;
pub mod help_notes;
pub mod history_view;
pub mod hotkey;
pub mod icons;
pub mod instance;
pub mod join_persons;
pub mod keep_import;
pub mod l10n;
#[cfg(target_os = "linux")]
pub mod launcher;
pub mod leave_saves;
pub mod legacy_spaces;
pub mod legacy_view;
pub mod line_editing;
pub mod login;
pub mod login_view;
#[cfg(target_os = "macos")]
pub mod mac_open;
pub mod mail_fetch;
pub mod mailbox_view;
pub mod make_login;
pub mod md_doc;
pub mod md_source;
pub mod md_view;
pub mod media;
pub mod media_view;
pub mod month_view;
pub mod names;
pub mod navigation;
pub mod note_history_view;
pub mod note_steps;
pub mod note_tree;
pub mod note_window;
pub mod notify;
pub mod occurrence_answers;
pub mod older_app;
pub mod open_with;
pub mod own_sound;
pub mod pack_view;
pub mod parts_view;
pub mod paste;
pub mod payment_card_view;
pub mod person_note_view;
pub mod person_view;
pub mod photo_out;
pub mod pictograms;
pub mod popup;
pub mod profile_view;
pub mod read_pages;
pub mod read_text;
pub mod relations_view;
pub mod rich_paste;
pub mod ring;
pub mod routine_editor;
pub mod running;
pub mod schedule_text;
pub mod search_aside;
pub mod session_editor;
pub mod session_view;
pub mod setting_badges;
pub mod settings_search;
pub mod share_note;
pub mod shopping_view;
pub mod side_by_side;
pub mod speech;
pub mod spotlight;
pub mod starter_set_view;
pub mod statement_view;
pub mod store_needs_update;
pub mod sync_view;
pub mod system_open;
pub mod system_theme;
pub mod table_grid;
pub mod table_view;
pub mod tag_tree_view;
pub mod tally_page;
pub mod tally_unit_match;
pub mod tally_view;
pub mod text_diff;
pub mod text_images;
pub mod text_marks_view;
pub mod text_menu;
pub mod text_tools;
pub mod theme;
pub mod tick_saves;
pub mod trash_emptying;
pub mod tray;
pub mod undo;
pub mod unsorted_steps;
pub mod vault_view;
pub mod whole_tables;
pub mod window_sizes;

pub use app::{App, Page, Selection, TAGS_THREAD, Wall, local_wall};

use std::path::PathBuf;

/// The icon's theme name in launcher entries and notifications, backed
/// by `icons/hicolor/256x256/apps/oldbrainfix.png`.
pub const ICON_NAME: &str = "oldbrainfix";

/// The icon, 256 pixels: what the launcher entry installs and the tray
/// scales down.
pub const ICON: &[u8] = include_bytes!("../../../packaging/icon/icon_256.png");

/// A root window with the icon as its window icon. Without it Windows shows a blank icon in
/// the taskbar (obf-1340); windows of their own inherit it from the main
/// window.
pub fn with_window_icon(viewport: egui::ViewportBuilder) -> egui::ViewportBuilder {
    match window_icon() {
        Some(icon) => viewport.with_icon(icon),
        None => viewport,
    }
}

/// The icon decoded for [`with_window_icon`].
pub fn window_icon() -> Option<std::sync::Arc<egui::IconData>> {
    let rgba = image::load_from_memory(ICON).ok()?.to_rgba8();
    let (width, height) = rgba.dimensions();
    Some(std::sync::Arc::new(egui::IconData {
        rgba: rgba.into_raw(),
        width,
        height,
    }))
}

/// Where the desktop keeps its store: the system's data directory for
/// the app, e.g. `~/.local/share/oldbrainfix` on Linux.
pub fn data_dir() -> Option<PathBuf> {
    directories::ProjectDirs::from("io.github", "paxel", "oldbrainfix")
        .map(|d| d.data_dir().to_path_buf())
}
