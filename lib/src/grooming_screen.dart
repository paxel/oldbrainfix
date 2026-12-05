import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'announcements.dart';
import 'app_lock.dart';
import 'areas_screen.dart';
import 'big_screen.dart';
import 'browser.dart';
import 'folder_platform.dart';
import 'import_run.dart';
import 'l10n.dart';
import 'note_card.dart';
import 'note_editor_screen.dart';
import 'page_bar.dart';
import 'place_names.dart';
import 'routine_editor_screen.dart' show deviceWallClock;
import 'system_bars.dart';

/// The page of the place Grooming, from the top of the Areas list
/// (obf-1209). The Areas list asks for the fingerprint or PIN first, so
/// the locked Areas closed when it opens stay out of its search.
PlaceRoute<void> groomingRoute(
  Notes notes,
  Places places,
  BrowserTrail trail,
) => PlaceRoute(
  // Its row is on the Areas list, so the sidebar marks the Areas.
  place: const ShownPlace(PlaceKind.areas),
  builder: (_) => GroomingScreen(notes: notes, places: places, trail: trail),
);

/// The search of Grooming as a long job ([JobRunner]), in an isolate of
/// its own on the phone (ADR 0067): the Notes of the Areas of [closed]
/// left out, a Note of an Area of [locked] kept first. At the top level,
/// so the closure that crosses into the job's isolate holds only the two
/// sets of ids; two Areas of [locked] are not offered to merge
/// (obf-1221). The core asks the stop between every Note; the file
/// behind it is looked at every 64th time.
@visibleForTesting
LongWork<List<GroomingGroup>?> groomingSearchJob(
  Set<String> closed,
  Set<String> locked,
) => (store, _, _, stop) async {
  var asked = 0;
  return Grooming(store).search(
    wallClock: deviceWallClock,
    closed: closed,
    locked: locked,
    stop: () => asked++ % 64 == 0 && stop(),
  );
};

/// The place Grooming (obf-1209, ADR 0067): it searches when it opens,
/// saying "Searching…", and the search stops when the page is left; then
/// each group the core found, with its Notes as compact cards naming
/// their place (a tap opens the Note), what Do it does, Do it and Later.
/// Later hides the group until the place is opened again; Do it on
/// duplicates and junk moves Notes to the trash with the offer to undo at
/// the top, on an import Area opens the Area, and on older versions or
/// one subject (obf-1210) merges the others into the Note kept first,
/// saying so at the top. Two Areas or Topics of one name (obf-1221) show
/// what each holds; Do it merges the second into the first, Turn round
/// swaps the two, and Rename names the second anew. Swipe right goes
/// back.
class GroomingScreen extends StatefulWidget {
  final Notes notes;
  final Places places;
  final BrowserTrail trail;

  const GroomingScreen({
    super.key,
    required this.notes,
    required this.places,
    required this.trail,
  });

  @override
  State<GroomingScreen> createState() => _GroomingScreenState();
}

class _GroomingScreenState extends State<GroomingScreen> {
  /// The groups still shown; null while the search runs.
  List<GroomingGroup>? _groups;

  /// Where each Note of the groups is filed, by its id.
  Map<String, PlacedNote> _placed = const {};

  /// The name each import Area shows, by its id.
  Map<String, String> _areaNames = const {};

  /// The name each place of one name shows, and the Area of two Topics,
  /// by its id.
  Map<String, String> _placeNames = const {};

  /// What each place of one name holds, by its id.
  Map<String, ({int notes, int topics})> _holds = const {};

  /// The places of one name this Device may rename, by id.
  Set<String> _renamable = const {};

  /// The [groupKey]s of the places of one name whose offer is turned
  /// round: the one kept is merged into the other.
  final _turned = <String>{};

  var _failed = false;

  final _stop = JobStop();

  /// Whether the search runs: leaving raises its stop only then, so no
  /// file is left behind once it ended.
  var _searching = false;

  AppLock? _lock;

  Store get _store => widget.notes.store;

  @override
  void initState() {
    super.initState();
    // After the first frame, so "Searching…" shows before it reads.
    WidgetsBinding.instance.addPostFrameCallback((_) => _search());
  }

  @override
  void dispose() {
    _lock?.removeListener(_lockChanged);
    if (_searching) _stop.raise();
    super.dispose();
  }

