import 'package:meta/meta.dart';

import 'entry.dart';
import 'markdown.dart';
import 'notes.dart';
import 'profiles.dart';
import 'routines.dart';
import 'schedule.dart';
import 'sent_items.dart';
import 'shared_areas.dart';
import 'shopping_lists.dart';
import 'sessions.dart';
import 'store.dart';
import 'tallies.dart';
import 'text_format.dart';

/// Field keys of a Checklist (ADR 0030). Which list a Note is lies on
/// the Note; its Lines are entities of their own beside it, each with
/// its text, its place, whether it is under the Line above and whether
/// it is checked.
abstract final class ChecklistKeys {
  /// On the Note: the list it is and the id of that making, as
  /// `checklist:<making id>`; absent, or null, for a plain Note.
  static const kind = 'kind';

  /// The list of a Checklist in [kind].
  static const checklist = 'checklist';

  /// The value of [kind] for the making [making] of a Checklist.
  static String kindOf(String making) => '$checklist:$making';

  static const type = r'$type';
  static const typeLine = 'line';

  /// The id prefix of a Line.
  static const linePrefix = 'line:';

  /// The Note the Line belongs to.
  static const note = 'note';

  /// The making of the list the Line belongs to: only the Lines of the
  /// making the Note's [kind] names show.
  static const made = 'made';

  /// The Line's text, as [StoredText.encode] writes it.
  static const text = 'text';

  /// Its place among the Lines: a key [LineOrder] makes.
  static const order = 'order';

  /// `true` while it is under the Line above; absent or null when not.
  static const indent = 'indent';

  /// When it was checked; absent or null while it is not.
  static const checked = 'checked';

  /// When it was deleted; absent or null while it is not.
  static const trashed = 'trashed';

  /// The Note a Line came from when its list was merged into another of
  /// the same kind (obf-1236), so Undo merge takes it back; null once it
  /// went back, or the Note it came from before when that one was merged
  /// in too.
  static const from = 'from';

  /// On a Routine spawned from a Checklist's Note: the check of the Line
  /// [lineId] for [occurrence], its value when it was checked, null when
  /// it was unchecked again. Keyed by the wall-clock Occurrence, as
  /// `done@` is.
  static String checkFor(Occurrence occurrence, String lineId) =>
      '$checkPrefix${occurrence.key}@$lineId';

  static const checkPrefix = 'check@';

  /// What marks a checked Line in a plain Note's text.
  static const checkMark = '✓ ';

  /// What a Line of a group starts with in a plain Note's text.
  static const groupIndent = '  ';

  /// The id prefix, before the Note's id, of the user's own "Show on
  /// the Agenda" choice for a Checklist (#143): `agenda:<note id>`,
  /// outside every Area like an Override, so it is sealed under the
  /// personal key and goes only to the user's own Devices.
  static const agendaPrefix = 'agenda:';

  /// On that entity: how the Checklist shows on the Agenda (#219), a
  /// [ListOnAgenda]'s code: [agendaOff] while it stays off, `count` for
  /// one row with the number of its open Lines; absent, null, `lines` or
  /// any other value for every open Line under its name.
  static const agenda = 'agenda';

  static const agendaOff = 'off';
}

/// The list a Note's `kind` names and the id of its making; null for a
/// value that names none.
({String list, String making})? parseListKind(String? value) {
  if (value == null) return null;
  final colon = value.indexOf(':');
  if (colon <= 0 || colon == value.length - 1) return null;
  final making = value.substring(colon + 1);
  if (making.contains(':')) return null;
  return (list: value.substring(0, colon), making: making);
}

/// The keys that place Lines (ADR 0030): digits of base 62 in ASCII
/// order, compared as text, never ending in `0`, so a key fits between
/// any two without touching another Line.
abstract final class LineOrder {
  static const digits =
      '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz';

  static final _valid = RegExp(r'^[0-9A-Za-z]*[1-9A-Za-z]$');

  /// Whether [key] is one this order reads: any other sorts after them.
  static bool isValid(String? key) => key != null && _valid.hasMatch(key);

  /// A key after the valid key [a], or the first key for an empty one:
  /// the first digit that can grow grows, so keys stay short.
  static String after(String a) {
    for (var i = 0; i < a.length; i++) {
      final d = digits.indexOf(a[i]);
      if (d < 0) break;
      if (d < digits.length - 1) return '${a.substring(0, i)}${digits[d + 1]}';
    }
    return '$a${digits[digits.length ~/ 2]}';
  }

  /// A key between [a] and [b]: [a] valid or empty, [b] valid, [a]
  /// before [b].
  static String between(String a, String b) {
    var n = 0;
    while (n < b.length && (n < a.length ? a[n] : '0') == b[n]) {
      n++;
    }
    if (n >= b.length) return after(a);
    final prefix = b.substring(0, n);
    final da = n < a.length ? digits.indexOf(a[n]) : 0;
    final db = digits.indexOf(b[n]);
    if (da < 0 || db <= da) return after(a);
    if (db - da > 1) return '$prefix${digits[(da + db) ~/ 2]}';
    if (b.length > n + 1) return b.substring(0, n + 1);
    final rest = n < a.length ? a.substring(n + 1) : '';
    return '$prefix${digits[da]}${after(rest)}';
  }

  /// The key for a place after [a] and before [b], either null for no
  /// Line there.
  static String place(String? a, String? b) => switch ((a, b)) {
    (null, null) => after(''),
    (null, final b?) => between('', b),
    (final a?, null) => after(a),
    (final a?, final b?) => between(a, b),
  };
}

/// One line of a Checklist that is checked off (CONTEXT.md).
class Line {
  /// Entity id, `line:<id>`.
  final String id;
  final String noteId;
  final String text;

  /// Whether it shows checked: a Line with a group when every Line of
  /// the group is, any other when it was checked last.
  final bool checked;

  /// When it was checked, as its own entry says; null while it is not.
  /// A Line with a group may show checked without one.
  final DateTime? checkedAt;

  /// The Line it shows under, or null for one at the top.
  final String? parent;

  /// Its place as stored ([LineOrder]).
  final String? order;

  const Line({
    required this.id,
    required this.noteId,
    required this.text,
    required this.checked,
    required this.checkedAt,
    required this.parent,
    required this.order,
  });

  /// Whether it shows under a parent, in its group.
  bool get inGroup => parent != null;

  /// Whether it shows checked by a check made on [day] by [wallClock].
  bool checkedOn(Day day, WallClock wallClock) => switch (checkedAt) {
    final at? when checked => Day.of(wallClock(at)) == day,
    _ => false,
  };
}

/// A deleted Line of a Checklist or Shopping List (#268), for its folded
/// "Removed Lines": it can be restored.
class DeletedLine {
  /// Entity id, `line:<id>`.
  final String id;
  final String text;

  /// When it was deleted.
  final DateTime deleted;

  const DeletedLine({
    required this.id,
    required this.text,
    required this.deleted,
  });
}

/// The deleted Lines of the Note [noteId] of the list [making], those a
/// restore brings back, the last deleted first; none without a list.
List<DeletedLine> deletedLinesOf(Store store, String noteId, String? making) {
  if (making == null) return const [];
  final found = <DeletedLine>[];
  for (final id in store.entitiesOfType(ChecklistKeys.typeLine)) {
    final fields = store.currentFields(id);
    if (fields[ChecklistKeys.note] != noteId ||
        fields[ChecklistKeys.made] != making) {
      continue;
    }
    final deleted = DateTime.tryParse(fields[ChecklistKeys.trashed] ?? '');
    if (deleted == null) continue;
    found.add(
      DeletedLine(
        id: id,
        text: StoredText.read(fields[ChecklistKeys.text]).text,
        deleted: deleted.toUtc(),
      ),
    );
  }
  found.sort((a, b) {
    final byDeleted = b.deleted.compareTo(a.deleted);
    return byDeleted != 0 ? byDeleted : a.id.compareTo(b.id);
  });
  return found;
}

