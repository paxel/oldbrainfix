//! A Login's one-time codes (obf-1196, ADR 0064) as the Dart core's
//! `one_time_codes.dart` reads and computes them: a secret and how its
//! codes go, by the time (TOTP, RFC 6238), read from the `otpauth://`
//! link a site gives as a QR code (the Key Uri Format of Google
//! Authenticator) or from the secret alone. A link reads the same, is
//! refused for the same reason and gives the same codes in both cores.

use std::fmt;

use chrono::{DateTime, Utc};
use hmac::{Hmac, KeyInit, Mac};
use sha1::Sha1;
use sha2::{Sha256, Sha512};

/// The hash a one-time code is computed with, as its link's `algorithm`
/// names it.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum OneTimeCodeAlgorithm {
    Sha1,
    Sha256,
    Sha512,
}

impl OneTimeCodeAlgorithm {
    pub const ALL: [OneTimeCodeAlgorithm; 3] = [
        OneTimeCodeAlgorithm::Sha1,
        OneTimeCodeAlgorithm::Sha256,
        OneTimeCodeAlgorithm::Sha512,
    ];

    /// Its name in a link.
    pub fn link_name(self) -> &'static str {
        match self {
            OneTimeCodeAlgorithm::Sha1 => "SHA1",
            OneTimeCodeAlgorithm::Sha256 => "SHA256",
            OneTimeCodeAlgorithm::Sha512 => "SHA512",
        }
    }
}

/// Why a link or a secret is no one-time code this app computes, as the
/// Dart core's `OneTimeCodeProblem`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum OneTimeCodeProblem {
    /// An address of another kind, or an `otpauth://` link with a broken
    /// `%` escape or one that is no UTF-8.
    NotALink,
    /// A counter-based code (`otpauth://hotp/…`): only codes by the time
    /// (TOTP) are computed.
    CounterBased,
    /// An `otpauth://` link of a kind other than `totp` and `hotp`.
    UnknownKind,
    /// No secret, or one that is no base32 or holds no byte.
    Secret,
    /// An `algorithm` other than SHA1, SHA256 and SHA512.
    Algorithm,
    /// `digits` other than 6 and 8.
    Digits,
    /// A `period` that is no number of seconds from 1 to
    /// [`OneTimeCode::MAX_PERIOD`].
    Period,
}

impl OneTimeCodeProblem {
    /// Its name, as the Dart core's enum names it.
    pub fn name(self) -> &'static str {
        match self {
            OneTimeCodeProblem::NotALink => "notALink",
            OneTimeCodeProblem::CounterBased => "counterBased",
            OneTimeCodeProblem::UnknownKind => "unknownKind",
            OneTimeCodeProblem::Secret => "secret",
            OneTimeCodeProblem::Algorithm => "algorithm",
            OneTimeCodeProblem::Digits => "digits",
            OneTimeCodeProblem::Period => "period",
        }
    }
}

/// A Login's one-time code: its secret and how its codes are computed.
/// Its secret is never handed out, nor shown by `Debug`.
#[derive(Clone, PartialEq, Eq)]
pub struct OneTimeCode {
    secret: Vec<u8>,
    /// Who gives the code, as the link's `issuer` or its label's part
    /// before a colon says; `None` for none.
    pub issuer: Option<String>,
    /// The account the code is for, the label's part after a colon or
    /// the whole label; empty for none.
    pub account: String,
    pub algorithm: OneTimeCodeAlgorithm,
    /// How many digits a code has, 6 or 8.
    pub digits: u32,
    /// How many seconds a code holds, 1 to [`OneTimeCode::MAX_PERIOD`].
    pub period: u32,
}

impl fmt::Debug for OneTimeCode {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("OneTimeCode")
            .field("issuer", &self.issuer)
            .field("account", &self.account)
            .field("algorithm", &self.algorithm)
            .field("digits", &self.digits)
            .field("period", &self.period)
            .finish_non_exhaustive()
    }
}

