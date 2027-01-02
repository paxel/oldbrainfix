//! Ask's changes judged one by one (obf-1418, ADR 0095). They stay drafts
//! of the one AI Task (ADR 0022); which of them are Ask's, and which call
//! made them, is a local setting, by id only. The twin of the Dart core's
//! `ask_judged.dart`, under the same key and in the same shape. What no
//! call of Ask's drafted is the AI port's here ([`Store::port_review`]).

use std::collections::{BTreeSet, HashSet};

use serde_json::{Value, json};

use crate::Result;
use crate::ai_task::{AiReview, AiReviewItem};
use crate::notes::keys as note_keys;
use crate::store::Store;

/// The local setting that holds the tool calls whose drafts wait: a JSON
/// list, the oldest first, of `{"entities":[…],"id":…}`.
pub const ASK_CALLS_KEY: &str = "askChanges";

/// One change of Ask as the chat shows it: what one tool call drafted, or
/// several that drafted on the same entity.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AskChange {
    /// The tool calls it is of, by the ids [`Store::note_ask_call`] gave
    /// them, the oldest first.
    pub calls: Vec<String>,
    /// The entities it drafts on.
    pub entities: BTreeSet<String>,
    /// What it changes, by entity and kind, as [`Store::ai_review`] has it.
    pub items: Vec<AiReviewItem>,
}

impl AskChange {
    fn shares(&self, other: &AskChange) -> bool {
        !self.entities.is_disjoint(&other.entities)
    }
}

/// One tool call kept: its id and the entities it drafted on.
type Call = (String, Vec<String>);

/// A set of tool calls that drafted on the same entities, with those.
type Group = (Vec<String>, BTreeSet<String>);

impl Store {
    /// The tool calls kept; none for a broken setting.
    fn ask_calls_kept(&self) -> Result<Vec<Call>> {
        let raw = self.local_setting(ASK_CALLS_KEY)?.unwrap_or_default();
        let Ok(Value::Array(list)) = serde_json::from_str::<Value>(&raw) else {
            return Ok(Vec::new());
        };
        Ok(list
            .iter()
            .filter_map(|call| {
                let id = call.get("id")?.as_str()?.to_string();
                let on = call.get("entities")?.as_array()?;
                let on = on.iter().filter_map(Value::as_str).map(str::to_string);
                Some((id, on.collect()))
            })
            .collect())
    }

    fn keep_ask_calls(&self, calls: &[Call]) -> Result<()> {
        if calls.is_empty() {
            return self.remove_local_setting(ASK_CALLS_KEY);
        }
        let list: Vec<Value> = calls
            .iter()
            .map(|(id, entities)| json!({"entities": entities, "id": id}))
            .collect();
        self.set_local_setting(ASK_CALLS_KEY, &Value::Array(list).to_string())
    }

    /// Keeps that one tool call of Ask drafted on `entities`; nothing for
    /// a call that drafted nothing.
    pub fn note_ask_call(&self, entities: &[String]) -> Result<()> {
        let mut on: Vec<String> = Vec::new();
        for entity in entities {
            if !on.contains(entity) {
                on.push(entity.clone());
            }
        }
        if on.is_empty() {
            return Ok(());
        }
        let mut calls = self.ask_calls_kept()?;
        calls.push((self.new_id()?, on));
        self.keep_ask_calls(&calls)
    }

    /// The ids of the tool calls whose drafts wait, the oldest first. What
    /// a question adds to them is what its answer names.
    pub fn ask_call_ids(&self) -> Result<Vec<String>> {
        Ok(self
            .ask_calls_kept()?
            .into_iter()
            .map(|(id, _)| id)
            .collect())
    }

    /// The entities the AI Task drafted on; none without one.
    fn ai_drafted(&self) -> Result<BTreeSet<String>> {
        let Some(task) = self.ai_task()? else {
            return Ok(BTreeSet::new());
        };
        Ok(self
            .pending_set(&task)?
            .iter()
            .flat_map(|set| set.drafts())
            .map(|d| d.entity.clone())
            .collect())
    }

