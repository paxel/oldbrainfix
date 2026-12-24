import 'dart:io';
import 'dart:typed_data';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'people_test.dart' show device;
import 'shared_areas_test.dart' show exchange, ticking, wire;

const _cheap = BackupKdf(memory: 64, iterations: 1);

DateTime _wall(DateTime utc) => utc;

Uint8List _bytes(int seed, [int length = 300]) =>
    Uint8List.fromList(List<int>.generate(length, (i) => (seed + i) % 251));

Matcher _refused(BackupProblem problem) => throwsA(
  isA<BackupException>().having((e) => e.problem, 'problem', problem),
);

const _password = 'Zebra-Kiwi-77';
const _code = 'otpauth://totp/Mail?secret=QUOKKA';

void main() {
  late DateTime Function() clock;
  late Store ann;
  late Store ben;
  late Directory dir;
  late String spaces;
  late LegacyContact contact;
  late String accounts;
  late String login;
  late String photo;

  /// The space stores a test opened, closed after it.
  final open = <Store>{};

  /// Ann with Backups set up, Ben a Member of her Household and her
  /// Legacy Contact; her Accounts, locked on her phone, hold a Login, a
  /// Note with a photo and a daily Routine.
  setUp(() async {
    clock = ticking();
    ann = device(clock, 'Ann')..renameOwnProfile('Ann');
    ben = device(clock, 'Ben')..renameOwnProfile('Ben');
    final area = ann.share(Places(ann).addArea('Household').id);
    exchange(ben, ann, inviting: Invite(area, role: AreaRole.member));
    await setUpBackups(ann, 'correct horse battery', kdf: _cheap);
    accounts = Places(ann).addArea('Accounts').id;
    final notes = Notes(ann);
    login = notes
        .capture(
          'Mail\nuser: emil\npass: $_password\nhttps://mail.example',
          place: accounts,
        )
        .id;
    Logins(ann)
      ..make(login)
      ..setOneTimeCode(login, _code);
    photo = notes.capture('Route', place: accounts, photos: [_bytes(1)]).id;
    Routines(ann).spawn(
      notes.capture('Pills', place: accounts).id,
      Schedule(
        start: Day(2026, 3, 1),
        times: [ClockTime(10, 0)],
        rule: Recurrence.parse('FREQ=DAILY'),
      ),
    );
    ann
      ..setPin('2468', iterations: 1)
      ..appLockOn = true
      ..setAreaLocked(accounts, true);
    contact = ann.nameLegacyContact(ben.deviceId);
    dir = Directory.systemTemp.createTempSync('legacy-space');
    for (final sub in ['ann', 'ben', 'app']) {
      Directory('${dir.path}/$sub').createSync();
    }
    spaces = legacySpacesIn('${dir.path}/app');
  });
  tearDown(() {
    for (final store in open) {
      store.close();
    }
    open.clear();
    dir.deleteSync(recursive: true);
  });

  Store openStore(LegacySpace space) {
    final store = openLegacySpaceStore(space, clock: clock);
    open.add(store);
    return store;
  }

  void close(Store store) {
    if (open.remove(store)) store.close();
  }

  /// Ann's Backup and its Legacy copy, handed to Ben's Device: the copy
  /// he holds.
  Future<HeldLegacy> handOver() async {
    final backup = '${dir.path}/ann/one.$backupExtension';
    await writeBackup(ann, backup);
    await makeLegacyCopy(ann, backup, '${dir.path}/ann');
    final offer = legacyOfferFor(ann, ben.deviceId, '${dir.path}/ann');
    if (offer == null) fail('no copy for Ben');
    final held = takeLegacyCopy(
      ben,
      offer.notice,
      offer.path,
      '${dir.path}/ben',
    );
    if (held == null) fail('Ben took no copy');
    return held;
  }

  /// The space of Ann's copy, opened with Ben's Sheet, and its store.
  Future<(LegacySpace, Store)> opened() async {
    final space = await openLegacySpace(
      ben,
      await handOver(),
      contact.sheetCode,
      spaces,
    );
    return (space, openStore(space));
  }

  test('the Sheet opens the copy into a space of its own, with every lock '
      'open and apart from one\'s own Areas', () async {
    final held = await handOver();
    final space = await openLegacySpace(ben, held, contact.sheetCode, spaces);
    final store = openStore(space);
    expect(space.owner, ann.ownProfile?.id);
    expect(space.name, 'Ann');
    expect(legacySpaces(ben, spaces).map((s) => s.id), [space.id]);
    expect(store.isLegacySpace, isTrue);
    expect(ben.isLegacySpace, isFalse);
    expect(ann.isLegacySpace, isFalse);

    // The owner's Profile and Areas, on a key of its own.
    expect(store.ownProfile?.id, ann.ownProfile?.id);
    expect(store.deviceId, isNot(anyOf(ann.deviceId, ben.deviceId)));
    expect(Places(store).areas().map((a) => a.name).toSet(), {
      'Household',
      'Accounts',
    });
    expect(Notes(store).byId(login)?.place, accounts);
    expect(Places(ben).areas().map((a) => a.name), isNot(contains('Accounts')));

    // Full rights, and none of the phone's locks, paired Devices or
    // backup key.
    expect(store.mayChange(login), isTrue);
    expect(store.hasPin, isFalse);
    expect(store.appLockOn, isFalse);
    expect(store.lockedAreas, isEmpty);
    expect(ann.pairedDevices(), isNotEmpty);
    expect(store.pairedDevices(), isEmpty);
    expect(store.backupsSetUp, isFalse);

    // Written in the space, it stays there, and the same copy opened
    // again is the same space.
    final kept = Notes(store).capture('Ring the bank', place: accounts).id;
    close(store);
    final again = await openLegacySpace(ben, held, contact.sheetCode, spaces);
    expect(again.id, space.id);
    expect(legacySpaces(ben, spaces), hasLength(1));
    final reopened = openStore(again);
    expect(Notes(reopened).byId(kept)?.text, 'Ring the bank');
    expect(Notes(ben).byId(kept), isNull);
  });

  test('a wrong Sheet opens nothing and leaves nothing behind', () async {
    final held = await handOver();
    await expectLater(
      openLegacySpace(
        ben,
        held,
        encodeRecoveryCode(List.filled(32, 7)),
        spaces,
      ),
      _refused(BackupProblem.wrongSecret),
    );
    await expectLater(
      openLegacySpace(ben, held, 'not a Sheet', spaces),
      _refused(BackupProblem.wrongSecret),
    );
    expect(Directory(spaces).listSync(), isEmpty);
    expect(legacySpaces(ben, spaces), isEmpty);
  });

  test('an Area taken over comes as a new Area of one\'s own, Logins and '
      'photos with it, Routines left behind', () async {
    final (_, store) = await opened();
    final before = Places(ben).areas().length;
    final added = takeOverArea(
      ben,
      store,
      accounts,
      wallClock: _wall,
      suffix: 'taken over',
      noArea: 'No Area',
    );
    final area = added.areas.single;
    expect(Places(ben).areas(), hasLength(before + 1));
    expect(Places(ben).areaById(area)?.name, 'Accounts');
    expect(added.notes, 3);
    final taken = {
      for (final n in Notes(ben).all())
        if (n.place == area) n.text: n.id,
    };
    expect(taken.keys, containsAll(['Route', 'Pills']));

    final logins = Logins(ben);
    final mail = [for (final id in taken.values) ?logins.byNote(id)];
    expect(mail.single.password, _password);
    expect(mail.single.oneTimeCode, _code);

    final route = Notes(ben).byId(taken['Route'] ?? '');
    final hash = route?.photos.single ?? '';
    expect(ben.blob('photo', hash), _bytesOf(ann, photo));

    // The owner's days do not ring on the contact's Device.
    expect(Routines(ben).all(), isEmpty);
    expect(Routines(store).all(), hasLength(1));
    // The space stays as it was.
    expect(Notes(store).byId(login)?.place, accounts);
    expect(
      () => takeOverArea(
        store,
        ben,
        accounts,
        wallClock: _wall,
        suffix: '',
        noArea: '',
      ),
      throwsArgumentError,
    );
  });

  test('an Account taken over from a space comes with the import columns '
      'its owner kept and its removed Transactions (obf-1391)', () async {
    final visa = Notes(ann).capture('Visa', place: accounts).id;
    final money = AccountNotes(ann)..make(visa, 'EUR');
    final gone = money.add(visa, date: Day(2026, 1, 3), amount: -100);
    money.trashTransaction(gone.id);
    final columns = ImportColumns.of(date: 'Buchungstag', amount: 'Betrag');
    AccountStatements(ann).setImportColumns(visa, columns);
    final (_, store) = await opened();
    // In the space the owner's columns are read as the own Devices' ones.
    expect(AccountStatements(store).importColumns(visa), columns);
    final added = takeOverArea(
      ben,
      store,
      accounts,
      wallClock: _wall,
      suffix: 'taken over',
      noArea: 'No Area',
    );
    final area = added.areas.single;
    final copy = [
      for (final n in Notes(ben).all())
        if (n.place == area && n.text == 'Visa') n.id,
    ].single;
    expect(columns, isNotNull);
    expect(AccountStatements(ben).importColumns(copy), columns);
    final taken = AccountNotes(ben);
    expect(taken.transactions(copy), isEmpty);
    expect([for (final t in taken.removedTransactions(copy)) t.amount], [-100]);
  });

  test('nothing of a space rings', () async {
    final (_, store) = await opened();
    // Ann's phone rings her Routine; the space holds it and rings none.
    expect(Alarms(ann).plan(_wall), isNotEmpty);
    expect(Routines(store).all(), hasLength(1));
    expect(Alarms(store).plan(_wall), isEmpty);
    expect(Alarms(store).headsUps(_wall), isEmpty);
    expect(Alarms(store).nudge(_wall), isNull);
    expect(Alarms(store).changesNudge(_wall), isNull);
  });

  test('a space syncs, pairs and sends with nobody', () async {
    final (_, store) = await opened();
    final failed = throwsA(
      isA<SyncException>().having(
        (e) => e.failure,
        'failure',
        SyncFailure.failed,
      ),
    );
    // Ben's own store asks and answers; the space does neither.
    expect(syncRequest(ben, const {}, name: 'Ben'), isNotEmpty);
    expect(() => syncRequest(store, const {}, name: 'Space'), failed);
    final asking = wire(
      syncRequest(
        ben,
        store.versionVector(),
        name: 'Ben',
        hostDevice: store.deviceId,
      ),
    );
    final answered = answerSync(ann, asking, name: 'Ann');
    if (answered == null) fail('Ann answers');
    expect(answerSync(store, asking, name: 'Space'), isNull);
    final answer = wire(answered.answer);
    expect(() => applyAnswer(store, answer), failed);
    await expectLater(folderSync(store, MemorySyncFolder()), failed);
    expect(
      () => store.rememberDevice(
        PairedDevice(
          id: ben.deviceId,
          name: 'Ben',
          fingerprint: '',
          host: null,
          port: null,
          lastSync: clock(),
        ),
      ),
      throwsStateError,
    );

    // Nothing goes out in the owner's name.
    expect(ann.profileCard(), isNotNull);
    expect(store.profileCard(), isNull);
    expect(store.profileCardText(), isNull);
    expect(sendNote(ann, login), isNotEmpty);
    expect(() => sendNote(store, login), throwsStateError);
    final bundle = '${dir.path}/space.$bundleExtension';
    await expectLater(writeBundle(store, bundle), throwsStateError);
    expect(File(bundle).existsSync(), isFalse);
    await expectLater(
      setUpBackups(store, 'correct horse battery', kdf: _cheap),
      throwsStateError,
    );
  });

  test('closing a space deletes it; the copy stays and opens again', () async {
    final (space, store) = await opened();
    close(store);
    closeLegacySpace(ben, space);
    expect(Directory('$spaces/${space.id}').existsSync(), isFalse);
    expect(legacySpaces(ben, spaces), isEmpty);
    final held = heldLegacies(ben, '${dir.path}/ben').single;
    final again = await openLegacySpace(ben, held, contact.sheetCode, spaces);
    expect(legacySpaces(ben, spaces).map((s) => s.id), [again.id]);
  });
}

/// The bytes of the photo of [store]'s Note [noteId].
Uint8List? _bytesOf(Store store, String noteId) {
  final hash = Notes(store).byId(noteId)?.photos.single;
  return hash == null ? null : store.blob('photo', hash);
}
