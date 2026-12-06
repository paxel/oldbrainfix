//! The app's own Notes that explain it (#180, ADR 0042), under the ids
//! and in the order the Dart core's `help_notes.dart` writes them: one
//! "What's new in X.Y.Z" per release, filed into their own Area "Old
//! Brain Fix". Each has an id fixed by the person and the version, so a
//! second Device of the same person finds it made and makes none, two
//! Devices that make it apart write the same entities, and a Note the
//! person deleted stays deleted. "Quick start" and "What the icons mean"
//! are made no more (obf-1043, ADR 0055), as Spotlights explain the
//! screens; the ones made up to 0.6.1 stay as the person has them, under
//! the ids below.

use std::cmp::Ordering;
use std::collections::{BTreeMap, BTreeSet, HashMap, HashSet};

use crate::Result;
use crate::app_link::AppLink;
use crate::checklists;
use crate::entry::dart_iso;
use crate::markdown;
use crate::notes::{Notes, keys as note_keys};
use crate::places::{Places, keys as place_keys};
use crate::profile::OwnProfile;
use crate::routines::Routines;
use crate::store::{Store, utf16_cmp};
use crate::text_format::{self, StoredText};

/// The version before the first one that makes help Notes: an update
/// from a Device that recorded none passed every version after it.
pub const SINCE: &str = "0.3.1";

/// The local setting holding the version this Device last made the help
/// Notes for.
pub const VERSION_SETTING: &str = "helpVersion";

/// The Area's look: the app's teal and a brain, as its icon.
pub const AREA_COLOUR: &str = "00796B";
pub const AREA_ICON: &str = "brain";

/// Each release's Play notes by version, then by language.
pub type WhatsNew = BTreeMap<String, BTreeMap<String, String>>;

/// What the help Notes say, in the language of the Device that makes
/// them; the app builds it from its strings and the What's new it
/// bundles.
pub struct HelpTexts<'a> {
    /// The Area's name, "Old Brain Fix".
    pub area_name: String,
    /// The title of a What's new Note for a version.
    pub whats_new_title: Box<dyn Fn(&str) -> String + 'a>,
    /// The heading over a What's new's links to the guide, "In the
    /// guide" (obf-1248).
    pub whats_new_guide: String,
}

/// The Area every help Note of the person `person` is filed into.
pub fn area_id(person: &str) -> String {
    format!("area:help-{person}")
}

pub fn quick_start_id(person: &str) -> String {
    format!("note:help-{person}-quick-start")
}

pub fn icons_id(person: &str) -> String {
    format!("note:help-{person}-icons")
}

pub fn whats_new_id(person: &str, version: &str) -> String {
    format!("note:help-{person}-whats-new-{version}")
}

/// The key of a version's links to the guide in `language` beside its
/// notes in the bundled What's new (obf-1248, ADR 0070), as the Dart
/// core's `HelpNotes.guideKey`: one link a line, the page and the box's
/// anchor, `calendar-apps#use-it`, a space, then the box's heading. An
/// app that knows no such key reads only the notes.
pub fn guide_key(language: &str) -> String {
    format!("guide:{language}")
}

/// The text and format of a What's new titled `title` with `notes`, as
/// the Dart core's `HelpNotes.whatsNewText`: plain, the title, a blank
/// line and the notes, as from #180. With links to the guide in `guide`
/// ([`guide_key`]) it is formatted (obf-1248): the same escaped, so it
/// reads as before, a blank line, `heading` and a line "• " and a link
/// per box.
pub fn whats_new_text(
    title: &str,
    notes: &str,
    guide: Option<&str>,
    heading: &str,
) -> (String, &'static str) {
    let links: Vec<String> = guide
        .unwrap_or_default()
        .split('\n')
        .filter_map(guide_link)
        .collect();
    let text = format!("{title}\n\n{notes}");
    if links.is_empty() {
        return (text, text_format::PLAIN);
    }
    let mut lines = vec![
        markdown::escape(&text),
        String::new(),
        markdown::escape(heading),
    ];
    lines.extend(links);
    (lines.join("\n"), text_format::MARKDOWN)
}

