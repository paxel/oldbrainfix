import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'app_lock.dart';
import 'areas_screen.dart';
import 'browser.dart';
import 'browser_add.dart';
import 'l10n.dart';
import 'merge_into_screen.dart';
import 'note_card.dart';
import 'note_editor_screen.dart';
import 'note_selection.dart';
import 'page_bar.dart';
import 'pictograms.dart';
import 'routine_editor_screen.dart';
import 'system_bars.dart';
import 'tap_mark.dart';

/// Every Note as a diary of cards, newest first, Unsorted ones included
/// and those of closed locked Areas left out; reached from the top of
/// the notes browser, and filtered to one person by "Their Notes" on
/// their Profile. Swipe right goes back. Full or compact as last chosen
/// for this list. Its "+" fans out what it makes, Unsorted (#161), but
/// not on a person's Notes.
class AllNotesScreen extends StatefulWidget {
  final Notes notes;
  final Places places;

  /// Whose Notes show as the screen opens (#53).
  final PersonFilter people;

  const AllNotesScreen({
    super.key,
    required this.notes,
    required this.places,
    this.people = PersonFilter.everyone,
  });

  @override
  State<AllNotesScreen> createState() => _AllNotesScreenState();
}

class _AllNotesScreenState extends State<AllNotesScreen>
    with ReloadsOnLogChange, FoldsNoteCards, SelectsNotes {
  late PersonFilter _people = widget.people;
  late List<PlacedNote> _shown = _load();

  List<PlacedNote> _load() {
    final lock = LockScope.of(context);
    return placeNotes(widget.places, [
      for (final note in widget.notes.store.notesBy(
        widget.notes.all(),
        _people,
      ))
        if (!(lock?.hides(note) ?? false)) note,
    ]);
  }

  void _filter(PersonFilter people) => setState(() {
    _people = people;
    _shown = _load();
    keepShown(_shown);
  });

  void _reload() => setState(() {
    _shown = _load();
    keepShown(_shown);
  });

  @override
  Store get log => widget.notes.store;

  /// "Their Notes" on a Profile keeps its own choice.
  @override
  String get cardsKey => widget.people.isEveryone ? 'allNotes' : 'personNotes';

  @override
  void reloadLog() => _reload();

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

  Future<void> _open(Note note) async {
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

  /// "+" fans out what it makes, Unsorted (#161).
  Future<void> _add(BuildContext button) async {
    final kind = await pickNewKind(
      context,
      button,
      newKinds(widget.notes.store, null),
    );
    if (!mounted || kind == null) return;
    final made = await makeNew(
      context,
      widget.notes,
      widget.places,
      kind,
      onChanged: () {
        if (mounted) _reload();
      },
    );
    if (!mounted) return;
    sayIfFilterHides(
      context,
      widget.notes.store,
      made,
      _people,
      show: () {
        // "Show" clears the filter (obf-1070).
        if (mounted) _filter(PersonFilter.everyone);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    // "Their Notes" on a Profile shows another person's; nothing is made
    // there.
    final adds = widget.people.isEveryone;
    return BrowserSwipes(
      child: selectionBack(
        Scaffold(
          appBar: pageBar(
            context,
            title: selecting
                ? t.notesSelected(selected.length)
                : t.allNotesTitle,
            actions: selecting
                ? noteSelectionActions(
                    context,
                    widget.notes,
                    widget.places,
                    _shown,
                    _reload,
                  )
                : [
                    PersonFilterButton(
                      store: widget.notes.store,
                      filter: _people,
                      onChanged: _filter,
                    ),
                    CompactNotesButton(compact: compact, onChanged: setCompact),
                    if (mayTick(_shown)) selectButton(context),
                  ],
          ),
          body: ListView(
            padding: adds
                ? clearOfFloatingButtons(
                    context,
                    const EdgeInsets.symmetric(vertical: 8),
                  )
                : clearOfSystemBars(
                    context,
                    const EdgeInsets.symmetric(vertical: 8),
                  ),
            children: [
              PersonFilterChips(
                store: widget.notes.store,
                filter: _people,
                onChanged: _filter,
              ),
              if (_shown.isEmpty)
                BrowserEmpty(
                  text: _people.isEveryone ? t.noNotesYet : t.nothingFound,
                )
              else
                ...diaryCards(
                  context,
                  _shown,
                  _file,
                  _merge,
                  _open,
                  notes: widget.notes,
                  onChanged: _reload,
                  // Every Area at once: no screen title names one.
                  showPlace: (_) => true,
                  onSchedule: _schedule,
                  compact: compact,
                  switched: switched,
                  onSwitch: switchView,
                  selected: selecting ? selected : null,
                  onSelect: setSelected,
                ),
            ],
          ),
          floatingActionButton: !adds
              ? null
              : Builder(
                  builder: (button) => TapMarked(
                    child: FloatingActionButton(
                      tooltip: t.addHere,
                      onPressed: () => _add(button),
                      child: ActionIcon(Icon(Icons.add), t.addHere),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}
