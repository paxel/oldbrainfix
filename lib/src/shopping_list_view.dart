import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'browser.dart';
import 'checklist_view.dart';
import 'l10n.dart';
import 'line_editing.dart';
import 'look.dart';
import 'routine_editor_screen.dart';
import 'run_over.dart';
import 'setting_badges.dart';
import 'tick_saves.dart';

/// What a Note's card knows of its Shopping List (#122): [read] gives it
/// as it shows now, or null for a Note that is none, read when the card
/// is, never while building; [lists] checks its Lines.
typedef NoteShoppingList = ({
  ShoppingList? Function() read,
  ShoppingLists lists,
});

/// Calls [onDay] at the start of the next day by the Device's wall clock
/// while [due] says something changes then, such as a struck Line that
/// comes back: nothing is written when one does (ADR 0030).
mixin _ReadsAtDayStart<T extends StatefulWidget> on State<T> {
  Timer? _dayTimer;

  Store get dayStore;

  void onDay();

  void watchDay(bool due) {
    _dayTimer?.cancel();
    _dayTimer = null;
    if (!due) return;
    final wall = deviceWallClock(dayStore.clock().toUtc());
    final next = DateTime(wall.year, wall.month, wall.day + 1);
    _dayTimer = Timer(next.difference(wall) + const Duration(seconds: 1), () {
      // Not in a run a Restart ended: its store is closed (obf-1059).
      if (mounted && !runOver(dayStore)) onDay();
    });
  }

  @override
  void dispose() {
    _dayTimer?.cancel();
    super.dispose();
  }
}

/// The setting of this Device that keeps the struck Lines of the Shopping
/// List [noteId] unfolded on its card (#189); nothing kept means folded.
String struckShownSetting(String noteId) => 'shoppingStruckShown:$noteId';

/// A Shopping List on a Note's card (#122): on a [full] card the open
/// Lines with their checkboxes, then the struck ones folded under how many
/// they are, a tap showing them, the soonest back first, each with when
/// it comes back beside it (#189, #328),
/// checkable where this Device may; else how many are open. Nothing for a Note that is none. It reads the list whenever
/// the card is built anew, after a check and when a new day begins.
class CardShoppingList extends StatefulWidget {
  final String noteId;
  final NoteShoppingList shopping;
  final bool full;

  const CardShoppingList({
    super.key,
    required this.noteId,
    required this.shopping,
    required this.full,
  });

  @override
  State<CardShoppingList> createState() => _CardShoppingListState();
}

class _CardShoppingListState extends State<CardShoppingList>
    with _ReadsAtDayStart, TicksAtOnce {
  ShoppingList? _list;
  var _checks = false;

  /// Whether the struck Lines show, unfolded by a tap (#189), kept per
  /// Note in a setting of this Device; folded by default.
  var _struckShown = false;

  String get _struckSetting => struckShownSetting(widget.noteId);

  void _toggleStruck() {
    final store = widget.shopping.lists.store;
    setState(() => _struckShown = !_struckShown);
    _struckShown
        ? store.setLocalSetting(_struckSetting, 'true')
        : store.removeLocalSetting(_struckSetting);
  }

  @override
  Store get dayStore => widget.shopping.lists.store;

  @override
  void initState() {
    super.initState();
    _struckShown =
        widget.shopping.lists.store.localSetting(_struckSetting) == 'true';
    _show(widget.shopping.read());
  }

  @override
  void didUpdateWidget(CardShoppingList old) {
    super.didUpdateWidget(old);
    // A check changes a Line, not the Note, so this reads every time.
    _show(widget.shopping.read());
  }

  /// Reads anew, not from the list of cards, which still holds the old.
  @override
  void onDay() => setState(_readOwn);

  void _readOwn() =>
      _show(widget.shopping.lists.byNote(widget.noteId, deviceWallClock));

  void _show(ShoppingList? list) {
    _list = list;
    _checks = list != null && widget.shopping.lists.mayCheck(list.noteId);
    watchDay(list != null && list.struckCount > 0);
  }

  /// Ticks the Line [id] at once and saves it after the frame (#338).
  void _check(String id, bool checked) {
    final lists = widget.shopping.lists;
    tickAtOnce(lineTickKey(id, null), checked, () {
      checked
          ? lists.check(id, deviceWallClock)
          : lists.uncheck(id, deviceWallClock);
      if (mounted) setState(_readOwn);
    });
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    if (list == null) return const SizedBox.shrink();
    if (!widget.full) {
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          context.t.shoppingOpenCount(list.openCount),
          key: const ValueKey('shopping-count'),
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      );
    }
    final lines = _shown(context, list);
    final struck = [
      for (final line in lines)
        if (line.checked) line,
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        key: const ValueKey('shopping-card'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ChecklistLines(
            lines: [
              for (final line in lines)
                if (!line.checked) line,
            ],
            onCheck: _checks ? _check : null,
          ),
          // The struck ones folded under the open ones (#189), the fold a
          // text button in the accent with its chevron (obf-1110).
          if (struck.isNotEmpty) ...[
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Semantics(
                expanded: _struckShown,
                child: TextButton.icon(
                  key: const ValueKey('shopping-struck'),
                  onPressed: _toggleStruck,
                  icon: Icon(
                    _struckShown ? Icons.expand_less : Icons.expand_more,
                  ),
                  label: Text(context.t.shoppingStruckCount(struck.length)),
                ),
              ),
            ),
            if (_struckShown)
              ChecklistLines(
                key: const ValueKey('shopping-card-struck'),
                lines: struck,
                onCheck: _checks ? _check : null,
              ),
          ],
        ],
      ),
    );
  }
}

