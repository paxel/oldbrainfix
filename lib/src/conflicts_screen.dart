import 'dates.dart';

import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'app_lock.dart';
import 'l10n.dart';
import 'look.dart';
import 'page_bar.dart';
import 'schedule_text.dart';
import 'side_by_side.dart';
import 'system_bars.dart';

/// The Conflicts (Catlog's conflicts screen adapted): what two Devices
/// changed apart, each with every version, the Device it came from and
/// when. Tapping a version keeps it, unless a version is a text in a
/// format this version does not know (ADR 0018); the Conflict ends here at once and
/// on the other Devices once they sync. Reached from Sync in Settings
/// and from the announcement after a sync that found some. What closed
/// locked Areas hide stays out ([visibleConflicts]).
class ConflictsScreen extends StatefulWidget {
  final Store store;

  const ConflictsScreen({super.key, required this.store});

  @override
  State<ConflictsScreen> createState() => _ConflictsScreenState();
}

class _ConflictsScreenState extends State<ConflictsScreen> {
  var _conflicts = <Conflict>[];

  /// The Conflicts this Device may pick a version of, by entity and unit.
  var _picks = <(String, String)>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _read();
  }

  void _read() {
    _conflicts = visibleConflicts(
      widget.store,
      LockScope.of(context),
      widget.store.conflicts(),
    );
    // In a Shared Area only who may change a thing picks for it; a text
    // in a format not known here waits for a newer version.
    _picks = {
      for (final c in _conflicts)
        if (c.resolvable && widget.store.mayResolve(c.entity, c.type))
          (c.entity, c.unit),
    };
  }

  void _keep(Conflict conflict, ConflictVersion version) {
    widget.store.resolveConflict(conflict, version);
    setState(_read);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Scaffold(
      appBar: pageBar(context, title: t.conflictsTitle),
      body: ListView(
        padding: clearOfSystemBars(
          context,
          const EdgeInsets.fromLTRB(16, 8, 16, 24),
        ),
        children: [
          Text(_conflicts.isEmpty ? t.conflictsNone : t.conflictsIntro),
          for (final conflict in _conflicts)
            _ConflictCard(
              store: widget.store,
              conflict: conflict,
              onKeep: _picks.contains((conflict.entity, conflict.unit))
                  ? (version) => _keep(conflict, version)
                  : null,
            ),
        ],
      ),
    );
  }
}

class _ConflictCard extends StatelessWidget {
  final Store store;
  final Conflict conflict;

  /// Keeps a version; null where this Device may not pick.
  final ValueChanged<ConflictVersion>? onKeep;

