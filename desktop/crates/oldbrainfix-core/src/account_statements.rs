//! Importing a bank's statements into an Account (obf-1247, ADR 0080), as
//! the Dart core's `account_statements.dart` reads and imports them: a
//! CAMT.053 statement read as it is, a CSV file by the columns the person
//! maps once per Account, remembered on the person's settings
//! ([`ENTITY`]) and read by the user's own Devices' entries alone, as a
//! payee rule is. A row already there is skipped, so an overlapping
//! statement imports twice safely. Every import appends the same entries,
//! in the same order and read from the clock as often, as the Dart
//! core's.

use std::collections::{HashMap, HashSet};

use serde_json::{Map, Value};

use crate::account_categories::AccountCategories;
use crate::account_notes::{AccountNotes, MAX_AMOUNT, account_currencies, transaction_keys};
use crate::file_text::{Event, Tag, Xml, local};
use crate::password_exports::records_with;
use crate::person_notes::one_line;
use crate::person_settings::keys::ENTITY;
use crate::schedule::Day;
use crate::store::Store;
use crate::{Error, Result};

/// Where the columns of an Account's CSV import lie, and the words a
/// header's names are suggested by.
pub mod keys {
    pub const IMPORT_COLUMNS_PREFIX: &str = "importColumns@";

    /// The field of the columns of the Account `note_id`: a JSON object
    /// written compactly with its keys in code-unit order, of the strings
    /// `amount`, `date` and, when given, `payee` and `text`
    /// ([`super::ImportColumns::encode`]).
    pub fn import_columns(note_id: &str) -> String {
        format!("{IMPORT_COLUMNS_PREFIX}{note_id}")
    }

    /// The most bytes a statement file holds: 10 MiB.
    pub const MAX_BYTES: usize = 10 * 1024 * 1024;

    /// What a CSV header's names are suggested by, in ASCII lower case,
    /// in their order (ADR 0080).
    pub const DATE_WORDS: [&str; 4] = ["buchungstag", "buchungsdatum", "datum", "date"];
    pub const AMOUNT_WORDS: [&str; 2] = ["betrag", "amount"];
    pub const PAYEE_WORDS: [&str; 5] =
        ["empf", "zahlungspflichtig", "auftraggeber", "payee", "name"];
    pub const TEXT_WORDS: [&str; 5] =
        ["verwendungszweck", "purpose", "memo", "description", "text"];
}

/// The columns of a CSV statement, each by its header name, trimmed: the
/// date and the amount needed, the payee and the text none for none.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ImportColumns {
    pub date: String,
    pub amount: String,
    pub payee: Option<String>,
    pub text: Option<String>,
}

impl ImportColumns {
    /// The columns of the names given, each trimmed, an empty payee or
    /// text none; `None` when the date or the amount is empty.
    pub fn of(
        date: &str,
        amount: &str,
        payee: Option<&str>,
        text: Option<&str>,
    ) -> Option<ImportColumns> {
        let (date, amount) = (date.trim(), amount.trim());
        if date.is_empty() || amount.is_empty() {
            return None;
        }
        let named = |name: Option<&str>| {
            name.map(str::trim)
                .filter(|n| !n.is_empty())
                .map(str::to_string)
        };
        Some(ImportColumns {
            date: date.to_string(),
            amount: amount.to_string(),
            payee: named(payee),
            text: named(text),
        })
    }

    /// The columns a stored `value` holds: a JSON object with the strings
    /// `date` and `amount`, not empty when trimmed, and `payee` and `text`
    /// each absent, null or a string, empty for none; its other keys
    /// ignored. `None` for anything else.
    pub fn read(value: Option<&str>) -> Option<ImportColumns> {
        let Ok(Value::Object(map)) = serde_json::from_str::<Value>(value?) else {
            return None;
        };
        let date = map.get("date")?.as_str()?;
        let amount = map.get("amount")?.as_str()?;
        let optional = |key: &str| match map.get(key) {
            None | Some(Value::Null) => Some(None),
            Some(Value::String(s)) => Some(Some(s.as_str())),
            Some(_) => None,
        };
        let payee = optional("payee")?;
        let text = optional("text")?;
        ImportColumns::of(date, amount, payee, text)
    }

    /// As stored: compactly, its keys in code-unit order.
    pub fn encode(&self) -> String {
        let mut map = Map::new();
        map.insert("amount".into(), Value::String(self.amount.clone()));
        map.insert("date".into(), Value::String(self.date.clone()));
        if let Some(payee) = &self.payee {
            map.insert("payee".into(), Value::String(payee.clone()));
        }
        if let Some(text) = &self.text {
            map.insert("text".into(), Value::String(text.clone()));
        }
        let mut value = Value::Object(map);
        value.sort_all_objects();
        value.to_string()
    }
}

/// The columns a CSV header suggests (ADR 0080), each by its name; none
/// where none is.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct SuggestedColumns {
    pub date: Option<String>,
    pub amount: Option<String>,
    pub payee: Option<String>,
    pub text: Option<String>,
}