/// An Occurrence of the Routine [routineId]: one a Checklist is checked
/// for.
typedef RoutineOccurrence = ({String routineId, Occurrence occurrence});

/// A Checklist on today's Agenda (#219) and how it shows there: every
/// open Line under its name for [ListOnAgenda.lines], its name with the
/// count for [ListOnAgenda.count].
typedef ChecklistAgendaRow = ({Checklist list, ListOnAgenda shows});

/// A Note whose Lines are checked off (CONTEXT.md).
class Checklist {
  final String noteId;

  /// The id of its making, as the Note's `kind` names it.
  final String making;

  /// Every Line, in the order they show: each parent followed by its
  /// group.
  final List<Line> lines;

  /// The Occurrence its Lines show checked for, or null when they show
  /// their own checks.
  final RoutineOccurrence? on;

  const Checklist(this.noteId, this.making, this.lines, {this.on});

  /// The Line [id], or null.
  Line? line(String id) {
    for (final line in lines) {
      if (line.id == id) return line;
    }
    return null;
  }

  /// The group of the Line [id]: the Lines under it, in order.
  List<Line> groupOf(String id) => [
    for (final line in lines)
      if (line.parent == id) line,
  ];

  /// How many Lines show checked, and how many there are.
  int get checkedCount => lines.where((l) => l.checked).length;
  int get count => lines.length;

  /// How many Lines do not show checked: "3 of 7 open" on the Agenda.
  int get openCount => count - checkedCount;

  bool get allChecked => lines.every((l) => l.checked);
}

/// Making Notes Checklists and back, and adding, changing, moving and
/// checking their Lines (ADR 0030).
class Checklists {
  final Store store;

  Checklists(this.store);

  /// The Checklist of the Note [noteId], or null when it is none: a
  /// plain Note, a Tally (the Tally wins), or no Note.
  Checklist? byNote(String noteId) => ofNotes([noteId])[noteId];

  /// Whether the Note [noteId] is a Checklist.
  bool isChecklist(String noteId) => _making(noteId) != null;

  /// The Checklists of the Notes [noteIds] that are one, read in one
  /// pass over the Lines: for a list that shows many Notes in full. The
  /// Notes and the Lines are read in a few queries however many there
  /// are (obf-1069).
  Map<String, Checklist> ofNotes(Iterable<String> noteIds) {
    final makings = makingsOf(noteIds);
    if (makings.isEmpty) return const {};
    final raw = <String, List<_Raw>>{};
    final ever = store.everOfType(ChecklistKeys.typeLine);
    final read = store.currentFieldsOf(ever);
    for (final id in ever) {
      // As [Store.entitiesOfType] lists them.
      final fields = read[id];
      if (fields == null ||
          fields[ChecklistKeys.type] != ChecklistKeys.typeLine) {
        continue;
      }
      final note = fields[ChecklistKeys.note];
      if (note == null || fields[ChecklistKeys.trashed] != null) continue;
      final making = makings[note];
      if (making == null || fields[ChecklistKeys.made] != making) continue;
      (raw[note] ??= []).add(_Raw(id, fields));
    }
    return {
      for (final MapEntry(key: note, value: making) in makings.entries)
        note: Checklist(note, making, _shown(note, raw[note] ?? [])),
    };
  }

  /// The Checklist of the Note the Routine of [on] was spawned from,
  /// checked as for that Occurrence: only the checks made for it count,
  /// so every new Occurrence starts with no Line checked. Null when the
  /// Routine is none or its Note no Checklist.
  Checklist? forOccurrence(RoutineOccurrence on) {
    final routines = Routines(store);
    final routine = routines.byId(on.routineId);
    final note = routine == null ? null : routines.note(routine);
    final list = note == null ? null : byNote(note.id);
    if (list == null) return null;
    return _checkedFor(list, on, LineChecks.read(store, on.routineId));
  }

  /// The Occurrence the Checklist of [noteId] is checked for now, with
  /// days as [wallClock] shows them; null while the Note has no Routine
  /// or Reminder out of the trash. Of all of theirs, those on the latest
  /// day up to today that has any: the first not Done, else the last.
  /// Before their first day, the first of them.
  RoutineOccurrence? occurrenceNow(String noteId, WallClock wallClock) =>
      _now(Routines(store).ofNote(noteId), Day.today(store.clock(), wallClock));

  /// The Checklist of [noteId] as it shows now: checked for the
  /// Occurrence it is on ([occurrenceNow]), or by its own checks while
  /// the Note has no Routine or Reminder.
  Checklist? shownNow(String noteId, WallClock wallClock) =>
      ofNotesNow([noteId], wallClock)[noteId];

  /// [ofNotes] as [shownNow] shows each, in one pass over the Lines and
  /// the Routines.
  Map<String, Checklist> ofNotesNow(
    Iterable<String> noteIds,
    WallClock wallClock,
  ) {
    final lists = ofNotes(noteIds);
    if (lists.isEmpty) return lists;
    final routines = Routines(store);
    final spawned = <String, List<Routine>>{};
    for (final routine in routines.all()) {
      final note = routines.note(routine)?.id;
      if (note != null && lists.containsKey(note)) {
        (spawned[note] ??= []).add(routine);
      }
    }
    final today = Day.today(store.clock(), wallClock);
    final on = {
      for (final id in lists.keys) id: ?_now(spawned[id] ?? const [], today),
    };
    // The checks of every Routine they are on, read in one go.
    final checks = store.historiesOf([for (final o in on.values) o.routineId]);
    return {
      for (final MapEntry(key: id, value: list) in lists.entries)
        id: switch (on[id]) {
          null => list,
          final on => _checkedFor(
            list,
            on,
            LineChecks.read(
              store,
              on.routineId,
              checks[on.routineId] ?? const [],
            ),
          ),
        },
    };
  }

  /// [list] with its Lines checked as [checks] hold them for [on].
  static Checklist _checkedFor(
    Checklist list,
    RoutineOccurrence on,
    LineChecks checks,
  ) {
    final key = on.occurrence.key;
    final groupChecked = <String, bool>{};
    for (final line in list.lines) {
      if (line.parent case final parent?) {
        groupChecked[parent] =
            (groupChecked[parent] ?? true) && checks.checked(key, line.id);
      }
    }
    return Checklist(list.noteId, list.making, [
      for (final line in list.lines)
        Line(
          id: line.id,
          noteId: line.noteId,
          text: line.text,
          checked: groupChecked[line.id] ?? checks.checked(key, line.id),
          checkedAt: checks.checkedAt(key, line.id),
          parent: line.parent,
          order: line.order,
        ),
    ], on: on);
  }

  /// The Occurrence of [routines] a Checklist is on [today]
  /// ([occurrenceNow]).
  static RoutineOccurrence? _now(List<Routine> routines, Day today) {
    Day? latest;
    for (final routine in routines) {
      var day = _lastDay(routine.schedule, today);
      // A one-time Occurrence Tomorrow added counts as any other.
      for (final moved in routine.moved) {
        if (moved.day > today) break;
        if (day == null || moved.day > day) day = moved.day;
      }
      if (day != null && (latest == null || day > latest)) latest = day;
    }
    final found = <(Routine, Occurrence)>[
      for (final routine in routines)
        if (latest != null)
          for (final occurrence in routine.on(latest)) (routine, occurrence)
        else if (routine.firstFrom(today) case final occurrence?)
          (routine, occurrence),
    ];
    if (found.isEmpty) return null;
    found.sort((a, b) {
      final byTime = a.$2.compareTo(b.$2);
      return byTime != 0 ? byTime : a.$1.id.compareTo(b.$1.id);
    });
    var (routine, occurrence) = found.first;
    if (latest != null) {
      (routine, occurrence) = found.firstWhere(
        (f) => f.$1.doneAt(f.$2) == null && f.$1.skippedAt(f.$2) == null,
        orElse: () => found.last,
      );
    }
    return (routineId: routine.id, occurrence: occurrence);
  }

