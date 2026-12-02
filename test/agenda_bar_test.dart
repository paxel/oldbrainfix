import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/all_routines_screen.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/routine_editor_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_alarms.dart';

/// The Agenda's bar on a phone 360 points wide (obf-1185): the folder,
/// Ask, All Routines, the month calendar, Quiet today, Running and the
/// Profile picture fit without ⋮; with Fat fingers All Routines and
/// Running go into ⋮, in this order. New Routine and New Session are on
/// All Routines and Reminders.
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

  /// Ask switched on, with a computer of the user's own paired; no
  /// address, so nothing dials out.
  void ask() {
    store
      ..askOn = true
      ..rememberDevice(
        PairedDevice(
          id: 'device:desk',
          name: 'Desk',
          fingerprint: 'ab' * 32,
          host: null,
          port: null,
          lastSync: store.clock(),
        ),
      );
  }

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

  const bar = [
    'browse',
    'ask',
    'allRoutines',
    'monthCalendar',
    'quietToday',
    'running',
    'profile',
  ];

  testWidgets('all seven fit, Ask among them, and no ⋮', (tester) async {
    phone(tester);
    ask();
    await start(tester);
    expect(inOrder(tester, bar), bar);
    expect(more, findsNothing);
    expect(key('newRoutine'), findsNothing);
    expect(key('newSession'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  group('with Fat fingers', () {
    setUp(() => store.fatFingers = true);

    testWidgets('All Routines and Running go into ⋮, in this order; Quiet '
        'today stays on the bar', (tester) async {
      phone(tester);
      await start(tester);
      expect(inOrder(tester, bar), [
        'browse',
        'monthCalendar',
        'quietToday',
        'profile',
      ]);
      await tap(tester, more);
      final routines = tester.getCenter(key('allRoutines'));
      final running = tester.getCenter(key('running'));
      expect(routines.dy, lessThan(running.dy));
      expect(key('quietToday'), findsOneWidget, reason: 'on the bar only');
      await tap(tester, key('allRoutines'));
      expect(find.byType(AllRoutinesScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('with Ask too, Quiet today follows them into ⋮, last before '
        'Running', (tester) async {
      phone(tester);
      ask();
      await start(tester);
      expect(inOrder(tester, bar), [
        'browse',
        'ask',
        'monthCalendar',
        'profile',
      ]);
      await tap(tester, more);
      final ys = [
        for (final name in ['allRoutines', 'quietToday', 'running'])
          tester.getCenter(key(name)).dy,
      ];
      expect(ys, [...ys]..sort());
      expect(tester.takeException(), isNull);
    });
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
      await tap(tester, more);
      await tap(tester, key('allRoutines'));
      expect(key('new-routine'), findsOneWidget);
      expect(key('new-session'), findsOneWidget);
      expect(more, findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
