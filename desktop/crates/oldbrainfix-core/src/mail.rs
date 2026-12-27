//! Mail from the person's mailbox (obf-1323, ADR 0089), as the Dart
//! core's `mail.dart`: the mailbox's setup, a setting of the person; a
//! Mail read into what its Note holds; the Mail taken into the Area
//! "Mail"; and the fetch that takes the inbox's Mails and moves them into
//! the folder "Old Brain Fix" of the mailbox, over a [`MailServer`],
//! IMAP in the app ([`ImapMailServer`]).

use std::collections::HashMap;
use std::fmt;

use chrono::{DateTime, Utc};
use mail_parser::{MessageParser, MessagePart};
use serde_json::{Value, json};
use sha2::{Digest, Sha256};

use crate::entry::dart_iso;
use crate::error::{Error, Result};
use crate::file_text;
use crate::import_formats::{self, ImportFormat};
use crate::notes::{Attachment, UNKNOWN_TYPE, clean_name, clean_type, keys as note_keys};
use crate::person_settings::keys as setting_keys;
use crate::places::{Places, Stopping, keys as place_keys};
use crate::store::Store;
use crate::text_boxes;
use crate::text_format::{self, MARKDOWN, PLAIN, StoredText, VERSION};

mod imap_server;
mod pop_server;

pub use imap_server::ImapMailServer;
pub use pop_server::{PopMailServer, TlsMailServer};

#[cfg(test)]
mod tests;

/// Where the mailbox's setup and the Mails taken lie in the log, as the
/// Dart core's `MailKeys`.
pub mod keys {
    /// On the person's settings: the mailbox's setup without its
    /// password, JSON `{"area","host","port","username"}`, with
    /// `"protocol":"pop3"` for POP3 and `"after":"delete"` for an IMAP
    /// one that deletes what it fetched (obf-1372); null once cleared.
    /// Only what the user's own Devices wrote counts.
    pub const MAILBOX: &str = "mailbox";
    /// On the person's settings: the password, JSON
    /// `{"host","password","username"}`; it counts only for the host and
    /// username it was typed for, so a setup changed to another server
    /// never sends it there. No AI Task writes it.
    pub const MAILBOX_PASSWORD: &str = "mailboxPassword";
    /// On a Note a Mail made: the Mail's key ([`super::MailNote::key`]).
    pub const MAIL_ID: &str = "mailId";
    /// The folder of the mailbox a Mail taken moves into.
    pub const FOLDER: &str = "Old Brain Fix";
    /// The name of the Area the Mails are filed into, made on the first
    /// Mail taken, and the first line of a Mail without a subject.
    pub const AREA_NAME: &str = "Mail";
    /// The port of IMAP over TLS.
    pub const IMAPS_PORT: u16 = 993;
    /// The port of POP3 over TLS (obf-1372).
    pub const POP3S_PORT: u16 = 995;
}

/// How the mailbox is reached (obf-1372): IMAP or POP3, each over TLS,
/// as the Dart core's `MailProtocol`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum MailProtocol {
    #[default]
    Imap,
    Pop3,
}

impl MailProtocol {
    /// The port it has over TLS, unless the mailbox says another.
    pub fn port(self) -> u16 {
        match self {
            MailProtocol::Imap => keys::IMAPS_PORT,
            MailProtocol::Pop3 => keys::POP3S_PORT,
        }
    }
}

/// What becomes of a Mail fetched over IMAP once its Note is stored
/// (obf-1372), as the Dart core's `MailAfterFetch`: moved into the
/// folder "Old Brain Fix", or deleted. POP3 always deletes it.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum MailAfterFetch {
    #[default]
    Move,
    Delete,
}

/// The most characters of a body kept: well below a Note's text of
/// 256 KiB as stored, escaped once more in a Backup.
pub const MAX_BODY_CHARS: usize = 50_000;

/// The longest Message-ID kept as a key; a longer one is replaced by the
/// stand-in, as a missing one is.
pub const MAX_KEY_CHARS: usize = 255;

/// The deepest multipart read.
const MAX_DEPTH: usize = 16;

/// The pictures a Mail's photos are made of; any other image is a file.
const PHOTO_TYPES: [&str; 5] = [
    "image/jpeg",
    "image/jpg",
    "image/png",
    "image/gif",
    "image/webp",
];

/// The mailbox a person forwards Mails to: its server, port and
/// username, the Area the Mails go into, and its password when one is
/// kept for that server and username. Its `Debug` never names the
/// password.
#[derive(Clone, PartialEq, Eq)]
pub struct MailboxSetup {
    pub host: String,
    pub port: u16,
    pub username: String,
    /// The id of the Area "Mail", chosen when the setup was first saved,
    /// so every own Device files into the same one.
    pub area: String,
    pub password: Option<String>,
    /// IMAP or POP3 (obf-1372).
    pub protocol: MailProtocol,
    /// What becomes of a Mail fetched over IMAP; POP3 always deletes it.
    pub after_fetch: MailAfterFetch,
}

impl MailboxSetup {
    /// Whether a password is kept, so the mailbox can be fetched from.
    pub fn has_password(&self) -> bool {
        self.password.as_deref().is_some_and(|p| !p.is_empty())
    }

    /// Whether a Mail fetched moves into the folder "Old Brain Fix": only
    /// over IMAP set to move; else it is deleted.
    pub fn moves(&self) -> bool {
        self.protocol == MailProtocol::Imap && self.after_fetch == MailAfterFetch::Move
    }
}

