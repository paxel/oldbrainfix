//! Joining another Device's LAN host by its pair code (ADR 0003), as the
//! Dart core's `lanSync` does: the desktop types the code a phone shows,
//! since it has no camera for the QR. The host's certificate must be the
//! one the code names before anything is sent; then `GET /vector`,
//! `POST /sync` with what the host lacks and this Device's own
//! certificate's fingerprint, and the photos and voice recordings both
//! ways. A host that invites this Device to a Shared Area (ADR 0013)
//! gets nothing of its own but its Profile; the other way round, this
//! Device inviting a host, is not offered here.
//!
//! A paired Device's host is joined the same way without a code
//! (obf-1297, [`sync_paired_device`]), as the Dart core's `pairedSync`:
//! the certificate pinned for it, and this Device's proof over the
//! host's nonce in every request instead of a PIN.

use std::collections::{HashMap, HashSet};
use std::io::{BufRead, BufReader, Read, Write};
use std::net::{IpAddr, SocketAddr, TcpStream, ToSocketAddrs};
use std::sync::Arc;
use std::time::Duration;

use parking_lot::Mutex;
use rustls::client::danger::{HandshakeSignatureValid, ServerCertVerified, ServerCertVerifier};
use rustls::crypto::{WebPkiSupportedAlgorithms, verify_tls12_signature, verify_tls13_signature};
use rustls::pki_types::{CertificateDer, ServerName, UnixTime};
use rustls::{DigitallySignedStruct, SignatureScheme};
use serde_json::Value;

use crate::lan::{
    DEVICE_HEADER, FORMAT_HEADER, FormatRange, INVITE_HEADER, Joining, MAX_BLOB_BYTES,
    MAX_ENTRIES_BYTES, NONCE_HEADER, OWN_FORMATS, PIN_HEADER, PROOF_HEADER, PairInfo, Session,
    TYPED_FINGERPRINT_BYTES, apply_answer_as, fingerprint_of, is_private_host, paired_proof_bytes,
    sync_request_as,
};
use crate::pairing::PairedDevice;
use crate::store::Store;
use crate::successor::SUCCESSOR_HEADER;
use crate::sync::{UpdateNeeded, split_blob_ref};
use crate::{Error, Result};

/// Why a sync did not happen, as the Dart core's `SyncFailure`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SyncFailure {
    /// The code names no address on a local network.
    NotPrivate,
    /// Nobody answered at the address.
    Unreachable,
    /// The certificate was not the one the code named.
    WrongHost,
    WrongPin,
    /// Too many wrong PINs: the host has to start again.
    Locked,
    /// The host said no to this Device.
    Declined,
    /// The two Devices share no wire format, and this one is the older:
    /// this app needs an update (ADR 0019).
    UpdateHere,
    /// The two Devices share no wire format, and the other one is the
    /// older: the app there needs an update.
    UpdateThere,
    /// Anything else went wrong on the way.
    Failed,
}

/// What a sync did.
#[derive(Debug, Clone)]
pub struct JoinResult {
    pub session: Session,
    pub entries_sent: usize,
    pub blobs_sent: usize,
    pub blobs_received: usize,
}

/// How long connecting may take.
pub const CONNECT_TIMEOUT: Duration = Duration::from_secs(20);

/// How long connecting to a paired Device on its own may take, as the
/// Dart core's `quickPairedSync`: it is tried again later anyway.
pub const PAIRED_CONNECT_TIMEOUT: Duration = Duration::from_secs(5);

/// How long a paired host may stay silent within an answer: it asks
/// nobody, and the app waits for a join under way when it quits.
pub const PAIRED_ANSWER_TIMEOUT: Duration = Duration::from_secs(60);

/// How long an answer may take. `POST /sync` has no limit: the host
/// holds it while its user is asked, and the join waits as long as that
/// question is open (obf-1171); it ends when the host refuses or stops.
pub const ANSWER_TIMEOUT: Duration = Duration::from_secs(300);

