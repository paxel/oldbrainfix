import 'package:oldbrainfix_core/oldbrainfix_core.dart';

/// The Note being captured as an editor opened from a capture screen
/// shows it (#113): its text so far, and the Area or Topic picked for it,
/// null while it is Unsorted. It is not written yet.
typedef CaptureDraft = ({String text, String? place});

/// A Session's pool, count, weekdays' counts and rule as plain values,
/// kept after its editor is gone.
typedef SessionChoice = ({
  List<String> pool,
  int count,
  Map<int, int> counts,
  SessionRule rule,
});

/// A Tally's first field as its page saves it, held on a capture screen
/// until the Note is written.
typedef TallyFieldChoice = ({
  String name,
  String unit,
  double? target,
  TallyRule rule,
  bool check,
});

/// A Routine, Reminder or Session set up on a capture screen before its
/// Note is written (#113): what its editor saves, held until Capture
/// writes it together with the Note.
class ScheduleChoice {
  final Schedule schedule;

  /// Its own Re-nag interval; null for the Device's default.
  final Duration? renag;

  /// After how many ignored Re-nags it escalates; null when it does not.
  final int? escalation;

  /// The Session's part; null for a plain Routine or Reminder.
  final SessionChoice? session;

  /// This person's own Heads-ups (obf-1046), minutes before the start.
  final List<int> headsUps;

  /// The shipped sound it rings with (obf-1256); null for each Device's
  /// own.
  final String? sound;

  const ScheduleChoice(
    this.schedule, {
    this.renag,
    this.escalation,
    this.session,
    this.headsUps = const [],
    this.sound,
  });

  /// Spawns it from the Note [noteId] in [store]; the Routine's id.
  String spawnFrom(Store store, String noteId) {
    final session = this.session;
    final routines = Routines(store);
    // Only a plain Note becomes a Session (ADR 0039): made a Tally on the
    // same capture, its schedule is kept as a plain Routine.
    final plain = NoteKinds(store).of(noteId) == NoteKind.plain;
    final id = session == null || !plain
        ? routines.spawn(noteId, schedule).id
        : spawnSession(store, noteId, schedule, session);
    routines.setRenag(id, renag);
    routines.setEscalation(id, escalation);
    routines.setSound(id, sound);
    if (headsUps.isNotEmpty) routines.setHeadsUps(id, headsUps);
    return id;
  }
}

/// Spawns the Session [choice] from the Note [noteId] on [schedule]; its
/// id.
String spawnSession(
  Store store,
  String noteId,
  Schedule schedule,
  SessionChoice choice,
) {
  final sessions = Sessions(store);
  final session = sessions.spawn(
    noteId,
    schedule,
    pool: choice.pool,
    count: choice.count,
    rule: choice.rule,
  );
  // The weekdays' counts lie on the Note, as the rest of the setup.
  for (final MapEntry(key: day, value: own) in choice.counts.entries) {
    sessions.setCountOn(session.noteId, day, own);
  }
  return session.id;
}
