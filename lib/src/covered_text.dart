import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'l10n.dart';

/// What covered text (obf-1190, ADR 0062) reads as where only a text's
/// words fit, such as a row of the Agenda: the same few dots for any
/// words, so their length shows nothing either.
const coveredMask = '•••';

/// Whether [text] may hold covered text: two bars in a row. A text
/// without them is never parsed for it.
bool mayHoldCovered(String text) => text.contains('||');

/// The covered texts of [blocks], the outermost ones, top first.
List<MarkdownSpan> coveredSpans(List<MarkdownBlock> blocks) {
  final found = <MarkdownSpan>[];
  void walk(List<MarkdownSpan> spans) {
    for (final span in spans) {
      if (span.kind == MarkdownSpanKind.covered) {
        found.add(span);
      } else {
        walk(span.children);
      }
    }
  }

  for (final block in blocks) {
    walk(block.spans);
  }
  return found;
}

/// [text] of [format] as it reads without its marks
/// ([TextFormats.visible]), but the words of each covered text as
/// [coveredMask]: what a row, a title or a home screen widget shows of
/// it, where no tap uncovers it (obf-1190). Search, Copy, Share, the AI
/// and the sync keep taking [TextFormats.visible].
String coveredVisible(String format, String text) {
  if (format != TextFormats.markdown || !mayHoldCovered(text)) {
    return TextFormats.visible(format, text);
  }
  final covered = coveredSpans(Markdown.parse(text));
  if (covered.isEmpty) return TextFormats.visible(format, text);
  final masked = StringBuffer();
  var at = 0;
  for (final span in covered) {
    masked
      ..write(text.substring(at, span.contentStart))
      ..write(coveredMask);
    at = span.contentEnd;
  }
  masked.write(text.substring(at));
  return TextFormats.visible(format, masked.toString());
}

/// [Note.shownName] with its covered text as [coveredMask] (obf-1190).
String coveredName(Note note) {
  if (note.textFormat != TextFormats.markdown || !mayHoldCovered(note.text)) {
    return note.shownName;
  }
  final visible = coveredVisible(note.textFormat, note.shownText);
  return visible.trim().isNotEmpty ? visible : note.shownName;
}

/// The ground covered text is drawn on, in the field and where it is
/// read: a block in the weak text's colour, apart from the words around.
Color coverColour(ColorScheme scheme) => scheme.onSurfaceVariant;

/// Covered text where it is read (obf-1190, ADR 0062): a rounded bar as
/// wide as its [words] would be in their style, never the words. A tap
/// on it shows them ([onTap]). A screen reader reads "Covered text" and
/// "double tap to show", never the words.
class CoveredWords extends StatelessWidget {
  /// The words covered, only measured.
  final TextSpan words;
  final VoidCallback onTap;

  const CoveredWords({super.key, required this.words, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Semantics(
      // Its own node, not merged into the card around it.
      container: true,
      button: true,
      label: t.coveredText,
      onTapHint: t.coveredTextShow,
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: _CoverBar(
          words: words,
          colour: coverColour(Theme.of(context).colorScheme),
          direction: Directionality.of(context),
        ),
      ),
    );
  }
}

/// The bar of [CoveredWords]: laid out as [words] would be, painted as a
/// rounded block of [colour], its baseline the words'.
class _CoverBar extends LeafRenderObjectWidget {
  final TextSpan words;
  final Color colour;
  final TextDirection direction;

  const _CoverBar({
    required this.words,
    required this.colour,
    required this.direction,
  });

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderCoverBar(words, colour, direction);

  @override
  void updateRenderObject(BuildContext context, _RenderCoverBar renderObject) {
    renderObject
      ..words = words
      ..colour = colour
      ..direction = direction;
  }
}

class _RenderCoverBar extends RenderBox {
  // The span of a text grows the bar with the Device's text size: no
  // scaling of its own here.
  final TextPainter _painter;
  Color _colour;

  _RenderCoverBar(TextSpan words, this._colour, TextDirection direction)
    : _painter = TextPainter(text: words, textDirection: direction);

  set words(TextSpan value) {
    if (_painter.text == value) return;
    _painter.text = value;
    markNeedsLayout();
  }

  set colour(Color value) {
    if (_colour == value) return;
    _colour = value;
    markNeedsPaint();
  }

  set direction(TextDirection value) {
    if (_painter.textDirection == value) return;
    _painter.textDirection = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    // Wider than the line it is on, it wraps as its words would.
    _painter.layout(maxWidth: constraints.maxWidth);
    size = constraints.constrain(_painter.size);
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) {
    _painter.layout(maxWidth: constraints.maxWidth);
    return _painter.computeDistanceToActualBaseline(baseline);
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    _painter.layout(maxWidth: constraints.maxWidth);
    return constraints.constrain(_painter.size);
  }

  @override
  bool hitTestSelf(Offset position) => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    final radius = Radius.circular(size.height / 4);
    context.canvas.drawRRect(
      RRect.fromRectAndRadius(offset & size, radius),
      Paint()..color = _colour,
    );
  }

  @override
  void dispose() {
    _painter.dispose();
    super.dispose();
  }
}
