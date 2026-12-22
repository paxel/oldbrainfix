//! The Relations between Notes (obf-1237, ADR 0072), under the keys and
//! in the forms the Dart core's `relations.dart` uses. A Note holds its
//! Relations as fields of its own, as AXT's relations of a record; both
//! Notes show each one. Read from the log and kept until it changes. A
//! Relation is shown only while both of its Notes are neither in the
//! trash nor merged and this reader may see them: a Note of a Shared
//! Area it is no member of is none this store reads (ADR 0013), one
//! Hidden from AI none for the AI, and one filed into an Area of
//! `closed`, the locked Areas not open now, is left out, as from every
//! list (Area Locks).

use std::cmp::Ordering;
use std::collections::{BTreeSet, HashMap, HashSet};

use serde_json::Value;

use crate::notes::{Note, Notes, keys as note_keys};
use crate::places::Places;
use crate::store::{Store, utf16_cmp};
use crate::{Error, Result};

/// Where the Relations of a Note lie in the log.
pub mod keys {
    /// One field per Relation on the Note that holds it,
    /// `relation:<relation id>`, as AXT's relations of a record (AXT
    /// `spec/fields.md`, section 11): JSON of its [`KIND`], its [`NOTE`]
    /// and its [`TARGET`], keys sorted; null once it was removed. A field
    /// of the Note, so it syncs and is judged as any edit of it
    /// (ADR 0013).
    pub const PREFIX: &str = "relation:";
    /// The kind, a name in a namespace as AXT writes it
    /// ([`super::kinds`]).
    pub const KIND: &str = "kind";
    /// The free text about the Relation; empty for none.
    pub const NOTE: &str = "note";
    /// The id of the Note it points at, `note:<id>`.
    pub const TARGET: &str = "target";
    /// The most bytes of a Relation's note and of its kind, and the most
    /// Relations one Note holds, as AXT's limits
    /// (`fields.relation_note`, `fields.relation_name`,
    /// `fields.relations`).
    pub const MAX_NOTE_BYTES: usize = 4096;
    pub const MAX_KIND_BYTES: usize = 256;
    pub const MAX_PER_NOTE: usize = 256;
    /// The order of a Note's parts as one document shows them (obf-1238,
    /// ADR 0073), on the Note they are part of: their Note ids joined by
    /// `,`, as a Session's pool; null for none. A field of that Note, so
    /// it syncs and is judged as any edit of it. Not under [`PREFIX`]: it
    /// is no Relation.
    pub const PARTS_ORDER: &str = "parts:order";

    /// The field of the Relation `relation_id`.
    pub fn of(relation_id: &str) -> String {
        format!("{PREFIX}{relation_id}")
    }
}

/// The kinds of Relations the app makes (obf-1237, Q23), each read from
/// the Note that holds it to the Note it points at. A kind from another
/// app that the app does not know is kept and shown by its name.
pub mod kinds {
    /// The two are related; AXT's own kind. The same both ways.
    pub const RELATED: &str = "axt.related";
    /// The holder is part of the target, which has it as a part.
    pub const PART_OF: &str = "oldbrainfix.part_of";
    /// The holder is about the target, which is written about in it.
    pub const ABOUT: &str = "oldbrainfix.about";
    /// The holder met the target; the same both ways.
    pub const MET: &str = "oldbrainfix.met";
    /// The holder follows the target, which is followed by it.
    pub const FOLLOWS: &str = "oldbrainfix.follows";
    /// The holder, a Person, holds the target, a bank account kept as an
    /// Account, which is held by it (obf-1363, ADR 0092).
    pub const HOLDS: &str = "oldbrainfix.holds";
    /// The kinds the app makes, in the order it offers and shows them.
    pub const ALL: [&str; 6] = [RELATED, PART_OF, ABOUT, MET, FOLLOWS, HOLDS];

    /// Whether `kind` is a name AXT takes as a Relation's kind: names of
    /// ASCII letters, digits and `_`, each starting with a letter or `_`,
    /// at least two joined by `.`, at most [`super::keys::MAX_KIND_BYTES`].
    pub fn is_name(kind: &str) -> bool {
        kind.len() <= super::keys::MAX_KIND_BYTES
            && kind.contains('.')
            && kind.split('.').all(|part| {
                let mut bytes = part.bytes();
                bytes
                    .next()
                    .is_some_and(|b| b.is_ascii_alphabetic() || b == b'_')
                    && bytes.all(|b| b.is_ascii_alphanumeric() || b == b'_')
            })
    }
}

