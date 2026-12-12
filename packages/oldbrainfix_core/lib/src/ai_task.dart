import 'area_keys.dart';
import 'checklists.dart';
import 'entry.dart';
import 'favourites.dart';
import 'frogs.dart';
import 'hidden_from_ai.dart';
import 'logins.dart';
import 'notes.dart';
import 'pending.dart';
import 'places.dart';
import 'routines.dart';
import 'shared_areas.dart';
import 'shopping_lists.dart';
import 'store.dart';

/// The phone's AI Task (CONTEXT.md, ADR 0026, ADR 0063, obf-1288): what
/// the phone's Ask changes once the user allowed it, every change a
/// Pending Change (ADR 0022) of one set of kind [aiTaskPendingKind],
/// kept only when the user accepts it. The twin of the desktop core's
/// `ai_task.rs` for the tools the phone's Ask offers ([askChangeToolNames]):
/// Notes, Areas, Topics, Merges, the trash, Importance, Routines and
/// Reminders with the user's own Heads-ups, Logins and their values, and
/// the user's own stars.
///
/// The tools write through the same calls as the screens. Inside
/// [AiTask.drafting] every [Store.append] becomes a draft of the set
/// instead, after the checks of the desktop core: the field is one an AI
/// Task may write at all (nothing that reaches other people or decides
/// trust, none of the user's own data), and this Device's role in the
/// Shared Area, as the log has it, allows it.
///
/// Unlike the desktop's, the phone's set is not shown: no screen, alarm,
/// Autofill, sync, send or export of the phone reads a change before the
/// user accepts it. Only the AI sees its drafts, inside [Store.forAi], so
/// that a tool reads what the tools before it drafted.

/// The kind of pending set an AI Task is, as in the desktop core.
const aiTaskPendingKind = 'ai-task';

/// The fields an AI Task of the phone may write on a Note: what the user
/// can do with Notes, Merges, the trash and Importance, and a Login's
/// username, password, addresses and one-time code, never its passkeys.
/// Its `kind` only as a Login's ([_checkAiDraft]). Not a photo or
/// recording, and none of the user's own data.
const _noteFields = [
  NoteKeys.type,
  NoteKeys.captured,
  NoteKeys.text,
  NoteKeys.language,
  NoteKeys.place,
  NoteKeys.importance,
  NoteKeys.trashed,
  NoteKeys.merged,
  NoteKeys.spawned,
  NoteKeys.nudge,
  ChecklistKeys.kind,
  LoginKeys.username,
  LoginKeys.password,
  LoginKeys.addresses,
  LoginKeys.oneTimeCode,
];

const _sectionFields = [
  SectionKeys.type,
  SectionKeys.note,
  SectionKeys.captured,
  SectionKeys.text,
];

/// A Routine: its schedule, Ring and trash, never a check-off.
const _routineFields = [
  RoutineKeys.type,
  RoutineKeys.note,
  RoutineKeys.start,
  RoutineKeys.times,
  RoutineKeys.rule,
  RoutineKeys.renag,
  RoutineKeys.escalation,
  RoutineKeys.sound,
  RoutineKeys.trashed,
  RoutineKeys.trashedWith,
  RoutineKeys.birthday,
];

/// A Line a Merge of two lists moves: never whether it is checked.
const _lineFields = [
  ChecklistKeys.type,
  ChecklistKeys.note,
  ChecklistKeys.made,
  ChecklistKeys.text,
  ChecklistKeys.order,
  ChecklistKeys.indent,
  ChecklistKeys.trashed,
  ShoppingKeys.reappear,
];

/// A Frog the trash takes with its Note: never when it was eaten.
const _frogFields = [FrogKeys.type, FrogKeys.note, FrogKeys.trashed];

const _areaFields = [
  PlaceKeys.type,
  PlaceKeys.name,
  PlaceKeys.colour,
  PlaceKeys.icon,
];

const _topicFields = [
  PlaceKeys.type,
  PlaceKeys.area,
  PlaceKeys.name,
  PlaceKeys.icon,
];

/// The type of the user's own Heads-ups of a Routine,
/// `headsups:<routine id>`.
const _headsUpsType = 'headsups';

/// The type of the user's own star, `star:<id>`.
const _starType = 'star';

/// The fields of a Capture Context, which an AI Task only ever removes
/// (ADR 0037).
const _contextFields = [
  NoteKeys.location,
  NoteKeys.sourcePackage,
  NoteKeys.sourceLabel,
  NoteKeys.calendar,
  NoteKeys.bluetooth,
];

/// The fields written only when an entity is made.
const _madeOnce = [
  NoteKeys.type,
  NoteKeys.captured,
  SectionKeys.note,
  ChecklistKeys.made,
];

