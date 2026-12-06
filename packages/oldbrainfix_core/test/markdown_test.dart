import 'dart:math';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'conflicts_test.dart' as conflicts;
import 'remove_media_test.dart' show extracted, photo;
import 'sent_items_test.dart' as sent;
import 'sync_test.dart' show ticking;

/// [spans] as a short string: text in quotes, the others by name around
/// what is inside them.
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

void main() {
  group('reading', () {
    test('each format is a part of its line, its source where it lies', () {
      const text = '**bold** *it* ~~gone~~ `co de` [site](https://x.org)';
      expect(
        _line(text),
        'bold("bold") " " italic("it") " " strike("gone") " " code"co de" '
        '" " link<https://x.org>("site")',
      );
      final [bold, ..., link] = Markdown.parse(text).single.spans;
      expect(text.substring(bold.start, bold.end), '**bold**');
      expect(text.substring(bold.contentStart, bold.contentEnd), 'bold');
      expect(text.substring(link.contentStart, link.contentEnd), 'site');
      expect(text.substring(link.contentEnd, link.end), '](https://x.org)');
      expect(_line('__b__ _i_'), 'bold("b") " " italic("i")');
      expect(_line('***x***'), 'italic(bold("x"))');
      expect(_line('**a *b* c**'), 'bold("a " italic("b") " c")');
      expect(_line('[**a** b](u)'), 'link<u>(bold("a") " b")');
    });

    test('emphasis follows the flanking rules', () {
      expect(_line('2 * 3 * 4'), '"2 * 3 * 4"');
      expect(_line('2*3*4'), '"2" italic("3") "4"');
      expect(_line('snake_case_name'), '"snake_case_name"');
      expect(_line('**unclosed'), '"**unclosed"');
      expect(_line('a * not it*'), '"a * not it*"');
      expect(_line('~x~ ~~~x~~~'), '"~x~ ~~~x~~~"');
      expect(_line(r'\*not\* \\'), r'"*" "not" "*" " " "\"');
      expect(_line('``a`b``'), 'code"a`b"');
      expect(_line('` x `'), 'code"x"');
      expect(_line('`open'), '"`open"');
    });

    test('lines are headings, quotes, items or paragraph lines', () {
      const text =
          '# One\n## Two\n> said\n- a\n  - b\n* c\n+ d\n1. one\n1. two\n'
          '   1. sub\n3. three\n\n5. five';
      expect(
        [
          for (final b in Markdown.parse(text))
            '${b.kind.name} ${b.level} ${b.number} ${b.visible}',
        ],
        [
          'heading1 0 0 One',
          'heading2 0 0 Two',
          'quote 0 0 said',
          'bullet 0 0 a',
          'bullet 1 0 b',
          'bullet 0 0 c',
          'bullet 0 0 d',
          'numbered 0 1 one',
          'numbered 0 2 two',
          'numbered 1 1 sub',
          'numbered 0 3 three',
          'paragraph 0 0 ',
          'numbered 0 5 five',
        ],
      );
      expect(Markdown.parse('a\r\nb\rc').map((b) => b.line), [0, 1, 2]);
    });

    test('whatever the subset does not know shows as it is written', () {
      for (final text in [
        '### Three',
        '#NoSpace',
        '``',
        '| a | b |',
        '![photo](u)',
        '<https://x.org>',
        '<b>bold</b>',
        '&amp;',
        '-x',
        '1.x',
        '1234567890. ten digits',
        '---',
        '    > four spaces',
        '[no link] (u)',
        '[a](u "title")',
      ]) {
        expect(Markdown.plain(text), text, reason: text);
        expect(Markdown.uses(text), isFalse, reason: text);
      }
      // No link inside a link.
      expect(_line('[a [b](c)](d)'), 'link<d>("a [b](c)")');
    });

    test('the visible text keeps every line break outside tables', () {
      expect(
        Markdown.plain('# Shop\r\n- **milk**\n\n> `x` [y](z)'),
        'Shop\r\nmilk\n\nx y',
      );
      expect(Markdown.uses('just text\n- '), isTrue);
      expect(Markdown.uses(r'just \*text\*'), isFalse);
    });

    test('a formatted text is stored as it is written, byte for byte', () {
      const source = '# Héading\r\n- **milk** 🧠\n\t* x\\y';
      final stored = StoredText.of(TextFormats.markdown, source);
      expect(
        stored.encode(),
        '{"format":"markdown","text":"# Héading\\r\\n- **milk** 🧠\\n\\t* x\\\\y"}',
      );
      final read = StoredText.read(stored.encode());
      expect(read.text, source);
      expect(read.editable, isTrue);
      expect(read.visible, 'Héading\r\nmilk 🧠\nx\\y');
    });

    test('the line of an offset counts every line break once', () {
      const text = 'a\r\nb\rc\nd';
      expect(
        [for (var i = 0; i <= text.length; i++) Markdown.lineAt(text, i)],
        [0, 0, 0, 1, 1, 2, 2, 3, 3],
      );
      expect(Markdown.lineAt('a\nb', -1), 0);
      expect(Markdown.lineAt('a\nb', 99), 1);
      expect(Markdown.lineAt('', 0), 0);
      expect(Markdown.lineAt('a\n', 2), 1);
    });
  });

  group('escaping', () {
    test('a plain text escaped reads as itself and uses no format', () {
      for (final text in [
        '# not a heading',
        '- not an item\n  + nor this\n1. nor this',
        '> nor a quote',
        '**not bold** *nor* ~~this~~ `or` [this](u) ![or](this)',
        r'C:\path\*x \\ end\',
        '#tag snake_case my_tag _x_ a~b ~~',
        '| a | b |\n|---|:-:|\n| c | d |',
        '- | -\n|-|\nx',
        '${MarkdownTables.headingColumnLine}\na|b\n-|-',
        '',
      ]) {
        final escaped = Markdown.escape(text);
        expect(Markdown.plain(escaped), text, reason: escaped);
        expect(Markdown.uses(escaped), isFalse, reason: escaped);
      }
      expect(Markdown.escape('#tag my_tag'), '#tag my_tag');
      expect(
        Markdown.escape('# x\n1. y\n* z'),
        r'\# x'
        '\n'
        r'1\. y'
        '\n'
        r'\* z',
      );
    });

    test('any text escaped reads as itself', () {
      const alphabet = [
        ' ', '\t', '\n', '\r', 'a', 'b', '1', '.', '#', '>', '-', '+', //
        '*', '_', '~', '`', '[', ']', '(', ')', '!', r'\', 'ü', '🧠',
        '\u00a0', '|', '|', ':', '-', '---', '\n|-|-|\n', '<!--',
        MarkdownTables.headingColumnLine,
      ];
      final random = Random(127);
      for (var n = 0; n < 3000; n++) {
        final text = [
          for (var i = random.nextInt(14); i > 0; i--)
            alphabet[random.nextInt(alphabet.length)],
        ].join();
        final escaped = Markdown.escape(text);
        expect(Markdown.plain(escaped), text, reason: escaped);
        expect(Markdown.uses(escaped), isFalse, reason: escaped);
      }
    });
  });

  group('tags and boxes', () {
    test('a tag in code or in a link\'s destination is no tag', () {
      const text = '#a `#b` [#c](https://x.org/#d) #e\n# Heading #f';
      expect(
        [for (final t in Markdown.tags(text)) t.tag],
        ['#a', '#c', '#e', '#f'],
      );
      // As plain text all count.
      expect(TextTags.find(text), hasLength(5));
    });

    test('a tag inside a web address is no tag', () {
      const text = 'see https://x.org/?#frag and #a';
      expect([for (final t in TextTags.find(text)) t.tag], ['#frag', '#a']);
      expect([for (final t in Markdown.plainTags(text)) t.tag], ['#a']);
      expect([for (final t in Markdown.tags(text)) t.tag], ['#a']);
    });

    test('a box at the start of an item reads as its glyph', () {
      const text = '- ☐ milk\n* ✅ **eggs**';
      expect(Markdown.plain(text), '☐ milk\n✅ eggs');
    });
  });

  group('web addresses', () {
    List<String> plain(String text) => [
      for (final (s, e) in Markdown.plainAutolinks(text)) text.substring(s, e),
    ];
    List<String> formatted(String text) => [
      for (final (s, e) in Markdown.autolinks(text)) text.substring(s, e),
    ];

    test('a bare http or https address is one, in any case', () {
      expect(plain('see https://x.org/a?b=1 and HTTP://y.de now'), [
        'https://x.org/a?b=1',
        'HTTP://y.de',
      ]);
      expect(
        plain('www.x.org ftp://x.org mailto:a@x.org https:// x'),
        <String>[],
      );
      expect(plain('xhttps://x.org 1https://x.org'), <String>[]);
      expect(plain('(https://x.org)'), ['https://x.org']);
    });

    test('it ends as GitHub\'s autolinks end', () {
      expect(plain('https://x.org. https://x.org/a, https://x.org/b:;!?'), [
        'https://x.org',
        'https://x.org/a',
        'https://x.org/b',
      ]);
      expect(plain('(see https://x.org/a_(b)) and https://x.org/c).'), [
        'https://x.org/a_(b)',
        'https://x.org/c',
      ]);
      expect(plain('<https://x.org>\nhttps://y.org z https://z.org　'), [
        'https://x.org',
        'https://y.org',
        'https://z.org',
      ]);
      expect(plain('https://x.org/a.b.c'), ['https://x.org/a.b.c']);
      expect(plain('https://x.org\u202fhttps://y.org\u2028'), [
        'https://x.org',
        'https://y.org',
      ]);
    });

    test('a formatted text has none in code, a code block or a link', () {
      const text =
          '`https://a.org` [https://b.org](https://c.org) **https://d.org** '
          r'*https://e.org*, https://f.org\_x'
          '\n```\nhttps://g.org\n```\n| https://h.org | b |\n|---|---|';
      expect(formatted(text), [
        'https://d.org',
        'https://e.org',
        'https://f.org',
        'https://h.org',
      ]);
      expect(plain(text), hasLength(7));
    });

    test('a glyph inside one gets no id', () {
      var n = 0;
      String counted() => '${++n}'.padLeft(32, '0');
      for (final format in [TextFormats.plain, TextFormats.markdown]) {
        final saved = TextBoxes.convert(
          'https://x.org/☐ ☐',
          format: format,
          newId: counted,
        );
        expect(saved, startsWith('https://x.org/☐ ☐'));
        expect(TextBoxes.find(saved), hasLength(1));
      }
    });
  });

  group('editing', () {
    test('a format goes on the word at the cursor and comes off again', () {
      final on = Markdown.toggle('buy milk now', 5, 5, MarkdownSpanKind.bold);
      expect(on, (text: 'buy **milk** now', start: 7, end: 7));
      expect(Markdown.toggle(on.text, 7, 7, MarkdownSpanKind.bold), (
        text: 'buy milk now',
        start: 5,
        end: 5,
      ));
      // At the word's end the word counts.
      expect(Markdown.toggle('milk', 4, 4, MarkdownSpanKind.italic), (
        text: '*milk*',
        start: 5,
        end: 5,
      ));
      // Without a word both marks go in, the cursor between them.
      expect(Markdown.toggle('a  b', 2, 2, MarkdownSpanKind.strike), (
        text: 'a ~~~~ b',
        start: 4,
        end: 4,
      ));
      // A tag's # goes with its word.
      expect(
        Markdown.toggle('see #garten', 7, 7, MarkdownSpanKind.bold).text,
        'see **#garten**',
      );
    });

    test('a selection is wrapped line by line, its spaces left out', () {
      expect(Markdown.toggle('buy milk now', 3, 9, MarkdownSpanKind.italic), (
        text: 'buy *milk* now',
        start: 3,
        end: 11,
      ));
      expect(Markdown.toggle('one\n\ntwo', 0, 8, MarkdownSpanKind.strike), (
        text: '~~one~~\n\n~~two~~',
        start: 2,
        end: 14,
      ));
      // When every piece has it, it comes off.
      expect(
        Markdown.toggle('**one**\n**two**', 0, 15, MarkdownSpanKind.bold),
        (text: 'one\ntwo', start: 0, end: 7),
      );
      // A piece without it gets it, the other keeps it.
      expect(
        Markdown.toggle('**one**\ntwo', 0, 11, MarkdownSpanKind.bold).text,
        '**one**\n**two**',
      );
      // Code gets more backticks than any inside it.
      expect(
        Markdown.toggle('x a`b y', 2, 5, MarkdownSpanKind.code).text,
        'x ``a`b`` y',
      );
      expect(Markdown.toggle('`', 0, 1, MarkdownSpanKind.code).text, '`` ` ``');
      expect(
        () => Markdown.toggle('x', 0, 1, MarkdownSpanKind.link),
        throwsArgumentError,
      );
    });

    test('a link goes on, changes its destination and comes off', () {
      final on = Markdown.link('see docs', 6, 6, ' https://x.org/a b(c) ');
      expect(on.text, r'see [docs](https://x.org/a%20b\(c\))');
      expect(
        Markdown.parse(on.text).single.spans.last.url,
        'https://x.org/a%20b(c)',
      );
      expect(
        Markdown.link(on.text, 6, 6, 'https://y.org').text,
        'see [docs](https://y.org)',
      );
      expect(Markdown.link(on.text, 6, 6, '  ').text, 'see docs');
      expect(Markdown.link('see ', 4, 4, 'https://x.org'), (
        text: 'see [https://x.org](https://x.org)',
        start: 5,
        end: 18,
      ));
      expect(Markdown.link('see', 1, 1, '').text, 'see');
      // A label made of a destination with brackets still reads as one.
      final bracketed = Markdown.link('', 0, 0, r'https://x.org/[a]\]').text;
      final [inserted] = Markdown.parse(bracketed).single.spans;
      expect(inserted.kind, MarkdownSpanKind.link);
      expect(inserted.visible, r'https://x.org/[a]\]');
      expect(inserted.url, r'https://x.org/[a]\]');
    });

    test('only a web or e-mail address or an app link is opened', () {
      for (final url in [
        'https://x.org',
        'HTTP://x.org/a',
        'mailto:ann@x.org',
        'MailTo:ann@x.org',
        'oldbrainfix://note/note:a',
        'OLDBRAINFIX://settings/backups',
      ]) {
        expect(Markdown.mayOpen(url), isTrue, reason: url);
      }
      for (final url in [
        'javascript:alert(1)',
        'file:///etc/passwd',
        'intent://x#Intent;end',
        'oldbrainfix://x',
        'oldbrainfix://file/../a',
        'tel:123',
        'data:text/html,x',
        'x.org',
        '//x.org',
        'https:x.org',
        ' https://x.org',
        'ʜttps://x.org',
        '',
      ]) {
        expect(Markdown.mayOpen(url), isFalse, reason: url);
      }
    });

    test('a line\'s format replaces its mark, and comes off again', () {
      expect(
        Markdown.toggleLine('one\ntwo', 0, 7, MarkdownBlockKind.numbered),
        (text: '1. one\n2. two', start: 3, end: 13),
      );
      expect(
        Markdown.toggleLine(
          '1. one\n2. two',
          0,
          13,
          MarkdownBlockKind.numbered,
        ),
        (text: 'one\ntwo', start: 0, end: 7),
      );
      expect(Markdown.toggleLine('  - one', 0, 0, MarkdownBlockKind.heading1), (
        text: '# one',
        start: 2,
        end: 2,
      ));
      expect(
        Markdown.toggleLine('  - one', 7, 7, MarkdownBlockKind.numbered).text,
        '  1. one',
      );
      expect(
        Markdown.toggleLine('1. a\nb', 5, 5, MarkdownBlockKind.numbered).text,
        '1. a\n2. b',
      );
      expect(Markdown.toggleLine('', 0, 0, MarkdownBlockKind.bullet), (
        text: '- ',
        start: 2,
        end: 2,
      ));
      // A selection ending at a line's start leaves that line out.
      expect(
        Markdown.toggleLine('a\nb', 0, 2, MarkdownBlockKind.quote).text,
        '> a\nb',
      );
      expect(
        Markdown.toggleLine('# a', 3, 3, MarkdownBlockKind.paragraph).text,
        'a',
      );
    });

    test('an item goes one level in and out', () {
      // The first item has none above it to go under (obf-1187).
      expect(Markdown.indent('- a\n- b\nc', 0, 9), (
        text: '- a\n  - b\nc',
        start: 0,
        end: 11,
      ));
      expect(
        Markdown.indent('  - a\n\t- b', 0, 10, out: true).text,
        '  - a\n  - b',
      );
      expect(Markdown.indent('- a', 0, 0, out: true).text, '- a');
    });

    test('a shortcut is told when typed', () {
      for (final (text, cursor) in [
        ('# ', 2),
        ('x\n## ', 5),
        ('- ', 2),
        ('* ', 2),
        ('1. ', 3),
        ('> ', 2),
        ('**x**', 5),
        ('a *x*', 5),
        ('~~x~~', 5),
        ('`x`', 3),
        ('[a](b)', 6),
      ]) {
        expect(Markdown.shortcutAt(text, cursor), isTrue, reason: text);
      }
      for (final (text, cursor) in [
        ('#', 1),
        ('#x', 2),
        ('>', 1),
        ('**x**', 4),
        ('**x', 3),
        ('- a', 3),
        ('2 * 3 *', 7),
      ]) {
        expect(Markdown.shortcutAt(text, cursor), isFalse, reason: text);
      }
    });

    test('the word at an offset', () {
      expect(Markdown.wordAt("it's a to-do, ok", 1), (0, 4));
      expect(Markdown.wordAt('call #to-do now', 8), (5, 11));
      expect(Markdown.wordAt('a , b', 2), (2, 2));
      expect(Markdown.wordAt('🧠x Straße', 9), (4, 10));
      expect(Markdown.wordAt('x', 9), (0, 1));
    });
  });

  group('tables', () {
    /// The rows of the table in [text] as their cells show.
    List<List<String>> rows(String text) => [
      for (final row in MarkdownTables.all(text).single.rows)
        [for (final cell in row.cells) cell.visible],
    ];

    test('a table is copied as its Markdown and as an HTML table (#324)', () {
      // The header row in <thead>, the rows in <tbody>, each cell escaped
      // and formatted; the Markdown as the editor writes it, the cells
      // beyond the columns left out; each box in the glyph of its state
      // and without its id. The same strings as `table.rs`'s test.
      final eggs = '☐${TextBoxes.encodeId('a1b2')}';
      final fail = '❌${TextBoxes.encodeId('c3d4')}';
      final text =
          'Before\n\n${MarkdownTables.headingColumnLine}\n'
          '|Item|  Count | Note|\n|:--|--:|:-:|\n'
          '| **Milk** | 2 | a \\| b <i> & |\n'
          '| $eggs Eggs | `x` | $fail| beyond |\n\nAfter';
      const states = {'a1b2': BoxState.done};
      final copied = MarkdownTables.copy(
        text,
        text.indexOf('| **Milk**'),
        states,
      );
      expect(
        copied?.markdown,
        '<!-- first column headings -->\n| Item | Count | Note |\n'
        '| :-- | --: | :-: |\n| **Milk** | 2 | a \\| b <i> & |\n'
        '| ✅ Eggs | `x` | ❌ |',
      );
      expect(
        copied?.html,
        '<table><thead><tr><th align="left">Item</th>'
        '<th align="right">Count</th><th align="center">Note</th></tr>'
        '</thead><tbody><tr><th align="left"><strong>Milk</strong></th>'
        '<td align="right">2</td><td align="center">a | b &lt;i&gt; &amp;'
        '</td></tr><tr><th align="left">✅ Eggs</th><td align="right">'
        '<code>x</code></td><td align="center">❌</td></tr></tbody>'
        '</table>\n',
      );
      bool tags(String s) => s.runes.any((c) => c >= 0xE0000 && c <= 0xE007F);
      expect(tags(copied?.markdown ?? '') || tags(copied?.html ?? ''), false);
      // The same from the line before its header row, and none outside it.
      expect(
        MarkdownTables.copy(
          text,
          text.indexOf(MarkdownTables.headingColumnLine),
          states,
        ),
        copied,
      );
      expect(MarkdownTables.copy(text, 0, states), isNull);
      expect(MarkdownTables.copy(text, text.length, states), isNull);
    });

    test('a table without rows or alignment copies its header alone', () {
      final copied = MarkdownTables.copy('| a | b |\n| --- | --- |', 0);
      expect(copied?.markdown, '| a | b |\n| --- | --- |');
      expect(
        copied?.html,
        '<table><thead><tr><th>a</th><th>b</th></tr></thead></table>\n',
      );
    });

    test('a copied table reads as the same table when pasted (#324)', () {
      const text = '| x | y |\n|--:|:-:|\n| 1 \\| 2 | **b** |\n| | c |';
      final copied = MarkdownTables.copy(text, 0);
      final markdown = copied?.markdown ?? '';
      expect(
        MarkdownTables.at(markdown, 0)?.aligns,
        MarkdownTables.at(text, 0)?.aligns,
      );
      expect(rows(markdown), rows(text));
      expect(MarkdownTables.copy(markdown, 0), copied);
    });

    test('a table is a header row, a delimiter row and the rows under', () {
      const text =
          'Shop\n'
          '| Item | **Qty** | Note |\n'
          '|:-----|----:|:-:|\n'
          '| milk | 2 |\n'
          '| eggs | 6 | free range | beyond |\n'
          'bread | 1 | `a\\|b` \\| c\n'
          '\n'
          'after';
      final blocks = Markdown.parse(text);
      expect(blocks, hasLength(8));
      expect(
        [for (final b in blocks) b.kind.name],
        [
          'paragraph',
          for (var i = 0; i < 5; i++) 'table',
          'paragraph',
          'paragraph',
        ],
      );
      expect(
        [for (final b in blocks) b.row],
        [null, 0, null, 1, 2, 3, null, null],
      );
      final table = blocks[1].table!;
      expect(identical(table, blocks[5].table), isTrue);
      expect((table.firstLine, table.delimiterLine, table.lastLine), (1, 2, 5));
      expect(text.substring(table.start, table.end), startsWith('| Item'));
      expect(text.substring(table.end), '\n\nafter');
      expect(table.aligns, [
        MarkdownAlign.left,
        MarkdownAlign.right,
        MarkdownAlign.center,
      ]);
      expect(table.headingColumn, isFalse);
      expect(rows(text), [
        ['Item', 'Qty', 'Note'],
        ['milk', '2', ''],
        ['eggs', '6', 'free range'],
        ['bread', '1', 'a|b | c'],
      ]);
      // A cell is one line of parts; a short row's missing cell lies at
      // its end.
      final head = table.rows.first.cells[1];
      expect(text.substring(head.start, head.end), '**Qty**');
      expect(_tree(head.spans), 'bold("Qty")');
      final missing = table.rows[1].cells[2];
      expect(
        (missing.start, missing.end),
        (table.rows[1].end, table.rows[1].end),
      );
      expect(_tree(blocks[5].spans), '"bread" "1" code"a|b" " " "|" " c"');
      expect(blocks[5].visible, 'bread 1 a|b | c');
      // One column, and a table in a text of CRLF lines.
      expect(rows('a\r\n|-\r\nb'), [
        ['a'],
        ['b'],
      ]);
      expect(rows('|x|\n|---|\n||'), [
        ['x'],
        [''],
      ]);
    });

    test('a pipe after a backslash is part of its cell', () {
      expect(
        rows(
          r'a \| b | c'
          '\n'
          '-|-',
        ),
        [
          ['a | b', 'c'],
        ],
      );
      // As GFM splits a row, a `\` before a pipe always keeps it in.
      expect(
        rows(
          r'a \\| b | c'
          '\n'
          '-|-',
        ),
        [
          [r'a \| b', 'c'],
        ],
      );
    });

    test('what is no table shows as it is written', () {
      for (final text in [
        '| a | b |\n|---|',
        'a | b\n---',
        'a\n---',
        'a | b\n- | -',
        '# a | b\n--|--',
        'a | b\n|--|:x:|',
        'a | b\n|--||',
        '    a | b\n--|--',
        '<!-- x --> | b\n--|--',
        '|\n|-|',
      ]) {
        expect(
          Markdown.parse(text).any((b) => b.kind == MarkdownBlockKind.table),
          isFalse,
          reason: text,
        );
        expect(MarkdownTables.all(text), isEmpty, reason: text);
      }
    });

    test('a table ends where a line is no row of it', () {
      for (final after in [
        '',
        '  ',
        '# x',
        '> x',
        '- x',
        '1. x',
        '```',
        '~~~ x',
        '---',
        '* * *',
        '<!-- x -->',
        '    x | y',
        '|',
      ]) {
        final text = 'a | b\n-|-\nc | d\n$after\ne | f';
        expect(MarkdownTables.all(text).single.lastLine, 2, reason: after);
      }
      // A row needs no pipe, as in GFM.
      expect(MarkdownTables.all('a | b\n-|-\nc\nd').single.lastLine, 3);
    });

    test('the line before the header row marks the first column', () {
      const line = MarkdownTables.headingColumnLine;
      final table = MarkdownTables.all('x\n  $line \na | b\n-|-\nc | d').single;
      expect(table.headingColumn, isTrue);
      expect((table.firstLine, table.delimiterLine), (1, 3));
      expect(Markdown.parse('$line\na|b\n-|-')[0].row, isNull);
      // Alone, it is a line as written.
      expect(MarkdownTables.all('$line\nx'), isEmpty);
      expect(Markdown.plain('$line\nx'), '$line\nx');
    });

    test('a table reads as its cells, without its marks', () {
      const line = MarkdownTables.headingColumnLine;
      expect(
        Markdown.plain('# T\r\n$line\r\n| a | *b* |\r\n|---|---|\r\n|  | c |'),
        'T\r\na b\r\nc',
      );
      expect(Markdown.plain('a | b\n-|-'), 'a b');
      expect(Markdown.uses('a | b\n-|-'), isTrue);
      expect(
        [for (final t in Markdown.tags('#a | `#b`\n-|-\n#c | d')) t.tag],
        ['#a', '#c'],
      );
    });

    test('a cell is read and written, staying one cell of one line', () {
      const text = 'Before\n\n| a | b \\| c |\n|---|--:|\n| d |\n\nAfter';
      final at = text.indexOf('| a');
      expect(MarkdownTables.cell(text, at, 0, 1), 'b | c');
      expect(MarkdownTables.cell(text, at, 1, 1), '');
      expect(MarkdownTables.cell(text, at, 2, 0), isNull);
      expect(MarkdownTables.cell(text, 0, 0, 0), isNull);
      for (final (cell, written) in [
        ('# x', '# x'),
        ('- x', '- x'),
        ('a|b', r'a\|b'),
        ('`a|b`', r'`a\|b`'),
        ('a\r\nb\nc\rd', 'a b c d'),
        ('  **x**\t', '**x**'),
        (r'x\', r'x\'),
      ]) {
        final change = MarkdownTables.setCell(text, at, 1, 1, cell);
        expect(
          change.text,
          'Before\n\n| a | b \\| c |\n| --- | --: |\n| d | $written |\n\nAfter',
          reason: cell,
        );
        expect(
          change.text.substring(change.start, change.end),
          startsWith('| a'),
        );
        final table = MarkdownTables.all(change.text).single;
        expect(table.rows.length, 2, reason: cell);
        expect(
          MarkdownTables.cell(change.text, change.start, 1, 1),
          cell.replaceAll(RegExp('\r\n|\r|\n'), ' ').trim(),
          reason: cell,
        );
      }
      // A header cell that would begin a heading or an item stays a cell.
      final heading = MarkdownTables.setCell(text, at, 0, 0, '# x');
      expect(MarkdownTables.cell(heading.text, heading.start, 0, 0), '# x');
      expect(MarkdownTables.setCell(text, at, 2, 0, 'x').text, text);
    });

    test('rows and columns go in, move and go', () {
      const text = 'x\r\n| a | b |\r\n|:-|-:|\r\n| c | d | e |\r\n\r\ny';
      final at = text.indexOf('|');
      String table(MarkdownChange change) =>
          change.text.substring(change.start, change.end);
      expect(
        table(MarkdownTables.insertRow(text, at, 0)),
        '|  |  |\r\n| :-- | --: |\r\n| a | b |\r\n| c | d | e |',
      );
      expect(
        table(MarkdownTables.insertRow(text, at, 2)),
        '| a | b |\r\n| :-- | --: |\r\n| c | d | e |\r\n|  |  |',
      );
      expect(
        table(MarkdownTables.insertColumn(text, at, 1)),
        '| a |  | b |\r\n| :-- | --- | --: |\r\n| c |  | d | e |',
      );
      // A cell written beyond the columns stays beyond them.
      expect(
        table(MarkdownTables.insertColumn(text, at, 2)),
        '| a | b |  |\r\n| :-- | --: | --- |\r\n| c | d |  | e |',
      );
      expect(
        table(MarkdownTables.moveColumn(text, at, 0, 1)),
        '| b | a |\r\n| --: | :-- |\r\n| d | c | e |',
      );
      expect(
        table(MarkdownTables.moveRow(text, at, 1, 0)),
        '| c | d | e |\r\n| :-- | --: |\r\n| a | b |',
      );
      expect(
        table(MarkdownTables.deleteRow(text, at, 0)),
        '| c | d | e |\r\n| :-- | --: |',
      );
      expect(
        table(MarkdownTables.deleteColumn(text, at, 0)),
        '| b |\r\n| --: |\r\n| d | e |',
      );
      final flagged = MarkdownTables.toggleHeadingColumn(text, at);
      expect(
        table(flagged),
        '${MarkdownTables.headingColumnLine}\r\n'
        '| a | b |\r\n| :-- | --: |\r\n| c | d | e |',
      );
      expect(MarkdownTables.all(flagged.text).single.headingColumn, isTrue);
      expect(
        MarkdownTables.toggleHeadingColumn(flagged.text, flagged.start).text,
        'x\r\n| a | b |\r\n| :-- | --: |\r\n| c | d | e |\r\n\r\ny',
      );
      // Everything outside the table stays as it was.
      for (final change in [
        MarkdownTables.insertRow(text, at, 1),
        MarkdownTables.moveColumn(text, at, 1, 0),
        flagged,
      ]) {
        expect(change.text.substring(0, change.start), 'x\r\n');
        expect(change.text.substring(change.end), '\r\n\r\ny');
      }
      // What cannot be done changes nothing.
      for (final change in [
        MarkdownTables.insertRow(text, at, 3),
        MarkdownTables.insertColumn(text, at, -1),
        MarkdownTables.moveRow(text, at, 0, 2),
        MarkdownTables.moveColumn(text, at, 1, 1),
        MarkdownTables.deleteRow(text, at, 2),
        MarkdownTables.deleteColumn(text, at, 2),
        MarkdownTables.insertRow(text, 0, 0),
      ]) {
        expect(change.text, text);
      }
    });

    test('a column lines up as it is set to', () {
      const text = 'x\n| a | b |\n|:-|-:|\n| c | d | e |\n\ny';
      final at = text.indexOf('|');
      String table(MarkdownChange change) =>
          change.text.substring(change.start, change.end);
      expect(
        table(MarkdownTables.setAlign(text, at, 0, MarkdownAlign.center)),
        '| a | b |\n| :-: | --: |\n| c | d | e |',
      );
      expect(
        table(MarkdownTables.setAlign(text, at, 1, MarkdownAlign.none)),
        '| a | b |\n| :-- | --- |\n| c | d | e |',
      );
      final right = MarkdownTables.setAlign(text, at, 0, MarkdownAlign.right);
      expect(MarkdownTables.all(right.text).single.aligns, [
        MarkdownAlign.right,
        MarkdownAlign.right,
      ]);
      expect(right.text.substring(0, right.start), 'x\n');
      expect(right.text.substring(right.end), '\n\ny');
      // What cannot be done, or is so already, changes nothing.
      for (final change in [
        MarkdownTables.setAlign(text, at, 0, MarkdownAlign.left),
        MarkdownTables.setAlign(text, at, 2, MarkdownAlign.left),
        MarkdownTables.setAlign(text, at, -1, MarkdownAlign.left),
        MarkdownTables.setAlign(text, 0, 0, MarkdownAlign.center),
      ]) {
        expect(change.text, text);
      }
    });

    test('the last row or column going takes the table with it', () {
      const text = 'x\n| a |\n|---|\n\ny';
      final at = text.indexOf('|');
      final once = MarkdownTables.deleteRow(text, at, 0);
      expect(once.text, 'x\n\ny');
      expect(MarkdownTables.all(once.text), isEmpty);
      final column = MarkdownTables.deleteColumn(text, at, 0);
      expect((column.text, column.start, column.end), ('x\n\ny', 2, 2));
      final last = MarkdownTables.deleteColumn('x\r\n| a |\r\n|-|', 4, 0);
      expect((last.text, last.start), ('x', 1));
      expect(
        MarkdownTables.deleteColumn('a|b\n-|-', 0, 1).text,
        '| a |\n| --- |',
      );
    });

    test('a new table stands on lines of its own', () {
      const table = '|  |  |\n| --- | --- |\n|  |  |';
      MarkdownChange insert(String text, int at) {
        final change = MarkdownTables.insert(text, at);
        final found = MarkdownTables.all(change.text);
        expect(found, hasLength(MarkdownTables.all(text).length + 1));
        expect(
          change.text.substring(change.start, change.end),
          contains('| --- | --- |'),
        );
        return change;
      }

      expect(insert('', 0).text, table);
      expect(insert('abc def', 5).text, 'abc def\n\n$table');
      expect(insert('abc\ndef', 1).text, 'abc\n\n$table\n\ndef');
      expect(insert('abc\ndef', 4).text, 'abc\n\n$table\n\ndef');
      expect(insert('abc\n\ndef', 4).text, 'abc\n\n$table\n\ndef');
      expect(insert('abc\n  \n\ndef', 5).text, 'abc\n\n$table\n\ndef');
      expect(insert('abc\n', 4).text, 'abc\n\n$table');
      final crlf = insert('a\r\nb', 0);
      expect(crlf.text, '${table.replaceAll('\n', '\r\n')}\r\n\r\na\r\nb');
      expect((crlf.start, crlf.end), (0, table.length + 2));
      // In a table, after it, so the two stay two.
      const two = 'a | b\n-|-\nc | d\n# next';
      expect(insert(two, 2).text, 'a | b\n-|-\nc | d\n\n$table\n\n# next');
    });

    test('a line format leaves a table\'s lines as they are', () {
      const text = 'x\na | b\n-|-';
      expect(
        Markdown.toggleLine(
          text,
          0,
          text.length,
          MarkdownBlockKind.heading1,
        ).text,
        '# x\na | b\n-|-',
      );
      expect(
        Markdown.toggleLine(text, 0, 0, MarkdownBlockKind.table).text,
        text,
      );
    });
  });

  group('Notes', () {
    late Store store;
    late Notes notes;

    setUp(() {
      store = Store.inMemory(clock: ticking());
      notes = Notes(store);
    });
    tearDown(() => store.close());

    test('capture and Amend write a formatted text', () {
      final note = notes.capture('# Shop', format: TextFormats.markdown);
      final section = notes.amend(
        note.id,
        '~~old~~ new',
        format: TextFormats.markdown,
      );
      expect(
        store.current(note.id, NoteKeys.text),
        '{"format":"markdown","text":"# Shop"}',
      );
      expect(notes.byId(note.id)!.visibleText, 'Shop');
      expect(section.textFormat, TextFormats.markdown);
      expect(section.visibleText, 'old new');
      expect(() => notes.capture('x', format: 'x-future'), throwsArgumentError);
    });

    test('a plain text becomes formatted at its first format and stays so', () {
      final note = notes.capture('Call mum');
      notes.edit(note.id, 'Call mum later');
      expect(notes.byId(note.id)!.textFormat, TextFormats.plain);
      notes.edit(note.id, 'Call **mum**', format: TextFormats.markdown);
      expect(notes.byId(note.id)!.textFormat, TextFormats.markdown);
      // An edit without a format, or asking for plain, keeps it formatted.
      notes.edit(note.id, 'Call **mum** now');
      notes.edit(note.id, 'Call mum', format: TextFormats.plain);
      expect(
        store.current(note.id, NoteKeys.text),
        '{"format":"markdown","text":"Call mum"}',
      );
      expect(
        () => notes.edit(note.id, 'x', format: 'x-future'),
        throwsArgumentError,
      );
    });

    test('setFormat makes a plain text formatted, never back', () {
      final note = notes.capture('- milk');
      notes.setFormat(note.id, TextFormats.markdown);
      expect(
        store.current(note.id, NoteKeys.text),
        '{"format":"markdown","text":"- milk"}',
      );
      final entries = store.history(note.id).length;
      notes.setFormat(note.id, TextFormats.plain);
      notes.setFormat(note.id, TextFormats.markdown);
      expect(store.history(note.id), hasLength(entries));
    });

    test('a Photo Text read out into a formatted text reads as itself', () {
      final note = notes.capture(
        '**Todo**',
        format: TextFormats.markdown,
        photos: [photo(1)],
      );
      notes.setPhotoText(
        note.id,
        note.photos.single,
        '2*3*4 and #tag_x\n- not a list ',
      );
      final got = notes.byId(note.id)!;
      expect(
        got.text,
        '**Todo**\n\n${extracted('2\\*3\\*4 and #tag_x\n\\- not a list')}',
      );
      expect(
        got.visibleText,
        endsWith('Extracted text\n2*3*4 and #tag_x\n- not a list'),
      );
      // Into a plain text it goes as it is.
      final plain = notes.capture('Plain', photos: [photo(2)]);
      notes.setPhotoText(plain.id, plain.photos.single, '*x*');
      expect(notes.byId(plain.id)!.text, 'Plain\n\n${extracted('*x*')}');
    });

    test('a Checklist or Shopping List keeps the text formatted', () {
      final note = notes.capture(
        '**Packing**\n- socks',
        format: TextFormats.markdown,
      );
      final checklists = Checklists(store);
      checklists.make(note.id);
      expect(
        store.current(note.id, NoteKeys.text),
        '{"format":"markdown","text":"**Packing**"}',
      );
      checklists.toPlain(note.id);
      expect(notes.byId(note.id)!.textFormat, TextFormats.markdown);
      final shopping = ShoppingLists(store);
      final list = notes.capture(
        '# Weekly\nmilk',
        format: TextFormats.markdown,
      );
      shopping.make(list.id);
      expect(notes.byId(list.id)!.textFormat, TextFormats.markdown);
      shopping.toPlain(list.id, (utc) => utc);
      expect(notes.byId(list.id)!.textFormat, TextFormats.markdown);
    });

    test('Search finds the words of a formatted text, never its marks', () {
      final bold = notes.capture(
        '**bold** `code`',
        format: TextFormats.markdown,
      );
      final plain = notes.capture('stars ** here');
      final host = notes.capture('Host');
      notes.amend(host.id, '~~struck~~', format: TextFormats.markdown);
      final merged = notes.capture(
        '[label](https://x.org)',
        format: 'markdown',
      );
      notes.merge(merged.id, host.id);
      final search = Search(store);
      expect(search.notes('bold').map((n) => n.id), [bold.id]);
      expect(search.notes('bold code').map((n) => n.id), [bold.id]);
      expect(search.notes('**').map((n) => n.id), [plain.id]);
      expect(search.notes('`'), isEmpty);
      expect(search.notes('struck').map((n) => n.id), [host.id]);
      expect(search.notes('~~'), isEmpty);
      expect(search.notes('label').map((n) => n.id), [host.id]);
      expect(search.notes('x.org'), isEmpty);
    });
  });

  test('a formatted text goes out in a Sent Item and arrives editable', () {
    final clock = ticking();
    final ann = sent.device(clock, 'Ann');
    final ben = sent.device(clock, 'Ben');
    final note = Notes(ann).capture('**Milk**', format: TextFormats.markdown);
    Notes(ann).amend(note.id, '- oat', format: TextFormats.markdown);
    final item = openSentItem(ben, sendNote(ann, note.id)).item;
    expect(item.encode(), contains('"note":{"format":"markdown","sections":['));
    expect(item.sections.single.format, TextFormats.markdown);
    final got = Notes(ben).byId(acceptSentItem(ben, item)!)!;
    expect(got.textFormat, TextFormats.markdown);
    expect(got.textEditable, isTrue);
    expect(got.text, '**Milk**');
    expect(Notes(ben).sections(got.id).single.textFormat, TextFormats.markdown);
  });

  test('a Conflict over a formatted text is resolved as over a plain one', () {
    final clock = conflicts.ticking();
    final phone = conflicts.device(clock);
    final desk = conflicts.device(clock);
    addTearDown(phone.close);
    addTearDown(desk.close);
    final note = Notes(phone).capture('Milk', format: TextFormats.markdown);
    conflicts.exchange(phone, desk);
    Notes(phone).edit(note.id, '**Milk**');
    Notes(desk).edit(note.id, '*Milk*');
    conflicts.exchange(phone, desk);
    final conflict = phone.conflicts().single;
    expect(conflict.resolvable, isTrue);
    phone.resolveConflict(conflict, conflict.versions.first);
    expect(phone.conflicts(), isEmpty);
    expect(Notes(phone).byId(note.id)!.textFormat, TextFormats.markdown);
  });

  group('html', () {
    test('lines in a row are one paragraph or quote, a blank line ends it', () {
      expect(
        Markdown.html('one\ntwo\n\n  \nthree\n> a\n> **b**\nfour'),
        '<p>one<br>two</p>\n<p>three</p>\n'
        '<blockquote>a<br><strong>b</strong></blockquote>\n<p>four</p>\n',
      );
      expect(Markdown.html(''), '');
      expect(
        Markdown.html('# A\n## B *c*'),
        '<h1>A</h1>\n<h2>B <em>c</em></h2>\n',
      );
    });

    test('items in a row are one list, one level in inside the item above', () {
      expect(
        Markdown.html('- a\n  - b\n  1. c\n- d\n1. e\n\n3. f\n  - g'),
        '<ul><li>a<ul><li>b</li></ul><ol><li>c</li></ol></li><li>d</li></ul>\n'
        '<ol><li>e</li></ol>\n'
        '<ol start="3"><li>f<ul><li>g</li></ul></li></ol>\n',
      );
    });

    test('a table is a table, headings and alignment kept', () {
      expect(
        Markdown.html(
          '<!-- first column headings -->\n| A | B |\n|:-:|--:|\n'
          '| x | **y** |\n| z |',
        ),
        '<table><thead><tr><th align="center">A</th><th align="right">B</th>'
        '</tr></thead><tbody><tr><th align="center">x</th>'
        '<td align="right"><strong>y</strong></td></tr>'
        '<tr><th align="center">z</th><td align="right"></td></tr>'
        '</tbody></table>\n',
      );
    });

    test('everything written is escaped, and only web and e-mail links are '
        'links', () {
      expect(
        Markdown.html(
          '<b>&</b> "q" \'s\' `<i>` ~~x~~ ☐ #tag '
          '[web](https://x.org/?a=1&b="2") [no](javascript:alert(1)) '
          '[mail](MAILTO:a@b.c)',
        ),
        '<p>&lt;b&gt;&amp;&lt;/b&gt; &quot;q&quot; &#39;s&#39; '
        '<code>&lt;i&gt;</code> <del>x</del> ☐ #tag '
        '<a href="https://x.org/?a=1&amp;b=&quot;2&quot;">web</a> no '
        '<a href="MAILTO:a@b.c">mail</a></p>\n',
      );
    });

    test('an escaped text reads as itself', () {
      const text = '# not a heading\n- *no* list | 1. x';
      expect(
        Markdown.html(Markdown.escape(text)),
        '<p># not a heading<br>- *no* list | 1. x</p>\n',
      );
    });
  });

  group('code blocks', () {
    /// The kinds of the lines of [text], `c` for a code block's.
    String kinds(String text) => [
      for (final b in Markdown.parse(text))
        b.kind == MarkdownBlockKind.code ? 'c' : b.kind.name[0],
    ].join();

    /// The content lines of the code block at the top of [text].
    List<String> content(String text) => [
      for (final b in Markdown.parse(text))
        if (b.code case final code? when !code.isFence(b.line))
          text.substring(b.start, b.end),
    ];

    test('a fence of backticks or tildes holds lines read as nothing', () {
      const text = '```\n# no *heading*\n- ☐ `x` [a](b)\n```\nafter';
      expect(kinds(text), 'ccccp');
      final blocks = Markdown.parse(text);
      final code = blocks.first.code!;
      expect((code.firstLine, code.lastLine, code.closed), (0, 3, true));
      expect((code.fence, code.info, code.language), ('```', '', ''));
      expect(
        text.substring(code.start, code.end),
        '```\n# no *heading*\n'
        '- ☐ `x` [a](b)\n```',
      );
      expect(_tree(blocks[1].spans), '"# no *heading*"');
      expect(_tree(blocks[2].spans), '"- ☐ `x` [a](b)"');
      expect(blocks.first.spans, isEmpty);
      expect(blocks[3].spans, isEmpty);
      expect(blocks.last.code, isNull);
      expect(kinds('~~~\n**x**\n~~~'), 'ccc');
      expect(Markdown.parse('~~~~ x').single.code?.fence, '~~~~');
      expect(kinds('``\nx\n``'), 'ppp');
      expect(kinds('``` a`b\nx'), 'pp');
    });

    test('the closing fence is of the same character and at least as long', () {
      // Opened with four backticks, three are content.
      const four = '````\n```\nx\n````\ny';
      expect(kinds(four), 'ccccp');
      expect(content(four), ['```', 'x']);
      // A longer one closes too.
      expect(kinds('```\nx\n`````\ny'), 'cccp');
      expect(Markdown.parse('```\nx\n`````\ny').first.code?.lastLine, 2);
      // Tildes do not close backticks, nor backticks tildes.
      expect(content('~~~\n```\n~~~'), ['```']);
      expect(content('```\n~~~\n```'), ['~~~']);
      expect(kinds('```\n~~~\n```\n~~~'), 'cccc');
      expect(Markdown.parse('```\n~~~\n```\n~~~')[3].code?.firstLine, 3);
      // Nested: the inner fences are lines of the outer block.
      const nested = '`````\n````\n```\nx\n```\n````\n`````\nz';
      expect(kinds(nested), 'cccccccp');
      expect(content(nested), ['````', '```', 'x', '```', '````']);
    });

    test('a closing fence is up to three spaces in with only blanks after', () {
      expect(kinds('```\nx\n   ```  \t\ny'), 'cccp');
      expect(kinds('```\nx\n    ```\ny'), 'cccc');
      expect(kinds('```\nx\n``` no\ny'), 'cccc');
      expect(kinds('   ```\nx\n```'), 'ccc');
      expect(kinds('    ```\nx\n```'), 'ppc');
      expect(kinds('\t```\nx'), 'pp');
    });

    test('an unclosed fence runs to the end of the text', () {
      const text = 'a\n```js\nb\n| c | d |\n|---|---|\n# e';
      expect(kinds(text), 'pccccc');
      final code = Markdown.parse(text)[1].code!;
      expect((code.firstLine, code.lastLine, code.closed), (1, 5, false));
      expect(code.isFence(5), isFalse);
      expect(MarkdownTables.all(text), isEmpty);
      expect(Markdown.plain(text), 'a\nb\n| c | d |\n|---|---|\n# e');
      expect(kinds('```'), 'c');
      expect(Markdown.plain('```'), '');
      expect(Markdown.plain('```\n```'), '');
    });

    test('the info string is kept, its first word the language', () {
      const text = '```bash  -e  \necho hi\n```';
      final code = Markdown.parse(text).first.code!;
      expect((code.info, code.language), ('bash  -e', 'bash'));
      expect(Markdown.plain(text), 'echo hi');
      expect(Markdown.parse('~~~ py `x`\n').first.code?.language, 'py');
    });

    test('a table, a #tag and a box in a block are text', () {
      const text = '#a\n```\n| x | y |\n|---|---|\n#b ☐ c\n```\n#c';
      expect(MarkdownTables.all(text), isEmpty);
      expect([for (final t in Markdown.tags(text)) t.tag], ['#a', '#c']);
      expect([for (final t in Markdown.tags('``` #x\ny')) t.tag], isEmpty);
      var n = 0;
      final saved = TextBoxes.convert(
        '☐ a\n```\n☐ b\n```',
        format: TextFormats.markdown,
        newId: () => '${n++}',
      );
      expect(TextBoxes.find(saved), hasLength(1));
      expect(saved.indexOf('☐ b'), greaterThan(0));
    });

    test('a fence ends a table and a table may follow a block', () {
      const text = 'a | b\n-|-\nc\n```\nx\n```\nd | e\n-|-';
      expect(kinds(text), 'tttccctt');
      expect(MarkdownTables.all(text), hasLength(2));
    });

    test('a new table goes after the block the cursor is in', () {
      final change = MarkdownTables.insert('```\nx\n```\ny', 5);
      expect(
        change.text,
        '```\nx\n```\n\n|  |  |\n| --- | --- |\n|  |  |\n\ny',
      );
    });

    test('lines of any line break are lines of the block', () {
      const text = '```\r\na\rb\r\n```\r\nc';
      expect(kinds(text), 'ccccp');
      expect(Markdown.plain(text), 'a\rb\r\nc');
    });

    test('html is a pre with the language as a class', () {
      expect(
        Markdown.html('a\n```bash x\n<b> & "q"\n\n```\nb'),
        '<p>a</p>\n<pre><code class="language-bash">&lt;b&gt; &amp; '
        '&quot;q&quot;\n\n</code></pre>\n<p>b</p>\n',
      );
      expect(Markdown.html('~~~\n'), '<pre><code>\n</code></pre>\n');
      expect(Markdown.html('```\nx'), '<pre><code>x\n</code></pre>\n');
    });

    test('a text with a block uses a format; an escaped one has no block', () {
      expect(Markdown.uses('```\nx\n```'), isTrue);
      expect(Markdown.uses('~~~'), isTrue);
      for (final text in ['```\nx\n```', '~~~ sh\n# y\n~~~', '````']) {
        final escaped = Markdown.escape(text);
        expect(Markdown.uses(escaped), isFalse, reason: escaped);
        expect(Markdown.plain(escaped), text);
      }
    });

    test('formats and line formats leave a block as it is', () {
      const text = 'a\n```\nb c\n```';
      expect(Markdown.toggle(text, 7, 7, MarkdownSpanKind.bold), (
        text: text,
        start: 7,
        end: 7,
      ));
      expect(
        Markdown.toggle(text, 0, text.length, MarkdownSpanKind.italic).text,
        '*a*\n```\nb c\n```',
      );
      expect(Markdown.link(text, 6, 9, 'https://x.org').text, text);
      expect(
        Markdown.toggleLine(text, 0, text.length, MarkdownBlockKind.quote).text,
        '> a\n```\nb c\n```',
      );
      expect(Markdown.toggleLine(text, 0, 0, MarkdownBlockKind.code), (
        text: text,
        start: 0,
        end: 0,
      ));
    });

    test('a closing fence typed is a shortcut, an opening one is not', () {
      const text = 'x\n```\na\n````';
      final at = [
        for (var i = 0; i <= text.length; i++)
          if (Markdown.shortcutAt(text, i)) i,
      ];
      expect(at, [text.length]);
      expect(Markdown.shortcutAt('```\na\n```', 3), isFalse);
    });

    test('Code block puts the lines touched into a fence', () {
      expect(Markdown.codeBlock('a\nb c\nd', 3, 4), (
        text: 'a\n```\nb c\n```\nd',
        start: 7,
        end: 8,
      ));
      expect(Markdown.codeBlock('a\nb\nc', 0, 3), (
        text: '```\na\nb\n```\nc',
        start: 4,
        end: 7,
      ));
      // At an empty line, a cursor goes into an empty block.
      expect(Markdown.codeBlock('a\n\nb', 2, 2), (
        text: 'a\n```\n\n```\nb',
        start: 6,
        end: 6,
      ));
      expect(Markdown.codeBlock('', 0, 0), (
        text: '```\n\n```',
        start: 4,
        end: 4,
      ));
      // Longer than any run of backticks inside, the text's line breaks.
      expect(
        Markdown.codeBlock('x ```` y\r\nz', 0, 0).text,
        '`````\r\nx ```` y\r\n`````\r\nz',
      );
      // A block or a table touched is taken whole.
      expect(
        Markdown.codeBlock('a\n```\nb\n```', 0, 3).text,
        '````\na\n```\nb\n```\n````',
      );
      expect(
        Markdown.codeBlock('x | y\n-|-\nz', 0, 0).text,
        '```\nx | y\n-|-\nz\n```',
      );
    });

    test('Code block in a block takes its fences off', () {
      expect(Markdown.codeBlock('a\n```sh\nb\nc\n```\nd', 9, 9), (
        text: 'a\nb\nc\nd',
        start: 3,
        end: 3,
      ));
      expect(Markdown.codeBlock('```\nb', 5, 5), (text: 'b', start: 1, end: 1));
      expect(Markdown.codeBlock('```\n```', 0, 0), (
        text: '',
        start: 0,
        end: 0,
      ));
      expect(Markdown.codeBlock('x\n```', 3, 3), (
        text: 'x\n',
        start: 2,
        end: 2,
      ));
      expect(
        Markdown.codeBlock('```\na\n```\nb', 4, 11).text,
        '````\n```\na\n```\nb\n````',
      );
    });
  });

  group('task lists (#263)', () {
    test('a task list item becomes an item with a box', () {
      String boxes(String text) =>
          Markdown.taskBoxes(text, 0, text.length).text;
      expect(
        boxes('- [ ] milk\n* [x] bread\n+ [X] eggs\n1. [ ] call\n  - [x] in'),
        '- ☐ milk\n* ✅ bread\n+ ✅ eggs\n1. ☐ call\n  - ✅ in',
      );
      for (final text in [
        '- [ ]',
        '- [ ]milk',
        '- [y] milk',
        '- [  ] milk',
        '[ ] milk',
        '> - [ ] milk',
        r'- \[ ] milk',
        '- `[ ] milk`',
        '- [ ](https://x.org) milk',
        '```\n- [ ] milk\n```',
        '| a |\n|---|\n| - [ ] b |',
        '- ☐ milk',
      ]) {
        expect(boxes(text), text, reason: text);
      }
    });

    test('only the lines the selection touches, the cursor after the box', () {
      const text = '- [ ] a\n- [x] b\n- [ ] c';
      expect(Markdown.taskBoxes(text, 6, 6), (
        text: '- ☐ a\n- [x] b\n- [ ] c',
        start: 4,
        end: 4,
      ));
      // A selection ending at a line's start leaves that line out.
      expect(Markdown.taskBoxes(text, 8, 16), (
        text: '- [ ] a\n- ✅ b\n- [ ] c',
        start: 8,
        end: 14,
      ));
      // A mark typed: the cursor right after its space stays after it.
      expect(Markdown.taskBoxes('x\n- [ ] ', 8, 8), (
        text: 'x\n- ☐ ',
        start: 6,
        end: 6,
      ));
      expect(Markdown.taskBoxes('- [ ]', 5, 5).text, '- [ ]');
    });

    test('a box at an item\'s start is written back as a task list item', () {
      expect(
        Markdown.taskLists('- ☐ milk\n2. ✅ bread\n  * ❌ call Ann  \n- ❌ '),
        '- [ ] milk\n2. [x] bread\n  * [x] ~~call Ann~~  \n- [x] ',
      );
      expect(Markdown.taskLists('- ❌ ~~gone~~'), '- [x] ~~gone~~');
      expect(Markdown.taskLists('- ❌ **a** b'), '- [x] ~~**a** b~~');
      for (final text in [
        '☐ milk',
        'buy ☐ milk',
        '- ☐',
        '- ☐milk',
        '- x ☐ milk',
        '> ☐ milk',
        '```\n- ☐ milk\n```',
        '| a |\n|---|\n| ☐ b |',
      ]) {
        expect(Markdown.taskLists(text), text, reason: text);
      }
    });

    test('written back and taken in again gives the same boxes', () {
      const shown = '# Shop\n- ☐ milk\n- ✅ bread';
      final back = Markdown.taskLists(shown);
      expect(Markdown.taskBoxes(back, 0, back.length).text, shown);
    });

    test('saving a formatted text gives its task list items boxes', () {
      var n = 0;
      String newId() => 'id:${n++}';
      const text = '- [ ] milk\n- [x] bread\n```\n- [ ] code\n```';
      final saved = TextBoxes.convert(
        text,
        format: TextFormats.markdown,
        newId: newId,
      );
      expect(
        TextBoxes.strip(saved),
        '- ☐ milk\n- ✅ bread\n```\n- [ ] code\n```',
      );
      expect(TextBoxes.find(saved).map((b) => b.state), [
        BoxState.open,
        BoxState.done,
      ]);
      // Neither a plain text nor a Code text (#213).
      for (final format in [TextFormats.plain, TextFormats.code]) {
        expect(
          TextBoxes.convert(text, format: format, newId: newId),
          text,
          reason: format,
        );
      }
    });

    test(
      'a task list item captured into a formatted Note is a box to tick',
      () {
        final store = Store.inMemory(clock: ticking());
        addTearDown(store.close);
        final notes = Notes(store);
        final note = notes.capture(
          '- [ ] milk\n- [x] bread',
          format: TextFormats.markdown,
        );
        final got = notes.byId(note.id)!;
        expect(got.shownText, '- ☐ milk\n- ✅ bread');
        Boxes(store).tick(note.id, got.boxes.first.id, BoxState.failed);
        expect(notes.byId(note.id)!.shownText, '- ❌ milk\n- ✅ bread');
      },
    );
  });
}
