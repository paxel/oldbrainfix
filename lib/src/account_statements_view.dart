import 'dart:io';
import 'dart:typed_data';

import 'package:intl/intl.dart';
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
import 'system_bars.dart';
import 'tally_view.dart' show decimalSign;

/// "Import statement" on an Account's page (obf-1247, ADR 0080): picks
/// one file with the system's picker and imports the bank's statement it
/// holds into the Account [noteId]. A CAMT statement, and a CSV file the
/// Account's remembered Import columns read, come in at once; for any
/// other CSV file the Import columns are asked on a page of their own
/// first. Every copy the picker made is deleted before anything else
/// shows, as it holds the bank's data in plain text. What came in, was
/// already there or did not read is said at the top, with Undo while
/// something came in.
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
/// (obf-1247): how many came in, were already there and did not read;
/// nothing at all coming in said so, naming the statement's other
/// currency when that is why.
String statementSaid(
  AppLocalizations t,
  StatementImport done,
  String? currency,
) {
  final parts = [
    if (done.added.isNotEmpty) t.statementImported(done.added.length),
    if (done.skipped > 0) t.statementThere(done.skipped),
    if (done.refused > 0) t.statementNotRead(done.refused),
  ];
  if (done.added.isNotEmpty) return parts.join(', ');
  if (done.skipped == 0) {
    if (done.otherCurrency case final other? when currency != null) {
      return t.statementOtherCurrency(other, currency);
    }
    return t.statementNoneRead;
  }
  return t.statementNothing(parts.join(', '));
}

/// The Import columns of a CSV statement (obf-1247, ADR 0080) on a page
/// of their own: Date and Amount needed, Payee and Text each with "None",
/// each a field whose choices open at the finger, the header's names
/// suggested first; under them the first row as it would be imported,
/// or that none reads; then Import, while the date and the amount are
/// chosen and a row reads. Import closes the page with the rows read;
/// Back imports nothing.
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

/// One of the four columns.
enum _Column { date, amount, payee, text }

class _ImportColumnsScreenState extends State<ImportColumnsScreen> {
  late final _chosen = <_Column, String?>{
    _Column.date: widget.table.suggested.date,
    _Column.amount: widget.table.suggested.amount,
    _Column.payee: widget.table.suggested.payee,
    _Column.text: widget.table.suggested.text,
  };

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
        payee: _chosen[_Column.payee],
        text: _chosen[_Column.text],
      ),
      _ => null,
    };
    _preview = columns == null ? null : widget.table.preview(columns);
  }

  String _label(AppLocalizations t, _Column column) => switch (column) {
    _Column.date => t.accountDate,
    _Column.amount => t.accountAmount,
    _Column.payee => t.accountPayee,
    _Column.text => t.accountText,
  };

  Future<void> _pick(_Column column, BuildContext field) async {
    final t = context.t;
    final box = field.findRenderObject() as RenderBox?;
    final at =
        _at ?? box?.localToGlobal(box.size.bottomLeft(Offset.zero)) ?? .zero;
    final optional = column == _Column.payee || column == _Column.text;
    final current = _chosen[column];
    final picked = await showMenuAt<String>(context, at, [
      if (optional)
        CheckedPopupMenuItem(
          key: ValueKey('statement-column-${column.name}-none'),
          value: '',
          checked: current == null,
          child: Text(t.statementColumnNone),
        ),
      for (final name in widget.table.columns)
        CheckedPopupMenuItem(
          key: ValueKey('statement-column-${column.name}-$name'),
          value: name,
          checked: current == name,
          child: Text(name),
        ),
    ]);
    if (picked == null || !mounted) return;
    setState(() {
      _chosen[column] = picked.isEmpty ? null : picked;
      _read();
    });
  }

  Widget _field(AppLocalizations t, _Column column) {
    final name = _chosen[column];
    final optional = column == _Column.payee || column == _Column.text;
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
                  (optional ? t.statementColumnNone : t.statementColumnChoose),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(AppLocalizations t, StatementRow row) {
    final theme = Theme.of(context);
    final date = DateFormat.yMd(Localizations.localeOf(context).toString());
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
                  children: [for (final c in _Column.values) _field(t, c)],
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
                child: Text(t.statementImport),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
