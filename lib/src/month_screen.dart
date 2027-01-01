import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'agenda_group.dart';
import 'agenda_screen.dart';
import 'app_lock.dart';
import 'appointments.dart';
import 'calendar_screen.dart';
import 'capture_choices.dart';
import 'dates.dart';
import 'l10n.dart';
import 'note_card.dart';
import 'note_editor_screen.dart';
import 'page_bar.dart';
import 'pictograms.dart';
import 'place_names.dart';
import 'routine_editor_screen.dart';
import 'schedule_text.dart';
import 'system_bars.dart';
import 'tick_saves.dart';

/// Opens the month calendar; returns once the user left it.
Future<void> openMonth(BuildContext context, Notes notes, Places places) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MonthScreen(notes: notes, places: places),
      ),
    );

/// The month calendar: a month's grid from the first day of the week
/// (obf-1376), each day marked when something lies on it, the Reminders,
/// the Routines due once a week or rarer ([Routines.monthMarks]) and the
/// appointments of the calendars the Agenda shows; under it the day
/// tapped, today at first, in the Agenda's form, with "+" for a new
/// Reminder on that day. Its bar leads to the Calendar page where this
/// Device has a calendar.
class MonthScreen extends StatefulWidget {
  final Notes notes;
  final Places places;

  const MonthScreen({super.key, required this.notes, required this.places});

  @override
  State<MonthScreen> createState() => _MonthScreenState();
}

class _MonthScreenState extends State<MonthScreen> with TicksAtOnce {
  late Day _today;
  late Day _picked;

  /// The first day of the month shown.
  late Day _month;
  Map<Day, List<AgendaRow>> _marks = const {};
  List<Appointment> _appointments = const [];
  Map<String, ReadCalendar> _calendars = const {};
  final _unfolded = <String>{};
  var _calendarReads = 0;

  Store get _store => widget.notes.store;

  @override
  void initState() {
    super.initState();
    _today = Day.today(_store.clock(), deviceWallClock);
    _picked = _today;
    _month = Day(_today.year, _today.month, 1);
    _read();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    unawaited(_readCalendar());
  }

  /// Reads the month's marks, with days as this Device shows them, what
  /// lies in a pause left out (obf-1378); where this Device hides what
  /// is checked, what is Done or skipped leaves as on the Agenda (#217).
  void _read() {
    final marks = Routines(_store)
        .monthMarks(_month.year, _month.month, deviceWallClock);
    if (!_store.agendaHidesChecked) {
      _marks = marks;
      return;
    }
    _marks = {
      for (final MapEntry(:key, :value) in marks.entries)
        if ([
              for (final row in value)
                if (row.done == null && row.skipped == null) row,
            ]
            case final rows when rows.isNotEmpty)
          key: rows,
    };
  }

  /// Reads the appointments of the month shown, a day either side, of
  /// the calendars picked to show on the Agenda; nothing is kept.
  Future<void> _readCalendar() async {
    final source = AppointmentScope.of(context);
    final read = ++_calendarReads;
    final picked = _store.agendaCalendarOn
        ? _store.agendaCalendars
        : const <String>{};
    var appointments = const <Appointment>[];
    var calendars = const <ReadCalendar>[];
    if (source.available && picked.isNotEmpty && await source.granted()) {
      final from = DateTime(_month.year, _month.month, 0);
      final until = DateTime(_month.year, _month.month + 1, 2);
      calendars = await source.calendars();
      appointments =
          await source.appointments(from.toUtc(), until.toUtc(), picked) ??
          const [];
    }
    if (!mounted || read != _calendarReads) return;
    setState(() {
      _appointments = [
        for (final appointment in appointments)
          if (picked.contains(appointment.calendarId)) appointment,
      ];
      _calendars = {for (final c in calendars) c.id: c};
    });
  }

  void _showMonth(int by) => setState(() {
    _month = Day(_month.year, _month.month + by, 1);
    _picked = _month.year == _today.year && _month.month == _today.month
        ? _today
        : _month;
    _read();
    unawaited(_readCalendar());
  });

  void _again() {
    if (!mounted) return;
    setState(_read);
  }

