//! Accounts (obf-1245, ADR 0078) as the Dart core's `account_notes.dart`
//! reads and writes them: a kind of Note (ADR 0038) that keeps a
//! household book. Its kind lies in the Note's `kind` as a Person's does,
//! `account:<making id>`, its currency on the entity of its Note, and its
//! Transactions beside it as entities of their own, as a Tally's entries
//! lie beside the Tally. Every write appends the same entries, in the
//! same order and read from the clock as often, as the Dart core's; every
//! sum and order comes to the same.

use std::cmp::Ordering;
use std::collections::{BTreeSet, HashMap, HashSet};

use chrono::{DateTime, Utc};

use crate::account_categories::{self, AccountCategories, ShownWords};
use crate::account_statements::{ImportColumns, keys as statement_keys};
use crate::checklists::{keys as checklist_keys, parse_list_kind, split_lines};
use crate::entry::{Entry, dart_iso};
use crate::findings::fold;
use crate::note_kinds::NoteKind;
use crate::notes::{Note, Notes, keys as note_keys};
use crate::person_notes::one_line;
use crate::person_settings::keys as person_settings_keys;
use crate::relations::{Relations, keys as relation_keys, kinds as relation_kinds};
use crate::schedule::Day;
use crate::sessions::Sessions;
use crate::store::{Fields, Store, utf16_cmp};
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
    /// made an Account or, for one made without, later
    /// ([`super::AccountNotes::set_currency`], obf-1363); anything else,
    /// or none, reads as no currency.
    pub const CURRENCY: &str = "account:currency";

    /// The IBAN of the bank account (obf-1363, ADR 0092): without white
    /// space, `a` to `z` in capitals ([`super::ibans::compact`]); absent
    /// when none. One its ISO 13616 check fails is kept and only marked.
    pub const IBAN: &str = "account:iban";

    /// The BIC of its bank, as [`IBAN`] is kept; absent when none.
    pub const BIC: &str = "account:bic";

    /// The name of its holder as the bank has it, one line, trimmed;
    /// absent when none.
    pub const HOLDER: &str = "account:holder";

    /// Whether it is the person's own (obf-1363, ADR 0092): only
    /// [`NOT_MINE`] marks one that is not, so an Account made before, or
    /// without the field, is Mine. Only those that are count in the
    /// Finances page's list and totals
    /// ([`super::AccountNotes::accounts`]).
    pub const MINE: &str = "account:mine";

    /// The value of [`MINE`] of an Account that is not the person's own.
    pub const NOT_MINE: &str = "false";

    /// The number of the payment card the Account keeps (obf-1379, ADR
    /// 0093): its digits only, 12 to 19 of them
    /// ([`super::cards::number_of`]); absent when none. A secret: shown
    /// masked, never searched or given to the AI but for its last four
    /// digits.
    pub const CARD_NUMBER: &str = "account:card_number";

    /// The month the card expires, `YYYY-MM`
    /// ([`super::cards::expiry_of`]); absent when none.
    pub const CARD_EXPIRY: &str = "account:card_expiry";

    /// The name on the card, one line, trimmed; absent when none.
    pub const CARD_NAME: &str = "account:card_name";

    /// The card's security code, one line, trimmed; absent when none. A
    /// secret as a Login's password is: never searched or given to the
    /// AI.
    pub const CARD_CODE: &str = "account:card_code";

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

/// The IBANs of Accounts (obf-1363, ADR 0092), the Dart core's
/// `AccountIbans`: kept without white space and in capitals, shown in
/// groups of four, checked by ISO 13616's mod 97.
pub mod ibans {
    /// `typed` as [`super::keys::IBAN`] keeps it: without white space
    /// (`char::is_whitespace`), `a` to `z` in capitals, the rest as it
    /// is. Also how a BIC is kept.
    pub fn compact(typed: &str) -> String {
        typed
            .chars()
            .filter(|c| !c.is_whitespace())
            .map(|c| c.to_ascii_uppercase())
            .collect()
    }

    /// `iban`, [`compact`], in groups of four characters a space apart,
    /// the last one shorter where it comes out so: `DE89 3704 0044 0532
    /// 0130 00`.
    pub fn grouped(iban: &str) -> String {
        let chars: Vec<char> = compact(iban).chars().collect();
        chars
            .chunks(4)
            .map(|group| group.iter().collect::<String>())
            .collect::<Vec<_>>()
            .join(" ")
    }

    /// Whether `iban`, [`compact`], passes ISO 13616's check: 15 to 34
    /// characters, two letters `A` to `Z`, two digits, then letters and
    /// digits, which read from the fifth on with the first four after
    /// them, each letter as 10 to 35, leave 1 divided by 97.
    pub fn is_valid(iban: &str) -> bool {
        let chars: Vec<char> = compact(iban).chars().collect();
        if chars.len() < 15 || chars.len() > 34 {
            return false;
        }
        let formed = chars.iter().enumerate().all(|(i, c)| match i {
            0 | 1 => c.is_ascii_uppercase(),
            2 | 3 => c.is_ascii_digit(),
            _ => c.is_ascii_uppercase() || c.is_ascii_digit(),
        });
        if !formed {
            return false;
        }
        let mut rest: u32 = 0;
        for c in chars.iter().skip(4).chain(chars.iter().take(4)) {
            // A digit is itself, a letter `A` to `Z` 10 to 35: one place
            // more. Below 97 times 100 plus 35, nothing wraps.
            let Some(value) = c.to_digit(36) else {
                return false;
            };
            let scale = if value < 10 { 10 } else { 100 };
            rest = rest
                .wrapping_mul(scale)
                .wrapping_add(value)
                .wrapping_rem(97);
        }
        rest == 1
    }
}

/// The payment cards of Accounts (obf-1379, ADR 0093), the Dart core's
/// `AccountCards`: the number kept as digits, shown masked or in groups
/// of four, checked by Luhn; the expiry kept as `YYYY-MM`.
pub mod cards {
    use crate::schedule::Day;

    /// The fewest digits a card number holds.
    pub const MIN_DIGITS: usize = 12;

    /// The most digits a card number holds.
    pub const MAX_DIGITS: usize = 19;

    /// The dots before the last four digits of a masked number.
    pub const DOTS: &str = "\u{2022}\u{2022}\u{2022}\u{2022}";