  /// The latest day up to [today] on which [schedule] has an Occurrence,
  /// looked for in ever wider spans before it; null for none.
  static Day? _lastDay(Schedule schedule, Day today) {
    final start = schedule.start;
    if (start > today) return null;
    for (final span in const [0, 7, 62, 400]) {
      var from = today.addDays(-span);
      if (from < start) from = start;
      final found = schedule.between(from, today);
      if (found.isNotEmpty) return found.last.day;
      if (from == start) return null;
    }
    return schedule.between(start, today).lastOrNull?.day;
  }

  /// The Checklists on today's Agenda (#143, #219): each not in the
  /// trash nor merged, with no Routine or Reminder out of the trash, that
  /// this person does not keep [ListOnAgenda.off] and that has a Line
  /// open, with how it shows ([onAgenda]); oldest capture first. One with
  /// a Routine shows as its Occurrence instead. Each list says how many
  /// Lines are open of how many ([Checklist.openCount],
  /// [Checklist.count]); the apps show one of a locked Area set to
  /// Masked as a row that tells nothing of it, as a Shopping List's.
  /// With [checkedToday], the wall clock today is read on, a list whose
  /// open Lines were all checked today shows too, its Lines struck for
  /// the day (#276). Reading writes nothing.
  List<ChecklistAgendaRow> agendaRows({WallClock? checkedToday}) {
    final notes = Notes(store);
    final routines = Routines(store);
    final spawned = {for (final r in routines.all()) ?routines.note(r)?.id};
    final own = <String, bool>{};
    final shown = <(Note, ListOnAgenda)>[];
    for (final id in store.entitiesOfType(NoteKeys.typeNote)) {
      if (_making(id) == null || spawned.contains(id)) continue;
      final shows = _onAgenda(id, own);
      if (shows == ListOnAgenda.off) continue;
      if (notes.byId(id) case final note?
          when !note.isTrashed && !note.isMerged) {
        shown.add((note, shows));
      }
    }
    shown.sort((a, b) {
      final byCapture = a.$1.captured.compareTo(b.$1.captured);
      return byCapture != 0 ? byCapture : a.$1.id.compareTo(b.$1.id);
    });
    final lists = ofNotes([for (final (n, _) in shown) n.id]);
    // The clock is read only when asked for.
    final today = switch (checkedToday) {
      final wall? => (day: Day.today(store.clock(), wall), wall: wall),
      null => null,
    };
    bool listed(Checklist list) =>
        list.openCount > 0 ||
        switch (today) {
          (:final day, :final wall) => list.lines.any(
            (l) => l.checkedOn(day, wall),
          ),
          null => false,
        };
    return [
      for (final (note, shows) in shown)
        if (lists[note.id] case final list? when listed(list))
          (list: list, shows: shows),
    ];
  }

  /// How the Checklist of [noteId] shows on today's Agenda for this
  /// person (#219), as one of the user's own Devices chose last: off,
  /// one row with its count, or, for a list nobody chose for or a value
  /// no app writes, every open Line, as #143's "on" showed it. What
  /// another person's Device wrote counts for nothing, so in a Shared
  /// Area each person decides for their own Agenda.
  ListOnAgenda onAgenda(String noteId) => _onAgenda(noteId, {});

  ListOnAgenda _onAgenda(String noteId, Map<String, bool> own) =>
      switch (store.currentByOwn(
        '${ChecklistKeys.agendaPrefix}$noteId',
        ChecklistKeys.agenda,
        own,
      )) {
        ChecklistKeys.agendaOff => ListOnAgenda.off,
        final code when code == ListOnAgenda.count.code => ListOnAgenda.count,
        _ => ListOnAgenda.lines,
      };

  /// Whether "Show on the Agenda" applies to the Note [noteId]: a
  /// Checklist not in the trash nor merged, with no Routine or Reminder
  /// out of the trash; one with a Routine shows as its Occurrence.
  bool mayShowOnAgenda(String noteId) {
    final note = Notes(store).byId(noteId);
    return note != null &&
        !note.isTrashed &&
        !note.isMerged &&
        _making(noteId) != null &&
        Routines(store).ofNote(noteId).isEmpty;
  }

  /// Sets how the Checklist of [noteId] shows on the Agenda for this
  /// person alone (#219), kept like an Override: on the user's own
  /// Devices only, whatever their role in its Area. A choice it already
  /// shows by writes nothing, as every Device reads no choice as every
  /// open Line.
  void setOnAgenda(String noteId, ListOnAgenda shows) {
    if (_making(noteId) == null) {
      throw ArgumentError.value(noteId, 'noteId', 'not a Checklist');
    }
    if (onAgenda(noteId) == shows) return;
    store.append(
      '${ChecklistKeys.agendaPrefix}$noteId',
      ChecklistKeys.agenda,
      shows.code,
    );
  }

  /// Whether this Device may make the Note [noteId] a Checklist: a Note
  /// in the lists, of a text known here and not code, neither a Tally
  /// nor a list already, which it may change.
  bool mayMake(String noteId) {
    final note = Notes(store).byId(noteId);
    return note != null &&
        !note.isTrashed &&
        !note.isMerged &&
        note.textEditable &&
        note.textFormat != TextFormats.code &&
        parseListKind(store.current(noteId, ChecklistKeys.kind)) == null &&
        !Tallies(store).isTally(noteId) &&
        !Sessions(store).isSessionNote(noteId) &&
        store.mayChange(noteId);
  }

  /// Makes the Note [noteId] a Checklist named by its first line, as a
  /// new list is from the name typed for it: its first line stays its
  /// text, every other line not blank becomes a Line, under the line
  /// above when it starts with a space or a tab, checked when it starts
  /// with "✓ ", in a formatted text without the mark of an item or a
  /// quote ([parseLine]). Takes it out of Unsorted, as a Tally does. The
  /// text keeps its format. Typed text is made a Checklist by
  /// [makeFromText].
  void make(String noteId) => _make(noteId, fromText: false);

  /// Makes the typed text of the Note [noteId] a Checklist (#309), as
  /// [make] does but with every line a Line unless the first looks like
  /// a heading ([listOfText]): only then is it the Name, else the list
  /// has none.
  void makeFromText(String noteId) => _make(noteId, fromText: true);

  void _make(String noteId, {required bool fromText}) {
    final note = Notes(store).byId(noteId);
    if (note == null || !mayMake(noteId)) {
      throw StateError('$noteId may not be made a Checklist here');
    }
    final markdown = note.textFormat == TextFormats.markdown;
    final (name: title, lines: parsed) = fromText
        ? listOfText(note.text, markdown: markdown)
        : namedList(note.text, markdown: markdown);
    final making = Store.newId();
    store.batch(() {
      store.append(noteId, ChecklistKeys.kind, ChecklistKeys.kindOf(making));
      if (title != note.text) {
        store.append(
          noteId,
          NoteKeys.text,
          StoredText.of(note.textFormat, title).encode(),
        );
      }
      if (!note.spawned) {
        store.append(
          noteId,
          NoteKeys.spawned,
          store.clock().toUtc().toIso8601String(),
        );
      }
      var key = '';
      for (final (i, line) in parsed.indexed) {
        key = LineOrder.after(key);
        writeLine(
          store,
          noteId,
          making,
          text: line.text,
          order: key,
          indent: i > 0 && line.indent,
          checked: line.checked,
        );
      }
    });
  }

  /// Turns the Checklist of [noteId] back into a plain Note: every Line
  /// goes into its text, one per line, under its text, a checked one
  /// marked "✓ ", one of a group indented, in the format the text is in.
  /// The Lines and their checks stay in the log.
  void toPlain(String noteId) {
    final (note, list) = _requireList(noteId);
    if (!store.mayChange(noteId)) throw StateError('may not change $noteId');
    if (!note.textEditable) {
      throw StateError('the text of $noteId is in a format not known here');
    }
    final text = plainText(note.text, list);
    store.batch(() {
      store.append(
        noteId,
        NoteKeys.text,
        StoredText.of(note.textFormat, text).encode(),
      );
      store.append(noteId, ChecklistKeys.kind, null);
    });
  }

