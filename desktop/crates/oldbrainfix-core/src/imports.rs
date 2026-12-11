//! Imports (ADR 0036), as the Dart core's `imports.dart`: Notes made
//! from the files of a folder, or from a Google Keep export, into a new
//! Area named after it, each dated by its file or its note, none of them
//! Nudged. The apps pick the folder or the export and read its files;
//! the core does the rest.

use std::collections::{HashMap, HashSet};

use chrono::{DateTime, SubsecRound, Utc};
use serde_json::Value;
use sha2::{Digest, Sha256};

use crate::checklists::{
    Checklists, NewLine, keys as checklist_keys, line_text, order, write_line,
};
use crate::entry::dart_iso;
use crate::error::{Error, Result};
use crate::import_formats::{self, ImportFormat};
use crate::logins::keys as login_keys;
use crate::note_kinds;
use crate::notes::keys as note_keys;
use crate::obsidian;
use crate::password_exports::{self, PasswordExport};
use crate::places::{Places, Stopping};
use crate::search::lower_case;
use crate::shopping_lists::ListOnAgenda;
use crate::store::{Store, utf16_cmp};
use crate::text_boxes;
use crate::text_format::{self, KNOWN, MARKDOWN, PLAIN, StoredText, VERSION};
use crate::text_tags;
use crate::transcript_prompts::dart_trim;

/// The largest file read; the apps need not read a larger one.
pub const MAX_FILE_BYTES: usize = 1 << 20;

/// The largest text kept, as stored with its format: a Backup reads an
/// entry of up to 1 MiB, its value escaped once more inside it.
pub const MAX_TEXT_BYTES: usize = 256 << 10;

/// The most text one Import keeps, as stored; the newest files are kept
/// first.
pub const MAX_TOTAL_BYTES: usize = 32 << 20;

/// The largest photo kept; the apps need not read a larger one.
pub const MAX_PHOTO_BYTES: usize = 16 << 20;

/// The largest password export read (obf-1199); the apps need not read
/// a larger one.
pub const MAX_PASSWORD_BYTES: usize = 16 << 20;

/// The fields an Import keeps of where its Notes came from (obf-1078,
/// ADR 0036), as the Dart core's `ImportKeys`, so the same source
/// imported again adds only what is missing.
pub mod keys {
    /// On a Note an Import made: the path of its file inside what was
    /// imported, its folders apart by `/`.
    pub const SOURCE: &str = "source";
    /// On a Note an Import made: the Area that Import made, which names
    /// the Import.
    pub const IMPORT_AREA: &str = "importArea";
    /// On the Area an Import made: what was imported
    /// ([`super::source_id`]).
    pub const IMPORT_SOURCE: &str = "importSource";
}

/// What an Import reads: a folder, a Google Keep export, or a Markdown
/// file with the files it links to (obf-1056). Part of the identity of
/// its source ([`source_id`]).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ImportSourceKind {
    Folder,
    Keep,
    Markdown,
}

impl ImportSourceKind {
    /// Its name in the identity of a source, as the Dart core's
    /// `ImportSourceKind.name`.
    pub fn name(self) -> &'static str {
        match self {
            ImportSourceKind::Folder => "folder",
            ImportSourceKind::Keep => "keep",
            ImportSourceKind::Markdown => "markdown",
        }
    }
}

/// An earlier Import of a source, which a new one may fill in: the Area
/// it made, by `area_id` and `area_name`, when it was made, and how many
/// of the paths asked about its Notes hold already.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct EarlierImport {
    pub area_id: String,
    pub area_name: String,
    pub at: DateTime<Utc>,
    pub held: usize,
}

/// The identity of what an Import of `kind` reads, as the Area it made
/// keeps it ([`keys::IMPORT_SOURCE`]): the SHA-256 in lower case hex of
/// the kind's name, a line break and `from`, where the app picked it (the
/// folder's, the zip's or the file's path, or the system's lasting
/// address of it), so no path lies in the log as written.
pub fn source_id(kind: ImportSourceKind, from: &str) -> String {
    hex::encode(Sha256::digest(format!("{}\n{from}", kind.name())))
}

/// Where a Note an Import made came from: the `path` of its file inside
/// what was imported and the Area that Import made, `area_id`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ImportedFrom {
    pub path: String,
    pub area_id: String,
}

/// Where an Import writes its Notes: the Area of the earlier Import it
/// fills in, with the paths that Import's Notes came from, or `None` and
/// nothing for a new Area.
type Target = (Option<String>, HashSet<String>);

/// One file handed to an Import: its name, when it was last changed
/// (`None` when the app cannot tell) and its bytes.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ImportFile {
    /// The file's name; a path's folders before the last `/` or `\` are
    /// left out.
    pub name: String,
    pub modified: Option<DateTime<Utc>>,
    pub bytes: Vec<u8>,
}

/// One Line of a Checklist an Import makes: its `text`, and when it was
/// `checked`, `None` while it is not.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ImportedLine {
    pub text: String,
    pub checked: Option<DateTime<Utc>>,
}

/// The fields of a Login an Import makes (obf-1199, ADR 0064), as its
/// Note holds them ([`login_keys`]): each `None` for none, the
/// `addresses` in their order.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct ImportedLogin {
    pub username: Option<String>,
    pub password: Option<String>,
    pub addresses: Vec<String>,
    pub one_time_code: Option<String>,
}

impl ImportedLogin {
    /// Its fields by their keys, in the order they are written.
    fn fields(&self) -> [(&'static str, Option<String>); 4] {
        [
            (login_keys::USERNAME, self.username.clone()),
            (login_keys::PASSWORD, self.password.clone()),
            (
                login_keys::ADDRESSES,
                (!self.addresses.is_empty()).then(|| self.addresses.join("\n")),
            ),
            (login_keys::ONE_TIME_CODE, self.one_time_code.clone()),
        ]
    }
}

/// One Note an Import makes: its `text` in its `format`, when it was
/// `captured`, and the `name` of what it came from, which orders Notes
/// of the same date. With `lines` it is a Checklist of them, an empty
/// one too; with `login` a Login of those fields (obf-1199); it holds
/// the `photos`, as their bytes. Its `path` inside what was imported,
/// when it has one, is kept on it ([`keys`]).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ImportedNote {
    pub name: String,
    pub text: String,
    pub format: String,
    pub captured: DateTime<Utc>,
    pub lines: Option<Vec<ImportedLine>>,
    pub login: Option<ImportedLogin>,
    pub photos: Vec<Vec<u8>>,
    pub path: Option<String>,
}

