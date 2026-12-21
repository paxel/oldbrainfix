//! Accounts (obf-1245, ADR 0078) as the Dart core's `account_notes.dart`
//! reads and writes them: a kind of Note (ADR 0038) that keeps a
//! household book. Its kind lies in the Note's `kind` as a Person's does,
//! `account:<making id>`, its currency on the entity of its Note, and its
//! Transactions beside it as entities of their own, as a Tally's entries
//! lie beside the Tally. Every write appends the same entries, in the
//! same order and read from the clock as often, as the Dart core's; every
//! sum and order comes to the same.

use std::cmp::Ordering;
use std::collections::{BTreeSet, HashMap};

use chrono::{DateTime, Utc};

use crate::checklists::{keys as checklist_keys, parse_list_kind};
use crate::entry::{Entry, dart_iso};
use crate::note_kinds::NoteKind;
use crate::notes::{Notes, keys as note_keys};
use crate::person_notes::one_line;
use crate::schedule::Day;
use crate::sessions::Sessions;
use crate::store::{Store, utf16_cmp};
use crate::tallies::Tallies;
use crate::text_format;
use crate::{Error, Result};

/// Field keys of an Account, on the entity of its Note.
pub mod keys {
    /// The kind's name in the Note's `kind`
    /// ([`crate::checklists::keys::KIND`]).
    pub const ACCOUNT: &str = "account";

    /// The value of the Note's `kind` for an Account of the making
    /// `making`.
    pub fn kind_of(making: &str) -> String {
        format!("{ACCOUNT}:{making}")
    }

    /// The currency, an ISO 4217 code, written once, when the Note is
    /// made an Account; anything else, or none, reads as no currency.
    pub const CURRENCY: &str = "account:currency";

    /// The built-in category "Transfer", the same in every language.
    pub const TRANSFER_CATEGORY: &str = "oldbrainfix.transfer";
}

/// Field keys of a Transaction, an entity of its own beside its Account.
pub mod transaction_keys {
    pub const TYPE: &str = "$type";
    pub const TYPE_TRANSACTION: &str = "transaction";
    /// The id prefix of a Transaction, which is its `$type`.
    pub const PREFIX: &str = "transaction:";
    /// The Note of the Account it belongs to.
    pub const NOTE: &str = "note";
    /// The day it counts for, `YYYY-MM-DD`.
    pub const DATE: &str = "date";
    /// A whole number of the currency's minor units, signed.
    pub const AMOUNT: &str = "amount";
    pub const PAYEE: &str = "payee";
    pub const CATEGORY: &str = "category";
    pub const TEXT: &str = "text";
    /// The bank's reference of the booking, one line, trimmed; absent
    /// when none (obf-1247, ADR 0080). Only an import of a statement
    /// writes it; the form neither shows nor changes it, and an edit
    /// keeps it.
    pub const REFERENCE: &str = "reference";
    /// The further columns of the bank's statement, in their order, each
    /// as its name and its value (obf-1362, ADR 0090): a JSON array of
    /// arrays of two strings, written compactly
    /// ([`super::encode_details`]); absent when none. Only an import
    /// writes it; the form neither shows nor changes it, and an edit
    /// keeps it.
    pub const DETAILS: &str = "details";
    /// When it was removed; absent while it is not.
    pub const TRASHED: &str = "trashed";
}

/// The currencies an Account may keep: how many decimals each has, and
/// the currency of each region, the Dart core's `AccountCurrencies`.
pub mod account_currencies {
    /// The decimals of every code that has other than two.
    pub const DECIMALS: [(&str, u32); 26] = [
        ("BHD", 3),
        ("BIF", 0),
        ("CLF", 4),
        ("CLP", 0),
        ("DJF", 0),
        ("GNF", 0),
        ("IQD", 3),
        ("ISK", 0),
        ("JOD", 3),
        ("JPY", 0),
        ("KMF", 0),
        ("KRW", 0),
        ("KWD", 3),
        ("LYD", 3),
        ("OMR", 3),
        ("PYG", 0),
        ("RWF", 0),
        ("TND", 3),
        ("UGX", 0),
        ("UYI", 0),
        ("UYW", 4),
        ("VND", 0),
        ("VUV", 0),
        ("XAF", 0),
        ("XOF", 0),
        ("XPF", 0),
    ];

