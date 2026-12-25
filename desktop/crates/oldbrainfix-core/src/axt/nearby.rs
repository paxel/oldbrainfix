//! Apps nearby (obf-1033, ADR 0085), as the Dart core's `axt_nearby.dart`:
//! records taken from, and Notes sent to, another app on the same local
//! network over a live connection of the AXT library, after a QR code.
//!
//! The library runs each connection on a thread of its own and hands its
//! records over inside the transaction of its state ([`AxtState`]) in
//! memory; they wait in a queue until the app's thread polls, which takes
//! them into the Notes and writes the library's state with them, in one
//! transaction of the store. Nothing here blocks: the app polls.

use std::collections::{HashMap, HashSet, VecDeque};
use std::net::{IpAddr, Ipv4Addr, SocketAddr, TcpStream};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::thread::JoinHandle;
use std::time::Duration;

use axt_protocol::{
    AxtNode, Callbacks, Connection, ConnectionEvent, EncryptionSeed, NodeConfig, OutgoingRecord,
    QrLocal, QrPayload, RecordChange, SigningSeed, TypeDescription, Value,
};
use serde_json::Value as Json;

use super::{
    AxtRecord, AxtRecordKind, AxtState, axt_error, draft_of, manifest, system_time,
    type_descriptions, types,
};
use crate::box_keys::box_secret_of;
use crate::schedule::WallClock;
use crate::store::Store;
use crate::{Error, Result};

/// The library, shared with the threads of its connections.
type Node = Arc<Mutex<AxtNode<AxtState>>>;

/// The records the connections handed over, by connection, in order.
type Queue = Arc<Mutex<VecDeque<(usize, RecordChange)>>>;

/// The connections a listener took, by number.
type Live = Arc<Mutex<Vec<(usize, Arc<Connection<AxtState>>)>>>;

/// The value behind a lock, also after another thread panicked holding it.
fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

/// What happens while Old Brain Fix takes from apps nearby
/// ([`NearbyTake::poll`]), each of the connection `connection`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum NearbyEvent {
    /// An app the library does not know connected: the person compares
    /// `short_fingerprint` and answers with [`NearbyTake::accept`] or
    /// [`NearbyTake::decline`]. Nothing of it is taken before.
    KeyUnknown {
        connection: usize,
        app_name: Option<String>,
        short_fingerprint: String,
    },
    /// The other app's key is accepted and its manifest is in.
    Ready { connection: usize },
    /// Records of it came in as new or changed Notes, `count` of it so
    /// far.
    Taken { connection: usize, count: usize },
    /// It signs with a key of the user's own, which would make every Note
    /// again: it is closed, and nothing of it is taken.
    OwnDevice { connection: usize },
    /// It failed, with the library's `message`.
    Failed { connection: usize, message: String },
    /// It ended; nothing more comes of it.
    Closed { connection: usize },
}

/// What [`NearbyTake`] knows of one connection.
#[derive(Default)]
struct Seen {
    /// The descriptions of the types it offered, by full name, which give
    /// the text of a type none of [`types::TAKEN`] names.
    descriptions: HashMap<String, Json>,
    /// Whether it signs with a key of the user's own.
    own: bool,
    /// Whether it ended.
    ended: bool,
    /// How many of its records came in as new or changed Notes.
    taken: usize,
}

/// Old Brain Fix listening for apps nearby, from [`Store::axt_nearby_take`]
/// until [`NearbyTake::close`]: it shows [`NearbyTake::code`], accepts
/// every type it is offered, and takes each record that comes as a record
/// of a remembered sender's file is taken, into Unsorted, with `axtFrom`
/// version 0.
pub struct NearbyTake {
    node: Node,
    code: String,
    /// Where the listener listens, to wake its thread when it stops.
    at: SocketAddr,
    stop: Arc<AtomicBool>,
    accepting: Option<JoinHandle<()>>,
    live: Live,
    queue: Queue,
    seen: HashMap<usize, Seen>,
    /// Whether the library's state changed without a record, by an
    /// accepted key.
    dirty: bool,
    taken: usize,
}

impl Store {
    /// The library on this Device's state with the key it sends with, the
    /// Profile's AXT key made where none counts yet ([`Store::axt_write`]),
    /// its clock this store's now.
    fn axt_live_node(&self) -> Result<Node> {
        let seed = self.axt_sending_seed()?;
        let mut config = NodeConfig::new(manifest());
        config.readers = type_descriptions()?;
        let at = self.now();
        config.clock = Box::new(move || system_time(at));
        Ok(Arc::new(Mutex::new(AxtNode::open(
            AxtState::load(self)?,
            SigningSeed::new(seed),
            EncryptionSeed::new(box_secret_of(&seed)),
            config,
        ))))
    }

