import 'dates.dart';

import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'announcements.dart';
import 'app_links.dart';
import 'app_lock.dart';
import 'browser.dart';
import 'l10n.dart';
import 'look.dart';
import 'note_card.dart';
import 'page_bar.dart';
import 'pictograms.dart';
import 'system_bars.dart';
import 'tally_view.dart';
import 'text_marks_view.dart';

/// The kind [kind] of a Relation in words (obf-1237), read from the Note
/// that shows it: [outgoing] from the Note holding it to the other, else
/// the other way. A kind from another app reads as its name both ways.
String relationWording(
  AppLocalizations t,
  String kind, {
  required bool outgoing,
}) => switch (kind) {
  RelationKinds.related => t.relationRelated,
  RelationKinds.partOf => outgoing ? t.relationPartOf : t.relationHasPart,
  RelationKinds.about => outgoing ? t.relationAbout : t.relationWrittenAboutIn,
  RelationKinds.met => t.relationMet,
  RelationKinds.follows => outgoing ? t.relationFollows : t.relationFollowedBy,
  // A Person holds a bank account (obf-1363).
  RelationKinds.holds => outgoing ? t.relationHolds : t.relationHeldBy,
  _ => kind,
};

/// The icon of a Relation of [kind] (obf-1237).
IconData relationIcon(String kind) => switch (kind) {
  RelationKinds.partOf => Icons.account_tree_outlined,
  RelationKinds.about => Icons.topic_outlined,
  RelationKinds.met => Icons.people_outline,
  RelationKinds.follows => Icons.arrow_forward,
  RelationKinds.holds => Icons.account_balance_outlined,
  _ => Icons.hub_outlined,
};

/// Relate to… (obf-1237): picks another Note, then asks how the Note
/// [noteId] is related to it and gives it that Relation. Only the way
/// from this Note is offered: it holds what it makes, and the other Note
/// shows it the other way. Whether a Relation was made.
Future<bool> relateNote(
  BuildContext context,
  Notes notes,
  Places places,
  String noteId,
) async {
  final otherId = await Navigator.of(context).push(
    MaterialPageRoute<String>(
      builder: (_) =>
          RelateToScreen(notes: notes, places: places, noteId: noteId),
    ),
  );
  if (otherId == null || !context.mounted) return false;
  final relations = Relations(notes.store);
  final free = _freeKinds(relations, noteId, otherId);
  if (free.isEmpty) return false;
  final picked = await showDialog<(String, String)>(
    context: context,
    builder: (_) => _RelateDialog(kinds: free),
  );
  if (picked == null) return false;
  final (kind, note) = picked;
  // A sync may have changed either Note while the dialog was open.
  if (!_freeKinds(relations, noteId, otherId).contains(kind) ||
      utf8.encode(note).length > RelationKeys.maxNoteBytes) {
    return false;
  }
  relations.relate(noteId, otherId, kind, note: note);
  return true;
}

/// The kinds of [RelationKinds.all] the Note [noteId] may still be
/// given to the Note [otherId]: none where it may not relate them, and
/// none it holds to it already.
List<String> _freeKinds(Relations relations, String noteId, String otherId) {
  if (!relations.mayRelate(noteId, otherId)) return const [];
  final held = {
    for (final r in relations.heldBy(noteId))
      if (r.target == otherId) r.kind,
  };
  return [
    for (final kind in RelationKinds.all)
      if (!held.contains(kind)) kind,
  ];
}

