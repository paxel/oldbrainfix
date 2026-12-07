import 'dart:convert';
import 'dart:typed_data';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'people_test.dart' show device;
import 'shared_areas_test.dart' show exchange, ticking;

/// A camt.053.001.02 statement as banks write it: a booked debit with one
/// transaction, a pending one, a batch booking, one in another currency
/// and a credit whose only reference is NOTPROVIDED.
const _camt02 = '''<?xml version="1.0" encoding="UTF-8"?>
<Document xmlns="urn:iso:std:iso:20022:tech:xsd:camt.053.001.02">
<BkToCstmrStmt>
<GrpHdr><MsgId>1</MsgId></GrpHdr>
<Stmt>
<Id>1</Id>
<Acct><Id><IBAN>DE00</IBAN></Id><Ccy>EUR</Ccy><Ownr><Nm>Ann</Nm></Ownr></Acct>
<Bal><Amt Ccy="EUR">100.00</Amt><CdtDbtInd>CRDT</CdtDbtInd><Dt><Dt>2026-01-01</Dt></Dt></Bal>
<Ntry>
<Amt Ccy="EUR">12.50</Amt><CdtDbtInd>DBIT</CdtDbtInd><Sts>BOOK</Sts>
<BookgDt><Dt>2026-01-05</Dt></BookgDt><ValDt><Dt>2026-01-06</Dt></ValDt>
<AcctSvcrRef>REF-1</AcctSvcrRef>
<NtryDtls><TxDtls>
<Refs><EndToEndId>E2E-1</EndToEndId></Refs>
<AmtDtls><TxAmt><Amt Ccy="EUR">99.99</Amt></TxAmt></AmtDtls>
<RltdPties><Dbtr><Nm>Ann</Nm></Dbtr><Cdtr><Nm>REWE  Markt
 GmbH</Nm></Cdtr></RltdPties>
<RmtInf><Ustrd>Einkauf</Ustrd><Ustrd> Filiale 12 </Ustrd></RmtInf>
</TxDtls></NtryDtls>
<AddtlNtryInf>Lastschrift</AddtlNtryInf>
</Ntry>
<Ntry>
<Amt Ccy="EUR">5.00</Amt><CdtDbtInd>DBIT</CdtDbtInd><Sts>PDNG</Sts>
<BookgDt><Dt>2026-01-07</Dt></BookgDt>
</Ntry>
<Ntry>
<NtryRef>BATCH-7</NtryRef>
<Amt Ccy="EUR">30.00</Amt><CdtDbtInd>DBIT</CdtDbtInd><Sts>BOOK</Sts>
<BookgDt><Dt>2026-01-08</Dt></BookgDt>
<NtryDtls><Btch><NbOfTxs>2</NbOfTxs></Btch>
<TxDtls><Refs><EndToEndId>A</EndToEndId></Refs><RltdPties><Cdtr><Nm>One</Nm></Cdtr></RltdPties></TxDtls>
<TxDtls><Refs><EndToEndId>B</EndToEndId></Refs><RltdPties><Cdtr><Nm>Two</Nm></Cdtr></RltdPties></TxDtls>
</NtryDtls>
<AddtlNtryInf>Sammler</AddtlNtryInf>
</Ntry>
<Ntry>
<Amt Ccy="USD">9.00</Amt><CdtDbtInd>DBIT</CdtDbtInd><Sts>BOOK</Sts>
<BookgDt><Dt>2026-01-09</Dt></BookgDt>
</Ntry>
<Ntry>
<Amt>1500</Amt><CdtDbtInd>CRDT</CdtDbtInd>
<ValDt><DtTm>2026-01-10T08:00:00</DtTm></ValDt>
<NtryDtls><TxDtls><Refs><EndToEndId>NOTPROVIDED</EndToEndId></Refs>
<RltdPties><Dbtr><Nm>Employer &amp; Co</Nm></Dbtr></RltdPties></TxDtls></NtryDtls>
</Ntry>
</Stmt>
</BkToCstmrStmt>
</Document>
''';

