import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';

import 'alarm_platform.dart';
import 'announcements.dart';
import 'calendar_platform.dart';
import 'capture_choices.dart';
import 'heads_up_text.dart';
import 'iphone_words.dart';
import 'l10n.dart';
import 'leave_saves.dart';
import 'look.dart';
import 'note_card.dart';
import 'note_editor_screen.dart';
import 'occurrence_answers.dart';
import 'page_bar.dart';
import 'pictograms.dart';
import 'ring_sounds.dart';
import 'routine_history_screen.dart';
import 'schedule_sentence_field.dart';
import 'schedule_text.dart';
import 'session_editor.dart';
import 'spotlight.dart';
import 'system_bars.dart';

/// The Device's wall clock: what its own clock shows for an instant.
DateTime deviceWallClock(DateTime utc) => utc.toLocal();

/// Spawns [spawn] from [note]: a Routine, Reminder or Session through its
/// editor, a Frog at once, which needs nothing more; true when one was
/// made.
Future<bool> spawnFromNote(
  BuildContext context,
  Notes notes,
  Places places,
  Note note, {
  required Spawn spawn,
}) async {
  if (spawn == Spawn.frog) {
    Frogs(notes.store).spawn(note.id);
    return true;
  }
  return _push(
    context,
    RoutineEditorScreen(
      notes: notes,
      places: places,
      noteId: note.id,
      reminder: spawn == Spawn.remind,
      // Only a plain Note becomes a Session (ADR 0039): a Session Note's
      // new Routine runs it as it is, and one of another kind runs plain.
      session:
          spawn == Spawn.session &&
          NoteKinds(notes.store).of(note.id) == NoteKind.plain,
    ),
  );
}

/// Opens the editor of a new Routine, Reminder or Session ([spawn]) for
/// the Note being captured, [draft], which is not written yet (#113):
/// Save, or leaving with a change that can be saved (#275), hands back
/// what was set up, for Capture to write with the Note; null when it was
/// left unchanged or discarded.
Future<ScheduleChoice?> chooseSchedule(
  BuildContext context,
  Notes notes,
  Places places,
  CaptureDraft draft, {
  required Spawn spawn,
}) => Navigator.of(context).push(
  MaterialPageRoute<ScheduleChoice>(
    builder: (_) => RoutineEditorScreen(
      notes: notes,
      places: places,
      capture: draft,
      reminder: spawn == Spawn.remind,
      session: spawn == Spawn.session,
    ),
  ),
);

/// Opens the editor for a new Routine whose Note is made behind the
/// scenes; true when one was made.
Future<bool> newRoutine(BuildContext context, Notes notes, Places places) =>
    _push(context, RoutineEditorScreen(notes: notes, places: places));

/// Opens the editor for a new Reminder whose Note is made behind the
/// scenes from the text typed there, as the Dashboard's Reminder does
/// (obf-1277); true when one was made.
Future<bool> newReminder(BuildContext context, Notes notes, Places places) =>
    _push(
      context,
      RoutineEditorScreen(notes: notes, places: places, reminder: true),
    );

/// Opens the editor for a new Session whose Note is made behind the
/// scenes from the text typed there; true when one was made.
Future<bool> newSession(BuildContext context, Notes notes, Places places) =>
    _push(
      context,
      RoutineEditorScreen(notes: notes, places: places, session: true),
    );

/// Opens the editor of [routine]; true when it changed or went.
Future<bool> openRoutine(
  BuildContext context,
  Notes notes,
  Places places,
  Routine routine,
) => _push(
  context,
  RoutineEditorScreen(notes: notes, places: places, routineId: routine.id),
);

Future<bool> _push(BuildContext context, Widget screen) async =>
    await Navigator.of(context)
        .push(MaterialPageRoute<bool>(builder: (_) => screen)) ??
    false;

/// Makes or changes a Routine or Reminder: the Note it comes from (or a
/// text for a new Note), and its schedule in a simple editor (once, every
/// N days, weeks, months or years, chosen weekdays, every N months on a
/// day or on the Nth or last weekday, each with an end: never, on a day
/// or after a number of times) or as an RRULE in the advanced mode, with
/// its times of day. The next Occurrences show while
/// it is edited. A folded Ring section (obf-1256) sets the sound every
/// Device rings it with, this Device's own or one shipped with the app,
/// and Listen plays it where the platform can. A sound of one's own
/// (obf-1258), a file picked or a recording made under 30 seconds, is one
/// more choice where the platform makes one; one refused says why, and in
/// a Shared Area one says that everyone there hears it. In Advanced
/// (obf-1257) it also sets how often it rings again when ignored, its
/// own Re-nag
/// interval or this Device's default from Settings, and its Escalation,
/// the full-screen alarm after a number of ignored Re-nags (3 when first
/// turned on); in Simple both stay as they are and still ring. A Ring a
/// newer version saved says so in place of its choices and is kept as it
/// is. Above it the Heads-ups (obf-1046) list this person's own
/// warnings ahead of each Occurrence, each removable, and add one from a
/// menu at the finger; an all-day schedule offers and keeps whole days
/// only. A Member who may not change the Routine sees the rest without
/// editing it, may still listen to its sound, and sets only the
/// Heads-ups, which Save then writes alone.
/// Save writes the Routine, and so does leaving by Back with
/// a change that can be saved (#275); one that can't, no text, no
/// weekday or a changed schedule that never happens, asks once whether
/// to discard it. A saved Routine's history
/// opens from the top bar, and its calendar button adds it, as saved,
/// to the calendar or shares it as a calendar file.
///
/// A new Session (#104) has its pool, count, weekdays' counts and rule on
/// top of the schedule ([SessionFields]); Save says under each field what
/// to fix there. A Routine of a Session Note only says when it runs it:
/// the setup lies on the Note, on its page (#191).
class RoutineEditorScreen extends StatefulWidget {
  /// The Re-nag intervals offered, in minutes.
  static const renagChoices = [5, 10, 15, 30, 60];

  final Notes notes;
  final Places places;

  /// The Routine edited; null for a new one.
  final String? routineId;

  /// The Note a new Routine is spawned from; null to make its Note from
  /// the text typed here.
  final String? noteId;

  /// A new one starts as a Reminder: once, at the next full hour. A new
  /// Reminder, this or a new Routine set to Once, offers the chips In 1 h,
  /// Tonight, Tomorrow and In a week under its schedule's sentence (#271).
  final bool reminder;

  /// A new one is a Session, spawned from [noteId] or [capture], or with
  /// its Note made from the text typed here.
  final bool session;

  /// The Note being captured, not written yet, that a new one is for
  /// (#113): Save pops it as a [ScheduleChoice] instead of writing it.
  final CaptureDraft? capture;

  /// What a new one starts as, in place of every day at 08:00: the
  /// schedule a Session's form holds (#161).
  final ScheduleChoice? initial;

  /// The page's title in place of the kind's.
  final String? title;

  const RoutineEditorScreen({
    super.key,
    required this.notes,
    required this.places,
    this.routineId,
    this.noteId,
    this.reminder = false,
    this.session = false,
    this.capture,
    this.initial,
    this.title,
  });

  @override
  State<RoutineEditorScreen> createState() => _RoutineEditorScreenState();
}

class _RoutineEditorScreenState extends State<RoutineEditorScreen> {
  /// How many coming Occurrences the editor shows.
  static const _preview = 3;

  /// The numbers of ignored Re-nags offered before Escalation.
  static const _escalationChoices = [1, 2, 3, 5, 10];

  late final _routines = Routines(widget.notes.store);
  final _text = TextEditingController();
  final _rule = TextEditingController();
  late final Day _today;
  Routine? _routine;
  Note? _note;

  /// The setup of a new Session.
  SessionDraft? _draft;

  bool _advanced = false;
  RepeatKind _kind = RepeatKind.every;
  int _every = 1;
  RepeatUnit _unit = RepeatUnit.days;
  Set<int> _weekdays = {};

  /// N in every N months, for the month kinds.
  int _months = 1;

  /// The day of the month; the start's until one is chosen.
  int? _monthDay;

  /// 1 to 4 or -1 for the last, and the weekday; the start's position in
  /// its month until they are chosen.
  int? _ordinal;
  int? _nthWeekday;

  RepeatEnd _end = RepeatEnd.never;

  /// The end day and number, kept while another end is chosen.
  Day? _until;
  int _count = 10;
  late Day _start;
  List<ClockTime> _times = [];

