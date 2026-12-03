import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'people_test.dart' show device;
import 'shared_areas_test.dart' show exchange, ticking;

const _cheap = BackupKdf(memory: 64, iterations: 1);

Matcher _refused(BackupProblem problem) => throwsA(
  isA<BackupException>().having((e) => e.problem, 'problem', problem),
);

void main() {
  late DateTime Function() clock;
  late Store ann;
  late Store annDesk;
  late Store ben;
  late Directory dir;

  /// Ann with Backups set up and her desk one of her own Devices; Ben a
  /// Member of her Household, so each keeps the other's Profile and key.
  setUp(() async {
    clock = ticking();
    ann = device(clock, 'Ann')..renameOwnProfile('Ann');
    annDesk = device(clock, 'Ann at the desk');
    ben = device(clock, 'Ben')..renameOwnProfile('Ben');
    exchange(annDesk, ann);
    final area = ann.share(Places(ann).addArea('Household').id);
    exchange(ben, ann, inviting: Invite(area, role: AreaRole.member));
    exchange(annDesk, ann);
    await setUpBackups(ann, 'correct horse battery', kdf: _cheap);
    dir = Directory.systemTemp.createTempSync('legacy');
    for (final sub in ['ann', 'ben', 'out']) {
      Directory('${dir.path}/$sub').createSync();
    }
  });
  tearDown(() => dir.deleteSync(recursive: true));

  String path(String name) => '${dir.path}/$name';

  /// Ann writes a Backup and its Legacy copy; the Backup's path.
  Future<String> backUp(String name) async {
    final backup = path(name);
    await writeBackup(ann, backup);
    await makeLegacyCopy(ann, backup, path('ann'));
    return backup;
  }

  /// Ann's Device meets Ben's: the copy goes over, as the sync will hand
  /// it.
  HeldLegacy? meet() {
    final offer = legacyOfferFor(ann, ben.deviceId, path('ann'));
    if (offer == null) return null;
    final held = takeLegacyCopy(ben, offer.notice, offer.path, path('ben'));
    if (held != null) {
      legacyOfferSent(ann, ben.deviceId, offer.notice['hash'] as String);
    }
    return held;
  }

  Uint8List benSecret() => boxSecretOf(ben.signingKey.seed);

  test('a contact goes to one\'s own Devices and never to another '
      'person', () {
    final contact = ann.nameLegacyContact(ben.deviceId);
    expect(contact.device, ben.deviceId);
    expect(contact.profile, ben.ownProfile?.id);
    expect(ann.legacyContacts.map((c) => c.id), [contact.id]);
    // Naming the same Device again is the same contact.
    expect(ann.nameLegacyContact(ben.deviceId).key, contact.key);
    expect(ann.legacyCandidates, isEmpty);
    exchange(annDesk, ann);
    expect(annDesk.legacyContacts.single.sheetCode, contact.sheetCode);
    exchange(ben, ann);
    exchange(ann, ben);
    expect(
      ben.allEntries().where((e) => e.entity.startsWith(LegacyKeys.prefix)),
      isEmpty,
    );
  });

  test('a contact another person\'s Device wrote counts for nothing', () async {
    // As a modified app would: Ben names himself in Ann's log.
    const id = '${LegacyKeys.prefix}forged';
    final box = boxPublicOf(benSecret());
    final forged = [
      ben.append(id, LegacyKeys.device, ben.deviceId),
      ben.append(id, LegacyKeys.box, base64.encode(box)),
      ben.append(id, LegacyKeys.key, base64.encode(List.filled(32, 7))),
    ];
    ann.applyEntries(forged, verifiedDevice: ben.deviceId);
    expect(ann.allEntries().where((e) => e.entity == id), hasLength(3));
    expect(ann.legacyContacts, isEmpty);
    expect(ann.legacyContact(id), isNull);
    // So no copy is sealed for him.
    final backup = path('forged.$backupExtension');
    await writeBackup(ann, backup);
    expect(await makeLegacyCopy(ann, backup, path('ann')), isNull);
  });

  test('one\'s own Devices are never named', () {
    for (final device in [ann.deviceId, annDesk.deviceId, 'unknown']) {
      expect(() => ann.nameLegacyContact(device), throwsArgumentError);
      expect(ann.legacyBoxOf(device), isNull);
    }
    expect(ann.legacyCandidates, [ben.deviceId]);
    expect(ann.legacyContacts, isEmpty);
  });

  test('the contact\'s Device opens the newest Backup only with the '
      'Sheet', () async {
    final contact = ann.nameLegacyContact(ben.deviceId);
    final backup = await backUp('one.$backupExtension');
    final held = meet();
    expect(held?.owner, ann.ownProfile?.id);
    expect(heldLegacies(ben, path('ben')).map((h) => h.path), [held?.path]);
    // Handed once: the next meeting hands nothing.
    expect(meet(), isNull);

    final out = path('out/opened.$backupExtension');
    final opened = await openLegacy(ben, held!, contact.sheetCode, out);
    expect(File(out).readAsBytesSync(), File(backup).readAsBytesSync());
    final header = readBackupHeader(backup)!;
    expect(
      opened.contentKey,
      unseal(ann.backupKey!, header.sealedKey, aad: SealedAs.backupKey),
    );
    expect(opened.created, header.created);
  });

  test('the Sheet alone opens nothing', () async {
    final contact = ann.nameLegacyContact(ben.deviceId);
    await backUp('one.$backupExtension');
    final held = meet()!;
    final out = path('out/stolen.$backupExtension');
    // The paper and the file on any other Device: Ann's own, or a
    // stranger's.
    for (final seed in [
      ann.signingKey.seed,
      Uint8List(32)..fillRange(0, 32, 9),
    ]) {
      await expectLater(
        openLegacyCopy(held.path, contact.key, boxSecretOf(seed), out),
        _refused(BackupProblem.wrongSecret),
      );
      expect(File(out).existsSync(), isFalse);
    }
  });

  test('the Device alone opens nothing', () async {
    ann.nameLegacyContact(ben.deviceId);
    await backUp('one.$backupExtension');
    final held = meet()!;
    final out = path('out/guessed.$backupExtension');
    final wrong = encodeRecoveryCode(List.filled(32, 5));
    for (final code in [wrong, ann.recoveryCode!, 'not a sheet']) {
      await expectLater(
        openLegacy(ben, held, code, out),
        _refused(BackupProblem.wrongSecret),
      );
      expect(File(out).existsSync(), isFalse);
    }
  });

  test('a changed copy does not open', () async {
    final contact = ann.nameLegacyContact(ben.deviceId);
    await backUp('one.$backupExtension');
    final held = meet()!;
    final bytes = File(held.path).readAsBytesSync();
    final line = bytes.indexOf(0x0a);
    final out = path('out/changed.$backupExtension');
    // A byte of a chunk, a digit of the time in the header, and the last
    // chunk cut off.
    final chunk = Uint8List.fromList(bytes);
    chunk[line + 100] ^= 1;
    final header = Uint8List.fromList(bytes);
    final created =
        utf8.decode(bytes.sublist(0, line)).indexOf('"created":"2') + 11;
    header[created] = header[created] == 0x31 ? 0x32 : 0x31;
    final cut = Uint8List.sublistView(bytes, 0, bytes.length - 20);
    for (final changed in [chunk, header, cut]) {
      final at = path('ben/changed.$legacyExtension');
      File(at).writeAsBytesSync(changed);
      await expectLater(
        openLegacyCopy(at, contact.key, benSecret(), out),
        _refused(BackupProblem.damaged),
      );
      expect(File(out).existsSync(), isFalse);
    }
  });

  test('a removed contact\'s Sheet opens nothing newer', () async {
    final first = ann.nameLegacyContact(ben.deviceId);
    await backUp('one.$backupExtension');
    final oldCopy = meet()!;
    final kept = path('out/kept.$legacyExtension');
    File(oldCopy.path).copySync(kept);

    expect(ann.removeLegacyContact(first.id), isTrue);
    expect(ann.removeLegacyContact(first.id), isFalse);
    expect(ann.legacyContacts, isEmpty);
    expect(ann.legacyCopyStale, isTrue);
    // No one is left: the next Backup makes no copy, and the last goes.
    await backUp('two.$backupExtension');
    expect(ann.legacyCopy, isNull);
    expect(File(path('ann/$legacyCopyName')).existsSync(), isFalse);

    // Named again, on the same Device: a new key, a new Sheet.
    final second = ann.nameLegacyContact(ben.deviceId);
    expect(second.id, isNot(first.id));
    expect(second.key, isNot(first.key));
    await backUp('three.$backupExtension');
    final held = meet()!;
    expect(held.created.isAfter(oldCopy.created), isTrue);
    final out = path('out/opened.$backupExtension');
    await expectLater(
      openLegacy(ben, held, first.sheetCode, out),
      _refused(BackupProblem.wrongSecret),
    );
    await openLegacy(ben, held, second.sheetCode, out);
    // What the old Sheet opened before, it still opens: it was handed
    // over.
    final before = HeldLegacy(
      owner: oldCopy.owner,
      created: oldCopy.created,
      device: oldCopy.device,
      path: kept,
    );
    await openLegacy(
      ben,
      before,
      first.sheetCode,
      path('out/old.$backupExtension'),
    );
  });

  test('a removal deletes the copy on the contact\'s Device', () async {
    final contact = ann.nameLegacyContact(ben.deviceId);
    await backUp('one.$backupExtension');
    expect(meet(), isNotNull);
    expect(legacyRemovalFor(ann, ben.deviceId), isNull);
    ann.removeLegacyContact(contact.id);
    final notice = legacyRemovalFor(ann, ben.deviceId)!;
    // Meant for another Device, or changed, it deletes nothing.
    expect(
      takeLegacyRemoval(ben, {...notice, 'to': annDesk.deviceId}, path('ben')),
      isFalse,
    );
    expect(
      takeLegacyRemoval(ben, {
        ...notice,
        'at': '2030-01-01T00:00:00.000Z',
      }, path('ben')),
      isFalse,
    );
    expect(heldLegacies(ben, path('ben')), hasLength(1));

    expect(takeLegacyRemoval(ben, notice, path('ben')), isTrue);
    expect(heldLegacies(ben, path('ben')), isEmpty);
    legacyRemovalSent(ann, ben.deviceId);
    expect(legacyRemovalFor(ann, ben.deviceId), isNull);
    // Each Device notes only its own telling: the desk, which learnt of
    // the removal, tells Ben again when it meets him.
    exchange(annDesk, ann);
    expect(legacyRemovalFor(annDesk, ben.deviceId), isNotNull);
  });

  test('a removal told late deletes no copy made since', () async {
    // Ben's Device knows Ann's desk, which her Profile binds.
    ben.learnKeys([annDesk.ownKeyRecord]);
    expect(ben.legacyPersonOf(annDesk.deviceId), ann.ownProfile?.id);
    final first = ann.nameLegacyContact(ben.deviceId);
    await backUp('one.$backupExtension');
    expect(meet(), isNotNull);
    ann.removeLegacyContact(first.id);
    // The desk learns of the removal, not of the naming after it.
    exchange(annDesk, ann);
    final second = ann.nameLegacyContact(ben.deviceId);
    await backUp('two.$backupExtension');
    final held = meet()!;
    final stale = legacyRemovalFor(annDesk, ben.deviceId)!;
    expect(takeLegacyRemoval(ben, stale, path('ben')), isFalse);
    expect(heldLegacies(ben, path('ben')).map((h) => h.path), [held.path]);
    await openLegacy(
      ben,
      held,
      second.sheetCode,
      path('out/opened.$backupExtension'),
    );
    // Removed again, the desk's word for it is taken.
    ann.removeLegacyContact(second.id);
    exchange(annDesk, ann);
    final notice = legacyRemovalFor(annDesk, ben.deviceId)!;
    expect(takeLegacyRemoval(ben, notice, path('ben')), isTrue);
    expect(heldLegacies(ben, path('ben')), isEmpty);
  });

  test('a copy is taken only as its notice says', () async {
    ann.nameLegacyContact(ben.deviceId);
    await backUp('one.$backupExtension');
    final offer = legacyOfferFor(ann, ben.deviceId, path('ann'))!;
    final into = path('ben');
    // Another file under the notice.
    final other = path('out/other.$legacyExtension');
    File(other).writeAsStringSync('not the copy');
    expect(takeLegacyCopy(ben, offer.notice, other, into), isNull);
    // A notice changed, or for another Device.
    expect(
      takeLegacyCopy(
        ben,
        {...offer.notice, 'created': '2030-01-01T00:00:00.000Z'},
        offer.path,
        into,
      ),
      isNull,
    );
    expect(takeLegacyCopy(annDesk, offer.notice, offer.path, into), isNull);
    // Signed by a Device that is not Ann's: Ben's own Device to itself.
    expect(
      takeLegacyCopy(
        ben,
        {...offer.notice, 'device': ben.deviceId},
        offer.path,
        into,
      ),
      isNull,
    );
    expect(heldLegacies(ben, into), isEmpty);

    final held = takeLegacyCopy(ben, offer.notice, offer.path, into);
    expect(held, isNotNull);
    // The same again, or an older one, is not taken over it.
    expect(takeLegacyCopy(ben, offer.notice, offer.path, into), isNull);
    expect(heldLegacies(ben, into).map((h) => h.path), [held?.path]);
  });

  test('a copy of a later format needs an update', () {
    final at = path('out/later.$legacyExtension');
    File(at).writeAsStringSync(
      '{"chunk":65536,"format":2,"type":"oldbrainfix-legacy"}\n',
    );
    expect(() => readLegacyHeader(at), _refused(BackupProblem.needsUpdate));
    File(at).writeAsStringSync('{"type":"something else"}\n');
    expect(readLegacyHeader(at), isNull);
  });
}
