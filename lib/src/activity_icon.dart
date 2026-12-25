import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'area_deletion.dart';
import 'auto_sync.dart';
import 'import_run.dart';
import 'l10n.dart';
import 'mail_fetch.dart';
import 'running.dart';
import 'tap_mark.dart';
import 'trash_emptying.dart';

/// How wide the activity icon's tap target is. While it shows, a page's
/// bar without this much to spare puts its last button into ⋮.
const activityIconWidth = 24.0;

/// How wide the ring is.
const activityRingSize = 20.0;

/// How long the ring takes for one turn.
const activityTurn = Duration(seconds: 2);

/// The small ring at the very right end of a page's bar while a job runs
/// beside the app (obf-1326, UI laws "The activity icon"): a sync of this
/// Device (#225), an Import (obf-1061), an Area being deleted (obf-1093),
/// the trash being emptied (obf-1095) or the Mailbox being fetched
/// (obf-1323). It turns slowly in the accent, the same for every job, and
/// stands still as a full ring while the system's "remove animations"
/// setting is on. Idle it takes no room; nothing without the app's
/// [AutoSyncScope], [ImportJobsScope], [AreaDeletionsScope],
/// [TrashEmptyingScope] and [MailFetchScope]. A tap opens the page
/// Running (obf-1078), where the app has one; the screen reader reaches
/// it as a button named as that page. It hears of a sync from the app as
/// well, once.
class ActivityIcon extends StatelessWidget {
  const ActivityIcon({super.key});

  @override
  Widget build(BuildContext context) => ActivityBuilder(
    builder: (context, running) =>
        running ? const _Opens() : const SizedBox.shrink(),
  );
}

/// [builder] told whether a job runs beside the app, as the
/// [ActivityIcon] shows it, again each time that changes; never running
/// without the app's scopes.
class ActivityBuilder extends StatelessWidget {
  final Widget Function(BuildContext context, bool running) builder;

  const ActivityBuilder({super.key, required this.builder});

  @override
  Widget build(BuildContext context) {
    final syncing = AutoSyncScope.of(context)?.syncing;
    final importing = ImportJobsScope.of(context)?.running;
    final deleting = AreaDeletionsScope.of(context);
    final emptying = TrashEmptyingScope.of(context);
    final fetching = MailFetchScope.of(context);
    if (syncing == null &&
        importing == null &&
        deleting == null &&
        emptying == null &&
        fetching == null) {
      return builder(context, false);
    }
    return ListenableBuilder(
      listenable: Listenable.merge([
        ?syncing,
        ?importing,
        ?deleting,
        ?emptying,
        ?fetching,
      ]),
      builder: (context, _) => builder(
        context,
        (syncing?.value ?? false) ||
            importing?.value != null ||
            (deleting?.running ?? false) ||
            (emptying?.running ?? false) ||
            (fetching?.running ?? false),
      ),
    );
  }
}

/// The ring in its tap target, opening the page Running where the app
/// has one.
class _Opens extends StatelessWidget {
  const _Opens();

  @override
  Widget build(BuildContext context) {
    final opens = RunningScope.of(context) != null;
    return Semantics(
      button: true,
      label: context.t.jobsTitle,
      child: GestureDetector(
        key: const Key('activityIcon'),
        behavior: HitTestBehavior.opaque,
        onTap: opens ? markedTap(context, () => openRunning(context)) : null,
        child: const SizedBox(
          width: activityIconWidth,
          height: kMinInteractiveDimension,
          child: Center(
            child: SizedBox.square(dimension: activityRingSize, child: _Ring()),
          ),
        ),
      ),
    );
  }
}

class _Ring extends StatefulWidget {
  const _Ring();

  @override
  State<_Ring> createState() => _RingState();
}

class _RingState extends State<_Ring> with SingleTickerProviderStateMixin {
  late final _turning = AnimationController(
    vsync: this,
    duration: activityTurn,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _turning.stop();
    } else if (!_turning.isAnimating) {
      _turning.repeat();
    }
  }

  @override
  void dispose() {
    _turning.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    if (MediaQuery.disableAnimationsOf(context)) {
      return CustomPaint(
        key: const Key('activityStill'),
        painter: _RingPainter(accent, sweep: 2 * math.pi),
      );
    }
    return RotationTransition(
      key: const Key('activityMoving'),
      turns: _turning,
      child: CustomPaint(painter: _RingPainter(accent, sweep: 1.5 * math.pi)),
    );
  }
}

/// Three quarters of a ring while it turns, the whole ring standing
/// still.
class _RingPainter extends CustomPainter {
  final Color color;
  final double sweep;

  const _RingPainter(this.color, {required this.sweep});

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 2.5;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    final ring = (Offset.zero & size).deflate(stroke / 2);
    canvas.drawArc(ring, -math.pi / 2, sweep, false, paint);
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      color != oldDelegate.color || sweep != oldDelegate.sweep;
}
