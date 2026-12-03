import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix/src/photo_platform.dart';
import 'package:oldbrainfix/src/photo_views.dart';
import 'package:oldbrainfix/src/text_images.dart';
import 'package:oldbrainfix/src/text_marks_view.dart';
import 'package:oldbrainfix/src/two_row_text_field.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_photos.dart';

/// Images in a formatted text (obf-1183, ADR 0060): one of the Note's
/// photos placed in the text as a block of its own, as wide as it is and
/// never wider than the column; placed with the format bar's Image,
/// removed from the text and moved with its menu at the finger; a photo
/// the Note lacks shows as a placeholder. A placed photo shows in the
/// text, not again beside it; taken out of the text, it shows beside it
/// again.
void main() {
  setUpAll(initializeDateFormatting);

  Finder key(String value) => find.byKey(ValueKey(value));

  /// A line placing the photo [hash], with [alt] as its alt text.
  String line(String hash, [String alt = '']) => '![$alt](photo:$hash)';

  group('in the Note editor', () {
    late Store store;
    late Notes notes;
    late FakePhotos photos;

    setUp(() {
      store = Store.inMemory(clock: () => DateTime.utc(2026, 12, 3, 8))
        ..starterSetOffered = true
        ..alarmSetupDone = true;
      notes = Notes(store);
      photos = FakePhotos(nextPhoto: otherPng);
    });
    tearDown(() => store.close());

    /// Opens the editor of the Note [id] with the keyboard up, wide enough
    /// for every button of the bar of formats.
    Future<TagTextController> openEditor(WidgetTester tester, String id) async {
      tester.view.physicalSize = const Size(1400, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(OldBrainFixApp(store: store, photos: photos));
      await tester.pumpAndSettle();
      final agenda = tester.element(find.byType(AgendaScreen));
      unawaited(openNote(agenda, notes, Places(store), notes.byId(id)!));
      await tester.pumpAndSettle();
      expect(find.byType(NoteEditorScreen), findsOneWidget);
      final field = find.descendant(
        of: key('note-text'),
        matching: find.byType(TextField),
      );
      await tester.showKeyboard(field);
      tester.view.viewInsets = const FakeViewPadding(bottom: 600);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      return tester.widget<TextField>(field).controller! as TagTextController;
    }

    Future<void> leave(WidgetTester tester) async {
      await tester.pageBack();
      await tester.pumpAndSettle();
    }

    testWidgets('Image places a photo beside the text in it at the '
        'cursor; it leaves the photos beside the text', (tester) async {
      final id = notes.capture('Shelf', format: TextFormats.markdown).id;
      final hash = notes.addPhoto(id, onePixelPng);
      final field = await openEditor(tester, id);
      // Beside the text while the text does not place it.
      expect(key(hash), findsOneWidget);
      expect(find.byType(TextImage), findsNothing);
      field.selection = const TextSelection.collapsed(offset: 5);
      await tester.pump();

      await tester.tap(key('format-image'));
      await tester.pumpAndSettle();
      // The menu at the finger: the photos beside, Take and Pick.
      expect(key('text-image-take'), findsOneWidget);
      expect(key('text-image-pick'), findsOneWidget);
      await tester.tap(key('text-image-photo-$hash'));
      await tester.pumpAndSettle();

      expect(field.text, 'Shelf\n${line(hash)}\n');
      expect(find.byType(TextImage), findsOneWidget);
      expect(key(hash), findsNothing);
      // Its Photo Text stays where it was.
      expect(key('ocr:$hash'), findsOneWidget);

      await leave(tester);
      final note = notes.byId(id)!;
      expect(note.text, 'Shelf\n${line(hash)}');
      expect(note.photos, [hash]);
      expect(note.photosBeside, isEmpty);
    });

    testWidgets('Take a photo adds it to the Note and places it, a plain '
        'text becoming formatted', (tester) async {
      final id = notes.capture('Shelf').id;
      final field = await openEditor(tester, id);
      field.selection = const TextSelection.collapsed(offset: 5);
      await tester.pump();

      await tester.tap(key('format-image'));
      await tester.pumpAndSettle();
      await tester.tap(key('text-image-take'));
      await tester.pumpAndSettle();

      expect(photos.taken, 1);
      final hash = notes.byId(id)!.photos.single;
      expect(field.text, 'Shelf\n${line(hash)}\n');
      expect(field.markdown, isTrue);
      expect(key(hash), findsNothing);

      await leave(tester);
      final note = notes.byId(id)!;
      expect(note.textFormat, TextFormats.markdown);
      expect(note.text, 'Shelf\n${line(hash)}');
    });

    testWidgets('Remove from the text keeps the photo, beside the text '
        'again', (tester) async {
      final id = notes.capture('Shelf', format: TextFormats.markdown).id;
      final hash = notes.addPhoto(id, onePixelPng);
      notes.edit(id, 'Shelf\n${line(hash)}');
      final field = await openEditor(tester, id);
      expect(find.byType(TextImage), findsOneWidget);
      expect(key(hash), findsNothing);

      await tester.tap(find.byType(TextImage));
      await tester.pumpAndSettle();
      await tester.tap(key('text-image-remove'));
      await tester.pumpAndSettle();

      expect(field.text, 'Shelf');
      expect(find.byType(TextImage), findsNothing);
      expect(key(hash), findsOneWidget);

      await leave(tester);
      final note = notes.byId(id)!;
      expect(note.text, 'Shelf');
      expect(note.photos, [hash]);
      expect(note.photosBeside, [hash]);
    });
  });

  group('in a field', () {
    const mine =
        'a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1';

    /// A field of formats holding [text], the Note's photos [mine].
    Future<TagTextController> pumpField(
      WidgetTester tester,
      String text, {
      bool markdown = true,
      Future<List<String>> Function(Offset at)? onImage,
      VoidCallback? onFormatted,
    }) async {
      tester.view.physicalSize = const Size(1400, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final controller = TagTextController(text: text, hideMarks: true)
        ..markdown = markdown
        ..photos = const [mine];
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        PhotoScope(
          photos: FakePhotos(),
          bytes: (_) => onePixelPng,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: ListView(
                children: [
                  TwoRowTextField(
                    controller: controller,
                    twoRows: true,
                    boxes: true,
                    formats: true,
                    onImage: onImage,
                    onFormatted: onFormatted,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return controller;
    }

    Future<void> menu(WidgetTester tester, String item) async {
      await tester.tap(find.byType(TextImage));
      await tester.pumpAndSettle();
      await tester.tap(key(item));
      await tester.pumpAndSettle();
    }

    testWidgets('an image shows in place of its line; Move up and Move '
        'down pass the line above and under it', (tester) async {
      final field = await pumpField(tester, 'A\n${line(mine)}\nB');
      expect(find.byType(TextImage), findsOneWidget);
      // Its source is never seen.
      final shown = tester
          .state<EditableTextState>(find.byType(EditableText))
          .buildTextSpan()
          .toPlainText(includeSemanticsLabels: false);
      expect(shown, isNot(contains('photo:')));

      await menu(tester, 'text-image-down');
      expect(field.text, 'A\nB\n${line(mine)}');

      // At the bottom it goes no further down.
      await tester.tap(find.byType(TextImage));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<PopupMenuItem<TextImageAction>>(key('text-image-down'))
            .enabled,
        isFalse,
      );
      await tester.tap(key('text-image-up'));
      await tester.pumpAndSettle();
      expect(field.text, 'A\n${line(mine)}\nB');
    });

    testWidgets('the cursor passes an image as one block', (tester) async {
      final field = await pumpField(tester, 'A\n${line(mine)}\nB');
      field.selection = const TextSelection.collapsed(offset: 5);
      expect(field.selection.baseOffset, anyOf(2, 2 + line(mine).length));
    });

    testWidgets('Image puts each photo picked in at the cursor; a plain '
        'text becomes formatted', (tester) async {
      var formatted = 0;
      final field = await pumpField(
        tester,
        'Shelf',
        markdown: false,
        onImage: (_) async => const [mine],
        onFormatted: () => formatted++,
      );
      await tester.showKeyboard(find.byType(TextField));
      tester.view.viewInsets = const FakeViewPadding(bottom: 600);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      field.selection = const TextSelection.collapsed(offset: 0);
      await tester.pump();

      await tester.tap(key('format-image'));
      await tester.pumpAndSettle();

      expect(field.text, '${line(mine)}\nShelf');
      expect(field.markdown, isTrue);
      expect(formatted, 1);
      expect(find.byType(TextImage), findsOneWidget);
    });
  });

  group('an edit keeps an image whole', () {
    const hash =
        'b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2';
    final image = line(hash);

    TextEditingValue at(String text, int offset) => TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: offset),
    );

    test('a key deleting into it takes its line', () {
      final text = 'A\n$image\nB';
      final end = 2 + image.length;
      final kept = keepTables(
        at(text, end),
        at(text.replaceRange(end - 1, end, ''), end - 1),
      );
      expect(kept.asked, isNull);
      expect(kept.value.text, 'A\nB');
    });

    test('what is typed right after it goes on a line of its own', () {
      final text = 'A\n$image';
      final kept = keepTables(
        at(text, text.length),
        at('${text}x', text.length + 1),
      );
      expect(kept.value.text, 'A\n$image\nx');
    });
  });

  group('where a text is read', () {
    const mine =
        'c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3';
    const wide =
        'd4d4d4d4d4d4d4d4d4d4d4d4d4d4d4d4d4d4d4d4d4d4d4d4d4d4d4d4d4d4d4d4';
    const other =
        'e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5';

    Future<void> pumpText(
      WidgetTester tester,
      String text, {
      required List<String> photos,
      required Map<String, Uint8List> bytes,
      double width = 300,
    }) async {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        PhotoScope(
          photos: FakePhotos(),
          bytes: (hash) => bytes[hash],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: width,
                  child: MarkedText(
                    text,
                    format: TextFormats.markdown,
                    photos: photos,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a photo the Note lacks shows as a placeholder, even where '
        'this Device keeps its file', (tester) async {
      await pumpText(
        tester,
        'Before\n${line(other, 'shelf')}\n${line(other)}',
        photos: const [mine],
        // Another Note's photo is on this Device: it never shows here.
        bytes: {mine: onePixelPng, other: onePixelPng},
      );
      expect(key('text-image-missing'), findsNWidgets(2));
      expect(find.text('shelf'), findsOneWidget);
      expect(find.text('Photo not here yet'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('a photo whose file is not here yet shows as a placeholder', (
      tester,
    ) async {
      await pumpText(tester, line(mine), photos: const [mine], bytes: const {});
      expect(key('text-image-missing'), findsOneWidget);
      expect(find.text('Photo not here yet'), findsOneWidget);
    });

    testWidgets('a photo is as wide as its pixels, never wider than the '
        'column', (tester) async {
      final (small, large) = (await tester.runAsync(
        () async => (await png(100, 50), await png(1000, 500)),
      ))!;
      await pumpText(
        tester,
        'Before\n${line(mine)}\n${line(wide)}\nAfter',
        photos: const [mine, wide],
        bytes: {mine: small, wide: large},
      );
      // Decoding runs outside the test's fake time.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pumpAndSettle();
      Size sizeOf(int at) => tester.getSize(
        find.descendant(
          of: key('text-image-$at'),
          matching: find.byType(Image),
        ),
      );
      expect(sizeOf(1).width, 100);
      expect(sizeOf(1).height, 50);
      expect(sizeOf(2).width, 300);
      expect(sizeOf(2).height, 150);
    });

    testWidgets('a tap on a photo opens it full screen', (tester) async {
      await pumpText(
        tester,
        line(mine),
        photos: const [mine],
        bytes: {mine: onePixelPng},
      );
      await tester.tap(find.byType(TextImage));
      await tester.pumpAndSettle();
      expect(find.byType(PhotoViewerScreen), findsOneWidget);
    });
  });
}

/// A PNG of [width] × [height] pixels in one colour.
Future<Uint8List> png(int width, int height) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const Color(0xFF336699),
  );
  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}
