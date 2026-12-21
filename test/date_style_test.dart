import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/dates.dart';
import 'package:oldbrainfix/src/settings_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_alarms.dart';
import 'open_settings.dart';

/// The date format of the person (obf-1328), the region's by default
/// (obf-1377).
void main() {
  final day = DateTime(2026, 12, 15);
  final march = DateTime(2026, 3, 2);

  setUpAll(() => initializeDateFormatting());
  tearDown(() {
    shownDateStyle = DateStyle.region;
    shownRegionDateStyle = null;
  });

  test('each style writes the date in its order; the language as before', () {
    expect(numericDate('de').format(day), '15.12.2026');
    expect(numericDate('en').format(day), '12/15/2026');
    shownDateStyle = DateStyle.yearMonthDay;
    expect(numericDate('de').format(day), '2026-12-15');
    shownDateStyle = DateStyle.dayMonthYear;
    expect(numericDate('en').format(day), '15.12.2026');
    shownDateStyle = DateStyle.monthDayYear;
    expect(numericDate('de').format(day), '12/15/2026');
    expect(numericDateWithDay('en').format(day), 'Tue, 12/15/2026');
  });

  test('as the region, its order where the language writes another', () {
    // English in Berlin writes as Germany does.
    shownRegionDateStyle = dateStyleOfRegion('DE');
    expect(numericDate('en').format(DateTime(2026, 12, 21)), '21.12.2026');
    expect(numericDate('en').format(march), '02.03.2026');
    expect(numericDateWithDay('en').format(march), 'Mon, 02.03.2026');
    // The region's order the language writes too keeps its own form.
    expect(numericDate('de').format(march), '2.3.2026');
    shownRegionDateStyle = dateStyleOfRegion('US');
    expect(numericDate('en').format(march), '3/2/2026');
    expect(numericDate('de').format(march), '03/02/2026');
    shownRegionDateStyle = dateStyleOfRegion('SE');
    expect(numericDate('de').format(march), '2026-03-02');
    // A region of no order of the app's, or none: the language decides.
    shownRegionDateStyle = dateStyleOfRegion('GB');
    expect(numericDate('en').format(march), '3/2/2026');
    // An order the person chose wins over the region's.
    shownRegionDateStyle = dateStyleOfRegion('DE');
    shownDateStyle = DateStyle.yearMonthDay;
    expect(numericDate('en').format(march), '2026-03-02');
  });

  testWidgets('Settings ▸ Look chooses it for the person, and the app '
      'writes dates so', (tester) async {
    final store = Store.inMemory()
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    addTearDown(store.close);
    await tester.pumpWidget(OldBrainFixApp(store: store, alarms: FakeAlarms()));
    await tester.pumpAndSettle();
    await openSettingsPage(tester, SettingsPage.look);
    final iso = find.byKey(const ValueKey('dateStyle-yearMonthDay'));
    await tester.ensureVisible(iso);
    await tester.pumpAndSettle();
    await tester.tap(iso);
    await tester.pumpAndSettle();

    expect(store.dateStyle, DateStyle.yearMonthDay);
    expect(shownDateStyle, DateStyle.yearMonthDay);
    expect(numericDate('en').format(day), '2026-12-15');
  });

  testWidgets('an English phone in Germany writes dates as Germany does '
      'until another format is chosen', (tester) async {
    tester.platformDispatcher.localeTestValue = const Locale('en', 'DE');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    final store = Store.inMemory()
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    addTearDown(store.close);
    await tester.pumpWidget(OldBrainFixApp(store: store, alarms: FakeAlarms()));
    await tester.pumpAndSettle();
    await openSettingsPage(tester, SettingsPage.look);
    final region = find.byKey(const ValueKey('dateStyle-region'));
    await tester.ensureVisible(region);
    await tester.pumpAndSettle();

    // The first choice names the date as the region writes it.
    expect(find.text("As the phone's region: 15.12.2026"), findsOneWidget);
    expect(store.dateStyle, DateStyle.region);
    expect(shownRegionDateStyle, DateStyle.dayMonthYear);
    expect(numericDate('en').format(DateTime(2026, 12, 21)), '21.12.2026');
  });

  testWidgets('without a region of its own the first choice names the '
      "language's date", (tester) async {
    final store = Store.inMemory()
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    addTearDown(store.close);
    tester.platformDispatcher.localeTestValue = const Locale('en', 'GB');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    await tester.pumpWidget(OldBrainFixApp(store: store, alarms: FakeAlarms()));
    await tester.pumpAndSettle();
    await openSettingsPage(tester, SettingsPage.look);
    await tester.ensureVisible(find.byKey(const ValueKey('dateStyle')));
    await tester.pumpAndSettle();

    expect(find.text("As the phone's region: 12/15/2026"), findsOneWidget);
    expect(numericDate('en').format(march), '3/2/2026');
  });
}
