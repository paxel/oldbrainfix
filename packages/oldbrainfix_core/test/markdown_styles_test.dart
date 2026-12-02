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
  group('reading (obf-1181)', () {
    test('underline is two pluses, a colour and a size a bracketed span', () {
      expect(
        _line('++under++ [red]{.red} [big]{.x-large} [both]{.green .small}'),
        'underline("under") " " styled("red") " " styled("big") " " '
        'styled("both")',
      );
      final spans = Markdown.parse('[a]{.green .small} [b]{ .blue\t.x-large }')
          .single
          .spans;
      expect(
        [for (final s in spans) (s.colour, s.size)],
        [
          (MarkdownColour.green, MarkdownSize.small),
          (null, null),
          (MarkdownColour.blue, MarkdownSize.veryLarge),
        ],
      );
      final first = spans.first;
      expect(
        (first.start, first.contentStart, first.contentEnd, first.end),
        (0, 1, 2, 18),
      );
    });

    test('what names no colour or size shows as it is written', () {
      for (final text in [
        '[x]{.Red}',
        '[x]{.red .blue}',
        '[x]{.small .large}',
        '[x]{.pink}',
        '[x]{}',
        '[x]{red}',
        '[x] {.red}',
        '[x]{.red.large}',
        '[x]{.red',
        '![x]{.red}',
        '[x]{.red;color:x}',
        '[x]{style="color:red"}',
        'C++ and C++',
        '+++x+++',
        'a ++ b ++ c',
      ]) {
        expect(_line(text), '"$text"', reason: text);
      }
    });

    test('spans hold formats and links, and a link label holds spans', () {
      expect(
        _line('[**a** [b]{.large} ++c++]{.red}'),
        'styled(bold("a") " " styled("b") " " underline("c"))',
      );
      expect(
        _line('[[l](https://x.org)]{.blue}'),
        'styled(link<https://x.org>("l"))',
      );
      expect(
        _line('[[m]{.purple}](https://x.org)'),
        'link<https://x.org>(styled("m"))',
      );
      expect(_line('[x](u){.red}'), 'link<u>("x") "{.red}"');
      expect(_line('[]{.red}'), 'styled()');
    });

    test('the visible text has no marks, and escaping keeps them text', () {
      expect(Markdown.plain('++a++ [b **c**]{.red}'), 'a b c');
      expect(Markdown.uses('[b]{.red}'), isTrue);
      expect(Markdown.uses('[b]{.pink}'), isFalse);
      const text = 'a ++b++ [c]{.red}';
      final escaped = Markdown.escape(text);
      expect(escaped, r'a \+\+b\+\+ \[c]{.red}');
      expect(Markdown.plain(escaped), text);
      expect(Markdown.uses(escaped), isFalse);
    });

    test('a closing mark typed is a shortcut', () {
      expect(Markdown.shortcutAt('a ++b++', 7), isTrue);
      expect(Markdown.shortcutAt('[b]{.red}', 9), isTrue);
      expect(Markdown.shortcutAt('[b]{.red}', 8), isFalse);
    });

    test('a selection shows the innermost colour and size around it', () {
      const text = '[a [b]{.large}]{.red}';
      expect(Markdown.styleAt(text, 4, 4), (
        colour: MarkdownColour.red,
        size: MarkdownSize.large,
      ));
      expect(Markdown.styleAt(text, 1, 1), (
        colour: MarkdownColour.red,
        size: null,
      ));
      expect(Markdown.styleAt('x', 0, 0), (colour: null, size: null));
    });
  });

  group('html (obf-1181)', () {
    test('underline is u, a span styled from the fixed tables', () {
      expect(
        Markdown.html('++u++ [r]{.red} [s]{.small} [b]{.blue .x-large}'),
        '<p><u>u</u> <span style="color:#a31515">r</span> '
        '<span style="font-size:0.85em">s</span> '
        '<span style="color:#0d47a1;font-size:1.5em">b</span></p>\n',
      );
    });

    test('no style written in the text comes through', () {
      expect(
        Markdown.html('[x]{.red;color:x} [y]{style="color:red"}'),
        '<p>[x]{.red;color:x} [y]{style=&quot;color:red&quot;}</p>\n',
      );
    });
  });

  group('editing (obf-1181)', () {
    test('underline goes on the word at the cursor and comes off again', () {
      final on = Markdown.toggle(
        'buy milk now',
        5,
        5,
        MarkdownSpanKind.underline,
      );
      expect(on, (text: 'buy ++milk++ now', start: 7, end: 7));
      expect(Markdown.toggle(on.text, 7, 7, MarkdownSpanKind.underline), (
        text: 'buy milk now',
        start: 5,
        end: 5,
      ));
    });

    test('a colour and a size go on, change and come off at a cursor', () {
      final red = Markdown.colour('buy milk now', 5, 5, MarkdownColour.red);
      expect(red, (text: 'buy [milk]{.red} now', start: 6, end: 6));
      final large = Markdown.size(red.text, 6, 6, MarkdownSize.large);
      expect(large, (text: 'buy [milk]{.red .large} now', start: 6, end: 6));
      final plain = Markdown.colour(large.text, 6, 6, null);
      expect(plain, (text: 'buy [milk]{.large} now', start: 6, end: 6));
      expect(Markdown.size(plain.text, 6, 6, null), (
        text: 'buy milk now',
        start: 5,
        end: 5,
      ));
      // Without a word an empty span goes in, the cursor in it.
      expect(Markdown.colour('a  b', 2, 2, MarkdownColour.green), (
        text: 'a []{.green} b',
        start: 3,
        end: 3,
      ));
      // In the span's marks it is the span's.
      expect(Markdown.size('[x]{.red}', 6, 6, MarkdownSize.veryLarge), (
        text: '[x]{.red .x-large}',
        start: 18,
        end: 18,
      ));
      expect(Markdown.colour('[x]{.large}', 2, 2, MarkdownColour.red), (
        text: '[x]{.red .large}',
        start: 2,
        end: 2,
      ));
      // A code block's lines stay as they are.
      expect(Markdown.colour('```\nx\n```', 4, 4, MarkdownColour.red), (
        text: '```\nx\n```',
        start: 4,
        end: 4,
      ));
    });

    test('a selection is coloured line by line, inner colours going', () {
      expect(
        Markdown.colour('one\ntwo [x]{.red}', 0, 17, MarkdownColour.blue),
        (text: '[one]{.blue}\n[two x]{.blue}', start: 1, end: 19),
      );
      expect(Markdown.colour('a [b]{.red} c', 0, 13, MarkdownColour.blue), (
        text: '[a b c]{.blue}',
        start: 1,
        end: 6,
      ));
      // A span at the selection's start loses its marks where the new
      // one's go.
      expect(Markdown.colour('[b]{.red} c', 0, 11, MarkdownColour.blue), (
        text: '[b c]{.blue}',
        start: 1,
        end: 4,
      ));
    });

    test('a selection that is a span changes that span', () {
      expect(
        Markdown.colour('[x]{.red .small}', 0, 16, MarkdownColour.purple),
        (text: '[x]{.purple .small}', start: 0, end: 19),
      );
      expect(
        Markdown.colour('[a [b]{.blue} c]{.red}', 0, 22, MarkdownColour.green),
        (text: '[a b c]{.green}', start: 0, end: 15),
      );
      // Taken off a part of a span, it comes off the span.
      expect(Markdown.colour('[ab cd]{.red}', 4, 6, null), (
        text: 'ab cd',
        start: 3,
        end: 5,
      ));
    });
  });

  test('every colour reads on the cards of both themes', () {
    // The ground, the question marks and the cards of each theme
    // (`look.dart`, `theme.rs`).
    const light = [0xCDE8E4, 0xBCDDD8, 0xF8FCFB];
    const dark = [0x26292C, 0x31363A, 0x3E454A];
    for (final colour in MarkdownColour.values) {
      for (final surface in light) {
        expect(
          _contrast(colour.light, surface),
          greaterThanOrEqualTo(4.5),
          reason: '${colour.name} on ${surface.toRadixString(16)}',
        );
      }
      for (final surface in dark) {
        expect(
          _contrast(colour.dark, surface),
          greaterThanOrEqualTo(4.5),
          reason: '${colour.name} on ${surface.toRadixString(16)}',
        );
      }
    }
  });
}
