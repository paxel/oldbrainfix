import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

/// Keeps every group of the Note editor's bar open on [store]'s Device
/// (obf-1239), as the person left them open, for a test of what they
/// hold.
void openEditorGroups(Store store) {
  for (final name in editorGroups) {
    store.setLocalSetting(editorGroupOpenSetting(name), 'true');
  }
}

/// Brings [finder] on screen in the Note editor: in a group of the bar
/// at its bottom (obf-1239), opening the folded groups until it is
/// built, and moving the groups open until it shows; else in the page's
/// list, not the find bar's field above it.
Future<void> revealInEditor(WidgetTester tester, Finder finder) async {
  for (final name in editorGroups) {
    if (finder.evaluate().isNotEmpty) break;
    final fold = find.byKey(ValueKey('editor-fold-$name'));
    final open = find.byKey(ValueKey('editor-group-$name'));
    if (fold.evaluate().isEmpty || open.evaluate().isNotEmpty) continue;
    await tester.tap(fold);
    await tester.pumpAndSettle();
  }
  final inGroups = find.descendant(
    of: find.byKey(const ValueKey('editor-groups-open')),
    matching: finder,
  );
  await tester.scrollUntilVisible(
    finder,
    100,
    scrollable: inGroups.evaluate().isNotEmpty
        ? find
              .descendant(
                of: find.byKey(const ValueKey('editor-groups-open')),
                matching: find.byType(Scrollable),
              )
              .first
        : find
              .descendant(
                of: find.descendant(
                  of: find.byType(NoteEditorScreen),
                  matching: find.byType(ListView),
                ),
                matching: find.byType(Scrollable),
              )
              .first,
  );
  // Whole, not only its top edge.
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

/// Taps the Note editor's action [finder] in its groups on the bar at
/// its bottom (obf-1073, obf-1239), its group opened and the action
/// brought into view first.
Future<void> tapEditorAction(WidgetTester tester, Finder finder) async {
  await revealInEditor(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Taps the bar action [finder], from ⋮ where the bar is full.
Future<void> tapBarAction(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.tap(find.byKey(const ValueKey('bar-more')));
    await tester.pumpAndSettle();
  }
  await tester.tap(finder);
  await tester.pumpAndSettle();
}
