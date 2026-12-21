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

/// A camt.053 statement of the details an import keeps (obf-1362): a
/// direct debit with its mandate, a credit in the 08 layout and a batch
/// booking.
const _camtDetails = '''<?xml version="1.0"?>
<Document><BkToCstmrStmt><Stmt><Acct><Ccy>EUR</Ccy></Acct>
<Ntry>
<Amt Ccy="EUR">29.99</Amt><CdtDbtInd>DBIT</CdtDbtInd><Sts>BOOK</Sts>
<BookgDt><Dt>2026-04-03</Dt></BookgDt><ValDt><DtTm>2026-04-04T00:00:00+02:00</DtTm></ValDt>
<BkTxCd><Domn><Cd>PMNT</Cd><Fmly><Cd>RDDT</Cd><SubFmlyCd>ESDD</SubFmlyCd></Fmly></Domn><Prtry><Cd>NDDT+105</Cd></Prtry></BkTxCd>
<NtryDtls><TxDtls>
<Refs><MndtId>MOBIL-1</MndtId></Refs>
<RltdPties>
<DbtrAcct><Id><IBAN>DE00</IBAN></Id></DbtrAcct>
<Cdtr><Nm>Mobilfunk</Nm><Id><PrvtId><Othr><Id>DE12ZZZ1</Id></Othr></PrvtId></Id></Cdtr>
<CdtrAcct><Id><IBAN>DE44</IBAN></Id></CdtrAcct>
</RltdPties>
</TxDtls></NtryDtls>
</Ntry>
<Ntry>
<Amt Ccy="EUR">80.00</Amt><CdtDbtInd>CRDT</CdtDbtInd>
<BookgDt><Dt>2026-04-07</Dt></BookgDt><ValDt><Dt>2026-04-08</Dt></ValDt>
<BkTxCd><Domn><Cd>PMNT</Cd><Fmly><Cd>RCDT</Cd><SubFmlyCd>ESCT</SubFmlyCd></Fmly></Domn></BkTxCd>
<NtryDtls><TxDtls><RltdPties>
<Dbtr><Pty><Nm>Bea</Nm></Pty></Dbtr><DbtrAcct><Id><IBAN>DE22</IBAN></Id></DbtrAcct>
<Cdtr><Pty><Nm>Ann</Nm><Id><PrvtId><Othr><Id>DE99ZZZ2</Id></Othr></PrvtId></Id></Pty></Cdtr>
<CdtrAcct><Id><IBAN>DE00</IBAN></Id></CdtrAcct>
</RltdPties></TxDtls></NtryDtls>
</Ntry>
<Ntry>
<Amt Ccy="EUR">30.00</Amt><CdtDbtInd>DBIT</CdtDbtInd>
<BookgDt><Dt>2026-04-09</Dt></BookgDt><ValDt><Dt>2026-04-10</Dt></ValDt>
<NtryDtls>
<TxDtls><Refs><MndtId>A</MndtId></Refs><RltdPties><CdtrAcct><Id><IBAN>DE44</IBAN></Id></CdtrAcct></RltdPties></TxDtls>
<TxDtls><RltdPties><CdtrAcct><Id><IBAN>DE03</IBAN></Id></CdtrAcct></RltdPties></TxDtls>
</NtryDtls>
</Ntry>
</Stmt></BkToCstmrStmt></Document>
''';