  Future<void> _search() async {
    if (!mounted) return;
    final lock = LockScope.of(context);
    _lock = lock?..addListener(_lockChanged);
    final runner = ImportJobsScope.of(context)?.runner;
    final job = groomingSearchJob(
      lock?.closedAreas ?? const {},
      _store.lockedAreas,
    );
    _searching = true;
    try {
      final groups = runner == null
          ? await job(_store, const NoFolders(), (_, _) {}, () => _stop.raised)
          : await runner.run(_store, job, (_, _) {}, _stop);
      if (!mounted || groups == null) return;
      setState(() => _read(groups));
      // An Area closed again while it searched leaves its groups out.
      _lockChanged();
    } on Object {
      // A search that failed must not keep saying "Searching…".
      if (!mounted) return;
      setState(() => _failed = true);
    } finally {
      _searching = false;
      _stop.clear();
    }
  }

  /// Shows [groups], with the names, places and contents they show read
  /// from the store, their Notes too when not [fresh] from the search.
  void _read(List<GroomingGroup> groups, {bool fresh = true}) {
    final t = context.t;
    final places = widget.places;
    String? shownName(String id) =>
        switch ((places.areaById(id), places.topicById(id))) {
          (final area?, _) => areaName(t, area),
          (_, final topic?) => topicName(t, topic),
          _ => null,
        };
    final same = [
      for (final group in groups)
        if (group case SameName(:final keep, :final other)) ...[keep, other],
    ];
    _areaNames = {
      for (final group in groups)
        if (group case ImportArea(:final areaId, :final name))
          areaId: shownName(areaId) ?? name,
    };
    _placeNames = {
      for (final group in groups)
        if (group case SameName(:final keep, :final other, :final areaId))
          for (final id in [keep, other, ?areaId]) id: ?shownName(id),
    };
    _holds = {
      for (final id in same)
        id: (
          notes: widget.notes.countInside(id),
          topics: places.areaById(id) == null ? 0 : places.topics(id).length,
        ),
    };
    _renamable = {
      if (!_store.isLegacySpace)
        for (final id in same)
          if (_store.mayManage(places.topicById(id)?.areaId ?? id)) id,
    };
    // A Note's place read anew after a merge, as it moved the Note.
    _placed = {
      for (final placed in placeNotes(places, [
        for (final group in groups)
          for (final note in _notesOf(group))
            fresh ? note : widget.notes.byId(note.id) ?? note,
      ]))
        placed.note.id: placed,
    };
    _groups = groups;
  }

  /// [group] done, if any, and the places of one name that no longer
  /// clash, as one was merged or renamed, gone too.
  void _settle(GroomingGroup? group) {
    final groups = _groups;
    if (groups == null) return;
    final places = widget.places;
    String? key(String id, String? areaId) =>
        switch ((places.areaById(id), places.topicById(id))) {
          (final area?, _) when areaId == null => Places.nameKey(area.name),
          (_, final topic?) when topic.areaId == areaId => Places.nameKey(
            topic.name,
          ),
          _ => null,
        };
    bool clashes(SameName same) {
      final kept = key(same.keep, same.areaId);
      return kept != null && kept == key(same.other, same.areaId);
    }

    setState(
      () => _read([
        for (final shown in groups)
          if (shown != group && (shown is! SameName || clashes(shown))) shown,
      ], fresh: false),
    );
  }

  /// An Area closed again while the page shows, as the lock does after
  /// the re-lock time: the groups with something of it go.
  void _lockChanged() {
    final groups = _groups;
    final lock = _lock;
    if (!mounted || groups == null || lock == null) return;
    final closed = lock.closedAreas;
    if (closed.isEmpty) return;
    bool touches(GroomingGroup group) => switch (group) {
      ImportArea(:final areaId) => closed.contains(areaId),
      // Two Areas stay, as their names show while closed.
      SameName(:final areaId) => areaId != null && closed.contains(areaId),
      _ => _notesOf(group).any((note) {
        final placed = _placed[note.id];
        final area = placed?.topic?.areaId ?? placed?.area?.id;
        return area != null && closed.contains(area);
      }),
    };
    if (!groups.any(touches)) {
      // Two Areas of one name, one closed, no longer say what it holds.
      if (groups.any(
        (group) =>
            group is SameName &&
            (closed.contains(group.keep) || closed.contains(group.other)),
      )) {
        setState(() {});
      }
      return;
    }
    setState(
      () => _groups = [
        for (final group in groups)
          if (!touches(group)) group,
      ],
    );
  }

  /// Later: the group goes until the place is opened again.
  void _later(GroomingGroup group) =>
      setState(() => _groups = [...?_groups]..remove(group));

