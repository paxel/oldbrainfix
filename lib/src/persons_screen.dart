import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'announcements.dart';
import 'app_lock.dart';
import 'areas_screen.dart';
import 'browser.dart';
import 'contacts_platform.dart';
import 'file_platform.dart';
import 'join_persons_screen.dart';
import 'l10n.dart';
import 'merge_into_screen.dart';
import 'note_card.dart';
import 'note_editor_screen.dart';
import 'note_selection.dart';
import 'page_bar.dart';
import 'people_cards.dart';
import 'person_note_view.dart';
import 'pictograms.dart';
import 'routine_editor_screen.dart' show spawnFromNote;
import 'spotlight.dart';
import 'system_bars.dart';
import 'tap_mark.dart';

/// The People page (obf-1280), reached from the Dashboard: on top a
/// search that finds Persons only, with ✕ to clear it, and All, which
/// lists every Person again; under it the actions for People, New
/// Person, Import contacts where the phone has them and Import a vCard
/// file where files can be picked; under them the Persons the search or
/// All shows, as compact cards, by name. Every Person in the lists of
/// any Area shows, those of a closed locked Area left out. A tap on a
/// card opens the Person. Select ticks cards as on a Note list, and
/// the bar then acts on them as there, Write to phone among it; Merge
/// into… is not offered, as a Person never merges. Join two Persons
/// (obf-1281) joins the two ticked, the first by name kept.
class PersonsScreen extends StatefulWidget {
  final Notes notes;
  final Places places;
  final BrowserTrail trail;

  const PersonsScreen({
    super.key,
    required this.notes,
    required this.places,
    required this.trail,
  });

  @override
  State<PersonsScreen> createState() => _PersonsScreenState();
}

