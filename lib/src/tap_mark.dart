import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

/// The local setting that holds "Show taps" off (obf-1143, obf-1204),
/// 'true' then; nothing kept, or 'false', is on, the default.
const tapMarksOffKey = 'tapMarksOff';

/// "Show taps" in Settings ▸ Look (obf-1143, obf-1204), one per store, on
/// until switched off on this Device.
class TapMarkSwitch extends ValueNotifier<bool> {
  static final _of = Expando<TapMarkSwitch>('tap mark switch');

  final Store store;

  TapMarkSwitch._(this.store)
    : super(store.localSetting(tapMarksOffKey) != 'true');

  /// The switch of [store]'s Device.
  factory TapMarkSwitch.of(Store store) =>
      _of[store] ??= TapMarkSwitch._(store);

  /// Switches the marks on or off, and keeps it for this Device.
  void set(bool on) {
    on
        ? store.removeLocalSetting(tapMarksOffKey)
        : store.setLocalSetting(tapMarksOffKey, 'true');
    value = on;
  }
}

/// A green "!" for each tap that does something (obf-1143, obf-1204), as
/// cat(a)log's paw: the sign that the tap was registered; and a second
/// one where a tap's work took longer than [slow], green when it is done
/// and red when it failed. [shown] holds the marks still on the screen,
/// each where its tap landed, in global coordinates.
class TapMarks extends ChangeNotifier {
  /// How long a tap's work may take before its end shows a second mark.
  static const slow = Duration(milliseconds: 500);

  /// Whether marks show now, asked at each: this Device's switch.
  final bool Function() on;

  final _shown = <({int id, Offset at, bool failed})>[];
  var _next = 0;

  /// Where the last touch went down or up, while the layer listens.
  Offset? _lastTap;

  /// Whether the touch that went down last already has its mark.
  var _markedThisTap = false;

  var _gone = false;

  TapMarks({this.on = _always});

  static bool _always() => true;

  /// The marks on the screen now, oldest first.
  List<({int id, Offset at, bool failed})> get shown =>
      List.unmodifiable(_shown);

  /// Shows a mark above [at], the one of the touch that went down last.
  void show(Offset at) {
    _markedThisTap = true;
    _add(at);
  }

  void _add(Offset at, {bool failed = false}) {
    if (_gone || !on()) return;
    _shown.add((id: _next++, at: at, failed: failed));
    notifyListeners();
  }

  /// Shows the mark of the last tap, unless that tap has one already:
  /// for a switch, a checkbox or a radio, which have no ink.
  void showTap() {
    final at = _lastTap;
    if (at == null || _markedThisTap) return;
    show(at);
  }

  /// Begins the work of the last tap, whose end [TapWork.done] marks
  /// there once more where it took longer than [slow].
  TapWork begin() {
    final at = _lastTap;
    if (at == null || _gone) return TapWork._none();
    return TapWork._(this, at);
  }

  void _down(Offset at) {
    _lastTap = at;
    _markedThisTap = false;
  }

  void _done(int id) {
    if (_gone) return;
    _shown.removeWhere((mark) => mark.id == id);
    notifyListeners();
  }

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }

  /// The marks of the [TapMarkLayer] above [context], if there is one.
  static TapMarks? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_TapMarkScope>()?.marks;

  /// Marks the tap that went to [context]'s switch, checkbox, radio or
  /// other control without ink, as the ink marks a button's.
  static void markTap(BuildContext context) {
    if (context.mounted) maybeOf(context)?.showTap();
  }

  /// Begins the work of the tap that went to [context] (see [begin]);
  /// without a layer it marks nothing.
  static TapWork work(BuildContext context) =>
      (context.mounted ? maybeOf(context)?.begin() : null) ?? TapWork._none();

  /// [work] as the tap on [context] began it: where it takes longer than
  /// [slow], its end shows a second mark, red where it throws or [ok]
  /// says no, by default where it ends as `false`. It ends as [work]
  /// does, error included.
  static Future<T> track<T>(
    BuildContext context,
    Future<T> work, {
    bool Function(T value)? ok,
  }) {
    final tap = TapMarks.work(context);
    unawaited(
      work.then(
        (value) => tap.done(failed: !(ok?.call(value) ?? value != false)),
        onError: (Object _) => tap.done(failed: true),
      ),
    );
    return work;
  }
}

