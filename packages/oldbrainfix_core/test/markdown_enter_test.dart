import 'dart:convert';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

/// Enter in a list item (obf-1186), the same cases as
/// `markdown/enter_tests.rs`: `‸` is the cursor, `«` and `»` the ends of
/// a selection, `{id}` a box's id; null where Enter puts in a line break
/// alone.
const _cases = <(String, String?)>[
  // The next item, as the item is written.
  ('- milk‸', '- milk\n- ‸'),
  ('* milk‸', '* milk\n* ‸'),
  ('  + milk‸', '  + milk\n  + ‸'),
  ('\t- milk‸', '\t- milk\n\t- ‸'),
  ('-\tmilk‸', '-\tmilk\n-\t‸'),
  ('- a‸\n- b', '- a\n- ‸\n- b'),
  // The number after the one shown.
  ('1. milk‸', '1. milk\n2. ‸'),
  ('1. a\n1. b‸', '1. a\n1. b\n3. ‸'),
  ('  1. a\n  1. b‸', '  1. a\n  1. b\n  3. ‸'),
  ('3.\tmilk‸', '3.\tmilk\n4.\t‸'),
  ('007. x‸', '007. x\n8. ‸'),
  ('- a\n\n1. b‸', '- a\n\n1. b\n2. ‸'),
  ('999999999. x‸', null),
  ('1) a‸', null),
  // The words after the cursor go into the next item.
  ('- milk and‸ eggs', '- milk and\n- ‸eggs'),
  ('- ‸milk', '- \n- ‸milk'),
  ('- milk« old»', '- milk\n- ‸'),
  ('-‸ milk', null),
  ('‸- milk', null),
  ('- «a\n- »b', null),
  // An empty item ends the list.
  ('- ‸', '‸'),
  ('-‸', '‸'),
  ('1. ‸', '‸'),
  ('a\n  - ‸', 'a\n‸'),
  ('a\n- ‸\nb', 'a\n‸\nb'),
  // A box gives the next item a ☐.
  ('- ☐ milk‸', '- ☐ milk\n- ☐ ‸'),
  ('- ☐{id} milk‸', '- ☐{id} milk\n- ☐ ‸'),
  ('1. ✅ milk‸', '1. ✅ milk\n2. ☐ ‸'),
  ('* ❌️ x‸', '* ❌️ x\n* ☐ ‸'),
  ('- ☐‸ milk', '- ☐\n- ☐ ‸milk'),
  ('- ‸☐ milk', '- \n- ‸☐ milk'),
  ('- ☐‸️ milk', null),
  ('- ☐‍🔥 x‸', '- ☐‍🔥 x\n- ‸'),
  ('- ☐{id} ‸', '‸'),
  ('- ☐‸', '‸'),
  // In a quote, its marks stay.
  ('> - milk‸', '> - milk\n> - ‸'),
  ('> 1. milk‸', '> 1. milk\n> 2. ‸'),
  ('> > * a‸', '> > * a\n> > * ‸'),
  ('> - ‸', '> ‸'),
  ('> milk‸', null),
  // Not in a code block, and no other line.
  ('```\n- milk‸\n```', null),
  ('| a |\n|---|\n- x‸', '| a |\n|---|\n- x\n- ‸'),
  ('🧠 x\n- ü‸', '🧠 x\n- ü\n- ‸'),
  ('- a\r\n- b‸', '- a\r\n- b\r\n- ‸'),
  ('# a‸', null),
  ('a‸', null),
  ('‸', null),
];

String _spelt(String s) => s.replaceAll('{id}', TextBoxes.encodeId('a7k2'));

/// [marked] without its marks, and the selection they give.
(String, int, int) _unmarked(String marked) {
  final at = marked.indexOf('‸');
  if (at >= 0) return (marked.replaceFirst('‸', ''), at, at);
  final start = marked.indexOf('«');
  final text = marked.replaceFirst('«', '');
  final end = text.indexOf('»');
  return (text.replaceFirst('»', ''), start, end);
}

void main() {
  group('Enter in a list item (obf-1186)', () {
    for (final (typed, expected) in _cases) {
      test(jsonEncode(typed), () {
        final (text, start, end) = _unmarked(_spelt(typed));
        final got = switch (Markdown.enter(text, start, end)) {
          final c? when c.start == c.end => c.text.replaceRange(
            c.start,
            c.start,
            '‸',
          ),
          final c? => 'a selection ${c.start}-${c.end}',
          null => null,
        };
        expect(got, expected == null ? null : _spelt(expected));
      });
    }

    test('a selection backwards is the same', () {
      const text = '- milk old';
      expect(Markdown.enter(text, 10, 6), Markdown.enter(text, 6, 10));
      expect(Markdown.enter(text, 10, 6), isNotNull);
    });
  });
}
