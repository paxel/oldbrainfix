//! A Profile as an AXT record (obf-1332, ADR 0088), as the Dart core's
//! `axt_profile.dart`: "Send my Profile" writes an AXT file of one record
//! of Old Brain Fix's own type `oldbrainfix.v1.ProfileCard`, which holds
//! the Profile card as a card file holds it (ADR 0017), and two Devices
//! on the same local network exchange their cards in one step after one
//! scans the other's small QR code. The AXT signature proves nothing of
//! the Profile: every card goes through the card reader with all its
//! checks.
//!
//! The library runs each connection on a thread of its own and hands the
//! records over on it; they wait in a queue until the app's thread polls,
//! which takes the card. The library's store is in memory: nothing of a
//! Profile sent or exchanged is kept in its state here ([`AxtState`]),
//! and no sender is remembered. The app polls; only
//! [`Store::profile_scan`] waits, while it connects.
//!
//! [`AxtState`]: super::AxtState

use std::collections::{HashMap, VecDeque};
use std::net::{IpAddr, Ipv4Addr, SocketAddr, TcpStream};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::thread::JoinHandle;
use std::time::Duration;

use axt_protocol::{
    AxtNode, Callbacks, Connection, ConnectionEvent, EncryptionSeed, NodeConfig, OutgoingRecord,
    QrLocal, QrPayload, RecordChange, SigningSeed, TypeDescription, Value,
};

use super::{
    AxtFile, MemoryStore, axt_error, bare, record, record_id, s, system_time, take, types,
};
use crate::box_keys::box_secret_of;
use crate::cards::{CardOpened, MAX_FILE_BYTES};
use crate::profile::OwnProfile;
use crate::store::Store;
use crate::{Error, Result};

/// The description of Old Brain Fix's own `oldbrainfix.v1.ProfileCard`,
/// version 1, as the Dart core's `axtProfileCardDescription`, the same
/// text: a person's Profile card, the bytes of `<payload>.<signature>` as
/// a card file holds it (ADR 0017). Bytes, so an app that shows the
/// fields of a type it does not know, an older Old Brain Fix among them
/// (ADR 0085), shows its label and help and leaves the card out. The
/// `cards/axt-profile.json` fixture pins its fingerprint in both cores.
pub const DESCRIPTION: &str = r#"{"name":"profile_card","doc":"A person's Profile of Old Brain Fix as its Profile card: the signed record with its picture, the key record of the Device that made the card and that Device's signature. Old Brain Fix opens it to add the person to People.","texts":{"label":"Old Brain Fix Profile","label_translations":{"de":"Old-Brain-Fix-Profil"},"help":"A person's Profile. Open it in Old Brain Fix to add them to People.","help_translations":{"de":"Das Profil einer Person. In Old Brain Fix geöffnet, kommt sie zu den Menschen."},"emoji":"🪪"},"required":false,"order":null,"group":"","sensitive":false,"advanced":false,"kind":{"axt.ObjectField":{"name":"oldbrainfix.v1.ProfileCard","fields":[{"name":"card","doc":"The Profile card as Old Brain Fix makes it, in ASCII: its payload and the signature over it, both base64url without padding, joined by a full stop.","texts":{"label":"Card","label_translations":{"de":"Karte"},"help":"The signed Profile card.","help_translations":{"de":"Die signierte Profilkarte."},"emoji":"🔏"},"required":true,"order":null,"group":"","sensitive":false,"advanced":true,"kind":{"axt.BytesField":{"default":null,"min_length":null,"max_length":null}}}],"groups":[],"version":1,"title":""}}}"#;

/// `oldbrainfix.v1.ProfileCard` as the library reads it.
pub fn description() -> Result<TypeDescription> {
    TypeDescription::from_json_text(DESCRIPTION).map_err(axt_error)
}

/// The fingerprint of `oldbrainfix.v1.ProfileCard` in hexadecimal digits,
/// as the Dart core's `axtProfileCardFingerprint`.
pub fn fingerprint() -> Result<String> {
    Ok(hex::encode(description()?.fingerprint().0))
}