fn failed(failure: SyncFailure) -> Error {
    Error::Sync(failure)
}

/// Whether a certificate's fingerprint `actual` is the one the code
/// named, as the Dart core's `fingerprintMatches`: all of it from a QR,
/// its first bytes from a typed code.
pub fn fingerprint_matches(actual: &[u8], expected: &[u8]) -> bool {
    expected.len() >= TYPED_FINGERPRINT_BYTES
        && expected.len() <= actual.len()
        && actual.starts_with(expected)
}

/// Joins the host the pair code `info` names and syncs both ways:
/// entries, then photos and voice recordings. This Device goes by
/// `name`. After a session the host is remembered as a paired Device,
/// with the whole fingerprint of its certificate. Fails with
/// [`Error::Sync`]; an address outside the local network is refused
/// before anything is sent. The host may hold `POST /sync` while its
/// user is asked; this blocks meanwhile, so it runs off the window's
/// thread.
pub fn lan_sync(store: &Store, info: &PairInfo, name: &str) -> Result<JoinResult> {
    if !is_private_host(&info.host) {
        return Err(failed(SyncFailure::NotPrivate));
    }
    let address: IpAddr = info
        .host
        .parse()
        .map_err(|_| failed(SyncFailure::NotPrivate))?;
    // So the host can join this Device the other way round later.
    store.tls_identity()?;
    let client = Client::new(
        SocketAddr::new(address, info.port),
        &info.fingerprint,
        Some(info.pin.clone()),
        CONNECT_TIMEOUT,
    )?;
    sync_with(
        store,
        &client,
        name,
        &info.pin,
        Peer {
            expected: None,
            at: Some((info.host.clone(), info.port)),
            fingerprint: &info.fingerprint,
        },
        &|| {},
    )
}

/// Joins the paired host of `device` at `host` and `port` on its own,
/// as the Dart core's `pairedSync` (obf-1297): [`reach_paired`], then
/// [`PairedReached::sync`].
pub fn paired_sync(
    store: &Store,
    device: &PairedDevice,
    host: &str,
    port: u16,
    name: &str,
) -> Result<JoinResult> {
    reach_paired(store, device, host, port)?.sync(store, name)
}

/// A paired host that answered with a nonce, ready to sync.
pub struct PairedReached {
    client: Client,
    device: String,
    pinned: Vec<u8>,
    /// Where it was found, unless at its address by hand.
    at: Option<(String, u16)>,
}

/// Reaches the paired host of `device` at `host` and `port`: its
/// certificate must be the one pinned for it, and it hands out the
/// nonce every request then carries this Device's proof over, instead
/// of a PIN. Reached only on the local network or at its address by
/// hand, which is not kept as where it was found. Gives up soon on a
/// Device that does not answer; it is tried again later anyway.
pub fn reach_paired(
    store: &Store,
    device: &PairedDevice,
    host: &str,
    port: u16,
) -> Result<PairedReached> {
    if !store.may_reach_paired(device, host)? {
        return Err(failed(SyncFailure::NotPrivate));
    }
    let pinned = hex::decode(&device.fingerprint)
        .ok()
        .filter(|f| f.len() == 32)
        .ok_or_else(|| failed(SyncFailure::WrongHost))?;
    let address = (host, port)
        .to_socket_addrs()
        .ok()
        .and_then(|mut all| all.next())
        .ok_or_else(|| failed(SyncFailure::Unreachable))?;
    // So the host can join this Device the other way round later.
    store.tls_identity()?;
    let mut client = Client::new(address, &pinned, None, PAIRED_CONNECT_TIMEOUT)?;
    client.answer_timeout = PAIRED_ANSWER_TIMEOUT;
    let challenge = client
        .call("GET", "/challenge", None)?
        .ok_or_else(|| failed(SyncFailure::Failed))?;
    let nonce = serde_json::from_slice::<Value>(&challenge.body)
        .ok()
        .and_then(|v| v.get("nonce").and_then(Value::as_str).map(str::to_string))
        .filter(|n| !n.is_empty())
        .ok_or_else(|| failed(SyncFailure::Failed))?;
    let proof = store
        .signing_key()?
        .sign(&paired_proof_bytes(&device.id, &nonce));
    client.headers = vec![
        (DEVICE_HEADER, store.device_id()?),
        (NONCE_HEADER, nonce),
        (PROOF_HEADER, proof),
    ];
    // A restored Device is taken as its predecessor's successor on its
    // first request (obf-1169).
    if let Some(statement) = store.successor_statement()? {
        client.headers.push((SUCCESSOR_HEADER, statement.header()));
    }
    let at = (!store.is_hand_address(device, host)?).then(|| (host.to_string(), port));
    Ok(PairedReached {
        client,
        device: device.id.clone(),
        pinned,
        at,
    })
}

