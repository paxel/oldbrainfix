import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/dashboard_screen.dart';
import 'package:oldbrainfix/src/settings_screen.dart';

/// The Profile button on the Dashboard (obf-1276), where the Profile
/// picture of the Agenda's top corner was.
final profileButton = find.byKey(const ValueKey('profile'));

/// Shows the Dashboard as the user does from the Agenda: a swipe right
/// (obf-1276). Shown already, it stays.
Future<void> showDashboard(WidgetTester tester) async {
  if (find.byType(DashboardScreen).hitTestable().evaluate().isNotEmpty) {
    return;
  }
  await tester.fling(
    find.byKey(const ValueKey('homePages')),
    const Offset(600, 0),
    2000,
  );
  await tester.pumpAndSettle();
}

/// Shows the Agenda as the user does from the Dashboard: its Agenda
/// button (obf-1276), as back from the Profile page leads there. Shown
/// already, it stays.
Future<void> showAgenda(WidgetTester tester) async {
  final agenda = find.byKey(const ValueKey('dashboard-agenda')).hitTestable();
  if (agenda.evaluate().isEmpty) return;
  await tester.tap(agenda);
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

/// Opens the Profile page as the user does, from the Dashboard, swiping
/// there from the Agenda.
Future<void> openProfilePage(WidgetTester tester) async {
  await showDashboard(tester);
  await tester.ensureVisible(profileButton);
  await tester.pumpAndSettle();
  await tester.tap(profileButton);
  await tester.pumpAndSettle();
}

/// Opens this Device's settings as the user does: Profile on the
/// Dashboard, then Settings on the Profile page.
Future<void> openDeviceSettings(WidgetTester tester) async {
  await openProfilePage(tester);
  final entry = find.byKey(const ValueKey('deviceSettings'));
  await tester.ensureVisible(entry);
  await tester.pumpAndSettle();
  await tester.tap(entry);
  await tester.pumpAndSettle();
}

/// The row of the Settings' group [page] on their first page (obf-1284).
Finder settingsPageRow(SettingsPage page) =>
    find.byKey(ValueKey('settings-page-${page.name}'));

/// Opens the page of the Settings' group [page] (obf-1284) as the user
/// does: this Device's settings, then the group's row.
Future<void> openSettingsPage(WidgetTester tester, SettingsPage page) async {
  await openDeviceSettings(tester);
  await tester.ensureVisible(settingsPageRow(page));
  await tester.pumpAndSettle();
  await tester.tap(settingsPageRow(page));
  await tester.pumpAndSettle();
}

/// Opens the page of the Imports as the user does (obf-1096): the Areas
/// list from the Agenda, then ⋮ ▸ Import… in its top bar.
Future<void> openImports(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('browse')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('areas-more')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('areas-import')));
  await tester.pumpAndSettle();
}