/// A DKB CSV (obf-1362): two name columns, a status with pending rows,
/// money in and out, a zero amount, Kundenreferenz and further columns.
const _dkb =
    '"Girokonto";"DE00"\n'
    '""\n'
    '"Buchungsdatum";"Wertstellung";"Status";"Zahlungspflichtige*r";'
    '"Zahlungsempfänger*in";"Verwendungszweck";"Umsatztyp";"IBAN";'
    '"Betrag (€)";"Gläubiger-ID";"Mandatsreferenz";"Kundenreferenz"\n'
    '"31.03.26";"31.03.26";"Vorgemerkt";"Ann";"Bäcker";"Brötchen";'
    '"Ausgang";"DE01";"-3,80";"";"";""\n'
    '"30.03.26";"30.03.26";"Gebucht";"Employer";"Ann";"Lohn";"Eingang";'
    '"DE02";"2.500,00";"";"";"SAL-3"\n'
    '"28.03.26";"29.03.26";"Gebucht";"Ann";"Stadtwerke";"Strom";'
    '"Ausgang";"DE03";"-54,99";"DE98ZZZ1";"M-1";"E2E-1"\n'
    '"27.03.26";"";" PENDING ";"Ann";"Kino";"";"Ausgang";"";"-12,00";'
    '"";"";""\n'
    '"26.03.26";"26.03.26";"Gebucht";"Ann";"Bank";"Nullbuchung";'
    '"Ausgang";"";"0,00";"";"";""\n';

Uint8List _utf8(String text) => Uint8List.fromList(utf8.encode(text));