    /// The tool calls that wait, those that drafted on the same entity as
    /// one, the oldest first by their last call.
    fn ask_groups(&self) -> Result<Vec<Group>> {
        let drafted = self.ai_drafted()?;
        let mut groups: Vec<Group> = Vec::new();
        for (id, on) in self.ask_calls_kept()? {
            let mut entities: BTreeSet<String> =
                on.into_iter().filter(|e| drafted.contains(e)).collect();
            if entities.is_empty() {
                continue;
            }
            let mut calls: Vec<String> = Vec::new();
            let mut left: Vec<Group> = Vec::new();
            for group in groups {
                if group.1.is_disjoint(&entities) {
                    left.push(group);
                } else {
                    calls.extend(group.0);
                    entities.extend(group.1);
                }
            }
            calls.push(id);
            left.push((calls, entities));
            groups = left;
        }
        Ok(groups)
    }

    /// Ask's changes that wait, the oldest first by their last tool call.
    pub fn ask_changes(&self) -> Result<Vec<AskChange>> {
        let groups = self.ask_groups()?;
        self.with_items(groups)
    }

    /// The AI port's changes that wait, as one change without a call;
    /// `None` without any.
    fn port_change(&self) -> Result<Option<AskChange>> {
        let mut rest = self.ai_drafted()?;
        for (_, entities) in self.ask_groups()? {
            rest.retain(|e| !entities.contains(e));
        }
        if rest.is_empty() {
            return Ok(None);
        }
        Ok(self.with_items(vec![(Vec::new(), rest)])?.pop())
    }

    fn with_items(&self, groups: Vec<Group>) -> Result<Vec<AskChange>> {
        let Some(task) = self.ai_task()? else {
            return Ok(Vec::new());
        };
        if groups.is_empty() {
            return Ok(Vec::new());
        }
        let items: Vec<AiReviewItem> = self
            .ai_review(&task)?
            .groups
            .into_iter()
            .flat_map(|(_, items)| items)
            .collect();
        Ok(groups
            .into_iter()
            .map(|(calls, entities)| AskChange {
                items: items
                    .iter()
                    .filter(|item| entities.contains(&item.entity))
                    .cloned()
                    .collect(),
                calls,
                entities,
            })
            .filter(|change| !change.items.is_empty())
            .collect())
    }

    /// The review of what the AI port changed: [`Store::ai_review`] of the
    /// AI Task that waits, without what Ask drafted. Empty without one.
    pub fn port_review(&self) -> Result<AiReview> {
        let Some(task) = self.ai_task()? else {
            return Ok(AiReview::default());
        };
        let mut asked: BTreeSet<String> = BTreeSet::new();
        for (_, entities) in self.ask_groups()? {
            asked.extend(entities);
        }
        let mut review = self.ai_review(&task)?;
        for (_, items) in &mut review.groups {
            items.retain(|item| !asked.contains(&item.entity));
        }
        review.groups.retain(|(_, items)| !items.is_empty());
        Ok(review)
    }

    /// `chosen` with every other waiting change they cannot be kept
    /// without: one that makes an entity they name, or that moves
    /// something away from what they delete.
    pub fn needed_by(&self, chosen: &[AskChange]) -> Result<Vec<AskChange>> {
        self.reach(chosen, |from, to| self.needs(from, to))
    }

    /// `chosen` with every other waiting change that cannot be kept
    /// without them.
    pub fn needing(&self, chosen: &[AskChange]) -> Result<Vec<AskChange>> {
        self.reach(chosen, |from, to| self.needs(to, from))
    }

