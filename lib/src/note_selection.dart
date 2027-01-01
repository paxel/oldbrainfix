import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'announcements.dart';
import 'axt_export.dart';
import 'axt_nearby_screens.dart';
import 'file_into_screen.dart';
import 'hidden_from_ai_view.dart';
import 'l10n.dart';
import 'merge_into_screen.dart';
import 'note_card.dart';
import 'page_bar.dart';
import 'pictograms.dart';

/// The selection of a phone Note list (#273): "Select" in its bar shows a
/// box on every card this Device may change, as a long press opens the
/// editor and a tap switches the view; the bar then acts on the Notes
/// ticked. Back, or Stop selecting, drops it.
mixin SelectsNotes<T extends StatefulWidget> on State<T> {
  /// The Notes ticked; null while the list does not select.
  Set<String>? _selected;

  /// Whether the list shows its boxes.
  bool get selecting => _selected != null;

  /// The Notes ticked.
  Set<String> get selected => _selected ?? const {};

  void startSelecting() => setState(() => _selected = <String>{});

  void stopSelecting() {
    if (_selected == null) return;
    setState(() => _selected = null);
  }

  /// Ticks [note] or takes it out of the selection.
  void setSelected(Note note, bool on) {
    final selected = _selected;
    if (selected == null) return;
    setState(() => on ? selected.add(note.id) : selected.remove(note.id));
  }

  /// Whether every card of [shown] this Device may change is ticked, and
  /// there is one at all: then Select all reads Select none (obf-1206).
  bool allTicked(Iterable<PlacedNote> shown) {
    final ids = [
      for (final placed in shown)
        if (placed.changes) placed.note.id,
    ];
    return ids.isNotEmpty && ids.every(selected.contains);
  }

  /// Ticks every card of [shown] this Device may change, the cards the
  /// filter and the search show, or none when all of them are ticked
  /// already (obf-1206).
  void selectAll(Iterable<PlacedNote> shown) {
    final selected = _selected;
    if (selected == null) return;
    final all = allTicked(shown);
    setState(() {
      selected.clear();
      if (all) return;
      for (final placed in shown) {
        if (placed.changes) selected.add(placed.note.id);
      }
    });
  }

  /// Keeps ticked only what [shown] still shows and this Device may
  /// change, so nothing unseen is acted on; for the list's reading.
  void keepShown(Iterable<PlacedNote> shown) {
    final selected = _selected;
    if (selected == null) return;
    final kept = {
      for (final placed in shown)
        if (placed.changes) placed.note.id,
    };
    selected.retainWhere(kept.contains);
  }

  /// The ticked Notes of [shown], in its order.
  List<Note> selectedOf(Iterable<PlacedNote> shown) => [
    for (final placed in shown)
      if (placed.changes && selected.contains(placed.note.id)) placed.note,
  ];

  /// [child] under a back that drops the selection before it leaves.
  Widget selectionBack(Widget child) => PopScope(
    canPop: !selecting,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) stopSelecting();
    },
    child: child,
  );

  /// Whether any card of [shown] would get a box: only then the bar
  /// offers Select.
  bool mayTick(Iterable<PlacedNote> shown) =>
      shown.any((placed) => placed.changes);

  /// The bar's "Select", shown while the list does not select.
  BarAction selectButton(BuildContext context) => BarAction(
    key: const ValueKey('selectNotes'),
    icon: Icons.highlight_alt_outlined,
    label: context.t.selectNotes,
    onPressed: startSelecting,
  );

  /// The bar while the list selects: Stop selecting, Select all on the
  /// cards of [shown] (obf-1206), then what the selection offers, each
  /// greyed while nothing is ticked; Move to trash last, or in the Trash
  /// Restore alone. Merge into… is greyed too while not [merges]: a
  /// ticked Note's Kind never merges (obf-1236). The People page passes
  /// [onWriteToPhone] (obf-1280), the ticked Persons into the phone's
  /// contacts.
  List<Widget> selectionActions(
    BuildContext context,
    Iterable<PlacedNote> shown, {
    VoidCallback? onFile,
    VoidCallback? onMerge,
    bool merges = true,
    ValueChanged<Importance>? onImportance,
    VoidCallback? onExportAxt,
    VoidCallback? onSendNearby,
    VoidCallback? onWriteToPhone,
    VoidCallback? onTrash,
    VoidCallback? onRestore,
  }) {
    final t = context.t;
    final any = selected.isNotEmpty;
    return [
      IconButton(
        key: const ValueKey('stopSelecting'),
        tooltip: t.stopSelecting,
        isSelected: true,
        onPressed: stopSelecting,
        icon: ActionIcon(Icon(Icons.highlight_alt_outlined), t.stopSelecting),
        selectedIcon: ActionIcon(Icon(Icons.close), t.stopSelecting),
      ),
      if (allTicked(shown))
        BarAction(
          key: const ValueKey('selection-all'),
          icon: Icons.deselect,
          label: t.selectNone,
          onPressed: () => selectAll(shown),
        )
      else
        BarAction(
          key: const ValueKey('selection-all'),
          icon: Icons.select_all,
          label: t.selectAll,
          spotlight: 'selection-all',
          onPressed: mayTick(shown) ? () => selectAll(shown) : null,
        ),
      if (onFile != null)
        BarAction(
          key: const ValueKey('selection-file'),
          icon: Icons.drive_file_move_outline,
          label: t.fileInto,
          onPressed: any ? onFile : null,
        ),
      if (onMerge != null)
        BarAction(
          key: const ValueKey('selection-merge'),
          icon: Icons.join_full_outlined,
          label: t.mergeInto,
          onPressed: any && merges ? onMerge : null,
        ),
      if (onImportance != null)
        _ImportanceButton(onPicked: any ? onImportance : null),
      if (onExportAxt != null)
        BarAction(
          key: const ValueKey('selection-axt'),
          icon: Icons.file_upload_outlined,
          label: t.exportAsAxt,
          onPressed: any ? onExportAxt : null,
        ),
      if (onSendNearby != null)
        BarAction(
          key: const ValueKey('selection-nearby'),
          icon: Icons.send_to_mobile_outlined,
          label: t.nearbySend,
          // Into ⋮ before the others where the bar is full (obf-1033).
          foldsFirst: true,
          onPressed: any ? onSendNearby : null,
        ),
      if (onWriteToPhone != null)
        BarAction(
          key: const ValueKey('selection-write-to-phone'),
          icon: Icons.install_mobile_outlined,
          label: t.writeToPhone,
          onPressed: any ? onWriteToPhone : null,
        ),
      if (onRestore != null)
        BarAction(
          key: const ValueKey('selection-restore'),
          icon: Icons.restore_from_trash,
          label: t.restore,
          onPressed: any ? onRestore : null,
        ),
      if (onTrash != null)
        BarAction(
          key: const ValueKey('selection-trash'),
          icon: Icons.delete_outline,
          label: t.moveToTrash,
          onPressed: any ? onTrash : null,
        ),
    ];
  }

  /// The bar of a Note list in the lists while it selects: File into…,
  /// Merge into…, Importance, Export as AXT file… (obf-1145), Send to an
  /// app nearby… (obf-1033) and Move to trash on the ticked Notes of
  /// [shown]; [reload] runs after each that changed something.
  List<Widget> noteSelectionActions(
    BuildContext context,
    Notes notes,
    Places places,
    Iterable<PlacedNote> shown,
    VoidCallback reload,
  ) {
    Future<void> then(Future<bool> step) async {
      if (await step && mounted) reload();
    }

    return selectionActions(
      context,
      shown,
      onFile: () => then(fileSelected(notes, places, shown)),
      onMerge: () => then(mergeSelected(notes, places, shown)),
      // A Tally or Session ticked never merges (obf-1236).
      merges: selected.every(notes.kindMerges),
      onImportance: (importance) {
        setSelectedImportance(notes, shown, importance);
        reload();
      },
      onExportAxt: () => exportSelectedAxt(notes.store, shown),
      onSendNearby: () => sendSelectedNearby(notes.store, shown),
      onTrash: () {
        trashSelected(notes, shown);
        reload();
      },
    );
  }

  /// Files the ticked Notes of [shown] into the Area or Topic picked in
  /// File into…, in one batch, and ends the selection; whether they moved.
  Future<bool> fileSelected(
    Notes notes,
    Places places,
    Iterable<PlacedNote> shown,
  ) async {
    final chosen = selectedOf(shown);
    if (chosen.isEmpty) return false;
    final at = {for (final note in chosen) note.place};
    final placeId = await Navigator.of(context).push(
      MaterialPageRoute<String>(
        builder: (_) => FileIntoScreen(
          places: places,
          current: at.length == 1 ? at.first : null,
        ),
      ),
    );
    if (!mounted || placeId == null) return false;
    final store = notes.store;
    final moved = [
      for (final note in chosen)
        if (store.mayChange(note.id)) note.id,
    ];
    // Nothing Hidden from AI goes into a Shared Area (#267): one question
    // for all of them, before any moves.
    final area = store.areaOf(placeId);
    if (area != null && store.isShared(area)) {
      final marks = {
        for (final id in moved) ...store.hiddenFromAiBy(id),
      }.toList()..sort();
      if (!await showToAiFirst(context, store, marks) || !mounted) {
        return false;
      }
    }
    final filed = await unlessHiddenFromAi(context, store, () {
      store.batch(() {
        for (final id in moved) {
          notes.file(id, placeId);
        }
      });
      return true;
    });
    if (!mounted || filed == null) return false;
    stopSelecting();
    return true;
  }

  /// Merges the ticked Notes of [shown] into the Note picked in Merge
  /// into…, in one batch (#273), and ends the selection; whether they
  /// were merged. A ticked Note picked takes the others in. Hidden from
  /// AI and a Shared Area do not meet in a Merge (#267): asked as when
  /// filing, and the selection stays when nothing merged.
  Future<bool> mergeSelected(
    Notes notes,
    Places places,
    Iterable<PlacedNote> shown,
  ) async {
    final chosen = selectedOf(shown);
    if (chosen.isEmpty) return false;
    final intoId = await Navigator.of(context).push(
      MaterialPageRoute<String>(
        builder: (_) => MergeIntoScreen(
          notes: notes,
          places: places,
          // A single Note is not offered to itself; several are offered
          // what each other ticked one may merge into (obf-1236).
          noteId: chosen.length == 1 ? chosen.single.id : null,
          ticked: [for (final note in chosen) note.id],
        ),
      ),
    );
    if (!mounted || intoId == null) return false;
    // A sync while picking may have taken one out of the lists.
    final going = [
      for (final note in chosen)
        if (note.id != intoId)
          if (notes.byId(note.id) case final now?
              when !now.isTrashed &&
                  !now.isMerged &&
                  notes.store.mayChange(now.id))
            now.id,
    ];
    final target = notes.byId(intoId);
    final merges =
        going.isNotEmpty &&
        target != null &&
        !target.isTrashed &&
        !target.isMerged;
    if (!merges) {
      stopSelecting();
      return false;
    }
    final merged = await unlessHiddenFromAi(
      context,
      notes.store,
      () => notes.mergeAll(going, intoId),
    );
    if (!mounted || merged == null) return false;
    stopSelecting();
    return true;
  }

  /// Writes the ticked Notes of [shown], in its order, as an AXT file
  /// and shares it (obf-1145), and ends the selection. A single Note
  /// names the file; several go under the day's name ([axtFileName]).
  void exportSelectedAxt(Store store, Iterable<PlacedNote> shown) {
    final ids = [for (final note in selectedOf(shown)) note.id];
    final title = ids.length == 1 ? axtNoteTitle(store, ids.single) : null;
    unawaited(exportAxt(context, store, ids, title: title));
    stopSelecting();
  }

  /// Sends the ticked Notes of [shown], in its order, to an app nearby
  /// (obf-1033), and ends the selection.
  void sendSelectedNearby(Store store, Iterable<PlacedNote> shown) {
    final ids = [for (final note in selectedOf(shown)) note.id];
    unawaited(sendToNearby(context, store, ids));
    stopSelecting();
  }

  /// Sets the Importance of the ticked Notes of [shown] in one batch and
  /// ends the selection.
  void setSelectedImportance(
    Notes notes,
    Iterable<PlacedNote> shown,
    Importance importance,
  ) {
    final chosen = selectedOf(shown);
    notes.store.batch(() {
      for (final note in chosen) {
        if (note.importance != importance && notes.store.mayChange(note.id)) {
          notes.setImportance(note.id, importance);
        }
      }
    });
    stopSelecting();
  }

  /// Moves the ticked Notes of [shown] to the trash in one batch, each
  /// with its Routines and Reminders, without asking, ends the selection
  /// and offers to undo all of them at once at the top (#268).
  void trashSelected(Notes notes, Iterable<PlacedNote> shown) {
    final store = notes.store;
    final book = Routines(store);
    final going = [
      for (final note in selectedOf(shown))
        if (!note.isTrashed && store.mayChange(note.id)) note.id,
    ];
    stopSelecting();
    if (going.isEmpty) return;
    store.batch(() {
      for (final id in going) {
        book.trashNote(id);
      }
    });
    AnnouncementsScope.of(context)?.offerUndo(context.t.undoNoteTrashed, () {
      // The Trash, a purge or a sync may have got to some first.
      store.batch(() {
        for (final id in going) {
          if (notes.byId(id)?.isTrashed != true) continue;
          if (!store.mayChange(id)) continue;
          book.restoreNote(id);
        }
      });
    });
  }

  /// Brings the ticked Notes of [shown] back from the trash in one batch,
  /// each with the Routines and Reminders that went with it, and ends the
  /// selection.
  void restoreSelected(Notes notes, Iterable<PlacedNote> shown) {
    final store = notes.store;
    final book = Routines(store);
    final chosen = selectedOf(shown);
    store.batch(() {
      for (final note in chosen) {
        if (note.isTrashed && store.mayChange(note.id)) {
          book.restoreNote(note.id);
        }
      }
    });
    stopSelecting();
  }
}

