import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/dates.dart';
import 'package:oldbrainfix/src/tally_form_screen.dart';
import 'package:oldbrainfix/src/tally_view.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'reveal.dart';
import 'open_settings.dart';

/// A Tally's Check field says when it was last ticked and how often this
/// calendar week, month and year, on its card and its compact view, and
/// "Met with someone…" on the New Tally page makes a person's Tally
/// (obf-1203).
void main() {
  late Store store;
  late Notes notes;
  late Tallies tallies;
  // 09:00 on Thursday, 18 June 2026: the week began on Sunday 14 June in
  // the US, the tests' region, on Monday 15 June in Germany (obf-1376).
  var now = DateTime(2026, 6, 18, 9);

  setUp(() {
    now = DateTime(2026, 6, 18, 9);
    store = Store.inMemory(clock: () => now)
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    notes = Notes(store);
    tallies = Tallies(store);
  });
  tearDown(() {
    shownFirstDay = FirstDay.region;
    store.close();
  });

  Finder key(String value) => find.byKey(ValueKey(value));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) await reveal(tester, finder);
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// The app on All Notes, a tall screen so every card shows.
  Future<void> startAtNotes(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(OldBrainFixApp(store: store));
    await tester.pumpAndSettle();
    await swipeToAreas(tester);
    await tap(tester, find.byTooltip('All Notes'));
  }

  /// The card showing [name], tapped to switch its view.
  Finder card(String name) =>
      find.textContaining(name, findRichText: true).first;

  /// A Tally named [name] with one Check field, ticked on each of [days]
  /// at noon; the field's id.
  String checkTally(String name, List<DateTime> days) {
    final note = notes.capture(name);
    final id = tallies.addField(note.id, name: 'Wiped', check: true);
    for (final day in days) {
      tallies.add(note.id, values: {id: 1}, at: day);
    }
    return id;
  }

  testWidgets('back-dated ticks show "Last: 3 days ago" and this week\'s, '
      'month\'s and year\'s counts on the card and its compact view', (
    tester,
  ) async {
    final id = checkTally('Kitchen', [
      DateTime(2026, 6, 15, 12),
      DateTime(2026, 6, 2, 12),
      DateTime(2026, 3, 10, 12),
      DateTime(2025, 12, 20, 12),
      // After today: counts not yet.
      DateTime(2026, 6, 20, 12),
    ]);
    await startAtNotes(tester);

    expect(find.byType(CardTally), findsOneWidget);
    await reveal(tester, key('tally-chart-$id'));
    expect(
      find.descendant(
        of: key('tally-chart-$id'),
        matching: find.text('Last: 3 days ago'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: key('tally-chart-$id'),
        matching: find.text('This week 1 · this month 2 · this year 3'),
      ),
      findsOneWidget,
    );

    await tap(tester, card('Kitchen'));
    expect(find.byType(CardTally), findsNothing);
    expect(find.text('Last: 3 days ago'), findsOneWidget);
    expect(
      find.text('This week 1 · this month 2 · this year 3'),
      findsOneWidget,
    );
  });

  testWidgets('a tick today and yesterday says so', (tester) async {
    checkTally('Bath', [DateTime(2026, 6, 18, 8)]);
    checkTally('Hall', [DateTime(2026, 6, 17, 20)]);
    await startAtNotes(tester);

    expect(find.text('Last: today'), findsOneWidget);
    expect(find.text('Last: yesterday'), findsOneWidget);
  });

  testWidgets('a Check field never ticked says "Not yet"; a Tally without '
      'one shows neither line', (tester) async {
    final id = checkTally('Kitchen', const []);
    final steps = notes.capture('Steps');
    tallies.addField(steps.id, name: 'Steps', unit: 'steps');
    await startAtNotes(tester);

    await reveal(tester, key('tally-chart-$id'));
    expect(find.text('Not yet'), findsOneWidget);
    expect(
      find.text('This week 0 · this month 0 · this year 0'),
      findsOneWidget,
    );

    await tap(tester, card('Kitchen'));
    await tap(tester, card('Steps'));
    expect(find.text('Not yet'), findsOneWidget);
    expect(
      find.text('This week 0 · this month 0 · this year 0'),
      findsOneWidget,
    );
  });

  group('the week counted starts on the first day of the week (obf-1376)', () {
    /// "Kitchen" ticked on Saturday the 13th and Sunday the 14th, the
    /// phone in [region]; its card's counts as they show with [week]
    /// of them this week.
    Future<Finder> counts(WidgetTester tester, String region, int week) async {
      final id = checkTally('Kitchen', [
        DateTime(2026, 6, 13, 12),
        DateTime(2026, 6, 14, 12),
      ]);
      tester.platformDispatcher.localeTestValue = Locale('en', region);
      addTearDown(tester.platformDispatcher.clearLocaleTestValue);
      await startAtNotes(tester);
      await reveal(tester, key('tally-chart-$id'));
      return find.descendant(
        of: key('tally-chart-$id'),
        matching: find.text('This week $week · this month 2 · this year 2'),
      );
    }

    testWidgets('as the region: from Monday the 15th in Germany', (
      tester,
    ) async {
      expect(await counts(tester, 'DE', 0), findsOneWidget);
    });

    testWidgets('as the region: from Sunday the 14th in the US', (
      tester,
    ) async {
      expect(await counts(tester, 'US', 1), findsOneWidget);
    });

    testWidgets('as chosen: from Saturday the 13th, in Germany too', (
      tester,
    ) async {
      store.firstDay = FirstDay.saturday;
      expect(await counts(tester, 'DE', 2), findsOneWidget);
    });
  });

  testWidgets('"Met with someone…" on the New Tally page makes a Person of '
      'the name typed and the Tally of one Check field "Met" linked to it '
      '(obf-1244)', (tester) async {
    await startAtNotes(tester);
    await tap(tester, find.byTooltip('Add here'));
    await tap(tester, key('addFan-tally'));
    expect(find.byType(TallyFormScreen), findsOneWidget);

    // Leaving the dialog makes nothing.
    await tap(tester, key('tally-form-met-with'));
    expect(find.text('Who did you meet?'), findsOneWidget);
    await tap(tester, find.text('Cancel'));
    expect(find.byType(TallyFormScreen), findsOneWidget);
    expect(notes.all(), isEmpty);

    await tap(tester, key('tally-form-met-with'));
    await tester.enterText(key('met-with-name'), 'Anna');
    await tap(tester, key('met-with-new-person'));
    // The first Person offers the Area for people, which takes it.
    expect(key('people-area-offer'), findsOneWidget);
    await tap(tester, key('people-area-make'));

    expect(find.byType(TallyFormScreen), findsNothing);
    final persons = PersonNotes(store);
    final anna = notes.all().singleWhere((n) => persons.isPerson(n.id));
    expect(anna.text, 'Anna');
    final people = Places(store).areas().single;
    expect((people.name, anna.place), ('People', people.id));
    final note = notes.all().singleWhere((n) => n.id != anna.id);
    expect(note.text, 'Met with Anna');
    expect(note.place, isNull);
    final field = tallies.byNote(note.id)!.fields.single;
    expect((field.name, field.check), ('Met', true));
    final held = Relations(store).heldBy(note.id).single;
    expect((held.kind, held.target), (RelationKinds.met, anna.id));
    // On the Tally's card and on Anna's card, which shows her Met Tally
    // (obf-1353).
    expect(find.text('Not yet'), findsNWidgets(2));
  });

  testWidgets('"Met with someone…" picks a Person listed by what is typed '
      '(obf-1244)', (tester) async {
    final persons = PersonNotes(store);
    final anna = persons.add('Anna Weber');
    final ben = persons.add('Ben');
    await startAtNotes(tester);
    await tap(tester, find.byTooltip('Add here'));
    await tap(tester, key('addFan-tally'));
    await tap(tester, key('tally-form-met-with'));
    expect(key('met-with-person:$anna'), findsOneWidget);
    expect(key('met-with-person:$ben'), findsOneWidget);
    await tester.enterText(key('met-with-name'), 'web');
    await tester.pumpAndSettle();
    expect(key('met-with-person:$ben'), findsNothing);
    await tap(tester, key('met-with-person:$anna'));

    expect(find.byType(TallyFormScreen), findsNothing);
    expect(key('people-area-offer'), findsNothing);
    final note = notes.all().singleWhere(
      (n) => n.text == 'Met with Anna Weber',
    );
    expect(Relations(store).heldBy(note.id).single.target, anna);
    expect(notes.all(), hasLength(3));
  });

  testWidgets('a tap that switches a Tally with a Check field to compact '
      'and back reads no more than one without', (tester) async {
    final days = [DateTime(2026, 6, 15, 12), DateTime(2026, 6, 2, 12)];
    checkTally('Kitchen', days);
    final steps = notes.capture('Steps');
    final id = tallies.addField(steps.id, name: 'Steps', unit: 'steps');
    for (final day in days) {
      tallies.add(steps.id, values: {id: 1}, at: day);
    }
    await startAtNotes(tester);

    int reads() => store.historyReads + store.loggedReads;
    Future<int> toggle(String name) async {
      final before = reads();
      await tap(tester, card(name));
      await tap(tester, card(name));
      return reads() - before;
    }

    // The first compact view of each reads its glance once.
    await toggle('Kitchen');
    await toggle('Steps');

    expect(await toggle('Kitchen'), await toggle('Steps'));
    expect(find.text('Last: 3 days ago'), findsOneWidget);
  });
}
