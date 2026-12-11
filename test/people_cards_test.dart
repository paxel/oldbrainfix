import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix/src/announcements.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/contacts_platform.dart';
import 'package:oldbrainfix/src/file_platform.dart';
import 'package:oldbrainfix/src/import_run.dart';
import 'package:oldbrainfix/src/people_cards.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_alarms.dart';
import 'fake_files.dart';
import 'fake_import.dart';
import 'open_settings.dart';

/// The phone's contacts as the test sets them (obf-1242).
class FakeContacts implements ContactsPlatform {
  final Map<String, ({String name, String vcard})> held;
  bool allowed = true;
  final written = <PersonCard>[];

  FakeContacts(this.held);

  @override
  bool get available => true;

  @override
  Future<bool> allowRead() async => allowed;

  @override
  Future<List<PhoneContact>> list() async => [
    for (final MapEntry(key: id, value: c) in held.entries)
      PhoneContact(id, c.name),
  ];

  @override
  Future<String> read(List<String> ids) async =>
      [for (final id in ids) ?held[id]?.vcard].join();

  @override
  Future<bool> allowWrite() async => allowed;

  @override
  Future<int> write(List<PersonCard> cards) async {
    written.addAll(cards);
    return cards.length;
  }
}

/// A job runner whose every job fails, as a store that cannot be
/// written would.
class _FailingRunner implements JobRunner {
  @override
  Future<T> run<T>(
    Store store,
    LongWork<T> work,
    JobProgress progress,
    JobStop stop,
  ) async => throw const FileSystemException('full');
}

const _anna =
    'BEGIN:VCARD\r\nVERSION:2.1\r\nN:Schmidt;Anna;;;\r\nFN:Anna Schmidt\r\n'
    'TEL;CELL:0171 5550123\r\nBDAY:1980-05-03\r\nEND:VCARD\r\n';
const _ben = 'BEGIN:VCARD\r\nVERSION:2.1\r\nFN:Ben\r\nEND:VCARD\r\n';

