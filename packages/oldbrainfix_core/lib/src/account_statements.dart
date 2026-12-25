import 'dart:convert';
import 'dart:typed_data';

import 'account_categories.dart';
import 'account_notes.dart';
import 'file_text.dart';
import 'password_exports.dart';
import 'person_notes.dart';
import 'person_settings.dart';
import 'schedule.dart';
import 'store.dart';

/// Where the columns of an Account's CSV import lie (obf-1247, ADR 0080):
/// a field of [PersonSettingKeys.entity] for each Account, read by the
/// user's own Devices' entries alone, as a payee rule is.
abstract final class AccountStatementKeys {
  static const importColumnsPrefix = 'importColumns@';

  /// The field of the columns of the Account [noteId]: a JSON object
  /// written compactly with its keys in code-unit order, of the strings
  /// `amount`, `date` and, when given, `payeeIn`, `payeeOut`,
  /// `reference` and `status`, and the list of strings `text`
  /// ([ImportColumns.encode], obf-1362, ADR 0090).
  static String importColumns(String noteId) => '$importColumnsPrefix$noteId';

  /// "AI reads the bank details" (obf-1362, ADR 0090): a field of
  /// [PersonSettingKeys.entity], [PersonSettingKeys.on] while it is on;
  /// absent, null or any other value for off. The AI neither reads nor
  /// sets it.
  static const aiReadsDetails = 'aiReadsBankDetails';

  /// The most bytes a statement file holds: 10 MiB.
  static const maxBytes = 10 * 1024 * 1024;

  /// What a CSV header's names are suggested by, in ASCII lower case, in
  /// their order (ADR 0080, 0090).
  static const dateWords = ['buchungstag', 'buchungsdatum', 'datum', 'date'];
  static const amountWords = ['betrag', 'amount'];
  static const payeeOutWords = ['empf', 'payee', 'name'];
  static const payeeInWords = ['zahlungspflichtig', 'auftraggeber', 'name'];
  static const textWords = [
    'verwendungszweck',
    'purpose',
    'memo',
    'description',
    'text',
  ];
  static const statusWords = ['status'];
  static const referenceWords = ['kundenreferenz', 'end-to-end', 'reference'];

  /// The statuses of a row left out as pending, in ASCII lower case,
  /// trimmed (obf-1362).
  static const pendingStatuses = ['vorgemerkt', 'pending'];

  /// What the values of several text columns are joined by.
  static const textJoin = ' · ';
}

/// The columns of a CSV statement, each by its header name, trimmed: the
/// [date] and the [amount] needed; the payee of money out [payeeOut] and
/// of money in [payeeIn], the [status] and the [reference] null for none;
/// the [text] the columns of the text in their order, empty for none
/// (obf-1362, ADR 0090).
class ImportColumns {
  final String date;
  final String amount;
  final String? payeeOut;
  final String? payeeIn;
  final List<String> text;
  final String? status;
  final String? reference;

  const ImportColumns({
    required this.date,
    required this.amount,
    this.payeeOut,
    this.payeeIn,
    this.text = const [],
    this.status,
    this.reference,
  });

  /// The columns of the names given, each trimmed, an empty one none, a
  /// text column given twice once; null when the date or the amount is
  /// empty.
  static ImportColumns? of({
    required String date,
    required String amount,
    String? payeeOut,
    String? payeeIn,
    Iterable<String> text = const [],
    String? status,
    String? reference,
  }) {
    final d = PersonNotes.trimmed(date);
    final a = PersonNotes.trimmed(amount);
    if (d.isEmpty || a.isEmpty) return null;
    final texts = <String>[];
    for (final name in text) {
      if (_named(name) case final n? when !texts.contains(n)) texts.add(n);
    }
    return ImportColumns(
      date: d,
      amount: a,
      payeeOut: _named(payeeOut),
      payeeIn: _named(payeeIn),
      text: List.unmodifiable(texts),
      status: _named(status),
      reference: _named(reference),
    );
  }

  /// The columns a stored [value] holds: a JSON object with the strings
  /// `date` and `amount`, not empty when trimmed; `payeeOut`, `payeeIn`,
  /// `status` and `reference` each absent, null or a string, empty for
  /// none; `text` absent, null, a string or a list of strings. A value
  /// written before obf-1362 reads as well: its `payee` as both payees
  /// when it holds neither, its `text` string as a list of one. Its other
  /// keys are ignored; null for anything else.
  static ImportColumns? read(String? value) {
    if (value == null) return null;
    final Object? map;
    try {
      map = jsonDecode(value);
    } on FormatException {
      return null;
    }
    if (map is! Map) return null;
    final date = map['date'];
    final amount = map['amount'];
    if (date is! String || amount is! String) return null;
    final named = <String, String?>{};
    for (final key in ['payee', 'payeeOut', 'payeeIn', 'status', 'reference']) {
      switch (map[key]) {
        case null:
          named[key] = null;
        case final String name:
          named[key] = name;
        default:
          return null;
      }
    }
    final List<String> text;
    switch (map['text']) {
      case null:
        text = const [];
      case final String one:
        text = [one];
      case final List<Object?> list:
        text = [
          for (final t in list)
            if (t is String) t,
        ];
        if (text.length != list.length) return null;
      default:
        return null;
    }
    final old = !map.containsKey('payeeOut') && !map.containsKey('payeeIn');
    return of(
      date: date,
      amount: amount,
      payeeOut: old ? named['payee'] : named['payeeOut'],
      payeeIn: old ? named['payee'] : named['payeeIn'],
      text: text,
      status: named['status'],
      reference: named['reference'],
    );
  }

