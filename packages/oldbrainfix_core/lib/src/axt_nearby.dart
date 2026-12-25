part of 'axt.dart';

// Apps nearby (obf-1033, ADR 0085): records taken from, and Notes sent
// to, another app on the same local network over a live connection of the
// AXT library, after a QR code. The desktop core does the same
// (`axt/nearby.rs`), polled where this one streams.

/// What happens while Old Brain Fix takes from apps nearby
/// ([AxtNearbyTake.events]), each of the connection [connection].
sealed class AxtNearbyEvent {
  const AxtNearbyEvent(this.connection);

  final int connection;
}

/// An app the library does not know connected: the person compares
/// [shortFingerprint] and answers with [AxtNearbyTake.accept] or
/// [AxtNearbyTake.decline]. Nothing of it is taken before.
final class AxtNearbyKeyUnknown extends AxtNearbyEvent {
  const AxtNearbyKeyUnknown(
    super.connection,
    this.appName,
    this.shortFingerprint,
  );

  final String? appName;
  final String shortFingerprint;
}

/// The other app's key is accepted and its manifest is in.
final class AxtNearbyReady extends AxtNearbyEvent {
  const AxtNearbyReady(super.connection);
}

/// A record of it came in as a new or changed Note; [count] of it so
/// far.
final class AxtNearbyTaken extends AxtNearbyEvent {
  const AxtNearbyTaken(super.connection, this.count);

  final int count;
}

/// It signs with a key of the user's own, which would make every Note
/// again: it is closed, and nothing of it is taken.
final class AxtNearbyOwnDevice extends AxtNearbyEvent {
  const AxtNearbyOwnDevice(super.connection);
}

/// It ended; nothing more comes of it.
final class AxtNearbyClosed extends AxtNearbyEvent {
  const AxtNearbyClosed(super.connection);
}

/// What [AxtNearbyTake] knows of one connection.
final class _Nearby {
  _Nearby(this.connection);

  final AxtConnection connection;

  /// The short fingerprint of a key the library does not know, until
  /// the person answers.
  String? asking;
  bool accepted = false;
  bool manifest = false;
  bool own = false;
  int taken = 0;
  final ended = Completer<void>();
}

/// Old Brain Fix listening for apps nearby, from [AxtNearbyTake.open]
/// until [close]: it shows [code], accepts every type it is offered, and
/// takes each record that comes as a record of a remembered sender's file
/// is taken ([AxtFiles.takeWith]), into Unsorted, with `axtFrom` version 0,
/// in the library's transaction, with its state.
final class AxtNearbyTake {
  AxtNearbyTake._(this._files, this._state, this._wallClock);

  final AxtFiles _files;
  final AxtState _state;
  final WallClock _wallClock;
  late final AxtListener _listener;
  late final String _code;
  late final StreamSubscription<AxtConnection> _accepting;
  final _events = StreamController<AxtNearbyEvent>();
  final _connections = <int, _Nearby>{};

  /// The connection last opened by each sender, by its key in hex.
  final _bySender = <String, int>{};

  /// The descriptions of the types offered, by full name, which give the
  /// text of a type none of [AxtTypes.taken] names.
  final _descriptions = <String, Map<String, Object?>>{};
  int _taken = 0;

  /// Listens for apps nearby on [address], or on every IPv4 address of
  /// the Device, on a port of the system's choice.
  static Future<AxtNearbyTake> open(
    Store store, {
    required WallClock wallClock,
    InternetAddress? address,
  }) async {
    final files = AxtFiles(store);
    final state = AxtState.load(store);
    final node = await files._sending(state);
    final take = AxtNearbyTake._(files, state, wallClock);
    final listener = await node.listen(
      handlers: (onRecord: take._onRecord, currentValue: (_, _) async => null),
      address: address,
    );
    take
      .._listener = listener
      .._code = await listener.code.text()
      .._accepting = listener.connections.listen(take._connected);
    return take;
  }

