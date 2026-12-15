import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/areas_screen.dart';
import 'package:oldbrainfix/src/dashboard_screen.dart';
import 'package:oldbrainfix/src/settings_screen.dart';

/// The Profile button on the Dashboard (obf-1276), where the Profile
/// picture of the Agenda's top corner was.
final profileButton = find.byKey(const ValueKey('profile'));

/// Shows the Dashboard as the user does from the Agenda: a swipe right,
/// on the big screen its entry in the sidebar
/// (obf-1276). Shown already, it stays.
Future<void> showDashboard(WidgetTester tester) async {
  if (find.byType(DashboardScreen).hitTestable().evaluate().isNotEmpty) {
    return;
  }
  // On the big screen the pages do not swipe: the sidebar moves between
  // them (obf-1148).
  final side = find.byKey(const ValueKey('sidebar-dashboard'));
  if (side.hitTestable().evaluate().isNotEmpty) {
    await tester.tap(side);
    await tester.pumpAndSettle();
    return;
  }
  await tester.fling(
    find.byKey(const ValueKey('homePages')),
    const Offset(600, 0),
    2000,
  );
  await tester.pumpAndSettle();
}

/// Shows the Areas list as the user does from the Agenda or the
/// Dashboard: a swipe left, twice from the Dashboard, as the folder left
/// the Agenda's bar (obf-1279). Shown already, it stays.
Future<void> swipeToAreas(WidgetTester tester) async {
  for (var swipes = 0; swipes < 2; swipes++) {
    if (find.byType(AreasScreen).hitTestable().evaluate().isNotEmpty) {
      return;
    }
    await tester.fling(
      find.byKey(const ValueKey('homePages')),
      const Offset(-600, 0),
      2000,
    );
    // Not settled: a line moving under a bar never settles.
    await tester.pump();
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
  }
}

/// Scrolls the Agenda down until [finder] is built: the row of buttons
/// on top (obf-1279) pushes the later rows down.
Future<void> revealOnAgenda(WidgetTester tester, Finder finder) async {
  final list = find
      .descendant(
        of: find.byType(AgendaScreen),
        matching: find.byType(Scrollable),
      )
      .first;
  for (var i = 0; i < 20 && finder.evaluate().isEmpty; i++) {
    await tester.drag(list, const Offset(0, -200));
    await tester.pump();
  }
}

/// Scrolls the Dashboard until [finder] is built and shows it whole: the
/// Favourites push the "Go to" buttons under the Quick section
/// (obf-1299) below the fold.
Future<void> revealOnDashboard(WidgetTester tester, Finder finder) async {
  final list = find
      .descendant(
        of: find.byType(DashboardScreen),
        matching: find.byType(Scrollable),
      )
      .first;
  // Scrolled down before, as to the Profile, it starts from the top.
  if (finder.evaluate().isEmpty) {
    final position = tester.state<ScrollableState>(list).position;
    position.jumpTo(position.minScrollExtent);
    await tester.pump();
  }
  for (var i = 0; i < 20 && finder.evaluate().isEmpty; i++) {
    await tester.drag(list, const Offset(0, -200));
    await tester.pump();
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

/// Shows the Agenda as the user does from the Dashboard: its Agenda
/// button (obf-1276), as back from the Profile page leads there. Shown
/// already, it stays.
Future<void> showAgenda(WidgetTester tester) async {
  if (find.byType(DashboardScreen).hitTestable().evaluate().isEmpty) return;
  // The Dashboard may be scrolled down, or not yet down to its buttons
  // with big text: the Profile is in its bar (obf-1307).
  final agenda = find.byKey(const ValueKey('dashboard-agenda'));
  final list = find
      .descendant(
        of: find.byType(DashboardScreen),
        matching: find.byType(Scrollable),
      )
      .first;
  for (var i = 0; i < 20 && agenda.evaluate().isEmpty; i++) {
    await tester.drag(list, const Offset(0, -200));
    await tester.pump();
  }
  await tester.ensureVisible(agenda);
  await tester.pump();
  await tester.tap(agenda);
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

/// Opens the Profile page as the user does, from the Dashboard, swiping
/// there from the Agenda.
Future<void> openProfilePage(WidgetTester tester) async {
  await showDashboard(tester);
  await revealOnDashboard(tester, profileButton);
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

/// Opens the page of the Imports as the user does (obf-1096, obf-1314):
/// the Dashboard's Imports.
Future<void> openImports(WidgetTester tester) async {
  await showDashboard(tester);
  final imports = find.byKey(const ValueKey('dashboard-imports'));
  await tester.ensureVisible(imports);
  await tester.pumpAndSettle();
  await tester.tap(imports);
  await tester.pumpAndSettle();
}

/// Opens the page Running as the user does (obf-1306): the Dashboard's
/// Running. Pumped, never settled, as a line moving under a bar never
/// settles while a job runs.
Future<void> openRunningPage(WidgetTester tester) async {
  Future<void> frames() async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
  }

  // From the Areas list two swipes, from the Agenda one.
  for (var swipes = 0; swipes < 2; swipes++) {
    if (find.byType(DashboardScreen).hitTestable().evaluate().isNotEmpty) {
      break;
    }
    final side = find.byKey(const ValueKey('sidebar-dashboard'));
    if (side.hitTestable().evaluate().isNotEmpty) {
      await tester.tap(side);
    } else {
      await tester.fling(
        find.byKey(const ValueKey('homePages')),
        const Offset(600, 0),
        2000,
      );
    }
    await frames();
  }
  final running = find.byKey(const ValueKey('dashboard-running'));
  final list = find
      .descendant(
        of: find.byType(DashboardScreen),
        matching: find.byType(Scrollable),
      )
      .first;
  for (var i = 0; i < 20 && running.evaluate().isEmpty; i++) {
    await tester.drag(list, const Offset(0, -200));
    await tester.pump();
  }
  await tester.ensureVisible(running);
  await tester.pump();
  await tester.tap(running);
  await frames();
}
