import 'package:material_ui/material_ui.dart';

import 'running.dart';
import 'tap_mark.dart';

/// How thick the line is.
const syncLineHeight = 3.0;

/// How long the line takes from one side to the other.
const syncLineSweep = Duration(milliseconds: 900);

/// A short stretch in the accent moving back and forth, 3 px across the
/// room it is given, the whole width standing still while the system's
/// "remove animations" setting is on: work shown where it happens, a
/// voice recording being transcribed on the quick note (obf-1082); the
/// bar shows its activity icon instead (obf-1326). A tap on it, or a
/// little above or below it, opens the page Running (obf-1078).
class SweepLine extends StatelessWidget {
  const SweepLine({super.key});

  @override
  Widget build(BuildContext context) => const _OpensRunning(
    top: 6,
    bottom: 6,
    child: ExcludeSemantics(
      child: SizedBox(
        height: syncLineHeight,
        width: double.infinity,
        child: _Sweep(),
      ),
    ),
  );
}

/// [child] with room [top] above and [bottom] below it in which a tap
/// opens the page Running (obf-1078), where the app has one; the room
/// stays without it, so the line sits where it does either way.
class _OpensRunning extends StatelessWidget {
  final double top;
  final double bottom;
  final Widget child;

  const _OpensRunning({
    required this.top,
    required this.bottom,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final padded = Padding(
      padding: EdgeInsets.only(top: top, bottom: bottom),
      child: child,
    );
    if (RunningScope.of(context) == null) return padded;
    return GestureDetector(
      key: const Key('syncLineTap'),
      behavior: HitTestBehavior.opaque,
      // Out of the screen reader's way, which reaches it through ⋮.
      excludeFromSemantics: true,
      onTap: markedTap(context, () => openRunning(context)),
      child: padded,
    );
  }
}

class _Sweep extends StatefulWidget {
  const _Sweep();

  @override
  State<_Sweep> createState() => _SweepState();
}

class _SweepState extends State<_Sweep> with SingleTickerProviderStateMixin {
  late final _moving = AnimationController(
    vsync: this,
    duration: syncLineSweep,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _moving.stop();
    } else if (!_moving.isAnimating) {
      _moving.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _moving.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    if (MediaQuery.disableAnimationsOf(context)) {
      return ColoredBox(key: const Key('syncLineStill'), color: accent);
    }
    return AnimatedBuilder(
      animation: _moving,
      builder: (context, _) => Align(
        alignment: Alignment(
          Curves.easeInOut.transform(_moving.value) * 2 - 1,
          0,
        ),
        child: FractionallySizedBox(
          key: const Key('syncLineMoving'),
          widthFactor: 0.25,
          heightFactor: 1,
          child: ColoredBox(color: accent),
        ),
      ),
    );
  }
}
