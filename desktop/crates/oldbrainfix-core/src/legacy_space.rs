//! Legacy spaces (obf-1202, ADR 0066), as the Dart core's
//! `legacy_space.dart` opens them: a Legacy copy opened with its Legacy
//! Sheet becomes a space of its own on the contact's Device, the owner's
//! Backup restored into a store beside the contact's own, with full
//! rights and every lock open.
//!
//! A space is a store of its own under `legacy-open/` beside the
//! database, read and written here alone ([`Store::is_legacy_space`]): it
//! syncs and pairs with nobody, sends nothing in its owner's name, makes
//! no Backups, and its Routines and Reminders do not ring. It stays apart
//! from the contact's own Areas until one of its Areas is taken over
//! ([`take_over_area`]), and is gone once closed ([`close`]).

use std::path::{Path, PathBuf};

use chrono::{DateTime, Utc};
use serde_json::{Value, json};
use sha2::{Digest, Sha256};

use crate::backup::{self, EXTENSION};
use crate::entry::{dart_iso, parse_time};
use crate::legacy::{self, HeldLegacy};
use crate::packs::{OpenedPack, PackAdded, item_keys};
use crate::profile::OwnProfile;
use crate::routines::OWN_SOUND_KIND;
use crate::schedule::WallClock;
use crate::signing::SigningKey;
use crate::store::{Clock, LEGACY_SPACE_KEY, Store};
use crate::{Error, Result};

/// The file name of a space's database in its directory.
pub const DATABASE: &str = "space.db";

/// The local setting of the contact's store that lists a space, before
/// its id.
const OPEN_PREFIX: &str = "legacyOpen:";

/// Where the spaces lie beside the database in `app_dir`, made when
/// missing.
pub fn spaces_in(app_dir: &Path) -> std::io::Result<PathBuf> {
    let dir = app_dir.join("legacy-open");
    std::fs::create_dir_all(&dir)?;
    Ok(dir)
}

/// A Legacy copy opened into a space of its own, as the Dart core's
/// `LegacySpace`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LegacySpace {
    /// Its directory's name under `legacy-open/`: one per copy, the same
    /// for the same copy opened again.
    pub id: String,
    /// The Profile id of the person whose Backup it is.
    pub owner: String,
    /// Their name, as their own Profile in the Backup had it: the space
    /// shows as "Legacy of `<name>`".
    pub name: String,
    /// When the Backup in it was made.
    pub created: DateTime<Utc>,
    /// When it was opened here.
    pub opened: DateTime<Utc>,
    /// Where its database lies ([`open_store`]).
    pub path: PathBuf,
}

/// The id of the space of `owner`'s copy made `created`.
fn space_id(owner: &str, created: DateTime<Utc>) -> String {
    let hash = hex::encode(Sha256::digest(
        format!("{owner}\n{}", dart_iso(created)).as_bytes(),
    ));
    hash.get(..16).unwrap_or_default().to_string()
}

/// The space `id` opened here, when its database is in `dir`.
pub fn space(store: &Store, id: &str, dir: &Path) -> Result<Option<LegacySpace>> {
    let Some(raw) = store.local_setting(&format!("{OPEN_PREFIX}{id}"))? else {
        return Ok(None);
    };
    let Ok(json) = serde_json::from_str::<Value>(&raw) else {
        return Ok(None);
    };
    let text = |key: &str| json.get(key).and_then(Value::as_str);
    let (Some(created), Some(name), Some(opened), Some(owner)) =
        (text("created"), text("name"), text("opened"), text("owner"))
    else {
        return Ok(None);
    };
    let path = dir.join(id).join(DATABASE);
    let (Ok(created), Ok(opened)) = (parse_time(created), parse_time(opened)) else {
        return Ok(None);
    };
    if !path.is_file() {
        return Ok(None);
    }
    Ok(Some(LegacySpace {
        id: id.to_string(),
        owner: owner.to_string(),
        name: name.to_string(),
        created,
        opened,
        path,
    }))
}

