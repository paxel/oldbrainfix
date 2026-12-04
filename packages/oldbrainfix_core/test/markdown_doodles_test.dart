import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

/// The words [anchor] hangs on in [text].
String _words(String text, MarkdownAnchor anchor) =>
    text.substring(anchor.contentStart, anchor.contentEnd);

/// The doodles of [text], each as its kind and the words it hangs on.
List<String> _drawn(String text) => [
  for (final d in MarkdownDoodles.all(text))
    switch (d) {
      MarkdownArrow(:final number, :final from, :final to) =>
        '$number: ${_words(text, from)} -> ${_words(text, to)}',
      MarkdownRing(:final at) => 'ring ${_words(text, at)}',
    },
];

void main() {
  group('reading (obf-1184)', () {
    test('a doodle hangs on the words of its span', () {
      const text = '[Mama]{.from-1} calls\n[🧠 ü]{.ring} and [Papa]{.to-1}';
      expect(_drawn(text), ['ring 🧠 ü', '1: Mama -> Papa']);
      final arrow = MarkdownDoodles.all(text)[1] as MarkdownArrow;
      final from = arrow.from;
      expect((from.start, from.contentStart, from.line), (0, 1, 0));
      expect(from.end, text.indexOf(' calls'));
      expect(arrow.to.line, 1);
      expect(arrow.anchors, [arrow.from, arrow.to]);
      expect(Markdown.parse(text)[0].spans[0].kind, MarkdownSpanKind.doodle);
      // Drawing only: the words alone everywhere else.
      expect(Markdown.plain(text), 'Mama calls\n🧠 ü and Papa');
      expect(Markdown.html(text), '<p>Mama calls<br>🧠 ü and Papa</p>\n');
      expect(Markdown.uses('[a]{.ring}'), isTrue);
    });

    test('a span holds several and stands in any format', () {
      const text =
          '[**a** [b]{.red}]{.ring .from-2} ==[c]{.to-2}== '
          '[[d](https://x.org)]{.ring} [[e]{.ring}](https://x.org)\n'
          '| [f]{.from-3} | g |\n|---|---|\n| [h]{.to-3} | i |';
      expect(_drawn(text), [
        'ring **a** [b]{.red}',
        '2: **a** [b]{.red} -> c',
        'ring [d](https://x.org)',
        'ring e',
        '3: f -> h',
      ]);
      // A web address in one.
      expect(Markdown.autolinks('[https://x.org]{.ring}.'), [(1, 14)]);
    });

    test('what hangs nothing shows as written', () {
      // Names it does not know, mixed with a colour, twice, or misspelt.
      for (final text in [
        '[x]{.Ring}',
        '[x]{.ring .ring}',
        '[x]{.red .ring}',
        '[x]{.ring.from-1}',
        '[x]{.from-0}',
        '[x]{.from-01}',
        '[x]{.to-10000}',
        '[x]{.from-}',
        '[x]{#a1}',
        '![x]{.ring}',
        r'\[x]{.ring}',
        '`[x]{.ring}`',
        '```\n[x]{.ring}\n```',
      ]) {
        expect(_drawn(text), isEmpty, reason: text);
      }
      // Read as spans, but hanging nothing.
      for (final text in [
        '[ ]{.ring}',
        '[]{.from-1} [b]{.to-1}',
        '[a]{.from-4}',
        '[a]{.from-5 .to-5}',
      ]) {
        expect(_drawn(text), isEmpty, reason: text);
      }
      expect(
        Markdown.parse('[ ]{.ring}')[0].spans[0].kind,
        MarkdownSpanKind.doodle,
      );
    });

    test('the first of each end counts', () {
      // A copy pasted brings the same number again.
      const text =
          '[a]{.from-1} [b]{.to-1} [a]{.from-1} [c]{.to-1} [d]{.to-2} '
          '[e]{.from-2}';
      expect(_drawn(text), ['1: a -> b', '2: e -> d']);
    });
  });

  group('editing (obf-1184)', () {
    test('a ring goes around the word at the cursor or the selection', () {
      String ringed(String text, int s, int e) =>
          MarkdownDoodles.ring(text, s, e).text;
      expect(ringed('call mum now', 6, 6), 'call [mum]{.ring} now');
      expect(ringed('call mum now', 4, 9), 'call [mum]{.ring} now');
      expect(ringed('- milk', 0, 6), '- [milk]{.ring}');
      expect(ringed('**mum**', 3, 3), '**[mum]{.ring}**');
      expect(ringed('**mum**', 0, 7), '[**mum**]{.ring}');
      expect(ringed('see #garten', 6, 6), 'see [#garten]{.ring}');
      expect(ringed('[mum]{.from-1}', 2, 2), '[mum]{.from-1 .ring}');
      expect(ringed('[mum]{ .red }', 2, 2), '[[mum]{.ring}]{ .red }');
      expect(
        ringed('| a | b |\n|---|---|', 2, 2),
        '| [a]{.ring} | b |\n|---|---|',
      );
      final change = MarkdownDoodles.ring('call mum now', 6, 6);
      expect((change.start, change.end), (7, 7));
      // Nothing to hang on, or a ring there already.
      for (final (text, s, e) in [
        ('a  b', 2, 2),
        ('[mum]{.ring}', 2, 2),
        ('one\ntwo', 0, 7),
        ('a **b c** d', 0, 5),
        ('`code` x', 2, 2),
        ('```\nx\n```', 4, 4),
        ('see https://x.org/a now', 6, 6),
        ('#garten', 2, 4),
        (r'\*y', 1, 3),
        ('12. x', 1, 1),
        ('| a | b |\n|---|---|', 2, 6),
        ('| a | b |\n|---|---|', 12, 12),
      ]) {
        expect(ringed(text, s, e), text, reason: '$text $s..$e');
      }
    });

    test('an arrow takes the lowest free number', () {
      const text = 'Mama calls Papa';
      final change = MarkdownDoodles.arrow(text, 1, 1, 12, 12);
      expect(change.text, '[Mama]{.from-1} calls [Papa]{.to-1}');
      expect(_drawn(change.text), ['1: Mama -> Papa']);
      expect(
        MarkdownDoodles.arrow(text, 12, 12, 1, 1).text,
        '[Mama]{.to-1} calls [Papa]{.from-1}',
      );
      expect(
        MarkdownDoodles.arrow(
          '[a]{.from-1} [b]{.to-1} c d',
          24,
          24,
          26,
          26,
        ).text,
        '[a]{.from-1} [b]{.to-1} [c]{.from-2} [d]{.to-2}',
      );
      expect(
        MarkdownDoodles.arrow('[a]{.from-2} b c', 13, 13, 15, 15).text,
        '[a]{.from-2} [b]{.from-1} [c]{.to-1}',
      );
      expect(
        MarkdownDoodles.arrow('[a]{.ring} b', 1, 1, 11, 11).text,
        '[a]{.ring .from-1} [b]{.to-1}',
      );
      expect(
        MarkdownDoodles.arrow('ab', 0, 1, 1, 2).text,
        '[a]{.from-1}[b]{.to-1}',
      );
      expect(
        MarkdownDoodles.arrow('a\n| b |\n|---|', 0, 0, 4, 4).text,
        '[a]{.from-1}\n| [b]{.to-1} |\n|---|',
      );
      for (final (text, fs, fe, ts, te) in [
        ('a b', 0, 0, 1, 1),
        ('a b', 0, 3, 2, 2),
        ('a `b`', 0, 0, 3, 3),
        ('a\nb', 0, 3, 2, 2),
        ('a  b', 2, 2, 3, 3),
      ]) {
        expect(
          MarkdownDoodles.arrow(text, fs, fe, ts, te).text,
          text,
          reason: text,
        );
      }
    });

    test('removing one leaves the words and the others', () {
      const text = '[a]{.ring .from-1} [b]{.to-1}';
      final doodles = MarkdownDoodles.all(text);
      expect(_drawn(text), ['ring a', '1: a -> b']);
      expect(
        MarkdownDoodles.remove(text, doodles[0]).text,
        '[a]{.from-1} [b]{.to-1}',
      );
      final change = MarkdownDoodles.remove(text, doodles[1]);
      expect(change.text, '[a]{.ring} b');
      expect((change.start, change.end), (1, 1));
      expect(
        MarkdownDoodles.remove(
          '[a]{ .ring }',
          MarkdownDoodles.all('[a]{ .ring }')[0],
        ).text,
        'a',
      );
      // Nested: the inner one goes, the outer stays.
      const nested = '[[c]{.ring}]{.from-1} [d]{.to-1}';
      final inner = MarkdownDoodles.all(nested);
      expect(_drawn(nested), ['ring c', '1: [c]{.ring} -> d']);
      expect(
        MarkdownDoodles.remove(nested, inner[0]).text,
        '[c]{.from-1} [d]{.to-1}',
      );
      expect(MarkdownDoodles.remove(nested, inner[1]).text, '[c]{.ring} d');
      // One the text no longer has changes nothing.
      expect(MarkdownDoodles.remove('x', doodles[1]).text, 'x');
    });

    test('the format bar keeps the doodles', () {
      const text = '[Mama]{.ring} calls [Papa]{.to-1} [x]{.from-1}';
      void kept(String changed) =>
          expect(_drawn(changed), hasLength(2), reason: changed);
      final bold = Markdown.toggle(text, 2, 2, MarkdownSpanKind.bold).text;
      expect(bold, '[**Mama**]{.ring} calls [Papa]{.to-1} [x]{.from-1}');
      kept(bold);
      final whole = Markdown.toggle(text, 0, 13, MarkdownSpanKind.bold).text;
      expect(whole, '**[Mama]{.ring}** calls [Papa]{.to-1} [x]{.from-1}');
      kept(whole);
      kept(Markdown.toggle(text, 2, 2, MarkdownSpanKind.code).text);
      final under = Markdown.toggle(
        text,
        2,
        2,
        MarkdownSpanKind.underline,
      ).text;
      expect(under, '[++Mama++]{.ring} calls [Papa]{.to-1} [x]{.from-1}');
      kept(under);
      expect(
        _drawn('++[a]{.ring}++ [++b++]{.ring} **[c]{.from-1}** [~~d~~]{.to-1}'),
        ['ring a', 'ring ++b++', '1: c -> ~~d~~'],
      );
      final red = Markdown.colour(text, 2, 2, MarkdownColour.red).text;
      expect(red, '[[Mama]{.red}]{.ring} calls [Papa]{.to-1} [x]{.from-1}');
      kept(red);
      kept(Markdown.highlight(text, 23, 23, MarkdownHighlight.green).text);
      kept(Markdown.link(text, 23, 23, 'https://x.org').text);
      expect(
        () => Markdown.toggle(text, 2, 2, MarkdownSpanKind.doodle),
        throwsArgumentError,
      );
    });
  });
}
