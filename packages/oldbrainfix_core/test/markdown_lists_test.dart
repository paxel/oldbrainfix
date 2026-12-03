import 'dart:convert';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

// Lists nested three levels, items moved in and out, Enter in an item
// further in and Backspace at an item's words (obf-1187), the same cases
// as `markdown/lists_tests.rs`: `‸` is the cursor, `«` and `»` the ends
// of a selection.

/// Texts and the level of each line, `L` for a bullet, `L:N` for a
/// numbered item showing N, `.` for a line that is no item.
const _levels = <(String, String)>[
  ('- a\n  - b\n    - c\n      - d\n- e', '0 1 2 2 0'),
  ('- a\n    - b\n        - c', '0 1 2'),
  ('- a\n\t- b\n\t\t- c', '0 1 2'),
  ('1. a\n   - b\n      1. c', '0:1 1 2:1'),
  (' - a\n  - b', '0 0'),
  ('- a\n - b', '0 0'),
  ('x\n  - a\n    - b', '. 0 1'),
  ('- a\n\n  - b', '0 . 0'),
  ('- a\n    - b\n  - c', '0 1 1'),
  ('- a\n  - b\n- c\n  - d', '0 1 0 1'),
  (
    '1. a\n   1. b\n      1. c\n      1. d\n   1. e\n1. f',
    '0:1 1:1 2:1 2:2 1:2 0:2',
  ),
  (
    '1. a\n   1. b\n      1. c\n         1. d\n         1. e',
    '0:1 1:1 2:1 2:2 2:3',
  ),
  ('> - a\n>   - b', '. .'),
  ('```\n- a\n  - b\n```\n  - c', '. . . . 0'),
];

/// One level in, or out: the text and the selection, and what it gives.
const _ins = <(String, String)>[
  ('- a\n- b‸', '- a\n  - b‸'),
  ('- a‸', '- a‸'),
  ('a\n- b‸', 'a\n- b‸'),
  ('x‸', 'x‸'),
  ('1. a\n2. b‸', '1. a\n   1. b‸'),
  ('10. a\n11. b‸', '10. a\n    1. b‸'),
  ('1. a\n   1. b\n2. c‸', '1. a\n   1. b\n   2. c‸'),
  ('- a\n  - b\n  - c‸', '- a\n  - b\n    - c‸'),
  ('- a\n  - b\n    - c‸', '- a\n  - b\n    - c‸'),
  ('- a\n«- b\n  - c»', '- a\n  «- b\n    - c»'),
  ('- a\n- b‸\n  - c', '- a\n  - b‸\n    - c'),
  ('- a\n«- b\n- c»', '- a\n  «- b\n  - c»'),
  ('\t- a\n\t- b‸', '\t- a\n\t  - b‸'),
  ('-\n- b‸', '-\n  - b‸'),
  ('-\tx\n- b‸', '-\tx\n \t- b‸'),
  ('- a\r\n- b‸', '- a\r\n  - b‸'),
];

const _outs = <(String, String)>[
  ('- a\n  - b‸', '- a\n- b‸'),
  ('- a‸', '- a‸'),
  ('- a\n  - b\n    - c‸', '- a\n  - b\n  - c‸'),
  ('- a\n  - b‸\n    - c', '- a\n- b‸\n  - c'),
  ('- a\n  «- b\n    - c»', '- a\n«- b\n  - c»'),
  ('- a\n  1. x\n  2. b‸', '- a\n  1. x\n1. b‸'),
  ('1. a\n   1. b\n   2. c‸', '1. a\n   1. b\n2. c‸'),
  ('  - a\n\t- b‸', '  - a\n  - b‸'),
  ('\t- a\n\t\t- b‸', '\t- a\n\t- b‸'),
];

/// Enter in an item further in.
const _enters = <(String, String?)>[
  ('- a\n  - b‸', '- a\n  - b\n  - ‸'),
  ('- a\n  - b\n    - c‸', '- a\n  - b\n    - c\n    - ‸'),
  ('1. a\n   1. b‸', '1. a\n   1. b\n   2. ‸'),
  ('- a\n  - ‸', '- a\n- ‸'),
  ('- a\n  - b\n    - ‸', '- a\n  - b\n  - ‸'),
  ('1. a\n   1. b\n   2. ‸', '1. a\n   1. b\n2. ‸'),
  ('- a\n  - ☐ ‸', '- a\n- ☐ ‸'),
  ('a\n  - ‸', 'a\n‸'),
  ('> - a\n>   - ‸', '> - a\n> ‸'),
];

