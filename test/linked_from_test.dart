import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/linked_from_reader.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'folder_test.dart' show FakeFolders;
import 'open_settings.dart';

/// A Note shows the Notes that link to it (obf-1035): "Linked from" at
/// the end of its detailed card and of its editor, one row per Note by
/// its first line, a tap opening it; nothing on the compact card or on
/// a Note nothing links to.
void main() {
  late Store store;
  late Notes notes;
  var now = DateTime.utc(2026, 11, 5, 8);

  setUpAll(initializeDateFormatting);

  setUp(() {
    now = DateTime.utc(2026, 11, 5, 8);
    store =
        Store.inMemory(clock: () => now = now.add(const Duration(seconds: 1)))
          ..starterSetOffered = true
          ..alarmSetupDone = true;
    notes = Notes(store);
  });
  tearDown(() => store.close());

  Finder key(String value) => find.byKey(ValueKey(value));

  String link(Note note) => AppLink(AppLinkKind.note, note.id).url;

  /// The app on All Notes, a tall screen so every card shows.
  Future<void> pumpAllNotes(
    WidgetTester tester, {
    LinkedFromReader reader = const InlineLinkedFromReader(),
  }) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      OldBrainFixApp(
        store: store,
        folders: FakeFolders(),
        linkedFromReader: reader,
      ),
    );
    await tester.pumpAndSettle();
    await swipeToAreas(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('All Notes'));
    await tester.pumpAndSettle();
  }

  testWidgets('the detailed card lists the Notes linking to it, a tap opens '
      'one, whose editor lists its own', (tester) async {
    final ann = notes.capture("Ann's number");
    final call = notes.capture(
      'Call Ann\nabout [her number](${link(ann)})',
      format: TextFormats.markdown,
    );
    final plan = notes.capture(
      'Weekly plan\n**[the call](${link(call)})**',
      format: TextFormats.markdown,
    );
    await pumpAllNotes(tester);

    expect(find.text('Linked from'), findsNWidgets(2));
    expect(key('linked-from:${call.id}'), findsOneWidget);
    expect(key('linked-from:${plan.id}'), findsOneWidget);
    expect(
      find.descendant(
        of: key('linked-from:${call.id}'),
        matching: find.text('Call Ann'),
      ),
      findsOneWidget,
    );

    await tester.tap(key('linked-from:${call.id}'));
    await tester.pumpAndSettle();
    final editor = find.byType(NoteEditorScreen);
    expect(tester.widget<NoteEditorScreen>(editor).noteId, call.id);
    expect(
      find.descendant(of: editor, matching: key('linked-from:${plan.id}')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: editor, matching: find.text('Weekly plan')),
      findsOneWidget,
    );
  });

  testWidgets('a link from the trash shows none', (tester) async {
    final ann = notes.capture("Ann's number");
    final gone = notes.capture(
      'Old [link](${link(ann)})',
      format: TextFormats.markdown,
    );
    notes.trash(gone.id);
    await pumpAllNotes(tester);
    expect(find.text('Linked from'), findsNothing);
  });

  testWidgets('the compact card shows none', (tester) async {
    final ann = notes.capture("Ann's number");
    notes.capture('Call [Ann](${link(ann)})', format: TextFormats.markdown);
    await pumpAllNotes(tester);
    expect(find.text('Linked from'), findsOneWidget);
    await tester.tap(key('compactNotes'));
    await tester.pumpAndSettle();
    expect(find.text('Linked from'), findsNothing);
  });

  testWidgets('read elsewhere, the list shows at once and the links once '
      'they arrive; after a change the last read shows while a newer one '
      'runs (obf-1161)', (tester) async {
    final reader = _Later();
    final ann = notes.capture("Ann's number");
    final call = notes.capture(
      'Call [Ann](${link(ann)})',
      format: TextFormats.markdown,
    );
    await pumpAllNotes(tester, reader: reader);
    expect(find.text("Ann's number"), findsOneWidget);
    expect(find.text('Linked from'), findsNothing);
    expect(reader.asked, hasLength(1));

    reader.answer(store);
    await tester.pumpAndSettle();
    expect(key('linked-from:${call.id}'), findsOneWidget);

    final text = notes.capture(
      'Text [Ann](${link(ann)})',
      format: TextFormats.markdown,
    );
    await tester.pumpAndSettle();
    expect(reader.asked, hasLength(2));
    expect(key('linked-from:${call.id}'), findsOneWidget);

    reader.answer(store);
    await tester.pumpAndSettle();
    expect(key('linked-from:${call.id}'), findsOneWidget);
    expect(key('linked-from:${text.id}'), findsOneWidget);
  });

  testWidgets('a change while a read runs is read once it is in '
      '(obf-1161)', (tester) async {
    final reader = _Later();
    final ann = notes.capture("Ann's number");
    await pumpAllNotes(tester, reader: reader);
    expect(reader.asked, hasLength(1));

    final call = notes.capture(
      'Call [Ann](${link(ann)})',
      format: TextFormats.markdown,
    );
    await tester.pumpAndSettle();
    expect(reader.asked, hasLength(1), reason: 'one read at a time');

    // Read before the Note above was written.
    reader.asked.last.complete(const LinkedFromRead({}, 0));
    await tester.pumpAndSettle();
    expect(reader.asked, hasLength(2));

    reader.answer(store);
    await tester.pumpAndSettle();
    expect(key('linked-from:${call.id}'), findsOneWidget);
  });
}

/// Answers each read only when told, as an isolate does later.
class _Later implements LinkedFromReader {
  final asked = <Completer<LinkedFromRead>>[];

  @override
  Future<LinkedFromRead> read(Store store) {
    final completer = Completer<LinkedFromRead>();
    asked.add(completer);
    return completer.future;
  }

  /// The newest read, answered from [store] as it is now.
  void answer(Store store) =>
      asked.last.complete(const InlineLinkedFromReader().read(store));
}
