import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/browser.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix/src/text_pages_view.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_photos.dart';

/// Long Notes read in pages on their detailed card (obf-1240): Back,
/// the page number and Next under the text, Whole Note kept on this
/// Device, and the editor opening whole at the page that was read.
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

  String lines(int count) =>
      [for (var i = 1; i <= count; i++) 'Row number $i'].join('\n');

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openAllNotes(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(OldBrainFixApp(store: store, photos: FakePhotos()));
    await tester.pumpAndSettle();
    await tap(tester, find.byKey(const ValueKey('browse')));
    await tap(tester, find.byTooltip('All Notes'));
  }

  Finder words(String text) => find.textContaining(text, findRichText: true);

  testWidgets('a long Note reads page by page, Back and Next turning '
      'them', (tester) async {
    final note = notes.capture(lines(60));
    await openAllNotes(tester);

    expect(find.text('Page 1 of 3'), findsOneWidget);
    expect(words('Row number 25'), findsOneWidget);
    expect(words('Row number 26'), findsNothing);
    final back = find.byKey(ValueKey('read-back:${note.id}'));
    expect(tester.widget<TextButton>(back).onPressed, isNull);

    await tap(tester, find.byKey(ValueKey('read-next:${note.id}')));
    expect(find.text('Page 2 of 3'), findsOneWidget);
    expect(words('Row number 26'), findsOneWidget);
    expect(words('Row number 25'), findsNothing);
    expect(readLineOf(note.id), 25);

    await tap(tester, find.byKey(ValueKey('read-next:${note.id}')));
    expect(find.text('Page 3 of 3'), findsOneWidget);
    final next = find.byKey(ValueKey('read-next:${note.id}'));
    expect(tester.widget<TextButton>(next).onPressed, isNull);

    await tap(tester, back);
    expect(find.text('Page 2 of 3'), findsOneWidget);
  });

  testWidgets('a short Note shows as it is, with no pages', (tester) async {
    notes.capture(lines(30));
    await openAllNotes(tester);

    expect(words('Row number 30'), findsOneWidget);
    expect(find.textContaining('Page 1 of'), findsNothing);
    expect(find.text('Whole Note'), findsNothing);
  });

  testWidgets('Whole Note shows the whole text and is kept on this Device '
      'until Read in pages', (tester) async {
    final note = notes.capture(lines(60));
    await openAllNotes(tester);

    await tap(tester, find.byKey(ValueKey('read-whole:${note.id}')));
    expect(store.localSetting(readWholeNoteSetting), 'true');
    expect(words('Row number 60'), findsOneWidget);
    expect(find.textContaining('Page '), findsNothing);

    await tap(tester, find.byKey(ValueKey('read-in-pages:${note.id}')));
    expect(store.localSetting(readWholeNoteSetting), isNull);
    expect(find.textContaining('Page '), findsOneWidget);
  });

  double editorScroll(WidgetTester tester) => tester
      .state<ScrollableState>(
        find
            .ancestor(
              of: find.byType(EditableText).first,
              matching: find.byType(Scrollable),
            )
            .last,
      )
      .position
      .pixels;

  testWidgets('the editor opens at its top from the first page', (
    tester,
  ) async {
    notes.capture(lines(120));
    await openAllNotes(tester);

    expect(find.text('Page 1 of 5'), findsOneWidget);
    await tester.longPress(words('Row number 5'));
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditorScreen), findsOneWidget);
    expect(editorScroll(tester), 0);
  });

  testWidgets('the editor shows the whole text, opened at the page that '
      'was read', (tester) async {
    final note = notes.capture(lines(120));
    await openAllNotes(tester);

    for (var i = 0; i < 3; i++) {
      await tap(tester, find.byKey(ValueKey('read-next:${note.id}')));
    }
    expect(find.text('Page 4 of 5'), findsOneWidget);
    await tester.longPress(words('Row number 80'));
    await tester.pumpAndSettle();

    expect(find.byType(NoteEditorScreen), findsOneWidget);
    final field = tester.widget<EditableText>(find.byType(EditableText).first);
    expect(field.controller.text, lines(120));
    final scroll = tester.state<ScrollableState>(
      find
          .ancestor(
            of: find.byType(EditableText).first,
            matching: find.byType(Scrollable),
          )
          .last,
    );
    expect(scroll.position.pixels, greaterThan(0));
  });

  testWidgets('a search turns the card to the page of the place found', (
    tester,
  ) async {
    notes.capture('${lines(60)}\nthe zebra crossing');
    await tester.pumpWidget(OldBrainFixApp(store: store, photos: FakePhotos()));
    await tester.tap(find.byTooltip('Search and browse'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'zebra');
    await tester.pump(BrowserSearchField.pause);
    await tester.pumpAndSettle();

    expect(find.text('Page 3 of 3'), findsOneWidget);
    expect(words('Row number 51'), findsOneWidget);
  });

  testWidgets('Back, the page number, Next and Whole Note fit a small '
      'phone with Fat fingers', (tester) async {
    store.fatFingers = true;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final note = notes.capture(lines(60));
    tester.view.physicalSize = const Size(360, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(OldBrainFixApp(store: store, photos: FakePhotos()));
    await tester.pumpAndSettle();
    await tap(tester, find.byKey(const ValueKey('browse')));
    await tap(tester, find.byTooltip('All Notes'));

    expect(tester.takeException(), isNull);
    for (final key in ['read-back', 'read-page', 'read-next', 'read-whole']) {
      final rect = tester.getRect(find.byKey(ValueKey('$key:${note.id}')));
      expect(rect.right, lessThanOrEqualTo(360), reason: key);
    }
  });
}
