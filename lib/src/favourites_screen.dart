import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'app_lock.dart';
import 'area_look.dart';
import 'areas_screen.dart';
import 'big_screen.dart';
import 'browser.dart';
import 'l10n.dart';
import 'merge_into_screen.dart';
import 'note_card.dart';
import 'note_editor_screen.dart';
import 'note_selection.dart';
import 'page_bar.dart';
import 'place_names.dart';
import 'routine_editor_screen.dart';
import 'system_bars.dart';

/// The page of the place Favourites, from the top of the Areas list
/// (obf-1208).
PlaceRoute<void> favouritesRoute(
  Notes notes,
  Places places,
  BrowserTrail trail,
) => PlaceRoute(
  // Its row leads the Areas list, so the sidebar marks the Areas.
  place: const ShownPlace(PlaceKind.areas),
  builder: (_) => FavouritesScreen(notes: notes, places: places, trail: trail),
);

/// The place Favourites (obf-1208): what the person starred, in the
/// groups Areas, Topics and Notes, a group with none left out, in the
/// order the core gives. An Area opens its page, a locked one after its
/// PIN; a Topic its page; the Notes are cards as on every list, with
/// their ⋮ and Select. The Topics and Notes of a closed locked Area stay
/// out. Swipe right goes back.
class FavouritesScreen extends StatefulWidget {
  final Notes notes;
  final Places places;
  final BrowserTrail trail;

  const FavouritesScreen({
    super.key,
    required this.notes,
    required this.places,
    required this.trail,
  });

  @override
  State<FavouritesScreen> createState() => _FavouritesScreenState();
}

class _FavouritesScreenState extends State<FavouritesScreen>
    with ReloadsOnLogChange, FoldsNoteCards, SelectsNotes {
  List<Area> _areas = const [];
  List<Topic> _topics = const [];

  /// The Area of each starred Topic, by its id.
  Map<String, Area> _topicAreas = const {};
  List<PlacedNote> _notes = const [];

  @override
  Store get log => widget.notes.store;

  @override
  String get cardsKey => 'favourites';

  @override
  void reloadLog() => _reload();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  /// Reads only what is starred, without the Topics and Notes of the
  /// locked Areas closed.
  void _load() {
    final t = context.t;
    final (:areas, :topics, :notes) = widget.places.store.favourites(
      closed: LockScope.of(context)?.closedAreas ?? const <String>{},
      shown: (area) => areaName(t, area),
    );
    _areas = areas;
    _topics = topics;
    _topicAreas = {
      for (final topic in topics)
        topic.areaId: ?widget.places.areaById(topic.areaId),
    };
    _notes = placeNotes(widget.places, notes);
    keepShown(_notes);
  }

  void _reload() => setState(_load);

  Future<void> _openArea(Area area) async {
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
    if (!mounted) return;
    _reload();
  }

  Future<void> _openTopic(Topic topic) async {
    widget.trail.choseTopic(topic);
    await Navigator.of(context).push(
      BrowserRoute<void>(
        place: ShownPlace.topic(topic.id),
        builder: (_) => TopicScreen(
          notes: widget.notes,
          places: widget.places,
          topicId: topic.id,
        ),
      ),
    );
    if (!mounted) return;
    _reload();
  }

  Future<void> _file(Note note) async {
    if (await fileNote(context, widget.notes, widget.places, note)) {
      if (!mounted) return;
      _reload();
    }
  }

  Future<void> _merge(Note note) async {
    if (await mergeNote(context, widget.notes, widget.places, note)) {
      if (!mounted) return;
      _reload();
    }
  }

  Future<void> _openNote(Note note) async {
    await openNote(context, widget.notes, widget.places, note);
    if (!mounted) return;
    _reload();
  }

  Future<void> _schedule(Note note, Spawn spawn) async {
    await spawnFromNote(
      context,
      widget.notes,
      widget.places,
      note,
      spawn: spawn,
    );
    if (!mounted) return;
    _reload();
  }

  List<Widget> _areaRows() {
    final t = context.t;
    final lock = LockScope.of(context);
    return [
      for (final area in _areas)
        placeRow(
          key: ValueKey('favourite-area-${area.id}'),
          title: areaName(t, area),
          leading: areaMark(area),
          locked: lock?.isAreaClosed(area.id) ?? false,
          onTap: () => _openArea(area),
        ),
    ];
  }

  List<Widget> _topicRows() {
    final t = context.t;
    return [
      for (final topic in _topics)
        if (_topicAreas[topic.areaId] case final area?)
          placeRow(
            key: ValueKey('favourite-topic-${topic.id}'),
            title: topicName(t, topic),
            // Its Area, as two Areas may hold a Topic of one name.
            subtitle: areaName(t, area),
            leading: topicMark(context, area, topic) ?? areaMark(area),
            onTap: () => _openTopic(topic),
          ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final empty = _areas.isEmpty && _topics.isEmpty && _notes.isEmpty;
    return BrowserSwipes(
      child: selectionBack(
        Scaffold(
          appBar: pageBar(
            context,
            title: selecting
                ? t.notesSelected(selected.length)
                : t.favouritesTitle,
            actions: selecting
                ? noteSelectionActions(
                    context,
                    widget.notes,
                    widget.places,
                    _notes,
                    _reload,
                  )
                : [
                    if (_notes.isNotEmpty)
                      CompactNotesButton(
                        compact: compact,
                        onChanged: setCompact,
                      ),
                    if (mayTick(_notes)) selectButton(context),
                  ],
          ),
          body: ListView(
            padding: clearOfSystemBars(
              context,
              const EdgeInsets.symmetric(vertical: 8),
            ),
            children: [
              if (empty) BrowserEmpty(text: t.favouritesEmpty),
              if (_areas.isNotEmpty) ...[
                _Heading(t.favouritesAreas),
                ..._areaRows(),
              ],
              if (_topics.isNotEmpty) ...[
                _Heading(t.favouritesTopics),
                ..._topicRows(),
              ],
              if (_notes.isNotEmpty) ...[
                _Heading(t.favouritesNotes),
                ...diaryCards(
                  context,
                  _notes,
                  _file,
                  _merge,
                  _openNote,
                  notes: widget.notes,
                  onChanged: _reload,
                  // From every Area: no title names one.
                  showPlace: (_) => true,
                  onSchedule: _schedule,
                  compact: compact,
                  switched: switched,
                  onSwitch: switchView,
                  selected: selecting ? selected : null,
                  onSelect: setSelected,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The heading of a group of Favourites.
class _Heading extends StatelessWidget {
  final String text;

  const _Heading(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}