    /// The number `typed` as [`super::keys::CARD_NUMBER`] keeps it:
    /// without white space (`char::is_whitespace`) and `-`; `None` unless
    /// what is left is [`MIN_DIGITS`] to [`MAX_DIGITS`] digits `0` to `9`.
    pub fn number_of(typed: &str) -> Option<String> {
        let mut out = String::new();
        for c in typed.chars() {
            if c.is_whitespace() || c == '-' {
                continue;
            }
            if !c.is_ascii_digit() {
                return None;
            }
            out.push(c);
        }
        (MIN_DIGITS..=MAX_DIGITS)
            .contains(&out.len())
            .then_some(out)
    }

    /// Whether `number`, as [`number_of`] keeps it, passes the Luhn
    /// check: every second digit from the last one leftwards doubled, 9
    /// taken off one over 9, all added up end in 0. False for no number.
    pub fn is_luhn_valid(number: &str) -> bool {
        let Some(digits) = number_of(number) else {
            return false;
        };
        let mut sum: u32 = 0;
        for (i, c) in digits.chars().rev().enumerate() {
            let Some(mut d) = c.to_digit(10) else {
                return false;
            };
            if !i.is_multiple_of(2) {
                // At most 18, so nothing wraps.
                d = d.wrapping_mul(2);
                if d > 9 {
                    d = d.wrapping_sub(9);
                }
            }
            // At most 19 digits of at most 9 each.
            sum = sum.wrapping_add(d);
        }
        sum.is_multiple_of(10)
    }

    /// The last four characters of `number`, as [`number_of`] keeps it;
    /// all of a shorter one.
    pub fn last_four(number: &str) -> String {
        let chars: Vec<char> = number.chars().collect();
        chars.iter().skip(chars.len().saturating_sub(4)).collect()
    }

    /// `number` as it shows until revealed: `•••• 4821`.
    pub fn masked(number: &str) -> String {
        format!("{DOTS} {}", last_four(number))
    }

    /// `number` in groups of four characters a space apart, the last one
    /// shorter where it comes out so: `4111 1111 1111 1111`.
    pub fn grouped(number: &str) -> String {
        let chars: Vec<char> = number.chars().collect();
        chars
            .chunks(4)
            .map(|group| group.iter().collect::<String>())
            .collect::<Vec<_>>()
            .join(" ")
    }

    /// The expiry `typed` as [`super::keys::CARD_EXPIRY`] keeps it,
    /// `YYYY-MM`: trimmed, `MM/YY` or `MM/YYYY`, the month of one or two
    /// digits and spaces allowed around the `/`, a year of two digits in
    /// 2000 to 2099, or `YYYY-MM`; digits `0` to `9` only, the month 1 to
    /// 12. `None` for anything else.
    pub fn expiry_of(typed: &str) -> Option<String> {
        let text = typed.trim();
        let chars: Vec<char> = text.chars().collect();
        let (month, year) = if chars.len() == 7 && chars.get(4) == Some(&'-') {
            let year: String = chars.iter().take(4).collect();
            let month: String = chars.iter().skip(5).collect();
            if !digits(&year) || !digits(&month) {
                return None;
            }
            (month, year)
        } else {
            let parts: Vec<&str> = text.split('/').collect();
            let [month, year] = parts.as_slice() else {
                return None;
            };
            let (month, year) = (month.trim(), year.trim());
            if !digits(month) || !digits(year) || month.len() > 2 {
                return None;
            }
            let year = match year.len() {
                2 => format!("20{year}"),
                4 => year.to_string(),
                _ => return None,
            };
            (month.to_string(), year)
        };
        let number: u32 = month.parse().ok()?;
        if !(1..=12).contains(&number) {
            return None;
        }
        Some(format!("{year}-{number:02}"))
    }

    /// `expiry` as the apps show it, `MM/YY`; as it is when
    /// [`expiry_of`] reads no expiry in it.
    pub fn shown_expiry(expiry: &str) -> String {
        match expiry_of(expiry) {
            Some(kept) => format!(
                "{}/{}",
                kept.get(5..).unwrap_or_default(),
                kept.get(2..4).unwrap_or_default()
            ),
            None => expiry.to_string(),
        }
    }

    /// Whether a card of the `expiry` has expired on `today`: it is valid
    /// through the last day of its month. False for an `expiry`
    /// [`expiry_of`] reads none in.
    pub fn is_expired(expiry: &str, today: Day) -> bool {
        let Some(kept) = expiry_of(expiry) else {
            return false;
        };
        let year: Option<i64> = kept.get(..4).and_then(|y| y.parse().ok());
        let month: Option<u32> = kept.get(5..).and_then(|m| m.parse().ok());
        match (year, month) {
            (Some(year), Some(month)) => (year, month) < (today.year, today.month),
            _ => false,
        }
    }

    /// Whether `text` is one or more digits `0` to `9`.
    fn digits(text: &str) -> bool {
        !text.is_empty() && text.chars().all(|c| c.is_ascii_digit())
    }
}

/// The payment card an Account keeps (obf-1379, ADR 0093), each part
/// `None` for none. `number` and `code` are secrets: the apps show them
/// covered until tapped, and only [`AccountCard::last_four`] goes to
/// Search and the AI.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct AccountCard {
    /// Its digits, [`cards::number_of`].
    pub number: Option<String>,
    /// `YYYY-MM`, [`cards::expiry_of`].
    pub expiry: Option<String>,
    /// The name on the card.
    pub name_on_card: Option<String>,
    /// The security code.
    pub code: Option<String>,
}

impl AccountCard {
    /// The last four digits of its number; `None` for none.
    pub fn last_four(&self) -> Option<String> {
        self.number.as_deref().map(cards::last_four)
    }

    /// Its number as it shows until revealed, `•••• 4821`; `None` for
    /// none.
    pub fn masked(&self) -> Option<String> {
        self.number.as_deref().map(cards::masked)
    }

    /// Whether its number passes the Luhn check; false for none. A wrong
    /// one is only marked, never refused.
    pub fn luhn_valid(&self) -> bool {
        self.number.as_deref().is_some_and(cards::is_luhn_valid)
    }

