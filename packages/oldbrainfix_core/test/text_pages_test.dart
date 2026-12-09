import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

/// Long Notes read in pages (obf-1240, ADR 0074).
void main() {
  String lines(int count, [String word = 'line']) =>
      [for (var i = 1; i <= count; i++) '$word $i'].join('\n');

  List<String> texts(String text, {bool formatted = false}) => [
    for (final page in TextPages.of(text, formatted: formatted))
      () {
        final (start, end) = TextPages.span(text, page);
        return text.substring(start, end);
      }(),
  ];

  test('a text that fits is one page, an empty one too', () {
    expect(TextPages.of('', formatted: false), [(first: 0, last: 0)]);
    expect(TextPages.of(lines(30), formatted: false), [(first: 0, last: 29)]);
  });

  test('a long text ends its pages after the last line that fits', () {
    final pages = TextPages.of(lines(60), formatted: false);
    expect(pages, [
      (first: 0, last: 24),
      (first: 25, last: 49),
      (first: 50, last: 59),
    ]);
  });

  test('a page ends after a blank line that leaves half of it', () {
    final text = '${lines(20)}\n\n${lines(20, 'more')}\n\n${lines(20, 'end')}';
    final pages = texts(text);
    expect(pages.first, '${lines(20)}\n');
    expect(pages[1], startsWith('more 1'));
  });

  test('a blank line too early is no page end', () {
    final text = '${lines(3)}\n\n${lines(40, 'more')}';
    expect(TextPages.of(text, formatted: false).first, (first: 0, last: 24));
  });

  test('a long line counts as the lines it wraps to', () {
    final long = 'x' * (TextPages.width * 10);
    final text = [for (var i = 0; i < 4; i++) long].join('\n');
    expect(TextPages.of(text, formatted: false), [
      (first: 0, last: 1),
      (first: 2, last: 3),
    ]);
  });

  test('a code block and a table stay on one page', () {
    final code = '```\n${lines(10, 'code')}\n```';
    final text = '${lines(20)}\n$code\n${lines(20, 'after')}';
    final pages = TextPages.of(text, formatted: true);
    expect(pages.first, (first: 0, last: 19));
    final table = [
      '| a | b |',
      '| --- | --- |',
      for (var i = 0; i < 10; i++) '| $i | $i |',
    ].join('\n');
    final tabled = '${lines(20)}\n$table\n${lines(20, 'after')}';
    expect(TextPages.of(tabled, formatted: true).first, (first: 0, last: 19));
    // Read as plain text, they are lines as any.
    expect(TextPages.of(tabled, formatted: false).first, (first: 0, last: 24));
  });

  test('a formatted text starts a page at a heading', () {
    final text = '${lines(18)}\n# Part\n${lines(30, 'more')}';
    expect(TextPages.of(text, formatted: true).first, (first: 0, last: 17));
  });

  test('the line breaks of every kind count', () {
    final text = [for (var i = 0; i < 40; i++) 'a $i'].join('\r\n');
    final pages = texts(text);
    expect(pages.first, endsWith('a 24'));
    expect(pages[1], startsWith('a 25'));
    expect(TextPages.at(TextPages.of(text, formatted: false), 30), 1);
  });
}
