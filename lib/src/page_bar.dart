import 'package:material_ui/material_ui.dart';

import 'activity_icon.dart';
import 'l10n.dart';
import 'look.dart';
import 'pictograms.dart';
import 'spotlight.dart';

/// Width from which a screen counts as wide (UI laws, "The bar"): below
/// it, a phone in either orientation, a title that does not fit beside
/// the buttons has a line of its own.
const wideScreenWidth = 840.0;

/// Height of the title's line under the buttons, for a title on one line.
const titleLineHeight = 44.0;

/// Lines a title wraps to under the buttons before it ends in "…".
const titleLines = 2;

/// Room [titleIcon] takes before the title: 36 wide and a gap of 8.
const _iconRoom = 44.0;

/// Room a title keeps on a wide screen beside pictograms (obf-1422).
const _wideTitle = 200.0;

/// An action of a page's bar that goes into ⋮ when the bar is full (UI
/// laws, "The bar"): on the bar its icon with [label] as its tooltip, in
/// ⋮ its icon and [label], greyed in both while [onPressed] is null. Any
/// other widget among a bar's actions stays on the bar. With a
/// [spotlight], its tip (obf-1043) points at it on the bar, else at ⋮.
/// One [inMenu] always stands in ⋮, last, whether the bar is full or not:
/// Running on the main pages (obf-1078). One that [foldsFirst] goes into
/// ⋮ before the others when the bar is full: All Routines and Running on
/// the Agenda (obf-1185).
class BarAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final String? spotlight;
  final bool inMenu;
  final bool foldsFirst;

  const BarAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.spotlight,
    this.inMenu = false,
    this.foldsFirst = false,
  });

  @override
  Widget build(BuildContext context) {
    final button = IconButton(
      tooltip: label,
      onPressed: onPressed,
      icon: ActionIcon(Icon(icon), label),
    );
    return switch (spotlight) {
      final id? => Spotlight(id: id, child: button),
      null => button,
    };
  }
}

/// [actions] as a bar with room for [slots] buttons shows them (UI laws,
/// "The bar"): all of them while they fit, else the [BarAction]s that
/// fit, in their order, and ⋮ last with the rest, in their order too.
/// Those that [BarAction.foldsFirst] go into ⋮ first, the others from the
/// end. What is not a [BarAction] never goes into ⋮; one
/// [BarAction.inMenu] always does, after the rest.
List<Widget> barActions(List<Widget> actions, int slots) {
  final menu = [
    for (final action in actions)
      if (action is BarAction && action.inMenu) action,
  ];
  final bar = [
    for (final action in actions)
      if (action is! BarAction || !action.inMenu) action,
  ];
  if (bar.length + (menu.isEmpty ? 0 : 1) <= slots) {
    return menu.isEmpty ? bar : [...bar, _BarMore(actions: menu)];
  }
  final fixed = bar.where((a) => a is! BarAction).length;
  final movable = bar.whereType<BarAction>().toList();
  var excess = movable.length - (slots - 1 - fixed).clamp(0, movable.length);
  final folded = <BarAction>{};
  for (final action in movable) {
    if (excess == 0) break;
    if (action.foldsFirst) {
      folded.add(action);
      excess--;
    }
  }
  for (final action in movable.reversed) {
    if (excess == 0) break;
    if (folded.add(action)) excess--;
  }
  final shown = <Widget>[];
  final more = <BarAction>[];
  for (final action in bar) {
    if (action is BarAction && folded.contains(action)) {
      more.add(action);
    } else {
      shown.add(action);
    }
  }
  more.addAll(menu);
  if (more.isEmpty) return shown;
  return [...shown, _BarMore(actions: more)];
}

/// ⋮ at the end of a full bar, with the actions that did not fit.
class _BarMore extends StatelessWidget {
  final List<BarAction> actions;

  const _BarMore({required this.actions});

  @override
  Widget build(BuildContext context) {
    Widget more = _menu(context);
    for (final action in actions) {
      if (action.spotlight case final id?) {
        more = Spotlight(id: id, child: more);
      }
    }
    return more;
  }