  /// Every name they name, each where it is: the date, the amount, the
  /// payees, the text columns, the status and the reference.
  List<String> get names => [
    date,
    amount,
    ?payeeOut,
    ?payeeIn,
    ...text,
    ?status,
    ?reference,
  ];

  /// As stored: compactly, its keys in code-unit order.
  String encode() => jsonEncode({
    'amount': amount,
    'date': date,
    'payeeIn': ?payeeIn,
    'payeeOut': ?payeeOut,
    'reference': ?reference,
    'status': ?status,
    if (text.isNotEmpty) 'text': text,
  });

  static String? _named(String? name) {
    if (name == null) return null;
    final kept = PersonNotes.trimmed(name);
    return kept.isEmpty ? null : kept;
  }

  @override
  bool operator ==(Object other) =>
      other is ImportColumns && other.encode() == encode();

  @override
  int get hashCode => encode().hashCode;

  @override
  String toString() => 'ImportColumns(${encode()})';
}

/// The columns a CSV header suggests (ADR 0080, 0090), each by its name;
/// null, or for the text empty, where none is.
class SuggestedColumns {
  final String? date;
  final String? amount;
  final String? payeeOut;
  final String? payeeIn;
  final List<String> text;
  final String? status;
  final String? reference;

  const SuggestedColumns({
    this.date,
    this.amount,
    this.payeeOut,
    this.payeeIn,
    this.text = const [],
    this.status,
    this.reference,
  });

  /// The columns to import with, once a date and an amount are there.
  ImportColumns? get columns => switch ((date, amount)) {
    (final d?, final a?) => ImportColumns.of(
      date: d,
      amount: a,
      payeeOut: payeeOut,
      payeeIn: payeeIn,
      text: text,
      status: status,
      reference: reference,
    ),
    _ => null,
  };
}

/// One row of a statement as an import adds it: the day it counts for,
/// the amount in the Account's minor units, money in positive, and the
/// payee, text and bank's reference, each of one line, trimmed, null for
/// none; and its [details], the further columns of the bank, each as its
/// name and its value, in their order (obf-1362).
class StatementRow {
  final Day date;
  final int amount;
  final String? payee;
  final String? text;
  final String? reference;
  final List<(String, String)> details;

  const StatementRow({
    required this.date,
    required this.amount,
    this.payee,
    this.text,
    this.reference,
    this.details = const [],
  });

  @override
  bool operator ==(Object other) =>
      other is StatementRow &&
      other.date == date &&
      other.amount == amount &&
      other.payee == payee &&
      other.text == text &&
      other.reference == reference &&
      _sameDetails(other.details, details);

  static bool _sameDetails(List<(String, String)> a, List<(String, String)> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    date,
    amount,
    payee,
    text,
    reference,
    Object.hashAll(details),
  );

  @override
  String toString() =>
      'StatementRow($date, $amount, $payee, $text, $reference, $details)';
}

/// What a statement is.
enum StatementKind { camt, csv }

/// The rows of a statement ready to import, in the order of the file.
class StatementRows {
  final StatementKind kind;
  final List<StatementRow> rows;

  /// The rows that did not read: no calendar day, no amount, more
  /// decimals than the Account's currency or beyond 10^15, or (CAMT)
  /// another currency.
  final int refused;

  /// The rows of a CSV file left out as pending by their status
  /// (obf-1362).
  final int pending;

  /// The first other currency an entry was refused for, when the Account
  /// keeps one; null for none.
  final String? otherCurrency;

  /// The columns a CSV file was read with, remembered by the import;
  /// null for CAMT.
  final ImportColumns? columns;

  const StatementRows({
    required this.kind,
    required this.rows,
    this.refused = 0,
    this.pending = 0,
    this.otherCurrency,
    this.columns,
  });
}

/// What reading a file for an Account gives ([AccountStatements.read]).
sealed class StatementReading {
  const StatementReading();
}

/// Rows ready to import: a CAMT statement, or a CSV file read with the
/// Account's remembered columns.
final class StatementReady extends StatementReading {
  final StatementRows rows;

  const StatementReady(this.rows);
}

/// A CSV file whose columns the person chooses: on the Account's first
/// CSV import, or when the remembered columns do not read it.
final class StatementTable extends StatementReading {
  /// The separator its fields are apart by: `;`, a tab or `,`.
  final String separator;

  /// The names of its header, trimmed, each once, those empty left out,
  /// in their order: what each column is chosen from.
  final List<String> columns;

  /// What the header suggests; the remembered names it holds first.
  final SuggestedColumns suggested;

  final _Csv _csv;

  const StatementTable._(
    this.separator,
    this.columns,
    this.suggested,
    this._csv,
  );

  /// The first row as [columns] would import it; null when no row reads
  /// with them.
  StatementRow? preview(ImportColumns columns) {
    final read = _csv.rowsWith(columns);
    return read.rows.isEmpty ? null : read.rows.first;
  }

  /// The rows [columns] read, ready to import.
  StatementRows rowsWith(ImportColumns columns) => _csv.rowsWith(columns);
}

/// A file that is no statement: too big, XML other than CAMT.053, or no
/// CSV of two fields or more.
final class NoStatement extends StatementReading {
  const NoStatement();
}

/// What an import did ([AccountStatements.importRows]).
class StatementImport {
  /// The Transactions it added, in the order of the file: what Undo
  /// removes.
  final List<String> added;

  /// The rows skipped as already there.
  final int skipped;

  /// The rows that did not read ([StatementRows.refused]).
  final int refused;

  /// The rows left out as pending ([StatementRows.pending]).
  final int pending;