impl PairedReached {
    /// Syncs both ways with the host reached, as this Device named `name`.
    pub fn sync(&self, store: &Store, name: &str) -> Result<JoinResult> {
        self.sync_moving(store, name, &|| {})
    }

    /// [`PairedReached::sync`], `moving` hearing once that entries go one
    /// way or the other (obf-1368), not when there is nothing to exchange.
    pub fn sync_moving(&self, store: &Store, name: &str, moving: &dyn Fn()) -> Result<JoinResult> {
        sync_with(
            store,
            &self.client,
            name,
            "",
            Peer {
                expected: Some(&self.device),
                at: self.at.clone(),
                fingerprint: &self.pinned,
            },
            moving,
        )
    }
}

/// Syncs with the paired `device` now, trying in turn where mDNS
/// `found` it, its address by hand and where it was last
/// ([`Store::paired_addresses`]); the first that answers counts. `moving`
/// hears once that entries go one way or the other (obf-1368), not while
/// an address is tried or when there is nothing to exchange. An update
/// needed ends the tries at once. The entry point of Sync now on the
/// desktop (obf-1297, obf-1298).
pub fn sync_paired_device(
    store: &Store,
    device: &PairedDevice,
    found: &[(String, u16)],
    name: &str,
    moving: &dyn Fn(),
) -> Result<JoinResult> {
    let addresses = store.paired_addresses(device, found)?;
    sync_at(store, device, &addresses, name, moving)
}

/// [`sync_paired_device`] only where mDNS `found` the paired `device`:
/// automatic sync never tries an address on the off chance that the
/// Device is there (obf-1365).
pub fn sync_found_device(
    store: &Store,
    device: &PairedDevice,
    found: &[(String, u16)],
    name: &str,
    moving: &dyn Fn(),
) -> Result<JoinResult> {
    sync_at(store, device, found, name, moving)
}

/// Syncs with the paired `device` at the first of `addresses` that
/// answers.
fn sync_at(
    store: &Store,
    device: &PairedDevice,
    addresses: &[(String, u16)],
    name: &str,
    moving: &dyn Fn(),
) -> Result<JoinResult> {
    let mut last = failed(SyncFailure::Unreachable);
    for (host, port) in addresses.iter().cloned() {
        let tried = reach_paired(store, device, &host, port)
            .and_then(|reached| reached.sync_moving(store, name, moving));
        match tried {
            Ok(done) => return Ok(done),
            Err(Error::Sync(failure @ (SyncFailure::UpdateHere | SyncFailure::UpdateThere))) => {
                return Err(failed(failure));
            }
            Err(e) => last = e,
        }
    }
    Err(last)
}

/// The host a session goes to: the Device it must be, where it was
/// reached, and the certificate pinned for it.
struct Peer<'a> {
    expected: Option<&'a str>,
    at: Option<(String, u16)>,
    fingerprint: &'a [u8],
}

