part of 'axt.dart';

// A Profile as an AXT record (obf-1332, ADR 0088): "Send my Profile"
// writes an AXT file of one record of Old Brain Fix's own type
// `oldbrainfix.v1.ProfileCard`, which holds the Profile card as a card
// file holds it (ADR 0017), and two phones on the same local network
// exchange their cards in one step after one scans the other's small QR
// code. The AXT signature proves nothing of the Profile: every card goes
// through the card reader with all its checks. The desktop core does the
// same (`axt/profile.rs`), polled where this one streams.

/// `oldbrainfix.v1.ProfileCard` as the library reads it, made once.
final TypeDescription _profileCardType = TypeDescription.fromJson(
  jsonDecode(axtProfileCardDescription),
);

/// The fingerprint of `oldbrainfix.v1.ProfileCard` as
/// [axtTypeFingerprints] writes the others', which the
/// `cards/axt-profile.json` fixture pins to the desktop core's.
String get axtProfileCardFingerprint => _fingerprintOf(_profileCardType);

/// The record holding [card], in the Avro binary encoding of
/// `oldbrainfix.v1.ProfileCard`, which the `cards/axt-profile.json`
/// fixture pins to the desktop core's.
Uint8List axtProfileCardBytes(String card) =>
    _profileCardType.encode(_profileCardValue(card));

/// The value of the record holding [card]: its bytes in ASCII.
Map<String, Object?> _profileCardValue(String card) => {
  'card': Uint8List.fromList(utf8.encode(card)),
};

/// The card the `ProfileCard` record [value] holds; null for none, for
/// bytes that are no UTF-8 and for one larger than a card file may be.
String? _profileCardOf(Map<String, Object?>? value) {
  if (value?['card'] case final Uint8List bytes
      when bytes.length <= maxProfileCardFileBytes) {
    try {
      return utf8.decode(bytes);
    } on FormatException {
      return null;
    }
  }
  return null;
}

/// The manifest of a Profile's AXT file and of the exchange of Profiles
/// nearby, without its revision (obf-1332): it takes and sends
/// `ProfileCard` alone, so the exchange takes nothing else.
final Map<String, Object?> axtProfileManifest = {
  'app_name': 'Old Brain Fix',
  'app_url': null,
  'formats': [1],
  'takes': [
    _take(
      AxtTypes.profileCard,
      'A Profile card adds the person to People.',
      'Eine Profilkarte bringt die Person unter die Menschen.',
    ),
  ],
  'any_type': null,
  'sends': [
    {
      'type': AxtTypes.profileCard,
      'min_version': 1,
      'max_version': 1,
      'proposals': false,
    },
  ],
  'encryption_key': null,
  'relay': null,
};

/// The own Profile's record, its card made as [ProfileCards.profileCardText]
/// makes it, picture and all, with [back] when it answers a card the user
/// opened; its id that of the Profile as a `ProfileCard` ([axtRecordId]).
/// Null when no card is made here.
OutgoingRecord? _ownProfileRecord(Store store, {bool back = false}) {
  final card = store.profileCardText(back: back);
  final profile = store.ownProfile;
  if (card == null || profile == null) return null;
  return OutgoingRecord(
    axtRecordId(profile.id, AxtTypes.profileCard),
    _profileCardType,
    _profileCardValue(card),
  );
}

/// The library on a store in memory with the AXT key [seed], the Profile
/// manifest and the store's now as its clock: nothing of a Profile sent
/// or exchanged is kept in the library's state here ([AxtState]), and no
/// sender is remembered.
Future<AxtNode> _profileNode(Store store, Uint8List seed) {
  final at = store.clock();
  return AxtNode.open(
    store: _MemoryStore(),
    signingSeed: seed,
    manifest: axtProfileManifest,
    readers: [_profileCardType],
    clock: () => at,
  );
}

/// The own Profile in AXT files, and the cards of a file read.
extension AxtProfileFiles on AxtFiles {
  /// The own Profile as an AXT file (obf-1332, ADR 0088), named by
  /// [profileAxtFileName]: one `ProfileCard` record holding the card
  /// [ProfileCards.profileCardText] makes, picture and all, with [back]
  /// when it answers a card the user opened, signed with the Profile's
  /// AXT key, made here when none counts (ADR 0084). Written on a store
  /// in memory: the library's state here stays as it is. Null when no
  /// card is made here: before the own Profile exists, while this
  /// Device's key is not bound to it, and in a Legacy space.
  Future<Uint8List?> writeProfile({bool back = false}) async {
    final record = _ownProfileRecord(store, back: back);
    if (record == null) return null;
    final seed = store.makeAxtKey();
    if (seed == null) return null;
    final node = await _profileNode(store, seed);
    return node.writeFile([record]);
  }

  /// Opens each card of [file] ([AxtFile.profileCards]) as a card file
  /// opens ([ProfileCards.openProfileCardText]), never in person: what
  /// each did, in the file's order. Nothing else of the file is taken.
  List<CardOpened> openProfiles(AxtFile file) => [
    for (final card in file.profileCards) store.openProfileCardText(card),
  ];
}