class _PersonsScreenState extends State<PersonsScreen>
    with ReloadsOnLogChange, SelectsNotes, SearchesAfterPause {
  final _query = TextEditingController();
  List<PlacedNote> _shown = const [];

  Store get _store => widget.notes.store;

  @override
  Store get log => _store;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A locked Area opened or closed, or the first read.
    _shown = _load();
    keepShown(_shown);
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  /// The Persons in the lists, by name, that the search finds, but those
  /// of a closed locked Area.
  List<PlacedNote> _load() {
    final persons = [
      for (final id in PersonCards(_store).persons()) ?widget.notes.byId(id),
    ];
    return placeNotesShown(
      widget.places,
      Search(_store).among(_query.text, persons),
      LockScope.of(context),
    );
  }

  void _reload() => setState(() {
    _shown = _load();
    keepShown(_shown);
  });

  @override
  void reloadLog() => _reload();

  void _typed(String _) => searchAfterPause(_reload);

  void _set(String _) => searchNow(_reload);

  /// All: the search emptied, every Person listed.
  void _all() {
    _query.clear();
    searchNow(_reload);
  }

  Future<void> _open(Note note) async {
    await openNote(context, widget.notes, widget.places, note);
    if (mounted) _reload();
  }

  Future<void> _file(Note note) async {
    if (await fileNote(context, widget.notes, widget.places, note) && mounted) {
      _reload();
    }
  }

  Future<void> _merge(Note note) async {
    if (await mergeNote(context, widget.notes, widget.places, note) &&
        mounted) {
      _reload();
    }
  }

  Future<void> _schedule(Note note, Spawn spawn) async {
    await spawnFromNote(
      context,
      widget.notes,
      widget.places,
      note,
      spawn: spawn,
    );
    if (mounted) _reload();
  }

  /// New Person: asks a name, makes a Person of it in the Area for
  /// people, or in none while there is none, offers that Area for the
  /// first Person as everywhere, then opens it.
  Future<void> _newPerson() async {
    final t = context.t;
    final name = await askName(context, title: t.peopleNew, creates: true);
    if (!mounted || name == null) return;
    final id = PersonNotes(_store)
        .add(name, place: PersonCards(_store).peopleArea()?.id);
    await offerPeopleArea(context, _store, id);
    if (!mounted) return;
    _reload();
    final note = widget.notes.byId(id);
    if (note != null) await _open(note);
  }

  /// Join two Persons (obf-1281): with exactly two Persons ticked, joins
  /// the second into the first, as the page lists them; else starts
  /// Select and says to tick the two.
  Future<void> _join() async {
    final ticked = selectedOf(_shown);
    if (ticked.length != 2) {
      if (!selecting) startSelecting();
      AnnouncementsScope.of(context)?.announce(context.t.peopleJoinSelect);
      return;
    }
    final [keep, other] = ticked;
    if (await joinPersons(context, _store, keep.id, other.id) && mounted) {
      stopSelecting();
      _reload();
    }
  }

  /// The Persons ticked into the phone's contacts, as new contacts.
  void _writeSelected() {
    final ids = [for (final note in selectedOf(_shown)) note.id];
    unawaited(writeToPhone(context, _store, ids));
    stopSelecting();
  }

  List<Widget> _selectionBar(BuildContext context) {
    Future<void> then(Future<bool> step) async {
      if (await step && mounted) _reload();
    }

    final notes = widget.notes;
    return selectionActions(
      context,
      _shown,
      onFile: () => then(fileSelected(notes, widget.places, _shown)),
      onImportance: (importance) {
        setSelectedImportance(notes, _shown, importance);
        _reload();
      },
      onWriteToPhone: ContactsScope.of(context).available
          ? _writeSelected
          : null,
      onExportAxt: () => exportSelectedAxt(_store, _shown),
      onSendNearby: () => sendSelectedNearby(_store, _shown),
      onTrash: () {
        trashSelected(notes, _shown);
        _reload();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final searching = _query.text.trim().isNotEmpty;
    return selectionBack(
      Scaffold(
        appBar: pageBar(
          context,
          title: selecting
              ? t.notesSelected(selected.length)
              : t.dashboardPeople,
          background: searchHeaderColour(context),
          actions: selecting
              ? _selectionBar(context)
              : [if (mayTick(_shown)) selectButton(context)],
        ),
        body: CustomScrollView(
          slivers: [
            SearchHeaderSliver(
              controller: _query,
              child: Row(
                children: [
                  Expanded(
                    child: BrowserSearchField(
                      key: const ValueKey('people-search'),
                      controller: _query,
                      hint: t.peopleSearchHint,
                      onChanged: _typed,
                      onSet: _set,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 8, 16, 0),
                    child: OutlinedButton(
                      key: const ValueKey('people-all'),
                      onPressed: _all,
                      child: ActionWords(Icons.expand_more, Text(t.peopleAll)),
                    ),
                  ),
                ],
              ),
            ),
            const SearchHeaderLine(),
            SliverPadding(
              padding: clearOfSystemBars(
                context,
                const EdgeInsets.symmetric(vertical: 8),
              ),
              sliver: SliverList.list(
                children: [
                  _actions(context),
                  const SizedBox(height: 8),
                  if (_shown.isEmpty)
                    BrowserEmpty(
                      text: searching ? t.peopleNothingFound : t.peopleNoneYet,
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
                      // From every Area: no title names one.
                      showPlace: (_) => true,
                      onSchedule: _schedule,
                      compact: true,
                      // A tap opens the Person.
                      onSwitch: _open,
                      selected: selecting ? selected : null,
                      onSelect: setSelected,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The actions for People, outlined buttons that wrap: New Person,
  /// Join two Persons (obf-1281), Import contacts where the phone has
  /// them, Import a vCard file where files can be picked.
  Widget _actions(BuildContext context) {
    final t = context.t;
    Widget action(String key, IconData icon, String label, VoidCallback run) =>
        OutlinedButton.icon(
          key: ValueKey(key),
          onPressed: run,
          icon: besideWords(context, Icon(icon)),
          label: ActionWords(icon, Text(label)),
        );
    // Long work, marked again at its end (UI laws).
    void tracked(Future<void> Function() run) =>
        unawaited(TapMarks.track(context, run()));
    return Spotlight(
      id: 'people-actions',
      child: Padding(
        key: const ValueKey('people-actions'),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            action(
              'people-new',
              Icons.person_add_alt_1_outlined,
              t.peopleNew,
              () => unawaited(_newPerson()),
            ),
            Spotlight(
              id: 'people-join',
              child: action(
                'people-join',
                Icons.join_full_outlined,
                t.peopleJoin,
                () => unawaited(_join()),
              ),
            ),
            if (ContactsScope.of(context).available)
              action(
                'people-import-contacts',
                Icons.contacts_outlined,
                t.importContacts,
                () => tracked(
                  () => importPhoneContacts(context, _store, widget.trail),
                ),
              ),
            if (FileScope.of(context).pickable)
              action(
                'people-import-vcards',
                Icons.contact_page_outlined,
                t.importVcards,
                () => tracked(
                  () => importVcardFile(context, _store, widget.trail),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