/// The session after the host answered: `GET /vector`, `POST /sync`
/// with what the host lacks, then the blobs. A host naming another
/// Device than `expected` is not the one paired; after the session the
/// host is remembered, found `at` when that is known.
fn sync_with(
    store: &Store,
    client: &Client,
    name: &str,
    pin: &str,
    peer: Peer,
    moving: &dyn Fn(),
) -> Result<JoinResult> {
    let Peer {
        expected,
        at,
        fingerprint,
    } = peer;
    let vector = client
        .call("GET", "/vector", None)?
        .ok_or_else(|| failed(SyncFailure::Failed))?;
    // The newest format both speak; sharing none, nothing is sent.
    let host_formats = FormatRange::parse(vector.header(FORMAT_HEADER));
    if host_formats.common(OWN_FORMATS).is_none() {
        return Err(failed(update_failure(
            host_formats.update_needed(OWN_FORMATS),
        )));
    }
    let host_device = vector.header(DEVICE_HEADER).unwrap_or_default().to_string();
    // The certificate is the pinned one; a host naming another Device
    // all the same is not the one paired.
    if expected.is_some_and(|id| id != host_device) {
        return Err(failed(SyncFailure::WrongHost));
    }
    let host_vector: HashMap<String, i64> =
        serde_json::from_slice(&vector.body).map_err(|_| failed(SyncFailure::Failed))?;
    let invited = vector.header(INVITE_HEADER) == Some("1");
    // A Device of this one's own group is no other person to be invited by.
    if invited && store.is_own_device(&host_device)? {
        return Err(failed(SyncFailure::Declined));
    }
    let shared = invited || store.is_shared_peer(&host_device)?;
    let joining = if invited {
        Joining::Invited
    } else {
        Joining::Plain
    };
    let request = sync_request_as(store, &host_vector, name, &host_device, pin, joining)?;
    let sends = request
        .get("entries")
        .and_then(Value::as_array)
        .is_some_and(|entries| !entries.is_empty());
    let own = store.version_vector()?;
    let brings = host_vector
        .iter()
        .any(|(device, seq)| *seq > own.get(device).copied().unwrap_or(0));
    if sends || brings {
        moving();
    }
    let sent = client
        .call("POST", "/sync", Some(request.to_string().into_bytes()))?
        .ok_or_else(|| failed(SyncFailure::Failed))?;
    let answer: Value =
        serde_json::from_slice(&sent.body).map_err(|_| failed(SyncFailure::Failed))?;
    if let Some(area) = answer
        .get("invite")
        .and_then(|i| i.get("area"))
        .and_then(Value::as_str)
        && store.refuses_invite(area)?
    {
        return Err(failed(SyncFailure::Declined));
    }
    let session = apply_answer_as(store, &answer, shared, None)?;
    if !session.peer.is_empty() {
        let seen = client.seen().unwrap_or_else(|| fingerprint.to_vec());
        let (host, port) = at.map_or((None, None), |(h, p)| (Some(h), Some(p)));
        store.remember_device(&PairedDevice {
            id: session.peer.clone(),
            name: session.name.clone(),
            fingerprint: hex::encode(seen),
            host,
            port,
            last_sync: store.now(),
            shared,
        })?;
        // The host took in everything beyond its vector, as it answered.
        store.note_held_by(&session.peer, &host_vector)?;
        let mine: HashMap<String, i64> = request
            .get("vector")
            .and_then(|v| serde_json::from_value(v.clone()).ok())
            .unwrap_or_default();
        store.note_held_by(&session.peer, &mine)?;
        store.update_no_longer_needed(&session.peer)?;
    }

    // The entries are in; whatever happens to the blobs now, the next
    // sync fetches what is still missing.
    let areas = if shared {
        Some(store.areas_shared_with(&session.peer)?)
    } else {
        None
    };
    let mut counts = (0, 0);
    match swap_blobs(store, client, &answer, areas.as_ref(), &mut counts) {
        // Counted what landed; the rest waits for the next sync.
        Ok(()) | Err(Error::Sync(_)) => {}
        Err(e) => return Err(e),
    }
    Ok(JoinResult {
        session,
        entries_sent: request
            .get("entries")
            .and_then(Value::as_array)
            .map_or(0, Vec::len),
        blobs_received: counts.0,
        blobs_sent: counts.1,
    })
}

