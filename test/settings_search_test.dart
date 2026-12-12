import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/l10n/app_localizations_de.dart';
import 'package:oldbrainfix/l10n/app_localizations_en.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/areas_screen.dart';
import 'package:oldbrainfix/src/settings_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_alarms.dart';
import 'fake_import.dart';
import 'open_settings.dart';

/// The search field on top of Settings (#282): it finds the matching
/// settings, by their labels and detail lines in any case, of every
/// group, as hits in place of the groups' rows, each with where it is, a
/// tap opening its group's page there (obf-1284); a matching heading
/// finds its section whole, and a search that finds nothing says so.
void main() {
  late Store store;

  setUp(() {
    store = Store.inMemory()
      ..starterSetOffered = true
      ..alarmSetupDone = true;
  });
  tearDown(() => store.close());

  final en = AppLocalizationsEn();
  final field = find.descendant(
    of: find.byKey(const ValueKey('settingsSearch')),
    matching: find.byType(TextField),
  );
  final nothing = find.byKey(const ValueKey('settingsSearchNothing'));

  Future<void> start(WidgetTester tester) async {
    await tester.pumpWidget(OldBrainFixApp(store: store, alarms: FakeAlarms()));
    await tester.pumpAndSettle();
    await openDeviceSettings(tester);
  }

  Future<void> search(WidgetTester tester, String text) async {
    await tester.enterText(field, text);
    await tester.pumpAndSettle();
  }

  /// Whether [text] is on the page, scrolled out of view or not.
  Finder shown(String text) => find.text(text, skipOffstage: false);
  Finder keyed(String key) => find.byKey(ValueKey(key), skipOffstage: false);

  /// The hit [label] with where it is, [where], under it (obf-1284).
  Finder hit(String label, String where) => find.ancestor(
    of: find.text(where),
    matching: find.widgetWithText(ListTile, label),
  );

  testWidgets('sits at the top, above a row per group, and finds nothing '
      'while empty', (tester) async {
    await start(tester);

    expect(field, findsOneWidget);
    expect(
      tester.getRect(field).bottom,
      lessThan(tester.getRect(shown(en.settingsIntro)).top),
    );
    expect(
      tester.widget<TextField>(field).decoration?.hintText,
      'Search Settings',
    );
    for (final page in SettingsPage.values) {
      expect(settingsPageRow(page), findsOneWidget);
    }
    // No setting itself on the first page.
    expect(keyed('fatFingers'), findsNothing);
    expect(nothing, findsNothing);
  });

  testWidgets('shows only the matching row as a hit, where it is, in any '
      'case', (tester) async {
    await start(tester);
    await search(tester, 'AREA locks');

    expect(hit(en.areaLocksTitle, en.settingsPrivacy), findsOneWidget);
    expect(shown(en.appLock), findsNothing);
    expect(shown(en.relockAfter), findsNothing);
    // The hit, not the setting, and no group's row.
    expect(keyed('areaLocks'), findsNothing);
    for (final page in SettingsPage.values) {
      expect(settingsPageRow(page), findsNothing);
    }
    expect(shown(en.settingsIntro), findsNothing);
    expect(nothing, findsNothing);
  });

  testWidgets('finds a row by its detail line and by its options', (
    tester,
  ) async {
    await start(tester);
    // "Fat fingers" by its detail line alone.
    await search(tester, "system's font size");
    expect(hit(en.fatFingers, en.settingsLook), findsOneWidget);
    final theme = [en.themeSystem, en.themeLight, en.themeDark].join(' · ');
    expect(shown(theme), findsNothing);

    // The theme by its options, named by them.
    await search(tester, en.themeDark.toLowerCase());
    expect(hit(theme, en.settingsLook), findsOneWidget);
    expect(shown(en.fatFingers), findsNothing);

    // "Default on this phone" by "ignored alarm rings again".
    await search(tester, 'ignored alarm');
    expect(
      hit(en.renagDevice, '${en.settingsPageAgenda} ▸ ${en.settingsAlarms}'),
      findsOneWidget,
    );
    expect(shown(en.allDayFrom), findsNothing);
  });

  testWidgets('a matching heading finds its section whole', (tester) async {
    await start(tester);
    await search(tester, 'nudges');

    final nudges = '${en.settingsPageAgenda} ▸ ${en.settingsNudges}';
    expect(hit(en.nudgeRepeat, nudges), findsOneWidget);
    expect(hit(en.quietHours, nudges), findsOneWidget);
    expect(hit(en.nudgeSettingsExplain, nudges), findsOneWidget);
    // Of Alarms only Notifications on this phone, which names Nudges
    // (obf-1261).
    expect(shown(en.notificationsHere), findsOneWidget);
    expect(shown(en.renagDevice), findsNothing);
  });

  testWidgets('Simple and Advanced sit under Complexity, found by it', (
    tester,
  ) async {
    await start(tester);
    // obf-1086: the section was "What Old Brain Fix offers".
    await search(tester, 'complexity');

    expect(
      hit('Complexity', '${en.settingsPageHelp} ▸ Complexity'),
      findsOneWidget,
    );
    expect(shown(en.nudgeRepeat), findsNothing);
    expect(AppLocalizationsDe().features, 'Komplexität');
  });

  testWidgets('a row this Device does not show finds nothing, and says so', (
    tester,
  ) async {
    await start(tester);
    // Without a PIN there is no Change PIN, nor biometrics, whose detail
    // line this is.
    expect(en.biometricsDetail, 'The PIN always works as well.');
    await search(tester, 'always works');

    expect(shown(en.settingsPrivacy), findsNothing);
    expect(nothing, findsOneWidget);
    expect(
      tester.widget<Text>(nothing).data,
      'No setting matches “always works”.',
    );

    // With a PIN, Change PIN is the only hit of Privacy.
    store.setPin('2468', iterations: 1);
    // Back to the Profile page, and Settings again.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('deviceSettings')));
    await tester.pumpAndSettle();
    await search(tester, 'change pin');
    expect(hit(en.pinChange, en.settingsPrivacy), findsOneWidget);
    expect(shown(en.appLock), findsNothing);
    expect(nothing, findsNothing);
  });

  testWidgets('Quiet Hours\' times are found with them, once switched on', (
    tester,
  ) async {
    store.quietHoursOn = true;
    await start(tester);
    await search(tester, 'quiet hours');

    expect(shown(en.quietHours), findsOneWidget);
    expect(shown(en.quietFrom), findsOneWidget);
    expect(shown(en.quietUntil), findsOneWidget);
    expect(shown(en.nudgeRepeat), findsNothing);
  });

  testWidgets('a hit opens its group\'s page at its section, and back the '
      'search is still there (obf-1284)', (tester) async {
    await start(tester);
    await search(tester, 'streaks');
    final found = hit(
      en.showStreaks,
      '${en.settingsPrivacy} ▸ ${en.settingsHistory}',
    );
    expect(found, findsOneWidget);

    await tester.tap(found);
    await tester.pumpAndSettle();
    final page = tester.widget<SettingsScreen>(find.byType(SettingsScreen));
    expect(page.page, SettingsPage.privacy);
    expect(page.section, 'history');
    expect(find.byKey(const ValueKey('streaks')).hitTestable(), findsOneWidget);
    // Its page has no search of its own.
    expect(field, findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller?.text, 'streaks');
    expect(found, findsOneWidget);
  });

  testWidgets('a hit far down its page scrolls it into view', (tester) async {
    await start(tester);
    // Typing is the last of Capture's long page.
    await search(tester, 'two rows');
    final found = find.widgetWithText(ListTile, en.twoRowEditor).first;
    await tester.tap(found);
    await tester.pumpAndSettle();
    expect(
      tester.widget<SettingsScreen>(find.byType(SettingsScreen)).page,
      SettingsPage.capture,
    );
    expect(
      find.widgetWithText(SettingsHeading, en.settingsTyping).hitTestable(),
      findsOneWidget,
    );
  });

  testWidgets('finds no Code languages, Calendar or Ask\'s provider, which '
      'left for their features (obf-1285)', (tester) async {
    await start(tester);
    for (final query in ['code languages', 'add grammar', 'api key']) {
      await search(tester, query);
      expect(nothing, findsOneWidget, reason: query);
    }
    expect(find.byKey(const ValueKey('calendarPage')), findsNothing);
    expect(find.byKey(const ValueKey('ask-provider')), findsNothing);
  });

  testWidgets('finds no Categories or Payee rules, which left for the '
      'Finances page (obf-1283)', (tester) async {
    await start(tester);
    for (final query in ['categories', 'payee rules']) {
      await search(tester, query);
      expect(
        find.widgetWithText(ListTile, en.settingsCategories),
        findsNothing,
      );
      expect(find.widgetWithText(ListTile, en.payeeRulesHeading), findsNothing);
      expect(find.widgetWithText(ListTile, en.categoryAdd), findsNothing);
    }
  });

  testWidgets('finds nothing, says so, and shows the groups again once '
      'cleared', (tester) async {
    await start(tester);
    await search(tester, 'xyzzy');

    expect(nothing, findsOneWidget);
    expect(settingsPageRow(SettingsPage.look), findsNothing);
    expect(shown(en.feedbackTitle), findsNothing);

    await tester.tap(find.byTooltip(en.clearSearch));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller?.text, isEmpty);
    expect(nothing, findsNothing);
    expect(shown(en.settingsIntro), findsOneWidget);
    for (final page in SettingsPage.values) {
      expect(settingsPageRow(page), findsOneWidget);
    }
  });

  testWidgets('finds no About, which is behind the Profile picture', (
    tester,
  ) async {
    await start(tester);
    final about = find.descendant(
      of: find.byType(SettingsScreen),
      matching: shown(en.aboutTitle),
    );
    expect(about, findsNothing);
    await search(tester, 'about old brain fix');
    expect(nothing, findsOneWidget);
    expect(about, findsNothing);
  });

  testWidgets('speaks German and finds the German words', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('de')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    final de = AppLocalizationsDe();
    await start(tester);

    expect(
      tester.widget<TextField>(field).decoration?.hintText,
      de.settingsSearchHint,
    );
    await search(tester, 'ruhezeit');
    expect(
      hit(de.quietHours, '${de.settingsPageAgenda} ▸ ${de.settingsNudges}'),
      findsOneWidget,
    );
    expect(shown(de.nudgeRepeat), findsNothing);
    // From when all-day items ring, whose detail line names it.
    expect(shown(de.allDayFrom), findsOneWidget);
    expect(shown(de.renagDevice), findsNothing);

    await search(tester, 'dunkel');
    expect(
      hit(
        [de.themeSystem, de.themeLight, de.themeDark].join(' · '),
        de.settingsLook,
      ),
      findsOneWidget,
    );

    await search(tester, 'Wecker klingelt');
    expect(nothing, findsOneWidget);
    expect(
      tester.widget<Text>(nothing).data,
      'Keine Einstellung passt zu „Wecker klingelt“.',
    );
  });

  testWidgets('a search for the Imports shows a line that leads to the Areas '
      'list, whose ⋮ holds them (obf-1096)', (tester) async {
    await tester.pumpWidget(
      OldBrainFixApp(
        store: store,
        alarms: FakeAlarms(),
        folders: FakeImportFolders(),
      ),
    );
    await tester.pumpAndSettle();
    await openDeviceSettings(tester);
    final line = keyed('settingsImportMoved');
    // No section of its own, and the line only while searching.
    expect(shown(en.settingsImport), findsNothing);
    expect(keyed('importFolder'), findsNothing);
    expect(line, findsNothing);

    for (final query in ['import', 'Google Keep']) {
      await search(tester, query);
      expect(line, findsOneWidget);
      expect(shown("Import… is in the Areas list's ⋮"), findsOneWidget);
      expect(nothing, findsNothing);
    }
    for (final query in ['dark', 'areas list']) {
      await search(tester, query);
      expect(line, findsNothing);
    }

    await search(tester, 'import');
    await tester.tap(line);
    await tester.pumpAndSettle();
    expect(find.byType(AreasScreen), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('areas-more')).last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('areas-import')), findsOneWidget);
  });

  testWidgets('says nothing of the Imports where none can be made', (
    tester,
  ) async {
    await start(tester);
    await search(tester, 'import');
    expect(keyed('settingsImportMoved'), findsNothing);
    expect(nothing, findsOneWidget);
  });
}
