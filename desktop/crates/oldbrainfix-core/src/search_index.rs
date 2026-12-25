//! The full-text index of what search reads (ADR 0048), as the Dart
//! core's `SearchIndex` keeps it: beside the log in the same database, a
//! row for every entry that wrote a text search reads, folded as search
//! folds it ([`crate::findings::fold`]), in an FTS5 table with the
//! trigram tokenizer.
//!
//! It only narrows: it names every entity one of whose texts ever held a
//! query, and search reads those as they are now, so an entry that no
//! longer counts, an older value or one a role leaves out is no more
//! than a candidate too many. Before each search it takes in the entries
//! written since it last did, by the log's high-water mark, whichever
//! connection wrote them, and it is built anew when its tables or its
//! mark are missing or of another version. While another connection
//! holds the write lock, it waits for none (obf-1179): every entity
//! written to since its mark is a candidate then, read from the log, and
//! the entries are taken in at a later search.

use std::collections::{HashMap, HashSet};

use rusqlite::{Connection, params};

use crate::Result;
use crate::account_notes::{cards, details_of, ibans, keys as account_keys, transaction_keys};
use crate::findings::fold;
use crate::logins::keys as login_keys;
use crate::notes::{Attachment, keys};
use crate::person_notes::{self, keys as person_keys};
use crate::store::{BUSY_WAIT, Store};
use crate::tallies::keys as tally_keys;
use crate::text_boxes;
use crate::text_format::{self, StoredText};

/// The version of what the rows hold; another one is built anew. 2: the
/// texts folded, no longer only lowered (obf-1047). 3: a Login's username
/// and addresses too (obf-1195), read again from entries an older
/// version took in without them. 4: a Person's names, company, email
/// addresses and phone numbers too (obf-1241). 5: an Account's IBAN too,
/// compact and in groups of four (obf-1363). 6: the last four digits of
/// an Account's card number too (obf-1379). 7: a Transaction's payee,
/// text, reference and the values of its details too, its text as it is
/// (obf-1362).
pub(crate) const VERSION: i64 = 7;

/// The entities whose texts, at some time, held `wanted`, folded and not
/// empty, and those the shown pending sets change: every entity
/// whose text holds it now, and maybe more. `None` when the index cannot
/// be used, such as a SQLite without FTS5: search then reads every Note.
pub(crate) fn candidates(store: &Store, wanted: &str) -> Option<HashSet<String>> {
    let mut found = store
        .with_connection(|db| {
            let behind = catch_up(db)?;
            let mut found = matching(db, wanted)?;
            // Not taken in while another connection writes: every entity
            // a text was written to since may hold it.
            if let Some(mark) = behind {
                found.extend(written_since(db, mark)?);
            }
            Ok(found)
        })
        .ok()?;
    found.extend(store.shown().ok()?.iter().map(|e| e.entity.clone()));
    Some(found)
}

