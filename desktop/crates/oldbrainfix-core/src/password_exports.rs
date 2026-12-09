//! Reading the CSV exports of password managers (obf-1199, ADR 0036), as
//! the Dart core's `password_exports.dart`, by a reader written by hand:
//! the same text reads as the same Logins in both cores. Each export is
//! known by the columns of its header row.

use crate::imports::ImportedLogin;
use crate::logins::{host_of, keys as login_keys};
use crate::transcript_prompts::dart_trim;

/// The password managers whose CSV export an Import of passwords takes,
/// as the Dart core's `PasswordExport`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum PasswordExport {
    /// Chrome and Google Password Manager: `name,url,username,password`
    /// and `note`.
    Chrome,
    /// Firefox: `url,username,password,httpRealm,formActionOrigin,guid`
    /// and its times.
    Firefox,
    /// Apple Passwords: `Title,URL,Username,Password,Notes,OTPAuth`.
    Apple,
    /// Bitwarden: `folder,favorite,type,name,notes,fields,reprompt,`
    /// `login_uri,login_username,login_password,login_totp`.
    Bitwarden,
    /// KeePassXC: `Group,Title,Username,Password,URL,Notes,TOTP,Icon,`
    /// `Last Modified,Created`.
    KeepassXc,
    /// KeePass 2: `Account,Login Name,Password,Web Site,Comments`.
    Keepass,
}

impl PasswordExport {
    /// Its name as the Dart core's enum names it.
    pub fn name(self) -> &'static str {
        match self {
            PasswordExport::Chrome => "chrome",
            PasswordExport::Firefox => "firefox",
            PasswordExport::Apple => "apple",
            PasswordExport::Bitwarden => "bitwarden",
            PasswordExport::KeepassXc => "keepassxc",
            PasswordExport::Keepass => "keepass",
        }
    }
}

/// One Login a row of a password export becomes: its `name` and
/// `description`, its Note's text, and its fields.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ExportedLogin {
    pub name: String,
    pub description: String,
    pub login: ImportedLogin,
}

/// What a password export reads as: which `export` it is, the Logins its
/// rows become in their order, and the rows skipped.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct PasswordRows {
    pub export: PasswordExport,
    pub logins: Vec<ExportedLogin>,
    /// Rows skipped as they hold neither a password nor an address.
    pub no_secret: usize,
    /// Rows skipped as they are no Login: Bitwarden's notes, and rows
    /// whose username, password or one-time code runs over several lines.
    pub not_login: usize,
}

/// The columns of one export, in lower case: `known` are those its header
/// row holds all of, the others where each part of a Login is.
struct Format {
    export: PasswordExport,
    known: &'static [&'static str],
    name: Option<&'static str>,
    url: &'static str,
    username: &'static str,
    password: &'static str,
    notes: Option<&'static str>,
    otp: Option<&'static str>,
    group: Option<&'static str>,
    fields: Option<&'static str>,
    kind: Option<&'static str>,
}

/// The exports in the order they are tried, the one with the most
/// columns of its own first: Firefox's three are among Chrome's, and
/// Apple's among KeePassXC's.
static FORMATS: [Format; 6] = [
    Format {
        export: PasswordExport::Bitwarden,
        known: &[
            "type",
            "name",
            "login_uri",
            "login_username",
            "login_password",
        ],
        name: Some("name"),
        url: "login_uri",
        username: "login_username",
        password: "login_password",
        notes: Some("notes"),
        otp: Some("login_totp"),
        group: Some("folder"),
        fields: Some("fields"),
        kind: Some("type"),
    },
    Format {
        export: PasswordExport::Firefox,
        known: &[
            "url",
            "username",
            "password",
            "httprealm",
            "formactionorigin",
        ],
        name: None,
        url: "url",
        username: "username",
        password: "password",
        notes: None,
        otp: None,
        group: None,
        fields: None,
        kind: None,
    },
    Format {
        export: PasswordExport::KeepassXc,
        known: &["group", "title", "username", "password", "url", "notes"],
        name: Some("title"),
        url: "url",
        username: "username",
        password: "password",
        notes: Some("notes"),
        otp: Some("totp"),
        group: Some("group"),
        fields: None,
        kind: None,
    },
    Format {
        export: PasswordExport::Apple,
        known: &["title", "url", "username", "password", "otpauth"],
        name: Some("title"),
        url: "url",
        username: "username",
        password: "password",
        notes: Some("notes"),
        otp: Some("otpauth"),
        group: None,
        fields: None,
        kind: None,
    },
    Format {
        export: PasswordExport::Keepass,
        known: &["account", "login name", "password", "web site"],
        name: Some("account"),
        url: "web site",
        username: "login name",
        password: "password",
        notes: Some("comments"),
        otp: None,
        group: None,
        fields: None,
        kind: None,
    },
    Format {
        export: PasswordExport::Chrome,
        known: &["name", "url", "username", "password"],
        name: Some("name"),
        url: "url",
        username: "username",
        password: "password",
        notes: Some("note"),
        otp: None,
        group: None,
        fields: None,
        kind: None,
    },
];