    /// Listens for apps nearby on `address`, or on this machine's address
    /// on its local network, on a port of the system's choice, and gives
    /// what shows its code. Without a network it listens on every address
    /// and its code names none, as the Dart core's `AxtNearbyTake.open`.
    pub fn axt_nearby_take(&self, address: Option<IpAddr>) -> Result<NearbyTake> {
        let address = address
            .or_else(|| crate::lan::lan_address().map(IpAddr::V4))
            .unwrap_or(IpAddr::V4(Ipv4Addr::UNSPECIFIED));
        let node = self.axt_live_node()?;
        let io = |e: std::io::Error| Error::Invalid(format!("axt: {e}"));
        let listener =
            AxtNode::listen(&node, SocketAddr::new(address, 0), false, None).map_err(io)?;
        let at = listener.local_addr().map_err(io)?;
        let code = QrPayload {
            signing_key: lock(&node).public_key(),
            encryption_key: None,
            local: (!address.is_unspecified()).then(|| QrLocal {
                addresses: vec![address],
                port: at.port(),
            }),
            relay: None,
            join: false,
        }
        .to_text()
        .map_err(axt_error)?;
        let stop = Arc::new(AtomicBool::new(false));
        let live: Live = Arc::default();
        let queue: Queue = Arc::default();
        let accepting = {
            let (stop, live, queue) = (Arc::clone(&stop), Arc::clone(&live), Arc::clone(&queue));
            std::thread::spawn(move || {
                for number in 0.. {
                    let handed = Arc::clone(&queue);
                    let callbacks = Callbacks {
                        on_record: Box::new(move |_, change| {
                            lock(&handed).push_back((number, change));
                            Ok(())
                        }),
                        current_value: Box::new(|_, _, _| Ok(None)),
                    };
                    let accepted = listener.accept(callbacks);
                    if stop.load(Ordering::SeqCst) {
                        if let Ok(connection) = accepted {
                            connection.close();
                        }
                        break;
                    }
                    match accepted {
                        Ok(connection) => lock(&live).push((number, Arc::new(connection))),
                        Err(_) => break,
                    }
                }
            })
        };
        Ok(NearbyTake {
            node,
            code,
            at,
            stop,
            accepting: Some(accepting),
            live,
            queue,
            seen: HashMap::new(),
            dirty: false,
            taken: 0,
        })
    }

    /// Takes the record `change` of a live connection as a remembered
    /// sender's file takes it ([`Store::axt_take_with`]), into Unsorted,
    /// the type none of [`types::TAKEN`] names by `descriptions`. Whether
    /// it made or changed a Note: a record that may not change the Note
    /// taken under its id, or whose Note may not be changed here, is left
    /// out.
    pub(super) fn axt_take_live(
        &self,
        change: &RecordChange,
        descriptions: Option<&HashMap<String, Json>>,
        wall_clock: &WallClock,
    ) -> Result<bool> {
        // A Profile card never becomes a Note (obf-1332).
        if change.type_name.as_deref() == Some(types::PROFILE_CARD) {
            return Ok(false);
        }
        let type_name = change.value.as_ref().and(change.type_name.clone());
        let draft = match (&type_name, &change.value) {
            (Some(t), Some(value)) => {
                draft_of(t, value, wall_clock, descriptions.and_then(|d| d.get(t)))
            }
            _ => None,
        };
        let record = AxtRecord {
            id: change.id.clone(),
            version: 0,
            type_name,
            result: change.outcome.as_str().to_string(),
            draft,
            kind: AxtRecordKind::None,
            note_id: None,
            kept: false,
        };
        let chosen = std::slice::from_ref(&record.id);
        let Ok(plan) = self.axt_plan(
            &change.sender,
            std::slice::from_ref(&record),
            chosen,
            None,
            true,
        ) else {
            return Ok(false);
        };
        let changes = plan.records.iter().any(|r| r.changes() && !r.kept);
        let made = self.axt_write_plan(&change.sender, &plan, None)?;
        Ok(changes || !made.is_empty())
    }
}

impl NearbyTake {
    /// The text of the QR code to show: this Device's AXT key and where it
    /// listens.
    pub fn code(&self) -> &str {
        &self.code
    }

    /// How many records came in as new or changed Notes so far.
    pub fn taken(&self) -> usize {
        self.taken
    }