/// Why an AI Task may not write a change, as its tool's output says it.
class AiDraftRefused implements Exception {
  final String why;

  const AiDraftRefused(this.why);

  @override
  String toString() => why;
}

/// What a group of the review holds, in the order the review shows
/// them: the desktop core's `AiChangeKind`, the kinds the phone's tools
/// make.
enum AiChangeKind {
  noteAdded,
  noteFiled,
  noteMerged,
  noteTrashed,
  noteRestored,
  noteText,
  noteImportance,
  list,
  login,
  frog,
  routine,
  place,
  other,
}

/// One field an AI Task changes: what the log holds now ([before]) and
/// what the task wrote ([after]); [mineWins] when one of the user's own
/// Devices wrote it after the task did, which Accept keeps.
class AiFieldChange {
  final String field;
  final String? before;
  final String? after;
  final bool mineWins;

  const AiFieldChange(this.field, this.before, this.after, this.mineWins);
}

/// One entity an AI Task changes, within one group, with the Note to
/// open for it, if any.
class AiReviewItem {
  final AiChangeKind kind;
  final String entity;
  final String? note;
  final List<AiFieldChange> changes;

  const AiReviewItem(this.kind, this.entity, this.note, this.changes);
}

/// The group the change of [field] to [after] on an entity of [type]
/// falls in; [made] for an entity the task made.
AiChangeKind _kindOf(String type, bool made, String field, String? after) {
  switch (type) {
    case NoteKeys.typeNote:
      if (LoginKeys.fromText.contains(field)) return AiChangeKind.login;
      if (field == ChecklistKeys.kind) {
        return parseListKind(after)?.list == LoginKeys.login
            ? AiChangeKind.login
            : AiChangeKind.list;
      }
      if (made) return AiChangeKind.noteAdded;
      return switch (field) {
        NoteKeys.place ||
        NoteKeys.spawned ||
        NoteKeys.nudge => AiChangeKind.noteFiled,
        NoteKeys.merged when after != null => AiChangeKind.noteMerged,
        NoteKeys.trashed when after != null => AiChangeKind.noteTrashed,
        NoteKeys.trashed => AiChangeKind.noteRestored,
        NoteKeys.text || NoteKeys.language => AiChangeKind.noteText,
        NoteKeys.importance => AiChangeKind.noteImportance,
        _ => AiChangeKind.other,
      };
    case SectionKeys.typeSection:
      return AiChangeKind.noteText;
    case RoutineKeys.typeRoutine || _headsUpsType:
      return AiChangeKind.routine;
    case ChecklistKeys.typeLine:
      return AiChangeKind.list;
    case FrogKeys.typeFrog:
      return AiChangeKind.frog;
    case PlaceKeys.typeArea || PlaceKeys.typeTopic:
      return AiChangeKind.place;
  }
  return AiChangeKind.other;
}

String _typeOf(String entity) {
  final colon = entity.indexOf(':');
  return colon < 0 ? '' : entity.substring(0, colon);
}

String _idOf(String entity) {
  final colon = entity.indexOf(':');
  return colon < 0 ? '' : entity.substring(colon + 1);
}

/// AI Tasks on this Device (obf-1288).
extension AiTask on Store {
  /// The AI Task waiting for its review, or open: the id of its set; null
  /// when there is none.
  String? get aiTask {
    for (final set in pendingSets) {
      if (set.kind == aiTaskPendingKind) return set.id;
    }
    return null;
  }

  /// Opens an AI Task and returns its id: the one that waits, when one
  /// does, as there is one at a time. Not shown ([AiTask]).
  String openAiTask() => aiTask ?? openPending(aiTaskPendingKind, shown: false);

  /// Declines the AI Task [id] when it holds no change ([aiReview]), so
  /// that a question whose model changed nothing leaves no review
  /// waiting; whether it did. The desktop core's `drop_empty_ai_task`.
  bool dropEmptyAiTask(String id) {
    if (aiTask != id || aiReview(id).isNotEmpty) return false;
    declinePending(id);
    return true;
  }

  /// Runs [body] with every write drafted into the AI Task [id]
  /// ([Store.append]): the AI's reads see it, the log sees nothing.
  /// Photos, recordings, files, sounds and local settings cannot be
  /// written meanwhile. When [body] throws, the set is left as it was.
  T drafting<T>(String id, T Function() body) {
    final before = pendingSet(id);
    if (before == null || before.kind != aiTaskPendingKind) {
      throw StateError('no AI Task $id');
    }
    if (drafter != null) throw StateError('already drafting');
    drafter = (entity, field, value, date) =>
        _draftEntry(id, entity, field, value, date);
    try {
      return body();
    } catch (_) {
      keepPendingSet(before);
      rethrow;
    } finally {
      drafter = null;
    }
  }