/// The record holding `card`, in the Avro binary encoding of
/// `oldbrainfix.v1.ProfileCard`, as the Dart core's
/// `axtProfileCardBytes`.
pub fn record_bytes(card: &str) -> Result<Vec<u8>> {
    description()?.encode(&value_of(card)).map_err(axt_error)
}

/// The value of the record holding `card`: its bytes in ASCII.
pub(super) fn value_of(card: &str) -> Value {
    record(vec![("card", Value::Bytes(card.as_bytes().to_vec()))])
}

/// The card the `ProfileCard` record `value` holds; `None` for none, for
/// bytes that are no UTF-8 and for one larger than a card file may be.
pub(super) fn card_of(value: Option<&Value>) -> Option<String> {
    match value?.field("card").map(bare)? {
        Value::Bytes(bytes) if bytes.len() <= MAX_FILE_BYTES => {
            String::from_utf8(bytes.clone()).ok()
        }
        _ => None,
    }
}

/// The manifest of a Profile's AXT file and of the exchange of Profiles
/// nearby, without its revision, as the Dart core's `axtProfileManifest`:
/// it takes and sends `ProfileCard` alone, so the exchange takes nothing
/// else.
pub fn manifest() -> Value {
    record(vec![
        ("app_name", s("Old Brain Fix")),
        ("app_url", Value::Null),
        ("formats", Value::Array(vec![Value::Int(1)])),
        (
            "takes",
            Value::Array(vec![take(
                types::PROFILE_CARD,
                "A Profile card adds the person to People.",
                "Eine Profilkarte bringt die Person unter die Menschen.",
            )]),
        ),
        ("any_type", Value::Null),
        (
            "sends",
            Value::Array(vec![record(vec![
                ("type", s(types::PROFILE_CARD)),
                ("min_version", Value::Int(1)),
                ("max_version", Value::Int(1)),
                ("proposals", Value::Boolean(false)),
            ])]),
        ),
        ("encryption_key", Value::Null),
        ("relay", Value::Null),
    ])
}

/// The own card's record, offered and sent on every connection.
struct OwnRecord {
    description: TypeDescription,
    id: String,
    value: Value,
}

impl OwnRecord {
    fn outgoing(&self) -> OutgoingRecord<'_> {
        OutgoingRecord::new(self.id.clone(), &self.description, self.value.clone())
    }
}

/// The library, shared with the threads of its connections.
type Node = Arc<Mutex<AxtNode<MemoryStore>>>;

/// The records the connections handed over, by connection, in order.
type Queue = Arc<Mutex<VecDeque<(usize, RecordChange)>>>;

/// The connections a listener took, by number.
type Live = Arc<Mutex<Vec<(usize, Arc<Connection<MemoryStore>>)>>>;

/// The value behind a lock, also after another thread panicked holding it.
fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

impl Store {
    /// The own Profile's record, its card made as
    /// [`Store::profile_card_text_with`] makes it, picture and all, with
    /// `back` when it answers a card the user opened, its id that of the
    /// Profile as a `ProfileCard` ([`record_id`]); with the Profile's AXT
    /// key, made where none counts yet (ADR 0084). `None` when no card is
    /// made here.
    fn axt_profile_record(&self, back: bool) -> Result<Option<(OwnRecord, [u8; 32])>> {
        let Some(card) = self.profile_card_text_with(back)? else {
            return Ok(None);
        };
        let Some(profile) = OwnProfile::new(self).get()? else {
            return Ok(None);
        };
        let Some(seed) = self.make_axt_key(&mut crate::backup::system_random)? else {
            return Ok(None);
        };
        let own = OwnRecord {
            description: description()?,
            id: record_id(&profile.id, types::PROFILE_CARD),
            value: value_of(&card),
        };
        Ok(Some((own, seed)))
    }

