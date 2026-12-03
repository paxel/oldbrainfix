//! Favourites (obf-1208), under the keys and in the forms the Dart
//! core's `favourites.dart` uses: a star on an Area, a Topic or a Note,
//! the user's own on all of their own Devices, kept like an Override, so
//! it goes to the user's own Devices only and only what they wrote
//! counts; in a Shared Area each person stars for themselves. The place
//! Favourites reads only what is starred. Decided from the log alone, so
//! a pending change stars nothing.

use std::collections::{BTreeSet, HashMap, HashSet};

use crate::notes::{Note, Notes};
use crate::person_settings::PersonSettings;
use crate::places::{Area, Places, Topic};
use crate::store::{Store, utf16_cmp};
use crate::{Error, Result};

/// Where the stars lie in the log.
pub mod keys {
    /// The id prefix, before the id of the starred Area, Topic or Note:
    /// `star:<id>`, outside every Area like an Override, so it is sealed
    /// under the personal key, goes only to the user's own Devices, and
    /// only what they wrote counts.
    pub const PREFIX: &str = "star:";
    /// On that entity: [`ON`] while it is starred; absent, null or any
    /// other value for none.
    pub const STARRED: &str = "starred";
    pub const ON: &str = "on";

    /// The entity holding the star of the Area, Topic or Note `id`.
    pub fn of(id: &str) -> String {
        format!("{PREFIX}{id}")
    }
}

/// What the place Favourites shows (obf-1208), as the Dart core's
/// `Favourites`: the starred Areas in the person's own order
/// ([`PersonSettings::areas_in_order_by`]); the starred Topics in the
/// order of their Areas there, by stored name within one Area and by id
/// within one name; the starred Notes newest capture first, by id within
/// one capture time.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Favourites {
    pub areas: Vec<Area>,
    pub topics: Vec<Topic>,
    pub notes: Vec<Note>,
}

impl Store {
    /// Whether the Area, Topic or Note `id` is starred.
    pub fn is_starred(&self, id: &str) -> Result<bool> {
        let value = self.own_current(&keys::of(id), keys::STARRED, &mut HashMap::new())?;
        Ok(value.as_deref() == Some(keys::ON))
    }

    /// The ids of everything starred, in id order, whether it still
    /// exists or not: read from the stars alone, never from every Note.
    pub fn starred_ids(&self) -> Result<BTreeSet<String>> {
        let mut own = HashMap::new();
        let mut out = BTreeSet::new();
        for entity in self.entities_with_prefix(keys::PREFIX)? {
            if self
                .own_current(&entity, keys::STARRED, &mut own)?
                .as_deref()
                == Some(keys::ON)
                && let Some(id) = entity.strip_prefix(keys::PREFIX)
            {
                out.insert(id.to_string());
            }
        }
        Ok(out)
    }

    /// Whether a star may be set on `id`, as the apps offer it: an Area,
    /// a Topic, or a Note neither in the trash nor merged, whatever the
    /// role in its Area.
    pub fn may_star(&self, id: &str) -> Result<bool> {
        let places = Places::new(self);
        if id.starts_with("area:") {
            return Ok(places.area_by_id(id)?.is_some());
        }
        if id.starts_with("topic:") {
            return Ok(places.topic_by_id(id)?.is_some());
        }
        if !id.starts_with("note:") {
            return Ok(false);
        }
        Ok(Notes::new(self)
            .by_id(id)?
            .is_some_and(|note| !note.is_trashed() && !note.is_merged()))
    }

    /// Stars the Area, Topic or Note `id`, or takes the star off, for all
    /// of the user's own Devices; the same again writes nothing. Taking
    /// it off is never refused; setting it is refused where
    /// [`Store::may_star`] says no.
    pub fn set_starred(&self, id: &str, starred: bool) -> Result<()> {
        if self.is_starred(id)? == starred {
            return Ok(());
        }
        if starred && !self.may_star(id)? {
            return Err(Error::Invalid(format!("not an Area, Topic or Note: {id}")));
        }
        self.append(
            &keys::of(id),
            keys::STARRED,
            starred.then_some(keys::ON),
            None,
        )
        .map(drop)
    }

    /// What the place Favourites shows, as [`Store::favourites_by`] by
    /// stored name.
    pub fn favourites(&self, closed: &HashSet<String>) -> Result<Favourites> {
        self.favourites_by(closed, |area| area.name.clone())
    }

    /// What the place Favourites shows ([`Favourites`]): only what is
    /// starred is read, so many Notes cost nothing. Left out: a Note in
    /// the trash or merged, a place that is gone and what no longer
    /// exists; the Topics and Notes of an Area of `closed`, the locked
    /// Areas not open now, as from every list (Area Locks), while such an
    /// Area itself stays, as in the Areas list. `shown` gives each Area
    /// the name the app shows, as for
    /// [`PersonSettings::areas_in_order_by`]. As the Dart core's
    /// `favourites`.
    pub fn favourites_by(
        &self,
        closed: &HashSet<String>,
        shown: impl Fn(&Area) -> String,
    ) -> Result<Favourites> {
        let starred = self.starred_ids()?;
        let places = Places::new(self);
        let placed = starred
            .iter()
            .any(|id| id.starts_with("area:") || id.starts_with("topic:"));
        let in_order = if placed {
            PersonSettings::new(self).areas_in_order_by(shown)?
        } else {
            Vec::new()
        };
        let rank: HashMap<&str, usize> = in_order
            .iter()
            .enumerate()
            .map(|(i, area)| (area.id.as_str(), i))
            .collect();
        let rank_of = |area: &str| rank.get(area).copied().unwrap_or(in_order.len());
        let mut topics = Vec::new();
        for id in starred.iter().filter(|id| id.starts_with("topic:")) {
            if let Some(topic) = places.topic_by_id(id)?
                && !closed.contains(&topic.area_id)
            {
                topics.push(topic);
            }
        }
        topics.sort_by(|a, b| {
            rank_of(a.area_id.as_str())
                .cmp(&rank_of(b.area_id.as_str()))
                .then_with(|| utf16_cmp(&a.name, &b.name))
                .then_with(|| utf16_cmp(&a.id, &b.id))
        });
        let note_ids: Vec<&str> = starred
            .iter()
            .filter(|id| id.starts_with("note:"))
            .map(String::as_str)
            .collect();
        let mut notes = Vec::new();
        if !note_ids.is_empty() {
            for note in Notes::new(self).by_ids(note_ids)?.into_values() {
                if note.is_trashed() || note.is_merged() {
                    continue;
                }
                let area = match &note.place {
                    Some(place) => Some(match places.topic_by_id(place)? {
                        Some(topic) => topic.area_id,
                        None => place.clone(),
                    }),
                    None => None,
                };
                if area.is_none_or(|a| !closed.contains(&a)) {
                    notes.push(note);
                }
            }
        }
        notes.sort_by(|a, b| {
            b.captured
                .cmp(&a.captured)
                .then_with(|| utf16_cmp(&a.id, &b.id))
        });
        let areas = in_order
            .iter()
            .filter(|area| starred.contains(&area.id))
            .cloned()
            .collect();
        Ok(Favourites {
            areas,
            topics,
            notes,
        })
    }
}

#[cfg(test)]
mod tests;