/// What Chrome writes before an Android app's package, after a hash of
/// its certificate and `@`.
const ANDROID_SCHEME: &str = "android://";

/// The rows of the CSV `text` (RFC 4180), its line breaks `\n`, as the
/// Dart core's `PasswordExports.records`: fields apart by commas, a field
/// starting with a quote running to the next quote not doubled, `""` a
/// quote, line breaks and commas inside it kept. What follows a closing
/// quote up to the next comma is kept as written, and a quote that does
/// not start a field is a quote. A last line without a line break is a
/// row too; a quote never closed runs to the end.
pub fn records(text: &str) -> Vec<Vec<String>> {
    records_with(text, b',')
}

/// The rows of the CSV `text` as [`records`] reads them, its fields apart
/// by `separator`: one ASCII character other than a quote and LF, as a
/// bank statement's `;` and tab (obf-1247), the Dart core's `records`
/// with its `separator`.
pub fn records_with(text: &str, separator: u8) -> Vec<Vec<String>> {
    let bytes = text.as_bytes();
    let apart = char::from(separator);
    let mut records = Vec::new();
    let mut record: Vec<String> = Vec::new();
    let mut field = String::new();
    // Whether the next character starts a field.
    let mut start = true;
    let mut i = 0;
    while let Some(&c) = bytes.get(i) {
        match c {
            b'"' if start => {
                i = i.saturating_add(1);
                loop {
                    let rest = text.get(i..).unwrap_or_default();
                    let Some(q) = rest.find('"').map(|q| i.saturating_add(q)) else {
                        field.push_str(rest);
                        i = bytes.len();
                        break;
                    };
                    field.push_str(text.get(i..q).unwrap_or_default());
                    if bytes.get(q.saturating_add(1)) == Some(&b'"') {
                        field.push('"');
                        i = q.saturating_add(2);
                        continue;
                    }
                    i = q.saturating_add(1);
                    break;
                }
                start = false;
            }
            c if c == separator => {
                record.push(std::mem::take(&mut field));
                start = true;
                i = i.saturating_add(1);
            }
            b'\n' => {
                record.push(std::mem::take(&mut field));
                records.push(std::mem::take(&mut record));
                start = true;
                i = i.saturating_add(1);
            }
            _ => {
                let rest = text.get(i..).unwrap_or_default();
                let end = rest
                    .find([apart, '\n'])
                    .map_or(bytes.len(), |e| i.saturating_add(e));
                field.push_str(text.get(i..end).unwrap_or_default());
                start = false;
                i = end;
            }
        }
    }
    if !start || !record.is_empty() {
        record.push(field);
        records.push(record);
    }
    records
}

/// The export whose columns the `header` row holds, each named in any
/// case of its ASCII letters and with blanks around it; `None` for none.
pub fn export_of(header: &[String]) -> Option<PasswordExport> {
    format_of(header).map(|f| f.export)
}

fn format_of(header: &[String]) -> Option<&'static Format> {
    let columns: Vec<String> = header.iter().map(|c| column(c)).collect();
    FORMATS
        .iter()
        .find(|f| f.known.iter().all(|k| columns.iter().any(|c| c == k)))
}