impl fmt::Debug for MailboxSetup {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(
            f,
            "MailboxSetup({} {}@{}:{}, {}, {}, {})",
            match self.protocol {
                MailProtocol::Imap => "imap",
                MailProtocol::Pop3 => "pop3",
            },
            self.username,
            self.host,
            self.port,
            self.area,
            if self.moves() { "move" } else { "delete" },
            if self.has_password() {
                "password kept"
            } else {
                "no password"
            }
        )
    }
}

/// A file a Mail holds that is no photo: its name as the Mail gives it,
/// empty for none, its media type in lower case, and its bytes.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct MailFile {
    pub name: String,
    pub media_type: String,
    pub bytes: Vec<u8>,
}

/// A Mail read into what its Note holds, as the Dart core's `MailNote`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct MailNote {
    /// The Message-ID without its angle brackets, or, for a Mail without
    /// one, the SHA-256 of its bytes in lower case hex.
    pub key: String,
    /// The subject on one line; empty for none.
    pub subject: String,
    /// The sender on one line, `Name <address>`, the address alone, or
    /// empty for none.
    pub from: String,
    /// When the Mail was sent; none when it does not say.
    pub date: Option<DateTime<Utc>>,
    /// Formatted for a Mail of HTML, else plain.
    pub format: String,
    /// The HTML read into formatted text, else the plain text.
    pub body: String,
    /// Whether the body was cut at [`MAX_BODY_CHARS`]; the whole Mail is
    /// then one of the files, as `mail.eml`.
    pub cut: bool,
    /// The pictures, as photos take them.
    pub photos: Vec<Vec<u8>>,
    /// Every other part that is no text of the body.
    pub files: Vec<MailFile>,
}

/// The parts of a Mail as [`MailNote::read`] sorts them.
#[derive(Default)]
struct Leaves {
    html: Vec<String>,
    plain: Vec<String>,
    photos: Vec<Vec<u8>>,
    files: Vec<MailFile>,
}

impl MailNote {
    /// The first line: the subject, or [`keys::AREA_NAME`] for none.
    pub fn title(&self) -> &str {
        if self.subject.is_empty() {
            keys::AREA_NAME
        } else {
            &self.subject
        }
    }

    /// The Note's text: the title, a line "From: …" when the Mail names a
    /// sender, then a blank line and the body; in a formatted text the
    /// title is a heading and both lines read as written.
    pub fn text(&self) -> String {
        let markdown = self.format == MARKDOWN;
        let mut lines = vec![if markdown {
            format!("# {}", text_format::literal(&self.format, self.title()))
        } else {
            self.title().to_string()
        }];
        if !self.from.is_empty() {
            lines.push(text_format::literal(
                &self.format,
                &format!("From: {}", self.from),
            ));
        }
        if !self.body.is_empty() {
            lines.push(String::new());
            lines.push(self.body.clone());
        }
        lines.join("\n")
    }

    /// The Mail of `raw`, as fetched; none when it does not read as one.
    pub fn read(raw: &[u8]) -> Option<MailNote> {
        let bytes = mail_lines(raw);
        if bytes.is_empty() {
            return None;
        }
        let message = MessageParser::new().parse(&bytes)?;
        let headers = message.headers();
        let mut leaves = Leaves::default();
        walk(message.root_part(), 0, &mut leaves);
        let key = headers
            .all("Message-ID")
            .next()
            .and_then(|h| message_key(&String::from_utf8_lossy(h.raw_value())))
            .filter(|k| k.chars().count() <= MAX_KEY_CHARS)
            .unwrap_or_else(|| hex::encode(Sha256::digest(&bytes)));
        let (format, mut body) = if leaves.html.is_empty() {
            (PLAIN, file_text::tidy(&leaves.plain.join("\n\n")))
        } else {
            let html = line_feeds(&leaves.html.join("\n"));
            (
                MARKDOWN,
                import_formats::read(ImportFormat::Html, &html).text,
            )
        };
        let cut = body.chars().count() > MAX_BODY_CHARS;
        if cut {
            let kept: String = body.chars().take(MAX_BODY_CHARS).collect();
            body = match kept.rfind('\n') {
                Some(end) if end > 0 => kept.get(..end).unwrap_or(&kept).to_string(),
                _ => kept,
            };
        }
        let subject = headers
            .all("Subject")
            .next()
            .and_then(|h| h.value().as_text().map(one_line))
            .unwrap_or_default();
        let from = headers
            .all("From")
            .next()
            .and_then(|h| h.value().as_address())
            .and_then(|list| list.first())
            .map(|mailbox| {
                let name = one_line(mailbox.name().unwrap_or_default());
                let address = one_line(mailbox.address().unwrap_or_default());
                if name.is_empty() || name == address {
                    address
                } else if address.is_empty() {
                    name
                } else {
                    format!("{name} <{address}>")
                }
            })
            .unwrap_or_default();
        let date = headers
            .all("Date")
            .next()
            .and_then(|h| h.value().as_datetime())
            .filter(mail_parser::DateTime::is_valid)
            .and_then(|d| DateTime::<Utc>::from_timestamp(d.to_timestamp(), 0));
        let mut files = leaves.files;
        if cut {
            files.push(MailFile {
                name: "mail.eml".into(),
                media_type: "message/rfc822".into(),
                bytes: bytes.clone(),
            });
        }
        Some(MailNote {
            key,
            subject,
            from,
            date,
            format: format.to_string(),
            body,
            cut,
            photos: leaves.photos,
            files,
        })
    }
}

