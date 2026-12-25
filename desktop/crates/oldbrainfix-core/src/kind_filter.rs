//! The filters of a search (obf-1299, obf-1360), as the Dart core's
//! `kind_filter.dart` reads them: `+kind:login` finds the Logins alone,
//! `+kind:login bank` the Logins holding "bank", `-area:Car,Work
//! -topic:People` the Notes neither in an Area Car or Work nor in a Topic
//! People.
//!
//! A filter is one word of the query, between blanks or at its ends: `+`
//! to keep or `-` to leave out, the filter word of a language, a colon
//! and its values, separated by commas, any of which counts. A value with
//! a blank or a comma is quoted, `+area:"Old car",Work`; a quote is `"`,
//! and on a phone's keyboard also “ or „ before and ” or “ after. The
//! filter words are `kind:`, `area:`, `topic:` and `tag:`, in German
//! `art:`, `bereich:`, `thema:` and `wort:`; a Kind is named in one word,
//! lower case, in that language: `+kind:shoppinglist`,
//! `+art:einkaufsliste`. Every language's words are understood whatever
//! the app's language, English always, and are matched folded as the
//! search matches ([`crate::findings::fold`]): `+Art:Zugang` is
//! `+art:zugang`. An Area and a Topic are named by their names, a Topic
//! in any Area, a tag with or without its `#`; a tag keeps the Notes with
//! it or a tag below it, `+tag:life` those with `#life/health` too.
//!
//! The words live here rather than in the apps' strings because both
//! cores must read a query alike (the generator's `kind_filters.json`),
//! as [`crate::search::Search`] reads it on the phone, the desktop and in
//! Ask alike.
//!
//! Every other word is searched as text: one without `+` or `-`, such as
//! `kind:login`, an unknown filter word, a value that names nothing, an
//! empty value or an unclosed quote, and a filter that came before with
//! the same sign, whichever language: the first counts.

use std::collections::{HashMap, HashSet};

use crate::Result;
use crate::findings::fold;
use crate::note_kinds::NoteKind;
use crate::notes::{Note, Notes};
use crate::places::Places;
use crate::store::Store;
use crate::tag_tree::{TagNode, TagTree, tags_in};

/// What a search filter looks at: the Note's Kind, its Area, its Topic
/// or its tags.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum Field {
    Kind,
    Area,
    Topic,
    Tag,
}

