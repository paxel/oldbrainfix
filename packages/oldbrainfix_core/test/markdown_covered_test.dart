import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

/// [spans] as a short string: text in quotes, the others by name around
/// what is inside them, as `markdown_test.dart` writes them.
String _tree(List<MarkdownSpan> spans) => [
  for (final s in spans)
    switch (s.kind) {
      MarkdownSpanKind.text => '"${s.text}"',
      MarkdownSpanKind.code => 'code"${s.text}"',
      MarkdownSpanKind.link => 'link<${s.url}>(${_tree(s.children)})',
      _ => '${s.kind.name}(${_tree(s.children)})',
    },
].join(' ');

/// The one line of [text] as [_tree] writes its parts.
String _line(String text) => _tree(Markdown.parse(text).single.spans);

/// Whether any part of [spans], or of the parts inside them, is covered.
bool _covers(List<MarkdownSpan> spans) =>
    spans.any((s) => s.kind == MarkdownSpanKind.covered || _covers(s.children));

void main() {
  group('reading (obf-1190)', () {
    test('covered text is two bars on both sides', () {
      const text = '||pw|| a ||🧠 ü||';
      expect(_line(text), 'covered("pw") " a " covered("🧠 ü")');
      final pw = Markdown.parse(text).single.spans.first;
      expect((pw.start, pw.contentStart, pw.contentEnd, pw.end), (0, 2, 4, 6));
      expect(MarkdownSpanKind.covered.name, 'covered');
    });

    test('it holds the formats of a line, and they hold it', () {
      expect(
        _line('||**b** [c]{.red} ==d==||'),
        'covered(bold("b") " " styled("c") " " highlight("d"))',
      );
      expect(
        _line('**||a||** [||b||](https://x.org) ==||c||=='),
        'bold(covered("a")) " " link<https://x.org>(covered("b")) " " '
        'highlight(covered("c"))',
      );
    });

    test('bars that do not flank, or not two of them, show as written', () {
      for (final text in [
        'a || b',
        '|x|',
        '|||x|||',
        '||||',
        r'\||x||',
        '`||x||`',
        '|| x||',
        '||x ||',
        'a||b',
      ]) {
        expect(
          _covers(Markdown.parse(text).single.spans),
          isFalse,
          reason: text,
        );
      }
      expect(Markdown.uses('a || b'), isFalse);
      expect(Markdown.uses(r'\||x||'), isFalse);
    });

    test('a pair that flanks between words covers what lies between', () {
      expect(_line('x||y and y||z'), '"x" covered("y and y") "z"');
      expect(_line('||a||b||'), 'covered("a") "b||"');
    });

    test('a table splits its lines at every bar, so none is covered', () {
      const text =
          '| a | b |\n|---|---|\n| ||c|| | d |\n'
          '| \\|\\|e\\|\\| | f |\n||g||\n\n||h||';
      final blocks = Markdown.parse(text);
      expect([
        for (final b in blocks.take(5)) b.kind,
      ], List.filled(5, MarkdownBlockKind.table));
      for (final b in blocks.take(5)) {
        expect(_covers(b.spans), isFalse, reason: '${b.line}');
      }
      final table = blocks.first.table;
      expect(table?.rows.length, 4);
      expect(table?.rows[2].cells.first.visible, '||e||');
      expect(table?.rows[3].cells[1].visible, 'g');
      expect(_tree(blocks.last.spans), 'covered("h")');
    });
  });

  group('taken as plain text (obf-1190)', () {
    test('the visible text has its words, search and the AI with it', () {
      expect(Markdown.plain('pin ||1234|| ok'), 'pin 1234 ok');
      expect(Markdown.uses('pin ||1234|| ok'), isTrue);
    });

    test('the HTML holds its words in a span, not covered', () {
      expect(
        Markdown.html('a ||b **c**|| d'),
        '<p>a <span>b <strong>c</strong></span> d</p>\n',
      );
    });

    test('a plain text escaped holds no covered text', () {
      const text = '||x|| a||b';
      final escaped = Markdown.escape(text);
      expect(escaped, r'\|\|x\|\| a\|\|b');
      expect(Markdown.plain(escaped), text);
      expect(Markdown.uses(escaped), isFalse);
    });

    test('its closing bars typed are a shortcut', () {
      expect(Markdown.shortcutAt('||pw||', 6), isTrue);
      expect(Markdown.shortcutAt('||pw||', 5), isFalse);
      expect(Markdown.shortcutAt('||pw|', 5), isFalse);
    });
  });

  group('on the screen (obf-1190)', () {
    test('covered text reads as three dots, whatever its length', () {
      expect(Markdown.coveredMask, '•••');
      expect(Markdown.screenText('pin ||1234|| ok'), 'pin ••• ok');
      expect(Markdown.screenText('**||my long pass||** x'), '••• x');
      expect(Markdown.screenText('a **b ||c||** d'), 'a b ••• d');
      expect(Markdown.screenText('||a1|| and **||b2||**'), '••• and •••');
      expect(Markdown.screenText('# ||h||\n- ||i||'), '•••\n•••');
    });

    test('what covers nothing reads as the visible text', () {
      for (final text in [
        'a || b',
        '`||x||` y',
        '\\||x||',
        'pin ||1234|| ok\n| a | b |\n|---|---|\n| ||c|| | d |',
      ]) {
        expect(
          Markdown.screenText(text),
          Markdown.plain(text).replaceAll('1234', '•••'),
          reason: text,
        );
      }
    });

    test('only a formatted text covers', () {
      expect(TextFormats.screen(TextFormats.plain, 'pin ||1'), 'pin ||1');
      expect(
        TextFormats.screen(TextFormats.markdown, 'pin ||1234||'),
        'pin •••',
      );
      expect(TextFormats.screen(TextFormats.code, '||x||'), '||x||');
    });

    test("a Note's name and calendar entry cover it, search does not", () {
      final store = Store.inMemory(clock: () => DateTime.utc(2026, 12, 3, 9));
      addTearDown(store.close);
      final note = Notes(store)
          .capture('PIN ||1234||\nfor the bank', format: TextFormats.markdown);
      expect(note.screenText, 'PIN •••\nfor the bank');
      expect(note.shownName, 'PIN •••\nfor the bank');
      expect(note.calendarText, 'PIN •••\nfor the bank');
      expect(note.visibleText, 'PIN 1234\nfor the bank');
      expect(Search(store).notes('1234').single.id, note.id);
    });
  });

  group('editing (obf-1190)', () {
    const covered = MarkdownSpanKind.covered;

    test('a cursor covers the word, or uncovers it', () {
      expect(Markdown.toggle('buy milk now', 5, 5, covered), (
        text: 'buy ||milk|| now',
        start: 7,
        end: 7,
      ));
      expect(Markdown.toggle('buy ||milk|| now', 7, 7, covered), (
        text: 'buy milk now',
        start: 5,
        end: 5,
      ));
      expect(Markdown.toggle('', 0, 0, covered), (
        text: '||||',
        start: 2,
        end: 2,
      ));
    });

    test('a selection of covered lines uncovers them', () {
      expect(Markdown.toggle('||a||\n||b||', 0, 11, covered), (
        text: 'a\nb',
        start: 0,
        end: 3,
      ));
    });

    test('the lines of a table stay as they are', () {
      const table = '| a | b |\n|---|---|\n| c | d |';
      expect(Markdown.toggle(table, 22, 22, covered).text, table);
      expect(Markdown.toggle(table, 0, table.length, covered).text, table);
      // Bold goes into a cell, as before.
      expect(
        Markdown.toggle(table, 22, 22, MarkdownSpanKind.bold).text,
        '| a | b |\n|---|---|\n| **c** | d |',
      );
      // A line above the table gets it, the table's lines not.
      expect(
        Markdown.toggle('x\n| a | b |\n|---|---|', 0, 21, covered).text,
        '||x||\n| a | b |\n|---|---|',
      );
    });
  });
}
