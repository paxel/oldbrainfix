import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'app_links.dart';
import 'box_ids.dart';
import 'covered_text.dart';
import 'doodles.dart';
import 'edit_history.dart';
import 'l10n.dart';
import 'look.dart';
import 'photo_platform.dart';
import 'photo_views.dart';
import 'pictograms.dart';
import 'selection_toolbar.dart';
import 'table_grid.dart';
import 'table_screen.dart';
import 'tap_mark.dart';
import 'text_images.dart';
import 'text_marks_view.dart';

/// The offset of the grapheme boundary after [offset] in [text]; the end
/// when there is none. An emoji or a letter with its accents is one step.
int graphemeAfter(String text, int offset) {
  var at = 0;
  for (final grapheme in text.characters) {
    at += grapheme.length;
    if (at > offset) return at;
  }
  return text.length;
}

/// The offset of the grapheme boundary before [offset] in [text]; zero
/// when there is none.
int graphemeBefore(String text, int offset) {
  var before = 0;
  var at = 0;
  for (final grapheme in text.characters) {
    if (at >= offset) break;
    before = at;
    at += grapheme.length;
  }
  return math.min(before, offset);
}

/// The line of [text] that [offset] is on, counted from 0; `\r\n` is
/// one break. With [from], the breaks from there on only are counted.
int _lineAt(String text, int offset, {int from = 0}) {
  final stop = offset.clamp(0, text.length);
  var line = 0;
  for (var i = from; i < stop; i++) {
    final c = text.codeUnitAt(i);
    if (c == 0x0D && i + 1 < text.length && text.codeUnitAt(i + 1) == 0x0A) {
      if (i + 1 < stop) line++;
      i++;
    } else if (c == 0x0A || c == 0x0D) {
      line++;
    }
  }
  return line;
}

/// What an edit of a formatted text leaves of its tables, each drawn as
/// one block (#152): [value] is what the field holds now; [asked], when
/// the edit deletes a table with words in its cells, what it holds once
/// that is confirmed.
typedef TablesKept = ({TextEditingValue value, TextEditingValue? asked});

/// The line break at [at] of [text], `\r\n`, `\n` or `\r`; empty when
/// there is none.
String _breakAt(String text, int at) {
  if (at >= text.length) return '';
  final c = text.codeUnitAt(at);
  if (c == 0x0D) {
    return at + 1 < text.length && text.codeUnitAt(at + 1) == 0x0A
        ? '\r\n'
        : '\r';
  }
  return c == 0x0A ? '\n' : '';
}

/// What [before] lost from where to where, and what took its place, in
/// [after]: the selection or the composing word replaced when that is
/// what happened, else the part the two texts do not share.
(int, int, String) _editOf(TextEditingValue before, TextEditingValue after) {
  final old = before.text;
  final text = after.text;
  for (final range in [before.selection, before.composing]) {
    if (!range.isValid) continue;
    final (a, b) = (range.start, range.end);
    final end = text.length - (old.length - b);
    if (end >= a &&
        text.startsWith(old.substring(0, a)) &&
        text.endsWith(old.substring(b))) {
      return (a, b, text.substring(a, end));
    }
  }
  final most = math.min(old.length, text.length);
  var head = 0;
  while (head < most && old.codeUnitAt(head) == text.codeUnitAt(head)) {
    head++;
  }
  var tail = 0;
  while (tail < most - head &&
      old.codeUnitAt(old.length - 1 - tail) ==
          text.codeUnitAt(text.length - 1 - tail)) {
    tail++;
  }
  return (head, old.length - tail, text.substring(head, text.length - tail));
}

/// [after], the edit of [before] a formatted text's field was given, so
/// that each table of [before] stays whole: what is typed right before or
/// after one goes on a line of its own, a line break the table needs is
/// kept, and an edit that takes part of a table takes all of it, its line
/// with it, after asking when its cells hold words. The table [raw], by
/// its place among the tables, shows as its lines and is edited as text.
/// Each image (obf-1183) stays whole so too, taken without asking: its
/// photo stays beside the text.
TablesKept keepTables(
  TextEditingValue before,
  TextEditingValue after, {
  int? raw,
}) {
  final old = before.text;
  if (old == after.text) return (value: after, asked: null);
  final tables = [
    for (final (i, table) in MarkdownTables.all(old).indexed)
      if (i != raw) table,
  ];
  final images = mayHoldImages(old)
      ? MarkdownImages.all(old)
      : const <MarkdownImage>[];
  if (tables.isEmpty && images.isEmpty) return (value: after, asked: null);
  final (a, b, typed) = _editOf(before, after);
  final inside = <MarkdownEmbed>[
    for (final embed in <MarkdownEmbed>[...tables, ...images])
      if (a < embed.end && b > embed.start) embed,
  ]..sort((x, y) => x.start.compareTo(y.start));
  if (inside.isNotEmpty) {
    // Nothing is typed into a table's source.
    if (a == b) return (value: before, asked: null);
    var from = math.min(a, inside.first.start);
    var to = math.max(b, inside.last.end);
    final part = inside.any((t) => a > t.start || b < t.end);
    // A table deleted by a key takes its line with it.
    if (part && typed.isEmpty) {
      final next = _breakAt(old, to);
      if (next.isNotEmpty) {
        to += next.length;
      } else if (from > 0 && _breakAt(old, from - 1).isNotEmpty) {
        from -= from >= 2 && _breakAt(old, from - 2) == '\r\n' ? 2 : 1;
      }
    }
    final whole = TextEditingValue(
      text: old.replaceRange(from, to, typed),
      selection: TextSelection.collapsed(offset: from + typed.length),
    );
    final words = inside.any(
      (t) =>
          t is MarkdownTable &&
          t.rows.any((row) => row.cells.any((c) => c.end > c.start)),
    );
    return words ? (value: before, asked: whole) : (value: whole, asked: null);
  }
  // Whether each table and image is still one where it went, [put] in
  // [text] in the place of a to b.
  bool kept(String text, String put) {
    final grew = put.length - (b - a);
    int moved(int start) => start >= b ? start + grew : start;
    final now = tables.isEmpty
        ? const <MarkdownTable>[]
        : MarkdownTables.all(text);
    final shown = images.isEmpty
        ? const <MarkdownImage>[]
        : MarkdownImages.all(text);
    return tables.every((t) {
          final start = moved(t.start);
          final end = start + t.end - t.start;
          return now.any((n) => n.start == start && n.end == end);
        }) &&
        images.every((i) {
          final start = moved(i.start);
          final end = start + i.end - i.start;
          return shown.any(
            (n) => n.start == start && n.end == end && n.photo == i.photo,
          );
        });
  }

  if (kept(after.text, typed)) return (value: after, asked: null);
  // A line break a table needs is not taken: the cursor goes where it
  // was taken from.
  if (typed.isEmpty) {
    return (
      value: before.copyWith(
        selection: TextSelection.collapsed(offset: a),
        composing: TextRange.empty,
      ),
      asked: null,
    );
  }
  final br = RegExp(r'\r\n|\n|\r').firstMatch(old)?.group(0) ?? '\n';
  for (final (lead, trail) in [('', br), (br, ''), ('$br$br', '')]) {
    final put = '$lead$typed$trail';
    final text = old.replaceRange(a, b, put);
    if (!kept(text, put)) continue;
    int moved(int offset) => offset < a
        ? offset
        : offset <= a + typed.length
        ? offset + lead.length
        : offset + lead.length + trail.length;
    final selection = after.selection;
    final composing = after.composing;
    return (
      value: TextEditingValue(
        text: text,
        selection: selection.isValid
            ? selection.copyWith(
                baseOffset: moved(selection.baseOffset),
                extentOffset: moved(selection.extentOffset),
              )
            : selection,
        composing: composing.isValid
            ? TextRange(
                start: moved(composing.start),
                end: moved(composing.end),
              )
            : composing,
      ),
      asked: null,
    );
  }
  return (value: after, asked: null);
}

/// Keeps the tables of a formatted text whole while it is typed in
/// ([keepTables]); deleting one with words asks first ([ask]).
class _KeepTables extends TextInputFormatter {
  final TextEditingController controller;
  final void Function(TextEditingValue whole) ask;

  _KeepTables(this.controller, this.ask);

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (controller case TagTextController(markdown: true, :final rawTable)) {
      final kept = keepTables(oldValue, newValue, raw: rawTable);
      if (kept.asked case final whole?) ask(whole);
      return kept.value;
    }
    return newValue;
  }
}

/// Return typed into a list item of a formatted text starts the next
/// item, or ends the list in an empty one ([Markdown.enter], obf-1186),
/// in the same change as the line break, so one Undo takes both back;
/// only while [active].
class _NextItem extends TextInputFormatter {
  final bool Function() active;

  _NextItem(this.active);

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final selection = oldValue.selection;
    if (!selection.isValid || !active()) return newValue;
    final (start, end) = (selection.start, selection.end);
    final old = oldValue.text;
    final text = newValue.text;
    final typed = newValue.selection;
    // Return typed: a line break in place of the selection, the cursor
    // after it.
    if (!typed.isCollapsed ||
        typed.extentOffset != start + 1 ||
        text.length != old.length - (end - start) + 1 ||
        text.codeUnitAt(start) != 0x0A ||
        text != old.replaceRange(start, end, '\n')) {
      return newValue;
    }
    final change = Markdown.enter(old, start, end);
    if (change == null) return newValue;
    return TextEditingValue(
      text: change.text,
      selection: TextSelection.collapsed(offset: change.end),
    );
  }
}

/// Backspace where the words of a list item of a formatted text start
/// takes the item's bullet or number off, its words kept
/// ([Markdown.unlist], obf-1187), in place of the one character it would
/// delete; only while [active].
class _Unlist extends TextInputFormatter {
  final bool Function() active;

  _Unlist(this.active);

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final selection = oldValue.selection;
    if (!selection.isValid || !selection.isCollapsed || !active()) {
      return newValue;
    }
    final at = selection.start;
    final old = oldValue.text;
    // Backspace: the one character before the cursor gone, the cursor
    // where it was.
    final typed = newValue.selection;
    if (at == 0 ||
        !typed.isCollapsed ||
        typed.extentOffset != at - 1 ||
        newValue.text.length != old.length - 1 ||
        newValue.text != old.replaceRange(at - 1, at, '')) {
      return newValue;
    }
    final change = Markdown.unlist(old, at);
    if (change == null) return newValue;
    return TextEditingValue(
      text: change.text,
      selection: TextSelection.collapsed(offset: change.end),
    );
  }
}

/// Where a field shows what rides on the keyboard above it when it has
/// no overlay of its own ([TwoRowTextField.barHost]): a field inside the
/// text of another one, a table's cell (#257), moves from cell to cell,
/// and what shows it stays where it is.
class TwoRowBarHost extends ChangeNotifier {
  WidgetBuilder? _builder;
  bool _disposed = false;

  void _attach(WidgetBuilder? builder) {
    if (builder == _builder || _disposed) return;
    _builder = builder;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// What rides on the keyboard above the field, in an overlay.
  Widget build(BuildContext context) =>
      _builder?.call(context) ?? const SizedBox.shrink();
}

/// A button a field puts on the bar above the keyboard: [key] for its
/// widget, [label] for its tooltip and a screen reader, [run] null while
/// it can do nothing.
typedef FieldAction = ({
  String key,
  String label,
  IconData icon,
  VoidCallback? run,
});

/// The text field of the Note editor and of Amend on the phone: the whole
/// text on top, as a system text field without magnifier and without
/// dragging the cursor, whose tap puts the cursor where the finger is,
/// and, while the keyboard is open, the cursor's line directly
/// above it, as a text field shows it, with ◀ and ▶ stepping the cursor one
/// character at a time (UI laws, "Text editor"). [twoRows] false gives the
/// plain system text field.
///
/// Both rows share [controller]; the top row stays the one with focus, so
/// the keyboard's suggestions, autocorrect, swipe typing and voice input
/// work as in any text field.
///
/// With [boxes], in either form, the bar above the keyboard has a button
/// that puts ☐ in at the cursor, also in the middle of a word; a
/// [readOnly] field has none. A tap on a box of the text (ADR 0035), one
/// with its id, goes to [onBox] with where the box starts and where the
/// finger is, also in a [readOnly] field; the cursor stays where it was.
/// The ids of the boxes are never typed into, nor taken in part
/// ([BoxIdsFormatter]).
///
/// With [formats], for a [TagTextController], the same bar formats the
/// selection or the word at the cursor, or the lines they touch (ADR
/// 0033), each button telling whether the cursor is in its format. The
/// first format makes a plain text formatted for good, and so do a
/// format typed as Markdown (`Markdown.shortcutAt`) and a pasted text
/// that uses one; [onFormatted] runs then. In two rows, the bottom row
/// of a formatted text shows the source of the cursor's line. Return in
/// a list item of a formatted text starts the next item, and in an empty
/// one ends the list ([Markdown.enter], obf-1186), or moves an empty item
/// further in one level out; Backspace where an item's words start takes
/// its bullet or number off ([Markdown.unlist], obf-1187).
///
/// With [lineFormats], the bar also has the formats of whole lines and
/// the table button, which puts a new table at the cursor, and its Code
/// makes a code block of lines, or of an empty line, as well as inline
/// code. A table of a
/// formatted text shows as the grid it is edited in ([TableGrid], #257):
/// a tap on a cell edits it there, and the cursor goes into the grid
/// with ◀ ▶ and the arrow keys rather than past it, also with the table
/// button. Outside the grid it is one block the cursor passes and an edit
/// keeps whole ([keepTables]); in two rows the bottom row shows it as a
/// table's sign. Shown as its lines, it is text until the cursor leaves
/// them, "Show as table" is pressed or the field loses the focus. A
/// table's cell is edited without the formats of lines; [onNext] is what
/// ↵ of the keyboard does in it.
///
/// A [TagTextController] holding a Code text (#213) has no bar of
/// formats: its text shows in monospace, unwrapped, on the tint of
/// code, and a one-finger drag moves it sideways. With [onCodePasted], a
/// pasted text that looks like code ([TextFormats.looksLikeCode]) calls
/// it with what was pasted, and the paste does not make the text
/// formatted.
///
/// With [richPaste], a whole text of the Note editor that keeps formats
/// takes a rich paste (obf-1174, ADR 0033): Paste of its toolbar and
/// Ctrl+V read the HTML beside the clipboard's text
/// ([PhotoPlatform.clipboardHtml]); where it holds formats the subset
/// keeps ([FileTexts.pastedMarkdown]), a formatted text takes its
/// Markdown and a plain one asks once "Make this a formatted text?": Yes
/// makes it formatted and pastes the Markdown, No pastes the words and
/// keeps it plain. A paste that looks like code still goes to
/// [onCodePasted]; a Code text takes the clipboard's text exactly.
///
/// An image of a formatted text (obf-1183, ADR 0060) shows in place of
/// its line as its photo, one of the controller's
/// [TagTextController.photos], or a placeholder; the cursor passes it as
/// one block and an edit keeps it whole ([keepTables]). A tap or long
/// press on it opens Open, Move up, Move down and Remove from the text at
/// the finger where the field formats its text, and opens its photo full
/// screen elsewhere. With [onImage] and the formats of lines, the bar
/// has Image, which asks [onImage] at the finger for the photos to place
/// and puts each in at the cursor as a line of its own.
///
/// With the formats of lines the bar ends with Ring and Arrow (obf-1184,
/// ADR 0061): Ring puts a ring around the selection or the word at the
/// cursor, or takes off the ring the cursor's words have. Arrow takes the
/// selection or the word at the cursor as its start and shows, in the
/// bar's place, to tap the words it points to, with Cancel; the next tap
/// or selection is its end, words it cannot end at leaving it waiting.
/// In words an arrow starts or ends at, Arrow opens a menu at the finger
/// with a new arrow from them and Remove for each arrow there. The
/// doodles of the text are drawn over the field where their words lie.
///
/// Without [bar] (Simple, #197) the bar has neither ☐ nor the formats;
/// typing, pasting and tapping a formatted text work as with it.
///
/// [actions] put buttons of the field's own on the same bar, first, such
/// as a Line's "in" and "out" (#141). With [focusNode] the field takes
/// the focus its owner moves; it stays the owner's to dispose. With
/// [barHost] what rides on the keyboard shows where that puts it.
class TwoRowTextField extends StatefulWidget {
  /// The height of the bottom row.
  static const rowHeight = 56.0;