  Future<void> _doIt(GroomingGroup group) async {
    final grooming = Grooming(_store);
    switch (group) {
      case Duplicates():
        _trashed(
          group,
          grooming.keepDuplicate(group, wallClock: deviceWallClock),
        );
      case Junk():
        _trashed(group, grooming.trashJunk(group, wallClock: deviceWallClock));
      case ImportArea(:final areaId):
        await _openArea(areaId);
      case MergeGroup():
        _merged(group, grooming.mergeGroup(group));
      case SameName():
        _merge(group);
    }
  }

  /// The two places of one name in [group] as shown: the one merged into
  /// first, the one merged second.
  (String into, String from) _pair(SameName group) =>
      _turned.contains(groupKey(group))
      ? (group.other, group.keep)
      : (group.keep, group.other);

  /// Do it on places of one name: the second is merged into the first,
  /// which the page then shows gone. Nothing announces it, as the group
  /// gone shows it, and nothing undoes it (ADR 0067).
  void _merge(SameName group) {
    final (into, from) = _pair(group);
    try {
      widget.places.mergePlace(from, into);
    } on StateError {
      // A sync changed them since the search: the group goes.
    } on ArgumentError {
      // One of the two is gone meanwhile.
    }
    _settle(group);
  }

  void _turn(SameName group) => setState(() {
    final key = groupKey(group);
    if (!_turned.remove(key)) _turned.add(key);
  });

  /// The place of one name in [group] Rename names anew: the second,
  /// else the first where only it may be renamed; null for neither.
  ({String id, bool first})? _renameOf(SameName group) {
    final (into, from) = _pair(group);
    if (_renamable.contains(from)) return (id: from, first: false);
    if (_renamable.contains(into)) return (id: into, first: true);
    return null;
  }

  /// Rename on places of one name, as the Areas list renames it; the
  /// group goes once the two names differ.
  Future<void> _rename(String id) async {
    final t = context.t;
    final places = widget.places;
    final String shown;
    final TakenNames taken;
    if (places.areaById(id) case final area?) {
      shown = areaName(t, area);
      if (!await openLockedArea(context, LockScope.of(context), id, shown)) {
        return;
      }
      if (!mounted) return;
      taken = TakenNames.areas(t, places, own: area);
    } else if (places.topicById(id) case final topic?) {
      shown = topicName(t, topic);
      taken = TakenNames.topics(t, places, topic.areaId, own: topic);
    } else {
      _settle(null);
      return;
    }
    final name = await askName(
      context,
      title: t.rename,
      initial: shown,
      taken: taken,
      save: (name) {
        if (name != shown) places.rename(id, name);
      },
    );
    if (!mounted || name == null || name == shown) return;
    _settle(null);
  }

  /// The group done: it goes, and the top says how many Notes [ids] were
  /// merged into the one kept, with the offer to undo the merges.
  void _merged(MergeGroup group, List<String> ids) {
    _later(group);
    if (ids.isEmpty) return;
    final kept = widget.notes.byId(group.keep);
    if (kept == null) return;
    final t = context.t;
    final name = noteText(t, kept).trim().split('\n').first.trim();
    final notes = widget.notes;
    // Undone, each merged Note is its own again, a Login with its
    // fields (ADR 0067).
    AnnouncementsScope.of(context)?.offerUndo(
      t.groomingMerged(ids.length, name),
      () => notes.undoMergeAll(ids),
    );
  }

  /// The group done: it goes, and the Notes [ids] it moved to the trash
  /// are offered back at the top (#268), all at once.
  void _trashed(GroomingGroup group, List<String> ids) {
    _later(group);
    if (ids.isEmpty) return;
    final notes = widget.notes;
    AnnouncementsScope.of(context)?.offerUndo(context.t.undoNoteTrashed, () {
      // The Trash, a purge or a sync may have got to some first. Moved
      // Routines and links stay with the Note kept (ADR 0067).
      _store.batch(() {
        for (final id in ids) {
          if (notes.byId(id)?.isTrashed != true) continue;
          if (!_store.mayChange(id)) continue;
          notes.restore(id);
        }
      });
    });
  }

  Future<void> _openArea(String areaId) async {
    final area = widget.places.areaById(areaId);
    if (area == null) return;
    final open = await openLockedArea(
      context,
      LockScope.of(context),
      area.id,
      areaName(context.t, area),
    );
    if (!open || !mounted) return;
    widget.trail.choseArea(area);
    await Navigator.of(context).push(
      BrowserRoute<void>(
        place: ShownPlace.area(area.id),
        builder: (_) => AreaScreen(
          notes: widget.notes,
          places: widget.places,
          trail: widget.trail,
          areaId: area.id,
        ),
      ),
    );
  }

