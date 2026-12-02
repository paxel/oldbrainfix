import 'dart:math';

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

/// The WCAG contrast of two colours `0xRRGGBB`.
double _contrast(int a, int b) {
  double luminance(int rgb) {
    double linear(int c) {
      final v = c / 255;
      return v <= 0.04045
          ? v / 12.92
          : pow((v + 0.055) / 1.055, 2.4).toDouble();
    }

    return 0.2126 * linear((rgb >> 16) & 0xFF) +
        0.7152 * linear((rgb >> 8) & 0xFF) +
        0.0722 * linear(rgb & 0xFF);
  }

  final (x, y) = (luminance(a), luminance(b));
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

void main() {
  group('reading (obf-1182)', () {
    test('a highlight is two equals signs, its colour after them', () {
      const text = '==mark== ==m=={.green} ==p=={ .pink\t} ==y=={.yellow}';
      expect(
        _line(text),
        'highlight("mark") " " highlight("m") " " highlight("p") " " '
        'highlight("y")',
      );
      final spans = Markdown.parse(text).single.spans;
      expect(
        [for (final s in spans) s.highlight],
        [
          MarkdownHighlight.yellow,
          null,
          MarkdownHighlight.green,
          null,
          MarkdownHighlight.pink,
          null,
          MarkdownHighlight.yellow,
        ],
      );
      final green = spans[2];
      expect(
        (green.start, green.contentStart, green.contentEnd, green.end),
        (9, 11, 12, 22),
      );
    });

    test('what names no colour of a highlight shows as it is written', () {
      for (final text in [
        'a == b == c',
        '===x===',
        '=x=',
        'x==y',
        '==a=={.Green}',
        '==a=={.red}',
        '==a=={.green .large}',
        '==a=={.green.blue}',
        '==a=={green}',
        '==a=={}',
        '==a=={.green;background:red}',
        '[x]{.yellow}',
      ]) {
        expect(_line(text), '"$text"', reason: text);
      }
      // A `{` without its `}`, or apart from the `==`, is no colour.
      expect(_line('==a=={.green'), 'highlight("a") "{.green"');
      expect(_line('==a== {.green}'), 'highlight("a") " {.green}"');
    });

    test('a highlight holds formats, and spans and links hold it', () {
      expect(
        _line('==**b** [c]{.red} ++d++=='),
        'highlight(bold("b") " " styled("c") " " underline("d"))',
      );
      expect(_line('[==a==]{.red}'), 'styled(highlight("a"))');
      expect(_line('[==a==](u)'), 'link<u>(highlight("a"))');
      expect(_line('==[a](u)=='), 'highlight(link<u>("a"))');
      expect(
        _line('==a ==b=={.green} c=='),
        'highlight("a " highlight("b") " c")',
      );
    });

    test('the visible text has no marks, and escaping keeps them text', () {
      expect(Markdown.plain('==a=={.green} b ==c=='), 'a b c');
      expect(Markdown.uses('==a=='), isTrue);
      expect(Markdown.uses('==a=={.Green}'), isFalse);
      const text = 'a ==b== c=={.pink}';
      final escaped = Markdown.escape(text);
      expect(escaped, r'a \=\=b\=\= c\=\={.pink}');
      expect(Markdown.plain(escaped), text);
      expect(Markdown.uses(escaped), isFalse);
    });

    test('a closing mark typed is a shortcut, its colour too', () {
      expect(Markdown.shortcutAt('a ==b==', 7), isTrue);
      expect(Markdown.shortcutAt('==b=={.pink}', 12), isTrue);
      expect(Markdown.shortcutAt('==b=={.pink}', 5), isFalse);
    });

    test('a selection shows the innermost highlight around it', () {
      const text = '==a ==b=={.green} c==';
      expect(Markdown.highlightAt(text, 6, 6), MarkdownHighlight.green);
      expect(Markdown.highlightAt(text, 2, 2), MarkdownHighlight.yellow);
      expect(Markdown.highlightAt('x', 0, 0), isNull);
      expect(Markdown.highlightAt('[a]{.red}', 1, 1), isNull);
    });
  });

  group('html (obf-1182)', () {
    test('a highlight is a mark with its light shade behind it', () {
      expect(
        Markdown.html('==y== ==g=={.green}'),
        '<p><mark style="background:#fff176">y</mark> '
        '<mark style="background:#c5e1a5">g</mark></p>\n',
      );
    });

    test('no style written in the text comes through', () {
      expect(
        Markdown.html('==x=={.green;background:red}'),
        '<p>==x=={.green;background:red}</p>\n',
      );
    });
  });

  group('editing (obf-1182)', () {
    test('a highlight goes on, changes and comes off at a cursor', () {
      final on = Markdown.highlight(
        'buy milk now',
        5,
        5,
        MarkdownHighlight.yellow,
      );
      expect(on, (text: 'buy ==milk== now', start: 7, end: 7));
      final green = Markdown.highlight(on.text, 7, 7, MarkdownHighlight.green);
      expect(green, (text: 'buy ==milk=={.green} now', start: 7, end: 7));
      expect(Markdown.highlight(green.text, 7, 7, MarkdownHighlight.yellow), (
        text: 'buy ==milk== now',
        start: 7,
        end: 7,
      ));
      expect(Markdown.highlight(green.text, 7, 7, null), (
        text: 'buy milk now',
        start: 5,
        end: 5,
      ));
      // Without a word an empty highlight goes in, the cursor in it.
      expect(Markdown.highlight('a  b', 2, 2, MarkdownHighlight.pink), (
        text: 'a ===={.pink} b',
        start: 4,
        end: 4,
      ));
      expect(Markdown.highlight('x y', 1, 1, null), (
        text: 'x y',
        start: 1,
        end: 1,
      ));
      // A code block's lines stay as they are.
      expect(Markdown.highlight('```\nx\n```', 4, 4, MarkdownHighlight.green), (
        text: '```\nx\n```',
        start: 4,
        end: 4,
      ));
    });

    test('a selection is highlighted line by line, inner ones going', () {
      expect(
        Markdown.highlight('one\ntwo ==x==', 0, 13, MarkdownHighlight.blue),
        (text: '==one=={.blue}\n==two x=={.blue}', start: 2, end: 22),
      );
    });

    test('a selection in a highlight changes that highlight', () {
      expect(Markdown.highlight('==ab cd==', 2, 7, MarkdownHighlight.green), (
        text: '==ab cd=={.green}',
        start: 2,
        end: 7,
      ));
      // A part of one changes it whole: no highlight is split, nor put
      // into another where `====` would read as text.
      expect(Markdown.highlight('==ab cd==', 2, 4, MarkdownHighlight.pink), (
        text: '==ab cd=={.pink}',
        start: 2,
        end: 4,
      ));
      expect(Markdown.highlight('==ab cd==', 5, 7, null), (
        text: 'ab cd',
        start: 3,
        end: 5,
      ));
    });
  });

  test('the text reads on every highlight in both themes', () {
    // The text's own colour on the light and on the dark theme
    // (`theme.rs`).
    const light = 0x3C3C3C;
    const dark = 0xDCDCDC;
    for (final highlight in MarkdownHighlight.values) {
      expect(
        _contrast(light, highlight.light),
        greaterThanOrEqualTo(4.5),
        reason: '${highlight.name} light',
      );
      expect(
        _contrast(dark, highlight.dark),
        greaterThanOrEqualTo(4.5),
        reason: '${highlight.name} dark',
      );
    }
  });
}
