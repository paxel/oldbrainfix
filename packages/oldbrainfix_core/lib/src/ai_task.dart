import 'account_categories.dart';
import 'account_notes.dart';
import 'account_statements.dart';
import 'area_keys.dart';
import 'checklists.dart';
import 'entry.dart';
import 'favourites.dart';
import 'frogs.dart';
import 'hidden_from_ai.dart';
import 'logins.dart';
import 'mail.dart';
import 'notes.dart';
import 'pending.dart';
import 'person_notes.dart';
import 'person_settings.dart';
import 'places.dart';
import 'relations.dart';
import 'routines.dart';
import 'sessions.dart';
import 'shared_areas.dart';
import 'shopping_lists.dart';
import 'store.dart';
import 'tallies.dart';

/// The phone's AI Task (CONTEXT.md, ADR 0026, ADR 0063, obf-1288): what
/// the phone's Ask changes once the user allowed it, every change a
/// Pending Change (ADR 0022) of one set of kind [aiTaskPendingKind],
/// kept only when the user accepts it. The twin of the desktop core's
/// `ai_task.rs` for the tools the phone's Ask offers ([askChangeToolNames]),
/// since obf-1355 every change tool of the desktop's: Notes, Areas,
/// Topics, Merges, the trash, Importance, Routines and Reminders with the
/// user's own Heads-ups, the set-up of Tallies, Sessions, Checklists,
/// Shopping Lists and Frogs, Logins, Persons and Accounts and their
/// values, Relations and the order of parts, the user's own stars and
/// Agenda choices, and of the person's settings their categories, payee
/// rules, import columns and mailbox.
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

/// The fields an AI Task of the phone may write on a Note, the desktop
/// core's `NOTE_FIELDS`: what the user can do with Notes, Merges, the
/// trash and Importance, the set-up of Tallies, Sessions and lists, a
/// Login's username, password, addresses and one-time code, never its
/// passkeys, a Person's fields but its picture, an Account's currency
/// when it makes the Account, its IBAN, BIC and holder, and Mine only as
/// not Mine while it makes one a Person holds (obf-1363). Not a photo or
/// recording, nor a payment card's number, expiry, name or code
/// (obf-1379, ADR 0093), and none of the user's own data.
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
  SessionKeys.pool,
  SessionKeys.count,
  SessionKeys.rule,
  TallyKeys.bar,
  TallyKeys.sets,
  TallyKeys.setCount,
  LoginKeys.username,
  LoginKeys.password,
  LoginKeys.addresses,
  LoginKeys.oneTimeCode,
  PersonKeys.prefix,
  PersonKeys.givenName,
  PersonKeys.middleName,
  PersonKeys.familyName,
  PersonKeys.suffix,
  PersonKeys.birthday,
  PersonKeys.phones,
  PersonKeys.emails,
  PersonKeys.addresses,
  PersonKeys.company,
  PersonKeys.role,
  PersonKeys.website,
  AccountKeys.currency,
  AccountKeys.iban,
  AccountKeys.bic,
  AccountKeys.holder,
  AccountKeys.mine,
];

/// The fields of an Account an AI Task writes (obf-1245, obf-1363).
const _accountFields = [
  AccountKeys.currency,
  AccountKeys.iban,
  AccountKeys.bic,
  AccountKeys.holder,
  AccountKeys.mine,
];

