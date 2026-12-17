//! Joining two Persons that are one into one, field by field (obf-1281,
//! ADR 0087), as the Dart core's `person_join.dart` does, byte for byte.
//! The kept Person takes the values picked of the fields both hold
//! differently, the other's where it has none, and the phones, emails
//! and postal addresses of both, each once; the other moves to the
//! trash, its Routines and Reminders, its Relations and the app links to
//! it moved to the kept one first.

use std::collections::{BTreeMap, HashSet};

use crate::backlinks::Backlinks;
use crate::entry::dart_iso;
use crate::grooming::Grooming;
use crate::note_kinds;
use crate::notes::{Notes, keys as note_keys};
use crate::person_notes::{
    Birthday, PersonAddress, PersonEmail, PersonNotes, PersonPhone, keys as person_keys, street_of,
};
use crate::relations::{Relation, Relations, keys as relation_keys};
use crate::routines::{Routines, keys as routine_keys};
use crate::store::{Store, utf16_cmp};
use crate::text_tags;
use crate::{Error, Result};

/// What the user takes of a field two Persons hold differently when they
/// are joined: the kept Person's value, the other's, or both where the
/// field can hold two ([`offers_both`]).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum JoinPick {
    Left,
    Right,
    Both,
}

/// The fields Join compares one by one, in the order its page shows
/// them: the Note's Name and Description, the picture, then a Person's
/// fields of one value. Phones, emails and postal addresses are combined
/// and never asked about.
pub mod fields {
    use crate::person_notes::keys as person_keys;

    /// The Note's Name, its first line.
    pub const NAME: &str = "name";
    /// The Note's Description, the rest of its text.
    pub const DESCRIPTION: &str = "description";
    /// The Person's picture (obf-1319), by the hash of its photo.
    pub const PICTURE: &str = person_keys::PHOTO;

    pub const ALL: [&str; 12] = [
        NAME,
        DESCRIPTION,
        PICTURE,
        person_keys::PREFIX,
        person_keys::GIVEN_NAME,
        person_keys::MIDDLE_NAME,
        person_keys::FAMILY_NAME,
        person_keys::SUFFIX,
        person_keys::BIRTHDAY,
        person_keys::COMPANY,
        person_keys::ROLE,
        person_keys::WEBSITE,
    ];
}

/// Whether `field` can keep both values: the Name keeps the other name
/// as the first line of the Description, the Description both texts, one
/// after the other.
pub fn offers_both(field: &str) -> bool {
    field == fields::NAME || field == fields::DESCRIPTION
}

/// A field two Persons hold differently: both have a value, and they are
/// not the same. `left` is the kept Person's, `right` the other's; a
/// birthday as stored, `YYYY-MM-DD` or `--MM-DD`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct JoinDifference {
    pub field: String,
    pub left: String,
    pub right: String,
}

impl JoinDifference {
    pub fn offers_both(&self) -> bool {
        offers_both(&self.field)
    }
}

/// One value a Join wrote: `entity`'s `field` held `before` and was
/// given `after`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct JoinWrite {
    pub entity: String,
    pub field: String,
    pub before: Option<String>,
    pub after: Option<String>,
}

/// What a Join did, for its Undo: the Person kept, the one moved to the
/// trash, every value it wrote in order but the trash and the birthday,
/// and the kept Person's birthday before when the Join changed it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct JoinDone {
    pub keep: String,
    pub gone: String,
    pub writes: Vec<JoinWrite>,
    pub birthday_changed: bool,
    pub birthday_before: Option<String>,
}

/// Why two Persons may not be joined ([`PersonJoin::refusal`]).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum JoinRefusal {
    /// The same Person twice.
    Same,
    /// One of them is no Person, or one this Device may not change.
    MayNotChange,
    /// They sit in different Areas, one of them a Shared Area.
    SharedArea,
    /// One is Hidden from AI and the other is shared.
    HiddenFromAi,
}

/// Joining two Persons (obf-1281, ADR 0087).
pub struct PersonJoin<'a> {
    store: &'a Store,
}