void main() {
  late Store store;
  late Announcements announcements;
  late Directory dir;
  late FakeFiles files;

  setUp(() {
    store = Store.inMemory()
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    announcements = Announcements();
    dir = Directory.systemTemp.createTempSync('vcards_');
    files = FakeFiles(dir);
  });
  tearDown(() {
    announcements.dispose();
    dir.deleteSync(recursive: true);
    store.close();
  });

  Future<void> start(
    WidgetTester tester, {
    ContactsPlatform? contacts,
    JobRunner? jobs,
  }) async {
    await tester.pumpWidget(
      OldBrainFixApp(
        store: store,
        alarms: FakeAlarms(),
        folders: FakeImportFolders(),
        files: files,
        announcements: announcements,
        contacts: contacts ?? const NoContacts(),
        jobRunner: jobs,
      ),
    );
    await tester.pumpAndSettle();
    await openImports(tester);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  List<String> personNames() => [
    for (final id in PersonCards(store).persons())
      NoteKinds.name(Notes(store).byId(id)!.text),
  ];

  testWidgets('a vCard file picked becomes Persons in the Area People', (
    tester,
  ) async {
    files.nextPicked = [
      (
        name: 'contacts.vcf',
        bytes: Uint8List.fromList(utf8.encode('$_anna$_ben')),
        type: 'text/x-vcard',
      ),
    ];
    await start(tester);
    expect(find.byKey(const ValueKey('importContacts')), findsNothing);
    await tap(tester, find.byKey(const ValueKey('importVcards')));
    expect(announcements.visible, 'Import finished.');
    expect(personNames(), ['Anna Schmidt', 'Ben']);
    final anna = PersonCards(store).persons().first;
    expect(PersonNotes(store).birthdayRoutines(anna), hasLength(1));
    expect(dir.listSync(), isEmpty, reason: 'the copy is deleted');
  });

  testWidgets('a failed writing of the Persons says so', (tester) async {
    files.nextPicked = [
      (
        name: 'contacts.vcf',
        bytes: Uint8List.fromList(utf8.encode(_anna)),
        type: 'text/x-vcard',
      ),
    ];
    await start(tester, jobs: _FailingRunner());
    await tap(tester, find.byKey(const ValueKey('importVcards')));
    expect(announcements.visible, 'The Persons could not all be made.');
    expect(personNames(), isEmpty);
  });

  testWidgets('Import contacts makes Persons of those picked alone', (
    tester,
  ) async {
    final contacts = FakeContacts({
      'a': (name: 'Anna Schmidt', vcard: _anna),
      'b': (name: 'Ben', vcard: _ben),
    });
    await start(tester, contacts: contacts);
    await tap(tester, find.byKey(const ValueKey('importContacts')));
    expect(find.text('Anna Schmidt'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('contact-b')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('contacts-import')));
    await tester.pumpAndSettle();
    expect(announcements.visible, 'Import finished.');
    expect(personNames(), ['Ben']);
  });

  testWidgets('a second tap on Import contacts starts no second Import', (
    tester,
  ) async {
    // obf-1268: one import of 60 contacts made 180 Persons.
    final contacts = FakeContacts({'a': (name: 'Anna Schmidt', vcard: _anna)});
    await start(tester, contacts: contacts);
    final row = find.byKey(const ValueKey('importContacts'));
    await tester.scrollUntilVisible(
      row,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.tap(row, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byType(ContactsPickScreen), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('contacts-all')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('contacts-import')));
    await tester.pumpAndSettle();
    expect(personNames(), ['Anna Schmidt']);
  });

  testWidgets('a file holding a contact three times makes one Person', (
    tester,
  ) async {
    files.nextPicked = [
      (
        name: 'contacts.vcf',
        bytes: Uint8List.fromList(utf8.encode('$_anna$_anna$_anna')),
        type: 'text/x-vcard',
      ),
    ];
    await start(tester);
    await tap(tester, find.byKey(const ValueKey('importVcards')));
    expect(announcements.visible, 'Import finished.');
    expect(personNames(), ['Anna Schmidt']);
  });

  testWidgets('Import contacts not allowed says so and makes nothing', (
    tester,
  ) async {
    final contacts = FakeContacts({'a': (name: 'Anna', vcard: _anna)})
      ..allowed = false;
    await start(tester, contacts: contacts);
    await tap(tester, find.byKey(const ValueKey('importContacts')));
    expect(announcements.visible, 'The contacts could not be read.');
    expect(personNames(), isEmpty);
  });

  testWidgets('Write all to phone adds every Person as a new contact', (
    tester,
  ) async {
    PersonCards(store).add(VCards.read('$_anna$_ben').cards, 'People');
    final contacts = FakeContacts({});
    await start(tester, contacts: contacts);
    await tap(tester, find.byKey(const ValueKey('writeAllToPhone')));
    expect(announcements.visible, "Written to the phone's contacts.");
    expect([for (final c in contacts.written) c.name], ['Anna Schmidt', 'Ben']);
  });

  test("a Person's labels go to Android's contact types", () {
    final map = androidContact(
      const PersonCard(
        name: 'Anna',
        phones: [
          PersonPhone(label: 'mobile', number: '1'),
          PersonPhone(label: 'Work fax', number: '2'),
          PersonPhone(label: 'Handy', number: '3'),
          PersonPhone(number: '4'),
        ],
        birthday: Birthday(month: 5, day: 3),
      ),
    );
    expect(map['birthday'], '--05-03');
    expect(map['phones'], [
      {'number': '1', 'type': 2, 'label': null},
      {'number': '2', 'type': 4, 'label': null},
      {'number': '3', 'type': 0, 'label': 'Handy'},
      {'number': '4', 'type': 7, 'label': null},
    ]);
  });

  test('a vCard is known by its type or its ending', () {
    expect(
      isVcardFile(const DeviceFile(path: 'x', name: 'x', type: 'text/x-vcard')),
      isTrue,
    );
    expect(isVcardFile(const DeviceFile(path: 'x', name: 'Anna.VCF')), isTrue);
    expect(isVcardFile(const DeviceFile(path: 'x', name: 'a.txt')), isFalse);
  });
}