impl SuggestedColumns {
    /// The columns to import with, once a date and an amount are there.
    pub fn columns(&self) -> Option<ImportColumns> {
        ImportColumns::of(
            self.date.as_deref()?,
            self.amount.as_deref()?,
            self.payee.as_deref(),
            self.text.as_deref(),
        )
    }
}

/// One row of a statement as an import adds it: the day it counts for,
/// the amount in the Account's minor units, money in positive, and the
/// payee, text and bank's reference, each of one line, trimmed, none for
/// none.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct StatementRow {
    pub date: Day,
    pub amount: i64,
    pub payee: Option<String>,
    pub text: Option<String>,
    pub reference: Option<String>,
}

/// What a statement is.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum StatementKind {
    Camt,
    Csv,
}

/// The rows of a statement ready to import, in the order of the file.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct StatementRows {
    pub kind: StatementKind,
    pub rows: Vec<StatementRow>,
    /// The rows that did not read: no calendar day, no amount, more
    /// decimals than the Account's currency or beyond 10^15, or (CAMT)
    /// another currency.
    pub refused: usize,
    /// The first other currency an entry was refused for, when the
    /// Account keeps one.
    pub other_currency: Option<String>,
    /// The columns a CSV file was read with, remembered by the import;
    /// none for CAMT.
    pub columns: Option<ImportColumns>,
}

/// What reading a file for an Account gives ([`AccountStatements::read`]).
#[derive(Debug, Clone)]
pub enum StatementReading {
    /// Rows ready to import: a CAMT statement, or a CSV file read with
    /// the Account's remembered columns.
    Ready(StatementRows),
    /// A CSV file whose columns the person chooses: on the Account's
    /// first CSV import, or when the remembered columns do not read it.
    Table(StatementTable),
    /// Too big, XML other than CAMT.053, or no CSV of two fields or more.
    NoStatement,
}

/// A CSV file whose columns the person chooses.
#[derive(Debug, Clone)]
pub struct StatementTable {
    /// The separator its fields are apart by: `;`, a tab or `,`.
    pub separator: char,
    /// The names of its header, trimmed, each once, those empty left out,
    /// in their order: what each column is chosen from.
    pub columns: Vec<String>,
    /// What the header suggests; the remembered names it holds first.
    pub suggested: SuggestedColumns,
    csv: Csv,
}

impl StatementTable {
    /// The first row as `columns` would import it; none when no row reads
    /// with them.
    pub fn preview(&self, columns: &ImportColumns) -> Option<StatementRow> {
        self.csv.rows_with(columns).rows.into_iter().next()
    }

    /// The rows `columns` read, ready to import.
    pub fn rows_with(&self, columns: &ImportColumns) -> StatementRows {
        self.csv.rows_with(columns)
    }
}

/// What an import did ([`AccountStatements::import_rows`]).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct StatementImport {
    /// The Transactions it added, in the order of the file: what Undo
    /// removes.
    pub added: Vec<String>,
    /// The rows skipped as already there.
    pub skipped: usize,
    /// The rows that did not read ([`StatementRows::refused`]).
    pub refused: usize,
    /// The other currency an entry was refused for.
    pub other_currency: Option<String>,
}

/// The characters of the bytes 0x80 to 0x9F in Windows-1252; the five it
/// leaves undefined stand for themselves.
const WINDOWS_1252: [char; 32] = [
    '\u{20ac}', '\u{0081}', '\u{201a}', '\u{0192}', '\u{201e}', '\u{2026}', '\u{2020}', '\u{2021}',
    '\u{02c6}', '\u{2030}', '\u{0160}', '\u{2039}', '\u{0152}', '\u{008d}', '\u{017d}', '\u{008f}',
    '\u{0090}', '\u{2018}', '\u{2019}', '\u{201c}', '\u{201d}', '\u{2022}', '\u{2013}', '\u{2014}',
    '\u{02dc}', '\u{2122}', '\u{0161}', '\u{203a}', '\u{0153}', '\u{009d}', '\u{017e}', '\u{0178}',
];

/// The text of the file `bytes`: UTF-8 when they are valid UTF-8, a
/// leading byte order mark dropped, else Windows-1252; CR LF and CR as
/// LF. `None` for more than [`keys::MAX_BYTES`].
pub fn decode(bytes: &[u8]) -> Option<String> {
    if bytes.len() > keys::MAX_BYTES {
        return None;
    }
    let body = bytes.strip_prefix(&[0xef, 0xbb, 0xbf][..]).unwrap_or(bytes);
    let text = match std::str::from_utf8(body) {
        Ok(text) => text.to_string(),
        Err(_) => bytes
            .iter()
            .map(|&b| match b {
                0x80..=0x9f => WINDOWS_1252
                    .get(usize::from(b.saturating_sub(0x80)))
                    .copied()
                    .unwrap_or(char::from(b)),
                _ => char::from(b),
            })
            .collect(),
    };
    Some(text.replace("\r\n", "\n").replace('\r', "\n"))
}