    /// The currency of each region, by its ISO 3166 code (and XK for
    /// Kosovo); a region it does not hold has none.
    pub const REGIONS: [(&str, &str); 249] = [
        ("AD", "EUR"),
        ("AE", "AED"),
        ("AF", "AFN"),
        ("AG", "XCD"),
        ("AI", "XCD"),
        ("AL", "ALL"),
        ("AM", "AMD"),
        ("AO", "AOA"),
        ("AR", "ARS"),
        ("AS", "USD"),
        ("AT", "EUR"),
        ("AU", "AUD"),
        ("AW", "AWG"),
        ("AX", "EUR"),
        ("AZ", "AZN"),
        ("BA", "BAM"),
        ("BB", "BBD"),
        ("BD", "BDT"),
        ("BE", "EUR"),
        ("BF", "XOF"),
        ("BG", "EUR"),
        ("BH", "BHD"),
        ("BI", "BIF"),
        ("BJ", "XOF"),
        ("BL", "EUR"),
        ("BM", "BMD"),
        ("BN", "BND"),
        ("BO", "BOB"),
        ("BQ", "USD"),
        ("BR", "BRL"),
        ("BS", "BSD"),
        ("BT", "BTN"),
        ("BV", "NOK"),
        ("BW", "BWP"),
        ("BY", "BYN"),
        ("BZ", "BZD"),
        ("CA", "CAD"),
        ("CC", "AUD"),
        ("CD", "CDF"),
        ("CF", "XAF"),
        ("CG", "XAF"),
        ("CH", "CHF"),
        ("CI", "XOF"),
        ("CK", "NZD"),
        ("CL", "CLP"),
        ("CM", "XAF"),
        ("CN", "CNY"),
        ("CO", "COP"),
        ("CR", "CRC"),
        ("CU", "CUP"),
        ("CV", "CVE"),
        ("CW", "XCG"),
        ("CX", "AUD"),
        ("CY", "EUR"),
        ("CZ", "CZK"),
        ("DE", "EUR"),
        ("DJ", "DJF"),
        ("DK", "DKK"),
        ("DM", "XCD"),
        ("DO", "DOP"),
        ("DZ", "DZD"),
        ("EC", "USD"),
        ("EE", "EUR"),
        ("EG", "EGP"),
        ("EH", "MAD"),
        ("ER", "ERN"),
        ("ES", "EUR"),
        ("ET", "ETB"),
        ("FI", "EUR"),
        ("FJ", "FJD"),
        ("FK", "FKP"),
        ("FM", "USD"),
        ("FO", "DKK"),
        ("FR", "EUR"),
        ("GA", "XAF"),
        ("GB", "GBP"),
        ("GD", "XCD"),
        ("GE", "GEL"),
        ("GF", "EUR"),
        ("GG", "GBP"),
        ("GH", "GHS"),
        ("GI", "GIP"),
        ("GL", "DKK"),
        ("GM", "GMD"),
        ("GN", "GNF"),
        ("GP", "EUR"),
        ("GQ", "XAF"),
        ("GR", "EUR"),
        ("GS", "GBP"),
        ("GT", "GTQ"),
        ("GU", "USD"),
        ("GW", "XOF"),
        ("GY", "GYD"),
        ("HK", "HKD"),
        ("HM", "AUD"),
        ("HN", "HNL"),
        ("HR", "EUR"),
        ("HT", "HTG"),
        ("HU", "HUF"),
        ("ID", "IDR"),
        ("IE", "EUR"),
        ("IL", "ILS"),
        ("IM", "GBP"),
        ("IN", "INR"),
        ("IO", "USD"),
        ("IQ", "IQD"),
        ("IR", "IRR"),
        ("IS", "ISK"),
        ("IT", "EUR"),
        ("JE", "GBP"),
        ("JM", "JMD"),
        ("JO", "JOD"),
        ("JP", "JPY"),
        ("KE", "KES"),
        ("KG", "KGS"),
        ("KH", "KHR"),
        ("KI", "AUD"),
        ("KM", "KMF"),
        ("KN", "XCD"),
        ("KP", "KPW"),
        ("KR", "KRW"),
        ("KW", "KWD"),
        ("KY", "KYD"),
        ("KZ", "KZT"),
        ("LA", "LAK"),
        ("LB", "LBP"),
        ("LC", "XCD"),
        ("LI", "CHF"),
        ("LK", "LKR"),
        ("LR", "LRD"),
        ("LS", "LSL"),
        ("LT", "EUR"),
        ("LU", "EUR"),
        ("LV", "EUR"),
        ("LY", "LYD"),
        ("MA", "MAD"),
        ("MC", "EUR"),
        ("MD", "MDL"),
        ("ME", "EUR"),
        ("MF", "EUR"),
        ("MG", "MGA"),
        ("MH", "USD"),
        ("MK", "MKD"),
        ("ML", "XOF"),
        ("MM", "MMK"),
        ("MN", "MNT"),
        ("MO", "MOP"),
        ("MP", "USD"),
        ("MQ", "EUR"),
        ("MR", "MRU"),
        ("MS", "XCD"),
        ("MT", "EUR"),
        ("MU", "MUR"),
        ("MV", "MVR"),
        ("MW", "MWK"),
        ("MX", "MXN"),
        ("MY", "MYR"),
        ("MZ", "MZN"),
        ("NA", "NAD"),
        ("NC", "XPF"),
        ("NE", "XOF"),
        ("NF", "AUD"),
        ("NG", "NGN"),
        ("NI", "NIO"),
        ("NL", "EUR"),
        ("NO", "NOK"),
        ("NP", "NPR"),
        ("NR", "AUD"),
        ("NU", "NZD"),
        ("NZ", "NZD"),
        ("OM", "OMR"),
        ("PA", "PAB"),
        ("PE", "PEN"),
        ("PF", "XPF"),
        ("PG", "PGK"),
        ("PH", "PHP"),
        ("PK", "PKR"),
        ("PL", "PLN"),
        ("PM", "EUR"),
        ("PN", "NZD"),
        ("PR", "USD"),
        ("PS", "ILS"),
        ("PT", "EUR"),
        ("PW", "USD"),
        ("PY", "PYG"),
        ("QA", "QAR"),
        ("RE", "EUR"),
        ("RO", "RON"),
        ("RS", "RSD"),
        ("RU", "RUB"),
        ("RW", "RWF"),
        ("SA", "SAR"),
        ("SB", "SBD"),
        ("SC", "SCR"),
        ("SD", "SDG"),
        ("SE", "SEK"),
        ("SG", "SGD"),
        ("SH", "SHP"),
        ("SI", "EUR"),
        ("SJ", "NOK"),
        ("SK", "EUR"),
        ("SL", "SLE"),
        ("SM", "EUR"),
        ("SN", "XOF"),
        ("SO", "SOS"),
        ("SR", "SRD"),
        ("SS", "SSP"),
        ("ST", "STN"),
        ("SV", "USD"),
        ("SX", "XCG"),
        ("SY", "SYP"),
        ("SZ", "SZL"),
        ("TC", "USD"),
        ("TD", "XAF"),
        ("TF", "EUR"),
        ("TG", "XOF"),
        ("TH", "THB"),
        ("TJ", "TJS"),
        ("TK", "NZD"),
        ("TL", "USD"),
        ("TM", "TMT"),
        ("TN", "TND"),
        ("TO", "TOP"),
        ("TR", "TRY"),
        ("TT", "TTD"),
        ("TV", "AUD"),
        ("TW", "TWD"),
        ("TZ", "TZS"),
        ("UA", "UAH"),
        ("UG", "UGX"),
        ("UM", "USD"),
        ("US", "USD"),
        ("UY", "UYU"),
        ("UZ", "UZS"),
        ("VA", "EUR"),
        ("VC", "XCD"),
        ("VE", "VES"),
        ("VG", "USD"),
        ("VI", "USD"),
        ("VN", "VND"),
        ("VU", "VUV"),
        ("WF", "XPF"),
        ("WS", "WST"),
        ("XK", "EUR"),
        ("YE", "YER"),
        ("YT", "EUR"),
        ("ZA", "ZAR"),
        ("ZM", "ZMW"),
        ("ZW", "ZWG"),
    ];

