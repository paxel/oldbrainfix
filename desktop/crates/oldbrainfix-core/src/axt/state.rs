//! The AXT library's state on this Device (ADR 0084), as the Dart core's
//! `axt_state.dart`: the rows of the table `axt_state` beside the log,
//! read into memory when the library is opened, and what it changed
//! written back in one transaction with whatever the app writes in the
//! same step. Never synced, not in a Backup and not in a Legacy copy.

use std::collections::BTreeMap;
use std::convert::Infallible;

use axt_protocol::Store as AxtStore;

use crate::Result;
use crate::store::Store;

/// The library's state, read from a store's `axt_state` ([`AxtState::load`])
/// and written back to it ([`AxtState::commit`]).
pub struct AxtState {
    loaded: BTreeMap<String, Vec<u8>>,
    values: BTreeMap<String, Vec<u8>>,
}

impl AxtState {
    /// The state as `store` keeps it now.
    pub fn load(store: &Store) -> Result<AxtState> {
        let loaded = store.with_connection(|db| {
            let mut stmt = db.prepare("SELECT key, value FROM axt_state")?;
            let rows = stmt.query_map([], |r| Ok((r.get(0)?, r.get(1)?)))?;
            Ok(rows.collect::<rusqlite::Result<BTreeMap<String, Vec<u8>>>>()?)
        })?;
        Ok(AxtState {
            values: loaded.clone(),
            loaded,
        })
    }

    /// Writes what the library changed into `store`, as
    /// [`AxtState::commit_with`] without writes of the app's.
    pub fn commit(&mut self, store: &Store) -> Result<()> {
        self.commit_with(store, || Ok(()))
    }

    /// Writes what the library changed into `store`, with `also`, the
    /// app's writes of the same step, in one transaction: all of it or
    /// nothing, as the Dart core's `commit`.
    pub fn commit_with<T>(&mut self, store: &Store, also: impl FnOnce() -> Result<T>) -> Result<T> {
        let out = store.batch(|| {
            store.with_connection(|db| {
                for (key, value) in &self.values {
                    if self.loaded.get(key) == Some(value) {
                        continue;
                    }
                    db.execute(
                        "INSERT OR REPLACE INTO axt_state (key, value) VALUES (?, ?)",
                        rusqlite::params![key, value],
                    )?;
                }
                for key in self.loaded.keys() {
                    if self.values.contains_key(key) {
                        continue;
                    }
                    db.execute("DELETE FROM axt_state WHERE key = ?", [key])?;
                }
                Ok(())
            })?;
            also()
        })?;
        self.loaded = self.values.clone();
        Ok(out)
    }
}

impl AxtStore for AxtState {
    type Error = Infallible;

    fn read(&self, key: &str) -> std::result::Result<Option<Vec<u8>>, Infallible> {
        Ok(self.values.get(key).cloned())
    }

    fn write(&mut self, key: &str, value: &[u8]) -> std::result::Result<(), Infallible> {
        self.values.insert(key.to_string(), value.to_vec());
        Ok(())
    }

    fn delete(&mut self, key: &str) -> std::result::Result<(), Infallible> {
        self.values.remove(key);
        Ok(())
    }

    fn list(&self, prefix: &str) -> std::result::Result<Vec<String>, Infallible> {
        Ok(self
            .values
            .keys()
            .filter(|k| k.starts_with(prefix))
            .cloned()
            .collect())
    }

    fn transaction<T>(
        &mut self,
        body: impl FnOnce(&mut Self) -> std::result::Result<T, axt_protocol::Error>,
    ) -> std::result::Result<T, axt_protocol::Error> {
        let before = self.values.clone();
        let out = body(self);
        if out.is_err() {
            self.values = before;
        }
        out
    }
}
