//! Areas and Topics as the Dart core's `Places` reads and writes them:
//! exactly two levels.

use std::cmp::Ordering;
use std::collections::{BTreeMap, HashMap, HashSet};

use chrono::{DateTime, Utc};

use crate::area_emoji::area_emoji;
use crate::findings;
use crate::notes::{Notes, keys as note_keys};
use crate::routines::Routines;
use crate::store::{Store, utf16_cmp};
use crate::transcript_prompts::dart_trim;
use crate::{Error, Result};

/// Field keys of Areas and Topics.
pub mod keys {
    pub const TYPE: &str = "$type";
    pub const TYPE_AREA: &str = "area";
    pub const TYPE_TOPIC: &str = "topic";
    pub const NAME: &str = "name";
    /// The Starter Set slug a place was planted from.
    pub const STARTER: &str = "starter";
    /// An Area's colour as `RRGGBB` hex.
    pub const COLOUR: &str = "colour";
    /// An Area's or a Topic's icon, one of the core's `areaIcons`
    /// (obf-1156). A Topic has no colour of its own: its icon shows in
    /// its Area's.
    pub const ICON: &str = "icon";
    /// The Area a Topic lives in.
    pub const AREA: &str = "area";
}

/// The icons an Area or a Topic can carry, as keys every front end draws
/// its own way, by the theme the look page heads them with (obf-1156,
/// obf-1424): the Dart core's `areaIconGroups`. A key once offered stays,
/// so every stored look still reads; new ones join a theme.
pub const AREA_ICON_GROUPS: [(&str, &[&str]); 10] = [
    (
        "home",
        &[
            "home",
            "kitchen",
            "cleaning",
            "laundry",
            "bed",
            "repairs",
            "garden",
            "sofa",
            "chair",
            "bath",
            "shower",
            "toilet",
            "door",
            "window",
            "stairs",
            "heating",
            "water",
            "plug",
            "recycling",
            "tools",
            "painting",
            "ironing",
            "tv",
            "flats",
            "lock",
            "boxes",
        ],
    ),
    (
        "food",
        &[
            "food", "coffee", "cake", "pizza", "burger", "icecream", "bread", "egg", "wine",
            "beer", "soup", "grill", "cookie",
        ],
    ),
    (
        "health",
        &[
            "health",
            "doctor",
            "medication",
            "relax",
            "sport",
            "running",
            "cycling",
            "heartbeat",
            "vaccine",
            "wheelchair",
            "walking",
            "sleep",
            "eye",
            "ear",
            "plaster",
            "hands",
            "meditation",
        ],
    ),
    (
        "money",
        &[
            "money",
            "shopping",
            "bank",
            "receipt",
            "gift",
            "card",
            "cash",
            "wallet",
            "bag",
            "shop",
            "growth",
            "percent",
            "insurance",
            "contract",
            "diamond",
            "clothes",
            "ticket",
        ],
    ),
    (
        "people",
        &[
            "family",
            "kids",
            "meetings",
            "party",
            "phone",
            "mail",
            "person",
            "friends",
            "oldpeople",
            "pram",
            "chat",
            "call",
            "smile",
            "help",
            "church",
            "mosque",
            "synagogue",
            "temple",
            "globe",
        ],
    ),
    (
        "animals",
        &[
            "pets", "plants", "sun", "beetle", "bird", "rabbit", "fish", "tree", "grass", "leaf",
            "farm", "mountain", "sea", "snow", "cloud", "storm", "volcano",
        ],
    ),
    (
        "travel",
        &[
            "car",
            "travel",
            "bus",
            "train",
            "boat",
            "beach",
            "map",
            "hotel",
            "motorbike",
            "scooter",
            "lorry",
            "campervan",
            "rocket",
            "luggage",
            "rucksack",
            "compass",
            "pin",
            "signpost",
            "fuel",
            "parking",
            "anchor",
            "castle",
            "idcard",
            "lights",
        ],
    ),
    (
        "work",
        &[
            "work",
            "school",
            "computer",
            "book",
            "science",
            "idea",
            "code",
            "document",
            "event",
            "folder",
            "clip",
            "pencil",
            "calculator",
            "printer",
            "clock",
            "chart",
            "factory",
            "law",
            "microscope",
            "megaphone",
            "languages",
            "maths",
            "robot",
        ],
    ),
    (
        "hobby",
        &[
            "music",
            "photo",
            "movie",
            "games",
            "art",
            "crafts",
            "hiking",
            "football",
            "piano",
            "headphones",
            "microphone",
            "radio",
            "theatre",
            "museum",
            "puzzle",
            "dice",
            "scissors",
            "basketball",
            "tennis",
            "volleyball",
            "golf",
            "swimming",
            "sailing",
            "surfing",
            "skiing",
            "martialarts",
            "fishing",
            "nightout",
            "trophy",
            "racing",
        ],
    ),
    (
        "signs",
        &[
            "star",
            "flag",
            "bolt",
            "key",
            "brain",
            "bell",
            "warning",
            "question",
            "magic",
            "hourglass",
            "bookmark",
            "fire",
            "heartbroken",
            "award",
            "pushpin",
        ],
    ),
];