  /// The height of the bar of formats above it.
  static const barHeight = 48.0;

  /// How high the bar of formats is: higher with Pictograms on (obf-1422),
  /// for the words under its symbols.
  static double barHeightOf(BuildContext context) =>
      Pictograms.of(context) ? 84 : barHeight;

  /// How high what rides on the keyboard shows (obf-1239): the bar of
  /// formats and the bottom row of the field that shows them, 0 while
  /// none does, so what stands at a page's bottom stands above them.
  static final riding = ValueNotifier<double>(0);

  /// How long ◀ or ▶ is held before it repeats.
  static const holdDelay = Duration(milliseconds: 400);

  /// The pause between the first repeats; each next one is shorter, down
  /// to [fastestRepeat].
  static const firstRepeat = Duration(milliseconds: 160);
  static const fastestRepeat = Duration(milliseconds: 30);

  final TextEditingController controller;
  final bool twoRows;
  final bool readOnly;
  final bool autofocus;
  final TextStyle? style;
  final InputDecoration decoration;
  final bool boxes;
  final void Function(int start, Offset at)? onBox;
  final bool formats;
  final bool lineFormats;
  final bool bar;
  final VoidCallback? onFormatted;
  final ValueChanged<String>? onCodePasted;
  final bool richPaste;
  final List<FieldAction> actions;
  final FocusNode? focusNode;
  final VoidCallback? onNext;
  final TwoRowBarHost? barHost;

  /// Asks at the finger which photos the bar's Image places, by their
  /// hashes; none when nothing is picked.
  final Future<List<String>> Function(Offset at)? onImage;

  /// The entries the toolbar above a selection offers right after Copy,
  /// for the text and selection it is on, such as Split to own Note
  /// (obf-1236); the toolbar goes before one runs.
  final List<ContextMenuButtonItem> Function(TextEditingValue value)?
  selectionItems;

  const TwoRowTextField({
    super.key,
    required this.controller,
    required this.twoRows,
    this.readOnly = false,
    this.autofocus = false,
    this.style,
    this.decoration = const InputDecoration(),
    this.boxes = false,
    this.onBox,
    this.formats = false,
    this.lineFormats = true,
    this.bar = true,
    this.onFormatted,
    this.onCodePasted,
    this.richPaste = false,
    this.actions = const [],
    this.focusNode,
    this.onNext,
    this.barHost,
    this.onImage,
    this.selectionItems,
  });

  /// The height of what rides on the keyboard above a field that types
  /// in [twoRows], with the bar of formats or ☐ when [bar].
  static double above(
    BuildContext context, {
    required bool twoRows,
    required bool bar,
  }) => (twoRows ? rowHeight : 0) + (bar ? barHeightOf(context) : 0);

  @override
  State<TwoRowTextField> createState() => _TwoRowTextFieldState();
}

class _TwoRowTextFieldState extends State<TwoRowTextField>
    with WidgetsBindingObserver
    implements TextSelectionGestureDetectorBuilderDelegate {
  @override
  GlobalKey<EditableTextState> get editableTextKey => _editableKey;

  @override
  bool get forcePressEnabled => false;

  @override
  bool get selectionEnabled => true;

  final _ownFocus = FocusNode();
  FocusNode get _focus => widget.focusNode ?? _ownFocus;
  final _field = GlobalKey();
  final _row = OverlayPortalController();
  late final _handles = _NoCaretHandle(widget.controller);
  late final _gestures = _TopRowGestures(this);
  late final _editableKey = _FoundEditable(_editable);
  late var _formatters = _formattersOf(widget.controller);

  List<TextInputFormatter> _formattersOf(TextEditingController controller) => [
    const BoxIdsFormatter(),
    _KeepTables(controller, _askDeleteTable),
    // A table's cell is no line of items.
    _NextItem(() => _formatting?.markdown == true && widget.lineFormats),
    _Unlist(() => _formatting?.markdown == true && widget.lineFormats),
  ];

  /// Whether the field asks whether to delete a table now.
  bool _askingDelete = false;

  /// How high the keyboard covers the screen now, in logical pixels.
  double _keyboard = 0;

  /// Whether the bottom row selects: the anchor stays where it was when
  /// the long press started, ◀ ▶ move only the moving end.
  bool _selecting = false;
  int _anchor = 0;
  String _selectingText = '';

  Timer? _repeat;
  Duration _repeatPause = TwoRowTextField.firstRepeat;

  /// Where the finger last went down on the plain field, for its tap.
  Offset? _down;

  /// The text before its last change, and now, to tell what was typed
  /// or pasted.
  String _before = '';
  late String _now = widget.controller.text;

  /// The selection before the text's last change, and now: what Return
  /// typed in its place.
  TextSelection _selectedBefore = const TextSelection.collapsed(offset: -1);
  late TextSelection _selected = widget.controller.selection;

  /// Whether the text was formatted when last drawn.
  bool _markdown = false;

  /// The grids of the text's tables, by their place among its tables; the
  /// focus their cells' fields take theirs under; the table shown as its
  /// lines when last drawn.
  final _gridKeys = <int, GlobalKey<TableGridState>>{};

  /// The images of the text drawn in the field, by their place among its
  /// images (obf-1183); they take their own taps.
  final _imageKeys = <int, GlobalKey>{};
  FocusNode? _scope;
  int? _raw;
  ModalRoute<Object?>? _route;

  /// While an arrow is being drawn (obf-1184): the words it starts at, in
  /// the text as it was then; the next tap or selection is its end.
  TextSelection? _arrowFrom;
  String? _arrowText;

  /// Whether the cursor moves by ◀ ▶ or the bottom row, which never ends
  /// an arrow.
  bool _stepping = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _focus.addListener(_focusChanged);
    widget.controller.addListener(_changed);
    _markdown = _formatting?.markdown ?? false;
    _drawGrids(widget.controller);
    widget.barHost?._attach(_aboveKeyboard);
    _row.show();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _keyboard = _readKeyboard();
    _scope = FocusScope.of(context);
    _route = ModalRoute.of(context);
  }

  /// Whether the field edits the tables of its text in their grids.
  bool get _grids => _formatting != null && widget.lineFormats;

  /// Whether grids or images drawn in the field may take their own taps:
  /// where it draws a formatted text, also one only read (obf-1183).
  bool get _ownHits => widget.controller is TagTextController;

  /// Has [controller] draw the tables as grids, or no longer, and its
  /// images as this field takes their taps.
  void _drawGrids(TextEditingController controller) {
    if (controller is! TagTextController) return;
    if (_grids && identical(controller, widget.controller)) {
      controller.grid = _gridOf;
    } else if (controller.grid == _gridOf) {
      controller.grid = null;
    }
    if (identical(controller, widget.controller)) {
      controller.picture = _pictureOf;
    } else if (controller.picture == _pictureOf) {
      controller.picture = null;
    }
  }

