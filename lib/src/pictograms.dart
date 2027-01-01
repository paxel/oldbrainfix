import 'package:material_ui/material_ui.dart';

import 'look.dart';

/// Whether this Device shows every action as a large symbol with its words
/// small under it, "Pictograms" in Settings (obf-1422). The theme carries
/// it, so a change shows at once.
class Pictograms extends ThemeExtension<Pictograms> {
  final bool on;

  const Pictograms(this.on);

  /// Whether the theme around [context] has them on; off without one.
  static bool of(BuildContext context) =>
      Theme.of(context).extension<Pictograms>()?.on ?? false;

  @override
  Pictograms copyWith({bool? on}) => Pictograms(on ?? this.on);

  @override
  Pictograms lerp(Pictograms? other, double t) =>
      other == null || t < 0.5 ? this : other;
}

/// How large the symbol of an action is with Pictograms on, and its words.
const pictogramSize = 36.0;
const pictogramWords = 12.0;

/// How wide the words of a symbol in a bar grow before they wrap, and how
/// high the bar is for three lines of them.
const barPictogramWidth = 72.0;
const pictogramBarHeight = 104.0;

/// What a button or a menu entry shows: its [words] as they are, or, with
/// Pictograms on, its [icon] large with the [words] small under it
/// (obf-1422). Every action has its symbol, also where it shows only with
/// Pictograms on.
class ActionWords extends StatelessWidget {
  final IconData? icon;

  /// A symbol that is no [IconData], such as the frog or the ring of a
  /// button at work.
  final Widget? drawn;
  final Widget words;

  const ActionWords(IconData this.icon, this.words, {super.key}) : drawn = null;

  const ActionWords.drawn(Widget this.drawn, this.words, {super.key})
    : icon = null;

  @override
  Widget build(BuildContext context) {
    if (!Pictograms.of(context)) return words;
    final shown = Pictogram(icon: drawn ?? Icon(icon), words: words);
    // A menu lays its entries out from its left edge: theirs stand in
    // one column, in its middle.
    final inMenu = context
        .findAncestorStateOfType<
          PopupMenuItemState<dynamic, PopupMenuItem<dynamic>>
        >();
    return inMenu == null ? shown : Center(heightFactor: 1, child: shown);
  }
}

/// The icon a button shows beside its words: [icon], or none with
/// Pictograms on, when its [ActionWords] has it above them.
Widget? besideWords(BuildContext context, Widget icon) =>
    Pictograms.of(context) ? null : icon;

/// The icon of a button that shows no words: [icon] alone, or with
/// Pictograms on large over its [words], which a screen reader hears from
/// the button's tooltip.
class ActionIcon extends StatelessWidget {
  final Widget icon;
  final String words;

  const ActionIcon(this.icon, this.words, {super.key});

  @override
  Widget build(BuildContext context) => Pictograms.of(context)
      // Smaller only where its place is too low for it.
      ? FittedBox(
          fit: BoxFit.scaleDown,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: _widest(context, words)),
            child: Pictogram(
              icon: icon,
              words: ExcludeSemantics(
                child: Text(
                  words,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
        )
      : icon;
}

/// The widest [ActionIcon]'s words grow before they wrap: a long word
/// stays whole up to twice the usual width.
double _widest(BuildContext context, String words) {
  final usual = barPictogramWidth * LookScale.of(context);
  var widest = usual;
  for (final word in words.split(RegExp(r'\s+'))) {
    if (word.length <= 9) continue;
    final painter = TextPainter(
      text: TextSpan(
        text: word,
        style: DefaultTextStyle.of(context).style
            .copyWith(fontSize: pictogramWords),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    if (painter.width + 1 > widest) widest = painter.width + 1;
    painter.dispose();
  }
  return widest < usual * 2 ? widest : usual * 2;
}

/// The [words] of a menu entry that shows its [icon] with Pictograms on
/// only, its [end], such as the ▸ of a group, after them.
class ActionEnd extends StatelessWidget {
  final IconData icon;
  final Widget words;
  final Widget end;

  const ActionEnd(this.icon, this.words, {super.key, required this.end});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: ActionWords(icon, words)),
      const SizedBox(width: 12),
      end,
    ],
  );
}

/// A menu entry's [icon] before its [words] and its [trailing], the mark
/// of a chosen one or the ▸ of a group, at its end; with Pictograms on the
/// icon stands large over the words.
class ActionRow extends StatelessWidget {
  final Widget icon;
  final Widget words;
  final Widget? trailing;

  const ActionRow({
    super.key,
    required this.icon,
    required this.words,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final end = switch (trailing) {
      final trailing? => [const SizedBox(width: 12), trailing],
      null => const <Widget>[],
    };
    if (Pictograms.of(context)) {
      return Row(
        children: [
          Expanded(
            child: Pictogram(icon: icon, words: words),
          ),
          ...end,
        ],
      );
    }
    return Row(
      children: [
        icon,
        const SizedBox(width: 12),
        trailing == null ? Flexible(child: words) : Expanded(child: words),
        ...end,
      ],
    );
  }
}

/// The density of a list row that ends in a button, higher with
/// Pictograms on, so that its symbol and its words fit the row.
VisualDensity? actionTileDensity(BuildContext context) =>
    Pictograms.of(context) ? const VisualDensity(vertical: 4) : null;

/// An [icon] large over its [words], small and centred.
class Pictogram extends StatelessWidget {
  final Widget icon;
  final Widget words;

  const Pictogram({super.key, required this.icon, required this.words});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconTheme.merge(
          data: IconThemeData(size: pictogramSize * LookScale.of(context)),
          child: switch (icon) {
            // A size of its own, of a small button, gives way.
            final Icon icon => Icon(
              icon.icon,
              color: icon.color,
              semanticLabel: icon.semanticLabel,
            ),
            // The frog, a photo or a colour, as large as the symbols.
            final icon => SizedBox.square(
              dimension: pictogramSize * LookScale.of(context),
              child: FittedBox(child: icon),
            ),
          },
        ),
        const SizedBox(height: 2),
        DefaultTextStyle.merge(
          style: const TextStyle(fontSize: pictogramWords, height: 1.2),
          textAlign: TextAlign.center,
          child: words,
        ),
      ],
    ),
  );
}