impl OneTimeCode {
    pub const DEFAULT_DIGITS: u32 = 6;
    pub const DEFAULT_PERIOD: u32 = 30;
    pub const MAX_PERIOD: u32 = 300;

    /// What a one-time code's link starts with, in any case.
    pub const SCHEME: &str = "otpauth://";

    /// The one-time code `value` holds: an `otpauth://totp/…` link, or a
    /// secret alone in base32, which is computed with SHA1, 6 digits and
    /// 30 seconds and has no issuer and no account. Spaces around it are
    /// left out. In a link, the scheme and kind go in any case, the label
    /// is `%`-decoded and split at its first colon into the issuer and
    /// the account, each without spaces at its ends; the parameters'
    /// names go in any case, their values `%`-decoded with `+` a space,
    /// the first of a name counts, and one empty counts as none:
    /// `secret`, `issuer` (which goes before the label's), `algorithm`
    /// (SHA1, SHA256 or SHA512 in any case), `digits` (6 or 8) and
    /// `period` (seconds, 1 to [`Self::MAX_PERIOD`]). A secret is read in
    /// any case, with spaces anywhere and `=` at its end, bits short of a
    /// byte at its end left out.
    pub fn parse(value: &str) -> Result<OneTimeCode, OneTimeCodeProblem> {
        let trimmed = value.trim();
        if !starts_ascii(trimmed, Self::SCHEME) {
            if trimmed.contains(':') {
                return Err(OneTimeCodeProblem::NotALink);
            }
            return Ok(OneTimeCode {
                secret: base32(trimmed).ok_or(OneTimeCodeProblem::Secret)?,
                issuer: None,
                account: String::new(),
                algorithm: OneTimeCodeAlgorithm::Sha1,
                digits: Self::DEFAULT_DIGITS,
                period: Self::DEFAULT_PERIOD,
            });
        }
        let mut rest = trimmed.get(Self::SCHEME.len()..).unwrap_or_default();
        if let Some((before, _)) = rest.split_once('#') {
            rest = before;
        }
        let (path, query) = rest.split_once('?').unwrap_or((rest, ""));
        let (kind, label) = path.split_once('/').unwrap_or((path, ""));
        if kind.eq_ignore_ascii_case("hotp") {
            return Err(OneTimeCodeProblem::CounterBased);
        }
        if !kind.eq_ignore_ascii_case("totp") {
            return Err(OneTimeCodeProblem::UnknownKind);
        }
        let label = percent_decoded(label, false).ok_or(OneTimeCodeProblem::NotALink)?;
        let mut params: Vec<(String, String)> = Vec::new();
        for pair in query.split('&').filter(|pair| !pair.is_empty()) {
            let (name, value) = pair.split_once('=').unwrap_or((pair, ""));
            let name = percent_decoded(name, true).ok_or(OneTimeCodeProblem::NotALink)?;
            let value = percent_decoded(value, true).ok_or(OneTimeCodeProblem::NotALink)?;
            let name = name.to_ascii_lowercase();
            if !params.iter().any(|(known, _)| *known == name) {
                params.push((name, value));
            }
        }
        let param = |name: &str| {
            params
                .iter()
                .find(|(known, value)| known == name && !value.is_empty())
                .map(|(_, value)| value.as_str())
        };
        let secret = param("secret")
            .and_then(base32)
            .ok_or(OneTimeCodeProblem::Secret)?;
        let algorithm = match param("algorithm") {
            None => OneTimeCodeAlgorithm::Sha1,
            Some(named) => OneTimeCodeAlgorithm::ALL
                .into_iter()
                .find(|a| a.link_name().eq_ignore_ascii_case(named))
                .ok_or(OneTimeCodeProblem::Algorithm)?,
        };
        let digits = match param("digits") {
            None => Some(Self::DEFAULT_DIGITS),
            Some(given) => number(given),
        };
        let digits = digits
            .filter(|d| *d == 6 || *d == 8)
            .ok_or(OneTimeCodeProblem::Digits)?;
        let period = match param("period") {
            None => Some(Self::DEFAULT_PERIOD),
            Some(given) => number(given),
        };
        let period = period
            .filter(|p| (1..=Self::MAX_PERIOD).contains(p))
            .ok_or(OneTimeCodeProblem::Period)?;
        let (prefix, account) = match label.split_once(':') {
            Some((prefix, account)) => (prefix.trim(), account.trim()),
            None => ("", label.trim()),
        };
        let issuer = param("issuer")
            .map(str::to_string)
            .or_else(|| (!prefix.is_empty()).then(|| prefix.to_string()));
        Ok(OneTimeCode {
            secret,
            issuer,
            account: account.to_string(),
            algorithm,
            digits,
            period,
        })
    }

