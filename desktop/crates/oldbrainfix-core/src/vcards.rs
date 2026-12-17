//! People from and to vCard files and the phone's contacts (obf-1242,
//! ADR 0077): a vCard 2.1, 3.0 or 4.0 file read into [`PersonCard`]s,
//! and Persons written as one vCard 3.0 file. A card made a Person lands
//! in the Area for people; nothing stays linked to where it came from.
//! The Dart core reads and writes the same, byte for byte
//! (`vcards.dart`, the fixtures `vcards.json` and `person-cards`).

use std::collections::BTreeMap;

use base64::Engine;
use base64::engine::general_purpose::STANDARD as BASE64;
use serde_json::{Value, json};

use crate::Result;
use crate::checklists::{keys as checklist_keys, parse_list_kind};
use crate::imports::ImportProgress;
use crate::note_kinds;
use crate::notes::{Notes, keys as note_keys};
use crate::person_notes::{
    Birthday, PersonAddress, PersonEmail, PersonNote, PersonNotes, PersonPhone, keys, one_line,
    street_of,
};
use crate::places::{Area, Places, Stopping};
use crate::store::{Store, utf16_cmp};

/// The largest vCard file read, pictures and all.
pub const MAX_BYTES: usize = 32 << 20;

/// One person as a vCard holds them: what a Person keeps of them, its
/// name the Note's Name and its notes the Note's Description.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct PersonCard {
    /// The name shown, of one line, never empty.
    pub name: String,
    /// The notes on them; empty for none.
    pub notes: String,
    pub prefix: Option<String>,
    pub given_name: Option<String>,
    pub middle_name: Option<String>,
    pub family_name: Option<String>,
    pub suffix: Option<String>,
    pub birthday: Option<Birthday>,
    pub phones: Vec<PersonPhone>,
    pub emails: Vec<PersonEmail>,
    pub addresses: Vec<PersonAddress>,
    pub company: Option<String>,
    pub role: Option<String>,
    pub website: Option<String>,
    /// The picture, a JPEG or PNG; `None` for none.
    pub photo: Option<Vec<u8>>,
}

impl PersonCard {
    /// It as the fixtures hold it, keys sorted, the photo in Base64.
    pub fn to_json(&self) -> Value {
        json!({
            "addresses": self.addresses.iter().map(PersonAddress::to_json).collect::<Vec<_>>(),
            "birthday": self.birthday.map(|b| b.value()),
            "company": self.company,
            "emails": self.emails.iter().map(PersonEmail::to_json).collect::<Vec<_>>(),
            "familyName": self.family_name,
            "givenName": self.given_name,
            "middleName": self.middle_name,
            "name": self.name,
            "notes": self.notes,
            "phones": self.phones.iter().map(PersonPhone::to_json).collect::<Vec<_>>(),
            "photo": self.photo.as_ref().map(|p| BASE64.encode(p)),
            "prefix": self.prefix,
            "role": self.role,
            "suffix": self.suffix,
            "website": self.website,
        })
    }
}

/// What a vCard file held: its `cards`, and how many cards were
/// `skipped` as they named nobody.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct VCardsRead {
    pub cards: Vec<PersonCard>,
    pub skipped: usize,
}

/// The text of the vCard file `bytes`: UTF-8, else Latin-1, a byte order
/// mark at its start left out.
pub fn decode(bytes: &[u8]) -> String {
    let text = match std::str::from_utf8(bytes) {
        Ok(text) => text.to_string(),
        Err(_) => bytes.iter().map(|&b| char::from(b)).collect(),
    };
    match text.strip_prefix('\u{FEFF}') {
        Some(rest) => rest.to_string(),
        None => text,
    }
}

/// The cards of the vCard text `text`, in their order: version 2.1, 3.0
/// or 4.0, lines folded or not, Quoted-Printable values, labels of
/// Apple's `X-ABLabel`. A card naming nobody (no FN, N, ORG, email or
/// phone) is skipped and counted; values that are not what they say are
/// left out; a picture is taken only from the card itself, a JPEG or
/// PNG, never fetched.
pub fn read(text: &str) -> VCardsRead {
    let mut out = VCardsRead::default();
    let mut open: Option<Vec<Property>> = None;
    for line in unfold(text) {
        let Some(property) = Property::parse(&line) else {
            continue;
        };
        let is_card = upper(property.raw.trim()) == "VCARD";
        if property.name == "BEGIN" && is_card {
            open = Some(Vec::new());
            continue;
        }
        if property.name == "END" && is_card {
            if let Some(properties) = open.take() {
                match card(&properties) {
                    Some(card) => out.cards.push(card),
                    None => out.skipped = out.skipped.saturating_add(1),
                }
            }
            continue;
        }
        if let Some(properties) = open.as_mut() {
            properties.push(property);
        }
    }
    out
}

/// The labels of a phone number written as vCard types.
const PHONE_TYPES: [(&str, &str); 6] = [
    ("mobile", "CELL"),
    ("cell", "CELL"),
    ("home", "HOME"),
    ("work", "WORK"),
    ("fax", "FAX"),
    ("pager", "PAGER"),
];

/// The labels of an email or postal address written as vCard types.
const PLACE_TYPES: [(&str, &str); 2] = [("home", "HOME"), ("work", "WORK")];

/// The vCard types read as the label of a phone number.
const PHONE_LABELS: [(&str, &str); 5] = [
    ("CELL", "mobile"),
    ("HOME", "home"),
    ("WORK", "work"),
    ("FAX", "fax"),
    ("PAGER", "pager"),
];

/// The vCard types read as the label of an email or postal address.
const PLACE_LABELS: [(&str, &str); 2] = [("HOME", "home"), ("WORK", "work")];