    /// Whether `code` is a currency code: three letters `A` to `Z`.
    pub fn is_code(code: Option<&str>) -> bool {
        code.is_some_and(|c| c.len() == 3 && c.bytes().all(|b| b.is_ascii_uppercase()))
    }

    /// The code `typed` names, trimmed and in capitals; `None` for
    /// anything but three letters `a` to `z` or `A` to `Z`.
    pub fn code_of(typed: &str) -> Option<String> {
        let code = typed.trim().to_ascii_uppercase();
        is_code(Some(&code)).then_some(code)
    }

    /// How many decimals the currency `code` has; two for every code the
    /// table does not hold, and for none.
    pub fn decimals(code: Option<&str>) -> u32 {
        code.and_then(|c| DECIMALS.iter().find(|(k, _)| *k == c))
            .map_or(2, |(_, d)| *d)
    }

    /// The currency of the region `region`, an ISO 3166 code in capitals
    /// or small letters; `None` for a region the table does not hold.
    pub fn for_region(region: &str) -> Option<&'static str> {
        if region.chars().count() != 2 {
            return None;
        }
        let upper = region.to_ascii_uppercase();
        REGIONS.iter().find(|(k, _)| *k == upper).map(|(_, c)| *c)
    }
}

/// An Account as its Note holds it: its Name and Description are the
/// Note's text.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AccountNote {
    pub note_id: String,
    /// Its ISO 4217 code; `None` for none, and for a value that is no code.
    pub currency: Option<String>,
}

impl AccountNote {
    /// How many decimals its amounts show.
    pub fn decimals(&self) -> u32 {
        account_currencies::decimals(self.currency.as_deref())
    }
}

/// One Transaction of an Account.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AccountTransaction {
    /// Entity id, `transaction:<id>`.
    pub id: String,
    /// The Note of the Account, as stored.
    pub note_id: String,
    pub date: Day,
    /// In the currency's minor units, money in positive.
    pub amount: i64,
    pub payee: Option<String>,
    /// As stored; [`keys::TRANSFER_CATEGORY`] for a transfer.
    pub category: Option<String>,
    pub text: Option<String>,
    /// The bank's reference, as an import of a statement wrote it; none
    /// for none (obf-1247).
    pub reference: Option<String>,
    /// The further columns of the bank's statement, each as its name and
    /// its value, in their order; empty for none (obf-1362).
    pub details: Vec<(String, String)>,
    /// When its `$type` was written.
    pub written: DateTime<Utc>,
    pub is_trashed: bool,
}

