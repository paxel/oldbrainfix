import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/all_routines_screen.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/areas_screen.dart';
import 'package:oldbrainfix/src/routine_editor_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_alarms.dart';
import 'open_settings.dart';

/// The Agenda's bar on a phone 360 points wide (obf-1185, obf-1279):
/// All Routines, the month calendar and Running, without ⋮, also with
/// Fat fingers; the folder, Ask, the Profile and Quiet today left it.
/// Over the rows a row of buttons: New Reminder, New Routine, New
/// Session (only in Advanced) and Quiet today. New Routine and New
/// Session are on All Routines and Reminders too.
void main() {
  late Store store;

  setUp(() {
    store = Store.inMemory()
      ..starterSetOffered = true
      ..alarmSetupDone = true;
  });
  tearDown(() => store.close());

  /// A phone 360 points wide.
  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  /// Ask switched on: its button shows with no computer paired
  /// (obf-1192).
  void ask() => store.askOn = true;

  Future<void> start(WidgetTester tester) async {
    await tester.pumpWidget(OldBrainFixApp(store: store, alarms: FakeAlarms()));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder key(String name) => find.byKey(ValueKey(name));
  final more = key('bar-more');

  /// The keys of [names] that show, left to right.
  List<String> inOrder(WidgetTester tester, List<String> names) {
    final shown = [
      for (final name in names)
        if (key(name).evaluate().isNotEmpty) name,
    ];
    final x = {for (final name in shown) name: tester.getCenter(key(name)).dx};
    return shown..sort((a, b) => x[a]!.compareTo(x[b]!));
  }

  const bar = ['allRoutines', 'monthCalendar', 'running'];

  /// What shows inside the Agenda's top bar, of [names].
  List<String> onBar(List<String> names) => [
    for (final name in names)
      if (find
          .descendant(of: find.byType(AppBar), matching: key(name))
          .evaluate()
          .isNotEmpty)
        name,
  ];

  const row = [
    'agenda-new-reminder',
    'agenda-new-routine',
    'agenda-new-session',
    'quietToday',
  ];

  testWidgets('the bar holds All Routines, the month calendar and Running, '
      'no ⋮; the folder, Ask, the Profile and Quiet today left it', (
    tester,
  ) async {
    phone(tester);
    ask();
    await start(tester);
    expect(inOrder(tester, bar), bar);
    expect(onBar([...bar, ...row, 'browse', 'ask', 'profile']), bar);
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byIcon(Icons.folder_outlined),
      ),
      findsNothing,
    );
    expect(more, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('with Fat fingers the three still fit, no ⋮', (tester) async {
    store.fatFingers = true;
    phone(tester);
    await start(tester);
    expect(inOrder(tester, bar), bar);
    expect(more, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the Areas list stays a swipe away and the Dashboard\'s '
      'button', (tester) async {
    phone(tester);
    await start(tester);
    await swipeToAreas(tester);
    expect(find.byType(AreasScreen).hitTestable(), findsOneWidget);
    await showDashboard(tester);
    await showDashboard(tester);
    await tap(tester, key('dashboard-areas'));
    expect(find.byType(AreasScreen).hitTestable(), findsOneWidget);
  });

  group('the buttons over the rows (obf-1279)', () {
    testWidgets('New Reminder, New Routine, New Session and Quiet today, in '
        'this order, over the rows, outlined', (tester) async {
      phone(tester);
      store.advanced = true;
      await start(tester);
      // In reading order: a line after another, or further right on it.
      final at = [for (final name in row) tester.getTopLeft(key(name))];
      for (var i = 1; i < at.length; i++) {
        expect(
          at[i].dy > at[i - 1].dy ||
              (at[i].dy == at[i - 1].dy && at[i].dx > at[i - 1].dx),
          isTrue,
          reason: row[i],
        );
      }
      for (final name in row) {
        expect(
          find.ancestor(of: key(name), matching: key('agendaButtons')),
          findsOneWidget,
          reason: name,
        );
        expect(tester.widget(key(name)), isA<OutlinedButton>(), reason: name);
      }
      expect(
        tester.getTopLeft(key('agendaButtons')).dy,
        lessThan(tester.getTopLeft(find.text('Today')).dy),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('New Session only in Advanced', (tester) async {
      phone(tester);
      store.advanced = false;
      await start(tester);
      expect(key('agenda-new-reminder'), findsOneWidget);
      expect(key('agenda-new-routine'), findsOneWidget);
      expect(key('agenda-new-session'), findsNothing);
    });

    testWidgets('New Reminder makes a Reminder', (tester) async {
      phone(tester);
      await start(tester);
      await tap(tester, key('agenda-new-reminder'));
      expect(find.byType(RoutineEditorScreen), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'call mum');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Save'));
      final made = Routines(store).all();
      expect(made, hasLength(1));
      expect(made.single.schedule.rule, isNull, reason: 'one time');
      expect(find.byType(AgendaScreen), findsOneWidget);
    });

    testWidgets('New Routine makes a Routine', (tester) async {
      phone(tester);
      await start(tester);
      await tap(tester, key('agenda-new-routine'));
      expect(find.byType(RoutineEditorScreen), findsOneWidget);
      expect(find.text('New Session'), findsNothing);
      await tester.enterText(find.byType(TextField).first, 'pills');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Save'));
      expect(Routines(store).all(), hasLength(1));
    });

    testWidgets('New Session opens the editor of a new Session', (
      tester,
    ) async {
      phone(tester);
      store.advanced = true;
      await start(tester);
      await tap(tester, key('agenda-new-session'));
      expect(find.byType(RoutineEditorScreen), findsOneWidget);
      expect(find.text('New Session'), findsOneWidget);
    });

    testWidgets('Quiet today makes today quiet and leaves the row while it '
        'is', (tester) async {
      phone(tester);
      await start(tester);
      await tap(tester, key('quietToday'));
      expect(store.quietUntil(deviceWallClock), isNotNull);
      expect(key('quietDayLine'), findsOneWidget);
      expect(key('quietToday'), findsNothing);
      expect(key('agenda-new-reminder'), findsOneWidget);
    });

    for (final fat in [false, true]) {
      testWidgets('wrap without overflow in German'
          '${fat ? ', with Fat fingers' : ''}', (tester) async {
        tester.platformDispatcher.localesTestValue = const [Locale('de')];
        addTearDown(tester.platformDispatcher.clearLocalesTestValue);
        store
          ..advanced = true
          ..fatFingers = fat;
        phone(tester);
        await start(tester);
        for (final name in row) {
          expect(key(name), findsOneWidget, reason: name);
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('All Routines and Reminders', () {
    testWidgets('makes a new Routine or Reminder', (tester) async {
      phone(tester);
      await start(tester);
      await tap(tester, key('allRoutines'));
      await tap(tester, key('new-routine'));
      expect(find.byType(RoutineEditorScreen), findsOneWidget);
      expect(find.text('New Session'), findsNothing);
      await tester.enterText(find.byType(TextField).first, 'pills');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Save'));
      expect(Routines(store).all(), hasLength(1));
      // Back on the page, the new one listed.
      expect(find.byType(AllRoutinesScreen), findsOneWidget);
      expect(find.text('pills'), findsOneWidget);
    });

    testWidgets('makes a new Session, in Advanced', (tester) async {
      phone(tester);
      await start(tester);
      await tap(tester, key('allRoutines'));
      await tap(tester, key('new-session'));
      expect(find.byType(RoutineEditorScreen), findsOneWidget);
      expect(find.text('New Session'), findsOneWidget);
    });

    testWidgets('with Fat fingers both fit its bar', (tester) async {
      store.fatFingers = true;
      phone(tester);
      await start(tester);
      await tap(tester, key('allRoutines'));
      expect(key('new-routine'), findsOneWidget);
      expect(key('new-session'), findsOneWidget);
      expect(more, findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
