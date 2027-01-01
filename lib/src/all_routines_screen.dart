import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'app_lock.dart';
import 'area_look.dart';
import 'browser.dart';
import 'calendar_platform.dart';
import 'l10n.dart';
import 'look.dart';
import 'note_card.dart';
import 'note_editor_screen.dart';
import 'page_bar.dart';
import 'pictograms.dart';
import 'routine_editor_screen.dart';
import 'schedule_text.dart';
import 'system_bars.dart';

/// Opens the list of all Routines and Reminders; returns once the user
/// left it.
Future<void> openAllRoutines(
  BuildContext context,
  Notes notes,
  Places places,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => AllRoutinesScreen(notes: notes, places: places),
  ),
);

/// Every Routine and Reminder in alphabetical order of its name, also
/// those beyond the Agenda's week; a tap opens its editor. New Routine or
/// Reminder and New Session open the editor of a new one whose Note is
/// made from the text typed there. Export hands
/// one calendar file of all of them to the app the user chooses. Those
/// of closed locked Areas stay out, of the file too. Each card carries
/// its Area's colour and icon, as on the Agenda. Those whose schedule a
/// newer version of the app saved follow, saying so, a tap opening their
/// Note (ADR 0034); they are in no file. One whose Note is in the trash
/// or deleted says so, so it is easy to find and delete (#262). A paused
/// Routine says so under its schedule (obf-1378): "Back on 11 Jan" or
/// "Paused".
class AllRoutinesScreen extends StatefulWidget {
  final Notes notes;
  final Places places;

  const AllRoutinesScreen({
    super.key,
    required this.notes,
    required this.places,
  });

  @override
  State<AllRoutinesScreen> createState() => _AllRoutinesScreenState();
}