/// Every space opened here whose database is in `dir`, by id.
pub fn spaces(store: &Store, dir: &Path) -> Result<Vec<LegacySpace>> {
    let mut out = Vec::new();
    for (key, _) in store.local_settings_with_prefix(OPEN_PREFIX)? {
        if let Some(id) = key.strip_prefix(OPEN_PREFIX)
            && let Some(space) = space(store, id, dir)?
        {
            out.push(space);
        }
    }
    Ok(out)
}

/// Opens the copy `held` with the Legacy Sheet's `sheet_code`, as typed
/// or scanned, into a space of its own in `dir` ([`spaces_in`]), as the
/// Dart core's `openLegacySpace`: the Backup in it restored by its
/// content key ([`backup::restore_content`]) into a new store on `clock`
/// under a new key of its own from `new_key`, marked as a Legacy space
/// before it is put in place. The refusals of [`legacy::open`]; nothing
/// is left in `dir` then. The same copy opened again is the space opened
/// before, as it is now.
pub fn open(
    store: &Store,
    held: &HeldLegacy,
    sheet_code: &str,
    dir: &Path,
    clock: Clock,
    new_key: impl FnOnce() -> Result<SigningKey>,
) -> Result<LegacySpace> {
    let backup = dir.join(format!(
        "{}.{EXTENSION}",
        space_id(&held.owner, held.created)
    ));
    let opened = legacy::open(store, held, sheet_code, &backup)?;
    let made = open_into(store, held, dir, &opened, clock, new_key);
    if backup.exists() {
        std::fs::remove_file(&backup)?;
    }
    made
}

/// [`open`] once the copy is `opened`.
fn open_into(
    store: &Store,
    held: &HeldLegacy,
    dir: &Path,
    opened: &legacy::OpenedLegacy,
    clock: Clock,
    new_key: impl FnOnce() -> Result<SigningKey>,
) -> Result<LegacySpace> {
    let id = space_id(&held.owner, held.created);
    if let Some(open) = space(store, &id, dir)? {
        return Ok(open);
    }
    let building = dir.join(format!("{id}.part"));
    if building.exists() {
        std::fs::remove_dir_all(&building)?;
    }
    std::fs::create_dir_all(&building)?;
    let target = dir.join(&id);
    let made = restore_into(held, &building, opened, clock, new_key)
        .and_then(|name| put_in_place(&building, &target).map(|()| name));
    let name = match made {
        Ok(name) => name,
        Err(e) => {
            let _ = std::fs::remove_dir_all(&building);
            return Err(e);
        }
    };
    let at = store.now();
    store.set_local_setting(
        &format!("{OPEN_PREFIX}{id}"),
        &json!({
            "created": dart_iso(held.created),
            "name": name,
            "opened": dart_iso(at),
            "owner": held.owner,
        })
        .to_string(),
    )?;
    Ok(LegacySpace {
        id,
        owner: held.owner.clone(),
        name,
        created: held.created,
        opened: at,
        path: target.join(DATABASE),
    })
}

/// Moves the space made in `building` to `target`. A space whose listing
/// was lost goes, as it was never opened.
fn put_in_place(building: &Path, target: &Path) -> Result<()> {
    if target.exists() {
        std::fs::remove_dir_all(target)?;
    }
    std::fs::rename(building, target)?;
    Ok(())
}

/// Restores the Backup `opened` into a new space's store in `building`
/// and marks it; the owner's name. The store is closed on return.
fn restore_into(
    held: &HeldLegacy,
    building: &Path,
    opened: &legacy::OpenedLegacy,
    clock: Clock,
    new_key: impl FnOnce() -> Result<SigningKey>,
) -> Result<String> {
    let space = Store::open(&building.join(DATABASE), clock, new_key)?;
    backup::restore_content(&space, &opened.backup_path, &opened.content_key)?;
    let name = OwnProfile::new(&space)
        .get()?
        .map(|p| p.name)
        .unwrap_or_default();
    space.set_local_setting(
        LEGACY_SPACE_KEY,
        &json!({
            "created": dart_iso(held.created),
            "owner": held.owner,
        })
        .to_string(),
    )?;
    Ok(name)
}