  /// The text the Checklist [list] of a Note titled [title] goes back
  /// to.
  static String plainText(String title, Checklist list) => [
    if (title.isNotEmpty) title,
    for (final line in list.lines)
      '${line.inGroup ? ChecklistKeys.groupIndent : ''}'
          '${line.checked ? ChecklistKeys.checkMark : ''}${line.text}',
  ].join('\n');

  /// Whether this Device may add Lines to the Checklist of [noteId] and
  /// check them: anywhere it holds a role.
  bool mayCheck(String noteId) => store.mayWriteIn(noteId);

  /// Whether this Device may rename, delete, move and indent the Line
  /// [lineId]: in no Shared Area or one it manages, or as the author of
  /// the Line or of its Note.
  bool mayEdit(String lineId) {
    if (store.mayChange(lineId)) return true;
    final note = store.current(lineId, ChecklistKeys.note);
    return note != null && store.mayChange(note);
  }

  /// Adds a Line holding [text] to the Checklist of [noteId] at [at], an
  /// index in the order the Lines show, or at the end; under the Line
  /// above with [indent]. Anyone with a role in its Area may. Returns
  /// its id.
  String add(String noteId, String text, {int? at, bool indent = false}) {
    final (_, list) = _requireList(noteId);
    if (!mayCheck(noteId)) {
      throw StateError('no role in the Shared Area of $noteId');
    }
    final named = lineText(text);
    final lines = list.lines;
    final pos = switch (at) {
      null => lines.length,
      final at when at < 0 => throw RangeError.value(at, 'at'),
      final at => at > lines.length ? lines.length : at,
    };
    final key = _keyAt(lines, pos);
    return store.batch(
      () => writeLine(
        store,
        noteId,
        list.making,
        text: named,
        order: key,
        indent: indent && pos > 0,
      ),
    );
  }

  /// Renames the Line [lineId].
  void rename(String lineId, String text) {
    final (_, line) = _requireEditable(lineId);
    final named = lineText(text);
    if (named == line.text) return;
    store.append(lineId, ChecklistKeys.text, StoredText.plain(named).encode());
  }

  /// Deletes the Line [lineId]; its group, as far as this Device may
  /// change it, comes up to the top. It can be restored.
  void delete(String lineId) {
    final (list, _) = _requireEditable(lineId);
    final at = store.clock().toUtc().toIso8601String();
    store.batch(() {
      store.append(lineId, ChecklistKeys.trashed, at);
      for (final line in list.groupOf(lineId)) {
        if (mayEdit(line.id)) store.append(line.id, ChecklistKeys.indent, null);
      }
    });
  }

  /// Brings the deleted Line [lineId] back, where it was.
  void restore(String lineId) {
    final fields = store.currentFields(lineId);
    final note = fields[ChecklistKeys.note];
    if (fields[ChecklistKeys.type] != ChecklistKeys.typeLine ||
        note == null ||
        fields[ChecklistKeys.trashed] == null ||
        fields[ChecklistKeys.made] != _making(note)) {
      throw ArgumentError.value(lineId, 'lineId', 'not a deleted Line');
    }
    if (!mayEdit(lineId)) throw StateError('may not change $lineId');
    store.append(lineId, ChecklistKeys.trashed, null);
  }

  /// The deleted Lines of the Checklist of [noteId] that [restore]
  /// brings back, the last deleted first; none when it is no Checklist.
  List<DeletedLine> deletedLines(String noteId) =>
      deletedLinesOf(store, noteId, _making(noteId));

  /// Moves the Line [lineId], with its group, to just before the Line
  /// [before], or to the end. A single Line moved before a Line of a
  /// group joins that group; one placed before a Line at the top comes
  /// to the top. A Line with a group never goes into another: placed in
  /// one, it goes after it.
  void move(String lineId, {String? before}) {
    final (list, line) = _requireEditable(lineId);
    final block = [line, ...list.groupOf(lineId)];
    final moving = {for (final l in block) l.id};
    if (before != null && moving.contains(before)) return;
    final rest = [
      for (final l in list.lines)
        if (!moving.contains(l.id)) l,
    ];
    var pos = rest.length;
    if (before != null) {
      pos = rest.indexWhere((l) => l.id == before);
      if (pos < 0) {
        throw ArgumentError.value(before, 'before', 'not a Line of the list');
      }
    }
    final grouped = block.length > 1;
    if (grouped) {
      while (pos < rest.length && rest[pos].inGroup) {
        pos++;
      }
    }
    final indent = !grouped && pos < rest.length && rest[pos].inGroup;
    var (a, b) = _neighbours(rest, pos);
    store.batch(() {
      for (final l in block) {
        final key = LineOrder.place(a, b);
        store.append(l.id, ChecklistKeys.order, key);
        a = key;
      }
      if (!grouped && indent != _indented(lineId)) {
        store.append(lineId, ChecklistKeys.indent, indent ? 'true' : null);
      }
    });
  }

  /// Puts the Line [lineId] under the Line above it, or with [under]
  /// false back at the top, where it is; the Lines under it then follow
  /// it. A Line at the very top has nothing to go under.
  void indent(String lineId, {bool under = true}) {
    final (list, _) = _requireEditable(lineId);
    if (under && list.lines.first.id == lineId) {
      throw ArgumentError.value(lineId, 'lineId', 'no Line above');
    }
    if (under == _indented(lineId)) return;
    store.append(lineId, ChecklistKeys.indent, under ? 'true' : null);
  }

  /// Checks the Line [lineId]: a Line with a group checks its whole
  /// group, and the last Line of a group checked checks its parent.
  /// Every Line that changes gets an entry of its own: on the Line, or
  /// with [on] on its Routine, for that Occurrence only.
  void check(String lineId, {RoutineOccurrence? on}) =>
      _setChecked(lineId, true, on);

  /// Unchecks the Line [lineId]: a Line with a group unchecks its whole
  /// group, and one of a group unchecks its parent; with [on] for that
  /// Occurrence only.
  void uncheck(String lineId, {RoutineOccurrence? on}) =>
      _setChecked(lineId, false, on);

  /// Unchecks every Line of the Checklist of [noteId], to use it again;
  /// with [on] for that Occurrence only.
  void uncheckAll(String noteId, {RoutineOccurrence? on}) {
    final (_, list) = _requireList(noteId);
    final checks = on == null ? null : _requireOccurrence(on, noteId);
    if (on == null && !mayCheck(noteId)) {
      throw StateError('no role in the Shared Area of $noteId');
    }
    store.batch(() {
      for (final line in list.lines) {
        if (on != null && checks != null) {
          if (checks.checked(on.occurrence.key, line.id)) {
            store.append(
              on.routineId,
              ChecklistKeys.checkFor(on.occurrence, line.id),
              null,
            );
          }
        } else if (_checkedOwn(line.id)) {
          store.append(line.id, ChecklistKeys.checked, null);
        }
      }
    });
  }

  void _setChecked(String lineId, bool checked, RoutineOccurrence? on) {
    final (own, ownLine) = _requireLine(lineId);
    final checks = on == null ? null : _requireOccurrence(on, own.noteId);
    if (on == null && !mayCheck(own.noteId)) {
      throw StateError('no role in the Shared Area of ${own.noteId}');
    }
    final list = on != null && checks != null
        ? _checkedFor(own, on, checks)
        : own;
    final line = list.line(lineId) ?? ownLine;
    final group = list.groupOf(lineId);
    final changed = <Line>[line, ...group];
    if (line.parent case final parent?) {
      final siblings = list.groupOf(parent);
      final rest = siblings.where((l) => l.id != lineId);
      if (list.line(parent) case final above?
          when !checked || rest.every((l) => l.checked)) {
        changed.add(above);
      }
    }
    final at = store.clock().toUtc().toIso8601String();
    store.batch(() {
      for (final l in changed) {
        if (on != null && checks != null) {
          if (checks.checked(on.occurrence.key, l.id) == checked) continue;
          store.append(
            on.routineId,
            ChecklistKeys.checkFor(on.occurrence, l.id),
            checked ? at : null,
          );
          continue;
        }
        if (_checkedOwn(l.id) == checked) continue;
        store.append(l.id, ChecklistKeys.checked, checked ? at : null);
      }
    });
  }