/// What one CAMT entry gives.
enum EntryRow {
    Booked(StatementRow),
    /// Refused, for another currency when it was that.
    Refused(Option<String>),
    /// Pending or otherwise not booked: left out and not counted.
    NotBooked,
}

/// Where a CAMT entry's first transaction lies below it.
const DETAILS: &str = "NtryDtls/TxDtls";

/// One CAMT `Ntry` as it is read: the texts of each element below it by
/// its path, one per element in their order, of its first `TxDtls` only.
struct Entry {
    /// How deep its children lie.
    depth: usize,
    texts: HashMap<String, Vec<String>>,
    amount_currency: Option<String>,
    transactions: usize,
}

impl Entry {
    fn new(depth: usize) -> Entry {
        Entry {
            depth,
            texts: HashMap::new(),
            amount_currency: None,
            transactions: 0,
        }
    }

    /// An element `name` starts at `path` below the entry.
    fn start(&mut self, path: &[String], name: &str, tag: &Tag) {
        let mut at = path.join("/");
        if !at.is_empty() {
            at.push('/');
        }
        at.push_str(name);
        if at == DETAILS {
            self.transactions = self.transactions.saturating_add(1);
        }
        if !self.mine(&at) {
            return;
        }
        if at == "Amt" {
            self.amount_currency = tag.attribute("Ccy");
        }
        self.texts.entry(at).or_default().push(String::new());
    }

    /// `text` of the element at `path` below the entry.
    fn text(&mut self, path: &[String], text: &str) {
        if path.is_empty() {
            return;
        }
        let at = path.join("/");
        if !self.mine(&at) {
            return;
        }
        if let Some(last) = self.texts.get_mut(&at).and_then(|t| t.last_mut()) {
            last.push_str(text);
        }
    }

    /// Whether the element at `at` is read: not inside a `TxDtls` after
    /// the first.
    fn mine(&self, at: &str) -> bool {
        self.transactions <= 1
            || !(at == DETAILS || at.strip_prefix(DETAILS).is_some_and(|r| r.starts_with('/')))
    }

    fn first(&self, at: &str) -> Option<&str> {
        self.texts.get(at)?.first().map(String::as_str)
    }

    fn trimmed(&self, at: &str) -> &str {
        self.first(at).unwrap_or_default().trim()
    }

    fn clean(&self, at: &str) -> Option<String> {
        clean(self.first(at))
    }

    /// The row it is for an Account in `currency`, the statement's
    /// account in `account_currency`.
    fn row(&self, currency: Option<&str>, account_currency: &str) -> EntryRow {
        if self.texts.contains_key("Sts") {
            let mut status = self.trimmed("Sts");
            if status.is_empty() {
                status = self.trimmed("Sts/Cd");
            }
            if status != "BOOK" {
                return EntryRow::NotBooked;
            }
        }
        let mut ccy = self.amount_currency.as_deref().unwrap_or_default().trim();
        if ccy.is_empty() {
            ccy = account_currency.trim();
        }
        if let Some(currency) = currency
            && !ccy.is_empty()
            && ccy != currency
        {
            return EntryRow::Refused(Some(ccy.to_string()));
        }
        let mut date = None;
        for (at, cut) in [
            ("BookgDt/Dt", false),
            ("BookgDt/DtTm", true),
            ("ValDt/Dt", false),
            ("ValDt/DtTm", true),
        ] {
            let text = self.trimmed(at);
            if text.is_empty() {
                continue;
            }
            date = if cut {
                iso_day(&text.chars().take(10).collect::<String>())
            } else {
                iso_day(text)
            };
            break;
        }
        let Some(date) = date else {
            return EntryRow::Refused(None);
        };
        let sign: i64 = match self.trimmed("CdtDbtInd") {
            "CRDT" => 1,
            "DBIT" => -1,
            _ => 0,
        };
        let amount = camt_amount(self.first("Amt").unwrap_or_default(), currency);
        let Some(amount) = amount.filter(|_| sign != 0) else {
            return EntryRow::Refused(None);
        };
        let (mut payee, mut text) = (None, None);
        if self.transactions == 1 {
            let party = if sign < 0 { "Cdtr" } else { "Dbtr" };
            payee = self
                .clean(&format!("{DETAILS}/RltdPties/{party}/Nm"))
                .or_else(|| self.clean(&format!("{DETAILS}/RltdPties/{party}/Pty/Nm")));
            let lines = self
                .texts
                .get(&format!("{DETAILS}/RmtInf/Ustrd"))
                .map(|lines| lines.join(" "));
            text = clean(lines.as_deref());
        }
        let text = text.or_else(|| self.clean("AddtlNtryInf"));
        let end_to_end = self.clean(&format!("{DETAILS}/Refs/EndToEndId"));
        let reference = self
            .clean("AcctSvcrRef")
            .or_else(|| self.clean(&format!("{DETAILS}/Refs/AcctSvcrRef")))
            .or_else(|| self.clean("NtryRef"))
            .or_else(|| end_to_end.filter(|e| e != "NOTPROVIDED"));
        EntryRow::Booked(StatementRow {
            date,
            amount: sign.saturating_mul(amount),
            payee,
            text,
            reference,
        })
    }
}