  Widget _menu(BuildContext context) => PopupMenuButton<VoidCallback>(
    key: const ValueKey('bar-more'),
    tooltip: context.t.more,
    icon: ActionIcon(Icon(Icons.more_vert), context.t.more),
    onSelected: (run) => run(),
    itemBuilder: (_) => [
      for (final action in actions)
        PopupMenuItem(
          key: action.key,
          value: action.onPressed,
          enabled: action.onPressed != null,
          child: ActionRow(icon: Icon(action.icon), words: Text(action.label)),
        ),
    ],
  );
}

/// The one bar of every phone page with a title (UI laws, "The bar").
///
/// The back button, [titleIcon] and [title] and [actions] sit on one row
/// while the title fits there on one line beside the buttons the bar
/// shows (obf-1310), as on a wide screen. Where it does not, on a phone,
/// the back button and [actions] keep their own row and [title] moves to
/// the line under them, wrapped onto a second line rather than cut, so it
/// is read in full and the buttons have the whole width. A page with no
/// button at all, neither a way back nor an action, keeps its title on
/// the one row: an empty row above it would hold nothing. [titleIcon], at
/// most 36 wide, stands before the title. The [ActivityIcon] stands at
/// the very right end, after ⋮, while a job runs (obf-1326); a narrow bar
/// without room to spare for it shows one button fewer meanwhile. [onBack] is the way back of a
/// page that is no route of its own, the Agenda beside the Dashboard and
/// the Areas list beside the Agenda (#258, obf-1311). [background], where given, fills the bar instead of the
/// theme's colour: the pages with a search bar set their header off from
/// the page with it (#351, obf-1041).
AppBar pageBar(
  BuildContext context, {
  required String title,
  Widget? titleIcon,
  List<Widget> actions = const [],
  VoidCallback? onBack,
  Color? background,
}) {
  // Only whether it can go back, not the whole route: a page coming on
  // top does not build this page again (#210).
  final back = onBack != null || (ModalRoute.canPopOf(context) ?? false);
  final leading = onBack == null ? null : BackButton(onPressed: onBack);
  final width = MediaQuery.sizeOf(context).width;
  AppBar oneRow(List<Widget> bar) => AppBar(
    leading: leading,
    title: titleIcon == null
        ? Text(title, maxLines: 1, overflow: TextOverflow.ellipsis)
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              titleIcon,
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
    actions: bar,
    backgroundColor: background,
  );
  // Pictograms (obf-1422) may take more than a wide screen has beside a
  // title, so they are counted there too.
  final pictograms = Pictograms.of(context);
  final wide =
      width >= wideScreenWidth &&
      (!pictograms ||
          (actions.length + 2) *
                      (barPictogramWidth + 16) *
                      LookScale.of(context) +
                  _wideTitle <=
              width);
  if (wide || (actions.isEmpty && !back)) {
    // Room for all of them; only what stands in ⋮ always goes there.
    return oneRow([
      ...barActions(actions, actions.length + 1),
      const ActivityIcon(),
    ]);
  }
  final theme = Theme.of(context);
  // A button is 48 wide, grown with "Fat fingers" (#224); the way back
  // takes the bar's leading room.
  // With Pictograms on (obf-1422) its words stand under its symbol.
  final slot =
      (pictograms ? barPictogramWidth + 16 : kMinInteractiveDimension) *
      LookScale.of(context);
  final room =
      width -
      MediaQuery.paddingOf(context).horizontal -
      (back ? theme.appBarTheme.leadingWidth ?? kToolbarHeight : 0);
  final slots = (room / slot).floor();
  final shown = barActions(actions, slots);
  final style =
      (theme.appBarTheme.titleTextStyle ??
              theme.textTheme.titleLarge ??
              const TextStyle())
          .copyWith(color: theme.colorScheme.onSurface);
  final direction = Directionality.of(context);
  final scaler = MediaQuery.textScalerOf(context);
  // The title on one line beside the buttons shown, the bar's spacing of
  // 16 on either side of it (obf-1310).
  final line = TextPainter(
    text: TextSpan(text: title, style: style),
    textDirection: direction,
    textScaler: scaler,
    maxLines: 1,
  )..layout();
  final beside =
      room -
      _actionsWidth(shown, slot, theme, direction, scaler) -
      2 * NavigationToolbar.kMiddleSpacing -
      (titleIcon == null ? 0 : _iconRoom);
  final fits = line.width <= beside;
  line.dispose();
  // The activity icon at the very end (obf-1326): the buttons move one
  // place left while it shows, the last into ⋮ only where the room left
  // is too small for it.
  final spare = room - _actionsWidth(shown, slot, theme, direction, scaler);
  final drawn = spare >= activityIconWidth
      ? [...shown, const ActivityIcon()]
      : [
          ActivityBuilder(
            builder: (context, running) => Row(
              mainAxisSize: MainAxisSize.min,
              children: running
                  ? [...barActions(actions, slots - 1), const ActivityIcon()]
                  : shown,
            ),
          ),
        ];
  // Buttons that never go into ⋮ may need more than a narrow screen has
  // with Pictograms on (obf-1422): they shrink together then.
  final bar = pictograms
      ? [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: room < 0 ? 0 : room),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerEnd,
              child: Row(mainAxisSize: MainAxisSize.min, children: drawn),
            ),
          ),
        ]
      : drawn;
  if (fits) return oneRow(bar);
  // The line grows with a title that wraps, so the second line is not
  // cut off by the bar's edge. The bar keeps clear of a notch at the side.
  final measure =
      TextPainter(
        text: TextSpan(text: title, style: style),
        textDirection: direction,
        textScaler: scaler,
        maxLines: titleLines,
      )..layout(
        maxWidth:
            width -
            32 -
            MediaQuery.paddingOf(context).horizontal -
            (titleIcon == null ? 0 : _iconRoom),
      );
  final height = measure.height + 16 > titleLineHeight
      ? measure.height + 16
      : titleLineHeight;
  measure.dispose();
  final text = Text(
    title,
    style: style,
    maxLines: titleLines,
    overflow: TextOverflow.ellipsis,
  );
  return AppBar(
    leading: leading,
    actions: bar,
    backgroundColor: background,
    bottom: PreferredSize(
      preferredSize: Size.fromHeight(height),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            // Read as the page's name, as the bar's own title is.
            child: Semantics(
              header: true,
              namesRoute: switch (theme.platform) {
                TargetPlatform.android ||
                TargetPlatform.fuchsia ||
                TargetPlatform.linux ||
                TargetPlatform.windows => true,
                TargetPlatform.iOS || TargetPlatform.macOS => null,
              },
              child: titleIcon == null
                  ? text
                  : Row(
                      children: [
                        titleIcon,
                        const SizedBox(width: 8),
                        Expanded(child: text),
                      ],
                    ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// How wide the bar's [shown] actions are: a button one [slot], a button
/// with words (Save, Done) its words and their padding, measured, also
/// under a [Spotlight].
double _actionsWidth(
  List<Widget> shown,
  double slot,
  ThemeData theme,
  TextDirection direction,
  TextScaler scaler,
) {
  final label = theme.textTheme.labelLarge;
  // "Fat fingers" grows a button's padding on either side (#224).
  final grown = theme.visualDensity.baseSizeAdjustment.dx;
  final padding = 24 + 2 * (grown > 0 ? grown : 0);
  var sum = 0.0;
  for (final shownAction in shown) {
    final action = switch (shownAction) {
      Spotlight(:final child) => child,
      _ => shownAction,
    };
    if (action case ButtonStyleButton(
      child: Text(:final data?, :final style) ||
          ActionWords(words: Text(:final data?, :final style)),
    )) {
      final words = TextPainter(
        text: TextSpan(text: data, style: label?.merge(style) ?? style),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      // Its padding of 12 on either side, no narrower than Material's 64
      // for a button with words, nor than a button.
      sum += [
        words.width + padding,
        64.0 + padding - 24,
        slot,
      ].reduce((a, b) => a > b ? a : b);
      words.dispose();
    } else {
      sum += slot;
    }
  }
  return sum;
}
