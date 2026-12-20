import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/areas_screen.dart';
import 'package:oldbrainfix/src/capture_fan.dart';
import 'package:oldbrainfix/src/capture_screen.dart';
import 'package:oldbrainfix/src/dashboard_screen.dart';
import 'package:oldbrainfix/src/finances_screen.dart';
import 'package:oldbrainfix/src/frogs_screen.dart';
import 'package:oldbrainfix/src/grooming_screen.dart';
import 'package:oldbrainfix/src/lock_platform.dart';
import 'package:oldbrainfix/src/persons_screen.dart';
import 'package:oldbrainfix/src/profile.dart';
import 'package:oldbrainfix/src/profile_screen.dart';
import 'package:oldbrainfix/src/routine_editor_screen.dart';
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

  for (final choice in [ThemeChoice.light, ThemeChoice.dark]) {
    testWidgets('shows the brain before "Old Brain Fix" in the top bar, '
        'read only as the name, in the place of "Dashboard" (obf-1308, '
        '${choice.name})', (tester) async {
      store.themeChoice = choice;
      final semantics = tester.ensureSemantics();
      await start(tester);

      final bar = find.byType(AppBar);
      expect(
        Theme.of(tester.element(bar)).brightness,
        choice == ThemeChoice.dark ? Brightness.dark : Brightness.light,
      );
      final brain = find.descendant(
        of: bar,
        matching: find.byKey(const ValueKey('brain')),
      );
      final title = find.descendant(
        of: bar,
        matching: find.text('Old Brain Fix'),
      );
      expect(brain, findsOneWidget);
      expect(title, findsOneWidget);
      final image = tester.widget<Image>(brain);
      expect(image.excludeFromSemantics, isTrue);
      expect((image.image as AssetImage).assetName, 'assets/brain.png');
      final brainBox = tester.getRect(brain);
      final titleBox = tester.getRect(title);
      expect(brainBox.right, lessThanOrEqualTo(titleBox.left));
      expect(brainBox.height, 28);
      expect(brainBox.center.dy, closeTo(titleBox.center.dy, 2));
      expect(
        tester.getSemantics(find.text('Old Brain Fix')),
        isSemantics(label: 'Old Brain Fix', isHeader: true, namesRoute: true),
      );
      expect(find.bySemanticsLabel('Old Brain Fix'), findsOneWidget);
      semantics.dispose();
    });
  }

  testWidgets('the app starts on it, the Agenda and the Areas list one and '
      'two swipes away, and back leads one page back each time', (
    tester,
  ) async {
    await start(tester);
    expect(shows(DashboardScreen), isTrue);
    expect(find.text('Old Brain Fix'), findsOneWidget);
    for (final name in [
      'agenda',
      'areas',
      'people',
      'finances',
      'frogs',
      'grooming',
      'running',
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

  testWidgets('the Profile, with its picture, stands at the right end of '
      'its bar, not among its buttons (obf-1307)', (tester) async {
    await start(tester);
    final bar = find.descendant(
      of: find.byType(DashboardScreen),
      matching: find.byType(AppBar),
    );
    final profile = find.byKey(const ValueKey('profile'));
    expect(find.descendant(of: bar, matching: profile), findsOneWidget);
    expect(
      find.descendant(of: profile, matching: find.byType(OwnProfileAvatar)),
      findsOneWidget,
    );
    expect(find.byType(DashboardButton).evaluate(), isNotEmpty);
    expect(
      find.ancestor(of: profile, matching: find.byType(DashboardButton)),
      findsNothing,
    );
    expect(
      tester.getRect(profile).right,
      closeTo(tester.getRect(bar).right, 4),
    );
    await tap(tester, profile);
    expect(find.byType(ProfileScreen), findsOneWidget);
  });

  testWidgets('the Agenda\'s back, left of its title, leads to the '
      'Dashboard (obf-1311)', (tester) async {
    await start(tester);
    await tap(tester, button('agenda'));
    expect(shows(AgendaScreen), isTrue);
    final bar = find.descendant(
      of: find.byType(AgendaScreen),
      matching: find.byType(AppBar),
    );
    final back = find.descendant(of: bar, matching: find.byType(BackButton));
    expect(back, findsOneWidget);
    final title = find.descendant(of: bar, matching: find.text('Agenda'));
    expect(tester.getRect(back).right, lessThan(tester.getRect(title).left));
    expect(
      tester.getRect(back).center.dy,
      closeTo(tester.getRect(title).center.dy, 1),
    );
    await tap(tester, back);
    expect(shows(DashboardScreen), isTrue);
    expect(shows(AgendaScreen), isFalse);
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
      'Frogs, the Settings, the Categories and the Profile', (tester) async {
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

    // The Frogs (obf-1313), as the Areas list's frog opens them.
    await tap(tester, button('frogs'));
    expect(find.byType(FrogsScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(shows(DashboardScreen), isTrue);

    await tap(tester, button('settings'));
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(
      tester.widget<SettingsScreen>(find.byType(SettingsScreen)).page,
      isNull,
      reason: 'their first page',
    );
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tap(tester, button('finances'));
    expect(find.byType(FinancesScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tap(tester, find.byKey(const ValueKey('profile')));
    expect(find.byType(ProfileScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(shows(DashboardScreen), isTrue);
  });

  testWidgets('Logins, Tallies, Shopping Lists and Checklists count their '
      'Notes and open the search with their Kind filter typed in '
      '(obf-1299)', (tester) async {
    final notes = Notes(store);
    final bank = notes.capture('Bank').id;
    Logins(store).make(bank);
    final mail = notes.capture('Mail').id;
    Logins(store).make(mail);
    final gym = notes.capture('Gym').id;
    Tallies(store).addField(gym, name: 'Reps', unit: 'reps');
    final trip = notes.capture('Trip\nSocks').id;
    Checklists(store).make(trip);
    notes.capture('Bank holiday');
    await start(tester);
    for (final name in ['login', 'tally', 'shoppingList', 'checklist']) {
      expect(button('kind-$name'), findsOneWidget, reason: name);
    }
    expect(find.text('2 Logins'), findsOneWidget);
    expect(find.text('1 Tally'), findsOneWidget);
    expect(find.text('1 Checklist'), findsOneWidget);
    expect(find.textContaining('Shopping List'), findsOneWidget);
    // As many as the search lists.
    expect(Search(store).notes('+kind:login'), hasLength(2));

    await tap(tester, button('kind-login'));
    expect(shows(AreasScreen), isTrue);
    expect(
      tester.widget<AreasScreen>(find.byType(AreasScreen)).query,
      '+kind:login',
    );
    expect(find.text('Mail'), findsOneWidget);
    expect(find.text('Bank'), findsOneWidget);
    expect(find.text('Gym'), findsNothing);
    expect(find.text('Bank holiday'), findsNothing);

    // With a word, the Logins holding it.
    await tester.enterText(
      find.widgetWithText(TextField, '+kind:login'),
      '+kind:login bank',
    );
    await tester.pumpAndSettle(const Duration(seconds: 1));
    // Its name, and the place found marked under it: the word alone.
    expect(find.text('Bank'), findsWidgets);
    expect(find.text('Mail'), findsNothing);
    expect(find.text('Bank holiday'), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(shows(DashboardScreen), isTrue);
    await tap(tester, button('kind-tally'));
    expect(find.text('Gym'), findsOneWidget);
    expect(find.text('Mail'), findsNothing);
  });

  testWidgets('in German the search keeps or leaves out the Notes of an '
      'Area named as shown, beside the Kind filter typed in (obf-1360)', (
    tester,
  ) async {
    tester.platformDispatcher.localesTestValue = const [Locale('de')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    final places = Places(store)..plantStarterSet({'household', 'car'});
    String area(String slug) => Places.starterId(PlaceKeys.typeArea, slug);
    final notes = Notes(store);
    final home = notes.capture('Router', place: area('household')).id;
    Logins(store).make(home);
    final garage = notes.capture('Garage', place: area('car')).id;
    Logins(store).make(garage);
    expect(places.areas(), hasLength(2));
    await start(tester);
    await tap(tester, button('kind-login'));
    expect(
      tester.widget<AreasScreen>(find.byType(AreasScreen)).query,
      '+art:zugang',
    );
    expect(find.text('Router'), findsOneWidget);
    expect(find.text('Garage'), findsOneWidget);

    var typed = '+art:zugang';
    Future<void> search(String query) async {
      await tester.enterText(find.widgetWithText(TextField, typed), query);
      typed = query;
      await tester.pumpAndSettle(const Duration(seconds: 1));
    }

    // The name shown and the one stored alike.
    for (final query in [
      '+art:zugang +bereich:Haushalt',
      '+kind:login +area:household',
    ]) {
      await search(query);
      expect(find.text('Router'), findsOneWidget, reason: query);
      expect(find.text('Garage'), findsNothing, reason: query);
    }
    await search('+art:zugang -bereich:haushalt');
    expect(find.text('Router'), findsNothing);
    expect(find.text('Garage'), findsOneWidget);
    // Without its sign, the filter word is text.
    await search('art:zugang');
    expect(find.text('Router'), findsNothing);
    expect(find.text('Garage'), findsNothing);
  });

  group('a Kind button while a locked Area holding its Notes is closed '
      '(obf-1299)', () {
    setUp(() {
      final notes = Notes(store);
      final vault = Places(store).addArea('Passwords');
      final hidden = notes.capture('Hidden', place: vault.id).id;
      Logins(store).make(hidden);
      final open = notes.capture('Open').id;
      Logins(store).make(open);
      store
        ..setPin('2468', iterations: 10)
        ..setAreaLocked(vault.id, true);
    });

    Future<void> startLocked(WidgetTester tester) async {
      await tester.pumpWidget(
        OldBrainFixApp(
          store: store,
          alarms: FakeAlarms(),
          lock: const NoBiometrics(),
          startOnDashboard: true,
        ),
      );
      await tester.pumpAndSettle();
      // The locked one is counted.
      expect(find.text('2 Logins'), findsOneWidget);
      await tap(tester, button('kind-login'));
      expect(find.byKey(const ValueKey('pinField')), findsOneWidget);
    }

    testWidgets('asks first; given, the search lists it too, and it stays '
        'open back on the Dashboard', (tester) async {
      await startLocked(tester);
      await tester.enterText(find.byKey(const ValueKey('pinField')), '2468');
      await tap(tester, find.text('Unlock').last);
      expect(shows(AreasScreen), isTrue);
      expect(find.text('Hidden'), findsOneWidget);
      expect(find.text('Open'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(shows(DashboardScreen), isTrue);
      // Open still: no second ask.
      await tap(tester, button('kind-login'));
      expect(find.byKey(const ValueKey('pinField')), findsNothing);
      expect(find.text('Hidden'), findsOneWidget);
    });

    testWidgets('refused, the search lists those of the open Areas', (
      tester,
    ) async {
      await startLocked(tester);
      await tap(tester, find.text('Cancel'));
      expect(shows(AreasScreen), isTrue);
      expect(find.text('Open'), findsOneWidget);
      expect(find.text('Hidden'), findsNothing);
    });
  });

  testWidgets('a Kind button without Notes in a closed locked Area opens '
      'at once, asking nothing (obf-1299)', (tester) async {
    final notes = Notes(store);
    final vault = Places(store).addArea('Passwords');
    notes.capture('Diary', place: vault.id);
    final open = notes.capture('Open').id;
    Logins(store).make(open);
    store
      ..setPin('2468', iterations: 10)
      ..setAreaLocked(vault.id, true);
    await tester.pumpWidget(
      OldBrainFixApp(
        store: store,
        alarms: FakeAlarms(),
        lock: const NoBiometrics(),
        startOnDashboard: true,
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, button('kind-login'));
    expect(find.byKey(const ValueKey('pinField')), findsNothing);
    expect(shows(AreasScreen), isTrue);
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('People opens the People page (obf-1280), with or without an '
      'Area for people', (tester) async {
    await start(tester);
    await tap(tester, button('people'));
    expect(shows(PersonsScreen), isTrue);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(shows(DashboardScreen), isTrue);

    PersonNotes(store).makePeopleArea('People');
    await tap(tester, button('people'));
    expect(shows(PersonsScreen), isTrue);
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

  group('the Quick section (obf-1277)', () {
    Finder quick(String way) => find.byKey(ValueKey('dashboard-quick-$way'));

    testWidgets('has Text, Editor and Reminder on top, the Favourites '
        'and the navigation buttons under them; the Agenda\'s "+" captures '
        'nothing (obf-1304)', (tester) async {
      await start(tester);
      for (final way in ['text', 'editor', 'reminder']) {
        expect(quick(way), findsOneWidget, reason: way);
      }
      final favourites = find.byKey(const ValueKey('dashboard-favourites'));
      expect(
        tester.getTopLeft(favourites).dy,
        greaterThan(tester.getBottomLeft(quick('reminder')).dy),
      );
      expect(
        tester.getTopLeft(button('agenda')).dy,
        greaterThan(tester.getBottomLeft(favourites).dy),
      );
      await tap(tester, button('agenda'));
      expect(find.byType(CapturePlus), findsNothing);
      expect(
        find.descendant(
          of: find.byType(AgendaScreen),
          matching: find.byKey(const ValueKey('agenda-plus')),
        ),
        findsOneWidget,
      );
    });

    testWidgets('its heading sits as close under the bar with a status bar '
        'as without one: the bar took its height (obf-1309)', (tester) async {
      Future<double> gap(double status) async {
        tester.view
          ..physicalSize = const Size(1080, 2340)
          ..devicePixelRatio = 3
          ..padding = FakeViewPadding(top: status * 3)
          ..viewPadding = FakeViewPadding(top: status * 3);
        await start(tester);
        final bar = find.descendant(
          of: find.byType(DashboardScreen),
          matching: find.byType(AppBar),
        );
        final gap =
            tester.getTopLeft(find.text('Quick')).dy -
            tester.getBottomLeft(bar).dy;
        await tester.pumpWidget(const SizedBox());
        return gap;
      }

      addTearDown(tester.view.reset);
      final without = await gap(0);
      expect(without, 16, reason: "the list's 8 and the heading's 8");
      expect(await gap(24), without);
    });

    testWidgets('Text shows on the first screen of a small phone, '
        'without a scroll (obf-1299)', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await start(tester);
      final text = quick('text');
      expect(text.hitTestable(), findsOneWidget);
      expect(tester.getBottomLeft(text).dy, lessThanOrEqualTo(800));
    });

    testWidgets('Text captures in one tap, and the Note shows on top of '
        'the Agenda', (tester) async {
      await start(tester);
      await tap(tester, quick('text'));
      expect(find.byType(CaptureScreen), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'nees mor sauce');
      await tap(tester, find.byKey(const ValueKey('nudge60')));
      expect(Notes(store).all().single.text, 'nees mor sauce');
      expect(shows(AgendaScreen), isTrue);
      expect(find.text('nees mor sauce'), findsOneWidget);
    });

    testWidgets('Editor opens an empty Note in the editor; left empty, '
        'it makes nothing', (tester) async {
      await start(tester);
      await tap(tester, quick('editor'));
      expect(Notes(store).all().single.text, '');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(Notes(store).all(), isEmpty);
      expect(shows(DashboardScreen), isTrue);
    });

    testWidgets('Reminder opens the editor of a new Reminder at once', (
      tester,
    ) async {
      await start(tester);
      await tap(tester, quick('reminder'));
      expect(find.byType(RoutineEditorScreen), findsOneWidget);
      expect(find.text('New Reminder'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'call the plumber');
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(RoutineEditorScreen), findsNothing);
      final reminder = Routines(store).all().single;
      expect(reminder.isReminder, isTrue);
      expect(Notes(store).all().single.text, 'call the plumber');
      expect(shows(DashboardScreen), isTrue);
    });
  });
}
