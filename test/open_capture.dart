import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/capture_fan.dart';

import 'open_settings.dart';

export 'open_settings.dart' show showDashboard;

/// The lock screen's fan's entry for [way]: text, voice, photo or
/// gallery.
Finder fanEntry(String way) => find.byKey(ValueKey('captureFan-$way'));

/// The Dashboard's Quick button for [way] (obf-1277): text, voice,
/// photo, gallery, paste, file, editor or reminder.
Finder quickButton(String way) => find.byKey(ValueKey('dashboard-quick-$way'));

/// Opens text Capture as the user does: Text in the Dashboard's Quick
/// section, or on the lock screen "+", then Text in the fan it opens.
Future<void> openTextCapture(WidgetTester tester) =>
    openCaptureBy(tester, 'text');

/// Opens Capture by [way]: on the lock screen through its "+" and fan,
/// else by the Dashboard's Quick button (obf-1277), the Dashboard shown
/// first; voice, photo, gallery, paste or file bring something (#352).
Future<void> openCaptureBy(WidgetTester tester, String way) async {
  if (find.byType(CapturePlus).evaluate().isNotEmpty) {
    await tester.tap(find.byType(CapturePlus));
    await tester.pumpAndSettle();
    await tester.tap(fanEntry(way));
    await tester.pumpAndSettle();
    return;
  }
  if (quickButton(way).hitTestable().evaluate().isEmpty) {
    await showDashboard(tester);
  }
  await tester.ensureVisible(quickButton(way));
  await tester.pumpAndSettle();
  await tester.tap(quickButton(way));
  await tester.pumpAndSettle();
}

/// Leaves the quick note by its 1 h Nudge button, which saves as Back
/// does and as its Save on top did before (#352).
Future<void> saveCapture(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('nudge60')));
  await tester.pumpAndSettle();
}

/// Leaves the quick note by Android's Back, which saves (#352); it has
/// no back arrow to tap.
Future<void> backFromCapture(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}
