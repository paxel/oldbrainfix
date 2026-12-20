//! Display-time translation of the Starter Set (Catlog's ADR 0005), as
//! the phone's `place_names.dart` does it: a planted Area or Topic shows
//! in the app's language while its stored name is still the canonical
//! English one. Once the user renamed it, or when the user made it, the
//! typed name shows, untranslated.

use std::collections::{HashMap, HashSet};

use oldbrainfix_core::places::{name_key, starter_name};
use oldbrainfix_core::{Area, Topic};

use crate::l10n::L10n;

pub fn area_name(t: &L10n, area: &Area) -> String {
    shown(t, area.starter.as_deref(), &area.name)
}

pub fn topic_name(t: &L10n, topic: &Topic) -> String {
    shown(t, topic.starter.as_deref(), &topic.name)
}

/// [`area_name`] for an Area known only by its Starter Set `slug` and
/// its stored `name`, as an Area offered from afar (#108).
pub fn offered_area_name(t: &L10n, slug: Option<&str>, name: &str) -> String {
    shown(t, slug, name)
}

/// The names [`area_name`] and [`topic_name`] show for `areas` and their
/// Topics, by id, where they are not the stored ones: what a search's
/// `+area:` and `+topic:` know them by too (obf-1360).
pub fn shown_place_names(t: &L10n, areas: &[(Area, Vec<Topic>)]) -> HashMap<String, String> {
    let mut out = HashMap::new();
    for (area, topics) in areas {
        let shown = area_name(t, area);
        if shown != area.name {
            out.insert(area.id.clone(), shown);
        }
        for topic in topics {
            let shown = topic_name(t, topic);
            if shown != topic.name {
                out.insert(topic.id.clone(), shown);
            }
        }
    }
    out
}

fn shown(t: &L10n, slug: Option<&str>, name: &str) -> String {
    let Some(slug) = slug else {
        return name.to_string();
    };
    if starter_name(slug) != Some(name) {
        return name.to_string();
    }
    translated(t, slug).unwrap_or(name).to_string()
}

fn translated(t: &L10n, slug: &str) -> Option<&'static str> {
    Some(match slug {
        "household" => t.starter_household(),
        "kitchen" => t.starter_kitchen(),
        "garden" => t.starter_garden(),
        "cleaning" => t.starter_cleaning(),
        "work" => t.starter_work(),
        "meetings" => t.starter_meetings(),
        "to-sort-out" => t.starter_to_sort_out(),
        "car" => t.starter_car(),
        "service" => t.starter_service(),
        "repairs" => t.starter_repairs(),
        "health" => t.starter_health(),
        "doctor" => t.starter_doctor(),
        "medication" => t.starter_medication(),
        _ => return None,
    })
}

/// The names a new or renamed Area or Topic cannot take (obf-1220), as
/// the phone's `TakenNames`: those of the other Areas, or of the other
/// Topics of its Area, as stored and as shown, compared as [`name_key`]
/// compares them. A starter's translated name counts, so "Haushalt" is
/// taken beside "Household" on a German desktop.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct TakenNames {
    taken: HashSet<String>,
    /// The keys that stay free: the renamed place's own names, even where
    /// a duplicate that arrived has them too, as the core leaves them.
    own: HashSet<String>,
    /// What the name field says under it when a name is taken.
    reason: &'static str,
}

impl TakenNames {
    /// For a new Area among `areas`, or a rename of the Area `own`.
    pub fn areas(t: &L10n, areas: &[Area], own: Option<&str>) -> TakenNames {
        let names = areas
            .iter()
            .map(|a| (a.id.as_str(), a.name.as_str(), area_name(t, a)));
        TakenNames::of(names, own, t.area_name_taken())
    }

    /// For a new Topic among `topics`, those of one Area, or a rename of
    /// the Topic `own`.
    pub fn topics(t: &L10n, topics: &[Topic], own: Option<&str>) -> TakenNames {
        let names = topics
            .iter()
            .map(|p| (p.id.as_str(), p.name.as_str(), topic_name(t, p)));
        TakenNames::of(names, own, t.topic_name_taken())
    }

    fn of<'a>(
        names: impl Iterator<Item = (&'a str, &'a str, String)>,
        own: Option<&str>,
        reason: &'static str,
    ) -> TakenNames {
        let mut taken = TakenNames {
            reason,
            ..TakenNames::default()
        };
        for (id, stored, shown) in names {
            let keys = [name_key(stored), name_key(&shown)];
            if Some(id) == own {
                taken.own.extend(keys);
            } else {
                taken.taken.extend(keys);
            }
        }
        taken
    }

    /// Takes `name` too: the core refused it, as a sync brought it in
    /// since the names were read.
    pub fn refuse(&mut self, name: &str) {
        self.taken.insert(name_key(name));
    }

    /// Why `name` cannot be taken; `None` while it can.
    pub fn reason(&self, name: &str) -> Option<&'static str> {
        let key = name_key(name);
        (!self.own.contains(&key) && self.taken.contains(&key)).then_some(self.reason)
    }
}

#[cfg(test)]
mod tests;
