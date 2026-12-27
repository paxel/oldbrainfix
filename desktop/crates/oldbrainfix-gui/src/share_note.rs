//! A Note handed to another app from the desktop (#129), as the phone's
//! `share_note.dart` hands it to the share sheet: "Copy text" puts the
//! Note's share text on the clipboard, with HTML beside formatted text,
//! and "Save as Markdown…" writes it as a Markdown file with the photos,
//! recordings and Attachments (obf-1402) this Device holds in a folder of
//! its own beside it, named as the file is, linked from the file by their
//! place in it. What goes along is the core's
//! ([`note_share`](oldbrainfix_core::share::note_share)).
//!
//! The Markdown file holds the Markdown source of formatted text as it
//! is, and plain text and the Sections' dates escaped, so they read as
//! written in any Markdown viewer.

use std::path::Path;

use oldbrainfix_core::share::NoteShare;
use oldbrainfix_core::vault::safe_name;
use oldbrainfix_core::{Attachment, Notes};

use crate::attachment_view;
use crate::media;

/// The longest name a Markdown file is proposed under, without `.md`.
const NAME_LENGTH: usize = 40;

/// What a Note is proposed to be saved as: its first line, `title`, with
/// only letters, digits, spaces, `-` and `_`, at most [`NAME_LENGTH`]
/// characters, and `.md`; `note.md` when nothing of it is left.
pub fn file_name(title: &str) -> String {
    let first = title.lines().next().unwrap_or_default();
    let kept: String = first
        .chars()
        .map(|c| {
            if c.is_alphanumeric() || c == '-' || c == '_' {
                c
            } else {
                ' '
            }
        })
        .collect();
    let words: Vec<&str> = kept.split_whitespace().collect();
    let mut name = String::new();
    for word in words {
        let length = name
            .chars()
            .count()
            .saturating_add(usize::from(!name.is_empty()))
            .saturating_add(word.chars().count());
        if length > NAME_LENGTH {
            if name.is_empty() {
                name = word.chars().take(NAME_LENGTH).collect();
            }
            break;
        }
        if !name.is_empty() {
            name.push(' ');
        }
        name.push_str(word);
    }
    if name.is_empty() {
        name.push_str("note");
    }
    format!("{name}.md")
}

/// A photo, recording or Attachment written beside the Markdown file: its name and
/// whether it is a photo.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Beside {
    pub name: String,
    pub photo: bool,
}

/// The Markdown file of `text` with `files` in the folder `folder`
/// beside it: the text, then each file on a paragraph of its own, a photo
/// as an image and a recording or an Attachment as a link, each named by
/// its name, escaped so it reads as written, and pointing at it in the
/// folder.
pub fn markdown(text: &str, folder: &str, files: &[Beside]) -> String {
    let mut parts: Vec<String> = Vec::new();
    if !text.is_empty() {
        parts.push(text.to_string());
    }
    for file in files {
        let link = link_to(&format!("{folder}/{}", file.name));
        parts.push(if file.photo {
            format!("![{}]({link})", file.name)
        } else {
            let name = oldbrainfix_core::markdown::escape(&file.name);
            format!("[{name}]({link})")
        });
    }
    let mut out = parts.join("\n\n");
    if !out.is_empty() {
        out.push('\n');
    }
    out
}

/// `path` as a link in Markdown points at it: each ASCII character but
/// letters, digits and `-._~/` as `%` and its hex, so spaces and
/// brackets in a folder's name keep the link whole.
fn link_to(path: &str) -> String {
    let mut out = String::new();
    for c in path.chars() {
        if !c.is_ascii() || c.is_ascii_alphanumeric() || "-._~/".contains(c) {
            out.push(c);
        } else {
            out.push_str(&format!("%{:02X}", u32::from(c)));
        }
    }
    out
}

/// Whether saving `share` writes anything: it has words, or any of its
/// photos, recordings and Attachments is on this Device, which is asked
/// without reading them.
pub fn has_anything(share: &NoteShare, notes: &Notes) -> bool {
    !share.text.is_empty()
        || share.photos.iter().any(|h| notes.has_photo(h))
        || share.recordings.iter().any(|h| notes.has_recording(h))
        || share.attachments.iter().any(|a| notes.has_file(&a.hash))
}