/// The parts of `part`, depth first in their order: the texts of the
/// body, the pictures, and every other file.
fn walk(part: MessagePart<'_>, depth: usize, into: &mut Leaves) {
    if part.is_multipart() {
        if depth >= MAX_DEPTH {
            return;
        }
        for child in part.children() {
            walk(child, depth.saturating_add(1), into);
        }
        return;
    }
    let media_type = part.content_type().map_or_else(
        || "text/plain".to_string(),
        |t| {
            match t.subtype() {
                Some(sub) => format!("{}/{}", t.ctype(), sub),
                None => t.ctype().to_string(),
            }
            .to_ascii_lowercase()
        },
    );
    let attached = part
        .content_disposition()
        .is_some_and(|d| d.ctype().eq_ignore_ascii_case("attachment"));
    let name = part.attachment_name().unwrap_or_default().to_string();
    if !attached && name.is_empty() && (media_type == "text/html" || media_type == "text/plain") {
        let text = part
            .text()
            .map(|t| t.into_owned())
            .unwrap_or_else(|| String::from_utf8_lossy(&part.decoded()).into_owned());
        if media_type == "text/html" {
            into.html.push(text);
        } else {
            into.plain.push(text);
        }
        return;
    }
    let bytes = part.decoded().into_owned();
    if PHOTO_TYPES.contains(&media_type.as_str()) {
        if !bytes.is_empty() {
            into.photos.push(bytes);
        }
        return;
    }
    into.files.push(MailFile {
        name,
        media_type,
        bytes,
    });
}

/// `raw` with every line ending CRLF, as a Mail's are on the wire: a
/// lone LF or CR becomes CRLF, so both cores read a Mail saved with
/// another line ending alike, and its stand-in key is the same.
pub fn mail_lines(raw: &[u8]) -> Vec<u8> {
    let mut out = Vec::with_capacity(raw.len());
    let mut bytes = raw.iter().peekable();
    while let Some(&c) = bytes.next() {
        match c {
            b'\r' => {
                out.extend_from_slice(b"\r\n");
                if bytes.peek() == Some(&&b'\n') {
                    bytes.next();
                }
            }
            b'\n' => out.extend_from_slice(b"\r\n"),
            other => out.push(other),
        }
    }
    out
}

/// `text` with its line breaks as `\n`.
fn line_feeds(text: &str) -> String {
    text.replace("\r\n", "\n").replace('\r', "\n")
}

/// `text` on one line: every run of blanks and control characters, line
/// breaks and line or paragraph separators one space, none at the ends.
fn one_line(text: &str) -> String {
    let mut out = String::new();
    let mut space = false;
    for c in text.chars() {
        if blank(c) {
            space = !out.is_empty();
            continue;
        }
        if space {
            out.push(' ');
        }
        space = false;
        out.push(c);
    }
    out
}

fn blank(c: char) -> bool {
    let c = u32::from(c);
    c <= 0x20
        || c == 0x7f
        || (0x80..=0xa0).contains(&c)
        || c == 0x2028
        || c == 0x2029
        || c == 0xfeff
}

/// The key of a Message-ID header `value`: without blanks and control
/// characters, what stands between its first `<` and the `>` after it,
/// or all of it without one; none when nothing is left.
fn message_key(value: &str) -> Option<String> {
    let kept: String = value
        .chars()
        .filter(|c| u32::from(*c) > 0x20 && *c != '\u{7f}')
        .collect();
    let key = match kept.split_once('<') {
        Some((_, rest)) => rest.split_once('>').map_or(rest, |(inside, _)| inside),
        None => kept.as_str(),
    };
    (!key.is_empty()).then(|| key.to_string())
}

/// What became of a Mail taken.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum MailTakeResult {
    /// It is a Note now.
    Taken,
    /// One of the user's own Devices took it before: nothing was written.
    Held,
    /// It does not read as a Mail: nothing was written.
    Unreadable,
}

/// A Mail taken: what became of it and its Note's id, none for one that
/// does not read.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct MailTaken {
    pub result: MailTakeResult,
    pub note_id: Option<String>,
}

/// The value of [`keys::MAILBOX`] for an IMAP setup that moves, its
/// keys sorted.
pub fn mailbox_value(host: &str, port: u16, username: &str, area: &str) -> String {
    mailbox_value_as(
        (host, port, username, area),
        MailProtocol::Imap,
        MailAfterFetch::Move,
    )
}

/// The value of [`keys::MAILBOX`] for a setup, its keys sorted, as the
/// Dart core's `mailboxValue`: the protocol only for POP3, and what
/// follows a fetch only for an IMAP one that deletes, so a setup of
/// before reads the same (obf-1372).
pub fn mailbox_value_as(
    (host, port, username, area): (&str, u16, &str, &str),
    protocol: MailProtocol,
    after: MailAfterFetch,
) -> String {
    let mut value = json!({
        "area": area,
        "host": host,
        "port": port,
        "username": username,
    });
    if let Some(map) = value.as_object_mut() {
        if protocol == MailProtocol::Pop3 {
            map.insert("protocol".into(), json!("pop3"));
        } else if after == MailAfterFetch::Delete {
            map.insert("after".into(), json!("delete"));
        }
    }
    value.sort_all_objects();
    value.to_string()
}

/// The protocol and what follows a fetch `json` names: IMAP moving where
/// it names none; none for a value neither core writes.
fn how(json: &serde_json::Map<String, Value>) -> Option<(MailProtocol, MailAfterFetch)> {
    let protocol = match json.get("protocol") {
        None => MailProtocol::Imap,
        Some(v) => match v.as_str()? {
            "imap" => MailProtocol::Imap,
            "pop3" => MailProtocol::Pop3,
            _ => return None,
        },
    };
    let after = match json.get("after") {
        None => MailAfterFetch::Move,
        Some(v) => match v.as_str()? {
            "move" => MailAfterFetch::Move,
            "delete" => MailAfterFetch::Delete,
            _ => return None,
        },
    };
    Some((protocol, after))
}

