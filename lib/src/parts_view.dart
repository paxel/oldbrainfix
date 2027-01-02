import 'dates.dart';

import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'app_links.dart';
import 'browser.dart';
import 'checklist_view.dart';
import 'l10n.dart';
import 'look.dart';
import 'note_card.dart';
import 'pictograms.dart';
import 'routine_editor_screen.dart' show deviceWallClock;
import 'shopping_list_view.dart';
import 'spotlight.dart';
import 'tally_view.dart';
import 'text_marks_view.dart';

/// The parts of a Note below it in its editor as one document (obf-1238,
/// ADR 0073), in their order: each under a tear line as a Section, in no
/// box of its own, its first line opening it in its own editor, its text
/// as it reads and its kind's own buttons, a Checklist's or Shopping
/// List's Lines to tick, a Tally's entries and charts; never edited here.
/// Where [orders], each has a drag handle and a screen reader's Move up,
/// Move down, Move to the start and Move to the end; [onOrder] gets the
/// ids of the parts in their new order. A part whose id is in
/// [removable] has a remove button, [onRemove], which takes it out of
/// the document. Nothing while there are none.
class PartsPart extends StatelessWidget {
  final Notes notes;
  final List<ShownRelation> parts;
  final bool orders;
  final Set<String> removable;
  final ValueChanged<List<String>> onOrder;
  final ValueChanged<Relation> onRemove;

  const PartsPart({
    super.key,
    required this.notes,
    required this.parts,
    required this.orders,
    required this.removable,
    required this.onOrder,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    if (parts.isEmpty) return const SizedBox.shrink();
    // A handle only where there is somewhere to move to.
    final moves = orders && parts.length > 1;
    final rows = [
      for (final (i, shown) in parts.indexed)
        _Part(
          key: ValueKey('part:${shown.other.id}'),
          notes: notes,
          part: shown.other,
          index: moves ? i : null,
          first: i == 0,
          onRemove: removable.contains(shown.relation.holder)
              ? () => onRemove(shown.relation)
              : null,
        ),
    ];
    return Padding(
      key: const ValueKey('parts'),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: moves
          ? Material(
              type: MaterialType.transparency,
              child: ReorderableListView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                buildDefaultDragHandles: false,
                onReorderItem: (from, to) {
                  final order = [for (final shown in parts) shown.other.id];
                  final id = order.removeAt(from);
                  order.insert(to, id);
                  onOrder(order);
                },
                children: rows,
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: rows,
            ),
    );
  }
}

/// One part of a document: its tear line, its first line or name that
/// opens it, its text after that as it reads, and its kind's content.
/// Read again as the log changes, so a tick or a sync shows at once.
class _Part extends StatefulWidget {
  final Notes notes;
  final Note part;

  /// Its place among the parts, for its drag handle; no handle when null.
  final int? index;

  /// Whether it is the first part, which carries the tip.
  final bool first;

  final VoidCallback? onRemove;

  const _Part({
    super.key,
    required this.notes,
    required this.part,
    required this.index,
    required this.first,
    required this.onRemove,
  });

  @override
  State<_Part> createState() => _PartState();
}

class _PartState extends State<_Part> with ReloadsOnLogChange {
  late final _lists = Checklists(widget.notes.store);
  late final _shopping = ShoppingLists(widget.notes.store);
  late Note _note;
  NoteKind _kind = NoteKind.plain;
  BoxTicking? _ticking;

  /// Its Checklist or Shopping List as read with the log, not while
  /// building.
  Checklist? _checklist;
  ShoppingList? _list;

  @override
  Store get log => widget.notes.store;

  @override
  void reloadLog() => setState(_load);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_Part old) {
    super.didUpdateWidget(old);
    if (old.part != widget.part) _load();
  }