/// Change Relation (obf-1352): the kind and the note of [shown] in the
/// dialog of Relate to…, the kinds worded from the Note that shows it,
/// its own kind chosen, even one another app wrote, and those its holder
/// holds to the same Note already left out; Save changes it at once.
/// Only where this Device may change the Note holding it. Whether it was
/// changed.
Future<bool> editRelation(
  BuildContext context,
  Store store,
  ShownRelation shown,
) async {
  final relations = Relations(store);
  final relation = shown.relation;
  if (!relations.mayEdit(relation.holder)) return false;
  final picked = await showDialog<(String, String)>(
    context: context,
    builder: (_) => _RelateDialog(
      kinds: _editKinds(relations, relation),
      kind: relation.kind,
      note: relation.note,
      outgoing: shown.outgoing,
    ),
  );
  if (picked == null) return false;
  final (kind, note) = picked;
  try {
    relations.edit(relation.holder, relation.id, kind, note: note);
  } on ArgumentError {
    // A sync changed or removed it, or the right, while the dialog was
    // open: it shows as it is now.
    return false;
  }
  return true;
}

/// The kinds [relation] may be given (obf-1352): its own first where the
/// app does not make it, then those of [RelationKinds.all] that are its
/// own or its holder holds to the same Note under no other Relation.
List<String> _editKinds(Relations relations, Relation relation) {
  final taken = {
    for (final r in relations.heldBy(relation.holder))
      if (r.id != relation.id && r.target == relation.target) r.kind,
  };
  return [
    if (!RelationKinds.all.contains(relation.kind)) relation.kind,
    for (final kind in RelationKinds.all)
      if (kind == relation.kind || !taken.contains(kind)) kind,
  ];
}

/// Removes [relation] at once and offers to undo it at the top (#268),
/// which gives its Note the same Relation again.
void removeRelation(BuildContext context, Store store, Relation relation) {
  final relations = Relations(store);
  if (!relations.heldBy(relation.holder).any((r) => r.id == relation.id) ||
      !relations.mayRemove(relation.holder)) {
    return;
  }
  relations.remove(relation.holder, relation.id);
  AnnouncementsScope.of(context)?.offerUndo(context.t.undoRelationRemoved, () {
    // A sync may have made it again, or either Note may be gone.
    if (!RelationKinds.isName(relation.kind) ||
        utf8.encode(relation.note).length > RelationKeys.maxNoteBytes ||
        !relations.mayRelate(relation.holder, relation.target) ||
        relations
            .heldBy(relation.holder)
            .any(
              (r) => r.target == relation.target && r.kind == relation.kind,
            )) {
      return;
    }
    relations.relate(
      relation.holder,
      relation.target,
      relation.kind,
      note: relation.note,
    );
  });
}

/// What a Relation "met" to a Tally says under its row (obf-1244), as
/// "Met with …" links a Person: the day the Tally's first Check field was
/// last ticked and how often this week, month and year, as the Tally
/// shows them, counting the entries its cards count; nothing for any
/// other Relation, or a Tally without a Check field.
List<String> metTallyLines(
  BuildContext context,
  Store store,
  ShownRelation shown,
) {
  if (shown.relation.kind != RelationKinds.met) return const [];
  final tallies = Tallies(store);
  final id = shown.other.id;
  final tally = tallies.byNote(id);
  final field = tally?.counting.where((f) => f.check).firstOrNull;
  if (tally == null || field == null) return const [];
  return tallyCheckLines(
    context.t,
    tally,
    field,
    tallies.entries(id, filter: tallyDefaultFilter(store, id)),
    store.clock(),
    weekStart: weekStartOf(context),
  );
}

/// The Relations of a Note at its end in the editor (obf-1237), but its
/// parts, which show above it (obf-1238), headed "Related" in the weak
/// colour as [LinkedFrom]: each as its kind in words and the other
/// Note's first line, its note under it, and under a "Met" one with a
/// Tally that Tally's last tick and counts ([metTallyLines], obf-1244); a
/// tap opens the other Note. At its end (obf-1352) "Add entry" where the
/// other Note is a Tally in [addsEntry], [onAddEntry]; the pencil, which
/// opens the other Note in its own editor on top of this one; and where
/// its holder is in [removable], which may change it, Change Relation,
/// [onEdit], and the remove button, [onRemove]. Nothing while there are
/// none.
class RelationsPart extends StatelessWidget {
  final Store store;
  final List<ShownRelation> relations;
  final Set<String> removable;
  final ValueChanged<Relation> onRemove;
  final ValueChanged<ShownRelation> onEdit;
  final Set<String> addsEntry;
  final ValueChanged<String> onAddEntry;