    /// Whether the card has expired on `today` ([`cards::is_expired`]);
    /// false without an expiry.
    pub fn is_expired(&self, today: Day) -> bool {
        self.expiry
            .as_deref()
            .is_some_and(|e| cards::is_expired(e, today))
    }
}

/// A payment card as given to [`AccountNotes::set_card`] and
/// [`AccountNotes::add_card`] (obf-1379): each `None` or blank for none.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct CardDetails {
    /// The number, with or without spaces and `-`.
    pub number: Option<String>,
    /// The expiry, `MM/YY`, `MM/YYYY` or `YYYY-MM`.
    pub expiry: Option<String>,
    /// The name on the card, one line.
    pub name_on_card: Option<String>,
    /// The security code, one line.
    pub code: Option<String>,
}

impl CardDetails {
    /// The values as they are written, by their keys: the number
    /// [`cards::number_of`], the expiry [`cards::expiry_of`], the name
    /// and the code trimmed, each `None` when blank. Refused for a number
    /// or an expiry that is none such, and a name or a code of more than
    /// one line.
    fn values(&self) -> Result<Vec<(&'static str, Option<String>)>> {
        let blankless = |v: &Option<String>| {
            v.as_deref()
                .filter(|v| !v.trim().is_empty())
                .map(str::to_string)
        };
        // The value typed is left out of the refusal: it may be a secret.
        let number = blankless(&self.number)
            .map(|v| cards::number_of(&v).ok_or_else(|| Error::Invalid("no card number".into())))
            .transpose()?;
        let expiry = blankless(&self.expiry)
            .map(|v| cards::expiry_of(&v).ok_or_else(|| Error::Invalid("no expiry".into())))
            .transpose()?;
        Ok(vec![
            (keys::CARD_NUMBER, number),
            (keys::CARD_EXPIRY, expiry),
            (keys::CARD_NAME, one_line(self.name_on_card.as_deref())?),
            (keys::CARD_CODE, one_line(self.code.as_deref())?),
        ])
    }
}

/// An Account as its Note holds it: its Name and Description are the
/// Note's text.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AccountNote {
    pub note_id: String,
    /// Its ISO 4217 code; `None` for none, and for a value that is no code.
    pub currency: Option<String>,
    /// Its IBAN, [`ibans::compact`]; `None` for none (obf-1363).
    pub iban: Option<String>,
    /// Its bank's BIC, kept as `iban`; `None` for none.
    pub bic: Option<String>,
    /// The name of its holder; `None` for none.
    pub holder: Option<String>,
    /// Whether it is the person's own ([`keys::MINE`]).
    pub is_mine: bool,
    /// The payment card it keeps (obf-1379); `None` while none of its
    /// parts is there.
    pub card: Option<AccountCard>,
}

impl AccountNote {
    /// How many decimals its amounts show.
    pub fn decimals(&self) -> u32 {
        account_currencies::decimals(self.currency.as_deref())
    }

    /// Whether its IBAN passes ISO 13616's check ([`ibans::is_valid`]);
    /// false for none. A wrong one is only marked, never refused.
    pub fn iban_valid(&self) -> bool {
        self.iban.as_deref().is_some_and(ibans::is_valid)
    }
}

/// The bank details of an Account as given to
/// [`AccountNotes::set_details`], [`AccountNotes::make_held`] and
/// [`AccountNotes::add_bank_account`] (obf-1363): each `None` or empty for none.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct AccountDetails {
    /// The IBAN, with or without spaces.
    pub iban: Option<String>,
    /// The BIC of its bank.
    pub bic: Option<String>,
    /// The name of its holder, one line.
    pub holder: Option<String>,
}

impl AccountDetails {
    /// The values as they are written: the IBAN and the BIC
    /// [`ibans::compact`], the holder trimmed, each `None` when empty.
    /// Refused for a holder of more than one line.
    fn values(&self) -> Result<DetailValues> {
        let compacted =
            |v: &Option<String>| v.as_deref().map(ibans::compact).filter(|v| !v.is_empty());
        Ok(DetailValues {
            iban: compacted(&self.iban),
            bic: compacted(&self.bic),
            holder: one_line(self.holder.as_deref())?,
        })
    }
}

/// [`AccountDetails`] as they are written.
struct DetailValues {
    iban: Option<String>,
    bic: Option<String>,
    holder: Option<String>,
}

/// The Account `note_id` as its current `fields` hold it.
fn account_of(note_id: &str, fields: &Fields) -> AccountNote {
    let compacted = |key: &str| {
        fields
            .get(key)
            .map(ibans::compact)
            .filter(|v| !v.is_empty())
    };
    let trimmed = |key: &str| {
        fields
            .get(key)
            .map(str::trim)
            .filter(|v| !v.is_empty())
            .map(str::to_string)
    };
    let card = AccountCard {
        number: cards::number_of(fields.get(keys::CARD_NUMBER).unwrap_or("")),
        expiry: cards::expiry_of(fields.get(keys::CARD_EXPIRY).unwrap_or("")),
        name_on_card: trimmed(keys::CARD_NAME),
        code: trimmed(keys::CARD_CODE),
    };
    AccountNote {
        note_id: note_id.to_string(),
        currency: fields
            .get(keys::CURRENCY)
            .filter(|c| account_currencies::is_code(Some(c)))
            .map(str::to_string),
        iban: compacted(keys::IBAN),
        bic: compacted(keys::BIC),
        holder: fields
            .get(keys::HOLDER)
            .map(str::trim)
            .filter(|h| !h.is_empty())
            .map(str::to_string),
        is_mine: fields.get(keys::MINE) != Some(keys::NOT_MINE),
        card: (card != AccountCard::default()).then_some(card),
    }
}

/// A Person holding an Account by a Relation
/// [`crate::relations::kinds::HOLDS`] (obf-1363): the Person's Note and
/// its name, as its card line "Held by Anna Weber" names it. Its Note may
/// be of any kind (obf-1382), such as a Person that came in a Pack as a
/// Plain Note.
#[derive(Debug, Clone)]
pub struct AccountHolder {
    pub person: Note,
    /// The first line with words of what the Person's Note shows
    /// ([`Note::shown_name`]), trimmed; empty for none.
    pub name: String,
}

/// An Account a Person holds by a Relation
/// [`crate::relations::kinds::HOLDS`] (obf-1363): its Note and what the
/// Account holds, its IBAN among it.
#[derive(Debug, Clone)]
pub struct HeldAccount {
    pub note: Note,
    pub account: AccountNote,
}

