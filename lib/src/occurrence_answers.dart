import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'alarm_sync.dart';
import 'announcements.dart';
import 'l10n.dart';
import 'pictograms.dart';
import 'routine_editor_screen.dart';
import 'snooze_choices.dart';

/// Snooze and Not today wherever the app answers an Occurrence (#269):
/// the Agenda row's ⋮ and the Note editor's Due line, as the
/// notification does.
enum OccurrenceAnswer {
  // Snooze's first, second and third choice, named as Normal waits;
  // how long each waits is the Device's SnoozeLevel's (obf-1339).
  snooze10(0),
  snooze30(1),
  snooze60(2),
  skip(null),
  tomorrow(null);

  /// Which of Snooze's three choices it is; null for Not today's.
  final int? choice;

  const OccurrenceAnswer(this.choice);

  /// How long a snooze waits at [level]; null for Not today's choices.
  int? minutesAt(SnoozeLevel level) => switch (choice) {
    final int at => level.minutes[at],
    null => null,
  };
}

/// Hands the app's [AlarmSync] to the pages that answer an Occurrence,
/// so a snooze made there is armed at once.
class AlarmSyncScope extends InheritedWidget {
  final AlarmSync alarms;

  const AlarmSyncScope({super.key, required this.alarms, required super.child});

  /// The app's [AlarmSync], if there is an app; read once, so it does
  /// not listen.
  static AlarmSync? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AlarmSyncScope>()?.alarms;

  @override
  bool updateShouldNotify(AlarmSyncScope oldWidget) =>
      alarms != oldWidget.alarms;
}

/// What can be answered for [occurrence] of [routine] now, read when its
/// menu opens: Snooze while it is due, started and not yet Missed, as a
/// snooze rings from now on; Not today where this Device may check it
/// off and it is neither Done nor skipped, Tomorrow only for an
/// Occurrence of today or later.
({bool snooze, bool notToday, bool tomorrow}) occurrenceAnswers(
  Store store,
  Routine routine,
  Occurrence occurrence,
) {
  final open =
      routine.doneAt(occurrence) == null &&
      routine.skippedAt(occurrence) == null;
  final now = store.clock();
  final snooze =
      open &&
      openOccurrences(
        routines: [routine],
        now: now,
        wallClock: deviceWallClock,
        allDayFrom: store.allDayFrom,
        quietDays: store.quietDays,
        pauses: Routines(store).pauses,
      ).any((o) => !o.missed && o.occurrence == occurrence);
  final notToday = open && store.mayCheckOff(routine.id);
  return (
    snooze: snooze,
    notToday: notToday,
    tomorrow: notToday && !(occurrence.day < Day.today(now, deviceWallClock)),
  );
}

/// The menu entries of Snooze, with the snooze choices, and of Not
/// today, with Skip and Tomorrow, each under its heading, as many as
/// [snooze], [notToday] and [tomorrow] allow.
List<PopupMenuEntry<T>> occurrenceAnswerItems<T>(
  AppLocalizations t,
  T Function(OccurrenceAnswer answer) value, {
  SnoozeLevel level = SnoozeLevel.normal,
  required bool snooze,
  required bool notToday,
  required bool tomorrow,
}) {
  PopupMenuItem<T> item(OccurrenceAnswer answer, String label) => PopupMenuItem(
    key: ValueKey('answer-${answer.name}'),
    value: value(answer),
    child: ActionWords(switch (answer) {
      OccurrenceAnswer.skip => Icons.remove_circle_outline,
      OccurrenceAnswer.tomorrow => Icons.arrow_forward,
      _ => Icons.snooze,
    }, Text(label)),
  );
  return [
    if (snooze) ...[
      PopupMenuItem(enabled: false, child: Text(t.snooze)),
      for (final (answer, minutes) in [
        (OccurrenceAnswer.snooze10, level.minutes[0]),
        (OccurrenceAnswer.snooze30, level.minutes[1]),
        (OccurrenceAnswer.snooze60, level.minutes[2]),
      ])
        item(answer, snoozeLabel(t, minutes)),
    ],
    if (snooze && notToday) const PopupMenuDivider(),
    if (notToday) ...[
      PopupMenuItem(enabled: false, child: Text(t.notToday)),
      item(OccurrenceAnswer.skip, t.skip),
      if (tomorrow) item(OccurrenceAnswer.tomorrow, t.notTodayTomorrow),
    ],
  ];
}

/// Answers [occurrence] of the Routine [routineId] with [answer]: a
/// snooze rings again then, armed at once through [alarms]; Skip and
/// Tomorrow go at once and offer at the top to undo them, which takes
/// the skip back (#268).
void answerOccurrence(
  BuildContext context,
  Routines routines,
  AlarmSync? alarms,
  String routineId,
  Occurrence occurrence,
  OccurrenceAnswer answer,
) {
  final store = routines.store;
  if (answer.minutesAt(store.snoozeLevel) case final minutes?) {
    final until = store.clock().add(Duration(minutes: minutes));
    if (alarms != null) {
      alarms.snooze(routineId, occurrence, until);
    } else {
      Alarms(store).applySnooze(routineId, occurrence.key, until);
    }
    return;
  }
  final tomorrow = answer == OccurrenceAnswer.tomorrow;
  if (tomorrow) {
    routines.tomorrow(routineId, occurrence);
  } else {
    routines.skip(routineId, occurrence);
  }
  final t = context.t;
  AnnouncementsScope.of(context)
      ?.offerUndo(tomorrow ? t.undoTomorrow : t.undoSkipped, () {
        // A sync or another answer may have got there first.
        final routine = routines.byId(routineId);
        if (routine == null || routine.skippedAt(occurrence) == null) return;
        if (!store.mayCheckOff(routineId)) return;
        routines.unskip(routineId, occurrence);
      });
}

/// A button of the Note editor's Due line (#269), Snooze or Not today,
/// whose tap opens its choices where the finger is, as its notification
/// replaces its buttons with them.
class AnswerButton extends StatefulWidget {
  final IconData icon;
  final String label;

  /// The choices it opens, as [occurrenceAnswerItems] makes them.
  final List<PopupMenuEntry<OccurrenceAnswer>> Function() items;
  final ValueChanged<OccurrenceAnswer> onAnswer;

  const AnswerButton({
    super.key,
    required this.icon,
    required this.label,
    required this.items,
    required this.onAnswer,
  });

  @override
  State<AnswerButton> createState() => _AnswerButtonState();
}

class _AnswerButtonState extends State<AnswerButton> {
  /// Where the finger last went down on the button.
  Offset? _finger;

  Future<void> _open() async {
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    final box = context.findRenderObject() as RenderBox?;
    if (overlay == null || box == null) return;
    // Opened without a finger, as by a screen reader: at the button.
    final at = _finger ?? box.localToGlobal(box.size.center(Offset.zero));
    _finger = null;
    final picked = await showMenu<OccurrenceAnswer>(
      context: context,
      position: RelativeRect.fromRect(
        overlay.globalToLocal(at) & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: widget.items(),
    );
    if (!mounted || picked == null) return;
    widget.onAnswer(picked);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (event) => _finger = event.position,
    child: OutlinedButton(
      onPressed: _open,
      child: ActionWords(widget.icon, Text(widget.label)),
    ),
  );
}
