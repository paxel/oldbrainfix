import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/dates.dart';
import 'package:oldbrainfix/src/settings_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_alarms.dart';
import 'open_settings.dart';

/// The date format of the person (obf-1328).
void main() {
  final day = DateTime(2026, 12, 15);

  setUpAll(() => initializeDateFormatting());
  tearDown(() => shownDateStyle = DateStyle.language);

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
}