impl AccountTransaction {
    /// Whether it is in the built-in category "Transfer".
    pub fn is_transfer(&self) -> bool {
        self.category.as_deref() == Some(keys::TRANSFER_CATEGORY)
    }
}

/// One calendar month of an Account's Transactions.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AccountMonth {
    /// `YYYY-MM`.
    pub month: String,
    /// The sum of its positive amounts but transfers.
    pub income: i64,
    /// The sum of its negative amounts but transfers.
    pub spending: i64,
    /// The sum of each category, "Transfer" and none (empty) included, by
    /// the stored value in code-unit order, the empty one first.
    pub categories: Vec<(String, i64)>,
}

/// The balances of several Accounts of one currency added up.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AccountTotal {
    /// The ISO 4217 code; empty for the Accounts without a currency.
    pub currency: String,
    pub balance: i64,
}

/// One calendar month of several Accounts of one currency added up
/// (obf-1283), the Finances page's "This month": what came in and went
/// out, without "Transfer", and the categories most spent on.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AccountMonthTotal {
    /// The ISO 4217 code; empty for the Accounts without a currency.
    pub currency: String,
    /// The sum of their months' incomes.
    pub income: i64,
    /// The sum of their months' spendings: a negative number, or 0.
    pub spending: i64,
    /// The [`MOST_SPENT_COUNT`] categories most spent on, each with its
    /// sum over the Accounts, the most first, a tie by the stored value in
    /// code-unit order: only those whose sum is negative, neither
    /// "Transfer" nor none.
    pub most_spent: Vec<(String, i64)>,
}

impl AccountMonthTotal {
    /// What is left of the month: the income and the spending added, held
    /// at the 64-bit limits.
    pub fn left(&self) -> i64 {
        self.income.saturating_add(self.spending)
    }
}

/// How many categories [`AccountMonthTotal::most_spent`] holds.
pub const MOST_SPENT_COUNT: usize = 3;

/// The most an amount holds either way, in minor units: 10^15.
pub const MAX_AMOUNT: i64 = 1_000_000_000_000_000;

/// The sum of `amounts`, held at the 64-bit limits.
pub fn sum_held(amounts: impl IntoIterator<Item = i64>) -> i64 {
    amounts.into_iter().fold(0, i64::saturating_add)
}

/// The amount `minor` in the minor units of `currency` as a decimal with
/// its decimals: `-` before a negative one, `decimal_sign` between the
/// whole and the decimals, no grouping.
pub fn format_amount(minor: i64, currency: Option<&str>, decimal_sign: &str) -> String {
    let decimals = account_currencies::decimals(currency) as usize;
    let sign = if minor < 0 { "-" } else { "" };
    let digits = minor.unsigned_abs().to_string();
    if decimals == 0 {
        return format!("{sign}{digits}");
    }
    let padded = format!("{digits:0>width$}", width = decimals + 1);
    let (whole, part) = padded.split_at(padded.len().saturating_sub(decimals));
    format!("{sign}{whole}{decimal_sign}{part}")
}

/// The amount `typed` in the minor units of `currency`: trimmed, an
/// optional `+` or `-`, digits, and at most the currency's decimals after
/// one `.` or `,`; `None` for anything else, more decimals than the
/// currency has or more than [`MAX_AMOUNT`] either way.
pub fn parse_amount(typed: &str, currency: Option<&str>) -> Option<i64> {
    let decimals = account_currencies::decimals(currency) as usize;
    let text = typed.trim();
    let (negative, rest) = match (text.strip_prefix('-'), text.strip_prefix('+')) {
        (Some(rest), _) => (true, rest),
        (None, Some(rest)) => (false, rest),
        (None, None) => (false, text),
    };
    let (whole, part) = match rest.split_once(['.', ',']) {
        Some((whole, part)) => (whole, Some(part)),
        None => (rest, None),
    };
    let digits = |s: &str| !s.is_empty() && s.bytes().all(|b| b.is_ascii_digit());
    if !digits(whole) || part.is_some_and(|p| !digits(p)) {
        return None;
    }
    let part = part.unwrap_or_default();
    if part.len() > decimals {
        return None;
    }
    let mut value: i64 = 0;
    for b in whole.bytes().chain(part.bytes()).chain(std::iter::repeat_n(
        b'0',
        decimals.saturating_sub(part.len()),
    )) {
        value = value
            .saturating_mul(10)
            .saturating_add(i64::from(b.saturating_sub(b'0')));
        if value > MAX_AMOUNT {
            return None;
        }
    }
    Some(if negative {
        value.saturating_neg()
    } else {
        value
    })
}