DateTime _utc(DateTime t) => t;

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
          details: [('Wertstellung', '2026-01-06')],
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
          details: [('Wertstellung', '2026-01-10')],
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

    test('keeps the details of each entry under DKB\'s names', () {
      final read = ready(statements.read(giro, _utf8(_camtDetails)));
      expect(read.rows, [
        StatementRow(
          date: Day(2026, 4, 3),
          amount: -2999,
          payee: 'Mobilfunk',
          details: [
            ('Wertstellung', '2026-04-04'),
            ('Umsatztyp', 'NDDT+105'),
            ('IBAN', 'DE44'),
            ('Gläubiger-ID', 'DE12ZZZ1'),
            ('Mandatsreferenz', 'MOBIL-1'),
          ],
        ),
        // Money in: the debtor's IBAN; the code of its domain.
        StatementRow(
          date: Day(2026, 4, 7),
          amount: 8000,
          payee: 'Bea',
          details: [
            ('Wertstellung', '2026-04-08'),
            ('Umsatztyp', 'PMNT/RCDT/ESCT'),
            ('IBAN', 'DE22'),
            ('Gläubiger-ID', 'DE99ZZZ2'),
          ],
        ),
        // A batch booking keeps only the entry's own.
        StatementRow(
          date: Day(2026, 4, 9),
          amount: -3000,
          details: [('Wertstellung', '2026-04-10')],
        ),
      ]);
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
      // One name column, for money out and in.
      expect(t.suggested.payeeOut, 'Name Zahlungsbeteiligter');
      expect(t.suggested.payeeIn, 'Name Zahlungsbeteiligter');
      expect(t.suggested.text, ['Verwendungszweck']);
      expect(t.suggested.status, isNull);
      expect(t.suggested.reference, isNull);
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
          details: [('Valutadatum', '05.01.2026')],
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
        '"payeeIn":"Name Zahlungsbeteiligter",'
        '"payeeOut":"Name Zahlungsbeteiligter","text":["Verwendungszweck"]}',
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
      expect(other.suggested.payeeOut, 'Empfänger');
      expect(other.suggested.payeeIn, 'Empfänger');
      expect(other.suggested.text, isEmpty);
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

  group('a CSV file of every column (obf-1362)', () {
    test('suggests a payee for money out and in, status and reference', () {
      final t = table(statements.read(giro, _utf8(_dkb)));
      expect(t.suggested.date, 'Buchungsdatum');
      expect(t.suggested.amount, 'Betrag (€)');
      expect(t.suggested.payeeOut, 'Zahlungsempfänger*in');
      expect(t.suggested.payeeIn, 'Zahlungspflichtige*r');
      expect(t.suggested.text, ['Verwendungszweck']);
      expect(t.suggested.status, 'Status');
      expect(t.suggested.reference, 'Kundenreferenz');
      // A bare "referenz" is none: DKB's Mandatsreferenz would match.
      final one = table(
        statements.read(
          giro,
          _utf8('Datum;Betrag;Name;Mandatsreferenz\n05.01.2026;1;x;M\n'),
        ),
      );
      expect(one.suggested.payeeOut, 'Name');
      expect(one.suggested.payeeIn, 'Name');
      expect(one.suggested.reference, isNull);
      // One payee found suggests the other the same.
      final both = table(
        statements.read(
          giro,
          _utf8(
            'Buchungstag;Beguenstigter/Zahlungspflichtiger;Betrag\n'
            '05.01.2026;x;1\n',
          ),
        ),
      );
      expect(both.suggested.payeeOut, 'Beguenstigter/Zahlungspflichtiger');
      expect(both.suggested.payeeIn, 'Beguenstigter/Zahlungspflichtiger');
    });

    test('reads the payee by the sign, leaves pending rows out, keeps '
        'every other column', () {
      final t = table(statements.read(giro, _utf8(_dkb)));
      final columns = t.suggested.columns;
      if (columns == null) fail('no columns');
      final read = t.rowsWith(columns);
      // Vorgemerkt and pending in any case, trimmed.
      expect(read.pending, 2);
      expect(read.refused, 0);
      expect(read.rows, [
        StatementRow(
          date: Day(2026, 3, 30),
          amount: 250000,
          payee: 'Employer',
          text: 'Lohn',
          reference: 'SAL-3',
          details: [
            ('Wertstellung', '30.03.26'),
            ('Umsatztyp', 'Eingang'),
            ('IBAN', 'DE02'),
          ],
        ),
        StatementRow(
          date: Day(2026, 3, 28),
          amount: -5499,
          payee: 'Stadtwerke',
          text: 'Strom',
          reference: 'E2E-1',
          details: [
            ('Wertstellung', '29.03.26'),
            ('Umsatztyp', 'Ausgang'),
            ('IBAN', 'DE03'),
            ('Gläubiger-ID', 'DE98ZZZ1'),
            ('Mandatsreferenz', 'M-1'),
          ],
        ),
        // Zero is money out.
        StatementRow(
          date: Day(2026, 3, 26),
          amount: 0,
          payee: 'Bank',
          text: 'Nullbuchung',
          details: [('Wertstellung', '26.03.26'), ('Umsatztyp', 'Ausgang')],
        ),
      ]);
      // Several text columns: their values joined, an empty one left out,
      // none of them a detail.
      final joined = ImportColumns.of(
        date: columns.date,
        amount: columns.amount,
        payeeOut: columns.payeeOut,
        payeeIn: columns.payeeIn,
        text: ['Verwendungszweck', 'Umsatztyp', 'IBAN'],
        status: columns.status,
        reference: columns.reference,
      );
      if (joined == null) fail('no columns');
      final rows = t.rowsWith(joined).rows;
      expect(rows.first.text, 'Lohn · Eingang · DE02');
      expect(rows.first.details, [('Wertstellung', '30.03.26')]);
      expect(rows.last.text, 'Nullbuchung · Ausgang');
      // Without a status column every row is booked.
      final unstated = ImportColumns.of(
        date: columns.date,
        amount: columns.amount,
      );
      if (unstated == null) fail('no columns');
      final all = t.rowsWith(unstated);
      expect(all.pending, 0);
      expect(all.rows, hasLength(5));
      expect(all.rows.first.payee, isNull);
    });

    test('imports the details, counts the pending rows, keeps the details '
        'on an edit', () {
      final t = table(statements.read(giro, _utf8(_dkb)));
      final columns = t.suggested.columns;
      if (columns == null) fail('no columns');
      final done = statements.importRows(giro, t.rowsWith(columns));
      expect(done.added, hasLength(3));
      expect(done.pending, 2);
      final id = done.added.first;
      expect(
        ann.current(id, TransactionKeys.details),
        '[["Wertstellung","30.03.26"],["Umsatztyp","Eingang"],'
        '["IBAN","DE02"]]',
      );
      final details = [
        ('Wertstellung', '30.03.26'),
        ('Umsatztyp', 'Eingang'),
        ('IBAN', 'DE02'),
      ];
      expect(accounts.transactionById(id)?.details, details);
      expect(accounts.transactionById(done.added.last)?.reference, isNull);
      expect(
        ann.current(
          PersonSettingKeys.entity,
          AccountStatementKeys.importColumns(giro),
        ),
        '{"amount":"Betrag (€)","date":"Buchungsdatum",'
        '"payeeIn":"Zahlungspflichtige*r","payeeOut":"Zahlungsempfänger*in",'
        '"reference":"Kundenreferenz","status":"Status",'
        '"text":["Verwendungszweck"]}',
      );
      accounts.editTransaction(
        id,
        date: Day(2026, 3, 30),
        amount: 250000,
        payee: 'Employer',
        text: 'Gehalt',
      );
      expect(accounts.transactionById(id)?.details, details);
      expect(accounts.transactionById(id)?.reference, 'SAL-3');
      // The same file again adds nothing.
      final again = statements.importRows(
        giro,
        ready(statements.read(giro, _utf8(_dkb))),
      );
      expect(again.added, isEmpty);
      expect(again.skipped, 3);
      expect(again.pending, 2);
    });

    test('details read only as an array of name and value pairs', () {
      expect(AccountNotes.detailsOf('[["a","b"],["a",""]]'), [
        ('a', 'b'),
        ('a', ''),
      ]);
      for (final value in [
        null,
        '',
        '[]',
        '{}',
        '"x"',
        '[["a"]]',
        '[["a","b","c"]]',
        '[["a","b"],["c",1]]',
        '[["a","b"],"c"]',
      ]) {
        expect(AccountNotes.detailsOf(value), isEmpty, reason: value);
      }
      expect(AccountNotes.encodeDetails(const []), isNull);
      expect(
        AccountNotes.encodeDetails(const [('Wert"stellung', 'ä\\')]),
        '[["Wert\\"stellung","ä\\\\"]]',
      );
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

    test('read a value written before obf-1362, and write the new one', () {
      expect(
        ImportColumns.read(
          '{"amount":"Betrag","date":"Tag","payee":"Name","text":"Zweck"}',
        ),
        const ImportColumns(
          date: 'Tag',
          amount: 'Betrag',
          payeeOut: 'Name',
          payeeIn: 'Name',
          text: ['Zweck'],
        ),
      );
      // The old payee only where neither new one is.
      expect(
        ImportColumns.read(
          '{"amount":"Betrag","date":"Tag","payee":"Name","payeeOut":"An"}',
        ),
        const ImportColumns(date: 'Tag', amount: 'Betrag', payeeOut: 'An'),
      );
      expect(
        ImportColumns.read(
          '{"amount":"Betrag","date":"Tag","payee":"Name","payeeIn":null}',
        ),
        const ImportColumns(date: 'Tag', amount: 'Betrag'),
      );
      final full = ImportColumns.of(
        date: ' Tag ',
        amount: 'Betrag',
        payeeOut: 'An',
        payeeIn: 'Von',
        text: ['Zweck', ' Info ', '', 'Zweck'],
        status: 'Status',
        reference: 'Ref',
      );
      expect(full?.text, ['Zweck', 'Info']);
      expect(
        full?.encode(),
        '{"amount":"Betrag","date":"Tag","payeeIn":"Von","payeeOut":"An",'
        '"reference":"Ref","status":"Status","text":["Zweck","Info"]}',
      );
      expect(ImportColumns.read(full?.encode()), full);
      for (final value in [
        '{"amount":"Betrag","date":"Tag","text":["Zweck",1]}',
        '{"amount":"Betrag","date":"Tag","text":{}}',
        '{"amount":"Betrag","date":"Tag","status":true}',
        '{"amount":"Betrag","date":"Tag","payeeOut":2}',
      ]) {
        expect(ImportColumns.read(value), isNull, reason: value);
      }
      // An import by the old value writes nothing new.
      ann.append(
        PersonSettingKeys.entity,
        AccountStatementKeys.importColumns(giro),
        '{"amount":"Betrag","date":"Tag","payee":"Name"}',
      );
      final written = ann.allEntries().length;
      statements.setImportColumns(
        giro,
        const ImportColumns(
          date: 'Tag',
          amount: 'Betrag',
          payeeOut: 'Name',
          payeeIn: 'Name',
        ),
      );
      expect(ann.allEntries().length, written);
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
      // Four entries each, one for each value there, and the details of
      // two.
      expect(ann.allEntries().length - before, 4 * 3 + 4 + 2 + 1 + 2);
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

    test('one without reference and details matches by date and amount', () {
      // Typed by hand, or imported before obf-1362.
      accounts
        ..add(giro, date: Day(2026, 3, 26), amount: -4120, payee: 'Rewe')
        ..add(giro, date: Day(2026, 3, 29), amount: -250, payee: 'Café');
      final done = statements.importRows(
        giro,
        StatementRows(
          kind: StatementKind.csv,
          rows: [
            // The bare Café one is taken by its full twin below first.
            StatementRow(
              date: Day(2026, 3, 29),
              amount: -250,
              payee: 'Kiosk',
              details: [('IBAN', 'DE05')],
            ),
            StatementRow(date: Day(2026, 3, 29), amount: -250, payee: 'Café'),
            StatementRow(
              date: Day(2026, 3, 26),
              amount: -4120,
              payee: 'REWE Markt GmbH',
              reference: 'R-9',
              details: [('IBAN', 'DE06')],
            ),
          ],
        ),
      );
      expect(done.skipped, 2);
      expect(done.added, hasLength(1));
      expect(accounts.transactionById(done.added.single)?.payee, 'Kiosk');
      // One with details matches only fully: of two more, the bare Café
      // takes one, the Kiosk none.
      final bus = StatementRow(
        date: Day(2026, 3, 29),
        amount: -250,
        payee: 'Bus',
      );
      final more = statements.importRows(
        giro,
        StatementRows(kind: StatementKind.csv, rows: [bus, bus]),
      );
      expect(more.skipped, 1);
      expect(more.added, hasLength(1));
    });
  });

  group('AI reads the bank details', () {
    test('is off until switched on, and written once', () {
      expect(statements.aiReadsDetails, isFalse);
      statements.setAiReadsDetails(true);
      expect(statements.aiReadsDetails, isTrue);
      expect(
        ann.current(
          PersonSettingKeys.entity,
          AccountStatementKeys.aiReadsDetails,
        ),
        PersonSettingKeys.on,
      );
      final written = ann.allEntries().length;
      statements.setAiReadsDetails(true);
      expect(ann.allEntries().length, written);
      statements.setAiReadsDetails(false);
      expect(statements.aiReadsDetails, isFalse);
    });

    test("what another person's Device wrote counts for nothing", () {
      final ben = device(clock, 'Ben');
      final area = ann.share(Places(ann).addArea('Household').id);
      exchange(ben, ann, inviting: Invite(area, role: AreaRole.member));
      exchange(ben, ann);
      final forged = ben.append(
        PersonSettingKeys.entity,
        AccountStatementKeys.aiReadsDetails,
        PersonSettingKeys.on,
      );
      ann.applyEntries([forged], verifiedDevice: ben.deviceId);
      expect(ann.allEntries().map((e) => e.id), contains(forged.id));
      expect(statements.aiReadsDetails, isFalse);
    });

    test('read_transactions hands out the details only while it is on', () {
      final t = table(statements.read(giro, _utf8(_dkb)));
      final columns = t.suggested.columns;
      if (columns == null) fail('no columns');
      statements.importRows(giro, t.rowsWith(columns));
      Map<String, Object?> first() {
        final out = ann.askTool('read_transactions', {'note': giro}, _utc);
        expect(out.isError, isFalse, reason: out.text);
        final read = jsonDecode(out.text) as Map<String, Object?>;
        final list = read['transactions'] as List<Object?>;
        return list.first as Map<String, Object?>;
      }

      expect(first().containsKey('details'), isFalse);
      statements.setAiReadsDetails(true);
      expect(first()['details'], [
        {'name': 'Wertstellung', 'value': '30.03.26'},
        {'name': 'Umsatztyp', 'value': 'Eingang'},
        {'name': 'IBAN', 'value': 'DE02'},
      ]);
      statements.setAiReadsDetails(false);
      expect(first().containsKey('details'), isFalse);
    });
  });
}
