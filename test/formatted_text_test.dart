import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/note_card.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix/src/text_marks_view.dart';
import 'package:oldbrainfix/src/two_row_text_field.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'add_a_part.dart';
import 'open_capture.dart';

/// Formatted text (#127, ADR 0033): drawn formatted on cards, in Sections
/// and in the editor, whose bar above the keyboard formats the selection
/// or the word at the cursor; a plain text becomes formatted at its first
/// format, a typed shortcut or a paste that uses one, and stays plain
/// otherwise. Links open only to the web or e-mail.
void main() {
  late Store store;
  late Notes notes;

  setUpAll(initializeDateFormatting);

  setUp(() {
    store = Store.inMemory(clock: () => DateTime.utc(2026, 10, 30, 8))
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    notes = Notes(store);
  });
  tearDown(() => store.close());

  Finder key(String value) => find.byKey(ValueKey(value));

  /// Every span drawn under [of], depth first.
  List<InlineSpan> spansUnder(WidgetTester tester, Finder of) {
    final spans = <InlineSpan>[];
    for (final paragraph in tester.widgetList<RichText>(
      find.descendant(of: of, matching: find.byType(RichText)),
    )) {
      paragraph.text.visitChildren((span) {
        spans.add(span);
        return true;
      });
    }
    return spans;
  }

  /// The style of the span under [of] that shows exactly [text].
  TextStyle? styleOf(WidgetTester tester, Finder of, String text) => spansUnder(
    tester,
    of,
  ).whereType<TextSpan>().firstWhere((s) => s.text == text).style;

  /// The style of the span of the text field [of] that shows exactly
  /// [text].
  TextStyle? fieldStyleOf(WidgetTester tester, Finder of, String text) {
    final spans = <TextSpan>[];
    tester.state<EditableTextState>(of).buildTextSpan().visitChildren((span) {
      if (span is TextSpan) spans.add(span);
      return true;
    });
    return spans.firstWhere((s) => s.text == text).style;
  }

  /// Everything drawn under [of] as one string.
  String shownUnder(WidgetTester tester, Finder of) => [
    for (final paragraph in tester.widgetList<RichText>(
      find.descendant(of: of, matching: find.byType(RichText)),
    ))
      paragraph.text.toPlainText(includeSemanticsLabels: false),
  ].join('|');

  /// The line drawn that shows exactly [shown].
  Finder lineOf(WidgetTester tester, String shown) => find.byWidgetPredicate(
    (w) =>
        w is RichText &&
        w.text.toPlainText(includeSemanticsLabels: false) == shown,
  );

  group('drawn formatted', () {
    final opened = <Uri>[];

    Future<void> pump(
      WidgetTester tester,
      String text, {
      String format = TextFormats.markdown,
      List<ShownBox>? boxes,
      BoxTicking? ticking,
      TagSearch? onSearch,
      int? start,
      int? end,
      int? maxLines,
      ThemeData? theme,
    }) async {
      opened.clear();
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: LinkOpenScope(
              onOpen: (address) async => opened.add(address),
              child: TagSearchScope(
                onSearch: onSearch,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: MarkedText(
                    text,
                    key: const ValueKey('text'),
                    format: format,
                    start: start,
                    end: end,
                    maxLines: maxLines,
                    style: const TextStyle(fontSize: 16),
                    boxes: boxes,
                    ticking: ticking,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final text = find.byKey(const ValueKey('text'));

    testWidgets('each format shows without its marks', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(
        tester,
        '# Big\n## Small\n**bold** *italic* ~~gone~~ `x*y`\n> said\n\nend',
      );
      expect(styleOf(tester, text, 'Big')?.fontSize, 16 * heading1Scale);
      expect(styleOf(tester, text, 'Big')?.fontWeight, headingWeight);
      expect(styleOf(tester, text, 'Small')?.fontSize, 16 * heading2Scale);
      expect(styleOf(tester, text, 'bold')?.fontWeight, FontWeight.bold);
      expect(styleOf(tester, text, 'italic')?.fontStyle, FontStyle.italic);
      expect(
        styleOf(tester, text, 'gone')?.decoration,
        TextDecoration.lineThrough,
      );
      final code = styleOf(tester, text, 'x*y');
      expect(code?.fontFamily, 'monospace');
      expect(code?.backgroundColor, isNotNull);
      expect(styleOf(tester, text, 'said'), isNotNull);
      final shown = shownUnder(tester, text);
      expect(shown, isNot(contains('**')));
      expect(shown, isNot(contains('#')));
      expect(shown, isNot(contains('~~')));
      expect(shown, isNot(contains('>')));
      // A blank line reads as room, not as a line (#327).
      final lines = tester.widgetList<RichText>(
        find.descendant(of: text, matching: find.byType(RichText)),
      );
      expect(lines.length, 5);
      expect(
        tester.getTopLeft(lineOf(tester, 'end')).dy -
            tester.getBottomLeft(lineOf(tester, 'said')).dy,
        blankGap * 16,
      );
      // A heading is read as one.
      expect(
        tester.getSemantics(find.text('Big', findRichText: true)),
        isSemantics(isHeader: true),
      );
      semantics.dispose();
    });

    testWidgets('underline, a text colour in the theme\'s shade and a '
        'font size show without their marks (obf-1181)', (tester) async {
      await pump(
        tester,
        '# Big [up]{.large}\n++under++ [red]{.red .large} '
        '[a [b]{.small} c]{.blue .x-large}',
      );
      expect(
        styleOf(tester, text, 'under')?.decoration,
        TextDecoration.underline,
      );
      final red = styleOf(tester, text, 'red');
      expect(red?.color, const Color(0xFFA31515));
      expect(red?.fontSize, 16 * 1.25);
      // The innermost wins, a step from the words around the outer span.
      expect(styleOf(tester, text, 'a ')?.fontSize, 16 * 1.5);
      expect(styleOf(tester, text, 'b')?.fontSize, 16 * 0.85);
      expect(styleOf(tester, text, 'b')?.color, const Color(0xFF0D47A1));
      // In a heading, a step from the heading's size.
      expect(styleOf(tester, text, 'up')?.fontSize, 16 * heading1Scale * 1.25);
      final shown = shownUnder(tester, text);
      expect(shown, isNot(contains('++')));
      expect(shown, isNot(contains('{')));
      expect(shown, isNot(contains('[')));

      // The dark theme draws the dark shade.
      await pump(
        tester,
        '[red]{.red}',
        theme: ThemeData(brightness: Brightness.dark),
      );
      await tester.pumpAndSettle();
      expect(styleOf(tester, text, 'red')?.color, const Color(0xFFFF9A9A));

      // A compact card's line keeps one size, as its heading does.
      await pump(tester, '[big]{.red .large}', maxLines: 2);
      expect(styleOf(tester, text, 'big')?.fontSize, isNot(16 * 1.25));
    });

    testWidgets('a highlight shows its ground in the theme\'s shade '
        'behind words that keep their colour, without its marks '
        '(obf-1182)', (tester) async {
      await pump(tester, 'buy ==milk== and ==[oat]{.red} x=={.green} now');
      expect(
        styleOf(tester, text, 'milk')?.backgroundColor,
        const Color(0xFFFFF176),
      );
      final oat = styleOf(tester, text, 'oat');
      expect(oat?.backgroundColor, const Color(0xFFC5E1A5));
      expect(oat?.color, const Color(0xFFA31515));
      expect(
        styleOf(tester, text, ' x')?.backgroundColor,
        const Color(0xFFC5E1A5),
      );
      expect(styleOf(tester, text, ' now')?.backgroundColor, isNull);
      final shown = shownUnder(tester, text);
      expect(shown, isNot(contains('==')));
      expect(shown, isNot(contains('{')));

      // A compact card's line shows it too.
      await pump(tester, 'buy ==milk=={.pink}', maxLines: 2);
      expect(
        styleOf(tester, text, 'milk')?.backgroundColor,
        const Color(0xFFF8BBD0),
      );

      // The dark theme draws the dark shade.
      await pump(
        tester,
        'buy ==milk== and ==oat=={.green} now',
        theme: ThemeData(brightness: Brightness.dark),
      );
      await tester.pumpAndSettle();
      expect(
        styleOf(tester, text, 'milk')?.backgroundColor,
        const Color(0xFF6B5B00),
      );
      expect(
        styleOf(tester, text, 'oat')?.backgroundColor,
        const Color(0xFF2E5E30),
      );
    });

    testWidgets('a list shows bullets and its numbers counted on, one '
        'level in', (tester) async {
      await pump(tester, '- milk\n  - oat\n1. one\n1. two\n  1. inner');
      final shown = shownUnder(tester, text);
      expect(shown, contains('•|milk'));
      expect(shown, contains('◦|oat'));
      expect(shown, contains('1.|one'));
      expect(shown, contains('2.|two'));
      expect(shown, contains('1.|inner'));
      expect(shown, isNot(contains('- ')));
      expect(
        tester.getTopLeft(find.text('◦')).dx,
        greaterThan(tester.getTopLeft(find.text('•')).dx),
      );
    });

    testWidgets('a list nests three levels, a fourth on the third '
        '(obf-1187)', (tester) async {
      await pump(
        tester,
        '- a\n  - b\n    - c\n      - d\n1. one\n   1. sub\n      1. deep',
      );
      final shown = shownUnder(tester, text);
      expect(shown, contains('•|a'));
      expect(shown, contains('◦|b'));
      expect(shown, contains('▪|c'));
      expect(shown, contains('▪|d'));
      expect(shown, contains('1.|sub'));
      expect(shown, contains('1.|deep'));
      final third = tester.getTopLeft(find.text('▪').first).dx;
      expect(third, greaterThan(tester.getTopLeft(find.text('◦')).dx));
      expect(tester.getTopLeft(find.text('▪').last).dx, third);
    });

    testWidgets('a plain text shows as written', (tester) async {
      await pump(tester, '# not\n**kept**', format: TextFormats.plain);
      expect(find.text('# not\n**kept**'), findsOneWidget);
    });

    test('a compact card starts a text opening with a code block at its '
        'first line', () {
      const source = '```sh\n\n  echo hi\n```\nmore';
      expect(NoteCard.firstLine(source), (0, 5));
      final (start, end) = NoteCard.firstLine(source, formatted: true);
      expect(source.substring(start, end), 'echo hi');
    });

    testWidgets('a compact line keeps the size of the text', (tester) async {
      const source = '# Big title\nmore';
      final (start, end) = NoteCard.firstLine(source);
      await pump(tester, source, start: start, end: end, maxLines: 1);
      expect(shownUnder(tester, text), 'Big title');
      expect(styleOf(tester, text, 'Big title')?.fontSize, 16);
      expect(styleOf(tester, text, 'Big title')?.fontWeight, headingWeight);
    });

    testWidgets('a formatted text reads calm: its lines 1.5 high, room '
        'between them by their kinds, code on a light tint just behind its '
        'words (#327)', (tester) async {
      await pump(
        tester,
        '# Head\nfirst\nsecond\n- one\n- two\n\nafter `F28` it',
      );
      double gap(String above, String below) =>
          tester.getTopLeft(lineOf(tester, below)).dy -
          tester.getBottomLeft(lineOf(tester, above)).dy;
      // Every line at least 1.5 times its font's size high.
      final first = tester.widget<RichText>(lineOf(tester, 'first'));
      expect(first.strutStyle?.height, formattedLineHeight);
      expect(tester.getSize(lineOf(tester, 'first')).height, 16 * 1.5);
      // Less after a heading, half the size between paragraphs, little
      // between items, a blank line's size for a blank line.
      expect(gap('Head', 'first'), closeTo(0.3 * 16, 0.01));
      expect(gap('first', 'second'), 0.5 * 16);
      expect(gap('second', 'one'), 0.5 * 16);
      expect(gap('one', 'two'), closeTo(0.2 * 16, 0.01));
      expect(gap('two', 'after F28 it'), blankGap * 16);
      // Code: fixed width, a little smaller, on a light tint of the
      // text's colour, its tint only as high as its words, not the line.
      final code = styleOf(tester, text, 'F28');
      final scheme = Theme.of(tester.element(text)).colorScheme;
      expect(code?.fontFamily, 'monospace');
      expect(code?.fontSize, 16 * codeScale);
      expect(code?.height, codeLineHeight);
      expect(code?.backgroundColor, codeTint(scheme));
      expect(code?.backgroundColor?.a, closeTo(codeTintAlpha, 0.001));
      final paragraph = tester.renderObject<RenderParagraph>(
        lineOf(tester, 'after F28 it'),
      );
      // Its line no higher than the others.
      expect(paragraph.size.height, 16 * 1.5);
    });

    testWidgets('a link to the web or e-mail opens; any other stays text', (
      tester,
    ) async {
      await pump(
        tester,
        '[site](https://example.org/a) [mail](MAILTO:a@b.c) '
        '[app](intent://x) [file](file:///etc/passwd) [js](javascript:x)',
      );
      final linked = spansUnder(tester, text)
          .whereType<TextSpan>()
          .where((s) => s.recognizer != null)
          .map((s) => s.text)
          .toList();
      expect(linked, ['site', 'mail']);
      // A finger on the start of the text: on "site".
      final paragraph = find
          .descendant(of: text, matching: find.byType(RichText))
          .first;
      await tester.tapAt(tester.getTopLeft(paragraph) + const Offset(6, 8));
      await tester.pump();
      expect(opened, [Uri.parse('https://example.org/a')]);
      expect(
        styleOf(tester, text, 'site')?.decoration,
        TextDecoration.underline,
      );
      for (final inert in ['app', 'file', 'js']) {
        expect(
          styleOf(tester, text, inert)?.decoration,
          isNot(TextDecoration.underline),
        );
      }
      final mail = spansUnder(
        tester,
        text,
      ).whereType<TextSpan>().firstWhere((s) => s.text == 'mail');
      (mail.recognizer! as TapGestureRecognizer).onTap!();
      await tester.pump();
      expect(opened, [
        Uri.parse('https://example.org/a'),
        Uri.parse('MAILTO:a@b.c'),
      ]);
    });

    testWidgets('a bare web address opens with a tap, in a plain and a '
        'formatted text, never in code or a link (#222)', (tester) async {
      List<String?> linked() => spansUnder(tester, text)
          .whereType<TextSpan>()
          .where((s) => s.recognizer != null)
          .map((s) => s.text)
          .toList();
      final tags = find.byWidgetPredicate(
        (w) => w.key is ValueKey<String> && '${w.key}'.contains("'tag-"),
      );
      await pump(
        tester,
        'see https://x.org/a?#b. ☐ #tag',
        format: TextFormats.plain,
        onSearch: (_, _) {},
      );
      expect(linked(), ['https://x.org/a?#b']);
      expect(
        styleOf(tester, text, 'https://x.org/a?#b')?.decoration,
        TextDecoration.underline,
      );
      // The tag inside it is none.
      expect(tags, findsOneWidget);
      await tester.tapOnText(find.textRange.ofSubstring('x.org/a'));
      await tester.pump();
      expect(opened, [Uri.parse('https://x.org/a?#b')]);

      await pump(
        tester,
        '`https://a.org` [l](https://b.org) **https://c.org**, #t\n'
        '```\nhttps://d.org\n```\n| https://e.org | b |\n|---|---|',
        onSearch: (_, _) {},
      );
      expect(linked(), ['l', 'https://c.org', 'https://e.org']);
      await tester.tapOnText(find.textRange.ofSubstring('c.org'));
      await tester.pump();
      expect(opened, [Uri.parse('https://c.org')]);

      await pump(tester, 'https://x.org', format: TextFormats.code);
      expect(linked(), isEmpty);
    });

    testWidgets('boxes stay buttons and tags stay links inside it', (
      tester,
    ) async {
      final store = Store.inMemory();
      addTearDown(store.close);
      final notes = Notes(store);
      final id = notes
          .capture(
            '# Plan #Garten\n- ☐ **seeds** for #Beet\n`#code ✅` '
            '[#tag](https://x.y)',
            format: TextFormats.markdown,
          )
          .id;
      final note = notes.byId(id)!;
      // The one in code is none.
      final box = note.boxes.single;
      var ticked = 0;
      final searched = <String>[];
      await pump(
        tester,
        note.shownText,
        boxes: note.boxes,
        ticking: BoxTicking(
          notes: notes,
          entity: id,
          ticks: const {},
          mayTick: true,
          changed: () => ticked++,
        ),
        onSearch: (_, query) => searched.add(query),
      );
      await tester.tap(key('box-${box.id}'));
      await tester.pumpAndSettle();
      await tester.tap(key('box-done'));
      await tester.pumpAndSettle();
      expect(ticked, 1);
      expect(notes.byId(id)!.boxes.single.state, BoxState.done);

      // Tags in code and in a link's label are none of their own.
      final tags = find.byWidgetPredicate(
        (w) => w.key is ValueKey<String> && '${w.key}'.contains("'tag-"),
      );
      expect(tags, findsNWidgets(2));
      await tester.tap(key('tag-7'));
      expect(searched, ['#Garten']);
    });

    testWidgets('a code block shows its lines in monospace, read as '
        'nothing, without its fences', (tester) async {
      final store = Store.inMemory();
      addTearDown(store.close);
      final notes = Notes(store);
      // A language not known here, so in one colour (obf-1036).
      final id = notes
          .capture(
            '#a\n```txt\n**x** #tag ☐\n# no\n```\nafter',
            format: TextFormats.markdown,
          )
          .id;
      final note = notes.byId(id)!;
      expect(note.boxes, isEmpty);
      await pump(
        tester,
        note.shownText,
        boxes: note.boxes,
        onSearch: (_, _) {},
      );
      expect(key('code-1'), findsOneWidget);
      const content = '**x** #tag ☐\n# no';
      expect(styleOf(tester, text, content)?.fontFamily, 'monospace');
      final shown = shownUnder(tester, text);
      expect(shown, endsWith('#a|$content|after'));
      expect(shown, isNot(contains('`')));
      expect(shown, isNot(contains('txt')));
      final tags = find.byWidgetPredicate(
        (w) => w.key is ValueKey<String> && '${w.key}'.contains("'tag-"),
      );
      expect(tags, findsOneWidget);

      // A compact card shows its lines one by one.
      await pump(tester, note.shownText, maxLines: 1);
      expect(shownUnder(tester, text), '#a|**x** #tag ☐|# no|after');
      expect(styleOf(tester, text, '# no')?.fontFamily, 'monospace');
    });
  });

  group('on a card', () {
    Future<void> start(WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Search and browse'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('All Notes'));
      await tester.pumpAndSettle();
    }

    testWidgets('a formatted Note and its Section show formatted, a plain '
        'one as written', (tester) async {
      final id = notes
          .capture('## Shop\n- **milk**', format: TextFormats.markdown)
          .id;
      notes.amend(id, '*later*', format: TextFormats.markdown);
      notes.capture('plain **as is**');
      await start(tester);
      final cards = find.byType(NoteCard);
      final shown = shownUnder(tester, cards);
      expect(shown, contains('Shop'));
      expect(shown, contains('•|milk'));
      expect(shown, contains('later'));
      expect(shown, isNot(contains('## ')));
      expect(shown, contains('plain **as is**'));
      expect(styleOf(tester, cards, 'milk')?.fontWeight, FontWeight.bold);
      expect(styleOf(tester, cards, 'later')?.fontStyle, FontStyle.italic);
    });
  });

  group('a web address on a card (#222)', () {
    testWidgets('opens with a tap; a tap beside it switches the card and a '
        'long press opens the editor', (tester) async {
      final opened = <Uri>[];
      notes.capture('see https://x.org/a\nand more words here');
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        LinkOpenScope(
          onOpen: (address) async => opened.add(address),
          child: OldBrainFixApp(store: store),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Search and browse'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('All Notes'));
      await tester.pumpAndSettle();
      final compact = find.byKey(const ValueKey('note-first-line'));
      final link = find.textRange.ofSubstring('x.org/a');
      expect(compact, findsNothing);

      await tester.tapOnText(link);
      await tester.pumpAndSettle();
      expect(opened, [Uri.parse('https://x.org/a')]);
      expect(compact, findsNothing);

      await tester.tapOnText(find.textRange.ofSubstring('more words'));
      await tester.pumpAndSettle();
      expect(opened, hasLength(1));
      expect(compact, findsOneWidget);

      // The compact line shows it too.
      final range = link.evaluate().single;
      final box = range.renderObject
          .getBoxesForSelection(
            TextSelection(
              baseOffset: range.textRange.start,
              extentOffset: range.textRange.end,
            ),
          )
          .first;
      await tester.longPressAt(
        range.renderObject.localToGlobal(box.toRect().center),
      );
      await tester.pumpAndSettle();
      expect(find.byType(NoteEditorScreen), findsOneWidget);
      expect(opened, hasLength(1));
    });
  });

  group('Capture', () {
    Future<void> captureText(WidgetTester tester, String text) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await tester.pumpAndSettle();
      await openTextCapture(tester);
      await tester.enterText(find.byType(TextField), text);
      await saveCapture(tester);
    }

    testWidgets('a text that uses a format is kept formatted, and its card '
        'on the Agenda shows it so', (tester) async {
      await captureText(tester, '- milk\n- **oat**');
      final note = notes.all().single;
      expect(note.text, '- milk\n- **oat**');
      expect(note.textFormat, TextFormats.markdown);
      final card = find.byType(NoteCard);
      expect(shownUnder(tester, card), contains('•|milk'));
    });

    testWidgets('any other stays plain', (tester) async {
      await captureText(tester, 'call 2*3 people');
      expect(notes.all().single.textFormat, TextFormats.plain);
    });
  });

  group('the bar of formats', () {
    final bar = key('format-bar');

    /// A field with formats holding [text], the keyboard open.
    Future<TagTextController> pumpField(
      WidgetTester tester, {
      String text = '',
      bool twoRows = true,
      bool markdown = false,
      void Function()? onFormatted,
      ThemeData? theme,
    }) async {
      final controller = TagTextController(text: text, hideMarks: twoRows)
        ..markdown = markdown;
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: ListView(
              children: [
                TwoRowTextField(
                  controller: controller,
                  twoRows: twoRows,
                  boxes: true,
                  formats: true,
                  onFormatted: onFormatted,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.showKeyboard(find.byType(TextField));
      tester.view.viewInsets = const FakeViewPadding(bottom: 900);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      return controller;
    }

    Future<void> press(WidgetTester tester, String button) async {
      await tester.tap(key(button));
      await tester.pumpAndSettle();
    }

    /// Picks [kind] in Line kind's menu (obf-1189).
    Future<void> lineKind(WidgetTester tester, String kind) async {
      await press(tester, 'format-line-kind');
      await press(tester, 'format-line-$kind');
    }

    testWidgets('sits above the bottom row on the keyboard, ☐ first', (
      tester,
    ) async {
      await pumpField(tester, text: 'hello');
      expect(bar, findsOneWidget);
      final row = key('two-row-bar');
      expect(tester.getBottomLeft(bar).dy, tester.getTopLeft(row).dy);
      expect(
        tester.getTopLeft(key('two-row-insert-box')).dx,
        lessThan(tester.getTopLeft(key('format-bold')).dx),
      );
    });

    testWidgets('wraps the word at the cursor, which makes the text '
        'formatted, and unwraps it again', (tester) async {
      final semantics = tester.ensureSemantics();
      var formatted = 0;
      final controller = await pumpField(
        tester,
        text: 'buy milk now',
        onFormatted: () => formatted++,
      );
      controller.selection = const TextSelection.collapsed(offset: 6);
      await tester.pump();
      await press(tester, 'format-bold');
      expect(controller.text, 'buy **milk** now');
      expect(controller.markdown, isTrue);
      expect(formatted, 1);
      expect(
        tester.getSemantics(key('format-bold')),
        isSemantics(
          label: 'Bold',
          isButton: true,
          hasToggledState: true,
          isToggled: true,
        ),
      );
      expect(
        tester.getSemantics(key('format-italic')),
        isSemantics(
          label: 'Italic',
          isButton: true,
          hasToggledState: true,
          isToggled: false,
        ),
      );
      await press(tester, 'format-bold');
      expect(controller.text, 'buy milk now');
      // Formatted for good.
      expect(controller.markdown, isTrue);
      expect(formatted, 1);
      await press(tester, 'format-strike');
      expect(controller.text, 'buy ~~milk~~ now');
      semantics.dispose();
    });

    testWidgets('wraps a selection and formats the lines it touches', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final controller = await pumpField(tester, text: 'one two\nthree');
      controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 7,
      );
      await tester.pump();
      await press(tester, 'format-italic');
      expect(controller.text, '*one two*\nthree');
      controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 12,
      );
      await tester.pump();
      await lineKind(tester, 'bullets');
      expect(controller.text, '- *one two*\n- three');
      expect(
        tester.getSemantics(key('format-line-kind')),
        isSemantics(
          label: 'Line kind',
          value: 'Bulleted list',
          hasToggledState: true,
          isToggled: true,
        ),
      );
      // The first item has none above it to go under (obf-1187).
      await press(tester, 'format-indent');
      expect(controller.text, '- *one two*\n  - three');
      // In room at 800 px again since Line kind (obf-1189).
      await press(tester, 'format-outdent');
      expect(controller.text, '- *one two*\n- three');
      controller.selection = const TextSelection.collapsed(offset: 1);
      await tester.pump();
      await lineKind(tester, 'h1');
      expect(controller.text, '# *one two*\n- three');
      await lineKind(tester, 'h2');
      expect(controller.text, '## *one two*\n- three');
      await lineKind(tester, 'quote');
      expect(controller.text, '> *one two*\n- three');
      await lineKind(tester, 'numbers');
      expect(controller.text, '1. *one two*\n- three');
      controller.selection = const TextSelection.collapsed(offset: 17);
      await tester.pump();
      await press(tester, 'format-code');
      expect(controller.text, '1. *one two*\n- `three`');
      semantics.dispose();
    });

    testWidgets('Line kind shows the kind of the lines the cursor or the '
        'selection is on, Mixed for several (obf-1189)', (tester) async {
      final semantics = tester.ensureSemantics();
      final controller = await pumpField(
        tester,
        text: '# a\n- b\nc\n```\nd\n```',
        markdown: true,
      );
      Future<void> shows(
        int start,
        int end,
        String value,
        String? ticked,
      ) async {
        controller.selection = TextSelection(
          baseOffset: start,
          extentOffset: end,
        );
        await tester.pump();
        final reason = '$start-$end';
        expect(
          tester.getSemantics(key('format-line-kind')),
          isSemantics(
            label: 'Line kind',
            value: value,
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
          ),
          reason: reason,
        );
        await press(tester, 'format-line-kind');
        for (final kind in [
          'normal',
          'h1',
          'h2',
          'bullets',
          'numbers',
          'quote',
        ]) {
          expect(
            find.descendant(
              of: key('format-line-$kind'),
              matching: find.byIcon(Icons.check),
            ),
            kind == ticked ? findsOneWidget : findsNothing,
            reason: '$reason $kind',
          );
        }
        await tester.tapAt(Offset.zero);
        await tester.pumpAndSettle();
      }

      await shows(1, 1, 'Large heading', 'h1');
      await shows(5, 5, 'Bulleted list', 'bullets');
      await shows(8, 8, 'Normal text', 'normal');
      await shows(0, 5, 'Mixed', null);
      // A selection ending at a line's start leaves that line out.
      await shows(4, 8, 'Bulleted list', 'bullets');
      // A code block's lines take no kind.
      controller.selection = const TextSelection.collapsed(offset: 14);
      await tester.pump();
      expect(
        tester.getSemantics(key('format-line-kind')),
        isSemantics(
          label: 'Line kind',
          hasEnabledState: true,
          isEnabled: false,
        ),
      );
      expect(controller.text, '# a\n- b\nc\n```\nd\n```');
      semantics.dispose();
    });

    testWidgets('Line kind makes every line the selection touches one of '
        'the kind picked, keeps it when picked again, and Normal text takes '
        'it off (obf-1189)', (tester) async {
      final controller = await pumpField(tester, text: 'milk\nbread\neggs');
      controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 7,
      );
      await tester.pump();
      await lineKind(tester, 'bullets');
      expect(controller.text, '- milk\n- bread\neggs');
      expect(controller.markdown, isTrue);
      // A picker sets the kind: picked again, nothing changes.
      await lineKind(tester, 'bullets');
      expect(controller.text, '- milk\n- bread\neggs');
      await lineKind(tester, 'normal');
      expect(controller.text, 'milk\nbread\neggs');
    });

    testWidgets('Line kind Numbers numbers the lines, also lines of '
        'different kinds (obf-1189)', (tester) async {
      final controller = await pumpField(tester, text: 'one\ntwo\nthree');
      controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 13,
      );
      await tester.pump();
      await lineKind(tester, 'numbers');
      expect(controller.text, '1. one\n2. two\n3. three');
      controller.value = const TextEditingValue(
        text: '# a\n- b\nc',
        selection: TextSelection(baseOffset: 0, extentOffset: 9),
      );
      await tester.pump();
      await lineKind(tester, 'numbers');
      expect(controller.text, '1. a\n2. b\n3. c');
    });

    testWidgets('Code block puts the lines touched into a fence, drawn as '
        'code, and takes it off again', (tester) async {
      final semantics = tester.ensureSemantics();
      final controller = await pumpField(tester, text: 'a\nb\nc');
      controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 3,
      );
      await tester.pump();
      await press(tester, 'format-code-block');
      expect(controller.text, '```\na\nb\n```\nc');
      expect(controller.markdown, isTrue);
      expect(
        tester.getSemantics(key('format-code-block')),
        isSemantics(
          label: 'Code block',
          isButton: true,
          hasToggledState: true,
          isToggled: true,
        ),
      );
      final field = find.byType(EditableText);
      expect(fieldStyleOf(tester, field, 'a')?.fontFamily, 'monospace');
      expect(fieldStyleOf(tester, field, 'c')?.fontFamily, isNull);
      // Its fences are marks with the line break after them, drawn as
      // nothing on top.
      expect(fieldStyleOf(tester, field, '```\n')?.color, Colors.transparent);
      expect(fieldStyleOf(tester, field, '```\n')?.fontSize, 0.01);
      await press(tester, 'format-code-block');
      expect(controller.text, 'a\nb\nc');
      semantics.dispose();
    });

    testWidgets('asks for a link\'s address, taking one written without '
        'its kind as the web\'s', (tester) async {
      final controller = await pumpField(tester, text: 'see the site');
      controller.selection = const TextSelection.collapsed(offset: 10);
      await tester.pump();
      await press(tester, 'format-link');
      expect(find.text('Web or e-mail address'), findsOneWidget);
      await tester.enterText(key('link-address'), 'example.org');
      await press(tester, 'link-done');
      expect(controller.text, 'see the [site](https://example.org)');
      expect(controller.markdown, isTrue);

      // In the link: its address offered, an empty one removes it.
      controller.selection = const TextSelection.collapsed(offset: 11);
      await tester.pump();
      await press(tester, 'format-link');
      expect(find.text('https://example.org'), findsOneWidget);
      await tester.enterText(key('link-address'), '');
      await press(tester, 'link-done');
      expect(controller.text, 'see the site');
    });

    testWidgets('Underline wraps the word at the cursor in ++ and shows '
        'it underlined (obf-1181)', (tester) async {
      final semantics = tester.ensureSemantics();
      final controller = await pumpField(tester, text: 'buy milk now');
      controller.selection = const TextSelection.collapsed(offset: 6);
      await tester.pump();
      await press(tester, 'format-underline');
      expect(controller.text, 'buy ++milk++ now');
      expect(controller.markdown, isTrue);
      expect(
        tester.getSemantics(key('format-underline')),
        isSemantics(
          label: 'Underline',
          isButton: true,
          hasToggledState: true,
          isToggled: true,
        ),
      );
      final field = find.byType(EditableText);
      expect(
        fieldStyleOf(tester, field, 'milk')?.decoration,
        TextDecoration.underline,
      );
      await press(tester, 'format-underline');
      expect(controller.text, 'buy milk now');
      semantics.dispose();
    });

    testWidgets('Text colour and Font size open their choices at the '
        'finger and write a span, the bar showing them (obf-1181)', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final controller = await pumpField(tester, text: 'buy milk now');
      controller.selection = const TextSelection.collapsed(offset: 6);
      await tester.pump();
      expect(
        tester.getSemantics(key('format-colour')),
        isSemantics(
          label: 'Text colour',
          isButton: true,
          hasToggledState: true,
          isToggled: false,
        ),
      );
      final finger = tester.getCenter(key('format-colour'));
      await press(tester, 'format-colour');
      // Six colours and No colour, at the finger.
      for (final name in [
        'red',
        'orange',
        'green',
        'blue',
        'purple',
        'grey',
        'none',
      ]) {
        expect(key('format-colour-$name'), findsOneWidget, reason: name);
      }
      expect(find.text('No colour'), findsOneWidget);
      expect(
        (tester.getCenter(key('format-colour-red')) - finger).distance,
        lessThan(400),
      );
      await press(tester, 'format-colour-red');
      expect(controller.text, 'buy [milk]{.red} now');
      expect(controller.markdown, isTrue);
      expect(
        tester.getSemantics(key('format-colour')),
        isSemantics(hasToggledState: true, isToggled: true),
      );
      final field = find.byType(EditableText);
      expect(
        fieldStyleOf(tester, field, 'milk')?.color,
        const Color(0xFFA31515),
      );

      await press(tester, 'format-size');
      for (final name in ['small', 'normal', 'large', 'x-large']) {
        expect(key('format-size-$name'), findsOneWidget, reason: name);
      }
      await press(tester, 'format-size-large');
      expect(controller.text, 'buy [milk]{.red .large} now');
      expect(
        tester.getSemantics(key('format-size')),
        isSemantics(hasToggledState: true, isToggled: true),
      );

      // The menus tick what the cursor's words show.
      await press(tester, 'format-size');
      expect(
        find.descendant(
          of: key('format-size-large'),
          matching: find.byIcon(Icons.check),
        ),
        findsOneWidget,
      );
      await press(tester, 'format-size-normal');
      expect(controller.text, 'buy [milk]{.red} now');
      expect(
        tester.getSemantics(key('format-size')),
        isSemantics(hasToggledState: true, isToggled: false),
      );
      await press(tester, 'format-colour');
      expect(
        find.descendant(
          of: key('format-colour-red'),
          matching: find.byIcon(Icons.check),
        ),
        findsOneWidget,
      );
      await press(tester, 'format-colour-none');
      expect(controller.text, 'buy milk now');
      semantics.dispose();
    });

    testWidgets('the bar shows the innermost span\'s colour and size, as '
        'Markdown.styleAt tells', (tester) async {
      const written = '[a [b]{.blue} c]{.red .large}';
      final controller = await pumpField(tester, text: written, markdown: true);
      for (final at in [1, 4, 14]) {
        controller.selection = TextSelection.collapsed(offset: at);
        await tester.pump();
        final style = Markdown.styleAt(written, at, at);
        await press(tester, 'format-colour');
        expect(
          find.descendant(
            of: key('format-colour-${style.colour?.name ?? 'none'}'),
            matching: find.byIcon(Icons.check),
          ),
          findsOneWidget,
          reason: '$at',
        );
        await tester.tapAt(Offset.zero);
        await tester.pumpAndSettle();
        await press(tester, 'format-size');
        expect(
          find.descendant(
            of: key('format-size-${style.size?.mark ?? 'normal'}'),
            matching: find.byIcon(Icons.check),
          ),
          findsOneWidget,
          reason: '$at',
        );
        await tester.tapAt(Offset.zero);
        await tester.pumpAndSettle();
      }
      expect(controller.text, written);
    });

    testWidgets('Highlight opens its choices at the finger and writes '
        '==, the bar showing it and the field its ground (obf-1182)', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final controller = await pumpField(tester, text: 'buy milk now');
      controller.selection = const TextSelection.collapsed(offset: 6);
      await tester.pump();
      expect(
        tester.getSemantics(key('format-highlight')),
        isSemantics(
          label: 'Highlight',
          isButton: true,
          hasToggledState: true,
          isToggled: false,
        ),
      );
      final finger = tester.getCenter(key('format-highlight'));
      await press(tester, 'format-highlight');
      // Six colours and No highlight, at the finger.
      for (final name in [
        'yellow',
        'green',
        'blue',
        'pink',
        'orange',
        'purple',
        'none',
      ]) {
        expect(key('format-highlight-$name'), findsOneWidget, reason: name);
      }
      expect(find.text('No highlight'), findsOneWidget);
      expect(
        (tester.getCenter(key('format-highlight-yellow')) - finger).distance,
        lessThan(400),
      );
      await press(tester, 'format-highlight-yellow');
      expect(controller.text, 'buy ==milk== now');
      expect(controller.markdown, isTrue);
      expect(
        tester.getSemantics(key('format-highlight')),
        isSemantics(hasToggledState: true, isToggled: true),
      );
      final field = find.byType(EditableText);
      expect(
        fieldStyleOf(tester, field, 'milk')?.backgroundColor,
        const Color(0xFFFFF176),
      );
      expect(fieldStyleOf(tester, field, ' now')?.backgroundColor, isNull);

      // The menu ticks the one shown; another colour changes it.
      await press(tester, 'format-highlight');
      expect(
        find.descendant(
          of: key('format-highlight-yellow'),
          matching: find.byIcon(Icons.check),
        ),
        findsOneWidget,
      );
      await press(tester, 'format-highlight-green');
      expect(controller.text, 'buy ==milk=={.green} now');
      expect(
        fieldStyleOf(tester, field, 'milk')?.backgroundColor,
        const Color(0xFFC5E1A5),
      );
      await press(tester, 'format-highlight');
      expect(
        find.descendant(
          of: key('format-highlight-green'),
          matching: find.byIcon(Icons.check),
        ),
        findsOneWidget,
      );
      await press(tester, 'format-highlight-none');
      expect(controller.text, 'buy milk now');
      expect(
        tester.getSemantics(key('format-highlight')),
        isSemantics(hasToggledState: true, isToggled: false),
      );
      semantics.dispose();
    });

    testWidgets('the field draws a highlight\'s dark shade in the dark '
        'theme, its marks dimmed (obf-1182)', (tester) async {
      await pumpField(
        tester,
        text: 'buy ==milk=={.green} now',
        twoRows: false,
        markdown: true,
        theme: ThemeData(brightness: Brightness.dark),
      );
      final field = find.byType(EditableText);
      expect(
        fieldStyleOf(tester, field, 'milk')?.backgroundColor,
        const Color(0xFF2E5E30),
      );
      // The marks dimmed, off the ground.
      final scheme = ThemeData(brightness: Brightness.dark).colorScheme;
      for (final mark in ['==', '=={.green}']) {
        final style = fieldStyleOf(tester, field, mark);
        expect(style?.color, scheme.outline, reason: mark);
        expect(style?.backgroundColor, isNull, reason: mark);
      }
    });

    testWidgets('the bar shows the innermost highlight, as '
        'Markdown.highlightAt tells (obf-1182)', (tester) async {
      const written = '==a ==b=={.green} c==';
      expect(Markdown.highlightAt(written, 6, 6), MarkdownHighlight.green);
      final controller = await pumpField(tester, text: written, markdown: true);
      for (final at in [2, 6, 18]) {
        controller.selection = TextSelection.collapsed(offset: at);
        await tester.pump();
        final shown = Markdown.highlightAt(written, at, at);
        await press(tester, 'format-highlight');
        expect(
          find.descendant(
            of: key('format-highlight-${shown?.name ?? 'none'}'),
            matching: find.byIcon(Icons.check),
          ),
          findsOneWidget,
          reason: '$at',
        );
        await tester.tapAt(Offset.zero);
        await tester.pumpAndSettle();
      }
      expect(controller.text, written);
    });

    testWidgets('a narrow screen keeps the rest in ⋮, opened at the '
        'finger', (tester) async {
      tester.view.physicalSize = const Size(360, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final controller = await pumpField(tester, text: 'line');
      expect(key('format-more'), findsOneWidget);
      expect(key('format-outdent'), findsNothing);
      controller.selection = const TextSelection.collapsed(offset: 2);
      await tester.pump();
      await press(tester, 'format-more');
      await press(tester, 'format-code-block-more');
      expect(controller.text, '```\nline\n```');
      controller.selection = const TextSelection.collapsed(offset: 6);
      await tester.pump();
      await press(tester, 'format-more');
      await press(tester, 'format-code-block-more');
      expect(controller.text, 'line');
      controller.selection = const TextSelection.collapsed(offset: 2);
      await tester.pump();
      // Line kind has room before ⋮ (obf-1189).
      await press(tester, 'format-line-kind');
      await press(tester, 'format-line-quote');
      expect(controller.text, '> line');
      // A button with choices opens them where ⋮ was.
      controller.selection = const TextSelection.collapsed(offset: 4);
      await tester.pump();
      await press(tester, 'format-more');
      await press(tester, 'format-colour-more');
      await press(tester, 'format-colour-green');
      expect(controller.text, '> [line]{.green}');
      await press(tester, 'format-more');
      await press(tester, 'format-highlight-more');
      expect(key('format-highlight-yellow'), findsOneWidget);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();
    });

    testWidgets('Code shows on a narrow screen without ⋮', (tester) async {
      tester.view.physicalSize = const Size(360, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpField(tester, text: 'line');
      expect(key('format-code'), findsOneWidget);
      expect(
        tester.getTopRight(key('format-code')).dx,
        lessThanOrEqualTo(tester.getTopLeft(key('format-more')).dx),
      );
    });

    testWidgets('Code makes inline code of a selection in one line and a '
        'code block of lines or an empty line', (tester) async {
      final semantics = tester.ensureSemantics();
      final controller = await pumpField(tester, text: 'run ls -l now\nb');
      controller.selection = const TextSelection(
        baseOffset: 4,
        extentOffset: 9,
      );
      await tester.pump();
      await press(tester, 'format-code');
      expect(controller.text, 'run `ls -l` now\nb');
      expect(controller.markdown, isTrue);
      await press(tester, 'format-code');
      expect(controller.text, 'run ls -l now\nb');

      // Over two lines: a block around them.
      controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 15,
      );
      await tester.pump();
      await press(tester, 'format-code');
      expect(controller.text, '```\nrun ls -l now\nb\n```');
      expect(controller.selection, const TextSelection.collapsed(offset: 4));
      expect(
        tester.getSemantics(key('format-code')),
        isSemantics(hasToggledState: true, isToggled: true),
      );
      // In the block, Code takes its fences off.
      await press(tester, 'format-code');
      expect(controller.text, 'run ls -l now\nb');

      // On an empty line: an empty block, the cursor in its line.
      controller.value = const TextEditingValue(
        text: 'a\n\nb',
        selection: TextSelection.collapsed(offset: 2),
      );
      await tester.pump();
      await press(tester, 'format-code');
      expect(controller.text, 'a\n```\n\n```\nb');
      expect(controller.selection, const TextSelection.collapsed(offset: 6));
      await press(tester, 'format-code');
      expect(controller.text, 'a\n\nb');
      semantics.dispose();
    });

    testWidgets('a shortcut typed makes the text formatted; plain typing '
        'keeps it plain', (tester) async {
      final controller = await pumpField(tester);
      await tester.enterText(find.byType(TextField), 'buy 2*3');
      await tester.pump();
      expect(controller.markdown, isFalse);
      await tester.enterText(find.byType(TextField), 'buy 2*3 milk');
      expect(controller.markdown, isFalse);
      await tester.enterText(find.byType(TextField), 'buy 2*3 milk\n- ');
      await tester.pump();
      expect(controller.markdown, isTrue);
    });

    testWidgets('an inline shortcut ends where the cursor is', (tester) async {
      final controller = await pumpField(tester, text: 'it is *big');
      controller.selection = const TextSelection.collapsed(offset: 10);
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'it is *big*');
      await tester.pump();
      expect(controller.markdown, isTrue);
    });

    Future<void> paste(WidgetTester tester, String text) async {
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
      await tester
          .state<EditableTextState>(find.byType(EditableText))
          .pasteText(SelectionChangedCause.toolbar);
      await tester.pumpAndSettle();
    }

    testWidgets('a paste that uses a format makes the text formatted, as '
        'it is', (tester) async {
      final controller = await pumpField(tester, text: 'list 2*3*4: ');
      controller.selection = const TextSelection.collapsed(offset: 12);
      await tester.pump();
      await paste(tester, 'plain words');
      expect(controller.markdown, isFalse);
      await paste(tester, '\n- **milk**');
      expect(controller.text, 'list 2*3*4: plain words\n- **milk**');
      expect(controller.markdown, isTrue);
    });

    testWidgets('a task list item typed becomes a box at its space (#263)', (
      tester,
    ) async {
      final controller = await pumpField(tester);
      await tester.enterText(find.byType(TextField), '- ');
      await tester.pump();
      expect(controller.markdown, isTrue);
      await tester.enterText(find.byType(TextField), '- [ ]');
      await tester.pump();
      expect(controller.text, '- [ ]');
      await tester.enterText(find.byType(TextField), '- [ ] ');
      await tester.pump();
      expect(controller.text, '- ☐ ');
      expect(controller.selection, const TextSelection.collapsed(offset: 4));
      await tester.enterText(find.byType(TextField), '- ☐ milk\n1. [X] ');
      await tester.pump();
      expect(controller.text, '- ☐ milk\n1. ✅ ');
      expect(controller.selection, const TextSelection.collapsed(offset: 14));
    });

    testWidgets('Return carries a box on to the next line, splits its '
        'words, and ends the boxes on a line with its box alone '
        '(obf-1154)', (tester) async {
      final id = TextBoxes.encodeId('a7k2');
      final controller = await pumpField(tester, text: '- ☐$id milk');
      await tester.enterText(find.byType(TextField), '- ☐$id milk\n');
      await tester.pump();
      expect(controller.text, '- ☐$id milk\n- ☐ ');
      expect(
        controller.selection,
        TextSelection.collapsed(offset: controller.text.length),
      );
      await tester.enterText(find.byType(TextField), '${controller.text}\n');
      await tester.pump();
      expect(controller.text, '- ☐$id milk\n');
      expect(
        controller.selection,
        TextSelection.collapsed(offset: controller.text.length),
      );
      // In the middle of its words.
      controller.value = const TextEditingValue(
        text: '✅ milk and eggs',
        selection: TextSelection.collapsed(offset: 10),
      );
      await tester.pump();
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: '✅ milk and\n eggs',
          selection: TextSelection.collapsed(offset: 11),
        ),
      );
      await tester.pump();
      expect(controller.text, '✅ milk and\n☐ eggs');
      expect(controller.selection, const TextSelection.collapsed(offset: 13));
      // In place of a selection, as on the desktop.
      controller.value = const TextEditingValue(
        text: '☐ milk old',
        selection: TextSelection(baseOffset: 6, extentOffset: 10),
      );
      await tester.pump();
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: '☐ milk\n',
          selection: TextSelection.collapsed(offset: 7),
        ),
      );
      await tester.pump();
      expect(controller.text, '☐ milk\n☐ ');
      expect(controller.selection, const TextSelection.collapsed(offset: 9));
    });

    testWidgets('Return in a list item starts the next item, and in an '
        'empty one ends the list (obf-1186)', (tester) async {
      final controller = await pumpField(
        tester,
        text: '- milk',
        markdown: true,
      );
      await tester.enterText(find.byType(TextField), '- milk\n');
      await tester.pump();
      expect(controller.text, '- milk\n- ');
      expect(controller.selection, const TextSelection.collapsed(offset: 9));
      await tester.enterText(find.byType(TextField), '- milk\n- eggs');
      await tester.pump();
      await tester.enterText(find.byType(TextField), '- milk\n- eggs\n');
      await tester.pump();
      expect(controller.text, '- milk\n- eggs\n- ');
      // Return in the empty item ends the list.
      await tester.enterText(find.byType(TextField), '- milk\n- eggs\n- \n');
      await tester.pump();
      expect(controller.text, '- milk\n- eggs\n');
      expect(controller.selection, const TextSelection.collapsed(offset: 14));
      // A numbered item, split in the middle of its words.
      controller.value = const TextEditingValue(
        text: '1. milk and eggs',
        selection: TextSelection.collapsed(offset: 11),
      );
      await tester.pump();
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: '1. milk and\n eggs',
          selection: TextSelection.collapsed(offset: 12),
        ),
      );
      await tester.pump();
      expect(controller.text, '1. milk and\n2. eggs');
      expect(controller.selection, const TextSelection.collapsed(offset: 15));
      // An item with a box gets a fresh ☐, also after a number.
      controller.value = const TextEditingValue(
        text: '1. ✅ bread',
        selection: TextSelection.collapsed(offset: 10),
      );
      await tester.pump();
      await tester.enterText(find.byType(TextField), '1. ✅ bread\n');
      await tester.pump();
      expect(controller.text, '1. ✅ bread\n2. ☐ ');
    });

    testWidgets('Indent and Outdent move an item through three levels '
        '(obf-1187)', (tester) async {
      final controller = await pumpField(
        tester,
        text: '- a\n- b\n- c',
        markdown: true,
      );
      controller.selection = const TextSelection.collapsed(offset: 11);
      await tester.pump();
      await press(tester, 'format-indent');
      expect(controller.text, '- a\n- b\n  - c');
      // Under b, not as far in as the third level yet.
      controller.selection = const TextSelection.collapsed(offset: 7);
      await tester.pump();
      await press(tester, 'format-indent');
      expect(controller.text, '- a\n  - b\n    - c');
      controller.selection = const TextSelection.collapsed(offset: 17);
      await tester.pump();
      await press(tester, 'format-indent');
      expect(controller.text, '- a\n  - b\n    - c');
      expect(Markdown.parse(controller.text).map((b) => b.level), [0, 1, 2]);
      await press(tester, 'format-outdent');
      expect(controller.text, '- a\n  - b\n  - c');
    });

    testWidgets('Return in an item further in keeps its level, and in an '
        'empty one goes one level out (obf-1187)', (tester) async {
      final controller = await pumpField(
        tester,
        text: '- a\n  - b',
        markdown: true,
      );
      controller.selection = const TextSelection.collapsed(offset: 9);
      await tester.pump();
      await tester.enterText(find.byType(TextField), '- a\n  - b\n');
      await tester.pump();
      expect(controller.text, '- a\n  - b\n  - ');
      await tester.enterText(find.byType(TextField), '- a\n  - b\n  - \n');
      await tester.pump();
      expect(controller.text, '- a\n  - b\n- ');
      expect(controller.selection, const TextSelection.collapsed(offset: 12));
    });

    testWidgets('Backspace where an item\'s words start takes its mark off '
        '(obf-1187)', (tester) async {
      final controller = await pumpField(
        tester,
        text: '- a\n  - milk',
        markdown: true,
      );
      controller.selection = const TextSelection.collapsed(offset: 8);
      await tester.pump();
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: '- a\n  -milk',
          selection: TextSelection.collapsed(offset: 7),
        ),
      );
      await tester.pump();
      expect(controller.text, '- a\nmilk');
      expect(controller.selection, const TextSelection.collapsed(offset: 4));
      // Anywhere else Backspace deletes as it does.
      controller.selection = const TextSelection.collapsed(offset: 3);
      await tester.pump();
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: '- \nmilk',
          selection: TextSelection.collapsed(offset: 2),
        ),
      );
      await tester.pump();
      expect(controller.text, '- \nmilk');
    });

    testWidgets('"1. " typed at a line\'s start makes the text formatted '
        '(obf-1187)', (tester) async {
      final controller = await pumpField(tester, text: 'Shop');
      await tester.enterText(find.byType(TextField), 'Shop\n1. ');
      await tester.pump();
      expect(controller.markdown, isTrue);
    });

    testWidgets('Return in a plain text\'s list line breaks it alone '
        '(obf-1186)', (tester) async {
      final controller = await pumpField(tester, text: '- milk');
      await tester.enterText(find.byType(TextField), '- milk\n');
      await tester.pump();
      expect(controller.text, '- milk\n');
    });

    testWidgets('Return keeps a Code text as it is (obf-1154, #213)', (
      tester,
    ) async {
      final controller = await pumpField(tester, text: '☐ x');
      controller.code = true;
      await tester.pump();
      await tester.enterText(find.byType(TextField), '☐ x\n');
      await tester.pump();
      expect(controller.text, '☐ x\n');
    });

    testWidgets('pasted task list items become boxes, not in code (#263)', (
      tester,
    ) async {
      final controller = await pumpField(tester);
      await paste(tester, '- [ ] milk\n- [x] bread');
      expect(controller.markdown, isTrue);
      expect(controller.text, '- ☐ milk\n- ✅ bread');
      expect(controller.selection, const TextSelection.collapsed(offset: 18));
      await paste(tester, '\n```\n- [ ] code\n```\n`- [ ] x`');
      expect(
        controller.text,
        '- ☐ milk\n- ✅ bread\n```\n- [ ] code\n```\n`- [ ] x`',
      );
    });

    testWidgets('a Code text keeps a task list item typed (#213, #263)', (
      tester,
    ) async {
      final controller = await pumpField(tester, markdown: true);
      controller.code = true;
      await tester.pump();
      await tester.enterText(find.byType(TextField), '- [ ] x');
      await tester.pump();
      expect(controller.text, '- [ ] x');
    });

    testWidgets('in two rows the marks are drawn as nothing on top and the '
        'bottom row shows the source of the cursor\'s line', (tester) async {
      final controller = await pumpField(
        tester,
        text: 'first line\nbuy **milk** today',
        markdown: true,
      );
      controller.selection = const TextSelection.collapsed(offset: 17);
      await tester.pump();
      final field = find.byType(EditableText);
      final hidden = fieldStyleOf(tester, field, '**');
      expect(hidden?.color, Colors.transparent);
      expect(hidden?.fontSize, lessThan(1));
      expect(fieldStyleOf(tester, field, 'milk')?.fontWeight, FontWeight.bold);
      final before = tester.widget<RichText>(
        find.descendant(
          of: key('two-row-before'),
          matching: find.byType(RichText),
        ),
      );
      final after = tester.widget<RichText>(
        find.descendant(
          of: key('two-row-after'),
          matching: find.byType(RichText),
        ),
      );
      expect(before.text.toPlainText(), 'buy **');
      expect(after.text.toPlainText(), 'milk** today');
    });

    testWidgets('the field spaces a formatted text as it reads: lines 1.5 '
        'high, calmer headings, code on a light tint, and a tap finds its '
        'character (#327)', (tester) async {
      await pumpField(
        tester,
        text: '## Head\nsome `F28` here\nnext line',
        markdown: true,
      );
      final field = find.byType(EditableText);
      final editable = tester.widget<EditableText>(field);
      expect(editable.strutStyle.height, formattedLineHeight);
      final size = editable.style.fontSize ?? 16;
      final head = fieldStyleOf(tester, field, 'Head');
      expect(head?.fontSize, size * heading2Scale);
      expect(head?.fontWeight, headingWeight);
      final code = fieldStyleOf(tester, field, 'F28');
      final scheme = Theme.of(tester.element(field)).colorScheme;
      expect(code?.backgroundColor, codeTint(scheme));
      expect(code?.height, codeLineHeight);
      expect(code?.fontSize, size * codeScale);
      // Each character's place leads back to it, on every line.
      final render = tester.state<EditableTextState>(field).renderEditable;
      for (final offset in [9, 18, 26]) {
        final caret = render.getLocalRectForCaret(TextPosition(offset: offset));
        final point = render.localToGlobal(
          caret.centerLeft + const Offset(1, 0),
        );
        expect(render.getPositionForPoint(point).offset, offset);
      }
    });

    testWidgets('the bottom row reads the formatted line from its start, '
        'its marks right before the cursor, and ▶ moves the cursor, not the '
        'letters', (tester) async {
      final controller = await pumpField(
        tester,
        text: 'first line\nbuy **milk** today',
        markdown: true,
      );
      controller.selection = const TextSelection.collapsed(offset: 17);
      await tester.pump();
      double edge(String of, int offset) {
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: key(of), matching: find.byType(RichText)),
        );
        final caret = paragraph.getOffsetForCaret(
          TextPosition(offset: offset),
          Rect.zero,
        );
        return paragraph.localToGlobal(caret).dx;
      }

      final cursor = key('two-row-cursor');
      final start = tester.getTopLeft(key('two-row-line')).dx;
      expect(edge('two-row-before', 0), closeTo(start, 0.5));
      expect(
        edge('two-row-before', 'buy **'.length),
        closeTo(tester.getTopLeft(cursor).dx, 0.5),
      );

      final was = tester.getTopLeft(cursor).dx;
      await press(tester, 'two-row-forward');
      expect(controller.selection, const TextSelection.collapsed(offset: 18));
      expect(edge('two-row-before', 0), closeTo(start, 0.5));
      expect(tester.getTopLeft(cursor).dx, greaterThan(was + 4));
      expect(
        edge('two-row-before', 'buy **m'.length),
        closeTo(tester.getTopLeft(cursor).dx, 0.5),
      );
    });

    testWidgets('with two rows off the marks are dimmed, and the bar is '
        'there', (tester) async {
      await pumpField(tester, text: '**milk**', markdown: true, twoRows: false);
      expect(bar, findsOneWidget);
      expect(key('two-row-bar'), findsNothing);
      final field = find.byType(EditableText);
      final dimmed = fieldStyleOf(tester, field, '**');
      expect(dimmed?.color, isNot(Colors.transparent));
      expect(dimmed?.fontSize, isNull);
    });
  });

  group('the Note editor', () {
    Future<void> openEditor(WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Search and browse'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('All Notes'));
      await tester.pumpAndSettle();
      await tester.longPress(find.byType(NoteCard).first);
      await tester.pumpAndSettle();
      expect(find.byType(NoteEditorScreen), findsOneWidget);
      await tester.showKeyboard(find.byType(TextField).first);
      tester.view.viewInsets = const FakeViewPadding(bottom: 900);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
    }

    TextEditingController field(WidgetTester tester) =>
        tester.widget<TextField>(find.byType(TextField).first).controller!;

    testWidgets('in Simple the field has no format bar, and typed Markdown '
        'still formats', (tester) async {
      final id = notes.capture('buy milk').id;
      store.advanced = false;
      await openEditor(tester);
      expect(key('format-bold'), findsNothing);
      expect(key('two-row-insert-box'), findsNothing);
      await tester.enterText(find.byType(TextField).first, 'buy **oat** milk');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(notes.byId(id)!.textFormat, TextFormats.markdown);
    });

    testWidgets('a plain Note stays plain without a format', (tester) async {
      final id = notes.capture('buy milk').id;
      await openEditor(tester);
      await tester.enterText(find.byType(TextField).first, 'buy oat milk');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(notes.byId(id)!.text, 'buy oat milk');
      expect(notes.byId(id)!.textFormat, TextFormats.plain);
    });

    testWidgets('its first format makes it formatted at once, and it stays '
        'so', (tester) async {
      final id = notes.capture('buy milk').id;
      await openEditor(tester);
      field(tester).selection = const TextSelection.collapsed(offset: 5);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('format-bold')));
      await tester.pumpAndSettle();
      expect(notes.byId(id)!.text, 'buy **milk**');
      expect(notes.byId(id)!.textFormat, TextFormats.markdown);

      await tester.tap(find.byKey(const ValueKey('format-bold')));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(notes.byId(id)!.text, 'buy milk');
      expect(notes.byId(id)!.textFormat, TextFormats.markdown);
    });

    testWidgets('a formatted Note opens formatted', (tester) async {
      notes.capture('- **milk**', format: TextFormats.markdown);
      await openEditor(tester);
      expect((field(tester) as TagTextController).markdown, isTrue);
      expect(
        fieldStyleOf(
          tester,
          find.byType(EditableText).first,
          'milk',
        )?.fontWeight,
        FontWeight.bold,
      );
    });

    testWidgets('Amend writes a formatted Section', (tester) async {
      final id = notes.capture('buy milk').id;
      await openEditor(tester);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await addAPart(tester);
      tester.view.viewInsets = const FakeViewPadding(bottom: 900);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'and *oat*');
      await tester.pump();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Add'),
        ),
      );
      await tester.pumpAndSettle();
      final section = notes.sections(id).single;
      expect(section.text, 'and *oat*');
      expect(section.textFormat, TextFormats.markdown);
    });
  });
}