/// The bank details of an Account as a Pack carries them (obf-1363, ADR
/// 0092), as the Dart core's `AccountFields`: its IBAN, BIC, holder and
/// currency, each `None` for none. Never whether it is Mine, its card,
/// its Transactions or its balance: a Pack is anybody's file.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct AccountFields {
    /// Its IBAN and its bank's BIC, [`ibans::compact`].
    pub iban: Option<String>,
    pub bic: Option<String>,
    /// The name of its holder, trimmed.
    pub holder: Option<String>,
    /// Its ISO 4217 code ([`account_currencies::is_code`]).
    pub currency: Option<String>,
}

impl AccountFields {
    /// The fields of `account` a Pack carries.
    pub fn of(account: &AccountNote) -> AccountFields {
        AccountFields {
            iban: account.iban.clone(),
            bic: account.bic.clone(),
            holder: account.holder.clone(),
            currency: account.currency.clone(),
        }
    }

    /// The fields as a Pack holds them, keys sorted, those it lacks left
    /// out: `bic`, `currency`, `holder` and `iban` texts. With none of
    /// them it is `{}`, so the Note still arrives as an Account.
    pub fn to_json(&self) -> serde_json::Value {
        let pairs: Vec<(&str, serde_json::Value)> = [
            ("bic", &self.bic),
            ("currency", &self.currency),
            ("holder", &self.holder),
            ("iban", &self.iban),
        ]
        .into_iter()
        .filter_map(|(key, value)| Some((key, serde_json::Value::String(value.clone()?))))
        .collect();
        crate::sent::object(pairs)
    }

    /// The fields `json` holds; `None` when it is no object, or when
    /// `bic`, `currency`, `holder` or `iban` is there, not null, and no
    /// text. Each reads as an Account's field reads: the IBAN and the BIC
    /// [`ibans::compact`], the holder trimmed, each none when empty, a
    /// currency that is no code none. An IBAN whose check fails is kept.
    /// Other keys are left for a later version.
    pub fn from_json(json: &serde_json::Value) -> Option<AccountFields> {
        let object = json.as_object()?;
        // Absent or null is none; anything else must be a text.
        let text = |key: &str| -> Option<Option<String>> {
            match object.get(key) {
                None | Some(serde_json::Value::Null) => Some(None),
                Some(value) => value.as_str().map(|v| Some(v.to_string())),
            }
        };
        let compacted =
            |value: Option<String>| value.map(|v| ibans::compact(&v)).filter(|v| !v.is_empty());
        let (bic, currency, holder, iban) = (
            text("bic")?,
            text("currency")?,
            text("holder")?,
            text("iban")?,
        );
        Some(AccountFields {
            iban: compacted(iban),
            bic: compacted(bic),
            holder: holder
                .map(|h| h.trim().to_string())
                .filter(|h| !h.is_empty()),
            currency: currency.filter(|c| account_currencies::is_code(Some(c.as_str()))),
        })
    }

    /// Makes the new Note `note_id` an Account of these fields, as
    /// [`AccountNotes::make_held`] writes one: its kind, its currency
    /// when it has one, not Mine, then its IBAN, BIC and holder where it
    /// has them. Not spawned, as a Login a Pack brings: the Note is filed
    /// already. With `whole` (obf-1383), what a Backup or a Legacy space
    /// brings beside: Mine left unwritten where it was Mine, then its
    /// card, its Transactions and its import columns
    /// ([`AccountWhole::write_to`]).
    pub fn write_to(
        &self,
        store: &Store,
        note_id: &str,
        whole: Option<&AccountWhole>,
    ) -> Result<()> {
        let kind = keys::kind_of(&store.new_id()?);
        store.append(note_id, checklist_keys::KIND, Some(&kind), None)?;
        if let Some(currency) = &self.currency {
            store.append(note_id, keys::CURRENCY, Some(currency), None)?;
        }
        if !whole.is_some_and(|w| w.mine) {
            store.append(note_id, keys::MINE, Some(keys::NOT_MINE), None)?;
        }
        for (field, value) in [
            (keys::IBAN, &self.iban),
            (keys::BIC, &self.bic),
            (keys::HOLDER, &self.holder),
        ] {
            if let Some(value) = value {
                store.append(note_id, field, Some(value), None)?;
            }
        }
        if let Some(whole) = whole {
            whole.write_to(store, note_id)?;
        }
        Ok(())
    }
}

/// What of an Account only a Backup's Notes taken back and a Legacy
/// space's Area taken over bring beside its bank details (obf-1383,
/// obf-1391, ADR 0092), as the Dart core's `AccountWhole`: whether it is
/// Mine, its card, its Transactions, the removed ones as removed, and the
/// columns its statements are imported by. It lies in a Pack read here
/// alone: no Pack's file writes or reads it, so a Pack handed to others
/// never carries it, and no file can make an Account Mine or give it a
/// card, Transactions or import columns.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct AccountWhole {
    /// Whether it comes back the person's own: as it was in the person's
    /// own Backup, never from another person's Legacy space.
    pub mine: bool,
    /// Its card, the number and the code with it, as a Login's password
    /// comes back on the same way (ADR 0064); `None` for none.
    pub card: Option<AccountCard>,
    /// Its Transactions not removed, newest first, as
    /// [`AccountNotes::transactions`] lists them.
    pub transactions: Vec<AccountTransaction>,
    /// Its removed Transactions, newest first, each with the value of its
    /// [`transaction_keys::TRASHED`] as it was stored (obf-1391): they
    /// come back removed, as they lay there.
    pub removed: Vec<(AccountTransaction, String)>,
    /// The columns its CSV statements were imported by
    /// ([`crate::account_statements::AccountStatements::import_columns`],
    /// obf-1391); `None` for none.
    pub columns: Option<ImportColumns>,
}