/// The details a stored `value` of [`transaction_keys::DETAILS`] holds:
/// a JSON array of arrays of two strings, each a name and its value, in
/// their order (obf-1362, ADR 0090); empty for anything else.
pub fn details_of(value: Option<&str>) -> Vec<(String, String)> {
    let Some(Ok(serde_json::Value::Array(read))) =
        value.map(serde_json::from_str::<serde_json::Value>)
    else {
        return Vec::new();
    };
    let mut details = Vec::with_capacity(read.len());
    for pair in &read {
        match pair.as_array().map(Vec::as_slice) {
            Some(
                [
                    serde_json::Value::String(name),
                    serde_json::Value::String(value),
                ],
            ) => {
                details.push((name.clone(), value.clone()));
            }
            _ => return Vec::new(),
        }
    }
    details
}

/// `details` as [`transaction_keys::DETAILS`] stores them: a JSON array
/// of `[name, value]` arrays, compactly; `None` for none.
pub fn encode_details(details: &[(String, String)]) -> Option<String> {
    if details.is_empty() {
        return None;
    }
    let pairs: Vec<[&str; 2]> = details
        .iter()
        .map(|(name, value)| [name.as_str(), value.as_str()])
        .collect();
    serde_json::to_string(&pairs).ok()
}

/// The amount a stored `value` holds: `0`, or a whole number without a
/// plus or a leading zero, at most [`MAX_AMOUNT`] either way; `None` for
/// anything else.
pub fn amount_of(value: Option<&str>) -> Option<i64> {
    let value = value?;
    if value == "0" {
        return Some(0);
    }
    let (negative, digits) = match value.strip_prefix('-') {
        Some(rest) => (true, rest),
        None => (false, value),
    };
    let first = digits.bytes().next()?;
    if !(b'1'..=b'9').contains(&first)
        || !digits.bytes().all(|b| b.is_ascii_digit())
        || digits.len() > 16
    {
        return None;
    }
    let whole: i64 = digits.parse().ok()?;
    if whole > MAX_AMOUNT {
        return None;
    }
    Some(if negative {
        whole.saturating_neg()
    } else {
        whole
    })
}

/// The months `transactions` fall in, newest first, as
/// [`AccountNotes::months`] reckons them.
pub fn months_of<'t>(
    transactions: impl IntoIterator<Item = &'t AccountTransaction>,
) -> Vec<AccountMonth> {
    let mut by_month: Vec<(String, Vec<&AccountTransaction>)> = Vec::new();
    for t in transactions {
        let month = t.date.to_string().chars().take(7).collect::<String>();
        match by_month.iter_mut().find(|(m, _)| *m == month) {
            Some((_, list)) => list.push(t),
            None => by_month.push((month, vec![t])),
        }
    }
    by_month.sort_by(|(a, _), (b, _)| b.cmp(a));
    by_month
        .into_iter()
        .map(|(month, list)| {
            let (mut income, mut spending) = (0i64, 0i64);
            let mut sums: Vec<(String, i64)> = Vec::new();
            for t in list {
                let category = t.category.clone().unwrap_or_default();
                match sums.iter_mut().find(|(c, _)| *c == category) {
                    Some((_, sum)) => *sum = sum.saturating_add(t.amount),
                    None => sums.push((category, t.amount)),
                }
                if t.is_transfer() {
                    continue;
                }
                if t.amount > 0 {
                    income = income.saturating_add(t.amount);
                }
                if t.amount < 0 {
                    spending = spending.saturating_add(t.amount);
                }
            }
            sums.sort_by(|(a, _), (b, _)| utf16_cmp(a, b));
            AccountMonth {
                month,
                income,
                spending,
                categories: sums,
            }
        })
        .collect()
}

/// What [`AccountNotes::month_totals`] adds up of one currency.
#[derive(Default)]
struct MonthSums {
    currency: String,
    income: i64,
    spending: i64,
    categories: Vec<(String, i64)>,
}

/// `YYYY-MM` of `day`.
fn month_of(day: Day) -> String {
    day.to_string().chars().take(7).collect()
}

/// The categories of `sums` most spent on
/// ([`AccountMonthTotal::most_spent`]).
fn most_spent(sums: Vec<(String, i64)>) -> Vec<(String, i64)> {
    let mut spent: Vec<(String, i64)> = sums
        .into_iter()
        .filter(|(category, sum)| {
            *sum < 0 && !category.is_empty() && category != keys::TRANSFER_CATEGORY
        })
        .collect();
    spent.sort_by(|a, b| a.1.cmp(&b.1).then_with(|| utf16_cmp(&a.0, &b.0)));
    spent.truncate(MOST_SPENT_COUNT);
    spent
}

/// Making Accounts of Plain Notes and keeping their Transactions
/// (obf-1245, ADR 0078). An Account stays an Account. A Transaction is
/// judged like a Tally entry (ADR 0013): anyone with a role in the Area
/// adds one, only its author or a Manager changes or removes it.
pub struct AccountNotes<'a> {
    store: &'a Store,
}