  /// The Routine's own Re-nag interval; null for the Device's default.
  Duration? _renag;
  late final _deviceRenag = widget.notes.store.renagInterval;

  /// After how many ignored Re-nags it escalates; null when it does not.
  int? _escalation;

  /// The shipped sound it rings with (obf-1256); null for each Device's
  /// own.
  String? _sound;

  /// Whether its Ring was saved by a newer version: shown so, never
  /// written.
  bool _ringNewer = false;

  /// The sound of one's own the Ring offers (obf-1258): the one the
  /// Routine rings with, or one picked or recorded here that Save
  /// stores; null for none.
  _OwnShown? _own;

  /// Whether [_own] is the sound chosen, in place of [_sound].
  bool _ownChosen = false;

  /// How many sounds of one's own were made here, to tell two apart.
  int _ownMade = 0;

  /// Why the last sound picked or recorded was not taken; null when it
  /// was, or none was.
  String Function(AppLocalizations t)? _ownRefused;

  /// Whether a sound picked or recorded is being converted, or the
  /// microphone asked for.
  bool _ownWorking = false;

  /// The seconds the recording of a sound of one's own runs, while it
  /// does; null while none does.
  int? _recordedSeconds;

  /// Counts the recording's seconds, and stops it at [_recordLimit].
  Timer? _recordTick;
  Timer? _recordStop;

  /// The platform recording, to drop the recording should the page go.
  AlarmPlatform? _recordingOn;

  /// A recording stops by itself here, under the 30 seconds a sound of
  /// one's own must stay under (obf-1258).
  static const _recordLimit = Duration(milliseconds: 29500);

  /// Whether the Routine lies in a Shared Area, whose people all hear a
  /// sound of one's own (obf-1258).
  bool _shared = false;

  /// This person's own Heads-ups (obf-1046), minutes before the start, as
  /// set here; an all-day schedule keeps only the whole days of them
  /// ([_keptHeadsUps]), the others stay should times come back.
  List<int> _headsUps = const [];

  /// A Routine in a Shared Area that only a Manager may change: shown,
  /// not edited (ADR 0013).
  late final bool _locked =
      widget.routineId != null &&
      !widget.notes.store.mayChangeRoutine(widget.routineId ?? '');

  /// What is edited now, or null while the advanced rule is no rule.
  Schedule? _schedule;
  String? _ruleError;
  List<Occurrence> _next = const [];

  /// [_next] as the preview shows it: of a saved Routine without what
  /// starts in the person's pauses of it (obf-1378).
  List<Occurrence> _shownNext = const [];

  /// The chips a new Reminder offers, at the last change (#271).
  List<QuickReminder> _quick = const [];

  /// The pause the saved Routine is in now (obf-1378), read again when
  /// the log changes; null while it runs, and always for a Reminder.
  RoutinePause? _pause;

  /// Whether a read of the pause waits for the next microtask.
  var _pauseQueued = false;

  /// The schedule and the whole edit as the page opened, to tell on
  /// leaving whether anything changed (#275).
  late final String _scheduleAsOpened;
  late final String _asOpened;

  @override
  void initState() {
    super.initState();
    final now = widget.notes.store.clock();
    _today = Day.today(now, deviceWallClock);
    _start = _today;
    final routine = widget.routineId == null
        ? null
        : _routines.byId(widget.routineId ?? '');
    _routine = routine;
    if (routine != null) {
      _note = _routines.note(routine);
      _renag = routine.renag;
      _escalation = routine.escalation;
      _sound = routine.sound;
      _ringNewer = routine.ringNewer;
      // A sound of one's own is chosen apart from the shipped ones, and
      // kept as it is unless another is chosen (obf-1258).
      if (routine.ownSound case final own?) {
        _own = _OwnShown(hash: own.hash, name: own.name, ms: own.ms);
        _ownChosen = true;
        _sound = null;
      }
      _headsUps = _routines.headsUps(routine.id);
      _pause = _pauseNow();
      _load(routine.schedule);
    } else {
      final noteId = widget.noteId;
      _note = noteId == null ? null : widget.notes.byId(noteId);
      // A Note being captured offers the Tallies of where it goes; while
      // Unsorted, any of the user's, as does one made from the text here.
      if (widget.session) {
        _draft = SessionDraft.of(
          widget.notes.store,
          noteId ?? widget.capture?.place ?? '',
        );
      }
      if (widget.initial case final initial?) {
        _renag = initial.renag;
        _escalation = initial.escalation;
        _sound = initial.sound;
        if (initial.ownSound case final own?) {
          _own = _OwnShown(
            bytes: own.bytes,
            name: own.name,
            ms: own.ms,
            serial: ++_ownMade,
          );
          _ownChosen = true;
        }
        _headsUps = initial.headsUps;
        _load(initial.schedule);
      } else if (widget.reminder) {
        // The next full hour, today or just after midnight.
        final wall = deviceWallClock(now.toUtc());
        _kind = RepeatKind.once;
        _start = Day.of(wall.add(const Duration(hours: 1)));
        _times = [ClockTime((wall.hour + 1) % 24, 0)];
      }
      // Else a new Routine or Session: every day, All day.
    }
    final store = widget.notes.store;
    final entity = routine?.id ?? _note?.id ?? widget.capture?.place;
    final area = entity == null ? null : store.areaOf(entity);
    _shared = area != null && store.isShared(area);
    _text.addListener(_typed);
    // A pause set or ended elsewhere, as on another Device, shows here.
    if (routine != null) store.addListener(_pauseChanged);
    _update();
    _scheduleAsOpened = _scheduleKey();
    _asOpened = _editKey();
  }

  @override
  void dispose() {
    widget.notes.store.removeListener(_pauseChanged);
    _recordTick?.cancel();
    _recordStop?.cancel();
    // A recording still running when the page goes is not kept.
    if (_recordingOn case final platform? when _recordedSeconds != null) {
      unawaited(platform.dropOwnSound());
    }
    _text.dispose();
    _rule.dispose();
    _draft?.dispose();
    super.dispose();
  }

  void _typed() => setState(() {});

  /// The pause the saved Routine is in now, on this Device's wall clock
  /// (obf-1378); null while it runs, for a Reminder and a new one.
  RoutinePause? _pauseNow() => switch (_routine) {
    final routine? when !routine.isReminder => _routines.pauseOf(
      routine.id,
      deviceWallClock,
    ),
    _ => null,
  };

  /// Reads the pause again after a change of the log, once with the next
  /// microtask however many changes came, never while a frame builds; the
  /// rest of the edit stays as it is.
  void _pauseChanged() {
    if (_pauseQueued) return;
    _pauseQueued = true;
    scheduleMicrotask(_readPause);
  }

  void _readPause() {
    _pauseQueued = false;
    if (!mounted) return;
    final pause = _pauseNow();
    final shown = _pause;
    if (pause?.from == shown?.from &&
        pause?.backOn == shown?.backOn &&
        pause?.ended == shown?.ended) {
      return;
    }
    setState(() {
      _pause = pause;
      _shownNext = _nextShown();
    });
  }

  /// Pause… (obf-1378): asks for the first day it runs again, none to
  /// pause it until Unpause, and pauses it at once, not by Save.
  Future<void> _pickPause(Routine routine) async {
    final today = Day.today(widget.notes.store.clock(), deviceWallClock);
    final picked = await showDialog<_PausePick>(
      context: context,
      // Read now: a back-on day that came since is no pick any more.
      builder: (_) => _PauseDialog(today: today, backOn: _pauseNow()?.backOn),
    );
    if (!mounted || picked == null) return;
    try {
      _routines.pause(routine.id, deviceWallClock, backOn: picked.backOn);
    } on ArgumentError {
      // Midnight passed while the dialog was open, or the Routine went
      // to the trash elsewhere: nothing is paused.
    }
    setState(() {
      _pause = _pauseNow();
      _shownNext = _nextShown();
    });
  }

  /// Unpause (obf-1378): ends the pause at once.
  void _unpause(Routine routine) {
    _routines.unpause(routine.id, deviceWallClock);
    setState(() {
      _pause = _pauseNow();
      _shownNext = _nextShown();
    });
  }

  /// Shows [schedule]: in the simple editor when it can, else advanced.
  void _load(Schedule schedule) {
    _start = schedule.start;
    _times = [...schedule.times];
    final rule = schedule.rule;
    _rule.text = rule?.format() ?? '';
    final simple = SimpleRepeat.of(rule, schedule.start);
    if (simple == null) {
      _advanced = true;
    } else {
      _takeSimple(simple);
    }
  }