  Future<void> _add() async {
    await Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) => RoutineEditorScreen(
          notes: widget.notes,
          places: widget.places,
          initial: ScheduleChoice(Schedule(start: _picked)),
        ),
      ),
    );
    _again();
  }

  /// Checks [row] off or back on, at once, as the Agenda's box does.
  void _toggle(AgendaRow row) {
    final key = tickKey(routine: row.routine.id, occurrence: row.occurrence);
    final done = TickSaves.instance.waiting<bool>(key) ?? row.done != null;
    final routines = Routines(_store);
    tickAtOnce(key, !done, () {
      // Its Note may go to the trash with it (#211).
      done
          ? routines.unmarkDone(row.routine.id, row.occurrence)
          : routines.checkOff(row.routine.id, row.occurrence);
      _again();
    });
  }

  /// Opens [row]'s Note, its locked Area first as on the Agenda, which
  /// closes again after; one whose Note is gone opens its Routine.
  Future<void> _open(AgendaRow row) async {
    final note = row.note;
    final areaId = note == null ? null : AreaLocks(_store).lockedAreaOf(note);
    if (areaId != null) {
      final area = widget.places.areaById(areaId);
      final open = await openLockedArea(
        context,
        LockScope.of(context),
        areaId,
        area == null ? '' : areaName(context.t, area),
      );
      if (!open || !mounted) return;
    }
    if (note == null || note.isTrashed) {
      await openRoutine(context, widget.notes, widget.places, row.routine);
    } else {
      await openNote(context, widget.notes, widget.places, note);
    }
    if (!mounted) return;
    LockScope.of(context)?.closeAreas();
    _again();
  }

  Future<void> _openCalendar() async {
    await openCalendarPage(context, _store);
    if (!mounted) return;
    unawaited(_readCalendar());
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final locale = Localizations.localeOf(context).toString();
    final pieces = appointmentsOn(_picked, _appointments, deviceWallClock);
    final rows = _marks[_picked] ?? const <AgendaRow>[];
    return Scaffold(
      appBar: pageBar(
        context,
        title: t.monthCalendarTitle,
        actions: [
          if (hasCalendarPage(context))
            BarAction(
              key: const ValueKey('calendarPage'),
              label: t.calendarPageTitle,
              onPressed: _openCalendar,
              icon: Icons.event_note_outlined,
            ),
        ],
      ),
      body: ListView(
        padding: clearOfSystemBars(context, const EdgeInsets.only(bottom: 24)),
        children: [
          _MonthHeading(
            title: DateFormat.yMMMM(locale).format(_month.wall),
            onPrevious: () => _showMonth(-1),
            onNext: () => _showMonth(1),
          ),
          _Grid(
            month: _month,
            today: _today,
            picked: _picked,
            marked: (day) =>
                _marks.containsKey(day) ||
                appointmentsOn(day, _appointments, deviceWallClock).isNotEmpty,
            onPick: (day) => setState(() => _picked = day),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 12, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    t.agendaDay(_picked.wall),
                    key: const ValueKey('month-day-heading'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  key: const ValueKey('month-add'),
                  tooltip: t.newRoutineTooltip,
                  onPressed: _add,
                  icon: ActionIcon(Icon(Icons.add), t.newRoutineTooltip),
                ),
              ],
            ),
          ),
          if (rows.isEmpty && pieces.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                t.nothingPlanned,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ),
          // All day first, then by time, an Occurrence before an
          // appointment at the same time, as on the Agenda.
          for (final entry in _entries(rows, pieces))
            switch (entry) {
              (final row?, _) => _row(t, locale, row),
              (_, final piece?) => AgendaAppointmentRow(
                key: ValueKey('appointment-${piece.key}'),
                piece: piece,
                calendar: _calendars[piece.appointment.calendarId],
                time: pieceTime(t, locale, piece),
                unfolded: _unfolded.contains(piece.key),
                onTap: () => setState(
                  () => _unfolded.remove(piece.key)
                      ? null
                      : _unfolded.add(piece.key),
                ),
              ),
              _ => const SizedBox.shrink(),
            },
        ],
      ),
    );
  }

  /// The day's rows and appointments in the Agenda's order.
  static List<(AgendaRow?, AppointmentPiece?)> _entries(
    List<AgendaRow> rows,
    List<AppointmentPiece> pieces,
  ) {
    final entries = [
      for (final row in rows) (row, null, row.occurrence.time),
      for (final piece in pieces) (null, piece, piece.at),
    ];
    int rank((AgendaRow?, AppointmentPiece?, ClockTime?) e) =>
        e.$3 == null ? (e.$1 != null ? 0 : 1) : 2;
    final sorted = [...entries.indexed]
      ..sort((a, b) {
        final byRank = rank(a.$2).compareTo(rank(b.$2));
        if (byRank != 0) return byRank;
        final x = a.$2.$3;
        final y = b.$2.$3;
        if (x != null && y != null && x != y) return x.compareTo(y);
        return a.$1.compareTo(b.$1);
      });
    return [for (final (_, (row, piece, _)) in sorted) (row, piece)];
  }

  Widget _row(AppLocalizations t, String locale, AgendaRow row) {
    final masked = AreaLocks(_store).masks(row.routine);
    final note = row.note;
    final area = note == null ? null : placeNote(widget.places, note).area;
    final tapped = TickSaves.instance.waiting<bool>(
      tickKey(routine: row.routine.id, occurrence: row.occurrence),
    );
    final done = tapped ?? row.done != null;
    // A Session's box only shows Done: its picks make it (#208).
    final session = Sessions(_store).byId(row.routine.id);
    return AgendaGroup(
      key: ValueKey('month-row-${row.routine.id}@${row.occurrence.key}'),
      area: masked ? null : area,
      lead: AgendaBox(
        value: done,
        label: t.markDone,
        onChanged: session == null && _store.mayCheckOff(row.routine.id)
            ? (_) => _toggle(row)
            : null,
      ),
      time: occurrenceTime(t, locale, row.occurrence),
      title: masked
          ? maskedText(t, locale, row.routine, row.occurrence)
          : note == null
          ? t.noteGone
          : noteText(t, note),
      struck: tapped ?? (row.done != null || row.skipped != null),
      under: masked || session == null
          ? null
          : Text(t.sessionPicks(session.countOn(row.occurrence.day))),
      marks: [
        if (row.routine.isReminder)
          Icon(
            Icons.notifications_outlined,
            size: 18,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            semanticLabel: t.reminder,
          ),
      ],
      onTap: () => _open(row),
    );
  }
}

