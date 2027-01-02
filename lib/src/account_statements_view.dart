import 'dates.dart';

import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'account_note_view.dart';
import 'announcements.dart';
import 'file_platform.dart';
import 'l10n.dart';
import 'menu_groups.dart';
import 'note_editor_screen.dart' show EditorPanel;
import 'page_bar.dart';
import 'password_import.dart' show dropPickedCopy;
import 'pictograms.dart';
import 'system_bars.dart';
import 'tally_view.dart' show decimalSign;

/// "Import statement" on an Account's page (obf-1247, ADR 0080): picks
/// one file with the system's picker and imports the bank's statement it
/// holds into the Account [noteId]. A CAMT statement, and a CSV file the
/// Account's remembered Import columns read, come in at once; for any
/// other CSV file the Import columns are asked on a page of their own
/// first. Every copy the picker made is deleted before anything else
/// shows, as it holds the bank's data in plain text. What came in, was
/// already there, did not read or was left out as pending is said at
/// the top, with Undo while something came in.
Future<void> importStatement(
  BuildContext context,
  Store store,
  String noteId,
) async {
  final t = context.t;
  final files = FileScope.of(context);
  final announcements = AnnouncementsScope.of(context);
  final navigator = Navigator.of(context);
  final statements = AccountStatements(store);
  final picked = await files.pickFiles();
  if (picked.isEmpty) return;
  Uint8List? bytes;
  try {
    final file = File(picked.first.path);
    // Sync, as the copies go before the next frame (vCards, obf-1242).
    if (file.lengthSync() <= AccountStatementKeys.maxBytes) {
      bytes = file.readAsBytesSync();
    }
  } on FileSystemException {
    announcements?.announce(t.statementUnreadable);
    return;
  } finally {
    for (final copy in picked) {
      await dropPickedCopy(copy.path);
    }
  }
  // Too big is no statement either (ADR 0080).
  if (bytes == null) {
    announcements?.announce(t.statementNone);
    return;
  }
  // Since the pick, the Note may have stopped being an Account here.
  if (!navigator.mounted || !statements.mayImport(noteId)) return;
  final StatementRows rows;
  switch (statements.read(noteId, bytes)) {
    case NoStatement():
      announcements?.announce(t.statementNone);
      return;
    case StatementReady(rows: final ready):
      rows = ready;
    case final StatementTable table:
      final chosen = await navigator.push<StatementRows>(
        MaterialPageRoute(
          builder: (_) => ImportColumnsScreen(
            table: table,
            currency: AccountNotes(store).byNote(noteId)?.currency,
          ),
        ),
      );
      // Left by Back: nothing imported, nothing said.
      if (chosen == null) return;
      rows = chosen;
  }
  if (!statements.mayImport(noteId)) return;
  final StatementImport done;
  try {
    done = rows.rows.isEmpty
        ? StatementImport(
            added: const [],
            skipped: 0,
            refused: rows.refused,
            pending: rows.pending,
            otherCurrency: rows.otherCurrency,
          )
        : statements.importRows(noteId, rows);
  } on StateError {
    // No longer allowed to add here, as a sync took the role meanwhile.
    return;
  }
  final account = AccountNotes(store).byNote(noteId);
  final said = statementSaid(t, done, account?.currency);
  if (done.added.isEmpty) {
    announcements?.announce(said);
  } else {
    final added = done.added;
    announcements?.offerUndo(said, () => statements.undoImport(added));
  }
}

/// What an import [done] into an Account in [currency] says at the top
/// (obf-1247): how many came in, were already there, did not read and
/// were left out as pending (obf-1362); nothing at all coming in said
/// so, naming the statement's other currency when that is why.
String statementSaid(
  AppLocalizations t,
  StatementImport done,
  String? currency,
) {
  final parts = [
    if (done.added.isNotEmpty) t.statementImported(done.added.length),
    if (done.skipped > 0) t.statementThere(done.skipped),
    if (done.refused > 0) t.statementNotRead(done.refused),
    if (done.pending > 0) t.statementPending(done.pending),
  ];
  if (done.added.isNotEmpty) return parts.join(', ');
  if (done.skipped == 0 && done.pending == 0) {
    if (done.otherCurrency case final other? when currency != null) {
      return t.statementOtherCurrency(other, currency);
    }
    return t.statementNoneRead;
  }
  return t.statementNothing(parts.join(', '));
}