  /// Drafts the change of [field] on [entity] to [value] into the set
  /// [id], once an AI Task may write it ([_checkAiDraft]), and returns it
  /// as the AI's reads show it.
  Entry _draftEntry(
    String id,
    String entity,
    String field,
    String? value,
    DateTime? date,
  ) {
    _checkAiDraft(entity, field, value);
    draftPending(id, entity, field, value, date: date);
    final drafts = pendingSet(id)?.drafts ?? const <PendingDraft>[];
    final draft = drafts.isEmpty
        ? throw StateError('the draft is gone')
        : drafts.last;
    return Entry(
      seq: 0,
      device: deviceId,
      dseq: -drafts.length,
      entity: draft.entity,
      field: draft.field,
      value: draft.value,
      date: draft.effectiveDate,
      author: author,
      recorded: draft.made,
    );
  }

  /// Whether an AI Task may write [field] on [entity] as [value], as the
  /// desktop core's `check_ai_draft` asks it, for the fields of the
  /// phone's tools: a field of the lists above, one of a Capture Context
  /// only as null, an entity's type and links only when it is made, and
  /// only what this Device's role in the Shared Area allows, as the log
  /// has it. Throws an [AiDraftRefused] for one it may not.
  void _checkAiDraft(String entity, String field, String? value) {
    // What is Hidden from AI does not exist for it (#267): refused as an
    // unknown id, before anything below reads it.
    if (_draftReachesHidden(entity, field, value)) {
      throw AiDraftRefused('not known: $entity');
    }
    Never refuse(String why) =>
        throw AiDraftRefused('not for an AI Task: $field of $entity, $why');
    final type = _typeOf(entity);
    final fields = switch (type) {
      NoteKeys.typeNote => _noteFields,
      SectionKeys.typeSection => _sectionFields,
      RoutineKeys.typeRoutine => _routineFields,
      PlaceKeys.typeArea => _areaFields,
      PlaceKeys.typeTopic => _topicFields,
      ChecklistKeys.typeLine => _lineFields,
      FrogKeys.typeFrog => _frogFields,
      _headsUpsType => const [HeadsUpKeys.headsUps],
      _starType => const [StarKeys.starred],
      _ => const <String>[],
    };
    final context =
        (type == NoteKeys.typeNote || type == SectionKeys.typeSection) &&
        _contextFields.contains(field);
    if (context && value != null) {
      refuse('a captured detail it only removes');
    }
    if (!context && !fields.contains(field)) {
      refuse('a field it never writes');
    }
    // The phone's tools make a Note a Login, no other kind (obf-1288).
    if (type == NoteKeys.typeNote &&
        field == ChecklistKeys.kind &&
        parseListKind(value)?.list != LoginKeys.login) {
      refuse('a kind other than a Login');
    }
    // A sound of one's own is the person's (obf-1258, ADR 0086).
    if (type == RoutineKeys.typeRoutine && field == RoutineKeys.sound) {
      if (value != null && !shippedSounds.contains(value)) {
        refuse('a sound that is none of the shipped ones');
      }
      if (ownSoundOf(current(entity, field)) != null) {
        refuse("the user's own sound, which it never replaces");
      }
    }
    final made = loggedHistory(entity).isEmpty;
    // Deleting an Area or Topic writes its type to null.
    final deletes =
        field == NoteKeys.type &&
        value == null &&
        (type == PlaceKeys.typeArea || type == PlaceKeys.typeTopic);
    if (_madeOnce.contains(field) && !made && !deletes) {
      refuse('written when it was made');
    }
    if (field == NoteKeys.type && value != type && !deletes) {
      refuse('another type');
    }
    final allowed = switch (type) {
      NoteKeys.typeNote =>
        (made || mayChange(entity)) &&
            switch ((field, value)) {
              (NoteKeys.place, final String place) => mayWriteIn(place),
              (NoteKeys.merged, final String into) => mayWriteIn(into),
              _ => true,
            },
      SectionKeys.typeSection =>
        (made || mayChange(entity)) &&
            switch ((field, value)) {
              (SectionKeys.note, final String note) => mayWriteIn(note),
              _ => true,
            },
      RoutineKeys.typeRoutine || FrogKeys.typeFrog =>
        (made || mayChangeRoutine(entity)) &&
            switch ((field, value)) {
              (RoutineKeys.note, final String note) => mayManage(areaOf(note)),
              _ => true,
            },
      ChecklistKeys.typeLine =>
        made
            ? switch ((field, value)) {
                (ChecklistKeys.note, final String note) => mayWriteIn(note),
                _ => true,
              }
            : Checklists(this).mayEdit(entity),
      // The user's own, of a Routine it can read.
      _headsUpsType => Routines(this).byId(_idOf(entity)) != null,
      // The user's own star: set as the apps offer it, taken off always.
      _starType => value == null || mayStar(_idOf(entity)),
      PlaceKeys.typeArea => made || mayManage(entity),
      PlaceKeys.typeTopic =>
        (made || mayManage(areaOf(entity))) &&
            switch ((field, value)) {
              (PlaceKeys.area, final String area) => mayManage(area),
              _ => true,
            },
      _ => false,
    };
    if (!allowed) {
      refuse("not allowed by this Device's role in its Shared Area");
    }
  }