/// Whether `key` is one of [`AREA_ICON_GROUPS`].
pub fn is_area_icon(key: &str) -> bool {
    AREA_ICON_GROUPS
        .iter()
        .any(|(_, group)| group.contains(&key))
}

/// `icon` as it is stored: one of [`AREA_ICON_GROUPS`] or one emoji
/// ([`area_emoji`], obf-1426); anything else is refused.
fn stored_icon(icon: Option<&str>) -> Result<Option<String>> {
    match icon {
        Some(key) if !is_area_icon(key) => match area_emoji(key) {
            Some(emoji) => Ok(Some(emoji)),
            None => Err(Error::Invalid(format!(
                "neither an Area icon nor one emoji: {key}"
            ))),
        },
        kept => Ok(kept.map(str::to_string)),
    }
}

/// The start of the id of a help Area ([`crate::HelpNotes`]).
const HELP_AREA: &str = "area:help-";

/// Whether `id` is a help Area's (obf-1250): one person's or one of its
/// aliases ([`crate::HelpNotes`]), as the Dart core's `Places.isHelpArea`.
pub fn is_help_area(id: &str) -> bool {
    id.starts_with(HELP_AREA)
}

/// The id every Device plants the starter place `slug` of `ty` under.
pub fn starter_id(ty: &str, slug: &str) -> String {
    format!("{ty}:starter-{slug}")
}

/// The date of every planting, 2000-01-01: before anything a user does.
pub fn starter_date() -> DateTime<Utc> {
    DateTime::<Utc>::from_timestamp(946_684_800, 0).unwrap_or_default()
}

/// How far deleting an Area is, as `(moved, of)`: `moved` of the `of`
/// Notes inside it have gone where they go (obf-1093), told before the
/// first and after each, as the Dart core's `MoveProgress`.
pub type MoveProgress<'a> = &'a dyn Fn(usize, usize);

/// Whether a long job beside the window is to stop (obf-1078), asked
/// before each of its steps: deleting an Area before each Note, an Import
/// before each Note it writes. What was done before stays done.
pub type Stopping<'a> = &'a dyn Fn() -> bool;

/// Where a deleted place's Notes go.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum NotesGo {
    /// Back to Unsorted.
    Unsorted,
    /// Into the deleted Topic's Area.
    Area,
    /// Into the trash.
    Trash,
}

/// The top level Notes are filed under (CONTEXT.md).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Area {
    /// Entity id, `area:<id>`.
    pub id: String,
    /// The name as stored: typed by the user, or a starter's English name.
    pub name: String,
    /// The Starter Set slug, or `None` when the user made it.
    pub starter: Option<String>,
    pub colour: Option<String>,
    pub icon: Option<String>,
}

/// The second and last level, inside an Area (CONTEXT.md).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Topic {
    /// Entity id, `topic:<id>`.
    pub id: String,
    pub area_id: String,
    /// The name as stored: typed by the user, or a starter's English name.
    pub name: String,
    /// The Starter Set slug, or `None` when the user made it.
    pub starter: Option<String>,
    /// One of [`AREA_ICON_GROUPS`], drawn in its Area's colour (obf-1156).
    pub icon: Option<String>,
}

/// One Area or Topic of the Starter Set, by slug and canonical English
/// name.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct StarterPlace {
    pub slug: &'static str,
    pub name: &'static str,
}

/// The Starter Set: each Area with its Topics, as in the Dart core.
pub const STARTER_SET: [(StarterPlace, &[StarterPlace]); 4] = [
    (
        StarterPlace {
            slug: "household",
            name: "Household",
        },
        &[
            StarterPlace {
                slug: "kitchen",
                name: "Kitchen",
            },
            StarterPlace {
                slug: "garden",
                name: "Garden",
            },
            StarterPlace {
                slug: "cleaning",
                name: "Cleaning",
            },
        ],
    ),
    (
        StarterPlace {
            slug: "work",
            name: "Work",
        },
        &[
            StarterPlace {
                slug: "meetings",
                name: "Meetings",
            },
            StarterPlace {
                slug: "to-sort-out",
                name: "To sort out",
            },
        ],
    ),
    (
        StarterPlace {
            slug: "car",
            name: "Car",
        },
        &[
            StarterPlace {
                slug: "service",
                name: "Service",
            },
            StarterPlace {
                slug: "repairs",
                name: "Repairs",
            },
        ],
    ),
    (
        StarterPlace {
            slug: "health",
            name: "Health",
        },
        &[
            StarterPlace {
                slug: "doctor",
                name: "Doctor",
            },
            StarterPlace {
                slug: "medication",
                name: "Medication",
            },
        ],
    ),
];

