import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'test_host.dart';

DateTime Function() ticking() {
  var now = DateTime.utc(2026, 3, 1, 9);
  return () => now = now.add(const Duration(seconds: 1));
}

Matcher failsWith(SyncFailure failure) =>
    throwsA(isA<SyncException>().having((e) => e.failure, 'failure', failure));

void main() {
  group('a paired Device syncing on its own', () {
    late Store desk;
    late Store phone;
    late TestHost host;

    /// Pairs the phone with the desk once by code, and the desk
    /// remembers the phone as the desktop does after a session.
    Future<PairedDevice> pair() async {
      await lanSync(phone, decodePairCode(host.code())!, name: 'Phone');
      desk.rememberDevice(
        PairedDevice(
          id: phone.deviceId,
          name: 'Phone',
          fingerprint: '',
          host: null,
          port: null,
          lastSync: desk.clock(),
        ),
      );
      return phone.pairedDevice(desk.deviceId)!;
    }

    setUp(() async {
      final clock = ticking();
      desk = Store.inMemory(clock: clock);
      phone = Store.inMemory(clock: clock);
      host = TestHost(desk);
      await host.start();
    });

    tearDown(() => host.stop());

    test('Devices sharing no wire format name the one to update, and '
        'an automatic sync keeps it to be announced once (ADR 0019)', () async {
      final device = await pair();
      Future<void> join() => pairedSync(
        phone,
        device,
        host: '127.0.0.1',
        port: host.port,
        name: 'Phone',
      );
      // A host of a later version that no longer speaks this one's.
      host.formats = (
        oldest: newestSyncFormat + 1,
        newest: newestSyncFormat + 2,
      );
      await expectLater(join(), failsWith(SyncFailure.updateHere));
      await expectLater(join(), failsWith(SyncFailure.updateHere));
      expect(phone.takeUpdateNotices(), [(desk.deviceId, UpdateNeeded.here)]);
      expect(phone.takeUpdateNotices(), isEmpty, reason: 'announced once');
      await expectLater(join(), failsWith(SyncFailure.updateHere));
      expect(phone.takeUpdateNotices(), isEmpty);
      // An older host: the desk needs the update, which is news.
      host.formats = (oldest: 1, newest: oldestSyncFormat - 1);
      await expectLater(join(), failsWith(SyncFailure.updateThere));
      expect(phone.takeUpdateNotices(), [(desk.deviceId, UpdateNeeded.there)]);
      // A host speaking this format among others syncs in it, and the
      // notice is forgotten.
      host.formats = (oldest: 1, newest: newestSyncFormat + 3);
      Notes(desk).capture('Synced again');
      await join();
      expect(host.bodies.last['format'], newestSyncFormat);
      expect(Notes(phone).all().map((n) => n.text), contains('Synced again'));
      phone.noteUpdateNeeded(desk.deviceId, UpdateNeeded.there);
      host.formats = ownFormats;
      await join();
      expect(phone.takeUpdateNotices(), isEmpty);
    });

    test('format ranges meet in the newest both speak', () {
      expect(encodeFormats(ownFormats), '4-4');
      expect(parseFormats('3-6'), (oldest: 3, newest: 6));
      expect(parseFormats('5'), (oldest: 5, newest: 5));
      for (final text in [null, '', 'x', '6-3', '0-2']) {
        expect(parseFormats(text), (oldest: 1, newest: 1), reason: '$text');
      }
      expect(commonFormat((oldest: 3, newest: 6), (oldest: 2, newest: 5)), 5);
      expect(commonFormat((oldest: 1, newest: 3)), isNull);
      expect(updateNeeded((oldest: 1, newest: 3)), SyncFailure.updateThere);
      expect(updateNeeded((oldest: 5, newest: 6)), SyncFailure.updateHere);
      expect(formatOf({}), 1, reason: 'a missing format is 1');
      expect(formatOf({'format': '4'}), 0);
      expect(speaksFormat(1), isFalse);
    });

    test('the proof covers the host and the nonce, as the desktop reads '
        'it', () {
      expect(
        String.fromCharCodes(pairedProofBytes('desk', 'n0nce')),
        '["auto","desk","n0nce"]',
      );
    });

    test('syncs without the PIN once paired, a fresh nonce each '
        'time', () async {
      final device = await pair();
      Notes(desk).capture('Done on the desk');
      final result = await pairedSync(
        phone,
        device,
        host: '127.0.0.1',
        port: host.port,
        name: 'Phone',
      );
      expect(result.session.applied, isNotEmpty);
      expect(
        [for (final n in Notes(phone).all()) n.text],
        ['Done on the desk'],
      );
      Notes(phone).capture('From the phone');
      await pairedSync(
        phone,
        device,
        host: '127.0.0.1',
        port: host.port,
        name: 'Phone',
      );
      expect(Notes(desk).all().map((n) => n.text), contains('From the phone'));
      expect(host.nonces, hasLength(2));
      final remembered = phone.pairedDevice(desk.deviceId)!;
      expect(remembered.port, host.port);
      expect(remembered.fingerprint, device.fingerprint);
    });

    test('says when entries move, and not when there is nothing to '
        'exchange (obf-1368)', () async {
      final device = await pair();
      var moved = 0;
      Future<void> join() => pairedSync(
        phone,
        device,
        host: '127.0.0.1',
        port: host.port,
        name: 'Phone',
        moving: () => moved++,
      );
      Notes(desk).capture('Done on the desk');
      await join();
      expect(moved, 1, reason: 'the desk had news');
      await join();
      expect(moved, 1, reason: 'nothing to exchange');
      Notes(phone).capture('From the phone');
      await join();
      expect(moved, 2, reason: 'the phone had news');
    });

    test('a host that does not know this Device, or switched it off, '
        'says no', () async {
      final device = await pair();
      desk.setAutoSync(phone.deviceId, false);
      Notes(phone).capture('Not for the desk');
      await expectLater(
        pairedSync(
          phone,
          device,
          host: '127.0.0.1',
          port: host.port,
          name: 'Phone',
        ),
        failsWith(SyncFailure.declined),
      );
      desk.setAutoSync(phone.deviceId, true);
      desk.forgetDevice(phone.deviceId);
      await expectLater(
        pairedSync(
          phone,
          device,
          host: '127.0.0.1',
          port: host.port,
          name: 'Phone',
        ),
        failsWith(SyncFailure.declined),
      );
      expect(Notes(desk).all(), isEmpty);
    });

    test('another certificate than the pinned one gets nothing but the '
        'question for a successor, with a nonce only (obf-1169)', () async {
      final device = await pair();
      final before = host.paths.length;
      final sent = host.bodies.length;
      final other = PairedDevice(
        id: device.id,
        name: device.name,
        fingerprint: '00' * 32,
        host: device.host,
        port: device.port,
        lastSync: device.lastSync,
      );
      await expectLater(
        pairedSync(
          phone,
          other,
          host: '127.0.0.1',
          port: host.port,
          name: 'Phone',
        ),
        failsWith(SyncFailure.wrongHost),
      );
      expect(host.paths.skip(before), ['GET /challenge', 'GET $successorPath']);
      expect(host.bodies, hasLength(sent));
    });

    test('a Device that never hosted, or a public address, is not '
        'tried', () async {
      final device = await pair();
      final joinedOnly = PairedDevice(
        id: device.id,
        name: device.name,
        fingerprint: '',
        host: null,
        port: null,
        lastSync: device.lastSync,
      );
      final before = host.requests;
      await expectLater(
        pairedSync(
          phone,
          joinedOnly,
          host: '127.0.0.1',
          port: host.port,
          name: 'Phone',
        ),
        failsWith(SyncFailure.wrongHost),
      );
      await expectLater(
        pairedSync(phone, device, host: '8.8.8.8', port: 443, name: 'Phone'),
        failsWith(SyncFailure.notPrivate),
      );
      expect(host.requests, before);
    });

    test('the address typed by hand is reached outside the local network, '
        'and the address found stays (#267)', () async {
      final device = await pair();
      // A name, as a Tailscale name is: no address of the local network.
      await expectLater(
        pairedSync(
          phone,
          device,
          host: 'localhost',
          port: host.port,
          name: 'Phone',
        ),
        failsWith(SyncFailure.notPrivate),
      );
      phone.setHandAddress(device.id, 'LocalHost');
      Notes(desk).capture('Through the VPN');
      final [at, ...] = phone.pairedAddresses(device);
      expect(at, (host: 'localhost', port: host.port));
      await pairedSync(
        phone,
        device,
        host: at.host,
        port: at.port,
        name: 'Phone',
      );
      expect(Notes(phone).all().map((n) => n.text), ['Through the VPN']);
      final kept = phone.pairedDevice(desk.deviceId)!;
      expect((kept.host, kept.port), ('127.0.0.1', host.port));
    });

    test('only a verified key of a paired Device that syncs on its own is '
        'trusted', () async {
      await pair();
      final proof = phone.signingKey.sign(
        pairedProofBytes(desk.deviceId, 'n1'),
      );
      bool trusted(String nonce, String? proof) => trustsPairedJoiner(
        desk,
        device: phone.deviceId,
        nonce: nonce,
        proof: proof,
      );
      expect(trusted('n1', proof), isTrue);
      expect(trusted('n2', proof), isFalse, reason: 'another nonce');
      expect(trusted('n1', null), isFalse);
      final impostor = Store.inMemory(clock: ticking());
      expect(
        trusted(
          'n1',
          impostor.signingKey.sign(pairedProofBytes(desk.deviceId, 'n1')),
        ),
        isFalse,
        reason: 'a claimed id',
      );
    });
  });

  group('the paired Devices', () {
    test('sync on their own unless switched off, and forgetting one '
        'clears its switch', () {
      final store = Store.inMemory(clock: ticking());
      PairedDevice device(String id, String fingerprint) => PairedDevice(
        id: id,
        name: id,
        fingerprint: fingerprint,
        host: '192.168.1.5',
        port: 4000,
        lastSync: DateTime.utc(2026),
      );
      store.rememberDevice(device('desk', 'ab' * 32));
      store.rememberDevice(device('phone', ''));
      expect(store.autoSyncOn('desk'), isTrue);
      expect([for (final d in store.autoSyncDevices()) d.id], ['desk']);
      store.setAutoSync('desk', false);
      expect(store.autoSyncOn('desk'), isFalse);
      expect(store.autoSyncDevices(), isEmpty);
      store.forgetDevice('desk');
      expect(store.autoSyncOn('desk'), isTrue);
      expect(store.allEntries(), isEmpty, reason: 'never synced');
    });

    test('remember Conflicts a background sync brought until they are '
        'announced', () {
      final store = Store.inMemory(clock: ticking());
      expect(store.conflictsArrived, isFalse);
      store.conflictsArrived = true;
      expect(store.conflictsArrived, isTrue);
      store.conflictsArrived = false;
      expect(store.conflictsArrived, isFalse);
    });
  });

  group('the schedule (obf-1365)', () {
    final t0 = DateTime.utc(2026, 3, 1, 9);
    DateTime at(int seconds) => t0.add(Duration(seconds: seconds));

    test('nothing is due before the app shows', () {
      final s = AutoSyncSchedule();
      expect(s.next, isNull);
      expect(s.take(t0), isFalse);
    });

    test('showing syncs nothing at once; a round comes each minute', () {
      final s = AutoSyncSchedule()..shown(t0);
      expect(s.take(t0), isFalse);
      expect(s.next, at(60));
      expect(s.take(at(59)), isFalse);
      expect(s.take(at(60)), isTrue);
      expect(s.take(at(61)), isFalse, reason: 'taken');
      expect(s.next, at(120));
    });

    test('coming back within the minute keeps the round planned', () {
      final s = AutoSyncSchedule()..shown(t0);
      s.shown(at(30));
      expect(s.next, at(60));
    });

    test('coming back after a round was missed waits a minute', () {
      final s = AutoSyncSchedule()..shown(t0);
      s.shown(at(300));
      expect(s.take(at(300)), isFalse);
      expect(s.next, at(360));
    });
  });
}