  /// Whether a draft of [field] on [entity] as [value] reaches what is
  /// Hidden from AI: the entity itself, or the Note, Area or Topic it is
  /// filed into, merged into or put on. Read all the same.
  bool _draftReachesHidden(String entity, String field, String? value) =>
      seeingAll(() {
        final marks = hiddenFromAiMarks();
        if (marks.isEmpty) return false;
        if (hiddenFromAiBy(entity, marks).isNotEmpty) return true;
        if (value == null) return false;
        final linked = switch (field) {
          NoteKeys.place ||
          NoteKeys.merged ||
          SectionKeys.note ||
          PlaceKeys.area => value,
          _ => null,
        };
        return linked != null && hiddenFromAiBy(linked, marks).isNotEmpty;
      });

  /// Whether the Area or Topic [place] holds a Note Hidden from AI, read
  /// all the same: one the AI may not delete or merge, as the Note would
  /// be left behind or moved unseen.
  bool holdsHiddenFromAi(String place) => seeingAll(() {
    final marks = hiddenFromAiMarks();
    if (marks.isEmpty) return false;
    for (final note in entitiesOfType(NoteKeys.typeNote)) {
      final inside =
          logged(note, NoteKeys.place) == place || scopeOf(note) == place;
      if (inside && hiddenFromAiBy(note, marks).isNotEmpty) return true;
    }
    return false;
  });

  /// The review of the AI Task [id]: every field it changes, by entity
  /// and grouped by kind ([AiChangeKind]), with what the log holds now
  /// and what the task wrote last. A field written back to what the log
  /// holds is no change. Empty for a set that is gone.
  List<(AiChangeKind, List<AiReviewItem>)> aiReview(String id) {
    final set = pendingSet(id);
    if (set == null) return const [];
    final entities = <String>[];
    final fields = <String, List<String>>{};
    final last = <(String, String), PendingDraft>{};
    for (final d in set.drafts) {
      final held = fields.putIfAbsent(d.entity, () {
        entities.add(d.entity);
        return [];
      });
      if (!held.contains(d.field)) held.add(d.field);
      last[(d.entity, d.field)] = d;
    }
    final groups = <AiChangeKind, List<AiReviewItem>>{};
    final own = <String, bool>{};
    final histories = <String, List<Entry>>{};
    for (final entity in entities) {
      final type = _typeOf(entity);
      final made = loggedHistory(entity).isEmpty;
      final note = switch (type) {
        NoteKeys.typeNote => entity,
        SectionKeys.typeSection ||
        RoutineKeys.typeRoutine ||
        ChecklistKeys.typeLine ||
        FrogKeys.typeFrog => _noteOf(set, entity),
        _starType when _idOf(entity).startsWith('note:') => _idOf(entity),
        _headsUpsType => _noteOf(set, _idOf(entity)),
        _ => null,
      };
      final items = <AiReviewItem>[];
      for (final field in fields[entity] ?? const <String>[]) {
        final d = last[(entity, field)];
        if (d == null) continue;
        final before = logged(entity, field);
        if (before == d.value) continue;
        final change = AiFieldChange(
          field,
          before,
          d.value,
          givesWay(entity, field, d.mark, own: own, histories: histories),
        );
        final kind = _kindOf(type, made, field, d.value);
        final at = items.indexWhere((i) => i.kind == kind);
        if (at < 0) {
          items.add(AiReviewItem(kind, entity, note, [change]));
        } else {
          items[at].changes.add(change);
        }
      }
      for (final item in items) {
        (groups[item.kind] ??= []).add(item);
      }
    }
    return [
      for (final kind in AiChangeKind.values)
        if (groups[kind] case final items?) (kind, items),
    ];
  }

  /// The Note [entity] is on, as the log has it or as the task [set]
  /// drafted it.
  String? _noteOf(PendingSet set, String entity) {
    String? drafted;
    for (final d in set.drafts) {
      if (d.entity == entity && d.field == RoutineKeys.note) drafted = d.value;
    }
    return drafted ?? logged(entity, RoutineKeys.note);
  }
}