/// The Lines of [list] as they are drawn: open ones first, struck ones
/// at the end, the soonest back first, each with when it comes back
/// beside it ("in 3 days", #328).
List<ShownLine> _shown(BuildContext context, ShoppingList list) {
  final t = context.t;
  return [for (final line in list.lines) _shownLine(t, line)];
}

/// [line] as it is drawn, a struck one with when it comes back.
ShownLine _shownLine(AppLocalizations t, ShoppingLine line) => (
  id: line.id,
  text: line.text,
  inGroup: false,
  checked: line.struck,
  below: null,
  beside: switch (line.backIn) {
    final back? when line.struck => backInWords(t, back),
    _ => null,
  },
);

/// How far off a struck Line's day back is, in words (#328): "tomorrow",
/// "in 3 days", "in 3 weeks", "in 2 months", "in 1 year".
String backInWords(AppLocalizations t, BackIn back) => switch (back.unit) {
  ReappearUnit.day => t.shoppingBackDays(back.count),
  ReappearUnit.week => t.shoppingBackWeeks(back.count),
  ReappearUnit.month => t.shoppingBackMonths(back.count),
  ReappearUnit.year => t.shoppingBackYears(back.count),
};

/// A reappear time in words: "Manual" (obf-1357), "Once", "3 months"
/// (#195).
String reappearWords(AppLocalizations t, Reappear reappear) =>
    switch (reappear.unit) {
      null => reappear.isOnce ? t.shoppingOnce : t.shoppingReappearManual,
      ReappearUnit.day => t.shoppingDays(reappear.count),
      ReappearUnit.week => t.shoppingWeeks(reappear.count),
      ReappearUnit.month => t.shoppingMonths(reappear.count),
      ReappearUnit.year => t.shoppingYears(reappear.count),
    };

/// A reappear time as its badge shows it, short text (#192, #195): "—"
/// for none, "Once", "4w", "3m".
String reappearShort(AppLocalizations t, Reappear reappear) =>
    switch (reappear.unit) {
      null => reappear.isOnce ? t.shoppingOnce : '—',
      ReappearUnit.day => t.shoppingShortDays(reappear.count),
      ReappearUnit.week => t.shoppingShortWeeks(reappear.count),
      ReappearUnit.month => t.shoppingShortMonths(reappear.count),
      ReappearUnit.year => t.shoppingShortYears(reappear.count),
    };

/// The icon of a Line's reappear time, on its badge and its dialog.
const reappearIcon = Icons.autorenew;