/// The canonical English name of the Starter Set entry `slug`.
pub fn starter_name(slug: &str) -> Option<&'static str> {
    STARTER_SET
        .iter()
        .flat_map(|(area, topics)| std::iter::once(area).chain(topics.iter()))
        .find(|p| p.slug == slug)
        .map(|p| p.name)
}

/// `name` as the names of places compare (obf-1220): without the spaces
/// at its ends, in lower case ([`findings::lowered`]), so "Garden" and
/// "garden " are the same name, as the Dart core's `Places.nameKey`.
pub fn name_key(name: &str) -> String {
    findings::lowered(dart_trim(name))
}

/// Reading Areas and Topics.
pub struct Places<'a> {
    store: &'a Store,
}

impl<'a> Places<'a> {
    pub fn new(store: &'a Store) -> Places<'a> {
        Places { store }
    }

    /// Creates an Area named `name`; [`Error::NameTaken`] when another
    /// Area has that name (obf-1220).
    pub fn add_area(&self, name: &str) -> Result<Area> {
        let name = Self::name(name)?;
        self.refuse_taken(name, None, None)?;
        let id = self.store.batch(|| self.append_area(name, None))?;
        self.area_by_id(&id)?
            .ok_or_else(|| Error::Invalid("the new Area is gone".into()))
    }

    /// Creates a Topic named `name` inside the Area `area_id`. Only an
    /// Area holds Topics: there is no third level. [`Error::NameTaken`]
    /// when another Topic of that Area has that name (obf-1220).
    pub fn add_topic(&self, area_id: &str, name: &str) -> Result<Topic> {
        self.require_area(area_id)?;
        if !self.store.may_manage(Some(area_id))? {
            return Err(Error::Invalid(format!("not a Manager of {area_id}")));
        }
        let name = Self::name(name)?;
        self.refuse_taken(name, Some(area_id), None)?;
        let id = self
            .store
            .batch(|| self.append_topic(area_id, name, None))?;
        self.topic_by_id(&id)?
            .ok_or_else(|| Error::Invalid("the new Topic is gone".into()))
    }

    /// Renames the Area or Topic `id`; [`Error::NameTaken`] when another
    /// Area, or another Topic of its Area, has that name (obf-1220). Its
    /// own name, in any case, is always free: a duplicate that arrived
    /// stays as it is.
    pub fn rename(&self, id: &str, name: &str) -> Result<()> {
        let name = Self::name(name)?;
        let (area_id, held) = match self.area_by_id(id)? {
            Some(area) => (None, area.name),
            None => match self.topic_by_id(id)? {
                Some(topic) => (Some(topic.area_id), topic.name),
                None => return Err(Error::Invalid(format!("not an Area or Topic: {id}"))),
            },
        };
        if name_key(&held) != name_key(name) {
            self.refuse_taken(name, area_id.as_deref(), Some(id))?;
        }
        self.store
            .append(id, keys::NAME, Some(name), None)
            .map(drop)
    }

    /// `name` trimmed, or with " (2)", " (3)" and so on after it when an
    /// Area is called so already ([`name_key`]): the name of an Area the
    /// app makes itself on this Device (obf-1220), which is never
    /// refused. As the Dart core's `Places.freeAreaName`.
    pub fn free_area_name(&self, name: &str) -> Result<String> {
        let name = Self::name(name)?;
        let taken: HashSet<String> = self.areas()?.iter().map(|a| name_key(&a.name)).collect();
        if !taken.contains(&name_key(name)) {
            return Ok(name.to_string());
        }
        let mut n: usize = 2;
        loop {
            let candidate = format!("{name} ({n})");
            if !taken.contains(&name_key(&candidate)) {
                return Ok(candidate);
            }
            n = n.saturating_add(1);
        }
    }

    /// [`Error::NameTaken`] when an Area other than `except` has `name`,
    /// or, given `area_id`, a Topic of that Area other than `except`.
    /// Only places that exist count; what arrived from elsewhere is never
    /// checked here.
    fn refuse_taken(&self, name: &str, area_id: Option<&str>, except: Option<&str>) -> Result<()> {
        let key = name_key(name);
        let held: Vec<(String, String)> = match area_id {
            None => self.areas()?.into_iter().map(|a| (a.id, a.name)).collect(),
            Some(area_id) => self
                .topics(area_id)?
                .into_iter()
                .map(|t| (t.id, t.name))
                .collect(),
        };
        match held
            .into_iter()
            .find(|(id, name)| Some(id.as_str()) != except && name_key(name) == key)
        {
            Some((id, _)) => Err(Error::NameTaken(id)),
            None => Ok(()),
        }
    }

    /// Sets or clears the colour (`RRGGBB`) of the Area `area_id`.
    pub fn set_colour(&self, area_id: &str, colour: Option<&str>) -> Result<()> {
        self.require_area(area_id)?;
        self.store
            .append(area_id, keys::COLOUR, colour, None)
            .map(drop)
    }

    /// Sets or clears the icon of the Area `area_id`, one of
    /// [`AREA_ICON_GROUPS`] or one emoji ([`area_emoji`], obf-1426).
    pub fn set_icon(&self, area_id: &str, icon: Option<&str>) -> Result<()> {
        self.require_area(area_id)?;
        let icon = stored_icon(icon)?;
        self.store
            .append(area_id, keys::ICON, icon.as_deref(), None)
            .map(drop)
    }

    /// Sets or clears the icon of the Topic `topic_id`, one of
    /// [`AREA_ICON_GROUPS`] (obf-1156) or one emoji, stored as an Area's:
    /// an older app keeps it, as it writes only the fields it changes.
    pub fn set_topic_icon(&self, topic_id: &str, icon: Option<&str>) -> Result<()> {
        if self.topic_by_id(topic_id)?.is_none() {
            return Err(Error::Invalid(format!("not a Topic: {topic_id}")));
        }
        let icon = stored_icon(icon)?;
        self.store
            .append(topic_id, keys::ICON, icon.as_deref(), None)
            .map(drop)
    }

    /// How many Notes sit in `id`; for an Area, its Topics' Notes count
    /// too. Told from their fields, without making a Note (obf-1093).
    pub fn notes_inside(&self, id: &str) -> Result<usize> {
        Notes::new(self.store).count_inside(id)
    }

    /// Deletes the Topic `topic_id`; its Notes go where `notes_go` says.
    pub fn delete_topic(&self, topic_id: &str, notes_go: NotesGo) -> Result<()> {
        let topic = self
            .topic_by_id(topic_id)?
            .ok_or_else(|| Error::Invalid(format!("not a Topic: {topic_id}")))?;
        self.store.batch(|| {
            let to = Some(topic.area_id.as_str());
            self.move_notes(topic_id, notes_go, to, (&|_, _| (), &|| false))?;
            self.store.append(topic_id, keys::TYPE, None, None)?;
            Ok(())
        })
    }

    /// Deletes the Area `area_id` with its Topics; their Notes go where
    /// `notes_go` says: back to Unsorted or into the trash. As
    /// [`Places::delete_area_reporting`], hearing nothing.
    pub fn delete_area(&self, area_id: &str, notes_go: NotesGo) -> Result<()> {
        self.delete_area_reporting(area_id, notes_go, &|_, _| ())
    }

    /// Deletes the Area `area_id` with its Topics; their Notes go where
    /// `notes_go` says: back to Unsorted or into the trash. Each Note goes
    /// in a transaction of its own, then the Area with its Topics in one
    /// more (obf-1093), so another connection to the database, such as the
    /// window's while this runs beside it, waits at most for one Note;
    /// `progress` hears how many have gone.
    pub fn delete_area_reporting(
        &self,
        area_id: &str,
        notes_go: NotesGo,
        progress: MoveProgress<'_>,
    ) -> Result<()> {
        self.delete_area_stopping(area_id, notes_go, progress, &|| false)
            .map(drop)
    }

    /// As [`Places::delete_area_reporting`], asking `stop` before each
    /// Note (obf-1078): once it says so, the Notes gone stay where they
    /// went, the others and the Area with its Topics stay, and it answers
    /// `false`; `true` once the Area is deleted.
    pub fn delete_area_stopping(
        &self,
        area_id: &str,
        notes_go: NotesGo,
        progress: MoveProgress<'_>,
        stop: Stopping<'_>,
    ) -> Result<bool> {
        self.require_area(area_id)?;
        if notes_go == NotesGo::Area {
            return Err(Error::Invalid("an Area has no Area".into()));
        }
        if !self.move_notes(area_id, notes_go, None, (progress, stop))? {
            return Ok(false);
        }
        self.store.batch(|| {
            for topic in self.topics(area_id)? {
                self.store.append(&topic.id, keys::TYPE, None, None)?;
            }
            self.store.append(area_id, keys::TYPE, None, None)?;
            Ok(())
        })?;
        Ok(true)
    }

    /// Whether the Area or Topic `from` may be merged into `into`
    /// ([`Places::merge_place`], obf-1221): two Areas, or two Topics of
    /// one Area, of one name ([`name_key`]); this Device a Manager of
    /// their Areas ([`Store::may_manage`]); two Areas shared alike
    /// ([`Places::same_sharing`]); and no Legacy space. An Area Lock is
    /// the apps' to ask, as Grooming's `locked` says. As the Dart core's
    /// `mayMerge`.
    pub fn may_merge(&self, from: &str, into: &str) -> Result<bool> {
        let s = self.store;
        if from == into || s.is_legacy_space()? {
            return Ok(false);
        }
        if let (Some(a), Some(b)) = (self.area_by_id(from)?, self.area_by_id(into)?) {
            return Ok(name_key(&a.name) == name_key(&b.name) && self.may_join(&a.id, &b.id)?);
        }
        if let (Some(a), Some(b)) = (self.topic_by_id(from)?, self.topic_by_id(into)?) {
            return Ok(a.area_id == b.area_id
                && name_key(&a.name) == name_key(&b.name)
                && s.may_manage(Some(&a.area_id))?);
        }
        Ok(false)
    }

    /// Whether the Areas `a` and `b` may become one, whatever their
    /// names (obf-1221, obf-1222): this Device a Manager of both and both
    /// shared alike ([`Places::same_sharing`]). As the Dart core's
    /// `mayJoin`.
    pub(crate) fn may_join(&self, a: &str, b: &str) -> Result<bool> {
        let s = self.store;
        Ok(s.may_manage(Some(a))? && s.may_manage(Some(b))? && self.same_sharing(a, b)?)
    }

    /// Whether the Areas `a` and `b` are shared alike (obf-1221): both
    /// with nobody, or both with the same Devices, each holding the same
    /// grant, the person and the role, and none of them a grant that
    /// needs a newer version of the app ([`crate::shared::Grant::newer`]).
    /// What a Note moved from one to the other allows anyone then stays
    /// as it was. As the Dart core's `sameSharing`.
    pub fn same_sharing(&self, a: &str, b: &str) -> Result<bool> {
        let shared = self.store.is_shared(a)?;
        if shared != self.store.is_shared(b)? {
            return Ok(false);
        }
        if !shared {
            return Ok(true);
        }
        let held = |area: &str| -> Result<Option<BTreeMap<String, String>>> {
            let Some(grants) = self.store.grants_of(area)? else {
                return Ok(None);
            };
            let mut out = BTreeMap::new();
            for device in grants.devices() {
                let Some(grant) = grants.grant_of(&device) else {
                    continue;
                };
                let Some(value) = grant.encode() else {
                    return Ok(None);
                };
                out.insert(device, value);
            }
            Ok(Some(out))
        };
        Ok(match (held(a)?, held(b)?) {
            (Some(x), Some(y)) => x == y,
            _ => false,
        })
    }

    /// Merges the Area or Topic `from` into `into` (obf-1221), in one
    /// batch, where [`Places::may_merge`] allows it. Every Note filed in
    /// `from`, those in the trash and merged ones too, is filed into
    /// `into`. Of two Areas, each Topic of `from` goes into `into`, the
    /// first written first, or merges into a Topic of `into` of its name
    /// ([`name_key`]), the first written of them, as a Topic merges; and
    /// `into` is Hidden from AI afterwards when `from` was. Last, `from`
    /// is deleted, as Delete does. `into` keeps its name, colour and
    /// icon; a star or a place in the person's order of what is gone
    /// reads as nothing, as after Delete. As the Dart core's
    /// `mergePlace`.
    pub fn merge_place(&self, from: &str, into: &str) -> Result<()> {
        for id in [from, into] {
            if !self.is_place(id)? {
                return Err(Error::Invalid(format!("not an Area or Topic: {id}")));
            }
        }
        if !self.may_merge(from, into)? {
            return Err(Error::Invalid(format!(
                "{from} may not be merged into {into}"
            )));
        }
        self.store.batch(|| {
            if self.area_by_id(from)?.is_none() {
                return self.merge_topic(from, into);
            }
            self.join_area(from, into)
        })
    }

    /// The writes of [`Places::merge_place`] for the Area `from` merged
    /// into the Area `into`, in one batch and without its checks: also
    /// for the help Areas of one person (obf-1222,
    /// [`crate::HelpNotes::join_aliases`]), which may carry two names. As
    /// the Dart core's `joinArea`.
    pub(crate) fn join_area(&self, from: &str, into: &str) -> Result<()> {
        let s = self.store;
        s.batch(|| {
            let kept: HashMap<String, String> = self
                .topics(into)?
                .into_iter()
                .map(|t| (t.id, t.name))
                .collect();
            let mut named: HashMap<String, String> = HashMap::new();
            for id in self.by_age(kept.keys().map(String::as_str))? {
                let key = name_key(kept.get(&id).map_or("", String::as_str));
                named.entry(key).or_insert(id);
            }
            let moving: HashMap<String, String> = self
                .topics(from)?
                .into_iter()
                .map(|t| (t.id, t.name))
                .collect();
            for id in self.by_age(moving.keys().map(String::as_str))? {
                let key = name_key(moving.get(&id).map_or("", String::as_str));
                match named.get(&key) {
                    Some(same) => self.merge_topic(&id, same)?,
                    None => {
                        s.append(&id, keys::AREA, Some(into), None)?;
                        named.insert(key, id);
                    }
                }
            }
            self.refile(from, into)?;
            if s.is_marked_hidden_from_ai(from)?
                && !s.is_marked_hidden_from_ai(into)?
                && s.may_hide_from_ai(into)?
            {
                s.set_hidden_from_ai(into, true)?;
            }
            s.append(from, keys::TYPE, None, None)?;
            Ok(())
        })
    }

    /// `ids` of Areas and Topics in the order a merge keeps them
    /// (obf-1221): a help Area first ([`crate::HelpNotes`], whose Notes
    /// go to it by its id), then by when each was first written
    /// ([`Places::first_written`]), those the log does not date last, by
    /// id among equals. As the Dart core's `byAge`.
    pub fn by_age<'s>(&self, ids: impl IntoIterator<Item = &'s str>) -> Result<Vec<String>> {
        let mut dated = Vec::new();
        for id in ids {
            dated.push((id.to_string(), self.first_written(id)?));
        }
        dated.sort_by(|a, b| {
            let help = |id: &str| if id.starts_with(HELP_AREA) { 0 } else { 1 };
            help(&a.0)
                .cmp(&help(&b.0))
                .then_with(|| match (a.1, b.1) {
                    (Some(x), Some(y)) => x.cmp(&y),
                    (None, None) => Ordering::Equal,
                    (None, Some(_)) => Ordering::Greater,
                    (Some(_), None) => Ordering::Less,
                })
                .then_with(|| utf16_cmp(&a.0, &b.0))
        });
        Ok(dated.into_iter().map(|(id, _)| id).collect())
    }

