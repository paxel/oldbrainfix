import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix/l10n/app_localizations_en.dart';
import 'package:oldbrainfix/src/announcements.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/contacts_platform.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix/src/persons_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_alarms.dart';
import 'fake_files.dart';
import 'fake_import.dart';
import 'people_cards_test.dart' show FakeContacts;

/// The People page (obf-1280): reached from the Dashboard, its search for
/// Persons only with ✕ and All, its actions, and the Persons as compact
/// cards that select as a Note list's do.
void main() {
  final en = AppLocalizationsEn();
  late Store store;
  late Announcements announcements;
  late Directory dir;
  late FakeFiles files;

  setUp(() {
    store = Store.inMemory()
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    announcements = Announcements();
    dir = Directory.systemTemp.createTempSync('people_');
    files = FakeFiles(dir);
  });
  tearDown(() {
    announcements.dispose();
    dir.deleteSync(recursive: true);
    store.close();
  });

  Future<void> start(WidgetTester tester, {ContactsPlatform? contacts}) async {
    await tester.pumpWidget(
      OldBrainFixApp(
        store: store,
        alarms: FakeAlarms(),
        folders: FakeImportFolders(),
        files: files,
        announcements: announcements,
        contacts: contacts ?? const NoContacts(),
        startOnDashboard: true,
      ),
    );
    await tester.pumpAndSettle();
    final people = find.byKey(const ValueKey('dashboard-people'));
    await tester.ensureVisible(people);
    await tester.pumpAndSettle();
    await tester.tap(people);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// A Person named [name] in [place].
  String person(String name, {String? place}) =>
      PersonNotes(store).add(name, place: place);

  Finder card(String text) => find.descendant(
    of: find.byType(PersonsScreen),
    // Not the search field's text.
    matching: find.byWidgetPredicate(
      (widget) => widget is Text && (widget.data ?? '').contains(text),
    ),
  );

  testWidgets('the Dashboard opens it, listing every Person by name and '
      'nothing else', (tester) async {
    final places = Places(store);
    final work = places.addArea('Work');
    person('Zoe');
    person('Anna', place: work.id);
    Notes(store).capture('Anna is no Person');
    await start(tester);
    expect(find.byType(PersonsScreen), findsOneWidget);
    expect(find.text(en.dashboardPeople), findsWidgets);
    expect(card('Zoe'), findsOneWidget);
    expect(card('Anna'), findsOneWidget);
    expect(card('Anna is no Person'), findsNothing);
    final anna = tester.getTopLeft(card('Anna')).dy;
    final zoe = tester.getTopLeft(card('Zoe')).dy;
    expect(anna, lessThan(zoe));
  });

  testWidgets('its search finds Persons only, ✕ and All list them all '
      'again', (tester) async {
    person('Anna');
    person('Ben');
    Notes(store).capture('Ben bought milk');
    await start(tester);
    final field = find.descendant(
      of: find.byKey(const ValueKey('people-search')),
      matching: find.byType(TextField),
    );
    await tester.enterText(field, 'Ben');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(card('Ben'), findsOneWidget);
    expect(card('Anna'), findsNothing);
    expect(card('milk'), findsNothing);

    await tap(tester, find.byTooltip(en.clearSearch));
    expect(card('Anna'), findsOneWidget);

    await tester.enterText(field, 'Nobody');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(find.text(en.peopleNothingFound), findsOneWidget);
    await tap(tester, find.byKey(const ValueKey('people-all')));
    expect(card('Anna'), findsOneWidget);
    expect(card('Ben'), findsOneWidget);
  });

  testWidgets("a closed locked Area's Persons stay out", (tester) async {
    final places = Places(store);
    final secret = places.addArea('Secret');
    store.setPin('1234', iterations: 10);
    store.setAreaLocked(secret.id, true);
    person('Anna');
    person('Hidden', place: secret.id);
    await start(tester);
    expect(card('Anna'), findsOneWidget);
    expect(card('Hidden'), findsNothing);
  });

  testWidgets('with none it says how to get some', (tester) async {
    await start(tester);
    expect(find.text(en.peopleNoneYet), findsOneWidget);
  });

  testWidgets('its actions are New Person, Import contacts where the phone '
      'has them and Import a vCard file', (tester) async {
    await start(tester);
    expect(find.byKey(const ValueKey('people-new')), findsOneWidget);
    expect(find.byKey(const ValueKey('people-import-contacts')), findsNothing);
    expect(find.byKey(const ValueKey('people-import-vcards')), findsOneWidget);
  });

  testWidgets('Import contacts shows where the phone has contacts', (
    tester,
  ) async {
    await start(tester, contacts: FakeContacts({}));
    expect(
      find.byKey(const ValueKey('people-import-contacts')),
      findsOneWidget,
    );
  });

  testWidgets('New Person makes a Person of the name in the Area for people '
      'and opens it', (tester) async {
    final area = PersonNotes(store).makePeopleArea('People');
    person('Anna', place: area.id);
    await start(tester);
    await tap(tester, find.byKey(const ValueKey('people-new')));
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'Carla',
    );
    await tap(tester, find.text(en.create));
    final made = PersonCards(store).persons().firstWhere(
      (id) => NoteKinds.name(Notes(store).byId(id)!.text) == 'Carla',
    );
    expect(Notes(store).byId(made)!.place, area.id);
    expect(find.byType(NoteEditorScreen), findsOneWidget);
  });

  testWidgets('a tap on a card opens the Person', (tester) async {
    person('Anna');
    await start(tester);
    await tap(tester, card('Anna'));
    expect(find.byType(NoteEditorScreen), findsOneWidget);
  });

  testWidgets('Select ticks Persons; Write to phone sends those ticked, and '
      'Merge into… is not offered', (tester) async {
    person('Anna');
    final ben = person('Ben');
    final contacts = FakeContacts({});
    await start(tester, contacts: contacts);
    await tap(tester, find.byKey(const ValueKey('selectNotes')));
    expect(find.byKey(const ValueKey('selection-merge')), findsNothing);
    expect(find.byKey(const ValueKey('selection-file')), findsOneWidget);
    expect(find.byKey(const ValueKey('selection-trash')), findsOneWidget);
    await tap(tester, find.byKey(ValueKey('select-$ben')));
    await tap(tester, find.byKey(const ValueKey('selection-write-to-phone')));
    expect([for (final c in contacts.written) c.name], ['Ben']);
  });

  testWidgets('Join two Persons with none ticked starts Select and says to '
      'tick two', (tester) async {
    person('Anna');
    person('Ben');
    await start(tester);
    await tap(tester, find.byKey(const ValueKey('people-join')));
    expect(announcements.visible, en.peopleJoinSelect);
    expect(find.text(en.notesSelected(0)), findsOneWidget);
  });

  testWidgets('two Persons that differ in no field join at once, and Undo '
      'brings the other back', (tester) async {
    final anna = person('Anna');
    final copy = person('Anna');
    PersonNotes(store).setPhones(copy, const [PersonPhone(number: '0171')]);
    await start(tester);
    await tap(tester, find.byKey(const ValueKey('selectNotes')));
    await tap(tester, find.byKey(ValueKey('select-$anna')));
    await tap(tester, find.byKey(ValueKey('select-$copy')));
    await tap(tester, find.byKey(const ValueKey('people-join')));
    final notes = Notes(store);
    final kept = notes.byId(anna)!.isTrashed ? copy : anna;
    final gone = kept == anna ? copy : anna;
    expect(notes.byId(gone)!.isTrashed, isTrue);
    expect(PersonNotes(store).byNote(kept)!.phones, hasLength(1));
    expect(announcements.visible, en.peopleJoined);
    expect(announcements.visibleUndoes, isTrue);
    announcements.visibleAction!();
    await tester.pumpAndSettle();
    expect(notes.byId(gone)!.isTrashed, isFalse);
  });

  testWidgets('two Persons that differ open the Join page, whose picks the '
      'Join takes', (tester) async {
    final anna = person('Anna');
    final ben = person('Ben');
    final persons = PersonNotes(store)
      ..setText(anna, PersonKeys.company, 'Rosengarten')
      ..setText(ben, PersonKeys.company, 'Gartenbau');
    await start(tester);
    await tap(tester, find.byKey(const ValueKey('selectNotes')));
    await tap(tester, find.byKey(ValueKey('select-$anna')));
    await tap(tester, find.byKey(ValueKey('select-$ben')));
    await tap(tester, find.byKey(const ValueKey('people-join')));
    expect(find.text(en.peopleJoinKeeps('Anna', 'Ben')), findsOneWidget);
    expect(find.text(en.noteName), findsOneWidget);
    expect(find.text(en.personNoteCompany), findsOneWidget);
    expect(find.text('Gartenbau'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('join-${PersonKeys.company}-both')),
      findsNothing,
    );
    await tap(tester, find.byKey(const ValueKey('join-name-both')));
    await tap(
      tester,
      find.byKey(const ValueKey('join-${PersonKeys.company}-right')),
    );
    await tap(tester, find.byKey(const ValueKey('join-do')));
    expect(find.byType(PersonsScreen), findsOneWidget);
    expect(Notes(store).byId(anna)!.text, 'Anna\nBen');
    expect(persons.byNote(anna)!.company, 'Gartenbau');
    expect(Notes(store).byId(ben)!.isTrashed, isTrue);
    expect(announcements.visible, en.peopleJoined);
  });

  testWidgets('two Persons of two pictures show both on the Join page; the '
      'one picked is the picture, the other stays a photo (obf-1319)', (
    tester,
  ) async {
    final anna = person('Anna');
    final copy = person('Anna');
    final notes = Notes(store);
    final mine = notes.addPhoto(anna, _red);
    final theirs = notes.addPhoto(copy, _blue);
    await start(tester);
    await tap(tester, find.byKey(const ValueKey('selectNotes')));
    await tap(tester, find.byKey(ValueKey('select-$anna')));
    await tap(tester, find.byKey(ValueKey('select-$copy')));
    await tap(tester, find.byKey(const ValueKey('people-join')));
    expect(find.text(en.personNotePicture), findsOneWidget);
    expect(find.byKey(const ValueKey('join-picture-left')), findsOneWidget);
    expect(find.byKey(const ValueKey('join-picture-right')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('join-${PersonKeys.photo}-both')),
      findsNothing,
    );
    await tap(
      tester,
      find.byKey(const ValueKey('join-${PersonKeys.photo}-right')),
    );
    await tap(tester, find.byKey(const ValueKey('join-do')));
    final kept = notes.byId(anna)!.isTrashed ? copy : anna;
    expect(notes.byId(kept)!.photos, unorderedEquals([mine, theirs]));
    expect(
      PersonNotes(store).byNote(kept)!.photo,
      kept == anna ? theirs : mine,
    );
  });

  testWidgets('two Persons that may not be joined stay, and the '
      'announcement says why', (tester) async {
    final area = store.share(Places(store).addArea('Household').id);
    final anna = person('Anna', place: area);
    final ben = person('Ben');
    await start(tester);
    await tap(tester, find.byKey(const ValueKey('selectNotes')));
    await tap(tester, find.byKey(ValueKey('select-$anna')));
    await tap(tester, find.byKey(ValueKey('select-$ben')));
    await tap(tester, find.byKey(const ValueKey('people-join')));
    expect(announcements.visible, en.peopleJoinRefusedSharedArea);
    expect(find.text(en.peopleJoinKeeps('Anna', 'Ben')), findsNothing);
    expect(Notes(store).byId(anna)!.isTrashed, isFalse);
    expect(Notes(store).byId(ben)!.isTrashed, isFalse);
  });
}