/// How an exchange of Profiles nearby ended for one connection.
enum ProfileExchangeEnd {
  /// The connection opened and ended: [ProfileExchanged.taken] says what
  /// the other person's card did, [ProfileExchanged.sent] whether the own
  /// went across.
  exchanged,

  /// The other phone signs with a key of the user's own, or its code is
  /// one: nothing is taken, and nothing goes.
  ownDevice,

  /// No address of the code answered.
  notConnected,

  /// The text is no AXT code of a phone on the local network.
  noCode,

  /// This Device makes no Profile card: no own Profile yet, its key not
  /// bound to it yet, or a Legacy space.
  noCard,
}

/// How an exchange of Profiles nearby ended for one connection, what
/// taking the other person's card did, and whether the own went across.
final class ProfileExchanged {
  const ProfileExchanged(this.end, {this.taken, this.sent = false});

  final ProfileExchangeEnd end;

  /// What the card reader made of the other person's card, as opening a
  /// card file makes of it, never offering "Send yours back": the own
  /// card goes in the same step. Null when none came.
  final CardOpened? taken;

  /// Whether the other phone acknowledged the own card.
  final bool sent;
}

/// One connection of an exchange of Profiles: each side offers its own
/// `ProfileCard` once the other's manifest is in, accepts the other's,
/// sends its own once accepted, takes the one that comes, and closes once
/// it took the other's and its own was acknowledged or declined.
final class _ProfileSwap {
  _ProfileSwap(this._store, this._record, {this.scanned});

  final Store _store;
  final OutgoingRecord _record;

  /// The key the scanned code named, in hexadecimal; null on the
  /// listening side, which cannot tell who scanned its code.
  final String? scanned;

  AxtConnection? connection;
  bool _opened = false;
  bool _own = false;
  bool _offered = false;
  bool _sent = false;
  bool _declined = false;
  CardOpened? _taken;
  final done = Completer<ProfileExchanged>();

  /// Takes the card of [change], the first of the connection: in person
  /// only on the scanning side and from the key its code named, as the
  /// library closes a connection to a code whose key the other phone does
  /// not prove; on the listening side never, as it cannot prove the other
  /// phone scanned its code. Runs in the library's transaction: it calls
  /// no method of the connection there.
  void take(RecordChange change) {
    if (_own || _taken != null || change.type != AxtTypes.profileCard) return;
    final opened = _store.openProfileCardText(
      _profileCardOf(change.value) ?? '',
      inPerson: scanned != null && change.sender == scanned,
    );
    _taken = (taken: opened.taken, id: opened.id, offerBack: false);
    unawaited(Future(_closeWhenDone));
  }

  Future<void> on(ConnectionEvent event) async {
    final connection = this.connection;
    if (connection == null) return;
    switch (event) {
      case PeerConnected(:final key, :final firstContact):
        _opened = true;
        if (AxtFiles(_store)._ownSender(key)) {
          _own = true;
          await connection.close();
        } else if (firstContact) {
          // Nothing is remembered: the library's store is in memory.
          await connection.acceptPeer();
        }
      case ManifestReceived() when !_own && !_offered:
        _offered = true;
        try {
          await connection.offer([(type: _profileCardType, count: 1)]);
        } on StateError {
          await connection.close();
        }
      case OfferWaiting(:final offerId, :final types) when !_own:
        await connection.answerOffer(offerId, {
          for (final t in types)
            if (t.type.name == AxtTypes.profileCard) t.type.name,
        });
      case OfferAnswered(:final accepted) when !_own:
        if (accepted.contains(AxtTypes.profileCard)) {
          try {
            await connection.send([_record]);
          } on StateError {
            _declined = true;
          }
        } else {
          _declined = true;
        }
        await _closeWhenDone();
      case RecordsAcknowledged(:final records):
        if (records.any((r) => r.id == _record.id)) _sent = true;
        await _closeWhenDone();
      case ConnectionEnded():
        if (!done.isCompleted) done.complete(outcome());
      default:
        break;
    }
  }

  /// Closes the connection once the other card is taken and the own went
  /// across or was declined.
  Future<void> _closeWhenDone() async {
    if (_taken != null && (_sent || _declined)) await connection?.close();
  }

  /// How it ended, as far as it came.
  ProfileExchanged outcome() {
    if (_own) return const ProfileExchanged(ProfileExchangeEnd.ownDevice);
    if (!_opened) {
      return const ProfileExchanged(ProfileExchangeEnd.notConnected);
    }
    return ProfileExchanged(
      ProfileExchangeEnd.exchanged,
      taken: _taken,
      sent: _sent,
    );
  }

  /// The connection ended without [ConnectionEnded].
  void ended() {
    if (!done.isCompleted) done.complete(outcome());
  }
}

