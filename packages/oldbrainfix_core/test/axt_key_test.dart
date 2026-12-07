import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'shared_areas_test.dart' show exchange, ticking;

DateTime _utc(DateTime utc) => utc;

const _cheap = BackupKdf(memory: 64, iterations: 1);

const _passphrase = 'correct horse battery';

void main() {
  late DateTime Function() clock;

  setUp(() => clock = ticking());

  /// A Device with its own Profile, named by the user when [named].
  Store own(String device, {String? named}) {
    final store = Store.inMemory(clock: clock)
      ..applyProfileDefaults(name: device);
    if (named != null) store.renameOwnProfile(named);
    addTearDown(store.close);
    return store;
  }

  Future<AxtFile> read(Store reader, Uint8List bytes) =>
      AxtFiles(reader).read(bytes, wallClock: _utc);

  Map<String, Object?> keyOf(int from, String profile) => {
    'key': base64.encode(List.generate(32, (i) => (from + i) & 0xff)),
    'profile': profile,
  };

  group('the AXT key', () {
    test('is made for the own Profile the first time a file is written, '
        'and signs every file of this Device', () async {
      final ann = own('Ann');
      final ben = own('Ben');
      expect(ann.axtKey, isNull);
      expect(ann.axtKeyToSend, isNull);
      final note = Notes(ann).capture('Milk').id;
      final first = await read(ben, await AxtFiles(ann).write([note]));
      final held = {
        'key': base64.encode(ann.axtKey!),
        'profile': ann.ownProfile!.id,
      };
      expect(
        ann.localSetting(AxtKey.setting),
        '{"key":"${held['key']}","profile":"${held['profile']}"}',
      );
      expect(ann.axtKeyToSend, held);
      expect(first.sender, hex(ann.axtPublicKey!));
      expect(first.sender, isNot(hex(ann.signingKey.publicKey)));
      final second = await read(ben, await AxtFiles(ann).write([note]));
      expect(second.sender, first.sender);
      expect(first.fromOwnDevice, isFalse);
      expect(
        (await read(ann, await AxtFiles(ann).write([note]))).fromOwnDevice,
        isTrue,
      );
    });

    test('without an own Profile a file is signed with the Device key, as '
        'before, and such a file stays the user\'s own', () async {
      final store = Store.inMemory(clock: clock);
      addTearDown(store.close);
      final note = Notes(store).capture('Milk').id;
      final before = await AxtFiles(store).write([note]);
      expect(store.localSetting(AxtKey.setting), isNull);
      store.applyProfileDefaults(name: 'Ann');
      final after = await AxtFiles(store).write([note]);
      final old = await read(store, before);
      final current = await read(store, after);
      expect(old.sender, hex(store.signingKey.publicKey));
      expect(current.sender, hex(store.axtPublicKey!));
      expect(old.fromOwnDevice, isTrue);
      expect(current.fromOwnDevice, isTrue);
    });

    test('is taken only for the own Profile, only whole and only when its '
        'base64 sorts after the one held', () {
      final store = own('Ada');
      final id = store.ownProfile!.id;
      expect(store.takeAxtKey(null), isFalse);
      expect(store.takeAxtKey('key'), isFalse);
      expect(store.takeAxtKey(keyOf(50, 'another')), isFalse);
      expect(store.takeAxtKey({'key': 'no base64!', 'profile': id}), isFalse);
      expect(store.takeAxtKey({'key': 'AQID', 'profile': id}), isFalse);
      expect(store.takeAxtKey({'key': 5, 'profile': id}), isFalse);
      expect(store.takeAxtKey({'profile': id}), isFalse);
      expect(store.axtKey, isNull);
      // None held: taken.
      expect(store.takeAxtKey(keyOf(50, id)), isTrue);
      expect(store.axtKeyToSend, keyOf(50, id));
      // The same, or one that sorts before it: kept as it is.
      expect(store.takeAxtKey(keyOf(50, id)), isFalse);
      expect(store.takeAxtKey(keyOf(10, id)), isFalse);
      expect(store.axtKeyToSend, keyOf(50, id));
      // One that sorts after it: taken.
      expect(store.takeAxtKey(keyOf(80, id)), isTrue);
      expect(store.axtKeyToSend, keyOf(80, id));
      // One held for a Profile given up counts for nothing.
      store.setLocalSetting(AxtKey.setting, jsonEncode(keyOf(90, 'gone')));
      expect(store.axtKey, isNull);
      expect(store.axtKeyToSend, isNull);
      expect(store.takeAxtKey(keyOf(10, id)), isTrue);
      expect(store.axtKeyToSend, keyOf(10, id));
    });

    test('two Devices of one Profile write files of one sender, each its '
        "own to the other", () async {
      final desk = own('Desk', named: 'Ada');
      final phone = own('Pixel');
      final ben = own('Ben');
      // The phone wrote a file before, with a key of the Profile it gives
      // up when it takes the desk's over.
      await AxtFiles(phone).write([Notes(phone).capture('Eggs').id]);
      final given = phone.axtKey;
      final fromDesk = await AxtFiles(desk)
          .write([Notes(desk).capture('Milk').id]);
      final session = exchange(phone, desk);
      expect(phone.ownProfile?.id, desk.ownProfile?.id);
      expect(session.answer['axtKey'], desk.axtKeyToSend);
      expect(phone.axtKey, desk.axtKey);
      expect(phone.axtKey, isNot(given));
      final fromPhone = await AxtFiles(phone)
          .write([Notes(phone).capture('Bread').id]);
      final [a, b] = [
        for (final bytes in [fromDesk, fromPhone]) await read(ben, bytes),
      ];
      expect(a.sender, b.sender);
      expect((await read(desk, fromPhone)).fromOwnDevice, isTrue);
      expect((await read(phone, fromDesk)).fromOwnDevice, isTrue);
      expect(a.fromOwnDevice, isFalse);
    });

    test('two Devices that made one apart end with the same', () async {
      final desk = own('Desk', named: 'Ada');
      final phone = own('Pixel');
      exchange(phone, desk);
      await AxtFiles(desk).write([Notes(desk).capture('Milk').id]);
      await AxtFiles(phone).write([Notes(phone).capture('Eggs').id]);
      final larger = [
        desk.axtKeyToSend!['key']! as String,
        phone.axtKeyToSend!['key']! as String,
      ]..sort();
      exchange(phone, desk);
      exchange(phone, desk);
      expect(base64.encode(desk.axtKey!), larger.last);
      expect(base64.encode(phone.axtKey!), larger.last);
    });

    test("another person's Device neither gets nor gives it", () async {
      final ann = own('Ann');
      final ben = own('Ben');
      await AxtFiles(ann).write([Notes(ann).capture('Milk').id]);
      await AxtFiles(ben).write([Notes(ben).capture('Eggs').id]);
      final annKey = ann.axtKeyToSend;
      final benKey = ben.axtKeyToSend;
      final area = ann.share(Places(ann).addArea('Household').id);
      final invited = exchange(
        ben,
        ann,
        inviting: Invite(area, role: AreaRole.member),
      );
      final later = exchange(ben, ann);
      for (final e in [invited, later]) {
        expect(e.request.containsKey('axtKey'), isFalse);
        expect(e.answer.containsKey('axtKey'), isFalse);
      }
      expect(ann.axtKeyToSend, annKey);
      expect(ben.axtKeyToSend, benKey);
    });
  });

  group('a Backup', () {
    late Directory dir;

    setUp(() => dir = Directory.systemTemp.createTempSync('axt_key'));
    tearDown(() => dir.deleteSync(recursive: true));

    Store fresh(String name) {
      final home = Directory('${dir.path}/$name')..createSync();
      final store = Store.open('${home.path}/new.db', clock: ticking());
      addTearDown(store.close);
      return store;
    }

    test('carries it beside the own Profile: a restored Device takes it, a '
        'Legacy space never', () async {
      final ada = own('Desk', named: 'Ada');
      await AxtFiles(ada).write([Notes(ada).capture('Milk').id]);
      await setUpBackups(ada, _passphrase, kdf: _cheap);
      final path = '${dir.path}/ada.$backupExtension';
      await writeBackup(ada, path);
      final restored = fresh('restored');
      await restoreBackup(restored, path, ada.backupKey!);
      expect(restored.ownProfile?.id, ada.ownProfile?.id);
      expect(restored.axtKeyToSend, ada.axtKeyToSend);
      final header = readBackupHeader(path)!;
      final contentKey = unseal(
        ada.backupKey!,
        header.sealedKey,
        aad: SealedAs.backupKey,
      )!;
      final legacy = fresh('legacy');
      await restoreBackupContent(legacy, path, contentKey);
      expect(legacy.ownProfile?.id, ada.ownProfile?.id);
      expect(legacy.localSetting(AxtKey.setting), isNull);
      legacy.setLocalSetting(Store.legacySpaceKey, 'ada');
      expect(legacy.makeAxtKey(), isNull);
      expect(legacy.localSetting(AxtKey.setting), isNull);
    });
  });

  group("the library's state", () {
    test('keeps the versions a Device gives a record rising when its clock '
        'is set back', () async {
      var now = DateTime.utc(2026, 11, 20, 10);
      final ann = Store.inMemory(clock: () => now)
        ..applyProfileDefaults(name: 'Ann');
      addTearDown(ann.close);
      final ben = own('Ben');
      final note = Notes(ann).capture('Milk').id;
      final first = await read(ben, await AxtFiles(ann).write([note]));
      // Changed a minute later, then the clock goes back a day.
      now = DateTime.utc(2026, 11, 20, 10, 1);
      Notes(ann).edit(note, 'Milk and eggs');
      now = DateTime.utc(2026, 11, 19, 10);
      final second = await read(ben, await AxtFiles(ann).write([note]));
      expect(
        second.records.single.version,
        greaterThan(first.records.single.version),
      );
      // The same record again keeps its version.
      final third = await read(ben, await AxtFiles(ann).write([note]));
      expect(third.records.single.version, second.records.single.version);
    });

    test('lies in the table beside the log, and reading a file keeps '
        'nothing there', () async {
      final ann = own('Ann');
      final ben = own('Ben');
      int rows(Store store) =>
          store.database
                  .select('SELECT count(*) AS n FROM axt_state')
                  .single['n']
              as int;
      final bytes = await AxtFiles(ann).write([Notes(ann).capture('Milk').id]);
      expect(rows(ann), greaterThan(0));
      await read(ben, bytes);
      expect(rows(ben), 0);
    });
  });
}
