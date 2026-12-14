import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/note_card.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix/src/photo_platform.dart';
import 'package:oldbrainfix/src/text_marks_view.dart';
import 'package:oldbrainfix/src/two_row_text_field.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_photos.dart';
import 'open_settings.dart';

/// A rich paste in a text of the Note editor (obf-1174): HTML beside the
/// clipboard's text goes into a formatted text as its Markdown; a plain
/// one asks "Make this a formatted text?", Yes pasting the Markdown into
/// the text made formatted, No the words; a paste that looks like code
/// still offers it, and a Code text or a table's cell takes the words.
void main() {
  const words = 'Plan\nbold words';
  const rich = (text: words, html: '<h1>Plan</h1><p><b>bold</b> words</p>');
  const markdown = '# Plan\n**bold** words';

  Finder key(String value) => find.byKey(ValueKey(value));

  /// The system clipboard holding [text], for the field's own paste.
  void clipboard(WidgetTester tester, String text) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => switch (call.method) {
        'Clipboard.getData' => {'text': text},
        'Clipboard.hasStrings' => {'value': true},
        _ => null,
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
  }

  /// The field holding "Shop\n", the cursor at its end, the clipboard
  /// holding [held] as text and [photos]' HTML beside it.
  Future<TagTextController> pumpField(
    WidgetTester tester,
    FakePhotos photos, {
    bool markdown = false,
    bool code = false,
    bool lineFormats = true,
    String held = words,
    ValueChanged<String>? onCodePasted,
    VoidCallback? onFormatted,
  }) async {
    clipboard(tester, held);
    final controller = TagTextController(text: 'Shop\n')
      ..markdown = markdown
      ..code = code;
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: PhotoScope(
          photos: photos,
          bytes: (_) => null,
          child: Scaffold(
            body: ListView(
              children: [
                TwoRowTextField(
                  controller: controller,
                  twoRows: false,
                  formats: true,
                  lineFormats: lineFormats,
                  richPaste: true,
                  onCodePasted: onCodePasted,
                  onFormatted: onFormatted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.showKeyboard(find.byType(TextField));
    controller.selection = const TextSelection.collapsed(offset: 5);
    await tester.pumpAndSettle();
    return controller;
  }

  Future<void> ctrlV(WidgetTester tester) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
  }

  testWidgets('a formatted text takes the Markdown at once', (tester) async {
    final photos = FakePhotos()..clipboardWithHtml = rich;
    final controller = await pumpField(tester, photos, markdown: true);
    await ctrlV(tester);
    expect(find.text('Make this a formatted text?'), findsNothing);
    expect(controller.text, 'Shop\n$markdown');
    expect(controller.selection.extentOffset, controller.text.length);
  });

  testWidgets("the toolbar's Paste is rich too", (tester) async {
    final photos = FakePhotos()..clipboardWithHtml = rich;
    final controller = await pumpField(tester, photos, markdown: true);
    tester.state<EditableTextState>(find.byType(EditableText)).showToolbar();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paste'));
    await tester.pumpAndSettle();
    expect(controller.text, 'Shop\n$markdown');
  });

  testWidgets('a plain text asks; Yes formats it and pastes the Markdown', (
    tester,
  ) async {
    var formatted = 0;
    final photos = FakePhotos()..clipboardWithHtml = rich;
    final controller = await pumpField(
      tester,
      photos,
      onFormatted: () => formatted++,
    );
    await ctrlV(tester);
    expect(find.text('Make this a formatted text?'), findsOneWidget);
    expect(controller.text, 'Shop\n');
    await tester.tap(key('rich-paste-yes'));
    await tester.pumpAndSettle();
    expect(controller.markdown, isTrue);
    expect(formatted, 1);
    expect(controller.text, 'Shop\n$markdown');
  });

  testWidgets('No pastes the words and keeps the text plain', (tester) async {
    final photos = FakePhotos()..clipboardWithHtml = rich;
    final controller = await pumpField(tester, photos);
    await ctrlV(tester);
    await tester.tap(key('rich-paste-no'));
    await tester.pumpAndSettle();
    expect(controller.markdown, isFalse);
    expect(controller.text, 'Shop\n$words');
  });

  testWidgets('left without an answer, it pastes nothing', (tester) async {
    final photos = FakePhotos()..clipboardWithHtml = rich;
    final controller = await pumpField(tester, photos);
    await ctrlV(tester);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(find.text('Make this a formatted text?'), findsNothing);
    expect(controller.text, 'Shop\n');
    expect(controller.markdown, isFalse);
  });

  testWidgets('without HTML the paste is as before', (tester) async {
    final photos = FakePhotos();
    final controller = await pumpField(tester, photos, held: '**now**');
    await ctrlV(tester);
    expect(find.text('Make this a formatted text?'), findsNothing);
    expect(controller.text, 'Shop\n**now**');
    expect(controller.markdown, isTrue);
  });

  testWidgets('a paste that looks like code still offers it', (tester) async {
    const script = 'int a;\nint b;\nint c;';
    var offered = 0;
    final photos = FakePhotos()
      ..clipboardWithHtml = (text: script, html: '<pre><b>$script</b></pre>');
    final controller = await pumpField(
      tester,
      photos,
      held: script,
      onCodePasted: (_) => offered++,
    );
    await ctrlV(tester);
    expect(find.text('Make this a formatted text?'), findsNothing);
    expect(offered, 1);
    expect(controller.text, 'Shop\n$script');
  });

  testWidgets("a Code text and a table's cell take the words", (tester) async {
    for (final (code, lineFormats) in [(true, true), (false, false)]) {
      final photos = FakePhotos()..clipboardWithHtml = rich;
      final controller = await pumpField(
        tester,
        photos,
        markdown: !code,
        code: code,
        lineFormats: lineFormats,
      );
      await ctrlV(tester);
      expect(photos.htmlReads, 0);
      expect(controller.text, 'Shop\n$words');
    }
  });

  group('the Note editor', () {
    late Store store;

    setUpAll(initializeDateFormatting);
    setUp(() {
      store = Store.inMemory(clock: () => DateTime.utc(2026, 12, 6, 8))
        ..starterSetOffered = true
        ..alarmSetupDone = true;
    });
    tearDown(() => store.close());

    testWidgets("a plain Note's text asks, and Yes keeps it formatted with "
        'the formats pasted', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      clipboard(tester, words);
      final id = Notes(store).capture('Shop').id;
      final photos = FakePhotos()..clipboardWithHtml = rich;
      await tester.pumpWidget(OldBrainFixApp(store: store, photos: photos));
      await tester.pumpAndSettle();
      await swipeToAreas(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('All Notes'));
      await tester.pumpAndSettle();
      await tester.longPress(find.byType(NoteCard).first);
      await tester.pumpAndSettle();
      expect(find.byType(NoteEditorScreen), findsOneWidget);
      final text = key('note-text');
      await tester.showKeyboard(
        find.descendant(of: text, matching: find.byType(TextField)),
      );
      final field = tester.widget<TextField>(
        find.descendant(of: text, matching: find.byType(TextField)),
      );
      // The paste takes the place of the words selected.
      field.controller!.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 4,
      );
      await tester.pumpAndSettle();
      await ctrlV(tester);
      expect(find.text('Make this a formatted text?'), findsOneWidget);
      await tester.tap(key('rich-paste-yes'));
      await tester.pumpAndSettle();
      expect(Notes(store).byId(id)!.textFormat, TextFormats.markdown);
      await tester.pageBack();
      await tester.pumpAndSettle();
      final note = Notes(store).byId(id)!;
      expect(note.textFormat, TextFormats.markdown);
      expect(note.text, markdown);
    });
  });
}