  Future<void> _openNote(Note note) =>
      openNote(context, widget.notes, widget.places, note);

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final locale = Localizations.localeOf(context).toString();
    final when = DateFormat.yMd(locale).add_Hm();
    final day = DateFormat.yMMMd(locale);
    final groups = _groups;
    return BrowserSwipes(
      child: Scaffold(
        appBar: pageBar(context, title: t.groomingTitle),
        body: ListView(
          padding: clearOfSystemBars(
            context,
            const EdgeInsets.symmetric(vertical: 8),
          ),
          children: [
            if (_failed)
              BrowserEmpty(
                key: const ValueKey('grooming-failed'),
                text: t.groomingFailed,
              )
            else if (groups == null)
              const _Searching()
            else if (groups.isEmpty)
              BrowserEmpty(
                key: const ValueKey('grooming-nothing'),
                text: t.groomingNothing,
              )
            else
              for (final group in groups)
                _GroupView(
                  key: ValueKey('grooming-${groupKey(group)}'),
                  id: groupKey(group),
                  shown: _shownOf(t, day, group),
                  lines: group is SameName ? _linesOf(t, group) : const [],
                  notes: [
                    for (final note in _notesOf(group)) ?_placed[note.id],
                  ],
                  when: when,
                  onOpen: _openNote,
                  onDoIt: group is SameName && !group.mergeable
                      ? null
                      : () => _doIt(group),
                  onTurn:
                      group is SameName &&
                          group.mergeable &&
                          !group.keep.startsWith('area:help-')
                      ? () => _turn(group)
                      : null,
                  rename: switch (group) {
                    SameName() => switch (_renameOf(group)) {
                      (:final id, :final first) => (
                        label: first
                            ? t.groomingSameRenameFirst(_kindOf(group))
                            : t.groomingSameRename(_kindOf(group)),
                        onTap: () => _rename(id),
                      ),
                      null => null,
                    },
                    _ => null,
                  },
                  onLater: () => _later(group),
                ),
          ],
        ),
      ),
    );
  }

  /// What the page says of [group]: its title and what Do it does.
  ({String title, String proposal}) _shownOf(
    AppLocalizations t,
    DateFormat day,
    GroomingGroup group,
  ) => switch (group) {
    Duplicates(:final notes) => (
      title: t.groomingDuplicates(notes.length),
      proposal: t.groomingDuplicatesProposal(notes.length - 1),
    ),
    Junk(kind: JunkKind.empty, :final notes) => (
      title: t.groomingEmpty(notes.length),
      proposal: t.groomingJunkProposal(notes.length),
    ),
    Junk(kind: JunkKind.allChecked, :final notes) => (
      title: t.groomingAllChecked(notes.length),
      proposal: t.groomingJunkProposal(notes.length),
    ),
    ImportArea(:final areaId, :final name, :final count, :final since) => (
      title: t.groomingImportArea(
        _areaNames[areaId] ?? name,
        count,
        day.format(since.toLocal()),
      ),
      proposal: t.groomingImportProposal,
    ),
    OlderVersions(:final notes, :final why) => (
      title: t.groomingVersions(notes.length),
      proposal: t.groomingVersionsProposal(why.name, notes.length - 1),
    ),
    OneSubject(:final notes, :final why) => (
      title: t.groomingSubject(notes.length),
      proposal: t.groomingSubjectProposal(why.name, notes.length - 1),
    ),
    SameName(:final areaId, :final mergeable) && final same => (
      title: switch ((_placeNames[_pair(same).$1], areaId)) {
        (final name?, null) => t.groomingSameAreas(name),
        (final name?, final areaId?) => t.groomingSameTopics(
          name,
          _placeNames[areaId] ?? '',
        ),
        (null, _) => same.name,
      },
      proposal: switch ((mergeable, areaId)) {
        (false, _) => t.groomingSameApart,
        (true, null) => t.groomingSameAreasProposal,
        (true, _) => t.groomingSameTopicsProposal,
      },
    ),
  };

  /// What each of two places of one name holds, the first, then the
  /// second.
  List<String> _linesOf(AppLocalizations t, SameName group) {
    String holds(String id) {
      // A closed Area's contents stay unsaid, as on the Areas list.
      if (_lock?.isAreaClosed(id) ?? false) return t.areaLocked;
      final (:notes, :topics) = _holds[id] ?? (notes: 0, topics: 0);
      return group.areaId == null
          ? t.groomingSameAreaHolds(notes, topics)
          : t.groomingSameTopicHolds(notes);
    }

    final (into, from) = _pair(group);
    final kind = _kindOf(group);
    return [
      t.groomingSameFirst(kind, holds(into)),
      t.groomingSameSecond(kind, holds(from)),
    ];
  }

  /// Whether [group] is of two Areas or two Topics, as its strings ask.
  String _kindOf(SameName group) => group.areaId == null ? 'area' : 'topic';
}

