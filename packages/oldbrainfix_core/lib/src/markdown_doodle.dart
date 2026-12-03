part of 'markdown.dart';

/// Where a doodle hangs in a formatted text (obf-1184, ADR 0061): a
/// doodle's span, `[words]{.ring}`, from [start] to [end] with its marks,
/// on the [line] counted as [Markdown.lineAt] counts lines. Its words lie
/// between `[` and `]`, from [contentStart] to [contentEnd]: what the apps
/// draw a ring around, or an arrow from or to, by where those characters
/// are laid out. Offsets are UTF-16 code units.
final class MarkdownAnchor {
  final int start;
  final int end;
  final int contentStart;
  final int contentEnd;
  final int line;

  const MarkdownAnchor._({
    required this.start,
    required this.end,
    required this.contentStart,
    required this.contentEnd,
    required this.line,
  });
}

/// A doodle of a formatted text (obf-1184, ADR 0061), drawn by the apps
/// over the words it hangs on wherever they are laid out: an arrow from
/// some words to others ([MarkdownArrow]) or a ring around some words
/// ([MarkdownRing]). A later kind is another class here, so every switch
/// that draws them is told of it.
sealed class MarkdownDoodle {
  /// Where it hangs: an arrow's start and end, a ring's one.
  List<MarkdownAnchor> get anchors;
}

/// An arrow from the words of [from] to those of [to], its ends written
/// with its [number], `[a]{.from-1}` and `[b]{.to-1}`.
final class MarkdownArrow implements MarkdownDoodle {
  final int number;
  final MarkdownAnchor from;
  final MarkdownAnchor to;

  const MarkdownArrow._({
    required this.number,
    required this.from,
    required this.to,
  });

  @override
  List<MarkdownAnchor> get anchors => [from, to];
}

/// A ring around the words of [at], `[word]{.ring}`.
final class MarkdownRing implements MarkdownDoodle {
  final MarkdownAnchor at;

  const MarkdownRing._({required this.at});

  @override
  List<MarkdownAnchor> get anchors => [at];
}

/// Reading the doodles of a formatted text and the edits that put them on
/// and take them off (obf-1184, ADR 0061), the same in both cores
/// (`markdown/doodle.rs`).
///
/// A doodle hangs on words through a bracketed span whose braces hold
/// only the names of doodles, each once, `.` before each, spaces and tabs
/// between them: `ring`, a ring around the span's words; `from-` and a
/// number, the start of that arrow; `to-` and the number, its end. A
/// number is 1 to 9999, written without a leading 0. A span may hold
/// several, `[Mama]{.ring .from-1}`, and any format of a line, and may
/// stand in any; it is read wherever a bracketed span is, so not in code,
/// a code block or an image's line. The words keep everything else they
/// have, and the visible text, search, previews and the HTML have the
/// words alone.
///
/// A span showing nothing but spaces hangs nothing. Of each number, the
/// first span holding its `from-` and the first holding its `to-` are the
/// arrow, both in one span none; a later one of the same name, as a copy
/// pasted brings, hangs nothing, and an arrow one of whose ends is gone
/// is none, its other span showing its words as they are.
abstract final class MarkdownDoodles {
  /// The name of a ring.
  static const ringName = 'ring';

  /// What the names of an arrow's start and end begin with, its number
  /// after it.
  static const fromPrefix = 'from-';
  static const toPrefix = 'to-';

  /// The highest number of an arrow.
  static const mostArrows = 9999;

  /// Every doodle of [text], in the order a walk of its lines from the
  /// top meets them: a ring at its span, an arrow at the later of its
  /// ends, a span before the spans inside it.
  static List<MarkdownDoodle> all(String text) => [
    for (final (doodle, _) in _found(text, Markdown.parse(text))) doodle,
  ];

  /// [text] with a ring around the words from [start] to [end], or
  /// around the word at a cursor; the selection keeps what it selected.
  /// The words are taken as [arrow] takes an end; when they are the words
  /// of a doodle's span already, its braces get `.ring`, else they become
  /// a span `[words]{.ring}`. As it was when they are no words to hang on
  /// or have a ring already.
  static MarkdownChange ring(String text, int start, int end) {
    final (s, e) = Markdown._ordered(text, start, end);
    final blocks = Markdown.parse(text);
    final target = _target(text, blocks, s, e);
    final edits = target == null ? null : _put(text, target, ringName);
    if (edits == null) return (text: text, start: s, end: e);
    return Markdown._apply(text, edits, s, e);
  }

