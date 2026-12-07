//! The lead-in Whisper reads before it transcribes a voice recording
//! (whisper.cpp's initial prompt), one per language it can hear, as the
//! Dart core's `TranscriptPrompts` writes them: words it should expect,
//! so "Unsorted" or "Meeting" in German speech are not written in German
//! spelling. Whisper picks English or German by the recording and takes
//! the matching one; an empty one leads in nothing.
//!
//! Whisper keeps only the last 224 tokens of a prompt and drops the
//! start, so a prompt stays under [`MAX_LENGTH`] characters and lists at
//! most [`MAX_NAMES`] names.
//!
//! On silent or very short recordings Whisper may write out its prompt
//! instead of what it heard; [`TranscriptPrompts::guard`] takes that out
//! of a Transcript.

use std::collections::HashSet;

use crate::error::Result;
use crate::places::{Area, Places, Topic};

/// German with the English words German speech is full of, as a
/// sentence, since Whisper follows the style of what it reads.
pub const GERMAN_LEAD_IN: &str = "Notiz auf Deutsch mit englischen Wörtern: Nach dem Meeting das \
     Update ans Team, Feedback vor der Deadline, Call und Termin am \
     Montag, Shopping, Download, Ticket, Event, Homeoffice.";

/// The most characters (Unicode code points) a prompt has: well under
/// Whisper's 224 tokens even for German, at about three characters a
/// token.
pub const MAX_LENGTH: usize = 400;

/// The most Area and Topic names a prompt lists.
pub const MAX_NAMES: usize = 40;

/// What Whisper is led in with, by the language it hears.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct TranscriptPrompts {
    /// For a recording in English: the Area and Topic names.
    pub english: String,
    /// For a recording in German: [`GERMAN_LEAD_IN`], the app's words and
    /// the Area and Topic names.
    pub german: String,
    /// The Area and Topic names both prompts list, as they stand there.
    pub names: Vec<String>,
    /// The app's words the German prompt lists, as they stand there.
    pub terms: Vec<String>,
}

impl TranscriptPrompts {
    /// The prompts for `names` (Area and Topic names, the most wanted
    /// first) and `terms` (the app's own words, such as Unsorted, as the
    /// user reads them). Names are trimmed, empty ones and repeats (in
    /// any case) left out; a name that no longer fits is left out and the
    /// next one tried.
    pub fn of<N, T>(names: N, terms: T) -> TranscriptPrompts
    where
        N: IntoIterator,
        N::Item: AsRef<str>,
        T: IntoIterator,
        T::Item: AsRef<str>,
    {
        let terms: Vec<String> = terms
            .into_iter()
            .map(|term| dart_trim(term.as_ref()).to_string())
            .filter(|term| !term.is_empty())
            .collect();
        let mut german = GERMAN_LEAD_IN.to_string();
        if !terms.is_empty() {
            german = format!("{german} {}.", terms.join(", "));
        }
        // The German prompt is the longer one: what fits there fits in both.
        let budget = (MAX_LENGTH as i64)
            .saturating_sub(length(&german) as i64)
            .saturating_sub(2);
        let listed = fit(names, budget);
        if listed.is_empty() {
            return TranscriptPrompts {
                english: String::new(),
                german,
                names: Vec::new(),
                terms,
            };
        }
        let list = format!("{}.", listed.join(", "));
        TranscriptPrompts {
            german: format!("{german} {list}"),
            english: list,
            names: listed,
            terms,
        }
    }

    /// The prompts for the Areas and Topics in `places`: the Areas first,
    /// by stored name, then their Topics, each as `area_name` and
    /// `topic_name` show it.
    pub fn for_places<T>(
        places: &Places,
        terms: T,
        area_name: &dyn Fn(&Area) -> String,
        topic_name: &dyn Fn(&Topic) -> String,
    ) -> Result<TranscriptPrompts>
    where
        T: IntoIterator,
        T::Item: AsRef<str>,
    {
        let areas = places.areas()?;
        let mut names: Vec<String> = areas.iter().map(area_name).collect();
        for area in &areas {
            names.extend(places.topics(&area.id)?.iter().map(topic_name));
        }
        Ok(TranscriptPrompts::of(names, terms))
    }

