//! Legacy copies over the paired connection of a sync session (ADR
//! 0066), as the Dart core's `legacy_transfer.dart` hands them over. The
//! desktop only hosts paired Devices, so only the hosting side is here:
//!
//! - a joining owner's Device posts its copy to `POST /legacy`, the
//!   notice in [`LEGACY_HEADER`], the copy as the body (none for a
//!   removal); the body is taken only once the head showed a copy wanted
//!   here ([`legacy::copy_wanted`]), and the answer is 200 when it was
//!   taken, 409 when it is not;
//! - as the owner, this Device names its copy or removal for the joiner
//!   in [`LEGACY_HEADER`] of its `/sync` answer, at every meeting while
//!   it is due, and hands the copy out at `GET /legacy`.
//!
//! Only on the paired host, for a Device proven by its key.

use std::path::{Path, PathBuf};

use base64::Engine;
use base64::engine::general_purpose::STANDARD as BASE64;
use serde_json::Value;
use sha2::{Digest, Sha256};

use crate::Result;
use crate::lan::{Request, Response};
use crate::legacy::{self, LegacyOffer};
use crate::store::Store;

/// Where Legacy copies go over the network.
pub const LEGACY_PATH: &str = "/legacy";

/// The notice of a copy or a removal, its JSON in base64, on a
/// `POST /legacy`, a `GET /legacy` answer and a `/sync` answer.
pub const LEGACY_HEADER: &str = "x-oldbrainfix-legacy";

/// The largest Legacy copy handed over or taken, as the Dart core's
/// `maxLegacyBytes`: a Backup with years of photos and recordings, and
/// still a bound on what a paired Device can put on this one's disk.
pub const MAX_LEGACY_BYTES: u64 = 4 << 30;

/// Where a Device keeps its own Legacy copy (`own`, `legacy/`) and the
/// copies it holds as someone's Legacy Contact (`held`, `legacy-held/`):
/// beside the database, in none of its Backups and never synced.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LegacyDirs {
    pub own: PathBuf,
    pub held: PathBuf,
}

impl LegacyDirs {
    /// The Legacy directories in the app's directory `app_dir`, made when
    /// missing.
    pub fn in_dir(app_dir: &Path) -> std::io::Result<LegacyDirs> {
        let dirs = LegacyDirs {
            own: app_dir.join("legacy"),
            held: app_dir.join("legacy-held"),
        };
        std::fs::create_dir_all(&dirs.own)?;
        std::fs::create_dir_all(&dirs.held)?;
        Ok(dirs)
    }
}

/// `notice` as [`LEGACY_HEADER`] carries it.
pub fn encode_notice(notice: &Value) -> String {
    BASE64.encode(notice.to_string())
}

/// The notice in `header`; none when it is none.
pub fn decode_notice(header: Option<&str>) -> Option<Value> {
    let bytes = BASE64.decode(header?.trim()).ok()?;
    serde_json::from_slice::<Value>(&bytes)
        .ok()
        .filter(Value::is_object)
}

/// The copy in `dir` for the Device `peer` ([`legacy::offer_for`]), when
/// it is no larger than [`MAX_LEGACY_BYTES`].
fn offer_for(store: &Store, peer: &str, dir: &Path) -> Result<Option<LegacyOffer>> {
    let Some(offer) = legacy::offer_for(store, peer, dir)? else {
        return Ok(None);
    };
    let length = std::fs::metadata(&offer.path)?.len();
    Ok((length <= MAX_LEGACY_BYTES).then_some(offer))
}

/// The notice this Device has for `peer`: of its copy or of a removal;
/// none when it has none.
pub fn notice_for(store: &Store, peer: &str, dirs: &LegacyDirs) -> Result<Option<Value>> {
    match offer_for(store, peer, &dirs.own)? {
        Some(offer) => Ok(Some(offer.notice)),
        None => legacy::removal_for(store, peer),
    }
}

/// Names the notice this Device has for `peer` in [`LEGACY_HEADER`] of
/// `response`, its answer to a `/sync`, as the Dart core's
/// `legacyAnswer`. Nothing is noted as sent: the contact's Device
/// fetches a copy it wants and ignores one it holds.
pub fn name_in_answer(
    store: &Store,
    response: &mut Response,
    peer: &str,
    dirs: &LegacyDirs,
) -> Result<()> {
    if response.status != 200 {
        return Ok(());
    }
    if let Some(notice) = notice_for(store, peer, dirs)? {
        response
            .headers
            .push((LEGACY_HEADER.to_string(), encode_notice(&notice)));
    }
    Ok(())
}

/// Where the body of a copy from `device` waits before it is taken: one
/// file per Device and way, in the held copies' directory, so a transfer
/// cut off is overwritten by the next.
fn spool_path(dir: &Path, way: &str, device: &str) -> PathBuf {
    let id = hex::encode(Sha256::digest(device.as_bytes()));
    dir.join(format!("{way}-{}.part", id.get(..16).unwrap_or_default()))
}

/// Answers `/legacy` from the paired Device `joiner`, proven by its key,
/// as the Dart core's `serveLegacy`: `GET` hands out the copy this Device
/// has for it, with its notice; `POST` takes a removal at once, and a
/// copy's head first: the body only for a copy wanted here, signed by
/// `joiner` itself, into the file [`Response::go_on`] names; then the
/// copy from that file.
pub fn serve(
    store: &Store,
    request: &Request,
    joiner: &str,
    dirs: &LegacyDirs,
) -> Result<Response> {
    if request.method == "GET" {
        let Some(offer) = offer_for(store, joiner, &dirs.own)? else {
            return Ok(Response::status(404));
        };
        let mut response = Response::streamed(offer.path);
        response
            .headers
            .push((LEGACY_HEADER.to_string(), encode_notice(&offer.notice)));
        return Ok(response);
    }
    if request.method != "POST" {
        return Ok(Response::status(404));
    }
    let Some(notice) = decode_notice(request.header(LEGACY_HEADER)) else {
        return Ok(Response::status(409));
    };
    // Only what the Device that proved itself signed: no Device hands
    // over another's notice.
    if notice.get("device").and_then(Value::as_str) != Some(joiner) {
        return Ok(Response::status(409));
    }
    let taken = match notice.get("legacy").and_then(Value::as_str) {
        Some("removed") => legacy::take_removal(store, &notice, &dirs.held)?,
        Some("copy") => match &request.body_file {
            None => {
                if !request.awaits_body() || !legacy::copy_wanted(store, &notice, &dirs.held)? {
                    return Ok(Response::status(409));
                }
                return Ok(Response::go_on(spool_path(&dirs.held, "pushed", joiner)));
            }
            Some(file) => legacy::take_copy(store, &notice, file, &dirs.held)?.is_some(),
        },
        _ => false,
    };
    Ok(Response::status(if taken { 200 } else { 409 }))
}

#[cfg(test)]
mod tests;