/// The Logins the password export `text` holds (obf-1199), as the Dart
/// core's `PasswordExports.read`: its first row that is not blank names
/// the columns, by which the export is known; each row after it becomes
/// a Login, in their order. Its name is the name or title, its lines
/// broken into one, else the host of its first address; its description
/// the notes, then Bitwarden's own fields, then the folder or group, each
/// without blank lines at its ends. Its username and one-time code are
/// trimmed, its password kept as written; its addresses are each line of
/// the address, for Bitwarden each part apart by commas too, trimmed,
/// each once, Chrome's `android://<hash>@<package>/` as
/// `androidapp://<package>`. A blank row is left out; a row of another
/// kind than a login (Bitwarden's notes), or with a username, password
/// or one-time code of several lines, is skipped as
/// [`PasswordRows::not_login`]; one with neither a password nor an
/// address as [`PasswordRows::no_secret`]. `None` when no row names the
/// columns of an export known here.
pub fn read(text: &str) -> Option<PasswordRows> {
    let rows: Vec<Vec<String>> = records(text)
        .into_iter()
        .filter(|r| !r.iter().all(|f| dart_trim(f).is_empty()))
        .collect();
    let (header, rows) = rows.split_first()?;
    let format = format_of(header)?;
    let mut at: Vec<(String, usize)> = Vec::new();
    for (i, name) in header.iter().enumerate() {
        let name = column(name);
        if !at.iter().any(|(c, _)| *c == name) {
            at.push((name, i));
        }
    }
    let cell = |row: &[String], column: Option<&str>| -> String {
        column
            .and_then(|column| at.iter().find(|(c, _)| c == column))
            .and_then(|(_, i)| row.get(*i))
            .cloned()
            .unwrap_or_default()
    };
    let mut out = PasswordRows {
        export: format.export,
        logins: Vec::new(),
        no_secret: 0,
        not_login: 0,
    };
    for row in rows {
        let kind = dart_trim(&cell(row, format.kind)).to_ascii_lowercase();
        if !kind.is_empty() && kind != "login" {
            out.not_login = out.not_login.saturating_add(1);
            continue;
        }
        let username = dart_trim(&cell(row, Some(format.username))).to_string();
        let password = cell(row, Some(format.password));
        let code = dart_trim(&cell(row, format.otp)).to_string();
        if username.contains('\n') || password.contains('\n') || code.contains('\n') {
            out.not_login = out.not_login.saturating_add(1);
            continue;
        }
        let addresses = addresses(
            &cell(row, Some(format.url)),
            format.export == PasswordExport::Bitwarden,
        );
        if password.is_empty() && addresses.is_empty() {
            out.no_secret = out.no_secret.saturating_add(1);
            continue;
        }
        let mut name = dart_trim(&cell(row, format.name).replace('\n', " ")).to_string();
        if name.is_empty() {
            name = host_of(&addresses);
        }
        let description: Vec<String> = [
            cell(row, format.notes),
            cell(row, format.fields),
            cell(row, format.group),
        ]
        .iter()
        .map(|part| unpadded(part))
        .filter(|kept| !kept.is_empty())
        .collect();
        out.logins.push(ExportedLogin {
            name,
            description: description.join("\n"),
            login: ImportedLogin {
                username: (!username.is_empty()).then_some(username),
                password: (!password.is_empty()).then_some(password),
                addresses,
                one_time_code: (!code.is_empty()).then_some(code),
            },
        });
    }
    Some(out)
}

/// The addresses of the cell `value`: each of its lines, with `commas`
/// each part apart by commas, trimmed, an app's as [`app`] reads it,
/// those empty and those twice left out.
fn addresses(value: &str, commas: bool) -> Vec<String> {
    let mut out: Vec<String> = Vec::new();
    for line in value.split('\n') {
        let parts: Vec<&str> = if commas {
            line.split(',').collect()
        } else {
            vec![line]
        };
        for part in parts {
            let address = app(dart_trim(part));
            if !address.is_empty() && !out.contains(&address) {
                out.push(address);
            }
        }
    }
    out
}

/// `address` as an app's when it is Chrome's
/// `android://<hash>@<package>/`: `androidapp://` and the package; else
/// as it is.
fn app(address: &str) -> String {
    let Some(rest) = address
        .get(..ANDROID_SCHEME.len())
        .filter(|scheme| scheme.eq_ignore_ascii_case(ANDROID_SCHEME))
        .and_then(|_| address.get(ANDROID_SCHEME.len()..))
    else {
        return address.to_string();
    };
    let mut package = rest;
    if let Some(at) = package.rfind('@') {
        package = package.get(at.saturating_add(1)..).unwrap_or_default();
    }
    if let Some(slash) = package.find('/') {
        package = package.get(..slash).unwrap_or_default();
    }
    let package = dart_trim(package);
    if package.is_empty() {
        address.to_string()
    } else {
        format!("{}{package}", login_keys::APP_SCHEME)
    }
}

/// `text` without its blank lines at its start and its end.
fn unpadded(text: &str) -> String {
    let lines: Vec<&str> = text.split('\n').collect();
    let start = lines
        .iter()
        .position(|l| !dart_trim(l).is_empty())
        .unwrap_or(lines.len());
    let end = lines
        .iter()
        .rposition(|l| !dart_trim(l).is_empty())
        .map_or(start, |e| e.saturating_add(1));
    lines.get(start..end).unwrap_or_default().join("\n")
}

/// A column's name as the exports are matched by it: without blanks
/// around it, its ASCII letters in lower case.
fn column(name: &str) -> String {
    dart_trim(name).to_ascii_lowercase()
}

#[cfg(test)]
mod tests;
