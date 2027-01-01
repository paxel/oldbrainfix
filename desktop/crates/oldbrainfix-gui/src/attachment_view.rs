//! The Attachments of a Note on the desktop (#267, ADR 0047): any file
//! dropped onto the window or picked, held in the quick note until the
//! Note is saved, a row each on the card and in the Note dialog with the
//! icon of its kind, its name, its size and its pages, opened with the
//! system's program for it, a ⋮ at its end and a right-click offering
//! what else can be done with it (obf-1401); its Attachment Text goes
//! into the Note's text (obf-1234).

use std::path::Path;

use egui::{Id, RichText, Role, Sense, Ui, WidgetInfo};
use oldbrainfix_core::calendar_files::is_calendar_file;
use oldbrainfix_core::file_text::{self, FileKind};
use oldbrainfix_core::notes::MAX_FILE_BYTES;
use oldbrainfix_core::{Attachment, NewFile, pdf};

use crate::icons;
use crate::l10n::L10n;
use crate::media_view::{self, Offers};
use crate::pack_view;
use crate::setting_badges::menu_entry;
use crate::theme;

/// A file held for the Note being captured or attached to the Note
/// open: its name, its bytes as they are and, for a PDF, how many pages
/// it has, so the core knows a computer reads its text (Q645).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct HeldFile {
    pub name: String,
    pub bytes: Vec<u8>,
    pub pages: Option<u64>,
}

impl HeldFile {
    /// The file `bytes` named `name`, a PDF's pages counted.
    pub fn new(name: String, bytes: Vec<u8>) -> HeldFile {
        let pages = match file_text::kind_of(&name, "") {
            FileKind::Pdf => pdf::page_count(&bytes),
            _ => None,
        };
        HeldFile { name, bytes, pages }
    }

    /// It as the core attaches it, its media type the one its name's
    /// ending says.
    pub fn new_file(&self) -> NewFile<'_> {
        NewFile {
            name: &self.name,
            media_type: "",
            bytes: &self.bytes,
            pages: self.pages,
        }
    }
}

/// The files read from where they lie, by name, and those left out with
/// why: `too_large` when one was larger than a file may be (256 MiB).
#[derive(Debug, Default)]
pub struct ReadFiles {
    pub files: Vec<(String, Vec<u8>)>,
    pub refused: Vec<String>,
    pub too_large: bool,
}

/// The files at `paths` (each named `name` gives), read whole; one
/// larger than [`MAX_FILE_BYTES`], told by its size before it is read,
/// or one that cannot be read is left out.
pub fn read_paths<'p>(paths: impl IntoIterator<Item = (String, &'p Path)>) -> ReadFiles {
    let mut read = ReadFiles::default();
    for (name, path) in paths {
        let size = std::fs::metadata(path).map(|m| m.len());
        match size {
            Ok(size) if size > MAX_FILE_BYTES => {
                read.too_large = true;
                read.refused.push(format!("{name}: {size} bytes"));
            }
            _ => match std::fs::read(path) {
                Ok(bytes) => read.files.push((name, bytes)),
                Err(e) => read.refused.push(format!("{name}: {e}")),
            },
        }
    }
    read
}

/// The endings of files the system's programs only show or play (#267):
/// documents without macros, pictures, sound, video and a `.zip`, whose
/// opening lists what it holds. Any other, an `.exe`, a script, a
/// shortcut, a web page or a picture that runs script (`.svg`) among
/// them, could run a program and is asked about first.
const SAFE_ENDINGS: &[&str] = &[
    "pdf", "txt", "md", "markdown", "csv", "odt", "ods", "odp", "docx", "xlsx", "pptx", "epub",
    "jpg", "jpeg", "png", "gif", "webp", "heic", "heif", "avif", "bmp", "tif", "tiff", "mp3",
    "m4a", "aac", "wav", "ogg", "oga", "opus", "flac", "mp4", "m4v", "mov", "webm", "mkv", "avi",
    "zip",
];

/// The ending of the file `name` as its copy to open gets it: what
/// follows its last dot, in lower case, when that is one to eight ASCII
/// letters and digits; none otherwise, as for `a.exe.`, `a.exe ` or a
/// name without a dot.
pub fn ending(name: &str) -> Option<String> {
    let (_, after) = name.rsplit_once('.')?;
    let fits = (1..=8).contains(&after.len()) && after.bytes().all(|b| b.is_ascii_alphanumeric());
    fits.then(|| after.to_ascii_lowercase())
}