/// Importance for the selection: a menu at the button with the three,
/// whose pick sets it on every ticked Note; greyed while [onPicked] is
/// null. It opens a menu of its own, so it never goes into ⋮.
class _ImportanceButton extends StatelessWidget {
  final ValueChanged<Importance>? onPicked;

  const _ImportanceButton({required this.onPicked});

  Future<void> _open(BuildContext button, ValueChanged<Importance> set) async {
    final t = button.t;
    final box = button.findRenderObject() as RenderBox?;
    final overlay = Overlay.of(button).context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null) return;
    final picked = await showMenu<Importance>(
      context: button,
      position: RelativeRect.fromRect(
        box.localToGlobal(Offset.zero, ancestor: overlay) & box.size,
        Offset.zero & overlay.size,
      ),
      items: [
        // The heading the choices continue: "Importance" "Important".
        PopupMenuItem(enabled: false, child: Text(t.importance)),
        for (final (value, label) in [
          (Importance.important, t.importanceImportant),
          (Importance.normal, t.importanceNormal),
          (Importance.unimportant, t.importanceUnimportant),
        ])
          PopupMenuItem(
            key: ValueKey('selection-importance-${value.name}'),
            value: value,
            child: ActionWords(switch (value) {
              Importance.important => Icons.priority_high,
              Importance.normal => Icons.horizontal_rule,
              Importance.unimportant => Icons.low_priority,
            }, Text(label)),
          ),
      ],
    );
    if (picked != null) set(picked);
  }

  @override
  Widget build(BuildContext context) {
    final set = onPicked;
    return Builder(
      builder: (button) => IconButton(
        key: const ValueKey('selection-importance'),
        tooltip: context.t.importance,
        onPressed: set == null ? null : () => _open(button, set),
        icon: ActionIcon(Icon(Icons.flag_outlined), context.t.importance),
      ),
    );
  }
}