    /// The library on a store in memory with the AXT key `seed`, the
    /// Profile manifest and this store's now as its clock.
    fn axt_profile_node(&self, seed: [u8; 32]) -> Result<AxtNode<MemoryStore>> {
        let mut config = NodeConfig::new(manifest());
        config.readers = vec![description()?];
        let at = self.now();
        config.clock = Box::new(move || system_time(at));
        Ok(AxtNode::open(
            MemoryStore::default(),
            SigningSeed::new(seed),
            EncryptionSeed::new(box_secret_of(&seed)),
            config,
        ))
    }

    /// The own Profile as an AXT file (obf-1332, ADR 0088), named by
    /// [`crate::cards::axt_file_name`], as the Dart core's
    /// `AxtFiles.writeProfile`: one `ProfileCard` record holding the card
    /// [`Store::profile_card_text_with`] makes, picture and all, with
    /// `back` when it answers a card the user opened, signed with the
    /// Profile's AXT key, made here when none counts (ADR 0084). Written on
    /// a store in memory: the library's state here stays as it is. `None`
    /// when no card is made here: before the own Profile exists, while this
    /// Device's key is not bound to it, and in a Legacy space.
    pub fn axt_write_profile(&self, back: bool) -> Result<Option<Vec<u8>>> {
        let Some((own, seed)) = self.axt_profile_record(back)? else {
            return Ok(None);
        };
        let mut node = self.axt_profile_node(seed)?;
        let file = node
            .write_file(&[own.outgoing()], None, false)
            .map_err(axt_error)?;
        Ok(Some(file))
    }

    /// Opens each card of `file` ([`AxtFile::profile_cards`]) as a card
    /// file opens ([`Store::open_profile_card_text`]), never in person, as
    /// the Dart core's `AxtFiles.openProfiles`: what each did, in the
    /// file's order. Nothing else of the file is taken.
    pub fn axt_open_profiles(&self, file: &AxtFile) -> Result<Vec<CardOpened>> {
        file.profile_cards
            .iter()
            .map(|card| self.open_profile_card_text(card, false))
            .collect()
    }

    /// Listens for a Device that scans [`ProfileExchange::code`] on
    /// `address`, or on this machine's address on its local network, on a
    /// port of the system's choice (without a network on every address,
    /// its code naming none), with
    /// the Profile's AXT key, made here when none counts, as the Dart
    /// core's `ProfileExchange.listen`. `None` when this Device makes no
    /// Profile card.
    pub fn profile_exchange(&self, address: Option<IpAddr>) -> Result<Option<ProfileExchange>> {
        let Some((own, seed)) = self.axt_profile_record(false)? else {
            return Ok(None);
        };
        let address = address
            .or_else(|| crate::lan::lan_address().map(IpAddr::V4))
            .unwrap_or(IpAddr::V4(Ipv4Addr::UNSPECIFIED));
        let node: Node = Arc::new(Mutex::new(self.axt_profile_node(seed)?));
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
        Ok(Some(ProfileExchange {
            own,
            code,
            at,
            stop,
            accepting: Some(accepting),
            live,
            queue,
            swaps: HashMap::new(),
        }))
    }

