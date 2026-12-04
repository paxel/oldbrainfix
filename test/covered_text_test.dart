import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/covered_text.dart';
import 'package:oldbrainfix/src/l10n.dart';
import 'package:oldbrainfix/src/note_card.dart';
import 'package:oldbrainfix/src/text_marks_view.dart';
import 'package:oldbrainfix/src/two_row_text_field.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

/// Covered text (obf-1190, ADR 0062): `||secret||` shows as a block of its
/// words' width until it is tapped, where it is read and in the field,
/// and is covered again by a second tap, the cursor leaving it, a page on
/// top or the app going into the background. The format bar's Cover puts
/// it on and takes it off.
void main() {
  Finder key(String value) => find.byKey(ValueKey(value));
  Finder words(String value) => find.textContaining(value);

  Widget app(Widget child) => MaterialApp(
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );

  group('where it is read', () {
    Future<void> pumpText(WidgetTester tester, String text) async {
      await tester.pumpWidget(
        app(Center(child: MarkedText(text, format: TextFormats.markdown))),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('its words are neither shown nor read, only a block that '
        'a screen reader names', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpText(tester, 'PIN ||hunter2|| here');

      expect(find.byType(CoveredWords), findsOneWidget);
      expect(words('hunter2'), findsNothing);
      expect(words('PIN'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('hunter2')), findsNothing);
      expect(
        tester.getSemantics(find.byType(CoveredWords)),
        isSemantics(
          label: 'Covered text',
          isButton: true,
          hasTapAction: true,
          onTapHint: 'show',
        ),
      );
      semantics.dispose();
    });

    testWidgets('a tap shows its words, a second tap on them covers them '
        'again', (tester) async {
      await pumpText(tester, 'a ||hunter2|| b');

      await tester.tap(find.byType(CoveredWords));
      await tester.pumpAndSettle();
      expect(words('hunter2'), findsOneWidget);
      expect(find.byType(CoveredWords), findsNothing);

      // The middle of "a hunter2 b" lies in the words.
      await tester.tap(words('hunter2'));
      await tester.pumpAndSettle();
      expect(words('hunter2'), findsNothing);
      expect(find.byType(CoveredWords), findsOneWidget);
    });

    testWidgets('going into the background covers it again', (tester) async {
      await pumpText(tester, 'a ||hunter2|| b');
      await tester.tap(find.byType(CoveredWords));
      await tester.pumpAndSettle();
      expect(words('hunter2'), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pumpAndSettle();
      expect(words('hunter2'), findsNothing);
      expect(find.byType(CoveredWords), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(words('hunter2'), findsNothing);
    });

    testWidgets('a page on top covers it again', (tester) async {
      await pumpText(tester, 'a ||hunter2|| b');
      await tester.tap(find.byType(CoveredWords));
      await tester.pumpAndSettle();
      expect(words('hunter2'), findsOneWidget);

      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(builder: (_) => const Text('On top')),
        ),
      );
      await tester.pumpAndSettle();
      navigator.pop();
      await tester.pumpAndSettle();
      expect(words('hunter2'), findsNothing);
      expect(find.byType(CoveredWords), findsOneWidget);
    });
  });

  group('where only its words fit', () {
    late Store store;
    late Notes notes;

    setUp(() {
      store = Store.inMemory(clock: () => DateTime.utc(2026, 12, 3, 9))
        ..starterSetOffered = true
        ..alarmSetupDone = true;
      notes = Notes(store);
    });
    tearDown(() => store.close());

    testWidgets("a card's first line hides it", (tester) async {
      final note = notes.capture(
        'PIN ||1234|| for the bank',
        format: TextFormats.markdown,
      );
      await tester.pumpWidget(
        app(
          ListView(
            children: [NoteCard(note: note, when: DateFormat.yMd('en'))],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: key('note-first-line'),
          matching: find.byType(CoveredWords),
        ),
        findsOneWidget,
      );
      expect(words('1234'), findsNothing);
      expect(words('for the bank'), findsWidgets);
    });

    test('a row reads it as dots; search and copies keep its words', () {
      final note = notes.capture(
        'PIN ||1234|| for the bank',
        format: TextFormats.markdown,
      );
      final t = lookupAppLocalizations(const Locale('en'));
      expect(noteText(t, note), 'PIN ••• for the bank');
      expect(note.visibleText, 'PIN 1234 for the bank');
      // A plain text's bars are only bars.
      final plain = notes.capture('a ||b|| c');
      expect(noteText(t, plain), 'a ||b|| c');
    });
  });

  group('in the field', () {
    /// A field with [text], formatted, the keyboard up, wide enough for
    /// every button of the bar.
    Future<TagTextController> pumpField(
      WidgetTester tester,
      String text, {
      bool markdown = true,
      bool lineFormats = true,
    }) async {
      tester.view.physicalSize = const Size(1400, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final controller = TagTextController(text: text)..markdown = markdown;
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        app(
          ListView(
            children: [
              TwoRowTextField(
                controller: controller,
                twoRows: true,
                formats: true,
                lineFormats: lineFormats,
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

    /// The colour the character [at] of the field's text is drawn in.
    Color? colourAt(WidgetTester tester, TagTextController controller, int at) {
      final span = controller.buildTextSpan(
        context: tester.element(find.byType(EditableText)),
        withComposing: false,
      );
      var offset = 0;
      Color? colour;
      span.visitChildren((part) {
        if (part is TextSpan && part.text != null) {
          final length = part.text!.length;
          if (at >= offset && at < offset + length) {
            colour = part.style?.color;
            return false;
          }
          offset += length;
        } else if (part is PlaceholderSpan) {
          offset++;
        }
        return true;
      });
      return colour;
    }

    // 'PIN ||1234|| ok': the words of the covered text are 6 to 10.
    const text = 'PIN ||1234|| ok';

    testWidgets('its words show while the cursor is in them, and are '
        'covered when it leaves', (tester) async {
      final controller = await pumpField(tester, text);
      controller.selection = const TextSelection.collapsed(offset: 0);
      await tester.pumpAndSettle();
      expect(colourAt(tester, controller, 7), Colors.transparent);
      expect(colourAt(tester, controller, 1), isNot(Colors.transparent));

      controller.selection = const TextSelection.collapsed(offset: 8);
      await tester.pumpAndSettle();
      expect(colourAt(tester, controller, 7), isNot(Colors.transparent));

      controller.selection = const TextSelection.collapsed(offset: 14);
      await tester.pumpAndSettle();
      expect(colourAt(tester, controller, 7), Colors.transparent);
    });

    testWidgets('going into the background covers them with the cursor '
        'still in them; the cursor moving shows them', (tester) async {
      final controller = await pumpField(tester, text);
      controller.selection = const TextSelection.collapsed(offset: 8);
      await tester.pumpAndSettle();
      expect(colourAt(tester, controller, 7), isNot(Colors.transparent));

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pumpAndSettle();
      expect(colourAt(tester, controller, 7), Colors.transparent);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(colourAt(tester, controller, 7), Colors.transparent);

      controller.selection = const TextSelection.collapsed(offset: 9);
      await tester.pumpAndSettle();
      expect(colourAt(tester, controller, 7), isNot(Colors.transparent));
    });

    testWidgets('the bottom row shows dots for covered words the cursor is '
        'not in', (tester) async {
      final controller = await pumpField(tester, text);
      controller.selection = const TextSelection.collapsed(offset: 0);
      await tester.pumpAndSettle();
      String after() => tester
          .widget<RichText>(
            find.descendant(
              of: key('two-row-after'),
              matching: find.byType(RichText),
            ),
          )
          .text
          .toPlainText();
      expect(after(), isNot(contains('1234')));
      expect(after(), contains('••••'));
    });

    testWidgets('Cover covers the word at the cursor, a plain text '
        'becoming formatted, and takes the cover off again', (tester) async {
      final controller = await pumpField(tester, 'Buy milk', markdown: false);
      controller.selection = const TextSelection.collapsed(offset: 6);
      await tester.pumpAndSettle();

      await tester.tap(key('format-cover'));
      await tester.pumpAndSettle();
      expect(controller.text, 'Buy ||milk||');
      expect(controller.markdown, isTrue);

      controller.selection = const TextSelection.collapsed(offset: 7);
      await tester.pumpAndSettle();
      await tester.tap(key('format-cover'));
      await tester.pumpAndSettle();
      expect(controller.text, 'Buy milk');
    });

    testWidgets("a table's cell has no Cover", (tester) async {
      await pumpField(tester, 'Buy milk', lineFormats: false);
      expect(key('format-bold'), findsOneWidget);
      expect(key('format-cover'), findsNothing);
    });
  });
}