    /// When the Area or Topic `id` was first written: the earliest date
    /// of its `$type` as an Area or a Topic in the log; `None` when the
    /// log has none, as for one that only waits as a Pending Change. As
    /// the Dart core's `firstWritten`.
    pub fn first_written(&self, id: &str) -> Result<Option<DateTime<Utc>>> {
        Ok(self
            .store
            .logged_history(id)?
            .into_iter()
            .filter(|e| {
                e.field == keys::TYPE
                    && matches!(
                        e.value.as_deref(),
                        Some(keys::TYPE_AREA) | Some(keys::TYPE_TOPIC)
                    )
            })
            .map(|e| e.date_at)
            .min())
    }

    /// Merges the Topic `from` into the Topic `into`, inside a batch: its
    /// Notes are filed into `into`, then it is deleted.
    fn merge_topic(&self, from: &str, into: &str) -> Result<()> {
        self.refile(from, into)?;
        self.store.append(from, keys::TYPE, None, None).map(drop)
    }

    /// Files every Note whose place is `place` now into `to`, those in
    /// the trash and merged ones too, so none comes back into a place
    /// that is gone; by id. Also for Notes still filed in a help Area
    /// that is gone (obf-1222, [`crate::HelpNotes::join_aliases`]).
    pub(crate) fn refile(&self, place: &str, to: &str) -> Result<()> {
        let mut ever: Vec<String> = self
            .store
            .ever_with(note_keys::PLACE, place)?
            .into_iter()
            .collect();
        ever.sort_by(|a, b| utf16_cmp(a, b));
        let fields = self
            .store
            .current_fields_of(ever.iter().map(String::as_str))?;
        for id in &ever {
            let Some(held) = fields.get(id) else {
                continue;
            };
            if held.get(note_keys::TYPE) != Some(note_keys::TYPE_NOTE)
                || held.get(note_keys::PLACE) != Some(place)
            {
                continue;
            }
            self.store.append(id, note_keys::PLACE, Some(to), None)?;
        }
        Ok(())
    }