/// The Notes [group] is about, as its cards show them: none for an import
/// Area, whose Notes its page shows, nor for places of one name.
List<Note> _notesOf(GroomingGroup group) => switch (group) {
  Duplicates(:final notes) => notes,
  Junk(:final notes) => notes,
  ImportArea() => const [],
  MergeGroup(:final notes) => notes,
  SameName() => const [],
};

/// The part of the keys of [group]'s widgets that tells it from the
/// others: its kind and the Note kept, the kind of junk or the Area;
/// older versions and one subject by the Note they are merged into;
/// places of one name by the two as found, turned round or not.
@visibleForTesting
String groupKey(GroomingGroup group) => switch (group) {
  Duplicates(:final keep) => 'duplicates-$keep',
  Junk(:final kind) => 'junk-${kind.name}',
  ImportArea(:final areaId) => 'import-$areaId',
  OlderVersions(:final keep) => 'versions-$keep',
  OneSubject(:final keep) => 'subject-$keep',
  SameName(:final keep, :final other) => 'same-$keep-$other',
};

/// "Searching…" with a spinner while the search runs.
class _Searching extends StatelessWidget {
  const _Searching();

  @override
  Widget build(BuildContext context) => Padding(
    key: const ValueKey('grooming-searching'),
    padding: const EdgeInsets.all(24),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const SizedBox.square(
          dimension: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        const SizedBox(width: 12),
        Text(context.t.groomingSearching),
      ],
    ),
  );
}

/// One group: its title and what Do it does, the [lines] of places of
/// one name, its Notes as compact cards naming their place, then Later,
/// Rename, Turn round and Do it, those it has. No card around them, as a
/// card never holds a card.
class _GroupView extends StatelessWidget {
  final String id;
  final ({String title, String proposal}) shown;
  final List<String> lines;
  final List<PlacedNote> notes;
  final DateFormat when;
  final ValueChanged<Note> onOpen;

  /// Null where the group may not be done, as places of one name that
  /// may not be merged.
  final VoidCallback? onDoIt;
  final VoidCallback? onTurn;
  final ({String label, VoidCallback onTap})? rename;
  final VoidCallback onLater;

  const _GroupView({
    super.key,
    required this.id,
    required this.shown,
    required this.lines,
    required this.notes,
    required this.when,
    required this.onOpen,
    required this.onDoIt,
    required this.onTurn,
    required this.rename,
    required this.onLater,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
            child: Semantics(
              header: true,
              child: Text(shown.title, style: text.titleMedium),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
            child: Text(shown.proposal, style: text.bodyMedium),
          ),
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
              child: Text(line, style: text.bodyMedium),
            ),
          for (final placed in notes)
            NoteCard(
              key: ValueKey('grooming-note-${placed.note.id}'),
              note: placed.note,
              when: when,
              area: placed.area,
              topic: placed.topic,
              author: placed.author,
              showPlace: true,
              onTap: () => onOpen(placed.note),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: [
                TextButton.icon(
                  key: ValueKey('grooming-later-$id'),
                  onPressed: onLater,
                  icon: const Icon(Icons.schedule),
                  label: Text(t.groomingLater),
                ),
                if (rename case (:final label, :final onTap))
                  // The standing action where nothing may be merged.
                  onDoIt == null
                      ? OutlinedButton.icon(
                          key: ValueKey('grooming-rename-$id'),
                          onPressed: onTap,
                          icon: const Icon(Icons.edit),
                          label: Text(label),
                        )
                      : TextButton.icon(
                          key: ValueKey('grooming-rename-$id'),
                          onPressed: onTap,
                          icon: const Icon(Icons.edit),
                          label: Text(label),
                        ),
                if (onTurn case final onTurn?)
                  TextButton.icon(
                    key: ValueKey('grooming-turn-$id'),
                    onPressed: onTurn,
                    icon: const Icon(Icons.swap_vert),
                    label: Text(t.groomingSameTurn),
                  ),
                if (onDoIt case final onDoIt?)
                  OutlinedButton.icon(
                    key: ValueKey('grooming-do-$id'),
                    onPressed: onDoIt,
                    icon: const Icon(Icons.check),
                    label: Text(t.groomingDoIt),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