/// The keys of a Tally's field on its Note, `tally:<field id>:<key>`.
const _tallyFieldKeys = [
  TallyKeys.name,
  TallyKeys.unit,
  TallyKeys.target,
  TallyKeys.rule,
  TallyKeys.hidden,
  TallyKeys.kind,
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

/// A Line of a Checklist or Shopping List: never whether it is checked.
const _lineFields = [
  ChecklistKeys.type,
  ChecklistKeys.note,
  ChecklistKeys.made,
  ChecklistKeys.text,
  ChecklistKeys.order,
  ChecklistKeys.indent,
  ChecklistKeys.trashed,
  // The Note a Line was merged from (obf-1350).
  ChecklistKeys.from,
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

/// The type of the user's own Agenda choices for a Note,
/// `agenda:<note id>`: how a Shopping List or a Checklist without a
/// Routine shows there.
const _agendaType = 'agenda';

/// The type of the user's own Heads-ups of a Routine,
/// `headsups:<routine id>`.
const _headsUpsType = 'headsups';

/// The type of the person's settings, [PersonSettingKeys.entity].
const _settingsType = 'settings';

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

/// Whether [field] is the key of a Tally's field on a Note.
bool _isTallyField(String field) {
  if (!field.startsWith(TallyKeys.fieldPrefix)) return false;
  final rest = field.substring(TallyKeys.fieldPrefix.length);
  final colon = rest.lastIndexOf(':');
  return colon > 0 && _tallyFieldKeys.contains(rest.substring(colon + 1));
}

/// Whether [field] is the count of a Session for one weekday, on its
/// Note.
bool _isWeekdayCount(String field) => [
  for (var weekday = 1; weekday <= 7; weekday++) SessionKeys.countOn(weekday),
].contains(field);

/// Whether [field] of [entity] is one of the person's settings an AI
/// Task may write (obf-1246, ADR 0079): their categories and payee
/// rules, no other.
bool _isCategorySetting(String entity, String field) =>
    entity == PersonSettingKeys.entity &&
    (field == AccountCategoryKeys.categories ||
        field.startsWith(AccountCategoryKeys.payeeRulePrefix));

/// The Account whose import columns [field] of [entity] is, when it is
/// such a field of the person's settings (obf-1247, ADR 0080).
String? _importColumnsOf(String entity, String field) =>
    entity == PersonSettingKeys.entity &&
        field.startsWith(AccountStatementKeys.importColumnsPrefix)
    ? field.substring(AccountStatementKeys.importColumnsPrefix.length)
    : null;

/// The Join of two Persons `join_persons` drafts on a store (obf-1281,
/// ADR 0087): the Person going and the one kept, whose Routines alone
/// may be moved from the one to the other.
final _joining = Expando<(String, String)>('joining');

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
      // A Tally's and a Session's set-up, a Person's and an Account's
      // values, which the phone's review shows among the others.
      if (_isTallyField(field) ||
          field.startsWith('session:') ||
          PersonKeys.all.contains(field) ||
          _accountFields.contains(field)) {
        return AiChangeKind.other;
      }
      if (LoginKeys.fromText.contains(field)) return AiChangeKind.login;
      if (field == ChecklistKeys.kind) {
        return switch (parseListKind(after)?.list) {
          LoginKeys.login => AiChangeKind.login,
          PersonKeys.person || AccountKeys.account => AiChangeKind.other,
          _ => AiChangeKind.list,
        };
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
    case ChecklistKeys.typeLine || _agendaType:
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

  /// Runs [body], the Join of the Person [gone] into the Person [keep]
  /// that `join_persons` drafts (obf-1281, ADR 0087), letting it move a
  /// Routine of [gone] to [keep]: the one rewrite of a Routine's Note an
  /// AI Task makes, which it may nowhere else. The desktop core's
  /// `joining_persons`.
  T joiningPersons<T>(String gone, String keep, T Function() body) {
    _joining[this] = (gone, keep);
    try {
      return body();
    } finally {
      _joining[this] = null;
    }
  }

  /// Whether the draft moves the Routine [routine], now of the Person
  /// going, to [keep] inside [joiningPersons].
  bool _joinsRoutine(String routine, String? keep) {
    final joining = _joining[this];
    if (joining == null) return false;
    final (gone, kept) = joining;
    return keep == kept && current(routine, RoutineKeys.note) == gone;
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
  /// desktop core's `check_ai_draft` asks it: a field of the lists above
  /// and the others, one of a Capture Context only as null, an entity's
  /// type and links only when it is made, and only what this Device's
  /// role in the Shared Area allows, as the log has it. Throws an
  /// [AiDraftRefused] for one it may not.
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
      _agendaType => const [ShoppingKeys.agenda, ChecklistKeys.agenda],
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
    // A Relation to another Note (obf-1237) and the order of a Note's
    // parts (obf-1238), as the screens make them.
    final setUp =
        type == NoteKeys.typeNote &&
        (_isTallyField(field) ||
            _isWeekdayCount(field) ||
            field.startsWith(RelationKeys.prefix) ||
            field == RelationKeys.partsOrder);
    // The import columns of an Account it sees (obf-1247, ADR 0080); one
    // Hidden from AI was refused above.
    final columns = switch (_importColumnsOf(entity, field)) {
      final note? => AccountNotes(this).byNote(note) != null,
      null => false,
    };
    // The mailbox's setup (obf-1323, ADR 0089), filing into the Area it
    // has; never its password.
    final mailbox = Mail(this).aiMayWrite(entity, field, value);
    if (entity == PersonSettingKeys.entity &&
        field == MailKeys.mailbox &&
        !mailbox) {
      refuse('a mailbox that does not read or files into another Area');
    }
    final setting = _isCategorySetting(entity, field) || columns || mailbox;
    if (!context && !setUp && !setting && !fields.contains(field)) {
      refuse('a field it never writes');
    }
    // Every category of the person's list stays in it (ADR 0079): a
    // category taken out takes payee rules with it that the AI cannot
    // read.
    if (setting && field == AccountCategoryKeys.categories) {
      final after = {for (final c in AccountCategories.listOf(value)) c.value};
      if (!AccountCategories(this).keptValues().every(after.contains)) {
        refuse("a category of the person's it never takes out");
      }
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
    // A Join of two Persons moves the other's Routines and Reminders to
    // the kept one (obf-1281, ADR 0087): only inside `join_persons`, from
    // the Person going to the one kept, may a Routine's Note be written
    // again, to a Note whose Area it may manage, as below.
    final movesRoutine =
        type == RoutineKeys.typeRoutine &&
        field == RoutineKeys.note &&
        _joinsRoutine(entity, value);
    if (_madeOnce.contains(field) && !made && !deletes && !movesRoutine) {
      refuse('written when it was made');
    }
    if (field == NoteKeys.type && value != type && !deletes) {
      refuse('another type');
    }
    // An Account's currency is written once, when it is made (obf-1245,
    // ADR 0078).
    if (type == NoteKeys.typeNote &&
        field == AccountKeys.currency &&
        logged(entity, field) != null) {
      refuse('written when the Account was made');
    }
    // Whether an Account is the user's own is the user's to say (obf-1363,
    // ADR 0092): an AI Task writes only not Mine, and only while it makes
    // the Account, one a Person holds, so it neither takes an Account out
    // of Finances nor puts one in.
    if (type == NoteKeys.typeNote &&
        field == AccountKeys.mine &&
        (value != AccountKeys.notMine ||
            parseListKind(logged(entity, ChecklistKeys.kind))?.list ==
                AccountKeys.account)) {
      refuse('the user says whether an Account is their own');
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
      // The user's own, whatever their role in the list's Area.
      _agendaType =>
        field == ChecklistKeys.agenda
            ? Checklists(this).mayShowOnAgenda(_idOf(entity))
            : ShoppingLists(this).making(_idOf(entity)) != null,
      // The user's own, of a Routine it can read.
      _headsUpsType => Routines(this).byId(_idOf(entity)) != null,
      // The user's own star: set as the apps offer it, taken off always.
      _starType => value == null || mayStar(_idOf(entity)),
      // The person's own, whatever their role anywhere.
      _settingsType => setting,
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
  /// filed into, merged into, put on or related to, or the Account whose
  /// import columns it sets. A Session's pool and a Note's order of parts
  /// may keep the hidden ones they held, which the AI never saw. Read all
  /// the same.
  bool _draftReachesHidden(String entity, String field, String? value) =>
      seeingAll(() {
        final marks = hiddenFromAiMarks();
        if (marks.isEmpty) return false;
        if (hiddenFromAiBy(entity, marks).isNotEmpty) return true;
        // The Account whose import columns it sets lies in the field's
        // name (obf-1247), set or forgotten.
        if (_importColumnsOf(entity, field) case final note?
            when hiddenFromAiBy(note, marks).isNotEmpty) {
          return true;
        }
        if (value == null) return false;
        final listed =
            field == SessionKeys.pool || field == RelationKeys.partsOrder;
        final held = listed
            ? (logged(entity, field) ?? '').split(',')
            : const <String>[];
        final linked = [
          if (field == NoteKeys.place ||
              field == NoteKeys.merged ||
              field == SectionKeys.note ||
              field == PlaceKeys.area)
            value,
          if (listed)
            for (final id in value.split(','))
              if (!held.contains(id)) id,
          // A Relation's target lies in its value (obf-1237).
          if (field.startsWith(RelationKeys.prefix))
            if (Relation.read(
                  entity,
                  field.substring(RelationKeys.prefix.length),
                  value,
                )
                case final relation?)
              relation.target,
        ];
        return linked.any((id) => hiddenFromAiBy(id, marks).isNotEmpty);
      });

  /// The Tallies of [pool] that are Hidden from AI, read all the same:
  /// what a Session set up by the AI keeps (#267).
  List<String> hiddenOf(List<String> pool) => seeingAll(() {
    final marks = hiddenFromAiMarks();
    return [
      for (final id in pool)
        if (marks.isNotEmpty && hiddenFromAiBy(id, marks).isNotEmpty) id,
    ];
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
        _agendaType => _idOf(entity),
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