/// The Import columns of a CSV statement (obf-1247, ADR 0080, 0090) on a
/// page of their own: Date and Amount needed; the payee of money out and
/// of money in, the Status and the Bank reference each with "None"; each
/// a field whose choices open at the finger, the header's names
/// suggested first. The Text between them is a list of columns in the
/// order picked, each removable, and "Add a text column" adds another at
/// the finger; none is no text (obf-1362). Under them the first row as it
/// would be imported, or that none reads; then Import, while the date and
/// the amount are chosen and a row reads. Import closes the page with the
/// rows read; Back imports nothing.
class ImportColumnsScreen extends StatefulWidget {
  final StatementTable table;

  /// The Account's currency, for the amount shown.
  final String? currency;

  const ImportColumnsScreen({
    super.key,
    required this.table,
    required this.currency,
  });

  @override
  State<ImportColumnsScreen> createState() => _ImportColumnsScreenState();
}

/// One of the columns of one name each; the text is a list of its own.
enum _Column { date, amount, payeeOut, payeeIn, status, reference }

class _ImportColumnsScreenState extends State<ImportColumnsScreen> {
  late final _chosen = <_Column, String?>{
    _Column.date: widget.table.suggested.date,
    _Column.amount: widget.table.suggested.amount,
    _Column.payeeOut: widget.table.suggested.payeeOut,
    _Column.payeeIn: widget.table.suggested.payeeIn,
    _Column.status: widget.table.suggested.status,
    _Column.reference: widget.table.suggested.reference,
  };

  /// The text columns in the order picked.
  late final _texts = [...widget.table.suggested.text];

  /// The columns chosen, once the date and the amount are.
  ImportColumns? _columns;

  /// The first row [_columns] read; null for none.
  StatementRow? _preview;

  /// Where the last tap went down, for the menu at the finger.
  Offset? _at;

  @override
  void initState() {
    super.initState();
    _read();
  }

  void _read() {
    final columns = _columns = switch ((
      _chosen[_Column.date],
      _chosen[_Column.amount],
    )) {
      (final date?, final amount?) => ImportColumns.of(
        date: date,
        amount: amount,
        payeeOut: _chosen[_Column.payeeOut],
        payeeIn: _chosen[_Column.payeeIn],
        text: _texts,
        status: _chosen[_Column.status],
        reference: _chosen[_Column.reference],
      ),
      _ => null,
    };
    _preview = columns == null ? null : widget.table.preview(columns);
  }

  String _label(AppLocalizations t, _Column column) => switch (column) {
    _Column.date => t.accountDate,
    _Column.amount => t.accountAmount,
    _Column.payeeOut => t.statementColumnPayeeOut,
    _Column.payeeIn => t.statementColumnPayeeIn,
    _Column.status => t.statementColumnStatus,
    _Column.reference => t.statementColumnReference,
  };

  static bool _optional(_Column column) =>
      column != _Column.date && column != _Column.amount;

  /// Where the menu of the tap on [field] opens: at the finger, else
  /// under the field.
  Offset _where(BuildContext field) {
    final box = field.findRenderObject() as RenderBox?;
    return _at ?? box?.localToGlobal(box.size.bottomLeft(Offset.zero)) ?? .zero;
  }

  Future<void> _pick(_Column column, BuildContext field) async {
    final t = context.t;
    final optional = _optional(column);
    final current = _chosen[column];
    final picked = await showMenuAt<String>(context, _where(field), [
      if (optional)
        CheckedPopupMenuItem(
          key: ValueKey('statement-column-${column.name}-none'),
          value: '',
          checked: current == null,
          child: ActionWords(Icons.hide_source, Text(t.statementColumnNone)),
        ),
      for (final name in widget.table.columns)
        CheckedPopupMenuItem(
          key: ValueKey('statement-column-${column.name}-$name'),
          value: name,
          checked: current == name,
          child: ActionWords(Icons.short_text, Text(name)),
        ),
    ]);
    if (picked == null || !mounted) return;
    setState(() {
      _chosen[column] = picked.isEmpty ? null : picked;
      _read();
    });
  }

