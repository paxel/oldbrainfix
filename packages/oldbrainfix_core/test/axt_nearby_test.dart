import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:axt_protocol/axt_protocol.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'axt_types_test.dart' show App, Memory, note, noteType;
import 'people_test.dart' show device;
import 'shared_areas_test.dart' show ticking;

DateTime _utc(DateTime utc) => utc;

const _wait = Duration(seconds: 30);

/// This machine's address on its network: a code never names the
/// loopback, so these tests need a network.
Future<InternetAddress> _lan() async {
  final found = await NetworkInterface.list(type: InternetAddressType.IPv4);
  return found.expand((i) => i.addresses).firstWhere((a) => !a.isLoopback);
}

/// Old Brain Fix taking on this machine's network address, accepting or declining each app
/// it does not know, with every event it tells.
Future<(AxtNearbyTake, List<AxtNearbyEvent>, Future<void>)> _taking(
  Store store, {
  bool accept = true,
}) async {
  final take = await AxtNearbyTake.open(
    store,
    wallClock: _utc,
    address: await _lan(),
  );
  final events = <AxtNearbyEvent>[];
  final closed = Completer<void>();
  take.events.listen((event) async {
    events.add(event);
    switch (event) {
      case AxtNearbyKeyUnknown(:final connection):
        accept ? await take.accept(connection) : await take.decline(connection);
      case AxtNearbyClosed():
        if (!closed.isCompleted) closed.complete();
      default:
        break;
    }
  });
  return (take, events, closed.future.timeout(_wait));
}

/// Another app with the key [seed] that sends [records] of `Note` to the
/// app of [code], accepting its key.
Future<void> _sendFrom(
  Uint8List seed,
  String code,
  List<OutgoingRecord> records,
) async {
  final node = await AxtNode.open(
    store: Memory(),
    signingSeed: seed,
    manifest: {
      'app_name': 'cat-a-log',
      'app_url': null,
      'formats': [1],
      'takes': <Object?>[],
      'any_type': null,
      'sends': null,
      'encryption_key': null,
      'relay': null,
    },
    clock: () => DateTime.utc(2026, 11, 21),
  );
  final connection = await node.connectToCode(
    await QrPayload.parse(code),
    handlers: (onRecord: (_) async {}, currentValue: (_, _) async => null),
  );
  final ended = Completer<void>();
  connection.events.listen((event) async {
    switch (event) {
      case PeerConnected(:final firstContact) when firstContact:
        await connection.acceptPeer();
      case ManifestReceived():
        await connection.offer([(type: noteType, count: records.length)]);
      case OfferAnswered():
        await connection.send(records);
      case RecordsAcknowledged():
        await connection.close();
      case ConnectionEnded():
        if (!ended.isCompleted) ended.complete();
      default:
        break;
    }
  });
  await ended.future.timeout(_wait);
}