    /// Plants the Starter Set entries whose slugs are in `picked`. A
    /// Topic is planted only together with its Area.
    ///
    /// Every Device plants a starter Area or Topic under the same id
    /// ([`starter_id`]) and dated [`starter_date`], as the Dart core does:
    /// two Devices that both planted it hold one place after a sync, and
    /// whatever the user did to it is dated later and wins.
    pub fn plant_starter_set(&self, picked: &[&str]) -> Result<()> {
        self.store.batch(|| {
            for (area, topics) in STARTER_SET {
                if !picked.contains(&area.slug) {
                    continue;
                }
                let area_id = starter_id(keys::TYPE_AREA, area.slug);
                self.plant(&area_id, keys::TYPE_AREA, area.name, area.slug)?;
                for topic in topics {
                    if !picked.contains(&topic.slug) {
                        continue;
                    }
                    let topic_id = starter_id(keys::TYPE_TOPIC, topic.slug);
                    if self.plant(&topic_id, keys::TYPE_TOPIC, topic.name, topic.slug)? {
                        self.store.append(
                            &topic_id,
                            keys::AREA,
                            Some(&area_id),
                            Some(starter_date()),
                        )?;
                    }
                }
            }
            Ok(())
        })
    }

    /// Writes the starter place `id` unless it is held already; returns
    /// whether it wrote it.
    fn plant(&self, id: &str, ty: &str, name: &str, slug: &str) -> Result<bool> {
        if !self.store.history(id)?.is_empty() {
            return Ok(false);
        }
        let date = Some(starter_date());
        self.store.append(id, keys::TYPE, Some(ty), date)?;
        self.store.append(id, keys::NAME, Some(name), date)?;
        self.store.append(id, keys::STARTER, Some(slug), date)?;
        Ok(true)
    }