  const _ConflictCard({
    required this.store,
    required this.conflict,
    required this.onKeep,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final locale = Localizations.localeOf(context).toString();
    final when = numericDate(locale).add_Hm();
    // What it belongs to: the Note of a Routine or of a Checklist's or a
    // Shopping List's Line.
    final lineNote = conflict.type == ChecklistKeys.typeLine
        ? store.current(conflict.entity, ChecklistKeys.note)
        : null;
    final note = conflict.unit == scheduleUnit
        ? switch (Routines(store).byId(conflict.entity)) {
            final routine? => Routines(store).note(routine)?.shownText,
            null => null,
          }
        : lineNote != null
        ? Notes(store).byId(lineNote)?.shownText
        : null;
    final shopping =
        lineNote != null && ShoppingLists(store).isShoppingList(lineNote);
    String origin(ConflictVersion version) => conflictOrigin(
      t,
      store,
      version.entry,
      when.format(version.entry.recorded.toLocal()),
    );
    // An embossed card with its versions as radio rows, none picked
    // until one is kept (obf-1119).
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Embossed(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                shopping
                    ? t.conflictShoppingLineText
                    : conflictLabel(t, conflict),
                style: sectionHeading(context),
              ),
              if (note != null) Text(note),
              if (!conflict.resolvable)
                Text(t.conflictNewerFormat)
              else if (onKeep == null)
                Text(t.onlyManagers),
              const SizedBox(height: 8),
              RadioColumn<ConflictVersion?>(
                value: null,
                onChanged: switch (onKeep) {
                  final keep? => (version) {
                    if (version != null) keep(version);
                  },
                  null => null,
                },
                options: [
                  for (final version in conflict.versions)
                    RadioOption(
                      value: version,
                      title: Semantics(
                        hint: t.conflictKeep,
                        child: Text(
                          conflictValue(t, locale, conflict, version),
                        ),
                      ),
                      subtitle: Text(origin(version)),
                    ),
                ],
              ),
              // The texts beside each other (obf-1421), the first with each
              // of the others.
              if (conflict.unit == NoteKeys.text &&
                  conflict.versions.length > 1)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: SideBySideButton(
                    key: ValueKey('side-by-side-${conflict.entity}'),
                    parts: () => [
                      for (final other in conflict.versions.skip(1))
                        SidePart(
                          leftTitle: origin(conflict.versions.first),
                          rightTitle: origin(other),
                          left: conflictValue(
                            t,
                            locale,
                            conflict,
                            conflict.versions.first,
                          ),
                          right: conflictValue(t, locale, conflict, other),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// [conflicts] without those about what a closed locked Area hides: a
/// Note filed in it, a Section of such a Note, a Line of its Checklist,
/// a Routine spawned from one, or one of its Topics. Area names show, as
/// they do in the list.
List<Conflict> visibleConflicts(
  Store store,
  AppLock? lock,
  List<Conflict> conflicts,
) {
  if (lock == null) return conflicts;
  final notes = Notes(store);
  bool hidden(Conflict c) {
    switch (c.type) {
      case NoteKeys.typeNote:
        final note = notes.byId(c.entity);
        return note != null && lock.hides(note);
      case SectionKeys.typeSection:
        final noteId = store.current(c.entity, SectionKeys.note);
        final note = noteId == null ? null : notes.byId(noteId);
        return note != null && lock.hides(note);
      case ChecklistKeys.typeLine:
        final noteId = store.current(c.entity, ChecklistKeys.note);
        final note = noteId == null ? null : notes.byId(noteId);
        return note != null && lock.hides(note);
      case RoutineKeys.typeRoutine:
        final routine = Routines(store).byId(c.entity);
        return routine != null && lock.hidesRoutine(routine);
      case PlaceKeys.typeTopic:
        final topic = Places(store).topicById(c.entity);
        return topic != null && lock.isAreaClosed(topic.areaId);
    }
    return false;
  }

  return [
    for (final c in conflicts)
      if (!hidden(c)) c,
  ];
}

/// What [conflict] is about: which field of which kind of thing.
String conflictLabel(AppLocalizations t, Conflict conflict) => switch ((
  conflict.type,
  conflict.unit,
)) {
  (NoteKeys.typeNote, NoteKeys.text) => t.conflictNoteText,
  (SectionKeys.typeSection, SectionKeys.text) => t.conflictSectionText,
  (ChecklistKeys.typeLine, ChecklistKeys.text) => t.conflictLineText,
  (PlaceKeys.typeArea, PlaceKeys.name) => t.conflictAreaName,
  (PlaceKeys.typeTopic, PlaceKeys.name) => t.conflictTopicName,
  (NamedPlaceKeys.typeNamedPlace, NamedPlaceKeys.name) => t.conflictPlaceName,
  (NamedPlaceKeys.typeNamedPlace, NamedPlaceKeys.radius) =>
    t.conflictPlaceRadius,
  (RoutineKeys.typeRoutine, scheduleUnit) => t.conflictSchedule,
  _ => t.conflictOther,
};

/// What [version] holds, in words.
String conflictValue(
  AppLocalizations t,
  String locale,
  Conflict conflict,
  ConflictVersion version,
) {
  if (conflict.unit == scheduleUnit) {
    final schedule = Routines.scheduleOf(version.values);
    return schedule == null
        ? t.conflictEmpty
        : scheduleText(t, locale, schedule);
  }
  // A text shows as its source text, whatever its format, its boxes
  // without their ids (ADR 0035).
  final value = conflict.unit == NoteKeys.text
      ? TextBoxes.strip(version.text.text)
      : version.value;
  if (value == null || value.isEmpty) return t.conflictEmpty;
  if (conflict.unit == NamedPlaceKeys.radius) {
    final metres = double.tryParse(value);
    if (metres != null) return t.radiusMetres(metres.round());
  }
  return value;
}

/// Where and when [entry] was written: this Device, a paired Device by
/// the name it goes by, or the author name it carries.
String conflictOrigin(
  AppLocalizations t,
  Store store,
  Entry entry,
  String when,
) {
  if (entry.device == store.deviceId) return t.conflictOnThisDevice(when);
  final name = store.pairedDevice(entry.device)?.name ?? '';
  if (name.isNotEmpty) return t.conflictOnDevice(name, when);
  if (entry.author.isNotEmpty) return t.conflictOnDevice(entry.author, when);
  return t.conflictOnUnnamed(when);
}
