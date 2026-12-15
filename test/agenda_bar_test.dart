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

/// The Agenda's bar on a phone 360 points wide (obf-1185, obf-1304):
/// All Routines, the month calendar and Quiet today, without ⋮, also
/// with Fat fingers; the folder, Ask, the Profile and Running left it.
/// Its "+" fans out New Reminder, New Routine and New Session (only in
/// Advanced), and the row of buttons over the rows is gone (obf-1304).
/// New Routine and New Session are on All Routines and Reminders too.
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

  const bar = ['allRoutines', 'monthCalendar', 'quietToday'];

  /// What shows inside the Agenda's top bar, of [names].
  List<String> onBar(List<String> names) => [
    for (final name in names)
      if (find
          .descendant(of: find.byType(AppBar), matching: key(name))
          .evaluate()
          .isNotEmpty)
        name,
  ];

  /// What "+" fans out, nearest the button first.
  const fan = [
    'agenda-new-reminder',
    'agenda-new-routine',
    'agenda-new-session',
  ];

  /// Opens the fan of the Agenda's "+".
  Future<void> openFan(WidgetTester tester) => tap(tester, key('agenda-plus'));

  testWidgets('the bar holds All Routines, the month calendar and Quiet '
      'today, no ⋮; the folder, Ask, the Profile and Running left it', (
    tester,
  ) async {
    phone(tester);
    ask();
    await start(tester);
    expect(inOrder(tester, bar), bar);
    expect(onBar([...bar, ...fan, 'browse', 'ask', 'profile', 'running']), bar);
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

  group('"+" and Quiet today (obf-1304)', () {
    testWidgets('no row of buttons over the rows; "+" floats and fans out '
        'New Reminder, New Routine and New Session, nearest first, and '
        'nothing that captures', (tester) async {
      phone(tester);
      store.advanced = true;
      await start(tester);
      expect(key('agendaButtons'), findsNothing);
      for (final name in fan) {
        expect(key(name), findsNothing, reason: name);
      }
      final plus = tester.getRect(key('agenda-plus'));
      await openFan(tester);
      // Upward from the button, the first nearest it.
      var below = plus.top;
      for (final name in fan) {
        final at = tester.getRect(key(name));
        expect(at.bottom, lessThanOrEqualTo(below), reason: name);
        expect(at.right, closeTo(plus.right, 0.5), reason: name);
        below = at.top;
      }
      expect(key('agendaFanClose'), findsOneWidget);
      for (final capture in ['addFan-note', 'captureFan-text']) {
        expect(key(capture), findsNothing, reason: capture);
      }
      // A second tap on the button closes it.
      await tap(tester, key('agendaFanClose'));
      for (final name in fan) {
        expect(key(name), findsNothing, reason: name);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('New Session only in Advanced', (tester) async {
      phone(tester);
      store.advanced = false;
      await start(tester);
      await openFan(tester);
      expect(key('agenda-new-reminder'), findsOneWidget);
      expect(key('agenda-new-routine'), findsOneWidget);
      expect(key('agenda-new-session'), findsNothing);
    });

    testWidgets('New Reminder makes a Reminder', (tester) async {
      phone(tester);
      await start(tester);
      await openFan(tester);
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
      await openFan(tester);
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
      await openFan(tester);
      await tap(tester, key('agenda-new-session'));
      expect(find.byType(RoutineEditorScreen), findsOneWidget);
      expect(find.text('New Session'), findsOneWidget);
    });

    testWidgets('Quiet today in the bar makes today quiet and reads End '
        'quiet day while it is, which ends it', (tester) async {
      phone(tester);
      await start(tester);
      expect(find.byTooltip('Quiet today'), findsOneWidget);
      await tap(tester, key('quietToday'));
      expect(store.quietUntil(deviceWallClock), isNotNull);
      expect(key('quietDayLine'), findsOneWidget);
      expect(onBar(bar), bar);
      expect(find.byTooltip('Quiet today'), findsNothing);
      expect(find.byTooltip('End quiet day'), findsOneWidget);

      await tap(tester, key('quietToday'));
      expect(store.quietUntil(deviceWallClock), isNull);
      expect(key('quietDayLine'), findsNothing);
      expect(find.byTooltip('Quiet today'), findsOneWidget);
    });

    testWidgets("End on the quiet day's line still ends it, and the bar "
        'offers Quiet today again', (tester) async {
      phone(tester);
      await start(tester);
      await tap(tester, key('quietToday'));
      await tap(tester, key('quietDayEnd'));
      expect(store.quietUntil(deviceWallClock), isNull);
      expect(find.byTooltip('Quiet today'), findsOneWidget);
    });

    for (final fat in [false, true]) {
      testWidgets('the bar and the fan fit in German'
          '${fat ? ', with Fat fingers' : ''}', (tester) async {
        tester.platformDispatcher.localesTestValue = const [Locale('de')];
        addTearDown(tester.platformDispatcher.clearLocalesTestValue);
        store
          ..advanced = true
          ..fatFingers = fat;
        phone(tester);
        await start(tester);
        expect(onBar(bar), bar);
        expect(more, findsNothing);
        await openFan(tester);
        for (final name in fan) {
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