    /// Sends the Notes inside `id` where `notes_go` says, each Note in a
    /// transaction of its own unless a batch holds them all; `area_id` is
    /// where [`NotesGo::Area`] leads. `progress` hears how many have gone.
    fn move_notes(
        &self,
        id: &str,
        notes_go: NotesGo,
        area_id: Option<&str>,
        (progress, stop): (MoveProgress<'_>, Stopping<'_>),
    ) -> Result<bool> {
        let notes = Notes::new(self.store).inside(id)?;
        if notes_go == NotesGo::Trash {
            // With their Routines and Reminders, as every deletion (#262),
            // those read once for all of them (obf-1093).
            return Routines::new(self.store).trash_notes_stopping(&notes, progress, stop);
        }
        progress(0, notes.len());
        for (i, note) in notes.iter().enumerate() {
            if stop() {
                return Ok(false);
            }
            self.store.batch(|| {
                if notes_go == NotesGo::Area {
                    return self
                        .store
                        .append(&note.id, note_keys::PLACE, area_id, None)
                        .map(drop);
                }
                // Back to Unsorted, even when it spawned a Routine
                // (CONTEXT.md).
                self.store.append(&note.id, note_keys::PLACE, None, None)?;
                if note.spawned {
                    self.store
                        .append(&note.id, note_keys::SPAWNED, None, None)?;
                }
                Ok(())
            })?;
            progress(i.saturating_add(1), notes.len());
        }
        Ok(true)
    }