  /// The other currency an entry was refused for; null for none.
  final String? otherCurrency;

  const StatementImport({
    required this.added,
    required this.skipped,
    required this.refused,
    this.pending = 0,
    this.otherCurrency,
  });
}

/// Importing a bank's statements into an Account (obf-1247, ADR 0080): a
/// CAMT.053 statement read as it is, a CSV file by the columns the person
/// maps once per Account, remembered on [PersonSettingKeys.entity]. A row
/// already there is skipped, so an overlapping statement imports twice
/// safely. Both cores read the files and import them alike.
class AccountStatements {
  final Store store;

  AccountStatements(this.store);

  /// The columns remembered for the Account [noteId] ([ImportColumns.read]),
  /// by the user's own Devices' entries, the newest winning, inside
  /// [AiTask.drafting] with the AI Task's drafts (obf-1355); null for
  /// none.
  ImportColumns? importColumns(String noteId) => ImportColumns.read(
    AccountCategories(store)
        .ownLatest(AccountStatementKeys.importColumns(noteId)),
  );

  /// Remembers [columns] for the Account [noteId]; null forgets them. The
  /// columns read already write nothing.
  void setImportColumns(String noteId, ImportColumns? columns) {
    if (importColumns(noteId) == columns) return;
    store.append(
      PersonSettingKeys.entity,
      AccountStatementKeys.importColumns(noteId),
      columns?.encode(),
    );
  }

  /// Whether the AI reads the details of the Transactions
  /// ([AccountStatementKeys.aiReadsDetails], obf-1362, ADR 0090), by the
  /// user's own Devices' entries, the newest winning. Off until switched
  /// on; a value no app writes reads as off.
  bool get aiReadsDetails =>
      AccountCategories(store).ownLatest(AccountStatementKeys.aiReadsDetails) ==
      PersonSettingKeys.on;

  /// Switches it on or off for all of the user's own Devices; the same
  /// again writes nothing.
  void setAiReadsDetails(bool on) {
    if (aiReadsDetails == on) return;
    store.append(
      PersonSettingKeys.entity,
      AccountStatementKeys.aiReadsDetails,
      on ? PersonSettingKeys.on : null,
    );
  }

  /// Reads the file [bytes] for the Account [noteId]: a CAMT statement as
  /// its rows; a CSV file as its rows when the Account's remembered
  /// columns read a row of it, else as a [StatementTable] to choose them
  /// from; anything else as [NoStatement]. Throws an [ArgumentError] when
  /// [noteId] is no Account.
  StatementReading read(String noteId, Uint8List bytes) {
    final account = AccountNotes(store).byNote(noteId);
    if (account == null) {
      throw ArgumentError.value(noteId, 'noteId', 'not an Account');
    }
    final currency = account.currency;
    final text = decode(bytes);
    if (text == null) return const NoStatement();
    if (PersonNotes.trimmed(text).startsWith('<')) {
      final rows = camtRows(text, currency);
      return rows == null ? const NoStatement() : StatementReady(rows);
    }
    final read = csvRecords(text);
    if (read == null) return const NoStatement();
    final (separator, records) = read;
    final remembered = importColumns(noteId);
    var header = -1;
    if (remembered != null) {
      final names = remembered.names;
      header = records.indexWhere(
        (r) => names.every((n) => r.any((f) => PersonNotes.trimmed(f) == n)),
      );
    }
    if (header >= 0 && remembered != null) {
      final csv = _Csv(records, header, currency);
      final rows = csv.rowsWith(remembered);
      if (rows.rows.isNotEmpty) return StatementReady(rows);
    }
    if (header < 0) {
      var most = 0;
      for (final (i, r) in records.indexed) {
        if (r.length > most) {
          most = r.length;
          header = i;
        }
      }
    }
    final csv = _Csv(records, header, currency);
    return StatementTable._(separator, csv.names, csv.suggest(remembered), csv);
  }

  /// Whether this Device may import into the Account [noteId]: as it may
  /// add a Transaction there ([AccountNotes.mayAddTo]).
  bool mayImport(String noteId) => AccountNotes(store).mayAddTo(noteId);