  void _load() {
    final store = widget.notes.store;
    final note = _note = widget.notes.byId(widget.part.id) ?? widget.part;
    _kind = NoteKinds(store).of(note.id);
    _checklist = _kind == NoteKind.checklist
        ? _lists.shownNow(note.id, deviceWallClock)
        : null;
    _list = _kind == NoteKind.shoppingList
        ? _shopping.byNote(note.id, deviceWallClock)
        : null;
    // Its boxes tick as on its card (ADR 0035).
    _ticking = BoxTicking(
      notes: widget.notes,
      entity: note.id,
      ticks: {for (final box in note.boxes) box.id: ?box.last},
      mayTick: !note.isTrashed && store.mayWriteIn(note.id),
      showTicks: showsTicks(store, note.id),
      changed: () {
        if (mounted) setState(_load);
      },
    );
  }

  void _open() =>
      followAppLink(context, AppLink(AppLinkKind.note, widget.part.id));

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final note = _note;
    final id = note.id;
    final text = note.shownText;
    final named = _kind != NoteKind.plain;
    // A Note of a kind by its name, a Plain Note by its first line with
    // words; the rest of its text after it.
    final (start, end) = named
        ? (0, NoteKinds.name(text).length)
        : NoteCard.firstLine(
            text,
            formatted: note.textFormat == TextFormats.markdown,
          );
    var rest = named ? text.length - NoteKinds.description(text).length : end;
    // Not the line break after the first line: the text reads on under it.
    while (rest < text.length && (text[rest] == '\n' || text[rest] == '\r')) {
      rest++;
    }
    final when = numericDate(Localizations.localeOf(context).toString())
        .add_Hm();
    Widget words({required int start, int? end, TextStyle? style}) =>
        MarkedText(
          text,
          format: note.textFormat,
          start: start,
          end: end,
          style: style,
          boxes: note.boxes,
          source: note.text,
          ticking: _ticking,
          language: note.codeLanguage,
          rows: MarkedText.cardRows,
          photos: note.photos,
        );
    final title = text.substring(start, end).trim().isNotEmpty
        ? words(start: start, end: end, style: theme.textTheme.titleMedium)
        : Text(
            untitledList(t, _kind) ?? when.format(note.captured.toLocal()),
            style: theme.textTheme.titleMedium,
          );
    final index = widget.index;
    final onRemove = widget.onRemove;
    Widget head = Row(
      children: [
        Expanded(
          child: InkWell(
            key: ValueKey('part-open:$id'),
            onTap: _open,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: title,
            ),
          ),
        ),
        if (onRemove != null)
          IconButton(
            key: ValueKey('part-remove:$id'),
            tooltip: t.partTakeOut,
            icon: ActionIcon(Icon(Icons.link_off), t.partTakeOut),
            onPressed: onRemove,
          ),
        // A screen reader moves it by the part's own actions, so the
        // handle says nothing (obf-1089).
        if (index != null)
          ReorderableDragStartListener(
            key: ValueKey('part-move:$id'),
            index: index,
            child: const SizedBox(
              width: 48,
              height: 48,
              child: Icon(Icons.drag_handle),
            ),
          ),
      ],
    );
    if (widget.first) {
      head = Spotlight(id: 'editor-parts', on: index != null, child: head);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TearLine(key: ValueKey('part-tear:$id')),
        head,
        if (text.substring(rest).trim().isNotEmpty)
          words(
            start: rest,
            style: named
                ? theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  )
                : theme.textTheme.bodyLarge,
          ),
        // Its kind's content, ticked and counted in place.
        if (_kind == NoteKind.checklist)
          CardChecklist(
            key: ValueKey('part-checklist:$id'),
            noteId: id,
            checklist: (read: () => _checklist, lists: _lists),
            full: true,
          ),
        if (_kind == NoteKind.shoppingList)
          CardShoppingList(
            key: ValueKey('part-shopping:$id'),
            noteId: id,
            shopping: (read: () => _list, lists: _shopping),
            full: true,
          ),
        if (_kind == NoteKind.tally)
          EditorTally(
            key: ValueKey('part-tally:$id'),
            notes: widget.notes,
            noteId: id,
          ),
      ],
    );
  }
}
