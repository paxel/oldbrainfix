//! Logins (obf-1195, ADR 0064) as the Dart core's `logins.dart` reads
//! and writes them: a kind of Note (ADR 0038) that keeps a password with
//! its username, its addresses, its one-time code and its passkeys. Its
//! kind lies in the Note's `kind` as a list's does, `login:<making id>`,
//! and its fields on the entity of its Note, each by latest wins on its
//! own. A Plain Note becomes one by the lines of its text, and goes back
//! to one with its fields as lines again. Every write appends the same
//! entries, in the same order and read from the clock as often, as the
//! Dart core's. The password generator draws from the same characters.

use std::collections::HashSet;

use serde_json::{Value, json};

use crate::checklists::{keys as checklist_keys, parse_list_kind, split_lines};
use crate::entry::dart_iso;
use crate::markdown;
use crate::note_kinds::{self, NoteKind};
use crate::notes::{Note, Notes, keys as note_keys};
use crate::one_time_codes::OneTimeCode;
use crate::places::{Area, Places};
use crate::sessions::Sessions;
use crate::store::{Fields, Store};
use crate::tallies::Tallies;
use crate::text_format::{self, StoredText, VERSION};
use crate::{Error, Result};

/// Field keys of a Login, on the entity of its Note.
pub mod keys {
    /// The kind's name in the Note's `kind`
    /// ([`crate::checklists::keys::KIND`]).
    pub const LOGIN: &str = "login";

    /// The value of the Note's `kind` for a Login of the making `making`.
    pub fn kind_of(making: &str) -> String {
        format!("{LOGIN}:{making}")
    }

    /// The username, as typed; null for none.
    pub const USERNAME: &str = "login:username";
    /// The password, as typed; null for none.
    pub const PASSWORD: &str = "login:password";
    /// The addresses, one a line: web addresses and domains as typed, an
    /// Android app as [`APP_SCHEME`] and its package; null for none.
    pub const ADDRESSES: &str = "login:addresses";
    /// The one-time code's secret as its `otpauth://` link (obf-1196);
    /// null for none.
    pub const ONE_TIME_CODE: &str = "login:otp";
    /// A passkey (obf-1198), under its credential's id: its value is the
    /// passkey as obf-1198 writes it, null once removed.
    pub const PASSKEY_PREFIX: &str = "login:passkey@";

    pub fn passkey(id: &str) -> String {
        format!("{PASSKEY_PREFIX}{id}")
    }

    /// What an Android app's address starts with, before its package.
    pub const APP_SCHEME: &str = "androidapp://";

    /// The fields a Login takes from its text and gives back to it.
    pub const FROM_TEXT: [&str; 4] = [USERNAME, PASSWORD, ADDRESSES, ONE_TIME_CODE];
}

/// A Login as its Note holds it (obf-1195): its name and description are
/// the Note's text ([`note_kinds::name`], [`note_kinds::description`]).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Login {
    /// The Note that is the Login.
    pub note_id: String,
    pub username: Option<String>,
    pub password: Option<String>,
    /// Its addresses in their order: web addresses and domains, and apps
    /// as [`keys::APP_SCHEME`] and their package.
    pub addresses: Vec<String>,
    /// The `otpauth://` link of its one-time code; `None` for none.
    pub one_time_code: Option<String>,
    /// The ids of its passkeys, sorted.
    pub passkeys: Vec<String>,
}

/// What a Login made of a text holds ([`login_of_text`]): its name, its
/// description and the fields its lines filled.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct LoginOfText {
    pub name: String,
    pub description: String,
    pub username: Option<String>,
    pub password: Option<String>,
    pub addresses: Vec<String>,
    pub one_time_code: Option<String>,
}

impl LoginOfText {
    /// The text of a Note of a kind: its name and its description.
    pub fn text(&self) -> String {
        note_kinds::join(&self.name, &self.description)
    }
}

/// The label of an app's address: its value is a package.
const APP: &str = "app";

/// What a one-time code's link starts with, in any case.
const OTP_SCHEME: &str = "otpauth://";

/// The field of a label of a line, in lower case; `None` for none.
fn field_of_label(label: &str) -> Option<&'static str> {
    Some(match label {
        "user" | "username" | "login" | "email" | "e-mail" | "benutzer" | "benutzername" => {
            keys::USERNAME
        }
        "pass" | "password" | "pw" | "pwd" | "passwort" | "kennwort" => keys::PASSWORD,
        "otp" | "totp" => keys::ONE_TIME_CODE,
        "url" | "web" | "website" | "site" => keys::ADDRESSES,
        "app" => APP,
        _ => return None,
    })
}

