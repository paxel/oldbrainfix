import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'l10n.dart';
import 'pictograms.dart';
import 'spotlight.dart';

/// Turns a page whose content is wide onto its side and back with a button
/// of its bar, whatever way the phone is held (obf-1420). The page's state
/// owns it, not the button: the bar builds its buttons anew as the screen
/// turns. Once the page goes, or while another lies over it, the app lies
/// as the phone's setting has it again, or as the page then on top turned
/// it.
class PageTurn {
  /// The pages that turned the app, in the order they were turned.
  static final _turned = <PageTurn>[];

  /// Whether this page lies on its side by its button; null while it was
  /// not pressed.
  bool? _sideways;

  /// Whether the button was pressed on this page.
  bool get pressed => _sideways != null;

  /// The way this page goes under the next one and comes back, heard from
  /// its first turn on.
  Animation<double>? _under;

  /// Whether another page lies over this one: that one turns only by a
  /// button of its own. A dialog or a menu is no page.
  bool get _covered => switch (_under?.status) {
    AnimationStatus.forward || AnimationStatus.completed => true,
    _ => false,
  };

  static void _moved(AnimationStatus _) => _apply();

  static void _apply() => unawaited(
    SystemChrome.setPreferredOrientations(switch (_turned
        .where((page) => !page._covered)
        .lastOrNull) {
      null => const [],
      PageTurn(_sideways: true) => const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ],
      _ => const [DeviceOrientation.portraitUp],
    }),
  );

  /// Lays a page that opens on its side, whatever way the phone is held
  /// (obf-1421); a tablet shows it as it is.
  void laySideways(BuildContext context) {
    if (MediaQuery.sizeOf(context).shortestSide >= 600) return;
    _lay(context, sideways: true);
  }

  void _lay(BuildContext context, {required bool sideways}) {
    _under ??= ModalRoute.of(context)?.secondaryAnimation
      ?..addStatusListener(_moved);
    _sideways = sideways;
    _turned
      ..remove(this)
      ..add(this);
    _apply();
  }

  /// The button, in a list for the bar's actions; empty on a tablet, which
  /// shows a page wide as it is and whose system turns no single app. It
  /// is no [BarAction]: it never goes into ⋮. A tip points at it with
  /// [spotlight].
  List<Widget> button(BuildContext context, {String? spotlight}) {
    final size = MediaQuery.sizeOf(context);
    if (size.shortestSide >= 600) return const [];
    final t = context.t;
    final wide = size.width > size.height;
    final button = IconButton(
      key: const ValueKey('page-turn'),
      tooltip: wide ? t.pageTurnUpright : t.pageTurnSideways,
      icon: ActionIcon(
        Icon(Icons.screen_rotation),
        wide ? t.pageTurnUpright : t.pageTurnSideways,
      ),
      onPressed: () => _lay(context, sideways: !wide),
    );
    return [
      if (spotlight == null)
        button
      else
        Spotlight(id: spotlight, child: button),
    ];
  }

  void dispose() {
    _under?.removeStatusListener(_moved);
    if (_turned.remove(this)) _apply();
  }
}

/// Whether [text] in [format] holds what does not wrap: a whole text as
/// code, a table or a fenced code block.
bool holdsWide(String format, String text) => switch (format) {
  TextFormats.code => true,
  // No table without a pipe and no block without its fence: the text
  // being typed is mostly not read at all.
  TextFormats.markdown when !text.contains(_wideMark) => false,
  TextFormats.markdown => Markdown.parse(
    text,
  ).any((block) => block.table != null || block.code != null),
  _ => false,
};

final _wideMark = RegExp('[|]|```|~~~');
