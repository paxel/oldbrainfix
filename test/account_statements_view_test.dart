import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix/l10n/app_localizations_en.dart';
import 'package:oldbrainfix/src/account_statements_view.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'editor_actions.dart';
import 'fake_files.dart';
import 'reveal.dart';
import 'open_settings.dart';

/// A bank statement imported into an Account on the phone (obf-1247, ADR
/// 0080): "Import statement" beside "Add transaction" on its page only;
/// a CSV file's Import columns asked on their own page, suggested from
/// the header, the first row shown as it would come in; the import said
/// at the top with Undo; a second import of the same file asks nothing
/// and adds nothing twice; a file that is no statement said so; and every
/// copy the picker made deleted, whatever happens. A DKB file's two payee
/// columns, its text columns, status and reference, its pending rows
/// counted, and the bank's details under a Transaction (obf-1362, ADR
/// 0090).
void main() {
  late Store store;
  late Notes notes;
  late Places places;
  late AccountNotes accounts;
  late Directory dir;
  late FakeFiles files;

  setUp(() {
    store = Store.inMemory(clock: () => DateTime.utc(2026, 12, 6, 8))
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    // Every group of the editor's bar open, as left (obf-1239).
    openEditorGroups(store);
    notes = Notes(store);
    places = Places(store);
    accounts = AccountNotes(store);
    dir = Directory.systemTemp.createTempSync('obf-statements-');
    files = FakeFiles(dir);
  });
  tearDown(() {
    store.close();
    dir.deleteSync(recursive: true);
  });

  Finder key(String name) => find.byKey(ValueKey(name));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) await reveal(tester, finder);
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// The picker's copies left in [dir].
  List<FileSystemEntity> copies() => dir.listSync();

  /// An Account "Giro" in [currency].
  String account({String currency = 'EUR'}) {
    final id = notes.capture('Giro\nCurrent account').id;
    accounts.make(id, currency);
    return id;
  }

  /// Opens the editor of the Note [id] from the Agenda.
  Future<void> edit(WidgetTester tester, String id) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(OldBrainFixApp(store: store, files: files));
    await tester.pumpAndSettle();
    final agenda = tester.element(find.byType(AgendaScreen));
    unawaited(openNote(agenda, notes, places, notes.byId(id)!));
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditorScreen), findsOneWidget);
  }

  /// The picker hands back [texts] next, each a file.
  void pick(List<String> texts) => files.nextPicked = [
    for (final (i, text) in texts.indexed)
      (
        name: 'statement-$i.csv',
        bytes: Uint8List.fromList(utf8.encode(text)),
        type: 'text/csv',
      ),
  ];

  const csv =
      'Konto;DE00 1234\n'
      '\n'
      'Buchungstag;Wertstellung;Empfänger;Verwendungszweck;Betrag\n'
      '01.12.2026;01.12.2026;Bäckerei Korn;Brötchen;-4,50\n'
      '02.12.2026;02.12.2026;Arbeitgeber GmbH;Lohn Dezember;2.100,00\n'
      '03.12.2026;03.12.2026;Stadtwerke;Strom;-62,00\n';

  testWidgets('a CSV file asks its Import columns, suggested, shows the '
      'first row, imports, and Undo takes it back', (tester) async {
    final id = account();
    await edit(tester, id);
    pick([csv]);
    await tap(tester, key('account-import-statement'));

    expect(find.byType(ImportColumnsScreen), findsOneWidget);
    expect(find.text('Import columns'), findsWidgets);
    expect(copies(), isEmpty);
    Finder inField(String column, String text) => find.descendant(
      of: key('statement-column-$column'),
      matching: find.text(text),
    );
    expect(inField('date', 'Buchungstag'), findsOneWidget);
    expect(inField('amount', 'Betrag'), findsOneWidget);
    // One name column stands for both payees.
    expect(inField('payeeOut', 'Empfänger'), findsOneWidget);
    expect(inField('payeeIn', 'Empfänger'), findsOneWidget);
    expect(inField('text', 'Verwendungszweck'), findsOneWidget);
    expect(inField('status', 'None'), findsOneWidget);
    expect(inField('reference', 'None'), findsOneWidget);
    expect(
      find.descendant(
        of: key('statement-preview'),
        matching: find.text('12/1/2026 · -4.50 EUR · Bäckerei Korn'),
      ),
      findsOneWidget,
    );
    expect(find.text('Brötchen'), findsOneWidget);

    // An amount that reads nowhere: no row, no Import.
    await tap(tester, key('statement-column-amount'));
    await tap(tester, key('statement-column-amount-Empfänger'));
    expect(key('statement-no-row'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(key('statement-import')).onPressed,
      isNull,
    );
    await tap(tester, key('statement-column-amount'));
    await tap(tester, key('statement-column-amount-Betrag'));
    // No payee, neither for money out nor for money in.
    await tap(tester, key('statement-column-payeeOut'));
    await tap(tester, key('statement-column-payeeOut-none'));
    await tap(tester, key('statement-column-payeeIn'));
    await tap(tester, key('statement-column-payeeIn-none'));
    expect(inField('payeeOut', 'None'), findsOneWidget);
    expect(inField('payeeIn', 'None'), findsOneWidget);
    expect(find.text('12/1/2026 · -4.50 EUR'), findsOneWidget);
    await tap(tester, key('statement-import'));

    expect(find.byType(ImportColumnsScreen), findsNothing);
    final added = accounts.transactions(id);
    expect([for (final t in added) t.amount], [-6200, 210000, -450]);
    expect(added.every((t) => t.payee == null), isTrue);
    expect(
      AccountStatements(store).importColumns(id),
      const ImportColumns(
        date: 'Buchungstag',
        amount: 'Betrag',
        text: ['Verwendungszweck'],
      ),
    );
    expect(find.text('Balance 2033.50 EUR'), findsOneWidget);
    await tap(tester, find.text('3 transactions imported'));
    expect(accounts.transactions(id), isEmpty);
    expect(find.text('Balance 0.00 EUR'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a second import of the same file asks nothing and adds only '
      'the new row', (tester) async {
    final id = account();
    final statements = AccountStatements(store);
    final first = statements.read(id, utf8.encode(csv));
    statements.importRows(
      id,
      (first as StatementTable).rowsWith(first.suggested.columns!),
    );
    await edit(tester, id);
    pick(['${csv}04.12.2026;04.12.2026;Kiosk;Zeitung;-3,20\n']);
    await tap(tester, key('account-import-statement'));

    expect(find.byType(ImportColumnsScreen), findsNothing);
    expect(accounts.transactions(id), hasLength(4));
    expect(
      find.text('1 transaction imported, 3 already there'),
      findsOneWidget,
    );
    expect(copies(), isEmpty);

    // Once more: nothing, said once the offer to undo has gone.
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    pick(['${csv}04.12.2026;04.12.2026;Kiosk;Zeitung;-3,20\n']);
    await tap(tester, key('account-import-statement'));
    expect(accounts.transactions(id), hasLength(4));
    expect(find.text('Nothing imported: 4 already there.'), findsOneWidget);
    expect(copies(), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a file that is no statement, or too big, is said so; its '
      'copy goes', (tester) async {
    final id = account();
    await edit(tester, id);
    pick(['Just one line of words']);
    await tap(tester, key('account-import-statement'));
    expect(
      find.text('This file is no bank statement (CAMT or CSV).'),
      findsOneWidget,
    );
    expect(copies(), isEmpty);
    await tap(
      tester,
      find.text('This file is no bank statement (CAMT or CSV).'),
    );

    files.nextPicked = [
      (
        name: 'big.csv',
        bytes: Uint8List(AccountStatementKeys.maxBytes + 1),
        type: 'text/csv',
      ),
    ];
    await tap(tester, key('account-import-statement'));
    expect(
      find.text('This file is no bank statement (CAMT or CSV).'),
      findsOneWidget,
    );
    expect(copies(), isEmpty);
    expect(accounts.transactions(id), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('of several files picked the first is read; Back on the '
      'column step imports nothing; every copy goes', (tester) async {
    final id = account();
    await edit(tester, id);
    pick([csv, 'Datum,Betrag\n2026-12-01,5\n']);
    await tap(tester, key('account-import-statement'));
    expect(files.picks, 1);
    expect(copies(), isEmpty);
    expect(find.byType(ImportColumnsScreen), findsOneWidget);
    // The first file's header.
    expect(
      find.descendant(
        of: key('statement-column-date'),
        matching: find.text('Buchungstag'),
      ),
      findsOneWidget,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(ImportColumnsScreen), findsNothing);
    expect(accounts.transactions(id), isEmpty);
    expect(AccountStatements(store).importColumns(id), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a CAMT statement in another currency imports nothing and '
      'names both currencies', (tester) async {
    final id = account();
    await edit(tester, id);
    files.nextPicked = [
      (
        name: 'camt.xml',
        bytes: Uint8List.fromList(
          utf8.encode(
            '<?xml version="1.0"?><Document><BkToCstmrStmt><Stmt>'
            '<Ntry><Amt Ccy="USD">12.00</Amt><CdtDbtInd>DBIT</CdtDbtInd>'
            '<Sts>BOOK</Sts><BookgDt><Dt>2026-12-01</Dt></BookgDt></Ntry>'
            '</Stmt></BkToCstmrStmt></Document>',
          ),
        ),
        type: 'application/xml',
      ),
    ];
    await tap(tester, key('account-import-statement'));
    expect(
      find.text(
        'Nothing imported: the statement is in USD, the account keeps EUR.',
      ),
      findsOneWidget,
    );
    expect(accounts.transactions(id), isEmpty);
    expect(copies(), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a list\'s card offers "Add transaction" but not "Import '
      'statement"', (tester) async {
    tester.view
      ..physicalSize = const Size(800, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    account();
    await tester.pumpWidget(OldBrainFixApp(store: store, files: files));
    await tester.pumpAndSettle();
    await swipeToAreas(tester);
    await tap(tester, find.byTooltip('All Notes'));
    expect(key('account-add-transaction'), findsOneWidget);
    expect(key('account-import-statement'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  /// A DKB file: a pending row, money in and money out.
  const dkb =
      '"Girokonto";"DE12120300001234567890"\n'
      '""\n'
      '"Buchungsdatum";"Wertstellung";"Status";"Zahlungspflichtige*r";'
      '"Zahlungsempfänger*in";"Verwendungszweck";"Umsatztyp";"IBAN";'
      '"Betrag (€)";"Kundenreferenz"\n'
      '"05.12.26";"05.12.26";"Vorgemerkt";"Ada Example";"Kiosk";"Zeitung";'
      '"Ausgang";"";"-3,20";""\n'
      '"04.12.26";"04.12.26";"Gebucht";"Example GmbH";"Ada Example";'
      '"Gehalt";"Eingang";"DE11520513735120710131";"2.500,00";"SAL-12"\n'
      '"03.12.26";"03.12.26";"Gebucht";"Ada Example";"Stadtwerke";"Strom";'
      '"Ausgang";"DE02100500000054540402";"-54,99";"E2E-1"\n';

  Finder inField(String column, String text) => find.descendant(
    of: key('statement-column-$column'),
    matching: find.text(text),
  );

  testWidgets('a DKB file suggests a payee for money out and one for money '
      'in, its status and reference; the pending row is left out and '
      'said', (tester) async {
    final id = account();
    await edit(tester, id);
    pick([dkb]);
    await tap(tester, key('account-import-statement'));

    expect(find.byType(ImportColumnsScreen), findsOneWidget);
    expect(inField('date', 'Buchungsdatum'), findsOneWidget);
    expect(inField('amount', 'Betrag (€)'), findsOneWidget);
    expect(inField('payeeOut', 'Zahlungsempfänger*in'), findsOneWidget);
    expect(inField('payeeIn', 'Zahlungspflichtige*r'), findsOneWidget);
    expect(inField('text', 'Verwendungszweck'), findsOneWidget);
    // The field's label and the column picked are both "Status".
    expect(inField('status', 'Status'), findsNWidgets(2));
    expect(inField('reference', 'Kundenreferenz'), findsOneWidget);
    // The first booked row, money in: the payer is its payee.
    expect(
      find.descendant(
        of: key('statement-preview'),
        matching: find.textContaining('Example GmbH'),
      ),
      findsOneWidget,
    );
    await tap(tester, key('statement-import'));

    final added = accounts.transactions(id);
    expect([for (final t in added) t.amount], [250000, -5499]);
    expect([for (final t in added) t.payee], ['Example GmbH', 'Stadtwerke']);
    expect([for (final t in added) t.reference], ['SAL-12', 'E2E-1']);
    expect(added.first.details, [
      ('Wertstellung', '04.12.26'),
      ('Umsatztyp', 'Eingang'),
      ('IBAN', 'DE11520513735120710131'),
    ]);
    expect(
      AccountStatements(store).importColumns(id),
      const ImportColumns(
        date: 'Buchungsdatum',
        amount: 'Betrag (€)',
        payeeOut: 'Zahlungsempfänger*in',
        payeeIn: 'Zahlungspflichtige*r',
        text: ['Verwendungszweck'],
        status: 'Status',
        reference: 'Kundenreferenz',
      ),
    );
    expect(
      find.text('2 transactions imported, 1 pending, left out'),
      findsOneWidget,
    );
    expect(copies(), isEmpty);

    // Once more: nothing new, the pending row said again.
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    pick([dkb]);
    await tap(tester, key('account-import-statement'));
    expect(find.byType(ImportColumnsScreen), findsNothing);
    expect(accounts.transactions(id), hasLength(2));
    expect(
      find.text('Nothing imported: 2 already there, 1 pending, left out.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the text takes several columns in their order; each can be '
      'removed, none leaves no text', (tester) async {
    final id = account();
    await edit(tester, id);
    pick([dkb]);
    await tap(tester, key('account-import-statement'));
    Finder previewText(String text) => find.descendant(
      of: key('statement-preview'),
      matching: find.text(text),
    );
    expect(previewText('Gehalt'), findsOneWidget);

    await tap(tester, key('statement-text-add'));
    // Only the names not in the text yet.
    expect(key('statement-text-add-Verwendungszweck'), findsNothing);
    await tap(tester, key('statement-text-add-Umsatztyp'));
    expect(inField('text', 'Umsatztyp'), findsOneWidget);
    expect(previewText('Gehalt · Eingang'), findsOneWidget);

    await tap(tester, key('statement-text-remove-Verwendungszweck'));
    expect(inField('text', 'Verwendungszweck'), findsNothing);
    expect(previewText('Eingang'), findsOneWidget);

    await tap(tester, key('statement-text-remove-Umsatztyp'));
    expect(inField('text', 'None'), findsOneWidget);
    expect(previewText('Eingang'), findsNothing);
    await tap(tester, key('statement-import'));

    final added = accounts.transactions(id);
    expect(added, hasLength(2));
    expect(added.every((t) => t.text == null), isTrue);
    // A column not picked is kept among the details.
    expect(added.first.details, contains(('Verwendungszweck', 'Gehalt')));
    expect(AccountStatements(store).importColumns(id)?.text, isEmpty);
    expect(tester.takeException(), isNull);
  });

  test('a statement of pending rows only says so', () {
    final en = AppLocalizationsEn();
    expect(
      statementSaid(
        en,
        const StatementImport(added: [], skipped: 0, refused: 0, pending: 3),
        'EUR',
      ),
      'Nothing imported: 3 pending, left out.',
    );
    expect(
      statementSaid(
        en,
        const StatementImport(added: ['a'], skipped: 1, refused: 2, pending: 3),
        'EUR',
      ),
      '1 transaction imported, 1 already there, 2 not read, 3 pending, '
      'left out',
    );
  });

  testWidgets('a Transaction shows the bank\'s details under it, '
      'read-only, and an edit keeps them', (tester) async {
    final id = account();
    const details = [
      ('IBAN', 'DE02100500000054540402'),
      ('Mandatsreferenz', 'M-4711'),
    ];
    final done = AccountStatements(store).importRows(
      id,
      StatementRows(
        kind: StatementKind.csv,
        rows: [
          StatementRow(
            date: Day.of(DateTime(2026, 12, 3)),
            amount: -5499,
            payee: 'Stadtwerke',
            reference: 'E2E-1',
            details: details,
          ),
          StatementRow(
            date: Day.of(DateTime(2026, 12, 2)),
            amount: -450,
            payee: 'Bäckerei Korn',
          ),
        ],
      ),
    );
    final [withDetails, without] = done.added;
    await edit(tester, id);

    await tap(tester, key('account-transaction-$without'));
    expect(key('transaction-text'), findsOneWidget);
    expect(key('transaction-details'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tap(tester, key('account-transaction-$withDetails'));
    expect(find.text('Bank details'), findsOneWidget);
    expect(
      find.descendant(
        of: key('transaction-detail-0'),
        matching: find.text('IBAN'),
      ),
      findsOneWidget,
    );
    expect(find.text('DE02100500000054540402'), findsOneWidget);
    expect(find.text('Mandatsreferenz'), findsOneWidget);
    expect(find.text('M-4711'), findsOneWidget);

    await tester.enterText(key('transaction-text'), 'Strom');
    await tap(tester, key('transaction-save'));
    final saved = accounts.transactionById(withDetails);
    expect(saved?.text, 'Strom');
    expect(saved?.details, details);
    expect(saved?.reference, 'E2E-1');
    expect(tester.takeException(), isNull);
  });
}