/// Fetches the blobs this Device lacks and sends those the host wants,
/// from another person's Device only those of the `areas` it shares,
/// counting both into `counts` (in, out) as they land.
fn swap_blobs(
    store: &Store,
    client: &Client,
    answer: &Value,
    areas: Option<&HashSet<String>>,
    counts: &mut (usize, usize),
) -> Result<()> {
    let allowed = |reference: &str| match areas {
        Some(areas) => store.blob_in(reference, areas),
        None => Ok(true),
    };
    for reference in store.missing_blobs()? {
        if !allowed(&reference)? {
            continue;
        }
        let Some(got) = client.call("GET", &format!("/blob/{reference}"), None)? else {
            continue;
        };
        let (kind, hash) = split_blob_ref(&reference);
        if store.put_blob(kind, hash, &got.body)? {
            counts.0 = counts.0.saturating_add(1);
        }
    }
    let wanted = answer.get("wantBlobs").and_then(Value::as_array);
    for reference in wanted.into_iter().flatten().filter_map(Value::as_str) {
        if !allowed(reference)? {
            continue;
        }
        let (kind, hash) = split_blob_ref(reference);
        let Some(bytes) = store.blob(kind, hash) else {
            continue;
        };
        client.call("POST", &format!("/blob/{reference}"), Some(bytes))?;
        counts.1 = counts.1.saturating_add(1);
    }
    Ok(())
}

fn update_failure(update: UpdateNeeded) -> SyncFailure {
    match update {
        UpdateNeeded::Here => SyncFailure::UpdateHere,
        UpdateNeeded::There => SyncFailure::UpdateThere,
    }
}

/// One answer: its headers by lower-case name, and its body.
struct Answer {
    headers: Vec<(String, String)>,
    body: Vec<u8>,
}

impl Answer {
    fn header(&self, name: &str) -> Option<&str> {
        self.headers
            .iter()
            .find(|(k, _)| k.eq_ignore_ascii_case(name))
            .map(|(_, v)| v.as_str())
    }
}