/// The badge at the end of a Shopping List's Line (#195): its reappear
/// time as short text, read as "Reappear time: 4 weeks". With [onTap] it
/// opens the reappear time dialog; without it only shows the time.
Widget reappearBadge(
  AppLocalizations t,
  String lineId,
  Reappear reappear, {
  VoidCallback? onTap,
}) => Padding(
  padding: const EdgeInsetsDirectional.only(start: 4),
  child: SettingBadge(
    key: ValueKey('shopping-reappear-$lineId'),
    setting: t.shoppingReappear,
    value: reappearShort(t, reappear),
    valueWords: reappearWords(t, reappear),
    icon: reappearIcon,
    onTap: onTap == null ? null : (_) => onTap(),
  ),
);

/// The choices of the reappear time dialog.
enum _Kind { none, once, after }

/// The reappear time dialog of a Line whose time is [current] (#195): Manual,
/// Once or After as radio buttons, After with its number from 1 to 99 and
/// Day, Week, Month or Year under it. Each change goes to [pick] at once;
/// Close closes it. Titled [setting], a Line's "Reappear time" unless
/// given, as the Shopping List's "Reappear time for new Lines" gives it
/// (obf-1358).
class ReappearDialog extends StatefulWidget {
  final Reappear current;
  final ValueChanged<Reappear> pick;
  final String? setting;

  const ReappearDialog({
    super.key,
    required this.current,
    required this.pick,
    this.setting,
  });

  @override
  State<ReappearDialog> createState() => _ReappearDialogState();
}

class _ReappearDialogState extends State<ReappearDialog> {
  late var _kind = switch (widget.current) {
    final r when r.isOnce => _Kind.once,
    final r when r.isUnset => _Kind.none,
    _ => _Kind.after,
  };
  late var _count = widget.current.unit == null ? 1 : widget.current.count;
  late var _unit = widget.current.unit ?? ReappearUnit.week;

  Reappear get _picked => switch (_kind) {
    _Kind.none => Reappear.unset,
    _Kind.once => Reappear.once,
    _Kind.after => Reappear.after(_count, _unit),
  };