/// The Login the text `text` of a Plain Note becomes (obf-1195, ADR
/// 0064), as [`Logins::make`] makes it and the Dart core's `loginOfText`
/// reads it. Each line is read as it shows, in a `markdown` text without
/// its marks: one starting with a label and a colon fills its field, a
/// comma before each further label on the same line; a line that is a
/// web address alone, an app's (`androidapp://…`) or a one-time code's
/// link (`otpauth://…`) fills that too. The first line filling the
/// username, the password or the one-time code fills it; a later one, a
/// line whose label has no value and a line holding any of them stays
/// in the description as it is. The first line not blank is the name
/// unless it fills a field; without one, the name is the host of the
/// first address that is no app's, without `www.`. The other lines, as
/// stored, are the description, without blank lines at its ends.
pub fn login_of_text(text: &str, markdown: bool) -> LoginOfText {
    let rows = split_lines(text);
    let mut made = LoginOfText::default();
    let mut kept: Vec<usize> = Vec::new();
    let mut first: Option<usize> = None;
    let mut named = false;
    for (i, row) in rows.iter().enumerate() {
        let shown = if markdown {
            markdown::plain(row)
        } else {
            row.clone()
        };
        let shown = shown.trim();
        let taken = fields_of(shown).filter(|filled| fits(&made, filled));
        if first.is_none() && !shown.is_empty() {
            first = Some(i);
            named = taken.is_none();
        }
        let Some(taken) = taken else {
            kept.push(i);
            continue;
        };
        for (field, value) in taken {
            match field {
                keys::USERNAME => made.username = Some(value),
                keys::PASSWORD => made.password = Some(value),
                keys::ONE_TIME_CODE => made.one_time_code = Some(value),
                _ => {
                    if !made.addresses.contains(&value) {
                        made.addresses.push(value);
                    }
                }
            }
        }
    }
    match first {
        Some(first) if named => {
            made.name = rows.get(first).map_or("", |r| r.trim()).to_string();
            kept.retain(|&i| i != first);
        }
        _ => {
            let host = host_of(&made.addresses);
            made.name = if markdown {
                markdown::escape(&host)
            } else {
                host
            };
        }
    }
    let mut described: Vec<&str> = kept
        .iter()
        .filter_map(|&i| rows.get(i).map(String::as_str))
        .collect();
    while described.first().is_some_and(|r| r.trim().is_empty()) {
        described.remove(0);
    }
    while described.last().is_some_and(|r| r.trim().is_empty()) {
        described.pop();
    }
    made.description = described.join("\n");
    made
}

/// The lines of the text `text` that "Make a Login" offers for each of
/// its fields (obf-1287), as the Dart core's `loginLines` gives them:
/// every line, its name and heading included, as it shows, in a
/// `markdown` text without its marks, and trimmed; blank lines and a
/// line twice left out, in their order.
pub fn login_lines(text: &str, markdown: bool) -> Vec<String> {
    let mut lines: Vec<String> = Vec::new();
    for row in split_lines(text) {
        let shown = if markdown { markdown::plain(&row) } else { row };
        let shown = shown.trim();
        if !shown.is_empty() && !lines.iter().any(|l| l == shown) {
            lines.push(shown.to_string());
        }
    }
    lines
}

/// The text `text` without its first line the password `password` of
/// "Make a Login" comes from (obf-1287), as the Dart core's
/// `_withoutLineOf` has it: one that shows as it, trimmed and in a
/// `markdown` text without its marks, or whose label fills the password
/// with it ([`login_line_value`]); `text` itself without one.
fn without_line_of(text: &str, password: &str, markdown: bool) -> String {
    let mut rows = split_lines(text);
    let at = rows.iter().position(|row| {
        let shown = if markdown {
            markdown::plain(row)
        } else {
            row.clone()
        };
        let shown = shown.trim();
        !shown.is_empty()
            && (shown == password || login_line_value(shown, keys::PASSWORD) == password)
    });
    match at {
        Some(at) => {
            rows.remove(at);
            rows.join("\n")
        }
        None => text.to_string(),
    }
}

/// What the line `line` of [`login_lines`] puts into the field `field`
/// of "Make a Login" (obf-1287), [`keys::USERNAME`], [`keys::PASSWORD`]
/// or [`keys::ADDRESSES`]: the value it fills that field with, as
/// [`login_of_text`] reads it, `bob` of `user: bob`; else the line as it
/// is.
pub fn login_line_value(line: &str, field: &str) -> String {
    fields_of(line.trim())
        .unwrap_or_default()
        .into_iter()
        .find(|(filled, _)| *filled == field)
        .map_or_else(|| line.to_string(), |(_, value)| value)
}

