//! Ask's thread on this Device (obf-1228, ADR 0051): kept until Start
//! over, through leaving the panel and a restart, as a local setting, so
//! never synced, never in the log and in no Backup; and the questions
//! asked on it, kept the same way (obf-1231); and the earlier chats, which
//! New chat leaves and the list opens again (obf-1232), kept the same way.
//! The twin of the Dart core's `ask_thread.dart`, under the same keys and
//! in the same shapes.

use std::collections::BTreeSet;

use serde_json::{Map, Value};

use crate::Result;
use crate::ask::{Answer, checked};
use crate::notes::Notes;
use crate::store::Store;

/// The local setting that holds the thread, as a JSON list of
/// [`ThreadEntry::to_json`], the oldest first.
pub const THREAD_KEY: &str = "askThread";

/// One question of the thread as this Device keeps it: the question, its
/// answer, the provider and model that gave it, which Report answer
/// names, and the Notes it was kept as and added to last, by id. The
/// provider's address and key are never kept with it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ThreadEntry {
    pub question: String,
    pub answer: Answer,
    /// The provider's name, as the panel shows it.
    pub provider: String,
    pub model: String,
    /// The Note it was kept as.
    pub kept: Option<String>,
    /// The Note it was added to last with Add to Note… (#316).
    pub added: Option<String>,
    /// The tool calls that changed something for this answer, by id
    /// (obf-1418, ADR 0095): what they drafted stands under it while it
    /// waits.
    pub changes: Vec<String>,
}

impl ThreadEntry {
    /// It as the local setting holds it.
    pub fn to_json(&self) -> Value {
        let ids = |ids: &[String]| Value::from(ids.to_vec());
        let mut out = Map::new();
        out.insert("question".into(), self.question.clone().into());
        out.insert("answer".into(), self.answer.text.clone().into());
        out.insert("notes".into(), ids(&self.answer.notes));
        out.insert("read".into(), ids(&self.answer.read));
        out.insert("cut".into(), self.answer.cut.into());
        out.insert("unchecked".into(), self.answer.unchecked.into());
        out.insert("provider".into(), self.provider.clone().into());
        out.insert("model".into(), self.model.clone().into());
        if let Some(kept) = &self.kept {
            out.insert("kept".into(), kept.clone().into());
        }
        if let Some(added) = &self.added {
            out.insert("added".into(), added.clone().into());
        }
        if !self.changes.is_empty() {
            out.insert("changes".into(), ids(&self.changes));
        }
        Value::Object(out)
    }

    /// The entry in `json`, as [`ThreadEntry::to_json`] writes it; `None`
    /// for anything without a question and an answer.
    pub fn from_json(json: &Value) -> Option<ThreadEntry> {
        let question = json.get("question")?.as_str()?;
        let text = json.get("answer")?.as_str()?;
        let ids = |key: &str| -> Vec<String> {
            json.get(key)
                .and_then(Value::as_array)
                .map(|list| {
                    list.iter()
                        .filter_map(Value::as_str)
                        .map(str::to_string)
                        .collect()
                })
                .unwrap_or_default()
        };
        let id = |key: &str| json.get(key).and_then(Value::as_str).map(str::to_string);
        Some(ThreadEntry {
            question: question.to_string(),
            answer: Answer {
                text: text.to_string(),
                notes: ids("notes"),
                read: ids("read"),
                cut: json.get("cut") == Some(&Value::Bool(true)),
                unchecked: json.get("unchecked") == Some(&Value::Bool(true)),
            },
            provider: id("provider").unwrap_or_default(),
            model: id("model").unwrap_or_default(),
            kept: id("kept"),
            added: id("added"),
            changes: ids("changes"),
        })
    }