  /// Imports [read] into the Account [noteId] in one batch, in the order
  /// of the file, as the form adds a Transaction: each row not already
  /// there, with its payee's rule's category
  /// ([AccountCategories.categoryForPayee]), learning no rule; with the
  /// columns of a CSV file remembered when they differ. A row is already
  /// there when the Account holds a Transaction not removed with the same
  /// date, amount, payee and reference, a missing one matching only a
  /// missing one; or, failing that, one without a reference and without
  /// details with the same date and amount (obf-1362, ADR 0090). Each
  /// such Transaction skips one row: first the rows that match it fully,
  /// in the order of the file, a Transaction with a reference or details
  /// taken before one with neither, then the rest by date and amount.
  /// Throws a [StateError] when this Device may not add to it, and an
  /// [ArgumentError] for a row or a detail of more than one line or
  /// beyond 10^15, writing nothing.
  StatementImport importRows(String noteId, StatementRows read) {
    final accounts = AccountNotes(store);
    if (!accounts.mayAddTo(noteId)) {
      throw StateError('no Transaction may be added to $noteId here');
    }
    for (final row in read.rows) {
      if (row.amount > AccountNotes.maxAmount ||
          row.amount < -AccountNotes.maxAmount) {
        throw ArgumentError.value(row.amount, 'amount', 'beyond 10^15');
      }
      for (final value in [row.payee, row.text, row.reference]) {
        PersonNotes.oneLine(value);
      }
      for (final (name, value) in row.details) {
        PersonNotes.oneLine(name);
        PersonNotes.oneLine(value);
      }
    }
    // The Transactions there with a reference or details by date,
    // amount, payee and reference; those with neither, bare, by date and
    // amount, each with its payee.
    final there = <(Day, int, String?, String?), int>{};
    final bare = <(Day, int), List<String?>>{};
    for (final t in accounts.transactions(noteId)) {
      if (t.reference == null && t.details.isEmpty) {
        (bare[(t.date, t.amount)] ??= []).add(t.payee);
        continue;
      }
      final key = (t.date, t.amount, t.payee, t.reference);
      there[key] = (there[key] ?? 0) + 1;
    }
    final skip = List.filled(read.rows.length, false);
    for (final (i, row) in read.rows.indexed) {
      final payee = PersonNotes.oneLine(row.payee);
      final reference = PersonNotes.oneLine(row.reference);
      final key = (row.date, row.amount, payee, reference);
      final held = there[key] ?? 0;
      if (held > 0) {
        there[key] = held - 1;
        skip[i] = true;
      } else if (reference == null &&
          (bare[(row.date, row.amount)]?.remove(payee) ?? false)) {
        skip[i] = true;
      }
    }
    for (final (i, row) in read.rows.indexed) {
      final payees = bare[(row.date, row.amount)];
      if (skip[i] || payees == null || payees.isEmpty) continue;
      payees.removeLast();
      skip[i] = true;
    }
    final categories = AccountCategories(store);
    final adding = <(StatementRow, String?)>[];
    var skipped = 0;
    for (final (i, row) in read.rows.indexed) {
      if (skip[i]) {
        skipped++;
        continue;
      }
      final payee = PersonNotes.oneLine(row.payee);
      adding.add((
        row,
        payee == null ? null : categories.categoryForPayee(payee),
      ));
    }
    final added = <String>[];
    store.batch(() {
      for (final (row, category) in adding) {
        final id = '${TransactionKeys.prefix}${Store.newId()}';
        final now = store.clock().toUtc();
        store
          ..append(
            id,
            TransactionKeys.type,
            TransactionKeys.typeTransaction,
            date: now,
          )
          ..append(id, TransactionKeys.note, noteId, date: now)
          ..append(id, TransactionKeys.date, '${row.date}', date: now)
          ..append(id, TransactionKeys.amount, '${row.amount}', date: now);
        for (final (key, value) in [
          (TransactionKeys.payee, PersonNotes.oneLine(row.payee)),
          (TransactionKeys.category, PersonNotes.oneLine(category)),
          (TransactionKeys.text, PersonNotes.oneLine(row.text)),
          (TransactionKeys.reference, PersonNotes.oneLine(row.reference)),
          (
            TransactionKeys.details,
            AccountNotes.encodeDetails([
              for (final (name, value) in row.details)
                if ((PersonNotes.oneLine(name), PersonNotes.oneLine(value))
                    case (final n?, final v?))
                  (n, v),
            ]),
          ),
        ]) {
          if (value != null) store.append(id, key, value, date: now);
        }
        added.add(id);
      }
      if (read.columns case final columns?) {
        setImportColumns(noteId, columns);
      }
    });
    return StatementImport(
      added: added,
      skipped: skipped,
      refused: read.refused,
      pending: read.pending,
      otherCurrency: read.otherCurrency,
    );
  }

  /// Undo of an import: removes the Transactions [added] it added, in one
  /// batch, each that is still there and this Device may remove.
  void undoImport(Iterable<String> added) {
    final accounts = AccountNotes(store);
    store.batch(() {
      for (final id in added) {
        if (accounts.mayChangeTransaction(id)) accounts.trashTransaction(id);
      }
    });
  }

  /// The text of the file [bytes]: UTF-8 when they are valid UTF-8, a
  /// leading byte order mark dropped, else Windows-1252; CR LF and CR as
  /// LF. Null for more than [AccountStatementKeys.maxBytes].
  static String? decode(Uint8List bytes) {
    if (bytes.length > AccountStatementKeys.maxBytes) return null;
    bool bom(int at) =>
        bytes.length >= at + 3 &&
        bytes[at] == 0xef &&
        bytes[at + 1] == 0xbb &&
        bytes[at + 2] == 0xbf;
    final start = bom(0) ? 3 : 0;
    String text;
    try {
      // Dart drops a second byte order mark, which the desktop keeps.
      final read = utf8.decode(Uint8List.sublistView(bytes, start));
      text = bom(start) ? '﻿$read' : read;
    } on FormatException {
      text = String.fromCharCodes([
        for (final b in bytes)
          b >= 0x80 && b < 0xa0 ? _windows1252[b - 0x80] : b,
      ]);
    }
    return text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  }

  /// The characters of the bytes 0x80 to 0x9F in Windows-1252; the five
  /// it leaves undefined stand for themselves.
  static const _windows1252 = [
    0x20ac, 0x0081, 0x201a, 0x0192, 0x201e, 0x2026, 0x2020, 0x2021, //
    0x02c6, 0x2030, 0x0160, 0x2039, 0x0152, 0x008d, 0x017d, 0x008f, //
    0x0090, 0x2018, 0x2019, 0x201c, 0x201d, 0x2022, 0x2013, 0x2014, //
    0x02dc, 0x2122, 0x0161, 0x203a, 0x0153, 0x009d, 0x017e, 0x0178, //
  ];

