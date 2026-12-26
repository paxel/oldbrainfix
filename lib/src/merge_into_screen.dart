import 'dates.dart';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'app_lock.dart';
import 'area_look.dart';
import 'browser.dart';
import 'fold_row.dart';
import 'hidden_from_ai_view.dart';
import 'l10n.dart';
import 'note_card.dart';
import 'page_bar.dart';
import 'place_names.dart';
import 'system_bars.dart';
import 'text_marks_view.dart';

/// Opens "merge into…" for [note] and merges it into the Note picked
/// there; true when it was merged. Hidden from AI and a Shared Area do
/// not meet in a Merge (#267): asked as when filing. With [adding], by
/// default for an Unsorted Note (#308), the page offers the Notes added
/// to last first.
Future<bool> mergeNote(
  BuildContext context,
  Notes notes,
  Places places,
  Note note, {
  bool? adding,
}) async {
  final intoId = await Navigator.of(context).push(
    MaterialPageRoute<String>(
      builder: (_) => MergeIntoScreen(
        notes: notes,
        places: places,
        noteId: note.id,
        adding: adding ?? note.isUnsorted,
      ),
    ),
  );
  if (intoId == null || !context.mounted) return false;
  final merged = await unlessHiddenFromAi(context, notes.store, () {
    notes.merge(note.id, intoId);
    return true;
  });
  return merged ?? false;
}

/// Picks the Note to merge the Note [noteId] into: every other Note it
/// may merge into by Kind ([Notes.mayMergeInto], obf-1236) as a card,
/// newest first, in a tree of its Areas and Topics that fold (obf-1371),
/// with a search field over them. Pops with the picked
/// Note's id. For several Notes (#273), [ticked], a Note is offered that
/// each other ticked Note may merge into; without either, for an answer
/// of Ask, a Plain Note, only Plain Notes.
///
/// With [adding], for a capture, an answer of Ask or an Unsorted Note
/// (#308), "Added to recently" with the Notes this Device added to
/// last at the top while nothing is typed, as File into… has its places
/// (#272), and only the Notes this Device may add to; the pick is kept
/// as added to last. A capture [hidden] from AI is offered no Note of a
/// Shared Area (#267). Its title is "Merge into…" for a Note picked to
/// merge and "Add to Note…" for an answer of Ask (obf-1014).
///
/// With [takes], for an Attachment to move (obf-1404), every Note but
/// [noteId] that [takes] says yes to, under [title].
class MergeIntoScreen extends StatefulWidget {
  final Notes notes;
  final Places places;
  final String? noteId;
  final List<String> ticked;
  final bool adding;
  final bool hidden;
  final bool Function(String intoId)? takes;
  final String? title;

  const MergeIntoScreen({
    super.key,
    required this.notes,
    required this.places,
    this.noteId,
    this.ticked = const [],
    this.adding = false,
    this.hidden = false,
    this.takes,
    this.title,
  });

  @override
  State<MergeIntoScreen> createState() => _MergeIntoScreenState();
}