  /// The text of the QR code to show: this Device's AXT key and where it
  /// listens.
  String get code => _code;

  /// What happens, until [close].
  Stream<AxtNearbyEvent> get events => _events.stream;

  /// How many records came in as new or changed Notes so far.
  int get taken => _taken;

  Store get _store => _files.store;

  void _emit(AxtNearbyEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  void _connected(AxtConnection connection) {
    final number = _connections.length;
    final nearby = _connections[number] = _Nearby(connection);
    connection.events.listen(
      (event) => _on(number, nearby, event),
      onDone: () {
        if (!nearby.ended.isCompleted) nearby.ended.complete();
      },
    );
  }

  Future<void> _on(int number, _Nearby nearby, ConnectionEvent event) async {
    final connection = nearby.connection;
    switch (event) {
      case PeerConnected(
        :final key,
        :final shortFingerprint,
        :final firstContact,
      ):
        _bySender[hex(key)] = number;
        if (_files._ownSender(key)) {
          nearby.own = true;
          _emit(AxtNearbyOwnDevice(number));
          await connection.close();
        } else if (firstContact) {
          nearby.asking = shortFingerprint;
        } else {
          nearby.accepted = true;
        }
      case ManifestReceived(:final appName) when !nearby.own:
        nearby.manifest = true;
        if (nearby.asking case final fingerprint?) {
          _emit(AxtNearbyKeyUnknown(number, appName, fingerprint));
        } else if (nearby.accepted) {
          _emit(AxtNearbyReady(number));
        }
      case OfferWaiting(:final offerId, :final types) when !nearby.own:
        for (final t in types) {
          if (t.type.toJson() case final Map<String, Object?> json) {
            _descriptions[t.type.name] = json;
          }
        }
        // The manifest takes any type: every one offered, but a Profile
        // card, which only the exchange of Profiles takes (obf-1332).
        await connection.answerOffer(offerId, {
          for (final t in types)
            if (t.type.name != AxtTypes.profileCard) t.type.name,
        });
      case ConnectionEnded():
        // What the library wrote after the last record goes too.
        _state.commit(_store);
        _emit(AxtNearbyClosed(number));
        if (!nearby.ended.isCompleted) nearby.ended.complete();
      default:
        break;
    }
  }

  /// Takes [change] in the library's transaction, with the state it
  /// holds.
  Future<void> _onRecord(RecordChange change) async {
    var took = false;
    _state.commit(
      _store,
      also: () => took = _files._takeLive(change, _descriptions, _wallClock),
    );
    if (!took) return;
    _taken++;
    final number = _bySender[change.sender];
    final nearby = number == null ? null : _connections[number];
    if (number == null || nearby == null) return;
    nearby.taken++;
    _emit(AxtNearbyTaken(number, nearby.taken));
  }

  /// The person accepts the app of [AxtNearbyKeyUnknown] on [connection]:
  /// the library remembers it as a sender, written now.
  Future<void> accept(int connection) async {
    final nearby = _connections[connection];
    if (nearby == null || nearby.own || nearby.ended.isCompleted) {
      throw StateError('no app to accept on $connection');
    }
    await nearby.connection.acceptPeer();
    _state.commit(_store);
    nearby
      ..asking = null
      ..accepted = true;
    if (nearby.manifest) _emit(AxtNearbyReady(connection));
  }

  /// The person declines the app on [connection]: it is closed, and the
  /// library's state stays without it.
  Future<void> decline(int connection) async {
    await _connections[connection]?.connection.close();
  }

  /// Stops listening, closes every connection, waits a little for what
  /// they still owe, and writes the library's state.
  Future<void> close() async {
    await _accepting.cancel();
    await _listener.close();
    for (final nearby in _connections.values) {
      await nearby.connection.close();
    }
    for (final nearby in _connections.values) {
      await nearby.ended.future.timeout(
        const Duration(seconds: 2),
        onTimeout: () {},
      );
    }
    _state.commit(_store);
    await _events.close();
  }
}

extension on AxtFiles {
  /// Takes the record [change] of a live connection as a remembered
  /// sender's file takes it, into Unsorted, a type none of
  /// [AxtTypes.taken] names by [descriptions]. Whether it made or changed
  /// a Note: a record that may not change the Note taken under its id,
  /// or whose Note may not be changed here, is left out.
  bool _takeLive(
    RecordChange change,
    Map<String, Map<String, Object?>> descriptions,
    WallClock wallClock,
  ) {
    // A Profile card is never a Note (obf-1332).
    if (change.type == AxtTypes.profileCard) return false;
    final value = change.value;
    final type = value == null ? null : change.type;
    final record = AxtRecord(
      id: change.id,
      version: 0,
      type: type,
      result: change.outcome.code,
      draft: type == null || value == null
          ? null
          : _draft(type, value, wallClock, descriptions[type]),
    );
    final _Plan plan;
    try {
      plan = _plan(change.sender, [record], {record.id}, null, live: true);
    } on ArgumentError {
      return false;
    } on StateError {
      return false;
    }
    final changes = plan.records.any((r) => r.changes && !r.kept);
    final made = _write(change.sender, plan, null);
    return changes || made.isNotEmpty;
  }
}

/// Why [AxtNearbySend.start] does not connect.
enum AxtNearbyRefusal {
  /// The text is no AXT code of an app on the local network.
  noCode,