impl<'a> AccountNotes<'a> {
    pub fn new(store: &'a Store) -> AccountNotes<'a> {
        AccountNotes { store }
    }

    /// Whether the Note `note_id` is an Account.
    pub fn is_account(&self, note_id: &str) -> Result<bool> {
        Ok(NoteKind::of(self.store, note_id)? == NoteKind::Account)
    }

    /// The Account the Note `note_id` is, trashed or not; `None` when it
    /// is none.
    pub fn by_note(&self, note_id: &str) -> Result<Option<AccountNote>> {
        if !self.is_account(note_id)? {
            return Ok(None);
        }
        let currency = self.store.current(note_id, keys::CURRENCY)?;
        Ok(Some(AccountNote {
            note_id: note_id.to_string(),
            currency: currency.filter(|c| account_currencies::is_code(Some(c))),
        }))
    }

    /// Whether this Device may make the Note `note_id` an Account: a Note
    /// in the lists, of a text known here and not code, neither a Tally, a
    /// Session nor a list, Login, Person or Account already, which it may
    /// change.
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

    /// Makes the Plain Note `note_id` an Account in the currency
    /// `currency`: the kind and the currency in one batch. Its text stays,
    /// its first line the Name. Takes it out of Unsorted, as a list does.
    pub fn make(&self, note_id: &str, currency: &str) -> Result<()> {
        if !account_currencies::is_code(Some(currency)) {
            return Err(Error::Invalid(format!("no currency code: {currency}")));
        }
        let refused = || Error::Invalid(format!("{note_id} may not be made an Account here"));
        let Some(note) = Notes::new(self.store).by_id(note_id)? else {
            return Err(refused());
        };
        if !self.may_make(note_id)? {
            return Err(refused());
        }
        self.store.batch(|| {
            let s = self.store;
            let kind = keys::kind_of(&s.new_id()?);
            s.append(note_id, checklist_keys::KIND, Some(&kind), None)?;
            if s.current(note_id, keys::CURRENCY)?.as_deref() != Some(currency) {
                s.append(note_id, keys::CURRENCY, Some(currency), None)?;
            }
            if !note.spawned {
                let at = dart_iso(s.now());
                s.append(note_id, note_keys::SPAWNED, Some(&at), None)?;
            }
            Ok(())
        })
    }

    /// Whether this Device may add a Transaction to the Account
    /// `note_id`: one in the lists, where it holds a role.
    pub fn may_add_to(&self, note_id: &str) -> Result<bool> {
        let Some(note) = Notes::new(self.store).by_id(note_id)? else {
            return Ok(false);
        };
        Ok(!note.is_trashed()
            && !note.is_merged()
            && self.is_account(note_id)?
            && self.store.may_write_in(note_id)?)
    }

    /// Adds a Transaction to the Account `note_id`: `amount` in its minor
    /// units, money in positive, counting for `date`, with a payee, a
    /// category and a text, each of one line, trimmed, none when empty.
    /// Refused for an amount beyond [`MAX_AMOUNT`] or a value of more than
    /// one line.
    pub fn add(
        &self,
        note_id: &str,
        date: Day,
        amount: i64,
        payee: Option<&str>,
        category: Option<&str>,
        text: Option<&str>,
    ) -> Result<AccountTransaction> {
        if !self.may_add_to(note_id)? {
            return Err(Error::Invalid(format!(
                "no Transaction may be added to {note_id} here"
            )));
        }
        check_amount(amount)?;
        let values = [
            (transaction_keys::PAYEE, one_line(payee)?),
            (transaction_keys::CATEGORY, one_line(category)?),
            (transaction_keys::TEXT, one_line(text)?),
        ];
        let id = format!("{}{}", transaction_keys::PREFIX, self.store.new_id()?);
        let now = self.store.now();
        self.store.batch(|| {
            let s = self.store;
            let at = Some(now);
            s.append(
                &id,
                transaction_keys::TYPE,
                Some(transaction_keys::TYPE_TRANSACTION),
                at,
            )?;
            s.append(&id, transaction_keys::NOTE, Some(note_id), at)?;
            s.append(&id, transaction_keys::DATE, Some(&date.to_string()), at)?;
            s.append(&id, transaction_keys::AMOUNT, Some(&amount.to_string()), at)?;
            for (key, value) in &values {
                if let Some(value) = value {
                    s.append(&id, key, Some(value), at)?;
                }
            }
            Ok(())
        })?;
        self.transaction_by_id(&id)?
            .ok_or_else(|| Error::Invalid(format!("{id} does not read back after it was written")))
    }

    /// Whether this Device may change or remove the Transaction `id`: one
    /// not removed, by its author or a Manager of its Area.
    pub fn may_change_transaction(&self, id: &str) -> Result<bool> {
        Ok(self.transaction_by_id(id)?.is_some_and(|t| !t.is_trashed)
            && self.store.may_change(id)?)
    }

    /// Sets the values of the Transaction `id`, as [`AccountNotes::add`]
    /// takes them; only those that differ are written. Its reference
    /// stays as it is.
    pub fn edit_transaction(
        &self,
        id: &str,
        date: Day,
        amount: i64,
        payee: Option<&str>,
        category: Option<&str>,
        text: Option<&str>,
    ) -> Result<()> {
        self.require_changeable(id)?;
        check_amount(amount)?;
        let wanted = [
            (transaction_keys::DATE, Some(date.to_string())),
            (transaction_keys::AMOUNT, Some(amount.to_string())),
            (transaction_keys::PAYEE, one_line(payee)?),
            (transaction_keys::CATEGORY, one_line(category)?),
            (transaction_keys::TEXT, one_line(text)?),
        ];
        let held = self.store.current_fields(id)?;
        self.store.batch(|| {
            for (key, value) in &wanted {
                if held.get(key) != value.as_deref() {
                    self.store.append(id, key, value.as_deref(), None)?;
                }
            }
            Ok(())
        })
    }

    /// Removes the Transaction `id` from the Account and its sums; it can
    /// be restored.
    pub fn trash_transaction(&self, id: &str) -> Result<()> {
        self.require_changeable(id)?;
        let at = dart_iso(self.store.now());
        self.store
            .append(id, transaction_keys::TRASHED, Some(&at), None)
            .map(drop)
    }

    /// Brings the removed Transaction `id` back.
    pub fn restore_transaction(&self, id: &str) -> Result<()> {
        if !self.transaction_by_id(id)?.is_some_and(|t| t.is_trashed) {
            return Err(Error::Invalid(format!("not a removed Transaction: {id}")));
        }
        if !self.store.may_change(id)? {
            return Err(Error::Invalid(format!("may not change {id}")));
        }
        self.store
            .append(id, transaction_keys::TRASHED, None, None)
            .map(drop)
    }

    /// The Transaction `id`, removed or not; `None` when it is none or
    /// holds no readable date and amount.
    pub fn transaction_by_id(&self, id: &str) -> Result<Option<AccountTransaction>> {
        Ok(self
            .store
            .histories_of([id])?
            .remove(id)
            .and_then(|history| read(id, &history)))
    }

    /// The Transactions of the Account `note_id` not removed, newest
    /// first: by date, then by when their `$type` was written, then by id,
    /// the greater first.
    pub fn transactions(&self, note_id: &str) -> Result<Vec<AccountTransaction>> {
        Ok(self
            .all()?
            .get(note_id)
            .map(|list| list.iter().filter(|t| !t.is_trashed).cloned().collect())
            .unwrap_or_default())
    }

    /// The balance of the Account `note_id`: the sum of all its amounts
    /// not removed, transfers included, held at the 64-bit limits.
    pub fn balance(&self, note_id: &str) -> Result<i64> {
        Ok(sum_held(
            self.transactions(note_id)?.iter().map(|t| t.amount),
        ))
    }

    /// The calendar months of the Account `note_id`, newest first, of its
    /// Transactions not removed, only those of the days `from` to `until`
    /// when given, both included.
    pub fn months(
        &self,
        note_id: &str,
        from: Option<Day>,
        until: Option<Day>,
    ) -> Result<Vec<AccountMonth>> {
        let all = self.transactions(note_id)?;
        Ok(months_of(all.iter().filter(|t| {
            from.is_none_or(|f| t.date >= f) && until.is_none_or(|u| t.date <= u)
        })))
    }

    /// The ids of the Accounts in the lists: neither in the trash nor
    /// merged, by id.
    pub fn accounts(&self) -> Result<Vec<String>> {
        let mut ids = Vec::new();
        for (id, fields) in self.store.current_fields_of_type(note_keys::TYPE_NOTE)? {
            if fields.get(note_keys::TRASHED).is_some() || fields.get(note_keys::MERGED).is_some() {
                continue;
            }
            if parse_list_kind(fields.get(checklist_keys::KIND)).map(|(list, _)| list)
                != Some(keys::ACCOUNT)
            {
                continue;
            }
            if self.is_account(&id)? {
                ids.push(id);
            }
        }
        ids.sort_by(|a, b| utf16_cmp(a, b));
        Ok(ids)
    }

    /// The balances of the Accounts `note_ids` added per currency, never
    /// converted: one sum per code, by code in code-unit order, the empty
    /// code of those without a currency first. Each Account counts once;
    /// what is no Account counts not.
    pub fn totals<'i>(
        &self,
        note_ids: impl IntoIterator<Item = &'i str>,
    ) -> Result<Vec<AccountTotal>> {
        let ids: BTreeSet<&str> = note_ids.into_iter().collect();
        let mut sums: Vec<AccountTotal> = Vec::new();
        for id in ids {
            let Some(account) = self.by_note(id)? else {
                continue;
            };
            let code = account.currency.unwrap_or_default();
            let balance = self.balance(id)?;
            match sums.iter_mut().find(|t| t.currency == code) {
                Some(total) => total.balance = total.balance.saturating_add(balance),
                None => sums.push(AccountTotal {
                    currency: code,
                    balance,
                }),
            }
        }
        sums.sort_by(|a, b| utf16_cmp(&a.currency, &b.currency));
        Ok(sums)
    }

