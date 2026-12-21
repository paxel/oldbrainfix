import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/card_glance.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix/src/note_history_screen.dart';
import 'package:oldbrainfix/src/person_note_view.dart';
import 'package:oldbrainfix/src/tally_view.dart';
import 'package:oldbrainfix/src/text_marks_view.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'editor_actions.dart';
import 'reveal.dart';
import 'open_settings.dart';

/// A Person on the phone (obf-1241, ADR 0075): the kind badge makes one
/// of a Plain Note and back, its text kept; the first Person offers the
/// Area People; what is typed into its fields is written once a field is
/// left or the editor is, a birthday only when it is a day; a card shows
/// its company, job title and first phone number; it never merges.
void main() {
  late Store store;
  late Notes notes;
  late Places places;
  late PersonNotes persons;
  var now = DateTime.utc(2026, 12, 6, 8);

  setUp(() {
    now = DateTime.utc(2026, 12, 6, 8);
    store = Store.inMemory(clock: () => now)
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    // Every group of the editor's bar open, as left (obf-1239).
    openEditorGroups(store);
    notes = Notes(store);
    places = Places(store);
    persons = PersonNotes(store);
  });
  tearDown(() => store.close());

  Finder key(String name) => find.byKey(ValueKey(name));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) await reveal(tester, finder);
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Types [text] into the field [name], brought on screen first.
  Future<void> type(WidgetTester tester, String name, String text) async {
    final field = key(name);
    if (field.evaluate().isEmpty) await reveal(tester, field);
    await tester.ensureVisible(field);
    await tester.pumpAndSettle();
    await tester.enterText(field, text);
    await tester.pumpAndSettle();
  }

  /// Opens the editor of the Note [id] from the Agenda, on a phone-tall
  /// page.
  Future<void> edit(WidgetTester tester, String id) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(OldBrainFixApp(store: store));
    await tester.pumpAndSettle();
    final agenda = tester.element(find.byType(AgendaScreen));
    unawaited(openNote(agenda, notes, places, notes.byId(id)!));
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditorScreen), findsOneWidget);
  }

  /// Picks [kind] in the kind badge.
  Future<void> pickKind(WidgetTester tester, NoteKind kind) async {
    await revealInEditor(tester, key('badge-kind'));
    await tap(tester, key('badge-kind'));
    await tap(tester, key('kind-${kind.name}'));
  }

  /// A Person of "Anna Berg", as the badge makes it, without the offer.
  String person() {
    final id = notes.capture('Anna Berg\nMet at the fair').id;
    persons.make(id);
    return id;
  }

  testWidgets('the kind badge makes a Plain Note a Person, its text kept; '
      'the first offers the Area People, which takes it in; a given name '
      'and a phone number typed are written when left', (tester) async {
    final id = notes.capture('Anna Berg\nMet at the fair').id;
    await edit(tester, id);
    expect(key('person-section'), findsNothing);
    await pickKind(tester, NoteKind.person);

    expect(key('people-area-offer'), findsOneWidget);
    await tap(tester, key('people-area-make'));
    expect(persons.isPerson(id), isTrue);
    expect(notes.byId(id)!.text, 'Anna Berg\nMet at the fair');
    final area = places.areas().singleWhere((a) => a.name == 'People');
    expect(area.icon, 'meetings');
    expect(store.areaOf(id), area.id);
    expect(store.isHiddenFromAi(area.id), isFalse);
    expect(store.isAreaLocked(area.id), isFalse);

    expect(key('person-section'), findsOneWidget);
    await type(tester, 'person-given-name', 'Anna');
    // Typed only: nothing written a key at a time.
    expect(persons.byNote(id)!.givenName, isNull);
    await type(tester, 'person-family-name', 'Berg');
    // The given name's field was left.
    expect(persons.byNote(id)!.givenName, 'Anna');
    expect(persons.byNote(id)!.familyName, isNull);

    await tap(tester, key('person-phone-add'));
    await type(tester, 'person-phone-0', '0170 123');
    await type(tester, 'person-phone-label-0', 'mobile');
    // Still in the phone numbers: written once they are left.
    expect(persons.byNote(id)!.phones, isEmpty);

    // Leaving the editor writes what is still typed.
    await tester.pageBack();
    await tester.pumpAndSettle();
    final made = persons.byNote(id)!;
    expect(made.familyName, 'Berg');
    expect(made.phones, [
      const PersonPhone(label: 'mobile', number: '0170 123'),
    ]);
  });

  testWidgets('Not now leaves the Person where it is, and makes no Area', (
    tester,
  ) async {
    final id = notes.capture('Anna Berg').id;
    await edit(tester, id);
    await pickKind(tester, NoteKind.person);
    await tap(tester, key('people-area-not-now'));
    expect(persons.isPerson(id), isTrue);
    expect(store.areaOf(id), isNull);
    expect(places.areas().where((a) => a.name == 'People'), isEmpty);
  });

  testWidgets('a birthday is written only when it is a day; a wrong one '
      'says so and the birthday stays as it was', (tester) async {
    final id = person();
    persons.setBirthday(id, const Birthday(month: 5, day: 3));
    await edit(tester, id);
    expect(key('person-no-such-day'), findsNothing);

    await type(tester, 'person-birthday-day', '31');
    await type(tester, 'person-birthday-month', '2');
    // Within the birthday nothing is judged yet.
    expect(key('person-no-such-day'), findsNothing);
    await type(tester, 'person-company', 'Acme');
    expect(key('person-no-such-day'), findsOneWidget);
    expect(persons.byNote(id)!.birthday, const Birthday(month: 5, day: 3));

    await type(tester, 'person-birthday-month', '3');
    await type(tester, 'person-birthday-year', '1980');
    await type(tester, 'person-role', 'Buyer');
    expect(key('person-no-such-day'), findsNothing);
    expect(
      persons.byNote(id)!.birthday,
      const Birthday(year: 1980, month: 3, day: 31),
    );
    expect(persons.byNote(id)!.company, 'Acme');
  });

  testWidgets('the kind badge makes a Person a Plain Note again: its text '
      'stays and its fields come back when it is a Person again', (
    tester,
  ) async {
    final id = person();
    persons.setText(id, PersonKeys.givenName, 'Anna');
    await edit(tester, id);
    // Typed and not yet left: written before it becomes plain.
    await type(tester, 'person-family-name', 'Berg');
    await pickKind(tester, NoteKind.plain);
    expect(persons.isPerson(id), isFalse);
    expect(key('person-section'), findsNothing);
    expect(notes.byId(id)!.text, 'Anna Berg\nMet at the fair');

    await pickKind(tester, NoteKind.person);
    final back = persons.byNote(id)!;
    expect(back.givenName, 'Anna');
    expect(back.familyName, 'Berg');
  });

  testWidgets('a Person is never offered Merge into…', (tester) async {
    final id = notes.capture('Anna Berg').id;
    notes.capture('Other note');
    await edit(tester, id);
    // A Plain Note is offered it.
    await revealInEditor(tester, key('editor-merge'));
    expect(key('editor-merge'), findsOneWidget);
    await pickKind(tester, NoteKind.person);
    await tap(tester, key('people-area-not-now'));
    expect(persons.isPerson(id), isTrue);
    await revealInEditor(tester, key('editor-relate'));
    await expectInNoEditorGroup(tester, key('editor-merge'));
  });

  testWidgets('a detailed card shows the company and job title, the '
      'birthday and every phone number', (tester) async {
    final id = person();
    persons
      ..setText(id, PersonKeys.company, 'Acme')
      ..setText(id, PersonKeys.role, 'Buyer')
      ..setBirthday(id, const Birthday(year: 1980, month: 5, day: 3))
      ..setPhones(id, const [
        PersonPhone(label: 'mobile', number: '0170 123'),
        PersonPhone(number: '030 456'),
      ])
      ..setText(id, PersonKeys.website, 'anna.example.com');
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(OldBrainFixApp(store: store));
    await tester.pumpAndSettle();
    await swipeToAreas(tester);
    await tap(tester, find.byTooltip('All Notes'));
    expect(find.text('Acme · Buyer'), findsOneWidget);
    expect(find.text('3 May 1980'), findsOneWidget);
    expect(find.text('mobile: 0170 123'), findsOneWidget);
    expect(find.text('030 456'), findsOneWidget);
    expect(key('card-person-website'), findsOneWidget);
  });

  testWidgets('a detailed card shows the Tally it met as the Tally\'s own '
      'detailed card (obf-1353)', (tester) async {
    final id = person();
    final tallies = Tallies(store);
    final met = tallies.makeMetWithPerson(id, prefix: 'Met with', check: 'Met');
    final field = tallies.byNote(met)!.fields.single.id;
    tallies.add(met, values: {field: 1});
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(OldBrainFixApp(store: store));
    await tester.pumpAndSettle();
    await swipeToAreas(tester);
    await tap(tester, find.byTooltip('All Notes'));
    final card = find.byKey(const ValueKey('card-person'));
    await reveal(tester, key('card-person-tally-$met'));
    expect(
      find.descendant(of: card, matching: key('card-person-met-$met')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.textContaining('Last: today')),
      findsOneWidget,
    );
    // Its Check field's last three weeks, not a chart (obf-1375).
    expect(
      find.descendant(of: card, matching: key('check-grid-$field')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.byType(TallyChart)),
      findsNothing,
    );
  });

  testWidgets('the History names the change to a Person', (tester) async {
    final id = person();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: NoteHistoryScreen(notes: notes, places: places, noteId: id),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Plain Note'), findsOneWidget);
    expect(find.text('Person'), findsOneWidget);
  });

  testWidgets('a phone number read calls, an email address writes', (
    tester,
  ) async {
    final opened = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        home: LinkOpenScope(
          onOpen: (address) async => opened.add(address),
          child: Material(
            child: Column(
              children: [
                PersonLink(
                  key: const ValueKey('phone'),
                  words: 'mobile: +49 170-123',
                  address: personPhoneUri('+49 170-123'),
                  hint: 'Call',
                ),
                PersonLink(
                  key: const ValueKey('email'),
                  words: 'anna@example.com',
                  address: personEmailUri('anna@example.com'),
                  hint: 'Write an email',
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(key('phone'));
    await tester.tap(key('email'));
    expect(opened, [
      Uri.parse('tel:+49170123'),
      Uri.parse('mailto:anna@example.com'),
    ]);
  });

  test('a compact card glances at the company, the birthday, the first '
      'phone number and the first email address', () async {
    await initializeDateFormatting();
    final t = await AppLocalizations.delegate.load(const Locale('en'));
    final de = await AppLocalizations.delegate.load(const Locale('de'));
    const anna = PersonNote(
      noteId: 'n',
      company: 'Acme',
      birthday: Birthday(month: 5, day: 3),
      phones: [
        PersonPhone(label: 'mobile', number: '0170 123'),
        PersonPhone(number: '030 456'),
      ],
      emails: [PersonEmail(address: 'anna@example.com')],
    );
    expect(personGlance(t, 'en', anna), [
      'Acme',
      '3 May',
      'mobile: 0170 123',
      'anna@example.com',
    ]);
    // As a compact card of a list reads it.
    final id = notes.capture('Anna Berg').id;
    persons
      ..make(id)
      ..setText(id, PersonKeys.company, 'Acme')
      ..setText(id, PersonKeys.role, 'Buyer')
      ..setEmails(id, const [PersonEmail(address: 'anna@example.com')]);
    final glances = CardGlances(
      store,
      t: t,
      locale: 'en',
      decimal: '.',
      weekStart: DateTime.monday,
    );
    expect(glances.of(id), ['Acme · Buyer', 'anna@example.com']);
    expect(glances.of(id, kind: NoteKind.plain), isEmpty);
    expect(
      personBirthdayText(
        de,
        'de',
        const Birthday(year: 1980, month: 5, day: 3),
      ),
      '3. Mai 1980',
    );
  });
}
