import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/note_card.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'open_settings.dart';

/// "Show as formatted text" (obf-1235): under a plain Note's text in the
/// Note editor while a block read out into it uses a format; one tap
/// makes the whole text formatted, its words as written (ADR 0033).
void main() {
  late Store store;
  late Notes notes;

  setUpAll(initializeDateFormatting);

  setUp(() {
    store = Store.inMemory(clock: () => DateTime.utc(2026, 12, 6, 8))
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    notes = Notes(store);
  });
  tearDown(() => store.close());

  Finder key(String value) => find.byKey(ValueKey(value));

  const read = 'Lease\n\n${ExtractedText.header}\n# Rent\n**900**';

  Future<void> openEditor(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(OldBrainFixApp(store: store));
    await tester.pumpAndSettle();
    await swipeToAreas(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('All Notes'));
    await tester.pumpAndSettle();
    await tester.longPress(find.byType(NoteCard).first);
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditorScreen), findsOneWidget);
  }

  testWidgets('a plain text with a block read out as Markdown offers it; '
      'one tap makes it formatted, its words as written', (tester) async {
    final id = notes.capture(read).id;
    await openEditor(tester);
    expect(key('formatting-offer'), findsOneWidget);
    expect(find.text('Show as formatted text'), findsOneWidget);

    await tester.tap(key('show-formatted'));
    await tester.pumpAndSettle();
    final note = notes.byId(id)!;
    expect(note.textFormat, TextFormats.markdown);
    expect(note.text, read);
    // Formatted now, it offers it no more.
    expect(key('formatting-offer'), findsNothing);
  });

  testWidgets('a formatted text offers nothing', (tester) async {
    notes.capture(read, format: TextFormats.markdown);
    await openEditor(tester);
    expect(key('formatting-offer'), findsNothing);
  });

  testWidgets('a plain text without such a block offers nothing', (
    tester,
  ) async {
    // Markdown, but in no block read out; a block that uses no format.
    notes.capture('# Rent\n**900**');
    notes.capture('Lease\n\n${ExtractedText.header}\nRent 900');
    await openEditor(tester);
    expect(key('formatting-offer'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.longPress(find.byType(NoteCard).last);
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditorScreen), findsOneWidget);
    expect(key('formatting-offer'), findsNothing);
  });

  testWidgets('the offer goes once the block is typed away', (tester) async {
    final id = notes.capture(read).id;
    await openEditor(tester);
    expect(key('formatting-offer'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Lease');
    await tester.pump();
    expect(key('formatting-offer'), findsNothing);
    expect(notes.byId(id)!.textFormat, TextFormats.plain);
  });
}