/// What the index holds of the entry of `entity` that wrote `value` to
/// `field`, folded: every way search reads such a text, a line apart, or
/// `None` for a field search does not read. A `text` is read as a Note's
/// with its boxes as written, a Section's and a Line's, and a
/// Transaction's as it is. A Transaction's payee and reference are read
/// as they are, and the values of its details a line each, never their
/// names (obf-1362, ADR 0090). A Login's
/// username and addresses are read, never its password or one-time code
/// (ADR 0064); a Person's names and company as they are, its email
/// addresses and phone numbers a line each (ADR 0075); an Account's IBAN
/// compact and in groups of four, a line each (ADR 0092); only the last
/// four digits of its card's number, never the whole number nor its code
/// (ADR 0093).
pub(crate) fn text_of(entity: &str, field: &str, value: &str) -> Option<String> {
    if field == transaction_keys::TEXT && entity.starts_with(transaction_keys::PREFIX) {
        return Some(fold(value));
    }
    if field == keys::TEXT {
        let stored = StoredText::read(Some(value));
        let shown = if stored.editable {
            text_boxes::strip(&stored.text)
        } else {
            stored.text.clone()
        };
        let mut forms: Vec<String> = Vec::new();
        for form in [
            stored.visible(),
            stored.text.clone(),
            text_format::visible(&stored.format, &shown),
        ] {
            if !forms.contains(&form) {
                forms.push(form);
            }
        }
        return Some(fold(&forms.join("\n")));
    }
    if field == person_keys::EMAILS {
        let all: Vec<String> = person_notes::emails_of(Some(value))
            .into_iter()
            .map(|e| e.address)
            .collect();
        return Some(fold(&all.join("\n")));
    }
    if field == transaction_keys::DETAILS {
        let values: Vec<String> = details_of(Some(value))
            .into_iter()
            .map(|(_, value)| value)
            .collect();
        return Some(fold(&values.join("\n")));
    }
    if field == account_keys::IBAN {
        let iban = ibans::compact(value);
        return Some(fold(&format!("{iban}\n{}", ibans::grouped(&iban))));
    }
    if field == account_keys::CARD_NUMBER {
        return cards::number_of(value).map(|n| fold(&cards::last_four(&n)));
    }
    if field == person_keys::PHONES {
        let all: Vec<String> = person_notes::phones_of(Some(value))
            .into_iter()
            .map(|p| p.number)
            .collect();
        return Some(fold(&all.join("\n")));
    }
    if field == tally_keys::LINE
        || field == transaction_keys::PAYEE
        || field == transaction_keys::REFERENCE
        || field == login_keys::USERNAME
        || field == login_keys::ADDRESSES
        || PERSON_TEXTS.contains(&field)
        || field.starts_with(keys::TRANSCRIPT_PREFIX)
        || field.starts_with(keys::OCR_PREFIX)
        || field.starts_with(keys::FILE_TEXT_PREFIX)
    {
        return Some(fold(value));
    }
    field
        .strip_prefix(keys::FILE_PREFIX)
        .map(|hash| fold(&Attachment::read(hash, value).name))
}

/// The entities of the rows holding `wanted`.
fn matching(db: &Connection, wanted: &str) -> Result<HashSet<String>> {
    let mut found = HashSet::new();
    if wanted.chars().count() >= 3 {
        let phrase = format!("\"{}\"", wanted.replace('"', "\"\""));
        let mut stmt = db.prepare(
            "SELECT DISTINCT entity FROM search_texts \
             WHERE search_texts MATCH ? AND instr(text, ?) > 0",
        )?;
        for entity in stmt.query_map(params![phrase, wanted], |r| r.get(0))? {
            found.insert(entity?);
        }
    } else {
        // Trigrams find nothing shorter than three characters.
        let mut stmt =
            db.prepare("SELECT DISTINCT entity FROM search_texts WHERE instr(text, ?) > 0")?;
        for entity in stmt.query_map(params![wanted], |r| r.get(0))? {
            found.insert(entity?);
        }
    }
    Ok(found)
}

/// Takes in the entries written since the index's mark, or all of them
/// when it is missing or of another version, in one transaction (or the
/// batch it runs in). While another connection holds the write lock, as
/// an Import or a sync does, it is not waited for (obf-1179): the window
/// reads on at once, and the mark the index still holds comes back for
/// the entries after it to be read as they are.
fn catch_up(db: &Connection) -> Result<Option<i64>> {
    let mark = held(db)?;
    let newest = newest(db)?;
    if mark == Some(newest) {
        return Ok(None);
    }
    if !db.is_autocommit() {
        fill(db)?;
        return Ok(None);
    }
    db.busy_timeout(std::time::Duration::ZERO)?;
    // Rolled back when it is dropped before the commit.
    let tx = rusqlite::Transaction::new_unchecked(db, rusqlite::TransactionBehavior::Immediate);
    db.busy_timeout(BUSY_WAIT)?;
    match tx {
        Ok(tx) => {
            fill(db)?;
            tx.commit()?;
            Ok(None)
        }
        Err(e)
            if e.sqlite_error_code() == Some(rusqlite::ErrorCode::DatabaseBusy)
                && mark.is_some_and(|m| m <= newest) =>
        {
            Ok(mark)
        }
        Err(e) => Err(e.into()),
    }
}

/// The entities a text search reads was written to after the log's
/// `mark`: what the index does not hold yet.
fn written_since(db: &Connection, mark: i64) -> Result<HashSet<String>> {
    let mut stmt = db.prepare(&format!(
        "SELECT DISTINCT entity FROM entries WHERE seq > ? AND value IS NOT NULL AND {}",
        read_fields()
    ))?;
    let mut found = HashSet::new();
    for entity in stmt.query_map(params![mark], |r| r.get(0))? {
        found.insert(entity?);
    }
    Ok(found)
}