fn lookup<'a>(table: &[(&str, &'a str)], key: &str) -> Option<&'a str> {
    table.iter().find(|(k, _)| *k == key).map(|(_, v)| *v)
}

/// The vCard 3.0 file of `cards`, in their order: CRLF line ends, lines
/// folded at 75 octets, labels that are no vCard type as Apple's
/// `X-ABLabel`, a birthday without its year as `--MM-DD`.
pub fn write(cards: &[PersonCard]) -> String {
    let mut out = String::new();
    for card in cards {
        let part = |p: &Option<String>| escape(p.as_deref().unwrap_or(""));
        let mut lines = vec![
            "BEGIN:VCARD".to_string(),
            "VERSION:3.0".to_string(),
            format!("FN:{}", escape(&card.name)),
            format!(
                "N:{}",
                [
                    part(&card.family_name),
                    part(&card.given_name),
                    part(&card.middle_name),
                    part(&card.prefix),
                    part(&card.suffix),
                ]
                .join(";")
            ),
        ];
        if let Some(c) = &card.company {
            lines.push(format!("ORG:{}", escape(c)));
        }
        if let Some(r) = &card.role {
            lines.push(format!("TITLE:{}", escape(r)));
        }
        if let Some(b) = &card.birthday {
            lines.push(format!("BDAY:{}", b.value()));
        }
        let mut group: usize = 0;
        let mut labelled = |lines: &mut Vec<String>,
                            property: &str,
                            label: &str,
                            value: String,
                            types: &[(&str, &str)]| {
            let words: Vec<String> = label
                .split(' ')
                .filter(|w| !w.is_empty())
                .map(str::to_ascii_lowercase)
                .collect();
            if words.iter().all(|w| lookup(types, w).is_some()) {
                let mut named: Vec<&str> = Vec::new();
                for w in &words {
                    let ty = lookup(types, w).unwrap_or("");
                    if !named.contains(&ty) {
                        named.push(ty);
                    }
                }
                let head = if named.is_empty() {
                    String::new()
                } else {
                    format!(";TYPE={}", named.join(","))
                };
                lines.push(format!("{property}{head}:{value}"));
                return;
            }
            group = group.saturating_add(1);
            lines.push(format!("item{group}.{property}:{value}"));
            lines.push(format!("item{group}.X-ABLabel:{}", escape(label)));
        };
        for p in &card.phones {
            labelled(&mut lines, "TEL", &p.label, escape(&p.number), &PHONE_TYPES);
        }
        for e in &card.emails {
            labelled(
                &mut lines,
                "EMAIL",
                &e.label,
                escape(&e.address),
                &PLACE_TYPES,
            );
        }
        for a in &card.addresses {
            let parts = [
                "",
                "",
                a.street.as_str(),
                a.locality.as_str(),
                a.region.as_str(),
                a.postal_code.as_str(),
                a.country.as_str(),
            ]
            .map(escape)
            .join(";");
            labelled(&mut lines, "ADR", &a.label, parts, &PLACE_TYPES);
        }
        if let Some(w) = &card.website {
            lines.push(format!("URL:{w}"));
        }
        if !card.notes.is_empty() {
            lines.push(format!("NOTE:{}", escape(&card.notes)));
        }
        if let Some(p) = &card.photo
            && let Some(ty) = picture_type(p)
        {
            lines.push(format!("PHOTO;ENCODING=b;TYPE={ty}:{}", BASE64.encode(p)));
        }
        lines.push("END:VCARD".to_string());
        for line in &lines {
            fold(line, &mut out);
        }
    }
    out
}

/// `text` split at each `\r\n`, `\r` or `\n`.
fn split_breaks(text: &str) -> Vec<&str> {
    let mut lines = Vec::new();
    let mut start = 0;
    let bytes = text.as_bytes();
    let mut i = 0;
    while i < bytes.len() {
        match bytes.get(i) {
            Some(b'\r') => {
                lines.push(text.get(start..i).unwrap_or_default());
                i = i.saturating_add(if bytes.get(i.saturating_add(1)) == Some(&b'\n') {
                    2
                } else {
                    1
                });
                start = i;
            }
            Some(b'\n') => {
                lines.push(text.get(start..i).unwrap_or_default());
                i = i.saturating_add(1);
                start = i;
            }
            _ => i = i.saturating_add(1),
        }
    }
    lines.push(text.get(start..).unwrap_or_default());
    lines
}

/// The logical lines of `text`: a line starting with a space or a tab
/// goes on the one before without it, as does the line after one of a
/// Quoted-Printable value ending in `=`, without the `=`. Empty lines are
/// left out.
fn unfold(text: &str) -> Vec<String> {
    let mut lines: Vec<String> = Vec::new();
    for line in split_breaks(text) {
        if let Some(last) = lines.last_mut() {
            if soft_break(last) {
                last.pop();
                last.push_str(line);
                continue;
            }
            if let Some(rest) = line.strip_prefix([' ', '\t']) {
                last.push_str(rest);
                continue;
            }
        }
        lines.push(line.to_string());
    }
    lines.retain(|l| !l.is_empty());
    lines
}

/// Whether `line` is a Quoted-Printable value going on in the next.
fn soft_break(line: &str) -> bool {
    if !line.ends_with('=') {
        return false;
    }
    match line.find(':') {
        Some(colon) if colon > 0 => {
            upper(line.get(..colon).unwrap_or_default()).contains("QUOTED-PRINTABLE")
        }
        _ => false,
    }
}