  /// [text] with an arrow from the words from [fromStart] to [fromEnd] to
  /// those from [toStart] to [toEnd], each the word at a cursor when they
  /// are one offset; the selection is that of its end, kept on what it
  /// selected. A selection is taken without the spaces at its ends and
  /// within one line's content, inside one cell of a table; it may not
  /// cut a part, code, a web address, a tag or a box, and it lies in no
  /// code block and no image. The arrow takes the lowest number no
  /// doodle's span of [text] names; each end, the words of a doodle's
  /// span already, gets its name in that span's braces, else becomes a
  /// span of its own. As it was when either end is no words to hang on,
  /// when the two overlap, or when every number is taken.
  static MarkdownChange arrow(
    String text,
    int fromStart,
    int fromEnd,
    int toStart,
    int toEnd,
  ) {
    final (s, e) = Markdown._ordered(text, toStart, toEnd);
    final unchanged = (text: text, start: s, end: e);
    final blocks = Markdown.parse(text);
    final (fs, fe) = Markdown._ordered(text, fromStart, fromEnd);
    final from = _target(text, blocks, fs, fe);
    final to = _target(text, blocks, s, e);
    if (from == null || to == null) return unchanged;
    if (from.$2 < to.$3 && to.$2 < from.$3) return unchanged;
    final number = _free(text, blocks);
    if (number == null) return unchanged;
    final start = _put(text, from, '$fromPrefix$number');
    final finish = _put(text, to, '$toPrefix$number');
    if (start == null || finish == null) return unchanged;
    // In the order they lie in, so edits at one offset keep it.
    final edits = from.$2 < to.$2
        ? [...start, ...finish]
        : [...finish, ...start];
    return Markdown._apply(text, edits, s, e);
  }

  /// [text] without [doodle], one of [all] of it, found again by its
  /// number or, a ring, by where its span starts: its name goes from the
  /// braces of each span it hangs on, and a span left with none loses its
  /// marks, its words staying as they are. The cursor goes to the start
  /// of the words of its first anchor. As it was when [text] has no such
  /// doodle.
  static MarkdownChange remove(String text, MarkdownDoodle doodle) {
    final cursor = doodle.anchors.first.contentStart.clamp(0, text.length);
    final match = _found(text, Markdown.parse(text))
        .where(
          (f) => switch ((f.$1, doodle)) {
            (MarkdownRing(at: final a), MarkdownRing(at: final b)) =>
              a.start == b.start,
            (MarkdownArrow(number: final a), MarkdownArrow(number: final b)) =>
              a == b,
            _ => false,
          },
        )
        .firstOrNull;
    if (match == null) return (text: text, start: cursor, end: cursor);
    final (found, spans) = match;
    final names = switch (found) {
      MarkdownRing() => [ringName],
      MarkdownArrow(:final number) => [
        '$fromPrefix$number',
        '$toPrefix$number',
      ],
    };
    final edits = [
      for (final (i, span) in spans.indexed)
        ..._renamed(span, [
          for (final name in _names(text, span))
            if (name != names[i]) name,
        ]),
    ];
    final at = found.anchors.first.contentStart;
    return Markdown._apply(text, edits, at, at);
  }

  /// Whether [name], without its `.`, is the name of a doodle.
  static bool _isName(String name) =>
      name == ringName || _arrowEnd(name) != null;

  /// The number of the arrow whose start, or else end, [name] names, and
  /// whether it is the start; null for any other name.
  static (int, bool)? _arrowEnd(String name) {
    final isFrom = name.startsWith(fromPrefix);
    if (!isFrom && !name.startsWith(toPrefix)) return null;
    final digits = name.substring(isFrom ? fromPrefix.length : toPrefix.length);
    if (digits.isEmpty ||
        digits.length > 4 ||
        digits.codeUnitAt(0) == 0x30 ||
        !digits.codeUnits.every(Markdown._digit)) {
      return null;
    }
    return (int.parse(digits), isFrom);
  }

  /// The names in the braces of the doodle's span [span] of [text], as
  /// written, without their `.`.
  static List<String> _names(String text, MarkdownSpan span) {
    final braces = text.substring(span.contentEnd + 2, span.end - 1);
    return [
      for (final name in braces.split(RegExp('[ \t]')))
        if (name.isNotEmpty) name.substring(1),
    ];
  }

  /// Whether [span] shows something other than spaces.
  static bool _shows(MarkdownSpan span) =>
      span.visible.runes.any((c) => !Markdown._whiteSpace(c));

  /// The doodles of [text], whose lines are [blocks], each with the
  /// doodle's spans it hangs on: an arrow's start and end, a ring's one.
  static List<(MarkdownDoodle, List<MarkdownSpan>)> _found(
    String text,
    List<MarkdownBlock> blocks,
  ) {
    final found = <(MarkdownDoodle, List<MarkdownSpan>)>[];
    final starts = <int, (MarkdownAnchor, MarkdownSpan)>{};
    final ends = <int, (MarkdownAnchor, MarkdownSpan)>{};
    final done = <int>{};
    void walk(List<MarkdownSpan> spans, int line) {
      for (final span in spans) {
        if (span.kind == MarkdownSpanKind.doodle && _shows(span)) {
          final anchor = MarkdownAnchor._(
            start: span.start,
            end: span.end,
            contentStart: span.contentStart,
            contentEnd: span.contentEnd,
            line: line,
          );
          for (final name in _names(text, span)) {
            if (name == ringName) {
              found.add((MarkdownRing._(at: anchor), [span]));
              continue;
            }
            final end = _arrowEnd(name);
            if (end == null) continue;
            final (number, isFrom) = end;
            (isFrom ? starts : ends).putIfAbsent(number, () => (anchor, span));
            if (done.contains(number)) continue;
            if ((starts[number], ends[number]) case (
              (final from, final fromSpan)?,
              (final to, final toSpan)?,
            )) {
              done.add(number);
              if (from.start != to.start) {
                found.add((
                  MarkdownArrow._(number: number, from: from, to: to),
                  [fromSpan, toSpan],
                ));
              }
            }
          }
        }
        walk(span.children, line);
      }
    }

    for (final block in blocks) {
      if (!block._asWritten) walk(block.spans, block.line);
    }
    return found;
  }