  const RelationsPart({
    super.key,
    required this.store,
    required this.relations,
    required this.removable,
    required this.onRemove,
    required this.onEdit,
    required this.addsEntry,
    required this.onAddEntry,
  });

  @override
  Widget build(BuildContext context) {
    if (relations.isEmpty) return const SizedBox.shrink();
    final t = context.t;
    final theme = Theme.of(context);
    final weak = theme.colorScheme.onSurfaceVariant;
    final when = numericDate(Localizations.localeOf(context).toString())
        .add_Hm();
    return Column(
      key: const ValueKey('relations'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Text(
          t.relations,
          style: theme.textTheme.labelLarge?.copyWith(color: weak),
        ),
        for (final shown in relations)
          ListTile(
            key: ValueKey(
              'relation:${shown.relation.holder}:${shown.relation.id}',
            ),
            contentPadding: EdgeInsets.zero,
            leading: Icon(relationIcon(shown.relation.kind), color: weak),
            title: Text(
              t.relationLine(
                relationWording(
                  t,
                  shown.relation.kind,
                  outgoing: shown.outgoing,
                ),
                switch (LinkedFrom.nameOf(shown.other)) {
                  '' => when.format(shown.other.captured.toLocal()),
                  final name => name,
                },
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: switch ([
              if (shown.relation.note.trim() case final note
                  when note.isNotEmpty)
                note,
              ...metTallyLines(context, store, shown),
            ]) {
              [] => null,
              final lines => Text(lines.join('\n')),
            },
            visualDensity: actionTileDensity(context),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (addsEntry.contains(shown.other.id))
                  IconButton(
                    key: ValueKey('relation-add-entry:${shown.relation.id}'),
                    tooltip: t.addTallyEntry,
                    icon: ActionIcon(Icon(Icons.add), t.addTallyEntry),
                    onPressed: () => onAddEntry(shown.other.id),
                  ),
                IconButton(
                  key: ValueKey('relation-open:${shown.relation.id}'),
                  tooltip: t.relationOpenNote,
                  icon: ActionIcon(
                    Icon(Icons.edit_outlined),
                    t.relationOpenNote,
                  ),
                  onPressed: () => followAppLink(
                    context,
                    AppLink(AppLinkKind.note, shown.other.id),
                  ),
                ),
                if (removable.contains(shown.relation.holder)) ...[
                  IconButton(
                    key: ValueKey('relation-edit:${shown.relation.id}'),
                    tooltip: t.editRelation,
                    icon: ActionIcon(Icon(Icons.tune), t.editRelation),
                    onPressed: () => onEdit(shown),
                  ),
                  IconButton(
                    key: ValueKey('relation-remove:${shown.relation.id}'),
                    tooltip: t.removeRelation,
                    icon: ActionIcon(Icon(Icons.close), t.removeRelation),
                    onPressed: () => onRemove(shown.relation),
                  ),
                ],
              ],
            ),
            onTap: () => followAppLink(
              context,
              AppLink(AppLinkKind.note, shown.other.id),
            ),
          ),
      ],
    );
  }
}

/// Picks the Note to relate the Note [noteId] to (obf-1237): every other
/// Note it may still be given a Relation to as a card, newest first, but
/// those of closed locked Areas, with a search field over them, as Merge
/// into… lists them. Pops with the picked Note's id.
class RelateToScreen extends StatefulWidget {
  final Notes notes;
  final Places places;
  final String noteId;

  const RelateToScreen({
    super.key,
    required this.notes,
    required this.places,
    required this.noteId,
  });

  @override
  State<RelateToScreen> createState() => _RelateToScreenState();
}