impl<'a> PersonJoin<'a> {
    pub fn new(store: &'a Store) -> PersonJoin<'a> {
        PersonJoin { store }
    }

    /// Whether this Device may join the Person `gone` into the Person
    /// `keep`: two Persons in the lists it may change
    /// ([`PersonNotes::may_change`]), in one Area or neither in a Shared
    /// Area, and nothing Hidden from AI meeting a Shared Area, as Merge
    /// refuses it.
    pub fn may_join(&self, keep: &str, gone: &str) -> Result<bool> {
        Ok(self.refusal(keep, gone)?.is_none())
    }

    /// Why the Person `gone` may not be joined into the Person `keep`
    /// here, or `None` when [`Self::may_join`]: the reason the screens give.
    pub fn refusal(&self, keep: &str, gone: &str) -> Result<Option<JoinRefusal>> {
        let s = self.store;
        if keep == gone {
            return Ok(Some(JoinRefusal::Same));
        }
        let persons = PersonNotes::new(s);
        if !persons.may_change(keep)? || !persons.may_change(gone)? {
            return Ok(Some(JoinRefusal::MayNotChange));
        }
        // Hidden first: a hidden Note never goes to a Shared Area to meet
        // the other there.
        match Notes::new(s).refuse_hidden_merge(&[gone.to_string()], keep) {
            Ok(()) => {}
            Err(Error::HiddenFromAi(_)) => return Ok(Some(JoinRefusal::HiddenFromAi)),
            Err(e) => return Err(e),
        }
        let (a, b) = (s.area_of(keep)?, s.area_of(gone)?);
        if a != b {
            for area in [&a, &b].into_iter().flatten() {
                if s.is_shared(area)? {
                    return Ok(Some(JoinRefusal::SharedArea));
                }
            }
        }
        Ok(None)
    }

    /// The fields the Persons `keep` and `gone` hold differently, in the
    /// order of [`fields::ALL`]: those where both have a value and the
    /// values differ. Empty for two Persons that are the same but for
    /// their phones, emails and postal addresses, which a Join combines
    /// without asking.
    pub fn differences(&self, keep: &str, gone: &str) -> Result<Vec<JoinDifference>> {
        let left = self.values(keep)?;
        let right = self.values(gone)?;
        Ok(fields::ALL
            .iter()
            .filter_map(|field| match (left.get(*field), right.get(*field)) {
                (Some(l), Some(r)) if l != r => Some(JoinDifference {
                    field: (*field).to_string(),
                    left: l.clone(),
                    right: r.clone(),
                }),
                _ => None,
            })
            .collect())
    }

    /// Joins the Person `gone` into the Person `keep` in one batch, as
    /// the Dart core's `PersonJoin.join` does: each field of
    /// [`fields::ALL`] takes what `picks` says, [`JoinPick::Left`] where
    /// it says nothing, or the one value there is; the lists of both each
    /// once; a tag of either text the joined text lacks on a last line of
    /// the Description; the other's Routines and Reminders but its
    /// birthday ones, its Relations and the app links to it moved to the
    /// kept one; the other to the trash. Refused unless
    /// [`PersonJoin::may_join`].
    pub fn join(
        &self,
        keep: &str,
        gone: &str,
        picks: &BTreeMap<String, JoinPick>,
    ) -> Result<JoinDone> {
        let s = self.store;
        let refused = || Error::Invalid(format!("{gone} may not be joined into {keep} here"));
        if !self.may_join(keep, gone)? {
            return Err(refused());
        }
        let notes = Notes::new(s);
        let persons = PersonNotes::new(s);
        let left = self.values(keep)?;
        let right = self.values(gone)?;
        let picked = |field: &str| picks.get(field).copied();
        let pick = |field: &str| -> Option<String> {
            match (left.get(field), right.get(field)) {
                (None, r) => r.cloned(),
                (Some(l), None) => Some(l.clone()),
                (Some(l), Some(r)) if l == r => Some(l.clone()),
                (Some(l), Some(r)) => Some(if picked(field) == Some(JoinPick::Right) {
                    r.clone()
                } else {
                    l.clone()
                }),
            }
        };

        // The Name and the Description, the tags of both kept.
        let name = pick(fields::NAME).unwrap_or_default();
        let mut description = match (
            left.get(fields::DESCRIPTION),
            right.get(fields::DESCRIPTION),
        ) {
            (Some(l), Some(r)) if l != r && picked(fields::DESCRIPTION) == Some(JoinPick::Both) => {
                format!("{l}\n{r}")
            }
            _ => pick(fields::DESCRIPTION).unwrap_or_default(),
        };
        if let (Some(l), Some(r)) = (left.get(fields::NAME), right.get(fields::NAME))
            && l != r
            && picked(fields::NAME) == Some(JoinPick::Both)
        {
            description = if description.is_empty() {
                r.clone()
            } else {
                format!("{r}\n{description}")
            };
        }
        let (Some(kept_note), Some(gone_note)) = (notes.by_id(keep)?, notes.by_id(gone)?) else {
            return Err(refused());
        };
        let kept_text = kept_note.shown_text();
        let mut have: HashSet<String> = text_tags::find(&note_kinds::join(&name, &description))
            .into_iter()
            .map(|t| t.tag)
            .collect();
        let mut missing: Vec<String> = Vec::new();
        for text in [&kept_text, &gone_note.shown_text()] {
            for t in text_tags::find(text) {
                if have.insert(t.tag.clone()) {
                    missing.push(text.get(t.start..t.end).unwrap_or_default().to_string());
                }
            }
        }
        if !missing.is_empty() {
            let line = missing.join(" ");
            description = if description.is_empty() {
                line
            } else {
                format!("{description}\n{line}")
            };
        }
        let text = note_kinds::join(&name, &description);

        let (Some(a), Some(b)) = (persons.by_note(keep)?, persons.by_note(gone)?) else {
            return Err(refused());
        };
        let birthday_before = s.current(keep, person_keys::BIRTHDAY)?;
        let birthday = pick(person_keys::BIRTHDAY);
        let picture = pick(fields::PICTURE);
        let routines = Routines::new(s);
        let relations = Relations::new(s);
        let mut moving: Vec<String> = Vec::new();
        for routine in routines.of_note(gone)? {
            if s.current(&routine.id, routine_keys::BIRTHDAY)?.is_none()
                && s.may_change_routine(&routine.id)?
            {
                moving.push(routine.id);
            }
        }
        moving.sort_by(|a, b| utf16_cmp(a, b));
        let held_by_gone = relations.held_by(gone)?;
        let mut pointing: Vec<(Relation, bool)> = Vec::new();
        for r in relations.pointing_at(gone)? {
            if r.holder == gone {
                continue;
            }
            let already = relations
                .held_by(&r.holder)?
                .iter()
                .any(|o| o.kind == r.kind && o.target == keep);
            pointing.push((r, already));
        }
        let mut held: HashSet<(String, String)> = relations
            .held_by(keep)?
            .into_iter()
            .map(|r| (r.kind, r.target))
            .collect();
        let mut linking: Vec<String> = Backlinks::new(s)
            .to(gone, &HashSet::new())?
            .into_iter()
            .map(|n| n.id)
            .filter(|id| id != gone)
            .collect::<std::collections::BTreeSet<_>>()
            .into_iter()
            .collect();
        linking.sort_by(|a, b| utf16_cmp(a, b));
        let linking_sections = notes.sections_of(&linking)?;
        let grooming = Grooming::new(s);
        let gone_set: HashSet<String> = HashSet::from([gone.to_string()]);

        let mut writes: Vec<JoinWrite> = Vec::new();
        let mut track = |entity: &str, field: &str, write: &dyn Fn() -> Result<()>| -> Result<()> {
            let before = s.current(entity, field)?;
            write()?;
            let after = s.current(entity, field)?;
            if after != before {
                writes.push(JoinWrite {
                    entity: entity.to_string(),
                    field: field.to_string(),
                    before,
                    after,
                });
            }
            Ok(())
        };
        let put = |value: Option<String>| {
            move |entity: &str, field: &str| -> Result<()> {
                s.append(entity, field, value.as_deref(), None).map(drop)
            }
        };

        s.batch(|| {
            if text != kept_text {
                track(keep, note_keys::TEXT, &|| notes.edit(keep, &text))?;
            }
            for field in person_keys::LINES {
                let value = pick(field);
                track(keep, field, &|| {
                    persons.set_text(keep, field, value.as_deref())
                })?;
            }
            let phones = phones(&a.phones, &b.phones);
            track(keep, person_keys::PHONES, &|| {
                persons.set_phones(keep, &phones)
            })?;
            let emails = emails(&a.emails, &b.emails);
            track(keep, person_keys::EMAILS, &|| {
                persons.set_emails(keep, &emails)
            })?;
            let addresses = addresses(&a.addresses, &b.addresses);
            track(keep, person_keys::ADDRESSES, &|| {
                persons.set_addresses(keep, &addresses)
            })?;
            if birthday != birthday_before {
                persons.set_birthday(keep, Birthday::parse(birthday.as_deref()))?;
            }

            // The other's picture goes along as a photo, the one picked
            // the picture (obf-1319).
            if let Some(other) = &b.photo
                && !kept_note.photos.contains(other)
            {
                let field = note_keys::photo(other);
                let write = put(Some(note_keys::ADDED.to_string()));
                track(keep, &field, &|| write(keep, &field))?;
            }
            if let (Some(picture), Some(_)) = (&picture, &b.photo) {
                track(keep, person_keys::PHOTO, &|| {
                    persons.set_photo(keep, Some(picture))
                })?;
            }

            // The Routines and Reminders, but the birthday ones.
            for id in &moving {
                let write = put(Some(keep.to_string()));
                track(id, routine_keys::NOTE, &|| write(id, routine_keys::NOTE))?;
            }
            if !moving.is_empty() && !kept_note.spawned {
                let write = put(Some(dart_iso(s.now())));
                track(keep, note_keys::SPAWNED, &|| {
                    write(keep, note_keys::SPAWNED)
                })?;
            }

            // The Relations it holds, and those pointing at it.
            for r in &held_by_gone {
                let field = relation_keys::of(&r.id);
                if r.target != keep && held.insert((r.kind.clone(), r.target.clone())) {
                    let write = put(Some(Relation::value(&r.kind, &r.target, &r.note)));
                    track(keep, &field, &|| write(keep, &field))?;
                }
                let write = put(None);
                track(gone, &field, &|| write(gone, &field))?;
            }
            for (r, already) in &pointing {
                let field = relation_keys::of(&r.id);
                if r.holder == keep {
                    let write = put(None);
                    track(keep, &field, &|| write(keep, &field))?;
                    continue;
                }
                if !s.may_change(&r.holder)? {
                    continue;
                }
                let value = (!already).then(|| Relation::value(&r.kind, keep, &r.note));
                let write = put(value);
                track(&r.holder, &field, &|| write(&r.holder, &field))?;
            }

            // The app links to it.
            for id in &linking {
                if s.may_change(id)? {
                    track(id, note_keys::TEXT, &|| {
                        grooming.relink(id, &gone_set, keep)
                    })?;
                }
                for section in linking_sections.get(id).into_iter().flatten() {
                    if notes.may_edit_section(&section.id)? {
                        track(&section.id, note_keys::TEXT, &|| {
                            grooming.relink(&section.id, &gone_set, keep)
                        })?;
                    }
                }
            }
            routines.trash_note(gone)
        })?;
        Ok(JoinDone {
            keep: keep.to_string(),
            gone: gone.to_string(),
            writes,
            birthday_changed: birthday != birthday_before,
            birthday_before,
        })
    }

    /// Whether the Join `done` can still be undone here: the kept Person
    /// is one this Device may change and the other is in the trash.
    pub fn may_undo(&self, done: &JoinDone) -> Result<bool> {
        Ok(PersonNotes::new(self.store).may_change(&done.keep)?
            && Notes::new(self.store)
                .by_id(&done.gone)?
                .is_some_and(|n| n.is_trashed()))
    }

    /// Undoes the Join `done` in one batch, as far as it still can be, as
    /// the Dart core's `PersonJoin.undo` does: the other Person back from
    /// the trash with its birthday Routines, every value written that
    /// still holds what the Join wrote back to what it held, last first,
    /// and a birthday changed back with its Routine. Does nothing unless
    /// [`PersonJoin::may_undo`].
    pub fn undo(&self, done: &JoinDone) -> Result<()> {
        let s = self.store;
        if !self.may_undo(done)? {
            return Ok(());
        }
        s.batch(|| {
            Routines::new(s).restore_note(&done.gone)?;
            for w in done.writes.iter().rev() {
                if s.current(&w.entity, &w.field)? == w.after {
                    s.append(&w.entity, &w.field, w.before.as_deref(), None)?;
                }
            }
            if done.birthday_changed {
                PersonNotes::new(s)
                    .set_birthday(&done.keep, Birthday::parse(done.birthday_before.as_deref()))?;
            }
            Ok(())
        })
    }

    /// The values of the Person `note_id` Join compares, by field, each
    /// without the empty ones.
    fn values(&self, note_id: &str) -> Result<BTreeMap<String, String>> {
        let (Some(note), Some(person)) = (
            Notes::new(self.store).by_id(note_id)?,
            PersonNotes::new(self.store).by_note(note_id)?,
        ) else {
            return Ok(BTreeMap::new());
        };
        let text = note.shown_text();
        let values = [
            (fields::NAME, Some(note_kinds::name(&text).to_string())),
            (
                fields::DESCRIPTION,
                Some(note_kinds::description(&text).to_string()),
            ),
            (fields::PICTURE, person.photo),
            (person_keys::PREFIX, person.prefix),
            (person_keys::GIVEN_NAME, person.given_name),
            (person_keys::MIDDLE_NAME, person.middle_name),
            (person_keys::FAMILY_NAME, person.family_name),
            (person_keys::SUFFIX, person.suffix),
            (person_keys::BIRTHDAY, person.birthday.map(|b| b.value())),
            (person_keys::COMPANY, person.company),
            (person_keys::ROLE, person.role),
            (person_keys::WEBSITE, person.website),
        ];
        Ok(values
            .into_iter()
            .filter_map(|(k, v)| v.filter(|v| !v.is_empty()).map(|v| (k.to_string(), v)))
            .collect())
    }
}

/// The phones of `a` followed by those of `b` whose number is not among
/// them by its digits and `+`.
fn phones(a: &[PersonPhone], b: &[PersonPhone]) -> Vec<PersonPhone> {
    let mut seen = HashSet::new();
    a.iter()
        .chain(b)
        .filter(|p| seen.insert(digits(&p.number)))
        .cloned()
        .collect()
}

fn emails(a: &[PersonEmail], b: &[PersonEmail]) -> Vec<PersonEmail> {
    let mut seen = HashSet::new();
    a.iter()
        .chain(b)
        .filter(|e| seen.insert(e.address.trim().to_ascii_lowercase()))
        .cloned()
        .collect()
}

fn addresses(a: &[PersonAddress], b: &[PersonAddress]) -> Vec<PersonAddress> {
    let mut seen = HashSet::new();
    a.iter()
        .chain(b)
        .filter(|x| {
            seen.insert(
                [
                    street_of(&x.street),
                    x.postal_code.trim().to_string(),
                    x.locality.trim().to_string(),
                    x.region.trim().to_string(),
                    x.country.trim().to_string(),
                ]
                .join("\0"),
            )
        })
        .cloned()
        .collect()
}

/// The digits and `+` of the phone number `number`, or the number
/// trimmed when it has none.
fn digits(number: &str) -> String {
    let kept: String = number
        .chars()
        .filter(|c| c.is_ascii_digit() || *c == '+')
        .collect();
    if kept.is_empty() {
        number.trim().to_string()
    } else {
        kept
    }
}

#[cfg(test)]
mod tests;