impl AccountWhole {
    /// Writes the card, the Transactions and the import columns of the new
    /// Account `note_id`: the card's number, expiry, name and code where
    /// it has them, in the order [`AccountNotes::set_card`] writes them;
    /// then each Transaction not removed as a new one of `note_id`, the
    /// oldest first, its values as they were and dated when it was first
    /// written, so they list in the order they had; then the removed ones
    /// so, the oldest first, each removed last as it was (obf-1391); then
    /// the columns, as
    /// [`crate::account_statements::AccountStatements::set_import_columns`]
    /// writes them for `note_id`.
    pub fn write_to(&self, store: &Store, note_id: &str) -> Result<()> {
        if let Some(card) = &self.card {
            for (field, value) in [
                (keys::CARD_NUMBER, &card.number),
                (keys::CARD_EXPIRY, &card.expiry),
                (keys::CARD_NAME, &card.name_on_card),
                (keys::CARD_CODE, &card.code),
            ] {
                if let Some(value) = value {
                    store.append(note_id, field, Some(value), None)?;
                }
            }
        }
        for t in self.transactions.iter().rev() {
            write_transaction(store, note_id, t, None)?;
        }
        for (t, trashed) in self.removed.iter().rev() {
            write_transaction(store, note_id, t, Some(trashed.as_str()))?;
        }
        if let Some(columns) = &self.columns {
            store.append(
                person_settings_keys::ENTITY,
                &statement_keys::import_columns(note_id),
                Some(&columns.encode()),
                None,
            )?;
        }
        Ok(())
    }
}

/// Writes `t` as a new Transaction of `note_id`, its values as they were
/// and dated when it was first written, removed with `trashed` when given
/// (obf-1391), as the Dart core's `AccountWhole._writeTransaction`.
fn write_transaction(
    store: &Store,
    note_id: &str,
    t: &AccountTransaction,
    trashed: Option<&str>,
) -> Result<()> {
    let id = format!("{}{}", transaction_keys::PREFIX, store.new_id()?);
    let at = Some(t.written);
    let (date, amount) = (t.date.to_string(), t.amount.to_string());
    store.append(
        &id,
        transaction_keys::TYPE,
        Some(transaction_keys::TYPE_TRANSACTION),
        at,
    )?;
    store.append(&id, transaction_keys::NOTE, Some(note_id), at)?;
    store.append(&id, transaction_keys::DATE, Some(&date), at)?;
    store.append(&id, transaction_keys::AMOUNT, Some(&amount), at)?;
    for (key, value) in [
        (transaction_keys::PAYEE, t.payee.clone()),
        (transaction_keys::CATEGORY, t.category.clone()),
        (transaction_keys::TEXT, t.text.clone()),
        (transaction_keys::REFERENCE, t.reference.clone()),
        (transaction_keys::DETAILS, encode_details(&t.details)),
        (transaction_keys::TRASHED, trashed.map(str::to_string)),
    ] {
        if let Some(value) = value {
            store.append(&id, key, Some(&value), at)?;
        }
    }
    Ok(())
}

/// The name a holder goes by ([`AccountHolder::name`]): the first line
/// with words of what `person` shows ([`Note::shown_name`]), trimmed;
/// empty for none.
pub fn holder_name(person: &Note) -> String {
    split_lines(&person.shown_name())
        .iter()
        .map(|line| line.trim())
        .find(|line| !line.is_empty())
        .unwrap_or_default()
        .to_string()
}