/// Whether the file `name` opens without a question: its ending is one
/// of the [`SAFE_ENDINGS`]. Its media type does not count, as the
/// system picks the program by the ending its copy gets.
pub fn opens_safely(name: &str) -> bool {
    ending(name).is_some_and(|e| SAFE_ENDINGS.contains(&e.as_str()))
}

/// The name of the copy of the file `hash` named `name` that the
/// system's program opens: made of the hash's first sixteen hex digits
/// and the file's [`ending`], so no part of a name another person gave
/// reaches the system but that ending.
pub fn copy_name(hash: &str, name: &str) -> String {
    let stem: String = hash
        .chars()
        .filter(char::is_ascii_hexdigit)
        .take(16)
        .collect();
    let stem = if stem.is_empty() { "file".into() } else { stem };
    match ending(name) {
        Some(ending) => format!("{stem}.{ending}"),
        None => stem,
    }
}

/// The name `file` is proposed to be saved under (obf-1401): its own; the
/// word for an Attachment with the ending its media type says when it has
/// none.
pub fn save_name(t: &L10n, file: &Attachment) -> String {
    if !file.name.is_empty() {
        return file.name.clone();
    }
    match type_ending(file) {
        Some(ending) => format!("{}.{ending}", t.attachment()),
        None => t.attachment().to_string(),
    }
}

/// The ending of `file` by its kind, else its media type, for one without
/// a name; none for a type not known.
pub fn type_ending(file: &Attachment) -> Option<&'static str> {
    let ending = match (file.kind(), file.media_type.as_str()) {
        (FileKind::Pdf, _) => "pdf",
        (FileKind::Docx, _) => "docx",
        (FileKind::Xlsx, _) => "xlsx",
        (FileKind::Odt, _) => "odt",
        (FileKind::Ods, _) => "ods",
        (FileKind::Text, "text/markdown") => "md",
        (FileKind::Text, "text/csv") => "csv",
        (FileKind::Text, "text/tab-separated-values") => "tsv",
        (FileKind::Text, _) => "txt",
        (FileKind::Other, "image/jpeg") => "jpg",
        (FileKind::Other, "image/png") => "png",
        (FileKind::Other, "application/zip") => "zip",
        // A Mail's invitation often has no name (obf-1407).
        (FileKind::Other, "text/calendar") => "ics",
        (FileKind::Other, "text/vcard" | "text/x-vcard" | "text/directory") => "vcf",
        (FileKind::Other, _) => return None,
    };
    Some(ending)
}

/// The icon of a file of `kind`, as on the phone: a PDF, a text
/// document, a table, plain text or Markdown, any other file.
pub fn icon(kind: FileKind) -> char {
    match kind {
        FileKind::Pdf => icons::FILE_PDF,
        FileKind::Docx | FileKind::Odt => icons::FILE_DOCUMENT,
        FileKind::Xlsx | FileKind::Ods => icons::FILE_TABLE,
        FileKind::Text => icons::FILE_TEXT,
        FileKind::Other => icons::FILE_OTHER,
    }
}

/// The words a file goes by: its name, else the word for an Attachment.
pub fn title<'a>(t: &'a L10n, file: &'a Attachment) -> &'a str {
    if file.name.is_empty() {
        t.attachment()
    } else {
        &file.name
    }
}

/// What a file's row says under its name: its size, and its pages when
/// they were counted.
pub fn facts(t: &L10n, file: &Attachment) -> String {
    let size = usize::try_from(file.size).unwrap_or(usize::MAX);
    let mut said = pack_view::size_text(t, size);
    if let Some(pages) = file.pages {
        said.push_str(" · ");
        said.push_str(&t.attachment_pages(i64::try_from(pages).unwrap_or(i64::MAX)));
    }
    said
}

/// How wide and tall the ⋮ of a file's row is.
const MORE: f32 = 24.0;

/// The same with Pictograms on (obf-1422), whose symbols are larger.
fn more_side(ui: &Ui) -> f32 {
    if crate::pictograms::on(ui.ctx()) {
        MORE * 1.5
    } else {
        MORE
    }
}