  /// The rows of the CAMT.053 statement [text] for an Account in
  /// [currency] (ADR 0080); null when it holds no `BkToCstmrStmt`.
  /// Elements are matched by their local name and their path below the
  /// entry; every `Ntry` of a `Stmt` is one row, a batch booking too.
  static StatementRows? camtRows(String text, String? currency) {
    final stack = <String>[];
    var camt = false;
    var statement = 0;
    final accountCurrency = StringBuffer();
    _Entry? entry;
    final rows = <StatementRow>[];
    var refused = 0;
    String? other;
    for (final event in XmlReader(text).events()) {
      switch (event) {
        case XmlStart(:final tag):
          final name = _local(tag.name);
          if (name == 'BkToCstmrStmt') camt = true;
          if (entry != null) {
            entry.start(stack.sublist(entry.depth), name, tag);
          } else if (name == 'Stmt' &&
              !tag.empty &&
              stack.isNotEmpty &&
              stack.last == 'BkToCstmrStmt') {
            statement = stack.length + 1;
            accountCurrency.clear();
          } else if (name == 'Ntry' &&
              !tag.empty &&
              statement > 0 &&
              stack.length == statement) {
            entry = _Entry(stack.length + 1);
          }
          if (!tag.empty) stack.add(name);
        case XmlEnd():
          if (entry != null && stack.length == entry.depth) {
            switch (entry.row(currency, accountCurrency.toString())) {
              case _Booked(:final row):
                rows.add(row);
              case _Refused(currency: final named):
                refused++;
                other ??= named;
              case _NotBooked():
                break;
            }
            entry = null;
          }
          if (stack.length == statement) statement = 0;
          if (stack.isNotEmpty) stack.removeLast();
        case XmlText(:final text):
          if (entry != null) {
            entry.text(stack.sublist(entry.depth), text);
          } else if (statement > 0 &&
              stack.length == statement + 2 &&
              stack[statement] == 'Acct' &&
              stack[statement + 1] == 'Ccy') {
            accountCurrency.write(text);
          }
      }
    }
    if (!camt) return null;
    return StatementRows(
      kind: StatementKind.camt,
      rows: rows,
      refused: refused,
      otherCurrency: other,
    );
  }

  /// The separator of the CSV [text] and its rows read with it: of `;`, a
  /// tab and `,` the one whose most fields a row has, at least two, the
  /// most rows have; a tie goes to the first. Null when none reads a row
  /// of two fields.
  static (String, List<List<String>>)? csvRecords(String text) {
    (String, List<List<String>>)? best;
    var bestCount = 0;
    for (final separator in const [';', '\t', ',']) {
      final records = PasswordExports.records(text, separator: separator);
      var most = 0;
      var count = 0;
      for (final r in records) {
        if (r.length > most) {
          most = r.length;
          count = 0;
        }
        if (r.length == most) count++;
      }
      if (most < 2 || count <= bestCount) continue;
      best = (separator, records);
      bestCount = count;
    }
    return best;
  }

  /// The day a CSV field [field] names: `YYYY-MM-DD`, what follows it
  /// after a `T` or a space left out, `D.M.YYYY`, `D.M.YY` (20YY), or
  /// `D/M/YYYY`, as `M/D/YYYY` when [monthFirst]; null for anything else
  /// and a day there is not.
  static Day? csvDate(String field, {bool monthFirst = false}) {
    final text = PersonNotes.trimmed(field);
    if (text.length > 10 && (text[10] == 'T' || text[10] == ' ')) {
      if (_isoDay(text.substring(0, 10)) case final day?) return day;
    }
    if (_isoDay(text) case final day?) return day;
    final dotted = _numbers(text, '.');
    if (dotted case [final d, final m, final y]
        when d.length <= 2 &&
            m.length <= 2 &&
            (y.length == 4 || y.length == 2)) {
      return _day(y.length == 2 ? '20$y' : y, m, d);
    }
    final slashed = _numbers(text, '/');
    if (slashed case [final a, final b, final y]
        when a.length <= 2 && b.length <= 2 && y.length == 4) {
      return monthFirst ? _day(y, a, b) : _day(y, b, a);
    }
    return null;
  }

  /// Whether the slash dates of the CSV fields [fields] read month first:
  /// when some second number is above 12 and no first number is.
  static bool monthFirst(Iterable<String> fields) {
    var first = false;
    var second = false;
    for (final field in fields) {
      final slashed = _numbers(PersonNotes.trimmed(field), '/');
      if (slashed case [final a, final b, final y]
          when a.length <= 2 && b.length <= 2 && y.length == 4) {
        if (int.parse(a) > 12) first = true;
        if (int.parse(b) > 12) second = true;
      }
    }
    return second && !first;
  }

