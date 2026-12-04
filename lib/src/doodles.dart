import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

/// Whether [text] may hold a doodle (obf-1184, ADR 0061): a bracketed
/// span's braces right after its words. A text without one is never
/// parsed for doodles.
bool mayHoldDoodles(String text) => text.contains(']{');

/// The ink doodles are drawn in: the theme's tertiary colour, readable on
/// a card in light and in dark, and apart from the text's own colours.
Color doodleInk(ColorScheme scheme) => scheme.tertiary;

/// The words of a doodle's span as a formatted text draws them, [start]
/// the offset of its words in the text ([MarkdownAnchor.contentStart]):
/// a [DoodleLayer] above finds where they are laid out by it.
class DoodleSpan extends TextSpan {
  final int start;

  const DoodleSpan({required this.start, super.children});

  @override
  bool operator ==(Object other) =>
      other is DoodleSpan && other.start == start && super == other;

  @override
  int get hashCode => Object.hash(start, super.hashCode);
}

/// A doodle as it was drawn last: where its words lie, a ring's one
/// rectangle for each line they take, an arrow's start and end, and the
/// line drawn.
@visibleForTesting
typedef DrawnDoodle = ({MarkdownDoodle doodle, List<Rect> words, Path path});

/// Draws [doodles] over [child] (obf-1184, ADR 0061): a ring, round at
/// its ends, around the words of each ring on each line they take, a curved line with its head from the words of each
/// arrow's start to those of its end. They are found each time the text
/// is laid out, where its lines wrap now, so a doodle goes with its words;
/// nothing of where they lie is kept. A doodle whose words are not laid
/// out, a folded row of a table or a part of the text not shown, is not
/// drawn; nor is an arrow one of whose ends is not.
///
/// With [field] the words are found in the field under it, whose offsets
/// are those of its text; else in the paragraphs under it by their
/// [DoodleSpan]s. It takes no touch and says nothing to a screen reader.
class DoodleLayer extends StatefulWidget {
  final List<MarkdownDoodle> doodles;
  final bool field;
  final Widget child;

  const DoodleLayer({
    super.key,
    required this.doodles,
    this.field = false,
    required this.child,
  });

  @override
  State<DoodleLayer> createState() => _DoodleLayerState();
}

class _DoodleLayerState extends State<DoodleLayer> {
  /// Told when something under it scrolls, such as a table moved
  /// sideways: its words moved without a new layout of the layer.
  final _scrolled = ValueNotifier(0);

  @override
  void dispose() {
    _scrolled.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollNotification>(
        onNotification: (_) {
          _scrolled.value++;
          return false;
        },
        child: _DoodlePaint(
          doodles: widget.doodles,
          field: widget.field,
          ink: doodleInk(Theme.of(context).colorScheme),
          repaint: _scrolled,
          child: widget.child,
        ),
      );
}

class _DoodlePaint extends SingleChildRenderObjectWidget {
  final List<MarkdownDoodle> doodles;
  final bool field;
  final Color ink;
  final Listenable repaint;

  const _DoodlePaint({
    required this.doodles,
    required this.field,
    required this.ink,
    required this.repaint,
    super.child,
  });

  @override
  RenderDoodles createRenderObject(BuildContext context) =>
      RenderDoodles(doodles: doodles, field: field, ink: ink, repaint: repaint);

  @override
  void updateRenderObject(BuildContext context, RenderDoodles renderObject) {
    renderObject
      ..doodles = doodles
      ..field = field
      ..ink = ink
      ..repaint = repaint;
  }
}

/// What draws a [DoodleLayer]'s doodles over its child.
class RenderDoodles extends RenderProxyBox {
  /// How thick a doodle's line is.
  static const stroke = 2.0;

  /// How long the strokes of an arrow's head are.
  static const head = 9.0;

  RenderDoodles({
    required this._doodles,
    required this._field,
    required this._ink,
    required this._repaint,
  });

  List<MarkdownDoodle> _doodles;
  set doodles(List<MarkdownDoodle> value) {
    if (identical(value, _doodles)) return;
    _doodles = value;
    markNeedsPaint();
  }

  bool _field;
  set field(bool value) {
    if (value == _field) return;
    _field = value;
    markNeedsPaint();
  }

