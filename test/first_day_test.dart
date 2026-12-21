import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/dates.dart';
import 'package:oldbrainfix/src/settings_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_alarms.dart';
import 'open_settings.dart';

/// The first day of the week of the person (obf-1376).
void main() {
  late Store store;

  setUp(() {
    store = Store.inMemory()
      ..starterSetOffered = true
      ..alarmSetupDone = true;
  });
  tearDown(() {
    shownFirstDay = FirstDay.region;
    store.close();
  });

  /// The app on Settings ▸ Look, the phone in [region].
  Future<void> openLook(WidgetTester tester, String region) async {
    tester.platformDispatcher.localeTestValue = Locale('en', region);
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    await tester.pumpWidget(OldBrainFixApp(store: store, alarms: FakeAlarms()));
    await tester.pumpAndSettle();
    await openSettingsPage(tester, SettingsPage.look);
    await tester.ensureVisible(find.byKey(const ValueKey('firstDay')));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('Settings ▸ Look chooses it for the person, and the app '
      'counts weeks from it', (tester) async {
    await openLook(tester, 'DE');
    expect(find.text('First day of the week'), findsOneWidget);
    // The region's day is named: Monday in Germany.
    expect(find.text("As the phone's region: Monday"), findsOneWidget);

    await tap(tester, find.byKey(const ValueKey('firstDay-saturday')));
    expect(store.firstDay, FirstDay.saturday);
    expect(shownFirstDay, FirstDay.saturday);
    expect(
      store.current(PersonSettingKeys.entity, PersonSettingKeys.firstDay),
      'saturday',
    );

    // Back to the region, the person's choice is cleared.
    await tap(tester, find.byKey(const ValueKey('firstDay-region')));
    expect(store.firstDay, FirstDay.region);
    expect(shownFirstDay, FirstDay.region);
    expect(
      store.current(PersonSettingKeys.entity, PersonSettingKeys.firstDay),
      isNull,
    );
  });

  testWidgets("the region option names the region's first day", (tester) async {
    await openLook(tester, 'US');
    expect(find.text("As the phone's region: Sunday"), findsOneWidget);
  });

  testWidgets('the week starts as chosen, else as the region', (tester) async {
    tester.platformDispatcher.localeTestValue = const Locale('en', 'DE');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    expect(weekStartOf(context), DateTime.monday);
    shownFirstDay = FirstDay.saturday;
    expect(weekStartOf(context), DateTime.saturday);
    shownFirstDay = FirstDay.sunday;
    expect(weekStartOf(context), DateTime.sunday);
  });
}
