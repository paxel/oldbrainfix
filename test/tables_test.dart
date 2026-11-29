import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/browser.dart';
import 'package:oldbrainfix/src/note_card.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix/src/photo_platform.dart';
import 'package:oldbrainfix/src/table_grid.dart';
import 'package:oldbrainfix/src/table_screen.dart';
import 'package:oldbrainfix/src/text_marks_view.dart';
import 'package:oldbrainfix/src/two_row_text_field.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_photos.dart';
import 'table_menu.dart';

/// Tables in formatted text (#128, ADR 0033): drawn at the text's size
/// in the text, long cells wrapping, moving sideways when wider than
/// their room, a card's folded to its first rows (obf-1048); opened full
/// screen with the header row, and the first column when it holds
/// headings, kept on screen; their cells edited in place, their rows and
/// columns changed from their headings' menus; and a new one put in from
/// the bar of formats.
void main() {
  Finder key(String value) => find.byKey(ValueKey(value));

  const shop =
      '# Shop\n\n| Item | Qty |\n| --- | --: |\n| ☐ **milk** #dairy | 2 |\n'
      '| oat | 1 |';

  /// A table whose rows sort apart by either column (obf-1052): by price
  /// 3, 1, 2 (the empty price last), descending 1, 3, 2.
  const fruit =
      '| Fruit | Price |\n| --- | --: |\n| pear | 10 |\n| fig |  |\n'
      '| apple | 2,50 € |';

  /// The rows found by [rowKey] of each of [rows] from top to bottom.
  List<int> order(
    WidgetTester tester,
    Iterable<int> rows,
    String Function(int r) rowKey,
  ) =>
      [
        for (final r in rows)
          if (find.byKey(ValueKey(rowKey(r))).evaluate().isNotEmpty) r,
      ]..sort(
        (a, b) => tester
            .getTopLeft(find.byKey(ValueKey(rowKey(a))))
            .dy
            .compareTo(tester.getTopLeft(find.byKey(ValueKey(rowKey(b)))).dy),
      );

  /// A table wider than any phone, with [rows] rows under its header.
  String wide({int rows = 3, bool headings = false}) {
    String row(String name) =>
        '| $name | ${[for (var c = 1; c < 8; c++) 'column$c words'].join(' | ')} |';
    return [
      if (headings) MarkdownTables.headingColumnLine,
      row('Name'),
      '| ${List.filled(8, '---').join(' | ')} |',
      for (var r = 1; r <= rows; r++) row('row$r'),
    ].join('\n');
  }

  Widget app(Widget home) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  );

  group('in the text', () {
    Future<void> pump(
      WidgetTester tester,
      String text, {
      List<ShownBox>? boxes,
      BoxTicking? ticking,
      int? start,
      int? end,
      int? maxLines,
    }) async {
      await tester.pumpWidget(
        app(
          Scaffold(
            body: Center(
              child: SizedBox(
                width: 300,
                child: MarkedText(
                  text,
                  key: const ValueKey('text'),
                  format: TextFormats.markdown,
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
      );
    }

    /// The words of row [r] of the table at its first line [line], cell by
    /// cell.
    Finder cells(int r, {int line = 0}) => find.descendant(
      of: key('table-$line-row-$r'),
      matching: find.byType(RichText),
    );

    testWidgets('keeps the text size, its header row bold, and moves '
        'sideways inside the room, the heading column staying', (tester) async {
      await pump(tester, '${wide(headings: true)}\nafter');
      final table = key('table-0');
      expect(table, findsOneWidget);
      expect(
        find.descendant(of: table, matching: find.byType(FittedBox)),
        findsNothing,
      );
      expect(tester.getSize(table).width, lessThanOrEqualTo(300));

      final name = tester.widget<RichText>(cells(0).first);
      expect(name.text.toPlainText(), 'Name');
      expect(name.text.style?.fontSize, 16);
      expect(name.text.style?.fontWeight, FontWeight.bold);
      // At the text's size: a line of a cell is as high as one of the text.
      final after = tester.getSize(find.text('after')).height;
      expect(
        tester.getSize(cells(1).at(1)).height,
        moreOrLessEquals(after, epsilon: 1),
      );
      // The pipes and the delimiter row show nowhere.
      expect(find.textContaining('|'), findsNothing);
      expect(find.textContaining('---'), findsNothing);

      expect(key('table-sideways-0'), findsOneWidget);
      final heading = tester.getTopLeft(cells(1).first);
      final column = tester.getTopLeft(cells(1).at(1));
      final header = tester.getTopLeft(cells(0).at(1));
      await tester.dragFrom(
        tester.getCenter(cells(2).at(1)),
        const Offset(-100, 0),
      );
      await tester.pump();
      expect(tester.getTopLeft(cells(1).first), heading);
      expect(tester.getTopLeft(cells(1).at(1)).dx, lessThan(column.dx));
      // The header row moves with its columns.
      expect(
        tester.getTopLeft(cells(0).at(1)).dx - header.dx,
        tester.getTopLeft(cells(1).at(1)).dx - column.dx,
      );
    });

    testWidgets('a long cell wraps in a column no wider than the bound', (
      tester,
    ) async {
      final long = List.filled(12, 'words').join(' ');
      await pump(tester, '| A | B |\n| --- | --- |\n| $long | x |');
      final cell = tester.getSize(cells(1).first);
      expect(cell.width, lessThanOrEqualTo(TableScreen.widest));
      // Higher than the header row's one line.
      final line = tester.getSize(cells(0).first).height;
      expect(cell.height, greaterThan(line * 1.5));
    });

    testWidgets('a drag on a table wider than its room moves it, not the '
        'page; on one that fits it swipes the page', (tester) async {
      var forward = 0;
      Future<void> swipe(String text) async {
        await tester.pumpWidget(
          app(
            Scaffold(
              body: BrowserSwipes(
                onForward: () => forward++,
                child: Align(
                  alignment: Alignment.topLeft,
                  // Room for the table and its ⋮ beside it (obf-1050).
                  child: SizedBox(
                    width: 340,
                    child: MarkedText(
                      text,
                      key: ValueKey(text),
                      format: TextFormats.markdown,
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.flingFrom(
          tester.getCenter(cells(1).first),
          const Offset(-250, 0),
          1000,
        );
        await tester.pumpAndSettle();
      }

      await swipe(wide());
      expect(forward, 0);
      expect(tester.getTopLeft(cells(1).first).dx, lessThan(0));
      await swipe(shop.substring(shop.indexOf('|')));
      expect(key('table-sideways-0'), findsNothing);
      expect(forward, 1);
    });

    testWidgets('folded shows its first rows only, "Show all" unfolds the '
        'rest in place', (tester) async {
      final text = wide(rows: 200);
      await tester.pumpWidget(
        app(
          Scaffold(
            body: ListView(
              children: [
                MarkedText(
                  text,
                  format: TextFormats.markdown,
                  rows: MarkedText.cardRows,
                ),
              ],
            ),
          ),
        ),
      );
      // The header row and ten under it, no other row built.
      expect(key('table-0-row-10'), findsOneWidget);
      expect(key('table-0-row-11'), findsNothing);
      expect(find.byType(IntrinsicHeight), findsNWidgets(11));
      expect(find.text('Show all 200'), findsOneWidget);

      await tester.tap(find.text('Show all 200'));
      await tester.pump();
      expect(
        find.byKey(const ValueKey('table-0-row-200'), skipOffstage: false),
        findsOneWidget,
      );
      expect(find.text('Show all 200', skipOffstage: false), findsNothing);
    });

    testWidgets('unfolds the table holding unfoldAt, also when it comes '
        'later', (tester) async {
      final text = wide(rows: 30);
      final at = text.indexOf('row25');
      Future<void> show(int? unfoldAt) => tester.pumpWidget(
        app(
          Scaffold(
            body: ListView(
              children: [
                MarkedText(
                  text,
                  format: TextFormats.markdown,
                  rows: MarkedText.cardRows,
                  unfoldAt: unfoldAt,
                ),
              ],
            ),
          ),
        ),
      );
      final row = find.byKey(
        const ValueKey('table-0-row-25'),
        skipOffstage: false,
      );
      await show(null);
      expect(row, findsNothing);
      await show(at);
      expect(row, findsOneWidget);

      await show(at);
      expect(row, findsOneWidget);
    });

    testWidgets('without rows a table shows all of them', (tester) async {
      await tester.pumpWidget(
        app(
          Scaffold(
            body: ListView(
              children: [
                MarkedText(wide(rows: 30), format: TextFormats.markdown),
              ],
            ),
          ),
        ),
      );
      expect(
        find.byKey(const ValueKey('table-0-row-30'), skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.textContaining('Show all', skipOffstage: false),
        findsNothing,
      );
    });

    testWidgets('a tap on a column\'s heading sorts the rows shown by it, '
        'ascending, descending, then as written, an arrow saying which; a '
        'tap under it still opens the table (obf-1052)', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, fruit);
      List<int> rows() => order(tester, [1, 2, 3], (r) => 'table-0-row-$r');
      expect(rows(), [1, 2, 3]);

      await tester.tap(key('table-0-sort-1'));
      await tester.pumpAndSettle();
      expect(find.byType(TableScreen), findsNothing);
      expect(rows(), [3, 1, 2]);
      expect(find.byIcon(Icons.arrow_upward), findsOneWidget);
      expect(
        tester.getSemantics(key('table-0-sort-1')).value,
        'Sorted ascending',
      );

      await tester.tap(key('table-0-sort-1'));
      await tester.pumpAndSettle();
      expect(rows(), [1, 3, 2]);
      expect(find.byIcon(Icons.arrow_downward), findsOneWidget);
      expect(find.byIcon(Icons.arrow_upward), findsNothing);

      await tester.tap(key('table-0-sort-1'));
      await tester.pumpAndSettle();
      expect(rows(), [1, 2, 3]);
      expect(find.byKey(const ValueKey('table-sort-arrow')), findsNothing);

      // By the words.
      await tester.tap(key('table-0-sort-0'));
      await tester.pumpAndSettle();
      expect(rows(), [3, 2, 1]);

      await tester.tap(key('table-0-row-1'));
      await tester.pumpAndSettle();
      expect(find.byType(TableScreen), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('folded, the first rows in the sorted order show', (
      tester,
    ) async {
      final text = [
        '| Name | Count |',
        '| --- | --- |',
        for (var r = 1; r <= 12; r++) '| r$r | $r |',
      ].join('\n');
      await tester.pumpWidget(
        app(
          Scaffold(
            body: ListView(
              children: [
                MarkedText(
                  text,
                  format: TextFormats.markdown,
                  rows: MarkedText.cardRows,
                ),
              ],
            ),
          ),
        ),
      );
      expect(key('table-0-row-1'), findsOneWidget);
      expect(key('table-0-row-12'), findsNothing);
      await tester.tap(key('table-0-sort-1'));
      await tester.pumpAndSettle();
      await tester.tap(key('table-0-sort-1'));
      await tester.pumpAndSettle();
      expect(key('table-0-row-12'), findsOneWidget);
      expect(key('table-0-row-3'), findsOneWidget);
      expect(key('table-0-row-2'), findsNothing);
      expect(key('table-0-row-1'), findsNothing);
      expect(find.text('Show all 12'), findsOneWidget);
    });

    testWidgets('a cell\'s box is a button that ticks it beside the text', (
      tester,
    ) async {
      final store = Store.inMemory();
      addTearDown(store.close);
      final notes = Notes(store);
      final id = notes.capture(shop, format: TextFormats.markdown).id;
      final note = notes.byId(id)!;
      final box = note.boxes.single;
      var ticked = 0;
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
      );
      // Bold and a tag inside a cell.
      final spans = <TextSpan>[];
      for (final paragraph in tester.widgetList<RichText>(
        find.descendant(of: key('table-2'), matching: find.byType(RichText)),
      )) {
        paragraph.text.visitChildren((span) {
          if (span is TextSpan) spans.add(span);
          return true;
        });
      }
      expect(
        spans.firstWhere((s) => s.text == 'milk').style?.fontWeight,
        FontWeight.bold,
      );
      expect(spans.any((s) => s.text == '#dairy'), isTrue);

      await tester.tap(key('box-${box.id}'));
      await tester.pumpAndSettle();
      await tester.tap(key('box-done'));
      await tester.pumpAndSettle();
      expect(ticked, 1);
      expect(notes.byId(id)!.text, note.text);
      expect(notes.byId(id)!.boxes.single.state, BoxState.done);
      expect(notes.byId(id)!.shownText, contains('| ✅ **milk**'));
    });

    testWidgets('a compact line shows the words of the header row', (
      tester,
    ) async {
      final text = wide(headings: true);
      final (start, end) = NoteCard.firstLine(text);
      await pump(tester, text, start: start, end: end, maxLines: 1);
      expect(key('table-0'), findsNothing);
      final shown = tester
          .widget<RichText>(
            find.descendant(of: key('text'), matching: find.byType(RichText)),
          )
          .text
          .toPlainText();
      expect(shown, startsWith('Name column1 words'));
    });
  });

  group('full screen', () {
    /// Opens the table of [text] full screen from a button, as a tap on
    /// it does; what it writes is in the list given back.
    Future<List<MarkdownChange>> open(
      WidgetTester tester,
      String text, {
      bool edits = false,
      BoxTicking? ticking,
      ({int row, int column})? cell,
      PhotoPlatform photos = const NoPhotos(),
    }) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final written = <MarkdownChange>[];
      await tester.pumpWidget(
        PhotoScope(
          photos: photos,
          bytes: (_) => null,
          child: app(
            Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => openTable(
                      context,
                      text: text,
                      at: MarkdownTables.all(text).first.start,
                      cell: cell,
                      ticking: ticking,
                      edit: edits
                          ? TableEditing(
                              write: (change) {
                                written.add(change);
                                return null;
                              },
                              twoRows: true,
                            )
                          : null,
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.byType(TableScreen), findsOneWidget);
      return written;
    }

    testWidgets('opens with a tap on the table in the text', (tester) async {
      await tester.pumpWidget(
        app(
          const Scaffold(body: MarkedText(shop, format: TextFormats.markdown)),
        ),
      );
      await tester.tap(key('table-2'));
      await tester.pumpAndSettle();
      expect(find.byType(TableScreen), findsOneWidget);
      // Only read: no headings to change it by.
      expect(key('row-1'), findsNothing);
      expect(find.text('oat'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(TableScreen), findsNothing);
    });

    testWidgets('keeps the header row while the rows scroll', (tester) async {
      await open(tester, wide(rows: 40));
      final header = tester.getTopLeft(key('cell-0-0'));
      final row = tester.getTopLeft(key('cell-10-0'));
      await tester.drag(key('table-rows'), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(key('cell-0-0')), header);
      expect(tester.getTopLeft(key('cell-10-0')).dy, lessThan(row.dy));
    });

    testWidgets('a drag on the cells moves the table under the finger, the '
        'header row with it and the first column staying when it holds '
        'headings', (tester) async {
      await open(tester, wide(headings: true));
      final first = tester.getTopLeft(key('cell-1-0'));
      final third = tester.getTopLeft(key('cell-1-2'));
      final header = tester.getTopLeft(key('cell-0-2'));

      await tester.drag(key('cell-1-1'), const Offset(-100, 0));
      await tester.pumpAndSettle();
      expect(find.byType(TableScreen), findsOneWidget, reason: 'it stays');
      expect(tester.getTopLeft(key('cell-1-0')), first);
      final dragged = tester.getTopLeft(key('cell-1-2'));
      expect(dragged.dx, lessThan(third.dx));
      expect(
        tester.getTopLeft(key('cell-0-2')).dx - header.dx,
        dragged.dx - third.dx,
      );
      // Back the other way, no further than the start.
      await tester.drag(key('cell-0-2'), const Offset(400, 0));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(key('cell-1-2')), third);
    });

    testWidgets('moves sideways by its bar, the first column staying when '
        'it holds headings', (tester) async {
      await open(tester, wide(headings: true));
      final first = tester.getTopLeft(key('cell-1-0'));
      final third = tester.getTopLeft(key('cell-1-2'));
      final header = tester.getTopLeft(key('cell-0-2'));

      await tester.drag(key('table-sideways-thumb'), const Offset(100, 0));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(key('cell-1-0')), first);
      final moved = tester.getTopLeft(key('cell-1-2'));
      expect(moved.dx, lessThan(third.dx));
      // The header row moves with it.
      expect(
        tester.getTopLeft(key('cell-0-2')).dx - header.dx,
        moved.dx - third.dx,
      );
    });

    testWidgets('without headings the first column moves too', (tester) async {
      await open(tester, wide());
      final first = tester.getTopLeft(key('cell-1-0'));
      await tester.drag(key('table-sideways-thumb'), const Offset(100, 0));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(key('cell-1-0')).dx, lessThan(first.dx));
    });

    testWidgets('a tapped cell is edited in place and written when another '
        'is tapped', (tester) async {
      final written = await open(tester, shop, edits: true);
      await tester.tap(key('cell-2-1'));
      await tester.pumpAndSettle();
      final field = find.descendant(
        of: key('cell-2-1'),
        matching: find.byType(TwoRowTextField),
      );
      expect(field, findsOneWidget);
      expect(tester.widget<TwoRowTextField>(field).controller.text, '1');
      await tester.enterText(find.byType(TextField), 'a | b');
      await tester.tap(key('cell-1-1'));
      await tester.pumpAndSettle();
      final text = written.single.text;
      expect(text, startsWith('# Shop\n\n| Item | Qty |\n| --- | --: |\n'));
      expect(MarkdownTables.cell(text, written.single.start, 2, 1), 'a | b');
      expect(text, contains(r'| oat | a \| b |'));
      // The other one is edited now; Back writes it.
      await tester.enterText(find.byType(TextField), '3');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        MarkdownTables.cell(written.last.text, written.last.start, 1, 1),
        '3',
      );
    });

    testWidgets('the empty row and column add one only with words', (
      tester,
    ) async {
      final written = await open(tester, shop, edits: true);
      await tester.tap(key('cell-3-0'));
      await tester.pumpAndSettle();
      await tester.tap(key('cell-1-0'));
      await tester.pumpAndSettle();
      expect(written, isEmpty);

      await tester.tap(key('cell-3-0'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'tea\n');
      await tester.pumpAndSettle();
      var table = MarkdownTables.at(written.last.text, written.last.start)!;
      expect(table.rows.length, 4);
      expect(table.rows[3].visible, 'tea');

      await tester.tap(key('cell-0-2'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Shop');
      await tester.tap(key('cell-1-0'));
      await tester.pumpAndSettle();
      table = MarkdownTables.at(written.last.text, written.last.start)!;
      expect(table.columns, 3);
      expect(table.rows[0].visible, 'Item Qty Shop');
    });

    testWidgets('a column\'s menu groups its entries: Insert, Move, Delete '
        'column, Show sorted and First column as headings (obf-1014)', (
      tester,
    ) async {
      await open(tester, shop, edits: true);
      await tester.longPress(key('column-0'));
      await tester.pumpAndSettle();
      for (final entry in [
        'table-group-insert',
        'table-group-move',
        'table-delete',
        'table-group-sorted',
        'table-headings',
      ]) {
        expect(key(entry), findsOneWidget, reason: entry);
      }
      expect(key('table-before'), findsNothing);
      expect(key('table-sortUp'), findsNothing);
      await tester.tap(key('table-group-sorted'));
      await tester.pumpAndSettle();
      expect(find.text('Show sorted ascending'), findsOneWidget);
      expect(find.text('Show sorted descending'), findsOneWidget);
      // Nothing is sorted yet.
      expect(find.text('Show as written'), findsNothing);
    });

    testWidgets('a row\'s and a column\'s heading open their menu', (
      tester,
    ) async {
      final written = await open(tester, shop, edits: true);
      MarkdownTable last() =>
          MarkdownTables.at(written.last.text, written.last.start)!;

      await tester.longPress(key('row-2'));
      await tester.pumpAndSettle();
      await openTableGroup(tester, 'table-before');
      await tester.tap(key('table-before'));
      await tester.pumpAndSettle();
      expect(
        [for (final r in last().rows) r.visible],
        ['Item Qty', '☐ milk #dairy 2', '', 'oat 1'],
      );

      await tester.longPress(key('row-3'));
      await tester.pumpAndSettle();
      await openTableGroup(tester, 'table-back');
      await tester.tap(key('table-back'));
      await tester.pumpAndSettle();
      expect(last().rows[2].visible, 'oat 1');

      // An empty row goes without asking.
      await tester.longPress(key('row-3'));
      await tester.pumpAndSettle();
      await tester.tap(key('table-delete'));
      await tester.pumpAndSettle();
      expect(last().rows.length, 3);

      await tester.longPress(key('column-1'));
      await tester.pumpAndSettle();
      await openTableGroup(tester, 'table-back');
      await tester.tap(key('table-back'));
      await tester.pumpAndSettle();
      expect(last().rows[0].visible, 'Qty Item');
      expect(last().aligns.first, MarkdownAlign.right);

      await tester.longPress(key('column-0'));
      await tester.pumpAndSettle();
      expect(key('table-headings'), findsOneWidget);
      await tester.tap(key('table-headings'));
      await tester.pumpAndSettle();
      expect(last().headingColumn, isTrue);
      expect(written.last.text, contains(MarkdownTables.headingColumnLine));

      await tester.longPress(key('column-1'));
      await tester.pumpAndSettle();
      expect(key('table-headings'), findsNothing);
      await openTableGroup(tester, 'table-after');
      await tester.tap(key('table-after'));
      await tester.pumpAndSettle();
      expect(last().columns, 3);

      // A column with words asks first.
      await tester.longPress(key('column-0'));
      await tester.pumpAndSettle();
      await tester.tap(key('table-delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete this column?'), findsOneWidget);
      await tester.tap(key('table-delete-confirm'));
      await tester.pumpAndSettle();
      expect(last().rows[0].visible, 'Item');
    });

    testWidgets('deleting the last column deletes the table and closes', (
      tester,
    ) async {
      const text = 'before\n\n| A |\n| --- |\n| b |\n\nafter';
      final written = await open(tester, text, edits: true);
      await tester.longPress(key('column-0'));
      await tester.pumpAndSettle();
      await tester.tap(key('table-delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete the table?'), findsOneWidget);
      await tester.tap(key('table-delete-confirm'));
      await tester.pumpAndSettle();
      expect(
        written.single.text,
        MarkdownTables.deleteColumn(text, text.indexOf('|'), 0).text,
      );
      expect(written.single.text, isNot(contains('|')));
      expect(find.byType(TableScreen), findsNothing);
    });

    /// What goes to Flutter's own clipboard, as plain text.
    List<String?> plainClipboard(WidgetTester tester) {
      final copied = <String?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String?);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      return copied;
    }

    testWidgets('Copy puts the table on the clipboard as HTML beside its '
        'Markdown, each box as it shows (#324)', (tester) async {
      final store = Store.inMemory();
      addTearDown(store.close);
      final notes = Notes(store);
      final id = notes.capture(shop, format: TextFormats.markdown).id;
      final box = notes.byId(id)!.boxes.single;
      Boxes(store).tick(id, box.id, BoxState.done);
      final photos = FakePhotos();
      final plain = plainClipboard(tester);
      await open(
        tester,
        notes.byId(id)!.text,
        photos: photos,
        ticking: BoxTicking.read(notes, id, mayTick: true),
      );
      expect(find.byTooltip('Copy'), findsOneWidget);
      await tester.tap(key('table-copy'));
      await tester.pumpAndSettle();
      expect(photos.copiedHtml, [
        (
          text:
              '| Item | Qty |\n| --- | --: |\n| ✅ **milk** #dairy | 2 |\n'
              '| oat | 1 |',
          html:
              '<table><thead><tr><th>Item</th><th align="right">Qty</th>'
              '</tr></thead><tbody><tr><td>✅ <strong>milk</strong> #dairy'
              '</td><td align="right">2</td></tr><tr><td>oat</td>'
              '<td align="right">1</td></tr></tbody></table>\n',
        ),
      ]);
      expect(plain, isEmpty);
      // Copied says nothing; the table stays open.
      expect(find.byType(TableScreen), findsOneWidget);
    });

    testWidgets('Copy puts the Markdown alone where the clipboard takes no '
        'HTML, the cell edited written first', (tester) async {
      final photos = FakePhotos()..copiesHtml = false;
      final plain = plainClipboard(tester);
      final written = await open(tester, shop, edits: true, photos: photos);
      await tester.tap(key('cell-2-1'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '3');
      await tester.tap(key('table-copy'));
      await tester.pumpAndSettle();
      expect(written, hasLength(1));
      final table =
          '| Item | Qty |\n| --- | --: |\n| ☐ **milk** #dairy | 2 |\n'
          '| oat | 3 |';
      expect(written.single.text, '# Shop\n\n$table');
      expect(photos.copiedHtml.single.text, table);
      expect(plain, [table]);
    });

    testWidgets('where it is only read a tap on a column\'s heading sorts '
        'the rows by it, in the view only (obf-1052)', (tester) async {
      await open(tester, fruit);
      List<int> rows() => order(tester, [1, 2, 3], (r) => 'table-row-$r');
      await tester.tap(key('cell-0-1'));
      await tester.pumpAndSettle();
      expect(rows(), [3, 1, 2]);
      expect(find.byIcon(Icons.arrow_upward), findsOneWidget);
      await tester.tap(key('cell-0-1'));
      await tester.pumpAndSettle();
      expect(rows(), [1, 3, 2]);
      expect(find.byIcon(Icons.arrow_downward), findsOneWidget);
      await tester.tap(key('cell-0-1'));
      await tester.pumpAndSettle();
      expect(rows(), [1, 2, 3]);
      expect(find.byKey(const ValueKey('table-sort-arrow')), findsNothing);
    });

    testWidgets('where it is edited a column\'s letter sorts the rows shown '
        'by it, the text as written, and its heading is still edited', (
      tester,
    ) async {
      final written = await open(tester, fruit, edits: true);
      List<int> rows() => order(tester, [1, 2, 3], (r) => 'table-row-$r');
      await tester.tap(key('column-1'));
      await tester.pumpAndSettle();
      await openTableGroup(tester, 'table-sortDown');
      expect(key('table-asWritten'), findsNothing);
      await tester.tap(key('table-sortDown'));
      await tester.pumpAndSettle();
      expect(rows(), [1, 3, 2]);
      expect(find.byIcon(Icons.arrow_downward), findsOneWidget);
      expect(written, isEmpty);

      // A cell keeps its place in the table: the one edited is written.
      await tester.tap(key('cell-3-0'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'apples');
      await tester.tap(key('cell-0-1'));
      await tester.pumpAndSettle();
      expect(written.single.text, contains('| apples | 2,50 € |'));
      expect(find.byType(TextField), findsOneWidget);

      await tester.tap(key('column-1'));
      await tester.pumpAndSettle();
      await openTableGroup(tester, 'table-asWritten');
      expect(key('table-sortDown'), findsNothing);
      await tester.tap(key('table-asWritten'));
      await tester.pumpAndSettle();
      expect(rows(), [1, 2, 3]);
    });

    testWidgets('a column moved there shows the rows as written again', (
      tester,
    ) async {
      final written = await open(tester, fruit, edits: true);
      List<int> rows() => order(tester, [1, 2, 3], (r) => 'table-row-$r');
      await tester.tap(key('column-1'));
      await tester.pumpAndSettle();
      await openTableGroup(tester, 'table-sortUp');
      await tester.tap(key('table-sortUp'));
      await tester.pumpAndSettle();
      expect(rows(), [3, 1, 2]);
      await tester.tap(key('column-1'));
      await tester.pumpAndSettle();
      await openTableGroup(tester, 'table-back');
      await tester.tap(key('table-back'));
      await tester.pumpAndSettle();
      expect(written, hasLength(1));
      expect(rows(), [1, 2, 3]);
      expect(find.byKey(const ValueKey('table-sort-arrow')), findsNothing);
    });

    testWidgets('its ⋮ at the top right corner copies the table too, the '
        'cell edited written first (obf-1050)', (tester) async {
      final photos = FakePhotos();
      final written = await open(tester, shop, edits: true, photos: photos);
      await tester.tap(key('cell-2-1'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '3');
      await tester.tap(key('table-screen-menu'));
      await tester.pumpAndSettle();
      // Full screen only Copy: moving and deleting are the editor's.
      expect(key('table-menu-up'), findsNothing);
      expect(key('table-menu-delete'), findsNothing);
      await tester.tap(key('table-menu-copy'));
      await tester.pumpAndSettle();
      expect(written, hasLength(1));
      expect(
        photos.copiedHtml.single.text,
        '| Item | Qty |\n| --- | --: |\n| ☐ **milk** #dairy | 2 |\n'
        '| oat | 3 |',
      );
      expect(find.byType(TableScreen), findsOneWidget);
    });

    testWidgets('a cell\'s box is ticked in place, the text unchanged', (
      tester,
    ) async {
      final store = Store.inMemory();
      addTearDown(store.close);
      final notes = Notes(store);
      final id = notes.capture(shop, format: TextFormats.markdown).id;
      final stored = notes.byId(id)!.text;
      final box = notes.byId(id)!.boxes.single;
      final written = await open(
        tester,
        stored,
        edits: true,
        ticking: BoxTicking(
          notes: notes,
          entity: id,
          ticks: const {},
          mayTick: true,
        ),
      );
      expect(find.text('☐'), findsOneWidget);
      await tester.tap(key('box-${box.id}'));
      await tester.pumpAndSettle();
      await tester.tap(key('box-failed'));
      await tester.pumpAndSettle();
      expect(written, isEmpty);
      expect(notes.byId(id)!.boxes.single.state, BoxState.failed);
      // Drawn anew in the state it was ticked to, its id never seen.
      expect(find.text('❌'), findsOneWidget);
      expect(find.text('☐'), findsNothing);
    });
  });

  group('the bar of formats', () {
    testWidgets('puts a new table at the cursor and edits its first cell '
        'in its grid (#257)', (tester) async {
      tester.view.physicalSize = const Size(1000, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final controller = TagTextController(text: 'Shop', hideMarks: true);
      addTearDown(controller.dispose);
      var formatted = 0;
      await tester.pumpWidget(
        app(
          Scaffold(
            body: ListView(
              children: [
                TwoRowTextField(
                  controller: controller,
                  twoRows: true,
                  boxes: true,
                  formats: true,
                  onFormatted: () => formatted++,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.showKeyboard(find.byType(TextField));
      tester.view.viewInsets = const FakeViewPadding(bottom: 600);
      addTearDown(tester.view.resetViewInsets);
      controller.selection = const TextSelection.collapsed(offset: 4);
      await tester.pumpAndSettle();
      await tester.tap(key('format-table'));
      await tester.pumpAndSettle();
      expect(formatted, 1);
      expect(controller.markdown, isTrue);
      expect(controller.text, 'Shop\n\n|  |  |\n| --- | --- |\n|  |  |');
      expect(find.byType(TableScreen), findsNothing);
      // In the field it is drawn as its grid, its first cell edited.
      expect(
        find.descendant(
          of: find.byType(EditableText).first,
          matching: find.byType(TableGrid),
        ),
        findsOneWidget,
      );
      final cell = find.descendant(
        of: key('grid-cell-0-0'),
        matching: find.byType(TextField),
      );
      expect(cell, findsOneWidget);
      await tester.enterText(cell, 'Item');
      await tester.pumpAndSettle();
      expect(controller.text, 'Shop\n\n| Item |  |\n| --- | --- |\n|  |  |');

      // A tap on another cell edits that one; the field's cursor stays.
      final cursor = controller.selection;
      await tester.tap(key('grid-cell-1-1'));
      await tester.pumpAndSettle();
      expect(find.byType(TableScreen), findsNothing);
      expect(
        find.descendant(
          of: key('grid-cell-1-1'),
          matching: find.byType(TextField),
        ),
        findsOneWidget,
      );
      expect(controller.selection, cursor);
    });
  });

  group('in the edit field (#152)', () {
    /// A formatted field holding [text] in two rows or plain, the
    /// keyboard up.
    Future<TagTextController> pumpField(
      WidgetTester tester,
      String text, {
      bool twoRows = true,
      double width = 400,
    }) async {
      tester.view.physicalSize = const Size(1000, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final controller = TagTextController(text: text, hideMarks: twoRows)
        ..markdown = true;
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        app(
          Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    TwoRowTextField(
                      controller: controller,
                      twoRows: twoRows,
                      boxes: true,
                      formats: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.showKeyboard(find.byType(TextField));
      tester.view.viewInsets = const FakeViewPadding(bottom: 600);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      return controller;
    }

    MarkdownTable tableOf(TagTextController controller) =>
        MarkdownTables.all(controller.text).single;

    /// The spans the field draws visibly: none of a table's source.
    List<String> drawn(WidgetTester tester) {
      final out = <String>[];
      tester
          .state<EditableTextState>(find.byType(EditableText).first)
          .buildTextSpan()
          .visitChildren((span) {
            if (span is TextSpan &&
                span.text != null &&
                span.style?.fontSize != 0.01) {
              out.add(span.text!);
            }
            return true;
          });
      return out;
    }

    for (final twoRows in [true, false]) {
      testWidgets('a table is its grid, its cells at a readable size and '
          'moving sideways, its source never drawn '
          '(${twoRows ? 'two rows' : 'plain'})', (tester) async {
        await pumpField(
          tester,
          'Readings\n\n${wide(headings: true)}\n\nDone',
          twoRows: twoRows,
          width: 300,
        );
        final grid = find.descendant(
          of: find.byType(EditableText).first,
          matching: find.byType(TableGrid),
        );
        expect(grid, findsOneWidget);
        // Not made smaller to fit: it moves sideways in the field.
        expect(
          find.descendant(of: grid, matching: find.byType(FittedBox)),
          findsNothing,
        );
        expect(
          tester.getSize(key('table-grid-sideways')).width,
          lessThanOrEqualTo(300),
        );
        expect(
          tester.getSize(key('grid-cell-1-1')).width,
          greaterThanOrEqualTo(TableScreen.narrowest),
        );
        final shown = drawn(tester).join();
        expect(shown, contains('Readings'));
        expect(shown, contains('Done'));
        expect(shown, isNot(contains('|')));
        expect(shown, isNot(contains('column1')));
        expect(shown, isNot(contains('<!--')));
      });
    }

    testWidgets('a tap on a cell in the plain field edits it in place, '
        'its change written into the field', (tester) async {
      final controller = await pumpField(tester, shop, twoRows: false);
      await tester.tap(key('grid-cell-2-0'));
      await tester.pumpAndSettle();
      expect(find.byType(TableScreen), findsNothing);
      await tester.enterText(find.byType(TextField).last, 'oats');
      await tester.pumpAndSettle();
      expect(controller.text, contains('| oats | 1 |'));
      final table = tableOf(controller);
      expect(controller.selection.isCollapsed, isTrue);
      expect([
        table.start,
        table.end,
      ], contains(controller.selection.baseOffset));
    });

    testWidgets('the cursor and a selection pass the table as one block', (
      tester,
    ) async {
      final controller = await pumpField(tester, '$shop\n\nBread');
      final table = tableOf(controller);
      controller.selection = TextSelection.collapsed(offset: table.start);
      await tester.pump();
      // The bottom row shows the table as its sign.
      expect(key('two-row-table'), findsOneWidget);
      expect(
        tester
            .widget<RichText>(
              find.descendant(
                of: key('two-row-before'),
                matching: find.byType(RichText),
              ),
            )
            .text
            .toPlainText(),
        isEmpty,
      );

      // ◀ from before it goes on in the text; ▶ goes into its grid
      // (#257).
      await tester.tap(key('two-row-back'));
      await tester.pump();
      expect(controller.selection.baseOffset, table.start - 1);
      expect(key('two-row-table'), findsNothing);

      // Set inside it, an end goes on in the way it moved.
      controller.selection = TextSelection.collapsed(offset: table.start + 3);
      expect(controller.selection.baseOffset, table.end);
      controller.selection = TextSelection.collapsed(offset: table.end - 3);
      expect(controller.selection.baseOffset, table.start);
      controller.selection = TextSelection(
        baseOffset: 2,
        extentOffset: table.start + 5,
      );
      expect(controller.selection.baseOffset, 2);
      expect(controller.selection.extentOffset, table.end);
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('Shift and an arrow key select past it as one block', (
      tester,
    ) async {
      final controller = await pumpField(
        tester,
        '$shop\n\nBread',
        twoRows: false,
      );
      final table = tableOf(controller);
      controller.selection = TextSelection.collapsed(offset: table.end);
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(
        controller.selection,
        TextSelection(baseOffset: table.end, extentOffset: table.start),
      );
      expect(find.byType(TableGrid), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('typing right before or after it goes on a line of its own', (
      tester,
    ) async {
      final controller = await pumpField(tester, shop);
      var table = tableOf(controller);
      controller.selection = TextSelection.collapsed(offset: table.start);
      await tester.pump();
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: shop.replaceRange(table.start, table.start, 'x'),
          selection: TextSelection.collapsed(offset: table.start + 1),
        ),
      );
      await tester.pump();
      expect(
        controller.text,
        shop.replaceRange(table.start, table.start, 'x\n'),
      );
      expect(controller.selection.baseOffset, table.start + 1);
      final before = controller.text;
      table = tableOf(controller);
      controller.selection = TextSelection.collapsed(offset: table.end);
      await tester.pump();
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: '${before}y',
          selection: TextSelection.collapsed(offset: before.length + 1),
        ),
      );
      await tester.pump();
      expect(controller.text, '$before\n\ny');
      expect(controller.selection.baseOffset, controller.text.length);
      expect(tableOf(controller).end, table.end);

      // A line break it needs is not taken; the cursor goes on.
      final text = controller.text;
      controller.selection = TextSelection.collapsed(offset: table.start);
      await tester.pump();
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: text.replaceRange(table.start - 1, table.start, ''),
          selection: TextSelection.collapsed(offset: table.start - 1),
        ),
      );
      await tester.pump();
      expect(controller.text, text);
      expect(controller.selection.baseOffset, table.start - 1);
    });

    testWidgets('deleting it takes it whole, asking when it holds words', (
      tester,
    ) async {
      final controller = await pumpField(tester, '$shop\n\nBread');
      final table = tableOf(controller);
      final text = controller.text;
      Future<void> backspace() async {
        controller.selection = TextSelection.collapsed(offset: table.end);
        await tester.pump();
        tester.testTextInput.updateEditingValue(
          TextEditingValue(
            text: text.replaceRange(table.end - 1, table.end, ''),
            selection: TextSelection.collapsed(offset: table.end - 1),
          ),
        );
        await tester.pumpAndSettle();
      }

      await backspace();
      expect(find.text('Delete the table?'), findsOneWidget);
      expect(controller.text, text);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(controller.text, text);

      await backspace();
      await tester.tap(key('table-delete-confirm'));
      await tester.pumpAndSettle();
      expect(
        controller.text,
        text.replaceRange(table.start, table.end + 1, ''),
      );
      expect(controller.text, '# Shop\n\n\nBread');
      expect(controller.selection.baseOffset, table.start);
      expect(key('table-0'), findsNothing);
    });

    testWidgets('an empty table goes without asking', (tester) async {
      const empty = 'Shop\n\n|  |  |\n| --- | --- |\n|  |  |';
      final controller = await pumpField(tester, empty);
      final table = tableOf(controller);
      controller.selection = TextSelection.collapsed(offset: table.end);
      await tester.pump();
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: empty.substring(0, empty.length - 1),
          selection: TextSelection.collapsed(offset: empty.length - 1),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(controller.text, 'Shop\n');
    });
  });

  group('on a card', () {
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

    testWidgets('a table opens full screen and its cell is written as an '
        'edit of the Note', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final id = notes.capture(shop, format: TextFormats.markdown).id;
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Search and browse'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('All Notes'));
      await tester.pumpAndSettle();
      // On a cell of the header row: a tag in a cell searches.
      // Under the header row: a heading's tap sorts (obf-1052).
      await tester.tap(find.text('oat', findRichText: true));
      await tester.pumpAndSettle();
      expect(find.byType(TableScreen), findsOneWidget);
      await tester.tap(key('cell-2-0'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'oats');
      await tester.pageBack();
      await tester.pumpAndSettle();
      final note = notes.byId(id)!;
      expect(note.text, contains('| oats | 1 |'));
      expect(note.textFormat, TextFormats.markdown);
      expect(find.text('oats'), findsOneWidget);
    });

    /// Opens the Note editor on [card] with the keyboard up, the bar of
    /// formats shown in full.
    Future<TagTextController> openEditor(
      WidgetTester tester,
      String card,
    ) async {
      tester.view.physicalSize = const Size(1000, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Search and browse'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('All Notes'));
      await tester.pumpAndSettle();
      await tester.longPress(find.textContaining(card).first);
      await tester.pumpAndSettle();
      await tester.showKeyboard(find.byType(TextField));
      tester.view.viewInsets = const FakeViewPadding(bottom: 600);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      return tester.widget<TextField>(find.byType(TextField)).controller!
          as TagTextController;
    }

    /// The table button with the cursor at [cursor], in the Note's text:
    /// the table it goes into or puts in is edited in its grid in the
    /// field (#257), its first cell being edited; the words typed there
    /// are [typed].
    Future<void> tableButton(
      WidgetTester tester,
      TagTextController field,
      int cursor, {
      String? typed,
    }) async {
      // The cursor back in the Note's text.
      tester
          .widget<TextField>(find.byType(TextField).first)
          .focusNode
          ?.requestFocus();
      await tester.pumpAndSettle();
      field.selection = TextSelection.collapsed(offset: cursor);
      await tester.pumpAndSettle();
      await tester.tap(key('format-table'));
      await tester.pumpAndSettle();
      expect(find.byType(TableScreen), findsNothing);
      final cell = find.descendant(
        of: key('grid-cell-0-0'),
        matching: find.byType(TextField),
      );
      expect(cell, findsOneWidget);
      if (typed != null) {
        tester.testTextInput.updateEditingValue(
          TextEditingValue(
            text: typed,
            selection: TextSelection.collapsed(offset: typed.length),
          ),
        );
        await tester.pumpAndSettle();
      }
    }

    /// The words of the cell being edited.
    String editedCell(WidgetTester tester) => tester
        .widget<TextField>(
          find.descendant(
            of: find.byType(TableGrid),
            matching: find.byType(TextField),
          ),
        )
        .controller!
        .text;

    testWidgets('the table button edits the table it put in, also where '
        'keeping the first format gives a new box its id (#154)', (
      tester,
    ) async {
      final id = notes.capture('Milk').id;
      final field = await openEditor(tester, 'Milk');
      field.selection = const TextSelection.collapsed(offset: 4);
      await tester.pumpAndSettle();
      await tester.tap(key('two-row-insert-box'));
      await tester.pumpAndSettle();
      expect(field.text, 'Milk☐');

      await tableButton(tester, field, field.text.length, typed: 'Item');
      expect(field.markdown, isTrue);
      expect(field.text, contains('| Item |  |'));

      // In that table the button goes into it, the words there.
      await tableButton(tester, field, field.text.indexOf('Item'));
      expect(editedCell(tester), 'Item');

      await tester.pageBack();
      await tester.pumpAndSettle();
      final note = notes.byId(id)!;
      expect(note.textFormat, TextFormats.markdown);
      expect(note.boxes, hasLength(1));
      expect(note.shownText, contains('Milk☐'));
      expect(note.shownText, contains('| Item |  |'));
    });

    testWidgets('in a formatted Note the table button edits the table it '
        'put in after a new box, and a second one beside the first', (
      tester,
    ) async {
      final id = notes
          .capture('$shop\n\nBread', format: TextFormats.markdown)
          .id;
      final field = await openEditor(tester, 'Bread');
      field.selection = TextSelection.collapsed(offset: field.text.length);
      await tester.pumpAndSettle();
      await tester.tap(key('two-row-insert-box'));
      await tester.pumpAndSettle();

      await tableButton(tester, field, field.text.length, typed: 'Second');
      expect(field.text, contains('| Second |  |'));
      expect(find.byType(TableGrid), findsNWidgets(2));

      // The first table is gone into itself.
      await tableButton(tester, field, field.text.indexOf('Item'));
      expect(editedCell(tester), 'Item');
      expect(
        find.descendant(
          of: find.byType(TableGrid).first,
          matching: find.byType(TextField),
        ),
        findsOneWidget,
      );

      await tester.pageBack();
      await tester.pumpAndSettle();
      final note = notes.byId(id)!;
      expect(note.boxes, hasLength(2));
      expect(note.shownText, contains('| Second |  |'));
    });

    testWidgets('a card shows the first ten rows of a long table and lays '
        'out no more until "Show all" unfolds them', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      notes.capture(wide(rows: 200), format: TextFormats.markdown);
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Search and browse'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('All Notes'));
      await tester.pumpAndSettle();
      expect(key('table-0-row-10'), findsOneWidget);
      expect(key('table-0-row-11'), findsNothing);
      await tester.tap(find.text('Show all 200'));
      await tester.pumpAndSettle();
      // In place: the full screen stays closed.
      expect(find.byType(TableScreen), findsNothing);
      expect(
        find.byKey(const ValueKey('table-0-row-200'), skipOffstage: false),
        findsOneWidget,
      );
    });

    testWidgets('the ⋮ of a card\'s table copies it, each box as it shows, '
        'taking its own tap (obf-1050)', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final id = notes.capture(shop, format: TextFormats.markdown).id;
      final box = notes.byId(id)!.boxes.single;
      Boxes(store).tick(id, box.id, BoxState.done);
      final photos = FakePhotos();
      await tester.pumpWidget(OldBrainFixApp(store: store, photos: photos));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Search and browse'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('All Notes'));
      await tester.pumpAndSettle();

      await tester.tap(key('table-menu-2'));
      await tester.pumpAndSettle();
      expect(find.byType(TableScreen), findsNothing);
      // Only read here: Copy alone.
      expect(key('table-menu-up'), findsNothing);
      expect(key('table-menu-delete'), findsNothing);
      await tester.tap(key('table-menu-copy'));
      await tester.pumpAndSettle();
      expect(
        photos.copiedHtml.single.text,
        '| Item | Qty |\n| --- | --: |\n| ✅ **milk** #dairy | 2 |\n'
        '| oat | 1 |',
      );
      expect(find.byType(TableScreen), findsNothing);
      expect(find.byType(NoteEditorScreen), findsNothing);
      expect(notes.byId(id)?.text, contains('| oat | 1 |'));
    });

    testWidgets('the ⋮ of a table on a search\'s card opens its menu, not '
        'the Note', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      notes.capture(shop, format: TextFormats.markdown);
      final photos = FakePhotos();
      await tester.pumpWidget(OldBrainFixApp(store: store, photos: photos));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Search and browse'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'oat');
      await tester.pump(BrowserSearchField.pause);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('table-menu-2')).first);
      await tester.pumpAndSettle();
      expect(find.byType(NoteEditorScreen), findsNothing);
      await tester.tap(key('table-menu-copy'));
      await tester.pumpAndSettle();
      expect(photos.copiedHtml, hasLength(1));
      expect(find.byType(NoteEditorScreen), findsNothing);
      expect(find.byType(TableScreen), findsNothing);
    });

    testWidgets('a tap on a column\'s heading on a search\'s card sorts its '
        'rows, opening neither the Note nor the table (obf-1052)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final id = notes.capture(fruit, format: TextFormats.markdown).id;
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Search and browse'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'pear');
      await tester.pump(BrowserSearchField.pause);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('table-0-sort-1')).first);
      await tester.pumpAndSettle();
      expect(find.byType(NoteEditorScreen), findsNothing);
      expect(find.byType(TableScreen), findsNothing);
      expect(find.byIcon(Icons.arrow_upward), findsOneWidget);
      expect(notes.byId(id)?.text, fruit);
    });

    testWidgets('a box ticked on the card keeps its tick when a cell is '
        'written; one typed into a cell becomes a box', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final id = notes.capture(shop, format: TextFormats.markdown).id;
      final box = notes.byId(id)!.boxes.single;
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Search and browse'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('All Notes'));
      await tester.pumpAndSettle();
      await tester.tap(key('box-${box.id}'));
      await tester.pumpAndSettle();
      await tester.tap(key('box-done'));
      await tester.pumpAndSettle();

      // Under the header row: a heading's tap sorts (obf-1052).
      await tester.tap(find.text('oat', findRichText: true));
      await tester.pumpAndSettle();
      expect(find.text('✅'), findsOneWidget);
      await tester.tap(key('cell-2-0'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '✅ oats');
      await tester.tap(key('cell-2-1'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      final note = notes.byId(id)!;
      expect(note.boxes.map((b) => b.state), [BoxState.done, BoxState.done]);
      expect(note.boxes.first.id, box.id);
      expect(note.shownText, contains('| ✅ **milk** #dairy | 2 |'));
      expect(note.shownText, contains('| ✅ oats | 1 |'));
    });
  });
}