/// The id of the Note a Mail of `key` makes when filed into `area`: the
/// same on every own Device, so two that take it before they meet write
/// one Note, and no other person's, whose Area has another id.
pub fn note_id_of(area: &str, key: &str) -> String {
    let hash = hex::encode(Sha256::digest(format!("{area}\n{key}").as_bytes()));
    format!("note:mail-{}", hash.get(..32).unwrap_or(&hash))
}

/// What is wrong with a setup of `host`, `port` and `username`, trimmed
/// already; none when nothing is.
fn refused(host: &str, port: i64, username: &str) -> Option<&'static str> {
    if host.is_empty() {
        return Some("a host is needed");
    }
    if host.chars().any(|c| u32::from(c) <= 0x20 || c == '\u{7f}') {
        return Some("a host holds no blanks");
    }
    if !(1..=65535).contains(&port) {
        return Some("a port from 1 to 65535");
    }
    if username.is_empty() {
        return Some("a username is needed");
    }
    if username.contains(['\n', '\r']) {
        return Some("a username holds no line break");
    }
    None
}

fn object(value: Option<&str>) -> Option<serde_json::Map<String, Value>> {
    match serde_json::from_str::<Value>(value?).ok()? {
        Value::Object(map) => Some(map),
        _ => None,
    }
}

/// When a Mail of `date` is captured: then, or `now` when it does not
/// say, says a time at or before 1970 or one to come.
fn captured(date: Option<DateTime<Utc>>, now: DateTime<Utc>) -> DateTime<Utc> {
    match date {
        Some(d) if d.timestamp_micros() > 0 && d <= now => d,
        _ => now,
    }
}

/// The mailbox of the person and the Mails taken from it.
pub struct Mail<'a> {
    store: &'a Store,
}

