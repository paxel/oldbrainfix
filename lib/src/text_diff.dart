/// A text's change as `git diff` shows it (obf-1418): the lines removed
/// and added, a few unchanged ones around each change and the rest
/// folded, and in a changed line the words that changed. The twin of the
/// desktop's `text_diff.rs`.
library;

/// A word of a changed line, and whether it is what changed in it.
typedef DiffWord = (String text, bool changed);

/// One line of a unified diff.
sealed class DiffLine {
  const DiffLine();
}

/// Unchanged, shown around a change.
class DiffSame extends DiffLine {
  final String text;
  const DiffSame(this.text);
}

/// In the text before, not after, by its words.
class DiffRemoved extends DiffLine {
  final List<DiffWord> words;
  const DiffRemoved(this.words);
}

/// In the text after, not before, by its words.
class DiffAdded extends DiffLine {
  final List<DiffWord> words;
  const DiffAdded(this.words);
}

/// So many unchanged lines folded away.
class DiffFold extends DiffLine {
  final int lines;
  const DiffFold(this.lines);
}

/// One line of two texts side by side: what stands left and right of it,
/// by its words; null where that side has no such line.
class DiffPair {
  final List<DiffWord>? left;
  final List<DiffWord>? right;

  /// Whether both sides say the same.
  final bool same;
  const DiffPair(this.left, this.right, {this.same = false});
}

/// [before] and [after] line by line beside each other (obf-1421), whole:
/// an unchanged line on both sides, a run of removed and added lines
/// paired in order by their words. Null is a side with nothing at all.
List<DiffPair> pairedDiff(String? before, String? after) {
  final old = before?.split('\n') ?? const [];
  final now = after?.split('\n') ?? const [];
  final out = <DiffPair>[];
  final removed = <String>[];
  final added = <String>[];
  void flush() {
    for (var i = 0; i < removed.length || i < added.length; i++) {
      if (i < removed.length && i < added.length) {
        final (a, b) = _words(removed[i], added[i]);
        out.add(DiffPair(a, b));
      } else if (i < removed.length) {
        out.add(DiffPair([(removed[i], false)], null));
      } else {
        out.add(DiffPair(null, [(added[i], false)]));
      }
    }
    removed.clear();
    added.clear();
  }

  var i = 0;
  var j = 0;
  for (final step in _walk(old, now)) {
    switch (step) {
      case _Step.left:
        removed.add(old[i++]);
      case _Step.right:
        added.add(now[j++]);
      case _Step.both:
        flush();
        out.add(DiffPair([(old[i++], false)], [(now[j++], false)], same: true));
    }
  }
  flush();
  return out;
}

/// How many unchanged lines stand around each change.
const diffContext = 3;

/// Above this many pairs two texts are not compared: all of the one is
/// removed and all of the other added, so that a huge text never stalls a
/// frame.
const _maxCells = 1000000;

/// The unified diff of [before] and [after], [context] unchanged lines
/// around each change, the others folded.
List<DiffLine> unifiedDiff(
  String before,
  String after, {
  int context = diffContext,
}) {
  final old = before.split('\n');
  final now = after.split('\n');
  final steps = _walk(old, now);
  bool near(int at) {
    for (var i = at - context; i <= at + context; i++) {
      if (i >= 0 && i < steps.length && steps[i] != _Step.both) return true;
    }
    return false;
  }

  final out = <DiffLine>[];
  final removed = <String>[];
  final added = <String>[];
  var folded = 0;
  void fold() {
    if (folded > 0) out.add(DiffFold(folded));
    folded = 0;
  }

  // The removed first, as git shows them, each paired in order with an
  // added one by its words.
  void flush() {
    final olds = <DiffLine>[];
    final news = <DiffLine>[];
    for (var i = 0; i < removed.length || i < added.length; i++) {
      if (i < removed.length && i < added.length) {
        final (a, b) = _words(removed[i], added[i]);
        olds.add(DiffRemoved(a));
        news.add(DiffAdded(b));
      } else if (i < removed.length) {
        olds.add(DiffRemoved([(removed[i], false)]));
      } else {
        news.add(DiffAdded([(added[i], false)]));
      }
    }
    out
      ..addAll(olds)
      ..addAll(news);
    removed.clear();
    added.clear();
  }

  var i = 0;
  var j = 0;
  for (final (at, step) in steps.indexed) {
    switch (step) {
      case _Step.left:
        fold();
        removed.add(old[i++]);
      case _Step.right:
        fold();
        added.add(now[j++]);
      case _Step.both:
        flush();
        if (near(at)) {
          fold();
          out.add(DiffSame(old[i]));
        } else {
          folded++;
        }
        i++;
        j++;
    }
  }
  flush();
  fold();
  return out;
}

enum _Step { both, left, right }

/// The steps that walk [a] and [b] by their longest common subsequence,
/// the left one first where both would do.
List<_Step> _walk(List<String> a, List<String> b) {
  if (a.length * b.length > _maxCells) {
    return [
      ...List.filled(a.length, _Step.left),
      ...List.filled(b.length, _Step.right),
    ];
  }
  final table = [
    for (var i = 0; i <= a.length; i++) List.filled(b.length + 1, 0),
  ];
  for (var i = a.length - 1; i >= 0; i--) {
    for (var j = b.length - 1; j >= 0; j--) {
      final down = table[i + 1][j];
      final right = table[i][j + 1];
      table[i][j] = a[i] == b[j]
          ? table[i + 1][j + 1] + 1
          : (down > right ? down : right);
    }
  }
  final steps = <_Step>[];
  var i = 0;
  var j = 0;
  while (i < a.length || j < b.length) {
    if (i < a.length && j < b.length && a[i] == b[j]) {
      steps.add(_Step.both);
      i++;
      j++;
    } else if (i < a.length &&
        (j == b.length || table[i + 1][j] >= table[i][j + 1])) {
      steps.add(_Step.left);
      i++;
    } else {
      steps.add(_Step.right);
      j++;
    }
  }
  return steps;
}

final _tokens = RegExp(r'\s+|\S+');

/// The words of [old] and [now], spaces kept with them, each marked when
/// the other has it not in their longest common subsequence.
(List<DiffWord>, List<DiffWord>) _words(String old, String now) {
  List<String> cut(String text) => [
    for (final m in _tokens.allMatches(text)) text.substring(m.start, m.end),
  ];
  final a = cut(old);
  final b = cut(now);
  final left = <DiffWord>[];
  final right = <DiffWord>[];
  // Joined to the last piece when both are marked alike, so a line is a
  // few pieces, not one per word.
  void push(List<DiffWord> line, String token, bool changed) {
    if (line.isNotEmpty && line.last.$2 == changed) {
      line.last = (line.last.$1 + token, changed);
    } else {
      line.add((token, changed));
    }
  }

  var i = 0;
  var j = 0;
  for (final step in _walk(a, b)) {
    switch (step) {
      case _Step.both:
        push(left, a[i++], false);
        push(right, b[j++], false);
      case _Step.left:
        push(left, a[i++], true);
      case _Step.right:
        push(right, b[j++], true);
    }
  }
  return (left, right);
}