class _MergeIntoScreenState extends State<MergeIntoScreen>
    with SearchesAfterPause {
  final _query = TextEditingController();

  /// The text [_shown] was searched for; the field's own may be newer.
  String _searched = '';
  late List<PlacedNote> _shown = _load();

  /// With [MergeIntoScreen.adding], the Notes added to last that are
  /// offered, the latest first.
  late final List<PlacedNote> _recent = widget.adding
      ? [
          for (final id in widget.notes.store.recentlyAddedTo)
            ?_shown.where((placed) => placed.note.id == id).firstOrNull,
        ]
      : const [];

  /// The Areas and Topics shown open (obf-1371), at first those the Note
  /// sits in; while a search has text every one is.
  late final Set<String> _open = _openAtFirst();

  Set<String> _openAtFirst() {
    final note = switch (widget.noteId) {
      final id? => widget.notes.byId(id),
      null => null,
    };
    if (note == null) return {};
    final placed = placeNote(widget.places, note);
    return {?placed.area?.id, ?placed.topic?.id};
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  /// The Notes to merge into: not this one, nor those of closed locked
  /// Areas, only those whose Kind takes what merges ([_takes]); adding,
  /// only those this Device may add to, and for a capture hidden from AI
  /// none of a Shared Area.
  List<PlacedNote> _load() {
    final lock = LockScope.of(context);
    final store = widget.notes.store;
    bool offered(PlacedNote placed) {
      if (!_takes(placed.note.id)) return false;
      if (!widget.adding) return true;
      if (!placed.amends) return false;
      if (!widget.hidden) return true;
      final area = store.areaOf(placed.note.id);
      return area == null || !store.isShared(area);
    }

    _searched = _query.text;
    // Placed for all of them at once, not once per Note (obf-1068).
    return [
      for (final placed in placeNotesShown(widget.places, [
        for (final note in Search(store).notes(_searched))
          if (note.id != widget.noteId) note,
      ], lock))
        if (offered(placed)) placed,
    ];
  }

  /// Whether what merges may merge into the Note [intoId] (obf-1236): the
  /// Note, or each other ticked Note, by [_fits]; an answer of Ask is a
  /// Plain Note.
  bool _takes(String intoId) {
    if (widget.takes case final takes?) return takes(intoId);
    final notes = widget.notes;
    if (widget.noteId case final id?) return _fits(id, intoId);
    if (widget.ticked.isEmpty) {
      return NoteKinds(notes.store).of(intoId) == NoteKind.plain;
    }
    return widget.ticked.every((id) => id == intoId || _fits(id, intoId));
  }

  /// Whether the Note [id] may merge into the Note [intoId]: as
  /// [Notes.mayMergeInto] says, or Plain into Plain, whose Kinds always
  /// fit, where Hidden from AI meeting a Shared Area is asked after the
  /// pick, as when filing (#267).
  bool _fits(String id, String intoId) {
    if (widget.notes.mayMergeInto(id, intoId)) return true;
    final kinds = NoteKinds(widget.notes.store);
    return kinds.of(id) == NoteKind.plain && kinds.of(intoId) == NoteKind.plain;
  }

  /// Pops with [id]; adding, it is kept as added to last.
  void _pick(String id) {
    if (widget.adding) widget.notes.store.addedTo(id);
    Navigator.of(context).pop(id);
  }

  void _search() => setState(() => _shown = _load());

  /// A letter typed: the search runs once typing pauses, an emptied
  /// field shows every Note at once.
  void _typed(String query) =>
      query.trim().isEmpty ? _set(query) : searchAfterPause(_search);

  /// The search set as a whole runs now.
  void _set(String _) => searchNow(_search);

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final when = numericDate(Localizations.localeOf(context).toString())
        .add_Hm();
    return Scaffold(
      appBar: pageBar(
        context,
        // A Note picked to merge is Merge into… also from an Unsorted
        // Note's card (obf-1014); an answer of Ask is added.
        title:
            widget.title ??
            (widget.adding && widget.noteId == null
                ? t.addToNote
                : t.mergeInto),
        background: searchHeaderColour(context),
      ),
      body: Column(
        children: [
          // The Notes scroll under its line (obf-1088).
          SearchBand(
            child: BrowserSearchField(
              controller: _query,
              hint: t.searchAllHint,
              onChanged: _typed,
              onSet: _set,
            ),
          ),
          Expanded(
            child: ListView(
              padding: clearOfSystemBars(
                context,
                const EdgeInsets.symmetric(vertical: 8),
              ),
              children: _shown.isEmpty
                  ? [
                      BrowserEmpty(
                        text: _searched.trim().isNotEmpty
                            ? t.nothingFound
                            : widget.adding || widget.takes != null
                            ? t.noNoteToAddTo
                            : t.noOtherNotes,
                      ),
                    ]
                  : [
                      if (_recent.isNotEmpty && _searched.trim().isEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                          child: Text(
                            t.addToNoteRecent,
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                        ),
                        for (final placed in _recent)
                          KeyedSubtree(
                            key: ValueKey(
                              'add-to-note-recent-${placed.note.id}',
                            ),
                            child: _card(placed, when),
                          ),
                        const Divider(height: 24),
                      ],
                      ..._tree(_shown, when),
                    ],
            ),
          ),
        ],
      ),
    );
  }

  /// [shown] as a tree (obf-1371): each Area, then its Topics and its
  /// Notes in no Topic, each Topic then its Notes, the Areas and Topics by
  /// name, each folding with the + or − in front of it; the Notes in no
  /// Area after them.
  List<Widget> _tree(List<PlacedNote> shown, DateFormat when) {
    final t = context.t;
    final scheme = Theme.of(context).colorScheme;
    final searching = _searched.trim().isNotEmpty;
    final areas = <String, Area>{};
    final topics = <String, Map<String, Topic>>{};
    final under = <String, List<PlacedNote>>{};
    final loose = <PlacedNote>[];
    for (final placed in shown) {
      final area = placed.area;
      if (area == null) {
        loose.add(placed);
        continue;
      }
      areas[area.id] = area;
      final topic = placed.topic;
      if (topic != null) (topics[area.id] ??= {})[topic.id] = topic;
      (under[topic?.id ?? area.id] ??= []).add(placed);
    }
    int byName(String a, String b) =>
        a.toLowerCase().compareTo(b.toLowerCase());
    Widget fold(String id) {
      final open = searching || _open.contains(id);
      return foldButton(
        key: ValueKey('merge-into-fold-$id'),
        open: open,
        tooltip: open ? t.mergeIntoFold : t.mergeIntoUnfold,
        onPressed: () => setState(() {
          if (searching) return;
          if (!_open.remove(id)) _open.add(id);
        }),
      );
    }

    void toggle(String id) => setState(() {
      if (!_open.remove(id)) _open.add(id);
    });
    bool open(String id) => searching || _open.contains(id);
    Widget notes(String id, double indent) => Padding(
      padding: EdgeInsets.only(left: indent),
      child: Column(
        children: [
          for (final placed in under[id] ?? const <PlacedNote>[])
            _card(placed, when),
        ],
      ),
    );
    return [
      for (final area
          in areas.values.toList()
            ..sort((a, b) => byName(areaName(t, a), areaName(t, b)))) ...[
        FoldRow(
          key: ValueKey('merge-into-area-${area.id}'),
          fold: fold(area.id),
          child: ListTile(
            contentPadding: const EdgeInsets.only(right: 16),
            leading: Icon(
              areaIconData(area.icon) ?? Icons.folder,
              color:
                  areaColour(area.colour, Theme.of(context).brightness) ??
                  scheme.outline,
            ),
            title: Text(
              areaName(t, area),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            onTap: searching ? null : () => toggle(area.id),
          ),
        ),
        if (open(area.id)) ...[
          for (final topic
              in (topics[area.id]?.values.toList() ?? <Topic>[])
                ..sort((a, b) => byName(topicName(t, a), topicName(t, b)))) ...[
            FoldRow(
              key: ValueKey('merge-into-topic-${topic.id}'),
              indent: foldWidth,
              fold: fold(topic.id),
              child: ListTile(
                contentPadding: const EdgeInsets.only(right: 16),
                title: Row(
                  children: [
                    if (topicMark(context, area, topic, size: 20)
                        case final mark?) ...[
                      mark,
                      const SizedBox(width: 8),
                    ],
                    Flexible(child: Text(topicName(t, topic))),
                  ],
                ),
                onTap: searching ? null : () => toggle(topic.id),
              ),
            ),
            if (open(topic.id)) notes(topic.id, foldWidth * 2),
          ],
          notes(area.id, foldWidth),
        ],
      ],
      for (final placed in loose) _card(placed, when),
    ];
  }

  /// [placed] as a card a tap picks, also on a tag.
  Widget _card(PlacedNote placed, DateFormat when) {
    final (:note, :area, :topic, changes: _, schedules: _, amends: _, :author) =
        placed;
    // The whole card picks: a tap on a file's row, its menu or a photo
    // must not open that here (obf-1404).
    return TagSearchScope(
      onSearch: null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _pick(note.id),
        child: AbsorbPointer(
          child: NoteCard(
            note: note,
            when: when,
            area: area,
            topic: topic,
            author: author,
            showPlace: true,
            onTap: () => _pick(note.id),
          ),
        ),
      ),
    );
  }
}