/// A red and a blue 1×1 PNG, two pictures of two Persons.
final _red = Uint8List.fromList(const [
  0x89,
  0x50,
  0x4e,
  0x47,
  0x0d,
  0x0a,
  0x1a,
  0x0a,
  0x00,
  0x00,
  0x00,
  0x0d,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x02,
  0x00,
  0x00,
  0x00,
  0x90,
  0x77,
  0x53,
  0xde,
  0x00,
  0x00,
  0x00,
  0x0c,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9c,
  0x63,
  0x38,
  0xc1,
  0xc0,
  0x00,
  0x00,
  0x02,
  0x5c,
  0x00,
  0xc9,
  0x43,
  0xc8,
  0x12,
  0x46,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4e,
  0x44,
  0xae,
  0x42,
  0x60,
  0x82,
]);
final _blue = Uint8List.fromList(const [
  0x89,
  0x50,
  0x4e,
  0x47,
  0x0d,
  0x0a,
  0x1a,
  0x0a,
  0x00,
  0x00,
  0x00,
  0x0d,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x02,
  0x00,
  0x00,
  0x00,
  0x90,
  0x77,
  0x53,
  0xde,
  0x00,
  0x00,
  0x00,
  0x0c,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9c,
  0x63,
  0x60,
  0x60,
  0x38,
  0x01,
  0x00,
  0x00,
  0xcc,
  0x00,
  0xc9,
  0x27,
  0x72,
  0xc1,
  0x5a,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4e,
  0x44,
  0xae,
  0x42,
  0x60,
  0x82,
]);