/// The month's name between the arrows to the month before and after.
class _MonthHeading extends StatelessWidget {
  final String title;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  const _MonthHeading({
    required this.title,
    required this.onPrevious,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        children: [
          IconButton(
            key: const ValueKey('month-previous'),
            tooltip: t.monthPrevious,
            onPressed: onPrevious,
            icon: ActionIcon(Icon(Icons.chevron_left), t.monthPrevious),
          ),
          Expanded(
            child: Text(
              title,
              key: const ValueKey('month-title'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          IconButton(
            key: const ValueKey('month-next'),
            tooltip: t.monthNext,
            onPressed: onNext,
            icon: ActionIcon(Icon(Icons.chevron_right), t.monthNext),
          ),
        ],
      ),
    );
  }
}

/// The days of [month] in weeks from the first day of the week
/// (obf-1376), under the weekdays' short names; today in a ring, the day
/// picked filled, a dot under a day [marked].
class _Grid extends StatelessWidget {
  final Day month;
  final Day today;
  final Day picked;
  final bool Function(Day day) marked;
  final ValueChanged<Day> onPick;

  const _Grid({
    required this.month,
    required this.today,
    required this.picked,
    required this.marked,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final locale = Localizations.localeOf(context).toString();
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final lead = (month.weekday - weekStartOf(context)) % 7;
    final length = month.daysUntil(Day(month.year, month.month + 1, 1));
    final weeks = ((lead + length) / 7).ceil();
    // A week from its first day, for their names.
    final first = month.addDays(-lead);
    Widget cell(Day day) {
      final isPicked = day == picked;
      final isToday = day == today;
      final mark = marked(day);
      return Semantics(
        button: true,
        selected: isPicked,
        label: mark
            ? t.monthDayPlanned(day.wall)
            : DateFormat.MMMMEEEEd(locale).format(day.wall),
        excludeSemantics: true,
        child: InkWell(
          key: ValueKey('month-day-$day'),
          customBorder: const CircleBorder(),
          onTap: () => onPick(day),
          child: SizedBox(
            height: 48,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isPicked ? scheme.primary : null,
                    border: isToday && !isPicked
                        ? Border.all(color: scheme.primary, width: 2)
                        : null,
                  ),
                  child: Text(
                    '${day.day}',
                    style: text.bodyLarge?.copyWith(
                      color: isPicked ? scheme.onPrimary : null,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Container(
                  key: mark ? ValueKey('month-mark-$day') : null,
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: mark ? scheme.primary : null,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: ExcludeSemantics(
                    child: Text(
                      DateFormat.E(locale).format(first.addDays(i).wall),
                      textAlign: TextAlign.center,
                      style: text.labelLarge?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          for (var w = 0; w < weeks; w++)
            Row(
              children: [
                for (var i = 0; i < 7; i++)
                  if (w * 7 + i - lead case final index
                      when index >= 0 && index < length)
                    Expanded(child: cell(month.addDays(index)))
                  else
                    const Expanded(child: SizedBox(height: 48)),
              ],
            ),
        ],
      ),
    );
  }
}