/// "• " and the link of one line of [`guide_key`]'s, or `None` when it
/// is none.
fn guide_link(line: &str) -> Option<String> {
    let (target, label) = line.split_once(' ')?;
    let (page, anchor) = target.split_once('#')?;
    if page.is_empty() || anchor.is_empty() || label.is_empty() {
        return None;
    }
    let url = AppLink::Guide(Some(page.to_string()), Some(anchor.to_string())).url();
    Some(format!(
        "• {}",
        markdown::link_labelled("", 0, 0, &url, Some(label)).text
    ))
}

/// The `index`th Line of the Quick start, from 0.
pub fn quick_start_line_id(person: &str, index: usize) -> String {
    format!(
        "{}help-{person}-quick-start-{index}",
        checklists::keys::LINE_PREFIX
    )
}

/// The making of the Quick start's Checklist.
pub fn quick_start_making(person: &str) -> String {
    format!("help-{person}-quick-start")
}

/// Orders the versions `a` and `b`, `X.Y.Z` each, by their numbers; a
/// part that is no number counts as 0.
pub fn compare_versions(a: &str, b: &str) -> Ordering {
    let parts = |v: &str| -> Vec<i64> { v.split('.').map(|p| p.parse().unwrap_or(0)).collect() };
    let (x, y) = (parts(a), parts(b));
    for i in 0..x.len().max(y.len()) {
        let by = x.get(i).unwrap_or(&0).cmp(y.get(i).unwrap_or(&0));
        if by != Ordering::Equal {
            return by;
        }
    }
    Ordering::Equal
}

/// The What's new both apps bundle (`assets/help/whats_new.json`,
/// written by `tool/whats_new.py --bundle`): each version's notes by
/// language; what is no text is left out, and a file that is no JSON
/// object reads as none.
pub fn parse_whats_new(json: &str) -> WhatsNew {
    let Ok(serde_json::Value::Object(all)) = serde_json::from_str(json) else {
        return WhatsNew::new();
    };
    all.into_iter()
        .filter_map(|(version, notes)| {
            let serde_json::Value::Object(notes) = notes else {
                return None;
            };
            let by_lang = notes
                .into_iter()
                .filter_map(|(lang, text)| Some((lang, text.as_str()?.to_string())))
                .collect();
            Some((version, by_lang))
        })
        .collect()
}

/// The version a start of `version` records as made for, after `last`
/// (obf-1213), as the Dart core's `HelpNotes.stamp`: `version` itself
/// once `whats_new` holds its text, else the newest bundled version up to
/// it, never one before `last`, so a later build of the same version that
/// brings its text still makes its What's new. `version` when nothing up
/// to it is bundled.
pub fn stamp(version: &str, last: Option<&str>, whats_new: &WhatsNew) -> String {
    if whats_new.contains_key(version) {
        return version.to_string();
    }
    let mut newest = last;
    for v in whats_new.keys() {
        if compare_versions(v, version) == Ordering::Greater {
            continue;
        }
        if newest.is_none_or(|n| compare_versions(v, n) == Ordering::Greater) {
            newest = Some(v);
        }
    }
    newest.unwrap_or(version).to_string()
}

/// Makes the help Notes, as the Dart core's `HelpNotes`.
pub struct HelpNotes<'a> {
    store: &'a Store,
}