/// HTTPS to the host, one connection per request, its certificate pinned.
struct Client {
    address: SocketAddr,
    /// The PIN of a code; none in a paired session, which carries
    /// [`Client::headers`] instead.
    pin: Option<String>,
    /// The paired Device's headers over the host's nonce.
    headers: Vec<(&'static str, String)>,
    connect_timeout: Duration,
    /// How long an answer other than to `POST /sync` may take.
    answer_timeout: Duration,
    config: Arc<rustls::ClientConfig>,
    seen: Arc<Mutex<Option<Vec<u8>>>>,
}

impl Client {
    fn new(
        address: SocketAddr,
        fingerprint: &[u8],
        pin: Option<String>,
        connect_timeout: Duration,
    ) -> Result<Client> {
        #[expect(
            deprecated,
            reason = "the cipher suites the phone's TLS speaks, as before"
        )]
        let provider = Arc::new(rustls::crypto::ring::default_provider());
        let seen = Arc::new(Mutex::new(None));
        let verifier = Pinned {
            expected: fingerprint.to_vec(),
            seen: seen.clone(),
            algorithms: provider.signature_verification_algorithms,
        };
        let config = rustls::ClientConfig::builder_with_provider(provider)
            .with_safe_default_protocol_versions()
            .map_err(|e| Error::Invalid(format!("tls: {e}")))?
            .dangerous()
            .with_custom_certificate_verifier(Arc::new(verifier))
            .with_no_client_auth();
        Ok(Client {
            address,
            pin,
            headers: Vec::new(),
            connect_timeout,
            answer_timeout: ANSWER_TIMEOUT,
            config: Arc::new(config),
            seen,
        })
    }

    /// The whole fingerprint of the certificate the host showed, once it
    /// matched.
    fn seen(&self) -> Option<Vec<u8>> {
        self.seen.lock().clone()
    }

    /// One request; none for a blob the host does not hold. A refusal
    /// fails as what it says.
    fn call(&self, method: &str, path: &str, body: Option<Vec<u8>>) -> Result<Option<Answer>> {
        let (status, answer) = match self.exchange(method, path, body.as_deref()) {
            Ok(done) => done,
            Err(Broken::Connect) => return Err(failed(SyncFailure::Unreachable)),
            // Refused at the handshake: another certificate than the
            // code names, unless it matched and broke later.
            Err(Broken::Tls) if self.seen().is_none() => {
                return Err(failed(SyncFailure::WrongHost));
            }
            Err(_) => return Err(failed(SyncFailure::Failed)),
        };
        if status == 403 {
            let text = String::from_utf8_lossy(&answer.body);
            let failure = if text.contains("locked") {
                SyncFailure::Locked
            } else if text.contains("declined") {
                SyncFailure::Declined
            } else if text.contains("refusal") {
                update_failure(
                    FormatRange::parse(answer.header(FORMAT_HEADER)).update_needed(OWN_FORMATS),
                )
            } else if self.pin.is_some() {
                SyncFailure::WrongPin
            } else {
                // No PIN to be wrong for a paired Device: the host said no.
                SyncFailure::Declined
            };
            return Err(failed(failure));
        }
        // A blob the log mentions but nobody holds: skipped, never failed on.
        if status == 404 && path.starts_with("/blob/") {
            return Ok(None);
        }
        if status != 200 {
            return Err(failed(SyncFailure::Failed));
        }
        Ok(Some(answer))
    }

    fn exchange(
        &self,
        method: &str,
        path: &str,
        body: Option<&[u8]>,
    ) -> std::result::Result<(u16, Answer), Broken> {
        let sock = TcpStream::connect_timeout(&self.address, self.connect_timeout)
            .map_err(|_| Broken::Connect)?;
        let broken = |e: std::io::Error| {
            let tls = e
                .get_ref()
                .is_some_and(|inner| inner.downcast_ref::<rustls::Error>().is_some());
            if tls { Broken::Tls } else { Broken::Io }
        };
        // The one request the host's question holds waits for it; the
        // paired host asks nobody.
        let held = method == "POST" && path == "/sync" && self.pin.is_some();
        sock.set_read_timeout((!held).then_some(self.answer_timeout))
            .map_err(broken)?;
        sock.set_write_timeout(Some(CONNECT_TIMEOUT))
            .map_err(broken)?;
        sock.set_nodelay(true).map_err(broken)?;
        let name = ServerName::IpAddress(self.address.ip().into());
        let conn =
            rustls::ClientConnection::new(self.config.clone(), name).map_err(|_| Broken::Tls)?;
        let mut tls = rustls::StreamOwned::new(conn, sock);
        let body = body.unwrap_or_default();
        let mut head = format!(
            "{method} {path} HTTP/1.1\r\nHost: {}\r\nConnection: close\r\nContent-Length: {}\r\n{FORMAT_HEADER}: {}\r\n",
            self.address,
            body.len(),
            OWN_FORMATS.encode(),
        );
        if let Some(pin) = &self.pin {
            head.push_str(&format!("{PIN_HEADER}: {pin}\r\n"));
        }
        for (name, value) in &self.headers {
            head.push_str(&format!("{name}: {value}\r\n"));
        }
        if !body.is_empty() && !path.starts_with("/blob/") {
            head.push_str("Content-Type: application/json\r\n");
        }
        head.push_str("\r\n");
        tls.write_all(head.as_bytes()).map_err(broken)?;
        tls.write_all(body).map_err(broken)?;
        tls.flush().map_err(broken)?;
        // A blob may weigh more than a sync body (ADR 0003, 0047).
        let limit = if path.starts_with("/blob/") {
            MAX_BLOB_BYTES
        } else {
            MAX_ENTRIES_BYTES
        };
        read_answer(&mut BufReader::new(tls), limit).map_err(broken)
    }
}