  void _takeSimple(SimpleRepeat simple) {
    _kind = simple.kind;
    if (simple.kind == RepeatKind.every) {
      _every = simple.every;
      _unit = simple.unit;
    }
    if (simple.kind == RepeatKind.weekdays) _weekdays = {...simple.weekdays};
    if (simple.kind == RepeatKind.monthDay) {
      _months = simple.every;
      _monthDay = simple.monthDay;
    }
    if (simple.nth case final nth?
        when simple.kind == RepeatKind.monthWeekday) {
      _months = simple.every;
      _ordinal = nth.ordinal;
      _nthWeekday = nth.weekday;
    }
    _end = simple.end;
    if (simple.until case final until?) _until = until;
    if (simple.count case final count?) _count = count;
  }

  /// Where [day] lies in its month: the 1st to 4th of its weekday, or -1
  /// for a 5th, which is the last.
  static int _ordinalOf(Day day) {
    final nth = (day.day - 1) ~/ 7 + 1;
    return nth > 4 ? -1 : nth;
  }

  /// An end day not chosen yet: a month after the start.
  Day get _untilDay => _until ?? Day(_start.year, _start.month + 1, _start.day);

  /// The repeat the simple editor shows.
  SimpleRepeat _simpleRepeat() {
    final count = _end == RepeatEnd.count ? _count : null;
    final until = _end == RepeatEnd.until ? _untilDay : null;
    return switch (_kind) {
      RepeatKind.once => const SimpleRepeat.once(),
      RepeatKind.every => SimpleRepeat.every(
        _every,
        _unit,
        count: count,
        until: until,
      ),
      RepeatKind.weekdays => SimpleRepeat.weekdays(
        _weekdays,
        count: count,
        until: until,
      ),
      RepeatKind.monthDay => SimpleRepeat.monthDay(
        _monthDay ?? _start.day,
        every: _months,
        count: count,
        until: until,
      ),
      RepeatKind.monthWeekday => SimpleRepeat.monthWeekday(
        WeekdayRule(
          _nthWeekday ?? _start.weekday,
          _ordinal ?? _ordinalOf(_start),
        ),
        every: _months,
        count: count,
        until: until,
      ),
    };
  }

  /// The rule the simple editor shows.
  Recurrence? _simpleRule() => _simpleRepeat().toRule();

  /// Takes what the schedule's sentence read (#227).
  void _takeSentence(SimpleSchedule read) => _change(() {
    _start = read.start;
    _times = [...read.times];
    _takeSimple(read.repeat);
  });

  /// Reads the edit into [_schedule] and its coming Occurrences.
  void _update() {
    Recurrence? rule;
    _ruleError = null;
    if (_advanced) {
      final text = _rule.text.trim();
      try {
        rule = text.isEmpty ? null : Recurrence.parse(text);
      } on FormatException catch (e) {
        // The offending part; the core's message is not translated.
        _ruleError = '${e.source ?? ''}';
      }
    } else {
      rule = _simpleRule();
    }
    final once = _advanced
        ? _rule.text.trim().isEmpty
        : _kind == RepeatKind.once;
    if (once && _times.length > 1) _times = [_times.first];
    final weekdaysMissing =
        !_advanced && _kind == RepeatKind.weekdays && _weekdays.isEmpty;
    _schedule = _ruleError != null || weekdaysMissing
        ? null
        : Schedule(start: _start, times: _times, rule: rule);
    _next = _schedule?.next(_today, _preview) ?? const [];
    _shownNext = _nextShown();
    _quick = _offersQuick ? quickReminders(_sentenceNow()) : const [];
  }

  /// The coming Occurrences of the edit as the preview shows them: of a
  /// saved Routine, those that start in one of the person's pauses of it
  /// left out, on this Device's wall clock (obf-1378); else [_next].
  List<Occurrence> _nextShown() {
    final routine = _routine;
    final schedule = _schedule;
    if (routine == null || schedule == null) return _next;
    final pauses = _routines.pauses;
    if (pauses.of(routine).isEmpty) return _next;
    return pauses.nextOf(
      routine,
      schedule,
      _today,
      _preview,
      deviceWallClock,
      widget.notes.store.allDayFrom,
    );
  }

  /// Now by the store's clock, with this Device's day start, for the
  /// sentence's relative words and the chips (#271).
  SentenceNow _sentenceNow() => widget.notes.store.sentenceNow(deviceWallClock);

  /// Whether the chips show: on a new Reminder in the simple editor, not
  /// on a Session or its schedule.
  bool get _offersQuick =>
      widget.routineId == null &&
      _draft == null &&
      widget.initial == null &&
      !_advanced &&
      _kind == RepeatKind.once;

  /// Sets the Reminder [chip] stands for, read again at the tap; a chip
  /// whose time has passed since, as Tonight at 19:00, only goes.
  void _pickQuick(QuickChip chip) {
    final fresh = quickReminders(_sentenceNow());
    final quick = fresh.where((q) => q.chip == chip).firstOrNull;
    if (quick == null) {
      _change(() {});
    } else {
      _takeSentence(quick.schedule);
    }
  }

  /// [quick]'s label with its time.
  static String _quickLabel(
    AppLocalizations t,
    String locale,
    QuickReminder quick,
  ) {
    final time = clockText(locale, quick.time);
    return switch (quick.chip) {
      QuickChip.inAnHour => t.quickInAnHour(time),
      QuickChip.tonight => t.quickTonight(time),
      QuickChip.tomorrow => t.quickTomorrow(time),
      QuickChip.inAWeek => t.quickInAWeek(time),
    };
  }

  void _change(VoidCallback change) => setState(() {
    change();
    _update();
  });

  void _switchMode(bool advanced) => _change(() {
    if (advanced) {
      _rule.text = _simpleRule()?.format() ?? '';
    } else {
      final text = _rule.text.trim();
      final rule = text.isEmpty ? null : Recurrence.tryParse(text);
      final simple = text.isEmpty
          ? const SimpleRepeat.once()
          : rule == null
          ? null
          : SimpleRepeat.of(rule, _start);
      if (simple != null) _takeSimple(simple);
    }
    _advanced = advanced;
  });