/// The card of `properties`; `None` when it names nobody.
fn card(properties: &[Property]) -> Option<PersonCard> {
    let mut labels: BTreeMap<String, String> = BTreeMap::new();
    for p in properties {
        if p.name == "X-ABLABEL"
            && let Some(group) = &p.group
        {
            labels
                .entry(group.clone())
                .or_insert_with(|| apple_label(&p.text));
        }
    }
    let first = |name: &str| {
        properties
            .iter()
            .filter(|p| p.name == name)
            .find_map(|p| one_line_of(&unescape(&p.text)))
    };
    let label_of = |p: &Property, known: &[(&str, &str)]| -> String {
        if let Some(group) = &p.group
            && let Some(label) = labels.get(group)
        {
            return label.clone();
        }
        let mut words: Vec<&str> = Vec::new();
        for ty in p.types() {
            if let Some(word) = lookup(known, &ty)
                && !words.contains(&word)
            {
                words.push(word);
            }
        }
        words.join(" ")
    };
    let mut name_parts: Option<Vec<String>> = None;
    let mut company: Option<String> = None;
    let mut notes: Option<String> = None;
    let mut birthday: Option<Birthday> = None;
    let mut photo: Option<Vec<u8>> = None;
    let mut phones = Vec::new();
    let mut emails = Vec::new();
    let mut addresses = Vec::new();
    for p in properties {
        match p.name.as_str() {
            "N" if name_parts.is_none() => name_parts = Some(components(&p.text)),
            "ORG" if company.is_none() => {
                company = components(&p.text).first().and_then(|c| one_line_of(c));
            }
            "NOTE" if notes.is_none() => {
                let text = unescape(&p.text).replace("\r\n", "\n").replace('\r', "\n");
                let text = text.trim();
                if !text.is_empty() {
                    notes = Some(text.to_string());
                }
            }
            "BDAY" if birthday.is_none() => birthday = birthday_of(p),
            "PHOTO" if photo.is_none() => photo = photo_of(p),
            "TEL" => {
                let mut number = unescape(&p.text);
                if number.to_ascii_lowercase().starts_with("tel:") {
                    number = number.get(4..).unwrap_or_default().to_string();
                }
                if let Some(n) = one_line_of(&number) {
                    phones.push(PersonPhone {
                        label: label_of(p, &PHONE_LABELS),
                        number: n,
                    });
                }
            }
            "EMAIL" => {
                if let Some(address) = one_line_of(&unescape(&p.text)) {
                    emails.push(PersonEmail {
                        label: label_of(p, &PLACE_LABELS),
                        address,
                    });
                }
            }
            "ADR" => {
                let parts = components(&p.text);
                let part = |i: usize| {
                    parts
                        .get(i)
                        .and_then(|s| one_line_of(s))
                        .unwrap_or_default()
                };
                let street = street_of(
                    &[2, 1, 0]
                        .iter()
                        .filter_map(|&i| parts.get(i).map(String::as_str))
                        .collect::<Vec<_>>()
                        .join("\n"),
                );
                let address = PersonAddress {
                    label: label_of(p, &PLACE_LABELS),
                    street,
                    locality: part(3),
                    region: part(4),
                    postal_code: part(5),
                    country: part(6),
                };
                if !address.is_empty() {
                    addresses.push(address);
                }
            }
            _ => {}
        }
    }
    let name_part = |i: usize| {
        name_parts
            .as_ref()
            .and_then(|parts| parts.get(i))
            .and_then(|s| one_line_of(s))
    };
    let family = name_part(0);
    let given = name_part(1);
    let middle = name_part(2);
    let prefix = name_part(3);
    let suffix = name_part(4);
    let from_parts = [&prefix, &given, &middle, &family, &suffix]
        .into_iter()
        .flatten()
        .cloned()
        .collect::<Vec<_>>()
        .join(" ");
    let name = first("FN")
        .or_else(|| (!from_parts.is_empty()).then_some(from_parts))
        .or_else(|| company.clone())
        .or_else(|| emails.first().map(|e: &PersonEmail| e.address.clone()))
        .or_else(|| phones.first().map(|p: &PersonPhone| p.number.clone()))?;
    Some(PersonCard {
        name,
        notes: notes.unwrap_or_default(),
        prefix,
        given_name: given,
        middle_name: middle,
        family_name: family,
        suffix,
        birthday,
        phones,
        emails,
        addresses,
        company,
        role: first("TITLE").or_else(|| first("ROLE")),
        website: first("URL"),
        photo,
    })
}

/// The birthday of the BDAY `p`: `YYYY-MM-DD` or `YYYYMMDD`, or
/// `--MM-DD` or `--MMDD` without the year, a time after it left out; the
/// year Apple's `X-APPLE-OMIT-YEAR` names is none. `None` for a value
/// that is no day.
fn birthday_of(p: &Property) -> Option<Birthday> {
    let mut value = p.text.trim();
    if !value.is_ascii() {
        return None;
    }
    if let Some(t) = value.find('T')
        && t > 0
    {
        value = value.get(..t).unwrap_or_default();
    }
    let mut yearless = false;
    let digits: Option<String> = if let Some(rest) = value.strip_prefix("--") {
        yearless = true;
        let rest = if rest.len() == 5 && rest.as_bytes().get(2) == Some(&b'-') {
            format!(
                "{}{}",
                rest.get(..2).unwrap_or_default(),
                rest.get(3..).unwrap_or_default()
            )
        } else {
            rest.to_string()
        };
        (rest.len() == 4).then(|| format!("0000{rest}"))
    } else if value.len() == 10
        && value.as_bytes().get(4) == Some(&b'-')
        && value.as_bytes().get(7) == Some(&b'-')
    {
        Some(format!(
            "{}{}{}",
            value.get(..4).unwrap_or_default(),
            value.get(5..7).unwrap_or_default(),
            value.get(8..).unwrap_or_default()
        ))
    } else if value.len() == 8 {
        Some(value.to_string())
    } else {
        None
    };
    let digits = digits?;
    if digits.len() != 8 || !digits.bytes().all(|b| b.is_ascii_digit()) {
        return None;
    }
    let year = digits.get(..4).unwrap_or_default();
    let omit = p.param("X-APPLE-OMIT-YEAR");
    let birthday = Birthday {
        year: if yearless || omit == Some(year) {
            None
        } else {
            Some(year.parse().ok()?)
        },
        month: digits.get(4..6).unwrap_or_default().parse().ok()?,
        day: digits.get(6..).unwrap_or_default().parse().ok()?,
    };
    birthday.is_valid().then_some(birthday)
}