impl<'a> Mail<'a> {
    pub fn new(store: &'a Store) -> Mail<'a> {
        Mail { store }
    }

    /// The mailbox set up, as the user's own Devices wrote it; none when
    /// none is, or it does not read. Its password counts only when it was
    /// kept for the same host and username.
    pub fn setup(&self) -> Result<Option<MailboxSetup>> {
        let mut own = HashMap::new();
        let value = self
            .store
            .own_current(setting_keys::ENTITY, keys::MAILBOX, &mut own)?;
        let Some(json) = object(value.as_deref()) else {
            return Ok(None);
        };
        let text = |key: &str| json.get(key).and_then(Value::as_str);
        let (Some(host), Some(port), Some(username), Some(area)) = (
            text("host"),
            json.get("port").and_then(Value::as_i64),
            text("username"),
            text("area"),
        ) else {
            return Ok(None);
        };
        let Ok(port_number) = u16::try_from(port) else {
            return Ok(None);
        };
        let Some((protocol, after_fetch)) = how(&json) else {
            return Ok(None);
        };
        if refused(host, port, username).is_some() || !area.starts_with("area:") {
            return Ok(None);
        }
        let kept =
            self.store
                .own_current(setting_keys::ENTITY, keys::MAILBOX_PASSWORD, &mut own)?;
        let kept = object(kept.as_deref());
        let password = kept.as_ref().and_then(|k| {
            let same = k.get("host").and_then(Value::as_str) == Some(host)
                && k.get("username").and_then(Value::as_str) == Some(username);
            same.then(|| k.get("password").and_then(Value::as_str))
                .flatten()
                .map(str::to_string)
        });
        Ok(Some(MailboxSetup {
            host: host.to_string(),
            port: port_number,
            username: username.to_string(),
            area: area.to_string(),
            password,
            protocol,
            after_fetch,
        }))
    }

    /// Sets the mailbox up for all of the user's own Devices, as the Dart
    /// core's `setUp`: `host` and `username` with their blanks at the
    /// ends trimmed, `port` from 1 to 65535. A `password` given is kept
    /// for that host and username; none keeps the one there, which counts
    /// only while the host and username stay. The Area keeps its id; the
    /// first setup chooses one. What is there already writes nothing.
    /// Refused for an empty host or username, a host with blanks, a port
    /// out of range, or a line break in any of them or the password.
    pub fn set_up(
        &self,
        host: &str,
        port: i64,
        username: &str,
        password: Option<&str>,
    ) -> Result<MailboxSetup> {
        self.set_up_as((host, port, username, password), None, None)
    }

    /// As [`Mail::set_up`], also choosing IMAP or POP3 and what follows a
    /// fetch over IMAP (obf-1372), as the Dart core's `setUp` with
    /// `protocol` and `afterFetch`: none keeps what the setup has, IMAP
    /// moving for a first one.
    pub fn set_up_as(
        &self,
        (host, port, username, password): (&str, i64, &str, Option<&str>),
        protocol: Option<MailProtocol>,
        after: Option<MailAfterFetch>,
    ) -> Result<MailboxSetup> {
        let h = host.trim();
        let u = username.trim();
        if let Some(why) = refused(h, port, u) {
            return Err(Error::Invalid(why.into()));
        }
        let port =
            u16::try_from(port).map_err(|_| Error::Invalid("a port from 1 to 65535".into()))?;
        if password.is_some_and(|p| p.contains(['\n', '\r'])) {
            return Err(Error::Invalid("a password holds no line break".into()));
        }
        let had = self.setup()?;
        // The password kept counts on while the host and username stay.
        let kept_password = match (password, &had) {
            (Some(p), _) => Some(p.to_string()),
            (None, Some(had)) if had.host == h && had.username == u => had.password.clone(),
            (None, _) => None,
        };
        let protocol = protocol
            .or(had.as_ref().map(|h| h.protocol))
            .unwrap_or_default();
        let after_fetch = after
            .or(had.as_ref().map(|h| h.after_fetch))
            .unwrap_or_default();
        let area = match had {
            Some(had) => had.area,
            None => format!("area:{}", self.store.new_id()?),
        };
        let value = mailbox_value_as((h, port, u, &area), protocol, after_fetch);
        let s = self.store;
        s.batch(|| {
            let held = s.own_current(setting_keys::ENTITY, keys::MAILBOX, &mut HashMap::new())?;
            if held.as_deref() != Some(value.as_str()) {
                s.append(setting_keys::ENTITY, keys::MAILBOX, Some(&value), None)?;
            }
            if let Some(password) = password {
                let mut kept = json!({"host": h, "password": password, "username": u});
                kept.sort_all_objects();
                let kept = kept.to_string();
                let held = s.own_current(
                    setting_keys::ENTITY,
                    keys::MAILBOX_PASSWORD,
                    &mut HashMap::new(),
                )?;
                if held.as_deref() != Some(kept.as_str()) {
                    s.append(
                        setting_keys::ENTITY,
                        keys::MAILBOX_PASSWORD,
                        Some(&kept),
                        None,
                    )?;
                }
            }
            Ok(())
        })?;
        // Built, not read back: an AI Task's draft is not in the log yet.
        Ok(MailboxSetup {
            host: h.to_string(),
            port,
            username: u.to_string(),
            area,
            password: kept_password,
            protocol,
            after_fetch,
        })
    }

    /// Whether an AI Task may write `value` into `field` of `entity`
    /// (ADR 0089, ADR 0026): only the mailbox's setup, never its
    /// password, as a setup that reads, filing into the Area the setup
    /// has, or for a first setup into an id nothing has yet, so no Mail
    /// is ever filed into a Shared Area by a draft.
    pub(crate) fn ai_may_write(
        &self,
        entity: &str,
        field: &str,
        value: Option<&str>,
    ) -> Result<bool> {
        if entity != setting_keys::ENTITY || field != keys::MAILBOX {
            return Ok(false);
        }
        let Some(json) = object(value) else {
            return Ok(false);
        };
        let text = |key: &str| json.get(key).and_then(Value::as_str);
        let (Some(host), Some(port), Some(username), Some(area)) = (
            text("host"),
            json.get("port").and_then(Value::as_i64),
            text("username"),
            text("area"),
        ) else {
            return Ok(false);
        };
        if how(&json).is_none()
            || refused(host, port, username).is_some()
            || !area.starts_with("area:")
        {
            return Ok(false);
        }
        Ok(match self.setup()? {
            Some(held) => held.area == area,
            None => self.store.logged_history(area)?.is_empty(),
        })
    }

    /// No mailbox any more on the user's own Devices, its password gone
    /// too; the Area "Mail" and its Notes stay. Nothing when none is set.
    pub fn clear(&self) -> Result<()> {
        let s = self.store;
        s.batch(|| {
            for field in [keys::MAILBOX, keys::MAILBOX_PASSWORD] {
                if s.own_current(setting_keys::ENTITY, field, &mut HashMap::new())?
                    .is_some()
                {
                    s.append(setting_keys::ENTITY, field, None, None)?;
                }
            }
            Ok(())
        })
    }

    /// Whether this Device may file a Mail into the Area of the setup: it
    /// is not there yet, or this Device may write in it.
    pub fn may_file(&self) -> Result<bool> {
        let Some(setup) = self.setup()? else {
            return Ok(false);
        };
        Ok(Places::new(self.store).area_by_id(&setup.area)?.is_none()
            || self.store.may_write_in(&setup.area)?)
    }

    /// Takes the Mail of `raw` (ADR 0089), as the Dart core's `take`: a
    /// Note in the Area "Mail", made with the first one, dated when the
    /// Mail was sent (now when it does not say, says a time at or before
    /// 1970 or one to come), with its pictures as photos and its other
    /// files attached, not Nudged and marked with its key
    /// ([`keys::MAIL_ID`]). A Mail one of the user's own Devices took
    /// before, its Note in the trash or purged since too, is held and
    /// writes nothing. Refused when no mailbox is set up or this Device
    /// may not write in its Area.
    pub fn take(&self, raw: &[u8]) -> Result<MailTaken> {
        let Some(setup) = self.setup()? else {
            return Err(Error::Invalid("no mailbox is set up".into()));
        };
        let Some(note) = MailNote::read(raw) else {
            return Ok(MailTaken {
                result: MailTakeResult::Unreadable,
                note_id: None,
            });
        };
        let id = note_id_of(&setup.area, &note.key);
        if self.made(&id)? {
            return Ok(MailTaken {
                result: MailTakeResult::Held,
                note_id: Some(id),
            });
        }
        if !self.may_file()? {
            return Err(Error::Invalid(format!(
                "no role in the Shared Area of {}",
                setup.area
            )));
        }
        let s = self.store;
        let now = s.now();
        let at = captured(note.date, now);
        // The bytes are kept before the log names them, each file once.
        let mut photos: Vec<String> = Vec::new();
        for bytes in &note.photos {
            let hash = s.put_photo(bytes)?;
            if !photos.contains(&hash) {
                photos.push(hash);
            }
        }
        let mut files: Vec<Attachment> = Vec::new();
        for file in &note.files {
            let kept = self.keep_file(file)?;
            if files.iter().all(|f| f.hash != kept.hash) {
                files.push(kept);
            }
        }
        s.batch(|| {
            let area = self.area(&setup.area, now)?;
            let date = Some(at);
            s.append(&id, note_keys::TYPE, Some(note_keys::TYPE_NOTE), date)?;
            s.append(&id, note_keys::CAPTURED, Some(&dart_iso(at)), date)?;
            let boxed = text_boxes::convert(&note.text(), &note.format, || s.new_id())?;
            let text = StoredText::of(&note.format, &boxed, VERSION).encode();
            s.append(&id, note_keys::TEXT, Some(&text), date)?;
            s.append(&id, note_keys::PLACE, Some(&area), date)?;
            s.append(&id, keys::MAIL_ID, Some(&note.key), date)?;
            for hash in &photos {
                s.append(&id, &note_keys::photo(hash), Some(note_keys::ADDED), date)?;
            }
            for file in &files {
                s.append(&id, &note_keys::file(&file.hash), Some(&file.value()), date)?;
            }
            Ok(())
        })?;
        Ok(MailTaken {
            result: MailTakeResult::Taken,
            note_id: Some(id),
        })
    }

    /// Whether one of the user's own Devices ever wrote the Note `id`: in
    /// the trash or purged, it counts as taken. What another person's
    /// Device wrote under the id counts for nothing.
    fn made(&self, id: &str) -> Result<bool> {
        let mut own = HashMap::new();
        for e in self.store.logged_history(id)? {
            if self.store.written_by_own_in(&e.device, &mut own)? {
                return Ok(true);
            }
        }
        Ok(false)
    }

    /// The Area "Mail" `id`: made now under the first free name when it
    /// never was, and made again with its name when the user deleted it,
    /// so no Mail is ever Unsorted.
    fn area(&self, id: &str, now: DateTime<Utc>) -> Result<String> {
        let s = self.store;
        let places = Places::new(s);
        if places.area_by_id(id)?.is_some() {
            return Ok(id.to_string());
        }
        let never = s.logged_history(id)?.is_empty();
        s.append(id, place_keys::TYPE, Some(place_keys::TYPE_AREA), Some(now))?;
        if never {
            let free = places.free_area_name(keys::AREA_NAME)?;
            s.append(id, place_keys::NAME, Some(&free), Some(now))?;
        }
        Ok(id.to_string())
    }

    /// Keeps the bytes of `file` and gives what its field holds, as
    /// [`crate::Notes::attach_file`] does.
    fn keep_file(&self, file: &MailFile) -> Result<Attachment> {
        let hash = self.store.put_file(&file.bytes)?;
        let name = clean_name(&file.name);
        let media_type = match clean_type(&file.media_type) {
            t if t == UNKNOWN_TYPE => file_text::media_type_of(&name).to_string(),
            t => t,
        };
        let size = u64::try_from(file.bytes.len()).unwrap_or(u64::MAX);
        let kind = file_text::kind_of(&name, &media_type);
        Ok(Attachment {
            hash,
            computer: file_text::computer_reads(kind, size, None),
            name,
            media_type,
            size,
            pages: None,
        })
    }
}

/// A folder of the mailbox as the server lists it: its whole name and
/// the character between its levels, none for a flat one.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct MailFolder {
    pub name: String,
    pub delimiter: Option<String>,
}