/// What an Import made, for the apps to announce.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct ImportSummary {
    /// The new Area the Notes landed in; `None` when there was nothing
    /// to import and no Area was made.
    pub area_id: Option<String>,
    /// How many Notes were made.
    pub notes: usize,
    /// Files skipped as no text: another kind of file, a hidden one, one
    /// holding a zero byte, or one with nothing in it or its name.
    pub not_text: usize,
    /// Files skipped as too large ([`MAX_FILE_BYTES`],
    /// [`MAX_TEXT_BYTES`], [`MAX_TOTAL_BYTES`], [`MAX_PHOTO_BYTES`]).
    pub too_large: usize,
    /// How many of the `notes` are Checklists.
    pub checklists: usize,
    /// How many photos the `notes` hold.
    pub photos: usize,
    /// Notes skipped as in the trash of the app they came from.
    pub trashed: usize,
    /// Files a note names that are not among those handed over.
    pub missing: usize,
    /// Files a note names that are no photo, such as a voice recording.
    pub not_photo: usize,
    /// How many Notes it was to write, when it was stopped before all of
    /// them were in (obf-1078): the `notes` written stay, the others are
    /// not made. `None` when it was not stopped.
    pub stopped: Option<usize>,
    /// Files and notes left out of an Import that filled in an earlier
    /// one (obf-1078), as that one made a Note of their path already; not
    /// counted among the [`ImportSummary::skipped`].
    pub already: usize,
    /// Which password export an Import of passwords read (obf-1199);
    /// `None` for any other Import, and for a file that is none.
    pub password_export: Option<PasswordExport>,
    /// Rows of a password export skipped as they hold neither a password
    /// nor an address (obf-1199).
    pub no_secret: usize,
    /// Rows of a password export skipped as they are no Login (obf-1199):
    /// Bitwarden's notes, and rows whose username, password or one-time
    /// code runs over several lines.
    pub not_login: usize,
    /// Files skipped as no password export known here (obf-1199): their
    /// first row names the columns of none.
    pub not_passwords: usize,
    /// Persons already there that an Import of People gave new values
    /// instead of making them again (obf-1270).
    pub updated: usize,
}

impl ImportSummary {
    /// How many files, notes and rows were skipped.
    pub fn skipped(&self) -> usize {
        self.not_text
            .saturating_add(self.too_large)
            .saturating_add(self.trashed)
            .saturating_add(self.missing)
            .saturating_add(self.not_photo)
            .saturating_add(self.no_secret)
            .saturating_add(self.not_login)
            .saturating_add(self.not_passwords)
    }
}

/// How far an Import is (obf-1061): `written` of the `of` Notes it
/// writes are in, told before the first and after each.
pub type ImportProgress<'a> = &'a dyn Fn(usize, usize);

/// Imports into one store.
pub struct Imports<'a> {
    store: &'a Store,
    progress: Option<ImportProgress<'a>>,
    stop: Option<Stopping<'a>>,
    from: Option<&'a str>,
    fill_in: Option<&'a str>,
}

