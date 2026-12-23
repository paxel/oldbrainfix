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

    // Each toggled while the other stays compact, so neither counts the
    // other's detailed card; the Check field's grid reads no chart
    // (obf-1375), so it may read fewer.
    await tap(tester, card('Steps'));
    final kitchen = await toggle('Kitchen');
    await tap(tester, card('Kitchen'));
    await tap(tester, card('Steps'));
    final number = await toggle('Steps');
    expect(kitchen, lessThanOrEqualTo(number));
    expect(find.text('Last: 3 days ago'), findsOneWidget);
  });

  group('a Check field shows its last three weeks as a grid in place of its '
      'chart (obf-1375)', () {
    Finder grid(String id) => key('check-grid-$id');
    TallyCheckDay day(WidgetTester tester, String id, String date) =>
        tester.widget<TallyCheckDay>(key('check-grid-$id-$date'));

    /// The weekday letters over the grid's columns.
    List<String?> letters(WidgetTester tester, String id) => [
      for (final text in tester.widgetList<Text>(
        find.descendant(of: grid(id), matching: find.byType(Text)),
      ))
        text.data,
    ];

    /// How many days of the grid show an X.
    int crosses(String id) => find
        .descendant(of: grid(id), matching: find.byIcon(Icons.close))
        .evaluate()
        .length;

    testWidgets('a day ticked shows one X however often, the others none, '
        'on the card and its compact view', (tester) async {
      store.firstDay = FirstDay.monday;
      final id = checkTally('Kitchen', [
        DateTime(2026, 6, 2, 12),
        DateTime(2026, 6, 15, 8),
        DateTime(2026, 6, 15, 20),
        // Before the grid's first day, Monday the 1st.
        DateTime(2026, 5, 31, 12),
      ]);
      await startAtNotes(tester);

      await reveal(tester, grid(id));
      expect(
        find.descendant(of: key('tally-chart-$id'), matching: grid(id)),
        findsOneWidget,
      );
      expect(find.byType(TallyChart), findsNothing);
      // Under "Last" and the counts.
      expect(
        tester.getTopLeft(grid(id)).dy,
        greaterThan(
          tester
              .getTopLeft(find.text('This week 2 · this month 3 · this year 4'))
              .dy,
        ),
      );
      expect(crosses(id), 2);
      expect(day(tester, id, '2026-06-02').ticked, isTrue);
      expect(day(tester, id, '2026-06-15').ticked, isTrue);
      expect(day(tester, id, '2026-06-16').ticked, isFalse);
      expect(day(tester, id, '2026-06-15').label, 'Mon 15 Jun: ticked');
      expect(day(tester, id, '2026-06-16').label, 'Tue 16 Jun: not ticked');

      await tap(tester, card('Kitchen'));
      expect(find.byType(CardTally), findsNothing);
      expect(grid(id), findsOneWidget);
      expect(crosses(id), 2);
      expect(day(tester, id, '2026-06-15').ticked, isTrue);
    });

    testWidgets('a row starts on Monday as chosen: the 1st to the 21st, '
        'this week at the bottom', (tester) async {
      store.firstDay = FirstDay.monday;
      final id = checkTally('Kitchen', const []);
      await startAtNotes(tester);

      await reveal(tester, grid(id));
      expect(letters(tester, id), ['M', 'T', 'W', 'T', 'F', 'S', 'S']);
      expect(key('check-grid-$id-2026-06-01'), findsOneWidget);
      expect(key('check-grid-$id-2026-06-21'), findsOneWidget);
      expect(key('check-grid-$id-2026-05-31'), findsNothing);
      expect(key('check-grid-$id-2026-06-22'), findsNothing);
      // This week, the 15th to the 21st, is the last row.
      final week = tester.getTopLeft(key('check-grid-$id-2026-06-15'));
      final first = tester.getTopLeft(key('check-grid-$id-2026-06-01'));
      expect(week.dy, greaterThan(first.dy));
      expect(week.dx, first.dx);
    });

    testWidgets('a row starts on Sunday as chosen: the 31st of May to the '
        '20th', (tester) async {
      store.firstDay = FirstDay.sunday;
      final id = checkTally('Kitchen', const []);
      await startAtNotes(tester);

      await reveal(tester, grid(id));
      expect(letters(tester, id), ['S', 'M', 'T', 'W', 'T', 'F', 'S']);
      expect(key('check-grid-$id-2026-05-31'), findsOneWidget);
      expect(key('check-grid-$id-2026-06-20'), findsOneWidget);
      expect(key('check-grid-$id-2026-06-21'), findsNothing);
      expect(
        tester.getTopLeft(key('check-grid-$id-2026-06-14')).dx,
        tester.getTopLeft(key('check-grid-$id-2026-05-31')).dx,
      );
    });

    testWidgets('today is marked; the days still to come stay empty, a '
        'tick dated after today too', (tester) async {
      store.firstDay = FirstDay.monday;
      final id = checkTally('Kitchen', [
        DateTime(2026, 6, 18, 8),
        DateTime(2026, 6, 19, 12),
      ]);
      await startAtNotes(tester);

      await reveal(tester, grid(id));
      final today = day(tester, id, '2026-06-18');
      expect((today.today, today.ticked, today.coming), (true, true, false));
      final tomorrow = day(tester, id, '2026-06-19');
      expect(
        (tomorrow.today, tomorrow.ticked, tomorrow.coming),
        (false, false, true),
      );
      expect(tomorrow.label, 'Fri 19 Jun');
      expect(day(tester, id, '2026-06-21').coming, isTrue);
      expect(day(tester, id, '2026-06-17').today, isFalse);
      expect(crosses(id), 1);
    });

    for (final bar in TallyPeriod.values) {
      testWidgets('it stays the grid with a bar of a ${bar.name}, a number '
          'field beside it its chart', (tester) async {
        final note = notes.capture('Kitchen');
        final id = tallies.addField(note.id, name: 'Wiped', check: true);
        final minutes = tallies.addField(note.id, name: 'Minutes', unit: 'min');
        tallies.add(note.id, values: {id: 1, minutes: 10});
        tallies.setBar(note.id, bar);
        await startAtNotes(tester);

        await reveal(tester, grid(id));
        expect(
          find.descendant(
            of: key('tally-chart-$id'),
            matching: find.byType(TallyChart),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: key('tally-chart-$minutes'),
            matching: find.byType(TallyChart),
          ),
          findsOneWidget,
        );
        expect(crosses(id), 1);
      });
    }

    testWidgets('a tap on a day ticks nothing', (tester) async {
      final note = notes.capture('Kitchen');
      final id = tallies.addField(note.id, name: 'Wiped', check: true);
      await startAtNotes(tester);
      await reveal(tester, grid(id));

      // Only the card's own tap, which switches its view, as on a chart.
      await tester.tap(key('check-grid-$id-2026-06-17'));
      await tester.pumpAndSettle();
      expect(tallies.entries(note.id), isEmpty);
      expect(day(tester, id, '2026-06-17').ticked, isFalse);
    });

    testWidgets('a Tally with only a Check field shows no total of a bar on '
        'its compact view and no bar length in its setup', (tester) async {
      final note = notes.capture('Kitchen');
      final id = tallies.addField(note.id, name: 'Wiped', check: true);
      tallies.add(note.id, values: {id: 1});
      await startAtNotes(tester);

      await tap(tester, card('Kitchen'));
      expect(find.byType(CardTally), findsNothing);
      // Its name, its counts and its grid, no line of a total ("Wiped 1").
      expect(find.textContaining('Wiped'), findsWidgets);
      expect(find.textContaining(RegExp(r'Wiped \d')), findsNothing);
      expect(find.text('Last: today'), findsOneWidget);
      expect(grid(id), findsOneWidget);

      // Back to its detailed card, then into its editor.
      await tap(tester, card('Kitchen'));
      await tester.longPress(card('Kitchen'));
      await tester.pumpAndSettle();
      await reveal(tester, key('tally-setup-sets'));
      expect(key('tally-setup-bar'), findsNothing);
    });

    testWidgets('a Tally with a Check and a number field keeps the number '
        'field\'s total of the bar and the bar length', (tester) async {
      final note = notes.capture('Kitchen');
      final id = tallies.addField(note.id, name: 'Wiped', check: true);
      final reps = tallies.addField(note.id, name: 'Reps');
      tallies.add(note.id, values: {id: 1, reps: 10});
      await startAtNotes(tester);

      await tap(tester, card('Kitchen'));
      expect(find.byType(CardTally), findsNothing);
      expect(find.text('Reps 10'), findsOneWidget);
      expect(find.textContaining('Wiped'), findsWidgets);
      expect(find.textContaining(RegExp(r'Wiped \d')), findsNothing);
      expect(grid(id), findsOneWidget);

      // Back to its detailed card, then into its editor.
      await tap(tester, card('Kitchen'));
      await tester.longPress(card('Kitchen'));
      await tester.pumpAndSettle();
      await reveal(tester, key('tally-setup-bar'));
      expect(
        find.descendant(of: key('tally-setup-bar'), matching: find.text('Day')),
        findsOneWidget,
      );
    });
  });
}