/// A Mail in the inbox: its UID and its size in bytes as the server
/// tells it.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct MailOnServer {
    pub uid: u32,
    pub size: u64,
}

/// Why a fetch did not run or ended early, as the Dart core's
/// `MailProblem`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum MailProblem {
    /// No mailbox is set up, or no password is kept for it.
    NotSetUp,
    /// This Device may not write in the Area "Mail", a Shared Area.
    Area,
    /// The server was not reached, or the connection broke.
    Unreachable,
    /// The server's certificate was not one to trust.
    Certificate,
    /// The server refused the username and password.
    Login,
    /// The server refused or did not understand a command.
    Server,
}

/// What a [`MailServer`] could not do; its message never holds the
/// password.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct MailServerError {
    pub problem: MailProblem,
    pub message: String,
    /// The server's own answer when it refused (obf-1399), as it sent
    /// it; none when it said nothing or the failure was not its refusal.
    pub said: Option<String>,
}

impl MailServerError {
    pub fn new(problem: MailProblem, message: &str) -> MailServerError {
        MailServerError {
            problem,
            message: message.to_string(),
            said: None,
        }
    }

    /// A refusal of the server with what it `said` (obf-1399).
    pub fn refused(problem: MailProblem, message: &str, said: &str) -> MailServerError {
        MailServerError {
            said: Some(said.to_string()),
            ..MailServerError::new(problem, message)
        }
    }
}

/// The longest answer of a server the apps show (obf-1399).
pub const MAIL_SAID_LENGTH: usize = 200;

/// The answer `raw` of a server for the person to read (obf-1399), as
/// the Dart core's `mailServerSaid`: one line without control
/// characters, at most [`MAIL_SAID_LENGTH`] characters long; none when
/// nothing is left, or when it holds `password`.
pub fn mail_server_said(raw: Option<&str>, password: Option<&str>) -> Option<String> {
    let spaced: String = raw?
        .chars()
        .map(|c| if c.is_ascii_control() { ' ' } else { c })
        .collect();
    let line = spaced
        .split(' ')
        .filter(|word| !word.is_empty())
        .collect::<Vec<_>>()
        .join(" ");
    if line.is_empty() {
        return None;
    }
    if password.is_some_and(|p| !p.is_empty() && line.contains(p)) {
        return None;
    }
    if line.chars().count() <= MAIL_SAID_LENGTH {
        return Some(line);
    }
    let mut cut: String = line.chars().take(MAIL_SAID_LENGTH - 1).collect();
    cut.push('…');
    Some(cut)
}