/// Whether each field `filled` names but the addresses is still free in
/// `made`, and named once.
fn fits(made: &LoginOfText, filled: &[(&'static str, String)]) -> bool {
    let mut seen: Vec<&str> = Vec::new();
    for (field, _) in filled {
        let held = match *field {
            keys::USERNAME => made.username.is_some(),
            keys::PASSWORD => made.password.is_some(),
            keys::ONE_TIME_CODE => made.one_time_code.is_some(),
            _ => continue,
        };
        if held || seen.contains(field) {
            return false;
        }
        seen.push(field);
    }
    true
}

/// The text a Login `login` of the text `text` goes back to as a Plain
/// Note (ADR 0064), in `format`, as the Dart core's `loginPlainText`:
/// its name, then `user: …`, `pass: …` and `otp: …` for the fields it
/// holds, then each address on a line of its own, a web address or an
/// app's as it is, any other after `url: `, then its description. In a
/// formatted text every value is escaped so it reads as itself, and the
/// password and the one-time code are covered text (ADR 0062) unless
/// they start or end with a space. [`login_of_text`] reads it back as
/// the same Login.
pub fn login_plain_text(text: &str, login: &Login, format: &str) -> String {
    let markdown = format == text_format::MARKDOWN;
    let literal = |value: &str| {
        if markdown {
            markdown::escape(value)
        } else {
            value.to_string()
        }
    };
    let covered = |value: &str| {
        let spaced = |c: Option<char>| c.is_none_or(char::is_whitespace);
        if markdown && !spaced(value.chars().next()) && !spaced(value.chars().last()) {
            format!("||{}||", literal(value))
        } else {
            literal(value)
        }
    };
    let name = note_kinds::name(text);
    let description = note_kinds::description(text);
    let mut rows: Vec<String> = Vec::new();
    if !name.is_empty() {
        rows.push(name.to_string());
    }
    if let Some(username) = &login.username {
        rows.push(format!("user: {}", literal(username)));
    }
    if let Some(password) = &login.password {
        rows.push(format!("pass: {}", covered(password)));
    }
    if let Some(code) = &login.one_time_code {
        rows.push(format!("otp: {}", covered(code)));
    }
    for address in &login.addresses {
        rows.push(if is_bare_address(address) {
            literal(address)
        } else {
            format!("url: {}", literal(address))
        });
    }
    if !description.is_empty() {
        rows.push(description.to_string());
    }
    rows.join("\n")
}

/// The text a Login `login` of the text `text` goes out as in an export
/// (obf-1200, ADR 0064), in `format`, as the Dart core's
/// `loginExportText`: as [`login_plain_text`] gives it back to a Plain
/// Note, its username and addresses always, its password and one-time
/// code only with `secrets`, the person's answer to the question the
/// export asks; never its passkeys, which no line holds.
pub fn login_export_text(text: &str, login: &Login, format: &str, secrets: bool) -> String {
    if secrets {
        return login_plain_text(text, login, format);
    }
    let kept = Login {
        note_id: login.note_id.clone(),
        username: login.username.clone(),
        password: None,
        addresses: login.addresses.clone(),
        one_time_code: None,
        passkeys: Vec::new(),
    };
    login_plain_text(text, &kept, format)
}

/// A Login's fields as a copy of it carries them (obf-1200, ADR 0064),
/// as the Dart core's `LoginFields`: a Pack and a Sent Item, beside its
/// name and description in the text. The username and addresses always
/// go; the password and one-time code only when the person said their
/// secrets go along; the passkeys never.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct LoginFields {
    pub username: Option<String>,
    pub addresses: Vec<String>,
    pub password: Option<String>,
    pub one_time_code: Option<String>,
}

impl LoginFields {
    /// The fields of `login` a copy carries: with `secrets` its password
    /// and one-time code too.
    pub fn of(login: &Login, secrets: bool) -> LoginFields {
        LoginFields {
            username: login.username.clone(),
            addresses: login.addresses.clone(),
            password: login.password.clone().filter(|_| secrets),
            one_time_code: login.one_time_code.clone().filter(|_| secrets),
        }
    }

    /// The fields as a Pack and a Sent Item hold them, keys sorted, those
    /// it lacks left out: `addresses` a list, `otp`, `password` and
    /// `username` texts.
    pub fn to_json(&self) -> Value {
        let mut pairs = Vec::new();
        if !self.addresses.is_empty() {
            pairs.push(("addresses", json!(self.addresses)));
        }
        if let Some(code) = &self.one_time_code {
            pairs.push(("otp", json!(code)));
        }
        if let Some(password) = &self.password {
            pairs.push(("password", json!(password)));
        }
        if let Some(username) = &self.username {
            pairs.push(("username", json!(username)));
        }
        crate::sent::object(pairs)
    }

    /// The fields `json` holds; `None` when it is no object of them: each
    /// value there must be a text of one line, not empty, the addresses
    /// a list of such texts, as a Login's fields hold them. Other keys
    /// are left for a later version.
    pub fn from_json(json: &Value) -> Option<LoginFields> {
        let object = json.as_object()?;
        let line = |value: &Value| -> Option<String> {
            let text = value.as_str()?;
            (!text.is_empty() && !text.contains(['\n', '\r'])).then(|| text.to_string())
        };
        // Absent or null is none; anything else must be such a text.
        let field = |key: &str| -> Option<Option<String>> {
            match object.get(key) {
                None | Some(Value::Null) => Some(None),
                Some(value) => line(value).map(Some),
            }
        };
        let addresses = match object.get("addresses") {
            None | Some(Value::Null) => Vec::new(),
            Some(Value::Array(list)) => list.iter().map(&line).collect::<Option<Vec<_>>>()?,
            Some(_) => return None,
        };
        Some(LoginFields {
            username: field("username")?,
            addresses,
            password: field("password")?,
            one_time_code: field("otp")?,
        })
    }

    /// Makes the new Note `note_id` a Login of these fields: its kind,
    /// then each field it carries, as [`Logins::make`] writes them. Not
    /// spawned, so a Note in Unsorted stays there.
    pub fn write_to(&self, store: &Store, note_id: &str) -> Result<()> {
        let kind = keys::kind_of(&store.new_id()?);
        store.append(note_id, checklist_keys::KIND, Some(&kind), None)?;
        for (field, value) in self.entries() {
            store.append(note_id, field, Some(&value), None)?;
        }
        Ok(())
    }

    /// The fields it carries as a Login's Note holds them, each with its
    /// value, in the order [`Logins::make`] writes them.
    pub fn entries(&self) -> Vec<(&'static str, String)> {
        [
            (keys::USERNAME, self.username.clone()),
            (keys::PASSWORD, self.password.clone()),
            (keys::ADDRESSES, joined(&self.addresses)),
            (keys::ONE_TIME_CODE, self.one_time_code.clone()),
        ]
        .into_iter()
        .filter_map(|(field, value)| Some((field, value?)))
        .collect()
    }
}

/// The fields the line `shown`, as it shows and trimmed, fills, each
/// with its value, in the order they come; `None` when it fills none.
fn fields_of(shown: &str) -> Option<Vec<(&'static str, String)>> {
    let mut label = label_at(shown, 0);
    if label.is_some() {
        let mut out = Vec::new();
        while let Some((field, colon)) = label {
            let next = next_label(shown, colon.saturating_add(1));
            let end = next.map_or(shown.len(), |(comma, _)| comma);
            let value = shown.get(colon.saturating_add(1)..end).unwrap_or("").trim();
            if value.is_empty() {
                return None;
            }
            if field != APP {
                out.push((field, value.to_string()));
            } else if value.contains("://") {
                out.push((keys::ADDRESSES, value.to_string()));
            } else {
                out.push((keys::ADDRESSES, format!("{}{value}", keys::APP_SCHEME)));
            }
            label = next.map(|(_, label)| label);
        }
        return Some(out);
    }
    if is_bare_address(shown) {
        return Some(vec![(keys::ADDRESSES, shown.to_string())]);
    }
    if starts_ascii(shown, OTP_SCHEME) && !shown.chars().any(char::is_whitespace) {
        return Some(vec![(keys::ONE_TIME_CODE, shown.to_string())]);
    }
    None
}

/// The next label of `shown` after `from`, a comma, spaces or tabs and a
/// label ([`label_at`]): where its comma is, and the label's field with
/// its colon; `None` for none.
fn next_label(shown: &str, from: usize) -> Option<(usize, (&'static str, usize))> {
    let bytes = shown.as_bytes();
    for i in from..bytes.len() {
        if bytes.get(i) != Some(&b',') {
            continue;
        }
        let mut j = i.saturating_add(1);
        while matches!(bytes.get(j), Some(b' ' | b'\t')) {
            j = j.saturating_add(1);
        }
        if let Some(label) = label_at(shown, j) {
            return Some((i, label));
        }
    }
    None
}

/// The field of the label at `at` of `shown` and where its colon is: the
/// characters up to the next colon, without spaces and tabs at their
/// ends, one of the labels in any case of their ASCII letters; `None`
/// for none.
fn label_at(shown: &str, at: usize) -> Option<(&'static str, usize)> {
    let colon = at.saturating_add(shown.get(at..)?.find(':')?);
    let label = shown.get(at..colon)?.trim_matches([' ', '\t']);
    field_of_label(&label.to_ascii_lowercase()).map(|field| (field, colon))
}

/// Whether `address` is an address on a line of its own: a web address
/// alone ([`markdown::plain_autolinks`]), or an app's,
/// [`keys::APP_SCHEME`] and a package without spaces.
fn is_bare_address(address: &str) -> bool {
    if starts_ascii(address, keys::APP_SCHEME) {
        return address.len() > keys::APP_SCHEME.len() && !address.chars().any(char::is_whitespace);
    }
    markdown::plain_autolinks(address) == [(0, address.len())]
}

/// The host of the first address of `addresses` that is no app's,
/// without `www.`; empty when there is none. A Login made of a text, or
/// imported (obf-1199), without a name is named so.
pub(crate) fn host_of(addresses: &[String]) -> String {
    for address in addresses {
        if starts_ascii(address, keys::APP_SCHEME) {
            continue;
        }
        let mut host = address.as_str();
        if let Some(at) = host.find("://") {
            host = host.get(at.saturating_add(3)..).unwrap_or("");
        }
        for end in ['/', '?', '#'] {
            if let Some(at) = host.find(end) {
                host = host.get(..at).unwrap_or("");
            }
        }
        if let Some(at) = host.rfind('@') {
            host = host.get(at.saturating_add(1)..).unwrap_or("");
        }
        if let Some(at) = host.find(':') {
            host = host.get(..at).unwrap_or("");
        }
        if starts_ascii(host, "www.") {
            host = host.get(4..).unwrap_or("");
        }
        if !host.is_empty() {
            return host.to_string();
        }
    }
    String::new()
}

/// The host of the address `address` as autofill compares it to a site:
/// in lower case, without `www.` and dots at its end; empty for an app's
/// or none.
fn site_host(address: &str) -> String {
    let host = host_of(&[address.to_string()]).to_ascii_lowercase();
    host.trim_end_matches('.').to_string()
}

/// Whether `text` starts with `prefix`, the case of ASCII letters aside.
fn starts_ascii(text: &str, prefix: &str) -> bool {
    text.get(..prefix.len())
        .is_some_and(|start| start.eq_ignore_ascii_case(prefix))
}

/// The addresses a value of [`keys::ADDRESSES`] holds: its lines,
/// trimmed, without those empty.
pub fn addresses_of(value: Option<&str>) -> Vec<String> {
    value
        .map(|v| {
            split_lines(v)
                .iter()
                .map(|l| l.trim())
                .filter(|l| !l.is_empty())
                .map(str::to_string)
                .collect()
        })
        .unwrap_or_default()
}

/// `values` a line each; `None` for none.
fn joined(values: &[String]) -> Option<String> {
    (!values.is_empty()).then(|| values.join("\n"))
}

/// `value` as a field holds it: `None` when empty, trimmed with `trim`;
/// a value of more than one line is refused.
fn one_line(value: Option<&str>, trim: bool) -> Result<Option<String>> {
    let Some(value) = value else {
        return Ok(None);
    };
    if value.contains(['\n', '\r']) {
        return Err(Error::Invalid("more than one line".into()));
    }
    let kept = if trim { value.trim() } else { value };
    Ok((!kept.is_empty()).then(|| kept.to_string()))
}

/// The Login `note_id` of the current `fields`.
fn read(note_id: &str, fields: &Fields) -> Login {
    let mut passkeys: Vec<String> = fields
        .iter()
        .filter(|(_, value)| value.is_some())
        .filter_map(|(key, _)| key.strip_prefix(keys::PASSKEY_PREFIX))
        .filter(|id| !id.is_empty())
        .map(str::to_string)
        .collect();
    passkeys.sort_by(|a, b| crate::store::utf16_cmp(a, b));
    Login {
        note_id: note_id.to_string(),
        username: fields.get(keys::USERNAME).map(str::to_string),
        password: fields.get(keys::PASSWORD).map(str::to_string),
        addresses: addresses_of(fields.get(keys::ADDRESSES)),
        one_time_code: fields.get(keys::ONE_TIME_CODE).map(str::to_string),
        passkeys,
    }
}

/// Making Logins of Plain Notes and back, reading and setting their
/// fields (obf-1195, ADR 0064). A Login's fields are changed as its Note
/// is: by its author, or by a Manager of its Area (ADR 0013).
pub struct Logins<'a> {
    store: &'a Store,
}

impl<'a> Logins<'a> {
    pub fn new(store: &'a Store) -> Logins<'a> {
        Logins { store }
    }

    /// Whether the Note `note_id` is a Login.
    pub fn is_login(&self, note_id: &str) -> Result<bool> {
        Ok(NoteKind::of(self.store, note_id)? == NoteKind::Login)
    }

    /// The Login the Note `note_id` is, trashed or not; `None` when it is
    /// none.
    pub fn by_note(&self, note_id: &str) -> Result<Option<Login>> {
        if !self.is_login(note_id)? {
            return Ok(None);
        }
        Ok(Some(read(note_id, &self.store.current_fields(note_id)?)))
    }

    /// Whether the Logins `a` and `b` are of the same account, so one may
    /// merge into the other (obf-1236), as the Dart core's
    /// `Logins.sameAccount`: the same username, without spaces at its ends
    /// and in any case ([`crate::findings::lowered`]), not empty, and at
    /// least one web address of the same host, as autofill compares a
    /// site (in lower case, without `www.` and dots at its end).
    pub fn same_account(a: &Login, b: &Login) -> bool {
        let user = |l: &Login| crate::findings::lowered(l.username.as_deref().unwrap_or("").trim());
        let name = user(a);
        if name.is_empty() || name != user(b) {
            return false;
        }
        let hosts = |l: &Login| -> HashSet<String> {
            l.addresses
                .iter()
                .map(|address| site_host(address))
                .filter(|host| !host.is_empty())
                .collect()
        };
        !hosts(a).is_disjoint(&hosts(b))
    }

    /// Whether this Device may make the Note `note_id` a Login: a Note in
    /// the lists, of a text known here and not code, neither a Tally, a
    /// Session nor a list or Login already, which it may change.
    pub fn may_make(&self, note_id: &str) -> Result<bool> {
        let Some(note) = Notes::new(self.store).by_id(note_id)? else {
            return Ok(false);
        };
        Ok(!note.is_trashed()
            && !note.is_merged()
            && note.text_editable
            && note.text_format != text_format::CODE
            && parse_list_kind(
                self.store
                    .current(note_id, checklist_keys::KIND)?
                    .as_deref(),
            )
            .is_none()
            && !Tallies::new(self.store).is_tally(note_id)?
            && !Sessions::new(self.store).is_session_note(note_id)?
            && self.store.may_change(note_id)?)
    }

    /// Makes the Plain Note `note_id` a Login of its text
    /// ([`login_of_text`]): its lines with a label or an address fill the
    /// fields, the rest stays its name and description, in the format
    /// the text is in. A passkey it held as a Login before comes back
    /// with it. Takes it out of Unsorted, as a list does.
    pub fn make(&self, note_id: &str) -> Result<()> {
        let note = Notes::new(self.store).by_id(note_id)?;
        let Some(note) = note else {
            return Err(Error::Invalid(format!(
                "{note_id} may not be made a Login here"
            )));
        };
        if !self.may_make(note_id)? {
            return Err(Error::Invalid(format!(
                "{note_id} may not be made a Login here"
            )));
        }
        let made = login_of_text(&note.text, note.text_format == text_format::MARKDOWN);
        let fields = self.store.current_fields(note_id)?;
        self.store.batch(|| {
            let s = self.store;
            let kind = keys::kind_of(&s.new_id()?);
            s.append(note_id, checklist_keys::KIND, Some(&kind), None)?;
            let text = made.text();
            if text != note.text {
                let stored = StoredText::of(&note.text_format, &text, VERSION).encode();
                s.append(note_id, note_keys::TEXT, Some(&stored), None)?;
            }
            if !note.spawned {
                let at = dart_iso(s.now());
                s.append(note_id, note_keys::SPAWNED, Some(&at), None)?;
            }
            for (field, value) in [
                (keys::USERNAME, made.username.clone()),
                (keys::PASSWORD, made.password.clone()),
                (keys::ADDRESSES, joined(&made.addresses)),
                (keys::ONE_TIME_CODE, made.one_time_code.clone()),
            ] {
                if fields.get(field) != value.as_deref() {
                    s.append(note_id, field, value.as_deref(), None)?;
                }
            }
            Ok(())
        })
    }

    /// Makes the Plain Note `note_id` a Login as "Make a Login" has it
    /// (obf-1287), as the Dart core's `makeWith` does: as [`Logins::make`]
    /// does, then with the `username`, the `password` and the first
    /// address `address` given, each empty for none; the further
    /// addresses `make` read from its text stay after it. Nothing more is
    /// written for a field given as `make` filled it. The line of the
    /// text the password comes from, picked or the same, leaves the text
    /// in the same batch, as a password never lies there.
    pub fn make_with(
        &self,
        note_id: &str,
        username: &str,
        password: &str,
        address: &str,
    ) -> Result<()> {
        let refused = || Error::Invalid(format!("{note_id} may not be made a Login here"));
        let Some(note) = Notes::new(self.store).by_id(note_id)? else {
            return Err(refused());
        };
        if !self.may_make(note_id)? {
            return Err(refused());
        }
        let made = login_of_text(&note.text, note.text_format == text_format::MARKDOWN);
        self.store.batch(|| {
            self.make(note_id)?;
            self.set_username(note_id, Some(username))?;
            self.set_password(note_id, Some(password))?;
            let mut addresses = vec![address];
            addresses.extend(made.addresses.iter().skip(1).map(String::as_str));
            self.set_addresses(note_id, &addresses)?;
            // A password never lies in the text (ADR 0064): the line it
            // came from leaves it.
            let Some(now) = Notes::new(self.store).by_id(note_id)? else {
                return Ok(());
            };
            if password.is_empty() {
                return Ok(());
            }
            let markdown = now.text_format == text_format::MARKDOWN;
            let kept = without_line_of(&now.text, password, markdown);
            if kept != now.text {
                let stored = StoredText::of(&now.text_format, &kept, VERSION).encode();
                self.store
                    .append(note_id, note_keys::TEXT, Some(&stored), None)?;
            }
            Ok(())
        })
    }

    /// Whether this Device may change the Login `note_id`: its fields,
    /// and back to a Plain Note. A Login in the lists, of a text known
    /// here, which it may change.
    pub fn may_change(&self, note_id: &str) -> Result<bool> {
        let Some(note) = Notes::new(self.store).by_id(note_id)? else {
            return Ok(false);
        };
        Ok(!note.is_trashed()
            && !note.is_merged()
            && note.text_editable
            && self.is_login(note_id)?
            && self.store.may_change(note_id)?)
    }

    /// Turns the Login `note_id` back into a Plain Note
    /// ([`login_plain_text`]): its username, password, one-time code and
    /// addresses go into its text as lines and off the Note. Its
    /// passkeys, which no line holds, stay on the Note and come back
    /// when it is a Login again. What it held stays in the log.
    pub fn to_plain(&self, note_id: &str) -> Result<()> {
        let note = self.require_changeable(note_id)?;
        let fields = self.store.current_fields(note_id)?;
        let login = read(note_id, &fields);
        let text = login_plain_text(&note.text, &login, &note.text_format);
        self.store.batch(|| {
            let s = self.store;
            if text != note.text {
                let stored = StoredText::of(&note.text_format, &text, VERSION).encode();
                s.append(note_id, note_keys::TEXT, Some(&stored), None)?;
            }
            s.append(note_id, checklist_keys::KIND, None, None)?;
            for field in keys::FROM_TEXT {
                if fields.get(field).is_some() {
                    s.append(note_id, field, None, None)?;
                }
            }
            Ok(())
        })
    }

    /// Sets the username of the Login `note_id`, trimmed; empty or `None`
    /// for none. Nothing is written when it is the same.
    pub fn set_username(&self, note_id: &str, username: Option<&str>) -> Result<()> {
        let value = one_line(username, true)?;
        self.set(note_id, keys::USERNAME, value)
    }

    /// Sets the password of the Login `note_id` as it is given; empty or
    /// `None` for none.
    pub fn set_password(&self, note_id: &str, password: Option<&str>) -> Result<()> {
        let value = one_line(password, false)?;
        self.set(note_id, keys::PASSWORD, value)
    }

    /// Sets the addresses of the Login `note_id`: each trimmed, those
    /// empty and those twice left out, in their order.
    pub fn set_addresses(&self, note_id: &str, addresses: &[&str]) -> Result<()> {
        let mut kept: Vec<String> = Vec::new();
        for address in addresses {
            if let Some(one) = one_line(Some(address), true)?
                && !kept.contains(&one)
            {
                kept.push(one);
            }
        }
        self.set(note_id, keys::ADDRESSES, joined(&kept))
    }

    /// Sets the one-time code of the Login `note_id`, its `otpauth://`
    /// link (obf-1196), trimmed; empty or `None` for none. The apps give
    /// it as [`OneTimeCode::link_of`] makes it of what is typed or scanned.
    pub fn set_one_time_code(&self, note_id: &str, link: Option<&str>) -> Result<()> {
        let value = one_line(link, true)?;
        self.set(note_id, keys::ONE_TIME_CODE, value)
    }

    /// The one-time code of the Login `note_id` (obf-1196), trashed or
    /// not, read from its link ([`OneTimeCode::parse`]); `None` when it is
    /// no Login, holds none or holds a link no code is computed of, which
    /// [`Login::one_time_code`] still holds.
    pub fn one_time_code_of(&self, note_id: &str) -> Result<Option<OneTimeCode>> {
        if !self.is_login(note_id)? {
            return Ok(None);
        }
        Ok(self
            .store
            .current(note_id, keys::ONE_TIME_CODE)?
            .and_then(|link| OneTimeCode::parse(&link).ok()))
    }

    /// The text the Note `note_id` goes out as in an export when it is a
    /// Login (obf-1200): its text as it shows ([`Note::shown_text`]) with
    /// its fields as lines ([`login_export_text`]), the password and the
    /// one-time code only with `secrets`; `None` when it is no Login,
    /// which goes out as its text alone.
    pub fn export_text(&self, note_id: &str, secrets: bool) -> Result<Option<String>> {
        let Some(login) = self.by_note(note_id)? else {
            return Ok(None);
        };
        let Some(note) = Notes::new(self.store).by_id(note_id)? else {
            return Ok(None);
        };
        Ok(Some(login_export_text(
            &note.shown_text(),
            &login,
            &note.text_format,
            secrets,
        )))
    }

    /// How many of the Notes `note_ids` are Logins, each once (obf-1200):
    /// an export of them asks whether their passwords and one-time codes
    /// go along while it is more than 0.
    pub fn holds_logins<S: AsRef<str>>(&self, note_ids: &[S]) -> Result<usize> {
        let mut seen = std::collections::HashSet::new();
        let mut count: usize = 0;
        for id in note_ids {
            let id = id.as_ref();
            if seen.insert(id) && self.is_login(id)? {
                count = count.saturating_add(1);
            }
        }
        Ok(count)
    }

    /// Whether to offer the Area "Passwords" for the Login `note_id` made
    /// just now (obf-1195): it is the only Login in the lists, and
    /// neither it nor its Area is Hidden from AI.
    pub fn offers_passwords_area(&self, note_id: &str) -> Result<bool> {
        if !self.is_login(note_id)? || self.store.is_hidden_from_ai(note_id)? {
            return Ok(false);
        }
        let mut logins: usize = 0;
        for (id, fields) in self.store.current_fields_of_type(note_keys::TYPE_NOTE)? {
            if fields.get(note_keys::TRASHED).is_some() || fields.get(note_keys::MERGED).is_some() {
                continue;
            }
            if parse_list_kind(fields.get(checklist_keys::KIND)).map(|(list, _)| list)
                != Some(keys::LOGIN)
            {
                continue;
            }
            logins = logins.saturating_add(1);
            if id != note_id || logins > 1 {
                return Ok(false);
            }
        }
        Ok(logins == 1)
    }

    /// Makes the Area `name` for passwords (obf-1195), or the first free
    /// name after it ([`Places::free_area_name`], obf-1220): with the icon
    /// `key`, Hidden from AI, the Login `note_id` filed into it when one
    /// is given, all at once. The phone locks it too; the desktop has no
    /// Area Locks.
    pub fn make_passwords_area(&self, name: &str, note_id: Option<&str>) -> Result<Area> {
        let places = Places::new(self.store);
        let area = self.store.batch(|| {
            let area = places.add_area(&places.free_area_name(name)?)?;
            places.set_icon(&area.id, Some("key"))?;
            self.store.set_hidden_from_ai(&area.id, true)?;
            if let Some(note_id) = note_id {
                Notes::new(self.store).file(note_id, &area.id)?;
            }
            Ok(area)
        })?;
        Ok(places.area_by_id(&area.id)?.unwrap_or(area))
    }

    /// Whether to offer the Area `area_id` an Import of passwords made just
    /// now (obf-1199) as an Area for passwords, as the Dart core's
    /// `offersPasswordsAreaFor` and as [`Logins::offers_passwords_area`]
    /// offers one for the first Login: it is there, this Device may hide
    /// it from AI, and it is not Hidden from AI yet.
    pub fn offers_passwords_area_for(&self, area_id: &str) -> Result<bool> {
        Ok(Places::new(self.store).area_by_id(area_id)?.is_some()
            && self.store.may_hide_from_ai(area_id)?
            && !self.store.is_hidden_from_ai(area_id)?)
    }

    /// Makes the Area `area_id` one for passwords (obf-1199), as
    /// [`Logins::make_passwords_area`] makes a new one: with the icon
    /// `key` and Hidden from AI, at once. The phone locks it too; the
    /// desktop has no Area Locks.
    pub fn make_passwords_area_of(&self, area_id: &str) -> Result<Area> {
        let places = Places::new(self.store);
        let Some(area) = places.area_by_id(area_id)? else {
            return Err(Error::Invalid(format!("no Area {area_id}")));
        };
        self.store.batch(|| {
            places.set_icon(area_id, Some("key"))?;
            self.store.set_hidden_from_ai(area_id, true)
        })?;
        Ok(places.area_by_id(area_id)?.unwrap_or(area))
    }

    fn require_changeable(&self, note_id: &str) -> Result<Note> {
        let note = Notes::new(self.store).by_id(note_id)?;
        match note {
            Some(note) if self.may_change(note_id)? => Ok(note),
            _ => Err(Error::Invalid(format!(
                "the Login {note_id} may not be changed here"
            ))),
        }
    }

    fn set(&self, note_id: &str, field: &str, value: Option<String>) -> Result<()> {
        self.require_changeable(note_id)?;
        if self.store.current(note_id, field)? == value {
            return Ok(());
        }
        self.store
            .append(note_id, field, value.as_deref(), None)
            .map(drop)
    }
}

/// What a password made by [`generate_password`] may hold (obf-1195):
/// its length and which characters, each kind switched on or off.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct PasswordRules {
    /// Its length, [`Self::MIN_LENGTH`] to [`Self::MAX_LENGTH`].
    pub length: usize,
    pub letters: bool,
    pub digits: bool,
    pub signs: bool,
}

impl PasswordRules {
    pub const DEFAULT_LENGTH: usize = 20;
    pub const MIN_LENGTH: usize = 4;
    pub const MAX_LENGTH: usize = 128;

    /// The letters, the digits and the signs a password is made of, the
    /// same as the Dart core's: signs every site takes, none that a
    /// text, a table or a shell reads as a mark.
    pub const LETTER_CHARS: &str = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ";
    pub const DIGIT_CHARS: &str = "0123456789";
    pub const SIGN_CHARS: &str = "!#$%&*+-.:=?@^_~";

    /// The kinds switched on, as their characters.
    pub fn kinds(&self) -> Vec<&'static str> {
        [
            (self.letters, Self::LETTER_CHARS),
            (self.digits, Self::DIGIT_CHARS),
            (self.signs, Self::SIGN_CHARS),
        ]
        .into_iter()
        .filter_map(|(on, chars)| on.then_some(chars))
        .collect()
    }
}

