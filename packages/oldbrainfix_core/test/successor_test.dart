import 'dart:io';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'backup_test.dart' show cheap, passphrase;

/// A clock a millisecond further at every look.
DateTime Function() ticking() {
  var now = DateTime.utc(2026, 3, 1, 9);
  return () => now = now.add(const Duration(milliseconds: 1));
}

Matcher fails(SyncFailure failure) =>
    throwsA(isA<SyncException>().having((e) => e.failure, 'failure', failure));

List<String> texts(Store store) =>
    [for (final n in Notes(store).all()) n.text]..sort();

void main() {
  late Directory dir;
  late DateTime Function() clock;
  late Store old;
  late Store peer;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('successor');
    clock = ticking();
    old = Store.inMemory(clock: clock);
    peer = Store.inMemory(clock: clock);
  });

  tearDown(() {
    old.close();
    peer.close();
    dir.deleteSync(recursive: true);
  });

  /// [old] and [peer] paired by code, [old] joining.
  Future<void> pair() async {
    final host = await PairingHost.start(
      peer,
      name: 'Peer',
      bind: InternetAddress.loopbackIPv4,
      ask: (_, _) async => true,
    );
    try {
      await lanSync(
        old,
        decodePairCode(host.pairCode(typed: true))!,
        name: 'Old phone',
      );
    } finally {
      await host.stop();
    }
  }

  /// A Store a folder Backup of [old] was restored into.
  Future<Store> restored() async {
    await setUpBackups(old, passphrase, kdf: cheap);
    final path = '${dir.path}/b.$backupExtension';
    await writeBackup(old, path);
    final store = Store.inMemory(clock: clock);
    addTearDown(store.close);
    final result = await restoreBackup(store, path, old.backupKey!);
    expect(result.paired, 1);
    return store;
  }

  Future<PairedHost> paired(Store store, String name) async {
    final host = await PairedHost.start(
      store,
      name: name,
      bind: InternetAddress.loopbackIPv4,
    );
    addTearDown(host.stop);
    return host;
  }

  group('the successor statement', () {
    test('verifies with the old key and with no other', () {
      final restoredHere = Store.inMemory(clock: clock);
      addTearDown(restoredHere.close);
      final statement = SuccessorStatement.make(
        old.signingKey,
        restoredHere.ownKeyRecord,
        'a' * 64,
      );
      expect(statement.old, old.deviceId);
      expect(statement.device, restoredHere.deviceId);
      expect(statement.signedBy(old.signingKey.publicKey), isTrue);
      expect(statement.signedBy(peer.signingKey.publicKey), isFalse);
      final read = SuccessorStatement.fromHeader(statement.header)!;
      expect(read.toJson(), statement.toJson());
      expect(read.signedBy(old.signingKey.publicKey), isTrue);
      // Another fingerprint than the one signed for.
      final moved = SuccessorStatement(
        old: statement.old,
        key: statement.key,
        fingerprint: 'b' * 64,
        signature: statement.signature,
      );
      expect(moved.signedBy(old.signingKey.publicKey), isFalse);
    });

    test('is taken only for a paired Device pinned as verified, signed by '
        'its key', () async {
      await pair();
      final next = Store.inMemory(clock: clock);
      addTearDown(next.close);
      final stranger = Store.inMemory(clock: clock);
      addTearDown(stranger.close);
      // Signed by another key than the old Device's.
      final forged = SuccessorStatement.make(
        stranger.signingKey,
        next.ownKeyRecord,
        'a' * 64,
      );
      expect(peer.takeSuccessor(forged), isNull);
      final posing = SuccessorStatement(
        old: old.deviceId,
        key: next.ownKeyRecord,
        fingerprint: 'a' * 64,
        signature: forged.signature,
      );
      expect(peer.takeSuccessor(posing), isNull);
      // Of a Device not paired here, whose key it holds all the same.
      peer.learnKeys([
        stranger.ownKeyRecord,
      ], verifiedDevice: stranger.deviceId);
      final unpaired = SuccessorStatement.make(
        stranger.signingKey,
        next.ownKeyRecord,
        'a' * 64,
      );
      expect(peer.takeSuccessor(unpaired), isNull);
      // Of a paired Device whose key is pinned on trust only.
      final tofu = Store.inMemory(clock: clock);
      addTearDown(tofu.close);
      peer
        ..learnKeys([tofu.ownKeyRecord])
        ..rememberDevice(
          PairedDevice(
            id: tofu.deviceId,
            name: 'Tofu',
            fingerprint: '',
            host: null,
            port: null,
            lastSync: clock(),
          ),
        );
      expect(
        peer.takeSuccessor(
          SuccessorStatement.make(tofu.signingKey, next.ownKeyRecord, 'a' * 64),
        ),
        isNull,
      );
      expect(peer.pairedDevice(next.deviceId), isNull);
      // Naming this Device as the successor.
      expect(
        peer.takeSuccessor(
          SuccessorStatement.make(old.signingKey, peer.ownKeyRecord, 'a' * 64),
        ),
        isNull,
      );
      expect(peer.pairedDevice(old.deviceId), isNotNull);
    });

    test('pairs the successor in the old one\'s place, another person\'s '
        'Device staying one', () async {
      await pair();
      peer
        ..rememberDevice(
          PairedDevice(
            id: old.deviceId,
            name: 'Old phone',
            fingerprint: 'c' * 64,
            host: '192.168.1.9',
            port: 4711,
            lastSync: clock(),
            shared: true,
          ),
        )
        ..setAutoSync(old.deviceId, false)
        ..setHandAddress(old.deviceId, 'phone.tail:4711');
      final next = Store.inMemory(clock: clock);
      addTearDown(next.close);
      final taken = peer.takeSuccessor(
        SuccessorStatement.make(old.signingKey, next.ownKeyRecord, 'd' * 64),
      );
      expect(taken, next.deviceId);
      expect(peer.pairedDevice(old.deviceId), isNull);
      final now = peer.pairedDevice(next.deviceId)!;
      expect(now.name, 'Old phone');
      expect(now.fingerprint, 'd' * 64);
      expect((now.host, now.port), ('192.168.1.9', 4711));
      expect(now.shared, isTrue);
      expect(peer.isSharedPeer(next.deviceId), isTrue);
      expect(peer.autoSyncOn(next.deviceId), isFalse);
      expect(peer.handAddress(next.deviceId)?.text, 'phone.tail:4711');
      expect(peer.pinnedKey(next.deviceId)?.trust, KeyTrust.verified);
      // The old key stays: what it wrote is still checked against it.
      expect(peer.pinnedKey(old.deviceId)?.trust, KeyTrust.verified);
    });
  });

  group('a restored Device', () {
    test('joins its paired Devices as the old one\'s successor, and the old '
        'one is declined after', () async {
      await pair();
      final next = await restored();
      expect(next.deviceId, isNot(old.deviceId));
      expect(next.pairedDevice(peer.deviceId), isNotNull);
      expect(next.successorStatement?.old, old.deviceId);

      Notes(peer).capture('From the peer');
      final onPeer = await paired(peer, 'Peer');
      Notes(next).capture('After the restore');
      final result = await pairedSync(
        next,
        next.pairedDevice(peer.deviceId)!,
        host: '127.0.0.1',
        port: onPeer.port,
        name: 'New phone',
      );
      expect(result.session.peer, peer.deviceId);
      expect(texts(next), ['After the restore', 'From the peer']);
      expect(texts(peer), contains('After the restore'));
      // The peer pairs the successor in the old one's place, with the
      // certificate it hosts with.
      expect(peer.pairedDevice(old.deviceId), isNull);
      expect(
        peer.pairedDevice(next.deviceId)?.fingerprint,
        hex(next.hostIdentity().fingerprint),
      );
      expect(peer.pinnedKey(next.deviceId)?.trust, KeyTrust.verified);

      // The old Device, if it still runs, is paired no more.
      await expectLater(
        pairedSync(
          old,
          old.pairedDevice(peer.deviceId)!,
          host: '127.0.0.1',
          port: onPeer.port,
          name: 'Old phone',
        ),
        fails(SyncFailure.declined),
      );
    });

    test('is joined by its paired Devices, which take it in the old one\'s '
        'place by its statement', () async {
      await pair();
      final next = await restored();
      Notes(next).capture('After the restore');
      final onNext = await paired(next, 'New phone');
      final result = await pairedSync(
        peer,
        peer.pairedDevice(old.deviceId)!,
        host: '127.0.0.1',
        port: onNext.port,
        name: 'Peer',
      );
      expect(result.session.peer, next.deviceId);
      expect(texts(peer), contains('After the restore'));
      expect(peer.pairedDevice(old.deviceId), isNull);
      expect(
        peer.pairedDevice(next.deviceId)?.fingerprint,
        hex(next.hostIdentity().fingerprint),
      );
    });

    test(
      'another host showing a certificate not pinned is still refused',
      () async {
        await pair();
        final stranger = Store.inMemory(clock: clock);
        addTearDown(stranger.close);
        final onStranger = await paired(stranger, 'Stranger');
        await expectLater(
          pairedSync(
            peer,
            peer.pairedDevice(old.deviceId)!,
            host: '127.0.0.1',
            port: onStranger.port,
            name: 'Peer',
          ),
          fails(SyncFailure.wrongHost),
        );
        expect(peer.pairedDevice(old.deviceId), isNotNull);
      },
    );
  });
}