    fn without(&self, gone: &BTreeSet<String>) -> ThreadEntry {
        let left = |ids: &[String]| -> Vec<String> {
            ids.iter()
                .filter(|id| !gone.contains(*id))
                .cloned()
                .collect()
        };
        let notes = left(&self.answer.notes);
        let read = left(&self.answer.read);
        // Only the links of the Notes left out go: the others were read.
        let (text, _) = checked(&self.answer.text, &[notes.clone(), read.clone()].concat());
        let kept = |id: &Option<String>| id.clone().filter(|id| !gone.contains(id));
        ThreadEntry {
            question: self.question.clone(),
            answer: Answer {
                text,
                notes,
                read,
                cut: self.answer.cut,
                unchecked: self.answer.unchecked,
            },
            provider: self.provider.clone(),
            model: self.model.clone(),
            kept: kept(&self.kept),
            added: kept(&self.added),
            changes: self.changes.clone(),
        }
    }
}

/// The thread kept, the oldest first, with the Notes now Hidden from AI
/// or no longer on this Device left out of it: their ids, and their links
/// in the answers, which keep their words. What is left out is kept so.
/// A broken setting holds no thread. As the Dart core's `askThread`.
pub fn thread(store: &Store) -> Result<Vec<ThreadEntry>> {
    let Some(raw) = store.local_setting(THREAD_KEY)? else {
        return Ok(Vec::new());
    };
    let Ok(Value::Array(items)) = serde_json::from_str::<Value>(&raw) else {
        return Ok(Vec::new());
    };
    let kept: Vec<ThreadEntry> = items.iter().filter_map(ThreadEntry::from_json).collect();
    let gone = gone(store, &kept)?;
    if gone.is_empty() {
        return Ok(kept);
    }
    let out: Vec<ThreadEntry> = kept.iter().map(|entry| entry.without(&gone)).collect();
    keep_thread(store, &out)?;
    Ok(out)
}

/// The Notes named in `entries` that are now Hidden from AI or no longer
/// on this Device, by id, which [`thread`] and [`chats`] leave out.
fn gone<'a>(
    store: &Store,
    entries: impl IntoIterator<Item = &'a ThreadEntry>,
) -> Result<BTreeSet<String>> {
    let mut named = BTreeSet::new();
    for entry in entries {
        named.extend(entry.answer.notes.iter().cloned());
        named.extend(entry.answer.read.iter().cloned());
        named.extend(entry.kept.iter().cloned());
        named.extend(entry.added.iter().cloned());
    }
    let notes = Notes::new(store);
    let mut gone = store.hidden_from_ai_among(&named)?;
    for id in &named {
        if notes.by_id(id)?.is_none() {
            gone.insert(id.clone());
        }
    }
    Ok(gone)
}

/// Keeps `thread`, the oldest first; an empty one is none.
pub fn keep_thread(store: &Store, thread: &[ThreadEntry]) -> Result<()> {
    if thread.is_empty() {
        return drop_thread(store);
    }
    let list = Value::Array(thread.iter().map(ThreadEntry::to_json).collect());
    store.set_local_setting(THREAD_KEY, &list.to_string())
}

/// Start over: the thread is gone; the earlier chats stay (obf-1232).
pub fn drop_thread(store: &Store) -> Result<()> {
    store.remove_local_setting(THREAD_KEY)
}

/// The local setting that holds the earlier chats (obf-1232), as a JSON
/// list of chats, the most recently left first, each a JSON list of
/// [`ThreadEntry::to_json`], the oldest first, with the keys of every
/// entry sorted, so both cores write the same bytes.
pub const CHATS_KEY: &str = "askChats";

/// How many earlier chats [`chats`] keeps.
pub const CHATS_KEPT: usize = 50;

/// The earlier chats, the most recently left first, each the oldest
/// first, with the Notes now Hidden from AI or no longer on this Device
/// left out of every one as [`thread`] leaves them out. What is left out
/// is kept so. A broken setting holds none; a chat with nothing left in
/// it is none. As the Dart core's `askChats`.
pub fn chats(store: &Store) -> Result<Vec<Vec<ThreadEntry>>> {
    let Some(raw) = store.local_setting(CHATS_KEY)? else {
        return Ok(Vec::new());
    };
    let Ok(Value::Array(items)) = serde_json::from_str::<Value>(&raw) else {
        return Ok(Vec::new());
    };
    let kept: Vec<Vec<ThreadEntry>> = items
        .iter()
        .filter_map(Value::as_array)
        .map(|chat| {
            chat.iter()
                .filter_map(ThreadEntry::from_json)
                .collect::<Vec<_>>()
        })
        .filter(|chat| !chat.is_empty())
        .collect();
    let gone = gone(store, kept.iter().flatten())?;
    if gone.is_empty() {
        return Ok(kept);
    }
    let out: Vec<Vec<ThreadEntry>> = kept
        .iter()
        .map(|chat| chat.iter().map(|entry| entry.without(&gone)).collect())
        .collect();
    keep_chats(store, &out)?;
    Ok(out)
}