  /// The amount a CSV field [field] holds in the minor units of
  /// [currency] (ADR 0080): every character but `0` to `9`, `.`, `,`, `+`
  /// and `-` left out, a `+` or `-` before or a `-` after the digits its
  /// sign; of `.` and `,` both there the later the decimal sign, one there
  /// more than once grouping, one there once the decimal sign unless
  /// exactly three digits follow it and the currency has fewer than three
  /// decimals. Null for anything else, more decimals than the currency
  /// has but zeros, and beyond 10^15.
  static int? csvAmount(String field, String? currency) {
    var kept = String.fromCharCodes([
      for (final c in field.codeUnits)
        if ((c >= 0x30 && c <= 0x39) ||
            c == 0x2e ||
            c == 0x2c ||
            c == 0x2b ||
            c == 0x2d)
          c,
    ]);
    var negative = false;
    var signed = false;
    if (kept.startsWith('+') || kept.startsWith('-')) {
      negative = kept.startsWith('-');
      signed = true;
      kept = kept.substring(1);
    }
    if (kept.endsWith('-')) {
      if (signed) return null;
      negative = true;
      kept = kept.substring(0, kept.length - 1);
    }
    if (kept.contains('+') || kept.contains('-')) return null;
    if (!kept.codeUnits.any(_isDigit)) return null;
    final dots = '.'.allMatches(kept).length;
    final commas = ','.allMatches(kept).length;
    String? decimal;
    if (dots > 0 && commas > 0) {
      decimal = kept.lastIndexOf('.') > kept.lastIndexOf(',') ? '.' : ',';
      if ((decimal == '.' ? dots : commas) > 1) return null;
    } else if (dots == 1 || commas == 1) {
      final sign = dots == 1 ? '.' : ',';
      final after = kept.length - kept.indexOf(sign) - 1;
      final groups = after == 3 && AccountCurrencies.decimals(currency) < 3;
      if (!groups) decimal = sign;
    }
    final group = decimal == '.' ? ',' : (decimal == ',' ? '.' : null);
    var digits = kept;
    if (group != null) digits = digits.replaceAll(group, '');
    if (decimal == null) {
      digits = digits.replaceAll('.', '').replaceAll(',', '');
    }
    final cut = decimal == null ? -1 : digits.indexOf(decimal);
    final whole = cut < 0 ? digits : digits.substring(0, cut);
    final part = cut < 0 ? '' : digits.substring(cut + 1);
    final value = _minor(whole, part, currency);
    if (value == null) return null;
    return negative ? -value : value;
  }

  /// The amount of a CAMT `Amt` [text] in the minor units of [currency]:
  /// digits with at most one `.` before decimals; null for anything else,
  /// more decimals than the currency has but zeros, and beyond 10^15.
  static int? camtAmount(String text, String? currency) {
    final kept = PersonNotes.trimmed(text);
    final cut = kept.indexOf('.');
    final whole = cut < 0 ? kept : kept.substring(0, cut);
    final part = cut < 0 ? '' : kept.substring(cut + 1);
    if (whole.isEmpty || (cut >= 0 && part.isEmpty)) return null;
    if (!whole.codeUnits.every(_isDigit) || !part.codeUnits.every(_isDigit)) {
      return null;
    }
    return _minor(whole, part, currency);
  }

  /// [whole] and its decimals [part], ASCII digits, in the minor units of
  /// [currency]: null for more decimals than it has but zeros, and beyond
  /// 10^15.
  static int? _minor(String whole, String part, String? currency) {
    final decimals = AccountCurrencies.decimals(currency);
    if (part.length > decimals) {
      if (!part.substring(decimals).codeUnits.every((c) => c == 0x30)) {
        return null;
      }
      part = part.substring(0, decimals);
    }
    var value = 0;
    for (final c in '$whole${part.padRight(decimals, '0')}'.codeUnits) {
      value = value * 10 + (c - 0x30);
      if (value > AccountNotes.maxAmount) return null;
    }
    return value;
  }

  /// [value] cleaned as a row's payee, text and reference are: every run
  /// of spaces, tabs, CR and LF one space, then trimmed; null when empty.
  static String? clean(String? value) {
    if (value == null) return null;
    final out = StringBuffer();
    var blank = false;
    for (final c in value.codeUnits) {
      if (c == 0x20 || c == 0x09 || c == 0x0d || c == 0x0a) {
        blank = true;
        continue;
      }
      if (blank) out.write(' ');
      blank = false;
      out.writeCharCode(c);
    }
    if (blank) out.write(' ');
    final kept = PersonNotes.trimmed(out.toString());
    return kept.isEmpty ? null : kept;
  }

  /// The day `YYYY-MM-DD` [text] names, of ASCII digits; null for none.
  static Day? _isoDay(String text) {
    if (text.length != 10 || text[4] != '-' || text[7] != '-') return null;
    for (final i in [0, 1, 2, 3, 5, 6, 8, 9]) {
      if (!_isDigit(text.codeUnitAt(i))) return null;
    }
    return Day.tryParse(text);
  }

  /// The day of the year [y], month [m] and day [d], each ASCII digits;
  /// null for a day there is not.
  static Day? _day(String y, String m, String d) =>
      _isoDay('${y.padLeft(4, '0')}-${m.padLeft(2, '0')}-${d.padLeft(2, '0')}');

  /// The three parts of [text] apart by [sign], each one or more ASCII
  /// digits; null for anything else.
  static List<String>? _numbers(String text, String sign) {
    final parts = text.split(sign);
    if (parts.length != 3) return null;
    for (final p in parts) {
      if (p.isEmpty || !p.codeUnits.every(_isDigit)) return null;
    }
    return parts;
  }

  static bool _isDigit(int c) => c >= 0x30 && c <= 0x39;

  /// The name of an element without its namespace prefix.
  static String _local(String name) {
    final colon = name.lastIndexOf(':');
    return colon < 0 ? name : name.substring(colon + 1);
  }

  /// [text] with its ASCII letters in lower case.
  static String _asciiLower(String text) => String.fromCharCodes([
    for (final c in text.codeUnits) c >= 0x41 && c <= 0x5a ? c + 0x20 : c,
  ]);
}

/// What one CAMT entry gives.
sealed class _EntryRow {}

final class _Booked extends _EntryRow {
  final StatementRow row;
  _Booked(this.row);
}

/// Refused, for another [currency] when it was that.
final class _Refused extends _EntryRow {
  final String? currency;
  _Refused([this.currency]);
}

/// Pending or otherwise not booked: left out and not counted.
final class _NotBooked extends _EntryRow {}

/// One CAMT `Ntry` as it is read: the texts of each element below it by
/// its path, one per element in their order, of its first `TxDtls` only.
class _Entry {
  /// How deep its children lie.
  final int depth;
  final _texts = <String, List<StringBuffer>>{};
  String? _amountCurrency;
  var _transactions = 0;