/// The store of `space` on `clock`, to browse and change as any store,
/// as the Dart core's `openLegacySpaceStore`; the app starts no sync,
/// pairing or alarms from it, and the core refuses them
/// ([`Store::is_legacy_space`]). An error for a database that is no
/// Legacy space.
pub fn open_store(space: &LegacySpace, clock: Clock) -> Result<Store> {
    let store = Store::open(&space.path, clock, || {
        Err(Error::Invalid("a Legacy space has its key".into()))
    })?;
    if !store.is_legacy_space()? {
        return Err(Error::Invalid(format!(
            "{} is no Legacy space",
            space.path.display()
        )));
    }
    Ok(store)
}

/// Closes `space` for good, as the Dart core's `closeLegacySpace`: its
/// files are deleted and it is listed no more. Its store must be closed
/// first. The copy it was opened from stays held, and opens again with
/// the Sheet.
pub fn close(store: &Store, space: &LegacySpace) -> Result<()> {
    if let Some(dir) = space.path.parent()
        && dir.exists()
    {
        std::fs::remove_dir_all(dir)?;
    }
    store.remove_local_setting(&format!("{OPEN_PREFIX}{}", space.id))
}

/// Takes the Area `area_id` of the Legacy space `space` over into `own`,
/// the contact's own store, as the Dart core's `takeOverArea`: a new
/// Area of its name, as a Pack is added and claimed
/// ([`Store::add_pack`]), its Notes and its Topics' Notes
/// ([`Store::pack_of_area`]) as new Notes of `own`, Logins with their
/// passwords and one-time codes, with their photos, recordings and
/// attached files, which are copied over first, each checked against its
/// hash. Its Routines, Reminders and Frogs stay in the space: they are
/// the owner's days, and would ring in `own`. A birthday Routine comes
/// with its Note, its mark and its sound of one's own (obf-1390, ADR
/// 0076): the birthday is the Person's, not the owner's day.
/// `wall_clock`, `suffix` and `no_area` as for [`Store::add_pack`]. The
/// space stays as it was.
pub fn take_over_area(
    own: &Store,
    space: &Store,
    area_id: &str,
    wall_clock: &WallClock,
    suffix: &str,
    no_area: &str,
) -> Result<PackAdded> {
    if !space.is_legacy_space()? || own.is_legacy_space()? {
        return Err(Error::Invalid(
            "an Area is taken over from a Legacy space".into(),
        ));
    }
    let pack = space.pack_of_area(area_id)?;
    let mut ticks = pack.all_keys();
    for (i, note) in pack.notes.iter().enumerate() {
        for (j, routine) in note.routines.iter().enumerate() {
            if routine.birthday.is_none() {
                ticks.remove(&item_keys::routine(i, j));
            }
        }
        ticks.remove(&item_keys::frog(i));
    }
    for note in pack.picked(&ticks).notes {
        for (kind, files) in [
            ("photo", &note.photos),
            ("audio", &note.recordings),
            ("file", &note.attachments),
        ] {
            for file in files.iter().filter(|f| f.has_file) {
                let kept = match space.blob(kind, &file.hash) {
                    Some(bytes) => own.put_blob(kind, &file.hash, &bytes)?,
                    None => false,
                };
                if !kept {
                    return Err(Error::Invalid(format!(
                        "{kind}/{} is not in the space",
                        file.hash
                    )));
                }
            }
        }
        for routine in &note.routines {
            let Some(sound) = routine.ring.as_ref().and_then(|ring| ring.own.as_ref()) else {
                continue;
            };
            let kept = match space.blob(OWN_SOUND_KIND, &sound.hash) {
                Some(bytes) => own.put_blob(OWN_SOUND_KIND, &sound.hash, &bytes)?,
                None => false,
            };
            if !kept {
                return Err(Error::Invalid(format!(
                    "{OWN_SOUND_KIND}/{} is not in the space",
                    sound.hash
                )));
            }
        }
    }
    own.add_pack(
        &OpenedPack {
            pack,
            from: None,
            from_kept: false,
        },
        &ticks,
        true,
        wall_clock,
        suffix,
        no_area,
    )
}

#[cfg(test)]
mod tests;
