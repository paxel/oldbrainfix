import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'l10n.dart';
import 'spotlight.dart';

/// Turns a page whose content is wide onto its side and back with a button
/// of its bar, whatever way the phone is held (obf-1420). The page's state
/// owns it, not the button: the bar builds its buttons anew as the screen
/// turns. Once the page goes, the app lies as the phone's setting has it
/// again, or as the turned page under it does.
class PageTurn {
  /// The pages that turned the app, the one on top last.
  static final _turned = <PageTurn>[];

  /// Whether this page lies on its side by its button; null while it was
  /// not pressed.
  bool? _sideways;

  /// Whether the button was pressed on this page.
  bool get pressed => _sideways != null;

  static void _apply() => unawaited(
    SystemChrome.setPreferredOrientations(switch (_turned.lastOrNull) {
      null => const [],
      PageTurn(_sideways: true) => const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ],
      _ => const [DeviceOrientation.portraitUp],
    }),
  );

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
      icon: const Icon(Icons.screen_rotation),
      onPressed: () {
        _sideways = !wide;
        _turned
          ..remove(this)
          ..add(this);
        _apply();
      },
    );
    return [
      if (spotlight == null)
        button
      else
        Spotlight(id: spotlight, child: button),
    ];
  }

  void dispose() {
    if (_turned.remove(this)) _apply();
  }
}

/// Whether [text] in [format] holds what does not wrap: a whole text as
/// code, a table or a fenced code block.
bool holdsWide(String format, String text) => switch (format) {
  TextFormats.code => true,
  TextFormats.markdown => Markdown.parse(
    text,
  ).any((block) => block.table != null || block.code != null),
  _ => false,
};