  _Entry(this.depth);

  static const _details = 'NtryDtls/TxDtls';

  /// An element [name] starts at [path] below the entry.
  void start(List<String> path, String name, XmlTag tag) {
    final at = [...path, name].join('/');
    if (at == _details) _transactions++;
    if (!_mine(at)) return;
    (_texts[at] ??= []).add(StringBuffer());
    if (at == 'Amt') _amountCurrency = tag.attribute('Ccy');
  }

  /// [text] of the element at [path] below the entry.
  void text(List<String> path, String text) {
    if (path.isEmpty) return;
    final at = path.join('/');
    if (!_mine(at)) return;
    _texts[at]?.last.write(text);
  }

  /// Whether the element at [at] is read: not inside a `TxDtls` after the
  /// first.
  bool _mine(String at) =>
      _transactions <= 1 || !(at == _details || at.startsWith('$_details/'));

  String? _first(String at) => _texts[at]?.first.toString();

  String _trimmed(String at) => PersonNotes.trimmed(_first(at) ?? '');

  /// The row it is for an Account in [currency], the statement's account
  /// in [accountCurrency].
  _EntryRow row(String? currency, String accountCurrency) {
    if (_texts.containsKey('Sts')) {
      var status = _trimmed('Sts');
      if (status.isEmpty) status = _trimmed('Sts/Cd');
      if (status != 'BOOK') return _NotBooked();
    }
    var ccy = PersonNotes.trimmed(_amountCurrency ?? '');
    if (ccy.isEmpty) ccy = PersonNotes.trimmed(accountCurrency);
    if (currency != null && ccy.isNotEmpty && ccy != currency) {
      return _Refused(ccy);
    }
    Day? date;
    for (final (at, cut) in const [
      ('BookgDt/Dt', false),
      ('BookgDt/DtTm', true),
      ('ValDt/Dt', false),
      ('ValDt/DtTm', true),
    ]) {
      final text = _trimmed(at);
      if (text.isEmpty) continue;
      date = AccountStatements._isoDay(
        cut ? String.fromCharCodes(text.runes.take(10)) : text,
      );
      break;
    }
    if (date == null) return _Refused();
    final sign = switch (_trimmed('CdtDbtInd')) {
      'CRDT' => 1,
      'DBIT' => -1,
      _ => 0,
    };
    final amount = AccountStatements.camtAmount(_first('Amt') ?? '', currency);
    if (sign == 0 || amount == null) return _Refused();
    String? clean(String at) => AccountStatements.clean(_first(at));
    String? payee;
    String? text;
    if (_transactions == 1) {
      final party = sign < 0 ? 'Cdtr' : 'Dbtr';
      payee =
          clean('$_details/RltdPties/$party/Nm') ??
          clean('$_details/RltdPties/$party/Pty/Nm');
      text = AccountStatements.clean(
        [
          for (final line
              in _texts['$_details/RmtInf/Ustrd'] ?? <StringBuffer>[])
            line.toString(),
        ].join(' '),
      );
    }
    text ??= clean('AddtlNtryInf');
    final endToEnd = clean('$_details/Refs/EndToEndId');
    final reference =
        clean('AcctSvcrRef') ??
        clean('$_details/Refs/AcctSvcrRef') ??
        clean('NtryRef') ??
        (endToEnd == 'NOTPROVIDED' ? null : endToEnd);
    return _Booked(
      StatementRow(
        date: date,
        amount: sign * amount,
        payee: payee,
        text: text,
        reference: reference,
        details: _detailsOf(sign),
      ),
    );
  }

  /// The details of the entry (obf-1362, ADR 0090), named as a DKB CSV
  /// file names its columns, each when it is there, in this order: the
  /// value date, the bank's code of the booking, and of its one
  /// `TxDtls` the other party's IBAN (the creditor's for money out
  /// [sign] < 0, the debtor's for money in), the creditor's identifier
  /// and the mandate's reference.
  List<(String, String)> _detailsOf(int sign) {
    String? clean(String at) => AccountStatements.clean(_first(at));
    final valued =
        clean('ValDt/Dt') ??
        AccountStatements.clean(
          String.fromCharCodes(_trimmed('ValDt/DtTm').runes.take(10)),
        );
    final domain = [
      for (final at in const [
        'BkTxCd/Domn/Cd',
        'BkTxCd/Domn/Fmly/Cd',
        'BkTxCd/Domn/Fmly/SubFmlyCd',
      ])
        ?clean(at),
    ];
    final code =
        clean('BkTxCd/Prtry/Cd') ?? (domain.isEmpty ? null : domain.join('/'));
    String? iban;
    String? creditor;
    String? mandate;
    if (_transactions == 1) {
      final account = sign < 0 ? 'CdtrAcct' : 'DbtrAcct';
      iban = clean('$_details/RltdPties/$account/Id/IBAN');
      creditor =
          clean('$_details/RltdPties/Cdtr/Id/PrvtId/Othr/Id') ??
          clean('$_details/RltdPties/Cdtr/Pty/Id/PrvtId/Othr/Id');
      mandate = clean('$_details/Refs/MndtId');
    }
    return [
      for (final (name, value) in [
        ('Wertstellung', valued),
        ('Umsatztyp', code),
        ('IBAN', iban),
        ('Gläubiger-ID', creditor),
        ('Mandatsreferenz', mandate),
      ])
        if (value != null) (name, value),
    ];
  }
}