/// New chat: the open thread, if anything is in it, goes to the front of
/// [`chats`], and the open one is empty. As the Dart core's
/// `newAskChat`.
pub fn new_chat(store: &Store) -> Result<()> {
    store.batch(|| {
        let open = thread(store)?;
        if !open.is_empty() {
            let mut list = chats(store)?;
            list.insert(0, open);
            keep_chats(store, &list)?;
        }
        drop_thread(store)
    })
}

/// Opens the chat at `index` of [`chats`]: it is the thread now and out
/// of the list, and the thread open before, if anything is in it, goes to
/// the front of the list. Returns the thread open now; an `index` beyond
/// the list changes nothing and returns the one open as it is. As the
/// Dart core's `openAskChat`.
pub fn open_chat(store: &Store, index: usize) -> Result<Vec<ThreadEntry>> {
    store.batch(|| {
        let open = thread(store)?;
        let mut list = chats(store)?;
        if index >= list.len() {
            return Ok(open);
        }
        let picked = list.remove(index);
        if !open.is_empty() {
            list.insert(0, open);
        }
        keep_chats(store, &list)?;
        keep_thread(store, &picked)?;
        Ok(picked)
    })
}

/// Keeps `chats`, the most recently left first, the oldest going beyond
/// [`CHATS_KEPT`]; none is no setting.
fn keep_chats(store: &Store, chats: &[Vec<ThreadEntry>]) -> Result<()> {
    if chats.is_empty() {
        return store.remove_local_setting(CHATS_KEY);
    }
    let mut list = Value::Array(
        chats
            .iter()
            .take(CHATS_KEPT)
            .map(|chat| Value::Array(chat.iter().map(ThreadEntry::to_json).collect()))
            .collect(),
    );
    list.sort_all_objects();
    store.set_local_setting(CHATS_KEY, &list.to_string())
}

/// The local setting that holds the questions asked on this Device
/// (obf-1231), as a JSON list of strings, the oldest first.
pub const HISTORY_KEY: &str = "askHistory";

/// How many questions [`history`] keeps.
pub const HISTORY_KEPT: usize = 100;

/// The last [`HISTORY_KEPT`] questions asked on this Device, the oldest
/// first, which Up and Down in the question field step through
/// (obf-1231). Start over leaves them. A broken setting holds none. As
/// the Dart core's `askHistory`.
pub fn history(store: &Store) -> Result<Vec<String>> {
    let raw = store.local_setting(HISTORY_KEY)?.unwrap_or_default();
    let Ok(Value::Array(items)) = serde_json::from_str::<Value>(&raw) else {
        return Ok(Vec::new());
    };
    Ok(items
        .iter()
        .filter_map(Value::as_str)
        .map(str::to_string)
        .collect())
}

/// Keeps `question`, asked now, as the newest of [`history`], the oldest
/// going beyond [`HISTORY_KEPT`]; the same question as the newest again,
/// or one without words, is not kept twice. As the Dart core's
/// `noteAskQuestion`.
pub fn note_question(store: &Store, question: &str) -> Result<()> {
    let asked = question.trim();
    let mut kept = history(store)?;
    if asked.is_empty() || kept.last().map(String::as_str) == Some(asked) {
        return Ok(());
    }
    kept.push(asked.to_string());
    let from = kept.len().saturating_sub(HISTORY_KEPT);
    let last: Vec<String> = kept.into_iter().skip(from).collect();
    store.set_local_setting(HISTORY_KEY, &Value::from(last).to_string())
}

#[cfg(test)]
mod tests;