    fn reach(
        &self,
        chosen: &[AskChange],
        takes: impl Fn(&AskChange, &AskChange) -> Result<bool>,
    ) -> Result<Vec<AskChange>> {
        let mut all = self.ask_changes()?;
        all.extend(self.port_change()?);
        let mut taken: Vec<bool> = all
            .iter()
            .map(|c| chosen.iter().any(|t| t.shares(c)))
            .collect();
        loop {
            let mut more: Vec<usize> = Vec::new();
            for (i, change) in all.iter().enumerate() {
                if taken.get(i).copied().unwrap_or(true) {
                    continue;
                }
                for (from, held) in all.iter().zip(&taken) {
                    if *held && takes(from, change)? {
                        more.push(i);
                        break;
                    }
                }
            }
            if more.is_empty() {
                break;
            }
            for i in more {
                if let Some(held) = taken.get_mut(i) {
                    *held = true;
                }
            }
        }
        Ok(all
            .into_iter()
            .zip(taken)
            .filter_map(|(change, held)| held.then_some(change))
            .collect())
    }

    /// Whether `change` cannot be kept without `other`.
    fn needs(&self, change: &AskChange, other: &AskChange) -> Result<bool> {
        let mut made: Vec<&String> = Vec::new();
        for entity in &other.entities {
            if self.logged_history(entity)?.is_empty() {
                made.push(entity);
            }
        }
        let names = |text: &str, ids: &[&String]| ids.iter().any(|id| text.contains(id.as_str()));
        if change.items.iter().any(|item| {
            names(&item.entity, &made)
                || item.changes.iter().any(|c| {
                    names(&c.field, &made) || c.after.as_deref().is_some_and(|v| names(v, &made))
                })
        }) {
            return Ok(true);
        }
        let gone: Vec<&String> = change
            .items
            .iter()
            .filter(|item| {
                item.changes
                    .iter()
                    .any(|c| c.field == note_keys::TYPE && c.after.is_none())
            })
            .map(|item| &item.entity)
            .collect();
        Ok(other
            .items
            .iter()
            .flat_map(|item| &item.changes)
            .any(|c| c.before.as_deref().is_some_and(|v| names(v, &gone))))
    }

    /// Accepts `chosen`, and what they need ([`Store::needed_by`]): their
    /// drafts are written as at [`Store::accept_pending`], the others wait
    /// on.
    pub fn accept_ask_changes(&self, chosen: &[AskChange]) -> Result<()> {
        let changes = self.needed_by(chosen)?;
        self.decide(&changes, true)
    }

    /// Rejects `chosen`, and what needs them ([`Store::needing`]): their
    /// drafts are gone, the others wait on.
    pub fn reject_ask_changes(&self, chosen: &[AskChange]) -> Result<()> {
        let changes = self.needing(chosen)?;
        self.decide(&changes, false)
    }

    /// Accepts what the AI port changed, and what of Ask's it needs.
    pub fn accept_port_changes(&self) -> Result<()> {
        match self.port_change()? {
            Some(change) => self.accept_ask_changes(&[change]),
            None => Ok(()),
        }
    }

    /// Rejects what the AI port changed, and what of Ask's needs it.
    pub fn reject_port_changes(&self) -> Result<()> {
        match self.port_change()? {
            Some(change) => self.reject_ask_changes(&[change]),
            None => Ok(()),
        }
    }

    fn decide(&self, changes: &[AskChange], accept: bool) -> Result<()> {
        let Some(task) = self.ai_task()? else {
            return Ok(());
        };
        let on: HashSet<&String> = changes.iter().flat_map(|c| &c.entities).collect();
        if on.is_empty() {
            return Ok(());
        }
        if accept {
            self.accept_drafts(&task, |d| on.contains(&d.entity))?;
        } else {
            self.decline_drafts(&task, |d| on.contains(&d.entity))?;
        }
        // Every tool call none of whose drafts waits leaves the setting.
        let drafted = self.ai_drafted()?;
        let calls = self.ask_calls_kept()?;
        let left: Vec<Call> = calls
            .iter()
            .filter(|(_, on)| on.iter().any(|e| drafted.contains(e)))
            .cloned()
            .collect();
        if left.len() == calls.len() {
            return Ok(());
        }
        self.keep_ask_calls(&left)
    }
}

#[cfg(test)]
mod tests;