/// The rows of the CAMT.053 statement `text` for an Account in
/// `currency` (ADR 0080); `None` when it holds no `BkToCstmrStmt`.
/// Elements are matched by their local name and their path below the
/// entry; every `Ntry` of a `Stmt` is one row, a batch booking too.
pub fn camt_rows(text: &str, currency: Option<&str>) -> Option<StatementRows> {
    let mut stack: Vec<String> = Vec::new();
    let mut camt = false;
    let mut statement = 0;
    let mut account_currency = String::new();
    let mut entry: Option<Entry> = None;
    let mut rows = Vec::new();
    let mut refused: usize = 0;
    let mut other: Option<String> = None;
    let below = |stack: &[String], depth: usize| -> Vec<String> {
        stack
            .get(depth..)
            .map(<[String]>::to_vec)
            .unwrap_or_default()
    };
    for event in Xml::new(text) {
        match event {
            Event::Start(tag) => {
                let name = local(tag.name);
                if name == "BkToCstmrStmt" {
                    camt = true;
                }
                if let Some(entry) = entry.as_mut() {
                    entry.start(&below(&stack, entry.depth), name, &tag);
                } else if name == "Stmt"
                    && !tag.empty
                    && stack.last().is_some_and(|s| s == "BkToCstmrStmt")
                {
                    statement = stack.len().saturating_add(1);
                    account_currency.clear();
                } else if name == "Ntry" && !tag.empty && statement > 0 && stack.len() == statement
                {
                    entry = Some(Entry::new(stack.len().saturating_add(1)));
                }
                if !tag.empty {
                    stack.push(name.to_string());
                }
            }
            Event::End(_) => {
                if let Some(done) = entry.take_if(|e| stack.len() == e.depth) {
                    match done.row(currency, &account_currency) {
                        EntryRow::Booked(row) => rows.push(row),
                        EntryRow::Refused(named) => {
                            refused = refused.saturating_add(1);
                            if other.is_none() {
                                other = named;
                            }
                        }
                        EntryRow::NotBooked => {}
                    }
                }
                if stack.len() == statement {
                    statement = 0;
                }
                stack.pop();
            }
            Event::Text(text) => {
                if let Some(entry) = entry.as_mut() {
                    entry.text(&below(&stack, entry.depth), &text);
                } else if statement > 0
                    && stack.len() == statement.saturating_add(2)
                    && stack.get(statement).is_some_and(|s| s == "Acct")
                    && stack
                        .get(statement.saturating_add(1))
                        .is_some_and(|s| s == "Ccy")
                {
                    account_currency.push_str(&text);
                }
            }
        }
    }
    camt.then_some(StatementRows {
        kind: StatementKind::Camt,
        rows,
        refused,
        other_currency: other,
        columns: None,
    })
}

/// The separator of the CSV `text` and its rows read with it: of `;`, a
/// tab and `,` the one whose most fields a row has, at least two, the
/// most rows have; a tie goes to the first. `None` when none reads a row
/// of two fields.
pub fn csv_records(text: &str) -> Option<(char, Vec<Vec<String>>)> {
    let mut best = None;
    let mut best_count = 0;
    for separator in *b";\t," {
        let records = records_with(text, separator);
        let (mut most, mut count) = (0_usize, 0_usize);
        for r in &records {
            if r.len() > most {
                most = r.len();
                count = 0;
            }
            if r.len() == most {
                count = count.saturating_add(1);
            }
        }
        if most < 2 || count <= best_count {
            continue;
        }
        best = Some((char::from(separator), records));
        best_count = count;
    }
    best
}

/// The day a CSV field `field` names: `YYYY-MM-DD`, what follows it after
/// a `T` or a space left out, `D.M.YYYY`, `D.M.YY` (20YY), or `D/M/YYYY`,
/// as `M/D/YYYY` when `month_first`; `None` for anything else and a day
/// there is not.
pub fn csv_date(field: &str, month_first: bool) -> Option<Day> {
    let text = field.trim();
    if matches!(text.as_bytes().get(10), Some(b'T' | b' '))
        && let Some(day) = text.get(..10).and_then(iso_day)
    {
        return Some(day);
    }
    if let Some(day) = iso_day(text) {
        return Some(day);
    }
    if let Some([d, m, y]) = numbers(text, '.')
        && d.len() <= 2
        && m.len() <= 2
        && (y.len() == 4 || y.len() == 2)
    {
        let year = if y.len() == 2 {
            format!("20{y}")
        } else {
            y.to_string()
        };
        return day_of(&year, m, d);
    }
    if let Some([a, b, y]) = numbers(text, '/')
        && a.len() <= 2
        && b.len() <= 2
        && y.len() == 4
    {
        return if month_first {
            day_of(y, a, b)
        } else {
            day_of(y, b, a)
        };
    }
    None
}