/// A Relation as the log holds it: `holder` points at `target` as
/// `kind`, with `note`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Relation {
    /// The Relation's own id, without [`keys::PREFIX`].
    pub id: String,
    pub holder: String,
    pub target: String,
    pub kind: String,
    pub note: String,
}

impl Relation {
    /// The value of its field ([`keys::PREFIX`]).
    pub fn value(kind: &str, target: &str, note: &str) -> String {
        let mut out = serde_json::Map::new();
        out.insert(keys::KIND.into(), kind.into());
        out.insert(keys::NOTE.into(), note.into());
        out.insert(keys::TARGET.into(), target.into());
        Value::Object(out).to_string()
    }

    /// The Relation `id` held by `holder` as `value` stores it, or `None`
    /// for a value that is none: not a JSON object, or without a kind or
    /// a target naming a Note. Keys it does not know are ignored; a note
    /// that is no text reads as none.
    pub fn read(holder: &str, id: &str, value: Option<&str>) -> Option<Relation> {
        let json: Value = serde_json::from_str(value?).ok()?;
        let object = json.as_object()?;
        let kind = object.get(keys::KIND)?.as_str()?;
        let target = object.get(keys::TARGET)?.as_str()?;
        if kind.is_empty() || !target.starts_with("note:") || target == holder {
            return None;
        }
        let note = object.get(keys::NOTE).and_then(Value::as_str).unwrap_or("");
        Some(Relation {
            id: id.to_string(),
            holder: holder.to_string(),
            target: target.to_string(),
            kind: kind.to_string(),
            note: note.to_string(),
        })
    }
}

/// A Relation as one of its Notes shows it: `outgoing` when that Note
/// holds it, so it reads the kind's way from the holder, else the other
/// way; `other` is the Note at its other end.
#[derive(Debug, Clone)]
pub struct ShownRelation {
    pub relation: Relation,
    pub outgoing: bool,
    pub other: Note,
}

/// Every Relation of the log by the Note holding it and by the Note it
/// points at, each list by the Relation's id.
#[derive(Default)]
struct Index {
    held: HashMap<String, Vec<Relation>>,
    pointing: HashMap<String, Vec<Relation>>,
}

pub struct Relations<'a> {
    store: &'a Store,
}