/// The words of one language: the word of each [`Field`] and of each
/// Kind.
pub struct Language {
    pub code: &'static str,
    pub fields: [(Field, &'static str); 4],
    pub kinds: [(NoteKind, &'static str); 8],
}

/// The filter words, by language; English first, understood in every
/// language.
pub const LANGUAGES: [Language; 2] = [
    Language {
        code: "en",
        fields: [
            (Field::Kind, "kind"),
            (Field::Area, "area"),
            (Field::Topic, "topic"),
            (Field::Tag, "tag"),
        ],
        kinds: [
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
        fields: [
            (Field::Kind, "art"),
            (Field::Area, "bereich"),
            (Field::Topic, "thema"),
            (Field::Tag, "wort"),
        ],
        kinds: [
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

/// One filter of a search: `+area:Car,Work` keeps the Notes in an Area
/// named Car or Work, `-area:Car,Work` those in neither.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SearchFilter {
    pub field: Field,
    /// Whether it keeps the Notes it names (`+`) or leaves them out
    /// (`-`).
    pub include: bool,
    /// Its values as typed, without their quotes, in their order.
    pub values: Vec<String>,
    /// The Kinds a Kind filter names, in the order of `values`; none for
    /// any other filter.
    pub kinds: Vec<NoteKind>,
}

/// A query read: its filters and the rest.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SearchFilters {
    /// The filters of the query, in its order; each field once per sign.
    pub filters: Vec<SearchFilter>,
    /// The query without the filters: what the text is searched for and
    /// what a find marks. The query as typed when it has no filter.
    pub words: String,
}

/// The names a search's filters may name, folded: the Areas and Topics
/// by id, each by its stored name and the name the app shows for it
/// where that differs (a Starter Set place in the app's language), and
/// every tag of the Notes and each level above it, without its `#`, such
/// as `life` and `life/health` of `#Life/Health`.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct FilterNames {
    pub areas: HashMap<String, HashSet<String>>,
    pub topics: HashMap<String, HashSet<String>>,
    /// The Area of each Topic, by the Topic's id.
    pub area_of_topic: HashMap<String, String>,
    pub tags: HashSet<String>,
}

impl FilterNames {
    /// The names of `store` as its reader sees them: as the AI does
    /// inside [`Store::for_ai`], so a hidden Area is named by nothing.
    /// `shown` holds the names the app shows by id where they are not the
    /// stored ones.
    pub fn of(store: &Store, shown: &HashMap<String, String>) -> Result<FilterNames> {
        let named = |id: &str, name: &str| {
            let mut out = HashSet::from([fold(name.trim())]);
            if let Some(other) = shown.get(id) {
                out.insert(fold(other.trim()));
            }
            out
        };
        let places = Places::new(store);
        let mut names = FilterNames::default();
        for area in places.areas()? {
            for topic in places.topics(&area.id)? {
                names
                    .topics
                    .insert(topic.id.clone(), named(&topic.id, &topic.name));
                names.area_of_topic.insert(topic.id, area.id.clone());
            }
            names
                .areas
                .insert(area.id.clone(), named(&area.id, &area.name));
        }
        fn walk(level: &[TagNode], tags: &mut HashSet<String>) {
            for node in level {
                tags.insert(fold(node.tag.get(1..).unwrap_or_default()));
                walk(&node.children, tags);
            }
        }
        walk(&TagTree::new(store).tree(&HashSet::new())?, &mut names.tags);
        Ok(names)
    }

    /// Whether `folded`, a value folded, names something of `field`.
    pub fn names(&self, field: Field, folded: &str) -> bool {
        match field {
            Field::Kind => kind_of(folded).is_some(),
            Field::Area => self.areas.values().any(|n| n.contains(folded)),
            Field::Topic => self.topics.values().any(|n| n.contains(folded)),
            Field::Tag => self.tags.contains(folded),
        }
    }

    /// The Area `place`, a Note's place, lies in: itself or its Topic's.
    pub fn area_of<'a>(&'a self, place: Option<&'a str>) -> Option<&'a str> {
        let place = place?;
        match self.area_of_topic.get(place) {
            Some(area) => Some(area.as_str()),
            None => self.areas.contains_key(place).then_some(place),
        }
    }
}

/// The filter keeping `kind` as the app in `language` types it, such as
/// `+art:zugang`; in English for a language without words of its own.
pub fn typed(kind: NoteKind, language: &str) -> String {
    let Some(words) = LANGUAGES
        .iter()
        .find(|l| l.code == language)
        .or(LANGUAGES.first())
    else {
        return String::new();
    };
    let field = words
        .fields
        .iter()
        .find(|(f, _)| *f == Field::Kind)
        .map(|(_, w)| *w)
        .unwrap_or_default();
    let word = words
        .kinds
        .iter()
        .find(|(k, _)| *k == kind)
        .map(|(_, w)| *w)
        .unwrap_or_default();
    format!("+{field}:{word}")
}

/// Whether `query` may hold a filter: a word starting with `+` or `-`
/// with a colon in it. A search reads the names only then.
pub fn may_filter(query: &str) -> bool {
    query
        .split(char::is_whitespace)
        .any(|word| (word.starts_with('+') || word.starts_with('-')) && word.contains(':'))
}

/// The field the filter word `folded` names in any language.
fn field_of(folded: &str) -> Option<Field> {
    LANGUAGES
        .iter()
        .flat_map(|l| l.fields.iter())
        .find(|(_, w)| *w == folded)
        .map(|(field, _)| *field)
}

/// The Kind `folded` names in any language.
fn kind_of(folded: &str) -> Option<NoteKind> {
    LANGUAGES
        .iter()
        .flat_map(|l| l.kinds.iter())
        .find(|(_, w)| *w == folded)
        .map(|(kind, _)| *kind)
}

/// `value` of `field` folded as it is matched: a tag without its `#`.
pub fn folded(field: Field, value: &str) -> String {
    let bare = match field {
        Field::Tag => value.strip_prefix('#').unwrap_or(value),
        _ => value,
    };
    fold(bare.trim())
}

/// The quotes a quoted value opens with: `"`, “ and „.
fn opening(c: char) -> bool {
    matches!(c, '"' | '\u{201C}' | '\u{201E}')
}

/// The quotes it closes with: `"`, ” and “.
fn closing(c: char) -> bool {
    matches!(c, '"' | '\u{201D}' | '\u{201C}')
}

/// `query` read with the `names` its values may name: its filters and
/// the rest. The words between the filters are joined by one space where
/// there are some on both sides; inside them the spaces stay as typed.
pub fn parse(query: &str, names: &FilterNames) -> SearchFilters {
    let chars: Vec<(usize, char)> = query.char_indices().collect();
    let char_at = |k: usize| chars.get(k).map(|(_, c)| *c);
    let at = |k: usize| chars.get(k).map_or(query.len(), |(at, _)| *at);
    let mut filters: Vec<SearchFilter> = Vec::new();
    let mut pieces: Vec<&str> = Vec::new();
    let mut from = 0;
    let mut k = 0;
    while k < chars.len() {
        while char_at(k).is_some_and(char::is_whitespace) {
            k = k.saturating_add(1);
        }
        if k >= chars.len() {
            break;
        }
        let start = k;
        let Some((filter, end)) = filter_at(&chars, query, start) else {
            while char_at(k).is_some_and(|c| !c.is_whitespace()) {
                k = k.saturating_add(1);
            }
            continue;
        };
        k = end;
        let known = filter
            .values
            .iter()
            .all(|v| names.names(filter.field, &folded(filter.field, v)));
        let again = filters
            .iter()
            .any(|f| f.field == filter.field && f.include == filter.include);
        if !known || again {
            continue;
        }
        filters.push(filter);
        pieces.push(query.get(at(from)..at(start)).unwrap_or_default().trim());
        from = end;
    }
    if filters.is_empty() {
        return SearchFilters {
            filters,
            words: query.to_string(),
        };
    }
    pieces.push(query.get(at(from)..).unwrap_or_default().trim());
    let words = pieces
        .into_iter()
        .filter(|p| !p.is_empty())
        .collect::<Vec<_>>()
        .join(" ");
    SearchFilters { filters, words }
}

/// The filter written at the `start`th character of `query`, a word's
/// start, and the character it ends before; `None` when the word there
/// is no filter.
fn filter_at(chars: &[(usize, char)], query: &str, start: usize) -> Option<(SearchFilter, usize)> {
    let char_at = |k: usize| chars.get(k).map(|(_, c)| *c);
    let at = |k: usize| chars.get(k).map_or(query.len(), |(at, _)| *at);
    let include = match char_at(start)? {
        '+' => true,
        '-' => false,
        _ => return None,
    };
    let mut k = start.saturating_add(1);
    while char_at(k).is_some_and(|c| c != ':' && !c.is_whitespace()) {
        k = k.saturating_add(1);
    }
    if char_at(k) != Some(':') {
        return None;
    }
    let field = field_of(&fold(
        query
            .get(at(start.saturating_add(1))..at(k))
            .unwrap_or_default(),
    ))?;
    k = k.saturating_add(1);
    let mut values = Vec::new();
    loop {
        let c = char_at(k)?;
        if opening(c) {
            let mut close = k.saturating_add(1);
            while char_at(close).is_some_and(|c| !closing(c)) {
                close = close.saturating_add(1);
            }
            if char_at(close).is_none() || close == k.saturating_add(1) {
                return None;
            }
            values.push(
                query
                    .get(at(k.saturating_add(1))..at(close))
                    .unwrap_or_default()
                    .to_string(),
            );
            k = close.saturating_add(1);
        } else {
            let from = k;
            while char_at(k).is_some_and(|c| c != ',' && !c.is_whitespace()) {
                k = k.saturating_add(1);
            }
            if k == from {
                return None;
            }
            values.push(query.get(at(from)..at(k)).unwrap_or_default().to_string());
        }
        match char_at(k) {
            None => break,
            Some(c) if c.is_whitespace() => break,
            Some(',') => k = k.saturating_add(1),
            Some(_) => return None,
        }
    }
    let kinds = match field {
        Field::Kind => values.iter().filter_map(|v| kind_of(&fold(v))).collect(),
        _ => Vec::new(),
    };
    Some((
        SearchFilter {
            field,
            include,
            values,
            kinds,
        },
        k,
    ))
}

/// Those of `found` the `filters` keep, all of them without one, in
/// their order; `names` as the filters were read with.
pub fn keep(
    store: &Store,
    filters: &[SearchFilter],
    names: &FilterNames,
    found: Vec<Note>,
) -> Result<Vec<Note>> {
    if filters.is_empty() || found.is_empty() {
        return Ok(found);
    }
    let wanted: Vec<HashSet<String>> = filters
        .iter()
        .map(|f| f.values.iter().map(|v| folded(f.field, v)).collect())
        .collect();
    let tags = if filters.iter().any(|f| f.field == Field::Tag) {
        tags_of(&Notes::new(store), &found)?
    } else {
        HashMap::new()
    };
    let no_tags = HashSet::new();
    let mut kept = Vec::new();
    for note in found {
        let mut holds_all = true;
        for (filter, values) in filters.iter().zip(&wanted) {
            let any = |named: Option<&HashSet<String>>| {
                named.is_some_and(|n| n.iter().any(|name| values.contains(name)))
            };
            let holds = match filter.field {
                Field::Kind => filter.kinds.contains(&NoteKind::of_note(store, &note)?),
                Field::Area => any(names
                    .area_of(note.place.as_deref())
                    .and_then(|area| names.areas.get(area))),
                Field::Topic => any(note.place.as_ref().and_then(|p| names.topics.get(p))),
                Field::Tag => tags
                    .get(&note.id)
                    .unwrap_or(&no_tags)
                    .iter()
                    .any(|tag| values.contains(tag)),
            };
            if holds != filter.include {
                holds_all = false;
                break;
            }
        }
        if holds_all {
            kept.push(note);
        }
    }
    Ok(kept)
}

/// The tags of each Note of `found` in its text and its Sections', as
/// the texts draw them ([`TagTree`]), folded without their `#`, each with
/// every level above it.
fn tags_of(notes: &Notes, found: &[Note]) -> Result<HashMap<String, HashSet<String>>> {
    let ids: Vec<String> = found.iter().map(|n| n.id.clone()).collect();
    let sections = notes.sections_of(&ids)?;
    let mut out = HashMap::new();
    for note in found {
        let mut texts = vec![(note.text_format.clone(), note.shown_text())];
        for s in sections.get(&note.id).into_iter().flatten() {
            texts.push((s.text_format.clone(), s.shown_text()));
        }
        let mut tags = HashSet::new();
        for (format, text) in &texts {
            for tag in tags_in(format, text) {
                let written = text
                    .get(tag.start.saturating_add(1)..tag.end)
                    .unwrap_or_default();
                let path = fold(written);
                for (at, c) in path.char_indices() {
                    if c == '/' {
                        tags.insert(path.get(..at).unwrap_or_default().to_string());
                    }
                }
                tags.insert(path);
            }
        }
        out.insert(note.id.clone(), tags);
    }
    Ok(out)
}

/// What a row of the completion of a search filter takes (obf-1361): a
/// filter word, such as `+area:`, or a value of it.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CompletionStep {
    Filter,
    Value,
}

/// One row of the popup under a search field that completes a filter
/// (obf-1361).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FilterCandidate {
    pub step: CompletionStep,
    pub field: Field,
    /// Whether the filter keeps (`+`) or leaves out (`-`).
    pub include: bool,
    /// What the row shows: the filter word with its sign and colon, an
    /// Area's or Topic's name, a Kind's word or a tag with its `#`.
    pub shown: String,
    /// What replaces the filter typed so far, from
    /// [`FilterCompletion::start`] to the cursor, when the row is taken.
    pub insertion: String,
    /// The Kind a Kind's word names; `None` on any other row.
    pub kind: Option<NoteKind>,
    /// The Areas of the Topics of this name, joined by ", "; `None` on
    /// any other row.
    pub areas: Option<String>,
}

/// What a search's filters may be completed with (obf-1361): the names
/// of the Areas and the Topics as the app shows them, each Topic with its
/// Area's, and the tags without their `#`, each above those under it.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct FilterChoices {
    pub areas: Vec<String>,
    pub topics: Vec<(String, String)>,
    pub tags: Vec<String>,
}

impl FilterChoices {
    /// The choices of `store` its reader may see: those of the Areas of
    /// `closed`, the locked Areas closed now, left out, their Topics and
    /// the tags only their Notes hold too. `shown` holds the names the
    /// app shows by id where they are not the stored ones. Areas and
    /// Topics by their names as shown, folded.
    pub fn of(
        store: &Store,
        shown: &HashMap<String, String>,
        closed: &HashSet<String>,
    ) -> Result<FilterChoices> {
        let places = Places::new(store);
        let named =
            |id: &str, name: &str| shown.get(id).cloned().unwrap_or_else(|| name.to_string());
        let by_name = |a: &str, b: &str| fold(a).cmp(&fold(b));
        let mut areas: Vec<(String, String)> = places
            .areas()?
            .into_iter()
            .filter(|a| !closed.contains(&a.id))
            .map(|a| {
                let name = named(&a.id, &a.name);
                (a.id, name)
            })
            .collect();
        areas.sort_by(|a, b| by_name(&a.1, &b.1));
        let mut topics = Vec::new();
        for (id, area) in &areas {
            for topic in places.topics(id)? {
                topics.push((named(&topic.id, &topic.name), area.clone()));
            }
        }
        topics.sort_by(|a, b| by_name(&a.0, &b.0).then_with(|| by_name(&a.1, &b.1)));
        fn walk(level: &[TagNode], tags: &mut Vec<String>) {
            for node in level {
                tags.push(node.tag.get(1..).unwrap_or_default().to_string());
                walk(&node.children, tags);
            }
        }
        let mut tags = Vec::new();
        walk(&TagTree::new(store).tree(closed)?, &mut tags);
        Ok(FilterChoices {
            areas: areas.into_iter().map(|(_, name)| name).collect(),
            topics,
            tags,
        })
    }
}

/// The completion of the search filter being typed (obf-1361), as the
/// Dart core's `FilterCompletion` offers it: typing `+` or `-` offers the
/// filter words `kind:`, `area:`, `topic:` and `tag:` with that sign in
/// the app's language, those starting with what follows the sign; after
/// the colon, and after each comma, the values starting with what is
/// typed of the next one: the Kinds' words, the Areas', the Topics' and
/// the tags' names, matched folded, those already in the filter and the
/// one typed in full left out. A language's words that start with nothing
/// typed give way to the English ones. A name with a blank, a comma or a
/// quote is put in quotes.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FilterCompletion {
    /// Where the filter being typed starts, as a byte offset.
    pub start: usize,
    /// Where the cursor is, at the end of what is typed of the filter.
    pub cursor: usize,
    /// The rows, in their order; never empty.
    pub candidates: Vec<FilterCandidate>,
}

impl FilterCompletion {
    /// `text` with `candidate` taken, and where the cursor goes: after
    /// it, as a byte offset.
    pub fn take(&self, text: &str, candidate: &FilterCandidate) -> (String, usize) {
        let mut out = text.get(..self.start).unwrap_or_default().to_string();
        out.push_str(&candidate.insertion);
        let cursor = out.len();
        out.push_str(text.get(self.cursor..).unwrap_or_default());
        (out, cursor)
    }
}

/// Where the filter typed up to `cursor`, a byte offset, in `text`
/// starts: a word starting with `+` or `-` that ends at the cursor, its
/// quoted values' blanks inside it. `None` when the cursor ends no such
/// word.
pub fn completion_start(text: &str, cursor: usize) -> Option<usize> {
    let before = text.get(..cursor)?;
    if text
        .get(cursor..)
        .and_then(|rest| rest.chars().next())
        .is_some_and(|c| !c.is_whitespace())
    {
        return None;
    }
    let chars: Vec<(usize, char)> = before.char_indices().collect();
    let mut start = None;
    let mut k = 0;
    while let Some(&(at, first)) = chars.get(k) {
        k = k.saturating_add(1);
        if first.is_whitespace() {
            start = None;
            continue;
        }
        start = Some(at);
        if first == '+' || first == '-' {
            let mut quoted = false;
            let mut previous = first;
            while let Some(&(_, c)) = chars.get(k) {
                if quoted {
                    if closing(c) {
                        quoted = false;
                    }
                } else if c.is_whitespace() {
                    break;
                } else if (previous == ':' || previous == ',') && opening(c) {
                    quoted = true;
                }
                previous = c;
                k = k.saturating_add(1);
            }
        } else {
            while chars.get(k).is_some_and(|(_, c)| !c.is_whitespace()) {
                k = k.saturating_add(1);
            }
        }
    }
    let start = start?;
    text.get(start..)
        .is_some_and(|rest| rest.starts_with('+') || rest.starts_with('-'))
        .then_some(start)
}

/// The completion of the filter typed up to `cursor`, a byte offset, in
/// `text`, in the app's `language`, with the values of `choices`; `None`
/// when the cursor ends no filter or nothing fits.
pub fn complete(
    text: &str,
    cursor: usize,
    language: &str,
    choices: &FilterChoices,
) -> Option<FilterCompletion> {
    let start = completion_start(text, cursor)?;
    let word = text.get(start..cursor)?;
    let sign = word.get(..1)?;
    let include = sign == "+";
    let body = word.get(1..)?;
    let own = LANGUAGES
        .iter()
        .find(|l| l.code == language)
        .or(LANGUAGES.first())?;
    let english = LANGUAGES.first()?;
    let found: Vec<FilterCandidate> = match body.find(':') {
        None => {
            let typed = fold(body);
            let offered = |words: &Language| -> Vec<FilterCandidate> {
                words
                    .fields
                    .iter()
                    .filter(|(_, name)| fold(name).starts_with(&typed))
                    .map(|(field, name)| FilterCandidate {
                        step: CompletionStep::Filter,
                        field: *field,
                        include,
                        shown: format!("{sign}{name}:"),
                        insertion: format!("{sign}{name}:"),
                        kind: None,
                        areas: None,
                    })
                    .collect()
            };
            let mine = offered(own);
            if mine.is_empty() {
                offered(english)
            } else {
                mine
            }
        }
        Some(colon) => {
            let field = field_of(&fold(body.get(..colon)?))?;
            let values = body.get(colon.saturating_add(1)..)?;
            let (done, current) = typed_values(values)?;
            let kept = format!("{sign}{}{}", body.get(..=colon)?, values.get(..current)?);
            let mut typed = values.get(current..)?;
            if typed.chars().next().is_some_and(opening) {
                typed = typed.get(typed.chars().next().map_or(0, char::len_utf8)..)?;
            }
            let wanted = folded(field, typed);
            let taken: HashSet<String> = done.iter().map(|v| folded(field, v)).collect();
            let fits = |folded: &str| {
                folded.starts_with(&wanted) && folded != wanted && !taken.contains(folded)
            };
            let value =
                |shown: String, name: &str, kind: Option<NoteKind>, areas: Option<String>| {
                    FilterCandidate {
                        step: CompletionStep::Value,
                        field,
                        include,
                        shown,
                        insertion: format!("{kept}{}", quoted(name)),
                        kind,
                        areas,
                    }
                };
            match field {
                Field::Kind => {
                    let taken_kinds: Vec<NoteKind> =
                        taken.iter().filter_map(|v| kind_of(v)).collect();
                    let offered = |words: &Language| -> Vec<FilterCandidate> {
                        words
                            .kinds
                            .iter()
                            .filter(|(kind, name)| fits(&fold(name)) && !taken_kinds.contains(kind))
                            .map(|(kind, name)| value(name.to_string(), name, Some(*kind), None))
                            .collect()
                    };
                    // In the order of the Kinds, as the Dart core lists them.
                    let order = |found: Vec<FilterCandidate>| {
                        let mut found = found;
                        found.sort_by_key(|c| c.kind.map(kind_rank));
                        found
                    };
                    let mine = order(offered(own));
                    if mine.is_empty() {
                        order(offered(english))
                    } else {
                        mine
                    }
                }
                Field::Area => {
                    let mut seen = HashSet::new();
                    choices
                        .areas
                        .iter()
                        .filter(|name| {
                            let folded = folded(field, name);
                            fits(&folded) && seen.insert(folded)
                        })
                        .map(|name| value(name.clone(), name, None, None))
                        .collect()
                }
                Field::Topic => {
                    let mut names: Vec<(String, String, Vec<&str>)> = Vec::new();
                    for (name, area) in &choices.topics {
                        let folded = folded(field, name);
                        if !fits(&folded) {
                            continue;
                        }
                        match names.iter_mut().find(|(f, _, _)| *f == folded) {
                            Some((_, _, areas)) => areas.push(area),
                            None => names.push((folded, name.clone(), vec![area.as_str()])),
                        }
                    }
                    names
                        .into_iter()
                        .map(|(_, name, areas)| {
                            value(name.clone(), &name, None, Some(areas.join(", ")))
                        })
                        .collect()
                }
                Field::Tag => {
                    let mut seen = HashSet::new();
                    choices
                        .tags
                        .iter()
                        .filter(|tag| {
                            let folded = folded(field, tag);
                            fits(&folded) && seen.insert(folded)
                        })
                        .map(|tag| value(format!("#{tag}"), tag, None, None))
                        .collect()
                }
            }
        }
    };
    (!found.is_empty()).then_some(FilterCompletion {
        start,
        cursor,
        candidates: found,
    })
}

/// Where `kind` stands among the Kinds, as the Dart core's
/// `NoteKind.values` lists them.
fn kind_rank(kind: NoteKind) -> usize {
    match kind {
        NoteKind::Plain => 0,
        NoteKind::Checklist => 1,
        NoteKind::ShoppingList => 2,
        NoteKind::Tally => 3,
        NoteKind::Session => 4,
        NoteKind::Login => 5,
        NoteKind::Person => 6,
        NoteKind::Account => 7,
    }
}

/// The values typed after a filter's colon: those done, each before a
/// comma, and the byte where the one being typed starts. `None` when a
/// quoted value is closed at the end, or is followed by anything but a
/// comma.
fn typed_values(values: &str) -> Option<(Vec<String>, usize)> {
    let mut done = Vec::new();
    let mut i = 0;
    loop {
        let rest = values.get(i..)?;
        let Some(first) = rest.chars().next() else {
            return Some((done, i));
        };
        if opening(first) {
            let inner = i.saturating_add(first.len_utf8());
            let Some((close, quote)) = values
                .get(inner..)?
                .char_indices()
                .find(|(_, c)| closing(*c))
            else {
                return Some((done, i));
            };
            let close = inner.saturating_add(close);
            let after = close.saturating_add(quote.len_utf8());
            if !values.get(after..)?.starts_with(',') {
                return None;
            }
            done.push(values.get(inner..close)?.to_string());
            i = after.saturating_add(1);
            continue;
        }
        match rest.find(',') {
            None => return Some((done, i)),
            Some(comma) => {
                done.push(rest.get(..comma)?.to_string());
                i = i.saturating_add(comma).saturating_add(1);
            }
        }
    }
}

/// `name` as a filter's value: in quotes when it holds a blank, a comma
/// or a quote.
fn quoted(name: &str) -> String {
    if name
        .chars()
        .any(|c| c.is_whitespace() || c == ',' || opening(c) || closing(c))
    {
        format!("\"{name}\"")
    } else {
        name.to_string()
    }
}

#[cfg(test)]
mod tests;