/// Whether the slash dates of the CSV fields `fields` read month first:
/// when some second number is above 12 and no first number is.
pub fn month_first<'f>(fields: impl IntoIterator<Item = &'f str>) -> bool {
    let (mut first, mut second) = (false, false);
    for field in fields {
        if let Some([a, b, y]) = numbers(field.trim(), '/')
            && a.len() <= 2
            && b.len() <= 2
            && y.len() == 4
        {
            first |= a.parse::<u32>().is_ok_and(|a| a > 12);
            second |= b.parse::<u32>().is_ok_and(|b| b > 12);
        }
    }
    second && !first
}

/// The amount a CSV field `field` holds in the minor units of `currency`
/// (ADR 0080), as the Dart core's `csvAmount`: every character but `0`
/// to `9`, `.`, `,`, `+` and `-` left out, a `+` or `-` before or a `-`
/// after the digits its sign; of `.` and `,` both there the later the
/// decimal sign, one there more than once grouping, one there once the
/// decimal sign unless exactly three digits follow it and the currency
/// has fewer than three decimals. `None` for anything else, more decimals
/// than the currency has but zeros, and beyond 10^15.
pub fn csv_amount(field: &str, currency: Option<&str>) -> Option<i64> {
    let kept: Vec<u8> = field
        .bytes()
        .filter(|b| b.is_ascii_digit() || matches!(b, b'.' | b',' | b'+' | b'-'))
        .collect();
    let mut kept = kept.as_slice();
    let mut negative = false;
    let mut signed = false;
    if let Some((&sign @ (b'+' | b'-'), rest)) = kept.split_first() {
        negative = sign == b'-';
        signed = true;
        kept = rest;
    }
    if let Some((b'-', rest)) = kept.split_last() {
        if signed {
            return None;
        }
        negative = true;
        kept = rest;
    }
    if kept.iter().any(|b| matches!(b, b'+' | b'-')) || !kept.iter().any(u8::is_ascii_digit) {
        return None;
    }
    let count = |sign: u8| kept.iter().filter(|&&b| b == sign).count();
    let last = |sign: u8| kept.iter().rposition(|&b| b == sign);
    let (dots, commas) = (count(b'.'), count(b','));
    let mut decimal = None;
    if dots > 0 && commas > 0 {
        let sign = if last(b'.') > last(b',') { b'.' } else { b',' };
        if count(sign) > 1 {
            return None;
        }
        decimal = Some(sign);
    } else if dots == 1 || commas == 1 {
        let sign = if dots == 1 { b'.' } else { b',' };
        let after = kept
            .iter()
            .position(|&b| b == sign)
            .map_or(0, |at| kept.len().saturating_sub(at).saturating_sub(1));
        let groups = after == 3 && account_currencies::decimals(currency) < 3;
        if !groups {
            decimal = Some(sign);
        }
    }
    let digits: Vec<u8> = kept
        .iter()
        .copied()
        .filter(|&b| b.is_ascii_digit() || Some(b) == decimal)
        .collect();
    let (whole, part) = match decimal.and_then(|d| digits.iter().position(|&b| b == d)) {
        Some(at) => (
            digits.get(..at).unwrap_or_default(),
            digits.get(at.saturating_add(1)..).unwrap_or_default(),
        ),
        None => (digits.as_slice(), &[][..]),
    };
    let value = minor(whole, part, currency)?;
    Some(if negative {
        value.saturating_neg()
    } else {
        value
    })
}

/// The amount of a CAMT `Amt` `text` in the minor units of `currency`:
/// digits with at most one `.` before decimals; `None` for anything else,
/// more decimals than the currency has but zeros, and beyond 10^15.
pub fn camt_amount(text: &str, currency: Option<&str>) -> Option<i64> {
    let kept = text.trim();
    let (whole, part) = match kept.split_once('.') {
        Some((whole, part)) if !part.is_empty() => (whole, part),
        Some(_) => return None,
        None => (kept, ""),
    };
    let digits = |s: &str| s.bytes().all(|b| b.is_ascii_digit());
    if whole.is_empty() || !digits(whole) || !digits(part) {
        return None;
    }
    minor(whole.as_bytes(), part.as_bytes(), currency)
}

