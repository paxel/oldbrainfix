import 'package:material_ui/material_ui.dart';

import 'l10n.dart';
import 'page_bar.dart';
import 'page_turn.dart';
import 'pictograms.dart';
import 'system_bars.dart';
import 'text_diff.dart';

/// The tints of what a comparison shows as removed and added.
({Color removed, Color added}) diffTints(ColorScheme scheme) =>
    scheme.brightness == Brightness.dark
    ? (removed: const Color(0xFFFF6B6B), added: const Color(0xFF5CD67B))
    : (removed: const Color(0xFFC62828), added: const Color(0xFF2E7D32));

/// One comparison of a [SideBySideScreen]: what stands left and right, and
/// what each side is called.
class SidePart {
  /// What is compared, as "Colour"; null where the titles say enough.
  final String? label;
  final String leftTitle;
  final String rightTitle;

  /// Null where that side has nothing, as before a new value.
  final String? left;
  final String? right;

  const SidePart({
    this.label,
    required this.leftTitle,
    required this.rightTitle,
    required this.left,
    required this.right,
  });
}

/// The button that opens [parts] side by side (obf-1421).
class SideBySideButton extends StatelessWidget {
  final List<SidePart> Function() parts;

  const SideBySideButton({super.key, required this.parts});

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: () => Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => SideBySideScreen(parts: parts())),
    ),
    icon: besideWords(context, const Icon(Icons.difference_outlined)),
    label: ActionWords(Icons.difference_outlined, Text(context.t.sideBySide)),
  );
}

/// Two versions beside each other (obf-1421), always whole: what stands on
/// both sides on one height, what changed on red and green with its words
/// marked. The page lies sideways on a phone whatever way it is held; Back
/// gives the phone its way again.
class SideBySideScreen extends StatefulWidget {
  final List<SidePart> parts;

  const SideBySideScreen({super.key, required this.parts});

  @override
  State<SideBySideScreen> createState() => _SideBySideScreenState();
}

class _SideBySideScreenState extends State<SideBySideScreen> {
  final _turn = PageTurn();
  var _laid = false;

  /// Each part with its lines, compared once.
  late final List<Object> _rows = [
    for (final part in widget.parts) ...[
      part,
      ...pairedDiff(part.left, part.right),
    ],
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_laid) return;
    _laid = true;
    _turn.laySideways(context);
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  Widget _beside(Widget left, Widget right) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: left),
        const VerticalDivider(width: 9),
        Expanded(child: right),
      ],
    ),
  );

  Widget _line(DiffPair pair) {
    final scheme = Theme.of(context).colorScheme;
    final tints = diffTints(scheme);
    final style = TextStyle(
      fontFamily: 'monospace',
      fontSize: 13,
      color: pair.same ? scheme.onSurfaceVariant : scheme.onSurface,
    );
    Widget side(String sign, List<DiffWord>? words, Color tint) {
      if (words == null) return const SizedBox.shrink();
      final text = Text.rich(
        TextSpan(
          style: style,
          children: [
            TextSpan(text: pair.same ? '  ' : '$sign '),
            for (final (word, mark) in words)
              TextSpan(
                text: word,
                style: mark
                    ? TextStyle(backgroundColor: tint.withValues(alpha: 0.3))
                    : null,
              ),
          ],
        ),
      );
      return pair.same
          ? text
          : ColoredBox(color: tint.withValues(alpha: 0.14), child: text);
    }

    return _beside(
      side('−', pair.left, tints.removed),
      side('+', pair.right, tints.added),
    );
  }

  Widget _head(SidePart part) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (part.label case final label?)
            Text(label, style: theme.textTheme.bodySmall),
          _beside(
            Text(part.leftTitle, style: theme.textTheme.titleSmall),
            Text(part.rightTitle, style: theme.textTheme.titleSmall),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: pageBar(context, title: context.t.sideBySide),
    body: SelectionArea(
      child: ListView.builder(
        key: const ValueKey('side-by-side'),
        padding: clearOfSystemBars(
          context,
          const EdgeInsets.fromLTRB(16, 0, 16, 16),
        ),
        itemCount: _rows.length,
        itemBuilder: (context, i) => switch (_rows[i]) {
          final SidePart part => _head(part),
          final DiffPair pair => _line(pair),
          _ => const SizedBox.shrink(),
        },
      ),
    ),
  );
}