  /// The checks of the Routine of [on], which must be one out of the
  /// trash spawned from the Note [noteId], due then, that this Device may
  /// check off.
  LineChecks _requireOccurrence(RoutineOccurrence on, String noteId) {
    final routines = Routines(store);
    final routine = routines.byId(on.routineId);
    if (routine == null ||
        routine.isTrashed ||
        (routine.noteId != noteId && routines.note(routine)?.id != noteId)) {
      throw ArgumentError.value(on.routineId, 'on', 'no Routine of $noteId');
    }
    if (!routine.has(on.occurrence)) {
      throw ArgumentError.value(on.occurrence, 'on', 'not due then');
    }
    if (!store.mayCheckOff(on.routineId)) {
      throw StateError('no role in the Shared Area of ${on.routineId}');
    }
    return LineChecks.read(store, on.routineId);
  }

  /// Whether the Line [id] itself was checked last.
  bool _checkedOwn(String id) =>
      store.current(id, ChecklistKeys.checked) != null;

  bool _indented(String id) =>
      store.current(id, ChecklistKeys.indent) == 'true';

  /// The making of the Checklist the Note [noteId] is now, or null when
  /// it is no Checklist: no Note, another list, or a Tally.
  String? _making(String noteId) =>
      _makingOf(noteId, store.currentFields(noteId));

  /// The making of each of [noteIds] that is a Checklist now, as
  /// [isChecklist] tells it, in their order: their fields read in one
  /// query rather than one per Note (obf-1069).
  Map<String, String> makingsOf(Iterable<String> noteIds) {
    // What a list of the Notes read already is not read again.
    final read = Notes(store).currentFieldsOf(noteIds);
    final makings = <String, String>{};
    for (final id in noteIds) {
      if (_makingOf(id, read[id] ?? const {}) case final making?) {
        makings[id] = making;
      }
    }
    return makings;
  }

  /// The making of the Checklist the Note [noteId] of the current
  /// [fields] is ([_making]).
  String? _makingOf(String noteId, Map<String, String?> fields) {
    if (fields[NoteKeys.type] != NoteKeys.typeNote) return null;
    final kind = parseListKind(fields[ChecklistKeys.kind]);
    if (kind == null || kind.list != ChecklistKeys.checklist) return null;
    if (Tallies(store).isTally(noteId)) return null;
    return kind.making;
  }

  /// [raw] in the order they show, each with its parent and what shows
  /// checked.
  static List<Line> _shown(String noteId, List<_Raw> raw) {
    raw.sort((a, b) {
      final av = LineOrder.isValid(a.order);
      final bv = LineOrder.isValid(b.order);
      if (av != bv) return av ? -1 : 1;
      final byOrder = (a.order ?? '').compareTo(b.order ?? '');
      return byOrder != 0 ? byOrder : a.id.compareTo(b.id);
    });
    final parents = <String?>[];
    String? top;
    for (final r in raw) {
      if (r.indent && top != null) {
        parents.add(top);
      } else {
        top = r.id;
        parents.add(null);
      }
    }
    final groupChecked = <String, bool>{};
    for (final (i, r) in raw.indexed) {
      if (parents[i] case final parent?) {
        groupChecked[parent] = (groupChecked[parent] ?? true) && r.checked;
      }
    }
    return [
      for (final (i, r) in raw.indexed)
        Line(
          id: r.id,
          noteId: noteId,
          text: r.text,
          checked: groupChecked[r.id] ?? r.checked,
          checkedAt: r.checkedAt,
          parent: parents[i],
          order: r.order,
        ),
    ];
  }

  /// The valid keys around the place [pos] of [lines]: the last one
  /// before it, and the first one after it past that one; null for none.
  static (String?, String?) _neighbours(List<Line> lines, int pos) {
    String? a;
    for (var i = pos - 1; i >= 0; i--) {
      if (LineOrder.isValid(lines[i].order)) {
        a = lines[i].order;
        break;
      }
    }
    String? b;
    for (var i = pos; i < lines.length; i++) {
      final key = lines[i].order;
      if (key != null &&
          LineOrder.isValid(key) &&
          (a == null || key.compareTo(a) > 0)) {
        b = key;
        break;
      }
    }
    return (a, b);
  }

  static String _keyAt(List<Line> lines, int pos) {
    final (a, b) = _neighbours(lines, pos);
    return LineOrder.place(a, b);
  }

  /// The Note [noteId], not in the trash, and its Checklist.
  (Note, Checklist) _requireList(String noteId) {
    final note = Notes(store).byId(noteId);
    final list = byNote(noteId);
    if (note == null || note.isTrashed || list == null) {
      throw ArgumentError.value(noteId, 'noteId', 'not a Checklist');
    }
    return (note, list);
  }

  /// The Checklist the shown Line [lineId] lies in, its Note not in the
  /// trash, and the Line.
  (Checklist, Line) _requireLine(String lineId) {
    final note = store.current(lineId, ChecklistKeys.note);
    final list = note == null ? null : byNote(note);
    final line = list?.line(lineId);
    final trashed =
        note == null || (Notes(store).byId(note)?.isTrashed ?? true);
    if (list == null || line == null || trashed) {
      throw ArgumentError.value(lineId, 'lineId', 'not a Line of a Checklist');
    }
    return (list, line);
  }

  (Checklist, Line) _requireEditable(String lineId) {
    final found = _requireLine(lineId);
    if (!mayEdit(lineId)) throw StateError('may not change $lineId');
    return found;
  }
}

/// [text] on one line and trimmed, as a Line holds it; an empty one is
/// refused.
String lineText(String text) {
  final trimmed = text.replaceAll(RegExp('[\r\n]+'), ' ').trim();
  if (trimmed.isEmpty) {
    throw ArgumentError.value(text, 'text', 'must not be empty');
  }
  return trimmed;
}

/// A Line as [Checklists] reads it from its fields.
class _Raw {
  final String id;
  final String text;
  final String? order;
  final bool indent;
  final bool checked;
  final DateTime? checkedAt;

  _Raw(this.id, Map<String, String?> fields)
    : text = StoredText.read(fields[ChecklistKeys.text]).text,
      order = fields[ChecklistKeys.order],
      indent = fields[ChecklistKeys.indent] == 'true',
      checked = fields[ChecklistKeys.checked] != null,
      checkedAt = DateTime.tryParse(fields[ChecklistKeys.checked] ?? '')
          ?.toUtc();

  /// The Line [id] of [fields] checked as [check] says.
  _Raw.checkedBy(this.id, Map<String, String?> fields, Entry? check)
    : text = StoredText.read(fields[ChecklistKeys.text]).text,
      order = fields[ChecklistKeys.order],
      indent = fields[ChecklistKeys.indent] == 'true',
      checked = check?.value != null,
      checkedAt = DateTime.tryParse(check?.value ?? '')?.toUtc();
}

/// The checks of Lines a Routine holds for its Occurrences (ADR 0030),
/// only what counts: in a Shared Area what the roles allow (ADR 0013),
/// anywhere else what the user's own Devices wrote.
class LineChecks {
  /// By Occurrence key, the check entry of each Line that holds.
  final Map<String, Map<String, Entry>> byOccurrence;

  const LineChecks._(this.byOccurrence);