/// `whole` and its decimals `part`, ASCII digits, in the minor units of
/// `currency`: `None` for more decimals than it has but zeros, and beyond
/// 10^15.
fn minor(whole: &[u8], part: &[u8], currency: Option<&str>) -> Option<i64> {
    let decimals = account_currencies::decimals(currency) as usize;
    let part = match part.split_at_checked(decimals) {
        Some((kept, extra)) => {
            if !extra.iter().all(|&b| b == b'0') {
                return None;
            }
            kept
        }
        None => part,
    };
    let mut value: i64 = 0;
    for &b in whole.iter().chain(part).chain(std::iter::repeat_n(
        &b'0',
        decimals.saturating_sub(part.len()),
    )) {
        value = value
            .saturating_mul(10)
            .saturating_add(i64::from(b.saturating_sub(b'0')));
        if value > MAX_AMOUNT {
            return None;
        }
    }
    Some(value)
}

/// `value` cleaned as a row's payee, text and reference are: every run of
/// spaces, tabs, CR and LF one space, then trimmed; `None` when empty.
pub fn clean(value: Option<&str>) -> Option<String> {
    let value = value?;
    let mut out = String::with_capacity(value.len());
    let mut blank = false;
    for c in value.chars() {
        if matches!(c, ' ' | '\t' | '\r' | '\n') {
            blank = true;
            continue;
        }
        if blank {
            out.push(' ');
        }
        blank = false;
        out.push(c);
    }
    let kept = out.trim();
    (!kept.is_empty()).then(|| kept.to_string())
}

/// The day `YYYY-MM-DD` `text` names, of ASCII digits; `None` for none.
fn iso_day(text: &str) -> Option<Day> {
    let bytes = text.as_bytes();
    if bytes.len() != 10 || bytes.get(4) != Some(&b'-') || bytes.get(7) != Some(&b'-') {
        return None;
    }
    for i in [0, 1, 2, 3, 5, 6, 8, 9] {
        if !bytes.get(i).is_some_and(u8::is_ascii_digit) {
            return None;
        }
    }
    Day::parse(text)
}

/// The day of the year `y`, month `m` and day `d`, each ASCII digits;
/// `None` for a day there is not.
fn day_of(y: &str, m: &str, d: &str) -> Option<Day> {
    iso_day(&format!("{y:0>4}-{m:0>2}-{d:0>2}"))
}

/// The three parts of `text` apart by `sign`, each one or more ASCII
/// digits; `None` for anything else.
fn numbers(text: &str, sign: char) -> Option<[&str; 3]> {
    let mut parts = text.split(sign);
    let found = [parts.next()?, parts.next()?, parts.next()?];
    if parts.next().is_some()
        || found
            .iter()
            .any(|p| p.is_empty() || !p.bytes().all(|b| b.is_ascii_digit()))
    {
        return None;
    }
    Some(found)
}

/// A CSV file split into its header and the rows after it whose fields
/// are not all empty, for an Account in `currency`.
#[derive(Debug, Clone)]
struct Csv {
    header: Vec<String>,
    rows: Vec<Vec<String>>,
    currency: Option<String>,
}

impl Csv {
    fn new(records: &[Vec<String>], header: usize, currency: Option<&str>) -> Csv {
        Csv {
            header: records
                .get(header)
                .map(|r| r.iter().map(|f| f.trim().to_string()).collect())
                .unwrap_or_default(),
            rows: records
                .iter()
                .skip(header.saturating_add(1))
                .filter(|r| r.iter().any(|f| !f.trim().is_empty()))
                .cloned()
                .collect(),
            currency: currency.map(str::to_string),
        }
    }

    /// The names of the header, each once, those empty left out.
    fn names(&self) -> Vec<String> {
        let mut seen = HashSet::new();
        self.header
            .iter()
            .filter(|n| !n.is_empty() && seen.insert(n.as_str()))
            .cloned()
            .collect()
    }

    /// What the header suggests: the `remembered` names it holds, then
    /// for each column still open the first name holding one of its
    /// words, in their order, a name suggested once.
    fn suggest(&self, remembered: Option<&ImportColumns>) -> SuggestedColumns {
        let all = self.names();
        let mut taken: HashSet<String> = HashSet::new();
        let mut held = |name: Option<&String>| {
            name.filter(|n| all.contains(n) && taken.insert((*n).clone()))
                .cloned()
        };
        let date = held(remembered.map(|r| &r.date));
        let amount = held(remembered.map(|r| &r.amount));
        let payee = held(remembered.and_then(|r| r.payee.as_ref()));
        let text = held(remembered.and_then(|r| r.text.as_ref()));
        let mut by_words = |words: &[&str]| {
            for word in words {
                for name in &all {
                    if taken.contains(name) {
                        continue;
                    }
                    if name.to_ascii_lowercase().contains(word) {
                        taken.insert(name.clone());
                        return Some(name.clone());
                    }
                }
            }
            None
        };
        let date = date.or_else(|| by_words(&keys::DATE_WORDS));
        let amount = amount.or_else(|| by_words(&keys::AMOUNT_WORDS));
        let payee = payee.or_else(|| by_words(&keys::PAYEE_WORDS));
        let text = text.or_else(|| by_words(&keys::TEXT_WORDS));
        SuggestedColumns {
            date,
            amount,
            payee,
            text,
        }
    }