/// The picture of the PHOTO `p`: Base64 in the card, by its ENCODING or
/// as a `data:` address; a JPEG or PNG up to [`MAX_BYTES`]; `None` for
/// anything else.
fn photo_of(p: &Property) -> Option<Vec<u8>> {
    let encoding = upper(p.param("ENCODING").unwrap_or(""));
    let coded: &str = if encoding == "B" || encoding == "BASE64" {
        &p.raw
    } else if p.raw.to_ascii_lowercase().starts_with("data:") {
        let comma = p.raw.find(',')?;
        if comma == 0
            || !p
                .raw
                .get(..comma)
                .unwrap_or_default()
                .to_ascii_lowercase()
                .ends_with(";base64")
        {
            return None;
        }
        p.raw.get(comma.saturating_add(1)..).unwrap_or_default()
    } else {
        return None;
    };
    let mut clean: String = coded
        .chars()
        .filter(|c| !matches!(c, ' ' | '\t' | '\r' | '\n'))
        .collect();
    if clean.len() % 4 == 1 {
        return None;
    }
    while !clean.len().is_multiple_of(4) {
        clean.push('=');
    }
    let body = clean.trim_end_matches('=');
    if clean.len().saturating_sub(body.len()) > 2
        || !body
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'+' || b == b'/')
    {
        return None;
    }
    let bytes = BASE64.decode(clean.as_bytes()).ok()?;
    (bytes.len() <= MAX_BYTES && picture_type(&bytes).is_some()).then_some(bytes)
}

/// `JPEG` or `PNG` by the first bytes of `bytes`; `None` for neither.
fn picture_type(bytes: &[u8]) -> Option<&'static str> {
    if bytes.starts_with(&[0xFF, 0xD8, 0xFF]) {
        Some("JPEG")
    } else if bytes.starts_with(&[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) {
        Some("PNG")
    } else {
        None
    }
}

/// Apple's label `text` (`_$!<Mobile>!$_` for its own, else as typed),
/// unescaped and of one line; empty for none.
fn apple_label(text: &str) -> String {
    let label = unescape(text);
    let label = match label
        .strip_prefix("_$!<")
        .and_then(|l| l.strip_suffix(">!$_"))
    {
        Some(inner) => inner.to_string(),
        None => label,
    };
    one_line_of(&label).unwrap_or_default()
}

/// The parts of a structured value `text`, split at each `;` not
/// escaped, each unescaped; at least one.
fn components(text: &str) -> Vec<String> {
    let mut parts = Vec::new();
    let mut part = String::new();
    let mut escaped = false;
    for c in text.chars() {
        if escaped {
            part.push('\\');
            part.push(c);
            escaped = false;
        } else if c == '\\' {
            escaped = true;
        } else if c == ';' {
            parts.push(unescape(&part));
            part.clear();
        } else {
            part.push(c);
        }
    }
    if escaped {
        part.push('\\');
    }
    parts.push(unescape(&part));
    parts
}

/// `text` with its escapes read: `\n` and `\N` a line break, any other
/// escaped character itself.
fn unescape(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    let mut escaped = false;
    for c in text.chars() {
        if escaped {
            out.push(if c == 'n' || c == 'N' { '\n' } else { c });
            escaped = false;
        } else if c == '\\' {
            escaped = true;
        } else {
            out.push(c);
        }
    }
    if escaped {
        out.push('\\');
    }
    out
}

/// `text` as a field of one line: its line breaks spaces, trimmed;
/// `None` when empty.
fn one_line_of(text: &str) -> Option<String> {
    let flat = text.replace("\r\n", " ").replace(['\r', '\n'], " ");
    one_line(Some(&flat)).ok().flatten()
}

/// TEXT escaping (RFC 2426, 4): backslash, semicolon and comma, and each
/// `\r\n`, `\r` or `\n` as one `\n`.
fn escape(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    let mut chars = text.chars().peekable();
    while let Some(c) = chars.next() {
        match c {
            '\\' => out.push_str("\\\\"),
            ';' => out.push_str("\\;"),
            ',' => out.push_str("\\,"),
            '\r' => {
                chars.next_if_eq(&'\n');
                out.push_str("\\n");
            }
            '\n' => out.push_str("\\n"),
            c => out.push(c),
        }
    }
    out
}

/// `line` with its CRLF onto `out`, folded so no physical line is longer
/// than 75 octets; a continuation starts with a space, and no UTF-8
/// sequence is cut.
fn fold(line: &str, out: &mut String) {
    const MAX: usize = 75;
    let mut octets: usize = 0;
    for c in line.chars() {
        let size = c.len_utf8();
        if octets.saturating_add(size) > MAX {
            out.push_str("\r\n ");
            octets = 1;
        }
        out.push(c);
        octets = octets.saturating_add(size);
    }
    out.push_str("\r\n");
}

fn upper(text: &str) -> String {
    text.to_ascii_uppercase()
}