  /// The lowest number of an arrow no doodle's span of [text], whose
  /// lines are [blocks], names; null when every one is taken.
  static int? _free(String text, List<MarkdownBlock> blocks) {
    final used = <int>{};
    void walk(List<MarkdownSpan> spans) {
      for (final span in spans) {
        if (span.kind == MarkdownSpanKind.doodle) {
          for (final name in _names(text, span)) {
            if (_arrowEnd(name) case (final number, _)) used.add(number);
          }
        }
        walk(span.children);
      }
    }

    for (final block in blocks) {
      if (!block._asWritten) walk(block.spans);
    }
    for (var number = 1; number <= mostArrows; number++) {
      if (!used.contains(number)) return number;
    }
    return null;
  }

  /// The words a doodle may hang on from [s] to [e] of [text], whose
  /// lines are [blocks], as the line and where they lie; the word at a
  /// cursor. Null when there are none or they cannot hang one: across
  /// lines, in a code block, an image or a table's delimiter row, beyond
  /// a table's cell, cutting a part, a web address, a tag or a box.
  static (MarkdownBlock, int, int)? _target(
    String text,
    List<MarkdownBlock> blocks,
    int s,
    int e,
  ) {
    final block = blocks[Markdown.lineAt(text, s)];
    if (block._asWritten || block._hidden) return null;
    int from;
    int to;
    if (s == e) {
      (from, to) = Markdown.wordAt(text, s);
      if (from < block.contentStart) return null;
    } else {
      final (first, last) = Markdown._touched(text, blocks, s, e);
      if (first != last) return null;
      (from, to) = Markdown._trimmed(
        text,
        s > block.contentStart ? s : block.contentStart,
        e < block.end ? e : block.end,
      );
    }
    if (from >= to) return null;
    if ((block.table, block.row) case (final table?, final row?)) {
      if (!table.rows[row].cells.any((c) => c.start <= from && to <= c.end)) {
        return null;
      }
    }
    bool cuts(int a, int b) => a < to && from < b && !(from <= a && b <= to);
    if (Markdown.autolinks(text).any((r) => cuts(r.$1, r.$2)) ||
        Markdown.tags(text).any((t) => cuts(t.start, t.end)) ||
        TextBoxes.find(text).any((b) => cuts(b.start, b.end)) ||
        !_fits(block.spans, from, to)) {
      return null;
    }
    return (block, from, to);
  }

  /// Whether a span from [from] to [to] fits among [spans]: each part it
  /// touches lies within it, or holds it in its content and the span
  /// fits among the parts there; a run shown as written may be cut, an
  /// escaped character and code may not.
  static bool _fits(List<MarkdownSpan> spans, int from, int to) {
    for (final span in spans) {
      if (span.end <= from || to <= span.start) continue;
      if (from <= span.start && span.end <= to) continue;
      if (span.kind == MarkdownSpanKind.text &&
          span.contentStart == span.start) {
        continue;
      }
      if (span.kind == MarkdownSpanKind.text ||
          span.kind == MarkdownSpanKind.code ||
          from < span.contentStart ||
          span.contentEnd < to) {
        return false;
      }
      return _fits(span.children, from, to);
    }
    return true;
  }

  /// The edits that hang the doodle [name] on the words of [target]: in
  /// the braces of the innermost doodle's span whose words or whole they
  /// are, else as a span of their own; null when that span has it.
  static List<_Edit>? _put(
    String text,
    (MarkdownBlock, int, int) target,
    String name,
  ) {
    final (block, from, to) = target;
    final holder = Markdown._deepest(
      block.spans,
      MarkdownSpanKind.doodle,
      (span) =>
          (span.contentStart == from && span.contentEnd == to) ||
          (span.start == from && span.end == to),
    );
    if (holder == null) {
      return [_Edit(from, 0, '[', after: true), _Edit(to, 0, ']{.$name}')];
    }
    final names = _names(text, holder);
    if (names.contains(name)) return null;
    return _renamed(holder, [...names, name]);
  }

  /// The edits that give the doodle's span [span] the braces of [names],
  /// written anew, or take its marks off when there are none.
  static List<_Edit> _renamed(MarkdownSpan span, List<String> names) =>
      names.isEmpty
      ? Markdown._unwrap(span)
      : [
          _Edit(
            span.contentEnd + 1,
            span.end - span.contentEnd - 1,
            '{${names.map((n) => '.$n').join(' ')}}',
            after: true,
          ),
        ];
}
