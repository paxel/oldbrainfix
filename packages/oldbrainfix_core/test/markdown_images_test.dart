import 'dart:typed_data';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

/// A photo's hash, 64 times [c].
String _hash(String c) => c * 64;

/// The image of the photo `_hash(c)` with the alt text [alt].
String _image(String alt, String c) => '![$alt](photo:${_hash(c)})';

List<String> _kinds(String text) => [
  for (final b in Markdown.parse(text)) b.kind.name,
];

MarkdownChange _at(String text, int cursor) =>
    (text: text, start: cursor, end: cursor);

void main() {
  group('reading (obf-1183)', () {
    test('an image is a line of its own naming a photo by its hash', () {
      final text = 'a\n  ${_image(r'A \] b 🧠', 'a')}\t\nc';
      expect(_kinds(text), ['paragraph', 'image', 'paragraph']);
      final block = Markdown.parse(text)[1];
      final image = MarkdownImages.all(text).single;
      expect(block.image?.altEnd, image.altEnd);
      expect(image.photo, _hash('a'));
      expect(image.alt, 'A ] b 🧠');
      expect((image.start, image.line, image.altStart), (2, 1, 6));
      expect(text.substring(image.altStart, image.altEnd), r'A \] b 🧠');
      expect(block.contentStart, block.start);
      expect(block.visible, 'A ] b 🧠');
      expect(Markdown.plain(text), 'a\nA ] b 🧠\nc');
      expect(Markdown.uses(_image('', 'a')), isTrue);
    });

    test('what is no image shows as written', () {
      for (final text in [
        '${_image('x', 'a')} more',
        'x ${_image('x', 'a')}',
        '![x](https://x.org/a.png)',
        '![x](photo:${'a' * 63})',
        '![x](photo:${'A' * 64})',
        '![x](Photo:${_hash('a')})',
        '\\${_image('x', 'a')}',
        '- ${_image('x', 'a')}',
        '> ${_image('x', 'a')}',
        '![x\\](photo:${_hash('a')})',
      ]) {
        expect(
          Markdown.parse(text).every((b) => b.image == null),
          isTrue,
          reason: text,
        );
      }
      expect(_kinds('```\n${_image('x', 'a')}\n```'), ['code', 'code', 'code']);
    });

    test('an image ends a table and is no header row', () {
      expect(_kinds('| a |\n|---|\n${_image('x | y', 'a')}\nb'), [
        'table',
        'table',
        'image',
        'paragraph',
      ]);
      expect(_kinds('${_image('x | y', 'a')}\n-|-'), ['image', 'paragraph']);
    });

    test('an image shows only a photo of its own Note', () {
      final image = MarkdownImages.all(_image('', 'a')).single;
      expect(image.shows([_hash('b'), _hash('a')]), isTrue);
      // A hash the Note does not have, another person's blob or one not
      // synced yet, shows as a placeholder.
      expect(image.shows([_hash('b')]), isFalse);
      expect(image.shows([]), isFalse);
    });

    test('the photos beside a text are those it does not place', () {
      final text =
          '${_image('', 'b')}\nx\n${_image('again', 'b')}\n${_image('', 'd')}';
      expect(MarkdownImages.photos(text), [_hash('b'), _hash('d')]);
      final note = [_hash('a'), _hash('b'), _hash('c')];
      expect(MarkdownImages.beside(TextFormats.markdown, text, note), [
        _hash('a'),
        _hash('c'),
      ]);
      // A plain text places none.
      expect(MarkdownImages.beside(TextFormats.plain, text, note), note);
      expect(MarkdownImages.beside(TextFormats.markdown, '', note), note);
    });

    test('the alt text holds no tag and no box', () {
      final text = '#a\n${_image('#tag ☐', 'a')}';
      expect([for (final t in Markdown.tags(text)) t.tag], ['#a']);
      expect(Markdown.literalRanges(text), contains((3, text.length)));
      expect(Markdown.autolinks(_image('https://x.org', 'a')), isEmpty);
    });

    test('formats and line formats leave an image as it is', () {
      final text = _image('milk', 'a');
      final unchanged = _at(text, 4);
      expect(Markdown.toggle(text, 4, 4, MarkdownSpanKind.bold), unchanged);
      expect(Markdown.link(text, 4, 4, 'https://x.org'), unchanged);
      expect(Markdown.colour(text, 4, 4, MarkdownColour.red), unchanged);
      expect(
        Markdown.highlight(text, 4, 4, MarkdownHighlight.green),
        unchanged,
      );
      expect(
        Markdown.toggleLine(text, 4, 4, MarkdownBlockKind.quote),
        unchanged,
      );
      expect(
        Markdown.toggleLine(text, 4, 4, MarkdownBlockKind.image),
        unchanged,
      );
      final two = 'a\n$text';
      expect(
        Markdown.toggle(two, 0, two.length, MarkdownSpanKind.bold).text,
        '**a**\n$text',
      );
    });

    test('an image is its alt text in HTML', () {
      final text = 'a\nb\n${_image('x < y', 'a')}\n${_image('', 'b')}\n- c';
      expect(
        Markdown.html(text),
        '<p>a<br>b</p>\n<p>x &lt; y</p>\n<ul><li>c</li></ul>\n',
      );
    });

    test('an escaped image reads as itself', () {
      final text = _image('x', 'a');
      final escaped = Markdown.escape(text);
      expect(Markdown.parse(escaped).every((b) => b.image == null), isTrue);
      expect(Markdown.plain(escaped), text);
    });

    test('tables and images are the embedded blocks', () {
      final text = '| a |\n|---|\n${_image('', 'a')}\nx';
      expect(
        [
          for (final e in Markdown.embeds(text))
            (
              switch (e) {
                MarkdownTable() => 'table',
                MarkdownImage() => 'image',
              },
              e.firstLine,
              e.lastLine,
            ),
        ],
        [('table', 0, 1), ('image', 2, 2)],
      );
    });
  });

  group('editing (obf-1183)', () {
    final a = _hash('a');
    final mark = _image('', 'a');
    final n = mark.length;

    test('an image goes in on a line of its own', () {
      // A blank line becomes it.
      expect(
        MarkdownImages.insert('a\n\nb', 2, a),
        _at('a\n$mark\nb', 2 + n + 1),
      );
      expect(MarkdownImages.insert('a\n', 2, a), _at('a\n$mark\n', 2 + n + 1));
      // Before a line's words, after them, and between them.
      expect(
        MarkdownImages.insert('abc def', 0, a),
        _at('$mark\nabc def', n + 1),
      );
      expect(
        MarkdownImages.insert('abc def', 4, a),
        _at('abc \n$mark\ndef', 4 + 1 + n + 1),
      );
      expect(
        MarkdownImages.insert('abc\ndef', 3, a),
        _at('abc\n$mark\ndef', 4 + n + 1),
      );
      expect(
        MarkdownImages.insert('abc', 3, a),
        _at('abc\n$mark\n', 4 + n + 1),
      );
      expect(
        MarkdownImages.insert('a\r\nb', 1, a),
        _at('a\r\n$mark\r\nb', 3 + n + 2),
      );
      // After a table, a closed code block or an image; before a code
      // block that runs to the end.
      expect(
        MarkdownImages.insert('| a |\n|---|\n\nb', 2, a),
        _at('| a |\n|---|\n$mark\n\nb', 12 + n + 1),
      );
      // The line under a table is a row of it.
      expect(
        MarkdownImages.insert('| a |\n|---|\nb', 2, a),
        _at('| a |\n|---|\nb\n$mark\n', 14 + n + 1),
      );
      expect(
        MarkdownImages.insert('```\nx\n```', 4, a),
        _at('```\nx\n```\n$mark\n', 10 + n + 1),
      );
      expect(
        MarkdownImages.insert('x\n```\ny', 6, a),
        _at('x\n$mark\n```\ny', 2 + n + 1),
      );
      final b = _image('', 'b');
      expect(
        MarkdownImages.insert(b, 3, a),
        _at('$b\n$mark\n', b.length + 1 + n + 1),
      );
      // No hash, no image.
      expect(MarkdownImages.insert('abc', 1, '../x'), _at('abc', 1));
      expect(MarkdownImages.insert('abc', 1, 'A' * 64), _at('abc', 1));
    });

    test('removing an image takes its line away', () {
      final x = _image('x', 'a');
      expect(MarkdownImages.remove('a\n$x\nb', 3), _at('a\nb', 2));
      expect(MarkdownImages.remove('a\n$x', 3), _at('a', 1));
      expect(MarkdownImages.remove('a\r\n$x', 4), _at('a', 1));
      expect(MarkdownImages.remove(x, 0), _at('', 0));
      expect(MarkdownImages.remove('abc', 1), _at('abc', 1));
    });

    test('an image moves past a line or a whole block', () {
      final x = _image('x', 'a');
      expect(MarkdownImages.moveUp('a\n$x\nb', 2), _at('$x\na\nb', 0));
      expect(MarkdownImages.moveDown('a\n$x\nb', 2), _at('a\nb\n$x', 4));
      // A table is passed whole, the line under it one of its rows.
      expect(
        MarkdownImages.moveDown('$x\n| a |\n|---|\nb', 0),
        _at('| a |\n|---|\nb\n$x', 14),
      );
      expect(
        MarkdownImages.moveUp('| a |\n|---|\n$x', 12),
        _at('$x\n| a |\n|---|', 0),
      );
      // Not past the top or the end, and not into a code block that runs
      // to the end of the text.
      expect(MarkdownImages.moveUp('$x\na', 0), _at('$x\na', 0));
      expect(MarkdownImages.moveDown('a\n$x', 2), _at('a\n$x', 2));
      expect(MarkdownImages.moveDown('$x\n```\nx', 0), _at('$x\n```\nx', 0));
      expect(MarkdownImages.moveUp('a\nb', 2), _at('a\nb', 2));
    });
  });

  group('photos beside the text (obf-1183)', () {
    test('a formatted Note shows beside its text only the photos it does '
        'not place', () {
      final store = Store.inMemory();
      addTearDown(store.close);
      final notes = Notes(store);
      final note = notes.capture(
        'x',
        photos: [
          Uint8List.fromList([1, 2, 3]),
          Uint8List.fromList([4, 5, 6]),
        ],
      );
      final photos = note.photos;
      expect(photos, hasLength(2));
      final placed = 'a\n![](photo:${photos[1]})\nb';
      notes.edit(note.id, placed, format: TextFormats.markdown);
      expect(notes.byId(note.id)?.photosBeside, [photos[0]]);
      // A plain text places none.
      final plain = notes.capture(
        placed,
        photos: [
          Uint8List.fromList([7]),
        ],
      );
      expect(plain.photosBeside, plain.photos);
    });
  });
}
