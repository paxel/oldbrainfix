import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/text_diff.dart';

/// A text's change line by line (obf-1418), as the desktop's `text_diff`.
void main() {
  List<String> rows(String before, String after, {int context = 1}) => [
    for (final line in unifiedDiff(before, after, context: context))
      switch (line) {
        DiffSame(:final text) => ' $text',
        DiffRemoved(:final words) => '-${words.map((w) => w.$1).join()}',
        DiffAdded(:final words) => '+${words.map((w) => w.$1).join()}',
        DiffFold(:final lines) => '~$lines',
      },
  ];

  test('shows what changed, a line around it, and folds the rest', () {
    expect(rows('a\nb\nc\nd\ne\nf', 'a\nb\nc\nD\ne\nf'), [
      '~2',
      ' c',
      '-d',
      '+D',
      ' e',
      '~1',
    ]);
    expect(rows('a', 'a\nb'), [' a', '+b']);
    expect(rows('a\nb', 'b'), ['-a', ' b']);
    expect(rows('same', 'same'), ['~1']);
  });

  test('marks the words that changed in a line', () {
    final [removed, added] = unifiedDiff('buy oat milk', 'buy soy milk');
    expect((removed as DiffRemoved).words, [
      ('buy ', false),
      ('oat', true),
      (' milk', false),
    ]);
    expect((added as DiffAdded).words, [
      ('buy ', false),
      ('soy', true),
      (' milk', false),
    ]);
  });

  test('a huge text is not compared line by line', () {
    final before = [for (var i = 0; i < 2000; i++) 'a$i'].join('\n');
    final lines = unifiedDiff(before, before.replaceAll('a', 'b'));
    expect(lines.whereType<DiffRemoved>(), hasLength(2000));
    expect(lines.whereType<DiffAdded>(), hasLength(2000));
  });

  test('side by side the same line stands on one height, whole', () {
    List<(String?, String?, bool)> rows(String? before, String? after) => [
      for (final pair in pairedDiff(before, after))
        (
          pair.left?.map((w) => w.$1).join(),
          pair.right?.map((w) => w.$1).join(),
          pair.same,
        ),
    ];
    expect(rows('a\nb\nc\nd', 'a\nB\nx\nc\nd'), [
      ('a', 'a', true),
      ('b', 'B', false),
      (null, 'x', false),
      ('c', 'c', true),
      ('d', 'd', true),
    ]);
    expect(rows('a\nb', 'b'), [('a', null, false), ('b', 'b', true)]);
    expect(rows(null, 'a'), [(null, 'a', false)]);
    expect(pairedDiff('buy oat', 'buy soy').single.left, [
      ('buy ', false),
      ('oat', true),
    ]);
  });
}