class _AllRoutinesScreenState extends State<AllRoutinesScreen>
    with ReloadsOnLogChange {
  late final _routines = Routines(widget.notes.store);

  /// A Routine deleted or brought back elsewhere, as by the undo at the
  /// top (#268), shows at once.
  @override
  Store get log => widget.notes.store;

  @override
  void reloadLog() => setState(_load);

  /// Each with the name it shows, its Note's Area and, when its Note is
  /// in the trash or deleted, the line saying so, read once per change.
  List<(Routine, String, Area?, String?)>? _rows;

  /// Those whose schedule a newer version of the app saved, with the
  /// name and Area of their Note, which a tap opens.
  List<(NewerRoutine, Note, String, Area?)> _newer = const [];

  /// The line of each paused Routine (obf-1378), by its id, read with
  /// [_rows].
  Map<String, String> _paused = const {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The names need the localisations, which initState cannot read.
    if (_rows == null) _load();
  }

  void _load() {
    final t = context.t;
    final lock = LockScope.of(context);
    final shown = {
      for (final r in _routines.all())
        if (!(lock?.hidesRoutine(r) ?? false))
          r: switch (_routines.note(r)) {
            null => (t.noteGone, null, t.noteDeleted),
            final note => (
              noteText(t, note),
              placeNote(widget.places, note).area,
              note.isTrashed ? t.noteInTrash : null,
            ),
          },
    };
    _rows = [
      for (final r in routinesByName(shown.keys, (r) => shown[r]?.$1 ?? ''))
        (r, shown[r]?.$1 ?? '', shown[r]?.$2, shown[r]?.$3),
    ];
    // The pauses read once for the list, at one now.
    final pauses = _routines.pauses;
    final now = widget.notes.store.clock();
    final today = Day.today(now, deviceWallClock);
    final locale = Localizations.localeOf(context).toString();
    _paused = {
      if (pauses.byRoutine.isNotEmpty)
        for (final r in shown.keys)
          if (pauses.holding(r, now, deviceWallClock) case final pause?)
            r.id: pauseLine(t, locale, pause, today),
    };
    _newer = [
      for (final r in _routines.newer())
        if (_routines.noteOfNewer(r) case final note?
            when !(lock?.hides(note) ?? false))
          (r, note, noteText(t, note), placeNote(widget.places, note).area),
    ];
  }

  Future<void> _openNote(Note note) async {
    await openNote(context, widget.notes, widget.places, note);
    if (!mounted) return;
    setState(_load);
  }

  Future<void> _open(Routine routine) async {
    await openRoutine(context, widget.notes, widget.places, routine);
    if (!mounted) return;
    setState(_load);
  }

  Future<void> _newRoutine() async {
    await newRoutine(context, widget.notes, widget.places);
    if (!mounted) return;
    setState(_load);
  }

  Future<void> _newSession() async {
    await newSession(context, widget.notes, widget.places);
    if (!mounted) return;
    setState(_load);
  }

  Future<void> _export(List<(Routine, String, Area?, String?)> rows) =>
      shareRoutinesFile(context, _routines, [
        for (final (routine, _, _, _) in rows) routine,
      ]);

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final locale = Localizations.localeOf(context).toString();
    final rows = _rows ?? const <(Routine, String, Area?, String?)>[];
    return Scaffold(
      appBar: pageBar(
        context,
        title: t.allRoutinesTitle,
        actions: [
          // Here, not on the Agenda's bar, which has no room for them on
          // a phone (obf-1185).
          IconButton(
            key: const ValueKey('new-routine'),
            tooltip: t.newRoutineTooltip,
            onPressed: _newRoutine,
            icon: ActionIcon(Icon(Icons.add_alarm), t.newRoutineTooltip),
          ),
          // Sessions are made only in Advanced (#197).
          if (widget.notes.store.advanced)
            IconButton(
              key: const ValueKey('new-session'),
              tooltip: t.newSession,
              onPressed: _newSession,
              icon: ActionIcon(Icon(Icons.fitness_center), t.newSession),
            ),
          if (CalendarScope.of(context).available)
            IconButton(
              key: const ValueKey('export'),
              tooltip: t.exportCalendarFile,
              onPressed: rows.isEmpty ? null : () => _export(rows),
              icon: ActionIcon(
                Icon(Icons.file_upload_outlined),
                t.exportCalendarFile,
              ),
            ),
        ],
      ),
      body: ListView(
        padding: clearOfSystemBars(context, const EdgeInsets.only(bottom: 16)),
        children: [
          if (rows.isEmpty && _newer.isEmpty)
            BrowserEmpty(text: t.allRoutinesEmpty)
          else ...[
            for (final (routine, name, area, mark) in rows)
              _RoutineCard(
                key: ValueKey('routine-${routine.id}'),
                icon: routine.isReminder
                    ? Icons.notifications_outlined
                    : Icons.repeat,
                name: name,
                area: area,
                schedule: scheduleText(t, locale, routine.schedule),
                paused: _paused[routine.id],
                mark: mark,
                onTap: () => _open(routine),
              ),
            for (final (routine, note, name, area) in _newer)
              _RoutineCard(
                key: ValueKey('routine-${routine.id}'),
                icon: Icons.update,
                name: name,
                area: area,
                schedule: t.newerVersionNeeded,
                onTap: () => _openNote(note),
              ),
          ],
        ],
      ),
    );
  }
}

/// One Routine or Reminder as an embossed card: its kind, its name, its
/// schedule, and its Area's colour down the side and its icon, as the
/// Agenda's rows show them, under the schedule [paused] while it is
/// paused (obf-1378), and [mark] in the error colour when its Note is in
/// the trash or deleted.
class _RoutineCard extends StatelessWidget {
  /// Its kind: a Routine's, a Reminder's, or one a newer version saved.
  final IconData icon;
  final String name;
  final Area? area;
  final String schedule;

  /// Its line while paused, "Back on 11 Jan" or "Paused"; null while it
  /// runs.
  final String? paused;
  final String? mark;
  final VoidCallback onTap;

  const _RoutineCard({
    super.key,
    required this.icon,
    required this.name,
    required this.area,
    required this.schedule,
    this.paused,
    this.mark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colour = areaColour(area?.colour, Theme.of(context).brightness);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Embossed(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          // The row's ink shows on the card, not under it.
          child: Material(
            type: MaterialType.transparency,
            child: Container(
              decoration: colour == null
                  ? null
                  : BoxDecoration(
                      border: Border(left: BorderSide(color: colour, width: 6)),
                    ),
              child: ListTile(
                leading: Icon(icon),
                title: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: switch ((paused, mark)) {
                  (null, null) => Text(schedule),
                  _ => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(schedule),
                      if (paused case final paused?) Text(paused),
                      if (mark case final mark?)
                        Text(
                          mark,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                    ],
                  ),
                },
                isThreeLine: paused != null || mark != null,
                trailing: switch (areaIconData(area?.icon)) {
                  final icon? => Icon(icon, size: 20, color: colour),
                  null => null,
                },
                onTap: onTap,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