    /// The rows `columns` read: a row whose date or amount does not read
    /// refused, every row when a column is not in the header.
    fn rows_with(&self, columns: &ImportColumns) -> StatementRows {
        // `Some(None)` for a column not in the header.
        let at = |name: Option<&String>| name.map(|n| self.header.iter().position(|h| h == n));
        let (date, amount) = (at(Some(&columns.date)), at(Some(&columns.amount)));
        let (payee, text) = (at(columns.payee.as_ref()), at(columns.text.as_ref()));
        let rows_of = |rows: Vec<StatementRow>, refused: usize| StatementRows {
            kind: StatementKind::Csv,
            rows,
            refused,
            other_currency: None,
            columns: Some(columns.clone()),
        };
        if [date, amount, payee, text].contains(&Some(None)) {
            return rows_of(Vec::new(), self.rows.len());
        }
        let field = |row: &'_ Vec<String>, i: Option<Option<usize>>| -> String {
            i.flatten()
                .and_then(|i| row.get(i))
                .cloned()
                .unwrap_or_default()
        };
        let dates: Vec<String> = self.rows.iter().map(|r| field(r, date)).collect();
        let month_first = month_first(dates.iter().map(String::as_str));
        let mut rows = Vec::new();
        let mut refused: usize = 0;
        for (r, day) in self.rows.iter().zip(&dates) {
            let day = csv_date(day, month_first);
            let minor = csv_amount(&field(r, amount), self.currency.as_deref());
            let (Some(day), Some(minor)) = (day, minor) else {
                refused = refused.saturating_add(1);
                continue;
            };
            rows.push(StatementRow {
                date: day,
                amount: minor,
                payee: payee.and_then(|_| clean(Some(&field(r, payee)))),
                text: text.and_then(|_| clean(Some(&field(r, text)))),
                reference: None,
            });
        }
        rows_of(rows, refused)
    }
}

/// Importing a bank's statements into an Account (obf-1247, ADR 0080).
pub struct AccountStatements<'a> {
    store: &'a Store,
}