    /// The person accepts the app of [`NearbyEvent::KeyUnknown`] on
    /// `connection`: the library remembers it as a sender, written with
    /// the next [`NearbyTake::poll`].
    pub fn accept(&mut self, connection: usize) -> Result<()> {
        if self.seen.get(&connection).is_some_and(|s| s.own || s.ended) {
            return Err(Error::Invalid("axt: no app to accept".into()));
        }
        let live = self.connection(connection)?;
        live.accept_key().map_err(axt_error)?;
        self.dirty = true;
        Ok(())
    }

    /// The person declines the app on `connection`: it is closed, and the
    /// library's state stays without it.
    pub fn decline(&self, connection: usize) -> Result<()> {
        self.connection(connection)?.close();
        Ok(())
    }

    fn connection(&self, connection: usize) -> Result<Arc<Connection<AxtState>>> {
        lock(&self.live)
            .iter()
            .find(|(n, _)| *n == connection)
            .map(|(_, c)| Arc::clone(c))
            .ok_or_else(|| Error::Invalid(format!("axt: no connection {connection}")))
    }

    /// What happened since the last poll; the records that came are taken
    /// into the Notes of `store` with the library's state, in one
    /// transaction, times in a zone put on the wall clock by `wall_clock`.
    pub fn poll(&mut self, store: &Store, wall_clock: &WallClock) -> Result<Vec<NearbyEvent>> {
        self.poll_within(store, wall_clock, Duration::ZERO)
    }

    fn poll_within(
        &mut self,
        store: &Store,
        wall_clock: &WallClock,
        wait: Duration,
    ) -> Result<Vec<NearbyEvent>> {
        let mut events = Vec::new();
        let connections: Vec<_> = lock(&self.live).clone();
        for (connection, live) in connections {
            let seen = self.seen.entry(connection).or_default();
            while !seen.ended {
                let Some(event) = live.next_event_within(wait) else {
                    break;
                };
                match event {
                    ConnectionEvent::Opened { key } => {
                        if store.axt_own_sender(&key)? {
                            seen.own = true;
                            live.close();
                            events.push(NearbyEvent::OwnDevice { connection });
                        }
                    }
                    ConnectionEvent::KeyUnknown {
                        short_fingerprint,
                        app_name,
                        ..
                    } if !seen.own => events.push(NearbyEvent::KeyUnknown {
                        connection,
                        app_name,
                        short_fingerprint,
                    }),
                    ConnectionEvent::Ready if !seen.own => {
                        events.push(NearbyEvent::Ready { connection });
                    }
                    ConnectionEvent::OfferWaiting {
                        offer_id,
                        types: offered,
                    } if !seen.own => {
                        for t in &offered {
                            seen.descriptions.insert(t.name().to_string(), t.to_json());
                        }
                        // The manifest takes any type: every one offered, but
                        // a Profile card, which only the exchange of Profiles
                        // takes (obf-1332).
                        let names: Vec<&str> = offered
                            .iter()
                            .map(TypeDescription::name)
                            .filter(|name| *name != types::PROFILE_CARD)
                            .collect();
                        if let Err(e) = live.answer_offer(&offer_id, &names) {
                            events.push(NearbyEvent::Failed {
                                connection,
                                message: e.to_string(),
                            });
                        }
                    }
                    ConnectionEvent::Failed { message } => {
                        events.push(NearbyEvent::Failed {
                            connection,
                            message,
                        });
                    }
                    ConnectionEvent::Closed => {
                        seen.ended = true;
                        self.dirty = true;
                        events.push(NearbyEvent::Closed { connection });
                    }
                    _ => {}
                }
            }
        }
        let taken = self.drain(store, wall_clock)?;
        // What a connection brought is told before it is said to end.
        for (connection, count) in taken {
            let seen = self.seen.entry(connection).or_default();
            seen.taken = seen.taken.saturating_add(count);
            let count = seen.taken;
            let at = events
                .iter()
                .position(|e| *e == NearbyEvent::Closed { connection })
                .unwrap_or(events.len());
            events.insert(at, NearbyEvent::Taken { connection, count });
        }
        Ok(events)
    }