  Color _ink;
  set ink(Color value) {
    if (value == _ink) return;
    _ink = value;
    markNeedsPaint();
  }

  Listenable _repaint;
  set repaint(Listenable value) {
    if (identical(value, _repaint)) return;
    if (attached) {
      _repaint.removeListener(markNeedsPaint);
      value.addListener(markNeedsPaint);
    }
    _repaint = value;
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _repaint.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _repaint.removeListener(markNeedsPaint);
    super.detach();
  }

  /// The doodles drawn last, as they were drawn.
  @visibleForTesting
  List<DrawnDoodle> drawn = const [];

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    if (_doodles.isEmpty || child == null) {
      drawn = const [];
      return;
    }
    final words = _field ? _fieldWords() : _paragraphWords();
    final shapes = <DrawnDoodle>[];
    for (final doodle in _doodles) {
      switch (doodle) {
        case MarkdownRing(:final at):
          final lines = words[at.contentStart];
          if (lines == null) continue;
          final path = Path();
          for (final line in lines) {
            path.addRRect(_ring(line));
          }
          shapes.add((doodle: doodle, words: lines, path: path));
        case MarkdownArrow(:final from, :final to):
          final starts = words[from.contentStart];
          final ends = words[to.contentStart];
          if (starts == null || ends == null) continue;
          final (a, b) = _nearest(starts, ends);
          shapes.add((doodle: doodle, words: [a, b], path: _arrow(a, b)));
      }
    }
    drawn = shapes;
    if (shapes.isEmpty) return;
    final canvas = context.canvas;
    // Only what lies where the canvas draws.
    final visible = canvas.getLocalClipBounds();
    final paint = Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    for (final shape in shapes) {
      final path = shape.path.shift(offset);
      if (!visible.overlaps(path.getBounds().inflate(stroke))) continue;
      canvas.drawPath(path, paint);
    }
  }

  /// The words of each doodle's anchor in the field under it, by where
  /// they start in its text, one rectangle for each line they take.
  Map<int, List<Rect>> _fieldWords() {
    RenderEditable? editable;
    void find(RenderObject object) {
      if (editable != null) return;
      if (object is RenderEditable) {
        editable = object;
        return;
      }
      object.visitChildren(find);
    }

    visitChildren(find);
    final field = editable;
    if (field == null || !field.hasSize) return const {};
    final length = field.text
        ?.toPlainText(includeSemanticsLabels: false)
        .length;
    if (length == null) return const {};
    final transform = field.getTransformTo(this);
    final words = <int, List<Rect>>{};
    for (final doodle in _doodles) {
      for (final anchor in doodle.anchors) {
        if (words.containsKey(anchor.contentStart)) continue;
        if (anchor.contentEnd > length) continue;
        final boxes = field.getBoxesForSelection(
          TextSelection(
            baseOffset: anchor.contentStart,
            extentOffset: anchor.contentEnd,
          ),
        );
        final lines = _lines([
          for (final box in boxes)
            MatrixUtils.transformRect(transform, box.toRect()),
        ]);
        if (lines.isNotEmpty) words[anchor.contentStart] = lines;
      }
    }
    return words;
  }

  /// The words of each [DoodleSpan] in the paragraphs under it, by where
  /// they start in the text, one rectangle for each line they take; the
  /// first paragraph that draws them counts.
  Map<int, List<Rect>> _paragraphWords() {
    final words = <int, List<Rect>>{};
    void find(RenderObject object) {
      // Another layer's words are its own; a field's are its text's.
      if (object is RenderDoodles || object is RenderEditable) return;
      if (object is RenderParagraph && object.hasSize) {
        final ranges = <int, (int, int)>{};
        var at = 0;
        void walk(InlineSpan span) {
          switch (span) {
            case final DoodleSpan doodle:
              final from = at;
              for (final child in doodle.children ?? const <InlineSpan>[]) {
                walk(child);
              }
              ranges.putIfAbsent(doodle.start, () => (from, at));
            case final TextSpan text:
              at += text.text?.length ?? 0;
              for (final child in text.children ?? const <InlineSpan>[]) {
                walk(child);
              }
            case PlaceholderSpan():
              at += 1;
          }
        }

        walk(object.text);
        if (ranges.isNotEmpty) {
          final transform = object.getTransformTo(this);
          for (final MapEntry(key: start, value: (from, to))
              in ranges.entries) {
            if (words.containsKey(start) || from >= to) continue;
            final boxes = object.getBoxesForSelection(
              TextSelection(baseOffset: from, extentOffset: to),
            );
            final lines = _lines([
              for (final box in boxes)
                MatrixUtils.transformRect(transform, box.toRect()),
            ]);
            if (lines.isNotEmpty) words[start] = lines;
          }
        }
      }
      object.visitChildren(find);
    }

    visitChildren(find);
    return words;
  }