/// One logical line of a vCard: its group, its name in upper case, its
/// parameters, the value as written (`raw`) and as text (`text`),
/// Quoted-Printable read.
#[derive(Debug, Clone)]
struct Property {
    group: Option<String>,
    name: String,
    /// Each parameter's name in upper case and its values; a bare value,
    /// as vCard 2.1 writes them, is an ENCODING or a TYPE.
    params: BTreeMap<String, Vec<String>>,
    raw: String,
    text: String,
}

/// The encodings vCard 2.1 names bare.
const ENCODINGS: [&str; 5] = ["QUOTED-PRINTABLE", "BASE64", "B", "8BIT", "7BIT"];

impl Property {
    /// The first value of the parameter `name`; `None` for none.
    fn param(&self, name: &str) -> Option<&str> {
        self.params
            .get(name)
            .and_then(|v| v.first())
            .map(String::as_str)
    }

    /// The TYPE values, in upper case.
    fn types(&self) -> Vec<String> {
        self.params
            .get("TYPE")
            .map(|v| v.iter().map(|t| upper(t)).collect())
            .unwrap_or_default()
    }

    /// The property of `line`; `None` for a line without a `:`.
    fn parse(line: &str) -> Option<Property> {
        let colon = *outside_quotes(line, b':').first()?;
        let head = line.get(..colon).unwrap_or_default();
        let raw = line.get(colon.saturating_add(1)..).unwrap_or_default();
        let mut parts = Vec::new();
        let mut from = 0;
        for cut in outside_quotes(head, b';') {
            parts.push(head.get(from..cut).unwrap_or_default());
            from = cut.saturating_add(1);
        }
        parts.push(head.get(from..).unwrap_or_default());
        let mut name = parts.first().copied().unwrap_or("");
        let mut group = None;
        if let Some(dot) = name.find('.') {
            group = Some(name.get(..dot).unwrap_or_default().to_ascii_lowercase());
            name = name.get(dot.saturating_add(1)..).unwrap_or_default();
        }
        let mut params: BTreeMap<String, Vec<String>> = BTreeMap::new();
        for p in parts.iter().skip(1) {
            match p.find('=') {
                None => {
                    let bare = upper(p.trim());
                    let key = if ENCODINGS.contains(&bare.as_str()) {
                        "ENCODING"
                    } else {
                        "TYPE"
                    };
                    params.entry(key.to_string()).or_default().push(bare);
                }
                Some(eq) => {
                    let key = upper(p.get(..eq).unwrap_or_default().trim());
                    let values = params.entry(key).or_default();
                    for v in p.get(eq.saturating_add(1)..).unwrap_or_default().split(',') {
                        values.push(v.replace('"', "").trim().to_string());
                    }
                }
            }
        }
        let qp = params
            .get("ENCODING")
            .and_then(|v| v.first())
            .is_some_and(|e| upper(e) == "QUOTED-PRINTABLE");
        let text = if qp {
            let charset = params
                .get("CHARSET")
                .and_then(|v| v.first())
                .map(String::as_str);
            charset_text(&quoted_printable(raw), charset)
        } else {
            raw.to_string()
        };
        Some(Property {
            group,
            name: upper(name),
            params,
            raw: raw.to_string(),
            text,
        })
    }
}

/// Where the ASCII `char` stands in `text` outside double quotes.
fn outside_quotes(text: &str, char: u8) -> Vec<usize> {
    let mut at = Vec::new();
    let mut quoted = false;
    for (i, &b) in text.as_bytes().iter().enumerate() {
        if b == b'"' {
            quoted = !quoted;
        } else if b == char && !quoted {
            at.push(i);
        }
    }
    at
}

/// The bytes of the Quoted-Printable `text`: `=` and two hex digits a
/// byte, anything else as written in UTF-8.
fn quoted_printable(text: &str) -> Vec<u8> {
    let chars: Vec<char> = text.chars().collect();
    let mut out = Vec::with_capacity(text.len());
    let mut i = 0;
    while let Some(&c) = chars.get(i) {
        if c == '='
            && let (Some(hi), Some(lo)) = (
                chars.get(i.saturating_add(1)).and_then(|c| c.to_digit(16)),
                chars.get(i.saturating_add(2)).and_then(|c| c.to_digit(16)),
            )
        {
            out.push(u8::try_from(hi.saturating_mul(16).saturating_add(lo)).unwrap_or(0));
            i = i.saturating_add(3);
            continue;
        }
        let mut buf = [0u8; 4];
        out.extend_from_slice(c.encode_utf8(&mut buf).as_bytes());
        i = i.saturating_add(1);
    }
    out
}

/// `bytes` read in `charset`: UTF-8 when none or UTF-8 is named, its
/// faults as U+FFFD, else Latin-1.
fn charset_text(bytes: &[u8], charset: Option<&str>) -> String {
    let named = upper(charset.unwrap_or("UTF-8"));
    if named == "UTF-8" || named == "UTF8" {
        String::from_utf8_lossy(bytes).into_owned()
    } else {
        bytes.iter().map(|&b| char::from(b)).collect()
    }
}

/// What [`PersonCards::add`] made: the Area for people they landed in,
/// the Persons made, in the order of the cards, and those already there
/// that a card matched and gave new values to (obf-1270).
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct CardsAdded {
    pub area_id: Option<String>,
    pub persons: Vec<String>,
    /// The Persons already there, or made earlier from the same cards,
    /// that a card matched and gave new values; each once, in the order
    /// first given.
    pub updated: Vec<String>,
    /// How many Persons it was to make, when it was stopped before all
    /// of them were in: the `persons` made stay. `None` when it was not
    /// stopped.
    pub stopped: Option<usize>,
}