impl<'a> AccountStatements<'a> {
    pub fn new(store: &'a Store) -> AccountStatements<'a> {
        AccountStatements { store }
    }

    /// The columns remembered for the Account `note_id`
    /// ([`ImportColumns::read`]), by the user's own Devices' entries, the
    /// newest winning; inside [`Store::drafting`] with what the AI Task
    /// drafted. `None` for none.
    pub fn import_columns(&self, note_id: &str) -> Result<Option<ImportColumns>> {
        let value =
            AccountCategories::new(self.store).own_latest(&keys::import_columns(note_id))?;
        Ok(ImportColumns::read(value.as_deref()))
    }

    /// Remembers `columns` for the Account `note_id`; none forgets them.
    /// The columns read already write nothing.
    pub fn set_import_columns(&self, note_id: &str, columns: Option<&ImportColumns>) -> Result<()> {
        if self.import_columns(note_id)?.as_ref() == columns {
            return Ok(());
        }
        let value = columns.map(ImportColumns::encode);
        self.store
            .append(
                ENTITY,
                &keys::import_columns(note_id),
                value.as_deref(),
                None,
            )
            .map(drop)
    }

    /// Reads the file `bytes` for the Account `note_id`: a CAMT statement
    /// as its rows; a CSV file as its rows when the Account's remembered
    /// columns read a row of it, else as a [`StatementTable`] to choose
    /// them from; anything else as [`StatementReading::NoStatement`].
    /// Refused when `note_id` is no Account.
    pub fn read(&self, note_id: &str, bytes: &[u8]) -> Result<StatementReading> {
        let Some(account) = AccountNotes::new(self.store).by_note(note_id)? else {
            return Err(Error::Invalid(format!("not an Account: {note_id}")));
        };
        let currency = account.currency.as_deref();
        let Some(text) = decode(bytes) else {
            return Ok(StatementReading::NoStatement);
        };
        if text.trim().starts_with('<') {
            return Ok(camt_rows(&text, currency)
                .map_or(StatementReading::NoStatement, StatementReading::Ready));
        }
        let Some((separator, records)) = csv_records(&text) else {
            return Ok(StatementReading::NoStatement);
        };
        let remembered = self.import_columns(note_id)?;
        let mut header = None;
        if let Some(columns) = &remembered {
            let names: Vec<&String> = [&columns.date, &columns.amount]
                .into_iter()
                .chain(columns.payee.as_ref())
                .chain(columns.text.as_ref())
                .collect();
            header = records.iter().position(|r| {
                names
                    .iter()
                    .all(|n| r.iter().any(|f| f.trim() == n.as_str()))
            });
            if let Some(at) = header {
                let read = Csv::new(&records, at, currency).rows_with(columns);
                if !read.rows.is_empty() {
                    return Ok(StatementReading::Ready(read));
                }
            }
        }
        let header = header.unwrap_or_else(|| {
            let mut most = 0;
            let mut at = 0;
            for (i, r) in records.iter().enumerate() {
                if r.len() > most {
                    most = r.len();
                    at = i;
                }
            }
            at
        });
        let csv = Csv::new(&records, header, currency);
        Ok(StatementReading::Table(StatementTable {
            separator,
            columns: csv.names(),
            suggested: csv.suggest(remembered.as_ref()),
            csv,
        }))
    }

    /// Whether this Device may import into the Account `note_id`: as it
    /// may add a Transaction there ([`AccountNotes::may_add_to`]).
    pub fn may_import(&self, note_id: &str) -> Result<bool> {
        AccountNotes::new(self.store).may_add_to(note_id)
    }

    /// Imports `read` into the Account `note_id` in one batch, in the
    /// order of the file, as the form adds a Transaction: each row not
    /// already there, with its payee's rule's category
    /// ([`AccountCategories::category_for_payee`]), learning no rule;
    /// with the columns of a CSV file remembered when they differ. A row
    /// is already there when the Account holds a Transaction not removed
    /// with the same date, amount, payee and reference, a missing one
    /// matching only a missing one; each such Transaction skips one row.
    /// Refused, writing nothing, when this Device may not add to it, and
    /// for a row of more than one line or beyond 10^15.
    pub fn import_rows(&self, note_id: &str, read: &StatementRows) -> Result<StatementImport> {
        let accounts = AccountNotes::new(self.store);
        if !accounts.may_add_to(note_id)? {
            return Err(Error::Invalid(format!(
                "no Transaction may be added to {note_id} here"
            )));
        }
        for row in &read.rows {
            if !(-MAX_AMOUNT..=MAX_AMOUNT).contains(&row.amount) {
                return Err(Error::Invalid(format!(
                    "an amount beyond 10^15: {}",
                    row.amount
                )));
            }
            for value in [&row.payee, &row.text, &row.reference] {
                one_line(value.as_deref())?;
            }
        }
        type Key = (Day, i64, Option<String>, Option<String>);
        let mut there: HashMap<Key, usize> = HashMap::new();
        for t in accounts.transactions(note_id)? {
            let count = there
                .entry((t.date, t.amount, t.payee, t.reference))
                .or_default();
            *count = count.saturating_add(1);
        }
        let categories = AccountCategories::new(self.store);
        let mut adding = Vec::new();
        let mut skipped: usize = 0;
        for row in &read.rows {
            let payee = one_line(row.payee.as_deref())?;
            let reference = one_line(row.reference.as_deref())?;
            let key = (row.date, row.amount, payee.clone(), reference);
            if let Some(held) = there.get_mut(&key).filter(|held| **held > 0) {
                *held = (*held).saturating_sub(1);
                skipped = skipped.saturating_add(1);
                continue;
            }
            let category = match &payee {
                Some(payee) => categories.category_for_payee(payee)?,
                None => None,
            };
            adding.push((row, category));
        }
        let mut added = Vec::new();
        self.store.batch(|| {
            let s = self.store;
            for (row, category) in &adding {
                let id = format!("{}{}", transaction_keys::PREFIX, s.new_id()?);
                let at = Some(s.now());
                s.append(
                    &id,
                    transaction_keys::TYPE,
                    Some(transaction_keys::TYPE_TRANSACTION),
                    at,
                )?;
                s.append(&id, transaction_keys::NOTE, Some(note_id), at)?;
                s.append(&id, transaction_keys::DATE, Some(&row.date.to_string()), at)?;
                s.append(
                    &id,
                    transaction_keys::AMOUNT,
                    Some(&row.amount.to_string()),
                    at,
                )?;
                for (key, value) in [
                    (transaction_keys::PAYEE, one_line(row.payee.as_deref())?),
                    (transaction_keys::CATEGORY, one_line(category.as_deref())?),
                    (transaction_keys::TEXT, one_line(row.text.as_deref())?),
                    (
                        transaction_keys::REFERENCE,
                        one_line(row.reference.as_deref())?,
                    ),
                ] {
                    if let Some(value) = value {
                        s.append(&id, key, Some(&value), at)?;
                    }
                }
                added.push(id);
            }
            if let Some(columns) = &read.columns {
                self.set_import_columns(note_id, Some(columns))?;
            }
            Ok(())
        })?;
        Ok(StatementImport {
            added,
            skipped,
            refused: read.refused,
            other_currency: read.other_currency.clone(),
        })
    }

    /// Undo of an import: removes the Transactions `added` it added, in
    /// one batch, each that is still there and this Device may remove.
    pub fn undo_import(&self, added: &[String]) -> Result<()> {
        let accounts = AccountNotes::new(self.store);
        self.store.batch(|| {
            for id in added {
                if accounts.may_change_transaction(id)? {
                    accounts.trash_transaction(id)?;
                }
            }
            Ok(())
        })
    }
}

#[cfg(test)]
mod tests;