  /// [boxes], one for each run of a style and each line, as one rectangle
  /// for each line: those that lie side by side are one.
  static List<Rect> _lines(List<Rect> boxes) {
    final sorted = [
      for (final box in boxes)
        if (box.width > 0 && box.height > 0) box,
    ]..sort((a, b) => a.top.compareTo(b.top));
    final lines = <Rect>[];
    for (final box in sorted) {
      final last = lines.isEmpty ? null : lines.last;
      if (last != null) {
        final shared =
            math.min(last.bottom, box.bottom) - math.max(last.top, box.top);
        if (shared > math.min(last.height, box.height) / 2) {
          lines[lines.length - 1] = last.expandToInclude(box);
          continue;
        }
      }
      lines.add(box);
    }
    return lines;
  }

  /// A ring around the words of one line [words]: round at its ends, wide
  /// enough that their corners lie inside it.
  static RRect _ring(Rect words) {
    final radius = words.height / 2 + 3;
    // Where a round end, 3 above the words, passes their top corner.
    final side = radius - math.sqrt(6 * radius - 9) + 2;
    return RRect.fromRectAndRadius(
      Rect.fromLTRB(
        words.left - side,
        words.top - 3,
        words.right + side,
        words.bottom + 3,
      ),
      Radius.circular(radius),
    );
  }

  /// Of the lines of an arrow's start and of its end, the two nearest
  /// each other.
  static (Rect, Rect) _nearest(List<Rect> starts, List<Rect> ends) {
    var best = (starts.first, ends.first);
    var distance = double.infinity;
    for (final a in starts) {
      for (final b in ends) {
        final d = (a.center - b.center).distanceSquared;
        if (d < distance) {
          distance = d;
          best = (a, b);
        }
      }
    }
    return best;
  }

  /// A curved line with its head from the edge of [from] to the edge of
  /// [to], bending upwards, off the words between them.
  static Path _arrow(Rect from, Rect to) {
    final start = _edge(from, to.center, 3);
    final end = _edge(to, from.center, 3);
    final line = end - start;
    final length = line.distance;
    if (length < 1) return Path();
    var normal = Offset(-line.dy, line.dx) / length;
    if (normal.dy > 0 || (normal.dy == 0 && normal.dx > 0)) normal = -normal;
    final bend = math.min(length * 0.25, 48.0);
    final control = (start + end) / 2 + normal * bend;
    final path = Path()
      ..moveTo(start.dx, start.dy)
      ..quadraticBezierTo(control.dx, control.dy, end.dx, end.dy);
    // The head along the line as it comes in.
    final incoming = end - control;
    final along = incoming.distance < 1
        ? line / length
        : incoming / incoming.distance;
    for (final turn in [0.45, -0.45]) {
      final back = Offset(
        along.dx * math.cos(turn) - along.dy * math.sin(turn),
        along.dx * math.sin(turn) + along.dy * math.cos(turn),
      );
      path
        ..moveTo(end.dx, end.dy)
        ..lineTo(end.dx - back.dx * head, end.dy - back.dy * head);
    }
    return path;
  }

  /// Where the line from the middle of [box] towards [towards] leaves it,
  /// [gap] beyond its edge.
  static Offset _edge(Rect box, Offset towards, double gap) {
    final centre = box.center;
    final d = towards - centre;
    if (d.distance < 1) return centre;
    final half = Offset(box.width / 2 + gap, box.height / 2 + gap);
    final sx = d.dx == 0 ? double.infinity : half.dx / d.dx.abs();
    final sy = d.dy == 0 ? double.infinity : half.dy / d.dy.abs();
    return centre + d * math.min(1, math.min(sx, sy));
  }
}