    /// Scans `code`, the text of another Device's code for an exchange of
    /// Profiles, as the Dart core's `ProfileExchange.scan`: connects to it
    /// with the Profile's AXT key, made here when none counts, sends the
    /// own card and takes theirs. Scanned `in_person`, with a camera, theirs
    /// is verified, as a card scanned in person: the library closes a
    /// connection whose other end does not prove the key the code names.
    /// A code's text pasted may have come through a messenger, so it is
    /// not, as a pasted card link is not (ADR 0017). [`ProfileScan::poll`] goes on; a code that is
    /// none, one of the user's own and a Device that makes no card end it
    /// at once.
    pub fn profile_scan(&self, code: &str, in_person: bool) -> Result<ProfileScan> {
        let ended = |end: ProfileExchangeEnd| -> Result<ProfileScan> {
            Ok(ProfileScan {
                swap: None,
                own: None,
                queue: Arc::default(),
                ended: Some(ProfileExchanged::only(end)),
            })
        };
        let Ok(payload) = QrPayload::parse(code) else {
            return ended(ProfileExchangeEnd::NoCode);
        };
        if payload.join || payload.local.is_none() {
            return ended(ProfileExchangeEnd::NoCode);
        }
        if self.axt_own_sender(&payload.signing_key)? {
            return ended(ProfileExchangeEnd::OwnDevice);
        }
        let Some((own, seed)) = self.axt_profile_record(false)? else {
            return ended(ProfileExchangeEnd::NoCard);
        };
        let node: Node = Arc::new(Mutex::new(self.axt_profile_node(seed)?));
        let queue: Queue = Arc::default();
        let handed = Arc::clone(&queue);
        let callbacks = Callbacks {
            on_record: Box::new(move |_, change| {
                lock(&handed).push_back((0, change));
                Ok(())
            }),
            current_value: Box::new(|_, _, _| Ok(None)),
        };
        let Ok(connection) = AxtNode::connect(&node, &payload, callbacks, None) else {
            return ended(ProfileExchangeEnd::NotConnected);
        };
        Ok(ProfileScan {
            swap: Some(Swap::new(
                Arc::new(connection),
                in_person.then(|| hex::encode(payload.signing_key)),
            )),
            own: Some(own),
            queue,
            ended: None,
        })
    }
}

/// How an exchange of Profiles nearby ended for one connection, as the
/// Dart core's `ProfileExchangeEnd`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ProfileExchangeEnd {
    /// The connection opened and ended: [`ProfileExchanged::taken`] says
    /// what the other person's card did, [`ProfileExchanged::sent`]
    /// whether the own went across.
    Exchanged,
    /// The other Device signs with a key of the user's own, or its code is
    /// one: nothing is taken, and nothing goes.
    OwnDevice,
    /// No address of the code answered.
    NotConnected,
    /// The text is no AXT code of a Device on the local network.
    NoCode,
    /// This Device makes no Profile card: no own Profile yet, its key not
    /// bound to it yet, or a Legacy space.
    NoCard,
}

/// How an exchange of Profiles nearby ended for one connection, as the
/// Dart core's `ProfileExchanged`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ProfileExchanged {
    pub end: ProfileExchangeEnd,
    /// What the card reader made of the other person's card, as opening a
    /// card file makes of it, never offering "Send yours back": the own
    /// card goes in the same step. `None` when none came.
    pub taken: Option<CardOpened>,
    /// Whether the other Device acknowledged the own card.
    pub sent: bool,
}

impl ProfileExchanged {
    fn only(end: ProfileExchangeEnd) -> ProfileExchanged {
        ProfileExchanged {
            end,
            taken: None,
            sent: false,
        }
    }
}

/// One connection of an exchange of Profiles, as the Dart core's
/// `_ProfileSwap`: each side offers its own `ProfileCard` once the other
/// is ready, accepts the other's, sends its own once accepted, takes the
/// one that comes, and closes once it took the other's and its own was
/// acknowledged or declined.
struct Swap {
    connection: Arc<Connection<MemoryStore>>,
    /// The key the scanned code named, in hexadecimal; `None` on the
    /// listening side, which cannot tell who scanned its code.
    scanned: Option<String>,
    opened: bool,
    own: bool,
    offered: bool,
    sent: bool,
    declined: bool,
    closing: bool,
    taken: Option<CardOpened>,
    ended: bool,
    told: bool,
}

impl Swap {
    fn new(connection: Arc<Connection<MemoryStore>>, scanned: Option<String>) -> Swap {
        Swap {
            connection,
            scanned,
            opened: false,
            own: false,
            offered: false,
            sent: false,
            declined: false,
            closing: false,
            taken: None,
            ended: false,
            told: false,
        }
    }