    /// The month `day` falls in of the Accounts `note_ids` added per
    /// currency, never converted (obf-1283): one total per code of the
    /// Accounts, a code without a Transaction that month with nothing in
    /// it, by code in code-unit order, the empty code of those without a
    /// currency first. Each Account counts once; what is no Account counts
    /// not.
    pub fn month_totals<'i>(
        &self,
        note_ids: impl IntoIterator<Item = &'i str>,
        day: Day,
    ) -> Result<Vec<AccountMonthTotal>> {
        let month = month_of(day);
        let ids: BTreeSet<&str> = note_ids.into_iter().collect();
        let mut sums: Vec<MonthSums> = Vec::new();
        for id in ids {
            let Some(account) = self.by_note(id)? else {
                continue;
            };
            let code = account.currency.unwrap_or_default();
            if !sums.iter().any(|s| s.currency == code) {
                sums.push(MonthSums {
                    currency: code.clone(),
                    ..MonthSums::default()
                });
            }
            let Some(sum) = sums.iter_mut().find(|s| s.currency == code) else {
                continue;
            };
            let all = self.transactions(id)?;
            for m in months_of(all.iter().filter(|t| month_of(t.date) == month)) {
                sum.income = sum.income.saturating_add(m.income);
                sum.spending = sum.spending.saturating_add(m.spending);
                for (category, amount) in m.categories {
                    match sum.categories.iter_mut().find(|(c, _)| *c == category) {
                        Some((_, held)) => *held = held.saturating_add(amount),
                        None => sum.categories.push((category, amount)),
                    }
                }
            }
        }
        sums.sort_by(|a, b| utf16_cmp(&a.currency, &b.currency));
        Ok(sums
            .into_iter()
            .map(|s| AccountMonthTotal {
                currency: s.currency,
                income: s.income,
                spending: s.spending,
                most_spent: most_spent(s.categories),
            })
            .collect())
    }

    fn require_changeable(&self, id: &str) -> Result<AccountTransaction> {
        let Some(transaction) = self.transaction_by_id(id)?.filter(|t| !t.is_trashed) else {
            return Err(Error::Invalid(format!("not a Transaction: {id}")));
        };
        if !self.store.may_change(id)? {
            return Err(Error::Invalid(format!("may not change {id}")));
        }
        Ok(transaction)
    }

    /// Every Transaction that holds a readable date and amount, removed
    /// ones included, by the Note of its Account, newest first: read in
    /// one query, kept until the log changes.
    fn all(&self) -> Result<std::sync::Arc<HashMap<String, Vec<AccountTransaction>>>> {
        self.store.worked_out("accounts:all", || {
            let ids = self
                .store
                .ever_of_type(transaction_keys::TYPE_TRANSACTION)?;
            let mut all: HashMap<String, Vec<AccountTransaction>> = HashMap::new();
            for (id, history) in self.store.histories_of(ids.iter().map(String::as_str))? {
                if let Some(t) = read(&id, &history) {
                    all.entry(t.note_id.clone()).or_default().push(t);
                }
            }
            for list in all.values_mut() {
                list.sort_by(newest_first);
            }
            Ok(all)
        })
    }
}