  void _change(void Function() change) {
    setState(change);
    widget.pick(_picked);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return BadgeDialog(
      setting: widget.setting ?? t.shoppingReappear,
      icon: reappearIcon,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ChoiceChips<_Kind>(
            key: const ValueKey('reappear-kind'),
            value: _kind,
            // After starts at a week, as on the desktop.
            onChanged: (kind) => _change(() {
              _kind = kind;
              _count = 1;
              _unit = ReappearUnit.week;
            }),
            options: [
              RadioOption(
                key: const ValueKey('reappear-none'),
                value: _Kind.none,
                title: Text(t.shoppingReappearManual),
              ),
              RadioOption(
                key: const ValueKey('reappear-once'),
                value: _Kind.once,
                title: Text(t.shoppingOnce),
              ),
              RadioOption(
                key: const ValueKey('reappear-after'),
                value: _Kind.after,
                title: Text(t.shoppingReappearAfter),
              ),
            ],
          ),
          if (_kind == _Kind.after) ...[
            CountStepper(
              key: const ValueKey('reappear-count'),
              value: _count,
              max: Reappear.maxCount,
              onChanged: (n) => _change(() => _count = n),
            ),
            ChoiceChips<ReappearUnit>(
              key: const ValueKey('reappear-unit'),
              value: _unit,
              onChanged: (unit) => _change(() => _unit = unit),
              options: [
                for (final unit in ReappearUnit.values)
                  RadioOption(
                    key: ValueKey('reappear-unit-${unit.letter}'),
                    value: unit,
                    title: Text(switch (unit) {
                      ReappearUnit.day => t.unitDays(_count),
                      ReappearUnit.week => t.unitWeeks(_count),
                      ReappearUnit.month => t.unitMonths(_count),
                      ReappearUnit.year => t.unitYears(_count),
                    }),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// What the menu of a Shopping List's Line does.
enum _ShopStep { up, down, delete }

/// The Shopping List part of a Note's editor (#122), nothing while the
/// Note is none: its Lines with their boxes, typed in place as one block
/// of text as a Checklist's are (#141, #184, [TypedRows]); a new list
/// starts with one empty Line. A Line stays where it was typed, also the
/// next time; one checked while the editor is open stays in its row until
/// the list is read anew, then it shows below the open ones. A name the
/// list has already brings its Line back instead. Each Line ends in the
/// badge of its reappear time (#195), whose tap opens its dialog where
/// this Device may change the Line; ⋮ of such a Line has Delete, and of
/// an open one Move up and Move down among the open Lines as they show,
/// which moves its row there too (#283). "Back to
/// a plain Note" is in the editor's
/// kind badge (#160). What is typed is stored as the cursor leaves a Line
/// and whenever [typed] says so; a Line left empty goes as the editor is
/// left. It follows the log as it changes and reads again when a new day
/// begins.
class ShoppingSection extends StatefulWidget {
  final Notes notes;
  final String noteId;

  /// Tells it when the editor saves and when it is left.
  final TypedLines? typed;

  /// Whether the cursor starts in a new empty Line after the open ones:
  /// the one of a new list (#161), or one opened from its group on the
  /// Agenda (#276).
  final bool startLine;

  /// The Lines ticked while "Select Lines" is on (obf-1359), null while
  /// it is off: each Line this Device may change has a box in place of
  /// its badge, and a bar over the Lines sets the reappear time of the
  /// ticked ones or cancels. The section sets it null when it ends.
  final ValueNotifier<Set<String>?>? selecting;

  const ShoppingSection({
    super.key,
    required this.notes,
    required this.noteId,
    this.typed,
    this.startLine = false,
    this.selecting,
  });

  @override
  State<ShoppingSection> createState() => _ShoppingSectionState();
}

class _ShoppingSectionState extends State<ShoppingSection>
    with
        ReloadsOnLogChange,
        _ReadsAtDayStart,
        TypedRows,
        AutomaticKeepAliveClientMixin,
        TicksAtOnce {
  late final _lists = ShoppingLists(widget.notes.store);
  late final _twoRows = widget.notes.store.twoRowEditorOn;
  ShoppingList? _list;
  var _checks = false;
  Set<String> _editable = const {};
  List<DeletedLine> _removed = const [];

  @override
  Store get log => widget.notes.store;

  @override
  Store get dayStore => widget.notes.store;

  @override
  void reloadLog() => setState(_load);

  @override
  void onDay() => setState(_load);

  /// Kept while scrolled away, so nothing typed goes with it.
  @override
  bool get wantKeepAlive => true;

  void _selectionChanged() => setState(() {});

  @override
  void initState() {
    super.initState();
    _load();
    widget.selecting?.addListener(_selectionChanged);
    widget.typed?.listen(keepTyped);
    if (widget.startLine) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // Before the struck Lines.
        if (mounted) startRowAt(rows.lastIndexWhere(placesAmong) + 1);
      });
    }
  }

  @override
  void didUpdateWidget(ShoppingSection old) {
    super.didUpdateWidget(old);
    if (old.typed != widget.typed) {
      old.typed?.forget(keepTyped);
      widget.typed?.listen(keepTyped);
    }
    if (old.selecting != widget.selecting) {
      old.selecting?.removeListener(_selectionChanged);
      widget.selecting?.addListener(_selectionChanged);
    }
  }

  @override
  void dispose() {
    widget.selecting?.removeListener(_selectionChanged);
    widget.typed?.forget(keepTyped);
    super.dispose();
  }

  /// Whether the list was read once, to tell a list made in the editor.
  var _read = false;

  /// The reappear time the list's new Lines get (obf-1358).
  var _newReappear = Reappear.once;

  void _load() {
    final made = _read && _list == null;
    _read = true;
    final list = _list = _lists.byNote(widget.noteId, deviceWallClock);
    _checks = list != null && _lists.mayCheck(widget.noteId);
    _newReappear = list == null
        ? Reappear.once
        : _lists.newReappear(widget.noteId);
    _editable = {
      for (final line in list?.lines ?? const <ShoppingLine>[])
        if (_lists.mayEdit(line.id)) line.id,
    };
    _removed = _lists.deletedLines(widget.noteId);
    rows = rowsInPlace(switch (list) {
      final list? => [
        for (final line in list.lines)
          (id: line.id, text: line.text, inGroup: false),
      ],
      null => null,
    });
    // Made a Shopping List in the editor: the cursor in its first Line.
    if (made && list != null && list.lines.isEmpty && rows.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) focusEmptyRow();
      });
    }
    watchDay(list != null && list.struckCount > 0);
  }

  @override
  Store get linesLog => widget.notes.store;

  /// Whether the Note is a Shopping List out of the trash, to write to.
  @override
  bool get linesWritable =>
      !(widget.notes.byId(widget.noteId)?.isTrashed ?? true) &&
      _lists.isShoppingList(widget.noteId);

  @override
  bool get mayAddLine => _checks;

  @override
  bool mayEditLine(String id) => _lists.mayEdit(id);

  @override
  bool showsLine(String id) =>
      _lists.byNote(widget.noteId, deviceWallClock)?.line(id) != null;

  /// A Line checked while the editor is open keeps its row, but the list
  /// places a new one among the open Lines.
  @override
  bool placesAmong(TypedLine row) => switch (row.id) {
    final id? => !(_list?.line(id)?.struck ?? false),
    null => false,
  };

  /// Where it was typed among the open Lines; a name it has already
  /// brings that Line back.
  @override
  void checkPasted(String id) {
    _lists.check(id, deviceWallClock);
    recordLines(
      undo: () => _checkAgain(id, false),
      redo: () => _checkAgain(id, true),
    );
  }

  @override
  String addLine(String text, {required int at, required bool inGroup}) {
    final shown = _lists.byNote(widget.noteId, deviceWallClock);
    final id = _lists.add(widget.noteId, text, deviceWallClock, at: at);
    switch (shown?.line(id)) {
      // A gone one back, checked on an earlier day: struck again.
      case null when _wasChecked(id):
        recordLines(
          undo: () => _checkAgain(id, true),
          redo: () => _checkAgain(id, false),
        );
      // A new Line.
      case null:
        recordLines(
          undo: () => _deleteAgain(id),
          redo: () => _restoreAgain(id),
        );
      // A struck one back on the list.
      case final line when line.struck:
        recordLines(
          undo: () => _checkAgain(id, true),
          redo: () => _checkAgain(id, false),
        );
      // An open one of that name: nothing changed.
      case _:
    }
    return id;
  }

  @override
  void renameLine(String id, String text) {
    final before = _lists.byNote(widget.noteId, deviceWallClock)?.line(id);
    _lists.rename(id, text);
    if (before == null || before.text == text) return;
    final was = before.text;
    recordLines(
      undo: () => _renameAgain(id, was),
      redo: () => _renameAgain(id, text),
    );
  }

  /// Into the trash, as a Checklist's Line goes (ADR 0030).
  @override
  void deleteLine(String id) {
    _lists.delete(id);
    recordLines(undo: () => _restoreAgain(id), redo: () => _deleteAgain(id));
  }

  /// Whether the Line [id] was ever checked: a Line gone from the list,
  /// not a new one.
  bool _wasChecked(String id) => widget.notes.store
      .history(id)
      .any((e) => e.field == ChecklistKeys.checked && e.value != null);

  /// Whether the Line [id] shows on the list and this Device may change
  /// it: what Undo and Redo change (obf-1051).
  bool _changeable(String id) =>
      linesWritable && showsLine(id) && _lists.mayEdit(id);

  /// Ends "Select Lines" (obf-1359).
  void _endSelecting() => widget.selecting?.value = null;

  /// Ticks or unticks the Line [id] while "Select Lines" is on.
  void _select(String id, bool on) {
    final selecting = widget.selecting;
    final now = selecting?.value;
    if (selecting == null || now == null) return;
    selecting.value = on ? {...now, id} : ({...now}..remove(id));
  }

  /// The reappear time dialog of the Lines ticked (obf-1359): it starts
  /// at the time of the first of them as they show, each pick goes to
  /// all of them at once, and Close ends the selection. Undo gives each
  /// back the time it had.
  Future<void> _reappearSelected() async {
    final ticked = widget.selecting?.value ?? const <String>{};
    final list = _lists.byNote(widget.noteId, deviceWallClock);
    final lines = [
      for (final line in list?.lines ?? const <ShoppingLine>[])
        if (ticked.contains(line.id) && _changeable(line.id)) line,
    ];
    if (lines.isEmpty) return;
    final ids = [for (final line in lines) line.id];
    final before = {for (final line in lines) line.id: line.reappear};
    Reappear? last;
    await showDialog<void>(
      context: context,
      builder: (_) => ReappearDialog(
        current: lines.first.reappear,
        pick: (picked) {
          // A sync while the dialog was open may have taken it away.
          if (!mounted || !linesWritable) return;
          _lists.setReappearOf(ids, picked);
          last = picked;
        },
      ),
    );
    if (!mounted) return;
    _endSelecting();
    final after = last;
    if (after == null) return;
    recordLines(
      undo: () {
        for (final MapEntry(key: id, value: time) in before.entries) {
          if (_changeable(id)) _lists.setReappear(id, time);
        }
      },
      redo: () => _lists.setReappearOf([
        for (final id in ids)
          if (_changeable(id)) id,
      ], after),
    );
  }

  /// The bar over the Lines while "Select Lines" is on (obf-1359): the
  /// reappear time of the ticked Lines, and Cancel.
  Widget _selectBar(AppLocalizations t, Set<String> ticked) => Padding(
    key: const ValueKey('shopping-select-bar'),
    padding: const EdgeInsets.only(bottom: 8),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilledButton.tonalIcon(
          key: const ValueKey('shopping-select-reappear'),
          onPressed: ticked.isEmpty
              ? null
              : () => unawaited(_reappearSelected()),
          icon: const Icon(reappearIcon),
          label: Text(t.shoppingReappear),
        ),
        TextButton(
          key: const ValueKey('shopping-select-cancel'),
          onPressed: _endSelecting,
          child: Text(t.cancel),
        ),
      ],
    ),
  );

  /// The box of the Line [line] while "Select Lines" is on (obf-1359).
  Widget _selectBox(AppLocalizations t, ShoppingLine line, bool on) =>
      Semantics(
        label: t.shoppingSelectLine(line.text),
        child: Checkbox(
          key: ValueKey('shopping-select-${line.id}'),
          value: on,
          onChanged: (ticked) => _select(line.id, ticked ?? false),
        ),
      );

  void _deleteAgain(String id) {
    if (_changeable(id)) _lists.delete(id);
  }

  void _restoreAgain(String id) {
    if (!linesWritable || !_lists.mayEdit(id)) return;
    if (!_lists.deletedLines(widget.noteId).any((l) => l.id == id)) return;
    _lists.restore(id);
  }

  void _renameAgain(String id, String text) {
    if (_changeable(id)) _lists.rename(id, text);
  }

  void _checkAgain(String id, bool checked) {
    if (!linesWritable || !showsLine(id)) return;
    checked
        ? _lists.check(id, deviceWallClock)
        : _lists.uncheck(id, deviceWallClock);
  }

  /// Ticks the Line [id] at once and saves it after the frame (#338).
  void _check(String id, bool checked) {
    // A new Line is stored first; an empty one has nothing to check.
    final line = storedId(id);
    if (line == null) return;
    tickAtOnce(lineTickKey(line, null), checked, () {
      checked
          ? _lists.check(line, deviceWallClock)
          : _lists.uncheck(line, deviceWallClock);
      recordLines(
        undo: () => _checkAgain(line, !checked),
        redo: () => _checkAgain(line, checked),
      );
      // Read once with the log's change, not twice (#339).
      if (mounted) reloadSoon();
    });
  }

  /// The reappear time dialog of the Line [shown], each pick written at
  /// once.
  Future<void> _reappear(String shown) async {
    // A new Line is stored first, and what was typed, as for the menu.
    final id = storedId(shown);
    if (id == null) return;
    keepTyped(leaving: false);
    final line = _lists.byNote(widget.noteId, deviceWallClock)?.line(id);
    if (line == null) return;
    var current = line.reappear;
    await showDialog<void>(
      context: context,
      builder: (_) => ReappearDialog(
        current: current,
        pick: (picked) {
          // A sync while the dialog was open may have taken it away.
          if (!mounted || !linesWritable || !showsLine(id)) return;
          if (picked == current) return;
          _lists.setReappear(id, picked);
          final was = current;
          recordLines(
            undo: () {
              if (_changeable(id)) _lists.setReappear(id, was);
            },
            redo: () {
              if (_changeable(id)) _lists.setReappear(id, picked);
            },
          );
          current = picked;
        },
      ),
    );
    if (mounted) setState(_load);
  }

  Future<void> _menu(String shown, Offset at) async {
    // A new Line is stored first, and what was typed, so the menu sees
    // the list as shown.
    final id = storedId(shown);
    if (id == null) return;
    keepTyped(leaving: false);
    final line = _lists.byNote(widget.noteId, deviceWallClock)?.line(id);
    if (line == null) return;
    final t = context.t;
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) return;
    final picked = await showMenu<Object>(
      context: context,
      position: RelativeRect.fromRect(
        overlay.globalToLocal(at) & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: [
        for (final (step, icon, label) in [
          (_ShopStep.up, Icons.arrow_upward, t.checklistMoveUp),
          (_ShopStep.down, Icons.arrow_downward, t.checklistMoveDown),
        ])
          if (!line.struck && _moveTo(id, up: step == _ShopStep.up).$1)
            PopupMenuItem(
              key: ValueKey('shopping-${step.name}'),
              value: step,
              child: Row(
                children: [
                  Icon(icon),
                  const SizedBox(width: 12),
                  Flexible(child: Text(label)),
                ],
              ),
            ),
        PopupMenuItem(
          key: const ValueKey('shopping-delete'),
          value: _ShopStep.delete,
          child: Row(
            children: [
              const Icon(Icons.delete_outline),
              const SizedBox(width: 12),
              Flexible(child: Text(t.delete)),
            ],
          ),
        ),
      ],
    );
    if (picked == null || !mounted) return;
    // A sync while the menu was open may have taken it away.
    if (!linesWritable || !showsLine(id)) return;
    switch (picked) {
      case _ShopStep.up || _ShopStep.down:
        final up = picked == _ShopStep.up;
        if (_move(id, up: up)) {
          recordLines(
            undo: () => _moveAgain(id, up: !up),
            redo: () => _moveAgain(id, up: up),
          );
        }
      case _ShopStep.delete:
        deleteLine(id);
        offerLineUndo(
          context,
          _lists.deletedLines,
          _lists.mayEdit,
          _lists.restore,
          widget.noteId,
          id,
        );
    }
    setState(_load);
  }

  /// Where the open Line [id] goes by Move up, or with [up] false by Move
  /// down, among the open Lines as their rows show (#283): whether it
  /// can, and the Line it goes before, null after the open ones.
  (bool, String?) _moveTo(String id, {required bool up}) {
    final open = [
      for (final row in rows)
        if (placesAmong(row)) ?row.id,
    ];
    final at = open.indexOf(id);
    if (at < 0) return (false, null);
    if (up) return at > 0 ? (true, open[at - 1]) : (false, null);
    if (at + 1 >= open.length) return (false, null);
    return (true, at + 2 < open.length ? open[at + 2] : null);
  }

  /// Moves the open Line [id] one place up, or with [up] false down, and
  /// its row with it, as rows stay where they are while the editor is
  /// open (#283).
  /// Whether it moved.
  bool _move(String id, {required bool up}) {
    final (moves, before) = _moveTo(id, up: up);
    if (!moves || !_lists.mayEdit(id)) return false;
    // A sync while the menu was open may have struck either.
    final list = _lists.byNote(widget.noteId, deviceWallClock);
    bool open(String? line) =>
        line == null || list?.line(line)?.struck == false;
    if (!open(id) || !open(before)) return false;
    _lists.move(id, deviceWallClock, before: before);
    final row = rows.firstWhere((r) => r.id == id);
    final rest = [...rows]..remove(row);
    final at = before == null
        ? rest.lastIndexWhere(placesAmong) + 1
        : rest.indexWhere((r) => r.id == before);
    rows = rest..insert(at < 0 ? rows.indexOf(row) : at, row);
    return true;
  }

  /// Moves the Line [id] back, or again, for Undo and Redo.
  void _moveAgain(String id, {required bool up}) {
    if (!_changeable(id) || !mounted) return;
    setState(() {
      _move(id, up: up);
    });
  }

  /// Brings the deleted Line [id] back from "Removed Lines".
  void _restore(String id) {
    if (!linesWritable || !_lists.mayEdit(id)) return;
    if (!_lists.deletedLines(widget.noteId).any((l) => l.id == id)) return;
    _lists.restore(id);
    recordLines(undo: () => _deleteAgain(id), redo: () => _restoreAgain(id));
    setState(_load);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final list = _list;
    if (list == null) return const SizedBox.shrink();
    final t = context.t;
    ShownLine shownRow(TypedLine row) {
      if (row.id case final id?) {
        if (list.line(id) case final line?) return _shownLine(t, line);
      }
      // New, or gone from the list a moment ago and read anew soon.
      return (
        id: TypedRows.shownId(row),
        text: row.kept,
        inGroup: false,
        checked: false,
        below: null,
        beside: null,
      );
    }

    // "Select Lines" (obf-1359): a box on each Line this Device may
    // change.
    final ticked = widget.selecting?.value;
    // In the card of the Note, under its name (obf-1071), as the Lines
    // are under the name on a card.
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        key: const ValueKey('shopping'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (ticked != null) _selectBar(t, ticked),
          ChecklistLines(
            lines: [for (final row in rows) shownRow(row)],
            onCheck: _checks ? _check : null,
            onMenu: _menu,
            editable: withMenus(_editable),
            trailing: (shown) => switch (list.line(shown.id)) {
              final line? when ticked != null && _editable.contains(line.id) =>
                _selectBox(t, line, ticked.contains(line.id)),
              final line? => reappearBadge(
                t,
                line.id,
                line.reappear,
                onTap: _editable.contains(line.id)
                    ? () => _reappear(shown.id)
                    : null,
              ),
              // A new Line gets the list's time for new Lines (obf-1358);
              // a tap stores it first.
              null => reappearBadge(
                t,
                shown.id,
                _newReappear,
                onTap: _checks ? () => _reappear(shown.id) : null,
              ),
            },
            field: (shown) => typedField(
              shown,
              prefix: 'shopping',
              editable: _editable,
              twoRows: _twoRows,
            ),
            compact: true,
          ),
          // Before the struck Lines, as a new Line goes there.
          ?addLineField(
            prefix: 'shopping',
            hint: t.addALine,
            at: () => rows.lastIndexWhere(placesAmong) + 1,
          ),
          if (_removed.isNotEmpty)
            RemovedLines(
              store: widget.notes.store,
              lines: _removed,
              onRestore: linesWritable
                  ? (id) => _lists.mayEdit(id) ? () => _restore(id) : null
                  : (_) => null,
            ),
        ],
      ),
    );
  }
}

/// Makes the typed text of the Note [noteId] a Shopping List where this
/// Device may (#309, [ShoppingLists.makeFromText]); whether it did.
bool makeShoppingList(Notes notes, String noteId) {
  final lists = ShoppingLists(notes.store);
  if (!lists.mayMake(noteId)) return false;
  lists.makeFromText(noteId);
  return true;
}

/// Turns the Shopping List of [noteId] back into a plain Note where this
/// Device may; whether it did.
bool shoppingListToPlain(Notes notes, String noteId) {
  final store = notes.store;
  if (!ShoppingLists(store).isShoppingList(noteId) ||
      !store.mayChange(noteId) ||
      !(notes.byId(noteId)?.textEditable ?? false)) {
    return false;
  }
  ShoppingLists(store).toPlain(noteId, deviceWallClock);
  return true;
}