/// How a request broke on the way.
enum Broken {
    /// Nobody took the connection.
    Connect,
    /// The handshake or the encryption refused.
    Tls,
    Io,
}

/// Reads one answer: by its length, in chunks, or up to the end, never
/// more than `limit` bytes.
fn read_answer<R: BufRead>(reader: &mut R, limit: usize) -> std::io::Result<(u16, Answer)> {
    let mut line = String::new();
    reader.read_line(&mut line)?;
    let status: u16 = line
        .split_whitespace()
        .nth(1)
        .and_then(|s| s.parse().ok())
        .ok_or_else(|| std::io::Error::other("no status"))?;
    let mut headers = Vec::new();
    loop {
        let mut line = String::new();
        if reader.read_line(&mut line)? == 0 {
            break;
        }
        let line = line.trim_end_matches(['\r', '\n']);
        if line.is_empty() {
            break;
        }
        if let Some((k, v)) = line.split_once(':') {
            headers.push((k.trim().to_lowercase(), v.trim().to_string()));
        }
    }
    let answer = Answer {
        headers,
        body: Vec::new(),
    };
    let chunked = answer
        .header("transfer-encoding")
        .is_some_and(|v| v.to_lowercase().contains("chunked"));
    let length: Option<usize> = answer.header("content-length").and_then(|v| v.parse().ok());
    let body = if chunked {
        crate::lan::read_chunked(reader, limit)?.ok_or_else(|| std::io::Error::other("too long"))?
    } else if let Some(length) = length {
        if length > limit {
            return Err(std::io::Error::other("too long"));
        }
        let mut body = vec![0u8; length];
        reader.read_exact(&mut body)?;
        body
    } else {
        let mut body = Vec::new();
        let read = reader
            .take((limit as u64).saturating_add(1))
            .read_to_end(&mut body);
        // A host that closes without saying goodbye still said it all.
        if let Err(e) = read
            && body.is_empty()
        {
            return Err(e);
        }
        if body.len() > limit {
            return Err(std::io::Error::other("too long"));
        }
        body
    };
    Ok((status, Answer { body, ..answer }))
}

/// Takes the host's certificate only when its fingerprint is the one the
/// code named; the handshake's signatures are checked as usual.
#[derive(Debug)]
struct Pinned {
    expected: Vec<u8>,
    seen: Arc<Mutex<Option<Vec<u8>>>>,
    algorithms: WebPkiSupportedAlgorithms,
}

impl ServerCertVerifier for Pinned {
    fn verify_server_cert(
        &self,
        end_entity: &CertificateDer<'_>,
        _intermediates: &[CertificateDer<'_>],
        _server_name: &ServerName<'_>,
        _ocsp_response: &[u8],
        _now: UnixTime,
    ) -> std::result::Result<ServerCertVerified, rustls::Error> {
        let actual = fingerprint_of(end_entity.as_ref());
        if !fingerprint_matches(&actual, &self.expected) {
            return Err(rustls::Error::InvalidCertificate(
                rustls::CertificateError::ApplicationVerificationFailure,
            ));
        }
        *self.seen.lock() = Some(actual);
        Ok(ServerCertVerified::assertion())
    }

    fn verify_tls12_signature(
        &self,
        message: &[u8],
        cert: &CertificateDer<'_>,
        dss: &DigitallySignedStruct,
    ) -> std::result::Result<HandshakeSignatureValid, rustls::Error> {
        verify_tls12_signature(message, cert, dss, &self.algorithms)
    }

    fn verify_tls13_signature(
        &self,
        message: &[u8],
        cert: &CertificateDer<'_>,
        dss: &DigitallySignedStruct,
    ) -> std::result::Result<HandshakeSignatureValid, rustls::Error> {
        verify_tls13_signature(message, cert, dss, &self.algorithms)
    }

    fn supported_verify_schemes(&self) -> Vec<SignatureScheme> {
        self.algorithms.supported_schemes()
    }
}

#[cfg(test)]
mod tests;