    /// Takes the records that wait, with the library's state, in one
    /// transaction; how many of each connection made or changed a Note.
    fn drain(&mut self, store: &Store, wall_clock: &WallClock) -> Result<Vec<(usize, usize)>> {
        // The node is locked first, as the connections lock it: no record
        // is handed over meanwhile, and the state holds every one queued.
        let mut node = lock(&self.node);
        let changes: Vec<_> = lock(&self.queue).drain(..).collect();
        if changes.is_empty() && !self.dirty {
            return Ok(Vec::new());
        }
        let seen = &self.seen;
        let counts = node.store_mut().commit_with(store, || {
            let mut counts: Vec<(usize, usize)> = Vec::new();
            for (connection, change) in &changes {
                let descriptions = seen.get(connection).map(|s| &s.descriptions);
                if !store.axt_take_live(change, descriptions, wall_clock)? {
                    continue;
                }
                match counts.iter_mut().find(|(c, _)| c == connection) {
                    Some((_, count)) => *count = (*count).saturating_add(1),
                    None => counts.push((*connection, 1)),
                }
            }
            Ok(counts)
        })?;
        self.dirty = false;
        self.taken = self
            .taken
            .saturating_add(counts.iter().map(|(_, n)| n).sum::<usize>());
        Ok(counts)
    }

    /// Stops listening, closes every connection, waits a little for what
    /// they still owe, and takes what came, as [`NearbyTake::poll`].
    pub fn close(mut self, store: &Store, wall_clock: &WallClock) -> Result<Vec<NearbyEvent>> {
        self.stop_listening();
        for (_, live) in lock(&self.live).iter() {
            live.close();
        }
        let mut events = Vec::new();
        for _ in 0..100 {
            events.extend(self.poll_within(store, wall_clock, Duration::from_millis(20))?);
            let open = lock(&self.live)
                .iter()
                .any(|(n, _)| !self.seen.get(n).is_some_and(|s| s.ended));
            if !open {
                break;
            }
        }
        self.dirty = true;
        self.drain(store, wall_clock)?;
        Ok(events)
    }

    fn stop_listening(&mut self) {
        let Some(accepting) = self.accepting.take() else {
            return;
        };
        self.stop.store(true, Ordering::SeqCst);
        // The thread waits in `accept`: a connection of its own wakes it.
        if TcpStream::connect_timeout(&self.at, Duration::from_secs(1)).is_ok() {
            let _ = accepting.join();
        }
    }
}

impl Drop for NearbyTake {
    /// Stops listening and closes every connection; what came and was not
    /// polled is not taken.
    fn drop(&mut self) {
        self.stop_listening();
        for (_, live) in lock(&self.live).iter() {
            live.close();
        }
    }
}

/// Why [`Store::axt_nearby_send`] does not connect.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum NearbyRefused {
    /// The text is no AXT code of an app on the local network.
    NoCode,
    /// The code is one of the user's own: the Notes are there already.
    OwnDevice,
}

/// How sending to an app nearby ended ([`NearbySend::poll`]).
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum NearbySent {
    /// `sent` records went, `acknowledged` of them came back answered.
    Sent { sent: usize, acknowledged: usize },
    /// The other app took none of the types offered, or closed before.
    Declined,
    /// No address of the code answered.
    NotConnected,
    /// The other app signs with a key of the user's own.
    OwnDevice,
    /// It failed, with the library's `message`.
    Failed { message: String },
}

/// Notes going to an app nearby, from [`Store::axt_nearby_send`]: it
/// offers `Note` and `Task` once the other app is ready, sends the records
/// of the types it accepts as [`Store::axt_write`] writes them, and closes
/// once each is acknowledged.
pub struct NearbySend {
    node: Node,
    connection: Connection<AxtState>,
    descriptions: Vec<TypeDescription>,
    records: Vec<(String, &'static str, Value)>,
    offered: Vec<&'static str>,
    answers: HashMap<String, bool>,
    sent: usize,
    acknowledged: HashSet<String>,
    opened: bool,
    own: bool,
    failure: Option<String>,
    ended: Option<NearbySent>,
}

impl Store {
    /// Connects to the app nearby whose code is `code` and sends it the
    /// Notes `note_ids` as [`Store::axt_write_with`] writes them, a
    /// Login's secrets with `secrets`; [`NearbySend::poll`] goes on.
    pub fn axt_nearby_send(
        &self,
        code: &str,
        note_ids: &[String],
        secrets: bool,
    ) -> Result<std::result::Result<NearbySend, NearbyRefused>> {
        let Ok(code) = QrPayload::parse(code) else {
            return Ok(Err(NearbyRefused::NoCode));
        };
        if code.join || code.local.is_none() {
            return Ok(Err(NearbyRefused::NoCode));
        }
        if self.axt_own_sender(&code.signing_key)? {
            return Ok(Err(NearbyRefused::OwnDevice));
        }
        let records = self.axt_outgoing(note_ids, secrets)?;
        let node = self.axt_live_node()?;
        let callbacks = Callbacks {
            on_record: Box::new(|_, _| Ok(())),
            current_value: Box::new(|_, _, _| Ok(None)),
        };
        let Ok(connection) = AxtNode::connect(&node, &code, callbacks, None) else {
            return Ok(Err(NearbyRefused::NoCode));
        };
        Ok(Ok(NearbySend {
            node,
            connection,
            descriptions: type_descriptions()?,
            records,
            offered: Vec::new(),
            answers: HashMap::new(),
            sent: 0,
            acknowledged: HashSet::new(),
            opened: false,
            own: false,
            failure: None,
            ended: None,
        }))
    }
}

impl NearbySend {
    /// How many records went so far.
    pub fn sent(&self) -> usize {
        self.sent
    }