impl<'a> HelpNotes<'a> {
    pub fn new(store: &'a Store) -> HelpNotes<'a> {
        HelpNotes { store }
    }

    /// Makes the help Notes due on this Device running `version`, in
    /// `language` with `texts`; `fresh` when this start began with the
    /// first start (a new person, a Device added or a Backup restored).
    ///
    /// Each What's new of a version after the one this Device last ran
    /// (or after [`SINCE`], for a Device that recorded none, unless
    /// `fresh`) up to `version` is made once per person, oldest first; a
    /// fresh start makes none. Nothing is made before the own Profile
    /// exists; then the version is recorded ([`stamp`]) and the same start
    /// again makes nothing, unless `whats_new` holds no text for it yet.
    /// Returns the ids of the Notes made.
    pub fn make_due(
        &self,
        version: &str,
        fresh: bool,
        language: &str,
        texts: &HelpTexts,
        whats_new: &WhatsNew,
    ) -> Result<Vec<String>> {
        let s = self.store;
        let last = s.local_setting(VERSION_SETTING)?;
        if last.as_deref() == Some(version) {
            return Ok(Vec::new());
        }
        let own = OwnProfile::new(s);
        let Some(profile) = own.get()? else {
            return Ok(Vec::new());
        };
        let person = profile.id;
        let mut aliases = own.aliases()?;
        aliases.sort();
        let mut persons = vec![person.clone()];
        persons.extend(aliases);
        let from = match &last {
            Some(last) => last.clone(),
            None if fresh => version.to_string(),
            None => SINCE.to_string(),
        };
        let mut due: Vec<&String> = whats_new
            .keys()
            .filter(|v| {
                compare_versions(v, &from) == Ordering::Greater
                    && compare_versions(v, version) != Ordering::Greater
            })
            .collect();
        due.sort_by(|a, b| compare_versions(a, b));
        s.batch(|| {
            let mut made = Vec::new();
            let mut area: Option<String> = None;
            for v in due {
                if self.made(&persons, |p| whats_new_id(p, v))? {
                    continue;
                }
                let Some(notes) = whats_new.get(v) else {
                    continue;
                };
                // The links in the language the notes are taken in.
                let lang = if notes.contains_key(language) {
                    language
                } else {
                    "en"
                };
                let Some(text) = notes.get(lang) else {
                    continue;
                };
                let into = self.area_once(&mut area, &person, &persons, &texts.area_name)?;
                let (text, format) = whats_new_text(
                    &(texts.whats_new_title)(v),
                    text,
                    notes.get(&guide_key(lang)).map(String::as_str),
                    &texts.whats_new_guide,
                );
                self.note(&whats_new_id(&person, v), &into, &text, format, &[])?;
                made.push(whats_new_id(&person, v));
            }
            s.set_local_setting(VERSION_SETTING, &stamp(version, last.as_deref(), whats_new))?;
            Ok(made)
        })
    }

    /// Brings the person's help Areas together (obf-1222, ADR 0042): two
    /// of the user's own Devices that each had a Profile made a help Area
    /// for each Profile id, and once paired, both show. The help Area of
    /// every id the own Profile replaced ([`OwnProfile::aliases`], ADR
    /// 0017) is merged into the kept Profile's ([`Places::join_area`]),
    /// whatever either is called; the kept one is made again, with the
    /// other's look when it never was, when it is gone. Notes still filed
    /// in an alias's help Area that is gone, as when they arrived after it
    /// was deleted, are filed into the kept one. Then of a What's new that
    /// exists twice for one version the kept Profile's copy stays, else
    /// the first alias's, and every other one goes to the trash.
    ///
    /// Only what the user's own Devices wrote counts: an Area or a Note
    /// another person's Device wrote under one of the ids is left as it
    /// is, and so is an alias's Area a Note of theirs is filed in. Nothing
    /// is done in a Legacy space, for an Area of `locked` (the
    /// Area Locks, which only the phone has), or for two Areas shared
    /// otherwise ([`Places::may_join`]). Called at every start, as a
    /// pairing changes no version; without an alias it reads one setting,
    /// and a second call writes nothing. Returns whether it wrote
    /// anything. As the Dart core's `joinAliases`.
    pub fn join_aliases(&self, locked: &HashSet<String>) -> Result<bool> {
        let s = self.store;
        let own = OwnProfile::new(s);
        let mut aliases = own.aliases()?;
        if aliases.is_empty() {
            return Ok(false);
        }
        aliases.sort_by(|a, b| utf16_cmp(a, b));
        aliases.dedup();
        let Some(profile) = own.get()? else {
            return Ok(false);
        };
        if s.is_legacy_space()? {
            return Ok(false);
        }
        let into = area_id(&profile.id);
        s.batch(|| {
            let places = Places::new(s);
            let mut wrote = false;
            for alias in &aliases {
                if self.join_area(&places, &area_id(alias), &into, locked)? {
                    wrote = true;
                }
            }
            let mut persons = vec![profile.id.clone()];
            persons.extend(aliases.iter().cloned());
            if self.trash_twins(&places, &persons, locked)? {
                wrote = true;
            }
            Ok(wrote)
        })
    }

    /// Merges the alias's help Area `from` into `into`, or files the
    /// Notes still filed in it into `into` when it is gone
    /// ([`HelpNotes::join_aliases`]); whether it wrote anything.
    fn join_area(
        &self,
        places: &Places,
        from: &str,
        into: &str,
        locked: &HashSet<String>,
    ) -> Result<bool> {
        if locked.contains(from) || locked.contains(into) {
            return Ok(false);
        }
        let there = places.area_by_id(from)?.is_some();
        let filed = self.filed_in(from)?;
        let joins = if there {
            self.own_made(from)?
        } else {
            !filed.is_empty()
        };
        if !joins {
            return Ok(false);
        }
        // A Note another person's Device wrote, moved, would count as made
        // by the user's own (`made`).
        for id in &filed {
            if !self.own_made(id)? {
                return Ok(false);
            }
        }
        if places.area_by_id(into)?.is_none() {
            // Made again in no Shared Area: what lies in one stays there.
            if self.store.is_shared(from)? {
                return Ok(false);
            }
            self.remake(into, from)?;
        } else if !self.own_made(into)? || !places.may_join(from, into)? {
            return Ok(false);
        }
        if there {
            places.join_area(from, into)?;
        } else {
            places.refile(from, into)?;
        }
        Ok(true)
    }

    /// The Notes filed in `place` now, by id.
    fn filed_in(&self, place: &str) -> Result<Vec<String>> {
        let ever = self.store.ever_with(note_keys::PLACE, place)?;
        if ever.is_empty() {
            return Ok(Vec::new());
        }
        let fields = self
            .store
            .current_fields_of(ever.iter().map(String::as_str))?;
        let mut filed: Vec<String> = fields
            .into_iter()
            .filter(|(_, held)| {
                held.get(note_keys::TYPE) == Some(note_keys::TYPE_NOTE)
                    && held.get(note_keys::PLACE) == Some(place)
            })
            .map(|(id, _)| id)
            .collect();
        filed.sort_by(|a, b| utf16_cmp(a, b));
        Ok(filed)
    }

    /// Makes the help Area `id` again, as [`HelpNotes::area`] does; when
    /// it never was, with the name, colour and icon of the Area `look`.
    fn remake(&self, id: &str, look: &str) -> Result<()> {
        let s = self.store;
        let never = s.logged_history(id)?.is_empty();
        let now = Some(s.now());
        s.append(id, place_keys::TYPE, Some(place_keys::TYPE_AREA), now)?;
        if !never {
            return Ok(());
        }
        let fields = s.current_fields(look)?;
        for key in [place_keys::NAME, place_keys::COLOUR, place_keys::ICON] {
            if let Some(value) = fields.get(key) {
                s.append(id, key, Some(value), now)?;
            }
        }
        Ok(())
    }

    /// Sends every What's new of one of `persons` that another one's copy
    /// of the same version stands for to the trash, those of the earlier
    /// person in `persons` kept ([`HelpNotes::join_aliases`]); whether it
    /// sent any. Each was made into a help Area of one of them, so their
    /// ids are found there, by id; only those not in the trash, merged or
    /// another person's count, and a version with one in an Area of
    /// `locked` is left as it is.
    fn trash_twins(
        &self,
        places: &Places,
        persons: &[String],
        locked: &HashSet<String>,
    ) -> Result<bool> {
        let s = self.store;
        let mut ever = BTreeSet::new();
        for p in persons {
            ever.extend(s.ever_with(note_keys::PLACE, &area_id(p))?);
        }
        let mut ever: Vec<String> = ever.into_iter().collect();
        ever.sort_by(|a, b| utf16_cmp(a, b));
        let mut copies: HashMap<String, Vec<String>> = HashMap::new();
        for p in persons {
            let prefix = whats_new_id(p, "");
            for id in &ever {
                if let Some(version) = id.strip_prefix(&prefix) {
                    copies
                        .entry(version.to_string())
                        .or_default()
                        .push(id.clone());
                }
            }
        }
        let mut versions: Vec<&String> = copies
            .iter()
            .filter(|(_, ids)| ids.len() > 1)
            .map(|(v, _)| v)
            .collect();
        versions.sort_by(|a, b| compare_versions(a, b).then_with(|| utf16_cmp(a, b)));
        let notes = Notes::new(s);
        let routines = Routines::new(s);
        let mut trashed = false;
        for v in versions {
            let mut live = Vec::new();
            for id in copies.get(v).map(Vec::as_slice).unwrap_or_default() {
                let Some(note) = notes.by_id(id)? else {
                    continue;
                };
                if note.trashed.is_none() && note.merged_into.is_none() && self.own_made(id)? {
                    live.push(note);
                }
            }
            let mut in_locked = false;
            for note in &live {
                if let Some(area) = area_of(places, note.place.as_deref())? {
                    in_locked |= locked.contains(&area);
                }
            }
            if in_locked {
                continue;
            }
            for note in live.iter().skip(1) {
                routines.trash_note(&note.id)?;
                trashed = true;
            }
        }
        Ok(trashed)
    }

    /// Whether the user's own Devices wrote every `$type` of `id` there
    /// is in the log, and there is one.
    fn own_made(&self, id: &str) -> Result<bool> {
        let mut own = HashMap::new();
        let mut any = false;
        for e in self.store.logged_history(id)? {
            if e.field != note_keys::TYPE {
                continue;
            }
            if !self.store.written_by_own_in(&e.device, &mut own)? {
                return Ok(false);
            }
            any = true;
        }
        Ok(any)
    }

    /// Whether one of the user's own Devices ever wrote the Note `id`
    /// makes for one of `persons`: in the trash or purged, it counts as
    /// made.
    fn made(&self, persons: &[String], id: impl Fn(&str) -> String) -> Result<bool> {
        let mut own = HashMap::new();
        for person in persons {
            for e in self.store.logged_history(&id(person))? {
                if self.store.written_by_own_in(&e.device, &mut own)? {
                    return Ok(true);
                }
            }
        }
        Ok(false)
    }

    /// The Area, worked out once per run.
    fn area_once(
        &self,
        area: &mut Option<String>,
        person: &str,
        persons: &[String],
        name: &str,
    ) -> Result<String> {
        if let Some(id) = area {
            return Ok(id.clone());
        }
        let id = self.area(person, persons, name)?;
        *area = Some(id.clone());
        Ok(id)
    }

    /// The Area the help Notes go into: the person's own, made now when
    /// it never was, under the first free name after `name`
    /// ([`Places::free_area_name`], obf-1220), and made again with the
    /// look it had when the user deleted it, so no help Note is ever
    /// Unsorted.
    fn area(&self, person: &str, persons: &[String], name: &str) -> Result<String> {
        let places = Places::new(self.store);
        for p in persons {
            if places.area_by_id(&area_id(p))?.is_some() {
                return Ok(area_id(p));
            }
        }
        let s = self.store;
        let id = area_id(person);
        let never = s.logged_history(&id)?.is_empty();
        let now = Some(s.now());
        s.append(&id, place_keys::TYPE, Some(place_keys::TYPE_AREA), now)?;
        if never {
            let free = places.free_area_name(name)?;
            s.append(&id, place_keys::NAME, Some(&free), now)?;
            s.append(&id, place_keys::COLOUR, Some(AREA_COLOUR), now)?;
            s.append(&id, place_keys::ICON, Some(AREA_ICON), now)?;
        }
        Ok(id)
    }

    /// Writes the Note `id` with `text` and `photos`, filed into `area`,
    /// with no Nudge, in `format`.
    fn note(&self, id: &str, area: &str, text: &str, format: &str, photos: &[&[u8]]) -> Result<()> {
        let s = self.store;
        let now = s.now();
        let at = Some(now);
        let hashes = photos
            .iter()
            .map(|p| s.put_photo(p))
            .collect::<Result<Vec<_>>>()?;
        s.append(id, note_keys::TYPE, Some(note_keys::TYPE_NOTE), at)?;
        s.append(id, note_keys::CAPTURED, Some(&dart_iso(now)), at)?;
        let text = StoredText::of(format, text, text_format::VERSION).encode();
        s.append(id, note_keys::TEXT, Some(&text), at)?;
        s.append(id, note_keys::PLACE, Some(area), at)?;
        for hash in &hashes {
            s.append(id, &note_keys::photo(hash), Some(note_keys::ADDED), at)?;
        }
        Ok(())
    }
}

/// The Area `place` is or lies in; `None` for none.
fn area_of(places: &Places, place: Option<&str>) -> Result<Option<String>> {
    let Some(place) = place else {
        return Ok(None);
    };
    if places.area_by_id(place)?.is_some() {
        return Ok(Some(place.to_string()));
    }
    Ok(places.topic_by_id(place)?.map(|t| t.area_id))
}

#[cfg(test)]
mod tests;