/// Where a file's row lies: its words, whose click opens it, and the ⋮
/// after them (obf-1401).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct RowAt {
    pub words: egui::Rect,
    pub more: egui::Rect,
}

/// The row of `file`: the icon of its kind, its name and, under it, its
/// size and pages, then room for its ⋮; `large` names it as a card's
/// title, for a Note made from the file alone. Where it lies, for
/// [`row_clicks`].
pub fn row(ui: &mut Ui, t: &L10n, file: &Attachment, large: bool) -> RowAt {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let accent = theme::tones(ui.visuals()).accent;
    let gap = ui.spacing().item_spacing.x;
    let side = more_side(ui);
    let drawn = ui.horizontal(|ui| {
        icons::show(
            ui,
            icon(file.kind()),
            if large { 32.0 } else { 26.0 },
            accent,
        );
        ui.vertical(|ui| {
            // A long name leaves the ⋮ its room.
            ui.set_max_width((ui.available_width() - side - gap).max(0.0));
            ui.spacing_mut().item_spacing.y = 2.0;
            let size = if large { 18.0 } else { 15.0 };
            // Its name with the places a search found in it (obf-1047).
            let (name, current) =
                crate::find_marks::said_text(ui, title(t, file), (Some(size), text));
            let shown = ui.add(egui::Label::new(name).truncate());
            if current && let Some(marks) = crate::find_marks::marks(ui.ctx()) {
                crate::find_marks::reveal(ui, &marks, shown.rect);
            }
            ui.label(RichText::new(facts(t, file)).size(12.0).color(weak));
        });
        ui.allocate_exact_size(egui::vec2(side, side), Sense::hover())
            .0
    });
    let (all, room) = (drawn.response.rect, drawn.inner);
    RowAt {
        words: all.with_max_x(room.left() - gap),
        more: egui::Rect::from_center_size(
            egui::pos2(room.center().x, all.center().y),
            egui::vec2(side, side),
        ),
    }
}

/// What can be done with a file from its row (obf-1401).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FileAct {
    /// "Open", and a click on the row: opening it with the system's
    /// program.
    Open,
    /// "Save as…": a copy of it where the user says.
    SaveAs,
    /// "Import…": what [`imports_as`] says it holds (obf-1405).
    Import,
    /// "Move to another Note…": to the Note picked (obf-1404).
    MoveTo,
    /// "Make a Note of it": into a new Note of its own (obf-1404).
    MakeNote,
}

/// What an attached file can be imported as.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ImportAs {
    /// A vCard file: each of its cards a Person (obf-1405).
    People,
    /// A calendar file: each of its events to come a Note with a Reminder
    /// (obf-1407).
    Events,
}

/// What `file` can be imported as, by its type or its name's ending: a
/// vCard as the phone tells one shared to it, a calendar file as the core
/// does ([`is_calendar_file`]); `None` for any other file.
pub fn imports_as(file: &Attachment) -> Option<ImportAs> {
    let media_type = file.media_type.to_lowercase();
    let name = file.name.to_lowercase();
    let vcard = matches!(
        media_type.as_str(),
        "text/vcard" | "text/x-vcard" | "text/directory"
    ) || name.ends_with(".vcf")
        || name.ends_with(".vcard");
    if vcard {
        return Some(ImportAs::People);
    }
    is_calendar_file(&file.name, &file.media_type).then_some(ImportAs::Events)
}

/// Which entries a row's menu has beside Open and Save as….
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub struct RowMay {
    /// Import… (obf-1405, obf-1407).
    pub import: bool,
    /// Those that take the file off its Note (obf-1404).
    pub leave: bool,
}