    /// `transcript` without what Whisper wrote out of these prompts
    /// rather than heard: every repeat of [`GERMAN_LEAD_IN`], whole or
    /// from its start at least through "Wörtern:", and every run of three
    /// or more of the listed names and terms one after another. A
    /// Transcript that is nothing but the listed names, two or more, in
    /// their order, goes whole. Words are compared in any case and
    /// without the punctuation around them, a name of several words as a
    /// whole. A lone name, or two amid speech, stays: real speech names
    /// places too.
    ///
    /// With nothing taken out, `transcript` comes back as it is;
    /// otherwise what is left of it, its words joined by single spaces,
    /// or empty when no word is left.
    pub fn guard(&self, transcript: &str) -> String {
        // Each word with the punctuation alone after it; what comes
        // before the first word goes with that.
        let mut words: Vec<String> = Vec::new();
        let mut groups: Vec<Vec<&str>> = Vec::new();
        let mut before: Vec<&str> = Vec::new();
        for token in tokens(transcript) {
            let word = word(token);
            if !word.is_empty() {
                words.push(word);
                before.push(token);
                groups.push(std::mem::take(&mut before));
            } else if let Some(group) = groups.last_mut() {
                group.push(token);
            } else {
                before.push(token);
            }
        }
        let mut dropped = vec![false; words.len()];
        let lead_in = words_of(GERMAN_LEAD_IN);
        let opening = words_of(
            GERMAN_LEAD_IN
                .split_once(':')
                .map_or(GERMAN_LEAD_IN, |(opening, _)| opening),
        );
        let mut i = 0;
        while i < words.len() {
            let mut n = 0;
            while lead_in
                .get(n)
                .is_some_and(|word| words.get(i.saturating_add(n)) == Some(word))
            {
                n = n.saturating_add(1);
            }
            if n >= opening.len() {
                dropped.iter_mut().skip(i).take(n).for_each(|d| *d = true);
                i = i.saturating_add(n);
            } else {
                i = i.saturating_add(1);
            }
        }
        let (left, rest): (Vec<usize>, Vec<&str>) = words
            .iter()
            .zip(&dropped)
            .enumerate()
            .filter(|(_, (_, d))| !**d)
            .map(|(i, (word, _))| (i, word.as_str()))
            .unzip();
        let listed: Vec<String> = self.names.iter().flat_map(|n| words_of(n)).collect();
        if self.names.len() >= 2 && rest == listed {
            // All that is left goes, so every word does.
            dropped.fill(true);
        } else {
            let vocabulary: Vec<Vec<String>> = self
                .names
                .iter()
                .chain(&self.terms)
                .map(|item| words_of(item))
                .filter(|item| !item.is_empty())
                .collect();
            // The length in words of the longest name or term at rest[at].
            let matching = |at: usize| {
                let mut longest = 0;
                for item in &vocabulary {
                    if item.len() <= longest || at.saturating_add(item.len()) > rest.len() {
                        continue;
                    }
                    if rest
                        .get(at..at.saturating_add(item.len()))
                        .is_some_and(|run| run == item.as_slice())
                    {
                        longest = item.len();
                    }
                }
                longest
            };
            let mut i = 0;
            while i < rest.len() {
                let mut end = i;
                let mut count: usize = 0;
                loop {
                    let n = matching(end);
                    if n == 0 {
                        break;
                    }
                    end = end.saturating_add(n);
                    count = count.saturating_add(1);
                }
                if count >= 3 {
                    // Each of `left` is a word's place, so in `dropped`.
                    for &k in left.iter().skip(i).take(end.saturating_sub(i)) {
                        if let Some(d) = dropped.get_mut(k) {
                            *d = true;
                        }
                    }
                }
                i = if end > i { end } else { i.saturating_add(1) };
            }
        }
        if !dropped.contains(&true) {
            return transcript.to_string();
        }
        groups
            .iter()
            .zip(&dropped)
            .filter(|(_, dropped)| !**dropped)
            .flat_map(|(group, _)| group.iter().copied())
            .collect::<Vec<_>>()
            .join(" ")
    }
}

/// What a word may start or end with that is no part of it.
const PUNCTUATION: &[char] = &[
    '.', ',', ':', ';', '!', '?', '…', '"', '\'', '„', '“', '”', '‚', '‘', '’', '«', '»', '(', ')',
    '[', ']', '–', '—', '-',
];

/// The parts of `text` between whitespace, as Dart's `trim` knows it.
fn tokens(text: &str) -> impl Iterator<Item = &str> {
    text.split(is_space).filter(|token| !token.is_empty())
}

/// Unicode's White_Space and the byte order mark.
pub(crate) fn is_space(c: char) -> bool {
    c.is_whitespace() || c == '\u{feff}'
}

/// `token` in lower case without the punctuation around it; empty when
/// it is punctuation alone.
fn word(token: &str) -> String {
    lower(token.trim_matches(PUNCTUATION))
}

/// The words of `text`, as [`TranscriptPrompts::guard`] compares them.
fn words_of(text: &str) -> Vec<String> {
    tokens(text).map(word).filter(|w| !w.is_empty()).collect()
}

/// The names of `names` that fit into `budget` characters, joined by
/// ", ", at most [`MAX_NAMES`] of them.
fn fit<N>(names: N, budget: i64) -> Vec<String>
where
    N: IntoIterator,
    N::Item: AsRef<str>,
{
    let mut seen = HashSet::new();
    let mut fitting: Vec<String> = Vec::new();
    let mut used = 0i64;
    for raw in names {
        if fitting.len() == MAX_NAMES {
            break;
        }
        let name = dart_trim(raw.as_ref());
        if name.is_empty() || !seen.insert(lower(name)) {
            continue;
        }
        let cost = (length(name) as i64).saturating_add(if fitting.is_empty() { 0 } else { 2 });
        if used.saturating_add(cost) > budget {
            continue;
        }
        fitting.push(name.to_string());
        used = used.saturating_add(cost);
    }
    fitting
}

/// `text` without the whitespace Dart's `trim` takes off: Unicode's
/// White_Space and the byte order mark.
pub(crate) fn dart_trim(text: &str) -> &str {
    text.trim_matches(is_space)
}

/// `text` in lower case character by character, one character for one,
/// as Dart's `toLowerCase` does it: with no regard for a word's end, and
/// a dotted capital I becomes a plain i.
pub(crate) fn lower(text: &str) -> String {
    text.chars()
        .flat_map(|c| match c {
            '\u{130}' => 'i'.to_lowercase(),
            c => c.to_lowercase(),
        })
        .collect()
}

/// The length of `text` in Unicode code points, as Dart's `runes`.
fn length(text: &str) -> usize {
    text.chars().count()
}

#[cfg(test)]
mod tests;