  /// Reads the checks of the Routine [id] from [history], its own by
  /// default.
  factory LineChecks.read(Store store, String id, [List<Entry>? history]) {
    final area = store.areaOf(id);
    final shared = area != null && store.isShared(area);
    final own = <String, bool>{};
    final latest = <String, Map<String, Entry>>{};
    for (final e in history ?? store.history(id)) {
      if (!e.field.startsWith(ChecklistKeys.checkPrefix)) continue;
      if (!shared &&
          !own.putIfAbsent(e.device, () => store.writtenByOwn(e.device))) {
        continue;
      }
      final rest = e.field.substring(ChecklistKeys.checkPrefix.length);
      final at = rest.indexOf('@');
      if (at <= 0) continue;
      final key = rest.substring(0, at);
      final line = rest.substring(at + 1);
      if (Occurrence.tryParse(key)?.key != key || !_isLine(line)) continue;
      final checks = latest.putIfAbsent(key, () => {});
      final held = checks[line];
      if (held == null || Store.latestWins(e, held) > 0) checks[line] = e;
    }
    return LineChecks._(latest);
  }

  /// Whether the Line [lineId] itself is checked for the Occurrence
  /// [key].
  bool checked(String key, String lineId) =>
      byOccurrence[key]?[lineId]?.value != null;

  /// When the Line [lineId] was checked for the Occurrence [key], as its
  /// check says; null while it is not.
  DateTime? checkedAt(String key, String lineId) =>
      DateTime.tryParse(byOccurrence[key]?[lineId]?.value ?? '')?.toUtc();

  /// The Occurrences whose every Line is checked, by key, each with the
  /// moment of its last check: the Lines of the making that check's Line
  /// belongs to, a making of a Checklist of a Note of [noteIds], not
  /// deleted, but those added after it and not checked then. Never one
  /// without a Line.
  Map<String, DateTime> done(Store store, Set<String> noteIds) {
    if (byOccurrence.isEmpty) return const {};
    final lines = <String, Map<String, String?>>{};
    for (final id in store.entitiesOfType(ChecklistKeys.typeLine)) {
      final fields = store.currentFields(id);
      if (noteIds.contains(fields[ChecklistKeys.note])) lines[id] = fields;
    }
    final added = <String, DateTime?>{};
    // When it was added: its earliest `$type`, the same on every Device.
    DateTime? addedAt(String id) => added.putIfAbsent(id, () {
      DateTime? first;
      for (final e in store.history(id)) {
        if (e.field != ChecklistKeys.type) continue;
        if (first == null || e.date.isBefore(first)) first = e.date;
      }
      return first;
    });
    final done = <String, DateTime>{};
    for (final MapEntry(:key, value: checks) in byOccurrence.entries) {
      Entry? last;
      String? lastLine;
      for (final MapEntry(key: line, value: e) in checks.entries) {
        if (e.value == null) continue;
        if (last == null || Store.latestWins(e, last) > 0) {
          last = e;
          lastLine = line;
        }
      }
      final of = lines[lastLine];
      if (last == null || of == null) continue;
      final note = of[ChecklistKeys.note];
      final made = of[ChecklistKeys.made];
      if (note == null || made == null || !_ofChecklist(store, note, made)) {
        continue;
      }
      final raw = <_Raw>[];
      for (final MapEntry(key: id, value: fields) in lines.entries) {
        if (fields[ChecklistKeys.note] != note ||
            fields[ChecklistKeys.made] != made ||
            fields[ChecklistKeys.trashed] != null) {
          continue;
        }
        final check = checks[id];
        final at = addedAt(id);
        if (check?.value == null && at != null && at.isAfter(last.date)) {
          continue;
        }
        raw.add(_Raw.checkedBy(id, fields, check));
      }
      if (raw.isEmpty) continue;
      if (Checklists._shown(note, raw).every((l) => l.checked)) {
        done[key] = last.date;
      }
    }
    return done;
  }

  /// Whether the Note [note] was ever a Checklist of the making [made]:
  /// the Lines of a Shopping List count for no Occurrence.
  static bool _ofChecklist(Store store, String note, String made) {
    final kind = ChecklistKeys.kindOf(made);
    return store
        .history(note)
        .any((e) => e.field == ChecklistKeys.kind && e.value == kind);
  }

  static bool _isLine(String id) =>
      id.length > ChecklistKeys.linePrefix.length &&
      id.startsWith(ChecklistKeys.linePrefix) &&
      !id.contains('@') &&
      !id.contains(',');
}

/// One line of a text as it becomes a Line.
typedef ParsedLine = ({String text, bool indent, bool checked});

/// The lines of [text]: split at every line break, `\r\n` and a lone
/// `\r` among them.
List<String> splitLines(String text) =>
    text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');

/// The Line the text line [row] becomes, or null for a blank one: under
/// the line above when it starts with a space or a tab, checked when its
/// text starts with "✓ ". In a [markdown] text, the mark of a bulleted
/// or numbered item or a quote goes first: "- milk", "1. milk" and
/// "> milk" become "milk", and "  - milk" goes under the line above.
ParsedLine? parseLine(String row, {bool markdown = false}) {
  var text = (markdown ? _withoutItemMark(row) : row).trim();
  if (text.isEmpty) return null;
  final indent = row.startsWith(' ') || row.startsWith('\t');
  var checked = false;
  if (text.startsWith(ChecklistKeys.checkMark)) {
    final rest = text.substring(ChecklistKeys.checkMark.length).trim();
    if (rest.isNotEmpty) {
      text = rest;
      checked = true;
    }
  }
  return (text: text, indent: indent, checked: checked);
}

/// The Line a pasted line [row] becomes (obf-1369), or null for a blank
/// one: [parseLine] of a formatted text, then a "•" mark goes, and a
/// task box: "[ ]" open, "[x]" or "[X]" checked.
ParsedLine? parsePastedLine(String row) {
  final line = parseLine(row, markdown: true);
  if (line == null) return null;
  var text = line.text;
  var checked = line.checked;
  if (text.startsWith('•')) text = text.substring(1).trim();
  for (final (mark, ticked) in const [
    ('[ ]', false),
    ('[x]', true),
    ('[X]', true),
  ]) {
    if (!text.startsWith(mark)) continue;
    final rest = text.substring(mark.length).trim();
    if (rest.isNotEmpty) {
      text = rest;
      checked = checked || ticked;
    }
    break;
  }
  if (text.isEmpty) return null;
  return (text: text, indent: line.indent, checked: checked);
}

/// The Name and the Lines a list made of [text] named by its first line
/// has: that line trimmed, and every other line not blank a Line
/// ([parseLine]).
({String name, List<ParsedLine> lines}) namedList(
  String text, {
  bool markdown = false,
}) {
  final rows = splitLines(text);
  return (
    name: rows.first.trim(),
    lines: [
      for (final row in rows.skip(1)) ?parseLine(row, markdown: markdown),
    ],
  );
}

/// The Name and the Lines a list made of the typed [text] has (#309):
/// every line not blank becomes a Line ([parseLine]), but a first line
/// that looks like a heading is the Name ([headingName]); without one
/// the Name is empty.
({String name, List<ParsedLine> lines}) listOfText(
  String text, {
  bool markdown = false,
}) {
  final rows = splitLines(text);
  final name = headingName(rows.first);
  return (
    name: name ?? '',
    lines: [
      for (final row in name == null ? rows : rows.skip(1))
        ?parseLine(row, markdown: markdown),
    ],
  );
}

/// The Name the first line [row] of a typed text gives the list made of
/// it (#309), or null when that line is no heading and becomes a Line: a
/// Markdown heading of any level, one to six "#" and a space or a tab
/// before its words, without its marks, or a line ending in ":", as it
/// is. Both trimmed.
String? headingName(String row) {
  final line = row.trim();
  var marks = 0;
  while (marks < line.length && line.codeUnitAt(marks) == 0x23) {
    marks++;
  }
  if (marks > 0 && marks <= 6 && marks < line.length) {
    final after = line.codeUnitAt(marks);
    if (after == 0x20 || after == 0x09) return line.substring(marks).trim();
  }
  return line.endsWith(':') ? line : null;
}

