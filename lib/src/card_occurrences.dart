import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'agenda_group.dart';
import 'l10n.dart';
import 'routine_editor_screen.dart';
import 'schedule_text.dart';
import 'tick_saves.dart';

/// What a Note's card knows of its Occurrences today (#215): [read] gives
/// them as [Routines.todayByNote] has them for the Note, read when the
/// card is, never while building; [routines] checks them off; [paused]
/// gives the line of each of its Routines paused now (obf-1378), "Back
/// on 11 Jan" or "Paused", by the Routine's id.
typedef NoteOccurrences = ({
  List<AgendaRow> Function() read,
  Routines routines,
  Map<String, String> Function() paused,
});

/// The line of each Routine paused now (obf-1378), "Back on 11 Jan" or
/// "Paused", by the id of the Note it shows under, then by its own id;
/// read once for all the cards of a list, nothing without a pause.
Map<String, Map<String, String>> pausedByNote(
  Routines routines,
  AppLocalizations t,
  String locale,
) {
  final pauses = routines.pauses;
  if (pauses.byRoutine.isEmpty) return const {};
  final now = routines.store.clock();
  final today = Day.today(now, deviceWallClock);
  final byNote = <String, Map<String, String>>{};
  for (final routine in routines.all()) {
    final pause = pauses.holding(routine, now, deviceWallClock);
    if (pause == null) continue;
    final note = routines.note(routine);
    if (note == null) continue;
    (byNote[note.id] ??= {})[routine.id] = pauseLine(t, locale, pause, today);
  }
  return byNote;
}

/// The boxes of a Note's card, in either view, for today's Occurrences of
/// its Routines and Reminders (#215): of each its first one today
/// neither Done nor skipped, else its last one, Done or skipped (#269)
/// and struck through. A box ticks it as
/// the Agenda row's does and opens nothing: it checks off and unchecks
/// again, a Session's only shows Done, and one Done from every Line
/// checked stays checked. Where this Device may not check it off, the box
/// only shows. Under them each of its Routines paused now says so with
/// its line (obf-1378), as it has no Occurrence to tick.
class CardOccurrences extends StatefulWidget {
  final String noteId;
  final NoteOccurrences occurrences;

  const CardOccurrences({
    super.key,
    required this.noteId,
    required this.occurrences,
  });

  @override
  State<CardOccurrences> createState() => _CardOccurrencesState();
}

class _CardOccurrencesState extends State<CardOccurrences> with TicksAtOnce {
  List<AgendaRow> _rows = const [];

  /// The line of each of its Routines paused now, by the Routine's id.
  Map<String, String> _paused = const {};

  /// Whether the box of each of [_rows] ticks, read with them.
  List<bool> _ticks = const [];

  @override
  void initState() {
    super.initState();
    _show(widget.occurrences.read());
    _paused = widget.occurrences.paused();
  }

  @override
  void didUpdateWidget(CardOccurrences old) {
    super.didUpdateWidget(old);
    // A check-off changes the Routine, not the Note, so this reads anew.
    _show(widget.occurrences.read());
    _paused = widget.occurrences.paused();
  }

  /// Whether the boxes of rows read once tick, kept with them: the rows
  /// a list read once for all its cards are checked once, however often
  /// a card shows them anew, as when it switches its view (obf-1069).
  static final _ticksOf = Expando<List<bool>>('card ticks');

  void _show(List<AgendaRow> rows) {
    _rows = rows;
    _ticks = _ticksOf[rows] ??= [for (final row in rows) _checks(row)];
  }

  /// Whether the box of [row] ticks: as on the Agenda, not a Session's,
  /// not one its Lines made Done, and only where this Device checks off.
  bool _checks(AgendaRow row) {
    final store = widget.occurrences.routines.store;
    final id = row.routine.id;
    if (!store.mayCheckOff(id) || Sessions(store).byId(id) != null) {
      return false;
    }
    final lines = Checklists(store)
        .forOccurrence((routineId: id, occurrence: row.occurrence));
    return !(lines != null && lines.count > 0 && lines.allChecked);
  }

  /// Whether [row] shows Done: as its tap left it while the save waits
  /// (#338), else as stored.
  bool _done(AgendaRow row) =>
      TickSaves.instance.waiting<bool>(_key(row)) ?? row.done != null;

  String _key(AgendaRow row) =>
      tickKey(routine: row.routine.id, occurrence: row.occurrence);

  /// Ticks [row] at once and saves it after the frame (#338).
  void _toggle(AgendaRow row) {
    final routines = widget.occurrences.routines;
    final done = _done(row);
    tickAtOnce(_key(row), !done, () {
      if (!done) {
        // Its Note may go to the trash with it (#211).
        routines.checkOff(row.routine.id, row.occurrence);
      } else {
        routines.unmarkDone(row.routine.id, row.occurrence);
      }
      if (!mounted) return;
      // Read anew, not from the list of cards, which still holds the old.
      final rows = routines.todayByNote(deviceWallClock)[widget.noteId];
      setState(() => _show(rows ?? const []));
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_rows.isEmpty && _paused.isEmpty) return const SizedBox.shrink();
    final t = context.t;
    final locale = Localizations.localeOf(context).toString();
    final text = Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, row) in _rows.indexed)
            if (_done(row) case final done)
              Row(
                key: ValueKey(
                  'card-occurrence-${row.routine.id}@${row.occurrence.key}',
                ),
                children: [
                  AgendaBox(
                    value: done,
                    label:
                        '${t.markDone}: '
                        '${occurrenceTime(t, locale, row.occurrence)}',
                    onChanged: _ticks[i] ? (_) => _toggle(row) : null,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      // A skipped one says so, struck as a Done one (#269).
                      !done && row.skipped != null
                          ? '${occurrenceTime(t, locale, row.occurrence)} · '
                                '${t.occurrenceSkipped}'
                          : occurrenceTime(t, locale, row.occurrence),
                      style: !done && row.skipped == null
                          ? text
                          : text?.copyWith(
                              decoration: TextDecoration.lineThrough,
                            ),
                    ),
                  ),
                ],
              ),
          // A paused Routine has no Occurrence to tick; its line says why
          // (obf-1378).
          for (final MapEntry(key: id, value: line) in _paused.entries)
            Row(
              key: ValueKey('card-paused-$id'),
              children: [
                const SizedBox(
                  width: 48,
                  child: Icon(Icons.pause_circle_outline, size: 20),
                ),
                const SizedBox(width: 4),
                Flexible(child: Text(line, style: text)),
              ],
            ),
        ],
      ),
    );
  }
}