/// A camt.053.001.08 statement with namespace prefixes: its status in
/// `Cd`, its parties in `Pty`, its day as a date and time.
const _camt08 = '''<?xml version="1.0"?>
<c:Document xmlns:c="urn:iso:std:iso:20022:tech:xsd:camt.053.001.08">
<c:BkToCstmrStmt><c:Stmt>
<c:Acct><c:Ccy>EUR</c:Ccy></c:Acct>
<c:Ntry>
<c:Amt Ccy="EUR">12.50</c:Amt><c:CdtDbtInd>DBIT</c:CdtDbtInd>
<c:Sts><c:Cd>BOOK</c:Cd></c:Sts>
<c:BookgDt><c:DtTm>2026-01-05T10:11:12+01:00</c:DtTm></c:BookgDt>
<c:AcctSvcrRef>REF-1</c:AcctSvcrRef>
<c:NtryDtls><c:TxDtls><c:RltdPties><c:Cdtr><c:Pty><c:Nm>REWE Markt GmbH</c:Nm></c:Pty></c:Cdtr></c:RltdPties>
<c:RmtInf><c:Ustrd><![CDATA[Einkauf <Filiale>]]></c:Ustrd></c:RmtInf></c:TxDtls></c:NtryDtls>
</c:Ntry>
<c:Ntry>
<c:Amt Ccy="EUR">2.000</c:Amt><c:CdtDbtInd>CRDT</c:CdtDbtInd>
<c:Sts><c:Cd>BOOK</c:Cd></c:Sts>
<c:BookgDt><c:Dt>2026-01-11</c:Dt></c:BookgDt>
<c:NtryDtls><c:TxDtls><c:RltdPties><c:Dbtr><c:Pty><c:Nm>Bank</c:Nm></c:Pty></c:Dbtr></c:RltdPties></c:TxDtls></c:NtryDtls>
</c:Ntry>
<c:Ntry>
<c:Amt Ccy="EUR">1.001</c:Amt><c:CdtDbtInd>CRDT</c:CdtDbtInd>
<c:BookgDt><c:Dt>2026-01-12</c:Dt></c:BookgDt>
</c:Ntry>
<c:Ntry>
<c:Amt Ccy="EUR">3.00</c:Amt><c:CdtDbtInd>CRDT</c:CdtDbtInd>
<c:BookgDt><c:Dt>2026-02-30</c:Dt></c:BookgDt>
</c:Ntry>
<c:Ntry>
<c:Amt Ccy="EUR">3.00</c:Amt>
<c:BookgDt><c:Dt>2026-01-13</c:Dt></c:BookgDt>
</c:Ntry>
</c:Stmt></c:BkToCstmrStmt>
</c:Document>
''';

Uint8List _utf8(String text) => Uint8List.fromList(utf8.encode(text));