/// The clicks on the row of `file` lying at `at`, as `id`: a click on its
/// words opens it, which a screen reader hears as "Open …"; its ⋮ and a
/// right-click offer every [`FileAct`] (obf-1401) that `may` allows, asked
/// while a menu is open. What was asked; a menu closes on its pick, also one
/// made with the keyboard.
pub fn row_clicks(
    ui: &mut Ui,
    t: &L10n,
    file: &Attachment,
    at: RowAt,
    id: Id,
    may: &dyn Fn() -> RowMay,
) -> Option<FileAct> {
    let said = t.open_file(title(t, file));
    let resp = ui.interact(at.words, id, Sense::click());
    resp.widget_info(|| WidgetInfo::labeled(Role::Button, true, &said));
    let resp = resp
        .on_hover_cursor(egui::CursorIcon::PointingHand)
        .on_hover_text(&said);
    let mut asked = resp.clicked().then_some(FileAct::Open);
    let more = more_button(ui, &t.attachment_menu(title(t, file)), at.more, id);
    let mut entries = |ui: &mut Ui| {
        let text = ui.visuals().text_color();
        let mut acts = vec![
            (FileAct::Open, icons::OPEN_IN_NEW, t.attachment_open()),
            (FileAct::SaveAs, icons::SAVE_FILE, t.attachment_save_as()),
        ];
        let may = may();
        if may.import {
            acts.push((FileAct::Import, icons::CONTACT_PAGE, t.attachment_import()));
        }
        if may.leave {
            acts.extend([
                (FileAct::MoveTo, icons::MOVE_FILE, t.attachment_move_to()),
                (FileAct::MakeNote, icons::NOTE_ADD, t.attachment_make_note()),
            ]);
        }
        for (act, icon, label) in acts {
            if menu_entry(ui, (icon, text), label).clicked() {
                asked = Some(act);
                ui.close();
            }
        }
    };
    egui::Popup::menu(&more).show(&mut entries);
    resp.context_menu(&mut entries);
    asked
}

/// The ⋮ named `label` at `rect` of the row clicked as `row`.
fn more_button(ui: &mut Ui, label: &str, rect: egui::Rect, row: Id) -> egui::Response {
    let resp = ui.interact(rect, row.with("more"), Sense::click());
    resp.widget_info(|| WidgetInfo::labeled(Role::Button, true, label));
    // Its Alt letter as a badge on the icon (obf-1303).
    crate::alt_keys::badged(ui, &resp, label);
    if ui.is_rect_visible(rect) {
        theme::icon_button_back(ui, &resp, rect);
        let weak = ui.visuals().weak_text_color();
        icons::paint(ui.painter(), rect.shrink(2.0), icons::MORE_VERT, weak);
    }
    resp.on_hover_text(label)
}

/// The files of a Note or Section on a card: each file's row; what was
/// read out of them is in the text (obf-1234). `large` names the one
/// file as the card's title, for a Note made from it alone. Each file
/// shown comes back with where its row lies, for its clicks.
pub fn card_files(
    ui: &mut Ui,
    t: &L10n,
    files: &[Attachment],
    large: bool,
) -> Vec<(Attachment, RowAt)> {
    files
        .iter()
        .map(|file| (file.clone(), row(ui, t, file, large)))
        .collect()
}

/// What was asked of a file in the Note dialog.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Asked {
    /// What its row's click or menu asked (obf-1401).
    Act(String, FileAct),
    /// Removing it; only the file goes (obf-1234).
    Remove(String),
    /// Reading its text again into the Note's text (obf-1234).
    Again(String),
}

/// The files of a Note or Section in the Note dialog: each file's row,
/// which opens it, with its ⋮, and under it what `offers` gives for it by hash,
/// "Read the text again" and "Remove Attachment". What was read out of
/// them is in the text (obf-1234). `may` says of each file what
/// its menu may offer (obf-1404, obf-1405). What was asked comes back.
pub fn editor_files(
    ui: &mut Ui,
    t: &L10n,
    files: &[Attachment],
    of: &str,
    offers: &dyn Fn(&str) -> Offers,
    may: &dyn Fn(&Attachment) -> RowMay,
) -> Option<Asked> {
    let mut asked = None;
    for file in files {
        let offered = offers(&file.hash);
        let at = row(ui, t, file, false);
        let id = Id::unique(("file", of, &file.hash));
        if let Some(act) = row_clicks(ui, t, file, at, id, &|| may(file)) {
            asked = Some(Asked::Act(file.hash.clone(), act));
        }
        if media_view::again_button(ui, t, offered, true) {
            asked = Some(Asked::Again(file.hash.clone()));
        }
        if offered.remove_file
            && theme::destructive(ui, true, icons::TRASH, t.remove_file_keep_text()).clicked()
        {
            asked = Some(Asked::Remove(file.hash.clone()));
        }
    }
    asked
}

#[cfg(test)]
mod tests;
