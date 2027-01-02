import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/l10n.dart';
import 'package:oldbrainfix/src/look.dart';
import 'package:oldbrainfix/src/note_find.dart';
import 'package:oldbrainfix/src/page_bar.dart';
import 'package:oldbrainfix/src/pictograms.dart';

/// Pictograms (obf-1422): every action has its symbol and its words.
void main() {
  /// The index after the bracket opened at [at], text in quotes skipped.
  int closed(String s, int at) {
    var depth = 0;
    String? quote;
    for (var i = at; i < s.length; i++) {
      final c = s[i];
      if (quote != null) {
        if (c == r'\') {
          i++;
        } else if (c == quote) {
          quote = null;
        }
      } else if (s.startsWith('//', i)) {
        i = s.indexOf('\n', i);
      } else if (c == "'" || c == '"') {
        quote = c;
      } else if ('([{'.contains(c)) {
        depth++;
      } else if (')]}'.contains(c) && --depth == 0) {
        return i + 1;
      }
    }
    return s.length;
  }

  /// What the argument [name] of the call [call] starts with, those of the
  /// calls inside it left out; null without one.
  String? argument(String call, String name) {
    var depth = 0;
    for (var i = 0; i < call.length; i++) {
      final c = call[i];
      if (c == "'") {
        i = call.indexOf("'", i + 1);
        if (i < 0) return null;
      } else if ('([{'.contains(c)) {
        depth++;
      } else if (')]}'.contains(c)) {
        depth--;
      } else if (depth == 1 &&
          call.startsWith('$name:', i) &&
          RegExp(r'[\s(,]').hasMatch(call[i - 1])) {
        return call.substring(i + name.length + 1).trimLeft();
      }
    }
    return null;
  }

  test('no button and no menu entry shows words without a symbol, or a '
      'symbol without words', () {
    final bare = <String>[];
    final buttons = RegExp(
      r'\b(TextButton|FilledButton|OutlinedButton|DestructiveButton|'
      r'PopupMenuItem(?:<\w+>)?|CheckedPopupMenuItem(?:<\w+>)?|IconButton|'
      r'FloatingActionButton)(?:\.\w+)?\(',
    );
    // Too small a place for words, so their symbol stays alone: the + and −
    // of a fold, and the corner of a table as narrow as its line numbers.
    const alone = ['fold_row.dart', 'table-show-lines'];
    for (final file in Directory('lib/src').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final source = file.readAsStringSync();
      for (final m in buttons.allMatches(source)) {
        final call = source.substring(m.end - 1, closed(source, m.end - 1));
        if (alone.any((a) => file.path.endsWith(a) || call.contains(a))) {
          continue;
        }
        // A heading over the choices of a menu is no action.
        if (argument(call, 'enabled')?.startsWith('false') ?? false) continue;
        for (final name in ['child', 'label', 'icon', 'selectedIcon']) {
          final shown = argument(call, name);
          if (shown == null) continue;
          final words = RegExp(r'^(const )?Text\(').hasMatch(shown);
          final symbol = RegExp(r'^(const )?Icon\(').hasMatch(shown);
          if (words || symbol) {
            final line = '\n'.allMatches(source.substring(0, m.start)).length;
            bare.add('${file.path}:${line + 1} ${m[0]} $name');
          }
        }
      }
    }
    expect(bare, isEmpty, reason: 'use ActionWords, ActionIcon or ActionRow');
  });

  Future<void> show(
    WidgetTester tester,
    Widget Function(BuildContext) build, {
    bool on = true,
    bool fat = true,
  }) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('de'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: lookTheme(Brightness.light, fatFingers: fat, pictograms: on),
        home: FatFingersText(
          on: fat,
          child: Builder(builder: build),
        ),
      ),
    );
  }

  testWidgets('a button shows its words alone, and its symbol large over '
      'them with Pictograms on', (tester) async {
    Widget button(BuildContext context) => Center(
      child: FilledButton(
        onPressed: () {},
        child: const ActionWords(Icons.save_outlined, Text('Speichern')),
      ),
    );
    await show(tester, button, on: false, fat: false);
    expect(find.byIcon(Icons.save_outlined), findsNothing);
    await show(tester, button, fat: false);
    await tester.pumpAndSettle();
    final symbol = tester.getRect(find.byIcon(Icons.save_outlined));
    final words = tester.getRect(find.text('Speichern'));
    expect(symbol.height, pictogramSize);
    expect(words.top, greaterThanOrEqualTo(symbol.bottom));
    expect(words.height, lessThan(symbol.height));
  });

  testWidgets('a full bar fits 360 wide with Fat fingers', (tester) async {
    await show(
      tester,
      (context) => Scaffold(
        appBar: pageBar(
          context,
          title: 'Wiederholungen und Erinnerungen',
          actions: [
            for (final (icon, label) in const [
              (Icons.search, 'Alle Notizen durchsuchen'),
              (Icons.sort, 'Reihenfolge der Notizen wählen'),
              (Icons.filter_alt_outlined, 'Unwichtige Notizen auslassen'),
              (Icons.calendar_month_outlined, 'Monatskalender'),
              (Icons.settings_outlined, 'Einstellungen'),
            ])
              BarAction(icon: icon, label: label, onPressed: () {}),
          ],
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Alle Notizen durchsuchen'), findsOneWidget);
    // What the bar has no room for is under ⋮, with symbol and words.
    await tester.tap(find.byKey(const ValueKey('bar-more')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Einstellungen'), findsOneWidget);
    expect(find.byIcon(Icons.settings_outlined), findsOneWidget);
  });

  testWidgets('a bar whose buttons never go into ⋮ shrinks them together on '
      'a narrow screen', (tester) async {
    await show(
      tester,
      (context) => Scaffold(
        appBar: pageBar(
          context,
          title: 'Auswahl',
          onBack: () {},
          actions: [
            for (final (icon, label) in const [
              (Icons.select_all, 'Alle auswählen'),
              (Icons.drive_file_move_outlined, 'Verschieben'),
              (Icons.ios_share, 'Teilen'),
              (Icons.delete_outline, 'In den Papierkorb'),
            ])
              IconButton(
                tooltip: label,
                onPressed: () {},
                icon: ActionIcon(Icon(icon), label),
              ),
          ],
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final first = tester.getRect(find.byTooltip('Alle auswählen'));
    final last = tester.getRect(find.byTooltip('In den Papierkorb'));
    final back = tester.getRect(find.byType(BackButton));
    expect(first.left, greaterThanOrEqualTo(back.right - 0.5));
    expect(last.right, lessThanOrEqualTo(360));
    expect(last.width, greaterThanOrEqualTo(48));
  });

  testWidgets('the find bar fits 360 wide at a large text size', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final words = TextEditingController(text: 'Keller');
    final focus = FocusNode();
    addTearDown(words.dispose);
    addTearDown(focus.dispose);
    await show(
      tester,
      (context) => Scaffold(
        body: FindBar(
          controller: words,
          focusNode: focus,
          at: 0,
          count: 12,
          onChanged: (_) {},
          onPrevious: () {},
          onNext: () {},
          onClose: () {},
          onSearchAll: () {},
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(find.byKey(const ValueKey('find-close'))).right,
      lessThanOrEqualTo(360),
    );
  });

  testWidgets('a dialog of three buttons fits 360 wide with Fat fingers', (
    tester,
  ) async {
    await show(
      tester,
      (context) => AlertDialog(
        title: const Text('Bereich löschen?'),
        actions: [
          TextButton(
            onPressed: () {},
            child: const ActionWords(Icons.close, Text('Abbrechen')),
          ),
          DestructiveButton(
            onPressed: () {},
            child: const ActionWords(
              Icons.inbox_outlined,
              Text('Nach „Unsortiert“ verschieben'),
            ),
          ),
          DestructiveButton(
            onPressed: () {},
            child: const ActionWords(
              Icons.delete_outline,
              Text('In den Papierkorb verschieben'),
            ),
          ),
        ],
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