  /// The code is one of the user's own: the Notes are there already.
  ownDevice,
}

/// [AxtNearbySend.start] does not connect, for [reason].
final class AxtNearbyRefused implements Exception {
  const AxtNearbyRefused(this.reason);

  final AxtNearbyRefusal reason;

  @override
  String toString() => 'AxtNearbyRefused(${reason.name})';
}

/// How sending to an app nearby ended.
enum AxtNearbyEnd {
  /// Records went ([AxtNearbySent.sent]), and some or all came back
  /// answered ([AxtNearbySent.acknowledged]).
  sent,

  /// The other app took none of the types offered, or closed before.
  declined,

  /// No address of the code answered.
  notConnected,

  /// The other app signs with a key of the user's own.
  ownDevice,

  /// It failed ([AxtNearbySent.message]).
  failed,
}

/// How sending to an app nearby ended, with how many records went and
/// came back answered.
final class AxtNearbySent {
  const AxtNearbySent(
    this.end, {
    this.sent = 0,
    this.acknowledged = 0,
    this.message,
  });

  final AxtNearbyEnd end;
  final int sent;
  final int acknowledged;
  final String? message;
}

/// Notes going to an app nearby, from [AxtNearbySend.start]: it offers
/// `Note` and `Task` once the other app's manifest is in, sends the
/// records of the types it accepts as [AxtFiles.write] writes them, and
/// closes once each is acknowledged ([done]).
final class AxtNearbySend {
  AxtNearbySend._(this._store, this._state, this._records);

  final Store _store;
  final AxtState _state;
  final List<OutgoingRecord> _records;
  AxtConnection? _connection;
  final _done = Completer<AxtNearbySent>();
  final _offered = <String>{};
  final _accepted = <String>{};
  final _acknowledged = <String>{};
  int _sent = 0;
  bool _answered = false;
  bool _own = false;
  String? _failure;