    /// Answers what happened on the connection, each event waited for
    /// within `wait`.
    fn events(&mut self, store: &Store, own: &OwnRecord, wait: Duration) -> Result<()> {
        while !self.ended {
            let Some(event) = self.connection.next_event_within(wait) else {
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
                // Nothing is remembered: the library's store is in memory.
                ConnectionEvent::KeyUnknown { .. } if !self.own => {
                    if self.connection.accept_key().is_err() {
                        self.connection.close();
                    }
                }
                ConnectionEvent::Ready if !self.own && !self.offered => {
                    self.offered = true;
                    if self.connection.offer(&[(&own.description, 1)]).is_err() {
                        self.connection.close();
                    }
                }
                ConnectionEvent::OfferWaiting {
                    offer_id,
                    types: offered,
                } if !self.own => {
                    let names: Vec<&str> = offered
                        .iter()
                        .map(TypeDescription::name)
                        .filter(|name| *name == types::PROFILE_CARD)
                        .collect();
                    if self.connection.answer_offer(&offer_id, &names).is_err() {
                        self.connection.close();
                    }
                }
                ConnectionEvent::Answered {
                    type_name,
                    accepted,
                } if !self.own && type_name == types::PROFILE_CARD => {
                    if !accepted || self.connection.send(&[own.outgoing()]).is_err() {
                        self.declined = true;
                    }
                }
                ConnectionEvent::Acknowledged { id, .. } => {
                    if id == own.id {
                        self.sent = true;
                    }
                }
                ConnectionEvent::Closed => self.ended = true,
                _ => {}
            }
        }
        Ok(())
    }

    /// Takes the card of `change`, the first of the connection: in person
    /// only on the scanning side and from the key its code named; on the
    /// listening side never, as it cannot prove the other Device scanned
    /// its code.
    fn take(&mut self, store: &Store, change: &RecordChange) -> Result<()> {
        if self.own
            || self.taken.is_some()
            || change.type_name.as_deref() != Some(types::PROFILE_CARD)
        {
            return Ok(());
        }
        let card = card_of(change.value.as_ref()).unwrap_or_default();
        let in_person = self.scanned.as_deref() == Some(change.sender.as_str());
        let opened = store.open_profile_card_text(&card, in_person)?;
        self.taken = Some(CardOpened {
            offer_back: false,
            ..opened
        });
        Ok(())
    }

    /// Closes the connection once the other card is taken and the own went
    /// across or was declined; how it ended, once, after it did.
    fn finish(&mut self) -> Option<ProfileExchanged> {
        if !self.closing && self.taken.is_some() && (self.sent || self.declined) {
            self.closing = true;
            self.connection.close();
        }
        if !self.ended || self.told {
            return None;
        }
        self.told = true;
        Some(self.outcome())
    }

    /// How it ended, as far as it came.
    fn outcome(&self) -> ProfileExchanged {
        if self.own {
            return ProfileExchanged::only(ProfileExchangeEnd::OwnDevice);
        }
        if !self.opened {
            return ProfileExchanged::only(ProfileExchangeEnd::NotConnected);
        }
        ProfileExchanged {
            end: ProfileExchangeEnd::Exchanged,
            taken: self.taken.clone(),
            sent: self.sent,
        }
    }
}

/// A Device showing its code for an exchange of Profiles nearby, from
/// [`Store::profile_exchange`] until [`ProfileExchange::close`] (obf-1332,
/// ADR 0088), as the Dart core's `ProfileExchange`: it shows
/// [`ProfileExchange::code`], the small QR code of its AXT key and where
/// it listens, and exchanges cards with each Device that scans it, taking
/// theirs not verified, as it cannot prove who scanned. Nothing is stored
/// but the Profiles taken.
pub struct ProfileExchange {
    own: OwnRecord,
    code: String,
    /// Where the listener listens, to wake its thread when it stops.
    at: SocketAddr,
    stop: Arc<AtomicBool>,
    accepting: Option<JoinHandle<()>>,
    live: Live,
    queue: Queue,
    swaps: HashMap<usize, Swap>,
}