impl Default for PasswordRules {
    fn default() -> Self {
        PasswordRules {
            length: Self::DEFAULT_LENGTH,
            letters: true,
            digits: true,
            signs: true,
        }
    }
}

/// A new password by `rules` (obf-1195), as the Dart core's
/// `generatePassword`: each character drawn alike from the kinds
/// switched on, from the system's secure random source, and drawn again
/// until it holds one of each kind. Refused for a length out of range
/// and with no kind on.
pub fn generate_password(rules: &PasswordRules) -> Result<String> {
    generate_password_with(rules, &mut |bytes| {
        getrandom::fill(bytes).map_err(|e| Error::Invalid(format!("random: {e}")))
    })
}

/// [`generate_password`] with the random bytes from `fill`.
pub fn generate_password_with(
    rules: &PasswordRules,
    fill: &mut dyn FnMut(&mut [u8]) -> Result<()>,
) -> Result<String> {
    let kinds = rules.kinds();
    if kinds.is_empty() {
        return Err(Error::Invalid("no kind of character".into()));
    }
    if !(PasswordRules::MIN_LENGTH..=PasswordRules::MAX_LENGTH).contains(&rules.length) {
        return Err(Error::Invalid(format!(
            "a length of {} is not {} to {}",
            rules.length,
            PasswordRules::MIN_LENGTH,
            PasswordRules::MAX_LENGTH
        )));
    }
    let alphabet: Vec<u8> = kinds.concat().into_bytes();
    // The bytes below it are as many of each character, so each is drawn
    // alike.
    let fair = 256_usize.saturating_sub(256_usize.checked_rem(alphabet.len()).unwrap_or_default());
    let mut random = [0u8; 64];
    loop {
        let mut password = String::with_capacity(rules.length);
        while password.len() < rules.length {
            fill(&mut random)?;
            for &byte in &random {
                if usize::from(byte) >= fair || password.len() == rules.length {
                    continue;
                }
                if let Some(&c) = alphabet.get(
                    usize::from(byte)
                        .checked_rem(alphabet.len())
                        .unwrap_or_default(),
                ) {
                    password.push(char::from(c));
                }
            }
        }
        if kinds
            .iter()
            .all(|kind| password.chars().any(|c| kind.contains(c)))
        {
            return Ok(password);
        }
    }
}

#[cfg(test)]
mod export_tests;
#[cfg(test)]
mod tests;
