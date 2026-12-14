//! The Kind filter of a search (obf-1299), as the Dart core's
//! `kind_filter.dart` reads it: `kind:login` finds the Logins alone,
//! `kind:login bank` the Logins holding "bank". A filter is the filter
//! word of a language, a colon and the name of a Kind in one word, lower
//! case, in that language: `kind:shoppinglist` in English,
//! `art:einkaufsliste` in German. Every language's words are understood
//! whatever the app's language, English always, and are matched folded
//! as the search matches ([`crate::findings::fold`]): `Art:Zugang` is
//! `art:zugang`.
//!
//! The words live here rather than in the apps' strings because both
//! cores must read a query alike (the generator's `kind_filters.json`),
//! as [`crate::search::Search`] reads it on the phone, the desktop and in
//! Ask alike.
//!
//! A filter is one word of the query, between blanks or at its ends; the
//! first one counts, and every other word, a filter again or one of an
//! unknown Kind such as `kind:frog`, is searched as text.

use crate::findings::fold;
use crate::note_kinds::NoteKind;

/// The words of one language: its prefix and the word of each Kind.
pub struct Language {
    pub code: &'static str,
    pub prefix: &'static str,
    pub words: [(NoteKind, &'static str); 8],
}

/// The filter words, by language; English first, understood in every
/// language.
pub const LANGUAGES: [Language; 2] = [
    Language {
        code: "en",
        prefix: "kind",
        words: [
            (NoteKind::Plain, "plainnote"),
            (NoteKind::Checklist, "checklist"),
            (NoteKind::ShoppingList, "shoppinglist"),
            (NoteKind::Tally, "tally"),
            (NoteKind::Session, "session"),
            (NoteKind::Person, "person"),
            (NoteKind::Account, "account"),
            (NoteKind::Login, "login"),
        ],
    },
    Language {
        code: "de",
        prefix: "art",
        words: [
            (NoteKind::Plain, "einfachenotiz"),
            (NoteKind::Checklist, "checkliste"),
            (NoteKind::ShoppingList, "einkaufsliste"),
            (NoteKind::Tally, "strichliste"),
            (NoteKind::Session, "einheit"),
            (NoteKind::Person, "person"),
            (NoteKind::Account, "konto"),
            (NoteKind::Login, "zugang"),
        ],
    },
];

/// A query read: its Kind filter and the rest.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct KindFilter {
    /// The Kind it keeps, or `None` when the query has no filter.
    pub kind: Option<NoteKind>,
    /// The query without the filter: what the text is searched for and
    /// what a find marks. The query as typed when it has no filter.
    pub words: String,
}

/// The filter of `kind` as the app in `language` types it, such as
/// `art:zugang`; in English for a language without words of its own.
pub fn typed(kind: NoteKind, language: &str) -> String {
    let Some(words) = LANGUAGES
        .iter()
        .find(|l| l.code == language)
        .or(LANGUAGES.first())
    else {
        return String::new();
    };
    let word = words
        .words
        .iter()
        .find(|(k, _)| *k == kind)
        .map(|(_, w)| *w)
        .unwrap_or_default();
    format!("{}:{word}", words.prefix)
}

/// The Kind `word` names, folded, after any language's prefix.
fn kind_of(word: &str) -> Option<NoteKind> {
    let (prefix, name) = word.split_once(':')?;
    if !LANGUAGES.iter().any(|l| l.prefix == prefix) {
        return None;
    }
    LANGUAGES
        .iter()
        .flat_map(|l| l.words.iter())
        .find(|(_, w)| *w == name)
        .map(|(kind, _)| *kind)
}

/// `query` read: its first filter word and the rest. The words before
/// and after the filter are joined by one space where both are there;
/// the rest's inner spaces stay as typed.
pub fn parse(query: &str) -> KindFilter {
    let mut start: Option<usize> = None;
    // A blank after the end closes the last word.
    for (at, c) in query.char_indices().chain([(query.len(), ' ')]) {
        if !c.is_whitespace() {
            start.get_or_insert(at);
            continue;
        }
        let Some(from) = start.take() else {
            continue;
        };
        let Some(kind) = kind_of(&fold(query.get(from..at).unwrap_or_default())) else {
            continue;
        };
        let before = query.get(..from).unwrap_or_default().trim();
        let after = query.get(at..).unwrap_or_default().trim();
        let words = if before.is_empty() || after.is_empty() {
            format!("{before}{after}")
        } else {
            format!("{before} {after}")
        };
        return KindFilter {
            kind: Some(kind),
            words,
        };
    }
    KindFilter {
        kind: None,
        words: query.to_string(),
    }
}

#[cfg(test)]
mod tests;
