import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/doodles.dart';
import 'package:oldbrainfix/src/text_marks_view.dart';
import 'package:oldbrainfix/src/two_row_text_field.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

/// Doodles (obf-1184, ADR 0061): a ring around words and an arrow from
/// some words to others, written into the text as a doodle's span by the
/// bar's Ring and Arrow, taken off again with them, and drawn over the
/// words where they are laid out, so they go with them when the text
/// wraps otherwise.
void main() {
  Finder key(String value) => find.byKey(ValueKey(value));

  Widget app(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );

  /// A field formatting [text] with the keyboard up, wide enough for
  /// every button of the bar.
  Future<TagTextController> pumpField(
    WidgetTester tester,
    String text, {
    bool markdown = false,
    VoidCallback? onFormatted,
  }) async {
    tester.view.physicalSize = const Size(1400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = TagTextController(text: text)..markdown = markdown;
    await tester.pumpWidget(
      app(
        ListView(
          children: [
            TwoRowTextField(
              controller: controller,
              twoRows: true,
              formats: true,
              onFormatted: onFormatted,
            ),
          ],
        ),
      ),
    );
    await tester.showKeyboard(find.byType(TextField));
    tester.view.viewInsets = const FakeViewPadding(bottom: 600);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    return controller;
  }

  /// Where the characters [start] to [end] of the field's text are drawn,
  /// on the screen.
  Offset wordInField(WidgetTester tester, int start, int end) {
    final editable = tester
        .state<EditableTextState>(
          find.descendant(
            of: find.byType(TextField),
            matching: find.byType(EditableText),
          ),
        )
        .renderEditable;
    final box = editable
        .getBoxesForSelection(
          TextSelection(baseOffset: start, extentOffset: end),
        )
        .first
        .toRect();
    return editable.localToGlobal(box.center);
  }

  /// The doodle layer of the field.
  RenderDoodles fieldLayer(WidgetTester tester) =>
      tester.renderObject<RenderDoodles>(
        find.ancestor(
          of: find.byType(TextField),
          matching: find.byType(DoodleLayer),
        ),
      );

  group('the bar', () {
    testWidgets('Ring puts a ring around the word at the cursor, a plain '
        'text becoming formatted, and takes it off again', (tester) async {
      var formatted = 0;
      final controller = await pumpField(
        tester,
        'Buy milk',
        onFormatted: () => formatted++,
      );
      controller.selection = const TextSelection.collapsed(offset: 6);
      await tester.pumpAndSettle();

      await tester.tap(key('format-ring'));
      await tester.pumpAndSettle();
      expect(controller.text, 'Buy [milk]{.ring}');
      expect(controller.markdown, isTrue);
      expect(formatted, 1);
      // Drawn over the field around its word.
      final layer = fieldLayer(tester);
      final drawn = layer.drawn;
      expect(drawn.single.doodle, isA<MarkdownRing>());
      expect(
        drawn.single.words.single.contains(
          layer.globalToLocal(wordInField(tester, 5, 9)),
        ),
        isTrue,
      );

      // In its words the button takes it off.
      controller.selection = const TextSelection.collapsed(offset: 7);
      await tester.pumpAndSettle();
      await tester.tap(key('format-ring'));
      await tester.pumpAndSettle();
      expect(controller.text, 'Buy milk');
    });

    testWidgets('Arrow starts at the word at the cursor and ends at the '
        'words tapped next; Cancel stops it', (tester) async {
      final controller = await pumpField(tester, 'Mama calls Papa');
      controller.selection = const TextSelection.collapsed(offset: 2);
      await tester.pumpAndSettle();

      await tester.tap(key('format-arrow'));
      await tester.pumpAndSettle();
      // What to do next in the bar's place.
      expect(key('doodle-arrow-hint'), findsOneWidget);
      expect(find.text('Tap the words the arrow points to'), findsOneWidget);
      expect(key('format-bar'), findsNothing);
      expect(controller.text, 'Mama calls Papa');

      await tester.tapAt(wordInField(tester, 11, 15));
      await tester.pumpAndSettle();
      expect(controller.text, '[Mama]{.from-1} calls [Papa]{.to-1}');
      expect(controller.markdown, isTrue);
      expect(key('doodle-arrow-hint'), findsNothing);
      expect(key('format-bar'), findsOneWidget);
      expect(fieldLayer(tester).drawn.single.doodle, isA<MarkdownArrow>());

      // Cancel: the next tap is only a tap.
      final text = controller.text;
      controller.selection = const TextSelection.collapsed(offset: 24);
      await tester.pumpAndSettle();
      await tester.tap(key('format-arrow'));
      await tester.pumpAndSettle();
      // In words an arrow ends at, Arrow asks first.
      await tester.tap(key('doodle-arrow-new'));
      await tester.pumpAndSettle();
      expect(key('doodle-arrow-hint'), findsOneWidget);
      await tester.tap(key('doodle-arrow-cancel'));
      await tester.pumpAndSettle();
      expect(key('doodle-arrow-hint'), findsNothing);
      controller.selection = const TextSelection.collapsed(offset: 2);
      await tester.pumpAndSettle();
      expect(controller.text, text);
    });

    testWidgets('an arrow whose end is tapped on its start keeps waiting; '
        'typing stops it', (tester) async {
      final controller = await pumpField(tester, 'Mama calls Papa');
      controller.selection = const TextSelection.collapsed(offset: 2);
      await tester.pumpAndSettle();
      await tester.tap(key('format-arrow'));
      await tester.pumpAndSettle();

      controller.selection = const TextSelection.collapsed(offset: 3);
      await tester.pumpAndSettle();
      expect(controller.text, 'Mama calls Papa');
      expect(key('doodle-arrow-hint'), findsOneWidget);

      controller.value = const TextEditingValue(
        text: 'Mama calls Papa!',
        selection: TextSelection.collapsed(offset: 16),
      );
      await tester.pumpAndSettle();
      expect(key('doodle-arrow-hint'), findsNothing);
      expect(controller.text, 'Mama calls Papa!');
    });

    testWidgets('in the words of an arrow Arrow offers to take it off, at '
        'the finger', (tester) async {
      final controller = await pumpField(
        tester,
        '[Mama]{.from-1} calls [Papa]{.to-1}',
        markdown: true,
      );
      controller.selection = const TextSelection.collapsed(offset: 24);
      await tester.pumpAndSettle();

      final finger = tester.getCenter(key('format-arrow'));
      await tester.tap(key('format-arrow'));
      await tester.pumpAndSettle();
      expect(key('doodle-arrow-new'), findsOneWidget);
      expect(find.text('Remove the arrow from “Mama”'), findsOneWidget);
      expect(
        (tester.getCenter(key('doodle-arrow-remove-1')) - finger).distance,
        lessThan(200),
      );
      await tester.tap(key('doodle-arrow-remove-1'));
      await tester.pumpAndSettle();
      expect(controller.text, 'Mama calls Papa');
      expect(key('doodle-arrow-hint'), findsNothing);
    });
  });

  group('drawn while read', () {
    Future<void> pumpText(WidgetTester tester, String text, double width) =>
        tester.pumpWidget(
          app(
            Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: MarkedText(text, format: TextFormats.markdown),
              ),
            ),
          ),
        );

    /// Where the characters [start] to [end] of the line drawn are, in the
    /// doodle layer's place, one rectangle for each line they take.
    List<Rect> wordsIn(WidgetTester tester, Finder line, int start, int end) {
      final paragraph = tester.renderObject<RenderParagraph>(line);
      final layer = tester.renderObject<RenderDoodles>(
        find.byType(DoodleLayer),
      );
      final transform = paragraph.getTransformTo(layer);
      return [
        for (final box in paragraph.getBoxesForSelection(
          TextSelection(baseOffset: start, extentOffset: end),
        ))
          MatrixUtils.transformRect(transform, box.toRect()),
      ];
    }

    testWidgets('a ring goes with its word when the text wraps otherwise', (
      tester,
    ) async {
      const text =
          'Some words come before the [milk]{.ring} and more words after';
      const shown = 'Some words come before the milk and more words after';
      final milk = shown.indexOf('milk');
      final rects = <Rect>[];
      for (final width in [700.0, 120.0]) {
        await pumpText(tester, text, width);
        await tester.pumpAndSettle();
        final drawn = tester
            .renderObject<RenderDoodles>(find.byType(DoodleLayer))
            .drawn;
        final word = wordsIn(tester, find.byType(RichText), milk, milk + 4);
        expect(drawn.single.doodle, isA<MarkdownRing>());
        expect(drawn.single.words.single, word.single, reason: '$width');
        // The ring is around the word, its corners inside it.
        final ring = drawn.single.path;
        final inside = word.single.deflate(0.5);
        for (final corner in [
          inside.topLeft,
          inside.topRight,
          inside.bottomLeft,
          inside.bottomRight,
        ]) {
          expect(ring.contains(corner), isTrue, reason: '$width $corner');
        }
        rects.add(word.single);
      }
      // Wrapped, the word lies on another line.
      expect(rects[1].top, greaterThan(rects[0].top));
    });

    testWidgets('an arrow goes from its start to its end on another line', (
      tester,
    ) async {
      await pumpText(tester, '[Mama]{.from-1} calls\n\n[Papa]{.to-1}', 400);
      await tester.pumpAndSettle();
      final drawn = tester
          .renderObject<RenderDoodles>(find.byType(DoodleLayer))
          .drawn;
      expect(drawn.single.doodle, isA<MarkdownArrow>());
      final lines = find.byType(RichText);
      final mama = wordsIn(tester, lines.at(0), 0, 4).single;
      final papa = wordsIn(tester, lines.at(1), 0, 4).single;
      expect(drawn.single.words, [mama, papa]);
      final path = drawn.single.path.getBounds();
      expect(path.top, lessThan(papa.top));
      expect(path.bottom, greaterThan(mama.bottom));
    });

    testWidgets('an arrow missing an end draws nothing', (tester) async {
      await pumpText(tester, '[Mama]{.from-1} calls [Papa]{.ring}', 400);
      await tester.pumpAndSettle();
      final drawn = tester
          .renderObject<RenderDoodles>(find.byType(DoodleLayer))
          .drawn;
      expect(drawn.single.doodle, isA<MarkdownRing>());

      await pumpText(tester, '[Mama]{.from-1} calls Papa', 400);
      await tester.pumpAndSettle();
      expect(find.byType(DoodleLayer), findsNothing);
      expect(find.text('Mama calls Papa'), findsOneWidget);
    });
  });
}