impl ProfileExchange {
    /// The text of the QR code to show: the AXT key and where it listens,
    /// whatever the Profile's name or Devices.
    pub fn code(&self) -> &str {
        &self.code
    }

    /// How each connection that ended since the last poll ended; the cards
    /// that came are taken into `store`.
    pub fn poll(&mut self, store: &Store) -> Result<Vec<ProfileExchanged>> {
        self.poll_within(store, Duration::ZERO)
    }

    fn poll_within(&mut self, store: &Store, wait: Duration) -> Result<Vec<ProfileExchanged>> {
        let connections: Vec<_> = lock(&self.live).clone();
        for (number, connection) in connections {
            let swap = self
                .swaps
                .entry(number)
                .or_insert_with(|| Swap::new(connection, None));
            swap.events(store, &self.own, wait)?;
        }
        // Taken after the events, so a card handed over before its
        // connection ended is taken before it is told.
        let changes: Vec<_> = lock(&self.queue).drain(..).collect();
        for (number, change) in &changes {
            if let Some(swap) = self.swaps.get_mut(number) {
                swap.take(store, change)?;
            }
        }
        let mut numbers: Vec<usize> = self.swaps.keys().copied().collect();
        numbers.sort_unstable();
        let mut ended = Vec::new();
        for number in numbers {
            if let Some(outcome) = self.swaps.get_mut(&number).and_then(Swap::finish) {
                ended.push(outcome);
            }
        }
        Ok(ended)
    }

    /// Stops listening, closes every connection, waits a little for what
    /// they still owe, and takes what came, as [`ProfileExchange::poll`].
    pub fn close(mut self, store: &Store) -> Result<Vec<ProfileExchanged>> {
        self.stop_listening();
        for (_, live) in lock(&self.live).iter() {
            live.close();
        }
        let mut ended = Vec::new();
        for _ in 0..100 {
            ended.extend(self.poll_within(store, Duration::from_millis(20))?);
            let open = lock(&self.live)
                .iter()
                .any(|(n, _)| self.swaps.get(n).is_none_or(|s| !s.ended));
            if !open {
                break;
            }
        }
        Ok(ended)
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

impl Drop for ProfileExchange {
    /// Stops listening and closes every connection; a card that came and
    /// was not polled is not taken.
    fn drop(&mut self) {
        self.stop_listening();
        for (_, live) in lock(&self.live).iter() {
            live.close();
        }
    }
}

/// A Device scanning another's code for an exchange of Profiles, from
/// [`Store::profile_scan`]: it goes on with each [`ProfileScan::poll`]
/// until it ended, the person's [`ProfileScan::close`] among the ways.
pub struct ProfileScan {
    swap: Option<Swap>,
    own: Option<OwnRecord>,
    queue: Queue,
    ended: Option<ProfileExchanged>,
}

impl ProfileScan {
    /// Goes on with what happened since the last poll, the card that came
    /// taken into `store`; how it ended once it did.
    pub fn poll(&mut self, store: &Store) -> Result<Option<ProfileExchanged>> {
        if self.ended.is_some() {
            return Ok(self.ended.clone());
        }
        let (Some(swap), Some(own)) = (self.swap.as_mut(), self.own.as_ref()) else {
            return Ok(None);
        };
        swap.events(store, own, Duration::ZERO)?;
        let changes: Vec<_> = lock(&self.queue).drain(..).collect();
        for (_, change) in &changes {
            swap.take(store, change)?;
        }
        self.ended = swap.finish();
        Ok(self.ended.clone())
    }

    /// The person stops: the connection closes, and the next polls tell
    /// how far it came.
    pub fn close(&self) {
        if let Some(swap) = &self.swap {
            swap.connection.close();
        }
    }
}

impl Drop for ProfileScan {
    fn drop(&mut self) {
        self.close();
    }
}