    /// The link a Login keeps (`login:otp`) for `typed`: a link as it is
    /// given, without spaces at its ends, refused when it holds a line
    /// break; a secret alone in base32, as
    /// the desktop takes it typed, as a link of its own, the secret in
    /// capitals without spaces and `=`, under the label `label`, the
    /// Login's name, `%`-encoded but for letters, digits and `-._~`,
    /// computed with SHA1, 6 digits and 30 seconds. Refused when `typed`
    /// is no one-time code ([`Self::parse`]).
    pub fn link_of(typed: &str, label: &str) -> Result<String, OneTimeCodeProblem> {
        Self::parse(typed)?;
        let trimmed = typed.trim();
        if starts_ascii(trimmed, Self::SCHEME) {
            // A Login keeps one line.
            if trimmed.contains(['\n', '\r']) {
                return Err(OneTimeCodeProblem::NotALink);
            }
            return Ok(trimmed.to_string());
        }
        let secret: String = trimmed
            .chars()
            .filter(|c| !c.is_whitespace() && *c != '=')
            .map(|c| c.to_ascii_uppercase())
            .collect();
        Ok(format!(
            "{}totp/{}?secret={secret}",
            Self::SCHEME,
            percent_encoded(label)
        ))
    }

    /// The code at `at`, [`Self::digits`] digits with zeros in front: by
    /// RFC 6238, the HMAC of the count of periods since 1970 (RFC 2104)
    /// truncated as RFC 4226 says. A time before 1970 counts as 1970.
    pub fn code(&self, at: DateTime<Utc>) -> String {
        let counter = seconds(at)
            .checked_div(u64::from(self.period.max(1)))
            .unwrap_or_default();
        let message = counter.to_be_bytes();
        let hash = match self.algorithm {
            OneTimeCodeAlgorithm::Sha1 => mac::<Hmac<Sha1>>(&self.secret, &message),
            OneTimeCodeAlgorithm::Sha256 => mac::<Hmac<Sha256>>(&self.secret, &message),
            OneTimeCodeAlgorithm::Sha512 => mac::<Hmac<Sha512>>(&self.secret, &message),
        };
        // Every hash is longer than its last byte's low half and four
        // more, so these are always there.
        let offset = usize::from(hash.last().copied().unwrap_or_default() & 0x0F);
        let Some(Ok(part)) = hash.get(offset..offset + 4).map(<[u8; 4]>::try_from) else {
            return String::new();
        };
        let binary = u32::from_be_bytes(part) & 0x7FFF_FFFF;
        let digits = self.digits.min(8);
        let modulus = 10u32.pow(digits);
        format!(
            "{:0width$}",
            binary.checked_rem(modulus).unwrap_or_default(),
            width = digits as usize
        )
    }

    /// The seconds the code at `at` still holds, 1 to [`Self::period`].
    pub fn seconds_left(&self, at: DateTime<Utc>) -> u32 {
        let period = self.period.max(1);
        let into = seconds(at)
            .checked_rem(u64::from(period))
            .unwrap_or_default();
        period.saturating_sub(u32::try_from(into).unwrap_or_default())
    }
}

/// The whole seconds since 1970 at `at`, 0 before.
fn seconds(at: DateTime<Utc>) -> u64 {
    u64::try_from(at.timestamp()).unwrap_or_default()
}