void main() {
  late DateTime Function() clock;
  late Store ann;
  late AccountStatements statements;
  late AccountNotes accounts;
  late String giro;

  setUp(() {
    clock = ticking();
    ann = device(clock, 'Ann');
    statements = AccountStatements(ann);
    accounts = AccountNotes(ann);
    giro = Notes(ann).capture('Giro').id;
    accounts.make(giro, 'EUR');
  });

  StatementRows ready(StatementReading reading) => switch (reading) {
    StatementReady(:final rows) => rows,
    _ => throw StateError('not ready: $reading'),
  };

  StatementTable table(StatementReading reading) => switch (reading) {
    final StatementTable t => t,
    _ => throw StateError('no table: $reading'),
  };

  group('reading the bytes', () {
    test('takes UTF-8, a byte order mark dropped, else Windows-1252', () {
      expect(
        AccountStatements.decode(
          Uint8List.fromList([0xef, 0xbb, 0xbf, ...utf8.encode('ä\r\nb\rc')]),
        ),
        'ä\nb\nc',
      );
      expect(
        AccountStatements.decode(Uint8List.fromList([0x80, 0xe4, 0x81, 0x9f])),
        '€ä\u0081Ÿ',
      );
      // A second byte order mark stays, as the desktop keeps it.
      expect(
        AccountStatements.decode(
          Uint8List.fromList([0xef, 0xbb, 0xbf, 0xef, 0xbb, 0xbf, 0x41]),
        ),
        '﻿A',
      );
      expect(
        AccountStatements.decode(Uint8List(AccountStatementKeys.maxBytes + 1)),
        isNull,
      );
      expect(
        AccountStatements.decode(Uint8List(AccountStatementKeys.maxBytes)),
        hasLength(AccountStatementKeys.maxBytes),
      );
    });

    test('finds no statement in XML other than CAMT or one column', () {
      for (final text in [
        '  <html><body>x</body></html>',
        'one\ncolumn\n',
        '',
      ]) {
        expect(
          statements.read(giro, _utf8(text)),
          isA<NoStatement>(),
          reason: text,
        );
      }
      expect(
        () => statements.read('note:none', _utf8('a;b')),
        throwsArgumentError,
      );
    });
  });

  group('CAMT', () {
    test('reads each booked entry as one row', () {
      final read = ready(statements.read(giro, _utf8(_camt02)));
      expect(read.kind, StatementKind.camt);
      expect(read.columns, isNull);
      expect(read.rows, [
        StatementRow(
          date: Day(2026, 1, 5),
          amount: -1250,
          payee: 'REWE Markt GmbH',
          text: 'Einkauf Filiale 12',
          reference: 'REF-1',
        ),
        // A batch booking stays one row, told by the entry's text.
        StatementRow(
          date: Day(2026, 1, 8),
          amount: -3000,
          text: 'Sammler',
          reference: 'BATCH-7',
        ),
        StatementRow(
          date: Day(2026, 1, 10),
          amount: 150000,
          payee: 'Employer & Co',
        ),
      ]);
      // The pending one is left out; the one in dollars is refused.
      expect(read.refused, 1);
      expect(read.otherCurrency, 'USD');
    });

    test('reads later versions with prefixes, Cd and Pty alike', () {
      final read = ready(statements.read(giro, _utf8('\n  $_camt08')));
      expect(read.rows, [
        StatementRow(
          date: Day(2026, 1, 5),
          amount: -1250,
          payee: 'REWE Markt GmbH',
          text: 'Einkauf <Filiale>',
          reference: 'REF-1',
        ),
        StatementRow(date: Day(2026, 1, 11), amount: 200, payee: 'Bank'),
      ]);
      // More decimals than euros have, a day there is not and no credit
      // or debit.
      expect(read.refused, 3);
      expect(read.otherCurrency, isNull);
    });

    test('takes every currency for an Account without one', () {
      final rows = AccountStatements.camtRows(_camt02, null);
      expect(rows?.rows, hasLength(4));
      expect(rows?.refused, 0);
      expect(AccountStatements.camtRows('<a><Stmt/></a>', 'EUR'), isNull);
    });
  });

  group('CSV', () {
    const sparkasse =
        'Kontonummer;DE00\n'
        '\n'
        '"Buchungstag";"Valutadatum";"Name Zahlungsbeteiligter";'
        '"Verwendungszweck";"Betrag (€)"\n'
        '05.01.2026;05.01.2026;"REWE";"Einkauf; Filiale";-12,50\n'
        ';;;;\n'
        '06.01.26;06.01.26;Arbeitgeber;Lohn;"1.500,00"\n'
        'x;y;z;w;v\n';

    test('chooses the separator of the most rows of the most fields', () {
      expect(AccountStatements.csvRecords(sparkasse)?.$1, ';');
      expect(
        AccountStatements.csvRecords(
          'Date,Amount,Payee\n1/2/2026,"1,234.50",Shop, Inc\n',
        )?.$1,
        ',',
      );
      expect(AccountStatements.csvRecords('a\tb\n1\t2\n')?.$1, '\t');
      // Every one reads the same: the first wins.
      expect(AccountStatements.csvRecords('a;b,c\tc\n')?.$1, ';');
      expect(AccountStatements.csvRecords('single\nfield\n'), isNull);
    });

    test('reads days in every written way', () {
      Day? day(String text, [bool monthFirst = false]) =>
          AccountStatements.csvDate(text, monthFirst: monthFirst);
      expect(day(' 2026-01-05 '), Day(2026, 1, 5));
      expect(day('2026-01-05T10:00:00Z'), Day(2026, 1, 5));
      expect(day('2026-01-05 10:00'), Day(2026, 1, 5));
      expect(day('5.1.2026'), Day(2026, 1, 5));
      expect(day('05.01.26'), Day(2026, 1, 5));
      expect(day('5/1/2026'), Day(2026, 1, 5));
      expect(day('5/1/2026', true), Day(2026, 5, 1));
      for (final none in [
        '2026-02-30',
        '2026-1-5',
        '31.2.2026',
        '5.1.026',
        '5/1/26',
        '1.2.3.4',
        '2026-01-05X',
        '05.01.2026 10:00',
        '５.1.2026',
        '',
      ]) {
        expect(day(none), isNull, reason: none);
      }
      expect(AccountStatements.monthFirst(['1/13/2026', '2/1/2026']), isTrue);
      expect(AccountStatements.monthFirst(['1/13/2026', '13/1/2026']), isFalse);
      expect(AccountStatements.monthFirst(['5/6/2026']), isFalse);
    });

    test('reads amounts in every written way', () {
      int? eur(String text) => AccountStatements.csvAmount(text, 'EUR');
      expect(eur('-12,50'), -1250);
      expect(eur('12,50-'), -1250);
      expect(eur('+3'), 300);
      expect(eur('1.234,56 €'), 123456);
      expect(eur('1,234.56'), 123456);
      expect(eur("1'234.50 EUR"), 123450);
      expect(eur('1 234,5'), 123450);
      expect(eur('1.234'), 123400);
      expect(eur('1.234.567'), 123456700);
      expect(eur('12,5000'), 1250);
      // Three digits after one sign group thousands.
      expect(eur('12,501'), 1250100);
      expect(eur('.5'), 50);
      expect(AccountStatements.csvAmount('1.234', 'KWD'), 1234);
      expect(AccountStatements.csvAmount('1.234', 'JPY'), 1234);
      expect(AccountStatements.csvAmount('1.5', 'JPY'), isNull);
      for (final none in [
        '',
        'abc',
        '12,5011',
        '1.2,3,4',
        '--1',
        '+1-',
        '1-2',
        '10000000000000,01',
      ]) {
        expect(eur(none), isNull, reason: none);
      }
      expect(eur('10000000000000'), AccountNotes.maxAmount);
    });

    test('asks for the columns first, suggesting them by their names', () {
      final t = table(statements.read(giro, _utf8(sparkasse)));
      expect(t.separator, ';');
      expect(t.columns, [
        'Buchungstag',
        'Valutadatum',
        'Name Zahlungsbeteiligter',
        'Verwendungszweck',
        'Betrag (€)',
      ]);
      expect(t.suggested.date, 'Buchungstag');
      expect(t.suggested.amount, 'Betrag (€)');
      expect(t.suggested.payee, 'Name Zahlungsbeteiligter');
      expect(t.suggested.text, 'Verwendungszweck');
      final columns = t.suggested.columns;
      expect(columns, isNotNull);
      if (columns == null) return;
      expect(
        t.preview(columns),
        StatementRow(
          date: Day(2026, 1, 5),
          amount: -1250,
          payee: 'REWE',
          text: 'Einkauf; Filiale',
        ),
      );
      final rows = t.rowsWith(columns);
      expect(rows.rows, hasLength(2));
      // The empty row is not counted; the last one does not read.
      expect(rows.refused, 1);
      expect(rows.columns, columns);
      // Columns that read no row.
      final wrong = ImportColumns(
        date: 'Verwendungszweck',
        amount: 'Betrag (€)',
      );
      expect(t.preview(wrong), isNull);
      expect(
        t.preview(const ImportColumns(date: 'Nothing', amount: 'Betrag (€)')),
        isNull,
      );
    });

    test('remembers the columns and asks nothing the next time', () {
      final t = table(statements.read(giro, _utf8(sparkasse)));
      final columns = t.suggested.columns;
      if (columns == null) fail('no columns');
      statements.importRows(giro, t.rowsWith(columns));
      expect(statements.importColumns(giro), columns);
      expect(
        ann.current(
          PersonSettingKeys.entity,
          AccountStatementKeys.importColumns(giro),
        ),
        '{"amount":"Betrag (€)","date":"Buchungstag",'
        '"payee":"Name Zahlungsbeteiligter","text":"Verwendungszweck"}',
      );
      // A longer preamble, read by the remembered names.
      final next = ready(
        statements.read(giro, _utf8('Bank;x;y\nZeitraum;1;2\n$sparkasse')),
      );
      expect(next.columns, columns);
      expect(next.rows, hasLength(2));
      // A header without them asks again, suggesting those it holds.
      final other = table(
        statements.read(
          giro,
          _utf8('Buchungstag;Betrag (€);Empfänger\n05.01.2026;1;x\n'),
        ),
      );
      expect(other.suggested.date, 'Buchungstag');
      expect(other.suggested.amount, 'Betrag (€)');
      expect(other.suggested.payee, 'Empfänger');
      expect(other.suggested.text, isNull);
      // A header with them but no row that reads with them asks again.
      final unread = table(
        statements.read(
          giro,
          _utf8(
            'Buchungstag;Betrag (€);Name Zahlungsbeteiligter;Verwendungszweck\n'
            'soon;1;x;y\n',
          ),
        ),
      );
      expect(unread.suggested.columns, columns);
    });
  });

  group('the remembered columns', () {
    test('read only what no app writes as none', () {
      expect(
        ImportColumns.read('{"date":" Tag ","amount":"Betrag","payee":""}'),
        const ImportColumns(date: 'Tag', amount: 'Betrag'),
      );
      expect(
        ImportColumns.read(
          '{"date":"Tag","amount":"Betrag","text":null,"x":1}',
        ),
        const ImportColumns(date: 'Tag', amount: 'Betrag'),
      );
      for (final value in [
        null,
        '',
        '[]',
        '"x"',
        '{"date":"Tag"}',
        '{"date":"","amount":"Betrag"}',
        '{"date":"Tag","amount":1}',
        '{"date":"Tag","amount":"Betrag","payee":2}',
      ]) {
        expect(ImportColumns.read(value), isNull, reason: value);
      }
    });

    test('are written once and forgotten with null', () {
      const columns = ImportColumns(date: 'Tag', amount: 'Betrag');
      statements.setImportColumns(giro, columns);
      final written = ann.allEntries().length;
      statements.setImportColumns(giro, columns);
      expect(ann.allEntries().length, written);
      statements.setImportColumns(giro, null);
      expect(statements.importColumns(giro), isNull);
    });

    test("what another person's Device wrote counts for nothing", () {
      final ben = device(clock, 'Ben');
      final area = ann.share(Places(ann).addArea('Household').id);
      exchange(ben, ann, inviting: Invite(area, role: AreaRole.member));
      const columns = ImportColumns(date: 'Tag', amount: 'Betrag');
      statements.setImportColumns(giro, columns);
      exchange(ben, ann);
      final forged = ben.append(
        PersonSettingKeys.entity,
        AccountStatementKeys.importColumns(giro),
        '{"amount":"Text","date":"Tag"}',
      );
      ann.applyEntries([forged], verifiedDevice: ben.deviceId);
      expect(ann.allEntries().map((e) => e.id), contains(forged.id));
      expect(statements.importColumns(giro), columns);
    });
  });

  group('importing', () {
    test('adds in one batch, skips what is there, fills categories', () {
      AccountCategories(ann)
          .setPayeeRule('rewe markt gmbh', 'oldbrainfix.food');
      final read = ready(statements.read(giro, _utf8(_camt02)));
      final before = ann.allEntries().length;
      final done = statements.importRows(giro, read);
      expect(done.added, hasLength(3));
      expect(done.skipped, 0);
      expect(done.refused, 1);
      expect(done.otherCurrency, 'USD');
      final first = accounts.transactionById(done.added.first);
      expect(first?.category, 'oldbrainfix.food');
      expect(first?.reference, 'REF-1');
      expect(first?.payee, 'REWE Markt GmbH');
      expect(accounts.transactionById(done.added.last)?.reference, isNull);
      expect(accounts.balance(giro), -1250 - 3000 + 150000);
      // Four entries each, and one for each value there.
      expect(ann.allEntries().length - before, 4 * 3 + 4 + 2 + 1);
      // Again: nothing comes in.
      final again = statements.importRows(giro, read);
      expect(again.added, isEmpty);
      expect(again.skipped, 3);
      // An overlapping statement adds only the new rows.
      final later = statements.importRows(
        giro,
        ready(statements.read(giro, _utf8(_camt08))),
      );
      expect(later.added, hasLength(1));
      expect(later.skipped, 1);
    });

    test('counts equal rows: each one there skips one', () {
      final coffee = StatementRow(
        date: Day(2026, 1, 5),
        amount: -300,
        payee: 'Café',
      );
      final rows = StatementRows(
        kind: StatementKind.csv,
        rows: [coffee, coffee],
      );
      expect(statements.importRows(giro, rows).added, hasLength(2));
      expect(statements.importRows(giro, rows).added, isEmpty);
      // One typed by hand with a reference does not match one without.
      accounts.add(giro, date: Day(2026, 1, 6), amount: -300, payee: 'Café');
      final third = StatementRows(
        kind: StatementKind.csv,
        rows: [
          coffee,
          coffee,
          coffee,
          StatementRow(date: Day(2026, 1, 6), amount: -300, payee: 'Café'),
          StatementRow(
            date: Day(2026, 1, 6),
            amount: -300,
            payee: 'Café',
            reference: 'R',
          ),
        ],
      );
      final done = statements.importRows(giro, third);
      expect(done.skipped, 3);
      expect(done.added, hasLength(2));
    });

    test('brings back what was removed, and Undo removes what it added', () {
      final read = ready(statements.read(giro, _utf8(_camt02)));
      final done = statements.importRows(giro, read);
      accounts.trashTransaction(done.added.first);
      final again = statements.importRows(giro, read);
      expect(again.added, hasLength(1));
      expect(again.skipped, 2);
      statements.undoImport(again.added);
      expect(accounts.transactionById(again.added.single)?.isTrashed, isTrue);
      expect(accounts.transactions(giro), hasLength(2));
      // Undone twice: nothing more.
      final written = ann.allEntries().length;
      statements.undoImport(again.added);
      expect(ann.allEntries().length, written);
    });

    test('an edit keeps the reference', () {
      final done = statements.importRows(
        giro,
        ready(statements.read(giro, _utf8(_camt02))),
      );
      final id = done.added.first;
      accounts.editTransaction(
        id,
        date: Day(2026, 1, 4),
        amount: -1300,
        payee: 'Rewe',
        text: 'Changed',
      );
      expect(accounts.transactionById(id)?.reference, 'REF-1');
      expect(accounts.transactionById(id)?.payee, 'Rewe');
    });

    test('writes nothing for a row no form takes, nor where it may not', () {
      final plain = Notes(ann).capture('Plain').id;
      final written = ann.allEntries().length;
      for (final row in [
        StatementRow(date: Day(2026, 1, 1), amount: 1, payee: 'a\nb'),
        StatementRow(date: Day(2026, 1, 1), amount: AccountNotes.maxAmount + 1),
      ]) {
        expect(
          () => statements.importRows(
            giro,
            StatementRows(
              kind: StatementKind.csv,
              rows: [
                StatementRow(date: Day(2026, 1, 1), amount: 1),
                row,
              ],
            ),
          ),
          throwsArgumentError,
        );
      }
      expect(statements.mayImport(plain), isFalse);
      expect(
        () => statements.importRows(
          plain,
          StatementRows(
            kind: StatementKind.csv,
            rows: [StatementRow(date: Day(2026, 1, 1), amount: 1)],
          ),
        ),
        throwsStateError,
      );
      expect(ann.allEntries().length, written);
    });
  });
}