/// What search reads of an Account beside its text (obf-1363, ADR 0092):
/// its IBAN compact and in groups of four, so a search typed either way
/// finds it ([`ibans`]), and the last four digits of its card's number,
/// never the whole number nor its security code (obf-1379, ADR 0093);
/// empty for any other Note, of the current `fields` of a Note.
pub fn search_texts_of(fields: &Fields) -> Vec<String> {
    if parse_list_kind(fields.get(checklist_keys::KIND)).map(|(list, _)| list)
        != Some(keys::ACCOUNT)
    {
        return Vec::new();
    }
    let mut texts = Vec::new();
    let iban = ibans::compact(fields.get(keys::IBAN).unwrap_or(""));
    if !iban.is_empty() {
        let grouped = ibans::grouped(&iban);
        let differs = grouped != iban;
        texts.push(iban);
        if differs {
            texts.push(grouped);
        }
    }
    if let Some(number) = cards::number_of(fields.get(keys::CARD_NUMBER).unwrap_or("")) {
        texts.push(cards::last_four(&number));
    }
    texts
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

/// What search reads of a Transaction (obf-1362, ADR 0090), as
/// [`crate::search::Search`] finds its Account by it and
/// [`AccountNotes::transactions_matching`] finds it: its `payee`, its
/// `text` and its `reference`, and the values of its bank `details` while
/// `bank_details`, never their names. The AI's searches leave the details
/// out while the person does not let it read them
/// (`AccountStatements::ai_reads_details`), as the Dart core's
/// `searchTextsOfTransaction`.
pub fn search_texts_of_transaction(
    payee: Option<&str>,
    text: Option<&str>,
    reference: Option<&str>,
    details: &[(String, String)],
    bank_details: bool,
) -> Vec<String> {
    let mut texts: Vec<String> = [payee, text]
        .into_iter()
        .flatten()
        .map(str::to_string)
        .collect();
    // The AI is never handed the reference, so it searches it only with
    // the details.
    if bank_details {
        texts.extend(reference.map(str::to_string));
        texts.extend(details.iter().map(|(_, value)| value.clone()));
    }
    texts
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
        Ok(Some(account_of(
            note_id,
            &self.store.current_fields(note_id)?,
        )))
    }

    /// Whether the Account `note_id` is the person's own ([`keys::MINE`],
    /// obf-1363): true for one without the field, as every Account made
    /// before it.
    pub fn is_mine(&self, note_id: &str) -> Result<bool> {
        Ok(self.store.current(note_id, keys::MINE)?.as_deref() != Some(keys::NOT_MINE))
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
        self.make_as(note_id, Some(currency), true)
    }

    /// Makes the Plain Note `note_id` an Account, the kind, the currency
    /// when given and, for one not `mine`, [`keys::MINE`] in one batch,
    /// as [`AccountNotes::make`] does.
    fn make_as(&self, note_id: &str, currency: Option<&str>, mine: bool) -> Result<()> {
        if let Some(currency) = currency
            && !account_currencies::is_code(Some(currency))
        {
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
            if let Some(currency) = currency
                && s.current(note_id, keys::CURRENCY)?.as_deref() != Some(currency)
            {
                s.append(note_id, keys::CURRENCY, Some(currency), None)?;
            }
            if !mine && s.current(note_id, keys::MINE)?.as_deref() != Some(keys::NOT_MINE) {
                s.append(note_id, keys::MINE, Some(keys::NOT_MINE), None)?;
            }
            if !note.spawned {
                let at = dart_iso(s.now());
                s.append(note_id, note_keys::SPAWNED, Some(&at), None)?;
            }
            Ok(())
        })
    }

    /// Makes the Plain Note `note_id` an Account the Person `person_id`
    /// holds (obf-1363, ADR 0092): not the person's own ([`keys::MINE`]),
    /// in `currency` when given, else in none until
    /// [`AccountNotes::set_currency`] gives it one, with the IBAN, BIC
    /// and holder given ([`AccountNotes::set_details`]), and the Person
    /// given a Relation [`relation_kinds::HOLDS`] to it, all in one batch.
    /// Refused for a currency that is no code, a holder of more than one
    /// line, and where [`AccountNotes::may_make`] says no for the Note or
    /// [`AccountNotes::may_hold`] for the Person.
    pub fn make_held(
        &self,
        note_id: &str,
        person_id: &str,
        currency: Option<&str>,
        details: &AccountDetails,
    ) -> Result<()> {
        if let Some(currency) = currency
            && !account_currencies::is_code(Some(currency))
        {
            return Err(Error::Invalid(format!("no currency code: {currency}")));
        }
        let values = details.values()?;
        if !self.may_make(note_id)? {
            return Err(Error::Invalid(format!(
                "{note_id} may not be made an Account here"
            )));
        }
        if !self.may_hold(person_id, note_id)? {
            return Err(Error::Invalid(format!(
                "{person_id} may not hold {note_id}"
            )));
        }
        self.store.batch(|| {
            self.make_as(note_id, currency, false)?;
            self.write_details(note_id, &values)?;
            Relations::new(self.store).relate(person_id, note_id, relation_kinds::HOLDS, "")?;
            Ok(())
        })
    }

    /// Whether the Person `person_id` may be given a Relation
    /// [`relation_kinds::HOLDS`] to the Note `note_id` (obf-1363): a
    /// Person in the lists that does not hold it yet, where
    /// [`Relations::may_relate`] says yes.
    pub fn may_hold(&self, person_id: &str, note_id: &str) -> Result<bool> {
        let Some(person) = Notes::new(self.store).by_id(person_id)? else {
            return Ok(false);
        };
        let relations = Relations::new(self.store);
        Ok(!person.is_trashed()
            && !person.is_merged()
            && NoteKind::of(self.store, person_id)? == NoteKind::Person
            && relations.may_relate(person_id, note_id)?
            && !relations
                .held_by(person_id)?
                .iter()
                .any(|r| r.target == note_id && r.kind == relation_kinds::HOLDS))
    }

    /// Whether this Device may add a bank account to the Person
    /// `person_id` with [`AccountNotes::add_bank_account`] (obf-1363): a Person in
    /// the lists it may change, as it holds the Relation, with room for
    /// one more, in a place this Device may write in.
    pub fn may_add_bank_account(&self, person_id: &str) -> Result<bool> {
        let Some(person) = Notes::new(self.store).by_id(person_id)? else {
            return Ok(false);
        };
        if person.is_trashed() || person.is_merged() {
            return Ok(false);
        }
        Ok(NoteKind::of(self.store, person_id)? == NoteKind::Person
            && self.store.may_change(person_id)?
            && Relations::new(self.store).held_by(person_id)?.len() < relation_keys::MAX_PER_NOTE
            && match person.place.as_deref() {
                Some(place) => self.store.may_write_in(place)?,
                None => true,
            })
    }

    /// "Add bank account…" of a Person (obf-1363, ADR 0092): a new Note
    /// where the Person is, its text `name` or, when that is blank, the
    /// first of the IBAN in groups of four, the BIC and the holder given,
    /// made an Account the Person holds without a currency
    /// ([`AccountNotes::make_held`]); returns its id. Refused where all
    /// four are blank or the holder is of more than one line, and where
    /// [`AccountNotes::may_add_bank_account`] says no.
    pub fn add_bank_account(
        &self,
        person_id: &str,
        name: &str,
        details: &AccountDetails,
    ) -> Result<String> {
        let values = details.values()?;
        let grouped = ibans::grouped(values.iban.as_deref().unwrap_or(""));
        let text = [
            name.trim(),
            grouped.as_str(),
            values.bic.as_deref().unwrap_or(""),
            values.holder.as_deref().unwrap_or(""),
        ]
        .into_iter()
        .find(|t| !t.is_empty())
        .ok_or_else(|| Error::Invalid("nothing to make an Account of".into()))?
        .to_string();
        let refused =
            || Error::Invalid(format!("no bank account may be added to {person_id} here"));
        let Some(person) = Notes::new(self.store).by_id(person_id)? else {
            return Err(refused());
        };
        if !self.may_add_bank_account(person_id)? {
            return Err(refused());
        }
        self.store.batch(|| {
            let id = Notes::new(self.store)
                .capture(&text, person.place.as_deref(), None)?
                .id;
            self.make_held(&id, person_id, None, details)?;
            Ok(id)
        })
    }

    /// Whether this Device may change the IBAN, BIC, holder and Mine of
    /// the Account `note_id` (obf-1363): one in the lists it may change.
    pub fn may_change_details(&self, note_id: &str) -> Result<bool> {
        let Some(note) = Notes::new(self.store).by_id(note_id)? else {
            return Ok(false);
        };
        Ok(!note.is_trashed()
            && !note.is_merged()
            && self.is_account(note_id)?
            && self.store.may_change(note_id)?)
    }

    /// Sets the IBAN, the BIC and the holder of the Account `note_id`
    /// (obf-1363, ADR 0092): the IBAN and the BIC [`ibans::compact`], the
    /// holder trimmed, each none when empty; only those that differ are
    /// written. An IBAN whose check fails is kept. Refused for a holder of
    /// more than one line and where [`AccountNotes::may_change_details`]
    /// says no.
    pub fn set_details(&self, note_id: &str, details: &AccountDetails) -> Result<()> {
        let values = details.values()?;
        if !self.may_change_details(note_id)? {
            return Err(Error::Invalid(format!("may not change {note_id}")));
        }
        self.store.batch(|| self.write_details(note_id, &values))
    }

    /// Marks the Account `note_id` the person's own or not
    /// ([`keys::MINE`], obf-1363): Mine writes the field to null, not
    /// Mine [`keys::NOT_MINE`]; nothing where it is so already. Refused
    /// where [`AccountNotes::may_change_details`] says no.
    pub fn set_mine(&self, note_id: &str, mine: bool) -> Result<()> {
        if !self.may_change_details(note_id)? {
            return Err(Error::Invalid(format!("may not change {note_id}")));
        }
        if self.is_mine(note_id)? == mine {
            return Ok(());
        }
        let value = (!mine).then_some(keys::NOT_MINE);
        self.store
            .append(note_id, keys::MINE, value, None)
            .map(drop)
    }

    /// Whether this Device may give the Account `note_id`, which has no
    /// currency, the currency `currency`, or any when none is given
    /// (obf-1363, ADR 0092): as [`AccountNotes::may_change_details`],
    /// and, while it holds a Transaction, removed ones included, only a
    /// currency of two decimals, in whose minor units they were read so
    /// far.
    pub fn may_set_currency(&self, note_id: &str, currency: Option<&str>) -> Result<bool> {
        if !self.may_change_details(note_id)?
            || self.by_note(note_id)?.is_some_and(|a| a.currency.is_some())
        {
            return Ok(false);
        }
        let Some(currency) = currency else {
            return Ok(true);
        };
        Ok(account_currencies::is_code(Some(currency))
            && (self.all()?.get(note_id).is_none_or(Vec::is_empty)
                || account_currencies::decimals(Some(currency)) == 2))
    }

    /// Gives the Account `note_id`, which has none, the currency
    /// `currency` once (obf-1363, ADR 0092), as [`AccountNotes::make`]
    /// would have. Refused for one that is no code and where
    /// [`AccountNotes::may_set_currency`] says no.
    pub fn set_currency(&self, note_id: &str, currency: &str) -> Result<()> {
        if !account_currencies::is_code(Some(currency)) {
            return Err(Error::Invalid(format!("no currency code: {currency}")));
        }
        if !self.may_set_currency(note_id, Some(currency))? {
            return Err(Error::Invalid(format!(
                "{note_id} may not be given the currency {currency}"
            )));
        }
        self.store
            .append(note_id, keys::CURRENCY, Some(currency), None)
            .map(drop)
    }

    /// Whether this Device may change the payment card of the Account
    /// `note_id` (obf-1379, ADR 0093): as
    /// [`AccountNotes::may_change_details`], its author or a Manager of
    /// its Area, as a Login's password (ADR 0064).
    pub fn may_change_card(&self, note_id: &str) -> Result<bool> {
        self.may_change_details(note_id)
    }

    /// Sets the payment card of the Account `note_id` (obf-1379, ADR
    /// 0093): the number as [`cards::number_of`] keeps it, the expiry as
    /// [`cards::expiry_of`] does, the name on the card and the code
    /// trimmed, each none when `None` or blank; only those that differ
    /// are written. A number whose Luhn check fails is kept. Refused for a
    /// number or an expiry that is none such, a name or a code of more
    /// than one line, and where [`AccountNotes::may_change_card`] says no.
    pub fn set_card(&self, note_id: &str, card: &CardDetails) -> Result<()> {
        let values = card.values()?;
        if !self.may_change_card(note_id)? {
            return Err(Error::Invalid(format!("may not change {note_id}")));
        }
        self.store.batch(|| self.write_card(note_id, &values))
    }

    /// "Add card…" in Finances (obf-1379, ADR 0093): a new Note in
    /// Unsorted, its text `name` trimmed or, when that is blank, the
    /// number masked ([`cards::masked`]), never the whole of it, else the
    /// name on the card, made the person's own Account in `currency`
    /// ([`AccountNotes::make`]) with the card given
    /// ([`AccountNotes::set_card`]), all in one batch; returns its id.
    /// Refused for a currency that is no code, a card
    /// [`AccountNotes::set_card`] refuses, and where nothing names it.
    pub fn add_card(&self, name: &str, currency: &str, card: &CardDetails) -> Result<String> {
        if !account_currencies::is_code(Some(currency)) {
            return Err(Error::Invalid(format!("no currency code: {currency}")));
        }
        let values = card.values()?;
        let value = |key: &str| {
            values
                .iter()
                .find(|(k, _)| *k == key)
                .and_then(|(_, v)| v.clone())
        };
        let masked = value(keys::CARD_NUMBER)
            .map(|n| cards::masked(&n))
            .unwrap_or_default();
        let on_card = value(keys::CARD_NAME).unwrap_or_default();
        let text = [name.trim(), masked.as_str(), on_card.as_str()]
            .into_iter()
            .find(|t| !t.is_empty())
            .ok_or_else(|| Error::Invalid("nothing to name the card by".into()))?
            .to_string();
        self.store.batch(|| {
            let id = Notes::new(self.store).capture(&text, None, None)?.id;
            self.make_as(&id, Some(currency), true)?;
            self.write_card(&id, &values)?;
            Ok(id)
        })
    }

    /// Writes the card `values` of [`CardDetails`] to the Account
    /// `note_id`, those that differ.
    fn write_card(&self, note_id: &str, values: &[(&str, Option<String>)]) -> Result<()> {
        let held = self.store.current_fields(note_id)?;
        for (key, value) in values {
            if held.get(key) != value.as_deref() {
                self.store.append(note_id, key, value.as_deref(), None)?;
            }
        }
        Ok(())
    }

    /// Writes `values` to the Account `note_id`, those that differ.
    fn write_details(&self, note_id: &str, values: &DetailValues) -> Result<()> {
        let held = self.store.current_fields(note_id)?;
        for (key, value) in [
            (keys::IBAN, &values.iban),
            (keys::BIC, &values.bic),
            (keys::HOLDER, &values.holder),
        ] {
            if held.get(key) != value.as_deref() {
                self.store.append(note_id, key, value.as_deref(), None)?;
            }
        }
        Ok(())
    }

    /// The Notes holding the Account `note_id` by a Relation
    /// [`relation_kinds::HOLDS`] as [`Relations::of`] shows them
    /// (obf-1363): only those in the lists this reader sees, none of
    /// `closed`, each once, in the order it shows them. A Person mostly,
    /// but whatever its kind (obf-1382): a Person that came in a Pack is
    /// a Plain Note there, and still names who holds the Account.
    pub fn holders_of(
        &self,
        note_id: &str,
        closed: &HashSet<String>,
    ) -> Result<Vec<AccountHolder>> {
        let mut seen = HashSet::new();
        let mut out = Vec::new();
        for r in Relations::new(self.store).of(note_id, closed)? {
            if r.outgoing
                || r.relation.kind != relation_kinds::HOLDS
                || !seen.insert(r.other.id.clone())
            {
                continue;
            }
            let name = holder_name(&r.other);
            out.push(AccountHolder {
                person: r.other,
                name,
            });
        }
        Ok(out)
    }

    /// The Accounts the Person `person_id` holds by a Relation
    /// [`relation_kinds::HOLDS`] as [`Relations::of`] shows them
    /// (obf-1363): only those in the lists this reader sees, none of
    /// `closed`, each once, in the order it shows them, Mine or not.
    pub fn accounts_held_by(
        &self,
        person_id: &str,
        closed: &HashSet<String>,
    ) -> Result<Vec<HeldAccount>> {
        let mut seen = HashSet::new();
        let mut out = Vec::new();
        for r in Relations::new(self.store).of(person_id, closed)? {
            if !r.outgoing
                || r.relation.kind != relation_kinds::HOLDS
                || !seen.insert(r.other.id.clone())
            {
                continue;
            }
            if let Some(account) = self.by_note(&r.other.id)? {
                out.push(HeldAccount {
                    note: r.other,
                    account,
                });
            }
        }
        Ok(out)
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

    /// The removed Transactions of the Account `note_id`, newest first, as
    /// [`AccountNotes::transactions`] lists those not removed (obf-1391),
    /// as the Dart core's `removedTransactions`.
    pub fn removed_transactions(&self, note_id: &str) -> Result<Vec<AccountTransaction>> {
        Ok(self
            .all()?
            .get(note_id)
            .map(|list| list.iter().filter(|t| t.is_trashed).cloned().collect())
            .unwrap_or_default())
    }

    /// The Transactions of the Account `note_id` not removed that hold
    /// every word of `query`, in the order of [`AccountNotes::transactions`]
    /// (obf-1362, ADR 0090): what the search of an Account's list of
    /// Transactions finds, as the Dart core's `transactionsMatching`. The
    /// query is cut into words at its white space and each word folded as
    /// search folds it ([`fold`]); each may be found in another of the
    /// Transaction's texts: what search reads of it
    /// ([`search_texts_of_transaction`], the values of its bank details
    /// while `bank_details`), its category by the name shown
    /// ([`AccountCategories::name_of`] with `shown`) and its amount as
    /// written with either decimal sign, so "42.50" and "42,50" both find
    /// -42.50 ([`format_amount`]). A blank query gives them all; one whose
    /// words fold to nothing, such as an accent alone, none.
    pub fn transactions_matching(
        &self,
        note_id: &str,
        query: &str,
        shown: &ShownWords,
        bank_details: bool,
    ) -> Result<Vec<AccountTransaction>> {
        let all = self.transactions(note_id)?;
        let typed: Vec<&str> = query
            .split(char::is_whitespace)
            .filter(|w| !w.is_empty())
            .collect();
        if typed.is_empty() {
            return Ok(all);
        }
        let words: Vec<String> = typed
            .into_iter()
            .map(fold)
            .filter(|w| !w.is_empty())
            .collect();
        if words.is_empty() {
            return Ok(Vec::new());
        }
        let list = AccountCategories::new(self.store).categories()?;
        let currency = self.by_note(note_id)?.and_then(|a| a.currency);
        let currency = currency.as_deref();
        Ok(all
            .into_iter()
            .filter(|t| {
                let mut texts = search_texts_of_transaction(
                    t.payee.as_deref(),
                    t.text.as_deref(),
                    t.reference.as_deref(),
                    &t.details,
                    bank_details,
                );
                if let Some(category) = t.category.as_deref().filter(|c| !c.is_empty()) {
                    texts.push(account_categories::name_in(&list, category, shown));
                }
                texts.push(format_amount(t.amount, currency, "."));
                texts.push(format_amount(t.amount, currency, ","));
                let folded: Vec<String> = texts.iter().map(|text| fold(text)).collect();
                words
                    .iter()
                    .all(|w| folded.iter().any(|text| text.contains(w.as_str())))
            })
            .collect())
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

    /// The ids of the person's own Accounts in the lists, those Mine
    /// ([`keys::MINE`], obf-1363): neither in the trash nor merged, by
    /// id. What the Finances page lists and adds up, and Home counts.
    pub fn accounts(&self) -> Result<Vec<String>> {
        self.listed(true)
    }

    /// The ids of every Account in the lists, Mine or not (obf-1363):
    /// neither in the trash nor merged, by id.
    pub fn all_accounts(&self) -> Result<Vec<String>> {
        self.listed(false)
    }

    fn listed(&self, mine_only: bool) -> Result<Vec<String>> {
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
            if mine_only && fields.get(keys::MINE) == Some(keys::NOT_MINE) {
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
    /// what is no Account, or not the person's own (obf-1363), counts
    /// not.
    pub fn totals<'i>(
        &self,
        note_ids: impl IntoIterator<Item = &'i str>,
    ) -> Result<Vec<AccountTotal>> {
        let ids: BTreeSet<&str> = note_ids.into_iter().collect();
        let mut sums: Vec<AccountTotal> = Vec::new();
        for id in ids {
            let Some(account) = self.by_note(id)?.filter(|a| a.is_mine) else {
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
    /// currency first. Each Account counts once; what is no Account, or
    /// not the person's own (obf-1363), counts not.
    pub fn month_totals<'i>(
        &self,
        note_ids: impl IntoIterator<Item = &'i str>,
        day: Day,
    ) -> Result<Vec<AccountMonthTotal>> {
        let month = month_of(day);
        let ids: BTreeSet<&str> = note_ids.into_iter().collect();
        let mut sums: Vec<MonthSums> = Vec::new();
        for id in ids {
            let Some(account) = self.by_note(id)?.filter(|a| a.is_mine) else {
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