impl<'a> Relations<'a> {
    pub fn new(store: &'a Store) -> Relations<'a> {
        Relations { store }
    }

    /// The Relations of the Note `note_id` as it shows them: by the kind,
    /// those the app makes in the order of [`kinds::ALL`], any other after
    /// them by its name; within one kind those it holds first, then the
    /// other Note's capture, newest first, then the Relation's id and its
    /// holder's. Empty for a Note in the trash, merged, or none this
    /// reader sees.
    pub fn of(&self, note_id: &str, closed: &HashSet<String>) -> Result<Vec<ShownRelation>> {
        let notes = Notes::new(self.store);
        match notes.by_id(note_id)? {
            Some(note) if !note.is_trashed() && !note.is_merged() => {}
            _ => return Ok(Vec::new()),
        }
        let index = self.index()?;
        let mut found: Vec<(&Relation, bool)> = Vec::new();
        if let Some(held) = index.held.get(note_id) {
            found.extend(held.iter().map(|r| (r, true)));
        }
        if let Some(pointing) = index.pointing.get(note_id) {
            found.extend(pointing.iter().map(|r| (r, false)));
        }
        if found.is_empty() {
            return Ok(Vec::new());
        }
        let others = notes.by_ids(found.iter().map(|(r, outgoing)| {
            if *outgoing {
                r.target.as_str()
            } else {
                r.holder.as_str()
            }
        }))?;
        let places = Places::new(self.store);
        let mut out = Vec::new();
        for (r, outgoing) in found {
            let other_id = if outgoing { &r.target } else { &r.holder };
            let Some(other) = others.get(other_id) else {
                continue;
            };
            if other.is_trashed() || other.is_merged() {
                continue;
            }
            if let Some(place) = &other.place {
                let area = match places.topic_by_id(place)? {
                    Some(topic) => topic.area_id,
                    None => place.clone(),
                };
                if closed.contains(&area) {
                    continue;
                }
            }
            out.push(ShownRelation {
                relation: r.clone(),
                outgoing,
                other: other.clone(),
            });
        }
        out.sort_by(|a, b| {
            kind_rank(&a.relation.kind, &b.relation.kind)
                .then_with(|| b.outgoing.cmp(&a.outgoing))
                .then_with(|| b.other.captured.cmp(&a.other.captured))
                .then_with(|| utf16_cmp(&a.relation.id, &b.relation.id))
                .then_with(|| utf16_cmp(&a.relation.holder, &b.relation.holder))
        });
        Ok(out)
    }

    /// The parts of the Note `note_id` as one document shows them under
    /// it (obf-1238, ADR 0073): the Notes holding a Relation
    /// [`kinds::PART_OF`] to it that [`Relations::of`] shows, each once,
    /// by its Relation of the lowest id. Those [`keys::PARTS_ORDER`]
    /// names come first in its order, the others after them by their
    /// capture, oldest first, then their id.
    pub fn parts_of(&self, note_id: &str, closed: &HashSet<String>) -> Result<Vec<ShownRelation>> {
        let mut seen = HashSet::new();
        let mut parts: Vec<ShownRelation> = self
            .of(note_id, closed)?
            .into_iter()
            .filter(|r| {
                !r.outgoing && r.relation.kind == kinds::PART_OF && seen.insert(r.other.id.clone())
            })
            .collect();
        if parts.len() < 2 {
            return Ok(parts);
        }
        let mut rank: HashMap<String, usize> = HashMap::new();
        for id in self.parts_order_of(note_id)? {
            let next = rank.len();
            rank.entry(id).or_insert(next);
        }
        parts.sort_by(
            |a, b| match (rank.get(&a.other.id), rank.get(&b.other.id)) {
                (Some(ra), Some(rb)) => ra.cmp(rb),
                (Some(_), None) => Ordering::Less,
                (None, Some(_)) => Ordering::Greater,
                (None, None) => a
                    .other
                    .captured
                    .cmp(&b.other.captured)
                    .then_with(|| utf16_cmp(&a.other.id, &b.other.id)),
            },
        );
        Ok(parts)
    }

    /// The Relations of the Note `note_id` that [`Relations::of`] shows
    /// apart from its parts ([`Relations::parts_of`]): what its "Related"
    /// row lists (obf-1238).
    pub fn related_of(
        &self,
        note_id: &str,
        closed: &HashSet<String>,
    ) -> Result<Vec<ShownRelation>> {
        Ok(self
            .of(note_id, closed)?
            .into_iter()
            .filter(|r| r.outgoing || r.relation.kind != kinds::PART_OF)
            .collect())
    }

    /// The Note ids [`keys::PARTS_ORDER`] of the Note `note_id` names, as
    /// its current value holds them, whether they are its parts or not.
    pub fn parts_order_of(&self, note_id: &str) -> Result<Vec<String>> {
        Ok(read_parts_order(
            self.store.current(note_id, keys::PARTS_ORDER)?.as_deref(),
        ))
    }

    /// Whether this Device may set the order of the parts of the Note
    /// `note_id`: it is neither in the trash nor merged and this Device
    /// may change it.
    pub fn may_order_parts(&self, note_id: &str) -> Result<bool> {
        Ok(match Notes::new(self.store).by_id(note_id)? {
            Some(note) => {
                !note.is_trashed() && !note.is_merged() && self.store.may_change(note_id)?
            }
            None => false,
        })
    }

    /// Sets the order of the parts of the Note `note_id` to `order`, Note
    /// ids of its parts ([`Relations::parts_of`]) as this reader sees
    /// them. The ids its order named before that `order` leaves out keep
    /// their places, so a part this reader does not see stays where it
    /// was; those of `order` take the places its ids had, in its order,
    /// and the rest of them go after. Writes nothing where that is the
    /// order already. Refused for an id twice or one that is none of its
    /// parts, and where [`Relations::may_order_parts`] says no.
    pub fn order_parts(&self, note_id: &str, order: &[String]) -> Result<()> {
        if !self.may_order_parts(note_id)? {
            return Err(Error::Invalid(format!("{note_id} may not be changed")));
        }
        let parts: HashSet<String> = self
            .parts_of(note_id, &HashSet::new())?
            .into_iter()
            .map(|r| r.other.id)
            .collect();
        let given: HashSet<&String> = order.iter().collect();
        if given.len() != order.len() || !given.iter().all(|id| parts.contains(*id)) {
            return Err(Error::Invalid(format!("not the parts of {note_id}")));
        }
        let mut before: Vec<String> = Vec::new();
        for id in self.parts_order_of(note_id)? {
            if !before.contains(&id) {
                before.push(id);
            }
        }
        let mut rest = order.iter();
        let mut out: Vec<String> = Vec::new();
        for id in before {
            if given.contains(&id) {
                if let Some(next) = rest.next() {
                    out.push(next.clone());
                }
            } else {
                out.push(id);
            }
        }
        out.extend(rest.cloned());
        let value = (!out.is_empty()).then(|| out.join(","));
        if value == self.store.current(note_id, keys::PARTS_ORDER)? {
            return Ok(());
        }
        self.store
            .append(note_id, keys::PARTS_ORDER, value.as_deref(), None)?;
        Ok(())
    }

    /// The Relations the Note `note_id` holds as the log has them,
    /// whatever their other Note, by their id.
    pub fn held_by(&self, note_id: &str) -> Result<Vec<Relation>> {
        Ok(self.index()?.held.get(note_id).cloned().unwrap_or_default())
    }

    /// The Relations held by any Note that point at the Note `note_id` as
    /// the log has them, by their id, then their holder's (obf-1281).
    pub fn pointing_at(&self, note_id: &str) -> Result<Vec<Relation>> {
        Ok(self
            .index()?
            .pointing
            .get(note_id)
            .cloned()
            .unwrap_or_default())
    }

    /// Whether the Note `note_id` may be given a Relation to the Note
    /// `other_id`: two Notes, neither in the trash nor merged, and this
    /// Device may change `note_id`, which holds it, with room for one
    /// more.
    pub fn may_relate(&self, note_id: &str, other_id: &str) -> Result<bool> {
        if note_id == other_id {
            return Ok(false);
        }
        let notes = Notes::new(self.store);
        for id in [note_id, other_id] {
            match notes.by_id(id)? {
                Some(note) if !note.is_trashed() && !note.is_merged() => {}
                _ => return Ok(false),
            }
        }
        Ok(self.store.may_change(note_id)? && self.held_by(note_id)?.len() < keys::MAX_PER_NOTE)
    }

    /// Gives the Note `note_id` a Relation of `kind` to the Note
    /// `other_id` with `note`, and returns its id. Refused for a kind
    /// that is no name ([`kinds::is_name`]), a note longer than
    /// [`keys::MAX_NOTE_BYTES`], where [`Relations::may_relate`] says no,
    /// and where `note_id` holds one of `kind` to `other_id` already.
    pub fn relate(&self, note_id: &str, other_id: &str, kind: &str, note: &str) -> Result<String> {
        if !kinds::is_name(kind) {
            return Err(Error::Invalid(format!("not a kind of Relation: {kind}")));
        }
        if note.len() > keys::MAX_NOTE_BYTES {
            return Err(Error::Invalid("the note of a Relation is too long".into()));
        }
        if !self.may_relate(note_id, other_id)? {
            return Err(Error::Invalid(format!(
                "{note_id} may not be related to {other_id}"
            )));
        }
        if self
            .held_by(note_id)?
            .iter()
            .any(|r| r.target == other_id && r.kind == kind)
        {
            return Err(Error::Invalid(format!(
                "{note_id} is related so to {other_id} already"
            )));
        }
        let id = self.store.new_id()?;
        self.store.append(
            note_id,
            &keys::of(&id),
            Some(&Relation::value(kind, other_id, note)),
            None,
        )?;
        Ok(id)
    }

    /// Whether this Device may remove the Relations the Note `holder`
    /// holds: it may change that Note, whichever of the two shows it.
    pub fn may_remove(&self, holder: &str) -> Result<bool> {
        Ok(Notes::new(self.store).by_id(holder)?.is_some() && self.store.may_change(holder)?)
    }

    /// Removes the Relation `relation_id` the Note `holder` holds.
    /// Refused where it holds none such, or where
    /// [`Relations::may_remove`] says no.
    pub fn remove(&self, holder: &str, relation_id: &str) -> Result<()> {
        if !self.held_by(holder)?.iter().any(|r| r.id == relation_id) {
            return Err(Error::Invalid(format!("no such Relation: {relation_id}")));
        }
        if !self.may_remove(holder)? {
            return Err(Error::Invalid(format!("{holder} may not be changed")));
        }
        self.store
            .append(holder, &keys::of(relation_id), None, None)?;
        Ok(())
    }

    /// Whether this Device may change the kind and the note of the
    /// Relations the Note `holder` holds (obf-1352): as
    /// [`Relations::may_remove`].
    pub fn may_edit(&self, holder: &str) -> Result<bool> {
        self.may_remove(holder)
    }

    /// Gives the Relation `relation_id` the Note `holder` holds the kind
    /// `kind` and the note `note` (obf-1352); the Note it points at
    /// stays. Writes nothing where it is so already. Refused where it
    /// holds none such, where [`Relations::may_edit`] says no, for a new
    /// kind that is no name ([`kinds::is_name`]), a note longer than
    /// [`keys::MAX_NOTE_BYTES`], and for a new kind of which `holder`
    /// holds another one to the same Note already. A kind another app
    /// wrote may stay as it is.
    pub fn edit(&self, holder: &str, relation_id: &str, kind: &str, note: &str) -> Result<()> {
        let held = self.held_by(holder)?;
        let Some(relation) = held.iter().find(|r| r.id == relation_id) else {
            return Err(Error::Invalid(format!("no such Relation: {relation_id}")));
        };
        if !self.may_edit(holder)? {
            return Err(Error::Invalid(format!("{holder} may not be changed")));
        }
        if kind != relation.kind && !kinds::is_name(kind) {
            return Err(Error::Invalid(format!("not a kind of Relation: {kind}")));
        }
        if note.len() > keys::MAX_NOTE_BYTES {
            return Err(Error::Invalid("the note of a Relation is too long".into()));
        }
        if kind != relation.kind
            && held
                .iter()
                .any(|r| r.id != relation_id && r.target == relation.target && r.kind == kind)
        {
            return Err(Error::Invalid(format!(
                "{holder} is related so to {} already",
                relation.target
            )));
        }
        if kind == relation.kind && note == relation.note {
            return Ok(());
        }
        self.store.append(
            holder,
            &keys::of(relation_id),
            Some(&Relation::value(kind, &relation.target, note)),
            None,
        )?;
        Ok(())
    }

    /// Every Relation of the log, kept until the log changes.
    fn index(&self) -> Result<std::sync::Arc<Index>> {
        self.store.worked_out("relations", || {
            let holders: BTreeSet<String> = self
                .store
                .fields_with_prefix(keys::PREFIX)?
                .into_iter()
                .map(|(entity, _)| entity)
                .filter(|entity| entity.starts_with("note:"))
                .collect();
            let mut index = Index::default();
            if holders.is_empty() {
                return Ok(index);
            }
            let fields_of = self
                .store
                .current_fields_of(holders.iter().map(String::as_str))?;
            let mut holders: Vec<&String> = holders.iter().collect();
            holders.sort_by(|a, b| utf16_cmp(a, b));
            for holder in holders {
                let Some(fields) = fields_of.get(holder) else {
                    continue;
                };
                if fields.get(note_keys::TYPE) != Some(note_keys::TYPE_NOTE) {
                    continue;
                }
                let mut mine: Vec<Relation> = fields
                    .iter()
                    .filter_map(|(key, value)| {
                        let id = key.strip_prefix(keys::PREFIX)?;
                        Relation::read(holder, id, value)
                    })
                    .collect();
                if mine.is_empty() {
                    continue;
                }
                mine.sort_by(|a, b| utf16_cmp(&a.id, &b.id));
                for r in &mine {
                    index
                        .pointing
                        .entry(r.target.clone())
                        .or_default()
                        .push(r.clone());
                }
                index.held.insert(holder.clone(), mine);
            }
            for list in index.pointing.values_mut() {
                list.sort_by(|a, b| {
                    utf16_cmp(&a.id, &b.id).then_with(|| utf16_cmp(&a.holder, &b.holder))
                });
            }
            Ok(index)
        })
    }
}

/// The Note ids a value of [`keys::PARTS_ORDER`] names, in its order;
/// an empty name is none.
pub fn read_parts_order(value: Option<&str>) -> Vec<String> {
    value
        .unwrap_or("")
        .split(',')
        .filter(|id| !id.is_empty())
        .map(str::to_string)
        .collect()
}

/// The order of two kinds as [`Relations::of`] shows them.
fn kind_rank(a: &str, b: &str) -> Ordering {
    let ra = kinds::ALL.iter().position(|k| *k == a);
    let rb = kinds::ALL.iter().position(|k| *k == b);
    match (ra, rb) {
        (Some(ra), Some(rb)) => ra.cmp(&rb),
        (Some(_), None) => Ordering::Less,
        (None, Some(_)) => Ordering::Greater,
        (None, None) => utf16_cmp(a, b),
    }
}

#[cfg(test)]
mod tests;
