import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix/src/trash_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'reveal.dart';
import 'open_settings.dart';

/// obf-1349 on the phone: a Section's ⋮ in the Note editor deletes it or
/// undoes its Merge; an Amend's Section is restored from the trash.
void main() {
  late Store store;
  late Notes notes;
  var now = DateTime.utc(2026, 10, 24, 8);

  setUp(() {
    now = DateTime.utc(2026, 10, 24, 8);
    store = Store.inMemory(clock: () => now)..starterSetOffered = true;
    notes = Notes(store);
  });
  tearDown(() => store.close());

  void tick() => now = now.add(const Duration(hours: 1));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> startAtNotes(WidgetTester tester) async {
    await tester.pumpWidget(OldBrainFixApp(store: store));
    await tester.pumpAndSettle();
    await swipeToAreas(tester);
    await tap(tester, find.byTooltip('All Notes'));
  }

  Future<void> openEditor(WidgetTester tester, String text) async {
    await tester.longPress(find.textContaining(text, findRichText: true).first);
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditorScreen), findsOneWidget);
  }

  Future<void> openMenu(WidgetTester tester, String id) async {
    final more = find.byKey(ValueKey('section-more:$id'));
    await reveal(tester, more);
    await tap(tester, more);
  }

  testWidgets('Delete moves an Amend\'s Section to the trash, Undo brings '
      'it back', (tester) async {
    final note = notes.capture('Plumber on Monday');
    tick();
    final key = notes.amend(note.id, 'Bring the key');
    await startAtNotes(tester);
    await openEditor(tester, 'Plumber on Monday');

    await openMenu(tester, key.id);
    expect(find.byKey(ValueKey('section-unmerge:${key.id}')), findsNothing);
    await tap(tester, find.byKey(ValueKey('section-delete:${key.id}')));
    expect(notes.sections(note.id), isEmpty);
    expect(find.byKey(ValueKey('section-text:${key.id}')), findsNothing);
    expect(find.text('The Section was deleted'), findsOneWidget);

    await tap(tester, find.text('Undo'));
    expect(notes.sections(note.id).map((s) => s.id), [key.id]);
  });

  testWidgets('a merged Note\'s ⋮ offers Delete and Undo Merge', (
    tester,
  ) async {
    final into = notes.capture('Plumber on Monday');
    tick();
    final merged = notes.capture('Plumber number 4711');
    notes.merge(merged.id, into.id);
    await startAtNotes(tester);
    await openEditor(tester, 'Plumber on Monday');

    await openMenu(tester, merged.id);
    await tap(tester, find.byKey(ValueKey('section-unmerge:${merged.id}')));
    expect(notes.byId(merged.id)?.mergedInto, isNull);
    expect(notes.byId(merged.id)?.isTrashed, isFalse);
    expect(find.text('The Merge was undone'), findsOneWidget);
    await tap(tester, find.text('Undo'));
    expect(notes.byId(merged.id)?.mergedInto, into.id);

    await openMenu(tester, merged.id);
    await tap(tester, find.byKey(ValueKey('section-delete:${merged.id}')));
    expect(notes.byId(merged.id)?.mergedInto, isNull);
    expect(notes.byId(merged.id)?.isTrashed, isTrue);
    await tap(tester, find.text('Undo'));
    expect(notes.byId(merged.id)?.isTrashed, isFalse);
    expect(notes.byId(merged.id)?.mergedInto, into.id);
  });

  testWidgets('the trash lists a deleted Section under its Note and '
      'restores it', (tester) async {
    final note = notes.capture('Plumber on Monday');
    tick();
    final key = notes.amend(note.id, 'Bring the key');
    notes.deleteSection(key.id);
    await tester.pumpWidget(OldBrainFixApp(store: store));
    await tester.pumpAndSettle();
    await swipeToAreas(tester);
    await tap(tester, find.byTooltip('Trash'));
    expect(find.byType(TrashScreen), findsOneWidget);
    final card = find.byKey(ValueKey('trashed-section:${key.id}'));
    expect(card, findsOneWidget);
    expect(
      find.descendant(of: card, matching: find.text('Bring the key')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: card,
        matching: find.text('Section of Plumber on Monday'),
      ),
      findsOneWidget,
    );
    await tap(
      tester,
      find.descendant(of: card, matching: find.text('Restore')),
    );
    expect(notes.sections(note.id).map((s) => s.id), [key.id]);
    expect(find.text('The trash is empty.'), findsOneWidget);
  });
}