/// The HMAC of `message` under `key`.
fn mac<M: Mac + KeyInit>(key: &[u8], message: &[u8]) -> Vec<u8> {
    // HMAC takes a key of any length, so this never fails.
    match <M as KeyInit>::new_from_slice(key) {
        Ok(mut mac) => {
            mac.update(message);
            mac.finalize().into_bytes().to_vec()
        }
        Err(_) => Vec::new(),
    }
}

/// The bytes of the base32 secret `text` (RFC 4648): letters in any case
/// and digits 2 to 7, spaces anywhere, `=` only at its end, bits short
/// of a byte at its end left out; `None` when it is none or holds no
/// byte.
fn base32(text: &str) -> Option<Vec<u8>> {
    let mut out = Vec::new();
    let mut buffer: u32 = 0;
    let mut bits: usize = 0;
    let mut padded = false;
    for c in text.chars() {
        if c.is_whitespace() {
            continue;
        }
        if c == '=' {
            padded = true;
            continue;
        }
        if padded {
            return None;
        }
        let value = match c {
            'A'..='Z' => u32::from(c).saturating_sub(u32::from('A')),
            'a'..='z' => u32::from(c).saturating_sub(u32::from('a')),
            '2'..='7' => u32::from(c)
                .saturating_sub(u32::from('2'))
                .saturating_add(26),
            _ => return None,
        };
        buffer = (buffer << 5 | value) & 0xFFFF;
        bits = bits.saturating_add(5);
        if bits >= 8 {
            bits = bits.saturating_sub(8);
            out.push(((buffer >> bits) & 0xFF) as u8);
        }
    }
    (!out.is_empty()).then_some(out)
}

/// `text` with its `%` escapes decoded as UTF-8, `+` a space with
/// `plus_is_space`, without a byte order mark at its start, as the Dart
/// core's `utf8.decode` leaves it out; `None` for an escape without two
/// hex digits or bytes that are no UTF-8.
fn percent_decoded(text: &str, plus_is_space: bool) -> Option<String> {
    let mut out = Vec::with_capacity(text.len());
    let mut bytes = text.bytes();
    while let Some(b) = bytes.next() {
        match b {
            b'+' if plus_is_space => out.push(b' '),
            b'%' => {
                let high = hex(bytes.next()?)?;
                let low = hex(bytes.next()?)?;
                out.push(high << 4 | low);
            }
            _ => out.push(b),
        }
    }
    let text = String::from_utf8(out).ok()?;
    Some(match text.strip_prefix('\u{FEFF}') {
        Some(rest) => rest.to_string(),
        None => text,
    })
}

/// The value of the hex digit `c` in either case; `None` for none.
fn hex(c: u8) -> Option<u8> {
    match c {
        b'0'..=b'9' => Some(c.saturating_sub(b'0')),
        b'A'..=b'F' => Some(c.saturating_sub(b'A').saturating_add(10)),
        b'a'..=b'f' => Some(c.saturating_sub(b'a').saturating_add(10)),
        _ => None,
    }
}

/// `text` in UTF-8 with every byte but ASCII letters, digits and `-._~`
/// as `%` and two capital hex digits.
fn percent_encoded(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    for b in text.bytes() {
        if b.is_ascii_alphanumeric() || matches!(b, b'-' | b'.' | b'_' | b'~') {
            out.push(char::from(b));
        } else {
            out.push_str(&format!("%{b:02X}"));
        }
    }
    out
}

/// The number `text` is, 1 to 9 ASCII digits and nothing else; `None`
/// otherwise.
fn number(text: &str) -> Option<u32> {
    if text.is_empty() || text.len() > 9 || !text.bytes().all(|b| b.is_ascii_digit()) {
        return None;
    }
    Some(text.bytes().fold(0, |n, b| {
        n.saturating_mul(10)
            .saturating_add(u32::from(b.saturating_sub(b'0')))
    }))
}

/// Whether `text` starts with `prefix`, the case of ASCII letters aside.
fn starts_ascii(text: &str, prefix: &str) -> bool {
    text.get(..prefix.len())
        .is_some_and(|head| head.eq_ignore_ascii_case(prefix))
}

#[cfg(test)]
mod tests;