class _RelateToScreenState extends State<RelateToScreen>
    with SearchesAfterPause {
  final _query = TextEditingController();

  /// The text [_shown] was searched for; the field's own may be newer.
  String _searched = '';
  late List<PlacedNote> _shown = _load();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  /// The Notes to relate to: not this one, nor those of closed locked
  /// Areas, only those it may still be given a Relation to.
  List<PlacedNote> _load() {
    final lock = LockScope.of(context);
    final store = widget.notes.store;
    final relations = Relations(store);
    _searched = _query.text;
    return [
      for (final placed in placeNotesShown(widget.places, [
        for (final note in Search(store).notes(_searched))
          if (note.id != widget.noteId) note,
      ], lock))
        if (_freeKinds(relations, widget.noteId, placed.note.id).isNotEmpty)
          placed,
    ];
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
        title: t.relateTo,
        background: searchHeaderColour(context),
      ),
      body: Column(
        children: [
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
                            : t.noNoteToRelateTo,
                      ),
                    ]
                  : [
                      for (final placed in _shown)
                        TagSearchScope(
                          onSearch: null,
                          child: NoteCard(
                            note: placed.note,
                            when: when,
                            area: placed.area,
                            topic: placed.topic,
                            author: placed.author,
                            showPlace: true,
                            onTap: () =>
                                Navigator.of(context).pop(placed.note.id),
                          ),
                        ),
                    ],
            ),
          ),
        ],
      ),
    );
  }
}

/// How is it related? (obf-1237): the [kinds] still free as radio
/// buttons, each worded from this Note to the one picked, the first one
/// chosen, and the Relation's note, which may stay empty. Pops with the
/// kind and the note; Cancel pops with nothing. Given the [kind] of a
/// Relation there is, it is Change Relation (obf-1352): that kind
/// chosen, the kinds worded from the Note showing it, [outgoing] where
/// it holds it, its [note] in the field, and Save.
class _RelateDialog extends StatefulWidget {
  final List<String> kinds;
  final String? kind;
  final String note;
  final bool outgoing;

  const _RelateDialog({
    required this.kinds,
    this.kind,
    this.note = '',
    this.outgoing = true,
  });

  @override
  State<_RelateDialog> createState() => _RelateDialogState();
}

class _RelateDialogState extends State<_RelateDialog> {
  late final _note = TextEditingController(text: widget.note);
  late String _kind = widget.kind ?? widget.kinds.first;
  late var _tooLong =
      utf8.encode(widget.note).length > RelationKeys.maxNoteBytes;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _typed(String text) {
    final tooLong = utf8.encode(text).length > RelationKeys.maxNoteBytes;
    if (tooLong != _tooLong) setState(() => _tooLong = tooLong);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AlertDialog(
      title: Text(widget.kind == null ? t.relateHow : t.editRelation),
      scrollable: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          RadioColumn<String>(
            value: _kind,
            onChanged: (kind) => setState(() => _kind = kind),
            options: [
              for (final kind in widget.kinds)
                RadioOption(
                  key: ValueKey('relate-kind-$kind'),
                  value: kind,
                  title: Text(
                    relationWording(t, kind, outgoing: widget.outgoing),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('relate-note'),
            controller: _note,
            minLines: 1,
            maxLines: 4,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            onChanged: _typed,
            decoration: InputDecoration(
              hintText: t.relationNoteHint,
              errorText: _tooLong ? t.relationNoteTooLong : null,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: ActionWords(Icons.close, Text(t.cancel)),
        ),
        TextButton(
          key: const ValueKey('relate-confirm'),
          onPressed: _tooLong
              ? null
              : () => Navigator.of(context).pop((_kind, _note.text.trim())),
          child: ActionWords(
            widget.kind == null ? Icons.hub_outlined : Icons.save_outlined,
            Text(widget.kind == null ? t.relate : t.save),
          ),
        ),
      ],
    );
  }
}