/// The work a tap began (obf-1204): [done] shows a second mark where the
/// tap landed, once, where it took longer than [TapMarks.slow].
class TapWork {
  final TapMarks? _marks;
  final Offset? _at;
  Timer? _wait;
  var _slow = false;
  var _ended = false;

  TapWork._(TapMarks marks, Offset at) : _marks = marks, _at = at {
    _wait = Timer(TapMarks.slow, () => _slow = true);
  }

  TapWork._none() : _marks = null, _at = null;

  /// Ends the work, [failed] or not.
  void done({bool failed = false}) {
    if (_ended) return;
    _ended = true;
    _wait?.cancel();
    final (marks, at) = (_marks, _at);
    if (_slow && marks != null && at != null) marks._add(at, failed: failed);
  }
}

/// The ink of every button, its own splash as before, that calls [onTap]
/// with where the tap landed once the tap is confirmed: a tap, not a
/// press that became a scroll (obf-1143).
class TapMarkSplashFactory extends InteractiveInkFeatureFactory {
  final ValueChanged<Offset> onTap;

  const TapMarkSplashFactory(this.onTap);

  @override
  InteractiveInkFeature create({
    required MaterialInkController controller,
    required RenderBox referenceBox,
    required Offset position,
    required Color color,
    required TextDirection textDirection,
    bool containedInkWell = false,
    RectCallback? rectCallback,
    BorderRadius? borderRadius,
    ShapeBorder? customBorder,
    double? radius,
    VoidCallback? onRemoved,
  }) {
    void confirmed() {
      if (referenceBox.attached) onTap(referenceBox.localToGlobal(position));
    }

    // Material's own splash of the platform, as the theme picks it.
    if (defaultTargetPlatform == TargetPlatform.android && !kIsWeb) {
      return _MarkedSparkle(
        confirmed,
        controller: controller,
        referenceBox: referenceBox,
        position: position,
        color: color,
        textDirection: textDirection,
        containedInkWell: containedInkWell,
        rectCallback: rectCallback,
        borderRadius: borderRadius,
        customBorder: customBorder,
        radius: radius,
        onRemoved: onRemoved,
      );
    }
    return _MarkedRipple(
      confirmed,
      controller: controller,
      referenceBox: referenceBox,
      position: position,
      color: color,
      textDirection: textDirection,
      containedInkWell: containedInkWell,
      rectCallback: rectCallback,
      borderRadius: borderRadius,
      customBorder: customBorder,
      radius: radius,
      onRemoved: onRemoved,
    );
  }
}

class _MarkedSparkle extends InkSparkle {
  final VoidCallback confirmed;

  _MarkedSparkle(
    this.confirmed, {
    required super.controller,
    required super.referenceBox,
    required super.color,
    required super.position,
    required super.textDirection,
    required super.containedInkWell,
    super.rectCallback,
    super.borderRadius,
    super.customBorder,
    super.radius,
    super.onRemoved,
  });

  @override
  void confirm() {
    super.confirm();
    confirmed();
  }
}

class _MarkedRipple extends InkRipple {
  final VoidCallback confirmed;

  _MarkedRipple(
    this.confirmed, {
    required super.controller,
    required super.referenceBox,
    required super.color,
    required super.position,
    required super.textDirection,
    required super.containedInkWell,
    super.rectCallback,
    super.borderRadius,
    super.customBorder,
    super.radius,
    super.onRemoved,
  });

  @override
  void confirm() {
    super.confirm();
    confirmed();
  }
}

/// The [TapMarkSplashFactory] of a theme, for the buttons that do not
/// take a button theme's ink: the "+" ([TapMarked]).
class TapMarkTheme extends ThemeExtension<TapMarkTheme> {
  final TapMarkSplashFactory splash;

  const TapMarkTheme(this.splash);

  @override
  TapMarkTheme copyWith({TapMarkSplashFactory? splash}) =>
      TapMarkTheme(splash ?? this.splash);

  @override
  TapMarkTheme lerp(TapMarkTheme? other, double t) => this;
}

/// [child], a floating "+" or a fan's entry, with the ink that marks its
/// taps where the theme has it (obf-1143); as it is elsewhere.
class TapMarked extends StatelessWidget {
  final Widget child;