/// The names the Area for people is made with, in every language of the
/// app (obf-1269): it is found by them, never by its icon.
pub const PEOPLE_AREA_NAMES: [&str; 2] = ["People", "Personen"];

/// A Person as a card is matched against it (obf-1270): its Name, phone
/// numbers and email addresses, each normalised.
struct Known {
    id: String,
    name: String,
    phones: Vec<String>,
    emails: Vec<String>,
}

impl Known {
    fn of<'p, 'e>(
        id: String,
        name: &str,
        phones: impl IntoIterator<Item = &'p PersonPhone>,
        emails: impl IntoIterator<Item = &'e PersonEmail>,
    ) -> Known {
        let mut known = Known {
            id,
            name: matched_name(name),
            phones: Vec::new(),
            emails: Vec::new(),
        };
        known.add(phones, emails);
        known
    }

    fn add<'p, 'e>(
        &mut self,
        phones: impl IntoIterator<Item = &'p PersonPhone>,
        emails: impl IntoIterator<Item = &'e PersonEmail>,
    ) {
        for p in phones {
            let n = matched_phone(&p.number);
            if !n.is_empty() && !self.phones.contains(&n) {
                self.phones.push(n);
            }
        }
        for e in emails {
            let a = matched_email(&e.address);
            if !a.is_empty() && !self.emails.contains(&a) {
                self.emails.push(a);
            }
        }
    }

    /// Whether `other` is this Person: the same Name and a phone number or
    /// email address in common, or neither holding any phone number or
    /// email address.
    fn matches(&self, other: &Known) -> bool {
        if other.name.is_empty() || other.name != self.name {
            return false;
        }
        if other.phones.is_empty()
            && other.emails.is_empty()
            && self.phones.is_empty()
            && self.emails.is_empty()
        {
            return true;
        }
        if other.emails.iter().any(|e| self.emails.contains(e)) {
            return true;
        }
        other
            .phones
            .iter()
            .any(|p| self.phones.iter().any(|q| same_phone(p, q)))
    }
}

/// Whether the Person `a`, its Note named `a_name`, and the Person `b`,
/// named `b_name`, are one by the rule a card is matched with a Person by
/// (obf-1270): the same Name and a phone number or email address in
/// common, or neither holding any. Grooming offers such Persons for Join
/// (obf-1282). As the Dart core's `PersonCards.samePerson`.
pub fn same_person(a_name: &str, a: &PersonNote, b_name: &str, b: &PersonNote) -> bool {
    let other = Known::of(String::new(), b_name, &b.phones, &b.emails);
    Known::of(String::new(), a_name, &a.phones, &a.emails).matches(&other)
}

/// `name` as a match compares it: trimmed, runs of white space as one
/// space, lower case.
pub fn matched_name(name: &str) -> String {
    name.split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
        .to_lowercase()
}

/// `number` as a match compares it: its digits alone, a leading `00` or
/// `0` left out.
pub fn matched_phone(number: &str) -> String {
    let digits: String = number.chars().filter(|c| c.is_ascii_digit()).collect();
    if let Some(rest) = digits.strip_prefix("00") {
        rest.to_string()
    } else if let Some(rest) = digits.strip_prefix('0') {
        rest.to_string()
    } else {
        digits
    }
}

/// Whether the matched phone numbers `a` and `b` are one: equal, or one
/// ending in the other of at least 7 digits, as a number with its
/// country code ends in the one without.
pub fn same_phone(a: &str, b: &str) -> bool {
    if a.is_empty() || b.is_empty() {
        return false;
    }
    if a == b {
        return true;
    }
    let (short, long) = if a.len() < b.len() { (a, b) } else { (b, a) };
    short.len() >= 7 && long.ends_with(short)
}

/// `address` as a match compares it: trimmed, lower case.
pub fn matched_email(address: &str) -> String {
    address.trim().to_lowercase()
}

/// Whether the postal addresses `a` and `b` are one, their labels aside,
/// case and outer spaces ignored.
fn same_address(a: &PersonAddress, b: &PersonAddress) -> bool {
    let m = |s: &str| s.trim().to_lowercase();
    m(&a.street) == m(&b.street)
        && m(&a.postal_code) == m(&b.postal_code)
        && m(&a.locality) == m(&b.locality)
        && m(&a.region) == m(&b.region)
        && m(&a.country) == m(&b.country)
}

/// Whether the postal addresses `a` and `b` are in one place: the same
/// postal code and place, case and outer spaces ignored, not both empty
/// (obf-1321).
fn same_place(a: &PersonAddress, b: &PersonAddress) -> bool {
    let m = |s: &str| s.trim().to_lowercase();
    let (code, place) = (m(&a.postal_code), m(&a.locality));
    if code.is_empty() && place.is_empty() {
        return false;
    }
    code == m(&b.postal_code) && place == m(&b.locality)
}

/// Persons made from cards and cards of Persons (obf-1242, ADR 0077).
pub struct PersonCards<'a> {
    store: &'a Store,
    progress: Option<ImportProgress<'a>>,
    stop: Option<Stopping<'a>>,
}