    // The writes behind add_area and add_topic, for use inside one batch.
    fn append_area(&self, name: &str, starter: Option<&str>) -> Result<String> {
        let id = format!("area:{}", self.store.new_id()?);
        self.store
            .append(&id, keys::TYPE, Some(keys::TYPE_AREA), None)?;
        self.store.append(&id, keys::NAME, Some(name), None)?;
        if let Some(starter) = starter {
            self.store.append(&id, keys::STARTER, Some(starter), None)?;
        }
        Ok(id)
    }

    fn append_topic(&self, area_id: &str, name: &str, starter: Option<&str>) -> Result<String> {
        let id = format!("topic:{}", self.store.new_id()?);
        self.store
            .append(&id, keys::TYPE, Some(keys::TYPE_TOPIC), None)?;
        self.store.append(&id, keys::AREA, Some(area_id), None)?;
        self.store.append(&id, keys::NAME, Some(name), None)?;
        if let Some(starter) = starter {
            self.store.append(&id, keys::STARTER, Some(starter), None)?;
        }
        Ok(id)
    }

    fn require_area(&self, id: &str) -> Result<()> {
        match self.area_by_id(id)? {
            Some(_) => Ok(()),
            None => Err(Error::Invalid(format!("not an Area: {id}"))),
        }
    }