    /// How many of them the other app answered so far.
    pub fn acknowledged(&self) -> usize {
        self.acknowledged.len()
    }

    /// The person stops: the connection closes.
    pub fn close(&self) {
        self.connection.close();
    }

    /// Goes on with what happened since the last poll; how it ended once
    /// it did, with the library's state written into `store`.
    pub fn poll(&mut self, store: &Store) -> Result<Option<NearbySent>> {
        while self.ended.is_none() {
            let Some(event) = self.connection.next_event_within(Duration::ZERO) else {
                break;
            };
            match event {
                ConnectionEvent::Opened { key } => {
                    self.opened = true;
                    if store.axt_own_sender(&key)? {
                        self.own = true;
                        self.connection.close();
                    }
                }
                ConnectionEvent::Ready if !self.own => self.offer(),
                ConnectionEvent::Answered {
                    type_name,
                    accepted,
                } => {
                    self.answers.insert(type_name, accepted);
                    if self.offered.iter().all(|t| self.answers.contains_key(*t)) {
                        self.send();
                    }
                }
                ConnectionEvent::Acknowledged { id, .. } => {
                    self.acknowledged.insert(id);
                    if self.sent > 0 && self.acknowledged.len() >= self.sent {
                        self.connection.close();
                    }
                }
                ConnectionEvent::Failed { message } => self.failure = Some(message),
                ConnectionEvent::Closed => {
                    lock(&self.node).store_mut().commit(store)?;
                    self.ended = Some(self.end());
                }
                _ => {}
            }
        }
        Ok(self.ended.clone())
    }

    /// Offers the types of the records, each with their count.
    fn offer(&mut self) {
        if !self.offered.is_empty() {
            return;
        }
        let mut offered: Vec<(&TypeDescription, i64)> = Vec::new();
        for type_name in [types::NOTE, types::TASK] {
            let count = self
                .records
                .iter()
                .filter(|(_, t, _)| *t == type_name)
                .count();
            let description = self.descriptions.iter().find(|d| d.name() == type_name);
            if let (Some(description), Ok(count @ 1..)) = (description, i64::try_from(count)) {
                offered.push((description, count));
                self.offered.push(type_name);
            }
        }
        if offered.is_empty() {
            self.connection.close();
            return;
        }
        if let Err(e) = self.connection.offer(&offered) {
            self.refused(&e);
        }
    }

    /// Sends the records of the types the other app accepted.
    fn send(&mut self) {
        let records: Vec<OutgoingRecord> = self
            .records
            .iter()
            .filter(|(_, t, _)| self.answers.get(*t) == Some(&true))
            .filter_map(|(id, t, value)| {
                let description = self.descriptions.iter().find(|d| d.name() == *t)?;
                Some(OutgoingRecord::new(id.clone(), description, value.clone()))
            })
            .collect();
        if records.is_empty() {
            self.connection.close();
            return;
        }
        match self.connection.send(&records) {
            Ok(()) => self.sent = records.len(),
            Err(e) => self.refused(&e),
        }
    }

    /// The library refused to offer or send: a failure, unless the other
    /// app closed the connection meanwhile, which is its answer.
    fn refused(&mut self, e: &axt_protocol::Error) {
        if e.code() != Some(axt_protocol::ErrorCode::NotAccepted) {
            self.failure = Some(e.to_string());
        }
        self.connection.close();
    }

    fn end(&self) -> NearbySent {
        if self.own {
            return NearbySent::OwnDevice;
        }
        if !self.opened {
            return NearbySent::NotConnected;
        }
        if self.sent == 0 {
            return match &self.failure {
                Some(message) => NearbySent::Failed {
                    message: message.clone(),
                },
                None => NearbySent::Declined,
            };
        }
        NearbySent::Sent {
            sent: self.sent,
            acknowledged: self.acknowledged.len(),
        }
    }
}

impl Drop for NearbySend {
    fn drop(&mut self) {
        self.connection.close();
    }
}