fn fill(db: &Connection) -> Result<()> {
    // Read again under the write lock: another connection may have
    // written, or caught up, since.
    let newest = newest(db)?;
    let held = match held(db)? {
        Some(held) if held <= newest => held,
        _ => {
            db.execute_batch(
                "DROP TABLE IF EXISTS search_texts;
                 CREATE VIRTUAL TABLE search_texts USING fts5(
                   entity UNINDEXED, text, tokenize = 'trigram case_sensitive 1'
                 );
                 CREATE TABLE IF NOT EXISTS search_state (
                   key   TEXT PRIMARY KEY,
                   value INTEGER NOT NULL
                 );
                 DELETE FROM search_state;",
            )?;
            db.execute(
                "INSERT INTO search_state (key, value) VALUES ('version', ?)",
                params![VERSION],
            )?;
            0
        }
    };
    if held < newest {
        let mut add = db.prepare("INSERT INTO search_texts (entity, text) VALUES (?, ?)")?;
        let mut stmt = db.prepare(&format!(
            "SELECT entity, field, value FROM entries \
             WHERE seq > ? AND seq <= ? AND value IS NOT NULL AND {}",
            read_fields()
        ))?;
        let mut rows = stmt.query(params![held, newest])?;
        while let Some(row) = rows.next()? {
            let entity: String = row.get(0)?;
            let field: String = row.get(1)?;
            let value: String = row.get(2)?;
            if let Some(text) = text_of(&entity, &field, &value)
                && !text.is_empty()
            {
                add.execute(params![entity, text])?;
            }
        }
    }
    db.execute(
        "INSERT OR REPLACE INTO search_state (key, value) VALUES ('seq', ?)",
        params![newest],
    )?;
    Ok(())
}

/// A Person's fields [`text_of`] reads as they are.
const PERSON_TEXTS: [&str; 6] = [
    person_keys::PREFIX,
    person_keys::GIVEN_NAME,
    person_keys::MIDDLE_NAME,
    person_keys::FAMILY_NAME,
    person_keys::SUFFIX,
    person_keys::COMPANY,
];

/// The fields [`text_of`] reads, as SQL.
fn read_fields() -> String {
    let prefix = |p: &str| format!("substr(field, 1, {}) = '{p}'", p.chars().count());
    format!(
        "(field IN ('{}', '{}', '{}', '{}', '{}', '{}', '{}', '{}', '{}', '{}', '{}', '{}', '{}', '{}', '{}', '{}', '{}') \
         OR {} OR {} OR {} OR {})",
        keys::TEXT,
        tally_keys::LINE,
        login_keys::USERNAME,
        login_keys::ADDRESSES,
        person_keys::PREFIX,
        person_keys::GIVEN_NAME,
        person_keys::MIDDLE_NAME,
        person_keys::FAMILY_NAME,
        person_keys::SUFFIX,
        person_keys::COMPANY,
        person_keys::EMAILS,
        person_keys::PHONES,
        account_keys::IBAN,
        account_keys::CARD_NUMBER,
        transaction_keys::PAYEE,
        transaction_keys::REFERENCE,
        transaction_keys::DETAILS,
        prefix(keys::TRANSCRIPT_PREFIX),
        prefix(keys::OCR_PREFIX),
        prefix(keys::FILE_PREFIX),
        prefix(keys::FILE_TEXT_PREFIX),
    )
}

fn newest(db: &Connection) -> Result<i64> {
    Ok(
        db.query_row("SELECT COALESCE(MAX(seq), 0) FROM entries", [], |r| {
            r.get(0)
        })?,
    )
}

/// The mark the index holds, or `None` when its tables, its mark or its
/// version are missing or another.
fn held(db: &Connection) -> Result<Option<i64>> {
    let tables: i64 = db.query_row(
        "SELECT count(*) FROM sqlite_master WHERE name IN ('search_texts', 'search_state')",
        [],
        |r| r.get(0),
    )?;
    if tables != 2 {
        return Ok(None);
    }
    let mut stmt = db.prepare("SELECT key, value FROM search_state")?;
    let state: HashMap<String, i64> = stmt
        .query_map([], |r| Ok((r.get(0)?, r.get(1)?)))?
        .collect::<rusqlite::Result<_>>()?;
    if state.get("version") != Some(&VERSION) {
        return Ok(None);
    }
    Ok(state.get("seq").copied())
}

#[cfg(test)]
mod tests;