/// Writes `share` as the Markdown file `path`, its photos, then its
/// recordings and then its Attachments that `notes` holds in a folder
/// beside it named as the file without `.md`, so the files of two Notes
/// never mix. A photo or recording is named by its hash as the phone
/// names it (`photo-<12 hex>.jpg`, `recording-<12 hex>.wav`), an
/// Attachment by its own name ([`attached_name`]): the same bytes under
/// the same name, so writing one again changes nothing. The files go
/// first, so a link never points at nothing; without any, there is no
/// folder. `Ok(false)` when there is nothing to write: no words and none
/// of its files here.
pub fn save_markdown(path: &Path, share: &NoteShare, notes: &Notes) -> std::io::Result<bool> {
    let parent = path.parent().unwrap_or_else(|| Path::new("."));
    let stem = path
        .file_stem()
        .map_or_else(|| "note".to_string(), |s| s.to_string_lossy().into_owned());
    let folder = parent.join(&stem);
    let mut beside = Vec::new();
    for hash in &share.photos {
        // One not on this Device yet stays behind; the rest goes.
        let Some(bytes) = notes.photo_bytes(hash) else {
            continue;
        };
        let name = photo_file_name(hash, &bytes);
        put_beside(&folder, &mut beside, Beside { name, photo: true }, &bytes)?;
    }
    for hash in &share.recordings {
        let Some(bytes) = notes.recording_bytes(hash) else {
            continue;
        };
        let ending = media::recording_extension(&bytes);
        let name = format!("recording-{}.{ending}", short(hash));
        put_beside(&folder, &mut beside, Beside { name, photo: false }, &bytes)?;
    }
    for file in &share.attachments {
        let Some(bytes) = notes.file_bytes(&file.hash) else {
            continue;
        };
        let name = attached_name(&folder, &beside, file, &bytes);
        put_beside(&folder, &mut beside, Beside { name, photo: false }, &bytes)?;
    }
    if share.text.is_empty() && beside.is_empty() {
        return Ok(false);
    }
    std::fs::write(path, markdown(&share.markdown, &stem, &beside))?;
    Ok(true)
}

/// Writes `file` with its `bytes` into `folder`, made with its first
/// file, and adds it to those `beside` the Markdown.
fn put_beside(
    folder: &Path,
    beside: &mut Vec<Beside>,
    file: Beside,
    bytes: &[u8],
) -> std::io::Result<()> {
    std::fs::create_dir_all(folder)?;
    std::fs::write(folder.join(&file.name), bytes)?;
    beside.push(file);
    Ok(())
}

/// What the Attachment `file` with the `bytes` is named in `folder`
/// (obf-1402): its [`own_name`], and the first 12 characters of its hash
/// before it where a file written `beside` it, in any case of letters, or
/// another file lying there from before has that name, so none
/// overwrites another; the whole hash where that is taken too.
fn attached_name(folder: &Path, beside: &[Beside], file: &Attachment, bytes: &[u8]) -> String {
    let free = |name: &str| {
        let written = |b: &Beside| b.name.to_lowercase() == name.to_lowercase();
        if beside.iter().any(written) {
            return false;
        }
        let path = folder.join(name);
        // The same file saved before stays the one it is.
        std::fs::metadata(&path).map_or(true, |there| {
            u64::try_from(bytes.len()) == Ok(there.len())
                && std::fs::read(&path).is_ok_and(|held| held == bytes)
        })
    };
    let own = own_name(file);
    if free(&own) {
        return own;
    }
    let shortened = format!("{}-{own}", short(&file.hash));
    if free(&shortened) {
        return shortened;
    }
    format!("{}-{own}", file.hash)
}

/// The name of the Attachment `file` as every file system takes it
/// ([`safe_name`]), its ending kept; without a name the first 12
/// characters of its hash and the ending its media type says.
fn own_name(file: &Attachment) -> String {
    let short = short(&file.hash);
    if file.name.is_empty() {
        return match attachment_view::type_ending(file) {
            Some(ending) => format!("{short}.{ending}"),
            None => short.to_string(),
        };
    }
    match file.name.rsplit_once('.') {
        Some((stem, ending)) if attachment_view::ending(&file.name).is_some() => {
            format!("{}.{ending}", safe_name(stem, short))
        }
        _ => safe_name(&file.name, short),
    }
}

/// What the photo `hash` with the `bytes` is named as a file of its
/// own, as the phone names it: `photo-<12 hex>.jpg`, or the ending of
/// its kind (#129, #149).
pub fn photo_file_name(hash: &str, bytes: &[u8]) -> String {
    format!("photo-{}.{}", short(hash), media::photo_extension(bytes))
}

/// The first 12 characters of `hash`, as the phone shortens it.
fn short(hash: &str) -> &str {
    hash.char_indices()
        .nth(12)
        .map_or(hash, |(at, _)| hash.get(..at).unwrap_or_default())
}

#[cfg(test)]
mod tests;