impl fmt::Display for MailServerError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "{:?}: {}", self.problem, self.message)
    }
}

impl std::error::Error for MailServerError {}

/// What a [`MailServer`] gives back.
pub type ServerResult<T> = std::result::Result<T, MailServerError>;

/// A mailbox on a server, as [`fetch_mail`] uses it (ADR 0089): IMAP or
/// POP3 in the app ([`TlsMailServer`]), a fake in tests.
pub trait MailServer {
    /// Connects to the server of `setup` and logs in.
    fn open(&mut self, setup: &MailboxSetup) -> ServerResult<()>;
    /// Every folder of the mailbox.
    fn folders(&mut self) -> ServerResult<Vec<MailFolder>>;
    /// Makes the folder `name`.
    fn create_folder(&mut self, name: &str) -> ServerResult<()>;
    /// The Mails of the inbox not marked deleted, with their sizes.
    fn inbox(&mut self) -> ServerResult<Vec<MailOnServer>>;
    /// The bytes of the inbox's Mail `uid`, without marking it read.
    fn fetch(&mut self, uid: u32) -> ServerResult<Vec<u8>>;
    /// Moves the inbox's Mail `uid` into `folder`: by MOVE where the
    /// server has it, else a copy and the Mail marked deleted, expunged
    /// by its UID alone where the server can, never the whole inbox.
    fn move_to(&mut self, uid: u32, folder: &str) -> ServerResult<()>;
    /// Deletes the inbox's Mail `uid` alone (obf-1372): over IMAP it is
    /// marked deleted and expunged by its UID where the server can; over
    /// POP3 it goes when the session ends with `close`.
    fn delete(&mut self, uid: u32) -> ServerResult<()>;
    /// Logs out and closes the connection; never fails.
    fn close(&mut self);
}

/// The folder Mails taken move into, as `folders` lists it: "Old Brain
/// Fix" at the top or right under the inbox; none when there is none.
pub fn mail_folder_in(folders: &[MailFolder]) -> Option<String> {
    folders.iter().find_map(|f| {
        if f.name == keys::FOLDER {
            return Some(f.name.clone());
        }
        let d = f.delimiter.as_deref().filter(|d| !d.is_empty())?;
        let prefix = format!("INBOX{d}");
        let under = f.name.len() == prefix.len().saturating_add(keys::FOLDER.len())
            && f.name
                .get(..prefix.len())
                .is_some_and(|p| p.eq_ignore_ascii_case(&prefix))
            && f.name.ends_with(keys::FOLDER);
        under.then(|| f.name.clone())
    })
}

/// The names to make the folder under, in the order tried: right under
/// the inbox first when every other folder `folders` lists lies there, as
/// on servers whose folders all are the inbox's, else at the top first.
pub fn mail_folder_names(folders: &[MailFolder]) -> Vec<String> {
    let mut delimiter: Option<&str> = None;
    for f in folders {
        if f.name.eq_ignore_ascii_case("inbox") {
            delimiter = f.delimiter.as_deref();
        }
    }
    let delimiter = delimiter.or_else(|| {
        folders
            .iter()
            .filter_map(|f| f.delimiter.as_deref())
            .find(|d| !d.is_empty())
    });
    let Some(d) = delimiter.filter(|d| !d.is_empty()) else {
        return vec![keys::FOLDER.to_string()];
    };
    let prefix = format!("INBOX{d}").to_ascii_lowercase();
    let others: Vec<&str> = folders
        .iter()
        .filter(|f| !f.name.eq_ignore_ascii_case("inbox"))
        .map(|f| f.name.as_str())
        .collect();
    let under = format!("INBOX{d}{}", keys::FOLDER);
    let inside = !others.is_empty()
        && others
            .iter()
            .all(|n| n.to_ascii_lowercase().starts_with(&prefix));
    if inside {
        vec![under, keys::FOLDER.to_string()]
    } else {
        vec![keys::FOLDER.to_string(), under]
    }
}

/// How far a fetch is: `done` of the `of` Mails it fetches are taken or
/// held, told before the first and after each.
pub type MailProgress<'a> = &'a dyn Fn(usize, usize);

/// How a fetch runs, as the Dart core's `fetchMail` takes it.
pub struct MailFetch<'a> {
    /// The most Mails fetched in one run.
    pub max_mails: usize,
    /// The largest Mail fetched, in bytes.
    pub max_bytes: u64,
    /// When the run stops, by the store's clock.
    pub deadline: Option<DateTime<Utc>>,
    /// Asked before each Mail.
    pub stop: Option<Stopping<'a>>,
    /// Told how far the run is.
    pub progress: Option<MailProgress<'a>>,
}

impl Default for MailFetch<'_> {
    fn default() -> Self {
        MailFetch {
            max_mails: 50,
            // 25 MiB.
            max_bytes: 26_214_400,
            deadline: None,
            stop: None,
            progress: None,
        }
    }
}

/// What a fetch did, for the apps to show.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct MailFetchSummary {
    /// Mails made Notes.
    pub taken: usize,
    /// Mails one of the user's own Devices took before, moved all the
    /// same.
    pub held: usize,
    /// Mails larger than the run takes, left in the inbox.
    pub too_large: usize,
    /// Mails that did not read, left in the inbox.
    pub failed: usize,
    /// Mails left in the inbox for the next fetch: beyond the run's
    /// count, or after it was stopped or ran out of time.
    pub left: usize,
    /// The Area "Mail"; none when no mailbox is set up.
    pub area_id: Option<String>,
    /// Why the fetch did not run or ended early; none when it ran
    /// through.
    pub problem: Option<MailProblem>,
    /// What the server answered when it refused the login or a command
    /// (obf-1399), by [`mail_server_said`]; none otherwise.
    pub said: Option<String>,
    /// Whether it was stopped, or its time ran out, before every Mail.
    pub stopped: bool,
}