impl<'a> Imports<'a> {
    pub fn new(store: &'a Store) -> Imports<'a> {
        Imports {
            store,
            progress: None,
            stop: None,
            from: None,
            fill_in: None,
        }
    }

    /// These Imports, of what the app picked at `from`, as the Dart
    /// core's `from:`: the Area an Import makes keeps it
    /// ([`source_id`]).
    pub fn from_source(self, from: &'a str) -> Imports<'a> {
        Imports {
            from: Some(from),
            ..self
        }
    }

    /// These Imports, filling in the earlier Import of the same source
    /// that made the Area `area_id` ([`Imports::earlier`]), as the Dart
    /// core's `fillIn:` (obf-1078): only what no Note of that Import came
    /// from is made, into that Area. One the rule of
    /// [`Imports::earlier`] does not take, or one without
    /// [`Imports::from_source`], makes a new Area for everything.
    pub fn filling_in(self, area_id: &'a str) -> Imports<'a> {
        Imports {
            fill_in: Some(area_id),
            ..self
        }
    }

    /// The earlier Import of `kind` from `from` that a new one may fill
    /// in (obf-1078), as the Dart core's `earlier`: of the Areas an Import
    /// of it made that are still there and may be written in, as one of
    /// the user's own Devices wrote it, the newest whose Notes came from
    /// any of `paths`, the paths inside the source the app lists, before
    /// any file is read; `None` when there is none. A name alone matches
    /// nothing: neither the Area's nor a file's.
    pub fn earlier<I>(
        &self,
        kind: ImportSourceKind,
        from: &str,
        paths: I,
    ) -> Result<Option<EarlierImport>>
    where
        I: IntoIterator,
        I::Item: AsRef<str>,
    {
        let source = source_id(kind, from);
        let wanted: HashSet<String> = paths.into_iter().map(|p| slashed(p.as_ref())).collect();
        let mut own = HashMap::new();
        let mut found: Option<EarlierImport> = None;
        for area_id in self.store.ever_with(keys::IMPORT_SOURCE, &source)? {
            let Some((area_name, at)) = self.import_of(&area_id, &source, &mut own)? else {
                continue;
            };
            let held = self
                .held(&area_id, &mut own)?
                .iter()
                .filter(|p| wanted.contains(*p))
                .count();
            if held == 0 {
                continue;
            }
            let newer = found.as_ref().is_none_or(|f| {
                at > f.at || (at == f.at && utf16_cmp(&area_id, &f.area_id).is_gt())
            });
            if newer {
                found = Some(EarlierImport {
                    area_id,
                    area_name,
                    at,
                    held,
                });
            }
        }
        Ok(found)
    }

    /// Where the Note `note_id` came from, as one of the user's own
    /// Devices wrote it, as the Dart core's `sourceOf`; `None` for a Note
    /// no Import made (obf-1078).
    pub fn source_of(&self, note_id: &str) -> Result<Option<ImportedFrom>> {
        let s = self.store;
        let logged = s.logged_history(note_id)?;
        let mut own = HashMap::new();
        let path = s.latest_by_own(&logged, keys::SOURCE, &mut own)?;
        let area = s.latest_by_own(&logged, keys::IMPORT_AREA, &mut own)?;
        Ok(path
            .zip(area)
            .map(|(path, area_id)| ImportedFrom { path, area_id }))
    }

    /// The name of the Area `area_id` and when an Import of `source` made
    /// it, as one of the user's own Devices wrote it, when it is there
    /// and this Device may write in it; else `None`. `own` remembers
    /// which Devices are the user's own.
    fn import_of(
        &self,
        area_id: &str,
        source: &str,
        own: &mut HashMap<String, bool>,
    ) -> Result<Option<(String, DateTime<Utc>)>> {
        let s = self.store;
        let Some(area) = Places::new(s).area_by_id(area_id)? else {
            return Ok(None);
        };
        if !s.may_write_in(area_id)? {
            return Ok(None);
        }
        let mut held: Option<crate::entry::Entry> = None;
        for e in s.logged_history(area_id)? {
            if e.field != keys::IMPORT_SOURCE || !s.written_by_own_in(&e.device, own)? {
                continue;
            }
            if held
                .as_ref()
                .is_none_or(|h| Store::latest_wins(&e, h).is_gt())
            {
                held = Some(e);
            }
        }
        Ok(held
            .filter(|e| e.value.as_deref() == Some(source))
            .map(|e| (area.name, e.date_at)))
    }

    /// The paths the Notes of the Import that made the Area `area_id`
    /// came from, as the user's own Devices wrote them: of every such
    /// Note, moved, in the trash or purged since as well. Read at once,
    /// not Note by Note.
    fn held(&self, area_id: &str, own: &mut HashMap<String, bool>) -> Result<HashSet<String>> {
        let s = self.store;
        let ever = s.ever_with(keys::IMPORT_AREA, area_id)?;
        let logged = s.logged_fields_of(
            ever.iter().map(String::as_str),
            &[keys::IMPORT_AREA, keys::SOURCE],
        )?;
        let mut paths = HashSet::new();
        for entries in logged.values() {
            if s.latest_by_own(entries, keys::IMPORT_AREA, own)?.as_deref() != Some(area_id) {
                continue;
            }
            if let Some(path) = s.latest_by_own(entries, keys::SOURCE, own)? {
                paths.insert(path);
            }
        }
        Ok(paths)
    }

    /// Where an Import of `kind` writes: the Area [`Imports::filling_in`]
    /// names, when [`Imports::earlier`] would take it for what
    /// [`Imports::from_source`] names, with the paths its Notes came
    /// from; else a new Area.
    fn target(&self, kind: Option<ImportSourceKind>) -> Result<Target> {
        let (Some(kind), Some(from), Some(area_id)) = (kind, self.from, self.fill_in) else {
            return Ok((None, HashSet::new()));
        };
        let mut own = HashMap::new();
        if self
            .import_of(area_id, &source_id(kind, from), &mut own)?
            .is_none()
        {
            return Ok((None, HashSet::new()));
        }
        let held = self.held(area_id, &mut own)?;
        Ok((Some(area_id.to_string()), held))
    }

    /// These Imports, `progress` hearing how far the writing is, as the
    /// Dart core's `progress:`.
    pub fn reporting(self, progress: ImportProgress<'a>) -> Imports<'a> {
        Imports {
            progress: Some(progress),
            ..self
        }
    }

    /// These Imports, asking `stop` before each Note they write
    /// (obf-1078): once it says so, the Notes written stay and the
    /// summary says how many were to be ([`ImportSummary::stopped`]).
    pub fn stopping(self, stop: Stopping<'a>) -> Imports<'a> {
        Imports {
            stop: Some(stop),
            ..self
        }
    }

    /// Whether the hook, when there is one, says to stop.
    fn stop_asked(&self) -> bool {
        self.stop.is_some_and(|stop| stop())
    }

    /// Tells the hook, when there is one, that `written` of `of` are in.
    fn tell(&self, written: usize, of: usize) {
        if let Some(progress) = self.progress {
            progress(written, of);
        }
    }

    /// Makes one Note of each Markdown (`.md`, `.markdown`), text
    /// (`.txt`), AsciiDoc (`.adoc`, `.asciidoc`, `.asc`), Org (`.org`),
    /// reStructuredText (`.rst`) and HTML (`.html`, `.htm`) file of
    /// `files` in a new Area named `area_name`, as [`Imports::notes`]
    /// writes them; any other file is skipped and counted. A Markdown
    /// file's Note is formatted, its Markdown as written; a text file's
    /// is plain; the others' are formatted, read into the Markdown subset
    /// ([`import_formats`]). A Note is dated by its file's modification
    /// time, and by now when that is unknown or later. Each Note keeps its
    /// file's path ([`keys`]); the Area keeps the folder
    /// [`Imports::from_source`] names; [`Imports::filling_in`] fills in an
    /// earlier Import of it (obf-1078).
    pub fn folder(&self, area_name: &str, files: &[ImportFile]) -> Result<ImportSummary> {
        let name = area(area_name)?;
        let now = self.store.now();
        let mut made = Vec::new();
        let (mut not_text, mut too_large) = (0_usize, 0_usize);
        for file in files {
            let base = base(&file.name);
            let document = document_of(base);
            let Some((stem, format)) = document
                .map(|(stem, _)| (stem, MARKDOWN))
                .or_else(|| format_of(base))
            else {
                not_text = not_text.saturating_add(1);
                continue;
            };
            if file.bytes.len() > MAX_FILE_BYTES {
                too_large = too_large.saturating_add(1);
                continue;
            }
            let Some(read) = decode(&file.bytes) else {
                not_text = not_text.saturating_add(1);
                continue;
            };
            let text = match document {
                // A page's own title stands under the file's name, unless
                // the text begins with it, as the name does.
                Some((_, kind)) => {
                    let page = import_formats::read(kind, &read);
                    titled(stem, &titled(&page.title, &page.text, format), format)
                }
                None => titled(stem, &read, format),
            };
            if text.is_empty() {
                not_text = not_text.saturating_add(1);
                continue;
            }
            let at = match file.modified.map(|at| at.trunc_subsecs(6)) {
                Some(at) if at > DateTime::UNIX_EPOCH && at <= now => at,
                _ => now,
            };
            made.push(ImportedNote {
                name: base.to_string(),
                text,
                format: format.to_string(),
                captured: at,
                lines: None,
                login: None,
                photos: Vec::new(),
                path: Some(slashed(&file.name)),
            });
        }
        let skipped = ImportSummary {
            not_text,
            too_large,
            ..ImportSummary::default()
        };
        self.write(name, &made, &skipped, Some(ImportSourceKind::Folder))
    }

    /// Makes one Note of each Markdown file of `files` in a new Area
    /// named `area_name`, as [`Imports::folder`] makes it (obf-1056): the
    /// file opened in the desktop's viewer and the files it links to, by
    /// their paths in the folder their links are found in
    /// ([`crate::obsidian`]). A wiki link to another of them becomes an
    /// app link to its Note, `[[Name|label]]` showing its label; one to
    /// a file not among them, or skipped, stays as written. A picture it
    /// embeds, `![[picture.png]]` or `![alt](picture.png)`, that is among
    /// `pictures`, by its path there, becomes a photo of the Note, the
    /// embed left out of its text; one larger than [`MAX_PHOTO_BYTES`] is
    /// counted as too large and stays as written. Any other file of
    /// `files` is skipped and counted. Filling in an earlier Import of the
    /// same file ([`Imports::filling_in`]), a link to a file that Import
    /// made a Note of stays as written too.
    pub fn linked(
        &self,
        area_name: &str,
        files: &[ImportFile],
        pictures: &[ImportFile],
    ) -> Result<ImportSummary> {
        let name = area(area_name)?;
        let now = self.store.now();
        let mut skipped = ImportSummary::default();
        let picture_paths: Vec<String> = pictures.iter().map(|p| slashed(&p.name)).collect();
        let mut read: Vec<LinkedRead> = Vec::new();
        for file in files {
            let path = slashed(&file.name);
            let base = base(&path);
            let Some((stem, MARKDOWN)) = format_of(base) else {
                skipped.not_text = skipped.not_text.saturating_add(1);
                continue;
            };
            if file.bytes.len() > MAX_FILE_BYTES {
                skipped.too_large = skipped.too_large.saturating_add(1);
                continue;
            }
            let Some(text) = decode(&file.bytes) else {
                skipped.not_text = skipped.not_text.saturating_add(1);
                continue;
            };
            let (text, photos, large) = taken_pictures(&text, &path, pictures, &picture_paths);
            skipped.too_large = skipped.too_large.saturating_add(large);
            let at = match file.modified.map(|at| at.trunc_subsecs(6)) {
                Some(at) if at > DateTime::UNIX_EPOCH && at <= now => at,
                _ => now,
            };
            read.push((path.clone(), stem.to_string(), text, at, photos));
        }
        let paths: Vec<String> = read.iter().map(|r| r.0.clone()).collect();
        let ids = read
            .iter()
            .map(|_| Ok(format!("note:{}", self.store.new_id()?)))
            .collect::<Result<Vec<String>>>()?;
        // Links only to the Notes kept: those dropped as too large are
        // left as written, and the rest is linked anew without them.
        let target = self.target(Some(ImportSourceKind::Markdown))?;
        let mut linkable = vec![true; read.len()];
        loop {
            let notes: Vec<ImportedNote> = read
                .iter()
                .map(|(path, stem, text, at, photos)| {
                    let linked = with_links(text, (&paths, &linkable, &ids));
                    let text = titled(stem, &linked, MARKDOWN);
                    ImportedNote {
                        name: base(path).to_string(),
                        text,
                        format: MARKDOWN.to_string(),
                        captured: *at,
                        lines: None,
                        login: None,
                        photos: photos.clone(),
                        path: Some(path.clone()),
                    }
                })
                .collect();
            let (kept, _, _) = kept(&notes, &target.1);
            // Only ever fewer, so this ends: once every Note linked to is
            // kept, the texts are written as they are.
            let now_linkable: Vec<bool> = linkable
                .iter()
                .enumerate()
                .map(|(i, &l)| l && kept.iter().any(|(k, _)| *k == i))
                .collect();
            // Every file has a name, so no Note is empty.
            if now_linkable == linkable {
                return self.write_as(
                    name,
                    &notes,
                    &skipped,
                    &ids,
                    &target,
                    Some(ImportSourceKind::Markdown),
                );
            }
            linkable = now_linkable;
        }
    }

    /// Writes `notes` into a new Area named `area_name`, oldest first,
    /// filed there so none of them is Unsorted or Nudged, each captured
    /// and dated when it says, with its photos and, for a Checklist, its
    /// Lines, checked when they say. An Area of that name already there gets a
    /// new one beside it, named with a number after it. A text larger
    /// than [`MAX_TEXT_BYTES`], and the oldest beyond
    /// [`MAX_TOTAL_BYTES`], are skipped as too large, counted on top of
    /// `not_text` and `too_large`; with nothing left, no Area is made.
    /// The Area and each Note are a transaction of their own, so another
    /// connection to the database, such as the window's while the Import
    /// runs beside it (obf-1061), waits at most for one Note; the hook of
    /// [`Imports::reporting`] hears how many are in.
    pub fn notes(
        &self,
        area_name: &str,
        notes: &[ImportedNote],
        not_text: usize,
        too_large: usize,
    ) -> Result<ImportSummary> {
        let skipped = ImportSummary {
            not_text,
            too_large,
            ..ImportSummary::default()
        };
        self.write(area_name, notes, &skipped, None)
    }

    /// `notes` with the files and notes `skipped` before them counted,
    /// of an Import of `kind`: the new Area keeps what
    /// [`Imports::from_source`] names ([`source_id`]). Filling in
    /// ([`Imports::filling_in`]) an earlier Import of it as
    /// [`Imports::earlier`] takes it (there, writable, and written so by
    /// one of the user's own Devices), they go into its Area instead, but
    /// for those whose path a Note of that Import came from already,
    /// counted as [`ImportSummary::already`]; with any other, as with
    /// none, a new Area is made for every Note.
    fn write(
        &self,
        area_name: &str,
        notes: &[ImportedNote],
        skipped: &ImportSummary,
        kind: Option<ImportSourceKind>,
    ) -> Result<ImportSummary> {
        let target = self.target(kind)?;
        self.write_as(area_name, notes, skipped, &[], &target, kind)
    }

    /// As [`Imports::write`] into `target`, each note getting the id
    /// `ids` holds at its place, a new one where it holds none
    /// (obf-1056).
    fn write_as(
        &self,
        area_name: &str,
        notes: &[ImportedNote],
        skipped: &ImportSummary,
        ids: &[String],
        (into, held): &Target,
        kind: Option<ImportSourceKind>,
    ) -> Result<ImportSummary> {
        let name = area(area_name)?;
        if let Some(note) = notes.iter().find(|n| !KNOWN.contains(&n.format.as_str())) {
            return Err(Error::Invalid(format!(
                "not a format known here: {}",
                note.format
            )));
        }
        let (kept, large, already) = kept(notes, held);
        let summary = ImportSummary {
            area_id: None,
            notes: 0,
            too_large: skipped.too_large.saturating_add(large),
            checklists: 0,
            photos: 0,
            already,
            ..skipped.clone()
        };
        if kept.is_empty() {
            return Ok(summary);
        }
        // Stopped before anything was written: no Area either.
        if self.stop_asked() {
            return Ok(ImportSummary {
                stopped: Some(kept.len()),
                ..summary
            });
        }
        let kept: Vec<(&ImportedNote, DateTime<Utc>, Option<&String>)> = kept
            .into_iter()
            .filter_map(|(i, at)| Some((notes.get(i)?, at, ids.get(i))))
            .collect();
        let s = self.store;
        // The bytes are kept before the log names them, each photo once.
        let mut hashes = Vec::new();
        for (note, _, _) in &kept {
            let mut held: Vec<String> = Vec::new();
            for bytes in &note.photos {
                let hash = s.put_photo(bytes)?;
                if !held.contains(&hash) {
                    held.push(hash);
                }
            }
            hashes.push(held);
        }
        let area_id = match into {
            Some(area_id) => area_id.clone(),
            None => s.batch(|| {
                let places = Places::new(s);
                let id = places.add_area(&places.free_area_name(name)?)?.id;
                if let (Some(kind), Some(from)) = (kind, self.from) {
                    s.append(&id, keys::IMPORT_SOURCE, Some(&source_id(kind, from)), None)?;
                }
                Ok(id)
            })?,
        };
        self.tell(0, kept.len());
        let mut written = kept.len();
        for (i, ((note, at, given), photos)) in kept.iter().zip(&hashes).enumerate() {
            if self.stop_asked() {
                written = i;
                break;
            }
            s.batch(|| {
                let id = match given {
                    Some(id) => (*id).clone(),
                    None => format!("note:{}", s.new_id()?),
                };
                let date = Some(*at);
                s.append(&id, note_keys::TYPE, Some(note_keys::TYPE_NOTE), date)?;
                s.append(&id, note_keys::CAPTURED, Some(&dart_iso(*at)), date)?;
                let boxed = text_boxes::convert(&note.text, &note.format, || s.new_id())?;
                let text = StoredText::of(&note.format, &boxed, VERSION).encode();
                s.append(&id, note_keys::TEXT, Some(&text), date)?;
                s.append(&id, note_keys::PLACE, Some(&area_id), date)?;
                if let Some(path) = &note.path {
                    s.append(&id, keys::IMPORT_AREA, Some(&area_id), date)?;
                    s.append(&id, keys::SOURCE, Some(path), date)?;
                }
                for hash in photos {
                    s.append(&id, &note_keys::photo(hash), Some(note_keys::ADDED), date)?;
                }
                if let Some(lines) = &note.lines {
                    self.write_lines(&id, lines, *at)?;
                }
                match &note.login {
                    Some(login) => self.write_login(&id, login, *at),
                    None => Ok(()),
                }
            })?;
            self.tell(i.saturating_add(1), kept.len());
        }
        let made = kept.get(..written).unwrap_or_default();
        Ok(ImportSummary {
            area_id: Some(area_id),
            notes: written,
            checklists: made.iter().filter(|(n, _, _)| n.lines.is_some()).count(),
            photos: hashes.iter().take(written).map(Vec::len).sum(),
            stopped: (written < kept.len()).then_some(kept.len()),
            ..summary
        })
    }

    /// Makes the new Note `note_id` a Checklist of `lines`, not spawned,
    /// as a Sent Item does, since it is filed already: each Line written
    /// at `at`, its check, when it has one, when it says but not before.
    /// Lines with no text are left out. It starts off today's Agenda for
    /// this person, so an Import of many lists does not fill it.
    fn write_lines(&self, note_id: &str, lines: &[ImportedLine], at: DateTime<Utc>) -> Result<()> {
        let s = self.store;
        let making = s.new_id()?;
        let kind = checklist_keys::kind_of(&making);
        s.append(note_id, checklist_keys::KIND, Some(&kind), Some(at))?;
        let mut key = String::new();
        for line in lines {
            if dart_trim(&line.text).is_empty() {
                continue;
            }
            key = order::after(&key);
            let text = line_text(&line.text)?;
            let new = NewLine {
                text: &text,
                order: &key,
                indent: false,
                checked: false,
                received: None,
                at: Some(at),
            };
            let id = write_line(s, note_id, &making, &new)?;
            if let Some(checked) = line.checked {
                let on = checked.trunc_subsecs(6).max(at);
                s.append(&id, checklist_keys::CHECKED, Some(&dart_iso(on)), Some(on))?;
            }
        }
        Checklists::new(s).set_on_agenda(note_id, ListOnAgenda::Off)
    }

    /// Makes the new Note `note_id` a Login of `login`'s fields (obf-1199),
    /// each written at `at`, the kind first, as [`crate::Logins::make`]
    /// writes them; a field without a value is not written.
    fn write_login(&self, note_id: &str, login: &ImportedLogin, at: DateTime<Utc>) -> Result<()> {
        let s = self.store;
        let kind = login_keys::kind_of(&s.new_id()?);
        s.append(note_id, checklist_keys::KIND, Some(&kind), Some(at))?;
        for (field, value) in login.fields() {
            if let Some(value) = value {
                s.append(note_id, field, Some(&value), Some(at))?;
            }
        }
        Ok(())
    }

    /// Makes one Login of each row of the CSV export of passwords `file`
    /// (obf-1199) in a new Area named `area_name`, as [`Imports::notes`]
    /// writes them, as the Dart core's `passwords`: the export of Chrome
    /// or Google Password Manager, Firefox, Apple Passwords, Bitwarden,
    /// KeePassXC or KeePass 2, known by its header row
    /// ([`password_exports::read`]). Its text is the row's name and
    /// description, plain; its username, password, addresses and one-time
    /// code are its fields, never in its text. Each is dated now, in the
    /// order of the rows. A file larger than [`MAX_PASSWORD_BYTES`] is
    /// skipped as too large, one holding a zero byte as no text, one whose
    /// header is no export's as [`ImportSummary::not_passwords`]; rows of
    /// another kind and rows without a password and an address are
    /// counted. Nothing of a row's values is in an error or what is said.
    pub fn passwords(&self, area_name: &str, file: &ImportFile) -> Result<ImportSummary> {
        let name = area(area_name)?;
        let now = self.store.now();
        if file.bytes.len() > MAX_PASSWORD_BYTES {
            return Ok(ImportSummary {
                too_large: 1,
                ..ImportSummary::default()
            });
        }
        let Some(text) = decode(&file.bytes) else {
            return Ok(ImportSummary {
                not_text: 1,
                ..ImportSummary::default()
            });
        };
        let Some(read) = password_exports::read(&text) else {
            return Ok(ImportSummary {
                not_passwords: 1,
                ..ImportSummary::default()
            });
        };
        let base = base(&file.name);
        let made: Vec<ImportedNote> = read
            .logins
            .into_iter()
            .map(|login| ImportedNote {
                name: base.to_string(),
                text: note_kinds::join(&login.name, &login.description),
                format: PLAIN.to_string(),
                captured: now,
                lines: None,
                login: Some(login.login),
                photos: Vec::new(),
                path: None,
            })
            .collect();
        let skipped = ImportSummary {
            password_export: Some(read.export),
            no_secret: read.no_secret,
            not_login: read.not_login,
            ..ImportSummary::default()
        };
        self.write(name, &made, &skipped, None)
    }

    /// Makes one Note of each note of a Google Keep export in a new Area
    /// named `area_name`, as [`Imports::notes`] writes them (ADR 0036).
    /// `entries` are the files of its Takeout, a zip's or a folder's, by
    /// their paths: each note's `.json`, which is all that is read of it,
    /// and the photos they name. When any of them lies in a folder named
    /// `Keep`, only those do. A note in Keep's trash is skipped; an
    /// archived one is made as any other. Its title is its first line,
    /// its labels are tags in a last line, a list is a Checklist with its
    /// Lines checked as in Keep, its photos are its photos. It is
    /// captured when Keep says it was made, and its checks are dated when
    /// it was last changed. Each Note keeps the path of its `.json`
    /// ([`keys`]); the Area keeps the zip or folder
    /// [`Imports::from_source`] names; [`Imports::filling_in`] fills in an
    /// earlier Import of it (obf-1078).
    pub fn keep(&self, area_name: &str, entries: &[ImportFile]) -> Result<ImportSummary> {
        let name = area(area_name)?;
        let now = self.store.now();
        let in_keep = entries.iter().any(|e| in_keep_folder(&e.name));
        let taken: Vec<&ImportFile> = entries
            .iter()
            .filter(|e| !in_keep || in_keep_folder(&e.name))
            .collect();
        let mut by_name: HashMap<&str, &ImportFile> = HashMap::new();
        for e in &taken {
            by_name.entry(base(&e.name)).or_insert(*e);
        }
        let mut made = Vec::new();
        let mut skipped = ImportSummary::default();
        for entry in taken {
            let file_name = base(&entry.name);
            if file_name.starts_with('.') || extension(file_name) != "json" {
                continue;
            }
            if entry.bytes.len() > MAX_FILE_BYTES {
                skipped.too_large = skipped.too_large.saturating_add(1);
                continue;
            }
            let Some(note) = keep_note(&entry.bytes) else {
                skipped.not_text = skipped.not_text.saturating_add(1);
                continue;
            };
            if note.get("isTrashed").and_then(Value::as_bool) == Some(true) {
                skipped.trashed = skipped.trashed.saturating_add(1);
                continue;
            }
            let created = usec(note.get("createdTimestampUsec"), now);
            let edited = usec(note.get("userEditedTimestampUsec"), now);
            let at = created.or(edited).unwrap_or(now);
            let checked_at = match edited {
                Some(edited) if edited >= at => edited,
                _ => at,
            };
            let body = titled(
                &string(note.get("title")),
                &string(note.get("textContent")),
                PLAIN,
            );
            let lines = match note.get("listContent") {
                Some(Value::Array(items)) => Some(
                    items
                        .iter()
                        .filter_map(|item| keep_line(item, checked_at))
                        .collect::<Vec<_>>(),
                ),
                _ => None,
            };
            let mut photos = Vec::new();
            if let Some(Value::Array(attachments)) = note.get("attachments") {
                for attachment in attachments {
                    let path = attachment
                        .get("filePath")
                        .and_then(Value::as_str)
                        .map_or("", base);
                    if !PHOTO_KINDS.contains(&extension(path).as_str()) {
                        if path.is_empty() {
                            skipped.missing = skipped.missing.saturating_add(1);
                        } else {
                            skipped.not_photo = skipped.not_photo.saturating_add(1);
                        }
                        continue;
                    }
                    let file = by_name
                        .get(path)
                        .or_else(|| other_jpeg(path).and_then(|other| by_name.get(other.as_str())));
                    match file {
                        None => skipped.missing = skipped.missing.saturating_add(1),
                        Some(f) if f.bytes.len() > MAX_PHOTO_BYTES => {
                            skipped.too_large = skipped.too_large.saturating_add(1)
                        }
                        Some(f) => photos.push(f.bytes.clone()),
                    }
                }
            }
            if body.is_empty() && lines.as_ref().is_none_or(Vec::is_empty) && photos.is_empty() {
                skipped.not_text = skipped.not_text.saturating_add(1);
                continue;
            }
            let tags = keep_tags(note.get("labels"), &body);
            let text = if tags.is_empty() {
                body
            } else if body.is_empty() {
                tags
            } else {
                format!("{body}\n{tags}")
            };
            made.push(ImportedNote {
                name: file_name.to_string(),
                text,
                format: PLAIN.to_string(),
                captured: at,
                lines,
                login: None,
                photos,
                path: Some(slashed(&entry.name)),
            });
        }
        self.write(name, &made, &skipped, Some(ImportSourceKind::Keep))
    }
}

/// The most bytes the import from Google Keep reads of the file at
/// `path`, an entry of a Takeout export: [`MAX_FILE_BYTES`] of a note's
/// `.json`, [`MAX_PHOTO_BYTES`] of a photo. `None` for any other file,
/// which it does not read; the apps need not hand it over. A file larger
/// than that may be handed over as that many bytes and one more, unread,
/// to be counted as too large.
pub fn keep_reads(path: &str) -> Option<usize> {
    let base = base(path);
    if base.starts_with('.') {
        return None;
    }
    let extension = extension(base);
    if extension == "json" {
        Some(MAX_FILE_BYTES)
    } else if PHOTO_KINDS.contains(&extension.as_str()) {
        Some(MAX_PHOTO_BYTES)
    } else {
        None
    }
}

/// The extensions of the photos a Keep note may hold, in lower case.
const PHOTO_KINDS: [&str; 5] = ["jpg", "jpeg", "png", "webp", "gif"];

/// Whether the file at `path` lies in a folder named `Keep`, in any case
/// of ASCII letters.
fn in_keep_folder(path: &str) -> bool {
    let folders: Vec<&str> = path.split(['/', '\\']).collect();
    folders
        .iter()
        .rev()
        .nth(1)
        .is_some_and(|folder| folder.eq_ignore_ascii_case("keep"))
}

/// The extension of the file `base` in lower case ASCII letters, empty
/// for none.
fn extension(base: &str) -> String {
    base.rsplit_once('.')
        .map(|(_, extension)| extension.to_ascii_lowercase())
        .unwrap_or_default()
}

/// `base` with `.jpg` for `.jpeg` and the other way round, as a Keep
/// export may name a photo by one and hold it by the other; `None` for
/// any other file.
fn other_jpeg(base: &str) -> Option<String> {
    let (stem, _) = base.rsplit_once('.')?;
    match extension(base).as_str() {
        "jpeg" => Some(format!("{stem}.jpg")),
        "jpg" => Some(format!("{stem}.jpeg")),
        _ => None,
    }
}

/// The note a Keep `.json` holds: an object with Keep's time of making
/// or of the last change as a whole number; `None` for anything else.
fn keep_note(bytes: &[u8]) -> Option<serde_json::Map<String, Value>> {
    // As the Dart core's decoder, which drops a byte order mark.
    let bytes = bytes.strip_prefix(&[0xef, 0xbb, 0xbf]).unwrap_or(bytes);
    let Ok(Value::Object(note)) = serde_json::from_slice::<Value>(bytes) else {
        return None;
    };
    let whole = |key: &str| note.get(key).and_then(Value::as_i64).is_some();
    (whole("createdTimestampUsec") || whole("userEditedTimestampUsec")).then_some(note)
}

/// The moment `value` says in microseconds since 1970, when it is a
/// whole number after 1970 and not later than `now`; else `None`.
fn usec(value: Option<&Value>, now: DateTime<Utc>) -> Option<DateTime<Utc>> {
    let micros = value?.as_i64()?;
    if micros <= 0 || micros > now.timestamp_micros() {
        return None;
    }
    DateTime::from_timestamp_micros(micros)
}

/// `value` with its line breaks as `\n` when it is text; else empty.
fn string(value: Option<&Value>) -> String {
    value
        .and_then(Value::as_str)
        .map(|text| text.replace("\r\n", "\n").replace('\r', "\n"))
        .unwrap_or_default()
}

/// The Line a Keep list's `item` is, checked at `checked_at` when Keep
/// says it is; `None` for one without text.
fn keep_line(item: &Value, checked_at: DateTime<Utc>) -> Option<ImportedLine> {
    let text = item.get("text")?.as_str()?;
    if dart_trim(text).is_empty() {
        return None;
    }
    let checked = item.get("isChecked").and_then(Value::as_bool) == Some(true);
    Some(ImportedLine {
        text: text.to_string(),
        checked: checked.then_some(checked_at),
    })
}

/// The tags of the Keep `labels` ([`text_tags::from_label`]) not in
/// `body` yet, each once whatever its case, in their order, apart by
/// spaces.
fn keep_tags(labels: Option<&Value>, body: &str) -> String {
    let Some(Value::Array(labels)) = labels else {
        return String::new();
    };
    let mut seen: HashSet<String> = text_tags::find(body).into_iter().map(|t| t.tag).collect();
    let mut tags = Vec::new();
    for label in labels {
        let Some(name) = label.get("name").and_then(Value::as_str) else {
            continue;
        };
        if let Some(tag) = text_tags::from_label(name)
            && seen.insert(lower_case(&tag))
        {
            tags.push(tag);
        }
    }
    tags.join(" ")
}

/// A Markdown file read for [`Imports::linked`]: its path, its name
/// without the ending, its text without the pictures taken, when it is
/// dated and its photos.
type LinkedRead = (String, String, String, DateTime<Utc>, Vec<Vec<u8>>);

/// `path` with its folders separated by `/`.
fn slashed(path: &str) -> String {
    path.replace('\\', "/")
}

/// `text`, of the file at `path`, without the pictures it embeds that are
/// among `pictures` (by their `paths`), with their bytes, each once; and
/// how many of them were too large to take, which stay as written.
fn taken_pictures(
    text: &str,
    path: &str,
    pictures: &[ImportFile],
    paths: &[String],
) -> (String, Vec<Vec<u8>>, usize) {
    let mut cuts: Vec<(usize, usize, usize)> = Vec::new();
    for link in obsidian::wiki_links(text).into_iter().filter(|l| l.embed) {
        if let Some(found) = obsidian::file_target(&link.target, path, paths) {
            cuts.push((link.start, link.end, found));
        }
    }
    for picture in obsidian::pictures(text) {
        if let Some(found) = obsidian::picture_target(&picture.path, path, paths) {
            cuts.push((picture.start, picture.end, found));
        }
    }
    cuts.sort_unstable();
    let mut out = String::with_capacity(text.len());
    let mut photos: Vec<Vec<u8>> = Vec::new();
    let mut taken: Vec<usize> = Vec::new();
    let mut large: usize = 0;
    let mut at = 0;
    for (start, end, found) in cuts {
        let Some(picture) = pictures.get(found) else {
            continue;
        };
        if start < at {
            continue;
        }
        if picture.bytes.len() > MAX_PHOTO_BYTES {
            large = large.saturating_add(1);
            continue;
        }
        out.push_str(text.get(at..start).unwrap_or_default());
        at = end;
        if !taken.contains(&found) {
            taken.push(found);
            photos.push(picture.bytes.clone());
        }
    }
    out.push_str(text.get(at..).unwrap_or_default());
    (out, photos, large)
}

/// `text` with each wiki link to one of the files at `paths` that is
/// `linkable` as a link to its Note, by its id in `ids`: `[shown](app
/// link)`. Embeds and links to any other file stay as written.
fn with_links(text: &str, (paths, linkable, ids): (&[String], &[bool], &[String])) -> String {
    let mut out = String::with_capacity(text.len());
    let mut at = 0;
    for link in obsidian::wiki_links(text) {
        if link.embed || link.target.is_empty() {
            continue;
        }
        let Some(found) = obsidian::note_target(&link.target, paths) else {
            continue;
        };
        let (Some(true), Some(id)) = (linkable.get(found).copied(), ids.get(found)) else {
            continue;
        };
        out.push_str(text.get(at..link.start).unwrap_or_default());
        let url = crate::app_link::AppLink::Note(id.clone()).url();
        out.push_str(&format!("[{}]({url})", label_escaped(&link.shown())));
        at = link.end;
    }
    out.push_str(text.get(at..).unwrap_or_default());
    out
}

/// `label` as a link's words that read as written: a `\\` before each
/// mark that could end the link or start a format in it.
fn label_escaped(label: &str) -> String {
    let mut out = String::with_capacity(label.len());
    for c in label.chars() {
        if matches!(c, '\\' | '[' | ']' | '*' | '_' | '~' | '`') {
            out.push('\\');
        }
        out.push(c);
    }
    out
}

/// Which of `notes` an Import keeps, oldest first, by their places in
/// `notes`, each with when it was captured; and how many it skips as too
/// large: a text larger than [`MAX_TEXT_BYTES`], and the oldest beyond
/// [`MAX_TOTAL_BYTES`]; and how many it leaves out before that, as their
/// path is among the paths `held` already (obf-1078).
fn kept(
    notes: &[ImportedNote],
    held: &HashSet<String>,
) -> (Vec<(usize, DateTime<Utc>)>, usize, usize) {
    let mut already: usize = 0;
    let mut order: Vec<(usize, &ImportedNote, DateTime<Utc>)> = Vec::new();
    for (i, n) in notes.iter().enumerate() {
        if n.path.as_ref().is_some_and(|p| held.contains(p)) {
            already = already.saturating_add(1);
        } else {
            order.push((i, n, n.captured.trunc_subsecs(6)));
        }
    }
    order.sort_by(|a, b| (a.2, &a.1.name, a.0).cmp(&(b.2, &b.1.name, b.0)));
    let mut kept = Vec::new();
    let mut large: usize = 0;
    let mut total: usize = 0;
    for (i, note, at) in order.iter().rev() {
        let mut size = StoredText::of(&note.format, &note.text, VERSION)
            .encode()
            .len();
        for line in note.lines.iter().flatten() {
            size = size.saturating_add(StoredText::plain(&line.text).encode().len());
        }
        for (_, value) in note.login.iter().flat_map(ImportedLogin::fields) {
            size = size.saturating_add(value.map_or(0, |v| v.len()));
        }
        if size > MAX_TEXT_BYTES || total.saturating_add(size) > MAX_TOTAL_BYTES {
            large = large.saturating_add(1);
            continue;
        }
        total = total.saturating_add(size);
        kept.push((*i, *at));
    }
    kept.reverse();
    (kept, large, already)
}

fn area(name: &str) -> Result<&str> {
    let trimmed = dart_trim(name);
    if trimmed.is_empty() {
        return Err(Error::Invalid("the Area's name must not be empty".into()));
    }
    Ok(trimmed)
}

/// Unicode's White_Space and the byte order mark, as Dart's `trim` knows
/// them.
fn is_space(c: char) -> bool {
    c.is_whitespace() || c == '\u{feff}'
}

/// The part of `name` after its last `/` or `\`.
fn base(name: &str) -> &str {
    name.rsplit(['/', '\\']).next().unwrap_or(name)
}

/// The name without its extension of the file `base`, and the format it
/// becomes a Note in, by its extension in any case of ASCII letters;
/// `None` for a hidden file and any other kind.
pub(crate) fn format_of(base: &str) -> Option<(&str, &'static str)> {
    if base.starts_with('.') {
        return None;
    }
    let (stem, extension) = base.rsplit_once('.')?;
    match extension.to_ascii_lowercase().as_str() {
        "md" | "markdown" => Some((stem, MARKDOWN)),
        "txt" => Some((stem, PLAIN)),
        _ => None,
    }
}

/// The name without its extension of the file `base`, and the format of
/// a document of another tool it is, by its extension in any case of
/// ASCII letters; `None` for a hidden file and any other kind.
fn document_of(base: &str) -> Option<(&str, ImportFormat)> {
    if base.starts_with('.') {
        return None;
    }
    let (stem, extension) = base.rsplit_once('.')?;
    ImportFormat::of_extension(&extension.to_ascii_lowercase()).map(|kind| (stem, kind))
}

/// The text of `bytes`: UTF-8 without the byte order mark before it,
/// else Windows-1252, the encoding of older text files on Windows,
/// which reads every byte; line breaks as `\n`. `None` for bytes holding
/// a zero, which no text file does.
pub(crate) fn decode(bytes: &[u8]) -> Option<String> {
    let utf8 = bytes.strip_prefix(&[0xef, 0xbb, 0xbf]).unwrap_or(bytes);
    let text = match std::str::from_utf8(utf8) {
        Ok(text) => text.to_string(),
        Err(_) => bytes
            .iter()
            .map(|&b| match b {
                // The table holds all 32 of them; were one missing, the
                // byte would read as Latin-1, as the rest do.
                0x80..=0x9f => CP1252
                    .get(usize::from(b.saturating_sub(0x80)))
                    .copied()
                    .unwrap_or(char::from(b)),
                _ => char::from(b),
            })
            .collect(),
    };
    if text.contains('\0') {
        return None;
    }
    Some(text.replace("\r\n", "\n").replace('\r', "\n"))
}

/// What Windows-1252 has at 0x80 to 0x9F; the five bytes it leaves open
/// read as Latin-1 does.
const CP1252: [char; 32] = [
    '\u{20ac}', '\u{0081}', '\u{201a}', '\u{0192}', '\u{201e}', '\u{2026}', '\u{2020}', '\u{2021}',
    '\u{02c6}', '\u{2030}', '\u{0160}', '\u{2039}', '\u{0152}', '\u{008d}', '\u{017d}', '\u{008f}',
    '\u{0090}', '\u{2018}', '\u{2019}', '\u{201c}', '\u{201d}', '\u{2022}', '\u{2013}', '\u{2014}',
    '\u{02dc}', '\u{2122}', '\u{0161}', '\u{203a}', '\u{0153}', '\u{009d}', '\u{017e}', '\u{0178}',
];

/// `text` without its blank lines at the start and blanks at the end,
/// under the file's name `stem` as its first line, a heading in
/// Markdown, unless its first line with words already says it (the
/// Note's title, in any case).
pub(crate) fn titled(stem: &str, text: &str, format: &str) -> String {
    let trimmed = text.trim_end_matches(is_space);
    let lead = trimmed
        .len()
        .saturating_sub(trimmed.trim_start_matches(is_space).len());
    let body = trimmed
        .get(
            trimmed
                .get(..lead)
                .unwrap_or_default()
                .rfind('\n')
                .map_or(0, |i| i.saturating_add(1))..,
        )
        .unwrap_or_default();
    let name = stem.replace(['\r', '\n'], " ");
    let name = dart_trim(&name);
    if name.is_empty() {
        return body.to_string();
    }
    let visible = text_format::visible(format, body);
    let first = visible
        .split('\n')
        .map(dart_trim)
        .find(|words| !words.is_empty());
    if first.is_some_and(|words| lower_case(words) == lower_case(name)) {
        return body.to_string();
    }
    let title = if format == MARKDOWN {
        format!("# {}", text_format::literal(format, name))
    } else {
        name.to_string()
    };
    if body.is_empty() {
        title
    } else {
        format!("{title}\n{body}")
    }
}

#[cfg(test)]
mod tests;

#[cfg(test)]
mod fill_in_tests;