impl<'a> PersonCards<'a> {
    pub fn new(store: &'a Store) -> PersonCards<'a> {
        PersonCards {
            store,
            progress: None,
            stop: None,
        }
    }

    /// The Area for people (obf-1269): of the Areas named as it is made
    /// ([`PEOPLE_AREA_NAMES`], case ignored) that are no Shared Area, the
    /// first by name, then id; `None` when there is none. Never an Area
    /// picked by its icon, which the user may give any Area. A Shared
    /// Area is never taken, so an address book is never handed to its
    /// Members.
    pub fn people_area(&self) -> Result<Option<Area>> {
        let names: Vec<String> = PEOPLE_AREA_NAMES.iter().map(|n| n.to_lowercase()).collect();
        let mut areas = Vec::new();
        for a in Places::new(self.store).areas()? {
            if names.contains(&a.name.trim().to_lowercase()) && !self.store.is_shared(&a.id)? {
                areas.push(a);
            }
        }
        areas.sort_by(|a, b| utf16_cmp(&a.name, &b.name).then_with(|| a.id.cmp(&b.id)));
        Ok(areas.into_iter().next())
    }

    /// Tells `progress` how far [`PersonCards::add`] is, as
    /// [`Imports::reporting`](crate::imports::Imports::reporting) does.
    pub fn reporting(self, progress: ImportProgress<'a>) -> PersonCards<'a> {
        PersonCards {
            progress: Some(progress),
            ..self
        }
    }

    /// Asks `stop` before each card of [`PersonCards::add`], as
    /// [`Imports::stopping`](crate::imports::Imports::stopping) does.
    pub fn stopping(self, stop: Stopping<'a>) -> PersonCards<'a> {
        PersonCards {
            stop: Some(stop),
            ..self
        }
    }

    /// Makes a Person of each of `cards`, in their order, filed into the
    /// Area for people ([`PersonCards::people_area`]); when there is
    /// none, it is made as [`PersonNotes::make_people_area`] makes it,
    /// named `area_name`. Each is a Note of the card's name and notes, its
    /// picture the Note's photo, made a Person with the card's fields; its
    /// birthday set as the Person page sets it, so it gets its yearly
    /// Routine (ADR 0076). A card that matches a Person already there or
    /// made from an earlier card (obf-1270: the same Name and a phone
    /// number or email address in common, or neither with any) makes
    /// none: its phone numbers, email addresses and postal addresses that
    /// Person lacks are added, and so are the fields that Person has
    /// empty. Each card in a batch of its own, as an Import writes each
    /// Note; nothing for no cards. The progress hears how far it is; the
    /// stop is asked before each card, and when it stops before the
    /// first, no Area is made either.
    pub fn add(&self, cards: &[PersonCard], area_name: &str) -> Result<CardsAdded> {
        if cards.is_empty() {
            return Ok(CardsAdded::default());
        }
        let stopped = || self.stop.is_some_and(|stop| stop());
        if stopped() {
            return Ok(CardsAdded {
                stopped: Some(cards.len()),
                ..CardsAdded::default()
            });
        }
        let persons = PersonNotes::new(self.store);
        let notes = Notes::new(self.store);
        let mut known = Vec::new();
        for id in self.persons()? {
            if let (Some(p), Some(note)) = (persons.by_note(&id)?, notes.by_id(&id)?) {
                known.push(Known::of(
                    id,
                    note_kinds::name(&note.text),
                    &p.phones,
                    &p.emails,
                ));
            }
        }
        let mut made: Vec<String> = Vec::new();
        let mut updated: Vec<String> = Vec::new();
        let mut area_id: Option<String> = None;
        if let Some(progress) = self.progress {
            progress(0, cards.len());
        }
        for (done, card) in cards.iter().enumerate() {
            if stopped() {
                return Ok(CardsAdded {
                    area_id,
                    persons: made,
                    updated,
                    stopped: Some(cards.len()),
                });
            }
            let this = Known::of(String::new(), &card.name, &card.phones, &card.emails);
            if let Some(found) = known.iter_mut().find(|k| k.matches(&this)) {
                if self.add_to(&found.id, card)? {
                    if !updated.contains(&found.id) && !made.contains(&found.id) {
                        updated.push(found.id.clone());
                    }
                    found.add(&card.phones, &card.emails);
                }
            } else {
                let place = match &area_id {
                    Some(id) => id.clone(),
                    None => {
                        let area = match self.people_area()? {
                            Some(area) => area,
                            None => persons.make_people_area(area_name, None)?,
                        };
                        area_id = Some(area.id.clone());
                        area.id
                    }
                };
                let id = self.store.batch(|| {
                    let photos: Vec<Vec<u8>> = card.photo.iter().cloned().collect();
                    let id = notes
                        .capture_with(
                            &note_kinds::join(&card.name, &card.notes),
                            Some(&place),
                            None,
                            &photos,
                            &[],
                        )?
                        .id;
                    persons.make(&id)?;
                    for (field, value) in [
                        (keys::PREFIX, &card.prefix),
                        (keys::GIVEN_NAME, &card.given_name),
                        (keys::MIDDLE_NAME, &card.middle_name),
                        (keys::FAMILY_NAME, &card.family_name),
                        (keys::SUFFIX, &card.suffix),
                        (keys::COMPANY, &card.company),
                        (keys::ROLE, &card.role),
                        (keys::WEBSITE, &card.website),
                    ] {
                        persons.set_text(&id, field, value.as_deref())?;
                    }
                    persons.set_phones(&id, &card.phones)?;
                    persons.set_emails(&id, &card.emails)?;
                    persons.set_addresses(&id, &card.addresses)?;
                    if let Some(b) = card.birthday {
                        persons.set_birthday(&id, Some(b))?;
                    }
                    Ok(id)
                })?;
                known.push(Known::of(
                    id.clone(),
                    &card.name,
                    &card.phones,
                    &card.emails,
                ));
                made.push(id);
            }
            if let Some(progress) = self.progress {
                progress(done.saturating_add(1), cards.len());
            }
        }
        let area_id = match area_id {
            Some(id) => Some(id),
            None => self.people_area()?.map(|a| a.id),
        };
        Ok(CardsAdded {
            area_id,
            persons: made,
            updated,
            stopped: None,
        })
    }

    /// Gives the Person `id` what `card` holds and it lacks: phone
    /// numbers, email addresses and postal addresses it has none like,
    /// and the fields it has empty (obf-1270). A number of the same
    /// digits takes the card's form (obf-1320), an address of the same
    /// postal code and place the card's (obf-1321), each its label kept,
    /// and its picture when it has none (obf-1319). Whether anything
    /// changed.
    fn add_to(&self, id: &str, card: &PersonCard) -> Result<bool> {
        let persons = PersonNotes::new(self.store);
        let Some(person) = persons.by_note(id)? else {
            return Ok(false);
        };
        let mut phones = person.phones.clone();
        for p in &card.phones {
            let n = matched_phone(&p.number);
            if let Some(same) = phones
                .iter_mut()
                .find(|q| !n.is_empty() && matched_phone(&q.number) == n)
            {
                same.number.clone_from(&p.number);
                continue;
            }
            if n.is_empty()
                || phones
                    .iter()
                    .any(|q| same_phone(&n, &matched_phone(&q.number)))
            {
                continue;
            }
            phones.push(p.clone());
        }
        let mut emails = person.emails.clone();
        for e in &card.emails {
            let a = matched_email(&e.address);
            if a.is_empty() || emails.iter().any(|f| matched_email(&f.address) == a) {
                continue;
            }
            emails.push(e.clone());
        }
        let mut addresses = person.addresses.clone();
        for a in &card.addresses {
            if a.is_empty() || addresses.iter().any(|b| same_address(a, b)) {
                continue;
            }
            if let Some(b) = addresses.iter_mut().find(|b| same_place(a, b)) {
                *b = PersonAddress {
                    label: std::mem::take(&mut b.label),
                    ..a.clone()
                };
                continue;
            }
            addresses.push(a.clone());
        }
        let empty = |s: &Option<String>| s.as_deref().unwrap_or("").is_empty();
        let texts: Vec<(&str, &Option<String>)> = [
            (keys::PREFIX, &person.prefix, &card.prefix),
            (keys::GIVEN_NAME, &person.given_name, &card.given_name),
            (keys::MIDDLE_NAME, &person.middle_name, &card.middle_name),
            (keys::FAMILY_NAME, &person.family_name, &card.family_name),
            (keys::SUFFIX, &person.suffix, &card.suffix),
            (keys::COMPANY, &person.company, &card.company),
            (keys::ROLE, &person.role, &card.role),
            (keys::WEBSITE, &person.website, &card.website),
        ]
        .into_iter()
        .filter(|(_, had, value)| empty(had) && !empty(value))
        .map(|(field, _, value)| (field, value))
        .collect();
        let birthday = if person.birthday.is_none() {
            card.birthday
        } else {
            None
        };
        // The card's picture, only while the Person has none (obf-1319).
        let picture = card.photo.as_ref().filter(|_| person.photo.is_none());
        let more_phones = phones != person.phones;
        let more_emails = emails.len() > person.emails.len();
        let more_addresses = addresses != person.addresses;
        if picture.is_none()
            && !more_phones
            && !more_emails
            && !more_addresses
            && texts.is_empty()
            && birthday.is_none()
        {
            return Ok(false);
        }
        self.store.batch(|| {
            if let Some(picture) = picture {
                Notes::new(self.store).add_photo(id, picture)?;
            }
            if more_phones {
                persons.set_phones(id, &phones)?;
            }
            if more_emails {
                persons.set_emails(id, &emails)?;
            }
            if more_addresses {
                persons.set_addresses(id, &addresses)?;
            }
            for (field, value) in &texts {
                persons.set_text(id, field, value.as_deref())?;
            }
            if let Some(b) = birthday {
                persons.set_birthday(id, Some(b))?;
            }
            Ok(())
        })?;
        Ok(true)
    }

    /// The card of the Person `note_id`: its Name, Description and
    /// fields, its picture when this Device holds its bytes; `None` when
    /// it is no Person.
    pub fn card_of(&self, note_id: &str) -> Result<Option<PersonCard>> {
        let Some(person) = PersonNotes::new(self.store).by_note(note_id)? else {
            return Ok(None);
        };
        let Some(note) = Notes::new(self.store).by_id(note_id)? else {
            return Ok(None);
        };
        Ok(Some(PersonCard {
            name: note_kinds::name(&note.text).to_string(),
            notes: note_kinds::description(&note.text).to_string(),
            prefix: person.prefix,
            given_name: person.given_name,
            middle_name: person.middle_name,
            family_name: person.family_name,
            suffix: person.suffix,
            birthday: person.birthday,
            phones: person.phones,
            emails: person.emails,
            addresses: person.addresses,
            company: person.company,
            role: person.role,
            website: person.website,
            photo: person.photo.and_then(|hash| self.store.photo(&hash)),
        }))
    }

    /// The Persons in the lists, by Name, then id.
    pub fn persons(&self) -> Result<Vec<String>> {
        let notes = Notes::new(self.store);
        let mut found: Vec<(String, String)> = Vec::new();
        for (id, fields) in self.store.current_fields_of_type(note_keys::TYPE_NOTE)? {
            if fields.get(note_keys::TRASHED).is_some() || fields.get(note_keys::MERGED).is_some() {
                continue;
            }
            if parse_list_kind(fields.get(checklist_keys::KIND)).map(|(list, _)| list)
                != Some(keys::PERSON)
            {
                continue;
            }
            if let Some(note) = notes.by_id(&id)? {
                found.push((note_kinds::name(&note.text).to_string(), id));
            }
        }
        found.sort_by(|a, b| utf16_cmp(&a.0, &b.0).then_with(|| a.1.cmp(&b.1)));
        Ok(found.into_iter().map(|(_, id)| id).collect())
    }
}

#[cfg(test)]
mod tests;