/// What broke a fetch: the store, which fails it, or the server, which
/// ends it.
enum Broke {
    Store(Error),
    Server(MailServerError),
}

impl From<Error> for Broke {
    fn from(e: Error) -> Broke {
        Broke::Store(e)
    }
}

impl From<MailServerError> for Broke {
    fn from(e: MailServerError) -> Broke {
        Broke::Server(e)
    }
}

/// Fetches the Mails of the person's mailbox into Notes (ADR 0089), as
/// the Dart core's `fetchMail`: opens `server` with the setup, makes the
/// folder "Old Brain Fix" when there is none and Mails move there, then
/// takes the inbox's Mails, oldest first, at most `run.max_mails` of
/// them; each Note is written before its Mail moves into that folder, or
/// is deleted where the setup says so or it is POP3 (obf-1372), and a
/// Mail held already goes too. A Mail of more than `run.max_bytes` is not fetched
/// and stays, as does one that does not read. `run.stop` is asked, and
/// `run.deadline` read against the store's clock, before each Mail;
/// `run.progress` hears how far it is. A problem of the server ends the
/// run with what is done kept, told in the summary; only the store's
/// failing fails it.
pub fn fetch_mail(
    store: &Store,
    server: &mut dyn MailServer,
    run: &MailFetch<'_>,
) -> Result<MailFetchSummary> {
    let mail = Mail::new(store);
    let setup = match mail.setup()? {
        Some(setup) if setup.has_password() => setup,
        other => {
            return Ok(MailFetchSummary {
                area_id: other.map(|s| s.area),
                problem: Some(MailProblem::NotSetUp),
                ..MailFetchSummary::default()
            });
        }
    };
    if !mail.may_file()? {
        return Ok(MailFetchSummary {
            area_id: Some(setup.area),
            problem: Some(MailProblem::Area),
            ..MailFetchSummary::default()
        });
    }
    let mut summary = MailFetchSummary {
        area_id: Some(setup.area.clone()),
        ..MailFetchSummary::default()
    };
    let done = fetch_into(store, server, run, &setup, &mut summary);
    server.close();
    match done {
        Ok(()) => Ok(summary),
        Err(Broke::Server(e)) => {
            summary.problem = Some(e.problem);
            if matches!(e.problem, MailProblem::Login | MailProblem::Server) {
                summary.said = mail_server_said(e.said.as_deref(), setup.password.as_deref());
            }
            Ok(summary)
        }
        Err(Broke::Store(e)) => Err(e),
    }
}

fn fetch_into(
    store: &Store,
    server: &mut dyn MailServer,
    run: &MailFetch<'_>,
    setup: &MailboxSetup,
    summary: &mut MailFetchSummary,
) -> std::result::Result<(), Broke> {
    let mail = Mail::new(store);
    server.open(setup)?;
    let listed = if setup.moves() {
        server.folders()?
    } else {
        Vec::new()
    };
    let folder = match mail_folder_in(&listed) {
        Some(folder) => Some(folder),
        None if !setup.moves() => None,
        None => {
            let mut refused = None;
            let mut made = None;
            for name in mail_folder_names(&listed) {
                match server.create_folder(&name) {
                    Ok(()) => {
                        made = Some(name);
                        break;
                    }
                    Err(e) => refused = Some(e),
                }
            }
            match made {
                Some(name) => Some(name),
                None => {
                    return Err(Broke::Server(refused.unwrap_or_else(|| {
                        MailServerError::new(MailProblem::Server, "no folder made")
                    })));
                }
            }
        }
    };
    let mut inbox = server.inbox()?;
    inbox.sort_by_key(|m| m.uid);
    let fitting: Vec<MailOnServer> = inbox
        .iter()
        .filter(|m| m.size <= run.max_bytes)
        .copied()
        .collect();
    summary.too_large = inbox.len().saturating_sub(fitting.len());
    let todo: Vec<MailOnServer> = fitting.iter().take(run.max_mails).copied().collect();
    summary.left = fitting.len().saturating_sub(todo.len());
    let tell = |done: usize| {
        if let Some(progress) = run.progress {
            progress(done, todo.len());
        }
    };
    tell(0);
    for (i, m) in todo.iter().enumerate() {
        if run.stop.is_some_and(|stop| stop()) || run.deadline.is_some_and(|d| store.now() >= d) {
            summary.stopped = true;
            summary.left = summary.left.saturating_add(todo.len().saturating_sub(i));
            break;
        }
        let raw = server.fetch(m.uid)?;
        if u64::try_from(raw.len()).unwrap_or(u64::MAX) > run.max_bytes {
            summary.too_large = summary.too_large.saturating_add(1);
        } else {
            let done = mail.take(&raw)?;
            match done.result {
                MailTakeResult::Taken => summary.taken = summary.taken.saturating_add(1),
                MailTakeResult::Held => summary.held = summary.held.saturating_add(1),
                MailTakeResult::Unreadable => summary.failed = summary.failed.saturating_add(1),
            }
            if done.result != MailTakeResult::Unreadable {
                match &folder {
                    Some(folder) => server.move_to(m.uid, folder)?,
                    None => server.delete(m.uid)?,
                }
            }
        }
        tell(i.saturating_add(1));
    }
    Ok(())
}