void main() {
  late DateTime Function() clock;
  late Store ann;
  late Store ben;

  setUp(() {
    clock = ticking();
    ann = device(clock, 'Ann');
    ben = device(clock, 'Ben');
  });

  test('Notes sent to an app nearby come in once its key is '
      'accepted', () async {
    final notes = Notes(ann);
    final milk = notes.capture('Milk').id;
    final bread = notes.capture('Bread').id;
    final dentist = notes.capture('Dentist').id;
    Routines(ann).spawn(
      dentist,
      Schedule(start: Day(2026, 12, 3), times: [ClockTime(10, 0)]),
    );
    final ids = [milk, bread, dentist];

    var (take, events, closed) = await _taking(ben);
    var send = await AxtNearbySend.start(ann, take.code, ids);
    var end = await send.done.timeout(_wait);
    await closed;
    expect(end.end, AxtNearbyEnd.sent);
    expect((end.sent, end.acknowledged), (3, 3));
    expect(events.whereType<AxtNearbyKeyUnknown>().map((e) => e.appName), [
      'Old Brain Fix',
    ]);
    expect(take.taken, 3);
    await take.close();
    final sender = hex(ann.axtPublicKey!);
    final taken = Notes(ben).unsorted()
      ..sort((a, b) => a.text.compareTo(b.text));
    expect([for (final n in taken) n.text], ['Bread', 'Dentist', 'Milk']);
    for (final n in taken) {
      final from = AxtFiles(ben).from(n.id)!;
      expect(from.version, 0);
      expect(from.sender, sender);
    }
    expect(Routines(ben).ofNote(taken[1].id), hasLength(1));

    // Remembered now: nothing asks, and what did not change comes no
    // more.
    (take, events, closed) = await _taking(ben, accept: false);
    send = await AxtNearbySend.start(ann, take.code, ids);
    end = await send.done.timeout(_wait);
    await closed;
    expect((end.end, end.sent, end.acknowledged), (AxtNearbyEnd.sent, 3, 3));
    expect(events.whereType<AxtNearbyKeyUnknown>(), isEmpty);
    expect(take.taken, 0);
    await take.close();
    expect(Notes(ben).unsorted(), hasLength(3));

    // A change comes as one, keeping the version the Note was taken
    // with.
    notes.edit(milk, 'Milk and eggs');
    (take, events, closed) = await _taking(ben, accept: false);
    send = await AxtNearbySend.start(ann, take.code, ids);
    await send.done.timeout(_wait);
    await closed;
    expect(take.taken, 1);
    await take.close();
    expect(Notes(ben).byId(taken[2].id)!.text, 'Milk and eggs');
    expect(AxtFiles(ben).from(taken[2].id)!.version, 0);
  });

  test('an app declined brings nothing and is not remembered', () async {
    final milk = Notes(ann).capture('Milk').id;
    final (take, _, closed) = await _taking(ben, accept: false);
    final send = await AxtNearbySend.start(ann, take.code, [milk]);
    final end = await send.done.timeout(_wait);
    await closed;
    expect(end.end, AxtNearbyEnd.declined);
    expect(take.taken, 0);
    await take.close();
    expect(Notes(ben).all(), isEmpty);
    final key = hex(ann.axtPublicKey!);
    for (final row in ben.database.select('SELECT key, value FROM axt_state')) {
      final value = row['value'] as List<int>;
      expect(row['key'] as String, isNot(contains(key)));
      expect(String.fromCharCodes(value), isNot(contains(key)));
      expect(hex(value), isNot(contains(key)));
    }
  });

  test("a key of the user's own is neither sent to nor taken from", () async {
    final (take, events, closed) = await _taking(ben);
    await expectLater(
      AxtNearbySend.start(ben, take.code, const []),
      throwsA(
        isA<AxtNearbyRefused>().having(
          (e) => e.reason,
          'reason',
          AxtNearbyRefusal.ownDevice,
        ),
      ),
    );
    await expectLater(
      AxtNearbySend.start(ben, 'AXT:NOCODE', const []),
      throwsA(
        isA<AxtNearbyRefused>().having(
          (e) => e.reason,
          'reason',
          AxtNearbyRefusal.noCode,
        ),
      ),
    );
    // An app that signs with this Device's own key, as an older file of
    // it did (ADR 0084).
    unawaited(
      _sendFrom(ben.signingKey.seed, take.code, [
        OutgoingRecord(
          '3c4d5e6f-7a8b-4c9d-8e0f-1a2b3c4d5e6f',
          noteType,
          note('Milk'),
        ),
      ]).catchError((_) {}),
    );
    await closed;
    expect(events.whereType<AxtNearbyOwnDevice>(), hasLength(1));
    expect(events.whereType<AxtNearbyKeyUnknown>(), isEmpty);
    await take.close();
    expect(Notes(ben).all(), isEmpty);
  });

  test("a live change keeps the version taken, and another sender's "
      'changes nothing', () async {
    const id = '3c4d5e6f-7a8b-4c9d-8e0f-1a2b3c4d5e6f';
    final app = App(150);
    final bytes = await app.write(0, [
      OutgoingRecord(id, noteType, note('Milk')),
    ]);
    final file = await AxtFiles(ben).read(bytes, wallClock: _utc);
    final taken = AxtFiles(ben).take(file, [id]).single;
    final version = file.records.single.version;
    String text() => Notes(ben).byId(taken)!.text;

    // Another sender's record under the same id is no change of it.
    var (take, _, closed) = await _taking(ben);
    await _sendFrom(App(90).seed, take.code, [
      OutgoingRecord(id, noteType, note('Not from the app')),
    ]);
    await closed;
    expect(take.taken, 0);
    await take.close();
    expect(text(), 'Milk');

    // The sender's change comes, and the Note keeps the file's version,
    // so the file stays older than it.
    (take, _, closed) = await _taking(ben);
    await _sendFrom(app.seed, take.code, [
      OutgoingRecord(id, noteType, note('Milk and eggs')),
    ]);
    await closed;
    expect(take.taken, 1);
    await take.close();
    expect(text(), 'Milk and eggs');
    expect(AxtFiles(ben).from(taken)!.version, version);
    final again = await AxtFiles(ben).read(bytes, wallClock: _utc);
    expect(again.records.single.kind, AxtRecordKind.stale);
  });
}