/// A phone showing its code for an exchange of Profiles nearby, from
/// [ProfileExchange.listen] until [close] (obf-1332, ADR 0088): it shows
/// [code], the small QR code of its AXT key and where it listens, and
/// exchanges cards with each phone that scans it, taking theirs not
/// verified ([exchanged]), as it cannot prove who scanned. Nothing is
/// stored but the Profiles taken.
final class ProfileExchange {
  ProfileExchange._(this._store, this._record);

  final Store _store;
  final OutgoingRecord _record;
  late final AxtListener _listener;
  late final String _code;
  late final StreamSubscription<AxtConnection> _accepting;
  final _exchanged = StreamController<ProfileExchanged>();
  final _swaps = <_ProfileSwap>[];

  /// The connection of each sender, by its key in hex.
  final _bySender = <String, _ProfileSwap>{};

  /// Listens for a phone that scans [code] on [address], or on every
  /// IPv4 address of the Device, on a port of the system's choice, with
  /// the Profile's AXT key, made here when none counts (ADR 0084). Null
  /// when this Device makes no Profile card.
  static Future<ProfileExchange?> listen(
    Store store, {
    InternetAddress? address,
  }) async {
    final record = _ownProfileRecord(store);
    if (record == null) return null;
    final seed = store.makeAxtKey();
    if (seed == null) return null;
    final node = await _profileNode(store, seed);
    final exchange = ProfileExchange._(store, record);
    final listener = await node.listen(
      handlers: (
        onRecord: (change) async {
          exchange._bySender[change.sender]?.take(change);
        },
        currentValue: (_, _) async => null,
      ),
      address: address,
    );
    exchange
      .._listener = listener
      .._code = await listener.code.text()
      .._accepting = listener.connections.listen(exchange._connected);
    return exchange;
  }

  /// The text of the QR code to show: the AXT key and where it listens,
  /// whatever the Profile's name or Devices.
  String get code => _code;

  /// How each connection ended, until [close].
  Stream<ProfileExchanged> get exchanged => _exchanged.stream;

  void _connected(AxtConnection connection) {
    final swap = _ProfileSwap(_store, _record)..connection = connection;
    _swaps.add(swap);
    connection.events.listen((event) async {
      if (event case PeerConnected(:final key)) _bySender[hex(key)] = swap;
      await swap.on(event);
    }, onDone: swap.ended);
    unawaited(
      swap.done.future.then((outcome) {
        if (!_exchanged.isClosed) _exchanged.add(outcome);
      }),
    );
  }

  /// Stops listening, closes every connection and waits a little for
  /// what they still owe.
  Future<void> close() async {
    await _accepting.cancel();
    await _listener.close();
    for (final swap in _swaps) {
      await swap.connection?.close();
    }
    for (final swap in _swaps) {
      await swap.done.future.timeout(
        const Duration(seconds: 2),
        onTimeout: swap.outcome,
      );
    }
    // Not awaited: it waits for a listener that may never have come.
    unawaited(_exchanged.close());
  }

  /// Scans [code], the text of another phone's code for an exchange of
  /// Profiles, connects to it with the Profile's AXT key, made here when
  /// none counts, sends the own card and takes theirs, verified, as a
  /// card scanned in person: the library closes a connection whose other
  /// end does not prove the key the code names. Ends once both cards went
  /// across, the other phone closed, or after [wait], closing then.
  static Future<ProfileExchanged> scan(
    Store store,
    String code, {
    Duration wait = const Duration(seconds: 30),
  }) async {
    final QrPayload payload;
    try {
      payload = await QrPayload.parse(code);
    } on AxtException {
      return const ProfileExchanged(ProfileExchangeEnd.noCode);
    }
    if (payload.join || payload.local == null) {
      return const ProfileExchanged(ProfileExchangeEnd.noCode);
    }
    final files = AxtFiles(store);
    if (files._ownSender(payload.signingKey)) {
      return const ProfileExchanged(ProfileExchangeEnd.ownDevice);
    }
    final record = _ownProfileRecord(store);
    final seed = record == null ? null : store.makeAxtKey();
    if (record == null || seed == null) {
      return const ProfileExchanged(ProfileExchangeEnd.noCard);
    }
    final node = await _profileNode(store, seed);
    final swap = _ProfileSwap(store, record, scanned: hex(payload.signingKey));
    final AxtConnection connection;
    try {
      connection = await node.connectToCode(
        payload,
        handlers: (
          onRecord: (change) async {
            swap.take(change);
          },
          currentValue: (_, _) async => null,
        ),
      );
    } on IOException {
      return const ProfileExchanged(ProfileExchangeEnd.notConnected);
    }
    swap.connection = connection;
    connection.events.listen(swap.on, onDone: swap.ended);
    return swap.done.future.timeout(
      wait,
      onTimeout: () async {
        await connection.close();
        return swap.done.future.timeout(
          const Duration(seconds: 2),
          onTimeout: swap.outcome,
        );
      },
    );
  }
}