  const TapMarked({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final marks = theme.extension<TapMarkTheme>();
    if (marks == null) return child;
    return Theme(
      data: theme.copyWith(splashFactory: marks.splash),
      child: child,
    );
  }
}

/// [child], the whole app, with the "!" of each mark of [marks] drawn
/// over it, dialogs and fans included: 56 high above the finger, growing
/// and fading out over 0.9 s, silent; where the system removes animations
/// it stands still and goes after 0.9 s. It takes no touch and says
/// nothing to a screen reader. It notes where each touch lands, for the
/// marks of the controls without ink and of a tap's work (obf-1204).
class TapMarkLayer extends StatelessWidget {
  final TapMarks marks;
  final Widget child;

  const TapMarkLayer({super.key, required this.marks, required this.child});

  @override
  Widget build(BuildContext context) => _TapMarkScope(
    marks: marks,
    child: Stack(
      fit: StackFit.passthrough,
      children: [
        Listener(
          onPointerDown: (event) => marks._down(event.position),
          onPointerUp: (event) => marks._lastTap = event.position,
          child: child,
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: ListenableBuilder(
                listenable: marks,
                builder: (context, _) => Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (final mark in marks.shown)
                      _TapMarkView(
                        key: ValueKey(mark.id),
                        at: mark.at,
                        failed: mark.failed,
                        onDone: () => marks._done(mark.id),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _TapMarkScope extends InheritedWidget {
  final TapMarks marks;

  const _TapMarkScope({required this.marks, required super.child});

  @override
  bool updateShouldNotify(_TapMarkScope oldWidget) => marks != oldWidget.marks;
}

/// [onChanged] of a switch, a checkbox or a radio that also marks its tap
/// (obf-1204), as a button's ink does; null stays null, so a control that
/// is off shows none.
ValueChanged<T>? markedChange<T>(
  BuildContext context,
  ValueChanged<T>? onChanged,
) => onChanged == null
    ? null
    : (value) {
        TapMarks.markTap(context);
        onChanged(value);
      };

/// [onTap] of a control without ink that also marks its tap (obf-1204);
/// null stays null.
VoidCallback? markedTap(BuildContext context, VoidCallback? onTap) =>
    onTap == null
    ? null
    : () {
        TapMarks.markTap(context);
        onTap();
      };

class _TapMarkView extends StatefulWidget {
  final Offset at;

  /// Red: the work of the tap failed.
  final bool failed;
  final VoidCallback onDone;

  const _TapMarkView({
    super.key,
    required this.at,
    required this.failed,
    required this.onDone,
  });

  @override
  State<_TapMarkView> createState() => _TapMarkViewState();
}

class _TapMarkViewState extends State<_TapMarkView>
    with SingleTickerProviderStateMixin {
  /// How long a mark shows.
  static const _shows = Duration(milliseconds: 900);

  /// 0.9 s also where animations are removed: then it only stands.
  late final _controller =
      AnimationController(
        vsync: this,
        duration: _shows,
        animationBehavior: AnimationBehavior.preserve,
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) widget.onDone();
      });

  late final _fade = Tween(
    begin: 1.0,
    end: 0.0,
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeIn));

  late final _grow = Tween(
    begin: 0.6,
    end: 1.4,
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));

  @override
  void initState() {
    super.initState();
    // Runs also where nothing of it is drawn, to end the mark.
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const size = 56.0;
    // The layer covers the whole app from its top left: global is local.
    // Above a button of the top bar it stays on the screen.
    final at = widget.at;
    final screen = MediaQuery.sizeOf(context);
    final safe = MediaQuery.paddingOf(context);
    final left = math.min(
      math.max(0.0, at.dx - size / 2),
      math.max(0.0, screen.width - size),
    );
    final top = math.max(safe.top, at.dy - size * 1.6);
    final mark = Icon(
      Icons.priority_high,
      key: const ValueKey('tapMark'),
      size: size,
      color: widget.failed
          ? Theme.of(context).colorScheme.error
          : Colors.green.shade600,
    );
    return Positioned(
      left: left,
      // Above the finger, or the thumb covers it.
      top: top,
      child: MediaQuery.disableAnimationsOf(context)
          ? mark
          : FadeTransition(
              opacity: _fade,
              child: ScaleTransition(scale: _grow, child: mark),
            ),
    );
  }
}
