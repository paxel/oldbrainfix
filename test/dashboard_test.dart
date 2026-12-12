import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/areas_screen.dart';
import 'package:oldbrainfix/src/dashboard_screen.dart';
import 'package:oldbrainfix/src/grooming_screen.dart';
import 'package:oldbrainfix/src/profile_screen.dart';
import 'package:oldbrainfix/src/settings_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_alarms.dart';

/// The Dashboard (obf-1276): the start page, one swipe left of the
/// Agenda, with a button for every place and their counts.
void main() {
  setUpAll(initializeDateFormatting);

  late Store store;
  var now = DateTime(2026, 12, 11, 9);

  setUp(() {
    now = DateTime(2026, 12, 11, 9);
    store = Store.inMemory(clock: () => now)
      ..starterSetOffered = true
      ..alarmSetupDone = true;
  });
  tearDown(() => store.close());

  Future<void> start(WidgetTester tester) async {
    await tester.pumpWidget(
      OldBrainFixApp(
        store: store,
        alarms: FakeAlarms(),
        startOnDashboard: true,
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder button(String name) => find.byKey(ValueKey('dashboard-$name'));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  bool shows(Type page) =>
      find.byType(page).hitTestable().evaluate().isNotEmpty;

  testWidgets('the app starts on it, the Agenda and the Areas list one and '
      'two swipes away, and back leads one page back each time', (
    tester,
  ) async {
    await start(tester);
    expect(shows(DashboardScreen), isTrue);
    expect(find.text('Dashboard'), findsOneWidget);
    for (final name in [
      'agenda',
      'areas',
      'people',
      'finances',
      'grooming',
      'settings',
    ]) {
      expect(button(name), findsOneWidget, reason: name);
    }
    expect(find.byKey(const ValueKey('profile')), findsOneWidget);

    final pages = find.byKey(const ValueKey('homePages'));
    await tester.fling(pages, const Offset(-600, 0), 2000);
    await tester.pumpAndSettle();
    expect(shows(AgendaScreen), isTrue);
    await tester.fling(pages, const Offset(-600, 0), 2000);
    await tester.pumpAndSettle();
    expect(shows(AreasScreen), isTrue);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(shows(AgendaScreen), isTrue);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(shows(DashboardScreen), isTrue);
  });

  testWidgets('the Agenda\'s bar has neither the Profile nor Ask', (
    tester,
  ) async {
    store.askOn = true;
    await start(tester);
    await tap(tester, button('agenda'));
    expect(shows(AgendaScreen), isTrue);
    final bar = find.descendant(
      of: find.byType(AgendaScreen),
      matching: find.byType(AppBar),
    );
    for (final key in ['profile', 'ask']) {
      expect(
        find.descendant(of: bar, matching: find.byKey(ValueKey(key))),
        findsNothing,
        reason: key,
      );
    }
  });

  testWidgets('the counts say what is due today, Unsorted, the People and '
      'the Accounts, and none while there is none', (tester) async {
    await start(tester);
    expect(find.textContaining('due today'), findsNothing);
    expect(find.textContaining('Unsorted'), findsNothing);

    final notes = Notes(store);
    notes.capture('Call the bank');
    notes.capture('Buy stamps');
    final water = notes.capture('Water the plants').id;
    Routines(store).spawn(
      water,
      Schedule(
        start: Day(2026, 12, 1),
        times: [ClockTime(18, 0)],
        rule: Recurrence.parse('FREQ=DAILY'),
      ),
    );
    final anna = notes.capture('Anna').id;
    PersonNotes(store).make(anna);
    final giro = notes.capture('Giro').id;
    AccountNotes(store).make(giro, 'EUR');
    await tester.pumpAndSettle();

    expect(find.text('1 due today'), findsOneWidget);
    // Only the first two are left Unsorted: the others have a Routine
    // or a kind.
    final unsorted = Notes(store).unsortedCount();
    expect(find.text('$unsorted Unsorted'), findsOneWidget);
    expect(find.text('1 Person'), findsOneWidget);
    expect(find.text('1 Account'), findsOneWidget);
  });

  testWidgets('its buttons open the Agenda, the Areas list, Grooming, the '
      'Settings, the Categories and the Profile', (tester) async {
    await start(tester);
    await tap(tester, button('areas'));
    expect(shows(AreasScreen), isTrue);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(shows(DashboardScreen), isTrue);

    await tap(tester, button('grooming'));
    expect(find.byType(GroomingScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tap(tester, button('settings'));
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(
      tester.widget<SettingsScreen>(find.byType(SettingsScreen)).page,
      isNull,
      reason: 'their first page',
    );
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Until Finances have a page of their own.
    await tap(tester, button('finances'));
    final settings = tester.widget<SettingsScreen>(find.byType(SettingsScreen));
    expect(settings.page, SettingsPage.other);
    expect(settings.section, 'categories');
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tap(tester, find.byKey(const ValueKey('profile')));
    expect(find.byType(ProfileScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(shows(DashboardScreen), isTrue);
  });

  testWidgets('People opens the Area for people, and the Areas list while '
      'there is none', (tester) async {
    await start(tester);
    await tap(tester, button('people'));
    expect(shows(AreasScreen), isTrue);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    final area = PersonNotes(store).makePeopleArea('People');
    await tap(tester, button('people'));
    final opened = tester.widget<AreaScreen>(find.byType(AreaScreen));
    expect(opened.areaId, area.id);
  });

  testWidgets('Ask shows only while it is switched on', (tester) async {
    await start(tester);
    expect(find.byKey(const ValueKey('ask')), findsNothing);
    store.askOn = true;
    // Read again with the counts, as the log changes.
    Notes(store).capture('Something');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ask')), findsOneWidget);
  });
}