  Future<void> _pickStart() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _start.wall,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
    );
    if (!mounted || picked == null) return;
    _change(() => _start = Day.of(picked));
  }

  Future<void> _pickUntil() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _untilDay.wall,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
    );
    if (!mounted || picked == null) return;
    _change(() => _until = Day.of(picked));
  }

  Future<void> _addTime() async {
    // The picker opens at the current time.
    final wall = deviceWallClock(widget.notes.store.clock().toUtc());
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: wall.hour, minute: wall.minute),
    );
    if (!mounted || picked == null) return;
    _change(() => _times = [..._times, ClockTime(picked.hour, picked.minute)]);
  }

  /// The schedule edited, as text, to tell whether it changed.
  String _scheduleKey() => switch (_schedule) {
    final s? => '${s.start}|${s.times.join(',')}|${s.rule?.format() ?? ''}',
    null => 'none|$_advanced|${_rule.text.trim()}',
  };

  /// Everything Save writes, as text, to tell whether it changed.
  String _editKey() => [
    _scheduleKey(),
    _renag?.inMinutes ?? '',
    _escalation ?? '',
    _ringKey(),
    _text.text.trim(),
    _draft?.signature ?? '',
    _keptHeadsUps.join(','),
  ].join('\n');

  /// The sound Save writes, as text: a sound of one's own by its hash or
  /// as the one made here, else the shipped one's name (obf-1258).
  String _ringKey() => switch (_own) {
    _ when _ownBusy => 'busy',
    final own? when _ownChosen => switch (own.bytes) {
      null => 'own:${own.hash}',
      _ => 'made:${own.serial}',
    },
    _ => _sound ?? '',
  };

  /// Whether a sound of one's own is being recorded or converted: Save
  /// waits for it (obf-1258).
  bool get _ownBusy => _ownWorking || _recordedSeconds != null;

  /// The sound of one's own made here and chosen, for Save to store.
  OwnSoundChoice? get _pendingOwn => switch (_own) {
    _OwnShown(:final bytes?, :final name, :final ms) when _ownChosen =>
      OwnSoundChoice(bytes, ms: ms ?? 0, name: name),
    _ => null,
  };

  /// Locked, only the Heads-ups can change.
  bool _changed() => _editKey() != _asOpened;

  /// The Heads-ups Save writes, ascending: whole days only for an all-day
  /// schedule, which takes no others.
  List<int> get _keptHeadsUps => [
    for (final minutes in [..._headsUps]..sort())
      if (_times.isNotEmpty || minutes % HeadsUpUnit.days.inMinutes == 0)
        minutes,
  ];

  /// Whether leaving may save (#275): what Save takes, a new Session's
  /// pool chosen, and a schedule that still happens, unless it is the
  /// one the page opened with, such as a past Reminder's. Locked, it
  /// saves the Heads-ups alone, which always may.
  bool _leaveValid() =>
      _locked ||
      (_canSave &&
          (_draft?.valid ?? true) &&
          (_next.isNotEmpty || _scheduleKey() == _scheduleAsOpened));

  /// Keep editing: a new Session's pool shows its error.
  void _keepEditing() {
    if (_draft case final draft?) setState(() => draft.checked = true);
  }

  /// A Routine saves whatever became of its Note; a new one needs a Note
  /// in the lists to spawn from, or a text for one.
  bool get _canSave {
    if (_schedule == null || _ownBusy) return false;
    if (_routine != null || widget.capture != null) return true;
    final note = _note;
    return note == null ? _text.text.trim().isNotEmpty : !note.isTrashed;
  }

  void _save() {
    // A Member who may not change it keeps their own Heads-ups alone.
    if (_locked) {
      if (_routine case final routine?) {
        _routines.setHeadsUps(routine.id, _keptHeadsUps);
      }
      Navigator.of(context).pop(true);
      return;
    }
    final schedule = _schedule;
    if (schedule == null) return;
    final draft = _draft;
    if (draft != null && !draft.valid) {
      setState(() => draft.checked = true);
      return;
    }
    if (widget.capture != null) {
      Navigator.of(context).pop(
        ScheduleChoice(
          schedule,
          renag: _renag,
          escalation: _escalation,
          session: draft?.choice,
          headsUps: _keptHeadsUps,
          sound: _ownChosen ? null : _sound,
          ownSound: _pendingOwn,
        ),
      );
      return;
    }
    final routine = _routine;
    final note = _note;
    final String id;
    if (routine != null) {
      _routines.reschedule(routine.id, schedule);
      id = routine.id;
    } else if (note != null) {
      id = draft == null
          ? _routines.spawn(note.id, schedule).id
          : draft.spawn(note.id, schedule);
    } else {
      final text = _text.text.trim();
      if (text.isEmpty) return;
      id = draft == null
          ? _routines.create(text, schedule).id
          : draft.spawn(widget.notes.capture(text).id, schedule);
    }
    // A Ring a newer version saved is kept as it is, also one that came
    // by sync while the page was open: its sound, Re-nag and Escalation
    // (obf-1257).
    if (_routines.byId(id)?.ringNewer == false) {
      _routines.setRenag(id, _renag);
      _routines.setEscalation(id, _escalation);
      // A sound of one's own made here is stored; the one it rang with
      // still chosen is kept as it is (obf-1258).
      switch ((_pendingOwn, _ownChosen && _own != null)) {
        case (final own?, _):
          own.set(_routines, id);
        case (null, true):
          break;
        case (null, false):
          _routines.setSound(id, _sound);
      }
    }
    _routines.setHeadsUps(id, _keptHeadsUps);
    Navigator.of(context).pop(true);
  }

  /// Moves the Routine or Reminder to the trash without asking and
  /// closes; the announcement at the top undoes it (#268).
  void _delete() {
    final routine = _routine;
    if (routine == null || routine.isTrashed) return;
    final routines = _routines;
    final store = widget.notes.store;
    routines.trash(routine.id);
    final t = context.t;
    AnnouncementsScope.of(context)?.offerUndo(
      routine.isReminder ? t.undoReminderTrashed : t.undoRoutineTrashed,
      () {
        if (routines.byId(routine.id)?.isTrashed != true) return;
        if (!store.mayChangeRoutine(routine.id)) return;
        routines.restore(routine.id);
      },
    );
    Navigator.of(context).pop(true);
  }

  /// What the calendar button offers for [routine] as saved: each of its
  /// events, and all of them as one calendar file.
  List<CalendarChoice> _calendarChoices(Routine routine) {
    final add = addChoices(context, _routines, routine);
    if (add.isEmpty) return const [];
    return [
      ...add,
      (
        label: context.t.shareCalendarFile,
        run: () => shareCalendarFile(
          context,
          widget.notes.store,
          eventsOf(context, _routines, routine),
        ),
      ),
    ];
  }

  Future<void> _openNote() async {
    final note = _note;
    if (note == null || note.isTrashed) return;
    await openNote(context, widget.notes, widget.places, note);
    if (!mounted) return;
    // Deleting the Note there may have taken this Routine along.
    final routine = _routine;
    if (routine != null && (_routines.byId(routine.id)?.isTrashed ?? true)) {
      Navigator.of(context).pop(true);
      return;
    }
    // A Merge there moves the back-link to the Note it went into.
    setState(
      () => _note = routine == null
          ? widget.notes.byId(note.id)
          : _routines.note(routine),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final locale = Localizations.localeOf(context).toString();
    final once =
        _schedule?.once ??
        (_advanced ? _rule.text.trim().isEmpty : _kind == RepeatKind.once);
    final routine = _routine;
    final title =
        widget.title ??
        (_draft != null
            ? t.newSession
            : routine == null
            ? (once ? t.newReminder : t.newRoutine)
            : (once ? t.reminder : t.routine));
    final note = _note;
    return LeaveSaves(
      changed: _changed,
      valid: _leaveValid,
      save: _save,
      onKeep: _keepEditing,
      child: Scaffold(
        appBar: pageBar(
          context,
          title: title,
          actions: [
            if (routine != null)
              CalendarButton(choices: () => _calendarChoices(routine)),
            if (routine != null && !routine.isReminder)
              IconButton(
                tooltip: t.historyTitle,
                onPressed: () => openHistory(context, widget.notes, routine),
                icon: ActionIcon(Icon(Icons.history), t.historyTitle),
              ),
            if (routine != null && !_locked)
              IconButton(
                tooltip: t.delete,
                onPressed: _delete,
                icon: ActionIcon(Icon(Icons.delete_outline), t.delete),
              ),
            // Locked, it saves the Heads-ups alone.
            Spotlight(
              id: 'routine-save',
              child: TextButton(
                onPressed: _locked || _canSave ? _save : null,
                child: ActionWords(Icons.save_outlined, Text(t.save)),
              ),
            ),
          ],
        ),
        body: _body(context, t, locale, routine, note, once: once),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    AppLocalizations t,
    String locale,
    Routine? routine,
    Note? note, {
    required bool once,
  }) {
    // Locked, all but the Heads-ups and the Ring shows without taking a
    // touch; the page still scrolls.
    Widget shown(Widget child) => _locked ? AbsorbPointer(child: child) : child;
    final schedule = <Widget>[
      if (widget.capture case final capture?)
        EditorPanel(
          heading: t.fromNote,
          child: Row(
            children: [
              const Icon(Icons.sticky_note_2_outlined),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  capture.text.trim().isEmpty
                      ? t.noteBeingCaptured
                      : capture.text.trim(),
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
            ],
          ),
        )
      else if (widget.noteId == null && routine == null)
        Embossed(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _text,
              autofocus: true,
              maxLines: null,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: t.routineWhatHint,
                filled: false,
                border: InputBorder.none,
              ),
            ),
          ),
        )
      else
        EditorPanel(
          heading: t.fromNote,
          child: note == null
              ? Text(t.noteDeleted)
              : note.isTrashed
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      noteText(t, note),
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    Text(t.noteInTrash),
                  ],
                )
              : Material(
                  // The ink shows on the panel, not under it.
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: _openNote,
                    child: Row(
                      children: [
                        const Icon(Icons.sticky_note_2_outlined),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            noteText(t, note),
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
      const SizedBox(height: 16),
      if (_draft case final draft?)
        SessionFields(draft: draft, onChanged: () => setState(() {})),
      EditorPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Spotlight(
              id: 'routine-sentence',
              child: ScheduleSentenceField(
                schedule: _advanced
                    ? null
                    : SimpleSchedule(_simpleRepeat(), _start, _times),
                summary: switch (_schedule) {
                  final schedule? => scheduleText(t, locale, schedule),
                  null => '',
                },
                today: _today,
                now: _sentenceNow,
                onRead: _takeSentence,
              ),
            ),
            if (_quick.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                key: const ValueKey('quickReminders'),
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final quick in _quick)
                    ActionChip(
                      key: ValueKey('quick-${quick.chip.name}'),
                      label: Text(_quickLabel(t, locale, quick)),
                      onPressed: () => _pickQuick(quick.chip),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            ChoiceChips<bool>(
              value: _advanced,
              options: [
                RadioOption(value: false, title: Text(t.scheduleSimple)),
                RadioOption(value: true, title: Text(t.scheduleAdvanced)),
              ],
              onChanged: _switchMode,
            ),
            const SizedBox(height: 16),
            if (_advanced) _advancedEditor(t) else ..._simpleEditor(t),
            const SizedBox(height: 8),
            ControlBelow(
              padding: EdgeInsets.zero,
              title: Text(once ? t.onDay : t.startsOn),
              control: TextButton.icon(
                onPressed: _pickStart,
                icon: besideWords(context, const Icon(Icons.event_outlined)),
                label: ActionWords(
                  Icons.event_outlined,
                  Text(dayText(locale, _start)),
                ),
              ),
            ),
            if (!_advanced && _kind != RepeatKind.once) ..._endEditor(t),
          ],
        ),
      ),
      EditorPanel(
        key: const ValueKey('times'),
        heading: t.timesHeading,
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (_times.isEmpty) Chip(label: Text(t.allDay)),
            for (final time in _times)
              InputChip(
                label: Text(clockText(locale, time)),
                deleteButtonTooltipMessage: t.removeTime(
                  clockText(locale, time),
                ),
                onDeleted: () => _change(
                  () => _times = [
                    for (final kept in _times)
                      if (kept != time) kept,
                  ],
                ),
              ),
            if (!once || _times.isEmpty)
              Spotlight(
                id: 'routine-times',
                child: ActionChip(
                  avatar: besideWords(context, const Icon(Icons.add)),
                  label: ActionWords(Icons.add, Text(t.addTime)),
                  onPressed: _addTime,
                ),
              ),
          ],
        ),
      ),
      EditorPanel(
        heading: t.nextOccurrences,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_schedule != null && _next.isEmpty) Text(t.neverDue),
            for (final o in _shownNext)
              Text(
                '${dayText(locale, o.day)}  '
                '${occurrenceTime(t, locale, o)}',
              ),
          ],
        ),
      ),
    ];
    return ListView(
      padding: clearOfSystemBars(context, const EdgeInsets.all(16)),
      children: [
        if (_locked)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(t.onlyManagers),
          ),
        for (final part in schedule) shown(part),
        // The person's own, as the Heads-ups: a Member who may not change
        // the Routine still pauses it for themselves (ADR 0091).
        if (routine != null && !routine.isReminder && !routine.isTrashed)
          _pausePanel(t, locale, routine),
        Spotlight(id: 'routine-heads-ups', child: _headsUpsPanel(t)),
        // Locked, the Ring opens and plays, its choices take no touch;
        // its Re-nag and Escalation only in Advanced (obf-1257). Last, it
        // keeps no gap under it.
        Spotlight(
          id: 'routine-ring',
          child: _ringPanel(
            t,
            AlarmSyncScope.of(context)?.platform,
            advanced: widget.notes.store.advanced,
          ),
        ),
      ],
    );
  }

  /// The pause of a saved repeating Routine (obf-1378): Pause… while it
  /// runs; while paused its line, "Back on 11 Jan" or "Paused", Unpause,
  /// and Pause… to change the day.
  Widget _pausePanel(AppLocalizations t, String locale, Routine routine) {
    final pause = _pause;
    final pauseButton = Spotlight(
      id: 'routine-pause',
      child: OutlinedButton.icon(
        key: const ValueKey('routine-pause'),
        onPressed: () => _pickPause(routine),
        icon: besideWords(context, const Icon(Icons.pause_circle_outline)),
        label: ActionWords(Icons.pause_circle_outline, Text(t.routinePause)),
      ),
    );
    return EditorPanel(
      key: const ValueKey('routinePause'),
      child: pause == null
          ? pauseButton
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.pause_circle_outline),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        pauseLine(t, locale, pause, _pauseToday()),
                        key: const ValueKey('routine-pause-line'),
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      key: const ValueKey('routine-unpause'),
                      onPressed: () => _unpause(routine),
                      icon: besideWords(
                        context,
                        const Icon(Icons.play_circle_outline),
                      ),
                      label: ActionWords(
                        Icons.play_circle_outline,
                        Text(t.routineUnpause),
                      ),
                    ),
                    pauseButton,
                  ],
                ),
              ],
            ),
    );
  }

  /// Today on this Device, for whether a back-on day needs its year.
  Day _pauseToday() => Day.today(widget.notes.store.clock(), deviceWallClock);

  /// The Heads-ups (obf-1046): each one set, the earliest warning first,
  /// with its ✕, a custom one too, and Add heads-up with those not set
  /// yet and Custom… at the end (obf-1087); an all-day schedule shows and
  /// offers whole days only.
  Widget _headsUpsPanel(AppLocalizations t) {
    final kept = _keptHeadsUps;
    final allDay = _times.isEmpty;
    final offered = [
      for (final minutes in HeadsUpKeys.choices(allDay: allDay))
        if (!kept.contains(minutes)) minutes,
    ];
    return EditorPanel(
      key: const ValueKey('headsUps'),
      heading: t.headsUpsHeading,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final minutes in kept.reversed)
            InputChip(
              key: ValueKey('headsUp-$minutes'),
              label: Text(headsUpBefore(t, minutes)),
              deleteButtonTooltipMessage: t.removeHeadsUp,
              onDeleted: () => setState(
                () => _headsUps = [
                  for (final m in _headsUps)
                    if (m != minutes) m,
                ],
              ),
            ),
          _AddHeadsUp(
            offered: offered,
            allDay: allDay,
            // A custom one already set is not set twice.
            onPicked: (minutes) {
              if (_headsUps.contains(minutes)) return;
              setState(() => _headsUps = [..._headsUps, minutes]);
            },
          ),
        ],
      ),
    );
  }

  /// The folded Ring section (obf-1256): the sound every Device rings
  /// this one with, this Device's own, one of the shipped ones or a sound
  /// of one's own (obf-1258), and Listen where [alarms] plays a sound;
  /// where [alarms] makes sounds of one's own, Pick a file… and Record;
  /// when [advanced], its Re-nag and Escalation below (obf-1257). A Ring
  /// a newer version saved says so in place of the choices; locked, they
  /// take no touch and nothing is picked or recorded.
  Widget _ringPanel(
    AppLocalizations t,
    AlarmPlatform? alarms, {
    required bool advanced,
  }) {
    final sound = _sound;
    final own = _own;
    final ownChosen = own != null && _ownChosen;
    final ownLabel = own == null ? null : ownSoundLabel(t, own.name, own.ms);
    final refused = _ownRefused;
    // An alarm layer that rings no sound of one's own, the iPhone's.
    final ringsNone = alarms != null && alarms.available && !alarms.ownSounds;
    return Embossed(
      child: ExpansionTile(
        key: const ValueKey('ring'),
        shape: const Border(),
        collapsedShape: const Border(),
        title: Text(t.ringHeading),
        subtitle: Text(switch ((ownChosen, ownLabel, sound)) {
          (true, final label?, _) => label,
          (_, _, null) => t.ringDeviceSound,
          (_, _, final name?) => shippedSoundName(t, name),
        }),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.ringExplain),
          const SizedBox(height: 8),
          ControlBelow(
            padding: EdgeInsets.zero,
            title: Text(t.ringSound),
            control: _ringNewer
                ? Text(t.newerVersionNeeded, key: const ValueKey('ringNewer'))
                // '' stands for this Device's sound and [_ownValue] for
                // the sound of one's own: no shipped one is named so.
                : ChoiceChips<String>(
                    key: const ValueKey('ringSound'),
                    value: ownChosen ? _ownValue : sound ?? '',
                    onChanged: _locked
                        ? null
                        : (name) => setState(() {
                            _ownChosen = name == _ownValue;
                            if (!_ownChosen) {
                              _sound = name.isEmpty ? null : name;
                            }
                          }),
                    options: [
                      RadioOption(
                        key: const ValueKey('ringSound-device'),
                        value: '',
                        title: Text(t.ringDeviceSound),
                      ),
                      for (final name in shippedSounds)
                        RadioOption(
                          key: ValueKey('ringSound-$name'),
                          value: name,
                          title: Text(shippedSoundName(t, name)),
                        ),
                      if (ownLabel != null)
                        RadioOption(
                          key: const ValueKey('ringSound-own'),
                          value: _ownValue,
                          title: Text(ownLabel),
                        ),
                    ],
                  ),
          ),
          if (alarms != null &&
              alarms.ownSounds &&
              !_locked &&
              !_ringNewer) ...[
            const SizedBox(height: 8),
            Spotlight(id: 'routine-own-sound', child: _ownRow(t, alarms)),
          ],
          if (refused != null) ...[
            const SizedBox(height: 8),
            Text(
              refused(t),
              key: const ValueKey('ringOwnRefused'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          if (ownChosen && _shared && !ringsNone) ...[
            const SizedBox(height: 8),
            Text(t.ringOwnShared, key: const ValueKey('ringOwnShared')),
          ],
          // The iPhone's alarm layer rings no sound of one's own: set
          // elsewhere, it shows, and says what rings here instead.
          if (ownChosen && ringsNone) ...[
            const SizedBox(height: 8),
            Text(t.ringOwnIphone, key: const ValueKey('ringOwnIphone')),
          ],
          if (alarms != null && alarms.previewsSound) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const ValueKey('ringListen'),
              onPressed: () => unawaited(_listen(alarms)),
              icon: besideWords(context, const Icon(Icons.play_arrow)),
              label: ActionWords(Icons.play_arrow, Text(t.ringListen)),
            ),
          ],
          if (advanced) ...[
            const SizedBox(height: 16),
            _renagPart(t),
            const SizedBox(height: 16),
            _escalationPart(t),
          ],
        ],
      ),
    );
  }

  /// The value of the sound of one's own among the Ring's choices.
  static const _ownValue = 'own:';

  /// "Own sound" with Pick a file… and Record, or Stop with the time
  /// running up to 0:30 while it records (obf-1258).
  Widget _ownRow(AppLocalizations t, AlarmPlatform alarms) {
    final seconds = _recordedSeconds;
    final idle = !_ownWorking;
    return Wrap(
      key: const ValueKey('ringOwn'),
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(t.ringOwnSound),
        if (seconds != null) ...[
          OutlinedButton.icon(
            key: const ValueKey('ringOwnStop'),
            onPressed: () => unawaited(_stopRecording(alarms)),
            icon: besideWords(context, const Icon(Icons.stop)),
            label: ActionWords(Icons.stop, Text(t.ringOwnStop)),
          ),
          Text(
            '${ownSoundLength(seconds * 1000)} / '
            '${ownSoundLength(ownSoundMaxMs)}',
            key: const ValueKey('ringOwnTime'),
          ),
        ] else ...[
          OutlinedButton.icon(
            key: const ValueKey('ringOwnPick'),
            onPressed: idle ? () => unawaited(_pickOwn(alarms)) : null,
            icon: besideWords(context, const Icon(Icons.audio_file_outlined)),
            label: ActionWords(Icons.audio_file_outlined, Text(t.ringOwnPick)),
          ),
          OutlinedButton.icon(
            key: const ValueKey('ringOwnRecord'),
            onPressed: idle ? () => unawaited(_record(alarms)) : null,
            icon: besideWords(context, const Icon(Icons.mic_none)),
            label: ActionWords(Icons.mic_none, Text(t.ringOwnRecord)),
          ),
          if (!idle)
            const Icon(
              Icons.hourglass_top_outlined,
              key: ValueKey('ringOwnBusy'),
            ),
        ],
      ],
    );
  }

  /// Listen: the sound chosen, a sound of one's own by its bytes, or the
  /// chime where they are not here, as it rings then (obf-1258).
  Future<void> _listen(AlarmPlatform alarms) async {
    final own = _ownChosen ? _own : null;
    if (own == null) return alarms.preview(_sound);
    final bytes = switch (own) {
      _OwnShown(:final bytes?) => bytes,
      _OwnShown(:final hash?) => widget.notes.store.sound(hash),
      _ => null,
    };
    if (bytes == null) return alarms.preview('chime');
    return alarms.previewOwnSound(bytes);
  }

  /// Pick a file…: the system's file picker, its sound converted and
  /// chosen, or refused with the reason.
  Future<void> _pickOwn(AlarmPlatform alarms) async {
    setState(() {
      _ownWorking = true;
      _ownRefused = null;
    });
    final answer = await alarms.pickOwnSound();
    if (!mounted) return;
    setState(() {
      _ownWorking = false;
      _took(answer);
    });
  }

  /// Record: the microphone, asked for first, until Stop or
  /// [_recordLimit]; refused where it does not record.
  Future<void> _record(AlarmPlatform alarms) async {
    setState(() {
      _ownWorking = true;
      _ownRefused = null;
    });
    final started = await alarms.recordOwnSound();
    if (!mounted) {
      if (started) unawaited(alarms.dropOwnSound());
      return;
    }
    setState(() {
      _ownWorking = false;
      if (!started) {
        _ownRefused = (t) => t.ringOwnNoMicrophone;
        return;
      }
      _recordingOn = alarms;
      _recordedSeconds = 0;
      _recordTick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (_recordedSeconds case final seconds?) {
          setState(() => _recordedSeconds = seconds + 1);
        }
      });
      _recordStop = Timer(
        _recordLimit,
        () => unawaited(_stopRecording(alarms)),
      );
    });
  }

  /// Stop, or the limit reached: the recording converted and chosen, or
  /// refused with the reason.
  Future<void> _stopRecording(AlarmPlatform alarms) async {
    if (_recordedSeconds == null) return;
    _recordTick?.cancel();
    _recordStop?.cancel();
    setState(() {
      _recordedSeconds = null;
      _ownWorking = true;
    });
    final answer = await alarms.stopOwnSound();
    if (!mounted) return;
    setState(() {
      _ownWorking = false;
      _took(answer);
    });
  }

  /// Takes what picking or recording came to: a sound of one's own made,
  /// chosen; else why not. Nothing for none.
  void _took(OwnSoundAnswer? answer) {
    switch (answer) {
      case OwnSoundMade(:final bytes, :final ms, :final name)
          when ms < ownSoundMaxMs &&
              bytes.length <= ownSoundMaxBytes &&
              isIsoMedia(bytes):
        _own = _OwnShown(bytes: bytes, name: name, ms: ms, serial: ++_ownMade);
        _ownChosen = true;
        _ownRefused = null;
      case OwnSoundTooLong(:final ms):
        _ownRefused = (t) => t.ringOwnTooLong(ownSoundLength(ms));
      case OwnSoundMade(:final ms) when ms >= ownSoundMaxMs:
        _ownRefused = (t) => t.ringOwnTooLong(ownSoundLength(ms));
      case OwnSoundMade() || OwnSoundNoSound():
        _ownRefused = (t) => t.ringOwnNoSound;
      case null:
        break;
    }
  }

  /// A part of the Ring: its [heading], [summary] and [explain], and
  /// [control] unless the Ring is of a newer version, which its sound
  /// says; locked, it takes no touch.
  Widget _ringPart({
    required Key key,
    required String heading,
    required String summary,
    required String explain,
    required Widget control,
  }) => Column(
    key: key,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(heading, style: Theme.of(context).textTheme.titleMedium),
      Text(summary),
      const SizedBox(height: 4),
      Text(explain),
      if (!_ringNewer) _locked ? AbsorbPointer(child: control) : control,
    ],
  );

  /// The Ring's Re-nag (obf-1257): this one's interval, or the Device's.
  Widget _renagPart(AppLocalizations t) {
    final own = _renag?.inMinutes;
    final device = _deviceRenag.inMinutes;
    // A value set elsewhere stays pickable.
    final choices = {...RoutineEditorScreen.renagChoices, ?own}.toList()
      ..sort();
    return _ringPart(
      key: const ValueKey('renag'),
      heading: t.renagHeading,
      summary: t.renagSummary(own ?? device),
      explain: t.renagExplain,
      control: ControlBelow(
        padding: const EdgeInsets.only(top: 8),
        title: Text(t.renagThis),
        // 0 stands for the Device default: no Re-nag lasts 0 min.
        control: ChoiceChips<int>(
          key: const ValueKey('renagThis'),
          value: own ?? 0,
          onChanged: (minutes) => setState(
            () => _renag = minutes == 0 ? null : Duration(minutes: minutes),
          ),
          options: [
            RadioOption(value: 0, title: Text(t.renagDeviceDefault(device))),
            for (final m in choices)
              RadioOption(value: m, title: Text(t.renagMinutes(m))),
          ],
        ),
      ),
    );
  }

  /// The Ring's Escalation (obf-1257): off, or after how many ignored
  /// Re-nags it becomes a full-screen alarm.
  Widget _escalationPart(AppLocalizations t) {
    final after = _escalation;
    return _ringPart(
      key: const ValueKey('escalation'),
      heading: t.escalationHeading,
      summary: after == null ? t.escalationOff : t.escalationSummaryHere(after),
      explain: t.escalationExplainHere,
      control: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchBelow(
            switchKey: const ValueKey('escalationOn'),
            padding: const EdgeInsets.symmetric(vertical: 8),
            title: Text(t.escalationSwitchHere),
            value: after != null,
            onChanged: (on) =>
                setState(() => _escalation = on ? defaultEscalation : null),
          ),
          if (after != null)
            ControlBelow(
              padding: EdgeInsets.zero,
              title: Text(t.escalationAfter),
              control: ChoiceChips<int>(
                key: const ValueKey('escalationAfter'),
                value: after,
                onChanged: (count) => setState(() => _escalation = count),
                options: [
                  // A value set elsewhere stays pickable.
                  for (final n in {
                    ..._escalationChoices,
                    after,
                  }.toList()..sort())
                    RadioOption(value: n, title: Text('$n')),
                ],
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _simpleEditor(AppLocalizations t) {
    final locale = Localizations.localeOf(context).toString();
    return [
      ChoiceChips<RepeatKind>(
        value: _kind,
        options: [
          RadioOption(value: RepeatKind.once, title: Text(t.repeatOnce)),
          RadioOption(value: RepeatKind.every, title: Text(t.repeatEvery)),
          RadioOption(
            value: RepeatKind.weekdays,
            title: Text(t.repeatWeekdays),
          ),
          RadioOption(
            value: RepeatKind.monthDay,
            title: Text(t.repeatMonthDay),
          ),
          RadioOption(
            value: RepeatKind.monthWeekday,
            title: Text(t.repeatMonthWeekday),
          ),
        ],
        onChanged: (picked) => _change(() {
          _kind = picked;
          if (_kind == RepeatKind.weekdays && _weekdays.isEmpty) {
            _weekdays = {_start.weekday};
          }
          if (_kind == RepeatKind.monthDay) _monthDay ??= _start.day;
          if (_kind == RepeatKind.monthWeekday) {
            _ordinal ??= _ordinalOf(_start);
            _nthWeekday ??= _start.weekday;
          }
        }),
      ),
      if (_kind == RepeatKind.every) ...[
        const SizedBox(height: 8),
        ControlBelow(
          padding: EdgeInsets.zero,
          title: Text(t.everyLabel),
          control: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _stepper(_every, onChanged: (n) => _every = n),
              ChoiceChips<RepeatUnit>(
                key: const ValueKey('everyUnit'),
                value: _unit,
                onChanged: (unit) => _change(() => _unit = unit),
                options: [
                  for (final unit in RepeatUnit.values)
                    RadioOption(
                      value: unit,
                      title: Text(switch (unit) {
                        RepeatUnit.days => t.unitDays(_every),
                        RepeatUnit.weeks => t.unitWeeks(_every),
                        RepeatUnit.months => t.unitMonths(_every),
                        RepeatUnit.years => t.unitYears(_every),
                      }),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
      if (_kind == RepeatKind.weekdays) ...[
        const SizedBox(height: 8),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            for (var day = DateTime.monday; day <= DateTime.sunday; day++)
              FilterChip(
                label: Text(weekdayText(locale, day)),
                selected: _weekdays.contains(day),
                onSelected: (on) => _change(
                  () => _weekdays = on
                      ? {..._weekdays, day}
                      : ({..._weekdays}..remove(day)),
                ),
              ),
          ],
        ),
      ],
      if (_kind == RepeatKind.monthDay || _kind == RepeatKind.monthWeekday)
        ..._monthEditor(t, locale),
    ];
  }

  /// A [CountStepper] whose changes go through [_change].
  Widget _stepper(
    int value, {
    required ValueChanged<int> onChanged,
    int min = 1,
    int? max,
    String? unit,
  }) => CountStepper(
    value: value,
    min: min,
    max: max,
    unit: unit,
    onChanged: (n) => _change(() => onChanged(n)),
  );

  /// A single choice under its text (UI laws, "Dialogs and pages").
  Widget _choice<T>(
    String title,
    T value,
    List<RadioOption<T>> options,
    ValueChanged<T> onChanged,
  ) => ControlBelow(
    padding: const EdgeInsets.only(top: 8),
    title: Text(title),
    control: ChoiceChips<T>(
      value: value,
      options: options,
      onChanged: onChanged,
    ),
  );

  /// The controls of the month kinds: every N months, and the day or the
  /// Nth weekday.
  List<Widget> _monthEditor(AppLocalizations t, String locale) {
    final monthDay = _monthDay ?? _start.day;
    return [
      const SizedBox(height: 8),
      ControlBelow(
        padding: EdgeInsets.zero,
        title: Text(t.everyLabel),
        control: _stepper(
          _months,
          onChanged: (n) => _months = n,
          unit: t.unitMonths(_months),
        ),
      ),
      if (_kind == RepeatKind.monthDay)
        ControlBelow(
          padding: EdgeInsets.zero,
          title: Text(t.dayOfMonthLabel),
          subtitle: monthDay > 28 ? Text(t.monthDaySkipped) : null,
          control: _stepper(
            monthDay,
            max: 31,
            onChanged: (day) => _monthDay = day,
          ),
        )
      else ...[
        _choice<int>(t.whichInMonthLabel, _ordinal ?? _ordinalOf(_start), [
          for (final ordinal in const [1, 2, 3, 4, -1])
            RadioOption(value: ordinal, title: Text(t.nthOption('$ordinal'))),
        ], (ordinal) => _change(() => _ordinal = ordinal)),
        _choice<int>(t.weekdayLabel, _nthWeekday ?? _start.weekday, [
          for (var day = DateTime.monday; day <= DateTime.sunday; day++)
            RadioOption(value: day, title: Text(weekdayName(locale, day))),
        ], (day) => _change(() => _nthWeekday = day)),
      ],
    ];
  }

  /// How a repeat ends: never, on a day, or after a number of times.
  List<Widget> _endEditor(AppLocalizations t) {
    final locale = Localizations.localeOf(context).toString();
    return [
      _choice<RepeatEnd>(t.endsLabel, _end, [
        RadioOption(value: RepeatEnd.never, title: Text(t.endNever)),
        RadioOption(value: RepeatEnd.until, title: Text(t.endOnDay)),
        RadioOption(value: RepeatEnd.count, title: Text(t.endAfterCount)),
      ], (end) => _change(() => _end = end)),
      if (_end == RepeatEnd.until)
        ControlBelow(
          padding: EdgeInsets.zero,
          title: Text(t.endLastDay),
          control: TextButton.icon(
            onPressed: _pickUntil,
            icon: besideWords(context, const Icon(Icons.sports_score_outlined)),
            label: ActionWords(
              Icons.sports_score_outlined,
              Text(dayText(locale, _untilDay)),
            ),
          ),
        ),
      if (_end == RepeatEnd.count)
        ControlBelow(
          padding: EdgeInsets.zero,
          title: Text(t.endCountLabel),
          subtitle: Text(t.endCountExplain),
          control: _stepper(
            _count,
            max: 99999,
            onChanged: (n) => _count = n,
            unit: t.unitTimes(_count),
          ),
        ),
    ];
  }

  Widget _advancedEditor(AppLocalizations t) => TextField(
    controller: _rule,
    autocorrect: false,
    enableSuggestions: false,
    textCapitalization: TextCapitalization.characters,
    onChanged: (_) => _change(() {}),
    decoration: InputDecoration(
      labelText: t.rruleLabel,
      helperText: t.rruleHelper,
      helperMaxLines: 2,
      errorText: _ruleError == null ? null : t.rruleInvalid(_ruleError ?? ''),
      errorMaxLines: 3,
    ),
  );
}

/// Add heads-up: a menu at the finger with the Heads-ups [offered], in
/// their order (UI laws, "menus open at the finger").
/// Add heads-up: a menu at the finger with the Heads-ups [offered], in
/// minutes, and Custom… at the end, which asks for a number and a unit
/// (obf-1087).
class _AddHeadsUp extends StatefulWidget {
  final List<int> offered;

  /// For an all-day schedule, whose custom one takes days and weeks only.
  final bool allDay;
  final ValueChanged<int> onPicked;

  const _AddHeadsUp({
    required this.offered,
    required this.allDay,
    required this.onPicked,
  });

  @override
  State<_AddHeadsUp> createState() => _AddHeadsUpState();
}

class _AddHeadsUpState extends State<_AddHeadsUp> {
  /// Where the finger last went down on the chip.
  Offset? _finger;

  Future<void> _open() async {
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    final box = context.findRenderObject() as RenderBox?;
    if (overlay == null || box == null) return;
    // Opened without a finger, as by a screen reader: at the chip.
    final at = _finger ?? box.localToGlobal(box.size.center(Offset.zero));
    _finger = null;
    final t = context.t;
    final picked = await showMenu<int>(
      context: context,
      position: RelativeRect.fromRect(
        overlay.globalToLocal(at) & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: [
        for (final minutes in widget.offered)
          PopupMenuItem(
            key: ValueKey('addHeadsUp-$minutes'),
            value: minutes,
            child: ActionWords(
              Icons.notifications_outlined,
              Text(headsUpBefore(t, minutes)),
            ),
          ),
        // 0 stands for Custom…: no Heads-up lies 0 min before.
        PopupMenuItem(
          key: const ValueKey('addHeadsUp-custom'),
          value: 0,
          child: ActionWords(
            Icons.edit_calendar_outlined,
            Text(t.headsUpCustom),
          ),
        ),
      ],
    );
    if (!mounted || picked == null) return;
    if (picked != 0) {
      widget.onPicked(picked);
      return;
    }
    final custom = await showDialog<int>(
      context: context,
      builder: (_) => _CustomHeadsUpDialog(allDay: widget.allDay),
    );
    if (!mounted || custom == null) return;
    widget.onPicked(custom);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (event) => _finger = event.position,
    child: ActionChip(
      key: const ValueKey('addHeadsUp'),
      avatar: besideWords(context, const Icon(Icons.add)),
      label: ActionWords(Icons.add, Text(context.t.addHeadsUp)),
      onPressed: _open,
    ),
  );
}

/// Custom…'s dialog (obf-1087): a number and its unit, minutes, hours,
/// days or weeks, for an all-day schedule days and weeks only; Add, while
/// they make a Heads-up of at most 30 days, gives it in minutes.
class _CustomHeadsUpDialog extends StatefulWidget {
  final bool allDay;

  const _CustomHeadsUpDialog({required this.allDay});

  @override
  State<_CustomHeadsUpDialog> createState() => _CustomHeadsUpDialogState();
}

class _CustomHeadsUpDialogState extends State<_CustomHeadsUpDialog> {
  final _count = TextEditingController();
  late var _unit = HeadsUpKeys.units(allDay: widget.allDay).first;

  @override
  void dispose() {
    _count.dispose();
    super.dispose();
  }

  /// The Heads-up typed, in minutes; null while it is none.
  int? get _minutes => switch (int.tryParse(_count.text)) {
    final n? => HeadsUpKeys.minutesOf(n, _unit, allDay: widget.allDay),
    null => null,
  };

  void _add() {
    if (_minutes case final minutes?) Navigator.of(context).pop(minutes);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final count = int.tryParse(_count.text) ?? 0;
    final minutes = _minutes;
    return AlertDialog(
      title: Text(t.headsUpCustomTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const ValueKey('customHeadsUp-count'),
              controller: _count,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              maxLength: 5,
              decoration: InputDecoration(
                labelText: t.headsUpCustomCount,
                helperText: t.headsUpCustomRange(_unit.most),
                counterText: '',
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _add(),
            ),
            const SizedBox(height: 8),
            ChoiceChips<HeadsUpUnit>(
              key: const ValueKey('customHeadsUp-unit'),
              value: _unit,
              onChanged: (unit) => setState(() => _unit = unit),
              options: [
                for (final unit in HeadsUpKeys.units(allDay: widget.allDay))
                  RadioOption(
                    key: ValueKey('customHeadsUp-${unit.name}'),
                    value: unit,
                    title: Text(switch (unit) {
                      HeadsUpUnit.minutes => t.unitMinutes(count),
                      HeadsUpUnit.hours => t.unitHours(count),
                      HeadsUpUnit.days => t.unitDays(count),
                      HeadsUpUnit.weeks => t.unitWeeks(count),
                    }),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: ActionWords(Icons.close, Text(t.cancel)),
        ),
        TextButton(
          key: const ValueKey('customHeadsUp-add'),
          onPressed: minutes == null ? null : _add,
          child: ActionWords(Icons.add, Text(t.add)),
        ),
      ],
    );
  }
}

/// What the dialog Pause this Routine hands back on OK (obf-1378): the
/// first day it runs again, or null to pause it until Unpause.
typedef _PausePick = ({Day? backOn});

/// Pause this Routine (obf-1378): whether it comes back by itself, and a
/// calendar from tomorrow on for the first day it runs again. No day is
/// picked unless it is paused until one already; picking one turns the
/// switch on, tapping it again or turning the switch off picks none.
/// OK pauses it, until the day or until Unpause.
class _PauseDialog extends StatefulWidget {
  final Day today;

  /// The back-on day it is paused until already; null for none.
  final Day? backOn;

  const _PauseDialog({required this.today, this.backOn});

  @override
  State<_PauseDialog> createState() => _PauseDialogState();
}

class _PauseDialogState extends State<_PauseDialog> {
  late Day? _day = widget.backOn;

  /// Rebuilds the calendar, which keeps its own pick, when the pick is
  /// cleared or set from the switch.
  int _shown = 0;

  void _pick(Day? day) => setState(() {
    _day = day;
    _shown++;
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final today = widget.today;
    final day = _day;
    return AlertDialog(
      // Narrower edges than a dialog's, so a phone's calendar keeps room.
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Text(t.routinePauseTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The switch alone toggles, below its question (UI laws).
            ControlBelow(
              padding: const EdgeInsets.only(bottom: 8),
              title: Text(t.routinePauseBackOnAsk),
              control: Switch(
                key: const ValueKey('routine-pause-back-on'),
                value: day != null,
                // On, it offers tomorrow, which the calendar changes.
                onChanged: (on) => _pick(on ? today.addDays(1) : null),
              ),
            ),
            Text(t.routinePauseBackOnHint),
            const SizedBox(height: 8),
            // A tight width: the dialog asks its content how wide it is,
            // which the calendar cannot tell.
            SizedBox(
              width: 320,
              child: CalendarDatePicker(
                key: ValueKey('routine-pause-calendar-$_shown'),
                initialDate: day?.wall,
                // Today shows, and is the first month, but cannot be
                // picked: the first day it runs again is after today.
                firstDate: today.wall,
                lastDate: DateTime(2100, 12, 31),
                currentDate: today.wall,
                selectableDayPredicate: (date) => Day.of(date) > today,
                onDateChanged: (date) {
                  final picked = Day.of(date);
                  if (picked == _day) {
                    _pick(null);
                  } else {
                    setState(() => _day = picked);
                  }
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: ActionWords(Icons.close, Text(t.cancel)),
        ),
        TextButton(
          key: const ValueKey('routine-pause-ok'),
          onPressed: () => Navigator.of(context).pop<_PausePick>((backOn: day)),
          child: ActionWords(
            Icons.check,
            Text(MaterialLocalizations.of(context).okButtonLabel),
          ),
        ),
      ],
    );
  }
}

/// A sound of one's own the Ring offers (obf-1258): the one the Routine
/// rings with, by its [hash], or one picked or recorded here, by its
/// [bytes], numbered [serial].
class _OwnShown {
  final String? hash;
  final Uint8List? bytes;

  /// The name of the file picked; null for a recording.
  final String? name;

  /// How long it lasts, where that is known.
  final int? ms;
  final int serial;

  const _OwnShown({this.hash, this.bytes, this.name, this.ms, this.serial = 0});
}