/// [row] without the mark it starts with as a bulleted or numbered item
/// or a quote of formatted text; as it is when it is none of them.
String _withoutItemMark(String row) => switch (Markdown.parse(row)) {
  [
    MarkdownBlock(
      kind: MarkdownBlockKind.bullet ||
          MarkdownBlockKind.numbered ||
          MarkdownBlockKind.quote,
      :final contentStart,
      :final end,
    ),
    ...,
  ] =>
    row.substring(contentStart, end),
  _ => row,
};

/// Writes a new Line of the Note [noteId] in its making [making], inside
/// a batch, at [date] or now, under [id] or a new one; returns its id.
String writeLine(
  Store store,
  String noteId,
  String making, {
  required String text,
  required String order,
  bool indent = false,
  bool checked = false,
  String? received,
  DateTime? date,
  String? id,
}) {
  id ??= '${ChecklistKeys.linePrefix}${Store.newId()}';
  final now = (date ?? store.clock()).toUtc();
  store.append(id, ChecklistKeys.type, ChecklistKeys.typeLine, date: now);
  store.append(id, ChecklistKeys.note, noteId, date: now);
  store.append(id, ChecklistKeys.made, making, date: now);
  store.append(
    id,
    ChecklistKeys.text,
    StoredText.plain(text).encode(),
    date: now,
  );
  store.append(id, ChecklistKeys.order, order, date: now);
  if (indent) store.append(id, ChecklistKeys.indent, 'true', date: now);
  if (checked) {
    store.append(id, ChecklistKeys.checked, now.toIso8601String(), date: now);
  }
  if (received != null) {
    store.append(id, SentKeys.received, received, date: now);
  }
  return id;
}

/// Moves the Lines of the lists [sources], just merged into the list
/// [target], to [target] (obf-1236), inside a batch:
/// each Line not deleted of a source's making, in the order its keys
/// place them, after the target's last Line, each after the one before,
/// so a group stays under its parent. A Line gets the target as its
/// Note, the target's making, a new key and its source as [ChecklistKeys.from];
/// its id stays, and with it its checks and History. A source's first
/// Line, which shows at the top whatever its indent says, stays at the
/// top. Into a Shopping List a name it has already, open, struck or
/// gone, compared as [ShoppingLists.nameKey] compares, is not moved: an
/// open one brings the target's back when that is checked, as adding the
/// name does. Read without a wall clock, a Line is open while it was not
/// checked last. A target that is no list moves nothing; a source that
/// is none, a Plain Note, gives the lines of its text ([_linesFromText],
/// obf-1350). A Checklist into a Shopping List or back (obf-1351): its
/// Lines come flat; into a Shopping List each takes the reappear time it
/// gives new Lines, into a Checklist each loses its own; a checked Line
/// that is gone, or would be gone at once as Once, stays behind.
@internal
void moveMergedLines(Store store, List<String> sources, String target) {
  final into = parseListKind(store.current(target, ChecklistKeys.kind));
  if (into == null) return;
  final shopping = into.list == ShoppingKeys.shopping;
  final held = _linesOf(store, target, into.making);
  String? last;
  for (final (_, fields) in held) {
    final key = fields[ChecklistKeys.order];
    if (key != null &&
        LineOrder.isValid(key) &&
        (last == null || key.compareTo(last) > 0)) {
      last = key;
    }
  }
  // The target's names, the Line of each that `add` would find (the
  // first open one, else the first), and whether it is checked.
  final names = <String, ({String id, bool checked})>{};
  if (shopping) {
    for (final (id, fields) in held) {
      final checked = fields[ChecklistKeys.checked] != null;
      final name = ShoppingLists.nameKey(
        StoredText.read(fields[ChecklistKeys.text]).text,
      );
      if (names[name] case final known? when !known.checked || checked) {
        continue;
      }
      names[name] = (id: id, checked: checked);
    }
  }
  for (final source in sources) {
    final from = parseListKind(store.current(source, ChecklistKeys.kind));
    if (from == null) {
      // A Plain Note (obf-1350): its text's lines become new Lines.
      last = _linesFromText(
        store,
        source,
        target,
        into.making,
        last,
        names,
        shopping: shopping,
      );
      continue;
    }
    // A Checklist into a Shopping List or back (obf-1351).
    final cross = from.list != into.list;
    final reappear = cross && shopping
        ? ShoppingLists(store).newReappear(target)
        : null;
    for (final (i, (id, fields)) in _linesOf(
      store,
      source,
      from.making,
    ).indexed) {
      final open = fields[ChecklistKeys.checked] == null;
      // A checked Line that would be gone at once, or is gone, stays.
      if (cross && !open) {
        final once = shopping
            ? reappear == Reappear.once
            : Reappear.read(fields[ShoppingKeys.reappear]) == Reappear.once;
        if (once) continue;
      }
      if (shopping) {
        final name = ShoppingLists.nameKey(
          StoredText.read(fields[ChecklistKeys.text]).text,
        );
        if (names[name] case final known?) {
          if (open && known.checked) {
            store.append(known.id, ChecklistKeys.checked, null);
            names[name] = (id: known.id, checked: false);
          }
          continue;
        }
        names[name] = (id: id, checked: !open);
      }
      final key = LineOrder.place(last, null);
      last = key;
      store.append(id, ChecklistKeys.note, target);
      store.append(id, ChecklistKeys.made, into.making);
      store.append(id, ChecklistKeys.order, key);
      store.append(id, ChecklistKeys.from, source);
      if (cross) {
        // Flat in a Shopping List; its reappear time only there.
        if (fields[ChecklistKeys.indent] == 'true') {
          store.append(id, ChecklistKeys.indent, null);
        }
        if (reappear != null) {
          store.append(id, ShoppingKeys.reappear, reappear.code);
        } else if (fields[ShoppingKeys.reappear] != null) {
          store.append(id, ShoppingKeys.reappear, null);
        }
      } else if (i == 0 && fields[ChecklistKeys.indent] == 'true') {
        store.append(id, ChecklistKeys.indent, null);
      }
    }
  }
}

/// Writes the lines of the text of the Plain Note [source], just merged
/// into the list [target], as new Lines of [target] in its making
/// [making] (obf-1350), after the key [last], each after the one before,
/// open, with [source] as [ChecklistKeys.from]; gives the last key
/// written. A line is the Note's text as it reads, without its marks,
/// trimmed; an empty one is dropped. Into a Shopping List ([shopping]) a
/// name in [names] is not added twice: a struck one comes back, as
/// adding the name does; its new Lines get the reappear time the list
/// gives new Lines. The
/// Note's text is written empty, so its Section does not repeat the
/// Lines; [takeBackMergedText] gives it back.
String? _linesFromText(
  Store store,
  String source,
  String target,
  String making,
  String? last,
  Map<String, ({String id, bool checked})> names, {
  required bool shopping,
}) {
  final note = Notes(store).byId(source);
  if (note == null || !note.textEditable) return last;
  store.append(
    source,
    NoteKeys.text,
    StoredText.of(note.textFormat, '').encode(),
  );
  for (final row in note.visibleText.split('\n')) {
    final text = row.replaceAll('\r', '').trim();
    if (text.isEmpty) continue;
    if (shopping) {
      final name = ShoppingLists.nameKey(text);
      if (names[name] case final known?) {
        if (known.checked) {
          store.append(known.id, ChecklistKeys.checked, null);
          names[name] = (id: known.id, checked: false);
        }
        continue;
      }
    }
    final key = LineOrder.place(last, null);
    last = key;
    final now = store.clock().toUtc();
    final id = writeLine(
      store,
      target,
      making,
      text: text,
      order: key,
      date: now,
    );
    store.append(id, ChecklistKeys.from, source, date: now);
    if (shopping) {
      store.append(
        id,
        ShoppingKeys.reappear,
        ShoppingLists(store).newReappear(target).code,
        date: now,
      );
      names[ShoppingLists.nameKey(text)] = (id: id, checked: false);
    }
  }
  return last;
}