  /// Connects to the app nearby whose code is [code] and sends it the
  /// Notes [noteIds] as [AxtFiles.write] writes them, a Login's secrets
  /// with [secrets].
  ///
  /// Throws [AxtNearbyRefused] for a text that is no code of an app on
  /// the local network, and for a code of the user's own.
  static Future<AxtNearbySend> start(
    Store store,
    String code,
    Iterable<String> noteIds, {
    bool secrets = false,
  }) async {
    final QrPayload payload;
    try {
      payload = await QrPayload.parse(code);
    } on AxtException {
      throw const AxtNearbyRefused(AxtNearbyRefusal.noCode);
    }
    if (payload.join || payload.local == null) {
      throw const AxtNearbyRefused(AxtNearbyRefusal.noCode);
    }
    final files = AxtFiles(store);
    if (files._ownSender(payload.signingKey)) {
      throw const AxtNearbyRefused(AxtNearbyRefusal.ownDevice);
    }
    final records = files._outgoing(noteIds, secrets);
    final state = AxtState.load(store);
    final node = await files._sending(state);
    final send = AxtNearbySend._(store, state, records);
    try {
      final connection = send._connection = await node.connectToCode(
        payload,
        handlers: (onRecord: (_) async {}, currentValue: (_, _) async => null),
      );
      connection.events.listen(send._on);
    } on SocketException {
      send._done.complete(const AxtNearbySent(AxtNearbyEnd.notConnected));
    }
    return send;
  }

  /// How it ended, once it did, with the library's state written.
  Future<AxtNearbySent> get done => _done.future;

  /// How many records went so far.
  int get sent => _sent;

  /// How many of them the other app answered so far.
  int get acknowledged => _acknowledged.length;

  /// The person stops: the connection closes.
  Future<void> close() async {
    await _connection?.close();
  }

  Future<void> _on(ConnectionEvent event) async {
    final connection = _connection;
    if (connection == null) return;
    switch (event) {
      case PeerConnected(:final key, :final firstContact):
        if (AxtFiles(_store)._ownSender(key)) {
          _own = true;
          await connection.close();
        } else if (firstContact) {
          // The scanned code confirms the key.
          await connection.acceptPeer();
        }
      case ManifestReceived() when !_own && _offered.isEmpty:
        await _offer(connection);
      case OfferAnswered(:final accepted):
        _accepted.addAll(accepted);
        _answered = true;
        await _send(connection);
      case RecordsAcknowledged(:final records):
        _acknowledged.addAll([for (final r in records) r.id]);
        if (_sent > 0 && _acknowledged.length >= _sent) {
          await connection.close();
        }
      case ConnectionEnded():
        _state.commit(_store);
        if (!_done.isCompleted) _done.complete(_end());
      default:
        break;
    }
  }

  /// Offers the types of the records, each with their count.
  Future<void> _offer(AxtConnection connection) async {
    final types = <({TypeDescription type, int count})>[];
    for (final name in [AxtTypes.note, AxtTypes.task]) {
      final count = _records.where((r) => r.type?.name == name).length;
      if (count == 0) continue;
      types.add((type: _type(name), count: count));
      _offered.add(name);
    }
    if (types.isEmpty) {
      await connection.close();
      return;
    }
    try {
      await connection.offer(types);
    } on StateError catch (e) {
      _failure = '$e';
      await connection.close();
    }
  }

  /// Sends the records of the types the other app accepted.
  Future<void> _send(AxtConnection connection) async {
    if (_sent > 0) return;
    final records = [
      for (final r in _records)
        if (_accepted.contains(r.type?.name)) r,
    ];
    if (records.isEmpty) {
      await connection.close();
      return;
    }
    // Counted before they go: their acknowledgements may come first.
    _sent = records.length;
    try {
      await connection.send(records);
    } on StateError catch (e) {
      _sent = 0;
      _failure = '$e';
      await connection.close();
    }
  }

  AxtNearbySent _end() {
    if (_own) return const AxtNearbySent(AxtNearbyEnd.ownDevice);
    if (_sent == 0) {
      return _failure != null && _answered
          ? AxtNearbySent(AxtNearbyEnd.failed, message: _failure)
          : const AxtNearbySent(AxtNearbyEnd.declined);
    }
    return AxtNearbySent(
      AxtNearbyEnd.sent,
      sent: _sent,
      acknowledged: _acknowledged.length,
    );
  }
}