/// A CSV file split into its header, at [header], and the rows after it
/// whose fields are not all empty, for an Account in [currency].
class _Csv {
  final List<String> _header;
  final List<List<String>> _rows;
  final String? currency;

  _Csv(List<List<String>> records, int header, this.currency)
    : _header = [
        for (final f in records.elementAtOrNull(header) ?? const <String>[])
          PersonNotes.trimmed(f),
      ],
      _rows = [
        for (final r in records.skip(header + 1))
          if (r.any((f) => PersonNotes.trimmed(f).isNotEmpty)) r,
      ];

  /// The names of the header, each once, those empty left out.
  List<String> get names {
    final seen = <String>{};
    return [
      for (final n in _header)
        if (n.isNotEmpty && seen.add(n)) n,
    ];
  }

  /// What the header suggests: the [remembered] names it holds, then for
  /// each column still open the first name holding one of its words, in
  /// their order, a name suggested once; but the payee of money in may be
  /// that of money out, and when only one payee is found the other is
  /// suggested the same (obf-1362, ADR 0090).
  SuggestedColumns suggest(ImportColumns? remembered) {
    final all = names;
    final taken = <String>{};
    String? held(String? name) =>
        name != null && all.contains(name) && taken.add(name) ? name : null;
    final date = held(remembered?.date);
    final amount = held(remembered?.amount);
    final payeeOut = held(remembered?.payeeOut);
    final rememberedIn = remembered?.payeeIn;
    final payeeIn = rememberedIn != null && rememberedIn == payeeOut
        ? payeeOut
        : held(rememberedIn);
    final text = [
      for (final name in remembered?.text ?? const <String>[]) ?held(name),
    ];
    final status = held(remembered?.status);
    final reference = held(remembered?.reference);
    String? byWords(List<String> words, [String? also]) {
      for (final word in words) {
        for (final name in all) {
          if (taken.contains(name) && name != also) continue;
          if (AccountStatements._asciiLower(name).contains(word)) {
            taken.add(name);
            return name;
          }
        }
      }
      return null;
    }

    final suggestedDate = date ?? byWords(AccountStatementKeys.dateWords);
    final suggestedAmount = amount ?? byWords(AccountStatementKeys.amountWords);
    var out = payeeOut ?? byWords(AccountStatementKeys.payeeOutWords);
    var into = payeeIn ?? byWords(AccountStatementKeys.payeeInWords, out);
    out ??= into;
    into ??= out;
    return SuggestedColumns(
      date: suggestedDate,
      amount: suggestedAmount,
      payeeOut: out,
      payeeIn: into,
      text: text.isNotEmpty ? text : [?byWords(AccountStatementKeys.textWords)],
      status: status ?? byWords(AccountStatementKeys.statusWords),
      reference: reference ?? byWords(AccountStatementKeys.referenceWords),
    );
  }

  /// The rows [columns] read: a row whose status is pending left out and
  /// counted, one whose date or amount does not read refused, every row
  /// when a column is not in the header. A row's payee is that of money
  /// out for an amount below zero or zero, that of money in above; its
  /// text the values of the text columns joined; its details every other
  /// column of a name, in their order, each that holds a value
  /// (obf-1362, ADR 0090).
  StatementRows rowsWith(ImportColumns columns) {
    int? at(String? name) => name == null ? null : _header.indexOf(name);
    final date = _header.indexOf(columns.date);
    final amount = _header.indexOf(columns.amount);
    final payeeOut = at(columns.payeeOut);
    final payeeIn = at(columns.payeeIn);
    final text = [for (final name in columns.text) _header.indexOf(name)];
    final status = at(columns.status);
    final reference = at(columns.reference);
    final picked = {
      date,
      amount,
      ?payeeOut,
      ?payeeIn,
      ...text,
      ?status,
      ?reference,
    };
    if (picked.contains(-1)) {
      return StatementRows(
        kind: StatementKind.csv,
        rows: const [],
        refused: _rows.length,
        columns: columns,
      );
    }
    String field(List<String> row, int i) => row.elementAtOrNull(i) ?? '';
    String? cleaned(List<String> row, int? i) =>
        i == null ? null : AccountStatements.clean(field(row, i));
    final booked = [
      for (final r in _rows)
        if (status == null ||
            !AccountStatementKeys.pendingStatuses.contains(
              AccountStatements._asciiLower(
                PersonNotes.trimmed(field(r, status)),
              ),
            ))
          r,
    ];
    final monthFirst = AccountStatements.monthFirst([
      for (final r in booked) field(r, date),
    ]);
    final rows = <StatementRow>[];
    var refused = 0;
    for (final r in booked) {
      final day = AccountStatements.csvDate(
        field(r, date),
        monthFirst: monthFirst,
      );
      final minor = AccountStatements.csvAmount(field(r, amount), currency);
      if (day == null || minor == null) {
        refused++;
        continue;
      }
      final texts = [for (final i in text) ?cleaned(r, i)];
      rows.add(
        StatementRow(
          date: day,
          amount: minor,
          payee: cleaned(r, minor > 0 ? payeeIn : payeeOut),
          text: texts.isEmpty
              ? null
              : texts.join(AccountStatementKeys.textJoin),
          reference: cleaned(r, reference),
          details: [
            for (final (i, name) in _header.indexed)
              if (!picked.contains(i))
                if ((AccountStatements.clean(name), cleaned(r, i)) case (
                  final n?,
                  final v?,
                ))
                  (n, v),
          ],
        ),
      );
    }
    return StatementRows(
      kind: StatementKind.csv,
      rows: rows,
      refused: refused,
      pending: _rows.length - booked.length,
      columns: columns,
    );
  }
}
