import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'people_test.dart' show device;
import 'shared_areas_test.dart' show exchange;

const _cheap = BackupKdf(memory: 64, iterations: 1);

void main() {
  var now = DateTime.utc(2026, 3, 1, 9);
  // One clock for both Devices, a millisecond further at each reading:
  // the hosts' nonces hold for the whole of a test.
  DateTime clock() => now = now.add(const Duration(milliseconds: 1));

  late Store ann;
  late Store ben;
  late Directory dir;
  late LegacyDirs annDirs;
  late LegacyDirs benDirs;

  /// Ann with Backups set up and Ben a Member of her Household, so each
  /// keeps the other's Profile and key, paired by that invite; Ben is
  /// Ann's Legacy Contact.
  setUp(() async {
    now = DateTime.utc(2026, 3, 1, 9);
    ann = device(clock, 'Ann')..renameOwnProfile('Ann');
    ben = device(clock, 'Ben')..renameOwnProfile('Ben');
    final area = ann.share(Places(ann).addArea('Household').id);
    exchange(ben, ann, inviting: Invite(area, role: AreaRole.member));
    await setUpBackups(ann, 'correct horse battery', kdf: _cheap);
    dir = Directory.systemTemp.createTempSync('legacy_transfer');
    annDirs = legacyDirsIn('${dir.path}/ann');
    benDirs = legacyDirsIn('${dir.path}/ben');
    ann.nameLegacyContact(ben.deviceId);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  /// Ann writes a Backup and its Legacy copy.
  Future<LegacyCopy> backUp() async {
    final backup = '${dir.path}/backup.$backupExtension';
    await writeBackup(ann, backup);
    return await makeLegacyCopy(ann, backup, annDirs.own) ??
        fail('no Legacy copy');
  }

  /// [store]'s paired Device [peer], as automatic sync finds it: by the
  /// certificate [peer] hosts with.
  PairedDevice pairedOn(Store store, Store peer) {
    store.rememberDevice(
      PairedDevice(
        id: peer.deviceId,
        name: 'Phone',
        fingerprint: hex(peer.hostIdentity().fingerprint),
        host: '127.0.0.1',
        port: null,
        lastSync: clock(),
        shared: true,
      ),
    );
    return store.pairedDevice(peer.deviceId) ?? fail('not paired');
  }

  Future<PairedHost> hostOn(Store store, LegacyDirs? legacy) async {
    final host = await PairedHost.start(
      store,
      name: 'Host',
      bind: InternetAddress.loopbackIPv4,
      legacy: legacy,
    );
    addTearDown(host.stop);
    return host;
  }

  /// [joiner] syncs with [host] hosting on [port].
  Future<SyncResult> join(
    Store joiner,
    Store host,
    int port,
    LegacyDirs legacy,
  ) => pairedSync(
    joiner,
    pairedOn(joiner, host),
    host: '127.0.0.1',
    port: port,
    name: 'Joiner',
    legacy: legacy,
  );

  String hashOf(String path) =>
      sha256.convert(File(path).readAsBytesSync()).toString();

  /// The files waiting in [held] before they are taken.
  List<FileSystemEntity> parts(String held) => [
    for (final f in Directory(held).listSync())
      if (f.path.endsWith('.part')) f,
  ];

  test('a joining owner hands its copy to the contact\'s host, '
      'once', () async {
    final copy = await backUp();
    final host = await hostOn(ben, benDirs);
    await join(ann, ben, host.port, annDirs);
    final held = heldLegacies(ben, benDirs.held);
    expect(held.map((h) => h.owner), [ann.ownProfile?.id]);
    expect(hashOf(held.single.path), copy.hash);
    expect(parts(benDirs.held), isEmpty);
    // Noted as sent: the next meeting hands nothing.
    expect(legacyOfferFor(ann, ben.deviceId, annDirs.own), isNull);
    await join(ann, ben, host.port, annDirs);
    expect(heldLegacies(ben, benDirs.held), hasLength(1));
  });

  test('a contact joining the owner\'s host fetches the copy its answer '
      'names, and not again once held', () async {
    final copy = await backUp();
    final host = await hostOn(ann, annDirs);
    await join(ben, ann, host.port, benDirs);
    final held = heldLegacies(ben, benDirs.held);
    expect(held.map((h) => h.owner), [ann.ownProfile?.id]);
    expect(hashOf(held.single.path), copy.hash);
    expect(parts(benDirs.held), isEmpty);
    final tries = 'legacy:tries:fetch:${ann.deviceId}';
    expect(ben.localSetting(tries), '${copy.hash} 1');
    // Still named, the copy held is not fetched again.
    await join(ben, ann, host.port, benDirs);
    expect(ben.localSetting(tries), '${copy.hash} 1');
  });

  test('a removal deletes the copy, whichever Device hosts', () async {
    await backUp();
    final onBen = await hostOn(ben, benDirs);
    await join(ann, ben, onBen.port, annDirs);
    expect(heldLegacies(ben, benDirs.held), hasLength(1));
    ann.removeLegacyContact(ann.legacyContacts.single.id);

    // Ben joins Ann's host: its answer names the removal.
    final onAnn = await hostOn(ann, annDirs);
    await join(ben, ann, onAnn.port, benDirs);
    expect(heldLegacies(ben, benDirs.held), isEmpty);
    expect(Directory(benDirs.held).listSync(), isEmpty);

    // Ann joins Ben's host: it is told once, and noted as told.
    expect(legacyRemovalFor(ann, ben.deviceId), isNotNull);
    await join(ann, ben, onBen.port, annDirs);
    expect(legacyRemovalFor(ann, ben.deviceId), isNull);
  });

  test('a joining owner\'s removal deletes the copy', () async {
    await backUp();
    final host = await hostOn(ben, benDirs);
    await join(ann, ben, host.port, annDirs);
    ann.removeLegacyContact(ann.legacyContacts.single.id);
    await join(ann, ben, host.port, annDirs);
    expect(heldLegacies(ben, benDirs.held), isEmpty);
    expect(legacyRemovalFor(ann, ben.deviceId), isNull);
  });

  test('the sync stands when the copy finds no way', () async {
    await backUp();
    // A host that keeps no Legacy copies answers 404.
    final host = await hostOn(ben, null);
    final result = await join(ann, ben, host.port, annDirs);
    expect(result.session.peer, ben.deviceId);
    expect(heldLegacies(ben, benDirs.held), isEmpty);
    // Not noted as sent: offered again, as long as tries are left.
    expect(legacyOfferFor(ann, ben.deviceId, annDirs.own), isNotNull);
    expect(
      ann.localSetting('legacy:tries:push:${ben.deviceId}'),
      endsWith(' 1'),
    );
  });

  group('the contact\'s host', () {
    /// The head of Ann's `POST /legacy` to Ben's host with [notice],
    /// proven by her key, as the paired host hands it over.
    HostRequest head(Map<String, Object?> notice) => HostRequest(
      method: 'POST',
      path: legacyPath,
      headers: {
        deviceHeader: ann.deviceId,
        nonceHeader: 'n0nce',
        proofHeader: ann.signingKey.sign(
          pairedProofBytes(ben.deviceId, 'n0nce'),
        ),
        legacyHeader: encodeLegacyNotice(notice),
      },
      body: Uint8List(0),
      challenged: true,
      awaitsBody: true,
    );

    int status(HostRequest request) =>
        ben.servePaired(request, name: 'Ben', legacy: benDirs).$1.status;

    late Map<String, Object?> notice;

    setUp(() async {
      await backUp();
      notice =
          legacyOfferFor(ann, ben.deviceId, annDirs.own)?.notice ??
          fail('no offer');
    });

    test('takes the body of a copy signed for it', () {
      final answer = ben
          .servePaired(head(notice), name: 'Ben', legacy: benDirs)
          .$1;
      expect(answer.status, HostResponse.goOnStatus);
      expect(answer.file, startsWith('${benDirs.held}/pushed-'));
    });

    test('refuses a copy whose notice was changed, before its body', () {
      expect(status(head({...notice, 'hash': '0' * 64})), 409);
      expect(status(head({...notice, 'to': ann.deviceId})), 409);
    });

    test('refuses a copy from a person it blocked (ADR 0021)', () {
      ben.blockPerson(
        ann.ownProfile?.id ?? fail('no Profile'),
        leaveAreas: true,
      );
      expect(status(head(notice)), 409);
    });

    test('refuses a joiner without its proof', () {
      final request = head(notice);
      final unproven = HostRequest(
        method: request.method,
        path: request.path,
        headers: {...request.headers, proofHeader: 'forged'},
        body: request.body,
        challenged: true,
        awaitsBody: true,
      );
      expect(status(unproven), 403);
    });

    test('keeps nothing of a body it refused', () async {
      final host = await hostOn(ben, benDirs);
      final client = HttpClient()..badCertificateCallback = (_, _, _) => true;
      addTearDown(() => client.close(force: true));
      final base = Uri(scheme: 'https', host: '127.0.0.1', port: host.port);
      final challenge = await client.getUrl(base.replace(path: '/challenge'));
      final json = jsonDecode(await utf8.decodeStream(await challenge.close()));
      final nonce = json is Map ? json['nonce'] : null;
      if (nonce is! String) fail('no nonce');
      final req = await client.postUrl(base.replace(path: legacyPath));
      final forged = {...notice, 'hash': '0' * 64};
      for (final MapEntry(:key, :value) in {
        deviceHeader: ann.deviceId,
        nonceHeader: nonce,
        proofHeader: ann.signingKey.sign(pairedProofBytes(ben.deviceId, nonce)),
        legacyHeader: encodeLegacyNotice(forged),
      }.entries) {
        req.headers.set(key, value);
      }
      final body = File('${annDirs.own}/$legacyCopyName').readAsBytesSync();
      req
        ..contentLength = body.length
        ..add(body);
      final res = await req.close();
      await res.drain<void>();
      expect(res.statusCode, 409);
      expect(Directory(benDirs.held).listSync(), isEmpty);
      expect(heldLegacies(ben, benDirs.held), isEmpty);
    });
  });
}