fn check_amount(amount: i64) -> Result<()> {
    if !(-MAX_AMOUNT..=MAX_AMOUNT).contains(&amount) {
        return Err(Error::Invalid(format!("an amount beyond 10^15: {amount}")));
    }
    Ok(())
}

/// Newest first: by date, then by when its `$type` was written, then by
/// id, the greater first.
fn newest_first(a: &AccountTransaction, b: &AccountTransaction) -> Ordering {
    b.date
        .cmp(&a.date)
        .then(b.written.cmp(&a.written))
        .then_with(|| utf16_cmp(&b.id, &a.id))
}

/// The Transaction `id` of its `history`; `None` when it is none or holds
/// no readable date or amount.
fn read(id: &str, history: &[Entry]) -> Option<AccountTransaction> {
    let mut ty: Option<&Entry> = None;
    for e in history {
        if e.field != transaction_keys::TYPE {
            continue;
        }
        if ty.is_none_or(|held| Store::latest_wins(e, held) == Ordering::Greater) {
            ty = Some(e);
        }
    }
    let ty = ty?;
    if ty.value.as_deref() != Some(transaction_keys::TYPE_TRANSACTION) {
        return None;
    }
    let fields = Store::latest_fields(history.iter().cloned());
    let note_id = fields.get(transaction_keys::NOTE)?;
    let date = Day::parse(fields.get(transaction_keys::DATE)?)?;
    let amount = amount_of(fields.get(transaction_keys::AMOUNT))?;
    let text = |key: &str| fields.get(key).map(str::to_string);
    Some(AccountTransaction {
        id: id.to_string(),
        note_id: note_id.to_string(),
        date,
        amount,
        payee: text(transaction_keys::PAYEE),
        category: text(transaction_keys::CATEGORY),
        text: text(transaction_keys::TEXT),
        reference: text(transaction_keys::REFERENCE),
        details: details_of(fields.get(transaction_keys::DETAILS)),
        written: ty.date_at,
        is_trashed: fields.get(transaction_keys::TRASHED).is_some(),
    })
}

#[cfg(test)]
mod tests;