/// Takes back what [_linesFromText] wrote for the Plain Note [source]
/// merged into the list [target], whose Merge is undone (obf-1350),
/// inside a batch: each Line of [target] made from its text goes, checked
/// or not, and the Note gets its text back while its text is still the
/// empty one the Merge wrote. A Line that moved on with [target] into
/// another list stays there.
@internal
void takeBackMergedText(Store store, String source, String target) {
  final ids = store.everWith(ChecklistKeys.from, source);
  final read = store.currentFieldsOf(ids);
  final made = [
    for (final id in ids)
      if (read[id] case final fields?
          when fields[ChecklistKeys.type] == ChecklistKeys.typeLine &&
              fields[ChecklistKeys.note] == target &&
              fields[ChecklistKeys.from] == source)
        (id, fields),
  ]..sort(_byPlace);
  for (final (id, _) in made) {
    store.append(id, ChecklistKeys.type, null);
  }
  final texts = [
    for (final e in store.history(source))
      if (e.field == NoteKeys.text) e,
  ]..sort(Store.latestWins);
  if (texts.length >= 2 && StoredText.read(texts.last.value).text.isEmpty) {
    store.append(source, NoteKeys.text, texts[texts.length - 2].value);
  }
}

/// Takes the Lines [moveMergedLines] moved from [source] into [target]
/// back to [source], whose Merge is undone (obf-1236), inside a batch:
/// each Line of [target] that came from [source] gets [source] as its
/// Note again, its making, and as [ChecklistKeys.from] what that held
/// before, so a Line that came into [source] by an earlier Merge goes on
/// back with that one's Undo. Each goes back to its place among the Lines
/// that stayed, before the Lines added to [source] since. Across a Checklist
/// and a Shopping List (obf-1351) each gets back the indent and reappear
/// time it had before the Merge.
@internal
void returnMergedLines(Store store, String source, String target) {
  final ids = store.everWith(ChecklistKeys.from, source);
  if (ids.isEmpty) return;
  final making = parseListKind(store.current(source, ChecklistKeys.kind));
  final read = store.currentFieldsOf(ids);
  final back = [
    for (final id in ids)
      if (read[id] case final fields?
          when fields[ChecklistKeys.type] == ChecklistKeys.typeLine &&
              fields[ChecklistKeys.note] == target &&
              fields[ChecklistKeys.from] == source)
        (id, fields),
  ]..sort(_byPlace);
  // Across a Checklist and a Shopping List (obf-1351) the Lines get
  // back the indent and reappear time they had before.
  final into = parseListKind(store.current(target, ChecklistKeys.kind));
  final cross = making != null && into != null && making.list != into.list;
  final returned = <String, String?>{};
  Entry? mergedAt;
  for (final (id, fields) in back) {
    final history = [...store.history(id)]..sort(Store.latestWins);
    final earlier = [
      for (final e in history)
        if (e.field == ChecklistKeys.from) e,
    ];
    store.append(id, ChecklistKeys.note, source);
    if (making != null) {
      store.append(id, ChecklistKeys.made, making.making);
    }
    store.append(
      id,
      ChecklistKeys.from,
      earlier.length < 2 ? null : earlier[earlier.length - 2].value,
    );
    if (earlier.isEmpty) continue;
    final merged = history.indexOf(earlier.last);
    mergedAt = earlier.last;
    // The key it had before the Merge, which wrote `note`, `made` and
    // `order` before `from`.
    final moved = history
        .take(merged)
        .toList()
        .lastIndexWhere((e) => e.field == ChecklistKeys.note);
    String? placed;
    for (final e in history.take(moved < 0 ? merged : moved)) {
      if (e.field == ChecklistKeys.order) placed = e.value;
    }
    returned[id] = placed;
    if (!cross) continue;
    for (final field in [ChecklistKeys.indent, ShoppingKeys.reappear]) {
      String? before;
      for (final e in history.take(merged)) {
        if (e.field == field) before = e.value;
      }
      if (fields[field] != before) store.append(id, field, before);
    }
  }
  if (making != null && mergedAt != null) {
    _placeReturned(store, source, making.making, returned, mergedAt);
  }
}

/// Puts the Lines [returned] to [source] by an Undo of a Merge back in
/// their places: among the Lines that were there before the Merge by the
/// keys they had then (in [returned]), and before the Lines added to
/// [source] after the Merge ([mergedAt]). A Line keeps its old key when
/// it still fits there, else gets one between its neighbours; the Lines
/// that stayed keep theirs.
void _placeReturned(
  Store store,
  String source,
  String making,
  Map<String, String?> returned,
  Entry mergedAt,
) {
  final now = _linesOf(store, source, making);
  final before = <(String, Map<String, String?>)>[];
  final later = <String>[];
  for (final (id, fields) in now) {
    if (returned.containsKey(id)) {
      before.add((id, {ChecklistKeys.order: returned[id]}));
      continue;
    }
    final history = store.history(id);
    final made = history.isEmpty
        ? null
        : history.reduce((a, b) => Store.latestWins(a, b) <= 0 ? a : b);
    if (made != null && Store.latestWins(made, mergedAt) > 0) {
      later.add(id);
    } else {
      before.add((id, fields));
    }
  }
  before.sort(_byPlace);
  final keys = {
    for (final (id, fields) in now) id: fields[ChecklistKeys.order],
  };
  final order = [for (final (id, _) in before) id, ...later];
  for (final (i, id) in order.indexed) {
    if (!returned.containsKey(id)) continue;
    final before = i == 0 ? null : keys[order[i - 1]];
    final prev = LineOrder.isValid(before) ? before : null;
    String? next;
    for (final other in order.skip(i + 1)) {
      if (!returned.containsKey(other)) {
        next = keys[other];
        break;
      }
    }
    if (!LineOrder.isValid(next) ||
        (prev != null && next != null && next.compareTo(prev) <= 0)) {
      next = null;
    }
    final key = switch (returned[id]) {
      final old?
          when LineOrder.isValid(old) &&
              (prev == null || old.compareTo(prev) > 0) &&
              (next == null || old.compareTo(next) < 0) =>
        old,
      _ => LineOrder.place(prev, next),
    };
    keys[id] = key;
    if (now.firstWhere((l) => l.$1 == id).$2[ChecklistKeys.order] != key) {
      store.append(id, ChecklistKeys.order, key);
    }
  }
}

/// The Lines not deleted of the Note [noteId] in its making [making],
/// with their current fields, in the order their keys place them.
List<(String, Map<String, String?>)> _linesOf(
  Store store,
  String noteId,
  String making,
) {
  final ids = store.everWith(ChecklistKeys.note, noteId);
  final read = store.currentFieldsOf(ids);
  return [
    for (final id in ids)
      if (read[id] case final fields?
          when fields[ChecklistKeys.type] == ChecklistKeys.typeLine &&
              fields[ChecklistKeys.note] == noteId &&
              fields[ChecklistKeys.made] == making &&
              fields[ChecklistKeys.trashed] == null)
        (id, fields),
  ]..sort(_byPlace);
}

/// Lines by their keys, as [Checklists] places them: a valid key first,
/// then by key and by id.
int _byPlace(
  (String, Map<String, String?>) a,
  (String, Map<String, String?>) b,
) {
  final (ak, bk) = (a.$2[ChecklistKeys.order], b.$2[ChecklistKeys.order]);
  final (av, bv) = (LineOrder.isValid(ak), LineOrder.isValid(bk));
  if (av != bv) return av ? -1 : 1;
  final byKey = (ak ?? '').compareTo(bk ?? '');
  return byKey != 0 ? byKey : a.$1.compareTo(b.$1);
}