/// Backspace where an item's words start; null where it deletes as it
/// does.
const _unlists = <(String, String?)>[
  ('- ‸milk', '‸milk'),
  ('* ‸milk', '‸milk'),
  ('1. ‸milk', '‸milk'),
  ('  - ‸milk', '‸milk'),
  ('- a\n  - ‸b', '- a\n‸b'),
  ('\t-\t‸a', '‸a'),
  ('- ‸', '‸'),
  ('- ‸☐ milk', '‸☐ milk'),
  ('> - ‸a', '> ‸a'),
  ('- a\r\n- ‸b', '- a\r\n‸b'),
  ('🧠\n- ‸ü', '🧠\n‸ü'),
  ('- ☐ ‸milk', null),
  ('- m‸ilk', null),
  ('-‸ milk', null),
  ('‸- milk', null),
  ('1) ‸a', null),
  ('```\n- ‸a\n```', null),
  ('a ‸b', null),
  ('> ‸a', null),
  ('‸', null),
];

/// [marked] without its marks, and the selection they give.
(String, int, int) _unmarked(String marked) {
  final at = marked.indexOf('‸');
  if (at >= 0) return (marked.replaceFirst('‸', ''), at, at);
  final start = marked.indexOf('«');
  final text = marked.replaceFirst('«', '');
  final end = text.indexOf('»');
  return (text.replaceFirst('»', ''), start, end);
}

/// [change] with its selection marked.
String _marked(MarkdownChange change) => change.start == change.end
    ? change.text.replaceRange(change.start, change.start, '‸')
    : change.text
          .replaceRange(change.end, change.end, '»')
          .replaceRange(change.start, change.start, '«');

void main() {
  group('Lists nest three levels (obf-1187)', () {
    for (final (text, expected) in _levels) {
      test('levels of ${jsonEncode(text)}', () {
        final got = [
          for (final b in Markdown.parse(text))
            switch (b.kind) {
              MarkdownBlockKind.bullet => '${b.level}',
              MarkdownBlockKind.numbered => '${b.level}:${b.number}',
              _ => '.',
            },
        ].join(' ');
        expect(got, expected);
      });
    }

    test('the HTML nests them as lists inside the items', () {
      expect(
        Markdown.html('- a\n  - b\n    - c\n      - d\n- e'),
        '<ul><li>a<ul><li>b<ul><li>c</li><li>d</li></ul></li></ul></li>'
        '<li>e</li></ul>\n',
      );
      expect(
        Markdown.html('1. a\n   1. b\n      1. c\n2. d'),
        '<ol><li>a<ol><li>b<ol><li>c</li></ol></li></ol></li>'
        '<li>d</li></ol>\n',
      );
    });

    test('a line format keeps each item where it is and counts per level', () {
      expect(
        Markdown.toggleLine(
          '- a\n  - b\n    - c\n    - d\n- e',
          0,
          29,
          MarkdownBlockKind.numbered,
        ).text,
        '1. a\n  1. b\n    1. c\n    2. d\n2. e',
      );
    });
  });

  group('An item goes one level in and out (obf-1187)', () {
    for (final (marked, expected) in _ins) {
      test('in: ${jsonEncode(marked)}', () {
        final (text, start, end) = _unmarked(marked);
        expect(_marked(Markdown.indent(text, start, end)), expected);
      });
    }
    for (final (marked, expected) in _outs) {
      test('out: ${jsonEncode(marked)}', () {
        final (text, start, end) = _unmarked(marked);
        expect(_marked(Markdown.indent(text, start, end, out: true)), expected);
      });
    }

    test('an item moved in reads one level further in', () {
      for (final mark in ['- ', '1. ', '10. ', '-\t']) {
        final text = '${mark}a\n${mark}b';
        final moved = Markdown.indent(text, text.length, text.length).text;
        expect(Markdown.parse(moved).map((b) => b.level), [0, 1], reason: mark);
      }
    });
  });

  group('Enter in an item further in (obf-1187)', () {
    for (final (marked, expected) in _enters) {
      test(jsonEncode(marked), () {
        final (text, start, end) = _unmarked(marked);
        final got = switch (Markdown.enter(text, start, end)) {
          final c? => _marked(c),
          null => null,
        };
        expect(got, expected);
      });
    }
  });

  group('Backspace takes an item\'s mark off (obf-1187)', () {
    for (final (marked, expected) in _unlists) {
      test(jsonEncode(marked), () {
        final (text, at, _) = _unmarked(marked);
        final got = switch (Markdown.unlist(text, at)) {
          final c? => _marked(c),
          null => null,
        };
        expect(got, expected);
      });
    }

    test('"- " and "1. " typed at a line\'s start make it an item', () {
      for (final typed in ['- ', '1. ']) {
        final text = 'Shop\n$typed';
        expect(Markdown.shortcutAt(text, text.length), isTrue, reason: typed);
        expect(
          Markdown.parse(text).last.kind,
          isNot(MarkdownBlockKind.paragraph),
        );
      }
    });
  });
}