  /// "Add a text column": the header's names not in the text yet, at the
  /// finger; the one picked joins the text at its end.
  Future<void> _addText(BuildContext field) async {
    final picked = await showMenuAt<String>(context, _where(field), [
      for (final name in widget.table.columns)
        if (!_texts.contains(name))
          PopupMenuItem(
            key: ValueKey('statement-text-add-$name'),
            value: name,
            child: ActionWords(Icons.short_text, Text(name)),
          ),
    ]);
    if (picked == null || !mounted) return;
    setState(() {
      _texts.add(picked);
      _read();
    });
  }

  void _removeText(String name) => setState(() {
    _texts.remove(name);
    _read();
  });

  Widget _field(AppLocalizations t, _Column column) {
    final name = _chosen[column];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Builder(
        builder: (field) => InkWell(
          key: ValueKey('statement-column-${column.name}'),
          borderRadius: BorderRadius.circular(4),
          onTapDown: (details) => _at = details.globalPosition,
          onTap: () => _pick(column, field),
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: _label(t, column),
              suffixIcon: const Icon(Icons.arrow_drop_down),
            ),
            child: Text(
              name ??
                  (_optional(column)
                      ? t.statementColumnNone
                      : t.statementColumnChoose),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    );
  }

  /// The text: its columns in their order, each with Remove, or None;
  /// under them "Add a text column" while a name is left to add.
  Widget _text(AppLocalizations t) {
    final left = widget.table.columns.any((name) => !_texts.contains(name));
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InputDecorator(
            key: const ValueKey('statement-column-text'),
            decoration: InputDecoration(labelText: t.accountText),
            child: _texts.isEmpty
                ? Text(t.statementColumnNone)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final name in _texts)
                        Row(
                          key: ValueKey('statement-text-$name'),
                          children: [
                            Expanded(
                              child: Text(
                                name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            IconButton(
                              key: ValueKey('statement-text-remove-$name'),
                              tooltip: t.remove,
                              onPressed: () => _removeText(name),
                              icon: ActionIcon(Icon(Icons.close), t.remove),
                            ),
                          ],
                        ),
                    ],
                  ),
          ),
          if (left)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Builder(
                builder: (field) => Listener(
                  onPointerDown: (event) => _at = event.position,
                  child: TextButton.icon(
                    key: const ValueKey('statement-text-add'),
                    onPressed: () => _addText(field),
                    icon: besideWords(context, const Icon(Icons.add)),
                    label: ActionWords(
                      Icons.add,
                      Text(t.statementColumnTextAdd),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(AppLocalizations t, StatementRow row) {
    final theme = Theme.of(context);
    final date = numericDate(Localizations.localeOf(context).toString());
    final what = [
      date.format(row.date.wall),
      accountSigned(row.amount, widget.currency, decimalSign(context)),
      ?row.payee,
    ].join(' · ');
    return Column(
      key: const ValueKey('statement-preview'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(what, style: theme.textTheme.bodyLarge),
        if (row.text case final text?)
          Text(
            text,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final columns = _columns;
    final preview = _preview;
    return Scaffold(
      appBar: pageBar(context, title: t.statementColumnsTitle),
      body: SingleChildScrollView(
        padding: clearOfSystemBars(context, const EdgeInsets.all(16)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(t.statementColumnsHint),
            ),
            EditorPanel(
              child: Material(
                type: MaterialType.transparency,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _field(t, _Column.date),
                    _field(t, _Column.amount),
                    _field(t, _Column.payeeOut),
                    _field(t, _Column.payeeIn),
                    _text(t),
                    _field(t, _Column.status),
                    _field(t, _Column.reference),
                  ],
                ),
              ),
            ),
            EditorPanel(
              heading: t.statementFirstRow,
              child: preview == null
                  ? Text(
                      t.statementNoRow,
                      key: const ValueKey('statement-no-row'),
                    )
                  : _row(t, preview),
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FilledButton(
                key: const ValueKey('statement-import'),
                onPressed: columns == null || preview == null
                    ? null
                    : () =>
                          Navigator.of(context)
                              .pop(widget.table.rowsWith(columns)),
                child: ActionWords(
                  Icons.file_download_outlined,
                  Text(t.statementImport),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