  @override
  void didUpdateWidget(TwoRowTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _ownFocus).removeListener(_focusChanged);
      _focus.addListener(_focusChanged);
    }
    if (oldWidget.controller != widget.controller) {
      _arrowFrom = null;
      _arrowText = null;
      oldWidget.controller.removeListener(_changed);
      _drawGrids(oldWidget.controller);
      widget.controller.addListener(_changed);
      _formatters = _formattersOf(widget.controller);
      _before = '';
      _now = widget.controller.text;
      _selected = widget.controller.selection;
    }
    _markdown = _formatting?.markdown ?? false;
    _drawGrids(widget.controller);
    if (oldWidget.barHost != widget.barHost) {
      oldWidget.barHost?._attach(null);
      widget.barHost?._attach(_aboveKeyboard);
    }
  }

  /// The field whose bar and bottom row [TwoRowTextField.riding] tells.
  static Object? _rider;

  /// Tells [TwoRowTextField.riding] that what rides on the keyboard above
  /// this field is [high]; 0 clears it only while it is this field's.
  void _ride(double high) {
    if (high > 0) {
      _rider = this;
      TwoRowTextField.riding.value = high;
    } else if (_rider == this) {
      _rider = null;
      TwoRowTextField.riding.value = 0;
    }
  }

  @override
  void dispose() {
    if (_rider == this) {
      _rider = null;
      // Not while the tree is locked; another field may ride by then.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_rider == null) TwoRowTextField.riding.value = 0;
      });
    }
    _repeat?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_changed);
    widget.barHost?._attach(null);
    final controller = widget.controller;
    if (controller is TagTextController && controller.grid == _gridOf) {
      controller.grid = null;
    }
    if (controller is TagTextController && controller.picture == _pictureOf) {
      controller.picture = null;
    }
    _focus.removeListener(_focusChanged);
    _ownFocus.dispose();
    super.dispose();
  }

  /// The keyboard's height; the Scaffold hides it from the field's own
  /// media query.
  double _readKeyboard() {
    final view = View.of(context);
    return view.viewInsets.bottom / view.devicePixelRatio;
  }

  /// Going into the background covers the covered text the cursor is in
  /// (obf-1190).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return;
    if (widget.controller case final TagTextController controller) {
      controller.cover();
    }
  }

  @override
  void didChangeMetrics() {
    if (!mounted) return;
    final keyboard = _readKeyboard();
    if (keyboard == _keyboard) return;
    if (keyboard <= 0) {
      _stopRepeat();
      // Its hint went with the bar: the next tap is only a tap.
      _cancelArrow();
    }
    setState(() => _keyboard = keyboard);
  }

  void _focusChanged() {
    if (_focus.hasFocus) {
      // Back in the field: the covered text the cursor is in shows again.
      if (widget.controller case final TagTextController controller) {
        controller.uncover();
      }
    } else {
      _stopRepeat();
      _selecting = false;
      // A table shown as its lines is a grid again; not for a dialog or a
      // menu, after which the field has the focus back. Covered text the
      // cursor is in is covered again (obf-1190).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _focus.hasFocus) return;
        if (widget.controller case final TagTextController controller) {
          controller.cover();
        }
        final primary = FocusManager.instance.primaryFocus?.context;
        if (primary != null && ModalRoute.of(primary) != _route) return;
        _formatting?.rawTable = null;
        _cancelArrow();
      });
    }
    setState(() {});
  }

  /// Typing ends selecting: the typed text replaced the selection.
  void _changed() {
    final text = widget.controller.text;
    final selected = _selected;
    _selected = widget.controller.selection;
    if (text != _now) {
      _before = _now;
      _now = text;
      _selectedBefore = selected;
    }
    if (_selecting && text != _selectingText) {
      setState(() => _selecting = false);
    }
    final markdown = _formatting?.markdown ?? false;
    if (markdown != _markdown) setState(() => _markdown = markdown);
    // A table shown as its lines is a grid again once the cursor leaves
    // them.
    final controller = _formatting;
    if (controller?.rawTable case final index? when controller != null) {
      final table = MarkdownTables.all(text).elementAtOrNull(index);
      final selection = controller.selection;
      if (table == null ||
          !selection.isValid ||
          selection.start < table.start ||
          selection.end > table.end) {
        controller.rawTable = null;
      }
    }
    final raw = controller?.rawTable;
    if (raw != _raw) setState(() => _raw = raw);
    // An arrow being drawn ends at the next tap or selection, once the
    // field has taken it; a change of the text ends it undrawn.
    if (_arrowFrom != null) {
      if (text != _arrowText) {
        _cancelArrow();
      } else if (selected != _selected && !_stepping) {
        scheduleMicrotask(_endArrow);
      }
    }
  }

  bool get _keyboardOpen =>
      !widget.readOnly && _focus.hasFocus && _keyboard > 0;

  bool get _rowShown => widget.twoRows && _keyboardOpen;

  /// Whether the field has the bar of formats, ☐ or its own buttons.
  bool get _hasBar =>
      (widget.bar && (_formatting != null || _inserts)) ||
      (widget.actions.isNotEmpty && !widget.readOnly) ||
      _raw != null;

  bool get _barShown => _hasBar && _keyboardOpen;

  /// The controller, when this field formats its text.
  TagTextController? get _formatting => switch (widget.controller) {
    final TagTextController controller
        when widget.formats && !widget.readOnly && !controller.code =>
      controller,
    _ => null,
  };

  /// Whether the field holds a Code text (#213).
  bool get _code => switch (widget.controller) {
    final TagTextController controller => controller.code,
    _ => false,
  };

  /// A change the user made, typed or pasted: a plain text becomes
  /// formatted with a format typed as Markdown or pasted (ADR 0033); a
  /// pasted text that looks like code goes to [TwoRowTextField.onCodePasted]
  /// instead (#213). In a formatted text, a task list item on the lines
  /// it touched becomes an item with a box (#263), so `- [ ] ` typed
  /// turns into `- ☐ ` at its space. Return on a line that starts with a
  /// box carries a ☐ on to the next line, or ends the boxes on a line
  /// with its box alone ([TextBoxes.carriedOn], obf-1154), where Return
  /// in a list item of a formatted text did not start the next item
  /// already ([_NextItem], obf-1186).
  void _userChanged(String text) {
    if (_carriedOn(text)) return;
    final onCode = widget.onCodePasted;
    final controller = _formatting;
    if (onCode == null && controller == null) return;
    final before = _before;
    final most = math.min(before.length, text.length);
    var head = 0;
    while (head < most && before.codeUnitAt(head) == text.codeUnitAt(head)) {
      head++;
    }
    var tail = 0;
    while (tail < most - head &&
        before.codeUnitAt(before.length - 1 - tail) ==
            text.codeUnitAt(text.length - 1 - tail)) {
      tail++;
    }
    final inserted = text.substring(head, text.length - tail);
    if (inserted.isEmpty) return;
    if (onCode != null &&
        inserted.length > 1 &&
        TextFormats.looksLikeCode(inserted)) {
      onCode(inserted);
      return;
    }
    if (controller == null) return;
    if (!controller.markdown) {
      final selection = controller.selection;
      final cursor = selection.isValid ? selection.extentOffset : text.length;
      if (Markdown.shortcutAt(text, cursor) ||
          (inserted.length > 1 && Markdown.uses(inserted))) {
        _becomeFormatted(controller);
      }
    }
    // A table's cell is no line of items.
    if (controller.markdown && widget.lineFormats) {
      final change = Markdown.taskBoxes(text, head, text.length - tail);
      if (change.text != text) {
        controller.value = TextEditingValue(
          text: change.text,
          selection: TextSelection.collapsed(offset: change.end),
        );
      }
    }
  }

  /// Carries a box on to the line [text] just got with Return, a field
  /// with boxes and lines of its own only, not a table's cell; whether
  /// it did.
  bool _carriedOn(String text) {
    if (!_inserts || !widget.lineFormats) return false;
    final selection = widget.controller.selection;
    if (!selection.isValid || !selection.isCollapsed) return false;
    final cursor = selection.extentOffset;
    // Return typed: a line break just before the cursor, in place of what
    // was selected, if anything.
    if (cursor < 1 ||
        cursor > text.length ||
        text.codeUnitAt(cursor - 1) != 0x0A) {
      return false;
    }
    final head = text.substring(0, cursor - 1);
    final tail = text.substring(cursor);
    final replaced = _before.length - tail.length;
    final was = _selectedBefore;
    final typed =
        replaced == head.length ||
        was.isValid &&
            !was.isCollapsed &&
            was.start == head.length &&
            was.end == replaced;
    if (!typed ||
        replaced < head.length ||
        !_before.startsWith(head) ||
        !_before.endsWith(tail)) {
      return false;
    }
    final format = switch (widget.controller) {
      final TagTextController c when c.markdown => TextFormats.markdown,
      _ => TextFormats.plain,
    };
    final change = TextBoxes.carriedOn(text, cursor, format: format);
    if (change == null) return false;
    widget.controller.value = TextEditingValue(
      text: change.text,
      selection: TextSelection.collapsed(offset: change.cursor),
    );
    return true;
  }

  void _becomeFormatted(TagTextController controller) {
    controller.markdown = true;
    widget.onFormatted?.call();
  }

  /// The controller a paste may be rich for (obf-1174): a whole text
  /// that keeps formats, not a table's cell.
  TagTextController? get _rich =>
      widget.richPaste && widget.lineFormats ? _formatting : null;

  /// Paste of the toolbar or Ctrl+V (obf-1174): where the clipboard
  /// carries HTML with formats, a formatted text takes its Markdown and
  /// a plain one asks first; else [plain], the field's own paste.
  Future<void> _paste(VoidCallback plain) async {
    final controller = _rich;
    if (controller == null) return plain();
    final clip = await PhotoScope.of(context).clipboardHtml();
    if (!mounted) return;
    if (clip == null ||
        (widget.onCodePasted != null &&
            clip.text.length > 1 &&
            TextFormats.looksLikeCode(clip.text))) {
      return plain();
    }
    final markdown = FileTexts.pastedMarkdown(clip.html, clip.text);
    if (markdown == null) return plain();
    if (!controller.markdown) {
      final formatted = await _askFormatted();
      if (!mounted || formatted == null) return;
      if (!formatted) return _putPasted(clip.text, user: false);
      _becomeFormatted(controller);
    }
    _putPasted(markdown, user: true);
  }

  /// "Make this a formatted text?" with No and Yes; null where it was
  /// left without an answer, which pastes nothing.
  Future<bool?> _askFormatted() {
    final t = context.t;
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.richPasteQuestion),
        content: Text(t.richPasteBody),
        actions: [
          TextButton(
            key: const ValueKey('rich-paste-no'),
            onPressed: () => Navigator.of(context).pop(false),
            child: ActionWords(Icons.close, Text(t.no)),
          ),
          FilledButton(
            key: const ValueKey('rich-paste-yes'),
            onPressed: () => Navigator.of(context).pop(true),
            child: ActionWords(Icons.check, Text(t.yes)),
          ),
        ],
      ),
    );
  }

  /// Puts [text] in place of the selection, the cursor after it: as the
  /// [user]'s change, which formats its task list items, or, for the
  /// words of No, as it is, the text kept plain.
  void _putPasted(String text, {required bool user}) {
    final value = widget.controller.value;
    final selection = value.selection.isValid
        ? value.selection
        : TextSelection.collapsed(offset: value.text.length);
    final next = TextEditingValue(
      text: value.text.replaceRange(selection.start, selection.end, text),
      selection: TextSelection.collapsed(offset: selection.start + text.length),
    );
    final editable = user ? _editable() : null;
    if (editable == null) {
      widget.controller.value = next;
      return;
    }
    editable.userUpdateTextEditingValue(next, SelectionChangedCause.toolbar);
  }

  /// The field with Ctrl+V's paste as [_paste] has it, where a paste may
  /// be rich.
  Widget _pasting(Widget field) => _rich == null
      ? field
      : Actions(actions: {PasteTextIntent: _RichPaste(this)}, child: field);

  /// Applies [edit] of the bar to the selection, or to the cursor, and
  /// selects what it gives; a change makes the text formatted.
  void _format(
    MarkdownChange Function(String text, int start, int end) edit, {
    TextSelection? at,
  }) {
    final controller = _formatting;
    if (controller == null) return;
    final value = controller.value;
    final text = value.text;
    final selection = at ?? value.selection;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    final change = edit(
      text,
      start.clamp(0, text.length),
      end.clamp(0, text.length),
    );
    if (change.text == text && change.start == start && change.end == end) {
      return;
    }
    if (_selecting) setState(() => _selecting = false);
    final next = TextEditingValue(
      text: change.text,
      selection: TextSelection(
        baseOffset: change.start,
        extentOffset: change.end,
      ),
    );
    final editable = _editable();
    // A format is a step of its own for Undo (obf-1051).
    EditHistory.wholeStep(context, () {
      if (editable == null) {
        controller.value = next;
      } else {
        editable.userUpdateTextEditingValue(
          next,
          SelectionChangedCause.toolbar,
        );
      }
    });
    if (change.text != text && !controller.markdown) {
      _becomeFormatted(controller);
    }
  }

  /// What Code of the bar does: with the formats of lines, a selection
  /// over more than one line, the cursor on an empty line, or either in a
  /// code block makes or takes off a code block ([Markdown.codeBlock]),
  /// the cursor in a new one's first line; else the selection or the word
  /// at the cursor becomes inline code or stops being it.
  MarkdownChange _codeOf(
    String text,
    int start,
    int end, {
    required bool inBlock,
  }) {
    bool isBreak(int at) =>
        text.codeUnitAt(at) == 0x0A || text.codeUnitAt(at) == 0x0D;
    final (s, e) = start <= end ? (start, end) : (end, start);
    final lines = text.substring(s, e).contains(RegExp(r'\r|\n'));
    final empty =
        s == e &&
        (s == 0 || isBreak(s - 1)) &&
        (s == text.length || isBreak(s));
    if (widget.lineFormats && (lines || empty || inBlock)) {
      final change = Markdown.codeBlock(text, start, end);
      // A new block of lines puts the cursor in its first line.
      if (inBlock) return change;
      return (text: change.text, start: change.start, end: change.start);
    }
    return Markdown.toggle(text, start, end, MarkdownSpanKind.code);
  }

  /// Asks for the address of a link on the selection or the word at the
  /// cursor, the one there already offered for change.
  Future<void> _link(String? current) async {
    final selection = widget.controller.selection;
    final address = await askLinkAddress(context, current);
    if (!mounted || address == null) return;
    _focus.requestFocus();
    _format(
      (text, start, end) => Markdown.link(text, start, end, address),
      at: selection,
    );
  }

  /// Asks which of the app's pages, Areas, Topics or Notes an app link
  /// on the selection or the word at the cursor opens (#261); without
  /// either, the link goes in with the target's name.
  Future<void> _linkTo(LinkPick pick) async {
    final selection = widget.controller.selection;
    final target = await pick(context);
    if (!mounted || target == null) return;
    _focus.requestFocus();
    _format(
      (text, start, end) =>
          Markdown.link(text, start, end, target.link.url, label: target.label),
      at: selection,
    );
  }

  /// A menu of [items] at [at] (global), where the finger is.
  Future<V?> _menuAt<V>(Offset at, List<PopupMenuEntry<V>> items) async {
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) return null;
    return showMenu<V>(
      context: context,
      position: RelativeRect.fromRect(
        overlay.globalToLocal(at) & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: items,
    );
  }

  /// The bar's buttons not shown for want of room, in a menu at [at].
  Future<void> _more(Offset at, List<_Format> formats) async {
    final picked = await _menuAt<_Format>(at, [
      for (final format in formats)
        PopupMenuItem(
          key: ValueKey('${format.key}-more'),
          value: format,
          enabled: format.enabled,
          child: ActionRow(
            icon: SizedBox(width: 32, child: format.icon(context)),
            words: Text(format.label),
            trailing: format.active ? const Icon(Icons.check, size: 20) : null,
          ),
        ),
    ]);
    if (!mounted || picked == null) return;
    _focus.requestFocus();
    // A button with choices opens them where ⋮ was.
    if (picked.pick case final pick?) {
      pick(at);
    } else {
      picked.run?.call();
    }
  }

  /// Offers the text colours at [at], [current] ticked, and puts the
  /// one picked on the selection or the word at the cursor; No colour
  /// takes it off (ADR 0059).
  Future<void> _pickColour(Offset at, MarkdownColour? current) async {
    final t = context.t;
    final selection = widget.controller.selection;
    final brightness = Theme.of(context).brightness;
    Widget swatch(MarkdownColour? colour) => colour == null
        ? const Icon(Icons.format_color_reset)
        : Icon(Icons.circle, color: textColour(colour, brightness));
    final picked = await _menuAt<({MarkdownColour? colour})>(at, [
      for (final colour in [...MarkdownColour.values, null])
        PopupMenuItem(
          key: ValueKey('format-colour-${colour?.name ?? 'none'}'),
          value: (colour: colour),
          child: _Choice(
            leading: swatch(colour),
            label: colour == null ? t.noColour : _colourName(t, colour),
            chosen: colour == current,
          ),
        ),
    ]);
    if (!mounted) return;
    // Back to typing, also when nothing was picked.
    _focus.requestFocus();
    if (picked == null) return;
    _format(
      (text, start, end) => Markdown.colour(text, start, end, picked.colour),
      at: selection,
    );
  }

  /// Offers the highlights at [at], [current] ticked, and puts the one
  /// picked on the selection or the word at the cursor; No highlight
  /// takes it off (ADR 0059, obf-1182).
  Future<void> _pickHighlight(Offset at, MarkdownHighlight? current) async {
    final t = context.t;
    final selection = widget.controller.selection;
    final brightness = Theme.of(context).brightness;
    Widget swatch(MarkdownHighlight? highlight) => highlight == null
        ? const Icon(Icons.format_color_reset)
        : Icon(Icons.circle, color: highlightColour(highlight, brightness));
    final picked = await _menuAt<({MarkdownHighlight? highlight})>(at, [
      for (final highlight in [...MarkdownHighlight.values, null])
        PopupMenuItem(
          key: ValueKey('format-highlight-${highlight?.name ?? 'none'}'),
          value: (highlight: highlight),
          child: _Choice(
            leading: swatch(highlight),
            label: highlight == null
                ? t.noHighlight
                : _highlightName(t, highlight),
            chosen: highlight == current,
          ),
        ),
    ]);
    if (!mounted) return;
    // Back to typing, also when nothing was picked.
    _focus.requestFocus();
    if (picked == null) return;
    _format(
      (text, start, end) =>
          Markdown.highlight(text, start, end, picked.highlight),
      at: selection,
    );
  }

  /// Offers the kinds of a line at [at], [current] ticked, and makes
  /// every line the selection touches one of the kind picked; Normal
  /// text takes the line format off (obf-1189).
  Future<void> _pickLineKind(Offset at, MarkdownBlockKind? current) async {
    final t = context.t;
    final selection = widget.controller.selection;
    final picked = await _menuAt<MarkdownBlockKind>(at, [
      for (final kind in _lineKinds)
        PopupMenuItem(
          key: ValueKey('format-line-${_lineKindKey(kind)}'),
          value: kind,
          child: _Choice(
            leading: _lineKindIcon(kind),
            label: _lineKindName(t, kind),
            chosen: kind == current,
          ),
        ),
    ]);
    if (!mounted) return;
    // Back to typing, also when nothing was picked.
    _focus.requestFocus();
    if (picked == null) return;
    _format((text, start, end) {
      // Read as toggleLine reads it, also in a text not formatted yet.
      final first = _lineAt(text, start);
      final blocks = _blocks(text);
      final kinds = first < blocks.length
          ? _FormatsAt.lineKindsOf(text, blocks, start, end, first: first)
          : const {MarkdownBlockKind.paragraph};
      // Lines of that kind already stay so: toggleLine would take it off.
      if (kinds.length == 1 && kinds.single == picked) {
        return (text: text, start: start, end: end);
      }
      return Markdown.toggleLine(text, start, end, picked);
    }, at: selection);
  }

  /// Offers the font sizes at [at], [current] ticked, and puts the one
  /// picked on the selection or the word at the cursor; Normal takes it
  /// off (ADR 0059).
  Future<void> _pickSize(Offset at, MarkdownSize? current) async {
    final t = context.t;
    final selection = widget.controller.selection;
    final shown = Theme.of(context).textTheme.bodyLarge?.fontSize ?? 16;
    final picked = await _menuAt<({MarkdownSize? size})>(at, [
      for (final size in [
        MarkdownSize.small,
        null,
        MarkdownSize.large,
        MarkdownSize.veryLarge,
      ])
        PopupMenuItem(
          key: ValueKey('format-size-${size?.mark ?? 'normal'}'),
          value: (size: size),
          child: _Choice(
            label: switch (size) {
              MarkdownSize.small => t.formatSizeSmall,
              null => t.formatSizeNormal,
              MarkdownSize.large => t.formatSizeLarge,
              MarkdownSize.veryLarge => t.formatSizeVeryLarge,
            },
            // Each in its size.
            style: TextStyle(fontSize: shown * (size?.scale ?? 1)),
            chosen: size == current,
          ),
        ),
    ]);
    if (!mounted) return;
    // Back to typing, also when nothing was picked.
    _focus.requestFocus();
    if (picked == null) return;
    _format(
      (text, start, end) => Markdown.size(text, start, end, picked.size),
      at: selection,
    );
  }

  /// The doodles whose words the selection, or the cursor, lies in
  /// (obf-1184), read from those of the text found once for it.
  List<MarkdownDoodle> _doodlesHere(TagTextController? controller) {
    if (controller == null) return const [];
    final all = controller.doodles;
    final selection = controller.selection;
    if (all.isEmpty || !selection.isValid) return const [];
    return [
      for (final doodle in all)
        if (doodle.anchors.any(
          (a) =>
              a.contentStart <= selection.start &&
              selection.end <= a.contentEnd,
        ))
          doodle,
    ];
  }

  /// Ring: a ring around the selection or the word at the cursor; in the
  /// words of a ring, that ring taken off, the innermost of them.
  void _ring(List<MarkdownDoodle> here) {
    final ring = here.whereType<MarkdownRing>().lastOrNull;
    if (ring == null) {
      _format(MarkdownDoodles.ring);
    } else {
      _format((text, _, _) => MarkdownDoodles.remove(text, ring));
    }
  }

  /// Arrow: the selection or the word at the cursor is its start, and
  /// the next tap or selection its end. In the words of an arrow's start
  /// or end, a menu at [at], the finger, offers a new arrow from them and
  /// to take off each arrow there.
  Future<void> _arrow(Offset at, List<MarkdownArrow> here) async {
    final controller = _formatting;
    if (controller == null) return;
    final selection = controller.selection;
    if (here.isEmpty) {
      _startArrow(selection);
      return;
    }
    final t = context.t;
    final text = controller.text;
    final picked = await _menuAt<({MarkdownArrow? arrow})>(at, [
      PopupMenuItem(
        key: const ValueKey('doodle-arrow-new'),
        value: (arrow: null),
        child: ActionWords(Icons.arrow_right_alt, Text(t.doodleArrowNew)),
      ),
      for (final arrow in here)
        PopupMenuItem(
          key: ValueKey('doodle-arrow-remove-${arrow.number}'),
          value: (arrow: arrow),
          child: ActionWords(
            Icons.delete_outline,
            Text(
              _inWords(arrow.from, selection)
                  ? t.doodleRemoveArrowTo(_wordsOf(text, arrow.to))
                  : t.doodleRemoveArrowFrom(_wordsOf(text, arrow.from)),
            ),
          ),
        ),
    ]);
    if (!mounted) return;
    // Back to typing, also when nothing was picked.
    _focus.requestFocus();
    // A text changed meanwhile is not the one the menu was for.
    if (picked == null || controller.text != text) return;
    switch (picked.arrow) {
      case final arrow?:
        _format(
          (text, _, _) => MarkdownDoodles.remove(text, arrow),
          at: selection,
        );
      case null:
        _startArrow(selection);
    }
  }

  /// Whether [selection] lies in the words of [anchor].
  static bool _inWords(MarkdownAnchor anchor, TextSelection selection) =>
      anchor.contentStart <= selection.start &&
      selection.end <= anchor.contentEnd;

  /// The words of [anchor] of [text] as they show, cut short when long.
  static String _wordsOf(String text, MarkdownAnchor anchor) {
    // Covered text in them as dots (obf-1190).
    final words = coveredVisible(
      TextFormats.markdown,
      text.substring(anchor.contentStart, anchor.contentEnd),
    ).trim();
    final cut = words.characters;
    return cut.length <= 24 ? words : '${cut.take(23)}…';
  }

  /// Starts drawing an arrow from [from]: the bar shows what to do next
  /// until its end is tapped, or Cancel.
  void _startArrow(TextSelection from) {
    final controller = _formatting;
    if (controller == null || !from.isValid) return;
    setState(() {
      _selecting = false;
      _arrowFrom = from;
      _arrowText = controller.text;
    });
  }

  /// Stops drawing an arrow, nothing drawn.
  void _cancelArrow() {
    if (_arrowFrom == null) return;
    if (!mounted) {
      _arrowFrom = null;
      _arrowText = null;
      return;
    }
    setState(() {
      _arrowFrom = null;
      _arrowText = null;
    });
  }

  /// The arrow being drawn ends at the words now selected, or at the cursor;
  /// words it cannot end at, such as its start's, leave it waiting.
  void _endArrow() {
    final controller = _formatting;
    final from = _arrowFrom;
    if (!mounted || controller == null || from == null) return;
    final text = controller.text;
    final to = controller.selection;
    if (text != _arrowText || !to.isValid) return;
    final change = MarkdownDoodles.arrow(
      text,
      from.start,
      from.end,
      to.start,
      to.end,
    );
    if (change.text == text) return;
    setState(() {
      _arrowFrom = null;
      _arrowText = null;
    });
    _format((_, _, _) => change, at: to);
  }

  /// The field's own editable text, which tells the keyboard of a moved
  /// cursor as a key press would.
  EditableTextState? _editable() {
    EditableTextState? found;
    void visit(Element element) {
      if (found != null) return;
      if (element is StatefulElement && element.state is EditableTextState) {
        found = element.state as EditableTextState;
        return;
      }
      element.visitChildren(visit);
    }

    _field.currentContext?.visitChildElements(visit);
    return found;
  }

  /// Moves the selection to [next]. A composing word the selection leaves
  /// is finished, as the controller does when its selection is set.
  void _select(TextSelection next) {
    final value = widget.controller.value;
    final composing = value.composing;
    final keeps =
        composing.isValid &&
        next.start >= composing.start &&
        next.end <= composing.end;
    final moved = value.copyWith(
      selection: next,
      composing: keeps ? composing : TextRange.empty,
    );
    final editable = _editable();
    _stepping = true;
    try {
      if (editable == null) {
        widget.controller.value = moved;
        return;
      }
      editable.userUpdateTextEditingValue(
        moved,
        SelectionChangedCause.keyboard,
      );
    } finally {
      _stepping = false;
    }
    if (_selecting && !next.isCollapsed) {
      editable.showToolbar();
    } else {
      editable.hideToolbar();
    }
  }

  /// One step of ◀ ([forward] false) or ▶; whether the cursor moved.
  bool _step({required bool forward}) {
    final value = widget.controller.value;
    final text = value.text;
    final selection = value.selection;
    if (!selection.isValid) return false;
    final TextSelection next;
    final int passed;
    if (_selecting) {
      final extent = selection.extentOffset;
      final to = forward
          ? graphemeAfter(text, extent)
          : graphemeBefore(text, extent);
      if (to == extent) return false;
      next = TextSelection(baseOffset: _anchor, extentOffset: to);
      passed = forward ? extent : to;
    } else if (!selection.isCollapsed) {
      next = TextSelection.collapsed(
        offset: forward ? selection.end : selection.start,
      );
      passed = -1;
    } else {
      final at = selection.baseOffset;
      // A table is gone into, its grid edited, rather than passed.
      for (final table in _grids ? _tables : const <MarkdownTable>[]) {
        if (at == (forward ? table.start : table.end)) {
          _enterTable(_indexOf(table), atEnd: !forward);
          return false;
        }
      }
      final to = forward ? graphemeAfter(text, at) : graphemeBefore(text, at);
      if (to == at) return false;
      next = TextSelection.collapsed(offset: to);
      passed = forward ? at : to;
    }
    final was = selection.extentOffset;
    _select(next);
    // A table or an image is passed as one block.
    final now = widget.controller.selection.extentOffset;
    final block = _embeds
        .where(
          (t) => t.start == math.min(was, now) && t.end == math.max(was, now),
        )
        .firstOrNull;
    if (block != null || passed >= 0) _announce(text, passed, block: block);
    return true;
  }

  /// Tells a screen reader the character the cursor passed, or that it
  /// passed a table or an image, [block].
  void _announce(String text, int at, {MarkdownEmbed? block}) {
    if (!MediaQuery.accessibleNavigationOf(context)) return;
    final t = context.t;
    final grapheme = block != null
        ? ''
        : text.substring(at, graphemeAfter(text, at));
    final spoken = switch (grapheme) {
      _ when block is MarkdownTable => t.formatTable,
      _ when block is MarkdownImage => t.formatImage,
      '\n' => t.cursorNewLine,
      ' ' || '\t' => t.cursorSpace,
      _ => grapheme,
    };
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        spoken,
        Directionality.of(context),
      ),
    );
  }

  void _press({required bool forward}) {
    _stopRepeat();
    _repeatPause = TwoRowTextField.firstRepeat;
    _repeat = Timer(
      TwoRowTextField.holdDelay,
      () => _repeating(forward: forward),
    );
    // Going into a table's grid stops the repeat.
    _step(forward: forward);
  }

  /// Each repeat comes a little sooner than the one before.
  void _repeating({required bool forward}) {
    if (!mounted || !_step(forward: forward)) return;
    final pause = _repeatPause;
    _repeatPause = Duration(
      microseconds: math.max(
        TwoRowTextField.fastestRepeat.inMicroseconds,
        (pause.inMicroseconds * 0.8).round(),
      ),
    );
    _repeat = Timer(pause, () => _repeating(forward: forward));
  }

  void _stopRepeat() {
    _repeat?.cancel();
    _repeat = null;
  }

  /// A long press on the bottom row starts selecting where the cursor is,
  /// or ends it with the cursor at the moving end; it never moves the
  /// cursor by itself.
  void _toggleSelecting() {
    final value = widget.controller.value;
    if (!value.selection.isValid) return;
    if (_selecting) {
      setState(() => _selecting = false);
      _select(TextSelection.collapsed(offset: value.selection.extentOffset));
    } else {
      setState(() {
        _selecting = true;
        _anchor = value.selection.baseOffset;
        _selectingText = value.text;
      });
    }
  }

  /// A tap in the top row: the cursor went where the finger was (#312),
  /// and selecting in the bottom row ends.
  void _tapped() {
    if (_selecting) setState(() => _selecting = false);
    // A tap on covered text shows it, also where the cursor already was
    // (obf-1190).
    if (widget.controller case final TagTextController controller) {
      controller.uncover();
    }
  }

  bool get _inserts => widget.boxes && !widget.readOnly && !_code;

  String? _blocksText;
  List<MarkdownBlock> _blocksOf = const [];

  /// The Markdown blocks of [text], parsed once for each text: a move of
  /// the cursor alone reads the ones it had.
  List<MarkdownBlock> _blocks(String text) {
    if (text != _blocksText) {
      _blocksOf = Markdown.parse(text);
      _blocksText = text;
    }
    return _blocksOf;
  }

  /// Tells [TwoRowTextField.onBox] of the box at [at] (global), if
  /// there is one there; whether there was.
  bool _tappedBox(Offset at) {
    final onBox = widget.onBox;
    if (onBox == null) return false;
    final editable = _editable()?.renderEditable;
    if (editable == null) return false;
    final local = editable.globalToLocal(at);
    final embeds = _embeds;
    for (final box in TextBoxes.find(widget.controller.text)) {
      // A table's boxes are ticked full screen; an image's line is its
      // photo.
      if (embeds.any((t) => box.start >= t.start && box.end <= t.end)) {
        continue;
      }
      final rects = editable.getBoxesForSelection(
        TextSelection(baseOffset: box.start, extentOffset: box.end),
      );
      if (rects.any((rect) => rect.toRect().inflate(4).contains(local))) {
        onBox(box.start, at);
        return true;
      }
    }
    return false;
  }

  /// The tables the field draws as grids.
  List<MarkdownTable> get _tables => switch (widget.controller) {
    final TagTextController controller => controller.tables,
    _ => const <MarkdownTable>[],
  };

  /// The images the field draws in place of their lines (obf-1183).
  List<MarkdownImage> get _images => switch (widget.controller) {
    final TagTextController controller => controller.images,
    _ => const <MarkdownImage>[],
  };

  /// The tables and images the cursor passes as one block each.
  List<MarkdownEmbed> get _embeds => [..._tables, ..._images];

  /// An edit deletes a table with words in its cells: once confirmed,
  /// the field holds [whole], the table gone.
  void _askDeleteTable(TextEditingValue whole) {
    if (_askingDelete) return;
    _askingDelete = true;
    final before = widget.controller.text;
    unawaited(
      Future(() async {
        final bool sure;
        try {
          if (!mounted) return;
          sure = await confirmTableDelete(context);
        } finally {
          _askingDelete = false;
        }
        if (!mounted || !sure) return;
        // A text changed meanwhile is not the one it was asked for.
        if (widget.controller.text != before) return;
        widget.controller.value = whole;
        _focus.requestFocus();
      }),
    );
  }

  /// Where [table] is among the tables of the text.
  int _indexOf(MarkdownTable table) =>
      MarkdownTables.all(widget.controller.text)
          .indexWhere((t) => t.start == table.start);

  /// The grid of the table [index] of the text, [table], in [style].
  Widget _gridOf(int index, MarkdownTable table, TextStyle? style) {
    final controller = widget.controller;
    return TableGrid(
      key: _gridKeys.putIfAbsent(index, () => GlobalKey<TableGridState>()),
      text: controller.text,
      table: table,
      style: style,
      ticking: switch (controller) {
        final TagTextController controller => controller.boxes,
        _ => null,
      },
      found: switch (controller) {
        final TagTextController controller => controller.found,
        _ => null,
      },
      bar: widget.bar,
      focusParent: _scope,
      onChange: _writeTable,
      onLeave: ({required forward}) => _leaveTable(index, forward: forward),
      onShowLines: () => _showLines(index),
    );
  }

  /// The grids and images drawn now, which take their own taps.
  List<RenderBox> _gridBoxes() => [
    for (final key in <GlobalKey>[..._gridKeys.values, ..._imageKeys.values])
      if (key.currentContext?.findRenderObject() case final RenderBox box) box,
  ];

  /// The image [index] of the text, [image], in [style]: a tap on it opens
  /// its menu where the field formats its text, else its photo full
  /// screen.
  Widget _pictureOf(int index, MarkdownImage image, TextStyle? style) {
    final photos = switch (widget.controller) {
      final TagTextController controller => controller.photos,
      _ => const <String>[],
    };
    return TextImage(
      key: _imageKeys.putIfAbsent(index, GlobalKey.new),
      image: image,
      photos: photos,
      style: style,
      onTap: _formatting != null
          ? (at) => unawaited(_imageMenu(image, at))
          : image.shows(photos)
          ? (_) => unawaited(viewPhoto(context, image.photo))
          : null,
    );
  }

  /// The menu of [image] at [at], the finger: Open, Move up, Move down
  /// and Remove from the text, which leaves its photo beside the text.
  Future<void> _imageMenu(MarkdownImage image, Offset at) async {
    final controller = _formatting;
    if (controller == null) return;
    final text = controller.text;
    final up = MarkdownImages.moveUp(text, image.start);
    final down = MarkdownImages.moveDown(text, image.start);
    final picked = await showTextImageMenu(
      context,
      at,
      open: image.shows(controller.photos),
      up: up.text != text,
      down: down.text != text,
    );
    if (!mounted || picked == null) return;
    // A text changed meanwhile is not the one the menu was for.
    if (controller.text != text) return;
    switch (picked) {
      case TextImageAction.open:
        await viewPhoto(context, image.photo);
      case TextImageAction.up:
        _writeImage(controller, up);
      case TextImageAction.down:
        _writeImage(controller, down);
      case TextImageAction.remove:
        _writeImage(controller, MarkdownImages.remove(text, image.start));
    }
  }

  /// The bar's Image: asks [TwoRowTextField.onImage] at [at], the finger,
  /// which photos to place, and puts each in at the cursor as it was, on
  /// a line of its own, one after the other.
  Future<void> _image(Offset at) async {
    final onImage = widget.onImage;
    final controller = _formatting;
    if (onImage == null || controller == null) return;
    final before = controller.value;
    final photos = await onImage(at);
    if (!mounted) return;
    // Back to typing, also when nothing was picked.
    _focus.requestFocus();
    if (photos.isEmpty) return;
    // Where the cursor was, unless the text changed meanwhile.
    final value = controller.text == before.text ? before : controller.value;
    var text = value.text;
    var cursor = (value.selection.isValid ? value.selection.start : text.length)
        .clamp(0, text.length);
    for (final photo in photos) {
      final change = MarkdownImages.insert(text, cursor, photo);
      text = change.text;
      cursor = change.start;
    }
    _writeImage(controller, (text: text, start: cursor, end: cursor));
  }

  /// Writes [change] of the text's images into the field, the cursor
  /// where it puts it, as one step to undo; a plain text becomes
  /// formatted.
  void _writeImage(TagTextController controller, MarkdownChange change) {
    if (change.text == controller.text) return;
    if (_selecting) setState(() => _selecting = false);
    EditHistory.wholeStep(context, () {
      controller.value = TextEditingValue(
        text: change.text,
        selection: TextSelection.collapsed(offset: change.start),
      );
    });
    if (!controller.markdown) _becomeFormatted(controller);
  }

  /// Writes [change] of a table's grid into the field, the cursor after
  /// the table, as one step to undo.
  GridWritten _writeTable(MarkdownChange change) {
    final controller = widget.controller;
    final index = MarkdownTables.all(change.text)
        .indexWhere((table) => table.start == change.start);
    controller.value = TextEditingValue(
      text: change.text,
      selection: TextSelection.collapsed(offset: change.end),
    );
    // Found again as the same one of the tables of the text now.
    final now = MarkdownTables.all(controller.text);
    return (
      text: controller.text,
      at: index >= 0 && index < now.length ? now[index].start : change.start,
    );
  }

  /// Starts editing the table [index] in its grid: from before it at the
  /// start of its first cell, [atEnd] from after it at the end of its
  /// last; [later], once its grid is drawn.
  void _enterTable(int index, {required bool atEnd, bool later = false}) {
    _stopRepeat();
    if (_selecting) setState(() => _selecting = false);
    void start() {
      if (!mounted) return;
      final table = MarkdownTables.all(widget.controller.text)
          .elementAtOrNull(index);
      if (table == null) return;
      _gridKeys[index]?.currentState?.edit(
        atEnd
            ? (row: table.rows.length - 1, column: table.columns - 1)
            : (row: 0, column: 0),
        atEnd: atEnd,
      );
    }

    if (later) {
      WidgetsBinding.instance.addPostFrameCallback((_) => start());
    } else {
      start();
    }
  }

  /// The cursor left the grid of the table [index]: it goes on in the
  /// text after it or, not [forward], before it.
  void _leaveTable(int index, {required bool forward}) {
    final controller = widget.controller;
    final table = MarkdownTables.all(controller.text).elementAtOrNull(index);
    if (table != null) {
      controller.selection = TextSelection.collapsed(
        offset: forward ? table.end : table.start,
      );
    }
    _focus.requestFocus();
  }

  /// Shows the table [index] as its lines, the cursor at their start.
  void _showLines(int index) {
    final controller = _formatting;
    if (controller == null) return;
    final table = MarkdownTables.all(controller.text).elementAtOrNull(index);
    if (table == null) return;
    controller.selection = TextSelection.collapsed(offset: table.start);
    controller.rawTable = index;
    _focus.requestFocus();
  }

  /// Shows the table shown as its lines as a grid again.
  void _showGrid() => _formatting?.rawTable = null;

  /// A key of the field: an arrow that would step onto a table goes into
  /// its grid instead, from before it at its first cell, from after it at
  /// its last.
  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if ((event is! KeyDownEvent && event is! KeyRepeatEvent) || !_grids) {
      return KeyEventResult.ignored;
    }
    final keys = HardwareKeyboard.instance;
    if (keys.isShiftPressed ||
        keys.isControlPressed ||
        keys.isAltPressed ||
        keys.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final value = widget.controller.value;
    final selection = value.selection;
    if (!selection.isValid || !selection.isCollapsed) {
      return KeyEventResult.ignored;
    }
    final at = selection.baseOffset;
    final line = Markdown.lineAt(value.text, at);
    final key = event.logicalKey;
    for (final table in _tables) {
      final bool? atEnd = switch (key) {
        LogicalKeyboardKey.arrowRight when at == table.start => false,
        LogicalKeyboardKey.arrowDown
            when at == table.start || line == table.firstLine - 1 =>
          false,
        LogicalKeyboardKey.arrowLeft when at == table.end => true,
        LogicalKeyboardKey.arrowUp
            when at == table.end || line == table.lastLine + 1 =>
          true,
        _ => null,
      };
      if (atEnd == null) continue;
      _enterTable(_indexOf(table), atEnd: atEnd);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// The table button: a table shown as its lines shows as a grid again;
  /// the table at the cursor is gone into; else a new one goes in at the
  /// cursor, its first cell edited.
  void _table() {
    final controller = _formatting;
    if (controller == null) return;
    if (controller.rawTable != null) {
      _showGrid();
      return;
    }
    final value = controller.value;
    final text = value.text;
    final cursor = (value.selection.isValid ? value.selection.start : 0).clamp(
      0,
      text.length,
    );
    if (MarkdownTables.at(text, cursor) case final table?) {
      _enterTable(_indexOf(table), atEnd: cursor >= table.end);
      return;
    }
    final change = MarkdownTables.insert(text, cursor);
    _format((_, _, _) => change);
    // The first format keeps the text at once, its new boxes with their
    // ids (ADR 0035), which moves the table: it is found again as the
    // same one of the tables of the text now.
    final index = MarkdownTables.all(change.text)
        .indexWhere((table) => table.start == change.start);
    if (index < 0) return;
    _enterTable(index, atEnd: false, later: true);
  }

  /// Puts ☐ in at the cursor, also in the middle of a word, or before
  /// the selection; the cursor or the selection stays after it.
  void _insertBox() {
    final value = widget.controller.value;
    final text = value.text;
    final at = (value.selection.isValid ? value.selection.start : text.length)
        .clamp(0, text.length);
    final next = text.replaceRange(at, at, BoxState.open.glyph);
    _replace(value, next, at);
  }

  /// Writes [next] into the field as typing would, the selection's ends
  /// at or after [from] moved by what the text grew.
  void _replace(TextEditingValue value, String next, int from) {
    final grew = next.length - value.text.length;
    final selection = value.selection.isValid
        ? value.selection
        : TextSelection.collapsed(offset: value.text.length);
    int moved(int offset) =>
        (offset >= from ? offset + grew : offset).clamp(0, next.length);
    final changed = TextEditingValue(
      text: next,
      selection: selection.copyWith(
        baseOffset: moved(selection.baseOffset),
        extentOffset: moved(selection.extentOffset),
      ),
    );
    final editable = _editable();
    if (editable == null) {
      widget.controller.value = changed;
      return;
    }
    editable.userUpdateTextEditingValue(changed, SelectionChangedCause.toolbar);
  }

  /// The toolbar above a selection in place of the system's menu
  /// (obf-1055): Copy, [TwoRowTextField.selectionItems], Paste and
  /// Search, then Delete for a selection that may change.
  Widget _menu(BuildContext context, EditableTextState editable) {
    final value = editable.textEditingValue;
    final selection = value.selection;
    final controller = widget.controller;
    final selected = selection.isValid && !selection.isCollapsed;
    final words = selected
        ? selectionWords(
            selection.textInside(value.text),
            controller is TagTextController && controller.markdown
                ? TextFormats.markdown
                : TextFormats.plain,
          )
        : '';
    // A long press on an empty spot selects its line break: Paste puts
    // in what it holds there, the line break kept.
    final system = [
      for (final item in editable.contextMenuButtonItems)
        if (selected &&
            words.isEmpty &&
            item.type == ContextMenuButtonType.paste)
          item.copyWith(
            onPressed: () {
              editable.userUpdateTextEditingValue(
                value.copyWith(
                  selection: TextSelection.collapsed(offset: selection.start),
                ),
                SelectionChangedCause.toolbar,
              );
              item.onPressed?.call();
            },
          )
        else
          item,
    ];
    // Paste may be rich (obf-1174).
    final pasting = _rich == null
        ? system
        : [
            for (final item in system)
              if (item.type == ContextMenuButtonType.paste)
                item.copyWith(
                  onPressed: () {
                    final plain = item.onPressed;
                    editable.hideToolbar();
                    unawaited(_paste(() => plain?.call()));
                  },
                )
              else
                item,
          ];
    return selectionToolbar(
      context,
      anchors: editable.contextMenuAnchors,
      system: pasting,
      words: words,
      hide: editable.hideToolbar,
      // The menu is built in the overlay: the field's own place knows
      // the Note it is in.
      onSearch: SelectionSearchScope.of(this.context),
      extra: [
        if (!widget.readOnly && words.isNotEmpty)
          ContextMenuButtonItem(
            label: context.t.delete,
            onPressed: () {
              if (_selecting) setState(() => _selecting = false);
              editable.userUpdateTextEditingValue(
                value.replaced(selection, ''),
                SelectionChangedCause.toolbar,
              );
              editable.hideToolbar();
            },
          ),
      ],
      // Right after Copy, so a narrow phone shows it, not its ⋮.
      lead: [
        for (final item
            in widget.selectionItems?.call(value) ??
                const <ContextMenuButtonItem>[])
          item.copyWith(
            onPressed: () {
              editable.hideToolbar();
              item.onPressed?.call();
            },
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // Hidden or small marks must not make a line lower than the text,
    // also where it is only read.
    final controller = widget.controller;
    final strut = controller is TagTextController && controller.markdown
        ? formattedStrut(
            widget.style ??
                Theme.of(context).textTheme.bodyLarge ??
                const TextStyle(),
          )
        : null;
    // What rides on the keyboard must not hide the line being typed.
    final scrollPadding = EdgeInsets.fromLTRB(
      20,
      20,
      20,
      20 +
          TwoRowTextField.above(context, twoRows: widget.twoRows, bar: _hasBar),
    );
    if (!widget.twoRows) {
      // The text typed grows with the Device's text size (#326,
      // obf-1019), the bar on the keyboard does not.
      final field = ContentText(
        child: TextField(
          key: _field,
          controller: widget.controller,
          focusNode: _focus,
          readOnly: widget.readOnly,
          autofocus: widget.autofocus,
          maxLines: null,
          // Code is typed as it is (#213).
          textCapitalization: _code
              ? TextCapitalization.none
              : TextCapitalization.sentences,
          autocorrect: !_code,
          enableSuggestions: !_code,
          style: widget.style,
          strutStyle: strut,
          decoration: widget.decoration,
          onChanged: _userChanged,
          inputFormatters: _formatters,
          contextMenuBuilder: _menu,
          scrollPadding: scrollPadding,
          textInputAction: _nextAction,
          onEditingComplete: _onEditingComplete,
          onSubmitted: _onSubmitted,
          onTap: widget.onBox != null || _formatting != null
              ? () {
                  if (_down case final at?) {
                    _tappedBox(at);
                  }
                }
              : null,
        ),
      );
      final keyed = _keyed(_doodled(_pasting(field)));
      final Widget shown = _code ? _sideways(context, keyed) : keyed;
      final Widget tapped = widget.onBox == null && _formatting == null
          ? shown
          // The field tells its tap, not where it was.
          : Listener(
              onPointerDown: (event) => _down = event.position,
              child: shown,
            );
      final Widget hits = _ownHits
          ? GridHits(grids: _gridBoxes, child: tapped)
          : tapped;
      if (!_hasBar || widget.barHost != null) return hits;
      return OverlayPortal(
        controller: _row,
        overlayChildBuilder: _aboveKeyboard,
        child: hits,
      );
    }
    final field = ContentText(
      child: TextField(
        key: _field,
        controller: widget.controller,
        focusNode: _focus,
        readOnly: widget.readOnly,
        autofocus: widget.autofocus,
        maxLines: null,
        textCapitalization: _code
            ? TextCapitalization.none
            : TextCapitalization.sentences,
        autocorrect: !_code,
        enableSuggestions: !_code,
        style: widget.style,
        strutStyle: strut,
        decoration: widget.decoration,
        onChanged: _userChanged,
        inputFormatters: _formatters,
        magnifierConfiguration: TextMagnifierConfiguration.disabled,
        selectionControls: _handles,
        contextMenuBuilder: _menu,
        scrollPadding: scrollPadding,
        textInputAction: _nextAction,
        onEditingComplete: _onEditingComplete,
        onSubmitted: _onSubmitted,
      ),
    );
    // The field's own gestures would let a sideways drag move the cursor:
    // they are switched off, and these, which drag nothing, take their
    // place. Long-press selection, the handles of a selection and the
    // menu work as in the field.
    final Widget gestures = _gestures.buildGestureDetector(
      behavior: HitTestBehavior.translucent,
      child: _NoPointer(child: _keyed(_doodled(_pasting(field)))),
    );
    final region = TextFieldTapRegion(
      // The grids of the tables take their own taps and drags.
      child: _ownHits ? GridHits(grids: _gridBoxes, child: gestures) : gestures,
    );
    final Widget shown = _code ? _sideways(context, region) : region;
    if (widget.barHost != null) return shown;
    return OverlayPortal(
      controller: _row,
      overlayChildBuilder: _aboveKeyboard,
      child: shown,
    );
  }

  /// [field] with the doodles of its formatted text drawn over it
  /// (obf-1184), drawn anew as its text changes.
  Widget _doodled(Widget field) => switch (widget.controller) {
    final TagTextController controller => ListenableBuilder(
      listenable: controller,
      builder: (context, child) => DoodleLayer(
        doodles: controller.drawnDoodles,
        field: true,
        child: child ?? const SizedBox.shrink(),
      ),
      child: field,
    ),
    _ => field,
  };

  /// [field] with the keys that go into a table's grid ([_key]).
  Widget _keyed(Widget field) => _grids
      ? Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: _key,
          child: field,
        )
      : field;

  /// What ↵ of the keyboard shows and does with [TwoRowTextField.onNext].
  TextInputAction? get _nextAction =>
      widget.onNext == null ? null : TextInputAction.next;

  VoidCallback? get _onEditingComplete => widget.onNext == null ? null : () {};

  ValueChanged<String>? get _onSubmitted => switch (widget.onNext) {
    final next? => (_) => next(),
    null => null,
  };

  /// A Code text's [field] (#213): as wide as its longest line and at
  /// least as the room, on the tint of code, moved sideways.
  Widget _sideways(BuildContext context, Widget field) => DecoratedBox(
    decoration: BoxDecoration(
      color: codeTint(Theme.of(context).colorScheme),
      borderRadius: BorderRadius.circular(4),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        key: const ValueKey('code-sideways'),
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: constraints.maxWidth),
          child: IntrinsicWidth(child: field),
        ),
      ),
    ),
  );

  /// The bar of formats and, in two rows, the bottom row, on the
  /// keyboard while it is open.
  Widget _aboveKeyboard(BuildContext context) {
    final bar = _barShown;
    final row = _rowShown;
    final high =
        (bar ? TwoRowTextField.barHeightOf(context) : 0.0) +
        (row ? TwoRowTextField.rowHeight : 0.0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _ride(high);
    });
    if (!bar && !row) return const SizedBox.shrink();
    return Positioned(
      left: 0,
      right: 0,
      bottom: _keyboard,
      // Part of the field: a tap here keeps the keyboard open.
      child: TextFieldTapRegion(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // While an arrow is drawn, what to do next in the bar's place.
            if (bar && _arrowFrom != null)
              _arrowHint(context)
            else if (bar)
              ListenableBuilder(
                listenable: widget.controller,
                builder: (context, _) => _formatBar(context),
              ),
            if (row) _bottomRow(context),
          ],
        ),
      ),
    );
  }

  /// In the bar's place while an arrow is drawn (obf-1184): what to do
  /// next, and Cancel.
  Widget _arrowHint(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    return Material(
      key: const ValueKey('doodle-arrow-hint'),
      elevation: 3,
      color: theme.colorScheme.surfaceContainer,
      child: SizedBox(
        height: TwoRowTextField.barHeightOf(context),
        child: Row(
          children: [
            const SizedBox(width: 12),
            Icon(Icons.arrow_right_alt, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  t.doodleArrowHint,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ),
            TextButton.icon(
              key: const ValueKey('doodle-arrow-cancel'),
              onPressed: _cancelArrow,
              icon: besideWords(context, const Icon(Icons.close)),
              label: ActionWords(Icons.close, Text(t.cancel)),
            ),
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }

  /// The bar of formats: ☐ first, then each format; those that find no
  /// room go into ⋮ at its end.
  Widget _formatBar(BuildContext context) {
    final t = context.t;
    final controller = _formatting;
    final value = widget.controller.value;
    final at = _FormatsAt.of(
      value,
      markdown: controller?.markdown ?? false,
      blocks: _blocks,
    );
    final here = widget.lineFormats
        ? _doodlesHere(controller)
        : const <MarkdownDoodle>[];
    final arrowsHere = here.whereType<MarkdownArrow>().toList();
    void toggle(MarkdownSpanKind kind) =>
        _format((text, start, end) => Markdown.toggle(text, start, end, kind));
    final formats = [
      for (final action in widget.actions)
        _Format(
          key: action.key,
          label: action.label,
          icon: (_) => Icon(action.icon),
          run: action.run,
        ),
      if (controller?.rawTable != null)
        _Format(
          key: 'table-show-grid',
          label: t.tableShowGrid,
          icon: (_) => const Icon(Icons.grid_on),
          run: _showGrid,
        ),
      if (_inserts && widget.bar)
        _Format(
          key: 'two-row-insert-box',
          label: t.boxInsert,
          icon: (_) => const Icon(Icons.check_box_outline_blank),
          run: _insertBox,
        ),
      if (controller != null && widget.bar) ...[
        _Format(
          key: 'format-bold',
          label: t.formatBold,
          icon: (_) => const Icon(Icons.format_bold),
          toggles: true,
          active: at.spans.contains(MarkdownSpanKind.bold),
          run: () => toggle(MarkdownSpanKind.bold),
        ),
        _Format(
          key: 'format-italic',
          label: t.formatItalic,
          icon: (_) => const Icon(Icons.format_italic),
          toggles: true,
          active: at.spans.contains(MarkdownSpanKind.italic),
          run: () => toggle(MarkdownSpanKind.italic),
        ),
        _Format(
          key: 'format-strike',
          label: t.formatStrike,
          icon: (_) => const Icon(Icons.format_strikethrough),
          toggles: true,
          active: at.spans.contains(MarkdownSpanKind.strike),
          run: () => toggle(MarkdownSpanKind.strike),
        ),
        _Format(
          key: 'format-underline',
          label: t.formatUnderline,
          icon: (_) => const Icon(Icons.format_underlined),
          toggles: true,
          active: at.spans.contains(MarkdownSpanKind.underline),
          run: () => toggle(MarkdownSpanKind.underline),
        ),
        // Before the line formats, so that a narrow phone shows it
        // without ⋮: the backtick is far into its keyboard (#410).
        _Format(
          key: 'format-code',
          label: t.formatCode,
          icon: (_) => const Icon(Icons.code),
          toggles: true,
          active:
              at.spans.contains(MarkdownSpanKind.code) ||
              (widget.lineFormats && at.line == MarkdownBlockKind.code),
          run: () => _format(
            (text, start, end) => _codeOf(
              text,
              start,
              end,
              inBlock: at.line == MarkdownBlockKind.code,
            ),
          ),
        ),
        // One picker for the kind of the lines touched (obf-1189); none
        // in a table's cell.
        if (widget.lineFormats)
          _Format.picker(
            key: 'format-line-kind',
            label: t.formatLineKind,
            icon: (_) => _LineKindButton(kind: at.lineKind),
            active: at.lineKinds.any((k) => k != MarkdownBlockKind.paragraph),
            value: switch (at.lineKinds.length) {
              0 => null,
              1 => _lineKindName(t, at.lineKinds.single),
              _ => t.formatLineMixed,
            },
            // A code block's, a table's or an image's lines take no kind.
            pick: at.lineKinds.isEmpty
                ? null
                : (place) => unawaited(_pickLineKind(place, at.lineKind)),
          ),
        _Format(
          key: 'format-link',
          label: t.formatLink,
          icon: (_) => const Icon(Icons.link),
          toggles: true,
          active: at.url != null,
          run: () => unawaited(_link(at.url)),
        ),
        if (AppLinkScope.pickOf(context) case final pick?)
          _Format(
            key: 'format-link-to',
            label: t.formatLinkTo,
            icon: (_) => const Icon(Icons.add_link),
            run: () => unawaited(_linkTo(pick)),
          ),
        _Format.picker(
          key: 'format-colour',
          label: t.formatColour,
          icon: (_) => const Icon(Icons.format_color_text),
          active: at.colour != null,
          pick: (place) => unawaited(_pickColour(place, at.colour)),
        ),
        _Format.picker(
          key: 'format-highlight',
          label: t.formatHighlight,
          icon: (_) => const Icon(Icons.border_color),
          active: at.highlight != null,
          pick: (place) => unawaited(_pickHighlight(place, at.highlight)),
        ),
        _Format.picker(
          key: 'format-size',
          label: t.formatSize,
          icon: (_) => const Icon(Icons.format_size),
          active: at.size != null,
          pick: (place) => unawaited(_pickSize(place, at.size)),
        ),
        if (widget.lineFormats) ...[
          _Format(
            key: 'format-code-block',
            label: t.formatCodeBlock,
            icon: (_) => const Icon(Icons.data_object),
            toggles: true,
            active: at.line == MarkdownBlockKind.code,
            run: () => _format(Markdown.codeBlock),
          ),
          _Format(
            key: 'format-indent',
            label: t.formatIndent,
            icon: (_) => const Icon(Icons.format_indent_increase),
            run: () => _format(
              (text, start, end) => Markdown.indent(text, start, end),
            ),
          ),
          _Format(
            key: 'format-outdent',
            label: t.formatOutdent,
            icon: (_) => const Icon(Icons.format_indent_decrease),
            run: () => _format(
              (text, start, end) =>
                  Markdown.indent(text, start, end, out: true),
            ),
          ),
          _Format(
            key: 'format-table',
            label: t.formatTable,
            icon: (_) => const Icon(Icons.table_chart_outlined),
            toggles: true,
            active: at.line == MarkdownBlockKind.table,
            run: _table,
          ),
          // Last: it is there only where the field knows the Note's
          // photos (obf-1183), so no other button moves for it.
          if (widget.onImage != null)
            _Format.picker(
              key: 'format-image',
              label: t.formatImage,
              icon: (_) => const Icon(Icons.image_outlined),
              active: at.line == MarkdownBlockKind.image,
              pick: (place) => unawaited(_image(place)),
            ),
          // After it, so that no other button moves for them: doodles on
          // the words of the whole text, not of a table's cell, whose
          // arrows count in the whole text (obf-1184).
          _Format(
            key: 'format-ring',
            label: t.formatRing,
            icon: (_) => const Icon(Icons.circle_outlined),
            toggles: true,
            active: here.any((d) => d is MarkdownRing),
            run: () => _ring(here),
          ),
          _Format.picker(
            key: 'format-arrow',
            label: t.formatArrow,
            icon: (_) => const Icon(Icons.arrow_right_alt),
            active: arrowsHere.isNotEmpty,
            pick: (place) => unawaited(_arrow(place, arrowsHere)),
          ),
          // Last, so that no other button moves for it; not in a table's
          // cell, whose bars would split it, and greyed on a table's line
          // (obf-1190, ADR 0062).
          _Format(
            key: 'format-cover',
            label: t.formatCover,
            icon: (_) => const Icon(Icons.visibility_off_outlined),
            toggles: true,
            active: at.spans.contains(MarkdownSpanKind.covered),
            run: at.line == MarkdownBlockKind.table
                ? null
                : () => toggle(MarkdownSpanKind.covered),
          ),
        ],
      ],
    ];
    return Material(
      key: const ValueKey('format-bar'),
      elevation: 3,
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: SizedBox(
        height: TwoRowTextField.barHeightOf(context),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final room = (constraints.maxWidth / _FormatButton.widthOf(context))
                .floor();
            final fits = formats.length <= room;
            final shown = fits ? formats : formats.take(room - 1).toList();
            final rest = fits ? const <_Format>[] : formats.skip(room - 1);
            return Row(
              children: [
                for (final format in shown) _FormatButton(format: format),
                if (rest.isNotEmpty)
                  _MoreButton(
                    key: const ValueKey('format-more'),
                    label: t.moreFormats,
                    onTap: (at) => unawaited(_more(at, rest.toList())),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _bottomRow(BuildContext context) {
    final t = context.t;
    return Material(
      key: const ValueKey('two-row-bar'),
      elevation: 3,
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      child: SizedBox(
        height: TwoRowTextField.rowHeight,
        child: Row(
          children: [
            _StepButton(
              key: const ValueKey('two-row-back'),
              icon: Icons.arrow_left,
              label: _selecting ? t.selectionBack : t.cursorBack,
              inverted: _selecting,
              onDown: () => _press(forward: false),
              onUp: _stopRepeat,
              onActivate: () => _step(forward: false),
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: widget.controller,
                builder: (context, _) => _CursorLine(
                  value: widget.controller.value,
                  selecting: _selecting,
                  onLongPress: _toggleSelecting,
                  boxes: switch (widget.controller) {
                    final TagTextController controller => controller.boxes,
                    _ => null,
                  },
                  embeds: _embeds,
                  covered: switch (widget.controller) {
                    final TagTextController controller => controller.coveredNow,
                    _ => const [],
                  },
                ),
              ),
            ),
            _StepButton(
              key: const ValueKey('two-row-forward'),
              icon: Icons.arrow_right,
              label: _selecting ? t.selectionForward : t.cursorForward,
              inverted: _selecting,
              onDown: () => _press(forward: true),
              onUp: _stopRepeat,
              onActivate: () => _step(forward: true),
            ),
          ],
        ),
      ),
    );
  }
}

/// The top row's gestures: those of a text field, but a drag moves no
/// cursor.
/// Ctrl+V in a field where a paste may be rich (obf-1174): the field's
/// own paste unless the clipboard's HTML says otherwise.
class _RichPaste extends ContextAction<PasteTextIntent> {
  final _TwoRowTextFieldState state;

  _RichPaste(this.state);

  @override
  Object? invoke(PasteTextIntent intent, [BuildContext? context]) {
    final own = callingAction;
    unawaited(state._paste(() => own?.invoke(intent)));
    return null;
  }
}

class _TopRowGestures extends TextSelectionGestureDetectorBuilder {
  final _TwoRowTextFieldState _field;

  _TopRowGestures(this._field) : super(delegate: _field);

  @override
  void onSingleTapUp(TapDragUpDetails details) {
    // A box opens its menu; the cursor stays where it was.
    if (_field._tappedBox(details.globalPosition)) return;
    super.onSingleTapUp(details);
    _field._tapped();
  }

  @override
  void onDragSelectionStart(TapDragStartDetails details) {}

  @override
  void onDragSelectionUpdate(TapDragUpdateDetails details) {}

  @override
  void onDragSelectionEnd(TapDragEndDetails details) {}
}

/// The key of the editable text inside the top row's field, found rather
/// than given: the field keeps its own.
class _FoundEditable extends GlobalKey<EditableTextState> {
  final EditableTextState? Function() _find;

  const _FoundEditable(this._find) : super.constructor();

  @override
  EditableTextState? get currentState => _find();

  @override
  BuildContext? get currentContext => _find()?.context;

  @override
  Widget? get currentWidget => _find()?.widget;
}

/// Material handles without the one under a lone cursor, so the cursor
/// cannot be dragged; a selection's two handles stay.
class _NoCaretHandle extends MaterialTextSelectionControls
    with TextSelectionHandleControls {
  final TextEditingController controller;

  _NoCaretHandle(this.controller);

  @override
  Size getHandleSize(double textLineHeight) => controller.selection.isCollapsed
      ? Size.zero
      : super.getHandleSize(textLineHeight);

  @override
  Widget buildHandle(
    BuildContext context,
    TextSelectionHandleType type,
    double textHeight, [
    VoidCallback? onTap,
  ]) => type == TextSelectionHandleType.collapsed
      ? const SizedBox.shrink()
      : super.buildHandle(context, type, textHeight, onTap);
}

/// ◀ or ▶: a step on touch, repeating while held; a screen reader
/// activates it as a button. It never takes the focus.
class _StepButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool inverted;
  final VoidCallback onDown;
  final VoidCallback onUp;
  final VoidCallback onActivate;

  const _StepButton({
    super.key,
    required this.icon,
    required this.label,
    required this.inverted,
    required this.onDown,
    required this.onUp,
    required this.onActivate,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: label,
      onTap: onActivate,
      excludeSemantics: true,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => onDown(),
        onPointerUp: (_) => onUp(),
        onPointerCancel: (_) => onUp(),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: inverted ? scheme.primary : null,
              borderRadius: BorderRadius.circular(8),
            ),
            child: SizedBox(
              width: 56,
              height: double.infinity,
              child: Icon(
                icon,
                size: 36,
                color: inverted ? scheme.onPrimary : scheme.primary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A button of the bar of formats: what it shows and says, whether the
/// cursor is in its format, and what it does.
class _Format {
  final String key;
  final String label;
  final Widget Function(BuildContext context) icon;

  /// Whether it is a format the cursor can be in, [active] or not.
  final bool toggles;
  final bool active;

  /// Null while it can do nothing; it shows dimmed then.
  final VoidCallback? run;

  /// For a button that opens its choices in place of [run]: opens them
  /// at [at] (global), where the finger is.
  final void Function(Offset at)? pick;

  /// What a screen reader hears after [label]: the choice shown.
  final String? value;

  const _Format({
    required this.key,
    required this.label,
    required this.icon,
    required this.run,
    this.toggles = false,
    this.active = false,
  }) : pick = null,
       value = null;

  /// A button that opens its choices in a menu at the finger; null
  /// [pick] while it can do nothing.
  const _Format.picker({
    required this.key,
    required this.label,
    required this.icon,
    required this.pick,
    this.active = false,
    this.value,
  }) : run = null,
       toggles = true;

  /// Whether it can do something.
  bool get enabled => run != null || pick != null;
}

/// The formats at the cursor or the selection's start of a formatted
/// text: its line's, the parts it is in, and the address of the link it
/// is in.
class _FormatsAt {
  final MarkdownBlockKind line;
  final Set<MarkdownSpanKind> spans;
  final String? url;

  /// The text colour and the font size shown there, by the rule of
  /// [Markdown.styleAt], read from the blocks parsed already.
  final MarkdownColour? colour;
  final MarkdownSize? size;

  /// The colour of the innermost highlight there, by the rule of
  /// [Markdown.highlightAt], read so too.
  final MarkdownHighlight? highlight;

  /// The kinds of the lines the selection touches, by the rule of
  /// [Markdown.toggleLine]: a selection ending at a line's start leaves
  /// that line out, and a table's, a code block's and an image's lines
  /// have none (obf-1189).
  final Set<MarkdownBlockKind> lineKinds;

  const _FormatsAt(
    this.line,
    this.spans,
    this.url, [
    this.colour,
    this.size,
    this.highlight,
    this.lineKinds = const {MarkdownBlockKind.paragraph},
  ]);

  static const none = _FormatsAt(MarkdownBlockKind.paragraph, {}, null);

  /// The one kind of the lines touched; null for none or several.
  MarkdownBlockKind? get lineKind =>
      lineKinds.length == 1 ? lineKinds.single : null;

  static _FormatsAt of(
    TextEditingValue value, {
    required bool markdown,
    required List<MarkdownBlock> Function(String text) blocks,
  }) {
    final text = value.text;
    if (!markdown) return none;
    final selection = value.selection;
    final start = (selection.isValid ? selection.start : text.length).clamp(
      0,
      text.length,
    );
    final end = (selection.isValid ? selection.end : text.length).clamp(
      start,
      text.length,
    );
    final parsed = blocks(text);
    final line = _lineAt(text, start);
    if (line >= parsed.length) return none;
    final block = parsed[line];
    final spans = <MarkdownSpanKind>{};
    String? url;
    MarkdownColour? colour;
    MarkdownSize? size;
    MarkdownHighlight? highlight;
    void walk(List<MarkdownSpan> parts) {
      for (final span in parts) {
        if (span.kind == MarkdownSpanKind.text) continue;
        if (span.contentStart <= start && end <= span.contentEnd) {
          spans.add(span.kind);
          if (span.kind == MarkdownSpanKind.link) url = span.url;
          colour = span.colour ?? colour;
          size = span.size ?? size;
          highlight = span.highlight ?? highlight;
          walk(span.children);
        }
      }
    }

    walk(block.spans);
    return _FormatsAt(
      block.kind,
      spans,
      url,
      colour,
      size,
      highlight,
      lineKindsOf(text, parsed, start, end, first: line),
    );
  }

  /// The kinds of the lines of [text], parsed into [blocks], that the
  /// selection from [start] to [end] touches, [first] the line [start]
  /// is on; see [lineKinds].
  static Set<MarkdownBlockKind> lineKindsOf(
    String text,
    List<MarkdownBlock> blocks,
    int start,
    int end, {
    required int first,
  }) {
    var last = start == end ? first : first + _lineAt(text, end, from: start);
    if (last >= blocks.length) last = blocks.length - 1;
    if (last > first && end == blocks[last].start) last--;
    return {
      for (var i = first; i <= last; i++)
        if (blocks[i].kind case final kind
            when kind != MarkdownBlockKind.table &&
                kind != MarkdownBlockKind.code &&
                kind != MarkdownBlockKind.image)
          kind,
    };
  }
}

/// A button of the bar of formats; it never takes the focus. A screen
/// reader reads its name and, for a format, whether the cursor is in it.
class _FormatButton extends StatelessWidget {
  /// How wide each is: wider with Pictograms on, for its words.
  static double widthOf(BuildContext context) =>
      Pictograms.of(context) ? barPictogramWidth + 8 : 44;

  final _Format format;

  const _FormatButton({required this.format});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = format.active;
    final colour = !format.enabled
        ? scheme.onSurface.withValues(alpha: 0.38)
        : active
        ? scheme.onPrimaryContainer
        : scheme.primary;
    final pick = format.pick;
    return Semantics(
      button: true,
      enabled: format.enabled,
      label: format.label,
      value: format.value,
      toggled: format.toggles ? active : null,
      onTap: switch (pick) {
        // A screen reader has no finger: the menu opens at the button.
        final pick? => () {
          final box = context.findRenderObject() as RenderBox?;
          if (box == null) return;
          pick(box.localToGlobal(box.size.center(Offset.zero)));
        },
        null => format.run,
      },
      excludeSemantics: true,
      child: GestureDetector(
        key: ValueKey(format.key),
        behavior: HitTestBehavior.opaque,
        onTap: markedTap(context, format.run),
        onTapUp: pick == null
            ? null
            : (details) {
                TapMarks.markTap(context);
                pick(details.globalPosition);
              },
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: active ? scheme.primaryContainer : null,
              borderRadius: BorderRadius.circular(8),
            ),
            child: SizedBox(
              width: widthOf(context) - 8,
              height: double.infinity,
              child: Center(
                child: IconTheme.merge(
                  data: IconThemeData(size: 24, color: colour),
                  child: DefaultTextStyle.merge(
                    style: TextStyle(color: colour),
                    child: ActionIcon(format.icon(context), format.label),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A text colour's name.
String _colourName(AppLocalizations t, MarkdownColour colour) =>
    switch (colour) {
      MarkdownColour.red => t.formatColourRed,
      MarkdownColour.orange => t.formatColourOrange,
      MarkdownColour.green => t.formatColourGreen,
      MarkdownColour.blue => t.formatColourBlue,
      MarkdownColour.purple => t.formatColourPurple,
      MarkdownColour.grey => t.formatColourGrey,
    };

/// The kinds a line takes from the bar's Line kind, in its menu's order.
const _lineKinds = [
  MarkdownBlockKind.paragraph,
  MarkdownBlockKind.heading1,
  MarkdownBlockKind.heading2,
  MarkdownBlockKind.bullet,
  MarkdownBlockKind.numbered,
  MarkdownBlockKind.quote,
];

/// A line kind's part of its menu entry's key.
String _lineKindKey(MarkdownBlockKind kind) => switch (kind) {
  MarkdownBlockKind.heading1 => 'h1',
  MarkdownBlockKind.heading2 => 'h2',
  MarkdownBlockKind.bullet => 'bullets',
  MarkdownBlockKind.numbered => 'numbers',
  MarkdownBlockKind.quote => 'quote',
  _ => 'normal',
};

/// A line kind's name.
String _lineKindName(AppLocalizations t, MarkdownBlockKind kind) =>
    switch (kind) {
      MarkdownBlockKind.heading1 => t.formatHeading1,
      MarkdownBlockKind.heading2 => t.formatHeading2,
      MarkdownBlockKind.bullet => t.formatBullets,
      MarkdownBlockKind.numbered => t.formatNumbers,
      MarkdownBlockKind.quote => t.formatQuote,
      _ => t.formatLineNormal,
    };

/// A line kind's icon; null [kind] for lines of several kinds or none.
Widget _lineKindIcon(MarkdownBlockKind? kind) {
  Widget glyph(String text) => Text(
    text,
    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
  );
  return switch (kind) {
    MarkdownBlockKind.heading1 => glyph('H1'),
    MarkdownBlockKind.heading2 => glyph('H2'),
    MarkdownBlockKind.bullet => const Icon(Icons.format_list_bulleted),
    MarkdownBlockKind.numbered => const Icon(Icons.format_list_numbered),
    MarkdownBlockKind.quote => const Icon(Icons.format_quote),
    MarkdownBlockKind.paragraph => const Icon(Icons.short_text),
    _ => const Icon(Icons.more_horiz),
  };
}

/// Line kind's face on the bar: the icon of the kind shown with a
/// dropdown's arrow at its corner, in one button's room.
class _LineKindButton extends StatelessWidget {
  final MarkdownBlockKind? kind;

  const _LineKindButton({required this.kind});

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 32,
    height: 28,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          right: 8,
          child: Center(
            child: FittedBox(fit: BoxFit.scaleDown, child: _lineKindIcon(kind)),
          ),
        ),
        const Positioned(
          right: -4,
          bottom: -2,
          child: Icon(Icons.arrow_drop_down, size: 18),
        ),
      ],
    ),
  );
}

/// A highlight's name.
String _highlightName(AppLocalizations t, MarkdownHighlight highlight) =>
    switch (highlight) {
      MarkdownHighlight.yellow => t.formatHighlightYellow,
      MarkdownHighlight.green => t.formatHighlightGreen,
      MarkdownHighlight.blue => t.formatHighlightBlue,
      MarkdownHighlight.pink => t.formatHighlightPink,
      MarkdownHighlight.orange => t.formatHighlightOrange,
      MarkdownHighlight.purple => t.formatHighlightPurple,
    };

/// A choice of a text colour, a highlight, a font size or a line kind in
/// its menu, ticked while it is the one shown.
class _Choice extends StatelessWidget {
  final Widget? leading;
  final String label;
  final TextStyle? style;
  final bool chosen;

  const _Choice({
    this.leading,
    required this.label,
    this.style,
    required this.chosen,
  });

  @override
  Widget build(BuildContext context) => Pictograms.of(context)
      ? ActionRow(
          icon: leading ?? const Icon(Icons.format_size),
          words: Text(label),
          trailing: chosen ? const Icon(Icons.check, size: 20) : null,
        )
      : Row(
          children: [
            if (leading case final leading?) ...[
              SizedBox(width: 32, child: leading),
              const SizedBox(width: 12),
            ],
            Flexible(child: Text(label, style: style)),
            if (chosen) ...[
              const SizedBox(width: 12),
              const Icon(Icons.check, size: 20),
            ],
          ],
        );
}

/// ⋮ at the end of the bar of formats, with the buttons that found no
/// room; it never takes the focus.
class _MoreButton extends StatelessWidget {
  final String label;
  final void Function(Offset at) onTap;

  const _MoreButton({super.key, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    onTap: () {
      // A screen reader has no finger: the menu opens at the button.
      final box = context.findRenderObject() as RenderBox?;
      if (box == null) return;
      onTap(box.localToGlobal(box.size.center(Offset.zero)));
    },
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (details) {
        TapMarks.markTap(context);
        onTap(details.globalPosition);
      },
      child: SizedBox(
        width: _FormatButton.widthOf(context),
        height: double.infinity,
        child: Center(
          child: ActionIcon(
            Icon(Icons.more_vert, color: Theme.of(context).colorScheme.primary),
            label,
          ),
        ),
      ),
    ),
  );
}

/// Asks for the address of a link, [current] filled in when there is
/// one; an empty answer removes it. Gives null when the dialog was
/// cancelled. An address written without its kind is taken as one of the
/// web, or of e-mail when it holds an "@", so that it opens.
Future<String?> askLinkAddress(BuildContext context, String? current) async {
  final address = await showDialog<String>(
    context: context,
    builder: (_) => _LinkDialog(current: current),
  );
  if (address == null) return null;
  final trimmed = address.trim();
  if (trimmed.isEmpty ||
      RegExp(r'^[A-Za-z][A-Za-z0-9+.-]*:').hasMatch(trimmed)) {
    return trimmed;
  }
  return trimmed.contains('@') && !trimmed.contains('/')
      ? 'mailto:$trimmed'
      : 'https://$trimmed';
}

class _LinkDialog extends StatefulWidget {
  final String? current;

  const _LinkDialog({required this.current});

  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  late final _address = TextEditingController(text: widget.current ?? '');

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AlertDialog(
      title: Text(t.formatLink),
      content: TextField(
        key: const ValueKey('link-address'),
        controller: _address,
        autofocus: true,
        keyboardType: TextInputType.url,
        autocorrect: false,
        decoration: InputDecoration(
          labelText: t.linkAddress,
          helperText: widget.current == null ? null : t.linkRemoveHint,
          helperMaxLines: 2,
        ),
        onSubmitted: (text) => Navigator.of(context).pop(text),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: ActionWords(Icons.close, Text(t.cancel)),
        ),
        TextButton(
          key: const ValueKey('link-done'),
          onPressed: () => Navigator.of(context).pop(_address.text),
          child: ActionWords(Icons.link, Text(t.linkSet)),
        ),
      ],
    );
  }
}

/// The cursor's line as a text field shows it: from its start, the
/// cursor right after the text before it, a selection highlighted; a long
/// press starts or ends selecting. Of a formatted text it is the source,
/// but a table, which the cursor is only ever before or after, is a
/// table's sign.
class _CursorLine extends StatelessWidget {
  final TextEditingValue value;
  final bool selecting;
  final VoidCallback onLongPress;

  /// The ticks of the text's boxes, each drawn in its state.
  final BoxTicking? boxes;

  /// The tables of the text drawn as grids and its images drawn as their
  /// photos.
  final List<MarkdownEmbed> embeds;

  /// Where the words of the covered text the field draws covered lie
  /// (obf-1190): a dot each here.
  final List<(int, int)> covered;

  const _CursorLine({
    required this.value,
    required this.selecting,
    required this.onLongPress,
    this.boxes,
    this.embeds = const [],
    this.covered = const [],
  });

  /// [text] with each character of [covered] a dot: the offsets stay.
  static String _masked(String text, List<(int, int)> covered) {
    if (covered.isEmpty) return text;
    final units = text.codeUnits.toList();
    for (final (from, to) in covered) {
      for (var i = from; i < to && i < units.length; i++) {
        units[i] = 0x2022;
      }
    }
    return String.fromCharCodes(units);
  }

  /// [text] from [from] to [to], the selection highlighted.
  static List<TextSpan> _spans(
    String text,
    int from,
    int to,
    TextSelection selection,
    TextStyle marked,
  ) {
    String line(int a, int b) => text.substring(a, b).replaceAll('\t', ' ');
    final start = selection.start.clamp(from, to);
    final end = selection.end.clamp(from, to);
    return [
      if (start > from) TextSpan(text: line(from, start)),
      if (end > start) TextSpan(text: line(start, end), style: marked),
      if (to > end) TextSpan(text: line(end, to)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final boxes = this.boxes;
    // Each glyph is one code unit: the offsets stay.
    final text = _masked(
      boxes == null ? value.text : tickedGlyphs(value.text, boxes),
      covered,
    );
    final selection = value.selection.isValid
        ? value.selection
        : TextSelection.collapsed(offset: text.length);
    final cursor = math.min(selection.extentOffset, text.length);
    bool breaks(int i) => text[i] == '\n' || text[i] == '\r';
    var from = cursor;
    while (from > 0 && !breaks(from - 1)) {
      from--;
    }
    var to = cursor;
    while (to < text.length && !breaks(to)) {
      to++;
    }
    final style = theme.textTheme.titleMedium;
    final marked = TextStyle(
      backgroundColor: scheme.primaryContainer,
      color: scheme.onPrimaryContainer,
    );
    List<InlineSpan> before = _spans(text, from, cursor, selection, marked);
    List<InlineSpan> after = _spans(text, cursor, to, selection, marked);
    var signed = t.formatTable;
    String plain(List<InlineSpan> spans) =>
        spans.map((s) => s is TextSpan ? s.text : signed).join();
    // A table is the whole of its lines, an image of its line (obf-1183):
    // the cursor is at its start or its end.
    for (final embed in embeds) {
      if (embed.start != cursor && embed.end != cursor) continue;
      final (icon, key, label) = switch (embed) {
        MarkdownTable() => (
          Icons.table_chart_outlined,
          'two-row-table',
          t.formatTable,
        ),
        MarkdownImage() => (
          Icons.image_outlined,
          'two-row-image',
          t.formatImage,
        ),
      };
      signed = label;
      final sign = [
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Icon(icon, key: ValueKey(key), color: scheme.primary),
        ),
      ];
      before = embed.end == cursor ? sign : const [];
      after = embed.start == cursor ? sign : const [];
      break;
    }
    return Semantics(
      container: true,
      label: t.cursorLine,
      value: '${plain(before)} | ${plain(after)}',
      onLongPress: onLongPress,
      onLongPressHint: selecting
          ? t.cursorLineStopSelecting
          : t.cursorLineSelect,
      excludeSemantics: true,
      child: GestureDetector(
        key: const ValueKey('two-row-line'),
        behavior: HitTestBehavior.opaque,
        onLongPress: onLongPress,
        child: _CursorStrip(
          children: [
            Text.rich(
              TextSpan(children: before),
              key: const ValueKey('two-row-before'),
              style: style,
              maxLines: 1,
              softWrap: false,
            ),
            Container(
              key: const ValueKey('two-row-cursor'),
              width: 2,
              height: 28,
              color: scheme.primary,
            ),
            Text.rich(
              TextSpan(children: after),
              key: const ValueKey('two-row-after'),
              style: style,
              maxLines: 1,
              softWrap: false,
            ),
          ],
        ),
      ),
    );
  }
}

/// The text before the cursor, the cursor and the text after it, side by
/// side from the row's start. A line wider than the row scrolls sideways,
/// only as far as keeps the cursor in view, so the letters stay where
/// they are while the cursor moves among them.
class _CursorStrip extends MultiChildRenderObjectWidget {
  const _CursorStrip({required super.children});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderCursorStrip();
}

class _StripParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderCursorStrip extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _StripParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _StripParentData> {
  /// How far the line is scrolled; kept from one layout to the next, as
  /// a text field keeps it.
  double _scroll = 0;

  final _clip = LayerHandle<ClipRectLayer>();

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _StripParentData) {
      child.parentData = _StripParentData();
    }
  }

  @override
  void performLayout() {
    final children = getChildrenAsList();
    final loose = BoxConstraints(maxHeight: constraints.maxHeight);
    var width = 0.0;
    var height = 0.0;
    for (final child in children) {
      child.layout(loose, parentUsesSize: true);
      width += child.size.width;
      height = math.max(height, child.size.height);
    }
    size = constraints.constrain(Size(double.infinity, height));
    if (width <= size.width) {
      _scroll = 0;
    } else {
      // The cursor is the second child: its edges stay inside the row.
      final left = children.first.size.width;
      final right = left + (children.length > 1 ? children[1].size.width : 0);
      if (left < _scroll) _scroll = left;
      if (right > _scroll + size.width) _scroll = right - size.width;
      _scroll = _scroll.clamp(0, width - size.width);
    }
    var x = -_scroll;
    for (final child in children) {
      if (child.parentData case final _StripParentData data) {
        data.offset = Offset(x, (size.height - child.size.height) / 2);
      }
      x += child.size.width;
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) {
    _clip.layer = context.pushClipRect(
      needsCompositing,
      offset,
      Offset.zero & size,
      defaultPaint,
      oldLayer: _clip.layer,
    );
  }

  @override
  void dispose() {
    _clip.layer = null;
    super.dispose();
  }
}

/// Takes no pointer events, as [IgnorePointer] does, but leaves the
/// semantics actions of what it holds: a screen reader still presses the
/// cells and buttons of a table's grid in the field (#257).
class _NoPointer extends SingleChildRenderObjectWidget {
  const _NoPointer({super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderNoPointer();
}

class _RenderNoPointer extends RenderProxyBox {
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) => false;
}