    /// `name` trimmed; an error when nothing is left.
    fn name(name: &str) -> Result<&str> {
        let trimmed = name.trim();
        if trimmed.is_empty() {
            return Err(Error::Invalid("the name must not be empty".into()));
        }
        Ok(trimmed)
    }

    /// The Area `id`, or `None` when there is none.
    pub fn area_by_id(&self, id: &str) -> Result<Option<Area>> {
        let fields = self.store.current_fields(id)?;
        if fields.get(keys::TYPE) != Some(keys::TYPE_AREA) {
            return Ok(None);
        }
        let owned = |k| fields.get(k).map(str::to_string);
        Ok(Some(Area {
            id: id.to_string(),
            name: owned(keys::NAME).unwrap_or_default(),
            starter: owned(keys::STARTER),
            colour: owned(keys::COLOUR),
            icon: owned(keys::ICON),
        }))
    }

    /// The Topic `id`, or `None` when there is none or its Area is gone.
    pub fn topic_by_id(&self, id: &str) -> Result<Option<Topic>> {
        let fields = self.store.current_fields(id)?;
        if fields.get(keys::TYPE) != Some(keys::TYPE_TOPIC) {
            return Ok(None);
        }
        let Some(area_id) = fields.get(keys::AREA) else {
            return Ok(None);
        };
        if self.area_by_id(area_id)?.is_none() {
            return Ok(None);
        }
        Ok(Some(Topic {
            id: id.to_string(),
            area_id: area_id.to_string(),
            name: fields.get(keys::NAME).unwrap_or_default().to_string(),
            starter: fields.get(keys::STARTER).map(str::to_string),
            icon: fields.get(keys::ICON).map(str::to_string),
        }))
    }

    /// Every Area, by stored name.
    pub fn areas(&self) -> Result<Vec<Area>> {
        let mut areas = Vec::new();
        for id in self.store.entities_of_type(keys::TYPE_AREA)? {
            areas.extend(self.area_by_id(&id)?);
        }
        areas.sort_by(|a, b| utf16_cmp(&a.name, &b.name));
        Ok(areas)
    }

    /// The Topics of the Area `area_id`, by stored name.
    pub fn topics(&self, area_id: &str) -> Result<Vec<Topic>> {
        // None while the Area is gone ([`Places::topic_by_id`]); every
        // Topic's fields read at once, not one by one (obf-1069), in the
        // order [`Store::entities_of_type`] lists them.
        if self.area_by_id(area_id)?.is_none() {
            return Ok(Vec::new());
        }
        let ever = self.store.ever_of_type(keys::TYPE_TOPIC)?;
        let fields = self
            .store
            .current_fields_of(ever.iter().map(String::as_str))?;
        let mut topics = Vec::new();
        for id in ever {
            let Some(held) = fields.get(&id) else {
                continue;
            };
            if held.get(keys::TYPE) == Some(keys::TYPE_TOPIC)
                && held.get(keys::AREA) == Some(area_id)
            {
                topics.push(Topic {
                    id: id.clone(),
                    area_id: area_id.to_string(),
                    name: held.get(keys::NAME).unwrap_or_default().to_string(),
                    starter: held.get(keys::STARTER).map(str::to_string),
                    icon: held.get(keys::ICON).map(str::to_string),
                });
            }
        }
        topics.sort_by(|a, b| utf16_cmp(&a.name, &b.name));
        Ok(topics)
    }

    /// Whether `id` is an Area or a Topic that exists.
    pub fn is_place(&self, id: &str) -> Result<bool> {
        Ok(self.area_by_id(id)?.is_some() || self.topic_by_id(id)?.is_some())
    }

    /// Every Area and Topic that exists, by id: those
    /// [`Places::is_place`] holds for, read at once for a list of many
    /// Notes (obf-1069), as the Dart core's `ids`.
    pub fn ids(&self) -> Result<HashSet<String>> {
        let mut ids: HashSet<String> = self
            .store
            .current_fields_of_type(keys::TYPE_AREA)?
            .into_keys()
            .collect();
        let topics: Vec<String> = self
            .store
            .current_fields_of_type(keys::TYPE_TOPIC)?
            .into_iter()
            .filter(|(_, fields)| fields.get(keys::AREA).is_some_and(|a| ids.contains(a)))
            .map(|(id, _)| id)
            .collect();
        ids.extend(topics);
        Ok(ids)
    }
}

#[cfg(test)]
mod merge_tests;
#[cfg(test)]
mod name_tests;
#[cfg(test)]
mod tests;
